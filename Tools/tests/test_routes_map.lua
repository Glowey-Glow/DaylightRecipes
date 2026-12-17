-- Routes research R2 (2026-12-16, REPORT B11/B12/B13; owner answer 4): the world map pins a recorded
-- herb or ore spot ONLY when this character can gather it now: its node's skill line is one the game
-- lists now AND the skill reaches the node (no gray "unknown" pins, no red "not yet" pins; pins come as
-- the skill rises). Spots are account-wide (Store.Slot("finds", true): every alt's casts, GatherMate2
-- and Professionally Lost imports), so the filter is at drawing, on the real files and gathering data.
-- The kept loop (GatherLoop's Loop.Kept, drawn in a fight and by GatherLayer for other zones) goes
-- with the skills it was solved for. The game's list here has positional nil holes (7 slots), as
-- Forever's own code reads it (Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4).
-- Research tests moved in: test_r2_mapkinds R2a-d, test_state_r2 (3), test_rc_r2_pins (2).
-- luacheck: globals ADDON_ROOT C_Map C_Spell C_Item GetProfessions GetProfessionInfo WorldMapFrame
-- luacheck: globals MapCanvasDataProviderMixin CreateFromMixins InCombatLockdown GameTooltip IsInInstance
-- luacheck: globals issecretvalue EVENTS OpenMapAPI
-- luacheck: read globals T Fire UIParent
-- luacheck: globals NewObj
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local DATA = {}
load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", DATA)
local WESTFALL = 1436
local PEACEBLOOM, BRIARTHORN, COPPER, LIFEROOT = 1618, 1621, 1731, 2041   -- (need 1, 70, 1, 150: Gather.lua)

-- The game's list: slot -> { name, line, rank }; GetProfessions answers 7 slots with nil holes, each a
-- spell-tab index (40 + slot), never the slot itself.
local slots = {}
local SLOT = { [182] = 1, [186] = 2, [393] = 2, [185] = 5, [356] = 4 }
local NAME = { [182] = "Herbalism", [186] = "Mining", [393] = "Skinning", [185] = "Cooking", [356] = "Fishing" }
local function Has(list)
	slots = {}
	for _, p in ipairs(list) do
		local slot = SLOT[p[1]]
		if slots[slot] then slot = slot == 1 and 2 or 1 end
		slots[slot] = { NAME[p[1]], p[1], p[2] }
	end
end
GetProfessions = function()
	local s = {}
	for i = 1, 7 do s[i] = slots[i] and (40 + i) or nil end
	return s[1], s[2], s[3], s[4], s[5], s[6], s[7]
end
GetProfessionInfo = function(index)
	local p = type(index) == "number" and slots[index - 40]
	if p then return p[1], "icon", p[3], 300, 0, 0, p[2] end
end
InCombatLockdown = function() return false end
IsInInstance = function() return false end
issecretvalue = function() return false end
C_Item = { GetItemIconByID = function(id) return 900000 + id end }
C_Spell = { GetSpellName = function(id)
	return ({ [2366] = "Herbalism", [2575] = "Mining", [1235230] = "Mining", [1312650] = "Cultivation" })[id]
end }
GameTooltip = { SetOwner = function(self, o) self.owner = o end, AddLine = function() end,
	Show = function() end, Hide = function(self) self.owner = nil end,
	IsOwned = function(self, o) return self.owner == o end }

local function FakeMap(mapID)
	local canvas = NewObj("Frame", nil, UIParent)
	canvas.w, canvas.h = 1002, 668
	local map = { mapID = mapID, scale = 1, providers = {} }
	function map.GetCanvas() return canvas end
	function map.GetMapID(self) return self.mapID end
	function map.GetCanvasScale(self) return self.scale end
	function map.GetPinFrameLevelsManager() return { GetValidFrameLevel = function() return 2000 end } end
	local box = NewObj("Frame", nil, UIParent)
	function map.GetCanvasContainer() return box end
	function map.AddDataProvider(self, p)
		self.providers[#self.providers + 1] = p
		p:OnAdded(self)
	end
	MapCanvasDataProviderMixin = { OnAdded = function(self, m) self.owningMap = m end }
	CreateFromMixins = function(base)
		local t = {}
		for k, v in pairs(base) do t[k] = v end
		return t
	end
	WorldMapFrame = map
	return map, canvas
end

local settings, db
local function Fresh(finds)
	settings = { mapLoop = true, recordFinds = true, mapFinds = true, mapDraw = true, mapGrind = false,
		mapVendors = true, mapButton = true, zoneVendors = true }
	db = { finds = { [WESTFALL] = finds } }
	local ns = { ok = true }
	for k, v in pairs(DATA) do ns[k] = v end
	ns.Get = function(k) return settings[k] end
	ns.Set = function(k, v) settings[k] = v return true end
	ns.Faction = function() return "A" end
	ns.Print = function() end
	ns.Gold = function(t) return t end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.API = { Accent = function() return 0.2, 0.6, 1 end }
	ns.Items = { Name = function(_, fallback) return fallback end, Want = function() end }
	ns.BagMarks = { Needs = function() return {} end }
	ns.GatherTips = { Color = function(d)
		return ({ [0] = { 1, 0.25, 0.25 }, { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } })[d]
	end }
	ns.Store = { DB = function() return db end, Slot = function(key)
		db[key] = type(db[key]) == "table" and db[key] or {}
		return db[key]
	end }
	C_Map = { GetBestMapForUnit = function() return WESTFALL end, GetMapInfo = function() return { parentMapID = 0 } end,
		GetPlayerMapPosition = function() return { GetXY = function() return 0.3, 0.3 end } end }
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do EVENTS[e] = nil end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherFinds.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherMap.lua", ns)
	return ns
end

-- The account's spots in Westfall: Peacebloom, Briarthorn, a Copper Vein, a Liferoot.
local function Spots(ns)
	local P = ns and ns.GatherFinds and ns.GatherFinds.Pack or function(x, y) return math.floor(x * 10000) * 10000 + math.floor(y * 10000) end
	return { [PEACEBLOOM] = { P(0.20, 0.20) }, [BRIARTHORN] = { P(0.40, 0.40) }, [COPPER] = { P(0.60, 0.60) },
		[LIFEROOT] = { P(0.80, 0.30) } }
end

-- The pinned nodes' names, from the drawn pins, sorted: "Briarthorn,Peacebloom".
local function Drawn(ns, map)
	map.providers[1]:RefreshAllData(true)
	local out = {}
	local _, _, n = ns.GatherMap.Drawn()
	for i = 1, n or 0 do
		local p = ns.GatherMap.Pin(i)
		for _, m in ipairs(p.members or { p }) do out[#out + 1] = tostring(m.name or p.name) end
	end
	table.sort(out)
	return table.concat(out, ",")
end
-- SpotList's own answer (GatherMap's and GatherLayer's one source), names sorted.
local function Listed(ns)
	local out = {}
	for _, s in ipairs(ns.GatherMap.SpotList(WESTFALL)) do out[#out + 1] = tostring(s.look.name) end
	table.sort(out)
	return table.concat(out, ",")
end
local function Done() WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil end
local function World(list)
	Has(list)
	local ns = Fresh({})
	db.finds[WESTFALL] = Spots(ns)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	return ns, map
end

-- ---- the harness itself -------------------------------------------------------------------------

T.case("harness: GetProfessions answers 7 slots with nil holes; G.Skills reads past them", function()
	Has({ { 185, 40 }, { 356, 30 } })
	T.eq(select("#", GetProfessions()), 7, "seven slots")
	T.eq((GetProfessions()), nil, "slot 1 (no first primary) is a hole")
	local ns = World({ { 185, 40 }, { 356, 30 } })
	T.eq(ns.Gathering.Skills()[356], 30, "Fishing in slot 4 read past the holes")
	Done()
end)

-- ---- B11/B12: pins only of skills the character has now (owner answer 4) ---------------------------

T.case("R2a herbalist without Mining: no ore pin", function()
	local ns, map = World({ { 182, 75 } })
	local names = Drawn(ns, map)
	T.ok(names:find("Peacebloom", 1, true), "the Peacebloom spot is pinned: " .. names)
	T.ok(not names:find("Copper", 1, true), "no Copper Vein pin without Mining: " .. names)
	Done()
end)

T.case("Mining-only character: no herb pins", function()
	local ns, map = World({ { 186, 50 } })
	T.eq(Drawn(ns, map), "Copper Vein", "only the ore spot")
	Done()
end)

T.case("Skinning and Cooking only (the owner's Tavra): no herb or ore pins", function()
	local ns, map = World({ { 393, 33 }, { 185, 5 } })
	T.eq(Drawn(ns, map), "", "no recorded-spot pins")
	T.eq(Listed(ns), "", "SpotList (the UnrealWorld layer's too) lists none")
	Done()
end)

T.case("R2b Mining unlearned: after SKILL_LINES_CHANGED the ore pin goes", function()
	local ns, map = World({ { 182, 75 }, { 186, 75 } })
	T.ok(Drawn(ns, map):find("Copper", 1, true), "with Mining: the ore pin")
	Has({ { 182, 75 } })
	Fire("SKILL_LINES_CHANGED")
	T.eq(ns.Gathering.Skills()[186], nil, "G.Skills no longer lists Mining")
	T.ok(not Drawn(ns, map):find("Copper", 1, true), "Mining unlearned: no Copper Vein pin")
	Done()
end)

T.case("R2c neither skill: no loop and no pins", function()
	local ns, map = World({})
	local names = Drawn(ns, map)
	local _, dots, n = ns.GatherMap.Drawn()
	T.eq(dots, 0, "no loop dots")
	T.eq(n, 0, "no recorded-spot pins: " .. names)
	Done()
end)

T.case("owner answer 4: a node the skill doesn't reach yet is not pinned; it comes as the skill rises", function()
	local ns, map = World({ { 182, 30 } })
	T.eq(Drawn(ns, map), "Peacebloom", "Herbalism 30: Peacebloom (1) only, not Briarthorn (70) or Liferoot (150)")
	Has({ { 182, 70 } })
	Fire("SKILL_LINES_CHANGED")
	T.eq(Drawn(ns, map), "Briarthorn,Peacebloom", "Herbalism 70: Briarthorn now pinned")
	Has({ { 182, 150 } })
	Fire("SKILL_LINES_CHANGED")
	T.eq(Drawn(ns, map), "Briarthorn,Liferoot,Peacebloom", "Herbalism 150: Liferoot too")
	Done()
end)

T.case("no gray pins: every pin listed has a gathering color at the skill now", function()
	local ns = World({ { 182, 75 }, { 186, 1 } })
	for _, s in ipairs(ns.GatherMap.SpotList(WESTFALL)) do
		T.ok(type(s.look.diff) == "number" and s.look.diff > 0, s.look.name .. ": a color, not gray or red (" .. tostring(s.look.diff) .. ")")
	end
	Done()
end)

T.case("a spot saved by name only: pinned only when the name is a node of a skill known now", function()
	Has({ { 186, 75 } })
	local ns = Fresh({})
	db.finds[WESTFALL] = { ["Peacebloom"] = { ns.GatherFinds.Pack(0.2, 0.2) }, ["Copper Vein"] = { ns.GatherFinds.Pack(0.6, 0.6) },
		["Something Unknown"] = { ns.GatherFinds.Pack(0.5, 0.5) } }
	FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	T.eq(Listed(ns), "Copper Vein", "a miner: the ore name only, never the herb or an unknown name")
	Done()
end)

-- ---- B13: the kept loop goes with the skills it was solved for ------------------------------------

T.case("R2d Loop.Kept after unlearning both: no loop", function()
	local ns = World({ { 182, 75 }, { 186, 75 } })
	local res = ns.GatherLoop.For(WESTFALL)
	T.ok(res and res.loop and #res.loop >= 2, "with both: a loop is solved and kept")
	Has({})
	Fire("SKILL_LINES_CHANGED")
	T.eq(ns.GatherLoop.For(WESTFALL), nil, "Loop.For: nil without either skill")
	T.eq(ns.GatherLoop.Kept(WESTFALL), nil, "Loop.Kept gives no loop either")
	Done()
end)

T.case("Loop.Kept after Mining alone is unlearned: the herb-and-ore loop isn't served", function()
	-- (No map up: nothing solves on the event, only what is kept is read: a fight, another zone's loop
	-- on UnrealWorld's layer, the cast event.)
	Has({ { 182, 75 }, { 186, 75 } })
	local ns = Fresh({})
	db.finds[WESTFALL] = Spots(ns)
	Fire("PLAYER_LOGIN")
	local both = ns.GatherLoop.For(WESTFALL)
	T.ok(both, "a loop with both")
	Has({ { 182, 75 } })
	Fire("SKILL_LINES_CHANGED")
	T.eq(ns.GatherLoop.Kept(WESTFALL), nil, "the kept loop with ore stops is not served to a herbalist")
	local again = ns.GatherLoop.For(WESTFALL)
	T.ok(again ~= nil and again ~= both, "solved again for Herbalism alone")
	T.eq(ns.GatherLoop.Kept(WESTFALL), again, "and that one is kept")
	Has({ { 182, 76 } })
	Fire("SKILL_LINES_CHANGED")
	T.eq(ns.GatherLoop.Kept(WESTFALL), again, "a skill-up keeps it (drawn until solved again)")
	Done()
end)

T.case("works (v5.6.1 too): the loop's points are only the known skill's nodes", function()
	local ns = World({ { 182, 75 } })
	local pts = ns.GatherLoop.Points(WESTFALL)
	local bad = 0
	for _, p in ipairs(pts) do if ns.GatherNodes[p.entry][3] ~= 182 then bad = bad + 1 end end
	T.ok(#pts > 0, "points (" .. #pts .. ")")
	T.eq(bad, 0, "points on a non-Herbalism node")
	Done()
end)

T.case("works (v5.6.1 too): a route need for Copper Ore gives a herbalist no ore loop point", function()
	local ns = World({ { 182, 75 } })
	local pts = ns.GatherLoop.Points(WESTFALL, { [2770] = true })
	local ore = 0
	for _, p in ipairs(pts) do if ns.GatherNodes[p.entry][3] == 186 then ore = ore + 1 end end
	T.eq(ore, 0, "needed ore, no Mining: no ore point")
	Done()
end)

-- ---- the matrix (REPORT B18): every profession set, no pin of a line it lacks or a node it can't reach ---

T.case("matrix: no pin of a skill line the set lacks, none the skill can't reach", function()
	local sets = { {}, { { 356, 50 } }, { { 182, 75 } }, { { 186, 75 } }, { { 182, 75 }, { 186, 75 } }, { { 393, 100 } } }
	for _, set in ipairs(sets) do
		local ns = World(set)
		local have = ns.Gathering.Skills()
		for _, s in ipairs(ns.GatherMap.SpotList(WESTFALL)) do
			local node = ns.GatherNodes[s.look.key]
			local line, need = node and node[3], node and node[1]
			T.ok(line and have[line], ("%s pinned with line %s not known"):format(tostring(s.look.name), tostring(line)))
			T.ok(type(need) ~= "number" or have[line] >= need, ("%s pinned under its skill %s"):format(tostring(s.look.name), tostring(need)))
		end
		Done()
	end
end)

C_Map, C_Spell, C_Item, GetProfessions, GetProfessionInfo, InCombatLockdown, GameTooltip = nil, nil, nil, nil, nil, nil, nil
IsInInstance, issecretvalue = nil, nil
return T.done()
