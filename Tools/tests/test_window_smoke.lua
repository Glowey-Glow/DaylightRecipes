-- The window itself, run end to end on stand-ins: the real Doc.lua, Pages.lua, Craft.lua,
-- Queue.lua, EnchantRow.lua, RoutePage.lua, WindowState.lua, WindowList.lua, WindowMenu.lua and
-- Window.lua, loaded in the .toc's order over a mock game. It proves the code runs through every
-- state and page (and the docked pane, Pane.lua) without a Lua error and that its own rules hold; it does not prove how the game
-- draws it (design/in-game-check.md, "Window").
-- What the mock enforces, so a pass means more than "it loads":
--   * THE SECURE STOP IS STRICT. A frame made from SecureActionButtonTemplate raises on SetPoint,
--     ClearAllPoints, SetSize, SetWidth, SetHeight, SetParent, SetFrameStrata, SetFrameLevel, Show,
--     Hide and SetShown while the fight flag is up, and on any parent or anchor that isn't UIParent
--     at any time. So "moved only out of a fight, never tied to the window" is checked on every call.
--   * NOTHING WRITES THE PANEL LAYOUT. SetUIPanelAttribute raises.
--   * No label is cut: every tab and every craft-bar button is at least as wide as its words.
--   * NO WIDGET METHOD ON A GUESS. A method that isn't on the list checked against the client's API
--     documentation raises (VERIFIED, below).
-- Self-contained (its own mock, not mocks.lua's): runs in Tools/tests/run.py and alone.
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

local checks = 0
local function ok(cond, what)
	checks = checks + 1
	if not cond then error("FAILED: " .. tostring(what), 2) end
end
local function eq(got, want, what)
	checks = checks + 1
	if got ~= want then error(("FAILED: %s (got %s, wanted %s)"):format(tostring(what), tostring(got), tostring(want)), 2) end
end

-- ---- the game ----------------------------------------------------------------------------------
local FIGHT = false
local NOW = 100
local ERRORS = {}
local timers, updaters = {}, {}
local MENU             -- the last API.Menu opened: { keys, values, onPick, catcher, box }
local TRUNC            -- a test's rule for which texts are cut (IMPL.IsTruncated)
local DROPDOWN         -- Daylight UI's shared dropdown, as it builds it (ns.API.Menu below)

geterrorhandler = function() return function(e) ERRORS[#ERRORS + 1] = tostring(e) end end
function InCombatLockdown() return FIGHT end
function GetTime() return NOW end
function time() return 1700000000 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function IsModifiedClick() return false end
function IsShiftKeyDown() return false end
function CursorHasItem() return false end
function ClearCursor() end
function GetCursorPosition() return 300, 900 end
function issecretvalue() return false end
function SetUIPanelAttribute() error("the game's panel layout was written to", 2) end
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
-- Every widget method the window calls on this run, each one checked by hand against the client's
-- own API documentation (wow-ui-source, branch "forever": Blizzard_APIDocumentationGenerated/
-- Simple*APIDocumentation.lua). A method not on this list raises: a new call is looked up there
-- first, then added here. (The tooltip's methods are the ones 2.5.2 already used. The Blizzard
-- Layout's: CreateMaskTexture and SetClampRectInsets, SimpleFrameAPIDocumentation.lua:113, 1193;
-- AddMaskTexture, SimpleTextureAPIDocumentation.lua:10. GetObjectType, the secure stand-in's page
-- rect: SimpleFrameScriptObjectAPIDocumentation.lua; GetName, the W11 cast notes, the same file:107. ClearFocus and
-- SetFocus, the Unlearn box's word: SimpleEditBoxAPIDocumentation.lua:20, 668.)
-- (SetMotionScriptsWhileDisabled, an off button's tooltip: SimpleButtonAPIDocumentation.lua:403.)
-- (UpdateScrollChildRect, a fold's press: SimpleScrollFrameAPIDocumentation.lua:115.)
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
CreateMaskTexture AddMaskTexture SetClampRectInsets GetClampRectInsets
GetObjectType GetName SetMouseClickEnabled IsMouseClickEnabled
ClearFocus SetFocus
SetMotionScriptsWhileDisabled
UpdateScrollChildRect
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
-- A frame starts one level over its parent and in its parent's strata; a strata set on it holds
-- for its children too, and a level set on it moves them with it (the client's rules: a child
-- frame's level is its parent's + 1, and SetFrameLevel carries the children along).
local function NewObj(kind, name, parent, template)
	local o = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, w = 0, h = 0,
		level = parent and (parent.level + 1) or 1, enabled = true, attrs = {} }, MT)
	if template == "SecureActionButtonTemplate" then
		o.secure = true
		if parent ~= rawget(_G, "UIParent") then error("the secure Stop must be UIParent's child") end
	end
	if name then _G[name] = o end
	ALL[#ALL + 1] = o
	return o
end
local function strip(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
function IMPL.GetObjectType(self) return self.kind end
function IMPL.IsObjectType(self, kind) return self.kind == kind end
function IMPL.GetParent(self) return self.parent end
function IMPL.SetParent(self, p)
	-- (A secure button of ours: UIParent's child, or out of a fight the child of the control it
	-- covers (WindowMenu.lua PlaceCaster, SecureOver.Place, 2026-12-10). Never re-parented in a
	-- fight, and the Stop never to anything but UIParent.)
	if rawget(self, "secure") and p ~= UIParent then
		if FIGHT then error("a secure button re-parented in a fight") end
		if self.name == "DaylightRecipesStop" then error("the secure Stop given a parent that isn't UIParent") end
	end
	rawset(self, "parent", p)
end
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
-- (A color painted, and the file of the code that painted it: the faint-ink case below.)
function IMPL.SetColorTexture(self, r, g, b, a)
	local src
	for level = 3, 8 do
		local info = debug.getinfo(level, "S")
		if not info then break end
		if not info.short_src:find("test_window_smoke", 1, true) then src = info.short_src break end
	end
	rawset(self, "rgba", { r, g, b, a })
	rawset(self, "rgbaFrom", src)
end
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
function IMPL.GetScale() return 1 end
function IMPL.GetEffectiveScale() return 1 end
-- Where a thing is: the secure Stop where its one anchor to the screen put it; anything else where
-- its window is (the test moves the window by setting its left and bottom).
function IMPL.GetLeft(self)
	if rawget(self, "secure") then return self.px end
	local o = self
	while o do
		-- (A number set by a test: a page's row has a "left" of its own, its left text.)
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
function IMPL.GetRight(self) return IMPL.GetLeft(self) + self.w end
function IMPL.GetRect(self) return IMPL.GetLeft(self), IMPL.GetBottom(self), self.w, self.h end
function IMPL.ClearAllPoints(self) rawset(self, "points", {}) end
function IMPL.SetPoint(self, point, rel, relPoint, x, y)
	local points = rawget(self, "points") or {}
	rawset(self, "points", points)
	points[#points + 1] = { point, rel, relPoint, x, y }
	if rawget(self, "secure") then
		-- (To UIParent, or out of a fight to its own parent, the control it covers: 2026-12-10.
		-- px / py stay screen coordinates.)
		if rel == UIParent then
			rawset(self, "px", x)
			rawset(self, "py", y)
		elseif rel == rawget(self, "parent") and not FIGHT and self.name ~= "DaylightRecipesStop" then
			rawset(self, "px", (rel:GetLeft() or 0) + (x or 0))
			rawset(self, "py", (rel:GetBottom() or 0) + (y or 0))
		else
			error("a secure button anchored to something other than UIParent or its parent out of a fight")
		end
	end
	if rel == rawget(_G, "DaylightRecipesStop") and rel ~= nil and self ~= rel.face then
		error("something other than its own face is anchored to the secure Stop")
	end
end
function IMPL.SetAllPoints(self, rel)
	if rawget(self, "secure") then error("the secure Stop given all points of another frame") end
	if rel then
		rawset(self, "w", rel.w)
		rawset(self, "h", rel.h)
	end
end
function IMPL.SetSize(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end
function IMPL.SetWidth(self, w) rawset(self, "w", w) end
function IMPL.SetHeight(self, h) rawset(self, "h", h) end
-- (A frame given no width of its own is laid out by its anchors, which this mock doesn't work
-- out: it is as wide as what holds it, as the window's pages are as wide as its column.)
function IMPL.GetWidth(self)
	if self.w == 0 and self.parent and self.parent ~= UIParent and (self.kind == "Frame" or self.kind == "ScrollFrame") then
		return self.parent:GetWidth()
	end
	return self.w
end
function IMPL.GetHeight(self) return self.h end
function IMPL.GetSize(self) return self.w, self.h end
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
function IMPL.SetClipsChildren(self, on) rawset(self, "clips", on and true or false) end
function IMPL.SetScript(self, name, fn)
	self.scripts[name] = fn
	if name == "OnUpdate" then updaters[self] = fn end
end
function IMPL.GetScript(self, name) return self.scripts[name] end
function IMPL.HookScript(self, name, fn)
	local old = self.scripts[name]
	self.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function IMPL.SetAttribute(self, k, v) self.attrs[k] = v end
function IMPL.GetAttribute(self, k) return self.attrs[k] end
function IMPL.SetEnabled(self, on) rawset(self, "enabled", on and true or false) end
function IMPL.IsEnabled(self) return self.enabled end
-- (Clicks on or off, motion kept: SimpleScriptRegionAPIDocumentation.lua SetMouseClickEnabled. W11)
function IMPL.SetMouseClickEnabled(self, on) rawset(self, "clickOff", on == false or nil) end
function IMPL.IsMouseClickEnabled(self) return not rawget(self, "clickOff") end
function IMPL.Click(self)
	if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
end
function IMPL.SetText(self, text) rawset(self, "textValue", text) end
function IMPL.GetText(self) return self.textValue end
-- Six units a letter; a string with a width wraps to as many lines as it needs.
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
-- (A text is cut when the test says so: TRUNC(fontString), for a name in a wide font.)
function IMPL.IsTruncated(self) return TRUNC ~= nil and TRUNC(self) or false end
function IMPL.GetFont() return "font", 12, "" end
function IMPL.CreateTexture(self) return NewObj("Texture", nil, self) end
function IMPL.CreateFontString(self) return NewObj("FontString", nil, self) end
function IMPL.CreateMaskTexture(self) return NewObj("MaskTexture", nil, self) end
function IMPL.SetTexCoord(self, ...) rawset(self, "texCoord", { ... }) end
function IMPL.SetClampRectInsets(self, l, r, t, b) rawset(self, "clampInsets", { l, r, t, b }) end
-- (SimpleFrameAPIDocumentation.lua:337: the header drag keeps the window and these on the screen.)
function IMPL.GetClampRectInsets(self)
	local i = rawget(self, "clampInsets") or { 0, 0, 0, 0 }
	return i[1], i[2], i[3], i[4]
end
-- (Neither is called on the Recipes window any more: test_window_drag.lua has why.)
function IMPL.StartMoving(self) if self == rawget(_G, "DaylightRecipesWindow") then error("StartMoving on the Recipes window", 0) end end
function IMPL.StopMovingOrSizing(self) if self == rawget(_G, "DaylightRecipesWindow") then error("StopMovingOrSizing on the Recipes window", 0) end end
function IMPL.GetVerticalScrollRange() return 0 end
function IMPL.GetVerticalScroll() return 0 end
function IMPL.SetScrollChild(self, child) rawset(self, "child", child) end
function IMPL.NumLines() return 0 end
function IMPL.IsOwned() return false end
function IMPL.GetChildren() return end
local EVENTS = {}
function IMPL.RegisterEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
function IMPL.RegisterUnitEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
function IMPL.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
-- (The mouse's left button held: IsMouseButtonDown, InputDocumentation. A test lets it go.)
local MOUSE_DOWN = true
function IsMouseButtonDown() return MOUSE_DOWN end
local function Fire(event, ...)
	local list = {}
	for frame in pairs(EVENTS[event] or {}) do list[#list + 1] = frame end
	for _, frame in ipairs(list) do
		local fn = frame.scripts.OnEvent
		if fn then fn(frame, event, ...) end
	end
end
function IMPL.GetNumPoints() return 0 end

UIParent = NewObj("Frame", "UIParent")
UIParent.w, UIParent.h = 1920, 1080
GameTooltip = NewObj("GameTooltip", "GameTooltip")
function CreateFrame(kind, name, parent, template) return NewObj(kind, name, parent, template) end
local function Tick(dt)
	NOW = NOW + (dt or 0.05)
	local list = {}
	for frame, fn in pairs(updaters) do list[#list + 1] = { frame, fn } end
	for _, e in ipairs(list) do
		local frame, fn = e[1], e[2]
		if frame.scripts.OnUpdate == fn and frame:IsVisible() then fn(frame, dt or 0.05) end
	end
end

-- ---- the trade skill ---------------------------------------------------------------------------
local RECIPES = {
	{ id = 3839, name = "Bolt of Silk Cloth", cat = 1, rd = 3, can = 12 },
	{ id = 8762, name = "Silk Headband", cat = 2, rd = 0, can = 4 },
	{ id = 8772, name = "Crimson Silk Belt", cat = 3, rd = 1, can = 0 },
	{ id = 13503, name = "Enchant Weapon - Lesser Striking With a Very Long Name Indeed", cat = 3, rd = 2, can = 2, enchant = true },
}
local byID = {}
for _, r in ipairs(RECIPES) do byID[r.id] = r end
local CRAFTED = {}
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
	CraftRecipe = function(id, n) CRAFTED[#CRAFTED + 1] = { id, n } end,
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
-- (Who plays: the Professions page's Character picker and Poisons card, UnitDocumentation.lua.)
local CLASS = "MAGE"
function UnitName() return "Glowey" end
function UnitClass() return "Class", CLASS end
function UnitCastingInfo() return "x", "x", 1, NOW * 1000, (NOW + 3) * 1000 end

-- ---- the plugin's other parts, stood in for ----------------------------------------------------
local ns = { ok = true }
local SETTINGS = { useAH = true, marks = true, paneWidth = 300 }
ns.L = setmetatable({}, { __index = function(_, key) return key end })
ns.Plural = function(n, one, many) return n == 1 and one or many end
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
-- (DataLink.lua's: whether Glowey's Recipes: Data is there. A case below turns it off.)
local NODATA = false
ns.DATA_TITLE = "Glowey's Recipes: Data"
ns.HasData = function() return not NODATA end
ns.ReadProfession = function() return true end
ns.Ask = function(name, ...) return C_TradeSkillUI[name] and C_TradeSkillUI[name](...) end
ns.me = { On = function() end, AttachCraftPane = function() return NewObj("Frame", nil, UIParent) end }
ns.Changed = function()
	if ns.Window then ns.Window.Render() end
end
local function Button(parent, text)
	local b = NewObj("Button", nil, parent)
	b.text = NewObj("FontString", nil, b)
	b.text:SetText(text or "")
	b.h = 24
	function b.FitWidth(min) b.w = math.max(min or 64, 6 * #strip(b.text.textValue) + 24) end
	function b.SetOff(on)
		b.off = on and true or nil
	end
	function b.SetActive(on) b.active = on end
	function b.Hover() end
	b.FitWidth(64)
	return b
end
local VALUE_INK = { 0.9, 0.91, 0.92 }
ns.API = {
	Accent = function() return 1, 0.8, 0.2 end,
	-- (Every ink a shade off white: a white the window still paints is a literal, not an ink. The faint-ink
	-- case below.)
	Colors = function() return setmetatable({}, { __index = function(_, k) return k == "VALUE" and VALUE_INK or { 0.8, 0.81, 0.82 } end }) end,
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
	-- Daylight UI's dropdown, as it builds it (DaylightUI/Options/Widgets.lua:2656-2666): one
	-- catcher over the screen, UIParent's child in FULLSCREEN_DIALOG, its list 5 levels over it.
	Menu = function(_, keys, values, _, onPick)
		if not DROPDOWN then
			local catcher = NewObj("Button", nil, UIParent)
			catcher:SetFrameStrata("FULLSCREEN_DIALOG")
			local box = NewObj("Frame", nil, catcher)
			box:SetFrameLevel(catcher:GetFrameLevel() + 5)
			DROPDOWN = { catcher = catcher, box = box }
		end
		DROPDOWN.catcher:Show()
		MENU = { keys = keys, values = values, onPick = onPick, catcher = DROPDOWN.catcher, box = DROPDOWN.box }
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
-- Host.lua's ns.Host, the parts the plugin's files call (Host.lua itself runs in the standalone
-- harness, E:\\daylight\\standalone-harness): each drawn once, plainly, from ns.API. No Window,
-- Spot or Scaled, so the window takes its own way here (Window.lua's Hw).
local TINTS = setmetatable({}, { __mode = "k" })   -- texture -> what Host.Tint was asked for
local function HostColor(role)
	if role == "pop" then return ns.API.Accent() end
	local c = ns.API.Colors()[role or "TEXT"]
	return c[1], c[2], c[3]
end
local function HostTipLines(owner, fn, anchor)
	if not GameTooltip then return end
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
	local t = {}
	function t.Line(text, role, wrap)
		local r, g, b = HostColor(role)
		GameTooltip:AddLine(tostring(text or ""), r, g, b, wrap and true or false)
	end
	function t.Double(l, r) GameTooltip:AddDoubleLine(tostring(l or ""), tostring(r or "")) end
	function t.Blank() GameTooltip:AddLine(" ") end
	fn(t)
	GameTooltip:Show()
end
ns.Host = {
	Ink = function(fs, role, a) local r, g, b = HostColor(role) fs:SetTextColor(r, g, b, a or 1) end,
	Tint = function(tex, role, a, vertex)
		TINTS[tex] = { role = role, alpha = a, vertex = vertex }
		local r, g, b = HostColor(role)
		if vertex then tex:SetVertexColor(r, g, b, a or 1) else tex:SetColorTexture(r, g, b, a or 1) end
	end,
	Untrack = function() end,
	Skin = function(frame, opts) return ns.API.Skin(frame, opts) end,
	-- (GloweyLib Host.FoldTab / FoldFit / FoldLit, MINOR 19: the real ones are tested on Daylight UI's
	-- real code, GloweyGear Tools/tests/dui/test_foldtab_dui.lua; here a plain tab, and the border
	-- FoldFit tucks it under is FOLD_SEAM, the test's to set.)
	FoldTab = function(parent, name)
		local t = CreateFrame("Button", name, parent)
		t:SetSize(14, 34)
		t.__fold = { seam = 0 }
		return t
	end,
	FoldFit = function(t, edge, side, open)
		local seam = FOLD_SEAM or 0
		t.__fold = { seam = seam, edge = edge, side = side, open = open, lit = t.__fold and t.__fold.lit }
		t:SetSize(14 + seam, 34)
		return seam
	end,
	FoldLit = function(t, on) t.__fold.lit = on and true or nil end,
	OnStyle = function() end,
	Color = HostColor,
	TipLines = HostTipLines,
	Tip = function(owner, title, text, hint, anchor)
		HostTipLines(owner, function(t)
			if title then t.Line(title, "TITLE") end
			if text then t.Line(text, "TEXT", true) end
			if hint then t.Line(hint, "pop", true) end
		end, anchor)
	end,
}
-- (Host.Moved: Daylight UI's window room told of a new size or spot, W6. Counted.)
local MOVED = 0
ns.Host.Moved = function() MOVED = MOVED + 1 end
-- GloweyLib's Dock, as much as the window gives it and asks of it (W2, W3, W5): the neighbor's
-- spec kept, its runs and looks counted, and whether it stands snapped beside the AH set by a test.
local DOCK = { runs = 0, looks = 0, snapped = false }
ns.Dock = {
	Neighbor = function(_, spec) DOCK.spec = spec return spec end,
	Run = function() DOCK.runs = DOCK.runs + 1 end,
	Look = function() DOCK.looks = DOCK.looks + 1 end,
	NeighborSnapped = function() return DOCK.snapped end,
	NeighborDragged = function() DOCK.snapped = false end,
}
local padSkipped = {}
ns.Pad = {
	On = function() return true end,
	Follow = function(frame, close) frame.padClose = close end,
	Popup = function(frame, close) frame.padClose = close end,
	Settle = function() end, Front = function() end, KeepOff = function() end, Remember = function() end,
	Skip = function(frame) padSkipped[frame] = true end,
	Edge = function() end,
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
	-- (Calc.Verdict: 1720c clears the floors here, so the recipe page and the summary call it profit.)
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
	-- (As Where.lua: the list by To Learn's filters, one recipe's own entry past them. The filters hide both here.)
	Missing = function() return (SETTINGS.soldHere or SETTINGS.learnableOnly) and {} or MISSING end,
	MissingOne = function(spell) for _, e in ipairs(MISSING) do if e.spell == spell then return e end end end,
	Rep = function() return nil end,
	StandingName = function() return "Honored" end,
	Npc = function() return nil end,
	Go = function() end,
	ForgetKnown = function() end,
	KnownSet = function() return {} end,
	-- (Ranks.lua's record for an Artisan rank: a quest, its giver, what to bring.)
	RankInfo = function(_, cap) if cap == 300 then return { how = "quest", at = 200, level = 35, quest = 6610, questName = "Clamlette Surprise", who = { name = "Dirge Quikcleave", place = { zone = "Tanaris", mapID = 1446, x = 52.6, y = 28.1 } }, bring = { { 12207, 12 } } } end end,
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
	List = function() return { { spells = { 3839 }, names = { "Mooncloth" }, icon = 1, readyAt = 0, line = 197 },
		{ spells = { 8762 }, names = { "Transmute" }, icon = 1, readyAt = time() + 4000, line = 171 } } end,
	Left = function() return "1h 6m" end,
	Short = function() return "2h" end,
	Sane = function(s) return type(s) == "number" and s > 0 and s or nil end,
}
ns.Camping = { 1 }
ns.Camp = { Has = function() return true end, Section = function(d) d:Line("camping items", "small") end,
	Page = function(d) d:Line("camping page", "small") end }
local TAKE = { ours = true, closed = 0 }
ns.Take = { OursNow = function() return TAKE.ours end, Close = function() TAKE.closed = TAKE.closed + 1 end }
ns.Swap = { OnWindow = function(win)
	local b = NewObj("Button", nil, win)
	b.w, b.h = 20, 20
	return b
end }
ns.Guide = { Offer = function() end }
ns.Shop = { Refresh = function() end, Confirm = function(_, _, _, yes) ns.Shop.asked = yes end }
ns.Prices = { Mogul = function() return true end }
C_AddOns = { IsAddOnLoaded = function(name) return rawget(_G, "ProfLost") ~= nil and name == "ProfessionallyLost" end,
	-- (The source folder's .toc: the packager's token, so the W11 cast notes are kept.)
	GetAddOnMetadata = function(name, field) if name == "DaylightRecipes" and field == "Version" then return "@project-version@" end end }
DaylightUI = { Set = function(_, _, path, value) SETTINGS[path] = value end }

-- ---- the plugin's own files, in the .toc's order -----------------------------------------------
local function Load(file)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
Load("Modules/TourSample.lua")
Load("Ranks.lua")
Load("Queue.lua")
Load("SecureOver.lua")
Load("Doc.lua")
Load("Pages.lua")
-- (The route tab's page, on a fixture plan in RoutePlan.lua's shape: mocks_page.lua.)
local PG = dofile(ROOT .. "/Tools/tests/mocks_page.lua")
local ROUTE = PG.Route(ns, { [197] = PG.Plan() })
ROUTE.QueueStep = function(line)
	local st = ROUTE.Step(line)
	ns.Queue.Add(st.spell, st.crafts, { route = { line = line, to = st.to } })
	return st.crafts
end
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
Load("API.lua")
-- (Blizzard Style: answers at once here, the mock Host having no Blizzard calls.)
Load("WindowBlizzard.lua")
-- (The Blizzard Layout: inert while its setting is off, as it is until its own case below.)
Load("WindowLayout.lua")

local Window, Craft, State, W, Menu = ns.Window, ns.Craft, ns.WinState, ns.Win, ns.WinMenu
local S = ns.state

-- No label cut: each tab and each craft-bar button that shows is as wide as its words (and a bit).
local function NoLabelCut(what)
	local parts = Window.TourParts()
	local right = 0
	for _, b in ipairs(parts.tabs) do
		ok(b.w >= 6 * #strip(b.text.textValue) + 2 * State.TAB_MIN_PAD, what .. ": tab '" .. tostring(b.text.textValue) .. "' holds its label")
		right = math.max(right, b.w)
	end
	local cb = W.craftBar
	if cb and cb:IsVisible() then
		for _, key in ipairs({ "make", "max", "queue", "stop" }) do
			local b = cb[key]
			if b:IsShown() then
				ok(b.w >= 6 * #strip(b.text.textValue) + 12, what .. ": button '" .. tostring(b.text.textValue) .. "' holds its label")
			end
		end
	end
	ok(W.col >= State.W, what .. ": the column is at least 420")
end
local function SizeIs(w, h, what)
	local win = W.win
	ok(win.w == w and win.h == h, ("%s: the window is %s x %s (wanted %s x %s)"):format(what, tostring(win.w), tostring(win.h), w, h))
end

-- The mouse over everything that shows, and off again: every hover, tooltip and wheel script runs.
local function Hover(what)
	local n = 0
	local list = {}
	for _, o in ipairs(ALL) do list[#list + 1] = o end
	for _, o in ipairs(list) do
		if o ~= GameTooltip and o:IsVisible() then
			local enter, leave, wheel = o.scripts.OnEnter, o.scripts.OnLeave, o.scripts.OnMouseWheel
			if enter then enter(o) n = n + 1 end
			if leave then leave(o) end
			if wheel then wheel(o, -1) wheel(o, 1) end
		end
	end
	Flush()
	ok(n > 0, what .. ": something to hover")
end
-- A row of a page (a doc's) by its left text.
local function DocRow(text)
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "left") and o:IsVisible() and strip(o.left.textValue) == text then return o end
	end
end

-- ---- a profession opens: compact, the first recipe picked ----------------------------------------
Window.SessionStarted()
Flush()
local win = W.win
win.left, win.bottom = 16, 404
ok(Window.Shown(), "opening a profession opens the window by itself")
eq(Window.Mode(), "compact", "a first open is compact")
SizeIs(420, 560, "compact")
eq(S.recipe, 3839, "the first recipe is picked")
ok(W.list:IsVisible() and W.summary:IsVisible() and W.craftBar:IsVisible(), "list, summary line and craft bar show")
ok(not W.side:IsVisible(), "the detail column is shut")
eq(W.craftBar.max.text.textValue, "Max 12", "Create All is Max, with how many")
NoLabelCut("compact")
eq(DaylightRecipesDB.win.v, State.VERSION, "the saved state is this layout's")
Hover("compact")

-- Max puts all you can make in the count; Create makes that many.
W.craftBar.max:Click()
eq(W.craftBar.count.textValue, "12", "Max fills the count")
Window.Select(8762)
Flush()
eq(S.recipe, 8762, "a recipe picked from a list row")
ok(strip(W.summary.name.textValue) == "Silk Headband", "the summary line names it")
ok(tostring(W.summary.sub.textValue):find("Materials per Craft: 4380c", 1, true) and tostring(W.summary.sub.textValue):find("Sells for 6100c per Craft (Estimate)", 1, true),
	"and says what one craft costs and, as it clears the profit floors, what it sells for: an Auction House price, an estimate")

-- ---- details: slide out, remembered per tab ------------------------------------------------------
Window.ToggleDetails()
for _ = 1, 10 do Tick(0.05) end
Flush()
eq(Window.Mode(), "expanded", "Details opens the detail column")
SizeIs(780, 560, "expanded")
ok(W.side:IsVisible(), "the detail column shows")
eq(DaylightRecipesDB.win.details.recipes, true, "remembered for the Recipes tab")
NoLabelCut("expanded")
Hover("expanded")
ok(DocRow("Chance of Skill Up"), "the detail column has the recipe's skill-up chance")
Window.SetTab("queue")
Flush()
eq(Window.Mode(), "compact", "the Queue tab has its own answer: shut")
SizeIs(420, 560, "the queue, compact")
Hover("the queue")
Window.SetTab("queue")
Flush()
Hover("the queue")
Window.SetTab("missing")
Flush()
Hover("missing")
eq(DaylightRecipesDB.win.tab, "missing", "the last tab is remembered")
-- The tab row: Recipes, Queue and Route, side by side (no gap where the Leveling Guide's and
-- Materials' tabs were, nor Missing's: the Recipes tab's To Learn view since 2026-12-16, lit as Recipes).
do
	local keys, prev = {}, nil
	for _, b in ipairs(W.tabButtons) do
		if b:IsShown() then
			keys[#keys + 1] = b.key
			local at = b.points[1]
			if prev then eq(at[4], prev.points[1][4] + prev.w + State.TAB_GAP, "tab " .. b.key .. " right after the one before") end
			prev = b
		end
	end
	eq(table.concat(keys, ","), "recipes,queue,route", "the page tabs")
	eq(W.tab, "missing", "on the To Learn view")
	local lit
	for _, b in ipairs(W.tabButtons) do if b:IsShown() and b.line:IsShown() then lit = b.key end end
	eq(lit, "recipes", "the Recipes tab is lit for it")
	ok(W.learn:IsVisible(), "the To Learn switch shows")
	eq(strip(W.learn.text.textValue), "To Learn", "its words")
	ok(W.learn.line:IsShown(), "lit on the To Learn view")
	ok(W.learn:GetWidth() >= W.learn.text:GetStringWidth(), "never cut")
	W.learn:Click()
	Flush()
	eq(W.tab, "recipes", "a press: the Learned recipes")
	ok(W.learn:IsVisible() and not W.learn.line:IsShown(), "the switch stays, unlit")
	ok(W.search:IsVisible(), "the recipe list's search")
	W.learn:Click()
	Flush()
	eq(W.tab, "missing", "a press again: To Learn")
	eq(DaylightRecipesDB.win.tab, "missing", "remembered as before (a saved Missing tab is this view)")
end

-- Missing, compact: a pick opens its sources under its row, as before.
local vest = DocRow("Crimson Silk Vest")
ok(vest and vest.onClick, "a missing recipe's row")
vest.onClick("LeftButton", vest)
Flush()
ok(DocRow("Tepa"), "compact: its sources open under it")
DocRow("Crimson Silk Vest").onClick("LeftButton")
Flush()
ok(not DocRow("Tepa"), "and close again")
-- Missing with the details open: a pick shows its sources there, and the list stays whole.
Window.SetDetails(true)
for _ = 1, 10 do Tick(0.05) end
Flush()
eq(Window.Mode(), "expanded", "details on Missing")
DocRow("Crimson Silk Vest").onClick("LeftButton")
Flush()
local tepa = DocRow("Tepa")
ok(tepa and tepa.parent.parent.parent == W.side, "expanded: its sources show in the detail column")
Hover("missing, expanded")
Window.SetTab("recipes")
Flush()
eq(Window.Mode(), "expanded", "back on Recipes the details are as they were left")
-- B on a controller closes one level at a time.
win.padClose()
for _ = 1, 10 do Tick(0.05) end
Flush()
ok(Window.Shown() and Window.Mode() == "compact", "B closes the details first")
eq(DaylightRecipesDB.win.details.recipes, false, "and that is remembered")

-- ---- the professions menu --------------------------------------------------------------------------
Menu.Open(true, W.nameButton)
ok(Menu.Shown(), "the profession's name opens the menu")
ok(W.menu.w >= 210 and W.menu.w <= W.col - 4, "the menu is 210 at least and inside the column")
ok(W.menu.h <= win.h - State.HEADER, "and inside the window's height")
Hover("the menu")
ok(Menu.Shown(), "hovering changes nothing")
W.menu.padClose()
ok(not Menu.Shown() and Window.Shown(), "B closes the menu, not the window")
Window.ShowAlt("Player-1", 171)
Flush()
ok(Window.Shown() and #Window.TourParts().tabs == 0, "an alt's recipes: no tabs")
eq(Window.Mode(), "compact", "and no detail column")
-- (The header on an alt's page: its profession's icon, not an empty space before the name; not your
-- cooldown's dot; the menu's chevron our smooth image, not three stacked bars.)
do
	Window.ShowAlt("Player-1", 171)
	Flush()
	ok(W.headIcon:IsShown() and rawget(W.headIcon, "texture") == 136240, "an alt's page shows its profession's icon")
	ok(not W.headDot:IsShown(), "and not your cooldown's dot")
	local chev = W.nameButton.chevron
	ok(chev.tex and rawget(chev.tex, "texture") == ns.Doc.CHEVRON and chev.bars == nil, "the name's chevron is the image")
end
Hover("an alt's recipes")
Window.ShowGather(182)
Flush()
Hover("a gathering profession")
Window.ShowGather(W.CAMP)
Flush()
Hover("camping")
-- The Gathering page (GatherPage.lua) on a small world: its entry beside Camping, its page and a
-- gathering profession's page with the zones, drawn and hovered.
do
	local was = { Gathering = ns.Gathering, C_Map = rawget(_G, "C_Map") }
	ns.GatherLoot = { g1 = { 2449, 100, 1 } }
	ns.GatherNodes = { [10] = { 1, "g1", 182, "Earthroot" } }
	ns.GatherMobs = {}
	ns.GatherZones = { [100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 8, "!!!!#" } } } }
	C_Map = { GetMapInfo = function(z) return z == 100 and { name = "Littlewood" } or nil end,
		GetBestMapForUnit = function() return 100 end }
	Load("Zone.lua")
	Load("Gathering.lua")
	Menu.Fresh()
	local entry
	for _, e in ipairs(Menu.Entries()) do if e.gathering then entry = e end end
	ok(entry ~= nil, "a Gathering entry beside Camping")
	-- (The tour's Professions card says "Camping last".)
	local all = Menu.Entries()
	ok(all[#all].camp == true and all[#all - 1] == entry, "Camping is last, Gathering right before it")
	eq(W.Chips.Abbr(entry), nil, "its chip: no abbreviation (its icon)")
	entry.onClick()
	Flush()
	eq(W.gather, W.GATHERING, "its press shows the Gathering page")
	ok(DocRow("Herbalism") ~= nil, "a row for your Herbalism")
	local herbRow = DocRow("Herbalism")
	-- (Where to level it is Gathering.lua's stretches (Team D's, Professionally Lost's guide since
	-- the merge); this one-zone world is too small for them, so the row says either.)
	local where = herbRow and strip(herbRow.sub.textValue)
	ok(where == "Level It in Littlewood" or where == "No known zone gives points at your skill now.", "where to level it, from the zones: " .. tostring(where))
	Hover("the Gathering page")
	-- (One section a gathering profession, on the real Doc (owner 2026-12-10): its heading is its row,
	-- skill / cap on the right; the one still leveling first open, with only its own materials under
	-- it; Fishing folded. A press folds it, its count after the sub; a right-click (Y) its own page.)
	eq(herbRow and strip(herbRow.right.textValue), "96 / 150", "the heading: skill / cap on its right")
	eq(herbRow and herbRow.hover and herbRow.hover.text, "Hide", "Herbalism, still leveling and first: open (Hide)")
	local fishRow = DocRow("Fishing")
	ok(fishRow ~= nil, "a heading for Fishing")
	eq(fishRow and fishRow.hover and fishRow.hover.text, "Show", "Fishing: folded to start (Show)")
	local herbY, fishY = herbRow and herbRow.points[#herbRow.points][5], fishRow and fishRow.points[#fishRow.points][5]
	ok(herbY and fishY and herbY > fishY, "Herbalism above Fishing, the game's order")
	local zoneLine
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and strip(o.textValue or "") == "Littlewood" then zoneLine = o end
	end
	ok(zoneLine ~= nil, "under Herbalism: the zone it gathers in now")
	ok(DocRow("Plan Another Zone") == nil, "no Plan Another Zone heading: one zone picker for every section")
	herbRow.scripts.OnClick(herbRow, "LeftButton")
	Flush()
	herbRow = DocRow("Herbalism")
	eq(W.gather, W.GATHERING, "a press folds it: the page stays")
	eq(herbRow and herbRow.hover and herbRow.hover.text, "Show", "pressed: folded (Show)")
	local folded = herbRow and strip(herbRow.sub.textValue) or ""
	ok(folded:find("1 Item", 1, true) ~= nil, "folded: its count after the sub: " .. folded)
	herbRow.scripts.OnClick(herbRow, "LeftButton")
	Flush()
	DocRow("Herbalism").scripts.OnClick(DocRow("Herbalism"), "RightButton")
	Flush()
	eq(W.gather, W.GATHERING, "a right-click: no other page (one Gathering page since 2026-12-16)")
	-- (Routes redesign 9b: Herbalism's own page is the Gathering page, opened on Herbalism's section,
	-- with what its page had: Leveling (folded) under its heading, skill / cap on the right.)
	Window.ShowGather(182)
	Flush()
	eq(W.gather, 182, "Herbalism's page")
	local head = DocRow("Herbalism")
	ok(head ~= nil, "its section's heading")
	eq(head and strip(head.right.textValue), "96 / 150", "skill / cap on its right")
	eq(head and head.hover and head.hover.text, "Hide", "its section open")
	ok(DocRow("Fishing") ~= nil, "the other professions' sections too: one page")
	ok(DocRow("Plan Another Zone") == nil, "one zone picker, no Plan Another Zone heading")
	local level = DocRow("Leveling")
	ok(level ~= nil, "Leveling: a heading in its section")
	eq(level and strip(level.right.textValue), "Show", "folded to start")
	level.scripts.OnClick(level, "LeftButton")
	Flush()
	eq(DocRow("Leveling") and strip(DocRow("Leveling").right.textValue), "Hide", "pressed: open")
	DocRow("Leveling").scripts.OnClick(DocRow("Leveling"), "LeftButton")
	Flush()
	Hover("a gathering profession with its zones")

	-- The Blacklist (Ignore.lua), on the real Doc: the options' Farming Blacklist opens the Gathering
	-- page with it open; a material's row Shift-clicked goes on it; a press on its Remove row takes it off.
	do
		local slots, wasSlot, wasShift, wasItems = {}, rawget(ns.Store, "Slot"), IsShiftKeyDown, rawget(ns, "GatherItems")
		ns.Store.Slot = function(k) slots[k] = slots[k] or {} return slots[k] end
		ns.GatherItems = { [2449] = true }
		Load("Ignore.lua")
		ns.Route.Forget = ns.Route.Forget or function() end   -- (the fixture route keeps nothing)
		ns.GatherPage.OpenBlacklist()
		Flush()
		eq(W.gather, W.GATHERING, "Farming Blacklist: the Gathering page")
		local fold = DocRow("Blacklist")
		ok(fold ~= nil, "its Blacklist heading")
		eq(fold and strip(fold.right.textValue), "Hide", "open")
		local zoneRow = DocRow("Item 2449")
		ok(zoneRow ~= nil and zoneRow.shift ~= nil, "the material's row, with a Shift action")
		rawset(_G, "IsShiftKeyDown", function() return true end)
		zoneRow.scripts.OnClick(zoneRow, "LeftButton")
		rawset(_G, "IsShiftKeyDown", wasShift)
		Flush()
		eq(slots.farmOffItems and slots.farmOffItems[2449], true, "Shift-clicked: on the blacklist")
		local off = DocRow("Item 2449")
		eq(off and strip(off.right.textValue), "Remove", "only its Remove row is left")
		Hover("the Gathering page with its blacklist")
		off.scripts.OnClick(off, "LeftButton")
		Flush()
		eq(slots.farmOffItems[2449], nil, "pressed: off the blacklist")
		ok(DocRow("Item 2449") ~= nil and strip(DocRow("Item 2449").right.textValue) ~= "Remove", "and suggested again")
		DocRow("Blacklist").scripts.OnClick(DocRow("Blacklist"), "LeftButton")
		ns.Store.Slot, ns.GatherItems, ns.Ignore = wasSlot, wasItems, nil
	end
	ns.Gathering, ns.GatherLoot, ns.GatherNodes, ns.GatherMobs, ns.GatherZones = was.Gathering, nil, nil, nil, nil
	C_Map = was.C_Map
end
-- The Disenchant page (Disenchant.lua): its entry in the professions menu for a character who
-- knows Disenchant, its page with a bag item, its secure Disenchant button over the plain one.
do
	local was = { C_Container = rawget(_G, "C_Container"), Disenchant = ns.Calc.Disenchant }
	GAME.known[13262] = true
	C_Container = setmetatable({ GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
		GetContainerItemInfo = function(bag, slot) return bag == 0 and slot == 2 and { itemID = 2300, iconFileID = 1, quality = 2 } or nil end,
		GetContainerItemID = function(bag, slot) return bag == 0 and slot == 2 and 2300 or nil end }, { __index = was.C_Container })
	ns.Calc.Disenchant = function(id) return id == 2300 and { value = 120, complete = true,
		mats = { { itemID = 10940, chance = 0.8, lo = 1, hi = 2, each = 1.2, value = 120 } } } or nil end
	-- (The page prices at the latest price, else Price Basis: Calc.DisenchantLatest, 2026-12-15. No latest here.)
	ns.Calc.DisenchantLatest, ns.Calc.Latest = ns.Calc.Disenchant, function() return nil end
	ns.Disenchant.Forget()
	Menu.Fresh()
	local part
	for _, p in ipairs(Menu.Parts()) do if p.kind == "disenchant" then part = p end end
	ok(part ~= nil, "Disenchant among the menu's parts (the Blizzard Layout's side tab)")
	Window.ShowGather(W.DISENCHANT)
	Flush()
	eq(W.gather, W.DISENCHANT, "its page shows")
	ok(DocRow("Item 2300") ~= nil, "a row for the bag item")
	local button
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.text and type(o.text.textValue) == "string" and o.text.textValue:find("^Disenchant Item") and o:IsVisible() then button = o end
	end
	ok(button ~= nil and type(button.padSecure) == "function", "its Disenchant button stands in for the secure one")
	local attrs = button and button.padSecure()
	eq(attrs and attrs["target-slot"], 2, "the controller's A: Disenchant on that bag slot")
	-- (Its page's scroll frame as tall as the window's body, which this mock doesn't lay out: the
	-- secure button only goes over what the page shows of the button.)
	local o = button and button.parent
	while o and o.kind ~= "ScrollFrame" do o = o.parent end
	if o then o.h = 600 end
	if button then button.scripts.OnEnter(button) end
	eq(ns.SecureOver.Over(button), true, "the mouse on it: the secure button over it")
	ns.SecureOver.Hide()
	Hover("the Disenchant page")
	GAME.known[13262] = nil
	C_Container, ns.Calc.Disenchant = was.C_Container, was.Disenchant
	ns.Calc.DisenchantLatest, ns.Calc.Latest = nil, nil
	ns.Disenchant.Forget()
end
Window.OpenProfession(197, 197)
Flush()
eq(#Window.TourParts().tabs, 3, "back on your profession: three tabs (Missing is Recipes' To Learn view since 2026-12-16)")
-- The "more" menu on a profession: Link to Chat and Unlearn, neither only in a tooltip. It opens
-- from the row's three-dot button, a right-click, or a controller's Y (the row's padMore).
Menu.Open(true, W.nameButton)
MENU = nil
local row
for _, o in ipairs(ALL) do
	if rawget(o, "more") and rawget(o, "onRight") and o:IsVisible() and strip(o.name.textValue) == "Tailoring" then row = o end
end
ok(row and row.more:IsShown(), "your profession's row has a More button")
ok(padSkipped[row.more], "which is not a second controller stop")
ok(type(row.padMore(row)) == "function", "a controller's Y opens the same menu")
row.more:Click()
ok(MENU and table.concat(MENU.keys, " ") == "link unlearn", "More offers Link to Chat and Unlearn")
eq(MENU.values.link, "Link to Chat", "by name")
MENU.onPick("unlearn")
ok(Menu.UnlearnBox() and Menu.UnlearnBox():IsShown(), "Unlearn asks first, in our own box")
ok(not Menu.Shown(), "and the menu closes")
Menu.UnlearnBox():Hide()

-- ---- the Route tab: the step card, Queue This Step, the details and the list's light -------------
do
	ns.Where.KnownSet = function() return { [3839] = true } end
	Window.SetTab("route")
	Flush()
	eq(W.tab, "route", "the Route tab opens")
	eq(#Window.TourParts().tabs, 3, "Recipes, Queue, Route")
	local parts = Window.TourParts()
	ok(parts.routeTab and parts.routeTab.key == "route" and parts.routeTab:IsShown(), "the tours get the Route tab")
	ok(parts.routePage and parts.routePage:IsVisible(), "and its page")
	NoLabelCut("route")
	local card = DocRow("Bolt of Silk Cloth")
	ok(card and strip(card.right.textValue) == "Step 1 of 2", "the step card: the step's recipe, Step 1 of 2")
	ok(DocRow("Crafts") and strip(DocRow("Crafts").right.textValue) == "About 12", "About 12 crafts")
	ok(DocRow("Total Purchase Cost") and (DocRow("Total Purchase Cost to 190") or DocRow("Known Purchase Cost to 190")), "its purchase cost and the route's")
	local queued
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o:IsVisible() and strip(o.text.textValue) == "Queue This Step" then queued = o end
	end
	ok(queued, "Queue This Step is a button on the page (a controller stop like every page button)")
	local n = ns.Queue.Count()
	queued:Click()
	Flush()
	eq(ns.Queue.Count(), n + 1, "a press queues the step")
	local e = ns.Queue.List()[#ns.Queue.List()]
	ok(e.spell == 3839 and e.count == 12 and e.route and e.route.to == 165, "its recipe, its 12 crafts, tagged with the step's end")
	ns.Queue.Remove(#ns.Queue.List())
	-- The step's recipe picked: the count box starts at the crafts the step still needs (owner
	-- decision 2026-12-08: the game's repeat can't be stopped, so Create asks for no more).
	-- (The recipe data's profession for it: Tailoring, as the route fixture's.)
	local recipes = rawget(ns, "Recipes")
	ns.Recipes = { [3839] = { 197, { 125, 135, 140, 145 }, {}, { 4305, 1 } } }
	Window.SetTab("recipes")
	Window.Select(8762)
	W.craftBar.count:SetText("1")
	Flush()
	Window.Select(3839)
	Flush()
	eq(W.craftBar.count.textValue, "12", "the route's step picked: the count box says its 12 crafts")
	W.craftBar.count:SetText("40")
	W.craftBar.make:Click()
	eq(CRAFTED[#CRAFTED][1], 3839, "Create makes the step's recipe")
	eq(CRAFTED[#CRAFTED][2], 12, "40 typed: the step's 12 asked for, never more")
	Craft.Cancel()
	Window.Select(8762)
	Flush()
	eq(W.craftBar.count.textValue, "1", "another recipe: the number typed for the last one isn't its own")
	W.craftBar.count:SetText("12")
	Window.Select(3839)
	Flush()
	Window.Select(8762)
	Flush()
	eq(W.craftBar.count.textValue, "1", "the step's own 12 left behind: back to 1")
	ns.Recipes = recipes
	Window.SetTab("route")
	Flush()
	Hover("route")
	-- With the details open: the step's recipe there.
	Window.SetDetails(true)
	for _ = 1, 10 do Tick(0.05) end
	Flush()
	eq(Window.Mode(), "expanded", "details on Route")
	local chance = DocRow("Chance of Skill Up")
	ok(chance and chance.parent.parent.parent == W.side, "the detail column shows the step's recipe")
	-- The list lights the route's step while Mark the Route Step (marks) is on.
	eq(ns.WinList.StepSpell(), 3839, "the step's recipe is the one the list lights")
	SETTINGS.marks = false
	eq(ns.WinList.StepSpell(), nil, "marks off: nothing lit")
	SETTINGS.marks = true
	do
		local listH = W.list.h
		W.list.h = 20 * 24
		local glowAround, lit = ns.API.GlowAround, {}
		ns.API.GlowAround = function(frame, on) lit[frame] = on and true or nil return true end
		Window.SetTab("recipes")
		local function RowOf(spell)
			Window.Select(spell)
			Window.Render()
			Flush()
			for _, o in ipairs(ALL) do
				local en = rawget(o, "entry")
				if en and en.spell == spell and rawget(o, "mark") and o:IsVisible() then return o end
			end
		end
		local r = RowOf(3839)
		ok(r and lit[r], "the glow round the step's row")
		ok(r and r.mark:IsShown(), "and its one mark, the bar at its left edge")
		ok(r and rawget(r, "step") == nil, "no second mark (Professionally Lost's old step square is gone)")
		r = RowOf(8762)
		ok(r and not lit[r], "and none round another")
		ok(r and not r.mark:IsShown(), "nor a mark")
		-- 5.2.0: a later step's recipe: the same bar, faint, never the glow.
		local laterWas = ns.Tips.Later
		ns.Tips.Later = function() return { [8762] = true } end
		r = RowOf(8762)
		ok(r and r.mark:IsShown(), "a later step's recipe: its bar")
		local alpha
		rawset(r.mark, "SetColorTexture", function(_, _, _, _, a) alpha = a end)
		Window.Render()
		Flush()
		eq(alpha, 0.35, "faint")
		rawset(r.mark, "SetColorTexture", nil)
		ok(r and not lit[r], "no glow on it")
		ns.Tips.Later = laterWas
		ns.API.GlowAround = glowAround
		W.list.h = listH
	end
	Window.SetDetails(false)
	for _ = 1, 10 do Tick(0.05) end
	ns.Where.KnownSet = function() return {} end
	Window.SetTab("recipes")
	Flush()
end

-- ---- making, rolled up, and the secure Stop --------------------------------------------------------
Window.Select(8762)
W.craftBar.count:SetText("3")
W.craftBar.make:Click()
eq(CRAFTED[#CRAFTED][1], 8762, "Create makes the picked recipe")
eq(CRAFTED[#CRAFTED][2], 3, "as many as the count says")
-- (The game says the cast began: the run is under way, and its start and end are noted.)
Fire("UNIT_SPELLCAST_START", "player", "cast-1", 8762)
Flush()
ok(Craft.Making() ~= nil, "a run is under way")
local stop = DaylightRecipesStop
local cb = W.craftBar
ok(stop and stop:IsShown() and cb.stop:IsShown(), "Stop shows, and the secure Stop is out")
eq(stop.attrs.macrotext, "/stopcasting", "it is the game's own /stopcasting")
ok(stop.parent == UIParent, "a child of UIParent")
ok(State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect()), "exactly over the window's Stop")
ok(padSkipped[stop.face], "its face is never a controller stop")
ok(not stop.face:IsShown(), "and stays hidden while the window draws the Stop")
-- The window moves out of a fight: the secure Stop follows on the next frame.
win.left, win.bottom = 500, 300
Tick()
ok(State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect()), "moved out of a fight: the secure Stop follows")
-- Rolled up while making: progress, the queue's count and Stop.
ns.Queue.Add(8772, 2)
Window.SetRolled(true)
Flush()
eq(Window.Mode(), "rolled", "rolled up")
SizeIs(420, 80, "rolled up")
ok(cb:IsVisible() and cb.stop:IsShown() and cb.status:IsShown(), "rolled up: the status and Stop")
eq(cb.queued.text.textValue, "Queue (1)", "and the queue's count")
ok(cb.prog:IsShown(), "and our own progress line")
NOW = NOW + 1.5
local p = Craft.Progress()
ok(p > 0.1 and p < 0.34, "the line is the casts done plus how far this one is: " .. tostring(p))
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 8762)
eq(Craft.Making().done, 1, "a cast done")
ok(math.abs(Craft.Progress() - 1 / 3) < 0.001, "one of three done: a third")
ok(not W.list:IsVisible() and not Window.TourParts().tabs[1], "nothing else")
Tick()
ok(State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect()), "rolled up: the secure Stop is over the Stop")
ok(win.padFirst() == cb.stop, "a controller starts on Stop")
Hover("rolled up")
local a = win.padKeys[1].secure(cb.stop)
ok(a and a.macrotext == "/stopcasting", "A on Stop is the secure Stop's action")
eq(win.padKeys[3].label(), "Unroll", "Y unrolls")
-- Menu-left on a page's row with a Shift action (the Profit tab's "Queue 1"): that action, named
-- with the row's own word; on any other stop it is not offered (Daylight UI's own Menu-left then).
do
	local menuLeft
	for _, e in ipairs(win.padKeys) do if e.key == "MENU_LEFT" then menuLeft = e end end
	ok(menuLeft ~= nil, "the window binds Menu-left")
	local queued = 0
	local shiftRow = { shift = { text = "Queue 1", run = function() queued = queued + 1 end } }
	ok(menuLeft.when(shiftRow) == true, "offered on a shiftRow with a Shift action")
	eq(menuLeft.label(shiftRow), "Queue 1", "named with the shiftRow's own word")
	menuLeft.run(shiftRow)
	eq(queued, 1, "and it runs that action")
	ok(not menuLeft.when(cb.stop) and not menuLeft.when(nil), "not offered elsewhere")
end

-- A fight starts. The window is moved, unrolled, expanded and closed: the secure Stop is never
-- touched (the strict mock would raise), and a Stop that takes a click is always one you can see.
FIGHT = true
local was = Craft.StopRect()
win.left, win.bottom = 900, 600
Tick()
ok(State.SameRect(was, Craft.StopRect()), "in a fight the secure Stop stays where it was")
ok(stop:IsShown() and stop.face:IsShown(), "and shows its own face there")
ok(not cb.stop:IsShown(), "the window draws no Stop that a click would not reach")
Window.SetRolled(false)
Window.SetDetails(true)
for _ = 1, 10 do Tick(0.05) end
Window.SetTab("queue")
Flush()
ok(stop.face:IsShown() and not cb.stop:IsShown(), "through unrolling, details and a tab change: the same")
win:Hide()
ok(stop:IsShown() and stop.face:IsShown(), "the window closed in a fight: the Stop keeps its face")
eq(TAKE.closed, 1, "closing the window ends the trade skill")
win:Show()
Flush()
-- The fight ends: it goes where it belongs.
FIGHT = false
Window.CraftChanged(true)
ok(cb.stop:IsShown() and not stop.face:IsShown(), "after the fight the window's Stop is back")
ok(State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect()), "with the secure Stop over it")
-- The run ends in a fight: the secure Stop can't be put away, so it stays honest, then goes.
FIGHT = true
Craft.Cancel()
ok(Craft.Making() == nil and stop:IsShown(), "a run that ends in a fight leaves the secure Stop out")
ok((cb.stop:IsShown() and State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect())) or stop.face:IsShown(),
	"drawn where it is, by the window or by its own face")
FIGHT = false
Window.CraftChanged(true)
ok(not stop:IsShown(), "and it is put away once the fight is over")
ok(cb.make:IsShown() or not cb:IsVisible(), "the bar is back to Create (or away on this tab)")
-- A craft begun in a fight: no secure Stop can be brought; the bar's Stop is drawn off.
Window.SetTab("recipes")
Flush()
FIGHT = true
cb.make:Click()
Fire("UNIT_SPELLCAST_START", "player", "cast-2", S.recipe)
Flush()
ok(Craft.Making() ~= nil and not stop:IsShown(), "a craft begun in a fight: no secure Stop")
ok(cb.stop:IsShown() and cb.stop.off, "the bar's Stop is drawn off, as a click on it would do nothing")
ok(win.padKeys[1].secure(cb.stop) == nil, "and A is not offered on it")
FIGHT = false
Window.CraftChanged(true)
ok(stop:IsShown() and not cb.stop.off, "the fight over: Stop works")
Craft.Cancel()

-- ---- an enchant: its item row in the bar, the name never cut ---------------------------------------
Window.Select(13503)
Flush()
ok(cb.ench:IsShown(), "an enchant shows its item row")
ok(cb.h >= State.FOOT + 46, "and the bar is as tall as both")
eq(cb.make.text.textValue, "Enchant", "its button is Enchant")
NoLabelCut("an enchant")

-- ---- the height: the setting, a drag, the limits -----------------------------------------------------
Window.SetDetails(false)
for _ = 1, 10 do Tick(0.05) end
Window.SetHeight(650)
eq(SETTINGS.winHeight, 650, "a drag of the edge writes the Window Height setting")
eq(win.h, 650, "and the window is that tall")
Window.SetHeight(5000)
eq(win.h, 720, "720 at most")
Window.ResetPlace()
eq(win.h, 560, "a right-click on the header: the default height")
eq(DaylightRecipesDB.win.spot, nil, "and the default place")
-- The bottom edge dragged: the height at the start plus the mouse's travel, saved on release.
local grip = win.grip
ok(grip:IsShown() and padSkipped[grip], "the grip shows, and is not a controller stop")
local cursorY = 900
GetCursorPosition = function() return 300, cursorY end
grip.scripts.OnMouseDown(grip, "LeftButton")
cursorY = 860
Tick()
eq(win.h, 600, "dragged 40 down: 40 taller, live")
cursorY = -5000
Tick()
eq(win.h, 720, "never past 720")
cursorY = 880
Tick()
grip.scripts.OnMouseUp(grip, "LeftButton")
eq(SETTINGS.winHeight, 580, "the height is saved on release")
eq(win.h, 580, "and kept")
Window.SetHeight(560)
do
	-- W1 (owner item 1, audit 2026-12-09): a release the game never passes on (let go outside its
	-- window, Alt-Tab) must not leave the edge following the cursor. The button is up: the drag ends.
	local moved0, looks0 = MOVED, DOCK.looks
	cursorY = 900
	grip.scripts.OnMouseDown(grip, "LeftButton")
	ok(EVENTS.GLOBAL_MOUSE_UP and EVENTS.GLOBAL_MOUSE_UP[grip], "while dragging it hears the mouse come up anywhere")
	ok(DOCK.spec and DOCK.spec.live and DOCK.spec.live() == true, "the dock is told it is being resized: no look per pixel (W5)")
	cursorY = 860
	Tick()
	eq(win.h, 600, "dragged 40 down: 40 taller")
	MOUSE_DOWN = false
	cursorY = 700
	Tick()
	eq(grip.grab, nil, "the button is up with no OnMouseUp: the drag is over")
	eq(grip.scripts.OnUpdate, nil, "nothing left running")
	eq(SETTINGS.winHeight, 600, "the height it had is saved")
	cursorY = 500
	Tick()
	eq(win.h, 600, "the edge no longer follows the cursor")
	eq(EVENTS.GLOBAL_MOUSE_UP[grip], nil, "it no longer hears the mouse")
	eq(MOVED - moved0, 1, "Daylight UI's window room told of the new size once (W6)")
	eq(DOCK.looks - looks0, 1, "and the dock looks once, at the end (W5)")
	ok(DOCK.spec.live() == false, "no longer resizing")
	-- The release seen anywhere (GLOBAL_MOUSE_UP), the left button only.
	MOUSE_DOWN = true
	Window.SetHeight(560)
	cursorY = 900
	grip.scripts.OnMouseDown(grip, "LeftButton")
	cursorY = 880
	Tick()
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	eq(grip.grab, nil, "the left button's release anywhere ends it")
	eq(SETTINGS.winHeight, 580, "and saves the height")
	-- A lost release can leave the left button reading as held until the next left press (the
	-- verifiers' model B): any other button pressed or let go ends the drag too. The press that
	-- began it (its GLOBAL_MOUSE_DOWN in the same frame) does not.
	Window.SetHeight(560)
	cursorY = 900
	grip.scripts.OnMouseDown(grip, "LeftButton")
	Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
	ok(grip.grab ~= nil, "W1: the press that began it (same frame) does not end it")
	ok(EVENTS.GLOBAL_MOUSE_DOWN and EVENTS.GLOBAL_MOUSE_DOWN[grip], "W1: while dragging it hears any press")
	NOW = NOW + 0.5
	cursorY = 880
	Tick()
	Fire("GLOBAL_MOUSE_DOWN", "RightButton")
	eq(grip.grab, nil, "W1: a right-click elsewhere ends it (left still reading held)")
	eq(EVENTS.GLOBAL_MOUSE_DOWN[grip], nil, "W1: and it no longer hears presses")
	cursorY = 700
	Tick()
	eq(win.h, 580, "W1: the edge no longer follows the cursor")
	Window.SetHeight(560)
	cursorY = 900
	grip.scripts.OnMouseDown(grip, "LeftButton")
	NOW = NOW + 0.5
	Fire("GLOBAL_MOUSE_UP", "RightButton")
	eq(grip.grab, nil, "W1: a right button's release ends it too")
	-- W5: while dragging only the height changes; one full layout at the end.
	Window.SetHeight(560)
	local skins, realSkin = 0, ns.SkinWindow
	ns.SkinWindow = function(...) skins = skins + 1 return realSkin(...) end
	local shapes, realShape = 0, W.Lay.Shape
	W.Lay.Shape = function(...) shapes = shapes + 1 return realShape(...) end
	cursorY = 900
	grip.scripts.OnMouseDown(grip, "LeftButton")
	for i = 1, 10 do
		cursorY = 900 - i * 7
		Tick()
	end
	eq(win.h, 630, "10 steps: the window follows, 70 taller")
	eq(skins, 0, "no re-dress of the shell while dragging")
	eq(shapes, 0, "no full layout while dragging")
	grip.scripts.OnMouseUp(grip, "LeftButton")
	ok(shapes >= 1, "a full layout once it ends")
	ok(skins >= 1, "and the shell dressed for its new size")
	eq(SETTINGS.winHeight, 630, "saved")
	ns.SkinWindow, W.Lay.Shape = realSkin, realShape
	-- The header drag the same way (W1b): the window follows the cursor while it lasts.
	win.left, win.bottom = 16, 404
	cursorY = win.bottom + win.h - 10
	win.scripts.OnDragStart(win)
	ok(win.dragging, "a header drag")
	local top = win.bottom + win.h
	cursorY = cursorY - 50
	Tick()
	local at = win.points[1]
	ok(#win.points == 1 and at[1] == "TOPLEFT" and at[2] == UIParent and at[3] == "BOTTOMLEFT", "one point, its top-left corner")
	ok(at[4] == 16 and at[5] == top - 50, "50 down with the cursor")
	win.bottom = win.bottom - 50      -- (the game lays it out there)
	MOUSE_DOWN = false
	cursorY = cursorY - 200
	Tick()
	ok(not win.dragging, "a lost release ends the header drag too")
	Tick()
	ok(#win.points == 1 and win.points[1][5] == top - 50, "and it no longer follows the cursor")
	win.bottom = 404
	cursorY = win.bottom + win.h - 10
	MOUSE_DOWN = true
	win.scripts.OnDragStart(win)
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	ok(not win.dragging, "so does the left button's release anywhere")
	win.scripts.OnDragStart(win)
	Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
	ok(win.dragging, "W1b: a press in the frame the drag began does not end it")
	NOW = NOW + 0.5
	Fire("GLOBAL_MOUSE_DOWN", "RightButton")
	ok(not win.dragging, "W1b: a right-click elsewhere ends the header drag (left still reading held)")
	Window.SetHeight(560)
	Window.ResetPlace()
end
do
	-- W2 (owner item 4): Window Placement. Snap (the default) stands it beside the Auction House
	-- (the dock's want() true); Floating keeps it out (false), applied at once (the dock runs again,
	-- the room is asked again).
	eq(DOCK.spec.want(), true, "Snap by default: the dock may stand it beside the Auction House")
	SETTINGS.winPlace = "float"
	eq(DOCK.spec.want(), false, "Floating: the dock leaves it be")
	eq(Window.Floating(), true, "and the window knows it floats")
	local runs, moved = DOCK.runs, MOVED
	Window.PlacementChanged()
	eq(DOCK.runs - runs, 1, "a change of placement: the dock solves again at once")
	eq(MOVED - moved, 1, "and Daylight UI's window room is asked again")
	SETTINGS.winPlace = nil
	-- W3: snapped beside the Auction House, a rescale (Window Size, the UI scale) keeps the saved spot
	-- (home), and with none saved doesn't jump home while the Auction House is open.
	local db = DaylightRecipesDB.win
	db.spot = { 114, 900 }
	win:ClearAllPoints()
	win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 820, 860)
	win.left, win.bottom = 820, 860 - win.h
	DOCK.snapped = true
	local looks = DOCK.looks
	Window.Rescale()
	ok(db.spot and db.spot[1] == 114 and db.spot[2] == 900, "snapped: a rescale keeps the saved spot")
	eq(DOCK.looks - looks, 1, "and the dock places it again")
	db.spot = nil
	Window.Rescale()
	eq(db.spot, nil, "snapped with no saved spot: none saved")
	local at = win.points[1]
	ok(at and at[3] == "BOTTOMLEFT", "and it isn't sent to the default spot meanwhile")
	-- Reset while snapped: the spot and height go; it stays beside the Auction House until it closes.
	db.spot = { 114, 900 }
	SETTINGS.winHeight = 640
	Window.ResetPlace()
	eq(db.spot, nil, "Reset while snapped: the saved spot is cleared")
	at = win.points[1]
	ok(at and at[3] == "BOTTOMLEFT", "and it stays beside the Auction House")
	eq(SETTINGS.winHeight, 560, "the default height")
	DOCK.snapped = false
	Window.ResetPlace()
	at = win.points[1]
	ok(at and at[2] == UIParent and at[3] == "TOPLEFT" and at[4] == 16 and at[5] == -116, "not snapped: Reset puts it at the default spot")
	-- W10: a page's secure stand-in (Disenchant) in a fight: A's hint promises nothing, and the entry
	-- is left out (no secure action is given in a fight).
	local keyA = win.padKeys[1]
	local stand = { padSecure = function() return { type = "spell", spell = 13262 } end,
		text = { GetText = function() return "Disenchant" end } }
	eq(keyA.label(stand), "Disenchant", "out of a fight: A says the button's own word")
	ok(keyA.when == nil or keyA.when(stand) ~= false, "and acts")
	FIGHT = true
	eq(keyA.label(stand), nil, "in a fight: no promise on A")
	eq(keyA.when and keyA.when(stand), false, "and A's entry is left out")
	eq(keyA.secure(stand), nil, "no secure action given")
	ok(keyA.when(nil) ~= false, "a stop that is no stand-in keeps A")
	FIGHT = false
end
-- Dragged by its header (the mouse is at the header's height here), its place remembered.
win.left, win.bottom = 16, 404
cursorY = win.bottom + win.h - 10
win.scripts.OnDragStart(win)
ok(win.dragging, "a drag on the header moves it")
do
	-- (The cursor 224 right and 104 down, and the game lays the window out where its point is.)
	local was = GetCursorPosition   -- luacheck: ignore 421/was
	GetCursorPosition = function() return 524, cursorY - 104 end
	Tick()
	GetCursorPosition = was
	local at = win.points[1]
	ok(#win.points == 1 and at[1] == "TOPLEFT" and at[2] == UIParent and at[3] == "BOTTOMLEFT", "by one point, its top-left corner")
	ok(at[4] == 240 and at[5] == 300 + win.h, "as far as the cursor went")
	win.left, win.bottom = at[4], at[5] - win.h
end
win.scripts.OnDragStop(win)
local spot = DaylightRecipesDB.win.spot
ok(spot and spot[1] == 240 and spot[2] == 300 + win.h, "its top-left corner is remembered")
cursorY = win.bottom + 100
win.scripts.OnDragStart(win)
ok(not win.dragging, "a drag on the page does not")

-- ---- a tour unrolls it; closing and opening keeps the state ------------------------------------------
Window.SetRolled(true)
Window.ShowForTour()
ok(Window.Mode() ~= "rolled", "a tour shows the window unrolled")
Window.TourDone()
Window.SetRolled(true)
win:Hide()
Window.SessionStarted()
Flush()
eq(Window.Mode(), "rolled", "opening a profession opens it in the state it was left: rolled up")
Window.SetRolled(false)
Window.SetDetails(true)
for _ = 1, 10 do Tick(0.05) end
win:Hide()
Window.SessionStarted()
Flush()
eq(Window.Mode(), "expanded", "or expanded")
SizeIs(780, 560, "reopened expanded")

-- ==================================================================================================
-- What the audit of the face lift found (design/audit-facelift.md): each one as it broke
-- ==================================================================================================
Window.SetRolled(false)
Window.SetTab("recipes")
Window.SetDetails(false)
for _ = 1, 10 do Tick(0.05) end
Flush()
local cb2 = W.craftBar

-- The frames of the recipe list that are on show, and how far down the lowest one reaches.
local function ListRows()
	local n, lowest = 0, 0
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() then
			n = n + 1
			lowest = math.max(lowest, -(o.points[1][5]) + o.h)
		end
	end
	return n, lowest
end
local function ListRow(spell)
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") and o.entry.spell == spell then return o end
	end
end
local function Resize(h)
	W.list.h = h
	W.list.scripts.OnSizeChanged(W.list)
end

-- Each finding is a case of its own: one that fails does not stop the rest, so a run against the
-- files as they were names every one of them.
-- after: puts back what the case changed, whether it passed or not, so the next one starts clean.
local FAILED = {}
local function Case(name, fn, after)
	local good, err = pcall(fn)
	if good and #ERRORS > 0 then good, err = false, "an error reached the error handler: " .. ERRORS[1] end
	ERRORS = {}
	if after then
		local tidy, why = pcall(after)
		if not tidy and good then good, err = false, "its clean-up: " .. tostring(why) end
		ERRORS = {}
	end
	if not good then FAILED[#FAILED + 1] = name .. " [" .. tostring(err) .. "]" end
end

-- ---- M6: the list gets shorter, and no row is left below its foot ---------------------------------
Case("M6: the list gets shorter, and no row is left below its foot", function()
	for i = 1, 40 do
		local r = { id = 20000 + i, name = "Recipe " .. i, cat = 1, rd = 1, can = 0 }
		RECIPES[#RECIPES + 1] = r
		byID[r.id] = r
	end
	Window.Dirty()
	Flush()
	Resize(400)
	local n, lowest = ListRows()
	eq(n, 20, "a list 400 tall shows 20 rows")
	ok(lowest <= 400, "all of them inside it")
	-- The window's edge dragged up, a taller summary line, a second row of the craft bar, an
	-- enchant's item row: the list is 100 tall now.
	Resize(100)
	n, lowest = ListRows()
	eq(n, 5, "100 tall: five rows, none left over from the taller list")
	ok(lowest <= 100, "and none below its foot, over the summary line and the craft bar: " .. lowest)
	Resize(60)
	n, lowest = ListRows()
	ok(n == 3 and lowest <= 60, "shorter still: three")
	Resize(400)
	eq((ListRows()), 20, "taller again: its rows are back")
end, function()
	while RECIPES[#RECIPES].id > 20000 do
		local r = table.remove(RECIPES)
		byID[r.id] = nil
	end
	Window.Dirty()
	Flush()
	Resize(200)
end)
eq(#RECIPES, 4, "the profession's own four recipes again")

-- ---- R4: the game's category order, Favorites first, the star and the right-click menu ------------
-- (The list's rows on show, top to bottom.)
local function ShownEntries()
	local rows = {}
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") and rawget(o, "index") then
			rows[#rows + 1] = o
		end
	end
	table.sort(rows, function(x, y) return x.index < y.index end)
	return rows
end
Case("R4: categories in the game's order, Favorites first, the star, the menu, Y on the page", function()
	-- The game's order: category 3 first, then 2, then 1 (GetCategoryInfo's uiOrder).
	C_TradeSkillUI.GetCategoryInfo = function(id) return { name = "Category " .. id, uiOrder = 10 - id } end
	ns.Shelves.Forget()
	local FAVS = {}
	local realInfo = C_TradeSkillUI.GetRecipeInfo
	C_TradeSkillUI.GetRecipeInfo = function(id)
		local info = realInfo(id)
		if info then info.favorite = FAVS[id] == true end
		return info
	end
	C_TradeSkillUI.SetRecipeFavorite = function(id, on)
		FAVS[id] = on and true or nil
		Fire("TRADE_SKILL_FAVORITES_CHANGED", id, on)
	end
	S.mode = "win"
	Window.SetTab("recipes")
	Window.Dirty()
	Flush()
	Resize(400)
	local rows = ShownEntries()
	eq(rows[1].entry.cat, "3", "the game's first category on top (uiOrder), not the first one seen")
	eq(rows[1].name.textValue, "Category 3", "its own name")
	-- A right-click on a recipe of your own profession: Set Favorite, the game's word.
	local hit = ListRow(8762)
	MENU = nil
	hit.scripts.OnClick(hit, "RightButton")
	ok(MENU and MENU.values.fav == "Set Favorite", "a right-click opens Set Favorite")
	MENU.onPick("fav")
	Flush()
	eq(FAVS[8762], true, "picked: the game's own favorite is set")
	rows = ShownEntries()
	eq(rows[1].entry.cat, "fav", "the Favorites header at the very top")
	eq(rows[1].name.textValue, "Favorites", "named Favorites")
	eq(rows[2].entry.spell, 8762, "the favorite under it")
	ok(rows[2].star:IsShown() and rawget(rows[2].star, "alpha") == 1, "with its star")
	local inCategory = 0
	for _, r in ipairs(rows) do if r.entry.spell == 8762 then inCategory = inCategory + 1 end end
	eq(inCategory, 2, "and still in its own category")
	-- The star clicked: no longer one.
	local star = rows[2].star
	star.IsMouseOver = function() return true end
	rows[2].scripts.OnClick(rows[2], "LeftButton")
	star.IsMouseOver = nil
	Flush()
	eq(FAVS[8762], nil, "a click on the star takes it off")
	eq(ShownEntries()[1].entry.cat, "3", "no favorite: no Favorites header")
	-- A controller on a list row: menu-right sets the star, then takes it off; Y stays Details.
	local menuRight
	for _, e in ipairs(win.padKeys) do if e.key == "MENU_RIGHT" then menuRight = e end end
	ok(menuRight ~= nil, "a menu-right key on the window")
	local favRow = ListRow(8762)
	ok(menuRight.when(favRow), "offered on a recipe row of your own profession")
	eq(menuRight.label(favRow), "Set Favorite", "it reads Set Favorite")
	local yKey
	for _, e in ipairs(win.padKeys) do if e.key == "Y" then yKey = e end end
	eq(yKey.label(), "Details", "Y on the row still reads Details")
	-- (R4-FAV-pad-cursor-shift: the Favorites shelf coming in above the cursor's row, or going, moves
	-- every row under it. The cursor must stay on the recipe it pressed on: the same row frame,
	-- scrolled, or, where the list can't scroll that far (it fits, or its foot), the frame the
	-- cursor is put on (Pad.Settle). The hint is asked once the list is drawn again, for that row.)
	local realHints, realSettle = ns.Pad.Hints, ns.Pad.Settle
	local cursor, asked, aimed
	ns.Pad.Settle = function(aim)
		if aim then cursor, aimed = aim, true end
		return realSettle(aim)
	end
	ns.Pad.Hints = function(f)
		local top = ShownEntries()[1]
		asked[#asked + 1] = { top = top and top.entry.cat, label = menuRight.label(cursor) }
		return realHints(f)
	end
	local function Presses(how, scrolled)
		cursor, asked, aimed = ListRow(8762), {}, false
		ok(cursor ~= nil, how .. ": 8762's row on show")
		menuRight.run(cursor)
		Flush()
		eq(FAVS[8762], true, how .. ": menu-right sets the game's favorite")
		if not scrolled then eq(ShownEntries()[1].entry.cat, "fav", how .. ": the Favorites header on top") end
		eq(cursor:IsShown() and cursor.entry.spell, 8762, how .. ": the cursor's row shows the recipe it set (not one pushed under it)")
		eq(menuRight.label(cursor), "Remove Favorite", how .. ": and on it reads Remove Favorite")
		local last = asked[#asked]
		if not scrolled then eq(last and last.top, "fav", how .. ": the hints asked once the list is drawn again (Favorites on show)") end
		eq(last and last.label, "Remove Favorite", how .. ": for the recipe on the cursor's row then")
		local first = aimed
		-- The second press where the cursor is, as a controller does: takes this recipe's star off.
		aimed = false
		menuRight.run(cursor)
		Flush()
		eq(FAVS[8762], nil, how .. ": menu-right again: taken off")
		local others = 0
		for _ in pairs(FAVS) do others = others + 1 end
		eq(others, 0, how .. ": and no other recipe set")
		eq(cursor:IsShown() and cursor.entry.spell, 8762, how .. ": the cursor's row still shows it")
		eq(menuRight.label(cursor), "Set Favorite", how .. ": reading Set Favorite")
		return first or aimed
	end
	local okRun, errRun = pcall(function()
		-- The whole list on show: it can't scroll, so the cursor is put on the row that shows it.
		Presses("a list that fits")
		-- A long list, scrolled: the same row frame keeps the recipe (the list scrolls under it).
		Resize(60)
		ns.WinList.ShowInList(8762)
		ns.WinList.Paint()
		local moved = Presses("a list scrolled, three rows", true)
		ok(not moved, "a list scrolled: the cursor stays on its own row frame")
	end)
	ns.Pad.Hints, ns.Pad.Settle = realHints, realSettle
	Resize(400)
	Flush()
	assert(okRun, errRun)
	local header = ShownEntries()[1]
	ok(not menuRight.when(header), "not offered on a header")
	-- Someone's linked recipes: no star, no menu; a right-click picks the recipe.
	S.linked = true
	Window.Dirty()
	Flush()
	MENU = nil
	hit = ListRow(8762)
	hit.scripts.OnClick(hit, "RightButton")
	ok(MENU == nil, "linked recipes: no menu")
	eq(S.recipe, 8762, "the right-click picked it")
	S.linked = false
	-- The recipe's page: its name row takes a right-click, and a controller's Y, for the same menu.
	local holder = NewObj("Frame", nil, UIParent)
	holder.w = 300
	local d = ns.Doc.New(holder, { pad = 14, width = 300 })
	S.recipe = 8762
	d:Begin()
	ns.WinList.DetailPage(d)
	d:Finish()
	local nameRow
	for _, o in ipairs(ALL) do
		if rawget(o, "left") and o.parent == d.child and o:IsShown() and o.left.textValue == "Silk Headband" then nameRow = o end
	end
	ok(nameRow and type(nameRow.padMore(nameRow)) == "function", "the name row: a controller's Y opens the menu")
	MENU = nil
	nameRow.padMore(nameRow)()
	ok(MENU and MENU.values.fav == "Set Favorite", "the same Set Favorite")
end, function()
	C_TradeSkillUI.GetCategoryInfo = function(id) return { name = "Category " .. id } end
	C_TradeSkillUI.GetRecipeInfo = function(id)
		local r = byID[id]
		if not r then return nil end
		return { name = r.name, learned = true, categoryID = r.cat, relativeDifficulty = r.rd, icon = 1, numSkillUps = 1,
			isEnchantingRecipe = r.enchant == true }
	end
	C_TradeSkillUI.SetRecipeFavorite = nil
	S.linked = false
	MENU = nil
	ns.Shelves.Forget()
	Window.Dirty()
	Flush()
	Resize(200)
end)

-- ---- L15: a name too long even a size down takes the count's room ----------------------------------
Case("L15: a name too long even a size down takes the count's room", function()
	TRUNC = function(fs) return #strip(fs.textValue) > 40 end
	Resize(200)
	local long = ListRow(13503)
	ok(long, "the enchant with the very long name is in the list")
	ok(long.nameSmall:IsShown() and not long.name:IsShown(), "a name too long at 13 is drawn at 12")
	ok(not long.right:IsShown(), "still too long: the count gives its room to the name")
	local at = long.nameSmall.points[#long.nameSmall.points]
	ok(at[1] == "RIGHT" and at[2] == long, "and the name runs to the row's own edge")
	local short = ListRow(3839)
	ok(short.name:IsShown() and short.right:IsShown() and short.right.textValue == "[12]", "a name that fits keeps its size and its count")
	TRUNC = nil
	Resize(200)
	ok(ListRow(13503).right:IsShown(), "in a font it fits in, the count is back")
end, function()
	TRUNC = nil
	Resize(200)
end)

-- ---- M9 and L18: the column is as wide as the craft bar's one row needs, and stays that wide ----------
Case("M9 and L18: the column is as wide as the craft bar's one row needs, and stays that wide", function()
	local L = ns.L
	Window.Select(8762)
	Flush()
	eq(W.col, 420, "English: the 420 column")
	eq(cb2.h, State.FOOT, "and the craft bar on one row")
	-- German's words (Locales/deDE.lua): the bar's own are longer than the tabs'.
	rawset(L, "Queue", "Warteschlange")
	rawset(L, "Max %d", "Max. %d")
	rawset(L, "Max", "Max.")
	rawset(L, "Create", "Herstellen")
	Window.Render()
	Flush()
	ok(W.col > 420 and W.col <= State.MAX_W, "German: the column grows for the bar, within 520: " .. W.col)
	eq(cb2.h, State.FOOT, "so the bar is one row (it was two, 76 tall, in a 420 column)")
	eq(cb2.queue.text.textValue, "Warteschlange", "with Queue in its own word, uncut")
	ok(cb2.queue.w >= 6 * #"Warteschlange" + 12, "and room for it")
	SizeIs(W.col, 560, "German, compact")
	NoLabelCut("German")
	local german = W.col
	Window.Select(3839)
	Flush()
	eq(W.col, german, "another recipe (Max. 12 for Max. 4): the same column")
	Window.Select(8772)
	Flush()
	eq(W.col, german, "one you can make none of (Max.): the same column")
	Window.SetRolled(true)
	Flush()
	SizeIs(german, State.HEADER + State.FOOT, "rolled up in German: one row too")
	Window.SetRolled(false)
	-- The queue's tab: the column does not move as the queue fills.
	rawset(L, "Queue (%d)", "Warteschlange (%d)")
	Window.Render()
	Flush()
	local one = W.col
	for i = 1, 11 do ns.Queue.Add(3839, i) end
	ns.Queue.Add(8762, 1)
	ns.Queue.Add(13503, 1)
	Window.Render()
	Flush()
	ok(ns.Queue.Count() >= 3, "more in the queue")
	local tabs2 = Window.TourParts().tabs
	local label
	for _, b in ipairs(tabs2) do if b.key == "queue" then label = b.text.textValue end end
	ok(label and label:find("Warteschlange (", 1, true), "the queue's tab counts them: " .. tostring(label))
	eq(W.col, one, "and the column is as wide as with one queued")
	NoLabelCut("a long queue label")
	-- An alt's page has no tabs: the column keeps its width.
	Window.ShowAlt("Player-1", 171)
	Flush()
	eq(W.col, one, "an alt's page: the same column, nothing snaps to 420 and back")
end, function()
	W.alt, W.gather = nil, nil
	Window.SetRolled(false)
	for _, key in ipairs({ "Queue", "Max %d", "Max", "Create", "Queue (%d)" }) do rawset(ns.L, key, nil) end
	Window.Render()
	Flush()
end)
eq(W.col, 420, "English again: 420")
eq(cb2.h, State.FOOT, "and one row")

-- ---- M7: the "more" menu opens wholly over the professions menu ------------------------------------
Case("M7: the \"more\" menu opens wholly over the professions menu", function()
	local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
	-- `top` is drawn over `under`, and takes a press before it: by strata first, then by level.
	local function Over(top, under)
		local st, su = STRATA[top:GetFrameStrata()], STRATA[under:GetFrameStrata()]
		if st ~= su then return st > su end
		return top:GetFrameLevel() > under:GetFrameLevel()
	end
	local function Inside(o, root)
		while o do
			if o == root then return true end
			o = o.parent
		end
		return false
	end
	local function Check(what)
		Menu.Open(true, W.nameButton)
		ok(Menu.Shown(), what .. ": the professions menu is open")
		local ours = W.menu.parent
		local more
		for _, o in ipairs(ALL) do
			if rawget(o, "more") and rawget(o, "onRight") and o:IsVisible() and strip(o.name.textValue) == "Tailoring" then more = o end
		end
		MENU = nil
		more.more:Click()
		ok(MENU and MENU.catcher and MENU.catcher:IsShown(), what .. ": More opened Daylight UI's dropdown")
		local n = 0
		for _, o in ipairs(ALL) do
			if (o.kind == "Frame" or o.kind == "Button") and Inside(o, ours) and o:IsVisible() then
				n = n + 1
				ok(Over(MENU.catcher, o), what .. ": every frame of our menu is under the dropdown's catcher (a press beside the box reaches the catcher, not a profession)")
				ok(Over(MENU.box, o), what .. ": and under its box (nothing of the menu shows through it)")
			end
		end
		ok(n > 5, what .. ": the menu's frames were looked at: " .. n)
		ok(Over(ours, win) and Over(W.menu, win), what .. ": and the menu is over the window")
		MENU.catcher:Hide()
		Menu.Close()
	end
	Check("the window in its own layer")
	-- A tour holds the window in FULLSCREEN: the menu still opens over it.
	Window.ShowForTour()
	Menu.Open(true, W.nameButton)
	ok(Over(W.menu.parent, win), "in a tour the menu is over the raised window")
end, function()
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	Menu.Close()
	Window.TourDone()
end)

-- ---- L16: more rows than fit in the menu, and something says so -------------------------------------
Case("L16: more rows than fit in the menu, and something says so", function()
	Menu.Open(true, W.nameButton)
	ok(W.menuThumb ~= nil and W.menuList ~= nil, "the menu has a thumb for its list")
	W.menuList.h = 60
	Menu.Paint()
	ok(W.menuThumb:IsShown(), "a list taller than its room shows a thumb")
	ok(W.menuThumb.h >= 24 and W.menuThumb.h <= 60, "as tall as the share of it on show, 24 at least: " .. W.menuThumb.h)
	eq(W.menuThumb.points[1][5], 0, "at the top while nothing is scrolled")
	W.menu.scripts.OnMouseWheel(W.menu, -1)
	ok(W.menuThumb.points[1][5] < 0, "the wheel scrolls the rows and the thumb moves down")
	W.menuList.h = 5000
	Menu.Paint()
	ok(not W.menuThumb:IsShown(), "everything fits: no thumb")
end, function()
	if W.menuList then W.menuList.h = 0 end
	Menu.Close()
end)

-- ---- L12: with the menu open, the window's own keys do nothing underneath ----------------------------
Case("L12: with the menu open, the window's own keys do nothing underneath", function()
	Window.Select(8762)
	Flush()
	local keyX, keyY = win.padKeys[2], win.padKeys[3]
	ok(keyX.key == "X" and keyY.key == "Y", "the window's X and Y")
	ok(keyX.when() == true and keyY.when(nil) == true, "menu shut: X is Create, Y is Details")
	local list = win.padTabs()
	eq(#list, 3, "and LB / RB step the three tabs (To Learn is a view of Recipes since 2026-12-16)")
	Menu.Open(true, W.nameButton)
	ok(keyX.when() == false, "menu open: X does not press Create under it")
	ok(keyY.when(nil) == false, "nor Y open the details")
	local made = #CRAFTED
	keyX.run()
	eq(#CRAFTED, made, "X run all the same crafts nothing")
	eq(#(win.padTabs()), 0, "and LB / RB have no tab to step to")
	Menu.Close()
	ok(keyX.when() == true and #(win.padTabs()) == 3, "menu shut: they are back")
end, function() Menu.Close() end)

-- ---- L13: someone's linked recipes always say whose they are ----------------------------------------
local notLinked = C_TradeSkillUI.IsTradeSkillLinked
local function Own()
	S.linked = false
	C_TradeSkillUI.IsTradeSkillLinked = notLinked
	Window.Render()
	Flush()
end
Case("L13: someone's linked recipes always say whose they are", function()
	local function Note()
		for _, o in ipairs(ALL) do
			if o.kind == "FontString" and type(o.textValue) == "string" and o.textValue:find("'s Recipes", 1, true) then return o end
		end
	end
	S.linked = true
	C_TradeSkillUI.IsTradeSkillLinked = function() return true, "Bob" end
	Window.Render()
	Flush()
	local note = Note()
	ok(note and note:IsShown() and note.textValue == "Bob's Recipes", "a short name: the owner's note after the profession's")
	C_TradeSkillUI.IsTradeSkillLinked = function() return true, "Bartholomeusz of the Very Long Name" end
	Window.Render()
	Flush()
	note = Note()
	ok(note:IsShown(), "a long name: the note is still there (it was dropped, and nothing said the recipes were not yours)")
	local room = State.HeaderRoom(W.col, 4)
	local name
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o.parent == W.nameButton and o:IsShown() and o.textValue == "Tailoring" then name = o end
	end
	ok(name, "the profession's name shows too")
	local noteW = note.w > 0 and note.w or 6 * #note.textValue
	ok(name.w + 10 + noteW <= room, "and the two fit the header's room: " .. name.w .. " + " .. noteW .. " in " .. room)
	ok(note.w > 0 and note:GetStringHeight() > 14, "the note wraps rather than be cut")
	ok(not cb2:IsVisible(), "someone's recipes: no craft bar")
end, Own)

-- ---- L14: rolled up with nothing to craft is not an empty bar ----------------------------------------
Case("L14: rolled up with nothing to craft is not an empty bar", function()
	Window.SetRolled(true)
	Flush()
	eq(Window.Mode(), "rolled", "your own profession, rolled up")
	S.linked = true
	C_TradeSkillUI.IsTradeSkillLinked = function() return true, "Bob" end
	Window.Render()
	Flush()
	ok(Window.Mode() ~= "rolled", "left rolled up, someone's recipes open: shown unrolled (there is no craft bar to roll up to)")
	ok(W.list:IsVisible(), "their recipes show")
	ok(not Window.TourParts().roll:IsShown(), "and there is no Roll Up button to press")
	ok(Window.TourParts().details:IsShown(), "Details is still there")
	eq(DaylightRecipesDB.win.rolled, true, "the choice is kept")
	Own()
	eq(Window.Mode(), "rolled", "your own profession again: rolled up, as it was left")
	ok(Window.TourParts().roll:IsShown(), "with its button")
	local mode = S.mode
	S.mode = nil
	Window.Render()
	Flush()
	ok(Window.Mode() ~= "rolled", "no profession open: unrolled too")
	S.mode = mode
end, function()
	S.mode = "win"
	Own()
	Window.SetRolled(false)
	Flush()
end)

-- ---- L17: a tour changes nothing that is remembered --------------------------------------------------
Case("L17: a tour changes nothing that is remembered", function()
	Window.SetTab("queue")
	Window.SetRolled(true)
	Flush()
	eq(Window.Mode(), "rolled", "rolled up on the Queue tab")
	Window.ShowForTour()
	ok(Window.Mode() ~= "rolled", "a tour shows the window unrolled")
	eq(Window.TourParts().tab, "recipes", "on its Recipes tab")
	eq(DaylightRecipesDB.win.rolled, true, "without touching the rolled-up choice")
	Window.SetTab("missing")          -- (as a step of the tour does)
	Flush()
	Window.TourDone()
	Flush()
	eq(Window.Mode(), "rolled", "the tour over: rolled up again")
	eq(DaylightRecipesDB.win.tab, "queue", "and the tab remembered is the one the player left")
	Window.SetRolled(false)
	Flush()
	eq(Window.TourParts().tab, "queue", "unrolled: on that tab")
end, function()
	Window.TourDone()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

-- ---- L19: the height lives in the Window Height setting alone -----------------------------------------
Case("L19: the height lives in the Window Height setting alone", function()
	Window.SetHeight(600)
	eq(SETTINGS.winHeight, 600, "a drag writes the setting")
	eq(DaylightRecipesDB.win.h, nil, "and no second copy in the window's saved state")
end, function() Window.SetHeight(560) end)

-- ---- L11: cast times that may be secret are tested for that before anything else looks at them -------
Case("L11: cast times that may be secret are tested for that before anything else looks at them", function()
	local f = assert(io.open(ROOT .. "/Craft.lua", "r"))
	local src = f:read("*a")
	f:close()
	local note = src:match("function Craft%.NoteCast%(run%)(.-)\nend\n")
	ok(note, "Craft.NoteCast is there")
	local secretAt = note:find("secret(from)", 1, true)
	ok(secretAt, "it asks issecretvalue of the cast's start")
	for _, early in ipairs({ "from == nil", "to == nil", "from ~= nil", "to ~= nil" }) do
		ok(not note:find(early, 1, true), "nothing compares them with nil (" .. early .. ")")
	end
	ok(secretAt < note:find("type(from)", 1, true), "the secret test comes before their type is asked")
	ok(secretAt < note:find("to <= from", 1, true), "and before they are compared")
	local rect = src:match("function Craft%.StopRect%(%)(.-)\nend\n")
	ok(rect and not rect:find("left == nil", 1, true), "Craft.StopRect compares nothing with nil either")
	ok(rect:find("secret(left)", 1, true) < rect:find("type(left)", 1, true), "secret first there too")
	-- And with secret numbers the run simply has no cast times: the line moves a cast at a time.
	local wasInfo, wasSecret = UnitCastingInfo, issecretvalue
	local SECRET = {}
	UnitCastingInfo = function() return "x", "x", 1, SECRET, SECRET end
	local run = { castStart = 1, castEnd = 2 }
	Craft.NoteCast(run)
	ok(run.castStart == nil and run.castEnd == nil, "values that are not plain numbers are not kept")
	UnitCastingInfo, issecretvalue = wasInfo, wasSecret
end, function() UnitCastingInfo = function() return "x", "x", 1, NOW * 1000, (NOW + 3) * 1000 end end)

-- ---- L21: a picker's choice wider than the page wraps inside its button --------------------------------
Case("L21: a picker's choice wider than the page wraps inside its button", function()
	local holder = NewObj("Frame", nil, UIParent)
	holder.w = 200
	local d = ns.Doc.New(holder, { pad = 14, width = 200 })
	local words = "Whatever Sells for the Most at the Auction House Today"
	d:Begin()
	d:Pickers({ { label = "Route Goal", keys = { "a" }, values = { a = words }, current = "a" } })
	d:Finish()
	local picker
	for _, o in ipairs(ALL) do
		if rawget(o, "label") and rawget(o, "button") and rawget(o, "chevron") and o.button.text.textValue == words then picker = o end
	end
	ok(picker, "the picker")
	ok(picker.button.w <= 200 - 28, "its button is as wide as the page at most: " .. picker.button.w)
	local text = picker.button.text
	ok(text.w > 0 and text.w <= picker.button.w - 37, "its words have the button's room, less the arrow's")
	ok(text:GetStringHeight() > 14, "and wrap in it")
	ok(picker.button.h >= text:GetStringHeight() + 10, "the button is as tall as they need: " .. picker.button.h)
	ok(picker.h >= picker.button.h + 16, "and the picker as tall as its label and button")
	d:Begin()
	d:Pickers({ { label = "Goal", keys = { "a" }, values = { a = "300" }, current = "a" } })
	d:Finish()
	ok(picker.button.h == 24 and picker.button.text.w == 0, "a short choice in the same picker: the ordinary button again")
end)

-- (The cases' verdict comes at the very end, after the docked pane's own.)

-- ---- the docked pane: its fold tab at the top corner, flush on a host we place ---------------------
do
	local Pane = ns.Pane
	win:Hide()
	local function FoldTab()
		for _, o in ipairs(ALL) do
			if o.kind == "Button" and rawget(o, "__fold") then return o end
		end
	end
	local function Tabs()
		local out = {}
		for _, o in ipairs(ALL) do
			if rawget(o, "tabs") and rawget(o, "search") and rawget(o, "skill") then
				for _, b in ipairs(o.tabs) do if b:IsShown() then out[#out + 1] = b.key end end
				return out, o
			end
		end
		return out
	end
	S.mode = "dui"
	S.recipe = 8762
	-- (The border the tab tucks under: Host.FoldFit's answer, here 2.5; owner 2026-12-15: a fixed 3
	-- left the tab apart from the edge, and its own full border made it all rim.)
	FOLD_SEAM = 2.5
	Pane.Render()
	local tab = FoldTab()
	ok(tab and tab:IsShown(), "the pane has its fold tab")
	local host = tab.parent
	local at = tab.points[1]
	ok(at[1] == "TOPLEFT" and at[2] == host and at[3] == "TOPRIGHT" and at[4] == -2.5 and at[5] == -14,
		"open: at the pane's top corner, on its outer edge, 14 down (never mid-edge), tucked under its whole border")
	ok(tab.__fold.edge == host and tab.__fold.side == "right" and tab.__fold.open == true,
		"open: fitted to the pane's edge, its chevron toward the window (it folds in)")
	Pane.SetFolded(true)
	for _ = 1, 10 do Tick(0.05) end
	at = tab.points[1]
	ok(at[1] == "TOPLEFT" and at[2] == host and at[3] == "TOPLEFT" and at[5] == -14,
		"folded: at the same top corner, on the window's edge")
	eq(at[4], -6 - 2.5, "across Daylight UI's own 6 px gap, tucked under the window's whole border")
	ok(tab.__fold.edge == host:GetParent() and tab.__fold.open == false,
		"folded: fitted to the window's edge (the pane's parent), its chevron away from it")
	Pane.SetFolded(false)
	for _ = 1, 10 do Tick(0.05) end
	local keys, root = Tabs()
	eq(table.concat(keys, " "), "recipe missing route", "the pane's three tabs")
	-- Show Missing Tab off: the pane's Missing tab is gone (on it: back to Recipe), the rest close up.
	for _, b in ipairs(root.tabs) do if b.key == "missing" then b:Click() end end
	Flush()
	ok(Pane.Showing("missing"), "the pane's Missing tab on show")
	SETTINGS.showMissing = false
	Pane.Render()
	keys = Tabs()
	eq(table.concat(keys, " "), "recipe route", "Show Missing Tab off: no Missing tab in the pane")
	ok(Pane.Showing("recipe") and not Pane.ShowingMissing(), "and its Recipe tab shows in its place")
	local route
	for _, b in ipairs(root.tabs) do if b.key == "route" then route = b end end
	ok(route.points[1][2] == root.tabs[1], "Route closes up beside Recipe")
	SETTINGS.showMissing = nil
	Pane.Render()
	keys = Tabs()
	eq(table.concat(keys, " "), "recipe missing route", "on again: the three tabs")
	-- Its Route tab: the route's page, the same as the window's (RoutePage.lua).
	for _, b in ipairs(root.tabs) do if b.key == "route" then b:Click() end end
	Flush()
	ok(Pane.Showing("route"), "the pane's Route tab is on show")
	ok(DocRow("Bolt of Silk Cloth") and DocRow("Queue This Step") == nil, "it draws the step card")
	local queueButton
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o:IsVisible() and strip(o.text.textValue) == "Queue This Step" then queueButton = o end
	end
	ok(queueButton, "with Queue This Step")
	Hover("the pane's Route tab")
	for _, b in ipairs(root.tabs) do if b.key == "recipe" then b:Click() end end
	Flush()
	eq(rawget(root, "pl"), nil, "no Professionally Lost button: nothing hands a tab over")
	-- On DaylightMogul's window the pane is ours to place: flush, no gap.
	local mogul = NewObj("Frame", "DaylightMogulCraft", UIParent)
	Pane.AttachMogul(mogul)
	local pane = DaylightRecipesPane
	ok(pane and pane.points[1][2] == mogul and pane.points[1][3] == "TOPRIGHT" and pane.points[1][4] == 0,
		"on DaylightMogul's window the pane is flush against its right edge")
	S.mode = "mogul"
	Pane.Render()
	Pane.SetFolded(true)
	for _ = 1, 10 do Tick(0.05) end
	tab = FoldTab()
	at = tab.points[1]
	ok(at[2] == pane and at[3] == "TOPLEFT" and at[4] == -2.5 and at[5] == -14, "its fold tab at the top corner, on that same edge")
	ok(tab.__fold.edge == mogul, "folded on DaylightMogul's window: fitted to that window's edge")
	Pane.SetFolded(false)
	for _ = 1, 10 do Tick(0.05) end
	-- A host in Daylight UI's bordered shell: the two share one border line (the border's thickness
	-- from the player's setting, 8 screen pixels on a 1080-high screen here).
	DaylightUI.Style = { GetShell = function(frame) return frame == mogul and { opts = {} } or nil end }
	ns.API.GetSetting = function(scope, path) return scope == "general" and path == "borderPx" and 8 or "circle" end
	GetPhysicalScreenSize = function() return 1920, 1080 end
	Pane.Render()
	local seam = 8 * 768 / 1080
	ok(math.abs(pane.points[1][4] + seam) < 0.001 and pane.points[1][3] == "TOPRIGHT",
		"a host in Daylight UI's shell: the pane tucks in by exactly its border")
	-- A shell with a border of its own (Style.BorderPx, as Daylight UI's own docking asks): that one.
	Case("L20: the pane's seam is the host's own border where its shell has one", function()
		DaylightUI.Style.BorderPx = function(frame) return frame == mogul and 4 or 8 end
		Pane.Render()
		ok(math.abs(pane.points[1][4] + 4 * 768 / 1080) < 0.001, "a host whose shell has its own border: tucked in by that, not the general setting")
		DaylightUI.Style.BorderPx = function() error("changed in a later version") end
		Pane.Render()
		ok(math.abs(pane.points[1][4] + seam) < 0.001, "a BorderPx that raises: the general setting, no error")
	end, function() DaylightUI.Style.BorderPx = nil end)
	DaylightUI.Style = { GetShell = function() return { opts = { noBorder = true } } end }
	Pane.Render()
	eq(pane.points[1][4], 0, "a host with no border: flush, no overlap")
	DaylightUI.Style = nil
	-- An enchant in the pane: its item row as tall as its words need.
	S.recipe = 13503
	Pane.Render()
	ok(Pane.EnchantPart() ~= nil, "an enchant picked: the pane's enchant section shows")
end

-- ---- rolled up: the bar always says what it acts on ---------------------------------------------
-- (From the game: "I currently have an item I can make in the Queue but I don't see it in the roll
-- mode": a bar with Queue, the count, Max and a dim Create, and no word on which recipe.)
-- (The pane's cases above left the pane's mode: the window again, on your own profession.)
S.mode, S.linked = "win", false
Window.SessionStarted()
Flush()
Case("rolled up: the picked recipe is named, and kept across rolling up and unrolling", function()
	ns.Queue.Clear()
	Window.SetTab("recipes")
	Window.Select(8772)                 -- Crimson Silk Belt: none can be made
	Flush()
	Window.SetRolled(true)
	Flush()
	local bar = W.craftBar
	eq(Window.Mode(), "rolled", "rolled up")
	eq(S.recipe, 8772, "the pick is kept by rolling up")
	ok(bar.what:IsShown(), "the bar says what it acts on")
	eq(bar.what.text.textValue, "Crimson Silk Belt", "the picked recipe's name")
	ok(bar.make:IsShown() and bar.make.off, "Create is off: none of it can be made (why it was dim)")
	eq(bar.make.text.textValue, "Create", "and reads Create")
	ok(bar.queue:IsShown() and bar.count:IsShown() and bar.max:IsShown(), "with the Recipes tab's controls")
	ok(win.h > State.HEADER + State.FOOT, "the window is a line taller for the name, not cut for it")
	ok(win.h <= State.HEADER + State.FOOT + 30, "one line")
	Window.Select(8762)                 -- Silk Headband: four can be made
	Flush()
	eq(bar.what.text.textValue, "Silk Headband", "another pick: its name")
	ok(not bar.make.off, "Create is on for one that can be made")
	Window.SetRolled(false)
	Flush()
	eq(S.recipe, 8762, "the pick is kept by unrolling")
	ok(not bar.what:IsShown(), "unrolled, the list shows the pick: no line of the bar's own")
	SizeIs(W.col, DaylightRecipesDB.win.h or 560, "unrolled: its own size again")
	-- A press on the name unrolls onto the Recipes tab.
	Window.SetTab("queue")
	Window.SetRolled(true)
	Flush()
	bar.what:Click()
	Flush()
	ok(Window.Mode() ~= "rolled", "a press on the name unrolls")
	eq(Window.TourParts().tab, "recipes", "onto the Recipes tab")
end, function()
	ns.Queue.Clear()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

Case("rolled up: something queued that can be made is the bar's, with one button that makes it", function()
	ns.Queue.Clear()
	Window.SetTab("recipes")
	Window.Select(8772)                 -- the pick: none can be made
	ns.Queue.Add(8762, 3)               -- queued: Silk Headband x 3 (four can be made)
	ns.Queue.Add(3839, 2)
	Window.SetRolled(true)
	Flush()
	local bar = W.craftBar
	ok(bar.what:IsShown(), "the bar says what it acts on")
	eq(bar.what.text.textValue, "Queue: Silk Headband x 3 · +1 More", "the queue's next, how many, and what waits behind it")
	eq(bar.make.text.textValue, "Craft Next", "one button: Craft Next")
	ok(bar.make:IsShown() and not bar.make.off, "which is on, though the picked recipe can't be made")
	ok(not bar.queue:IsShown() and not bar.count:IsShown() and not bar.max:IsShown() and not bar.plus:IsShown(),
		"the pick's controls give way")
	ok(not bar.queued:IsShown(), "and the bare count of the queue: the line says it")
	SizeIs(W.col, State.HEADER + State.FOOT, "still one row: the name sits beside the button")
	eq(S.recipe, 8772, "the pick is not changed by it")
	eq(win.padKeys[2].label(), "Craft Next", "a controller's X reads Craft Next")
	local n = #CRAFTED
	bar.make:Click()
	eq(#CRAFTED, n + 1, "a press makes")
	eq(CRAFTED[#CRAFTED][1], 8762, "the queue's next, not the pick")
	eq(CRAFTED[#CRAFTED][2], 3, "as many as are queued of it")
	-- More queued than can be made: what can be made.
	ns.Queue.Clear()
	ns.Queue.Add(8762, 9)
	Window.Render()
	Flush()
	eq(bar.what.text.textValue, "Queue: Silk Headband x 9", "nine queued, nothing behind")
	bar.make:Click()
	eq(CRAFTED[#CRAFTED][2], 4, "four can be made: four are, as the Queue tab's Craft Next does")
	-- A press on the line unrolls onto the Queue tab.
	bar.what:Click()
	Flush()
	ok(Window.Mode() ~= "rolled", "a press on the line unrolls")
	eq(Window.TourParts().tab, "queue", "onto the Queue tab")
end, function()
	ns.Queue.Clear()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

Case("rolled up: the queue's next short of materials says so; a later one is not made in its place", function()
	ns.Queue.Clear()
	Window.SetTab("recipes")
	Window.Select(8762)
	ns.Queue.Add(8772, 2)               -- next: Crimson Silk Belt, none can be made
	ns.Queue.Add(8762, 1)               -- behind it: one that can
	Window.SetRolled(true)
	Flush()
	local bar = W.craftBar
	ok(bar.what.text.textValue:find("Queue: Crimson Silk Belt x 2 · +1 More", 1, true), "the queue's next is named, in its order")
	ok(bar.what.text.textValue:find("Short of Materials", 1, true), "and the bar says you are short of materials for it")
	ok(bar.make:IsShown() and bar.make.off, "Craft Next is off")
	local n = #CRAFTED
	bar.make.scripts.OnClick(bar.make)
	eq(#CRAFTED, n, "a press on it makes nothing: the entry behind is not made in its place")
	ok(win.padKeys[2].when() == false, "a controller's X is not offered for a button that is off")
	-- With nothing picked at all, the queue alone gives the window something to roll up to.
	S.recipe = nil
	ns.Queue.Clear()
	ns.Queue.Add(8762, 1)
	Window.Render()
	Flush()
	eq(Window.Mode(), "rolled", "nothing picked, something queued: still rolled up")
	eq(bar.what.text.textValue, "Queue: Silk Headband x 1", "on the queue's next")
end, function()
	ns.Queue.Clear()
	S.recipe = 8762
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

Case("rolled up: during a run the status names the recipe, and Stop is where it was", function()
	ns.Queue.Clear()
	Window.SetTab("recipes")
	Window.Select(8762)
	ns.Queue.Add(8762, 2)
	Window.SetRolled(true)
	Flush()
	local bar = W.craftBar
	bar.make:Click()
	Fire("UNIT_SPELLCAST_START", "player", "cast-9", 8762)
	Flush()
	ok(Craft.Making() ~= nil, "a run is under way")
	ok(bar.stop:IsShown() and bar.status:IsShown(), "Stop and the status")
	ok(bar.status.textValue:find("Silk Headband", 1, true) and bar.status.textValue:find("Making 1 of 2", 1, true),
		"the status names what is being made: " .. tostring(bar.status.textValue))
	ok(not bar.what:IsShown() and not bar.make:IsShown(), "no Craft Next under a run")
	Tick()
	ok(State.SameRect(Craft.RectOf(bar.stop), Craft.StopRect()), "the secure Stop is over the Stop")
	ok(win.padFirst() == bar.stop, "a controller starts on Stop")
	Craft.Cancel()
	Flush()
end, function()
	if Craft.Making() then Craft.Cancel() end
	ns.Queue.Clear()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

Case("rolled up: a long name wraps, and the window grows for it rather than cut it", function()
	ns.Queue.Clear()
	Window.SetTab("recipes")
	Window.Select(13503)                -- "Enchant Weapon - Lesser Striking With a Very Long Name Indeed"
	Window.SetRolled(true)
	Flush()
	local bar = W.craftBar
	ok(bar.what:IsShown() and bar.what.text.textValue:find("Very Long Name Indeed", 1, true), "the whole name")
	ok(bar.what.text.w <= W.col - 2 * State.PAD + 1, "no wider than the column")
	ok(bar.what.h >= bar.what.text:GetStringHeight(), "as tall as its lines")
	ok(win.h >= State.HEADER + State.FOOT + bar.what.text:GetStringHeight(), "and the window is taller by them")
	-- Queued: beside the button, wrapped in the room left of it.
	ns.Queue.Add(13503, 2)
	Window.Render()
	Flush()
	ok(bar.what.text.textValue:find("Queue: Enchant Weapon", 1, true), "queued: named on the bar")
	ok(bar.what.text.w <= W.col - 2 * State.PAD - bar.make.w - 12 + 1, "in the room beside the button")
	ok(bar.what.text.w + bar.make.w < W.col, "the two do not meet")
end, function()
	ns.Queue.Clear()
	S.recipe = 8762
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Flush()
end)

-- ---- the craft amount belongs to its recipe or queue entry -----------------------------------------
-- (Owner, 2026-12-11: 20 Bolt of Woolen Cloth queued and made, then the next entry, 10 Colorful Kilt:
-- the count box still said 20, and Create asked the game for 20.)
do
local BOLT, KILT, THIRD = 3839, 8762, 8772
local ENCHANT = 13503
local bar = W.craftBar
local function PageButton(text)
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o:IsVisible() and strip(o.text.textValue) == text then return o end
	end
end
local function Last() local c = CRAFTED[#CRAFTED] return c and (c[1] .. " x " .. c[2]) end
-- A run carried out: `n` casts land, the bags updated as the game does.
local function Cast(spell, n)
	for _ = 1, n do
		Fire("UNIT_SPELLCAST_START", "player", "cast", spell)
		Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
	end
	Flush()
end
local cans = {}
local function Fresh()
	for _, id in ipairs({ BOLT, KILT, THIRD, ENCHANT }) do cans[id] = cans[id] or byID[id].can byID[id].can = 99 end
	S.mode, S.linked, S.line = "win", false, 197
	ns.Queue.Clear()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Window.Select(THIRD)
	Flush()
end
local function Done()
	if Craft.Making() then Craft.Cancel() end
	for id, can in pairs(cans) do byID[id].can = can end
	S.line = 197
	ns.Queue.Clear()
	Window.SetRolled(false)
	Window.SetTab("recipes")
	Window.Select(KILT)
	Flush()
end

Case("amount: 20 bolts made, then the queue's 10 kilts: the box says 10, and 10 are asked for", function()
	Fresh()
	Window.Select(BOLT)
	Flush()
	bar.count:SetText("20")
	bar.queue:Click()
	Window.Select(KILT)
	Flush()
	bar.count:SetText("10")
	bar.queue:Click()
	Window.Select(BOLT)
	Flush()
	eq(bar.count.textValue, "20", "the bolts picked: their 20")
	bar.make:Click()
	eq(Last(), BOLT .. " x 20", "20 bolts asked for")
	Cast(BOLT, 20)
	ok(Craft.Making() == nil, "the run is over")
	Window.Select(KILT)
	Flush()
	eq(bar.count.textValue, "10", "the kilts picked from the list: 10, not the bolts' 20")
	Window.Select(BOLT)
	Flush()
	eq(bar.count.textValue, "1", "the bolts again, all made: 1")
	Window.SetTab("queue")
	Flush()
	DocRow("Silk Headband x 10"):Click()
	Flush()
	eq(bar.count.textValue, "10", "the kilts picked from the Queue tab: 10")
	bar.make:Click()
	eq(Last(), KILT .. " x 10", "and 10 are asked for")
end, Done)

Case("amount: typed on one recipe, it isn't the next one's", function()
	Fresh()
	Window.Select(BOLT)
	Flush()
	bar.count:SetText("20")
	Window.Render()
	Flush()
	eq(bar.count.textValue, "20", "typed: stands for the recipe it was typed for")
	Window.Select(KILT)
	bar.make:Click()             -- (pressed before the next draw)
	eq(Last(), KILT .. " x 1", "another recipe: 1, even before the window draws again")
	Craft.Cancel()
	Flush()
	eq(bar.count.textValue, "1", "and the box says 1")
	S.recipe = BOLT              -- (picked without Window.Select: the list's first recipe, another window)
	Window.Render()
	eq(bar.count.textValue, "1", "nothing of the last pick's amount left")
end, Done)

Case("amount: a stopped run leaves the entry's remaining count, shown and made", function()
	Fresh()
	ns.Queue.Add(BOLT, 20)
	Window.SetTab("queue")
	Flush()
	PageButton("Craft Next: Bolt of Silk Cloth x 20"):Click()
	eq(Last(), BOLT .. " x 20", "Craft Next: the entry's 20")
	Cast(BOLT, 8)
	eq(bar.status.textValue, "Making 9 of 20", "the run counts up for the craft running")
	Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast", BOLT)
	Flush()
	ok(DocRow("Bolt of Silk Cloth x 12"), "12 left in the queue")
	ok(PageButton("Craft Next: Bolt of Silk Cloth x 12"), "and on Craft Next")
	DocRow("Bolt of Silk Cloth x 12"):Click()
	Flush()
	eq(bar.count.textValue, "12", "picked: 12 in the box")
	-- The game's repeat ending early (materials out partway): the same.
	bar.make:Click()
	Cast(BOLT, 5)
	Fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
	Flush()
	eq(bar.count.textValue, "7", "materials out after 5: 7 left")
	-- Made from a typed amount, the queue's count follows too.
	bar.count:SetText("3")
	bar.make:Click()
	eq(Last(), BOLT .. " x 3", "3 typed: 3 made")
	Cast(BOLT, 3)
	eq(bar.count.textValue, "4", "then the entry's 4 left")
end, Done)

Case("amount: what can't all be made is shown as what will be", function()
	Fresh()
	byID[BOLT].can = 6
	Window.Select(BOLT)
	Flush()
	bar.count:SetText("20")
	Window.Render()
	eq(bar.make.text.textValue, "Create x 6", "20 typed, materials for 6: Create says 6")
	bar.make:Click()
	eq(Last(), BOLT .. " x 6", "and asks for 6")
	Craft.Cancel()
	ns.Queue.Add(BOLT, 9)
	Window.SetRolled(true)
	Flush()
	ok(bar.what.text.textValue:find("x 9", 1, true), "rolled up: 9 queued")
	eq(bar.make.text.textValue, "Craft Next x 6", "its button says the 6 it makes")
	bar.make:Click()
	eq(Last(), BOLT .. " x 6", "6 asked for")
	Craft.Cancel()
	Window.SetRolled(false)
	-- An enchant with no item kept: the game asks for one, once.
	Window.Select(ENCHANT)
	Flush()
	bar.count:SetText("5")
	Window.Render()
	eq(bar.make.text.textValue, "Enchant x 1", "no item kept: one at a time, said")
	ns.Queue.Clear()
	ns.Queue.Add(ENCHANT, 5)
	Window.SetTab("queue")
	Flush()
	local words = "Craft Next: " .. byID[ENCHANT].name .. " x 1"
	ok(PageButton(words), "the Queue tab says 1 too")
	PageButton(words):Click()
	eq(Last(), ENCHANT .. " x 1", "and 1 is asked for")
end, Done)

Case("amount: Craft Next works out its count at the press", function()
	Fresh()
	ns.Queue.Add(BOLT, 20)
	Window.SetTab("queue")
	Flush()
	local b = PageButton("Craft Next: Bolt of Silk Cloth x 20")
	ns.Queue.List()[1].count = 4      -- (made or trimmed since it was drawn)
	b:Click()
	eq(Last(), BOLT .. " x 4", "4 left now: 4, not the 20 drawn")
	Craft.Cancel()
end, Done)

Case("amount: the same recipe queued twice: each entry its own count", function()
	Fresh()
	ns.Queue.Add(BOLT, 5)
	ns.Queue.Add(BOLT, 12, { route = { line = 197, from = 150, to = 999 } })
	eq(#ns.Queue.List(), 2, "two entries")
	Window.SetTab("queue")
	Flush()
	DocRow("Bolt of Silk Cloth x 12"):Click()
	Flush()
	eq(bar.count.textValue, "12", "the second entry picked: its 12")
	bar.make:Click()
	eq(Last(), BOLT .. " x 12", "12 asked for")
	Cast(BOLT, 2)
	eq(ns.Queue.List()[1].count, 5, "the first entry is untouched")
	eq(ns.Queue.List()[2].count, 10, "the one being made counts down")
end, Done)

Case("queue: the row menu acts on the entry it was opened on", function()
	Fresh()
	ns.Queue.Add(BOLT, 1)
	ns.Queue.Add(KILT, 10)
	ns.Queue.Add(THIRD, 2)
	Window.SetTab("queue")
	Flush()
	local entryRow = DocRow("Silk Headband x 10")
	entryRow.scripts.OnClick(entryRow, "RightButton")
	local menu = MENU
	ns.Queue.Made(BOLT)               -- (the first entry is finished while the menu is open)
	menu.onPick("remove")
	eq(#ns.Queue.List(), 1, "one entry left")
	eq(ns.Queue.List()[1].spell, THIRD, "the kilts went, not the entry that took their place")
end, Done)

Case("amount: a number typed relabels Create at once", function()
	Fresh()
	byID[KILT].can = 6
	Window.Select(KILT)
	Flush()
	eq(bar.make.text.textValue, "Create", "1: Create")
	bar.count:SetText("9")
	bar.count.scripts.OnTextChanged(bar.count, true)
	eq(bar.make.text.textValue, "Create x 6", "9 typed, materials for 6")
	bar.count:SetText("5")
	bar.count.scripts.OnTextChanged(bar.count, true)
	eq(bar.make.text.textValue, "Create", "5 typed: 5, as the box says")
	bar.max:Click()
	eq(bar.count.textValue, "6", "Max: 6")
	Window.Select(THIRD)
	Flush()
	eq(bar.count.textValue, "1", "Max isn't the next recipe's either")
end, Done)

-- (The docked pane beside Daylight UI's own window: its enchant section has a count box of its own.)
local targetWas, SECOND = Craft.EnchantTarget, 13999
Case("amount: the docked pane's enchant count is the picked enchant's own", function()
	Fresh()
	byID[SECOND] = { id = SECOND, name = "Enchant Boots", cat = 3, rd = 2, can = 99, enchant = true }
	Craft.EnchantTarget = function() return { guid = "g", location = {}, name = "Boots" } end
	S.mode, S.recipe = "dui", ENCHANT
	ns.Pane.Render()
	local part = ns.Pane.EnchantPart()
	ok(part and part.count:IsShown(), "an item in the slot: the count shows")
	part.count:SetText("20")
	ns.Pane.Render()
	eq(part.count.textValue, "20", "typed: stands")
	S.recipe = SECOND
	ns.Pane.Render()
	eq(part.count.textValue, "1", "another enchant: 1, not the last one's 20")
	part.make:Click()
	eq(Craft.Making().count, 1, "and one is made")
end, function()
	Craft.EnchantTarget = targetWas
	byID[SECOND] = nil
	S.mode = "win"
	S.recipe = KILT
	Done()
end)

-- ---- the Queue tab's Profession menu ---------------------------------------------------------------
-- Two professions' entries: Tailoring (197, the open one) and Alchemy (171).
local CURE, MANA = 900171, 900172
local function Two()
	Fresh()
	rawset(ns, "Recipes", { [CURE] = { 171, { 1, 2, 3, 4 }, {}, { 1, 1 } }, [MANA] = { 171, { 1, 2, 3, 4 }, {}, { 1, 1 } },
		[BOLT] = { 197, { 1, 2, 3, 4 }, {}, { 1, 1 } }, [KILT] = { 197, { 1, 2, 3, 4 }, {}, { 1, 1 } } })
	ns.Queue.SetView(nil)
	ns.Queue.Add(BOLT, 20)
	ns.Queue.Add(CURE, 3)
	ns.Queue.Add(KILT, 10)
	Window.SetTab("queue")
	Flush()
end
local recipesWas = rawget(ns, "Recipes")
local function TwoDone()
	ns.Queue.SetView(nil)
	rawset(ns, "Recipes", recipesWas)
	Done()
end
local function Pick(key)
	for _, o in ipairs(ALL) do
		if rawget(o, "chevron") and rawget(o, "button") and o:IsVisible() and strip(o.label.textValue) == "Profession" then
			o.button:Click()
			if key then MENU.onPick(key) Flush() end
			return strip(o.button.text.textValue)
		end
	end
end
local function Shows(text)
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and strip(o.textValue) == text then return true end
	end
	return false
end
local function TabWords()
	for _, b in ipairs(Window.TourParts().tabs) do if b.key == "queue" then return strip(b.text.textValue) end end
end

Case("queue: the open profession's entries alone are listed, counted and crafted; the rest is named", function()
	Two()
	eq(Pick(), "Tailoring (2)", "the open profession, with its count")
	eq(table.concat(MENU.keys, " "), "197 171 all", "every profession queued, and all")
	eq(MENU.values["171"], "Alchemy (1)", "each with its count")
	eq(MENU.values.all, "All Professions (3)", "all of them")
	eq(TabWords(), "Queue (2)", "the tab counts the same two")
	ok(DocRow("Bolt of Silk Cloth x 20") and DocRow("Silk Headband x 10"), "Tailoring's two listed")
	local n = 0
	for _, o in ipairs(ALL) do if o.kind == "Button" and rawget(o, "left") and o:IsVisible() and strip(o.left.textValue):find(" x %d+$") then n = n + 1 end end
	eq(n, 2, "and nothing else")
	ok(Shows("Also Queued: Alchemy (1)"), "Alchemy's is named: not gone")
	ok(PageButton("Clear Tailoring") and not PageButton("Clear All"), "Clear says whose")
	ok(Shows("Materials for Tailoring"), "and so do the materials")
	-- Move Down steps past the hidden entry, which stays where it is.
	ns.Queue.Move(ns.Queue.List()[1], 1, 197)
	local q = ns.Queue.List()
	ok(q[1].spell == KILT and q[2].spell == CURE and q[3].spell == BOLT, "moved past the one not on show")
	PageButton("Clear Tailoring"):Click()
	Flush()
	eq(#ns.Queue.List(), 1, "Clear Tailoring leaves")
	eq(ns.Queue.List()[1].spell, CURE, "Alchemy's entry")
	ok(Shows("Nothing queued for Tailoring.") and Shows("Also Queued: Alchemy (1)"), "and the page says where the rest is")
end, TwoDone)

Case("queue: another profession picked, all of them, and the open one again once it changes", function()
	Two()
	Pick("171")
	eq(Pick(), "Alchemy (1)", "Alchemy picked")
	eq(TabWords(), "Queue (1)", "its count")
	ok(not PageButton("Craft Next: Bolt of Silk Cloth x 20") and not PageButton("Craft Next"), "no Craft Next for a profession that isn't open")
	ok(PageButton("Open Alchemy"), "Open Alchemy instead")
	ok(PageButton("Clear Alchemy"), "Clear Alchemy")
	Pick("all")
	eq(TabWords(), "Queue (3)", "All Professions: all three")
	ok(PageButton("Clear All"), "Clear All")
	ok(PageButton("Craft Next: Bolt of Silk Cloth x 20"), "Craft Next is the open profession's")
	Pick("171")
	S.line = 171
	Window.Render()
	Flush()
	S.line = 197
	Window.Render()
	Flush()
	eq(Pick(), "Tailoring (2)", "the profession changed: the open one's again")
end, TwoDone)

Case("amount: 20 queued by hand of the route step's recipe are 20; a route's entry and a typed one stop at the step", function()
	Two()
	PageButton("Craft Next: Bolt of Silk Cloth x 20"):Click()
	eq(Last(), BOLT .. " x 20", "queued by hand: the 20 queued, though the route's step needs 12")
	Craft.Cancel()
	ns.Queue.Clear()
	ns.Queue.Add(BOLT, 20, { route = { line = 197, from = 1, to = 999 } })
	Flush()
	PageButton("Craft Next: Bolt of Silk Cloth x 12"):Click()
	eq(Last(), BOLT .. " x 12", "queued by the route: the step's 12")
end, TwoDone)

Case("queue: a route's entries land under their own profession; other readers keep the whole queue", function()
	Two()
	ns.Queue.Add(MANA, 4, { route = { line = 197, from = 1, to = 999 } })
	eq(#ns.Queue.Of(171), 2, "an Alchemy recipe from Tailoring's route: under Alchemy")
	eq(#ns.Queue.Of(197), 2, "not Tailoring")
	eq(ns.Queue.Count(), 4, "the whole queue counted")
	local all, sum = ns.Queue.Needs(), {}
	for _, items in pairs(ns.Queue.NeedsByLine()) do for id, n in pairs(items) do sum[id] = (sum[id] or 0) + n end end
	for id, n in pairs(all) do eq(sum[id], n, "the professions' materials add up to the strips': " .. id) end
	-- Rolled up: what waits behind is this profession's.
	Window.SetRolled(true)
	Flush()
	eq(bar.what.text.textValue, "Queue: Bolt of Silk Cloth x 20 \194\183 +1 More", "one more of Tailoring's")
end, TwoDone)
end

-- ---- 3.0.1: a profession's row opens it by its spell -------------------------------------------------
-- Cooking and First Aid did not open from the menu: it asked the game by skill line. A row now
-- carries the profession's spell and a secure button over it casts that, as the game's tabs do.
local realProfessions, realProfessionInfo = GetProfessions, GetProfessionInfo
local realOpen = C_TradeSkillUI.OpenTradeSkill
Case("3.0.1: a profession's row opens it by its spell", function()
	local asked = {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	-- (As this client lists them: two primaries, then First Aid, Fishing, Cooking.)
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 4 then return "First Aid", 9, 79, 150, 0, 60, 129 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	ns.LINES[185], ns.LINES[129] = true, true
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot, bank)
		if bank ~= 0 then error("the player's spell bank") end
		return { spellID = 5000 + slot }
	end }
	-- (Herbalism's and Fishing's spells show no crafting window.)
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 5021 and spell ~= 5031 end
	local function RowOf(name)
		local found
		for _, o in ipairs(ALL) do
			if rawget(o, "more") and o:IsVisible() and strip(o.name.textValue) == name then found = o end
		end
		return found
	end
	Menu.Open(true, W.nameButton)
	ok(Menu.Shown(), "the menu is open")
	local cooking, aid, tailoring, herbs = RowOf("Cooking"), RowOf("First Aid"), RowOf("Tailoring"), RowOf("Herbalism")
	ok(cooking and aid and tailoring and herbs, "Cooking and First Aid are listed with the others")
	eq(cooking.cast, 5041, "Cooking's row carries its spell: the first in its part of the spellbook")
	eq(aid.cast, 5061, "and First Aid's row its own")
	eq(tailoring.cast, nil, "the profession open now has none: casting it again would close it")
	eq(herbs.cast, nil, "a gathering profession has none")
	-- The mouse on Cooking's row: the secure button comes over it, set to that spell.
	cooking.left, cooking.bottom, cooking.w, cooking.h = 300, 500, 206, 34
	cooking.more.left, cooking.more.bottom = 480, 507
	W.menuList.left, W.menuList.bottom, W.menuList.h = 300, 200, 400
	cooking.scripts.OnEnter(cooking)
	local cast = _G.DaylightRecipesMenuCast
	ok(cast and cast:IsShown(), "a secure button is over the row")
	ok(rawget(cast, "secure") and cast.parent == cooking, "the game's own kind, the row's child while over it (2026-12-10)")
	eq(cast.attrs.type1, "spell", "a left click casts a spell")
	eq(cast.attrs.spell, 5041, "Cooking's")
	eq(cast.px, 300, "at the row's left")
	eq(cast.py, 500, "and bottom")
	eq(cast.h, 34, "as tall as the row")
	eq(cast.w, 178, "and as wide as the row left of its More button")
	ok(cast.level > cooking.level, "over the row")
	eq(cast:GetFrameStrata(), W.menu.parent:GetFrameStrata(), "in the menu's own layer")
	-- The click: the game casts (its own handler), then ours closes the menu. Nothing is asked by line.
	cast.scripts.PreClick(cast, "LeftButton")
	cast.scripts.PostClick(cast, "LeftButton")
	ok(not Menu.Shown(), "the click closes the menu")
	ok(not cast:IsShown(), "and puts the button away")
	eq(#asked, 0, "the game was not asked by skill line")
	-- A row scrolled half out of the list: only the part on show takes the click.
	Menu.Open(true, W.nameButton)
	cooking = RowOf("Cooking")
	cooking.left, cooking.bottom, cooking.w, cooking.h = 300, 190, 206, 34
	cooking.scripts.OnEnter(cooking)
	eq(cast.py, 200, "a row half under the list's foot: the button stops at the foot")
	eq(cast.h, 24, "and covers what shows")
	-- A right-click on it: the row's More menu, and the button out of its way.
	MENU = nil
	cast.scripts.PreClick(cast, "RightButton")
	cast.scripts.PostClick(cast, "RightButton")
	ok(MENU and table.concat(MENU.keys, " ") == "link", "a right-click opens Cooking's More menu")
	ok(not cast:IsShown(), "with the button put away")
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	-- The mouse leaves it: away. A row with no spell: none.
	cooking.scripts.OnEnter(cooking)
	ok(cast:IsShown(), "back on the row: back")
	cast.scripts.OnLeave(cast)
	ok(not cast:IsShown(), "the mouse leaves it: away")
	cooking.scripts.OnEnter(cooking)
	tailoring = RowOf("Tailoring")
	tailoring.scripts.OnEnter(tailoring)
	ok(not cast:IsShown(), "on the open profession's row there is none")
	-- A controller's A on the row: the same spell through Daylight UI's secure key.
	local keyA = win.padKeys[1]
	eq(keyA.key, "A", "the window's A")
	local attrs = keyA.secure(cooking)
	ok(attrs and attrs.type == "spell" and attrs.spell == 5041, "A on Cooking's row casts its spell")
	eq(keyA.secure(tailoring), nil, "A on the open profession's row is the row's own press")
	eq(keyA.label(), nil, "and the hint is Daylight UI's own Select")
	-- The game opens the profession: the menu closes by itself (a controller's A has no click of ours).
	Fire("TRADE_SKILL_SHOW")
	ok(not Menu.Shown(), "the profession opening closes the menu")
	eq(keyA.label(), "Stop", "menu shut: A is Stop's again")
	-- A fight starts with the button out: it is put away at once, and never touched in the fight.
	Menu.Open(true, W.nameButton)
	cooking = RowOf("Cooking")
	cooking.left, cooking.bottom, cooking.w, cooking.h = 300, 500, 206, 34
	cooking.scripts.OnEnter(cooking)
	ok(cast:IsShown(), "out again")
	Fire("PLAYER_REGEN_DISABLED")
	ok(not cast:IsShown(), "a fight starts: put away")
	FIGHT = true
	cooking.scripts.OnEnter(cooking)          -- (the strict stand-in raises on any protected call now)
	ok(not cast:IsShown(), "in a fight it stays away")
	eq(Menu.PadCast(cooking), nil, "and A has no spell")
	local before = #asked
	cooking:Click()
	-- (5.2.0: by line the game opened Fishing for Cooking. Never asked; Cooking's page instead.)
	eq(#asked, before, "in a fight the row's own click never asks the game for Cooking by line")
	ok(not Menu.Shown(), "and closes the menu")
	FIGHT = false
end, function()
	FIGHT = false
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	Menu.Close()
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.OpenTradeSkill = realOpen
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185], ns.LINES[129] = nil, nil
	W.menuList.left, W.menuList.bottom, W.menuList.h = nil, nil, 0
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 5.3.0: the Professions page carries everything the "more" menu did --------------------------
-- Your professions, and a button each to Alts, Cooldowns, Tracking and Camping: from the window as it
-- stands and from a rolled-up one (the page unrolls it). (Was 3.0.1's "the menu carries everything
-- the old sidebar did": the dropdown held them until 5.3.0.)
local function PageButton(text)
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o:IsVisible() and o.scripts.OnClick and not rawget(o, "left")
			and strip(o.text.textValue or "") == text then return o end
	end
end
Case("5.3.0: the Professions page carries everything the more menu did", function()
	local function Look(what)
		eq(W.gather, W.PROFS, what .. ": the Professions page is on show")
		ok(not Menu.Shown(), what .. ": and no dropdown")
		ok(DocRow("Tailoring") and DocRow("Herbalism") and DocRow("Fishing"), what .. ": your professions, a card each")
		-- (Owner 2026-12-10: Alts are in the Character picker, tracking on the cards, Camping and
		-- Gathering on the title bar: no buttons for them here. Cooldowns has no other way in.)
		for _, word in ipairs({ "Alts", "Tracking", "Camping", "Gathering" }) do
			ok(not PageButton(word), what .. ": no button to " .. word)
		end
		ok(PageButton("Cooldowns"), what .. ": a button to Cooldowns")
		PageButton("Cooldowns"):Click()
		ok(W.gather == W.COOLS, what .. ": a press on Cooldowns shows its page")
		Window.OpenProfession(197, 197)
		Flush()
	end
	W.chipMore:Click()
	Look("the window open")
	Window.SetTab("recipes")
	Window.SetRolled(true)
	Flush()
	eq(Window.Mode(), "rolled", "rolled up")
	W.chipMore:Click()
	ok(Window.Mode() ~= "rolled", "the page unrolls the window")
	Look("from a rolled-up window")
end, function()
	Menu.Close()
	Window.SetRolled(false)
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 5.3.0: the Professions page: the game's professions book as a page ------------------------------
-- (Owner, 2026-12-10.) The cards come from GetProfessions / GetProfessionInfo in the book's order
-- (Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:20-27: the two primary ones, then
-- Cooking, Fishing, First Aid; one not learned shows the game's own words for it), each rank from
-- C_TradeSkillUI.GetProfessionInfoBySkillLineID with GetProfessionInfo's when that says 0 / 0
-- (:29-41). A card's spells are its spellbook items after spellOffset, passive ones left out, each
-- cast by the secure button over its row ({ type = "spell", spell = its ID }); none in a fight.
-- A primary card has the X that unlearns it. The Character picker shows an alt's cards, read-only,
-- and a press on one shows that alt's recipes (Window.ShowAlt).
local function TextShown(text)
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and strip(o.textValue or "") == text then return o end
	end
end
local function RowY(r) return -(r.points[1] and r.points[1][5] or 0) end
Case("5.3.0: the Professions page: the game's professions book as a page", function()
	PROFESSIONS_SECOND_PROFESSION, PROFESSIONS_MISSING_PROFESSION = "Second Profession", "Visit a profession trainer."
	PROFESSIONS_COOKING, PROFESSIONS_COOKING_MISSING = "Cooking", "Visit a trainer to learn cooking."
	PROFESSIONS_FISHING, PROFESSIONS_FISHING_MISSING = "Fishing", "Visit a trainer to learn fishing."
	PROFESSIONS_FIRST_AID, PROFESSIONS_FIRST_AID_MISSING = "First Aid", "Visit a trainer to learn first aid."
	-- Tailoring (open), Herbalism with two spells after its offset 20 (Find Herbs, and a passive one),
	-- Fishing, Cooking with its spell at offset 40; no First Aid.
	GetProfessions = function() return 1, 2, nil, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 2 then return "Herbalism", 7, 96, 150, 2, 20, 182 end
		if i == 5 then return "Cooking", 10, 153, 225, 1, 40, 185 end
		return realProfessionInfo(i)
	end
	ns.LINES[185] = true
	Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1, FutureSpell = 2 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot, bank)
		if bank ~= 0 then error("the player's spell bank") end
		if slot == 21 then return { spellID = 2383, name = "Find Herbs", iconID = 11, itemType = 1, isPassive = false } end
		if slot == 22 then return { spellID = 5022, name = "Lifeblood", iconID = 12, itemType = 1, isPassive = true } end
		return { spellID = 5000 + slot, name = "Spell " .. (5000 + slot), iconID = 13, itemType = 1, isPassive = false }
	end, IsSpellKnown = function() return false end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 2383 and spell ~= 5022 and spell ~= 5031 end
	-- (The book's rank call answers for Tailoring; 0 / 0 for the rest, which then read GetProfessionInfo.)
	C_TradeSkillUI.GetProfessionInfoBySkillLineID = function(line)
		if line == 197 then return { skillLevel = 190, maxSkillLevel = 225 } end
		return { skillLevel = 0, maxSkillLevel = 0 }
	end
	local realTrack, realSet = C_Minimap.GetTrackingInfo, C_Minimap.SetTracking
	local turned = {}
	C_Minimap.GetTrackingInfo = function() return { name = "Find Herbs", texture = 11, active = false, spellID = 2383 } end
	C_Minimap.SetTracking = function(index, on) turned[#turned + 1] = { index, on } end
	Menu.Fresh()
	W.chipMore:Click()
	Flush()
	eq(W.gather, W.PROFS, "the more chip opens the Professions page")
	ok(not Menu.Shown(), "not a dropdown")
	-- The cards, top to bottom, as the book lays them out.
	local cards = {}
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "profKey") and o:IsVisible() then cards[#cards + 1] = o end
	end
	table.sort(cards, function(x, y) return RowY(x) < RowY(y) end)
	local names = {}
	for _, c in ipairs(cards) do names[#names + 1] = strip(c.left.textValue) end
	eq(table.concat(names, " | "), "Tailoring | Herbalism | Cooking | Fishing", "a card per profession: the primary ones, then Cooking, Fishing")
	ok(TextShown("First Aid") and TextShown("Visit a trainer to learn first aid."), "First Aid not learned: the game's words for it")
	ok(not TextShown("Visit a trainer to learn cooking."), "Cooking learned: no such words for it")
	eq(strip(DocRow("Tailoring").right.textValue), "190 / 225", "Tailoring's rank from the book's call")
	eq(strip(DocRow("Herbalism").right.textValue), "96 / 150", "Herbalism's from GetProfessionInfo, the call saying 0 / 0")
	-- Its spells: Find Herbs, cast by the secure button; the passive one is not a row.
	local herbs = DocRow("Find Herbs")
	ok(herbs ~= nil, "Herbalism's card has Find Herbs")
	ok(DocRow("Lifeblood") == nil, "and no row for its passive spell")
	eq(strip(herbs.right.textValue), "Off", "its tracking, off")
	local act = herbs.padSecure and herbs.padSecure()
	ok(act and act.type == "spell" and act.spell == 2383, "its secure action casts Find Herbs (2383)")
	local o = herbs.parent
	while o and o.kind ~= "ScrollFrame" do o = o.parent end
	if o then o.h = 600 end
	herbs.scripts.OnEnter(herbs)
	local s = ns.SecureOver.Frame()
	ok(ns.SecureOver.Over(herbs), "the mouse on it: the secure button over it")
	ok(s and rawget(s, "secure") and s.parent == herbs, "the game's own kind, the row's child")
	eq(s.attrs.type1, "spell", "a left click casts a spell")
	eq(s.attrs.spell1, 2383, "Find Herbs")
	herbs.scripts.OnLeave(herbs)
	-- A card opens its profession by its spell (as its title bar chip), the open one by its own click.
	local cook = DocRow("Cooking")
	act = cook.padSecure and cook.padSecure()
	ok(act and act.type == "spell" and act.spell == 5041, "Cooking's card casts Cooking (its first spell, 5041)")
	eq(DocRow("Tailoring").padSecure(), nil, "the open profession's card casts nothing (it would close it)")
	eq(DocRow("Herbalism").padSecure(), nil, "a gathering one has no spell to open it")
	-- The X: a primary card's, never a secondary one's.
	ok(DocRow("Tailoring").unlearnX and DocRow("Tailoring").unlearnX:IsVisible(), "Tailoring has an Unlearn X")
	ok(DocRow("Herbalism").unlearnX ~= nil, "so does Herbalism")
	eq(cook.unlearnX, nil, "Cooking has none")
	local realPadOn = ns.Pad.On
	ns.Pad.On = function() return false end
	DocRow("Tailoring").unlearnX:Click()
	ok(Menu.UnlearnBox():IsShown(), "the X asks in our box")
	ok(Menu.UnlearnBox().yes.off == true, "with Unlearn off until the word is typed")
	Menu.UnlearnBox():Hide()
	ns.Pad.On = realPadOn
	-- A fight: nothing secure moves, the rows' secure actions are none, a tracking spell's own click
	-- turns it as the Tracking page does.
	herbs.scripts.OnEnter(herbs)
	ok(ns.SecureOver.Over(herbs), "out again")
	Fire("PLAYER_REGEN_DISABLED")
	ok(not s:IsShown() and s.parent == UIParent, "a fight starts: put away, back on UIParent")
	FIGHT = true
	Window.Render()
	herbs = DocRow("Find Herbs")
	herbs.scripts.OnEnter(herbs)       -- (the strict stand-in raises on any protected call now)
	ok(not s:IsShown(), "in a fight it stays away")
	eq(herbs.padSecure(), nil, "and the row has no secure action")
	eq(DocRow("Cooking").padSecure(), nil, "nor a card")
	herbs.scripts.OnClick(herbs, "LeftButton")
	ok(#turned == 1 and turned[1][2] == true, "Find Herbs' own click turns its tracking on (C_Minimap.SetTracking)")
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
	-- The Character picker: this character and the alt; the alt's cards as last seen.
	local picker
	for _, f in ipairs(ALL) do
		if rawget(f, "label") and rawget(f, "button") and f:IsVisible() and strip(f.label.textValue or "") == "Character" then picker = f end
	end
	ok(picker ~= nil, "a Character picker on the page")
	-- (First and last name, owner 2026-12-10: UnitName's second value on this client.)
	local realName = UnitName
	UnitName = function() return "Glowey", "Brightwater" end
	if ns.Store and ns.Store.Char then local c = ns.Store.Char() if type(c) == "table" then c.name, c.named = nil, nil end end
	Window.Render()
	Flush()
	for _, f in ipairs(ALL) do
		if rawget(f, "label") and rawget(f, "button") and f:IsVisible() and strip(f.label.textValue or "") == "Character" then picker = f end
	end
	eq(strip(picker.button.text.textValue), "Glowey Brightwater", "on this character, first and last name")
	UnitName = realName
	MENU = nil
	picker.button:Click()
	ok(MENU and table.concat(MENU.keys, " ") == "me Player-1" and MENU.values["Player-1"] == "Mira", "it lists this character and Mira")
	MENU.onPick("Player-1")
	Flush()
	local alch = DocRow("Alchemy")
	ok(alch ~= nil and alch:IsVisible(), "Mira's Alchemy card")
	eq(strip(alch.right.textValue), "140 / 150", "her rank as last seen")
	ok(DocRow("Tailoring") == nil and DocRow("Find Herbs") == nil, "none of this character's cards or spells")
	eq(alch.unlearnX, nil, "no Unlearn")
	eq(alch.padSecure, nil, "nothing to cast")
	alch.scripts.OnClick(alch, "LeftButton")
	Flush()
	ok(W.alt and W.alt.guid == "Player-1" and W.alt.line == 171, "a press on it shows Mira's Alchemy recipes (Window.ShowAlt)")
	-- The name on her page opens the Professions page too (it was the professions menu).
	W.nameButton:Click()
	eq(W.gather, W.PROFS, "the name opens the Professions page")
	ok(not Menu.Shown(), "not the dropdown")
	MENU.onPick("me")
	Flush()
	ok(DocRow("Tailoring") ~= nil, "back on this character's cards")
	C_Minimap.GetTrackingInfo, C_Minimap.SetTracking = realTrack, realSet
end, function()
	FIGHT = false
	Menu.profsWho = nil
	if Menu.UnlearnBox() then Menu.UnlearnBox():Hide() end
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_TradeSkillUI.GetProfessionInfoBySkillLineID = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185] = nil
	ns.SecureOver.Hide()
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 5.3.0: an alt's gathering professions on the Character picker (release triage 2026-12-10) --------
-- (Finding 12: the picker and an alt's cards read c.prof only, the professions with recipes, so
-- Herbalism, Skinning and Fishing never showed. Store.SaveGathering keeps them as c.gather.)
local altsWas, nameWas
Case("5.3.0: an alt's gathering professions on the Character picker", function()
	altsWas, nameWas = ns.Store.Alts, ns.Tips.LineName
	ns.Tips.LineName = function(line)
		return ({ [171] = "Alchemy", [182] = "Herbalism", [393] = "Skinning", [356] = "Fishing" })[line] or "Tailoring"
	end
	ns.Store.Alts = function() return {
		["Player-1"] = { name = "Mira", class = "MAGE", prof = { [171] = { skill = 140, max = 150 } },
			gather = { [356] = { skill = 60, max = 75 } }, known = {} },
		["Player-2"] = { name = "Toma", class = "DRUID", prof = {}, gather = { [182] = { skill = 80, max = 150 },
			[393] = { skill = 20, max = 75 } }, known = {} } } end
	W.alt = nil
	Window.OpenProfession(197, 197)
	Flush()
	W.chipMore:Click()
	Flush()
	eq(W.gather, W.PROFS, "the Professions page")
	local picker
	for _, f in ipairs(ALL) do
		if rawget(f, "label") and rawget(f, "button") and f:IsVisible() and strip(f.label.textValue or "") == "Character" then picker = f end
	end
	ok(picker ~= nil, "the Character picker")
	MENU = nil
	picker.button:Click()
	ok(MENU and table.concat(MENU.keys, " ") == "me Player-1 Player-2", "an alt with only gathering professions is listed: " .. (MENU and table.concat(MENU.keys, " ") or "no menu"))
	MENU.onPick("Player-2")
	Flush()
	local herb, skin = DocRow("Herbalism"), DocRow("Skinning")
	ok(herb ~= nil and skin ~= nil, "Toma's Herbalism and Skinning cards")
	eq(herb and strip(herb.right.textValue), "80 / 150", "her Herbalism as last seen")
	eq(skin and strip(skin.right.textValue), "20 / 75", "her Skinning")
	if herb and herb.scripts.OnClick then herb.scripts.OnClick(herb, "LeftButton") end
	Flush()
	ok(W.alt == nil and W.gather == W.PROFS, "a gathering card has no recipes to show: a press stays on the page")
	MENU = nil
	picker.button:Click()
	MENU.onPick("Player-1")
	Flush()
	ok(DocRow("Alchemy") ~= nil, "Mira's Alchemy card")
	eq(DocRow("Fishing") and strip(DocRow("Fishing").right.textValue), "60 / 75", "and her Fishing, kept as gathering")
end, function()
	ns.Store.Alts, ns.Tips.LineName = altsWas, nameWas
	Menu.profsWho = nil
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	W.alt = nil
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 2026-12-16 (routes redesign phase 7): an alt's snapshot says how old it is ------------------
-- (DESIGN 3.2: each alt snapshot carries its date. Character.Reconcile, Store.SaveProfession and
-- SaveGathering stamp `at`; the Character picker's cards say "Last Seen 3 Days Ago" from the newest;
-- a record saved before has none: "As of Their Last Visit", as before.)
Case("phase 7: an alt's cards say when they were last seen", function()
	altsWas = ns.Store.Alts
	ns.Store.Alts = function() return {
		["Player-1"] = { name = "Mira", class = "MAGE", prof = { [171] = { skill = 140, max = 150, at = 1700000000 - 3 * 86400 } },
			gather = { [356] = { skill = 60, max = 75, at = 1700000000 - 5 * 86400 } }, known = {} },
		["Player-2"] = { name = "Toma", class = "DRUID", prof = {}, gather = { [182] = { skill = 80, max = 150 } }, known = {} } } end
	W.alt = nil
	Window.OpenProfession(197, 197)
	Flush()
	W.chipMore:Click()
	Flush()
	local picker
	for _, f in ipairs(ALL) do
		if rawget(f, "label") and rawget(f, "button") and f:IsVisible() and strip(f.label.textValue or "") == "Character" then picker = f end
	end
	ok(picker ~= nil, "the Character picker")
	local function Said(text)
		for _, o in ipairs(ALL) do
			if o.kind == "FontString" and o:IsVisible() and strip(o.textValue or "") == text then return true end
		end
		return false
	end
	MENU = nil
	picker.button:Click()
	MENU.onPick("Player-1")
	Flush()
	ok(Said("Last Seen 3 Days Ago"), "Mira's cards: the newest read, 3 days ago")
	ok(not Said("As of Their Last Visit"), "not the undated line")
	MENU = nil
	picker.button:Click()
	MENU.onPick("Player-2")
	Flush()
	ok(Said("As of Their Last Visit"), "Toma's record has no date: the line as before")
end, function()
	ns.Store.Alts = altsWas
	Menu.profsWho = nil
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	W.alt = nil
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 5.3.0: a rogue's Poisons card ---------------------------------------------------------------------
-- (Owner, 2026-12-10.) Poisons is a class skill (not in GetProfessions): a rogue who knows its spell
-- (2842) gets a card, its press casting 2842, which opens its recipes; its rank the open trade skill's,
-- else the saved one (Store.SaveProfession); none known: no rank. Never for another class.
local realLineName = ns.Tips.LineName
Case("5.3.0: a rogue's Poisons card", function()
	local realName = realLineName
	ns.Tips.LineName = function(line) if line == 40 then return "Poisons" end return realName(line) end
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function() return nil end, IsSpellKnown = function(id) return id == 2842 end }
	CHAR.prof[40] = { skill = 120, max = 150 }
	Window.ShowGather(W.PROFS)
	Flush()
	eq(DocRow("Poisons"), nil, "a mage: no Poisons card")
	CLASS = "ROGUE"
	Window.Render()
	local card = DocRow("Poisons")
	ok(card ~= nil, "a rogue who knows Poisons: its card")
	eq(strip(card.right.textValue), "120 / 150", "its rank as last saved")
	local act = card.padSecure and card.padSecure()
	ok(act and act.type == "spell" and act.spell == 2842, "its press casts Poisons (2842)")
	eq(card.unlearnX, nil, "no Unlearn: a class skill")
	-- Poisons open now: its live rank, and no cast (it would close it).
	S.line, S.skill, S.max = 40, 125, 150
	Window.Render()
	card = DocRow("Poisons")
	eq(strip(card.right.textValue), "125 / 150", "open: the trade skill's own rank")
	eq(card.padSecure(), nil, "open: nothing to cast")
	S.line, S.skill, S.max = 197, 187, 225
	-- No rank anywhere: the card without one.
	CHAR.prof[40] = nil
	Window.Render()
	card = DocRow("Poisons")
	eq(strip(card.right.textValue or ""), "", "no rank known: none shown")
	-- The spell not known: no card.
	C_SpellBook.IsSpellKnown = function() return false end
	Window.Render()
	eq(DocRow("Poisons"), nil, "a rogue without Poisons: no card")
end, function()
	ns.Tips.LineName = realLineName
	CLASS = "MAGE"
	S.line, S.skill, S.max = 197, 187, 225
	CHAR.prof[40] = nil
	C_SpellBook, Enum = nil, nil
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 3.0.2: the professions menu is a solid box --------------------------------------------------------
-- In the game 3.0.1's menu was see-through: the window's tabs and page could be read through it.
-- Its background is Daylight UI's shell, a child frame one level under the menu. So: the menu asks
-- for a background of 1 (never the window opacity), it does not clip its own children (the shell
-- is one of them, and lies under it), a frame inside it does the clipping, and the shell is put
-- under the menu in the menu's own layer every time it opens, wherever it was left.
Case("3.0.2: the professions menu is a solid box", function()
	local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
	local function Over(top, under)
		local st, su = STRATA[top:GetFrameStrata()], STRATA[under:GetFrameStrata()]
		if st ~= su then return st > su end
		return top:GetFrameLevel() > under:GetFrameLevel()
	end
	local function Within(o, root)
		o = o.parent
		while o do
			if o == root then return true end
			o = o.parent
		end
		return false
	end
	local function Look(what)
		ok(Menu.Shown(), what .. ": the menu is open")
		local m = W.menu
		local shell = rawget(m, "shell")
		ok(shell ~= nil, what .. ": the menu wears Daylight UI's shell")
		eq(m.skin.bgAlpha, 1, what .. ": its background is asked fully solid")
		ok(m.skin.window == nil and m.skin.look == nil, what .. ": not as a window, whose background follows the window opacity")
		ok(not rawget(m, "clips"), what .. ": the menu does not clip its children: its background is one of them")
		eq(shell:GetFrameStrata(), m:GetFrameStrata(), what .. ": the background is in the menu's layer")
		eq(shell:GetFrameLevel(), m:GetFrameLevel() - 1, what .. ": one level under the menu")
		ok(Over(shell, win), what .. ": and over the window, with everything on it")
		local n, clipped = 0, 0
		for _, o in ipairs(ALL) do
			if o ~= shell and (o.kind == "Frame" or o.kind == "Button") and Within(o, m) and o:IsVisible() then
				n = n + 1
				ok(Over(o, shell), what .. ": every frame of the menu is over its background")
				ok(Over(o, win), what .. ": and over the window")
				-- (What the menu holds is clipped by the frame inside it, not by the menu.)
				local up, inClip = o.parent, false
				while up and up ~= m do
					if rawget(up, "clips") then inClip = true end
					up = up.parent
				end
				if inClip then clipped = clipped + 1 end
			end
		end
		ok(n > 8, what .. ": the menu's frames were looked at: " .. n)
		ok(clipped >= n - 1, what .. ": its rows and tiles are still kept inside it, by a frame of its own")
	end
	-- Whatever the opacity settings say.
	SETTINGS.duiOpacity, SETTINGS.opacity = false, 0.1
	Menu.Open(true, W.nameButton)
	Look("window opacity at its lowest")
	Menu.Restyle()
	Look("dressed again (a theme or opacity change)")
	Menu.Close()
	-- The shell left somewhere else (the game did not carry the menu's layer or level on to it):
	-- opening the menu puts it back.
	local shell = rawget(W.menu, "shell")
	shell:SetFrameStrata("MEDIUM")
	shell:SetFrameLevel(0)
	Menu.Open(true, W.nameButton)
	Look("after its background was left in the window's layer")
	-- The secure button over a cook: over the cook, in the menu's layer, never over its More button,
	-- and under Daylight UI's dropdown (the More menu) in every case.
	local realInfo = GetProfessionInfo
	GetProfessions = function() return 1, 2, nil, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		return realInfo(i)
	end
	ns.LINES[185] = true
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	Menu.Paint()
	local cook
	for _, o in ipairs(ALL) do
		if rawget(o, "more") and o:IsVisible() and strip(o.name.textValue) == "Cooking" then cook = o end
	end
	ok(cook and cook.cast == 5041, "Cooking's cook, with its spell")
	cook.left, cook.bottom, cook.w, cook.h = 300, 500, 206, 34
	cook.more.left, cook.more.bottom, cook.more.w = 480, 507, 20
	W.menuList.left, W.menuList.bottom, W.menuList.h = 300, 200, 400
	cook.scripts.OnEnter(cook)
	local cast = _G.DaylightRecipesMenuCast
	ok(cast and cast:IsShown(), "the secure button is out")
	ok(Over(cast, cook), "over the cook it covers")
	ok(Over(cast, rawget(W.menu, "shell")) and Over(cast, win), "over the menu's background and the window")
	ok(cast.px + cast.w <= cook.more.left, "it ends left of the cook's More button: that keeps its own clicks")
	local drawn = 0
	for _, o in ipairs(ALL) do
		if o.parent == cast then drawn = drawn + 1 end
	end
	eq(drawn, 0, "it draws nothing: the cook's name, bar and highlight show as they are")
	ok(cook.wash:IsShown(), "and the cook is still lit under the mouse")
	MENU = nil
	cook.more:Click()
	ok(MENU and MENU.catcher and MENU.catcher:IsShown(), "More opens Daylight UI's dropdown")
	ok(not cast:IsShown(), "the secure button is put away as it opens")
	ok(STRATA[cast:GetFrameStrata()] < STRATA[MENU.catcher:GetFrameStrata()], "and its layer is under that dropdown's in any case")
	ok(Over(MENU.catcher, W.menu) and Over(MENU.box, W.menu), "the More menu lies over the professions menu")
	ok(Over(MENU.box, rawget(W.menu, "shell")), "and over its background")
	MENU.catcher:Hide()
	Menu.Close()
	-- In a tour the window is one layer up, and the menu with its background over it.
	Window.ShowForTour()
	Menu.Open(true, W.nameButton)
	Look("in a tour")
end, function()
	SETTINGS.duiOpacity, SETTINGS.opacity = nil, nil
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	Menu.Close()
	Window.TourDone()
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185] = nil
	W.menuList.left, W.menuList.bottom, W.menuList.h = nil, nil, 0
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- 3.0.2: your professions are chips across the title bar ------------------------------------------
Case("3.0.2: your professions are chips across the title bar", function()
	local Chips = ns.WinChips
	local asked = {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 5021 and spell ~= 5031 end
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 4 then return "First Aid", 9, 79, 150, 0, 60, 129 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	ns.LINES[185], ns.LINES[129] = true, true
	local function Labels()
		local out = {}
		for _, c in ipairs(Chips.Shown()) do
			if c == W.chipMore then out[#out + 1] = "..."
			elseif c == W.chipPlus then out[#out + 1] = c.text.textValue
			elseif c.text:IsShown() then
				out[#out + 1] = strip(c.text.textValue) .. (c.skill:IsShown() and (" " .. strip(c.skill.textValue)) or "")
					.. (c.lit and "*" or "")
			else
				out[#out + 1] = "icon:" .. tostring(c.icon.texture) .. (c.skill:IsShown() and (" " .. strip(c.skill.textValue)) or "")
					.. (c.lit and "*" or "")
			end
		end
		return table.concat(out, " | ")
	end
	local function ChipOf(name)
		for _, c in ipairs(Chips.Shown()) do
			if c.entry and c.entry.name == name and c ~= W.chipMore and c ~= W.chipPlus then return c end
		end
	end
	Window.SetTab("recipes")
	Window.Render()
	Flush()
	-- The model: the game's order (GetProfessions' answer, as Blizzard's tabs: owner 2026-12-10), then
	-- Camping, then the Professions chip.
	eq(Labels(), "icon:6 187 / 225* | icon:7 | icon:9 | icon:8 | icon:10 | icon:4 | ...", "a chip each in the game's order, its icon, the open one lit with its skill")
	ok(W.chipBar:IsShown() and not W.nameButton:IsShown(), "the chips stand where the name was")
	ok(not W.iconHit:IsShown(), "and nothing unseen is left under them to take a press")
	eq(Window.TourParts().menu, W.chipBar, "the tour's first step lights the row of chips")
	local buttons = 26 * 4 + 18
	local last = Chips.Shown()[#Chips.Shown()]
	ok(Chips.LEFT + last.points[1][4] + last.w <= W.col - buttons, "the row ends before the window's buttons")
	for _, c in ipairs(Chips.Shown()) do eq(c.h, 22, "a chip is 22 tall, in the 36 bar") end
	-- A profession this client adds, with no abbreviation: its icon alone.
	GetProfessions = function() return 1, 2, 4, 3, 5, 6 end
	local with = GetProfessionInfo
	GetProfessionInfo = function(i)
		if i == 6 then return "Gardening", 77, 10, 75, 0, 70, 9001 end
		return with(i)
	end
	Window.Render()
	ok(Labels():find("icon:77", 1, true), "no abbreviation: the profession's icon alone: " .. Labels())
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = with
	Window.Render()
	-- A press on another: its spell through the secure button, the same one the menu's rows use.
	local cook = ChipOf("Cooking")
	eq(cook.cast, 5041, "Cooking's chip carries its spell")
	eq(ChipOf("Tailoring").cast, nil, "the open one has none")
	cook.left, cook.bottom = 140, 900
	cook.scripts.OnEnter(cook)
	local cast = _G.DaylightRecipesMenuCast
	ok(cast and cast:IsShown(), "the secure button is over the chip under the mouse")
	eq(cast.attrs.spell, 5041, "set to Cooking's spell")
	ok(cast.px == 140 and cast.py == 900 and cast.w == cook.w and cast.h == 22, "exactly over the chip")
	-- (The mouse is on the secure button now: the chip keeps its tooltip and its light.)
	local tipped = 0
	local realOwner = GameTooltip.SetOwner
	GameTooltip.SetOwner = function(_, owner) if owner == cook then tipped = tipped + 1 end end
	-- (The chip's OnLeave comes as the secure button takes the mouse: the mouse is on that one.)
	rawset(cast, "IsMouseOver", function() return true end)
	cook.scripts.OnLeave(cook)
	cast.scripts.OnEnter(cast)
	rawset(cast, "IsMouseOver", nil)
	GameTooltip.SetOwner = realOwner
	eq(tipped, 1, "with the mouse on the secure button the chip's tooltip is up")
	eq(cast:GetFrameStrata(), win:GetFrameStrata(), "in the window's layer")
	ok(cast.level > cook.level, "over the chip")
	ok(cast.px + cast.w <= win:GetLeft() + W.col - buttons + 140, "clear of the window's buttons")
	local fa = ChipOf("First Aid")
	fa.left, fa.bottom = 190, 900
	fa.scripts.OnEnter(fa)
	ok(cast.attrs.spell == 5061 and cast.px == 190, "it follows the mouse to the next chip")
	cast.scripts.PreClick(cast, "LeftButton")
	cast.scripts.PostClick(cast, "LeftButton")
	eq(#asked, 0, "the click asks nothing by skill line")
	fa.scripts.OnEnter(fa)
	cast.scripts.OnLeave(cast)
	ok(not cast:IsShown(), "the mouse leaves: away")
	-- W11 (owner report 2026-12-09: Cooking and First Aid showed their "Cast it from your spellbook"
	-- page in place of their recipes). The mouse resting on First Aid's chip:
	rawset(fa, "IsMouseOver", function() return true end)
	fa.scripts.OnEnter(fa)
	ok(cast:IsShown() and cast.row == fa, "W11: the secure button over First Aid's chip")
	-- (The window drawn again: the chips filled anew, the chip bar hidden and shown. It stays over it.)
	Window.Render()
	Flush()
	ok(cast:IsShown() and cast.row == fa and cast.attrs.spell == 5061, "W11: drawn again under the resting mouse: still over it, still First Aid")
	-- W11 menu path (fix round 1, 2026-12-10): the professions menu open, a press on the chip closes
	-- it (its catcher's GLOBAL_MOUSE_DOWN, Menu.Close). The secure button under that press stays:
	-- hiding it lost the press, and the next one showed First Aid's spellbook page.
	Menu.Open(true, W.nameButton)
	ok(Menu.Shown(), "W11 menu: the professions menu is open")
	fa.scripts.OnEnter(fa)
	ok(cast:IsShown() and cast.row == fa, "W11 menu: the secure button over First Aid's chip, menu open")
	Menu.Close()
	ok(not Menu.Shown(), "W11 menu: the press outside closed the menu")
	ok(cast:IsShown() and cast.row == fa and cast.attrs.spell == 5061, "W11 menu: the secure button is still over First Aid's chip, set to its spell")
	-- (Over one of the menu's own rows it goes with them.)
	Menu.Open(true, W.nameButton)
	local menuRow
	for _, o in ipairs(ALL) do
		if rawget(o, "castClip") == W.menuList and o:IsVisible() and o.cast then menuRow = o end
	end
	ok(menuRow ~= nil, "W11 menu: a menu row that casts a spell")
	if menuRow then
		menuRow.left, menuRow.bottom, menuRow.w, menuRow.h = 300, 500, 206, 34
		if rawget(menuRow, "more") then menuRow.more.left, menuRow.more.bottom, menuRow.more.w = 480, 507, 20 end
		W.menuList.left, W.menuList.bottom, W.menuList.h = 300, 200, 400
		Menu.PlaceCaster(menuRow)
		ok(cast:IsShown() and cast.row == menuRow, "W11 menu: the secure button over that menu row")
		Menu.Close()
		ok(not cast:IsShown(), "W11 menu: the menu closes: the secure button over its row goes too")
		W.menuList.left, W.menuList.bottom, W.menuList.h = nil, nil, 0
	end
	fa.scripts.OnEnter(fa)
	-- A plain press that reached the chip (no secure button over it then): never nothing (round 1
	-- left it dead): its page with its Open button shows, the secure button goes over the chip for
	-- the next press, and the press is noted in the saved variables (Menu.CastNote).
	Menu.HideCaster()
	DaylightRecipesDB.castNotes, DaylightRecipesDB.castTally = nil, nil
	fa:Click()
	Flush()
	eq(W.gather, 129, "W11: a plain press on First Aid's chip out of a fight: its page shows (not a dead press)")
	ok(cast:IsShown() and cast.row == fa and cast.attrs.spell == 5061, "W11: the secure button is over it now, for the next press")
	local notes = DaylightRecipesDB.castNotes
	ok(type(notes) == "table" and notes[#notes].kind == "plain" and notes[#notes].shown == false,
		"W11: the plain press is noted: the secure button was not shown")
	eq(cast.strata, fa:GetFrameStrata(), "W11: placed in the chip's own stratum")
	-- (2026-12-10: the chip keeps its clicks while covered, as before eb7096a: in game the press never
	-- reached the secure button, and the chip with its clicks off did nothing.)
	eq(Menu.Shielded(), nil, "W11: no control has its clicks turned off")
	eq(fa:IsMouseClickEnabled(), true, "W11: the chip under it keeps its own clicks")
	-- (Round 2 put it a stratum up after a press past it, which put it over windows opened later on
	-- that spot: the verifiers' probe. Now its own stratum, always; the chip's clicks off give it the
	-- press whichever of the two is on top.)
	NOW = NOW + 1
	Menu.HideCaster()
	eq(fa:IsMouseClickEnabled(), true, "W11: away: the chip still takes its clicks")
	fa.scripts.OnEnter(fa)
	eq(cast.strata, fa:GetFrameStrata(), "W11: placed again: still the chip's own stratum (no lift)")
	-- At the top level (10000): level with it, its own stratum, the control's clicks off.
	Menu.HideCaster()
	local function Control(level)
		local c = CreateFrame("Button", nil, UIParent)
		c:SetSize(30, 30)
		c:SetPoint("CENTER")
		c:Show()
		c.cast, c.wash = 5061, c:CreateTexture()
		rawset(c, "IsMouseOver", function() return true end)
		if level then c:SetFrameLevel(level) end
		return c
	end
	local capped = Control(10000)
	Menu.PlaceCaster(capped)
	ok(cast:IsShown() and cast.row == capped and cast.strata == capped:GetFrameStrata() and cast.level == 10000,
		"W11: over a control at level 10000: its own stratum, level 10000 (never past it, never a stratum up)")
	eq(capped:IsMouseClickEnabled(), true, "W11: and that control keeps its clicks")
	-- Moved to another control: the first takes its clicks again.
	local plain = Control()
	Menu.PlaceCaster(plain)
	ok(capped:IsMouseClickEnabled() == true and plain:IsMouseClickEnabled() == true, "W11: moved on: both controls keep their clicks")
	-- The mouse leaves the control and is not on the secure button either (one put level under it
	-- never had the mouse): away, so it never stays behind over that spot.
	rawset(cast, "IsMouseOver", function() return false end)
	Menu.LeftControl(plain)
	ok(not cast:IsShown() and plain:IsMouseClickEnabled() == true, "W11: the mouse left both: away, the control's clicks back")
	Menu.PlaceCaster(plain)
	rawset(cast, "IsMouseOver", function() return true end)
	Menu.LeftControl(plain)
	ok(cast:IsShown() and cast.row == plain, "W11: the control's OnLeave as the secure button takes the mouse: it stays")
	rawset(cast, "IsMouseOver", nil)
	-- A fight starts: away, and the control's own (plain) click is what's left, so its clicks are on.
	cast.scripts.OnEvent(cast, "PLAYER_REGEN_DISABLED")
	eq(cast.parent, UIParent, "a fight starts: back on UIParent, so no window of ours holds a protected child in it")
	ok(not cast:IsShown() and plain:IsMouseClickEnabled() == true, "W11: a fight starts: away, the control's clicks back")
	cast.scripts.OnEvent(cast, "PLAYER_REGEN_ENABLED")
	Menu.HideCaster()
	-- The notes are a build from the source folder's only; a release writes nothing.
	eq(Menu.DevBuild("@project-version@"), true, "W11: the source folder's .toc version: notes kept")
	eq(Menu.DevBuild("5.3.0"), false, "W11: a release's version: no notes")
	eq(DaylightRecipesDB.castTally, nil, "W11: no tally of placings any more (a write per hover)")
	Menu.HideCaster()
	capped:Hide() plain:Hide()
	W.alt, W.gather = nil, nil
	Window.Render()
	Flush()
	fa = ChipOf("First Aid")
	rawset(fa, "IsMouseOver", function() return true end)
	fa.scripts.OnEnter(fa)
	-- In a fight: its page (the game can't open it then); the fight over, the secure button is back
	-- over the chip under the resting mouse.
	-- (The game tells of the fight a moment before the lockdown.)
	cast.scripts.OnEvent(cast, "PLAYER_REGEN_DISABLED")
	FIGHT = true
	fa = ChipOf("First Aid")
	fa:Click()
	Flush()
	eq(W.gather, 129, "W11: in a fight: First Aid's page")
	FIGHT = false
	fa = ChipOf("First Aid")
	rawset(fa, "IsMouseOver", function() return true end)
	cast.scripts.OnEvent(cast, "PLAYER_REGEN_ENABLED")
	ok(cast:IsShown() and cast.row == fa and cast.attrs.spell == 5061, "W11: the fight over: the secure button back over it")
	rawset(fa, "IsMouseOver", nil)
	Menu.HideCaster()
	W.alt, W.gather = nil, nil
	Window.Render()
	Flush()
	local herb = ChipOf("Herbalism")
	herb.scripts.OnEnter(herb)
	ok(not cast:IsShown(), "a gathering profession's chip has none")
	herb:Click()
	Flush()
	eq(W.gather, 182, "its press shows its page")
	ok(ChipOf("Herbalism").lit and not ChipOf("Tailoring").lit, "and its chip is the lit one")
	ChipOf("Camping"):Click()
	Flush()
	eq(W.gather, W.CAMP, "Camping's chip shows the camping page")
	ok(ChipOf("Camping").lit, "lit")
	-- Tailoring is still the game's open profession: its chip goes back to it, with no spell
	-- (casting it would close it).
	eq(ChipOf("Tailoring").cast, nil, "the open profession behind a page: no spell")
	ChipOf("Tailoring"):Click()
	Flush()
	ok(W.gather == nil and ChipOf("Tailoring").lit, "its press goes back to its recipes")
	-- In a fight: nothing secure is touched, and the chip's own click asks by skill line.
	cook = ChipOf("Cooking")
	cook.scripts.OnEnter(cook)
	ok(cast:IsShown(), "out again")
	Fire("PLAYER_REGEN_DISABLED")
	ok(not cast:IsShown(), "a fight starts: put away")
	FIGHT = true
	cook.scripts.OnEnter(cook)
	Window.Render()                      -- (the strict stand-in raises on any protected call now)
	ok(not cast:IsShown(), "in a fight it stays away")
	local askedBefore = #asked
	ChipOf("Cooking"):Click()
	eq(#asked, askedBefore, "and the chip's own click never asks for Cooking by skill line (5.2.0: it opened Fishing)")
	eq(W.gather, 185, "Cooking's page shows instead")
	FIGHT = false
	ChipOf("Tailoring"):Click()          -- (back on the open one: its own click shows its recipes)
	eq(W.gather, nil, "Tailoring's chip: back on its recipes")
	-- A right-click (Y on a controller): the profession's More menu.
	MENU = nil
	local tail = ChipOf("Tailoring")
	tail.scripts.OnClick(tail, "RightButton")
	ok(MENU and table.concat(MENU.keys, " ") == "link unlearn", "a right-click on a chip: Link to Chat and Unlearn")
	MENU.catcher:Hide()
	ok(type(tail.padMore(tail)) == "function", "a controller's Y opens the same")
	eq(herb.padMore(ChipOf("Herbalism")) ~= nil, true, "a primary gathering profession has Unlearn there")
	eq(ChipOf("Fishing").padMore(ChipOf("Fishing")), nil, "Fishing has no More")
	-- A controller's A on a chip: the same spell through Daylight UI's secure key.
	local keyA = win.padKeys[1]
	cook = ChipOf("Cooking")
	local attrs = keyA.secure(cook)
	ok(attrs and attrs.type == "spell" and attrs.spell == 5041, "A on Cooking's chip casts its spell")
	eq(keyA.label(cook), nil, "its hint is Daylight UI's Select")
	eq(keyA.secure(ChipOf("Herbalism")), nil, "A on a gathering chip is the chip's own press")
	eq(#(win.padTabs()), 3, "LB / RB still step the window's three tabs")
	-- The "more" chip: the Professions page (5.3.0), never a dropdown; again: back off it.
	-- (A menu's rows never read Unlearn or Link to Chat: the "+N" and name menus, Rows below.)
	local function Rows(what)
		local rows, heads = {}, {}
		for _, o in ipairs(ALL) do
			if rawget(o, "more") and rawget(o, "name") and o:IsVisible() then
				local name = strip(o.name.textValue)
				rows[#rows + 1] = name
				heads[name] = o
				local sub = o.sub:IsShown() and strip(o.sub.textValue) or ""
				for _, word in ipairs({ "Unlearn", "Link to Chat" }) do
					ok(not name:find(word, 1, true) and not sub:find(word, 1, true), what .. ": no row or line reads " .. word .. ": " .. name .. " / " .. sub)
				end
			end
		end
		return table.concat(rows, " | "), heads
	end
	W.chipMore:Click()
	ok(not Menu.Shown(), "the more chip opens no menu")
	eq(W.gather, W.PROFS, "it opens the Professions page")
	ok(W.chipMore.ready:IsShown(), "and the more chip carries the dot of a ready cooldown")
	W.chipMore:Click()
	ok(W.gather == nil, "pressed again: back to the profession")
	-- (It shows whatever there is: the page always has your professions.)
	local realAlts, realList, realTypes = ns.Store.Alts, ns.Cooldowns.List, C_Minimap.GetNumTrackingTypes
	ns.Store.Alts = function() return {} end
	C_Minimap.GetNumTrackingTypes = function() return 0 end
	ns.Cooldowns.List = function() return {} end
	Window.Render()
	ok(W.chipMore:IsShown(), "no alts, cooldowns or tracking: it still shows, for the Professions page")
	eq(Chips.Shown()[#Chips.Shown()], W.chipMore, "the row ends with the more chip")
	local lastChip = Chips.Shown()[#Chips.Shown() - 1]
	ok(lastChip and lastChip.entry and lastChip.entry.camp == true and lastChip.icon:IsShown(), "before it Camping, its icon: " .. Labels())
	ns.Store.Alts, ns.Cooldowns.List, C_Minimap.GetNumTrackingTypes = realAlts, realList, realTypes
	Window.Render()
	-- The tooltip: name, skill, two hints at most, each thing once, Unlearn never named.
	local function Tip(name)
		local lines = Chips.TipLines(ChipOf(name).entry)
		local text = table.concat(lines, " | ")
		ok(not text:find("Unlearn", 1, true), name .. "'s tooltip does not name Unlearn: " .. text)
		local _, links = text:gsub("[Ll]ink to [Cc]hat", "")
		ok(links <= 1, name .. "'s tooltip says link to chat once at most: " .. text)
		ok(#lines <= 4, name .. "'s tooltip: name, skill and two hints at most")
		return text
	end
	eq(Tip("Tailoring"), "Tailoring | 187 / 225 | Right-click: More", "the open primary profession: nothing for a click, More for the rest")
	eq(Tip("Cooking"), "Cooking | 153 / 225 | Click: Open | Shift-click: Link to Chat", "a secondary one with recipes: its More would hold only the link")
	eq(Tip("Herbalism"), "Herbalism | 96 / 150 | Click: Show Its Page | Right-click: More", "a primary gathering profession")
	eq(Tip("Fishing"), "Fishing | 120 / 150 | Click: Show Its Page", "Fishing: nothing more")
	eq(Tip("Camping"), "Camping | All Professions | Click: Show Its Page", "Camping")
	-- Unlearn, chosen in a chip's More, asks first in our own box (never the game's popup) that names
	-- the profession and the skill, and unlearns only once the game's word is typed, as the game's own
	-- UNLEARN_SKILL does (5.3.0; before, a single Yes did it).
	local abandoned = {}
	local realAbandon = C_SkillInfo.AbandonSkill
	C_SkillInfo.AbandonSkill = function(line) abandoned[#abandoned + 1] = line end
	local realShow = StaticPopup_Show
	local popups = 0
	StaticPopup_Show = function() popups = popups + 1 end
	local realPadOn = ns.Pad.On
	ns.Pad.On = function() return false end
	UNLEARN_SKILL_CONFIRMATION = "UNLEARN"
	MENU = nil
	local tailChip = ChipOf("Tailoring")
	tailChip.scripts.OnClick(tailChip, "RightButton")
	eq(#abandoned, 0, "opening More unlearns nothing")
	MENU.onPick("unlearn")
	MENU.catcher:Hide()
	eq(#abandoned, 0, "choosing Unlearn unlearns nothing yet")
	eq(popups, 0, "and shows none of the game's popups")
	local box = Menu.UnlearnBox()
	ok(box and box:IsShown(), "our own box asks")
	eq(strip(box.title.textValue), "Unlearn Tailoring (187 / 225)", "naming the profession and the skill that would be lost")
	ok(strip(box.ask.textValue):find("UNLEARN", 1, true), "and the word to type: " .. strip(box.ask.textValue))
	eq(strip(box.yes.text.textValue), "Unlearn", "its button says what it does")
	ok(box.yes.off == true, "and is off until the word is typed")
	box.yes.scripts.OnClick(box.yes)
	eq(#abandoned, 0, "pressed anyway: nothing unlearned")
	box.word:SetText("unlearm")
	box.yes.scripts.OnClick(box.yes)
	eq(#abandoned, 0, "a word that is not it: nothing unlearned")
	box.word:SetText("unlearn")
	box.Check()
	ok(not box.yes.off, "the word typed (any case, as the game compares it): Unlearn is on")
	box.yes.scripts.OnClick(box.yes)
	eq(#abandoned, 1, "its Unlearn unlearns")
	eq(abandoned[1], 197, "by the game's skill line, C_SkillInfo.AbandonSkill(197)")
	ok(not box:IsShown(), "and the box closes")
	-- With the controller interface on (no keyboard to type with): Unlearn twice.
	ns.Pad.On = function() return true end
	Menu.Unlearn(Window.Prof(197))
	ok(box:IsShown() and not box.yes.off, "controller: Unlearn is on")
	box.yes.scripts.OnClick(box.yes)
	eq(#abandoned, 1, "its first press unlearns nothing")
	eq(strip(box.yes.text.textValue), "Press Again to Unlearn", "and asks for a second")
	box.yes.scripts.OnClick(box.yes)
	eq(#abandoned, 2, "the second unlearns")
	-- Cancel leaves everything as it is.
	Menu.Unlearn(Window.Prof(197))
	box.no:Click()
	ok(not box:IsShown(), "Cancel closes it")
	eq(#abandoned, 2, "and unlearns nothing")
	-- (A secondary one has no Unlearn: the game's book offers none.)
	Menu.Unlearn(Window.Prof(185))
	ok(not box:IsShown(), "Cooking: no box")
	C_SkillInfo.AbandonSkill, StaticPopup_Show, ns.Pad.On = realAbandon, realShow, realPadOn
	UNLEARN_SKILL_CONFIRMATION = nil
	-- Overflow: long words (German), ten professions. Whole chips, the rest behind "+N", the
	-- open one always on show.
	local long = { [197] = "Schneiderei", [185] = "Kochkunst", [129] = "Erste Hilfe" }
	GetProfessions = function() return 1, 2, 4, 3, 5, 6, 7 end
	GetProfessionInfo = function(i)
		if i == 6 then return "Gardening", 77, 10, 75, 0, 70, 9001 end
		if i == 7 then return "Zymurgy", 78, 10, 75, 0, 80, 9002 end
		return with(i)
	end
	Window.Render()
	local shown = Chips.Shown()
	ok(W.chipPlus:IsShown() and Chips.left > 0, "too many for the bar: a +N chip: " .. Labels())
	eq(W.chipPlus.text.textValue, "+" .. Chips.left, "which counts them")
	last = shown[#shown]
	ok(Chips.LEFT + last.points[1][4] + last.w <= W.col - buttons, "the row still ends before the window's buttons")
	local lit
	for _, c in ipairs(shown) do
		if c.lit then lit = c end
		ok(c == W.chipMore or c == W.chipPlus or not c.text:IsShown() or c.w >= 10 + 6 * #strip(c.text.textValue), "no chip is narrower than its words")
	end
	ok(lit and lit.entry.name == "Tailoring", "the open profession is on show")
	W.chipPlus:Click()
	ok(Menu.Shown(), "+N opens the menu")
	local _, rows = Rows("the +N menu")
	local n = 0
	for key in pairs(W.chipPlus.set) do
		n = n + 1
		local found = false
		for _, e in ipairs(Menu.Entries()) do
			if e.key == key then found = rows[e.name] ~= nil end
		end
		ok(found, "a profession behind +N is a row of the menu")
	end
	for _, e in ipairs(Menu.Entries()) do
		local r = W.chipPlus.set[e.key] and rows[e.name]
		if r then
			eq(strip(r.sub.textValue), e.sub, e.name .. "'s row shows its skill")
			ok(type(r.onClick) == "function" and r.cast == e.cast, "a press opens it, as its chip would")
			eq(r.onRight ~= nil, e.onRight ~= nil, "and a right-click is its More, where it has one")
		end
	end
	eq(n, Chips.left, "all of them")
	ok(rows["Professions"] ~= nil, "under Professions")
	Menu.Close()
	-- Every profession in turn open: never behind +N.
	for _, line in ipairs({ 197, 185, 129 }) do
		S.line = line
		Window.Render()
		local found
		for _, c in ipairs(Chips.Shown()) do
			if c.lit and c.prof and c.prof.line == line then found = c end
		end
		ok(found, "line " .. line .. " open: its chip is on show, lit")
	end
	S.line = 197
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = with
	local _ = long
	-- Rolled up: the same chips, and the bar under them still says what it acts on.
	Window.Render()
	local before = Labels()
	Window.SetRolled(true)
	Flush()
	eq(Window.Mode(), "rolled", "rolled up")
	eq(Labels(), before, "the same chips")
	ok(W.craftBar:IsVisible(), "over the craft bar")
	Window.SetRolled(false)
	-- An alt's recipes: the name is spelled out (it is the only mark of whose they are), with the
	-- menu of all your professions on it.
	Window.ShowAlt("Player-1", 171)
	Flush()
	ok(W.nameButton:IsShown() and not W.chipBar:IsShown(), "an alt's page: the name, not the chips")
	eq(Window.TourParts().menu, W.nameButton, "and the tour would light the name there")
	Menu.Open(true, W.nameButton)
	_, rows = Rows("the name's menu")
	ok(rows["Tailoring"] and rows["Cooking"] and rows["Herbalism"] and rows["Camping"], "its menu lists all your professions")
	Menu.Close()
end, function()
	FIGHT = false
	if MENU and MENU.catcher then MENU.catcher:Hide() end
	Menu.Close()
	Window.SetRolled(false)
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.OpenTradeSkill = realOpen
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185], ns.LINES[129] = nil, nil
	S.line = 197
	Window.OpenProfession(197, 197)
	Flush()
end)

-- ---- each profession opens on the recipe last picked in it ----------------------------------------
-- (Core.lua forgets the pick when another profession opens; SessionStarted brings back that one's.)
Case("each profession opens on the recipe last picked in it", function()
	local function Open(line)
		W.win:Hide()
		if line ~= S.line then S.recipe = nil end
		S.line = line
		Window.SessionStarted()
		Flush()
	end
	Open(197)
	Window.Select(8772)
	eq(CHAR.lastRecipe and CHAR.lastRecipe[197], 8772, "a pick is kept for its profession")
	Open(185)
	eq(S.recipe, 3839, "a profession with nothing kept opens on its first recipe")
	Window.Select(8762)
	Open(197)
	eq(S.recipe, 8772, "back in the first profession, its recipe again")
	Open(185)
	eq(S.recipe, 8762, "and the other's in the other")
	S.recipe = nil                              -- a /reload or a relog: nothing picked yet
	Open(185)
	eq(S.recipe, 8762, "after a reload too")
	CHAR.lastRecipe[197] = 99999                -- one no longer known
	Open(197)
	eq(S.recipe, 3839, "a recipe no longer known gives way to the first")
	ok(not S.recipeRestored, "and is checked only once")
end, function()
	CHAR.lastRecipe = nil
	S.line = 197
end)

-- ---- Blizzard Style (without Daylight UI): every tab whole, nothing of ours left in the rows -------
-- The Host here answers as Host.lua does in Blizzard Style (Host.Tab and the rest draw nothing in
-- this mock): what is checked is WindowBlizzard.lua's sizing and placing, the rules from Blizzard's
-- PanelTemplates_TabResize and top tab (Mainline/SharedUIPanelTemplates.lua:475-487, 611-641).
Case("Blizzard Style: tabs as wide as their caps, words in the art, our lines away", function()
	local H = ns.Host
	H.Blizzard = function() return true end
	H.Chrome = function(_, o) if o and o.close then o.close.__bzTitle = true end return true end
	H.Retitle = function() end
	H.Dress = function() return true end
	H.Tab = function() return true end
	H.Inset = function() return nil end
	H.ScrollArt = function() return false end
	H.Atlas = function() return true end
	H.Looked = function() end
	W.win:Hide()
	Window.SessionStarted()
	Flush()
	Window.Render()
	Flush()
	local caps = 35 + 37
	local shown = W.Chips.Shown()
	ok(#shown > 0, "chips show")
	for _, c in ipairs(shown) do
		ok(c.w >= caps, "a chip is at least its two caps wide: " .. tostring(c.w))
		local at = c.text and c.text.points and c.text.points[1]
		if c.text and c.text:IsShown() and at then
			eq(at[3], "BOTTOMLEFT", "a chip's words are placed from its foot")
			eq(at[5], c.lit and 12 or 8, "at a top tab's height")
		end
	end
	for _, b in ipairs(W.tabButtons) do
		if b:IsShown() then
			ok(b.w >= caps, "a page tab is at least its two caps wide: " .. tostring(b.w))
			local at = b.text.points[1]
			eq(at[3], "BOTTOM", "a page tab's words are placed from its foot")
			eq(at[5], b.key == W.tab and 12 or 8, "at a top tab's height")
		end
	end
	for _, region in ipairs({ W.headUnder, W.skillBack, W.skillLine, W.tabUnder }) do
		eq(region.alpha, 0, "our 1-pixel lines and the skill line are out of sight")
	end
	ok(W.Blz.tabShelf and W.Blz.tabShelf:IsShown(), "the page tabs stand on the inset's edge")
	ok(W.Blz.chipShelf and W.Blz.chipShelf:IsShown(), "and the chips on theirs")
	eq(W.detailsButton.w, 26, "Details is UIPanelSquareButton's size")
	ok(W.detailsButton.__blzSq and W.detailsButton.__blzSq.on, "and on its art")
	for _, t in ipairs(W.detailsButton.bars) do eq(t.alpha, 0, "its drawn outline away") end
	if W.win.swapButton then eq(W.win.swapButton.w, 26, "Swap too") end
	eq(W.rollButton.w, 28, "Roll Up the red button's size")
	-- Back to the other look: all as it was.
	H.Blizzard = function() return false end
	Window.Render()
	Flush()
	for _, region in ipairs({ W.headUnder, W.skillBack, W.skillLine, W.tabUnder }) do
		eq(region.alpha, 1, "our lines back")
	end
	ok(not W.Blz.tabShelf:IsShown(), "the shelf away")
	eq(W.detailsButton.w, 20, "Details its own size again")
	eq(W.rollButton.w, 20, "Roll Up too")
	for _, c in ipairs(W.Chips.Shown()) do
		local at = c.text and c.text.points and c.text.points[1]
		if c.chip and at then eq(at[3], "LEFT", "a chip's words back at its left") end
	end
end, function()
	local H = ns.Host
	for _, k in ipairs({ "Blizzard", "Chrome", "Retitle", "Dress", "Tab", "Inset", "ScrollArt", "Atlas", "Looked" }) do H[k] = nil end
	W.Blz.ready = nil
end)

-- ---- The Blizzard Layout: the game's profession window's shape, its professions on the LEFT -----
-- WindowLayout.lua over the same window: the game's width (Camelot/Blizzard_ProfessionsFrame.xml:11),
-- the list beside the details, a side tab per profession hung off the left edge (the game's first
-- 60 under the top, each next 2 under the last: xml:13-61), the page tabs under the window, and the
-- compact window's places all back when it is turned off or rolled up. (Another look here: the
-- mock Host has no Blizzard Style, so the tabs are the look's own, flush with the window's edges.)
Case("Blizzard Layout: laid out like the game's window, its professions as tabs on the left", function()
	local Lay = ns.WinLayout
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 4 then return "First Aid", 9, 79, 150, 0, 60, 129 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	ns.LINES[185], ns.LINES[129] = true, true
	S.line, S.recipe = 197, 3839
	win:Hide()
	Window.SessionStarted()
	Window.SetTab("recipes")
	SETTINGS.blizzardLayout = true
	Window.Relayout()
	Flush()
	eq(Window.Mode(), "layout", "the layout is on")
	SizeIs(Lay.Width(Lay.detailW), 560, "the game's width (wider for Create All [999]), the player's height")
	ok(Lay.detailW >= Lay.DETAIL_W, "never under the game's 673")
	ok(not W.tabRow:IsShown() and not W.chipBar:IsShown(), "no tab row and no chips in the title bar")
	ok(not W.detailsButton:IsShown(), "no Details button: the details are always open")
	ok(W.side:IsShown() and W.list:IsShown(), "the list and the details side by side")
	ok(not W.summary:IsShown(), "no summary line")
	-- The side tabs: a button each, hung off the left edge (TOPRIGHT to the window's TOPLEFT).
	local function Side()
		local out = {}
		for _, o in ipairs(ALL) do
			local at = rawget(o, "points") and o.points[1]
			if o.kind == "Button" and rawget(o, "chip") and o:IsShown() and at and at[1] == "TOPRIGHT" and at[2] == win then
				out[#out + 1] = o
			end
		end
		table.sort(out, function(m1, m2) return m1.points[1][5] > m2.points[1][5] end)
		return out
	end
	local side = Side()
	local entries = Menu.Entries()
	-- (Owner 2026-12-10: the Professions tab first, as the game's overview tab; then a tab per
	-- profession in the game's order and Camping; no Alts, Cooldowns or Tracking tabs.)
	eq(#side, #entries + 1, "the Professions tab, then a side tab per profession and Camping")
	eq(side[1].tabKind, W.PROFS, "the Professions tab on top")
	eq(side[1].icon.texture or side[1].icon.tex or (side[1].icon.GetTexture and side[1].icon:GetTexture()), Menu.BOOK_ICON, "with the game's professions icon")
	-- (Release triage 2026-12-10, finding 7: the dot of a ready craft cooldown was drawn only on the
	-- Cooldowns tab, gone since c5ef55e: now on the Professions tab, as on the title bar's chip.)
	ok(Menu.CooldownReady(), "a cooldown is ready (Mooncloth)")
	ok(side[1].ready:IsShown(), "the Professions tab carries the ready dot")
	local said = {}
	local realTipLines = ns.Host.TipLines
	ns.Host.TipLines = function(_, fn) fn({ Line = function(text) said[#said + 1] = text end }) end
	side[1].scripts.OnEnter(side[1])
	ns.Host.TipLines = realTipLines
	eq(table.concat(said, " | "), "Professions | Ready to Craft", "its tooltip says so, as the chip's")
	local realCools = ns.Cooldowns.List
	ns.Cooldowns.List = function() return {} end
	Lay.PaintReady()
	ok(not side[1].ready:IsShown(), "none ready: no dot")
	ns.Cooldowns.List = realCools
	Lay.PaintReady()
	ok(side[1].ready:IsShown(), "ready again: the dot again")
	-- (Finding 11: the Alts and Tracking pages had no way in since c5ef55e: gone.)
	ok(not Menu.IsPartPage("alts") and not Menu.IsPartPage("tracking"), "no Alts or Tracking page")
	eq(Menu.PartPage("alts"), nil, "nothing draws an Alts page")
	eq(Menu.PartPage("tracking"), nil, "nor a Tracking page")
	for _, part in ipairs(Menu.Parts()) do
		ok(part.kind == W.COOLS or part.kind == W.DISENCHANT, "the page's buttons: Cooldowns or Disenchant only: " .. tostring(part.kind))
	end
	side[1].onClick()
	Flush()
	eq(W.gather, W.PROFS, "a press shows the Professions page")
	Window.OpenProfession(197, 197)
	Flush()
	side = Side()
	for k, t in ipairs(side) do
		local at = t.points[1]
		eq(at[3], "TOPLEFT", "hung off the window's left edge")
		eq(at[4], 0, "flush with it (no art outside the frame in this look)")
		eq(at[5], -(Lay.SIDE_TOP + (k - 1) * (Lay.OWN_SIDE + Lay.SIDE_GAP)), "60 under the top, each next 2 under the last")
		eq(t.w, Lay.OWN_SIDE, "the look's own size")
	end
	local tail
	for _, t in ipairs(side) do if t.entry and t.entry.name == "Tailoring" then tail = t end end
	ok(tail and tail.lit, "the open profession's tab is the lit one")
	eq(tail.cast, nil, "and has no spell (casting it again would close it)")
	-- A press on another: its spell through the secure button the chips use, out of a fight only.
	local cook
	for _, t in ipairs(side) do if t.entry and t.entry.name == "Cooking" then cook = t end end
	ok(cook and cook.cast == 5041, "Cooking's tab carries its spell")
	cook.left, cook.bottom = 40, 700
	cook.scripts.OnEnter(cook)
	local cast = _G.DaylightRecipesMenuCast
	ok(cast and cast:IsShown() and cast.attrs.spell == 5041, "the secure button is over the tab under the mouse")
	ok(cast.px == 40 and cast.py == 700 and cast.w == cook.w, "exactly over it")
	ok(cast.level > cook.level, "over the tab")
	eq(Menu.PadCast(cook).spell, 5041, "a controller's A on it casts the same spell")
	Fire("PLAYER_REGEN_DISABLED")
	ok(not cast:IsShown(), "a fight starts: put away")
	FIGHT = true
	cook.scripts.OnEnter(cook)
	Window.Render()
	ok(not cast:IsShown(), "in a fight it stays away")
	eq(Menu.PadCast(cook), nil, "and A casts nothing in a fight")
	FIGHT = false
	cook.left, cook.bottom = nil, nil   -- (the mock's place, not a doc row's left text: DocRow reads "left")
	MENU = nil
	tail.scripts.OnClick(tail, "RightButton")
	ok(MENU and table.concat(MENU.keys, " ") == "link unlearn", "a right-click on a side tab: Link to Chat and Unlearn")
	MENU.catcher:Hide()
	-- The page tabs under the window, left to right.
	local ltabs = Lay.Tabs()
	eq(#ltabs, 3, "three page tabs under the window (Route the third; To Learn is a view of Recipes)")

	local x = -1
	for _, t in ipairs(ltabs) do
		local at = t.points[1]
		ok(at[1] == "TOPLEFT" and at[2] == win and at[3] == "BOTTOMLEFT", "hung under the window")
		ok(at[4] > x, "left to right")
		x = at[4]
		ok(t.w >= 6 * #strip(t.text.textValue) + 24, "a tab holds its words: " .. tostring(t.text.textValue))
	end
	local padList = win.padTabs()
	eq(#padList, 3, "LB / RB step through them")
	eq(Window.TourParts().tabs[1], ltabs[1], "the tours light them")
	-- (The To Learn switch here too, routes redesign 9a: left of Filter on the list, at its place on To Learn.)
	ok(W.learn:IsVisible() and not W.learn.line:IsShown(), "the To Learn switch on the Recipes list, unlit")
	W.learn:Click()
	Flush()
	eq(W.tab, "missing", "a press: To Learn")
	ok(W.learn:IsVisible(), "the switch stays")
	eq(Lay.Tabs()[1].key, "recipes", "and the first page tab is still Recipes")
	W.learn:Click()
	Flush()
	eq(W.tab, "recipes", "a press again: back on the list")
	ltabs[2]:Click()

	Flush()
	eq(W.tab, "queue", "a page tab's press opens its page")
	Window.SetTab("recipes")
	Flush()
	-- The recipe's details: the game's schematic, then ours.
	ok(DocRow("Chance of Skill Up"), "our skill-up chance under the schematic")
	local slot
	for _, o in ipairs(ALL) do if rawget(o, "itemID") == 4306 and o:IsVisible() then slot = o end end
	ok(slot and strip(slot.name.textValue):find("^%d+/3 "), "a reagent slot says have/need: " .. tostring(slot and slot.name.textValue))
	-- The craft bar: Create All [N], the spinner, Create; Queue in the details' corner.
	local lcb = W.craftBar
	eq(lcb.max.text.textValue, "Create All [12]", "Max is the game's Create All, with how many")
	eq(lcb.max.points[1][1], "LEFT", "at the bar's left")
	eq(lcb.queue.points[1][2], W.side, "Queue in the details' corner")
	local before = #CRAFTED
	lcb.max:Click()
	ok(#CRAFTED > before and CRAFTED[#CRAFTED][1] == 3839 and CRAFTED[#CRAFTED][2] == 12, "Create All makes all you can")
	if Craft.Making() then Craft.Cancel() end
	do   -- (materials for 99 of the route's step, which needs 12 more: the number on it is the one made)
		local recipes = rawget(ns, "Recipes")
		rawset(ns, "Recipes", { [3839] = { 197, { 125, 135, 140, 145 }, {}, { 4305, 1 } } })
		byID[3839].can = 99
		Window.Relayout()
		eq(lcb.max.text.textValue, "Create All [12]", "Create All names what it makes")
		lcb.max:Click()
		eq(CRAFTED[#CRAFTED][2], 12, "and makes that")
		Craft.Cancel()
		byID[3839].can = 12
		rawset(ns, "Recipes", recipes)
		Window.Relayout()
	end
	Craft.Cancel()
	Flush()
	-- Filter: our two filters in its menu, and a way to clear them.
	local filter
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o.text.textValue == "Filter" and o:IsVisible() then filter = o end
	end
	ok(filter, "a Filter button beside the search")
	MENU = nil
	filter:Click()
	ok(MENU and MENU.keys[1] == "canMake" and MENU.keys[2] == "skillUps", "its menu holds Can Make and Skill-Ups")
	MENU.onPick("canMake")
	Flush()
	eq(DaylightRecipesDB.win.canMake, true, "a pick turns the filter on")
	MENU = nil
	filter:Click()
	ok(MENU and MENU.keys[3] == "clear", "and offers to clear them")
	MENU.onPick("clear")
	Flush()
	eq(DaylightRecipesDB.win.canMake, nil, "cleared")
	-- The rows: the skill-up arrow before the name, the count after it.
	local lrow
	for _, o in ipairs(ALL) do
		if rawget(o, "entry") and o.entry.spell == 8762 and o:IsVisible() then lrow = o end
	end
	ok(lrow and lrow.__lay and lrow.__lay.arrow:IsShown(), "an orange recipe has the game's arrow")
	ok(lrow and strip(lrow.name.textValue) == "Silk Headband [4]", "its count after its name: " .. tostring(lrow and lrow.name.textValue))
	ok(lrow and not lrow.right:IsShown(), "not at the row's end")
	Hover("the Blizzard Layout")
	-- Other tabs: their page in the list's column, the details beside it.
	Window.SetTab("queue")
	Flush()
	eq(Window.Mode(), "layout", "the Queue in the layout")
	ok(W.side:IsShown(), "the details stay open")
	Window.SetTab("missing")
	Flush()
	local lvest
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and type(rawget(o, "left")) == "table" and o:IsVisible() and rawget(o, "onClick")
			and strip(o.left.textValue) == "Crimson Silk Vest" then lvest = o end
	end
	ok(lvest, "a missing recipe's row in the list's column")
	ok(lvest.parent.parent.parent ~= W.side, "the list's, not the details'")
	lvest.onClick("LeftButton", lvest)
	Flush()
	local ltepa = DocRow("Tepa")
	ok(ltepa and ltepa.parent.parent.parent == W.side, "its sources in the details")
	Window.SetTab("recipes")
	Flush()
	-- Details can't slide here (it would size the window).
	Window.SetDetails(false)
	Flush()
	SizeIs(Lay.Width(Lay.detailW), 560, "no slide in the layout")
	-- An alt's page: the whole width, no page tabs.
	Window.ShowAlt("Player-1", 171)
	Flush()
	ok(not W.side:IsShown() and #Lay.Tabs() == 0, "an alt's page: no details, no page tabs")
	Window.SetTab("recipes")
	Flush()
	-- Rolled up: the compact window's bar, every place of the layout put back.
	Window.SetRolled(true)
	Flush()
	eq(Window.Mode(), "rolled", "rolled up")
	eq(#Side(), 0, "no side tabs rolled up")
	eq(W.body:GetParent().points[1][5], -State.HEADER, "the column under the header again")
	Window.SetRolled(false)
	Flush()
	eq(Window.Mode(), "layout", "unrolled: the layout again")
	-- Off: the compact window, no reload.
	SETTINGS.blizzardLayout = nil
	Window.Relayout()
	Flush()
	ok(Window.Mode() ~= "layout", "off: the compact window")
	eq(#Side(), 0, "no side tabs")
	eq(#Lay.Tabs(), 0, "no page tabs under it")
	ok(W.tabRow:IsShown() and W.chipBar:IsShown(), "its tab row and chips back")
	eq(W.search.points[1][2], W.body, "the search back in the column")
	eq(lcb.points[1][2], W.body, "the craft bar too")
	eq(lcb.max.text.textValue, "Max 12", "Max again")
	eq(lcb.queue.points[1][2], lcb.minus, "Queue beside the count again")
	local insets = win.clampInsets
	ok(insets and insets[1] == 0 and insets[4] == 0, "the clamp is the frame's own again")
	ok(lrow and not lrow.__lay.arrow:IsShown() and lrow.right:IsShown(), "the rows as they were")
	NoLabelCut("the layout off again")
end, function()
	SETTINGS.blizzardLayout = nil
	FIGHT = false
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185], ns.LINES[129] = nil, nil
	S.line = 197
	DaylightRecipesDB.win.canMake = nil
	Window.Relayout()
	Flush()
end)

-- ---- The Blizzard Layout in Blizzard Style: the art outside our frame, the tabs off its edges -----
-- Host.Outset gives how far the titled window's art reaches (left 9, right 6, top 24, bottom 4):
-- the side tabs hang off the art's left edge, 60 under its top; the page tabs 22 in and 2 up from
-- its foot (Mainline/Blizzard_ProfessionsFrame.xml:12-20); the clamp takes both in.
Case("Blizzard Layout in Blizzard Style: tabs off the art's edges, the clamp round them", function()
	local Lay = ns.WinLayout
	local H = ns.Host
	H.Blizzard = function() return true end
	H.Chrome = function(_, o) if o and o.close then o.close.__bzTitle = true end return true end
	H.Retitle = function() end
	H.Dress = function() return true end
	H.Tab = function() return true end
	H.Inset = function() return nil end
	H.ScrollArt = function() return false end
	H.Atlas = function() return true end
	H.Looked = function() end
	H.Outset = function() return 9, 6, 24, 4 end
	win:Hide()
	Window.SessionStarted()
	Window.SetTab("recipes")
	SETTINGS.blizzardLayout = true
	Window.Relayout()
	Flush()
	eq(Window.Mode(), "layout", "on")
	local side = {}
	for _, o in ipairs(ALL) do
		local at = rawget(o, "points") and o.points[1]
		if o.kind == "Button" and rawget(o, "chip") and o:IsShown() and at and at[1] == "TOPRIGHT" and at[2] == win then
			side[#side + 1] = o
		end
	end
	table.sort(side, function(m1, m2) return m1.points[1][5] > m2.points[1][5] end)
	ok(#side > 0, "side tabs")
	eq(side[1].points[1][4], -9, "off the art's left edge")
	eq(side[1].points[1][5], -(60 - 24), "60 under the art's top")
	ok(side[1].art and side[1].art.bg:IsShown(), "on the game's side tab art")
	ok(not side[1].holder:IsShown(), "the look's own shell away")
	local ltabs = Lay.Tabs()
	ok(#ltabs == 3, "the page tabs")
	eq(ltabs[1].key .. "," .. ltabs[2].key .. "," .. ltabs[3].key, "recipes,queue,route",
		"Recipes, Queue, Route (To Learn is a view of Recipes since 2026-12-16)")
	for i = 2, 3 do

		eq(ltabs[i].points[1][4], ltabs[i - 1].points[1][4] + ltabs[i - 1].w + Lay.TAB_SPACING, "no gap before tab " .. i)
	end
	eq(ltabs[1].points[1][4], 22 - 9, "22 in from the art's left")
	eq(ltabs[1].points[1][5], 2 - 4, "2 up from the art's foot")
	eq(ltabs[1].h, 32, "the game's 32 high")
	for _, t in ipairs(ltabs) do ok(t.w >= 100, "at least 100 wide") end
	local picked = Lay.TabOf()[W.tab]
	ok(picked and picked.art.LeftActive:IsShown() and not picked.art.Left:IsShown(), "the open page's tab on the active art")
	local insets = win.clampInsets
	ok(insets and insets[1] == -(9 + side[1].w) and insets[2] == 6 and insets[3] == 24 and insets[4] == -34,
		"the clamp takes in the side tabs and the page tabs: " .. table.concat(insets or {}, ","))
	Hover("the Blizzard Layout in Blizzard Style")
	SETTINGS.blizzardLayout = nil
	Window.Relayout()
	Flush()
	insets = win.clampInsets
	ok(insets and insets[1] == -9 and insets[4] == -4, "off: the art's own clamp, as Host sets it")
end, function()
	SETTINGS.blizzardLayout = nil
	local H = ns.Host
	for _, k in ipairs({ "Blizzard", "Chrome", "Retitle", "Dress", "Tab", "Inset", "ScrollArt", "Atlas", "Looked", "Outset" }) do H[k] = nil end
	W.Blz.ready = nil
	Window.Relayout()
	Flush()
end)

-- ---- Blizzard Style art for every kit, First Aid too ---------------------------------------------
-- The rank bar's fill (Skillbar_Fill_Flipbook_<kit>) and the details' background
-- (Professions-Recipe-Background-<kit>), as the atlases the client has: its UiTextureAtlasElement
-- names (the local export, E:/daylight/gamedata/<build>; the case is skipped without it).
Case("Blizzard Style: each profession's rank bar fill and background art, First Aid's too", function()
	local names
	for _, build in ipairs({ "1.60.1.71309" }) do
		local fh = io.open("E:/daylight/gamedata/" .. build .. "/DBFilesClient/uitextureatlaselement.csv", "r")
		if fh then
			names = {}
			for line in fh:lines() do
				local n = line:match("^([^,]+),")
				if n then names[n:lower()] = true end
			end
			fh:close()
		end
	end
	if not names then return end
	ok(names["skillbar_fill_flipbook_firstaid"] == true, "the export read: " .. tostring(names["skillbar_fill_flipbook_firstaid"]))
	local H = ns.Host
	H.Blizzard = function() return true end
	H.Chrome = function(_, o) if o and o.close then o.close.__bzTitle = true end return true end
	H.Retitle = function() end
	H.Dress = function() return true end
	H.Tab = function() return true end
	H.Inset = function() return nil end
	H.ScrollArt = function() return false end
	H.Atlas = function(tex, atlas)
		if type(atlas) ~= "string" or not names[atlas:lower()] then return false end
		rawset(tex, "atlasName", atlas)
		return true
	end
	H.Looked = function() end
	H.Outset = function() return 9, 6, 24, 4 end
	local keepTexture = rawget(_G, "C_Texture")
	C_Texture = { GetAtlasInfo = function(atlas)
		if type(atlas) == "string" and names[atlas:lower()] then return { width = 1712, height = 1020 } end
	end }
	local keep = { line = S.line, skill = S.skill, max = S.max }
	win:Hide()
	Window.SessionStarted()
	Window.SetTab("recipes")
	SETTINGS.blizzardLayout = true
	local function shownAtlas(atlas)
		for _, o in ipairs(ALL) do
			if rawget(o, "atlasName") == atlas and o:IsVisible() then return true end
		end
		return false
	end
	-- (Each profession's skill line and its Enum.Profession name, the kit the game's art is named by:
	-- ProfessionConstantsDocumentation.lua, Professions.GetAtlasKitSpecifier.)
	local WANT = { [129] = "FirstAid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy",
		[182] = "Herbalism", [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering",
		[333] = "Enchanting", [356] = "Fishing", [393] = "Skinning" }
	for line, kit in pairs(WANT) do
		local had = ns.LINES[line]
		ns.LINES[line] = true
		S.line, S.skill, S.max = line, 79, 150
		for _, o in ipairs(ALL) do rawset(o, "atlasName", nil) end
		Window.Relayout()
		Flush()
		ok(shownAtlas("Skillbar_Fill_Flipbook_" .. kit), kit .. ": the rank bar's own fill")
		ok(shownAtlas("Professions-Recipe-Background-" .. kit), kit .. ": the details' own background")
		ns.LINES[line] = had
	end
	-- The round portrait: the icon cut past its own drawn frame (its light top bar showed under the
	-- circle mask as a white arc).
	local masked
	for _, o in ipairs(ALL) do
		if o.kind == "MaskTexture" and rawget(o.parent, "icon") and rawget(o.parent, "ring") then masked = o.parent.icon end
	end
	local tc = masked and rawget(masked, "texCoord")
	ok(tc and tc[1] > 0.05 and tc[3] > 0.05 and tc[2] < 0.95 and tc[4] < 0.95,
		"the portrait's icon is cut past its frame: " .. table.concat(tc or {}, ","))
	S.line, S.skill, S.max = keep.line, keep.skill, keep.max
	C_Texture = keepTexture
end, function()
	SETTINGS.blizzardLayout = nil
	local H = ns.Host
	for _, k in ipairs({ "Blizzard", "Chrome", "Retitle", "Dress", "Tab", "Inset", "ScrollArt", "Atlas", "Looked", "Outset" }) do H[k] = nil end
	W.Blz.ready = nil
	Window.Relayout()
	Flush()
end)

-- ---- without Glowey's Recipes: Data (DataLink.lua): the pages that need it say so --------------
Case("no data addon: Missing says it is missing or turned off; Recipes doesn't", function()
	S.mode = "win"
	local function Says(text)
		for _, o in ipairs(ALL) do
			local v = rawget(o, "textValue")
			if o.kind == "FontString" and type(v) == "string" and o:IsVisible() and strip(v):find(text, 1, true) then return true end
		end
		return false
	end
	NODATA = true
	for _, tab in ipairs({ "missing" }) do
		Window.SetTab(tab)
		Flush()
		ok(Says("Glowey's Recipes: Data is missing or turned off."), tab .. ": says the data addon is missing or turned off")
		ok(Says("Known recipes still craft."), tab .. ": and that crafting still works")
	end
	Window.SetTab("recipes")
	Flush()
	ok(not Says("is missing or turned off"), "the Recipes tab (the game's own recipes) says nothing of it")
	NODATA = false
	Window.SetTab("missing")
	Flush()
	ok(not Says("is missing or turned off"), "with the data back, Missing is itself again")
end, function()
	NODATA = false
	Window.SetTab("recipes")
	Flush()
end)

-- ---- a plugin's own tab (API.lua): after ours, its page drawn on our doc ----------------------------
-- (Last: the tab stays registered for the rest of the run.)
Case("a plugin's tab: after ours, its page drawn on our doc, the column within 520", function()
	local R = DaylightRecipes and DaylightRecipes.API
	ok(R and R.major == 1, "the public API")
	S.mode = "win"
	local before = #Window.TourParts().tabs
	local drawn = 0
	ok(R.RegisterTab("plugin", "Plugin", function(d, ctx)
		drawn = drawn + 1
		ok(ctx and ctx.pick and ctx.redraw, "its page has our context")
		d:Row({ left = "A Plugin Row" })
	end), "registered")
	ok(not R.RegisterTab("plugin", "Again", function() end), "a key taken is refused")
	ok(not R.RegisterTab("queue", "Mine", function() end), "and so is one of ours")
	Window.Render()
	Flush()
	local shown = Window.TourParts().tabs
	eq(#shown, before + 1, "one tab more")
	eq(shown[#shown].key, "plugin", "after ours")
	ok(W.col <= State.MAX_W, "the column within 520: " .. W.col)
	Window.SetTab("plugin")
	Flush()
	local found
	for _, o in ipairs(ALL) do
		local left = rawget(o, "left")
		if o.kind == "Button" and type(left) == "table" and o:IsVisible() and strip(left.textValue or "") == "A Plugin Row" then found = o end
	end
	ok(drawn > 0 and found, "its page drawn")
	eq(DaylightRecipesDB.win.tab, "plugin", "remembered like ours")
	NoLabelCut("a plugin's tab")
	Window.SetTab("recipes")
	Flush()
end)

-- A plugin's page picks a recipe you don't know (Profit: ctx.pickMissing) in the compact window,
-- no detail column: the Missing tab opens with it pinned, open with its sources, shown once (its
-- place first is test_missing.lua's).
Case("pickMissing in the compact window: pinned, open, once", function()
	local R = DaylightRecipes and DaylightRecipes.API
	S.mode = "win"
	if not Window.Shown() then Window.Toggle() end
	Window.SetRolled(false)
	if Window.Mode() == "expanded" then Window.ToggleDetails() for _ = 1, 10 do Tick(0.05) end end
	Flush()
	eq(Window.Mode(), "compact", "compact: no detail column")
	local picker
	ok(R.RegisterTab("picker", "Picker", function(d, ctx)
		picker = ctx
		d:Row({ left = "Learn It" })
	end), "a page that picks")
	Window.SetTab("picker")
	Flush()
	ok(picker and picker.pickMissing, "its context can pick a recipe to learn")
	-- (The Missing tab's details shut: its own remembered state.)
	DaylightRecipesDB.win.details = DaylightRecipesDB.win.details or {}
	DaylightRecipesDB.win.details.missing = false
	picker.pickMissing(8791)
	Flush()
	eq(Window.Mode(), "compact", "on Missing, compact")
	ok(not W.side:IsVisible(), "no detail column")
	eq(W.tab, "missing", "onto the Missing tab")
	local function InWindow(o)
		while o do
			if o == W.win then return true end
			o = o.parent
		end
		return false
	end
	local rows = {}
	for _, o in ipairs(ALL) do
		local left = rawget(o, "left")
		if o.kind == "Button" and type(left) == "table" and o:IsVisible() and InWindow(o) and type(left.textValue) == "string" and left.textValue ~= "" then
			rows[#rows + 1] = o
		end
	end
	local names, pinned = {}, nil
	for _, o in ipairs(rows) do
		local t = strip(o.left.textValue)
		names[#names + 1] = t
		if t == "Crimson Silk Vest" then pinned = pinned or o end
	end
	local count = 0
	for _, t in ipairs(names) do if t == "Crimson Silk Vest" then count = count + 1 end end
	eq(count, 1, "the pick shows once")
	local function Shows(text)
		for _, o in ipairs(ALL) do
			local left = rawget(o, "left")
			if o.kind == "Button" and type(left) == "table" and o:IsVisible() and InWindow(o) and strip(left.textValue or "") == text then return true end
		end
		return false
	end
	ok(Shows("Tepa"), "open: its sources under it")
	local listed = false
	for _, t in ipairs(names) do if t == "Pattern: Shadoweave Mask" then listed = true end end
	ok(listed, "the rest of the list follows")
	pinned.onClick("LeftButton", pinned)
	Flush()
	ok(not Shows("Tepa"), "a click lets it go: closed, back in its place")
	Window.SetTab("recipes")
	Flush()
end)

-- API.Showing(key) (4.1.1): whether a tab is on show now, so a plugin redraws only its own page
-- while it's up (Profit's gold watch). Its tab in our window, open, not rolled up, not someone
-- else's page; or one of the docked pane's tabs while the pane shows and isn't folded.
Case("API.Showing: a tab on show now, in the window or the docked pane", function()
	local R = DaylightRecipes and DaylightRecipes.API
	ok(type(R.Showing) == "function", "the API has Showing")
	S.mode = "win"
	if not Window.Shown() then Window.Toggle() end
	Window.SetTab("plugin")
	Flush()
	eq(R.Showing("plugin"), true, "the plugin's tab picked: showing")
	eq(R.Showing("recipes"), false, "ours isn't, meanwhile")
	Window.SetTab("recipes")
	Flush()
	eq(R.Showing("plugin"), false, "another tab picked: not showing")
	eq(R.Showing("recipes"), true, "the Recipes tab is")
	-- (Routes redesign 9a, 2026-12-16: the To Learn view keeps "missing", and answers to "learn" too.)
	Window.SetTab("learn")
	Flush()
	eq(W.tab, "missing", "SetTab(\"learn\"): the To Learn view")
	eq(R.Showing("missing"), true, "Showing(\"missing\"): the To Learn view is on show")
	eq(R.Showing("learn"), true, "Showing(\"learn\"): the same")
	eq(R.Showing("recipes"), false, "the Learned list isn't, meanwhile")
	eq(R.RegisterTab("learn", "Learn", function() end), false, "a plugin can't take the view's other name")
	Window.SetTab("plugin")

	Flush()
	Window.ShowAlt("Player-1", 171)
	Flush()
	eq(R.Showing("plugin"), false, "an alt's page over it: not showing")
	Window.SetTab("plugin")
	Flush()
	S.recipe = S.recipe or 8762
	Window.SetRolled(true)
	Flush()
	ok(W.Rolled(), "rolled up (a recipe picked: a craft bar to roll up to)")
	eq(R.Showing("plugin"), false, "rolled up: no page, not showing")
	Window.SetRolled(false)
	Flush()
	eq(R.Showing("plugin"), true, "unrolled: showing again")
	Window.Toggle()
	Flush()
	ok(not Window.Shown(), "the window shut")
	eq(R.Showing("plugin"), false, "the window shut: not showing")
	eq(R.Showing(nil), false, "no key: false")
	eq(R.Showing(42), false, "not a key: false")
	-- The docked pane (beside Daylight UI's window): its own tabs, Recipe to start.
	local Pane = ns.Pane
	S.mode = "dui"
	Pane.Render()
	Flush()
	ok(Pane.Shown(), "the pane shows")
	-- (2026-12-10 audit: listed for the controller without taking the focus from Daylight UI's
	-- window beside it: Blizzard's skipGamepadAutoFocus, framecontrolsmanager.lua:419, 433, 565.)
	eq(Pane.Root and Pane.Root() and Pane.Root().skipGamepadAutoFocus, true, "the pane never takes the controller's focus")
	eq(R.Showing("recipe"), true, "the pane's Recipe tab: showing")
	eq(R.Showing("missing"), false, "its To Learn tab isn't")
	eq(R.Showing("plugin"), false, "nor a plugin's tab (the pane has none)")
	Pane.SetFolded(true)
	for _ = 1, 10 do Tick(0.05) end
	eq(R.Showing("recipe"), false, "folded away: not showing")
	Pane.SetFolded(false)
	for _ = 1, 10 do Tick(0.05) end
end, function()
	S.mode = "win"
	if not Window.Shown() then Window.Toggle() end
	Window.SetTab("recipes")
	Flush()
end)

-- /recipes opened on Cooking or Fishing instead of the page last open (2026-11-28): the last page
-- was kept for the whole account, so an alt without that profession fell to the first in the list,
-- and a gathering page was never kept at all. Now each character keeps its own.
Case("4.0.0: /recipes opens on this character's last page", function()
	local asked = {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	GetProfessions = function() return 1, 2, nil, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 3 then return "Fishing", 8, 40, 75, 0, 30, 356 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		return realProfessionInfo(i)
	end
	ns.LINES[185] = true
	local realOurs = ns.Take.OursNow
	ns.Take.OursNow = function() return false end   -- (no trade skill open: away from a station)
	local function Closed() if Window.Shown() then Window.Toggle() end end
	local mine = W.MyProfessions()
	local primary
	for _, pr in ipairs(mine) do if pr.primary and pr.crafts then primary = pr break end end
	ok(primary, "a primary crafting profession to pick")
	local last = Window.Last()
	ok(last, "this character keeps its last page")
	-- an account-wide one from another character: not this one's
	last.line, last.gather = 999, nil
	Closed(); wipe(asked); Window.Toggle()
	eq(asked[1], primary.game, "a profession this character lacks: its first primary opens, not Cooking")
	-- the one it had open
	last.line = 185
	Closed(); wipe(asked); Window.Toggle()
	eq(#asked, 0, "Cooking last: not asked by line (the game opens only primaries that way; 5.1.1)")
	ok(Window.Shown(), "the window shows, its title bar a press away")
	-- a gathering page last: that page, with nothing asked of the game
	last.line, last.gather = primary.line, 356
	Closed(); wipe(asked); Window.Toggle()
	eq(#asked, 0, "no trade skill asked for")
	eq(W.gather, 356, "Fishing's page shows again")
	Closed()
	last.gather = nil
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	ns.Take.OursNow = realOurs
	C_TradeSkillUI.OpenTradeSkill = realOpen
end)

-- 5.1.1: the Professions key always opened Fishing (2026-12-08). The character's last page was
-- First Aid (its SavedVariables: last = { line = 129 }); the key ran /recipes' toggle, which asked
-- the game by skill line, OpenTradeSkill(129). The game opens only the primary professions by line
-- (3.0.1: Cooking and First Aid did not open from the menu that way), and opened another trade
-- skill: Fishing. Now the key casts the profession's own spell (Key.lua, Window.KeySpell), and
-- /recipes never asks by line for a secondary profession.
Case("5.1.1: First Aid last: the key casts First Aid, nothing is asked by line", function()
	local asked = {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	-- (As this client lists them: two primaries, then First Aid, Fishing, Cooking.)
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 3 then return "Fishing", 8, 120, 150, 0, 30, 356 end
		if i == 4 then return "First Aid", 9, 79, 150, 0, 60, 129 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	ns.LINES[185], ns.LINES[129] = true, true
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	-- (Herbalism's spell shows no crafting window; Fishing's does, as on Forever.)
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 5021 end
	ns.Take.OursNow = function() return false end   -- (no trade skill open)
	local function Closed() if Window.Shown() then Window.Toggle() end end
	local last = Window.Last()
	Closed()
	last.line, last.gather = 129, nil
	-- /recipes (no spell can be cast from a slash command): never OpenTradeSkill(129).
	wipe(asked)
	Window.Toggle()
	eq(asked[1], nil, "/recipes doesn't ask the game for First Aid by line (it opened Fishing)")
	ok(Window.Shown(), "the window shows instead")
	ok(Window.KeySpell == nil or Window.KeySpell() == nil, "with the window up the key casts nothing: it closes it")
	Closed()
	-- The key: First Aid's spell, the game's own way to open it.
	eq(Window.KeySpell and Window.KeySpell(), 5061, "the key casts First Aid's spell (its first in the spellbook)")
	-- A primary last: by line, as before (the game opens those); the key casts its spell.
	last.line = 197
	eq(Window.KeySpell(), 5011, "Tailoring last: the key casts Tailoring's spell")
	wipe(asked)
	Window.Toggle()
	eq(asked[1], 197, "/recipes asks for Tailoring by line")
	Closed()
	-- Fishing's page last: the key toggles (no spell), and the page shows.
	last.gather = 356
	eq(Window.KeySpell(), nil, "a gathering page last: nothing cast")
	last.gather = nil
	-- A trade skill open: the key only shows our window, never casts (that would close it).
	ns.Take.OursNow = function() return true end
	eq(Window.KeySpell(), nil, "a trade skill open: nothing cast")
	ns.Take.OursNow = function() return false end
end, function()
	local last = Window.Last()
	if last then last.line, last.gather = 197, nil end
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	ns.Take.OursNow = function() return TAKE.ours end
	C_TradeSkillUI.OpenTradeSkill = realOpen
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185], ns.LINES[129] = nil, nil
end)

-- 2026-12-21 (DDS-15's audit): the game's window on its professions book, up or not (Take.BookOn). The game
-- hides that page inside OpenTradeSkill, as our code, which taints the action bars: a primary profession
-- isn't asked for by line then, its page with the Open button shows instead.
Case("the game's window on its professions book: nothing is asked by line, the page's Open button casts", function()
	local asked, said, book = {}, {}, true
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	ns.Print = function(m) said[#said + 1] = m end
	GetProfessionInfo = function(i)
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 5021 end
	ns.Take.OursNow = function() return false end   -- (no trade skill open)
	ns.Take.BookOn = function() return book end
	S.mode = nil
	local last = Window.Last()
	local function Fresh()
		if Window.Shown() then Window.Toggle() end
		Flush()
		W.alt, W.gather = nil, nil
		last.line, last.gather = 197, nil
		wipe(asked)
		wipe(said)
	end
	local function OpenButton()
		for _, o in ipairs(ALL) do
			if o.kind == "Button" and o.text and o.text.textValue == "Open Tailoring" and o:IsVisible() then return o end
		end
	end
	Fresh()
	Window.Toggle()
	Flush()
	eq(#asked, 0, "/recipes: Tailoring isn't asked for by line")
	ok(Window.Shown(), "the window shows")
	eq(W.gather, 197, "on Tailoring's own page")
	local open = OpenButton()
	local a = open and type(open.padSecure) == "function" and open.padSecure()   -- luacheck: ignore 431/a
	eq(a and a.spell, 5011, "whose Open button casts its spell")
	Fresh()
	last.gather = 197
	eq(Window.KeySpell(), 5011, "that page seen last: the key still casts Tailoring's spell")
	last.gather = nil
	Window.OpenProfession(197, 197)
	Flush()
	eq(#asked, 0, "OpenProfession: not by line")
	eq(W.gather, 197, "its page shows")
	a = Window.OpenAttrs(197)
	eq(a and a.type, "spell", "OpenAttrs: a spell")
	eq(a and a.spell, 5011, "Tailoring's")
	Fresh()
	Window.LinkProfession(197, 197)
	Flush()
	eq(#asked, 0, "Link to Chat: not by line")
	eq(said[1], "Open Tailoring first, then link it.", "it says how")
	eq(Window.OpensByLine(999), true, "one we can't place: still true, with no entry to read")
	Window.OpenProfession(999, 999)
	Flush()
	eq(#asked, 0, "and OpenProfession doesn't ask for it either")
	-- The book not on, or a Take without BookOn: by line, as before.
	for _, how in ipairs({ "not on", "no BookOn" }) do
		book = false
		if how == "no BookOn" then ns.Take.BookOn = nil end
		Fresh()
		Window.Toggle()
		eq(asked[1], 197, how .. ": /recipes asks by line")
		eq(W.gather, nil, how .. ": no page in its place")
		Fresh()
		Window.OpenProfession(197, 197)
		eq(asked[1], 197, how .. ": OpenProfession too")
	end
end, function()
	local last = Window.Last()
	if last then last.line, last.gather = 197, nil end
	GetProfessionInfo = realProfessionInfo
	ns.Take.BookOn = nil
	ns.Take.OursNow = function() return TAKE.ours end
	ns.Print = function() end
	C_TradeSkillUI.OpenTradeSkill = realOpen
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	W.alt, W.gather = nil, nil
	Flush()
end)

-- Fishing as the last page, then Tailoring cast (TRADE_SKILL_SHOW with Tailoring's info): our
-- window shows Tailoring, and Tailoring is the last page from then on.
Case("5.1.1: Fishing's page last, Tailoring cast: Tailoring shows", function()
	local last = Window.Last()
	Window.ShowGather(356)
	eq(last.gather, 356, "Fishing's page is the last page")
	if Window.Shown() then Window.Toggle() end
	S.mode, S.line, S.name = nil, 197, "Tailoring"
	Window.SessionStarted()
	ok(Window.Shown(), "the window is up")
	eq(W.gather, nil, "not on Fishing's page")
	eq(S.mode, "win", "on the trade skill the game opened")
	eq(S.line, 197, "Tailoring")
	eq(last.line, 197, "Tailoring is the last page now")
	eq(last.gather, nil, "Fishing's page no longer is")
end, function()
	Flush()
end)

-- 5.2.0: every other way the window opens a profession (2026-12-08 triage, the key's cause): a
-- plain click asked the game by skill line, and for Cooking or First Aid the game opened Fishing.
-- Window.OpenAttrs gives the spell (cast through a secure button); OpenProfession and
-- LinkProfession never ask a secondary one by line; the page shown instead has an Open button that
-- stands in for the secure cast; a Doc row carries one too (the route's All Professions rows).
Case("5.2.0: Cooking and First Aid open by their spell, never by line", function()
	local asked, printed = {}, {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return true end
	GetProfessions = function() return 1, 2, 4, 3, 5 end
	GetProfessionInfo = function(i)
		if i == 3 then return "Fishing", 8, 120, 150, 0, 30, 356 end
		if i == 4 then return "First Aid", 9, 79, 150, 0, 60, 129 end
		if i == 5 then return "Cooking", 10, 153, 225, 0, 40, 185 end
		local name, icon, skill, max, n, _, line = realProfessionInfo(i)
		return name, icon, skill, max, n, i * 10, line
	end
	ns.LINES[185], ns.LINES[129] = true, true
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function(spell) return spell ~= 5021 end
	local realPrint = ns.Print
	ns.Print = function(m) printed[#printed + 1] = m end
	-- The secure action: each profession's own spell; a primary's too.
	local cookAttrs = Window.OpenAttrs(185)
	eq(cookAttrs and cookAttrs.spell, 5041, "Cooking: its spell")
	eq(cookAttrs and cookAttrs.type, "spell", "cast as a spell")
	local fa = Window.OpenAttrs(129)
	eq(fa and fa.spell, 5061, "First Aid: its spell")
	eq(S.line, 197, "(Tailoring is the one open)")
	eq(Window.OpenAttrs(197), nil, "the one open now: none (casting it again would close it)")
	FIGHT = true
	eq(Window.OpenAttrs(185), nil, "in a fight: no secure action (attributes can't change)")
	FIGHT = false
	-- A plain click (none of the secure ones took it): never by line for a secondary one.
	wipe(asked)
	Window.OpenProfession(185, 185)
	Flush()
	eq(asked[1], nil, "OpenProfession(Cooking) doesn't ask by line (it opened Fishing)")
	eq(W.gather, 185, "Cooking's own page shows instead")
	local open
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.text and type(o.text.textValue) == "string" and o.text.textValue == "Open %s"
			or (o.kind == "Button" and o.text and o.text.textValue == "Open Cooking") then
			if o:IsVisible() then open = o end
		end
	end
	ok(open ~= nil and type(open.padSecure) == "function", "its page: an Open button standing in for the secure cast")
	local pa = open and open.padSecure()
	eq(pa and pa.spell, 5041, "which casts Cooking's spell (the mouse's secure button and a controller's A)")
	FIGHT = true
	wipe(printed)
	Window.OpenProfession(129, 129)
	FIGHT = false
	eq(asked[1], nil, "in a fight: still never by line")
	ok(printed[1] ~= nil and printed[1]:find("First Aid", 1, true) ~= nil, "a line says First Aid opens after the fight")
	-- Link to Chat on a secondary one not open: nothing asked by line, a line says how.
	wipe(printed)
	Window.LinkProfession(185, 185)
	Flush()
	eq(asked[1], nil, "Link to Chat on Cooking doesn't ask by line")
	ok(printed[1] ~= nil and printed[1]:find("Cooking", 1, true) ~= nil, "a line says to open Cooking first")
	-- A primary one: by line, as before.
	Window.OpenProfession(197, 197)
	eq(asked[1], nil, "Tailoring, the one open: nothing asked")
	eq(W.gather, nil, "its recipes show again")
	ns.Print = realPrint
end, function()
	GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
	C_TradeSkillUI.OpenTradeSkill = realOpen
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	ns.LINES[185], ns.LINES[129] = nil, nil
	FIGHT = false
	Flush()
end)

-- Fix round 1 (2026-12-09 verifiers). (1) A cooldown tile's press on a profession the game refuses
-- to open: its page shows and stays while OpenRecipe waits (a line slipped into its wait loop
-- dropped any page 0.1 s later). (2) A page shown in a fight stays when the fight ends: the same
-- session taken back (Take.lua, SessionStarted(true)) left it for the recipes. A new session
-- still opens on the recipes.
Case("W11 round 2: pages stay while OpenRecipe waits and when a fight ends", function()
	local asked = {}
	C_TradeSkillUI.OpenTradeSkill = function(line) asked[#asked + 1] = line return false end
	ns.Take.OursNow = function() return false end
	-- (No trade skill open: Tailoring is asked for, and the game refuses.)
	local wasMode = S.mode
	S.mode = nil
	local other
	for _, pr in ipairs(W.MyProfessions()) do
		if pr.crafts and pr.primary then other = pr break end
	end
	ok(other, "a primary profession with recipes")
	Window.OpenRecipe(other.line, 12345)
	eq(W.gather, other.game, "refused: its page shows at once")
	Flush()
	eq(W.gather, other.game, "and is still the page after OpenRecipe's waiting (not dropped)")
	-- A page shown in a fight; the fight over, the same session is taken back.
	S.mode = "win"
	Window.ShowGather(other.game)
	Window.SessionStarted(true)
	Flush()
	eq(W.gather, other.game, "the fight over: the page shown in it stays")
	-- Another trade skill opened in the fight (the game frame not held then): its recipes, not the
	-- page from before the fight.
	Window.ShowGather(other.game)
	local realRead = ns.ReadProfession
	local lineBefore = S.line
	ns.ReadProfession = function() realRead() S.line = (lineBefore or 0) + 1000 end
	Window.SessionStarted(true)
	Flush()
	ns.ReadProfession = realRead
	eq(W.gather, nil, "the fight over, another profession open now: its recipes, the old page dropped")
	S.line = lineBefore
	Window.SessionStarted()
	Flush()
	eq(W.gather, nil, "a new session: its recipes")
	S.mode = wasMode
end, function()
	C_TradeSkillUI.OpenTradeSkill = realOpen
	ns.Take.OursNow = function() return TAKE.ours end
	W.alt, W.gather = nil, nil
	Flush()
end)

-- ---- Faint lines and washes in the VALUE ink; the dress seam (API minor 4) ----------------------------
Case("faint lines, tracks and washes: the VALUE ink at their old alphas, never a literal white", function()
	-- The old literal was white (1, 1, 1). VALUE is white in Glowey's look and in Blizzard Style
	-- (Host.lua's INK and GAME_INK), and with Daylight UI (DaylightUI/Style.lua:549 INK.VALUE): the same
	-- color as before in those looks; another look's VALUE colors them.
	local f = assert(io.open(ROOT .. "/Libs/GloweyLib/Host.lua", "r"))
	local host = f:read("*a")
	f:close()
	ok(host:find("TITLE = { 1, 1, 1 }, VALUE = { 1, 1, 1 }", 1, true), "Glowey's look: VALUE is white")
	ok(host:find("TITLE = { 1, 0.82, 0 }, VALUE = { 1, 1, 1 }", 1, true), "Blizzard Style: VALUE is white")
	for key, alpha in pairs({ headUnder = 0.06, skillBack = 0.08, tabUnder = 0.06 }) do
		local t = TINTS[W[key]]
		ok(t and t.role == "VALUE" and t.alpha == alpha and not t.vertex, key .. ": Host.Tint VALUE at " .. alpha)
	end
	local pb = TINTS[W.craftBar.progBack]
	ok(pb and pb.role == "VALUE" and pb.alpha == 0.08, "the craft bar's progress track: VALUE at 0.08")
	Window.Render()
	Flush()
	local seen, white = 0, {}
	for _, o in ipairs(ALL) do
		local c, from = rawget(o, "rgba"), rawget(o, "rgbaFrom")
		if o.kind == "Texture" and c and from and from:find("Window%a*%.lua$") then
			seen = seen + 1
			if c[1] == 1 and c[2] == 1 and c[3] == 1 then white[#white + 1] = from end
		end
	end
	ok(seen > 20, "the window's own textures were painted (" .. seen .. ")")
	eq(#white, 0, "no texture painted a literal white by the window's files: " .. table.concat(white, ", "))
end)

Case("API.OnDress: each part with its kind, those made before at once, later ones as made", function()
	local R = rawget(_G, "DaylightRecipes") and DaylightRecipes.API
	ok(R and R.minor == 4 and type(R.OnDress) == "function", "the public API, minor 4, has OnDress")
	eq(R.OnDress(nil), false, "a non-function: refused")
	local got, calls = {}, 0
	local function Dresser(part, kind) calls = calls + 1 got[part] = kind end
	ok(R.OnDress(Dresser), "registered")
	local function Count(kind) local n = 0 for _, k in pairs(got) do if k == kind then n = n + 1 end end return n end
	for _, b in ipairs(W.tabButtons) do eq(got[b], "tab", "a page tab") end
	eq(got[W.filters[1]], "toggle", "Can Make")
	eq(got[W.filters[2]], "toggle", "Skill-Ups")
	eq(got[W.search], "input", "the recipe search")
	for _, k in ipairs({ "make", "max", "minus", "plus", "queue", "stop" }) do eq(got[W.craftBar[k]], "button", "craft bar " .. k) end
	eq(got[W.closeButton], "close", "the close button")
	eq(got[W.rollButton], "iconButton", "Roll Up")
	eq(got[W.detailsButton], "iconButton", "Details")
	ok(Count("row") > 0, "the list's rows")
	ok(Count("chip") > 0, "the title bar's chips")
	ok(Count("input") >= 4, "the searches and the count box")
	ok(Count("scrollbar") >= 4, "the list's, the pages' and the details' thumbs")
	-- (The Professions page's Unlearn X, made earlier on its primary cards: a close button too.)
	local unlearn = 0
	for part, kind in pairs(got) do if kind == "close" and rawget(part, "prof") ~= nil then unlearn = unlearn + 1 end end
	ok(unlearn >= 1, "the Professions page's Unlearn X")
	-- Once each: registering again adds nothing.
	local before = calls
	ok(R.OnDress(Dresser), "the same one again: still registered")
	eq(calls, before, "and nothing handed twice")
	-- A part made later (a row as the list grows) reaches it as it is made; a dresser's error goes to
	-- the error handler, and the others still get the part.
	local bad = true
	R.OnDress(function() if bad then error("a dresser's own error") end end)
	local errs = #ERRORS
	local later = CreateFrame("Button", nil, W.list)
	W.Dress(later, "row")
	eq(got[later], "row", "a part made later: handed over as made")
	ok(#ERRORS > errs, "a dresser's error reached the error handler")
	bad = false
	for i = #ERRORS, 1, -1 do ERRORS[i] = nil end
end)

-- ---- The window's optional parts (Show Missing Tab, Show Profession Icons, Show Skill-Up Chance) -----
-- (In the window: the docked pane drawn earlier keeps its last page while it isn't in use.)
local function InWindow(o)
	local up = rawget(o, "parent")
	while up do
		if up == win then return true end
		up = rawget(up, "parent")
	end
	return false
end
local function RowNamed(text)
	for _, o in ipairs(ALL) do
		local l = rawget(o, "left")
		if o.kind == "Button" and type(l) == "table" and o:IsVisible() and InWindow(o) and strip(l.textValue) == text then return o end
	end
end
local function TextOnShow(text)
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and InWindow(o) and strip(o.textValue) == text then return true end
	end
	return false
end
local function ShownTabKeys()
	local out = {}
	for _, b in ipairs(W.tabButtons) do if b:IsShown() then out[#out + 1] = b.key end end
	return table.concat(out, " ")
end

Case("Show Missing Tab off: no tab, page, controller stop or press leads to Missing", function()
	W.gather, W.alt = nil, nil
	Window.SetTab("missing")
	Flush()
	eq(W.tab, "missing", "on: the Missing tab")
	SETTINGS.showMissing = false
	Window.Render()
	Flush()
	eq(W.tab, "recipes", "off while on it: the window shows Recipes")
	ok(not ShownTabKeys():find("missing", 1, true), "no Missing tab: " .. ShownTabKeys())
	ok(not W.learn:IsShown(), "nor the To Learn switch")
	ok(not Window.Parts().pageSearch:IsShown(), "nor its search")
	for _, b in ipairs(win.padTabs()) do ok(b.key ~= "missing", "LB / RB never step onto it") end
	Window.SetTab("missing")
	Flush()
	eq(W.tab, "recipes", "asked for (a tour, API.SetTab): Recipes")
	ok(not Window.ShowingMissing(), "the missing list is not on show")
	eq(Window.Parts().pageCtx.pickMissing, nil, "a page's unknown-recipe rows get no press (ctx.pickMissing nil)")
	-- (A saved Missing tab is what the window asks for after a login, as `want` above: State.TabFor.)
	eq(ns.WinState.TabFor("missing"), "recipes", "a saved Missing tab opens on Recipes")
	SETTINGS.showMissing = nil
	Window.Render()
	Flush()
	-- (Since 2026-12-16 the view has no tab button: its way in is the To Learn switch.)
	ok(W.learn:IsShown(), "on again: the To Learn switch is back")
	ok(type(Window.Parts().pageCtx.pickMissing) == "function", "and its press")
end, function()
	SETTINGS.showMissing = nil
	Window.SetTab("recipes")
	Flush()
end)

Case("Show Profession Icons off: the profession's name in the title bar opens the Professions page", function()
	W.gather, W.alt = nil, nil
	Window.SetTab("recipes")
	Window.Render()
	Flush()
	ok(W.chipBar:IsShown() and not W.nameButton:IsShown(), "on: the icons, no name")
	SETTINGS.profChips = false
	Window.Render()
	Flush()
	ok(not W.chipBar:IsShown(), "off: no icons in the title bar")
	ok(W.nameButton:IsShown(), "the profession's name stands there")
	ok(TextOnShow(S.name), "reading " .. tostring(S.name))
	-- (What the player reads: the name, then its skill, each shown, not empty, and wide enough for
	-- its words: "Cooking 4 / 75" in the owner's report.)
	local nameFs
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and o:GetParent() == W.nameButton then nameFs = o end
	end
	ok(nameFs ~= nil and strip(nameFs:GetText() or "") == S.name, "the name's text is set and on show")
	ok(nameFs ~= nil and nameFs:GetWidth() >= nameFs:GetUnboundedStringWidth(), "the name is not cut off")
	local skillText = ("%d / %d"):format(S.skill or 0, S.max or 0)
	ok((S.max or 0) > 0 and (W.headSkill:IsVisible() and strip(W.headSkill:GetText() or "") == skillText),
		"its skill beside it: " .. skillText)
	ok(not W.headSkill:IsTruncated(), "the skill is not cut off")
	eq(Window.TourParts().menu, W.nameButton, "the tour lights the name")
	W.nameButton:Click()
	Flush()
	eq(W.gather, W.PROFS, "its press opens the Professions page (every profession, to switch)")
	ok(W.nameButton:IsShown() and not W.chipBar:IsShown(), "still the name there, no icons")
	W.nameButton:Click()
	Flush()
	eq(W.gather, nil, "a second press: back to the profession")
	SETTINGS.profChips = nil
	Window.Render()
	Flush()
	ok(W.chipBar:IsShown() and not W.nameButton:IsShown(), "on again: the icons")
end, function()
	SETTINGS.profChips = nil
	W.gather = nil
	Window.Render()
	Flush()
end)

Case("Show Skill-Up Chance off: no chance in the details or the summary line", function()
	W.gather, W.alt = nil, nil
	Window.SetTab("recipes")
	Window.Select(8762)
	if Window.Mode() ~= "expanded" then Window.ToggleDetails() end
	for _ = 1, 10 do Tick(0.05) end
	Flush()
	ok(RowNamed("Chance of Skill Up"), "on: the details show the chance")
	ok(strip(W.summary.right.textValue or ""):find("Chance", 1, true), "and the summary line: " .. tostring(W.summary.right.textValue))
	SETTINGS.skillChance = false
	Window.Render()
	Flush()
	ok(not RowNamed("Chance of Skill Up"), "off: no chance row in the details")
	ok(not TextOnShow("Skill-Up"), "nor its heading")
	eq(strip(W.summary.right.textValue or ""), "", "the summary line's right side empty")
	ok(TextOnShow("Silk Headband"), "the rest of the details still drawn")
	SETTINGS.skillChance = nil
	Window.Render()
	Flush()
	ok(RowNamed("Chance of Skill Up"), "on again: back")
end, function()
	SETTINGS.skillChance = nil
	if Window.Mode() == "expanded" then Window.ToggleDetails() end
	for _ = 1, 10 do Tick(0.05) end
	Flush()
end)

-- ---- The Details panel's folds (owner's checklist, 2026-12-21: Show did nothing there) ----------------
-- New Layout, the Route tab, the real panel's doc: each fold pressed, its rows come and go, each press one draw,
-- the panel's scroll kept, its state right on another step. FAILS while that doc has no redraw (Window.lua).
do
	local detail = Window.Parts().detail
	local plan = ROUTE.Get(197)
	local wasLearn, wasFaction, wasLayout, wasWindow = plan.steps[1].learn, ns.Where.Faction, SETTINGS.newLayout, SETTINGS.window
	local function PanelRow(text)
		for _, o in ipairs(ALL) do
			local l = rawget(o, "left")
			if rawget(o, "doc") == detail and type(l) == "table" and o:IsVisible() and strip(l.textValue) == text then return o end
		end
	end
	local function Right(text) local r = PanelRow(text) return r and strip(r.right.textValue) end
	Case("Details panel: every fold's Show and Hide work", function()
		Load("WindowPreview.lua")
		SETTINGS.newLayout, SETTINGS.window = true, "recipes"
		eq(S.line, 197, "(Tailoring open)")
		ROUTE.Kept = function()
			return { plan = plan, ctx = { guide = { recipes = { [3839] = { yellow = 155, grey = 166, ups = 1 },
				[8762] = { yellow = 170, grey = 191, ups = 1 } } } } }
		end
		ns.RouteGuide = { Chance = function(r, s) return s < r.yellow and 1 or math.max(0, (r.grey - s) / (r.grey - r.yellow)) end }
		plan.steps[1].learn = { how = "vendor", item = 99001, npcs = { 4001 } }
		ns.VendorFaction = { [4001] = { 576, 3 } }
		ns.RepQuests = { [576] = { { 8466, 150, 1, "Beads for Brerufa" }, { 8467, 250, 1, "Feathers for Grazle" } } }
		ns.Where.Faction = function() return "Barkskin Burrow" end
		W.gather, W.alt = nil, nil
		Window.SetTab("route")
		if Window.Mode() ~= "expanded" then Window.ToggleDetails() end
		for _ = 1, 10 do Tick(0.05) end
		ns.RoutePage.Pick(197, 3839, nil, 150)
		Window.Render()
		Flush()
		eq(Window.Mode(), "expanded", "(the panel open)")
		-- (A scroll that keeps its offset within the page, as the game's does.)
		local s, at = detail.scroll, 0
		local function Range() return math.max(0, detail.child:GetHeight() - 200) end
		rawset(s, "GetHeight", function() return 200 end)
		rawset(s, "GetVerticalScroll", function() return at end)
		rawset(s, "GetVerticalScrollRange", function() return Range() end)
		rawset(s, "SetVerticalScroll", function(_, v) at = math.max(0, math.min(v, Range())) end)
		local draws, begin = 0, detail.Begin
		detail.Begin = function(...) draws = draws + 1 return begin(...) end
		s:SetVerticalScroll(40)
		local quests = "2 Quests · +400 Reputation"
		-- (The fold, a row of its section. The quests' fold is inside Reputation's, open by then.)
		local FOLDS = { { "Chance by Skill Point", "Skill 150-155 · Every Craft" }, { "Reputation", "Barkskin Burrow" },
			{ quests, "Beads for Brerufa" } }
		for _, f in ipairs(FOLDS) do
			local name, inside = f[1], f[2]
			eq(Right(name), "Show", name .. ": closed")
			ok(not PanelRow(inside), name .. ": its rows away")
			for _, want in ipairs({ "Hide", "Show", "Hide" }) do
				draws = 0
				PanelRow(name):Click()
				Flush()
				eq(draws, 1, name .. ": one draw a press")
				eq(Right(name), want, name .. ": pressed, reads " .. want)
				eq(PanelRow(inside) ~= nil, want == "Hide", name .. ": its rows with it")
				eq(at, 40, name .. ": the panel's scroll kept")
			end
		end
		-- (Its size changing never draws it: its width is fixed.)
		draws = 0
		s.scripts.OnSizeChanged(s, 300)
		Flush()
		eq(draws, 0, "a change of size: no draw")
		-- Another step picked: still open, with that step's own rows; closed there, closed on the first too.
		ns.RoutePage.Pick(197, 8762, nil, 165)
		Window.Render()
		eq(Right("Chance by Skill Point"), "Hide", "another step: still open")
		ok(PanelRow("Skill 165-170 · Every Craft") and not PanelRow("Skill 150-155 · Every Craft"), "with its own rows")
		PanelRow("Chance by Skill Point"):Click()
		eq(Right("Chance by Skill Point"), "Show", "closed there")
		ns.RoutePage.Pick(197, 3839, nil, 150)
		Window.Render()
		eq(Right("Chance by Skill Point"), "Show", "and on the first step")
	end, function()
		detail.Begin = nil
		for _, k in ipairs({ "GetHeight", "GetVerticalScroll", "GetVerticalScrollRange", "SetVerticalScroll" }) do rawset(detail.scroll, k, nil) end
		detail.state.fold = nil
		plan.steps[1].learn, ns.Where.Faction = wasLearn, wasFaction
		ROUTE.Kept, ns.RouteGuide, ns.VendorFaction, ns.RepQuests, ns.Preview = nil, nil, nil, nil, nil
		SETTINGS.newLayout, SETTINGS.window = wasLayout, wasWindow
		if Window.Mode() == "expanded" then Window.ToggleDetails() end
		for _ = 1, 10 do Tick(0.05) end
		Window.SetTab("recipes")
		Flush()
	end)

	-- (2026-12-21: with Sold in This Zone or Learnable Now on, an open step said "Pick a recipe." under its ledger.)
	local step
	for _, st in ipairs(plan.steps) do if st.spell == 8762 then step = st end end
	Case("Details panel: a step's recipe that To Learn's filters hide still says where to get it", function()
		Load("WindowPreview.lua")
		SETTINGS.newLayout, SETTINGS.window = true, "recipes"
		SETTINGS.soldHere, SETTINGS.learnableOnly = true, true
		step.spell = 8791
		ROUTE.Kept = function()
			return { plan = plan, ctx = { guide = { recipes = { [3839] = { yellow = 155, grey = 166, ups = 1 },
				[8791] = { yellow = 170, grey = 191, ups = 1 } } } } }
		end
		ns.RouteGuide = { Chance = function(r, s) return s < r.yellow and 1 or math.max(0, (r.grey - s) / (r.grey - r.yellow)) end }
		W.gather, W.alt = nil, nil
		Window.SetTab("route")
		if Window.Mode() ~= "expanded" then Window.ToggleDetails() end
		for _ = 1, 10 do Tick(0.05) end
		ns.RoutePage.Pick(197, 8791, nil, 165)
		Window.Render()
		Flush()
		eq(Window.Mode(), "expanded", "(the panel open)")
		ok(PanelRow("Crimson Silk Vest"), "the step's recipe, by its name")
		ok(PanelRow("Tepa"), "and who teaches it")
		ok(not TextOnShow("Pick a recipe."), "never Pick a recipe.")
		-- (The To Learn tab itself: its list stays filtered.)
		eq(#ns.Where.Missing(""), 0, "(the list hides it)")
	end, function()
		step.spell = 8762
		SETTINGS.soldHere, SETTINGS.learnableOnly = nil, nil
		ns.RoutePage.Pick(197, 3839, nil, 150)
		ROUTE.Kept, ns.RouteGuide, ns.Preview = nil, nil, nil
		SETTINGS.newLayout, SETTINGS.window = wasLayout, wasWindow
		if Window.Mode() == "expanded" then Window.ToggleDetails() end
		for _ = 1, 10 do Tick(0.05) end
		Window.SetTab("recipes")
		Flush()
	end)
end

-- ---- Closed in a fight (owner, 2026-12-21) -------------------------------------------------------------
do
	local realPrint, wasMode, wasOurs = ns.Print, S.mode, TAKE.ours
	local said, asked = {}, 0
	local function Begin()
		said, asked = {}, 0
		ns.Print = function(m) said[#said + 1] = m end
		C_TradeSkillUI.OpenTradeSkill = function() asked = asked + 1 return true end
		NOW = NOW + 5
	end
	-- The window up again on Tailoring's recipes, as every other case leaves it.
	local function Restore()
		FIGHT = false
		ns.Print, C_TradeSkillUI.OpenTradeSkill = realPrint, realOpen
		ns.Host.Shown, win.__gloweyWin = nil, nil
		TAKE.ours, S.mode = wasOurs, wasMode
		W.alt, W.gather = nil, nil
		if not Window.Shown() then Window.Toggle(true) end
		Flush()
	end
	Case("closed in a fight: nothing opens it, nothing is asked of the game, one line a second", function()
		Begin()
		TAKE.ours, S.mode = false, nil
		W.alt, W.gather = nil, nil
		win:Hide()
		Flush()
		local last = Window.Last()
		last.line, last.gather = 197, nil
		FIGHT = true
		local OPENERS = {
			{ "Toggle", function() Window.Toggle() end },
			{ "ShowGather", function() Window.ShowGather(356) end },
			{ "ShowAlt", function() Window.ShowAlt("Player-1", 171) end },
			{ "OpenProfession, a primary", function() Window.OpenProfession(197, 197) end },
			{ "OpenProfession, a secondary", function() Window.OpenProfession(185, 185) end },
			{ "OpenRecipe", function() Window.OpenRecipe(197, 8762) end },
		}
		for _, o in ipairs(OPENERS) do
			o[2]()
			Flush()
			ok(not Window.Shown(), o[1] .. ": stays closed")
			eq(W.gather, nil, o[1] .. ": no gathering page kept for later")
			eq(W.alt, nil, o[1] .. ": nor an alt's")
			eq(last.line, 197, o[1] .. ": the last page as it was")
			eq(last.gather, nil, o[1] .. ": and no gathering page there")
		end
		eq(asked, 0, "the game is never asked to open a profession")
		eq(#said, 1, "all within a second: one line")
		eq(said[1], "Blocked in combat.", "its words")
		NOW = NOW + 0.5
		Window.Toggle()
		eq(#said, 1, "half a second on: no other")
		NOW = NOW + 1
		Window.Toggle()
		eq(#said, 2, "a later press: said again")
		FIGHT = false
		Window.Toggle(true)
		Flush()
		ok(Window.Shown(), "after the fight it opens")
		eq(#said, 2, "with nothing said")
		-- (Up in a fight, which can't happen by itself: not blocked, so a press still closes it.)
		FIGHT = true
		eq(Window.Blocked(), false, "a window that is up isn't blocked")
	end, Restore)

	Case("a fight starts: the window closes at once, one line; closed or fading, none", function()
		Begin()
		TAKE.ours = false
		ok(Window.Shown(), "(up)")
		local list, n = CHAR.queue, #CHAR.queue
		ns.Queue.Add(8762, 2)
		local added = #CHAR.queue
		-- (The event may come before the lockdown: hidden either way, with no fade to wait for.)
		Window.FightStarts()
		ok(not Window.Shown(), "hidden at once")
		eq(#said, 1, "one line")
		eq(said[1], "Closed. Combat started.", "its words")
		eq(CHAR.queue, list, "the queue is the same one")
		eq(#CHAR.queue, added, "with the same entries")
		Window.FightStarts()
		eq(#said, 1, "already closed: nothing said")
		Flush()
		ok(not Window.Shown(), "and it stays closed")
		-- (Closed a moment before and still fading out: GloweyLib's Host.Shown says no, the frame yes.)
		Window.Toggle(true)
		Flush()
		ok(Window.Shown(), "(up again)")
		win.__gloweyWin = "room"
		ns.Host.Shown = function() return false end
		Window.FightStarts()
		ok(not Window.Shown(), "fading: gone at once too")
		eq(#said, 1, "with nothing said")
		while #CHAR.queue > n do table.remove(CHAR.queue) end
	end, Restore)

	-- (WindowMenu.lua shows the window again a moment after an unlearn: not in a fight.)
	local realMine, realPad = GetProfessions, ns.Pad.On
	Case("an unlearn shows the window again a moment later; a fight begun meanwhile leaves it closed", function()
		Begin()
		TAKE.ours, S.mode = false, nil
		ns.Pad.On = function() return true end
		-- Herbalism unlearned with the window closed, the fight begun (or not) before it shows again.
		local function Unlearn(fight)
			GetProfessions = realMine
			Menu.Fresh()
			local herb = Window.Prof(182)
			ok(herb and herb.primary, "(Herbalism, a primary one)")
			Menu.Unlearn(herb)
			local box = Menu.UnlearnBox()
			box.yes.scripts.OnClick(box.yes)
			box.yes.scripts.OnClick(box.yes)
			win:Hide()
			Flush()
			local a, _, c, d, e = realMine()   -- luacheck: ignore 431/a
			GetProfessions = function() return a, nil, c, d, e end
			Menu.Fresh()
			Fire("SKILL_LINES_CHANGED")
			FIGHT = fight
			Flush()
		end
		Unlearn(false)
		ok(Window.Shown(), "no fight: it is up again")
		eq(#said, 0, "with nothing said")
		Unlearn(true)
		ok(not Window.Shown(), "a fight: it stays closed")
		eq(#said, 1, "one line")
		eq(said[1], "Blocked in combat.", "its words")
	end, function()
		GetProfessions, ns.Pad.On = realMine, realPad
		Menu.Fresh()
		Restore()
	end)
end

if #FAILED > 0 then error(#FAILED .. " case(s) failed: " .. table.concat(FAILED, " || ")) end
if #ERRORS > 0 then error("an error reached the error handler: " .. ERRORS[1]) end
return ("ok, %d checks"):format(checks)
