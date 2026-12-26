-- Glowey's Recipes: what Pick a Look draws: the sample cards and our own window for them. Which cards there are, what is picked
-- and what that sets is Modules/Styles.lua's. Contract: CLAUDE_TEAM/STYLE_PICKER_PLAN.md, its Amendment 1 first. Sizes, colors
-- and the samples: Development/Design/style-picker/SPEC.md.
--   local grid = ns.StyleCards.Grid(onPick)     onPick(key) when a card is pressed; may be nil
--   grid.Fill(parent, list, width, columns)     draws the cards at parent's top left and answers the height they take, 0
--                                               without a parent. list: { key, sample, name, line } is a card (sample: one of
--                                               SAMPLES, else it has no picture), { head = text } a heading over what follows
--   grid.Set(picked, current, state)            picked, current: { [key] = true } or nil. state: nil, "picked" (the others
--                                               dimmed) or "off" (all of them, and none takes a press)
--   grid.Button(key)                            its card, or nil
--   local win = ns.StyleCards.Window({ back, next, close })       hidden; nil without ns.API. close: the X and Escape too
--   win.page, win.SetPage({ title, desc, height, back, last, aim })       page: where a grid goes. back = false: no Back
--                                               button. last: Finish for Next. aim: the button a controller starts on
-- It reads ns.L, ns.API, ns.Host, ns.Pad, ns.Items and ns.standalone, nothing else of ours. Nothing on it is secure, so a fight
-- blocks none of it. A sample is a picture made of constants on one frame: no mouse, no script, no timer.
-- Only its item names are the client's. One the client doesn't have yet is drawn in English and, with the grid in sight, asked
-- for once (ns.Items.Want, the grid its owner); with the last answer in, the grid is drawn again, once: same picks, same page.
-- Going out of sight drops the waits (ns.Items.Drop). At the next showing the grid is drawn again if names came meanwhile, and
-- what had no answer is asked for again. A failed load is asked for again only when the picker is opened anew: a Fill on
-- another parent, or on a grid out of sight. With every name there, ns.Items isn't touched.
-- luacheck: read globals C_Item CreateFrame UIParent
local _, ns = ...

local Cards = {}
ns.StyleCards = Cards

local L = ns.L
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil

local GAP = 10                         -- between two cards, across and down, and over a second heading
local LEAST, LEAST_OF_3 = 274, 179     -- a card's least width, two and three to a row
local PAD, SPACE = 8, 6                -- a card's four sides; over its name, and between name, "Current" and tick
local NAME, TICK = 16, 16              -- the name's row at least; the tick
local HEAD, HEAD_GAP = 18, 4           -- a heading's row, the room under it
local PAGE_W, PAGE_H = 558, 354        -- our window's page: as wide as Daylight UI's, and as high as fits there unscrolled
local CHECK = "common-icon-checkmark"
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local SHELL = { noBevel = true }

local looks = {}                                      -- each grid's own function for a change of look
local grown = setmetatable({}, { __mode = "k" })      -- our window's page -> function(height), for a grid drawn again on it

-- ---------------------------------------------------------------------------------------------
-- Colors
-- ---------------------------------------------------------------------------------------------

-- One of GloweyLib's Host functions, by name; one it hasn't is skipped.
local function Host(name, ...)
	local fn = ns.Host and ns.Host[name]
	if fn then return fn(...) end
end

-- A color is a role ("VALUE"; "pop": the accent), which follows the look by itself, or a fixed one: 0xrrggbb or { r, g, b }.
local function RGB(c)
	if type(c) == "table" then return c[1], c[2], c[3] end
	return floor(c / 65536) / 255, floor(c / 256) % 256 / 255, c % 256 / 255
end
-- (Untrack: a part that had a role before isn't painted back in it at the next change of look.)
local function Paint(tex, c, a)
	if type(c) == "string" then return Host("Tint", tex, c, a) end
	Host("Untrack", tex)
	local r, g, b = RGB(c)
	tex:SetColorTexture(r, g, b, a or 1)
end
local function Ink(fs, c)
	if type(c) == "string" then return Host("Ink", fs, c) end
	Host("Untrack", fs)
	fs:SetTextColor(RGB(c))
end

-- Daylight UI's surfaces for a card (API.CardColors), or nil: a card then has the look's own shell (Host.Skin).
local function Surfaces()
	local get = ns.API.CardColors
	local c = type(get) == "function" and get() or nil
	return type(c) == "table" and c.card and c.cardEdge and c.stage and c or nil
end

-- What the samples are made of, in our look and in Blizzard Style (bar: only that has a title bar). under: the tabs under a
-- window; see: how solid the pinned list's ground is; rim, thick: its edge.
local DARK = { win = 0x141417, winEdge = 0x060607, card = 0x1b1b1f, inset = 0x0e0e10, edge = 0x2a2a30, icon = 0x000000,
	under = { tab = 0x141417, lit = 0x141417, edge = 0x2a2a30, drop = 0, foot = true },
	list = 0x141417, see = 0.9, rim = 0x060607, thick = 1, slim = 0x141417 }
local GAME = { win = 0x1c1713, winEdge = 0x6e4a2a, card = 0x14100d, inset = 0x0b0908, edge = 0x6b5843, icon = 0x78706b,
	bar = 0x403c37, barLine = 0x0d0c0b, tabs = { tab = 0x211812, lit = 0x3a2c20, edge = 0x6b5843, drop = 2 },
	under = { tab = 0x211812, lit = 0x3a2c20, edge = 0x6b5843, drop = 0 },
	list = 0x141417, see = 0.95, rim = 0x6a665f, thick = 2, slim = 0x000000,
	listTabs = { tab = 0x2d2925, lit = 0x524b43, edge = 0x6a665f, drop = 2 } }
-- (Without Daylight UI the pinned list has the game's colors whatever look the windows have: PinnedList.lua's INKS.)
local GAME_INKS = { TITLE = { 1, 0.82, 0 }, LABEL = { 1, 0.82, 0 }, pop = { 1, 0.82, 0 }, VALUE = { 1, 1, 1 }, TEXT = { 0.9, 0.9, 0.9 },
	GOOD = { 0.1, 1, 0.1 }, WARN = { 1, 0.5, 0.25 } }
-- A recipe's orange, yellow, green and gray (Doc.lua's DIFF_RGB).
local SKILL = { { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } }
-- What the pinned list, which one can see through, lies over: height and color of three bands.
local WORLD = { { 65, 0x43555c }, { 45, 0x4c5b3d }, { 80, 0x39462e } }

