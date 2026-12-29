-- The window's recipe side (Window.lua builds the frame and calls these):
--   the recipe list (search, "Can Make", "Skill-ups", categories that fold): a fixed set of rows
--   over the list, filled as it scrolls, so a profession of hundreds of recipes costs a screen;
--   the picked recipe's page (the detail column that slides out);
--   the summary line (the picked recipe's chance, cost and sale value in one line);
--   the craft bar (Queue, the count, Max, Create; Stop and the progress line while making).
-- Also ns.Win: what the window's files share (its frames, the open tab, the alt or gathering page
-- shown). Sizes are WindowState.lua's, the design's (design\facelift.md 3.1).
local _, ns = ...
if not ns.ok then return end

local API = ns.API
local Doc, Pages, Calc, Craft = ns.Doc, ns.Pages, ns.Calc, ns.Craft
local State = ns.WinState
local S = ns.state
local L = ns.L
local Color, Hex, Text, DiffColor = Doc.Color, Doc.Hex, Doc.Text, Doc.DiffColor
local Pad = ns.Pad     -- the window on a controller (Guide.lua)

local W = {}
ns.Win = W
W.tab = "recipes"      -- the open tab
W.alt = nil            -- { guid, line } while an alt's profession is shown
W.gather = nil         -- the game's skill line of a gathering profession of yours while its page
                       -- is shown (W.CAMP: the camping page, every profession's camping items)
W.CAMP = "camp"
W.col = State.W        -- the column's width now (the tab row's: Window.lua)

local List = {}
ns.WinList = List

