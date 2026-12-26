-- Glowey's Recipes: Card Look (Preview), the switch's frame (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md). A second way to lay out
-- the same window, as the Blizzard Layout is (WindowLayout.lua): Window.lua's Render asks Look.Shape right after that
-- one, and it places the window's own frames (its header, its docs, the recipe list, the craft bar) in one frame
-- State.LOOK_W wide: a tab row of its own with every part of a profession on a tab, the page's left column, its right column always
-- open, and a foot for the Next Action bar over the craft bar. Off (Preview.Cards, WindowPreview.lua) or rolled up,
-- every frame is back where Window.lua's own layout has it (Look.PutBack) and that layout draws.
-- Nothing is made or moved before the look is first on.
--
-- A PAGE (the other files of this folder) gives:
--   Page.Draw(left, right, ctx, bold)   draws into the window's docs (Doc.lua), begun and finished here, errors caught.
--       left   the left column's doc; nil on the Recipes tab, whose left column is the window's own recipe list
--       right  the right column's doc; nil on a page that takes the whole width
--              (Both through ns.Cards.Fit: the look's button height, and amounts inside their edge.)
--       ctx    the window's page context (ctx.redraw, ctx.pick, ctx.make, ctx.pickMissing)
--       bold   true in the Bold style
--   Page.Tabs = { [tab] = true }        optional: the tabs it draws (none named: every tab it is asked for)
--   Page.Columns(tab, bold)             optional: the left column's width; Look.WIDE for a page without a right column
-- Without a Draw for a tab, the tab shows today's page. ns.Cards.Bar(frame, ctx, bold) fills the Next Action bar and
-- answers its height (0: none).
local _, ns = ...
if not ns.ok then return end

local State, List, Menu = ns.WinState, ns.WinList, ns.WinMenu
local Doc, Pages = ns.Doc, ns.Pages
local W, S, L, API = ns.Win, ns.state, ns.L, ns.API
local Color = Doc.Color
local PAD = State.PAD

local Look = {}
ns.Look, W.Look = Look, Look

Look.WIDE = State.LOOK_W                    -- a page across the whole width
Look.LEFT = 400                             -- the left column
Look.RIGHT = State.LOOK_W - Look.LEFT       -- and the right one (360, today's details)

local laid = false        -- the window's frames are in this look's places
local colBefore           -- the column's width in the window's own layout
local row, under, bar     -- the tab row, the line under it, the Next Action bar's place
local tabs, tabOf = {}, {}      -- the tabs on show in order; every tab made, by its key
local routeSpell          -- the step's recipe the right column last showed on the Route tab

local function Style() return ns.Preview and ns.Preview.Cards and ns.Preview.Cards() or nil end

-- "standard" or "bold" while the look is on, else nil.
Look.Style = Style

-- Whether this look lays the window out now: it is on, there is a window, and it isn't rolled up.
function Look.On()
	return Style() ~= nil and W.win ~= nil and not W.Rolled()
end

-- Whether a tab of the look's own (State.LOOK_KEYS) is there for the open profession: Profit with its plugin,
-- Specialization where the profession has one.
function Look.Shows(key)
	if key == "profit" then return ns.ExtraTabs ~= nil and ns.ExtraTabs.profit ~= nil end
	if key == "spec" then
		local R = ns.Route
		if S.mode ~= "win" or not S.line or S.linked or not (R and R.Specs) then return false end
		local rows = R.Specs(S.line)
		return type(rows) == "table" and rows[1] ~= nil
	end
	return true
end

-- What the look's pages keep (DaylightRecipesDB.win.look), made on the first ask: from = "queue" or "route", whose
-- materials the Materials tab shows. (How the look looks is all in the options: Core.lua's Card Look group.)
function Look.Memory()
	local win = W.DB()
	win.look = type(win.look) == "table" and win.look or {}
	return win.look
end

-- For a controller's LB / RB and the tours (Window.lua): the tabs on show in order, and one by its key.
function Look.Tabs() return tabs end
function Look.TabOf() return tabOf end
-- How far under the header the pages start (the tab row's height now), and the Next Action bar's frame.
function Look.Top() return row and row:IsShown() and row:GetHeight() or 0 end
function Look.Bar() return bar end

-- ---------------------------------------------------------------------------------------------
-- The tab row
-- ---------------------------------------------------------------------------------------------

local function TabLabel(key)
	if key == "queue" then
		local n = ns.Queue and #ns.Queue.Of(ns.Queue.View()) or 0
		if n > 0 then return L["Queue (%d)"]:format(n) end
	end
	return ns.Window.TabWord(key) or key
end

-- (A tab as Window.lua's MakeTab makes one.)
local function MakeTab(key)
	local b = CreateFrame("Button", nil, row)
	b.key = key
	b.text = Doc.Text(b, "small")
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetWordWrap(false)
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(2)
	b.line:SetPoint("BOTTOMLEFT", 6, 0)
	b.line:SetPoint("BOTTOMRIGHT", -6, 0)
	b:SetScript("OnClick", function() ns.Window.SetTab(key) end)
	b:SetScript("OnEnter", function() b.text:SetTextColor(Color("VALUE")) end)
	b:SetScript("OnLeave", function()
		if key ~= State.TabOf(W.tab) then b.text:SetTextColor(Color("LABEL")) end
	end)
	tabOf[key] = b
	W.Dress(b, "tab")
	return b
end

local function Build(P)
	if row then return end
	row = CreateFrame("Frame", nil, P.col)
	row:SetPoint("TOPLEFT", P.col, "TOPLEFT", 0, 0)
	row:SetPoint("TOPRIGHT", P.col, "TOPRIGHT", 0, 0)
	row:SetHeight(State.TABS)
	under = row:CreateTexture(nil, "ARTWORK")
	under:SetHeight(1)
	under:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	under:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
	W.Faint(under, 0.06)
	bar = CreateFrame("Frame", nil, P.body)
	bar:SetHeight(1)
	bar:Hide()
end

-- Laid out for the tabs that show; returns the row's height (0 on an alt's, a gathering or a Professions page, which
-- have no tabs).
local function PaintRow(other)
	wipe(tabs)
	for _, b in pairs(tabOf) do b:Hide() end
	if other then
		row:Hide()
		return 0
	end
	-- (A profession the data has no recipes for: only its Recipes tab, as Window.lua's PaintTabs.)
	local keys = W.tabKeys or State.Tabs()
	if S.mode == "win" and S.line == nil and not W.Linked() then keys = { "recipes" } end
	local widths = {}
	for i, key in ipairs(keys) do
		local b = tabOf[key] or MakeTab(key)
		tabs[i] = b
		b.text:SetText(TabLabel(key))
		widths[i] = b.text:GetUnboundedStringWidth()
	end
	-- (The whole width: the tabs' padding shrinks first, then they take a second row. A label is never cut.)
	local minTab = W.Blz and W.Blz.TabMin() or nil
	local layout = State.TabLayout(widths, { min = 1, max = State.LOOK_W, minTab = minTab })
	-- (Blizzard Style, the only look with a least tab width: our line under the row out of sight, as WindowBlizzard.lua
	-- does for the window's own row.)
	under:SetAlpha(minTab and 0 or 1)
	local h = ns.Host
	for i, b in ipairs(tabs) do
		local t = layout.tabs[i]
		local picked = b.key == State.TabOf(W.tab)
		b:ClearAllPoints()
		b:SetSize(t.w, 26)
		b:SetPoint("BOTTOMLEFT", row, "TOPLEFT", t.x, -(t.row * State.TABS))
		b.text:SetTextColor(Color((picked or b:IsMouseOver()) and "VALUE" or "LABEL"))
		if picked then b.line:SetColorTexture(API.Accent()) end
		b.line:SetShown(picked)
		b:Show()
		-- (Blizzard Style: the game's top tabs, their words where it has them. WindowBlizzard.lua's Blz.Paint)
		local drawn = h and h.Tab and h.Tab(b, picked, { b.line })
		b.text:ClearAllPoints()
		if drawn then
			b.text:SetPoint("CENTER", b, "BOTTOM", 0, picked and 12 or 8)
		else
			b.text:SetPoint("CENTER", 0, 1)
		end
	end
	local high = layout.rows * State.TABS
	row:SetHeight(high)
	row:Show()
	return high
end

-- ---------------------------------------------------------------------------------------------
-- The pages
-- ---------------------------------------------------------------------------------------------

-- The page module that draws this tab in this style, or nil: today's page. (Route has a file for each style.)
local function PageOf(tab, bold)
	local function Takes(page)
		return type(page) == "table" and type(page.Draw) == "function" and (page.Tabs == nil or page.Tabs[tab] == true)
	end
	if tab == "route" then
		if bold and Takes(ns.LookRoad) then return ns.LookRoad end
		return Takes(ns.LookRoute) and ns.LookRoute or nil
	end
	local page
	if tab == "materials" then
		page = ns.LookMaterials
	elseif tab == "profit" then
		page = ns.LookProfit
	elseif tab == "recipes" or tab == "queue" or tab == "spec" then
		page = ns.LookBook
	end
	return Takes(page) and page or nil
end

-- Today's materials of the route, for the Materials tab until it has its page: the open questions, the current step's,
-- all of the steps still to do, then what is still to make, to farm and to disenchant.
local function RouteMaterials(d)
	local RP = ns.RoutePage
	local Parts = RP and RP.Parts
	if not Parts then return end
	if Pages.NoData and Pages.NoData(d) then return end
	local line = S.line
	local plan = Parts.PlanOr(d, line)
	if not plan then return end
	if Parts.FreshDraw(d, line, plan) then
		d:Unpin()
		d.state.asked = nil
	end
	Parts.CantGatherAsk(d, line)
	local st = ns.Route and ns.Route.Step and ns.Route.Step(line)
	if type(st) == "table" and st.spell then
		d:Heading(Doc.RecipeName(st.spell))
		Parts.Materials(d, st, plan.fishing, plan.fishKnown, plan.mode == "gather")
	end
	local rows = RP.RouteMaterials(plan)
	if rows and rows[1] then
		d:Heading(L["Materials"])
		for _, m in ipairs(rows) do
			local name, icon = Doc.ItemName(m.itemID, d)
			d:Row({ icon = icon, left = name, right = ("%d / %d"):format(m.held, m.need), rightInk = m.done and "GOOD" or "WARN",
				tip = Doc.ItemTip(m.itemID) })
		end
	end
	Parts.StillToMake(d, plan)
	Parts.WhereToFarm(d, plan)
	Parts.FromDisenchanting(d, plan)
end

-- The doc with the look's sizes (Cards.Fit).
local function Fitted(d) return d and ns.Cards and ns.Cards.Fit and ns.Cards.Fit(d) or d end

-- Today's right column for a tab. (Missing has no page of the look's own: today's, in the look's sizes.)
local function Details(P, tab)
	if tab == "missing" then return function(d) Pages.MissingDetail(Fitted(d), P.GetPick()) end end
	if (tab == "route" or tab == "materials") and ns.RoutePage then return ns.RoutePage.Detail end
	return List.DetailPage
end

-- Today's page for a tab, in the look's columns (the recipe list draws itself: List.Paint).
local function DrawToday(P, tab, wide)
	local d, ctx = P.pageDoc, P.pageCtx
	if not wide then
		if tab == "route" or tab == "materials" then
			-- (Another step picked: its details from their top.)
			local spell = ns.RoutePage and ns.RoutePage.DetailSpell and ns.RoutePage.DetailSpell(S.line)
			if spell ~= routeSpell then
				routeSpell = spell
				P.detail:Top()
			end
		end
		P.Draw(P.detail, Details(P, tab))
	end
	if tab == "recipes" then
		List.Paint()
	elseif tab == "missing" then
		-- (The right column is always there: a missing recipe's sources show in it. As the Blizzard Layout.)
		ctx.filter = P.pageSearch.filter or ""
		ctx.detailSpell = P.GetPick()
		ctx.detail = function(e)
			P.SetPick(e.spell)
			P.detail:Top()
			ns.Window.Render()
		end
		P.Draw(d, function(doc) Pages.Missing(Fitted(doc), ctx) end)
	elseif tab == "queue" then
		P.Draw(d, Pages.Queue, ctx)
	elseif tab == "materials" then
		P.Draw(d, RouteMaterials)
	elseif tab == "spec" then
		P.Draw(d, function(doc) ns.RoutePage.Parts.Spec(doc, S.line, ctx) end)
	elseif ns.ExtraTabs and ns.ExtraTabs[tab] then
		-- (The Route page is told its step's details are beside it: Window.Mode.)
		Look.beside = tab == "route" or nil
		P.Draw(d, ns.ExtraTabs[tab].draw, ctx)
		Look.beside = nil
	end
end

-- A page of the look's own, in one go: both docs begun before it and finished after it, whatever happens in it.
local function DrawPage(P, page, tab, bold, wide)
	local left = tab ~= "recipes" and P.pageDoc or nil
	local right = not wide and P.detail or nil
	local function Draw() page.Draw(Fitted(left), Fitted(right), P.pageCtx, bold) end
	if left then
		if right then right:Begin() end
		P.Draw(left, function(d)
			Draw()
			-- (Room added over a held slot: once more, so it lands exactly. RoutePage.Draw, Doc's D:Redo.)
			if d:Redo() then
				d:Begin()
				if right then right:Begin() end
				Draw()
			end
		end)
		if right then right:Finish() end
	elseif right then
		P.Draw(right, Draw)
	end
	if tab == "recipes" then List.Paint() end
end

-- ---------------------------------------------------------------------------------------------
-- Laying the window out
-- ---------------------------------------------------------------------------------------------

-- Every frame back in the window's own places (Lay.PutBack: WindowLayout.lua's, for the same frames), the docs their
-- own widths, the look's pieces out of sight. Window.lua's Render then lays its own layout out over them.
function Look.PutBack(P)
	laid = false
	W.Lay.PutBack(P)
	P.detail.fixed = State.DETAIL - 1
	P.detail.scroll:SetWidth(State.DETAIL - 1)
	P.pageDoc.fixed, P.altDoc.fixed = nil, nil
	-- (A page without tabs keeps the column's width as it was: not this look's.)
	if W.col == State.LOOK_W then W.col = colBefore or State.W end
	P.side:Hide()
	row:Hide()
	bar:Hide()
	wipe(tabs)
end

-- Asked before anything else is laid out (Window.lua's Render, and as the look is turned): off or rolled up, the
-- frames go back once.
function Look.Settle(P)
	if laid and P and not Look.On() then Look.PutBack(P) end
end

-- Lays the window out and draws it. True when it did; false while the look is off or the window rolled up.
function Look.Shape(P)
	if not P or not Look.On() then return false end
	-- (The Blizzard Layout's details width, left in W.col on a page without tabs, is not the window's own column: with that
	-- layout off by the time this look goes, the column is State.W until a tab row works it out.)
	if W.col ~= State.LOOK_W then colBefore = W.col ~= W.Lay.detailW and W.col or nil end
	Build(P)
	laid = true
	local win, col, body, side = P.win, P.col, P.body, P.side
	local bold = Style() == "bold"
	local tab = W.tab
	local other = W.alt ~= nil or W.gather ~= nil
	local open = S.mode == "win"
	W.col = State.LOOK_W
	-- The header: the window's own. Details goes, the right column is always open.
	P.PaintHead()
	P.DrawRoll(W.rollButton, false)
	W.rollButton:SetShown(List.CanRoll())
	W.detailsButton:Hide()
	W.skillBack:SetWidth(W.col)
	if W.Blz then W.Blz.Paint(false, true) end
	local foot = List.PaintCraftBar()
	P.Size("cards", foot > 0 and foot or State.FOOT, W.col, P.Height())
	if win.grip then win.grip:Show() end
	P.tabRow:Hide()
	local top = PaintRow(other)
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -top)
	body:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
	List.PaintSummary(false)

	-- The foot: the craft bar as it is, the Next Action bar over it. The columns end at the higher one.
	local below, corner, gap = body, "BOTTOM", 8
	if foot > 0 then below, corner, gap = W.craftBar, "TOP", 0 end
	local fill = ns.Cards and ns.Cards.Bar
	local tall = 0
	if fill and open and not other then
		bar:ClearAllPoints()
		bar:SetPoint("BOTTOMLEFT", below, corner .. "LEFT", 0, 0)
		bar:SetPoint("BOTTOMRIGHT", below, corner .. "RIGHT", 0, 0)
		local ok, h = pcall(fill, bar, P.pageCtx, bold)
		if ok then tall = tonumber(h) or 0 else geterrorhandler()(h) end
	end
	bar:SetHeight(math.max(1, tall))
	bar:SetShown(tall > 0)
	if tall > 0 then below, corner, gap = bar, "TOP", 0 end

	-- The columns.
	local page = open and not other and PageOf(tab, bold) or nil
	local left = Look.LEFT
	if other or not open or (tab == "spec" and not page) then
		left = Look.WIDE
	elseif page and page.Columns then
		-- (An error there is reported and the page drawn in the usual columns.)
		local ok, w = pcall(page.Columns, tab, bold)
		if ok then left = tonumber(w) or left else geterrorhandler()(w) end
	end
	-- (The recipe list always has its details beside it.)
	if left > Look.WIDE - 100 and tab == "recipes" and open and not other then left = Look.LEFT end
	local wide = left > Look.WIDE - 100
	if wide then left = Look.WIDE end
	side:ClearAllPoints()
	side:SetPoint("TOPLEFT", body, "TOPLEFT", left, 0)
	side:SetPoint("BOTTOMRIGHT", below, corner .. "RIGHT", 0, 0)
	side:SetShown(not wide)
	if not wide then
		P.detail.fixed = Look.WIDE - left - 1
		P.detail.scroll:SetWidth(P.detail.fixed)
	end
	P.pageDoc.fixed, P.altDoc.fixed = left, Look.WIDE

	-- The searches, the filters and the To Learn switch: the Recipes tab's, over the left column.
	local recipes = open and not other and tab == "recipes"
	local missing = not other and tab == "missing"
	local learnOn = (recipes or (open and missing)) and State.MissingOn()
	local edge = left - (PAD - 2)
	W.search:SetShown(recipes)
	for _, b in ipairs(W.filters) do
		b:SetShown(recipes)
		b.Paint()
	end
	W.list:SetShown(recipes)
	P.pageSearch:SetShown(missing)
	W.learn:SetShown(learnOn)
	W.learn.Paint()
	W.learn:ClearAllPoints()
	W.learn:SetPoint("TOPRIGHT", body, "TOPLEFT", edge, -10)
	for _, box in ipairs({ W.search, P.pageSearch }) do box:SetPoint("RIGHT", body, "LEFT", edge, 0) end
	if learnOn then (missing and P.pageSearch or W.search):SetPoint("RIGHT", W.learn, "LEFT", -4, 0) end
	P.pageDoc.scroll:SetShown(not other and not recipes)
	P.altDoc.scroll:SetShown(other)
	P.altDoc.search:SetShown(W.alt ~= nil)

	if other then
		-- (An alt's recipes, a gathering profession, Camping, the Professions page: across the frame.)
		local scroll = P.altDoc.scroll
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, W.alt and -List.UnderSearch(P.altDoc.search) or -4)
		scroll:SetPoint("BOTTOMRIGHT", below, corner .. "RIGHT", 0, gap)
		P.Draw(P.altDoc, W.alt and Menu.AltPage or (W.gather == W.CAMP and Menu.CampPage) or Menu.PartPage(W.gather) or Menu.GatherPage)
		return true
	end
	if recipes then
		W.list:ClearAllPoints()
		W.list:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -List.Top())
		W.list:SetPoint("BOTTOMRIGHT", below, corner .. "LEFT", left, gap)
	else
		local scroll = P.pageDoc.scroll
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 0, missing and -List.UnderSearch(P.pageSearch) or -4)
		scroll:SetPoint("BOTTOMRIGHT", below, corner .. "LEFT", left, gap)
	end
	if not open then
		P.Draw(P.pageDoc, P.NoSession)
	elseif page then
		DrawPage(P, page, tab, bold, wide)
	else
		DrawToday(P, tab, wide)
	end
	return true
end
