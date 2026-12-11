-- Nearest first (owner report 2026-12-10: "the area recommendations for gathering sends you across
-- the world instead of the closest area to where you are. The same can be said for trainers"):
--   * the Route tab names the trainer, vendor or rank trainer nearest the player (Where.Nearest: your
--     zone, then your continent by world distance, then elsewhere), never the first of its list (the
--     lists come cheapest first: RouteData.lua, Ranks.Priced), with that NPC's own fee;
--   * Farm In (G.Farm) offers your zone, then your continent, another continent only when yours has
--     none, and is worked out again when you go to another zone;
--   * the fishing waters (G.Waters) stay on your continent while it has any.
-- On the real Where.lua, RoutePage.lua and Gathering.lua, with the game's map calls stood in for.
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
-- luacheck: globals C_Map Enum CreateVector2D UnitLevel wipe
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

-- ---- the world's maps -----------------------------------------------------------------------------
-- Eastern Kingdoms (1415): Elwynn Forest (1429) with Stormwind City (1453) in it, Dun Morogh (1426)
-- with Ironforge (1455). Kalimdor (1414): Teldrassil (1438) with Darnassus (1457). Each zone's world
-- spot: its corner in world yards, 1000 yards a side.
local MAPS = {
	[1415] = { parent = nil, type = 2, name = "Eastern Kingdoms" },
	[1414] = { parent = nil, type = 2, name = "Kalimdor" },
	[1429] = { parent = 1415, type = 3, name = "Elwynn Forest", corner = { 0, 0 } },
	[1453] = { parent = 1429, type = 5, name = "Stormwind City", corner = { 200, 200 } },
	[1426] = { parent = 1415, type = 3, name = "Dun Morogh", corner = { 0, 6000 } },
	[1455] = { parent = 1426, type = 5, name = "Ironforge", corner = { 300, 6300 } },
	[1438] = { parent = 1414, type = 3, name = "Teldrassil", corner = { 0, 0 } },
	[1457] = { parent = 1438, type = 5, name = "Darnassus", corner = { 100, 100 } },
}
local player = { map = 1429, x = 0.5, y = 0.5 }
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
Enum = { UIMapType = { Continent = 2, Zone = 3, City = 5 } }
function CreateVector2D(x, y)
	return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end
C_Map = {
	GetBestMapForUnit = function() return player.map end,
	GetPlayerMapPosition = function(map) if map == player.map then return CreateVector2D(player.x, player.y) end end,
	GetMapInfo = function(id)
		local m = MAPS[id]
		if m then return { mapID = id, name = m.name, mapType = m.type, parentMapID = m.parent } end
	end,
	GetWorldPosFromMapPos = function(id, pos)
		local m = MAPS[id]
		if not (m and m.corner) then return nil end
		local x, y = pos:GetXY()
		return 0, CreateVector2D(m.corner[1] + x * 1000, m.corner[2] + y * 1000)
	end,
}

-- ---- the Route tab --------------------------------------------------------------------------------
-- Three trainers of the same recipe, cheapest first as RouteData.lua lists them: Darnassus (on
-- another continent, Honored there: the cheapest), Ironforge, Stormwind City.
local FAR, IRON, STORM = 101, 102, 103
local NPCS = {
	[FAR] = { "Faldra", "A", { "Darnassus", 1457, 40, 40 } },
	[IRON] = { "Ingrim", "A", { "Ironforge", 1455, 50, 50 } },
	[STORM] = { "Sella", "A", { "Stormwind City", 1453, 50, 50 } },
}

local function Page(plan)
	local ns = { ok = true, state = { mode = "win", line = 197, skill = 150, max = 150, linked = false } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Get = function() return nil end
	ns.Changed = function() end
	ns.Faction = function() return "A" end
	ns.Npcs = NPCS
	ns.Tips = { LineName = function() return "Tailoring" end }
	ns.Calc = {
		Money = function(c) return ns.Text.Money(c) end,
		Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end,
	}
	ns.Store = { Count = function() return { bags = 0 } end }
	ns.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	PG.Load(ns, "Zone.lua")
	PG.Load(ns, "Where.lua")
	ns.Where.KnownSet = function() return {} end
	PG.Route(ns, { [197] = plan })
	PG.Load(ns, "RoutePage.lua")
	local d = PG.NewDoc()
	local ctx = {}
	ctx.redraw = function()
		d:Begin()
		ns.RoutePage.Draw(d, ctx, 197)
	end
	ctx.redraw()
	return d, ns
end

local function Plan()
	local plan = PG.Plan()
	local first = plan.steps[1]
	first.learn = { how = "trainer", fee = 5000, fees = { [FAR] = 5000, [IRON] = 5500, [STORM] = 5500 }, npcs = { FAR, IRON, STORM } }
	first.gate = { rank = { name = "Expert", fee = 9000, paid = { [FAR] = 9000, [IRON] = 10000, [STORM] = 10000 },
		npcs = { FAR, IRON, STORM }, kind = "trainer", cap = 150 } }
	return plan
end

T.case("Route tab: the nearest trainer on the continent, not the cheapest across the sea, with its own fee", function()
	player.map, player.x, player.y = 1429, 0.5, 0.5
	local d, ns = Page(Plan())
	local learn = d:Find("Learn at Trainer")
	T.ok(learn ~= nil, "the learn row is drawn")
	T.eq(learn.sub, "Sella, Stormwind City", "Elwynn Forest: Stormwind City's trainer (Ironforge is farther, Darnassus is across the sea)")
	T.eq(PG.Plain(learn.right), PG.Plain(ns.Text.Money(5500)), "the fee Sella asks, not Darnassus' cheaper one")
	local gate = d:Find("Capped at 150")
	T.ok(gate ~= nil and gate.sub:find("Stormwind City", 1, true) ~= nil, "the rank gate names Stormwind City's trainer too")
	T.eq(PG.Plain(gate.right), PG.Plain(ns.Text.Money(10000)), "the rank fee at that trainer")
end)

T.case("Route tab: on the other continent its own trainer; in Dun Morogh, Ironforge's", function()
	player.map, player.x, player.y = 1438, 0.5, 0.5
	local d = Page(Plan())
	T.eq(d:Find("Learn at Trainer").sub, "Faldra, Darnassus", "Teldrassil: Darnassus' trainer")
	player.map, player.x, player.y = 1426, 0.5, 0.5
	d = Page(Plan())
	T.eq(d:Find("Learn at Trainer").sub, "Ingrim, Ironforge", "Dun Morogh: Ironforge's trainer (by world distance)")
	player.map = 1429
end)

T.case("Where.Npc reads where the player stands on its own, and again after a zone change", function()
	player.map, player.x, player.y = 1429, 0.5, 0.5
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }) }
	ns.Faction = function() return "A" end
	ns.Get = function() return nil end
	-- One NPC with two spawns: Darnassus first, Stormwind City second.
	ns.Npcs = { [7] = { "Twin", "A", { "Darnassus", 1457, 40, 40 }, { "Stormwind City", 1453, 50, 50 } } }
	PG.Load(ns, "Zone.lua")
	PG.Load(ns, "Where.lua")
	local _, place = ns.Where.Npc(7)
	T.eq(place and place.mapID, 1453, "in Elwynn Forest: the Stormwind City spawn")
	player.map = 1438
	ns.Zone.Moved()
	_, place = ns.Where.Npc(7)
	T.eq(place and place.mapID, 1457, "gone to Teldrassil: the Darnassus spawn")
	player.map = 1429