-- ---------------------------------------------------------------------------------------------
-- A sample's parts. s: its one frame (s.set: DARK or GAME). x, y: right and down from its top left.
-- ---------------------------------------------------------------------------------------------

-- What lies over what, as sublevels of one layer; every text is in the layer above. (A box takes the next one too, an icon
-- the next two.)
local WIN, BAR, CARD, MARK, ICON, OVER, TOP = -8, -6, -5, -3, -2, 1, 4

-- The next part of a kind: the one the drawing before had there, else a new one.
local function Take(s, kind, make)
	local list = s.parts[kind]
	if not list then
		list = { used = 0 }
		s.parts[kind] = list
	end
	local n = list.used + 1
	list.used = n
	list[n] = list[n] or make(s, kind)
	list[n]:ClearAllPoints()
	list[n]:Show()
	return list[n]
end

local function MakeFill(s, depth) return s:CreateTexture(nil, "ARTWORK", nil, depth) end
local function MakeIcon(s, kind) return s:CreateTexture(nil, "ARTWORK", nil, kind == "full" and ICON + 2 or ICON + 1) end
local function MakeCheck(s)
	local tex = s:CreateTexture(nil, "ARTWORK", nil, TOP)
	tex:SetAtlas(CHECK)
	return tex
end
local function MakeText(s, size)
	local fs = ns.API.Text(s, size)
	fs:SetWordWrap(false)
	return fs
end

local function Put(s, tex, x, y, w, h)
	tex:SetPoint("TOPLEFT", s, "TOPLEFT", x, -y)
	tex:SetSize(w, h)
	return tex
end
-- (A role as this sample has it.)
local function Role(s, c) return s.inks and s.inks[c] or c end

local function Fill(s, depth, x, y, w, h, c, a)
	Paint(Put(s, Take(s, depth, MakeFill), x, y, w, h), Role(s, c), a)
end
-- A ground in an edge of 1.
local function Box(s, depth, x, y, w, h, ground, edge)
	Fill(s, depth, x, y, w, h, edge)
	Fill(s, depth + 1, x + 1, y + 1, w - 2, h - 2, ground)
end
-- An edge alone, n thick, round something one can see through.
local function Rim(s, depth, x, y, w, h, n, c)
	Fill(s, depth, x, y, w, n, c)
	Fill(s, depth, x, y + h - n, w, n, c)
	Fill(s, depth, x, y + n, n, h - 2 * n, c)
	Fill(s, depth, x + w - n, y + n, n, h - 2 * n, c)
end

-- A line of text halfway up a row of h: from x, or at the "RIGHT" or "CENTER" of w. Wider than w it is hidden. A list of texts
-- is one line with dots between them, the last of them left out where they have no room. Answers its width, nil when hidden.
local function Say(s, x, y, w, h, text, c, side, size)
	local fs = Take(s, size or "tiny", MakeText)
	local n, wide = type(text) == "table" and #text or 0
	repeat
		fs:SetText(n > 0 and table.concat(text, " · ", 1, n) or text)
		wide, n = ceil(fs:GetUnboundedStringWidth() or 0), n - 1
	until wide <= w or n < 1
	if wide > w then
		fs:Hide()
		return nil
	end
	Ink(fs, Role(s, c))
	side = side or "LEFT"
	fs:SetPoint(side, s, "TOPLEFT", x + (side == "RIGHT" and w or side == "CENTER" and w / 2 or 0), -(y + h / 2))
	return wide
end

-- A name on two lines of h: as many of its words on the first as have room there. Either line wider than w: neither is drawn,
-- never half a name. (ruler: a text that is only measured.)
local function Two(s, x, y, w, h, name, c, side)
	if not s.ruler then
		s.ruler = MakeText(s, "tiny")
		s.ruler:Hide()
	end
	local first, second = name, nil
	while true do
		s.ruler:SetText(first)
		local rest, word = first:match("^(.+) (%S+)$")
		if not rest or (s.ruler:GetUnboundedStringWidth() or 0) <= w then break end
		first, second = rest, second and word .. " " .. second or word
	end
	if second then
		-- (The ruler still has the first line.)
		local wide = s.ruler:GetUnboundedStringWidth() or 0
		s.ruler:SetText(second)
		if max(wide, s.ruler:GetUnboundedStringWidth() or 0) > w then return end
	end
	Say(s, x, y, w, h, first, c, side)
	if second then Say(s, x, y + h, w, h, second, c, side) end
end

