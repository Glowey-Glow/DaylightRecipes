-- The gathering loop's lines along the ground (2026-12-09, owner item 2, M1). Professionally Lost's
-- Engine/Terrain.lua (by PinnoWasHere, ported and changed with its author's permission, 2026-12-04):
-- where a zone can be walked, guessed from where things spawn. Creatures, herbs and ore (the
-- gathering data's spawns, Glowey's Recipes: Gathering Data) and the player's own recorded spots
-- all sit on ground players reach, so 50-yard cells near them count as open; the rest (ridges,
-- cliffs, water) cost UNKNOWN times as much to cross, so a line crosses them only when nothing else
-- connects. A valley nothing spawns in reads as rough: it is a guess, as PL's header says.
-- Kept from PL: the static grid, its A* search over 8 neighbors with a binary heap, the straight-line
-- shortcut (a corner kept only where a straight line would cost more) and Chaikin corner cutting.
-- Left out: its footprint learning (a forever C_Timer.NewTicker), the other faction's towns (PL's
-- guide data, which never ships), the danger toll, and stop reordering by walking distance (phase 2,
-- owner decision D12: the stops keep GatherLoop's order; only the lines bend).
--
-- When: only for the loop the world map draws, in a bounded job spread over frames (Profit.lua's
-- driver: an OnUpdate that runs only while the job runs and hides itself when it ends, at most
-- SLICE_MS a frame). The straight lines are drawn at once and replaced when the path is ready. A
-- map change, the map closing or a fight cancels it (worked out again on the next draw).
local _, ns = ...
if not ns.ok then return end

local Terrain = {}
ns.GatherTerrain = Terrain

Terrain.CELL_YD = 50   -- grid cell size
Terrain.REACH = 1      -- cells round a spawn that count as open
Terrain.UNKNOWN = 8    -- cost of crossing a cell nothing spawns near, beside open ground
Terrain.FAR = 24       -- the same, farther from open ground (the middle of a long bare crossing)
Terrain.SLICE_MS = 3   -- the job's time a frame
Terrain.SMOOTH = 2     -- corner-cutting passes

local floor, sqrt = math.floor, math.sqrt

local function Now()
	local f = rawget(_G, "debugprofilestop")
	if type(f) == "function" then return f() end
	return os.clock() * 1000
end

-- ---------------------------------------------------------------------------------------------
-- The grid
-- ---------------------------------------------------------------------------------------------

local grids = {}   -- zone -> { key, grid }

-- `zone`'s grid: { cols, rows, cell, w, h, open = { [index] = true } }, or nil without data.
-- Kept per zone until the player's recorded spots change. `tick` (optional) may yield.
function Terrain.Grid(zone, tick)
	local G = ns.Gathering
	local zones = rawget(ns, "GatherZones")
	local z = type(zones) == "table" and zones[zone]
	if type(z) ~= "table" or z.inst or not (G and G.Points) then return nil end
	local F = ns.GatherFinds
	local key = tostring(F and F.Version and F.Version() or 0)
	local k = grids[zone]
	if k and k.key == key then return k.grid end
	local w, h, cell = z.w or 1000, z.h or 1000, Terrain.CELL_YD
	local cols, rows = math.max(1, math.ceil(w / cell)), math.max(1, math.ceil(h / cell))
	local open, reach = {}, Terrain.REACH
	local function mark(x, y)
		local cx, cy = floor(x * w / cell), floor(y * h / cell)
		for dy = -reach, reach do
			for dx = -reach, reach do
				local c, r = cx + dx, cy + dy
				if c >= 0 and r >= 0 and c < cols and r < rows and dx * dx + dy * dy <= reach * reach then
					open[r * cols + c] = true
				end
			end
		end
	end
	for _, kind in ipairs({ "mobs", "nodes" }) do
		for _, row in pairs(z[kind] or {}) do
			for _, p in ipairs(G.Points(row[2])) do mark(p[1], p[2]) end
			if tick then tick() end
		end
	end
	for _, list in pairs(F and F.Spots and F.Spots(zone) or {}) do
		for _, p in ipairs(list) do mark(p[1], p[2]) end
	end
	-- (Each bare cell's cost: UNKNOWN next to open ground, FAR more where open ground is farther:
	-- a long bare crossing costs more than its length, so a line goes round where it can.)
	local cost = {}
	local frontier = {}
	for i in pairs(open) do frontier[#frontier + 1] = i end
	local depth = 0
	while #frontier > 0 and depth < 2 do
		depth = depth + 1
		local nextF = {}
		for _, i in ipairs(frontier) do
			local c, r = i % cols, floor(i / cols)
			for dy = -1, 1 do
				for dx = -1, 1 do
					local nc, nr = c + dx, r + dy
					if nc >= 0 and nr >= 0 and nc < cols and nr < rows then
						local j = nr * cols + nc
						if not open[j] and not cost[j] then
							cost[j] = depth
							nextF[#nextF + 1] = j
						end
					end
				end
			end
		end
		frontier = nextF
		if tick then tick() end
	end
	local g = { cols = cols, rows = rows, cell = cell, w = w, h = h, open = open, near = cost }
	grids[zone] = { key = key, grid = g }
	return g
end

function Terrain.Forget() grids = {} end

local function cellOf(g, p)
	local c = math.min(g.cols - 1, math.max(0, floor(p.x * g.w / g.cell)))
	local r = math.min(g.rows - 1, math.max(0, floor(p.y * g.h / g.cell)))
	return r * g.cols + c
end

-- Whether a zone-map point (0-1) is on open ground.
function Terrain.Open(g, x, y) return g.open[cellOf(g, { x = x, y = y })] == true end

local function cellCost(g, i)
	if g.open[i] then return 1 end
	if g.near[i] == 1 then return Terrain.UNKNOWN end
	return Terrain.FAR
end

-- Binary heap of { cost, index }.
local function push(heap, cost, i)
	local n = #heap + 1
	heap[n] = { cost, i }
	while n > 1 do
		local up = floor(n / 2)
		if heap[up][1] <= heap[n][1] then break end
		heap[up], heap[n] = heap[n], heap[up]
		n = up
	end
end

local function pop(heap)
	local top, n = heap[1], #heap
	local last = heap[n]
	heap[n] = nil
	n = n - 1
	if n == 0 then return top end
	heap[1] = last
	local i = 1
	while true do
		local l, r, m = 2 * i, 2 * i + 1, i
		if l <= n and heap[l][1] < heap[m][1] then m = l end
		if r <= n and heap[r][1] < heap[m][1] then m = r end
		if m == i then break end
		heap[i], heap[m] = heap[m], heap[i]
		i = m
	end
	return top
end

local STEPS = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
	{ 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 } }

-- A* from cell `from` to cell `to` (yards, the straight distance at open cost as the estimate):
-- cost and previous-cell tables.
local function search(g, from, to, tick)
	local cols, rows, cell = g.cols, g.rows, g.cell
	local tc, tr = to % cols, floor(to / cols)
	local function guess(i)
		local c, r = i % cols, floor(i / cols)
		return sqrt((c - tc) ^ 2 + (r - tr) ^ 2) * cell
	end
	local cost, prev, heap = { [from] = 0 }, {}, {}
	push(heap, guess(from), from)
	local pops = 0
	while #heap > 0 do
		local top = pop(heap)
		local i = top[2]
		local d = cost[i]
		if top[1] <= d + guess(i) + 1e-6 then
			if i == to then break end
			local c, r = i % cols, floor(i / cols)
			local here = cellCost(g, i)
			for _, s in ipairs(STEPS) do
				local nc, nr = c + s[1], r + s[2]
				if nc >= 0 and nr >= 0 and nc < cols and nr < rows then
					local j = nr * cols + nc
					local nd = d + s[3] * cell * (here + cellCost(g, j)) / 2
					if not cost[j] or nd < cost[j] then
						cost[j], prev[j] = nd, i
						push(heap, nd + guess(j), j)
					end
				end
			end
			pops = pops + 1
			if tick and pops % 100 == 0 then tick() end
		end
	end
	return cost, prev
end

-- True when the straight line between two cells costs no more than `spent`, what the searched
-- path between them costs: the line crosses nothing the path went round.
local function clear(g, i, j, spent)
	local c1, r1 = i % g.cols, floor(i / g.cols)
	local c2, r2 = j % g.cols, floor(j / g.cols)
	local steps = math.max(math.abs(c2 - c1), math.abs(r2 - r1)) * 2
	local len = sqrt((c2 - c1) ^ 2 + (r2 - r1) ^ 2) * g.cell
	local total = (cellCost(g, i) + cellCost(g, j)) / 2
	for k = 1, steps - 1 do
		local t = k / steps
		local c = floor(c1 + (c2 - c1) * t + 0.5)
		local r = floor(r1 + (r2 - r1) * t + 0.5)
		total = total + cellCost(g, r * g.cols + c)
	end
	-- (The search's diagonal step is 1.4142, a hair under the root of two.)
	return total * len / steps <= spent * 1.001
end

-- The walking line from `a` to `b` (zone-map points): { { x, y } }, without `a`, ending at `b`.
-- Corners are kept only where a straight line would cost more than the path.
function Terrain.Path(g, a, b, tick)
	local from, to = cellOf(g, a), cellOf(g, b)
	if from == to then return { { x = b.x, y = b.y } } end
	local cost, prev = search(g, from, to, tick)
	local cells = { to }
	while cells[#cells] ~= from and prev[cells[#cells]] do cells[#cells + 1] = prev[cells[#cells]] end
	local path = {}
	for k = #cells, 1, -1 do path[#path + 1] = cells[k] end
	local out, anchor = {}, 1
	while anchor < #path do
		local far = anchor + 1
		for k = #path, anchor + 2, -1 do
			if clear(g, path[anchor], path[k], (cost[path[k]] or 0) - (cost[path[anchor]] or 0)) then far = k break end
			-- (Each shortcut test walks the line cell by cell: a long leg yields between them, M1.)
			if tick then tick() end
		end
		if far < #path then
			local i = path[far]
			out[#out + 1] = { x = (i % g.cols + 0.5) * g.cell / g.w, y = (floor(i / g.cols) + 0.5) * g.cell / g.h }
		end
		anchor = far
	end
	out[#out + 1] = { x = b.x, y = b.y }
	return out
end

-- Rounds the corners of a closed walking line (Chaikin's corner cutting). Stops stay put; a corner
-- is cut only where both new points are on open ground and the corner itself was.
function Terrain.Smooth(g, path, passes, tick)
	for _ = 1, passes or Terrain.SMOOTH do
		local n = #path
		if n < 3 then return path end
		local out = {}
		for i = 1, n do
			if tick and i % 64 == 0 then tick() end
			local prev, p, nextp = path[(i - 2) % n + 1], path[i], path[i % n + 1]
			if p.stop or not Terrain.Open(g, p.x, p.y) then
				out[#out + 1] = p
			else
				local a = { x = p.x + (prev.x - p.x) * 0.25, y = p.y + (prev.y - p.y) * 0.25 }
				local b = { x = p.x + (nextp.x - p.x) * 0.25, y = p.y + (nextp.y - p.y) * 0.25 }
				if Terrain.Open(g, a.x, a.y) and Terrain.Open(g, b.x, b.y) then
					out[#out + 1] = a
					out[#out + 1] = b
				else
					out[#out + 1] = p
				end
			end
		end
		path = out
	end
	return path
end

-- The closed walking line round `loop` (its stops in order) on `zone`'s ground: { { x, y, stop } },
-- starting at the first stop, every stop on it in order. Nil without a grid.
function Terrain.LoopPath(zone, loop, tick)
	if type(loop) ~= "table" or #loop < 2 then return nil end
	local g = Terrain.Grid(zone, tick)
	if not g then return nil end
	local n = #loop
	local out = { { x = loop[1].x, y = loop[1].y, stop = true } }
	for i = 1, n do
		-- (Two stops: there and back, each way along the ground.)
		local a, b = loop[i], loop[i % n + 1]
		local leg = Terrain.Path(g, a, b, tick)
		for k = 1, #leg - 1 do out[#out + 1] = leg[k] end
		if i < n then out[#out + 1] = { x = b.x, y = b.y, stop = true } end
		if tick then tick() end
	end
	return Terrain.Smooth(g, out, nil, tick)
end

-- ---------------------------------------------------------------------------------------------
-- The job, spread over frames
-- ---------------------------------------------------------------------------------------------

local co, want, driver, sliceFrom
local function Combat() return InCombatLockdown and InCombatLockdown() or false end

local function Tick()
	if Now() - sliceFrom > Terrain.SLICE_MS then coroutine.yield() end
end

-- Stops the job under way (a map change, the map closing, a fight).
function Terrain.Cancel()
	co, want = nil, nil
	if driver then driver:Hide() end
end

-- Whether a job is under way (tests).
function Terrain.Busy() return co ~= nil end

-- Works out `res.path` (GatherLoop's result for `zone`) in the background, then calls `done`. Nothing
-- when it is there already or the same loop is being worked on.
function Terrain.Want(zone, res, done)
	if type(res) ~= "table" or res.path ~= nil or Combat() then return false end
	if co and want == res then return true end
	Terrain.Cancel()
	want = res
	local c
	c = coroutine.create(function()
		local path = Terrain.LoopPath(zone, res.loop, Tick)
		if co == c then res.path = path or false end
	end)
	co = c
	if not driver then
		driver = CreateFrame("Frame")
		driver:Hide()
		driver:SetScript("OnUpdate", function(self)
			local c2 = co
			if not c2 or Combat() then
				Terrain.Cancel()
				return self:Hide()
			end
			sliceFrom = Now()
			local ok, err = coroutine.resume(c2)
			if not ok then
				Terrain.Cancel()
				if geterrorhandler then geterrorhandler()(err) end
				return
			end
			if coroutine.status(c2) == "dead" then
				local finished = want
				co, want = nil, nil
				self:Hide()
				if finished and finished.path and Terrain.onDone then pcall(Terrain.onDone) end
			end
		end)
	end
	Terrain.onDone = done
	driver:Show()
	return true
end

-- The job's frame (tests: whether it is shown).
function Terrain.Driver() return driver end

if ns.GatherFinds and ns.GatherFinds.Listen then
	ns.GatherFinds.Listen(function() Terrain.Forget() end)
end
