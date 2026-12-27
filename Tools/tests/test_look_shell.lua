-- Card Look, slice 1: the switch's frame (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 1 and "DDS-01"), over the real
-- Modules/Look.lua, Window.lua, WindowState.lua, WindowPreview.lua and WindowLayout.lua.
--   S1 a saved tab of the look's own       S2 on, off, on: every frame, width and place back
--   S3 switched while hidden               S4 switched from an alt's page
--   S5 New Layout before, a reset          S6 in a fight
--   S7 today's pages, the same calls       S8 Materials and Specialization
--   S9 which tabs show                     S10 a controller
--   S11 rolled up                          S12 scale, spot, a 1024 wide screen
--   S13 long tab words                     S14 a page that fails
--   S15 columns, styles, the bar's place
--   R1 to R11: the repairs S1 to S11 of the plan's part "DDS-01", by its own numbers. (S5's are S5.1 to S5.3 here. S4 is the
--   dock's, left alone by S1's ruling: R1 has what the window hands it. S9 is RouteMaterials': test_look_routeview.)
--   S16 more professions than the title bar was made for
--   B1 to B5: ruling B of CLAUDE_TEAM/CARD_DEFAULT_PLAN.md, the window rolled up by itself at the Auction House. Written from the ruling.
--   B6 the same on a page with nothing to craft: ruling 9 of CLAUDE_TEAM/ALTS_STAGE34.md, 5b
-- This file's ns.Get has no start look: a setting never saved is off here, so "nothing saved" is the old window. The start look, for a
-- player who never picked one, is Core.lua's: test_lookdefault.lua.
-- Not here: Core.lua's option rows (its reset is played in its order: S5), the pages and pieces themselves (Cards.lua,
-- LookViews.lua and the Look pages aren't loaded: a case puts its own in), and how any of it looks.
-- The window's world is test_preview_toggle.lua's (a test file can't load another), with these changes: SetPoint on a point
-- a frame has already replaces it, as the game does; SetScale is kept; UpdateScrollChildRect is on the list
-- (test_window_smoke.lua has it, SimpleScrollFrameAPIDocumentation.lua).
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
local FIGHT = false
local NOW = 100
local ERRORS = {}
local timers = {}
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
-- (Where the mouse is and whether its left button is down: R3's drag moves it.)
local CURSOR, MOUSE_DOWN = { 300, 900 }, false
function GetCursorPosition() return CURSOR[1], CURSOR[2] end
function issecretvalue() return false end
function SetUIPanelAttribute() error("the game's panel layout was written to", 2) end
function StaticPopup_Show() end
function StaticPopup_Hide() end
function IsMouseButtonDown() return MOUSE_DOWN end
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
-- (The widget methods test_preview_toggle.lua lists as checked against the client's API documentation; any other raises.)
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
SetMotionScriptsWhileDisabled UpdateScrollChildRect GetClampRectInsets
]]):gmatch("%S+") do VERIFIED[name] = true end
local IMPL = {}
local MT = {}
MT.__index = function(t, k)
	if type(k) ~= "string" or not k:match("^%u") then return nil end
	if not VERIFIED[k] and rawget(t, "kind") ~= "GameTooltip" then
		error("widget method not verified against the client's API documentation: " .. k, 2)
	end
	local impl = IMPL[k]
	local guard = PROTECTED[k]
	local fn = function(self, ...)
		if guard and rawget(self, "secure") and FIGHT then
			error("protected call " .. k .. " on the secure Stop in a fight", 2)
		end
		if impl then return impl(self, ...) end
	end
	rawset(t, k, fn)
	return fn
