-- Card Look (Preview), slice 2: the drawing pieces (Modules/Cards.lua) and the Next Action (Modules/LookViews.lua), from
-- CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 3 and C8, written before the code.
--
--   K1-K4  every piece has a spec here, pooled in both looks; large text; the bar's height
--   K5     the icon that fills up, its quality edge      K6   Box, in both looks
--   K7     a kept layout, a font change                  K8   Cards.Row, indent and gap; presses
--   K9     the graph's marker and its drag               K10  bands, axis, columns, the arrow, blocks
--   K11    the road                                      K12  the bar's secure button
--   K13    profit                                        K14  what the views hand to the pieces
--   K15    Cards.Fit, amounts in one piece, right-aligned texts (Development/Design/card-look-compact.md), the words beside the chance
--   K16    Cards.Strip: a title with its choice, and what is at the right end (Development/Design/card-look-controls.md)
--   K17    Cards.Material: the queue's materials, a ground each (Development/Design/queue-rows.md, by its points for DDS-14)
--   C8     the Next Action
--   V1, V4, V5, V8, R-B7, R-B9, R-B10   the repairs of the plan's part "DDS-01", by its own numbers (R-B: its B1 to B10)
-- Figures are worked out by hand from the specs in Cards.lua's and LookViews.lua's head comments. In this mock a letter
-- is 6 wide (half its height where a text was given one), a line 14 high.
-- Not here: how any of it looks, the client's own cropping, fonts and mouse, and the real SecureOver (its Arm is noted).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LINE = 197

-- ---- what mocks.lua hasn't -------------------------------------------------------------------------------------
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local CURSOR, DOWN, SHIFT = 0, false, false       -- the mouse: its x, the left button, Shift
InputUtil = { GetCursorPosition = function() return CURSOR, 0 end }
function IsMouseButtonDown() return DOWN end
function IsShiftKeyDown() return SHIFT end
function IsModifiedClick() return false end

