-- Gathering: what creatures and nodes give your gathering professions, and where to farm a raw
-- material. Reads the gathering tables of Glowey's Recipes: Data (GatherLoot, GatherMobs,
-- GatherNodes, GatherZones, through DataLink.lua; their format is in that addon's README.md). This
-- file is Glowey's Recipes' own code: it holds no data, only the way of reading it, and stays quiet
-- (every answer nil or empty) without that addon.
--
--   G.Has()                        the gathering data is there
--   G.Skills()                     your gathering skills: { [line] = rank } (Herbalism 182, Mining
--                                  186, Skinning 393, Fishing 356), kept until your skills change
--   G.SkinNeed(level)              the Skinning a creature of that level asks for
--   G.Difficulty(rank, need)       0 red (can't yet), 1 orange, 2 yellow, 3 green, 4 gray: the
--                                  game's gathering colors (yellow at need + 25, green at + 50,
--                                  gray at + 100)
--   G.UnitLoot(npc, skills, level) what a creature (of that level) gives your gathering professions:
--                                  { { line, need, difficulty, loot = flat { item, chance, count } }, ... }
--   G.NodeLoot(entry, skills)      the same for a node (one entry, its own line)
--   G.NodeByName(name)             a node's entry from the name a tooltip shows (English, or a herb's
--                                  own name in the client's language), or nil
--   G.Sources(item)                where an item comes from: { { kind, entry, line, chance, count }, ... }
--   G.Farm(item, who)              the zones to farm it, best first (below); who: { level, faction,
--                                  skills } (yours when left out)
--   G.Spot(zone, item)             the busiest spot of that item's sources in a zone: x, y (0-1)
--   G.ZoneName(uiMapID)            the zone's name from the game (C_Map.GetMapInfo), or nil
--
-- How a zone is scored for an item (G.Farm): for each source of the item in the zone, how many of
-- it a visit can bring, by square kilometer of the zone (so a small zone full of it beats a big one
-- with a few more): a node's or a creature's spawns x the item's chance x its count; cloth, the
-- zone's droppers' kills x cloth a kill; open water, a fixed share for the catch chance (FISH_KM2).
-- Only sources you can gather now count (your profession and skill; a creature at most a few
-- levels over yours; cloth droppers your faction may fight), and a zone well over your level counts
-- for less. With none you can gather anywhere, every source counts, so the tooltip still says where
-- it comes from. Instances and the capital cities are left out (a run is not farming the zone,
-- and a city's map holds only a few of the zone around it's points).
-- No polling: everything here is worked out when asked and kept until your level or skills change.
local _, ns = ...

local G = {}
ns.Gathering = G

local HERB, MINE, SKIN, FISH = 182, 186, 393, 356
G.LINES = { HERB, MINE, SKIN, FISH }
local GATHER = { [HERB] = true, [MINE] = true, [SKIN] = true, [FISH] = true }

local FISH_KM2 = 6          -- open water counted as this many items a square kilometer at a sure catch
local OVER_LEVEL = 3        -- a creature this many levels over yours still counts
local TOP = 5               -- zones kept per item
-- (A capital city's map is small and its edges hold a few of the zone around it's points, which
-- per square kilometer would rank it first: a zone this small is not a place to farm.)
local MIN_KM2 = 1.5

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

function G.Has()
	return type(ns.GatherZones) == "table" and type(ns.GatherLoot) == "table"
end

-- ---------------------------------------------------------------------------------------------
-- Your skills and the colors
-- ---------------------------------------------------------------------------------------------

local skills
function G.Skills()
	if skills then return skills end
	skills = {}
	if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
		local list = { GetProfessions() }
		for i = 1, 6 do
			local index = list[i]
			if index then
				local ok, _, _, rank, _, _, _, line = pcall(GetProfessionInfo, index)
				if ok and type(line) == "number" and GATHER[line] and type(rank) == "number" then skills[line] = rank end
			end
		end
	end
	return skills
end

-- Kept answers, made again when your skills or level change (events, never a timer).
local farmed = {}
local function Forget()
	skills = nil
	for k in pairs(farmed) do farmed[k] = nil end
end
G.Forget = Forget
if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	f:RegisterEvent("SKILL_LINES_CHANGED")
	f:RegisterEvent("PLAYER_LEVEL_UP")
	f:SetScript("OnEvent", Forget)
end

