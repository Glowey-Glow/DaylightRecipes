-- A strip and its list on the screen: that everything they write is drawn OVER their backgrounds
-- and over the window they hang on (the first report from the game: "the text looks like it's
-- being written behind the frame"), and that the list's head (the profession tags, Check Prices)
-- stays small and never squeezes the rows (the same report: one row and a
-- half of eleven showing). Played on the plugin's real Doc.lua, so rows, chips and scroll frames are
-- frames with levels, with backgrounds made the way DaylightUI's shell makes them (a child frame
-- one level under its window when the window is dressed, its corner caps ten above:
-- DaylightUI/Style.lua:1019-1021, 1085-1087), and with the game carrying a frame's new level on to
-- its children both ways (GAME.levelsFollow), since nothing may hang on which it does.
-- The geometry is the report's: a 2160-line screen at Daylight UI's 0.64 (a UI space of 2133 x
-- 1200), Daylight UI's Auction House window (960 x 620) above the strip, eleven items of three
-- professions.
-- At the end, on the same Doc.lua: a row's sub line never has an amount broken across two lines (PP1).
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS ADDON_ROOT AuctionHouseFrame DaylightUIAuctionHouse UIParent
-- luacheck: globals GameTooltip IsShiftKeyDown IsModifiedClick wipe C_AuctionHouse C_AddOns
-- luacheck: read globals T Fire NewObj
local ns = NS
local Shop = ns.Shop

local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/Doc.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "Doc.lua not found")

function IsShiftKeyDown() return false end
function IsModifiedClick() return false end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
GameTooltip = NewObj("GameTooltip", "GameTooltip")

-- ---- backgrounds as DaylightUI makes them ---------------------------------------------------------
local function Shell(frame)
	if rawget(frame, "shell") then return end
	local s = NewObj("Frame", nil, frame)
	s.level = math.max(0, frame.level - 1)
	s.isShell = true
	s.over = NewObj("Frame", nil, s)
	s.over.level = frame.level + 10
	s.over.isShell = true
	rawset(frame, "shell", s)
end
ns.SkinWindow = function(frame, extra)
	rawset(frame, "skinExtra", extra or false)
	Shell(frame)
end
local plainButton = ns.API.Button
ns.API.Button = function(...)
	local b = plainButton(...)
	Shell(b)
	return b
end
local function Daylight()
	DaylightUI = { Style = { GetShell = function(f) return rawget(f, "shell") end },
		GetModule = function() return nil end }
end
Daylight()
C_AddOns.GetAddOnMetadata = function(addon, field)
	if addon == "DaylightUI" and field == "Version" then return "2.1.3" end
end

-- ---- the real Doc.lua for the strips' lists ---------------------------------------------------------
local ns2 = { ok = true, L = ns.L, Plural = ns.Plural, API = ns.API, Calc = ns.Calc, Pad = { Into = function() end },
	InsertLink = function() end }
