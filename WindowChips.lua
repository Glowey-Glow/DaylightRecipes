-- The title bar's professions (3.0.2): a chip for each of your professions and one for Camping, in
-- the menu's order, each its abbreviation. The one on show is lit in the accent and carries its
-- skill ("Cook 153 / 225"); the others are the abbreviation alone, with the name and skill in the
-- tooltip. A press opens the profession, the way the menu's rows do: they are the same entries
-- (Menu.Entries, WindowMenu.lua) and the same secure button comes over the chip under the mouse
-- (Menu.PlaceCaster: out of a fight it casts the profession's spell; in one the chip's own click
-- asks the game by skill line). A right-click (a controller's Y) opens the profession's More menu:
-- Link to Chat, Unlearn.
-- When they do not all fit between the bar's left edge and the window's buttons, the last ones go
-- behind a "+N" chip that opens the menu with those listed (WindowState.ChipFit: whole chips only,
-- nothing is cut, and the one on show is never among those left out). At the end a "more" chip
-- (three dots) opens the Professions page (5.4.0: WindowMenu.lua's Menu.ProfessionsPage), which holds
-- what its menu held (your alts, the Cooldowns and Tracking); it always shows, carries the dot that
-- says a cooldown is ready, and is lit while that page is on show.
-- A profession with no abbreviation here (one this client adds) shows its icon alone.
local _, ns = ...
if not ns.ok then return end

local API = ns.API
local Doc = ns.Doc
local State = ns.WinState
local L = ns.L
local Color, Text = Doc.Color, Doc.Text
local W = ns.Win
local Menu = ns.WinMenu

local Chips = {}
ns.WinChips = Chips
W.Chips = Chips

-- Each chip is its profession's icon (Camping's campfire, Gathering's herb sack), the open one with
-- its skill beside it; its name is the tooltip's first line. No made-up abbreviations: an entry
-- with no icon shows its whole name, never a cut one.

local HEIGHT, PADX, GAP = 22, 5, 3
local ICON = 16
local LEFT = 8                  -- the first chip's place from the header's left edge
local MORE_W = 20               -- the "more" chip's width
Chips.GAP, Chips.LEFT, Chips.MORE_W, Chips.PADX = GAP, LEFT, MORE_W, PADX

local bar                       -- the row: a frame as wide as the chips on show
local chips = {}                -- the chips made so far (reused by place in the row)
local plus, more
local shownList = {}            -- the chips on show now, in order (the tests and the tour)

-- A profession's abbreviation: none any more (chips show icons). Kept for the Blizzard Layout's
-- side tabs (WindowLayout.lua), which then show an icon-less entry's whole name.
function Chips.Abbr(e)   -- luacheck: ignore 212
	return nil
end

local function Lit(c, on, over)
	local ar, ag, ab = API.Accent()
	if on then
		c.back:SetColorTexture(ar, ag, ab, over and 0.30 or 0.22)
		c.text:SetTextColor(ar, ag, ab)
	else
		c.back:SetColorTexture(1, 1, 1, over and 0.14 or 0.06)
		c.text:SetTextColor(Color(over and "VALUE" or "TEXT"))
	end
	-- (Blizzard Style without Daylight UI: a tab, WindowBlizzard.lua.)
	if W.Blz then W.Blz.Chip(c, on, over) end
end

-- A chip's tooltip lines: the name, the skill, then two hints at most, each thing said once and
-- Unlearn never named.
--   * what a click does, on a chip where it does something (not on the one on show);
--   * one line for the extras. A primary profession's More holds Unlearn: "Right-click: more" is
--     the whole hint (Link to Chat is in that menu too). Another profession with recipes has only
--     Link to Chat there, which a Shift-click does: that is said, and no right-click line.
function Chips.TipLines(e)
	local out = { e.name or "" }
	if (e.sub or "") ~= "" then out[#out + 1] = e.sub end
	local p = e.prof
	if not e.picked then
		out[#out + 1] = (p and p.crafts) and L["Click: open"] or L["Click: show its page"]
	end
	if p and p.primary then
		out[#out + 1] = L["Right-click: more"]
	elseif p and p.crafts then
		out[#out + 1] = L["Shift-click: link to chat"]
	end
	return out
end

local function Tip(c)
	local e = c.entry
	if not e then return end
	local lines = Chips.TipLines(e)
	-- (The name in TITLE, its rank in TEXT, the click hints in the accent: Host.TipLines.)
	ns.Host.TipLines(c, function(t)
		t.Line(lines[1], "TITLE")
		for i = 2, #lines do t.Line(lines[i], (i == 2 and (e.sub or "") ~= "") and "TEXT" or "pop") end
	end, "ANCHOR_BOTTOMRIGHT")
end

local function Base(parent)
	local c = CreateFrame("Button", nil, parent)
	c:SetHeight(HEIGHT)
	c.back = c:CreateTexture(nil, "BACKGROUND")
	c.back:SetAllPoints()
	c.wash = W.Wash(c, "BORDER", 0.06)
	c.wash:SetAllPoints()
	c.wash:Hide()
	return c
end

local function Chip(i)
	local c = chips[i]
	if c then return c end
	c = Base(bar)
	c.chip = true
	c.text = Text(c, "small")
	c.text:SetWordWrap(false)
	c.text:SetPoint("LEFT", c, "LEFT", PADX, 0)
	c.skill = Text(c, "small")
	c.skill:SetWordWrap(false)
	c.skill:SetPoint("LEFT", c.text, "RIGHT", 5, 0)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(ICON, ICON)
	c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	c:SetScript("OnEnter", function(self)
		self.enteredAt = GetTime()
		local cs = _G.DaylightRecipesMenuCast
		if cs then cs.shows = 0 end
		Lit(self, self.lit, true)
		Tip(self)
		-- (The secure button over it, for one a spell opens: Menu.PlaceCaster.)
		Menu.PlaceCaster(self)
	end)
	c:SetScript("OnLeave", function(self)
		Menu.LeftControl(self)
		Lit(self, self.lit, false)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	c:SetScript("OnClick", function(self, button)
		Menu.PressNote("took", "chip " .. tostring(button) .. " " .. tostring(self.entry and self.entry.name))
		if button == "RightButton" then
			if self.onRight then self.onRight(self) end
			return
		end
		if self.onClick then self.onClick(self) end
	end)
	-- (With the secure button over it the mouse is on that: it keeps the chip's light and tooltip.)
	c.hover = function(self, on)
		Lit(self, self.lit, on)
		if on then Tip(self) elseif GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end
	-- A controller's Y: what a right-click does (Link to Chat, Unlearn).
	c.padMore = function(self) return self.onRight end
	chips[i] = c
	return c
end

-- A chip filled for an entry; its width is c.want.
local function Fill(c, e)
	c.entry, c.lit = e, e.picked == true
	c.cast, c.prof, c.onClick, c.onRight = e.cast, e.prof, e.onClick, e.onRight
	local w
	c.icon:ClearAllPoints()
	c.skill:ClearAllPoints()
	if e.icon then
		-- Its icon, the one its row in the menu has; the open one carries its skill beside it.
		c.text:Hide()
		c.icon:SetTexture(e.icon)
		c.icon:Show()
		if c.lit and e.prof and (e.sub or "") ~= "" then
			c.icon:SetPoint("LEFT", c, "LEFT", PADX, 0)
			c.skill:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
			c.skill:SetText(e.sub)
			c.skill:SetTextColor(Color("VALUE"))
			c.skill:Show()
			w = PADX + ICON + 5 + math.ceil(c.skill:GetUnboundedStringWidth()) + PADX
		else
			c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
			c.skill:Hide()
			w = ICON + 8
		end
	else
		-- (Neither: its whole name, never a cut one.)
		c.icon:Hide()
		c.skill:Hide()
		c.text:SetText(e.name or "?")
		c.text:Show()
		w = PADX + math.ceil(c.text:GetUnboundedStringWidth()) + PADX
	end
	-- (Blizzard Style without Daylight UI: a tab's width and its words' place, WindowBlizzard.lua.)
	if W.Blz then w = W.Blz.ChipFit(c, w, c.icon:IsShown() and (c.skill:IsShown() and w - 2 * PADX or ICON) or w - 2 * PADX) end
	c.want = w
	Lit(c, c.lit, false)
end

local function PlusWidth(n)
	plus.text:SetText(("+%d"):format(n))
	local w = PADX + math.ceil(plus.text:GetUnboundedStringWidth()) + PADX
	if W.Blz then w = W.Blz.ChipFit(plus, w, w - 2 * PADX) end
	return w
end

function Chips.Build(header)
	bar = CreateFrame("Frame", nil, header)
	bar:SetHeight(HEIGHT)
	bar:SetPoint("LEFT", header, "LEFT", LEFT, 0)
	bar:SetWidth(1)
	-- (The window closes or the bar goes: the secure button over a chip goes with it, out of a
	-- fight; in one it was put away as the fight began.)
	bar:SetScript("OnHide", function() Menu.HideCaster() end)
	W.chipBar = bar

	-- "+N": the professions the bar had no room for, in the menu.
	plus = Base(bar)
	plus.text = Text(plus, "small")
	plus.text:SetWordWrap(false)
	plus.text:SetPoint("CENTER", plus, "CENTER", 0, 0)
	plus:SetScript("OnEnter", function(self)
		Lit(self, false, true)
		local left = self.left or {}
		ns.Host.TipLines(self, function(t)
			t.Line(L["Professions"], "TITLE")
			for _, e in ipairs(left) do
				t.Line((e.sub or "") ~= "" and e.prof and ("%s  %s"):format(e.name, e.sub) or e.name, "TEXT")
			end
		end, "ANCHOR_BOTTOMRIGHT")
	end)
	plus:SetScript("OnLeave", function(self)
		Lit(self, false, false)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	plus:SetScript("OnClick", function(self) Menu.Toggle(self.set, self) end)
	plus:Hide()
	W.chipPlus = plus

	-- "More": three dots. The rest of the menu.
	more = Base(bar)
	more:SetWidth(MORE_W)
	more.text = Text(more, "small")     -- (unused: Lit colors a chip's text)
	more.text:Hide()
	more.dots = {}
	for i = 1, 3 do
		local dot = more:CreateTexture(nil, "ARTWORK")
		dot:SetSize(2, 2)
		dot:SetPoint("CENTER", more, "CENTER", (i - 2) * 4, 0)
		more.dots[i] = dot
	end
	function more.Paint(over)
		-- (Lit while the Professions page it opens is on show.)
		Lit(more, W.gather == W.PROFS, over)
		local cr, cg, cb
		if over then cr, cg, cb = API.Accent() else cr, cg, cb = Color("LABEL") end
		for _, dot in ipairs(more.dots) do dot:SetColorTexture(cr, cg, cb, 1) end
	end
	-- A ready cooldown: a dot on its corner (the tiles are in its menu).
	more.ready = more:CreateTexture(nil, "OVERLAY")
	more.ready:SetSize(6, 6)
	more.ready:SetPoint("CENTER", more, "TOPRIGHT", -2, -2)
	more.ready:Hide()
	more:SetScript("OnEnter", function(self)
		self.Paint(true)
		local ready = self.ready:IsShown()
		ns.Host.TipLines(self, function(t)
			t.Line(L["Professions"], "TITLE")
			t.Line(L["Alts"], "TEXT")
			t.Line(L["Cooldowns"], "TEXT")
			t.Line(L["Tracking"], "TEXT")
			if ready then t.Line(L["Ready to craft"], "GOOD") end
		end, "ANCHOR_BOTTOMRIGHT")
	end)
	more:SetScript("OnLeave", function(self)
		self.Paint(false)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	-- (The Professions page since 5.4.0: what this chip's menu held is there.)
	more:SetScript("OnClick", function() Menu.TogglePage() end)
	more.Paint(false)
	more:Hide()
	W.chipMore = more
end

function Chips.Hide()
	if not bar then return end
	-- (Only from over a chip: the side tabs' stays. W11)
	Menu.HideCasterIf(function(r) return r.GetParent and r:GetParent() == bar end)
	bar:Hide()
end

-- The cooldown dot alone (the cooldowns were read again).
function Chips.PaintReady()
	if not more then return end
	more.ready:SetColorTexture(Color("GOOD"))
	more.ready:SetShown(Menu.CooldownReady())
end

-- The bar drawn in `room` (the width between its left edge and the window's buttons).
-- Daylight UI's shell over the window: its corner caps lie in a frame of their own over everything
-- in it (DaylightUI/Style.lua:1343-1348, the window's level + 10), made with the mouse off. Seen in
-- game 2026-12-10 (the owner's /fstack over a chip: "DaylightRecipesWindow.<shell>.over" at level 11
-- under the mouse, the chips at 4, the secure button at 5): something had turned its mouse on, and
-- it took every press on the title bar. Its mouse goes off again whenever the bar is drawn; a
-- source-folder build notes that it was on (Menu.PressNote), with which scripts it had.
local function QuietCaps()
	local shell = ns.ShellOf and W.win and ns.ShellOf(W.win)
	local over = type(shell) == "table" and shell.over
	if type(over) ~= "table" or type(over.IsMouseEnabled) ~= "function" then return end
	local ok, on = pcall(over.IsMouseEnabled, over)
	local okC, click = pcall(over.IsMouseClickEnabled, over)
	if not ((ok and on) or (okC and click)) then return end
	if Menu.PressNote then
		local had = {}
		for _, k in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp", "OnClick", "OnMouseWheel" }) do
			local okS, f = pcall(over.GetScript, over, k)
			if okS and f then had[#had + 1] = k end
		end
		Menu.PressNote("caps", "mouse was on; scripts: " .. (#had > 0 and table.concat(had, ",") or "none"))
	end
	pcall(over.EnableMouse, over, false)
end
Chips.QuietCaps = QuietCaps

function Chips.Paint(room)
	if not bar then return end
	QuietCaps()
	-- (The chips are filled anew, maybe at other places: the secure button goes back over the one
	-- under the mouse at the end, Menu.Recast. W11)
	bar:Show()
	local entries = Menu.Entries()
	local widths, open = {}, nil
	for i, e in ipairs(entries) do
		local c = Chip(i)
		Fill(c, e)
		widths[i] = c.want
		if e.picked then open = i end
	end
	for i = #entries + 1, #chips do chips[i]:Hide() end
	-- (Always there since 5.4.0: it opens the Professions page.)
	local hasMore = true
	local moreW = MORE_W
	if W.Blz then
		-- (Blizzard Style: the "more" chip a tab too, and the bar's room the column's.)
		moreW = W.Blz.ChipFit(more, MORE_W, 3 * 4 - 2)
		room = W.Blz.ChipRoom(room)
	end
	local list, left = State.ChipFit(widths, open, room - (hasMore and moreW + GAP or 0), GAP, PlusWidth)
	local on = {}
	for _, index in ipairs(list) do on[index] = true end
	shownList = {}
	local x = 0
	local function Place(c, w)
		c:ClearAllPoints()
		c:SetPoint("LEFT", bar, "LEFT", x, 0)
		c:SetWidth(w)
		c:Show()
		x = x + w + GAP
		shownList[#shownList + 1] = c
	end
	for _, index in ipairs(list) do Place(chips[index], widths[index]) end
	local set, rest = {}, {}
	for i, e in ipairs(entries) do
		if not on[i] then
			chips[i]:Hide()
			set[e.key] = true
			rest[#rest + 1] = e
		end
	end
	if left > 0 then
		plus.set, plus.left = set, rest
		Lit(plus, false, false)
		Place(plus, PlusWidth(left))
	else
		plus:Hide()
	end
	if hasMore then
		Place(more, moreW)
		more.Paint(false)
		Chips.PaintReady()
	else
		more:Hide()
	end
	bar:SetWidth(math.max(1, x - GAP))
	Chips.left = left
	Menu.Recast()
end

-- The chips on show now, left to right ("+N" and "more" included), for the tour and the tests.
function Chips.Shown() return shownList end

-- (A controller: a chip is a stop like any button of the window. A on one a spell opens goes
-- through DaylightUI's secure key: Menu.PadCast, the window's padKeys. Y opens its More menu.)
