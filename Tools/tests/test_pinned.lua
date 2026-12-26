-- The pinned queue list (Modules/PinnedList.lua), from CLAUDE_TEAM/PINNED_LIST_PLAN.md, part "Now", written before the code.
--   P1  View(): what is in which tab, by hand       P2  the three looks, with and without Daylight UI
--   P3  what is saved, and login                    P4  Refresh: when it draws
--   P5  a fight, the lock, a drag, close            P6  empty tabs and an empty queue
--   P7  the ways in: the button, /recipes list, the options; what Core.lua tells the list; the .toc
--   P8  where it opens and what it stands in front of (.dds/state.json, ruling of 2026-12-22)
--   P9  dragged by plain SetPoint under the cursor, never by the game's StartMoving; nothing of it hangs on Recipes
-- Real: Calc.lua's price math, Prices, Shop, Queue, Doc, Pages, the Card Look pages, Core.lua (P7). The test's own: recipes,
-- bags, prices, what can be gathered, Store's two slots, Host and the widgets. A row is found by the item its tooltip shows, a
-- button by its words or its tooltip, never by a name inside the module. In this mock a price reads as plain copper: "200c".
-- Not here: how any of it looks, the resize corner, the game's own clamp to the screen, a real press through the list.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
do
	local chunks = {}
	function PG.Load(ns, file)
		chunks[file] = chunks[file] or assert(loadfile(ADDON_ROOT .. "/" .. file))
		chunks[file]("DaylightRecipes", ns)
	end
end

-- ---- what mocks.lua hasn't -------------------------------------------------------------------------------------
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local FIGHT, UNCACHED = false, {}
function InCombatLockdown() return FIGHT end
function IsShiftKeyDown() return false end
function IsModifiedClick() return false end
-- (The mouse: where it is, in screen pixels from the bottom left, and whether its left button is down. A drag moves it.)
local CURSOR, DOWN = { 0, 0 }, false
function GetCursorPosition() return CURSOR[1], CURSOR[2] end
function IsMouseButtonDown() return DOWN end
function IsLoggedIn() return false end
InputUtil = { GetCursorPosition = function() return 0, 0 end }
C_Item.IsItemDataCachedByID = function(id) return not UNCACHED[id] end
C_Item.GetItemInfo = function(id) if not UNCACHED[id] then return "Item " .. id end end
C_Item.RequestLoadItemDataByID = function() end

