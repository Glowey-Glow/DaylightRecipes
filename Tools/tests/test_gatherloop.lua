-- The gathering loop (GatherLoop.lua) and its drawing on the world map (GatherMap.lua), on the real
-- files with Gathering.lua. The loop: through every stop of a small patch, its crossings undone
-- (2-opt), never longer than the cap; the spots it walks: what a route or the queue needs, else what
-- still gives skill, never a node the skill can't take or one gone gray, the player's own spots
-- joined in. On the real gathering data: a starting zone's loop worked out in a burst of a few tens of
-- milliseconds. The map: the game's data provider added once, the loop's lines and dots drawn when
-- the map shows a zone, their thickness following the zoom, nothing with the switch off or for a zone
-- without spots, nothing worked out in a fight.
-- luacheck: globals ADDON_ROOT C_Map GetProfessions GetProfessionInfo WorldMapFrame
-- luacheck: globals MapCanvasDataProviderMixin CreateFromMixins InCombatLockdown TIMING
-- luacheck: globals EVENTS GameTooltip OpenMapAPI
-- luacheck: read globals T Fire NewObj UIParent
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local function P(x, y, n)   -- one point, as the data writes it (base 92)
	local function d(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(n or 1)
end

local profs = {}
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i)
	local p = profs[i]
	if not p then return nil end
	return "x", "icon", p[2], 300, 0, 0, p[1]
end
local settings, needed, fighting
InCombatLockdown = function() return fighting end

-- Zone 100, 2000 x 1000 yards: herb 10 (skill 1, item 1) on a 3 x 3 grid of patches, herb 11 (skill
-- 100, item 2) in one corner, ore 12 (skill 1, item 3) in the middle.
local function Patch(cx, cy)
	local s = ""
	for i = 0, 2 do for j = 0, 2 do s = s .. P(cx + i * 0.005, cy + j * 0.005) end end
	return s
end
local WORLD = {
	GatherLoot = { g1 = { 1, 100, 1 }, g2 = { 2, 100, 1 }, m1 = { 3, 100, 1 }, s1 = { 4, 100, 1 } },
	-- (Beast 20, level 8, skinned for item 4: Skinning 1.)
	GatherMobs = { [20] = { 5, 8, 393, "s1" } },
	GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" }, [11] = { 100, "g2", 182, "Highweed" },
		[12] = { 1, "m1", 186, "Test Vein" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = {
			[10] = { 36, Patch(0.2, 0.2) .. Patch(0.5, 0.2) .. Patch(0.8, 0.2) .. Patch(0.2, 0.8) },
			[11] = { 3, P(0.9, 0.9) .. P(0.91, 0.9) .. P(0.92, 0.9) },
			[12] = { 2, P(0.5, 0.5) .. P(0.51, 0.5) } },
			mobs = { [20] = { 9, Patch(0.7, 0.7) } } },
		[300] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, inst = 300, nodes = { [10] = { 1, P(0.5, 0.5) } } },
	},
}
local function Fresh(data, finds)
	settings = { mapLoop = true, bagMarks = true }
	needed = {}
	fighting = false
	local ns = { ok = true }
	for k, v in pairs(data or WORLD) do ns[k] = v end
	ns.Get = function(k) return settings[k] end
	ns.Faction = function() return "A" end
	ns.API = { Accent = function() return 0.2, 0.6, 1 end }
	ns.BagMarks = { Needs = function() return needed end }
	ns.GatherFinds = { Spots = function(zone) return finds and finds[zone] or {} end, Version = function() return 0 end,
		Listen = function() end }
	ns.GatherTips = { Color = function(d) return ({ { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 } })[d] or { 1, 1, 1 } end }
	C_Map = { GetBestMapForUnit = function() return 100 end, GetMapInfo = function() return {} end,
		GetPlayerMapPosition = function() return nil end }
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do EVENTS[e] = nil end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherMap.lua", ns)
	return ns, ns.GatherLoop
end

local function Unique(loop)
	local seen = {}
	for _, s in ipairs(loop) do
		if seen[s] then return false end
		seen[s] = true
	end
	return true
end

