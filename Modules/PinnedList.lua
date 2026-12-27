-- Glowey's Recipes: the pinned list. A small list on the screen with what the whole queue still takes, by where it comes
-- from (Farm, Vendor, AH), open while the player farms. Contract: CLAUDE_TEAM/PINNED_LIST_PLAN.md, part "Now".
-- The numbers are LookViews.Materials' and LookViews.Card's, the Queue tab's own.
--   PinnedList.Toggle() / Show() / Hide() / Shown()
--   PinnedList.SetLook()          drawn again in the look now set (pinnedLook: full, slim, grid)
--   PinnedList.Refresh()          something it shows may have changed: nothing while shut, else one draw in half a second
--   PinnedList.ItemArrived(id)    an item's data came: drawn again only when a row waits for it
--   PinnedList.View()             nil before the character is known, else { tabs = { farm, vendor, ah }, total, count }
--   PinnedList.Button(d, y)       the Pop Out List button at the right edge of a page's doc, y down; the doc doesn't move
-- For display only: no row opens, casts or buys anything, nothing on it is secure, so it is the same in a fight.
-- Saved: Store.Slot("pinned"), a character's { shown, tab, unlocked, rolled }; Store.Slot("pinned", true), the account's
-- { x, y (its top left corner from the screen's, in UIParent's units), w, h (the Full List's), cols (the Icon Grid's) }.
-- Without x and y it opens beside the Recipes window (Beside); a place is saved only by a drag. It opens in front (Front).
local ADDON, ns = ...
if not ns.ok then return end
-- luacheck: read globals GetCursorPosition
local L, API, Doc = ns.L, ns.API, ns.Doc
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil

local Pinned = {}
ns.PinnedList = Pinned

