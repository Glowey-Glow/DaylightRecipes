-- Glowey's Recipes: Card Look's drawing pieces (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md part 3). A page of cards draws with
-- these and Doc's own (d:Heading, d:Line, d:Row, d:Buttons, d:Pickers, d:Fold) and makes no frames of its own.
-- luacheck: read globals InputUtil IsMouseButtonDown
-- CALLING ONE
--   Cards.X(d, spec)               draws it at the doc's place across the page and moves the doc past it; answers its frame.
--                                  In every spec also: gap (room under it, 4), indent (from the left, 0).
--   Cards.Row(d, list, columns)    pieces side by side: list = { { "Card", spec }, ... } (the piece's name), as many lines
--                                  as needed. columns: how many to a line (all of them when nil), or shares of the width
--                                  ({ 2, 1 }). A line's pieces are all as tall as its tallest.
--   Secure actions (Learn Pattern, Open a profession) never go on a piece: d:Buttons, or the Next Action bar.
--   A spec is read, never written to. Frames come from the doc's pools: every draw sets all of a piece again, but for a filling
--   icon that is to look just as it does (SetIcon).
--
-- WHAT SPECS SHARE
--   ink      a color by name: "VALUE", "TEXT", "LABEL", "TITLE", "OFF", "GOOD", "WARN", "BAD", "ACCENT"; or 1 to 4, a
--            recipe's orange, yellow, green, gray
--   a press  onClick(button), rightClick = true (onClick hears a right click too, and a controller's Y), tip (text, or a
--            function(tooltip) as D:Row's), link (Shift-click into chat), shift = { tip, run } (a Shift-click, instead of
--            onClick). None of them: the piece takes no mouse
--   an item  itemID gives name, icon and quality edge (one not known yet is waited for on the doc); icon, title: instead
--            of them. held, need: the icon fills up from the bottom by held / need and has a check when full
--   buttons  as D:Buttons takes them: { text, onClick, off, active, tip }; also key: what it acts on (any value). A button
--            whose key changed takes no press for a moment, so a double click never reaches the next entry. A piece's own
--            press the same, by its key, else its itemID
--
-- THE PIECES
--   Card       { icon or itemID, held, need, size (the icon, 28), title, titleInk, right, rightInk, sub, subInk, note,
--              noteInk, picked (accent edge), dim, buttons, a press }: a list's card, a step, a queue entry. Two lines: name and
--              amount, sub and note; the note on a third where it doesn't fit
--   Material   { icon or itemID, title, titleInk, right, rightInk, parts (texts, " · " between two; a line ends only between
--              two of them), partsInk, a press; wash = true: it lights up under the mouse with only a tip }: a row of the
--              queue's list, on a ground of its own that reaches 4 past it on each side
--   Title      { label, title, px (15), ink, right, rightInk, rightPx (13) }: a page's head, no ground
--   Strip      { title, px (15), ink, choice (buttons, one of them lit), link (one button), room }: a title or a heading, its
--              choice after it and its link at the right end, on one line; the choice under them where that is too short. room:
--              width kept free at the right end instead of a link, for a button of the caller's as high as a page's
--   Facts      { facts = { { label, value, ink }, ... } }: figures side by side, no ground
--   Parts      { parts = { an item, amount (text; held / need when nil), amountInk, word, a press }, ... }: filling icons
--              of 32. LookViews.Parts' rows go in as they are
--   Poster     { icon or itemID, size (the icon, 48), label, title, sub, facts, under (the facts across the whole card,
--              under the icon), parts, note, noteInk, large (false: its title 15, not 18), a press }: Box, large title
--   Road       { road = LookViews.Road(...), onPick(stop), onFlag(flag) }: one stop a step, its cost as a column, ranks and
--              Current as flags; a second line of stops when one is too narrow; the skills no recipe covers in words under it
--   Graph      { view = LookViews.Chance(...), id (the step's own key: another id starts the marker anew), at(s) (text of
--              LookViews.At, or nil; second: its each, or nil), reach (text under the step's part), high (96), label (what
--              the chance is, over it) }: columns, bands, marker, the marker's buttons
--   Blocks     { view, id, reach, at (with it: a skill in words over them, as the graph's: today's, or the block pressed),
--              label }: a block for each skill point of the step, as full as its chance, the chance under it
--   Lane       { title, ink (its top line), label, total, totalInk, rows = { LookViews.Card's texts, note, noteInk, a press },
--              ... }
--   Tile       { LookViews.Card's texts, a press }: icon of 48. Five across: Cards.Row(d, list, 5)
--   Profit     { icon or itemID, title, rank (its place), cost, costAH, sale, saleAH, profit (copper, may be below 0), most
--              (the largest cost, sale or profit of the list: one scale for all), label (over the profit; nil: Profit or
--              Loss per Craft, Estimate with costAH or saleAH), ink (the profit's), note, noteInk, dim, a press }.
--              cost or sale nil: one bar, the profit's. profit nil: No Price Yet. under: each bar under its words across
--              the card, not beside them, and the note on a line of its own
--
-- NOT DRAWN ON A DOC
--   Cards.Fit(d)                   the doc a page of the look draws through: d's own but for its buttons' size and its rows' coins
--   Cards.Box(frame)               a card's ground and edge in the look on
--   Cards.Big(parent, px)          text of a height of its own, 72 at most; set again by Cards.Restyle
--   Cards.Bar(frame, ctx)          fills the Next Action bar (Modules/Look.lua places it), answers its height (0: none)
local _, ns = ...
if not ns.ok then return end

local Cards = {}
ns.Cards = Cards

local L, API, Doc = ns.L, ns.API, ns.Doc
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil

-- The look's sizes (Development/Design/card-look-compact.md). Texts are 12, 13, 15 and, once a page, 18. The road's, the
-- blocks' and nothing else's are beside their pieces.
local PAD, TOP, GAP = 8, 6, 4             -- a card's sides, its top and bottom, the room under a piece
local LEAD, ICON_GAP = 2, 8               -- between two lines; between an icon and its words
local CARD_ICON, PART_ICON, PART_CELL, LANE_ICON, TILE_ICON = 28, 32, 80, 32, 48
local POSTER_ICON, POSTER_GAP = 48, 6
local PROFIT_ICON, PROFIT_BAR, PROFIT_LONG = 36, 8, 160      -- PROFIT_LONG: Standard's bars, beside their words
local GRAPH = 96
local FIT_BUTTONS = { height = 20, pad = 20 }                -- a page's buttons, as D:Buttons' opts
local BAR_BUTTON = 24
local COIN = 2                            -- how far a coin may draw past its text's width
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local BANDS = { L["Orange"], L["Yellow"], L["Green"], L["Gray"] }

local Draw = {}          -- a piece's name -> function(d, spec, x, y, w): its frame, its height
local epoch = 0          -- goes up with every change of font or look: a kept layout is laid out again
local bigs = setmetatable({}, { __mode = "k" })     -- large texts -> their height

-- ---------------------------------------------------------------------------------------------
-- Small parts
-- ---------------------------------------------------------------------------------------------

local function Money(copper) return ns.Calc.Money(copper) end

local function InkOf(ink)
	if type(ink) == "number" then return Doc.DiffColor(ink) end
	return Doc.Color(ink)
end

-- A fill in a color by name (it follows the look) or in a recipe's color.
local function Paint(tex, ink, a)
	if type(ink) == "number" then
		if ns.Host.Untrack then ns.Host.Untrack(tex) end
		local r, g, b = Doc.DiffColor(ink)
		tex:SetColorTexture(r, g, b, a or 1)
	else
		ns.Host.Tint(tex, ink == "ACCENT" and "pop" or ink, a or 1)
	end
end

function Cards.Box(f)
	if f.boxed then return f end
	f.boxed = true
	ns.Host.Skin(f, { noBevel = true })
	-- (Blizzard Style's inset; nil in every other look.)
	local inset = ns.Host.Inset and ns.Host.Inset(f)
	if inset then inset:SetAllPoints(f) end
	return f
end

local function SetBig(fs, px)
	px = min(72, px)
	bigs[fs] = px
	fs:SetFontHeight(px)
end

function Cards.Big(parent, px, justify)
	local fs = API.Text(parent, "title", justify)
	SetBig(fs, px)
	return fs
end

-- The player's font or the look changed (Core.lua, after Doc.Restyle): the new font too, at each text's own height.
function Cards.Restyle()
	epoch = epoch + 1
	local font = API.Font and API.Font()
	for fs, px in pairs(bigs) do
		if font then
			local _, _, flags = fs:GetFont()
			fs:SetFont(font, px, flags or "")
		end
		fs:SetFontHeight(px)
	end
end
if ns.Host and ns.Host.OnStyle then ns.Host.OnStyle(function() Cards.Restyle() end) end

-- How far a text's coins may draw past the width the client gives for it: COIN for each. (Seen in game, its cause not known:
-- Daylight UI's coins have no offset of their own.)
local function Over(text)
	if type(text) ~= "string" then return 0 end
	local _, n = text:gsub("|T", "")
	return n * COIN
end

-- How wide a text is on one line.
local function Wide(fs, text)
	fs:SetText(text or "")
	return ceil(fs:GetUnboundedStringWidth() or 0)
end

-- The room a text takes on one line, its coins inside it.
local function Need(fs, text)
	if text == nil or text == "" then return 0 end
	return Wide(fs, text) + 2 + Over(text)
end

-- Whether a text may have an amount of money in it: a coin, or a number with one letter ("12g", the game's colorblind mode).
local function HasMoney(text)
	return Over(text) > 0 or tostring(text):find("%d%a%f[%W]") ~= nil
end

-- The room a text on the right gets out of `all`: an amount on one line, other words wrapped past the half of it.
local function Room(fs, text, all)
	local need = Need(fs, text)
	return min(need, need > 0 and HasMoney(text) and all - 40 or floor(all / 2))
end

-- A word without its color codes.
local function Bare(word)
	return (word:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Whether a word is a number with its coin ("12" and gold; "12g" in the game's colorblind mode), in a color of its own or not,
-- a bracket before it or a comma after it too.
local function IsCoin(word)
	word = Bare(word)
	return word:find("^%p*%d[^|]*|T") ~= nil or word:find("^%p*%d[%d,%.]*%a%p*$") ~= nil
end

-- A line longer than w, on as many as it needs: an amount stays whole (gold, silver and copper are one word here), so none
-- breaks inside and no line begins with a coin.
local function Broken(fs, line, w)
	local words, out, now = {}, {}, nil
	for word in line:gmatch("[^ ]+") do
		local last, coin = words[#words], IsCoin(word)
		-- (Some languages have a space in "1 234".)
		if last and coin and (last.coin or (Bare(last.text):find("^[%+%-]?%d%d?%d?$") and word:find("^%d%d%d"))) then
			last.text, last.coin = last.text .. " " .. word, true
		else
			words[#words + 1] = { text = word, coin = coin }
		end
	end
	for _, word in ipairs(words) do
		local more = now and now .. " " .. word.text or word.text
		if now and Wide(fs, more) + Over(more) > w then
			out[#out + 1], now = now, word.text
		else
			now = more
		end
	end
	out[#out + 1] = now
	return table.concat(out, "\n")
end

-- A text at x, y of its frame, wrapped at w; answers its height, 0 (and hidden) without one.
local function Write(fs, text, ink, x, y, w, justify)
	fs:ClearAllPoints()
	if text == nil or text == "" then
		fs:SetText("")
		fs:Hide()
		return 0
	end
	local over, wide = Over(text), max(20, w)
	-- (On the right: its coins end at the edge, and a narrow one doesn't reach past it.)
	if justify == "RIGHT" then
		wide = max(20, w - over)
		x = x + w - over - wide
	end
	fs:SetPoint("TOPLEFT", fs:GetParent(), "TOPLEFT", x, -y)
	fs:SetWordWrap(true)
	fs:SetWidth(wide)
	fs:SetJustifyH(justify or "LEFT")
	if HasMoney(text) then
		local lines = {}
		for line in (text .. "\n"):gmatch("(.-)\n") do
			lines[#lines + 1] = Wide(fs, line) + Over(line) > w and Broken(fs, line, w) or line
		end
		text = table.concat(lines, "\n")
	end
	fs:SetText(text)
	fs:SetTextColor(InkOf(ink or "TEXT"))
	fs:Show()
	return ceil(fs:GetStringHeight() or 0)
end

-- A large text: the first of the sizes it fits on one line at, else the last of them, wrapped.
local function WriteBig(fs, text, ink, x, y, w, sizes, justify)
	for _, px in ipairs(sizes) do
		SetBig(fs, px)
		if Wide(fs, text) + Over(text) <= w then break end
	end
	return Write(fs, text, ink, x, y, w, justify)
end

-- The parts a piece has a varying number of: the i-th of its own list, shown; Rest hides those past n.
local function Sub(f, key, i, make)
	local list = f[key]
	if not list then
		list = {}
		f[key] = list
	end
	if not list[i] then list[i] = make(f) end
	list[i]:Show()
	return list[i]
end
local function Rest(f, key, n)
	local list = f[key]
	for i = n + 1, list and #list or 0 do list[i]:Hide() end
end

local function MakeSmall(f) return Doc.Text(f, "small") end
local function MakeFill(f) return f:CreateTexture(nil, "ARTWORK") end

-- ---------------------------------------------------------------------------------------------
-- Presses and tooltips: b.o is what the frame stands for now
-- ---------------------------------------------------------------------------------------------

local function ShowTip(b)
	local o = b.o
	local tip, shift = o and o.tip, o and o.shift
	if not (tip or (shift and shift.tip)) then return end
	GameTooltip:SetOwner(b, "ANCHOR_NONE")
	if type(tip) == "function" then pcall(tip, GameTooltip) elseif tip then GameTooltip:SetText(tip) end
	if shift and shift.tip then GameTooltip:AddLine(shift.tip, Doc.Color("WARN")) end
	GameTooltip:Show()
	if ns.Tips and ns.Tips.PlaceItem then ns.Tips.PlaceItem(GameTooltip, b) end
end

local HUSH = 0.4         -- seconds a press isn't taken after its key changed: the second press of a double click

-- A press that comes right after its frame became another item's was meant for the one before. (Not when that one is back: a
-- press on the same item twice.)
local function Hushed(b)
	local now = GetTime()
	if not b.changed or now - b.changed >= HUSH then return false end
	return not (b.pressed ~= nil and b.pressed == b.key and now - b.pressedAt < HUSH)
end
local function Pressed(b) b.pressed, b.pressedAt = b.key, GetTime() end

local function MakePress(parent)
	local b = CreateFrame("Button", nil, parent)
	b.wash = b:CreateTexture(nil, "BORDER")
	b.wash:SetAllPoints()
	ns.Host.Tint(b.wash, "VALUE", 0.06)
	b.wash:Hide()
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnEnter", function(self)
		local o = self.o
		if not o then return end
		if o.onClick or o.wash then self.wash:Show() end
		-- (near: the doc it is on, for one whose presses the doc doesn't count.)
		local doc = self.doc or self.near
		if ns.Pad and doc then ns.Pad.Into(self, doc.scroll) end
		ShowTip(self)
	end)
	local function Left(self)
		self.wash:Hide()
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end
	b:SetScript("OnLeave", Left)
	b:SetScript("OnHide", Left)
	b:SetScript("OnClick", function(self, button)
		local o = self.o
		if not o or not self:IsVisible() then return end
		if o.shift and o.shift.run and IsShiftKeyDown() then
			if button == "LeftButton" and not Hushed(self) then
				Pressed(self)
				if self.doc then self.doc.presses = (self.doc.presses or 0) + 1 end
				o.shift.run()
			end
			return
		end
		if o.link and IsModifiedClick("CHATLINK") then return ns.InsertLink(o.link) end
		if button ~= "LeftButton" and not o.rightClick then return end
		if o.onClick and not Hushed(self) then
			Pressed(self)
			if self.doc then self.doc.presses = (self.doc.presses or 0) + 1 end
			o.onClick(button, self)
		end
	end)
	b.padMore = function(self)
		local o = self.o
		if not (o and o.rightClick and o.onClick) then return nil end
		local key = self.key
		return function()
			if self.key ~= key or Hushed(self) then return end
			Pressed(self)
			o.onClick("RightButton", self)
		end
	end
	return b
end

local function SetPress(b, o, d)
	local key = o and (o.key or o.itemID) or nil
	if b.key ~= nil and key ~= nil and key ~= b.key then b.changed = GetTime() end
	b.o, b.doc, b.key = o, d, key
	local some = o ~= nil and (o.onClick or o.tip or o.shift or o.link) ~= nil
	b:EnableMouse(some)
	-- (Drawn again under the mouse: its tooltip says what is there now.)
	if GameTooltip:IsOwned(b) then
		GameTooltip:Hide()
		if some then ShowTip(b) end
	end
end

-- A button of the look inside a piece or the bar.
local function MakeButton(f)
	local b = API.Button(f, "", 24)
	if ns.Win and ns.Win.Dress then ns.Win.Dress(b, "button") end
	b:SetScript("OnClick", function(self)
		local o = self.o
		if not o or o.off or not self:IsVisible() then return end
		-- (What it does changed just now: the press was meant for what was there before.)
		if self.changed and GetTime() - self.changed < HUSH then return end
		if o.secure and not o.onClick then
			-- (The plain button got the press, the secure one being put away: back over it for the next.)
			local over = ns.SecureOver
			if over and over.Place and self:IsMouseOver() then
				local ok, attrs = pcall(o.secure)
				if ok and attrs then over.Place(self, attrs) end
			end
			return
		end
		if self.doc then self.doc.presses = (self.doc.presses or 0) + 1 end
		if o.onClick then o.onClick() end
	end)
	b:HookScript("OnEnter", function(self)
		local o = self.o
		-- (A secure one's tooltip is SecureOver's.)
		if not (o and o.tip) or (o.secure and not o.off) then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if type(o.tip) == "function" then pcall(o.tip, GameTooltip) else GameTooltip:SetText(o.tip) end
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
	return b
end

-- large: the bar's, Daylight UI's own height and fit; else a page's.
local function SetButton(b, o, d, most, large)
	-- (key: what a press on it does, whichever table says so this draw. None: no guard.)
	if b.key ~= nil and o.key ~= b.key then b.changed = GetTime() end
	b.o, b.doc, b.key = o, d, o.key
	b.text:SetWidth(0)
	b.text:SetWordWrap(false)
	b.text:SetText(o.text or "")
	local high = large and BAR_BUTTON or FIT_BUTTONS.height
	b:SetHeight(high)
	if large then
		b.FitWidth(o.min or 40)
	else
		b:SetWidth(max(o.min or 0, ceil(b.text:GetUnboundedStringWidth() or 0) + FIT_BUTTONS.pad))
	end
	if b:GetWidth() > most then
		b:SetWidth(most)
		b.text:SetWidth(most - 16)
		b.text:SetWordWrap(true)
		b:SetHeight(max(high, ceil(b.text:GetStringHeight() or 0) + (large and 10 or 6)))
	end
	b.SetOff(o.off == true)
	if b.SetActive then b.SetActive(o.active == true) end
	if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(o.tip ~= nil) end
end

-- Buttons from x, y of a piece on as many lines as they need, gap (6) between two and between two lines; answers their
-- height and how wide they are all on one line, 0 and 0 without any.
local function Flow(f, list, x, y, w, d, gap)
	gap = gap or 6
	local n, at, down, tall, sum = list and #list or 0, 0, 0, 0, 0
	for i = 1, n do
		local b = Sub(f, "flow", i, MakeButton)
		SetButton(b, list[i], d, w)
		if at > 0 and at + b:GetWidth() > w then
			at, down, tall = 0, down + tall + gap, 0
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x + at, -(y + down))
		at, tall = at + b:GetWidth() + gap, max(tall, b:GetHeight())
		sum = sum + b:GetWidth() + (i > 1 and gap or 0)
	end
	Rest(f, "flow", n)
	return n > 0 and down + tall or 0, sum
end

-- ---------------------------------------------------------------------------------------------
-- The icon that fills up
-- ---------------------------------------------------------------------------------------------

local function MakeIcon(parent)
	local i = CreateFrame("Frame", nil, parent)
	i.gray = i:CreateTexture(nil, "BORDER")
	i.gray:SetAllPoints()
	i.gray:SetDesaturated(true)
	i.gray:SetVertexColor(0.45, 0.45, 0.45)
	i.full = i:CreateTexture(nil, "ARTWORK")
	i.full:SetPoint("BOTTOMLEFT", i, "BOTTOMLEFT", 0, 0)
	i.full:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", 0, 0)
	for _, tex in ipairs({ i.gray, i.full }) do
		tex:SetTexelSnappingBias(0)
		tex:SetSnapToPixelGrid(false)
	end
	i.line = i:CreateTexture(nil, "OVERLAY")
	i.line:SetHeight(2)
	Paint(i.line, "VALUE", 0.9)
	i.check = i:CreateTexture(nil, "OVERLAY", nil, 2)
	i.check:SetAtlas("common-icon-checkmark")
	i.check:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", 3, -3)
	-- (The quality edge: four lines of 1.)
	i.rim = {}
	for n = 1, 4 do i.rim[n] = i:CreateTexture(nil, "OVERLAY", nil, 1) end
	i.rim[1]:SetPoint("TOPLEFT")
	i.rim[1]:SetPoint("TOPRIGHT")
	i.rim[2]:SetPoint("BOTTOMLEFT")
	i.rim[2]:SetPoint("BOTTOMRIGHT")
	i.rim[3]:SetPoint("TOPLEFT")
	i.rim[3]:SetPoint("BOTTOMLEFT")
	i.rim[4]:SetPoint("TOPRIGHT")
	i.rim[4]:SetPoint("BOTTOMRIGHT")
	i.rim[1]:SetHeight(1)
	i.rim[2]:SetHeight(1)
	i.rim[3]:SetWidth(1)
	i.rim[4]:SetWidth(1)
	-- (What it was last set to: SetIcon's, which alone changes how these look.)
	i.was = {}
	return i
end

-- part: how much of it is there, 0 to 1; nil: a plain icon. rim: { r, g, b }, or nil for a quiet edge.
-- The same as it was last set to, all of it: only shown. (A pooled icon gets another item's at any draw. epoch: the quiet edge's
-- color goes with the look. part as it was given: a full icon has a check, a plain one none.)
local function SetIcon(i, px, file, part, rim, dim)
	file, dim = file or UNKNOWN, dim == true
	local r, g, b
	if rim then r, g, b = rim[1], rim[2], rim[3] end
	local was = i.was
	if was.epoch == epoch and was.px == px and was.file == file and was.part == part and was.dim == dim
		and was.r == r and was.g == g and was.b == b then
		i:Show()
		return
	end
	-- (Not known until the last of it is set: an error on the way leaves nothing to go by.)
	was.epoch = nil
	i:SetSize(px, px)
	local f = part == nil and 1 or max(0, min(1, part))
	i.gray:SetTexture(file)
	i.gray:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	i.gray:SetShown(f < 1)
	-- (The crop again after every SetTexture: a pooled one may have had another.)
	i.full:SetTexture(file)
	i.full:SetTexCoord(0.08, 0.92, 0.92 - 0.84 * f, 0.92)
	i.full:SetHeight(max(1, px * f))
	i.full:SetDesaturated(dim)
	i.full:SetShown(f > 0)
	i.line:ClearAllPoints()
	i.line:SetPoint("BOTTOMLEFT", i, "BOTTOMLEFT", 0, max(0, px * f - 1))
	i.line:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", 0, max(0, px * f - 1))
	i.line:SetShown(f > 0 and f < 1)
	i.check:SetSize(max(14, floor(px * 0.36)), max(14, floor(px * 0.36)))
	i.check:SetShown(part ~= nil and f >= 1)
	for _, tex in ipairs(i.rim) do
		if rim then
			if ns.Host.Untrack then ns.Host.Untrack(tex) end
			tex:SetColorTexture(r, g, b, 1)
		else
			Paint(tex, "OFF", 0.6)
		end
	end
	i:Show()
	was.px, was.file, was.part, was.dim, was.r, was.g, was.b = px, file, part, dim, r, g, b
	was.epoch = epoch
end

-- An item's quality color; nil, and waited for on the doc, until the game has sent it.
local function RimOf(itemID, d)
	local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(itemID)
	if quality == nil then
		if d then d:Wait(itemID) end
		return nil
	end
	local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality)
	return ok and r and { r, g, b } or nil
end

-- A spec's name, icon file and quality edge.
local function ItemOf(o, d)
	if not o.itemID then return o.title or o.name, o.icon, nil end
	local name, icon = Doc.ItemName(o.itemID, d)
	return o.title or o.name or name, o.icon or icon, RimOf(o.itemID, d)
end

local function PartOf(o)
	if not o.need then return nil end
	return o.need > 0 and (o.held or 0) / o.need or 1
end

-- ---------------------------------------------------------------------------------------------
-- Placing
-- ---------------------------------------------------------------------------------------------

local function Took(d, h)
	d:Gap(h)
	d.marks[#d.marks + 1] = d.y
end

-- make(child): the frame. fill(f, spec, w, d): sets all of it for this spec, answers its height.
local function Piece(name, make, fill)
	Draw[name] = function(d, spec, x, y, w)
		local f = d:Take("look:" .. name, function() return make(d.child) end)
		f.spec, f.doc = spec, d
		f:SetPoint("TOPLEFT", d.child, "TOPLEFT", x, -y)
		f:SetWidth(w)
		local h = max(1, fill(f, spec, w, d))
		f:SetHeight(h)
		return f, h
	end
	Cards[name] = function(d, spec)
		local x = spec.indent or 0
		local f, h = Draw[name](d, spec, d.pad + x, d.y, d.width - d.pad * 2 - x)
		Took(d, h + (spec.gap or GAP))
		return f
	end
end

-- A doc that draws like `d` with the look's sizes: a row's right text ends inside its edge whatever coins it has, buttons are
-- the look's height, and one set in by 4 or less (RoutePage's, beside rows that aren't) stands under the text. Everything else
-- is d's own, and what a page keeps on it is kept on d: today's page draws on the same doc. One for each doc.
local fits = {}
function Cards.Fit(d)
	if rawget(d, "fitted") then return d end
	if fits[d] then return fits[d] end
	local bound = {}
	local f = { fitted = true }
	function f.Row(_, o, ...)
		local over = Over(o.right)
		if over > 0 then
			local copy = {}
			for k, v in pairs(o) do copy[k] = v end
			copy.trail = (tonumber(o.trail) or 0) + over
			o = copy
		end
		return d:Row(o, ...)
	end
	function f.Buttons(_, list, indent, opts)
		return d:Buttons(list, (indent or 0) > 4 and indent or 0, opts or FIT_BUTTONS)
	end
	setmetatable(f, { __index = function(_, key)
		local v = d[key]
		if type(v) ~= "function" then return v end
		local e = bound[key]
		if not e or e.v ~= v then
			e = { v = v, call = function(self, ...)
				if self == f then self = d end
				return v(self, ...)
			end }
			bound[key] = e
		end
		return e.call
	end, __newindex = function(_, key, value) d[key] = value end })
	fits[d] = f
	return f
end

function Cards.Row(d, list, columns, gap)
	gap = gap or GAP
	local shares = type(columns) == "table" and columns or nil
	local n = max(1, shares and #shares or columns or #list)
	local room, sum = d.width - d.pad * 2 - gap * (n - 1), 0
	for i = 1, n do sum = sum + (shares and shares[i] or 1) end
	for first = 1, #list, n do
		local x, tall, line = d.pad, 0, {}
		for i = first, min(first + n - 1, #list) do
			local w = floor(room * (shares and shares[i - first + 1] or 1) / sum)
			local f, h = Draw[list[i][1]](d, list[i][2], x, d.y, w)
			line[#line + 1], tall, x = f, max(tall, h), x + w + gap
		end
		for _, f in ipairs(line) do f:SetHeight(tall) end
		Took(d, tall + gap)
	end
end

local function MakePlain(child) return CreateFrame("Frame", nil, child) end

-- ---------------------------------------------------------------------------------------------
-- Card, title, facts, parts, poster
-- ---------------------------------------------------------------------------------------------

Piece("Card", function(child)
	local f = Cards.Box(MakePress(child))
	f.icon = MakeIcon(f)
	f.edge = f:CreateTexture(nil, "OVERLAY")
	f.edge:SetPoint("TOPLEFT")
	f.edge:SetPoint("BOTTOMLEFT")
	f.edge:SetWidth(3)
	Paint(f.edge, "ACCENT")
	f.title, f.right = Doc.Text(f, "body"), Doc.Text(f, "body", "RIGHT")
	f.sub, f.note = Doc.Text(f, "small"), Doc.Text(f, "small")
	return f
end, function(f, o, w, d)
	SetPress(f, o, d)
	f.edge:SetShown(o.picked == true)
	local title, icon, rim = ItemOf(o, d)
	local x, size = PAD, 0
	f.icon:ClearAllPoints()
	if icon or o.itemID then
		size = o.size or CARD_ICON
		SetIcon(f.icon, size, icon, PartOf(o), rim, o.dim)
		f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
		x = PAD + size + ICON_GAP
	else
		f.icon:Hide()
	end
	local inner = w - x - PAD
	local rw = 0
	if o.right and o.right ~= "" then rw = Room(f.right, o.right, inner) end
	local rh = Write(f.right, o.right, o.rightInk or "VALUE", w - PAD - rw, TOP, rw, "RIGHT")
	local y = TOP + max(rh, Write(f.title, title, o.titleInk or "VALUE", x, TOP, inner - (rw > 0 and rw + 8 or 0)))
	-- (The note at the end of the line under it, or a line of its own where the two don't fit on one.)
	local nw = 0
	if o.sub and o.sub ~= "" and o.note and o.note ~= "" and not (o.sub .. o.note):find("\n", 1, true) then
		nw = Need(f.note, o.note)
		if Need(f.sub, o.sub) + 8 + nw > inner then nw = 0 end
	end
	local sh = Write(f.sub, o.sub, o.subInk or "TEXT", x, y + LEAD, nw > 0 and inner - nw - 8 or inner)
	if nw > 0 then
		y = y + LEAD + max(sh, Write(f.note, o.note, o.noteInk or "TEXT", w - PAD - nw, y + LEAD, nw, "RIGHT"))
	else
		if sh > 0 then y = y + LEAD + sh end
		local nh = Write(f.note, o.note, o.noteInk or "TEXT", x, y + LEAD, inner)
		if nh > 0 then y = y + LEAD + nh end
	end
	local h = max(y, TOP + size)
	local bh = Flow(f, o.buttons, PAD, h + 4, w - PAD * 2, d)
	if bh > 0 then h = h + 4 + bh end
	return h + TOP
end)

local BLOCK_ICON, BLOCK_X, BLOCK_PAD = 16, 22, 4     -- a material's icon; where its words begin; its ground past it, and over and under

-- A material's ground: a light fill, dark on Blizzard Style's rock, where a pale one gets lost.
local function PaintGround(tex)
	if ns.Host.Blizzard and ns.Host.Blizzard() == true then
		if ns.Host.Untrack then ns.Host.Untrack(tex) end
		tex:SetColorTexture(0, 0, 0, 0.4)
	else
		Paint(tex, "VALUE", 0.1)
	end
end

-- Texts in one line, " · " between two, broken only between them: the next line begins with the one that doesn't fit whole.
-- (One wider than w by itself: Write wraps it.)
local function Lines(fs, parts, w)
	if not (parts and parts[1]) then return nil end
	local whole = table.concat(parts, " · ")
	if not parts[2] or Need(fs, whole) <= w then return whole end
	local lines, now = {}, nil
	for _, text in ipairs(parts) do
		local more = now and now .. " · " .. text or text
		if now and Need(fs, more) > w then
			lines[#lines + 1], now = now, text
		else
			now = more
		end
	end
	lines[#lines + 1] = now
	return table.concat(lines, "\n")
end

Piece("Material", function(child)
	local f = MakePress(child)
	-- (The mouse reaches as far as the ground.)
	f:SetHitRectInsets(-BLOCK_PAD, -BLOCK_PAD, 0, 0)
	f.ground = f:CreateTexture(nil, "BACKGROUND")
	for _, tex in ipairs({ f.ground, f.wash }) do
		tex:ClearAllPoints()
		tex:SetPoint("TOPLEFT", f, "TOPLEFT", -BLOCK_PAD, 0)
		tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", BLOCK_PAD, 0)
	end
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(BLOCK_ICON, BLOCK_ICON)
	f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -BLOCK_PAD)
	f.title, f.right, f.sub = Doc.Text(f, "body"), Doc.Text(f, "body", "RIGHT"), MakeSmall(f)
	return f
end, function(f, o, w, d)
	SetPress(f, o, d)
	PaintGround(f.ground)
	local title, icon = ItemOf(o, d)
	f.icon:SetTexture(icon or UNKNOWN)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- (The count on one line, whole; the name wraps before it.)
	local rw = Need(f.right, o.right)
	local rh = Write(f.right, o.right, o.rightInk or "VALUE", w - rw, BLOCK_PAD, rw, "RIGHT")
	local y = BLOCK_PAD + max(rh, Write(f.title, title, o.titleInk or "VALUE", BLOCK_X, BLOCK_PAD, w - BLOCK_X - (rw > 0 and rw + 8 or 0)))
	local sh = Write(f.sub, Lines(f.sub, o.parts, w - BLOCK_X), o.partsInk or "TEXT", BLOCK_X, y + LEAD, w - BLOCK_X)
	if sh > 0 then y = y + LEAD + sh end
	return max(y, BLOCK_PAD + BLOCK_ICON) + BLOCK_PAD
end)

Piece("Title", function(child)
	local f = MakePlain(child)
	f.label, f.title, f.right = MakeSmall(f), Cards.Big(f, 15), Cards.Big(f, 13, "RIGHT")
	return f
end, function(f, o, w)
	local y = Write(f.label, o.label, "LABEL", 0, 0, w)
	if y > 0 then y = y + LEAD end
	local px, rpx, rw = o.px or 15, o.rightPx or 13, 0
	if o.right and o.right ~= "" then
		SetBig(f.right, rpx)
		rw = Room(f.right, o.right, w)
	end
	-- (The smaller of the two a little lower: both stand on one line of writing.)
	local lower = floor(math.abs(px - rpx) * 0.8 + 0.5)
	local ty, ry = rw > 0 and px < rpx and lower or 0, px > rpx and lower or 0
	local rh = Write(f.right, o.right, o.rightInk or "VALUE", w - rw, y + ry, rw, "RIGHT")
	local h = WriteBig(f.title, o.title, o.ink or "TITLE", 0, y + ty, w - (rw > 0 and rw + 12 or 0), px > 15 and { px, 15 } or { px, 13 })
	return y + max(ty + h, rw > 0 and ry + rh or 0)
end)

local CHOICE_GAP, TITLE_GAP, APART = 2, 12, 16     -- within a choice; between a title and its choice; before what is at the right end

Piece("Strip", function(child)
	local f = MakePlain(child)
	f.title, f.link = Cards.Big(f, 15), MakeButton(f)
	return f
end, function(f, o, w, d)
	local px, line, right = o.px or 15, FIT_BUTTONS.height, o.room or 0
	f.link:SetShown(o.link ~= nil)
	if o.link then
		SetButton(f.link, o.link, d, w)
		f.link:ClearAllPoints()
		f.link:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
		right, line = f.link:GetWidth(), max(line, f.link:GetHeight())
	end
	local free = w - (right > 0 and right + APART or 0)
	-- (Placed twice: first for how wide the choice is.)
	local _, cw = Flow(f, o.choice, 0, 0, w, d, CHOICE_GAP)
	SetBig(f.title, px)
	local tw = Wide(f.title, o.title)
	local x = tw + TITLE_GAP
	local beside = cw > 0 and x + cw <= free
	local sizes, y = px > 13 and { px, 13 } or { px }, 0
	-- (A word of the title wider than what the right end leaves: the title under that, across the page.)
	if right > 0 and not beside then
		SetBig(f.title, sizes[#sizes])
		for word in o.title:gmatch("%S+") do
			if Wide(f.title, word) > free then y = line + 4 end
		end
		if y > 0 then free = w end
	end
	local h = WriteBig(f.title, o.title, o.ink or "TITLE", 0, y, beside and tw + 2 or free, sizes)
	if y == 0 and h < line then
		f.title:ClearAllPoints()
		f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -floor((line - h) / 2))
	end
	y = max(line, y + h)
	if beside then
		Flow(f, o.choice, x, 0, free - x, d, CHOICE_GAP)
		return y
	end
	local ch = Flow(f, o.choice, 0, y + 4, w, d, CHOICE_GAP)
	return ch > 0 and y + 4 + ch or y
end)

local function MakeFact(f) return { label = Doc.Text(f, "small"), value = Doc.Text(f, "head"),
	Show = function(self) self.label:Show() self.value:Show() end,
	Hide = function(self) self.label:Hide() self.value:Hide() end } end

local function WriteFacts(f, facts, x, y, w)
	local n, tall = facts and #facts or 0, 0
	-- (Each column as wide as its longer text, the rest shared out; all alike where that doesn't fit.)
	local wide, spare, equal = {}, w - 12 * (n - 1), n > 0 and floor((w - 12 * (n - 1)) / n) or 0
	for i = 1, n do
		local e = Sub(f, "facts", i, MakeFact)
		wide[i] = max(Need(e.label, facts[i][1]), Need(e.value, facts[i][2]))
		spare = spare - wide[i]
	end
	for i = 1, n do wide[i] = spare >= 0 and wide[i] + floor(spare / n) or equal end
	-- (All labels first: the figures stand on one line whatever a label wraps to.)
	local at = x
	for i = 1, n do
		tall = max(tall, Write(f.facts[i].label, facts[i][1], "LABEL", at, y, wide[i]))
		at = at + wide[i] + 12
	end
	local h = 0
	at = x
	for i = 1, n do
		h = max(h, Write(f.facts[i].value, facts[i][2], facts[i][3] or "VALUE", at, y + tall + LEAD, wide[i]))
		at = at + wide[i] + 12
	end
	Rest(f, "facts", n)
	return n > 0 and tall + LEAD + h or 0
end

Piece("Facts", MakePlain, function(f, o, w) return WriteFacts(f, o.facts, 0, 0, w) end)

local function MakeCell(f)
	local b = MakePress(f)
	b.icon = MakeIcon(b)
	b.icon:SetPoint("TOP", b, "TOP", 0, -4)
	b.amount, b.name, b.word = Doc.Text(b, "body", "CENTER"), Doc.Text(b, "small", "CENTER"), Doc.Text(b, "small", "CENTER")
	return b
end

local function WriteParts(f, parts, x, y, w, d)
	local n = parts and #parts or 0
	local per = max(1, floor(w / PART_CELL))
	local cw, top = floor(w / per), y
	for first = 1, n, per do
		local tall = 0
		for i = first, min(first + per - 1, n) do
			local o, b = parts[i], Sub(f, "cells", i, MakeCell)
			local name, icon, rim = ItemOf(o, d)
			SetPress(b, o.tip and o or { tip = o.itemID and Doc.ItemTip(o.itemID) or nil, onClick = o.onClick, link = o.link, shift = o.shift,
				rightClick = o.rightClick }, d)
			SetIcon(b.icon, PART_ICON, icon, PartOf(o), rim)
			local amount = o.amount or (o.need and ("%d / %d"):format(o.held or 0, o.need)) or nil
			local h = 4 + PART_ICON + 4
			h = h + Write(b.amount, amount, o.amountInk or (o.done and "GOOD") or "VALUE", 2, h, cw - 4, "CENTER")
			h = h + Write(b.name, name, "TEXT", 2, h, cw - 4, "CENTER")
			h = h + Write(b.word, o.word, "LABEL", 2, h, cw - 4, "CENTER")
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", f, "TOPLEFT", x + (i - first) * cw, -y)
			b:SetSize(cw, h + 4)
			tall = max(tall, h + 4)
		end
		y = y + tall + 6
	end
	Rest(f, "cells", n)
	return n > 0 and y - top - 6 or 0
end

Piece("Parts", MakePlain, function(f, o, w, d) return WriteParts(f, o.parts, 0, 0, w, d) end)

Piece("Poster", function(child)
	local f = Cards.Box(MakePress(child))
	f.icon = MakeIcon(f)
	f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -PAD)
	f.label, f.title, f.sub, f.note = MakeSmall(f), Cards.Big(f, 18), MakeSmall(f), Doc.Text(f, "body")
	return f
end, function(f, o, w, d)
	SetPress(f, o, d)
	local title, icon, rim = ItemOf(o, d)
	local size = o.size or POSTER_ICON
	SetIcon(f.icon, size, icon, PartOf(o), rim)
	local x, y, across = PAD + size + PAD, PAD, w - PAD * 2
	local inner = w - x - PAD
	y = y + Write(f.label, o.label, "LABEL", x, y, inner) + LEAD
	y = y + WriteBig(f.title, title, "TITLE", x, y, inner, o.large == false and { 15, 13 } or { 18, 15 })
	local sh = Write(f.sub, o.sub, "TEXT", x, y + LEAD, inner)
	if sh > 0 then y = y + LEAD + sh end
	if o.under then y = max(y, PAD + size) end
	local fh = WriteFacts(f, o.facts, o.under and PAD or x, y + POSTER_GAP, o.under and across or inner)
	if fh > 0 then y = y + POSTER_GAP + fh end
	y = max(y, PAD + size)
	local nh = Write(f.note, o.note, o.noteInk or "WARN", PAD, y + POSTER_GAP, across)
	if nh > 0 then y = y + POSTER_GAP + nh end
	local ph = WriteParts(f, o.parts, PAD, y + POSTER_GAP, across, d)
	if ph > 0 then y = y + POSTER_GAP + ph end
	return y + POSTER_GAP
end)

-- ---------------------------------------------------------------------------------------------
-- The road
-- ---------------------------------------------------------------------------------------------

local STOP, COLUMN, ICON, SEGMENT, LINE = 40, 48, 28, 20, 14     -- a stop's least width, then heights
local STEM, NOW_ROOM = 16, 52     -- a cost column's width; a stop at least this wide may say Now
local TICK_GAP = 6                -- the least room between two skills under the road

local function StopTip(stop)
	return function(tip)
		if stop.gap then
			tip:SetText(L["No Recipe Gives Skill Here"])
			tip:AddLine(L["Skill %s"]:format(("%d-%d"):format(stop.from, stop.to)), 1, 1, 1)
			return
		end
		local v = stop.view
		tip:SetText(stop.name)
		tip:AddLine(L["Step %d of %d"]:format(v.index or 0, v.count or 0) .. " · " .. L["Skill %s"]:format(("%d-%d"):format(stop.from, stop.to)), 1, 1, 1)
		tip:AddLine(stop.costLabel .. ": " .. (stop.cost and Money(stop.cost) or L["No Price Yet"]), 1, 1, 1)
		if v.badge then tip:AddLine(v.badge == "trainer" and L["Learn at Trainer"] or (v.badge == "pattern" and L["Pattern"]) or L["Quest"], 1, 1, 1) end
	end
end

local function MakeStop(f)
	local b = MakePress(f)
	b.column, b.segment = MakeFill(b), MakeFill(b)
	b.segment:SetHeight(SEGMENT)
	b.icon = MakeIcon(b)
	b.number, b.tick = Doc.Text(b, "body", "CENTER"), Doc.Text(b, "small")
	return b
end

local function MakeFlag(f)
	local b = MakePress(f)
	b.text = Doc.Text(b, "small")
	b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
	b.text:SetWordWrap(false)
	b.pole = MakeFill(b)
	b.pole:SetWidth(1)
	return b
end

-- The stops' and flags' presses: set on every draw, also when the layout is kept.
local function RoadPresses(f, o, d)
	for i, stop in ipairs(o.road.stops) do
		SetPress(f.stops[i], { tip = StopTip(stop), onClick = o.onPick and not stop.gap and function() o.onPick(stop) end or nil }, d)
	end
	for i, e in ipairs(f.placed) do
		local flag = e.flag and o.road.flags[e.flag] or nil
		SetPress(f.flags[i], flag and { onClick = o.onFlag and function() o.onFlag(flag) end or nil, tip = function(tip)
			tip:SetText(flag.text)
			tip:AddLine(L["Skill %d"]:format(flag.at), 1, 1, 1)
			if flag.where then tip:AddLine(flag.where, 1, 1, 1, true) end
		end } or nil, d)
	end
end

local function RoadKey(road, w)
	local top = road.highestAt and road.stops[road.highestAt]
	local k = { epoch, w, tostring(road.today), tostring(road.highestAt), top and top.name or "", top and top.costAH and "e" or "" }
	for _, s in ipairs(road.stops) do
		k[#k + 1] = table.concat({ s.from, s.to, tostring(s.cost), tostring(s.icon), tostring(s.label), s.picked and "p" or "", s.now and "n" or "", s.done and "d" or "", s.gap and "g" or "" }, ",")
	end
	for _, e in ipairs(road.flags) do k[#k + 1] = table.concat({ e.before, e.text or "", e.amount or "" }, ",") end
	return table.concat(k, ";")
end

Piece("Road", function(child)
	local f = MakePlain(child)
	f.stops, f.flags, f.placed = {}, {}, {}
	f.last, f.foot, f.gaps = MakeSmall(f), MakeSmall(f), MakeSmall(f)
	return f
end, function(f, o, w, d)
	local road = o.road
	local key = RoadKey(road, w)
	if f.key == key then
		RoadPresses(f, o, d)
		return f.high
	end
	f.key = nil
	local n = #road.stops
	if n == 0 then
		Rest(f, "stops", 0)
		Rest(f, "flags", 0)
		wipe(f.placed)
		f.last:Hide()
		f.foot:Hide()
		f.gaps:Hide()
		return 1
	end
	local rows = ceil(n / max(1, floor(w / STOP)))
	local per = ceil(n / rows)

	-- Where each stop is: the least width each, the rest by the skill it gives.
	local left, wide, rowOf = {}, {}, {}
	for row = 1, rows do
		local a, b = (row - 1) * per + 1, min(row * per, n)
		local sum, x = 0, 0
		for i = a, b do sum = sum + max(1, road.stops[i].to - road.stops[i].from) end
		local spare = max(0, w - STOP * (b - a + 1))
		for i = a, b do
			left[i], rowOf[i] = x, row
			wide[i] = STOP + spare * max(1, road.stops[i].to - road.stops[i].from) / sum
			x = x + wide[i]
		end
	end

	-- The flags: Current, and the ranks; their words from right to left, a line higher when one would run into another.
	wipe(f.placed)
	local function Flag(e, before, share)
		local i = min(max(1, before), n)
		e.x, e.row = left[i] + wide[i] * (before > n and 1 or share or 0), rowOf[i]
		f.placed[#f.placed + 1] = e
	end
	if road.today then
		local before, share = n + 1, nil
		for i = n, 1, -1 do
			local s = road.stops[i]
			if road.today < s.to then before, share = i, max(0, road.today - s.from) / max(1, s.to - s.from) end
		end
		Flag({ text = L["Current: %d"]:format(road.today), ink = "ACCENT" }, before, share)
	end
	for i, e in ipairs(road.flags) do
		Flag({ flag = i, text = e.amount and (e.text .. " · " .. e.amount) or e.text, ink = "LABEL" }, e.before)
	end
	table.sort(f.placed, function(a, b)
		if a.row ~= b.row then return a.row < b.row end
		if a.x ~= b.x then return a.x > b.x end
		return (a.flag or 0) < (b.flag or 0)
	end)
	local lines, taken = {}, {}
	for i, e in ipairs(f.placed) do
		local b = Sub(f, "flags", i, MakeFlag)
		e.w = min(w - 4, Need(b.text, e.text))
		e.left = e.x + 4
		if e.left + e.w > w then e.left = max(0, e.x - 4 - e.w) end
		local level = 1
		taken[e.row] = taken[e.row] or {}
		while true do
			local free = true
			for _, t in ipairs(taken[e.row][level] or {}) do
				if e.left < t.left + t.w + 8 and t.left < e.left + e.w + 8 then free = false end
			end
			if free then break end
			level = level + 1
		end
		taken[e.row][level] = taken[e.row][level] or {}
		table.insert(taken[e.row][level], e)
		e.level = level
		lines[e.row] = max(lines[e.row] or 0, level)
	end
	Rest(f, "flags", #f.placed)

	-- Everything in its place.
	local y, topOf, tall = 0, {}, COLUMN + 4 + ICON + 4 + SEGMENT + LINE
	for row = 1, rows do
		topOf[row] = y + (lines[row] or 0) * LINE + 4
		y = topOf[row] + tall + 10
	end
	-- (The skills under the stops, from the road's end back: one without room before the next number shown is left out, never
	-- the end's own. All in the small font, so f.last measures them.)
	local ticks, edge, edgeRow = {}, w - Wide(f.last, tostring(road.to)), rows
	for i = n, 1, -1 do
		local text = tostring(road.stops[i].from)
		if rowOf[i] ~= edgeRow or left[i] + Wide(f.last, text) + TICK_GAP <= edge then
			ticks[i], edge, edgeRow = text, left[i], rowOf[i]
		end
	end
	for i, s in ipairs(road.stops) do
		local b = Sub(f, "stops", i, MakeStop)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", left[i], -topOf[rowOf[i]])
		b:SetSize(wide[i], tall)
		local fade = s.done and 0.35 or 1
		local tallest = i == road.highestAt
		if s.cost and s.cost > 0 and (road.highest or 0) > 0 then
			b.column:ClearAllPoints()
			b.column:SetPoint("BOTTOM", b, "TOP", 0, -COLUMN)
			b.column:SetSize(STEM, max(2, COLUMN * s.cost / road.highest))
			Paint(b.column, tallest and "WARN" or (s.picked and "ACCENT") or "LABEL", fade)
			b.column:Show()
		else
			b.column:Hide()
		end
		b.icon:ClearAllPoints()
		if s.gap then
			b.icon:Hide()
		else
			SetIcon(b.icon, ICON, s.icon, nil, nil, s.done)
			b.icon:SetPoint("TOP", b, "TOP", 0, -(COLUMN + 4))
		end
		local down = COLUMN + 4 + ICON + 4
		b.segment:ClearAllPoints()
		b.segment:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -down)
		b.segment:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -down)
		Paint(b.segment, s.picked and "ACCENT" or (s.gap and "OFF") or "LABEL", s.picked and 0.4 or 0.2 * fade)
		local number = s.gap and "-" or s.label
		if s.now and not s.gap and wide[i] > NOW_ROOM then
			local now = s.label .. " · " .. L["Now"]
			if Wide(b.number, now) + 2 <= wide[i] then number = now end
		end
		Write(b.number, number, s.done and not s.picked and "OFF" or "VALUE", 0, down + 3, wide[i], "CENTER")
		Write(b.tick, ticks[i], "LABEL", 0, down + SEGMENT + 2, 40)
	end
	Rest(f, "stops", n)
	for i, e in ipairs(f.placed) do
		local b = f.flags[i]
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", e.left, -(topOf[e.row] - 4 - e.level * LINE))
		b:SetSize(e.w, LINE)
		b.text:SetWidth(e.w)
		b.text:SetText(e.text)
		b.text:SetTextColor(InkOf(e.ink))
		b.pole:ClearAllPoints()
		b.pole:SetPoint("TOP", b, "TOPLEFT", min(e.x, w - 1) - e.left, 0)
		b.pole:SetHeight(e.level * LINE + 4 + tall - LINE)
		Paint(b.pole, e.ink, 0.8)
	end
	-- (Where the road ends, right under its last stop's end; then the largest cost, by its name.)
	Write(f.last, tostring(road.to), "LABEL", w - 40, topOf[rows] + tall - LINE + 2, 40, "RIGHT")
	local top = road.highestAt and road.stops[road.highestAt]
	local text = top and ((top.costAH and L["Largest Cost (Estimate)"] or L["Largest Cost"]) .. ": " .. top.name .. " · " .. Money(top.cost)) or nil
	y = y + Write(f.foot, text, "WARN", 0, y - 4, w)
	-- (The skills no recipe covers: a stop there has a dash alone.)
	local gaps = {}
	for _, s in ipairs(road.stops) do if s.gap then gaps[#gaps + 1] = ("%d-%d"):format(s.from, s.to) end end
	y = y + Write(f.gaps, gaps[1] and L["No Recipe Gives Skill Here"] .. " · " .. L["Skill %s"]:format(table.concat(gaps, ", ")) or nil, "WARN", 0, y - 4, w)
	f.high, f.key = y, key
	RoadPresses(f, o, d)
	return y
end)

-- ---------------------------------------------------------------------------------------------
-- The chance of a point: graph, blocks
-- ---------------------------------------------------------------------------------------------

local function BandAt(view, s)
	local color
	for _, band in ipairs(view.bands) do if s >= band[2] then color = band[1] end end
	return color
end

local function Past(view, s) return view.today ~= nil and s < view.today end

local function ViewKey(o, w, high)
	local v = o.view
	local k = { epoch, w, high, v.lo, v.from, v.to, tostring(v.today), o.reach or "", o.label or "", o.at and "a" or "" }
	for _, b in ipairs(v.bands) do k[#k + 1] = b[1] .. ":" .. b[2] end
	for _, e in ipairs(v.points) do k[#k + 1] = ("%.3f"):format(e.p) end
	return table.concat(k, ";")
end

local SLICE = 6                    -- the widest a column of the plot gets: a wider point is drawn in several
local ARROW_W, ARROW_H = 10, 9     -- the arrow under the plot at the current skill

local function MakePlot(f)
	f.plot = CreateFrame("Frame", nil, f)
	f.base, f.reach = MakeFill(f), MakeFill(f)
	f.reachText = Doc.Text(f, "small", "CENTER")
	Paint(f.base, "OFF", 0.6)
	Paint(f.reach, "ACCENT", 0.9)
	-- (Its head is Doc's chevron turned up, its shaft from right under the point down.)
	local arrow = CreateFrame("Frame", nil, f)
	arrow:SetSize(ARROW_W, ARROW_H)
	arrow.head, arrow.shaft = arrow:CreateTexture(nil, "OVERLAY"), MakeFill(arrow)
	arrow.head:SetPoint("TOPLEFT", arrow, "TOPLEFT", 0, 0)
	arrow.head:SetSize(ARROW_W, 5)
	arrow.head:SetTexture(Doc.CHEVRON)
	arrow.head:SetTexCoord(0, 1, 1, 0)
	ns.Host.Tint(arrow.head, "VALUE", 1, true)
	arrow.shaft:SetPoint("BOTTOM", arrow, "BOTTOM", 0, 0)
	arrow.shaft:SetSize(2, ARROW_H - 2)
	Paint(arrow.shaft, "VALUE")
	arrow:Hide()
	f.arrow = arrow
end

local function PlotFill(f) return f.plot:CreateTexture(nil, "ARTWORK") end
local function PlotTop(f) return f.plot:CreateTexture(nil, "OVERLAY") end

-- The columns from y down, with the bands' words over them and the skills under them; answers the height.
local function WritePlot(f, o, w, y, high)
	local v = o.view
	local n, top = #v.points, y
	local cw = w / n
	local function X(s) return max(0, min(n, s - v.lo)) * cw end
	-- (A word only where its band has room for it: its number under the graph is always there, the marker says the word.)
	local words = 0
	for i, band in ipairs(v.bands) do
		local a, b = X(band[2]), X(v.bands[i + 1] and v.bands[i + 1][2] or v.lo + n)
		local fs = Sub(f, "words", i, MakeSmall)
		words = i
		if Wide(fs, BANDS[band[1]]) + 4 <= b - a then Write(fs, BANDS[band[1]], band[1], a, y, b - a) else fs:Hide() end
	end
	Rest(f, "words", words)
	if words > 0 then y = y + LINE end
	f.plot:ClearAllPoints()
	f.plot:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
	f.plot:SetSize(w, high)
	-- (One shape at any width: a wide point in an odd number of slices, side by side. The middle one is as high as its
	-- chance, the others on the line to the next point's middle; flat before the first middle and after the last.)
	local k = ceil(cw / SLICE)
	if k > 1 and k % 2 == 0 then k = k + 1 end
	local sw, slices = cw / k, 0
	local function P(i) return max(0, min(1, v.points[i].p)) end
	for i, e in ipairs(v.points) do
		local ink, past = BandAt(v, e.s) or "LABEL", Past(v, e.s)
		local p, before, after = P(i), P(max(1, i - 1)), P(min(n, i + 1))
		for j = 1, k do
			-- (How far the slice's middle is from the point's, in points.)
			local off = (j - 0.5) / k - 0.5
			local h = max(1, high * (p + ((off < 0 and before or after) - p) * math.abs(off)))
			local x = (i - 1) * cw + (j - 1) * sw
			slices = slices + 1
			local col, cap = Sub(f, "cols", slices, PlotFill), Sub(f, "caps", slices, PlotTop)
			col:ClearAllPoints()
			col:SetPoint("BOTTOMLEFT", f.plot, "BOTTOMLEFT", x, 0)
			col:SetSize(sw, h)
			Paint(col, ink, past and 0.35 * 0.45 or 0.45)
			cap:ClearAllPoints()
			cap:SetPoint("BOTTOMLEFT", f.plot, "BOTTOMLEFT", x, max(0, h - 4))
			cap:SetSize(sw, min(4, h))
			Paint(cap, ink, past and 0.35 or 1)
		end
	end
	Rest(f, "cols", slices)
	Rest(f, "caps", slices)
	y = y + high
	f.base:ClearAllPoints()
	f.base:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
	f.base:SetSize(w, 1)
	-- The skills under it, those that matter first; one that would run into another is left out. Not a band's: without its
	-- number its color would say it alone, so it goes on a line of its own under them. (One that began before the graph has
	-- no place on it.) The current skill's arrow stands over them all, its middle right at the skill whatever its word had to
	-- do: up to half of it past the graph's side, in the page's margin or the room between two pieces.
	local marks, used, said, shown, lines = {}, {}, {}, 0, 1
	if v.today and v.today >= v.lo and v.today < v.lo + n then
		marks[1] = { v.today, L["Current"], "VALUE" }
		f.arrow:ClearAllPoints()
		f.arrow:SetPoint("TOPLEFT", f, "TOPLEFT", X(v.today) - ARROW_W / 2, -(y + 2))
		f.arrow:Show()
		y = y + ARROW_H
	else
		f.arrow:Hide()
	end
	marks[#marks + 1] = { v.from }
	marks[#marks + 1] = { v.to }
	for _, band in ipairs(v.bands) do
		if band[2] >= v.lo and band[2] <= v.lo + n then marks[#marks + 1] = { band[2], must = true } end
	end
	marks[#marks + 1] = { v.lo }
	marks[#marks + 1] = { v.lo + n }
	for _, m in ipairs(marks) do
		local text = m[2] or tostring(m[1])
		if not said[text] then
			local fs = Sub(f, "axis", shown + 1, MakeSmall)
			local tw = Wide(fs, text) + 2
			local a = max(0, min(w - tw, X(m[1]) - tw / 2))
			local row, free = 0, nil   -- luacheck: ignore 311/free
			repeat
				row, free = row + 1, true
				for _, t in ipairs(used) do
					if t[3] == row and a < t[1] + t[2] + 4 and t[1] < a + tw + 4 then free = false end
				end
			until free or not m.must
			if free then
				shown, said[text] = shown + 1, true
				used[shown], lines = { a, tw, row }, max(lines, row)
				Write(fs, text, m[3] or "LABEL", a, y + 3 + (row - 1) * LINE, tw, "CENTER")
			end
		end
	end
	Rest(f, "axis", shown)
	y = y + lines * LINE + 2
	local a, b = X(v.from), X(v.to)
	f.reach:ClearAllPoints()
	f.reach:SetPoint("TOPLEFT", f, "TOPLEFT", a, -(y + 1))
	f.reach:SetSize(max(2, b - a), 2)
	y = y + 5
	local tw = o.reach and min(w, Wide(f.reachText, o.reach) + 2) or 0
	y = y + Write(f.reachText, o.reach, "ACCENT", max(0, min(w - tw, (a + b) / 2 - tw / 2)), y, tw, "CENTER")
	return y - top
end

-- The words for one skill, over a graph or the blocks: its chance large, the skill with its band, the crafts from there and
-- how many a point takes.
local function MakeHead(f)
	f.label = MakeSmall(f)
	f.num, f.head, f.line, f.each = Cards.Big(f, 18), Doc.Text(f, "body"), MakeSmall(f), MakeSmall(f)
	f.num:SetWordWrap(false)
	f.head:SetWordWrap(false)
end

-- Their places; answers where what follows begins.
local function PlaceHead(f, o, w)
	local y = Write(f.label, o.label, "LABEL", 0, 0, w)
	if y > 0 then y = y + 2 end
	-- (As wide as the widest chance, so the words beside it stay put while the marker moves.)
	local room = max(Wide(f.num, "88.8%"), Wide(f.num, "100%")) + 14
	f.num:ClearAllPoints()
	f.num:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
	f.head:ClearAllPoints()
	f.head:SetPoint("TOPLEFT", f, "TOPLEFT", room, -(y + 2))
	-- (Never past the piece: on its one line the game cuts what doesn't fit. Never 0, which would be no width at all.)
	f.head:SetWidth(max(1, w - room))
	f.head:SetTextColor(InkOf("TITLE"))
	f.num:SetTextColor(InkOf("VALUE"))
	f.num:Show()
	f.head:Show()
	-- (Room for the longest either of them gets, so nothing under them moves with the marker. What they say is Say's.)
	local down = y + 18
	down = down + Write(f.line, ns.Plural(888, "To Skill %d: About %d Craft", "To Skill %d: About %d Crafts"):format(888, 888), "TEXT", room, down, w - room) + 2
	local long = max(Write(f.each, L["About %.1f Crafts per Point"]:format(88.8), "TEXT", room, down, w - room),
		Write(f.each, L["Gray: it gives no more points."], "TEXT", room, down, w - room))
	return max(y + 46, down + long + 4)
end

-- Whether today's skill is one of the view's points.
local function Inside(v) return v.today ~= nil and v.today >= v.lo and v.today < v.lo + #v.points end

-- What they say at a skill (the nearest there is); answers that skill and its point.
local function Say(f, s)
	local o = f.spec
	local v = o.view
	s = max(v.lo, min(v.lo + #v.points - 1, s))
	local e, band = v.points[s - v.lo + 1], BandAt(v, s)
	f.num:SetText(Doc.Pct(e.p))
	f.head:SetText((s == v.today and L["Current: %d"] or L["Skill %d"]):format(s) .. (band and " · " .. BANDS[band] or ""))
	local text, each
	if o.at then text, each = o.at(s) end
	-- (Only one of them: on the first line.)
	f.line:SetText(text or each or "")
	f.each:SetText(text and each or "")
	return s, e
end

-- The marker at a skill, and what the graph says there. Nothing else of the graph changes.
local function Move(f, at)
	local s, e = Say(f, at)
	local v = f.spec.view
	f.at = s
	f.marker:ClearAllPoints()
	f.marker:SetPoint("BOTTOM", f.plot, "BOTTOMLEFT", (s - v.lo + 0.5) * f.plot:GetWidth() / #v.points, 0)
	f.dot:ClearAllPoints()
	f.dot:SetPoint("CENTER", f.marker, "BOTTOM", 0, f.plotHigh * max(0, min(1, e.p)))
	f.flag:SetText(tostring(s))
end

-- The skill point under the mouse, or nil while the graph has no place yet.
local function UnderMouse(f)
	local left, w = f.plot:GetLeft(), f.plot:GetWidth()
	if not left or not w or w <= 0 then return nil end
	local v, x = f.spec.view, InputUtil.GetCursorPosition(f.plot)
	local n = #v.points
	return v.lo + max(0, min(n - 1, floor((x - left) / w * n)))
end

Piece("Graph", function(child)
	local f = MakePlain(child)
	MakePlot(f)
	MakeHead(f)
	f.marker = CreateFrame("Frame", nil, f.plot)
	f.marker:SetSize(12, 1)
	f.pole = f.marker:CreateTexture(nil, "OVERLAY", nil, 1)
	f.pole:SetPoint("BOTTOM", f.marker, "BOTTOM", 0, 0)
	f.pole:SetWidth(2)
	f.dot = f.marker:CreateTexture(nil, "OVERLAY", nil, 2)
	f.dot:SetSize(9, 9)
	Paint(f.pole, "VALUE", 0.9)
	Paint(f.dot, "ACCENT")
	f.flag = Doc.Text(f.marker, "small", "CENTER")
	f.flag:SetPoint("BOTTOM", f.pole, "TOP", 0, 1)
	-- (A controller has the buttons for it.)
	if ns.Pad and ns.Pad.Skip then ns.Pad.Skip(f.plot) end
	-- The drag: from a press of the left button until it is let go, wherever that is, or the graph hides. A redraw hides it
	-- too, for an instant: f.held says which graph was dragged and when, and the fill takes the drag up again.
	local plot = f.plot
	plot:EnableMouse(true)
	local dragging = false
	local function Stop()
		dragging = false
		plot:SetScript("OnUpdate", nil)
	end
	local function Follow()
		if not IsMouseButtonDown("LeftButton") then return Stop() end
		local s = UnderMouse(f)
		if s and s ~= f.at then
			f.moved = true
			Move(f, s)
		end
	end
	function f.Drag()
		dragging = true
		plot:SetScript("OnUpdate", Follow)
	end
	plot:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		local s = UnderMouse(f)
		if not s then return end
		f.moved = true
		Move(f, s)
		f.Drag()
	end)
	plot:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then Stop() end end)
	plot:SetScript("OnHide", function()
		f.held = dragging and { key = f.key, id = f.id, at = GetTime() } or nil
		Stop()
	end)
	return f
end, function(f, o, w)
	local v, high = o.view, o.high or GRAPH
	local key = ViewKey(o, w, high)
	-- (Hidden and drawn again in the same frame, the same step and figures, the button still down: the same drag.)
	local held = f.held
	f.held = nil
	local same = held ~= nil and held.key == key and held.id == o.id and held.at == GetTime()
	local inside = Inside(v)
	local start = inside and v.today or v.from
	local function To(s) return function()
		f.moved = true
		Move(f, type(s) == "function" and s() or s)
	end end
	local list = { { text = "-1", onClick = To(function() return f.at - 1 end) }, { text = "+1", onClick = To(function() return f.at + 1 end) },
		{ text = L["Step Start"], onClick = To(v.from) } }
	-- (Current: a marker nobody moved, so it goes on with the skill.)
	if inside then list[4] = { text = L["Current"], onClick = function()
		f.moved = false
		Move(f, v.today)
	end } end
	local fresh = f.key ~= key
	if fresh then
		f.key = nil
		f.top = PlaceHead(f, o, w)
	end
	local bh = Flow(f, list, 0, f.top, w)
	if fresh then
		local y = f.top + bh + 8 + LINE
		f.high = y + WritePlot(f, o, w, y, high)
		f.plotHigh = high
		-- (Over the bands' words when they are there.)
		f.pole:SetHeight(high + (#v.bands > 0 and LINE or 0))
		f.flag:SetTextColor(InkOf("VALUE"))
		f.key = key
	end
	-- (Another step, or a marker nobody moved: where the player is.)
	if f.id ~= o.id or not f.at then f.id, f.moved = o.id, false end
	Move(f, f.moved and f.at or start)
	if same and IsMouseButtonDown("LeftButton") then f.Drag() end
	return f.high
end)

local BLOCK, CELL = 22, 30     -- a block's side, and the room it has across with its chance under it

local function MakeUnder(f) return Doc.Text(f, "small", "CENTER") end
local function MakeCover(f) return f:CreateTexture(nil, "ARTWORK", nil, 1) end

-- A chance as a whole percent: never 100 for one that isn't sure, nor 0 for one there is.
local function WholePct(p)
	local n = floor(p * 100 + 0.5)
	if p < 1 then n = min(99, n) end
	if p > 0 then n = max(1, n) end
	return L["%d%%"]:format(min(100, n))
end

-- The block of a skill edged, and what is said over them for it. Nothing else changes.
local function Choose(f, at)
	local s = Say(f, at)
	local spot = f.spots[s - f.spec.view.from + 1]
	f.at = s
	f.mark:ClearAllPoints()
	f.mark:SetPoint("TOPLEFT", f, "TOPLEFT", spot[1] - 2, -(spot[2] - 2))
	f.mark:Show()
end

Piece("Blocks", function(child)
	local f = MakePlain(child)
	f.legend, f.reachText, f.spots = MakeSmall(f), Doc.Text(f, "small"), {}
	MakeHead(f)
	-- (The edge of the block chosen: four lines of 2.)
	f.mark = CreateFrame("Frame", nil, f)
	f.mark:SetSize(BLOCK + 4, BLOCK + 4)
	for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local line = f.mark:CreateTexture(nil, "OVERLAY")
		line:SetPoint(side[1])
		line:SetPoint(side[2])
		if side[1]:sub(1, 3) == side[2]:sub(1, 3) then line:SetHeight(2) else line:SetWidth(2) end
		Paint(line, "VALUE", 0.9)
	end
	return f
end, function(f, o, w, d)
	local v = o.view
	local key = ViewKey(o, w, 0)
	local fresh = f.key ~= key
	if fresh then
		f.key, f.top = nil, 0
		if o.at then
			f.top = PlaceHead(f, o, w)
		else
			for _, part in ipairs({ f.label, f.num, f.head, f.line, f.each, f.mark }) do part:Hide() end
		end
	end
	-- (Another step, or no block pressed: where the player is, else the step's start.)
	local function Stand()
		if not o.at or v.to <= v.from then return end
		if f.id ~= o.id or not f.at then f.id, f.moved = o.id, false end
		local today = v.today and v.today >= v.from and v.today < v.to and v.today or v.from
		Choose(f, f.moved and max(v.from, min(v.to - 1, f.at)) or today)
	end
	if not fresh then
		Stand()
		return f.high
	end
	local y = f.top
	local rh = Write(f.reachText, o.reach, "ACCENT", 0, y, w)
	if rh > 0 then y = y + rh + 4 end
	local n = v.to - v.from
	local per = max(1, floor(w / CELL))
	local seen, words, shown = {}, {}, 0
	local side, tall = floor((CELL - BLOCK) / 2), BLOCK + 2
	for i = 1, n do
		local s = v.from + i - 1
		local ink, past = BandAt(v, s), Past(v, s)
		local e = v.points[s - v.lo + 1]
		local p = e and max(0, min(1, e.p)) or nil
		local tex, cover, row = Sub(f, "blocks", i, MakeFill), Sub(f, "covers", i, MakeCover), floor((i - 1) / per)
		local x = (i - 1 - row * per) * CELL + side
		-- (Every row is as tall as the first one's chance makes it.)
		local under = Sub(f, "chances", i, MakeUnder)
		if i == 1 then tall = BLOCK + 2 + Write(under, "100%", "TEXT", 0, 0, CELL, "CENTER") + 4 end
		local top = y + row * tall
		f.spots[i] = { x, top }
		tex:ClearAllPoints()
		tex:SetPoint("TOPLEFT", f, "TOPLEFT", x, -top)
		tex:SetSize(BLOCK, BLOCK)
		Paint(tex, ink or "LABEL", past and 0.2 or 0.55)
		-- (Dark from the top down to its chance.)
		cover:ClearAllPoints()
		cover:SetPoint("TOPLEFT", f, "TOPLEFT", x + 1, -(top + 1))
		cover:SetSize(BLOCK - 2, max(1, (BLOCK - 2) * (1 - (p or 1))))
		cover:SetColorTexture(0, 0, 0, 0.6)
		cover:SetShown(p ~= nil and p < 1)
		Write(under, p and WholePct(p) or nil, past and "OFF" or "TEXT", x - side, top + BLOCK + 2, CELL, "CENTER")
		if o.at then
			local b = Sub(f, "presses", i, MakePress)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", f, "TOPLEFT", x - side, -top)
			b:SetSize(CELL, tall)
			-- (No doc to count it on: nothing is drawn again. Today's: goes on with the skill, as the graph's Current.)
			SetPress(b, { tip = function(tip)
				tip:SetText((s == v.today and L["Current: %d"] or L["Skill %d"]):format(s) .. (ink and " · " .. BANDS[ink] or ""))
				if e then tip:AddLine(L["Chance of Skill Up"] .. ": " .. Doc.Pct(e.p), 1, 1, 1) end
			end, onClick = function()
				f.moved = s ~= v.today
				Choose(f, s)
			end })
			b.near = d
		end
		if n <= 20 or s % 5 == 0 or s == v.from then
			shown = shown + 1
			Write(Sub(f, "numbers", shown, MakeUnder), tostring(s), past and "OFF" or "VALUE", x - side, top + 4, CELL, "CENTER")
		end
		-- (Each color by its word and the skill it starts at.)
		if ink and not seen[ink] then
			seen[ink] = true
			words[#words + 1] = Doc.Hex(Doc.DiffColor(ink)) .. BANDS[ink] .. " " .. s .. "|r"
		end
	end
	Rest(f, "blocks", n)
	Rest(f, "covers", n)
	Rest(f, "chances", n)
	Rest(f, "presses", o.at and n or 0)
	Rest(f, "numbers", shown)
	y = y + ceil(n / per) * tall + 4
	y = y + Write(f.legend, table.concat(words, " · "), "TEXT", 0, y, w)
	Stand()
	f.high, f.key = y, key
	return y
end)

-- ---------------------------------------------------------------------------------------------
-- Materials: lanes and tiles
-- ---------------------------------------------------------------------------------------------

local function MakeLaneRow(f)
	local b = MakePress(f)
	b.icon = MakeIcon(b)
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
	b.amount, b.name = Doc.Text(b, "head"), Doc.Text(b, "body")
	b.sub, b.price, b.note = MakeSmall(b), MakeSmall(b), MakeSmall(b)
	return b
end

Piece("Lane", function(child)
	local f = Cards.Box(MakePlain(child))
	f.top = f:CreateTexture(nil, "OVERLAY")
	f.top:SetPoint("TOPLEFT")
	f.top:SetPoint("TOPRIGHT")
	f.top:SetHeight(3)
	f.title, f.label, f.total = Doc.Text(f, "head"), MakeSmall(f), Doc.Text(f, "body")
	return f
end, function(f, o, w, d)
	Paint(f.top, o.ink or "ACCENT")
	local y, inner = 8, w - PAD * 2
	y = y + Write(f.title, o.title, "TITLE", PAD, y, inner) + LEAD
	-- (The label and what it comes to on one line, where both fit.)
	local lw = o.label and o.label ~= "" and Wide(f.label, o.label) + 8 or 0
	local tw = Need(f.total, o.total)
	if lw > 0 and lw + tw <= inner then
		local lh = Write(f.label, o.label, "LABEL", PAD, y + 1, lw)
		y = y + max(lh + 1, Write(f.total, o.total, o.totalInk or "VALUE", w - PAD - tw, y, tw, "RIGHT")) + 6
	else
		y = y + Write(f.label, o.label, "LABEL", PAD, y, inner)
		y = y + Write(f.total, o.total, o.totalInk or "VALUE", PAD, y, inner) + 6
	end
	for i, r in ipairs(o.rows) do
		local b = Sub(f, "rows", i, MakeLaneRow)
		local name, icon, rim = ItemOf(r, d)
		SetPress(b, r, d)
		SetIcon(b.icon, LANE_ICON, icon, PartOf(r), rim)
		local x = 4 + LANE_ICON + ICON_GAP
		local room = w - 16 - x - 4
		local h = 4
		-- ("144  Raptor Hide" on one line; the name under its amount only where it doesn't fit.)
		local aw = r.amount and r.amount ~= "" and Need(b.amount, r.amount) + 4 or 0
		local ah = Write(b.amount, r.amount, r.amountInk or "VALUE", x, h, room)
		if aw + Need(b.name, name) <= room then
			h = h + max(ah, 1 + Write(b.name, name, "TEXT", x + aw, h + 1, room - aw))
		else
			h = h + ah
			h = h + Write(b.name, name, "TEXT", x, h, room)
		end
		h = h + Write(b.sub, r.sub, r.subInk or "LABEL", x, h, room)
		h = h + Write(b.price, r.price, r.priceInk or "VALUE", x, h, room)
		h = h + Write(b.note, r.note, r.noteInk or "TEXT", x, h, room)
		h = max(h, 4 + LANE_ICON) + 2
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -y)
		b:SetSize(w - 16, h)
		y = y + h + 2
	end
	Rest(f, "rows", #o.rows)
	return y + 4
end)

Piece("Tile", function(child)
	local f = Cards.Box(MakePress(child))
	f.icon = MakeIcon(f)
	f.icon:SetPoint("TOP", f, "TOP", 0, -8)
	f.amount, f.name = Cards.Big(f, 15, "CENTER"), Doc.Text(f, "body", "CENTER")
	f.sub, f.word, f.price = MakeSmall(f), MakeSmall(f), MakeSmall(f)
	return f
end, function(f, o, w, d)
	local name, icon, rim = ItemOf(o, d)
	SetPress(f, o, d)
	SetIcon(f.icon, TILE_ICON, icon, PartOf(o), rim)
	local y, inner = 8 + TILE_ICON + 6, w - 12
	y = y + WriteBig(f.amount, o.amount, o.amountInk or "VALUE", 6, y, inner, { 15, 13 }, "CENTER")
	y = y + Write(f.name, name, "TEXT", 6, y, inner, "CENTER") + 2
	y = y + Write(f.sub, o.sub, o.subInk or "LABEL", 6, y, inner, "CENTER")
	y = y + Write(f.word, o.word, o.wordInk or "TEXT", 6, y, inner, "CENTER")
	y = y + Write(f.price, o.price, o.priceInk or "VALUE", 6, y, inner, "CENTER")
	return y + 6
end)

-- ---------------------------------------------------------------------------------------------
-- Profit
-- ---------------------------------------------------------------------------------------------

Piece("Profit", function(child)
	local f = Cards.Box(MakePress(child))
	f.icon = MakeIcon(f)
	f.title, f.label, f.gain, f.note = Doc.Text(f, "body"), Doc.Text(f, "small", "RIGHT"), Cards.Big(f, 15, "RIGHT"), MakeSmall(f)
	f.costText, f.saleText = MakeSmall(f), MakeSmall(f)
	f.cost, f.sale, f.gap = MakeFill(f), MakeFill(f), MakeFill(f)
	return f
end, function(f, o, w, d)
	SetPress(f, o, d)
	local title, icon, rim = ItemOf(o, d)
	SetIcon(f.icon, PROFIT_ICON, icon, nil, rim, o.dim)
	f.icon:ClearAllPoints()
	f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
	local x = PAD + PROFIT_ICON + ICON_GAP
	local inner = w - x - PAD
	-- The profit, on the right: its sign says which way it goes, beside its color.
	local profit = o.profit
	local text = profit and ((profit < 0 and "-" or "+") .. Money(math.abs(profit))) or L["No Price Yet"]
	-- (Never an amount without its name: an Auction House price in it makes it an estimate.)
	local label = o.label
	if not label and profit then
		if o.costAH or o.saleAH then
			label = profit < 0 and L["Loss per Craft (Estimate)"] or L["Profit per Craft (Estimate)"]
		else
			label = profit < 0 and L["Loss per Craft"] or L["Profit per Craft"]
		end
	end
	SetBig(f.gain, 15)
	local gw = Room(f.gain, text, inner)
	local gh = WriteBig(f.gain, text, profit and (o.ink or profit < 0 and "BAD" or "GOOD") or "WARN", w - PAD - gw, TOP, gw, { 15, 13 }, "RIGHT")
	local y = TOP + max(gh, 1 + Write(f.title, o.rank and (o.rank .. ".  " .. (title or "")) or title, "VALUE", x, TOP + 1, inner - gw - 8))
	-- (The note beside the profit's name where it fits, else a line of its own; Bold's always has one.)
	local noted, named = o.note ~= nil and o.note ~= "", label and min(inner, Need(f.label, label)) or 0
	local beside = noted and not o.under and Need(f.note, o.note) + 8 + named <= inner
	local lh = Write(f.label, label, "LABEL", w - PAD - named, y, named, "RIGHT")
	if beside then lh = max(lh, Write(f.note, o.note, o.noteInk or "TEXT", x, y, inner - named - 8)) end
	y = y + lh
	if not beside then y = y + Write(f.note, o.note, o.noteInk or "TEXT", x, y, inner) end
	-- The bars, all on one scale. Under their words (o.under) across the card, else beside them.
	local across = w - PAD * 2
	local long = o.under and across or min(PROFIT_LONG, floor(across / 2))
	local from0, words = o.under and PAD or w - PAD - long, o.under and across or across - long - 8
	local most = max(1, o.most or 0, o.cost or 0, o.sale or 0, math.abs(profit or 0))
	local function Bar(tex, ink, from, copper, down)
		tex:ClearAllPoints()
		if not copper or copper <= 0 then return tex:Hide() end
		tex:SetPoint("TOPLEFT", f, "TOPLEFT", from0 + long * from / most, -down)
		tex:SetSize(max(2, long * copper / most), PROFIT_BAR)
		Paint(tex, ink, 0.8)
		tex:Show()
	end
	-- One line of name and amount; answers where its bar is and where the next line begins.
	local function Line(fs, words_, copper, down)
		local h = Write(fs, words_ .. ": " .. Money(copper), "LABEL", PAD, down, words)
		if o.under then return down + h + LEAD, down + h + LEAD + PROFIT_BAR + 4 end
		return down + max(0, floor((h - PROFIT_BAR) / 2)), down + max(h, PROFIT_BAR) + LEAD
	end
	local ends = max(y, TOP + PROFIT_ICON)
	if o.cost and o.sale then
		local bar, next_ = Line(f.costText, o.costAH and L["Cost per Craft (Estimate)"] or L["Cost per Craft"], o.cost, ends + LEAD)
		Bar(f.cost, "LABEL", 0, o.cost, bar)
		-- (A sale at the Auction House is always an estimate.)
		bar, next_ = Line(f.saleText, L["Sale per Craft (Estimate)"], o.sale, next_)
		-- (What both have, then the difference: the profit past the cost, or the part of the cost the sale doesn't reach.)
		Bar(f.sale, "VALUE", 0, min(o.cost, o.sale), bar)
		Bar(f.gap, o.sale >= o.cost and "GOOD" or "BAD", min(o.cost, o.sale), math.abs(o.sale - o.cost), bar)
		ends = next_ - (o.under and 4 or LEAD)
	else
		f.costText:Hide()
		f.saleText:Hide()
		f.cost:Hide()
		f.sale:Hide()
		Bar(f.gap, profit and profit < 0 and "BAD" or "GOOD", 0, profit and math.abs(profit), ends + LEAD)
		if profit and profit ~= 0 then ends = ends + LEAD + PROFIT_BAR end
	end
	return ends + TOP
end)

-- ---------------------------------------------------------------------------------------------
-- The Next Action bar
-- ---------------------------------------------------------------------------------------------

local function Disarm(frame)
	if not ns.SecureOver then return end
	for _, b in ipairs(frame.look and frame.look.buttons or {}) do ns.SecureOver.Arm(b, nil) end
end

local function BuildBar(frame)
	local f = CreateFrame("Frame", nil, frame)
	f:SetAllPoints(frame)
	frame.look = f
	f.line = f:CreateTexture(nil, "ARTWORK")
	f.line:SetPoint("TOPLEFT")
	f.line:SetPoint("TOPRIGHT")
	f.line:SetHeight(1)
	Paint(f.line, "VALUE", 0.1)
	f.label, f.title, f.where = MakeSmall(f), Cards.Big(f, 15), MakeSmall(f)
	-- (The main button is a frame of its own, never drawn as a plain one.)
	f.main = MakeButton(f)
	if type(API.MainButton) == "function" then pcall(API.MainButton, f.main, true) end
	f.places, f.buttons = { main = f.main }, { f.main }
	return f
end

-- What LookViews.Bar says, or nothing: 0. The secure action is dropped before each repaint and only the button that has it
-- now gets it back. (Both styles have the same bar.)
function Cards.Bar(frame, ctx)
	Disarm(frame)
	local V = ns.LookViews
	local a = V and V.Bar and V.Bar(ctx) or nil
	if frame.waits then ns.Items.Drop(frame) end
	frame.waits = nil
	if not a then
		if frame.look then frame.look:Hide() end
		return 0
	end
	local f = frame.look or BuildBar(frame)
	f:Show()
	-- (A name the game hasn't sent yet: drawn again with it.)
	for _, id in ipairs(a.waits or {}) do
		frame.waits = true
		ns.Items.Want(id, frame, function() if frame:IsVisible() and ctx and ctx.redraw then ctx.redraw() end end)
	end
	-- (The look's width: a frame just shown may not have its own laid out yet.)
	local w, edge = ns.Look and ns.Look.WIDE or (ns.WinState and ns.WinState.LOOK_W) or 760, 14
	-- The buttons, from the right: each place (LookViews.Bar's: previous, main, second, next) has a frame of its own.
	local row, sum, tall, used = {}, 0, 0, {}
	for i, o in ipairs(a.buttons) do
		local place = o.main and "main" or o.place or i
		if used[place] then place = i end
		used[place] = true
		local b = f.places[place]
		if not b then
			b = MakeButton(f)
			f.places[place], f.buttons[#f.buttons + 1] = b, b
		end
		b:Show()
		SetButton(b, o, nil, 300, true)
		row[#row + 1], sum, tall = b, sum + b:GetWidth() + (#row > 0 and 8 or 0), max(tall, b:GetHeight())
	end
	for place, b in pairs(f.places) do if not used[place] then b:Hide() end end
	-- (Beside the words, or under them where these would have too little room.)
	local under = sum > w * 0.6
	local inner = w - edge * 2 - ((under or sum == 0) and 0 or sum + 16)
	-- (The place on the label's line; under the title when it doesn't fit there.)
	local lw = a.label and a.label ~= "" and Wide(f.label, a.label) + 6 or 0
	local where, beside = a.where, false
	if where and where ~= "" and lw > 0 and not where:find("\n", 1, true) then
		beside = lw + Need(f.where, "· " .. where) <= inner
	end
	local y = TOP + Write(f.label, a.label, "LABEL", edge, TOP, inner)
	if beside then y = max(y, TOP + Write(f.where, "· " .. where, "TEXT", edge + lw, TOP, inner - lw)) end
	y = y + LEAD
	local title = a.title or ""
	if a.amount and a.amount ~= "" then
		title = title .. "  " .. Doc.Hex(InkOf(a.amountInk or "VALUE")) .. a.amount .. "|r"
	end
	y = y + WriteBig(f.title, title, "TITLE", edge, y, inner, { 15, 13 })
	if not beside then
		local wh = Write(f.where, where, "TEXT", edge, y + LEAD, inner)
		if wh > 0 then y = y + LEAD + wh end
	end
	local h = y + TOP
	local top = under and h or nil
	if under then h = h + tall + TOP else h = max(h, tall + TOP * 2) end
	local x = w - edge - sum
	if under then x = max(0, x) end
	for i, b in ipairs(row) do
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -(top or floor((h - b:GetHeight()) / 2)))
		x = x + b:GetWidth() + 8
		local o = a.buttons[i]
		if o.secure and not o.off and ns.SecureOver then
			ns.SecureOver.Arm(b, o.secure, o.after, o.tip)
			-- (Just become this action, maybe under a second press: the plain button takes that one, and does nothing.)
			if b.changed == GetTime() then ns.SecureOver.Hide() end
		end
	end
	return h
end