-- An item's icon, or a file's, with an edge of 1 outside it. Answers its texture and the file.
local function Icon(s, x, y, size, what)
	Fill(s, ICON, x - 1, y - 1, size + 2, size + 2, s.set.icon)
	local get = C_Item and C_Item.GetItemIconByID
	local file = type(what) == "string" and what or get and get(what) or UNKNOWN
	local tex = Put(s, Take(s, "icon", MakeIcon), x, y, size, size)
	tex:SetTexture(file)
	-- (The crop again after every SetTexture, as in Cards.lua's SetIcon.)
	tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	tex:SetVertexColor(1, 1, 1)
	tex:SetDesaturated(false)
	tex:SetAlpha(1)
	return tex, file
end
-- One that fills up (Cards.lua's SetIcon): gray, in color from below as far as it is held (0 to 1), a line there.
local function Filled(s, x, y, size, item, held)
	local gray, file = Icon(s, x, y, size, item)
	gray:SetDesaturated(true)
	gray:SetVertexColor(0.45, 0.45, 0.45)
	local down = size * (1 - held)
	local tex = Put(s, Take(s, "full", MakeIcon), x, y + down, size, size - down)
	tex:SetTexture(file)
	tex:SetTexCoord(0.08, 0.92, 0.92 - 0.84 * held, 0.92)
	Fill(s, OVER, x, y + down - 1, size, 2, "VALUE", 0.9)
end
local function Check(s, x, y, size) Put(s, Take(s, "check", MakeCheck), x, y, size, size) end
-- A bar of 3 on a ground of its own.
local function Bar(s, x, y, w, held, need, c, a)
	Fill(s, OVER, x, y, w, 3, c, a)
	if held > 0 then Fill(s, OVER + 1, x, y, max(1, w * held / need), 3, "WARN") end
end

-- Tabs from x in a row of `high`, the lit-th lit: words over a line of the accent; with box (its colors) each in a box of its
-- own, the others box.drop lower. One that would go past `right` is left out, and what comes after it.
local function Tabs(s, x, y, right, high, words, lit, box)
	for i, word in ipairs(words) do
		local on = i == lit
		local pad, drop = box and 3 or 0, box and not on and box.drop or 0
		local wide = Say(s, x + pad, y + drop, right - x - 2 * pad, high - drop - (box and 0 or 2), word, on and "VALUE" or "LABEL")
		if not wide then return end
		wide = wide + 2 * pad
		if box then Box(s, BAR, x, y + drop, wide, high - drop, on and box.lit or box.tab, box.edge) end
		if on and (not box or box.foot) then Fill(s, MARK, x, y + high - 2, wide, high > 13 and 1 or 2, "pop") end
		x = x + wide + (box and 2 or 8)
	end
end

-- ---------------------------------------------------------------------------------------------
-- What the samples show: one Leatherworker at skill 150
-- ---------------------------------------------------------------------------------------------

local ITEMS = { [4455] = "Raptor Hide Harness", [4265] = "Heavy Armor Kit", [3719] = "Hillman's Cloak", [4251] = "Hillman's Shoulders",
	[2319] = "Medium Leather", [5966] = "Guardian Gloves", [8173] = "Thick Armor Kit", [4461] = "Raptor Hide", [11137] = "Vision Dust",
	[3827] = "Mana Potion", [3182] = "Spider's Silk", [5637] = "Large Fang", [1206] = "Moss Agate", [5500] = "Iridescent Pearl",
	[4236] = "Cured Heavy Hide", [4304] = "Thick Leather", [4234] = "Heavy Leather", [4291] = "Silken Thread", [2321] = "Fine Thread" }
local missing     -- { [item] = true }: drawn in English; each grid.Fill puts its own table here
-- An item's name in the player's language, nil as long as the game doesn't have it.
local function GameName(item)
	local ok, name
	if C_Item and C_Item.GetItemNameByID then ok, name = pcall(C_Item.GetItemNameByID, item) end
	return ok and type(name) == "string" and name ~= "" and name or nil
end
-- That name, else the English one, and the item is noted.
local function NameOf(item)
	local name = GameName(item)
	if name then return name end
	if missing then missing[item] = true end
	return ITEMS[item]
end

-- An amount in the game's coins, as Core.lua's Coins.
local function Coins(gold, silver)
	local text = silver .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
	return gold > 0 and gold .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t " .. text or text
end
local function Percent(n) return L["%d%%"]:format(n) end
local function Today() return L["Current: %d"]:format(150) .. " · |cffff8040" .. L["Orange"] .. "|r" end

-- The chance of a skill-up at a skill, in percent, and its color.
local function Chance(at) return at <= 160 and 100 or (180 - at) * 5 end
local function Band(at) return SKILL[at < 160 and 1 or at < 170 and 2 or 3] end
-- That chance as a column on its foot, `full` high at 100%: n of the color, a fainter one under it.
local function Column(s, x, foot, w, full, n, at)
	local high = max(n, floor(full * Chance(at) / 100 + 0.5))
	Fill(s, CARD, x, foot - high, w, n, Band(at))
	if high > n then Fill(s, CARD, x, foot - high + n, w, high - n, Band(at), 0.45) end
end

-- ---------------------------------------------------------------------------------------------
-- Page 1: the Recipes window, 258 x 104
-- ---------------------------------------------------------------------------------------------

local NARROW = { L["Recipes"], L["Queue"], L["Route"], L["Profit"] }
local BROAD = { L["Route"], L["Materials"], L["Recipes"], L["Queue"], L["Profit"] }
local PROFESSIONS = { "Interface\\Icons\\Trade_LeatherWorking", "Interface\\Icons\\Trade_Alchemy", "Interface\\Icons\\INV_Misc_Food_15" }
-- Recipes: item, its color, how many the bags make. The new layout's: item, color, skill, where from, how many.
local BOOK = { { 4455, 1, 4 }, { 4265, 2, 8 }, { 3719, 2, 4 }, { 4251, 3 }, { 2319, 4, 2 } }
local NEWS = { { 4455, 1, 140, L["Vendor"], 4 }, { 3719, 2, 125, L["Trainer"], 4 }, { 4251, 3, 105, L["Trainer"], 0 } }
-- The first one's materials: item, held, needed, how many one craft takes.
local PARTS = { { 4461, 90, 144, 6 }, { 4234, 81, 96, 4 }, { 2321, 8, 48, 2 } }
-- Bold's road: a stop's width, its cost as a column's height (none: 0), its icon where there is room.
local ROAD = { { 31, 2, 4455 }, { 10, 1 }, { 37, 1, 8173 }, { 28, 2, 252462 }, { 13, 1 }, { 16, 0, 15564 }, { 55, 16, 15083 },
	{ 37, 7, 15094 }, { 11, 8 } }

-- A small window at x, 4 with its title and, given words, its tabs (the first lit): its page then begins at y 32.
local function Mini(s, x, w, h, words)
	local c = s.set
	Box(s, WIN, x, 4, w, h, c.win, c.winEdge)
	if c.bar then
		Fill(s, BAR, x + 1, 5, w - 2, 12, c.bar)
		Fill(s, BAR, x + 1, 17, w - 2, 1, c.barLine)
	end
	Say(s, x + 6, 4, w - 12, 14, L["Leatherworking"], "TITLE", c.bar and "CENTER")
	if not words then return end
	Fill(s, BAR, x + 1, 31, w - 2, 1, c.bar and c.edge or "VALUE", not c.bar and 0.06 or nil)
	Tabs(s, x + (c.bar and 4 or 6), 18, x + w - 4, 13, words, 1, c.tabs)
end

-- The recipes in rows of 13, `pad` free on both sides, the first one picked. (Without counts they are in an inset, whose top
-- edge stays free of that color.)
local function Book(s, x, y, w, pad, counts)
	local free = counts and 0 or 1
	Fill(s, MARK, x, y + free, w, 13 - free, "pop", 0.16)
	for i, r in ipairs(BOOK) do
		local at = y + 13 * (i - 1)
		local n = counts and r[3] and Say(s, x + pad, at, w - 2 * pad, 13, ("[%d]"):format(r[3]), "VALUE", "RIGHT")
		Say(s, x + pad, at, w - 2 * pad - (n and n + 4 or 0), 13, NameOf(r[1]), SKILL[r[2]])
	end
end

local function Compact(s)
	Mini(s, 47, 164, 96, NARROW)
	Book(s, 48, 32, 162, 5, true)
end

local function New(s)
	Mini(s, 47, 164, 96, NARROW)
	Fill(s, MARK, 48, 32, 162, 22, "pop", 0.16)
	for i, r in ipairs(NEWS) do
		local y = 10 + 22 * i
		Say(s, 53, y, 152, 11, NameOf(r[1]), SKILL[r[2]])
		Say(s, 53, y + 11, 152, 11, { L["Skill %d"]:format(r[3]), r[4], L["Can Make %d"]:format(r[5]) }, r[5] > 0 and "TEXT" or "OFF")
	end
end

local function Blizzard(s)
	local c = s.set
	for i, file in ipairs(PROFESSIONS) do
		local tex = Icon(s, 4, 3 + 19 * i, 16, file)
		if i > 1 then tex:SetVertexColor(0.6, 0.6, 0.6) end
	end
	Mini(s, 22, 232, 84)
	Box(s, CARD, 25, 19, 107, 66, c.inset, c.edge)
	Book(s, 26, 19, 105, 3)
	Box(s, CARD, 134, 19, 117, 66, c.inset, c.edge)
	Icon(s, 138, 21, 22, 4455)
	Two(s, 164, 21, 83, 11, NameOf(4455), "VALUE")
	for i, m in ipairs(PARTS) do
		local y = 33 + 12 * i
		Icon(s, 138, y, 11, m[1])
		Say(s, 153, y, 94, 12, ("%d/%d %s"):format(m[2], m[4], NameOf(m[1])), "VALUE")
	end
	Tabs(s, 36, 88, 254, 12, NARROW, 1, c.under)
end

local function Standard(s)
	local c = s.set
	Mini(s, 5, 248, 96, BROAD)
	for i, item in ipairs({ 4455, 5966, 8173 }) do
		local y = 11 + 22 * i
		Box(s, CARD, 10, y, 142, 20, c.card, c.edge)
		if i == 1 then Fill(s, MARK, 10, y, 3, 20, "pop") end
		Icon(s, 15, y + 3, 14, item)
		Say(s, 34, y, 113, 20, ("%d. %s"):format(i, NameOf(item)), "VALUE")
	end
	Box(s, CARD, 156, 33, 92, 64, c.card, c.edge)
	Icon(s, 161, 37, 18, 4455)
	Two(s, 183, 35, 60, 11, NameOf(4455), "VALUE")
	for i, m in ipairs(PARTS) do
		local y = 47 + 12 * i
		Icon(s, 161, y, 11, m[1])
		Bar(s, 176, y + 4, 25, m[2], m[3], "VALUE", 0.12)
		Say(s, 205, y, 38, 12, ("%d / %d"):format(m[2], m[3]), "VALUE", "RIGHT")
	end
end

local function Bold(s)
	Mini(s, 5, 248, 96, BROAD)
	local x = 10
	for i, stop in ipairs(ROAD) do
		local w, cost, item = stop[1], stop[2], stop[3]
		Fill(s, CARD, x, 65, w - 1, 12, i == 1 and "pop" or "LABEL", i == 1 and 0.85 or 0.2)
		Say(s, x, 65, w - 1, 12, tostring(i), "VALUE", "CENTER")
		if item then Icon(s, x + (w - 14) / 2, 50, 14, item) end
		if cost > 0 then Fill(s, CARD, x + (w - 10) / 2, 49 - cost, 10, cost, i == 1 and "pop" or cost == 16 and "WARN" or "LABEL") end
		x = x + w
	end
	Icon(s, 10, 80, 16, 4455)
	local n = Say(s, 31, 79, 137, 19, Percent(100), "VALUE", "RIGHT", "body")
	Say(s, 31, 79, 137 - (n and n + 5 or 0), 19, NameOf(4455), "VALUE")
	for i = 0, 14 do Column(s, 173 + 5 * i, 96, 5, 16, 1, 150 + 2 * i) end
end

-- ---------------------------------------------------------------------------------------------
-- Page 2: Bold's materials and chances, 258 x 88
-- ---------------------------------------------------------------------------------------------

-- Materials: item, still to get, the share of it that is held.
local LANES = { { L["Farm"], "GOOD", { 4304, 87, 0.63 }, { 4234, 35, 0.7 } }, { L["Vendor"], "VALUE", { 4291, 42, 0.32 }, { 2321, 40, 0.17 } },
	{ L["Auction House"], "pop", { 4461, 54, 0.63 }, { 11137, 36, 0.25 } } }
local WALL = { { 4461, 54, 0.63 }, { 4234, 35, 0.7 }, { 4291, 42, 0.32 }, { 11137, 36, 0.25 }, { 3827, 12, 0.75 } }

local function Lanes(s)
	local c = s.set
	for i, lane in ipairs(LANES) do
		local x = 84 * i - 79
		Box(s, CARD, x, 4, 80, 80, c.card, c.edge)
		Fill(s, MARK, x, 4, 80, 3, lane[2])
		Say(s, x + 4, 9, 72, 14, lane[1], "TITLE")
		for n = 3, 4 do
			local m, y = lane[n], 30 * n - 67
			Filled(s, x + 4, y, 16, m[1], m[3])
			Say(s, x + 24, y, 52, 17, tostring(m[2]), "VALUE", nil, "body")
			Say(s, x + 4, y + 17, 72, 12, NameOf(m[1]), "TEXT")
		end
	end
end

local function Wall(s)
	local c = s.set
	for i, m in ipairs(WALL) do
		local x = 50 * i - 44
		Box(s, CARD, x, 4, 46, 80, c.card, c.edge)
		Filled(s, x + 9, 8, 28, m[1], m[3])
		Say(s, x + 1, 38, 44, 16, tostring(m[2]), "VALUE", "CENTER", "body")
		Two(s, x + 1, 54, 44, 12, NameOf(m[1]), "TEXT", "CENTER")
	end
end

local function Graph(s)
	local n = Say(s, 9, 3, 240, 20, Percent(100), "TITLE", nil, "title") or 0
	Say(s, 19 + n, 3, 230 - n, 20, Today(), "TEXT")
	for i, word in ipairs({ L["Orange"], L["Yellow"], L["Green"] }) do
		Say(s, 80 * i - 61, 23, 70, 12, word, SKILL[i])
		Say(s, 80 * i - 71, 73, 70, 12, tostring(140 + 10 * i), "LABEL")
	end
	for i = 0, 29 do Column(s, 9 + 8 * i, 71, 8, 36, 2, 150 + i) end
	Fill(s, CARD, 9, 71, 240, 1, "LABEL")
	-- (The marker, on today's skill.)
	Fill(s, OVER, 12, 35, 2, 36, "VALUE", 0.9)
	Fill(s, OVER + 1, 8, 34, 10, 10, 0x000000)
	Fill(s, OVER + 2, 9, 35, 8, 8, "pop")
end

local function Blocks(s)
	Say(s, 9, 3, 240, 14, Today(), "TEXT")
	for i = 0, 15 do
		local at, x, y = 150 + i, 14 + 30 * (i % 8), 17 + 34 * floor(i / 8)
		local p = Chance(at)
		if i == 0 then Rim(s, CARD, x - 2, y - 2, 24, 24, 2, "VALUE") end
		Fill(s, CARD, x, y, 20, 20, Band(at), 0.55)
		if p < 100 then Fill(s, MARK, x, y, 20, (100 - p) / 5, 0x000000, 0.6) end
		Say(s, x - 5, y, 30, 20, tostring(at), "VALUE", "CENTER")
		Say(s, x - 5, y + 22, 30, 12, Percent(p), "TEXT", "CENTER")
	end
end

-- ---------------------------------------------------------------------------------------------
-- Page 3: the pinned list, 163 x 190: each 155 wide at 4, 4, what is in it 144 wide from x 10
-- ---------------------------------------------------------------------------------------------

-- Materials: item, held, needed, what the rest costs on the Auction House in gold and silver.
local POP = { { 4461, 90, 144, 1, 12 }, { 11137, 12, 48, 2, 61 }, { 3827, 36, 48, 0, 16 }, { 3182, 4, 10, 0, 72 }, { 5637, 1, 4, 0, 28 },
	{ 1206, 0, 3, 0, 45 }, { 5500, 0, 2, 0, 60 }, { 4236, 1, 1 } }

local function Held(m) return ("%d / %d"):format(m[2], m[3]) end

-- All but its rows, which are `high` together; answers where they begin.
local function List(s, high, titled, slim)
	local c = s.set
	local tabs = titled and (c.bar and 19 or 20) or 5
	local sum = tabs + 19 + high + 4
	if slim then
		Fill(s, WIN, 4, 4, 155, sum + 17, c.slim, 0.5)
	else
		local n = c.thick
		Fill(s, WIN, 4 + n, 4 + n, 155 - 2 * n, sum + 17 - 2 * n, c.list, c.see)
		Rim(s, WIN, 4, 4, 155, sum + 17, n, c.rim)
	end
	if titled and c.bar then
		Fill(s, BAR, 6, 6, 151, 14, c.bar)
		Fill(s, BAR, 6, 20, 151, 1, c.barLine)
		Say(s, 6, 4, 151, 17, L["Materials for the Queue"], "TITLE", "CENTER", "small")
	elseif titled then
		Say(s, 10, 9, 144, 15, L["Materials for the Queue"], "TITLE", nil, "small")
	end
	local box = not slim and c.listTabs or nil
	if box then Fill(s, BAR, 10, 4 + tabs + 15, 144, 1, box.edge) end
	Tabs(s, 10, 4 + tabs, 154, 15, { L["Farm"] .. " (3)", L["Vendor"] .. " (3)", L["AH"] .. " (7)" }, 3, box)
	-- (The amount only beside its label: an Auction House amount never stands without the word Estimate.)
	local n = Say(s, 10, 4 + sum, 144, 12, L["Total AH Estimate"], "LABEL")
	if n then Say(s, 14 + n, 4 + sum, 140 - n, 12, Coins(5, 94), "VALUE", "RIGHT") end
	return 4 + tabs + 19
end

local function Full(s)
	local top = List(s, 120, true)
	for i = 1, 5 do
		local m, y = POP[i], top + 24 * (i - 1)
		Icon(s, 10, y + 2, 16, m[1])
		Say(s, 30, y, 80, 13, NameOf(m[1]), "VALUE", nil, "small")
		Say(s, 30, y + 13, 83, 11, L["Estimate: %s"]:format(Coins(m[4], m[5])), "TEXT")
		Say(s, 114, y, 38, 13, Held(m), "VALUE", "RIGHT")
		Bar(s, 114, y + 14, 38, m[2], m[3], 0x000000, 0.8)
	end
	-- (Its scroll bar.)
	Fill(s, CARD, 155, top, 3, 120, "VALUE", 0.06)
	Fill(s, MARK, 155, top, 3, 75, "pop")
end

local function Slim(s)
	local top = List(s, 104, false, true)
	for i, m in ipairs(POP) do
		local y, done = top + 13 * (i - 1), m[2] >= m[3]
		Say(s, 10, y, 38, 13, Held(m), done and "GOOD" or "VALUE", "RIGHT")
		Say(s, 55, y, done and 86 or 99, 13, NameOf(m[1]), done and "GOOD" or "VALUE")
		if done then Check(s, 144, y + 1, 10) end
	end
end

local function Squares(s)
	local top = List(s, 68, s.set.bar ~= nil)
	for i, m in ipairs(POP) do
		local x, y = 10 + 36 * ((i - 1) % 4), top + 36 * floor((i - 1) / 4)
		local tex = Icon(s, x + 1, y + 1, 30, m[1])
		if m[2] < m[3] then
			Bar(s, x + 1, y + 28, 30, m[2], m[3], 0x000000, 0.8)
			Say(s, x, y + 14, 30, 14, tostring(m[3] - m[2]), "VALUE", "RIGHT", "small")
		else
			tex:SetDesaturated(true)
			tex:SetAlpha(0.55)
			Check(s, x + 15, y + 14, 16)
		end
	end
end

-- Each sample: its size, its drawing, whether it is the pinned list.
local SAMPLES = {
	compact = { 258, 104, Compact }, blizzard = { 258, 104, Blizzard }, new = { 258, 104, New }, standard = { 258, 104, Standard },
	bold = { 258, 104, Bold }, lanes = { 258, 88, Lanes }, wall = { 258, 88, Wall }, graph = { 258, 88, Graph }, blocks = { 258, 88, Blocks },
	full = { 163, 190, Full, true }, slim = { 163, 190, Slim, true }, grid = { 163, 190, Squares, true },
}

-- A card's picture: its sample on its ground, drawn anew with the parts it has. No such sample: no picture.
local function Draw(card, def)
	local s = card.sample
	for _, list in pairs(s.parts) do
		list.used = 0
		for _, part in ipairs(list) do part:Hide() end
	end
	card.picture:SetShown(def ~= nil)
	if not def then return end
	card.picture:SetSize(max(1, card.wide), def[2])
	local y = 0
	for i, tex in ipairs(card.grounds) do
		local band = def[4] and WORLD[i]
		local high = band and band[1] or def[2]
		tex:ClearAllPoints()
		tex:SetPoint("TOPLEFT", card.picture, "TOPLEFT", 0, -y)
		tex:SetPoint("TOPRIGHT", card.picture, "TOPRIGHT", 0, -y)
		tex:SetHeight(high)
		tex:SetShown(i == 1 or band ~= nil)
		if band then
			Paint(tex, band[2])
		elseif card.colors then
			Paint(tex, card.colors.stage, card.colors.stage[4])
		else
			Paint(tex, 0x000000, 0.4)
		end
		y = y + high
	end
	-- (Without Daylight UI the pinned list is the game's, in any look.)
	local game
	if def[4] then game = ns.standalone == true else game = Host("Blizzard") == true end
	s.set, s.inks = game and GAME or DARK, def[4] and game and GAME_INKS or nil
	s:SetSize(def[1], def[2])
	def[3](s)
end

-- ---------------------------------------------------------------------------------------------
-- A card
-- ---------------------------------------------------------------------------------------------

-- A part's alpha, over 0.2 seconds when soft and the player has motion on, else at once.
local function Alpha(f, to, soft)
	if soft and f.goal == to then return end
	f.goal = to
	local API = ns.API
	if soft and API.Fade and not (API.MotionOn and API.MotionOn() == false) then
		f.fading = true
		API.Fade(f, to, "NORMAL")
		return
	end
	-- (In no time: what is left of a fade ends with it.)
	if f.fading then API.Fade(f, to, 0) end
	f.fading = nil
	f:SetAlpha(to)
end

-- A card as it stands: picked, dimmed or off, and the mouse on it.
local function Dress(card, soft)
	local colors, picked, off = card.colors, card.picked == true, card.mode == "off"
	local over = card.over and not picked and not off
	local edge, thick = nil, 1
	if picked then
		edge, thick = "pop", 2
	elseif over then
		edge = colors and "LABEL" or "TEXT"
	end
	for i, tex in ipairs(card.edges) do
		if i < 3 then tex:SetHeight(thick) else tex:SetWidth(thick) end
		if edge then
			Paint(tex, edge)
		elseif colors then
			Paint(tex, colors.cardEdge, colors.cardEdge[4])
		end
		-- (Without Daylight UI's colors the quiet edge is the shell's own, under these.)
		tex:SetShown(edge ~= nil or colors ~= nil)
	end
	card.wash:SetShown(picked and not colors)
	card.tick:SetShown(picked)
	local quiet = off and "OFF" or colors and "LABEL" or "TEXT"
	Ink(card.name, off and "OFF" or "TITLE")
	Ink(card.tag, quiet)
	Ink(card.line, quiet)
	local dim = card.mode == "dim" and not over
	Alpha(card.picture, off and 0.35 or dim and 0.5 or 1, soft)
	Alpha(card.words, dim and 0.8 or 1, soft)
end

local function Enter(card)
	card.over = true
	Dress(card)
end
local function Leave(card)
	card.over = nil
	Dress(card)
end

local function Still(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:EnableMouse(false)
	return f
end

local SIDES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }

-- Its parts: ground, wash (the accent over it), edges; picture (it clips) with grounds and sample; words (the frame every text
-- of it is on) with name, line, tag ("Current") and tick. Only the card itself takes the mouse.
local function MakeCard(root, onPick)
	local API = ns.API
	local card = CreateFrame("Button", nil, root)
	card:RegisterForClicks("LeftButtonUp")
	card.ground = card:CreateTexture(nil, "BACKGROUND")
	card.ground:SetAllPoints(card)
	card.wash = card:CreateTexture(nil, "ARTWORK", nil, -8)
	card.wash:SetAllPoints(card)
	Paint(card.wash, "pop", 0.12)
	card.edges = {}
	for i, side in ipairs(SIDES) do
		local tex = card:CreateTexture(nil, "OVERLAY")
		tex:SetPoint(side[1], card, side[1], 0, 0)
		tex:SetPoint(side[2], card, side[2], 0, 0)
		card.edges[i] = tex
	end

	card.picture = Still(card)
	card.picture:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -PAD)
	card.picture:SetClipsChildren(true)
	card.grounds = {}
	for i = 1, #WORLD do card.grounds[i] = card.picture:CreateTexture(nil, "BACKGROUND") end
	card.sample = Still(card.picture)
	card.sample:SetPoint("TOP", card.picture, "TOP", 0, 0)
	card.sample.parts = {}

	card.words = Still(card)
	card.name = API.Text(card.words, "body")
	card.name:SetPoint("TOPLEFT", card.words, "TOPLEFT", 0, -1)
	card.name:SetWordWrap(true)
	card.line = API.Text(card.words, "small")
	card.line:SetWordWrap(true)
	card.tag = API.Text(card.words, "small")
	card.tick = card.words:CreateTexture(nil, "ARTWORK")
	card.tick:SetAtlas(CHECK)
	card.tick:SetSize(TICK, TICK)
	card.tick:SetPoint("TOPRIGHT", card.words, "TOPRIGHT", 0, 0)

	card:SetScript("OnEnter", Enter)
	card:SetScript("OnLeave", Leave)
	card:SetScript("OnHide", Leave)
	card:SetScript("OnClick", function(self)
		if onPick and self:IsEnabled() then onPick(self.key) end
	end)
	return card
end

-- A card's words in their places, "Current" with them or not. Answers how tall they are.
local function Words(card, tagged)
	local room = card.wide - TICK - SPACE              -- the name's: the tick's place stays free
	local beside = room - card.tagWide - SPACE
	-- (A word of the name with no room beside "Current": that goes under the name, which keeps all of its own.)
	local under = tagged and card.longest > beside
	card.name:SetWidth(max(1, tagged and not under and beside or room))
	local high = max(NAME, 1 + ceil(card.name:GetStringHeight() or 0))      -- (the name is 1 down)
	card.tag:ClearAllPoints()
	if under then
		card.tag:SetPoint("TOPLEFT", card.words, "TOPLEFT", 0, -high)
		high = high + NAME
	else
		card.tag:SetPoint("TOPRIGHT", card.words, "TOPRIGHT", -(TICK + SPACE), -2)
	end
	card.tag:SetShown(tagged)
	card.line:ClearAllPoints()
	card.line:SetPoint("TOPLEFT", card.words, "TOPLEFT", 0, -(high + 2))
	high = high + 2 + ceil(card.line:GetStringHeight() or 0)
	card.words:SetSize(max(1, card.wide), high)
	return high
end

-- A card made into an entry's, w wide, its picture drawn. Answers the height it needs, room for "Current" counted whether it has
-- it or not: the page is given the height once, and the mark may come later.
local function Fit(card, entry, w, colors)
	local def = SAMPLES[entry.sample]
	card.key, card.wide, card.colors, card.mode = entry.key, w - 2 * PAD, colors, nil
	Draw(card, def)
	local name = entry.name or ""
	card.longest = 0
	for word in name:gmatch("%S+") do
		card.name:SetText(word)
		card.longest = max(card.longest, ceil(card.name:GetUnboundedStringWidth() or 0))
	end
	card.name:SetText(name)
	card.tag:SetText(L["Current"])
	card.tagWide = ceil(card.tag:GetUnboundedStringWidth() or 0)
	card.line:SetWidth(max(1, card.wide))
	card.line:SetText(entry.line or "")
	local down = def and PAD + def[2] + SPACE or PAD
	card.words:ClearAllPoints()
	card.words:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -down)
	return down + Words(card, true) + PAD
end

-- Its ground, once it has its size and level: Daylight UI's color, else the look's shell. (That is fitted to the size, and its
-- layer put under the level: said again each time.)
local function Ground(card)
	local colors = card.colors
	card.ground:SetShown(colors ~= nil)
	if colors then return Paint(card.ground, colors.card, colors.card[4]) end
	Host("Skin", card, SHELL)
	if card.inset == nil then
		-- (Blizzard Style's inset; it shows itself only in that look.)
		card.inset = Host("Inset", card) or false
		if card.inset then card.inset:SetAllPoints(card) end
	end
end

-- What grid.Set says about one card. One that stands so already is left alone: no fade begins again.
local function State(card, picked, current, state)
	local on = state ~= "off" and picked ~= nil and picked[card.key] == true
	local tagged = current ~= nil and current[card.key] == true
	local mode = state == "off" and "off" or state == "picked" and not on and "dim" or "plain"
	if card.mode == mode and card.picked == on and card.tagged == tagged then return end
	-- (Only dimming and coming back is soft: not the first state on a page, and nothing to do with "off".)
	local soft = card.mode ~= nil and card.mode ~= "off" and mode ~= "off"
	if card.mode == nil or card.tagged ~= tagged then Words(card, tagged) end
	card.mode, card.picked, card.tagged = mode, on, tagged
	card:SetEnabled(mode ~= "off")
	card:EnableMouse(mode ~= "off")
	if mode == "off" then card.over = nil end
	Dress(card, soft)
end

-- ---------------------------------------------------------------------------------------------
-- The grid
-- ---------------------------------------------------------------------------------------------

-- Everything over the page it is on, each frame by its own number: what a new parent hands down isn't counted on. The level
-- under a card stays free, for the layer Host.Skin puts there.
local function Raise(f, strata, level)
	if f:GetFrameStrata() ~= strata then f:SetFrameStrata(strata) end
	if f:GetFrameLevel() ~= level then f:SetFrameLevel(level) end
end
local function Levels(root, parent, cards)
	local strata, at = parent:GetFrameStrata(), parent:GetFrameLevel() or 0
	Raise(root, strata, at + 1)
	for _, card in ipairs(cards) do
		Raise(card, strata, at + 3)
		Raise(card.picture, strata, at + 4)
		Raise(card.sample, strata, at + 5)
		Raise(card.words, strata, at + 4)
	end
end

function Cards.Grid(onPick)
	local grid = {}
	local root = Still(nil)
	root:Hide()
	local cards, heads, shown = {}, {}, 0      -- all there are; how many of the cards are in use
	local last                                 -- what Fill was given, nil while nothing is drawn
	local picked, current, state               -- what Set was given
	local stale = false                        -- the look changed while the cards were out of sight
	local filling = false                      -- in Fill: its own root:Show() draws nothing again
	local nameless, asked = {}, {}             -- items drawn in English; items asked for since the picker was opened
	local Again

	-- Whether the game has one of those names by now.
	local function Named()
		for item in pairs(nameless) do
			if GameName(item) then return true end
		end
		return false
	end
	-- Asks for each name that is missing and wasn't asked for. Whether an answer is still to come.
	local function Ask(arrived)
		local Items, waits = ns.Items, false
		if not Items then return false end
		for item in pairs(nameless) do
			if not asked[item] and not GameName(item) then
				asked[item] = true
				Items.Want(item, grid, arrived)
			end
			-- (Want's own answer doesn't tell a wait from an item the game says doesn't exist.)
			if Items.Waiting(item, grid) then waits = true end
		end
		return waits
	end
	-- An answer, good or not: after the last of them the cards are drawn again, if it brought a name.
	local function Arrived()
		if filling or not last or not root:IsVisible() then return end
		if not Ask(Arrived) and Named() then Again() end
	end
	-- Out of sight: no waits. What had no answer yet counts as not asked for.
	local function Rest()
		if next(asked) == nil then return end
		local waits = false
		for item in pairs(asked) do
			if ns.Items.Waiting(item, grid) then asked[item], waits = nil, true end
		end
		if waits then ns.Items.Drop(grid) end
	end

	function grid.Fill(parent, list, width, columns)
		-- (Opened anew, not only drawn again: what failed may be asked for once more.)
		if root:GetParent() ~= parent or not root:IsVisible() then
			Rest()
			asked = {}
		end
		stale, last, shown, nameless = false, nil, 0, {}
		if not (parent and ns.API) then
			root:Hide()
			return 0
		end
		last = { parent, list, width, columns }
		filling, missing = true, nameless
		if root:GetParent() ~= parent then root:SetParent(parent) end
		root:ClearAllPoints()
		root:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
		local colors = Surfaces()
		-- (As many to a row as have their least width, down to one.)
		local each = max(1, min(columns, floor((width + GAP) / ((columns > 2 and LEAST_OF_3 or LEAST) + GAP))))
		local w = floor((width - (each - 1) * GAP) / each)
		local y, gap, row, n = 0, 0, {}, 0

		-- The cards of a row side by side, all as tall as the tallest of them.
		local function Place()
			if #row == 0 then return end
			local tall = 0
			for _, card in ipairs(row) do tall = max(tall, card.tall) end
			for i, card in ipairs(row) do
				card:ClearAllPoints()
				card:SetPoint("TOPLEFT", root, "TOPLEFT", (i - 1) * (w + GAP), -(y + gap))
				card:SetSize(w, tall)
				card:Show()
			end
			y, gap, row = y + gap + tall, GAP, {}
		end

		for _, entry in ipairs(list) do
			if entry.head then
				Place()
				n = n + 1
				local head = heads[n] or ns.API.Text(root, "head")
				heads[n] = head
				head:ClearAllPoints()
				head:SetPoint("LEFT", root, "TOPLEFT", 0, -(y + gap + HEAD / 2))
				head:SetText(entry.head)
				Ink(head, "TITLE")
				head:Show()
				y, gap = y + gap + HEAD + HEAD_GAP, 0
			else
				shown = shown + 1
				local card = cards[shown] or MakeCard(root, onPick)
				cards[shown] = card
				card.tall = Fit(card, entry, w, colors)
				row[#row + 1] = card
				if #row == each then Place() end
			end
		end
		Place()
		for i = n + 1, #heads do heads[i]:Hide() end
		for i = shown + 1, #cards do cards[i]:Hide() end
		root:SetSize(width, max(1, y))
		root:Show()
		Levels(root, parent, cards)
		for i = 1, shown do
			Ground(cards[i])
			State(cards[i])
			-- (What Set says next is this page's first state: it comes at once.)
			cards[i].mode = nil
		end
		filling = false
		if not root:IsVisible() then
			Rest()
		elseif next(nameless) ~= nil then
			Ask(Arrived)
		end
		return y
	end

	function grid.Set(p, c, how)
		picked, current, state = p, c, how
		if not last then return end
		-- (Daylight UI gives a page its place after it was built.)
		Levels(root, last[1], cards)
		for i = 1, shown do State(cards[i], p, c, how) end
	end

	function grid.Button(key)
		for i = 1, shown do
			if cards[i].key == key then return cards[i] end
		end
		return nil
	end

	-- Another look, another font or the names that came: drawn once more, now or as it comes back into sight.
	function Again()
		local parent, high = last[1], grid.Fill(unpack(last, 1, 4))
		grid.Set(picked, current, state)
		if grown[parent] then grown[parent](high) end
	end
	root:SetScript("OnShow", function()
		if filling or not last then return end
		if stale or Named() then
			Again()
		elseif next(nameless) ~= nil then
			Ask(Arrived)
		end
	end)
	root:SetScript("OnHide", Rest)
	looks[#looks + 1] = function()
		stale = true
		if last and root:IsVisible() then Again() end
	end
	return grid
end

-- (After Host has painted what has a role, and its shells: Host.lua's Restyle.)
Host("OnStyle", function()
	for _, fn in ipairs(looks) do fn() end
end)

-- ---------------------------------------------------------------------------------------------
-- Our own window, built as Guide.lua's note is
-- ---------------------------------------------------------------------------------------------

local function Label(b, text, least)
	b.text:SetText(text)
	b:SetWidth(max(least, ceil(b.text:GetUnboundedStringWidth() or 0) + 28))
end

function Cards.Window(on)
	local API, Pad = ns.API, ns.Pad
	if not API then return nil end
	local win = CreateFrame("Frame", nil, UIParent)
	win:SetFrameStrata("DIALOG")
	win:SetIgnoreParentAlpha(true)
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetSize(PAGE_W + 32, PAGE_H + 122)
	win:SetPoint("CENTER", 0, -10)
	win:EnableMouse(true)
	win:Hide()
	API.Skin(win, { window = true })

	win.title = API.Text(win, "title", "LEFT")
	win.title:SetPoint("TOPLEFT", 16, -12)
	win.title:SetWidth(PAGE_W + 32 - 16 - 44)
	Ink(win.title, "TITLE")
	win.desc = API.Text(win, "body", "LEFT")
	win.desc:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -6)
	win.desc:SetWidth(PAGE_W)
	win.desc:SetWordWrap(true)
	Ink(win.desc, "TEXT")
	win.page = CreateFrame("Frame", nil, win)
	win.page:SetPoint("TOPLEFT", 16, -72)
	win.page:SetSize(PAGE_W, PAGE_H)
	win.rule = win:CreateTexture(nil, "ARTWORK")
	win.rule:SetPoint("BOTTOMLEFT", 16, 44)
	win.rule:SetSize(PAGE_W, 1)
	Paint(win.rule, "LABEL", 0.25)

	-- (on.close is told nothing of what closed it: the X hands its button on.)
	local function Close() on.close() end
	win.close = API.Close(win, Close)
	win.close:SetPoint("TOPRIGHT", -10, -10)
	win.main = API.Button(win, L["Next"], 24)
	win.main:SetPoint("BOTTOMRIGHT", -16, 12)
	win.main:SetScript("OnClick", function() on.next() end)
	Label(win.main, L["Next"], 110)
	if API.MainButton then pcall(API.MainButton, win.main, true) end
	win.back = API.Button(win, L["Back"], 24)
	win.back:SetPoint("RIGHT", win.main, "LEFT", -8, 0)
	win.back:SetScript("OnClick", function() on.back() end)
	Label(win.back, L["Back"], 90)

	local aim
	win.padFirst = function() return aim and aim:IsVisible() and aim or win.main end
	Host("Chrome", win, { title = L["Pick a Look"], close = win.close })
	Host("Window", win, { rise = 6, close = Close })
	Host("Scaled", win, { own = 1 })
	-- (Not followed by Host.Window, an older Daylight UI's kit: followed here. Never twice.)
	if Pad and Pad.Follow then Pad.Follow(win, Close) end

	-- As high as its page, never lower than English needs: the buttons stay where they are from page to page.
	local function Tall(high)
		high = max(PAGE_H, high or 0)
		win.page:SetHeight(high)
		win:SetHeight(high + 122)
		API.Skin(win, { window = true })
	end
	grown[win.page] = Tall

	function win.SetPage(p)
		aim = p.aim
		win.title:SetText(p.title or "")
		win.desc:SetText(p.desc or "")
		win.back:SetShown(p.back ~= false)
		Label(win.main, p.last and L["Finish"] or L["Next"], 110)
		Tall(p.height)
		if win:IsShown() and Pad and Pad.Settle then Pad.Settle(win.padFirst()) end
	end
	return win
end
