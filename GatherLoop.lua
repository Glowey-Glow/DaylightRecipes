-- The gathering loop: a walk round the herb and ore spots of one zone, drawn on the world map
-- (GatherMap.lua). Professionally Lost's gathering loop (its Engine/Route.lua, by PinnoWasHere, used
-- and changed with its author's permission, 2026-12-04): spawns within CLUSTER_YD share a stop, the
-- loop is a nearest-neighbor tour improved by 2-opt over each stop's nearest neighbors (and Or-opt on
-- small loops), then pruned (a stop whose detour costs far more yards per find than the loop's
-- average goes), and a loop longer than MAX_YD is built round the densest disc of stops that fits
-- (near the player when the player is on that map). Every crossing is undone last, and a loop that
-- runs back alongside itself (an outer ring with a zig-zag inside) is made one ring round the patch
-- (its ring layout). Left out of the port: the minimap drawing (a per-frame follow). Its walkable-ground
-- grid came in 2026-12-09 without its ticker (GatherTerrain.lua): the drawn lines follow the ground.
--
-- Which spots: the zone's herb and ore nodes (the gathering data's points, Glowey's Recipes: Gathering
-- Data, read through Gathering.lua; plus the player's own spots, GatherFinds.lua) that a gathering
-- profession of the player's can take now (skill reached). Farm mode first (Professionally Lost's "Farm:
-- pick what to gather"): items picked on the gathering page (Loop.Farm, saved per character), only the
-- nodes giving them. Else, when a kept route or the queue needs what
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

-- Every crossing left undone: a full 2-opt over all pairs of edges, run until none shortens the loop.
-- (twoOpt tries each stop's nearest neighbors one way round only, and an Or-opt move may lay a run
-- across the loop: Loch Modan and Zephras Isle at Herbalism and Mining 1, Ashenvale and the Hinterlands
-- at 120, kept one each.)
-- Two edges that cross always swap shorter, so none is left. A bounded burst: n*n/2 pairs a pass, the
-- loop near its best already, MAX_STOPS stops at most.
local function uncross(t, w, h)
	local n = #t
	if n < 4 then return end
	local improved, passes = true, 0
	while improved and passes < 50 do
		improved, passes = false, passes + 1
		for i = 1, n - 2 do
			local a = t[i]
			for j = i + 2, (i == 1) and n - 1 or n do
				local b, c, d = t[i + 1], t[j], t[j % n + 1]
				local delta = dist(a, c, w, h) + dist(b, d, w, h) - dist(a, b, w, h) - dist(c, d, w, h)
				if delta < -1e-6 then
					reverse(t, i + 1, j)
					improved = true
				end
			end
		end
	end
end
Loop.Uncross = uncross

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

-- ---------------------------------------------------------------------------------------------
-- One ring instead of lanes (Professionally Lost's Engine/Route.lua SelfOverlap and ring, by
-- PinnoWasHere, used and changed with its author's permission, 2026-12-04; left out of the first port)
-- ---------------------------------------------------------------------------------------------

Loop.LANE_YD = 150      -- stretches this close run alongside each other
Loop.LANE_GAP_YD = 400  -- unless they are this near along the loop
Loop.LANE_STEP = 10     -- yards between samples when measuring that
Loop.LANE_MAX = 0.05    -- a loop running alongside itself for more is made a ring
Loop.RING_SECTORS = 24  -- wedges round the ring's centre
Loop.RING_BAND = 150    -- yards per band out from the centre
Loop.RING_SHIFT = 2     -- bands the ring may move in or out between neighboring wedges
Loop.RING_SEARCH = 24   -- prices of a yard tried when sizing the ring
Loop.RING_PRICE_MIN = 1e-4
Loop.RING_PRICE_MAX = 1

-- Yards from `p` ({ x, y } in yards) to the segment a-b, and how far along a-b (0-1) its nearest point is.
local function toSegment(p, a, b, w, h)
	local ax, ay, px, py = a.x * w, a.y * h, p[1], p[2]
	local dx, dy = b.x * w - ax, b.y * h - ay
	local l2 = dx * dx + dy * dy
	local f = l2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / l2)) or 0
	local ex, ey = ax + f * dx - px, ay + f * dy - py
	return sqrt(ex * ex + ey * ey), f
