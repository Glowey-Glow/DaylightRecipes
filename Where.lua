-- Missing recipes: the open profession's recipes this character doesn't know, from the data,
-- and for each one where it comes from (trainers, vendors, drops, quests) with the place on the
-- map. Only your faction's people and places are listed; a recipe only the other faction can get
-- is left out.
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local Where = {}
ns.Where = Where

local known       -- recipe -> true, this character's, for the open profession (read once per list)
local knownCount = 0
local stale = false       -- a recipe may have been learned: read the known ones again before use
local baseKey, base       -- the open profession's missing recipes (skill-independent), and their key
local sources = {}        -- recipe -> its source groups (static data: made once per window opening)
local itemSourcesWipe     -- (Where.ItemSources' cache, wiped with them)

-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return known, knownCount, stale, baseKey, base end,
		function(a, b, c, d, e) known, knownCount, stale, baseKey, base = a, b, c, d, e end,
		function() return nil, 0, false end)
end
local function MyLevel()
	local level = UnitLevel("player") or 0
	return ns.Sim and ns.Sim.In() and ns.Sim.Level(level) or level
end

-- A new profession opened (or settings changed): everything is read again.
function Where.ForgetKnown()
	known, knownCount, stale = nil, 0, false
	baseKey, base = nil, nil
	wipe(sources)
end

