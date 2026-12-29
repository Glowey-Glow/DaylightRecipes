-- Glowey's Recipes' profession window: in place of the game's (and DaylightUI's) while it's the one
-- chosen (Take.lua holds the game's out of sight; it keeps running the trade skill).
-- The Compact Window (design\facelift.md, direction A), one column at the left of the screen:
--   Header 36: the profession's icon and name (the name is a menu: your professions, Camping, your
--              alts, Cooldowns and Tracking; WindowMenu.lua), its skill as "187 / 225" with a 2 px
--              skill line along the header's foot, then Details, Roll Up, the swap button and the X.
--   Tabs 28:   Recipes, Queue (3), Missing.
--   Body:      the tab's page in one column (the recipe list is WindowList.lua's; the other pages
--              are drawn on docs, Doc.lua, from Pages.lua).
--   Foot:      the picked recipe in one line, and the craft bar (WindowList.lua).
-- Its three states (WindowState.lua has the rules, the tests check them):
--   Compact    the column alone: 420 x 560 by default, 400 to 720 tall (drag its bottom edge, or
--              the Window Height setting), as wide as its tab row needs (520 at most)
--   Expanded   the 360 detail column slid out of its right edge (the Details button, a press on
--              the summary line, Y on a controller); open or closed is remembered per tab
--   Rolled Up  the header and the craft bar only (420 x 80, a line more with the picked recipe's
--              name): what the bar acts on (a run, the queue's next, else the pick), and Stop
-- Opening a profession opens it in the state it was left; everything is remembered in
-- DaylightRecipesDB.win. It is an ordinary frame: nothing here is protected, the game's panel
-- layout is never written to (no SetUIPanelAttribute: see Take.lua), and the secure Stop is never
-- its child or anchored to it (Craft.lua), so it can always be hidden. It closes as a fight starts and
-- opens again only after it (Window.FightStarts, Window.Blocked).
-- luacheck: read globals GetCursorPosition
local ADDON, ns = ...
if not ns.ok then return end

local API = ns.API
local Doc, Pages, Craft = ns.Doc, ns.Pages, ns.Craft
local State, List, Menu = ns.WinState, ns.WinList, ns.WinMenu
local S = ns.state
local L = ns.L
local Color, Text = Doc.Color, Doc.Text
local Pad = ns.Pad     -- the window on a controller (Guide.lua)
local W = ns.Win
local DB, Linked = W.DB, W.Linked

local Window = {}
ns.Window = Window

local HEADER, PAD = State.HEADER, State.PAD
local win, header, col, tabRow, body, side
local tabButtons, tabOf = {}, {}
local detail, pageDoc, pageSearch, altDoc
local want = "recipes"     -- the tab asked for (the one shown is W.tab)
local liveHeight           -- the height while its edge is dragged
local slideW               -- the width while the detail column slides
local missingPick          -- the missing recipe shown in the detail column (its spell)

local function TS(name, ...)
	return Craft.TS(name, ...)
end

-- Host.lua's part in the window (ns.Host; missing only in the offline tests, which get the plain
-- frame calls): Daylight UI's global scale, its window room, Escape, the open and close sounds and
-- fade, and the window's spot in the settings (so in Daylight UI's profiles). A table, not locals:
-- Build is near Lua 5.1's 60 upvalues.
local Hw = {}

-- Daylight UI's own scale (general.scale; 1 without it): Host.Scale(1).
function Hw.Global()
	local H = ns.Host
	local ok, v = false, 1
	if H and H.Scale then ok, v = pcall(H.Scale, 1) end
	return ok and type(v) == "number" and v > 0 and v or 1
end

-- Card Look (Preview) on (WindowPreview.lua), rolled up or not.
function Hw.Cards()
	local P = ns.Preview
	return P ~= nil and P.Cards ~= nil and P.Cards() ~= nil
end

-- The window's scale: the "Window Size" setting times Daylight UI's own scale (as its windows take
-- it: DaylightUI/Windows/Frame.lua:467-470), made smaller when the widest state wouldn't fit on the
-- screen at it (a large setting with a large UI scale), so no part of it is ever off screen.
local function Scale()
	local s = (ns.Get("winScale") or 1) * Hw.Global()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if sw and sw > 0 and sh and sh > 0 then
		-- (Card Look has one width of its own.)
		local wide = Hw.Cards() and State.LOOK_W or W.col + State.DETAIL
		s = math.min(s, sw / wide, sh / State.MIN_H)
	end
	return s
end

-- Its height: while its edge is dragged, else the Window Height setting (Core.lua; the drag sets
-- it), within the limits and the screen.
local function Height()
	local h = liveHeight or ns.Get("winHeight") or State.H
	local sh = UIParent:GetHeight()
	return State.ClampHeight(h, sh and sh > 0 and sh / Scale() or nil)
end

local function Other() return W.alt ~= nil or W.gather ~= nil end

