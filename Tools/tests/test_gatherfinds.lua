-- The player's own gathering spots (GatherFinds.lua) on the real file, with Gathering.lua's node names:
-- a herb picked or a vein mined (the game's UNIT_SPELLCAST_SENT, then its UNIT_SPELLCAST_SUCCEEDED of
-- the same cast) is saved where the player stands, by the node's entry; another cast, a secret value,
-- an instance or the switch off save nothing; a spot next to a saved one is the same. GatherMate2's
-- herb and ore nodes come in once, through its own methods, one zone a frame; Professionally Lost's
-- saved finds once.
-- luacheck: globals ADDON_ROOT C_Map C_Spell IsInInstance issecretvalue LibStub GetProfessions
-- luacheck: globals GetProfessionInfo ProfLostDB InCombatLockdown UnitName UnitGUID GetNumLootItems GetLootSlotType
-- luacheck: globals GetLootSlotLink GetTime
-- luacheck: globals EVENTS PRINTS
-- luacheck: read globals T Fire ALL
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local ZONE = 1429
local WORLD = {
	GatherLoot = { g1 = { 2447, 100, 1 }, m1 = { 2770, 100, 1 } },
	GatherNodes = { [1617] = { 1, "g1", 182, "Peacebloom" }, [1731] = { 1, "m1", 186, "Copper Vein" } },
	GatherZones = { [ZONE] = { map = 0, w = 3470, h = 2310, lo = 1, hi = 10, nodes = {} },
		[1436] = { map = 0, w = 3500, h = 2333, lo = 10, hi = 20, nodes = {} } },
}
local settings, db, at, secrets, inside
local function Fresh()
	settings = { recordFinds = true }
	db = {}
	at = { 0.4, 0.5 }
	secrets, inside = {}, false
	local ns = { ok = true }
	for k, v in pairs(WORLD) do ns[k] = v end
	ns.Get = function(k) return settings[k] end
	ns.Faction = function() return "A" end
	ns.Print = function(msg) PRINTS[#PRINTS + 1] = msg end
	ns.Gold = function(t) return t end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Store = { DB = function() return db end, Slot = function(key)
		db[key] = type(db[key]) == "table" and db[key] or {}
		return db[key]
	end }
	issecretvalue = function(v) return secrets[v] == true end
	IsInInstance = function() return inside end
	C_Map = {
		GetBestMapForUnit = function() return ZONE end,
		GetMapInfo = function() return { parentMapID = 0 } end,
		GetPlayerMapPosition = function() return { GetXY = function() return at[1], at[2] end } end,
	}
	C_Spell = { GetSpellName = function(id) return ({ [2366] = "Herbalism", [2575] = "Mining", [133] = "Fireball",
		[99999] = "Herbalism" })[id] end }
	for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "LOOT_READY", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED",
		"UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
		EVENTS[e] = nil
	end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherFinds.lua", ns)
	return ns, ns.GatherFinds
end
local function Gather(spell, name, guid, done)
	Fire("UNIT_SPELLCAST_SENT", "player", name, guid, spell)
	if done ~= false then Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spell) end
end