end
local ALL = {}
local function NewObj(kind, name, parent, template)
	local o = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, w = 0, h = 0,
		level = parent and (parent.level + 1) or 1, enabled = true, attrs = {} }, MT)
	if template == "SecureActionButtonTemplate" then
		o.secure = true
		if parent ~= rawget(_G, "UIParent") then error("the secure Stop must be UIParent's child") end
	end
	if name then _G[name] = o o.gname = name end
	ALL[#ALL + 1] = o
	rawset(o, "__n", #ALL)
	return o
end
local function strip(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
function IMPL.GetObjectType(self) return self.kind end
function IMPL.GetParent(self) return self.parent end
function IMPL.SetParent(self, p) rawset(self, "parent", p) end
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
function IMPL.SetTexture(self, texture) rawset(self, "texture", texture) end
function IMPL.SetColorTexture(self, r, g, b, a) rawset(self, "rgba", { r, g, b, a }) end
function IMPL.SetAlpha(self, a) rawset(self, "alpha", a) end
function IMPL.IsShown(self) return self.shown end
function IMPL.IsVisible(self)
	local o = self
	while o do
		if not o.shown then return false end
		o = o.parent
	end
	return true
end
function IMPL.IsMouseOver() return false end
function IMPL.SetScale(self, s) rawset(self, "scale", s) end
function IMPL.GetScale(self) return rawget(self, "scale") or 1 end
function IMPL.GetEffectiveScale() return 1 end
function IMPL.GetLeft(self)
	if rawget(self, "secure") then return self.px end
	local o = self
	while o do
		if type(rawget(o, "left")) == "number" then return o.left end
		o = o.parent
	end
	return 0
end
function IMPL.GetBottom(self)
	if rawget(self, "secure") then return self.py end
	local o = self
	while o do
		if rawget(o, "bottom") then return o.bottom end
		o = o.parent
	end
	return 0
end
function IMPL.GetTop(self) return IMPL.GetBottom(self) + self.h end
function IMPL.GetRect(self) return IMPL.GetLeft(self), IMPL.GetBottom(self), self.w, self.h end
function IMPL.ClearAllPoints(self) rawset(self, "points", {}) end
-- (A point set again replaces the one of its name.)
function IMPL.SetPoint(self, point, rel, relPoint, x, y)
	local points = rawget(self, "points") or {}
	rawset(self, "points", points)
	local at = #points + 1
	for i, p in ipairs(points) do if p[1] == point then at = i end end
	points[at] = { point, rel, relPoint, x, y }
	if rawget(self, "secure") then
		if rel == UIParent then
			rawset(self, "px", x)
			rawset(self, "py", y)
		elseif type(rel) == "table" then
			rawset(self, "px", (rel:GetLeft() or 0) + (x or 0))
			rawset(self, "py", (rel:GetBottom() or 0) + (y or 0))
		end
	end
end
function IMPL.SetAllPoints(self, rel)
	if rel then
		rawset(self, "w", rel.w)
		rawset(self, "h", rel.h)
	end
end
function IMPL.SetSize(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end
function IMPL.SetWidth(self, w) rawset(self, "w", w) end
function IMPL.SetHeight(self, h) rawset(self, "h", h) end
function IMPL.GetWidth(self)
	if self.w == 0 and self.parent and self.parent ~= UIParent and (self.kind == "Frame" or self.kind == "ScrollFrame") then
		return self.parent:GetWidth()
	end
	return self.w
end
function IMPL.GetHeight(self) return self.h end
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
function IMPL.Click(self)
	if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
end
function IMPL.SetText(self, text) rawset(self, "textValue", text) end
function IMPL.GetText(self) return self.textValue end
-- (Six units a letter; a string with a width wraps to as many lines as it needs.)
function IMPL.GetUnboundedStringWidth(self) return 6 * #strip(self.textValue) end
function IMPL.GetStringWidth(self)
	local w = 6 * #strip(self.textValue)
	if self.w and self.w > 0 then return math.min(w, self.w) end
	return w
end
function IMPL.GetStringHeight(self)
	local w = 6 * #strip(self.textValue)
	if self.w and self.w > 0 and w > self.w then return 14 * math.ceil(w / self.w) end
	return 14
end
function IMPL.IsTruncated() return false end
function IMPL.CreateTexture(self) return NewObj("Texture", nil, self) end
function IMPL.CreateFontString(self) return NewObj("FontString", nil, self) end
function IMPL.CreateMaskTexture(self) return NewObj("MaskTexture", nil, self) end
function IMPL.SetClampRectInsets(self, l, r, t, b) rawset(self, "clampInsets", { l, r, t, b }) end
function IMPL.GetClampRectInsets(self) -- (simpleframeapidocumentation.lua:337: left, right, top, bottom)
	local i = rawget(self, "clampInsets") or { 0, 0, 0, 0 }
	return i[1], i[2], i[3], i[4]
end
function IMPL.GetVerticalScrollRange() return 0 end
function IMPL.GetVerticalScroll() return 0 end
function IMPL.SetScrollChild(self, child) rawset(self, "child", child) end
function IMPL.NumLines() return 0 end
function IMPL.IsOwned() return false end
local EVENTS = {}
function IMPL.RegisterEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
function IMPL.RegisterUnitEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
function IMPL.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
local function Fire(event, ...)
	local list = {}
	for frame in pairs(EVENTS[event] or {}) do list[#list + 1] = frame end
	for _, frame in ipairs(list) do
		local fn = frame.scripts.OnEvent
		if fn then fn(frame, event, ...) end
	end
end

UIParent = NewObj("Frame", "UIParent")
UIParent.w, UIParent.h = 1920, 1080
GameTooltip = NewObj("GameTooltip", "GameTooltip")
function CreateFrame(kind, name, parent, template) return NewObj(kind, name, parent, template) end

-- ---- the trade skill ---------------------------------------------------------------------------
local RECIPES = {
	{ id = 3839, name = "Bolt of Silk Cloth", cat = 1, rd = 3, can = 12 },
	{ id = 8762, name = "Silk Headband", cat = 2, rd = 0, can = 4 },
	{ id = 8772, name = "Crimson Silk Belt", cat = 3, rd = 1, can = 0 },
	{ id = 13503, name = "Enchant Weapon - Lesser Striking With a Very Long Name Indeed", cat = 3, rd = 2, can = 2, enchant = true },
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
		if not r then return nil end
		return { name = r.name, learned = true, categoryID = r.cat, relativeDifficulty = r.rd, icon = 1, numSkillUps = 1,
			isEnchantingRecipe = r.enchant == true }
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
function UnitCastingInfo() return "x", "x", 1, NOW * 1000, (NOW + 3) * 1000 end

-- ---- the plugin's other parts, stood in for ----------------------------------------------------
local ns = { ok = true }
local SETTINGS = { useAH = true, marks = true, paneWidth = 300, window = "recipes" }
ns.L = setmetatable({}, { __index = function(_, key) return key end })
ns.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
ns.state = { mode = nil, line = 197, name = "Tailoring", skill = 187, max = 225, linked = false, recipe = nil }
ns.LINES = { [197] = true, [171] = true }
ns.Get = function(key) return SETTINGS[key] end
local PRINTED = {}
ns.Print = function(text) PRINTED[#PRINTED + 1] = tostring(text) end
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
local HEARD = {}
ns.me = { On = function(event, fn) HEARD[event] = HEARD[event] or {} table.insert(HEARD[event], fn) end,
	AttachCraftPane = function() return NewObj("Frame", nil, UIParent) end }
ns.Changed = function()
	if ns.Window then ns.Window.Render() end
end
local function Button(parent, text)
	local b = NewObj("Button", nil, parent)
	b.text = NewObj("FontString", nil, b)
	b.text:SetText(text or "")
	b.h = 24
	function b.FitWidth(min) b.w = math.max(min or 64, 6 * #strip(b.text.textValue) + 24) end
	function b.SetOff(on) b.off = on and true or nil end
	function b.SetActive(on) b.active = on end
	function b.Hover() end
	b.FitWidth(64)
	return b
end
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
			catcher:SetFrameStrata("FULLSCREEN_DIALOG")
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
	Fade = function() end,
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
local function HostTipLines() end
ns.Host = {
	Ink = function(fs, role, a) local r, g, b = HostColor(role) fs:SetTextColor(r, g, b, a or 1) end,
	Tint = function(tex, role, a, vertex)
		local r, g, b = HostColor(role)
		if vertex then tex:SetVertexColor(r, g, b, a or 1) else tex:SetColorTexture(r, g, b, a or 1) end
	end,
	Untrack = function() end,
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
	OnStyle = function() end,
	Color = HostColor,
	TipLines = HostTipLines,
	Tip = function() end,
	Moved = function() end,
}
local NEIGHBOR      -- what the window handed the dock (R1)
ns.Dock = {
	Neighbor = function(_, spec)
		NEIGHBOR = spec
		return spec
	end,
	Run = function() end,
	Look = function() end,
	NeighborSnapped = function() return false end,
	NeighborDragged = function() end,
}
ns.Pad = {
	On = function() return true end,
	Follow = function(frame, close) frame.padClose = close end,
	Popup = function(frame, close) frame.padClose = close end,
	Settle = function() end, Front = function() end, KeepOff = function() end, Remember = function() end,
	Skip = function() end, Edge = function() end,
	Scroller = function() return { Sync = function() end } end,
	Stick = function() end, Into = function() end, Hints = function() end,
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
local MISSING = {
	{ spell = 8791, name = "Crimson Silk Vest", required = 185, reachable = true, summary = "Trainer",
		groups = { { title = "Trainers", kind = "trainer", more = 0, lines = { { name = "Tepa", place = { zone = "Thunder Bluff", mapID = 1, x = 44, y = 45 } } } } } },
	{ spell = 8793, name = "Pattern: Shadoweave Mask", required = 245, reachable = false, summary = "Vendor", unknown = true, groups = {} },
}
ns.Where = {
	Required = function() return nil end,
	Missing = function() return MISSING end,
	MissingOne = function(spell) for _, e in ipairs(MISSING) do if e.spell == spell then return e end end end,
	Rep = function() return nil end,
	StandingName = function() return "Honored" end,
	Npc = function() return nil end,
	Go = function() end,
	ForgetKnown = function() end,
	KnownSet = function() return {} end,
	RankInfo = function() return nil end,
}
local CHAR = { queue = {}, prof = {}, known = {} }
ns.Store = {
	version = 1,
	Char = function() return CHAR end,
	Count = function() return { bags = 5, bank = 2, mail = 0, mine = 7, alts = { { name = "Mira", count = 12 } }, altTotal = 12 } end,
	Alts = function() return { ["Player-1"] = { name = "Mira", class = "MAGE", prof = { [171] = { skill = 140, max = 150 } },
		known = { [171] = { [3839] = true, [8762] = true } } } } end,
	WhoKnows = function() return { "Mira" } end,
	ForgetProfession = function() end,
}
ns.Plan = {
	CraftNext = function() return { { spell = 8772, chance = 0.4, perPoint = 800, can = 2 } } end,
	RankName = function() return "Expert" end,
	Forget = function() end,
}
ns.Tips = { Best = function() return 8762 end, LineName = function(line) return line == 171 and "Alchemy" or "Tailoring" end,
	LineIcon = function(line) return line == 171 and 136240 or nil end }
ns.Cooldowns = {
	List = function() return { { spells = { 3839 }, names = { "Mooncloth" }, icon = 1, readyAt = 0, line = 197 } } end,
	Left = function() return "1h 6m" end,
	Short = function() return "2h" end,
	Sane = function(s) return type(s) == "number" and s > 0 and s or nil end,
}
ns.Camping = { 1 }
ns.Camp = { Has = function() return true end, Section = function(d) d:Line("camping items", "small") end,
	Page = function(d) d:Line("camping page", "small") end }
ns.Take = { OursNow = function() return true end, Close = function() end }
ns.Swap = { OnWindow = function(win)
	local b = NewObj("Button", nil, win)
	b.w, b.h = 20, 20
	return b
end }
ns.Guide = { Offer = function() end }
ns.Shop = { Refresh = function() end, Confirm = function() end }
ns.Prices = { Mogul = function() return true end }
C_AddOns = { IsAddOnLoaded = function() return false end,
	GetAddOnMetadata = function(name, field) if name == "DaylightRecipes" and field == "Version" then return "@project-version@" end end }
DaylightUI = { Set = function(_, _, path, value) SETTINGS[path] = value end }

-- ---- the plugin's own files, in the .toc's order -----------------------------------------------
local function Load(file)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
Load("Ranks.lua")
Load("Queue.lua")
Load("SecureOver.lua")
Load("Doc.lua")
Load("Pages.lua")
local PG = dofile(ROOT .. "/Tools/tests/mocks_page.lua")
local ROUTE = PG.Route(ns, { [197] = PG.Plan() })
Load("RoutePage.lua")
Load("GatherPage.lua")
Load("Disenchant.lua")
Load("Craft.lua")
Load("EnchantRow.lua")
Load("Pane.lua")
Load("WindowState.lua")
Load("Shelves.lua")
Load("WindowList.lua")
Load("WindowMenu.lua")
Load("WindowChips.lua")
Load("Window.lua")
Load("WindowBlizzard.lua")
Load("WindowLayout.lua")
Load("WindowPreview.lua")
Load("Modules/Look.lua")
Load("API.lua")

local Window, State, W, P, Look = ns.Window, ns.WinState, ns.Win, ns.Preview, ns.Look
local S = ns.state
local R = DaylightRecipes.API

-- The settings path's stand-in: the value saved, then SettingChanged for it (Core.lua's ns.Set).
local function Tell(key) for _, fn in ipairs(HEARD.SettingChanged or {}) do fn("DaylightRecipes", key) end end
ns.Set = function(key, value)
	SETTINGS[key] = value
	Tell(key)
	return true
end
-- (Host.AfterFight: at once out of a fight, else the latest ask per key at its end.)
local WAITING, ORDER = {}, {}
ns.Host.Fighting = function() return FIGHT end
ns.Host.AfterFight = function(fn, key)
	if not FIGHT then fn() return true end
	if WAITING[key] == nil then ORDER[#ORDER + 1] = key end
	WAITING[key] = fn
	return false
end
local function FightEnds()
	FIGHT = false
	local list = ORDER
	ORDER = {}
	for _, key in ipairs(list) do
		local fn = WAITING[key]
		WAITING[key] = nil
		if fn then fn() end
	end
	Fire("PLAYER_REGEN_ENABLED")
	Flush()
end

-- The window's first open, with "materials" saved as its tab and the look off (S1 looks at it).
DaylightRecipesDB = { win = { v = State.VERSION, folded = {}, details = {}, tab = "materials" } }
Window.SessionStarted()
Flush()
local win = W.win
win.left, win.bottom = 16, 404
W.list.h = 340
W.list.scripts.OnSizeChanged(W.list)
local OPENED = { tab = W.tab, mode = Window.Mode(), saved = DaylightRecipesDB.win.tab, made = Look.Bar() ~= nil }
local parts = Window.Parts()
if #ERRORS > 0 then T.failed[#T.failed + 1] = "opening the window [an error was reported: " .. table.concat(ERRORS, " | ") .. "]" end
ERRORS = {}

-- ---- helpers -----------------------------------------------------------------------------------
local PAGES = { "LookRoute", "LookRoad", "LookMaterials", "LookBook", "LookProfit", "Cards" }
local function DB() return W.DB() end
local function Cards(on) P.SetCards(on) Flush() end

local function Blizzard(on)
	if on then
		Enum = { SpellBookSpellBank = { Player = 0 } }
		C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
		C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
		SETTINGS.blizzardLayout = true
	else
		SETTINGS.blizzardLayout = nil
		C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
		C_SpellBook, Enum = nil, nil
	end
	Window.Relayout()
	Flush()
	if not on then
		-- (The mock's SetAllPoints leaves a size behind; the body has none of its own.)
		rawset(parts.body, "w", 0)
		rawset(parts.body, "h", 0)
		Window.Relayout()
		Flush()
	end
end

local function DropTab(key)
	if ns.ExtraTabs then ns.ExtraTabs[key] = nil end
	for i = #State.TAB_KEYS, 1, -1 do if State.TAB_KEYS[i] == key then table.remove(State.TAB_KEYS, i) end end
end

-- Everything a case may have left: the look off, the window's own layout, Recipes on show.
local function Clean()
	FightEnds()
	P.Release()
	for _, name in ipairs(PAGES) do ns[name] = nil end
	ns.ExtraTabs.route.label = "Route"
	DropTab("profit")
	DropTab("plugin")
	ROUTE.specs[197] = nil
	for _, key in ipairs({ "newLayout", "cardLook", "cardStyle", "cardLookBefore", "cardMaterials", "cardChance", "winScale" }) do SETTINGS[key] = nil end
	UIParent.w, UIParent.h = 1920, 1080
	local db = DB()
	db.rolled, db.look, db.spot, db.details = nil, nil, nil, {}
	Tell(nil)
	if SETTINGS.blizzardLayout then Blizzard(false) end
	if not win:IsShown() then win:Show() end
	Window.SetTab("recipes")
	Window.Rescale()
	Window.ResetPlace()
	Window.Render()
	Flush()
	PRINTED = {}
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

local function Under(o, top)
	while o do
		if o == top then return true end
		o = o.parent
	end
	return false
end
local function Num(v) return type(v) == "number" and ("%.2f"):format(v) or tostring(v) end
local function Points(o)
	local out = {}
	for i, p in ipairs(rawget(o, "points") or {}) do
		local rel, a, b, c = p[2], p[3], p[4], p[5]
		out[i] = p[1] .. ">" .. (type(rel) == "table" and "#" .. tostring(rawget(rel, "__n")) or tostring(rel)) .. " " .. Num(a) .. " " .. Num(b) .. " " .. Num(c)
	end
	table.sort(out)
	return table.concat(out, "; ")
end
-- Every piece of the window that is seen (size, place, words, picture, color) and, seen or not, the frames both layouts
-- place and the numbers the pages are drawn with.
local function Picture()
	local out = {}
	for i, o in ipairs(ALL) do
		if Under(o, win) and o:IsVisible() then
			local c = rawget(o, "rgba")
			out["#" .. i .. " " .. o.kind] = table.concat({ strip(rawget(o, "textValue")), Num(o.w) .. "x" .. Num(o.h), Points(o),
				tostring(rawget(o, "texture")), Num(rawget(o, "alpha")), c and Num(c[1]) .. "/" .. Num(c[4]) or "-", tostring(rawget(o, "active")) }, " | ")
		end
	end
	-- (Rolled up, the window hides its search boxes and leaves them where they were: each open draw places them.)
	local rolled = Window.Mode() == "rolled"
	for name, o in pairs({ col = parts.col, body = parts.body, side = parts.side, tabRow = parts.tabRow, search = W.search,
		pageSearch = parts.pageSearch, altSearch = parts.altDoc.search, craftBar = W.craftBar, grip = win.grip }) do
		local box = name:lower():find("search", 1, true)
		out["place of " .. name] = (rolled and box and "" or Points(o) .. " ") .. tostring(o:IsShown())
	end
	out["window"] = Num(win.w) .. "x" .. Num(win.h) .. " at " .. Points(win) .. " scale " .. Num(win:GetScale())
	out["column"] = Num(W.col)
	out["page widths"] = tostring(parts.pageDoc.fixed) .. " " .. tostring(parts.altDoc.fixed) .. " " .. tostring(parts.detail.fixed) .. " " .. Num(parts.detail.scroll.w)
	out["mode, tab"] = Window.Mode() .. " " .. W.tab
	return out
end
local function Same(a, b, what)
	for k, v in pairs(a) do eq(b[k], v, what .. ": " .. k) end
	for k in pairs(b) do ok(a[k] ~= nil, what .. ": left over: " .. k .. " " .. tostring(b[k])) end
end
-- The picture now, once a second draw of the same page gives it again (else the world moves, not the look).
local function Still(what)
	Window.Render()
	Flush()
	local a = Picture()
	Window.Render()
	Flush()
	Same(a, Picture(), what .. " (drawn again, nothing switched)")
	return a
end

local function InLook(what)
	eq(Look.On(), true, what .. ": the look lays the window out")
	eq(Window.Mode(), "cards", what .. ": its mode")
	eq(win.w, 760, what .. ": 760 wide")
	eq(W.col, 760, what .. ": the column too")
	ok(not parts.tabRow:IsVisible(), what .. ": the window's own tab row away")
end
local function OutOfLook(what)
	eq(Look.On(), false, what .. ": the look is off")
	ok(win.w ~= 760 and W.col ~= 760, what .. ": no 760 left (" .. Num(win.w) .. ", " .. Num(W.col) .. ")")
end
local function Keys(list)
	local out = {}
	for i, b in ipairs(list) do out[i] = b.key end
	return table.concat(out, " ")
end
local function OwnTabs()
	local out = {}
	for _, b in ipairs(W.tabButtons) do if b:IsVisible() then out[#out + 1] = b end end
	return Keys(out)
end
-- How the look looks is picked in the plugin's options alone (owner, 2026-12-23): nothing in the window, a button or a text,
-- is one of its choices. In the tab row there is nothing but tabs.
-- (Core.lua's labels and choices. Neither look is a preview any more: no text may say so either, whatever stands before it.)
local CHOICES = { ["Card Look"] = true, Standard = true, Bold = true, Lanes = true, Wall = true, Graph = true, Blocks = true,
	["New Layout"] = true, ["Blizzard Layout"] = true, ["Card Style"] = true, ["Materials View"] = true, ["Chance View"] = true }
local function NoChoices(what)
	local seen = 0
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and Under(o, win) and o:IsVisible() then
			seen = seen + 1
			local text = strip(rawget(o, "textValue"))
			ok(not CHOICES[text], what .. ": a choice of the options in the window: " .. text)
			ok(not text:find("(Preview)", 1, true), what .. ": a look called a preview: " .. text)
		end
	end
	ok(seen > 0, what .. ": (words were looked at)")
	local first = Look.Tabs()[1]
	if not first then return end
	local isTab = {}
	for _, b in ipairs(Look.Tabs()) do isTab[b] = true end
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == first.parent and o:IsVisible() then
			ok(isTab[o], what .. ": a button in the tab row that is no tab: " .. strip(rawget(o, "text") and o.text.textValue))
		end
	end
end
local function Said(text)
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and strip(rawget(o, "textValue")) == text then return true end
	end
	return false
end
local function Renders(fn)
	local n, real = 0, Window.Render
	Window.Render = function(...) n = n + 1 return real(...) end
	local good, err = pcall(fn)
	Window.Render = real
	if not good then error(err, 0) end
	return n
end

-- ---- S1 ------------------------------------------------------------------------------------------
-- FAULT: TabFor answers any key of State.LOOK_KEYS; or Look.lua builds its row as it loads.
T.case("S1.1 the first open with Materials saved and the look off: Recipes, nothing of the look made", function()
	eq(OPENED.tab, "recipes", "the tab")
	eq(OPENED.mode, "compact", "the window's own layout")
	eq(OPENED.saved, "materials", "the saved tab isn't written over by opening")
	eq(OPENED.made, false, "no frame of the look")
end)

-- FAULT: SetTab writes the tab it falls back to.
Case("S1.2 Materials and Specialization: their own tabs in the look, Recipes without it, there again with it", function()
	ROUTE.specs[197] = { { group = "main", at = 200, list = { { spell = 8762, unlocks = 2 } } } }
	for _, key in ipairs({ "materials", "spec" }) do
		Cards(true)
		Window.SetTab(key)
		eq(W.tab, key, key .. ": on show in the look")
		Cards(false)
		eq(W.tab, "recipes", key .. ": Recipes with the look off")
		ok(W.list:IsVisible(), key .. ": the recipe list shows")
		eq(DB().tab, key, key .. ": still the saved tab")
		Cards(true)
		eq(W.tab, key, key .. ": back with the look")
		Cards(false)
	end
end)

-- ---- S2 ------------------------------------------------------------------------------------------
-- FAULT: any one line out of Look.PutBack (detail.fixed, the scroll's width, pageDoc.fixed, W.col, side, row, bar), or
-- its Lay.PutBack call; or Look.Settle after Lay.Shape in Render.
for _, blizzard in ipairs({ false, true }) do
	local which = blizzard and "the Blizzard Layout saved on" or "the window's own layout"
	for _, tab in ipairs({ "recipes", "queue", "route", "missing" }) do
		Case("S2 on, off, on, off: every frame back, " .. which .. ", " .. tab, function()
			Blizzard(blizzard)
			Window.SetTab(tab)
			local before = Still(tab)
			eq(Window.Mode() == "layout", blizzard, "(the layout it starts in)")
			Cards(true)
			InLook("on")
			local on = Still("the look")
			local made = #ALL
			Cards(false)
			OutOfLook("off")
			Same(before, Picture(), "off")
			eq(SETTINGS.blizzardLayout, blizzard and true or nil, "the Blizzard Layout's setting never written")
			Cards(true)
			InLook("on again")
			Same(on, Picture(), "on again")
			Cards(false)
			Same(before, Picture(), "off again")
			eq(#ALL, made, "no frame made by the second round")
		end)
	end
end

-- FAULT: State.SetDetails called by the look; or `side` left hidden by PutBack where the details were open.
Case("S2 on and off with the details open: open again", function()
	SETTINGS.newLayout = true
	DB().details.queue = true
	Window.SetTab("queue")
	local before = Still("the details open")
	eq(Window.Mode(), "expanded", "(expanded)")
	Cards(true)
	InLook("on")
	Cards(false)
	Same(before, Picture(), "off")
	eq(DB().details.queue, true, "the saved choice kept")
end)

-- ---- S3 ------------------------------------------------------------------------------------------
-- FAULT: PreviewSwitched returns before its `turned` block when the window is hidden.
for _, blizzard in ipairs({ false, true }) do
	Case("S3 switched while the window is hidden, " .. (blizzard and "the Blizzard Layout saved on" or "its own layout"), function()
		Blizzard(blizzard)
		local before = Still("shown")
		win:Hide()
		Cards(true)
		ok(not win:IsShown(), "it stays hidden")
		win:Show()
		Flush()
		InLook("shown again")
		win:Hide()
		Cards(false)
		ok(W.col ~= 760, "off while hidden: the column's own width at once")
		win:Show()
		Flush()
		OutOfLook("shown again")
		Same(before, Picture(), "off while hidden")
	end)
end

-- ---- S4 ------------------------------------------------------------------------------------------
-- FAULT: `W.col = colBefore or State.W` left out of PutBack (a page without tabs works out no width of its own).
for _, blizzard in ipairs({ false, true }) do
	Case("S4 from an alt's page, " .. (blizzard and "the Blizzard Layout saved on" or "its own layout"), function()
		Blizzard(blizzard)
		Window.ShowAlt("Player-1", 171)
		Flush()
		local before = Still("the alt's page")
		Cards(true)
		InLook("on")
		ok(W.alt ~= nil and parts.altDoc.scroll:IsVisible(), "still the alt's page")
		eq(parts.altDoc.fixed, 760, "across the frame")
		ok(not parts.side:IsShown(), "no right column")
		eq(#Look.Tabs(), 0, "no tabs, as before")
		Cards(false)
		ok(W.alt ~= nil, "off: still the alt's page")
		OutOfLook("off")
		Same(before, Picture(), "off")
		Window.SetTab("recipes")
		ok(W.alt == nil and W.list:IsVisible(), "a tab leaves it as ever")
	end)
end

-- ---- S5 ------------------------------------------------------------------------------------------
-- (The hidden setting cardLookBefore, per profile as the others; not the window's saved table any more.)
local function NotInWindow(what) ok(not (DB().look and rawget(DB().look, "newBefore") ~= nil), what .. ": nothing of it in the window's own saved table") end

-- FAULT: `~= true` read as `== true` in SetCards(false); a layout for the hidden setting's own write; Preview.quiet left on.
Case("S5.1 New Layout off before: on with the look, off with it; one layout for each press", function()
	eq(Renders(function() P.SetCards(true) end), 1, "on: laid out once")
	Flush()
	ok(SETTINGS.newLayout == true and SETTINGS.cardLook == true, "both on")
	ok(SETTINGS.cardLookBefore ~= true, "how New Layout was: off")
	NotInWindow("on")
	Look.Memory().from = "queue"
	ns.Set("cardMaterials", "wall")
	ns.Set("cardChance", "blocks")
	eq(Renders(function() P.SetCards(false) end), 1, "off: laid out once")
	Flush()
	ok(SETTINGS.newLayout == false and SETTINGS.cardLook == false, "both off")
	ok(SETTINGS.cardLookBefore ~= true, "nothing remembered")
	eq(DB().look and DB().look.from, "queue", "the page's own choice kept")
	ok(SETTINGS.cardMaterials == "wall" and SETTINGS.cardChance == "blocks", "and the two views picked in the options")
	eq(Renders(function()
		ns.Set("cardLookBefore", true)
		ns.Set("cardLookBefore", false)
	end), 0, "the hidden setting alone lays nothing out")
end)

-- FAULT: `Before(false)` whatever New Layout was; or the remembered value left true for the next time.
Case("S5.2 New Layout on before: it stays on", function()
	SETTINGS.newLayout = true
	Cards(true)
	eq(SETTINGS.cardLookBefore, true, "kept: it was on")
	NotInWindow("on")
	Cards(false)
	ok(SETTINGS.cardLookBefore ~= true, "off: the note used up")
	eq(SETTINGS.newLayout, true, "New Layout still on")
	eq(SETTINGS.cardLook, false, "the look off")
	eq(P.On(), true, "and New Layout draws")
end)

-- FAULT: SetCards(false) writes `newLayout = cardLookBefore`; or LayoutOff leaves the remembered value.
Case("S5.3 a settings reset (New Layout off first, then the look): New Layout is never turned on", function()
	for _, was in ipairs({ true, false }) do
		local what = "New Layout " .. (was and "on" or "off") .. " before"
		SETTINGS.newLayout = was
		Cards(true)
		local seen, set = false, ns.Set
		ns.Set = function(key, value)
			if key == "newLayout" and value == true then seen = true end
			return set(key, value)
		end
		ns.Set("newLayout", false)
		OutOfLook(what .. ", New Layout reset")
		P.SetCards(false)
		ns.Set = set
		Flush()
		eq(seen, false, what .. ": never written on")
		eq(SETTINGS.newLayout, false, what .. ": off")
		eq(SETTINGS.cardLook, false, what .. ": the look off")
		ok(SETTINGS.cardLookBefore ~= true, what .. ": nothing remembered")
		NotInWindow(what)
		OutOfLook(what .. ", all reset")
	end
end)

-- FAULT: the `path == nil` line out of SettingChanged.
Case("S5.4 all settings at once (another profile's): the look goes with them", function()
	local before = Still("before")
	Cards(true)
	SETTINGS.newLayout, SETTINGS.cardLook = nil, nil
	Tell(nil)
	Flush()
	Same(before, Picture(), "after the profile change")
end)

-- FAULT: SetCards(true) returns when cardLook is saved on though New Layout is off.
Case("S5.5 the look saved on under New Layout off draws nothing; its switch then turns both on", function()
	SETTINGS.cardLook = true
	Tell("cardLook")
	OutOfLook("New Layout off")
	Cards(true)
	InLook("switched")
	eq(SETTINGS.newLayout, true, "New Layout on")
end)

-- ---- S6 ------------------------------------------------------------------------------------------
-- FAULT: Preview.Hold keeps newLayout alone; or SetCards writes before it holds; or no Release at the end.
Case("S6.1 on in a fight: one chat line, all three settings held, laid out once after it", function()
	FIGHT = true
	local before = Still("in the fight, before the switch")
	local n = Renders(function()
		P.SetCards(true)
		ns.Set("cardStyle", "bold")
	end)
	eq(n, 0, "nothing laid out in the fight")
	eq(#PRINTED, 1, "one chat line")
	eq(PRINTED[1], "Card Look switches once the fight ends.", "what it says")
	ok(SETTINGS.newLayout == true and SETTINGS.cardLook == true and SETTINGS.cardStyle == "bold", "all three saved at once")
	ok(P.On() == false and P.Cards() == nil and P.Holding() == true, "what is on screen is held")
	ns.Changed()
	Flush()
	Same(before, Picture(), "another draw in the fight")
	eq(Renders(FightEnds), 1, "the fight over: laid out once")
	eq(P.Holding(), false, "nothing held")
	eq(P.Cards(), "bold", "the look, in the style picked")
	InLook("after the fight")
	eq(#PRINTED, 1, "nothing more said")
end)

-- FAULT: Hold reads the style anew while it holds.
Case("S6.2 off in a fight: the look stays as it is until the end, then every frame is back", function()
	local before = Still("before")
	Cards(true)
	PRINTED = {}
	FIGHT = true
	local on = Still("the look in the fight")
	ns.Set("cardStyle", "bold")
	P.SetCards(false)
	eq(#PRINTED, 1, "one chat line")
	ok(P.On() == true and P.Cards() == "standard", "held: New Layout, the look and its style")
	ns.Changed()
	Flush()
	Same(on, Picture(), "another draw in the fight")
	eq(Renders(FightEnds), 1, "the fight over: laid out once")
	eq(P.Holding(), false, "nothing held")
	Same(before, Picture(), "off")
	eq(SETTINGS.newLayout, false, "New Layout as it was")
end)

-- FAULT: `mine` left out: a hold nobody lets go of.
Case("S6.3 on and off in one fight: nothing changes and nothing stays held", function()
	local before = Still("before")
	FIGHT = true
	P.SetCards(true)
	P.SetCards(false)
	eq(#PRINTED, 1, "one chat line")
	FightEnds()
	eq(P.Holding(), false, "nothing held")
	Same(before, Picture(), "as before")
	PRINTED = {}
	FIGHT = true
	P.SetCards(false)
	eq(P.Holding(), false, "off when it is off already: nothing to wait for")
	eq(#PRINTED, 0, "and nothing said")
	ns.Set("cardStyle", "bold")
	eq(#PRINTED, 0, "a style with the look off: nothing said")
end)

-- ---- S7 ------------------------------------------------------------------------------------------
local METHODS = { "Line", "Heading", "Row", "Buttons", "Fold", "Rule", "Pickers" }
local function Show(v, depth)
	if type(v) == "function" then return "fn" end
	if type(v) ~= "table" then return tostring(v) end
	if rawget(v, "scripts") then return "frame" end
	if depth > 4 then return "..." end
	local out = {}
	for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. Show(x, depth + 1) end
	table.sort(out)
	return "{" .. table.concat(out, ", ") .. "}"
end
-- Every drawing call on the two docs while fn runs: { page = { ... }, detail = { ... } }.
local function Calls(fn)
	local log = { page = {}, detail = {} }
	for name, d in pairs({ page = parts.pageDoc, detail = parts.detail }) do
		for _, m in ipairs(METHODS) do
			local real = d[m]
			ok(type(real) == "function", "(a doc has " .. m .. ")")
			rawset(d, m, function(self, ...)
				local args = {}
				for i = 1, select("#", ...) do args[i] = Show((select(i, ...)), 1) end
				table.insert(log[name], m .. "(" .. table.concat(args, ", ") .. ")")
				return real(self, ...)
			end)
		end
	end
	local good, err = pcall(fn)
	for _, d in pairs({ parts.pageDoc, parts.detail }) do for _, m in ipairs(METHODS) do rawset(d, m, nil) end end
	if not good then error(err, 0) end
	return log
end
local function SameCalls(a, b, what)
	for i = 1, math.max(#a, #b) do eq(b[i], a[i], what .. ", call " .. i) end
	ok(#a > 0, what .. ": something drawn")
end
local function ListRows()
	local rows = {}
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") then rows[#rows + 1] = o end
	end
	table.sort(rows, function(a, b) return a.points[1][5] > b.points[1][5] end)
	for i, o in ipairs(rows) do rows[i] = tostring(o.entry.spell or o.entry.name or o.entry.text) .. " " .. strip(o.name.textValue) end
	return table.concat(rows, "; ")
end

-- FAULT: Look.beside not set (the Route page then draws the picked step's details twice); or Pages.Queue without its ctx;
-- or the wrong page under a tab.
for _, tab in ipairs({ "recipes", "queue", "missing", "route", "profit" }) do
	Case("S7 " .. tab .. ": today's page in the frame, the same calls as New Layout with its details open", function()
		ok(R.RegisterTab("profit", "Profit", function(d, ctx)
			d:Heading("Best")
			d:Row({ left = "Silk Headband", right = ctx.make and "make" or "no", onClick = ctx.redraw })
		end), "(the Profit plugin's tab)")
		if #CHAR.queue == 0 then ns.Queue.Add(8762, 2) end
		SETTINGS.newLayout = true
		DB().details[tab] = true
		ns.RoutePage.Pick(197, 8762, nil, 165)
		local other = tab == "recipes" and "queue" or "recipes"
		Window.SetTab(other)
		Flush()
		local own = Calls(function() Window.SetTab(tab) end)
		Flush()
		eq(Window.Mode(), "expanded", "(the window's own layout, expanded)")
		local rows = ListRows()
		Window.SetTab(other)
		Cards(true)
		local look = Calls(function() Window.SetTab(tab) end)
		Flush()
		InLook(tab)
		SameCalls(own.detail, look.detail, "the right column")
		if tab == "recipes" then
			ok(rows ~= "", "(rows in the list)")
			eq(ListRows(), rows, "the list's rows")
			ok(W.list:IsVisible() and W.search:IsVisible(), "the list and its search show")
			ok(W.craftBar:IsVisible(), "and the craft bar")
		else
			SameCalls(own.page, look.page, "the page")
			ok(parts.pageDoc.scroll:IsVisible() and not W.list:IsVisible(), "in the left column")
			eq(parts.pageDoc.fixed, Look.LEFT, "as wide as it")
		end
		ok(parts.side:IsVisible(), "the right column shows")
		eq(parts.detail.fixed, Look.RIGHT - 1, "as wide as its place")
		ok(not W.detailsButton:IsVisible(), "no Details button: it is always open")
	end)
end

-- ---- S8 ------------------------------------------------------------------------------------------
-- FAULT: RouteMaterials (Look.lua) leaves out the route's rows; or the right column shows the picked recipe there.
Case("S8.1 Materials: the step's and the route's materials, the step beside them", function()
	Cards(true)
	Window.SetTab("route")
	Flush()
	Window.SetTab("recipes")
	Flush()
	local route = Calls(function() Window.SetTab("route") end)
	Window.SetTab("recipes")
	local mats = Calls(function() Window.SetTab("materials") end)
	Flush()
	SameCalls(route.detail, mats.detail, "the right column, as the Route tab's")
	local text = table.concat(mats.page, "\n")
	local rows = ns.RoutePage.RouteMaterials(ROUTE.Get(197))
	ok(#rows > 0, "(the route takes materials)")
	for _, m in ipairs(rows) do
		ok(text:find(("right=%d / %d"):format(m.held, m.need), 1, true), "item " .. m.itemID .. ": held and needed")
	end
	ok(text:find("Heading(Materials", 1, true), "under their heading")
end)

-- FAULT: Parts.Spec called with the doc and the line swapped; or the page left in the 400 column.
Case("S8.2 Specialization: the route's choices across the frame", function()
	ROUTE.specs[197] = { { group = "main", at = 200, list = { { spell = 8762, unlocks = 2 } } } }
	Cards(true)
	local log = Calls(function() Window.SetTab("spec") end)
	Flush()
	ok(#log.page > 0, "drawn")
	ok(table.concat(log.page, "\n"):find("Silk Headband", 1, true), "with the choice")
	eq(parts.pageDoc.fixed, 760, "across the frame")
	ok(not parts.side:IsShown(), "no right column")
end)

-- ---- S9 ------------------------------------------------------------------------------------------
-- FAULT: Look.Shows answers true for all; or State.Tabs drops the keys that aren't the look's.
Case("S9 the tabs: Profit with its plugin, Specialization with rows, another plugin's after them", function()
	local own = OwnTabs()
	Cards(true)
	eq(Keys(Look.Tabs()), "route materials recipes queue", "neither Profit nor Specialization")
	ROUTE.specs[197] = { { group = "main", at = 200, list = { { spell = 8762, unlocks = 2 } } } }
	Window.Render()
	eq(Keys(Look.Tabs()), "route materials recipes queue spec", "a profession with specializations")
	local drawn = 0
	ok(R.RegisterTab("profit", "Profit", function(d) d:Line("profit") end), "(the Profit plugin's)")
	ok(R.RegisterTab("plugin", "Plugin", function(d) drawn = drawn + 1 d:Line("a plugin's page") end), "(a plugin's tab)")
	Window.Render()
	eq(Keys(Look.Tabs()), "route materials recipes queue profit spec plugin", "all of them, the other plugin's last")
	for _, b in ipairs(Look.Tabs()) do ok(b:IsVisible(), b.key .. ": shows") end
	Look.TabOf().plugin:Click()
	Flush()
	ok(W.tab == "plugin" and drawn > 0 and Said("a plugin's page"), "pressed: its page")
	S.linked = true
	Window.Render()
	local linked = Keys(Look.Tabs())
	S.linked = false
	ok(not linked:find("spec", 1, true), "someone's linked recipes: no Specialization")
	Cards(false)
	ok(W.tab == "plugin" and Said("a plugin's page"), "the look off: the plugin's page still open")
	DropTab("plugin")
	DropTab("profit")
	Window.SetTab("recipes")
	eq(OwnTabs(), own, "the window's own tabs as before")
end)

-- ---- S10 -----------------------------------------------------------------------------------------
-- FAULT: padTabs steps tabButtons in the look; or the Y entry keeps offering Details.
Case("S10 a controller: LB and RB step the look's tabs, Y offers no Details", function()
	local function Y() for _, k in ipairs(win.padKeys) do if k.key == "Y" then return k end end end
	eq(Y().when(nil), true, "the window's own layout: Y opens the details")
	Cards(true)
	Window.SetTab("materials")
	local list, at = win.padTabs()
	eq(Keys(list), Keys(Look.Tabs()), "the tabs stepped through")
	eq(at, 2, "standing on Materials")
	eq(Y().when(nil), false, "Y: nothing to open")
	Window.SetTab("missing")
	list, at = win.padTabs()
	eq(list[at] and list[at].key, "recipes", "To Learn stands at Recipes")
	eq(Keys(Window.TourParts().tabs), Keys(Look.Tabs()), "a tour points at the same tabs")
	Window.SetDetails(false)
	eq(next(DB().details), nil, "no saved state from it")
	Cards(false)
	eq(Keys((win.padTabs())), OwnTabs(), "off: the window's own again")
	eq(Y().when(nil), true, "and Y opens the details")
end)

-- ---- S11 -----------------------------------------------------------------------------------------
-- FAULT: Look.On without `not W.Rolled()`.
Case("S11 rolled up: today's bar; unrolled: the look; off while rolled up: the window's own", function()
	SETTINGS.newLayout = true
	Window.Render()
	local open = Still("open")
	Window.SetRolled(true)
	local rolled = Still("rolled up")
	eq(Window.Mode(), "rolled", "(rolled up)")
	Window.SetRolled(false)
	Cards(true)
	local look = Still("the look")
	Window.SetRolled(true)
	eq(Look.On(), false, "rolled up: not the look's")
	Same(rolled, Picture(), "rolled up from the look")
	Window.SetRolled(false)
	InLook("unrolled")
	Same(look, Picture(), "unrolled")
	Window.SetRolled(true)
	Cards(false)
	Same(rolled, Picture(), "off while rolled up")
	Window.SetRolled(false)
	Same(open, Picture(), "unrolled after it")
end)

-- ---- S12 -----------------------------------------------------------------------------------------
-- FAULT: Scale() keeps W.col + State.DETAIL in the look.
Case("S12.1 a 1024 wide screen: all 760 fit, at any Window Size", function()
	UIParent.w, UIParent.h = 1024, 768
	for _, size in ipairs({ 1, 1.5, 0.7 }) do
		SETTINGS.winScale = size
		Window.Rescale()
		local before = win:GetScale()
		Cards(true)
		InLook("Window Size " .. size)
		local s = win:GetScale()
		ok(win.w * s <= 1024 + 1e-6, ("Window Size %s: %.1f of 1024"):format(size, win.w * s))
		ok(math.abs(s - math.min(size, 1024 / 760)) < 1e-9, "Window Size " .. size .. ": no smaller than it must be")
		Cards(false)
		eq(win:GetScale(), before, "Window Size " .. size .. ": off, the scale as before")
	end
end)

-- FAULT: PreviewSwitched without Place() (the spot is kept in screen units, so it moves with the scale); or SavePlace in it.
Case("S12.2 the saved spot: the same corner on the screen in both, never written", function()
	-- (Both are made smaller to fit 1000: the look's 760 to 1.32, the window's own 420 and 360 to 1.28.)
	UIParent.w = 1000
	SETTINGS.winScale = 1.5
	Window.Rescale()
	DB().spot = { 240, 900 }
	Cards(true)
	Cards(false)
	local before = Still("before")
	local function Corner()
		local p = win.points[1]
		return Num(p[4] * win:GetScale()) .. " " .. Num(p[5] * win:GetScale())
	end
	eq(Corner(), "240.00 900.00", "(where it stands)")
	local was = win:GetScale()
	Cards(true)
	-- (Narrower than the window's own two columns, so it may be larger on this screen, not smaller.)
	ok(math.abs(was - 1000 / 780) < 1e-6, ("the window's own scale: %.4f, 1000 over 780"):format(was))
	ok(math.abs(win:GetScale() - 1000 / 760) < 1e-6, ("the look's: %.4f, 1000 over 760"):format(win:GetScale()))
	ok(win:GetScale() > was, "the look's is the larger one")
	eq(Corner(), "240.00 900.00", "the look: the same corner")
	Cards(false)
	Same(before, Picture(), "off")
	ok(DB().spot[1] == 240 and DB().spot[2] == 900, "the saved spot untouched")
end)

-- ---- S13 -----------------------------------------------------------------------------------------
-- (The mock's words are 6 a letter. The four tabs Route, Materials, Recipes, Queue take 48 + 72 + 60 + 48, three gaps of 4 and
-- 8 at each edge: 256. "Wegbeschreibung" is 15 letters, 90. Four of it: 378 in Route's place, 586 in all, which the whole
-- width has room for; the room the switches left, about 460, hadn't. Seven: 648, 856 in all and 816 at the least padding,
-- so a second row at any width up to 760; Materials still ends at 732 in the first.)
-- FAULT: a `max` smaller than State.LOOK_W (room still kept for the switches); or the row's height left at one.
Case("S13 the tabs have the whole width; longer words take a second row, none cut", function()
	Cards(true)
	eq(Look.Top(), 28, "one row")
	local function Row(what)
		local right, tops = {}, {}
		for _, b in ipairs(Look.Tabs()) do
			local p = b.points[1]
			ok(b.w >= 6 * #strip(b.text.textValue) + 8, what .. ", " .. b.key .. ": its words whole")
			ok(p[4] >= (right[p[5]] or 0), what .. ", " .. b.key .. ": clear of the tab before it")
			ok(p[4] + b.w <= 760, what .. ", " .. b.key .. ": inside the window")
			right[p[5]] = p[4] + b.w
			tops[p[5]] = (tops[p[5]] or 0) + 1
		end
		return tops
	end
	Row("English")
	ns.ExtraTabs.route.label = ("Wegbeschreibung"):rep(4)
	Window.Render()
	eq(Look.Top(), 28, "586 wide: still one row")
	eq(Row("long")[-28], 4, "all four in it")
	ns.ExtraTabs.route.label = ("Wegbeschreibung"):rep(7)
	Window.Render()
	eq(Look.Top(), 56, "856 wide: two rows")
	eq(parts.body.points[1][5], -56, "the pages start under both")
	local tops = Row("longer")
	ok(tops[-28] == 2 and tops[-56] == 2, "the first row as full as it can be: two tabs in each")
	ns.ExtraTabs.route.label = "Route"
	Window.Render()
	eq(Look.Top(), 28, "one row again")
end)

-- ---- S14 -----------------------------------------------------------------------------------------
-- FAULT: page.Draw called outside P.Draw; or right:Finish() skipped after an error.
Case("S14 a page whose Draw fails: said on the page, reported, the window and its other tabs go on", function()
	Cards(true)
	Window.SetTab("recipes")
	for _, where in ipairs({ "at once", "halfway" }) do
		ns.LookRoute = { Draw = function(left, right)
			if where == "halfway" then left:Line("half a page") right:Line("half a column") end
			error("planted " .. where, 0)
		end }
		parts.detail.drawn = nil
		ok(pcall(Window.SetTab, "route"), where .. ": nothing thrown at the window")
		local reported = ERRORS
		ERRORS = {}
		ok(#reported == 1 and reported[1]:find("planted " .. where, 1, true), where .. ": reported once (" .. table.concat(reported, " | ") .. ")")
		ok(Said("Something went wrong drawing this page."), where .. ": said on the page")
		InLook(where)
		eq(parts.detail.drawn, true, where .. ": the right column finished")
		Window.SetTab("queue")
		ok(W.tab == "queue" and parts.pageDoc.scroll:IsVisible() and not Said("half a column"), where .. ": the next tab draws, nothing left over")
		Window.SetTab("recipes")
	end
	Flush()
end)

-- ---- S15 -----------------------------------------------------------------------------------------
-- FAULT: the page's Columns ignored; or `right` handed to a page across the frame.
Case("S15.1 a page of the look's own: its columns, its docs, its tabs", function()
	local got
	local wide = 500
	ns.LookBook = { Tabs = { queue = true }, Columns = function() return wide end,
		Draw = function(left, right, ctx, bold)
			got = { left = left, right = right, ctx = ctx, bold = bold }
			left:Line("the page")
			if right then right:Line("beside it") end
		end }
	Cards(true)
	Window.SetTab("queue")
	ok(got and got.left == parts.pageDoc and got.right == parts.detail and got.ctx == parts.pageCtx, "both docs and the window's ctx")
	eq(got.bold, false, "Standard")
	ok(parts.pageDoc.fixed == 500 and parts.detail.fixed == 259, "500, and the rest less the edge")
	ok(Said("the page") and Said("beside it"), "both on show")
	wide = 760
	Window.Render()
	ok(got.right == nil and not parts.side:IsShown() and parts.pageDoc.fixed == 760, "across the frame: no right column, no doc for it")
	got = nil
	Window.SetTab("recipes")
	ok(got == nil and W.list:IsVisible(), "a tab it doesn't name: today's page")
end)

-- (The styles were buttons in the tab row until 2026-12-23. The options write the same settings: cardStyle by itself, Card
-- Look through Preview.SetCards, Core.lua's CardsSet.)
-- FAULT: Bold's road used in Standard; or cardStyle left out of what SettingChanged lays out.
Case("S15.2 the style picked in the options: Bold, Standard, and the look off", function()
	local drew
	ns.LookRoute = { Draw = function(left) drew = "route" left:Line("x") end }
	ns.LookRoad = { Draw = function(left) drew = "road" left:Line("x") end }
	Cards(true)
	Window.SetTab("route")
	eq(drew, "route", "Standard's page")
	NoChoices("Standard")
	eq(Renders(function() ns.Set("cardStyle", "bold") end), 1, "Bold: laid out once")
	Flush()
	ok(SETTINGS.cardLook == true and P.Cards() == "bold" and drew == "road", "Bold: its road")
	NoChoices("Bold")
	local road = ns.LookRoad
	ns.LookRoad = nil
	Window.Render()
	eq(drew, "route", "no road yet: Standard's page")
	ns.LookRoad = road
	Window.Render()
	eq(drew, "road", "(there again)")
	eq(Renders(function() ns.Set("cardStyle", "standard") end), 1, "Standard: laid out once")
	Flush()
	ok(P.Cards() == "standard" and drew == "route", "back to Standard's page")
	drew = nil
	Cards(false)
	OutOfLook("Card Look off in the options")
	eq(drew, nil, "none of its pages drawn")
	eq(SETTINGS.newLayout, false, "New Layout as before")
	NoChoices("the look off")
end)

-- FAULT: a switch of the look left or put back in the window, whichever page or header has it; New Layout's row
-- back on the Professions page.
for _, dui in ipairs({ true, false }) do
	Case("S15.6 none of the look's choices is in the window, on any tab or page, in both styles, "
		.. (dui and "with Daylight UI" or "without it"), function()
		local kept = DaylightUI
		if not dui then DaylightUI = nil end
		local good, err = pcall(function()
			ROUTE.specs[197] = { { group = "main", at = 200, list = { { spell = 8762, unlocks = 2 } } } }
			ok(R.RegisterTab("profit", "Profit", function(d) d:Line("profit") end), "(the Profit plugin's tab)")
			Cards(true)
			for _, style in ipairs({ "standard", "bold" }) do
				ns.Set("cardStyle", style)
				Flush()
				eq(P.Cards(), style, "(the style)")
				local keys = {}
				for i, b in ipairs(Look.Tabs()) do keys[i] = b.key end
				eq(table.concat(keys, " "), "route materials recipes queue profit spec", "(every tab)")
				keys[#keys + 1] = "missing"
				for _, key in ipairs(keys) do
					Window.SetTab(key)
					Flush()
					NoChoices(style .. ", " .. key)
				end
				Window.ShowAlt("Player-1", 171)
				Flush()
				NoChoices(style .. ", an alt's page")
				Window.ShowGather(W.PROFS)
				Flush()
				NoChoices(style .. ", the Professions page")
				Window.SetTab("recipes")
				Window.SetRolled(true)
				Flush()
				NoChoices(style .. ", rolled up")
				Window.SetRolled(false)
				Flush()
			end
			Cards(false)
			Window.ShowGather(W.PROFS)
			Flush()
			NoChoices("the look off, the Professions page")
			Window.SetTab("recipes")
		end)
		DaylightUI = kept
		if not good then error(err, 0) end
	end)
end

-- What the options' two dropdowns do, by how often the page is drawn. n: the draws asked of the window, and what drew.
-- FAULT: `== "bold"` out of the two settings' line in SettingChanged; that line gone (nothing until the next draw); a second
-- Render after it; or the two sent through PreviewSwitched (the window laid out anew, a wait in a fight).
Case("S15.7 Materials View and Chance View picked: one draw in Bold, none in Standard, the look off or the window closed", function()
	local drawn = 0
	local page = { Draw = function(left) drawn = drawn + 1 left:Line("x") end }
	ns.LookRoute, ns.LookRoad, ns.LookMaterials = page, page, page
	local function Draws(what, want, key, value)
		drawn = 0
		local n = Renders(function() ns.Set(key, value) Flush() end)
		eq(drawn, want, what .. ", " .. key .. " to " .. tostring(value) .. ": the page's draws")
		ok(n <= math.max(want, 1), what .. ", " .. key .. " to " .. tostring(value) .. ": asked of the window " .. n .. " times")
		eq(SETTINGS[key], value, what .. ": saved")
	end
	local function Both(what, want)
		for _, tab in ipairs({ "route", "materials" }) do
			if W.tab ~= tab then
				Window.SetTab(tab)
				Flush()
			end
			Draws(what .. ", " .. tab, want, "cardMaterials", "wall")
			Draws(what .. ", " .. tab, want, "cardChance", "blocks")
			Draws(what .. ", " .. tab, want, "cardMaterials", "lanes")
			Draws(what .. ", " .. tab, want, "cardChance", "graph")
		end
	end
	Cards(true)
	Both("Standard", 0)
	ns.Set("cardStyle", "bold")
	Flush()
	Both("Bold", 1)
	eq(#PRINTED, 0, "nothing said in chat")
	win:Hide()
	Draws("Bold, the window closed", 0, "cardMaterials", "wall")
	Draws("Bold, the window closed", 0, "cardChance", "blocks")
	ok(not win:IsShown(), "it stays closed")
	win:Show()
	Flush()
	ok(drawn > 0, "opened again: drawn")
	Cards(false)
	local before = Still("the look off")
	eq(Renders(function()
		ns.Set("cardMaterials", "lanes")
		ns.Set("cardChance", "graph")
	end), 0, "the look off: no draw at all")
	Flush()
	Same(before, Picture(), "the look off, the two changed")
end)

-- FAULT: `bold` not handed to a page but the road; or PageOf's Columns asked without it.
Case("S15.4 Materials and Profit are told the style, for their columns and their draw", function()
	for _, e in ipairs({ { "materials", "LookMaterials" }, { "profit", "LookProfit" } }) do
		local tab, name = e[1], e[2]
		local asked, drew, beside
		if tab == "profit" then ok(R.RegisterTab("profit", "Profit", function(d) d:Line("today's") end), "(the Profit plugin's tab)") end
		ns[name] = { Columns = function(_, bold)
				asked = bold
				return bold and Look.WIDE or 500
			end,
			Draw = function(left, right, _, bold)
				drew, beside = bold, right ~= nil
				left:Line("x")
			end }
		Cards(true)
		Window.SetTab(tab)
		Flush()
		ok(asked == false and drew == false and beside == true, tab .. ": Standard, with its right column")
		ns.Set("cardStyle", "bold")
		Flush()
		ok(asked == true and drew == true and beside == false, tab .. ": Bold, across the page")
		eq(parts.pageDoc.fixed, 760, tab .. ": its width")
		ns.Set("cardStyle", "standard")
		Flush()
		ok(asked == false and drew == false and beside == true, tab .. ": Standard again")
		Cards(false)
	end
end)

-- (Lanes or Wall and Graph or Blocks are settings now: the game saves those, and the lab's reload has them.)
-- FAULT: win.look dropped by State.Migrate or by the switch; the choice kept in a local (gone with a reload); a style or the
-- look's switch that writes the two views back to their defaults.
Case("S15.5 the choices last over the styles, the look off and on, and a reload", function()
	local function Kept(what)
		eq(Look.Memory().from, "queue", what .. ": whose materials")
		ok(SETTINGS.cardChance == "blocks" and SETTINGS.cardMaterials == "wall", what .. ": the two views")
	end
	Cards(true)
	Look.Memory().from = "queue"
	ns.Set("cardChance", "blocks")
	ns.Set("cardMaterials", "wall")
	ns.Set("cardStyle", "bold")
	Flush()
	Kept("Bold")
	ns.Set("cardStyle", "standard")
	Flush()
	Kept("Standard")
	Cards(false)
	Cards(true)
	Kept("off and on")
	-- (A reload: a new table with the saved values, read as at the next login.)
	local function Copy(t)
		local out = {}
		for k, v in pairs(t) do out[k] = type(v) == "table" and Copy(v) or v end
		return out
	end
	local live = DaylightRecipesDB
	DaylightRecipesDB = Copy(live)
	local good, err = pcall(Kept, "a reload")
	DaylightRecipesDB = live
	if not good then error(err, 0) end
end)

-- FAULT: the columns end at the body whatever the bar; or the bar's error stops the page.
Case("S15.3 the Next Action bar's place: over the craft bar, under the columns, gone at height 0", function()
	local tall = 40
	ns.Cards = { Bar = function(frame, ctx, bold)
		ok(frame == Look.Bar() and ctx == parts.pageCtx and bold == false, "its frame, ctx and style")
		return tall
	end }
	Cards(true)
	local bar = Look.Bar()
	local function Foot(o) for _, p in ipairs(o.points) do if p[1] == "BOTTOMRIGHT" then return p[2] end end end
	ok(bar:IsVisible() and bar.h == 40, "40 tall")
	eq(Foot(bar), W.craftBar, "over the craft bar")
	ok(Foot(parts.side) == bar and Foot(W.list) == bar, "both columns end at it")
	tall = 0
	Window.Render()
	ok(not bar:IsShown() and Foot(parts.side) == W.craftBar, "height 0: gone, the columns end at the craft bar")
	ns.Cards.Bar = function() error("planted bar", 0) end
	Window.Render()
	local reported = ERRORS
	ERRORS = {}
	ok(#reported == 1 and reported[1]:find("planted bar", 1, true), "an error in it: reported")
	ok(not bar:IsShown() and W.list:IsVisible(), "no bar, the page drawn")
	ns.Cards = { Bar = function() return 40 end }
	Window.ShowAlt("Player-1", 171)
	ok(not bar:IsShown(), "an alt's page: no bar")
	Cards(false)
	ok(not bar:IsVisible(), "the look off: gone")
end)

-- ---- the repairs ---------------------------------------------------------------------------------
-- The dock with an Auction House window from l to r on the screen (Dock.lua's own SolveNeighbor: 8 between, 4 from the
-- screen's edge), while fn runs.
local function AtAuction(l, r, fn)
	local D, host = ns.Dock, {}
	D.HostOf = function(key) return key == "ah" and l and host or nil end
	D.RectOf = function(f) return f == host and { l = l, r = r, t = 900, b = 400 } or nil end
	D.SolveNeighbor = function(box, hostTop, w, _, screen)
		if box.r + 8 + w <= screen.w - 4 + 0.5 then return box.r + 8, hostTop, "right" end
		if box.l - 8 - w >= 4 - 0.5 then return box.l - 8 - w, hostTop, "left" end
		return nil
	end
	local good, err = pcall(fn)
	D.HostOf, D.RectOf, D.SolveNeighbor = nil, nil, nil
	if not good then error(err, 0) end
end

-- FAULT: want() asks Window Placement alone; the window's own 520 measured instead of 760; the scale left out; "no Auction
-- House measured yet" read as no room.
Case("R1.1 beside the Auction House: Card Look only where its 760 fit", function()
	ok(type(NEIGHBOR) == "table" and type(NEIGHBOR.want) == "function", "(the dock was handed a want())")
	AtAuction(600, 1400, function()                  -- (512 free at the right, 592 at the left)
		eq(NEIGHBOR.want(), true, "the window's own layout: as ever")
		Cards(true)
		eq(NEIGHBOR.want(), false, "760 on neither side")
		SETTINGS.winScale = 0.5
		Window.Rescale()
		eq(NEIGHBOR.want(), true, "380 at half the size: the right has room")
		SETTINGS.winScale = nil
		Window.Rescale()
		eq(NEIGHBOR.want(), false, "full size again")
		Cards(false)
		eq(NEIGHBOR.want(), true, "the look off: beside it again")
	end)
	Cards(true)
	AtAuction(16, 848, function() eq(NEIGHBOR.want(), true, "room at the right (1736 of 1920)") end)
	AtAuction(1100, 1900, function() eq(NEIGHBOR.want(), true, "room at the left alone") end)
	AtAuction(nil, nil, function() eq(NEIGHBOR.want(), true, "no Auction House open: no answer against it") end)
	eq(NEIGHBOR.want(), true, "an older dock without those functions: as before")
end)

-- FAULT: Place() for a window the dock still holds (it counts as snapped while it stands at home).
Case("R1.2 the look turned beside the Auction House: the dock lets the window go, then looks again", function()
	local D, log, snapped = ns.Dock, {}, true
	local was, look = D.NeighborSnapped, D.Look
	D.NeighborSnapped = function() return snapped end
	D.Unsnap = function(n)
		log[#log + 1] = n == NEIGHBOR and "let go" or "another"
		snapped = false
	end
	D.Look = function(key) log[#log + 1] = "look " .. tostring(key) end
	local good, err = pcall(function()
		Cards(true)
		eq(log[1], "let go", "first the dock's hold")
		eq(log[#log], "look ah", "then one look at the new size")
		log, snapped = {}, true
		Cards(false)
		ok(log[1] == "let go" and log[#log] == "look ah", "off: the same")
	end)
	D.NeighborSnapped, D.Look, D.Unsnap = was, look, nil
	if not good then error(err, 0) end
end)

-- FAULT: LayoutOff not called; or cardLook left on under it (New Layout on again later then brings the look back).
Case("R2.1 New Layout turned off by hand: Card Look off with it, nothing remembered", function()
	for _, before in ipairs({ false, true }) do
		local what = "New Layout " .. (before and "on" or "off") .. " before"
		SETTINGS.newLayout = before
		Cards(true)
		eq(Renders(function() ns.Set("newLayout", false) end), 1, what .. ": laid out once")
		Flush()
		eq(SETTINGS.cardLook, false, what .. ": the look off too")
		ok(SETTINGS.cardLookBefore ~= true, what .. ": nothing remembered")
		OutOfLook(what)
		ns.Set("newLayout", true)
		Flush()
		eq(P.Cards(), nil, what .. ": New Layout on again: without the look")
		eq(P.On(), true, what .. ": New Layout itself draws")
	end
end)

-- FAULT: LayoutOff before Hold (the look goes in the middle of the fight); or cardLookBefore left true after it.
Case("R2.2 the same in a fight: the look stays on screen until its end", function()
	local before = Still("before")
	Cards(true)
	SETTINGS.cardLookBefore = true
	PRINTED = {}
	FIGHT = true
	local on = Still("the look in the fight")
	eq(Renders(function() ns.Set("newLayout", false) end), 0, "nothing laid out in the fight")
	eq(#PRINTED, 1, "one chat line")
	ok(P.On() == true and P.Cards() == "standard", "both held")
	ns.Changed()
	Flush()
	Same(on, Picture(), "another draw in the fight")
	eq(Renders(FightEnds), 1, "the fight over: laid out once")
	ok(SETTINGS.cardLook == false and SETTINGS.cardLookBefore ~= true, "the look off, nothing remembered")
	eq(P.Holding(), false, "nothing held")
	Same(before, Picture(), "the window's own layout")
end)

-- FAULT: SavePlace in Rescale while the look is on (the spot of a 760 wide window, clamped, kept as the window's own).
Case("R3 Window Size changed in the look: the saved spot only read; a drag still saves", function()
	DB().spot = { 240, 900 }
	Cards(true)
	SETTINGS.winScale = 0.8
	Window.Rescale()
	ok(DB().spot[1] == 240 and DB().spot[2] == 900, "Window Size: the spot as it was")
	ok(math.abs(win.points[1][4] * win:GetScale() - 240) < 0.01, "the window at it")
	SETTINGS.winScale = 1.2
	Tell(nil)
	Window.Rescale()
	ok(DB().spot[1] == 240 and DB().spot[2] == 900, "and again")
	-- (Dragged by its header, 60 right and 25 down. For this drag the mock's window stands where its one point puts it, and the
	-- frames that watch it while the button is down get their OnUpdate. How it is dragged: test_window_drag.lua.)
	SETTINGS.winScale = nil
	Window.Rescale()
	local function At()
		local p = win.points[1]
		return p[4], p[5] + (p[3] == "TOPLEFT" and UIParent.h or 0)
	end
	rawset(win, "GetLeft", function() return (At()) end)
	rawset(win, "GetTop", function() return select(2, At()) end)
	local good, err = pcall(function()
		local start, stop = win:GetScript("OnDragStart"), win:GetScript("OnDragStop")
		ok(type(start) == "function" and type(stop) == "function", "(its header drags)")
		MOUSE_DOWN, CURSOR = true, { 500, 890 }
		start(win, "LeftButton")
		CURSOR = { 560, 865 }
		for i = 1, #ALL do
			local fn = ALL[i].scripts.OnUpdate
			if fn and ALL[i]:IsVisible() then fn(ALL[i], 0.05) end
		end
		MOUSE_DOWN = false
		stop(win, "LeftButton")
		Flush()
	end)
	MOUSE_DOWN, CURSOR = false, { 300, 900 }
	rawset(win, "GetLeft", nil)
	rawset(win, "GetTop", nil)
	if not good then error(err, 0) end
	eq(DB().spot[1], 300, "a drag: its new spot saved, from the left")
	eq(DB().spot[2], 875, "and from the bottom")
end)

-- FAULT: Pick asks for "expanded" alone; or the look compares the recipe and not the step.
Case("R6 another step of the same recipe picked: the details from their top", function()
	local plan = ROUTE.Get(197)
	local extra = PG.Plan().steps[2]
	extra.from, extra.to = 190, 200
	table.insert(plan.steps, 3, extra)
	local detail, tops = parts.detail, 0
	local good, err = pcall(function()
		Cards(true)
		Window.SetTab("route")
		Flush()
		ns.RoutePage.Pick(197, 8762, parts.pageCtx, 165)
		Flush()
		local real = detail.Top
		rawset(detail, "Top", function(...) tops = tops + 1 return real(...) end)
		ns.RoutePage.Pick(197, 8762, parts.pageCtx, 190)
		Flush()
		ok(tops > 0, "its later step: from the top")
		tops = 0
		Window.Render()
		eq(tops, 0, "drawn again without a pick: where the player had it")
	end)
	rawset(detail, "Top", nil)
	table.remove(plan.steps, 3)
	ns.RoutePage.Pick(197, 3839, nil, 150)
	if not good then error(err, 0) end
end)

-- FAULT: `W.tabKeys or` out of Look's tab row; or TabFor called without the keys.
Case("R7 the tabs asked for once a draw", function()
	Cards(true)
	local n, real = 0, State.Tabs
	State.Tabs = function(...) n = n + 1 return real(...) end
	local good, err = pcall(Window.Render)
	State.Tabs = real
	if not good then error(err, 0) end
	eq(n, 1, "State.Tabs in one draw of the look")
end)

-- FAULT: page.Columns called outside a pcall (one page's error takes the window down).
Case("R10 a page whose Columns fails: reported, the page drawn in the usual columns", function()
	ns.LookBook = { Tabs = { queue = true }, Columns = function() error("planted columns", 0) end,
		Draw = function(left, right)
			left:Line("the page")
			if right then right:Line("beside it") end
		end }
	Cards(true)
	ok(pcall(Window.SetTab, "queue"), "nothing thrown at the window")
	Flush()
	local reported = ERRORS
	ERRORS = {}
	ok(#reported > 0, "reported")
	for _, e in ipairs(reported) do ok(e:find("planted columns", 1, true), "nothing else: " .. e) end
	InLook("after it")
	ok(Said("the page") and Said("beside it"), "the page drawn")
	eq(parts.pageDoc.fixed, Look.LEFT, "the usual left column")
	eq(parts.detail.fixed, Look.RIGHT - 1, "and the right one")
	ns.LookBook = nil
	Window.SetTab("recipes")
end)

-- FAULT: PutBack leaves the details' width to a layout that no longer draws; or colBefore keeps the Blizzard Layout's width.
Case("R11 on from an alt's page in the Blizzard Layout, that layout off, then the look off: every width right at once", function()
	Blizzard(true)
	Window.ShowAlt("Player-1", 171)
	Flush()
	Cards(true)
	InLook("from the Blizzard Layout")
	Blizzard(false)
	InLook("that layout off")
	Cards(false)
	OutOfLook("off")
	ok(W.alt ~= nil and Window.Mode() ~= "layout", "still the alt's page, in the window's own layout")
	eq(parts.detail.fixed, State.DETAIL - 1, "the details' width")
	eq(parts.detail.scroll.w, State.DETAIL - 1, "and its scroll's")
	eq(W.col, State.W, "the column's")
	local before = Still("without a tab pressed")
	Window.SetTab("recipes")
	Window.ShowAlt("Player-1", 171)
	Flush()
	eq(Picture()["page widths"], before["page widths"], "the same widths once a tab was pressed")
end)

-- ---- the title bar, 760 wide -----------------------------------------------------------------------
-- FAULT: the chips' room taken from another width than the column's; a chip cut or laid over the next one; the open
-- profession behind "+N"; Camping dropped for want of room.
Case("S16 ten professions in the look's title bar: whole chips side by side, short of its buttons, the open one always there", function()
	-- (The game's GetProfessions answers seven at most, and the plugin reads seven; the three after them must do no harm.)
	local TEN = { { "Alchemy", 171 }, { "Herbalism", 182 }, { "Cooking", 185 }, { "First Aid", 129 }, { "Fishing", 356 }, { "Mining", 186 },
		{ "Tailoring", 197 }, { "Skinning", 393 }, { "Blacksmithing", 164 }, { "Leatherworking", 165 } }
	local was, info, icons = GetProfessions, GetProfessionInfo, true
	GetProfessions = function() return 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 end
	GetProfessionInfo = function(i)
		if icons then return TEN[i][1], 100 + i, 225, 300, 0, 0, TEN[i][2] end
		return TEN[i][1] .. " of the Northern Isles", nil, 225, 300, 0, 0, TEN[i][2]
	end
	local good, err = pcall(function()
		Cards(true)
		InLook("the look")
		local Chips = W.Chips
		local room = State.HeaderRoom(760, win.swapButton and 4 or 3) + 38 + 14 - Chips.LEFT
		-- The row as it is drawn: which professions, and each chip clear of the one before it and of the buttons.
		local function Row(what)
			Window.Render()
			Flush()
			local lines, open, stop, more = {}, nil, 0, false
			for i, c in ipairs(Chips.Shown()) do
				ok(c:IsVisible() and c.w > 0, what .. ": chip " .. i .. " shows")
				local x = c.points[1][4]
				ok(x >= stop, what .. ": chip " .. i .. " clear of the one before it")
				stop = x + c.w
				if c == W.chipMore then
					more = true
				elseif c.entry and c ~= W.chipPlus then
					lines[c.entry.key] = true
					ok(c.w >= c.want, what .. ": chip " .. i .. " as wide as it needs")
					if c.lit then open = c.entry.key end
				end
			end
			ok(stop <= room, what .. ": the row ends before the window's buttons (" .. stop .. " of " .. room .. ")")
			eq(open, 197, what .. ": the open profession is there and lit")
			ok(more, what .. ": the Professions page's chip too")
			return lines
		end
		local lines = Row("with icons")
		for i = 1, 7 do ok(lines[TEN[i][2]], "with icons: " .. TEN[i][1]) end
		ok(lines[W.CAMP], "with icons: Camping")
		ok(Chips.left == 0 and not W.chipPlus:IsShown(), "none behind +N")
		-- (No icon known: whole names, too long for one row.)
		icons = false
		Row("names alone")
		ok(Chips.left > 0 and W.chipPlus:IsVisible(), "names alone: the rest behind +N")
		eq(#W.chipPlus.left, Chips.left, "names alone: each of them listed there")
	end)
	GetProfessions, GetProfessionInfo = was, info
	if not good then error(err, 0) end
end)

-- ---- ruling B: rolled up by itself at the Auction House ----------------------------------------------------
-- The game's Auction House, 800 wide from 16, on a screen `width` wide, while fn(house) runs: house.Opens() and
-- house.Closes(), each with all that waits for it. The Recipes window stands at its own spot, over it.
local function AuctionHouse(width, fn)
	UIParent.w, UIParent.h = width, 768
	AtAuction(16, 816, function()
		local D, up = ns.Dock, false
		local hostOf, rectOf, hits = D.HostOf, D.RectOf, D.Hits
		D.HostOf = function(key) if up then return hostOf(key) end end
		D.RectOf = function(f)
			if f == win then return { l = 16, r = 16 + win.w * win:GetScale(), t = 900, b = 900 - win.h * win:GetScale() } end
			return rectOf(f)
		end
		D.Hits = function(a, b) return a.l < b.r - 0.5 and b.l < a.r - 0.5 and a.b < b.t - 0.5 and b.b < a.t - 0.5 end
		local house = {}
		function house.Opens()
			up = true
			Fire("AUCTION_HOUSE_SHOW")
			Flush()
		end
		function house.Closes()
			up = false
			Fire("AUCTION_HOUSE_CLOSED")
			Flush()
		end
		local good, err = pcall(fn, house)
		if up then house.Closes() end
		D.Hits = hits
		if not good then error(err, 0) end
	end)
end
local function Rolled(what)
	eq(Window.Mode(), "rolled", what .. ": rolled up to its bar")
	ok(win:IsShown() and W.craftBar:IsVisible(), what .. ": the bar on the screen")
end
local function RollButton()
	W.rollButton:Click()
	Flush()
end

-- FAULT: nothing hears the Auction House; or it hears it open and not close; or the roll-up is saved as the player's own choice.
Case("B1 1,365 wide: rolled up as the Auction House opens, unrolled as it closes, at every visit", function()
	Cards(true)
	AuctionHouse(1365, function(house)
		for visit = 1, 2 do
			local at = "visit " .. visit
			InLook(at .. ", before")
			house.Opens()
			Rolled(at)
			house.Closes()
			InLook(at .. ", after")
			ok(DB().rolled ~= true, at .. ": no roll-up of the player's own left behind")
		end
	end)
end)

-- FAULT: the close unrolls whatever is rolled up; a press of the button there not taken for the player's.
Case("B2 touched by the player: it stays as they left it when the Auction House closes", function()
	Cards(true)
	AuctionHouse(1365, function(house)
		house.Opens()
		Rolled("by itself")
		RollButton()
		InLook("unrolled there by the player")
		Fire("AUCTION_HOUSE_SHOW")
		Flush()
		InLook("the event once more, still at the same Auction House")
		RollButton()
		Rolled("rolled up again by the player")
		house.Closes()
		Rolled("the Auction House closed: the player's own choice")
		RollButton()
		InLook("unrolled by the player")
		RollButton()
		Rolled("rolled up before the visit")
		house.Opens()
		Rolled("there")
		house.Closes()
		Rolled("and after it, as it was before")
	end)
end)

-- FAULT: the room looked at whenever the window opens, not only as the Auction House does; the roll-up kept over a close.
Case("B3 opened at the Auction House: it stays as it was opened", function()
	Cards(true)
	AuctionHouse(1365, function(house)
		win:Hide()
		house.Opens()
		ok(not win:IsShown(), "closed as the Auction House opens: it stays closed")
		Window.SessionStarted()
		Flush()
		InLook("opened there")
		house.Closes()
		InLook("the Auction House closed")
		house.Opens()
		Rolled("open as the next visit starts")
		win:Hide()
		Window.SessionStarted()
		Flush()
		InLook("closed and opened again there")
	end)
end)

-- FAULT: rolled up at every Auction House, the room not asked; the room asked without the window's scale.
Case("B4 with room beside the Auction House nothing happens", function()
	Cards(true)
	AuctionHouse(1600, function(house)
		house.Opens()
		InLook("1,600 wide: there")
		house.Closes()
		InLook("1,600 wide: after")
	end)
	SETTINGS.winScale = 0.7
	Window.Rescale()
	AuctionHouse(1365, function(house)
		house.Opens()
		InLook("1,365 wide, Window Size at 70%")
		house.Closes()
		InLook("after")
	end)
end)

-- FAULT: `Hw.Cards()` out of the condition (the old window rolls up too).
Case("B5 the old window and New Layout never roll up by themselves, however narrow the screen", function()
	for _, layout in ipairs({ false, true }) do
		SETTINGS.newLayout = layout
		Tell("newLayout")
		Flush()
		local what = layout and "New Layout" or "the old window"
		local mode = Window.Mode()
		ok(mode ~= "rolled" and mode ~= "cards", "(" .. what .. " is up)")
		for _, width in ipairs({ 1365, 1100 }) do
			AuctionHouse(width, function(house)
				house.Opens()
				eq(Window.Mode(), mode, what .. ", " .. width .. " wide: there")
				house.Closes()
				eq(Window.Mode(), mode, what .. ", " .. width .. " wide: after")
			end)
		end
	end
end)

-- The pages with nothing to craft, so without a craft bar: { name, how it is opened }.
local function Barless(fn)
	local mode = S.mode
	local good, err = pcall(function()
		for _, page in ipairs({
			{ "the Gathering page", function() Window.ShowGather(W.GATHERING) end },
			{ "the Professions page", function() Window.ShowGather(W.PROFS) end },
			{ "no profession open", function()
				Window.SetTab("recipes")
				S.mode = nil
				Window.Render()
			end },
		}) do
			S.mode = mode
			page[2]()
			Flush()
			fn(page[1])
		end
	end)
	S.mode = mode
	if not good then error(err, 0) end
end
-- Rolled up with no craft bar: the header, and nothing under it.
local function HeaderAlone(what)
	eq(Window.Mode(), "rolled", what .. ": rolled up")
	ok(win:IsShown(), what .. ": the window is on the screen")
	ok(not W.craftBar:IsVisible(), what .. ": no craft bar")
	eq(win.h, State.HEADER, what .. ": as tall as its header")
	for name, o in pairs({ ["the recipes"] = W.list, ["the page"] = parts.pageDoc.scroll, ["the other page"] = parts.altDoc.scroll }) do
		ok(not o:IsVisible(), what .. ": " .. name .. " out of sight")
	end
end

-- FAULT: List.CanRoll asked before it rolls up by itself (these pages stay over the Auction House), or in W.Rolled; the craft bar's height kept under
-- the header; no Roll button on the header alone, so no way to unroll it; or the button there on these pages at any time.
Case("B6 a page with nothing to craft: the header alone at the Auction House, unrolled by its button or as that closes", function()
	Cards(true)
	Barless(function(page)
		AuctionHouse(1365, function(house)
			InLook(page .. ", before")
			ok(not W.rollButton:IsShown(), page .. ", before: no Roll button, as today")
			house.Opens()
			HeaderAlone(page .. ", there")
			house.Closes()
			InLook(page .. ", after")
			ok(not W.rollButton:IsShown(), page .. ", after: no Roll button")
			ok(DB().rolled ~= true, page .. ", after: no roll-up of the player's own left behind")
			house.Opens()
			HeaderAlone(page .. ", the next visit")
			ok(W.rollButton:IsVisible(), page .. ", the next visit: a button to unroll it")
			RollButton()
			InLook(page .. ", unrolled there by the player")
			ok(not W.rollButton:IsShown(), page .. ", unrolled: no Roll button, as today")
			house.Closes()
			InLook(page .. ", unrolled, the Auction House closed")
			ok(DB().rolled ~= true, page .. ", unrolled: nothing saved")
		end)
	end)
end)

-- FAULT: CanRoll taken out for the player's own roll-up too: a window rolled up on Recipes opens these pages as a header.
Case("B6b the player's own roll-up as today: not on a page with nothing to craft, kept, and back on Recipes", function()
	Cards(true)
	Barless(function(page)
		Window.SetRolled(true)
		Flush()
		InLook(page .. ", rolled up by the player")
		ok(not W.rollButton:IsShown(), page .. ": no Roll button")
		eq(DB().rolled, true, page .. ": the choice is kept")
		S.mode = "win"
		Window.SetTab("recipes")
		Window.Render()
		Flush()
		Rolled(page .. ", then Recipes")
		ok(W.rollButton:IsVisible(), page .. ", then Recipes: its button")
		RollButton()
		InLook(page .. ", then Recipes, unrolled")
		ok(W.rollButton:IsVisible(), page .. ", then Recipes, unrolled: its button still")
	end)
end)

-- (Last: Host answers as in Blizzard Style, as test_window_smoke.lua's own case; WindowBlizzard.lua then adds its art to the
-- window for good, out of sight in the other look.)
-- FAULT: the look's line left out of what the Blizzard Style hides; or hidden for good.
Case("R8 Blizzard Style: the look's own line under the tabs out of sight, back in the other look", function()
	Cards(true)
	local row = Look.Tabs()[1].parent
	local line
	for _, o in ipairs(ALL) do if o.kind == "Texture" and o.parent == row and o.h == 1 then line = o end end
	ok(line ~= nil, "(the line is there)")
	ok(line:IsVisible() and rawget(line, "alpha") ~= 0, "Daylight UI: it shows")
	local H, kept, on = ns.Host, {}, true
	local stand = { Blizzard = function() return on end, Retitle = function() end, Looked = function() end,
		Chrome = function(_, o)
			if o and o.close then o.close.__bzTitle = true end
			return true
		end,
		Dress = function() return true end, Tab = function() return on end, Inset = function() return nil end,
		ScrollArt = function() return false end, Atlas = function() return true end }
	for k, fn in pairs(stand) do
		kept[k] = H[k] or false
		H[k] = fn
	end
	local good, err = pcall(function()
		Window.Render()
		Flush()
		InLook("Blizzard Style")
		eq(line.alpha, 0, "Blizzard Style: out of sight, as the window's own")
		eq(W.tabUnder.alpha, 0, "(the window's own)")
		for _, b in ipairs(Look.Tabs()) do ok(b.w >= 72, b.key .. ": as wide as the game's two caps") end
	end)
	on = false
	pcall(Window.Render)
	Flush()
	local back = rawget(line, "alpha")
	for k, fn in pairs(kept) do H[k] = fn or nil end
	if not good then error(err, 0) end
	eq(back, 1, "the other look: back")
end)

return T.done()
