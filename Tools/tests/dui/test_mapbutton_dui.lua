-- mods: Skins
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The world map's Gathering Loop button (GatherMap.lua BuildButton) against Daylight UI's REAL tab look.
-- Owner, 2026-12-15, with a screenshot of the map: "the gathering button on the map doesn't fit the theme";
-- the map's other buttons (OpenMap's, along its edge) wear Addon Skins' tiles (Packs/OpenMap.lua
-- EdgeTabSetup -> Core.lua ns.SideTile): Daylight UI's "tab" shell made by its skin kit
-- (DaylightUI_Skins/Kit.lua Kit.Shell(frame, "tab"), drawn lite), 28 square, the icon cropped 4 in, at
-- 0.72 until hovered or on, the edge in the accent while on and Kit.ROW_HOVER under the mouse.
-- Here a frame dressed by the real Kit.Shell(f, "tab") and Kit.Paint is the reference, and the button
-- must draw the same: size, edge thickness and color, background color and alpha, icon inset and crop,
-- in each state. Fails on the old code (a bare 28 x 28 icon, desaturated while off: no edges, no
-- background, no crop).
local colorOf, coordOf, sizeOf = {}, {}, {}
do
	-- (The stand-in keeps no color texture, crop or region size: kept here as the client keeps them.)
	local probe = CreateFrame("Frame"):CreateTexture()
	local mt = getmetatable(probe)
	local index = mt.__index
	local function get(s, k)
		if type(index) == "function" then return index(s, k) end
		return index[k]
	end
	mt.__index = function(s, k)
		if k == "SetColorTexture" then return function(o, r, g, b, a) colorOf[o] = { r, g, b, a or 1 } end end
		if k == "SetTexCoord" then return function(o, ...) coordOf[o] = { ... } end end
		if k == "SetHeight" then return function(o, h) sizeOf[o] = sizeOf[o] or {} sizeOf[o].h = h end end
		if k == "SetWidth" then return function(o, w) sizeOf[o] = sizeOf[o] or {} sizeOf[o].w = w end end
		return get(s, k)
	end
