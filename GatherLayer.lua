-- The gathering loop, recorded spots, Skinning grind spots and pattern vendors on UnrealWorld's map
-- where GatherMap.lua's provider can't show them: its world and continent views (the provider draws a
-- zone the map shows only), and its own map for the game's Gamepad UI (UnrealWorldPadMap, over a
-- see-through WorldMapFrame that holds our provider). UnrealWorld's API for other addons
-- (UnrealWorld-API.md section 7; Api.lua UnrealWorldAPI, version 2):
--   * RegisterLayer(key, draw(view), hide()): draw runs after each update of its map (Core.lua Update:
--     a pan, a zoom, another map), hide when its map isn't up. view.canvas: the map's canvas
--     (WorldMapFrame's, or its pad map's); view.ToCanvas(map, u, v) -> canvas x, y (y down);
--     view.level: its names' frame level; view.px: canvas units per screen unit; view.host,
--     view.mapType (1 the world, 2 a continent, 3 a zone or closer); view.width, height.
--   * (map, u, v): the continent's instance map and world yards, u = -worldY, v = -worldX: the
--     rectangle of a zone is C_Map.GetWorldPosFromMapPos of its (0, 0) and (1, 1), as UnrealWorld's
--     own Core.lua Rect works it out (MapDocumentation GetWorldPosFromMapPos -> continentID, worldPosition).
-- Where WorldMapFrame shows a zone, the provider draws (the same canvas, its 0-1 that zone's): this
-- layer stands aside there, so nothing shows twice.
-- Work: positions only when what the canvas shows changes (its map, size, the data); a zoom changes
-- sizes only, and the spots are grouped again once the scale holds (a bounded OnUpdate, as
-- GatherMap.lua's). Loops: those worked out already (GatherLoop's kept ones), plus the player's
-- zone's; nothing else is solved here. On the world's view: loops and recorded spots only.
local _, ns = ...
if not ns.ok then return end

local Layer = {}
ns.GatherLayer = Layer

Layer.KEY = "GloweysRecipes.Gathering"
Layer.STILL_FRAMES = 2
local WORLD_TYPE, CONTINENT_TYPE = 1, 2

local secret = rawget(_G, "issecretvalue")
local function Combat() return InCombatLockdown and InCombatLockdown() or false end
local function Num(v) return type(v) == "number" and not (secret and secret(v)) and v == v end

local root, view
local lines, dots, pins = {}, {}, {}
local drawn = { lines = 0, dots = 0, pins = 0 }
local spots, extras = {}, {}     -- canvas-unit spots ({ x, y, look }) and grind/vendor specs, of the last build
local builtKey, groupedPx, sizedPx
local version = 0

-- ---------------------------------------------------------------------------------------------
-- Where a zone is in UnrealWorld's terms
-- ---------------------------------------------------------------------------------------------

local rects = {}
-- `zone`'s rectangle: { map, u0, v0, u1, v1 } or false (no world position: an instance, a secret).
function Layer.Rect(zone)
	if rects[zone] ~= nil then return rects[zone] end
	local r = false
	local C, make = rawget(_G, "C_Map"), rawget(_G, "CreateVector2D")
	if type(zone) == "number" and type(C) == "table" and type(C.GetWorldPosFromMapPos) == "function" and type(make) == "function" then
		local ok0, c0, p0 = pcall(C.GetWorldPosFromMapPos, zone, make(0, 0))
		local ok1, c1, p1 = pcall(C.GetWorldPosFromMapPos, zone, make(1, 1))
		if ok0 and ok1 and Num(c0) and c0 == c1 and p0 and p1 and p0.GetXY and p1.GetXY then
			local x0, y0 = p0:GetXY()
			local x1, y1 = p1:GetXY()
			if Num(x0) and Num(y0) and Num(x1) and Num(y1) and x0 ~= x1 and y0 ~= y1 then
				r = { map = c0, u0 = -y0, v0 = -x0, u1 = -y1, v1 = -x1 }
			end
		end
	end
	rects[zone] = r
	return r
end

-- (x, y) of `zone` (0-1) on the view's canvas, or nil.
local function ToCanvas(v, r, x, y)
	local cx, cy = v.ToCanvas(r.map, r.u0 + x * (r.u1 - r.u0), r.v0 + y * (r.v1 - r.v0))
	if Num(cx) and Num(cy) then return cx, cy end
end

local continentOf = {}
-- The continent map `zone` lies in (the map's parents up to one the game calls a continent), or nil.
local function Continent(zone)
	if continentOf[zone] ~= nil then return continentOf[zone] or nil end
	local C = rawget(_G, "C_Map")
	local id, guard, found = zone, 0, false
	while type(C) == "table" and type(C.GetMapInfo) == "function" and id and guard < 10 do
		local info = C.GetMapInfo(id)
		if type(info) ~= "table" then break end
		if info.mapType == CONTINENT_TYPE then found = id break end
		id, guard = info.parentMapID, guard + 1
	end
	continentOf[zone] = found
	return found or nil
end

-- The zones a view draws: the zone itself (the pad map closer than a continent), a continent's zones,
-- or every zone (the world). Zones: the gathering data's, those with recorded spots, the player's.
local function Zones(v)
	if v.mapType and v.mapType >= 3 then return { v.host } end
	local set, out = {}, {}
	local function Add(zone)
		if type(zone) ~= "number" or set[zone] then return end
		if v.mapType == CONTINENT_TYPE and Continent(zone) ~= v.host then return end
		set[zone] = true
		out[#out + 1] = zone
	end
	for zone in pairs(rawget(ns, "GatherZones") or {}) do Add(zone) end
	local F = ns.GatherFinds
	for _, zone in ipairs(F and F.Zones and F.Zones() or {}) do Add(zone) end
	Add(ns.Zone and ns.Zone.Map())
	table.sort(out)
	return out
end
Layer.Zones = Zones

-- ---------------------------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------------------------

local function Map() return ns.GatherMap end

local function Clear()
	for i = 1, drawn.lines do lines[i]:Hide() end
	for i = 1, drawn.dots do dots[i]:Hide() end
	for i = 1, drawn.pins do pins[i]:Hide() end
	drawn.lines, drawn.dots, drawn.pins = 0, 0, 0
end

-- A pin's width on screen: 35 yards across on a zone (GatherMap's rule), the least on a continent
-- or the world, where a zone is a few hundred pixels at most.
local function PinPx(v, zone)
	local M = Map()
	if v.mapType and v.mapType >= 3 then
		local r = Layer.Rect(zone)
		local yd = r and math.abs(r.u1 - r.u0)
		if yd and yd > 0 and Num(v.width) and v.width > 0 and Num(v.px) and v.px > 0 then
			local ydPerPx = yd / v.width * v.px
			return math.max(M.MIN_PX, math.min(M.MAX_PX, M.PIN_YD / ydPerPx))
		end
	end
	return M.MIN_PX
end

local function Root(v)
	if not root then
		root = CreateFrame("Frame", nil, v.canvas)
		if root.EnableMouse then root:EnableMouse(false) end
	end
	if not Combat() then
		if root:GetParent() ~= v.canvas then root:SetParent(v.canvas) end
		root:ClearAllPoints()
		root:SetAllPoints(v.canvas)
		-- (Over its names, fog and markers: markers at its names' level + 2, Api.lua DrawMarks.)
		local level = (tonumber(v.level) or 1) + 3
		if root:GetFrameLevel() ~= level then root:SetFrameLevel(level) end
	end
	root:Show()
	return root
end

local function Line(i)
	local line = lines[i]
	if not line then
		line = root:CreateLine(nil, "ARTWORK")
		lines[i] = line
	end
	return line
end

local function Dot(i)
	local dot = dots[i]
	if not dot then
		dot = root:CreateTexture(nil, "OVERLAY")
		dot:SetTexture(Map().DISC)
		dots[i] = dot
	end
	return dot
end

-- A loop drawn: its walking line (or the straight edges) and a dot at each stop.
local function DrawLoop(v, r, res)
	local M = Map()
	local loop = res and res.loop
	if type(loop) ~= "table" or #loop < 2 then return end
	local seq = type(res.path) == "table" and #res.path >= 2 and res.path or loop
	local cr, cg, cb = M.LineColor()
	local m = #seq
	for i = 1, m do
		if m > 2 or i == 1 then
			local ax, ay = ToCanvas(v, r, seq[i].x, seq[i].y)
			local bx, by = ToCanvas(v, r, seq[i % m + 1].x, seq[i % m + 1].y)
			if ax and bx then
				local line = Line(drawn.lines + 1)
				drawn.lines = drawn.lines + 1
				line:ClearAllPoints()
				line:SetStartPoint("TOPLEFT", root, ax, -ay)
				line:SetEndPoint("TOPLEFT", root, bx, -by)
				line:SetColorTexture(cr, cg, cb, M.ALPHA)
				line:Show()
			end
		end
	end
	local color = ns.GatherTips and ns.GatherTips.Color
	for _, stop in ipairs(loop) do
		local x, y = ToCanvas(v, r, stop.x, stop.y)
		if x then
			local dot = Dot(drawn.dots + 1)
			drawn.dots = drawn.dots + 1
			local col = color and color(stop.difficulty) or { 1, 1, 1 }
			dot:SetVertexColor(col[1], col[2], col[3], 1)
			dot:ClearAllPoints()
			dot:SetPoint("CENTER", root, "TOPLEFT", x, -y)
			dot:Show()
		end
	end
end

-- Lines' thickness and dots' and pins' sizes for the zoom now (canvas units: screen size * view.px).
local function Size(v)
	local M = Map()
	local px = v.px or 1
	for i = 1, drawn.lines do lines[i]:SetThickness(M.LINE_PX * px) end
	for i = 1, drawn.dots do dots[i]:SetSize(M.DOT_PX * px, M.DOT_PX * px) end
	local pin = PinPx(v, v.host) * px
	for i = 1, drawn.pins do
		local p = pins[i]
		p:SetSize(pin, pin)
		p.icon:SetSize(pin * M.ICON_SHARE, pin * M.ICON_SHARE)
	end
	sizedPx = px
end

local function Pin(i, spec)
	local M = Map()
	local p = pins[i]
	if not p then
		p = M.NewPin(root)
		pins[i] = p
	end
	M.Dress(p, spec)
	if p.SetFrameLevel and not Combat() then p:SetFrameLevel(root:GetFrameLevel() + (spec.top and 2 or 1)) end
	p:ClearAllPoints()
	p:SetPoint("CENTER", root, "TOPLEFT", spec.x, spec.y and -spec.y or 0)
	p:Show()
	return p
end

-- The pins again: the spots grouped at the zoom now, then the grind and vendor pins.
local function DrawPins(v)
	local M = Map()
	for i = 1, drawn.pins do pins[i]:Hide() end
	drawn.pins = 0
	local n = 0
	local reach = M.MERGE * PinPx(v, v.host) * (v.px or 1)
	if #spots > 0 and reach > 0 then
		for _, spec in ipairs(M.SpotSpecs(spots, 1, 1, reach)) do
			if n >= M.MAX_PINS then break end
			n = n + 1
			Pin(n, spec)
		end
	end
	for _, spec in ipairs(extras) do
		if n >= M.MAX_PINS then break end
		n = n + 1
		Pin(n, spec)
	end
	drawn.pins = n
	groupedPx = v.px
end

-- Everything again for what the canvas shows now.
local function Build(v)
	local M = Map()
	Clear()
	spots, extras = {}, {}
	local Loop = ns.GatherLoop
	local here = ns.Zone and ns.Zone.Map()
	local looks = {}
	local world = v.mapType == WORLD_TYPE
	local needed
	if not world and M.GrindOn() and ns.BagMarks and ns.BagMarks.Needs then
		needed = {}
		for item in pairs(ns.BagMarks.Needs()) do needed[item] = true end
	end
	for _, zone in ipairs(Zones(v)) do
		local r = Layer.Rect(zone)
		if r then
			if M.On() and Loop then
				local res = Loop.Kept(zone)
				if not res and zone == here and not Combat() and Loop.For then res = Loop.For(zone) end
				DrawLoop(v, r, res)
			end
			if M.PinsOn() and #spots < M.MAX_PINS then
				for _, s in ipairs(M.SpotList(zone, looks)) do
					local x, y = ToCanvas(v, r, s.x, s.y)
					if x then spots[#spots + 1] = { x = x, y = y, look = s.look } end
				end
			end
			if not world then
				for _, list in ipairs({ M.GrindSpecs(zone, needed), M.VendorSpecs(zone) }) do
					for _, spec in ipairs(list) do
						local x, y = ToCanvas(v, r, spec.x, spec.y)
						if x then
							spec.x, spec.y = x, y
							extras[#extras + 1] = spec
						end
					end
				end
			end
		end
	end
	DrawPins(v)
	Size(v)
end

-- ---------------------------------------------------------------------------------------------
-- The bounded settle: the spots grouped again once a zoom's scale holds
-- ---------------------------------------------------------------------------------------------

local settle, settleLast, settleSame
local function Settle()
	if not settle then
		settle = CreateFrame("Frame")
		settle:Hide()
		settle:SetScript("OnUpdate", function(self)
			local px = view and view.px
			if settleLast and px and math.abs(px - settleLast) <= px * 1e-4 then
				settleSame = settleSame + 1
			else
				settleSame = 0
			end
			settleLast = px
			if settleSame < Layer.STILL_FRAMES then return end
			self:Hide()
			if view and root and root:IsVisible() then
				DrawPins(view)
				Size(view)
			end
		end)
	end
	settleLast, settleSame = nil, 0
	settle:Show()
end
function Layer.Settling() return settle ~= nil and settle:IsShown() end
function Layer.SettleFrame() return settle end

-- ---------------------------------------------------------------------------------------------
-- UnrealWorld's calls
-- ---------------------------------------------------------------------------------------------

function Layer.Hide()
	if settle then settle:Hide() end
	if root then root:Hide() end
	builtKey = nil
end

-- Whether WorldMapFrame's own provider (GatherMap.lua) draws this view: a zone on WorldMapFrame.
local function ProviderDraws(v)
	local wm = rawget(_G, "WorldMapFrame")
	local canvas = type(wm) == "table" and type(wm.GetCanvas) == "function" and wm:GetCanvas()
	return v.canvas == canvas and (v.mapType or 3) >= 3
end

function Layer.Draw(v)
	local M = Map()
	if not (M and v and v.canvas and type(v.ToCanvas) == "function") or not M.DrawOn() or ProviderDraws(v) then
		Layer.Hide()
		return
	end
	view = v
	Root(v)
	local key = table.concat({ tostring(v.canvas), tostring(v.host), tostring(v.width), tostring(v.height), version }, "|")
	if key ~= builtKey then
		builtKey = key
		Build(v)
		return
	end
	-- (The same map: a pan does nothing; a zoom sizes now and groups the spots once it holds.)
	if sizedPx and v.px and math.abs(v.px - sizedPx) <= v.px * 1e-4 then return end
	Size(v)
	if #spots > 0 and not (groupedPx and math.abs(v.px - groupedPx) <= v.px * 1e-4) then Settle() end
end

-- Something drawn changed (a setting, a spot, a loop, the data): UnrealWorld draws again soon.
function Layer.Changed()
	version = version + 1
	builtKey = nil
	local M = Map()
	local api = M and M.Unreal and M.Unreal()
	if api and type(api.Refresh) == "function" then pcall(api.Refresh) end
end

function Layer.Drawn() return drawn.lines, drawn.dots, drawn.pins end
function Layer.Pin(i) return i <= drawn.pins and pins[i] or nil end
function Layer.Dot(i) return i <= drawn.dots and dots[i] or nil end
function Layer.Root() return root end

-- Registered once UnrealWorld is there (it loads after Recipes: its API at PLAYER_LOGIN).
local registered = false
function Layer.Register()
	if registered then return true end
	local M = Map()
	local api = M and M.Unreal and M.Unreal()
	if not (api and type(api.RegisterLayer) == "function") then return false end
	local ok = pcall(api.RegisterLayer, Layer.KEY, Layer.Draw, Layer.Hide)
	registered = ok
	return ok
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
	f:SetScript("OnEvent", function() Layer.Register() end)
end