end)

-- ---- gathering -------------------------------------------------------------------------------------
local function P(x, y, n)   -- one point, as the data writes it (base 92)
	local function dg(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return dg(math.floor(X / 92)) .. dg(X % 92) .. dg(math.floor(Y / 92)) .. dg(Y % 92) .. dg(n or 1)
end
-- A herb (node 10, skill 1): 10 spawns in Elwynn Forest (continent 0), 60 in Teldrassil (continent
-- 1: six times as thick), 20 in Dun Morogh (continent 0). Fishing waters: Elwynn's (level 25) and
-- Teldrassil's (level 100).
local function Gather()
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }) }
	ns.Faction = function() return "A" end
	ns.Get = function() return nil end
	ns.GatherLoot = { g1 = { 1, 100, 1 }, f1 = { 2, 100, 1 }, f2 = { 3, 100, 1 } }
	ns.GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" } }
	ns.GatherMobs = {}
	ns.GatherZones = {
		[1429] = { map = 0, w = 2000, h = 2000, lo = 1, hi = 10, nodes = { [10] = { 10, P(0.5, 0.5, 9) .. P(0.4, 0.4) } }, fish = { 25, "f1" } },
		[1426] = { map = 0, w = 2000, h = 2000, lo = 1, hi = 10, nodes = { [10] = { 20, P(0.5, 0.5, 9) .. P(0.3, 0.3, 9) .. P(0.2, 0.2, 2) } } },
		[1438] = { map = 1, w = 2000, h = 2000, lo = 1, hi = 10, nodes = { [10] = { 60, P(0.5, 0.5, 9) .. P(0.6, 0.6, 9) } }, fish = { 100, "f2" } },
	}
	ns.GatherTerritory = { [1429] = "A", [1426] = "A", [1438] = "A" }
	UnitLevel = function() return 30 end
	PG.Load(ns, "Zone.lua")
	PG.Load(ns, "Gathering.lua")
	local G = ns.Gathering
	G.Has = function() return true end
	G.Skills = function() return { [182] = 100, [356] = 200 } end
	return ns, G
end

T.case("Farm In: your zone, then your continent; another continent only when yours has none; again after travel", function()
	player.map = 1429
	local ns, G = Gather()
	local list = G.Farm(1)
	T.ok(list ~= nil and #list >= 1, "a place to farm it")
	T.eq(list[1].zone, 1429, "in Elwynn Forest: Elwynn Forest first (Teldrassil is thicker, but across the sea)")
	for _, z in ipairs(list) do T.ok(ns.GatherZones[z.zone].map == 0, "only Eastern Kingdoms zones while it has some") end
	-- Gone to Teldrassil: the answer is worked out again, not the one kept from Elwynn Forest.
	player.map = 1438
	ns.Zone.Moved()
	list = G.Farm(1)
	T.eq(list[1].zone, 1438, "in Teldrassil: Teldrassil")
	-- None on your continent: another continent's.
	ns.GatherZones[1429].nodes, ns.GatherZones[1426].nodes = nil, nil
	local fresh = { level = 30, skills = { [182] = 100 }, faction = "A", here = 1426 }
	local away = G.Farm(1, fresh)
	T.eq(away and away[1] and away[1].zone, 1438, "none in the Eastern Kingdoms: Teldrassil")
	player.map = 1429
end)

T.case("fishing waters stay on your continent while it has any", function()
	local _, G = Gather()
	local waters = G.Waters(200, 30, "A", 1429)
	T.ok(#waters > 0, "a water to fish")
	T.eq(waters[1].zone, 1429, "in Elwynn Forest at skill 200: Elwynn's water, not Teldrassil's harder one")
	waters = G.Waters(200, 30, "A", 1438)
	T.eq(waters[1].zone, 1438, "in Teldrassil: Teldrassil's")
end)

return T.done()