-- The tooltip: whose it is and its lines.
local TIP = { lines = {} }
GameTooltip = TIP
function TIP:SetOwner(o) self.owner, self.lines = o, {} end
function TIP:IsOwned(o) return self.owner == o end
function TIP:SetText(text) self.lines = { PG.Plain(text) } end
function TIP:AddLine(text) self.lines[#self.lines + 1] = PG.Plain(text) end
function TIP:SetItemByID(id) self.lines = { "item " .. id } end
function TIP:SetSpellByID(id) self.lines = { "spell " .. id } end
function TIP.Show(_) end
function TIP:Hide() self.owner, self.lines = nil, {} end
local function TipSays(text)
	for _, line in ipairs(TIP.lines) do if line:find(text, 1, true) then return true end end
	return false
end

-- Widget methods mocks.lua answers with nothing, or without what these cases look at.
local FONT = 1        -- the font's size against the usual one (a font change)
local COINS = 0       -- how wide a coin is (none in most cases: K15 has them)
local PLACED = 0      -- how often a texture or a text was given a point
local OWN = {}
local function TextWidth(fs)
	local px = rawget(fs, "px")
	local _, coins = tostring(rawget(fs, "textValue") or ""):gsub("|T", "")
	return #PG.Plain(rawget(fs, "textValue")) * (px and px / 2 or 6) * FONT + coins * COINS
end
function OWN.GetUnboundedStringWidth(self) return TextWidth(self) end
function OWN.GetStringWidth(self)
	local w = TextWidth(self)
	return self.w > 0 and math.min(w, self.w) or w
end
local LINED = false   -- whether a text broken by the addon is as high as its lines (the blocks of materials, K17)
function OWN.GetStringHeight(self)
	if LINED then
		local n, px = 0, rawget(self, "px")
		for line in (tostring(rawget(self, "textValue") or "") .. "\n"):gmatch("(.-)\n") do
			local _, coins = line:gsub("|T", "")
			local wide = #PG.Plain(line) * (px and px / 2 or 6) * FONT + coins * COINS
			n = n + (self.w > 0 and math.max(1, math.ceil(wide / self.w)) or 1)
		end
		return 14 * n
	end
	local w = TextWidth(self)
	return 14 * (self.w > 0 and w > self.w and math.ceil(w / self.w) or 1)
end
function OWN.SetTextColor(self, r, g, b) rawset(self, "ink", { r, g, b }) end
function OWN.SetJustifyH(self, side) rawset(self, "side", side) end
function OWN.SetHitRectInsets(self, l, r, t, b) rawset(self, "hit", ("%d %d %d %d"):format(l, r, t, b)) end
function OWN.SetTexCoord(self, ...) rawset(self, "crop", ("%.2f %.2f %.2f %.2f"):format(...)) end
-- (A crop given before the picture is forgotten with it here, so the order shows.)
function OWN.SetTexture(self, file)
	rawset(self, "file", file)
	rawset(self, "crop", nil)
end
function OWN.SetAtlas(self, atlas)
	rawset(self, "atlas", atlas)
	rawset(self, "crop", nil)
end
function OWN.SetDesaturated(self, on) rawset(self, "gray", on == true) end
function OWN.SetPoint(self, point, rel, relPoint, x, y)
	if self.kind == "Texture" or self.kind == "FontString" then PLACED = PLACED + 1 end
	local points = rawget(self, "points") or {}
	rawset(self, "points", points)
	points[#points + 1] = { point, rel, relPoint, x, y }
end
function OWN.SetAllPoints(self, rel) rawset(self, "points", { { "ALL", rel or self.parent } }) end
function OWN.GetLeft(self)
	if rawget(self, "noPlace") then return nil end
	return rawget(self, "left") or 100
end
-- (Hiding a frame hides what is on it: every frame of it that was seen hears OnHide, as in the game.)
function OWN.Hide(self)
	local was, list = self.shown, {}
	if was then
		if self:IsVisible() then
			local function Below(o)
				for _, kid in ipairs(rawget(o, "kids") or {}) do
					if kid.shown then
						list[#list + 1] = kid
						Below(kid)
					end
				end
			end
			Below(self)
		end
		table.insert(list, 1, self)
	end
	rawset(self, "shown", false)
	for _, o in ipairs(list) do if o.scripts.OnHide then o.scripts.OnHide(o) end end
end
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		local own = OWN[k]
		if own then
			rawset(t, k, own)
			return own
		end
		return base(t, k)
	end
end

-- The look's colors, each its own.
local COLORS = { VALUE = { 1, 1, 1 }, TEXT = { 0.9, 0.9, 0.8 }, LABEL = { 0.6, 0.6, 0.7 }, TITLE = { 1, 0.9, 0.5 }, OFF = { 0.4, 0.4, 0.4 },
	GOOD = { 0.1, 0.9, 0.1 }, WARN = { 0.9, 0.6, 0.1 }, BAD = { 0.9, 0.1, 0.1 } }
local BAND = { "Orange", "Yellow", "Green", "Gray" }
local NAMED = { ACCENT = { 1, 0.8, 0.2 }, Orange = { 1, 0.5, 0.25 }, Yellow = { 1, 1, 0 }, Green = { 0.25, 0.75, 0.25 }, Gray = { 0.5, 0.5, 0.5 } }
for name, c in pairs(COLORS) do NAMED[name] = c end
local function Name(c)
	for name, k in pairs(NAMED) do if c and c[1] == k[1] and c[2] == k[2] and c[3] == k[3] then return name end end
	return c and "another color" or "no color"
end

-- ---- specs -----------------------------------------------------------------------------------------------------
local function Nothing() end
-- A stop for each cost (false: none), 10 skill points each from 150. o: today, flags, ah, gap (the place of a gap).
local function Road(costs, o)
	o = o or {}
	local road = { stops = {}, flags = o.flags or {}, today = o.today, from = 150, to = 150 + 10 * #costs }
	for i, c in ipairs(costs) do
		local from = 140 + 10 * i
		local s = { step = {}, view = { index = i, count = #costs }, from = from, to = from + 10 }
		if i == o.gap then
			s.gap = true
		else
			s.name, s.icon, s.label, s.cost, s.costLabel = "Stop " .. i, 100 + i, tostring(i), c or nil, "Total Purchase Cost"
			s.costAH, s.missing, s.picked, s.now, s.done = o.ah == true, c == false, i == 1, false, o.today ~= nil and s.to <= o.today
			if c and c > (road.highest or 0) then road.highest, road.highestAt = c, i end
		end
		road.stops[i] = s
	end
	return road
end
-- n points from lo, each a half unless p says so.
local function View(o)
	local v = { points = {}, bands = o.bands or {}, from = o.from, to = o.to, lo = o.lo, hi = o.lo + o.n, today = o.today }
	for i = 1, o.n do v.points[i] = { s = o.lo + i - 1, p = o.p and o.p[i] or 0.5 } end
	return v
end
local function At(s) return "At " .. s end

-- The drawing functions of Cards that aren't pieces (their own cases below).
local NOT_PIECES = { Row = true, Box = true, Big = true, Bar = true, Restyle = true, Fit = true }
-- name = { spec, another spec that draws less }
local PIECES = {
	Card = { { itemID = 4306, held = 2, need = 8, right = "12c", rightInk = "WARN", sub = "A sub", note = "A note", noteInk = "BAD", picked = true,
		dim = true, buttons = { { text = "Go", onClick = Nothing }, { text = "Craft", off = true, tip = "why" } }, onClick = Nothing, tip = "t" },
		{ title = "Plain" } },
	Material = { { itemID = 4306, title = "Raptor Hide", right = "0 / 102", rightInk = "WARN", partsInk = "WARN", tip = "t", wash = true, gap = 3,
		parts = { "Buy On AH 102", "Total AH Estimate: 2g 4s", "Stale (1 Day Old)" } }, { itemID = 901, gap = 3 } },
	Title = { { label = "Label", title = "A long page title", px = 18, ink = "ACCENT", right = "9c", rightInk = "BAD" }, { title = "Short" } },
	Strip = { { title = "Materials", choice = { { text = "Queue", key = "a", active = true, onClick = Nothing }, { text = "Whole Route", key = "b", onClick = Nothing } }, room = 92 },
		{ title = "Materials Needed", px = 12, ink = "LABEL", link = { text = "Full List", key = "c", onClick = Nothing } } },
	Facts = { { facts = { { "Cost", "1c", "WARN" }, { "Crafts", "12" }, { "Skill", "150" } } }, { facts = { { "Cost", "2c" } } } },
	Parts = { { parts = { { itemID = 4306, held = 1, need = 4, word = "Vendor", tip = "t" }, { itemID = 2321, held = 4, need = 4, done = true },
		{ itemID = 900, amount = "7", amountInk = "BAD", onClick = Nothing } } }, { parts = { { itemID = 901 } } } },
	Poster = { { itemID = 4306, held = 1, need = 2, label = "Label", title = "A poster", facts = { { "Cost", "1c" }, { "Crafts", "2" } },
		parts = { { itemID = 900, held = 1, need = 4 }, { itemID = 901, held = 0, need = 4 } }, note = "A note", noteInk = "BAD" },
		{ icon = 5, title = "Bare" } },
	Road = { { road = Road({ 1000, 500, false, 200 }, { today = 165, ah = true, gap = 3, flags = {
		{ at = 150, before = 1, text = "Expert", amount = "9c", where = "Town" }, { at = 190, before = 5, text = "Artisan" } } }), onPick = Nothing, onFlag = Nothing },
		{ road = Road({ false }) } },
	Graph = { { id = "full", view = View({ lo = 150, n = 20, from = 150, to = 165, today = 155, bands = { { 1, 150 }, { 2, 160 } } }), at = At, reach = "This step" },
		{ id = "less", high = 40, view = View({ lo = 200, n = 5, from = 200, to = 205, today = 100 }) } },
	Blocks = { { id = "full", at = At, view = View({ lo = 150, n = 20, from = 150, to = 165, today = 155, bands = { { 1, 150 }, { 2, 160 } } }), reach = "This step" },
		{ view = View({ lo = 200, n = 5, from = 200, to = 205 }) } },
	Lane = { { title = "Vendor", ink = "GOOD", label = "Total", total = "40c", totalInk = "WARN", rows = {
		{ itemID = 4306, held = 1, need = 4, amount = "3", sub = "On Hand 1 of 4", price = "40c", onClick = Nothing, tip = "t" },
		{ itemID = 2321, held = 4, need = 4, amount = "4", amountInk = "GOOD" }, { itemID = 900, amount = "2", price = "No Price Yet", priceInk = "WARN" } } },
		{ title = "Farm", rows = { { itemID = 901, amount = "1" } } } },
	Tile = { { itemID = 4306, held = 1, need = 4, amount = "3", amountInk = "GOOD", sub = "On Hand 1 of 4", word = "Vendor", wordInk = "BAD", price = "40c",
		priceInk = "WARN", onClick = Nothing, tip = "t" }, { itemID = 901, amount = "1" } },
	Profit = { { itemID = 4306, title = "Belt", rank = 1, cost = 2580, costAH = true, sale = 5160, saleAH = true, profit = 2580, most = 5160, label = "Label",
		note = "A note", onClick = Nothing, tip = "t" }, { itemID = 901 } },
}

-- ---- a page with the two files on it -------------------------------------------------------------------------
-- o: PG.Plan's own, and blizzard (Blizzard Style: Host.Inset answers a frame), quality (item id -> its quality).
-- w.skins: a frame -> each Host.Skin call's opts; w.insets: { on, frame }.
local function World(o)
	o = o or {}
	local ns = {}
	Bootstrap(ns)
	local skins, insets, styled = {}, {}, {}
	ns.API.Colors = function() return COLORS end
	ns.Pad.Into, ns.Pad.Skip = Nothing, Nothing
	ns.Ask = function() return nil end
	ns.Host.OnStyle = function(fn) styled[#styled + 1] = fn end
	ns.Host.Skin = function(f, opts)
		skins[f] = skins[f] or {}
		table.insert(skins[f], opts or {})
	end
	ns.Host.Inset = function(f)
		if not o.blizzard then return nil end
		local made = CreateFrame("Frame", nil, f)
		insets[#insets + 1] = { on = f, frame = made }
		return made
	end
	C_Item.GetItemQualityByID = o.quality and function(id) return o.quality[id] end or nil
	C_Item.GetItemQualityColor = o.quality and function(q) if q == 3 then return 0, 0.4, 0.8 end end or nil
	CURSOR, DOWN, SHIFT, FONT, COINS, LINED = 0, false, false, 1, 0, false
	TIP:Hide()
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	local plan = PG.Plan(o)
	ns.state = { mode = "win", line = LINE, skill = plan.skill, max = 300, linked = false }
	local SET = { newLayout = true, cardLook = true, cardStyle = "standard", window = "recipes" }
	ns.Get = function(key) return SET[key] end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Tips = { LineName = function() return "Tailoring" end }
	ns.Calc = {
		Money = function(c) return ns.Text.Money(c) end,
		ItemInfo = function(id) return "Item " .. id, nil, 1, 9 end,
		Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end,
	}
	ns.Where = {
		Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = function() return true end,
		KnownSet = function() return {} end,
		Faction = function(id) return "Faction " .. id end,
		StandingName = function(s) return "Standing " .. tostring(s) end,
	}
	ns.Store = { Count = function() return { bags = 0 } end }
	ns.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	ns.CostItems = {}
	ns.Queue = { NextHere = function() return nil end }
	ns.Craft = { Count = function() return 5 end, Will = function(_, n) return n end, Making = function() return nil end }
	ns.SecureOver = { Arm = function() end, Hide = function() end, HideIn = function() end }
	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "RouteGuide.lua")
	PG.Route(ns, { [LINE] = plan })
	PG.Load(ns, "WindowPreview.lua")
	PG.Load(ns, "RoutePage.lua")
	-- (A text keeps the height it was last given.)
	local Text = ns.API.Text
	ns.API.Text = function(...)
		local fs = Text(...)
		rawset(fs, "SetFontHeight", function(self, px) rawset(self, "px", px) end)
		rawset(fs, "SetFont", function(self, _, px) rawset(self, "px", px) end)
		return fs
	end
	PG.Load(ns, "Modules/Cards.lua")
	PG.Load(ns, "Modules/LookViews.lua")
	local w = { ns = ns, plan = plan, st = plan.steps[1], ctx = { redraw = function() end }, skins = skins, insets = insets, styled = styled }
	function w.Next(p, line) return ns.LookViews.NextAction(p, line) end
	-- (A doc of a width, 760 as the window's, and a piece drawn alone on it. Money as plain copper.)
	function w.Page(width)
		local p = { win = CreateFrame("Frame", nil, UIParent) }
		p.d = ns.Doc.New(p.win, { width = width or 760 })
		ns.Calc.Money = function(c) return math.floor(c) .. "c" end
		function p.Draw(name, spec)
			p.d:Begin()
			local f = ns.Cards[name](p.d, spec)
			p.d:Finish()
			return f
		end
		return p
	end
	return w
end

local function Under(o, top)
	o = o.parent
	while o do
		if o == top then return true end
		o = rawget(o, "parent")
	end
	return false
end
-- What is seen on a frame: its textures, texts or frames, in the order they were made.
local function Seen(top, kind, test)
	local out = {}
	for _, o in ipairs(ALL) do
		if o.kind == kind and Under(o, top) and o:IsVisible() and (not test or test(o)) then out[#out + 1] = o end
	end
	return out
end
local function Words(fs) return PG.Plain(rawget(fs, "textValue")) end
-- The texts seen that read `text`; Says: the first of them, or nil; Holds: whether one has it in it.
local function Reads(top, text) return Seen(top, "FontString", function(fs) return Words(fs) == text end) end
local function Says(top, text) return Reads(top, text)[1] end
local function Holds(top, text)
	return Seen(top, "FontString", function(fs) return Words(fs):find(text, 1, true) ~= nil end)[1] ~= nil
end
local function Button(top, text)
	local b = Seen(top, "Button", function(o) return rawget(o, "text") ~= nil and Words(o.text) == text end)[1]
	return b or error("no button " .. text, 2)
end
local function Near(a, b, what) T.ok(type(a) == "number" and math.abs(a - b) < 0.01, what .. " (got " .. tostring(a) .. ", wanted " .. b .. ")") end
-- Where a frame's first point is: from its parent's left, and down from its top.
local function X(o) return o.points[1][4] or 0 end
local function Down(o) return -(o.points[1][5] or 0) end

-- A case once its function is there, a to-do until then.
local probe = World()
local function Case(fn, name, body) (type(fn) == "function" and T.case or T.todo)(name, body) end
local NEXT, BIG, BAR = probe.ns.LookViews.NextAction, probe.ns.Cards.Big, probe.ns.Cards.Bar

-- ---- the pieces ------------------------------------------------------------------------------------------------
-- FAULT: a drawing function added without its case.
T.case("K1 every drawing piece has its spec in this file", function()
	for name, fn in pairs(probe.ns.Cards) do
		if type(fn) == "function" and not NOT_PIECES[name] then T.ok(PIECES[name], "Cards." .. name .. ": give it a spec in PIECES") end
	end
	for name in pairs(PIECES) do T.ok(type(probe.ns.Cards[name]) == "function", "Cards." .. name .. ": gone") end
end)

-- What shows of a doc: each piece on it with its words, picture, colors, place and size.
local function Shown(d)
	local out, at = {}, {}
	for i, o in ipairs(ALL) do at[o] = i end
	local function C(c)
		local t = {}
		for i = 1, 4 do t[i] = c and c[i] and ("%.3f"):format(c[i]) or "-" end
		return table.concat(t, "/")
	end
	for i, o in ipairs(ALL) do
		if Under(o, d.child) and o:IsVisible() then
			local points = {}
			for n, p in ipairs(rawget(o, "points") or {}) do
				points[n] = table.concat({ tostring(p[1]), tostring(at[p[2]] or p[2]), tostring(p[3]), ("%.2f"):format(p[4] or 0), ("%.2f"):format(p[5] or 0) }, ",")
			end
			out[#out + 1] = table.concat({ i, o.kind, tostring(rawget(o, "textValue")), tostring(rawget(o, "file")), tostring(rawget(o, "crop")),
				tostring(rawget(o, "gray")), ("%.2f"):format(o.w or 0), ("%.2f"):format(o.h or 0), C(rawget(o, "color")), C(rawget(o, "ink")),
				tostring(rawget(o, "mouseOn")), tostring(o.enabled), table.concat(points, ";") }, " ")
		end
	end
	return table.concat(out, "\n")
end
-- FAULT: CreateFrame instead of d:Take; or a text, icon, edge, color, button or press of the draw before left on a piece.
for _, blizzard in ipairs({ false, true }) do
	T.case("K2 pooled, " .. (blizzard and "Blizzard Style" or "Daylight UI") .. ": drawn again, the same frames and nothing left of what was drawn between", function()
		for name, specs in pairs(PIECES) do
			local w = World({ blizzard = blizzard })
			local p = w.Page(419)
			local function Draw(spec)
				p.d:Begin()
				local y = p.d.y
				w.ns.Cards[name](p.d, spec)
				T.ok(p.d.y > y, name .. ": takes its height")
				p.d:Finish()
				return Shown(p.d)
			end
			local less = Draw(specs[2])
			local full = Draw(specs[1])
			T.ok(less ~= full and less ~= "", name .. ": (two draws that differ)")
			local made = #ALL
			T.eq(Draw(specs[2]), less, name .. ": the smaller one after the full one")
			T.eq(Draw(specs[1]), full, name .. ": the full one again")
			T.eq(#ALL, made, name .. ": no frame made")
			p.d:Begin()
			p.d:Finish()
			T.eq(Shown(p.d), "", name .. ": another tab's draw shows none of it")
			T.eq(Draw(specs[1]), full, name .. ": back on its tab")
		end
	end)
end

-- FAULT: no cap; or Restyle leaves large text at the size the font change gave it.
Case(BIG, "K3 large text: 72 at most, its height back after a font change", function()
	local w = World()
	local parent = CreateFrame("Frame", nil, UIParent)
	local small, large = w.ns.Cards.Big(parent, 31), w.ns.Cards.Big(parent, 100)
	T.eq(small.px, 31, "31")
	T.eq(large.px, 72, "100 asked: 72")
	small:SetFont("another", 13)
	large:SetFont("another", 13)
	w.ns.Cards.Restyle()
	T.ok(small.px == 31 and large.px == 72, "after Restyle: " .. tostring(small.px) .. ", " .. tostring(large.px))
end)

-- FAULT: a height for a bar with nothing on it; or its buttons made anew each draw.
Case(BAR, "K4 the Next Action bar: a height with something to do, 0 without, no frames made by a redraw", function()
	for _, bold in ipairs({ false, true }) do
		local w = World()
		local frame = CreateFrame("Frame", nil, UIParent)
		T.ok((w.ns.Cards.Bar(frame, w.ctx, bold) or 0) > 0, "something to do")
		w.ns.Cards.Bar(frame, w.ctx, bold)
		local made = #ALL
		w.ns.Cards.Bar(frame, w.ctx, bold)
		T.eq(#ALL, made, "drawn again: no frame made")
		w.ns.state.linked = true
		T.eq(w.ns.Cards.Bar(frame, w.ctx, bold), 0, "someone's linked recipes: none")
	end
end)

-- (The design's bar: 6 over and under, 2 between its two lines, 44 in all, so the lines are 30 together: here 13 and 17, given
-- by the case. How tall the client's fonts draw them is not known here.)
-- FAULT: TOP back at 8 (48 high); LEAD at 4; the button's height added to the words'.
Case(BAR, "K4.2 the Next Action bar: 44 high over two lines of 13 and 17", function()
	for _, bold in ipairs({ false, true }) do
		local w = World()
		w.ns.LookViews.Bar = function() return { label = "Next Action", title = "Learn", buttons = { { text = "Go", main = true } } } end
		local frame = CreateFrame("Frame", nil, UIParent)
		w.ns.Cards.Bar(frame, w.ctx, bold)
		local label, title = Says(frame, "Next Action"), Says(frame, "Learn")
		T.ok(label and title, "(its two lines)")
		rawset(label, "GetStringHeight", function() return 13 end)
		rawset(title, "GetStringHeight", function() return 17 end)
		T.eq(w.ns.Cards.Bar(frame, w.ctx, bold), 44, "44")
		T.eq(Button(frame, "Go").h, 24, "its button 24, inside it")
	end
end)

-- ---- K5: the icon that fills up ----------------------------------------------------------------------------------
-- The pieces of an icon drawn with `file`: color and gray copy, the line, the check, its 1 wide edges.
local function Icon(top, file)
	local got = { edges = {} }
	for _, t in ipairs(Seen(top, "Texture")) do
		if rawget(t, "file") == file then
			got[rawget(t, "gray") and "gray" or "color"] = t
		elseif rawget(t, "atlas") then
			if t.atlas == "common-icon-checkmark" then got.check = t end
		elseif t.h == 2 then
			got.line = t
		elseif t.w == 1 or t.h == 1 then
			got.edges[#got.edges + 1] = t
		end
	end
	return got
end
local WHOLE = "0.08 0.92 0.08 0.92"

-- FAULT: the color copy cropped from the top; no clamp under 0 or over 1; held / need with need 0; `part >= 1` for the check
-- asked of a plain icon too; max(1, ...) left out of the height.
T.case("K5.1 an icon 100 high: under 0, 0, a sliver, a half, all, over all, need 0, no need", function()
	local p = World().Page()
	for _, c in ipairs({
		-- held, need, color's height (nil: none), its crop, gray copy, line's place, check
		{ -5, 10, nil, nil, true, nil, false }, { 0, 10, nil, nil, true, nil, false },
		{ 1, 1000, 1, "0.08 0.92 0.92 0.92", true, 0, false },
		{ 5, 10, 50, "0.08 0.92 0.50 0.92", true, 49, false },
		{ 10, 10, 100, WHOLE, false, nil, true }, { 15, 10, 100, WHOLE, false, nil, true },
		{ 0, 0, 100, WHOLE, false, nil, true }, { 3, nil, 100, WHOLE, false, nil, false },
	}) do
		local what = tostring(c[1]) .. " of " .. tostring(c[2])
		local i = Icon(p.Draw("Card", { icon = 11, size = 100, title = "x", held = c[1], need = c[2] }), 11)
		T.eq(i.color ~= nil, c[3] ~= nil, what .. ": a colored part")
		if i.color then
			Near(i.color.h, c[3], what .. ": how high")
			T.eq(i.color.crop, c[4], what .. ": the picture's lower part")
			T.eq(i.color.points[1][1], "BOTTOMLEFT", what .. ": from the bottom")
		end
		T.eq(i.gray ~= nil, c[5], what .. ": the gray copy")
		if i.gray then T.eq(i.gray.crop, WHOLE, what .. ": all of it gray") end
		T.eq(i.line ~= nil, c[6] ~= nil, what .. ": the line")
		if i.line and c[6] then Near(i.line.points[1][5], c[6], what .. ": the line at the top of the fill") end
		T.eq(i.check ~= nil, c[7], what .. ": the check")
	end
end)

-- FAULT: the crop set before SetTexture, or only for a filling icon.
T.case("K5.2 the crop after another icon was on the same frame", function()
	local p = World().Page()
	p.Draw("Card", { icon = 11, size = 100, title = "x", held = 5, need = 10 })
	local made = #ALL
	local plain = Icon(p.Draw("Card", { icon = 12, size = 100, title = "x" }), 12)
	T.ok(plain.color and plain.color.crop == WHOLE and plain.color.h == 100, "plain after half: whole")
	T.ok(not (plain.gray or plain.line or plain.check), "nothing of the filling left")
	local half = Icon(p.Draw("Card", { icon = 13, size = 100, title = "x", held = 5, need = 10 }), 13)
	T.ok(half.color.crop == "0.08 0.92 0.50 0.92" and half.color.h == 50, "half after plain")
	T.eq(half.gray.crop, WHOLE, "its gray copy whole")
	T.eq(#ALL, made, "(the same frames)")
end)

-- FAULT: PartOf not handed to SetIcon in one of them; or a size changed.
T.case("K5.3 every piece with an icon fills it: half held, half high", function()
	local p = World().Page()
	local item = { itemID = 4306, held = 4, need = 8, amount = "4" }
	-- (The design's icons: 28, 32, 32, 48 and 48.)
	for _, e in ipairs({ { "Card", item, 14 }, { "Parts", { parts = { item } }, 16 }, { "Lane", { title = "x", rows = { item } }, 16 },
		{ "Poster", item, 24 }, { "Tile", item, 24 } }) do
		local i = Icon(p.Draw(e[1], e[2]), 9)
		T.ok(i.color and i.gray and i.line, e[1] .. ": both copies and the line")
		Near(i.color.h, e[3], e[1] .. ": half its size")
	end
end)

-- FAULT: a rim color left from the item before; or the item not waited for.
T.case("K5.4 the quality edge: its color; not known yet: a quiet one, and the item waited for", function()
	local p = World({ quality = { [4306] = 3 } }).Page()
	local function Edge(item)
		local i = Icon(p.Draw("Card", { itemID = item, title = "x" }), 9)
		T.eq(#i.edges, 4, "four edges")
		return i.edges
	end
	for _, t in ipairs(Edge(4306)) do T.ok(t.color[1] == 0 and t.color[2] == 0.4 and t.color[3] == 0.8, "a rare item's") end
	T.eq(p.d:Waiting(4306), false, "nothing to wait for")
	for _, t in ipairs(Edge(2321)) do T.eq(Name(t.color), "OFF", "not known yet") end
	T.eq(p.d:Waiting(2321), true, "waited for")
end)

-- ---- K6: both looks ----------------------------------------------------------------------------------------------
-- FAULT: Skin with its bevel; Box at every draw; Host.Inset's nil not tested; a box round a piece that has no ground.
T.case("K6 Box: five pieces, once each, no bevel; its inset in Blizzard Style alone", function()
	local BOXED = { Card = true, Poster = true, Lane = true, Tile = true, Profit = true }
	for _, blizzard in ipairs({ false, true }) do
		for name, specs in pairs(PIECES) do
			local w = World({ blizzard = blizzard })
			local p = w.Page()
			local f = p.Draw(name, specs[1])
			p.Draw(name, specs[2])
			p.Draw(name, specs[1])
			local calls = w.skins[f] or {}
			T.eq(#calls, BOXED[name] and 1 or 0, name .. ": a ground of its own")
			if calls[1] then T.eq(calls[1].noBevel, true, name .. ": no bevel") end
			local n = 0
			for _, i in ipairs(w.insets) do
				if i.on == f then
					n = n + 1
					T.ok(i.frame.points[1][1] == "ALL" and i.frame.points[1][2] == f, name .. ": the inset over all of it")
				end
			end
			T.eq(n, blizzard and BOXED[name] and 1 or 0, name .. ": insets")
		end
		local w = World({ blizzard = blizzard })
		local f = CreateFrame("Frame", nil, UIParent)
		T.ok(w.ns.Cards.Box(f) == f and w.ns.Cards.Box(f) == f, "Box answers its frame")
		T.eq(#w.skins[f], 1, "boxed twice: dressed once")
	end
end)

-- ---- K7: a kept layout -------------------------------------------------------------------------------------------
-- FAULT: `epoch` out of a key (words keep the places of the old font); or f.key never set (laid out at every draw).
T.case("K7 the same spec again: kept as laid out; the font changed: laid out anew", function()
	-- (The graph as Standard has it too: 40 high.)
	for _, e in ipairs({ { "Road", 1 }, { "Graph", 1 }, { "Graph", 2 }, { "Blocks", 1 } }) do
		local name, spec = e[1], PIECES[e[1]][e[2]]
		local w = World()
		local p = w.Page()
		p.Draw(name, spec)
		PLACED = 0
		p.Draw(name, spec)
		T.ok(PLACED <= 2, name .. " " .. e[2] .. ": kept (only the marker's dot moves): " .. PLACED .. " placed")
		T.ok(#w.styled > 0, "(told of a font or look change)")
		for _, fn in ipairs(w.styled) do fn() end
		PLACED = 0
		p.Draw(name, spec)
		T.ok(PLACED > 10, name .. " " .. e[2] .. ": after Restyle laid out again: " .. PLACED .. " placed")
	end
	local w = World()
	local p = w.Page()
	local spec = { road = Road({ 100 }, { flags = { { at = 150, before = 1, text = "Expert" } } }) }
	local function Flag() return Says(p.d.child, "Expert").parent.w end
	p.Draw("Road", spec)
	T.eq(Flag(), 38, "6 letters of 6 and 2")
	FONT = 2
	w.ns.Cards.Restyle()
	p.Draw("Road", spec)
	T.eq(Flag(), 74, "twice as wide a font: the flag as wide as its words")
end)

-- ---- K8: side by side, room, presses -------------------------------------------------------------------------------
-- FAULT: the gap counted once too often in `room`; a line's height taken by each piece alone; shares read as widths.
T.case("K8.1 Cards.Row: widths, places, a line as tall as its tallest, what doesn't fit on the next line", function()
	local w = World()
	local p = w.Page()                             -- (760 less 14 at each side: 732)
	local function Row(list, columns)
		p.d:Begin()
		w.ns.Cards.Row(p.d, list, columns)
		local y = p.d.y
		p.d:Finish()
		local out = {}
		for _, o in ipairs(ALL) do if o.parent == p.d.child and o:IsVisible() then out[#out + 1] = o end end
		return out, y
	end
	-- (One line of 14 with 6 over and under it: 26. A second line and 2 between them: 42.)
	local low, high = { "Card", { title = "a" } }, { "Card", { title = "b", sub = "more" } }
	local f, y = Row({ low, high, low }, 2)
	T.eq(#f, 3, "three pieces")
	T.ok(f[1].w == 364 and f[2].w == 364 and f[3].w == 364, "half of 728 each")
	T.ok(X(f[1]) == 14 and X(f[2]) == 382 and X(f[3]) == 14, "4 between them")
	T.ok(f[1].h == 42 and f[2].h == 42 and f[3].h == 26, "as tall as the tallest of its line")
	T.ok(Down(f[1]) == 8 and Down(f[2]) == 8 and Down(f[3]) == 54, "the third on the next line")
	T.eq(y, 84, "the page past both")
	f = Row({ low, low }, { 2, 1 })
	T.ok(f[1].w == 485 and f[2].w == 242 and X(f[2]) == 503, "two shares and one")
	f = Row({ low, low })
	T.ok(f[1].w == 364 and Down(f[2]) == 8, "no columns said: all on one line")
	f = Row({ { "Tile", {} }, { "Tile", {} }, { "Tile", {} }, { "Tile", {} }, { "Tile", {} } }, 5)
	for i = 1, 5 do T.ok(f[i].w == 143 and X(f[i]) == 14 + 147 * (i - 1), "tile " .. i .. " of five across") end
end)

-- FAULT: indent added to the place and not taken off the width; or `gap` ignored.
T.case("K8.2 a piece's indent and gap", function()
	local p = World().Page()
	local f = p.Draw("Card", { title = "a", indent = 20, gap = 0 })
	T.ok(X(f) == 34 and f.w == 712, "20 in, 20 less wide")
	T.eq(p.d.y, 8 + 26 + 8, "no room under it but the page's own foot")
end)

-- FAULT: `not o.rightClick` left out; the Shift press running onClick; the mouse left on for a piece without a press.
T.case("K8.3 presses: left, right only where asked for, Shift, none", function()
	local p = World().Page()
	local log = {}
	local function Spec(o)
		o.title = "x"
		o.onClick = function(button) log[#log + 1] = button end
		return o
	end
	local f = p.Draw("Card", Spec({}))
	local before = p.d:Presses()
	f.scripts.OnClick(f, "LeftButton")
	f.scripts.OnClick(f, "RightButton")
	T.eq(table.concat(log, " "), "LeftButton", "a right click isn't one")
	T.eq(p.d:Presses(), before + 1, "the page counts the press")
	T.eq(f.mouseOn, true, "it takes the mouse")
	f = p.Draw("Card", Spec({ rightClick = true, shift = { tip = "Remove", run = function() log[#log + 1] = "shift" end } }))
	f.scripts.OnClick(f, "RightButton")
	SHIFT = true
	f.scripts.OnClick(f, "LeftButton")
	SHIFT = false
	T.eq(table.concat(log, " "), "LeftButton RightButton shift", "a right click asked for; Shift does its own and nothing else")
	f.scripts.OnEnter(f)
	T.ok(TipSays("Remove"), "the tooltip says what Shift does")
	f = p.Draw("Card", { title = "x" })
	T.eq(TIP.owner, nil, "drawn as something else: no tooltip of before")
	T.eq(f.mouseOn, false, "nothing to press or say: no mouse")
end)

-- ---- reading a graph as it is seen -----------------------------------------------------------------------------------
-- Where something is drawn on `top`, worked out from its points and its size: l, r from its left; t, b down from its top.
-- nil: no place.
local function Rect(o, top)
	if o == top then return { l = 0, t = 0, r = o.w, b = o.h } end
	-- (A share of its own width or height, 0 to 1 -> where that is.)
	local function Share(point, low, high) return point:find(low) and 0 or point:find(high) and 1 or 0.5 end
	local x, y = {}, {}
	for _, p in ipairs(rawget(o, "points") or {}) do
		local point, rel, to, dx, dy = p[1], p[2], p[3], p[4], p[5]
		if type(rel) == "number" then rel, to, dx, dy = nil, nil, p[2], p[3] end
		local r = Rect(rel or o.parent, top)
		if not r then return nil end
		if point == "ALL" then return r end
		to = to or point
		x[Share(point, "LEFT", "RIGHT")] = r.l + (r.r - r.l) * Share(to, "LEFT", "RIGHT") + (dx or 0)
		y[Share(point, "TOP", "BOTTOM")] = r.t + (r.b - r.t) * Share(to, "TOP", "BOTTOM") - (dy or 0)
	end
	local function Span(at, size)
		if at[0] and at[1] then return at[0], at[1] end
		local from = at[0] or (at[1] and at[1] - size) or (at[0.5] and at[0.5] - size / 2)
		return from, from and from + size
	end
	local wide, tall = o.w, o.h
	if o.kind == "FontString" then wide, tall = wide > 0 and wide or TextWidth(o), tall > 0 and tall or o:GetStringHeight() end
	local l, r = Span(x, wide)
	local t, b = Span(y, tall)
	return l and t and { l = l, r = r, t = t, b = b } or nil
end
local function OwnTexts(f) return Seen(f, "FontString", function(fs) return fs.parent == f end) end
-- Whether a band is said: its word or its number.
local function BandShown(f, band)
	for _, fs in ipairs(OwnTexts(f)) do
		if Words(fs) == BAND[band[1]] or Words(fs) == tostring(band[2]) then return true end
	end
	return false
end

-- The columns and the caps on them, all there are, from left to right: x, w; h: how far its top is over the graph's floor;
-- foot: its bottom; color. Told by how strong they are: a column 0.45, faded 0.35 of that; a cap 1, faded 0.35.
local function Drawn(f)
	local function IsColumn(t)
		local a = rawget(t, "color") and t.color[4]
		return a ~= nil and (a == 0.45 or math.abs(a - 0.1575) < 1e-6)
	end
	local columns = Seen(f, "Texture", IsColumn)
	T.ok(columns[1] ~= nil, "(a graph with columns)")
	local plot = columns[1].parent
	local at = Rect(plot, f)
	local function List(textures)
		local out = {}
		for i, t in ipairs(textures) do
			local r = Rect(t, f)
			out[i] = { x = r.l - at.l, w = r.r - r.l, h = at.b - r.t, foot = at.b - r.b, color = t.color }
		end
		table.sort(out, function(a, b) return a.x < b.x end)
		return out
	end
	local caps = Seen(f, "Texture", function(t)
		return t.parent == plot and rawget(t, "color") ~= nil and not IsColumn(t) and Rect(t, f).t < at.b - 0.01
	end)
	return { plot = plot, cols = List(columns), caps = List(caps), w = at.r - at.l, high = at.b - at.t, floor = at.b }
end
-- `count` columns in all, each beginning where the one before ends, from one side of the graph to the other and inside it, and
-- each with its cap at its top.
local function Joined(d, count, what)
	for name, list in pairs({ column = d.cols, cap = d.caps }) do
		T.eq(#list, count, what .. ": how many, " .. name)
		local x = 0
		for i, c in ipairs(list) do
			local at = what .. ": " .. name .. " " .. i
			Near(c.x, x, at .. ": no space before it, nothing under it")
			Near(c.w, d.w / count, at .. ": as wide as the others")
			T.ok(c.foot >= -0.01 and c.h > 0 and c.h <= d.high + 0.01, at .. ": inside the graph")
			x = c.x + c.w
		end
		Near(x, d.w, what .. ": to the right edge, " .. name)
	end
	for i, c in ipairs(d.cols) do
		Near(c.foot, 0, what .. ": column " .. i .. ": from the floor")
		Near(d.caps[i].h, c.h, what .. ": cap " .. i .. ": at its column's top")
		Near(d.caps[i].h - d.caps[i].foot, math.min(4, c.h), what .. ": cap " .. i .. ": 4 high, or its column")
	end
end

-- The mark at the current skill, as it is seen: the word Current under the graph's floor, and the arrow: whatever narrow is
-- painted on the piece under the floor. (The step's line is there too: the cases' steps are wider than 24.) No name of a field.
local function Mark(f)
	local floor, word, arrow = Drawn(f).floor, nil, nil
	for _, fs in ipairs(OwnTexts(f)) do
		if Words(fs) == "Current" and Rect(fs, f).t >= floor then word = fs end
	end
	local parts = Seen(f, "Texture", function(t)
		local color, r = rawget(t, "color"), Rect(t, f)
		local painted = rawget(t, "file") ~= nil or rawget(t, "atlas") ~= nil or color ~= nil
		return painted and (not color or (color[4] or 1) > 0) and r ~= nil and r.t >= floor - 0.01 and r.r > r.l and r.r - r.l <= 24 and r.b > r.t
	end)
	for _, t in ipairs(parts) do
		local r = Rect(t, f)
		arrow = arrow or { l = r.l, r = r.r, t = r.t, b = r.b }
		arrow.l, arrow.r, arrow.t, arrow.b = math.min(arrow.l, r.l), math.max(arrow.r, r.r), math.min(arrow.t, r.t), math.max(arrow.b, r.b)
	end
	return word, arrow, parts
end
-- Both there: the arrow's middle at x, pointing up as far as it can be told here, the word under it, and nothing written over it
-- or over another text.
local function Marked(f, x, what)
	local word, arrow, parts = Mark(f)
	T.ok(word ~= nil, what .. ": the word Current under the graph")
	T.ok(arrow ~= nil, what .. ": an arrow")
	Near((arrow.l + arrow.r) / 2, x, what .. ": the arrow's middle at the left edge of the skill's point")
	local at = Rect(word, f)
	T.ok(arrow.b <= at.t + 0.01, ("%s: the word under the arrow: it ends at %.1f, the word begins at %.1f"):format(what, arrow.b, at.t))
	T.ok(at.l <= x + 0.01 and x <= at.r + 0.01, what .. ": and the arrow over it")
	T.ok(at.l >= -0.01 and at.r <= Drawn(f).w + 0.01, what .. ": the word inside the graph's sides")
	-- (A picture: only one named for its direction can be told. Bars alone: the first from the top isn't the widest.)
	local first, widest, pictures = nil, 0, false
	for _, t in ipairs(parts) do
		local file, r = tostring(rawget(t, "file") or rawget(t, "atlas") or ""):lower(), Rect(t, f)
		if file ~= "" then pictures = true end
		local top, bottom = (rawget(t, "crop") or "0 0 0 1"):match("^%S+ %S+ (%S+) (%S+)$")
		if file:find("down") then T.ok(tonumber(top) > tonumber(bottom), what .. ": a picture of a down arrow, upside down") end
		if file:find("up") then T.ok(tonumber(top) < tonumber(bottom), what .. ": a picture of an up arrow, as it is") end
		if not first or r.t < first.t then first = r end
		widest = math.max(widest, r.r - r.l)
	end
	if not pictures then T.ok(first.r - first.l < widest, what .. ": the arrow's tip is at its top") end
	local under = {}
	for _, fs in ipairs(OwnTexts(f)) do
		local r = Rect(fs, f)
		if r.t >= Drawn(f).floor then
			local clear = r.r <= arrow.l + 0.01 or r.l >= arrow.r - 0.01 or r.b <= arrow.t + 0.01 or r.t >= arrow.b - 0.01
			T.ok(clear, what .. ": the arrow doesn't cover " .. Words(fs))
			for _, o in ipairs(under) do
				T.ok(r.r <= o.r.l + 0.01 or r.l >= o.r.r - 0.01 or r.b <= o.r.t + 0.01 or r.t >= o.r.b - 0.01, what .. ": " .. Words(fs) .. " over " .. o.text)
			end
			under[#under + 1] = { r = r, text = Words(fs) }
		end
	end
	-- (The step's line, 2 high, under all of them: the arrow's room is counted in the piece's height.)
	for _, t in ipairs(Seen(f, "Texture", function(t) return t.parent == f and t.h == 2 and t.w > 24 end)) do
		for _, o in ipairs(under) do T.ok(o.r.b <= Rect(t, f).t + 0.01, what .. ": " .. o.text .. " over the step's line") end
	end
end
local function Unmarked(f, what)
	local word, arrow = Mark(f)
	T.ok(word == nil, what .. ": no word Current under the graph")
	T.ok(arrow == nil, what .. ": no arrow")
end

-- ---- K9: the graph's marker ----------------------------------------------------------------------------------------
-- A graph 400 wide, 10 points from 150 (40 each), its left edge at 100 on the screen; the step from 152, today 153.
local function Graph(o)
	local w = World()
	local g = { p = w.Page(428) }
	o = o or {}
	function g.Draw(id, today, from)
		g.f = g.p.Draw("Graph", { id = id or "a", at = At, view = View({ lo = 150, n = 10, from = from or 152, to = 158, today = today or 153, p = o.p }) })
		g.plot = nil
		for _, k in ipairs(Seen(g.f, "Frame")) do if k.scripts.OnMouseDown then g.plot = k end end
		return g
	end
	function g.Stands(s, what)
		T.ok(Says(g.f, "At " .. s) ~= nil, what .. ": the words of skill " .. s)
		local marker = Seen(g.plot, "Frame")[1]
		Near(marker.points[1][4], (s - 150 + 0.5) * 40, what .. ": the marker over it")
	end
	function g.Press(x, button)
		CURSOR, DOWN = x, true
		g.plot.scripts.OnMouseDown(g.plot, button or "LeftButton")
	end
	function g.To(x)
		CURSOR = x
		if g.plot.scripts.OnUpdate then g.plot.scripts.OnUpdate(g.plot, 0.02) end
	end
	function g.Following() return g.plot.scripts.OnUpdate ~= nil end
	return g.Draw()
end

-- FAULT: no clamp of the skill under the mouse; the right button taken; the drag's OnUpdate left after mouse up.
T.case("K9.1 the marker dragged: the left button, both ends, until mouse up", function()
	local g = Graph()
	T.eq(g.plot.mouseOn, true, "(the graph takes the mouse)")
	g.Stands(153, "at first, today")
	T.eq(g.Following(), false, "nothing runs by itself")
	g.Press(345, "RightButton")
	g.Stands(153, "a right click")
	T.eq(g.Following(), false, "a right click: nothing runs")
	g.Press(345)
	g.Stands(156, "pressed at 245 of 400")
	g.To(500)
	g.Stands(159, "at the right edge")
	g.To(5000)
	g.Stands(159, "past the right end")
	g.To(-5000)
	g.Stands(150, "past the left end")
	g.plot.scripts.OnMouseUp(g.plot, "RightButton")
	T.eq(g.Following(), true, "another button let go: still dragged")
	g.plot.scripts.OnMouseUp(g.plot, "LeftButton")
	T.eq(g.Following(), false, "mouse up: no OnUpdate left")
	g.To(345)
	g.Stands(150, "the mouse moved after it")
end)

-- FAULT: IsMouseButtonDown not asked (a release outside the game's window); or the OnHide script left out.
T.case("K9.2 the drag ends on a button let go unseen, and as the graph hides", function()
	local g = Graph()
	g.Press(345)
	DOWN = false
	g.To(5000)
	T.eq(g.Following(), false, "the button is up: no OnUpdate left")
	g.Stands(156, "and the marker where it was let go")
	g.Press(345)
	T.eq(g.Following(), true, "(dragged again)")
	g.p.win:Hide()
	T.eq(g.Following(), false, "the window hidden: no OnUpdate left")
	g.p.win:Show()
	g.Press(345)
	g.p.d:Begin()
	g.p.d:Finish()
	T.eq(g.Following(), false, "another tab: no OnUpdate left")
end)

-- FAULT: `if not left` out of UnderMouse (arithmetic on nil).
T.case("K9.3 GetLeft nil: no error, no move, no drag begun", function()
	local g = Graph()
	g.plot.noPlace = true
	g.Press(345)
	g.Stands(153, "pressed without a place")
	T.eq(g.Following(), false, "nothing to follow")
	g.plot.noPlace = nil
	g.Press(345)
	g.plot.noPlace = true
	g.To(5000)
	g.Stands(156, "the place lost while dragged")
	DOWN = false
	g.To(5000)
	T.eq(g.Following(), false, "and it still ends")
end)

-- FAULT: the marker sent home at every draw; f.id not kept; a marker nobody moved left behind when the skill goes up.
T.case("K9.4 the marker over redraws: where it was put, for that step alone; its buttons", function()
	local g = Graph()
	g.Draw("a", 154)
	g.Stands(154, "nobody moved it: with the skill")
	g.Press(385)
	g.plot.scripts.OnMouseUp(g.plot, "LeftButton")
	g.Draw("a", 154)
	g.Stands(157, "drawn again: where it was put")
	g.Draw("b", 154)
	g.Stands(154, "another step: today")
	Button(g.f, "-1"):Click()
	g.Stands(153, "-1")
	Button(g.f, "+1"):Click()
	Button(g.f, "+1"):Click()
	g.Stands(155, "+1 twice")
	Button(g.f, "Step Start"):Click()
	g.Stands(152, "Step Start")
	for _ = 1, 5 do Button(g.f, "-1"):Click() end
	g.Stands(150, "-1 past the first point")
	for _ = 1, 20 do Button(g.f, "+1"):Click() end
	g.Stands(159, "+1 past the last")
	Button(g.f, "Current"):Click()
	g.Stands(154, "Current")
	Marked(g.f, 160, "154")
	g.Draw("c", 100)
	g.Stands(152, "today isn't on it: the step's start")
	T.eq(#Reads(g.f, "Current"), 0, "and no Current button or mark")
	Unmarked(g.f, "today isn't on it")
end)

-- ---- K10: columns and bands ------------------------------------------------------------------------------------------
-- (Both looks have the one piece: Bold at its usual height, Standard at 40, Development/Design/card-look-compact.md. HIGHS: 100 for
-- heights that are read as percents, and Standard's own, where they are 0.4 of them.)
local HIGHS = { 100, 40 }
-- FAULT: 1 - p for the height; no clamp; `<=` for the past; today's own point faded; a height worked out by the usual 96.
-- (80 a point: 80 / 6 is 13.3, so 14, made odd: 15 slices, the eighth in the middle. A chance of 0: 1 high in both.)
T.case("K10.1 a point's middle: its height by its chance; all of the point faded when past", function()
	local p = World().Page(428)
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		local f = p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = 5, from = 150, to = 155, today = 152, bands = { { 1, 150 } }, p = { 1, 0.5, 0.25, 0, 1.5 } }) })
		local d = Drawn(f)
		Near(d.w, 400, name .. ": (80 a point)")
		Joined(d, 75, name)
		for i, h in ipairs(high == 100 and { 100, 50, 25, 1, 100 } or { 40, 20, 10, 1, 40 }) do
			local middle = d.cols[15 * (i - 1) + 8]
			Near(middle.h, h, name .. ": point " .. i)
			Near(middle.x + middle.w / 2, 80 * (i - 1) + 40, name .. ": the middle of point " .. i)
			for n = 15 * (i - 1) + 1, 15 * i do
				T.eq(d.cols[n].color[4] < 0.2, i <= 2, name .. ": point " .. i .. " faded, slice " .. n)
				T.eq(d.caps[n].color[4], i <= 2 and 0.35 or 1, name .. ": point " .. i .. ", its cap, slice " .. n)
			end
		end
	end
end)

-- FAULT: `cw - slim` for a width (a space from 6 units a point up); ceil left out of k; an even k left even (no middle slice);
-- k rounded and the slice's width not cw / k.
T.case("K10.7 no space between neighbours at 5, 6, 10, 14 and 40 units a point, at both heights", function()
	local p = World().Page()
	-- (Units a point, points, slices a point by hand: 1; 6 / 6 = 1; 10 / 6 up to 2, odd 3; 14 / 6 up to 3; 40 / 6 up to 7.)
	for _, e in ipairs({ { 5, 60, 1 }, { 6, 50, 1 }, { 10, 30, 3 }, { 14, 20, 3 }, { 40, 10, 7 } }) do
		local wide, n = e[1], e[2]
		local chances = {}
		for i = 1, n do chances[i] = i % 2 == 1 and 0.9 or 0.2 end
		p.d.fixed = wide * n + 28
		for _, high in ipairs(HIGHS) do
			local what = "Graph, " .. high .. " high, " .. wide .. " a point"
			local d = Drawn(p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = n, from = 150, to = 150 + n, today = 153, bands = { { 1, 150 }, { 2, 155 } }, p = chances }) }))
			Near(d.w, wide * n, what .. ": (its width)")
			Joined(d, n * e[3], what)
			for i = 1, n do Near(d.cols[e[3] * (i - 1) + (e[3] + 1) / 2].h, high * (i % 2 == 1 and 0.9 or 0.2), what .. ": the middle of point " .. i) end
		end
	end
end)

-- (14 a point: the slices' middles are a third of a point before its middle, on it, and a third after it. 40: sevenths. So from
-- 100 to 40 the two between are 80 and 60; from 90 to 20 the six are 80, 70, 60, 50, 40, 30. Before the first middle and after
-- the last one: flat.)
-- FAULT: steps instead of a slope; the slope from edge to edge (the middle off its chance); on past the first and last middle;
-- begun anew where a band or the past ends; the neighbour's color or fade on the slices before a point's middle.
T.case("K10.8 between two middles a straight line, flat at both ends, each slice in its own point's color; by hand", function()
	local p = World().Page()
	local function Check(what, n, wide, slices, chances, heights)
		p.d.fixed = wide * n + 28
		for _, high in ipairs(HIGHS) do
			local name = "Graph, " .. high .. " high"
			local d = Drawn(p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = n, from = 150, to = 150 + n, today = 151, bands = { { 1, 150 }, { 2, 152 } }, p = chances }) }))
			T.eq(#d.cols, n * slices, name .. ", " .. what .. ": slices")
			for i, h in pairs(heights) do
				Near(d.cols[i].h, h * high / 100, name .. ", " .. what .. ": slice " .. i)
				Near(d.caps[i].h, h * high / 100, name .. ", " .. what .. ": the cap of slice " .. i)
			end
			-- (150 past; 151 the current one, orange too; yellow from 152 on.)
			for i, c in ipairs(d.cols) do
				local point = math.ceil(i / slices)
				for part, of in pairs({ slice = c, cap = d.caps[i] }) do
					T.eq(Name(of.color), point <= 2 and "Orange" or "Yellow", name .. ", " .. what .. ": the color of " .. part .. " " .. i)
				end
				T.eq(c.color[4] < 0.2, point == 1, name .. ", " .. what .. ": slice " .. i .. " faded")
			end
		end
	end
	local chances, heights = { 1, 0.4, 0.7 }, { 100, 100, 80, 60, 40, 50, 60, 70, 50, 30, 10, 10 }
	for i = 4, 19 do chances[i] = 0.1 end
	chances[20] = 0.4
	for i = 13, 56 do heights[i] = 10 end
	heights[57], heights[58], heights[59], heights[60] = 20, 30, 40, 40
	Check("14 a point", 20, 14, 3, chances, heights)
	chances, heights = { 0.9, 0.2 }, { 90, 90, 90, 90, 80, 70, 60, 50, 40, 30, 20, 30, 40, 50, 60, 70, 80 }
	for i = 3, 10 do chances[i] = 0.9 end
	for i = 18, 70 do heights[i] = 90 end
	Check("40 a point", 10, 40, 7, chances, heights)
end)

-- FAULT: an even number of slices; the line drawn from edge to edge: the dot over or under it wherever the chance changes.
T.case("K10.9 the marker's dot stands on the line at every point, at that point's chance", function()
	local p = World().Page(428)
	local percents = { 90, 20, 90, 20, 50, 50, 70, 10, 100, 30 }
	local chances = {}
	for i, h in ipairs(percents) do chances[i] = h / 100 end
	for _, high in ipairs(HIGHS) do
		-- (An id for each height: another step, so the marker starts at 150 again.)
		local f = p.Draw("Graph", { id = "high " .. high, high = high, view = View({ lo = 150, n = 10, from = 150, to = 160, today = 150, bands = { { 1, 150 }, { 2, 155 } }, p = chances }) })
		for i, percent in ipairs(percents) do
			if i > 1 then Button(f, "+1"):Click() end
			local h, what = percent * high / 100, high .. " high, point " .. i
			local d = Drawn(f)
			local dot = Seen(d.plot, "Texture", function(t) return t.parent ~= d.plot and t.w == 9 and t.h == 9 end)[1]
			T.ok(dot ~= nil, "(the dot)")
			local at, floor = Rect(dot, f), d.floor
			local x = (at.l + at.r) / 2
			Near(x, 40 * i - 20, what .. ": the dot over its middle")
			Near(floor - (at.t + at.b) / 2, h, what .. ": the dot at its chance")
			local under
			for _, c in ipairs(d.cols) do if c.x < x and x < c.x + c.w then under = c end end
			T.ok(under ~= nil, what .. ": a slice under the dot")
			Near(under.h, h, what .. ": the line where the dot stands")
		end
	end
end)

-- FAULT: Rest with the number of points, not of slices; or for the columns alone, the caps of before left in the air.
T.case("K10.10 the same piece drawn with fewer slices: none of those before left", function()
	local p = World().Page()
	local first
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		-- (Width, points, slices in all: 7, 1, 7 and 11 a point.)
		for i, e in ipairs({ { 400, 10, 70 }, { 300, 50, 50 }, { 400, 10, 70 }, { 300, 5, 55 } }) do
			p.d.fixed = e[1] + 28
			local f = p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = e[2], from = 150, to = 150 + e[2] }) })
			first = first or f
			T.ok(f == first, name .. ": (the same piece)")
			Joined(Drawn(f), e[3], name .. ", draw " .. i)
		end
	end
end)

-- FAULT: the arrow at the point's middle, or moved with its word at the graph's ends; hung on the first free number; left there
-- by the draw before; `<=` for the graph's end; its room not counted, so the numbers stand in it or on the step's line.
T.case("K10.11 an up arrow with Current under it, at the skill's own place; neither when the skill isn't on the graph", function()
	local p = World().Page()
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		for _, e in ipairs({ { 5, 60 }, { 14, 20 }, { 40, 10 } }) do
			local wide, n = e[1], e[2]
			p.d.fixed = wide * n + 28
			local function Put(today)
				return p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = n, from = 150, to = 150 + n, today = today, bands = { { 1, 150 }, { 2, 153 } } }) })
			end
			local what = name .. ", " .. wide .. " a point: "
			-- (150 and 153 have a band's number of their own at the very place.)
			local on = { { 153, 3 * wide, "in the middle" }, { 150, 0, "the first point" }, { 149 + n, wide * (n - 1), "the last point" } }
			local off = { { 100, "long past it" }, { 150 + n, "one past its end" }, { 149, "one before it" }, { nil, "no skill" } }
			for _, a in ipairs(on) do
				local f = Put(a[1])
				Marked(f, a[2], what .. a[3])
				T.ok(BandShown(f, { 1, 150 }) and BandShown(f, { 2, 153 }), what .. a[3] .. ": both bands said")
				for _, no in ipairs(off) do
					Unmarked(Put(no[1]), what .. no[2] .. ", drawn after " .. a[3])
					Marked(Put(a[1]), a[2], what .. a[3] .. ", again")
				end
			end
		end
	end
end)

-- FAULT: one of the places that said Today left as it was: the button, the mark, the words over graph or blocks, a block's
-- tooltip, the road's flag.
T.case("K10.12 no piece says Today: Current, in every place", function()
	for name, specs in pairs(PIECES) do
		local p = World().Page()
		for i, spec in ipairs(specs) do
			local f, said = p.Draw(name, spec), {}
			local function Hear(text)
				T.ok(not text:lower():find("today", 1, true), name .. " " .. i .. " says: " .. text)
				said[text] = (said[text] or 0) + 1
			end
			for _, fs in ipairs(Seen(f, "FontString")) do Hear(Words(fs)) end
			for _, b in ipairs(Seen(p.d.child, "Button")) do
				if b.scripts.OnEnter then
					TIP:Hide()
					b.scripts.OnEnter(b)
					for _, line in ipairs(TIP.lines) do Hear(line) end
					if b.scripts.OnLeave then b.scripts.OnLeave(b) end
				end
			end
			TIP:Hide()
			if i == 1 then
				if name == "Graph" then T.eq(said["Current"], 2, "the graph: its button and its mark") end
				if name == "Graph" then T.eq(said["Current: 155 · Orange"], 1, "the graph: the words over it") end
				if name == "Blocks" then T.eq(said["Current: 155 · Orange"], 2, "the blocks: the words over them and the block's tooltip") end
				if name == "Road" then T.eq(said["Current: 165"], 1, "the road: its flag") end
			end
		end
	end
end)

-- FAULT: the old 170; o.high not read; the plot of the draw before kept when only the height differs (it left out of the key).
T.case("K10.6 the graph is 96 high where the page asks for none (Bold), and 40 where it asks for that (Standard)", function()
	-- (Four points on 732, 372 and 332: 183, 93 and 83 each, so 31, 17 (16 made odd) and 15 (14 made odd) slices a point.)
	for width, slices in pairs({ [760] = 31, [400] = 17, [360] = 15 }) do
		local p = World().Page(width)
		local tall = {}
		for i, asked in ipairs({ false, 40, false }) do
			local high, what = asked or 96, ("draw %d at %d, %s asked"):format(i, width, tostring(asked))
			-- (Its first point is sure: at its middle the line is as high as the plot.)
			local f = p.Draw("Graph", { id = "x", high = asked or nil, view = View({ lo = 150, n = 4, from = 150, to = 154, bands = { { 1, 150 } }, p = { 1, 0.5, 0.5, 0.5 } }) })
			local d = Drawn(f)
			local most = 0
			for _, c in ipairs(d.cols) do most = math.max(most, c.h) end
			T.eq(#d.cols, 4 * slices, what .. ": (its slices)")
			Near(most, high, what .. ": how high")
			Near(d.high, high, what .. ": the plot")
			tall[i] = f.h
		end
		Near(tall[1] - tall[2], 56, "at " .. width .. ": the whole piece is as much lower as its plot")
		Near(tall[3], tall[1], "at " .. width .. ": and as tall as before again")
	end
end)

-- (The words and the numbers under the columns; each number's middle against its own skill.)
-- FAULT: the band's word out (color alone); its word in another color; the number at the band's end.
T.case("K10.2 bands by word and number, each number at its own skill", function()
	local p = World().Page(428)
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		local v = View({ lo = 150, n = 20, from = 150, to = 165, today = 155, bands = { { 1, 150 }, { 2, 160 } } })
		local f = p.Draw("Graph", { id = "x", high = high, view = v, reach = "This step" })
		for i, word in ipairs({ "Orange", "Yellow" }) do
			local fs = Says(f, word)
			T.ok(fs and Name(fs.ink) == word, name .. ": " .. word .. " said in its color")
			Near(X(fs), 200 * (i - 1), name .. ": " .. word .. " over its first column")
		end
		for text, x in pairs({ ["160"] = 200, ["165"] = 300, Current = 100 }) do
			local fs
			for _, o in ipairs(OwnTexts(f)) do if Words(o) == text then fs = o end end
			T.ok(fs ~= nil, name .. ": " .. text .. " under it")
			Near(X(fs) + fs.w / 2, x, name .. ": " .. text .. " in its place")
		end
		T.ok(Says(f, "This step") ~= nil, name .. ": the step's part said")
	end
end)

-- (Part 3 of the plan: never color alone.)
-- FAULT: a narrow band's number dropped because Current or the step's start stands there: its color says it alone.
T.case("K10.3 a band too narrow for its word has its number", function()
	local p = World().Page(428)
	local v = View({ lo = 150, n = 20, from = 150, to = 165, today = 158, bands = { { 1, 150 }, { 2, 158 }, { 3, 159 } } })
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		local f = p.Draw("Graph", { id = "x", high = high, view = v })
		for _, band in ipairs(v.bands) do T.ok(BandShown(f, band), name .. ": " .. BAND[band[1]] .. " from " .. band[2] .. ": its word or its number") end
	end
end)

-- FAULT: a band that begins before the graph clamped to its edge with its number: "100" written where 150 is.
T.case("K10.4 no number at a skill that isn't its own", function()
	local p = World().Page(428)
	for _, high in ipairs(HIGHS) do
		local name = "Graph, " .. high .. " high"
		local f = p.Draw("Graph", { id = "x", high = high, view = View({ lo = 150, n = 20, from = 155, to = 165, today = 160, bands = { { 1, 100 }, { 2, 160 } } }) })
		for _, fs in ipairs(OwnTexts(f)) do
			local s = Words(fs):match("^%d+$") and tonumber(Words(fs))
			if s then T.ok(s >= 150 and s <= 170, name .. ": " .. s .. " written on a graph from 150 to 170") end
		end
	end
end)

-- FAULT: the block count off by one; numbers on every block of a long step; the legend's skill left out.
T.case("K10.5 blocks: one a point, their numbers, a legend with words and skills", function()
	local p = World().Page()
	local function Blocks(n, from)
		local f = p.Draw("Blocks", { view = View({ lo = from, n = n, from = from, to = from + n, today = from + 2, bands = { { 1, from }, { 2, from + 6 } } }), reach = "This step" })
		local blocks = Seen(f, "Texture", function(t) return t.w == 22 and t.h == 22 end)
		local numbers = Seen(f, "FontString", function(fs) return Words(fs):match("^%d+$") ~= nil end)
		return f, blocks, numbers
	end
	local f, blocks, numbers = Blocks(12, 150)
	T.eq(#blocks, 12, "12 points")
	T.eq(#numbers, 12, "each with its skill")
	T.ok(Says(f, "Orange 150 · Yellow 156") ~= nil, "the legend")
	for i, b in ipairs(blocks) do
		T.eq(Name(b.color), i <= 6 and "Orange" or "Yellow", "block " .. i)
		T.eq(b.color[4], i <= 2 and 0.2 or 0.55, "block " .. i .. (i <= 2 and ": past" or ": to come"))
	end
	f, blocks, numbers = Blocks(30, 151)
	T.eq(#blocks, 30, "30 points")
	T.eq(#numbers, 7, "a long step: its first, then every fifth (155 to 180)")
	for _, b in ipairs(blocks) do T.ok(X(b) + 22 <= f.w, "none past the edge") end
end)

-- ---- K11: the road ---------------------------------------------------------------------------------------------------
-- (A stop's frame is 118 high: 48 for its column, 4, the icon's 28, 4, the segment's 20, 14 for its number.)
local function Stops(f) return Seen(f, "Button", function(b) return b.parent == f and b.h == 118 end) end
local function Flags(f) return Seen(f, "Button", function(b) return b.parent == f and b.h == 14 end) end
local function Column(stop) return Seen(stop, "Texture", function(t) return t.w == 16 end)[1] end

-- FAULT: `s.cost or 0` for the column (a sliver for no price); the scale taken from the first stop; "0c" in the tooltip.
T.case("K11.1 a cost as a column; no cost: no column, and No Price Yet", function()
	local p = World().Page()
	local f = p.Draw("Road", { road = Road({ 1000, 500, false }) })
	local s = Stops(f)
	T.eq(#s, 3, "three stops")
	for i, h in ipairs({ 48, 24 }) do Near(Column(s[i]).h, h, "stop " .. i) end
	T.eq(Column(s[3]), nil, "no price: no column")
	for i, b in ipairs(s) do Near(b.w, 244, "stop " .. i .. ": a third of the room") end
	s[3].scripts.OnEnter(s[3])
	T.ok(TipSays("No Price Yet") and not TipSays("0c"), "its tooltip says so")
	s[2].scripts.OnEnter(s[2])
	T.ok(TipSays("500c") and not TipSays("No Price Yet"), "a price: the tooltip has it")
	T.ok(Says(f, "Largest Cost: Stop 1 · 1000c") ~= nil, "the largest cost by its name")
	f = p.Draw("Road", { road = Road({ 1000, 500, false }, { ah = true }) })
	T.ok(Says(f, "Largest Cost (Estimate): Stop 1 · 1000c") ~= nil, "with an Auction House price: Estimate")
	f = p.Draw("Road", { road = Road({ false, false }) })
	T.ok(not Holds(f, "Largest Cost") and not Column(Stops(f)[1]) and not Column(Stops(f)[2]), "no price at all: no column, no largest")
end)

-- FAULT: a flag after the last stop looked up at stops[n + 1] (an error), or stood at the last stop's start.
T.case("K11.2 flags: after the last step at the road's end, Current inside its step", function()
	local p = World().Page()
	local function Pole(flag) return X(flag) + X(Seen(flag, "Texture", function(t) return t.w == 1 end)[1]) end
	local road = Road({ 100, 100, 100 }, { today = 155, flags = { { at = 180, before = 4, text = "Expert", amount = "9c" } } })
	local f = p.Draw("Road", { road = road })
	T.eq(#Flags(f), 2, "Current and the rank")
	local last = Says(f, "Expert · 9c")
	T.ok(last ~= nil, "the rank's words and price")
	Near(Pole(last.parent), 731, "it stands at the end of 732")
	T.ok(X(last.parent) >= 0 and X(last.parent) + last.parent.w <= 732, "its words inside")
	Near(Pole(Says(f, "Current: 155").parent), 122, "Current: halfway through the first 244")
	-- (On two lines it stands on the last one.)
	local costs = {}
	for i = 1, 20 do costs[i] = 100 end
	f = p.Draw("Road", { road = Road(costs, { flags = { { at = 350, before = 21, text = "Expert" } } }) })
	local flag, first = Flags(f)[1], Down(Stops(f)[1])
	Near(Pole(flag), 731, "after the last of 20")
	T.ok(Down(flag) >= first + 118, "on the last line, not the first")
end)

-- (40 at least: 18 to a line of 732.)
-- FAULT: ceil(n / rows) left out (18 stops on one line and 2 on the next); STOP no longer the least width.
T.case("K11.3 18 stops on one line, 20 on two of 10, none under 40 or past the edge", function()
	local p = World().Page()
	for n, lines in pairs({ [18] = { 18 }, [20] = { 10, 10 }, [33] = { 17, 16 }, [40] = { 14, 14, 12 } }) do
		local costs = {}
		for i = 1, n do costs[i] = 10 * i end
		local f = p.Draw("Road", { road = Road(costs) })
		local at, order = {}, {}
		for _, s in ipairs(Stops(f)) do
			local y = Down(s)
			if not at[y] then
				at[y] = { n = 0, x = 0 }
				order[#order + 1] = at[y]
			end
			at[y].n = at[y].n + 1
			T.ok(s.w >= 40, n .. " stops: at least 40 wide")
			Near(X(s), at[y].x, n .. " stops: beside the one before")
			at[y].x = X(s) + s.w
			T.ok(at[y].x <= 732.01, n .. " stops: inside")
		end
		T.eq(#order, #lines, n .. " stops: lines")
		for i, want in ipairs(lines) do T.eq(order[i].n, want, n .. " stops: line " .. i) end
	end
end)

-- The skills under a road of stops from 210, `by` points each: { ["210"] = where it begins, from the road's left and top }.
local function Ticks(p, n, by)
	local costs = {}
	for i = 1, n do costs[i] = 100 end
	local road = Road(costs)
	for i, s in ipairs(road.stops) do s.from, s.to = 210 + by * (i - 1), 210 + by * i end
	road.from, road.to = 210, 210 + by * n
	local f = p.Draw("Road", { road = road })
	local out, stops = { n = 0 }, Stops(f)
	T.eq(#stops, n, "(" .. n .. " stops)")
	for i, b in ipairs(stops) do
		local fs = Says(b, tostring(road.stops[i].from))
		if fs then
			out[tostring(road.stops[i].from)] = { X(b) + X(fs), Down(b) + Down(fs) }
			out.n = out.n + 1
		end
	end
	out.last = Says(f, tostring(road.to))
	return out
end
-- (18 stops of 5 points on 732: 40.67 each, so the last begins at 691.33 and the road's own number ends at 732. Two numbers
-- of the same width and the 6 between them fit on the last stop up to 17 wide: 17 + 6 + 17 = 40.)
-- FAULT: the ticks from the left (300 left out, not 295); TICK_GAP dropped; a hidden one still measured against.
T.case("K11.6 the skills under the road: the one before the end left out when it would touch it, never the end's own", function()
	-- (A letter is 6 wide: FONT makes three of them 17, 18 and 19, each rounded up.)
	for _, e in ipairs({ { 0.92, 17, true }, { 1, 18, false }, { 1.05, 19, false } }) do
		local p = World().Page()
		FONT = e[1]
		local wide, at = e[2], Ticks(p, 18, 5)
		local what = "numbers " .. wide .. " wide"
		T.ok(at.last, what .. ": 300 shows")
		for from = 210, 290, 5 do T.ok(at[tostring(from)], what .. ": " .. from .. " shows") end
		T.eq(at["295"] ~= nil, e[3], what .. ": 295 " .. (e[3] and "shows" or "is left out"))
		T.eq(at.n, e[3] and 18 or 17, what .. ": how many under the stops")
		-- (None shown runs into the next one shown.)
		local ends = 732 - wide
		for from = 295, 210, -5 do
			local t = at[tostring(from)]
			if t then
				T.ok(t[1] + wide + 6 <= ends + 0.01, what .. ": " .. from .. " ends 6 before the next")
				ends = t[1]
			end
		end
	end
end)
-- FAULT: `rowOf[i] ~= edgeRow` left out: the first line's last stops measured against the second line's first number, at the
-- left edge, so the whole first line loses its numbers.
T.case("K11.7 a road on two lines: each line's numbers measured on that line alone", function()
	for _, n in ipairs({ 19, 20 }) do
		local at = Ticks(World().Page(), n, 5)
		T.eq(at.n, n, n .. " stops, 10 on the first line: every number shows")
		T.ok(at.last, n .. " stops: and the end's")
		T.ok(at["210"][2] < at["260"][2], n .. " stops: (260 is on the second line)")
		T.ok(at["255"][2] == at["210"][2] and at["255"][1] > at["260"][1], n .. " stops: 255, over it and further right, too")
	end
end)

-- FAULT: presses set only when the road is laid out anew (a kept layout then hands over the old plan's stops).
T.case("K11.4 a press hands over its own stop or flag of this draw; a gap and Current take none", function()
	local p = World().Page()
	for draw = 1, 2 do
		local road = Road({ 100, 100, 100 }, { today = 155, gap = 2, flags = { { at = 170, before = 3, text = "Expert", where = "Town" } } })
		local stop, flag
		local f = p.Draw("Road", { road = road, onPick = function(s) stop = s end, onFlag = function(e) flag = e end })
		local s = Stops(f)
		s[3]:Click()
		T.ok(stop == road.stops[3], "draw " .. draw .. ": the third stop")
		stop = nil
		s[2]:Click()
		T.eq(stop, nil, "draw " .. draw .. ": a gap")
		s[2].scripts.OnEnter(s[2])
		T.ok(TipSays("No Recipe Gives Skill Here"), "the gap says what it is")
		Says(f, "Expert").parent:Click()
		T.ok(flag == road.flags[1], "draw " .. draw .. ": the rank")
		T.eq(Says(f, "Current: 155").parent.mouseOn, false, "Current: nothing to press")
	end
end)

-- FAULT: V.Road drops a rank after the last step; or math.min(before, #steps) stands it before the last.
T.case("K11.5 LookViews.Road over a plan with a rank after its last step, drawn", function()
	local w = World()
	w.plan.ranks[2] = { rank = { name = "Artisan", kind = "trainer", fee = 20000, skill = 190, cap = 225, level = 35 }, before = 4, at = 190 }
	local road = w.ns.LookViews.Road(w.plan, LINE)
	T.eq(#road.stops, 3, "a stop for each step")
	T.ok(road.stops[3].gap == true and road.stops[1].label == "1" and road.stops[2].label == "2", "two steps and the gap")
	T.eq(#road.flags, 2, "both ranks")
	T.ok(road.flags[1].before == 1 and road.flags[2].before == 4 and road.flags[2].at == 190, "each before its stop, the last after them all")
	T.eq(road.highestAt, 2, "the largest cost: the second step's 84000")
	T.eq(road.highest, 84000, "its copper")
	local f = w.Page().Draw("Road", { road = road })
	T.eq(#Stops(f), 3, "drawn")
	T.eq(#Flags(f), 3, "both ranks and Current")
	T.ok(Holds(f, "Artisan"), "the later rank by its name")
end)

-- (WCAG's contrast. The segment lies half through on the card, whose own ground is dark: on black and on a lighter one.)
-- FAULT: the picked stop's segment at 0.85, white on gold; or its number gray once it is done.
T.case("K11.8 the picked stop's number can be read on its segment, done or not", function()
	local function Light(c)
		local out = {}
		for i = 1, 3 do out[i] = c[i] <= 0.03928 and c[i] / 12.92 or ((c[i] + 0.055) / 1.055) ^ 2.4 end
		return 0.2126 * out[1] + 0.7152 * out[2] + 0.0722 * out[3]
	end
	local p = World().Page()
	for what, today in pairs({ picked = 150, ["picked and done"] = 160 }) do
		local road = Road({ 100, 100, 100 }, { today = today })
		T.ok(road.stops[1].picked and road.stops[1].done == (today == 160), "(the first stop is " .. what .. ")")
		local stop = Stops(p.Draw("Road", { road = road }))[1]
		local segments = Seen(stop, "Texture", function(t) return t.h == 20 and t.w ~= 16 and rawget(t, "color") ~= nil end)
		T.eq(#segments, 1, what .. ": its segment")
		local fill, number = segments[1].color, Says(stop, "1")
		T.eq(Name(fill), "ACCENT", what .. ": in the accent")
		T.ok(number ~= nil, what .. ": its number")
		for _, ground in ipairs({ { 0, 0, 0 }, { 0.15, 0.15, 0.16 } }) do
			local under, a = {}, fill[4] or 1
			for i = 1, 3 do under[i] = fill[i] * a + ground[i] * (1 - a) end
			local x, y = Light(number.ink), Light(under)
			local contrast = (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
			T.ok(contrast >= 4.5, ("%s, on a ground of %.2f: contrast %.2f, at least 4.5"):format(what, ground[1], contrast))
		end
	end
end)

-- ---- K12: the bar's secure button --------------------------------------------------------------------------------------
-- FAULT: Disarm left out, or after the views are asked; a grayed button armed; the pooled button of the draw before kept.
T.case("K12 the secure action: on the bar's button that has it now, dropped before the next draw", function()
	for _, bold in ipairs({ false, true }) do
		local w = World()
		local armed = {}
		w.ns.SecureOver.Arm = function(b, spec) armed[b] = spec end
		local frame = CreateFrame("Frame", nil, UIParent)
		local buttons, asked
		w.ns.LookViews.Bar = function()
			asked = true
			T.eq(next(armed), nil, "nothing armed while the bar is asked what it shows")
			return buttons and { label = "Next Action", title = "Learn", buttons = buttons } or nil
		end
		local function Draw(list)
			buttons, asked = list, false
			local h = w.ns.Cards.Bar(frame, w.ctx, bold)
			T.ok(asked, "(asked)")
			local text
			for b, spec in pairs(armed) do
				T.eq(text, nil, "one button at most")
				T.ok(b:IsVisible(), "one that is seen")
				text = Words(b.text) .. " " .. tostring(spec)
			end
			return text, h
		end
		local text, h = Draw({ { text = "Learn Pattern", main = true, secure = "learn" }, { text = "Go" } })
		T.eq(text, "Learn Pattern learn", "the main button's")
		T.ok(h > 0, "a height")
		T.eq((Draw({ { text = "Learn Pattern", main = true, secure = "learn", off = true }, { text = "Go" } })), nil, "grayed: none")
		T.eq((Draw({ { text = "Queue This Step", main = true }, { text = "Open", secure = "open" } })), "Open open", "a small button's")
		T.eq((Draw({ { text = "Queue This Step", main = true }, { text = "Go" } })), nil, "the same frames, nothing secure: none")
		Draw({ { text = "Learn Pattern", main = true, secure = "learn" } })
		text, h = Draw(nil)
		T.ok(text == nil and h == 0, "nothing to do: none, and no height")
		T.eq(#Seen(frame, "Button"), 0, "and no button")
	end
end)

-- FAULT: the wait kept for good (every later draw of that item redraws the bar); or no wait at all.
T.case("K12.2 a name not known yet: waited for by the bar, let go with the next draw", function()
	local w = World()
	local frame = CreateFrame("Frame", nil, UIParent)
	local waits = { 2321 }
	w.ns.LookViews.Bar = function() return { label = "Next Action", title = "x", buttons = {}, waits = waits } end
	w.ns.Cards.Bar(frame, w.ctx, false)
	T.eq(w.ns.Items.Waiting(2321, frame), true, "waited for")
	waits = {}
	w.ns.Cards.Bar(frame, w.ctx, false)
	T.eq(w.ns.Items.Waiting(2321, frame), false, "let go")
end)

-- ---- K13: profit ---------------------------------------------------------------------------------------------------------
-- (732 wide: the bars are 160 long and end 8 from the edge, so from 564; the list's largest 5160: 2580 copper are 80.)
local function Bars(f)
	local out = {}
	for _, t in ipairs(Seen(f, "Texture", function(t) return t.h == 8 end)) do
		out[#out + 1] = ("%d %.0f+%.0f %s"):format(Down(t), X(t), t.w, Name(t.color))
	end
	table.sort(out)
	for i, s in ipairs(out) do out[i] = s:gsub("^%d+ ", "") end
	return table.concat(out, ", ")
end

-- FAULT: the difference drawn from 0; a loss in the profit's color; `cost or 0` for a cost not known; a bar left over.
T.case("K13.1 cost, sale and the difference; a loss; a cost or sale not known; no price", function()
	local p = World().Page()
	local function Draw(o)
		o.title, o.most = "Belt", 5160
		return p.Draw("Profit", o)
	end
	local f = Draw({ cost = 2580, sale = 5160, profit = 2580 })
	T.eq(Bars(f), "564+80 LABEL, 564+80 VALUE, 644+80 GOOD", "a profit: the cost; the sale up to the cost, then what is over it")
	T.eq(Name(Says(f, "+2580c").ink), "GOOD", "its amount, with its sign")
	T.ok(Says(f, "Cost per Craft: 2580c") and Says(f, "Sale per Craft (Estimate): 5160c"), "both figures by their words")
	f = Draw({ cost = 2580, costAH = true, sale = 5160, profit = 2580 })
	T.ok(Says(f, "Cost per Craft (Estimate): 2580c") ~= nil, "a cost with an Auction House price: Estimate")
	f = Draw({ cost = 5160, sale = 2580, profit = -2580 })
	T.eq(Bars(f), "564+160 LABEL, 564+80 VALUE, 644+80 BAD", "a loss: what the sale doesn't reach")
	T.eq(Name(Says(f, "-2580c").ink), "BAD", "its amount, with its sign")
	for _, o in ipairs({ { cost = 2580, profit = 1290 }, { sale = 2580, profit = 1290 } }) do
		f = Draw(o)
		T.eq(Bars(f), "564+40 GOOD", "one of them not known: the profit alone")
		-- (Since repair V3 the profit says "Profit per Craft" itself; a cost or a sale is still not said.)
		T.ok(not Holds(f, "Cost per Craft") and not Holds(f, "Sale per Craft") and not Holds(f, ": 0c"), "nothing said of either")
	end
	T.eq(Bars(Draw({ profit = -1290 })), "564+40 BAD", "a loss alone")
	f = Draw({})
	T.eq(Bars(f), "", "no profit known: no bar")
	T.eq(Name(Says(f, "No Price Yet").ink), "WARN", "said")
end)

-- (Repair V3 of the plan: the amount itself says so, with or without a label.)
-- FAULT: costAH or saleAH not read where the profit stands alone.
T.case("K13.2 a profit from an Auction House price says Estimate without the page's help", function()
	local p = World().Page()
	for _, o in ipairs({ { saleAH = true }, { costAH = true } }) do
		local f = p.Draw("Profit", { title = "Belt", profit = 1290, most = 5160, saleAH = o.saleAH, costAH = o.costAH })
		T.ok(Holds(f, "Estimate"), (o.saleAH and "the sale's" or "the cost's") .. " price is the Auction House's")
	end
end)

-- ---- K14: what the views hand over ---------------------------------------------------------------------------------------
-- An item bought at both places, a vendor's, one to gather, one without a price.
local function Bought(w)
	local function Row(o)
		for _, k in ipairs({ "held", "gather", "make", "dust", "vendorUnits", "ahUnits", "missing", "buy" }) do o[k] = o[k] or 0 end
		o.done = false
		return o
	end
	w.ns.RoutePage.RouteMaterials = function()
		return { Row({ itemID = 4306, need = 10, held = 2, vendorUnits = 3, ahUnits = 5, buy = 800, ah = true }),
			Row({ itemID = 2321, need = 4, vendorUnits = 4, buy = 40 }), Row({ itemID = 900, need = 6, gather = 6 }),
			Row({ itemID = 901, need = 2, missing = 2 }) }, 840, { ah = true, missing = true, tools = 0 }
	end
	return w.ns.LookViews.Materials(LINE, w.plan, "route")
end

-- FAULT: `m.ah` put on the vendor's row too (counted twice); or the row left out of the vendor's lane.
T.case("K14.1 an item bought at both places: its units in both lanes, its price once", function()
	local w = World()
	local p = w.Page()
	local m = Bought(w)
	local lanes, sum = {}, 0
	for i, l in ipairs(m.lanes) do
		lanes[i] = l.key .. " " .. l.units .. " " .. tostring(l.copper)
		sum = sum + (l.copper or 0)
	end
	T.eq(table.concat(lanes, ", "), "gather 6 nil, vendor 7 40, ah 5 800, none 2 nil", "the lanes")
	T.eq(sum, 840, "together what the route costs")
	T.ok(m.total.copper == 840 and m.total.label == "Known Purchase Estimate", "one unit has no price, one is the Auction House's: a known part, an estimate")
	local prices = {}
	for _, l in ipairs(m.lanes) do
		local rows = {}
		for i, r in ipairs(l.rows) do rows[i] = w.ns.LookViews.Card(r.m, l.key, r.units, r.copper, r.withAH) end
		local f = p.Draw("Lane", { title = l.title, label = l.label, rows = rows })
		prices[l.key] = #Reads(f, "Estimate: 800c")
		if l.key == "vendor" then
			T.ok(Says(f, "3") and Says(f, "4"), "the vendor's: 3 of the one, 4 of the other")
			T.eq(#Reads(f, "40c"), 1, "a vendor's price is no estimate")
			T.eq(#Reads(f, "No Price Yet"), 0, "its other price is in the other lane, not missing")
		elseif l.key == "ah" then
			T.ok(Says(f, "5") ~= nil, "the Auction House's 5")
		end
	end
	T.ok(prices.vendor == 0 and prices.ah == 1, "its price in the Auction House's lane alone")
	local whole = w.ns.LookViews.Card(m.list[1])
	T.ok(whole.amount == "8" and whole.price == "Estimate: 800c", "the whole of it: 8 for that price")
	T.eq(#Reads(p.Draw("Tile", whole), "Estimate: 800c"), 1, "on a tile, once")
end)

-- FAULT: `ah` left out of a label's choice.
T.case("K14.2 Estimate wherever an Auction House price is in the figure, and only there", function()
	local w = World()
	local V, t = w.ns.LookViews, w.plan.total
	local function Total(ah, trainingAH)
		t.ah, t.trainingAH, t.toBuyAH = ah, trainingAH, ah
		return V.Totals(w.plan)
	end
	local a = Total(false, false)
	T.ok(not a.purchase.label:find("Estimate", 1, true) and not a.toBuy.label:find("Estimate", 1, true) and not a.training.label:find("Estimate", 1, true), "none in it: no Estimate")
	T.eq(a.purchase.copper, 153500, "138000 and 15500 for training")
	a = Total(true, false)
	T.ok(a.purchase.label:find("Estimate", 1, true) and a.toBuy.label:find("Estimate", 1, true), "materials from the Auction House")
	T.ok(not a.training.label:find("Estimate", 1, true), "the training isn't")
	a = Total(false, true)
	T.ok(a.purchase.label:find("Estimate", 1, true) and a.training.label:find("Estimate", 1, true), "a trained recipe's item: the training and the whole")
	T.ok(not a.toBuy.label:find("Estimate", 1, true), "the materials aren't")
	t.ah, t.trainingAH, t.toBuyAH, t.unpriced, t.cost, t.toBuy = nil, nil, nil, 1, 0, 0
	a = V.Totals(w.plan)
	T.ok(a.purchase.copper == nil and a.toBuy.copper == nil, "nothing of the materials has a price: no figure, never 0")
end)

-- (Repair V2 of the plan.)
-- FAULT: the price of the part that has one handed over as the price of all.
T.case("K14.3 a material with a price for a part of it: a known part, said", function()
	local w = World()
	w.Page()
	local o = w.ns.LookViews.Card({ itemID = 4306, need = 10, held = 0, left = 10, gather = 0, make = 0, dust = 0, vendorUnits = 4, ahUnits = 0, missing = 6,
		removed = 0, vendor = 40, done = false })
	T.ok(type(o.price) == "string" and o.price:lower():find("known", 1, true) ~= nil, "10 needed, 4 with a price: " .. tostring(o.price))
end)

-- FAULT: `s < st.from` left out (the crafts of this step said for a skill of the one before); 0 crafts said as "about 0".
T.case("K14.4 LookViews.At: before the step nothing, at its end nothing left, today the page's own count", function()
	local w = World()
	local st, view = { from = 152, to = 165 }, View({ lo = 150, n = 20, from = 152, to = 165, today = 155 })
	local left = 7
	w.ns.Route.CraftsFrom = function(_, _, s) return 165 - s end
	w.ns.Route.CraftsLeft = function() return left end
	local function Ask(s) return w.ns.LookViews.At(view, LINE, st, s) end
	local a = Ask(151)
	T.ok(a.p == 0.5 and a.crafts == nil and a.text == nil, "before the step: its chance, no crafts, no words")
	T.eq(Ask(152).text, "To Skill 165: About 13 Crafts", "its first point")
	T.eq(Ask(155).text, "To Skill 165: About 7 Crafts", "today: the page's count, not the chances'")
	T.eq(Ask(164).text, "To Skill 165: About 1 Craft", "one")
	left = 0
	a = Ask(155)
	T.ok(a.crafts == nil and a.text == nil, "endless by the chances: no count said")
	a = Ask(165)
	T.ok(a.crafts == 0 and a.text == nil, "its end: none left")
end)

-- ---- K15: the compact look's doc and amounts ---------------------------------------------------------------------------
-- An amount as the game's own coins, and in letters (its colorblind mode).
local COINED, LETTERS = "12|Tgold:0|t 34|Tsilver:0|t 56|Tcopper:0|t", "12g 34s 56c"

-- FAULT: `o.trail = ...` on the caller's own spec; 2 for the row whatever its coins; an own trail lost.
T.case("K15.1 Cards.Fit: a row gets 2 of room for each coin of its right text, on a copy", function()
	local Fit, got = probe.ns.Cards.Fit, nil
	local d = { Row = function(self, o)
		got = { doc = self, o = o }
		return "its row"
	end }
	local f = Fit(d)
	for _, c in ipairs({ { nil, nil, 0 }, { "8 / 36", nil, 0 }, { LETTERS, nil, 0 }, { "12|Tgold:0|t", nil, 2 }, { COINED, nil, 6 }, { COINED, 10, 16 }, { "x 3", 10, 10 } }) do
		local onClick = function() end
		local spec = { left = "a", right = c[1], trail = c[2], onClick = onClick }
		local what = tostring(c[1]) .. ", trail " .. tostring(c[2])
		T.eq(f:Row(spec), "its row", what .. ": answers what the doc does")
		T.ok(got.doc == d, what .. ": drawn on the real doc")
		T.eq(got.o.trail or 0, c[3], what .. ": the room")
		T.ok(got.o.left == "a" and got.o.right == c[1] and got.o.onClick == onClick, what .. ": everything else as given")
		T.ok(spec.trail == c[2] and spec.right == c[1], what .. ": the caller's spec as it was")
	end
	T.ok(Fit(d) == f and Fit(f) == f, "one for each doc, and none around another")
	T.ok(Fit({ Row = Nothing }) ~= f, "another doc: another one")
end)

-- FAULT: `>= 4`, or every indent dropped; a page's own opts replaced; the usual 24.
T.case("K15.2 Cards.Fit: buttons 20 high, set in by 4 or less they stand under the text", function()
	local got
	local f = probe.ns.Cards.Fit({ Buttons = function(_, list, indent, opts) got = { list = list, indent = indent, opts = opts } end })
	local list, own = { { text = "Go" } }, { height = 18 }
	for _, c in ipairs({ { nil, 0 }, { 0, 0 }, { 4, 0 }, { 5, 5 }, { 24, 24 } }) do
		f:Buttons(list, c[1])
		T.ok(got.list == list and got.indent == c[2], "set in by " .. tostring(c[1]) .. ": " .. tostring(got.indent))
		T.eq(got.opts and got.opts.height, 20, "20 high")
	end
	f:Buttons(list, 5, own)
	T.ok(got.opts == own, "a page's own opts stay")
	-- (On a real doc.)
	local w = World()
	local p = w.Page()
	local d = w.ns.Cards.Fit(p.d)
	d:Begin()
	d:Buttons(list, 4)
	local row = d:Row({ left = "a", right = COINED })
	d:Finish()
	local b = Button(p.d.child, "Go")
	T.ok(X(b) == 14 and b.h == 20, "at the text's own edge, 20 high")
	-- (760 less 14 at each side is 732; a row reaches 4 past that at both sides, 740; three coins take 6 of it.)
	T.eq(row.w, 734, "the row with coins")
end)

-- FAULT: writes kept on the wrapper (rawset): RoutePage's FreshDraw then thinks every draw is the first; a method called with the
-- wrapper as its doc.
T.case("K15.3 Cards.Fit: what a page writes reaches the real doc, a nil too; its other functions run on it", function()
	local on
	local d = { hid = true, state = {}, y = 8, Gap = function(self, n)
		on = self
		self.y = self.y + n
	end }
	local f = probe.ns.Cards.Fit(d)
	T.ok(f.hid == true and f.state == d.state and f.y == 8, "read from it")
	f.hid = nil
	T.ok(rawget(d, "hid") == nil and f.hid == nil, "a nil reaches it")
	f.asked = "yes"
	T.ok(rawget(d, "asked") == "yes" and rawget(f, "asked") == nil, "a value too, and stays on it alone")
	f:Gap(4)
	T.ok(on == d and d.y == 12 and f.y == 12, "its functions run on the doc itself")
	d.hid = true
	T.eq(f.hid, true, "and what the doc sets is seen")
end)

-- What shows of an amount: whole, on one line of its text, that line within the text's width (the game breaks a longer one at a
-- space, inside the amount). Answers in how many texts it was.
local function Whole(top, amount, what)
	local n = 0
	for _, fs in ipairs(Seen(top, "FontString")) do
		local raw, px = tostring(rawget(fs, "textValue") or ""), rawget(fs, "px")
		if raw:find("|T", 1, true) or raw:find("%d[gsc]%f[%W]") then
			n = n + 1
			local held = false
			for line in (raw .. "\n"):gmatch("(.-)\n") do
				local _, coins = line:gsub("|T", "")
				if line:find(amount, 1, true) then
					held = true
					local wide = #PG.Plain(line) * (px and px / 2 or 6) + coins * COINS
					T.ok(wide <= fs.w + 0.01, ("%s: %s is %.1f wide, in %.1f"):format(what, PG.Plain(line), wide, fs.w))
				else
					T.eq(coins, 0, what .. ": no line with a part of an amount: " .. line)
				end
			end
			T.ok(held, what .. ": in one piece: " .. raw)
		end
	end
	return n
end
-- FAULT: Broken left out of Write; a coin not joined with the one before; a colored amount's first or last word not known for a
-- coin; Room halved for an amount.
T.case("K15.4 an amount never breaks inside: with too little room it goes whole to the next line", function()
	for _, amount in ipairs({ COINED, LETTERS }) do
		local w = World()
		local p, long = w.Page(), "A name of an item that is long"
		w.ns.Calc.Money = function() return amount end
		local profit = { title = long, cost = 100, costAH = true, sale = 200, saleAH = true, profit = 100, most = 200, note = "Sells about 3 a day · Listed: " .. amount }
		local across = { under = true }
		for k, v in pairs(profit) do across[k] = v end
		local least = amount == COINED and "coins" or "letters"
		for _, e in ipairs({
			-- piece, its spec, in how many texts the amount is, widths
			{ "Card", { title = long, right = amount, sub = "On Hand 3 of 40", note = "Buy On AH 37 · Total AH Estimate: " .. amount }, 2, { 240, 364, 432 } },
			{ "Profit", profit, 4, { 240, 364, 432 } }, { "Profit", across, 4, { 240, 364, 432 } },
			{ "Lane", { title = "Auction House", label = "Total AH Estimate", total = amount, rows = { { itemID = 900, amount = "3", sub = "On Hand 1 of 4",
				price = "Estimate: " .. amount, note = "Known Cost Estimate: " .. amount } } }, 3, { 180, 241, 364 } },
			{ "Tile", { itemID = 900, amount = "3", price = "Estimate: " .. amount }, 1, { 143, 180 } },
			{ "Title", { title = "Leveling Path", right = amount }, 1, { 240, 360 } },
			{ "Material", { title = long, right = "0 / 102", parts = { "Buy On AH 102", "Total AH Estimate: " .. amount, "Stale (1 Day Old)" } }, 1, { 180, 240, 331 } },
		}) do
			for _, width in ipairs(e[4]) do
				COINS = amount == COINED and 12 or 0
				p.d.fixed = width + 28
				local what = ("%s, %d wide, %s"):format(e[1], width, least)
				T.eq(Whole(p.Draw(e[1], e[2]), amount, what), e[3], what .. ": in as many texts")
			end
		end
	end
	-- (A narrow lane's price: its word on one line, all of the amount on the next.)
	local w = World()
	COINS = 12
	local f = w.Page(208).Draw("Lane", { title = "x", rows = { { itemID = 900, amount = "3", price = "Estimate: " .. COINED } } })
	local price
	for _, fs in ipairs(Seen(f, "FontString")) do if Words(fs):find("Estimate", 1, true) then price = rawget(fs, "textValue") end end
	T.eq(price, "Estimate:\n" .. COINED, "the word, then the amount")
	-- (The Next Action bar's amount is in a color of its own.)
	local frame = CreateFrame("Frame", nil, UIParent)
	w.ns.LookViews.Bar = function()
		return { label = "Next Action", title = ("A pattern "):rep(6):sub(1, -2), amount = COINED, amountInk = "WARN",
			buttons = { { text = ("x"):rep(20), main = true }, { text = ("y"):rep(20) } } }
	end
	w.ns.Cards.Bar(frame, w.ctx, false)
	T.eq(Whole(frame, COINED, "the Next Action bar"), 1, "its title has it")
end)

-- (A page of 360 has 332 for them: 11 letters are 66. Under long labels the three share it alike, 102 each.)
-- FAULT: the three equal and too narrow; a column by its label alone.
T.case("K15.6 Facts with three amounts in letters on a page of 360: each whole on one line", function()
	for _, labels in ipairs({ { "Materials", "Training", "Total" }, { "Total Purchase Cost", "Total Training Cost", "Total Vendor Price" } }) do
		local p = World().Page(360)
		local f = p.Draw("Facts", { facts = { { labels[1], LETTERS }, { labels[2], LETTERS }, { labels[3], LETTERS } } })
		T.eq(Whole(f, LETTERS, labels[1]), 3, labels[1] .. ": three amounts")
		local ends = 0
		for _, fs in ipairs(Reads(f, LETTERS)) do
			T.ok(X(fs) >= ends, labels[1] .. ": beside the one before")
			ends = X(fs) + fs.w
			T.eq(fs:GetStringHeight(), 14, labels[1] .. ": on one line")
		end
		T.ok(ends <= 332.01, labels[1] .. ": inside")
	end
end)

-- FAULT: the coins' room not taken off a right text's width; max(20, ...) growing a narrow one to the right, past the edge.
T.case("K15.5 texts on the right end at their card's edge, coins and narrow ones too; no text starts or ends outside its piece", function()
	local w = World()
	local p, skipped = w.Page(), {}
	COINS = 12
	local function Ends(fs)
		local _, coins = tostring(rawget(fs, "textValue") or ""):gsub("|T", "")
		return X(fs) + fs.w + 2 * coins
	end
	for _, width in ipairs({ 180, 240, 364, 400, 732 }) do
		p.d.fixed = width + 28
		for _, right in ipairs({ "1", "1c", "3|Tcopper:0|t", COINED, "x 10", "8 / 36" }) do
			local f = p.Draw("Card", { title = "A name", right = right })
			local fs
			for _, o in ipairs(Seen(f, "FontString")) do if rawget(o, "side") == "RIGHT" then fs = o end end
			T.ok(fs, "(its right text)")
			Near(Ends(fs), width - 8, ("%d wide: %s ends 8 from the edge"):format(width, PG.Plain(right)))
			T.ok(X(fs) >= 0, "and starts on the card")
		end
		for name, specs in pairs(PIECES) do
			for i, spec in ipairs(specs) do
				local f, checked = p.Draw(name, spec), 0
				for _, fs in ipairs(Seen(f, "FontString", function(o) return Words(o) ~= "" end)) do
					local at, what = fs.points[1], ("%s %d, %d wide: %s"):format(name, i, width, Words(fs))
					local placed = at and at[1] == "TOPLEFT" and at[3] == "TOPLEFT" and at[2] == fs.parent
					if placed and fs.w > 0 then
						checked = checked + 1
						local to = rawget(fs, "side") == "RIGHT" and Ends(fs) or X(fs) + fs.w
						T.ok(X(fs) >= -0.01 and to <= fs.parent.w + 0.01, ("%s from %.1f to %.1f of %.1f"):format(what, X(fs), to, fs.parent.w))
					elseif placed and fs == rawget(f, "num") then
						-- (The chance alone has no width of its own: as wide as its words, on one line.)
						checked = checked + 1
						T.ok(X(fs) >= -0.01 and X(fs) + TextWidth(fs) <= fs.parent.w + 0.01, ("%s from %.1f, %.1f wide, of %.1f"):format(what, X(fs), TextWidth(fs), fs.parent.w))
					else
						-- (Not looked at here: a button's words, a road flag's words (K11.2 has those), the number on the marker.)
						local known = fs == rawget(fs.parent, "text") or fs == rawget(f, "flag")
						T.ok(known, what .. ": not placed from its piece's corner, so not looked at")
						skipped[name] = true
					end
				end
				T.ok(checked > 0, ("%s %d, %d wide: (texts looked at: %d)"):format(name, i, width, checked))
			end
		end
		-- (Which pieces have such texts: a piece more or less here is a text that lost, or got, its check.)
		local names = {}
		for name in pairs(skipped) do names[#names + 1] = name end
		table.sort(names)
		-- (A strip's: its buttons' words. K16 has where those buttons stand.)
		T.eq(table.concat(names, ", "), "Card, Graph, Road, Strip", width .. " wide: the pieces with texts not looked at")
	end
end)

-- ---- K17: the queue's materials, a ground each (Development/Design/queue-rows.md) ----------------------------------------------
-- (Its right column: 359 less 14 at each side, 331; under the name 309. A line is 14 high here, so three lines are 52 where the
-- design's own sizes make 51. The stronger fills of its last lines are the ones ruled: VALUE at 0.10, Blizzard black at 0.40.)
do
	local WIDE, IN = 331, 22
	local GOLD = "2|Tgold:0|t 4|Tsilver:0|t 50|Tcopper:0|t"
	-- o: blizzard (a function answering whether the look is Blizzard's now).
	local function Page(o)
		local w = World()
		LINED, COINS = true, 12
		w.freed = {}
		w.ns.Host.Untrack = function(tex) w.freed[tex] = true end
		w.ns.Host.Blizzard = o and o.blizzard or function() return false end
		local p = w.Page(359)
		function p.List(specs)
			p.d:Begin()
			local out = {}
			for i, s in ipairs(specs) do out[i] = w.ns.Cards.Material(p.d, s) end
			p.d:Finish()
			return out
		end
		return w, p
	end
	local function Spec(n, parts, o)
		local s = { itemID = 5000 + n, title = "Material " .. n, right = "0 / 102", rightInk = "WARN", parts = parts, partsInk = "WARN", tip = "tip " .. n,
			wash = true, gap = 3 }
		for k, v in pairs(o or {}) do s[k] = v end
		return s
	end
	local TWO, THREE = { "Buy On AH 102", "Total AH Estimate: 2g" }, { "In Bank 19", "Buy From Vendor 46", "Total Vendor Price: 41s 40c" }
	-- The grounds on show: the textures that reach 4 past their block at both sides, the wash apart.
	local function Grounds(p)
		return Seen(p.d.child, "Texture", function(t)
			local a = rawget(t, "color") and t.color[4]
			return a ~= nil and a ~= 0.06 and t.parent.parent == p.d.child
		end)
	end
	local function Lines(fs)
		local out = {}
		for line in (Words(fs) .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
		return out
	end
	-- The text under a block's name: the one at IN that isn't its name.
	local function Under2(f)
		for _, fs in ipairs(OwnTexts(f)) do if X(fs) == IN and Down(fs) > 4 then return fs end end
	end

	-- FAULT: the ground on some of them alone; its edges at the block's own; gap left at a card's 4.
	T.case("K17.1 13 materials: 13 grounds as high as their blocks, 4 past them at the sides, 3 between two", function()
		local _, p = Page()
		local specs = {}
		for i = 1, 13 do specs[i] = Spec(i, i % 3 == 0 and THREE or TWO) end
		local f = p.List(specs)
		T.eq(#Grounds(p), 13, "grounds")
		for i, b in ipairs(f) do
			local what = "material " .. i
			local own = {}
			for _, t in ipairs(Grounds(p)) do if t.parent == b then own[#own + 1] = t end end
			T.eq(#own, 1, what .. ": one ground")
			local r = Rect(own[1], b)
			T.ok(r.l == -4 and r.r == WIDE + 4 and r.t == 0 and r.b == b.h, ("%s: its ground from %s to %s, %s to %s of %s"):format(what, r.l, r.r, r.t, r.b, b.h))
			T.eq(b.w, WIDE, what .. ": page edge to page edge")
			T.eq(b.h, i % 3 == 0 and 52 or 38, what .. ": its height")
			if f[i + 1] then T.eq(Down(f[i + 1]) - Down(b) - b.h, 3, what .. ": 3 to the next") end
		end
	end)

	-- FAULT: the second line's 2 kept with nothing on it; an icon not as high as it may be.
	T.case("K17.2 heights: nothing under the name 24, two lines 38, three lines 52", function()
		local _, p = Page()
		local f = p.List({ Spec(1), Spec(2, {}), Spec(3, TWO), Spec(4, THREE) })
		T.ok(f[1].h == 24 and f[2].h == 24, "no words, and an empty list of them: " .. f[1].h .. ", " .. f[2].h)
		T.eq(f[3].h, 38, "two lines")
		T.eq(f[4].h, 52, "three lines")
		T.eq(Under2(f[1]), nil, "and no text under the name")
	end)

	-- FAULT: Write's own wrap in place of Lines (a break inside a fact); " · " left at a line's end; a break where the next one fits.
	T.case("K17.3 a line breaks between two facts, never inside one, and only where the next doesn't fit", function()
		local _, p = Page()
		for _, money in ipairs({ "4" .. "|Tcopper:0|t", "41|Tsilver:0|t 40|Tcopper:0|t", GOLD, "123|Tgold:0|t 45|Tsilver:0|t 67|Tcopper:0|t", "123g 45s 67c" }) do
			local facts = { "In Bank 19", "12 Kept for Other Professions", "Buy From Vendor 46", "Buy On AH 102", "Total Vendor Price: " .. money,
				"Total AH Estimate: " .. money, "Stale (12 Days Old)" }
			for from = 1, #facts do
				for to = from, #facts do
					local parts = {}
					for i = from, to do parts[#parts + 1] = facts[i] end
					local b = p.List({ Spec(1, parts) })[1]
					local fs, what = Under2(b), ("facts %d to %d, %s"):format(from, to, PG.Plain(money))
					T.eq((rawget(fs, "textValue"):gsub("\n", " · ")), table.concat(parts, " · "), what .. ": all of them, whole, in order")
					local at, raw = 1, {}
					for line in (rawget(fs, "textValue") .. "\n"):gmatch("(.-)\n") do raw[#raw + 1] = line end
					local function Room(text)
						local _, coins = text:gsub("|T", "")
						return #PG.Plain(text) * 6 + coins * 12
					end
					for i, line in ipairs(raw) do
						T.ok(not line:find("^%s*·") and not line:find("·%s*$"), what .. ": no line begins or ends with the dot: " .. line)
						T.ok(Room(line) <= WIDE - IN, what .. ": fits: " .. line)
						for _ in (line .. " · "):gmatch("(.-) · ") do at = at + 1 end
						-- (2 and 2 a coin more is what a text is given.)
						if raw[i + 1] then
							local more = line .. " · " .. parts[at]
							local _, coins = more:gsub("|T", "")
							T.ok(Room(more) + 2 + 2 * coins > WIDE - IN, what .. ": the next one didn't fit: " .. line)
						end
					end
				end
			end
		end
	end)

	-- FAULT: Broken not reached through the block; the height of one line for a wrapped one.
	T.case("K17.4 a fact wider than the block wraps inside it, no line begins with a coin, the next is 3 below", function()
		local _, p = Page()
		local f = p.List({ Spec(1, { "Buy On AH 102", "A very long word of what this costs at the Auction House today: " .. GOLD }), Spec(2, TWO) })
		local lines = Lines(Under2(f[1]))
		T.ok(#lines >= 2, "(on more than one line)")
		for line in (rawget(Under2(f[1]), "textValue") .. "\n"):gmatch("(.-)\n") do
			T.ok(not line:find("^%d+|T") or line:find(GOLD, 1, true), "an amount stays whole: " .. PG.Plain(line))
		end
		local r = Rect(Under2(f[1]), f[1])
		T.ok(r.b + 4 <= f[1].h and r.r <= WIDE, "inside: down to " .. r.b .. " of " .. f[1].h)
		T.eq(Down(f[2]) - Down(f[1]) - f[1].h, 3, "3 to the next")
	end)

	-- FAULT: the name given all of the width; the words beginning under the icon.
	T.case("K17.5 long names, counts of 4 digits: nothing over the icon, the count or the edge", function()
		local _, p = Page()
		local parts = { "In Bank 1000", "On Hand 1000 of 1000", "Buy From Vendor 1000", "Buy On AH 1000" }
		for _, name in ipairs({ "Hide", "Enchanted Thorium Leather Belt of Something", "Heavy Mooncloth Bag Pattern Piece · Vendor Has 1000 (Max Qty Unknown)" }) do
			for _, count in ipairs({ "0 / 5", "0 / 102", "1000 / 1000" }) do
				local b = p.List({ Spec(1, parts, { title = name, right = count }) })[1]
				local what, title, right = name .. ", " .. count, nil, nil
				for _, fs in ipairs(OwnTexts(b)) do
					local r = Rect(fs, b)
					T.ok(r.l >= IN and r.r <= WIDE and r.t >= 4 and r.b <= b.h - 4, ("%s: %s from %s to %s, %s to %s"):format(what, Words(fs), r.l, r.r, r.t, r.b))
					if Words(fs) == count then right = r elseif Down(fs) == 4 then title = r end
				end
				T.ok(title and right and right.l - title.r >= 8, what .. ": 8 or more between the name and the count")
				T.eq(right.b - right.t, 14, what .. ": the count on one line")
				local sub = Rect(Under2(b), b)
				T.ok(sub.t >= title.b + 2, what .. ": the words under all of the name")
				local icon = Seen(b, "Texture", function(t) return rawget(t, "file") ~= nil end)[1]
				local r = Rect(icon, b)
				T.ok(r.l == 0 and r.t == 4 and r.r == 16 and r.b == 20, what .. ": the icon, 16 high, 4 down")
			end
		end
	end)

	-- FAULT: MakePress's own rule alone (no wash without a press); the wash inside the ground's edges; the mouse not past the block.
	T.case("K17.6 the mouse on one: the wash over all of its ground and the tooltip, nothing moves; off it both go", function()
		local _, p = Page()
		local f = p.List({ Spec(1, TWO), Spec(2, THREE) })
		local b = f[1]
		local function Wash() return Seen(b, "Texture", function(t) return rawget(t, "color") ~= nil and t.color[4] == 0.06 end) end
		local before, high = Shown(p.d), p.d.y
		T.eq(#Wash(), 0, "no wash")
		T.eq(b.mouseOn, true, "it takes the mouse")
		T.eq(rawget(b, "hit"), "-4 -4 0 0", "as far as its ground")
		b.scripts.OnEnter(b)
		T.eq(#Wash(), 1, "one wash")
		local r = Rect(Wash()[1], b)
		T.ok(r.l == -4 and r.r == WIDE + 4 and r.t == 0 and r.b == b.h, "as large as the ground")
		T.eq(Name(Wash()[1].color), "VALUE", "in the wash's color")
		T.ok(TIP.owner == b and TipSays("tip 1"), "its own tooltip")
		T.ok(Down(f[2]) == Down(b) + b.h + 3 and p.d.y == high, "nothing moved")
		b.scripts.OnLeave(b)
		T.eq(#Wash(), 0, "off it: no wash")
		T.eq(TIP.owner, nil, "nor tooltip")
		T.eq(Shown(p.d), before, "as before")
	end)

	-- FAULT: PaintGround called once at the making; Untrack left out (Daylight UI paints it again at its next change); 0.07 and 0.30.
	T.case("K17.7 the ground's color in both looks, and at a change of look with the page drawn again", function()
		local bz = false
		local w, p = Page({ blizzard = function() return bz end })
		local specs = { Spec(1, TWO), Spec(2, THREE), Spec(3, TWO, { rightInk = "GOOD", partsInk = "TEXT" }) }
		for round, on in ipairs({ false, true, false, true }) do
			bz, w.freed = on, {}
			p.List(specs)
			local grounds, what = Grounds(p), "round " .. round .. (on and ", Blizzard" or ", Daylight UI")
			T.eq(#grounds, 3, what .. ": a ground each, none of the look before; a finished one's too")
			for _, t in ipairs(grounds) do
				local c = t.color
				if on then
					T.ok(c[1] == 0 and c[2] == 0 and c[3] == 0 and math.abs(c[4] - 0.4) < 1e-6, what .. ": black at 0.40")
					T.ok(w.freed[t], what .. ": no longer the look's to color")
				else
					T.ok(Name(c) == "VALUE" and math.abs(c[4] - 0.1) < 1e-6, what .. ": VALUE at 0.10")
				end
			end
		end
	end)

	-- FAULT: a ground made on the page in place of the block (it stays when the block goes).
	T.case("K17.8 fewer materials, another page, more again: no ground left over, no frame made", function()
		local _, p = Page()
		local many, few = {}, {}
		for i = 1, 13 do many[i] = Spec(i, TWO) end
		for i = 1, 5 do few[i] = Spec(20 + i, THREE) end
		p.List(many)
		local made = #ALL
		for _, s in ipairs({ { few, 5 }, { {}, 0 }, { few, 5 }, { many, 13 } }) do
			p.List(s[1])
			T.eq(#Grounds(p), s[2], s[2] .. " materials")
		end
		T.eq(#ALL, made, "the same frames")
	end)

	-- FAULT: an ink of the block's own.
	T.case("K17.9 the count and the words in the colors they are given", function()
		local _, p = Page()
		local f = p.List({ Spec(1, TWO), Spec(2, TWO, { right = "102 / 102", rightInk = "GOOD", partsInk = "TEXT" }) })
		T.ok(Name(Says(f[1], "0 / 102").ink) == "WARN" and Name(Under2(f[1]).ink) == "WARN", "still to get")
		T.ok(Name(Says(f[2], "102 / 102").ink) == "GOOD" and Name(Under2(f[2]).ink) == "TEXT", "finished")
		T.eq(Name(Says(f[1], "Material 1").ink), "VALUE", "the name")
	end)
end

-- (The Route page gives the graph or the blocks half of its 732 less 12 between the halves: 360, LookRoad.lua's Step. A longer
-- text would be cut there without a word. Whether it fits in the game's own font isn't seen here.)
-- FAULT: no width for the words beside the chance; the chance's own room (59) as their width; the width of shorter words.
T.case("K15.7 the words beside the chance are whole at 360, each band's word, at the current skill and another", function()
	local p = World().Page(388)
	for _, name in ipairs({ "Graph", "Blocks" }) do
		for band, word in ipairs(BAND) do
			-- (Nine points, so the marker's button and a block both have one to go to.)
			local f = p.Draw(name, { id = word, at = At, label = "Chance of Skill Up", reach = "Step 1: 150 to 159",
				view = View({ lo = 150, n = 9, from = 150, to = 159, today = 155, bands = { { band, 150 } } }) })
			Near(f.w, 360, name .. ": (as wide as the page gives)")
			local function Check(text)
				local fs, what = Says(f, text), name .. ": " .. text
				T.ok(fs ~= nil, what .. ": said")
				T.ok(fs.w > 0 and TextWidth(fs) <= fs.w, ("%s: whole: %.1f wide, in %.1f"):format(what, TextWidth(fs), fs.w))
				T.ok(X(fs) >= 0 and X(fs) + fs.w <= 360.01, ("%s: inside: from %.1f, %.1f wide"):format(what, X(fs), fs.w))
			end
			Check("Current: 155 · " .. word)
			if name == "Graph" then
				Button(f, "+1"):Click()
			else
				local b = Seen(f, "Button", function(o) return o.w == 30 end)[7]
				b.scripts.OnClick(b, "LeftButton")
			end
			Check("Skill 156 · " .. word)
		end
	end
end)

-- FAULT: the width set with the words, as wide as they are; their place after the chance as it is written now ("5%" is narrower
-- than "100%"); the line under them written anew, wrapped or placed by its own length.
T.case("K15.8 the words beside the chance and the lines under them keep their place and width as the marker moves", function()
	local p = World().Page(388)
	-- (A line and a second one, of another length at each skill.)
	local function Lines(s) return "Line " .. s .. ("x"):rep(s - 150), "Each " .. s .. ("y"):rep(160 - s) end
	for _, name in ipairs({ "Graph", "Blocks" }) do
		local f = p.Draw(name, { id = "a", at = Lines, label = "Chance of Skill Up",
			view = View({ lo = 150, n = 10, from = 150, to = 160, today = 150, bands = { { 1, 150 }, { 4, 155 } }, p = { 1, 0.95, 0.9, 0.5, 0.25, 0.1, 0.05, 0.02, 0.01, 0 } }) })
		local line, each = Lines(150)
		local texts = { words = Says(f, "Current: 150 · Orange"), line = Says(f, line), each = Says(f, each) }
		T.ok(texts.words and texts.line and texts.each, name .. ": (all three, at first)")
		local function Place(fs) return ("from %.2f, down %.2f, %.2f wide"):format(X(fs), Down(fs), fs.w) end
		local was = {}
		for key, fs in pairs(texts) do was[key] = Place(fs) end
		local blocks = Seen(f, "Button", function(o) return o.w == 30 end)
		for s = 151, 159 do
			if name == "Graph" then Button(f, "+1"):Click() else blocks[s - 149].scripts.OnClick(blocks[s - 149], "LeftButton") end
			line, each = Lines(s)
			-- (They did move on: the same three texts say the next skill.)
			T.eq(Words(texts.words), "Skill " .. s .. " · " .. (s < 155 and "Orange" or "Gray"), name .. ", " .. s .. ": the words")
			T.ok(Words(texts.line) == line and Words(texts.each) == each, name .. ", " .. s .. ": the lines")
			for key, fs in pairs(texts) do T.eq(Place(fs), was[key], name .. ", " .. s .. ": the place of " .. key) end
		end
	end
end)

-- ---- K16: the strip ------------------------------------------------------------------------------------------------
-- Its numbers are the design's (card-look-controls.md, parts 2 and 4): the line 20 high; 12 after the title, 2 within a choice, 16
-- before what is at the right end; a button 20 high and 20 wider than its words; what wraps 4 under the line.
-- A box of it: { x, to, top, foot, what, words (their width on one line) }.
local function StripBox(o)
	local text = o.kind == "FontString" and o or o.text
	local wide = o.kind == "FontString" and math.min(TextWidth(o), o.w) or o.w
	local at, right = o.points[1], o.points[1][1] == "TOPRIGHT"
	local x = right and o.parent.w + (at[4] or 0) - o.w or at[4] or 0
	return { x = x, to = x + wide, top = -(at[5] or 0), foot = -(at[5] or 0) + (o.kind == "FontString" and o:GetStringHeight() or o.h), what = Words(text), words = TextWidth(text) }
end
-- Every box of a strip, the title first, and what holds in each: none over another or past its edges, none over the room kept free
-- on the first line, no button narrower than its words + 12 unless they wrap, all of it inside its height.
local function StripBoxes(f, o, what)
	local out = {}
	for _, fs in ipairs(Seen(f, "FontString", function(t) return t.parent == f end)) do out[#out + 1] = StripBox(fs) end
	T.eq(#out, 1, what .. ": one title")
	for _, b in ipairs(Seen(f, "Button")) do
		local box = StripBox(b)
		out[#out + 1] = box
		T.ok(b.w >= box.words + 12 or (b.w == f.w and b.text.w > 0 and b.h >= b.text:GetStringHeight() + 6),
			("%s: %s: %.1f for words of %.1f"):format(what, box.what, b.w, box.words))
	end
	T.eq(#out - 1, #(o.choice or {}) + (o.link and 1 or 0), what .. ": its buttons")
	local kept = o.room and o.room > 0 and { x = f.w - o.room - 16, to = f.w, top = 0, foot = 20, what = "(the room kept free)" } or nil
	for i, a in ipairs(out) do
		T.ok(a.x >= 0 and a.to <= f.w + 0.01 and a.top >= 0 and a.foot <= f.h + 0.01,
			("%s: %s: %.1f to %.1f, %.1f to %.1f, in %.1f x %.1f"):format(what, a.what, a.x, a.to, a.top, a.foot, f.w, f.h))
		for j = i + 1, #out + (kept and 1 or 0) do
			local b = out[j] or kept
			T.ok(a.to <= b.x + 0.01 or b.to <= a.x + 0.01 or a.foot <= b.top + 0.01 or b.foot <= a.top + 0.01, what .. ": " .. a.what .. " over " .. b.what)
		end
	end
	return out
end
local function Two() return { { text = "Queue", key = "from:queue", active = true, onClick = Nothing }, { text = "Whole Route", key = "from:route", onClick = Nothing } } end

-- (Words of 6 a letter, the title of 7.5: 68; the buttons 50 and 86; Pop Out List 92. 68 + 12 + 50 + 2 + 86 = 218, and 16 + 92 more
-- are 326 of Standard's 432.)
-- FAULT: Flow without its gap (6 in a choice); TITLE_GAP or APART changed; the title at the top of the line instead of in its middle.
T.case("K16.1 title, choice and the room kept free on one line, by hand, at Standard's width and Bold's", function()
	for _, width in ipairs({ 432, 732 }) do
		local p, o = World().Page(width + 28), { title = "Materials", choice = Two(), room = 92 }
		local f = p.Draw("Strip", o)
		local what = width .. " wide"
		T.eq(f.w, width, what .. ": (its width)")
		T.eq(f.h, 20, what .. ": one line of 20")
		T.ok(X(f) == 14 and Down(f) == 8, what .. ": at the page's top")
		T.eq(p.d.y - 8 >= 24, true, what .. ": 4 at least under it")
		local box = StripBoxes(f, o, what)
		Near(box[2].x, 80, what .. ": Queue 12 after the title")
		Near(box[3].x, 132, what .. ": Whole Route 2 after Queue")
		Near(box[3].to, 218, what .. ": the end of the choice")
		T.ok(box[1].top == 3 and box[2].top == 0 and box[3].top == 0, what .. ": the title in the middle of the line")
		T.eq(Says(f, "Materials").px, 15, what .. ": the title 15 high")
		T.ok(Button(f, "Queue").active == true and Button(f, "Whole Route").active == false, what .. ": one of them lit")
	end
	-- (Heading and link: 96 and Full List's 74.)
	local p, o = World().Page(360), { title = "Materials Needed", px = 12, ink = "LABEL", link = { text = "Full List", key = "link:list", onClick = Nothing } }
	local f = p.Draw("Strip", o)
	T.eq(f.h, 20, "a heading with a link: 20 high")
	local box = StripBoxes(f, o, "a heading")
	T.ok(box[2].x == 258 and box[2].to == 332, "the link at the right end")
	T.ok(Says(f, "Materials Needed").px == 12 and Name(Says(f, "Materials Needed").ink) == "LABEL", "its words 12, in the headings' color")
end)

-- FAULT: `h < line` read the other way (a strip as low as its title); a line kept for a choice that isn't there.
T.case("K16.2 without room, link or choice it is 20 high as well", function()
	local p = World().Page()
	for i, o in ipairs({ { title = "Materials" }, { title = "Materials", room = 0 }, { title = "Materials", choice = {} }, { title = "Materials", choice = Two() },
		{ title = "Materials", choice = Two(), room = 0 }, { title = "Materials Needed", px = 12 } }) do
		local f = p.Draw("Strip", o)
		T.eq(f.h, 20, i .. ": 20 high")
		StripBoxes(f, o, tostring(i))
	end
end)

-- (1.6 times as wide: title 108, buttons 68 and 126, the room 136: 108 + 12 + 196 is 316, over 432 - 152 = 280. 3 times: 203, at 13
-- 176, under 432 - 252 = 180; the choice 110 + 2 + 218.)
-- FAULT: room left at 0 (at 1.6 the choice stays beside the title, over Pop Out List); the title's second size left out.
T.case("K16.3 wider words in Standard: the choice on its own line under the title, whose line keeps the room", function()
	for _, e in ipairs({ { 1.6, 136, 15 }, { 3, 236, 13 } }) do
		local w = World()
		local p, o = w.Page(460), { title = "Materials", choice = Two(), room = e[2] }
		FONT = e[1]
		local f = p.Draw("Strip", o)
		local what = e[1] .. " times"
		local box = StripBoxes(f, o, what)
		T.ok(box[2].x == 0 and box[2].top == 24 and box[3].top == 24, what .. ": the choice from the left, 4 under the line")
		Near(box[3].x, box[2].to + 2, what .. ": 2 between them")
		T.eq(f.h, 44, what .. ": two lines")
		T.eq(Says(f, "Materials").px, e[3], what .. ": the title's size")
		T.ok(box[1].foot <= 20, what .. ": the title still on the first line")
	end
	FONT = 1
end)

-- FAULT: the word's own width not looked at (the title is cut or runs under the right end); `free` kept after it went under.
T.case("K16.4 every width from 200 to 732, words from 1 to 3 times as wide: nothing over another, past the edge or cut", function()
	local w = World()
	local p = w.Page()
	for _, times in ipairs({ 1, 1.3, 1.6, 2, 3 }) do
		FONT = times
		for _, width in ipairs({ 200, 260, 331, 359, 372, 432, 732 }) do
			p.d.fixed = width + 28
			for i, o in ipairs({ { title = "Materials", choice = Two(), room = math.min(width, math.ceil(72 * times) + 20) },
				{ title = "Materials Needed", px = 12, link = { text = "Full List", key = "link:list" } },
				{ title = "Materials for Leatherworking", px = 12, link = { text = "Check Materials", key = "link:check" } } }) do
				local what = ("%d, %s times, %d wide"):format(i, times, width)
				local f = p.Draw("Strip", o)
				StripBoxes(f, o, what)
				local title = Says(f, o.title)
				for word in o.title:gmatch("%S+") do
					local wide = #word * title.px / 2 * times
					T.ok(wide <= title.w + 0.01 or title.w >= width - 0.01, ("%s: the title's %s, %.1f wide, in %.1f"):format(what, word, wide, title.w))
				end
			end
		end
	end
	FONT = 1
end)

-- FAULT: `right > 0 and not beside` left out of the test for the title (a title of no width beside the link); the link's own height not
-- in the line's.
T.case("K16.5 a link wider than the page wraps its words; the title stands under it", function()
	local p = World().Page(228)
	local long = ("Alle Materialien ansehen "):rep(4):sub(1, -2)
	local o = { title = "Materials Needed", px = 12, link = { text = long, key = "link:list", onClick = Nothing } }
	local f = p.Draw("Strip", o)
	local box = StripBoxes(f, o, "a long link")
	-- (99 letters are 594 in 184: four lines of 14, and 6.)
	T.ok(box[2].x == 0 and box[2].to == 200 and Button(f, long).h == 62, "the link as wide as the page, on four lines")
	T.eq(box[1].top, 66, "the title 4 under it")
	T.eq(f.h, 80, "and its height")
end)

-- FAULT: the buttons without their keys kept over draws (each press then hushes the next); a link left from the draw before.
T.case("K16.6 pressed: neither button moves, the next press is heard at once; nothing left of a strip drawn before", function()
	local p, log, from = World().Page(460), {}, "queue"
	local f
	local function Put()
		local list = {}
		for i, e in ipairs({ { "queue", "Queue" }, { "route", "Whole Route" } }) do
			list[i] = { text = e[2], key = "from:" .. e[1], active = from == e[1], onClick = function()
				log[#log + 1] = e[1]
				from = e[1]
				Put()
			end }
		end
		f = p.Draw("Strip", { title = "Materials", choice = list, room = 92 })
	end
	local function Spots() return ("%.2f %.2f %.2f %.2f"):format(X(Button(f, "Queue")), Down(Button(f, "Queue")), X(Button(f, "Whole Route")), Down(Button(f, "Whole Route"))) end
	Put()
	local at = Spots()
	for _, word in ipairs({ "Whole Route", "Queue", "Whole Route" }) do
		Button(f, word):Click()
		T.eq(Spots(), at, word .. " pressed: both where they were")
		T.ok(Button(f, word).active == true, word .. ": lit")
	end
	T.eq(table.concat(log, " "), "route queue route", "each press heard")
	f = p.Draw("Strip", { title = "Materials Needed", px = 12, link = { text = "Full List", key = "link:list", onClick = Nothing } })
	T.eq(#Seen(f, "Button"), 1, "a heading after it: its link alone")
	f = p.Draw("Strip", { title = "Materials" })
	T.eq(#Seen(f, "Button"), 0, "and then none")
end)

-- (The graph's own buttons stay as they were, 6 apart on one line. Until 2026-12-23 Graph and Blocks stood before them.)
-- FAULT: CHOICE_GAP for every Flow; a button line kept over the blocks.
T.case("K16.7 the graph's four buttons on one line at 360, 6 apart; over the blocks none, and no room for one", function()
	local p = World().Page(388)
	local function AtLine(s) return "Line " .. s, "Each " .. s end
	local v = View({ lo = 150, n = 10, from = 150, to = 160, today = 155, bands = { { 1, 150 } } })
	local f = p.Draw("Graph", { id = "a", at = AtLine, label = "Chance of Skill Up", view = v, reach = "This step" })
	local x
	for _, text in ipairs({ "-1", "+1", "Step Start", "Current" }) do
		local b = Button(f, text)
		T.eq(Down(b), Down(Button(f, "-1")), text .. ": on the one line")
		if x then Near(X(b), x + 6, text .. ": 6 after the one before") end
		x = X(b) + b.w
	end
	T.ok(x <= 360, "inside")
	f = p.Draw("Blocks", { id = "a", at = AtLine, label = "Chance of Skill Up", view = v, reach = "This step" })
	T.eq(#Seen(f, "Button", function(o) return rawget(o, "text") ~= nil end), 0, "the blocks: no button")
	local each, reach = Says(f, "Each 155"), Says(f, "This step")
	T.ok(each and reach, "(the words over them)")
	T.ok(Down(reach) >= Down(each) + 14 and Down(reach) - (Down(each) + 14) < 20, ("no empty line of buttons: %.1f, then %.1f"):format(Down(each) + 14, Down(reach)))
end)

-- ---- C8: the Next Action -----------------------------------------------------------------------------------------
local function Word(b) return type(b) == "table" and b.text or b end
-- The first row one of the page's own parts draws, and its buttons.
local function First(w, part, ...)
	local d = PG.NewDoc()
	w.ns.RoutePage.Parts[part](d, ...)
	local row, buttons = nil, {}
	for _, e in ipairs(d.items) do
		if e.kind == "row" and not row then row = e end
		if e.kind == "button" then buttons[#buttons + 1] = e.text end
	end
	assert(row, part .. " draws no row")
	return row, buttons
end
local function AsRow(got, row, buttons)
	local what = row.left
	T.eq(type(got), "table", what .. ": an action")
	T.eq(PG.Plain(got.label), row.left, what .. ": the row's words")
	T.eq(got.amount and PG.Plain(got.amount) or nil, row.right, what .. ": its amount")
	T.eq(got.where and PG.Plain(got.where) or nil, row.sub, what .. ": where")
	local named = {}
	for _, text in ipairs(buttons) do named[text] = true end
	for _, b in pairs({ got.button, got.go }) do
		if Word(b) then T.ok(named[Word(b)], what .. ": a button the page has there: " .. tostring(Word(b))) end
	end
	if #buttons > 0 then T.ok(got.button ~= nil or got.go ~= nil, what .. ": a button") end
end

-- Everything wants doing at once; each thing done, the next in order is asked.
-- FAULT: two kinds swapped in the order; or a row's fee, place or button left out.
Case(NEXT, "C8.1 rank due, learn, tools, bank, Craft Next, Queue This Step: in that order, in the page's words", function()
	local w = World()
	local st, plan = w.st, w.plan
	st.learn = { how = "trainer", fee = 5500, npcs = { 3004 } }
	st.tools = { { kind = "buy", item = 5956, price = 18, npcs = { 3004 } } }
	w.ns.Store.Count = function(item) return { bags = 0, bank = item == 4306 and 20 or 0, mail = 0 } end
	w.ns.Queue.NextHere = function() return { spell = st.spell, count = 3 }, 1 end
	local kinds = {}
	local function Kind(got, what)
		T.ok(got and got.kind ~= nil and not kinds[got.kind], what .. ": a kind of its own (" .. tostring(got and got.kind) .. ")")
		kinds[got.kind] = true
	end

	local got = w.Next(plan, LINE)
	AsRow(got, First(w, "Gate", st, plan))
	Kind(got, "the rank")
	st.gate = nil
	got = w.Next(plan, LINE)
	AsRow(got, First(w, "Learn", st, false, false))
	Kind(got, "learn")
	st.learn = nil
	got = w.Next(plan, LINE)
	AsRow(got, First(w, "Tools", st))
	Kind(got, "tools")
	st.tools = nil
	got = w.Next(plan, LINE)
	AsRow(got, First(w, "Bank", st))
	Kind(got, "bank")
	w.ns.Store.Count = function() return { bags = 0, bank = 0, mail = 0 } end
	got = w.Next(plan, LINE)
	T.eq(got and Word(got.button), "Craft Next", "the step's recipe is next in the queue")
	Kind(got, "Craft Next")
	w.ns.Queue.NextHere = function() return { spell = 1, count = 3 }, 1 end
	got = w.Next(plan, LINE)
	T.eq(got and Word(got.button), "Queue This Step", "another recipe is next in the queue")
	Kind(got, "Queue This Step")
	w.ns.Queue.NextHere = function() return nil end
	T.eq(Word(w.Next(plan, LINE).button), "Queue This Step", "nothing queued")
end)

-- FAULT: no test of S.linked; or an empty action instead of nil.
Case(NEXT, "C8.2 nil: linked recipes, no profession, no route", function()
	local w = World()
	T.ok(w.Next(w.plan, LINE) ~= nil, "(an action to begin with)")
	T.eq(w.Next(nil, LINE), nil, "no route yet")
	T.eq(w.Next(w.plan, nil), nil, "no profession")
	w.ns.state.linked = true
	T.eq(w.Next(w.plan, LINE), nil, "someone's linked recipes")
end)

-- FAULT: the row function run on the window's own doc; or a press made while asking.
Case(NEXT, "C8.3 asking changes nothing and presses nothing", function()
	local w = World()
	local function Flat(v, depth)
		if type(v) ~= "table" or depth > 6 then return tostring(type(v) == "function" and "fn" or v) end
		local out = {}
		for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. Flat(x, depth + 1) end
		table.sort(out)
		return "{" .. table.concat(out, ",") .. "}"
	end
	local before, made = Flat(w.plan, 1), #ALL
	w.Next(w.plan, LINE)
	w.Next(w.plan, LINE)
	T.eq(Flat(w.plan, 1), before, "the plan is only read")
	T.eq(#w.ns.Route.calls, 0, "nothing queued, picked or switched")
	T.eq(#ALL, made, "no frame made")
end)

-- A step with nothing before its crafts.
local function Ready()
	local w = World()
	w.st.gate, w.st.learn = nil, nil
	return w
end

-- (The ruling of 2026-12-21: an entry still to learn says how, not Materials Needed.)
-- FAULT: Craft Next lit with nothing to craft; or LearnWord not asked.
Case(NEXT, "C8.4 Craft Next that can't be crafted: grayed, with what it lacks", function()
	local w = Ready()
	w.ns.Queue.NextHere = function() return { spell = w.st.spell, count = 3 }, 1 end
	T.ok(not w.Next(w.plan, LINE).button.off, "(it can be: lit)")
	w.ns.Craft.Count = function() return 0 end
	local a = w.Next(w.plan, LINE)
	T.eq(a.kind, "craft", "short of materials: still Craft Next's")
	T.eq(a.label, "Materials Needed", "said")
	T.eq(a.button.off, true, "grayed")
	T.eq(a.go and a.go.text, "Check Materials", "the way to them")
	w.ns.Pages = { LearnWord = function() return "Learn at Trainer" end }
	a = w.Next(w.plan, LINE)
	T.eq(a.label, "Learn at Trainer", "still to learn: how")
	T.ok(a.button.off == true and a.go == nil, "grayed, no Check Materials")
end)

-- FAULT: the grayed Take Pattern handed over as the thing to do, away from the bank.
Case(NEXT, "C8.5 its pattern in the bank: the bank first; there, Take Pattern", function()
	local w = Ready()
	w.st.learn = { how = "vendor", item = 900, npcs = { 3004 } }
	w.ns.Store.Count = function(item) return { bags = 0, bank = item == 900 and 1 or 0, mail = 0 } end
	local a = w.Next(w.plan, LINE)
	T.eq(a.kind, "bank", "away from the bank")
	T.eq(a.label, "Go to Bank", "said")
	w.ns.Store.BankOpen = function() return true end
	a = w.Next(w.plan, LINE)
	T.eq(a.kind, "learn", "at the bank")
	T.eq(Word(a.button), "Take Pattern", "its button")
	T.ok(not a.button.off, "lit")
end)

-- FAULT: a later step given the current one's Queue This Step (Route.QueueStep queues the current one).
Case(NEXT, "C8.6 a later step, a gap, every step done", function()
	local w = Ready()
	local V, plan = w.ns.LookViews, w.plan
	local a = V.NextAction(plan, LINE, plan.steps[2])
	T.eq(a.kind, "step", "a later step")
	T.ok(a.button == nil and a.go == nil and a.more == nil, "no button on it")
	T.eq(V.NextAction(plan, LINE, plan.steps[3]).kind, "none", "a gap")
	plan.skill = 190
	T.eq(w.Next(plan, LINE).label, "No steps left.", "every step done")
	plan.steps = { plan.steps[3] }
	plan.skill = 300
	T.eq(w.Next(plan, LINE).label, "No Recipe Gives Skill Here", "nothing but a gap")
end)

-- ---- the repairs V1, V4, V5, V8 --------------------------------------------------------------------------------------
-- FAULT: UnpricedPatterns not asked: "Total" said over an amount a pattern is missing from, or 0 for the patterns.
T.case("V1 a pattern with no price anywhere: named, its amount not known, the whole a known part", function()
	local w = World()
	local t = w.plan.total
	w.st.gate, w.st.learn, w.plan.ranks = nil, { how = "vendor", item = 99001, npcs = { 3004 } }, {}
	t.training, t.patterns, t.trainingAH = 0, 0, nil
	local a = w.ns.LookViews.Totals(w.plan)
	T.eq(a.patterns.copper, nil, "no figure for it, never 0")
	T.ok(a.patterns.sub and a.patterns.sub:find("No Price: ", 1, true) and a.patterns.sub:find("99001", 1, true), "named: " .. tostring(a.patterns.sub))
	T.eq(a.purchase.label, "Known Purchase Cost to 190", "the whole: a known part")
	T.eq(a.purchase.copper, 138000, "the materials")
	-- (With a price, or in the bags: nothing is missing.)
	w.st.learn.fee, t.patterns = 700, 700
	a = w.ns.LookViews.Totals(w.plan)
	T.ok(a.patterns.copper == 700 and a.patterns.sub == nil, "with a price: said")
	T.ok(a.purchase.label == "Total Purchase Cost to 190" and a.purchase.copper == 138700, "the whole is whole")
	w.st.learn.fee, t.patterns = nil, 0
	w.ns.Store.Count = function(item) return { bags = item == 99001 and 1 or 0, bank = 0, mail = 0 } end
	T.eq(w.ns.LookViews.Totals(w.plan).purchase.label, "Total Purchase Cost to 190", "in the bags: nothing to buy")
end)

-- FAULT: f.held never set (the drag ends at every redraw); or taken up without asking for key, id, time or button.
T.case("V4 a redraw in the middle of a drag: it goes on for the same graph, at that moment, with the button down; else it ends", function()
	local g = Graph()
	g.Press(345)
	g.Stands(156, "(dragged)")
	g.Draw("a", 153)
	T.eq(g.Following(), true, "the same graph drawn again: still dragged")
	g.Stands(156, "where it was")
	g.To(225)
	g.Stands(153, "and it follows the mouse")
	g.plot.scripts.OnMouseUp(g.plot, "LeftButton")
	T.eq(g.Following(), false, "until mouse up")
	g.Draw("a", 153)
	T.eq(g.Following(), false, "drawn again after it: not dragged")
	for what, Redraw in pairs({
		["another step"] = function(k) k.Draw("b", 153) end,
		["other figures"] = function(k) k.Draw("a", 154) end,
		["the button up"] = function(k)
			DOWN = false
			k.Draw("a", 153)
		end,
		["shown again later"] = function(k)
			k.p.d:Begin()
			k.p.d:Finish()
			GAME.now = GAME.now + 1
			k.Draw("a", 153)
		end,
	}) do
		local k = Graph()
		k.Press(345)
		T.eq(k.Following(), true, what .. ": (dragged)")
		Redraw(k)
		T.eq(k.Following(), false, what .. ": ended, no OnUpdate left")
		DOWN = false
	end
end)

-- FAULT: the HUSH test left out of the press; changed set at every draw (a button dead while the page redraws); or the bar's
-- buttons without a key.
T.case("V5.1 a press right after a button's action changed does nothing; a moment later it does the new one", function()
	local function Try(what, _w, Draw, top)
		local log = {}
		local function Do(name) return function() log[#log + 1] = name end end
		local function Put(key) Draw({ text = "Go", key = key, onClick = Do(key) }) end
		Put("buy")
		Button(top(), "Go"):Click()
		T.eq(table.concat(log, " "), "buy", what .. ": pressed")
		Put("craft")
		Button(top(), "Go"):Click()
		GAME.now = GAME.now + 0.3
		Button(top(), "Go"):Click()
		T.eq(table.concat(log, " "), "buy", what .. ": the second press of a double click reaches nothing")
		GAME.now = GAME.now + 1
		Button(top(), "Go"):Click()
		T.eq(table.concat(log, " "), "buy craft", what .. ": a second later: the new one")
		Put("craft")
		Button(top(), "Go"):Click()
		T.eq(table.concat(log, " "), "buy craft craft", what .. ": drawn again unchanged: at once")
	end
	for _, bold in ipairs({ false, true }) do
		local w = World()
		local frame = CreateFrame("Frame", nil, UIParent)
		Try(bold and "the bar, Bold" or "the bar", w, function(b)
			b.main = true
			w.ns.LookViews.Bar = function() return { label = "Next Action", title = "x", buttons = { b } } end
			w.ns.Cards.Bar(frame, w.ctx, bold)
		end, function() return frame end)
	end
	local w = World()
	local p = w.Page()
	Try("a card", w, function(b) p.Draw("Card", { title = "x", buttons = { b } }) end, function() return p.d.child end)
end)

-- FAULT: the step in the key of Previous and Next (every second press swallowed); one frame for the bar's first button.
T.case("V5.2 Previous and Next pressed twice at once move two steps", function()
	local w = World()
	local steps = {}
	for i = 1, 4 do
		local from = 145 + 5 * i
		steps[i] = { spell = 1000 + i, from = from, to = from + 5, crafts = 5, perCraft = { mats = { { 2321, 1 } }, cost = 10, unpriced = {}, old = {} },
			all = { cost = 50, toBuy = 50, need = { [2321] = 5 }, have = {}, gather = {} } }
	end
	w.plan.steps, w.plan.ranks, w.plan.skill = steps, {}, 150
	w.ns.Win = { tab = "route" }
	local frame = CreateFrame("Frame", nil, UIParent)
	w.ctx.redraw = function() w.ns.Cards.Bar(frame, w.ctx, false) end
	w.ctx.redraw()
	Button(frame, "Next"):Click()
	T.ok(Says(frame, "Step 2 of 4") ~= nil, "Next: the second step")
	Button(frame, "Next"):Click()
	T.ok(Says(frame, "Step 3 of 4") ~= nil, "Next again, at once: the third")
	Button(frame, "Previous"):Click()
	T.ok(Says(frame, "Step 2 of 4") ~= nil, "Previous: the second")
	Button(frame, "Previous"):Click()
	T.ok(Says(frame, "Next Action") ~= nil, "Previous again, at once: the first, the current one")
	T.eq(Button(frame, "Previous").enabled, false, "nothing before it")
	T.eq(#w.ns.Route.calls, 0, "nothing queued on the way")
end)

-- (The plan's repairs B7, B9 and B10, on the pieces alone. On the pages: test_look_bold.)
-- FAULT: the item left out of a piece's key; the guard on the left button alone; changed set at every draw.
T.case("R-B7 a card, a tile and a lane's row: a press right after another item came to it does nothing", function()
	for _, piece in ipairs({ "Card", "Tile", "Lane" }) do
		local p, log = World().Page(), {}
		local function Put(id)
			local spec = { itemID = id, amount = "1", rightClick = true, onClick = function(button) log[#log + 1] = button:sub(1, 1) .. id end,
				shift = { tip = "Remove", run = function() log[#log + 1] = "off " .. id end } }
			local f = p.Draw(piece, piece == "Lane" and { title = "Vendor", rows = { spec } } or spec)
			return piece == "Lane" and Seen(f, "Button")[1] or f
		end
		local function Click(b, button) b.scripts.OnClick(b, button or "LeftButton") end
		local b = Put(4306)
		Click(b)
		T.eq(table.concat(log, " "), "L4306", piece .. ": pressed")
		T.eq(Put(2321), b, piece .. ": (the same frame, another item)")
		Click(b)
		Click(b, "RightButton")
		SHIFT = true
		Click(b)
		SHIFT = false
		GAME.now = GAME.now + 0.3
		Click(b)
		T.eq(table.concat(log, " "), "L4306", piece .. ": nothing right after: left, right or with Shift")
		GAME.now = GAME.now + 1
		Click(b)
		T.eq(table.concat(log, " "), "L4306 L2321", piece .. ": a second later: the new one")
		Put(2321)
		Click(b, "RightButton")
		T.eq(table.concat(log, " "), "L4306 L2321 R2321", piece .. ": the same item drawn again: at once")
	end
end)

-- FAULT: Current sets the marker as a drag does (moved = true): it stays behind as the skill goes up.
T.case("R-B9 the graph's Current lets the marker follow the skill again", function()
	local g = Graph()
	g.Press(385)
	g.plot.scripts.OnMouseUp(g.plot, "LeftButton")
	g.Draw("a", 154)
	g.Stands(157, "put there: it stays")
	Button(g.f, "Current"):Click()
	g.Stands(154, "Current")
	g.Draw("a", 155)
	g.Stands(155, "a point gained: with the skill")
end)

-- FAULT: the chance of the point beside it; `moved` left on by a press on today's block; the choice kept for another step.
T.case("R-B10 blocks: each says its chance, a press chooses it, today's goes on with the skill", function()
	local p = World().Page(428)
	local f
	local function Put(id, today)
		f = p.Draw("Blocks", { id = id, at = At, view = View({ lo = 150, n = 10, from = 152, to = 158, today = today, bands = { { 1, 150 }, { 2, 155 } },
			p = { 1, 1, 1, 0.95, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4 } }) })
	end
	local function Block(s)
		for _, b in ipairs(Seen(f, "Button")) do
			if b.scripts.OnEnter then b.scripts.OnEnter(b) end
			local first = TIP.lines[1] or ""
			if b.scripts.OnLeave then b.scripts.OnLeave(b) end
			TIP:Hide()
			if first:find("^Skill " .. s) or first:find("^Current: " .. s) then return b end
		end
	end
	Put("a", 153)
	for _, pct in ipairs({ "100%", "95%", "90%", "80%", "70%", "60%" }) do T.ok(Says(f, pct) ~= nil, "a block of " .. pct) end
	T.ok(Says(f, "50%") == nil and Block(158) == nil and Block(151) == nil, "the step's own points alone")
	T.ok(Says(f, "At 153") ~= nil, "at first today")
	local b = Block(156)
	T.ok(b, "156 can be pressed")
	b.scripts.OnClick(b, "LeftButton")
	T.ok(Says(f, "At 156") ~= nil, "pressed: 156")
	Put("a", 154)
	T.ok(Says(f, "At 156") ~= nil, "a point gained: still 156")
	b = Block(154)
	b.scripts.OnClick(b, "LeftButton")
	Put("a", 155)
	T.ok(Says(f, "At 155") ~= nil, "today's pressed: on with the skill")
	b = Block(157)
	b.scripts.OnClick(b, "LeftButton")
	Put("b", 155)
	T.ok(Says(f, "At 155") ~= nil, "another step: today again")
end)

-- FAULT: the gap's words in its tooltip alone; or left on the frame when the next road has none.
T.case("R-B10 a gap on the road has its words on show", function()
	local p = World().Page()
	local f = p.Draw("Road", { road = Road({ 1000, 500, false, 200 }, { gap = 3 }) })
	T.ok(Holds(f, "No Recipe Gives Skill Here") and Holds(f, "170-180"), "what it is and its skills, without hovering")
	f = p.Draw("Road", { road = Road({ 1000, 500 }) })
	T.ok(not Holds(f, "No Recipe Gives Skill Here"), "a road without one: nothing left of it")
end)

-- FAULT: SetFont left out of Restyle (large text in the old font); or one height for all of them.
T.case("V8 the player's font changed: every large text has it, each at its own height", function()
	local w = World()
	local parent, texts = CreateFrame("Frame", nil, UIParent), {}
	for i, px in ipairs({ 18, 31, 48 }) do
		local fs = w.ns.Cards.Big(parent, px)
		texts[i] = { fs = fs, px = px }
		rawset(fs, "SetFont", function(self, face, size)
			rawset(self, "face", face)
			rawset(self, "px", size)
		end)
	end
	w.ns.API.Font = function() return "Fonts/New.ttf" end
	T.ok(#w.styled > 0, "(told of a font change)")
	for _, fn in ipairs(w.styled) do fn() end
	for _, t in ipairs(texts) do
		T.eq(rawget(t.fs, "face"), "Fonts/New.ttf", t.px .. ": the new font")
		T.eq(t.fs.px, t.px, t.px .. ": its own height")
	end
end)

return T.done()
