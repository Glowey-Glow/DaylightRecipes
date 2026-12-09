-- The gathering loop: a walk round the herb and ore spots of one zone, drawn on the world map
-- (GatherMap.lua). Professionally Lost's gathering loop (its Engine/Route.lua, by PinnoWasHere, used
-- and changed with its author's permission, 2026-12-04): spawns within CLUSTER_YD share a stop, the
-- loop is a nearest-neighbor tour improved by 2-opt over each stop's nearest neighbors (and Or-opt on
-- small loops), then pruned (a stop whose detour costs far more yards per find than the loop's
-- average goes), and a loop longer than MAX_YD is built round the densest disc of stops that fits
-- (near the player when the player is on that map). Left out of the port: its walkable-ground grid
-- (a forever ticker), its ring layout, grind spots and the minimap drawing (a per-frame follow).
--
-- Which spots: the zone's herb and ore nodes (the gathering data's points, Glowey's Recipes: Gathering
-- Data, read through Gathering.lua; plus the player's own spots, GatherFinds.lua) that a gathering
-- profession of the player's can take now (skill reached). When a kept route or the queue needs what
-- some of them give (BagMarks.lua's needs), only those, each spawn worth its chance of the item;
-- else the ones that still give skill (orange whole, yellow 0.75, green 0.1: Gathering.lua's guide
-- weights). None: no loop.
--
-- Worked out when the map shows a zone (a bounded burst: at most MAX_STOPS stops, a few
-- milliseconds), kept per zone until the skills, the needs or the spots change. Nothing runs between.
local _, ns = ...
if not ns.ok then return end

local Loop = {}
ns.GatherLoop = Loop

Loop.PRUNE = 2.0       -- drop a stop costing over this many times the average yards per find
Loop.MIN_POINTS = 4    -- never prune below this
Loop.MAX_YD = 6000     -- longest loop worth walking round
Loop.NEAR_START_YD = 1500  -- a dense patch this far from the player counts half when picking where to loop
Loop.CLUSTER_YD = 60   -- spawns within this of a stop join that stop
Loop.FIT_TRIES = 6     -- loops tried when sizing the disc a capped loop covers
Loop.FIT_AIM = 0.92    -- each try aims at this share of the cap
Loop.FIT_LOW = 0.8     -- a loop this share of the cap or more fits well enough
Loop.NEIGHBORS = 8     -- 2-opt tries each stop's nearest few
Loop.OR_OPT_MAX = 120  -- Or-opt only on loops up to this many stops
Loop.MAX_STOPS = 200   -- the richest stops kept for the solve (a few tens of ms at most)
Loop.WEIGHT = { 1, 0.75, 0.1 }   -- orange, yellow, green: what a find is worth while leveling

local HERB, MINE = 182, 186
local sqrt, floor = math.sqrt, math.floor

local function dist(a, b, w, h)
	local dx, dy = (a.x - b.x) * w, (a.y - b.y) * h
	return sqrt(dx * dx + dy * dy)
end

-- The length of a closed loop, in yards.
function Loop.Length(t, w, h)
	local n, total = #t, 0
	if n < 2 then return 0 end
	for i = 1, n do total = total + dist(t[i], t[i % n + 1], w, h) end
	return total
end

local function nearestTour(points, w, h)
	local left, tour = {}, {}
	for i = 2, #points do left[#left + 1] = points[i] end
	tour[1] = points[1]
	while #left > 0 do
		local last, best, bestD = tour[#tour], 1, math.huge
		for i, p in ipairs(left) do
			local d = dist(last, p, w, h)
			if d < bestD then best, bestD = i, d end
		end
		tour[#tour + 1] = table.remove(left, best)
	end
	return tour
end

local function reverse(t, i, j)
	while i < j do
		t[i], t[j] = t[j], t[i]
		i, j = i + 1, j - 1
	end
end

-- Each stop's nearest few, closest first.
local function neighbors(t, w, h, k)
	local out = {}
	for _, p in ipairs(t) do
		local list = {}
		for _, q in ipairs(t) do
			if q ~= p then
				local d = dist(p, q, w, h)
				if #list < k or d < list[#list][2] then
					local at = #list + 1
					while at > 1 and list[at - 1][2] > d do at = at - 1 end
					table.insert(list, at, { q, d })
					if #list > k then list[#list] = nil end
				end
			end
		end
		local nb = {}
		for i, e in ipairs(list) do nb[i] = e[1] end
		out[p] = nb
	end
	return out
end

-- 2-opt: swap two edges whenever that shortens the loop, trying for each stop its nearest neighbors.
local function twoOpt(t, w, h)
	local n = #t
	if n < 4 then return end
	local pos = {}
	for i, p in ipairs(t) do pos[p] = i end
	local near = neighbors(t, w, h, Loop.NEIGHBORS)
	local improved, passes = true, 0
	while improved and passes < 30 do
		improved, passes = false, passes + 1
		for i = 1, n do
			local a, b = t[i], t[i % n + 1]
			local dab = dist(a, b, w, h)
			for _, c in ipairs(near[a]) do
				local dac = dist(a, c, w, h)
				if dac >= dab then break end
				local j = pos[c]
				local d = t[j % n + 1]
				if c ~= b and d ~= a then
					local delta = dac + dist(b, d, w, h) - dab - dist(c, d, w, h)
					if delta < -1e-6 then
						local lo, hi = i % n + 1, j
						if lo > hi then lo, hi = j + 1, i end
						reverse(t, lo, hi)
						for k = lo, hi do pos[t[k]] = k end
						improved = true
						break
					end
				end
			end
		end
	end
end

-- Or-opt: move runs of 1 to 3 stops to a cheaper place in the loop.
local function orOpt(t, w, h)
	local improved, moves = true, 0
	while improved and moves < 4 * #t do
		improved = false
		for len = 1, 3 do
			local n = #t
			if n < len + 3 then break end
			for i = 1, n do
				local first, last = i, i + len - 1
				if last > n then break end
				local prev, nextp = t[(first - 2) % n + 1], t[last % n + 1]
				local seg = {}
				for k = first, last do seg[#seg + 1] = t[k] end
				local removeGain = dist(prev, t[first], w, h) + dist(t[last], nextp, w, h) - dist(prev, nextp, w, h)
				local rest = {}
				for k = 1, n do
					if k < first or k > last then rest[#rest + 1] = t[k] end
				end
				local bestCost, bestAt, flip = removeGain - 1e-6, nil, false
				for k = 1, #rest do
					local p, q = rest[k], rest[k % #rest + 1]
					local base = dist(p, q, w, h)
					local fwd = dist(p, seg[1], w, h) + dist(seg[#seg], q, w, h) - base
					local bwd = dist(p, seg[#seg], w, h) + dist(seg[1], q, w, h) - base
					if fwd < bestCost then bestCost, bestAt, flip = fwd, k, false end
					if bwd < bestCost then bestCost, bestAt, flip = bwd, k, true end
				end
				if bestAt then
					if flip then reverse(seg, 1, #seg) end
					for k = #seg, 1, -1 do table.insert(rest, bestAt + 1, seg[k]) end
					for k = 1, n do t[k] = rest[k] end
					improved, moves = true, moves + 1
					break
				end
			end
			if improved then break end
		end
	end
end

-- Drops stops whose detour costs too many yards per find, then the costliest while the loop is longer
-- than `maxLength`; how many went.
local function prune(t, w, h, maxLength)
	local dropped = 0
	while #t > Loop.MIN_POINTS do
		local n, value = #t, 0
		for _, p in ipairs(t) do value = value + p.value end
		local average = Loop.Length(t, w, h) / math.max(value, 1e-6)
		local worst, worstRatio
		for i = 1, n do
			local prev, p, nextp = t[(i - 2) % n + 1], t[i], t[i % n + 1]
			local detour = dist(prev, p, w, h) + dist(p, nextp, w, h) - dist(prev, nextp, w, h)
			local ratio = detour / math.max(p.value, 1e-6)
			if not worstRatio or ratio > worstRatio then worst, worstRatio = i, ratio end
		end
		local long = maxLength and Loop.Length(t, w, h) > maxLength
		if worstRatio <= Loop.PRUNE * average and not long then break end
		table.remove(t, worst)
		dropped = dropped + 1
	end
	return dropped
end

-- The stops within `radius` yards of the one with the most value round it (a patch far from `from`,
-- the player, counts less).
local function densest(points, w, h, radius, from)
	local best, bestValue = nil, -1
	for _, c in ipairs(points) do
		local v = 0
		for _, p in ipairs(points) do
			if dist(c, p, w, h) <= radius then v = v + p.value end
		end
		if from then v = v / (1 + dist(c, from, w, h) / Loop.NEAR_START_YD) end
		if v > bestValue then best, bestValue = c, v end
	end
	local out = {}
	for _, p in ipairs(points) do
		if dist(best, p, w, h) <= radius then out[#out + 1] = p end
	end
	return out, best
end

-- (Or-opt costs about the cube of the stops: only the loop kept gets it, never each try of `fit`.)
local function tour(points, w, h, polish)
	local t = nearestTour(points, w, h)
	twoOpt(t, w, h)
	if polish and #t <= Loop.OR_OPT_MAX then orOpt(t, w, h) end
	return t
end

-- The loop round the densest disc of stops that fits `maxLength`: the longest that fits, else the
-- shortest tried.
local function fit(points, w, h, maxLength, from)
	local radius, lo, hi = maxLength / 5, nil, nil
	local best, bestLen, short, shortLen
	for _ = 1, Loop.FIT_TRIES do
		local stops, centre = densest(points, w, h, radius, from)
		local t = tour(stops, w, h)
		local len = Loop.Length(t, w, h)
		if len <= maxLength then
			if not best or len > bestLen then best, bestLen = t, len end
			if not hi or len >= Loop.FIT_LOW * maxLength then break end
			lo = radius
		else
			if not short or len < shortLen then short, shortLen = t, len end
			hi = radius
		end
		local reach = {}
		for i, p in ipairs(points) do reach[i] = dist(centre, p, w, h) end
		table.sort(reach)
		local want = floor(#t * Loop.FIT_AIM * maxLength / math.max(len, 1))
		local guess = reach[math.max(1, math.min(#reach, want))]
		if (lo and guess <= lo) or (hi and guess >= hi) then guess = ((lo or 0) + (hi or guess)) / 2 end
		radius = guess
	end
	return best or short
end

-- The loop through `stops` ({ x, y, value }, 0-1 on a zone map `w` x `h` yards): { loop, length,
-- dropped }. `from` ({ x, y }): the player, when on this map.
function Loop.Solve(stops, w, h, maxLength, from)
	maxLength = maxLength or Loop.MAX_YD
	if #stops < 2 then return { loop = { stops[1] }, length = 0, dropped = 0 } end
	local t = tour(stops, w, h)
	if maxLength and Loop.Length(t, w, h) > maxLength then t = fit(stops, w, h, maxLength, from) end
	prune(t, w, h, maxLength)
	twoOpt(t, w, h)
	if #t <= Loop.OR_OPT_MAX then orOpt(t, w, h) end
	return { loop = t, length = Loop.Length(t, w, h), dropped = #stops - #t }
end

-- Spawn points into stops: each point joins the richest stop within CLUSTER_YD (cells CLUSTER_YD
-- wide, so a point tests the 3 x 3 cells round its own). A stop sits at its points' weighted middle;
-- its value is theirs summed, its `difficulty` the best (lowest) of theirs.
function Loop.Merge(points, w, h)
	table.sort(points, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		if a.x ~= b.x then return a.x < b.x end
		return a.y < b.y
	end)
	local cell = Loop.CLUSTER_YD
	local grid, stops = {}, {}
	local r2 = cell * cell
	for _, p in ipairs(points) do
		local cx, cy = floor(p.x * w / cell), floor(p.y * h / cell)
		local best, bestD
		for dx = -1, 1 do
			for dy = -1, 1 do
				for _, s in ipairs(grid[(cx + dx) * 65536 + (cy + dy)] or {}) do
					local ex, ey = (s.lx - p.x) * w, (s.ly - p.y) * h
					local d = ex * ex + ey * ey
					if d <= r2 and (not bestD or d < bestD) then best, bestD = s, d end
				end
			end
		end
		if best then
			local v = best.value + p.value
			best.x = (best.x * best.value + p.x * p.value) / math.max(v, 1e-9)
			best.y = (best.y * best.value + p.y * p.value) / math.max(v, 1e-9)
			best.value = v
			best.spawns = best.spawns + 1
			if p.difficulty and (not best.difficulty or p.difficulty < best.difficulty) then best.difficulty = p.difficulty end
			best.entries[p.entry] = true
		else
			local s = { x = p.x, y = p.y, lx = p.x, ly = p.y, value = p.value, spawns = 1, difficulty = p.difficulty,
				entries = { [p.entry] = true } }
			local key = cx * 65536 + cy
			grid[key] = grid[key] or {}
			table.insert(grid[key], s)
			stops[#stops + 1] = s
		end
	end
	return stops
end

-- ---------------------------------------------------------------------------------------------
-- A zone's spots
-- ---------------------------------------------------------------------------------------------

-- What a node gives that is needed: { [item] = chance } from its loot rows (item, chance %, count).
local function NeededLoot(node, needed)
	local rows = ns.GatherLoot and node and ns.GatherLoot[node[2]]
	local value = 0
	for i = 1, #(rows or {}), 3 do
		local item, chance = rows[i], rows[i + 1]
		if needed[item] and type(chance) == "number" then value = value + chance / 100 end
	end
	return value
end

-- The points of `zone` worth walking to: { { x, y, value, entry, difficulty } }, and "need" or
-- "skill". `needed`: { [item] = true } (BagMarks' needs when left out); `skills`: { [line] = rank }
-- (the player's when left out).
function Loop.Points(zone, needed, skills)
	local G = ns.Gathering
	local z = G and G.Has() and ns.GatherZones and ns.GatherZones[zone]
	if not z or z.inst then return {}, nil end
	skills = skills or G.Skills()
	if not (skills[HERB] or skills[MINE]) then return {}, nil end
	if not needed then
		needed = {}
		for item in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do needed[item] = true end
	end
	local finds = ns.GatherFinds and ns.GatherFinds.Spots(zone) or {}
	-- Each node the player can take now: its points (the data's and the player's own), its worth.
	local entries = {}
	for entry in pairs(z.nodes or {}) do entries[entry] = true end
	for entry in pairs(finds) do entries[entry] = true end
	local takeable = {}
	for entry in pairs(entries) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		local line, need = node and node[3], node and node[1]
		if (line == HERB or line == MINE) and skills[line] and type(need) == "number" then
			local difficulty = G.Difficulty(skills[line], need)
			if difficulty >= 1 then takeable[#takeable + 1] = { entry = entry, node = node, difficulty = difficulty } end
		end
	end
	local function Gather(worth)
		local out = {}
		for _, t in ipairs(takeable) do
			local v = worth(t)
			if v > 0 then
				local data = z.nodes and z.nodes[t.entry]
				for _, p in ipairs(data and G.Points(data[2]) or {}) do
					out[#out + 1] = { x = p[1], y = p[2], value = v * (p[3] or 1), entry = t.entry, difficulty = t.difficulty }
				end
				for _, p in ipairs(finds[t.entry] or {}) do
					out[#out + 1] = { x = p[1], y = p[2], value = v, entry = t.entry, difficulty = t.difficulty }
				end
			end
		end
		return out
	end
	local pts = Gather(function(t) return NeededLoot(t.node, needed) end)
	if #pts > 0 then return pts, "need" end
	pts = Gather(function(t) return Loop.WEIGHT[t.difficulty] or 0 end)
	return pts, #pts > 0 and "skill" or nil
end

-- ---------------------------------------------------------------------------------------------
-- Kept answers
-- ---------------------------------------------------------------------------------------------

local kept = {}
local version = 0

-- What a zone's loop rests on: the skills, the needs, the player's spots.
local function KeyFor()
	local G = ns.Gathering
	local parts = { G and G.SkillKey and G.SkillKey() or "" }
	local items = {}
	for item in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do items[#items + 1] = item end
	table.sort(items)
	parts[#parts + 1] = table.concat(items, ",")
	parts[#parts + 1] = tostring(ns.GatherFinds and ns.GatherFinds.Version() or 0)
	return table.concat(parts, "|")
end

-- The player's spot on `zone`'s map, or nil.
local function PlayerOn(zone)
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetPlayerMapPosition) ~= "function" then return nil end
	local ok, pos = pcall(C.GetPlayerMapPosition, zone, "player")
	if not ok or type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
	local x, y = pos:GetXY()
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(x) or secret(y)) then return nil end
	if type(x) ~= "number" or type(y) ~= "number" or x == 0 then return nil end
	return { x = x, y = y }
end

-- `zone`'s loop: { loop = stops in order, length (yards), mode ("need"/"skill"), zone }, or nil.
-- Worked out once per zone and kept while what it rests on holds.
function Loop.For(zone)
	if type(zone) ~= "number" then return nil end
	local G = ns.Gathering
	if not (G and G.Available and G.Available()) then return nil end
	-- (Without Herbalism or Mining nothing is drawn, and the gathering data isn't loaded for it.)
	local sk = G.Skills and G.Skills() or {}
	if not (sk[182] or sk[186]) then return nil end
	local key = KeyFor()
	local k = kept[zone]
	if k and k.key == key then return k.result end
	local z = G.Has() and ns.GatherZones[zone]
	local result
	if z and not z.inst then
		local pts, mode = Loop.Points(zone)
		if mode then
			local w, h = z.w or 1000, z.h or 1000
			local stops = Loop.Merge(pts, w, h)
			if #stops > Loop.MAX_STOPS then
				table.sort(stops, function(a, b) return a.value > b.value end)
				for i = #stops, Loop.MAX_STOPS + 1, -1 do stops[i] = nil end
			end
			result = Loop.Solve(stops, w, h, Loop.MAX_YD, PlayerOn(zone))
			result.mode, result.zone = mode, zone
		end
	end
	kept[zone] = { key = key, result = result }
	version = version + 1
	return result
end

-- The loop kept for `zone` (nothing worked out): for a fight, when only drawing is allowed.
function Loop.Kept(zone)
	local k = kept[zone]
	return k and k.result or nil
end

function Loop.Forget(zone)
	if zone then kept[zone] = nil else kept = {} end
end

function Loop.Version() return version end

if ns.GatherFinds and ns.GatherFinds.Listen then
	ns.GatherFinds.Listen(function(zone) Loop.Forget(zone) end)
end
if ns.OnGather then ns.OnGather(function() Loop.Forget() end) end
