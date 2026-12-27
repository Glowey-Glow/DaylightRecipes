-- A scrolling page drawn from pooled pieces, top to bottom: lines of text, rows (icon, left and
-- right text, a line under them, a hover wash when they do something), buttons, pickers and bars.
-- The docked pane and the window each draw their pages on one of these; the pages themselves are
-- in Pages.lua. Also the small helpers every page uses (colors, item names, tooltips, percentages).
-- One grid for every page (design\facelift.md, principle 6): type sizes 10 / 12 / 13 / 15 / 18
-- only (Doc.SIZES), edge padding 14, rows 20 (one line) and 34 (two lines), buttons 24 tall.
local ADDON, ns = ...
if not ns.ok then return end
local L, Plural = ns.L, ns.Plural

local API = ns.API
local Calc = ns.Calc

local Doc = {}
ns.Doc = Doc

Doc.SIZES = { tiny = 10, small = 12, body = 13, head = 15, title = 18 }
local fonts = setmetatable({}, { __mode = "k" })   -- font string -> its size name (to follow a font change)

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

function Doc.Color(name)
	if name == "ACCENT" then return API.Accent() end
	local c = API.Colors()[name or "TEXT"] or API.Colors().TEXT
	return c[1], c[2], c[3]
end
local Color = Doc.Color

function Doc.Hex(r, g, b)
	return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

