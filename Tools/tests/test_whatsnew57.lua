-- What's New in 5.7.0 (RecipesGuide.lua's TOUR_5_7_0, the routes redesign of 2026-12-16): its ten
-- cards (To Learn, Craft From Bags, Fishing Route, Can't Be Gathered, Vendor Stock, Make More, Not
-- Available Now, Unlearned Professions, Gathering, Plan From Bags). Each card lights the row it tells of, found by the words the
-- page draws; a card whose row isn't drawn is left out of a run by the engine; a row below the page's
-- view lights its tab and the page. Plan From Bags is an options step (Daylight UI's options stand-in
-- here, and Glowey's settings window without Daylight UI; the real Daylight UI options window:
-- Tools/tests/dui/test_tour.lua). Loads Guide.lua and RecipesGuide.lua itself, as test_whatsnew.lua does.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS GloweyOptions
-- luacheck: read globals T Fire NewObj ADDON_ROOT ALL
local ns = NS

ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end

-- Daylight UI's options window: open or not, the page shown, what JumpTo was asked, its rows by key.
local OPT = { open = false, jumped = {}, rows = {} }
DaylightUI = { API = ns.API, Set = function(_, _, key, value) GAME.settings[key] = value end,
	Get = function() return true end,
	OptionsPanel = {
		Show = function(id) OPT.page = id end,
		Current = function() return OPT.page end,
		JumpTo = function(keys) OPT.jumped[#OPT.jumped + 1] = keys[1] return {} end,
		PageFrame = function()
			return { Find = function(key) local row = OPT.rows[key] if row then return {}, row end end }
		end,
	} }
ns.Host.OptionsShown = function() return OPT.open end
ns.Host.ToggleOptions = function() OPT.open = not OPT.open end
ns.Host.OpenOptions = function(pageId) OPT.open, OPT.opened = true, pageId end
OPT.rows.routeOwned = NewObj("Frame")
OPT.rows.routeOwned:SetSize(600, 30)

DaylightRecipesDB = { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "5.6.0", tours = {} }, chars = {} }
for _, file in ipairs({ "Guide.lua", "RecipesGuide.lua" }) do
	local chunk = assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
local Guide = ns.Guide
local L = ns.L
Fire("ADDON_LOADED", "DaylightRecipes")