T.case("the solve: every stop of a small patch, no crossing, a square walked round its edge", function()
	local _, Loop = Fresh()
	-- A square's corners given in a crossing order: the loop walks its edge (4 x 100 yards).
	local stops = { { x = 0, y = 0, value = 1 }, { x = 0.05, y = 0.1, value = 1 }, { x = 0.05, y = 0, value = 1 },
		{ x = 0, y = 0.1, value = 1 } }
	local res = Loop.Solve(stops, 2000, 1000)
	T.eq(#res.loop, 4, "all four corners")
	T.ok(math.abs(res.length - 400) < 1e-6, "400 yards: round the edge, never across")
	-- 120 stops in a 1 km square: a loop through all, shorter than visiting them in the given order.
	local many, seed = {}, 7
	local function rnd() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end
	for i = 1, 120 do many[i] = { x = 0.2 + rnd() * 0.5, y = 0.2 + rnd() * 0.5, value = 1 } end
	local given = Loop.Length(many, 2000, 1000)
	local copy = {}
	for i, s in ipairs(many) do copy[i] = s end
	res = Loop.Solve(copy, 2000, 1000, 1e9)
	T.ok(Unique(res.loop), "each stop once")
	T.ok(res.length < given * 0.3, ("far shorter than the given order (%d vs %d yards)"):format(res.length, given))
end)

T.case("the cap: a loop over the longest walk is cut to the densest patch that fits", function()
	local _, Loop = Fresh()
	local stops = {}
	for i = 0, 19 do
		stops[#stops + 1] = { x = 0.05 + i * 0.045, y = 0.1, value = 1 }
		stops[#stops + 1] = { x = 0.05 + i * 0.045, y = 0.9, value = 1 }
	end
	local res = Loop.Solve(stops, 4000, 4000, 6000)
	T.ok(res.length <= 6000, ("at most 6000 yards (%d)"):format(res.length))
	T.ok(#res.loop >= 4, "still a loop")
end)

T.case("the spots: skill-ups while nothing is needed; a red or gray node never; what's needed first", function()
	local _, Loop = Fresh()
	profs = { { 182, 50 } }
	local pts, mode = Loop.Points(100)
	T.eq(mode, "skill", "nothing needed: skill-ups")
	local by = {}
	for _, p in ipairs(pts) do by[p.entry] = (by[p.entry] or 0) + 1 end
	T.eq(by[10], 36, "Testbloom's 36 spawns (yellow at 50)")
	T.eq(by[11], nil, "Highweed needs 100: red, never")
	T.eq(by[12], nil, "no Mining: never ore")
	profs = { { 182, 180 } }
	Fire("SKILL_LINES_CHANGED")
	pts, mode = Loop.Points(100)
	T.eq(mode, "skill", "Herbalism 180")
	by = {}
	for _, p in ipairs(pts) do by[p.entry] = true end
	T.eq(by[10], nil, "Testbloom gray at 180: gives nothing")
	T.eq(by[11], true, "Highweed (100) green: still a little")
	profs = { { 182, 150 }, { 186, 1 } }
	Fire("SKILL_LINES_CHANGED")
	needed = { [3] = 186 }
	pts, mode = Loop.Points(100)
	T.eq(mode, "need", "a route needs ore item 3")
	by = {}
	for _, p in ipairs(pts) do by[p.entry] = true end
	T.ok(by[12] and not by[10] and not by[11], "only the vein giving it")
	profs = {}
	Fire("SKILL_LINES_CHANGED")
	mode = select(2, Loop.Points(100))
	T.eq(mode, nil, "no Herbalism or Mining: none")
	profs = { { 182, 50 } }
	Fire("SKILL_LINES_CHANGED")
	T.eq(select(2, Loop.Points(300)), nil, "an instance: none")
end)

T.case("5.2.0 farm mode: picked items set the loop, over what's needed", function()
	local _, Loop = Fresh()
	profs = { { 182, 150 }, { 186, 1 } }
	Fire("SKILL_LINES_CHANGED")
	needed = { [3] = 186 }
	T.ok(Loop.SetFarm, "farm picks")
	Loop.SetFarm(2, true)
	local pts, mode = Loop.Points(100)
	T.eq(mode, "farm", "a pick: farm mode")
	local by = {}
	for _, p in ipairs(pts) do by[p.entry] = true end
	T.ok(by[11] and not by[12] and not by[10], "only Highweed (item 2), not the needed ore")
	local loop = Loop.For(100)
	T.eq(loop and loop.mode, "farm", "the kept loop is the farm loop")
	Loop.SetFarm(nil)
	T.eq(select(2, Loop.Points(100)), "need", "cleared: back to what's needed")
	T.eq(Loop.For(100).mode, "need", "and the kept loop is worked out again")
end)

T.case("the player's own spots join the data's", function()
	profs = { { 186, 10 } }
	local _, Loop = Fresh(nil, { [100] = { [12] = { { 0.1, 0.9, 1 }, { 0.12, 0.9, 1 } } } })
	local pts = Loop.Points(100)
	T.eq(#pts, 4, "2 of the data's + 2 recorded")
end)

T.case("Loop.For: worked out once per zone, again when the skills change", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	local a = Loop.For(100)
	T.ok(a and #a.loop >= 4, "a loop through the patches")
	T.eq(a.mode, "skill", "for skill-ups")
	T.ok(Loop.For(100) == a, "kept")
	T.eq(Loop.Kept(100), a, "Kept answers without working anything out")
	-- No Herbalism or Mining: nothing, and the gathering data never asked for.
	profs = {}
	Fire("SKILL_LINES_CHANGED")
	local asked = 0
	local G = ns.Gathering
	local had = G.Has
	G.Has = function() asked = asked + 1 return had() end
	T.eq(Loop.For(100), nil, "no gathering profession: no loop")
	T.eq(asked, 0, "and the data not loaded for it")
	G.Has = had
	profs = { { 182, 50 } }
	Fire("SKILL_LINES_CHANGED")
	profs = { { 182, 60 } }
	Fire("SKILL_LINES_CHANGED")
	local b = Loop.For(100)
	T.ok(b ~= nil and b ~= a, "a skill point later: worked out again (the key follows G.SkillKey)")
end)

-- The game's map canvas, as Blizzard_MapCanvas.lua answers: a data provider gets OnAdded with the
-- map, then RefreshAllData / OnMapChanged / OnCanvasScaleChanged.
local function FakeMap(mapID, scale)
	local canvas = NewObj("Frame", nil, UIParent)
	canvas.w, canvas.h = 1002, 668
	local map = { mapID = mapID, scale = scale or 1, providers = {} }
	function map.GetCanvas() return canvas end
	function map.GetMapID(self) return self.mapID end
	function map.GetCanvasScale(self) return self.scale end
	function map.GetPinFrameLevelsManager() return { GetValidFrameLevel = function() return 2000 end } end
	function map.AddDataProvider(self, p)
		self.providers[#self.providers + 1] = p
		p:OnAdded(self)
	end
	MapCanvasDataProviderMixin = { OnAdded = function(self, m) self.owningMap = m end }
	CreateFromMixins = function(base)
		local t = {}
		for k, v in pairs(base) do t[k] = v end
		return t
	end
	WorldMapFrame = map
	return map, canvas
end
local function Shown(regs, kind)
	local n = 0
	for _, r in ipairs(regs or {}) do if r.kind == kind and r.shown then n = n + 1 end end
	return n
end

T.case("the world map: one provider; the loop's lines and dots on the zone shown; zoom; switch; fight", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	local map = FakeMap(100)
	Fire("PLAYER_LOGIN")
	T.eq(#map.providers, 1, "the game's AddDataProvider, once")
	Fire("ADDON_LOADED", "Blizzard_WorldMap")
	T.eq(#map.providers, 1, "never twice")
	local p = map.providers[1]
	p:RefreshAllData(true)
	local lines, dots = ns.GatherMap.Drawn()
	local loop = Loop.Kept(100).loop
	T.eq(dots, #loop, "a dot at every stop")
	T.eq(lines, #loop, "a line between each two, closing the loop")
	-- The lines sit in canvas units on our own frame over the canvas.
	local over
	for _, k in ipairs(rawget(map.GetCanvas(), "kids") or {}) do over = k end
	T.ok(over ~= nil, "a frame of ours over the canvas")
	T.eq(Shown(rawget(over, "regs"), "Line"), #loop, "lines shown")
	local first = rawget(over, "regs")[1]
	T.ok(first.thickness == 3, "3 pixels at scale 1")
	T.ok(first.color[1] == 0.2 and first.color[3] == 1, "in the accent color")
	local s = loop[1]
	T.ok(math.abs(first.from[1] - s.x * 1002) < 1e-6 and math.abs(first.from[2] + s.y * 668) < 1e-6, "from the first stop, in canvas units")
	map.scale = 2
	p:OnCanvasScaleChanged()
	T.eq(first.thickness, 1.5, "zoomed in twice: half as thick in canvas units, the same on screen")
	settings.mapLoop = false
	p:RefreshAllData()
	T.eq(select(1, ns.GatherMap.Drawn()), 0, "Gathering Loop on Map off: nothing")
	T.eq(Shown(rawget(over, "regs"), "Line"), 0, "every line hidden")
	settings.mapLoop = true
	map.mapID = 4242
	p:OnMapChanged()
	T.eq(select(1, ns.GatherMap.Drawn()), 0, "a map the data doesn't have: nothing")
	map.mapID = 100
	Loop.Forget()
	fighting = true
	p:OnMapChanged()
	-- (2026-12-09, M10: a forgotten loop is kept, stale, for drawing in a fight and the cast event.)
	T.ok(select(1, ns.GatherMap.Drawn()) > 0 and Loop.Stale(100), "in a fight: the kept loop drawn, nothing worked out (still stale)")
	fighting = false
	p:OnMapChanged()
	T.ok(select(1, ns.GatherMap.Drawn()) > 0, "after it: drawn")
	fighting = true
	p:OnMapChanged()
	T.ok(select(1, ns.GatherMap.Drawn()) > 0, "in a fight, a loop worked out before is drawn")
	fighting = false
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("5.2.0 the map's loop switch: a button of ours in the map's corner; a press flips Gathering Loop on Map", function()
	profs = { { 182, 50 } }
	local ns = Fresh()
	ns.Set = function(k, v) settings[k] = v return true end
	local map = FakeMap(100)
	local box = NewObj("Frame", nil, UIParent)
	function map.GetCanvasContainer() return box end
	map.WorldMapTrackingOptionsButton, map.WorldMapTrackingPinButton = {}, {}
	Fire("PLAYER_LOGIN")
	local b = ns.GatherMap.Button()
	T.ok(b ~= nil, "the button")
	T.eq(b:GetParent(), box, "on the map's canvas container (a child of ours)")
	T.ok(b:IsShown(), "shown with Herbalism")
	settings.mapLoop = true
	b:Click()
	T.eq(settings.mapLoop, false, "a press: off")
	b:Click()
	T.eq(settings.mapLoop, true, "again: on")
	ns.Set = nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)
T.case("API minor 4: the map's loop button is handed to the window's dressers (OnDress, kind mapButton)", function()
	profs = { { 182, 50 } }
	local ns = Fresh()
	ns.Set = function(k, v) settings[k] = v return true end
	local handed = {}
	ns.Win = { Dress = function(part, kind) handed[part] = kind return part end }
	local map = FakeMap(100)
	local box = NewObj("Frame", nil, UIParent)
	function map.GetCanvasContainer() return box end
	Fire("PLAYER_LOGIN")
	local b = ns.GatherMap.Button()
	T.ok(b ~= nil, "the button")
	T.eq(handed[b], "mapButton", "handed over as a mapButton")
	T.ok(b.bg and b.edges and #b.edges == 4 and b.icon, "with its ground, four edges and icon, as the kind says")
	ns.Set = nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("5.2.0 grind spots: Skinning's densest beasts, a pin each on the map", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	T.ok(Loop.GrindSpots, "grind spots")
	T.eq(#Loop.GrindSpots(100), 0, "no Skinning: none")
	profs = { { 393, 10 } }
	Fire("SKILL_LINES_CHANGED")
	local spots = Loop.GrindSpots(100)
	T.eq(#spots, 1, "one patch of beasts")
	T.ok(math.abs(spots[1].x - 0.705) < 0.01 and spots[1].spawns == 9 and spots[1].need == 1, "at the beasts' middle, 9 of them, Skinning 1")
	local map = FakeMap(100)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local pins = select(3, ns.GatherMap.Drawn())
	T.eq(pins, 1, "a pin on the map")
	T.eq(ns.GatherMap.Pin(1).name, "Grind Spot", "named Grind Spot")
	-- (2026-12-09, M5: the grind pins have their own switch, Skinning Grind Spots.)
	settings.mapGrind = false
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 0, "Skinning Grind Spots off: none")
	settings.mapGrind = true
	-- Vendors selling route patterns: a pin where the vendor stands (RouteExtras.PatternsIn).
	profs = { { 182, 50 } }
	Fire("SKILL_LINES_CHANGED")
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Where = { ZoneOf = function(m) return m end }
	ns.RouteExtras = { PatternsIn = function(zone)
		return zone == 100 and { { npc = 5, name = "Vendor", place = { mapID = 100, x = 30, y = 40 }, spells = { 7 } } } or {}
	end }
	map.providers[1]:RefreshAllData(true)
	local vendor
	for i = 1, select(3, ns.GatherMap.Drawn()) do if ns.GatherMap.Pin(i).name == "Vendor" then vendor = ns.GatherMap.Pin(i) end end
	T.ok(vendor and vendor.lines[1] == "Spell 7", "the vendor's pin, its pattern in the tooltip")
	settings.mapVendors = false
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 0, "Pattern Vendor Pins off: no pin")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("5.2.0 loop on the minimap: the game's pin on the next stop, moved on by each gather", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	ns.GatherFinds.GATHER = { [2366] = "herb" }
	load("GatherFollow.lua", ns)
	local F = ns.GatherFollow
	T.ok(F, "GatherFollow loaded")
	local pinned = {}
	C_Map.SetUserWaypoint = function(p) pinned[#pinned + 1] = p end
	C_Map.ClearUserWaypoint = function() pinned[#pinned + 1] = "clear" end
	rawset(_G, "UiMapPoint", { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end })
	T.eq(F.Step(false), nil, "off by default: nothing")
	T.eq(#pinned, 0, "no pin")
	settings.followLoop = true
	local loop = Loop.For(100).loop
	local s = loop[3]
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return s.x, s.y end } end
	T.eq(F.Step(false), 3, "on: the stop where the player stands")
	T.ok(pinned[1] and pinned[1].m == 100 and pinned[1].x == s.x, "the game's pin on it")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.ok(pinned[2] and pinned[2].x == loop[4].x, "a herb gathered: the next stop")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
	T.eq(#pinned, 2, "another spell: nothing")
	settings.followLoop = false
	F.Changed()
	T.eq(pinned[3], "clear", "off: our pin taken away")
	-- A waypoint the player set since ours stays when the option goes off; ours still goes.
	settings.followLoop = true
	F.Step(false)
	local n = #pinned
	C_Map.GetUserWaypoint = function() return { uiMapID = 200, position = { x = 0.5, y = 0.5 } } end
	settings.followLoop = false
	F.Changed()
	T.eq(#pinned, n, "the player's own waypoint stays")
	C_Map.GetUserWaypoint = nil
	settings.followLoop = true
	F.Step(false)
	C_Map.GetUserWaypoint = function() local q = pinned[#pinned]; return { uiMapID = q.m, position = { x = q.x, y = q.y } } end
	settings.followLoop = false
	F.Changed()
	T.eq(pinned[#pinned], "clear", "our own pin still taken away")
	C_Map.GetUserWaypoint = nil
	-- Into a zone with no loop: the old zone's pin goes.
	settings.followLoop = true
	F.Step(false)
	local here = ns.Gathering.Here
	ns.Gathering.Here = function() return 999 end
	T.eq(F.Step(false), nil, "a zone with no loop: no stop")
	T.eq(pinned[#pinned], "clear", "a zone with no loop: the old zone's pin taken away")
	ns.Gathering.Here = here
	settings.followLoop = false
	rawset(_G, "UiMapPoint", nil)
end)

T.case("on the real data: Elwynn Forest at Herbalism and Mining 1, worked out in a burst", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	profs = { { 182, 1 }, { 186, 1 } }
	local _, Loop = Fresh(data)
	local t0 = T.Clock()
	local res = Loop.For(1429)
	local took = T.Clock() - t0
	-- (Timed: a slow read on a busy machine is calibrated and measured again, mocks.lua T.Timed.)
	local tookLimit
	took, tookLimit = T.Timed(0.2, function()
		local _, L2 = Fresh(data)
		local c = T.Clock()
		L2.For(1429)
		return T.Clock() - c
	end, took)
	T.ok(res and #res.loop >= 10, ("a loop of stops (%d)"):format(res and #res.loop or 0))
	T.ok(res.length <= 6000, ("at most 6000 yards (%d)"):format(res.length))
	T.ok(took < tookLimit, ("under 0.2 s in this test's Lua, data index included (%.3f s, held to %.3f)"):format(took, tookLimit))
	-- The worst case: Herbalism and Mining 1 in every open zone, each a burst of tens of milliseconds.
	local function Time(zone)
		Loop.Forget()
		local c = T.Clock()
		Loop.For(zone)
		return T.Clock() - c
	end
	local worst, at, worstLimit = 0, nil, 0.1
	for zone, z in pairs(data.GatherZones) do
		if not z.inst then
			local d, limit = T.Timed(0.1, function() return Time(zone) end, Time(zone))
			if d / limit > worst / worstLimit then worst, at, worstLimit = d, zone, limit end
		end
	end
	T.ok(worst < worstLimit, ("the slowest zone (%s) under 0.1 s: %.3f s (held to %.3f)"):format(tostring(at), worst, worstLimit))
	TIMING = (" (Elwynn %.3f s, slowest zone %s %.3f s)"):format(took, tostring(at), worst)
end)

-- Two edges of a closed loop crossing (in yards; drawn on the map, a scaled copy, the same).
local function Crossings(loop, w, h)
	local n, found = #loop, 0
	local function side(a, b, q) return ((b.x - a.x) * w) * ((q.y - a.y) * h) - ((b.y - a.y) * h) * ((q.x - a.x) * w) end
	for i = 1, n do
		for j = i + 2, n do
			if not (i == 1 and j == n) then
				local a, b, c, d = loop[i], loop[i % n + 1], loop[j], loop[j % n + 1]
				if side(c, d, a) * side(c, d, b) < 0 and side(a, b, c) * side(a, b, d) < 0 then found = found + 1 end
			end
		end
	end
	return found
end

-- 5.2.0 (the owner's Mulgore map): the loop was drawn past Mulgore's eastern ridge, round the Barrens'
-- Lushwater Oasis, whose spawns the data had put in Mulgore (test_gatherdata.lua has the data's side).
T.case("5.2.0 on the real data: Mulgore's loop on Mulgore's ground, of Mulgore's nodes", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	local z = data.GatherZones[1412]
	for _, skill in ipairs({ 1, 50, 100 }) do
		profs = { { 182, skill }, { 186, skill } }
		local _, Loop = Fresh(data)
		local res = Loop.For(1412)
		T.ok(res and #res.loop >= 10, ("skill %d: a loop (%d stops)"):format(skill, res and #res.loop or 0))
		local east, foreign = 0, 0
		for _, s in ipairs(res and res.loop or {}) do
			-- (Mulgore's eastmost explored area, The Rolling Plains, ends at x 747 of 1002: client
			-- WorldMapOverlay. Past it: the ridge, then the Barrens.)
			if s.x > 747 / 1002 or s.x < 0 or s.y < 0 or s.y > 1 then east = east + 1 end
			for entry in pairs(s.entries or {}) do
				if not (z.nodes[entry]) then foreign = foreign + 1 end
				if entry == 13891 then foreign = foreign + 1 end   -- Serpentbloom: the Wailing Caverns' mouth
			end
		end
		T.eq(east, 0, ("skill %d: no stop past the eastern ridge"):format(skill))
		T.eq(foreign, 0, ("skill %d: only nodes Mulgore's data has, no Serpentbloom"):format(skill))
		T.eq(Crossings(res.loop, z.w, z.h), 0, ("skill %d: the loop never crosses itself"):format(skill))
	end
end)

T.case("5.2.0 on the real data: no zone's loop crosses itself (skill 1 and 120)", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	local crossed = {}
	for _, skill in ipairs({ 1, 120 }) do
		profs = { { 182, skill }, { 186, skill } }
		local _, Loop = Fresh(data)
		for zone, z in pairs(data.GatherZones) do
			if not z.inst then
				local res = Loop.For(zone)
				local c = res and #res.loop >= 4 and Crossings(res.loop, z.w or 1000, z.h or 1000) or 0
				if c > 0 then crossed[#crossed + 1] = ("%d at %d: %d"):format(zone, skill, c) end
			end
		end
	end
	table.sort(crossed)
	T.eq(#crossed, 0, "no crossing (" .. table.concat(crossed, ", ") .. ")")
	-- A loop handed over crossed: undone, every stop kept.
	local _, Loop = Fresh()
	local t = { { x = 0, y = 0 }, { x = 0.1, y = 0.1 }, { x = 0.1, y = 0 }, { x = 0, y = 0.1 } }
	T.eq(Crossings(t, 1000, 1000), 1, "the given order crosses")
	Loop.Uncross(t, 1000, 1000)
	T.eq(#t, 4, "four stops still")
	T.eq(Crossings(t, 1000, 1000), 0, "uncrossed")
end)

-- 5.2.0 (the owner's second Mulgore map, Herbalism about 55: Earthroot yellow, Peacebloom and
-- Silverleaf green): an outer ring of yellow stops with the green ones zig-zagging inside it, legs
-- running back beside each other. Professionally Lost's ring layout (left out of the first port) makes
-- such a loop one ring round the patch.
T.case("5.2.0 one ring, not lanes: Mulgore at Herbalism 55, and no zone's loop a ring would clean", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	local z = data.GatherZones[1412]
	-- (The owner's recorded spots by the road north of Bloodhoof, from the SavedVariables.)
	local finds = { [1412] = { [1617] = { { 0.4505, 0.5644 } }, [1618] = { { 0.4227, 0.5558 }, { 0.4158, 0.5007 } } } }
	for _, skill in ipairs({ 30, 55, 75 }) do
		profs = { { 182, skill } }
		local _, Loop = Fresh(data, finds)
		C_Map.GetPlayerMapPosition = function() return { GetXY = function() return 0.46, 0.60 end } end
		local res = Loop.For(1412)
		T.ok(res and #res.loop >= 10, ("Herbalism %d: a loop (%d stops)"):format(skill, res and #res.loop or 0))
		local lanes = Loop.SelfOverlap(res.loop, z.w, z.h)
		T.ok(lanes <= Loop.LANE_MAX, ("Herbalism %d: never runs back beside itself (%.0f%% of it did)"):format(skill, lanes * 100))
		T.eq(Crossings(res.loop, z.w, z.h), 0, ("Herbalism %d: no crossing"):format(skill))
		T.ok(res.length <= Loop.MAX_YD, ("Herbalism %d: within the cap (%d yards)"):format(skill, res.length))
	end
	-- Every zone: a loop running back beside itself only where one ring round the same stops is no cleaner.
	local fixable = {}
	for _, skill in ipairs({ 1, 55, 120 }) do
		profs = { { 182, skill }, { 186, skill } }
		local _, Loop = Fresh(data)
		for zone, zz in pairs(data.GatherZones) do
			if not zz.inst then
				local res = Loop.For(zone)
				if res and #res.loop >= 4 then
					local lanes = Loop.SelfOverlap(res.loop, zz.w, zz.h)
					if lanes > Loop.LANE_MAX then
						local stops = Loop.Merge(Loop.Points(zone), zz.w, zz.h)
						if #stops > Loop.MAX_STOPS then   -- (as Loop.For trims them)
							table.sort(stops, function(a, b) return a.value > b.value end)
							for i = #stops, Loop.MAX_STOPS + 1, -1 do stops[i] = nil end
						end
						local ring = Loop.Ring(stops, zz.w, zz.h, Loop.MAX_YD)
						if ring then
							Loop.Uncross(ring, zz.w, zz.h)
							if Loop.SelfOverlap(ring, zz.w, zz.h) < lanes then fixable[#fixable + 1] = ("%d at %d"):format(zone, skill) end
						end
					end
				end
			end
		end
	end
	table.sort(fixable)
	T.eq(#fixable, 0, "no loop left in lanes a ring would clean (" .. table.concat(fixable, ", ") .. ")")
end)


-- 2026-12-09 (M9, D10): Loop on Minimap never takes another addon's waypoint (Polestar's arrow,
-- Daylight UI Quests' route): it pauses with one chat line a session; its own pin moves on.
local function Follow(ns)
	ns.GatherFinds.GATHER = { [2366] = "herb" }
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	local printed = {}
	ns.Print = function(t) printed[#printed + 1] = t end
	load("GatherFollow.lua", ns)
	local W = { pinned = {}, way = nil, tracked = false, anything = false, can = true, printed = printed }
	C_Map.SetUserWaypoint = function(p) W.pinned[#W.pinned + 1] = p W.way = { uiMapID = p.m, position = { x = p.x, y = p.y } } end
	C_Map.ClearUserWaypoint = function() W.pinned[#W.pinned + 1] = "clear" W.way = nil end
	C_Map.GetUserWaypoint = function() return W.way end
	C_Map.HasUserWaypoint = function() return W.way ~= nil end
	C_Map.CanSetUserWaypointOnMap = function() return W.can end
	rawset(_G, "C_SuperTrack", { IsSuperTrackingAnything = function() return W.anything end,
		IsSuperTrackingUserWaypoint = function() return W.tracked end,
		SetSuperTrackedUserWaypoint = function(on) W.tracked = on end })
	rawset(_G, "UiMapPoint", { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end })
	return ns.GatherFollow, W
end

T.case("M9: another addon's waypoint is never overwritten; one chat line; ours moves on", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	local F, W = Follow(ns)
	settings.followLoop = true
	local loop = Loop.For(100).loop
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return loop[2].x, loop[2].y end } end
	-- Polestar's arrow: its waypoint set, super-tracked.
	W.way = { uiMapID = 1429, position = { x = 0.4, y = 0.4 } }
	W.anything, W.tracked = true, true
	T.eq(F.Step(false), nil, "another waypoint: no pin")
	T.eq(#W.pinned, 0, "SetUserWaypoint never called")
	T.eq(W.way.uiMapID, 1429, "Polestar's waypoint kept")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.eq(#W.pinned, 0, "a gather: still paused")
	T.eq(#W.printed, 1, "one chat line, once a session")
	T.eq(W.printed[1], "Loop on Minimap paused: another waypoint is set.", "its words")
	-- The arrow is cleared: ours comes back, and moves on with the next gather.
	W.way, W.anything, W.tracked = nil, false, false
	T.eq(F.Step(false), 2, "none set: ours on the nearest stop")
	T.ok(W.tracked == true, "super-tracked while nothing else is")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.ok(W.pinned[2] and W.pinned[2].x == loop[3].x, "ours: moved on to the next stop")
	-- A quest tracked (not a waypoint): pinned, but super-track left to the quest.
	W.tracked, W.anything = false, true
	F.Step(false)
	T.ok(W.tracked == false, "something else super-tracked: not taken")
	-- Another addon sets its waypoint over ours: we let go, and don't clear theirs.
	W.way = { uiMapID = 1429, position = { x = 0.1, y = 0.1 } }
	Fire("USER_WAYPOINT_UPDATED")
	settings.followLoop = false
	local n = #W.pinned
	F.Changed()
	T.eq(#W.pinned, n, "off after another addon took the waypoint: theirs not cleared")
	-- A map that takes no waypoint: no call.
	settings.followLoop, W.way, W.can = true, nil, false
	n = #W.pinned
	T.eq(F.Step(false), nil, "CanSetUserWaypointOnMap false: no pin")
	T.eq(#W.pinned, n, "no call")
	T.eq(#W.printed, 1, "still one chat line")
	rawset(_G, "C_SuperTrack", nil)
end)

-- Round 2 (M9): after a /reload (or a relog) the game still has the user waypoint the loop set, but
-- GatherFollow.lua's `mine` starts false, so its own pin read as another addon's: Loop on Minimap
-- stayed paused and said "another waypoint is set". Now the pin is known again from where it was
-- saved for the character (Store.Slot("followPin")). (Round 2 fix FOLLOW-ADOPT-ON-STOP: only by the
-- saved spot. Store.Slot answers whenever the character's GUID does, so a pin set by a gather is
-- always saved; a waypoint on a stop with nothing saved is another addon's, below.)
T.case("M9: after a reload the loop's own pin is still its own; a foreign one still pauses", function()
	for _, saved in ipairs({ true }) do
		profs = { { 182, 50 } }
		local ns, Loop = Fresh()
		local char = {}
		if saved then
			ns.Store = { Slot = function(k) char[k] = type(char[k]) == "table" and char[k] or {} return char[k] end }
		end
		local F, W = Follow(ns)
		settings.followLoop = true
		local loop = Loop.For(100).loop
		C_Map.GetPlayerMapPosition = function() return { GetXY = function() return loop[2].x, loop[2].y end } end
		T.eq(F.Step(false), 2, "pinned before the reload")
		-- /reload: the file runs again (its locals fresh); the game's waypoint stays.
		EVENTS["UNIT_SPELLCAST_SUCCEEDED"], EVENTS["USER_WAYPOINT_UPDATED"], EVENTS["PLAYER_REGEN_ENABLED"] = nil, nil, nil
		load("GatherFollow.lua", ns)
		local F2 = ns.GatherFollow
		local n = #W.pinned
		local label = saved and "saved spot" or "a stop of the loop"
		T.eq(F2.Owner(), "ours", "known again by " .. label)
		Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
		T.eq(#W.printed, 0, "no 'paused' line for its own pin (" .. label .. ")")
		T.ok(#W.pinned > n and W.pinned[#W.pinned].x == loop[3].x, "it moves on to the next stop (" .. label .. ")")
		-- Turning it off clears its own pin after the reload.
		EVENTS["UNIT_SPELLCAST_SUCCEEDED"], EVENTS["USER_WAYPOINT_UPDATED"], EVENTS["PLAYER_REGEN_ENABLED"] = nil, nil, nil
		load("GatherFollow.lua", ns)
		settings.followLoop = false
		ns.GatherFollow.Changed()
		T.eq(W.way, nil, "off after a reload: its own pin cleared (" .. label .. ")")
		-- A waypoint the player placed, then a reload: still another's, never cleared or moved.
		W.way = { uiMapID = 100, position = { x = 0.33, y = 0.66 } }
		EVENTS["UNIT_SPELLCAST_SUCCEEDED"], EVENTS["USER_WAYPOINT_UPDATED"], EVENTS["PLAYER_REGEN_ENABLED"] = nil, nil, nil
		load("GatherFollow.lua", ns)
		settings.followLoop = true
		T.eq(ns.GatherFollow.Owner(), "other", "the player's own waypoint: another's (" .. label .. ")")
		n = #W.pinned
		ns.GatherFollow.Step(false)
		T.eq(#W.pinned, n, "not moved (" .. label .. ")")
		T.eq(#W.printed, 1, "paused, said once (" .. label .. ")")
		rawset(_G, "C_SuperTrack", nil)
		-- (The reloaded files' event frames go with this case.)
		EVENTS["UNIT_SPELLCAST_SUCCEEDED"], EVENTS["USER_WAYPOINT_UPDATED"], EVENTS["PLAYER_REGEN_ENABLED"] = nil, nil, nil
	end
end)

-- Round 2 fix (FOLLOW-ADOPT-ON-STOP, D10): with no saved spot of ours, another addon's waypoint on
-- the exact node of a stop of the kept loop is still another's: paused, one line, never moved.
T.case("D10: another addon's waypoint on a stop, nothing saved: paused, not adopted", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	local char = {}
	ns.Store = { Slot = function(k) char[k] = type(char[k]) == "table" and char[k] or {} return char[k] end }
	local F, W = Follow(ns)
	settings.followLoop = true
	local loop = Loop.For(100).loop
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return loop[2].x, loop[2].y end } end
	-- (Polestar pinned the node of stop 3.)
	W.way = { uiMapID = 100, position = { x = loop[3].x, y = loop[3].y } }
	T.eq(F.Owner(), "other", "on a stop, nothing saved: another's")
	local n = #W.pinned
	T.eq(F.Step(false), nil, "no pin over it")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.eq(#W.pinned, n, "never moved")
	T.eq(W.way.position.x, loop[3].x, "its waypoint kept")
	T.eq(#W.printed, 1, "paused, said once")
	settings.followLoop = false
	F.Changed()
	T.ok(W.way ~= nil, "off: theirs not cleared")
	rawset(_G, "C_SuperTrack", nil)
	-- (This case's event frames go with it.)
	EVENTS["UNIT_SPELLCAST_SUCCEEDED"], EVENTS["USER_WAYPOINT_UPDATED"], EVENTS["PLAYER_REGEN_ENABLED"] = nil, nil, nil
end)

T.case("M10: no solve inside the cast event; one re-solve after it; the pin doesn't jump", function()
	profs = { { 182, 50 } }
	local ns, Loop = Fresh()
	local F, W = Follow(ns)
	settings.followLoop = true
	local loop = Loop.For(100).loop
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return loop[2].x, loop[2].y end } end
	F.Step(false)
	local solves = 0
	local For = Loop.For
	Loop.For = function(...) solves = solves + 1 return For(...) end
	-- A new spot saved with the gather (GatherFinds forgets the loop): the event only reads it.
	Loop.Forget()
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.eq(solves, 0, "Loop.For not called inside UNIT_SPELLCAST_SUCCEEDED")
	local pinned = W.pinned[#W.pinned]
	T.ok(pinned and pinned.x == loop[3].x, "the kept loop's next stop pinned at once")
	T.run(0.1)
	T.eq(solves, 1, "one re-solve right after the event")
	local last = W.pinned[#W.pinned]
	local z = ns.GatherZones[100]
	local d = math.sqrt(((last.x - pinned.x) * z.w) ^ 2 + ((last.y - pinned.y) * z.h) ^ 2)
	T.ok(d < 1, ("after it: the stop nearest the one pinned (%.1f yd away)"):format(d))
	T.run(1)
	T.eq(solves, 1, "nothing more: not rescheduled")
	-- In a fight: queued until it ends.
	Loop.Forget()
	fighting = true
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
	T.run(0.1)
	T.eq(solves, 1, "in a fight: not worked out")
	fighting = false
	Fire("PLAYER_REGEN_ENABLED")
	T.run(0.1)
	T.eq(solves, 2, "after the fight: once")
	Loop.For = For
	rawset(_G, "C_SuperTrack", nil)
end)

T.case("M10 key: a skill-up that turns no node's color keeps the loop; one that does, re-solves", function()
	profs = { { 182, 60 } }
	local _, Loop = Fresh()
	Loop.For(100)
	T.ok(not Loop.Stale(100), "solved: kept")
	profs = { { 182, 61 } }
	Fire("SKILL_LINES_CHANGED")
	T.ok(not Loop.Stale(100), "60 -> 61 (Testbloom green, Highweed not yet: keep their colors): still kept")
	profs = { { 182, 100 } }
	Fire("SKILL_LINES_CHANGED")
	T.ok(Loop.Stale(100), "100: Highweed can be gathered now: worked out again")
end)

T.case("M4: an off-map player gives no start; the key flips from away to here", function()
	profs = { { 182, 50 } }
	local _, Loop = Fresh()
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return 1.4, 0.5 end } end
	C_Map.GetBestMapForUnit = function() return 200 end
	T.eq(Loop.PlayerOn(100), nil, "off the map's square: no start")
	C_Map.GetPlayerMapPosition = function() return { GetXY = function() return 0.98, 0.5 end } end
	T.eq(Loop.PlayerOn(100), nil, "inside the square but the game puts the player in zone 200: no start")
	local key = Loop.KeyFor(100)
	T.ok(key:sub(-4) == "away", "the key says away")
	local seen
	local Solve = Loop.Solve
	Loop.Solve = function(stops, w, h, max, from) seen = from return Solve(stops, w, h, max, from) end
	Loop.For(100)
	T.eq(seen, nil, "Solve given no start")
	C_Map.GetBestMapForUnit = function() return 100 end
	T.ok(Loop.PlayerOn(100) ~= nil, "in the zone: a start")
	T.ok(Loop.KeyFor(100):sub(-4) == "here" and Loop.Stale(100), "the key says here: worked out again once")
	Loop.For(100)
	T.ok(seen and seen.x == 0.98, "solved from the player's spot")
	T.ok(not Loop.Stale(100), "then kept")
	Loop.Solve = Solve
end)

-- Round 2 (M2): proflost.py's edge_filter keeps a point near a map edge when it is on the zone's own
-- ground (on_ground) and drops it otherwise. The runtime dropped every point within 0.005 of an edge,
-- so the zone's own spawns there never joined the loop. Now the data's word stands.
T.case("M2: a data point near the map edge that the data kept joins the loop's points", function()
	profs = { { 182, 50 } }
	local data = {}
	for k, v in pairs(WORLD) do data[k] = v end
	data.GatherZones = { [100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = {
		[10] = { 3, P(0.003, 0.5) .. P(0.5, 0.5) .. P(0.5, 0.997) } } } }
	local _, Loop = Fresh(data)
	local pts = Loop.Points(100)
	local left, bottom = false, false
	for _, p in ipairs(pts) do
		if p.x < 0.005 then left = true end
		if p.y > 0.995 then bottom = true end
	end
	T.eq(#pts, 3, "all three data points")
	T.ok(left and bottom, "the two near the edges among them")
end)

-- 2026-12-15, owner (screenshot of the loop button's tooltip): "add in a <Zone> and underneath it show
-- the amount of nodes that typically spawn for the materials that are gathered there". On the REAL
-- gathering data (DaylightRecipes_GatherData/Gather.lua): Elwynn Forest (1429) with Herbalism and Mining,
-- the zone's name and "Spawn Points" under On, then each herb and ore with its spawn points (the data's
-- points of the nodes giving it, as the Gathering page's "n spawns"); Skinning's beasts and fishing never;
-- a map with no zone in the data (Eastern Kingdoms, 1415): no zone line, no numbers. Fails on the old
-- code (the tooltip was the title and On only).
T.case("2026-12-15 the loop button's tooltip: the zone shown, then each herb and ore's spawn points (real data)", function()
	local real = {}
	local f = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@Gather.lua"))("DaylightRecipes_GatherData", real)
	profs = { { 182, 1 }, { 186, 1 }, { 393, 1 } }
	local ns = Fresh(real)
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Set = function(k, v) settings[k] = v return true end
	local NAMES = { [765] = "Silverleaf", [2447] = "Peacebloom", [2449] = "Earthroot", [2770] = "Copper Ore",
		[2771] = "Tin Ore", [785] = "Mageroyal", [2450] = "Briarthorn", [3820] = "Stranglekelp" }
	ns.ItemNameOf = function(id) return NAMES[id] end
	C_Map.GetMapInfo = function(id) return ({ [1429] = { name = "Elwynn Forest" }, [1415] = { name = "Eastern Kingdoms" } })[id] end
	local lines = {}
	GameTooltip = { SetOwner = function() lines = {} end, Show = function() end, Hide = function() end,
		IsOwned = function() return true end,
		AddLine = function(_, text, r, g, b) lines[#lines + 1] = { text, nil, r, g, b } end,
		AddDoubleLine = function(_, l, rt, r, g, b) lines[#lines + 1] = { l, rt, r, g, b } end }
	local map = FakeMap(1429)
	local box = NewObj("Frame", nil, UIParent)
	function map.GetCanvasContainer() return box end
	Fire("PLAYER_LOGIN")
	local b = ns.GatherMap.Button()
	b:GetScript("OnEnter")(b)
	T.eq(lines[1][1], "Gathering Loop on Map", "title")
	T.eq(lines[2][1], "On", "On")
	local at
	for i, l in ipairs(lines) do if l[1] == "Elwynn Forest" then at = i end end
	T.ok(at ~= nil, "the zone the map shows, by name")
	T.eq(at and lines[at][2], "Spawn Points", "beside it: what the numbers are (spawn points, not up at once)")
	local by = {}
	for i = (at or #lines) + 1, #lines do by[lines[i][1]] = lines[i][2] end
	-- (Gather.lua's Elwynn nodes, each material's every node: Peacebloom 1618 48 + Wilted Peacebloom 656160
	-- 9; Silverleaf 1617 80 + Stunted Silverleaf 656161 14; Earthroot 1619 37; Copper Ore: Copper Vein 1731
	-- 107.3 + Poor Copper Vein 562111 7, rounded as the Gathering page rounds.)
	T.eq(by["Peacebloom"], "57", "Peacebloom 57")
	T.eq(by["Silverleaf"], "94", "Silverleaf 94")
	T.eq(by["Earthroot"], "37", "Earthroot 37")
	T.eq(by["Copper Ore"], "114", "Copper Ore 114")
	for name in pairs(by) do T.ok(not name:find("Leather") and not name:find("Hide"), "no Skinning row (" .. name .. ")") end
	-- A map the data has no zone for: nothing said.
	map.mapID = 1415
	b:GetScript("OnEnter")(b)
	T.eq(#lines, 2, "Eastern Kingdoms: the title and On only")
	-- No Mining: no ore line.
	profs = { { 182, 1 } }
	Fire("SKILL_LINES_CHANGED")
	map.mapID = 1429
	b:GetScript("OnEnter")(b)
	local ore = false
	for _, l in ipairs(lines) do if l[1] == "Copper Ore" then ore = true end end
	T.ok(not ore, "Herbalism only: no Copper Ore")
	GameTooltip, ns.Set = nil, nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- 2026-12-15: OpenMap's buttons along the map's edge are the ones the owner's screenshot shows; OpenMap
-- lets another addon put a switch in its menu that the player can star onto that edge
-- (OpenMapAPI.RegisterMenuToggle, OpenMap API.lua:108-131). Registered once, with a gathering
-- profession; its get and set are Gathering Loop on Map; OpenMap is told again when the switch changes
-- (RefreshMenuToggles, version 5), not on every draw.
T.case("2026-12-15 OpenMap: Gathering Loop on Map as a switch in OpenMap's menu", function()
	local specs, refreshed = {}, 0
	OpenMapAPI = { version = 7,
		RegisterMenuToggle = function(owner, spec) specs[#specs + 1] = { owner = owner, spec = spec } end,
		RefreshMenuToggles = function() refreshed = refreshed + 1 end }
	profs = {}
	local ns = Fresh()
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Set = function(k, v) settings[k] = v return true end
	local map = FakeMap(100)
	local box = NewObj("Frame", nil, UIParent)
	function map.GetCanvasContainer() return box end
	Fire("PLAYER_LOGIN")
	T.eq(#specs, 0, "no Herbalism or Mining: not in OpenMap's menu")
	profs = { { 186, 1 } }
	Fire("SKILL_LINES_CHANGED")
	T.eq(#specs, 1, "Mining learned: registered")
	Fire("SKILL_LINES_CHANGED")
	T.eq(#specs, 1, "once")
	local sp = specs[1] and specs[1].spec or {}
	T.eq(specs[1] and specs[1].owner, "DaylightRecipes", "under Glowey's Recipes' name")
	T.eq(sp.id, "mapLoop", "id")
	T.eq(sp.label, "Gathering Loop on Map", "its label: the setting's")
	T.eq(sp.icon, ns.GatherMap.BUTTON_ICON, "the button's icon")
	T.eq(sp.get(), true, "get: on")
	sp.set(false)
	T.eq(settings.mapLoop, false, "set false: Gathering Loop on Map off")
	T.eq(sp.get(), false, "get: off")
	local before = refreshed
	ns.GatherMap.Refresh()
	ns.GatherMap.Refresh()
	T.eq(refreshed, before, "drawn again with nothing changed: OpenMap not told")
	ns.GatherMap.Button():Click()
	T.eq(settings.mapLoop, true, "our button: on")
	T.eq(refreshed, before + 1, "OpenMap told once")
	OpenMapAPI, ns.Set = nil, nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

C_Map, GetProfessions, GetProfessionInfo, InCombatLockdown = nil, nil, nil, nil
return T.done() .. (TIMING or "")