-- (Without Daylight UI: the game's own look, whatever look the addon's windows have. DDS-01's ruling.)
local GAME = ns.standalone == true

local TABS = { "farm", "vendor", "ah" }
local TITLES = { farm = L["Farm"], vendor = L["Vendor"], ah = L["AH"] }
local LANE_TAB = { gather = "farm", vendor = "vendor", ah = "ah", none = "ah" }
local LOOKS = { full = true, slim = true, grid = true }

local EVERY, SOON = 0.5, 0.2              -- seconds between two draws; from a change to its draw (the bags are read by then)
local SLIM_W, SLIM_MOST = 240, 300        -- the Slim Tracker's width; how tall its rows may stand before they scroll
local SLOT, STEP, GRID_LINES = 34, 38, 6  -- a slot, a slot with its gap, lines before they scroll
local GAP = 8                             -- between the list and the Recipes window it opens beside
local LEVEL_ROOM = 40                     -- how far under the highest frame level it stays, for its own frames
local EDGE = GAME and { full = { 12, 10, 4, 8 }, slim = { 6, 8, 4, 5 }, grid = { 12, 10, 4, 8 } }    -- left, right, top, bottom
	or { full = { 8, 10, 6, 6 }, slim = { 6, 8, 4, 5 }, grid = { 10, 10, 6, 8 } }

local open = false       -- on the screen
local holder             -- the one frame with the place; a child frame for each look in `views`
local views = {}
local kept               -- the view last read: a tab, a look or a size is drawn from it without reading again
local last, pending = 0, false
local drag, late         -- a move or a resize under way; a change that came meanwhile
local hover              -- the row the mouse is on
local buttons = setmetatable({}, { __mode = "k" })     -- the pages' Pop Out List buttons

-- ---------------------------------------------------------------------------------------------
-- What is saved
-- ---------------------------------------------------------------------------------------------

local function Mine() return ns.Store and ns.Store.Slot and ns.Store.Slot("pinned") or nil end
local function Account() return ns.Store and ns.Store.Slot and ns.Store.Slot("pinned", true) or nil end

local function Save(key, value)
	local s = Mine()
	if s then s[key] = value end
end

local function Is(key)
	local s = Mine()
	return s ~= nil and s[key] == true
end
local function Free() return Is("unlocked") end

local function TabNow()
	local s = Mine()
	return s and TITLES[s.tab or ""] and s.tab or "farm"
end

local function LookNow()
	local look = ns.Get("pinnedLook")
	return LOOKS[look or ""] and look or "slim"
end

local function Number(v) return type(v) == "number" and v == v end
local function Between(v, lo, hi, other)
	if not Number(v) then return other end
	return max(lo, min(hi, v))
end
local function Width(w) return Between(w, 240, 480, 290) end
local function Height(h) return Between(h, 160, 700, 270) end
local function Columns(n) return floor(Between(n, 6, 10, 6)) end

-- ---------------------------------------------------------------------------------------------
-- The figures
-- ---------------------------------------------------------------------------------------------

-- Where one with nothing to get now (all held, taken off the list, or an alt's to gather: its card says who) usually comes from.
local function Usual(itemID)
	if ns.Pages.Gatherable(itemID) then return "farm" end
	local _, kind = ns.Calc.Unit(itemID)
	return kind == "vendor" and "vendor" or "ah"
end

function Pinned.View()
	local V = ns.LookViews
	local mats = V and V.Materials and V.Materials(nil, nil, "queue") or nil
	if not mats then return nil end
	local out, seen = { tabs = {}, total = mats.total, count = mats.count }, {}
	for _, key in ipairs(TABS) do out.tabs[key], seen[key] = { rows = {}, left = 0, units = 0 }, {} end
	local function Add(key, m, lane, units, copper, withAH)
		local e = seen[key][m.itemID]
		if e then
			-- (For sale in part: the Auction House's and what has no price, one row.)
			e.units = e.units + units
			if copper then e.copper = (e.copper or 0) + copper end
			return
		end
		-- (own: its first lane's units alone, those its words name the place of.)
		e = { itemID = m.itemID, need = m.need, held = m.held, units = units, own = units, copper = copper, done = m.done == true,
			m = m, lane = lane, withAH = withAH }
		seen[key][m.itemID] = e
		table.insert(out.tabs[key].rows, e)
	end
	for _, lane in ipairs(mats.lanes) do
		local key = LANE_TAB[lane.key]
		local tab = out.tabs[key]
		tab.units = tab.units + lane.units
		if lane.copper then tab.copper = (tab.copper or 0) + lane.copper end
		for _, r in ipairs(lane.rows) do
			if key ~= "farm" and not r.copper and not r.withAH then tab.bare = true end
			Add(key, r.m, lane.key, r.units, r.copper, r.withAH)
		end
	end
	for _, m in ipairs(mats.rest) do Add(Usual(m.itemID), m, nil, m.left) end
	for _, m in ipairs(mats.done) do Add(Usual(m.itemID), m, nil, 0) end
	for key, tab in pairs(out.tabs) do
		for _, e in ipairs(tab.rows) do
			if e.lane then e.card = V.Card(e.m, e.lane, e.units, e.copper, e.withAH) else e.card = V.Card(e.m) end
			e.fill = e.card.held
			e.estimate = key == "ah" and e.copper ~= nil
			if not e.done then tab.left = tab.left + 1 end
		end
		table.sort(tab.rows, function(a, b)
			if a.done ~= b.done then return b.done end
			if a.need ~= b.need then return a.need > b.need end
			return a.itemID < b.itemID
		end)
		-- (Only a part has a price: its name says so.)
		local known = tab.bare and tab.copper ~= nil
		if key == "farm" then
			tab.label = L["Total to Gather"]
		elseif key == "vendor" then
			tab.label = known and L["Known Cost"] or L["Total Vendor Price"]
		else
			tab.label = known and L["Known Cost Estimate"] or L["Total AH Estimate"]
		end
	end
	return out
end

-- What a row says besides its count: this tab's part of a material from two places, why it has no price, its price, then
-- the card's own words (what is in the bank, an alt's, a price's age).
local function WordsOf(e, tab)
	local c, out = e.card, {}
	if e.lane and e.units ~= e.need - e.held then
		if tab == "farm" then
			out[1] = L["Need %d More"]:format(e.units)
		else
			-- (Nothing priced: no place to name, but the Auction House when it is sold out there.)
			local kind = e.lane
			if kind == "none" then kind = c.word == L["Sold Out"] and "ah" or nil end
			out[1] = ns.Pages.BuyWord(kind, e.own)
		end
	end
	if c.word and (e.lane == "none" or (e.done and c.word == L["In Bags"])) then out[#out + 1] = c.word end
	if c.price and not c.said then out[#out + 1] = c.price end
	for _, text in ipairs(c.parts or {}) do out[#out + 1] = text end
	return out
end

-- How old the prices are, as Pages.Prices says it, without its button. Then whether they are old.
local function PriceAge()
	local P, X = ns.Prices, ns.Sources and ns.Sources.External and ns.Sources.External()
	if ns.Get("useAH") ~= true then return nil end
	if X then return L["Auction House prices from %s."]:format(X.name), false end
	if not P or (P.Mogul and P.Mogul()) then return nil end
	local stale = ns.Calc.STALE or 86400
	if P.Daylight and P.Daylight() then
		local at = P.DaylightAt and P.DaylightAt()
		if at then return L["Auction House prices from Daylight UI, read %s."]:format(Doc.Ago(at)), time() - at > stale end
	end
	local at = P.LastScan and P.LastScan()
	if at then return L["Auction House prices from your scan %s."]:format(Doc.Ago(at)), time() - at > stale end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Colors, texts, tooltips
-- ---------------------------------------------------------------------------------------------

-- (The game's own: gold titles and labels, white values. GloweyLib Host.lua's GAME_INK.)
local INKS = { TITLE = { 1, 0.82, 0 }, LABEL = { 1, 0.82, 0 }, ACCENT = { 1, 0.82, 0 }, VALUE = { 1, 1, 1 }, TEXT = { 0.9, 0.9, 0.9 },
	OFF = { 0.6, 0.6, 0.6 }, GOOD = { 0.1, 1, 0.1 }, WARN = { 1, 0.5, 0.25 } }
local function Ink(name)
	local c = GAME and INKS[name]
	if c then return c[1], c[2], c[3] end
	return Doc.Color(name)
end

-- A text wrapped at w, set at x, y of its frame; answers its height.
local function Write(fs, text, ink, x, y, w)
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", fs:GetParent(), "TOPLEFT", x, -y)
	fs:SetWordWrap(true)
	fs:SetWidth(max(20, w))
	fs:SetText(Doc.Whole(fs, text, max(20, w)))
	fs:SetTextColor(Ink(ink))
	fs:Show()
	return ceil(fs:GetStringHeight() or 0)
end
local function Wide(fs, text)
	fs:SetText(text)
	return ceil(fs:GetUnboundedStringWidth() or 0)
end
local function Count(e) return ("%d / %d"):format(e.held, e.need) end
-- (A finished one is green all over: its name without the quality's color.)
local function NameOf(e, d)
	local name, icon = Doc.ItemName(e.itemID, d)
	if e.done then name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
	return name, icon
end

local function ShowTip(r)
	local e = r.entry
	if not e then return end
	GameTooltip:SetOwner(r, "ANCHOR_NONE")
	pcall(Doc.ItemTip(e.itemID), GameTooltip)
	GameTooltip:AddLine(Count(e), Ink(e.done and "GOOD" or "VALUE"))
	for _, text in ipairs(WordsOf(e, r.tab)) do
		local cr, cg, cb = Ink("TEXT")
		GameTooltip:AddLine(text, cr, cg, cb, true)
	end
	GameTooltip:Show()
	if ns.Tips and ns.Tips.PlaceItem then ns.Tips.PlaceItem(GameTooltip, r) end
end

-- A button of the head: its name, and a line on what it is for.
local function ButtonTip(b, title, text)
	GameTooltip:SetOwner(b, "ANCHOR_NONE")
	GameTooltip:SetText(title, Ink("TITLE"))
	if text then
		local cr, cg, cb = Ink("TEXT")
		GameTooltip:AddLine(text, cr, cg, cb, true)
	end
	GameTooltip:Show()
	if ns.Host and ns.Host.PlaceTip then ns.Host.PlaceTip(GameTooltip, b) end
end
local function TipOff(b) if GameTooltip:IsOwned(b) then GameTooltip:Hide() end end

-- ---------------------------------------------------------------------------------------------
-- Its place and size: dragged only while unlocked
-- ---------------------------------------------------------------------------------------------

local Draw, Render

-- (One UIParent unit in the holder's own: with Daylight UI its global scale is on the holder.)
local function Scale()
	local ui, own = UIParent:GetEffectiveScale(), holder:GetEffectiveScale()
	if not (Number(ui) and Number(own)) or ui <= 0 or own <= 0 then return 1 end
	return ui / own
end

-- The Recipes window on the screen, in UIParent's units: its left and right edge and its top from the screen's top (0 or
-- less); nil while it is shut. What hangs off its sides (the Blizzard Layout's side tabs) counts: its clamp insets have it.
-- bar: its title bar's height, with the close button in it. high, low: its top and bottom with what hangs off them (page
-- tabs), y as top's; low is nil when not known.
local function RecipesBox()
	local win = ns.Win and ns.Win.win
	if not (win and win:IsShown()) then return nil end
	local ui, own, roof = UIParent:GetEffectiveScale(), win:GetEffectiveScale(), UIParent:GetTop()
	local left, right, top = win:GetLeft(), win:GetRight(), win:GetTop()
	if not (Number(ui) and Number(own) and Number(roof) and Number(left) and Number(right) and Number(top)) or ui <= 0 then return nil end
	local inL, inR, inT, inB = win:GetClampRectInsets()
	local s, bottom = own / ui, win:GetBottom()
	return { left = (left + min(0, inL or 0)) * s, right = (right + max(0, inR or 0)) * s, top = top * s - roof,
		bar = (ns.WinState and ns.WinState.HEADER or 36) * s, high = (top + max(0, inT or 0)) * s - roof,
		low = Number(bottom) and (bottom + min(0, inB or 0)) * s - roof or nil }
end

-- Where the list opens without a saved place (pure; UIParent's units, y down from the screen's top as a negative number).
-- box: RecipesBox(); w: the list's width; sw, sh: the screen's. { x, y }, or { right, y } on the window's left: its right
-- edge stays there when another look is wider. No room on either side: over the window, as far right as the screen goes and
-- under its title bar, so its close button stays free. (Place keeps it on the screen, over the title bar if it must.)
local function Beside(box, w, sw, sh)
	if not box then return { x = floor(sw * 0.6), y = -floor(sh * 0.25) } end
	local x, y = ceil(box.right) + GAP, floor(box.top + 0.5)
	if x + w <= sw then return { x = x, y = y } end
	local left = floor(box.left) - GAP
	if left - w >= 0 then return { right = left, y = y } end
	return { x = x, y = floor(box.top - box.bar) }
end

-- Whether the list lies over the shown Recipes window. (Edges that only touch don't.)
local function Over()
	local box = RecipesBox()
	local left, right, top, bottom, roof = holder:GetLeft(), holder:GetRight(), holder:GetTop(), holder:GetBottom(), UIParent:GetTop()
	if not (box and box.low and Number(left) and Number(right) and Number(top) and Number(bottom) and Number(roof)) then return false end
	local k = Scale()
	return left / k < box.right and right / k > box.left and top / k - roof > box.low and bottom / k - roof < box.high
end

-- Locked, only the rows and the buttons take the mouse and the rest is the world's; but over the Recipes window the ground
-- takes it too, so no press reaches a button under the list. (The holder is never protected: a fight blocks none of this.)
local function Ground()
	if holder and open then holder:EnableMouse(Free() or Over()) end
end

-- Told when Recipes opens, shuts, or goes elsewhere. Its scripts say most of it. A drag, the Auction House's dock and Daylight UI's
-- window room move it by its SetPoint, heard as Shop.lua's WatchHost does (our own window): one look a frame, none while shut.
-- Nothing is anchored to the window from here.
-- (Hooked once and out of a fight: secure buttons in the window protect it then, and a fight keeps it shut.)
local followed
local looking = false
local function Moved()
	if not open or looking then return end
	looking = true
	C_Timer.After(0, function()
		looking = false
		Ground()
	end)
end
local function Follow()
	local win = ns.Win and ns.Win.win
	if followed or not (win and holder) or InCombatLockdown() then return end
	followed = true
	for _, script in ipairs({ "OnShow", "OnHide", "OnSizeChanged", "OnDragStop" }) do win:HookScript(script, Ground) end
	if type(hooksecurefunc) == "function" then hooksecurefunc(win, "SetPoint", Moved) end
end

-- (A saved place is kept as it is; the frame's own clamp holds it on the screen.)
local spot       -- where it opened without one: until it is shut or dragged, so a draw never moves it
local function Place()
	local a, k = Account(), Scale()
	local x, y = a and a.x, a and a.y
	if not (Number(x) and Number(y)) then
		local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
		local w, h = holder:GetWidth() / k, holder:GetHeight() / k
		spot = spot or Beside(RecipesBox(), w, sw, sh)
		x = max(0, min(spot.x or spot.right - w, sw - w))
		y = min(0, max(spot.y, h - sh))
	end
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x * k, y * k)
	Follow()
	Ground()
end

-- In front of the other windows of its layer, Recipes among them: Raise as the game's bags do once shown
-- (Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:1304-1305). A raise can end at the highest level there is (10000:
-- Window.lua's Headroom): then a little under it, and still over Recipes, which stops 200 under it.
local function Headroom()
	local level = holder:GetFrameLevel()
	if Number(level) and level > 10000 - LEVEL_ROOM then holder:SetFrameLevel(10000 - LEVEL_ROOM) end
end
local function Front()
	holder:Raise()
	Headroom()
end
-- (The game raises a pressed toplevel frame itself, before or after this: looked at once more.)
local function Pressed()
	Front()
	C_Timer.After(0, Headroom)
end

local function SavePlace()
	local a, left, top, roof = Account(), holder:GetLeft(), holder:GetTop(), UIParent:GetTop()
	if not (a and Number(left) and Number(top) and Number(roof)) then return end
	local k = Scale()
	a.x, a.y = floor(left / k + 0.5), floor(top / k - roof + 0.5)
end

local function Cursor()
	local x, y = GetCursorPosition()
	local s = holder:GetEffectiveScale()
	if not (Number(x) and Number(y) and Number(s)) or s <= 0 then return nil end
	return x / s, y / s
end

-- The corner under the mouse: the Full List by the pixel, the Icon Grid by the column.
local function Resize()
	local x, y = Cursor()
	if not x then return end
	local g = drag
	if g.look == "grid" then
		local cols = Columns(floor((g.w + x - g.x - EDGE.grid[1] - EDGE.grid[2] + STEP - SLOT) / STEP + 0.5))
		if cols == (g.cols or g.was) then return end
		g.cols = cols
	else
		local w, h = floor(Width(g.w + x - g.x) + 0.5), floor(Height(g.h + g.y - y) + 0.5)
		if w == (g.wide or g.w) and h == (g.high or g.h) then return end
		g.wide, g.high = w, h
	end
	local now = GetTime()
	if now - (g.drawn or 0) >= 0.05 then
		g.drawn = now
		Render()
	end
end

-- The whole list under the mouse: by a plain SetPoint, never the game's StartMoving (Window.lua's Draggable has why), and kept on
-- the screen here. left, top, x, y, atX, atY: the holder's own units, from the screen's bottom left; spotX, spotY: UIParent's.
local function Put(x, y)
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end
local function Within(left, top)
	local k = Scale()
	return max(0, min(left, UIParent:GetWidth() * k - holder:GetWidth())), min(UIParent:GetHeight() * k, max(top, holder:GetHeight()))
end
local function Move()
	local g = drag
	local x, y = Cursor()
	if not x then return end
	local left, top = Within(g.left + x - g.x, g.top + y - g.y)
	if left == g.atX and top == g.atY then return end
	local k = Scale()
	g.atX, g.atY, g.spotX, g.spotY = left, top, left / k, top / k
	Put(left, top)
end

-- (As Window.lua's own drags: a release the game never passed on ends it too, and nothing listens or runs outside of one.)
local watch
local function StopDrag()
	local g = drag
	if not g then return end
	drag = nil
	watch:UnregisterEvent("GLOBAL_MOUSE_UP")
	watch:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	watch:SetScript("OnUpdate", nil)
	if g.look then
		local a = Account()
		if a and g.cols then a.cols = g.cols end
		if a and g.wide then a.w, a.h = g.wide, g.high end
		-- (Opened on the window's left: the corner grew it to the right, so its left edge stays from now on.)
		if spot and spot.right then spot = { x = max(0, spot.right - g.w / Scale()), y = spot.y } end
	else
		-- (At the scale it has now. Without a place to read nothing is saved, and the draw below puts it back: Place.)
		local k = Scale()
		Put(g.spotX * k, g.spotY * k)
		SavePlace()
	end
	local again = late == true
	late = nil
	Draw(again)
end

local function StartDrag(g)
	if drag or not open or not Free() then return false end
	if not g then
		local left, top, x, y = holder:GetLeft(), holder:GetTop(), Cursor()
		if not (Number(left) and Number(top) and x) then return false end
		left, top = Within(left, top)
		local k = Scale()
		g = { left = left, top = top, atX = left, atY = top, spotX = left / k, spotY = top / k, x = x, y = y }
	end
	drag = g
	drag.at, drag.scale = GetTime(), holder:GetEffectiveScale()
	watch:RegisterEvent("GLOBAL_MOUSE_UP")
	watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
	watch:SetScript("OnUpdate", function()
		local down = _G.IsMouseButtonDown
		if type(down) == "function" and not down("LeftButton") then return StopDrag() end
		if not drag then return end
		-- (Another scale: its numbers are for the old one.)
		if holder:GetEffectiveScale() ~= drag.scale then return StopDrag() end
		if drag.look then Resize() else Move() end
	end)
	return true
end

-- By any part of it, its rows too.
local function Draggable(f)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function() StartDrag() end)
	f:SetScript("OnDragStop", StopDrag)
	f:SetScript("OnMouseDown", Pressed)
end

local function MakeHolder()
	if holder then return end
	holder = CreateFrame("Frame", nil, UIParent)
	holder:Hide()
	-- (The Recipes window's layer, and a toplevel frame like it and the game's own ProfessionsFrameBase: full screen windows,
	-- menus and tooltips are in layers over it.)
	holder:SetFrameStrata("MEDIUM")
	holder:SetToplevel(true)
	holder:SetClampedToScreen(true)
	holder:SetSize(SLIM_W, 40)
	Draggable(holder)
	holder:SetScript("OnHide", StopDrag)
	watch = CreateFrame("Frame", nil, holder)
	watch:SetScript("OnEvent", function(_, event)
		if drag and (event == "GLOBAL_MOUSE_UP" or GetTime() ~= drag.at) then StopDrag() end
	end)
	if ns.Host and ns.Host.Scaled then ns.Host.Scaled(holder, { own = 1 }) end
end

-- On the screen, in front; its place is looked for anew (again at its first draw, which knows its size).
local function Open()
	open = true
	MakeHolder()
	spot = nil
	Place()
	spot = nil
	holder:Show()
	Front()
end

-- ---------------------------------------------------------------------------------------------
-- The parts of a look's frame
-- ---------------------------------------------------------------------------------------------

local function Atlas(tex, atlas, size) return ns.Host and ns.Host.Atlas and ns.Host.Atlas(tex, atlas, size) == true end

-- The game's titled window, as GloweyLib's Host lays it out (Host.lua, "Blizzard Style": the "ButtonFrameTemplateNoPortrait"
-- NineSlice, the rock ground, the top streaks), and a shade under the rows, whose words are small.
local function GameFrame(v)
	local art = CreateFrame("Frame", nil, v.frame)
	art:SetAllPoints(v.frame)
	art:SetFrameLevel(v.frame:GetFrameLevel())
	local ground = art:CreateTexture(nil, "BACKGROUND", nil, -6)
	local N = rawget(_G, "NineSliceUtil")
	if type(N) == "table" and type(N.ApplyLayoutByName) == "function" and pcall(N.ApplyLayoutByName, art, "ButtonFrameTemplateNoPortrait") then
		ground:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
		ground:SetHorizTile(true)
		ground:SetVertTile(true)
		ground:SetPoint("TOPLEFT", art, "TOPLEFT", 7, -21)
		ground:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -2, 2)
		local streaks = art:CreateTexture(nil, "BORDER")
		if Atlas(streaks, "_UI-Frame-TopTileStreaks", true) then
			streaks:SetHorizTile(true)
			streaks:SetPoint("TOPLEFT", art, "TOPLEFT", 6, -21)
			streaks:SetPoint("TOPRIGHT", art, "TOPRIGHT", -2, -21)
		end
	else
		ground:SetColorTexture(0.08, 0.08, 0.09, 0.95)
		ground:SetAllPoints(art)
	end
	v.shade = art:CreateTexture(nil, "BORDER", nil, 1)
	v.shade:SetColorTexture(0, 0, 0, 0.45)
end

local function Dress(v)
	if v.look == "slim" then
		-- (No window art: a dark ground, half see-through, in either look.)
		local ground = v.frame:CreateTexture(nil, "BACKGROUND")
		ground:SetAllPoints(v.frame)
		ground:SetColorTexture(GAME and 0 or 0.08, GAME and 0 or 0.08, GAME and 0 or 0.09, 0.5)
	elseif GAME then
		GameFrame(v)
	else
		ns.SkinWindow(v.frame)
	end
end

local function MakeClose(top)
	if GAME then
		local b = CreateFrame("Button", nil, top)
		b:SetSize(18, 18)
		local tex, lit = b:CreateTexture(nil, "ARTWORK"), b:CreateTexture(nil, "HIGHLIGHT")
		tex:SetAllPoints(b)
		lit:SetAllPoints(b)
		if Atlas(tex, "RedButton-Exit") then
			if Atlas(lit, "RedButton-Highlight") then lit:SetBlendMode("ADD") end
			b:SetScript("OnMouseDown", function() Atlas(tex, "RedButton-exit-pressed") end)
			b:SetScript("OnMouseUp", function() Atlas(tex, "RedButton-Exit") end)
			b:SetScript("OnClick", function() Pinned.Hide() end)
			b:SetScript("OnEnter", function(self) ButtonTip(self, L["Close"]) end)
			b:SetScript("OnLeave", TipOff)
			b:SetScript("OnHide", TipOff)
			return b, 18
		end
		b:Hide()
	end
	local b = API.Close(top, function() Pinned.Hide() end, 16)
	b:SetSize(16, 16)
	-- (Daylight UI's X takes the mouse well past its edge: not over the lock beside it.)
	b:SetHitRectInsets(-2, -2, -2, -2)
	b:HookScript("OnEnter", function(self) ButtonTip(self, L["Close"]) end)
	b:HookScript("OnLeave", TipOff)
	return b, 16
end

-- A small button with one picture: paint(tex, over) sets it, words() its tooltip's title and line.
local function MakeIcon(top, w, h, paint, words, press)
	local b = CreateFrame("Button", nil, top)
	b:SetSize(16, 16)
	local tex = b:CreateTexture(nil, "ARTWORK")
	tex:SetSize(w, h)
	tex:SetPoint("CENTER", b, "CENTER", 0, 0)
	local over = false
	local function Paint() paint(tex, over) end
	b:SetScript("OnEnter", function(self)
		over = true
		Paint()
		ButtonTip(self, words())
	end)
	local function Left(self)
		over = false
		Paint()
		TipOff(self)
	end
	b:SetScript("OnLeave", Left)
	b:SetScript("OnHide", Left)
	b:SetScript("OnMouseDown", Pressed)
	b:SetScript("OnClick", function(self)
		press()
		if GameTooltip:IsOwned(self) then ButtonTip(self, words()) end
	end)
	return b, Paint
end

local function Media(tex, file)
	local path = not GAME and type(API.Media) == "function" and API.Media(file) or nil
	if type(path) ~= "string" then return false end
	tex:SetTexture(path)
	return true
end

-- The lock: Daylight UI's padlock, or the pin the game's own friends list has for a pinned ally (Blizzard_RecentAllies).
local function PaintLock(tex, over)
	local free = Free()
	if GAME and Atlas(tex, free and "friends-icon-pinned-dis" or "friends-icon-pinned") then
		tex:SetVertexColor(1, 1, 1, over and 1 or 0.85)
		return
	end
	if not Media(tex, free and "ui-unlock.png" or "ui-lock.png") then tex:SetTexture("Interface\\Buttons\\WHITE8X8") end
	tex:SetVertexColor(Ink((over or free) and "ACCENT" or "LABEL"))
end

-- (Doc's chevron points down: up while there are rows to roll up.)
local function PaintRoll(tex, over)
	tex:SetTexture(Doc.CHEVRON)
	if Is("rolled") then tex:SetTexCoord(0, 1, 0, 1) else tex:SetTexCoord(0, 1, 1, 0) end
	tex:SetVertexColor(Ink(over and "ACCENT" or "LABEL"))
end

-- The game's tab along a window's top (GloweyLib Host.lua's MakeTab has the pieces' source); nil without its art.
local TAB_ART = { { "uiframe-tab-left", "BOTTOMLEFT", -3 }, { "uiframe-tab-right", "BOTTOMRIGHT", 7 }, { "_uiframe-tab-center" },
	{ "uiframe-activetab-left", "BOTTOMLEFT", -1 }, { "uiframe-activetab-right", "BOTTOMRIGHT", 8 }, { "_uiframe-activetab-center" } }
local function GameTab(b)
	local t = {}
	for i, p in ipairs(TAB_ART) do
		local tex = b:CreateTexture(nil, "BACKGROUND")
		t[i] = tex
		if not Atlas(tex, p[1], true) then
			for _, made in ipairs(t) do made:Hide() end
			return nil
		end
		tex:SetTexCoord(0, 1, 1, 0.25)
		tex:SetHeight((tex:GetHeight() or 32) * 0.75)
		if p[2] then
			tex:SetPoint(p[2], b, p[2], p[3], 0)
		else
			tex:SetHorizTile(true)
			tex:SetPoint("TOPLEFT", t[i - 2], "TOPRIGHT")
			tex:SetPoint("TOPRIGHT", t[i - 1], "TOPLEFT")
		end
	end
	return t
end

local function MakeTab(v, key)
	local b = CreateFrame("Button", nil, v.top)
	local t = { button = b, label = Doc.Text(b, "small", "CENTER"), over = false }
	t.label:SetPoint("CENTER", b, "CENTER", 0, 0)
	t.label:SetWordWrap(false)
	t.art = GAME and v.look ~= "slim" and GameTab(b) or nil
	t.line = b:CreateTexture(nil, "ARTWORK")
	t.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	t.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	t.line:SetHeight(1)
	function t.Paint()
		local on = TabNow() == key
		t.label:SetTextColor(Ink((on or t.over) and "VALUE" or "LABEL"))
		t.line:SetColorTexture(Ink("ACCENT"))
		t.line:SetShown(on and not t.art)
		for i, tex in ipairs(t.art or {}) do tex:SetShown((i > 3) == on) end
	end
	b:SetScript("OnEnter", function() t.over = true t.Paint() end)
	b:SetScript("OnLeave", function() t.over = false t.Paint() end)
	b:SetScript("OnMouseDown", Pressed)
	b:SetScript("OnClick", function()
		Save("tab", key)
		v.doc:Top()
		Draw(false)
	end)
	return t
end

local function Build(look)
	local v = { look = look, tabs = {}, foot = {}, rows = {} }
	views[look] = v
	v.frame = CreateFrame("Frame", nil, holder)
	v.frame:SetAllPoints(holder)
	Dress(v)
	v.doc = Doc.New(v.frame, { pad = 0, width = SLIM_W })
	-- (Over the art, whose metal is on the frame's own level.)
	v.top = CreateFrame("Frame", nil, v.frame)
	v.top:SetAllPoints(v.frame)
	v.top:SetFrameLevel(v.frame:GetFrameLevel() + 3)
	if look == "full" or (GAME and look == "grid") then
		v.title = Doc.Text(v.top, "small")
		v.title:SetWordWrap(false)
	end
	v.close, v.closeSize = MakeClose(v.top)
	v.lock, v.PaintLock = MakeIcon(v.top, 13, 13, PaintLock, function()
		if Free() then return L["Pin"], L["Keeps the list where it is."] end
		return L["Unpin"], look == "slim" and L["Then drag the list to move it."] or L["Then drag the list to move it, or its corner to resize it."]
	end, function()
		Save("unlocked", not Free())
		Draw(false)
	end)
	if look == "slim" then
		v.roll, v.PaintRoll = MakeIcon(v.top, 10, 5, PaintRoll, function() return Is("rolled") and L["Unroll"] or L["Roll Up"] end, function()
			Save("rolled", not Is("rolled"))
			Draw(false)
		end)
	else
		v.grip = CreateFrame("Button", nil, v.top)
		v.grip:SetSize(14, 14)
		v.grip:SetPoint("BOTTOMRIGHT", v.frame, "BOTTOMRIGHT", -2, 2)
		v.gripArt = v.grip:CreateTexture(nil, "OVERLAY")
		v.gripArt:SetAllPoints(v.grip)
		v.grip:SetScript("OnMouseDown", function(_, button)
			Pressed()
			local x, y = Cursor()
			if button ~= "LeftButton" or not x then return end
			local a = Account()
			StartDrag({ look = look, x = x, y = y, w = holder:GetWidth(), h = holder:GetHeight(), was = Columns(a and a.cols) })
		end)
		v.grip:SetScript("OnMouseUp", StopDrag)
	end
	for _, key in ipairs(TABS) do v.tabs[key] = MakeTab(v, key) end
	for i = 1, 3 do v.foot[i] = { label = Doc.Text(v.top, i < 3 and "small" or "tiny"), value = Doc.Text(v.top, "small", "RIGHT") } end
	return v
end

-- ---------------------------------------------------------------------------------------------
-- The rows
-- ---------------------------------------------------------------------------------------------

local function Enter(r)
	hover = r
	r.wash:Show()
	ShowTip(r)
end
local function Leave(r)
	if hover == r then hover = nil end
	r.wash:Hide()
	TipOff(r)
end

-- Every kind of row: the mouse for its tooltip (and to drag the list while it is unlocked), no press.
local function MakeRow(child)
	local r = CreateFrame("Frame", nil, child)
	r:EnableMouse(true)
	r.wash = r:CreateTexture(nil, "OVERLAY")
	r.wash:SetAllPoints(r)
	r.wash:SetColorTexture(1, 1, 1, 0.07)
	r.wash:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.check = r:CreateTexture(nil, "OVERLAY")
	r.check:SetAtlas("common-icon-checkmark")
	r.track = r:CreateTexture(nil, "ARTWORK", nil, 1)
	r.track:SetColorTexture(0, 0, 0, 0.8)
	r.bar = r:CreateTexture(nil, "ARTWORK", nil, 2)
	r.bar:SetPoint("TOPLEFT", r.track, "TOPLEFT", 0, 0)
	r.bar:SetPoint("BOTTOMLEFT", r.track, "BOTTOMLEFT", 0, 0)
	r.count = Doc.Text(r, "small", "RIGHT")
	r:SetScript("OnEnter", Enter)
	r:SetScript("OnLeave", Leave)
	r:SetScript("OnHide", Leave)
	Draggable(r)
	return r
end

local function SetBar(r, e, w)
	local f = e.need > 0 and max(0, min(1, e.fill / e.need)) or 1
	r.track:SetShown(not e.done)
	r.bar:SetShown(not e.done and f > 0)
	r.bar:SetWidth(max(1, w * f))
	r.bar:SetColorTexture(Ink("WARN"))
end

local function Take(d, v, kind, e, tab, make)
	local r = d:Take(kind, function()
		local made = MakeRow(d.child)
		if make then make(made) end
		return made
	end)
	r.entry, r.tab = e, tab
	r.check:SetShown(e.done)
	v.rows[#v.rows + 1] = r
	return r
end

-- The counts on one line, so all names begin (or end) at one edge: the widest of them.
local function CountRoom(rows)
	local wide = 40
	for _, r in ipairs(rows) do wide = max(wide, Wide(r.count, Count(r.entry)) + 2) end
	return wide
end

local BODY = {}

function BODY.full(v, d, list, tab, w)
	for _, e in ipairs(list) do
		Take(d, v, "full", e, tab, function(r)
			r.name, r.sub = Doc.Text(r, "small"), Doc.Text(r, "tiny")
			r.icon:SetSize(16, 16)
			r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -2)
			r.check:SetSize(11, 11)
			r.track:SetHeight(3)
		end)
	end
	local right = CountRoom(v.rows)
	for _, r in ipairs(v.rows) do
		local e = r.entry
		local name, icon = NameOf(e, d)
		r.icon:SetTexture(icon)
		local room = w - 22 - 8 - right
		local y = 2 + Write(r.name, name, e.done and "GOOD" or "VALUE", 22, 2, room)
		local words = table.concat(WordsOf(e, tab), " · ")
		if words ~= "" then
			y = y + 1 + Write(r.sub, words, not e.done and e.lane and not e.copper and tab == "ah" and "WARN" or "TEXT", 22, y + 1, room)
		else
			r.sub:Hide()
		end
		local under = 2 + Write(r.count, Count(e), e.done and "GOOD" or "VALUE", w - right, 2, right) + 1
		r.track:ClearAllPoints()
		r.track:SetPoint("TOPLEFT", r, "TOPLEFT", w - right, -under)
		r.track:SetWidth(right)
		SetBar(r, e, right)
		r.check:ClearAllPoints()
		r.check:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -under)
		local high = max(20, y, under + (e.done and 11 or 3)) + 3
		r:SetPoint("TOPLEFT", d.child, "TOPLEFT", 0, -d.y)
		r:SetSize(w, high)
		d:Gap(high)
	end
end

function BODY.slim(v, d, list, tab, w)
	for _, e in ipairs(list) do
		Take(d, v, "slim", e, tab, function(r)
			r.name = Doc.Text(r, "small")
			r.icon:Hide()
			r.check:SetSize(11, 11)
			r.check:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -2)
		end)
	end
	local left = CountRoom(v.rows)
	for _, r in ipairs(v.rows) do
		local e = r.entry
		local ink = e.done and "GOOD" or "VALUE"
		local high = Write(r.count, Count(e), ink, 0, 1, left)
		high = max(high, Write(r.name, (NameOf(e, d)), ink, left + 8, 1, w - left - 8 - (e.done and 14 or 0)))
		r.track:Hide()
		r.bar:Hide()
		r:SetPoint("TOPLEFT", d.child, "TOPLEFT", 0, -d.y)
		r:SetSize(w, high + 3)
		d:Gap(high + 3)
	end
end

function BODY.grid(v, d, list, tab, _, cols)
	for i, e in ipairs(list) do
		local r = Take(d, v, "grid", e, tab, function(r)
			r.ground = r:CreateTexture(nil, "BACKGROUND")
			r.ground:SetAllPoints(r)
			r.ground:SetColorTexture(GAME and 0.47 or 0, GAME and 0.44 or 0, GAME and 0.42 or 0, 1)
			r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
			r.icon:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
			r.check:SetSize(16, 16)
			r.check:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 2)
			r.track:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 1)
			r.track:SetSize(SLOT - 2, 3)
			r.count:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 4)
		end)
		local _, icon = Doc.ItemName(e.itemID, d)
		r.icon:SetTexture(icon)
		r.icon:SetDesaturated(e.done)
		r.icon:SetAlpha(e.done and 0.55 or 1)
		r.count:SetText(e.done and "" or tostring(e.units))
		r.count:SetTextColor(Ink("VALUE"))
		SetBar(r, e, SLOT - 2)
		r:SetPoint("TOPLEFT", d.child, "TOPLEFT", (i - 1) % cols * STEP, -(floor((i - 1) / cols) * STEP))
		r:SetSize(SLOT, SLOT)
	end
	d:Gap(ceil(#list / cols) * STEP - (STEP - SLOT))
end

local function EmptyText(tab)
	if kept.count == 0 then return L["Nothing queued."] end
	if tab == "vendor" then return L["Nothing to buy from a vendor."] end
	if tab == "ah" then return L["Nothing to buy on the Auction House."] end
	if ns.Get("routeGather") ~= true then return L["Nothing to farm. %s is off."]:format(ns.Gold(L["Gather It Yourself"])) end
	return L["Nothing to farm."]
end

-- ---------------------------------------------------------------------------------------------
-- A draw
-- ---------------------------------------------------------------------------------------------

-- The tabs from x, y in `room`, on a second line where a language needs one; answers their height.
local function Tabs(v, x, y, room)
	local at, down = 0, 0
	for _, key in ipairs(TABS) do
		local t = v.tabs[key]
		local high = t.art and 22 or 17
		local wide = Wide(t.label, ("%s (%d)"):format(TITLES[key], kept and kept.tabs[key].left or 0)) + (t.art and 14 or 4)
		if at > 0 and at + wide > room then at, down = 0, down + high + 3 end
		t.button:ClearAllPoints()
		t.button:SetPoint("TOPLEFT", v.top, "TOPLEFT", x + at, -(y + down))
		t.button:SetSize(wide, high)
		t.Paint()
		at = at + wide + 8
		if key == "ah" then down = down + high end
	end
	return down
end

-- The lines under the rows: this tab's total; in the Full List the whole's too, and how old the prices are.
local function Lines(v, tab)
	local out, t = {}, kept and kept.tabs[tab]
	if not t then return out end
	if t.units > 0 then
		local text = tab == "farm" and tostring(t.units) or (t.copper and ns.Calc.Money(t.copper)) or L["No Price Yet"]
		out[1] = { t.label, text, tab ~= "farm" and not t.copper and "WARN" or "VALUE" }
	end
	local total = kept.total
	if v.look ~= "full" or not (total and total.any) then return out end
	out[2] = { total.label, total.copper and ns.Calc.Money(total.copper) or L["No Price Yet"], not total.copper and "WARN" or "VALUE" }
	if total.ah then
		local text, old = PriceAge()
		if text then out[3] = { text, nil, old and "WARN" or "OFF" } end
	end
	return out
end

-- Those lines at x, y; answers the height they take. (Drawn once to measure it, then where they belong.)
local function Foot(v, lines, x, y, w)
	local from = y
	for i, f in ipairs(v.foot) do
		local o = lines[i]
		f.label:SetShown(o ~= nil)
		f.value:SetShown(o ~= nil and o[2] ~= nil)
		if o then
			local wide = o[2] and max(20, Wide(f.value, o[2]) + 6) or 0
			local high = Write(f.label, o[1], o[2] and "LABEL" or o[3], x, y, w - wide - (wide > 0 and 6 or 0))
			if o[2] then high = max(high, Write(f.value, o[2], o[3], x + w - wide, y, wide)) end
			y = y + high + 2
		end
	end
	return y - from
end

function Render()
	local look, tab = LookNow(), TabNow()
	local v = views[look] or Build(look)
	for key, other in pairs(views) do other.frame:SetShown(key == look) end
	local a, g = Account() or {}, drag or {}
	local left, right, top, bottom = unpack(EDGE[look])
	local cols = g.cols or Columns(a.cols)
	local w = look == "full" and (g.wide or Width(a.w)) or (look == "slim" and SLIM_W) or left + right + cols * STEP - (STEP - SLOT)
	local inner, free = w - left - right, Free()

	-- The head: its buttons from the right, then the title over the tabs, or the tabs beside them.
	local line, x = GAME and v.title and 20 or 17, w - (GAME and v.title and 4 or right)
	local function Right(b, size)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", v.top, "TOPLEFT", x - size, -(top + floor((line - size) / 2) - (GAME and v.title and 2 or 0)))
		x = x - size - 4
	end
	Right(v.close, v.closeSize)
	Right(v.lock, 16)
	v.PaintLock()
	if v.roll then
		Right(v.roll, 16)
		v.PaintRoll()
	end
	local y = top
	if v.title then
		Write(v.title, L["Materials for the Queue"], "TITLE", left, y + (GAME and 1 or 2), x - left)
		v.title:SetWordWrap(false)
		y = y + line + (GAME and 4 or 2)
		y = y + Tabs(v, left, y, inner) + 4
	else
		y = y + Tabs(v, left, y, x - left) + 4
	end

	-- The rows. (What the mouse was on is found again after them, its tooltip with the new count.)
	local d, on = v.doc, hover and hover.entry and hover.entry.itemID
	v.rows = {}
	d.fixed = inner + 8
	d:Begin()
	d.y = 0
	local rolled = look == "slim" and Is("rolled")
	local lines = rolled and {} or Lines(v, tab)
	if not rolled and kept then
		local rows = kept.tabs[tab].rows
		if rows[1] then
			BODY[look](v, d, rows, tab, inner, cols)
		else
			d:Line(EmptyText(tab), "small", "OFF"):SetTextColor(Ink("OFF"))
		end
	end
	local content = d.y
	local under = Foot(v, lines, left, 0, inner)
	if under > 0 then under = under + 4 end
	local list, high
	if look == "full" then
		high = g.high or Height(a.h)
		list = max(20, high - y - under - bottom)
	else
		list = min(content, look == "slim" and SLIM_MOST or GRID_LINES * STEP - (STEP - SLOT))
		high = y + list + under + bottom
	end
	d.scroll:ClearAllPoints()
	d.scroll:SetPoint("TOPLEFT", v.frame, "TOPLEFT", left, -y)
	d.scroll:SetSize(inner + 8, max(1, list))
	d.scroll:SetShown(not rolled)
	-- (The wheel only where there is more to see: else it is the camera's.)
	d.scroll:EnableMouseWheel(content > list + 0.5)
	-- (Doc.lua's Finish adds a foot of 8 to a page: none here.)
	d:Gap(-8)
	d:Finish()
	if under > 0 then Foot(v, lines, left, y + list + 4, inner) end
	if v.shade then
		v.shade:ClearAllPoints()
		v.shade:SetPoint("TOPLEFT", v.frame, "TOPLEFT", 8, -(y - 3))
		v.shade:SetPoint("BOTTOMRIGHT", v.frame, "BOTTOMRIGHT", -3, 3)
	end
	if v.grip then
		if GAME or not Media(v.gripArt, "ui-grip.png") then
			v.gripArt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
		else
			v.gripArt:SetVertexColor(Ink("LABEL"))
		end
		v.grip:SetShown(free)
	end
	holder:SetSize(w, high)
	Ground()
	if on then
		for _, r in ipairs(v.rows) do
			if r.entry.itemID == on and r:IsMouseOver() then Enter(r) break end
		end
	end
end

-- again: the figures read anew; else drawn from the last ones.
function Draw(again)
	if not open then return end
	if drag then
		late = late or again
		return
	end
	if again or not kept then kept = Pinned.View() end
	last = GetTime()
	Render()
	-- (Also after Daylight UI's scale changed.)
	Place()
end

-- ---------------------------------------------------------------------------------------------
-- From outside
-- ---------------------------------------------------------------------------------------------

function Pinned.Shown() return open end

function Pinned.Refresh()
	if not open or pending then return end
	pending = true
	C_Timer.After(max(SOON, last + EVERY - GetTime()), function()
		pending = false
		Draw(true)
	end)
end

function Pinned.ItemArrived(itemID)
	if not open then return end
	local v = views[LookNow()]
	if v and v.doc:Waiting(itemID) then Pinned.Refresh() end
end

-- (Open, its first draw still to come: that one has the look now set. At login a setting changes before our own login is done.)
function Pinned.SetLook() if pending and not kept then return end Draw(false) end

-- What says whether it is open: the pages' buttons and the option.
local function Told()
	for b in pairs(buttons) do b.SetActive(open) end
	if ns.Host and ns.Host.RefreshOptions then ns.Host.RefreshOptions() end
end

function Pinned.Show()
	if not open then
		Open()
		Save("shown", true)
		Draw(true)
	end
	Told()
end

function Pinned.Hide()
	if open then
		open = false
		Save("shown", false)
		holder:Hide()
		kept = nil
	end
	Told()
end

function Pinned.Toggle()
	if open then Pinned.Hide() else Pinned.Show() end
end

function Pinned.Button(d, y)
	local child = d.child
	local b = d:Take("popout", function()
		local made = API.Button(child, "", 20)
		made:SetScript("OnClick", function(self) if self:IsVisible() then Pinned.Toggle() end end)
		buttons[made] = true
		return made
	end)
	b.text:SetWordWrap(false)
	b.text:SetText(L["Pop Out List"])
	b:SetSize(ceil(b.text:GetUnboundedStringWidth() or 0) + 20, 20)
	b:SetPoint("TOPRIGHT", child, "TOPLEFT", d.width - d.pad, -max(0, y))
	b.SetActive(open)
	return b
end

-- ---------------------------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------------------------

-- (Open at login only if this character left it open. Drawn a moment later, with everybody's login done.)
ns.me.On("Login", function()
	if open or not Is("shown") then return end
	Open()
	Pinned.Refresh()
end)
ns.me.On("SettingChanged", function(scope, path)
	if scope == ADDON and path == "pinnedLook" then Pinned.SetLook() end
end)
-- (After Core.lua's own: its window skins and the texts' font.)
ns.me.On("StyleChanged", function()
	if open then C_Timer.After(0, function() Draw(false) end) end
end)

-- (The Recipes window is made at its first opening, maybe with the list open already: heard of at its first draw.)
if ns.Window and type(ns.Window.Render) == "function" and type(hooksecurefunc) == "function" then
	hooksecurefunc(ns.Window, "Render", function()
		if not open or followed then return end
		Follow()
		Ground()
	end)
end

-- (What the character can gather may have changed.)
local events = CreateFrame("Frame")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:SetScript("OnEvent", function() Pinned.Refresh() end)