end

-- The share of a closed loop's length running within LANE_YD of a stretch more than LANE_GAP_YD
-- away along the loop, either way round: 0 for a clean circuit, more where it doubles back
-- alongside itself (the zig-zag inside a ring). Sampled every LANE_STEP yards.
function Loop.SelfOverlap(line, w, h)
	local near, gap, step = Loop.LANE_YD, Loop.LANE_GAP_YD, Loop.LANE_STEP
	local n = #line
	if n < 3 then return 0 end
	local arc = { 0 }
	for i = 1, n do arc[i + 1] = arc[i] + dist(line[i], line[i % n + 1], w, h) end
	local total, over = arc[n + 1], 0
	if total <= 0 then return 0 end
	-- (Each edge's box in yards, grown by `near`: only edges whose boxes meet are measured.)
	local box = {}
	for i = 1, n do
		local a, b = line[i], line[i % n + 1]
		local x1, x2, y1, y2 = a.x * w, b.x * w, a.y * h, b.y * h
		box[i] = { math.min(x1, x2) - near, math.max(x1, x2) + near, math.min(y1, y2) - near, math.max(y1, y2) + near }
	end
	for i = 1, n do
		local a, b = line[i], line[i % n + 1]
		local len = arc[i + 1] - arc[i]
		local bi, near_j = box[i], {}
		for j = 1, i - 1 do
			local bj = box[j]
			if bj[1] <= bi[2] and bi[1] <= bj[2] and bj[3] <= bi[4] and bi[3] <= bj[4] then near_j[#near_j + 1] = j end
		end
		local s = step / 2
		while #near_j > 0 and s < len do
			local f, at = s / len, arc[i] + s
			local p = { (a.x + (b.x - a.x) * f) * w, (a.y + (b.y - a.y) * f) * h }
			for _, j in ipairs(near_j) do
				local d, g = toSegment(p, line[j], line[j % n + 1], w, h)
				if d < near then
					local back = at - (arc[j] + g * (arc[j + 1] - arc[j]))
					if math.min(back, total - back) > gap then
						over = over + step
						break
					end
				end
			end
			s = s + step
		end
	end
	return over / total
end

-- For one wedge-by-band value table at `lambda` (finds a yard): the band of each wedge on the
-- cyclic path through the wedges gathering most for its length.
local function bands(value, at, S, B, lambda)
	local shift = Loop.RING_SHIFT
	local bestTotal, bestBand = -math.huge, nil
	-- (Neighboring wedges are the same turn apart: band to band, one table serves every pair.)
	local D = {}
	for b1 = 1, B do
		D[b1] = {}
		for b2 = 1, B do
			local p, q = at[1][b1], at[2][b2]
			D[b1][b2] = sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2)
		end
	end
	local function d(_, b1, _, b2) return D[b1][b2] end
	for b0 = 1, B do
		local score, from = { [1] = {} }, { [1] = {} }
		score[1][b0] = value[1][b0]
		for s = 2, S do
			score[s], from[s] = {}, {}
			for b = 1, B do
				local top, arg = -math.huge, nil
				for pb = math.max(1, b - shift), math.min(B, b + shift) do
					local prev = score[s - 1][pb]
					if prev then
						local v = prev - lambda * d(s - 1, pb, s, b)
						if v > top then top, arg = v, pb end
					end
				end
				if arg then score[s][b], from[s][b] = top + value[s][b], arg end
			end
		end
		for b = math.max(1, b0 - shift), math.min(B, b0 + shift) do
			local last = score[S][b]
			if last then
				local total = last - lambda * d(S, b, 1, b0)
				if total > bestTotal then
					bestTotal, bestBand = total, { [S] = b }
					for s = S, 2, -1 do bestBand[s - 1] = from[s][bestBand[s]] end
				end
			end
		end
	end
	return bestBand
end

-- One ring round the densest spot (near the player): the ground round it cut into RING_SECTORS
-- wedges and RING_BAND-yard bands, one band a wedge, moving at most RING_SHIFT bands between
-- neighbors, through the stops there. Every ray from the centre crosses it once, so it never runs
-- back alongside itself. Of the prices of a yard tried, the ring gathering most within `maxLength`.
-- A bounded burst: 25 prices, 24 x 7 cells. Nil when no ring fits.
function Loop.Ring(points, w, h, maxLength, from)
	local S, band = Loop.RING_SECTORS, Loop.RING_BAND
	if not maxLength or maxLength == math.huge then return nil end
	local _, centre = densest(points, w, h, maxLength / (2 * math.pi), from)
	if not centre then return nil end
	-- (Bands out to the cap's circle, never past the farthest stop.)
	local reach = 0
	for _, p in ipairs(points) do reach = math.max(reach, dist(centre, p, w, h)) end
	local B = math.max(1, math.min(math.ceil(maxLength / (2 * math.pi) / band), floor(reach / band) + 1))
	local value, at, members = {}, {}, {}
	for s = 1, S do
		value[s], at[s], members[s] = {}, {}, {}
		local a = (s - 0.5) * 2 * math.pi / S
		for b = 1, B do
			local r = (b - 0.5) * band
			value[s][b], at[s][b], members[s][b] = 0, { r * math.cos(a), r * math.sin(a) }, {}
		end
	end
	local atan2 = math.atan2 or math.atan
	for _, p in ipairs(points) do
		local dx, dy = (p.x - centre.x) * w, (p.y - centre.y) * h
		local b = floor(sqrt(dx * dx + dy * dy) / band) + 1
		if b <= B then
			local a = atan2(dy, dx) % (2 * math.pi)
			local s = math.min(S, floor(a / (2 * math.pi) * S) + 1)
			value[s][b] = value[s][b] + p.value
			table.insert(members[s][b], { p, a })
		end
	end
	local best, bestValue, seen = nil, -1, {}
	local lo, hi, n = Loop.RING_PRICE_MIN, Loop.RING_PRICE_MAX, Loop.RING_SEARCH
	for k = 0, n do
		local lambda = k == 0 and 0 or lo * (hi / lo) ^ ((k - 1) / math.max(1, n - 1))
		local chosen = bands(value, at, S, B, lambda)
		local key = chosen and table.concat(chosen, ",")
		if key and not seen[key] then
			seen[key] = true
			local t = {}
			for s = 1, S do
				local cell = members[s][chosen[s]]
				table.sort(cell, function(x, y) return x[2] < y[2] end)
				for _, m in ipairs(cell) do t[#t + 1] = m[1] end
			end
			if #t >= 3 then
				twoOpt(t, w, h)
				prune(t, w, h, maxLength)
				local v = 0
				for _, p in ipairs(t) do v = v + p.value end
				if v > bestValue and Loop.Length(t, w, h) <= maxLength then best, bestValue = t, v end
			end
		end
	end
	if not best then return nil end
	twoOpt(best, w, h)
	if #best <= Loop.OR_OPT_MAX then orOpt(best, w, h) end
	return best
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
	uncross(t, w, h)
	-- (A loop through every stop of a dense patch snakes in lanes a stop apart, an outer ring with a
	-- zig-zag inside: one ring round the patch instead, when the ring is found.)
	local lanes = #t >= 4 and Loop.SelfOverlap(t, w, h) or 0
	if lanes > Loop.LANE_MAX then
		local r = Loop.Ring(stops, w, h, maxLength, from)
		if r and #r >= 3 then
			uncross(r, w, h)
			if Loop.SelfOverlap(r, w, h) < lanes then t = r end
		end
	end
	return { loop = t, length = Loop.Length(t, w, h), dropped = #stops - #t }
end

-- Spawn points into stops: each point joins the richest stop within CLUSTER_YD (cells CLUSTER_YD
-- wide, so a point tests the 3 x 3 cells round its own). A stop sits on its leader (its first, richest
-- point: a real spawn);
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
	-- (Each stop on its leader, the richest real spawn of its points, not their weighted middle, which
	-- can sit between two herbs or on a ridge: 2026-12-09, owner item 2, M1.)
	for _, s in ipairs(stops) do s.x, s.y = s.lx, s.ly end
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
-- ---------------------------------------------------------------------------------------------
-- Farm picks: what the player chose to gather (per character)
-- ---------------------------------------------------------------------------------------------

local localPicks = {}
local function Picks()
	local S = ns.Store
	if S and S.Slot then
		local ok, t = pcall(S.Slot, "farmPicks")
		if ok and type(t) == "table" then return t end
	end
	return localPicks
end

-- { [item] = true }: the items the loop is built for, or an empty table (no farm mode).
function Loop.Farm() return Picks() end

function Loop.FarmOn()
	return next(Picks()) ~= nil
end

local function FarmChanged()
	Loop.Forget()
	if ns.GatherMap and ns.GatherMap.Refresh then ns.GatherMap.Refresh() end
	if ns.Changed then ns.Changed() end
end

-- Pick (on = true) or drop an item; nil clears every pick.
function Loop.SetFarm(item, on)
	local t = Picks()
	if item == nil then
		for k in pairs(t) do t[k] = nil end
	else
		t[item] = on and true or nil
	end
	FarmChanged()
end

-- The needed set without the blacklisted materials.
function Loop.Wanted(needed, off)
	local out = {}
	for item in pairs(needed) do
		if not off[item] then out[item] = true end
	end
	return out
end

function Loop.Points(zone, needed, skills)
	local G = ns.Gathering
	local z = G and G.Has() and ns.GatherZones and ns.GatherZones[zone]
	if not z or z.inst then return {}, nil end
	-- (The player's blacklist, Ignore.lua: no loop in such a zone, no stop for such a material.)
	local offZones, offItems
	if G.Off then offZones, offItems = G.Off() end
	if offZones and offZones[zone] then return {}, nil end
	skills = skills or G.Skills()
	if not (skills[HERB] or skills[MINE]) then return {}, nil end
	local farm = not needed and Loop.FarmOn() and Picks() or nil
	if farm then needed = farm end
	if not needed then
		needed = {}
		for item in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do needed[item] = true end
	end
	if offItems then needed = Loop.Wanted(needed, offItems) end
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
				-- (Every data point: proflost.py's edge_filter already dropped the neighbors' spawns pressed
				-- onto a map edge, keeping those on the zone's own ground, which only it can tell. M2.)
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
	if farm then return pts, #pts > 0 and "farm" or nil end
	if #pts > 0 then return pts, "need" end
	pts = Gather(function(t)
		if offItems and offItems[G.MainItem(t.node[2])] then return 0 end
		return Loop.WEIGHT[t.difficulty] or 0
	end)
	return pts, #pts > 0 and "skill" or nil
end

-- ---------------------------------------------------------------------------------------------
-- Grind spots (Professionally Lost's creature grind spots, RouteMap.lua): for Skinning, the zone's
-- densest patches of beasts the player can skin, worth what they give (needed leather first, else
-- skill-ups), GRIND_CELL yards a patch, the GRIND_MAX richest. Asked when the map shows a zone.
-- ---------------------------------------------------------------------------------------------

Loop.GRIND_CELL = 250
Loop.GRIND_MAX = 3
local SKIN = 393

-- { { x, y, value, spawns, need (Skinning skill of the easiest beast there) } }, richest first.
function Loop.GrindSpots(zone, needed, skills)
	local G = ns.Gathering
	local z = G and G.Has() and ns.GatherZones and ns.GatherZones[zone]
	if not z or z.inst or not z.mobs then return {} end
	local offZones, offItems
	if G.Off then offZones, offItems = G.Off() end
	if offZones and offZones[zone] then return {} end
	skills = skills or G.Skills()
	local rank = skills[SKIN]
	if not rank then return {} end
	if not needed then
		needed = {}
		for item in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do needed[item] = true end
	end
	if offItems then needed = Loop.Wanted(needed, offItems) end
	local w, h = z.w or 1000, z.h or 1000
	local cells, any = {}, {}
	local function add(byNeed)
		for entry, e in pairs(z.mobs) do
			local mob = ns.GatherMobs and ns.GatherMobs[entry]
			for j = 3, #(mob or {}), 2 do
				if mob[j] == SKIN then
					local need = G.SkinNeed(mob[2])
					local diff = G.Difficulty(rank, need)
					local v = 0
					if diff >= 1 then
						if byNeed then
							local rows = ns.GatherLoot and ns.GatherLoot[mob[j + 1]]
							for i = 1, #(rows or {}), 3 do
								if needed[rows[i]] and type(rows[i + 1]) == "number" then v = v + rows[i + 1] / 100 end
							end
						elseif not (offItems and offItems[G.MainItem(mob[j + 1])]) then
							v = Loop.WEIGHT[diff] or 0
						end
					end
					if v > 0 then
						for _, p in ipairs(G.Points(e[2])) do
							local cx, cy = floor(p[1] * w / Loop.GRIND_CELL), floor(p[2] * h / Loop.GRIND_CELL)
							local key = cx * 65536 + cy
							local c = cells[key]
							if not c then
								c = { sx = 0, sy = 0, value = 0, spawns = 0 }
								cells[key] = c
								any[#any + 1] = c
							end
							c.sx, c.sy = c.sx + p[1], c.sy + p[2]
							c.value, c.spawns = c.value + v, c.spawns + 1
							if not c.need or need < c.need then c.need = need end
						end
					end
				end
			end
		end
	end
	add(true)
	if #any == 0 then add(false) end
	table.sort(any, function(a, b)
		if a.value ~= b.value then return a.value > b.value end
		return a.sx < b.sx
	end)
	local out = {}
	for i = 1, math.min(#any, Loop.GRIND_MAX) do
		local c = any[i]
		out[i] = { x = c.sx / c.spawns, y = c.sy / c.spawns, value = c.value, spawns = c.spawns, need = c.need }
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Kept answers
-- ---------------------------------------------------------------------------------------------

local kept = {}
local version = 0

-- The player's spot on `zone`'s map, or nil: only while the game puts the player on that zone (its
-- map or one inside it, a city or a cave) and inside the map's 0-1 square. A player in a neighbor
-- zone gets an off-map spot from GetPlayerMapPosition, and the loop must not lean toward it (M4).
local function PlayerOn(zone)
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetPlayerMapPosition) ~= "function" then return nil end
	local ok, pos = pcall(C.GetPlayerMapPosition, zone, "player")
	if not ok or type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
	local x, y = pos:GetXY()
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(x) or secret(y)) then return nil end
	if type(x) ~= "number" or type(y) ~= "number" or x == 0 then return nil end
	if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
	if type(C.GetBestMapForUnit) == "function" then
		local okMap, map = pcall(C.GetBestMapForUnit, "player")
		if not okMap or (secret and secret(map)) or type(map) ~= "number" then return nil end
		local inside = false
		for _ = 1, 6 do
			if map == zone then inside = true break end
			local okInfo, info = pcall(C.GetMapInfo, map)
			map = okInfo and type(info) == "table" and info.parentMapID or nil
			if type(map) ~= "number" or map == 0 then break end
		end
		if not inside then return nil end
	end
	return { x = x, y = y }
end
Loop.PlayerOn = PlayerOn

-- The skills part of a zone's key: each node there the player can gather, by its gathering color
-- band (orange, yellow, green, gray), not the raw rank, so a skill-up that turns no node's color
-- keeps the loop (M10). Before the data is there: the ranks.
local function BandKey(zone)
	local G = ns.Gathering
	local raw = G and G.SkillKey and G.SkillKey() or ""
	local z = G and G.Has and G.Has() and ns.GatherZones and ns.GatherZones[zone]
	if not (z and G.Skills and G.Difficulty) then return raw end
	local skills = G.Skills()
	local entries, seen = {}, {}
	for entry in pairs(z.nodes or {}) do
		if not seen[entry] then seen[entry] = true entries[#entries + 1] = entry end
	end
	for entry in pairs(ns.GatherFinds and ns.GatherFinds.Spots and ns.GatherFinds.Spots(zone) or {}) do
		if not seen[entry] then seen[entry] = true entries[#entries + 1] = entry end
	end
	table.sort(entries, function(a, b) return tostring(a) < tostring(b) end)
	local parts = { skills[HERB] and "h" or "", skills[MINE] and "m" or "" }
	for _, entry in ipairs(entries) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		local line, need = node and node[3], node and node[1]
		if (line == HERB or line == MINE) and skills[line] and type(need) == "number" then
			parts[#parts + 1] = G.Difficulty(skills[line], need)
		end
	end
	return table.concat(parts, "")
end

-- Which of Herbalism and Mining the character knows now: "h", "m", "hm" or "" (Loop.Kept's key).
local function LinesKey()
	local G = ns.Gathering
	local sk = G and G.Skills and G.Skills() or {}
	return (sk[HERB] and "h" or "") .. (sk[MINE] and "m" or "")
end

-- What a zone's loop rests on: the nodes' color bands, the needs, the player's spots, and whether
-- the player stands in the zone (a loop solved from away is solved again once, on entering).
local function KeyFor(zone)
	local parts = { BandKey(zone) }
	local items = {}
	for item in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do items[#items + 1] = item end
	table.sort(items)
	parts[#parts + 1] = table.concat(items, ",")
	local farm = {}
	for item in pairs(Picks()) do farm[#farm + 1] = item end
	table.sort(farm)
	parts[#parts + 1] = "f" .. table.concat(farm, ",")
	parts[#parts + 1] = tostring(ns.GatherFinds and ns.GatherFinds.Version() or 0)
	parts[#parts + 1] = PlayerOn(zone) and "here" or "away"
	return table.concat(parts, "|")
end
Loop.KeyFor = KeyFor

-- `zone`'s loop: { loop = stops in order, length (yards), mode ("farm"/"need"/"skill"), zone }, or nil.
-- Worked out once per zone and kept while what it rests on holds.
function Loop.For(zone)
	if type(zone) ~= "number" then return nil end
	local G = ns.Gathering
	if not (G and G.Available and G.Available()) then return nil end
	-- (Without Herbalism or Mining nothing is drawn, and the gathering data isn't loaded for it.)
	local sk = G.Skills and G.Skills() or {}
	-- (Nor is a loop kept for them: Loop.Kept serves none. Routes research B13.)
	if not (sk[182] or sk[186]) then kept[zone] = nil return nil end
	local key = KeyFor(zone)
	local k = kept[zone]
	if k and k.key == key and not k.stale then return k.result end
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
	kept[zone] = { key = key, result = result, lines = LinesKey() }
	version = version + 1
	return result
end

-- The loop kept for `zone` (nothing worked out), stale or not: for a fight, when only drawing is
-- allowed, and for the cast event (GatherFollow.lua), which never solves.
-- Only while the gathering skills it was solved for are the ones known now (Herbalism and Mining
-- learned or not; a skill-up keeps it): a loop of ore stops is never drawn for a herbalist who
-- unlearned Mining (routes research B13, 2026-12-16).
function Loop.Kept(zone)
	local k = kept[zone]
	if not k then return nil end
	local lines = LinesKey()
	if lines == "" or k.lines ~= lines then return nil end
	return k.result
end

-- Whether `zone`'s kept loop must be worked out again (forgotten, or what it rests on changed).
function Loop.Stale(zone)
	local k = kept[zone]
	if not k then return true end
	return k.stale == true or k.key ~= KeyFor(zone)
end

-- Marks the kept loops stale (kept for drawing in a fight and for the cast event until solved again).
function Loop.Forget(zone)
	if zone then
		if kept[zone] then kept[zone].stale = true end
	else
		for _, k in pairs(kept) do k.stale = true end
	end
end

function Loop.Version() return version end

if ns.GatherFinds and ns.GatherFinds.Listen then
	ns.GatherFinds.Listen(function(zone) Loop.Forget(zone) end)
end
if ns.OnGather then ns.OnGather(function() Loop.Forget() end) end
