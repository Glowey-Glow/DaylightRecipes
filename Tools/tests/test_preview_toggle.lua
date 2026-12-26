-- New Layout (Preview) (WindowPreview.lua, DDS batch 20261220-211615-032550, contract C1-C5): the one
-- setting "newLayout", read by ns.Preview.On(); the Blizzard Layout not drawn while it is on, its own
-- setting never written; Window.lua's SettingChanged laying the window out again, held in a fight and
-- said once; switched through ns.Set, as the options' toggle does (Core.lua), with no row for it on the
-- Professions page (owner, 2026-12-23: the look settings are only in the options). Absent key, false, true,
-- on/off repeated, a reload, both Blizzard Layout settings, the docked pane, and nothing crafted, queued or
-- bought by a switch.
-- The window world is test_window_smoke.lua's own (its first part, the same stand-ins, copied: a test
-- file can't load another), with three changes: SettingChanged heard (ns.me.On), ns.Print kept, and
-- WindowPreview.lua loaded after WindowLayout.lua as the .toc has it.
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

-- (The harness's T: every check counted in its summary.)
local function ok(cond, what) return T.ok(cond, what) end
local function eq(got, want, what) return T.eq(got, want, what) end

-- ---- the game ----------------------------------------------------------------------------------
local FIGHT = false
local NOW = 100
local ERRORS = {}
local timers = {}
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
SetMotionScriptsWhileDisabled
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
function IMPL.SetScript(self, name, fn) self.scripts[name] = fn end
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
-- (No text is cut here; one cut in a wide font: test_window_smoke.lua.)
function IMPL.IsTruncated() return false end
function IMPL.GetFont() return "font", 12, "" end
function IMPL.CreateTexture(self) return NewObj("Texture", nil, self) end
function IMPL.CreateFontString(self) return NewObj("FontString", nil, self) end
function IMPL.CreateMaskTexture(self) return NewObj("MaskTexture", nil, self) end
function IMPL.SetTexCoord(self, ...) rawset(self, "texCoord", { ... }) end
function IMPL.SetClampRectInsets(self, l, r, t, b) rawset(self, "clampInsets", { l, r, t, b }) end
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
-- (DataLink.lua's: whether Glowey's Recipes: Data is there. A case below turns it off.)
local NODATA = false
ns.DATA_TITLE = "Glowey's Recipes: Data"
ns.HasData = function() return not NODATA end
ns.ReadProfession = function() return true end
ns.Ask = function(name, ...) return C_TradeSkillUI[name] and C_TradeSkillUI[name](...) end
local HEARD = {}
ns.me = { On = function(event, fn) HEARD[event] = HEARD[event] or {} table.insert(HEARD[event], fn) end, AttachCraftPane = function() return NewObj("Frame", nil, UIParent) end }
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
	Menu = function()
		if not DROPDOWN then
			local catcher = NewObj("Button", nil, UIParent)
			catcher:SetFrameStrata("FULLSCREEN_DIALOG")
			local box = NewObj("Frame", nil, catcher)
			box:SetFrameLevel(catcher:GetFrameLevel() + 5)
			DROPDOWN = { catcher = catcher, box = box }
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
ns.Pad = {
	On = function() return true end,
	Follow = function(frame, close) frame.padClose = close end,
	Popup = function(frame, close) frame.padClose = close end,
	Settle = function() end, Front = function() end, KeepOff = function() end, Remember = function() end,
	Skip = function() end,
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
	Missing = function() return MISSING end,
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
-- (New Layout (Preview): its own file, right after WindowLayout.lua in the .toc.)
Load("WindowPreview.lua")

local Window, W, Menu = ns.Window, ns.Win, ns.WinMenu
local S = ns.state

local function SizeIs(w, h, what)
	local win = W.win
	ok(win.w == w and win.h == h, ("%s: the window is %s x %s (wanted %s x %s)"):format(what, tostring(win.w), tostring(win.h), w, h))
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
-- ---- New Layout (Preview) ------------------------------------------------------------------------
local P, Lay = ns.Preview, ns.WinLayout

-- A case and its clean-up (run whether it passed or not), counted by the harness's T.case.
-- Runs fn and its clean-up, then fails on any error reported meanwhile: Window.lua's Draw catches a page's error and only
-- hands it to geterrorhandler(). A case that expects one takes it out of ERRORS itself.
local function Checked(fn, after)
	local good, err = pcall(fn)
	local tidy, bad = true, nil
	if after then tidy, bad = pcall(after) end
	local reported = ERRORS
	ERRORS = {}
	if not good then error(err, 0) end
	if not tidy then error(bad, 0) end
	if #reported > 0 then error("an error was reported: " .. table.concat(reported, " | "), 0) end
end
local function Case(name, fn, after)
	T.case(name, function() Checked(fn, after) end)
end

-- The normal settings path's stand-in: the value saved, then SettingChanged for it, as Core.lua's
-- ns.Set (GloweyLib Settings.Set: DaylightUI:Set, then SettingChanged) does.
local SETS = 0
SETTINGS.window = "recipes"
-- (GloweyLib Host's fight calls, as the plugin's ns.Host wraps them (Host.lua:3840-3844, the host bound):
-- Fighting, and AfterFight(fn, key): at once out of a fight, else the latest ask per key at its end.)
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
ns.Set = function(key, value)
	SETS = SETS + 1
	SETTINGS[key] = value
	for _, fn in ipairs(HEARD.SettingChanged or {}) do fn("DaylightRecipes", key) end
	return true
end

-- What a switch must keep: tab, pick, the count typed, the search, the spot and the saved state.
local function Flat(t, pre, out)
	out = out or {}
	for k, v in pairs(t or {}) do
		local key = (pre or "") .. tostring(k)
		if type(v) == "table" then Flat(v, key .. ".", out) else out[key] = tostring(v) end
	end
	return out
end
local function Snapshot()
	return { tab = W.tab, recipe = S.recipe, count = W.craftBar.count.textValue, search = W.search and W.search.textValue,
		left = win.left, bottom = win.bottom, db = Flat(DaylightRecipesDB.win), queue = #CHAR.queue, crafted = #CRAFTED,
		route = #ROUTE.calls }
end
local function Same(a, b, what)
	for _, k in ipairs({ "tab", "recipe", "count", "search", "left", "bottom", "queue", "crafted", "route" }) do
		eq(tostring(b[k]), tostring(a[k]), what .. ": " .. k .. " kept")
	end
	for k, v in pairs(a.db) do eq(b.db[k], v, what .. ": saved window state " .. k .. " kept") end
	for k, v in pairs(b.db) do eq(a.db[k], v, what .. ": no saved window state added (" .. k .. ")") end
end

-- The Professions page, opened if it isn't; then the setting switched while it is on show.
local function OnPage()
	if W.gather ~= W.PROFS then W.chipMore:Click() Flush() end
end
local function Switch(on)
	OnPage()
	ns.Set("newLayout", on)
	Flush()
end
-- How many texts on show name a look setting (none: they are only in the options).
local function LookWords()
	local n = 0
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() then
			local text = strip(o.textValue)
			if text:find("New Layout", 1, true) or text:find("Card Look", 1, true) then n = n + 1 end
		end
	end
	return n
end
local function Back()
	if W.gather == W.PROFS then W.chipMore:Click() Flush() end
end

-- (Reported while the window opened, before any case: a failure of its own.)
if #ERRORS > 0 then T.failed[#T.failed + 1] = "opening the window [an error was reported: " .. table.concat(ERRORS, " | ") .. "]" end
ERRORS = {}
Case("absent key: off, the window as it was", function()
	SETTINGS.newLayout = nil
	eq(P.On(), false, "no key: off")
	eq(Lay.On(), false, "the Blizzard Layout off too (its own setting off)")
	eq(Window.Mode(), "compact", "the compact window")
	SETTINGS.newLayout = false
	eq(P.On(), false, "false: off")
end)

Case("the setting turns it on through ns.Set, and again off; nothing else changes", function()
	SETTINGS.newLayout = nil
	Window.SetTab("recipes")
	Window.Select(8762)
	W.craftBar.count:SetText("3")
	Flush()
	local before = Snapshot()
	local sets = SETS
	Switch(true)
	eq(SETS, sets + 1, "one write through ns.Set")
	eq(SETTINGS.newLayout, true, "saved: true")
	eq(P.On(), true, "Preview.On() is true")
	ok(not Menu.Shown(), "no dropdown left open")
	Back()
	Same(before, Snapshot(), "switched on")
	Switch(false)
	eq(SETS, sets + 2, "again one write")
	eq(SETTINGS.newLayout, false, "switched again: false")
	eq(P.On(), false, "off")
	Back()
	Same(before, Snapshot(), "switched off")
end, nil)

Case("on and off five times: the same frames, nothing crafted, queued or bought", function()
	SETTINGS.newLayout = nil
	Switch(true)
	Switch(false)
	local frames, crafted, queued, calls = #ALL, #CRAFTED, #CHAR.queue, #ROUTE.calls
	for i = 1, 5 do
		Switch(true)
		eq(P.On(), true, "round " .. i .. ": on")
		Switch(false)
		eq(P.On(), false, "round " .. i .. ": off")
	end
	eq(#ALL, frames, "no frame made by switching again (the pooled rows reused)")
	eq(#CRAFTED, crafted, "nothing crafted")
	eq(#CHAR.queue, queued, "nothing queued")
	eq(#ROUTE.calls, calls, "the route not asked to queue or switch")
	Back()
end)

Case("Window.lua hears newLayout once: one handler, the window laid out again", function()
	local n = #(HEARD.SettingChanged or {})
	ok(n >= 1, "SettingChanged heard")
	local renders = 0
	local real = Window.Render
	Window.Render = function(...) renders = renders + 1 return real(...) end
	SETTINGS.newLayout = true
	for _, fn in ipairs(HEARD.SettingChanged) do fn("DaylightRecipes", "newLayout") end
	Window.Render = real
	eq(renders, 1, "one relayout for one change")
	SETTINGS.newLayout = nil
	for _, fn in ipairs(HEARD.SettingChanged) do fn("DaylightRecipes", "newLayout") end
	Flush()
end)

Case("in a fight: the new layout waits for its end, said once; the setting saved at once", function()
	SETTINGS.newLayout = nil
	Flush()
	PRINTED = {}
	local renders = 0
	local real = Window.Render
	Window.Render = function(...) renders = renders + 1 return real(...) end
	local before = Snapshot()
	FIGHT = true
	ns.Set("newLayout", true)
	eq(SETTINGS.newLayout, true, "the setting saved at once")
	eq(P.On(), false, "Preview.On() holds the layout on screen (off) until the fight ends")
	eq(renders, 0, "no relayout in the fight")
	eq(#PRINTED, 1, "one line said")
	eq(PRINTED[1], "New Layout (Preview) switches once the fight ends.", "what it says")
	ns.Set("newLayout", false)
	ns.Set("newLayout", true)
	eq(#PRINTED, 1, "pressed again in the same fight: no second line")
	eq(renders, 0, "still no relayout")
	FightEnds()
	eq(renders, 1, "the fight over: laid out once (one key waiting)")
	eq(P.On(), true, "on")
	Same(before, Snapshot(), "switched over a fight")
	ns.Set("newLayout", false)
	Flush()
	eq(renders, 2, "out of a fight: at once")
	eq(#PRINTED, 1, "and nothing said")
	FIGHT = true
	ns.Set("newLayout", true)
	eq(#PRINTED, 2, "a later fight says it again")
	FightEnds()
	ns.Set("newLayout", false)
	Flush()
	Window.Render = real
end, function() FIGHT = false end)

-- (DDS-14 D1 / DDS-15 P3-1: any other paint in the fight (a bag change's ns.Changed, List.Paint) draws the
-- layout still on screen, never the new one: the rows stay 20 tall, the Blizzard Layout keeps its 680.)
local function RecipeRow()
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") and o.entry.spell then return o end
	end
end
Case("in a fight, another paint before its end: the old rows (20 tall), then 34 once it ends", function()
	SETTINGS.newLayout = nil
	Window.SetTab("recipes")
	W.list.h = 340
	W.list.scripts.OnSizeChanged(W.list)
	Window.Relayout()
	Flush()
	ok(RecipeRow() ~= nil, "a recipe row on show")
	eq(RecipeRow().h, 20, "before: 20 tall")
	FIGHT = true
	ns.Set("newLayout", true)
	ns.Changed()
	Flush()
	ns.WinList.Paint()
	eq(RecipeRow().h, 20, "a redraw in the fight: still 20 tall")
	ok(not (RecipeRow().sub and RecipeRow().sub:IsShown()), "and no sub line")
	ns.Set("newLayout", false)
	ns.Set("newLayout", true)
	ns.Changed()
	Flush()
	eq(RecipeRow().h, 20, "switched twice more in the same fight: still the old layout")
	FightEnds()
	eq(RecipeRow().h, 34, "the fight over: 34 tall")
	eq(P.On(), true, "and on")
	ns.Set("newLayout", false)
	Flush()
	eq(RecipeRow().h, 20, "off out of a fight: at once")
end, function() FIGHT = false SETTINGS.newLayout = nil Window.Relayout() Flush() end)

Case("in a fight with the Blizzard Layout on: it stays (mode and size) until the fight ends", function()
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	SETTINGS.newLayout = nil
	SETTINGS.blizzardLayout = true
	Window.Relayout()
	Flush()
	eq(Window.Mode(), "layout", "the Blizzard Layout")
	local w0, h0 = W.win.w, W.win.h
	FIGHT = true
	ns.Set("newLayout", true)
	ns.Changed()
	Flush()
	eq(Lay.On(), true, "in the fight: Lay.On still true")
	eq(Window.Mode(), "layout", "still the Blizzard Layout")
	eq(W.win.w, w0, "its width kept (" .. tostring(w0) .. ")")
	eq(W.win.h, h0, "and height")
	FightEnds()
	ok(Window.Mode() ~= "layout", "the fight over: the preview")
	eq(Lay.On(), false, "the Blizzard Layout gives way")
end, function()
	FIGHT = false
	SETTINGS.blizzardLayout, SETTINGS.newLayout = nil, nil
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	Window.Relayout()
	Flush()
end)

Case("both Blizzard Layout settings: preview first, blizzardLayout never written", function()
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	SETTINGS.newLayout = nil
	SETTINGS.blizzardLayout = true
	Window.Relayout()
	Flush()
	eq(Window.Mode(), "layout", "Blizzard Layout on, preview off: the Blizzard Layout")
	ns.Set("newLayout", true)
	Flush()
	eq(Lay.On(), false, "preview on: the Blizzard Layout not drawn")
	ok(Window.Mode() ~= "layout", "the window's own layout")
	eq(SETTINGS.blizzardLayout, true, "Blizzard Layout's setting kept")
	ok(W.tabRow:IsShown(), "the tab row back")
	ns.Set("newLayout", false)
	Flush()
	eq(Window.Mode(), "layout", "preview off: back to the Blizzard Layout the player had")
	-- (With the Professions page on show in the Blizzard Layout, which its portrait opens: no row there either.)
	Menu.TogglePage()
	Flush()
	eq(W.gather, W.PROFS, "the Professions page in the Blizzard Layout")
	eq(LookWords(), 0, "no look setting on it")
	ns.Set("newLayout", true)
	Flush()
	eq(SETTINGS.newLayout, true, "switched on with that page on show")
	eq(Lay.On(), false, "the Blizzard Layout gives way")
	ns.Set("newLayout", false)
	SETTINGS.blizzardLayout = false
	Window.Relayout()
	Flush()
	ok(Window.Mode() ~= "layout", "both off: the window's own layout")
	eq(P.On(), false, "and no preview")
end, function()
	SETTINGS.blizzardLayout, SETTINGS.newLayout = nil, nil
	W.gather = nil
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	Window.Relayout()
	Flush()
end)

Case("the docked pane in use: no preview; the Recipes window again: as set", function()
	SETTINGS.newLayout = true
	SETTINGS.window = "pane"
	eq(P.On(), false, "window = pane: Preview.On() false, the pane draws as before")
	SETTINGS.window = "default"
	eq(P.On(), false, "window = default: false")
	SETTINGS.window = "recipes"
	eq(P.On(), true, "window = recipes: true")
	SETTINGS.window = "pane"
	Menu.TogglePage()
	Flush()
	eq(LookWords(), 0, "no look setting on the Professions page with the Recipes window not in use")
	SETTINGS.window = "recipes"
	Window.Render()
	Flush()
	eq(W.gather, W.PROFS, "the Recipes window again, on the Professions page")
	eq(P.On(), true, "New Layout back with it")
	eq(LookWords(), 0, "and still no look setting on the page")
	Back()
end, function()
	SETTINGS.window, SETTINGS.newLayout = "recipes", nil
	W.gather = nil
	Window.Relayout()
	Flush()
end)

-- FAULT: Menu.ProfessionsPage draws a row for newLayout again (WindowMenu.lua).
Case("the Professions page, one press on the more chip away, has no look setting, New Layout off and on", function()
	for _, on in ipairs({ false, true }) do
		SETTINGS.newLayout = on or nil
		Window.Relayout()
		Flush()
		W.gather = nil
		Window.Render()
		Flush()
		ok(W.chipMore:IsVisible(), "the more chip shows (preview " .. tostring(on) .. ")")
		W.chipMore:Click()
		Flush()
		eq(W.gather, W.PROFS, "the page after one press (preview " .. tostring(on) .. ")")
		ok(DocRow("Tailoring") ~= nil, "drawn: Tailoring's card is on it")
		eq(LookWords(), 0, "no New Layout or Card Look on it (preview " .. tostring(on) .. ")")
		ns.Set("newLayout", not on)
		Flush()
		eq(P.On(), not on, "the setting flips it with the page on show")
		eq(LookWords(), 0, "and still none on it")
		Back()
	end
end, function()
	SETTINGS.newLayout = nil
	W.gather = nil
	Window.Relayout()
	Flush()
end)

Case("04-map 4.7: recipe, count, search, Can Make, the Route tab and its pick survive every switch", function()
	local forgets, adds = 0, 0
	ROUTE.Forget = function() forgets = forgets + 1 end
	local add = ns.Queue.Add
	ns.Queue.Add = function(...) adds = adds + 1 return add(...) end
	Window.SetTab("recipes")
	Window.Select(8762)
	W.craftBar.count:SetText("7")
	W.search:SetText("silk")
	if W.search.scripts.OnTextChanged then W.search.scripts.OnTextChanged(W.search, true) end
	DaylightRecipesDB.win.canMake = true
	Window.SetTab("route")
	ns.RoutePage.Pick(197, 8762, nil)
	Flush()
	local picked = ns.RoutePage.DetailSpell(197)
	local before = Snapshot()
	local plays = { { "newLayout", true }, { "newLayout", false }, { "blizzardLayout", true }, { "newLayout", true },
		{ "fight" }, { "newLayout", false }, { "end" }, { "newLayout", true }, { "blizzardLayout", false }, { "newLayout", false } }
	Enum = { SpellBookSpellBank = { Player = 0 } }
	C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	for i, p in ipairs(plays) do
		if p[1] == "fight" then FIGHT = true
		elseif p[1] == "end" then FightEnds()
		else ns.Set(p[1], p[2]) end
		Flush()
		local now = Snapshot()
		Same(before, now, "switch " .. i .. " (" .. tostring(p[1]) .. " " .. tostring(p[2]) .. ")")
		eq(ns.RoutePage.DetailSpell(197), picked, "switch " .. i .. ": the route's pick kept")
		eq(tostring(W.search.textValue), "silk", "switch " .. i .. ": the search kept")
	end
	eq(forgets, 0, "no Route.Forget")
	eq(adds, 0, "no Queue.Add")
	ns.Queue.Add = add
end, function()
	FIGHT = false
	SETTINGS.newLayout, SETTINGS.blizzardLayout = nil, nil
	ROUTE.Forget = nil
	W.search:SetText("")
	if W.search.scripts.OnTextChanged then W.search.scripts.OnTextChanged(W.search, true) end
	DaylightRecipesDB.win.canMake = nil
	C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
	C_SpellBook, Enum = nil, nil
	Window.SetTab("recipes")
	Window.Relayout()
	Flush()
end)

-- (DDS-04's gap, Window.lua's stuckTo: a switch on the same page used to lay the window out again without putting the
-- stick on the list anew, and the taller rows could push the picked recipe's row out of the list.)
Case("a controller: the switch keeps the picked recipe's row on show and puts the stick on the list again", function()
	SETTINGS.newLayout = nil
	Window.SetTab("recipes")
	Window.Relayout()
	Flush()
	W.list.h = 70
	W.list.scripts.OnSizeChanged(W.list)
	Window.Render()
	Flush()
	-- (The lowest recipe row on show at the old height: 3 rows of 20 in 70.)
	local low
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") and o.entry.spell then
			if not low or -(o.points[1][5]) > -(low.points[1][5]) then low = o end
		end
	end
	ok(low ~= nil, "a recipe row on show")
	local spell = low.entry.spell
	Window.Select(spell)
	Window.Render()
	Flush()
	local stuck = {}
	local was = ns.Pad.Stick
	ns.Pad.Stick = function(_, target) stuck[#stuck + 1] = target end
	local good, err = pcall(function()
		ns.Set("newLayout", true)
		Flush()
		eq(#stuck, 1, "the stick put on the page once, after the switch")
		ok(stuck[1] ~= nil, "on the recipe list (win.listPad)")
		local row
		for _, o in ipairs(ALL) do
			if o.kind == "Button" and o.parent == W.list and o:IsShown() and rawget(o, "entry") and o.entry.spell == spell then row = o end
		end
		ok(row ~= nil, "the picked recipe's row still on show at 34 tall")
		ok(row and (-(row.points[1][5]) + row.h) <= 70, "inside the list")
		ns.Set("newLayout", false)
		Flush()
		eq(#stuck, 2, "and again when it goes off")
	end)
	ns.Pad.Stick = was
	if not good then error(err, 0) end
end, function()
	SETTINGS.newLayout = nil
	W.list.h = 340
	W.list.scripts.OnSizeChanged(W.list)
	Window.Relayout()
	Flush()
end)

Case("a reload: the saved value read again, before the window exists", function()
	for _, saved in ipairs({ true, false, "nil" }) do
		local fresh = { ok = true }
		local value = saved ~= "nil" and saved or nil
		fresh.Get = function(key) if key == "newLayout" then return value elseif key == "window" then return "recipes" end end
		local chunk = assert(loadfile(ROOT .. "/WindowPreview.lua"))
		chunk("DaylightRecipes", fresh)
		eq(fresh.Preview.On(), value == true, "saved " .. tostring(saved) .. ": On() " .. tostring(value == true))
	end
	-- (No Get yet at all: off, no error.)
	local bare = { ok = true }
	assert(loadfile(ROOT .. "/WindowPreview.lua"))("DaylightRecipes", bare)
	eq(bare.Preview.On(), false, "before the settings exist: off")
end)

T.case("a page that fails to draw (planted): its case fails with the error, and the list is clear after", function()
	local route = ns.ExtraTabs.route
	local real = route.draw
	local good, err = pcall(Checked, function()
		route.draw = function() error("planted draw error", 0) end
		Window.SetTab("route")
		local said = false
		for _, o in ipairs(ALL) do
			if o.kind == "FontString" and o:IsVisible() and strip(o.textValue) == "Something went wrong drawing this page." then said = true end
		end
		ok(said, "the page says it went wrong")
	end, function()
		route.draw = real
		Window.SetTab("recipes")
		Flush()
	end)
	eq(good, false, "the case fails")
	eq(err, "an error was reported: planted draw error", "for the planted error alone")
	eq(#ERRORS, 0, "nothing left for the next case")
end)

return T.done and T.done() or "ok"