-- The tooltip: whose it is and its lines.
local TIP = { lines = {} }
GameTooltip = setmetatable(TIP, { __index = function() return function() end end })
function TIP:SetOwner(o) self.owner, self.lines = o, {} end
function TIP:IsOwned(o) return rawget(self, "owner") == o end
function TIP:Hide() self.owner = nil end
function TIP:SetText(text) self.lines = { PG.Plain(text) } end
function TIP:AddLine(text) self.lines[#self.lines + 1] = PG.Plain(text) end
function TIP:AddDoubleLine(a, b) self.lines[#self.lines + 1] = PG.Plain(a) .. " " .. PG.Plain(b) end
function TIP:SetItemByID(id) self.lines = { "Item " .. id } end

-- Widget methods mocks.lua answers with nothing. A point set again replaces the one of its name.
local OWN = {}
function OWN.GetUnboundedStringWidth(self) return 6 * #PG.Plain(rawget(self, "textValue")) end
function OWN.SetPoint(self, point, rel, relPoint, x, y)
	if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
	local points = rawget(self, "points") or {}
	rawset(self, "points", points)
	local at = #points + 1
	for i, p in ipairs(points) do if p[1] == point then at = i end end
	points[at] = { point, rel, relPoint, x, y }
end
function OWN.GetPoint(self, i)
	local p = (rawget(self, "points") or {})[i or 1]
	if p then return p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0 end
end
function OWN.GetNumPoints(self) return #(rawget(self, "points") or {}) end
function OWN.GetRect(self) return self:GetLeft(), self:GetBottom(), self.w, self.h end
function OWN.GetCenter(self) return self:GetLeft() + self.w / 2, self:GetBottom() + self.h / 2 end
-- (A frame given to the game's own drag is gone for good, whatever is done to it afterward: no anchor, no place, not drawn. No
-- file of the client says so: it is what Daylight UI's author reports, DaylightUI/Movers.lua:960-964, taken as the worst case.)
function OWN.StartMoving(self)
	rawset(self, "lost", true)
	rawset(self, "points", {})
	rawset(self, "shown", false)
	for _, name in ipairs({ "SetPoint", "Show", "SetShown", "GetLeft", "GetRight", "GetTop", "GetBottom" }) do rawset(self, name, function() end) end
end
-- (mocks.lua leaves an event heard once taken off.)
function OWN.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
-- (P8: how often it was raised, whether it was on show then, and with RAISE_TO the level the game's raise ends at.)
local RAISE_TO
function OWN.Raise(self)
	rawset(self, "raised", (rawget(self, "raised") or 0) + 1)
	rawset(self, "raisedShown", self:IsShown())
	if RAISE_TO then self:SetFrameLevel(RAISE_TO) end
end
function OWN.SetToplevel(self, on) rawset(self, "toplevel", on) end
function OWN.SetClampedToScreen(self, on) rawset(self, "clamped", on) end
function OWN.GetClampRectInsets(self)
	local i = rawget(self, "insets") or { 0, 0, 0, 0 }
	return i[1], i[2], i[3], i[4]
end
function OWN.SetScale(self, s) rawset(self, "scale", s) end
function OWN.GetScale(self) return rawget(self, "scale") or 1 end
function OWN.SetFont(self, _, px) rawset(self, "px", px) end
function OWN.SetFontHeight(self, px) rawset(self, "px", px) end
function OWN.SetTextHeight(self, px) rawset(self, "px", px) end
function OWN.SetTextColor(self, r, g, b) rawset(self, "ink", ("%.2f %.2f %.2f"):format(r or 1, g or 1, b or 1)) end
function OWN.SetFontObject(self, font) rawset(self, "font", tostring(type(font) == "table" and rawget(font, "gname") or font)) end
function OWN.CreateFontString(self, _, _, font)
	local fs = NewObj("FontString", nil, self)
	rawset(fs, "font", font)
	return fs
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
	rawset(UIParent, "left", 0)
	rawset(UIParent, "bottom", 0)
	local Plain = CreateFrame
	function CreateFrame(kind, name, parent, template)
		local f = Plain(kind, name, parent)
		rawset(f, "template", template)
		return f
	end
end

local function Nothing() end
local LOG = {}          -- what a press reached: the window, a craft, a menu
local function Logs(name, answer)
	return function(...)
		LOG[#LOG + 1] = name .. " " .. tostring((...))
		return answer
	end
end
local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end

-- ---- a world ---------------------------------------------------------------------------------------------------
-- 10 shirts (Tailoring) and 5 flasks (Alchemy). By hand:
--   cloth   30 needed, 4 in the bags and 6 in the bank: 20 to gather
--   herb    10 needed, 10 in the bags; can be gathered
--   thread  20, a vendor's at 10: 200
--   vials   20: 5 at the vendor's 4 (his whole stock), 15 on the Auction House at 9: 20 and 135
--   salt    10 needed, 10 in the bags; a vendor's
--   hide    20, the Auction House's at 30: 600
--   gems    5, no price anywhere
--   dust    10, its listings read: none for sale
--   horn    10 needed, 10 in the bags; the Auction House's
local THREAD, CLOTH, VIAL, GEM, SALT, DUST, HIDE, HERB, HORN = 2320, 2589, 3371, 7777, 4289, 11083, 4461, 2447, 5635
local ITEMS = { THREAD, CLOTH, VIAL, GEM, SALT, DUST, HIDE, HERB, HORN }
local SHIRT, FLASK = 990001, 990002
local TAILORING, ALCHEMY = 197, 171
local MATS = { [SHIRT] = { { THREAD, 2 }, { CLOTH, 3 }, { VIAL, 1 }, { SALT, 1 }, { HORN, 1 } },
	[FLASK] = { { VIAL, 2 }, { GEM, 1 }, { DUST, 2 }, { HIDE, 4 }, { HERB, 2 } } }
local LOOKS, TABS = { "full", "slim", "grid" }, { "farm", "vendor", "ah" }
local TITLE = { farm = "Farm", vendor = "Vendor", ah = "AH" }

-- o: look, blizzard (no Daylight UI, the Blizzard look), cards (Card Look on), pinned and account (what is saved: this
-- character's and the account's table), char (false: not known yet), empty (nothing queued), gather (false: off), setup(w).
local function World(o)
	o = o or {}
	T.run(5)            -- (what an earlier world still waits for)
	ALL, EVENTS, UNCACHED, FIGHT, LOG = { UIParent }, {}, {}, false, {}
	RAISE_TO = nil
	TIP.lines, TIP.owner = {}, nil
	local ns = {}
	GAME.settings = { useAH = true, window = "recipes", newLayout = o.cards == true, cardLook = o.cards == true, cardStyle = "standard",
		routeGather = o.gather ~= false, pinnedLook = o.look or "slim" }
	GAME.bags, GAME.reagents, GAME.on = {}, nil, {}
	Bootstrap(ns)
	local w = { ns = ns, mine = {}, ctx = { pick = Logs("pick"), pickMissing = Logs("missing"), make = true }, memory = { from = "queue" }, reads = 0,
		have = { [CLOTH] = { 4, 6 }, [HERB] = { 10, 0 }, [SALT] = { 10, 0 }, [HORN] = { 10, 0 } },
		gather = { [CLOTH] = true, [HERB] = true }, steps = { [DUST] = { at = GAME.clock, list = {} } } }

	-- Daylight UI's pieces, or the stand-ins'.
	local A = ns.API
	A.Text = function(parent, size)
		local fs = NewObj("FontString", nil, parent)
		rawset(fs, "size", size or "body")
		return fs
	end
	A.Close = function(parent, onClick)
		local b = NewObj("Button", nil, parent)
		b.scripts.OnClick = onClick
		rawset(b, "closes", true)
		return b
	end
	A.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	A.Menu, A.Font, A.Fade, A.Speed = Logs("menu"), function() return "font" end, Nothing, { FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 }
	for _, name in ipairs({ "Into", "Skip", "Popup", "Front", "KeepOff", "Remember", "Edge", "Stick", "Hints" }) do ns.Pad[name] = Nothing end
	ns.Pad.Scroller = function() return { Sync = Nothing } end
	ns.SecureOver = { Arm = function(b, fn) rawset(b, "armed", fn) end, Hide = Nothing, HideIn = Nothing, Place = Nothing }
	-- (Host.lua: each answers false or nothing with Daylight UI. Window takes Escape, Spot saves per profile: not for this list.)
	local H, bz = ns.Host, o.blizzard == true
	ns.standalone = bz or nil
	local function Drawn() return bz end
	H.Blizzard, H.Chrome, H.Dress, H.Tab, H.Atlas, H.ScrollArt = Drawn, Drawn, Drawn, Drawn, Drawn, Drawn
	H.Look = function() return bz and "game" or nil end
	H.Inset = function(parent) return bz and CreateFrame("Frame", nil, parent) or nil end
	H.Outset = function() return 0, 0, 0, 0 end
	H.Hex = function() return "|cffffffff" end
	H.Scale = function(own) return tonumber(own) or 1 end
	for _, name in ipairs({ "Retitle", "Looked", "Scaled", "Rescale", "Grip", "Sound", "Moved", "PlaceTip" }) do H[name] = Nothing end
	H.Window = function() w.hostWindow = true end
	H.Spot = function() w.hostSpot = true return {} end
	H.Fighting = function() return FIGHT end
	H.AfterFight = function(fn) if not FIGHT then fn() return true end return false end

	LoadGloweyLib(ns)
	for _, file in ipairs({ "Locales/Locales.lua", "Calc.lua", "Prices.lua", "Shop.lua" }) do PG.Load(ns, file) end
	AfterLoad(ns)
	-- (Every handler of an event, in order.)
	local heard = {}
	ns.me = { On = function(event, fn)
		heard[event] = heard[event] or {}
		table.insert(heard[event], fn)
	end }
	function w.Tell(event, ...) for _, fn in ipairs(heard[event] or {}) do fn(...) end end
	ns.Set = function(key, value)
		GAME.settings[key] = value
		w.Tell("SettingChanged", "DaylightRecipes", key, value)
		return true
	end
	-- (The window is shut: no profession is open, unless a case opens one.)
	ns.state = { mode = nil, line = nil, skill = 100, max = 300, linked = false }
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	ns.Tips = { LineName = function(line) return line == TAILORING and "Tailoring" or "Alchemy" end }
	ns.Recipes = { [SHIRT] = { TAILORING }, [FLASK] = { ALCHEMY } }
	ns.Win, ns.WinList, ns.CostItems, ns.Ask = {}, { DetailPage = Nothing }, {}, Nothing
	ns.Window = { Shown = function() return false end, SetTab = Logs("tab"), OpenProfession = Logs("open"), Toggle = Logs("window"),
		OpenAttrs = function(line) return { type = "spell", spell = line } end, Render = Nothing }
	local Calc = ns.Calc
	Calc.Materials = function(spell) return MATS[spell] or {} end
	Calc.Output = Nothing
	Calc.VendorStock = function(id) return id == VIAL and 5 or nil end
	Calc.ItemInfo = function(id) if not UNCACHED[id] then return "Item " .. id end end
	ns.Can = { Gather = function(id) if w.gather[id] then return { ok = true, how = "gather" } end end,
		Stock = function(id) return id == VIAL and 5 or nil end }
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function(_, n) return n end, Make = Logs("make") }
	ns.Where = { Npc = Nothing, Go = Logs("go"), KnownSet = function() return {} end }

	-- What is saved.
	w.db = GAME.db
	w.db.pinned = Copy(o.account)
	w.char = { prof = {}, known = {}, removed = {}, queue = {}, pinned = Copy(o.pinned) }
	w.known = o.char ~= false
	local S = ns.Store
	S.Char = function() return w.known and w.char or nil end
	S.Count = function(id)
		local h = w.have[id] or {}
		local bags, bank = h[1] or 0, h[2] or 0
		return { bags = bags, bank = bank, mail = 0, mine = bags + bank, alts = {}, altTotal = 0 }
	end
	-- (Store.lua's own: a table made where there is none, or something else.)
	S.Slot = function(key, account)
		local owner = account and w.db or S.Char()
		if not owner then return nil end
		if type(owner[key]) ~= "table" then owner[key] = {} end
		return owner[key]
	end
	local P = ns.Prices
	P.Mogul, P.Checking, P.LastScan, P.CanCheck = function() return false end, Nothing, Nothing, function() return false end
	P.ScanState, P.Scan = function() return "ready", "Scan Auction House Prices" end, Logs("scan")
	P.Steps = function(id) return w.steps[id] end
	w.book = { items = {} }
	w.db.prices["Realm-A"] = w.book
	for id, price in pairs({ [HIDE] = 30, [VIAL] = 9, [HORN] = 7 }) do w.book.items[id] = { p = price, t = GAME.clock, q = 50 } end
	GAME.vendorPrice = { [THREAD] = 10, [VIAL] = 4, [SALT] = 3 }

	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "RouteGuide.lua")
	PG.Route(ns, {})
	for _, file in ipairs({ "Queue.lua", "WindowPreview.lua", "Pages.lua", "RoutePage.lua", "Modules/Cards.lua", "Modules/LookViews.lua",
		"Modules/LookMaterials.lua", "Modules/LookBook.lua" }) do PG.Load(ns, file) end
	ns.Look = { WIDE = 760, LEFT = 400, RIGHT = 360, Memory = function() return w.memory end }
	-- (Each draw of the list reads its materials here: counted. w.asLine: one profession's part in place of the whole, P1.7.)
	local Materials = ns.LookViews.Materials
	ns.LookViews.Materials = function(line, ...)
		w.reads = w.reads + 1
		return Materials(w.asLine or line, ...)
	end
	if not o.empty then
		table.insert(w.char.queue, { spell = SHIRT, count = 10, line = TAILORING })
		table.insert(w.char.queue, { spell = FLASK, count = 5, line = ALCHEMY })
	end
	Calc.Forget()
	if o.setup then o.setup(w) end
	w.from = #ALL
	PG.Load(ns, "Modules/PinnedList.lua")
	w.PL = ns.PinnedList
	T.eq(type(w.PL), "table", "(ns.PinnedList is there)")
	-- (Core.lua's: P7 has the real one.)
	ns.ItemArrived = function(id) if ns.PinnedList then ns.PinnedList.ItemArrived(id) end end

	function w.Login()
		w.Tell("Login")
		Fire("PLAYER_LOGIN")
		Fire("PLAYER_ENTERING_WORLD", true, false)
		T.run(3)
	end
	function w.Look(look)
		ns.Set("pinnedLook", look)
		T.run(1)
	end
	-- Logged in, and the list opened.
	function w.Open()
		w.Login()
		if not w.PL.Shown() then w.PL.Show() end
		T.run(1)
		T.eq(w.PL.Shown(), true, "(the list is open)")
	end
	-- The next session, on what this one saved. other: another character's own table, on the same account.
	function w.Again(more, other)
		local n = Copy(o)
		n.setup, n.pinned, n.account = o.setup, Copy(w.char.pinned), Copy(w.db.pinned)
		if other then n.pinned = Copy(other.pinned) end
		for k, v in pairs(more or {}) do n[k] = v end
		local again = World(n)
		again.Login()
		return again
	end
	return w
end

-- ---- reading the list ------------------------------------------------------------------------------------------
local function Under(o, top)
	while o do
		if o == top then return true end
		o = rawget(o, "parent")
	end
	return false
end
-- The list's frame on the screen; nil: none. Never two.
local function Holder(w)
	local found
	for i = w.from + 1, #ALL do
		local o = ALL[i]
		if o.parent == UIParent and o.shown and not w.mine[o] and (o.kind == "Frame" or o.kind == "Button") then
			T.ok(found == nil, "one frame on the screen, whatever the look")
			found = o
		end
	end
	return found
end
local function Seen(top, test)
	local out = {}
	for _, o in ipairs(ALL) do if Under(o, top) and o:IsVisible() and test(o) then out[#out + 1] = o end end
	return out
end
local function Words(top)
	local out = {}
	for _, fs in ipairs(Seen(top, function(o) return o.kind == "FontString" end)) do
		local text = PG.Plain(rawget(fs, "textValue"))
		if text ~= "" then out[#out + 1] = text end
	end
	return out
end
-- `text` in t as whole words and numbers ("40c" is not in "140c").
local function In(t, text)
	local at = 1
	while true do
		local a, b = t:find(text, at, true)
		if not a then return false end
		local before, after = a > 1 and t:sub(a - 1, a - 1) or "", t:sub(b + 1, b + 1)
		if not (before:find("%w") and text:find("^%w")) and not (after:find("%w") and text:find("%w$")) then return true end
		at = a + 1
	end
end
local function Says(list, text)
	for _, t in ipairs(list) do if In(t, text) then return true end end
	return false
end
local function Tip(o)
	TIP.lines = {}
	if o.scripts.OnEnter then o.scripts.OnEnter(o) end
	local lines = TIP.lines
	if o.scripts.OnLeave then o.scripts.OnLeave(o) end
	TIP.lines = {}
	return lines
end
-- The rows (or slots) on show: item -> { frame, words, tip }, and how many. The mouse on one shows its item.
local function Rows(w)
	local out, n, top = {}, 0, Holder(w)
	if not top then return out, 0 end
	for _, o in ipairs(Seen(top, function(f) return f.scripts.OnEnter ~= nil end)) do
		local tip = Tip(o)
		for _, id in ipairs(ITEMS) do
			if Says(tip, "Item " .. id) then
				local words = Words(o)
				if not out[id] then n = n + 1 end
				if not out[id] or #words > #out[id].words then out[id] = { frame = o, words = words, tip = tip } end
			end
		end
	end
	return out, n
end
local function Press(o)
	GAME.now = GAME.now + 1
	T.ok(type(o.scripts.OnClick) == "function", "(it can be pressed)")
	o.scripts.OnClick(o, "LeftButton")
	T.run(1)
end
local function TabButton(w, key)
	for _, b in ipairs(Seen(Holder(w), function(o) return o.kind == "Button" end)) do
		local said = table.concat(Words(b), " ")
		if said:find("^" .. TITLE[key]) then return b, said end
	end
	error("no tab " .. TITLE[key], 2)
end
local function Tab(w, key) Press((TabButton(w, key))) end
-- A button of the list's head by its words or its tooltip.
local function Head(w, ...)
	for _, b in ipairs(Seen(Holder(w), function(o) return o.kind == "Button" end)) do
		local tip, said = Tip(b), Words(b)
		for i = 1, select("#", ...) do
			local name = select(i, ...)
			if tip[1] == name or said[1] == name or (name == "Close" and rawget(b, "closes")) then return b end
		end
	end
end
local function Place(w)
	local out = {}
	for i, p in ipairs(rawget(Holder(w), "points") or {}) do
		out[i] = ("%s %s %.1f %.1f"):format(tostring(p[1]), tostring(p[3] or p[1]), p[4] or 0, p[5] or 0)
	end
	table.sort(out)
	return table.concat(out, "; ")
end
local function RowIn(v, tab, id)
	local found
	for _, r in ipairs(v.tabs[tab].rows) do
		if r.itemID == id then
			T.ok(found == nil, "item " .. id .. ": one row in " .. tab)
			found = r
		end
	end
	return found
end
local function Ids(v, tab)
	local out = {}
	for i, r in ipairs(v.tabs[tab].rows) do out[i] = r.itemID end
	table.sort(out)
	return table.concat(out, " ")
end
local function List(...)
	local out = { ... }
	table.sort(out)
	return table.concat(out, " ")
end
-- (The whole's copper: LookViews.Materials' total has it in a table.)
local function Copper(v) return type(v) == "table" and v.copper or v end
local function Money(copper) return copper .. "c" end
-- want: { need, held, units, copper (false: none), estimate, done }
local function Is(v, tab, id, want, what)
	local r = RowIn(v, tab, id)
	T.ok(r, what .. ": in " .. tab)
	T.eq(r.need, want[1], what .. ": needed")
	T.eq(r.held, want[2], what .. ": held")
	if want[3] then T.eq(r.units, want[3], what .. ": units to get there") end
	T.eq(r.copper or false, want[4], what .. ": copper")
	T.eq(r.estimate == true, want[5] == true, what .. ": an estimate")
	T.eq(r.done == true, want[6] == true, what .. ": done")
	T.eq(type(r.card), "table", what .. ": its card")
	return r
end

local function Skins(fn)
	for _, blizzard in ipairs({ false, true }) do
		for _, look in ipairs(LOOKS) do fn(look, blizzard, look .. ", " .. (blizzard and "without Daylight UI" or "with Daylight UI")) end
	end
end

-- ---- P1: View() ------------------------------------------------------------------------------------------------
-- FAULT: none's rows left out of AH; a finished one always in AH; the whole price of the vials in both tabs; estimate from
-- the whole's instead of the row's.
T.case("P1.1 which material is in which tab, held, needed, units and copper, by hand", function()
	local w = World()
	w.Login()
	local v = w.PL.View()
	T.eq(type(v), "table", "a view")
	T.eq(Ids(v, "farm"), List(CLOTH, HERB), "Farm")
	T.eq(Ids(v, "vendor"), List(THREAD, VIAL, SALT), "Vendor")
	T.eq(Ids(v, "ah"), List(HIDE, VIAL, GEM, DUST, HORN), "AH")
	Is(v, "farm", CLOTH, { 30, 10, 20, false }, "cloth, gathered: no price")
	Is(v, "farm", HERB, { 10, 10, nil, false, false, true }, "herb, all held")
	Is(v, "vendor", THREAD, { 20, 0, 20, 200 }, "thread")
	Is(v, "vendor", VIAL, { 20, 0, 5, 20 }, "vials, the vendor's 5")
	Is(v, "vendor", SALT, { 10, 10, nil, false, false, true }, "salt, all held")
	Is(v, "ah", VIAL, { 20, 0, 15, 135, true }, "vials, the other 15")
	Is(v, "ah", HIDE, { 20, 0, 20, 600, true }, "hide")
	T.ok(not Is(v, "ah", GEM, { 5, 0, 5, false }, "gems, no price yet").estimate, "no price, no estimate")
	Is(v, "ah", DUST, { 10, 0, 10, false }, "dust, sold out")
	Is(v, "ah", HORN, { 10, 10, nil, false, false, true }, "horn, all held")
	local cloth = RowIn(v, "farm", CLOTH)
	T.eq(cloth.fill, 10, "cloth's bar: 10 of 30")
	T.eq(v.tabs.farm.left, 1, "Farm: 1 still to get")
	T.eq(v.tabs.vendor.left, 2, "Vendor: 2")
	T.eq(v.tabs.ah.left, 4, "AH: 4")
	T.eq(v.tabs.farm.copper or 0, 0, "Farm: no price")
	T.eq(v.tabs.vendor.copper, 220, "Vendor: 200 and 20")
	T.eq(v.tabs.ah.copper, 735, "AH: 600 and 135")
	T.ok(In(v.tabs.ah.label, "Estimate"), "AH's total says Estimate")
	T.ok(not In(v.tabs.vendor.label, "Estimate"), "the vendor's doesn't")
	T.eq(Copper(v.total), 955, "the whole")
	T.eq(v.count, #ITEMS, "materials")
end)

-- FAULT: Materials(ns.state.line, nil, "queue"); or a sum of the list's own.
T.case("P1.2 the Queue tab's numbers on All Professions, whatever profession is open", function()
	local w = World()
	w.Login()
	local ns = w.ns
	local want = {}
	for _, r in ipairs(ns.Pages.QueueMaterials(nil).rows) do want[r.itemID] = r end
	local costs = ns.Pages.QueueMaterials(nil).costs
	for _, open in ipairs({ false, TAILORING, ALCHEMY }) do
		ns.state.mode, ns.state.line = open and "win" or nil, open or nil
		ns.Queue.SetView(open or "all")
		local v, seen = w.PL.View(), 0
		for _, tab in ipairs(TABS) do
			for _, r in ipairs(v.tabs[tab].rows) do
				T.ok(r.held == want[r.itemID].held and r.need == want[r.itemID].need, "item " .. r.itemID .. ": the tab's held and needed")
				seen = seen + 1
			end
		end
		T.eq(seen, #ITEMS + 1, "every material, the vials twice")
		T.eq(v.tabs.vendor.copper, costs.vendorCost, "at vendors")
		T.eq(v.tabs.ah.copper, costs.ahCost, "on the Auction House")
		T.eq(Copper(v.total), costs.cost, "in all")
	end
	-- (And as the tab reads.)
	ns.Queue.SetView("all")
	local PL, d = ns.PinnedList, PG.NewDoc()
	ns.PinnedList = nil
	ns.Pages.Queue(d, w.ctx)
	ns.PinnedList = PL
	local total = d:Find("Known Purchase Estimate")
	T.eq(total and total.right, Money(Copper(PL.View().total)), "the tab's own total row")
end)

-- FAULT: `rest` left out (a material taken off vanishes); its price kept.
T.case("P1.3 taken off the list by the player: in its usual tab, no price, not done", function()
	for _, e in ipairs({ { THREAD, "vendor", 755 }, { HIDE, "ah", 355 }, { CLOTH, "farm", 955 } }) do
		local w = World()
		w.Login()
		T.eq(w.ns.Shop.Remove("queue", e[1]), true, "(taken off)")
		local v, what = w.PL.View(), "item " .. e[1]
		local r = RowIn(v, e[2], e[1])
		T.ok(r, what .. ": still in " .. e[2])
		T.ok(not r.done and not r.copper, what .. ": not done, no price")
		for _, tab in ipairs(TABS) do if tab ~= e[2] then T.ok(not RowIn(v, tab, e[1]), what .. ": not in " .. tab) end end
		T.eq(Copper(v.total), e[3], what .. ": the whole without it")
	end
end)

-- FAULT: two rows of one item in AH, one for what is for sale and one for the rest.
T.case("P1.4 some for sale and some not: one row in AH, the known part an estimate", function()
	local w = World({ setup = function(w) w.steps[DUST] = { at = GAME.clock, list = { { q = 4, p = 50 } } } end })
	w.Login()
	Is(w.PL.View(), "ah", DUST, { 10, 0, 10, 200, true }, "dust, 4 of 10 for sale")
end)

-- FAULT: a finished one by its price alone; or by Can.Gather without the setting.
T.case("P1.5 Gather It Yourself off: nothing in Farm; a finished one without any price is in AH", function()
	local w = World({ gather = false })
	w.Login()
	local v = w.PL.View()
	T.eq(#v.tabs.farm.rows, 0, "Farm: none")
	T.eq(v.tabs.farm.left, 0, "nor any to get")
	Is(v, "ah", CLOTH, { 30, 10, 20, false }, "cloth, no price")
	Is(v, "ah", HERB, { 10, 10, nil, false, false, true }, "herb, held, no price")
end)

-- FAULT: `return { tabs = ... }` where Materials answers nil; an error from Store.Slot's nil.
T.case("P1.6 the character not known yet: nil, and no error in opening it; an empty queue: a view without rows", function()
	local w = World({ char = false })
	T.eq(w.PL.View(), nil, "no view")
	w.Login()
	w.PL.Show()
	T.run(1)
	w.PL.Refresh()
	T.run(1)
	T.noErrors("not known yet")
	w = World({ empty = true })
	w.Login()
	local v = w.PL.View()
	for _, tab in ipairs(TABS) do T.ok(#v.tabs[tab].rows == 0 and v.tabs[tab].left == 0, tab .. ": empty") end
	T.eq(v.count, 0, "no materials")
	T.eq(Copper(v.total) or 0, 0, "no total")
end)

-- (The list always asks for the whole queue, where both numbers are the same. One profession's part has them apart: Tailoring
-- needs 10 vials, 14 are held, Alchemy's flasks keep 10 of those: 4 for the shirts, 6 to get, 5 of them at the vendor.)
-- FAULT: `e.fill = e.held`: a full bar over a material that is still to buy.
T.case("P1.7 another profession keeps some of what is held: the count has them, the bar doesn't", function()
	local w = World({ look = "grid", pinned = { shown = true, tab = "vendor" }, setup = function(w)
		w.have[VIAL] = { 14, 0 }
		w.asLine = TAILORING
	end })
	w.Login()
	local r = RowIn(w.PL.View(), "vendor", VIAL)
	T.ok(r and not r.done, "vials: still to buy")
	T.ok(r.need == 10 and r.held == 10, ("the count: %s / %s"):format(tostring(r.held), tostring(r.need)))
	T.eq(r.units, 5, "5 at the vendor")
	T.eq(r.fill, 4, "the bar: the 4 left for the shirts")
	T.eq(r.card.held, 4, "as its card")
	-- (A slot's bar is 32 wide when full.)
	local at = Rows(w)[VIAL]
	T.ok(at, "its slot")
	T.eq(#Seen(at.frame, function(o) return o.kind == "Texture" and math.abs(o.w - 12.8) < 0.01 end), 1, "a bar of 4 in 10")
	T.ok(Says(at.tip, "10 / 10"), "its tooltip has the count")
end)

-- (The real Store.lua over what the last session saved, and no bag, bank or mail event yet.)
-- FAULT: View() nil, or counts of 0, until the bags are read.
T.case("P1.8 before this session has read what is held: the counts last saved", function()
	local kept = { DaylightRecipesDB, UnitGUID, UnitName, GetRealmName, UnitClass }
	local saved = { named = true, name = "A", realm = "Realm", faction = "A", class = "MAGE", prof = {}, known = {},
		bags = { [CLOTH] = 4, [HERB] = 10 }, bank = { [CLOTH] = 6 }, mail = { [HORN] = 10 } }
	local good, err = pcall(function()
		DaylightRecipesDB = { version = 2, chars = { ["Player-1-0001"] = saved }, account = { bank = { [SALT] = 10 } }, vendors = {}, prices = {},
			books = { prices = {}, vendors = {} }, migrated = {} }
		UnitGUID = function() return "Player-1-0001" end
		UnitName = function() return "A" end
		GetRealmName = function() return "Realm" end
		UnitClass = function() return "Mage", "MAGE" end
		local w = World({ look = "full", pinned = { shown = true, tab = "farm" }, setup = function(w)
			local own = { ok = true, AH = w.ns.AH, Faction = function() return "A" end }
			-- (Its events go to a table of their own: none reaches it.)
			local heard = EVENTS
			EVENTS = {}
			local fine, why = pcall(PG.Load, own, "Store.lua")
			EVENTS = heard
			if not fine then error(why, 0) end
			w.ns.Store.Count = own.Store.Count
		end })
		w.Login()
		T.eq(saved.bagsAt, nil, "(no bag was read)")
		local v = w.PL.View()
		Is(v, "farm", CLOTH, { 30, 10, 20, false }, "cloth, bags and bank")
		Is(v, "farm", HERB, { 10, 10, nil, false, false, true }, "herb, bags")
		Is(v, "vendor", SALT, { 10, 10, nil, false, false, true }, "salt, the account's bank")
		Is(v, "ah", HORN, { 10, 10, nil, false, false, true }, "horn, mail")
		T.ok(Says(Rows(w)[CLOTH].words, "10 / 30"), "and on the list")
	end)
	DaylightRecipesDB, UnitGUID, UnitName, GetRealmName, UnitClass = kept[1], kept[2], kept[3], kept[4], kept[5]
	if not good then error(err, 0) end
end)

-- ---- P2: the looks ---------------------------------------------------------------------------------------------
local LARGE = { "Large", "Huge", "Title" }
-- Every text at most 13.
local function Sizes(w, what)
	for _, fs in ipairs(Seen(Holder(w), function(o) return o.kind == "FontString" and PG.Plain(rawget(o, "textValue")) ~= "" end)) do
		local size, said = rawget(fs, "size"), PG.Plain(rawget(fs, "textValue"))
		local px = rawget(fs, "px") or (type(size) == "number" and size) or w.ns.Doc.SIZES[size] or 0
		local up, scale = fs, 1
		while up do
			scale = scale * (rawget(up, "scale") or 1)
			up = rawget(up, "parent")
		end
		T.ok(px * scale <= 13, ("%s: %s is %s high, at most 13"):format(what, said, tostring(px * scale)))
		for _, word in ipairs(LARGE) do T.ok(not (rawget(fs, "font") or ""):find(word), what .. ": " .. said .. " in " .. tostring(rawget(fs, "font"))) end
	end
end
-- One tab as the player sees it, against View().
local function Shows(w, look, key, what)
	what = what .. ", " .. key
	Tab(w, key)
	local tab = w.PL.View().tabs[key]
	local rows, n = Rows(w)
	T.eq(n, #tab.rows, what .. ": as many rows as materials")
	for _, r in ipairs(tab.rows) do
		local at, item = rows[r.itemID], what .. ", item " .. r.itemID
		T.ok(at, item .. ": on show")
		if look ~= "grid" then
			T.ok(Says(at.words, "Item " .. r.itemID), item .. ": its name")
			T.ok(Says(at.words, r.held .. " / " .. r.need), item .. ": held / needed, " .. r.held .. " / " .. r.need)
		elseif not r.done then
			T.ok(Says(at.words, tostring(r.units)), item .. ": the units left, " .. r.units)
		end
		-- (Its price on the row, or under the mouse.)
		local all = Copy(at.words)
		for _, line in ipairs(at.tip) do all[#all + 1] = line end
		if r.copper then
			T.ok(Says(all, Money(r.copper)), item .. ": its price, " .. Money(r.copper))
			T.eq(Says(all, "Estimate"), r.estimate == true, item .. ": says Estimate for an Auction House price alone")
			if look == "full" then T.ok(Says(at.words, Money(r.copper)), item .. ": on the row itself") end
		elseif not r.done and key == "ah" then
			T.ok(Says(all, "No Price Yet") or Says(all, "Sold Out"), item .. ": why it has no price")
		end
		T.ok(not Says(all, "0c"), item .. ": never a price of 0")
	end
	for _, k in ipairs(TABS) do
		local _, said = TabButton(w, k)
		T.ok(In(said, tostring(w.PL.View().tabs[k].left)), what .. ": the tab " .. said .. " with its count")
	end
	local words = Words(Holder(w))
	if (tab.copper or 0) > 0 then T.ok(Says(words, Money(tab.copper)), what .. ": the tab's total, " .. Money(tab.copper)) end
	if key == "ah" then T.ok(Says(words, "Estimate"), what .. ": an estimate, said") end
	if look == "full" then T.ok(Says(words, Money(Copper(w.PL.View().total))), what .. ": the whole's total") end
	Sizes(w, what)
end

-- FAULT: a look without the held number; the vendor's vials with the Auction House's price; "title" for a heading; a tab
-- without its count.
Skins(function(look, blizzard, what)
	T.case("P2.1 " .. what .. ": every row's numbers, the tabs' counts, no text over 13", function()
		local w = World({ look = look, blizzard = blizzard })
		w.Open()
		for _, key in ipairs(TABS) do Shows(w, look, key, what) end
		T.ok(not w.hostWindow and not w.hostSpot, "neither Host.Window (Escape) nor Host.Spot (a place per profile)")
		T.eq(#UISpecialFrames, 0, "Escape doesn't close it")
		T.noErrors(what)
	end)
end)

-- The owner's words (TEXT_STANDARD.md): "Buy From Vendor", "Buy On AH", "Need n More", each only where the row's count doesn't
-- say how many already. The vials: 5 at the vendor, the other 15 on the Auction House. Tailoring's part alone (as in P1.7), with
-- the vials gathered: 10 needed, 10 held, 6 of them for the flasks.
-- FAULT: `e.need` for `e.own` in WordsOf; the other tab's place; "buy 5"; the phrase on every row.
Skins(function(look, blizzard, what)
	T.case("P2.7 " .. what .. ": a part of a material says where it is bought, or how many are missing", function()
		local function Said(at)
			local all = Copy(at.words)
			for _, line in ipairs(at.tip) do all[#all + 1] = line end
			return all, table.concat(all, " | ")
		end
		local function None(text, item)
			for _, old in ipairs({ "buy ", "need ", "No price yet", "sold out" }) do T.ok(not text:find(old, 1, true), item .. ": no '" .. old .. "' in " .. text) end
		end
		local w = World({ look = look, blizzard = blizzard })
		w.Open()
		for _, o in ipairs({ { "vendor", "Buy From Vendor 5", "Buy On AH" }, { "ah", "Buy On AH 15", "Buy From Vendor" } }) do
			Tab(w, o[1])
			local rows = Rows(w)
			local item = what .. ", vials, " .. o[1]
			T.ok(rows[VIAL], item .. ": on show")
			local all, text = Said(rows[VIAL])
			T.ok(Says(all, o[2]), item .. ": " .. o[2] .. ", not " .. text)
			T.ok(not text:find(o[3], 1, true), item .. ": not the other tab's place")
			if look == "full" then T.ok(Says(rows[VIAL].words, o[2]), item .. ": on the row itself") end
			for id, at in pairs(rows) do
				local _, line = Said(at)
				None(line, what .. ", item " .. id)
				if id ~= VIAL then T.ok(not line:find("Buy ", 1, true), what .. ", item " .. id .. ": all from one place, its count says how many") end
			end
		end
		T.ok(Says((Said(Rows(w)[DUST])), "Sold Out"), what .. ": dust, none for sale")
		T.ok(Says((Said(Rows(w)[GEM])), "No Price Yet"), what .. ": gems")

		w = World({ look = look, blizzard = blizzard, pinned = { shown = true, tab = "farm" }, setup = function(n)
			n.have[VIAL], n.gather[VIAL], n.asLine = { 14, 0 }, true, TAILORING
		end })
		w.Login()
		local at = Rows(w)[VIAL]
		T.ok(at, what .. ": the vials, gathered")
		local all, text = Said(at)
		T.ok(Says(all, "Need 6 More"), what .. ": Need 6 More, not " .. text)
		None(text, what .. ", vials to gather")
		T.noErrors(what)
	end)
end)

-- (The game ends a line at any space, also inside an amount. Measured as everywhere here, 6 a letter, a coin's picture none.)
-- FAULT: `fs:SetText(text)` in Write: at some widths the gold is on one line and the silver on the next.
for _, blizzard in ipairs({ false, true }) do
	T.case("P2.8 the Full List, 240 to 480 wide, " .. (blizzard and "without" or "with") .. " Daylight UI: no amount broken over two lines", function()
		local function Broken(text, room, amount)
			-- (No width of its own: one line, however long.)
			if room <= 0 then return false end
			for part in (PG.Plain(text) .. "\n"):gmatch("(.-)\n") do
				local line
				for word in part:gmatch("[^ ]+") do
					local more = line and line .. " " .. word or word
					if line and 6 * #more > room then
						if line:find(amount, 1, true) then return false end
						line = word
					else
						line = more
					end
				end
				if line and line:find(amount, 1, true) then return false end
			end
			return true
		end
		local COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
		for how, amount in pairs({ letters = "1234g 56s 78c", coins = ("1234%s 56%s 78%s"):format(COIN, COIN, COIN) }) do
			local w = World({ look = "full", blizzard = blizzard, account = { x = 100, y = -100, w = 240, h = 400 }, setup = function(w)
				w.ns.Calc.Money = function() return amount end
			end })
			w.Open()
			local plain, split, broken, rows = PG.Plain(amount), 0, {}, 0
			for _, key in ipairs({ "vendor", "ah" }) do
				Tab(w, key)
				for wide = 240, 480, 5 do
					w.db.pinned.w = wide
					w.PL.SetLook()
					T.run(1)
					T.eq(Holder(w).w, wide, "(as wide as asked)")
					for _, fs in ipairs(Seen(Holder(w), function(o) return o.kind == "FontString" end)) do
						local text = tostring(rawget(fs, "textValue") or "")
						local given = PG.Plain(text):gsub("\n", " ")
						if given:find(plain, 1, true) then
							rows = rows + 1
							if Broken(given, fs.w, plain) then split = split + 1 end
							if Broken(text, fs.w, plain) then broken[#broken + 1] = ("%s at %d: %s"):format(key, wide, PG.Plain(text)) end
						end
					end
				end
			end
			T.ok(rows > 0 and split > 0, ("(%s: %d texts with an amount, %d that would break it as given)"):format(how, rows, split))
			T.eq(broken[1], nil, ("%s: an amount broken, %d times"):format(how, #broken))
			T.noErrors(how)
		end
	end)
end

-- FAULT: the look read once at load; a frame of its own place for each look; the look before left on show.
for _, blizzard in ipairs({ false, true }) do
	T.case("P2.2 another look at once, in the same place, " .. (blizzard and "without" or "with") .. " Daylight UI", function()
		local w = World({ look = "full", blizzard = blizzard, account = nil })
		w.Open()
		Tab(w, "vendor")
		local top, at = Holder(w), Place(w)
		T.ok(at ~= "", "(it has a place)")
		for round = 1, 2 do
			local made = #ALL
			for _, look in ipairs({ "slim", "grid", "full" }) do
				w.Look(look)
				T.eq(w.PL.Shown(), true, look .. ": still open")
				T.ok(Holder(w) == top, look .. ": the same frame")
				T.eq(Place(w), at, look .. ": the same place")
				local _, n = Rows(w)
				T.eq(n, 3, look .. ": still on Vendor, its rows once")
				local names = Says(Words(Holder(w)), "Item " .. THREAD)
				T.eq(names, look ~= "grid", look .. ": names on the rows, none on the icons")
			end
			if round == 2 then T.eq(#ALL, made, "a second round makes no frame") end
		end
		-- (Told directly, as Core.lua may.)
		GAME.settings.pinnedLook = "grid"
		w.PL.SetLook()
		T.run(1)
		T.ok(not Says(Words(Holder(w)), "Item " .. THREAD), "SetLook: the grid")
		-- (Changed while shut: there the next time.)
		w.PL.Hide()
		w.Look("slim")
		T.eq(w.PL.Shown(), false, "a look picked while shut doesn't open it")
		w.PL.Show()
		T.run(1)
		T.ok(Says(Words(Holder(w)), "Item " .. THREAD), "opened: the slim one")
	end)
end

-- FAULT: rows drawn under the tabs while rolled up.
T.case("P2.3 the Slim Tracker rolled up: its tabs, no rows", function()
	local w = World({ look = "slim", pinned = { shown = true, tab = "vendor", rolled = true } })
	w.Login()
	T.eq(w.PL.Shown(), true, "open")
	T.ok(TabButton(w, "farm") and TabButton(w, "ah"), "its tabs")
	local _, n = Rows(w)
	T.eq(n, 0, "no rows")
end)

-- FAULT: the press that only hides the rows (not saved); `rolled` read by the other looks too.
T.case("P2.4 Roll Up and Unroll: pressed, saved for the character, there at the next login", function()
	local w = World({ look = "slim", pinned = { shown = true, tab = "vendor" } })
	w.Login()
	local _, n = Rows(w)
	T.eq(n, 3, "(three rows)")
	local tall = Holder(w).h
	T.eq(Head(w, "Unroll"), nil, "(not rolled up)")
	local b = Head(w, "Roll Up")
	T.ok(b, "a button Roll Up")
	Press(b)
	_, n = Rows(w)
	T.eq(n, 0, "pressed: no rows")
	T.ok(TabButton(w, "farm") and TabButton(w, "vendor") and TabButton(w, "ah"), "its tabs still there")
	T.ok(Holder(w).h < tall, "and shorter")
	T.eq(w.char.pinned.rolled, true, "saved")
	T.eq((w.db.pinned or {}).rolled, nil, "not for the account")
	local next = w.Again()
	_, n = Rows(next)
	T.ok(next.PL.Shown() and n == 0, "the next login: still rolled up")
	next.Look("full")
	_, n = Rows(next)
	T.eq(n, 3, "the Full List has no rolling up: its rows")
	next.Look("slim")
	b = Head(next, "Unroll")
	T.ok(b, "a button Unroll")
	Press(b)
	_, n = Rows(next)
	T.eq(n, 3, "pressed: its rows again")
	T.eq(Holder(next).h, tall, "as tall as before")
	T.ok(not next.char.pinned.rolled, "saved")
	T.noErrors("rolled")
end)

-- FAULT: the age left out; said in the other looks; an old one in the quiet color; Daylight UI's prices called our scan's.
T.case("P2.5 how old the Auction House prices are: the Full List's last line", function()
	local OFF, WARN = "0.60 0.60 0.60", "1.00 0.50 0.25"
	local function Age(look, prices, useAH)
		local w = World({ look = look, blizzard = true, pinned = { shown = true, tab = "ah" }, setup = function(w)
			local P = w.ns.Prices
			P.Daylight = function() return false end
			for k, v in pairs(prices) do P[k] = v end
			GAME.settings.useAH = useAH ~= false
		end })
		w.Login()
		local found = Seen(Holder(w), function(o) return o.kind == "FontString" and PG.Plain(rawget(o, "textValue")):find("Auction House prices", 1, true) ~= nil end)
		T.ok(#found <= 1, look .. ": said once at most")
		if found[1] then return PG.Plain(found[1].textValue), rawget(found[1], "ink") end
	end
	local function Ago(hours) return function() return GAME.clock - hours * 3600 end end
	local text, ink = Age("full", { LastScan = Ago(18) })
	T.eq(text, "Auction House prices from your scan 18 hours ago.", "18 hours")
	T.eq(ink, OFF, "18 hours: in the quiet color")
	text, ink = Age("full", { LastScan = Ago(48) })
	T.eq(text, "Auction House prices from your scan 2 days ago.", "2 days")
	T.eq(ink, WARN, "2 days: in the warning's")
	text, ink = Age("full", { LastScan = Ago(48), Daylight = function() return true end, DaylightAt = Ago(2) })
	T.eq(text, "Auction House prices from Daylight UI, read 2 hours ago.", "Daylight UI's")
	T.eq(ink, OFF, "Daylight UI's, 2 hours: in the quiet color")
	T.eq((Age("full", {})), nil, "never scanned: no line")
	T.eq((Age("full", { LastScan = Ago(18) }, false)), nil, "Auction House prices off: no line")
	for _, look in ipairs({ "slim", "grid" }) do T.eq((Age(look, { LastScan = Ago(18) })), nil, look .. ": no line") end
end)

-- (Where the module put each text: its anchor and its width. A character is 6 wide: "5", "12" and "2c" are narrower than the 20 a
-- text is given at least, "123" and "No Price Yet" are wider. The list's sides, by hand: LEFT and RIGHT.)
-- FAULT: `Wide(f.value, o[2]) + 6` without the least of 20: "5" ends 8 past the padding, "12" and "2c" 2 past it.
Skins(function(look, blizzard, what)
	T.case("P2.6 " .. what .. ": every total under the rows ends at the right padding, beside its label", function()
		local LEFT = (blizzard and { full = 12, slim = 6, grid = 12 } or { full = 8, slim = 6, grid = 10 })[look]
		local RIGHT = ({ full = 10, slim = 8, grid = 10 })[look]
		-- farm: cloth to gather. thread, hide: how many are missing, at 1 each. gems: 10 missing, no price.
		local function Totals(farm, thread, hide, want)
			local w = World({ look = look, blizzard = blizzard, setup = function(w)
				table.remove(w.char.queue, 2)
				w.have = { [CLOTH] = { 200 - farm, 0 }, [THREAD] = { 10 - thread, 0 }, [HIDE] = { 10 - hide, 0 } }
				GAME.vendorPrice[THREAD] = 1
				w.book.items[HIDE].p = 1
				w.ns.Prices.Daylight = function() return false end
				w.ns.Prices.LastScan = function() return GAME.clock - 18 * 3600 end
			end })
			w.Open()
			for _, key in ipairs(TABS) do
				Tab(w, key)
				local at = ("%s, %s to farm, %s"):format(what, farm, key)
				local v, top = w.PL.View(), Holder(w)
				-- The lines it must have: a label, and its value or none.
				local lines = {}
				if want[key] then lines[1] = { v.tabs[key].label, want[key] } end
				if look == "full" then
					lines[#lines + 1] = { v.total.label, want.total }
					if want.age then lines[#lines + 1] = { "Auction House prices from your scan 18 hours ago." } end
				end
				local function Texts(test) return Seen(top, function(o) return o.kind == "FontString" and test(o) end) end
				local function Box(fs, name)
					local p = fs.points[1]
					T.ok(#fs.points == 1 and p[1] == "TOPLEFT" and p[2] == fs.parent and p[3] == "TOPLEFT", name .. ": placed by its top left corner")
					return p[4], p[4] + fs.w, p[5]
				end
				local shown, parent = 0, nil
				for _, line in ipairs(lines) do
					local name = at .. ", " .. line[1]
					local found = Texts(function(o) return PG.Plain(rawget(o, "textValue")) == line[1] end)
					T.eq(#found, 1, name .. ": said once")
					local label = found[1]
					parent = label.parent
					local from, to, y = Box(label, name)
					T.eq(from, LEFT, name .. ": begins at the left padding")
					local beside = Texts(function(o) return o ~= label and o.parent == parent and o.points[1] and o.points[1][5] == y end)
					if line[2] then
						T.eq(#beside, 1, name .. ": one value beside it")
						local value = beside[1]
						T.eq(PG.Plain(value.textValue), line[2], name .. ": its value")
						local start, stop = Box(value, name .. ", " .. line[2])
						T.eq(stop, top.w - RIGHT, name .. ", " .. line[2] .. ": ends at the right padding")
						T.ok(value.w >= 6 * #line[2], name .. ", " .. line[2] .. ": room for its words")
						T.ok(to <= start, ("%s, %s: the label ends at %s, the value begins at %s"):format(name, line[2], to, start))
						shown = shown + 2
					else
						T.eq(#beside, 0, name .. ": no value")
						T.eq(to, top.w - RIGHT, name .. ": the label has the full width")
						shown = shown + 1
					end
				end
				-- (Nor a value left on show anywhere else: the title apart, these are all the texts of their frame.)
				if parent then
					T.eq(#Texts(function(o) return o.parent == parent and PG.Plain(rawget(o, "textValue")) ~= "Materials for the Queue" end), shown, at .. ": no other text")
				end
			end
			T.noErrors(what)
		end
		local kept = MATS[SHIRT]
		MATS[SHIRT] = { { CLOTH, 20 }, { THREAD, 1 }, { HIDE, 1 }, { GEM, 1 } }
		local good, err = pcall(function()
			for _, farm in ipairs({ 5, 12, 123 }) do
				Totals(farm, 2, 0, { farm = tostring(farm), vendor = "2c", ah = "No Price Yet", total = "2c" })
			end
			Totals(5, 0, 0, { farm = "5", ah = "No Price Yet", total = "No Price Yet" })
			Totals(5, 0, 2, { farm = "5", ah = "2c", total = "2c", age = true })
		end)
		MATS[SHIRT] = kept
		if not good then error(err, 0) end
	end)
end)

-- ---- P3: saved -------------------------------------------------------------------------------------------------
-- FAULT: shown or tab in the account's table; the tab not written on a press; opened at every login.
T.case("P3.1 open and its tab are each character's; login opens it only if it was open", function()
	local w = World()
	w.Login()
	T.eq(w.PL.Shown(), false, "a new character: shut")
	T.eq(Holder(w), nil, "nothing on the screen")
	w.PL.Toggle()
	T.run(1)
	T.eq(w.PL.Shown(), true, "Toggle: open")
	T.eq(w.char.pinned.shown, true, "saved")
	Tab(w, "ah")
	T.eq(w.char.pinned.tab, "ah", "its tab saved")
	local a = w.db.pinned or {}
	T.ok(a.shown == nil and a.tab == nil and a.unlocked == nil, "none of it in the account's table")
	local next = w.Again()
	T.eq(next.PL.Shown(), true, "the next login: open")
	T.ok(Rows(next)[HIDE], "on AH")
	local other = next.Again(nil, { pinned = nil })
	T.eq(other.PL.Shown(), false, "another character: shut")
	other = next.Again(nil, { pinned = { shown = true, tab = "farm" } })
	T.ok(Rows(other)[CLOTH] and not Rows(other)[HIDE], "a third: open, on Farm")
	next.PL.Toggle()
	T.run(1)
	T.eq(next.PL.Shown(), false, "Toggle: shut")
end)

T.case("P3.2 shut: the next login leaves it shut", function()
	local w = World({ pinned = { shown = true, tab = "vendor" } })
	w.Login()
	T.eq(w.PL.Shown(), true, "(it was open)")
	w.PL.Hide()
	T.run(1)
	T.ok(not w.char.pinned.shown, "saved")
	T.eq(w.char.pinned.tab, "vendor", "its tab kept")
	T.eq(w.Again().PL.Shown(), false, "the next login")
end)

-- A frame that answers where its first anchor (a TOPLEFT on UIParent) puts it, as the game's does. scale: its effective scale,
-- UIParent's being 1; its anchor and its answers are in its own units. held: kept inside the screen, as the clamp does.
local function Laying(h, scale, held)
	local s = scale or 1
	local function Corner()
		local p = h.points[1]
		if not p then return nil end
		local left, top = p[4] or 0, (p[5] or 0) + (p[3] == "BOTTOMLEFT" and 0 or UIParent.h / s)
		if held then
			left = math.max(0, math.min(left, UIParent.w / s - h.w))
			top = math.min(UIParent.h / s, math.max(top, h.h))
		end
		return left, top
	end
	rawset(h, "GetEffectiveScale", function() return s end)
	rawset(h, "GetLeft", function() return (Corner()) end)
	rawset(h, "GetTop", function() return (select(2, Corner())) end)
	rawset(h, "GetRight", function() local l = Corner() return l and l + h.w end)
	rawset(h, "GetBottom", function() local _, t = Corner() return t and t - h.h end)
	return h
end
-- One frame of the game: the timers, then the OnUpdate of the list's frames on show.
local function Frame(w)
	T.run(0.05)
	for i = w.from + 1, #ALL do
		local o = ALL[i]
		if o.scripts.OnUpdate and o:IsVisible() then o.scripts.OnUpdate(o, 0.05) end
	end
end
-- What a player drags, let go at a place on the screen: every part that hears a drag is tried until the list moves. True when it
-- did. (The cursor goes as far as the list has to.)
local function Drag(w, left, bottom)
	local top = Laying(Holder(w), nil, true)
	for _, o in ipairs(Seen(top, function(f) return f.scripts.OnDragStart ~= nil end)) do
		local x, y = top:GetLeft(), top:GetBottom()
		CURSOR, DOWN = { 500, 500 }, true
		o.scripts.OnDragStart(o, "LeftButton")
		CURSOR = { 500 + left - x, 500 + bottom - y }
		Frame(w)
		DOWN = false
		if o.scripts.OnDragStop then o.scripts.OnDragStop(o) end
		T.run(1)
		T.ok(not rawget(top, "lost"), "the list isn't given to the game's own drag")
		if top:GetLeft() ~= x or top:GetBottom() ~= y then return true end
	end
	return false
end
local function Unlock(w)
	local b = Head(w, "Unpin")
	T.ok(b, "a button Unpin")
	Press(b)
	T.eq(w.char.pinned.unlocked, true, "unlocked, saved for this character")
end

-- FAULT: x and y in the character's table; the place kept for one look; the saved place not read at login.
Skins(function(look, blizzard, what)
	T.case("P3.3 " .. what .. ": the place is the account's, for every character and look", function()
		local w = World({ look = look, blizzard = blizzard })
		w.Open()
		local home = w.Again()
		local first = Place(home)
		Unlock(home)
		T.ok(Drag(home, 640, 300), "dragged")
		local a = home.db.pinned
		T.ok(type(a) == "table" and type(a.x) == "number" and type(a.y) == "number", "its place in the account's table")
		T.ok(home.char.pinned.x == nil and home.char.pinned.y == nil, "not in the character's")
		local saved = Copy(a)
		local next = home.Again()
		local at = Place(next)
		T.ok(at ~= first, "the next login: not at the first place")
		T.eq(Place(next.Again(nil, { pinned = { shown = true } })), at, "another character: the same place")
		for _, l in ipairs(LOOKS) do
			next.Look(l)
			T.eq(Place(next), at, l .. ": the same place")
		end
		T.ok(next.db.pinned.x == saved.x and next.db.pinned.y == saved.y, "opening it and changing its look write no place")
	end)
end)

-- The widest of the list's frames, and whether one of them is just w by h.
local function Size(w, wide, high)
	local most, exact, top = 0, false, Holder(w)
	for _, o in ipairs(Seen(top, function(f) return f == top or f.parent == top end)) do
		if o.kind ~= "Texture" and o.kind ~= "FontString" then
			most = math.max(most, o.w)
			exact = exact or (o.w == wide and o.h == high)
		end
	end
	return most, exact
end
-- FAULT: w and h read from the character; cols ignored.
T.case("P3.4 the size is the account's: the Full List's, and the Icon Grid's columns", function()
	local open = { shown = true, tab = "ah" }
	local w = World({ look = "full", pinned = open, account = { x = 200, y = -200, w = 400, h = 300 } })
	w.Login()
	local _, exact = Size(w, 400, 300)
	T.ok(exact, "the Full List: 400 by 300")
	T.ok(w.db.pinned.w == 400 and w.db.pinned.h == 300, "kept")
	local wide = {}
	for _, cols in ipairs({ 6, 10 }) do
		w = World({ look = "grid", pinned = open, account = { x = 200, y = -200, cols = cols } })
		w.Login()
		wide[cols] = Size(w)
		T.eq(w.db.pinned.cols, cols, cols .. " across: kept")
	end
	T.ok(wide[10] - wide[6] >= 4 * 34, ("10 across is 4 slots of 34 wider than 6 (%s, %s)"):format(wide[10], wide[6]))
end)

-- FAULT: `tabs[saved.tab].rows` without a fallback; SetPoint with a nil or a text for x.
T.case("P3.5 a save without the fields, or with something else in them: it opens, no error", function()
	for i, s in ipairs({ { { shown = true } }, { { shown = true, tab = "strip" } }, { { shown = true, tab = 3, unlocked = "x", rolled = 0 } },
		{ { shown = true }, {} }, { { shown = true }, { x = 200 } }, { { shown = true }, { x = "a", y = {}, w = "b", h = false, cols = "c" } },
		{ { shown = true }, { x = 100, y = -100, w = -5, h = 0, cols = 99 } }, { { shown = true }, "old" } }) do
		for _, look in ipairs(LOOKS) do
			local what = "save " .. i .. ", " .. look
			local w = World({ look = look, pinned = s[1], account = s[2] })
			w.Login()
			T.noErrors(what)
			T.eq(w.PL.Shown(), true, what .. ": open")
			T.ok(Place(w) ~= "", what .. ": placed")
			Tab(w, "ah")
			T.ok(Rows(w)[HIDE], what .. ": its tabs work")
		end
	end
	for _, bad in ipairs({ "old", 5, false }) do
		local w = World({ pinned = bad })
		w.Login()
		T.noErrors("a character's save that is no table")
		T.eq(w.PL.Shown(), false, "shut")
	end
	local w = World({ pinned = { shown = true }, look = "strip" })
	w.Login()
	T.noErrors("a look that isn't there any more")
	T.eq(w.PL.Shown(), true, "open in another")
end)

-- (Another look written in the login itself, after the list's own part in it: Modules/Styles.lua's Take. Our own PLAYER_LOGIN handlers are still to come.)
-- FAULT: SetLook draws at once; or not at all while any draw waits, so a look picked by hand comes late.
Skins(function(look, blizzard, what)
	T.case("P3.6 " .. what .. ": left open, another look written during the login: nothing read or made in it, the first draw has that look", function()
		local other = look == "grid" and "slim" or "grid"
		local w = World({ look = look, blizzard = blizzard, pinned = { shown = true, tab = "vendor" } })
		local made
		w.ns.me.On("Login", function()
			made = #ALL
			w.ns.Set("pinnedLook", other)
			made = #ALL - made
		end)
		local function Named() return Says(Words(Holder(w)), "Item " .. THREAD) end
		w.Tell("Login")
		T.eq(w.PL.Shown(), true, "open")
		T.eq(w.reads, 0, "nothing read in the login")
		T.eq(made, 0, "no frame made for it")
		Fire("PLAYER_LOGIN")
		Fire("PLAYER_ENTERING_WORLD", true, false)
		T.run(3)
		T.ok(w.reads > 0, "drawn after it")
		local _, n = Rows(w)
		T.eq(n, 3, "its rows")
		T.eq(Named(), other ~= "grid", "in the new look")
		-- (Drawn before, and a draw waits: a look picked by hand is there at once.)
		w.PL.Refresh()
		w.ns.Set("pinnedLook", look)
		T.eq(Named(), look ~= "grid", "picked by hand while a draw waits: at once")
		T.run(1)
		T.noErrors(what)
	end)
end)

-- ---- P4: Refresh -----------------------------------------------------------------------------------------------
-- FAULT: the Shown test left out of Refresh; an OnUpdate or a ticker.
T.case("P4.1 hidden: nothing is read or drawn", function()
	local w = World()
	w.Login()
	T.eq(w.reads, 0, "login with it shut")
	local made = #ALL
	for _ = 1, 5 do
		w.PL.Refresh()
		w.PL.ItemArrived(HIDE)
		w.ns.Shop.Refresh()
		Fire("SKILL_LINES_CHANGED")
		T.run(1)
	end
	T.eq(w.reads, 0, "bags, items and skills: nothing read")
	T.eq(#ALL, made, "no frame made")
	w.PL.Show()
	T.run(1)
	w.PL.Refresh()
	w.PL.Hide()
	w.reads = 0
	T.run(5)
	T.eq(w.reads, 0, "shut with a draw waiting: it isn't drawn")
end)

-- FAULT: a draw a call; a wait that starts over with every call (never drawn while bags keep changing).
for _, look in ipairs(LOOKS) do
	T.case("P4.2 " .. look .. ": at most one draw in half a second, and none without a change", function()
		local w = World({ look = look })
		w.Open()
		T.run(5)
		w.reads = 0
		w.PL.Refresh()
		T.run(1)
		local one = w.reads
		T.ok(one > 0, "a change is drawn")
		w.reads = 0
		for _ = 1, 20 do
			for _ = 1, 3 do w.PL.Refresh() end
			T.run(0.1)
		end
		T.ok(w.reads <= 5 * one, ("two seconds of changes: at most 5 draws (%d reads, %d a draw)"):format(w.reads, one))
		T.ok(w.reads >= 2 * one, "and drawn meanwhile, not only at their end")
		T.run(1)
		w.reads = 0
		T.run(30)
		T.eq(w.reads, 0, "nothing changed: nothing read")
		for _, o in ipairs(Seen(Holder(w), function() return true end)) do T.eq(o.scripts.OnUpdate, nil, "no OnUpdate while it stands") end
	end)
end

-- FAULT: the hook in Shop.Refresh after its early returns (no vendor open: never told); a change inside the half second lost.
for _, look in ipairs(LOOKS) do
	T.case("P4.3 " .. look .. ": bags, prices, the queue and what can be gathered arrive with the window shut", function()
		local w = World({ look = look, pinned = { shown = true, tab = "ah" } })
		w.Login()
		local ns = w.ns
		local function Count(key, want, what)
			T.run(1)
			local _, said = TabButton(w, key)
			T.ok(In(said, tostring(want)), what .. ": " .. TITLE[key] .. " has " .. want .. " (" .. said .. ")")
		end
		local function Total(copper, what) T.ok(Says(Words(Holder(w)), Money(copper)), what .. ": " .. Money(copper)) end
		Count("ah", 4, "before")
		Total(735, "before")
		w.book.items[HIDE].p = 40
		ns.Calc.Forget()
		ns.Shop.Refresh()
		T.run(1)
		Total(935, "the hide's price at 40")
		w.have[GEM] = { 2, 0 }
		ns.Shop.Refresh()
		T.run(0.1)
		w.have[GEM] = { 5, 0 }
		ns.Shop.Refresh()
		Count("ah", 3, "5 gems looted, the last just after the others")
		T.eq(ns.Queue.SetCount(w.char.queue[2], 10), true, "(10 flasks now)")
		Count("ah", 4, "more gems needed")
		-- (40 hides at 40; 30 vials, 25 of them at 9.)
		Total(1825, "10 flasks")
		ns.Queue.Remove(w.char.queue[1])
		Count("vendor", 1, "no shirts: no thread")
		w.gather[HIDE] = true
		Fire("SKILL_LINES_CHANGED")
		Count("farm", 2, "the hide can be gathered now, herb needs 10 more")
		T.eq(#LOG, 0, "no window opened by any of it")
	end)
end

-- FAULT: ItemArrived draws for any item the game sends.
T.case("P4.4 an item's data: drawn again only for one a row waits on", function()
	for _, look in ipairs({ "full", "slim" }) do
		local w = World({ look = look, pinned = { shown = true, tab = "ah" }, setup = function() UNCACHED[HIDE] = true end })
		w.Login()
		T.run(5)
		w.reads = 0
		w.ns.ItemArrived(12345)
		T.run(1)
		T.eq(w.reads, 0, look .. ": another item: nothing")
		UNCACHED[HIDE] = nil
		w.ns.ItemArrived(HIDE)
		T.run(1)
		T.ok(w.reads > 0, look .. ": the hide's: drawn")
		w.reads = 0
		w.ns.ItemArrived(HIDE)
		T.run(1)
		T.eq(w.reads, 0, look .. ": nothing waits any more")
	end
end)

-- FAULT: StyleChanged closes it, or draws it while shut.
T.case("P4.5 another look or font of Daylight UI: still open, still whole", function()
	Skins(function(look, blizzard, what)
		local w = World({ look = look, blizzard = blizzard })
		w.Open()
		w.ns.Doc.Restyle()
		w.Tell("StyleChanged")
		T.run(1)
		Shows(w, look, "ah", what .. ", restyled")
		w.PL.Hide()
		w.Tell("StyleChanged")
		T.run(1)
		T.eq(w.PL.Shown(), false, what .. ": shut stays shut")
	end)
end)

-- ---- P5: a fight -----------------------------------------------------------------------------------------------
local function NothingSecure(w, what)
	for i = w.from + 1, #ALL do
		local o = ALL[i]
		if not w.mine[o] then
			T.ok(not tostring(rawget(o, "template") or ""):find("Secure"), what .. ": no secure frame")
			T.eq(rawget(o, "armed"), nil, what .. ": no secure button over a row")
		end
	end
end
-- FAULT: Hide on PLAYER_REGEN_DISABLED; Refresh waits for the end; a row that opens its profession; `secure` handed to a row.
Skins(function(look, blizzard, what)
	T.case("P5.1 " .. what .. ": in a fight it stays, still updates, and opens nothing", function()
		local w = World({ look = look, blizzard = blizzard, pinned = { shown = true, tab = "ah" } })
		w.Login()
		FIGHT = true
		Fire("PLAYER_REGEN_DISABLED")
		T.run(1)
		T.eq(w.PL.Shown(), true, "still open")
		w.have[GEM] = { 5, 0 }
		w.ns.Shop.Refresh()
		T.run(1)
		local _, said = TabButton(w, "ah")
		T.ok(In(said, "3"), "gems looted in the fight: " .. said)
		for _, fight in ipairs({ true, false }) do
			FIGHT = fight
			local where = fight and "in the fight" or "after it"
			for _, key in ipairs(TABS) do
				Tab(w, key)
				for _, at in pairs((Rows(w))) do
					for _, button in ipairs({ "LeftButton", "RightButton" }) do
						if at.frame.scripts.OnClick then at.frame.scripts.OnClick(at.frame, button) end
					end
					if at.frame.scripts.OnDoubleClick then at.frame.scripts.OnDoubleClick(at.frame, "LeftButton") end
				end
			end
			T.run(1)
			T.eq(table.concat(LOG, ", "), "", where .. ": a row's press reaches nothing")
			NothingSecure(w, where)
		end
		T.noErrors(what)
	end)

	-- FAULT: the lock kept from a fight; drag scripts that ask no lock; the X that only hides (open again at the next login).
	T.case("P5.2 " .. what .. ": lock, drag and close, in a fight as out of it", function()
		for _, fight in ipairs({ false, true }) do
			local w = World({ look = look, blizzard = blizzard, pinned = { shown = true, tab = "ah" } })
			local where = fight and "in a fight" or "no fight"
			w.Login()
			FIGHT = fight
			T.ok(not Drag(w, 640, 300), where .. ": locked: it doesn't move")
			-- (Every frame of it, the scrolling one too: the material rows and the buttons alone.)
			local rows, looked = {}, 0
			for _, at in pairs((Rows(w))) do rows[at.frame] = true end
			for _, o in ipairs(Seen(Holder(w), function(f) return f.kind ~= "Texture" and f.kind ~= "FontString" and f.kind ~= "Button" end)) do
				if not rows[o] then
					looked = looked + 1
					T.ok(rawget(o, "mouseOn") ~= true, where .. ": locked: a " .. o.kind .. " that is no row takes the mouse")
				end
			end
			T.ok(looked >= 3, where .. ": (frames looked at: " .. looked .. ")")
			Unlock(w)
			T.ok(Drag(w, 640, 300), where .. ": unlocked: it moves")
			T.ok(Rows(w)[HIDE], where .. ": its rows still there")
			local pin = Head(w, "Pin")
			T.ok(pin, where .. ": a button Pin")
			Press(pin)
			T.ok(not w.char.pinned.unlocked, where .. ": locked again, saved")
			T.ok(not Drag(w, 100, 100), where .. ": it doesn't move")
			local close = Head(w, "Close")
			T.ok(close, where .. ": an X")
			Press(close)
			T.eq(w.PL.Shown(), false, where .. ": shut")
			T.eq(Holder(w), nil, where .. ": nothing left on the screen")
			T.ok(not w.char.pinned.shown, where .. ": saved as shut")
			w.PL.Toggle()
			T.run(1)
			T.eq(w.PL.Shown(), true, where .. ": open again")
			T.noErrors(where)
		end
	end)
end)

-- (Ruling 3: the wheel over a locked list is the camera's, unless there is more of the list to see.)
-- FAULT: Doc.New's own wheel left on; or taken off for good.
Skins(function(look, blizzard, what)
	T.case("P5.3 " .. what .. ": locked, the wheel only where there is something to scroll", function()
		local function Wheel(account)
			local w = World({ look = look, blizzard = blizzard, pinned = { shown = true, tab = "ah" }, account = account })
			w.Login()
			local found = Seen(Holder(w), function(o) return o.kind == "ScrollFrame" end)
			T.eq(#found, 1, "one scrolling frame")
			for _, o in ipairs(Seen(Holder(w), function(f) return f ~= found[1] end)) do T.ok(rawget(o, "enabledWheel") ~= true, "no other takes the wheel") end
			T.ok(rawget(found[1], "mouseOn") ~= true, "no click either way")
			return rawget(found[1], "enabledWheel")
		end
		T.eq(Wheel({ x = 200, y = -200, w = 300, h = 700, cols = 6 }), false, "all of it on show: the wheel is the camera's")
		if look == "full" then T.eq(Wheel({ x = 200, y = -200, w = 300, h = 160 }), true, "five rows in 160: it scrolls") end
	end)
end)

-- ---- P6: nothing to show ---------------------------------------------------------------------------------------
-- FAULT: one text for every tab; the setting's name left out; the list shut by an empty queue.
Skins(function(look, blizzard, what)
	T.case("P6 " .. what .. ": an empty tab says why, an empty queue keeps it open", function()
		local w = World({ look = look, blizzard = blizzard, gather = false })
		w.Open()
		Tab(w, "farm")
		T.ok(Says(Words(Holder(w)), "Nothing to farm. Gather It Yourself is off."), "off: the setting is named")
		Sizes(w, "off")
		w = World({ look = look, blizzard = blizzard, setup = function(own)
			own.gather = {}
			own.char.queue[1].count = 1
			table.remove(own.char.queue, 2)
			-- (One shirt of which only the thread is missing.)
			own.have[CLOTH], own.have[VIAL] = { 3, 0 }, { 1, 0 }
		end })
		w.Open()
		Tab(w, "farm")
		local words = Words(Holder(w))
		T.ok(Says(words, "Nothing to farm.") and not Says(words, "Gather It Yourself is off."), "on: no word of the setting")
		w.ns.Queue.Clear()
		T.run(1)
		T.eq(w.PL.Shown(), true, "the queue emptied: still open")
		T.ok(Says(Words(Holder(w)), "Nothing queued."), "and says so")
		local _, n = Rows(w)
		T.eq(n, 0, "no rows left over")
		T.noErrors(what)
	end)
end)
-- FAULT: Farm's text on the other tabs.
T.case("P6.2 Vendor and AH with nothing to buy", function()
	for _, look in ipairs(LOOKS) do
		-- (Only cloth is needed, and it is gathered.)
		local kept = MATS[SHIRT]
		MATS[SHIRT] = { { CLOTH, 3 } }
		local good, err = pcall(function()
			local w = World({ look = look, setup = function(own) table.remove(own.char.queue, 2) end })
			w.Open()
			Tab(w, "vendor")
			T.ok(Says(Words(Holder(w)), "Nothing to buy from a vendor."), look .. ": Vendor")
			Tab(w, "ah")
			T.ok(Says(Words(Holder(w)), "Nothing to buy on the Auction House."), look .. ": AH")
		end)
		MATS[SHIRT] = kept
		if not good then error(err, 0) end
	end
end)

-- ---- P7: the ways in -------------------------------------------------------------------------------------------
-- A page of ours on real docs: today's Queue tab (420), or one of Card Look's at its own columns' widths and through Cards.Fit,
-- as Look.lua draws them. Draw() draws it anew; Button(): Pop Out List on it.
local function Page(w, tab, bold)
	local ns, p = w.ns, { changes = 0 }
	local page = tab == "materials" and ns.LookMaterials or ns.LookBook
	local wide = tab == "today" and 420 or page.Columns(tab, bold)
	p.frame = CreateFrame("Frame", nil, UIParent)
	w.mine[p.frame] = true
	ns.state.mode, ns.state.line = "win", TAILORING
	ns.Queue.SetView("all")
	p.left, p.right = ns.Doc.New(p.frame, { width = wide }), ns.Doc.New(p.frame, { width = math.max(200, ns.Look.WIDE - wide - 1) })
	function p.Draw()
		p.left:Begin()
		p.right:Begin()
		if tab == "today" then
			ns.Pages.Queue(p.left, w.ctx)
		else
			ns.Win.tab = tab
			page.Draw(ns.Cards.Fit(p.left), not bold and ns.Cards.Fit(p.right) or nil, w.ctx, bold)
		end
		p.left:Finish()
		p.right:Finish()
	end
	w.ctx.redraw = p.Draw
	-- (What Core.lua's next frame does with it. A draw that calls it would go round for ever here: no more after 100.)
	ns.Changed = function()
		p.changes = p.changes + 1
		if p.changes <= 100 then C_Timer.After(0, p.Draw) end
	end
	function p.Button()
		T.ok(p.changes <= 100, tab .. ": a draw of the page asks for the next one")
		local found
		for _, b in ipairs(Seen(p.frame, function(o) return o.kind == "Button" end)) do
			if Words(b)[1] == "Pop Out List" then
				T.ok(found == nil, tab .. ": one such button")
				found = b
			end
		end
		return found
	end
	p.Draw()
	return p
end

-- FAULT: the button calls Show; SetActive left out; the button drawn as a line of its own (the page grows); ns.PinnedList
-- read without a guard.
for _, e in ipairs({ { "today" }, { "queue" }, { "materials" }, { "materials", true } }) do
	local tab, bold = e[1], e[2] == true
	T.case("P7.1 Pop Out List, " .. (tab == "today" and "today's Queue tab" or "Card Look's " .. tab .. (bold and ", Bold" or "")) .. ": opens, shuts, lit while open", function()
		local w = World({ cards = tab ~= "today" })
		w.Login()
		if bold then GAME.settings.cardStyle = "bold" end
		local p = Page(w, tab, bold)
		local b = p.Button()
		T.ok(b, "the button")
		T.ok(not b.active, "shut: not lit")
		Press(b)
		T.eq(w.PL.Shown(), true, "pressed: open")
		p.Draw()
		T.eq(p.Button().active, true, "lit")
		Press(p.Button())
		T.eq(w.PL.Shown(), false, "pressed again: shut")
		p.Draw()
		T.ok(not p.Button().active, "not lit")
		-- (Opened and shut from elsewhere: the page says so at its next draw.)
		w.PL.Show()
		p.Draw()
		T.eq(p.Button().active, true, "opened by the option: lit")
		Press(Head(w, "Close"))
		p.Draw()
		T.ok(not p.Button().active, "shut by its X: not lit")
		T.eq(b.h, 20, "20 high")
		local y = p.left.y
		w.ns.PinnedList = nil
		p.Draw()
		T.eq(p.Button(), nil, "without the module: no button, no error")
		T.eq(p.left.y, y, "the page is as long without it")
		w.ns.PinnedList = w.PL
		T.noErrors(tab)
	end)
end

-- (A text on one line is as wide as its letters: half its height each, 6 where it was given none.)
-- FAULT: the button's place from a fixed width; its right edge on the page's; under the heading's line, on what follows; the
-- Strip told room = 0 (its choice then runs under the button on the narrow pages); 6 between the two of a choice.
for _, e in ipairs({ { "queue", false, "Queued" }, { "materials", false, "Materials" }, { "materials", true, "Materials" } }) do
	local tab, bold, head = e[1], e[2], e[3]
	T.case("P7.6 Pop Out List on Card Look's " .. tab .. (bold and ", Bold" or "") .. " at its own width, 760, 400 and 360: at the right end of the heading's line", function()
		local w = World({ cards = true })
		w.Login()
		if bold then GAME.settings.cardStyle = "bold" end
		local p = Page(w, tab, bold)
		-- (320, Materials alone: title, choice and button need 14 + 54 + 12 + 50 + 2 + 86 + 16 + 92 + 14 = 340, so the choice goes under.)
		for _, width in ipairs(tab == "materials" and { 0, 760, 400, 360, 320 } or { 0, 760, 400, 360 }) do
			if width > 0 then
				p.left.fixed, p.right.fixed = width, width
				p.Draw()
			else
				width = p.left.fixed
			end
			local what = tab .. " at " .. width
			local b = p.Button()
			T.ok(b, what .. ": the button")
			local at = b.points[1]
			T.ok(at[1] == "TOPRIGHT" and at[2] == p.left.child and at[3] == "TOPLEFT", what .. ": placed by its right edge")
			T.eq(at[4], width - 14, what .. ": its right edge at the page's margin")
			T.eq(b.h, 20, what .. ": 20 high")
			T.ok(b.text:GetUnboundedStringWidth() <= b.w, what .. ": its words inside")
			local from, top = width - 14 - b.w, -at[5]
			T.ok(from >= 14 and top >= 0, what .. ": on the page")
			local named, others = false, 0
			for _, o in ipairs(Seen(p.left.child, function(o) return o.parent == p.left.child and o ~= b and o.kind ~= "Texture" end)) do
				local q = o.points[1]
				if q and q[1] == "TOPLEFT" and q[2] == p.left.child and q[3] == "TOPLEFT" then
					local down, high, said = -q[5], o.kind == "FontString" and 14 or o.h, Words(o)[1]
					if said == head then
						named = true
						local fs = o.kind == "FontString" and o or Seen(o, function(t) return t.kind == "FontString" and PG.Plain(rawget(t, "textValue")) == head end)[1]
						T.ok(q[4] + #head * (rawget(fs, "px") or 12) / 2 <= from, what .. ": the heading's words end before it")
						T.ok(down < top + 20 and top < down + high, what .. ": on the heading's line")
						if tab == "materials" then
							-- (Its Queue and Whole Route: on the same line, then 16 at least before this button, 2 between the two; or on
							-- a line of their own under it.)
							T.eq(top, down, what .. ": level with the title's line")
							local two = Seen(o, function(t) return t.kind == "Button" and rawget(t, "text") ~= nil end)
							T.eq(#two, 2, what .. ": the choice of two")
							for _, t in ipairs(two) do
								local x, y = t.points[1][4], -t.points[1][5]
								T.ok(q[4] + x + t.w + 16 <= from or y >= 20, ("%s: %s ends at %.1f, the button starts at %.1f"):format(what, Words(t)[1], q[4] + x + t.w, from))
							end
							if two[2].points[1][5] == two[1].points[1][5] then
								T.eq(two[2].points[1][4], two[1].points[1][4] + two[1].w + 2, what .. ": 2 between the two")
							end
							T.eq(-two[1].points[1][5] >= 20, width == 320, what .. ": beside the title while it fits, else under it")
						end
					else
						others = others + 1
						T.ok(down >= top + 20 or down + high <= top or q[4] + o.w <= from, ("%s: over a %s, %s"):format(what, o.kind, tostring(said)))
					end
				end
			end
			T.ok(named, what .. ": (the heading found)")
			T.ok(others >= 3, what .. ": (the rest looked at: " .. others .. ")")
		end
		Press(p.Button())
		T.eq(w.PL.Shown(), true, "pressed on the narrow page: open")
		Press(p.Button())
		T.eq(w.PL.Shown(), false, "pressed again: shut")
		T.noErrors(tab)
	end)
end

-- FAULT: Told() left out of one of them; called before `open` is set (the switch shows the state before).
T.case("P7.7 Show, Hide, Toggle and the X tell the options window, each once it is so", function()
	local w = World()
	w.Login()
	local PL, told = w.PL, {}
	T.eq(w.ns.Host.RefreshOptions, nil, "(a Host without it)")
	PL.Show()
	PL.Hide()
	T.noErrors("without Host.RefreshOptions")
	w.ns.Host.RefreshOptions = function() told[#told + 1] = tostring(PL.Shown()) end
	local function Told(fn, want, what)
		told = {}
		fn()
		T.eq(table.concat(told, " "), want, what)
	end
	Told(PL.Show, "true", "Show")
	Told(PL.Show, "true", "Show while open")
	Told(PL.Hide, "false", "Hide")
	Told(PL.Hide, "false", "Hide while shut")
	Told(PL.Toggle, "true", "Toggle: open")
	Told(PL.Toggle, "false", "Toggle: shut")
	PL.Show()
	T.run(1)
	Told(function() Press(Head(w, "Close")) end, "false", "its X")
end)

-- Core.lua itself, over Daylight UI's stand-in (as test_services.lua has it) and a list that notes what it is told.
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local function Core()
	T.run(5)
	EVENTS, FIGHT = {}, false
	GloweySettings = nil
	SlashCmdList = {}
	DEFAULT_CHAT_FRAME = { AddMessage = Nothing }
	local c = { saved = {}, heard = {}, told = { Refresh = 0, SetLook = 0, items = {} }, shown = false, window = 0, forgot = 0 }
	local me = { On = function(event, fn)
		c.heard[event] = c.heard[event] or {}
		table.insert(c.heard[event], fn)
	end }
	local API = setmetatable({ major = 1, For = function() return me end,
		GetSetting = function(scope, path) return c.saved[scope .. "." .. path] end }, { __index = function() return Any end })
	local DUI = setmetatable({ API = API }, { __index = function() return Any end })
	function DUI.Set(_, scope, path, value)
		c.saved[scope .. "." .. path] = value
		for _, fn in ipairs(c.heard.SettingChanged or {}) do fn(scope, path, value) end
		return true
	end
	function DUI.RegisterModule(_, _, spec) c.module = spec end
	function DUI.RegisterPlugin() end
	local ns = { DUI = DUI, API = API, state = {}, HasData = function() return true end, DATA_TITLE = "Data" }
	c.ns = ns
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Load(ns, "Floors.lua")
	PG.Load(ns, "Core.lua")
	T.ok(ns.ok, "(Core.lua ran to its end)")
	ns.Calc = { Forget = function() c.forgot = c.forgot + 1 end, RepMoved = function() return true end }
	ns.Window = { Shown = function() return false end, ShowingPlan = function() return false end, Waiting = function() return false end,
		Toggle = function() c.window = c.window + 1 end, Render = Nothing }
	c.list = { Shown = function() return c.shown end, Show = function() c.shown = true end, Hide = function() c.shown = false end,
		Toggle = function() c.shown = not c.shown end, Refresh = function() c.told.Refresh = c.told.Refresh + 1 end,
		SetLook = function() c.told.SetLook = c.told.SetLook + 1 end, ItemArrived = function(id) table.insert(c.told.items, id) end }
	ns.PinnedList = c.list
	function c.Item(test)
		for _, page in ipairs(c.module.options.pages) do
			for _, group in ipairs(page.groups) do
				for i, item in ipairs(group.items) do if test(item) then return item, i, group.items end end
			end
		end
	end
	return c
end

-- FAULT: "list" read after the window check; any word opens it.
T.case("P7.2 /recipes list opens and shuts it, with the window's setting on any choice; /recipes alone is the window", function()
	for _, window in ipairs({ "recipes", "game", "pane" }) do
		local c = Core()
		c.saved["DaylightRecipes.window"] = window
		SlashCmdList.DAYLIGHTRECIPES("list")
		T.eq(c.shown, true, window .. ": open")
		SlashCmdList.DAYLIGHTRECIPES("list")
		T.eq(c.shown, false, window .. ": shut")
		T.eq(c.window, 0, window .. ": the window left alone")
		SlashCmdList.DAYLIGHTRECIPES("")
		T.eq(c.window, window == "recipes" and 1 or 0, window .. ": /recipes alone, as before")
		T.eq(c.shown, false, window .. ": not the list")
		c.ns.PinnedList = nil
		T.ok(pcall(SlashCmdList.DAYLIGHTRECIPES, "list"), window .. ": without the module: no error")
	end
end)

-- FAULT: set calls Toggle whatever it is given; a key of its own (a saved setting beside the character's shown).
T.case("P7.3 the options: the switch follows the list and sets it, the three looks with Slim Tracker first chosen", function()
	local c = Core()
	local row, at, items = c.Item(function(i) return i.label == "Show the Pinned List" end)
	T.ok(row and row.type == "toggle" and row.key == nil, "a switch without a key of its own")
	T.eq(row.get(c.ns.Get), false, "off while shut")
	for _, on in ipairs({ true, true, false, false }) do
		row.set(on)
		T.ok(c.shown == on and row.get(c.ns.Get) == on, "set " .. tostring(on))
	end
	T.ok(at > 1 and items[at - 1].key == "askBuyAll", "after Ask Before Buying All")
	c.ns.PinnedList = nil
	T.ok(pcall(row.set, true) and pcall(row.get, c.ns.Get), "without the module: no error")
	c.ns.PinnedList = c.list
	local pick = c.Item(function(i) return i.key == "pinnedLook" end)
	T.ok(pick and pick.type == "dropdown", "a choice of looks")
	T.eq(table.concat(pick.order or {}, " "), "full slim grid", "the three")
	for key, words in pairs({ full = "Full List", slim = "Slim Tracker", grid = "Icon Grid" }) do T.eq(pick.values[key], words, key) end
	-- FAULT: `hidden` left out of one of them: an option for a list that isn't there.
	for name, o in pairs({ switch = row, looks = pick }) do
		T.eq(type(o.hidden), "function", name .. ": asked whether it shows")
		T.ok(not o.hidden(c.ns.Get), name .. ": there with the module")
		c.ns.PinnedList = nil
		T.ok(o.hidden(c.ns.Get), name .. ": hidden without it")
		c.ns.PinnedList = c.list
	end
	T.eq(c.ns.Get("pinnedLook"), "slim", "a new player's")
	c.forgot = 0
	c.ns.Set("pinnedLook", "grid")
	T.eq(c.ns.Get("pinnedLook"), "grid", "picked")
	T.eq(c.forgot, 0, "no price worked out again for it")
end)

-- FAULT: one of the four places that forget prices without PinnedList.Refresh.
T.case("P7.4 Core.lua tells the list: prices forgotten with every window shut, and items arrived", function()
	local c = Core()
	local function Told(what, fn)
		c.told.Refresh = 0
		fn()
		T.run(1)
		T.ok(c.told.Refresh > 0, what)
	end
	Told("a talent changed", function() Fire("TRAIT_CONFIG_UPDATED") end)
	Told("a vendor's discount changed", function() Fire("UPDATE_FACTION") end)
	for _, key in ipairs({ "useAH", "routeGather", "ahSource" }) do
		Told("the setting " .. key, function() c.ns.Set(key, key == "ahSource" and "own" or key == "routeGather") end)
	end
	local mogul
	DaylightMogul = { API = { On = function(event, fn) if event == "PricesChanged" then mogul = fn end end } }
	Fire("PLAYER_LOGIN")
	DaylightMogul = nil
	T.eq(type(mogul), "function", "(DaylightMogul's prices are heard)")
	Told("DaylightMogul's prices changed", function() mogul() end)
	c.ns.ItemArrived(HIDE)
	T.eq(table.concat(c.told.items, " "), tostring(HIDE), "an item's data")
	c.ns.PinnedList = nil
	Fire("TRAIT_CONFIG_UPDATED")
	Fire("UPDATE_FACTION")
	mogul()
	c.ns.ItemArrived(HIDE)
	c.ns.Set("useAH", true)
	T.run(1)
	T.noErrors("without the module")
end)

-- FAULT: lookTaken left out of the settings listener's early return: every Finish, and every login that takes the picks, throws the kept prices away.
T.case("P7.8 the mark of the account's picks (lookTaken): 0 for a new profile, no row, and no price is forgotten for it", function()
	local c = Core()
	T.eq(c.ns.Get("lookTaken"), 0, "a new profile: none taken")
	T.eq(c.Item(function(i) return i.key == "lookTaken" end), nil, "no row")
	c.forgot, c.told.Refresh = 0, 0
	c.ns.Set("lookTaken", 1700000000)
	T.eq(c.ns.Get("lookTaken"), 1700000000, "kept")
	T.run(1)
	T.eq(c.forgot, 0, "no price worked out again")
	T.eq(c.told.Refresh, 0, "nor the pinned list read again")
	c.ns.Set("useAH", false)
	T.ok(c.forgot > 0, "(a setting the prices rest on: forgotten)")
end)

-- FAULT: the file missing from the .toc, or before what it is built on.
T.case("P7.5 the .toc loads it once, after the Card Look files", function()
	local f = assert(io.open(ADDON_ROOT .. "/DaylightRecipes.toc", "r"))
	local at, n, times = {}, 0, 0
	for line in f:lines() do
		n = n + 1
		line = line:gsub("%s+$", "")
		at[line] = n
		if line == "Modules\\PinnedList.lua" then times = times + 1 end
	end
	f:close()
	T.eq(times, 1, "listed once")
	T.ok(at["Modules\\PinnedList.lua"] > at["Modules\\LookProfit.lua"], "after LookProfit.lua")
end)

-- ---- P8: where it opens, and in front ----------------------------------------------------------------------------
-- (Places are x, y from the screen's top left, y down as a negative number. The Recipes window is a frame of the test's own.)
-- The Recipes window on the screen from left to right, its top at y. scale: its own. insets: what hangs off its sides.
local function Recipes(w, left, right, y, scale, insets)
	local s = scale or 1
	local f = CreateFrame("Frame", nil, UIParent)
	w.mine[f] = true
	f:SetSize((right - left) / s, 560 / s)
	rawset(f, "left", left / s)
	rawset(f, "bottom", (UIParent.h + y - 560) / s)
	rawset(f, "insets", insets)
	if scale then rawset(f, "GetEffectiveScale", function() return s end) end
	w.ns.Win.win = f
	return f
end
local function OnScreen(wide, high, fn)
	local was, tall = UIParent.w, UIParent.h
	UIParent.w, UIParent.h = wide, high
	local good, err = pcall(fn)
	UIParent.w, UIParent.h = was, tall
	if not good then error(err, 0) end
end
-- Its place, by its one anchor.
local function Spot(w, what)
	local h = Holder(w)
	T.ok(h, what .. ": on the screen")
	local point, rel, to, x, y = h:GetPoint(1)
	T.ok(h:GetNumPoints() == 1 and point == "TOPLEFT" and rel == UIParent and to == "TOPLEFT", what .. ": placed by its top left corner")
	return x, y, h
end
local function Stands(w, x, y, what)
	local gx, gy, h = Spot(w, what)
	T.eq(("%s, %s"):format(gx, gy), ("%s, %s"):format(x, y), what)
	T.ok(gx >= 0 and gx + h.w <= UIParent.w and gy <= 0 and h.h - gy <= UIParent.h, what .. ": wholly on the screen")
	return h
end
local function Unsaved(w, what)
	local a = w.db.pinned
	T.ok(type(a) ~= "table" or (a.x == nil and a.y == nil), what .. ": no place saved")
end

-- FAULT: the left tried first; `x + w >= sw`; `left - w > 0`; no window treated as a box of 0; the gap left out.
for _, e in ipairs({
	-- screen, Recipes from, to, the list's x, y, beside it
	{ 1920, 1080, 16, 896, 904, -116, true }, { 1920, 1080, 1024, 1904, 776, -116, true }, { 1920, 1080, 520, 1400, 1408, -116, true },
	{ 1920, 1080, nil, nil, 1152, -270 },
	-- (No room on either side: as far right as the screen goes, 36 under Recipes' top, so its close button stays free.)
	{ 1024, 768, 0, 880, 784, -152 }, { 1024, 768, 72, 952, 784, -152 }, { 1024, 768, 144, 1024, 784, -152 },
	{ 1024, 768, 16, 376, 384, -116, true }, { 1024, 768, 648, 1008, 400, -116, true }, { 1024, 768, 332, 692, 700, -116, true },
	{ 1024, 768, nil, nil, 614, -192 },
	-- 760, the width now. At 1024 it just fits on the right up to 16, and on the left from 248.
	{ 1920, 1080, 16, 776, 784, -116, true }, { 1920, 1080, 1144, 1904, 896, -116, true }, { 1920, 1080, 580, 1340, 1348, -116, true },
	{ 1024, 768, 0, 760, 768, -116, true }, { 1024, 768, 16, 776, 784, -116, true }, { 1024, 768, 17, 777, 784, -152 },
	{ 1024, 768, 132, 892, 784, -152 }, { 1024, 768, 247, 1007, 784, -152 }, { 1024, 768, 248, 1008, 0, -116, true },
	-- The Full List, 290 wide; the last one 700 high: raised as far as the screen's foot asks.
	{ 1024, 768, 16, 776, 734, -152, nil, "full" }, { 1024, 768, 16, 776, 734, -68, nil, "full", 700 },
	-- 1365 wide, Recipes in the middle: 880 leaves no room, 760 does.
	{ 1365, 768, 242.5, 1122.5, 1125, -152 }, { 1365, 768, 242.5, 1122.5, 1075, -152, nil, "full" },
	{ 1365, 768, 302.5, 1062.5, 1071, -116, true }, { 1365, 768, 302.5, 1062.5, 1071, -116, true, "full" },
}) do
	local sw, sh, left, right, look, tall = e[1], e[2], e[3], e[4], e[8] or "slim", e[9]
	local name = ("%s x %s, %s"):format(sw, sh, left and ("Recipes %s to %s"):format(left, right) or "no Recipes window")
	T.case("P8.1 " .. name .. ": where it opens, " .. look .. (tall and " " .. tall .. " high" or ""), function()
		OnScreen(sw, sh, function()
			for _, blizzard in ipairs({ false, true }) do
				local w = World({ look = look, blizzard = blizzard, account = tall and { h = tall } or nil })
				local what = name .. (blizzard and ", without" or ", with") .. " Daylight UI"
				w.Login()
				if left then Recipes(w, left, right, -116) end
				w.PL.Show()
				local h = Stands(w, e[5], e[6], what)
				T.eq(h.w, look == "full" and 290 or 240, what .. ": its width")
				if tall then T.eq(h.h, tall, what .. ": its height") end
				if e[7] then T.ok(e[5] >= right or e[5] + h.w <= left, what .. ": Recipes covers none of it") end
				T.eq(h.strata, "MEDIUM", what .. ": in the layer of Recipes")
				T.ok(rawget(h, "raised"), what .. ": raised")
				T.run(1)
				Stands(w, e[5], e[6], what .. ", a second later")
				Unsaved(w, what)
			end
		end)
	end)
end

-- FAULT: the clamp insets left out, or on one side only; the window's scale left out; `y` not held to the screen.
T.case("P8.2 what hangs off the Recipes window's sides counts, its scale too, and y is never above the screen", function()
	local function Opened(x, y, what, ...)
		local w = World({ look = "slim" })
		w.Login()
		Recipes(w, ...)
		w.PL.Show()
		return Stands(w, x, y, what)
	end
	Opened(736, -116, "40 on its left, the list left of it", 1024, 1904, -116, nil, { -40, 0, 0, 0 })
	Opened(904, -116, "40 on its left, the list right of it", 56, 896, -116, nil, { -40, 0, 0, 0 })
	Opened(934, -116, "30 on its right", 16, 896, -116, nil, { 0, 30, 0, 0 })
	Opened(904, -116, "Recipes at half its size", 16, 896, -116, 0.5)
	Opened(756, -116, "at half its size, 40 of its own on its left", 1024, 1904, -116, 0.5, { -40, 0, 0, 0 })
	Opened(904, 0, "Recipes' top 30 above the screen", 16, 896, 30)
	OnScreen(1024, 768, function() Opened(784, -134, "no room, Recipes at half its size: 18 under its top", 72, 952, -116, 0.5) end)
	local w = World({ look = "slim" })
	w.Login()
	Recipes(w, 16, 896, -1070)
	w.PL.Show()
	local _, y, h = Spot(w, "Recipes' top at the screen's foot")
	T.eq(y, h.h - 1080, "Recipes' top at the screen's foot: the list ends there too")
end)

-- FAULT: the place looked for once a session; or at every draw; the left edge kept on the window's left.
T.case("P8.3 a draw doesn't move it, another look keeps it off Recipes, a new opening looks again; none of it is saved", function()
	local w = World({ look = "slim" })
	w.Login()
	local r = Recipes(w, 1024, 1904, -116)
	w.PL.Show()
	Stands(w, 776, -116, "left of Recipes")
	for _, look in ipairs({ "full", "grid", "slim" }) do
		w.Look(look)
		local x, y, h = Spot(w, look)
		T.ok(x + h.w == 1016 and y == -116, look .. ": its right edge stays 8 from Recipes")
	end
	Tab(w, "ah")
	rawset(r, "left", 16)
	w.PL.Refresh()
	T.run(1)
	Stands(w, 776, -116, "Recipes moved, the list drawn again: it stays")
	w.PL.Hide()
	Unsaved(w, "shut")
	w.PL.Show()
	Stands(w, 904, -116, "opened again: beside Recipes as it is now")
	w.PL.Hide()
	r:Hide()
	w.PL.Show()
	Stands(w, 1152, -270, "opened with Recipes shut")
	w.PL.Hide()
	Unsaved(w, "after all of it")
	-- (Only a drag saves.)
	w.PL.Show()
	Unlock(w)
	Unsaved(w, "unlocked")
	T.ok(Drag(w, 300, 500), "dragged")
	T.ok(w.db.pinned.x == 300 and w.db.pinned.y == 500 + Holder(w).h - 1080, "the drag saves its place")
end)

-- FAULT: LOW; Raise before Show; no Raise at login; a saved place moved off Recipes; a raise at every draw.
Skins(function(look, blizzard, what)
	T.case("P8.4 " .. what .. ": a saved place under Recipes is kept, and it opens there in front; raised by opening and a press alone", function()
		local w = World({ look = look, blizzard = blizzard, account = { x = 300, y = -200 } })
		w.Login()
		Recipes(w, 16, 896, -116)
		local before = 0
		for round = 1, 3 do
			w.PL.Show()
			T.run(1)
			local at = what .. ", opening " .. round
			local h = Stands(w, 300, -200, at)
			T.eq(h.strata, "MEDIUM", at .. ": its layer")
			T.eq(rawget(h, "toplevel"), true, at .. ": a toplevel frame")
			T.ok((rawget(h, "raised") or 0) > before and rawget(h, "raisedShown"), at .. ": raised once shown")
			before = h.raised
			w.PL.Refresh()
			T.run(1)
			T.eq(h.raised, before, at .. ": a draw doesn't raise it")
			w.PL.Hide()
			T.ok(w.db.pinned.x == 300 and w.db.pinned.y == -200, at .. ": the saved place untouched")
		end
		w.PL.Show()
		Tab(w, "ah")
		local h = Holder(w)
		for name, o in pairs({ ["the list itself"] = h, ["a row"] = Rows(w)[HIDE].frame, ["a tab"] = TabButton(w, "ah"), ["the lock"] = Head(w, "Unpin") }) do
			before = h.raised
			T.ok(o.scripts.OnMouseDown, name .. ": a press is heard")
			o.scripts.OnMouseDown(o, "LeftButton")
			T.ok(h.raised > before, name .. ": a press raises it")
		end
		T.run(1)
		local next = w.Again({ pinned = { shown = true } })
		T.run(1)
		h = Stands(next, 300, -200, what .. ", open at login")
		T.ok(h.strata == "MEDIUM" and rawget(h, "raised"), what .. ", open at login: raised")
	end)
end)

-- FAULT: Headroom left out; its room 0; not looked at again after a press.
T.case("P8.5 raised to the highest level there is, 10000: it stands at 9960, its own frames above that", function()
	local follow = GAME.levelsFollow
	GAME.levelsFollow = true
	local good, err = pcall(function()
		for _, look in ipairs(LOOKS) do
			local w = World({ look = look })
			w.Login()
			RAISE_TO = 10000
			local function Room(what)
				local h, n = Holder(w), 0
				T.eq(h.level, 9960, look .. ", " .. what .. ": its level, over Recipes' highest, 9800")
				for _, o in ipairs(Seen(h, function(f) return f ~= h and f.kind ~= "Texture" and f.kind ~= "FontString" end)) do
					n = n + 1
					T.ok(o.level > 9960 and o.level <= 10000, ("%s, %s: a %s of it at %s"):format(look, what, o.kind, tostring(o.level)))
				end
				T.ok(n > 5, look .. ", " .. what .. ": (its frames looked at: " .. n .. ")")
				return h
			end
			for round = 1, 2 do
				w.PL.Show()
				T.run(1)
				Room("opening " .. round)
				if round == 1 then w.PL.Hide() end
			end
			local h = Holder(w)
			local row = Rows(w)[CLOTH].frame
			row.scripts.OnMouseDown(row, "LeftButton")
			-- (The game's own raise of a pressed toplevel frame, after our script.)
			h:SetFrameLevel(10000)
			T.run(0.1)
			Room("a press")
		end
	end)
	GAME.levelsFollow, RAISE_TO = follow, nil
	if not good then error(err, 0) end
end)

-- The locked list's ground: it takes the mouse only while it lies over the shown Recipes window.
do
	-- The list's frame answers where its anchor puts it, as the game's does. (Opened once for it, and shut again.)
	local function Laid(w)
		w.PL.Show()
		local h = Laying(Holder(w))
		w.PL.Hide()
		return h
	end
	local function Script(o, name, ...)
		T.ok(type(o.scripts[name]) == "function", "(" .. name .. " is heard)")
		o.scripts[name](o, ...)
	end
	-- Recipes moved without a script of its own, as the Auction House's dock and Daylight UI's window room do: by its SetPoint. (Then
	-- a moment, as the list may look at the end of the frame.)
	local function MovedTo(r, left)
		rawset(r, "left", left)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, -116)
		T.run(0.1)
	end
	-- (The game's hooksecurefunc: the hook runs after the call.)
	local function Hooked(fn)
		local was = hooksecurefunc
		hooksecurefunc = function(t, name, hook)
			if type(t) ~= "table" then return end          -- (a global's name: not this list's)
			local old = t[name]
			t[name] = function(...)
				old(...)
				hook(...)
			end
		end
		local good, err = pcall(fn)
		hooksecurefunc = was
		if not good then error(err, 0) end
	end
	-- All that stands on a frame except its scripts, its methods and its anchors.
	local function State(f)
		local out = {}
		for k, v in pairs(f) do
			if type(v) ~= "function" and k ~= "scripts" and k ~= "points" then out[#out + 1] = tostring(k) .. "=" .. (type(v) == "table" and #v or tostring(v)) end
		end
		table.sort(out)
		return table.concat(out, " ")
	end

	-- FAULT: `Free()` alone; `<=` for `<`; nothing heard of a move; the ground left as it was by a fight.
	for _, fight in ipairs({ false, true }) do
		for _, look in ipairs(LOOKS) do
			T.case("P8.7 " .. look .. (fight and ", in a fight" or "") .. ": the ground takes the mouse only over the shown Recipes window, or unlocked", function() Hooked(function()
				local w = World({ look = look, account = { x = 300, y = -200 } })
				w.Login()
				local r = Recipes(w, 16, 896, -116)
				local h = Laid(w)
				FIGHT = fight
				local function Ground(want, what) T.eq(h:IsMouseEnabled(), want, what) end
				local function At(x, y, want, what)
					w.PL.Hide()
					w.db.pinned.x, w.db.pinned.y = x, y
					w.PL.Show()
					T.run(1)
					Ground(want, what)
				end
				At(300, -200, true, "over it")
				for _, at in pairs((Rows(w))) do T.ok(at.frame:IsMouseEnabled(), "a row takes the mouse") end
				r:Hide()
				Ground(false, "Recipes hidden")
				for _, at in pairs((Rows(w))) do T.ok(at.frame:IsMouseEnabled(), "a row still does") end
				r:Show()
				Ground(true, "shown again")
				MovedTo(r, 1000)
				Ground(false, "Recipes moved off")
				MovedTo(r, 16)
				Ground(true, "and back")
				rawset(r, "left", 1000)
				Script(r, "OnDragStop")
				Ground(false, "Recipes dragged off")
				rawset(r, "left", 16)
				Script(r, "OnDragStop")
				Ground(true, "and back by a drag")
				-- (40 high: it ends 156 down, the list starts 200 down.)
				r:SetSize(880, 40)
				rawset(r, "bottom", 1080 - 156)
				Script(r, "OnSizeChanged", 880, 40)
				Ground(false, "Recipes rolled up over it")
				r:SetSize(880, 560)
				rawset(r, "bottom", 1080 - 676)
				Script(r, "OnSizeChanged", 880, 560)
				Ground(true, "and unrolled")
				-- Edges: Recipes is 16 to 896 and 116 to 676 down, then 500 to 1380, then 400 to 960 down.
				At(896, -200, false, "its left edge on Recipes' right one")
				At(895, -200, true, "one unit over it")
				At(300, -676, false, "its top on Recipes' foot")
				At(300, -675, true, "one unit over the foot")
				rawset(r, "left", 500)
				At(500 - h.w, -200, false, "its right edge on Recipes' left one")
				At(501 - h.w, -200, true, "one unit over the left one")
				rawset(r, "left", 16)
				rawset(r, "bottom", 1080 - 960)
				At(300, h.h - 400, false, "its foot on Recipes' top")
				At(300, h.h - 401, true, "one unit over the top")
				r:Hide()
				Ground(false, "(off it)")
				Unlock(w)
				Ground(true, "unlocked: on, Recipes or not")
				Press(Head(w, "Pin"))
				Ground(false, "locked again")
				w.ns.Win.win = nil
				At(300, -200, false, "no Recipes window")
				FIGHT = false
				T.noErrors("the ground")
			end) end)
		end
	end

	-- FAULT: Recipes looked for only when the list opens; hooked anew at every draw; SetScript for HookScript; a hook in a fight.
	T.case("P8.8 Recipes made while the list is open: heard at its first draw; nothing but hooks on it, each once", function()
		Hooked(function()
			for _, fight in ipairs({ false, true }) do
				local at = fight and "the list opened in a fight" or "no fight"
				local w = World({ look = "slim", account = { x = 300, y = -200 } })
				w.Login()
				local h = Laid(w)
				local r, own, hooks, set
				local function Make()
					r, own, hooks, set = Recipes(w, 16, 896, -116), 0, {}, 0
					r.scripts.OnHide = function() own = own + 1 end
					local Hook = r.HookScript
					rawset(r, "HookScript", function(self, name, fn)
						hooks[name] = (hooks[name] or 0) + 1
						return Hook(self, name, fn)
					end)
					rawset(r, "SetScript", function() set = set + 1 end)
				end
				if fight then
					Make()
					r:Hide()
					own, FIGHT = 0, true
				end
				w.PL.Show()
				T.run(1)
				T.eq(h:IsMouseEnabled(), false, at .. ": no Recipes on the screen")
				if fight then
					T.eq(next(hooks), nil, at .. ": nothing hooked in it")
					FIGHT = false
					r:Show()
				else
					Make()
				end
				local before = State(r)
				w.ns.Window.Render()
				T.eq(h:IsMouseEnabled(), true, at .. ": Recipes drawn under the list")
				r:Hide()
				T.eq(h:IsMouseEnabled(), false, at .. ": hidden")
				T.eq(own, 1, at .. ": its own script still runs")
				r:Show()
				T.eq(h:IsMouseEnabled(), true, at .. ": shown")
				MovedTo(r, 1000)
				T.eq(h:IsMouseEnabled(), false, at .. ": moved off")
				MovedTo(r, 16)
				for _ = 1, 2 do
					w.ns.Window.Render()
					w.PL.Hide()
					w.ns.Window.Render()
					w.PL.Show()
					T.run(1)
				end
				T.eq(h:IsMouseEnabled(), true, at .. ": opened again")
				T.ok(next(hooks) ~= nil, at .. ": (it is hooked)")
				for name, n in pairs(hooks) do T.eq(n, 1, at .. ": " .. name .. " hooked once") end
				T.eq(set, 0, at .. ": no script of its own replaced")
				T.eq(State(r), before, at .. ": nothing else written on it")
				T.noErrors(at)
			end
		end)
	end)

	-- (Accepted by DDS-01: the side is the first look's. A wider one may stand over Recipes then, in front of it.)
	-- FAULT: the place looked for anew by a look; left past the screen's edge; the ground not looked at after it.
	T.case("P8.9 a wider look while open keeps the side, in front of Recipes; the next opening looks again", function()
		OnScreen(1024, 768, function()
			local w = World({ look = "slim" })
			w.Login()
			local r = Recipes(w, 16, 776, -116)
			r:SetFrameLevel(5000)
			local h = Laid(w)
			RAISE_TO = 9000
			local function Placed(x, y, over, what)
				Stands(w, x, y, what)
				T.eq(h:IsMouseEnabled(), over, what .. ": the ground")
				T.ok(h.strata == r.strata and h.level > r.level, what .. ": in front of Recipes")
			end
			w.PL.Show()
			T.run(1)
			Placed(784, -116, false, "slim, beside it")
			w.Look("full")
			Placed(734, -116, true, "full, over its edge")
			w.Look("slim")
			Placed(784, -116, false, "slim again")
			w.PL.Hide()
			w.Look("full")
			w.PL.Show()
			T.run(1)
			Placed(734, -152, true, "opened as the Full List")
			Unsaved(w, "all of it")
		end)
		RAISE_TO = nil
	end)

	-- ---- P9: dragged ------------------------------------------------------------------------------------------------
	-- (Owner's report of 2026-12-22 on the Recipes window; the list was dragged the same way. OWN.StartMoving loses a frame.)
	local FROM_X, FROM_Y = 600, -300
	-- The list open and unlocked at 600, 300 down, at this scale of its own. Answers its world and its frame.
	local function Loose(look, scale, more)
		local o = { look = look, pinned = { shown = true, tab = "ah", unlocked = true }, account = { x = FROM_X, y = FROM_Y } }
		for k, v in pairs(more or {}) do o[k] = v end
		local w = World(o)
		w.Login()
		local h = Laying(Holder(w), scale, true)
		w.PL.Refresh()
		T.run(1)
		return w, h
	end
	-- Where it lies on the screen, in the screen's units from its top left.
	local function At(h)
		local s, left, top = h:GetEffectiveScale(), h:GetLeft(), h:GetTop()
		T.ok(left and top and h:IsVisible(), "the list is on the screen")
		return left * s, top * s - UIParent.h
	end
	local function Lies(h, x, y, what, room)
		local gx, gy = At(h)
		T.ok(math.abs(gx - x) <= (room or 0.01) and math.abs(gy - y) <= (room or 0.01), ("%s: at %.2f, %.2f, not %.2f, %.2f"):format(what, gx, gy, x, y))
	end
	local function Grab(o)
		CURSOR, DOWN = { 700, 500 }, true
		o.scripts.OnDragStart(o, "LeftButton")
	end
	local function To(w, x, y)
		CURSOR = { 700 + x, 500 + y }
		Frame(w)
	end
	-- What still runs or listens because of a drag: the list's frames with an OnUpdate, and those that hear the mouse everywhere.
	local function Awake(w)
		local n = 0
		for i = w.from + 1, #ALL do
			local o = ALL[i]
			if o.scripts.OnUpdate then n = n + 1 end
			for _, e in ipairs({ "GLOBAL_MOUSE_UP", "GLOBAL_MOUSE_DOWN" }) do if EVENTS[e] and EVENTS[e][o] then n = n + 1 end end
		end
		return n
	end
	-- Let go, the mouse goes on: the list stays, and nothing of it runs.
	local function Rests(w, h, before, x, y, what)
		DOWN = false
		T.eq(Awake(w), before, what .. ": nothing runs or listens any more")
		CURSOR = { 20, 30 }
		for _ = 1, 3 do Frame(w) end
		Lies(h, x, y, what .. ", the mouse gone on", 1)
		T.ok(not rawget(h, "lost"), what .. ": never given to the game's own drag")
		T.noErrors(what)
	end

	-- FAULT: holder:StartMoving(); the travel not divided by the list's scale; the place saved in the list's own units.
	for _, scale in ipairs({ 0.7, 1, 1.2 }) do
		T.case("P9.1 scale " .. scale .. ": it goes just as far as the cursor, by itself and by a row, and the place is found again", function()
			for _, look in ipairs(LOOKS) do
				local w, h = Loose(look, scale)
				local before = Awake(w)
				Lies(h, FROM_X, FROM_Y, look .. ": opened at its saved place")
				for i, on in ipairs({ h, Rows(w)[HIDE].frame }) do
					local at, x, y = look .. (i == 1 and ", by itself" or ", by a row"), At(h)
					Grab(on)
					Lies(h, x, y, at .. ": grabbed, it stands")
					To(w, 130, 40)
					Lies(h, x + 130, y + 40, at .. ": right and up")
					To(w, -90, -75)
					Lies(h, x - 90, y - 75, at .. ": back past where it began, and down")
					T.eq(h:GetNumPoints(), 1, at .. ": one anchor")
					DOWN = false
					on.scripts.OnDragStop(on)
					T.run(1)
					Rests(w, h, before, x - 90, y - 75, at)
					T.ok(w.db.pinned.x == FROM_X - 90 * i and w.db.pinned.y == FROM_Y - 75 * i, ("%s: saved in the screen's units: %s, %s"):format(at,
						tostring(w.db.pinned.x), tostring(w.db.pinned.y)))
				end
				-- (Daylight UI's scale changed since: the same place on the screen.)
				Laying(h, 0.9, true)
				w.PL.Refresh()
				T.run(1)
				Lies(h, FROM_X - 180, FROM_Y - 150, look .. ": another scale", 1)
				local next = w.Again()
				T.eq(Place(next), ("TOPLEFT TOPLEFT %.1f %.1f"):format(FROM_X - 180, FROM_Y - 150), look .. ": the next login")
			end
		end)
	end

	-- FAULT: the travel added up from a place the edge had cut short (it sticks, or jumps when the cursor is back).
	for _, scale in ipairs({ 0.7, 1, 1.2 }) do
		T.case("P9.2 scale " .. scale .. ": off every edge and back, whole on the screen, under the cursor again at once", function()
			for _, look in ipairs(LOOKS) do
				local w, h = Loose(look, scale)
				for name, e in pairs({ right = { 5000, 0 }, left = { -5000, 0 }, top = { 0, 5000 }, foot = { 0, -5000 }, corner = { 5000, -5000 } }) do
					local at, x, y = look .. ", " .. name, At(h)
					Grab(h)
					To(w, e[1], e[2])
					local gx, gy = At(h)
					local wide, high = h.w * scale, h.h * scale
					T.ok(math.abs(gx - (e[1] > 0 and UIParent.w - wide or e[1] < 0 and 0 or x)) < 0.01
						and math.abs(gy - (e[2] < 0 and high - UIParent.h or e[2] > 0 and 0 or y)) < 0.01, ("%s: at the edge: %.2f, %.2f"):format(at, gx, gy))
					To(w, 12, -8)
					Lies(h, x + 12, y - 8, at .. ": back, it is under the cursor")
					To(w, e[1], e[2])
					DOWN = false
					h.scripts.OnDragStop(h)
					T.run(1)
					Lies(h, gx, gy, at .. ": let go there, it stays", 1)
					w.PL.Hide()
					w.db.pinned.x, w.db.pinned.y = FROM_X, FROM_Y
					w.PL.Show()
					T.run(1)
					T.noErrors(at)
				end
			end
		end)
	end

	-- FAULT: one way of letting go not heard (it goes on following the mouse); the watcher's OnUpdate left on; ended by its own press.
	for name, Let in pairs({
		["let go on it"] = function(_, h) DOWN = false h.scripts.OnDragStop(h) end,
		["let go elsewhere"] = function() DOWN = false Fire("GLOBAL_MOUSE_UP", "LeftButton") end,
		["another button"] = function() GAME.now = GAME.now + 1 Fire("GLOBAL_MOUSE_DOWN", "RightButton") end,
		["a release nobody told"] = function(w) DOWN = false Frame(w) end,
		["the list shut"] = function(w) w.PL.Hide() end,
		["another scale"] = function(w, h) Laying(h, 0.7, true) Frame(w) end,
	}) do
		for _, fight in ipairs({ false, true }) do
			local at = name .. (fight and ", in a fight" or "")
			T.case("P9.3 " .. at .. ": the drag ends there, the place is saved, nothing goes on running", function()
				local w, h = Loose("slim")
				local before = Awake(w)
				FIGHT = fight
				Grab(h)
				-- (The press that began it, heard in the same frame.)
				Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
				To(w, 100, 50)
				Lies(h, FROM_X + 100, FROM_Y + 50, at .. ": (dragged)")
				T.ok(Awake(w) > before, at .. ": (it watches while the button is down)")
				Let(w, h)
				T.run(1)
				if not w.PL.Shown() then
					T.eq(Awake(w), before, at .. ": shut, nothing runs")
					DOWN = false
					w.PL.Show()
					T.run(1)
				end
				Rests(w, h, before, FROM_X + 100, FROM_Y + 50, at)
				T.ok(math.abs(w.db.pinned.x - FROM_X - 100) <= 1 and math.abs(w.db.pinned.y - FROM_Y - 50) <= 1, at .. ": saved")
				FIGHT = false
			end)
		end
	end

	-- FAULT: arithmetic on a nil GetLeft; nil or 0 saved; the list left where the drag had it, with no place known.
	T.case("P9.4 no place to read, at the start or as it is let go: no error, nothing saved, back where it belongs", function()
		local READS = { "GetLeft", "GetRight", "GetTop", "GetBottom" }
		for _, saved in ipairs({ true, false }) do
			for _, start in ipairs({ true, false }) do
				local at = (start and "at the start" or "let go") .. (saved and ", a saved place" or ", none saved")
				local w, h = Loose("slim", nil, not saved and { account = {} } or nil)
				local before, home = Awake(w), Place(w)
				local function Blind() for _, name in ipairs(READS) do rawset(h, name, function() end) end end
				if start then Blind() end
				Grab(h)
				To(w, 100, 50)
				if not start then Blind() end
				DOWN = false
				h.scripts.OnDragStop(h)
				T.run(1)
				T.noErrors(at)
				Laying(h, nil, true)
				T.eq(Place(w), home, at .. ": back at its place")
				T.eq(Awake(w), before, at .. ": nothing runs")
				if saved then T.ok(w.db.pinned.x == FROM_X and w.db.pinned.y == FROM_Y, at .. ": the saved place untouched")
				else Unsaved(w, at) end
				T.ok(Drag(w, 640, 300), at .. ": and it can be dragged again")
			end
		end
	end)

	-- FAULT: the watcher started before the lock is asked.
	T.case("P9.5 locked: a drag neither moves it nor starts anything", function()
		for _, look in ipairs(LOOKS) do
			local w, h = Loose(look, nil, { pinned = { shown = true, tab = "ah" } })
			local before = Awake(w)
			for _, o in ipairs(Seen(h, function(f) return f.scripts.OnDragStart ~= nil end)) do
				Grab(o)
				T.eq(Awake(w), before, look .. ": nothing runs")
				To(w, 200, 100)
				Lies(h, FROM_X, FROM_Y, look .. ": it stands")
				DOWN = false
				if o.scripts.OnDragStop then o.scripts.OnDragStop(o) end
			end
			T.ok(w.db.pinned.x == FROM_X and w.db.pinned.y == FROM_Y, look .. ": its saved place untouched")
		end
	end)

	-- (A frame outside the window that hangs on it is one more thing the window's drag carries along.)
	-- FAULT: the frame that measured where Recipes is, anchored to it from the list, back again.
	T.case("P9.6 no frame of ours outside the Recipes window is anchored to it", function() Hooked(function()
		for _, look in ipairs(LOOKS) do
			local w = World({ look = look, account = { x = 300, y = -200 } })
			w.Login()
			local r = Recipes(w, 16, 896, -116)
			w.PL.Show()
			T.run(1)
			w.ns.Window.Render()
			MovedTo(r, 1000)
			MovedTo(r, 16)
			Unlock(w)
			T.ok(Drag(w, 640, 300), look .. ": (dragged)")
			local looked = 0
			for _, o in ipairs(ALL) do
				if not Under(o, r) then
					looked = looked + 1
					for _, p in ipairs(rawget(o, "points") or {}) do
						T.ok(type(p[2]) ~= "table" or not Under(p[2], r), ("%s: a %s of ours is anchored to the Recipes window by its %s"):format(look, o.kind, p[1]))
					end
				end
			end
			T.ok(looked > 20, look .. ": (frames looked at: " .. looked .. ")")
		end
	end) end)

	-- FAULT: `open` not asked in the hook on Recipes' SetPoint.
	T.case("P9.7 the dock moves Recipes: a locked list looks at its ground again, a shut one does nothing", function() Hooked(function()
		local w = World({ look = "slim", account = { x = 300, y = -200 } })
		w.Login()
		local r = Recipes(w, 16, 896, -116)
		local h = Laid(w)
		w.PL.Show()
		T.run(1)
		T.eq(h:IsMouseEnabled(), true, "over it")
		MovedTo(r, 1000)
		T.eq(h:IsMouseEnabled(), false, "moved off")
		MovedTo(r, 16)
		T.eq(h:IsMouseEnabled(), true, "and back")
		w.PL.Hide()
		T.run(1)
		local looks, later, After = 0, 0, C_Timer.After
		rawset(h, "EnableMouse", function() looks = looks + 1 end)
		for _, name in ipairs({ "GetLeft", "GetRight", "GetTop", "GetBottom" }) do
			rawset(r, name, function() looks = looks + 1 return 0 end)
		end
		C_Timer.After = function(...) later = later + 1 return After(...) end
		local good, err = pcall(function() for _, left in ipairs({ 1000, 16, 700, 300 }) do MovedTo(r, left) end end)
		C_Timer.After = After
		if not good then error(err, 0) end
		T.eq(looks, 0, "shut: neither Recipes nor its own ground looked at")
		T.eq(later, 0, "shut: nothing left for later")
	end) end)
end

-- FAULT: the setting's name without ns.Gold; the color over the whole line.
Skins(function(look, blizzard, what)
	T.case("P8.6 " .. what .. ": the empty Farm tab has the setting's name in gold, and only that", function()
		local w = World({ look = look, blizzard = blizzard, gather = false })
		w.Open()
		Tab(w, "farm")
		local found = Seen(Holder(w), function(o) return o.kind == "FontString" and PG.Plain(rawget(o, "textValue")):find("Nothing to farm", 1, true) ~= nil end)
		T.eq(#found, 1, "said once")
		T.eq(found[1].textValue, "Nothing to farm. |cffffd100Gather It Yourself|r is off.", "its words and color")
	end)
end)

return T.done()
