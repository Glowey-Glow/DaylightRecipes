-- The gathering loop's lines along the ground (GatherTerrain.lua, 2026-12-09, owner item 2, M1), on the
-- real files and the real gathering data. Before: every loop edge was a straight line between stops,
-- and Stonetalon Mountains' herb loop ran 24% of its length over 50-yard cells with no spawn of
-- anything within one cell (the audit's cross.py, the same measure as here). Now: the line follows
-- the spawns' ground (A* over PL Terrain's grid), every stop on it in order, worked out in a job
-- spread over frames whose frame hides when it ends; a map change cancels it.
-- luacheck: globals ADDON_ROOT C_Map GetProfessions GetProfessionInfo WorldMapFrame
-- luacheck: globals MapCanvasDataProviderMixin CreateFromMixins InCombatLockdown IsInInstance issecretvalue EVENTS TIMING
-- luacheck: read globals T Fire NewObj UIParent
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local DATA = {}
load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", DATA)

local function P(x, y)   -- one point, as the data writes it (base 92)
	local function d(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(1)
end

local herb = 300
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Herbalism", "icon", herb, 300, 0, 0, 182 end end
local fighting = false
InCombatLockdown = function() return fighting end
IsInInstance = function() return false end
issecretvalue = function() return false end

local settings
local function Fresh(data)
	settings = { mapLoop = true, mapDraw = true, mapFinds = true }
	local ns = { ok = true }
	for k, v in pairs(data or DATA) do ns[k] = v end
	ns.Get = function(k) return settings[k] end
	ns.Faction = function() return "A" end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.API = { Accent = function() return 0.2, 0.6, 1 end }
	ns.BagMarks = { Needs = function() return {} end }
	ns.GatherFinds = { Spots = function() return {} end, Version = function() return 0 end, Listen = function() end,
		All = function() return {} end }
	ns.GatherTips = { Color = function() return { 1, 1, 1 } end }
	C_Map = { GetBestMapForUnit = function() return 0 end, GetMapInfo = function() return {} end,
		GetPlayerMapPosition = function() return nil end }
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do EVENTS[e] = nil end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherTerrain.lua", ns)
	load("GatherMap.lua", ns)
	return ns
end

-- cross.py's measure: the share of a closed line's length (sampled every 10 yards) over 50-yard cells
-- with no spawn (creature or node) in the 3 x 3 cells round them, and the longest such run, in yards.
local function Rough(ns, zone, line)
	local z = ns.GatherZones[zone]
	local w, h = z.w, z.h
	local occ = {}
	for _, kind in ipairs({ "mobs", "nodes" }) do
		for _, row in pairs(z[kind] or {}) do
			for _, p in ipairs(ns.Gathering.Points(row[2])) do
				local cx, cy = math.floor(p[1] * w / 50), math.floor(p[2] * h / 50)
				for dx = -1, 1 do for dy = -1, 1 do occ[(cx + dx) * 65536 + cy + dy] = true end end
			end
		end
	end
	local n, total, rough, worst = #line, 0, 0, 0
	for i = 1, n do
		local a, b = line[i], line[i % n + 1]
		local d = math.sqrt(((a.x - b.x) * w) ^ 2 + ((a.y - b.y) * h) ^ 2)
		local k = math.max(1, math.floor(d / 10))
		local run = 0
		for j = 0, k - 1 do
			local t = (j + 0.5) / k
			local x, y = a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t
			if occ[math.floor(x * w / 50) * 65536 + math.floor(y * h / 50)] then
				run = 0
			else
				rough, run = rough + d / k, run + d / k
				if run > worst then worst = run end
			end
		end
		total = total + d
	end
	return rough / math.max(total, 1), worst, total
end

-- Every herb spawn of the zone as one point each (cross.py's input), merged and solved.
local function HerbLoop(ns, zone)
	local z = ns.GatherZones[zone]
	local pts = {}
	for entry, row in pairs(z.nodes or {}) do
		local node = ns.GatherNodes[entry]
		if node and node[3] == 182 then
			for _, p in ipairs(ns.Gathering.Points(row[2])) do
				pts[#pts + 1] = { x = p[1], y = p[2], value = 1, entry = entry, difficulty = 1 }
			end
		end
	end
	local L = ns.GatherLoop
	local stops = L.Merge(pts, z.w, z.h)
	if #stops > L.MAX_STOPS then
		table.sort(stops, function(a, b) return a.value > b.value end)
		for i = #stops, L.MAX_STOPS + 1, -1 do stops[i] = nil end
	end
	return L.Solve(stops, z.w, z.h, L.MAX_YD, nil), pts
end

T.case("a synthetic zone: the line takes the corridor of spawns, not the bare band", function()
	-- Zone 900, 2000 x 2000 yd: spawns at the top (y 0.1-0.2) and the bottom (y 0.8-0.9), nothing between
	-- but a corridor at x 0.9. Two stops at x 0.1, top and bottom: straight down crosses bare ground.
	local s = ""
	for i = 0, 40 do
		local x = 0.05 + i * 0.022
		s = s .. P(x, 0.15) .. P(x, 0.85)
	end
	for i = 0, 30 do s = s .. P(0.9, 0.15 + i * 0.0233) end
	local data = { GatherZones = { [900] = { map = 0, w = 2000, h = 2000, lo = 1, hi = 60, nodes = { [1] = { 1, s } } } },
		GatherNodes = { [1] = { 1, "g", 182, "Testbloom" } }, GatherLoot = { g = { 1, 100, 1 } } }
	local ns = Fresh(data)
	local Ter = ns.GatherTerrain
	local a, b = { x = 0.1, y = 0.15 }, { x = 0.1, y = 0.85 }
	local line = Ter.LoopPath(900, { a, b })
	T.ok(line and #line > 2, "a bent line, not one straight edge")
	T.ok(line[1].x == a.x and line[1].y == a.y and line[1].stop, "starts on the first stop")
	local sawB, farthest = false, 0
	for _, p in ipairs(line) do
		if p.stop and p.x == b.x and p.y == b.y then sawB = true end
		farthest = math.max(farthest, p.x)
	end
	T.ok(sawB, "the second stop is on it")
	T.ok(farthest > 0.8, ("it goes round by the corridor at x 0.9 (reaches x %.2f)"):format(farthest))
	local share = Rough(ns, 900, line)
	T.ok(share < 0.05, ("hardly any of it on bare ground (%.1f%%)"):format(share * 100))
end)

T.case("Stonetalon Mountains' herbs: 24% over bare ground straight, under 5% along the ground", function()
	local ns = Fresh()
	local STONETALON = 1442
	local res = HerbLoop(ns, STONETALON)
	local straight, worstStraight = Rough(ns, STONETALON, res.loop)
	T.ok(straight > 0.15, ("straight edges: %.1f%% over bare ground (the audit measured 24%%)"):format(straight * 100))
	local t0 = T.Clock()
	local line = ns.GatherTerrain.LoopPath(STONETALON, res.loop)
	local took = T.Clock() - t0
	-- (Timed: a slow read on a busy machine is calibrated and measured again, mocks.lua T.Timed.)
	local tookLimit
	took, tookLimit = T.Timed(0.3, function()
		local c = T.Clock()
		ns.GatherTerrain.LoopPath(STONETALON, res.loop)
		return T.Clock() - c
	end, took)
	local share, worst, len = Rough(ns, STONETALON, line)
	T.ok(share < 0.05, ("along the ground: %.1f%% over bare ground, %d yd in all"):format(share * 100, len))
	T.ok(worst <= 150, ("its longest bare crossing %d yd (straight: %d)"):format(worst, worstStraight))
	T.ok(took < tookLimit, ("worked out in %.3f s (lupa; the game runs it in slices; held to %.3f)"):format(took, tookLimit))
	TIMING = ("(Stonetalon herb path %.3f s, bare %.1f%% -> %.1f%%)"):format(took, straight * 100, share * 100)
end)

T.case("every zone with herbs: no bare crossing over 150 yd, under 8% bare, along the ground", function()
	local ns = Fresh()
	local bad = {}
	for zone, z in pairs(ns.GatherZones) do
		if not z.inst and z.w and z.nodes then
			local res, pts = HerbLoop(ns, zone)
			if #pts >= 4 and res.loop and #res.loop >= 2 then
				local line = ns.GatherTerrain.LoopPath(zone, res.loop)
				local share, worst = Rough(ns, zone, line)
				-- (Bare ground next to open ground costs 8 (PL's), two or more cells from it Terrain.FAR:
				-- the longest crossing left is Barrens' (1438, 144 yd). The plan's bound: 150 yd and 8%.)
				if worst > 150 or share > 0.08 then bad[#bad + 1] = ("%d: %.0f%%, %d yd"):format(zone, share * 100, worst) end
			end
		end
	end
	table.sort(bad)
	T.ok(#bad == 0, "zones over: " .. table.concat(bad, "; "))
end)

-- M1 (2026-12-09 round 2): the job's slices stay near SLICE_MS on a long winding leg. Before, the
-- straight-line shortcut tests (O(n^2) over the leg's cells) and the corner cutting never yielded,
-- so one long leg ran in a single slice (the verifier measured ~20 ms).
T.case("a long winding leg: the shortcut tests and corner cutting yield (no gap over a few ms)", function()
	-- Zone 901, 12000 x 12000 yd: a serpentine corridor of spawns, 12 rows joined at alternate ends.
	local s = ""
	for row = 0, 11 do
		local y = 0.04 + row * 0.08
		for i = 0, 225 do s = s .. P(0.05 + i * 0.004, y) end
		local x = (row % 2 == 0) and 0.95 or 0.05
		if row < 11 then for j = 1, 19 do s = s .. P(x, y + j * 0.004) end end
	end
	local data = { GatherZones = { [901] = { map = 0, w = 12000, h = 12000, lo = 1, hi = 60, nodes = { [1] = { 1, s } } } },
		GatherNodes = { [1] = { 1, "g", 182, "Testbloom" } }, GatherLoot = { g = { 1, 100, 1 } } }
	local ns = Fresh(data)
	local Ter = ns.GatherTerrain
	local g = Ter.Grid(901)
	local last, gap, ticks
	local function tick()
		local now = T.Clock()
		gap = math.max(gap, now - last)
		last = now
		ticks = ticks + 1
	end
	local function Leg()
		last, gap, ticks = T.Clock(), 0, 0
		-- (The garbage collector held for the measure: its pauses are no part of the job's slices.)
		collectgarbage("collect")
		collectgarbage("stop")
		local out = Ter.LoopPath(901, { { x = 0.05, y = 0.04 }, { x = 0.95, y = 0.92 } }, tick)
		gap = math.max(gap, T.Clock() - last)
		collectgarbage("restart")
		return out
	end
	local line = Leg()
	local firstTicks = ticks
	local gapLimit
	gap, gapLimit = T.Timed(0.008, function() Leg() return gap end, gap)
	ticks = firstTicks
	T.ok(line and #line > 20, ("a winding line (%d points)"):format(line and #line or 0))
	T.ok(ticks > 50, ("it yields along the way (%d times)"):format(ticks))
	T.ok(gap < gapLimit, ("longest stretch without a yield %.1f ms (SLICE_MS %d, held to %.1f ms)"):format(gap * 1000, Ter.SLICE_MS, gapLimit * 1000))
	TIMING = ("(winding leg: %d yields, longest stretch %.1f ms)"):format(ticks, gap * 1000)
	T.ok(type(g) == "table", "its grid")
end)

T.case("every stop sits on one of its own spawns", function()
	local ns = Fresh()
	local res, pts = HerbLoop(ns, 1442)
	local at = {}
	for _, p in ipairs(pts) do at[p.x .. ":" .. p.y] = true end
	local off = 0
	for _, s in ipairs(res.loop) do if not at[s.x .. ":" .. s.y] then off = off + 1 end end
	T.eq(off, 0, "stops between spawns (weighted middles)")
end)

-- The map case's job, from a fresh start: the provider drawn, the ground's line worked out a slice a frame.
local function MapJob()
	herb = 1
	local ns = Fresh()
	local canvas = NewObj("Frame", nil, UIParent)
	canvas.w, canvas.h = 1002, 668
	local map = { mapID = 1411, scale = 1, providers = {} }
	function map.GetCanvas() return canvas end
	function map.GetMapID(self) return self.mapID end
	function map.GetCanvasScale(self) return self.scale end
	function map.GetCanvasContainer() return canvas end
	function map.GetPinFrameLevelsManager() return { GetValidFrameLevel = function() return 2000 end } end
	function map.AddDataProvider(self, p) self.providers[#self.providers + 1] = p p:OnAdded(self) end
	MapCanvasDataProviderMixin = { OnAdded = function(self, m) self.owningMap = m end }
	CreateFromMixins = function(base) local t = {} for k, v in pairs(base) do t[k] = v end return t end
	WorldMapFrame = map
	Fire("PLAYER_LOGIN")
	local p = map.providers[1]
	p:RefreshAllData(true)
	local Loop, Ter = ns.GatherLoop, ns.GatherTerrain
	local res = Loop.For(1411)
	T.ok(res and #res.loop >= 3, "Durotar at Herbalism 1: a loop")
	local first = select(1, ns.GatherMap.Drawn())
	T.eq(first, #res.loop, "drawn at once: one straight line a stop")
	T.ok(Ter.Busy() and Ter.Driver():IsShown(), "the ground's line worked out in the background")
	-- (The job's frame: one slice a frame.)
	local slices, slowest = 0, 0
	while Ter.Busy() and slices < 1000 do
		local t0 = T.Clock()
		Ter.Driver().scripts.OnUpdate(Ter.Driver(), 0.016)
		slowest = math.max(slowest, T.Clock() - t0)
		slices = slices + 1
	end
	return { ns = ns, map = map, p = p, res = res, first = first, slices = slices, slowest = slowest }
end

T.case("the map: straight at once, the ground's line once the job ends; the job's frame hides; a map change cancels", function()
	-- (Timed: a slow slice on a busy machine is calibrated and the job run again fresh, mocks.lua T.Timed.)
	local job = MapJob()
	local best, sliceLimit = T.Timed(0.02, function()
		job.p:RemoveAllData()
		job = MapJob()
		return job.slowest
	end, job.slowest)
	local ns, map, p, res, first, slices, slowest = job.ns, job.map, job.p, job.res, job.first, job.slices, best
	local Ter = ns.GatherTerrain
	T.ok(not Ter.Busy(), ("done in %d slices"):format(slices))
	T.ok(not Ter.Driver():IsShown(), "the job's frame hidden when done (no OnUpdate left)")
	T.ok(slowest < sliceLimit, ("slowest slice %.1f ms (held to %.1f ms)"):format(slowest * 1000, sliceLimit * 1000))
	TIMING = ("slowest slice %.1f ms in %d"):format(slowest * 1000, slices)
	T.ok(type(res.path) == "table", "the loop has its path")
	T.ok(select(1, ns.GatherMap.Drawn()) > first, "redrawn along it: more, shorter lines")
	-- A new job, then the map changes: cancelled.
	res.path = nil
	p:RefreshAllData(true)
	T.ok(Ter.Busy(), "asked again")
	map.mapID = 4242
	p:OnMapChanged()
	T.ok(not Ter.Busy() and not Ter.Driver():IsShown(), "another map: the job stopped, its frame hidden")
	-- In a fight: none started.
	map.mapID = 1411
	fighting = true
	p:OnMapChanged()
	T.ok(not Ter.Busy(), "in a fight: no job")
	fighting = false
	p:RemoveAllData()
	T.ok(not Ter.Busy(), "map closed: none")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

C_Map, GetProfessions, GetProfessionInfo, InCombatLockdown, IsInInstance, issecretvalue = nil, nil, nil, nil, nil, nil
return T.done() .. " " .. (TIMING or "")