end
Login()
Advance(3)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
Advance(0.5)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local Kit = NSOF.DaylightUI_Skins and NSOF.DaylightUI_Skins.Kit
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	out[#out + 1] = (ok and "ok   " or "FAIL ") .. tag .. (detail and ("  [" .. tostring(detail) .. "]") or "")
	if not ok then fails[#fails + 1] = tag end
end
local function near(a, b, e) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (e or 0.002) end
local function same(c1, c2, what)
	local ok = type(c1) == "table" and type(c2) == "table" and near(c1[1], c2[1]) and near(c1[2], c2[2]) and near(c1[3], c2[3])
		and near(c1[4] or 1, c2[4] or 1)
	local function s(c) return type(c) == "table" and ("%.3f %.3f %.3f %.2f"):format(c[1], c[2], c[3], c[4] or 1) or tostring(c) end
	check(what, ok, s(c1) .. " vs " .. s(c2))
end
check("Daylight UI's skin kit is loaded", Kit ~= nil and type(Kit.Shell) == "function")

-- Herbalism: the button shows.
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Herbalism", 136065, 50, 300, 0, 0, 182 end end
if ns.Gathering.Forget then ns.Gathering.Forget() end
ns.Set("mapLoop", true)
-- The world map, as the game's WorldMapFrame offers it to a data provider.
local box = CreateFrame("Frame", nil, UIParent)
local canvas = CreateFrame("Frame", nil, box)
local map = { providers = {} }
function map.GetCanvas() return canvas end
function map.GetCanvasContainer() return box end
function map.GetMapID() return 1429 end
function map.GetCanvasScale() return 1 end
function map.GetPinFrameLevelsManager() return { GetValidFrameLevel = function() return 2000 end } end
function map.AddDataProvider(self, p) self.providers[#self.providers + 1] = p p:OnAdded(self) end
MapCanvasDataProviderMixin = { OnAdded = function(self, m) self.owningMap = m end }
CreateFromMixins = function(base) local t = {} for k, v in pairs(base) do t[k] = v end return t end
WorldMapFrame = map
check("the provider is added", ns.GatherMap.Install())
local b = ns.GatherMap.Button()
check("the button is made, shown with Herbalism", b ~= nil and b:IsShown())

-- The reference: Daylight UI's tab shell on a frame of the same size, painted as Addon Skins paints a tile.
local ref = CreateFrame("Frame", nil, UIParent)
ref:SetSize(28, 28)
local s = Kit.Shell(ref, "tab")
check("the reference is Daylight UI's lite tab shell (four edges and a background)", s and s.lite and #s.edges == 4 and s.bg ~= nil)

check("28 x 28, the tile on OpenMap's 32 x 34 edge tabs", near(b:GetWidth(), 28) and near(b:GetHeight(), 28), b:GetWidth())
local function edges(list)
	local e = {}
	for i = 1, 4 do e[i] = list[i] end
	return e
end
local mine, theirs = edges(b.edges or {}), edges(s.edges)
check("four edges", #mine == 4)
local T = D.Pixel.Px(b, 2)
check("the edges are 2 screen pixels (Daylight UI's Pixel.Px)", near(sizeOf[mine[1]] and sizeOf[mine[1]].h, T)
	and near(sizeOf[mine[3]] and sizeOf[mine[3]].w, T), sizeOf[mine[1]] and sizeOf[mine[1]].h)
check("as thick as the reference's", near(sizeOf[mine[1]] and sizeOf[mine[1]].h, sizeOf[theirs[1]] and sizeOf[theirs[1]].h))

-- Off, at rest: the neutral edge, the dark background, the icon dimmed.
ns.Set("mapLoop", false)
ns.GatherMap.Refresh()
Kit.Paint(s, Kit.TAB_BORDER)
for i = 1, 4 do same(colorOf[mine[i]], colorOf[theirs[i]], "off: edge " .. i .. " in the reference's neutral color") end
same(colorOf[b.bg], colorOf[s.bg], "the background: the reference's color and alpha")
check("off: the icon at 0.72", near(b.icon:GetAlpha(), 0.72), b.icon:GetAlpha())
check("never desaturated (the dressed tiles aren't)", not (b.icon.IsDesaturated and b.icon:IsDesaturated()))
local c = coordOf[b.icon]
check("the icon cropped 0.08-0.92 as the tiles' icons", c and near(c[1], 0.08) and near(c[2], 0.92) and near(c[3], 0.08) and near(c[4], 0.92))
local p1 = { b.icon:GetPoint(1) }
local p2 = { b.icon:GetPoint(2) }
check("the icon 4 in from each side", p1[1] == "TOPLEFT" and near(p1[4], 4) and near(p1[5], -4) and p2[1] == "BOTTOMRIGHT"
	and near(p2[4], -4) and near(p2[5], 4))

-- The mouse on it: the reference's hover edge, the icon whole.
b:GetScript("OnEnter")(b)
Kit.Paint(s, Kit.ROW_HOVER)
same(colorOf[mine[1]], colorOf[theirs[1]], "hover: the edge in Kit.ROW_HOVER")
check("hover: the icon whole", near(b.icon:GetAlpha(), 1))
b:GetScript("OnLeave")(b)
if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end

-- On: the accent edge, the icon whole.
b:Click()
local ar, ag, ab = D.API.Accent()
Kit.Paint(s, { ar, ag, ab })
check("a click turned it on", ns.GatherMap.On())
for i = 1, 4 do same(colorOf[mine[i]], colorOf[theirs[i]], "on: edge " .. i .. " in the accent") end
check("on: the icon whole", near(b.icon:GetAlpha(), 1))

WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #ERRORS, table.concat(ERRORS, "\n--\n"))