-- A recipe's trainer rows: the data's, with what TrainerFacts.lua learned at the trainers laid
-- over them (a learned value for an NPC wins over the data's), or nil. Every reader of a trainer's
-- skill or fee for a recipe reads them here.
function Where.TrainerRows(spell)
	local TF = ns.TrainerFacts
	if TF then return TF.Rows(spell) end
	return ns.Trainers and ns.Trainers[spell]
end

-- What a trainer asks was learned anew (TrainerFacts.lua): the learn skills and sources made from
-- the rows are made again.
local required
function Where.ForgetTrainers()
	wipe(required)
	wipe(sources)
end

-- A standing moved (Calc.RepMoved): the sources' fees and prices are worked out again.
function Where.ForgetPrices()
	wipe(sources)
	if itemSourcesWipe then itemSourcesWipe() end
end

-- A recipe may have been learned (the game says so, or the skill line changed). Only then are the
-- known recipes read again: the game's list also updates on every bag change and craft, which
-- never changes what you know.
function Where.MarkStale()
	stale = true
end

local function SpellKnown(id)
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local ok, yes = pcall(C_SpellBook.IsSpellKnown, id)
		if ok then return yes end
	end
	return IsSpellKnown and IsSpellKnown(id) or false
end

local function ReadKnown()
	local set, count = {}, 0
	local ids = ns.Ask("GetAllRecipeIDs")
	for _, id in ipairs(type(ids) == "table" and ids or {}) do
		local info = ns.Ask("GetRecipeInfo", id)
		if type(info) == "table" and info.learned then
			set[id] = true
			count = count + 1
		end
	end
	-- Your own recipes (not a linked list), kept for the route, tooltips and your alts.
	local S = ns.state
	if count > 0 and S.line and not S.linked and ns.Store then ns.Store.SaveKnown(S.line, set) end
	return set, count
end

-- The known recipes now (read if they haven't been since the window opened).
function Where.KnownSet()
	if stale and known then Where.Refresh() end
	if not known then
		known, knownCount = ReadKnown()
		stale = false
	end
	return known
end

-- Reads the known recipes again if the game's list may have changed. True when they did (a recipe
-- learned or unlearned): then the missing list is made again.
function Where.Refresh()
	if not stale then return false end
	stale = false
	if not known then return false end
	local set, count = ReadKnown()
	local changed = count ~= knownCount
	if not changed then
		for id in pairs(set) do
			if not known[id] then changed = true break end
		end
	end
	known, knownCount = set, count
	if changed then baseKey, base = nil, nil end
	return changed
end

local function Known()
	if stale and known then Where.Refresh() end
	if known then return known end
	known, knownCount = ReadKnown()
	stale = false
	return known
end

-- Whether you know a spell (a recipe away from its profession window: a camping item's).
function Where.SpellKnown(spell)
	if IsPlayerSpell then
		local ok, yes = pcall(IsPlayerSpell, spell)
		if ok and yes then return true end
	end
	return SpellKnown(spell) == true
end

function Where.Knows(spell)
	return Known()[spell] or SpellKnown(spell)
end

-- The skill a recipe can be learned at, or nil when the data doesn't say. A trainer's own
-- requirement wins (the lowest any trainer asks): it differs from the orange threshold for a few
-- hundred recipes. Otherwise the orange threshold, unless the data marks it unknown (or 0).
required = {}            -- spell -> its learn skill (false: none known); made again when a trainer is read
local Required
function Where.Required(spell)
	local v = required[spell]
	if v == nil then
		v = Required(spell) or false
		required[spell] = v
	end
	return v or nil
end

function Required(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	if not data then return nil end
	local trainers = Where.TrainerRows(spell)
	local best
	if type(trainers) == "table" then
		for _, rec in ipairs(trainers) do
			local req = type(rec) == "table" and rec[3]
			-- (Only trainers you can use: the other faction's may teach it earlier.)
			if type(req) == "number" and (not best or req < best) and Where.Npc(rec[1]) then best = req end
		end
	end
	if best then return best end
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	if meta and (meta.levelRequired or meta.requirementKnown == false) then return nil end
	local t = data[2]
	local orange = type(t) == "table" and t[1] or nil
	if type(orange) == "number" and orange > 0 then return orange end
	return nil
end

-- A character level the recipe asks for, if any.
function Where.Level(spell)
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	return meta and (meta.levelRequired or meta.minCharacterLevel) or nil
end

-- ---------------------------------------------------------------------------------------------
-- Nearest first: 0 = the zone you're in (then by distance on that map), 1 = your continent (then by
-- distance on the continent: C_Map.GetWorldPosFromMapPos, the game's own world position of a map
-- spot), 2 = elsewhere. Read once per list, and on the first NPC asked after you go into another
-- zone (Zone.lua): a page naming one NPC (Where.Nearest, Where.Npc) never reads a position left
-- from another continent or none at all.
-- ---------------------------------------------------------------------------------------------

local continentOf = {}    -- uiMapID -> its continent's uiMapID (false: none), memoized
local function Continent(mapID)
	if not mapID then return nil end
	local c = continentOf[mapID]
	if c ~= nil then return c or nil end
	c = false
	local id, guard = mapID, 0
	while id and guard < 10 and C_Map and C_Map.GetMapInfo do
		local info = C_Map.GetMapInfo(id)
		if not info then break end
		if Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent then c = id break end
		id, guard = info.parentMapID, guard + 1
	end
	continentOf[mapID] = c
	return c or nil
end

-- A spot of a map (x, y from 0 to 1) on its continent, in the game's world yards: wx, wy, or nil
-- (no such API, a map with no world position, a secret answer). Memoized: the data's spots never move.
local worldOf = {}
local secret = rawget(_G, "issecretvalue")
local function World(mapID, x, y)
	if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
	local key = ("%d:%.4f:%.4f"):format(mapID, x, y)
	local v = worldOf[key]
	if v == nil then
		v = false
		local C, make = rawget(_G, "C_Map"), rawget(_G, "CreateVector2D")
		if type(C) == "table" and type(C.GetWorldPosFromMapPos) == "function" and type(make) == "function" then
			local ok, _, pos = pcall(C.GetWorldPosFromMapPos, mapID, make(x, y))
			if ok and type(pos) == "table" and type(pos.GetXY) == "function" then
				local okXY, wx, wy = pcall(pos.GetXY, pos)
				if okXY and type(wx) == "number" and type(wy) == "number" and not (secret and (secret(wx) or secret(wy))) then
					v = { wx, wy }
				end
			end
		end
		worldOf[key] = v
	end
	if v then return v[1], v[2] end
	return nil
end

local here = {}           -- the player's map, continent, position on that map and in the world
local nearRead = false    -- read since the last zone change (Zone.lua)
local function ReadHere()
	wipe(here)
	nearRead = true
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetBestMapForUnit) ~= "function" then return end
	local okMap, map = pcall(C.GetBestMapForUnit, "player")
	if not okMap or type(map) ~= "number" or (secret and secret(map)) then return end
	here.map, here.continent = map, Continent(map)
	local okPos, pos = false, nil
	if type(C.GetPlayerMapPosition) == "function" then okPos, pos = pcall(C.GetPlayerMapPosition, map, "player") end
	if okPos and type(pos) == "table" and type(pos.GetXY) == "function" then
		local okXY, x, y = pcall(pos.GetXY, pos)
		if okXY and type(x) == "number" and type(y) == "number" and not (secret and (secret(x) or secret(y))) then
			here.x, here.y = x, y
			here.wx, here.wy = World(map, x, y)
		end
	end
end
-- (Going into another zone: the next NPC asked reads where you are again.)
if ns.Zone and ns.Zone.On then ns.Zone.On(function() nearRead = false end) end
local function HereFresh()
	if not nearRead then ReadHere() end
end

-- Lower is nearer: rank, then distance (on your map in rank 0, in world yards on your continent in
-- rank 1; a place on your continent with no world position comes after those with one).
local FAR = 1e12
local function Near(place)
	if not place or not place.mapID then return 3, 0 end
	if place.mapID == here.map then
		if here.x and type(place.x) == "number" then
			local dx, dy = place.x / 100 - here.x, place.y / 100 - here.y
			return 0, dx * dx + dy * dy
		end
		return 0, 0
	end
	if here.continent and Continent(place.mapID) == here.continent then
		if here.wx and type(place.x) == "number" and type(place.y) == "number" then
			local wx, wy = World(place.mapID, place.x / 100, place.y / 100)
			if wx then
				local dx, dy = wx - here.wx, wy - here.wy
				return 1, dx * dx + dy * dy
			end
		end
		return 1, FAR
	end
	return 2, 0
end

-- A zone's name in the client's language, from its map (the data's English name when the game has
-- no map by that ID). Memoized: an NPC list asks it for every spawn.
local zoneName = {}       -- uiMapID -> its name (false: the game has none)
local function ZoneName(mapID, english)
	local v = zoneName[mapID]
	if v == nil then
		v = false
		local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
		if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then v = info.name end
		zoneName[mapID] = v
	end
	return v or english
end

-- Of an NPC record's spawns ({ name, faction, { zone, uiMapID, x, y } or { place }, ... }), the
-- nearest one with a spot on the map, else a place without one.
local function NearestPlace(npc)
	local best, bestRank, bestDist, zoneOnly
	for i = 3, #npc do
		local l = npc[i]
		if type(l) == "table" then
			if l[2] then
				local place = { zone = ZoneName(l[2], l[1]), mapID = l[2], x = l[3], y = l[4] }
				local rank, dist = Near(place)
				if not best or rank < bestRank or (rank == bestRank and dist < bestDist) then
					best, bestRank, bestDist = place, rank, dist
				end
			elseif l[1] and l[1] ~= "" then
				zoneOnly = zoneOnly or { zone = l[1] }
			end
		end
	end
	return best, zoneOnly
end

-- name, place ({ zone, mapID, x, y } or { zone }) of one of the data's NPCs, nil when it's the
-- other faction's. Of an NPC's spawns, the nearest one with a spot on the map. ForeverRecipes'
-- NPCs first, Polestar's for the ones it lacks or has no spot for; QuestieDB's corrected record
-- in place of both where Data/Corrections.lua has one. NPC names stay the data's (English): the
-- game only knows an NPC's name once you've seen it. foe: the NPC is fought (a drop's): then it's
-- the other faction's that you can reach, and your own faction's that you can't.
function Where.Npc(id, foe)
	HereFresh()
	local fix = ns.CorrectionNpcs and ns.CorrectionNpcs[id]
	local npc = fix or (ns.Npcs and ns.Npcs[id])
	local other = not fix and ns.PolestarNpcs and ns.PolestarNpcs[id] or nil
	if not npc and not other then return nil end
	local side = (npc or other)[2]
	if side and (side == ns.Faction()) == (foe == true) then return nil end
	local best, zoneOnly
	if npc then best, zoneOnly = NearestPlace(npc) end
	if not best and other then
		local b, z = NearestPlace(other)
		best, zoneOnly = b, zoneOnly or z
	end
	-- (A record with neither a name nor a place, as ForeverRecipes' table has a few: no one to show.)
	local name = (npc and npc[1]) or (other and other[1])
	if not name then return nil end
	return name, best or zoneOnly
end

-- The item that teaches a recipe: ForeverRecipes', else Polestar's.
function Where.Teach(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	return (data and data[5]) or (ns.PolestarTeach and ns.PolestarTeach[spell]) or nil
end

-- ---------------------------------------------------------------------------------------------
-- Reputation
-- ---------------------------------------------------------------------------------------------
-- What a recipe item asks for: Polestar's data, else the item's own tooltip ("Requires Nightclaw
-- Druids - Friendly"), read once per item while the item is in the game's cache.

local function Global(name) return type(_G[name]) == "string" and _G[name] or nil end

-- "Friendly" -> 5, the game's own words for each standing (and their female forms).
local standingOf
local function StandingID(word)
	if not standingOf then
		standingOf = {}
		for i = 1, 8 do
			for _, key in ipairs({ "FACTION_STANDING_LABEL" .. i, "FACTION_STANDING_LABEL" .. i .. "_FEMALE" }) do
				local w = Global(key)
				if w then standingOf[w] = i end
			end
		end
	end
	return standingOf[word]
end

function Where.StandingName(id)
	return Global("FACTION_STANDING_LABEL" .. tostring(id)) or tostring(id)
end

-- "Requires %s - %s" as a pattern.
local REQ_PATTERN
local function ReqPattern()
	if REQ_PATTERN == nil then
		local fmt = Global("ITEM_REQ_REPUTATION") or "Requires %s - %s"
		fmt = fmt:gsub("%%%d%$s", "%%s")      -- (a language that numbers its holes: "%1$s")
		REQ_PATTERN = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
	end
	return REQ_PATTERN
end

local tipRep = {}         -- item -> { name, standing } or false (its tooltip asks for none)
local function TooltipRep(item)
	local v = tipRep[item]
	if v ~= nil then return v end
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
	local ok, data = pcall(C_TooltipInfo.GetItemByID, item)
	local lines = ok and type(data) == "table" and data.lines
	-- (Not in the game's cache yet: asked for, and read again when the page is drawn next.)
	if type(lines) ~= "table" or #lines < 2 then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
		return nil
	end
	v = false
	local pattern = ReqPattern()
	for _, line in ipairs(lines) do
		local text = type(line.leftText) == "string" and line.leftText or nil
		local name, word = nil, nil
		if text then name, word = text:match(pattern) end
		if name and StandingID(word) then
			v = { name = name, standing = StandingID(word) }
			break
		end
	end
	tipRep[item] = v
	return v
end

-- A faction's name in the client's language, and your standing with it (1..8; nil when you haven't
-- met it).
function Where.Faction(factionID)
	local name, reaction
	-- (C_Reputation.GetFactionDataByID, ReputationInfoDocumentation.lua. Classic's GetFactionInfoByID
	-- isn't in this client.)
	if C_Reputation and C_Reputation.GetFactionDataByID then
		local ok, f = pcall(C_Reputation.GetFactionDataByID, factionID)
		if ok and type(f) == "table" then name, reaction = f.name, f.reaction end
	end
	if type(name) ~= "string" or name == "" then
		name = ns.PolestarNames and ns.PolestarNames.faction[factionID] or L["Faction %d"]:format(factionID)
	end
	return name, type(reaction) == "number" and reaction > 0 and reaction or nil
end

-- Your standing with a faction known by its name only (a tooltip's): read from your reputation list.
local function StandingByName(name)
	if not (C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex) then return nil end
	local ok, n = pcall(C_Reputation.GetNumFactions)
	if not ok or type(n) ~= "number" then return nil end
	for i = 1, n do
		local got, f = pcall(C_Reputation.GetFactionDataByIndex, i)
		if got and type(f) == "table" and f.name == name and not f.isHeader then return f.reaction end
	end
	return nil
end

-- What a recipe item asks for: { faction (id, or nil from a tooltip), name, standing, mine (your
-- standing, nil when not met) }, or nil. waiting: true when its tooltip isn't loaded yet.
function Where.Rep(item)
	if not item then return nil end
	local rep = ns.PolestarRep and ns.PolestarRep[item]
	if rep then
		local name, mine = Where.Faction(rep[1])
		return { faction = rep[1], name = name, standing = rep[2], mine = mine }
	end
	local tip = TooltipRep(item)
	if tip == nil then return nil, true end
	if not tip then return nil end
	return { name = tip.name, standing = tip.standing, mine = StandingByName(tip.name) }
end

-- Whether ForeverRecipes' tables have a source for a recipe item (else Polestar's are read).
local function ItemSource(teach)
	for _, t in ipairs({ ns.Sellers or {}, ns.Drops or {}, ns.OtherDrops or {}, ns.QuestRewards or {} }) do
		local list = t[teach]
		if list and #list > 0 then return true end
	end
	return false
end

-- Whether the data has any source at all for a recipe (any faction's).
local function AnySource(spell, teach)
	if ns.Trainers and ns.Trainers[spell] and #ns.Trainers[spell] > 0 then return true end
	if ns.AutomaticRecipes and ns.AutomaticRecipes[spell] then return true end
	if ns.AutomaticQuests and ns.AutomaticQuests[spell] then return true end
	if teach then
		if ItemSource(teach) then return true end
	end
	return false
end

-- QuestieDB's corrections to a recipe item's sources (Data/Corrections.lua), or nil.
local function Fix(item)
	return item and ns.CorrectionSources and ns.CorrectionSources[item] or nil
end

-- One kind of ForeverRecipes' sources ("v" vendors, "d" drops, "q" quests: ids, or records whose
-- first field is one) with an item's corrections applied: the wrong ones taken away, then the
-- missing ones added.
local function Fixed(list, kind, item)
	local fix = Fix(item)
	if not fix then return list end
	local gone, out = fix.remove and fix.remove[kind], {}
	for _, rec in ipairs(list or {}) do
		local id = type(rec) == "table" and rec[1] or rec
		if not (gone and gone[id]) then out[#out + 1] = rec end
	end
	-- (Not one the list has already: the tables may have caught up with the correction.)
	local have = {}
	for _, rec in ipairs(out) do have[type(rec) == "table" and rec[1] or rec] = true end
	for _, s in ipairs(fix.add or {}) do
		if s[1] == kind and not have[s[2]] then out[#out + 1] = kind == "q" and s[2] or { s[2], s[3], s[4] } end
	end
	return out
end

-- Polestar's sources for an item ({ kind, id, ... } records) with its corrections applied.
local function Merged(item, list)
	local fix = Fix(item)
	if not fix then return list end
	local out = {}
	for _, s in ipairs(list or {}) do
		local gone = fix.remove and fix.remove[s[1]]
		if not (gone and gone[s[2]]) then out[#out + 1] = s end
	end
	local have = {}
	for _, s in ipairs(out) do have[s[1] .. ":" .. tostring(s[2])] = true end
	for _, s in ipairs(fix.add or {}) do
		if not have[s[1] .. ":" .. tostring(s[2])] then out[#out + 1] = s end
	end
	return out
end

-- A quest's title in the client's language once the game has it cached; until then the data's
-- English one, with the quest asked for so the next list made (the window opened again) has it.
local function QuestName(id)
	if C_QuestLog and C_QuestLog.GetTitleForQuestID then
		local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
		if ok and type(title) == "string" and title ~= "" then return title end
		if C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, id) end
	end
	local q = ns.Quests and ns.Quests[id]
	local meta = ns.QuestMeta and ns.QuestMeta[id]
	local other = (ns.PolestarNames and ns.PolestarNames.quest[id]) or (ns.CorrectionNames and ns.CorrectionNames.quest[id])
	return (q and q[1]) or (meta and meta.name) or other or L["Quest %d"]:format(id)
end
Where.QuestName = QuestName

-- The quests a recipe comes from, as one group's lines: those your side can take, with the place of
-- the NPC that gives each; of the quests with one name (each starting zone has its own), the nearest.
local function QuestGroup(groups, quests)
	local lines, at = {}, {}
	for _, id in ipairs(quests or {}) do
		local side, giver = ns.QuestSides and ns.QuestSides[id], ns.QuestGivers and ns.QuestGivers[id]
		local who, place
		if giver then who, place = Where.Npc(giver) end
		if (not side or side == ns.Faction()) and (who or not giver) then
			local rank, dist = Near(place)
			local line = { name = QuestName(id), quest = id, place = place, rank = rank, dist = dist }
			local i = at[line.name]
			if not i then
				lines[#lines + 1] = line
				at[line.name] = #lines
			elseif rank < lines[i].rank or (rank == lines[i].rank and dist < lines[i].dist) then
				lines[i] = line
			end
		end
	end
	if #lines > 0 then groups[#groups + 1] = { kind = "quest", title = L["Quest Reward"], lines = lines, more = 0 } end
end

-- The places a recipe comes from, in groups:
-- { { kind, title, lines = { { name, place, note, chance } }, more = n }, ... }
local MAX_LINES = 6

-- Nearest first (your zone, then your continent), then by zone and name: the lines past the cut
-- are the far ones.
local function NearestFirst(a, b)
	if a.rank ~= b.rank then return a.rank < b.rank end
	if a.dist ~= b.dist then return a.dist < b.dist end
	local az, bz = a.place and a.place.zone or "", b.place and b.place.zone or ""
	if az ~= bz then return az < bz end
	return a.name < b.name
end

-- A group adder for `groups`: group(kind, title, list, note, sort) lists the NPCs of `list` (ids,
-- or records whose first field is one) that your faction can reach (a drop's: can fight), nearest
-- first, the far ones cut. note(rec, id) gives a line's right-hand text.
local function Grouper(groups)
	return function(kind, title, list, note, sort)
		local lines, ids = {}, {}
		for _, rec in ipairs(list or {}) do
			local id = type(rec) == "table" and rec[1] or rec
			local name, place = Where.Npc(id, kind == "drop")
			if name then
				ids[#ids + 1] = id
				local rank, dist = Near(place)
				lines[#lines + 1] = { name = name, place = place, note = note and note(rec, id), rank = rank, dist = dist,
					chance = type(rec) == "table" and kind == "drop" and rec[2] or nil }
			end
		end
		if #lines == 0 then return end
		table.sort(lines, sort or NearestFirst)
		local more = 0
		if #lines > MAX_LINES then
			more = #lines - MAX_LINES
			for i = #lines, MAX_LINES + 1, -1 do lines[i] = nil end
		end
		-- (ids: every NPC of the group your faction reaches, the far ones past the cut too: Sold in
		-- This Zone reads them.)
		groups[#groups + 1] = { kind = kind, title = title, lines = lines, more = more, ids = ids }
	end
end

local function ByChance(a, b)
	local ac, bc = a.chance or -1, b.chance or -1
	if ac ~= bc then return ac > bc end
	return a.name < b.name
end

local function ChanceText(chance)
	return type(chance) == "number" and chance > 0 and L["%s%%"]:format(chance) or nil
end

-- An instance's or object's English name from Polestar's data, else QuestieDB's (the game has no
-- lookup for them).
local function PolestarName(kind, id)
	local names = ns.PolestarNames and ns.PolestarNames[kind]
	local other = ns.CorrectionNames and ns.CorrectionNames[kind]
	return (names and names[id]) or (other and other[id]) or nil
end

-- A "Found in" line: an object ({ "o", object, chance }) or a container ({ "n", item, chance }).
local function FoundLine(s)
	if s[1] == "o" then return { name = PolestarName("object", s[2]) or L["Somewhere"], note = ChanceText(s[3]) } end
	return { name = ns.ItemNameOf(s[2]) or PolestarName("item", s[2]) or L["Item %d"]:format(s[2]), note = ChanceText(s[3]), item = s[2] }
end

-- Where Polestar says a recipe item comes from (only asked for the items ForeverRecipes has no
-- source for), with QuestieDB's corrections, and the reputation it asks for, added to `groups`.
local function AddPolestar(item, groups)
	local group = Grouper(groups)
	local rep = ns.PolestarRep and ns.PolestarRep[item]
	local list = Merged(item, ns.PolestarSources and ns.PolestarSources[item])
	local vendors, drops, found, quests, given, world, repNpc = {}, {}, {}, {}, {}, nil, nil
	for _, s in ipairs(list or {}) do
		local k = s[1]
		if k == "v" then vendors[#vendors + 1] = { s[2], s[3] }
		elseif k == "d" then drops[#drops + 1] = { s[2], s[3], s[4] }
		elseif k == "o" or k == "n" then found[#found + 1] = FoundLine(s)
		elseif k == "q" then quests[#quests + 1] = s[2]
		elseif k == "g" then given[#given + 1] = s[2]
		elseif k == "w" then world = s
		elseif k == "r" then
			rep = rep or { s[2], s[3] }
			if s[4] and s[4] > 0 then repNpc = s[4] end
		end
	end
	-- (A reputation's vendor: the one the data names, else the faction's own vendors.)
	if rep and #vendors == 0 then
		local who = repNpc and { repNpc } or (ns.FactionVendors and ns.FactionVendors[rep[1]])
		if who then
			local word = Where.StandingName(rep[2])
			group("vendor", L["Reputation Vendor"], who, function() return word end)
		end
	end
	-- (A price the data keeps as text for the vendor first: a Merchant's Favor one. Else Polestar's
	-- copper, less this character's discount there.)
	local costs = ns.RecipeVendorCosts and ns.RecipeVendorCosts[item]
	group("vendor", L["Sold By"], vendors, function(rec)
		local text = costs and costs[rec[1]]
		if text then return ns.Calc.CostText(text, rec[1]) end
		return type(rec[2]) == "number" and rec[2] > 0 and ns.Calc.Money((ns.Calc.Paid(rec[2], rec[1]))) or nil
	end)
	group("drop", L["Dropped By"], drops, function(rec)
		local inst = rec[3] and rec[3] ~= "" and PolestarName("instance", rec[3])
		local chance = ChanceText(rec[2])
		if inst and chance then return L["%s, %s"]:format(chance, inst) end
		return chance or inst or nil
	end, ByChance)
	group("gift", L["Given By"], given)
	if #found > 0 then groups[#groups + 1] = { kind = "drop", title = L["Found In"], lines = found, more = 0 } end
	if world then
		local lines = { { name = L["Enemies of Level %d to %d"]:format(world[2], world[3]) } }
		groups[#groups + 1] = { kind = "drop", title = L["World Drop"], lines = lines, more = 0 }
	end
	QuestGroup(groups, quests)
	-- The reputation itself: first, as the condition the rest is under. (Your standing is read as
	-- the page is drawn: Where.Rep.)
	if rep then
		table.insert(groups, 1, { kind = "rep", title = L["Reputation"], lines = {}, more = 0, item = item })
	end
end

-- One group of NPCs (your faction's, nearest first), or nil when none is yours.
function Where.NpcGroup(kind, title, list, note)
	ReadHere()
	local out = {}
	Grouper(out)(kind, title, list, note)
	return out[1]
end

-- ---------------------------------------------------------------------------------------------
-- The nearest one (where to train a rank: Where.RankInfo)
-- ---------------------------------------------------------------------------------------------

-- Of a list of the data's NPCs (ids, or records whose first field is one), those your faction can
-- reach, from where you stand now, in the list's order: { { name, place, rank, dist, rec }, ... }.
local function Reach(list)
	ReadHere()
	local out = {}
	for _, rec in ipairs(list or {}) do
		local name, place
		if type(rec) == "table" and rec.name then
			-- (Someone the NPC tables don't hold, written out in Ranks.lua: a quest giver, a book's
			-- vendor. side: "A", "H", or nil for both.)
			if not rec.side or rec.side == ns.Faction() then
				name = rec.name
				place = rec.mapID and { zone = ZoneName(rec.mapID, rec.zone), mapID = rec.mapID, x = rec.x, y = rec.y }
					or (rec.zone and { zone = rec.zone }) or nil
			end
		else
			local id = type(rec) == "table" and rec[1] or rec
			name, place = Where.Npc(id)
			-- (An id written with its own place, for an NPC the tables have no spot for.)
			if not name and type(rec) == "table" and rec.id then name, place = Where.Npc(rec.id) end
		end
		if name then
			local rank, dist = Near(place)
			out[#out + 1] = { name = name, place = place, rank = rank, dist = dist, rec = rec }
		end
	end
	return out
end

-- The nearest of them: { name, place, rec }, or nil when none is yours.
local function NearestOf(list)
	local best
	for _, line in ipairs(Reach(list)) do
		if not best or NearestFirst(line, best) then best = line end
	end
	return best
end

-- The nearest of a list of the data's NPCs (ids, or records as NearestOf takes them) your faction can
-- reach, from where you stand now: name, place, and the list's entry it came from; nil when none is
-- yours. Same continent first (nearest there), another continent only when none is on yours. For
-- the route page's trainers, vendors and rank trainers: a list in fee or data order, never the first.
function Where.Nearest(list)
	local best = NearestOf(list)
	if not best then return nil end
	return best.name, best.place, best.rec
end

-- Every one of a list as near as the nearest: { { name, place, rank, dist, rec }, ... }, Where.Nearest's own first
-- (then by zone and name), empty when none is yours. More than one: which is nearer isn't known (no spot of yours, or
-- all on another continent). The route page picks among a pattern's sellers with it.
function Where.NearestTied(list)
	local lines = Reach(list)
	table.sort(lines, NearestFirst)
	for i = #lines, 2, -1 do
		if lines[i].rank ~= lines[1].rank or lines[i].dist ~= lines[1].dist then lines[i] = nil end
	end
	return lines
end

-- How the rank whose cap is `newCap` (150, 225, 300) is learned, as Ranks.lua has it (looked up,
-- not inferred): { how = "trainer" | "book" | "quest", at (the skill it can be learned from),
-- level, cost, who (the nearest trainer, vendor or quest giver: { name, place }, or nil), item
-- (a book's), quest, questName }, or nil when Ranks.lua has no record for it.
function Where.RankInfo(line, newCap)
	local ranks = ns.Ranks and ns.Ranks[line]
	local rec = ranks and ranks[newCap]
	if type(rec) ~= "table" then return nil end
	local out = { how = rec.how or "trainer", at = rec.at, level = rec.level, cost = rec.cost, item = rec.item }
	local list = rec.who
	if rec.how == "quest" and type(rec.quests) == "table" then
		-- (The quest your faction is given.)
		for _, q in ipairs(rec.quests) do
			if not q.side or q.side == ns.Faction() then
				out.quest, out.questName, out.level, out.bring = q.id, q.name, q.level or rec.level, q.bring
				list = q.who
				break
			end
		end
	end
	out.who = NearestOf(list)
	-- (The fee at the trainer or vendor named: the full one less this character's discount there.)
	local rec2 = out.who and out.who.rec
	local id = type(rec2) == "table" and (rec2.id or rec2[1]) or rec2
	if type(out.cost) == "number" and type(id) == "number" and ns.Calc and ns.Calc.Paid then
		out.cost = (ns.Calc.Paid(out.cost, id))
	end
	return out
end

-- Where a recipe item comes from by Polestar's data alone (a camping blueprint): its groups.
local itemSources = {}
itemSourcesWipe = function() wipe(itemSources) end
function Where.ItemSources(item)
	local g = itemSources[item]
	if not g then
		ReadHere()
		g = {}
		AddPolestar(item, g)
		itemSources[item] = g
	end
	return g
end

local function BuildSources(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	local groups = {}
	if not data then return groups end
	local group = Grouper(groups)

	local automatic = ns.AutomaticRecipes and ns.AutomaticRecipes[spell]
	local trainers = Where.TrainerRows(spell)
	if trainers and #trainers > 0 then
		group("trainer", L["Trainer"], trainers, function(rec)
			if automatic then return L["With the Profession"] end
			-- (The fee this character pays there: the data's full fee, less the game's discount for
			-- its standing with the trainer's faction.)
			return type(rec[2]) == "number" and ns.Calc.Money((ns.Calc.Paid(rec[2], rec[1]))) or nil
		end)
	elseif automatic then
		groups[#groups + 1] = { kind = "auto", title = L["Learned with the Profession"], lines = {}, more = 0 }
	end

	local teach = Where.Teach(spell)
	-- (QuestieDB's corrections go on ForeverRecipes' sources when it has any; else on Polestar's.)
	local fixed = teach and ItemSource(teach) and teach
	if teach then
		local costs = ns.RecipeVendorCosts and ns.RecipeVendorCosts[teach]
		group("vendor", L["Sold By"], Fixed(ns.Sellers and ns.Sellers[teach], "v", fixed), function(_, id)
			return costs and ns.Calc.CostText(costs[id], id) or nil
		end)
		group("drop", L["Dropped By"], Fixed(ns.Drops and ns.Drops[teach], "d", fixed), function(rec)
			return type(rec[2]) == "number" and L["%s%%"]:format(rec[2]) or nil
		end, ByChance)
		local others = ns.OtherDrops and ns.OtherDrops[teach]
		local lines = {}
		for _, row in ipairs(others or {}) do
			lines[#lines + 1] = { name = row.name or L["Somewhere"], note = type(row.chance) == "number" and L["%s%%"]:format(row.chance) or nil }
		end
		local fix = Fix(fixed)
		for _, s in ipairs(fix and fix.add or {}) do
			if s[1] == "o" or s[1] == "n" then lines[#lines + 1] = FoundLine(s) end
		end
		if #lines > 0 then groups[#groups + 1] = { kind = "drop", title = L["Found In"], lines = lines, more = 0 } end
	end

	local quests = (teach and ns.QuestRewards and ns.QuestRewards[teach]) or (ns.AutomaticQuests and ns.AutomaticQuests[spell])
	quests = Fixed(quests, "q", fixed)
	QuestGroup(groups, quests)

	-- Its item has no source in ForeverRecipes' tables: Polestar's (Forever's own recipes, reputation
	-- ones), a trainer's recipe too (Elixir of Lesser Fortitude: trainers and a world drop).
	if teach and not ItemSource(teach) then
		AddPolestar(teach, groups)
	elseif teach and ns.PolestarRep and ns.PolestarRep[teach] then
		-- (Sold by a faction's vendor the tables know: the reputation it asks for, on top.)
		table.insert(groups, 1, { kind = "rep", title = L["Reputation"], lines = {}, more = 0, item = teach })
	end
	return groups
end

-- A recipe's sources: the data never changes, so each is made once per window opening.
function Where.Sources(spell)
	local g = sources[spell]
	if not g then
		g = BuildSources(spell)
		sources[spell] = g
	end
	return g
end

local KIND_WORD = { trainer = L["Trainer"], vendor = L["Vendor"], drop = L["Drop"], quest = L["Quest"], auto = L["With the Profession"],
	rep = L["Reputation"], gift = L["Given"] }

-- "Trainer · Vendor", for the list.
function Where.Summary(groups)
	local seen, words = {}, {}
	for _, g in ipairs(groups) do
		local w = KIND_WORD[g.kind]
		if w and not seen[w] then
			seen[w] = true
			words[#words + 1] = w
		end
	end
	if #words == 0 then return nil end
	return table.concat(words, " · ")
end

-- The open profession's missing recipes: { { spell, name, required, level, reachable, item,
-- groups, summary } }, by the skill they need, then name. filter: lower-case text to match.
local UNKNOWN_SOURCE = L["Source Not Known Yet"]

-- The open profession's missing recipes, everything that doesn't depend on your skill or level:
-- made once per profession opening and again only when a recipe is learned (a skill point only
-- changes which are reachable, worked out per list below).
local function Base()
	local S = ns.state
	local key = S.line .. ":" .. ns.Faction()
	if base and baseKey == key then return base end
	ReadHere()
	local mine = ns.Faction()
	local out = {}
	for spell, data in pairs(ns.Recipes or {}) do
		if data[1] == S.line then
			local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
			local variant = meta and meta.variantFaction
			-- (knownOnly: a recipe of Data/Client.lua's that no way to learn is known for. Not one to
			-- list as missing: it may not be in the game for you at all.)
			if (not variant or variant == mine) and not (meta and meta.knownOnly) and not Where.Knows(spell) then
				local name = ns.SpellName(spell) or L["Recipe %d"]:format(spell)
				local groups = Where.Sources(spell)
				local teach = Where.Teach(spell)
				-- Only the other faction can get it: not a recipe for you. Nothing in the data at
				-- all (ForeverRecipes' or Polestar's): listed, saying so, rather than left out.
				local unknown = #groups == 0 and not AnySource(spell, teach)
					and not (teach and ns.PolestarSources and ns.PolestarSources[teach]) and not (Fix(teach) and Fix(teach).add)
				if #groups > 0 or unknown then
					out[#out + 1] = { spell = spell, name = name, lower = ns.Fold(name),
						required = Where.Required(spell), level = Where.Level(spell), item = teach,
						groups = groups, unknown = unknown, hasRep = (teach and ns.PolestarRep and ns.PolestarRep[teach]) and true or nil,
						summary = unknown and UNKNOWN_SOURCE or Where.Summary(groups) }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		local ar, br = a.required or 9999, b.required or 9999
		if ar ~= br then return ar < br end
		return ns.NameLess(a.name, b.name)
	end)
	base, baseKey = out, key
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Sold in This Zone (the Missing tab's filter, the "soldHere" option)
-- ---------------------------------------------------------------------------------------------
-- A recipe is sold in the zone you're in when one of its vendors your faction can reach (its
-- "Sold By" and reputation vendors' groups, every one of them: g.ids) stands in that zone: any of
-- the NPC's spawns in the data (ForeverRecipes', Polestar's, QuestieDB's corrected record), by its
-- map. Maps are compared by their zone: a city's, a cave's or a building's own map counts as the
-- zone it is in (the map's parents, up to one the game calls a zone: Enum.UIMapType.Zone).
-- Read again only when the game says you went into another zone (Zone.lua, the one zone source:
-- ZONE_CHANGED_NEW_AREA).

local zoneOf = {}         -- uiMapID -> the zone's uiMapID it is in (itself for a zone)
local function ZoneOf(mapID)
	if type(mapID) ~= "number" then return nil end
	local z = zoneOf[mapID]
	if z ~= nil then return z end
	z = mapID
	local id, guard = mapID, 0
	local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
	while id and guard < 8 and C_Map and C_Map.GetMapInfo do
		local info = C_Map.GetMapInfo(id)
		if type(info) ~= "table" then break end
		if info.mapType == ZONE then z = id break end
		-- (Above a zone, a continent: the map itself stands for its zone.)
		if type(info.mapType) == "number" and info.mapType < ZONE then break end
		id, guard = info.parentMapID, guard + 1
	end
	zoneOf[mapID] = z
	return z
end
Where.ZoneOf = ZoneOf

local hereZone, hereRead = nil, false
-- The zone you're in, read when asked and kept until you go into another.
function Where.HereZone()
	if hereRead then return hereZone end
	hereRead = true
	hereZone = ZoneOf(ns.Zone and ns.Zone.Map())
	return hereZone
end

-- The zone's name in the client's language, or nil.
function Where.HereZoneName()
	local z = Where.HereZone()
	return z and ZoneName(z, nil) or nil
end

-- An NPC's records, as Where.Npc takes them: the corrected one alone, else ForeverRecipes' and then
-- Polestar's. (Never a nil before a record: ipairs stops there, and an NPC only Polestar has was lost.)
local function Records(id)
	local fix = ns.CorrectionNpcs and ns.CorrectionNpcs[id]
	if fix then return { fix } end
	local npc, other = ns.Npcs and ns.Npcs[id], ns.PolestarNpcs and ns.PolestarNpcs[id]
	if npc then return { npc, other } end
	return { other }
end

local function NpcIn(id, zone)
	for _, rec in ipairs(Records(id)) do
		if type(rec) == "table" then
			for i = 3, #rec do
				local l = rec[i]
				if type(l) == "table" and l[2] and ZoneOf(l[2]) == zone then return true end
			end
		end
	end
	return false
end

Where.NpcIn = NpcIn

-- The NPC's spawn on `mapID` ({ zone, mapID, x, y }), or nil: the vendor pins of the map shown use
-- it, so a vendor whose nearest spawn is in another zone still gets its pin here (M12).
function Where.PlaceOn(id, mapID)
	if type(mapID) ~= "number" then return nil end
	for _, rec in ipairs(Records(id)) do
		if type(rec) == "table" then
			for i = 3, #rec do
				local l = rec[i]
				if type(l) == "table" and l[2] == mapID and type(l[3]) == "number" and type(l[4]) == "number" then
					return { zone = ZoneName(l[2], l[1]), mapID = l[2], x = l[3], y = l[4] }
				end
			end
		end
	end
	return nil
end

local soldIn = {}         -- recipe -> { zone, sold }: the answer for the zone it was asked in
-- Whether a missing recipe (Where.Missing's entry) is sold by a vendor in the zone you're in.
function Where.SoldHere(e)
	local zone = Where.HereZone()
	if not zone or type(e) ~= "table" then return false end
	local kept = soldIn[e.spell]
	if kept and kept[1] == zone then return kept[2] end
	local sold = false
	for _, g in ipairs(e.groups or {}) do
		if g.kind == "vendor" then
			for _, id in ipairs(g.ids or {}) do
				if NpcIn(id, zone) then sold = true break end
			end
		end
		if sold then break end
	end
	soldIn[e.spell] = { zone, sold }
	return sold
end

-- You went into another zone (Zone.lua tells): read again, and the Missing tab drawn again while
-- it filters by it.
if ns.Zone then
	ns.Zone.On(function()
		hereZone, hereRead = nil, false
		if ns.Get("soldHere") == true and ns.Changed and ns.Shown and ns.Shown() then ns.Changed() end
	end)
end

-- The list shown: the base list with what your skill and level allow worked out, and the
-- name filter (lower-case text) applied, and with Sold in This Zone on, only what a vendor in
-- your zone sells; never a camping craft while the player ignores those (Ignore.lua), and second, how
-- many that left out. Cheap: no data is read here.
local shown = {}
local function Reachable(e, skill, level)
	return (not e.required or skill >= e.required) and (not e.level or level >= e.level)
end
function Where.Missing(filter)
	local S = ns.state
	wipe(shown)
	local ignored = 0
	if not S.line or S.linked then return shown, ignored end
	Where.Refresh()
	local only = ns.Get("learnableOnly")
	local soldOnly = ns.Get("soldHere") == true
	local level = MyLevel()
	local skill = S.skill or 0
	for _, e in ipairs(Base()) do
		if not filter or filter == "" or e.lower:find(filter, 1, true) then
			e.reachable = Reachable(e, skill, level)
			if (not only or e.reachable) and (not soldOnly or Where.SoldHere(e)) then
				if ns.Ignore and ns.Ignore.Craft(e.spell) then ignored = ignored + 1 else shown[#shown + 1] = e end
			end
		end
	end
	return shown, ignored
end

-- One missing recipe's entry, as Missing gives it, whatever the To Learn tab's filters leave out: a page about
-- that recipe (a route step's, a pick's) isn't its list. Nil for one that isn't missing here: known, another
-- profession's, only the other faction's, or no profession of yours open.
function Where.MissingOne(spell)
	local S = ns.state
	if not spell or not S.line or S.linked then return nil end
	Where.Refresh()
	for _, e in ipairs(Base()) do
		if e.spell == spell then
			e.reachable = Reachable(e, S.skill or 0, MyLevel())
			return e
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Waypoints
-- ---------------------------------------------------------------------------------------------
-- The game's own map pin (C_Map.SetUserWaypoint), tracked (C_SuperTrack.SetSuperTrackedUserWaypoint):
-- the world map shows it (Blizzard_SharedMapDataProviders/WaypointLocationDataProvider.lua), the
-- game's navigation marker follows it (Blizzard_QuestNavigation/SuperTrackedFrame.lua, its
-- "Waypoint-MapPin-Tracked" icon), and the minimap draws it, its own blips (Minimap:UpdateBlips,
-- MinimapFrameAPIDocumentation.lua), not a Lua pin of ours: nothing here runs while it shows.

-- The game's own pin, tracked; `said` is the chat line's words ("Map pin", "Minimap pin").
local function GamePin(name, place, said)
	local x, y = place.x / 100, place.y / 100
	if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
	if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(place.mapID) then
		ns.Print(L["%s is in %s (%d, %d); that map takes no pins."]:format(name, place.zone, place.x + 0.5, place.y + 0.5))
		return false
	end
	local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(place.mapID, x, y))
	if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	if ok then ns.Print(said:format(name, place.zone, place.x + 0.5, place.y + 0.5)) end
	return ok
end

-- Whether a waypoint goes to TomTom: Waypoints with TomTom on and TomTom there. Without it a left
-- click already sets the game's own pin, so Pin to Minimap is no other choice (its hints say so only
-- while this is true).
function Where.TomTomOn()
	local tomtom = rawget(_G, "TomTom")
	return ns.Get("tomtom") == true and type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function"
end

-- A waypoint to a place: TomTom's with Waypoints with TomTom on (and TomTom there), else the game's
-- own map pin.
function Where.Go(name, place)
	if not place or not place.mapID or type(place.x) ~= "number" then return false end
	local x, y = place.x / 100, place.y / 100
	local tomtom = _G.TomTom
	if Where.TomTomOn() then
		pcall(tomtom.AddWaypoint, tomtom, place.mapID, x, y, { title = name, from = "Glowey's Recipes" })
		ns.Print(L["Waypoint: %s, %s (%d, %d)."]:format(name, place.zone, place.x + 0.5, place.y + 0.5))
		return true
	end
	return GamePin(name, place, L["Map pin: %s, %s (%d, %d)."])
end

-- Pin to Minimap: the game's own map pin, whatever Waypoints with TomTom says, so the minimap
-- shows it (and the world map, and the game's navigation marker).
function Where.Pin(name, place)
	if not place or not place.mapID or type(place.x) ~= "number" then return false end
	return GamePin(name, place, L["Minimap pin: %s, %s (%d, %d)."])
end

-- Whether the game holds a map pin now (anyone's: ours, the player's own from the world map).
function Where.HasPin()
	if not (C_Map and C_Map.HasUserWaypoint) then return false end
	local ok, has = pcall(C_Map.HasUserWaypoint)
	return ok and has == true
end

-- Clear Pin: the game's map pin goes, from the map, the minimap and the navigation marker.
function Where.ClearPin()
	if not Where.HasPin() or not C_Map.ClearUserWaypoint then return false end
	pcall(C_Map.ClearUserWaypoint)
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false) end
	ns.Print(L["Map pin cleared."])
	return true
end

-- The game's map pin set, moved or cleared anywhere (the world map, another addon, ours): the pages
-- are drawn again, so Clear Pin shows only while there is a pin (USER_WAYPOINT_UPDATED,
-- MapDocumentation.lua: an event, never a check on a timer).
if type(CreateFrame) == "function" then
	local pins = CreateFrame("Frame")
	pcall(pins.RegisterEvent, pins, "USER_WAYPOINT_UPDATED")
	pins:SetScript("OnEvent", function()
		if ns.Changed and ns.Shown and ns.Shown() then ns.Changed() end
	end)
end
