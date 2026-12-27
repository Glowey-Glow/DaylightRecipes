-- Gather / Buy Instead for one queued recipe (New Layout (Preview), director decision 4 of 2026-12-20; Queue.lua's
-- SetGather / Gathers / GatherShort, Shop.lua's List, Pages.lua's materials in the recipe details).
-- Recipe 3756 (3 Light Leather, 2 Coarse Thread a craft), five queued, the bags 9 Light Leather and 10 Coarse
-- Thread: 6 Light Leather short. Gather takes exactly those 6 off the buy list (to gather, never bought); Buy
-- Instead puts exactly 6 back, once. Repeated presses, partial crafts, a bag refresh, a reload (and an entry saved
-- before the field), removing the entry, another entry needing the same item, a route entry the route gathers
-- marked too, the preview off, and a preview switch refreshing the strips (Window.lua). Phase 3 (DDS-09/10 D7): the
-- button and its "To Gather n" go by the queued entry's own share (Shop.EntryShare), not the count box.
-- Part 1: the real Shop.lua (the harness's preload) over the real Queue.lua. Part 2: the window world of
-- test_preview_book.lua (its first part, copied), the button as the player sees and presses it.
-- luacheck: no global

-- ---- Part 1: the buy list ------------------------------------------------------------------------
do
	local N = NS
	local LEATHER, THREAD, GLOVES, OTHER = 2318, 2320, 3756, 2152
	local PV = true
	N.Preview = { On = function() return PV end }
	N.Recipes = { [GLOVES] = { 165 }, [OTHER] = { 197 } }
	N.state = N.state or {}
	N.Calc.Materials = function(spell)
		if spell == GLOVES then return { { LEATHER, 3 }, { THREAD, 2 } } end
		if spell == OTHER then return { { LEATHER, 1 } } end
		return {}
	end
	N.Calc.Output, N.Calc.Least = nil, nil   -- (Queue.lua asks Least, which calls Output: both out, so one a craft.)
	local CHARS = { queue = {}, prof = {}, known = {} }
	N.Store.Char = function() return CHARS end
	local function LoadQueue() assert(loadfile(ADDON_ROOT .. "/Queue.lua"))("DaylightRecipes", N) end
	LoadQueue()
	local Q, Shop = N.Queue, N.Shop
	GAME.queueBy = nil
	local function Rows(tag)
		local list, _, gathering = Shop.List(nil, tag)
		local buy, gather = {}, {}
		for _, r in ipairs(list) do buy[r.itemID] = r.buy end
		for _, r in ipairs(gathering) do gather[r.itemID] = r.gather end
		return buy, gather
	end
	local function Reset(bags)
		for k in pairs(CHARS.queue) do CHARS.queue[k] = nil end
		GAME.bags = bags or { [LEATHER] = 9, [THREAD] = 10 }
		PV = true
	end
	local spent = 0
	for _, n in pairs(GAME.total or {}) do spent = spent + n end

	T.case("3756 x5 with 9 leather, 10 thread: Gather takes exactly 6 leather off the buy list, Buy Instead puts 6 back once", function()
		Reset()
		Q.Add(GLOVES, 5)
		local e = Q.List()[1]
		local buy = Rows()
		T.eq(buy[LEATHER], 6, "before: 6 Light Leather to buy")
		T.eq(buy[THREAD], nil, "the thread is held")
		T.eq(Q.Gathers(e, LEATHER), false, "not marked")
		T.eq(Q.SetGather(e, LEATHER, true), true, "Gather: a change")
		local gather
		buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "Gather: no Light Leather left to buy")
		T.eq(gather[LEATHER], 6, "exactly 6 to gather")
		T.eq(Q.SetGather(e, LEATHER, true), false, "Gather again: no change")
		T.eq(Q.SetGather(e, LEATHER, true), false, "and a third time")
		buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "Gather x3: still none to buy")
		T.eq(gather[LEATHER], 6, "Gather x3: still exactly 6 to gather, not 18")
		T.eq(Q.SetGather(e, LEATHER, false), true, "Buy Instead: a change")
		T.eq(Q.SetGather(e, LEATHER, false), false, "Buy Instead again: no change")
		T.eq(Q.SetGather(e, LEATHER, false), false, "and a third time")
		buy, gather = Rows()
		T.eq(buy[LEATHER], 6, "Buy Instead x3: exactly 6 back, once")
		T.eq(gather[LEATHER], nil, "nothing to gather")
		T.eq(e.gather, nil, "the field gone with the last mark: the entry as an old one")
	end)

	T.case("partial crafts: 3 made, 2 outstanding: the gathered shortfall follows, never below 0, never over the need", function()
		Reset()
		Q.Add(GLOVES, 5)
		local e = Q.List()[1]
		Q.SetGather(e, LEATHER, true)
		for _ = 1, 3 do Q.Made(GLOVES) end
		T.eq(e.count, 2, "2 outstanding")
		-- (The 3 crafts took the 9 leather and 6 thread.)
		GAME.bags = { [LEATHER] = 0, [THREAD] = 4 }
		local buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "none to buy")
		T.eq(gather[LEATHER], 6, "the 2 left need 6: 6 to gather")
		T.eq(Q.GatherShort(LEATHER, 6), 6, "the entry's shortfall 6")
		T.eq(Q.GatherShort(LEATHER, 0), 0, "nothing short: 0, never below")
		T.eq(Q.GatherShort(LEATHER, 100), 6, "never more than the entry needs")
		T.eq(Q.GatherShort(LEATHER, -5), 0, "a negative count reads as none")
		Q.SetGather(e, LEATHER, false)
		buy = Rows()
		T.eq(buy[LEATHER], 6, "Buy Instead: the 6 to buy")
	end)

	T.case("bag refresh: 4 more leather in the bags shrinks the shortfall; the mark is kept", function()
		Reset()
		Q.Add(GLOVES, 5)
		local e = Q.List()[1]
		Q.SetGather(e, LEATHER, true)
		GAME.bags[LEATHER] = 13
		local buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "none to buy")
		T.eq(gather[LEATHER], 2, "15 - 13: 2 to gather")
		T.eq(Q.Gathers(e, LEATHER), true, "still marked")
		Q.SetGather(e, LEATHER, false)
		buy = Rows()
		T.eq(buy[LEATHER], 2, "Buy Instead: 2 to buy")
	end)

	T.case("reload: the mark is kept with the saved queue; an entry saved without it loads as before", function()
		Reset()
		Q.Add(GLOVES, 5)
		Q.SetGather(Q.List()[1], LEATHER, true)
		-- (The saved variables: plain tables, written and read back.)
		local function Copy(t)
			if type(t) ~= "table" then return t end
			local o = {}
			for k, v in pairs(t) do o[Copy(k)] = Copy(v) end
			return o
		end
		CHARS = { queue = Copy(CHARS.queue), prof = {}, known = {} }
		LoadQueue()
		Q = N.Queue
		local e = Q.List()[1]
		T.eq(e and e.count, 5, "the entry is back")
		T.eq(Q.Gathers(e, LEATHER), true, "marked after the reload")
		local buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "none to buy")
		T.eq(gather[LEATHER], 6, "6 to gather")
		-- (One saved before the field existed.)
		CHARS = { queue = { { spell = GLOVES, count = 5, line = 165 } }, prof = {}, known = {} }
		LoadQueue()
		Q = N.Queue
		e = Q.List()[1]
		T.eq(Q.Gathers(e, LEATHER), false, "an old entry: not marked")
		buy, gather = Rows()
		T.eq(buy[LEATHER], 6, "an old entry: 6 to buy, as before")
		T.eq(gather[LEATHER], nil, "nothing to gather")
		T.eq(e.gather, nil, "nothing written to it by reading")
	end)

	T.case("another entry needing the same item, and removing the marked one", function()
		Reset({ [LEATHER] = 9, [THREAD] = 10 })
		Q.Add(GLOVES, 5)     -- 15 leather, first in the queue: the 9 held go to it, 6 short
		Q.Add(OTHER, 4)      -- 4 leather, another profession: 4 short
		local a, b = Q.List()[1], Q.List()[2]
		local buy = Rows()
		T.eq(buy[LEATHER], 10, "both: 10 to buy")
		local tagB = Rows(197)
		T.eq(tagB[LEATHER], 4, "the other profession's share: 4")
		Q.SetGather(a, LEATHER, true)
		local gather
		buy, gather = Rows()
		T.eq(buy[LEATHER], 4, "the Gloves marked: the other entry's 4 still to buy")
		T.eq(gather[LEATHER], 6, "the Gloves' 6 to gather")
		tagB = Rows(197)
		T.eq(tagB[LEATHER], 4, "the other profession's share unchanged")
		T.eq(Q.Gathers(b, LEATHER), false, "the other entry is not marked")
		-- (The marked entry removed: its mark goes with it, the other's purchase stays.)
		GAME.bags[LEATHER] = 0
		buy = Rows()
		T.eq(buy[LEATHER], 4, "no leather held: 15 gathered, the other's 4 to buy")
		Q.Remove(a)
		buy, gather = Rows()
		T.eq(#Q.List(), 1, "one entry left")
		T.eq(buy[LEATHER], 4, "removed: the other's 4 still to buy")
		T.eq(gather[LEATHER], nil, "and nothing to gather")
		-- (The other one marked, the first gone: its own 4.)
		Q.SetGather(b, LEATHER, true)
		buy, gather = Rows()
		T.eq(buy[LEATHER], nil, "the other marked: none to buy")
		T.eq(gather[LEATHER], 4, "its 4 to gather")
		T.eq(Q.SetGather(a, LEATHER, false), false, "a removed entry's button changes nothing")
	end)

	T.case("a route entry the route already gathers, marked too: its share not taken off twice, the other entry still buys", function()
		Reset({ [LEATHER] = 9, [THREAD] = 10 })
		Q.Add(GLOVES, 5, { route = { line = 165, from = 100, to = 300 } })   -- a route step's entry: 15 leather, 6 short
		Q.Add(OTHER, 4)                                                       -- the player's own: 4 leather, 4 short
		local plan = 6
		N.Route = { Gathers = function() return { [LEATHER] = plan }, { [165] = { [LEATHER] = plan } } end }
		local buy, gather = Rows()
		T.eq(buy[LEATHER], 4, "the route gathers 6: 4 to buy (the other entry's)")
		T.eq(gather[LEATHER], 6, "6 to gather, the route's")
		Q.SetGather(Q.List()[1], LEATHER, true)
		buy, gather = Rows()
		T.eq(buy[LEATHER], 4, "marked as well: still 4 to buy, the other entry's purchase kept")
		T.eq(gather[LEATHER], 6, "still 6 to gather, not 10")
		plan = 2
		buy, gather = Rows()
		T.eq(buy[LEATHER], 4, "the route gathers 2 of its 6: the mark takes the other 4; the other entry's 4 to buy")
		T.eq(gather[LEATHER], 6, "2 by the route and 4 by the mark")
		Q.SetGather(Q.List()[1], LEATHER, false)
		buy, gather = Rows()
		T.eq(buy[LEATHER], 8, "Buy Instead: the route's 2 alone, 8 to buy")
		T.eq(gather[LEATHER], 2, "2 to gather")
		N.Route = nil
	end)

	T.case("preview off: the buy list as without any mark", function()
		Reset()
		Q.Add(GLOVES, 5)
		Q.Add(OTHER, 4)
		PV = false
		local base, baseG = Rows()
		Q.SetGather(Q.List()[1], LEATHER, true)
		Q.SetGather(Q.List()[2], LEATHER, true)
		local buy, gather = Rows()
		for _, item in ipairs({ LEATHER, THREAD }) do
			T.eq(buy[item], base[item], "off: item " .. item .. " to buy as without marks")
			T.eq(gather[item], baseG[item], "off: item " .. item .. " to gather as without marks")
		end
		T.eq(buy[LEATHER], 10, "off: 10 to buy")
		PV = true
		buy = Rows()
		T.eq(buy[LEATHER], nil, "on again: the marks apply")
		local total = 0
		for _, n in pairs(GAME.total or {}) do total = total + n end
		T.eq(total, spent, "nothing bought by any of it")
		for k in pairs(CHARS.queue) do CHARS.queue[k] = nil end
	end)
end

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
local timers, updaters = {}, {}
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

local Window, W = ns.Window, ns.Win
local S = ns.state

local function SizeIs(w, h, what)
	local win = W.win
	ok(win.w == w and win.h == h, ("%s: the window is %s x %s (wanted %s x %s)"):format(what, tostring(win.w), tostring(win.h), w, h))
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
-- ---- New Layout (Preview): the recipe book --------------------------------------------------------
local GLOVES, LEATHER, THREAD = 3756, 2318, 2320
SETTINGS.window = "recipes"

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

-- Embossed Leather Gloves (3756): 3 Light Leather and 2 Coarse Thread a craft (Recipes.lua:168, the data's
-- reagents), learned; the bags hold 9 Light Leather and 10 Coarse Thread.
local BAGS = { [LEATHER] = 9, [THREAD] = 10 }
local LEARNED = true
RECIPES[#RECIPES + 1] = { id = GLOVES, name = "Embossed Leather Gloves", cat = 1, rd = 2, can = 3 }
byID[GLOVES] = RECIPES[#RECIPES]
local realInfo = C_TradeSkillUI.GetRecipeInfo
C_TradeSkillUI.GetRecipeInfo = function(id)
	local info = realInfo(id)
	if id == GLOVES and info then info.learned = LEARNED end
	return info
end
local realCost, realMaterials, realCount = ns.Calc.Cost, ns.Calc.Materials, ns.Store.Count
ns.Calc.Cost = function(spell)
	if spell == 99999 then return { rows = {}, total = 0, complete = true } end
	if spell == GLOVES then
		return { rows = { { itemID = LEATHER, count = 3, kind = "ah", unit = 50, total = 150 },
			{ itemID = THREAD, count = 2, kind = "vendor", unit = 10, total = 20, who = "Vendor" } }, total = 170, complete = true }
	end
	return realCost(spell)
end
ns.Calc.Materials = function(spell)
	if spell == GLOVES then return { { LEATHER, 3 }, { THREAD, 2 } } end
	return realMaterials(spell)
end
ns.Store.Count = function(item)
	if BAGS[item] then return { bags = BAGS[item], bank = 0, mail = 0, mine = BAGS[item], alts = {}, altTotal = 0 } end
	return realCount(item)
end
ns.Where.Required = function(spell) if spell == GLOVES then return 85 end end
ns.Where.Sources = function() return { { kind = "trainer" } } end
ns.Where.Summary = function(groups) return #groups > 0 and "Trainer" or nil end

-- (The list as tall as a 420x560 window's: test_window_smoke's Resize.)
local function Resize(h)
	W.list.h = h
	W.list.scripts.OnSizeChanged(W.list)
end
Window.Dirty()
Flush()
Resize(340)
local function Pick(on)
	SETTINGS.newLayout = on or nil
	W.gather, W.alt = nil, nil
	Window.SetTab("recipes")
	Window.Relayout()
	Window.Select(GLOVES)
	W.craftBar.count:SetText("5")
	if W.craftBar.count.scripts.OnTextChanged then W.craftBar.count.scripts.OnTextChanged(W.craftBar.count, true) end
	Window.Render()
	Flush()
end
local function Leave()
	SETTINGS.newLayout = nil
	LEARNED = true
	BAGS[LEATHER], BAGS[THREAD] = 9, 10
	ns.Queue.Clear()
	if Window.Mode() == "expanded" then Window.ToggleDetails() for _ = 1, 10 do Tick(0.05) end end
	Window.Select(3839)
	Window.Render()
	Flush()
end

-- ---- Part 2: the button in the recipe details ------------------------------------------------------
-- (The buy list of part 1's real Shop.lua over this window's queue and bags.)
local function BuyList()
	NS.Queue, NS.Preview = ns.Queue, ns.Preview
	GAME.bags = { [LEATHER] = BAGS[LEATHER], [THREAD] = BAGS[THREAD] }
	local list, _, gathering = NS.Shop.List()
	local buy, gather = {}, {}
	for _, r in ipairs(list) do buy[r.itemID] = r.buy end
	for _, r in ipairs(gathering) do gather[r.itemID] = r.gather end
	return buy, gather
end
-- (Pages.Cost's number for the button: the real Shop.EntryShare over this window's queue and bags.)
ns.Shop.EntryShare = function(entry, itemID)
	NS.Queue, NS.Preview = ns.Queue, ns.Preview
	GAME.bags = { [LEATHER] = BAGS[LEATHER], [THREAD] = BAGS[THREAD] }
	return NS.Shop.EntryShare(entry, itemID)
end
local function Count(n)
	W.craftBar.count:SetText(tostring(n))
	if W.craftBar.count.scripts.OnTextChanged then W.craftBar.count.scripts.OnTextChanged(W.craftBar.count, true) end
	Window.Render()
	Flush()
end
local function Buttons(text)
	local out = {}
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "text") and o:IsVisible() and strip(o.text.textValue or "") == text then out[#out + 1] = o end
	end
	return out
end
local function LeatherRow()
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and rawget(o, "left") and o:IsVisible() and strip(o.left.textValue or ""):find("^Item 2318  x3") then return o end
	end
end
local function Expand()
	if Window.Mode() ~= "expanded" then Window.ToggleDetails() end
	for _ = 1, 10 do Tick(0.05) end
	Window.Render()
	Flush()
end

-- (Reported while the window opened, before any case: a failure of its own.)
if #ERRORS > 0 then T.failed[#T.failed + 1] = "opening the window [an error was reported: " .. table.concat(ERRORS, " | ") .. "]" end
ERRORS = {}
Case("details: Gather on the short leather takes exactly 6 off the buy list; Buy Instead puts 6 back", function()
	Pick(true)
	ns.Queue.Clear()
	W.craftBar.queue:Click()
	Flush()
	Expand()
	local e = ns.Queue.List()[1]
	eq(e and e.count, 5, "5 queued")
	local buy = BuyList()
	eq(buy[LEATHER], 6, "before: 6 Light Leather to buy")
	local g = Buttons("Gather")
	eq(#g, 1, "one Gather button: the leather (the thread is enough)")
	eq(#Buttons("Buy Instead"), 0, "no Buy Instead yet")
	ok(not strip(LeatherRow().sub.textValue):find("To Gather"), "the leather row doesn't say To Gather")
	local stale = g[1].scripts.OnClick
	g[1]:Click()
	Flush()
	eq(ns.Queue.Gathers(e, LEATHER), true, "the entry is marked")
	local gather
	buy, gather = BuyList()
	eq(buy[LEATHER], nil, "Gather: none to buy")
	eq(gather[LEATHER], 6, "exactly 6 to gather")
	ok(strip(LeatherRow().sub.textValue):find("^Missing 6 · To Gather 6"), "the row says it: " .. strip(LeatherRow().sub.textValue))
	eq(#Buttons("Gather"), 0, "the button now reads Buy Instead")
	eq(#Buttons("Buy Instead"), 1, "one Buy Instead")
	-- (The Gather press's own script run twice more, as a stale button would: nothing more.)
	stale(g[1])
	stale(g[1])
	buy, gather = BuyList()
	eq(gather[LEATHER], 6, "Gather x3: still 6 to gather")
	eq(buy[LEATHER], nil, "still none to buy")
	local b = Buttons("Buy Instead")[1]
	local staleBuy = b.scripts.OnClick
	b:Click()
	Flush()
	staleBuy(b)
	staleBuy(b)
	buy, gather = BuyList()
	eq(buy[LEATHER], 6, "Buy Instead x3: exactly 6 back, once")
	eq(gather[LEATHER], nil, "nothing to gather")
	eq(#Buttons("Gather"), 1, "Gather again on show")
	eq(#CRAFTED, 0, "nothing crafted")
	eq(ns.Queue.List()[1].count, 5, "the queue unchanged: 5")
end, Leave)

Case("no button for a recipe not queued, nor with the preview off", function()
	Pick(true)
	ns.Queue.Clear()
	Expand()
	ok(LeatherRow() ~= nil, "the details show")
	eq(#Buttons("Gather"), 0, "not queued: no Gather")
	W.craftBar.queue:Click()
	Flush()
	Expand()
	eq(#Buttons("Gather"), 1, "queued: Gather")
	Buttons("Gather")[1]:Click()
	Flush()
	SETTINGS.newLayout = nil
	Window.Relayout()
	Window.Render()
	Flush()
	eq(#Buttons("Gather"), 0, "off: no Gather")
	eq(#Buttons("Buy Instead"), 0, "off: no Buy Instead")
	local buy, gather = BuyList()
	eq(buy[LEATHER], 6, "off: the buy list as before, 6 to buy (the mark kept, not read)")
	eq(gather[LEATHER], nil, "off: nothing to gather")
	eq(ns.Queue.Gathers(ns.Queue.List()[1], LEATHER), true, "the mark is kept for the preview")
end, Leave)

Case("5 in the count box, 3 queued: the button and To Gather n go by the queued entry's own share, none when it is 0", function()
	Pick(true)
	ns.Queue.Clear()
	Count(3)
	W.craftBar.queue:Click()
	Flush()
	Count(5)
	Expand()
	local e = ns.Queue.List()[1]
	eq(e and e.count, 3, "3 queued")
	ok(strip(LeatherRow().sub.textValue):find("^Missing 6"), "the count box's 5: Missing 6 (15 against 9 in the bags)")
	local buy = BuyList()
	eq(buy[LEATHER], nil, "3 queued take 9: the bags' 9 cover them, nothing to buy")
	eq(#Buttons("Gather"), 0, "the entry's share 0: no Gather, though the box says Missing 6")
	eq(#Buttons("Buy Instead"), 0, "and no Buy Instead")
	-- (Two leather gone from the bags: the entry's own share is 2.)
	BAGS[LEATHER] = 7
	Window.Render()
	Flush()
	buy = BuyList()
	eq(buy[LEATHER], 2, "3 queued, 7 in the bags: 2 to buy")
	eq(#Buttons("Gather"), 1, "the entry's share 2: Gather")
	ok(strip(LeatherRow().sub.textValue):find("^Missing 8"), "the box's own word unchanged: Missing 8")
	Buttons("Gather")[1]:Click()
	Flush()
	local gather
	buy, gather = BuyList()
	eq(gather[LEATHER], 2, "Gather takes the entry's 2 off the buy list")
	eq(buy[LEATHER], nil, "none to buy")
	local sub = strip(LeatherRow().sub.textValue)
	ok(sub:find("· To Gather 2", 1, true), "To Gather 2, the number Gather took: " .. sub)
	ok(not sub:find("To Gather 8", 1, true), "never the box's 8")
	eq(#Buttons("Buy Instead"), 1, "Buy Instead")
	-- (The bags fill again: the share is 0, the button goes; the mark is kept, it takes nothing.)
	BAGS[LEATHER] = 9
	Window.Render()
	Flush()
	eq(#Buttons("Buy Instead"), 0, "share 0: no button")
	ok(not strip(LeatherRow().sub.textValue):find("To Gather", 1, true), "share 0: no To Gather")
	buy, gather = BuyList()
	eq(gather[LEATHER], nil, "nothing to gather")
	eq(buy[LEATHER], nil, "nor to buy")
	eq(#CRAFTED, 0, "nothing crafted")
end, Leave)

Case("a preview switch draws the vendor and Auction House strips again (Shop.Refresh), once", function()
	local refreshed = 0
	local was = ns.Shop.Refresh
	ns.Shop.Refresh = function() refreshed = refreshed + 1 end
	Pick(false)
	refreshed = 0
	SETTINGS.newLayout = true
	for _, fn in ipairs(HEARD.SettingChanged or {}) do fn("DaylightRecipes", "newLayout") end
	Flush()
	eq(refreshed, 1, "on: once")
	SETTINGS.newLayout = nil
	for _, fn in ipairs(HEARD.SettingChanged or {}) do fn("DaylightRecipes", "newLayout") end
	Flush()
	eq(refreshed, 2, "off: once more")
	ns.Shop.Refresh = was
end, Leave)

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

return T.done()
