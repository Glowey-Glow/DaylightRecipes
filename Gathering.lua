-- Gathering: what creatures and nodes give your gathering professions, and where to farm a raw
-- material. Reads the gathering tables of Glowey's Recipes: Gathering Data (GatherLoot, GatherMobs,
-- GatherNodes, GatherZones, through DataLink.lua; their format is in Glowey's Recipes: Data's
-- README.md). This file is Glowey's Recipes' own code: it holds no data, only the way of reading it,
-- and stays quiet (every answer nil or empty) without that addon.
-- The gathering tables are an addon of their own that loads on demand: the first G.Has() loads them
-- (DataLink.lua's ns.NeedGather; in a fight, once it ends). Every caller asks G.Has() before it reads
-- them, and asks only when it needs them: a tooltip of a creature or node only with a gathering
-- profession (GatherTips.lua), an item's Farm In only for an item GatherItems names (G.Farm).
--
--   G.Has()                        the gathering data is there (loaded now if it wasn't yet)
--   G.Available()                  it is there or can be loaded, without loading it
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
--                                  own name in the client's language), or nil. A node's GUID is the
--                                  surer way (G.ObjectOf): the tooltips use it whenever the game's
--                                  tooltip data has one. The limit: an ore vein's name is not an
--                                  item's ("Copper Vein" gives Copper Ore) and the game has no call
--                                  for a world object's name by its entry, so on a client in another
--                                  language a vein is found by its GUID only.
--   G.Sources(item)                where an item comes from: { { kind, entry, line, chance, count }, ... }
--   G.Farm(item, who)              the zones to farm it, best first (below); who: { level, faction,
--                                  skills } (yours when left out)
--   G.Spot(zone, item, who)        the busiest spot of that item's sources in a zone: x, y (0-1)
--   G.ZoneName(uiMapID)            the zone's name from the game (C_Map.GetMapInfo), or nil
--   G.Here()                       the zone you're in (a uiMapID the data has), or nil
--   G.LevelZones(line, rank, who)  where to gather at that skill to raise it, best first (below)
--   G.Ladder(line, who)            the skill bands of a gathering profession, each with its zones
--   G.ZoneList(zone, have)         what your gathering professions can take in a zone: a row a
--                                  material, with its skill, color and spawns
--   G.ZoneItems(zone)              every material a zone gives (gathered, skinned, fished, cloth)
--   G.Self(item, who)              you can gather it yourself now (or smelt it from ore you can mine):
--                                  the Leveling Guide's Gather It Yourself (Plan.lua)
--   G.SkillKey()                   your gathering skills in a few characters (what a route rests on)
--
-- How a zone is scored for an item (G.Farm): for each source of the item in the zone, how many of
-- it a visit can bring, by square kilometer of the zone (so a small zone full of it beats a big one
-- with a few more): a node's or a creature's spawns x the item's chance x its count; cloth, the
-- zone's droppers' kills x cloth a kill; open water, a fixed share for the catch chance (FISH_KM2).
-- Only sources you can gather now count (your profession and skill; a creature at most a few
-- levels over yours; cloth droppers your faction may fight), and a zone well over your level counts
-- for less, and the other faction's home zones (its lanes up to level 30, GatherLanes.lua) count for a
-- third, as for leveling. With none you can gather anywhere, every source counts, so the tooltip still says where
-- it comes from. Instances and the capital cities are left out (a run is not farming the zone,
-- and a city's map holds only a few of the zone around it's points).
-- How a zone is scored for raising a skill (G.LevelZones): the spawns there that give a point at
-- that skill (orange counts whole, yellow three quarters, green a quarter, gray and red nothing; a
-- creature only up to a few levels over yours), by square kilometer, then
--   * twice for a zone a gathering guide names for that skill band (GatherLanes.lua's bands),
--   * half again for a zone on your faction's leveling path at your level (its lanes),
--   * a third for the other faction's home zones (on only its lanes, up to level 30),
--   * a quarter for a zone well over your level.
-- Fishing has no nodes to count: a zone counts by how sure a catch is there at that skill.
-- No polling: everything here is worked out when asked and kept until your level or skills change
-- (and the zone you're in, until the game says you're in another).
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
	if type(ns.GatherZones) == "table" and type(ns.GatherLoot) == "table" then return true end
	return ns.NeedGather ~= nil and ns.NeedGather() or false
end

-- The gathering data is there, or can be loaded (installed and on), without loading it.
function G.Available()
	if type(ns.GatherZones) == "table" and type(ns.GatherLoot) == "table" then return true end
	return ns.GatherState ~= nil and ns.GatherState() ~= "missing"
end

-- Whether an item may have a place to farm it, without loading the gathering tables: the small
-- GatherItems table of Glowey's Recipes: Data names every item they have (without it, any may).
local function MayFarm(item)
	local set = rawget(ns, "GatherItems")
	return type(set) ~= "table" or set[item] == true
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
local farmed, leveled, listed, selfs = {}, {}, {}, {}
local here, hereRead = nil, false
local function Forget()
	skills = nil
	for k in pairs(farmed) do farmed[k] = nil end
	for k in pairs(leveled) do leveled[k] = nil end
	for k in pairs(listed) do listed[k] = nil end
	for k in pairs(selfs) do selfs[k] = nil end
end
G.Forget = Forget
local keptFor            -- your gathering skills and level the kept answers were made for
if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	f:RegisterEvent("SKILL_LINES_CHANGED")
	f:RegisterEvent("PLAYER_LEVEL_UP")
	-- (A herb's name the game didn't have yet: GloweyLib's Items.lua, G.NameArrived below. Going
	-- into another zone: Zone.lua tells G.Moved, below.)
	f:SetScript("OnEvent", function(_, event)
		-- (The game says so for any skill line, a weapon's in a fight among them: only a change of
		-- your gathering skills or your level sends the answers kept here away.)
		if event == "SKILL_LINES_CHANGED" then
			skills = nil
			local key = G.SkillKey() .. "@" .. tostring(type(UnitLevel) == "function" and plain(UnitLevel("player")) or "")
			if key == keptFor then return end
			keptFor = key
		end
		Forget()
	end)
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
-- it gives (Peacebloom gives Peacebloom), that item's name in the client's language: only a name
-- the game itself has (C_Item.IsItemDataCachedByID, then C_Item.GetItemNameByID: never the data's
-- English stand-in, so a German client is never left with English names only). A herb's item the
-- game doesn't have yet is asked for (GloweyLib's Items.lua: C_Item.RequestLoadItemDataByID), and
-- the names are made again when it comes (GET_ITEM_INFO_RECEIVED, heard only while something
-- waits: an event, never a timer).
-- (C_Item's three calls: Blizzard_APIDocumentationGenerated/ItemDocumentation.lua.)
local byName, stale = nil, true
local awaited = {}      -- itemID -> true: a herb's name the game hasn't sent yet
local function GameName(item)
	local C = rawget(_G, "C_Item")
	if type(C) ~= "table" then return nil end
	local name
	local cached = true
	if type(C.IsItemDataCachedByID) == "function" then
		local ok, yes = pcall(C.IsItemDataCachedByID, item)
		if ok and yes == false then cached = false end
	end
	if cached and type(C.GetItemNameByID) == "function" then
		local ok, n = pcall(C.GetItemNameByID, item)
		if ok then name = plain(n) end
	end
	if type(name) == "string" and name ~= "" then
		awaited[item] = nil
		return name
	end
	if not awaited[item] then
		awaited[item] = true
		ns.Items.Want(item, "DaylightRecipes.gather", G.NameArrived)
	end
	return nil
end
local function Names()
	if byName and not stale then return byName end
	stale = false
	byName = byName or {}
	for entry, node in pairs(ns.GatherNodes or {}) do
		local english = node[4]
		if type(english) == "string" then
			byName[english] = byName[english] or entry
			local loot = ns.GatherLoot and ns.GatherLoot[node[2]]
			local item = loot and loot[1]
			if node[3] == HERB and item and ns.ItemNames and ns.ItemNames[item] == english then
				local name = GameName(item)
				if name and name ~= english then byName[name] = byName[name] or entry end
			end
		end
	end
	return byName
end
-- An item's info came from the server: the names are made again if it's a herb's we waited for.
function G.NameArrived(itemID)
	if itemID and awaited[itemID] then
		awaited[itemID] = nil
		stale = true
	end
end
function G.NodeByName(name)
	name = plain(name)
	if type(name) ~= "string" or name == "" or not G.Has() then return nil end
	return Names()[name]
end

-- ---------------------------------------------------------------------------------------------
-- Where an item comes from
-- ---------------------------------------------------------------------------------------------

-- The index: item -> { source, ... }, every source one number (kept for the session, so kept small:
-- a table a source made it 2 MB). A source is (id * 4096 + sub) * 4 + kind: kind 0 a node (id its
-- entry, sub its row in the node's loot), 1 a creature (id its entry, sub its skill line's pair * 64
-- + the row), 2 open water (id the zone, sub the row), 3 cloth (id the zone, sub its band of the
-- zone's cloth for the item). Chance, count, levels and the rest are read from the tables when a
-- source is read back (Source).
local index
-- (Which zones each node and creature spawns in, so an item's zones are found from its sources,
-- not by going through every zone for each of them.)
local spawnsIn
local NODE, MOB, WATER, CLOTH = 0, 1, 2, 3
local function Pack(kind, id, sub) return (id * 4096 + sub) * 4 + kind end
local function Add(item, src)
	local list = index[item]
	if not list then
		list = {}
		index[item] = list
	end
	list[#list + 1] = src
end
-- A source of an item read back: { kind, entry or zone, line, chance, count, ... } as G.Sources gives it.
local function Source(item, v)
	local kind = v % 4
	local rest = (v - kind) / 4
	local sub = rest % 4096
	local id = (rest - sub) / 4096
	if kind == NODE then
		local node = ns.GatherNodes[id]
		local rows, i = ns.GatherLoot[node[2]], sub * 3 + 1
		return { kind = "node", entry = id, line = node[3], skill = node[1] or nil, chance = rows[i + 1], count = rows[i + 2] }
	elseif kind == MOB then
		local mob = ns.GatherMobs[id]
		local j, i = 3 + math.floor(sub / 64) * 2, (sub % 64) * 3 + 1
		local rows = ns.GatherLoot[mob[j + 1]]
		return { kind = "mob", entry = id, line = mob[j], lo = mob[1], hi = mob[2], chance = rows[i + 1], count = rows[i + 2] }
	elseif kind == WATER then
		local z = ns.GatherZones[id]
		local rows, i = ns.GatherLoot[z.fish[2]], sub * 3 + 1
		return { kind = "fish", zone = id, base = z.fish[1], line = FISH, chance = rows[i + 1], count = rows[i + 2] }
	end
	local b = ns.GatherZones[id].cloth[item][sub]
	return { kind = "cloth", zone = id, need = b[1], lo = b[2], hi = b[3], kills = b[4], perKill = b[5], points = b[6], who = b[8] }
end
local function Index()
	if index then return index end
	-- (Not kept while the tables aren't here: they may load later. DataLink.lua's ns.OnGather.)
	if not G.Has() then return {} end
	index, spawnsIn = {}, { node = {}, mob = {} }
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
		for i = 1, #(rows or {}), 3 do Add(rows[i], Pack(NODE, entry, (i - 1) / 3)) end
	end
	for entry, mob in pairs(ns.GatherMobs or {}) do
		for j = 3, #mob, 2 do
			local rows = loot[mob[j + 1]]
			for i = 1, #(rows or {}), 3 do Add(rows[i], Pack(MOB, entry, (j - 3) / 2 * 64 + (i - 1) / 3)) end
		end
	end
	-- (Open water and cloth are a zone's own: found zone by zone in G.Farm, and named here once.)
	for zone, z in pairs(ns.GatherZones) do
		if z.fish then
			local rows = loot[z.fish[2]]
			for i = 1, #(rows or {}), 3 do Add(rows[i], Pack(WATER, zone, (i - 1) / 3)) end
		end
		for item, bands in pairs(z.cloth or {}) do
			for k = 1, #bands do Add(item, Pack(CLOTH, zone, k)) end
		end
	end
	return index
end
-- An item's sources, read back (a new list each call: kept by no one).
local function Sources(item)
	local packed = Index()[item]
	if not packed then return nil end
	local out = {}
	for i, v in ipairs(packed) do out[i] = Source(item, v) end
	return out
end
function G.Sources(item)
	if not MayFarm(item) then return nil end
	return Sources(item)
end
-- Whether an item is a raw material we know a farming zone for.
function G.Farmable(item) return item ~= nil and MayFarm(item) and Index()[item] ~= nil end

-- A source's skill line and the skill it asks for (nil: none). A creature's Skinning is its highest
-- level's, as the tooltips and the leveling zones have it (G.UnitLoot, Worthwhile): every one of
-- them can be skinned then.
function G.Need(src)
	if src.kind == "node" then return src.line, src.skill end
	if src.kind == "mob" then
		if src.line == SKIN then return SKIN, G.SkinNeed(src.hi or src.lo) end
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
	if type(item) ~= "number" or not MayFarm(item) or not G.Has() then return nil end
	local mine = who == nil
	if mine and farmed[item] ~= nil then return farmed[item] or nil end
	who = who or You()
	local sources = Sources(item)
	if not sources then
		if mine then farmed[item] = false end
		return nil
	end
	-- (The other faction's home zones count for a third, as for leveling: G.LevelZones' FOE_SHARE.)
	local foe = G.FoeZones(who.faction == "H" and "H" or "A")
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
						if foe[zone] then amount = amount * G.FOE_SHARE end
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

-- Where in a zone the item's sources stand thickest: the point with the most of the item within
-- RADIUS yards, each spawn weighed by what it gives of the item (its chance x its count; cloth, a
-- kill's share), counting only the sources you can take now (Worth's rule) when there are any.
-- Worked out on a click: the points go into a grid of RADIUS-sized cells, so each point is weighed
-- against the cells around it only (a zone of thousands of points takes a few milliseconds), never
-- kept running.
local RADIUS = 120
function G.Spot(zone, item, who)
	local z = MayFarm(item) and G.Has() and ns.GatherZones[zone]
	local sources = z and Sources(item)
	if not sources then return nil end
	who = who or You()
	local function Gather(onlyCan)
		local pts = {}
		for _, src in ipairs(sources) do
			local s, each
			if src.kind == "node" then
				s = z.nodes and z.nodes[src.entry] and z.nodes[src.entry][2]
				each = (src.chance or 100) / 100 * (src.count or 1)
			elseif src.kind == "mob" then
				s = z.mobs and z.mobs[src.entry] and z.mobs[src.entry][2]
				each = (src.chance or 100) / 100 * (src.count or 1)
			elseif src.kind == "cloth" and src.zone == zone then
				s = src.points
				each = src.perKill or 1
			end
			if s and onlyCan then
				local _, can = Worth(src, z, zone, who)
				if not can then s = nil end
			end
			if s then
				for _, p in ipairs(G.Points(s)) do pts[#pts + 1] = { p[1], p[2], p[3] * each } end
			end
		end
		return pts
	end
	local pts = Gather(true)
	if #pts == 0 then pts = Gather(false) end
	if #pts == 0 then return nil end
	local w, h = z.w or 1000, z.h or 1000
	local grid = {}
	local function Key(cx, cy) return cx * 4096 + cy end
	for _, p in ipairs(pts) do
		p.cx, p.cy = math.floor(p[1] * w / RADIUS), math.floor(p[2] * h / RADIUS)
		local k = Key(p.cx, p.cy)
		local cell = grid[k]
		if not cell then
			cell = {}
			grid[k] = cell
		end
		cell[#cell + 1] = p
	end
	local r2 = RADIUS * RADIUS
	local bestX, bestY, most = nil, nil, -1
	for _, p in ipairs(pts) do
		local sum = 0
		for dx = -1, 1 do
			for dy = -1, 1 do
				local cell = grid[Key(p.cx + dx, p.cy + dy)]
				if cell then
					for _, q in ipairs(cell) do
						local ex, ey = (p[1] - q[1]) * w, (p[2] - q[2]) * h
						if ex * ex + ey * ey <= r2 then sum = sum + q[3] end
					end
				end
			end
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

-- You went into another zone (Zone.lua, the one zone source: the game's ZONE_CHANGED_NEW_AREA): the
-- one you're in is read again when next asked, and a page showing it is drawn again (G.OnZone,
-- GatherPage.lua).
function G.Moved()
	here, hereRead = nil, false
	if G.OnZone then G.OnZone() end
end
if ns.Zone then ns.Zone.On(G.Moved) end

-- The gathering tables arrived (DataLink.lua: loaded on the first G.Has, or after a fight): what was
-- worked out without them goes, and a page showing gathering is drawn again.
if ns.OnGather then
	ns.OnGather(function()
		index, spawnsIn = nil, nil
		stale = true
		Forget()
		G.Moved()
	end)
end

-- The zone you're in, as the data has it: the map the game puts you on, or the zone around it (a
-- city, a cave or a building has its own map inside its zone's), from Zone.lua's map. Read when
-- asked, kept until the game says you went into another zone.
function G.Here()
	if hereRead then return here end
	hereRead = true
	here = nil
	if not (G.Has() and ns.Zone) then return nil end
	local map = ns.Zone.Map()
	for _ = 1, 6 do
		if type(map) ~= "number" then break end
		local z = ns.GatherZones[map]
		if z and not z.inst then
			here = map
			break
		end
		local okInfo, info = pcall(C_Map.GetMapInfo, map)
		map = okInfo and type(info) == "table" and plain(info.parentMapID) or nil
	end
	return here
end

-- ---------------------------------------------------------------------------------------------
-- Leveling a gathering profession: where to gather at a skill
-- ---------------------------------------------------------------------------------------------

local WEIGHT = { [1] = 1, [2] = 0.75, [3] = 0.25 }   -- a point's share by color: orange, yellow, green
local BAND_BOOST, LANE_BOOST, FOE_SHARE, OVER_SHARE = 2, 1.5, 1 / 3, 0.25
local FOE_TO = 30           -- the other faction's lanes up to this level are its home zones
local LANE_SLACK = 2        -- a lane counts this many levels either side of its own
G.BAND_BOOST, G.LANE_BOOST, G.FOE_SHARE = BAND_BOOST, LANE_BOOST, FOE_SHARE

local function Side(who) return who and who.faction == "H" and "H" or "A" end

local function KM2(z) return math.max(0.05, (z.w or 1000) * (z.h or 1000) / 1e6) end
-- (A zone a visit gathers in: no instance, no city-sized map.)
local function Open(z) return z ~= nil and not z.inst and (z.w or 0) * (z.h or 0) / 1e6 >= MIN_KM2 end
G.Open = Open

-- The item a loot key gives most of (its chance times its count).
local function MainItem(key)
	local rows = ns.GatherLoot and ns.GatherLoot[key]
	local best, most
	for i = 1, #(rows or {}), 3 do
		local v = (rows[i + 1] or 0) * (rows[i + 2] or 1)
		if not most or v > most then best, most = rows[i], v end
	end
	return best
end
G.MainItem = MainItem

-- Zones on a faction's leveling path at a level: { [uiMapID] = true }.
function G.LaneZones(level, side)
	local out = {}
	for _, lane in ipairs(ns.GatherLanes and ns.GatherLanes[side] or {}) do
		if level >= lane[1] - LANE_SLACK and level <= lane[2] + LANE_SLACK then
			for _, zone in ipairs(lane[3]) do out[zone] = true end
		end
	end
	return out
end

-- Zones a gathering guide names for a skill band: { [uiMapID] = true }.
function G.BandZones(line, rank, side)
	local out = {}
	local list = ns.GatherBands and ns.GatherBands[line] and ns.GatherBands[line][side]
	for _, band in ipairs(list or {}) do
		if rank >= band[1] and (rank < band[2] or (rank == band[2] and band[2] >= 300)) then
			for _, zone in ipairs(band[3]) do out[zone] = true end
		end
	end
	return out
end

-- The other faction's home zones (on its lanes up to FOE_TO and never on yours): { [uiMapID] = true }.
local foes = {}
function G.FoeZones(side)
	if foes[side] then return foes[side] end
	local lanes = ns.GatherLanes or {}
	local mine, theirs = {}, {}
	for _, lane in ipairs(lanes[side] or {}) do
		for _, zone in ipairs(lane[3]) do mine[zone] = true end
	end
	for _, lane in ipairs(lanes[side == "H" and "A" or "H"] or {}) do
		if lane[2] <= FOE_TO then
			for _, zone in ipairs(lane[3]) do
				if not mine[zone] then theirs[zone] = true end
			end
		end
	end
	foes[side] = theirs
	return theirs
end

-- How sure a cast is to catch something in a zone at a fishing skill (0-1; G.Farm's own rule: sure
-- from the zone's fishing level + 95).
function G.CatchRate(rank, base)
	return math.max(0, math.min(1, ((rank or 0) - (base or 0) + 5) / 100))
end

-- What gives points in a zone at a skill: how much (spawns that give a point, by their color's
-- share, a square kilometer), and the material of the kind giving the most there:
-- { item, need, difficulty, spawns }.
local function Worthwhile(z, line, rank, who)
	local total, best, bestAmount = 0, nil, 0
	for entry, e in pairs(z.nodes or {}) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		if node and node[3] == line and node[1] then
			local d = G.Difficulty(rank, node[1])
			local w = WEIGHT[d]
			if w then
				local amount = e[1] * w
				total = total + amount
				if amount > bestAmount then
					best, bestAmount = { item = MainItem(node[2]), need = node[1], difficulty = d, spawns = e[1] }, amount
				end
			end
		end
	end
	for entry, e in pairs(z.mobs or {}) do
		local mob = ns.GatherMobs and ns.GatherMobs[entry]
		if mob and (mob[1] or 0) <= who.level + OVER_LEVEL then
			for j = 3, #mob, 2 do
				if mob[j] == line then
					local need = G.SkinNeed(mob[2])
					local d = G.Difficulty(rank, need)
					local w = WEIGHT[d]
					if w then
						local amount = e[1] * w
						total = total + amount
						if amount > bestAmount then
							best, bestAmount = { item = MainItem(mob[j + 1]), need = need, difficulty = d, spawns = e[1] }, amount
						end
					end
				end
			end
		end
	end
	return total / KM2(z), best
end

-- Where to gather at a skill to raise it, best first (at most `top`, 3 when left out):
-- { { zone, score, band (a guide names it for that skill), lane (on your leveling path), foe (the
-- other faction's home), best = { item, need, difficulty, spawns }, rate (Fishing: a cast's chance
-- to catch) }, ... }. who: { level, faction } (yours when left out). Kept until your skills or
-- level change.
function G.LevelZones(line, rank, who, top)
	if not (G.Has() and GATHER[line]) then return {} end
	who = who or You()
	rank = math.max(1, math.floor(tonumber(rank) or 1))
	top = top or 3
	local side = Side(who)
	local key = table.concat({ line, rank, who.level, side, top }, ":")
	if leveled[key] then return leveled[key] end
	local band, lane, foe = G.BandZones(line, rank, side), G.LaneZones(who.level, side), G.FoeZones(side)
	local out = {}
	for zone, z in pairs(ns.GatherZones) do
		if Open(z) then
			local score, best, rate = 0, nil, nil
			if line == FISH then
				if z.fish then
					rate = G.CatchRate(rank, z.fish[1])
					-- (Under half the casts catching: not a place to fish yet.)
					if rate >= 0.5 then
						score = rate * rate
						best = { item = MainItem(z.fish[2]), need = math.max(1, z.fish[1] + 95) }
					end
				end
			else
				score, best = Worthwhile(z, line, rank, who)
			end
			if score > 0 and best and best.item then
				if band[zone] then score = score * BAND_BOOST end
				if lane[zone] then score = score * LANE_BOOST end
				if foe[zone] then score = score * FOE_SHARE end
				if (z.lo or 1) > who.level + 5 then score = score * OVER_SHARE end
				out[#out + 1] = { zone = zone, score = score, band = band[zone] or nil, lane = lane[zone] or nil,
					foe = foe[zone] or nil, best = best, rate = rate }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.zone < b.zone
	end)
	for i = #out, top + 1, -1 do out[i] = nil end
	leveled[key] = out
	return out
end

-- The bands a gathering profession is leveled in, first to last: { { from, to, zones (G.LevelZones
-- at the band's middle) }, ... }: a gathering guide's bands for Herbalism, Mining and Skinning (your
-- faction's), Fishing's by rank.
local FISH_BANDS = { { 1, 75 }, { 75, 150 }, { 150, 225 }, { 225, 300 } }
function G.Ladder(line, who)
	if not (G.Has() and GATHER[line]) then return {} end
	who = who or You()
	local list = ns.GatherBands and ns.GatherBands[line] and ns.GatherBands[line][Side(who)]
	if not list or #list == 0 then list = FISH_BANDS end
	local bands = {}
	for _, b in ipairs(list) do bands[#bands + 1] = { from = b[1], to = b[2] } end
	table.sort(bands, function(a, b)
		if a.from ~= b.from then return a.from < b.from end
		return a.to < b.to
	end)
	for _, b in ipairs(bands) do
		b.zones = G.LevelZones(line, math.floor((b.from + b.to) / 2), who)
	end
	return bands
end

-- What your gathering professions can take in a zone, a row a material: { { line, item, kind ("node",
-- "mob", "water"), need (the least skill it asks; nil for a fishing pool or open water), needHi (the
-- most, for creatures), difficulty (at your skill), spawns, base (open water's fishing level) }, ... },
-- by profession, then skill. have: { [line] = rank } (yours when left out; kept until they change).
local LINE_ORDER = { [HERB] = 1, [MINE] = 2, [SKIN] = 3, [FISH] = 4 }
function G.ZoneList(zone, have)
	local z = G.Has() and ns.GatherZones[zone]
	if not z then return {} end
	local mine = have == nil
	have = have or G.Skills()
	if mine and listed[zone] then return listed[zone] end
	local byKey, out = {}, {}
	local function Row(line, item, kind, need, spawns)
		if not item then return nil end
		local key = line .. ":" .. item .. ":" .. kind
		local r = byKey[key]
		if not r then
			r = { line = line, item = item, kind = kind, spawns = 0 }
			byKey[key] = r
			out[#out + 1] = r
		end
		r.spawns = r.spawns + (spawns or 0)
		if need then
			if not r.need or need < r.need then r.need = need end
			if not r.needHi or need > r.needHi then r.needHi = need end
		end
		return r
	end
	for entry, e in pairs(z.nodes or {}) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		if node and have[node[3]] then Row(node[3], MainItem(node[2]), "node", node[1] or nil, e[1]) end
	end
	for entry, e in pairs(z.mobs or {}) do
		local mob = ns.GatherMobs and ns.GatherMobs[entry]
		for j = 3, #(mob or {}), 2 do
			local line = mob[j]
			if GATHER[line] and have[line] then Row(line, MainItem(mob[j + 1]), "mob", G.SkinNeed(mob[2]), e[1]) end
		end
	end
	if z.fish and have[FISH] then
		local r = Row(FISH, MainItem(z.fish[2]), "water", nil, 0)
		if r then r.base = z.fish[1] end
	end
	for _, r in ipairs(out) do
		r.difficulty = r.need and G.Difficulty(have[r.line], r.need) or nil
		-- (A point several kinds of node share counts by this kind's share: a whole number shown.)
		r.spawns = math.floor(r.spawns + 0.5)
	end
	table.sort(out, function(a, b)
		local la, lb = LINE_ORDER[a.line] or 9, LINE_ORDER[b.line] or 9
		if la ~= lb then return la < lb end
		if (a.need or 0) ~= (b.need or 0) then return (a.need or 0) < (b.need or 0) end
		if a.kind ~= b.kind then return a.kind < b.kind end
		return a.item < b.item
	end)
	if mine then listed[zone] = out end
	return out
end

-- Every material a zone gives, whoever can take it: { [item] = { line (nil for cloth and what
-- creatures drop), need, kind } } (for what your guides need from it). A zone's data never changes:
-- kept for the session.
local zoneItems = {}
function G.ZoneItems(zone)
	if zoneItems[zone] then return zoneItems[zone] end
	local z = G.Has() and ns.GatherZones[zone]
	local out = {}
	if not z then return out end
	local function Put(item, line, need, kind)
		if not item then return end
		local e = out[item]
		if not e or (need or 0) < (e.need or 0) then out[item] = { line = line, need = need, kind = kind } end
	end
	local loot = ns.GatherLoot
	for entry in pairs(z.nodes or {}) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		local rows = node and loot[node[2]]
		for i = 1, #(rows or {}), 3 do Put(rows[i], node[3], node[1] or nil, "node") end
	end
	for entry in pairs(z.mobs or {}) do
		local mob = ns.GatherMobs and ns.GatherMobs[entry]
		for j = 3, #(mob or {}), 2 do
			local rows = loot[mob[j + 1]]
			local line = mob[j]
			for i = 1, #(rows or {}), 3 do
				Put(rows[i], GATHER[line] and line or nil, line == SKIN and G.SkinNeed(mob[2]) or nil, "mob")
			end
		end
	end
	if z.fish then
		local rows = loot[z.fish[2]]
		for i = 1, #(rows or {}), 3 do Put(rows[i], FISH, nil, "water") end
	end
	for item in pairs(z.cloth or {}) do Put(item, nil, nil, "cloth") end
	zoneItems[zone] = out
	return out
end

-- Every zone a visit gathers in, for a zone picker: { uiMapID, ... }, by its levels, then its id.
function G.Zones()
	local out = {}
	if not G.Has() then return out end
	for zone, z in pairs(ns.GatherZones) do
		if Open(z) then out[#out + 1] = zone end
	end
	table.sort(out, function(a, b)
		local za, zb = ns.GatherZones[a], ns.GatherZones[b]
		if (za.lo or 0) ~= (zb.lo or 0) then return (za.lo or 0) < (zb.lo or 0) end
		return a < b
	end)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Gather It Yourself
-- ---------------------------------------------------------------------------------------------

-- The smelting recipes (Mining's, in the recipe data) by the bar they make: { [bar] = { spell, ... } }.
local smelts
local function Smelts()
	if smelts then return smelts end
	smelts = {}
	for spell, data in pairs(ns.Recipes or {}) do
		local made = data[1] == MINE and data[4]
		if type(made) == "table" and made[1] then
			local list = smelts[made[1]] or {}
			smelts[made[1]] = list
			list[#list + 1] = spell
		end
	end
	return smelts
end

-- Whether you can gather an item yourself now: one of its sources your gathering professions take
-- at your skill (a herb's or an ore's node, a creature to skin at most a few levels over yours, a
-- fishing pool or open water; never cloth, which any kill drops), or a bar a smelting recipe makes,
-- at your Mining, from what you can mine. who: { level, skills } (yours when left out: kept until
-- your skills or level change).
function G.Self(item, who, depth)
	if type(item) ~= "number" or not G.Has() then return false end
	local mine = who == nil
	if mine and selfs[item] ~= nil then return selfs[item] end
	who = who or You()
	local have = who.skills or {}
	local can = false
	for _, src in ipairs(Sources(item) or {}) do
		local line, need = G.Need(src)
		-- (Fishing: only where at least half the casts catch, as the leveling zones count a place
		-- to fish: G.CatchRate.)
		if src.kind ~= "cloth" and line and GATHER[line] and have[line] and (not need or have[line] >= need)
			and (src.kind ~= "mob" or (src.lo or 0) <= (who.level or 60) + OVER_LEVEL)
			and (src.kind ~= "fish" or G.CatchRate(have[FISH], src.base) >= 0.5) then
			can = true
			break
		end
	end
	-- (A bar: smelted from what you mine, one level down.)
	if not can and have[MINE] and (depth or 0) < 1 then
		for _, spell in ipairs(Smelts()[item] or {}) do
			local data = ns.Recipes[spell]
			local t = type(data[2]) == "table" and data[2] or {}
			local mats = type(data[3]) == "table" and data[3] or {}
			if #mats > 0 and have[MINE] >= (t[1] or 0) then
				local all = true
				for i = 1, #mats, 2 do
					if not G.Self(mats[i], who, (depth or 0) + 1) then
						all = false
						break
					end
				end
				if all then
					can = true
					break
				end
			end
		end
	end
	if mine then selfs[item] = can end
	return can
end

-- Your gathering skills in a few characters ("182=120,186=75"): a route that weighs what you can
-- gather is worked out again when they change.
function G.SkillKey()
	local parts = {}
	local have = G.Skills()
	for _, line in ipairs(G.LINES) do
		if have[line] then parts[#parts + 1] = line .. "=" .. have[line] end
	end
	return table.concat(parts, ",")
end
