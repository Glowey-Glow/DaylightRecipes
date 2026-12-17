-- UnrealWorld (2026-12-11, a user's request through the owner): Glowey's Recipes' map drawings on
-- UnrealWorld 1.1.1's painted map, on the real files (GatherMap.lua, GatherLayer.lua) and the real
-- gathering data, with the owner's saved Westfall spots (test_gatherpins.lua's). UnrealWorld's side
-- as its own code does it (D:\...\AddOns\UnrealWorld):
--   * Union.lua Run / Clear: a copy of every addon's map provider, setmetatable({}, { __index =
--     provider }), its RefreshAllData and RemoveAllData called for the maps round the one shown.
--   * Nav.lua SetView: the scroll container's target the scale it has on every glide frame, so
--     IsZoomingIn/Out never say yes, and no call when the glide stops.
--   * Window.lua Vignette: its darkened edge on the scroll container at PIN_FRAME_LEVEL_PAINTEDMAP + 9.
--   * Core.lua PadMap: UnrealWorldPadMap, its own map for the Gamepad UI.
--   * Api.lua: UnrealWorldAPI (version 2, IsActive, RegisterLayer(key, draw, hide), Refresh); the
--     view's ToCanvas(map, u, v) with (map, u, v) = the continent and -worldY, -worldX (Core.lua Rect).
-- luacheck: globals ADDON_ROOT C_Map C_Spell C_Item GetProfessions GetProfessionInfo WorldMapFrame
-- luacheck: globals MapCanvasDataProviderMixin CreateFromMixins InCombatLockdown GameTooltip IsInInstance
-- luacheck: globals issecretvalue EVENTS UnrealWorldAPI UnrealWorldPadMap CreateVector2D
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
local WESTFALL, ELWYNN, EK = 1436, 1429, 1415

local herb = 75
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Herbalism", "icon", herb, 150, 0, 0, 182 end end
local fighting = false
InCombatLockdown = function() return fighting end
IsInInstance = function() return false end
issecretvalue = function() return false end
C_Item = { GetItemIconByID = function(id) return 900000 + id end }
C_Spell = { GetSpellName = function(id) return ({ [2366] = "Herbalism", [2575] = "Mining" })[id] end }
GameTooltip = { SetOwner = function() end, AddLine = function() end, Show = function() end, Hide = function() end,
	IsOwned = function() return false end }
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end

-- Westfall's world rectangle as the game would give it: (0, 0) at world x 100, y 200; (1, 1) at
-- x -900, y -1300. The world's x runs up the map and its y to the left (so the map's x follows world
-- y and the map's y world x), the rule UnrealWorld's Core.lua Rect rests on (u = -y, v = -x).
local WORLD = { [WESTFALL] = { 0, 100, 200, -900, -1300 }, [ELWYNN] = { 0, 1100, -1300, 100, -2600 } }

local function FakeMap(mapID)
	local canvas = NewObj("Frame", nil, UIParent)
	canvas.w, canvas.h = 1002, 668
	local map = { mapID = mapID, scale = 1, providers = {} }
	function map.GetCanvas() return canvas end
	function map.GetMapID(self) return self.mapID end
	function map.GetCanvasScale(self) return self.scale end
	function map.GetPinFrameLevelsManager()
		return { GetValidFrameLevel = function(_, name)
			if name == "PIN_FRAME_LEVEL_PAINTEDMAP" then return 2003 end
			return 2024
		end }
	end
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

-- UnrealWorld's API, as its Api.lua shapes it; `active`: its painted map is up.
local layers, refreshes = {}, 0
local function FakeUnreal(active)
	layers, refreshes = {}, 0
	UnrealWorldAPI = {
		version = 2,
		IsActive = function() return active end,
		RegisterLayer = function(key, draw, hide) layers[key] = { draw = draw, hide = hide } end,
		Refresh = function() refreshes = refreshes + 1 end,
	}
end