-- The game's skill-up colors (orange, yellow, green, gray): the client's own globals, as its
-- recipe list colors them (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua:1-5:
-- Optimal DIFFICULT_, Medium FAIR_, Easy EASY_DIFFICULTY_COLOR; gray TRIVIAL_DIFFICULTY_COLOR).
-- Without them, their values from the client's GlobalColor table (rows 103, 102, 101, 100, build
-- 1.60.1.71309). (TradeSkillTypeColor, read here before, is Classic's: not in this client.)
Doc.DIFF_GLOBALS = { "DIFFICULT_DIFFICULTY_COLOR", "FAIR_DIFFICULTY_COLOR", "EASY_DIFFICULTY_COLOR",
	"TRIVIAL_DIFFICULTY_COLOR" }
Doc.DIFF_RGB = { { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } }
function Doc.DiffColor(i)
	local c = Doc.DIFF_GLOBALS[i] and rawget(_G, Doc.DIFF_GLOBALS[i])
	if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
	local v = Doc.DIFF_RGB[i]
	if v then return v[1], v[2], v[3] end
	return Color("OFF")
end

-- A font string in the player's font, followed when the font changes.
function Doc.Text(parent, size, justify)
	local fs = API.Text(parent, size, justify)
	fonts[fs] = size
	return fs
end

function Doc.ItemTip(itemID)
	return function(tip) tip:SetItemByID(itemID) end
end

function Doc.SpellTip(spell)
	return function(tip) tip:SetSpellByID(spell) end
end

-- A chance's own color: the bad red at none, the title gold at half, the good green at a sure
-- thing (the skill-up chance's percent and its bar, Pages.Skill).
function Doc.ChanceColor(v)
	v = math.max(0, math.min(1, tonumber(v) or 0))
	local lo, hi, t
	if v < 0.5 then lo, hi, t = "BAD", "TITLE", v * 2 else lo, hi, t = "TITLE", "GOOD", (v - 0.5) * 2 end
	local r1, g1, b1 = Color(lo)
	local r2, g2, b2 = Color(hi)
	return r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t
end

function Doc.Pct(v)
	if v >= 0.995 or v == 0 then return L["%d%%"]:format(v * 100 + 0.5) end
	return L["%.1f%%"]:format(v * 100)
end

function Doc.RecipeName(spell)
	local info = ns.Ask("GetRecipeInfo", spell)
	return type(info) == "table" and info.name or ns.SpellName(spell) or L["Recipe %d"]:format(spell)
end

function Doc.Ago(stamp)
	local s = time() - (stamp or 0)
	if s < 3600 then return L["%d min ago"]:format(math.max(1, math.floor(s / 60))) end
	if s < 86400 then
		local h = math.floor(s / 3600)
		return Plural(h, "%d hour ago", "%d hours ago"):format(h)
	end
	local days = math.floor(s / 86400)
	return Plural(days, "%d day ago", "%d days ago"):format(days)
end

-- The same for a label ("Last Scan 2 Hours Ago"); Doc.Ago is for sentences.
function Doc.AgoLabel(stamp)
	local s = time() - (stamp or 0)
	if s < 3600 then return L["%d Min Ago"]:format(math.max(1, math.floor(s / 60))) end
	if s < 86400 then
		local h = math.floor(s / 3600)
		return Plural(h, "%d Hour Ago", "%d Hours Ago"):format(h)
	end
	local days = math.floor(s / 86400)
	return Plural(days, "%d Day Ago", "%d Days Ago"):format(days)
end

-- A cooldown of an hour or more, in words: "Ready in 2 Hours, 5 Minutes".
function ns.ReadyIn(cd)
	local h, m = math.floor(cd / 3600), math.floor(cd % 3600 / 60)
	return L["Ready in %s, %s"]:format(Plural(h, "%d Hour", "%d Hours"):format(h), Plural(m, "%d Minute", "%d Minutes"):format(m))
end

-- What something asks to learn, said one way everywhere: "Skill 200 (Minimum Level 35)", or
-- "Skill 200" when it asks no character level (level 1 is none).
function Doc.SkillAt(skill, level)
	if type(level) == "number" and level > 1 then return L["Skill %d (Minimum Level %d)"]:format(skill or 0, level) end
	return L["Skill %d"]:format(skill or 0)
end

-- An item's name in its quality color and its icon. One not cached yet is noted on the doc, so
-- only its arrival draws the page again.
function Doc.ItemName(itemID, d)
	local name, _, quality, icon = Calc.ItemInfo(itemID)
	if not name and d then d:Wait(itemID) end
	if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(itemID) end
	if name and quality and C_Item and C_Item.GetItemQualityColor then
		local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality)
		if ok and r then name = Doc.Hex(r, g, b) .. name .. "|r" end
	end
	return name or ns.ItemNameOf(itemID) or L["Item %d"]:format(itemID), icon
end

-- The player's font changed: every string made here takes it, at its size.
function Doc.Restyle()
	local font = API.Font()
	for fs, size in pairs(fonts) do
		local _, _, flags = fs:GetFont()
		fs:SetFont(font, Doc.SIZES[size] or 13, flags or "")
	end
end

-- ---------------------------------------------------------------------------------------------
-- A doc
-- ---------------------------------------------------------------------------------------------

local D = {}
D.__index = D

-- A row with a Shift action (o.shift = { text, tip, run }: the strips' "Remove", Shop.lua). While
-- Shift is held with the mouse on the row, its right text reads shift.text in the warning ink and
-- its tooltip gains shift.tip; a Shift-click runs shift.run and nothing else of the row.
-- (IsShiftKeyDown() -> bool: Blizzard_APIDocumentationGenerated/InputDocumentation.lua:236-242.)
local function ShiftHeld(r)
	return r.shift ~= nil and type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true
end

-- The row's tooltip, shown anew (also when Shift goes down or up over it).
local function RowTip(r)
	local held = r.hovered and ShiftHeld(r)
	if not (r.tip or held) then
		if GameTooltip:IsOwned(r) then GameTooltip:Hide() end
		return
	end
	GameTooltip:SetOwner(r, "ANCHOR_NONE")
	if r.tip then pcall(r.tip, GameTooltip) end
	if held and r.shift.tip then GameTooltip:AddLine(r.shift.tip, Color("WARN")) end
	GameTooltip:Show()
	-- (Beside the window, never over it; an item's with Glowey's Gear's comparison on the far side:
	-- Tips.PlaceItem.)
	if ns.Tips and ns.Tips.PlaceItem then ns.Tips.PlaceItem(GameTooltip, r) end
end

-- The row's right text as it reads now: the Shift action's word while Shift is held over it
-- (Shift wins), else its hover hint (o.hover = { text, ink }: what a press does, the Auction House
-- strip's "Left Click to Search") while the mouse, or a controller's cursor, is on it, else its
-- own. D:Row keeps room for the longest of the three beside the left text, so none of them ever
-- runs into it or is cut.
local function RowFace(r)
	local face
	if r.hovered then
		if ShiftHeld(r) then face = "shift" elseif r.hover then face = "hover" end
	end
	if face == r.face then return end
	r.face = face
	if face then
		local alt = face == "shift" and r.shift or r.hover
		r.right:SetWidth(0)
		r.right:SetWordWrap(false)
		r.right:SetText(alt.text or "")
		r.right:SetTextColor(Color(face == "shift" and "WARN" or alt.ink or "ACCENT"))
	else
		r.right:SetWidth(r.rightW or 0)
		r.right:SetWordWrap(r.rightWrap == true)
		r.right:SetText(r.rightText or "")
		r.right:SetTextColor(Color(r.rightInk or "VALUE"))
	end
end

-- A row: icon, a left and right text, a line under them; hover wash when it does something.
local function MakeRow(child)
	local r = CreateFrame("Button", nil, child)
	r.wash = r:CreateTexture(nil, "BACKGROUND")
	r.wash:SetAllPoints()
	r.wash:SetColorTexture(1, 1, 1, 0.05)
	r.wash:Hide()
	r.mark = r:CreateTexture(nil, "BORDER")
	r.mark:SetAllPoints()
	r.mark:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- (Its texts wrap onto more lines rather than being cut off: D:Row sizes the row to them.)
	r.left = Doc.Text(r, "body")
	r.left:SetJustifyH("LEFT")
	r.left:SetWordWrap(true)
	r.right = Doc.Text(r, "body", "RIGHT")
	r.sub = Doc.Text(r, "small")
	r.sub:SetJustifyH("LEFT")
	r.sub:SetWordWrap(true)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r:SetScript("OnEnter", function(self)
		self.hovered = true
		if self.onClick or self.onDouble or self.tip or self.shift or self.hover then self.wash:Show() end
		-- (A controller: the right stick scrolls the page this row is on. Guide.lua's Pad)
		if ns.Pad then ns.Pad.Into(self, child:GetParent()) end
		-- (Shift going down or up while the mouse is here: MODIFIER_STATE_CHANGED(key, down),
		-- KeyBindingsDocumentation.lua:158-166. Heard only while the mouse is on a row that has a
		-- Shift action.)
		if self.shift then pcall(self.RegisterEvent, self, "MODIFIER_STATE_CHANGED") end
		RowFace(self)
		RowTip(self)
	end)
	local function Left(self)
		self.hovered = false
		pcall(self.UnregisterEvent, self, "MODIFIER_STATE_CHANGED")
		self.wash:Hide()
		RowFace(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end
	r:SetScript("OnLeave", Left)
	r:SetScript("OnHide", Left)
	r:SetScript("OnEvent", function(self)
		if not self.hovered then return end
		RowFace(self)
		RowTip(self)
	end)
	r:SetScript("OnDoubleClick", function(self, button)
		if ShiftHeld(self) then return end
		if button == "LeftButton" and self.onDouble then self.onDouble(self) end
	end)
	r:SetScript("OnClick", function(self, button)
		-- (A row of a pool of its own (o.pool), not drawn this time or its page out of sight: nothing, as D:Buttons' are.)
		if self.owned and not self:IsVisible() then return end
		-- (A Shift-click on a row with a Shift action is that action and nothing else: it never
		-- reaches the row's own press, with either mouse button. Such rows carry no link, so the
		-- chat-link Shift-click below has nothing to do on them.)
		if ShiftHeld(self) then
			if button == "LeftButton" and self.shift.run then self.shift.run() end
			return
		end
		-- (Shift-click a row with an item or recipe link: into the open chat box.)
		if IsModifiedClick("CHATLINK") and self.link then
			ns.InsertLink(self.link)
			return
		end
		-- (A right click only acts on rows that want one: buying or learning on it would surprise.)
		if button ~= "LeftButton" and not self.rightClick then return end
		if self.onClick then
			if self.doc then self.doc.presses = (self.doc.presses or 0) + 1 end
			self.onClick(button, self)
		end
	end)
	-- (Dragged: what the row hands the cursor, a spell for the action bars. D:Row registers the drag
	-- only on rows that have one, so a slip of the mouse on any other row is still a click.)
	r:SetScript("OnDragStart", function(self)
		if self.drag then self.drag(self) end
	end)
	-- A controller's Y: what a right-click does on a row that wants one (the queue's Move / Remove).
	r.padMore = function(self)
		if not (self.rightClick and self.onClick) then return nil end
		return function() self.onClick("RightButton", self) end
	end
	return r
end

local function FitThumb(d)
	local scroll, thumb = d.scroll, d.thumb
	-- (A page that never scrolls has no thumb, whatever the scroll frame thinks its range is.)
	-- (Blizzard Style without Daylight UI: the game's own scroll bar, MinimalScrollBar, in its
	-- place: arrows, a thumb to drag, a track to click. Host.ScrollArt.)
	local H = ns.Host
	local function Art()
		if H and H.ScrollArt then thumb:SetAlpha(H.ScrollArt(thumb, scroll, 5) and 0 or 1) end
		-- (Either look: the thumb dragged, its track clicked. Host.Grip.)
		if H and H.Grip then H.Grip(thumb, scroll, nil, -3) end
	end
	if d.still then
		thumb:Hide()
		Art()
		return
	end
	local range = scroll:GetVerticalScrollRange() or 0
	local h = scroll:GetHeight()
	if range <= 0.5 or h <= 0 then thumb:Hide() Art() return end
	local size = math.max(24, h * h / (h + range))
	thumb:SetHeight(size)
	thumb:ClearAllPoints()
	thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -3, -((h - size) * (scroll:GetVerticalScroll() / range)))
	thumb:Show()
	Art()
end

-- A new doc in `parent` (placed by the caller: d.scroll is the frame to anchor). opts.pad: the
-- page's side margin (14); opts.width: its width, for a doc that's always as wide; opts.redraw: draws
-- its owner again (only that one: not every window and panel of ours) after a change of width;
-- opts.idle: true while that redraw would draw nothing (a folded pane), then it's skipped.
-- opts.still: a plain area that never scrolls (a list's head, Shop.lua): no wheel, no thumb, and
-- its child exactly as tall as what was drawn (Finish adds no foot to it), so its owner can make
-- the frame that tall and nothing of it is ever out of sight.
function Doc.New(parent, opts)
	local d = setmetatable({}, D)
	d.still = opts and opts.still == true or nil
	d.marks = {}            -- where each piece drawn ends (d.y after it): a page cut there cuts no row
	d.pad = opts and opts.pad or 14
	d.fixed = opts and opts.width or nil   -- its width, when it never changes
	d.redraw = opts and opts.redraw or nil
	d.idle = opts and opts.idle or nil
	d.pools, d.waiting, d.y, d.width = {}, {}, 0, 200
	d.state = {}            -- the pages' own memory for this doc (open rows, how many shown...)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(200, 1)
	scroll:SetScrollChild(child)
	scroll:EnableMouseWheel(not d.still)
	-- (A page that moves, hides or is drawn again puts away the secure button over one of its
	-- buttons (SecureOver.lua): it doesn't follow what it covers.)
	local function Unarm() if ns.SecureOver then ns.SecureOver.HideIn(scroll) end end
	d.unarm = Unarm
	scroll:SetScript("OnMouseWheel", function(self, delta)
		if d.still then return end
		Unarm()
		local range = self:GetVerticalScrollRange() or 0
		local from = self:GetVerticalScroll() or 0
		local to = math.max(0, math.min(range, from - delta * 48))
		self:SetVerticalScroll(to)
		-- (A held slot (D:Pin) moves with the player's own scroll: held where the wheel left it.)
		if d.pin then d.pin.o = d.pin.o - (to - from) end
		FitThumb(d)
	end)
	scroll:SetScript("OnScrollRangeChanged", function() FitThumb(d) end)
	-- (Scrolled by a controller: its right stick, or its cursor moving to a row out of sight.)
	scroll:SetScript("OnVerticalScroll", function()
		Unarm()
		FitThumb(d)
	end)
	scroll:HookScript("OnHide", Unarm)
	-- (Hidden, its next draw is a fresh one: nothing held (D:Pin), and its page knows (d.hid).)
	scroll:HookScript("OnHide", function()
		d.pin, d.keep = nil, nil
		d.hid = true
	end)
	-- (Wider or narrower than the page was drawn at: drawn again, so its text wraps to the new width.)
	scroll:SetScript("OnSizeChanged", function(_, w)
		if not w or w <= 0 then return end
		child:SetWidth(w)
		if d.fixed or not d.drawn or not d.redraw then return end
		-- (Once it settles: a pane sliding open changes width every frame.)
		d.sized = (d.sized or 0) + 1
		local serial = d.sized
		C_Timer.After(0.1, function()
			if serial ~= d.sized or not scroll:IsVisible() then return end
			if d.idle and d.idle() then return end
			if math.abs(scroll:GetWidth() - d.width) >= 1 then d.redraw() end
		end)
	end)
	local thumb = scroll:CreateTexture(nil, "OVERLAY")
	thumb:SetWidth(3)
	thumb:Hide()
	d.scroll, d.child, d.thumb = scroll, child, thumb
	return d
end

function D:Take(kind, make)
	local p = self.pools[kind]
	if not p then p = { list = {}, used = 0 } self.pools[kind] = p end
	p.used = p.used + 1
	local piece = p.list[p.used]
	if not piece then
		piece = make()
		p.list[p.used] = piece
	end
	piece:ClearAllPoints()
	piece:Show()
	return piece
end

function D:Begin()
	if self.unarm then self.unarm() end
	if next(self.waiting) ~= nil then ns.Items.Drop(self) end
	wipe(self.waiting)
	wipe(self.marks)
	for _, p in pairs(self.pools) do
		for i = 1, #p.list do p.list[i]:Hide() end
		p.used = 0
	end
	self.y = 8
	if self.pin then self.pin.want, self.pin.seen = nil, nil end
	if self.keep then self.keep.want = nil end
	self.at, self.folds = {}, {}
	-- (A doc of a fixed width uses it: a frame just shown may not have its size laid out yet.)
	local w = self.fixed or self.scroll:GetWidth()
	if w and w > 0 then self.child:SetWidth(w) end
	self.width = self.child:GetWidth()
end

function D:Finish()
	if not self.still then self:Gap(8) end
	self.drawn = true
	local scroll = self.scroll
	-- (A held slot, D:Pin, on a page that drew its place (D:Room / D:Spot): the scroll that puts it where it was on
	-- screen, and the page at least as tall as that scroll needs (a pad after the last row). Blizzard's order:
	-- the child's height, UpdateScrollChildRect, then the scroll (HybridScrollFrame.lua:155-156, ItemTextFrame.lua:128-131).)
	local pin = not self.still and self.pin or nil
	if pin and not pin.seen then
		self.pin, pin = nil, nil
	end
	if pin then
		local view = scroll:GetHeight() or 0
		local high = math.max(1, self.y)
		if pin.want then
			high = math.max(high, pin.want + view)
		else
			-- (Its slot not drawn this time (a press's own draw): the pad kept as it was, so the scroll stays put.)
			high = math.max(high, pin.h or 0)
		end
		pin.h = high
		self.child:SetHeight(high)
		scroll:UpdateScrollChildRect()
		if pin.want then scroll:SetVerticalScroll(pin.want) end
	else
		self.child:SetHeight(math.max(1, self.y))
	end
	-- (A fold's press, D:Keep: this one draw puts its row back where it was, as far as the page itself reaches.)
	local keep = self.keep
	self.keep = nil
	if keep and keep.want and not pin and not self.still then
		scroll:UpdateScrollChildRect()
		scroll:SetVerticalScroll(math.max(0, math.min(keep.want, scroll:GetVerticalScrollRange() or 0)))
	end
	if self.still then
		scroll:SetVerticalScroll(0)
		self.thumb:Hide()
		FitThumb(self)
		return
	end
	local range = scroll:GetVerticalScrollRange() or 0
	if not pin and scroll:GetVerticalScroll() > range then scroll:SetVerticalScroll(range) end
	self.thumb:SetColorTexture(API.Accent())
	self.thumb:SetAlpha(0.5)
	FitThumb(self)
end

-- The recipe list's glow round Professionally Lost's guide step (Light Up Its Step): DaylightUI's
-- own glow (API.GlowAround, DaylightUI 1.8.4 and later) in the style the player picked for its main
-- buttons. False while it's off: that style set to None, or a DaylightUI without it.
-- (DaylightUI keeps it away by itself while the player has its motion off.)
function Doc.GlowStyle()
	if type(API.GlowAround) ~= "function" then return false end
	local ok, style = pcall(API.GetSetting, "general", "buttonGlow")
	if not ok or style == "none" then return false end
	return type(style) == "string" and style or "circle"
end

-- A frame's glow on or off; r, g, b: in that color (the recipe's skill-up color, as its arrow),
-- else the look's. Called again only
-- when that changes (or the style or color does), so a page drawn again doesn't start its light over.
local glowing = setmetatable({}, { __mode = "k" })
function Doc.Glow(frame, on, r, g, b)
	if type(API.GlowAround) ~= "function" then return end
	local style = on and Doc.GlowStyle() or false
	local key = style and (r and ("%s %.3f %.3f %.3f"):format(style, r, g, b) or style) or false
	if (glowing[frame] or false) == key then return end
	glowing[frame] = key
	if style then
		API.GlowAround(frame, true, { style = style, r = r, g = g, b = b })
	else
		API.GlowAround(frame, false)
	end
end

function D:Top()
	self.scroll:SetVerticalScroll(0)
end

function D:Waiting(itemID)
	return type(itemID) == "number" and self.waiting[itemID] == true
end

-- An item whose data the game hasn't sent yet, noted on the doc: only its arrival draws the page
-- again. GloweyLib's Items.lua asks the game for it and hears GET_ITEM_INFO_RECEIVED only while
-- something waits (never every item any addon loads); ns.ItemArrived (Core.lua) then redraws what
-- is still waiting on it. The doc's waits go with its next Begin.
local function Arrived(itemID)
	if ns.ItemArrived then ns.ItemArrived(itemID) end
end

function D:Wait(itemID)
	if type(itemID) ~= "number" then return end
	self.waiting[itemID] = true
	ns.Items.Want(itemID, self, Arrived)
end

function D:Gap(n) self.y = self.y + n end

-- HELD SLOTS: a press in a slot that a redraw could move (RoutePage's Switch: the route above it can come back longer
-- or shorter) keeps that slot at the same place on screen, so a second press there lands on it again and never on
-- what moved in. While drawing, the page calls D:Room(key) where room may be added (above what may move under it) and
-- D:Spot(key) where the slot begins; the slot's press calls D:Pin(key). Every later draw scrolls so the slot is
-- where it was; where the scroll can't reach, room above (one more pass, D:Redo) or a pad at the end (Finish).
-- D:Unpin at the page's next fresh draw (shown again, another line, a draw no press brought); hiding drops it too.
-- A draw of a page that never calls D:Room or D:Spot (another tab) drops it.
-- holds (optional): a function, true while the slot must stay held whatever row is pressed meanwhile (D:Keep: that
-- row's press leaves the slot alone then). Without it the next such press lets go of the slot.
function D:Pin(key, holds)
	local y = self.at and self.at[key]
	if not y then return end
	self.keep = nil
	self.pin = { key = key, o = y - (self.scroll:GetVerticalScroll() or 0), holds = holds }
end
function D:Unpin() self.pin = nil end
function D:Room(key)
	local pin = self.pin
	if not (pin and pin.key == key) then return end
	pin.seen = true
	if (pin.room or 0) > 0 then self:Gap(pin.room) end
end
function D:Spot(key)
	self.at = self.at or {}
	self.at[key] = self.y
	local pin = self.pin
	if not (pin and pin.key == key) then return end
	pin.seen = true
	local want = self.y - pin.o
	if want < 0 then
		-- (Above the top: room for it, drawn once more from the top.)
		pin.room = (pin.room or 0) - want
		pin.redo = true
		want = 0
	end
	pin.want = want
end
-- True once after a draw that added room: the page draws again (Begin, then the same draw), and the slot lands exactly.
function D:Redo()
	local pin = self.pin
	if pin and pin.redo then
		pin.redo = nil
		return true
	end
	return false
end
-- A FOLD'S ROW (D:Fold, RoutePage's Recipe List) AND A STEP'S (RoutePage's StepList): its press keeps it where it is on
-- screen for the one draw it brings, and lets go of any held slot, with the room and pad that slot had. (A step's row
-- used to be a held slot itself, and asked for room above the page: the owner's empty area, 2026-12-21.) No room or pad
-- is ever added here: where the page is too short for the row to stay, at its top or its end, the row moves. The page
-- calls D:Keep(spot) where the row begins; the function it returns is called by the press, before the redraw.
-- A slot whose page still needs it held (D:Pin's holds) stays held, and the row goes where the page takes it.
function D:Keep(spot)
	local y, keep = self.y, self.keep
	if keep and keep.spot == spot then keep.want = y - keep.o end
	return function()
		local pin = self.pin
		if pin and pin.holds and pin.holds() then return end
		self.pin = nil
		self.keep = { spot = spot, o = y - (self.scroll:GetVerticalScroll() or 0) }
	end
end
-- How many presses this doc's buttons and rows have had (a page tells its own redraws from the others').
function D:Presses() return self.presses or 0 end

function D:Line(text, size, ink, indent)
	size = size or "body"
	indent = indent or 0
	local child = self.child
	local fs = self:Take("text:" .. size, function()
		local f = Doc.Text(child, size)
		f:SetJustifyH("LEFT")
		f:SetWordWrap(true)
		return f
	end)
	fs:SetPoint("TOPLEFT", child, "TOPLEFT", self.pad + indent, -self.y)
	fs:SetWidth(self.width - self.pad * 2 - indent)
	fs:SetText(Doc.Whole(fs, text, self.width - self.pad * 2 - indent))
	fs:SetTextColor(Color(ink))
	self.y = self.y + math.ceil(fs:GetStringHeight()) + 4
	self.marks[#self.marks + 1] = self.y
	return fs
end

function D:Heading(text)
	self:Gap(10)
	self:Line(text, "small", "LABEL")
	self:Gap(2)
end

-- A heading that folds its section away (Camp.lua's Show / Hide rows, as a heading): a row with
-- the title, and on the right Hide while open, or while folded a short count (o.count: text, or a
-- function asked only then) else Show; the mouse or a controller's cursor on it reads Show or Hide.
-- A press flips it and draws the page again. Kept in the doc's state while the window lives (one
-- key per section: the same section folds alike on every page of the doc). o: key, title, open
-- (its state before any press: true = open), tip (text or function(tooltip)), redraw, indent (a
-- heading inside a section: GatherPage's categories), gap (room above it; 8 when left out). A
-- heading that is a row of its own (the Gathering page's professions): icon, leftInk, sub and subInk
-- (a line under it), right and rightInk (said on the right in place of Hide; folded, the count goes
-- after the sub), alt (a right-click's, a controller's Y, action). Returns whether the section is
-- open: the caller draws it only then.
function D:Fold(o)
	local st = self.state
	st.fold = st.fold or {}
	local open = st.fold[o.key]
	if open == nil then open = o.open == true end
	local right, ink = L["Hide"], "ACCENT"
	local sub = o.sub
	if not open then
		local count = o.count
		if type(count) == "function" then count = count() end
		local counted = type(count) == "string" and count ~= ""
		if o.right then
			if counted then sub = sub and sub ~= "" and (sub .. " · " .. count) or count end
		elseif counted then right, ink = count, "TEXT" else right = L["Show"] end
	end
	if o.right then right, ink = o.right, o.rightInk or "TEXT" end
	local note = o.tip
	local redraw = o.redraw or self.redraw
	local alt = o.alt
	self:Gap(tonumber(o.gap) or 8)
	-- (One section can be on a page twice, the card's and a picked step's under it: each row its own place.)
	self.folds = self.folds or {}
	self.folds[o.key] = (self.folds[o.key] or 0) + 1
	local hold = self:Keep("fold:" .. tostring(o.key) .. "#" .. self.folds[o.key])
	self:Row({ icon = o.icon, left = o.title, leftInk = o.leftInk or "LABEL", right = right, rightInk = ink, indent = o.indent,
		sub = sub, subInk = o.subInk,
		hover = { text = open and L["Hide"] or L["Show"], ink = "ACCENT" },
		tip = note and function(tip)
			if type(note) == "function" then return note(tip) end
			tip:SetText(o.title)
			tip:AddLine(note, 1, 1, 1, true)
		end or nil,
		rightClick = alt ~= nil or nil,
		onClick = function(button)
			if alt and button == "RightButton" then return alt() end
			st.fold[o.key] = not open
			if redraw then
				hold()
				redraw()
			end
		end })
	return open
end

-- A wrapped text (D:Line, a row's left and right texts and sub line, a slot of the Blizzard Layout, the pinned list) for a width of w. The game
-- may end a line at any space, also inside an amount: its gold on one line, its silver on the next. Where it would, a line break takes
-- the place of the space before the amount, so it stays whole. Any other text comes back unchanged. The text is set on fs to measure
-- it: set the answer after. (Modules/Cards.lua does the same for Card Look's own pieces, Broken; it is local to that file.)
local COIN = 2   -- (How far a coin's picture may draw past the width the client gives: Modules/Cards.lua, COIN.)
function Doc.Whole(fs, text, w)
	if type(text) ~= "string" then return text end
	-- (\1: a space inside an amount, between two coins, as pictures or letters, or in "1 234".)
	local tied, n = text
	repeat tied, n = tied:gsub("(%d[|%a\128-\255]*) (%d+[|%a\1\128-\255])", "%1\1%2") until n == 0
	-- (Where the last amount ends. No line after it can break one.)
	local _, last = tied:find("^.*\1[^ ]*")
	if not last then return text end
	local function Fits(from, to)
		local part = text:sub(from, to)
		local _, coins = part:gsub("|T", "")
		fs:SetText(part)
		return (fs:GetUnboundedStringWidth() or 0) + coins * COIN <= w
	end
	if Fits(1, last) then return text end
	-- (Chinese or Korean: every line up to there is ended here. Whether the game ends one between two of their letters is in no file.
	-- Coin pictures too: the game may end a line a little before or after where Fits says.)
	local every, from = text:find("[\227-\237]") ~= nil or text:find("|T", 1, true) ~= nil, 1
	for at, word, past in tied:sub(1, last):gmatch("()([^ ]+)()") do
		if at > from and not Fits(from, past - 1) then
			local tie = word:find("\1", 1, true)
			if every or tie and Fits(from, at + tie - 2) then text = text:sub(1, at - 2) .. "\n" .. text:sub(at) end
			from = at
		end
	end
	return text
end

-- o: icon (a file) or atlas (the game's art by name), left, right, sub, leftInk, rightInk, subInk,
-- indent, onClick(button), tip(tooltip), link (shift-click into chat), marked (a faint accent ground: the one picked), dim (a gray icon),
-- rightClick (onClick hears right clicks too), onDouble(row) (a left double click),
-- shift = { text, tip, run } (a Shift action: above MakeRow), hover = { text, ink } (a hint in the
-- right text's place while the mouse is on the row: RowFace), drag(row) (a left-button drag: puts
-- something on the cursor, such as a spell for the action bars), secure, after (a secure action's
-- stand-in, as D:Buttons' are: SecureOver.Arm), pool (frames of its own, as D:Buttons' `pool`: never
-- a button's name; a press on one no longer drawn does nothing).
function D:Row(o)
	local child = self.child
	local r = self:Take(o.pool or "row", function() return MakeRow(child) end)
	r.owned = o.pool ~= nil
	local indent = o.indent or 0
	-- (o.trail: room kept free right of the row, for a control of the caller's beside it: the
	-- Professions page's Unlearn X.)
	local w = self.width - self.pad * 2 + 8 - indent - (tonumber(o.trail) or 0)
	r:SetPoint("TOPLEFT", child, "TOPLEFT", self.pad - 4 + indent, -self.y)
	r.onClick, r.tip, r.link, r.rightClick, r.onDouble = o.onClick, o.tip, o.link, o.rightClick, o.onDouble
	r.doc = self
	r.shift = type(o.shift) == "table" and o.shift or nil
	r.hover = type(o.hover) == "table" and o.hover or nil
	r.drag = type(o.drag) == "function" and o.drag or nil
	-- (A secure action's stand-in: the row's own click is what's left without it. Pooled rows drop it
	-- when drawn for anything else.)
	if ns.SecureOver then ns.SecureOver.Arm(r, type(o.secure) == "function" and o.secure or nil, o.after) end
	if r.drag then r:RegisterForDrag("LeftButton") else r:RegisterForDrag() end
	if o.marked then
		local ar, ag, ab = API.Accent()
		r.mark:SetColorTexture(ar, ag, ab, 0.14)
		r.mark:Show()
	else
		r.mark:Hide()
	end
	r.icon:ClearAllPoints()
	r.left:ClearAllPoints()
	r.right:ClearAllPoints()
	r.sub:ClearAllPoints()
	local x = 4
	if o.icon or o.atlas then
		-- (An atlas, the game's own art by name, sets its own crop; a file gets the icons' trim back.)
		if o.atlas then
			r.icon:SetAtlas(o.atlas)
		else
			r.icon:SetTexture(o.icon)
			r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		r.icon:SetDesaturated(o.dim == true)
		r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -2)
		r.icon:Show()
		x = 26
	else
		r.icon:Hide()
	end
	-- The right text on one line, or wrapped in the right half of the row when it's longer; the left
	-- one wraps in what's left of the row, and the sub line under both across the row. The row is
	-- as tall as they are (one line each: 20, with a sub line: 34).
	local inner = w - x - 4
	r.right:SetWidth(0)
	r.right:SetWordWrap(false)
	-- (The words that can stand in the right text's place, each on one line: the widest of them
	-- and the right text is the room kept, so the left text is laid out clear of all of them.)
	local alt = 0
	if r.hover and r.hover.text then
		r.right:SetText(r.hover.text)
		alt = math.max(alt, math.ceil(r.right:GetStringWidth() or 0))
	end
	if r.shift and r.shift.text then
		r.right:SetText(r.shift.text)
		alt = math.max(alt, math.ceil(r.right:GetStringWidth() or 0))
	end
	r.right:SetText(o.right or "")
	r.right:SetTextColor(Color(o.rightInk or "VALUE"))
	local rw = (o.right and o.right ~= "") and math.ceil(r.right:GetStringWidth()) or 0
	local half = math.floor(inner / 2)
	local wrapped, rightText = false, o.right or ""
	if rw > half then
		r.right:SetWidth(half)
		r.right:SetWordWrap(true)
		rightText = Doc.Whole(r.right, rightText, half)
		r.right:SetText(rightText)
		rw = half
		wrapped = true
	end
	r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -3)
	r.left:SetPoint("TOPLEFT", r, "TOPLEFT", x, -3)
	local room = math.max(rw, alt)
	r.left:SetWidth(math.max(20, inner - (room > 0 and room + 8 or 0)))
	-- (Kept for the words that take the right text's place and give it back: RowFace.)
	r.rightText, r.rightInk = rightText, o.rightInk
	r.rightW, r.rightWrap = wrapped and half or 0, wrapped
	r.face = nil
	r.left:SetText(Doc.Whole(r.left, o.left or "", math.max(20, inner - (room > 0 and room + 8 or 0))))
	r.left:SetTextColor(Color(o.leftInk or "VALUE"))
	local top = 3 + math.max(math.ceil(r.left:GetStringHeight()), rw > 0 and math.ceil(r.right:GetStringHeight()) or 0)
	local h
	if o.sub then
		r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", x, -(top + 3))
		r.sub:SetWidth(math.max(20, inner))
		r.sub:SetText(Doc.Whole(r.sub, o.sub, math.max(20, inner)))
		r.sub:SetTextColor(Color(o.subInk or "TEXT"))
		r.sub:Show()
		h = math.max(34, top + 3 + math.ceil(r.sub:GetStringHeight()) + 4)
	else
		r.sub:Hide()
		h = math.max(20, top + 4)
	end
	r:SetSize(w, h)
	self.y = self.y + h + 2
	self.marks[#self.marks + 1] = self.y
	-- (Drawn again under the mouse with Shift held: the Shift action's word is back at once.)
	if r.hovered then
		RowFace(r)
		if GameTooltip:IsOwned(r) then RowTip(r) end
	end
	return r
end

-- A line of DaylightUI buttons, left to right: { { text, onClick, off, width, active (lit), min
-- (the least width of one sized to its words: 64), secure, after, tip (a secure action's stand-in:
-- SecureOver.Arm), pool (frames of its own, shared with no other button: one that comes and goes under the
-- player's press; a name per thing it answers, so a later press on its frame can mean nothing else), keep (at
-- least as wide as its frame was last drawn) }, ... }.
-- One past the page's edge goes on a new line.
-- opts (for a line of small chips: the strips' list pair and profession tags, Shop.lua):
-- height (24), gap (6: between two buttons, and under the line), pad (a button sized to its words
-- is that much wider than them; without it, DaylightUI's own fit: 32).
function D:Buttons(list, indent, opts)
	local child = self.child
	local left = self.pad + (indent or 0)
	local x = left
	local high = opts and opts.height or 24
	local gap = opts and opts.gap or 6
	local pad = opts and opts.pad or nil
	local tall = high          -- the tallest button on this line
	local doc = self
	for _, spec in ipairs(list) do
		local b = self:Take(spec.pool or "button", function() return API.Button(child, "", 24) end)
		-- (spec.keep: at least as wide as this frame was last drawn. A button drawn on another's frame, in its place
		-- (Cancel on Pick's), covers all of where that one was, in any language, and what follows starts past it.)
		local was = spec.keep and b:GetWidth() or 0
		b:SetHeight(high)
		b.text:SetWidth(0)
		b.text:SetWordWrap(false)
		b.text:SetText(spec.text or "")
		if spec.width then
			b:SetWidth(spec.width)
		elseif pad then
			b:SetWidth(math.max(spec.min or 0, math.ceil(b.text:GetStringWidth() or 0) + pad))
		else
			b.FitWidth(spec.min or 64)
		end
		if was and was > (b:GetWidth() or 0) then b:SetWidth(was) end
		-- (Words wider than the page: the button as wide as the page, its words on two lines or more.)
		local most = self.width - self.pad - left
		if most > 40 and b:GetWidth() > most then
			b:SetWidth(most)
			b.text:SetWidth(most - 16)
			b.text:SetWordWrap(true)
			b:SetHeight(math.max(high, math.ceil(b.text:GetStringHeight()) + 10))
		end
		-- (Past the page's edge: on to a new line.)
		if x > left and x + b:GetWidth() > self.width - self.pad then
			x = left
			self.y = self.y + tall + gap
			tall = high
		end
		tall = math.max(tall, b:GetHeight())
		b:SetPoint("TOPLEFT", child, "TOPLEFT", x, -self.y)
		-- (Not drawn this time, or its page out of sight: nothing. A controller presses the frame it has
		-- selected while it is enabled, shown or not: SmartNavigation.lua:1639-1652, Utility.lua:215-227.)
		b:SetScript("OnClick", function(btn)
			if btn and btn.IsVisible and not btn:IsVisible() then return end
			if spec.onClick then
				doc.presses = (doc.presses or 0) + 1
				spec.onClick()
			end
		end)
		b.SetOff(spec.off == true)
		if b.SetActive then b.SetActive(spec.active == true) end
		-- (A secure action's stand-in, SecureOver.lua: spec.secure() gives its attributes, spec.after
		-- runs once it's done, spec.tip(tooltip) is its tooltip. Pooled buttons drop it when drawn
		-- for anything else.)
		if ns.SecureOver then ns.SecureOver.Arm(b, (not spec.off) and spec.secure or nil, spec.after, spec.tip) end
		-- (A plain button's tooltip, and an off one's: why it is off. SecureOver shows a secure one's
		-- over it. Motion scripts while disabled: SimpleButtonAPI SetMotionScriptsWhileDisabled, as
		-- Blizzard_Menu's MenuTemplates.lua sets it for its disabled entries.)
		b.docTip = (spec.off or not spec.secure) and spec.tip or nil
		if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(b.docTip ~= nil) end
		if not b.docTipHooked and b.HookScript then
			b.docTipHooked = true
			b:HookScript("OnEnter", function(btn)
				if not btn.docTip then return end
				GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
				pcall(btn.docTip, GameTooltip)
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function(btn)
				if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
			end)
		end
		x = x + b:GetWidth() + gap
	end
	self.y = self.y + tall + gap
end

-- A small arrow pointing down, drawn from three bars (ours: no art of the game's or DaylightUI's),
-- for a button that opens a menu.
-- A small down chevron: our own white image (Media\chevron-down.png, a smooth V drawn at 32x16),
-- tinted. (It was three stacked bars, 7, 5 and 3 wide: centered at odd widths they fell on half
-- pixels at most UI scales and drew as a blurred staircase.)
Doc.CHEVRON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\chevron-down.png"
function Doc.Chevron(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(10, 5)
	holder.tex = holder:CreateTexture(nil, "OVERLAY")
	holder.tex:SetAllPoints(holder)
	holder.tex:SetTexture(Doc.CHEVRON)
	-- (Host.Tint, vertex: the image's white tinted, drawn again in the new colors after a look
	-- change; "ACCENT" is its "pop".)
	function holder.Paint(ink)
		local role = ink == "ACCENT" and "pop" or ink or "LABEL"
		ns.Host.Tint(holder.tex, role, 1, true)
	end
	holder.Paint()
	return holder
end

local function MakePicker(child)
	local p = CreateFrame("Frame", nil, child)
	p.label = Doc.Text(p, "small")
	p.label:SetJustifyH("LEFT")
	p.label:SetWordWrap(false)
	p.button = API.Button(p, "", 24)
	p.button.text:ClearAllPoints()
	p.button.text:SetPoint("LEFT", p.button, "LEFT", 12, 0)
	p.button.text:SetJustifyH("LEFT")
	p.chevron = Doc.Chevron(p.button)
	p.chevron:SetPoint("RIGHT", p.button, "RIGHT", -10, 0)
	return p
end

-- A line of pickers, left to right: a label and a button showing the choice, which opens
-- DaylightUI's own menu under it (API.Menu: DaylightUI/API.md, "Look like Daylight UI").
-- list: { { label, keys, values, current, onPick(key) }, ... } (keys, values as API.Menu takes).
-- Each button is as wide as its choice's words; a picker that doesn't fit beside the last goes on
-- a new line, and one wider than the page puts its label above its button; a choice whose words
-- are wider than the page even then wraps inside its button, which grows as tall as they need
-- (the button's look is anchored to its edges and follows: DaylightUI/Options/Widgets.lua:420-436).
-- Nothing is cut.
function D:Pickers(list, indent)
	local child = self.child
	local left = self.pad + (indent or 0)
	local most = self.width - self.pad
	local x, tall = left, 24
	for _, spec in ipairs(list) do
		local p = self:Take("picker", function() return MakePicker(child) end)
		p.label:SetText(spec.label or "")
		p.label:SetTextColor(Color("LABEL"))
		p.button.text:SetWidth(0)
		p.button.text:SetWordWrap(false)
		p.button:SetHeight(24)
		-- (Its menu as wide as its widest choice, so none is cut: measured on the button's own text.)
		local widest = 0
		for _, key in ipairs(spec.keys or {}) do
			p.button.text:SetText(spec.values[key] or "")
			widest = math.max(widest, math.ceil(p.button.text:GetStringWidth() or 0))
		end
		p.button.text:SetText(spec.values[spec.current] or "")
		-- (The button: 12 before its words, 8 between them and the arrow, the arrow's 7, 10 after.)
		local bw = math.max(56, math.ceil(p.button.text:GetStringWidth()) + 12 + 8 + 7 + 10)
		local menuWidth = widest + 12 + 8 + 7 + 10 + 16
		local lw = math.ceil(p.label:GetStringWidth())
		local w, h = lw + 6 + bw, 24
		local stacked = w > most - left
		p.label:ClearAllPoints()
		p.button:ClearAllPoints()
		if stacked then
			-- (Wider than the page: the label above, the button under it, as wide as the page at most.)
			local bh = 24
			if bw > most - left then
				bw = most - left
				-- (Its words in the room the button has for them, on as many lines as they need.)
				p.button.text:SetWidth(math.max(20, bw - (12 + 8 + 7 + 10)))
				p.button.text:SetWordWrap(true)
				bh = math.max(24, math.ceil(p.button.text:GetStringHeight()) + 10)
				p.button:SetHeight(bh)
			end
			w, h = math.max(lw, bw), bh + 16
			p.label:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
			p.button:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
		else
			p.label:SetPoint("LEFT", p, "LEFT", 0, 0)
			p.button:SetPoint("LEFT", p.label, "RIGHT", 6, 0)
		end
		p.button:SetWidth(bw)
		if x > left and x + w > most then
			x = left
			self.y = self.y + tall + 6
			tall = 24
		end
		tall = math.max(tall, h)
		p:SetSize(w, h)
		p:SetPoint("TOPLEFT", child, "TOPLEFT", x, -self.y)
		p.button:SetScript("OnClick", function(owner)
			API.Menu(owner, spec.keys, spec.values, spec.current, function(key)
				if spec.onPick then spec.onPick(key) end
			end, menuWidth)
		end)
		x = x + w + 14
	end
	self.y = self.y + tall + 6
end

-- A bar of the look; r, g, b: its fill in that color instead (the skill-up chance's, Pages.Skill:
-- those come from a pool of their own, so the look's bars keep the look's fill).
-- A thin line across the page, a receipt's rule over its bottom line (the Route's Total Purchase Cost,
-- owner 2026-12-15): one pixel in the faint ink, `indent` in from the left.
function D:Rule(indent)
	local child = self.child
	local line = self:Take("rule", function() return child:CreateTexture(nil, "ARTWORK") end)
	local r, g, b = Color("OFF")
	line:SetColorTexture(r, g, b, 0.6)
	line:SetPoint("TOPLEFT", child, "TOPLEFT", self.pad + (indent or 0), -(self.y + 2))
	line:SetSize(math.max(1, self.width - self.pad * 2 - (indent or 0)), 1)
	self.y = self.y + 5
	return line
end

function D:Bar(value, r, g, b)
	local child = self.child
	local inked = r ~= nil
	local bar = self:Take(inked and "bar-ink" or "bar", function()
		local made = API.Bar(child)
		made:SetMinMaxValues(0, 1)
		return made
	end)
	if inked and bar.SetStatusBarColor then bar:SetStatusBarColor(r, g, b) end
	-- (Blizzard Style: the profession window's own bar, 14 high, its border reaching 2 past its
	-- ends, ProfessionsStatusBarArtTemplate: Host.lua's A.Bar. Another look: a thin 8.)
	local H = ns.Host
	local bz = H and H.Blizzard and H.Blizzard() == true
	local tall = bz and 14 or 8
	local inset = bz and 3 or 0
	bar:SetPoint("TOPLEFT", child, "TOPLEFT", self.pad + inset, -self.y)
	bar:SetSize(self.width - self.pad * 2 - inset * 2, tall)
	bar:SetValue(value or 0)
	self.y = self.y + tall + 6
	return bar
end
