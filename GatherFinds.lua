-- The player's own gathering spots: each herb picked and ore vein mined, where the player stood, saved
-- for the account per zone (DaylightRecipesDB.finds). They fill zones the gathering data lacks and
-- join its points in the map's gathering loop (GatherLoop.lua). Professionally Lost's finds (its
-- Engine/Finds.lua and Engine/GatherMate.lua, by PinnoWasHere, used and changed with its author's
-- permission, 2026-12-04), on Glowey's Recipes' data.
--
--   finds[uiMapID][node] = { packed spot, ... }   node: the node's entry in the gathering data, or
--                                                  its name (a string) when the data has no node of
--                                                  that name; packed = x * 1e4 rounded, times 1e4,
--                                                  plus y * 1e4 rounded (0-1 on the zone's map)
--
-- Event-driven only: UNIT_SPELLCAST_SENT gives the cast's target (the node's name) and id, and its
-- UNIT_SPELLCAST_SUCCEEDED (same castGUID) saves the spot (C_Map.GetPlayerMapPosition on the zone
-- Gathering.lua's G.Here names). A gather cast is a spell whose effect opens herbs or ore: the client's
-- SpellEffect rows with Effect 33 (open lock) and lock type 2 (herbs) or 3 (ore), build 1.60.1.71309
-- (Herbalism 2366, 2368, 2369, 2371, 3570, 11993, and Cultivation 1312650; Mining 2575-2579, 3564,
-- 10248, 1264639), or any spell of the same name, except the two that gather from a creature's
-- corpse (Effect 95, skinning-style: Mining 1235230 and Herb Gathering 1235236; their target is the
-- creature, not a node). Never in an instance, never from a secret value. Setting "recordFinds".
-- Skinning isn't recorded: a corpse lies where the beast died, not where it spawns.
--
-- GatherMate2, when it's loaded: its saved herb and ore nodes are added once (the first login with it,
-- and again from the options' Import button). Read through its own methods only
-- (GatherMate2.lua: GetNodesForZone(zone, type, true) gives coord -> node id, GetNameForNode the
-- node's name in the client's language; a coord is x and y to four places, x * 10^10 + y * 10^6
-- (EncodeLoc / DecodeLoc)), one zone a frame, nothing of it copied into this addon. Professionally
-- Lost's own saved finds (ProfLostDB.finds[zone].n[name]) are brought in once the same way.
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local F = {}
ns.GatherFinds = F

F.SAME = 0.004       -- map units: a spot this close to a saved one is the same spot
F.MAX = 300          -- spots kept per node and zone

local HERB_SPELLS = { 2366, 2368, 2369, 2371, 3570, 11993, 1312650 }
local MINE_SPELLS = { 2575, 2576, 2577, 2578, 2579, 3564, 10248, 1264639 }
local GATHER = {}
for _, id in ipairs(HERB_SPELLS) do GATHER[id] = "herb" end
for _, id in ipairs(MINE_SPELLS) do GATHER[id] = "mine" end
F.GATHER = GATHER
-- (A corpse's Mining shares the node spell's name: never by name.)
local CORPSE = { [1235230] = true, [1235236] = true }

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

function F.On() return ns.Get("recordFinds") ~= false end

local function Store()
	return ns.Store and ns.Store.Slot and ns.Store.Slot("finds", true) or nil
end

function F.Pack(x, y)
	return math.floor(x * 1e4 + 0.5) * 1e4 + math.floor(y * 1e4 + 0.5)
end

function F.Unpack(p)
	return math.floor(p / 1e4) / 1e4, p % 1e4 / 1e4
end

local version = 0
function F.Version() return version end

local listeners = {}
-- fn(zone) after spots were added to a zone (nil: to many zones at once).
function F.Listen(fn) listeners[#listeners + 1] = fn end
local function Tell(zone)
	version = version + 1
	for _, fn in ipairs(listeners) do pcall(fn, zone) end
end

-- Adds a spot unless one within SAME is saved already. True when it was new.
local function Put(db, zone, key, x, y)
	if type(zone) ~= "number" or key == nil or type(x) ~= "number" or type(y) ~= "number" then return false end
	if x <= 0 or y <= 0 or x >= 1 or y >= 1 then return false end
	local z = db[zone]
	if type(z) ~= "table" then
		z = {}
		db[zone] = z
	end
	local list = z[key]
	if type(list) ~= "table" then
		list = {}
		z[key] = list
	end
	if #list >= F.MAX then return false end
	for _, p in ipairs(list) do
		local px, py = F.Unpack(p)
		if math.abs(px - x) < F.SAME and math.abs(py - y) < F.SAME then return false end
	end
	list[#list + 1] = F.Pack(x, y)
	return true
end

-- A node's key: its entry in the gathering data, else its name.
local function KeyOf(name)
	local G = ns.Gathering
	local entry = G and G.NodeByName and G.NodeByName(name) or nil
	return entry or name
end

function F.Add(zone, name, x, y)
	local db = Store()
	if not db or type(name) ~= "string" or name == "" then return false end
	if not Put(db, zone, KeyOf(name), x, y) then return false end
	Tell(zone)
	return true
end

-- `zone`'s spots by node entry: { [entry] = { { x, y, 1 }, ... } } (names the data has no node for
-- are looked up again: the data may have loaded since). A name that now has an entry (Professionally
-- Lost's finds, kept by name) is folded into the entry's list once, through Put: a spot within SAME
-- of one saved there is the same spot. The name's list is then gone, so no place shows twice.
function F.Spots(zone)
	local out = {}
	local db = Store()
	local z = db and db[zone]
	if type(z) == "table" then
		local fold
		for key, list in pairs(z) do
			if type(key) == "string" and type(list) == "table" then
				local entry = KeyOf(key)
				if type(entry) == "number" then
					fold = fold or {}
					fold[#fold + 1] = { key, entry, list }
				end
			end
		end
		-- (After the walk: Put may add the entry's list, and a table can't gain keys mid-pairs.)
		for _, f in ipairs(fold or {}) do
			for _, p in ipairs(f[3]) do
				if type(p) == "number" then
					local x, y = F.Unpack(p)
					Put(db, zone, f[2], x, y)
				end
			end
			z[f[1]] = nil
		end
	end
	for key, list in pairs(type(z) == "table" and z or {}) do
		local entry = type(key) == "number" and key or KeyOf(key)
		if type(entry) == "number" and type(list) == "table" then
			local t = out[entry] or {}
			out[entry] = t
			for _, p in ipairs(list) do
				local x, y = F.Unpack(p)
				t[#t + 1] = { x, y, 1 }
			end
		end
	end
	return out
end

-- Every spot saved in `zone`, for the map's pins (GatherMap.lua): { { x, y, entry, name }, ... }.
-- `entry`: the node's entry in the gathering data (nil for a name the data has no node for);
-- `name`: the saved name for those, else nil. Names that now have an entry fold first (F.Spots).
function F.All(zone)
	local out = {}
	if type(zone) ~= "number" then return out end
	local db = Store()
	if not (db and type(db[zone]) == "table") then return out end
	F.Spots(zone)
	for key, list in pairs(db[zone]) do
		if type(list) == "table" then
			local entry = type(key) == "number" and key or nil
			local name = type(key) == "string" and key or nil
			for _, p in ipairs(list) do
				if type(p) == "number" then
					local x, y = F.Unpack(p)
					out[#out + 1] = { x, y, entry, name }
				end
			end
		end
	end
	return out
end

-- The zones with spots saved (GatherLayer.lua: a continent's or the world's view).
function F.Zones()
	local out = {}
	local db = Store()
	for zone, z in pairs(type(db) == "table" and db or {}) do
		if type(zone) == "number" and type(z) == "table" and next(z) ~= nil then out[#out + 1] = zone end
	end
	table.sort(out)
	return out
end

-- Spots saved in all: zones, spots.
function F.Count()
	local zones, spots = 0, 0
	for _, z in pairs(Store() or {}) do
		zones = zones + 1
		for _, list in pairs(type(z) == "table" and z or {}) do spots = spots + (type(list) == "table" and #list or 0) end
	end
	return zones, spots
end

-- ---------------------------------------------------------------------------------------------
-- Recording (UNIT_SPELLCAST_SENT, then UNIT_SPELLCAST_SUCCEEDED of the same cast)
-- ---------------------------------------------------------------------------------------------

local names   -- the gather spells' names in the client's language (any rank's cast counts)
local function KindOf(spellID)
	if type(spellID) ~= "number" or CORPSE[spellID] then return nil end
	if GATHER[spellID] then return GATHER[spellID] end
	local C = rawget(_G, "C_Spell")
	if type(C) ~= "table" or type(C.GetSpellName) ~= "function" then return nil end
	if not names then
		names = {}
		for id, kind in pairs(GATHER) do
			local ok, n = pcall(C.GetSpellName, id)
			n = ok and plain(n) or nil
			if type(n) == "string" and n ~= "" then names[n] = kind end
		end
	end
	local ok, n = pcall(C.GetSpellName, spellID)
	n = ok and plain(n) or nil
	return type(n) == "string" and names[n] or nil
end

local function InInstance()
	local fn = rawget(_G, "IsInInstance")
	if type(fn) ~= "function" then return false end
	local ok, inside = pcall(fn)
	return ok and plain(inside) == true
end

-- The zone the player gathers in (the gathering data's, else the game's map) and the spot on it.
-- (Without the gathering data, in a fight before it could load: the map the player is on, climbed
-- from a cave's or a town's (a Micro or Dungeon map) to the zone it is in, by the game's map types
-- (Enum.UIMapType, Zone 3; C_Map.GetMapInfo, MapDocumentation.lua), so the spot goes where the
-- zone's loop reads it (M12). A map with no zone over it is kept as it is.)
local ZONE_TYPE = (rawget(_G, "Enum") and Enum.UIMapType and Enum.UIMapType.Zone) or 3
local function ZoneOver(map)
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetMapInfo) ~= "function" then return map end
	local at = map
	for _ = 1, 6 do
		local ok, info = pcall(C.GetMapInfo, at)
		if not ok or type(info) ~= "table" then return map end
		local kind = plain(info.mapType)
		if type(kind) ~= "number" or kind <= ZONE_TYPE then return kind == ZONE_TYPE and at or map end
		local up = plain(info.parentMapID)
		if type(up) ~= "number" or up <= 0 then return map end
		at = up
	end
	return map
end

local function Where()
	local G = ns.Gathering
	local zone = G and G.Has and G.Has() and G.Here and G.Here() or nil
	if not zone and ns.Zone then
		zone = ns.Zone.Map()
		if type(zone) == "number" then zone = ZoneOver(zone) end
	end
	local C = rawget(_G, "C_Map")
	if type(zone) ~= "number" or type(C) ~= "table" or type(C.GetPlayerMapPosition) ~= "function" then return nil end
	local ok, pos = pcall(C.GetPlayerMapPosition, zone, "player")
	if not ok or type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
	local x, y = pos:GetXY()
	x, y = plain(x), plain(y)
	if type(x) ~= "number" or type(y) ~= "number" or x == 0 then return nil end
	return zone, x, y
end

local pending   -- { cast, name }: the gather cast under way
local skinning  -- { cast, npc, landed }: the skinning cast under way (recorded skin chances, below)

function F.Sent(unit, target, castGUID, spellID)
	if unit ~= "player" or not F.On() then return end
	target, castGUID, spellID = plain(target), plain(castGUID), plain(spellID)
	if type(target) ~= "string" or target == "" or castGUID == nil then return end
	if not KindOf(spellID) then return end
	pending = { cast = castGUID, name = target }
end

function F.Succeeded(unit, castGUID)
	local p = pending
	if unit ~= "player" or not p then return end
	castGUID = plain(castGUID)
	if castGUID == nil or castGUID ~= p.cast then return end
	pending = nil
	if not F.On() or InInstance() then return end
	local zone, x, y = Where()
	if zone then F.Add(zone, p.name, x, y) end
end

function F.Failed(unit, castGUID)
	if unit == "player" and pending and plain(castGUID) == pending.cast then pending = nil end
	if unit == "player" and skinning and plain(castGUID) == skinning.cast then skinning = nil end
end

-- ---------------------------------------------------------------------------------------------
-- 5.2.0 Recorded skin chances (Professionally Lost's Engine/Finds.lua Looted and Gather.SkinLoot):
-- what each skinning gave, per creature, for the creatures the gathering data has no skinning loot
-- for. DaylightRecipesDB.skinLoot[npc] = { n = skins seen, items = { [item] = skins it was in } }.
-- A skinning cast is one of the client's spells with Effect 95 (skinning) on skill line 393:
-- 8613, 8617, 8618, 10768 (SpellEffect, build 1.60.1.71309). Its creature: the target's or the
-- mouseover's GUID when its name is the cast's target. The loot: LOOT_READY within F.LOOT_WAIT
-- seconds of the cast landing (GetNumLootItems, GetLootSlotType, GetLootSlotLink: the game's own
-- LootFrame.lua calls). Setting "recordFinds".
-- ---------------------------------------------------------------------------------------------

F.SKIN_SPELLS = { [8613] = true, [8617] = true, [8618] = true, [10768] = true }
F.LOOT_WAIT = 3
F.RECORDED_MIN = 5   -- skins seen before recorded chances stand in for the data (PL's RECORDED_MIN_SKINS)

local function SkinDB() return ns.Store and ns.Store.Slot and ns.Store.Slot("skinLoot", true) or nil end

-- Creatures with recorded skins.
function F.SkinCount()
	local n = 0
	for _ in pairs(SkinDB() or {}) do n = n + 1 end
	return n
end

-- The recorded skins of creature `npc`: { n, items } or nil.
function F.SkinLoot(npc)
	local db = SkinDB()
	return db and db[npc] or nil
end

local function CreatureNamed(name)
	local G = ns.Gathering
	for _, unit in ipairs({ "target", "mouseover" }) do
		if type(UnitName) == "function" and plain(UnitName(unit)) == name and type(UnitGUID) == "function" then
			local npc = G and G.NpcOf and G.NpcOf(UnitGUID(unit))
			if npc then return npc end
		end
	end
	return nil
end

function F.SkinSent(unit, target, castGUID, spellID)
	if unit ~= "player" or not F.On() then return end
	target, castGUID, spellID = plain(target), plain(castGUID), plain(spellID)
	if not F.SKIN_SPELLS[spellID] or type(target) ~= "string" or castGUID == nil then return end
	local npc = CreatureNamed(target)
	if npc then skinning = { cast = castGUID, npc = npc } end
end

function F.SkinSucceeded(unit, castGUID)
	local s = skinning
	if unit ~= "player" or not s or plain(castGUID) ~= s.cast then return end
	s.landed = GetTime and GetTime() or 0
end

-- The loot window just opened after a skinning: each item counted once against the creature.
function F.Looted()
	local s = skinning
	if not (s and s.landed) then return end
	skinning = nil
	if (GetTime and GetTime() or 0) - s.landed > F.LOOT_WAIT then return end
	local num = GetNumLootItems and plain(GetNumLootItems()) or 0
	if type(num) ~= "number" or num == 0 then return end
	local items = {}
	local itemType = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1
	for slot = 1, num do
		local kind = GetLootSlotType and plain(GetLootSlotType(slot))
		local link = GetLootSlotLink and plain(GetLootSlotLink(slot))
		if (kind == nil or kind == itemType) and type(link) == "string" then
			local id = tonumber(link:match("item:(%d+)"))
			if id then items[id] = true end
		end
	end
	if not next(items) then return end
	local db = SkinDB()
	if not db then return end
	local r = db[s.npc] or { n = 0, items = {} }
	db[s.npc] = r
	r.n = r.n + 1
	for id in pairs(items) do r.items[id] = (r.items[id] or 0) + 1 end
	return r
end

-- ---------------------------------------------------------------------------------------------
-- GatherMate2 and Professionally Lost, brought in once
-- ---------------------------------------------------------------------------------------------

local GM2_TYPES = { "Herb Gathering", "Mining" }

-- GatherMate2's addon object when it's loaded (AceAddon's registry), else nil.
function F.GatherMate()
	local stub = rawget(_G, "LibStub")
	if type(stub) ~= "table" and type(stub) ~= "function" then return nil end
	local ok, ace = pcall(stub, "AceAddon-3.0", true)
	if not ok or type(ace) ~= "table" or type(ace.GetAddon) ~= "function" then return nil end
	local ok2, addon = pcall(ace.GetAddon, ace, "GatherMate2", true)
	if not ok2 or type(addon) ~= "table" then return nil end
	if type(addon.GetNodesForZone) ~= "function" or type(addon.GetNameForNode) ~= "function" then return nil end
	return addon
end

-- GatherMate2's coord to x, y (its DecodeLoc).
function F.Decode(coord)
	return math.floor(coord / 1000000) / 10000, math.floor(coord % 1000000 / 100) / 10000
end

-- One zone of GatherMate2's herb and ore nodes added: how many spots were new.
local function ImportZone(addon, db, zone)
	local n = 0
	for _, kind in ipairs(GM2_TYPES) do
		local ok, iter, state, start = pcall(addon.GetNodesForZone, addon, zone, kind, true)
		if ok and type(iter) == "function" then
			local found = {}
			for coord, id in iter, state, start do found[#found + 1] = { coord, id } end
			for _, e in ipairs(found) do
				local okName, name = pcall(addon.GetNameForNode, addon, kind, e[2])
				name = okName and plain(name) or nil
				if type(e[1]) == "number" and type(name) == "string" and name ~= "" then
					local x, y = F.Decode(e[1])
					if Put(db, zone, KeyOf(name), x, y) then n = n + 1 end
				end
			end
		end
	end
	return n
end

local driver, job
local function Finish(added, loud)
	if driver then driver:SetScript("OnUpdate", nil) end
	job = nil
	local db = ns.Store and ns.Store.DB and ns.Store.DB()
	if db then db.gm2Imported = time and time() or true end
	if added > 0 then Tell(nil) end
	if loud or added > 0 then
		if added > 0 then
			ns.Print(L["Added %s herb and ore spots from GatherMate2."]:format(ns.Gold(tostring(added))))
		else
			ns.Print(L["GatherMate2 has no new herb or ore spots."])
		end
	end
end

local function Step()
	if not job then
		if driver then driver:SetScript("OnUpdate", nil) end
		return
	end
	-- (Never in a fight: the driver stops, and PLAYER_REGEN_ENABLED starts it again.)
	if InCombatLockdown and InCombatLockdown() then
		driver:SetScript("OnUpdate", nil)
		return
	end
	job.i = job.i + 1
	local zone = job.zones[job.i]
	if not zone then return Finish(job.added, job.loud) end
	job.added = job.added + ImportZone(job.addon, job.db, zone)
end

-- GatherMate2's herb and ore nodes, every zone the gathering data has, one zone a frame. `loud`: the
-- player asked (a chat line even when nothing was new). Without `loud`, only the first time.
function F.ImportGatherMate(loud)
	if job then return false end
	local addon = F.GatherMate()
	local db = Store()
	local saved = ns.Store and ns.Store.DB and ns.Store.DB()
	if not (addon and db and saved) then return false end
	if not loud and (saved.gm2Imported or not F.On()) then return false end
	local G = ns.Gathering
	if not (G and G.Has and G.Has()) then return false end
	local zones = {}
	for zone in pairs(ns.GatherZones or {}) do zones[#zones + 1] = zone end
	table.sort(zones)
	job = { addon = addon, db = db, zones = zones, i = 0, added = 0, loud = loud }
	if not driver then driver = CreateFrame("Frame") end
	driver:SetScript("OnUpdate", Step)
	return true
end

function F.Importing() return job ~= nil end

-- Professionally Lost's own finds (its saved ProfLostDB.finds[zone].n[name]), once per account. Run
-- by Retire.lua's R.Import (every login) and R.TurnOff (before it turns Professionally Lost off): a
-- turned-off addon's saved variables never load, so its finds come over only while it is on. Needs
-- no gathering data (never asks G.Has): each spot is kept under its node's name, and F.Spots looks
-- the name up when it shows them. The account mark (plFindsImported): only once ProfLostDB was read.
function F.ImportProfLost()
	local saved = ns.Store and ns.Store.DB and ns.Store.DB()
	local pl = rawget(_G, "ProfLostDB")
	if not saved or saved.plFindsImported or type(pl) ~= "table" then return 0 end
	local db = Store()
	if not db then return 0 end
	local n = 0
	for zone, z in pairs(type(pl.finds) == "table" and pl.finds or {}) do
		for name, list in pairs(type(z) == "table" and type(z.n) == "table" and z.n or {}) do
			for _, p in ipairs(type(list) == "table" and list or {}) do
				if type(p) == "number" and type(name) == "string" then
					local x, y = F.Unpack(p)
					if Put(db, zone, name, x, y) then n = n + 1 end
				end
			end
		end
	end
	saved.plFindsImported = true
	if n > 0 then Tell(nil) end
	return n
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "LOOT_READY" }) do pcall(f.RegisterEvent, f, e) end
	if type(f.RegisterUnitEvent) == "function" then
		pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SENT", "player")
		pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
		pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_FAILED", "player")
		pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_INTERRUPTED", "player")
	else
		for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
			"UNIT_SPELLCAST_INTERRUPTED" }) do pcall(f.RegisterEvent, f, e) end
	end
	f:SetScript("OnEvent", function(_, event, ...)
		if event == "UNIT_SPELLCAST_SENT" then
			F.Sent(...)
			F.SkinSent(...)
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			F.Succeeded(...)
			F.SkinSucceeded(...)
		elseif event == "LOOT_READY" then
			F.Looted()
		elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
			F.Failed(...)
		elseif event == "PLAYER_REGEN_ENABLED" then
			-- (An import a fight paused goes on.)
			if job and driver then driver:SetScript("OnUpdate", Step) end
		elseif event == "PLAYER_LOGIN" then
			-- (Out of a fight: the gathering data loads for the names, DataLink.lua.)
			if InCombatLockdown and InCombatLockdown() then return end
			if F.On() then
				-- (Professionally Lost's finds: Retire.lua's R.Import, at Login.)
				F.ImportGatherMate(false)
			end
		end
	end)
end
