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
--   G.CanNode(entry, name)         whether this character can gather that node now: its line known
--                                  and the skill at its need (the map's pins: owner, 2026-12-16)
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
--   G.ZoneFor(item, who)           the one zone for a character to gather it in, and whether its level suits
--                                  (the leveling guide's rule: Safe); an alt's too
--   G.Spot(zone, item, who)        the busiest spot of that item's sources in a zone: x, y (0-1)
--   G.ZoneName(uiMapID)            the zone's name from the game (C_Map.GetMapInfo), or nil
--   G.Here()                       the zone you're in (a uiMapID the data has), or nil
--   G.LevelZones(line, rank, who)  where to gather at that skill to raise it, best first (below)
--   G.Stretches(line, skill, who)  the stretches from a skill to 300, each with its zones and its
--                                  count of finds (Fishing: catches); G.Ladder(line, who) from yours
--   G.Territory(zone, side)        "own", "contested", "theirs" or "enemy" (never sent there)
--   G.ZoneList(zone, have)         what your gathering professions can take in a zone: a row a
--                                  material, with its skill, color and spawns
--   G.ZoneItems(zone)              every material a zone gives (gathered, skinned, fished, cloth)
--   G.SkillKey()                   your gathering skills in a few characters (what the kept answers
--                                  rest on)
--
-- How a zone is scored for an item (G.Farm, Professionally Lost's farm rules): for each source of the
-- item in the zone, how many of it a visit can bring (a node's or a creature's spawns x the item's
-- chance x its count, a creature's and a cloth dropper's by how fast it dies at your level; open
-- water, a fixed share for the catch chance, FISH_KM2), by square kilometer (at least one). Only
-- sources you can take now count (your profession and skill; a creature at most a few levels over
-- yours, of your side's farm; cloth droppers your faction may fight), in zones that open at most a
-- few levels over yours; a zone on another continent counts for 0.4. Never: instances, capitals, the
-- other faction's territory (GatherTerritory: the client's FactionGroupMask), Forever's starting isle
-- unless you stand on it. With none you can take anywhere, every source counts (the enemy's ground
-- still never), so the tooltip still says where it comes from.
-- How a zone is chosen for raising a skill (G.Stretches, G.LevelZones, G.Ladder): Professionally
-- Lost's gathering guide, described above its code ("Leveling a gathering profession").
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

-- The player's farming blacklist (Ignore.lua): its zones and its materials, each nil while empty.
function G.Off()
	local I = ns.Ignore
	if type(I) ~= "table" or type(I.Zones) ~= "function" then return nil, nil end
	return I.Zones(), I.Items()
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
	-- (The one live reader, Character.lua, when loaded: its answer filtered to the gathering lines. An
	-- empty read isn't kept there, nor here.)
	local Ch = rawget(ns, "Character")
	if Ch and Ch.Lines then
		local out = {}
		for line, p in pairs(Ch.Lines()) do
			if GATHER[line] then out[line] = p.rank end
		end
		if next(Ch.Lines()) then skills = out end
		return out
	end
	skills = {}
	if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
		-- (Its 7 slots, nil where none: Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4.)
		local list = { GetProfessions() }
		for i = 1, 7 do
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
local farmed, leveled, listed, blocked = {}, {}, {}, {}
local zoned = {}         -- G.ZoneFor's answers, by everything they rest on (false: no zone)
local hereZone, hereRead = nil, false
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return skills, farmed, leveled, listed, blocked, zoned end,
		function(a, b, c, d, e, f) skills, farmed, leveled, listed, blocked, zoned = a, b, c, d, e, f end,
		function() return nil, {}, {}, {}, {}, {} end)
end
local function Forget()
	skills = nil
	for k in pairs(farmed) do farmed[k] = nil end
	for k in pairs(leveled) do leveled[k] = nil end
	for k in pairs(listed) do listed[k] = nil end
	for k in pairs(blocked) do blocked[k] = nil end
	for k in pairs(zoned) do zoned[k] = nil end
end
G.Forget = Forget
local keptFor            -- your gathering skills and level the kept answers were made for
-- SKILL_LINES_CHANGED's part: the skills read again; the kept answers go only when the gathering
-- skills or the level differ. (Character.lua's dispatcher calls it in its order, when loaded.)
function G.LinesChanged()
	skills = nil
	local key = G.SkillKey() .. "@" .. tostring(type(UnitLevel) == "function" and plain(UnitLevel("player")) or "")
	if key == keptFor then return end
	keptFor = key
	Forget()
end
if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	if not rawget(ns, "Character") then f:RegisterEvent("SKILL_LINES_CHANGED") end
	f:RegisterEvent("PLAYER_LEVEL_UP")
	-- (A herb's name the game didn't have yet: GloweyLib's Items.lua, G.NameArrived below. Going
	-- into another zone: Zone.lua tells G.Moved, below.)
	f:SetScript("OnEvent", function(_, event)
		-- (The game says so for any skill line, a weapon's in a fight among them: only a change of
		-- your gathering skills or your level sends the answers kept here away.)
		if event == "SKILL_LINES_CHANGED" then return G.LinesChanged() end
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

-- 5.2.0: a creature the data has no skinning loot for, skinned often enough by the player
-- (GatherFinds.SkinLoot, F.RECORDED_MIN skins): its recorded loot, in the data's shape (item,
-- percent, 1), most often first. Nil otherwise.
function G.RecordedSkin(npc)
	local F = ns.GatherFinds
	local r = F and F.SkinLoot and F.SkinLoot(npc)
	if not (r and (r.n or 0) >= (F.RECORDED_MIN or 5)) then return nil end
	local list = {}
	for item, seen in pairs(r.items or {}) do list[#list + 1] = { item, seen } end
	table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	local loot = {}
	for _, e in ipairs(list) do
		loot[#loot + 1] = e[1]
		loot[#loot + 1] = 100 * e[2] / r.n
		loot[#loot + 1] = 1
	end
	return loot, r.n
end

function G.UnitLoot(npc, have, level)
	if not G.Has() then return nil end
	local mob = ns.GatherMobs and ns.GatherMobs[npc]
	have = have or G.Skills()
	local out, skinned
	for i = 3, #(mob or {}), 2 do
		local line, key = mob[i], mob[i + 1]
		local loot = ns.GatherLoot[key]
		if GATHER[line] and have[line] and loot then
			-- (The creature's own level when the tooltip's unit says it, else the data's highest.)
			local need = G.SkinNeed(level or mob[2])
			out = out or {}
			out[#out + 1] = { line = line, need = need, difficulty = G.Difficulty(have[line], need), loot = loot }
			if line == SKIN then skinned = true end
		end
	end
	if not skinned and have[SKIN] then
		local loot, n = G.RecordedSkin(npc)
		if loot then
			local need = (level or (mob and mob[2])) and G.SkinNeed(level or mob[2]) or nil
			out = out or {}
			out[#out + 1] = { line = SKIN, need = need, difficulty = need and G.Difficulty(have[SKIN], need) or nil, loot = loot, recorded = n }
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
-- (A node can have several entries: its name gives the lowest, the one the zones' spawns have, so a spot
-- saved by name keeps its key. Entries of one name that ask or give different things: no answer, false.)
local function Named(name, entry)
	local was = byName[name]
	if was == false or was == entry then return end
	local a, b = was and ns.GatherNodes[was], ns.GatherNodes[entry]
	if a and (a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3]) then
		byName[name] = false
	elseif not a or entry < was then
		byName[name] = entry
	end
end
local function Names()
	if byName and not stale then return byName end
	stale = false
	byName = byName or {}
	for entry, node in pairs(ns.GatherNodes or {}) do
		local english = node[4]
		if type(english) == "string" then
			Named(english, entry)
			local loot = ns.GatherLoot and ns.GatherLoot[node[2]]
			local item = loot and loot[1]
			if node[3] == HERB and item and ns.ItemNames and ns.ItemNames[item] == english then
				local name = GameName(item)
				if name and name ~= english then Named(name, entry) end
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
	return Names()[name] or nil
end

-- Whether this character can gather node `entry` (or the node a spot saved by `name` only is) now:
-- its skill line is one the game lists now and the skill reaches the node's need (a fishing pool,
-- need false, asks Fishing only). Recorded spots are the account's (every alt's casts, GatherMate2
-- and Professionally Lost imports), so the map shows only these (routes research B11/B12, owner
-- answer 4 of 2026-12-16: no gray "no skill" pins, no red "not yet" ones; they come as the skill rises).
function G.CanNode(entry, name)
	if not entry and name then entry = G.NodeByName(name) end
	local node = entry and ns.GatherNodes and ns.GatherNodes[entry]
	if type(node) ~= "table" then return false end
	local rank = G.Skills()[node[3]]
	if type(rank) ~= "number" then return false end
	return type(node[1]) ~= "number" or rank >= node[1]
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

-- Whose ground a zone is, for a side ("A" or "H"): "own", "contested", "theirs" (contested ground
-- the other side levels on: its towns, flight paths and quests) or "enemy" (the other side's
-- territory: the client's AreaTable FactionGroupMask, GatherTerritory in the gathering data). No
-- farm spot, leveling zone or pin sends a player onto enemy ground (Professionally Lost's rule:
-- there is always another spot). LEANS: contested zones one side levels on.
local LEANS = { A = { [1433] = true, [1431] = true, [1437] = true }, H = {} }
local OTHER = { A = "H", H = "A" }
function G.Territory(zone, side)
	local enemy = OTHER[side]
	if not enemy then return "contested" end
	local land = ns.GatherTerritory or {}
	if land[zone] == side or LEANS[side][zone] then return "own" end
	if land[zone] == enemy then return "enemy" end
	if LEANS[enemy][zone] then return "theirs" end
	return "contested"
end
function G.EnemyGround(zone, side) return G.Territory(zone, side) == "enemy" end

-- Capital cities (a few spawns, on top of the zone around them) and Forever's starting isle (only
-- a player standing on it gets there: its two maps stand for the one the data has).
G.SKIP = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
G.START_ONLY = { [2521] = 2521, [2665] = 2521 }
local function StartShut(zone, here) return G.START_ONLY[zone] ~= nil and not (here and G.START_ONLY[here]) end
G.StartShut = StartShut

-- How fast a creature dies to a character of a level, as a share of an even fight's (four or more
-- levels over: hardly at all).
function G.KillSpeed(mobLevel, level)
	if not (mobLevel and level) then return 1 end
	local diff = mobLevel - level
	if diff >= 4 then return 0.15 end
	return math.max(0.4, math.min(1.4, 1 - 0.12 * diff))
end

-- How much of the item one source in one zone gives a visit (spawns x chance x count, a creature's
-- by how fast it dies), and whether you can take it now (the second answer).
local function Worth(src, z, zone, who)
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
		if (src.lo or 0) > who.level + OVER_LEVEL then can = false end
		if ns.GatherSides and ns.GatherSides[src.entry] and ns.GatherSides[src.entry] ~= who.faction then can = false end
		amount = e[1] * src.chance / 100 * src.count * G.KillSpeed(((src.lo or who.level) + (src.hi or src.lo or who.level)) / 2, who.level)
	elseif src.kind == "fish" then
		if src.zone ~= zone then return 0 end
		return FISH_KM2 * src.chance / 100 * src.count * G.CatchRate(who.skills[FISH] or 0, src.base) , can
	elseif src.kind == "cloth" then
		if src.zone ~= zone then return 0 end
		if (src.need or 0) > who.level + OVER_LEVEL then can = false end
		if src.who and src.who ~= who.faction then can = false end
		amount = (src.kills or 0) * (src.perKill or 0) * G.KillSpeed(((src.lo or who.level) + (src.hi or who.level)) / 2, who.level)
	end
	return amount, can
end

local function You()
	local level = type(UnitLevel) == "function" and plain(UnitLevel("player")) or 60
	return { level = type(level) == "number" and level or 60, faction = ns.Faction and ns.Faction() or "A", skills = G.Skills() }
end
G.You = You

-- The zones to farm an item, best first (at most TOP): { { zone = uiMapID, score, can (you can take it
-- there now), best = the source giving the most there, need = { line, skill } the best one asks for,
-- ground = G.Territory's word }, ... }. Nearest first: the zone you stand in when it gives the item,
-- then the zones of your continent, and another continent's only when none of yours gives it (a
-- soft 0.4 for the boat let a richer zone across the sea win: owner report, 2026-12-10); within
-- those, what a zone gives a visit by square kilometer (at least one).
-- Left out: instances, capitals, the other faction's territory, Forever's starting isle unless you
-- stand on it, and (for what you can take now) a zone whose creatures start over your level + 3.
-- With none you can take anywhere every source counts, so the tooltip still says where it comes
-- from (the enemy's territory still never). Kept per item and the zone you're in.
function G.Farm(item, who)
	if type(item) ~= "number" or not MayFarm(item) or not G.Has() then return nil end
	-- (The player's blacklist: never this material, never these zones, whatever else gives it.)
	local offZones, offItems = G.Off()
	if offItems and offItems[item] then return nil end
	local mine = who == nil
	local here = who and who.here
	if here == nil and mine then here = G.Here() end
	local kept = mine and farmed[item]
	if kept and kept.here == (here or 0) then return kept.list or nil end
	who = who or You()
	local sources = Sources(item)
	if not sources then
		if mine then farmed[item] = { here = here or 0, list = false } end
		return nil
	end
	local side = who.faction == "H" and "H" or "A"
	local home = here and ns.GatherZones[here] and ns.GatherZones[here].map
	local function Score(allowAll, continent)
		local byZone, order = {}, {}
		for _, src in ipairs(sources) do
			local zones = src.zone and { src.zone } or (spawnsIn[src.kind] and spawnsIn[src.kind][src.entry]) or {}
			for _, zone in ipairs(zones) do
				local z = ns.GatherZones[zone]
				if z and not z.inst and not G.SKIP[zone] and not (offZones and offZones[zone]) and (z.w or 0) * (z.h or 0) / 1e6 >= MIN_KM2
					and not G.EnemyGround(zone, side) and not StartShut(zone, here)
					and (continent == nil or z.map == continent)
					and (allowAll or (z.lo or 1) <= who.level + OVER_LEVEL) then
					local amount, can = Worth(src, z, zone, who)
					if amount > 0 and (can or allowAll) then
						amount = amount / math.max(1, (z.w or 1000) * (z.h or 1000) / 1e6)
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
				need = line and { line, skill } or nil, ground = G.Territory(e.zone, side) }
		end
		table.sort(out, function(a, b)
			local ah, bh = a.zone == here, b.zone == here
			if ah ~= bh then return ah end
			if a.score ~= b.score then return a.score > b.score end
			return a.zone < b.zone
		end)
		for i = #out, TOP + 1, -1 do out[i] = nil end
		return out
	end
	-- (What you can take now on your continent, then anywhere; then every source, the same way.)
	local list = {}
	for _, allowAll in ipairs({ false, true }) do
		if home ~= nil and #list == 0 then list = Score(allowAll, home) end
		if #list == 0 then list = Score(allowAll, nil) end
	end
	if #list == 0 then list = nil end
	if mine then farmed[item] = { here = here or 0, list = list or false } end
	return list
end

-- Whether the player's blacklist leaves no way to farm an item: the material itself, or every zone
-- that gives it (those G.Farm would never name don't count: instances, capitals, enemy ground).
function G.Blocked(item)
	local offZones, offItems = G.Off()
	if offItems and offItems[item] then return true end
	if not (offZones and type(item) == "number" and MayFarm(item) and G.Has()) then return false end
	if blocked[item] ~= nil then return blocked[item] end
	local side = ns.Faction and ns.Faction() == "H" and "H" or "A"
	local off, open = false, false
	for _, src in ipairs(Sources(item) or {}) do
		for _, zone in ipairs(src.zone and { src.zone } or (spawnsIn[src.kind] and spawnsIn[src.kind][src.entry]) or {}) do
			if G.Open(ns.GatherZones[zone]) and not G.SKIP[zone] and not G.EnemyGround(zone, side) then
				if offZones[zone] then off = true else open = true end
			end
		end
	end
	blocked[item] = off and not open
	return blocked[item]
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
	hereZone, hereRead = nil, false
	if G.OnZone then G.OnZone() end
end
if ns.Zone then ns.Zone.On(G.Moved) end

-- The gathering tables arrived (DataLink.lua: loaded on the first G.Has, or after a fight): what was
-- worked out without them goes, and a page showing gathering is drawn again.
if ns.OnGather then
	ns.OnGather(function()
		index, spawnsIn = nil, nil
		stale = true
		if G.ForgetPlaced then G.ForgetPlaced() end
		Forget()
		G.Moved()
	end)
end

-- The zone you're in, as the data has it: the map the game puts you on, or the zone around it (a
-- city, a cave or a building has its own map inside its zone's), from Zone.lua's map. Read when
-- asked, kept until the game says you went into another zone.
function G.Here()
	if hereRead then return hereZone end
	-- (Not latched before the gathering data is there: asked again then, so a spot saved meanwhile
	-- never falls back to a city or cave map that no loop reads. M12, 2026-12-09.)
	if not (G.Has() and ns.Zone) then return nil end
	hereRead = true
	hereZone = nil
	local map = ns.Zone.Map()
	for _ = 1, 6 do
		if type(map) ~= "number" then break end
		local z = ns.GatherZones[map]
		if z and not z.inst then
			hereZone = map
			break
		end
		local okInfo, info = pcall(C_Map.GetMapInfo, map)
		map = okInfo and type(info) == "table" and plain(info.parentMapID) or nil
	end
	return hereZone
end

-- ---------------------------------------------------------------------------------------------
-- Leveling a gathering profession: where to gather at a skill (Professionally Lost's gathering
-- guide, on the tables here)
-- ---------------------------------------------------------------------------------------------
-- A guide is a list of stretches from your skill to 300, each in one zone. A zone scores its
-- spawns that give a point at that skill (orange whole, yellow 0.75, green only 0.1 so the guide
-- moves on, each raised by Working Overtime), by the square root of its area, and by:
--   * whose ground it is (yours 1, contested 0.6, contested ground the other side levels on
--     0.25; the other side's territory never),
--   * how near its levels are to a character gathering at that skill (LEVEL_FIT levels off: half),
--   * 1.5 on your faction's leveling path at that level, 2 where a gathering guide names it for
--     that skill (GatherLanes.lua's bands), 0.7 for a zone the guide already left.
-- A zone needs MIN_SPAWNS that give points; one whose every point is green, or whose finds give a
-- point under MIN_YIELD of the time ("thin"), is a last resort. The first stretch stays on your
-- continent within your level; with nothing there it looks a little higher, then asks you to
-- level (a stretch with `level`). A stretch keeps its zone while that zone scores within STICKY of
-- the best (no hopping between near-equal zones); short stretches fold into the one before.
local P = {
	STEP = 5, MIN_BAND = 15, TOP = 3, SAFE = 2, MARGIN_STEP = 2, MAX_MARGIN = 60, GROUND_SLACK = 4,
	SURVIVE = 4, REACH = 12, LEVEL_WINDOW = 2, MAX_LEVEL = 60, MIN_SPAWNS = 20, STICKY = 0.8, HOME = 0.4,
	HOME_BEHIND = 0.2, HOME_SKILL = 50, HOME_LEVEL = 20, LEVEL_STRETCH = 25, GREEN = 0.1, GREEN_ONLY = 0.1,
	MIN_YIELD = 0.075, AREA_EXP = 0.5, MAX_BAND = 50, LEVEL_FIT = 12, LANE = 1.5, LEFT = 0.7, SITE = 2,
	SITE_EARLY = 5,
}
G.GUIDE = P
local GROUND = { own = 1, contested = 0.6, theirs = 0.25 }
-- Level ranges that replace the data's: Zephras Isle is a starting isle; Mount Hyjal's creatures
-- come from vanilla spill-over (its nodes are level 55-60 ground); Moonglade's guards and furbolgs
-- make it 50+. (Gather.lua has the same three now; keep both alike.)
G.ZONE_LEVELS = { [2521] = { 1, 12 }, [2482] = { 55, 60 }, [1450] = { 50, 60 } }
-- Zones offered as a stretch's "or" zone whenever they cover its targets: Mount Hyjal's data holds
-- only the three nodes GatherLite names, so its score understates it.
G.ALT_ZONES = { [2482] = true }
local MAX_SKILL = 300
local LANE_SLACK = 2        -- a lane counts this many levels either side of its own

local function Side(who) return who and who.faction == "H" and "H" or "A" end

-- (A zone a visit gathers in: no instance, no city-sized map.)
local function Open(z) return z ~= nil and not z.inst and (z.w or 0) * (z.h or 0) / 1e6 >= MIN_KM2 end
G.Open = Open

local function Levels(zone)
	local fixedLv = G.ZONE_LEVELS[zone]
	if fixedLv then return fixedLv[1], fixedLv[2] end
	local z = ns.GatherZones and ns.GatherZones[zone]
	return z and z.lo, z and z.hi
end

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

-- Zones a gathering guide names for a skill band (from SITE_EARLY points before it): { [uiMapID] = true }.
function G.BandZones(line, rank, side)
	local out = {}
	local list = ns.GatherBands and ns.GatherBands[line] and ns.GatherBands[line][side]
	for _, band in ipairs(list or {}) do
		if rank >= band[1] - P.SITE_EARLY and (rank < band[2] or (rank == band[2] and band[2] >= MAX_SKILL)) then
			for _, zone in ipairs(band[3]) do out[zone] = true end
		end
	end
	return out
end

-- The highest low creature level a zone may have for a character of a level (and the highest a
-- skinning target may be): what it survives.
function G.Workable(level) return math.max(level + P.SURVIVE, P.REACH) end
-- The level a character gathering at a skill tends to be (5 at 1, 40 at 175, 60 from 275).
function G.LevelFor(skill) return math.max(1, math.min(60, math.floor(skill / 5) + 5)) end

-- A point's chance at a skill from something that asks `req` (the game's bands), with Working
-- Overtime (Calc.Talents) on top, capped at 1.
function G.Band(skill, req)
	if skill < req then return 0 end
	if skill < req + 25 then return 1 end
	if skill < req + 50 then return 0.75 end
	if skill < req + 100 then return 0.25 end
	return 0
end
local function Boost(p)
	local over = ns.Calc and ns.Calc.Talents and ns.Calc.Talents() or 0
	if p <= 0 or over <= 0 then return p end
	return math.min(1, p * (1 + over))
end
function G.Chance(skill, req) return Boost(G.Band(skill, req)) end
local function Weight(skill, req)
	local c = G.Band(skill, req)
	return c == 0.25 and P.GREEN or Boost(c)
end

-- Everything a profession gathers: { { kind, entry, req (a creature's by its highest level, as G.Need),
-- loot, level (a creature's middle level) } }.
local sourcesOf, placed = {}, {}
-- (The data came: what was placed without it goes. DataLink.lua's ns.OnGather, above.)
function G.ForgetPlaced()
	for k in pairs(sourcesOf) do sourcesOf[k] = nil end
	for k in pairs(placed) do placed[k] = nil end
end
local function LineSources(line)
	if sourcesOf[line] then return sourcesOf[line] end
	local out = {}
	if line == SKIN then
		for entry, mob in pairs(ns.GatherMobs or {}) do
			for j = 3, #mob, 2 do
				if mob[j] == SKIN then
					local level = math.floor((mob[1] + mob[2]) / 2)
					out[entry] = { kind = "mob", entry = entry, req = G.SkinNeed(mob[2]), level = level, lo = mob[1], loot = mob[j + 1] }
				end
			end
		end
	else
		for entry, node in pairs(ns.GatherNodes or {}) do
			if node[3] == line and node[1] and #(ns.GatherLoot[node[2]] or {}) > 0 then
				out[entry] = { kind = "node", entry = entry, req = node[1], loot = node[2] }
			end
		end
	end
	sourcesOf[line] = out
	return out
end
-- Per zone, the profession's sources there and their spawns: { [zone] = { { src, n } } } (the data
-- puts each spawn in its own zone already: one pass, kept for the session).
local function Placed(line)
	if placed[line] then return placed[line] end
	local srcs, out = LineSources(line), {}
	for zone, z in pairs(ns.GatherZones or {}) do
		local rows = line == SKIN and z.mobs or z.nodes
		for entry, e in pairs(rows or {}) do
			local src = srcs[entry]
			if src and (e[1] or 0) > 0 then
				out[zone] = out[zone] or {}
				table.insert(out[zone], { src = src, n = e[1] })
			end
		end
	end
	placed[line] = out
	return out
end

-- True while a zone's low level is at most `margin` (SAFE) over yours; your own zone gets what you
-- survive (G.Workable) and no more.
local function Safe(zone, level, here, margin)
	local lo = Levels(zone)
	if not (level and lo) then return true end
	local most = level + (margin or P.SAFE)
	if zone == here then most = math.max(most, G.Workable(level)) end
	return lo <= most
end

-- The Fishing that is enough in a zone, open water or pool, under every rule found: its fishing level + 95, where no fish
-- gets away (G.CatchRate is 1). What Forever asks of a pool isn't known, and the levels are Classic's. nil: no level in the
-- data. (DDS-01's ruling, CLAUDE_TEAM/ALTS_FIXES_20261226.md; for the alts only.)
local SURE_BITE = 95
local function SureIn(zone)
	local z = ns.GatherZones[zone]
	local base = z and z.fish and tonumber(z.fish[1])
	return base and math.max(1, base + SURE_BITE) or nil
end
-- The lowest of those among the zones that have `item` (nil: none has a level), and whether a pool gives it.
function G.FishSure(item)
	local sure, pool = nil, false
	for _, src in ipairs(G.Sources(item) or {}) do
		if src.line == FISH then
			if src.kind == "node" then pool = true end
			for _, zone in ipairs(src.zone and { src.zone } or (spawnsIn[src.kind] and spawnsIn[src.kind][src.entry]) or {}) do
				local need = SureIn(zone)
				if need and (not sure or need < sure) then sure = need end
			end
		end
	end
	return sure, pool
end

-- The one zone for a character to gather `item` in, by its skill and level (ALTS_DESIGN.md 0b). who = { level (nil:
-- not known), faction, skills = { [line] = rank }, sure (true, for an alt: fish only where its Fishing is enough for
-- sure, SureIn; else a pool asks for Fishing only) }. Gives { zone, lo, hi, level, short, state }, not to be written
-- to, or nil: no zone it can gather it in by skill. Of the zones with the item, less those no guide sends to
-- (instances, capitals, enemy ground, starting isles, the blacklist):
--   "fine"     its level suits the zone and the creature, by the guide's own rule (Safe, P.SAFE): the richest such zone
--   "short"    none does: the one that asks the lowest level, and `short`, how many levels are missing to it
--   "unknown"  the character's level isn't known (the lowest zone), or no zone with the item has a range (lo, hi nil)
-- Equals: the richer one, then the lowest id. An item gathered by skill counts by that alone, not by who drops it.
function G.ZoneFor(item, who)
	if type(item) ~= "number" or type(who) ~= "table" or not MayFarm(item) or not G.Has() then return nil end
	local offZones, offItems = G.Off()
	if offItems and offItems[item] then return nil end
	local have, side = who.skills or {}, Side(who)
	local level = type(who.level) == "number" and who.level >= 1 and who.level or nil
	local key = table.concat({ item, level or "?", side, have[HERB] or "", have[MINE] or "", have[SKIN] or "", have[FISH] or "", who.sure and "sure" or "" }, ":")
	if zoned[key] ~= nil then return zoned[key] or nil end
	local sources = Sources(item) or {}
	local bySkill = false
	for _, src in ipairs(sources) do if G.Need(src) then bySkill = true end end
	-- (Worth's own level rule isn't used, only its amount: 60 while the level isn't known.)
	local worker = { level = level or P.MAX_LEVEL, faction = side, skills = have }
	local at = {}
	for _, src in ipairs(sources) do
		local line, need = G.Need(src)
		local can
		local sure = who.sure and line == FISH      -- (each zone's own, below)
		if sure then
			can = have[line] ~= nil
		elseif line then
			-- (A node with no skill in the data isn't one it is known to gather; a fishing pool asks for Fishing only.)
			need = need or (line == FISH and 1) or nil
			can = have[line] ~= nil and need ~= nil and have[line] >= need
		else
			can = not bySkill and not GATHER[src.line]
		end
		local whose = src.who or (src.kind == "mob" and ns.GatherSides and ns.GatherSides[src.entry]) or nil
		if can and not (whose and whose ~= side) then
			-- (The creature's middle level, as the guide's; cloth's own.)
			local mob = src.kind == "mob" and math.floor(((src.lo or 0) + (src.hi or src.lo or 0)) / 2) or src.kind == "cloth" and src.need or 0
			for _, zone in ipairs(src.zone and { src.zone } or (spawnsIn[src.kind] and spawnsIn[src.kind][src.entry]) or {}) do
				local z = ns.GatherZones[zone]
				if Open(z) and not G.SKIP[zone] and not (offZones and offZones[zone]) and not StartShut(zone) and not G.EnemyGround(zone, side)
					and (not sure or have[line] >= (SureIn(zone) or math.huge)) then
					local amount = Worth(src, z, zone, worker)
					if amount > 0 then
						amount = amount / math.max(1, (z.w or 1000) * (z.h or 1000) / 1e6)
						local lo, hi = Levels(zone)
						local e = at[zone]
						if not e then
							e = { zone = zone, lo = lo, hi = hi, all = 0, fine = 0 }
							at[zone] = e
						end
						e.all = e.all + amount
						e.asks = math.min(e.asks or math.huge, math.max(lo or 0, mob))
						if level and Safe(zone, level) and mob <= level + P.SAFE then e.fine = e.fine + amount end
					end
				end
			end
		end
	end
	-- (A zone with a range before one without; then fine ones, the richest; else the lowest.)
	local function Before(a, b)
		if (a.lo ~= nil) ~= (b.lo ~= nil) then return a.lo ~= nil end
		if (a.fine > 0) ~= (b.fine > 0) then return a.fine > 0 end
		if a.fine ~= b.fine then return a.fine > b.fine end
		if a.fine == 0 and a.asks ~= b.asks then return a.asks < b.asks end
		if a.all ~= b.all then return a.all > b.all end
		return a.zone < b.zone
	end
	local best
	for _, e in pairs(at) do if not best or Before(e, best) then best = e end end
	local out = false
	if best then
		out = { zone = best.zone, lo = best.lo, hi = best.hi, level = level, state = "unknown" }
		if level and best.lo then
			if best.fine > 0 then out.state = "fine" else out.state, out.short = "short", best.asks - level end
		end
	end
	zoned[key] = out
	return out or nil
end

-- Zones for gathering at a skill, best first: { { zone, score, targets = { src... }, best = { src, n },
-- greenOnly, yield, thin, ground, lane, site } }. o: { level, continent, side, fit, left, here, margin }.
function G.GuideZones(line, skill, o)
	local out = {}
	local side, level, margin = o.side, o.level, o.margin
	local offZones, offItems = G.Off()
	for zone, list in pairs(Placed(line)) do
		local z = ns.GatherZones[zone]
		if Open(z) and not G.SKIP[zone] and not (offZones and offZones[zone]) and not StartShut(zone, o.here)
			and not G.EnemyGround(zone, side)
			and Safe(zone, level, o.here, margin) and not (o.continent and z.map ~= o.continent) then
			local score, total, targets, plainHit, ups, all, nodes = 0, 0, {}, false, 0, 0, false
			local best, bestV
			for _, p in ipairs(list) do
				local src = p.src
				-- (A source whose main material is blacklisted gives nothing here.)
				local off = offItems ~= nil and offItems[MainItem(src.loot)] == true
				local chance = off and 0 or Weight(skill, src.req)
				if not off then all = all + p.n end
				nodes = nodes or src.kind == "node"
				if chance > 0 and not (level and src.level and src.level > level + (margin or P.SAFE)) then
					score = score + p.n * chance
					total = total + p.n
					targets[#targets + 1] = src
					plainHit = plainHit or chance > P.GREEN
					ups = ups + p.n * G.Chance(skill, src.req)
					local v = p.n * chance
					if not bestV or v > bestV or (v == bestV and src.req > best.src.req) then best, bestV = p, v end
				end
			end
			if not plainHit then score = score * P.GREEN_ONLY end
			local area = ((z.w or 1000) * (z.h or 1000) / 1e6) ^ P.AREA_EXP
			local ground = G.Territory(zone, side)
			local share = GROUND[ground] or 1
			local lo, hi = Levels(zone)
			if o.fit and P.LEVEL_FIT > 0 and hi then
				local off = (hi - o.fit) / P.LEVEL_FIT
				share = share / (1 + off * off)
			end
			local lane = o.fit and G.LaneZones(o.fit, side)[zone] or nil
			local site = G.BandZones(line, skill, side)[zone] or nil
			if lane then share = share * P.LANE end
			if site then share = share * P.SITE end
			if o.left and o.left[zone] then share = share * P.LEFT end
			if total >= P.MIN_SPAWNS then
				local yield = all > 0 and ups / all or 0
				out[#out + 1] = { zone = zone, score = score / area * share, targets = targets, best = best,
					greenOnly = not plainHit or nil, yield = yield, thin = nodes and yield < P.MIN_YIELD or nil,
					ground = ground, lane = lane, site = site, lo = lo }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.zone < b.zone
	end)
	return out
end

-- Expected finds from `from` to `to` with these targets (the best one at each point), or nil when a
-- point has none.
function G.GathersTo(from, to, targets)
	local total = 0
	for s = from, to - 1 do
		local best = 0
		for _, t in ipairs(targets) do best = math.max(best, G.Chance(s, t.req)) end
		if best == 0 then return nil end
		total = total + 1 / best
	end
	return math.floor(total + 0.5)
end

local function Merge(list, more)
	local seen = {}
	for _, t in ipairs(list) do seen[t.kind .. t.entry] = true end
	for _, t in ipairs(more) do
		if not seen[t.kind .. t.entry] then
			seen[t.kind .. t.entry] = true
			list[#list + 1] = t
		end
	end
end
local function AddAlt(band, alt)
	if not alt or alt.zone == band.zone then return end
	band.alt = band.alt or { zone = alt.zone, targets = {} }
	if band.alt.zone == alt.zone then Merge(band.alt.targets, alt.targets) end
end
local function ZoneTargets(line, zone, skill, level)
	local out = {}
	local _, offItems = G.Off()
	for _, p in ipairs(Placed(line)[zone] or {}) do
		local src = p.src
		if not (offItems and offItems[MainItem(src.loot)]) and Weight(skill, src.req) > 0 and not (level and src.level and src.level > level + P.SAFE) then out[#out + 1] = src end
	end
	return out
end
local function PlainIn(zones)
	for _, z in ipairs(zones) do
		if not z.greenOnly and not z.thin then return true end
	end
	return false
end

-- The character level a zone asks of `level`: its low creature level less SURVIVE (Skinning: its
-- lowest target's too), always over `level`.
local function LevelNeed(line, level, z)
	local lo = Levels(z.zone)
	local need = (lo or level) - P.SURVIVE
	if line == SKIN then
		local lowest
		for _, t in ipairs(z.targets) do lowest = math.min(lowest or t.level, t.level) end
		if lowest then need = math.max(need, lowest - P.SURVIVE) end
	end
	return math.max(need, level + 1)
end
-- The zone to level for when nothing you can work gives points: of the zones opening within
-- LEVEL_WINDOW levels of the nearest, the best scoring.
local function LevelGate(line, skill, level, o)
	local function Pick(list)
		local nearest
		for _, z in ipairs(list) do
			if not (z.greenOnly or z.thin) then
				z.need = LevelNeed(line, level, z)
				nearest = math.min(nearest or z.need, z.need)
			end
		end
		for _, z in ipairs(list) do
			if z.need and z.need <= nearest + P.LEVEL_WINDOW then return z end
		end
	end
	local wide = { level = level, continent = o.continent, side = o.side, fit = o.fit, left = o.left, here = o.here, margin = P.MAX_MARGIN }
	local z = Pick(G.GuideZones(line, skill, wide))
	if not z and o.continent then
		wide.continent = nil
		z = Pick(G.GuideZones(line, skill, wide))
	end
	if not z then return nil end
	local targets = {}
	for _, t in ipairs(z.targets) do
		if not t.level or t.level <= G.Workable(level) then targets[#targets + 1] = t end
	end
	z.level, z.targets, z.where = z.need, targets, z.targets
	return z
end

-- The stretches from `skill` to 300: { { from, to, zone, zones (top 3), targets, level (the
-- character level the stretch asks first, or nil), early, alt = { zone, targets } } }.
local function Bands(line, skill, level, here, side)
	local out = {}
	here = G.START_ONLY[here] or here
	local s = skill
	while s < MAX_SKILL do
		local nextS = (math.floor(s / P.STEP) + 1) * P.STEP
		local early = s < skill + P.LEVEL_STRETCH
		local near = early or (s < P.HOME_SKILL and (level or 1) < P.HOME_LEVEL)
		local fit = math.max(level or 1, G.LevelFor(s))
		local left = {}
		for i = 1, #out - 1 do left[out[i].zone] = true end
		if out[#out] then left[out[#out].zone] = nil end
		local hz = here and ns.GatherZones[here]
		-- (Every stretch on your continent first; another continent's zones only when yours has none:
		-- owner report, 2026-12-10. The early stretches step up the level margin there first, below.)
		local continent = hz and hz.map or nil
		local cap = early and level or near and fit or nil
		local o = { level = cap, continent = continent, side = side, fit = fit, left = left, here = here }
		local zones = G.GuideZones(line, s, o)
		if not near and #zones == 0 and continent ~= nil then
			o.continent = nil
			zones = G.GuideZones(line, s, o)
			o.continent = continent
		end
		local function Usable(list)
			if early then return PlainIn(list) end
			return #list > 0
		end
		if cap and not Usable(zones) then
			local fallback = #zones > 0 and zones or nil
			local most = early and G.Workable(cap) - cap or P.MAX_MARGIN
			for margin = P.SAFE + P.MARGIN_STEP, most + P.MARGIN_STEP - 1, P.MARGIN_STEP do
				margin = math.min(margin, most)
				o.margin = margin
				local list = G.GuideZones(line, s, o)
				if #list > 0 then
					local slack = margin + P.GROUND_SLACK
					o.margin = early and math.min(slack, most) or slack
					list = G.GuideZones(line, s, o)
					fallback = fallback or list
					if Usable(list) then
						zones = list
						break
					end
				end
			end
			if not Usable(zones) and near then
				o.continent, o.margin = nil, most
				local list = G.GuideZones(line, s, o)
				if #list > 0 then fallback = fallback or list end
				if Usable(list) then zones = list end
				o.continent = continent
			end
			if not Usable(zones) and early and cap < P.MAX_LEVEL then
				o.margin = nil
				local gate = LevelGate(line, s, cap, o)
				if gate then zones = { gate } end
			end
			if not Usable(zones) then zones = fallback or {} end
		end
		if early and PlainIn(zones) then
			local kept = {}
			for _, z in ipairs(zones) do
				if not z.thin then kept[#kept + 1] = z end
			end
			zones = kept
		end
		local best = zones[1]
		local alt
		for _, z in ipairs(zones) do
			if G.ALT_ZONES[z.zone] then
				alt = z
				break
			end
		end
		if best then
			local last = out[#out]
			local fresh = last and (last.to - last.from >= P.MAX_BAND or last.early ~= early or last.level ~= best.level)
			local stay = not fresh and last and zones[1].zone == last.zone and zones[1]
			local prefer = not last and here
			local homeShare = level and level > G.LevelFor(s) and P.HOME_BEHIND or P.HOME
			for _, z in ipairs(zones) do
				local keep = (early and z.zone == here) and homeShare or P.STICKY
				if last and not fresh and z.zone == last.zone and z.score >= best.score * keep then stay = z end
				if prefer and z.zone == prefer and z.score >= best.score * homeShare then best = z end
			end
			if stay then
				last.to = math.min(nextS, MAX_SKILL)
				Merge(last.targets, stay.targets)
			else
				local targets = {}
				Merge(targets, best.targets)
				local top = {}
				for i = 1, math.min(P.TOP, #zones) do top[i] = zones[i] end
				out[#out + 1] = { from = s, to = math.min(nextS, MAX_SKILL), zone = best.zone, early = early,
					level = best.level, zones = top, targets = targets, where = best.where }
			end
			AddAlt(stay and last or out[#out], alt)
		end
		s = nextS
	end
	for i = #out, 2, -1 do
		if out[i].zone == out[i - 1].zone and out[i].early == out[i - 1].early and out[i].level == out[i - 1].level then
			out[i - 1].to = out[i].to
			Merge(out[i - 1].targets, out[i].targets)
			AddAlt(out[i - 1], out[i].alt)
			table.remove(out, i)
		end
	end
	for i = #out, 2, -1 do
		local b = out[i]
		if b.to - b.from < P.MIN_BAND and b.early == out[i - 1].early and b.level == out[i - 1].level then
			local prev = out[i - 1]
			prev.to = b.to
			if prev.zone == b.zone then
				Merge(prev.targets, b.targets)
			else
				for t = b.from, b.to - 1, P.STEP do
					Merge(prev.targets, ZoneTargets(line, prev.zone, t, prev.early and level or nil))
				end
			end
			AddAlt(prev, b.alt)
			table.remove(out, i)
		end
	end
	if out[1] then out[1].from = skill end
	for _, b in ipairs(out) do b.gathers = G.GathersTo(b.from, b.to, b.targets) end
	return out
end

-- ---- Fishing (no nodes to count: any water where every bite lands will do) ---------------------

-- How sure a cast is to land a bite in water of a fishing level at a skill (0-1): from the water's
-- level - 5 (the game's catch rule; a lure or pole adds to the skill).
function G.CatchRate(rank, base)
	return math.max(0, math.min(1, ((rank or 0) - (base or 0) + 5) / 100))
end
-- A point's chance from a catch at a fishing skill: every catch below 75, then 25 / (skill - 50).
function G.FishChance(skill)
	if skill < 75 then return 1 end
	return Boost(math.min(1, 25 / (skill - 50)))
end
function G.CatchesTo(from, to)
	local total = 0
	for s = from, to - 1 do total = total + 1 / G.FishChance(s) end
	return math.floor(total + 0.5)
end
-- Waters within your reach that land the most bites at a skill, highest fishing level first: { {
-- zone, base, rate, ground } }. The other side's territory never; contested ground it levels on
-- only while no other water lands as well.
local function Waters(skill, level, side, here, continent, margin)
	local out, best, bestOk = {}, 0, 0
	local offZones, offItems = G.Off()
	for zone, z in pairs(ns.GatherZones or {}) do
		-- (A water whose main fish is blacklisted isn't named, as a herb's or an ore's zone isn't.)
		if z.fish and not (offItems and offItems[MainItem(z.fish[2])]) and Open(z) and not G.SKIP[zone] and not (offZones and offZones[zone]) and not StartShut(zone, here) and Safe(zone, level, here, margin)
			and (not continent or z.map == continent) and not G.EnemyGround(zone, side) then
			local rate = G.CatchRate(skill, z.fish[1])
			if rate > 0 then
				local ground = G.Territory(zone, side)
				out[#out + 1] = { zone = zone, base = z.fish[1], rate = rate, ground = ground }
				best = math.max(best, rate)
				if ground ~= "theirs" then bestOk = math.max(bestOk, rate) end
			end
		end
	end
	for i = #out, 1, -1 do
		if out[i].rate < best or (out[i].ground == "theirs" and bestOk >= best) then table.remove(out, i) end
	end
	table.sort(out, function(a, b)
		if a.base ~= b.base then return a.base > b.base end
		return a.zone < b.zone
	end)
	return out
end
function G.Waters(skill, level, side, here)
	local home = here and ns.GatherZones[here]
	-- (Your continent's waters first; another continent's only when yours has none: owner report,
	-- 2026-12-10.)
	if home and home.map ~= nil and not (level < P.HOME_LEVEL and skill < P.HOME_SKILL) then
		local own = Waters(skill, level, side, here, home.map, P.SAFE)
		if #own > 0 then return own end
	end
	local out = Waters(skill, level, side, here, nil, P.SAFE)
	if not (home and level < P.HOME_LEVEL and skill < P.HOME_SKILL) then return out end
	out = Waters(skill, level, side, here, home.map, P.SAFE)
	for margin = P.SAFE + P.MARGIN_STEP, P.MAX_MARGIN, P.MARGIN_STEP do
		if #out > 0 then return out end
		out = Waters(skill, level, side, here, home.map, margin)
	end
	if #out == 0 then out = Waters(skill, level, side, here, nil, P.MAX_MARGIN) end
	return out
end

-- ---- What the pages read ---------------------------------------------------------------------

local function Who(who)
	local mine = who == nil
	who = who or You()
	local here = who.here
	if here == nil and mine then here = G.Here() end
	return who, Side(who), here
end

-- A zone of a stretch as a page row: { zone, score, site (a guide's pick), lane (your leveling
-- path), foe (contested ground the other side levels on), ground, thin, best = { item, need,
-- difficulty, spawns }, rate (Fishing) }.
local function ZoneRow(z, rank)
	local best = z.best and z.best.src
	return { zone = z.zone, score = z.score, band = z.site, lane = z.lane, ground = z.ground,
		foe = z.ground == "theirs" or nil, thin = z.thin, level = z.level,
		best = best and { item = MainItem(best.loot), need = best.req, difficulty = G.Difficulty(rank, best.req),
			spawns = z.best.n } or nil }
end
local function FishRow(w)
	local z = ns.GatherZones[w.zone]
	return { zone = w.zone, score = w.rate, rate = w.rate, ground = w.ground, foe = w.ground == "theirs" or nil,
		best = { item = MainItem(z.fish[2]), need = math.max(1, w.base + 95) } }
end

-- The stretches of a gathering profession from a skill to 300: { { from, to, zones = { Row... },
-- gathers (finds, or Fishing's catches, it takes: a count, never effort), level (the character
-- level it asks first), alt = Row } }, kept until your skills, level or zone change. Fishing's
-- stretches run between its ranks (75, 150, 225, 300).
function G.Stretches(line, skill, who)
	if not (G.Has() and GATHER[line]) then return {} end
	local side, here
	who, side, here = Who(who)
	skill = math.max(1, math.floor(tonumber(skill) or 1))
	local key = table.concat({ "s", line, skill, who.level, side, here or 0 }, ":")
	if leveled[key] then return leveled[key] end
	local out = {}
	if line == FISH then
		local from = skill
		for _, cap in ipairs({ 75, 150, 225, MAX_SKILL }) do
			if cap > from then
				local list = G.Waters(from, from == skill and who.level or G.LevelFor(from), side, here)
				local zones = {}
				for i = 1, math.min(P.TOP, #list) do zones[i] = FishRow(list[i]) end
				out[#out + 1] = { from = from, to = cap, zones = zones, gathers = G.CatchesTo(from, cap) }
				from = cap
			end
		end
	else
		for _, b in ipairs(Bands(line, skill, who.level, here, side)) do
			local zones = {}
			for i, z in ipairs(b.zones) do zones[i] = ZoneRow(z, b.from) end
			-- (The stretch's own zone first.)
			for i, z in ipairs(zones) do
				if z.zone == b.zone and i > 1 then
					table.remove(zones, i)
					table.insert(zones, 1, z)
					break
				end
			end
			local alt = b.alt and ZoneRow({ zone = b.alt.zone, ground = G.Territory(b.alt.zone, side) }, b.from) or nil
			out[#out + 1] = { from = b.from, to = b.to, zones = zones, gathers = b.gathers, level = b.level, alt = alt }
		end
	end
	leveled[key] = out
	return out
end

-- Where to gather at a skill to raise it now, best first (at most `top`, 3 when left out): the
-- first stretch's zones (G.Stretches).
function G.LevelZones(line, rank, who, top)
	local first = G.Stretches(line, rank, who)[1]
	local out = {}
	for i, z in ipairs(first and first.zones or {}) do
		if i > (top or P.TOP) then break end
		out[i] = z
	end
	return out
end

-- The stretches of a gathering profession from your skill (who.skill when given) to 300.
function G.Ladder(line, who)
	local skill = who and who.skill or G.Skills()[line] or 1
	return G.Stretches(line, skill, who)
end

-- What your gathering professions can take in a zone, a row a material: { { line, item, kind ("node",
-- "mob", "water"), need (the least skill it asks; nil for a fishing pool or open water), needHi (the
-- most, for creatures), difficulty (at your skill), spawns, base (open water's fishing level), keys
-- (a node's, creature's or open water's loot keys: { [key] = true }, for G.Drops) }, ... },
-- by profession, then skill. have: { [line] = rank } (yours when left out; kept until they change).
local LINE_ORDER = { [HERB] = 1, [MINE] = 2, [SKIN] = 3, [FISH] = 4 }
function G.ZoneList(zone, have)
	local z = G.Has() and ns.GatherZones[zone]
	if not z then return {} end
	local mine = have == nil
	have = have or G.Skills()
	if mine and listed[zone] then return listed[zone] end
	local byKey, out = {}, {}
	local _, offItems = G.Off()
	local function Row(line, item, kind, need, spawns, lootKey)
		if not item or (offItems and offItems[item]) then return nil end
		local key = line .. ":" .. item .. ":" .. kind
		local r = byKey[key]
		if not r then
			r = { line = line, item = item, kind = kind, spawns = 0, keys = {} }
			byKey[key] = r
			out[#out + 1] = r
		end
		if lootKey then r.keys[lootKey] = true end
		r.spawns = r.spawns + (spawns or 0)
		if need then
			if not r.need or need < r.need then r.need = need end
			if not r.needHi or need > r.needHi then r.needHi = need end
		end
		return r
	end
	for entry, e in pairs(z.nodes or {}) do
		local node = ns.GatherNodes and ns.GatherNodes[entry]
		if node and have[node[3]] then Row(node[3], MainItem(node[2]), "node", node[1] or nil, e[1], node[2]) end
	end
	for entry, e in pairs(z.mobs or {}) do
		local mob = ns.GatherMobs and ns.GatherMobs[entry]
		for j = 3, #(mob or {}), 2 do
			local line = mob[j]
			if GATHER[line] and have[line] then Row(line, MainItem(mob[j + 1]), "mob", G.SkinNeed(mob[2]), e[1], mob[j + 1]) end
		end
	end
	if z.fish and have[FISH] then
		local r = Row(FISH, MainItem(z.fish[2]), "water", nil, 0, z.fish[2])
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

-- Every zone a visit gathers in, for a zone picker: { uiMapID, ... }, by its levels, then its id
-- (the player's blacklist left out).
function G.Zones()
	local out = {}
	if not G.Has() then return out end
	local offZones = G.Off()
	for zone, z in pairs(ns.GatherZones) do
		if Open(z) and not (offZones and offZones[zone]) then out[#out + 1] = zone end
	end
	table.sort(out, function(a, b)
		local za, zb = ns.GatherZones[a], ns.GatherZones[b]
		if (za.lo or 0) ~= (zb.lo or 0) then return (za.lo or 0) < (zb.lo or 0) end
		return a < b
	end)
	return out
end

-- Your gathering skills in a few characters ("182=120,186=75"): the kept answers are made again
-- when they change.
function G.SkillKey()
	local parts = {}
	local have = G.Skills()
	for _, line in ipairs(G.LINES) do
		if have[line] then parts[#parts + 1] = line .. "=" .. have[line] end
	end
	return table.concat(parts, ",")
end

-- ---------------------------------------------------------------------------------------------
-- What else a node or open water gives, and a material's category
-- ---------------------------------------------------------------------------------------------

-- Where a loot key's chances come from (Gather.lua's header; DaylightRecipes_Data/README.md,
-- "Gathering data"): "c", "f", "g" and "s" keys are CMaNGOS classic-db's creature, fishing, game
-- object and skinning loot (GPL-3.0, through Professionally Lost); "t<zone>" (a zone's open-water
-- catch) and "i<entry>" (a creature's skins) are what ItemTree's players recorded in Forever.
-- Every one is shown (owner decision 2026-12-10: ItemTree's numbers are used until proven false);
-- an ItemTree one carries a short note (GP.ChanceLines). Gather.lua ships them since 19a6efe:
-- open water in 21 zones (t<zone>) and skinning for 34 creatures (i<entry>).
function G.LootSource(key)
	if type(key) ~= "string" then return nil end
	if key:match("^[it]%d+$") then return "players" end
	if key:match("^[cfgs]%d+$") then return "db" end
	return nil
end

-- Whether an item's chance at a loot key is a count from players' loot windows on Forever (EG Link,
-- Tools/eggather.py: Gather.lua's GatherEstimate, { [key] = { [item] = true } }): Forever's new creatures
-- and nodes ("e<npc>", "o<object>" keys, every item) and the bonus materials added to a classic row.
-- Shown with the same note as ItemTree's records (GP.ChanceLines, GP.FromLines).
function G.Estimate(key, item)
	local est = ns.GatherEstimate
	local row = type(est) == "table" and est[key]
	return type(row) == "table" and row[item] == true
end

-- What the loot keys give besides `item`: { { item, lo, hi }, ... } (its chance % at the key that
-- gives least and most of it), most likely first; and `item`'s own { lo, hi }; and whether any of
-- the keys is players' records (G.LootSource). keys: { [key] = true } (a G.ZoneList row's).
function G.Drops(item, keys)
	local loot = G.Has() and ns.GatherLoot
	local by, own, list, players = {}, nil, {}, false
	if not loot then return list, own, players end
	for key in pairs(keys or {}) do
		local rows = loot[key]
		if rows and G.LootSource(key) == "players" then players = true end
		for i = 1, #(rows or {}), 3 do
			local id, pct = rows[i], rows[i + 1]
			if type(pct) == "number" then
				if G.Estimate(key, id) then players = true end
				local e
				if id == item then
					own = own or { item = id }
					e = own
				else
					e = by[id]
					if not e then
						e = { item = id }
						by[id] = e
						list[#list + 1] = e
					end
				end
				e.lo = math.min(e.lo or pct, pct)
				e.hi = math.max(e.hi or pct, pct)
			end
		end
	end
	table.sort(list, function(a, b)
		if a.hi ~= b.hi then return a.hi > b.hi end
		return a.item < b.item
	end)
	return list, own, players
end

-- The other nodes and pools that give `item` (not those of keys): { { key, main (the item that node
-- gives most of: its name), line, chance, players }, ... }, one a loot key, most likely first. players:
-- the chance is a count from players' loot windows (G.Estimate: a Forever node's, or a bonus material
-- EG Link added to a classic node's row), shown with a note.
function G.AlsoFrom(item, keys)
	local out, seen = {}, {}
	if not G.Has() then return out end
	for _, src in ipairs(Sources(item) or {}) do
		local node = src.kind == "node" and ns.GatherNodes[src.entry]
		local key = node and node[2]
		if key and not seen[key] and not (keys and keys[key]) and type(src.chance) == "number" then
			seen[key] = true
			out[#out + 1] = { key = key, main = MainItem(key), line = node[3], chance = src.chance,
				players = G.LootSource(key) == "players" or G.Estimate(key, item) }
		end
	end
	table.sort(out, function(a, b)
		if a.chance ~= b.chance then return a.chance > b.chance end
		return a.key < b.key
	end)
	return out
end

-- A material's category, from facts only (never its name):
--   1. its own item class (C_Item.GetItemInfoInstant, the client's Item table: ClassID 7 Trade Goods,
--      SubclassID 9 Herb, 7 Metal & Stone, 6 Leather, 5 Cloth): herb, ore, leather, cloth;
--   2. else what gives it in the gathering data: fishing (a pool or open water) fish, a mining node
--      ore, an herb node herb, Skinning leather, a zone's cloth droppers cloth (never for junk,
--      class 15 subclass 0: a fished-up trunk stays Other);
--   3. else Trade Goods: Cooking (meat a kill drops) cook; else other.
-- (GetItemInfoInstant reads the client's own tables: ItemDocumentation.lua; Blizzard's Forever
-- HostileTargetingActionBar.lua:109 reads classID and subclassID from it the same way.)
G.CATEGORIES = { "herb", "ore", "leather", "fish", "cloth", "cook", "other" }
G.CATEGORY_LINE = { herb = HERB, ore = MINE, leather = SKIN, fish = FISH }
local CLASS = { [5] = "cloth", [6] = "leather", [7] = "ore", [9] = "herb" }
local BY_LINE = { [FISH] = "fish", [MINE] = "ore", [HERB] = "herb", [SKIN] = "leather" }
local SOURCE_ORDER = { fish = 1, ore = 2, herb = 3, leather = 4, cloth = 5 }
local category = {}
local function ItemClass(item)
	local C = rawget(_G, "C_Item")
	if type(C) ~= "table" or type(C.GetItemInfoInstant) ~= "function" then return nil end
	local ok, _, _, _, _, _, class, sub = pcall(C.GetItemInfoInstant, item)
	if not ok then return nil end
	return plain(class), plain(sub)
end
function G.Category(item)
	if category[item] then return category[item] end
	local class, sub = ItemClass(item)
	local c = class == 7 and CLASS[sub] or nil
	if not c and not (class == 15 and sub == 0) then
		for _, src in ipairs(G.Has() and Sources(item) or {}) do
			local by = src.kind == "fish" and "fish" or src.kind == "cloth" and "cloth"
				or (src.kind == "node" or src.kind == "mob") and BY_LINE[src.line] or nil
			if by and (not c or SOURCE_ORDER[by] < SOURCE_ORDER[c]) then c = by end
		end
	end
	if not c then c = class == 7 and sub == 8 and "cook" or "other" end
	-- (Kept only once the game named its class: an item's class never changes.)
	if class then category[item] = c end
	return c
end