-- (Rolled up by the player only while there is a craft bar to roll up to, and never while a tour is
-- showing the window: W.Rolled, WindowList.lua, and below for rolled up by itself.)
-- (The Blizzard Layout, WindowLayout.lua, has its details always open, so no state of its own
-- here: "layout". Rolled up it is the compact window's rolled-up bar.)
local function Mode()
	if W.Lay and W.Lay.Active() then return "layout" end
	if W.Look and W.Look.On() then return "cards" end
	return State.Mode(DB(), W.tab, Other(), ns.Get("detailsDefault") == true, W.Rolled())
end

function Window.Width() return (win and win:GetWidth() or W.col) * Scale() end

-- The scale set: through Host.Scaled (own * global again after a look change; the window is never
-- docked, so always with the global factor), else straight.
function Hw.ApplyScale()
	-- (The look this scale is for: PreviewSwitched sizes the window again when it turns.)
	Hw.cards = Hw.Cards()
	local H = ns.Host
	if not (H and H.Scaled and H.Rescale) then return win:SetScale(Scale()) end
	if Hw.scaled then return H.Rescale(win) end
	Hw.scaled = true
	H.Scaled(win, { own = function() return Scale() / Hw.Global() end })
end

-- Host.Window's open, close and toggle test (a close fades out first), else the frame's own.
function Hw.Open()
	-- (Opened by the player: no longer rolled up by itself. One still fading out never hid, so it is drawn again.)
	local folded = Hw.auto ~= nil
	Hw.EndAuto()
	local H = ns.Host
	if H and H.Open and win.__gloweyWin then
		H.Open(win)
	elseif not win:IsShown() then
		win:SetAlpha(0)
		win:Show()
		API.Fade(win, 1, "FAST")
	end
	if folded then Window.Render() end
end
function Hw.Close()
	local H = ns.Host
	if H and H.Close and win.__gloweyWin then return H.Close(win) end
	win:Hide()
end
function Hw.Shown()
	local H = ns.Host
	if win and H and H.Shown and win.__gloweyWin then return H.Shown(win) end
	return Window.Shown()
end
function Hw.Moved()
	local H = ns.Host
	if win and H and H.Moved then H.Moved(win) end
end
-- Drawn at another width than before (a look picked, rolled up or unrolled, the details): Daylight UI's window room is
-- told, so the other windows make room for it. Only a change is told, and being told never changes the width.
-- Hw.width: the width last drawn (or built).
function Hw.Resized(width)
	if width == Hw.width then return end
	Hw.width = width
	-- (Closed, the room measures it as it opens. In hand, the drag's end tells. In a fight nothing is moved.)
	if not Window.Shown() or win.dragging or InCombatLockdown() then return end
	-- (Rolled up by itself at the Auction House: the dock moves the bar beside that, and tells.)
	if Hw.auto == true then return end
	-- (Grown over the Auction House it stands beside, with room for it there: the dock moves it clear, and tells. Told here
	-- first, the room would slide the Auction House away.)
	if Window.Snapped() then
		local D = ns.Dock
		local fits, box = Hw.Fits(width)
		local at = fits and D.RectOf(win)
		if at and D.Hits and D.Hits(at, box) then return end
	end
	Hw.told = true   -- (for PreviewSwitched, which tells only what wasn't told here)
	Hw.Moved()
end

-- Its spot: Host.Spot("window"), in the plugin's settings (with Daylight UI, the player's profile),
-- moved in once from the old DaylightRecipesDB.win.spot; that old one only without Host. Asked
-- only once logged in (the window is built on a profession's open), as Host.Spot needs.
function Hw.Spot()
	local H = ns.Host
	if not Hw.spots and H and H.Spot then
		Hw.spots = H.Spot("window", { get = function() return DB().spot end, clear = function() DB().spot = nil end })
	end
	return Hw.spots
end
function Hw.GetSpot()
	local s = Hw.Spot()
	if s then return s.Get() end
	return DB().spot
end
function Hw.SaveSpot(t)
	local s = Hw.Spot()
	if not s then
		DB().spot = t
	elseif t then
		s.Save(t)
	else
		s.Reset()
	end
end
-- Whether the dock may stand the window beside the Auction House (its want(), asked at every look): not with Window
-- Placement on Floating, and not in Card Look when its width (State.LOOK_W) fits on neither side of the Auction House's own window: no
-- pane folds for it then, and it keeps its own spot. (Rolled up by the player too, so rolling up and down never moves it.
-- Rolled up by itself for want of room, Hw.auto below: the bar's own width, so it stands beside the Auction House.)
function Hw.Wanted()
	if Window.Floating() then return false end
	if not (win and Hw.Cards()) then return true end
	return Hw.Fits(Hw.auto == true and W.Rolled() and win:GetWidth() or State.LOOK_W) ~= false
end
-- Whether the window at this width fits on a side of the Auction House, and the Auction House's own rect; nil when there is
-- none to measure. (Its window alone is measured: what is docked to it moves with this answer.)
function Hw.Fits(width)
	local D = ns.Dock
	if not (win and D and D.HostOf and D.RectOf and D.SolveNeighbor) then return nil end
	local host = D.HostOf("ah")
	local box = host and D.RectOf(host)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if not (box and sw and sw > 0 and sh and sh > 0) then return nil end
	local s = win:GetScale()
	return D.SolveNeighbor(box, box.t, width * s, win:GetHeight() * s, { w = sw, h = sh }) ~= nil, box
end

-- ROLLED UP BY ITSELF at the Auction House (CLAUDE_TEAM/CARD_DEFAULT_PLAN.md, ruling B): Card Look, open as the Auction House opens and with no
-- room beside it, folds to its bar, and unfolds as the Auction House closes. Only in memory, never in the saved
-- DB().rolled, so a /reload there leaves the player's own choice. The events: by Window.SetRolled.
--   Hw.auto   true: folded by itself; "kept": the player moved it since, so it stays folded until it is unrolled or
--             closed; nil: as the player has it
--   Hw.armed  the Auction House just opened over the open window: a look at the room is still due
Hw.Kept = W.Rolled    -- (the player's own choice: WindowList.lua)
-- (Folded by itself it needs no craft bar: on a page without one the header alone is left, with Unroll on it.)
function W.Rolled()
	if Hw.auto == nil then return Hw.Kept() end
	return not Window.tourRaised and Hw.Cards()
end
-- The player's again (opened, closed, rolled or unrolled by hand). The dock lets the bar go first, as it stands beside the
-- Auction House only while folded by itself.
function Hw.EndAuto()
	Hw.armed = nil
	if Hw.auto == nil then return end
	Hw.auto = nil
	local D = ns.Dock
	if Hw.neighbor and D and D.Unsnap and Window.Snapped() then pcall(D.Unsnap, Hw.neighbor) end
end
-- Moved by the player: it stays as it is now, also after the Auction House closes.
function Hw.KeepAuto()
	Hw.armed = nil
	if Hw.auto then Hw.auto = "kept" end
end
function Window.Shown() return win ~= nil and win:IsShown() end
function Window.Mode()
	-- (Card Look drawing today's Route page with the step's details beside it: the page is told so, as in the
	-- expanded window. Look.beside, only while it draws.)
	if W.Look and W.Look.beside then return "expanded" end
	return Mode()
end

-- ---------------------------------------------------------------------------------------------
-- Small drawn pieces (ours: bars of flat color, no art of the game's or DaylightUI's)
-- ---------------------------------------------------------------------------------------------

-- A header button: 20 x 20, its glyph drawn by `draw(b, r, g, b, a)` from flat bars; label ink at
-- rest, the accent under the mouse, its name after the mouse rests (and on a controller's hint
-- bar: the window's padKeys).
local function IconButton(parent, name, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(20, 20)
	b.bars = {}
	function b.Bar(i)
		local t = b.bars[i]
		if not t then
			t = b:CreateTexture(nil, "ARTWORK")
			b.bars[i] = t
		end
		t:ClearAllPoints()
		t:Show()
		return t
	end
	-- (Host.Tint: drawn again in the new colors after a look change.)
	function b.Paint(over)
		for _, t in ipairs(b.bars) do ns.Host.Tint(t, over and "pop" or "LABEL", t.faint and 0.35 or 1) end
	end
	b:SetScript("OnEnter", function(self)
		self.Paint(true)
		ns.Host.Tip(self, type(name) == "function" and name() or name, nil, nil, "ANCHOR_TOP")
	end)
	b:SetScript("OnLeave", function(self)
		self.Paint(false)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	b:SetScript("OnClick", onClick)
	return b
end

-- Details: a window outline with its right column filled while the details are open.
local function DrawDetails(b, open)
	for _, t in ipairs(b.bars) do t:Hide() end
	local top, bottom, left, right = b.Bar(1), b.Bar(2), b.Bar(3), b.Bar(4)
	top:SetSize(12, 1)
	top:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -5)
	bottom:SetSize(12, 1)
	bottom:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 4, 5)
	left:SetSize(1, 10)
	left:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -5)
	right:SetSize(1, 10)
	right:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -5)
	local fill = b.Bar(5)
	fill:SetSize(open and 5 or 1, 10)
	fill:SetPoint("TOPRIGHT", b, "TOPRIGHT", open and -4 or -8, -5)
	fill.faint = false
	b.Paint(b:IsMouseOver())
end

-- Roll Up: a bar (the window folded to a strip); rolled up: a plus (unroll).
local function DrawRoll(b, rolled)
	for _, t in ipairs(b.bars) do t:Hide() end
	local across = b.Bar(1)
	across:SetSize(10, 2)
	across:SetPoint("CENTER", b, "CENTER", 0, 0)
	if rolled then
		local up = b.Bar(2)
		up:SetSize(2, 10)
		up:SetPoint("CENTER", b, "CENTER", 0, 0)
	end
	b.Paint(b:IsMouseOver())
end

-- ---------------------------------------------------------------------------------------------
-- Place and size
-- ---------------------------------------------------------------------------------------------

-- The window where it was left: its top-left corner, kept in the screen's units from the screen's
-- bottom-left corner, so a change of state or size grows it right and down from the same corner.
local function Place()
	win:ClearAllPoints()
	local spot = Hw.GetSpot()
	local s = win:GetScale()
	if type(spot) == "table" and type(spot[1]) == "number" and type(spot[2]) == "number" and s > 0 then
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot[1] / s, spot[2] / s)
	else
		-- (The design's default: the left of the screen, clear of its middle third.)
		win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	end
end

-- (No place to read: nothing saved, and back on the saved spot or the default one, never left where it can't be seen. In a fight
-- it is only saved: the window may be protected then (a secure stand-in on it), and its anchor is already the last one given.)
local function SavePlace()
	local left, top = win:GetLeft(), win:GetTop()
	local s = win:GetScale()
	if type(left) == "number" and type(top) == "number" then
		local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
		local x, y = State.ClampSpot(left * s, top * s, win:GetWidth() * s, sw, sh)
		Hw.SaveSpot({ x, y })
	end
	if not InCombatLockdown() then Place() end
end

local sizedW, sizedH
-- The window's size for its state, and the column's parts shown for it. foot: the craft bar's
-- height now. The shell is dressed again after a change of size (API.Skin: "Call it again after
-- resizing", DaylightUI/API.md). w, h: a size of the Blizzard Layout's own (WindowLayout.lua).
local function Size(mode, foot, w, h)
	if not w then w, h = State.Size(mode, W.col, Height(), foot) end
	if slideW then w = slideW end
	if w ~= sizedW or h ~= sizedH then
		sizedW, sizedH = w, h
		win:SetSize(w, h)
		ns.SkinWindow(win)
	end
	col:SetWidth(W.col)
	-- (The details' slide: told once, by the draw at its end.)
	if not slideW then Hw.Resized(w) end
end

-- The detail column sliding out of the right edge (or back), at DaylightUI's NORMAL speed, the
-- way the docked pane's fold slides (Pane.lua). The detail page is a fixed 360 wide, so it's drawn
-- once and only uncovered.
local slider
local function Slide(open)
	local from = win:GetWidth()
	local to = W.col + (open and State.DETAIL or 0)
	if not win:IsVisible() or math.abs(from - to) < 1 then
		slideW = nil
		return false
	end
	local duration = (API.Speed and API.Speed.NORMAL) or 0.2
	slider = slider or CreateFrame("Frame")
	local elapsed = 0
	slideW = from
	side:Show()
	slider:SetScript("OnUpdate", function(self, dt)
		elapsed = elapsed + dt
		local t = math.min(1, elapsed / duration)
		t = 1 - (1 - t) * (1 - t)   -- ease out
		slideW = math.floor(from + (to - from) * t + 0.5)
		if t >= 1 then
			self:SetScript("OnUpdate", nil)
			slideW = nil
			-- (The shell is dressed once, at the size it ends at: Size dresses it with no size kept.)
			sizedW = nil
			Window.Render()
			return
		end
		-- (The shell's on the window's edges and follows them through the slide: its corners only
		-- hang on the size for a window narrower than twice their curve, and this one never is.)
		sizedW = slideW
		win:SetWidth(slideW)
	end)
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The header
-- ---------------------------------------------------------------------------------------------

local headIcon, headDot, nameButton, headSkill, skillLine, skillBack
local detailsButton, rollButton, closeButton
local nameTexts = {}

-- The name in the largest size of the type scale that fits (18, 15, 13: WindowState.NameSize),
-- then the skill after it when there is room for it too (it drops first: the 2 px line under the
-- header still shows it).
local function FitName(text, r, g, b, skill, skillInk)
	local buttons = 2 + (win.swapButton and 1 or 0) + 1
	local room = State.HeaderRoom(W.col, buttons)
	local widths = {}
	for size, fs in pairs(nameTexts) do
		fs:SetText(text)
		fs:SetTextColor(r, g, b)
		fs:Hide()
		widths[size] = fs:GetUnboundedStringWidth()
	end
	headSkill:SetText(skill or "")
	headSkill:SetTextColor(Color(skillInk or "LABEL"))
	headSkill:SetWidth(0)
	headSkill:SetWordWrap(false)
	local sw = (skill or "") ~= "" and math.ceil(headSkill:GetUnboundedStringWidth()) or 0
	-- (The warning note, "<name>'s recipes", is the only mark that a linked profession is not
	-- yours: it is never dropped. The name steps down a size or wraps to make room for it, and a
	-- note too long even then wraps itself: WindowState.HeaderFit.)
	local size, nameW, showNote, noteW = State.HeaderFit(widths, room, sw, skillInk == "WARN")
	local fs = nameTexts[size]
	-- (At 13 it fits any profession's name; one longer still wraps to two lines rather than be cut.)
	fs:SetWidth(nameW)
	fs:Show()
	nameButton:SetWidth(nameW + 6 + 8 + 4)
	nameButton.chevron:ClearAllPoints()
	nameButton.chevron:SetPoint("LEFT", fs, "RIGHT", 6, -1)
	if noteW then
		headSkill:SetWidth(noteW)
		headSkill:SetWordWrap(true)
	end
	headSkill:SetShown(showNote)
end

local function SkillLine(value)
	if not value then
		skillLine:Hide()
		return
	end
	skillLine:SetColorTexture(API.Accent())
	skillLine:SetWidth(math.max(1, W.col * math.max(0, math.min(1, value))))
	skillLine:Show()
end

-- The title bar's left side. Your professions are chips across it (WindowChips.lua), the one on
-- show lit and carrying its skill. Two pages spell a name out there instead, since it is the only
-- mark of whose recipes they are: an alt's ("Mira's Alchemy") and someone's linked or guild
-- recipes (the profession, then "<name>'s recipes"). There the name is a button again, and its
-- menu lists all your professions.
local function PaintHead()
	local vr, vg, vb = Color("VALUE")
	local alt, gather = W.alt, W.gather
	local named = alt ~= nil or (not gather and S.mode == "win" and Linked())
	-- (Show Profession Icons off: the name on every page, as on an alt's. It opens the Professions
	-- page, which lists every profession to switch to: Menu.TogglePage.)
	if ns.Get("profChips") == false then named = true end
	W.named = named
	nameButton:SetShown(named)
	-- (The icon's own button goes with the icon: left there it would take presses between chips.)
	W.iconHit:SetShown(named)
	if not named then
		headIcon:Hide()
		headDot:Hide()
		headSkill:Hide()
		local buttons = 2 + (win.swapButton and 1 or 0) + 1
		-- (HeaderRoom is the room for a name that starts after the icon, at 38, and ends before a
		-- chevron: the chips start at the bar's own left margin and use all of it.)
		W.Chips.Paint(State.HeaderRoom(W.col, buttons) + 38 + 14 - W.Chips.LEFT)
		if gather == W.CAMP or Menu.IsPartPage(gather) then
			SkillLine(nil)
		elseif gather then
			local p = Menu.GatherEntry()
			SkillLine(p and p.max > 0 and p.skill / p.max or nil)
		else
			local open = S.mode == "win"
			SkillLine(open and (S.max or 0) > 0 and (S.skill or 0) / S.max or nil)
		end
		return
	end
	W.Chips.Hide()
	headDot:SetShown(Menu.CooldownReady())
	headDot:SetColorTexture(Color("GOOD"))
	if alt then
		local c = ns.Store and ns.Store.Alts()[alt.guid]
		local p = c and type(c.prof) == "table" and c.prof[alt.line] or {}
		-- (The profession's own icon, as on your pages: without it the name stood after an empty
		-- space. Your cooldown's dot isn't theirs: hidden.)
		local icon = ns.Tips and ns.Tips.LineIcon and ns.Tips.LineIcon(alt.line) or nil
		headIcon:SetTexture(icon)
		headIcon:SetShown(icon ~= nil)
		headDot:Hide()
		FitName(L["%s's %s"]:format((c and c.name) or "?", ns.Tips and ns.Tips.LineName(alt.line) or ""), vr, vg, vb,
			("%d / %d"):format(p.skill or 0, p.max or 0))
		SkillLine((p.max or 0) > 0 and (p.skill or 0) / p.max or nil)
		return
	end
	if gather == W.CAMP then
		local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(Menu.CAMP_ICON) or nil
		headIcon:SetTexture(icon)
		headIcon:SetShown(icon ~= nil)
		FitName(L["Camping"], vr, vg, vb)
		SkillLine(nil)
		return
	end
	if Menu.IsPartPage(gather) then
		local name, icon = Menu.PartTitle(gather)
		headIcon:SetTexture(icon)
		headIcon:SetShown(icon ~= nil)
		FitName(name, vr, vg, vb)
		SkillLine(nil)
		return
	end
	if gather then
		local p = Menu.GatherEntry()
		headIcon:SetTexture(p and p.icon or nil)
		headIcon:SetShown(p ~= nil and p.icon ~= nil)
		FitName(p and p.name or L["Profession"], vr, vg, vb, p and p.max > 0 and ("%d / %d"):format(p.skill, p.max) or nil)
		SkillLine(p and p.max > 0 and p.skill / p.max or nil)
		return
	end
	local open = S.mode == "win"
	local icon = open and S.line and TS("GetTradeSkillTexture", S.line) or nil
	if not icon and open then
		for _, p in ipairs(W.MyProfessions()) do if p.line == S.line then icon = p.icon end end
	end
	headIcon:SetTexture(icon)
	headIcon:SetShown(icon ~= nil)
	local skill, ink
	if open and Linked() then
		-- (Someone else's recipes: said where the skill would be, in the warning ink.)
		local _, who = TS("IsTradeSkillLinked")
		skill = type(who) == "string" and L["%s's Recipes"]:format(who) or L["Someone Else's Recipes"]
		ink = "WARN"
	elseif open and (S.max or 0) > 0 then
		skill = ("%d / %d"):format(S.skill or 0, S.max)
	end
	FitName(open and (S.name or L["Profession"]) or "Glowey's Recipes", vr, vg, vb, skill, ink)
	SkillLine(open and (S.max or 0) > 0 and (S.skill or 0) / S.max or nil)
end

local function BuildHeader()
	header = CreateFrame("Frame", nil, win)
	header:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
	header:SetHeight(HEADER)
	local under = header:CreateTexture(nil, "ARTWORK")
	under:SetHeight(1)
	under:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	under:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
	W.Faint(under, 0.06)
	-- The skill line: 2 px in the accent along the header's foot, over a faint track the column wide.
	skillBack = header:CreateTexture(nil, "ARTWORK", nil, 1)
	skillBack:SetHeight(2)
	skillBack:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	W.Faint(skillBack, 0.08)
	skillLine = header:CreateTexture(nil, "ARTWORK", nil, 2)
	skillLine:SetHeight(2)
	skillLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	skillLine:Hide()

	headIcon = header:CreateTexture(nil, "ARTWORK")
	headIcon:SetSize(20, 20)
	headIcon:SetPoint("LEFT", header, "LEFT", 10, 0)
	headIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- A ready cooldown: a dot on the icon's corner (the tiles are in the menu).
	headDot = header:CreateTexture(nil, "OVERLAY")
	headDot:SetSize(6, 6)
	headDot:SetPoint("CENTER", headIcon, "TOPRIGHT", -1, -1)
	headDot:Hide()
	-- Shift-click the icon: your open profession linked to chat, as the game's link button does
	-- (also "Link to Chat" in the professions menu, so it isn't only said here).
	local iconHit = CreateFrame("Button", nil, header)
	iconHit:SetAllPoints(headIcon)
	iconHit:SetScript("OnClick", function()
		if IsModifiedClick("CHATLINK") then Window.LinkOpen() else Menu.TogglePage() end
	end)
	iconHit:SetScript("OnEnter", function(self)
		if not headIcon:IsShown() or not W.Own() then return end
		ns.Host.Tip(self, S.name or L["Profession"], nil, L["Shift-click: Link to Chat"], "ANCHOR_RIGHT")
	end)
	iconHit:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	Pad.Skip(iconHit)   -- (the name beside it is the stop)
	W.iconHit = iconHit

	-- The name (on an alt's page and on someone's recipes: PaintHead): the Professions page's
	-- button (5.3.0; it was the professions menu, listing all of yours).
	nameButton = CreateFrame("Button", nil, header)
	nameButton:SetHeight(24)
	nameButton:SetPoint("LEFT", header, "LEFT", 38, 0)
	for _, size in ipairs({ "title", "head", "body" }) do
		local fs = Text(nameButton, size)
		fs:SetPoint("LEFT", nameButton, "LEFT", 0, 0)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(size == "body")
		fs:Hide()
		nameTexts[size] = fs
	end
	nameButton.chevron = Doc.Chevron(nameButton)
	nameButton.wash = W.Wash(nameButton, "BACKGROUND", 0.05)
	nameButton.wash:SetPoint("TOPLEFT", -4, 0)
	nameButton.wash:SetPoint("BOTTOMRIGHT", 0, 0)
	nameButton.wash:Hide()
	nameButton:SetScript("OnEnter", function(self)
		self.wash:Show()
		self.chevron.Paint("ACCENT")
	end)
	nameButton:SetScript("OnLeave", function(self)
		self.wash:Hide()
		self.chevron.Paint("LABEL")
	end)
	nameButton:SetScript("OnClick", function() Menu.TogglePage() end)
	W.nameButton = nameButton
	-- Your professions as chips (every other page).
	W.Chips.Build(header)
	headSkill = Text(header, "small")
	headSkill:SetPoint("LEFT", nameButton, "RIGHT", 6, 0)
	headSkill:SetWordWrap(false)

	closeButton = API.Close(win, function() Hw.Close() end)
	closeButton:SetPoint("RIGHT", header, "RIGHT", -10, 0)
	-- (Beside the X: the swap button, back to the game's or DaylightUI's profession window.)
	if ns.Swap then win.swapButton = ns.Swap.OnWindow(win, closeButton) end
	rollButton = IconButton(header, function() return W.Rolled() and L["Unroll"] or L["Roll Up"] end,
		function() Window.SetRolled(not W.Rolled()) end)
	rollButton:SetPoint("RIGHT", win.swapButton or closeButton, "LEFT", -6, 0)
	detailsButton = IconButton(header, L["Details"], function() Window.ToggleDetails() end)
	detailsButton:SetPoint("RIGHT", rollButton, "LEFT", -6, 0)
	-- (For Blizzard Style without Daylight UI: WindowBlizzard.lua.)
	W.closeButton, W.rollButton, W.detailsButton = closeButton, rollButton, detailsButton
	W.Dress(closeButton, "close")
	W.Dress(rollButton, "iconButton")
	W.Dress(detailsButton, "iconButton")
	W.headUnder, W.skillBack, W.skillLine = under, skillBack, skillLine
	-- (For the Blizzard Layout, which puts the header's left side away: WindowLayout.lua.)
	W.headIcon, W.headDot, W.headSkill = headIcon, headDot, headSkill
end

-- ---------------------------------------------------------------------------------------------
-- The tabs
-- ---------------------------------------------------------------------------------------------

-- (missing: the Recipes tab's To Learn view since 2026-12-16, State.VIEWS: no button shows these words;
-- they name it where a tab's words are asked for, as a saved tab's check.)
-- (materials, spec: Card Look's own tabs, State.LOOK_KEYS; with the look off no button shows these either.)
local TAB_WORDS = { recipes = L["Recipes"], queue = L["Queue"], missing = L["To Learn"],
	materials = L["Materials"], spec = L["Specialization"] }

-- A tab's words: ours, or a plugin's own tab's (ns.ExtraTabs, API.lua's RegisterTab).
function Window.TabWord(key)
	local extra = ns.ExtraTabs and ns.ExtraTabs[key]
	return TAB_WORDS[key] or (extra and extra.label) or nil
end

local MakeTab        -- (below) one tab's button
local function TabLabel(key)
	if key == "queue" then
		-- (What the tab shows: the profession picked on it. Queue.View)
		local n = ns.Queue and #ns.Queue.Of(ns.Queue.View()) or 0
		if n > 0 then return L["Queue (%d)"]:format(n) end
	end
	return Window.TabWord(key)
end

-- The tab row laid out for the tabs that show (WindowState.TabLayout: the column grows with it
-- to 520, then its padding shrinks, then it takes a second row; a label is never cut). Sets W.col
-- and W.tab; returns the row's height (0 with no tabs: an alt's or a gathering page).
local function PaintTabs()
	-- (Asked once a draw: Card Look's own row reads W.tabKeys, Modules/Look.lua.)
	local keys = State.Tabs()
	W.tabKeys = keys
	W.tab = State.TabFor(want, keys)
	local other = Other()
	local shown = {}
	for _, key in ipairs(keys) do shown[key] = true end
	-- (A profession the data has no recipes for, as Fishing with its camping recipes alone: no
	-- queue or missing recipes to show, so only its Recipes tab.)
	if S.mode == "win" and S.line == nil and not Linked() then
		shown = { recipes = true }
		W.tab = "recipes"
	end
	-- widths: the labels as they read now (the tabs are laid out from these); reserve: the same
	-- with the queue's tab at its reserved longest, "Queue (99)" (the column's width comes from
	-- these, so it does not move as the queue fills and empties).
	local pieces, widths, reserve = {}, {}, {}
	-- (A plugin's tab registered after the window was made: its button now.)
	for i, key in ipairs(State.TAB_KEYS) do
		if not tabOf[key] then MakeTab(i, key) end
	end
	for _, b in ipairs(tabButtons) do
		local on = shown[b.key] and not other
		b:SetShown(on)
		if on then
			local n = #pieces + 1
			pieces[n] = b
			local longest = 0
			if b.key == "queue" then
				b.text:SetText(L["Queue (%d)"]:format(99))
				longest = b.text:GetUnboundedStringWidth()
			end
			b.text:SetText(TabLabel(b.key))
			widths[n] = b.text:GetUnboundedStringWidth()
			reserve[n] = math.max(longest, widths[n])
		end
	end
	-- A page without tabs (an alt's recipes, a gathering profession, camping) keeps the column as
	-- wide as it was: nothing snaps narrower and back as you look at an alt.
	if other or #pieces == 0 then return 0 end
	-- The column: what the tab row asks at its reserved widths, and what the craft bar's one row
	-- asks at its (WindowState.Column; WindowList's CraftBarNeed). The tabs are then laid out from
	-- their own words in a column at least that wide: never cut, and never wider than 520 for it.
	-- (Blizzard Style: no tab narrower than its art's two end caps, WindowBlizzard.lua.)
	local capped = W.Blz and W.Blz.TabMin() or nil
	local least = State.Column(State.TabLayout(reserve, { minTab = capped }).col, List.CraftBarNeed())
	local layout = State.TabLayout(widths, { min = least, max = math.max(State.MAX_W, least), minTab = capped })
	W.col = layout.col
	for i, b in ipairs(pieces) do
		local t = layout.tabs[i]
		b:ClearAllPoints()
		b:SetSize(t.w, 26)
		b:SetPoint("BOTTOMLEFT", tabRow, "TOPLEFT", t.x, -(t.row * State.TABS))
		-- (A view lights the tab it lives in: To Learn, the Recipes tab. State.TabOf)
		if b.key == State.TabOf(W.tab) then
			b.text:SetTextColor(Color("VALUE"))
			b.line:SetColorTexture(API.Accent())
			b.line:Show()
		else
			b.text:SetTextColor(Color(b:IsMouseOver() and "VALUE" or "LABEL"))
			b.line:Hide()
		end
	end
	return layout.rows * State.TABS
end

function MakeTab(i, key)
	local b = CreateFrame("Button", nil, tabRow)
	b.key = key
	b.text = Text(b, "small")
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetWordWrap(false)
	b.text:SetText(Window.TabWord(key) or key)
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(2)
	b.line:SetPoint("BOTTOMLEFT", 6, 0)
	b.line:SetPoint("BOTTOMRIGHT", -6, 0)
	b:SetScript("OnClick", function() Window.SetTab(b.key) end)
	b:SetScript("OnEnter", function() b.text:SetTextColor(Color("VALUE")) end)
	b:SetScript("OnLeave", function()
		if b.key ~= State.TabOf(W.tab) then b.text:SetTextColor(Color("LABEL")) end
	end)
	tabButtons[i] = b
	tabOf[key] = b
	W.Dress(b, "tab")
end

local function BuildTabs()
	tabRow = CreateFrame("Frame", nil, col)
	tabRow:SetPoint("TOPLEFT", col, "TOPLEFT", 0, 0)
	tabRow:SetPoint("TOPRIGHT", col, "TOPRIGHT", 0, 0)
	tabRow:SetHeight(State.TABS)
	local under = tabRow:CreateTexture(nil, "ARTWORK")
	under:SetHeight(1)
	under:SetPoint("BOTTOMLEFT", tabRow, "BOTTOMLEFT", 0, 0)
	under:SetPoint("BOTTOMRIGHT", tabRow, "BOTTOMRIGHT", 0, 0)
	W.Faint(under, 0.06)
	for i, key in ipairs(State.TAB_KEYS) do MakeTab(i, key) end
	W.tabButtons, W.tabRow, W.tabUnder = tabButtons, tabRow, under
end

-- ---------------------------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------------------------

-- B on a controller, one level at a time (the design: "B closes Details first, then the
-- window"): the professions menu, then the details, then the window.
local function CloseOne()
	if Menu.Shown() then
		Menu.Close()
	elseif not W.Rolled() and Mode() == "expanded" then
		Window.SetDetails(false)
	else
		Hw.Close()
	end
end

-- The window on a controller. Its own function: one Build alone would reach more than the 60
-- outside locals Lua 5.1 lets one function use, and the file would not load at all.
local function BuildPad()
	-- A controller (Guide.lua's Pad, DaylightUI.Pad behind it): the game's cursor moves over the
	-- window's rows and buttons while it's shown, A presses, B closes one level, LB / RB step
	-- through the tabs, X is Create, Y opens the details (Y on a row with its own menu opens that:
	-- DaylightUI's own "More"), the left menu button goes to the search box (the kit finds the box
	-- itself, by the mark API.Input gives a search box: DaylightUI/Pad.lua:946-966, Options/
	-- Widgets.lua:1404; nothing is set here for it), the right stick scrolls the list the cursor is
	-- in. While the professions menu is open the window's own keys do nothing and LB / RB step no
	-- tab: X, Y and the tabs would act on the window under the menu, on a row the cursor is not on. Every Button is a stop of the game's cursor whether or not
	-- it takes the mouse (SmartNavigation_CanFocusFrame: Blizzard_GamepadSmartNavigation/
	-- Utility.lua:263-275), so the look-alike Stop is one, and A on it is the secure Stop's action.
	local listPad = List.PadScroller()
	win.padTabs = function()
		local list, at = {}, nil
		-- (The kit steps nothing with fewer than two: DaylightUI/Pad.lua:141-146.)
		if Menu.Shown() then return list, at end
		-- (The Blizzard Layout's tabs are its own, under the window: WindowLayout.lua.)
		-- (Card Look's are its own too: Modules/Look.lua.)
		for _, b in ipairs(W.Lay and W.Lay.Active() and W.Lay.Tabs() or W.Look and W.Look.On() and W.Look.Tabs() or tabButtons) do
			if b:IsVisible() then
				list[#list + 1] = b
				-- (A view is at its tab: To Learn at Recipes. State.TabOf)
				if b.key == State.TabOf(W.tab) then at = #list end

			end
		end
		return list, at
	end
	-- The cursor starts on Stop while rolled up and making, else on the picked recipe (else the
	-- list's first row, else the professions menu).
	win.padFirst = function()
		local cb = W.craftBar
		if W.Rolled() and cb and cb.stop:IsVisible() then return cb.stop end
		return List.FirstStop() or nameButton
	end
	local function Make()
		local cb = W.craftBar
		if cb and cb:IsVisible() and cb.make:IsVisible() and not cb.make.off then return cb.make end
		return nil
	end
	local function HasMore(at)
		return type(at) == "table" and type(at.padMore) == "function" and at.padMore(at) ~= nil
	end
	win.padKeys = {
		-- A on Stop: the secure Stop's own action, through DaylightUI's secure key (the Stop drawn
		-- here only shows it). A on a profession's row in the menu: that profession's spell, the
		-- same way (Menu.PadCast; the hint stays "Select", Daylight UI's own word for A).
		{ key = "A", label = function(at)
				if Menu.Shown() or Menu.PadCast(at) then return nil end
				-- (A page's secure stand-in, SecureOver.lua: Disenchant. Its own words.)
				-- (A row standing in for one has no words of its own on A: Daylight UI's "Select".)
				if type(at) == "table" and type(at.padSecure) == "function" then
					-- (In a fight its secure action isn't given (secure, below): no promise of it. W10)
					if InCombatLockdown() then return nil end
					return at.text and at.text:GetText() or nil
				end
				return L["Stop"]
			end,
			-- (A page's secure stand-in in a fight: A does nothing, so the entry is left out. W10)
			when = function(at)
				return not (type(at) == "table" and type(at.padSecure) == "function" and InCombatLockdown())
			end,
			secure = function(at)
				-- (A profession's chip in the title bar, or its row in the menu.)
				local cast = Menu.PadCast(at)
				if cast or Menu.Shown() then return cast end
				-- (A page's button that stands in for a secure action: what it carries now.)
				if type(at) == "table" and type(at.padSecure) == "function" and not InCombatLockdown() then
					local ok, attrs = pcall(at.padSecure)
					if ok and type(attrs) == "table" then return attrs end
				end
				local cb = W.craftBar
				if cb and at == cb.stop and cb.stop:IsVisible() and not cb.stop.off then
					return { type = "macro", macrotext = "/stopcasting" }
				end
				return nil
			end,
			-- (Right after the secure action: the page's own follow-up, as the mouse's click has.)
			after = function(at)
				if type(at) == "table" and type(at.secureAfter) == "function" then pcall(at.secureAfter) end
			end },
		{ key = "X", label = function() local b = Make() return b and b.text:GetText() or L["Create"] end,
			when = function() return not Menu.Shown() and Make() ~= nil end,
			run = function() local b = Make() if b and not Menu.Shown() then b:Click() end end },
		-- Y: the details (unrolls a rolled-up window). On a stop with a menu of its own, DaylightUI's
		-- default Y ("More") comes after this entry and takes it.
		{ key = "Y", label = function() return W.Rolled() and L["Unroll"] or L["Details"] end,
			when = function(at)
				if Menu.Shown() or HasMore(at) then return false end
				-- (The Blizzard Layout's details are always open.)
				if W.Lay and W.Lay.Active() then return false end
				if W.Look and W.Look.On() then return false end   -- (Card Look's too)
				return W.Rolled() or State.HasDetails(W.tab, Other())
			end,
			run = function()
				if W.Rolled() then Window.SetRolled(false) else Window.ToggleDetails() end
			end },
		-- Menu-left on a page's row with a Shift action (Doc's o.shift: the Profit tab's "Queue 1"):
		-- what a Shift-click on it does with a mouse, named with the row's own word, as the shop
		-- strips' Menu-left (Shop.lua). Elsewhere it is hidden and Daylight UI's own Menu-left
		-- (Search, where a page has a search box) comes after it and takes the key.
		{ key = "MENU_LEFT",
			label = function(stop) return type(stop) == "table" and type(stop.shift) == "table" and stop.shift.text or "" end,
			when = function(stop)
				return not Menu.Shown() and type(stop) == "table" and type(stop.shift) == "table"
					and type(stop.shift.run) == "function" and type(stop.shift.text) == "string"
			end,
			run = function(stop)
				if type(stop) == "table" and type(stop.shift) == "table" and type(stop.shift.run) == "function" then stop.shift.run() end
			end },
		-- Menu-right on a recipe row of your own profession's list: Set Favorite / Remove Favorite, the
		-- row's star (a mouse clicks the star or right-clicks the row). Y stays Details.
		{ key = "MENU_RIGHT",
			label = function(stop)
				local spell = List.FavSpell(stop)
				if not spell then return "" end
				return ns.Shelves.IsFavorite(spell) and L["Remove Favorite"] or L["Set Favorite"]
			end,
			when = function(stop) return not Menu.Shown() and List.FavSpell(stop) ~= nil end,
			run = function(stop)
				local spell = List.FavSpell(stop)
				if not spell or Menu.Shown() then return end
				-- (The cursor's row keeps showing this recipe as the Favorites shelf comes or goes.)
				List.Hold(stop, spell)
				ns.Shelves.Toggle(spell)
			end },
	}
	Pad.Follow(win, CloseOne)
	-- Host.Window after the controller: B keeps closing one level at a time (CloseOne), Escape
	-- closes the window (Host.Close, a fade), and with Daylight UI it joins its window room: the
	-- other windows slide aside for it (DaylightUI/Windows/Room.lua:1-6), unless Window Placement is
	-- Floating (the owner's decision D5, 2026-12-09: a floating window is moved by nothing but the
	-- player). Host asks room again at each Host.Moved (Hw.Moved). Host follows no frame that is
	-- followed already (__gloweyFollowed, set by Guide.lua's Pad.Follow).
	local H = ns.Host
	if H and H.Window then H.Window(win, { room = function() return not Window.Floating() end }) end
	win.listPad = listPad
end

-- The bottom edge's grip: three short bars (the fold tab's grip, lying down). Dragging it sets the
-- height the way DaylightUI's own grip sizes its windows: the height at the start plus the mouse's
-- travel, not StartSizing (DaylightUI/Windows/Frame.lua:392-412), saved on release.
local function BuildGrip()
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(40, 8)
	grip:SetPoint("BOTTOM", col, "BOTTOM", 0, 0)
	grip:SetFrameLevel(win:GetFrameLevel() + 20)
	grip.bars = {}
	for i = 1, 3 do
		local bar = grip:CreateTexture(nil, "OVERLAY")
		bar:SetSize(6, 2)
		bar:SetPoint("CENTER", grip, "CENTER", (i - 2) * 9, 0)
		grip.bars[i] = bar
	end
	-- (Host.Tint: drawn again in the new colors after a look change.)
	function grip.Paint(over)
		for _, bar in ipairs(grip.bars) do ns.Host.Tint(bar, over and "pop" or "LABEL", over and 1 or 0.6) end
	end
	grip.Paint(false)
	local function CursorY()
		-- (GetCursorPosition: the mouse in screen pixels; Blizzard_APIDocumentationGenerated/
		-- InputDocumentation.lua:30. Divided by the window's effective scale for its own units.)
		local _, y = GetCursorPosition()
		local s = win:GetEffectiveScale()
		if type(s) ~= "number" or s <= 0 then s = 1 end
		return (tonumber(y) or 0) / s
	end
	-- While the edge is dragged only the window's height changes (W5): its parts are anchored to its
	-- edges (Render's compact layout, WindowLayout.lua's Shape) and the list fills its rows on its own
	-- size change (WindowList.lua). One full layout when the drag ends (Stop), as Daylight UI's grip
	-- stretches live and lays out at the end (DaylightUI/Windows/Frame.lua:595-597).
	local function Live(h)
		if not Window.Shown() then return end
		local lay = W.Lay
		if lay and lay.Active() and lay.LiveHeight then h = lay.LiveHeight(h) end
		win:SetHeight(h)
	end
	-- The drag's end, however it comes: the release on the grip (OnMouseUp), anywhere else
	-- (GLOBAL_MOUSE_UP), a release the game never told us of (the button is up: OnUpdate), the window
	-- hiding. Cleared first, so nothing after can leave it running (W1).
	local function Stop()
		if not grip.grab then return end
		grip.grab = nil
		grip:SetScript("OnUpdate", nil)
		grip:UnregisterEvent("GLOBAL_MOUSE_UP")
		grip:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		local h = liveHeight
		liveHeight = nil
		if not grip:IsMouseOver() then grip.Paint(false) end
		if not h then return end
		-- (Saved and laid out once; an error there is reported, and the room and the dock still hear.)
		local ok, err = pcall(Window.SetHeight, h)
		if not ok then geterrorhandler()(err) end
		-- (Daylight UI's window room learns the new size, as after its own grip: Frame.lua:633. W6)
		Hw.Moved()
		-- (Beside the Auction House: one look now, none while it was dragged: the neighbor's live().)
		if ns.Dock and ns.Dock.Look then pcall(ns.Dock.Look, "ah") end
	end
	grip:SetScript("OnEnter", function() grip.Paint(true) end)
	grip:SetScript("OnLeave", function() if not grip.grab then grip.Paint(false) end end)
	grip:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		grip.grab = { y = CursorY(), h = Height(), at = GetTime() }
		-- (GLOBAL_MOUSE_UP / GLOBAL_MOUSE_DOWN: payload the button, Forever's SystemInfo events. Heard
		-- while dragging only.)
		grip:RegisterEvent("GLOBAL_MOUSE_UP")
		grip:RegisterEvent("GLOBAL_MOUSE_DOWN")
		grip:SetScript("OnUpdate", function()
			local g = grip.grab
			if not g then return end
			-- (A release the game never passed on, let go outside its window or over an Alt-Tab: the
			-- button is up, so the drag is over. IsMouseButtonDown, InputDocumentation; GloweyLib
			-- Host's own grip the same way, Host.lua GripDrag.)
			local down = _G.IsMouseButtonDown
			if type(down) == "function" and not down("LeftButton") then return Stop() end
			local sh = UIParent:GetHeight()
			local h = State.ClampHeight(g.h + (g.y - CursorY()), sh and sh > 0 and sh / Scale() or nil)
			if h ~= liveHeight then
				liveHeight = h
				Live(h)
			end
		end)
	end)
	grip:SetScript("OnMouseUp", Stop)
	-- (Any button let go ends it, and any pressed after the press that began it: a release the game
	-- never passed on can leave the left button reading as held until the next left press, so a
	-- right-click elsewhere ends it too.)
	grip:SetScript("OnEvent", function(_, event)
		local g = grip.grab
		if not g then return end
		if event == "GLOBAL_MOUSE_UP" or (event == "GLOBAL_MOUSE_DOWN" and GetTime() ~= g.at) then Stop() end
	end)
	grip:SetScript("OnHide", Stop)
	-- (A controller sets the height with the Window Height setting: no stop here.)
	Pad.Skip(grip)
	win.grip = grip
end

local function Draggable()
	-- Dragged by its header, and a right-click on the header puts it back at its default place and
	-- height: DaylightUI's own windows' way (Win.Drag, DaylightUI/Windows/Frame.lua:521-545).
	local function OnHeader()
		local top, s = win:GetTop(), win:GetEffectiveScale()
		local _, y = GetCursorPosition()
		if type(top) ~= "number" or type(y) ~= "number" or not s or s <= 0 then return false end
		return y / s >= top - HEADER
	end
	-- The game's own StartMoving isn't used: Daylight UI's author saw a frame given to it vanish at the start of the drag and stay
	-- gone (DaylightUI/Movers.lua:960-964, 3.0.3), as the owner's window did after a change of Window Size (2026-12-22; the cause
	-- itself is not proven). A plain SetPoint follows the cursor's travel instead.
	-- grab: while a drag lasts: left, top (its corner as it began) and x, y (now), in the window's own units; spotX, spotY: now in
	-- UIParent's, which hold through a change of its scale; cx, cy: the cursor as it began; k, s: the scales all of these are for.
	local grab
	-- (Screen pixels over the effective scale: Blizzard_SharedXML/InputUtil.lua:9-13.)
	local function Cursor(k)
		local x, y = GetCursorPosition()
		if type(x) ~= "number" or type(y) ~= "number" then return nil end
		return x / k, y / k
	end
	-- (Kept on the screen here, so the game's clamp never has to move it: what GetLeft answers for a point beyond the edge is in no
	-- file. The travel is always the whole one since the start, so it comes off an edge as soon as the cursor is back.)
	local function Within(left, top, s)
		local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
		return State.DragSpot(left, top, win:GetWidth(), win:GetHeight(), sw and sw > 0 and sw / s or nil, sh and sh > 0 and sh / s or nil,
			win:GetClampRectInsets())
	end
	local function Put(x, y)
		win:ClearAllPoints()
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
	end
	-- (W1b) While the header drag lasts, a frame of its own moves the window and hears the button come up: a release the
	-- game never passed on would leave the window following the cursor. Cleared when the drag ends: nothing runs otherwise.
	local watch = CreateFrame("Frame", nil, win)
	local EVENTS = { "GLOBAL_MOUSE_UP", "GLOBAL_MOUSE_DOWN", "PLAYER_REGEN_DISABLED" }
	local Stop
	local function Follow()
		local g, down = grab, _G.IsMouseButtonDown
		if not g or (type(down) == "function" and not down("LeftButton")) then return Stop() end
		-- (A fight: SetPoint may be blocked. Another scale: these numbers are for the old one.)
		if InCombatLockdown() or win:GetEffectiveScale() ~= g.k or win:GetScale() ~= g.s then return Stop() end
		local cx, cy = Cursor(g.k)
		if not cx then return end
		local x, y = Within(g.left + cx - g.cx, g.top + cy - g.cy, g.s)
		if x == g.x and y == g.y then return end
		g.x, g.y, g.spotX, g.spotY = x, y, x * g.s, y * g.s
		Put(x, y)
	end
	local function Watch(on)
		watch.at = on and GetTime() or nil
		for _, event in ipairs(EVENTS) do
			if on then watch:RegisterEvent(event) else watch:UnregisterEvent(event) end
		end
		watch:SetScript("OnUpdate", on and Follow or nil)
	end
	-- (Any button let go, or pressed after the drag began, ends it: as the grip's. So does a fight's start.)
	watch:SetScript("OnEvent", function(_, event)
		if event ~= "GLOBAL_MOUSE_DOWN" or GetTime() ~= watch.at then Stop() end
	end)
	Stop = function()
		if not win.dragging then return end
		local g = grab
		win.dragging, grab = nil, nil
		Watch(false)
		Hw.KeepAuto()
		-- (Where the drag had it, at the scale it has now: a Daylight UI slide or the dock may have moved it since.)
		local s = win:GetScale()
		if g and not InCombatLockdown() and type(s) == "number" and s > 0 then Put(g.spotX / s, g.spotY / s) end
		SavePlace()
		-- (Dragged beside the Auction House: it stays where the player put it: GloweyLib's Dock.)
		if ns.Dock then ns.Dock.NeighborDragged("ah", win) end
		-- (Anchored at one point again by SavePlace: its new spot is home in the window room.)
		Hw.Moved()
		Window.Relayout()
	end
	-- (Before anything sets its scale: Window.Rescale, PreviewSwitched.)
	Hw.EndDrag = function() Stop() end
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", function(self)
		if InCombatLockdown() or not OnHeader() then return end
		local left, top, k, s = self:GetLeft(), self:GetTop(), self:GetEffectiveScale(), self:GetScale()
		if type(left) ~= "number" or type(s) ~= "number" or s <= 0 then return end
		local cx, cy = Cursor(k)
		if not cx then return end
		left, top = Within(left, top, s)
		grab = { left = left, top = top, x = left, y = top, spotX = left * s, spotY = top * s, cx = cx, cy = cy, k = k, s = s }
		self.dragging = true
		Watch(true)
	end)
	win:SetScript("OnDragStop", Stop)
	win:HookScript("OnHide", Stop)
	win:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" and OnHeader() then Window.ResetPlace() end
	end)
end

local function BuildBody()
	col = CreateFrame("Frame", nil, win)
	col:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -HEADER)
	col:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 0, 0)
	col:SetWidth(W.col)
	BuildTabs()
	body = CreateFrame("Frame", nil, col)
	body:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -State.TABS)
	body:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
	W.body = body

	List.Build(body)
	List.BuildSummary(body)
	local craftBar = List.BuildCraftBar(body)
	craftBar:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	craftBar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	-- The other tabs: one page down the column, the missing list with its search above it.
	pageSearch = API.Input(body, { search = true, hint = L["Search Missing Recipes"],
		onChange = function(text)
			text = ns.Fold(text)
			if ns.Sim and ns.Sim.On() then return end   -- (a tour's sample: Window.ShowForTour empties the boxes)
			if text == (pageSearch.filter or "") then return end
			pageSearch.filter = text
			W.Debounce(function()
				if pageDoc then pageDoc:Top() end
				Window.Render()
			end)
		end })
	pageSearch:SetPoint("TOPLEFT", body, "TOPLEFT", PAD - 2, -8)
	pageSearch:SetPoint("RIGHT", body, "RIGHT", -(PAD - 2), 0)
	pageDoc = Doc.New(body, { pad = PAD, redraw = function() Window.Render() end })
	W.Dress(pageSearch, "input")
	W.Dress(pageDoc.thumb, "scrollbar")

	altDoc = Doc.New(body, { pad = PAD, redraw = function() Window.Render() end })
	altDoc.search = API.Input(body, { search = true, hint = L["Search Their Recipes"],
		onChange = function(text)
			text = ns.Fold(text)
			if ns.Sim and ns.Sim.On() then return end
			if text == Menu.altFilter then return end
			Menu.altFilter = text
			W.Debounce(function() Window.Render() end)
		end })
	altDoc.search:SetPoint("TOPLEFT", body, "TOPLEFT", PAD - 2, -8)
	altDoc.search:SetPoint("RIGHT", body, "RIGHT", -(PAD - 2), 0)
	W.Dress(altDoc.search, "input")
	W.Dress(altDoc.thumb, "scrollbar")

	-- The detail column: out of the right edge, under the header, a fixed 360 wide (so its page is
	-- drawn once and the slide only uncovers it).
	side = CreateFrame("Frame", nil, win)
	side:SetPoint("TOPLEFT", col, "TOPRIGHT", 0, 0)
	side:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
	side:SetClipsChildren(true)
	side:Hide()
	local edge = side:CreateTexture(nil, "ARTWORK")
	edge:SetWidth(1)
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	W.Faint(edge, 0.06)
	-- (redraw: what a fold's press here calls, D:Fold. Its width is fixed, so a change of size never does.)
	detail = Doc.New(side, { pad = PAD, width = State.DETAIL - 1, redraw = function() Window.Render() end })
	W.Dress(detail.thumb, "scrollbar")
	detail.scroll:SetPoint("TOPLEFT", side, "TOPLEFT", 1, -4)
	detail.scroll:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 1, 4)
	detail.scroll:SetWidth(State.DETAIL - 1)
	W.side = side
end

-- Frame levels stop at 10000 (SetFrameLevel: 0-10000), and a Toplevel window is raised one over the
-- highest frame of its stratum when shown or pressed: one frame anywhere in MEDIUM at 10000
-- (ForeverDungeonJournal's world-map markers, Systems/MapMarkers.lua:336) takes the window and
-- everything in it to 10000, level with one another. At one level which takes a press isn't
-- documented, and the window could take the presses meant for its title bar's chips (owner report
-- 2026-12-10: "these buttons do not work, at all"). So the window stays LEVEL_ROOM under the cap
-- after any raise: its own frames keep their order over it, and the secure button stays one over
-- what it covers. Looked at when it shows and a moment after a press on it (GLOBAL_MOUSE_DOWN);
-- nothing runs otherwise.
local LEVEL_ROOM = 200
local function Headroom()
	if not win then return end
	local level = win:GetFrameLevel()
	if type(level) == "number" and level > 10000 - LEVEL_ROOM then win:SetFrameLevel(10000 - LEVEL_ROOM) end
end
W.Headroom = Headroom
W.LEVEL_ROOM = LEVEL_ROOM

local function Build()
	win = CreateFrame("Frame", "DaylightRecipesWindow", UIParent)
	W.win = win
	-- (As wide as the look in use draws it: Daylight UI's room measures it as it opens, before its first draw.)
	local mode = Mode()
	local w, h
	if mode == "layout" then
		w, h = W.Lay.Size(Height(), nil, W.Lay.Width(W.Lay.detailW))
	else
		w, h = State.Size(mode, mode == "cards" and State.LOOK_W or W.col, Height(), State.FOOT)
	end
	win:SetSize(w, h)
	Hw.width = w
	win:SetFrameStrata("MEDIUM")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:Hide()
	Hw.ApplyScale()
	ns.SkinWindow(win)
	Place()
	Draggable()
	-- Beside the Auction House while it is open (GloweyLib's Dock, the owner's decision of
	-- 2026-12-08): the window stands beside the Auction House window and what is docked to it
	-- (Glowey's Gear's Upgrades for Sale, the shop strip), its top level with that window's,
	-- Daylight UI's window gap away (Room.GAP 8); the right first, else the left. Never saved: it goes
	-- back to its own spot when the Auction House closes or it is shut, unless the player dragged it
	-- meanwhile (Stop, Draggable: Dock.NeighborDragged). The room is told its new home (Hw.Moved).
	if ns.Dock then
		Hw.neighbor = ns.Dock.Neighbor("ah", {
			frame = win,
			move = function(x, top)
				local s = win:GetScale()
				if type(s) ~= "number" or s <= 0 then return end
				win:ClearAllPoints()
				-- (x, top in UIParent units; the offsets are in the window's own.)
				win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, top / s)
				Hw.Moved()
			end,
			restore = function()
				Place()
				Hw.Moved()
			end,
			-- (Window Placement: Floating keeps it out of the dock: Dock MINOR 3's want(), only false
			-- counts. An older Dock reads neither field and snaps as before.)
			-- (Card Look with no room for it: the same. Hw.Wanted)
			want = function() return Hw.Wanted() end,
			-- (Its bottom edge dragged: no look per pixel; the grip's Stop looks once. W5)
			live = function() return win.grip ~= nil and win.grip.grab ~= nil end,
		}, ns.me)
	end
	-- Esc closes it like any window (and ends the trade skill with it): Host.Window (BuildPad); the
	-- game's own list only without Host (the offline tests).
	if not (ns.Host and ns.Host.Window) and type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "DaylightRecipesWindow") end
	win:HookScript("OnShow", function()
		Headroom()
		C_Timer.After(0, Headroom)
		if W.Chips and W.Chips.QuietCaps then W.Chips.QuietCaps() end
	end)
	win:RegisterEvent("GLOBAL_MOUSE_DOWN")
	win:HookScript("OnEvent", function(self, event)
		if event == "GLOBAL_MOUSE_DOWN" and self:IsShown() and self:IsMouseOver() then
			-- (A source-folder build notes what the press was over: Menu.PressNote.)
			if Menu.PressNote then Menu.PressNote("down") end
			C_Timer.After(0, function()
				Headroom()
				if W.Chips and W.Chips.QuietCaps then W.Chips.QuietCaps() end
			end)
		end
	end)
	win:HookScript("OnHide", function()
		-- (Closed: no longer rolled up by itself. Hidden with the whole screen, Alt+Z, it still says it is shown.)
		if not win:IsShown() then Hw.EndAuto() end
		-- (Raised for a tour that is over (TourRaise, TourDone not reached): back to its own layer. W8)
		if not Window.tourRaised and win:GetFrameStrata() ~= "MEDIUM" then win:SetFrameStrata("MEDIUM") end
		-- (A page's secure stand-in over one of its buttons goes with it: SecureOver.lua.)
		if ns.SecureOver then ns.SecureOver.Hide() end
		Menu.Close()
		-- (Also with the menu shut: the caster a Blizzard Layout side tab put under the mouse is
		-- see-through, and would take a click where the window was.)
		Menu.HideCaster()
		-- (A secure Stop a fight keeps out shows its own face where it is: WindowList's SyncStop.)
		List.SyncStop(false)
		if ns.Take and ns.Take.OursNow() then ns.Take.Close() end
	end)
	win:SetScript("OnShow", function()
		ns.Changed()
		-- (A tour is showing the window: above DaylightUI's options, where Retake Tour is clicked,
		-- and on its Recipes tab. Window.ShowForTour)
		if Window.tourRaised then Window.TourRaise() end
		-- (The first time, on this account: the window's tour. RecipesGuide.lua)
		if ns.Guide and not (ns.Sim and ns.Sim.On()) then ns.Guide.Offer("window") end
	end)
	BuildHeader()
	BuildBody()
	BuildGrip()
	BuildPad()
end

-- ---------------------------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------------------------

local pageCtx   -- (declared first: its own pickMissing sets its pin)
pageCtx = {
	make = true,
	redraw = function() Window.Render() end,
	-- (entry: the queue entry picked, whose remaining count the count box takes.)
	pick = function(spell, entry)
		Window.SetTab("recipes")
		if entry then List.TakeEntry(entry) end
		Window.Select(spell)
	end,
}
-- (A recipe you don't know: the Missing tab, its sources in the details. Only while that tab shows
-- (State.MissingOn): with it off, ctx.pickMissing is nil, so a page leaves such a row unclickable
-- (API.lua: "check it's there") rather than give it a press that opens nothing.)
local function PickMissing(spell)
	if type(spell) ~= "number" or not State.MissingOn() then return end
	missingPick = spell
	if detail then detail:Top() end
	Window.SetTab("missing")
	-- (Set after SetTab, which clears it: with no detail column the recipe is pinned, open, at
	-- the top of the list, whatever the search, the zone switch or the page shows.)
	pageCtx.pinSpell = spell
	Window.Render()
end
setmetatable(pageCtx, { __index = function(_, key)
	if key == "pickMissing" and State.MissingOn() then return PickMissing end
	return nil
end })

local function Draw(d, fn, ...)
	d:Begin()
	local ok, err = pcall(fn, d, ...)
	if not ok then
		geterrorhandler()(err)
		d:Line(L["Something went wrong drawing this page."], "small", "BAD")
	end
	d:Finish()
end

local function NoSession(d)
	d:Line(L["Open a profession from the title bar above (or cast it from the spellbook)."], "body", "OFF")
end

-- The detail column's page for the tab: the picked missing recipe's sources on Missing, the picked
-- recipe everywhere else.
local function DetailPage(d)
	if S.mode ~= "win" then return NoSession(d) end
	if W.tab == "missing" then return Pages.MissingDetail(d, missingPick) end
	-- (The Route tab: the step's recipe, RoutePage.lua.)
	if W.tab == "route" and ns.RoutePage then return ns.RoutePage.Detail(d) end
	return List.DetailPage(d)
end

local Render
local stuckTo      -- the page the right stick was last put on

function Window.Render()
	if not Window.Shown() then return end
	Render()
	-- A controller: the game finds the window's buttons again (they come and go with the page),
	-- and the stick goes to the new page's list (a row the cursor enters takes it after).
	if Pad.On() then
		local page = Other() and "other" or W.tab
		if page ~= stuckTo then
			stuckTo = page
			Pad.Stick(win, page == "recipes" and win.listPad or page == "other" and altDoc.scroll or pageDoc.scroll)
		end
		Pad.Settle()
	end
end

-- The detail column shown from its top (New Layout (Preview): a step picked on the Route tab, its ledger at the
-- column's head: RoutePage.Pick). Nothing without the column.
function Window.DetailTop()
	if detail then detail:Top() end
end

-- New Layout (Preview) switched on the same page: the list's rows change height (WindowList.lua's RowH), so the
-- picked recipe is scrolled into view again, and the controller's stick is put on the page anew (Window.Render's
-- Pad.Stick, then Pad.Settle keeps the cursor on a row that shows).
local function PreviewSwitched()
	-- (The buy list reads the preview's Gather marks (Shop.List): the vendor and Auction House strips drawn
	-- again with the layout that now applies, window shown or not. After a fight's hold, the same.)
	if ns.Shop and ns.Shop.Refresh then ns.Shop.Refresh() end
	-- (Card Look turned on or off, the window shown or not: its frames back first when off, then the scale for the
	-- width it has now, and its place. The saved spot is only read, never written: off, it is where it was.)
	local turned = win ~= nil and Hw.Cards() ~= Hw.cards
	if turned then
		if Hw.EndDrag then Hw.EndDrag() end
		-- (Rolled up by itself was for the look that was on. The dock is told below.)
		Hw.auto, Hw.armed = nil, nil
		if slider then slider:SetScript("OnUpdate", nil) end
		slideW = nil
		if W.Look then W.Look.Settle(Window.Parts()) end
		Hw.ApplyScale()
		-- (Snapped beside the Auction House: the dock lets it go first (its restore() places it at home), so it never
		-- counts as snapped while it stands there. The look below snaps it again where it fits.)
		local D = ns.Dock
		if Window.Snapped() and Hw.neighbor and D.Unsnap then pcall(D.Unsnap, Hw.neighbor) else Place() end
	end
	if not Window.Shown() then return end
	if S.recipe and List.ShowInList then List.ShowInList(S.recipe) end
	stuckTo = nil
	Hw.told = nil
	Window.Render()
	if turned then
		-- (The room and the dock beside the Auction House learn the new width. The room only if the draw didn't tell it
		-- (Hw.Resized): the same width at another scale, or left to the dock.)
		if not Hw.told then Hw.Moved() end
		if ns.Dock and ns.Dock.Look then pcall(ns.Dock.Look, "ah") end
	end
end
Window.PreviewSwitched = PreviewSwitched

-- Only the sizes and places again (a drag of the edge or the window, the craft bar growing).
function Window.Relayout()
	if Window.Shown() then Render() end
end

-- (While a tour shows the sample profession, every draw here is of it: Modules/TourSample.lua.)
local function Scoped(fn) return ns.Sim and ns.Sim.Scoped(fn) or fn end

Render = Scoped(function()
	-- (What the menu's entries and parts said is read anew for each draw: WindowMenu.lua's Drawn.)
	Menu.Fresh()
	-- (A profession just opened with the window rolled up or on another tab: its first recipe is
	-- picked all the same, as the game does, so the craft bar has one.)
	if S.mode == "win" and not S.recipe then List.Count() end
	local tabsH = PaintTabs()
	-- (The Blizzard Layout lays the window out itself while it is on and the window isn't rolled
	-- up: WindowLayout.lua. Off, or rolled up, it puts its places back and this goes on.)
	-- (Card Look the same way, Modules/Look.lua: off, its places are back before the Blizzard Layout looks.)
	if W.Look then W.Look.Settle(Window.Parts()) end
	if W.Lay and W.Lay.Shape(Window.Parts()) then return end
	if W.Look and W.Look.Shape(Window.Parts()) then return end
	PaintHead()
	local other = Other()
	local mode = Mode()
	local rolled = mode == "rolled"
	local open = S.mode == "win"
	local recipes = not other and W.tab == "recipes"
	skillBack:SetWidth(W.col)
	DrawDetails(detailsButton, mode == "expanded")
	detailsButton:SetShown(not rolled and State.HasDetails(W.tab, other))
	DrawRoll(rollButton, rolled)
	-- (Blizzard Style without Daylight UI: the title bar, tabs and buttons, WindowBlizzard.lua.)
	if W.Blz then W.Blz.Paint(rolled, mode == "expanded") end
	-- (Nothing to roll up to, someone's linked recipes or no profession open: no Roll Up button.
	-- Details then sits where it would have. Rolled up by itself there: the button stays, to unroll.)
	local canRoll = rolled or List.CanRoll()
	rollButton:SetShown(canRoll)
	detailsButton:ClearAllPoints()
	detailsButton:SetPoint("RIGHT", canRoll and rollButton or (win.swapButton or closeButton), "LEFT", -6, 0)
	win.grip:SetShown(not rolled)

	local foot = List.PaintCraftBar()
	-- (Rolled up by itself with no craft bar: the header's height alone.)
	Size(mode, (rolled or foot > 0) and foot or State.FOOT)
	tabRow:SetShown(not rolled and tabsH > 0)
	tabRow:SetHeight(math.max(1, tabsH))
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", col, "TOPLEFT", 0, rolled and 0 or -tabsH)
	body:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
	side:SetShown(not rolled and (mode == "expanded" or slideW ~= nil))

	-- Rolled up: the header and the craft bar, nothing else.
	local list = W.list
	if rolled then
		W.search:Hide()
		W.learn:Hide()
		for _, b in ipairs(W.filters) do b:Hide() end
		list:Hide()
		pageSearch:Hide()
		pageDoc.scroll:Hide()
		altDoc.scroll:Hide()
		altDoc.search:Hide()
		List.PaintSummary(false)
		return
	end

	local summary = List.PaintSummary(recipes and open)
	local craftBar = W.craftBar
	-- What the page ends at: the summary line, else the craft bar, else the column's foot.
	local below, belowPoint, gap = body, "BOTTOMLEFT", 8
	if summary > 0 then
		W.summary:ClearAllPoints()
		if foot > 0 then
			W.summary:SetPoint("BOTTOMLEFT", craftBar, "TOPLEFT", 0, 0)
			W.summary:SetPoint("BOTTOMRIGHT", craftBar, "TOPRIGHT", 0, 0)
		else
			W.summary:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 8)
			W.summary:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 8)
		end
		below, belowPoint, gap = W.summary, "TOPLEFT", 0
	elseif foot > 0 then
		below, belowPoint, gap = craftBar, "TOPLEFT", 0
	end

	W.search:SetShown(recipes)
	for _, b in ipairs(W.filters) do
		b:SetShown(recipes)
		b.Paint()
	end
	list:SetShown(recipes)
	pageSearch:SetShown(not other and W.tab == "missing")
	-- The To Learn switch, right of the view's search box (the Recipes list's or To Learn's): the box
	-- ends where it starts. Only on your own profession's open window, as the list's search.
	local learnOn = open and not other and (recipes or W.tab == "missing") and State.MissingOn()
	W.learn:SetShown(learnOn)
	W.learn.Paint()
	local box = W.tab == "missing" and pageSearch or W.search
	-- (On the body, level with the box's middle (the box: 8 down, 24 high; the switch 20): never on the
	-- box itself, which is anchored to it.)
	W.learn:ClearAllPoints()
	W.learn:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(PAD - 2), -10)

	for _, b in ipairs({ W.search, pageSearch }) do
		b:SetPoint("RIGHT", body, "RIGHT", -(PAD - 2), 0)
	end
	if learnOn then box:SetPoint("RIGHT", W.learn, "LEFT", -4, 0) end
	pageDoc.scroll:SetShown(not other and not recipes)
	altDoc.scroll:SetShown(other)
	altDoc.search:SetShown(W.alt ~= nil)

	-- The detail column, for the tab's pick.
	if mode == "expanded" or slideW then Draw(detail, DetailPage) end

	if other then
		-- (A gathering profession's page has no search above it.)
		local scroll = altDoc.scroll
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, W.alt and -List.UnderSearch(altDoc.search) or -4)
		scroll:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		scroll:SetPoint("BOTTOM", below, belowPoint == "TOPLEFT" and "TOP" or "BOTTOM", 0, gap)
		Draw(altDoc, W.alt and Menu.AltPage or (W.gather == W.CAMP and Menu.CampPage) or Menu.PartPage(W.gather) or Menu.GatherPage)
		return
	end
	if recipes then
		list:ClearAllPoints()
		list:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -List.Top())
		list:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		list:SetPoint("BOTTOM", below, belowPoint == "TOPLEFT" and "TOP" or "BOTTOM", 0, gap)
		if not open then
			list:Hide()
			W.search:Hide()
			W.learn:Hide()
			for _, b in ipairs(W.filters) do b:Hide() end
			pageDoc.scroll:Show()
			pageDoc.scroll:ClearAllPoints()
			pageDoc.scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -4)
			pageDoc.scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 8)
			Draw(pageDoc, NoSession)
			return
		end
		List.Paint()
		return
	end
	local scroll = pageDoc.scroll
	scroll:ClearAllPoints()
	scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, W.tab == "missing" and -List.UnderSearch(pageSearch) or -4)
	scroll:SetPoint("RIGHT", body, "RIGHT", 0, 0)
	scroll:SetPoint("BOTTOM", below, belowPoint == "TOPLEFT" and "TOP" or "BOTTOM", 0, gap)
	if not open then
		Draw(pageDoc, NoSession)
	elseif W.tab == "queue" then
		Draw(pageDoc, Pages.Queue, pageCtx)
	elseif ns.ExtraTabs and ns.ExtraTabs[W.tab] then
		-- (A plugin's tab: its own page, drawn on our doc. API.lua.)
		Draw(pageDoc, ns.ExtraTabs[W.tab].draw, pageCtx)
	else
		pageCtx.filter = pageSearch.filter or ""
		-- (With the details open a missing recipe's sources show there, and the list stays whole.)
		if mode == "expanded" then
			pageCtx.detailSpell = missingPick
			pageCtx.detail = function(e)
				missingPick = e.spell
				detail:Top()
				Window.Render()
			end
		else
			pageCtx.detail, pageCtx.detailSpell = nil, nil
		end
		Draw(pageDoc, Pages.Missing, pageCtx)
	end
end)

-- The window's parts for the Blizzard Layout (WindowLayout.lua), which lays the same frames out
-- its own way: one table, made once the window is built (its frames never change after).
local parts
function Window.Parts()
	if parts or not win then return parts end
	parts = { win = win, header = header, col = col, tabRow = tabRow, body = body, side = side, detail = detail,
		pageDoc = pageDoc, pageSearch = pageSearch, altDoc = altDoc, pageCtx = pageCtx,
		Draw = Draw, NoSession = NoSession, Size = Size, Height = Height, DrawRoll = DrawRoll, PaintHead = PaintHead,
		GetPick = function() return missingPick end, SetPick = function(spell) missingPick = spell end }
	return parts
end

-- ---------------------------------------------------------------------------------------------
-- States
-- ---------------------------------------------------------------------------------------------

-- The details open or closed on the tab that's up (remembered for that tab), sliding. (Not in the
-- Blizzard Layout: its details are always open, and a slide would size the window.)
function Window.SetDetails(open)
	if not win or not State.HasDetails(W.tab, Other()) then return end
	if W.Lay and W.Lay.Active() then return end
	if W.Look and W.Look.On() then return end   -- (nor in Card Look, for the same reasons)
	local db = DB()
	if State.DetailsOpen(db, W.tab, Other(), ns.Get("detailsDefault") == true) == (open and true or false) then return end
	State.SetDetails(db, W.tab, open)
	if not Window.Shown() or W.Rolled() then return end
	if open then
		-- (Opening: drawn first, then uncovered.)
		slideW = win:GetWidth()
		Window.Render()
		if not Slide(true) then Window.Render() end
	else
		if not Slide(false) then Window.Render() end
	end
end

function Window.ToggleDetails()
	if W.Rolled() then
		Window.SetRolled(false)
		return
	end
	Window.SetDetails(Mode() ~= "expanded")
end

-- The window drawn again, just rolled up or unrolled.
function Hw.Refold()
	Menu.Close()
	if slider then slider:SetScript("OnUpdate", nil) end
	slideW = nil
	Window.Render()
end

function Window.SetRolled(rolled)
	local db = DB()
	-- (Rolled up by itself counts as rolled up: unrolled by hand, it stays unrolled.)
	if (db.rolled == true or Hw.auto ~= nil) == (rolled and true or false) then return end
	Hw.EndAuto()
	State.SetRolled(db, rolled)
	Hw.Refold()
end

-- The room beside the Auction House, looked at once it is on screen: no side has Card Look's width and the window is over
-- the Auction House, so it rolls up by itself, on any page. Not with something in hand (a drag, a tour).
function Hw.LookForRoom()
	if not Hw.armed then return end
	if InCombatLockdown() or not Hw.Shown() or not Hw.Cards() or W.Rolled() or Window.tourRaised or win.dragging
		or (win.grip and win.grip.grab) then
		Hw.armed = nil
		return
	end
	local D = ns.Dock
	if not D then return end
	-- (The dock finds the Auction House's window in its own look; this one may come before it.)
	if D.Run then pcall(D.Run, "ah") end
	local fits, box = Hw.Fits(State.LOOK_W)
	if fits ~= false then return end
	local at = D.RectOf(win)
	if at and D.Hits and not D.Hits(at, box) then return end
	Hw.armed, Hw.auto = nil, true
	Hw.Refold()
end

-- AUCTION_HOUSE_SHOW and AUCTION_HOUSE_CLOSED: the events the game's own window opens and closes on (Forever's Blizzard_Game
-- EventImplementation.lua, HandleAuctionHouseShow and HandleAuctionHouseClosed), and Daylight UI's (DaylightUI_AuctionHouse
-- AH.lua). Its close button ends in the second one too (AuctionHouseFrameMixin:OnHide, C_AuctionHouse.CloseAuctionHouse).
local house = CreateFrame("Frame")
house:RegisterEvent("AUCTION_HOUSE_SHOW")
house:RegisterEvent("AUCTION_HOUSE_CLOSED")
house:SetScript("OnEvent", function(_, event)
	if event == "AUCTION_HOUSE_SHOW" then
		-- (Sent again while it is open: nothing new, and the player may have unrolled the window since.)
		if Hw.house then return end
		Hw.house = true
		-- (Only a window open now: one opened at the Auction House stays as it was opened.)
		if not (win and Hw.Shown() and Hw.Cards()) or W.Rolled() then return end
		local visit = {}
		Hw.armed = visit
		local function Look() if Hw.armed == visit then Hw.LookForRoom() end end
		-- (A frame later the game's window is up. With Daylight UI only the later look counts: its windows slide aside for each
		-- other first, 0.2 s, as GloweyLib's Dock waits for too.)
		if ns.standalone then C_Timer.After(0, Look) end
		C_Timer.After(0.35, function()
			Look()
			if Hw.armed == visit then Hw.armed = nil end
		end)
		return
	end
	Hw.house, Hw.armed = nil, nil
	if Hw.auto == true then
		Hw.EndAuto()
		if Window.Shown() then Hw.Refold() end
	end
end)

-- The Window Height setting, from a drag of the bottom edge (the options slider writes it itself).
function Window.SetHeight(h)
	h = State.ClampHeight(h)
	local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)
	-- (DaylightUI:Set(scope, path, value), as Swap.lua and RecipesGuide.lua set "window".)
	if type(DUI) == "table" and type(DUI.Set) == "function" then pcall(DUI.Set, DUI, ADDON, "winHeight", h) end
	Window.Relayout()
end

-- Window Placement (Core.lua's winPlace): "snap" (the default) stands it beside the Auction House
-- while that is open (GloweyLib's Dock); "float" leaves it where the player put it, out of Daylight
-- UI's window room too (the owner's decisions D5, D6: the shop strips and the Docked Pane stay
-- docked either way).
function Window.Floating() return ns.Get("winPlace") == "float" end

-- Standing beside the Auction House now, put there by the dock (not dragged since): its spot now is
-- not its home (Dock MINOR 3's NeighborSnapped; an older Dock: never).
local function Snapped()
	local D = ns.Dock
	if not (win and D and type(D.NeighborSnapped) == "function") then return false end
	local ok, yes = pcall(D.NeighborSnapped, "ah", win)
	return ok and yes == true
end
Window.Snapped = Snapped

-- Window Placement changed: applied at once, the Auction House open or not (a snapped window goes
-- home with Floating; Snap docks it again), and the room asked again.
function Window.PlacementChanged()
	if not win then return end
	local D = ns.Dock
	if D and D.Run then pcall(D.Run, "ah", true) end
	Hw.Moved()
end

-- A right-click on the header, or Window Position's Reset: the default place and height again. With
-- the window not made yet, only the saved spot and height go (its first opening uses the default).
-- Snapped beside the Auction House, it stays there and goes to the default spot when that closes
-- (the dock's restore). W3
function Window.ResetPlace()
	Hw.SaveSpot(nil)
	if win and not Snapped() then
		Hw.KeepAuto()
		Place()
		Hw.Moved()
	end
	Window.SetHeight(State.H)
end

local previewWaits = false   -- a New Layout switch waits for a fight's end (said once)
ns.me.On("SettingChanged", function(scope, path)
	-- (Daylight UI's own scale changed: DaylightUI/DB.lua:43.)
	if scope == "general" and path == "scale" then
		if win then Window.Rescale() end
		return
	end
	if scope ~= ADDON then return end
	-- (Card Look's Materials View and Chance View: only Bold draws them, in the same frames and places. No wait for a
	-- fight's end: the window is closed in one, and Render does nothing then.)
	if path == "cardMaterials" or path == "cardChance" then
		if ns.Preview and ns.Preview.Cards() == "bold" then Window.Render() end
		return
	end
	-- (Every setting at once, another profile's: Card Look may have turned with them.)
	if path == nil and win and Hw.Cards() ~= Hw.cards then PreviewSwitched() end
	if path == "winHeight" or path == "detailsDefault" or path == nil then Window.Relayout() end
	-- (The Blizzard Layout on or off: the same window laid out again, no reload. WindowLayout.lua)
	if path == "blizzardLayout" then
		Menu.Close()
		Window.Relayout()
	end
	-- (New Layout (Preview) on or off, WindowPreview.lua: the same. In a fight the new layout waits for
	-- the fight's end (Host.AfterFight, keyed), said once in chat. Nothing else changes: tab, pick, counts,
	-- filters, scroll and the saved spot stay. The docked pane never draws the preview: Preview.On.)
	-- (Card Look and its style the same way, one wait for all three. New Layout written on the way of a Card Look
	-- switch (Preview.quiet) is laid out with that one; a style picked while the look is off changes nothing.)
	if path == "newLayout" or path == "cardLook" or path == "cardStyle" then
		if path ~= "cardStyle" and ns.Preview and ns.Preview.quiet then return end
		if path == "cardStyle" and ns.Get("cardLook") ~= true then return end
		Menu.Close()
		local H = ns.Host
		if H and H.Fighting and H.AfterFight and H.Fighting() then
			if not previewWaits then
				ns.Print(path == "newLayout" and L["New Layout switches once the fight ends."]
					or L["Card Look switches once the fight ends."])
			end
			previewWaits = true
			-- (The layout on screen held for every paint in the fight, not only this one: WindowPreview.lua.)
			if ns.Preview and ns.Preview.Hold then ns.Preview.Hold(path) end
			if path == "newLayout" and ns.Preview and ns.Preview.LayoutOff then ns.Preview.LayoutOff() end
			-- (Keyed: switched on and off again in one fight, one relayout waits.)
			H.AfterFight(function()
				previewWaits = false
				if ns.Preview and ns.Preview.Release then ns.Preview.Release() end
				PreviewSwitched()
			end, "newLayout")
			return
		end
		-- (New Layout turned off by hand: Card Look, which stands on it, goes off with it. WindowPreview.lua)
		if path == "newLayout" and ns.Preview and ns.Preview.LayoutOff then ns.Preview.LayoutOff() end
		PreviewSwitched()
	end
end)

-- The route's step (WindowList's StepSpell, asked on every paint) is read from the route's cache
-- each time: a new solve ends in ns.Changed (RoutePlan.lua), which draws the window again.

-- ---------------------------------------------------------------------------------------------
-- What the rest of the plugin calls
-- ---------------------------------------------------------------------------------------------

local closing = 0       -- counts closings: one put off a frame is dropped if a session started
local Ensure, TourSession   -- (below)

function Window.Dirty()
	List.Dirty()
	ns.Changed()
end

function Window.SetTab(key)
	-- (Another name for a view: "learn", the To Learn view's. State.ALIASES)
	key = State.ALIASES[key] or key
	-- (Show Missing Tab off: no To Learn view to go to, nor its tour to offer.)
	if key == "missing" and not State.MissingOn() then key = "recipes" end
	if W.tab == key and want == key and not Other() then return end
	want = key
	W.alt, W.gather = nil, nil
	pageCtx.pinSpell = nil
	if win then DB().tab = key end
	if pageDoc then pageDoc:Top() end
	Window.Render()
	-- (A tab's own short tour, the first time it opens: RecipesGuide.lua. Not the sample's tabs.)
	if ns.Guide and not (ns.Sim and ns.Sim.On()) then ns.Guide.Offer("tab-" .. key) end
end
Window.SetTab = Scoped(Window.SetTab)

-- Your open profession's link (C_TradeSkillUI.GetTradeSkillListLink, as the game's own link
-- button) into the open chat box. Only for your own profession: not a linked one, not an alt's.
function Window.LinkOpen()
	if not W.Own() then return false end
	local ok, link = pcall(C_TradeSkillUI.GetTradeSkillListLink)
	if not ok or not link then return false end
	return ns.InsertLink(link)
end

-- "Link to Chat" on a profession in the menu (or a Shift-click on it): linked at once when it's
-- the open one, else opened and linked as soon as it's open (the game only links the open trade
-- skill).
function Window.LinkProfession(line, game)
	if S.mode == "win" and S.line == line and W.Own() then
		Window.LinkOpen()
		return
	end
	-- (The game links only the open trade skill, and a secondary one opens only from its spell under
	-- a click of the player's: a Shift-click on its row in the menu casts it and links it. Asked
	-- from here, it would open by line: another one. It says so instead.)
	if not Window.OpensByLine(line, game) then
		local p = Window.Prof(line, game)
		ns.Print(L["Open %s first, then link it."]:format(p.name))
		return
	end
	Window.OpenProfession(line, game)
	Window.LinkOnceOpen(line)
end

-- Links your profession once the game has it open (asked for a moment ago: by OpenProfession, or
-- by its spell from the menu's row).
function Window.LinkOnceOpen(line)
	local tries = 0
	local function wait()
		tries = tries + 1
		if S.mode == "win" and S.line == line and not Linked() then
			Window.LinkOpen()
		elseif tries < 20 then
			C_Timer.After(0.1, wait)
		end
	end
	C_Timer.After(0.1, wait)
end

Window.MyProfessions = W.MyProfessions
function Window.Unlearn(p) Menu.Unlearn(p) end

-- What the tours light (RecipesGuide.lua): the window, the professions menu's button (`side`: the
-- name it gave the old sidebar; `menu` is the same), the tabs, the recipe list, the craft bar, the
-- page under the tabs, the swap button beside the X, and the new parts: Details, Roll Up, the
-- summary line.
function Window.TourParts()
	local tabs = {}
	-- (The Blizzard Layout: its own tabs under the window, its side tabs for the professions and its
	-- portrait for the menu. WindowLayout.lua)
	local lay = W.Lay and W.Lay.Active()
	-- (Card Look: its own tabs, and its right column for the details. Modules/Look.lua)
	local look = not lay and W.Look and W.Look.On()
	local byKey = lay and W.Lay.TabOf() or look and W.Look.TabOf() or tabOf
	for _, b in ipairs(lay and W.Lay.Tabs() or look and W.Look.Tabs() or tabButtons) do
		if b:IsVisible() then tabs[#tabs + 1] = b end
	end
	local bar = (not W.named and W.chipBar and W.chipBar:IsShown()) and W.chipBar or nameButton
	if lay then bar = W.Lay.Bar() or bar end
	return { win = win, side = bar, menu = bar, tabs = tabs, tabOf = byKey, list = W.list,
		craft = W.craftBar, body = body, search = W.search, swap = win and win.swapButton, tab = W.tab, learn = W.learn,

		details = detailsButton, roll = rollButton, summary = W.summary,
		detail = (lay or look) and side or nil, link = lay and W.Lay.Link() or nil,
		-- (The Route tab and its page, for the route's tour: RecipesGuide.lua.)
		routeTab = byKey.route, routePage = pageDoc and pageDoc.scroll }
end
Window.TourParts = Scoped(Window.TourParts)

-- Opens the window for a tour, on a sample profession (Modules/TourSample.lua), the same for every player: whatever is
-- known, open or saved, there is something in it to show. Until the tour ends (Window.TourDone) the window sits above
-- DaylightUI's options (Retake Tour is clicked there), unrolled, on its Recipes tab whenever it shows.
-- Nothing of the player's is written: the tour's tab, pages and picks go to the sample's own settings in memory, and what
-- only this file keeps (below) is put back at the end.
-- Another profession window in use (the game's, the Docked Pane), or ours not up: it closes with the tour.
local tourBefore        -- what the player had as the tour began (TourDone)
local docs = function() return { detail = detail, page = pageDoc, alt = altDoc } end
function Window.ShowForTour()
	-- (Rolled up by itself at the Auction House: asked for here, so it stays unrolled.)
	Hw.EndAuto()
	if not Window.tourRaised then
		local up = Hw.Shown()
		if not up and Window.Blocked() then return end
		Ensure()
		tourBefore = { want = want, alt = W.alt, gather = W.gather, missing = missingPick, pin = pageCtx.pinSpell, up = up, at = {},
			altFilter = Menu.altFilter, search = W.search:GetText(), page = pageSearch:GetText(),
			filter = pageSearch.filter, altSearch = altDoc.search:GetText() }
		for key, d in pairs(docs()) do tourBefore.at[key] = d.scroll:GetVerticalScroll() or 0 end
		if ns.Sim and ns.Sim.Start("win") then
			tourBefore.boxes = Craft.TourBoxes()
			for _, box in ipairs({ W.search, pageSearch, altDoc.search }) do box:SetText("") end
			Menu.altFilter, pageSearch.filter = "", nil
			missingPick, pageCtx.pinSpell = ns.Sim.Do(ns.Sim.ToLearn), nil
			-- (A secure button left over a control goes too.)
			Menu.Close()
			Menu.HideCaster()
			if ns.SecureOver then ns.SecureOver.Hide() end
			ns.Sim.Shield(win)
		end
	end
	Window.tourRaised = true
	if Window.Shown() then Window.TourRaise() end
	if not Hw.Shown() and not Window.Blocked() then Hw.Open() end
end

function Window.TourRaise()
	if not win then return end
	win:SetFrameStrata("FULLSCREEN")
	want, W.alt, W.gather = "recipes", nil, nil
	Window.Render()
end

function Window.TourDone()
	local was = tourBefore
	tourBefore = nil
	Window.tourRaised = nil
	if win and was then
		want, W.alt, W.gather, missingPick, pageCtx.pinSpell = was.want, was.alt, was.gather, was.missing, was.pin
		if was.boxes then
			-- (Before the sample goes: a box's change is not taken for a search of the player's meanwhile.)
			was.boxes()
			W.search:SetText(was.search or "")
			pageSearch:SetText(was.page or "")
			altDoc.search:SetText(was.altSearch or "")
			Menu.altFilter, pageSearch.filter = was.altFilter, was.filter
		end
	end
	if ns.Sim then ns.Sim.Stop() end
	if not win then return end
	win:SetFrameStrata("MEDIUM")
	Window.Render()
	if not was then return end
	for key, d in pairs(docs()) do d.scroll:SetVerticalScroll(math.min(was.at[key], d.scroll:GetVerticalScrollRange() or 0)) end
	-- (A profession opened meanwhile keeps the window up; one closed takes it along, as without a tour.)
	if S.mode ~= "win" and (was.ended or not was.up) and Hw.Shown() then Hw.Close() end
end

-- A trade skill of the player's opened (started) or closed while a tour shows the sample: true when that is all of it.
function TourSession(started)
	if not (tourBefore and ns.Sim and ns.Sim.Mode() == "win") then return false end
	closing = closing + 1
	tourBefore.ended = not started
	if not started then return true end
	S.mode = "win"
	if ns.Where then ns.Where.ForgetKnown() end
	ns.ReadProfession()
	tourBefore.alt, tourBefore.gather = nil, nil
	if S.line and not Linked() then
		local last = Window.Last()
		if last then last.line, last.gather = S.line, nil end
		if not S.recipe then
			S.recipe = Window.LastRecipe(S.line)
			S.recipeRestored = S.recipe ~= nil or nil
		end
	end
	List.Reset(S.recipe)
	ns.Changed()
	return true
end

-- The recipe last picked in each of this character's professions (Store's character table,
-- lastRecipe[line]): the professions menu, a /reload or a relog opens a profession on it again.
-- Not for someone else's recipes (a link). The list checks it is still known (WindowList.lua).
function Window.LastRecipe(line)
	local c = line and ns.Store and ns.Store.Char()
	local t = c and c.lastRecipe
	local spell = type(t) == "table" and t[line] or nil
	return type(spell) == "number" and spell or nil
end

function Window.KeepRecipe()
	if Linked() or not S.line or type(S.recipe) ~= "number" then return end
	local c = ns.Store and ns.Store.Char()
	if not c then return end
	if type(c.lastRecipe) ~= "table" then c.lastRecipe = {} end
	c.lastRecipe[S.line] = S.recipe
end

function Window.Select(spell)
	if type(spell) ~= "number" then return end
	S.recipeRestored = nil
	if S.recipe ~= spell then
		S.recipe = spell
		Window.RecipeChanged()
	end
	Window.KeepRecipe()
	List.ShowInList(spell)
	ns.Changed()
end

-- Another recipe picked: its page from the top.
function Window.RecipeChanged()
	if detail then detail:Top() end
end

-- What the page now drawn is waiting on (an item's data).
function Window.Waiting(itemID)
	if not Window.Shown() then return false end
	-- (altDoc: Camping's, the gathering professions' and an alt's pages.)
	return (detail and detail:Waiting(itemID)) or (pageDoc and pageDoc:Waiting(itemID)) or (altDoc and altDoc:Waiting(itemID)) or false
end

-- Whether a page showing prices or your materials is up.
function Window.ShowingPlan()
	return Window.Shown() and not Other() and W.tab ~= "missing"
end

function Window.ShowingMissing()
	return Window.Shown() and not Other() and W.tab == "missing"
end

-- Whether this tab's page is on show now (API.Showing): the window open, not rolled up (no page
-- then), not an alt's or a gathering page, and the tab the one shown.
function Window.Showing(key)
	return Window.Shown() and not Other() and not W.Rolled() and W.tab == key
end

-- A craft of ours started, moved on or ended (Craft.lua); afterFight: a fight just ended, and a
-- secure Stop left where it was through it goes where it belongs now, or away.
function Window.CraftChanged(afterFight)
	if not Window.Shown() then
		List.SyncStop(false)
		return
	end
	-- (The bar comes and goes with a run on every tab, and changes the window's size rolled up.)
	Render()
	if Pad.On() then Pad.Settle() end
	-- (A finished craft changes the counts in the list.)
	if not afterFight and not Craft.Making() then Window.Dirty() end
end

-- The cooldowns were read again (Cooldowns.lua): the header's dot, and the menu while it's open.
function Window.PaintCooldowns()
	if not Window.Shown() then return end
	headDot:SetShown(W.named == true and Menu.CooldownReady())
	W.Chips.PaintReady()
	if W.Lay then W.Lay.PaintReady() end
	if Menu.Shown() then Menu.Paint() end
end
Window.PaintCooldowns = Scoped(Window.PaintCooldowns)


-- The page /recipes opens on next: this character's own (an account-wide one sent each alt to a
-- profession it doesn't have, and the window fell back to Cooking or Fishing). line: the data's
-- skill line of the crafting profession last open; gather: the game's line of a gathering page.
local function Last()
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if not c then return nil end
	if c.last == nil then
		c.last = {}
		-- (Once: the account-wide one, if this character has it.)
		local old = DaylightRecipesDB and DaylightRecipesDB.lastLine
		for _, p in ipairs(old and W.MyProfessions() or {}) do
			if p.line == old then c.last.line = old end
		end
	end
	return c.last
end
Window.Last = Last

-- Recipes stays closed in a fight (owner, 2026-12-21). True when the window can't open now: in a fight,
-- and not up. Says so in chat, once a second at most (one press can ask twice), and changes nothing.
local blockedAt
function Window.Blocked()
	if not InCombatLockdown() or Hw.Shown() then return false end
	local now = GetTime()
	if not blockedAt or now - blockedAt >= 1 then
		blockedAt = now
		ns.Print(L["Blocked in combat."])
	end
	return true
end

-- A fight starts (Take.lua, in PLAYER_REGEN_DISABLED): the window closes at once, whatever page it is on.
-- (A plain Hide: Hw.Close fades out first, so its OnHide would come after the lockdown. Host.lua's OnHide
-- hook handles one hidden this way.)
function Window.FightStarts()
	if not (win and win:IsShown()) then return end
	-- (Already fading out from a close: gone at once too, with nothing to say.)
	local up = Hw.Shown()
	win:Hide()
	if up then ns.Print(L["Closed. Combat started."]) end
end

-- A trade skill opened that belongs in our window (Take.lua). The window opens by itself, in the
-- state it was left: compact, expanded or rolled up, on the tab last open.
-- again: a session the game's window showed through a fight, taken over at its end (Take.lua): a
-- page left up here (a profession's, an alt's) stays. (It was dropped for the recipes: W11.)
function Window.SessionStarted(again)
	-- (A tour is showing the sample: the player's own profession is read and kept, as below, and is what shows once the
	-- tour ends. The window stays on the tour's page.)
	if TourSession(true) then return end
	local keep = again == true and S.mode == "win" and Other()
	local before = S.line
	local first = not win
	if first then
		local saved = DB().tab
		if type(saved) == "string" and Window.TabWord(saved) then want = saved end
		Build()
	end
	closing = closing + 1
	if not keep then W.alt, W.gather = nil, nil end
	S.mode = "win"
	if ns.Where then ns.Where.ForgetKnown() end
	ns.ReadProfession()
	-- (Someone's linked recipes have no bar to roll up to: the window opens for them, off the Auction House's side.)
	if Linked() then Hw.EndAuto() end
	-- (Kept only when the trade skill is still the one from before the fight: another one opened
	-- in it shows its recipes, not the page left from before.)
	if keep and S.line ~= before then
		keep = false
		W.alt, W.gather = nil, nil
	end
	-- (The one /recipes opens next time, away from a crafting station.)
	if S.line and not Linked() and not keep then
		local last = Last()
		if last then last.line, last.gather = S.line, nil end
	end
	-- (Nothing picked: another profession, or the first open since logging in. The recipe last
	-- picked in it comes back.)
	if not S.recipe and S.line and not Linked() then
		S.recipe = Window.LastRecipe(S.line)
		S.recipeRestored = S.recipe ~= nil or nil
	end
	-- (The list opens at its top, or where the recipe last picked here shows.)
	List.Reset(S.recipe)
	-- (Hw.Shown: one still fading out after a close opens again, in the state it was left.)
	if not Hw.Shown() then Hw.Open() end
	ns.Changed()
end

-- The trade skill closed (or moved to the game's window): our window closes with it.
-- (A frame later: another profession picked in the menu closes the trade skill and opens the next
-- one at once, and the window stays up through it.)
function Window.SessionEnded()
	if S.mode == "win" then S.mode = nil end
	if TourSession(false) then return end
	if not (win and win:IsShown()) then return end
	closing = closing + 1
	local serial = closing
	C_Timer.After(0, function()
		if serial ~= closing or S.mode == "win" then return end
		if win:IsShown() then Hw.Close() end
	end)
end

-- The list's counts follow your bags (the game updates the trade skill on every bag change), and
-- a recipe learned joins it. (The game sends these in bursts: drawn once a burst, ns.ChangedSoon.)
local listEvents = CreateFrame("Frame")
listEvents:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
listEvents:RegisterEvent("NEW_RECIPE_LEARNED")
listEvents:SetScript("OnEvent", function()
	if S.mode == "win" and Window.Shown() then
		List.Dirty()
		ns.ChangedSoon()
	end
end)

function Ensure()
	if win then return end
	local saved = DB().tab
	if type(saved) == "string" and Window.TabWord(saved) then want = saved end
	Build()
end

-- Opening a profession of yours, one way for every button that does it (the route's All
-- Professions rows, Camping's Open buttons, a gathering page's Open button, the swap button, Link
-- to Chat). By skill line (C_TradeSkillUI.OpenTradeSkill) the game opens only the two primary
-- professions: asked for Cooking (185) or First Aid (129) it opened another trade skill, Fishing
-- (reported 2026-12-08; the menu has cast the spell since 3.0.1). A secondary one opens by its own
-- spell (W.MyProfessions' p.spell: the game's own profession tabs read and cast it), cast through
-- a secure button under the player's click: a page's button or row carries Window.OpenAttrs as
-- its secure action (SecureOver.lua, as Disenchant's; a controller's A the same through the
-- window's padKeys), the menu's rows Menu.PlaceCaster, the Professions key Key.lua's button
-- (Window.KeySpell). Out of a fight only: attributes can't change in one.

-- Your profession of a skill line (the data's or the game's): W.MyProfessions' entry, or nil.
function Window.Prof(line, game)
	if not (line or game) then return nil end
	for _, p in ipairs(W.MyProfessions()) do
		if (line and (p.line == line or p.game == line)) or (game and p.game == game) then return p end
	end
	return nil
end

-- The secure action that opens your profession of `line` ({ type = "spell", spell }), or nil: in a
-- fight, when it is the one open now (casting it again would close it), or with no spell to cast.
function Window.OpenAttrs(line, game)
	if InCombatLockdown() then return nil end
	local p = Window.Prof(line, game)
	if not (p and type(p.spell) == "number") then return nil end
	if S.mode == "win" and S.line == p.line and not Linked() and not Other() then return nil end
	return { type = "spell", spell = p.spell }
end

-- The game's window is on its professions book, up or not (Take.BookOn): nothing is asked for by its
-- skill line then. The game would hide that page inside our call, and the page's OnHide, run as our
-- code, taints the action bars.
local function BookOn()
	return ns.Take ~= nil and ns.Take.BookOn ~= nil and ns.Take.BookOn()
end

-- Whether to ask the game for this one by its skill line: a primary one only, and not with the book on
-- (its spell is cast instead, as a secondary one's). True for one we can't place (LinkProfession reads
-- the entry otherwise): OpenProfession and the swap button look at the book themselves for it.
function Window.OpensByLine(line, game)
	local p = Window.Prof(line, game)
	return p == nil or (p.primary == true and not BookOn())
end

-- The secure button that casts a profession's spell, put over the control under the mouse now (the
-- one a plain click just reached): a side tab, chip or menu row (Menu.CastUnder), or a page's button
-- or row standing in for one (SecureOver, its padSecure). True when one is placed. (GetMouseFoci:
-- InputDocumentation, Forever.)
local function CastUnderMouse(from)
	if type(from) == "table" and from.cast and Menu.CastUnder and Menu.CastUnder(from) then return true end
	local foci = type(GetMouseFoci) == "function" and GetMouseFoci() or nil
	if type(foci) ~= "table" then return false end
	for _, f in ipairs(foci) do
		if type(f) == "table" then
			if f.cast and Menu.CastUnder and Menu.CastUnder(f) then return true end
			if type(f.padSecure) == "function" and ns.SecureOver and f.IsVisible and f:IsVisible() then
				local ok, a = pcall(f.padSecure)
				if ok and type(a) == "table" and ns.SecureOver.Place(f, a) then return true end
			end
		end
	end
	return false
end

-- Opens one of your professions from a plain click: what's left when no secure button took the
-- click (a cooldown tile, a menu's pick). line: the data's skill line; game: the
-- game's own for it. A primary one by its line; a secondary one never by line (it opened another
-- trade skill): its page shows, with its Open button (a secure one). In a fight nothing opens
-- (Window.Blocked).
function Window.OpenProfession(line, game, from)
	if not line then return end
	if Window.Blocked() then return end
	game = game or line
	if S.mode == "win" and S.line == line and not Linked() then
		if Other() then
			W.alt, W.gather = nil, nil
			Window.Render()
		end
		return
	end
	if not Window.OpensByLine(line, game) then
		local p = Window.Prof(line, game)
		-- (Out of a fight the press was meant for the secure button that casts its spell, which was
		-- not over the control then: it goes over it now, so the next press opens the recipes. The
		-- press itself still shows its page, with its Open button, never nothing: W11, the owner's
		-- Cooking and First Aid, 2026-12-09.)
		if not InCombatLockdown() then CastUnderMouse(from) end
		W.alt, W.gather = nil, nil
		-- (In a fight the game opens it from no click of ours: its page, with its Open button, which
		-- opens it with a press once the fight ends: SecureOver and the menu's caster come back
		-- under the mouse then.)
		if InCombatLockdown() then ns.Print(L["%s opens with a click once the fight ends."]:format(p.name)) end
		Window.ShowGather(p.game)
		return
	end
	W.alt, W.gather = nil, nil
	local ok, opened = false, nil
	if not BookOn() then ok, opened = pcall(C_TradeSkillUI.OpenTradeSkill, game) end
	if not ok or opened == false then
		-- (Its page says how to open it instead, with its skill and rank.)
		ns.Print(L["The game didn't open that profession."])
		Window.ShowGather(game)
	end
end

-- Opens one of your recipes (a cooldown tile's press): its profession first when another is
-- open, then the recipe on the Recipes tab.
function Window.OpenRecipe(line, spell)
	if not (line and type(spell) == "number") then return end
	-- (Nor waited for below: the pick would come up by itself after the fight.)
	if Window.Blocked() then return end
	local function Pick()
		Window.SetTab("recipes")
		Window.Select(spell)
	end
	if S.mode == "win" and S.line == line and not Linked() then
		Pick()
		return
	end
	local game
	for _, p in ipairs(W.MyProfessions()) do
		if p.line == line and p.crafts then game = p.game end
	end
	if not game then return end
	Window.OpenProfession(line, game)
	-- (Picked once the game says it's open: it opens a moment after the press.)
	local tries = 0
	local function wait()
		tries = tries + 1
		if S.mode == "win" and S.line == line and not Linked() then
			Pick()
		elseif tries < 20 then
			C_Timer.After(0.1, wait)
		end
	end
	C_Timer.After(0.1, wait)
end

function Window.ShowAlt(guid, line)
	if Window.Blocked() then return end
	W.alt, W.gather = { guid = guid, line = line }, nil
	Ensure()
	if altDoc then altDoc:Top() end
	-- (Its page has no place rolled up: it unrolls.)
	Hw.EndAuto()
	State.SetRolled(DB(), false)
	if not Hw.Shown() then Hw.Open() end
	Window.Render()
end
Window.ShowAlt = Scoped(Window.ShowAlt)

-- A gathering profession of yours (by the game's skill line): its page, in place of the tabs.
function Window.ShowGather(game)
	if not game then return end
	if Window.Blocked() then return end
	W.alt, W.gather = nil, game
	local last = Last()
	if last then last.gather = game end
	Ensure()
	if altDoc then altDoc:Top() end
	Hw.EndAuto()
	State.SetRolled(DB(), false)
	if not Hw.Shown() then Hw.Open() end
	Window.Render()
end
Window.ShowGather = Scoped(Window.ShowGather)

-- What /recipes and the Professions key open next: the profession p (W.MyProfessions' entry) last
-- open, else this character's first primary with recipes, then any with recipes (never a
-- secondary one first just by its name); or gather, the game's line of a gathering page last
-- open, while this character still has that profession.
local function NextPage()
	local saved = Last() or {}
	local mine = W.MyProfessions()
	if saved.gather then
		for _, p in ipairs(mine) do
			if p.game == saved.gather and not p.crafts then return nil, p.game end
		end
	end
	for _, p in ipairs(mine) do
		if saved.line and p.line == saved.line then return p end
	end
	for _, p in ipairs(mine) do
		if p.crafts and p.primary then return p end
	end
	for _, p in ipairs(mine) do
		if p.crafts then return p end
	end
	return nil
end

-- The spell the Professions key casts (Key.lua) to open the page /recipes would: the profession's
-- own, as the menu's rows and the game's own profession tabs open it. Nil when the key toggles the
-- window instead: it is up, a trade skill is open, a gathering page is next, or no spell is known.
-- (By skill line the game opens only the primary professions: OpenTradeSkill(129) or (185) does
-- not open First Aid or Cooking (reported in game; the menu casts since 3.0.1), and the key asked by line,
-- so a character whose last page was First Aid or Cooking got another one: Fishing, 2026-12-08.)
function Window.KeySpell()
	if Hw.Shown() then return nil end
	if ns.Take and ((ns.Take.Open and ns.Take.Open()) or ns.Take.OursNow()) then return nil end
	local p, gather = NextPage()
	if gather or not p then return nil end
	return p.spell
end

-- /recipes: the window, on the profession open now, or the one you had open last.
-- noGame: the window alone, without asking the game to open a profession (a tour that starts by
-- itself: the game opens a trade skill only from a click, and blocks it from a timer).
function Window.Toggle(noGame)
	-- (Hw.Shown: one fading out after a close counts as closed, and opens again.)
	if Hw.Shown() then
		Hw.Close()
		return
	end
	if Window.Blocked() then return end
	if ns.Take and ns.Take.OursNow() then
		Ensure()
		Hw.Open()
		return
	end
	local p, gather = NextPage()
	-- (A gathering page last: it again.)
	if gather then
		Window.ShowGather(gather)
		return
	end
	-- Asked by its skill line: only a primary profession opens that way. A secondary one (Cooking,
	-- First Aid) isn't opened by line, and the game opened another trade skill in its place
	-- (Fishing): the window shows instead, its title bar a press away (the Professions key casts
	-- its spell: KeySpell).
	if p and p.primary and not noGame then
		-- (The game's window on its book: the profession's page instead, whose Open button casts its spell.)
		if BookOn() then
			Window.ShowGather(p.game)
			return
		end
		local ok, opened = pcall(C_TradeSkillUI.OpenTradeSkill, p.game)
		if ok and opened ~= false then return end
	end
	-- No profession to open: the window shows anyway, its menu a press away.
	Ensure()
	Hw.Open()
end

function Window.Restyle()
	Menu.Restyle()
	if Window.Shown() then Window.Render() end
end

function Window.Rescale()
	if not win then return end
	-- (A drag under way ends here, at the scale it was made in.)
	if Hw.EndDrag then Hw.EndDrag() end
	local old = win:GetScale()
	local left, top = win:GetLeft(), win:GetTop()
	Hw.ApplyScale()
	local new = win:GetScale()
	if left and top and Snapped() then
		-- (Snapped beside the Auction House: the same spot at the new scale, not saved (it is not its
		-- home: W3), and the dock places it again at the new size.)
		win:ClearAllPoints()
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / new, top * old / new)
		if ns.Dock and ns.Dock.Look then pcall(ns.Dock.Look, "ah") end
	elseif Hw.Cards() then
		-- (Card Look only reads the saved spot, a drag alone writes it: off again, the window is where it was. At the new
		-- scale it may fit beside the Auction House, or no longer: one look.)
		Place()
		if ns.Dock and ns.Dock.Look then pcall(ns.Dock.Look, "ah") end
	elseif left and top and Hw.GetSpot() then
		-- (The same spot on the screen at the new scale.)
		win:ClearAllPoints()
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / new, top * old / new)
		SavePlace()
	else
		Place()
	end
	Window.Relayout()
end

-- A look change: Host sets the scales it keeps again after its OnStyle calls (Host.lua, Restyle),
-- so the window takes a new one here first, keeping its spot on the screen.
if ns.Host and ns.Host.OnStyle then
	ns.Host.OnStyle(function()
		if win and math.abs((win:GetScale() or 1) - Scale()) > 0.001 then Window.Rescale() end
	end)
end

-- The screen got smaller or larger (the UI scale, the game's window): the window fits it again.
local screen = CreateFrame("Frame")
screen:RegisterEvent("UI_SCALE_CHANGED")
screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
screen:SetScript("OnEvent", function()
	-- (A frame later: UIParent takes its new size after the event.)
	C_Timer.After(0, Window.Rescale)
end)
