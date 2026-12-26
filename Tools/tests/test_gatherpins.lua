-- Recorded gathering spots as pins on the world map (GatherFinds.lua F.All, GatherMap.lua's pins), on
-- the real files and the real gathering data, with the owner's own saved spots (2026-12-08,
-- DaylightRecipes.lua of the account, character in Westfall): finds[1436] = { [1621] = { 53325078 },
-- [1618] = { 50886143 } }. Before: they were saved (Briarthorn and Peacebloom, 4 yards from the data's
-- own spawns) but only joined the loop's 200-330 points, so nothing on the map showed them. Now: a
-- pin each, the herb's icon, edged in its gathering color at the skill now, the name on hover, clicks
-- left to the map; a spot saved while the map shows is pinned at once; the switch hides them; a zone
-- the data lacks still shows its spots. Recording: Cultivation counts, a corpse's Mining doesn't.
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

local herb = 75
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Herbalism", "icon", herb, 150, 0, 0, 182 end end
InCombatLockdown = function() return false end
IsInInstance = function() return false end
issecretvalue = function() return false end
C_Item = { GetItemIconByID = function(id) return 900000 + id end }
C_Spell = { GetSpellName = function(id)
	return ({ [2366] = "Herbalism", [2575] = "Mining", [1235230] = "Mining", [1312650] = "Cultivation" })[id]
end }
local tipLines = {}
GameTooltip = { SetOwner = function(self, o) self.owner = o tipLines = {} end,
	AddLine = function(_, text, r, g, b) tipLines[#tipLines + 1] = { text, r, g, b } end,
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

local settings, db, at
local function Fresh()
	settings = { mapLoop = true, recordFinds = true, mapFinds = true, mapDraw = true, mapGrind = true,
		mapVendors = true, mapButton = true, zoneVendors = true }
	-- (The owner's saved spots, as the file has them.)
	db = { finds = { [WESTFALL] = { [1621] = { 53325078 }, [1618] = { 50886143 } } } }
	at = { 0.3, 0.3 }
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
	-- (GatherTips.Color's fallbacks: orange, yellow, green, gray; red not yet.)
	ns.GatherTips = { Color = function(d)
		return ({ [0] = { 1, 0.25, 0.25 }, { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } })[d]
	end }
	ns.Store = { DB = function() return db end, Slot = function(key)
		db[key] = type(db[key]) == "table" and db[key] or {}
		return db[key]
	end }
	C_Map = { GetBestMapForUnit = function() return WESTFALL end, GetMapInfo = function() return { parentMapID = 0 } end,
		GetPlayerMapPosition = function() return { GetXY = function() return at[1], at[2] end } end }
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

local function Pins(ns)
	local out = {}
	local _, _, n = ns.GatherMap.Drawn()
	for i = 1, n or 0 do out[#out + 1] = ns.GatherMap.Pin(i) end
	return out
end
local function ByName(list, name)
	for _, p in ipairs(list) do if p.name == name then return p end end
end

T.case("the owner's two Westfall spots: a pin each, on the zone the map shows", function()
	herb = 75
	local ns = Fresh()
	local map, canvas = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local pins = Pins(ns)
	T.eq(#pins, 2, "two pins")
	local briar, peace = ByName(pins, "Briarthorn"), ByName(pins, "Peacebloom")
	T.ok(briar and peace, "Briarthorn (1621) and Peacebloom (1618)")
	T.ok(briar and briar:IsVisible(), "shown over the map")
	local pt = briar and briar.points[1]
	T.ok(pt and math.abs(pt[4] - 0.5332 * canvas.w) < 1e-6 and math.abs(pt[5] + 0.5078 * canvas.h) < 1e-6,
		"Briarthorn at 53.3, 50.8 in canvas units")
	-- The herb's own icon (Briarthorn's item 2450), edged in its color at Herbalism 75.
	T.eq(briar and briar.icon.file, 900000 + 2450, "Briarthorn's icon")
	local orange, green = ns.GatherTips.Color(1), ns.GatherTips.Color(3)
	T.ok(briar and briar.edge.color[1] == orange[1] and briar.edge.color[2] == orange[2], "Briarthorn at 75: orange edge")
	T.ok(peace and peace.edge.color[1] == green[1] and peace.edge.color[2] == green[2], "Peacebloom at 75: green edge")
	-- Hover: its name, skill and what it is; clicks left to the map.
	briar.scripts.OnEnter(briar)
	T.eq(tipLines[1] and tipLines[1][1], "Briarthorn", "hover: the name")
	T.eq(tipLines[2] and tipLines[2][1], "Skill 70", "its skill")
	T.eq(tipLines[3] and tipLines[3][1], "Recorded Spot", "a recorded spot")
	briar.scripts.OnLeave(briar)
	T.eq(GameTooltip.owner, nil, "leaving hides it")
	-- Another zone: no pins there.
	map.mapID = 1429
	map.providers[1]:OnMapChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 0, "Elwynn: none saved, no pins")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("pins with the loop off, gone with their own switch, back with it", function()
	herb = 75
	local ns = Fresh()
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	settings.mapLoop = false
	map.providers[1]:RefreshAllData(true)
	local lines, _, pins = ns.GatherMap.Drawn()
	T.eq(lines, 0, "loop off: no loop")
	T.eq(pins, 2, "the pins still")
	settings.mapFinds = false
	ns.GatherMap.Refresh()
	T.eq(select(3, ns.GatherMap.Drawn()), 0, "Recorded Spots on Map off: none")
	settings.mapFinds = true
	ns.GatherMap.Refresh()
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "on again: back")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("a herb picked while the map shows: pinned at once; the zoom keeps the size on screen", function()
	herb = 75
	local ns = Fresh()
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "two before")
	at = { 0.45, 0.4 }
	Fire("UNIT_SPELLCAST_SENT", "player", "Briarthorn", "Cast-1", 2366)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2366)
	T.eq(select(3, ns.GatherMap.Drawn()), 3, "three after, no reopening of the map")
	T.eq(#db.finds[WESTFALL][1621], 2, "saved under Briarthorn's entry")
	-- (2026-12-09, M6: the size follows the ground, not a fixed 14 px: the zoom cases below.)
	map.scale = 1.5
	map.providers[1]:OnCanvasScaleChanged()
	T.ok(math.abs(ns.GatherMap.Pin(1).w * 1.5 - 35 / (3500 / (1002 * 1.5))) < 1e-6, "zoomed in: the pin grows on screen")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- (Was, to 5.6.1: a question-mark pin by its saved name. Routes research B11, owner answer 4 of
-- 2026-12-16: a pin only for what the character can gather now, and a node the data doesn't know has no
-- skill to check: not pinned, kept in the save.)
T.case("a spot the data has no node for, in a zone the data lacks: kept, not pinned", function()
	local ns = Fresh()
	db.finds[4242] = { ["Ghost Bloom"] = { ns.GatherFinds.Pack(0.5, 0.5) } }
	local map = FakeMap(4242)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 0, "no pin")
	T.ok(db.finds[4242]["Ghost Bloom"] ~= nil, "the spot stays saved")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("recording: Cultivation counts; Mining a corpse (same name as the vein spell) doesn't", function()
	local ns = Fresh()
	db.finds = {}
	Fire("UNIT_SPELLCAST_SENT", "player", "Briarthorn", "Cast-1", 1312650)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1312650)
	T.ok(db.finds[WESTFALL] and db.finds[WESTFALL][1621], "Cultivation: Briarthorn saved")
	at = { 0.6, 0.6 }
	Fire("UNIT_SPELLCAST_SENT", "player", "Rock Elemental", "Cast-2", 1235230)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1235230)
	T.eq(db.finds[WESTFALL]["Rock Elemental"], nil, "a corpse's Mining: nothing")
	local _, n = ns.GatherFinds.Count()
	T.eq(n, 1, "one spot in all")
end)


-- 2026-12-09 (owner item 5, M5): every map layer has a switch, and Draw on Maps hides them all.
local function Layers(ns)
	-- (A grind spot and a pattern vendor on Westfall, stood in for: their own code is tested elsewhere.)
	ns.GatherLoop.GrindSpots = function() return { { x = 0.4, y = 0.4, value = 1, spawns = 5, need = 1 } } end
	ns.RouteExtras = { PatternsIn = function() return { { name = "Vendor", spells = { 1 }, npc = 1,
		place = { mapID = WESTFALL, x = 60, y = 60 } } } end }
	ns.Where = { ZoneOf = function(m) return m end, PlaceOn = function(_, m) return { mapID = m, x = 60, y = 60 } end }
	ns.Plural = function(_, one) return one end
end
local function Kinds(ns)
	local k = { spot = 0, grind = 0, vendor = 0 }
	for _, p in ipairs(Pins(ns)) do
		if p.name == "Grind Spot" then k.grind = k.grind + 1
		elseif p.name == "Vendor" then k.vendor = k.vendor + 1
		else k.spot = k.spot + 1 end
	end
	return k
end

T.case("Map switches: Draw on Maps off hides loop, pins, grind, vendors and the button", function()
	herb = 75
	local ns = Fresh()
	Layers(ns)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local k = Kinds(ns)
	T.ok(k.spot == 2 and k.grind == 1 and k.vendor == 1, "all on: spots, a grind pin and a vendor pin")
	T.ok(ns.GatherMap.Button() and ns.GatherMap.Button():IsShown(), "the loop button shows")
	settings.mapDraw = false
	ns.GatherMap.Refresh()
	local l, d, p = ns.GatherMap.Drawn()
	T.ok(l == 0 and d == 0 and p == 0, "Draw on Maps off: 0 lines, 0 dots, 0 pins")
	T.ok(not ns.GatherMap.Button():IsShown(), "and the button hidden")
	settings.mapDraw = true
	ns.GatherMap.Refresh()
	T.eq(select(3, ns.GatherMap.Drawn()), 4, "on again: all back")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("Map switches: each layer on its own", function()
	herb = 75
	local ns = Fresh()
	Layers(ns)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	settings.mapGrind = false
	ns.GatherMap.Refresh()
	local k = Kinds(ns)
	T.ok(k.grind == 0 and k.vendor == 1 and k.spot == 2, "Skinning Grind Spots off: no grind pin, the rest stay")
	T.ok(select(1, ns.GatherMap.Drawn()) > 0, "the loop still drawn")
	settings.mapGrind, settings.zoneVendors = true, false
	ns.GatherMap.Refresh()
	T.eq(Kinds(ns).vendor, 1, "Pattern Vendor Alerts off: the vendor pin stays (chat line only)")
	settings.mapVendors = false
	ns.GatherMap.Refresh()
	T.eq(Kinds(ns).vendor, 0, "Pattern Vendor Pins off: none")
	settings.mapButton = false
	ns.GatherMap.Refresh()
	T.ok(not ns.GatherMap.Button():IsShown(), "Loop Button off: hidden")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("Map switches: one-time migration keeps an old Off off", function()
	local ns = Fresh()
	settings.mapLoop, settings.zoneVendors = false, false
	ns.Set = function(k, v) settings[k] = v return true end
	ns.Store.Char = function() return db end
	T.ok(ns.GatherMap.Migrate(), "runs the first time")
	T.ok(settings.mapGrind == false and settings.mapVendors == false, "Gathering Loop was off: grind off; alerts off: vendor pins off")
	settings.mapGrind = true
	T.ok(not ns.GatherMap.Migrate() and settings.mapGrind == true, "never again: a later On stays On")
end)

-- Round 2 (M5): the switches live in the Daylight UI profile, which characters share. The mark was
-- per character (Store.Slot), so an alt's first login ran it again and turned a switch the player had
-- turned back on off again. The mark now sits in the same profile as the switches.
T.case("Map switches: an alt on the same profile keeps a switch turned back on", function()
	local ns = Fresh()
	settings.mapLoop, settings.zoneVendors = false, false
	local charA, charB = {}, {}
	local cur = charA
	ns.Store.Char = function() return cur end
	ns.Store.Slot = function(key) cur[key] = type(cur[key]) == "table" and cur[key] or {} return cur[key] end
	T.ok(ns.GatherMap.Migrate(), "the first character: migrated")
	T.eq(settings.mapGrind, false, "Skinning Grind Spots off (Gathering Loop was off)")
	settings.mapGrind, settings.mapVendors = true, true   -- turned back on in Settings
	cur = charB                                           -- an alt on the same profile logs in
	T.ok(not ns.GatherMap.Migrate(), "the alt: nothing to migrate")
	T.ok(settings.mapGrind == true and settings.mapVendors == true, "both stay on")
	-- A profile that never ran it (its own switches): migrates once.
	settings = { mapLoop = false, zoneVendors = true, mapGrind = true, mapVendors = true }
	T.ok(ns.GatherMap.Migrate() and settings.mapGrind == false and settings.mapVendors == true, "another profile: migrated once")
	-- Nothing written (no settings API): not marked done, tried again next login.
	settings = { mapLoop = false }
	ns.Set = function() return false end
	T.ok(not ns.GatherMap.Migrate() and settings.mapSwitches == nil, "a refused write: not marked")
end)

-- Round 2 (M1): closing the map calls each provider's OnHide only (Blizzard_MapCanvas.lua:130-141 on
-- the forever branch; RemoveAllData only from RemoveDataProvider, :197). Before, only RemoveAllData
-- and OnMapChanged cancelled the ground job, so it went on after the map closed.
T.case("M1: closing the map (provider OnHide only, as Forever does) stops the ground job", function()
	herb = 75
	local ns = Fresh()
	load("GatherTerrain.lua", ns)
	local map = FakeMap(WESTFALL)
	MapCanvasDataProviderMixin.OnHide = function() end
	Fire("PLAYER_LOGIN")
	local res = ns.GatherLoop.For(WESTFALL)
	T.ok(res and res.loop and #res.loop > 2, "a Westfall loop")
	res.path = nil
	T.ok(ns.GatherTerrain.Want(WESTFALL, res, function() end) and ns.GatherTerrain.Busy(), "the job runs")
	map.providers[1]:OnHide()
	T.ok(not ns.GatherTerrain.Busy(), "the map closed: the job stopped")
	T.ok(not ns.GatherTerrain.Driver():IsShown(), "its frame hidden (no OnUpdate left)")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- Round 2 (M6): a controller's zoom (MapCanvas_ScrollContainerMixin.lua:327-335) sets the target to
-- the scale it reaches each frame, so IsZoomingIn/Out say no and every frame of a held stick regrouped
-- all pins. Now: sizes only while IsGamepadZooming (:1057); one regroup the frame the stick is let go,
-- from an OnUpdate that runs only while it is held.
T.case("M6: a controller zoom regroups once, when the stick is let go", function()
	herb = 75
	local ns = Fresh()
	local dx = 20 / 3500
	db.finds[WESTFALL] = { [1621] = { ns.GatherFinds.Pack(0.5, 0.5) }, [1618] = { ns.GatherFinds.Pack(0.5 + dx, 0.5) } }
	local map = FakeMap(WESTFALL)
	local pad = 0
	map.IsZoomingIn = function() return false end
	map.IsZoomingOut = function() return false end
	map.ScrollContainer = { IsGamepadZooming = function() return pad ~= 0 end }
	Fire("PLAYER_LOGIN")
	map.scale = 0.7
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "zoomed out: one pin")
	local M = ns.GatherMap
	local draws = 0
	local real = M.Group
	M.Group = function(...) draws = draws + 1 return real(...) end
	pad = 1
	for f = 1, 30 do
		map.scale = 0.7 + f * 0.08
		map.providers[1]:OnCanvasScaleChanged()
	end
	T.eq(draws, 0, "30 frames of a held stick: no regroup")
	T.ok(M.Settling(), "waiting for the stick to be let go")
	local watcher = M.SettleFrame()
	-- (The stick still held: the watcher's frame runs and does nothing.)
	pad = 1
	if watcher then watcher.scripts.OnUpdate(watcher, 0.016) end
	T.eq(draws, 0, "still held: no regroup")
	pad = 0
	if watcher then watcher.scripts.OnUpdate(watcher, 0.016) end
	T.ok(watcher ~= nil, "the settle frame found")
	T.eq(draws, 1, "let go: one regroup")
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "zoomed in: two pins")
	T.ok(not M.Settling(), "its OnUpdate ended")
	M.Group = real
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- 2026-12-09 (M12): a vendor whose nearest spawn is in another zone still gets its pin on this map;
-- the zone the player is in is not latched before the gathering data is there.
T.case("M12: a vendor with spawns in two zones: its pin on the far zone's map", function()
	herb = 75
	local ns = Fresh()
	ns.Npcs = { [5] = { "Two-Zone Vendor", nil, { "Westfall", WESTFALL, 30, 40 }, { "Elwynn Forest", 1429, 50, 60 } } }
	C_Map.GetMapInfo = function(m) return { name = m == 1429 and "Elwynn Forest" or "Westfall", parentMapID = 0 } end
	load("Where.lua", ns)
	-- (RouteExtras.PatternsIn's entry: the place Where.Npc picked, nearest the player, in Westfall.)
	ns.RouteExtras = { PatternsIn = function() return { { npc = 5, name = "Two-Zone Vendor", spells = { 1 },
		place = { mapID = WESTFALL, x = 30, y = 40 } } } end }
	local map = FakeMap(1429)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local pin
	for _, p in ipairs(Pins(ns)) do if p.name == "Two-Zone Vendor" then pin = p end end
	T.ok(pin ~= nil, "Elwynn's map: the vendor's pin")
	local pt = pin and pin.points[1]
	T.ok(pt and math.abs(pt[4] - 0.5 * 1002) < 1e-6 and math.abs(pt[5] + 0.6 * 668) < 1e-6, "on its Elwynn spawn, 50, 60")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("M12: G.Here before the gathering data: nil, not latched; after it: the zone", function()
	local ns = Fresh()
	local zones, loot = ns.GatherZones, ns.GatherLoot
	ns.GatherZones, ns.GatherLoot = nil, nil
	T.eq(ns.Gathering.Here(), nil, "no data yet: no zone")
	ns.GatherZones, ns.GatherLoot = zones, loot
	T.eq(ns.Gathering.Here(), WESTFALL, "the data came: the same session finds Westfall")
end)

-- 2026-12-09 (owner item 6, M6): round pins sized by the ground they cover, close ones merged once the
-- zoom settles, a merged pin's tooltip listing each node with its count (D11).
T.case("M6: a pin is a disc with its icon masked round (clamped to black)", function()
	herb = 75
	local ns = Fresh()
	local masks = {}
	-- (The stand-in keeps a texture's file only: here every new region also keeps its wrap modes and
	-- the mask a texture is given.)
	local newObj = NewObj
	NewObj = function(...)
		local o = newObj(...)
		rawset(o, "SetTexture", function(self, file, wh, wv) rawset(self, "file", file) rawset(self, "wrap", { wh, wv }) end)
		rawset(o, "AddMaskTexture", function(self, m) masks[self] = m end)
		return o
	end
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local pin = ns.GatherMap.Pin(1)
	T.eq(pin.edge.file, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "the edge is the disc, not WHITE8X8")
	local mask = masks[pin.icon]
	T.ok(mask and mask.file == "Interface\\CharacterFrame\\TempPortraitAlphaMask", "the icon has a round mask")
	T.ok(mask and mask.wrap[1] == "CLAMPTOBLACKADDITIVE" and mask.wrap[2] == "CLAMPTOBLACKADDITIVE", "clamped to black: no bleed")
	T.ok(pin.icon.w < pin.w, "the icon inside the disc, a colored ring round it")
	NewObj = newObj
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("M6: size = 35 yards on screen, 9 to 20 px, times the map's pin scale", function()
	herb = 75
	local ns = Fresh()
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local M = ns.GatherMap
	-- Westfall 3500 yd across a 1002-unit canvas.
	local function px(scale) map.scale = scale map.providers[1]:OnCanvasScaleChanged() return M.Pin(1).w * scale end
	T.ok(math.abs(px(1) - 35 * 1002 / 3500) < 1e-6, ("canvas scale 1: %.2f px"):format(px(1)))
	T.eq(px(0.7), 9, "windowed, zoomed out: 9 px (the floor)")
	T.ok(math.abs(px(1.5) - 35 * 1002 * 1.5 / 3500) < 1e-6, "zoomed in: 15 px")
	T.eq(px(3), 20, "maximized at full zoom: 20 px (the ceiling)")
	map.GetGlobalPinScale = function() return 1.25 end
	T.eq(px(3), 25, "the map's own pin scale applies")
	map.GetGlobalPinScale = nil
	-- Another canvas width (the same map's art drawn larger): yards per pixel follow it.
	map.GetCanvas().w = 2004
	T.ok(math.abs(px(1) - 20) < 1e-6, "a canvas twice as wide: 20 px at scale 1")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("M6: two spots 20 yards apart merge zoomed out, split zoomed in; regroup only once the zoom settles", function()
	herb = 75
	local ns = Fresh()
	local dx = 20 / 3500
	db.finds[WESTFALL] = { [1621] = { ns.GatherFinds.Pack(0.5, 0.5) }, [1618] = { ns.GatherFinds.Pack(0.5 + dx, 0.5) } }
	local map = FakeMap(WESTFALL)
	local zooming = false
	map.IsZoomingIn = function() return zooming end
	Fire("PLAYER_LOGIN")
	map.scale = 0.7
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "zoomed out: one pin")
	local pin = ns.GatherMap.Pin(1)
	pin.scripts.OnEnter(pin)
	local words = {}
	for _, l in ipairs(tipLines) do words[#words + 1] = l[1] end
	T.ok(words[1] == "Briarthorn" and words[2] == "Briarthorn (1)" and words[3] == "Peacebloom (1)" and words[4] == "Recorded Spots",
		"its tooltip: each node with its count (" .. table.concat(words, " / ") .. ")")
	pin.scripts.OnLeave(pin)
	zooming = true
	map.scale = 3
	map.providers[1]:OnCanvasScaleChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "mid-zoom: sizes only, no regroup")
	T.eq(ns.GatherMap.Pin(1).w * 3, 20, "but the size already follows")
	zooming = false
	map.providers[1]:OnCanvasScaleChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "settled at full zoom: two pins")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("M6: vendor and grind pins never merge, and sit over the spots' pins", function()
	herb = 75
	local ns = Fresh()
	Layers(ns)
	ns.GatherLoop.GrindSpots = function() return { { x = 0.5, y = 0.5, value = 1, spawns = 5, need = 1 },
		{ x = 0.5005, y = 0.5, value = 1, spawns = 5, need = 1 } } end
	db.finds[WESTFALL] = { [1621] = { ns.GatherFinds.Pack(0.5, 0.5) } }
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.scale = 0.7
	map.providers[1]:RefreshAllData(true)
	local k = Kinds(ns)
	T.ok(k.grind == 2 and k.spot == 1, "two grind pins 2 yards apart: both drawn")
	local spot, grind
	for _, p in ipairs(Pins(ns)) do
		if p.name == "Grind Spot" then grind = p elseif p.name ~= "Vendor" then spot = p end
	end
	T.ok(grind and spot and grind:GetFrameLevel() > spot:GetFrameLevel(), "over the spot's pin")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- OpenMap (2026-12-11, owner: "the routes from Recipes do not draw on the map when users are using
-- other maps, such as OpenMap"). The game's own frame-level manager (the client's
-- Blizzard_MapCanvas/MapCanvas_PinFrameLevelsManager.lua) with the world map's levels in
-- Blizzard_WorldMap.lua's order, both read from the client's export; then OpenMap's Setup as its
-- Map/WorldMap.lua does it (InsertFrameLevelAbove PIN_FRAME_LEVEL_OPENMAP_STITCH 80 over
-- PIN_FRAME_LEVEL_MAP_EXPLORATION, its icons 6 over the highlight), run after our PLAYER_LOGIN as the
-- load order has it (Recipes before OpenMap). The stitched art's top: its start + 80 (Stitch.lua
-- BuildNow, S.artTop = artLevel + range). Before: our frame kept the dig-site level it read at
-- install, 2014, inside the art (2003-2083): drawn under it.
-- (The client's export: DAYLIGHT_GAMEDATA, else beside the repo, else the owner's E:/daylight/gamedata. Without it the
-- case is skipped with its reason, never failed: a worktree elsewhere has none; a folder the test tool refuses to open raises.)
local GAME_BUILD = "1.60.1.71346"
local GAMEDATA
for _, base in ipairs({ os.getenv and os.getenv("DAYLIGHT_GAMEDATA") or false, ROOT .. "/../gamedata", "E:/daylight/gamedata" }) do
	if base and not GAMEDATA then
		local opened, probe = pcall(io.open, base .. "/" .. GAME_BUILD .. "/interface/addons/blizzard_worldmap/blizzard_worldmap.lua", "rb")
		if opened and probe then
			probe:close()
			GAMEDATA = base .. "/" .. GAME_BUILD .. "/interface/addons/"
		end
	end
end
local function ReadGame(rel)
	if not GAMEDATA then return nil end
	local f = io.open(GAMEDATA .. rel, "rb")
	if not f then return nil end
	local src = f:read("*a")
	f:close()
	return src
end

local function GameLevels()
	local mixinSrc = ReadGame("blizzard_mapcanvas/mapcanvas_pinframelevelsmanager.lua")
	local mapSrc = ReadGame("blizzard_worldmap/blizzard_worldmap.lua")
	if not (mixinSrc and mapSrc) then return nil end
	local env = setmetatable({ Clamp = function(v, lo, hi) return math.min(math.max(v, lo), hi) end }, { __index = _G })
	local chunk = assert(loadstring(mixinSrc, "@mapcanvas_pinframelevelsmanager.lua"))
	setfenv(chunk, env)
	chunk()
	local fl = {}
	for k, v in pairs(env.MapCanvasPinFrameLevelsManagerMixin) do fl[k] = v end
	fl:Initialize()
	-- (Blizzard's order as the file has it; a range that is not a number literal counts 1: only those
	-- after the dig sites have one, so the levels up to them are the game's.)
	local n = 0
	for name, rest in mapSrc:gmatch('pinFrameLevelsManager:AddFrameLevel%("([%w_]+)"([^)]*)%)') do
		fl:AddFrameLevel(name, tonumber(rest:match("%d+")) or nil)
		n = n + 1
	end
	return fl, n
end

local function OpenMapSetup(fl)
	fl:InsertFrameLevelAbove("PIN_FRAME_LEVEL_OPENMAP_STITCH", "PIN_FRAME_LEVEL_MAP_EXPLORATION", 80)
	fl:InsertFrameLevelAbove("PIN_FRAME_LEVEL_OPENMAP_ICONS", "PIN_FRAME_LEVEL_MAP_HIGHLIGHT", 6)
	return fl:GetValidFrameLevel("PIN_FRAME_LEVEL_OPENMAP_STITCH") + 80
end

T.case("OpenMap: the loop's frame and pins sit over its stitched art, added after ours", function()
	if not GAMEDATA then
		T.skip("OpenMap stitched-art case: no client export (gamedata " .. GAME_BUILD .. "; set DAYLIGHT_GAMEDATA)")
		return
	end
	local fl, count = GameLevels()
	T.ok(fl and count > 30, "the client's levels manager and the world map's level order are read")
	if not fl then return end
	herb = 75
	local ns = Fresh()
	local map = FakeMap(WESTFALL)
	map.GetPinFrameLevelsManager = function() return fl end
	local before = fl:GetValidFrameLevel("PIN_FRAME_LEVEL_DIG_SITE")
	Fire("PLAYER_LOGIN")
	local artTop = OpenMapSetup(fl)
	T.ok(fl:GetValidFrameLevel("PIN_FRAME_LEVEL_DIG_SITE") > artTop, "the game's dig sites moved over the art")
	T.ok(before <= artTop, "the level read at install (" .. before .. ") is inside the art (to " .. artTop .. ")")
	OpenMapAPI = { ArtTopLevel = function() return artTop end, IsStitched = function() return true end }
	map.providers[1]:RefreshAllData(true)
	local pins = Pins(ns)
	T.ok(#pins == 2, "two pins")
	for _, p in ipairs(pins) do
		T.ok(p:GetFrameLevel() > artTop + 1, ("pin %s at %d, over the art's top %d"):format(p.name, p:GetFrameLevel(), artTop))
	end
	OpenMapAPI = nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("OpenMap: levels it never inserted still end over its art (ArtTopLevel)", function()
	herb = 75
	local ns = Fresh()
	local map = FakeMap(WESTFALL)
	OpenMapAPI = { ArtTopLevel = function() return 2083 end, IsStitched = function() return true end }
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local pin = ns.GatherMap.Pin(1)
	T.ok(pin and pin:GetFrameLevel() > 2084, "over 2083 though the manager says 2000")
	OpenMapAPI = nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

T.case("OpenMap: its pans regroup nothing, its zooms regroup on its ViewChanged callback", function()
	herb = 75
	local ns = Fresh()
	local dx = 20 / 3500
	db.finds[WESTFALL] = { [1621] = { ns.GatherFinds.Pack(0.5, 0.5) }, [1618] = { ns.GatherFinds.Pack(0.5 + dx, 0.5) } }
	local map = FakeMap(WESTFALL)
	local callbacks = {}
	OpenMapAPI = { ArtTopLevel = function() return 2083 end, IsStitched = function() return true end,
		RegisterCallback = function(_, event, fn) callbacks[event] = fn end }
	Fire("PLAYER_LOGIN")
	T.ok(type(callbacks.OpenMap_ViewChanged) == "function", "ViewChanged registered at install")
	map.scale = 0.7
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "zoomed out: one pin")
	local first = ns.GatherMap.Pin(1)
	first.marked = true
	-- A pan: OpenMap's SetView calls OnCanvasScaleChanged with the scale unchanged.
	map.providers[1]:OnCanvasScaleChanged()
	T.ok(ns.GatherMap.Pin(1).marked and select(3, ns.GatherMap.Drawn()) == 1, "a pan: nothing regrouped")
	-- A zoom's frames: sizes only; the callback groups them again.
	map.scale = 3
	map.providers[1]:OnCanvasScaleChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "mid-zoom on OpenMap: no regroup")
	T.eq(ns.GatherMap.Pin(1).w * 3, 20, "but the size follows")
	callbacks.OpenMap_ViewChanged("OpenMap_ViewChanged", 0.5, 0.5, 20)
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "its callback: two pins")
	-- Not stitched (a dungeon's map under OpenMap): the game's own rule again.
	OpenMapAPI.IsStitched = function() return false end
	map.scale = 0.7
	map.providers[1]:OnCanvasScaleChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "Blizzard's map: regrouped at once")
	OpenMapAPI = nil
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

-- 2026-12-23 (from Daylight UI's #437; the client's Blizzard_MapCanvas.lua:292-317): giving a frame OnEnter or OnLeave turns its
-- clicks on again (mocks.lua's SetScript does the same). A pin turned its clicks off before its scripts, so they were back on
-- and it took the clicks meant for the map under it.
-- FAULT: NewPin's two flags written before its scripts; or a script given again to a pin that is used again.
T.case("a pin takes no click, the map under it does; its tooltip still shows", function()
	herb = 75
	local ns = Fresh()
	Layers(ns)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local function HoverOnly(pin, what)
		T.eq(pin:IsMouseClickEnabled(), false, what .. ": no click taken")
		T.eq(pin:IsMouseMotionEnabled(), true, what .. ": the mouse's movement heard")
		pin.scripts.OnEnter(pin)
		T.eq(GameTooltip.owner, pin, what .. ": its tooltip")
		T.eq(tipLines[1] and tipLines[1][1], pin.name, what .. ": its name on it")
		pin.scripts.OnLeave(pin)
		T.eq(GameTooltip.owner, nil, what .. ": gone with the mouse")
	end
	local first = Pins(ns)
	T.eq(#first, 4, "two spots, a grind spot and a vendor")
	for _, pin in ipairs(first) do HoverOnly(pin, "new, " .. pin.name) end
	ns.GatherMap.Refresh()
	local again = Pins(ns)
	T.eq(#again, 4, "drawn again: all four")
	for i, pin in ipairs(again) do
		T.eq(pin, first[i], "(the same frame)")
		HoverOnly(pin, "used again, " .. pin.name)
	end
	-- (As GatherLayer.lua makes its own, for UnrealWorld's map.)
	local own = ns.GatherMap.NewPin(UIParent)
	ns.GatherMap.Dress(own, { name = "Own", color = { 1, 1, 1 }, icon = 1 })
	HoverOnly(own, "one of GatherLayer.lua's")
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end)

C_Map, C_Spell, C_Item, GetProfessions, GetProfessionInfo, InCombatLockdown, GameTooltip = nil, nil, nil, nil, nil, nil, nil
IsInInstance, issecretvalue = nil, nil
return T.done()