T.case("5.2.0 recorded skin chances: a creature the data has no skins for, skinned 5 times", function()
	local ns, F = Fresh()
	local was = { GetProfessions, GetProfessionInfo, UnitName, UnitGUID, GetNumLootItems, GetLootSlotType, GetLootSlotLink, GetTime }
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Skinning", nil, 80, 150, 0, 0, 393 end
	ns.Gathering.Forget()
	ns.Gathering.Has = function() return true end
	local loot = {}
	UnitName = function(u) return u == "target" and "Ghost Wolf" or nil end
	UnitGUID = function(u) return u == "target" and "Creature-0-1-0-1-77777-0000000001" or nil end
	GetNumLootItems = function() return #loot end
	GetLootSlotType = function() return 1 end
	GetLootSlotLink = function(slot) return "|Hitem:" .. loot[slot] .. ":::|h[x]|h" end
	local now = 100
	GetTime = function() return now end
	local function Skin(items, i)
		loot = items
		Fire("UNIT_SPELLCAST_SENT", "player", "Ghost Wolf", "Skin-" .. i, 8617)
		Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Skin-" .. i, 8617)
		Fire("LOOT_READY")
	end
	for i = 1, 4 do Skin({ 2318, i <= 2 and 783 or 2318 }, i) end
	T.eq(F.SkinLoot(77777).n, 4, "four skins recorded")
	T.eq(ns.Gathering.UnitLoot(77777), nil, "fewer than five: no chances yet")
	Skin({ 2318 }, 5)
	local list = ns.Gathering.UnitLoot(77777)
	T.ok(list and list[1].line == 393 and list[1].recorded == 5, "five: a Skinning line from the recorded skins")
	T.eq(list[1].loot[1], 2318, "most often first")
	T.eq(list[1].loot[2], 100, "in every skin")
	T.eq(list[1].loot[5], 40, "Ruined Leather Scraps: 2 of 5")
	-- Herbalism's cast, a loot after the wait, the switch off: nothing recorded.
	now = 200
	loot = { 2318 }
	Fire("UNIT_SPELLCAST_SENT", "player", "Ghost Wolf", "Skin-6", 8617)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Skin-6", 8617)
	now = 210
	Fire("LOOT_READY")
	T.eq(F.SkinLoot(77777).n, 5, "a loot long after the skinning: not counted")
	Fire("UNIT_SPELLCAST_SENT", "player", "Ghost Wolf", "Herb-1", 2366)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Herb-1", 2366)
	Fire("LOOT_READY")
	T.eq(F.SkinLoot(77777).n, 5, "not a skinning: not counted")
	GetProfessions, GetProfessionInfo, UnitName, UnitGUID, GetNumLootItems, GetLootSlotType, GetLootSlotLink, GetTime =
		was[1], was[2], was[3], was[4], was[5], was[6], was[7], was[8]
end)

