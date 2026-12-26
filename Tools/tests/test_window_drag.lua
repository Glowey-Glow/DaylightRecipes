-- The Recipes window dragged by its header (.dds/state.json, the owner's report of 2026-12-22): after a change of Window Size
-- it vanished at the drag and stayed gone, also with the size set back. Over the real Window.lua, WindowState.lua and
-- Modules/Look.lua.
--   D1 as far as the cursor, its place saved and found again      D2 off every edge and back
--   D3 every way a drag ends                                      D4 no place to read
--   D5 the body, the header's right click                         D6 another session
--   D7 the mock itself                                            D8 the Blizzard Layout, with the tabs that hang off it
-- The cause isn't proven. Daylight UI's author reports that the game's StartMoving made a player's frame vanish for good
-- (DaylightUI/Movers.lua:960-964). No file of the client says so, so here it is taken as the worst case: a frame given to
-- StartMoving has no anchor and no place from then on and isn't drawn, whatever is set on it. A window that is still dragged by it
-- fails here.
-- Not here: whether the game sends the press to the header, the Auction House's dock, Daylight UI's window room.
-- The window's world is test_look_shell.lua's (a test file can't load another), with these changes: a frame lies where its
-- anchors and scales put it, the clamp to the screen with it; UIParent has a scale of its own; the cursor is in screen pixels; and
-- the whole world can be made again on the same saved variables (Session).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/WindowState.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "run from the plugin's folder")

local function ok(cond, what) return T.ok(cond, what) end
local function eq(got, want, what) return T.eq(got, want, what) end

-- ---- the game ----------------------------------------------------------------------------------
local FIGHT, NOW = false, 100
local CURSOR, DOWN = { 0, 0 }, false      -- the mouse in screen pixels from the bottom left, and its left button
local ERRORS, timers = {}, {}
local BLOCKED = {}                        -- calls the game would refuse: the window anchored in a fight
local DROPDOWN

geterrorhandler = function() return function(e) ERRORS[#ERRORS + 1] = tostring(e) end end
function InCombatLockdown() return FIGHT end
function GetTime() return NOW end
function time() return 1700000000 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function IsModifiedClick() return false end
function IsShiftKeyDown() return false end
function CursorHasItem() return false end
function ClearCursor() end
function GetCursorPosition() return CURSOR[1], CURSOR[2] end
function IsMouseButtonDown(button) return DOWN and (button == nil or button == "LeftButton") end
function issecretvalue() return false end
function StaticPopup_Show() end
function StaticPopup_Hide() end
StaticPopupDialogs = {}
UISpecialFrames = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_Timer = {
	After = function(_, fn) timers[#timers + 1] = fn end,
	NewTicker = function() return { Cancel = function() end } end,
}
local function Flush()
	for _ = 1, 20 do
		if #timers == 0 then break end
		local list = timers
		timers = {}
		for _, fn in ipairs(list) do fn() end
	end
end

local PROTECTED = { SetPoint = true, ClearAllPoints = true, SetSize = true, SetWidth = true, SetHeight = true,
	SetParent = true, SetFrameStrata = true, SetFrameLevel = true, Show = true, Hide = true, SetShown = true,
	SetAllPoints = true, StartMoving = true, Raise = true }
local ANCHORS = { SetPoint = true, ClearAllPoints = true, SetAllPoints = true, StartMoving = true }
-- (test_look_shell.lua's list, checked against the client's API documentation, and of simplescriptregionapidocumentation.lua,
-- simplescriptregionresizingapidocumentation.lua and simpleframeapidocumentation.lua: GetRight, GetCenter, GetPoint, GetNumPoints,
-- ClearPoint, GetClampRectInsets, IsClampedToScreen. Any other raises.)
local VERIFIED = {}
for name in ([[
ClearAllPoints Click CreateTexture EnableMouse EnableMouseWheel GetBottom GetEffectiveScale
GetFrameLevel GetFrameStrata GetHeight GetLeft GetParent GetRect GetScale GetScript
GetStringHeight GetStringWidth GetText GetTop GetUnboundedStringWidth GetVerticalScroll
GetVerticalScrollRange GetWidth Hide HookScript IsMouseOver IsShown IsTruncated IsVisible
RegisterEvent RegisterForClicks RegisterForDrag RegisterUnitEvent SetAllPoints SetAlpha
SetAtlas SetAttribute SetBlendMode SetClampedToScreen SetClipsChildren SetColorTexture SetDesaturated SetFrameLevel
SetFrameStrata SetHeight SetHorizTile SetIgnoreParentAlpha SetJustifyH SetMinMaxValues SetStatusBarColor SetMovable SetParent
SetPoint SetScale SetScript SetScrollChild SetShown SetSize SetTexCoord SetText SetTextColor
SetTexture SetToplevel SetUserPlaced SetValue SetVertexColor SetVerticalScroll SetWidth SetWordWrap Show
StartMoving StopMovingOrSizing UnregisterEvent
CreateMaskTexture AddMaskTexture SetClampRectInsets
GetObjectType GetName SetMouseClickEnabled IsMouseClickEnabled
ClearFocus SetFocus
SetMotionScriptsWhileDisabled UpdateScrollChildRect
GetRight GetCenter GetPoint GetNumPoints ClearPoint GetClampRectInsets IsClampedToScreen
]]):gmatch("%S+") do VERIFIED[name] = true end
local IMPL = {}
local MT = {}
MT.__index = function(t, k)
	if type(k) ~= "string" or not k:match("^%u") then return nil end
	if not VERIFIED[k] and rawget(t, "kind") ~= "GameTooltip" then
		error("widget method not verified against the client's API documentation: " .. k, 2)
	end
	local impl = IMPL[k]
	local fn = function(self, ...)
		if FIGHT and PROTECTED[k] and rawget(self, "secure") then error("protected call " .. k .. " on the secure Stop in a fight", 2) end
		-- (The window is protected in a fight while a secure stand-in lies on it: anchoring it then is refused.)
		if FIGHT and ANCHORS[k] and rawget(self, "guarded") then
			BLOCKED[#BLOCKED + 1] = k
			return
		end
		if impl then return impl(self, ...) end
	end
	rawset(t, k, fn)
	return fn
end
local ALL = {}
local gen = 0            -- moves whenever a place may have changed
local function NewObj(kind, name, parent, template)
	local o = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, w = 0, h = 0, points = {},
		level = parent and (parent.level + 1) or 1, enabled = true, attrs = {} }, MT)
	if template == "SecureActionButtonTemplate" then o.secure = true end
	if name then _G[name] = o o.gname = name end
	ALL[#ALL + 1] = o
	return o
end
local function strip(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
function IMPL.GetObjectType(self) return self.kind end
function IMPL.GetName(self) return rawget(self, "gname") end
function IMPL.GetParent(self) return self.parent end
function IMPL.SetParent(self, p) rawset(self, "parent", p) gen = gen + 1 end
function IMPL.Show(self)
	local was = self.shown
	rawset(self, "shown", true)
	if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function IMPL.Hide(self)
	local was = self.shown
	rawset(self, "shown", false)
	if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function IMPL.SetShown(self, on) if on then self:Show() else self:Hide() end end
function IMPL.IsShown(self) return self.shown end
function IMPL.IsVisible(self)
	local o = self
	while o do
		if not o.shown or rawget(o, "lost") then return false end
		o = o.parent
	end
	return true
end
function IMPL.IsMouseOver() return false end
function IMPL.SetAlpha(self, a) rawset(self, "alpha", a) end

-- Scales and places. Worked out in screen pixels, answered in the frame's own units, as the game does.
function IMPL.SetScale(self, s) rawset(self, "scale", s) gen = gen + 1 end
function IMPL.GetScale(self) return rawget(self, "scale") or 1 end
local function Eff(o)
	local s = 1
	while o do s, o = s * (rawget(o, "scale") or 1), o.parent end
	return s
end
function IMPL.GetEffectiveScale(self) return Eff(self) end
local H = { TOPLEFT = "L", LEFT = "L", BOTTOMLEFT = "L", TOP = "C", CENTER = "C", BOTTOM = "C", TOPRIGHT = "R", RIGHT = "R", BOTTOMRIGHT = "R" }
local V = { TOPLEFT = "T", TOP = "T", TOPRIGHT = "T", LEFT = "C", CENTER = "C", RIGHT = "C", BOTTOMLEFT = "B", BOTTOM = "B", BOTTOMRIGHT = "B" }
-- (Six units a letter; a string with a width wraps to as many lines as it needs.)
local function Letters(o) return 6 * #strip(rawget(o, "textValue")) end
local function Wide(o)
	if o.w ~= 0 then return o.w end
	if o.kind == "FontString" then return Letters(o) end
	if o.parent and o.parent ~= UIParent and (o.kind == "Frame" or o.kind == "ScrollFrame") then return o.parent:GetWidth() end
	return 0
end
function IMPL.GetStringHeight(self)
	local w = Letters(self)
	if self.w > 0 and w > self.w then return 14 * math.ceil(w / self.w) end
	return 14
end
local function High(o) return o.h == 0 and o.kind == "FontString" and IMPL.GetStringHeight(o) or o.h end
local Rect
local function Resolve(o)
	local k = Eff(o)
	if o == UIParent then return 0, 0, o.w * k, o.h * k end
	if rawget(o, "lost") then return nil end
	local L, R, CX, B, U, CY
	for _, p in ipairs(o.points) do
		local l, b, r, t = Rect(p[2])
		if not l then return nil end
		local x = (H[p[3]] == "L" and l or H[p[3]] == "R" and r or (l + r) / 2) + p[4] * k
		local y = (V[p[3]] == "B" and b or V[p[3]] == "T" and t or (b + t) / 2) + p[5] * k
		if H[p[1]] == "L" then L = x elseif H[p[1]] == "R" then R = x else CX = x end
		if V[p[1]] == "B" then B = y elseif V[p[1]] == "T" then U = y else CY = y end
	end
	if #o.points == 0 then
		-- (Never anchored, a scrolled page say: at its parent's top left corner.)
		local l, _, _, t = Rect(o.parent or UIParent)
		if not l then return nil end
		L, U = l, t
	end
	if not (L and R) then
		local w = Wide(o) * k
		if L then R = L + w elseif R then L = R - w else L, R = CX - w / 2, CX + w / 2 end
	end
	if not (B and U) then
		local h = High(o) * k
		if B then U = B + h elseif U then B = U - h else B, U = CY - h / 2, CY + h / 2 end
	end
	if rawget(o, "clamped") then
		-- (SetClampedToScreen: moved inside the screen with what its insets count beside it. Which end gives way when it is larger is
		-- in no file: it stays at its anchor then.)
		local i, s = rawget(o, "clampInsets") or { 0, 0, 0, 0 }, Eff(UIParent)
		local sw, sh = UIParent.w * s, UIParent.h * s
		local l, r, t, b = L + i[1] * k, R + i[2] * k, U + i[3] * k, B + i[4] * k
		local x = r - l <= sw and (l < 0 and -l or r > sw and sw - r) or 0
		local y = t - b <= sh and (b < 0 and -b or t > sh and sh - t) or 0
		L, R, B, U = L + x, R + x, B + y, U + y
	end
	return L, B, R, U
end
function Rect(o)
	if rawget(o, "gen") == gen then return o.x1, o.y1, o.x2, o.y2 end
	if rawget(o, "busy") then return nil end
	rawset(o, "busy", true)
	local l, b, r, t = Resolve(o)
	rawset(o, "busy", nil)
	for k, v in pairs({ gen = gen, x1 = l or false, y1 = b or false, x2 = r or false, y2 = t or false }) do rawset(o, k, v or nil) end
	return l, b, r, t
end
function IMPL.GetLeft(self) local l = Rect(self) return l and l / Eff(self) or nil end
function IMPL.GetRight(self) local _, _, r = Rect(self) return r and r / Eff(self) or nil end
function IMPL.GetTop(self) local _, _, _, t = Rect(self) return t and t / Eff(self) or nil end
function IMPL.GetBottom(self) local _, b = Rect(self) return b and b / Eff(self) or nil end
function IMPL.GetRect(self)
	local l, b, r, t = Rect(self)
	if not l then return nil end
	local k = Eff(self)
	return l / k, b / k, (r - l) / k, (t - b) / k
end
function IMPL.GetCenter(self)
	local l, b, r, t = Rect(self)
	if not l then return nil end
	local k = Eff(self)
	return (l + r) / 2 / k, (b + t) / 2 / k
end
-- (By its anchors where they hold both its sides, else the width it was given.)
local function Held(o, side, a, b)
	local one, two = false, false
	for _, p in ipairs(o.points) do
		one = one or side[p[1]] == a
		two = two or side[p[1]] == b
	end
	return one and two
end
function IMPL.GetWidth(self)
	if Held(self, H, "L", "R") then
		local l, _, r = Rect(self)
		if l then return (r - l) / Eff(self) end
	end
	return Wide(self)
end
function IMPL.GetHeight(self)
	if Held(self, V, "B", "T") then
		local _, b, _, t = Rect(self)
		if b then return (t - b) / Eff(self) end
	end
	return High(self)
end
function IMPL.ClearAllPoints(self) rawset(self, "points", {}) gen = gen + 1 end
-- SetPoint's shapes: (p) (p, x, y) (p, rel) (p, rel, rp) (p, rel, x, y) (p, rel, rp, x, y). A point set again replaces the one of
-- its name.
function IMPL.SetPoint(self, point, rel, to, x, y)
	if type(rel) == "number" then rel, to, x, y = nil, nil, rel, to
	elseif type(to) == "number" then to, x, y = nil, to, x end
	if type(rel) == "string" then rel = _G[rel] end
	local at = #self.points + 1
	for i, p in ipairs(self.points) do if p[1] == point then at = i end end
	self.points[at] = { point, rel or self.parent or UIParent, to or point, x or 0, y or 0 }
	gen = gen + 1
end
function IMPL.SetAllPoints(self, rel)
	rel = type(rel) == "table" and rel or self.parent or UIParent
	rawset(self, "points", { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } })
	gen = gen + 1
end
function IMPL.ClearPoint(self, point)
	for i = #self.points, 1, -1 do if self.points[i][1] == point then table.remove(self.points, i) end end
	gen = gen + 1
end
function IMPL.GetNumPoints(self) return #self.points end
function IMPL.GetPoint(self, i)
	local p = self.points[i or 1]
	if p then return p[1], p[2], p[3], p[4], p[5] end
end
function IMPL.SetSize(self, w, h) rawset(self, "w", w) rawset(self, "h", h) gen = gen + 1 end
function IMPL.SetWidth(self, w) rawset(self, "w", w) gen = gen + 1 end
function IMPL.SetHeight(self, h) rawset(self, "h", h) gen = gen + 1 end
function IMPL.SetClampedToScreen(self, on) rawset(self, "clamped", on and true or nil) gen = gen + 1 end
function IMPL.IsClampedToScreen(self) return rawget(self, "clamped") == true end
function IMPL.SetClampRectInsets(self, l, r, t, b) rawset(self, "clampInsets", { l, r, t, b }) gen = gen + 1 end
function IMPL.GetClampRectInsets(self)
	local i = rawget(self, "clampInsets") or { 0, 0, 0, 0 }
	return i[1], i[2], i[3], i[4]
end
-- (The head of this file: lost for good. Resolve and IsVisible ask for it first.)
function IMPL.StartMoving(self)
	rawset(self, "lost", true)
	rawset(self, "points", {})
	gen = gen + 1
end

function IMPL.GetFrameLevel(self) return self.level end
function IMPL.SetFrameLevel(self, l)
	local by = l - self.level
	rawset(self, "level", l)
	if by == 0 then return end
	for _, o in ipairs(ALL) do
		local up = o.parent
		while up do
			if up == self then
				rawset(o, "level", o.level + by)
				break
			end
			up = up.parent
		end
	end
end
function IMPL.GetFrameStrata(self)
	local o = self
	while o do
		if rawget(o, "strata") then return o.strata end
		o = o.parent
	end
	return "MEDIUM"
end
function IMPL.SetFrameStrata(self, s) rawset(self, "strata", s) end
function IMPL.SetScript(self, name, fn) self.scripts[name] = fn end
function IMPL.GetScript(self, name) return self.scripts[name] end
function IMPL.HookScript(self, name, fn)
	local old = self.scripts[name]
	self.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function IMPL.SetAttribute(self, k, v) self.attrs[k] = v end
function IMPL.SetMouseClickEnabled(self, on) rawset(self, "clickOff", on == false or nil) end
function IMPL.IsMouseClickEnabled(self) return not rawget(self, "clickOff") end
function IMPL.Click(self) if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
function IMPL.SetText(self, text) rawset(self, "textValue", text) gen = gen + 1 end
function IMPL.GetText(self) return rawget(self, "textValue") end
function IMPL.GetUnboundedStringWidth(self) return Letters(self) end
function IMPL.GetStringWidth(self) return self.w > 0 and math.min(Letters(self), self.w) or Letters(self) end
function IMPL.IsTruncated() return false end
function IMPL.CreateTexture(self) return NewObj("Texture", nil, self) end
function IMPL.CreateFontString(self) return NewObj("FontString", nil, self) end
function IMPL.CreateMaskTexture(self) return NewObj("MaskTexture", nil, self) end
function IMPL.GetVerticalScrollRange() return 0 end
function IMPL.GetVerticalScroll() return 0 end
function IMPL.SetScrollChild(self, child) rawset(self, "child", child) end
function IMPL.NumLines() return 0 end
function IMPL.IsOwned() return false end
local EVENTS = {}
function IMPL.RegisterEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
IMPL.RegisterUnitEvent = IMPL.RegisterEvent
function IMPL.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
local function Fire(event, ...)
	local list = {}
	for frame in pairs(EVENTS[event] or {}) do list[#list + 1] = frame end
	for _, frame in ipairs(list) do
		local fn = frame.scripts.OnEvent
		if fn then fn(frame, event, ...) end
	end
end
function CreateFrame(kind, name, parent, template) return NewObj(kind, name, parent, template) end

-- ---- the trade skill ---------------------------------------------------------------------------
local RECIPES = {
	{ id = 3839, name = "Bolt of Silk Cloth", cat = 1, rd = 3, can = 12 },
	{ id = 8762, name = "Silk Headband", cat = 2, rd = 0, can = 4 },
	{ id = 8772, name = "Crimson Silk Belt", cat = 3, rd = 1, can = 0 },
}
local byID = {}
for _, r in ipairs(RECIPES) do byID[r.id] = r end
C_TradeSkillUI = {
	GetAllRecipeIDs = function()
		local out = {}
		for _, r in ipairs(RECIPES) do out[#out + 1] = r.id end
		return out
	end,
	GetRecipeInfo = function(id)
		local r = byID[id]
		return r and { name = r.name, learned = true, categoryID = r.cat, relativeDifficulty = r.rd, icon = 1, numSkillUps = 1 } or nil
	end,
	GetCategoryInfo = function(id) return { name = "Category " .. id } end,
	GetCraftableCount = function(id) return byID[id] and byID[id].can or 0 end,
	GetRecipeOutputItemData = function(id) return { itemID = id + 1, icon = 2 } end,
	GetRecipeSchematic = function() return { quantityMin = 1, quantityMax = 1 } end,
	GetRecipeRequirements = function() return {} end,
	GetRecipeCooldown = function() return nil end,
	GetRecipeLink = function(id) return "link:" .. id end,
	GetTradeSkillTexture = function() return 3 end,
	GetTradeSkillListLink = function() return "tradeskill" end,
	IsTradeSkillLinked = function() return false end,
	OpenTradeSkill = function() return true end,
	GetEnchantItems = function() return {} end,
	CraftRecipe = function() end,
	CraftEnchant = function() end,
}
C_Item = { GetItemIconByID = function() return 4 end }
C_SkillInfo = { AbandonSkill = function() end }
C_Minimap = {
	GetNumTrackingTypes = function() return 1 end,
	GetTrackingInfo = function() return { name = "Find Minerals", texture = 5, active = true, spellID = 2580 } end,
	SetTracking = function() end,
}
function GetProfessions() return 1, 2, nil, 3 end
function GetProfessionInfo(i)
	if i == 1 then return "Tailoring", 6, 187, 225, 0, 0, 197 end
	if i == 2 then return "Herbalism", 7, 96, 150, 0, 0, 182 end
	return "Fishing", 8, 120, 150, 0, 0, 356
end
function UnitName() return "Glowey" end
function UnitClass() return "Class", "MAGE" end
function UnitCastingInfo() return nil end
C_AddOns = { IsAddOnLoaded = function() return false end,
	GetAddOnMetadata = function(name, field) if name == "DaylightRecipes" and field == "Version" then return "@project-version@" end end }

-- ---- a session: the plugin's other parts stood in for, its own files, the window open ------------
local SETTINGS = { useAH = true, marks = true, paneWidth = 300, window = "recipes" }
DaylightUI = { Set = function(_, _, path, value) SETTINGS[path] = value end }
local PG = dofile(ROOT .. "/Tools/tests/mocks_page.lua")
local chunks = {}
local ns, win, Window, W, HEARD

local function Button(parent, text)
	local b = NewObj("Button", nil, parent)
	b.text = NewObj("FontString", nil, b)
	b.text:SetText(text or "")
	b.h = 24
	function b.FitWidth(min) b:SetWidth(math.max(min or 64, Letters(b.text) + 24)) end
	function b.SetOff(on) b.off = on and true or nil end
	function b.SetActive(on) b.active = on end
	function b.Hover() end
	b.FitWidth(64)
	return b
end

-- (What was saved stays: DaylightRecipesDB and SETTINGS.)
local function Session()
	ALL, EVENTS, timers, HEARD, DROPDOWN = {}, {}, {}, {}, nil
	FIGHT, DOWN = false, false
	local scale = rawget(_G, "UIParent") and UIParent:GetScale() or 1
	DaylightRecipes, DaylightRecipesWindow = nil, nil
	UIParent = NewObj("Frame", "UIParent")
	UIParent.w, UIParent.h = 1920, 1080
	UIParent:SetScale(scale)
	GameTooltip = NewObj("GameTooltip", "GameTooltip")
	ns = { ok = true }
	ns.L = setmetatable({}, { __index = function(_, key) return key end })
	ns.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	ns.state = { mode = nil, line = 197, name = "Tailoring", skill = 187, max = 225, linked = false, recipe = nil }
	ns.LINES = { [197] = true, [171] = true }
	ns.Get = function(key) return SETTINGS[key] end
	ns.Print = function() end
	ns.SkinWindow = function() end
	ns.ShellOf = function(frame) return rawget(frame, "shell") end
	ns.ReskinWindows = function() end
	ns.Fold = function(text) return type(text) == "string" and text:lower() or "" end
	ns.NameLess = function(a, b) return a < b end
	ns.SpellName = function(spell) return byID[spell] and byID[spell].name or ("Spell " .. spell) end
	ns.ItemNameOf = function(itemID) return "Item " .. itemID end
	ns.DataLine = function(line) return ns.LINES[line] and line or nil end
	ns.DATA_TITLE = "Glowey's Recipes: Data"
	ns.HasData = function() return true end
	ns.ReadProfession = function() return true end
	ns.Ask = function(name, ...) return C_TradeSkillUI[name] and C_TradeSkillUI[name](...) end
	ns.me = { On = function(event, fn) HEARD[event] = HEARD[event] or {} table.insert(HEARD[event], fn) end,
		AttachCraftPane = function() return NewObj("Frame", nil, UIParent) end }
	ns.Changed = function() if ns.Window then ns.Window.Render() end end
	ns.API = {
		Accent = function() return 1, 0.8, 0.2 end,
		Colors = function() return setmetatable({}, { __index = function() return { 0.8, 0.81, 0.82 } end }) end,
		Font = function() return "font" end,
		Text = function(parent) return NewObj("FontString", nil, parent) end,
		Button = Button,
		MainButton = function() end,
		Close = function(parent, onClick)
			local b = NewObj("Button", nil, parent)
			b.scripts.OnClick = onClick
			b.w, b.h = 20, 20
			return b
		end,
		Switch = function(parent)
			local s = NewObj("Button", nil, parent)
			s.w = 36
			function s.SetOn(on) s.on = on end
			return s
		end,
		Input = function(parent, opts)
			local e = NewObj("EditBox", nil, parent)
			e.h = 24
			e.isSearch = opts and opts.search or nil
			return e
		end,
		Bar = function(parent) return NewObj("StatusBar", nil, parent) end,
		Menu = function()
			if not DROPDOWN then
				local catcher = NewObj("Button", nil, UIParent)
				DROPDOWN = { catcher = catcher, box = NewObj("Frame", nil, catcher) }
			end
			DROPDOWN.catcher:Show()
		end,
		Skin = function(frame, opts)
			rawset(frame, "skin", opts or {})
			if not rawget(frame, "shell") then
				local s = NewObj("Frame", nil, frame)
				s.level = math.max(0, frame.level - 1)
				rawset(frame, "shell", s)
			end
		end,
		Fade = function(f, to) if f and to then f:SetAlpha(to) end end,
		Speed = { FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 },
		GlowAround = function() return true end,
		GetSetting = function() return "circle" end,
		ClassColor = function() return 1, 1, 1 end,
	}
	local function HostColor(role)
		if role == "pop" then return ns.API.Accent() end
		local c = ns.API.Colors()[role or "TEXT"]
		return c[1], c[2], c[3]
	end
	local function Nothing() end
	ns.Host = {
		Ink = function(fs, role, a) local r, g, b = HostColor(role) fs:SetTextColor(r, g, b, a or 1) end,
		Tint = function(tex, role, a, vertex)
			local r, g, b = HostColor(role)
			if vertex then tex:SetVertexColor(r, g, b, a or 1) else tex:SetColorTexture(r, g, b, a or 1) end
		end,
		Untrack = Nothing,
		Skin = function(frame, opts) return ns.API.Skin(frame, opts) end,
		FoldTab = function(parent, name)
			local t = CreateFrame("Button", name, parent)
			t:SetSize(14, 34)
			t.__fold = { seam = 0 }
			return t
		end,
		FoldFit = function(t, edge, side, open)
			t.__fold = { seam = 0, edge = edge, side = side, open = open, lit = t.__fold and t.__fold.lit }
			t:SetSize(14, 34)
			return 0
		end,
		FoldLit = function(t, on) t.__fold.lit = on and true or nil end,
		OnStyle = Nothing,
		Color = HostColor,
		TipLines = Nothing,
		Tip = Nothing,
		Moved = Nothing,
		Fighting = function() return FIGHT end,
		AfterFight = function(fn) if not FIGHT then fn() return true end return false end,
	}
	ns.Dock = { Neighbor = function(_, spec) return spec end, Run = Nothing, Look = Nothing,
		NeighborSnapped = function() return false end, NeighborDragged = Nothing }
	ns.Pad = {
		On = function() return true end,
		Follow = Nothing, Popup = Nothing, Settle = Nothing, Front = Nothing, KeepOff = Nothing, Remember = Nothing,
		Skip = Nothing, Edge = Nothing, Stick = Nothing, Into = Nothing, Hints = Nothing,
		Scroller = function() return { Sync = Nothing } end,
	}
	ns.Calc = {
		version = 1,
		Cut = function() return 0.05 end, CutPercent = function() return 5 end,
		Chance = function() return 0.62, 0.62, "ok" end,
		Thresholds = function() return { 160, 170, 175, 180 } end,
		Step = function() return 1 end,
		SkillUps = function() return 1 end,
		Talents = function() return 0, 0, {} end,
		Materials = function() return { { 4306, 3 }, { 2321, 2 } } end,
		Cost = function() return { rows = { { itemID = 4306, count = 3, kind = "ah", unit = 1400, total = 4200 },
			{ itemID = 2321, count = 2, kind = "vendor", unit = 90, total = 180, who = "Vendor" } }, total = 4380, complete = true } end,
		Worth = function(spell) return { itemID = spell + 1, count = 1, routes = { { label = "Auction House", text = "Auction House", value = 6100, profit = 1720 } } } end,
		Verdict = function() return { word = "Profit per Craft", amount = 1720, ink = "GOOD" } end,
		DataNote = function() return nil end,
		Money = function(copper) return math.floor(copper) .. "c" end,
		ItemInfo = function(itemID) return "Item " .. itemID, nil, 1, 9 end,
		HasAH = function() return true end,
		Vendor = function() return nil end,
		AH = function() return 100 end,
		SaleUnit = function() return 100 end,
		Stale = function() return false end,
		Unit = function() return 100, "ah" end,
	}
	ns.Where = {
		Required = function() return nil end,
		Missing = function() return {} end,
		MissingOne = function() return nil end,
		Rep = function() return nil end,
		StandingName = function() return "Honored" end,
		Npc = function() return nil end,
		Go = Nothing,
		ForgetKnown = Nothing,
		KnownSet = function() return {} end,
		RankInfo = function() return nil end,
	}
	local char = { queue = {}, prof = {}, known = {} }
	ns.Store = {
		version = 1,
		Char = function() return char end,
		Count = function() return { bags = 5, bank = 2, mail = 0, mine = 7, alts = {}, altTotal = 0 } end,
		Alts = function() return {} end,
		WhoKnows = function() return {} end,
		ForgetProfession = Nothing,
	}
	ns.Plan = { CraftNext = function() return { { spell = 8772, chance = 0.4, perPoint = 800, can = 2 } } end,
		RankName = function() return "Expert" end, Forget = Nothing }
	ns.Tips = { Best = function() return 8762 end, LineName = function(line) return line == 171 and "Alchemy" or "Tailoring" end,
		LineIcon = function(line) return line == 171 and 136240 or nil end }
	ns.Cooldowns = { List = function() return {} end, Left = function() return "1h 6m" end, Short = function() return "2h" end,
		Sane = function(s) return type(s) == "number" and s > 0 and s or nil end }
	ns.Camping = { 1 }
	ns.Camp = { Has = function() return true end, Section = function(d) d:Line("camping items", "small") end,
		Page = function(d) d:Line("camping page", "small") end }
	ns.Take = { OursNow = function() return true end, Close = Nothing }
	ns.Swap = { OnWindow = function(w)
		local b = NewObj("Button", nil, w)
		b.w, b.h = 20, 20
		return b
	end }
	ns.Guide = { Offer = Nothing }
	ns.Shop = { Refresh = Nothing, Confirm = Nothing }
	ns.Prices = { Mogul = function() return true end }

	local function Load(file)
		chunks[file] = chunks[file] or assert(loadfile(ROOT .. "/" .. file))
		chunks[file]("DaylightRecipes", ns)
	end
	-- (In the .toc's order.)
	for _, file in ipairs({ "Ranks.lua", "Queue.lua", "SecureOver.lua", "Doc.lua", "Pages.lua" }) do Load(file) end
	PG.Route(ns, { [197] = PG.Plan() })
	for _, file in ipairs({ "RoutePage.lua", "GatherPage.lua", "Disenchant.lua", "Craft.lua", "EnchantRow.lua", "Pane.lua", "WindowState.lua",
		"Shelves.lua", "WindowList.lua", "WindowMenu.lua", "WindowChips.lua", "Window.lua", "WindowBlizzard.lua", "WindowLayout.lua",
		"WindowPreview.lua", "Modules/Look.lua", "API.lua" }) do Load(file) end
	ns.Set = function(key, value)
		SETTINGS[key] = value
		for _, fn in ipairs(HEARD.SettingChanged or {}) do fn("DaylightRecipes", key) end
		return true
	end
	DaylightRecipesDB = rawget(_G, "DaylightRecipesDB") or { win = { v = ns.WinState.VERSION, folded = {}, details = {}, tab = "recipes" } }
	Window, W = ns.Window, ns.Win
	Window.SessionStarted()
	Flush()
	win = W.win
	rawset(win, "guarded", true)
	if W.list.scripts.OnSizeChanged then W.list.scripts.OnSizeChanged(W.list) end
	Flush()
end

local SCREEN = 0.64          -- UIParent's own scale: 1920 x 1080 of its units on 1229 x 691 pixels
Session()
UIParent:SetScale(SCREEN)
if #ERRORS > 0 then T.failed[#T.failed + 1] = "opening the window [an error was reported: " .. table.concat(ERRORS, " | ") .. "]" end
ERRORS = {}

-- ---- helpers -----------------------------------------------------------------------------------
local HEADER = ns.WinState.HEADER
local function Spot() return W.DB().spot end
-- Window Size, as Core.lua's setting sets it (its SettingChanged calls Rescale).
local function Size(v)
	SETTINGS.winScale = v
	Window.Rescale()
	Flush()
end
local function Cards(on) ns.Preview.SetCards(on) Flush() end
-- Where its corner is on the screen, in pixels.
local function Corner(what)
	local l, t = win:GetLeft(), win:GetTop()
	ok(win:IsVisible() and l ~= nil and t ~= nil, what .. ": the window is on the screen")
	local k = win:GetEffectiveScale()
	return l * k, t * k
end
local function Is(x, y, what, room)
	local gx, gy = Corner(what)
	ok(math.abs(gx - x) <= (room or 0.01) and math.abs(gy - y) <= (room or 0.01), ("%s: at %.2f, %.2f, not %.2f, %.2f"):format(what, gx, gy, x, y))
end
-- One frame of the game: its timers, then the OnUpdate of what is on show.
local function Tick()
	NOW = NOW + 0.05
	Flush()
	for i = 1, #ALL do
		local o = ALL[i]
		local fn = o.scripts.OnUpdate
		if fn and o:IsVisible() then fn(o, 0.05) end
	end
end
-- The press that begins a drag: `down` under the window's top in its own units (in the header unless said).
local from
local function Grab(down, button)
	local k, x, y = win:GetEffectiveScale(), Corner("grabbed")
	from = { x + 200 * k, y - (down or 10) * k }
	CURSOR, DOWN = { from[1], from[2] }, true
	win.scripts.OnDragStart(win, button or "LeftButton")
end
local function To(x, y)
	CURSOR = { from[1] + x, from[2] + y }
	Tick()
end
local function Drop()
	DOWN = false
	win.scripts.OnDragStop(win)
	Flush()
end
-- What runs or listens because of a drag. (The window itself always hears presses: its level.)
local function Awake()
	local n = 0
	for _, o in ipairs(ALL) do
		if o.scripts.OnUpdate then n = n + 1 end
		for _, e in ipairs({ "GLOBAL_MOUSE_UP", "GLOBAL_MOUSE_DOWN" }) do if EVENTS[e] and EVENTS[e][o] then n = n + 1 end end
	end
	return n
end
-- (Half a UIParent unit either way: a saved place is in whole ones.)
local function Half() return 0.51 * UIParent:GetScale() end
local function Saved(x, y, what)
	local s, k = Spot(), UIParent:GetScale()
	ok(type(s) == "table" and type(s[1]) == "number" and type(s[2]) == "number", what .. ": its place is saved")
	ok(math.abs(s[1] * k - x) <= Half() and math.abs(s[2] * k - y) <= Half(), ("%s: saved in the screen's units: %s, %s for %.2f, %.2f"):format(what,
		tostring(s[1]), tostring(s[2]), x / k, y / k))
end
-- Let go: it stays where it is while the mouse goes on, by one anchor, and nothing runs.
local function Rests(before, x, y, what)
	DOWN = false
	eq(Awake(), before, what .. ": nothing runs or listens any more")
	CURSOR = { 30, 40 }
	for _ = 1, 3 do Tick() end
	Is(x, y, what .. ", the mouse gone on", Half())
	eq(win:GetNumPoints(), 1, what .. ": one anchor")
	eq(win.points[1][1], "TOPLEFT", what .. ": its top left corner")
	eq(rawget(win, "lost"), nil, what .. ": never given to the game's own drag")
end

local function Clean()
	FIGHT, DOWN, CURSOR = false, false, { 0, 0 }
	for _, name in ipairs({ "GetLeft", "GetRight", "GetTop", "GetBottom", "GetRect", "GetCenter" }) do rawset(win, name, nil) end
	-- (Lost: nothing brings it back, so the next case gets a new one. After D8 too: its layout and art stay on the old one.)
	local layout = SETTINGS.blizzardLayout
	SETTINGS.blizzardLayout = nil
	if layout or rawget(win, "lost") then Session() end
	UIParent:SetScale(SCREEN)
	if not win:IsShown() then
		Window.SessionStarted()
		Flush()
	end
	Cards(false)
	Size(nil)
	Window.ResetPlace()
	Window.SetTab("recipes")
	Flush()
	BLOCKED = {}
end
local function Case(name, fn)
	T.case(name, function()
		local good, err = pcall(function() Clean() fn() end)
		local tidy, bad = pcall(Clean)
		local reported = ERRORS
		ERRORS = {}
		if not good then error(err, 0) end
		if not tidy then error("cleaning up: " .. tostring(bad), 0) end
		if #reported > 0 then error("an error was reported: " .. table.concat(reported, " | "), 0) end
	end)
end
local LOOKS = { { false, "Card Look off" }, { true, "Card Look on" } }

-- ---- D1 -----------------------------------------------------------------------------------------
-- FAULT: win:StartMoving(); the cursor's pixels taken as the window's units (its scale left out, or UIParent's); the saved place
-- in the window's own units; a new size placed from the old one's anchor.
for _, look in ipairs(LOOKS) do
	for _, screen in ipairs({ SCREEN, 1 }) do
		for _, e in ipairs({ { "0.7", 0.7 }, { "1", 1 }, { "1.2", 1.2 }, { "1, then 0.7", 1, 0.7 }, { "0.7, then 1", 0.7, 1 },
			{ "dragged at 1, then 0.7", 1, 0.7, true }, { "dragged at 0.7, then 1", 0.7, 1, true } }) do
			Case(("D1 %s, Window Size %s, UI scale %s: just as far as the cursor, saved, and found again"):format(look[2], e[1], screen), function()
				UIParent:SetScale(screen)
				Cards(look[1])
				local before = Awake()
				local function Dragged(size, what)
					Size(size)
					ok(math.abs(win:GetEffectiveScale() - size * screen) < 1e-9, what .. ": (its size)")
					local x, y = Corner(what)
					Grab()
					Is(x, y, what .. ": grabbed, it stands")
					local far = 300 * screen
					for _, step in ipairs({ { 1, 0 }, { far, -60 }, { far * 0.5, -90 }, { far + 40, -35.5 } }) do
						To(step[1], step[2])
						Is(x + step[1], y + step[2], ("%s: the cursor %s, %s on"):format(what, step[1], step[2]))
						eq(win:GetNumPoints(), 1, what .. ": one anchor")
					end
					Drop()
					x, y = x + far + 40, y - 35.5
					Rests(before, x, y, what)
					Saved(x, y, what)
					return x, y
				end
				local x, y
				if e[4] then
					x, y = Dragged(e[2], "the first drag")
				else
					Size(e[2])
				end
				if e[4] then
					Size(e[3])
					Is(x, y, "the other size, not dragged yet", 2 * Half())
				end
				x, y = Dragged(e[3] or e[2], "the drag")
				local s = Spot()
				local kept = { s[1], s[2] }
				for _, size in ipairs({ 1.2, 0.7, 1 }) do
					Size(size)
					Is(x, y, "then size " .. size .. ": the same corner", 2 * Half())
				end
				ok(math.abs(Spot()[1] - kept[1]) <= 1 and math.abs(Spot()[2] - kept[2]) <= 1, "its saved place hasn't wandered")
				win:Hide()
				Window.SessionStarted()
				Flush()
				Is(x, y, "closed and opened", 2 * Half())
				Window.SetTab("queue")
				eq(W.tab, "queue", "it still works")
			end)
		end
	end
end

-- ---- D2 -----------------------------------------------------------------------------------------
-- FAULT: the travel added up from a place the edge had cut short (it sticks at the edge, or jumps when the cursor is back).
for _, look in ipairs(LOOKS) do
	for _, size in ipairs({ 0.7, 1, 1.2 }) do
		Case(("D2 %s, Window Size %s: off every edge and back, whole on the screen, under the cursor again at once"):format(look[2], size), function()
			Cards(look[1])
			Size(size)
			local before = Awake()
			local sw, sh = UIParent.w * SCREEN, UIParent.h * SCREEN
			for _, e in ipairs({ { "right", 5000, 0 }, { "left", -5000, 0 }, { "top", 0, 5000 }, { "foot", 0, -5000 }, { "corner", 5000, -5000 } }) do
				Window.ResetPlace()
				Flush()
				local x, y = Corner(e[1])
				local k = win:GetEffectiveScale()
				local wide, high = win:GetWidth() * k, win:GetHeight() * k
				Grab()
				To(e[2], e[3])
				local ex = e[2] > 0 and sw - wide or e[2] < 0 and 0 or x
				local ey = e[3] < 0 and high or e[3] > 0 and sh or y
				Is(ex, ey, e[1] .. ": at the edge, whole on the screen")
				To(e[2] * 2, e[3] * 2)
				Is(ex, ey, e[1] .. ": further out, it stays there")
				To(14, -9)
				Is(x + 14, y - 9, e[1] .. ": back, it is under the cursor")
				To(e[2], e[3])
				Drop()
				Rests(before, ex, ey, e[1] .. ": let go at the edge")
				Saved(ex, ey, e[1])
			end
		end)
	end
end

-- ---- D3 -----------------------------------------------------------------------------------------
-- FAULT: one way of letting go not heard (it goes on following the mouse); the OnUpdate left on after it; ended by the press that
-- began it; SetPoint in the fight; at another scale the old scale's numbers.
local ENDS = {
	{ "let go on the window", function() DOWN = false win.scripts.OnDragStop(win) end },
	{ "let go elsewhere", function() DOWN = false Fire("GLOBAL_MOUSE_UP", "LeftButton") end },
	{ "another button let go", function() Fire("GLOBAL_MOUSE_UP", "RightButton") end },
	{ "another button pressed", function() NOW = NOW + 0.5 Fire("GLOBAL_MOUSE_DOWN", "RightButton") end },
	{ "a release nobody told", function() DOWN = false Tick() end },
	{ "the window hidden", function() win:Hide() end },
	{ "a fight starts, the lockdown after it", function()
		Fire("PLAYER_REGEN_DISABLED")
		Window.FightStarts()
		FIGHT = true
	end },
	{ "a fight starts, the window hidden first", function()
		Window.FightStarts()
		Fire("PLAYER_REGEN_DISABLED")
		FIGHT = true
	end },
	{ "a fight starts, the lockdown already on", function()
		FIGHT = true
		Fire("PLAYER_REGEN_DISABLED")
		Window.FightStarts()
	end },
	{ "the lockdown on and nobody told", function() FIGHT = true To(400, 200) end },
	{ "another Window Size", function() Size(0.7) end },
	{ "another UI scale", function() UIParent:SetScale(0.8) Tick() end, 0.8 },
}
for _, look in ipairs(LOOKS) do
	for _, e in ipairs(ENDS) do
		Case(("D3 %s, %s: the drag ends there, its place is saved, nothing goes on running"):format(look[2], e[1]), function()
			Cards(look[1])
			Size(1)
			local before = Awake()
			local x, y = Corner("before")
			Grab()
			-- (The press that began it, heard in the same frame.)
			Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
			To(150, -40)
			Is(x + 150, y - 40, "(dragged)")
			ok(Awake() > before, "(it watches while the button is down)")
			e[2]()
			Flush()
			-- (On another UI scale the same place in UIParent's units.)
			x, y = (x + 150) * (e[3] or SCREEN) / SCREEN, (y - 40) * (e[3] or SCREEN) / SCREEN
			-- (The mouse goes on, in the fight too.)
			CURSOR = { 700, 300 }
			for _ = 1, 3 do Tick() end
			eq(table.concat(BLOCKED, ", "), "", "no anchor of the window touched in the fight")
			eq(Awake(), before, "nothing runs or listens any more")
			Saved(x, y, e[1])
			DOWN, FIGHT = false, false
			if not win:IsShown() then
				Window.SessionStarted()
				Flush()
			end
			Rests(before, x, y, e[1])
			-- (And the next drag works.)
			x, y = Corner("again")
			Grab()
			To(-30, 20)
			Is(x - 30, y + 20, "dragged again")
			Drop()
		end)
	end
end

-- ---- D4 -----------------------------------------------------------------------------------------
-- FAULT: arithmetic on a nil GetLeft; nil or 0 saved; the window left where nobody can see it.
for _, look in ipairs(LOOKS) do
	for _, saved in ipairs({ true, false }) do
		for _, start in ipairs({ true, false }) do
			Case(("D4 %s, no place to read %s, %s: no error, nothing saved, back at it"):format(look[2], start and "at the start" or "as it is let go",
				saved and "a saved place" or "the default place"), function()
				Cards(look[1])
				Size(0.7)
				if saved then
					-- (Put there by a drag, as a player does. The spot only written into the saved table and then Rescale: with Card Look
					-- off that keeps the place the window has and saves it, so 240, 900 was gone before the case began.)
					local l, t = Corner("before its place")
					Grab()
					To(240 * SCREEN - l, 900 * SCREEN - t)
					Drop()
					Is(240 * SCREEN, 900 * SCREEN, "(it stands at 240, 900)", Half())
					local s = Spot()
					ok(s and s[1] == 240 and s[2] == 900, "(and that is its saved place)")
				end
				local before = Awake()
				local x, y = Corner("before")
				local function Blind()
					for _, name in ipairs({ "GetLeft", "GetRight", "GetTop", "GetBottom", "GetRect", "GetCenter" }) do rawset(win, name, function() end) end
				end
				-- (Pressed on the header, which needs the place, so at the start it goes blind after that is known.)
				if start then
					local k = win:GetEffectiveScale()
					from = { x + 200 * k, y - 10 * k }
					CURSOR, DOWN = { from[1], from[2] }, true
					Blind()
					win.scripts.OnDragStart(win, "LeftButton")
				else
					Grab()
				end
				To(120, -50)
				if not start then Blind() end
				Drop()
				Tick()
				for _, name in ipairs({ "GetLeft", "GetRight", "GetTop", "GetBottom", "GetRect", "GetCenter" }) do rawset(win, name, nil) end
				Is(x, y, "back at it")
				eq(Awake(), before, "nothing runs or listens")
				local s = Spot()
				if saved then ok(s and s[1] == 240 and s[2] == 900, "the saved place untouched") else eq(s, nil, "nothing saved") end
				Grab()
				To(60, -20)
				Is(x + 60, y - 20, "it can be dragged again")
				Drop()
			end)
		end
	end
end

-- ---- D5 -----------------------------------------------------------------------------------------
-- FAULT: OnHeader without the window's scale; the whole window drags; ResetPlace on any click.
for _, size in ipairs({ 0.7, 1, 1.2 }) do
	Case("D5 Window Size " .. size .. ": only the header drags; a right click on it puts the window back, no other click does", function()
		Size(size)
		local before = Awake()
		local x, y = Corner("before")
		for _, down in ipairs({ HEADER + 1, 200 }) do
			Grab(down)
			eq(Awake(), before, down .. " under the top: nothing runs")
			To(150, -40)
			Is(x, y, down .. " under the top: it stands")
			Drop()
			eq(Spot(), nil, down .. " under the top: nothing saved")
		end
		Grab(HEADER - 1)
		To(150, -40)
		Is(x + 150, y - 40, "the header's last line drags")
		Drop()
		local kept = Spot()
		local function Click(button, down)
			local k, l, t = win:GetEffectiveScale(), Corner("clicked")
			CURSOR = { l + 200 * k, t - down * k }
			win.scripts.OnMouseUp(win, button)
			Flush()
		end
		Click("LeftButton", 10)
		Click("RightButton", 200)
		ok(kept and Spot() and Spot()[1] == kept[1] and Spot()[2] == kept[2], "a left click on the header or a right one on the page: it stays")
		Click("RightButton", 10)
		eq(Spot(), nil, "a right click on the header: the saved place is gone")
		Is(x, y, "and it is back at the default one")
	end)
end

-- ---- D6 -----------------------------------------------------------------------------------------
-- FAULT: the place kept in the window's own units, or for the session only.
Case("D6 another session: the window stands where it was dragged to, at another Window Size too", function()
	for _, e in ipairs({ { false, 0.7, 0.7 }, { true, 0.7, 1 }, { false, 1.2, 0.7 } }) do
		local what = ("Card Look %s, dragged at %s, the session at %s"):format(e[1] and "on" or "off", e[2], e[3])
		Cards(e[1])
		Size(e[2])
		Window.ResetPlace()
		Grab()
		To(260, -70)
		local x, y = Corner(what)
		Drop()
		SETTINGS.winScale = e[3]
		local old = win
		Session()
		ok(win ~= old and win:IsVisible(), what .. ": (a new window)")
		eq(win:GetScale(), e[3], what .. ": its size")
		Is(x, y, what, Half())
		local ax, ay = Corner(what)
		Grab()
		To(25, 15)
		Is(ax + 25, ay + 15, what .. ": and it drags")
		Drop()
	end
end)

-- FAULT: (this mock's own) StartMoving that leaves the frame where it is: then nothing above could catch a window still dragged by it.
Case("D7 the mock itself: a frame given to StartMoving is gone, whatever is set on it afterward", function()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetSize(100, 50)
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 600)
	ok(f:IsVisible() and f:GetLeft() == 300 and f:GetTop() == 600, "(there)")
	f:StartMoving()
	f:StopMovingOrSizing()
	f:SetScale(1)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 600)
	f:Show()
	ok(not f:IsVisible() and f:GetLeft() == nil, "gone")
end)

-- ---- D8 -----------------------------------------------------------------------------------------
-- The Blizzard Layout: the professions' tabs hang off the window's left side, the page tabs off its foot, and in Blizzard Style the
-- game's art reaches past it all round (GloweyLib's Host.Outset: 9, 6, 24, 4; the stand-ins are test_window_smoke.lua's). How far
-- all that reaches is measured here from the pieces on show, and the clamp insets have to say the same.
-- FAULT: State.DragSpot without the insets, or with a wrong sign (the clamp then moves the window itself: its anchor is off the screen);
-- the drag begun from the anchor's place and not from where the window is seen (a jump at the start: it opens anchored 16 from the left,
-- where its side tabs need 38 or 54, so the clamp has moved it).
for _, style in ipairs({ { "another look", { 38, 0, 0, 26 } }, { "Blizzard Style", { 54, 6, 24, 34 }, true } }) do
	for _, size in ipairs({ 0.7, 1.2 }) do
		Case(("D8 Blizzard Layout, %s, Window Size %s: off every edge and back with its tabs on the screen, no jump at the start"):format(style[1], size), function()
			if style[3] then
				local Hs = ns.Host
				Hs.Blizzard = function() return true end
				Hs.Chrome = function(_, o) if o and o.close then o.close.__bzTitle = true end return true end
				Hs.Retitle = function() end
				Hs.Dress = function() return true end
				Hs.Tab = function() return true end
				Hs.Inset = function() return nil end
				Hs.ScrollArt = function() return false end
				Hs.Atlas = function() return true end
				Hs.Looked = function() end
				Hs.Outset = function() return 9, 6, 24, 4 end
			end
			SETTINGS.blizzardLayout = true
			Window.Relayout()
			Flush()
			Size(size)
			eq(Window.Mode(), "layout", "the Blizzard Layout is on")
			local k = win:GetEffectiveScale()
			ok(math.abs(k - size * SCREEN) < 1e-9, "(its size)")
			local sw, sh = UIParent.w * SCREEN, UIParent.h * SCREEN
			-- What hangs off it now, in pixels: { name, left, foot, right, top }.
			local function Hanging(what)
				local out, side, pages = {}, 0, ns.WinLayout.Tabs()
				for _, o in ipairs(ALL) do
					local p = o.points[1]
					if o.kind == "Button" and rawget(o, "chip") and o:IsVisible() and p and p[1] == "TOPRIGHT" and p[2] == win then
						side = side + 1
						out[#out + 1] = { "side tab " .. side, Rect(o) }
					end
				end
				for i, o in ipairs(pages) do
					ok(o:IsVisible(), what .. ": page tab " .. i .. " is on show")
					out[#out + 1] = { "page tab " .. i, Rect(o) }
				end
				ok(side >= 2 and #pages >= 2, ("%s: tabs hang off it: %d and %d"):format(what, side, #pages))
				if style[3] then
					local l, b, r, t = Rect(win)
					out[#out + 1] = { "the art", l - 9 * k, b - 4 * k, r + 6 * k, t + 24 * k }
				end
				return out
			end
			local function AllOn(what)
				for _, o in ipairs(Hanging(what)) do
					ok(o[2] and o[2] >= -0.01 and o[3] >= -0.01 and o[4] <= sw + 0.01 and o[5] <= sh + 0.01,
						("%s: %s is on the screen: %.1f to %.1f of %.1f across, %.1f to %.1f of %.1f up"):format(what, o[1], o[2] or -1, o[4] or -1, sw,
							o[3] or -1, o[5] or -1, sh))
				end
			end
			-- (Moved by its own anchor: the game's clamp has nothing left to do.)
			local function Anchored(what)
				local p = win.points[1]
				local x, y = Corner(what)
				eq(#win.points, 1, what .. ": one anchor")
				ok(p[1] == "TOPLEFT" and p[2] == UIParent and p[3] == "BOTTOMLEFT" and math.abs(p[4] * k - x) <= 0.01 and math.abs(p[5] * k - y) <= 0.01,
					("%s: its anchor is where it stands, %.2f, %.2f, not %.2f, %.2f"):format(what, x, y, p[4] * k, p[5] * k))
			end
			local reach = { 0, 0, 0, 0 }        -- left, right, top, foot
			do
				local l, b, r, t = Rect(win)
				for _, o in ipairs(Hanging("measured")) do
					reach[1], reach[2] = math.max(reach[1], l - o[2]), math.max(reach[2], o[4] - r)
					reach[3], reach[4] = math.max(reach[3], o[5] - t), math.max(reach[4], b - o[3])
				end
			end
			local il, ir, it, ib = win:GetClampRectInsets()
			for i, n in ipairs({ -il, ir, it, -ib }) do
				local name = ({ "left", "right", "top", "foot" })[i]
				eq(n, style[2][i], "the clamp's inset, " .. name)
				ok(math.abs(reach[i] - n * k) <= 0.01, ("what hangs off it, %s: %.2f, the clamp counts %.2f"):format(name, reach[i], n * k))
			end
			local before = Awake()
			for _, e in ipairs({ { "right", 5000, 0 }, { "left", -5000, 0 }, { "top", 0, 5000 }, { "foot", 0, -5000 }, { "corner", 5000, -5000 },
				{ "other corner", -5000, 5000 } }) do
				Window.ResetPlace()
				Flush()
				local x, y = Corner(e[1])
				local wide, high = win:GetWidth() * k, win:GetHeight() * k
				Grab()
				Is(x, y, e[1] .. ": grabbed, it stands")
				To(0, 0)
				Is(x, y, e[1] .. ": the first frame, the mouse not moved: no jump")
				To(3, -2)
				Is(x + 3, y - 2, e[1] .. ": the first step: as far as the cursor")
				Anchored(e[1] .. ", the first step")
				To(e[2], e[3])
				local ex = e[2] > 0 and sw - wide - reach[2] or e[2] < 0 and reach[1] or x
				local ey = e[3] < 0 and high + reach[4] or e[3] > 0 and sh - reach[3] or y
				Is(ex, ey, e[1] .. ": at the edge, its tabs on the screen")
				Anchored(e[1] .. ", at the edge")
				AllOn(e[1] .. ", at the edge")
				To(e[2] * 2, e[3] * 2)
				Is(ex, ey, e[1] .. ": further out, it stays there")
				To(14, -9)
				Is(x + 14, y - 9, e[1] .. ": back, it is under the cursor")
				To(e[2], e[3])
				Drop()
				Rests(before, ex, ey, e[1] .. ": let go at the edge")
				Saved(ex, ey, e[1])
				AllOn(e[1] .. ", let go")
				-- (Taken up again there: its saved place is in whole units, which may be a little past the edge.)
				x, y = Corner(e[1] .. ", again")
				Grab()
				To(0, 0)
				Is(x, y, e[1] .. ", taken up at the edge: no jump")
				local bx, by = e[2] > 0 and -20 or e[2] < 0 and 20 or 0, e[3] > 0 and -20 or e[3] < 0 and 20 or 0
				To(bx, by)
				Is(x + bx, y + by, e[1] .. ", taken up at the edge: it comes off it at once")
				Drop()
			end
		end)
	end
end

return T.done()
