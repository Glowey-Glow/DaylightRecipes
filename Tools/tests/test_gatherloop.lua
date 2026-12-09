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
-- luacheck: globals EVENTS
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
	GatherLoot = { g1 = { 1, 100, 1 }, g2 = { 2, 100, 1 }, m1 = { 3, 100, 1 } },
	GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" }, [11] = { 100, "g2", 182, "Highweed" },
		[12] = { 1, "m1", 186, "Test Vein" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = {
			[10] = { 36, Patch(0.2, 0.2) .. Patch(0.5, 0.2) .. Patch(0.8, 0.2) .. Patch(0.2, 0.8) },
			[11] = { 3, P(0.9, 0.9) .. P(0.91, 0.9) .. P(0.92, 0.9) },
			[12] = { 2, P(0.5, 0.5) .. P(0.51, 0.5) } } },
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
	T.eq(select(1, ns.GatherMap.Drawn()), 0, "in a fight: nothing worked out")
	fighting = false
	p:OnMapChanged()
	T.ok(select(1, ns.GatherMap.Drawn()) > 0, "after it: drawn")
	fighting = true
	p:OnMapChanged()
	T.ok(select(1, ns.GatherMap.Drawn()) > 0, "in a fight, a loop worked out before is drawn")
	fighting = false
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("on the real data: Elwynn Forest at Herbalism and Mining 1, worked out in a burst", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	profs = { { 182, 1 }, { 186, 1 } }
	local _, Loop = Fresh(data)
	local t0 = os.clock()
	local res = Loop.For(1429)
	local took = os.clock() - t0
	T.ok(res and #res.loop >= 10, ("a loop of stops (%d)"):format(res and #res.loop or 0))
	T.ok(res.length <= 6000, ("at most 6000 yards (%d)"):format(res.length))
	T.ok(took < 0.2, ("under 0.2 s in this test's Lua, data index included (%.3f s)"):format(took))
	-- The worst case: Herbalism and Mining 1 in every open zone, each a burst of tens of milliseconds.
	local worst, at = 0, nil
	for zone, z in pairs(data.GatherZones) do
		if not z.inst then
			Loop.Forget()
			local c = os.clock()
			Loop.For(zone)
			local d = os.clock() - c
			if d > worst then worst, at = d, zone end
		end
	end
	T.ok(worst < 0.1, ("the slowest zone (%s) under 0.1 s: %.3f s"):format(tostring(at), worst))
	TIMING = (" (Elwynn %.3f s, slowest zone %s %.3f s)"):format(took, tostring(at), worst)
end)

C_Map, GetProfessions, GetProfessionInfo, InCombatLockdown = nil, nil, nil, nil
return T.done() .. (TIMING or "")