T.case("a herb picked: saved where the player stands, under the node's entry", function()
	local _, F = Fresh()
	Gather(2366, "Peacebloom", "Cast-1")
	local spots = F.Spots(ZONE)
	T.ok(spots[1617] and #spots[1617] == 1, "one spot for Peacebloom (1617)")
	T.ok(math.abs(spots[1617][1][1] - 0.4) < 1e-6 and math.abs(spots[1617][1][2] - 0.5) < 1e-6, "at 40, 50")
	T.ok(type(db.finds[ZONE][1617]) == "table", "saved for the account, by entry")
	at = { 0.6, 0.2 }
	Gather(2575, "Copper Vein", "Cast-2")
	T.ok(F.Spots(ZONE)[1731] and #F.Spots(ZONE)[1731] == 1, "a vein mined: Copper Vein (1731)")
	-- Another rank's spell: the same name as Herbalism's.
	at = { 0.1, 0.1 }
	Gather(99999, "Peacebloom", "Cast-3")
	T.eq(#F.Spots(ZONE)[1617], 2, "a cast of the same gather spell's name counts too")
end)

T.case("nothing saved: another spell, another cast, a failed cast, a secret, an instance, the switch off", function()
	local _, F = Fresh()
	Gather(133, "Peacebloom", "Cast-1")
	T.eq(F.Count(), 0, "a Fireball at a herb: nothing")
	Fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "Cast-2", 2366)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-9", 2366)
	T.eq(F.Count(), 0, "another cast's success: nothing")
	Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-2", 2366)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 2366)
	T.eq(F.Count(), 0, "a failed cast: nothing")
	secrets["Peacebloom"] = true
	Gather(2366, "Peacebloom", "Cast-3")
	T.eq(F.Count(), 0, "a secret target: nothing")
	secrets = {}
	secrets[0.4] = true
	Gather(2366, "Peacebloom", "Cast-4")
	T.eq(F.Count(), 0, "a secret position: nothing")
	secrets = {}
	inside = true
	Gather(2366, "Peacebloom", "Cast-5")
	T.eq(F.Count(), 0, "in an instance: nothing")
	inside = false
	settings.recordFinds = false
	Gather(2366, "Peacebloom", "Cast-6")
	T.eq(F.Count(), 0, "Record Gathering Spots off: nothing")
	Fire("UNIT_SPELLCAST_SENT", "party1", "Peacebloom", "Cast-7", 2366)
	settings.recordFinds = true
	Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-7", 2366)
	T.eq(F.Count(), 0, "someone else's cast: nothing")
end)

-- M12, the rest (round 6): a gather before the gathering data could load (in a fight it waits:
-- DataLink.lua's ns.NeedGather) in a cave or a town, whose own map GetBestMapForUnit gives: the spot
-- is saved under the zone that map is in (the game's map types, Enum.UIMapType: Zone 3, Micro 5),
-- where the zone's loop reads it, never under the cave's map.
T.case("M12: gathered before the data loads, in a cave: saved under its zone, not the cave's map", function()
	local ns, F = Fresh()
	for k in pairs(WORLD) do ns[k] = nil end           -- (the gathering data not loaded yet)
	ns.NeedGather = function() return false end        -- (in a fight: it waits)
	local CAVE = 9001
	C_Map.GetBestMapForUnit = function() return CAVE end
	C_Map.GetMapInfo = function(m)
		if m == CAVE then return { mapID = CAVE, mapType = 5, parentMapID = ZONE } end
		if m == ZONE then return { mapID = ZONE, mapType = 3, parentMapID = 13 } end
		return { mapID = m, mapType = 2, parentMapID = 0 }
	end
	T.eq(ns.Gathering.Has(), false, "the data isn't there")
	Gather(2366, "Peacebloom", "Cast-1")
	T.eq(F.Count(), 1, "the spot saved")
	T.ok(db.finds and db.finds[ZONE] ~= nil, "under the zone (1429)")
	T.ok(not (db.finds and db.finds[CAVE]), "not under the cave's own map")
	-- Already a zone: kept as it is.
	C_Map.GetBestMapForUnit = function() return 1436 end
	C_Map.GetMapInfo = function(m) return { mapID = m, mapType = 3, parentMapID = 13 } end
	Gather(2366, "Peacebloom", "Cast-2")
	T.ok(db.finds[1436] ~= nil, "a zone map stays itself")
end)

T.case("the same node twice: one spot; a node the data lacks: kept by name", function()
	local _, F = Fresh()
	Gather(2366, "Peacebloom", "Cast-1")
	at = { 0.401, 0.5015 }
	Gather(2366, "Peacebloom", "Cast-2")
	local _, n = F.Count()
	T.eq(n, 1, "within a few yards: the same spot")
	Gather(2366, "Ghost Bloom", "Cast-3")
	T.ok(type(db.finds[ZONE]["Ghost Bloom"]) == "table", "unknown node: saved by its name")
	T.eq(F.Spots(ZONE)["Ghost Bloom"], nil, "and not drawn until the data knows it")
end)

-- A GatherMate2 as its own methods answer (GatherMate2.lua: GetNodesForZone with ignoreFilter gives
-- pairs over coord -> node id; GetNameForNode the node's name; coord = x*10^10 + y*10^6 at 4 places).
local function FakeGatherMate()
	local nodes = {
		[ZONE] = { ["Herb Gathering"] = { [3500620000] = 401 },
			["Mining"] = { [5000250000] = 201 } },
		[1436] = { ["Herb Gathering"] = { [1000100000] = 401 } },
	}
	local gm = {
		GetNodesForZone = function(_, zone, kind, ignore)
			assert(ignore == true, "every node, its filter ignored")
			return pairs(nodes[zone] and nodes[zone][kind] or {})
		end,
		GetNameForNode = function(_, _, id) return ({ [401] = "Peacebloom", [201] = "Copper Vein" })[id] end,
	}
	local ace = { GetAddon = function(_, name) return name == "GatherMate2" and gm or nil end }
	LibStub = setmetatable({}, { __call = function(_, lib) return lib == "AceAddon-3.0" and ace or nil end })
	return gm
end
local function Drive()
	for _ = 1, 20 do
		for _, o in ipairs(ALL) do
			local fn = o.scripts and o.scripts.OnUpdate
			if fn then fn(o, 0.016) end
		end
	end
end

T.case("GatherMate2: its herb and ore nodes once at login, one zone a frame; again from the button", function()
	FakeGatherMate()
	local _, F = Fresh()
	T.ok(F.GatherMate() ~= nil, "GatherMate2 found through AceAddon")
	InCombatLockdown = function() return false end
	Fire("PLAYER_LOGIN")
	T.eq(F.Importing(), true, "an import runs")
	Drive()
	T.eq(F.Importing(), false, "and ends")
	local here = F.Spots(ZONE)
	T.ok(here[1617] and #here[1617] == 1, "Peacebloom from GatherMate2 in Elwynn")
	T.ok(math.abs(here[1617][1][1] - 0.35) < 1e-6 and math.abs(here[1617][1][2] - 0.62) < 1e-6, "at 35, 62 (its DecodeLoc)")
	T.ok(here[1731] and #here[1731] == 1, "a Copper Vein too")
	T.ok(F.Spots(1436)[1617] ~= nil, "and the other zone")
	T.ok(db.gm2Imported ~= nil, "done once")
	T.ok(PRINTS[#PRINTS]:find("Added 3 herb and ore spots", 1, true) ~= nil, "chat: Added 3 ... from GatherMate2")
	T.eq(F.ImportGatherMate(false), false, "the next login: not again")
	T.eq(F.ImportGatherMate(true), true, "the Import button: again")
	Drive()
	T.eq(PRINTS[#PRINTS], "GatherMate2 has no new herb or ore spots.", "nothing new: said so")
	LibStub = nil
end)

T.case("Professionally Lost's saved finds: brought in once", function()
	local _, F = Fresh()
	ProfLostDB = { finds = { [ZONE] = { n = { ["Copper Vein"] = { 38205988, 31285808 } } } } }
	T.eq(F.ImportProfLost(), 2, "two Copper Vein spots")
	T.ok(F.Spots(ZONE)[1731] and #F.Spots(ZONE)[1731] == 2, "under Copper Vein's entry")
	T.eq(F.ImportProfLost(), 0, "not twice")
	ProfLostDB = nil
end)

T.case("one place under both keys (name from Professionally Lost, entry recorded): one stop, folded once", function()
	local _, F = Fresh()
	db.finds = { [ZONE] = { [1731] = { F.Pack(0.4, 0.5) },
		["Copper Vein"] = { F.Pack(0.401, 0.5), F.Pack(0.7, 0.7) } } }
	local here = F.Spots(ZONE)
	T.eq(here[1731] and #here[1731], 2, "the same place once, the other spot kept")
	T.eq(db.finds[ZONE]["Copper Vein"], nil, "the name's list folded into the entry's")
	T.eq(#db.finds[ZONE][1731], 2, "saved: two spots under the entry")
	T.eq(#F.Spots(ZONE)[1731], 2, "asked again: the same")
	-- A name the data has no node for stays as it is.
	db.finds[ZONE]["Odd Node"] = { F.Pack(0.2, 0.2) }
	F.Spots(ZONE)
	T.ok(db.finds[ZONE]["Odd Node"] ~= nil, "an unknown name is kept")
end)

T.case("Professionally Lost's finds: the account mark only once ProfLostDB was read", function()
	local _, F = Fresh()
	ProfLostDB = nil
	T.eq(F.ImportProfLost(), 0, "no ProfLostDB: nothing")
	T.eq(db.plFindsImported, nil, "and not marked done")
	ProfLostDB = { collect = true }
	T.eq(F.ImportProfLost(), 0, "read, no finds in it")
	T.eq(db.plFindsImported, true, "marked done")
	ProfLostDB = nil
end)

C_Map, C_Spell, IsInInstance, issecretvalue = nil, nil, nil, nil
return T.done()