local settings, db
local function Fresh()
	settings = { mapLoop = true, recordFinds = true, mapFinds = true, mapDraw = true, mapGrind = true,
		mapVendors = true, mapButton = true, zoneVendors = true, loopAccent = true, loopColor = { 1, 0.82, 0 } }
	db = { finds = { [WESTFALL] = { [1621] = { 53325078 }, [1618] = { 50886143 } } } }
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
	C_Map = {
		GetBestMapForUnit = function() return WESTFALL end,
		GetMapInfo = function(id)
			if id == EK then return { mapType = 2, parentMapID = 947 } end
			if id == WESTFALL or id == ELWYNN then return { mapType = 3, parentMapID = EK } end
			return { mapType = 3, parentMapID = 0 }
		end,
		GetPlayerMapPosition = function() return { GetXY = function() return 0.3, 0.3 end } end,
		GetWorldPosFromMapPos = function(id, pos)
			local w = WORLD[id]
			if not w then return nil end
			return w[1], CreateVector2D(w[2] + pos.y * (w[4] - w[2]), w[3] + pos.x * (w[5] - w[3]))
		end,
	}
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do EVENTS[e] = nil end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherFinds.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherMap.lua", ns)
	load("GatherLayer.lua", ns)
	return ns
end

local function Done()
	WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
	UnrealWorldAPI, UnrealWorldPadMap = nil, nil
	fighting = false
end

-- ---------------------------------------------------------------------------------------------
-- The provider on WorldMapFrame (GatherMap.lua)
-- ---------------------------------------------------------------------------------------------

T.case("UnrealWorld's copies of our provider: no redraw, and their RemoveAllData leaves ours drawn", function()
	local ns = Fresh()
	FakeUnreal(true)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	local p = map.providers[1]
	p:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "two pins drawn")
	local draws = 0
	local real = ns.GatherMap.Draw
	ns.GatherMap.Draw = function(...) draws = draws + 1 return real(...) end
	-- (Union.lua Run: a copy, its owningMap a proxy of a neighbouring map.)
	local copy = setmetatable({}, { __index = p })
	copy.owningMap = { GetMapID = function() return ELWYNN end }
	copy:RefreshAllData()
	T.eq(draws, 0, "a copy's RefreshAllData draws nothing")
	copy:RemoveAllData()
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "a copy's RemoveAllData leaves the map's pins")
	p:RefreshAllData(true)
	T.eq(draws, 1, "the provider's own call still draws")
	ns.GatherMap.Draw = real
	Done()
end)

T.case("UnrealWorld's glide: sizes every frame, the spots grouped once the scale holds", function()
	local ns = Fresh()
	FakeUnreal(true)
	local dx = 20 / 3500
	db.finds[WESTFALL] = { [1621] = { ns.GatherFinds.Pack(0.5, 0.5) }, [1618] = { ns.GatherFinds.Pack(0.5 + dx, 0.5) } }
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.scale = 0.7
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "zoomed out: one pin")
	-- (Nav.lua SetView on each glide frame: OnCanvasScaleChanged, IsZoomingIn/Out never true.)
	map.scale = 2
	map.providers[1]:OnCanvasScaleChanged()
	map.scale = 3
	map.providers[1]:OnCanvasScaleChanged()
	T.eq(select(3, ns.GatherMap.Drawn()), 1, "mid-glide: no regroup")
	T.eq(ns.GatherMap.Pin(1).w * 3, 20, "but the size follows")
	local settle = ns.GatherMap.SettleFrame()
	T.ok(settle and settle:IsShown(), "the settle frame waits for the scale to hold")
	local tick = settle:GetScript("OnUpdate")
	tick(settle)
	T.ok(settle:IsShown(), "one frame: still waiting")
	tick(settle)
	tick(settle)
	T.ok(not settle:IsShown(), "the scale held: it stops (no OnUpdate left running)")
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "and the spots are grouped again: two pins")
	Done()
end)

T.case("the loop button over UnrealWorld's darkened edge", function()
	local ns = Fresh()
	FakeUnreal(true)
	local map = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local b = ns.GatherMap.Button()
	T.ok(b and b:GetFrameLevel() >= 2003 + 19, "at its edge's level + 10 (" .. tostring(b and b:GetFrameLevel()) .. ")")
	Done()
end)

T.case("UnrealWorld's map for the Gamepad UI up: WorldMapFrame's provider draws nothing", function()
	local ns = Fresh()
	FakeUnreal(true)
	local map = FakeMap(WESTFALL)
	UnrealWorldPadMap = NewObj("Frame", "UnrealWorldPadMap", UIParent)
	Fire("PLAYER_LOGIN")
	map.providers[1]:RefreshAllData(true)
	local lines, dots, pins = ns.GatherMap.Drawn()
	T.ok(lines == 0 and dots == 0 and pins == 0, "nothing on the hidden map")
	Done()
end)