local ROW = State.ROW
-- New Layout (Preview) (WindowPreview.lua): the list's rows two lines tall, a sub line under the name.
local PREVIEW_ROW = 34
local function Preview() return ns.Preview ~= nil and ns.Preview.On() == true end
local function RowH() return Preview() and PREVIEW_ROW or ROW end
local PAD = State.PAD
local IND = 10           -- a header's or recipe's step in under a group (Shelves.lua's depth)

-- The window's saved state (DaylightRecipesDB.win), made fit for this layout (WindowState.lua).
function W.DB()
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	local db = DaylightRecipesDB
	db.win = type(db.win) == "table" and db.win or {}
	State.Migrate(db.win)
	return db.win
end
local DB = W.DB

local function TS(name, ...)
	return Craft.TS(name, ...)
end

function W.Linked() return S.linked == true end
local Linked = W.Linked

-- Your own profession is open in the window (not someone's linked recipes, not an alt's page, not
-- a gathering page).
function W.Own()
	return S.mode == "win" and not Linked() and not W.alt and not W.gather
end

-- Rolled up now: the player's choice (kept in DB().rolled), while there is a craft bar to roll up
-- to (List.CanRoll) and no tour is showing the window. With nothing to craft (someone's linked
-- recipes, no profession open) a rolled-up window would be a header over an empty bar: it shows
-- unrolled then, and the choice is neither lost nor saved over.
function W.Rolled()
	if DB().rolled ~= true then return false end
	if ns.Window and ns.Window.tourRaised then return false end
	return List.CanRoll()
end

-- A faint line, track or hover wash: the VALUE ink at alpha a, so each look colors it (white in
-- the Glowey and Blizzard looks, Host.lua's INK / GAME_INK, and with Daylight UI, its Style.INK.VALUE:
-- the window's colors as before), and again after a look change (Host.Tint). Only for a texture
-- given no other color later.
function W.Faint(t, a)
	if ns.Host and ns.Host.Tint then
		ns.Host.Tint(t, "VALUE", a)
	else
		local r, g, b = Color("VALUE")
		t:SetColorTexture(r, g, b, a)
	end
	return t
end
local Faint = W.Faint

function W.Wash(parent, layer, a)
	return Faint(parent:CreateTexture(nil, layer or "BACKGROUND"), a or 0.05)
end
local Wash = W.Wash

-- Another addon dressing the window's parts (DaylightRecipes.API.OnDress): each part is handed to
-- every dresser as it is made, with its kind, and the ones made before a dresser came, when it
-- comes. Nothing runs while none is registered. kind:
--   "tab"        a page tab (a Button: .text, .line, the accent under the tab on show)
--   "chip"       a profession chip in the title bar (a Button: .back, .wash, .text, .icon)
--   "toggle"     a list filter, Can Make / Skill-ups (a Button: .text, .line)
--   "row"        a recipe list row (a Button; more are made as the list grows)
--   "scrollbar"  a thumb: the list's (a texture), a page's (a texture), the menu's (a frame)
--   "button"     one of the look's own buttons (API.Button: Create, Max, -, +, Queue, Stop)
--   "input"      one of the look's own edit boxes (API.Input: the searches, the count)
--   "dropdown"   a button that opens a menu (API.Button: the Blizzard Layout's Filter)
--   "close"      the window's close button (API.Close)
--   "iconButton" a header button drawn from flat bars (Roll Up, Details)
--   "mapButton"  the world map's Gathering Loop button (GatherMap.lua: a tile, .bg, .edges (4) and
--                .icon, colored again on each state change; on: .icon whole, off: dimmed)
-- ("close" also covers the price-source popup's X and the Professions page's Unlearn X.)
-- A part may be made during a fight: a dresser changes looks only (no size, place or parent).
local dressers = {}
local dressed = setmetatable({}, { __mode = "k" })   -- part -> its kind

local function Hand(fn, part, kind)
	local ok, err = pcall(fn, part, kind)
	if not ok then geterrorhandler()(err) end
end

function W.Dress(part, kind)
	if type(part) ~= "table" or type(kind) ~= "string" then return part end
	dressed[part] = kind
	for i = 1, #dressers do Hand(dressers[i], part, kind) end
	return part
end

function W.OnDress(fn)
	if type(fn) ~= "function" then return false end
	for i = 1, #dressers do if dressers[i] == fn then return true end end
	dressers[#dressers + 1] = fn
	for part, kind in pairs(dressed) do Hand(fn, part, kind) end
	return true
end
local Dress = W.Dress

-- A word you click to turn on and off (the list's filters): label ink, accent with a line when on.
local function Toggle(parent, label, key)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(20)
	b.text = Text(b, "small")
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText(label)
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(1)
	b.line:SetPoint("BOTTOMLEFT", 4, 0)
	b.line:SetPoint("BOTTOMRIGHT", -4, 0)
	b.key = key
	Dress(b, "toggle")
	function b.Paint()
		local on = DB()[key] == true
		if on then
			b.text:SetTextColor(API.Accent())
			b.line:SetColorTexture(API.Accent())
			b.line:Show()
		else
			b.text:SetTextColor(Color(b:IsMouseOver() and "VALUE" or "LABEL"))
			b.line:Hide()
		end
		b:SetWidth(math.ceil(b.text:GetStringWidth()) + 14)
		-- (Blizzard Style without Daylight UI: a check box, WindowBlizzard.lua.)
		if W.Blz then W.Blz.Toggle(b, on) end
	end
	b:SetScript("OnEnter", b.Paint)
	b:SetScript("OnLeave", b.Paint)
	b:SetScript("OnClick", function()
		DB()[key] = not DB()[key] or nil
		b.Paint()
		ns.Window.Dirty()
	end)
	return b
end

-- ---------------------------------------------------------------------------------------------
-- The recipe list
-- ---------------------------------------------------------------------------------------------

local entries = {}       -- what the list shows: { cat = id, name } or { spell, name, step, count }
local listDirty = true
local offset = 0         -- the first entry shown
local filterText = ""
local listFrame, listRows, listThumb

local function AllRecipeIDs()
	local ids = TS("GetAllRecipeIDs")
	if type(ids) ~= "table" or #ids == 0 then ids = TS("GetFilteredRecipeIDs") end
	return type(ids) == "table" and ids or {}
end

-- seek: a recipe to scroll to once the list is built (the one last picked in this profession).
local seek
local ApplySeek          -- (below ClampOffset: scrolls to the recipe List.Reset was given)
-- A row that keeps its recipe as the list is made again (List.Hold): { row, spell, copy, want,
-- till }. One-shot: applied only by the list that shows the favorite change it was set for, then
-- let go (Anchor). A list drawn before that (the change not in yet) leaves the scroll alone. Let go
-- unapplied once `till` has passed with no change (HOLD_FOR after the set, HEARD_FOR after the
-- game's event: R4-HOLD-silent-noop), when the set fails (List.Release), and on every other path
-- (the row left, the list scrolled or reset, a header folded or unfolded). Never set for a change
-- that can't come (the favorite already reads as asked).
local hold
local HOLD_FOR = 2      -- seconds a set's change has to show in the list
local HEARD_FOR = 1     -- seconds after the game's event (its flag is read again the frame after)
-- The row the cursor goes to once the list is drawn (Anchor): { row, at }, used once by PaintList.
local settle
local Anchor             -- (below ClampOffset)
local hintsFor           -- a window whose controller hints are asked again once the list is drawn

-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return entries, listDirty, offset, filterText, seek, hold, settle, hintsFor end,
		function(a, b, c, d, e, f, g, h) entries, listDirty, offset, filterText, seek, hold, settle, hintsFor = a, b, c, d, e, f, g, h end,
		function() return {}, true, 0, "" end)
end

-- The list worked out again: the open profession's learned recipes, searched and filtered, on
-- their shelves (Shelves.lua: Favorites, then the categories in the game's order, armor by type
-- and slot, weapons together), folded ones without their recipes.
local function BuildList()
	listDirty = false
	wipe(entries)
	if not S.mode or S.mode ~= "win" then return end
	local db = DB()
	local canOnly, upOnly = db.canMake == true, db.skillUps == true
	local Sh = ns.Shelves
	-- (Favorites: your own profession only, as the game's list has them.)
	local own = W.Own()
	local rows = {}
	local first
	local anyLearned, pickedKnown = false, false
	for _, id in ipairs(AllRecipeIDs()) do
		local info = TS("GetRecipeInfo", id)
		if type(info) == "table" and info.learned and not info.isDummyRecipe and info.name then
			anyLearned = true
			if id == S.recipe then pickedKnown = true end
			local keep = filterText == "" or ns.Fold(info.name):find(filterText, 1, true) ~= nil
			local count = keep and Craft.Count(id) or 0
			local rd = type(info.relativeDifficulty) == "number" and info.relativeDifficulty or 3
			if keep and canOnly and count <= 0 then keep = false end
			if keep and upOnly and (rd >= 3 or info.canSkillUp == false) then keep = false end
			if keep then
				-- (can: it can still give a point, as the game says; the Blizzard Layout's arrow.)
				rows[#rows + 1] = { spell = id, name = info.name, step = rd + 1, count = count,
					ups = info.numSkillUps, can = info.canSkillUp ~= false, catID = info.categoryID or 0,
					trivial = tonumber(info.maxTrivialLevel), ilvl = tonumber(info.itemLevel),
					fav = own and Sh and Sh.IsFavorite(id, info) or false }
			end
		end
	end
	if Sh then
		-- (A search shows every match, folded or not, and no Favorites: each match once.)
		-- (line: each profession's folds its own, Shelves.lua's FoldKey.)
		for _, e in ipairs(Sh.Arrange(rows, { folded = db.folded, searching = filterText ~= "", favorites = own,
			line = S.line or S.game })) do
			entries[#entries + 1] = e
			if e.spell then first = first or e.spell end
		end
	else
		for _, e in ipairs(rows) do entries[#entries + 1] = e end
	end
	first = first or (rows[1] and rows[1].spell)
	-- The recipe brought back from the last time (Core.lua's ns.LastRecipe), checked once the
	-- profession's recipes are in: one no longer known (unlearned, another rank) is let go.
	if S.recipeRestored and anyLearned then
		S.recipeRestored = nil
		if not pickedKnown then S.recipe, seek = nil, nil end
	end
	-- Nothing picked yet (a profession just opened): its first recipe, as the game does.
	if not S.recipe and first then
		S.recipe = first
		ns.Window.RecipeChanged()
	end
	if anyLearned and ApplySeek then ApplySeek() end
	if Anchor then Anchor() end
end

local function VisibleRows()
	local h = listFrame and listFrame:GetHeight() or 0
	return math.max(1, math.floor(h / RowH()))
end

local function ClampOffset()
	local maxOff = math.max(0, #entries - VisibleRows())
	if offset > maxOff then offset = maxOff end
	if offset < 0 then offset = 0 end
end

ApplySeek = function()
	local spell = seek
	seek = nil
	if not spell then return end
	hold = nil
	for i, e in ipairs(entries) do
		if e.spell == spell then
			local shown = VisibleRows()
			if i > shown then offset = i - math.floor(shown / 2) end
			ClampOffset()
			return
		end
	end
end

-- A favorite set or taken off from a row (its star, its menu, a controller's menu-right) brings the
-- Favorites shelf or takes it away above it, and moves every row under it: the list is scrolled
-- so the row (the cursor or the mouse on it) still shows that recipe; its copy in Favorites while
-- there is one, else the recipe in its category. Applied once the list shows the change, then let
-- go: a later list (a header folded or unfolded) leaves the scroll where it is (R4-HOLD-stale).
Anchor = function()
	local h = hold
	if not h then return end
	settle = nil
	-- (Past `till`: nothing is coming. A change that shows after it (set from another window) is
	-- not this hold's: R4-HOLD-silent-noop.)
	if GetTime() > h.till then
		hold = nil
		return
	end
	-- (Done: the game's favorite reads as it was set, so this list shows the change. BuildList read
	-- the same flag for its Favorites shelf.)
	local Sh = ns.Shelves
	local done = h.want == nil or not Sh or Sh.IsFavorite(h.spell) == h.want
	if not done then
		-- (Not in yet: this list is the old one, or another change (a recipe learned or unlearned)
		-- drawn meanwhile; the scroll stays where it is. The game's event can come before its flag
		-- reads the new value (its backend refreshes on the next frame:
		-- Blizzard_ProfessionsCrafterOrderPage.lua:373-375, forever), so an answered hold waits for
		-- the list after it: R4-HOLD-heard-nextframe-regression.)
		return
	end
	-- Taken off from its copy in Favorites: the copy goes and the rows under it move up one; the
	-- view stays where it is. (Scrolling to the recipe in its category would take the Favorites
	-- shelf off screen: R3-HOLD-COPY-JUMP.)
	if h.copy then
		if done then hold = nil end
		return
	end
	local at
	for i, e in ipairs(entries) do
		if e.spell == h.spell and not e.cat then
			if (e.copy == true) == h.copy then
				at = i
				break
			end
			at = at or i
		end
	end
	if not (at and h.row.index) then
		hold = nil
		return
	end
	offset = at - h.row.index
	ClampOffset()
	settle = { row = h.row, at = at }
	if done then hold = nil end
end

-- On a controller the list scrolls under the cursor: the D-pad past its first or last row moves it
-- a row (the cursor stays on that row), and the right stick scrolls it (listPad: a stand-in scroll
-- frame, Guide.lua's Pad.Scroller).
local listPad
local stickMoving = false   -- the stick moved it: its stand-in keeps the stick's own position
local PaintList

-- The list as the game's scroll bar sees it (WindowBlizzard.lua's Blz.Thumb): in rows' heights,
-- its offset a row at a time.
local scrollCtl = {
	range = function() return math.max(0, #entries - VisibleRows()) * RowH() end,
	at = function() return offset * RowH() end,
	set = function(v)
		local to = math.floor(v / RowH() + 0.5)
		if to == offset then return end
		hold = nil
		offset = to
		PaintList()
	end,
	view = function() return VisibleRows() * RowH() end,
	step = ROW,
}

-- (Either look: the thumb dragged with the mouse, or its track clicked. Host.Grip.)
local function Grip()
	local H = ns.Host
	if H and H.Grip then H.Grip(listThumb, listFrame, scrollCtl, -2) end
end

local function PaintThumb()
	local n, shown = #entries, VisibleRows()
	if n <= shown then
		listThumb:Hide()
		if W.Blz then W.Blz.Thumb(listThumb, listFrame, scrollCtl) end
		Grip()
		return
	end
	local h = listFrame:GetHeight()
	local size = math.max(24, h * shown / n)
	listThumb:SetHeight(size)
	listThumb:ClearAllPoints()
	listThumb:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", -2, -((h - size) * offset / (n - shown)))
	listThumb:SetColorTexture(API.Accent())
	listThumb:SetAlpha(0.5)
	listThumb:Show()
	-- (Blizzard Style without Daylight UI: the game's own scroll bar in its place, WindowBlizzard.lua.)
	if W.Blz then W.Blz.Thumb(listThumb, listFrame, scrollCtl) end
	Grip()
end

local function MakeListRow()
	local r = CreateFrame("Button", nil, listFrame)
	r:SetHeight(ROW)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.ground = r:CreateTexture(nil, "BACKGROUND")
	r.ground:SetAllPoints()
	r.ground:Hide()
	r.wash = Wash(r, "BORDER", 0.05)
	r.wash:SetAllPoints()
	r.wash:Hide()
	r.mark = r:CreateTexture(nil, "ARTWORK")
	r.mark:SetSize(3, 12)
	r.mark:SetPoint("LEFT", r, "LEFT", 2, 0)
	r.sign = Text(r, "body")
	r.sign:SetPoint("LEFT", r, "LEFT", 8, 0)
	r.sign:SetWidth(12)
	-- The name at the list's size (13), and at the next size down (12) for one too long for the row
	-- at 13: PaintList shows whichever fits (FontString:IsTruncated, Blizzard_APIDocumentation
	-- Generated/SimpleFontStringAPIDocumentation.lua:442).
	r.name = Text(r, "body")
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.nameSmall = Text(r, "small")
	r.nameSmall:SetJustifyH("LEFT")
	r.nameSmall:SetWordWrap(false)
	r.nameSmall:Hide()
	r.right = Text(r, "small", "RIGHT")
	r.right:SetPoint("RIGHT", r, "RIGHT", -10, 0)
	-- (What it makes would be a gear upgrade for you, by Glowey's Gear: the game's own upgrade
	-- arrow, as on a bag slot. Atlas "bags-greenarrow": the game's ContainerFrame.xml:104.)
	r.up = r:CreateTexture(nil, "OVERLAY")
	r.up:SetSize(12, 12)
	if not pcall(r.up.SetAtlas, r.up, "bags-greenarrow") then r.up:SetColorTexture(0.3, 0.9, 0.3, 1) end
	r.up:Hide()
	-- A favorite's star in the gutter before the name (the game's own art: its auction house's and
	-- profession list's favorite, Blizzard_AuctionHouseSharedTemplates.lua:786, forever). Faint
	-- under the mouse on one that isn't: a click on it makes it one. A texture, not a button: a
	-- controller's cursor gets no stop on every row (menu-right on the row: Window.lua's padKeys).
	r.star = r:CreateTexture(nil, "OVERLAY")
	r.star:SetSize(12, 12)
	r.star:Hide()
	r.listRow = true          -- (List.FavSpell: a controller's menu-right sets the star on it)
	r:SetScript("OnEnter", function(self)
		self.wash:Show()
		self.hot = true
		List.PaintStar(self)
		Pad.Into(self, listPad)
		local e = self.entry
		if e and e.spell then
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			local ok = pcall(GameTooltip.SetRecipeResultItem, GameTooltip, e.spell)
			if not ok or GameTooltip:NumLines() == 0 then GameTooltip:SetSpellByID(e.spell) end
			GameTooltip:Show()
			-- (Beside the window, Gear's comparison on the far side: Tips.PlaceItem.)
			if ns.Tips and ns.Tips.PlaceItem then ns.Tips.PlaceItem(GameTooltip, self) end
		end
	end)
	r:SetScript("OnLeave", function(self)
		self.wash:Hide()
		self.hot = nil
		if hold and hold.row == self then hold = nil end
		List.PaintStar(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	r:SetScript("OnClick", function(self, button)
		local e = self.entry
		if not e then return end
		if e.cat then
			hold = nil
			local folded = DB().folded
			local key = e.fk or e.cat
			folded[key] = not folded[key] or nil
			ns.Window.Dirty()
			return
		end
		if IsModifiedClick("CHATLINK") then
			local link = TS("GetRecipeLink", e.spell)
			if link then ns.InsertLink(link) end
			return
		end
		-- (Your own profession: a right-click opens Set Favorite / Remove Favorite, as the game's list;
		-- a click on the star sets or removes it. Elsewhere both just pick the recipe.)
		local Sh = ns.Shelves
		if Sh and W.Own() then
			if button == "RightButton" then
				Sh.Menu(self, e.spell)
				return
			end
			if self.star:IsShown() and self.star:IsMouseOver() then
				List.Hold(self, e.spell)
				Sh.Toggle(e.spell)
				return
			end
		end
		ns.Window.Select(e.spell)
	end)
	-- The D-pad past the list's edge: a row further, the cursor (and its tooltip) staying put.
	local function Step(by)
		local n = by > 0 and VisibleRows() or 1
		if r.index ~= n then return false end
		local was = offset
		hold = nil
		offset = offset + by
		PaintList()
		if offset == was then return false end
		if GameTooltip:IsOwned(r) then r:GetScript("OnEnter")(r) end
		return true
	end
	Pad.Edge(r, "DOWN", function() return Step(1) end)
	Pad.Edge(r, "UP", function() return Step(-1) end)
	Dress(r, "row")
	return r
end

-- The recipe the route's current step crafts (RoutePlan.lua's Route.Step: its cache only, never a
-- solve), for the list's glow, while "Mark the Route Step" (the marks setting) is on. Only the
-- character's own open profession.
local function StepSpell()
	if not W.Own() or ns.Get("marks") == false then return nil end
	local R = ns.Route
	local st = R and R.Step and R.Step(S.line) or nil
	if not st and R and type(R.Warm) == "function" then R.Warm(S.line) end
	return st and st.spell or nil
end
List.StepSpell = StepSpell

-- A recipe row's star: shown on a favorite (your own profession), faint under the mouse on one
-- that isn't (a click makes it one), else hidden.
function List.PaintStar(r)
	local star = r.star
	if not star then return end
	local e = r.entry
	if not (e and e.spell and not e.cat and W.Own() and ns.Shelves) then
		star:Hide()
		return
	end
	local on = e.fav == true
	if not on and not r.hot then
		star:Hide()
		return
	end
	local atlas = on and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
	if not pcall(star.SetAtlas, star, atlas) then star:SetColorTexture(1, 0.82, 0, 1) end
	star:SetAlpha(on and 1 or 0.6)
	star:Show()
end

-- The recipe a controller's menu-right would set or take the star off (Window.lua's padKeys): the
-- recipe row the cursor is on, in your own profession's list; nil elsewhere.
function List.FavSpell(at)
	if type(at) ~= "table" or not rawget(at, "listRow") then return nil end
	local e = at.entry
	if not (e and e.spell and not e.cat and W.Own() and ns.Shelves) then return nil end
	return e.spell
end

local gearWatched = false
PaintList = function()
	if not listFrame then return end
	if listDirty then BuildList() end
	ClampOffset()
	local shown = VisibleRows()
	listRows = listRows or {}
	-- (Glowey's Gear's word on what each recipe makes: asked only for your own profession's
	-- list. Its answers change with your gear: the list is painted again when they do.)
	local gearUp = W.Own() and ns.Tips and ns.Tips.GearUp or nil
	if gearUp and not gearWatched then
		gearWatched = true
		ns.Tips.GearWatch(function()
			if listFrame and listFrame:IsVisible() and not listDirty then PaintList() end
		end)
	end
	-- The route's step, lit wherever its row is (rows are reused as it scrolls).
	local step = StepSpell()
	local laterSet = step and ns.Tips and ns.Tips.Later and ns.Tips.Later() or {}
	local glow = Doc.GlowStyle() and step or nil
	local ar, ag, ab = API.Accent()
	for i = 1, shown + 1 do
		local r = listRows[i]
		if not r then
			r = MakeListRow()
			r.index = i
			listRows[i] = r
		end
		local e = entries[offset + i]
		r.entry = e
		local lit = e ~= nil and i <= shown and not e.cat and e.spell == glow
		if lit then
			Doc.Glow(r, true, Doc.DiffColor(math.max(1, math.min(4, tonumber(e.step) or 2))))
		else
			Doc.Glow(r, false)
		end
		if not e or i > shown then
			r:Hide()
		else
			r:ClearAllPoints()
			r:SetHeight(RowH())
			r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -(i - 1) * RowH())
			r:SetPoint("RIGHT", listFrame, "RIGHT", -6, 0)
			r.name:ClearAllPoints()
			r.nameSmall:Hide()
			r.name:Show()
			local indent = (e.depth or 0) * IND
			if e.cat then
				r.sign:ClearAllPoints()
				r.sign:SetPoint("LEFT", r, "LEFT", 8 + indent, 0)
				r.sign:SetText(e.fold and "+" or "-")
				r.sign:SetTextColor(Color("LABEL"))
				r.sign:Show()
				r.name:SetPoint("LEFT", r.sign, "RIGHT", 2, 0)
				r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
				r.name:SetText(e.name)
				-- (A group's header, over the categories it holds, in the brighter ink.)
				r.name:SetTextColor(Color(e.group and "VALUE" or "LABEL"))
				r.right:SetText(e.fold and tostring(e.n) or "")
				r.right:SetTextColor(Color("OFF"))
				r.right:Show()
				local vr, vg, vb = Color("VALUE")
				r.ground:SetColorTexture(vr, vg, vb, 0.03)
				r.ground:Show()
				r.mark:Hide()
				r.up:Hide()
				r.star:Hide()
			else
				r.sign:Hide()
				local right = e.count > 0 and ("[" .. e.count .. "]") or ""
				r.right:SetText(right)
				r.right:SetTextColor(Color("VALUE"))
				local dr, dg, db = DiffColor(math.min(4, math.max(1, e.step)))
				-- The upgrade arrow sits before the count; the name ends at whichever comes first.
				local up = gearUp and gearUp(e.spell) or false
				local edge, gap = r.right, -6
				r.up:ClearAllPoints()
				if up then
					r.up:SetPoint("RIGHT", r.right, "LEFT", right ~= "" and -4 or 0, 0)
					r.up:Show()
					edge, gap = r.up, -4
				else
					r.up:Hide()
				end
				r.name:SetPoint("LEFT", r, "LEFT", 22 + indent, 0)
				r.name:SetPoint("RIGHT", edge, "LEFT", gap, 0)
				r.name:SetText(e.name)
				r.name:SetTextColor(dr, dg, db)
				r.right:Show()
				if r.name:IsTruncated() then
					r.name:Hide()
					r.nameSmall:ClearAllPoints()
					r.nameSmall:SetPoint("LEFT", r, "LEFT", 22 + indent, 0)
					r.nameSmall:SetPoint("RIGHT", edge, "LEFT", gap, 0)
					r.nameSmall:SetText(e.name)
					r.nameSmall:SetTextColor(dr, dg, db)
					r.nameSmall:Show()
					-- (Still too long at 12, in a wide font: the count gives its room to the name;
					-- how many you can make is on the craft bar's Max for the picked recipe.)
					if r.nameSmall:IsTruncated() then
						r.right:Hide()
						r.nameSmall:ClearAllPoints()
						r.nameSmall:SetPoint("LEFT", r, "LEFT", 22 + indent, 0)
						if up then
							r.up:ClearAllPoints()
							r.up:SetPoint("RIGHT", r, "RIGHT", -10, 0)
							r.nameSmall:SetPoint("RIGHT", r.up, "LEFT", -4, 0)
						else
							r.nameSmall:SetPoint("RIGHT", r, "RIGHT", -10, 0)
						end
					end
				end
				if e.spell == S.recipe then
					r.ground:SetColorTexture(ar, ag, ab, 0.16)
					r.ground:Show()
				else
					r.ground:Hide()
				end
				-- (The route's step: one mark, the bar at the row's left edge, and the glow above. A later
				-- step's recipe: the same bar, faint (5.2.0, Professionally Lost's CraftRows).)
				if e.spell == step then
					r.mark:SetColorTexture(ar, ag, ab, 1)
					r.mark:Show()
				elseif step and laterSet[e.spell] then
					r.mark:SetColorTexture(ar, ag, ab, ns.Tips and ns.Tips.LATER_ALPHA or 0.35)
					r.mark:Show()
				else
					r.mark:Hide()
				end
				r.star:ClearAllPoints()
				r.star:SetPoint("LEFT", r, "LEFT", 8 + indent, 0)
				List.PaintStar(r)
				List.PreviewRow(r, e, indent, up)
			end
			if e.cat and r.sub then r.sub:Hide() end
			r:Show()
		end
		-- (Blizzard Style without Daylight UI: the list's header and row art, WindowBlizzard.lua.)
		if W.Blz then W.Blz.Row(r, (e and i <= shown) and e or nil) end
		-- (Blizzard Layout: the game's skill-up arrow and the count after the name, WindowLayout.lua.)
		if W.Lay then W.Lay.Row(r, (e and i <= shown) and e or nil) end
	end
	-- Rows made for a taller list are put away. The list gets shorter by a drag of the window's
	-- edge, the Window Height setting, a taller summary line, a second row of the craft bar or an
	-- enchant's item row; a row left on show would lie over the summary line and the craft bar
	-- and take their clicks. (Hidden, not clipped: SetClipsChildren on the list would also trim
	-- the step's light round a row at the list's edge.)
	for i = shown + 2, #listRows do
		local r = listRows[i]
		r.entry = nil
		Doc.Glow(r, false)
		r:Hide()
	end
	-- (A held row the list could not scroll far enough for, at its top or foot: the cursor goes to
	-- the row that shows the recipe now. Daylight UI's Settle, out of a fight: Guide.lua's Pad.Settle.)
	if settle then
		local i = settle.at - offset
		local was = settle.row
		settle = nil
		local r = listRows[i]
		if r and r ~= was and i >= 1 and i <= shown and r:IsShown() then
			if hold and hold.row == was then hold.row = r end
			if Pad and Pad.Settle then Pad.Settle(r) end
		end
	end
	PaintThumb()
	if listPad and not stickMoving then listPad.Sync() end
	-- (The controller's hints for the row as it shows now: Shelves.lua's Sh.Changed.)
	if hintsFor then
		local f = hintsFor
		hintsFor = nil
		if Pad and Pad.Hints then Pad.Hints(f) end
	end
end
List.Paint = function() PaintList() end
if ns.Sim then List.Paint = ns.Sim.Scoped(List.Paint) end

-- The words under a recipe's name in the preview's list (DDS-09 2a): "Skill 125 · Trainer · Can Make 3":
-- the skill it is learned at (Where.Required), how it is had (Where.Summary of Where.Sources) and how many
-- the bags make (the list's own count, Craft.Count). Parts the data doesn't hold are left out. noSource:
-- without the source words; onlyCount: the count alone (a row too narrow for more).
function List.SubText(spell, count, noSource, onlyCount)
	local parts = {}
	local Wh = ns.Where
	if not onlyCount then
		local need = Wh and Wh.Required and Wh.Required(spell)
		if need then parts[#parts + 1] = L["Skill %d"]:format(need) end
		local src = not noSource and Wh and Wh.Sources and Wh.Summary and Wh.Summary(Wh.Sources(spell)) or nil
		if src then parts[#parts + 1] = src end
	end
	parts[#parts + 1] = L["Can Make %d"]:format(count or 0)
	return table.concat(parts, " · ")
end

-- A recipe row as the preview draws it: the name on the first line (its difficulty color), the sub line
-- under it (List.SubText, shortened until it fits: the source words go first, then the skill), no count on
-- the right (the sub line says it). Off: the row as it was, the sub line hidden.
function List.PreviewRow(r, e, indent, up)
	if not Preview() then
		if r.sub then r.sub:Hide() end
		return
	end
	if not r.sub then
		r.sub = Text(r, "small")
		r.sub:SetJustifyH("LEFT")
		r.sub:SetWordWrap(false)
	end
	r.right:Hide()
	local name = r.nameSmall:IsShown() and r.nameSmall or r.name
	if up then
		r.up:ClearAllPoints()
		r.up:SetPoint("TOPRIGHT", r, "TOPRIGHT", -10, -4)
	end
	name:ClearAllPoints()
	name:SetPoint("TOPLEFT", r, "TOPLEFT", 22 + indent, -3)
	if up then name:SetPoint("RIGHT", r.up, "LEFT", -4, 0) else name:SetPoint("RIGHT", r, "RIGHT", -10, 0) end
	r.sub:ClearAllPoints()
	r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 22 + indent, -19)
	r.sub:SetPoint("RIGHT", r, "RIGHT", -10, 0)
	r.sub:SetText(List.SubText(e.spell, e.count))
	if r.sub:IsTruncated() then r.sub:SetText(List.SubText(e.spell, e.count, true)) end
	if r.sub:IsTruncated() then r.sub:SetText(List.SubText(e.spell, e.count, true, true)) end
	r.sub:SetTextColor(Color((e.count or 0) > 0 and "TEXT" or "OFF"))
	r.sub:Show()
end

-- Keeps recipe `spell` on row `r` through the next lists (Anchor): a favorite about to be set or
-- taken off from it. want: what it is about to be set to (the menu's choice, read when the menu
-- opened); not said: the other of what it reads now. Nothing held when it reads that already (set
-- elsewhere while the menu was open): no change is coming. True when held.
function List.Hold(r, spell, want)
	if type(r) ~= "table" or not spell then return false end
	local e = rawget(r, "entry")
	local Sh = ns.Shelves
	-- (want: what the favorite will read once set; the hold lets go when the list shows it.)
	if Sh then
		local now = Sh.IsFavorite(spell) == true
		if want == nil then want = not now end
		want = want == true
		if now == want then
			hold = nil
			return false
		end
	else
		want = nil
	end
	hold = { row = r, spell = spell, copy = type(e) == "table" and e.copy == true, want = want,
		till = GetTime() + HOLD_FOR }
	return true
end

-- The game says recipe `spell`'s favorite changed (TRADE_SKILL_FAVORITES_CHANGED: Shelves.lua): a
-- hold for it waits HEARD_FOR more for the list that shows it (Shelves draws it again the frame
-- after), then lets go if the favorite still isn't as asked.
function List.Heard(spell)
	if not (hold and spell ~= nil and hold.spell == spell) then return end
	local now = GetTime()
	-- (Already past its time: let go; this change isn't the hold's.)
	if now > hold.till then
		hold = nil
		return
	end
	hold.till = math.max(hold.till, now + HEARD_FOR)
end

-- The set for recipe `spell` failed (Shelves.SetFavorite): its hold lets go, no change is coming.
function List.Release(spell)
	if hold and (spell == nil or hold.spell == spell) then hold = nil end
end

-- The controller's hints for `frame` asked again once the list is next drawn (Sh.Changed): a hint
-- worked out before the draw reads the recipe the row showed before it.
function List.HintsAfter(frame)
	hintsFor = frame
end


function List.Dirty() listDirty = true end

-- A profession just opened: the list from its top.
function List.Reset(spell)
	listDirty = true
	hold, settle = nil, nil
	offset = 0
	seek = type(spell) == "number" and spell or nil
end

function List.Count()
	if listDirty then BuildList() end
	return #entries
end

-- Scrolls the list so a recipe shows (after a pick from the queue).
function List.ShowInList(spell)
	if listDirty then BuildList() end
	for i, e in ipairs(entries) do
		if e.spell == spell then
			local shown = VisibleRows()
			if i <= offset or i > offset + shown then
				hold = nil
				offset = i - math.floor(shown / 2)
			end
			ClampOffset()
			return
		end
	end
end

-- The row a controller's cursor starts on: the picked recipe's, else the first.
function List.FirstStop()
	if not (listFrame and listFrame:IsVisible() and listRows) then return nil end
	for _, r in ipairs(listRows) do
		if r:IsShown() and r.entry and r.entry.spell and r.entry.spell == S.recipe then return r end
	end
	if listRows[1] and listRows[1]:IsShown() then return listRows[1] end
	return nil
end

-- The stand-in scroll frame for a controller's right stick (made once, by Window.lua's pad setup).
function List.PadScroller()
	if listPad then return listPad end
	listPad = Pad.Scroller({
		range = function() return math.max(0, #entries - VisibleRows()) * RowH() end,
		at = function() return offset * RowH() end,
		set = function(v)
			local n = math.floor(v / RowH() + 0.5)
			if n == offset then return end
			hold = nil
			offset = n
			stickMoving = true
			PaintList()
			stickMoving = false
		end })
	return listPad
end

local searchSerial = 0
function W.Debounce(fn)
	searchSerial = searchSerial + 1
	local serial = searchSerial
	C_Timer.After(0.15, function()
		if serial == searchSerial then fn() end
	end)
end

-- The search box, the two filters and the list, in `body` (the column under the tabs). The search
-- and filters are placed here; the list's top too, its bottom by Window.lua (it ends at the summary
-- line or the craft bar).
function List.Build(body)
	local search = API.Input(body, { search = true, hint = L["Search Recipes"],
		onChange = function(text)
			if ns.Sim and ns.Sim.On() then return end   -- (a tour's sample: Window.ShowForTour empties the box)
			text = ns.Fold(text)
			if text == filterText then return end
			filterText = text
			W.Debounce(function()
				hold = nil
				offset = 0
				ns.Window.Dirty()
			end)
		end })
	search:SetPoint("TOPLEFT", body, "TOPLEFT", PAD - 2, -8)
	search:SetPoint("RIGHT", body, "RIGHT", -(PAD - 2), 0)
	W.search = search
	Dress(search, "input")
	W.filters = { Toggle(body, L["Can Make"], "canMake"), Toggle(body, L["Skill-Ups"], "skillUps") }
	W.filters[1]:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -6, -4)
	W.filters[2]:SetPoint("LEFT", W.filters[1], "RIGHT", 4, 0)
	-- The To Learn switch (routes redesign 9a, 2026-12-16: the Missing tab became the Recipes tab's
	-- To Learn view): the filters' look, lit while the recipes not known show; a press flips between
	-- them. Right of the search box on both views (Window.lua, WindowLayout.lua place it).
	local learn = Toggle(body, L["To Learn"], "toLearn")
	function learn.Paint()
		local on = W.tab == "missing"
		if on then
			learn.text:SetTextColor(API.Accent())
			learn.line:SetColorTexture(API.Accent())
			learn.line:Show()
		else
			learn.text:SetTextColor(Color(learn:IsMouseOver() and "VALUE" or "LABEL"))
			learn.line:Hide()
		end
		learn:SetWidth(math.ceil(learn.text:GetStringWidth()) + 14)
		if W.Blz then W.Blz.Toggle(learn, on) end
	end
	learn:SetScript("OnEnter", learn.Paint)
	learn:SetScript("OnLeave", learn.Paint)
	learn:SetScript("OnClick", function()
		if ns.Window then ns.Window.SetTab(W.tab == "missing" and "recipes" or "missing") end
	end)
	learn:Hide()
	W.learn = learn


	listFrame = CreateFrame("Frame", nil, body)
	listFrame:EnableMouseWheel(true)
	listFrame:SetScript("OnMouseWheel", function(_, delta)
		hold = nil
		offset = offset - delta * 3
		PaintList()
	end)
	listFrame:SetScript("OnSizeChanged", function() List.Paint() end)
	listThumb = listFrame:CreateTexture(nil, "OVERLAY")
	listThumb:SetWidth(3)
	listThumb:Hide()
	Dress(listThumb, "scrollbar")
	W.list = listFrame
	return listFrame
end

-- Where the list starts under the body's top: the search (its own height), the filters (20) and
-- the gaps of the grid.
function List.Top()
	local sh = W.search and W.search:GetHeight() or 24
	return 8 + (sh > 0 and sh or 24) + 4 + 20 + 4
end

-- Where a page starts under a search box alone (the Missing tab's, an alt's recipes'): the box
-- and the grid's gaps.
function List.UnderSearch(box)
	local sh = box and box:GetHeight() or 24
	return 8 + (sh > 0 and sh or 24) + 6
end

-- ---------------------------------------------------------------------------------------------
-- The picked recipe's page (the detail column)
-- ---------------------------------------------------------------------------------------------

-- A link into the open chat box, through the game's own call (ChatFrameUtil.InsertLink; the old
-- ChatEdit_InsertLink only lives in the game's deprecated-API addon). True when it went in.
function ns.InsertLink(link)
	if not link then return false end
	local U = _G.ChatFrameUtil
	if U and type(U.InsertLink) == "function" then return U.InsertLink(link) and true or false end
	if type(_G.ChatEdit_InsertLink) == "function" then return _G.ChatEdit_InsertLink(link) and true or false end
	return false
end

local function Cooldown(spell)
	local cd = ns.Cooldowns and ns.Cooldowns.Sane and ns.Cooldowns.Sane(TS("GetRecipeCooldown", spell))
	if not cd then return nil end
	if cd >= 3600 then return ns.ReadyIn(cd) end
	return L["Ready in %d Min"]:format(math.max(1, math.floor(cd / 60)))
end

function List.DetailPage(d)
	local spell = S.recipe
	if not spell then
		d:Line(#entries == 0 and L["No recipe matches."] or L["Pick a recipe."], "body", "OFF")
		return
	end
	local info = TS("GetRecipeInfo", spell)
	local out = TS("GetRecipeOutputItemData", spell)
	local itemID = type(out) == "table" and out.itemID or nil
	local name = type(info) == "table" and info.name or Doc.RecipeName(spell)
	local icon = (type(out) == "table" and out.icon) or (type(info) == "table" and info.icon) or nil
	-- (Your own profession: a right-click on the name, or a controller's Y on it, opens Set Favorite /
	-- Remove Favorite, the list's menu.)
	local Sh = W.Own() and ns.Shelves or nil
	d:Row({ icon = icon, left = name, leftInk = "VALUE",
		tip = itemID and Doc.ItemTip(itemID) or Doc.SpellTip(spell),
		link = (type(out) == "table" and out.hyperlink) or TS("GetRecipeLink", spell),
		rightClick = Sh and true or nil,
		onClick = Sh and function(button, row)
			if button == "RightButton" then Sh.Menu(row, spell) end
		end or nil })
	local schematic = TS("GetRecipeSchematic", spell, false)
	if type(schematic) == "table" and schematic.quantityMax and schematic.quantityMax > 1 then
		local lo, hi = schematic.quantityMin or 1, schematic.quantityMax
		d:Line(L["Makes %s at a time."]:format(lo == hi and tostring(lo) or (lo .. "-" .. hi)), "small", "TEXT")
	end
	local reqs = TS("GetRecipeRequirements", spell)
	if type(reqs) == "table" and #reqs > 0 then
		local words = {}
		for _, r in ipairs(reqs) do
			if type(r) == "table" and r.name then
				local cr, cg, cb = Color(r.met and "GOOD" or "BAD")
				words[#words + 1] = Hex(cr, cg, cb) .. r.name .. "|r"
			end
		end
		if #words > 0 then d:Line(L["Needs %s"]:format(table.concat(words, ", ")), "small", "TEXT") end
	end
	local cd = Cooldown(spell)
	if cd then d:Line(cd, "small", "WARN") end
	if type(info) == "table" and info.disabled and info.disabledReason then
		d:Line(info.disabledReason, "small", "BAD")
	end
	local chance = Pages.Skill(d, spell)
	-- (New Layout (Preview): each material's bags/need for the count in the box, Missing n or Enough. DDS-09 2c)
	Pages.Cost(d, spell, chance, Preview() and { have = true, want = math.max(1, List.CountWanted()) } or { have = true })
	Pages.Worth(d, spell)
	local who = ns.Store and ns.Store.WhoKnows(spell, false, true)
	if type(who) == "table" and #who > 0 then
		d:Heading(L["Also Known By"])
		d:Line(table.concat(who, ", "), "small", "TEXT")
	end
end

-- ---------------------------------------------------------------------------------------------
-- The summary line
-- ---------------------------------------------------------------------------------------------
-- The picked recipe's headline above the craft bar: its name and chance of a point, then what its
-- materials cost and what it sells for. A press opens the details (or closes them). Its texts wrap
-- rather than being cut, and the line is as tall as they are (40 for one line each).

local summary

function List.BuildSummary(body)
	local b = CreateFrame("Button", nil, body)
	b:SetHeight(State.SUMMARY)
	local line = b:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, 0)
	line:SetPoint("TOPRIGHT", 0, 0)
	Faint(line, 0.06)
	b.wash = Wash(b, "BACKGROUND", 0.05)
	b.wash:SetAllPoints()
	b.wash:Hide()
	b.right = Text(b, "body", "RIGHT")
	b.right:SetPoint("TOPRIGHT", b, "TOPRIGHT", -PAD, -5)
	b.right:SetWordWrap(false)
	b.name = Text(b, "body")
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(true)
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", PAD, -5)
	b.sub = Text(b, "small")
	b.sub:SetJustifyH("LEFT")
	b.sub:SetWordWrap(true)
	b:SetScript("OnEnter", function(self) self.wash:Show() end)
	b:SetScript("OnLeave", function(self) self.wash:Hide() end)
	b:SetScript("OnClick", function() ns.Window.ToggleDetails() end)
	summary = b
	W.summary = b
	return b
end

-- What the bags cover of `want` crafts of `spell` (New Layout (Preview)'s summary, DDS-09 2b): { covered,
-- want, shorts = { { item, n } } } from one craft's materials (Calc.Cost's rows) and this character's bags
-- (Store.Count's bags). nil without materials.
function List.Shortfall(spell, want)
	want = math.max(1, tonumber(want) or 1)
	local cost = spell and Calc.Cost(spell)
	if type(cost) ~= "table" or type(cost.rows) ~= "table" or #cost.rows == 0 then return nil end
	local covered, shorts = want, {}
	for _, m in ipairs(cost.rows) do
		local per = m.count or 0
		if per > 0 then
			local c = ns.Store and ns.Store.Count and ns.Store.Count(m.itemID)
			local bags = type(c) == "table" and (c.bags or 0) or 0
			covered = math.min(covered, math.floor(bags / per))
			local short = per * want - bags
			if short > 0 then shorts[#shorts + 1] = { m.itemID, short } end
		end
	end
	return { covered = math.max(0, covered), want = want, shorts = shorts }
end

-- The preview's line under the name, one key each: "3 of 5 Crafts Covered · Short: 6 Light Leather" ("… and 1 More"
-- with more short), or "5 of 5 Crafts Covered" with nothing short, for the count in the
-- box. Nothing for a recipe not learned or someone's linked ones.
function List.CoverLines(spell)
	if not Preview() or Linked() then return nil end
	local info = TS("GetRecipeInfo", spell)
	if not (type(info) == "table" and info.learned) then return nil end
	local f = List.Shortfall(spell, List.CountWanted())
	if not f then return nil end
	if #f.shorts == 0 then return { text = L["%d of %d Crafts Covered"]:format(f.covered, f.want), ink = "GOOD" } end
	local first = f.shorts[1]
	local name = Doc.ItemName(first[1]) or "?"
	if #f.shorts > 1 then
		return { text = L["%d of %d Crafts Covered · Short: %d %s and %d More"]:format(f.covered, f.want, first[2], name, #f.shorts - 1), ink = "WARN" }
	end
	return { text = L["%d of %d Crafts Covered · Short: %d %s"]:format(f.covered, f.want, first[2], name), ink = "WARN" }
end

-- Filled for the picked recipe; returns its height (0 while hidden).
function List.PaintSummary(show)
	local b = summary
	if not b then return 0 end
	local spell = S.recipe
	if not show or not spell or S.mode ~= "win" then
		b:Hide()
		return 0
	end
	local width = W.col
	local chance, _, state = Calc.Chance(spell, S.skill or 0, S.max)
	-- (Show Skill-Up Chance off: the line's right side left empty, the name taking its room.)
	if state ~= "unknown" and not Linked() and ns.Get("skillChance") ~= false then
		local step = Calc.Step(spell) or 4
		b.right:SetText(L["%s Chance"]:format(Doc.Pct(chance)))
		b.right:SetTextColor(DiffColor(math.min(4, math.max(1, step))))
	else
		b.right:SetText("")
	end
	local rw = math.ceil(b.right:GetStringWidth())
	b.name:SetWidth(math.max(40, width - 2 * PAD - (rw > 0 and rw + 10 or 0)))
	b.name:SetText(Doc.RecipeName(spell))
	b.name:SetTextColor(Color("VALUE"))
	local parts = {}
	local cost = Calc.Cost(spell)
	if type(cost) == "table" and #cost.rows > 0 then
		-- (One craft's materials; with a material unpriced, no partial sum: it would read too low.)
		if cost.complete == false then
			parts[#parts + 1] = L["Materials per Craft: No Price Yet"]
		else
			parts[#parts + 1] = (cost.ah and L["Materials per Craft (Estimate): %s"] or L["Materials per Craft: %s"]):format(Calc.Money(cost.total))
		end
	end
	-- (What it sells for, only by a way that clears the profit floors: Calc.Verdict's "Profit per
	-- Craft". A way under them, or at a loss, is left out here; the recipe page says why.)
	local worth = Calc.Worth(spell)
	for _, route in ipairs(type(worth) == "table" and worth.routes or {}) do
		local v = Calc.Verdict and Calc.Verdict(spell, route.label)
		if v and v.amount and v.ink == "GOOD" then
			-- (Its value there is an Auction House price, its own or what it disenchants into: an estimate. A
			-- vendor's is the price itself.)
			parts[#parts + 1] = (route.label == "Vendor" and L["Sells for %s per Craft"] or L["Sells for %s per Craft (Estimate)"]):format(Calc.Money(route.value))
			break
		end
	end
	local nameH = math.ceil(b.name:GetStringHeight())
	b.sub:ClearAllPoints()
	b.sub:SetPoint("TOPLEFT", b, "TOPLEFT", PAD, -(5 + nameH + 2))
	b.sub:SetWidth(math.max(40, width - 2 * PAD))
	b.sub:SetText(table.concat(parts, " · "))
	b.sub:SetTextColor(Color("TEXT"))
	local subH = #parts > 0 and math.ceil(b.sub:GetStringHeight()) or 0
	-- (New Layout (Preview): what the bags cover of the count, and what is short, without hovering.)
	local cover = List.CoverLines(spell)
	if cover then
		if not b.cover then
			b.cover = Text(b, "small")
			b.cover:SetJustifyH("LEFT")
			b.cover:SetWordWrap(true)
		end
		b.cover:ClearAllPoints()
		b.cover:SetPoint("TOPLEFT", b, "TOPLEFT", PAD, -(5 + nameH + 2 + subH + (subH > 0 and 2 or 0)))
		b.cover:SetWidth(math.max(40, width - 2 * PAD))
		b.cover:SetText(cover.text)
		b.cover:SetTextColor(Color(cover.ink))
		b.cover:Show()
		subH = subH + (subH > 0 and 2 or 0) + math.ceil(b.cover:GetStringHeight())
	elseif b.cover then
		b.cover:Hide()
	end
	local h = math.max(State.SUMMARY, 5 + nameH + 2 + subH + 6)
	b:SetHeight(h)
	b:Show()
	return h
end

-- ---------------------------------------------------------------------------------------------
-- The craft bar
-- ---------------------------------------------------------------------------------------------

local BAR = State.FOOT
local LIFT = 32                     -- how far above the bottom row the second row sits
local craftBar, countBox
local PaintCraftBar
local amount                        -- the count box's amount (Craft.AmountBox)

-- The bar's buttons fitted to their words (longer in some languages), never narrower than the
-- design's widths. When they don't fit one row of the column, the count and Queue go on a row of
-- their own above (true: two rows). The sum is WindowState's, so the tests check it.
-- The buttons' own places on the bar (as the bar is built). Put back on each fit: the Blizzard
-- Layout lays them out its own way (WindowLayout.lua's FitBar), and a switch back or a run under
-- way finds them here again.
function List.AnchorBar(cb)
	cb.make:ClearAllPoints()
	cb.make:SetPoint("RIGHT", cb, "BOTTOMRIGHT", -PAD, BAR / 2)
	cb.max:ClearAllPoints()
	cb.max:SetPoint("RIGHT", cb.make, "LEFT", -8, 0)
	cb.plus:ClearAllPoints()
	cb.plus:SetPoint("RIGHT", cb.max, "LEFT", -8, 0)
	countBox:ClearAllPoints()
	countBox:SetPoint("RIGHT", cb.plus, "LEFT", -4, 0)
	cb.minus:ClearAllPoints()
	cb.minus:SetPoint("RIGHT", countBox, "LEFT", -4, 0)
	cb.queue:ClearAllPoints()
	cb.queue:SetPoint("RIGHT", cb.minus, "LEFT", -8, 0)
end

local function FitButtons(cb)
	List.AnchorBar(cb)
	-- (Blizzard Layout: Create All, the count and Create on the game's places; nil when it isn't
	-- on, or the bar shows a run's buttons.)
	local laid = W.Lay and W.Lay.FitBar(cb, countBox)
	if laid ~= nil then return laid end
	local least = State.LEAST
	cb.make.FitWidth(least.make)
	cb.max.FitWidth(least.max)
	cb.queue.FitWidth(least.queue)
	cb.stop.FitWidth(least.stop)
	local two = State.CraftBarTwoRows({ make = cb.make:GetWidth(), max = cb.max:GetWidth(), plus = cb.plus:GetWidth(),
		count = countBox:GetWidth(), minus = cb.minus:GetWidth(), queue = cb.queue:GetWidth() }, W.col)
	cb.plus:ClearAllPoints()
	if two then
		cb.plus:SetPoint("RIGHT", cb, "BOTTOMRIGHT", -PAD, BAR / 2 + LIFT)
	else
		cb.plus:SetPoint("RIGHT", cb.max, "LEFT", -8, 0)
	end
	return two
end

-- The secure Stop kept honest for what the bar draws now (WindowState.StopAction says what to do;
-- Craft.lua says why it can only be moved out of a fight). wanted: the bar's Stop is showing.
local function SyncStop(wanted)
	local cb = craftBar
	if not cb then return end
	local same = wanted and State.SameRect(Craft.RectOf(cb.stop), Craft.StopRect()) or false
	local act = State.StopAction(InCombatLockdown(), Craft.StopShown(), wanted, same)
	cb.stop.SetOff(false)
	if act == "place" then
		Craft.PlaceStop(cb.stop)
	elseif act == "hide" then
		Craft.PlaceStop(nil)
	elseif act == "keep" then
		Craft.StopFace(false)
	elseif act == "face" then
		-- (The secure Stop is somewhere else and can't come here in a fight: it shows its own face
		-- there, and the bar draws no Stop that a click would not reach.)
		cb.stop:Hide()
		Craft.StopFace(true)
	elseif wanted then
		-- (A craft begun in a fight: no secure Stop can be brought. The bar's Stop is drawn off.)
		cb.stop.SetOff(true)
	end
end
List.SyncStop = SyncStop

-- The count box's amount, for the recipe it was set for (Craft.AmountBox: the picked recipe's queue
-- entry's remaining count, else what the route's step still needs, else 1; a number typed stands
-- while that recipe is picked).
local function CountWanted() return amount.Read(S.recipe) end

-- A queue entry picked on the Queue tab: the box takes its remaining count, and Create makes it.
function List.TakeEntry(e) amount.Take(e) end

-- The crafting queue's next entry for the open profession (your own), as the Queue tab's Craft
-- Next takes it: the entry, or nil.
local function QueueNext()
	if not W.Own() or not ns.Queue or not ns.Queue.NextHere then return nil end
	return (ns.Queue.NextHere())
end

-- The recipe the bar is for: the one being made while a run is under way (on any tab); rolled up,
-- the queue's next for this profession when it has one (WindowState.RolledBar: the rolled-up
-- window says what its bar acts on, the queue before the pick); else the picked one.
local function BarSpell()
	local run = Craft.Making()
	if run then return run.spell end
	if W.Rolled() then
		local q = QueueNext()
		if q then return q.spell, q end
	end
	return S.recipe
end

-- Whether the bar shows: your own profession with a recipe, on the Recipes tab or rolled up
-- (rolled up also with nothing picked but something queued for it); a run under way, on any tab;
-- a secure Stop a fight is keeping out.
local function BarShown(held)
	if held or Craft.Making() then return true end
	if not W.Own() then return false end
	if W.Rolled() then return S.recipe ~= nil or QueueNext() ~= nil end
	return S.recipe ~= nil and W.tab == "recipes"
end

-- Whether there is a craft bar to roll the window up to (BarShown's rule for a rolled-up window):
-- a run under way, a secure Stop a fight keeps out, or your own profession with a recipe picked
-- or one queued.
function List.CanRoll()
	if Craft.Making() or (InCombatLockdown() and Craft.StopShown()) then return true end
	return W.Own() and (S.recipe ~= nil or QueueNext() ~= nil)
end

-- Rolled up, the bar's own line: what it acts on (the queue's next, or the picked recipe). A press
-- unrolls the window onto the tab that has it. text; own: on a line of its own above the buttons
-- (the picked recipe: the buttons take the whole row), else at the row's left beside the one
-- button (the queue's next), `room` wide. Wrapped, never cut: returns how much taller the bar is for it.
local function PaintWhat(cb, text, ink, own, room, top, tab)
	local what = cb.what
	if not text then
		what:Hide()
		return 0
	end
	what.tab = tab
	what.text:SetText(text)
	what.text:SetTextColor(Color(ink))
	what.ink = ink
	local wide = math.max(60, room)
	what.text:SetWidth(wide)
	local high = math.max(16, math.ceil(what.text:GetStringHeight() or 16))
	what:SetSize(wide + 12, high + 4)
	what:ClearAllPoints()
	what:Show()
	if own then
		what:SetPoint("TOPLEFT", cb, "TOPLEFT", PAD - 6, -(top + 6))
		return high + 8
	end
	-- (Beside the button, centered on the buttons' row; a name of three lines or more lifts the bar.)
	local extra = math.max(0, high + 4 - (BAR - 8))
	what:SetPoint("LEFT", cb, "BOTTOMLEFT", PAD - 6, BAR / 2 + extra / 2)
	return extra
end

-- The width the craft bar's one row asks of the column, with its words at their reserved longest:
-- the longer of Create and Enchant, "Max 999", Queue. Window.lua sizes the column from it
-- (WindowState.Column) before the bar is painted, so the bar is one row in every language a
-- column of up to 520 holds it in, and the column does not change with the pick. (It sets the
-- buttons' words to measure them: PaintCraftBar, which Window.lua's Render calls next, sets the
-- ones that show.)
function List.CraftBarNeed()
	local cb = craftBar
	if not cb then return nil end
	local least = State.LEAST
	local function Wide(b, text, min)
		b.text:SetText(text)
		b.FitWidth(min)
		return b:GetWidth()
	end
	local make = math.max(Wide(cb.make, L["Create"], least.make), Wide(cb.make, L["Enchant"], least.make))
	local max = Wide(cb.max, L["Max %d"]:format(999), least.max)
	local queue = Wide(cb.queue, L["Queue"], least.queue)
	return State.CraftBarNeed({ make = make, max = max, plus = cb.plus:GetWidth(), count = countBox:GetWidth(),
		minus = cb.minus:GetWidth(), queue = queue })
end

-- The progress line: 2 px in the accent along the bar's top edge, as wide as the run is far.
local function PaintProgress(cb)
	local p = Craft.Progress()
	if not p then
		cb.prog:Hide()
		cb.progBack:Hide()
		return
	end
	local w = cb:GetWidth()
	if not w or w <= 0 then w = W.col end
	cb.progBack:Show()
	cb.prog:SetColorTexture(API.Accent())
	cb.prog:SetWidth(math.max(1, w * p))
	cb.prog:Show()
end

PaintCraftBar = function()
	if not craftBar then return 0 end
	local cb = craftBar
	local making = Craft.Making()
	-- (A Stop that can't be put away in a fight stays drawn where it is, so what you see is what
	-- a click does.)
	local held = InCombatLockdown() and Craft.StopShown()
	if not BarShown(held) then
		cb:Hide()
		SyncStop(false)
		return 0
	end
	cb:Show()
	local spell, nextUp = BarSpell()
	local rolled = W.Rolled()
	local info = spell and TS("GetRecipeInfo", spell) or nil
	local enchant = type(info) == "table" and info.isEnchantingRecipe == true
	local verb = type(info) == "table" and info.alternateVerb
	if type(verb) ~= "string" or verb == "" then verb = enchant and L["Enchant"] or L["Create"] end
	local can = spell and Craft.Count(spell) or 0
	local blocked = type(info) == "table" and info.disabled == true
	-- An enchant: its item row above the buttons (the item it goes on, Auto-replace).
	local ench = cb.ench
	local base = BAR
	if enchant then
		ench:Show()
		ench:Update(spell, W.col)
		-- (As tall as its item's name and hint wrap to: 46 for a line each. EnchantRow.lua)
		base = BAR + ench:GetHeight()
	else
		ench:Hide()
		ench.target = nil
	end
	cb:SetHeight(base)
	cb.what:Hide()
	-- Rolled up, the queue's count on the left (a press unrolls onto the Queue tab). Not while the
	-- bar is for the queue's next itself: its own line says what waits.
	-- (As many as the tab it opens shows: Queue.View.)
	local queued = rolled and not nextUp and ns.Queue and #ns.Queue.Of(ns.Queue.View()) or 0
	if queued > 0 then
		cb.queued.text:SetText(L["Queue (%d)"]:format(queued))
		cb.queued:SetWidth(math.ceil(cb.queued.text:GetStringWidth()) + 12)
		cb.queued:Show()
	else
		cb.queued:Hide()
	end
	PaintProgress(cb)
	cb:SetScript("OnUpdate", (making or Craft.StopShown()) and cb.Tick or nil)
	-- An enchant run between two enchants: Next (one enchant a click) and Done in place of the buttons.
	if making and making.paused then
		cb.stop:Hide()
		SyncStop(false)
		cb.queue:Hide()
		countBox:Hide()
		cb.minus:Hide()
		cb.plus:Hide()
		cb.status:SetText(L["%d of %d Done"]:format(making.done, making.count))
		cb.status:ClearAllPoints()
		cb.status:SetPoint("RIGHT", cb.max, "LEFT", -12, 0)
		cb.status:SetTextColor(Color("LABEL"))
		cb.status:Show()
		cb.make.text:SetText(L["Next (%d Left)"]:format(making.count - making.done))
		if ns.Guide then ns.Guide.Offer("enchant") end
		cb.make.SetOff(false)
		cb.make:Show()
		cb.max.text:SetText(L["Done"])
		cb.max.SetOff(false)
		cb.max:Show()
		FitButtons(cb)
		List.FitStatus(cb, cb.max)
		return base
	end
	if making or held then
		if making then
			local words = L["Making %d of %d"]:format(math.min(making.done + 1, making.count), making.count)
			-- (Rolled up nothing else names the recipe: the status does.)
			if rolled and making.spell then words = Doc.RecipeName(making.spell) .. " · " .. words end
			cb.status:SetText(words)
		else
			cb.status:SetText(L["Stopped"])
		end
		cb.status:SetTextColor(API.Accent())
		cb.status:Show()
		cb.status:ClearAllPoints()
		cb.status:SetPoint("RIGHT", cb.stop, "LEFT", -12, 0)
		cb.make:Hide()
		cb.max:Hide()
		cb.queue:Hide()
		countBox:Hide()
		cb.minus:Hide()
		cb.plus:Hide()
		cb.stop:Show()
		FitButtons(cb)
		List.FitStatus(cb, cb.stop)
		SyncStop(true)
		return base
	end
	cb.status:Hide()
	cb.stop:Hide()
	SyncStop(false)
	-- Rolled up with something queued for this profession: the bar is the queue's next (the Queue
	-- tab's Craft Next, in less space): what it is and how many wait behind it, and one button.
	if rolled and nextUp then
		local model = State.RolledBar(false, { count = Craft.Will(spell, nextUp.count, nil, nextUp), can = can, blocked = blocked }, nil)
		cb.queue:Hide()
		countBox:Hide()
		cb.minus:Hide()
		cb.plus:Hide()
		cb.max:Hide()
		-- (Not all of them at once, as short of materials for the rest: how many, on the button.)
		cb.make.text:SetText(model.short and L["Craft Next"] or Craft.Words(L["Craft Next"], spell, nextUp.count, nextUp))
		cb.make.FitWidth(State.LEAST.make)
		cb.make.SetOff(model.off)
		cb.make:Show()
		local words = L["Queue: %s x %d"]:format(Doc.RecipeName(nextUp.spell), nextUp.count)
		local more = #ns.Queue.Of(S.line) - 1      -- (behind it, in this profession)
		if more > 0 then words = words .. " · " .. L["+%d More"]:format(more) end
		-- (Off as it is still to learn, or short of materials: the Queue tab's reason, Pages.LearnWord.)
		if model.short then words = words .. "\n" .. (Pages.LearnWord and Pages.LearnWord(spell) or L["Short of Materials"]) end
		local room = W.col - PAD - cb.make:GetWidth() - 12 - PAD
		local h = base + PaintWhat(cb, words, model.short and "WARN" or "VALUE", false, room, 0, "queue")
		cb:SetHeight(h)
		return h
	end
	cb.make.text:SetText(verb)
	cb.make:Show()
	cb.queue:Show()
	cb.verb = nil          -- (its words are set just below, not by the box's own change)
	amount.Fill(spell)
	-- (Asked for more than a press makes, as more than the materials: the button says how many.)
	cb.verb = verb
	cb.make.text:SetText(Craft.Words(verb, spell, CountWanted(), amount.Entry()))
	countBox:Show()
	cb.minus:Show()
	cb.plus:Show()
	cb.max:Show()
	-- "Max" puts all you can make into the count (what Create All did in one press, in two).
	cb.max.text:SetText(can > 0 and L["Max %d"]:format(can) or L["Max"])
	local h = base
	if FitButtons(cb) then
		h = base + LIFT
		cb:SetHeight(h)
	end
	-- (Rolled up: the picked recipe's name on a line of its own over the buttons, which take the
	-- whole row; the bar is that line taller. Never an anonymous bar.)
	if rolled and spell then
		local grown = PaintWhat(cb, Doc.RecipeName(spell), "VALUE", true, W.col - 2 * PAD, 0, "recipes")
		if enchant then
			-- (An enchant's item row goes under the name.)
			ench:ClearAllPoints()
			ench:SetPoint("TOPLEFT", cb, "TOPLEFT", 0, -grown)
			ench:SetPoint("TOPRIGHT", cb, "TOPRIGHT", 0, -grown)
		end
		h = h + grown
		cb:SetHeight(h)
	elseif enchant then
		ench:ClearAllPoints()
		ench:SetPoint("TOPLEFT", cb, "TOPLEFT", 0, 0)
		ench:SetPoint("TOPRIGHT", cb, "TOPRIGHT", 0, 0)
	end
	-- (An enchant with no item yet: the game would ask for a click on one, once; with one kept,
	-- as many as asked go on it.)
	local noItem = enchant and not ench.target
	cb.make.SetOff(blocked or can < 1)
	cb.max.SetOff(blocked or can < 1 or noItem)
	-- (Rolled up with the queue's count: it gives way when the buttons need the row.)
	if cb.queued:IsShown() then
		local need = State.CraftBarNeed({ make = cb.make:GetWidth(), max = cb.max:GetWidth(), plus = cb.plus:GetWidth(),
			count = countBox:GetWidth(), minus = cb.minus:GetWidth(), queue = cb.queue:GetWidth() })
		if need + cb.queued:GetWidth() + 8 > W.col then cb.queued:Hide() end
	end
	return h
end
List.PaintCraftBar = function() return PaintCraftBar() end

-- The status words ("Making 3 of 12") left of `anchor`, and the queue's count left of them: the
-- count gives way first when the column has no room for both, and the status wraps onto two lines
-- rather than being cut.
function List.FitStatus(cb, anchor)
	local room = W.col - PAD - anchor:GetWidth() - 12 - PAD
	if cb.make:IsShown() and anchor ~= cb.make then room = room - cb.make:GetWidth() - 8 end
	local sw = math.ceil(cb.status:GetUnboundedStringWidth())
	if cb.queued:IsShown() and sw + 12 + cb.queued:GetWidth() > room then cb.queued:Hide() end
	cb.status:SetWidth(math.max(40, math.min(sw + 2, room)))
end

function List.BuildCraftBar(parent)
	local cb = CreateFrame("Frame", nil, parent)
	cb:SetHeight(BAR)
	local line = cb:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, 0)
	line:SetPoint("TOPRIGHT", 0, 0)
	Faint(line, 0.06)
	-- The progress line: our own 2 px in the accent (no cast-bar art), over a faint track.
	cb.progBack = cb:CreateTexture(nil, "ARTWORK", nil, 1)
	cb.progBack:SetHeight(2)
	cb.progBack:SetPoint("TOPLEFT", 0, 0)
	cb.progBack:SetPoint("TOPRIGHT", 0, 0)
	Faint(cb.progBack, 0.08)
	cb.progBack:Hide()
	cb.prog = cb:CreateTexture(nil, "ARTWORK", nil, 2)
	cb.prog:SetHeight(2)
	cb.prog:SetPoint("TOPLEFT", 0, 0)
	cb.prog:Hide()
	-- While something is being made (or a fight keeps the secure Stop out): the line follows the
	-- cast, and the secure Stop follows the bar's Stop wherever a move, a resize or a change of
	-- state put it (a fight aside: SyncStop).
	cb.Tick = function(self)
		PaintProgress(self)
		local wanted = self.stop:IsShown()
		if not State.SameRect(Craft.RectOf(self.stop), Craft.StopRect()) then
			if wanted or Craft.StopShown() then SyncStop(wanted) end
		end
	end

	cb.make = API.Button(cb, L["Create"], 24)
	-- (Create in DaylightUI's main-action look, as on its own profession window: 1.8 on.)
	if type(API.MainButton) == "function" then pcall(API.MainButton, cb.make, true) end
	cb.make:SetWidth(State.LEAST.make)
	-- (The buttons sit on the bar's bottom row: an enchant's item row goes above them.)
	cb.make:SetPoint("RIGHT", cb, "BOTTOMRIGHT", -PAD, BAR / 2)
	cb.make:SetScript("OnClick", function()
		local run = Craft.Making()
		if run and run.paused then
			Craft.Continue()
			return
		end
		-- (Rolled up with something queued for this profession the bar is the queue's next: made
		-- as the Queue tab's Craft Next makes it, worked out at the press, not from what was drawn.)
		local _, nextUp = BarSpell()
		if nextUp then
			local model = State.RolledBar(false, { count = Craft.Will(nextUp.spell, nextUp.count, nil, nextUp), can = Craft.Count(nextUp.spell) }, nil)
			if not model.off then Craft.Make(nextUp.spell, model.make, nil, nextUp) end
			return
		end
		local spell = S.recipe
		if not spell then return end
		-- (An enchant goes on its kept item, as many times as asked: Craft.Make finds it.)
		local n = CountWanted()
		Craft.Make(spell, n, nil, amount.Entry())
	end)
	cb.max = API.Button(cb, L["Max"], 24)
	cb.max:SetWidth(State.LEAST.max)
	cb.max:SetPoint("RIGHT", cb.make, "LEFT", -8, 0)
	cb.max:SetScript("OnClick", function()
		local run = Craft.Making()
		if run and run.paused then
			Craft.Cancel()
			return
		end
		local spell = S.recipe
		local n = spell and Craft.Count(spell) or 0
		-- (Blizzard Layout: it is Create All, all you can make at once, as the game's; a Shift-click
		-- still puts that many into the count, as Max does.)
		if n > 0 and W.Lay and W.Lay.Active() and not IsShiftKeyDown() then
			Craft.Make(spell, n)
			return
		end
		if n > 0 then
			amount.Read(spell)          -- (the box is this recipe's, then Max)
			countBox:SetText(tostring(n))
		end
	end)

	cb.plus = API.Button(cb, "+", 24)
	cb.plus:SetWidth(State.LEAST.plus)
	cb.plus:SetPoint("RIGHT", cb.max, "LEFT", -8, 0)
	countBox = API.Input(cb, { numeric = true })
	countBox:SetSize(State.LEAST.count, 24)
	countBox:SetPoint("RIGHT", cb.plus, "LEFT", -4, 0)
	countBox:SetText("1")
	countBox:SetJustifyH("CENTER")
	cb.count = countBox
	amount = Craft.AmountBox(countBox)
	-- (A number typed, or +, - and Max: Create says so when a press makes another number than that.
	-- Laid out again only when its words change, for its width.)
	countBox:HookScript("OnTextChanged", function()
		if ns.Sim and ns.Sim.On() then return end
		if not (cb.verb and countBox:IsShown() and cb.make:IsShown()) then return end
		if cb.make.text:GetText() ~= Craft.Words(cb.verb, S.recipe, CountWanted(), amount.Entry()) then ns.Window.Relayout() end
	end)
	cb.minus = API.Button(cb, "-", 24)
	cb.minus:SetWidth(State.LEAST.minus)
	cb.minus:SetPoint("RIGHT", countBox, "LEFT", -4, 0)
	local function Step(by)
		local n = math.max(1, CountWanted() + by)
		countBox:SetText(tostring(n))
	end
	cb.plus:SetScript("OnClick", function() Step(IsShiftKeyDown() and 10 or 1) end)
	cb.minus:SetScript("OnClick", function() Step(IsShiftKeyDown() and -10 or -1) end)

	cb.queue = API.Button(cb, L["Queue"], 24)
	cb.queue:SetWidth(State.LEAST.queue)
	cb.queue:SetPoint("RIGHT", cb.minus, "LEFT", -8, 0)
	cb.queue:SetScript("OnClick", function()
		local spell = S.recipe
		if not spell or not ns.Queue then return end
		ns.Queue.Add(spell, CountWanted())
		amount.Hold()
	end)

	-- (An enchant's item row: EnchantRow.lua, shared with the docked pane.)
	cb.ench = ns.EnchantRow.New(cb, { pad = PAD, onChange = function() ns.Window.Relayout() end })
	cb.ench:SetPoint("TOPLEFT", cb, "TOPLEFT", 0, 0)
	cb.ench:SetPoint("TOPRIGHT", cb, "TOPRIGHT", 0, 0)

	cb.stop = API.Button(cb, L["Stop"], 24)
	cb.stop:SetWidth(State.LEAST.stop)
	cb.stop:SetPoint("RIGHT", cb, "BOTTOMRIGHT", -PAD, BAR / 2)
	-- (The secure Stop laid over it takes the click: Craft.PlaceStop. A controller's A on it stops
	-- through DaylightUI's own secure button: the window's padKeys.)
	cb.stop:EnableMouse(false)
	cb.stop:Hide()
	cb.status = Text(cb, "body", "RIGHT")
	cb.status:SetPoint("RIGHT", cb.stop, "LEFT", -12, 0)
	cb.status:SetWordWrap(true)
	cb.status:Hide()

	-- Rolled up: the queue's count on the left; a press unrolls the window onto the Queue tab.
	cb.queued = CreateFrame("Button", nil, cb)
	cb.queued:SetHeight(24)
	cb.queued:SetPoint("LEFT", cb, "BOTTOMLEFT", PAD - 6, BAR / 2)
	cb.queued.text = Text(cb.queued, "small")
	cb.queued.text:SetPoint("CENTER", 0, 0)
	cb.queued.text:SetTextColor(Color("LABEL"))
	cb.queued:SetScript("OnEnter", function(self) self.text:SetTextColor(Color("VALUE")) end)
	cb.queued:SetScript("OnLeave", function(self) self.text:SetTextColor(Color("LABEL")) end)
	cb.queued:SetScript("OnClick", function()
		ns.Window.SetRolled(false)
		ns.Window.SetTab("queue")
	end)
	cb.queued:Hide()

	-- Rolled up: what the bar acts on (PaintWhat). A press unrolls the window onto its tab.
	cb.what = CreateFrame("Button", nil, cb)
	cb.what.text = Text(cb.what, "body")
	cb.what.text:SetPoint("LEFT", 6, 0)
	cb.what.text:SetJustifyH("LEFT")
	cb.what.text:SetWordWrap(true)
	cb.what:SetScript("OnEnter", function(self) self.text:SetTextColor(Color("ACCENT")) end)
	cb.what:SetScript("OnLeave", function(self) self.text:SetTextColor(Color(self.ink or "VALUE")) end)
	cb.what:SetScript("OnClick", function(self)
		ns.Window.SetRolled(false)
		if self.tab then ns.Window.SetTab(self.tab) end
	end)
	cb.what:Hide()

	for _, k in ipairs({ "make", "max", "minus", "plus", "queue", "stop" }) do Dress(cb[k], "button") end
	Dress(countBox, "input")
	craftBar = cb
	W.craftBar = cb
	return cb
end

function List.CountWanted() return CountWanted() end