local src = assert(io.open(ROOT .. "/Doc.lua", "r"))
assert(loadstring(src:read("*a"), "@Doc.lua"))("DaylightRecipes", ns2)
src:close()
-- (Shop.lua holds the Doc table it loaded with: the real functions go into that one. Item names
-- and "how long ago" stay the stand-in's: they need the game.)
for k, v in pairs(ns2.Doc) do
	if k ~= "ItemName" and k ~= "Ago" and k ~= "AgoLabel" and k ~= "Color" and k ~= "Hex" then ns.Doc[k] = v end
end

-- ---- the screen of the report ------------------------------------------------------------------
UIParent.w, UIParent.h = 2133, 1200
AuctionHouseFrame = NewObj("Frame", "AuctionHouseFrame")
AuctionHouseFrame.w, AuctionHouseFrame.h = 800, 538
AuctionHouseFrame.shown = false
NewObj("Frame", "DaylightUIAuctionHouse")
DaylightUIAuctionHouse.w, DaylightUIAuctionHouse.h = 960, 620
DaylightUIAuctionHouse.shown = false
GAME.npc = NewObj("Frame", "FakeNpcWindow")
GAME.npc.w, GAME.npc.h = 520, 540

local COOKING, FIRST_AID, LEATHER = 185, 129, 165
local NAMES = { [COOKING] = "Cooking", [FIRST_AID] = "First Aid", [LEATHER] = "Leatherworking" }
ns.Tips.LineName = function(line) return NAMES[line] or ("Prof " .. tostring(line)) end

local ahOpen = false
local function closeAH()
	if not ahOpen then return end
	ahOpen = false
	DaylightUIAuctionHouse.shown = false
	Fire("AUCTION_HOUSE_CLOSED")
end
-- Daylight UI's Auction House window with its foot `bottom` above the screen's, at level `level`.
local function openAH(bottom, level, left, width)
	closeAH()
	T.run(5)
	DaylightUIAuctionHouse.shown = true
	DaylightUIAuctionHouse.left, DaylightUIAuctionHouse.bottom = left or 16, bottom
	DaylightUIAuctionHouse.w = width or 960
	DaylightUIAuctionHouse.level = level or 2
	DaylightUIAuctionHouse.strata = "MEDIUM"
	ahOpen = true
	Fire("AUCTION_HOUSE_SHOW")
	T.run(2)
	-- (The stand-in frames don't work their place out from their anchors: the strip's foot is
	-- said here, 32 under the window's, and the strip drawn again for it.)
	local s = _G.DaylightRecipesAHStrip
	if s then
		s.left, s.bottom = left or 16, bottom - 32
		Fire("BAG_UPDATE_DELAYED")
		T.run(1)
	end
	return s
end
-- What the queue needs of an item for a profession (GAME.queue and GAME.queueBy together).
local function need(line, item, n)
	GAME.queue[item] = (GAME.queue[item] or 0) + n
	GAME.queueBy[line] = GAME.queueBy[line] or {}
	GAME.queueBy[line][item] = n
end
-- Only one profession's items left in the queue.
local function only(line)
	local keep = GAME.queueBy[line] or {}
	GAME.queue, GAME.queueBy = {}, {}
	for item, n in pairs(keep) do need(line, item, n) end
end
-- Eleven items of three professions in the queue, none with a price (all the Auction House's to list).
local function eleven()
	GAME.queue, GAME.queueBy, GAME.bags, GAME.removed, GAME.vendorPrice = {}, {}, {}, {}, {}
	for item, n in pairs({ [1001] = 48, [1002] = 20, [1003] = 12, [1004] = 5 }) do need(COOKING, item, n) end
	for item, n in pairs({ [2001] = 30, [2002] = 14, [2003] = 9 }) do need(FIRST_AID, item, n) end
	for item, n in pairs({ [3001] = 40, [3002] = 16, [3003] = 8, [3004] = 2 }) do need(LEATHER, item, n) end
	DaylightRecipesDB = { shop = { vendor = true, auction = true } }
end

-- ---- what must hold of the layers ---------------------------------------------------------------
local function frames(f, out)
	out = out or {}
	for _, kid in ipairs(rawget(f, "kids") or {}) do
		out[#out + 1] = kid
		frames(kid, out)
	end
	return out
end
-- Every frame on a window that is not a background: its contents.
local function contents(win, skip)
	local out = {}
	for _, f in ipairs(frames(win)) do
		local own, p = true, f
		while p and p ~= win do
			if rawget(p, "isShell") or p == skip then own = false end
			p = p.parent
		end
		if own then out[#out + 1] = f end
	end
	return out
end
local function sound(s, what, host)
	local list = s.list
	T.eq(s.strata, "HIGH", what .. ": the strip is a layer over its MEDIUM host's")
	for _, f in ipairs(frames(s)) do
		T.eq(f.strata, s.strata, what .. ": every frame of it is in that layer")
	end
	T.ok(not (s.strata == host.strata and s.level <= host.level), what .. ": never behind its host")
	-- Each window (the strip, the list) and each button: its background under it, its contents
	-- over the background, the background's caps over the contents.
	local function window(win, name, skip)
		local shell = rawget(win, "shell")
		T.ok(shell ~= nil, what .. ": " .. name .. " has one background")
		T.ok(shell.level < win.level, ("%s: %s is over its background (%d over %d)"):format(what, name, win.level, shell.level))
		local top = win.level
		for _, f in ipairs(contents(win, skip)) do
			T.ok(f.level > shell.level, ("%s: a frame on %s (level %d) is over its background (%d)"):format(what, name, f.level, shell.level))
			T.ok(f.level >= win.level, what .. ": and not under " .. name .. " itself")
			if f.level > top then top = f.level end
		end
		T.ok(shell.over.level > top, what .. ": " .. name .. "'s corner caps are over its contents")
		return top
	end
	local stripTop = window(s, "the strip", list)
	local listTop = window(list, "the list")
	T.ok(list.level > stripTop, what .. ": the list is over the strip and all that is on it")
	T.ok(rawget(list, "shell").level > stripTop, what .. ": its background too (it never hides behind the strip's)")
	for _, f in ipairs(frames(s)) do
		local shell = rawget(f, "shell")
		if shell and f ~= s and f ~= list then
			T.ok(shell.level < f.level, what .. ": a button is over its own background")
			T.ok(shell.level >= rawget(f.parent == list and list or s, "shell").level, what .. ": whose background is not under its window's")
		end
	end
	-- Rows are frames of the list's rows doc, chips of its head: there, and over the list.
	T.ok(#contents(list) >= 6, what .. ": the list's rows and chips are frames (" .. #contents(list) .. ")")
	return listTop
end

for _, follow in ipairs({ false, true }) do
	local how = follow and "levels carried on to children" or "levels not carried on"
	T.case("layers: everything written is over its background (" .. how .. ")", function()
		GAME.levelsFollow = follow
		eleven()
		local s = openAH(464, 2)
		T.ok(s and s:IsShown() and s.list:IsShown(), "the strip and its list are up")
		sound(s, "first shown", DaylightUIAuctionHouse)
		-- The window is clicked: the game raises a toplevel window's level.
		DaylightUIAuctionHouse.level = 500
		s.Check(s)
		sound(s, "the host raised to level 500", DaylightUIAuctionHouse)
		DaylightUIAuctionHouse.level = 0
		s.Check(s)
		sound(s, "the host at level 0", DaylightUIAuctionHouse)
		-- The list drawn again (a refresh; another list; a tag): rows and chips made anew.
		s.head.buttons = nil
		Fire("BAG_UPDATE_DELAYED")
		T.run(1)
		sound(s, "drawn again", DaylightUIAuctionHouse)
		need(COOKING, 1005, 3)
		need(COOKING, 1006, 4)
		Fire("BAG_UPDATE_DELAYED")
		T.run(1)
		sound(s, "two rows more", DaylightUIAuctionHouse)
		-- Shut and opened again.
		s.listButton:Click()
		s.listButton:Click()
		sound(s, "the list shut and opened", DaylightUIAuctionHouse)
		-- A host that is itself a dialog: the strip keeps that layer, well over the host.
		DaylightUIAuctionHouse.strata, DaylightUIAuctionHouse.level = "DIALOG", 30
		s.Check(s)
		T.eq(s.strata, "DIALOG", "a DIALOG host: the strip in its layer")
		T.ok(s.level > 30 + 20, "well over it")
		T.ok(rawget(s, "shell").level > 30, "its background over the host too")
		DaylightUIAuctionHouse.strata, DaylightUIAuctionHouse.level = "MEDIUM", 2
		closeAH()
		-- The vendor's strip, the same.
		GAME.vendorPrice = { [1001] = 5, [1002] = 5, [2001] = 5, [3001] = 5, [3002] = 5, [3003] = 5 }
		T.vendor({ { id = 1001, price = 5, stack = 1, max = 20 }, { id = 1002, price = 5, stack = 1, max = 20 },
			{ id = 2001, price = 5, stack = 1, max = 20 }, { id = 3001, price = 5, stack = 1, max = 20 },
			{ id = 3002, price = 5, stack = 1, max = 20 }, { id = 3003, price = 5, stack = 1, max = 20 } })
		T.run(1)
		sound(_G.DaylightRecipesBuyStrip, "the vendor's strip", GAME.npc)
		T.leave()
		GAME.levelsFollow = nil
	end)
end

-- ---- the head, and the rows it must leave -----------------------------------------------------------
-- The head's lines, from the chips' and the Check line's places in it.
local function headOf(s)
	local tops, right = {}, 0
	for _, f in ipairs(contents(s.head.scroll)) do
		local p = f.points and f.points[1]
		if f:IsShown() and p and p[1] == "TOPLEFT" and type(p[5]) == "number" and f.w > 0 and f.h > 0 then
			tops[-p[5]] = true
			right = math.max(right, (p[4] or 0) + f.w)
		end
	end
	local n = 0
	for _ in pairs(tops) do n = n + 1 end
	return n, right
end
-- How many whole rows the list shows: the rows' feet (the doc's marks) inside its rows area.
local function rowsVisible(s)
	local n = 0
	for _, y in ipairs(s.doc.marks) do
		if y <= s.list.h - s.listHead then n = n + 1 end
	end
	return n
end
-- Whether the rows area ends at a row's foot (or holds everything, foot and all).
local function wholeRows(s)
	local area = s.list.h - s.listHead
	if area >= s.doc.y then return true end
	for _, y in ipairs(s.doc.marks) do
		if y == area then return true end
	end
	return false
end

T.case("the report's screen: a head of two lines that never scrolls, and all eleven rows without a scroll bar", function()
	eleven()
	-- Check Prices can run (as at the owner's): it is the strip's button, not a line of the head.
	C_AuctionHouse = C_AuctionHouse or {}
	Fire("PLAYER_LOGIN")
	-- (Each row has its line under it now, 36 tall: eleven of them and the head need 620.)
	local s = openAH(620, 2)
	T.eq(s.rows, 1, "the strip is one row")
	T.eq(s.main.text:GetText(), "Check Prices", "with Check Prices beside List")
	local lines, right = headOf(s)
	T.eq(lines, 1, "the head is one line: the tags")
	T.ok(s.listHead <= 60, ("and at most 60 tall (%d): it was 126 of the list's 170"):format(s.listHead))
	T.ok(right <= 320 - 6, "nothing in it runs past the list's edge (" .. right .. ")")
	for _, f in ipairs(contents(s.head.scroll)) do
		T.ok(not (f.right and f.right.GetText and f.right:GetText() == "Check Prices"), "no Check Prices line in the head")
	end
	-- The head is a plain area: as tall as what is in it, nothing of it out of sight, no thumb, no wheel.
	T.eq(s.head.still, true, "the head is an area that never scrolls")
	T.eq(s.head.scroll.h, s.listHead, "as tall as its lines")
	T.eq(s.head.child.h, s.listHead, "and what is drawn in it is exactly that tall: nothing to scroll to")
	T.ok(not s.head.thumb:IsShown(), "it has no scroll bar")
	T.eq(s.head.scroll.enabledWheel, false, "and takes no wheel")
	-- The rows: all eleven, under the head, without a scroll bar.
	T.eq(s.listAt, "below", "588 under the strip: the list hangs under it")
	T.eq(#s.doc.marks, 11, "(eleven rows)")
	T.eq(rowsVisible(s), 11, "all eleven rows show: six is the least a list is given, not the most")
	T.eq(s.list.h, s.listHead + s.doc.y, "the list is as tall as its head and all its rows")
	T.ok(not s.doc.thumb:IsShown(), "so the rows have no scroll bar either")
	T.ok(620 - 32 - s.list.h >= 0, "all of it on the screen")
	local at = s.doc.scroll.points[1]
	T.ok(at[1] == "TOPLEFT" and at[2] == s.list and at[5] == -s.listHead, "the rows start under the head")
	T.ok(s.head.scroll ~= s.doc.scroll, "one area scrolls, the rows': the head is not part of it")
	closeAH()
end)

T.case("more rows than fit: the rows scroll, the list ends on a whole row, the head stays", function()
	eleven()
	local s = openAH(464, 2)
	local head = s.listHead
	-- Room under the strip for the head and 300 more: six two-line rows and more, not all eleven.
	DaylightUIAuctionHouse.bottom, s.bottom = head + 300 + 4 + 32, head + 300 + 4
	Fire("BAG_UPDATE_DELAYED")
	T.run(1)
	T.eq(s.listAt, "below", "the head and six rows fit under the strip: under it")
	local area = s.list.h - s.listHead
	T.ok(area <= 300, "no taller than the room (" .. area .. ")")
	T.ok(wholeRows(s), "the rows area ends at a row's foot: no row is cut through")
	T.ok(rowsVisible(s) >= 6 and rowsVisible(s) < 11, "six rows or more show, not all (" .. rowsVisible(s) .. ")")
	T.ok(s.doc.y > area, "the rest is reached by scrolling the rows")
	T.eq(s.head.scroll.h, s.listHead, "the head is as it was")
	T.eq(s.head.child.h, s.listHead, "with nothing of it to scroll")
	closeAH()
	-- Thirty rows and all the room in the world: sixteen at most, on a whole row.
	eleven()
	for i = 1, 19 do need(COOKING, 5000 + i, i) end
	s = openAH(1100, 2)
	T.eq(s.listAt, "below", "plenty of room")
	T.ok(wholeRows(s), "ends at a row's foot")
	T.ok(rowsVisible(s) >= 14 and rowsVisible(s) <= 16, "sixteen rows at the most (" .. rowsVisible(s) .. " of 30): a list is never a wall")
	closeAH()
end)

T.case("the window near the screen's foot: the list opens beside it, whole, never squeezed", function()
	eleven()
	local s = openAH(60, 2)
	T.eq(s.listAt, "right", "24 under the strip: beside the window, on its right")
	local at = s.list.points[1]
	T.ok(at[1] == "BOTTOMLEFT" and at[2] == DaylightUIAuctionHouse and at[3] == "BOTTOMRIGHT", "against the window's right edge")
	T.eq(at[5], 0, "its foot level with the window's")
	T.ok(rowsVisible(s) >= 6, "six rows or more show (" .. rowsVisible(s) .. ")")
	T.ok(60 + s.list.h <= 1200, "its top on the screen")
	-- Dragged up again: under the strip. (The strip follows a window that moves.)
	DaylightUIAuctionHouse.bottom, s.bottom = 464, 432
	s.Check(s)
	GAME.now = GAME.now + 1
	s.Check(s)
	T.run(1)
	T.eq(s.listAt, "below", "the window dragged up: the list is under the strip again")
	closeAH()
	-- A window as wide as the screen, near its foot: over the window's lower RIGHT corner.
	s = openAH(60, 2, 0, 2133)
	T.eq(s.listAt, "up", "no room under it or beside it: upward from the strip")
	at = s.list.points[1]
	T.ok(at[1] == "BOTTOMRIGHT" and at[2] == s and at[3] == "TOPRIGHT", "from the strip's top, at its right end")
	T.ok(s.list.level > s.level and s.list.strata == "HIGH", "over the strip and over the window it covers")
	T.ok(rowsVisible(s) >= 6, "six rows or more show (" .. rowsVisible(s) .. ")")
	closeAH()
	DaylightUIAuctionHouse.w = 960
end)

-- ---- the Auction House strip ------------------------------------------------------------------
-- Flush under the window's bottom right corner, as wide as its row needs, never wider than the
-- window (owner, 2026-12-15: "too wide" at the window's whole width; 2026-12-08 undone); the list
-- under it at the strip's whole width. One straight column.
local function underAll(s, host)
	local a = s.points[1]
	return #s.points == 1 and a[1] == "TOPRIGHT" and a[2] == host and a[3] == "BOTTOMRIGHT" and a[4] == 0
		and (s.w or 0) > 0 and s.w <= host.w
end
local function listUnder(s)
	local a, b = s.list.points[1], s.list.points[2]
	return a ~= nil and b ~= nil and a[1] == "TOPLEFT" and a[2] == s and a[3] == "BOTTOMLEFT"
		and b[1] == "TOPRIGHT" and b[2] == s and b[3] == "BOTTOMRIGHT"
end

T.case("the Auction House strip: under the window's corner as wide as its row, its list the same width under it", function()
	eleven()
	local s = openAH(464, 2)
	local host = DaylightUIAuctionHouse
	T.ok(s.compact, "a compact corner strip again (2026-12-15)")
	T.ok(underAll(s, host), "flush under the window's bottom right corner")
	T.ok(s.w < host.w, "narrower than the window: " .. tostring(s.w) .. " of " .. tostring(host.w))
	T.eq(s.rows, 1, "of one row: its count, cost, List and button fit it")
	T.eq(s.listAt, "below", "its list is under it")
	T.ok(listUnder(s), "at the strip's whole width: one straight column")
	T.eq(s.doc.fixed, s.list.w, "its rows drawn at the list's width")
	T.ok(s.lead:IsShown() and s.listButton:IsShown(), "the count and List show")
	-- The game's window (800 wide): the same.
	closeAH()
	DaylightUIAuctionHouse.shown = false
	AuctionHouseFrame.shown = true
	ahOpen = true
	Fire("AUCTION_HOUSE_SHOW")
	T.run(2)
	s = _G.DaylightRecipesAHStrip
	T.eq(s.host, AuctionHouseFrame, "the game's own window")
	T.ok(underAll(s, AuctionHouseFrame), "the same there: under its corner")
	T.ok(listUnder(s), "the list too")
	-- (Professionally Lost is part of Recipes now: no other addon's button hangs under that corner.)
	Fire("BAG_UPDATE_DELAYED")
	T.run(1)
	T.ok(not s.fit, "no step aside for Professionally Lost's old Scan Prices button")
	T.ok(underAll(s, AuctionHouseFrame), "still under the window")
	AuctionHouseFrame.shown = false
	ahOpen = true
	closeAH()
end)

T.case("the Auction House strip on a narrow window: as wide as the window, nothing cut", function()
	eleven()
	-- (A window only 300 wide: the row does not fit on one line.)
	local s = openAH(464, 2, 16, 300)
	T.eq(s.wide, 300, "as wide as the window, never wider")
	T.ok(s.lead:IsShown() and s.listButton:IsShown(), "the count and List still show")
	T.ok(s.rows >= 1 and s.h >= 32, "on as many rows as they need")
	closeAH()
	DaylightUIAuctionHouse.w = 960
end)

T.case("long tag names (German): the tags wrap whole, the rows keep their six", function()
	eleven()
	NAMES = { [COOKING] = "Kochkunst", [FIRST_AID] = "Erste Hilfe", [LEATHER] = "Lederverarbeitung" }
	local s = openAH(660, 2)
	local lines, right = headOf(s)
	T.ok(right <= 320 - 6, "no tag runs past the list's edge (" .. right .. ")")
	T.ok(lines <= 3, "a tag that does not fit takes a line more, no more than that (" .. lines .. ")")
	T.ok(rowsVisible(s) >= 6, "and the rows still show six or more (" .. rowsVisible(s) .. ")")
	T.eq(s.list.h, s.listHead + s.doc.y, "the head's extra line is the list's, not the rows': all eleven still show")
	T.eq(s.head.child.h, s.listHead, "and the taller head still has nothing to scroll")
	NAMES = { [COOKING] = "Cooking", [FIRST_AID] = "First Aid", [LEATHER] = "Leatherworking" }
	closeAH()
	-- One profession: no tags; the head is at most Check Prices.
	eleven()
	only(COOKING)
	s = openAH(464, 2)
	lines = headOf(s)
	T.ok(lines <= 1, "one profession: no tags in the head (Check Prices at most, where it can run): " .. lines)
	closeAH()
end)

-- 3.0.2: what opens over something is a solid box. The list is dressed solid (ns.SkinWindow's
-- extra.solid: a background of 1 whatever the opacity settings, test_solid.lua); the strip's bar
-- is not, and follows the window opacity.
T.case("3.0.2: the strip's list is dressed solid, its bar follows the window opacity", function()
	eleven()
	local s = openAH(464, 2)
	T.ok(s and s:IsShown() and s.list:IsShown(), "the strip and its list are up")
	local extra = rawget(s.list, "skinExtra")
	T.ok(type(extra) == "table" and extra.solid == true, "the list asks for a solid background")
	T.eq(rawget(s, "skinExtra"), false, "the strip's bar asks for nothing of its own: the window opacity")
	sound(s, "the solid list", DaylightUIAuctionHouse)
end)

T.case("a list without a head (the trainer's) has none", function()
	local mode, h = Shop.ListPlace(60, 400, 1000, 16, 700, 0)
	T.ok(mode == "below" and h == 60, "three rows and no head: as tall as its rows")
	mode, h = Shop.ListPlace(60, 400, 1000, 16, 700)
	T.ok(mode == "below" and h == 60, "the head not said: none")
end)

-- ---- a row's sub line: an amount is never broken across two lines ---------------------------------
-- (PP1, found by the lab's Spanish and Russian runs on the Profit page.) The game may end a line at any space, also inside
-- an amount. Where it would, Doc.lua's Whole puts a line break in place of the space before the amount; any other text
-- reaches the screen byte for byte. Played through D:Row, which makes every page's rows.
-- The words are the addon's own, the amounts made up. Measured as the lab does (Development/Tests/lab: wow.lua's TextW,
-- scenarios.lua's LinesOf): six units a letter, wrapped word by word. It is no font's measure.
-- On the code before (r.sub:SetText(o.sub)) fifteen of these fail: the first nine of the table, the row drawn again at
-- another width, and the five in every room. The other eight pass there too: they keep the repair off every other text.
do
	-- (A Korean letter counts as two, a coin's picture as none.)
	local function Width(text)
		text = tostring(text or ""):gsub("|T.-|t", "")
		text = text:gsub("[\195-\244][\128-\191]*", function(c) return #c > 2 and "##" or "?" end)
		return 6 * #text
	end
	-- The lines a text has in a room (0: no end to it): a new one at each line break in it, and where the next word is too wide.
	local function Lines(text, room)
		local out = {}
		for part in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
			local line
			for word in part:gmatch("[^ ]+") do
				local more = line and line .. " " .. word or word
				if line and room > 0 and Width(more) > room then
					out[#out + 1] = line
					line = word
				else
					line = more
				end
			end
			out[#out + 1] = line or ""
		end
		return out
	end
	local function OnOneLine(text, room, amount)
		for _, line in ipairs(Lines(text, room)) do
			if line:find(amount, 1, true) then return true end
		end
		return false
	end
	-- (mocks.lua answers nothing for a text's unbounded width and 14 for any height. Only this part's texts are measured: the
	-- strips' rows above keep mocks.lua's answers.)
	local plainText = ns.API.Text
	ns.API.Text = function(...)
		local fs = plainText(...)
		rawset(fs, "GetUnboundedStringWidth", function(self) return Width(self.textValue) end)
		rawset(fs, "GetStringHeight", function(self) return 14 * #Lines(self.textValue, self.w) end)
		return fs
	end
	-- A page of one row with an icon: draw(width, sub) answers the row. (Its sub line has the page's width less 50.)
	local function Page()
		local d = ns2.Doc.New(NewObj("Frame"))
		return function(width, sub)
			d.scroll:SetWidth(width)
			d:Begin()
			local r = d:Row({ icon = "icon", left = "A Row", right = "1c", sub = sub })
			d:Finish()
			return r
		end
	end
	-- (The row's height: its name on one line, n lines under it. D:Row's 3 + 14 + 3 + 14 n + 4.)
	local function High(n) return 24 + 14 * n end

	local AMOUNT, OTHER, BIG, COIN = "12g 34s 56c", "65g 43s 21c", "1,234,567g 89s 12c", "40c"
	-- (The same amount in coin pictures: the game's, GOLD_AMOUNT_TEXTURE and the other two; Daylight UI's, its CoinIcon.)
	local function Coins(art, gold, silver, copper) return ("12" .. art .. " 34" .. art .. " 56" .. art):format(gold, silver, copper) end
	local GAME_COINS = Coins("|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t", "Gold", "Silver", "Copper")
	local DUI_COINS = Coins("|TInterface\\AddOns\\DaylightUI\\Media\\coin-%s.png:0:0:0:0:64:64:-4:60:0:64|t", "gold", "silver", "copper")
	local EN = "Profit If All Sell (Estimate) · Total Crafting Estimate"
	local ES = "Beneficio si todo se vende (estimado) · Coste total de creación (estimado)"
	-- (With the letters the Korean client has for the three coins.)
	local KO, KO_AMOUNT = "모두 팔릴 때 이익 (추정) · 총 제작 비용", "12골 34실 56코"
	local TWO = "Total Vendor Price: " .. AMOUNT .. " · Total AH Estimate:"
	local MORE = " · First Make Part A x 12, Part B x 3, Part C x 45"

	-- { what it shows, the page's width, the text, the text on the screen (false: as given), its amounts, its lines }
	for _, c in ipairs({
		{ "Spanish, 299 wide: the break before 12g", 299, ES .. " " .. AMOUNT, ES .. "\n" .. AMOUNT, { AMOUNT }, 3 },
		{ "English, 420 wide: the break before 12g", 420, EN .. " " .. AMOUNT, EN .. "\n" .. AMOUNT, { AMOUNT }, 2 },
		{ "the game's coin pictures, 420 wide: the same break", 420, EN .. " " .. GAME_COINS, EN .. "\n" .. GAME_COINS, { GAME_COINS }, 2 },
		{ "Daylight UI's coin pictures, 420 wide: the same break", 420, EN .. " " .. DUI_COINS, EN .. "\n" .. DUI_COINS, { DUI_COINS }, 2 },
		{ "one unit short of one line (457): the break", 457, EN .. " " .. AMOUNT, EN .. "\n" .. AMOUNT, { AMOUNT }, 2 },
		{ "two amounts, 420 wide: one break, before the second", 420, TWO .. " " .. OTHER, TWO .. "\n" .. OTHER, { AMOUNT, OTHER }, 2 },
		{ "words after the amount, 420 wide: the row a line taller", 420, EN .. " " .. AMOUNT .. MORE, EN .. "\n" .. AMOUNT .. MORE, { AMOUNT }, 3 },
		{ "Korean, 380 wide: the break before the amount", 380, KO .. " (추정) " .. KO_AMOUNT, KO .. " (추정)\n" .. KO_AMOUNT, { KO_AMOUNT }, 2 },
		{ "Korean, 299 wide: a break where the line before the amount ends", 299, KO .. " (추정) " .. KO_AMOUNT, KO .. "\n(추정) " .. KO_AMOUNT, { KO_AMOUNT }, 2 },
		{ "English, 299 wide: the amount whole on the second line, as given", 299, EN .. " " .. AMOUNT, false, { AMOUNT }, 2 },
		{ "English, 400 wide: the whole amount on the next line by itself, as given", 400, EN .. " " .. AMOUNT, false, { AMOUNT }, 2 },
		{ "an exact fit on one line (458), as given", 458, EN .. " " .. AMOUNT, false, { AMOUNT }, 1 },
		{ "a large amount, 299 wide, as given", 299, EN .. " " .. BIG, false, { BIG }, 2 },
		{ "one coin, 299 wide, as given", 299, EN .. " " .. COIN, false, { COIN }, 2 },
		{ "one coin, 400 wide: on the next line by itself, as given", 400, EN .. " " .. COIN, false, { COIN }, 2 },
		{ "numbers that are no amount, 299 wide, as given", 299, "In Bank 3 · In Mail 40 · Buy From Vendor 12 · Buy On AH 25", false, {}, 2 },
	}) do
		local what, width, text, shown, amounts, lines = c[1], c[2], c[3], c[4] or c[3], c[5], c[6]
		T.case("a row's sub line: " .. what, function()
			local r = Page()(width, text)
			T.eq(r.sub.w, width - 50, "(the room its sub line has)")
			for _, amount in ipairs(amounts) do T.ok(OnOneLine(r.sub:GetText(), r.sub.w, amount), amount .. " is whole on one line") end
			T.eq(r.sub:GetText(), shown, "the text on the screen")
			T.eq(r.h, High(lines), "the row is as tall as its lines")
		end)
	end

	T.case("a row's sub line: the same row drawn again at another width is laid out anew", function()
		local draw = Page()
		local r = draw(200, EN .. " " .. AMOUNT)
		T.eq(r.sub:GetText(), EN .. "\n" .. AMOUNT, "English, 200 wide: the break before 12g")
		T.eq(r.h, High(4), "four lines")
		T.ok(draw(299, EN .. " " .. AMOUNT) == r, "(the same row)")
		T.eq(r.sub:GetText(), EN .. " " .. AMOUNT, "299 wide: as given, no break left in it")
		T.eq(r.h, High(2), "two lines")
		T.eq(draw(200, ES .. " " .. AMOUNT).sub:GetText(), ES .. " " .. AMOUNT, "Spanish, 200 wide: as given")
		T.eq(draw(299, ES .. " " .. AMOUNT).sub:GetText(), ES .. "\n" .. AMOUNT, "299 wide: the break before 12g")
	end)

	T.case("a row's sub line: none, an empty one, and a text whose width is not known", function()
		local draw = Page()
		local r = draw(299, nil)
		T.ok(not r.sub:IsShown(), "none: no second line")
		T.eq(r.h, 21, "and no room kept for one")
		r = draw(299, "")
		T.ok(r.sub:IsShown(), "an empty one is drawn")
		T.eq(r.sub:GetText(), "", "as given")
		rawset(r.sub, "GetUnboundedStringWidth", function() end)
		T.eq(draw(420, EN .. " " .. AMOUNT).sub:GetText(), EN .. " " .. AMOUNT, "no answer for the width: as given, no error")
	end)

	-- Every room, by whole letters (between two of them nothing changes): from the longest amount's own length to past the whole text's.
	for _, c in ipairs({
		{ "English", 11, EN .. " " .. AMOUNT, { AMOUNT } },
		{ "Spanish", 11, ES .. " " .. AMOUNT, { AMOUNT } },
		{ "a large amount", 18, EN .. " " .. BIG, { BIG } },
		{ "two amounts", 11, TWO .. " " .. OTHER, { AMOUNT, OTHER } },
		{ "words after the amount", 11, EN .. " " .. AMOUNT .. MORE, { AMOUNT } },
	}) do
		local what, least, text, amounts = c[1], c[2], c[3], c[4]
		T.case("a row's sub line in every room from " .. least .. " to 120 letters, " .. what .. ": no amount broken, nothing else changed", function()
			local draw = Page()
			local function AllWhole(said, room)
				for _, amount in ipairs(amounts) do
					if not OnOneLine(said, room, amount) then return false end
				end
				return true
			end
			local split, broken, changed, wrong = 0, {}, {}, {}
			for letters = least, 120 do
				local room = 6 * letters
				local r = draw(room + 50, text)
				local said, wasWhole = r.sub:GetText(), AllWhole(text, room)
				if not wasWhole then split = split + 1 end
				if not AllWhole(said, room) then broken[#broken + 1] = letters end
				if said ~= text and (wasWhole or said:gsub("\n", " ") ~= text) then changed[#changed + 1] = letters end
				if r.h ~= High(#Lines(said, room)) then wrong[#wrong + 1] = letters end
			end
			T.ok(split > 0, "(rooms in which the text as given has a broken amount: " .. split .. ")")
			T.eq(table.concat(broken, " "), "", "rooms in which an amount is broken")
			T.eq(table.concat(changed, " "), "", "rooms in which the text is changed and need not be")
			T.eq(table.concat(wrong, " "), "", "rooms in which the row is not as tall as its lines")
		end)
	end
	ns.API.Text = plainText
end

return T.done()