-- ---------------------------------------------------------------------------------------------
-- The layer on UnrealWorld's views (GatherLayer.lua)
-- ---------------------------------------------------------------------------------------------

-- A view as Api.lua's DrawLayers makes it, its ToCanvas a plain stand-in: canvas x = (u + 2000) / 4,
-- y = (v + 3000) / 4 on the Eastern Kingdoms (map 0).
local function View(canvas, host, mapType, px)
	return { canvas = canvas, host = host, mapType = mapType, width = 1002, height = 668, level = 2012,
		px = px or 1, scale = 1 / (px or 1),
		ToCanvas = function(m, u, v) if m == 0 then return (u + 2000) / 4, (v + 3000) / 4 end end }
end

T.case("the layer: registered at login, stands aside where WorldMapFrame's provider draws", function()
	local ns = Fresh()
	FakeUnreal(true)
	local map, canvas = FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	local l = layers[ns.GatherLayer.KEY]
	T.ok(l and type(l.draw) == "function" and type(l.hide) == "function", "RegisterLayer(key, draw, hide)")
	l.draw(View(canvas, WESTFALL, 3))
	local _, _, n = ns.GatherLayer.Drawn()
	local root = ns.GatherLayer.Root()
	T.ok(not (root and root:IsShown()), "a zone on WorldMapFrame: the provider's, not the layer's")
	T.eq(n, 0, "no pins of the layer")
	map.providers[1]:RefreshAllData(true)
	T.eq(select(3, ns.GatherMap.Drawn()), 2, "the provider's two pins")
	Done()
end)

T.case("the layer on the continent: Westfall's spots and loop where UnrealWorld puts Westfall", function()
	local ns = Fresh()
	FakeUnreal(true)
	local _, canvas = FakeMap(EK)
	Fire("PLAYER_LOGIN")
	local l = layers[ns.GatherLayer.KEY]
	l.draw(View(canvas, EK, 2, 2))
	local root = ns.GatherLayer.Root()
	T.ok(root and root:IsShown(), "drawn on the continent")
	T.ok(root and root:GetFrameLevel() == 2015, "over its names (2012) and markers (2014)")
	local lines, dots, pins = ns.GatherLayer.Drawn()
	T.ok(lines > 0 and dots > 0, "Westfall's loop (the player's zone): " .. lines .. " lines, " .. dots .. " dots")
	T.ok(pins >= 1, "the recorded spots: " .. pins .. " pin(s)")
	-- Where: Briarthorn at Westfall 53.3, 50.8 -> u = -(200 + .5332 * -1500), v = -(100 + .5078 * -1000).
	local u, v = -(200 + 0.5332 * -1500), -(100 + 0.5078 * -1000)
	local wx, wy = (u + 2000) / 4, (v + 3000) / 4
	local found = false
	for i = 1, pins do
		local pt = ns.GatherLayer.Pin(i).points[1]
		if pt and math.abs(pt[4] - wx) < 30 and math.abs(pt[5] + wy) < 30 then found = true end
	end
	T.ok(found, ("a pin at Westfall's place on the continent (%.0f, %.0f)"):format(wx, wy))
	-- The loop's first stop where UnrealWorld puts it.
	local res = ns.GatherLoop.Kept(WESTFALL)
	local stop = res and res.loop[1]
	local dot = ns.GatherLayer.Dot(1)
	local pt = dot and dot.points[1]
	if stop and pt then
		local su, sv = -(200 + stop.x * -1500), -(100 + stop.y * -1000)
		T.ok(math.abs(pt[4] - (su + 2000) / 4) < 1e-6 and math.abs(pt[5] + (sv + 3000) / 4) < 1e-6, "the first stop's dot in place")
	else
		T.ok(false, "a loop stop and its dot")
	end
	Done()
end)

T.case("the layer: a pan does nothing, a zoom sizes at once and groups when it holds", function()
	local ns = Fresh()
	FakeUnreal(true)
	local _, canvas = FakeMap(EK)
	Fire("PLAYER_LOGIN")
	local l = layers[ns.GatherLayer.KEY]
	local v = View(canvas, EK, 2, 2)
	l.draw(v)
	local line = ns.GatherLayer.Root() and select(1, ns.GatherLayer.Drawn()) > 0
	T.ok(line, "a loop drawn")
	local built = ns.GatherLayer.Pin(1)
	built.marked = true
	l.draw(v)
	T.ok(ns.GatherLayer.Pin(1).marked, "the same view again (a pan): nothing rebuilt")
	T.ok(not ns.GatherLayer.Settling(), "and nothing waits")
	v.px = 1
	l.draw(v)
	T.ok(ns.GatherLayer.Pin(1).marked, "a zoom frame: no regroup yet")
	T.ok(ns.GatherLayer.Settling(), "the settle frame waits for the scale to hold")
	local settle = ns.GatherLayer.SettleFrame()
	local tick = settle:GetScript("OnUpdate")
	tick(settle) tick(settle) tick(settle)
	T.ok(not settle:IsShown(), "the scale held: it stops")
	Done()
end)

