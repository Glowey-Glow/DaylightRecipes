-- The gathering loop on the world map (GatherLoop.lua): a line round the loop's stops and a dot at each,
-- in the game's gathering colors (the stop's best: orange, yellow, green). Professionally Lost drew its
-- loops through HereBeDragons with a per-frame minimap follow; here it is the game's own map canvas
-- (Blizzard_MapCanvas) and nothing else:
--   * a data provider (MapCanvasDataProviderMixin, MapCanvas_DataProviderBase.lua) added once to
--     WorldMapFrame (Blizzard_WorldMap.lua adds the game's own the same way, AddDataProvider). The map
--     calls it through secureexecuterange when it shows (RefreshAllData), changes map (OnMapChanged,
--     after the canvas has its new size), zooms (OnCanvasScaleChanged) or resizes (OnCanvasSizeChanged):
--     the only times anything here runs (and, while a controller's stick zooms, one OnUpdate of our
--     own frame that ends when the stick is let go). No ticker, no hook on the map.
--   * one plain frame of ours over the canvas (as the game's MapExplorationPinTemplate covers it), its
--     lines (Line regions) and dots placed in canvas units, so the map's own zoom carries them; only
--     their thickness follows the zoom. It takes no mouse, so the map's pins and clicks are untouched.
-- Zone maps the gathering data has only; setting "mapLoop". Drawing is cosmetic (textures of ours),
-- allowed in a fight; a loop not worked out yet waits for the fight to end.
--
-- Recorded spots (GatherFinds.lua, setting "mapFinds"): a pin on each herb and ore spot saved in the
-- zone the map shows, any zone, the loop on or off: the node's herb or ore icon, edged in its
-- gathering color at the player's skill now (red: not yet), its name on hover. Pins take the mouse's
-- movement only (SetMouseClickEnabled false, SimpleScriptRegionAPIDocumentation.lua), so a click
-- still reaches the map. Drawn on the same calls as the loop, and when a spot is saved
-- (GatherFinds.Listen). World map only: a minimap pin has to be moved each frame the player walks
-- or turns (the game has no minimap pin call for addons; HereBeDragons follows with an OnUpdate).
local _, ns = ...
if not ns.ok then return end
local API = ns.API

local Map = {}
ns.GatherMap = Map

Map.LINE_PX = 3     -- the line's thickness on screen
Map.DOT_PX = 8      -- a stop's dot on screen
Map.ALPHA = 0.85
-- (The game's round portrait mask, used as a plain white disc: file 130924 in the client's listfile.)
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- Pins (2026-12-09, owner item 6, M6): round (a disc in the gathering color, the icon masked round
-- inside it), sized by the ground they cover: PIN_YD yards across, as many screen pixels as the map's
-- size and zoom make that, between MIN_PX and MAX_PX, times the map's own pin scale (Blizzard's
-- GetGlobalPinScale, Blizzard_MapCanvas.lua:1137). Recorded spots closer than MERGE of a pin's width
-- share one pin, grouped again only once a zoom settles (MapCanvasScrollControllerMixin:IsZoomingIn/
-- Out, MapCanvas_ScrollContainerMixin.lua:714-720; OnCanvasScaleChanged fires each frame of a zoom,
-- :354-370, the last with the target reached). Vendor and grind pins never merge.
Map.PIN_YD = 35
Map.MIN_PX = 9
Map.MAX_PX = 20
Map.MERGE = 0.8
Map.ICON_SHARE = 0.72  -- the icon's width inside the disc (the rest is the colored ring)
Map.MAX_PINS = 800  -- pins drawn at most on one map (GatherMate2's spots come in as recorded ones)
-- (Client listfile 134400: the question mark, for a spot the gathering data has no node for.)
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Map switches (Core.lua's "Map" group): "mapDraw" is the master switch, every layer ANDs with it.
-- Player-clicked waypoints (Where.lua rows) are the player's own act on the game's pin and stay
-- outside it (owner decision D9, 2026-12-09).
function Map.DrawOn() return ns.Get("mapDraw") ~= false end
function Map.On() return Map.DrawOn() and ns.Get("mapLoop") ~= false end
function Map.PinsOn() return Map.DrawOn() and ns.Get("mapFinds") ~= false end
function Map.GrindOn() return Map.DrawOn() and ns.Get("mapGrind") ~= false end
function Map.VendorsOn() return Map.DrawOn() and ns.Get("mapVendors") ~= false end
function Map.ButtonOn() return Map.DrawOn() and ns.Get("mapButton") ~= false end

local owner, frame, canvas, provider
local lines, dots, pins = {}, {}, {}
local drawn = { lines = 0, dots = 0, pins = 0 }

local function Call(obj, method, ...)
	local fn = type(obj) == "table" and obj[method]
	if type(fn) ~= "function" then return nil end
	local ok, a = pcall(fn, obj, ...)
	if ok then return a end
	return nil
end

local function Scale()
	local s = Call(owner, "GetCanvasScale")
	return type(s) == "number" and s > 0 and s or 1
end

-- A zone map's width in yards: the gathering data's (when loaded; never loaded for this), else the
-- game's (C_Map.GetMapWorldSize, MapUI), else nil.
local function ZoneYards(zone)
	local zones = rawget(ns, "GatherZones")
	local z = type(zones) == "table" and zones[zone]
	if type(z) == "table" and type(z.w) == "number" and z.w > 0 then return z.w end
	local C = rawget(_G, "C_Map")
	if type(zone) == "number" and type(C) == "table" and type(C.GetMapWorldSize) == "function" then
		local ok, w = pcall(C.GetMapWorldSize, zone)
		local sec = rawget(_G, "issecretvalue")
		if ok and not (sec and sec(w)) and type(w) == "number" and w > 0 then return w end
	end
	return nil
end

-- A pin's width on screen now, in pixels.
function Map.PinPx()
	local px = Map.MAX_PX
	local w = canvas and canvas:GetWidth()
	local yd = owner and ZoneYards(Call(owner, "GetMapID"))
	if yd and type(w) == "number" and w > 0 then
		local ydPerPx = yd / (w * Scale())
		px = math.max(Map.MIN_PX, math.min(Map.MAX_PX, Map.PIN_YD / ydPerPx))
	end
	local g = Call(owner, "GetGlobalPinScale")
	if type(g) == "number" and g > 0 then px = px * g end
	return px
end

local function SizePin(pin, px, s)
	pin:SetSize(px / s, px / s)
	pin.icon:SetSize(px * Map.ICON_SHARE / s, px * Map.ICON_SHARE / s)
end

local function Thickness()
	local s = Scale()
	for i = 1, drawn.lines do lines[i]:SetThickness(Map.LINE_PX / s) end
	for i = 1, drawn.dots do dots[i]:SetSize(Map.DOT_PX / s, Map.DOT_PX / s) end
	local px = Map.PinPx()
	for i = 1, drawn.pins do SizePin(pins[i], px, s) end
end

local function ClearLoop()
	for i = 1, drawn.lines do lines[i]:Hide() end
	for i = 1, drawn.dots do dots[i]:Hide() end
	drawn.lines, drawn.dots = 0, 0
end

local function ClearPins()
	for i = 1, drawn.pins do pins[i]:Hide() end
	drawn.pins = 0
end

local function Clear()
	ClearLoop()
	ClearPins()
end

-- The loop's line: the player's own color with "Loop in Accent Color" off ("loopColor": { r, g, b }
-- as the settings' color row keeps it, array or r/g/b keys), else Daylight UI's accent.
local function LineColor()
	if ns.Get and ns.Get("loopAccent") == false then
		local c = ns.Get("loopColor")
		if type(c) == "table" then
			local r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
			if type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
		end
	end
	if API and API.Accent then
		local ok, r, g, b = pcall(API.Accent)
		if ok and type(r) == "number" then return r, g, b end
	end
	return 1, 0.82, 0
end

local function Combat() return InCombatLockdown and InCombatLockdown() or false end

-- The loop of the zone the map shows, drawn again (nothing while the setting is off or the zone has
-- none). In a fight only a loop worked out before is drawn.
local function DrawLoop()
	ClearLoop()
	if not (frame and owner and Map.On()) then return 0 end
	local zone = Call(owner, "GetMapID")
	local Loop = ns.GatherLoop
	if type(zone) ~= "number" or not Loop then return 0 end
	local res = Combat() and Loop.Kept(zone) or (not Combat() and Loop.For(zone)) or nil
	local loop = res and res.loop
	if type(loop) ~= "table" or #loop < 2 then return 0 end
	-- (The canvas's own size: our frame covers it, and the game sizes it for each map before
	-- OnMapChanged, MapCanvas_ScrollContainerMixin.lua SetMapID.)
	local w, h = canvas:GetWidth(), canvas:GetHeight()
	if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then return 0 end
	local s = Scale()
	local r, g, b = LineColor()
	local n = #loop
	-- The walking line along the ground when it is worked out (GatherTerrain.lua, M1), else the straight
	-- edges between stops, with the ground's line asked for in the background (drawn when ready).
	local route = type(res.path) == "table" and #res.path >= 2 and res.path or nil
	if not route and res.path == nil and not Combat() and ns.GatherTerrain and frame:IsVisible() then
		ns.GatherTerrain.Want(zone, res, function() Map.Refresh() end)
	end
	local seq = route or loop
	local m = #seq
	for i = 1, m do
		local a, c = seq[i], seq[i % m + 1]
		if m > 2 or i == 1 then
			local line = lines[drawn.lines + 1]
			if not line then
				line = frame:CreateLine(nil, "ARTWORK")
				lines[drawn.lines + 1] = line
			end
			drawn.lines = drawn.lines + 1
			line:ClearAllPoints()
			line:SetStartPoint("TOPLEFT", frame, a.x * w, -a.y * h)
			line:SetEndPoint("TOPLEFT", frame, c.x * w, -c.y * h)
			line:SetThickness(Map.LINE_PX / s)
			line:SetColorTexture(r, g, b, Map.ALPHA)
			line:Show()
		end
	end
	local color = ns.GatherTips and ns.GatherTips.Color
	for i = 1, n do
		local stop = loop[i]
		local dot = dots[i]
		if not dot then
			dot = frame:CreateTexture(nil, "OVERLAY")
			dot:SetTexture(DISC)
			dots[i] = dot
		end
		drawn.dots = i
		local col = color and color(stop.difficulty) or { 1, 1, 1 }
		dot:SetVertexColor(col[1], col[2], col[3], 1)
		dot:SetSize(Map.DOT_PX / s, Map.DOT_PX / s)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", frame, "TOPLEFT", stop.x * w, -stop.y * h)
		dot:Show()
	end
	return n
end

-- ---------------------------------------------------------------------------------------------
-- Recorded spots
-- ---------------------------------------------------------------------------------------------

local secret = rawget(_G, "issecretvalue")

-- A node's icon (the item it gives most of) and its name in the client's language (a herb's is its
-- item's, Gathering.lua's Names; an ore's stays the data's English).
local function NodeLook(entry, name)
	local node = entry and ns.GatherNodes and ns.GatherNodes[entry]
	if type(node) ~= "table" then return UNKNOWN, name end
	local G = ns.Gathering
	local item = G and G.MainItem and G.MainItem(node[2])
	local icon
	local C = rawget(_G, "C_Item")
	if item and type(C) == "table" and type(C.GetItemIconByID) == "function" then
		local ok, i = pcall(C.GetItemIconByID, item)
		if ok and not (secret and secret(i)) then icon = i end
	end
	local shown = node[4]
	if node[3] == 182 and item and ns.Items and ns.Items.Name then
		local ok, n = pcall(ns.Items.Name, item, node[4])
		if ok and type(n) == "string" and n ~= "" then shown = n end
	end
	return icon or UNKNOWN, shown
end

-- The node's gathering color at the player's skill now (red: not yet; nil: no such skill or node).
local function NodeDifficulty(entry)
	local node = entry and ns.GatherNodes and ns.GatherNodes[entry]
	local G = ns.Gathering
	if type(node) ~= "table" or type(node[1]) ~= "number" or not (G and G.Skills and G.Difficulty) then return nil end
	local rank = G.Skills()[node[3]]
	if not rank then return nil end
	return G.Difficulty(rank, node[1])
end

local function PinEnter(pin)
	local tip = rawget(_G, "GameTooltip")
	if not tip then return end
	tip:SetOwner(pin, "ANCHOR_RIGHT")
	local c = pin.color or { 1, 1, 1 }
	tip:AddLine(tostring(pin.name or ""), c[1], c[2], c[3])
	if pin.lines then
		-- (A vendor selling route patterns: RouteExtras.PatternsIn.)
		for _, line in ipairs(pin.lines) do tip:AddLine(line, 1, 1, 1) end
		tip:AddLine(pin.foot or ns.L["Route Patterns Here"], 0.6, 0.6, 0.6)
		tip:Show()
		return
	end
	if pin.members then
		-- (A merged pin, D11: each node there with its count; the first line is the best's name.)
		for _, m in ipairs(pin.members) do
			local mc = m.color or { 1, 1, 1 }
			tip:AddLine(("%s (%d)"):format(tostring(m.name), m.n), mc[1], mc[2], mc[3])
		end
		tip:AddLine(ns.L["Recorded Spots"], 0.6, 0.6, 0.6)
		tip:Show()
		return
	end
	if pin.need then tip:AddLine(ns.L["Skill %d"]:format(pin.need), 1, 1, 1) end
	tip:AddLine(ns.L["Recorded Spot"], 0.6, 0.6, 0.6)
	tip:Show()
end

local function PinLeave(pin)
	local tip = rawget(_G, "GameTooltip")
	if tip and tip.IsOwned and tip:IsOwned(pin) then tip:Hide() end
end

local function NewPin(parent)
	local pin = CreateFrame("Frame", nil, parent)
	-- A disc in the gathering color (the game's round portrait mask as a white disc, as the loop's dots).
	pin.edge = pin:CreateTexture(nil, "ARTWORK")
	pin.edge:SetAllPoints(pin)
	pin.edge:SetTexture(DISC)
	-- The icon inside it, clipped round: a mask of the same disc, clamped to black at its edge so no
	-- texel smears past it (BagMarks.lua's mask; Blizzard's MaskTexture wrap mode, e.g.
	-- ActionButtonTemplate.xml).
	pin.icon = pin:CreateTexture(nil, "OVERLAY")
	pin.icon:SetPoint("CENTER", pin, "CENTER", 0, 0)
	pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if type(pin.CreateMaskTexture) == "function" then
		local mask = pin:CreateMaskTexture()
		if mask then
			mask:SetAllPoints(pin.icon)
			mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			pin.icon:AddMaskTexture(mask)
			pin.mask = mask
		end
	end
	-- (Hover only: the map keeps every click.)
	if pin.SetMouseClickEnabled and pin.SetMouseMotionEnabled then
		pin:SetMouseClickEnabled(false)
		pin:SetMouseMotionEnabled(true)
	elseif pin.EnableMouse then
		pin:EnableMouse(true)
	end
	pin:SetScript("OnEnter", PinEnter)
	pin:SetScript("OnLeave", PinLeave)
	return pin
end
Map.NewPin = NewPin
Map.LineColor = LineColor
Map.DISC = DISC

Map.VENDOR_ICON = 134939   -- INV_Scroll_03 (a recipe scroll): a vendor selling route patterns

-- Pin `i` placed at (x, y) of the canvas (0-1), with its look (a spec: Map.SpotSpecs, GrindSpecs,
-- VendorSpecs). `spec.top`: a vendor or grind pin, drawn over the spots' pins.
local function Place(i, spec)
	local w, h = canvas:GetWidth(), canvas:GetHeight()
	if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then return false end
	local s = Scale()
	local pin = pins[i]
	if not pin then
		pin = NewPin(frame)
		pins[i] = pin
	end
	drawn.pins = i
	Map.Dress(pin, spec)
	SizePin(pin, Map.PinPx(), s)
	local base = frame.GetFrameLevel and frame:GetFrameLevel() or 0
	if pin.SetFrameLevel then pin:SetFrameLevel(base + (spec.top and 2 or 1)) end
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", frame, "TOPLEFT", spec.x * w, -spec.y * h)
	pin:Show()
	return true
end

-- A pin's look and tooltip from its spec (GatherLayer.lua's pins too).
function Map.Dress(pin, spec)
	pin.name, pin.need, pin.color, pin.lines, pin.foot, pin.members =
		spec.name, spec.need, spec.color, spec.lines, spec.foot, spec.members
	pin.icon:SetTexture(spec.icon)
	pin.edge:SetVertexColor(spec.color[1], spec.color[2], spec.color[3], 1)
end

Map.GRIND_ICON = 134366   -- INV_Misc_Pelt_Wolf_01: a Skinning grind spot

-- Skinning grind spots of `zone` ("mapGrind"), as pin specs (x, y: the zone's 0-1). Not in a fight
-- (GrindSpots reads the gathering data). `needed`: BagMarks' needs, read once by a caller of many zones.
function Map.GrindSpecs(zone, needed)
	local out = {}
	if not Map.GrindOn() or Combat() then return out end
	local Loop = ns.GatherLoop
	if type(zone) ~= "number" or not (Loop and Loop.GrindSpots) then return out end
	local L = ns.L
	for _, s in ipairs(Loop.GrindSpots(zone, needed)) do
		local said = { ns.Plural(s.spawns, "%d beast", "%d beasts"):format(s.spawns) .. " · " .. L["Skinning %d"]:format(s.need or 1) }
		out[#out + 1] = { x = s.x, y = s.y, icon = Map.GRIND_ICON, name = L["Grind Spot"], color = { 0.8, 0.55, 0.3 },
			lines = said, foot = L["Skinning"], top = true }
	end
	return out
end

-- Vendors on map `map` selling the kept routes' patterns ("mapVendors"; "zoneVendors" is only the
-- chat line and the merchant prompt), as pin specs (x, y: that map's 0-1).
function Map.VendorSpecs(map)
	local out = {}
	if not Map.VendorsOn() then return out end
	local X, W = ns.RouteExtras, ns.Where
	if type(map) ~= "number" or not (X and X.PatternsIn and W and W.ZoneOf) then return out end
	for _, e in ipairs(X.PatternsIn(W.ZoneOf(map))) do
		-- (The vendor's spawn on this map, not the one nearest the player: M12.)
		local p = (e.npc and W.PlaceOn and W.PlaceOn(e.npc, map)) or e.place
		if p and p.mapID == map and type(p.x) == "number" then
			local said = {}
			for _, spell in ipairs(e.spells) do said[#said + 1] = ns.SpellName and ns.SpellName(spell) or tostring(spell) end
			out[#out + 1] = { x = p.x / 100, y = p.y / 100, icon = Map.VENDOR_ICON, name = e.name, color = { 1, 0.82, 0 },
				lines = said, top = true }
		end
	end
	return out
end

-- Grind spots, then vendors of the zone shown, a pin each after `n`.
local function DrawVendors(n)
	if not (frame and owner) then return n end
	local zone = Call(owner, "GetMapID")
	for _, spec in ipairs(Map.GrindSpecs(zone)) do
		if n >= Map.MAX_PINS then break end
		if Place(n + 1, spec) then n = n + 1 end
	end
	for _, spec in ipairs(Map.VendorSpecs(zone)) do
		if n >= Map.MAX_PINS then break end
		if Place(n + 1, spec) then n = n + 1 end
	end
	return n
end
Map.DrawVendors = DrawVendors

-- (A spot's color rank: orange, yellow, green, gray, then red: not yet.)
local function Rank(d)
	if type(d) ~= "number" then return 6 end
	if d == 0 then return 5 end
	return d
end

-- Spots ({ x, y, look }, 0-1) into groups: each spot joins the first group whose anchor (a spot of its
-- own, where the pin stands) is within `reach` canvas units, else starts one. Anchors stay `reach`
-- apart, so pins overlap at most by 1 - MERGE of their width. Cells `reach` wide: O(n).
function Map.Group(spots, w, h, reach)
	local cells, groups = {}, {}
	for _, sp in ipairs(spots) do
		local X, Y = sp.x * w, sp.y * h
		local cx, cy = math.floor(X / reach), math.floor(Y / reach)
		local best, bestD
		for dx = -1, 1 do
			for dy = -1, 1 do
				for _, g in ipairs(cells[(cx + dx) * 65536 + (cy + dy)] or {}) do
					local ex, ey = g.X - X, g.Y - Y
					local d = ex * ex + ey * ey
					if d < reach * reach and (not bestD or d < bestD) then best, bestD = g, d end
				end
			end
		end
		if best then
			best.members[#best.members + 1] = sp
		else
			local g = { X = X, Y = Y, x = sp.x, y = sp.y, members = { sp } }
			local key = cx * 65536 + cy
			cells[key] = cells[key] or {}
			table.insert(cells[key], g)
			groups[#groups + 1] = g
		end
	end
	return groups
end

-- The recorded spots of `zone` with their looks: { x, y (the zone's 0-1), look }, at most MAX_PINS.
-- `looks`: a cache of looks to share between zones (GatherLayer.lua), or nil.
function Map.SpotList(zone, looks)
	local F = ns.GatherFinds
	if type(zone) ~= "number" or not (F and F.All) then return {} end
	local spots = F.All(zone)
	if #spots == 0 then return {} end
	-- (The nodes' names and icons are in the gathering data: loaded now, or after a fight, when
	-- OnGather draws again.)
	local G = ns.Gathering
	if G and G.Has then G.Has() end
	local color = ns.GatherTips and ns.GatherTips.Color
	looks = looks or {}
	local list = {}
	for i = 1, math.min(#spots, Map.MAX_PINS) do
		local spot = spots[i]
		local key = spot[3] or spot[4]
		local look = looks[key]
		if not look then
			local icon, name = NodeLook(spot[3], spot[4])
			local diff = NodeDifficulty(spot[3])
			local node = spot[3] and ns.GatherNodes and ns.GatherNodes[spot[3]]
			look = { key = key, icon = icon, name = name, diff = diff,
				need = type(node) == "table" and type(node[1]) == "number" and node[1] or nil,
				color = diff and color and color(diff) or { 0.85, 0.85, 0.85 } }
			looks[key] = look
		end
		list[#list + 1] = { x = spot[1], y = spot[2], look = look }
	end
	return list
end

-- Spots ({ x, y, look }, in units where `reach` is measured: canvas units for w, h = the canvas'
-- size and 0-1 spots) merged into pin specs: the best color's look, and each node with its count
-- when more than one share a pin (D11).
function Map.SpotSpecs(list, w, h, reach)
	local out = {}
	for _, g in ipairs(Map.Group(list, w, h, reach)) do
		local best, counts, order = nil, {}, {}
		for _, m in ipairs(g.members) do
			local lk = m.look
			if not best or Rank(lk.diff) < Rank(best.diff) then best = lk end
			if not counts[lk.key] then
				counts[lk.key] = { name = lk.name, n = 0, color = lk.color, diff = lk.diff }
				order[#order + 1] = counts[lk.key]
			end
			counts[lk.key].n = counts[lk.key].n + 1
		end
		local members
		if #g.members > 1 then
			table.sort(order, function(a, b)
				if Rank(a.diff) ~= Rank(b.diff) then return Rank(a.diff) < Rank(b.diff) end
				return tostring(a.name) < tostring(b.name)
			end)
			members = order
		end
		out[#out + 1] = { x = g.x, y = g.y, icon = best.icon, name = best.name, color = best.color, need = best.need,
			members = members }
	end
	return out
end

-- The canvas scale the spots were last grouped at (ScaleChanged: a scale call with the scale
-- unchanged, as OpenMap's pans send, groups nothing again).
local grouped

-- The recorded spots of the zone the map shows, a pin each, close ones merged (nothing while
-- "mapFinds" is off).
local function DrawPins()
	ClearPins()
	grouped = Scale()
	if not (frame and owner and Map.PinsOn()) then return DrawVendors(0) end
	local list = Map.SpotList(Call(owner, "GetMapID"))
	if #list == 0 then return DrawVendors(0) end
	local w, h = canvas:GetWidth(), canvas:GetHeight()
	if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then return 0 end
	local n = 0
	for _, spec in ipairs(Map.SpotSpecs(list, w, h, Map.MERGE * Map.PinPx() / Scale())) do
		if Place(n + 1, spec) then n = n + 1 end
	end
	return DrawVendors(n)
end

-- Whether a controller's stick is zooming the map now. Its zoom (MapCanvasScrollControllerMixin:
-- OnUpdate, MapCanvas_ScrollContainerMixin.lua:327-335) sets the target to the scale it reaches each
-- frame, so IsZoomingIn/Out (:714-720) say no while the stick is held; IsGamepadZooming (:1057) says
-- yes until it is let go, and no scale change follows the release.
local function PadZooming()
	local sc = type(owner) == "table" and owner.ScrollContainer
	return Call(sc, "IsGamepadZooming") == true
end

-- The spots grouped again once a zoom ends: an OnUpdate of our own frame only while the map visibly
-- zooms, cleared the frame it ends or the map closes (M6). A controller's zoom ends when its stick is
-- let go (PadZooming). UnrealWorld's glide (Nav.lua: the scroll container's target set to the scale
-- it has, as OpenMap's, so IsZoomingIn/Out never say yes, and no callback when it stops): ends once
-- the scale holds for STILL_FRAMES frames in a row.
Map.STILL_FRAMES = 2
local settle
local settleStill, settleLast, settleSame = false, nil, 0
local function Settle(still)
	if not settle then
		settle = CreateFrame("Frame")
		settle:Hide()
		settle:SetScript("OnUpdate", function(self)
			if PadZooming() then return end
			if settleStill then
				local s = Scale()
				if settleLast and math.abs(s - settleLast) <= s * 1e-4 then
					settleSame = settleSame + 1
				else
					settleSame = 0
				end
				settleLast = s
				if settleSame < Map.STILL_FRAMES then return end
			end
			self:Hide()
			if frame and frame:IsVisible() then DrawPins() end
		end)
	end
	settleStill = still and true or false
	settleLast, settleSame = nil, 0
	settle:Show()
end
local function SettleAfterPad() Settle(false) end
function Map.Settling() return settle ~= nil and settle:IsShown() end
function Map.SettleFrame() return settle end

-- UnrealWorld (its Api.lua: UnrealWorldAPI, for other addons; UnrealWorld-API.md section 7). Its
-- painted map is on Blizzard's WorldMapFrame canvas, the map underneath switched to the zone in view
-- (Nav.lua, map:SetMapID: OnMapChanged here) and the canvas's 0-1 still that zone's (Core.lua Rect,
-- the zone's C_Map.GetWorldPosFromMapPos rectangle), its art 10 levels inserted above
-- PIN_FRAME_LEVEL_MAP_EXPLORATION (Core.lua), all under the dig sites' level. With the game's Gamepad
-- UI on it shows a map of its own (UnrealWorldPadMap, Core.lua PadMap) over a see-through
-- WorldMapFrame: there, and on its world and continent views, GatherLayer.lua draws instead.
local function Unreal()
	local api = rawget(_G, "UnrealWorldAPI")
	return type(api) == "table" and (tonumber(api.version) or 0) >= 2 and api or nil
end
Map.Unreal = Unreal

local function UnrealActive()
	local api = Unreal()
	if not (api and type(api.IsActive) == "function") then return false end
	local ok, on = pcall(api.IsActive)
	return ok and on == true
end

-- UnrealWorld's own map for the Gamepad UI is up (ours, on WorldMapFrame, is not seen then).
local function UnrealPad()
	local pad = rawget(_G, "UnrealWorldPadMap")
	return Unreal() ~= nil and type(pad) == "table" and type(pad.IsShown) == "function" and pad:IsShown() and true or false
end
Map.UnrealPad = UnrealPad

-- OpenMap (its API.lua: OpenMapAPI, for other addons). Its stitched map is Blizzard's WorldMapFrame
-- with its own art on the canvas, 80 frame levels inserted above PIN_FRAME_LEVEL_MAP_EXPLORATION
-- (OpenMap Map/WorldMap.lua Setup, InsertFrameLevelAbove), and the map underneath switched to the
-- zone in view (map:SetMapID: OnMapChanged here), so the canvas's 0-1 is still that zone's
-- (API.CanvasFromWorldPos). It sets its view through map:OnCanvasScaleChanged on every frame of a pan
-- or zoom with the scroll container's target the scale it has (SetView), so IsZoomingIn/Out never say
-- yes; its "OpenMap_ViewChanged" callback comes a few times a second at most while the view moves,
-- the last one always (API.lua SendView).
local function OpenMap()
	local api = rawget(_G, "OpenMapAPI")
	return type(api) == "table" and api or nil
end

local function Stitched()
	local api = OpenMap()
	if not (api and type(api.IsStitched) == "function") then return false end
	local ok, on = pcall(api.IsStitched)
	return ok and on == true
end

local function SameScale()
	return grouped ~= nil and math.abs(Scale() - grouped) <= grouped * 1e-4
end

-- The zoom changed: sizes follow every frame of it; the spots are grouped again once it settles
-- (on OpenMap's stitched map: on its ViewChanged callback, Map.Install). The same scale again (a
-- pan): sizes only.
local function ScaleChanged()
	if Call(owner, "IsZoomingIn") or Call(owner, "IsZoomingOut") then
		Thickness()
		return
	end
	Thickness()
	if PadZooming() then
		SettleAfterPad()
		return
	end
	if SameScale() or Stitched() then return end
	if UnrealActive() then
		Settle(true)
		return
	end
	if frame and frame:IsVisible() then DrawPins() end
end
Map.ScaleChanged = ScaleChanged

-- OpenMap's view moved (its ViewChanged callback): the spots grouped again at a new scale.
local function ViewChanged()
	if not (frame and frame:IsVisible()) or SameScale() then return end
	DrawPins()
end
Map.ViewChanged = ViewChanged

-- The zone the map shows: its loop and its recorded spots. The loop's stop count.
-- ---------------------------------------------------------------------------------------------
-- The map's loop switch (Professionally Lost's world map button): a small button of ours in the map
-- canvas container's top right, under the game's own column there (Blizzard_WorldMap.lua
-- AddOverlayFrames: its tracking buttons at -2 and -34, 32 apart). A child frame of ours, no hook on
-- the map. A press flips "mapLoop" (ns.Set; Core.lua redraws). Shown with a gathering profession.
-- ---------------------------------------------------------------------------------------------

Map.BUTTON_ICON = 136065   -- Trade_Herbalism (client ManifestInterfaceActionIcon row 136065)
local button

local function ButtonTip(b)
	local tip = rawget(_G, "GameTooltip")
	if not tip then return end
	tip:SetOwner(b, "ANCHOR_LEFT")
	tip:AddLine(ns.L["Gathering Loop on Map"], 1, 1, 1)
	local on = Map.On()
	tip:AddLine(on and ns.L["On"] or ns.L["Off"], on and 0.25 or 0.6, on and 0.75 or 0.6, on and 0.25 or 0.6)
	tip:Show()
end

local function ButtonPaint()
	if not button then return end
	local G = ns.Gathering
	local has = G and G.Skills and next(G.Skills()) ~= nil
	button:SetShown(has and Map.ButtonOn() and true or false)
	button.icon:SetDesaturated(not Map.On())
	button.icon:SetAlpha(Map.On() and 1 or 0.6)
end

function Map.Button() return button end

local function BuildButton(map)
	if button or not ns.Set then return end
	local box = Call(map, "GetCanvasContainer")
	if type(box) ~= "table" then return end
	local wm = rawget(_G, "WorldMapFrame")
	local y = -2
	if type(wm) == "table" then
		if wm.WorldMapTrackingOptionsButton then y = y - 32 end
		if wm.WorldMapTrackingPinButton then y = y - 32 end
	end
	local b = CreateFrame("Button", nil, box)
	b:SetSize(28, 28)
	b:SetPoint("TOPRIGHT", box, "TOPRIGHT", -6, y - 2)
	b:SetFrameLevel((box:GetFrameLevel() or 0) + 20)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints(b)
	b.icon:SetTexture(Map.BUTTON_ICON)
	b:SetScript("OnClick", function()
		ns.Set("mapLoop", not Map.On())
		ButtonPaint()
		if b:IsMouseOver() then ButtonTip(b) end
	end)
	b:SetScript("OnEnter", ButtonTip)
	b:SetScript("OnLeave", PinLeave)
	button = b
	ButtonPaint()
end

-- The frame level of the game's dig sites (Blizzard_WorldMap.lua's AddFrameLevel order: over the
-- map's highlight). Read anew each draw: an addon that inserts levels below it after ours was added
-- moves every level above them up (MapCanvas_PinFrameLevelsManager.lua AddDefinition). OpenMap
-- inserts its art's 80 at its PLAYER_LOGIN (Map/WorldMap.lua Setup); this file adds its provider at
-- its own PLAYER_LOGIN, and Recipes loads before OpenMap: a level read once stayed under the art.
local function Level()
	local m = Call(owner, "GetPinFrameLevelsManager")
	local level = m and Call(m, "GetValidFrameLevel", "PIN_FRAME_LEVEL_DIG_SITE")
	return type(level) == "number" and level or nil
end

-- Our frame at that level, and always over OpenMap's stitched art (OpenMapAPI.ArtTopLevel: "a frame
-- of yours at a fixed level on it needs to be above this"). Out of a fight only (OpenMap lifts canvas
-- frames once combat ends, Map/Compat.lua); the draw after it puts it right (PLAYER_REGEN_ENABLED).
local function Lift()
	if not frame or Combat() then return end
	local level = Level()
	local api = OpenMap()
	local top
	if api and type(api.ArtTopLevel) == "function" then
		local ok, t = pcall(api.ArtTopLevel)
		if ok and type(t) == "number" then top = t end
	end
	if top and (not level or level <= top) then level = top + 1 end
	if level and frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
	-- (The loop button over UnrealWorld's darkened map edge: its edge frame on the scroll container
	-- sits at PIN_FRAME_LEVEL_PAINTEDMAP + 9, and it lifts the map's own corner buttons 10 over that
	-- (Window.lua Vignette, LiftOverlays). Only with UnrealWorld loaded: GetValidFrameLevel answers
	-- the default level for a name nobody added.)
	if button and Unreal() then
		local m = Call(owner, "GetPinFrameLevelsManager")
		local edge = m and Call(m, "GetValidFrameLevel", "PIN_FRAME_LEVEL_PAINTEDMAP")
		if type(edge) == "number" and (button:GetFrameLevel() or 0) < edge + 19 then button:SetFrameLevel(edge + 19) end
	end
end
Map.Lift = Lift

function Map.Draw()
	ButtonPaint()
	-- (UnrealWorld's own map for the Gamepad UI is up: ours is not seen; GatherLayer.lua draws on its.)
	if UnrealPad() then
		Clear()
		return 0
	end
	Lift()
	local n = DrawLoop()
	DrawPins()
	return n
end

-- What is drawn now (tests): lines, dots, pins.
function Map.Drawn() return drawn.lines, drawn.dots, drawn.pins end

-- A pin drawn now (tests): its frame.
function Map.Pin(i) return i <= drawn.pins and pins[i] or nil end

-- Drawn again while the map shows (a setting, new needs, new spots, the data arriving).
function Map.Refresh()
	ButtonPaint()
	-- (UnrealWorld's views GatherLayer.lua draws on: theirs again too.)
	if ns.GatherLayer then ns.GatherLayer.Changed() end
	if frame and frame:IsVisible() then return Map.Draw() end
	if not Map.On() then ClearLoop() end
	if not (Map.PinsOn() or Map.GrindOn() or Map.VendorsOn()) then ClearPins() end
	return 0
end

-- One time per settings profile (5.3.0): the grind and vendor pins got switches of their own. A
-- player who had turned their old switch off keeps them off: "mapLoop" off turns "mapGrind" off,
-- "zoneVendors" off turns "mapVendors" off. The mark ("mapSwitches", Core.lua's DEFAULTS) is kept with
-- the switches, in the Daylight UI profile (or the stand-in's settings), so an alt on the same
-- profile never runs it again over a switch turned back on. Run at Login, when the settings are there.
function Map.Migrate()
	if not ns.Set or ns.Get("mapSwitches") == 1 then return false end
	if not ns.Set("mapSwitches", 1) then return false end
	if ns.Get("mapLoop") == false then ns.Set("mapGrind", false) end
	if ns.Get("zoneVendors") == false then ns.Set("mapVendors", false) end
	return true
end
if ns.me and ns.me.On then ns.me.On("Login", function() Map.Migrate() end) end

-- ---------------------------------------------------------------------------------------------
-- The map's data provider
-- ---------------------------------------------------------------------------------------------

local function Build(map)
	if frame then return end
	owner = map
	local c = Call(map, "GetCanvas")
	if type(c) ~= "table" then return end
	canvas = c
	frame = CreateFrame("Frame", nil, canvas)
	frame:SetAllPoints(canvas)
	if frame.EnableMouse then frame:EnableMouse(false) end
	Lift()
	BuildButton(map)
end

-- Adds the provider to the world map once it exists (Blizzard_WorldMap), out of a fight.
function Map.Install()
	if provider then return true end
	local wm = rawget(_G, "WorldMapFrame")
	local base = rawget(_G, "MapCanvasDataProviderMixin")
	local mix = rawget(_G, "CreateFromMixins")
	if type(wm) ~= "table" or type(wm.AddDataProvider) ~= "function" or type(base) ~= "table" or type(mix) ~= "function" then
		return false
	end
	if Combat() then return false end
	local p = mix(base)
	function p:OnAdded(map)
		base.OnAdded(self, map)
		Build(map)
	end
	-- (UnrealWorld calls copies of every map provider for the maps round the one shown: a table on
	-- ours, its own owningMap, RefreshAllData and RemoveAllData (Union.lua Run and Clear). Ours draws
	-- only the map shown, through itself: a copy's call is let go, or each would draw it all again, and
	-- a copy's RemoveAllData wipe what the map shows.)
	p.RemoveAllData = function(self)
		if self ~= provider then return end
		if ns.GatherTerrain then ns.GatherTerrain.Cancel() end
		Clear()
	end
	-- (Closing the map calls each provider's OnHide only, Blizzard_MapCanvas.lua:130-141 (forever);
	-- RemoveAllData comes only from RemoveDataProvider, :197. The ground job stops here, M1.)
	p.OnHide = function()
		if ns.GatherTerrain then ns.GatherTerrain.Cancel() end
		if settle then settle:Hide() end
	end
	p.RefreshAllData = function(self)
		if self ~= provider then return end
		Map.Draw()
	end
	p.OnMapChanged = function()
		if ns.GatherTerrain then ns.GatherTerrain.Cancel() end
		Map.Draw()
	end
	p.OnCanvasSizeChanged = function() Map.Draw() end
	p.OnCanvasScaleChanged = function() ScaleChanged() end
	provider = p
	local ok = pcall(wm.AddDataProvider, wm, p)
	if not ok then provider = nil end
	local api = OpenMap()
	if ok and api and type(api.RegisterCallback) == "function" then
		-- (CallbackHandler-1.0: called with the event's name first; nothing else is read.)
		pcall(api.RegisterCallback, Map, "OpenMap_ViewChanged", function() ViewChanged() end)
	end
	return ok
end

if ns.OnGather then ns.OnGather(function() Map.Refresh() end) end
-- (A spot saved while the map shows: its pin at once. The loop was let go first, GatherLoop.lua.)
if ns.GatherFinds and ns.GatherFinds.Listen then ns.GatherFinds.Listen(function() Map.Refresh() end) end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", function(_, event, name)
		if event == "ADDON_LOADED" and name ~= "Blizzard_WorldMap" then return end
		if not provider then Map.Install() end
		if event == "PLAYER_REGEN_ENABLED" or event == "SKILL_LINES_CHANGED" then Map.Refresh() end
	end)
end