-- ---- the window, as Window.lua hands its parts to a tour -----------------------------------------
local W = { named = false, GATHERING = "gathering", Lay = { Active = function() return false end } }
ns.Win = W
local win = NewObj("Frame", "TestRecipesWindow57")
win:SetSize(400, 600)
local chipBar = NewObj("Frame", nil, win)
local body = NewObj("Frame", nil, win)
body:SetSize(380, 400)
local tabOf = { recipes = NewObj("Button", nil, win), queue = NewObj("Button", nil, win), route = NewObj("Button", nil, win) }
-- (The To Learn switch right of the search box: WindowList.lua's W.learn.)
local learn = NewObj("Button", nil, win)
learn:SetSize(80, 20)
-- A row of the page under the tabs, as Doc.lua draws one: a frame with its words in a font string.
local function Row(text)
	local r = NewObj("Button", nil, body)
	r:SetSize(360, 20)
	r:CreateFontString():SetText(text)
	return r
end
local ROWS = {
	bags = Row(L["Craft From Bags"]),
	ask = Row(L["Gather all with Fishing?"]),
	cant = Row(L["Can't Be Gathered"]),
	-- (In the accent's colors, as a row may draw it: the words are read without them.)
	stock = Row("|cffffd100" .. L["Vendor Has %d"]:format(5) .. "|r"),
	-- (A step's line: its notes joined with " · ", Make n More among them.)
	more = Row(L["Learn at Trainer"] .. " · " .. L["Make %d More"]:format(10)),
	gap = Row(L["Not Available Now"]),
	gone = Row(L["Unlearned Professions"]),
}
local tabbed, shownGather = {}, 0
ns.Window = {
	TourParts = function() return { menu = chipBar, body = body, tabOf = tabOf, learn = learn } end,
	SetTab = function(key) tabbed[#tabbed + 1] = key W.alt, W.gather = nil, nil end,
	ShowForTour = function() ns.Window.tourRaised = true end,
	TourDone = function() ns.Window.tourRaised = nil end,
	TourRaise = function() W.alt, W.gather = nil, nil end,
	ShowGather = function(game) shownGather = shownGather + 1 W.alt, W.gather = nil, game end,
}
ns.ExtraTabs = { route = {} }
local HAS_GATHER = true
ns.GatherPage = { Has = function() return HAS_GATHER end }
GAME.settings.window = "recipes"

local function value(v) if type(v) == "function" then return v() end return v end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local TOUR = ns.WhatsNewTour57
local byTitle = {}
T.case("5.7.0's entry: its tour of ten cards, a title, words and a key point each", function()
	T.ok(type(TOUR) == "table" and type(TOUR.steps) == "table", "the tour is there")
	local want = { "To Learn", "Craft From Bags", "Fishing Route", "Can't Be Gathered", "Vendor Stock", "Make More",
		"Not Available Now", "Unlearned Professions", "Gathering", "Plan From Bags" }
	T.eq(#TOUR.steps, #want, "ten cards")
	for i, step in ipairs(TOUR.steps) do
		T.eq(step.title, L[want[i]], "card " .. i .. ": " .. want[i])
		byTitle[want[i]] = step
		local text, key = value(step.text), value(step.key)
		T.ok(type(text) == "string" and #text > 20 and not text:find("%%[sd]"), want[i] .. ": its words, blanks filled")
		T.ok(type(key) == "string" and key:sub(-1) == "." and not text:find(plain(key):sub(1, -2), 1, true), want[i] .. ": a key point, said once")
		T.ok(step.target ~= nil, want[i] .. ": points at something")
	end
	-- (The owner's words, as written.)
	T.ok(plain(value(byTitle["Fishing Route"].text)):find("Gather all with Fishing?", 1, true), "Fishing Route: the owner's question")
	T.ok(plain(value(byTitle["Plan From Bags"].text)):find("May Change Routes Erratically - BETA", 1, true), "Plan From Bags: the owner's BETA words")
	T.ok(plain(value(byTitle["Vendor Stock"].text)):find("Vendor Has 5", 1, true), "Vendor Stock: Vendor Has 5")
	T.ok(plain(value(byTitle["Vendor Stock"].key)):find("Vendor Has 5 (Max Qty Unknown)", 1, true), "and (Max Qty Unknown)")
	T.ok(plain(value(byTitle["Make More"].text)):find("Make 5 More", 1, true), "Make More: Make 5 More")
	T.ok(plain(value(byTitle["Make More"].key)):find("Total Materials", 1, true), "and where their materials are, by the page's own heading")
end)

-- ---- each card on the stand-ins --------------------------------------------------------------------
local function walk(title)
	local step = byTitle[title]
	T.ok(step.when == nil or step.when() == true, title .. ": when() says yes")
	T.ok(pcall(step.open or function() end), title .. ": open() runs")
	local ok, got = pcall(step.target)
	T.ok(ok, title .. ": target() runs")
	return got, step
end

T.case("each card opens its tab and lights its row", function()
	local got = walk("To Learn")
	T.eq(tabbed[#tabbed], "recipes", "To Learn: the Recipes tab")
	T.eq(got, learn, "lit: the To Learn switch")
	for _, e in ipairs({ { "Craft From Bags", "bags" }, { "Fishing Route", "ask" }, { "Can't Be Gathered", "cant" }, { "Vendor Stock", "stock" },
		{ "Make More", "more" }, { "Not Available Now", "gap" } }) do
		got = walk(e[1])
		T.eq(tabbed[#tabbed], "route", e[1] .. ": the Route tab")
		T.ok(type(got) == "table" and got[1] == tabOf.route and got[2] == ROWS[e[2]], e[1] .. ": its tab and its row")
	end
	got = walk("Unlearned Professions")
	T.eq(tabbed[#tabbed], "queue", "Unlearned Professions: the Queue tab")
	T.ok(type(got) == "table" and got[1] == tabOf.queue and got[2] == ROWS.gone, "its tab and its heading")
	local step
	got, step = walk("Gathering")
	T.eq(W.gather, "gathering", "Gathering: the one Gathering page shown")
	T.ok(type(got) == "table" and got[1] == chipBar and got[2] == body, "lit: the title bar and the page")
	step.close(nil)
	T.eq(W.gather, nil, "close(): back from the Gathering page")
	got, step = walk("Plan From Bags")
	T.eq(ns.Window.tourRaised, nil, "Plan From Bags: the window lowered for the options")
	T.ok(OPT.open and OPT.opened == "recipes", "the options on the Recipes page")
	T.eq(OPT.jumped[#OPT.jumped], "routeOwned", "jumped to its row")
	T.eq(got, OPT.rows.routeOwned, "lit: the Plan From Bags row")
	step.close(nil)
	T.ok(not OPT.open, "close() at the end: the options closed")
end)

T.case("the Fishing Route card: the switch's row once the question is answered", function()
	ROWS.ask:Hide()
	T.eq(byTitle["Fishing Route"].target(), nil, "no question, no switch row (not Cooking, or no Fishing): nothing")
	local switch = Row(L["Fishing Route"])
	local got = byTitle["Fishing Route"].target()
	T.ok(type(got) == "table" and got[2] == switch, "the Fishing Route switch under Route Switches")
	switch:Hide()
	ROWS.ask:Show()
end)

T.case("Vendor Stock finds the row by its words, a number in them", function()
	local stock = ROWS.stock
	stock:Hide()
	T.eq(byTitle["Vendor Stock"].target(), nil, "no limited vendor on the route: nothing")
	local guess = Row(L["Vendor Has %d (Max Qty Unknown)"]:format(12))
	local got = byTitle["Vendor Stock"].target()
	T.ok(type(got) == "table" and got[2] == guess, "Vendor Has 12 (Max Qty Unknown)")
	guess:Hide()
	local other = Row("Vendor")
	local mid = Row("Buy from the Vendor Has 5")
	T.eq(byTitle["Vendor Stock"].target(), nil, "only a row that starts with the words")
	other:Hide()
	mid:Hide()
	stock:Show()
end)

T.case("a row not drawn: nothing (the card is left out); below the view: its tab and the page", function()
	for _, e in ipairs({ { "Craft From Bags", "bags" }, { "Can't Be Gathered", "cant" }, { "Make More", "more" },
		{ "Not Available Now", "gap" }, { "Unlearned Professions", "gone" } }) do
		local r = ROWS[e[2]]
		r:Hide()
		T.eq(byTitle[e[1]].target(), nil, e[1] .. ": its row not drawn, nothing")
		r:Show()
		r.bottom = -500
		local got = byTitle[e[1]].target()
		T.ok(type(got) == "table" and got[2] == body, e[1] .. ": below the page's view, the page")
		r.bottom = nil
	end
	learn:Hide()
	T.eq(byTitle["To Learn"].target(), nil, "To Learn: the switch not shown, nothing")
	learn:Show()
end)

T.case("when(): left out where it doesn't apply", function()
	local function on(title) local w = byTitle[title].when return w == nil or w() == true end
	GAME.settings.window = "pane"
	for _, t in ipairs({ "To Learn", "Craft From Bags", "Fishing Route", "Can't Be Gathered", "Vendor Stock", "Make More",
		"Not Available Now", "Unlearned Professions", "Gathering" }) do
		T.ok(not on(t), "the Docked Pane: no " .. t .. " card")
	end
	T.ok(on("Plan From Bags"), "Plan From Bags: the options' row, any window")
	GAME.settings.window = "recipes"
	ns.ExtraTabs = nil
	T.ok(not on("Craft From Bags") and not on("Vendor Stock"), "no Route tab: no route cards")
	ns.ExtraTabs = { route = {} }
	HAS_GATHER = false
	T.ok(not on("Gathering"), "no gathering profession: no Gathering card")
	HAS_GATHER = true
end)

-- ---- a run through the engine ---------------------------------------------------------------------
local function Run()
	OPT.open = false
	DaylightRecipesDB.guide.newsSeen = "5.6.0"
	Guide.News(false)
	local seen = {}
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "other") and o:IsShown() then
			o:Hide()
		end
	end
	Guide.Run(Guide.NEWS_TOUR)
	for _ = 1, 30 do
		if not Guide.Running() then break end
		T.run(10)
		if not Guide.Running() then break end
		seen[#seen + 1] = Guide._Card().title:GetText()
		Guide.Next()
	end
	T.run(2)
	T.ok(not Guide.Running(), "the run ends")
	return table.concat(seen, ",")
end

T.case("a run shows the cards whose rows are drawn, in order, and puts everything back", function()
	T.eq(Run(), "To Learn,Craft From Bags,Fishing Route,Can't Be Gathered,Vendor Stock,Make More,Not Available Now,"
		.. "Unlearned Professions,Gathering,Plan From Bags", "everything drawn: all ten")
	T.eq(ns.Window.tourRaised, nil, "the window lowered at the end")
	T.ok(not OPT.open, "the options closed at the end")
	T.eq(W.gather, nil, "not left on the Gathering page")
	for _, r in pairs(ROWS) do r:Hide() end
	T.eq(Run(), "To Learn,Gathering,Plan From Bags", "nothing drawn on the route or queue: those cards left out")
	for _, r in pairs(ROWS) do r:Show() end
	GAME.settings.window = "pane"
	T.eq(Run(), "Plan From Bags", "the Docked Pane: the options card alone")
	GAME.settings.window = "recipes"
end)

-- ---- Glowey's settings window (no Daylight UI): the row found by its label --------------------------
T.case("without Daylight UI: Plan From Bags found by its label", function()
	ns.standalone = true
	GloweyOptions = NewObj("Frame", "GloweyOptions57")
	GloweyOptions.scroll = NewObj("ScrollFrame", nil, GloweyOptions)
	GloweyOptions.scroll:SetSize(500, 300)
	GloweyOptions.body = NewObj("Frame", nil, GloweyOptions.scroll)
	GloweyOptions.body:SetSize(500, 300)
	local row = NewObj("Frame", nil, GloweyOptions.body)
	row:SetSize(500, 20)
	row:CreateFontString():SetText(L["Plan From Bags"])
	local step = byTitle["Plan From Bags"]
	OPT.open = false
	step.open()
	T.ok(OPT.open and OPT.opened == "recipes", "the settings window on the Recipes page")
	T.eq(step.target(), row, "lit: its row")
	step.close(nil)
	ns.standalone = nil
end)

-- ---- the words the cards look for are the words the pages draw ------------------------------------
T.case("each card's words are drawn by the page it lights", function()
	local function read(path)
		local f = assert(io.open(ADDON_ROOT .. "/" .. path, "r"))
		local s = f:read("*a")
		f:close()
		return s
	end
	local route, pages, list, core = read("RoutePage.lua"), read("Pages.lua"), read("WindowList.lua"), read("Core.lua")
	T.ok(route:find('d:Row({ left = L["Craft From Bags"]', 1, true), "RoutePage.lua: Craft From Bags' row")
	T.ok(route:find('d:Row({ left = L["Gather all with Fishing?"]', 1, true), "RoutePage.lua: the question's row")
	T.ok(route:find('{ text = L["Fishing Route"]', 1, true), "RoutePage.lua: the Fishing Route switch")
	T.ok(route:find('d:Heading(L["Can\'t Be Gathered"])', 1, true), "RoutePage.lua: Can't Be Gathered's heading")
	T.ok(route:find('L["Vendor Has %d (Max Qty Unknown)"] or L["Vendor Has %d"]', 1, true), "RoutePage.lua: Vendor Has n")
	T.ok(route:find('d:Row({ left = L["Make %d More"]', 1, true), "RoutePage.lua: Make n More's card row")
	T.ok(route:find('L["Make %d More"]:format(st.makeMore.crafts)', 1, true), "and its words on the step's line")
	T.ok(route:find('d:Heading(L["Total Materials"])', 1, true), "RoutePage.lua: Total Materials' heading, the one Make More names")
	T.ok(route:find('d:Row({ left = L["Not Available Now"]', 1, true), "RoutePage.lua: Not Available Now's card row")
	T.ok(pages:find('d:Heading(L["Unlearned Professions"])', 1, true), "Pages.lua: Unlearned Professions' heading")
	T.ok(list:find('W.learn = learn', 1, true), "WindowList.lua: the To Learn switch is W.learn")
	T.ok(core:find('key = "routeOwned", label = L["Plan From Bags"]', 1, true), "Core.lua: the Plan From Bags row")
end)

return T.done()