T.case("the layer: UnrealWorld's map for the Gamepad UI shows a zone too", function()
	local ns = Fresh()
	FakeUnreal(true)
	FakeMap(WESTFALL)
	Fire("PLAYER_LOGIN")
	local pad = NewObj("Frame", nil, UIParent)
	layers[ns.GatherLayer.KEY].draw(View(pad, WESTFALL, 3, 0.5))
	local _, _, pins = ns.GatherLayer.Drawn()
	T.eq(pins, 2, "the two Westfall spots on its canvas")
	T.ok(ns.GatherLayer.Root():GetParent() == pad, "on its canvas")
	Done()
end)

T.case("the layer redraws when Recipes' map drawings change, and hides with the master switch", function()
	local ns = Fresh()
	FakeUnreal(true)
	local _, canvas = FakeMap(EK)
	Fire("PLAYER_LOGIN")
	local before = refreshes
	ns.GatherMap.Refresh()
	T.ok(refreshes > before, "UnrealWorldAPI.Refresh asked")
	settings.mapDraw = false
	layers[ns.GatherLayer.KEY].draw(View(canvas, EK, 2, 2))
	T.ok(not ns.GatherLayer.Root() or not ns.GatherLayer.Root():IsShown(), "Draw on Maps off: nothing")
	Done()
end)

-- ---------------------------------------------------------------------------------------------
-- Loop Color (owner, 2026-12-11)
-- ---------------------------------------------------------------------------------------------

T.case("Loop Color: the accent by default, the picked color with Loop in Accent Color off", function()
	local ns = Fresh()
	local r, g, b = ns.GatherMap.LineColor()
	T.ok(r == 0.2 and g == 0.6 and b == 1, "Daylight UI's accent")
	settings.loopAccent = false
	settings.loopColor = { 0.9, 0.1, 0.4 }
	r, g, b = ns.GatherMap.LineColor()
	T.ok(r == 0.9 and g == 0.1 and b == 0.4, "the picked color")
	settings.loopColor = { r = 0.1, g = 0.2, b = 0.3 }
	r, g, b = ns.GatherMap.LineColor()
	T.ok(r == 0.1 and g == 0.2 and b == 0.3, "a color kept with r/g/b keys")
	Done()
end)

-- Routes research B11/B13 (2026-12-16; owner answer 4): the layer pins and loops only what this
-- character can gather now, through GatherMap's SpotList and GatherLoop's Kept, the same filter as
-- the world map's.
T.todo("[phase 1] the layer on the continent: Herbalism unlearned, no herb pins and no kept loop", function()
	local ns = Fresh()
	FakeUnreal(true)
	local _, canvas = FakeMap(EK)
	Fire("PLAYER_LOGIN")
	local l = layers[ns.GatherLayer.KEY]
	l.draw(View(canvas, EK, 2, 2))
	local lines, _, pins = ns.GatherLayer.Drawn()
	T.ok(lines > 0 and pins >= 1, "Herbalism 75: the loop and the herb pins")
	local keep = GetProfessionInfo
	GetProfessionInfo = function(i) if i == 1 then return "Skinning", "icon", 75, 150, 0, 0, 393 end end
	Fire("SKILL_LINES_CHANGED")
	fighting = true   -- (in a fight only the kept loop is drawn: GatherLayer never solves then)
	l.draw(View(canvas, EK, 2, 2))
	lines, _, pins = ns.GatherLayer.Drawn()
	GetProfessionInfo = keep
	T.eq(pins, 0, "no herb pins for a Skinning-only character")
	T.eq(lines, 0, "no kept loop drawn")
	Done()
end)

C_Map, C_Spell, C_Item, GetProfessions, GetProfessionInfo, InCombatLockdown, GameTooltip = nil, nil, nil, nil, nil, nil, nil
IsInInstance, issecretvalue, CreateVector2D = nil, nil, nil
return T.done()