function G.SkinNeed(level)
	level = tonumber(level) or 1
	if level <= 10 then return 1 end
	if level <= 20 then return (level - 10) * 10 end
	return level * 5
end

function G.Difficulty(rank, need)
	if not rank or rank < need then return 0 end
	if rank < need + 25 then return 1 end
	if rank < need + 50 then return 2 end
	if rank < need + 100 then return 3 end
	return 4
end

-- ---------------------------------------------------------------------------------------------
-- What a creature or a node gives
-- ---------------------------------------------------------------------------------------------

function G.UnitLoot(npc, have, level)
	local mob = G.Has() and ns.GatherMobs and ns.GatherMobs[npc]
	if not mob then return nil end
	have = have or G.Skills()
	local out
	for i = 3, #mob, 2 do
		local line, key = mob[i], mob[i + 1]
		local loot = ns.GatherLoot[key]
		if GATHER[line] and have[line] and loot then
			-- (The creature's own level when the tooltip's unit says it, else the data's highest.)
			local need = G.SkinNeed(level or mob[2])
			out = out or {}
			out[#out + 1] = { line = line, need = need, difficulty = G.Difficulty(have[line], need), loot = loot }
		end
	end
	return out
end

function G.NodeLoot(entry, have)
	local node = G.Has() and ns.GatherNodes and ns.GatherNodes[entry]
	if not node then return nil end
	have = have or G.Skills()
	local line, loot = node[3], ns.GatherLoot[node[2]]
	if not (have[line] and loot) then return nil end
	local need = node[1] or nil
	return { { line = line, need = need, difficulty = need and G.Difficulty(have[line], need) or nil, loot = loot } }
end

-- The creature's id in a unit's GUID ("Creature-0-<server>-<instance>-<zone>-<npc>-<spawn>"), or nil.
function G.NpcOf(guid)
	guid = plain(guid)
	if type(guid) ~= "string" then return nil end
	local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(npc)
end
-- A game object's entry in its GUID ("GameObject-0-...-<entry>-<spawn>"), or nil.
function G.ObjectOf(guid)
	guid = plain(guid)
	if type(guid) ~= "string" then return nil end
	local entry = guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	return tonumber(entry)
end

-- Node names: the English ones (an English client's tooltip), and for a herb named like the herb
-- it gives (Peacebloom gives Peacebloom), that item's name in the client's language. Made once,
-- and again while an item's name is still on its way from the server (at most a few times).
local byName, namesFull, nameTries = nil, false, 0
local function Names()
	if byName and (namesFull or nameTries >= 5) then return byName end
	nameTries = nameTries + 1
	byName = byName or {}
	local full = true
	for entry, node in pairs(ns.GatherNodes or {}) do
		local english = node[4]
		if type(english) == "string" then
			byName[english] = byName[english] or entry
			local loot = ns.GatherLoot and ns.GatherLoot[node[2]]
			local item = loot and loot[1]
			if node[3] == HERB and item and ns.ItemNames and ns.ItemNames[item] == english then
				local name = ns.ItemNameOf and ns.ItemNameOf(item)
				if name and name ~= english then
					byName[name] = byName[name] or entry
				elseif not name then
					full = false
				end
			end
		end
	end
	namesFull = full
	return byName
end
function G.NodeByName(name)
	name = plain(name)
	if type(name) ~= "string" or name == "" or not G.Has() then return nil end
	return Names()[name]
end

-- ---------------------------------------------------------------------------------------------
-- Where an item comes from
-- ---------------------------------------------------------------------------------------------

local index
-- (Which zones each node and creature spawns in, so an item's zones are found from its sources,
-- not by going through every zone for each of them.)
local spawnsIn
local function Add(item, src)
	local list = index[item]
	if not list then
		list = {}
		index[item] = list
	end
	list[#list + 1] = src
end
local function Index()
	if index then return index end
	index, spawnsIn = {}, { node = {}, mob = {} }
	if not G.Has() then return index end
	for zone, z in pairs(ns.GatherZones) do
		for kind, rows in pairs({ node = z.nodes, mob = z.mobs }) do
			local by = spawnsIn[kind]
			for entry in pairs(rows) do
				by[entry] = by[entry] or {}
				table.insert(by[entry], zone)
			end
		end
	end
	local loot = ns.GatherLoot
	for entry, node in pairs(ns.GatherNodes or {}) do
		local rows = loot[node[2]]
		for i = 1, #(rows or {}), 3 do
			Add(rows[i], { kind = "node", entry = entry, line = node[3], skill = node[1] or nil,
				chance = rows[i + 1], count = rows[i + 2] })
		end
	end
	for entry, mob in pairs(ns.GatherMobs or {}) do
		for j = 3, #mob, 2 do
			local rows = loot[mob[j + 1]]
			for i = 1, #(rows or {}), 3 do
				Add(rows[i], { kind = "mob", entry = entry, line = mob[j], lo = mob[1], hi = mob[2],
					chance = rows[i + 1], count = rows[i + 2] })
			end
		end
	end
	-- (Open water and cloth are a zone's own: found zone by zone in G.Farm, and named here once.)
	for zone, z in pairs(ns.GatherZones) do
		if z.fish then
			local rows = loot[z.fish[2]]
			for i = 1, #(rows or {}), 3 do
				Add(rows[i], { kind = "fish", zone = zone, base = z.fish[1], line = FISH,
					chance = rows[i + 1], count = rows[i + 2] })
			end
		end
		for item, bands in pairs(z.cloth or {}) do
			for _, b in ipairs(bands) do
				Add(item, { kind = "cloth", zone = zone, need = b[1], lo = b[2], hi = b[3], kills = b[4],
					perKill = b[5], points = b[6], who = b[8] })
			end
		end
	end
	return index
end
function G.Sources(item) return Index()[item] end
-- Whether an item is a raw material we know a farming zone for.
function G.Farmable(item) return item ~= nil and Index()[item] ~= nil end

-- A source's skill line and the skill it asks for (nil: none).
function G.Need(src)
	if src.kind == "node" then return src.line, src.skill end
	if src.kind == "mob" then
		if src.line == SKIN then return SKIN, G.SkinNeed(src.lo) end
		return nil
	end
	if src.kind == "fish" then return FISH, math.max(1, (src.base or 0) - 4) end
	return nil
end

-- How much of the item one source in one zone gives a visit, by square kilometer, and whether you
-- can take it now (the second answer).
local function Worth(src, z, zone, who)
	local km2 = math.max(0.05, (z.w or 1000) * (z.h or 1000) / 1e6)
	local can = true
	local line, need = G.Need(src)
	if line and GATHER[line] then
		local rank = who.skills[line]
		if not rank or (need and rank < need) then can = false end
	end
	local amount = 0
	if src.kind == "node" then
		local e = z.nodes and z.nodes[src.entry]
		if not e then return 0 end
		amount = e[1] * src.chance / 100 * src.count
	elseif src.kind == "mob" then
		local e = z.mobs and z.mobs[src.entry]
		if not e then return 0 end
		amount = e[1] * src.chance / 100 * src.count
		if (src.lo or 0) > who.level + OVER_LEVEL then can = false end
	elseif src.kind == "fish" then
		if src.zone ~= zone then return 0 end
		local rate = 1
		local rank = who.skills[FISH]
		if rank then rate = math.max(0.05, math.min(1, (rank - (src.base or 0) + 5) / 100)) end
		return FISH_KM2 * src.chance / 100 * src.count * rate, can
	elseif src.kind == "cloth" then
		if src.zone ~= zone then return 0 end
		amount = (src.kills or 0) * (src.perKill or 0)
		if (src.need or 0) > who.level + OVER_LEVEL then can = false end
		if src.who and src.who ~= who.faction then can = false end
	end
	return amount / km2, can
end

local function You()
	local level = type(UnitLevel) == "function" and plain(UnitLevel("player")) or 60
	return { level = type(level) == "number" and level or 60, faction = ns.Faction and ns.Faction() or "A", skills = G.Skills() }
end

-- The zones to farm an item, best first (at most TOP): { { zone = uiMapID, score, can (you can take it
-- there now), best = the source giving the most there, need = { line, skill } the best one asks for }, ... }.
function G.Farm(item, who)
	if type(item) ~= "number" or not G.Has() then return nil end
	local mine = who == nil
	if mine and farmed[item] ~= nil then return farmed[item] or nil end
	who = who or You()
	local sources = Index()[item]
	if not sources then
		if mine then farmed[item] = false end
		return nil
	end
	local function Score(allowAll)
		local byZone, order = {}, {}
		for _, src in ipairs(sources) do
			local zones = src.zone and { src.zone } or (spawnsIn[src.kind] and spawnsIn[src.kind][src.entry]) or {}
			for _, zone in ipairs(zones) do
				local z = ns.GatherZones[zone]
				if z and not z.inst and (z.w or 0) * (z.h or 0) / 1e6 >= MIN_KM2 then
					local amount, can = Worth(src, z, zone, who)
					if amount > 0 and (can or allowAll) then
						-- (A zone well over your level counts for less.)
						if (z.lo or 1) > who.level + 5 then amount = amount * 0.5 end
						local e = byZone[zone]
						if not e then
							e = { zone = zone, score = 0, can = false, bestAmount = 0 }
							byZone[zone] = e
							order[#order + 1] = e
						end
						if can then e.can = true end
						e.score = e.score + amount
						if amount > e.bestAmount then e.best, e.bestAmount = src, amount end
					end
				end
			end
		end
		local out = {}
		for _, e in ipairs(order) do
			local line, skill = G.Need(e.best)
			out[#out + 1] = { zone = e.zone, score = e.score, can = e.can, best = e.best,
				need = line and { line, skill } or nil }
		end
		table.sort(out, function(a, b)
			if a.score ~= b.score then return a.score > b.score end
			return a.zone < b.zone
		end)
		for i = #out, TOP + 1, -1 do out[i] = nil end
		return out
	end
	local list = Score(false)
	if #list == 0 then list = Score(true) end
	if #list == 0 then list = nil end
	if mine then farmed[item] = list or false end
	return list
end

-- ---------------------------------------------------------------------------------------------
-- The busiest spot
-- ---------------------------------------------------------------------------------------------

local DIGIT = {}
do
	local n = 0
	for b = 33, 126 do
		if b ~= 34 and b ~= 92 then
			DIGIT[b] = n
			n = n + 1
		end
	end
end
-- A zone's points (base-92: 5 characters a point): { { x, y, count }, ... }, x and y from 0 to 1.
function G.Points(s)
	local out = {}
	if type(s) ~= "string" then return out end
	for i = 1, #s - 4, 5 do
		local a, b, c, d, e = s:byte(i, i + 4)
		local x = (DIGIT[a] or 0) * 92 + (DIGIT[b] or 0)
		local y = (DIGIT[c] or 0) * 92 + (DIGIT[d] or 0)
		out[#out + 1] = { x / 8463, y / 8463, DIGIT[e] or 1 }
	end
	return out
end

-- Where in a zone the item's sources stand thickest: the point with the most spawns of them within
-- RADIUS yards. Worked out on a click (a few hundred points at most), never kept running.
local RADIUS = 120
function G.Spot(zone, item)
	local z = G.Has() and ns.GatherZones[zone]
	local sources = z and Index()[item]
	if not sources then return nil end
	local pts = {}
	for _, src in ipairs(sources) do
		local s
		if src.kind == "node" then s = z.nodes and z.nodes[src.entry] and z.nodes[src.entry][2]
		elseif src.kind == "mob" then s = z.mobs and z.mobs[src.entry] and z.mobs[src.entry][2]
		elseif src.kind == "cloth" and src.zone == zone then s = src.points end
		if s then
			for _, p in ipairs(G.Points(s)) do pts[#pts + 1] = p end
		end
	end
	if #pts == 0 then return nil end
	local w, h = z.w or 1000, z.h or 1000
	local r2 = RADIUS * RADIUS
	local bestX, bestY, most = nil, nil, -1
	for i = 1, #pts do
		local p = pts[i]
		local sum = 0
		for j = 1, #pts do
			local q = pts[j]
			local dx, dy = (p[1] - q[1]) * w, (p[2] - q[2]) * h
			if dx * dx + dy * dy <= r2 then sum = sum + q[3] end
		end
		if sum > most then bestX, bestY, most = p[1], p[2], sum end
	end
	return bestX, bestY
end

local zoneNames = {}
function G.ZoneName(zone)
	if zoneNames[zone] then return zoneNames[zone] end
	if not (C_Map and C_Map.GetMapInfo) then return nil end
	local ok, info = pcall(C_Map.GetMapInfo, zone)
	local name = ok and type(info) == "table" and plain(info.name) or nil
	if type(name) == "string" and name ~= "" then
		zoneNames[zone] = name
		return name
	end
	return nil
end
