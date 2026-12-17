-- What's New in 5.1.0 and 5.0.0 (RecipesGuide.lua): their lines and the tour of what they add. Every step's
-- open, target and close run on stand-ins for the window, the strips and Daylight UI's options
-- (and Glowey's settings window without it); each step's when() leaves it out where it doesn't
-- apply; a step whose target isn't up is left out of a run by the engine; every L key of the
-- entry has a line in all six language files. Loads Guide.lua and RecipesGuide.lua itself, as
-- test_tours.lua does.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS GloweyOptions
-- luacheck: read globals T Fire NewObj ADDON_ROOT ALL
local ns = NS

ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end

-- Daylight UI's options window: open or not, the page shown, what JumpTo was asked, the rows its
-- page Find knows (by key).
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
for _, key in ipairs({ "enchantNextKey", "winPlace", "priceBasis", "mapDraw" }) do
	OPT.rows[key] = NewObj("Frame")
	OPT.rows[key]:SetSize(600, 30)
end

DaylightRecipesDB = { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "3.2.0", tours = {} }, chars = {} }
for _, file in ipairs({ "Guide.lua", "RecipesGuide.lua" }) do
	local chunk = assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
local Guide = ns.Guide
Fire("ADDON_LOADED", "DaylightRecipes")

-- ---- the window, as Window.lua hands its parts to a tour -----------------------------------------
local LAYOUT = false
local W = { named = false, Lay = { Active = function() return LAYOUT end } }
ns.Win = W
local win = NewObj("Frame", "TestRecipesWindow")
win:SetSize(400, 600)
local chipBar, nameButton = NewObj("Frame", nil, win), NewObj("Button", nil, win)
local body = NewObj("Frame", nil, win)
body:SetSize(380, 400)
local tabOf = { recipes = NewObj("Button", nil, win), queue = NewObj("Button", nil, win), missing = NewObj("Button", nil, win),
	route = NewObj("Button", nil, win) }
-- (The Route tab's parts: RoutePage.lua's step card and totals, through Window.TourParts.)
local routeStep, routeTotals = NewObj("Frame", nil, body), NewObj("Frame", nil, body)
ns.ExtraTabs = { route = {} }
-- (The Queue page's foot: Pages.Prices' scan row, its label a font string.)
local scanRow = NewObj("Button", nil, body)
scanRow:SetSize(360, 30)
scanRow:CreateFontString():SetText("Scan Auction House Prices")
local tabbed, raised = {}, 0
ns.Window = {
	TourParts = function() return { menu = W.named and nameButton or chipBar, body = body, tabOf = tabOf,
		routeStep = routeStep, routeTotals = routeTotals } end,
	SetTab = function(key) tabbed[#tabbed + 1] = key W.alt, W.named = nil, false end,
	ShowForTour = function() ns.Window.tourRaised = true raised = raised + 1 end,
	TourDone = function() ns.Window.tourRaised = nil end,
	TourRaise = function() W.alt, W.named = nil, false end,
	ShowAlt = function(guid, line) W.alt, W.named = { guid = guid, line = line }, true end,
}
ns.LINES = { [171] = true, [333] = true }
local ALTS = { ["Player-2"] = { name = "Mira", prof = { [171] = { skill = 120, max = 150 }, [182] = { skill = 50, max = 75 } } },
	["Player-3"] = { name = "Zed", prof = { [333] = { skill = 10, max = 75 } } } }
ns.Store.Alts = function() return ALTS end
-- (A strip up, its list open: Shop.TourPart.)
local strip = NewObj("Frame", "TestStrip")
strip:SetSize(300, 30)
strip.list = NewObj("Frame", nil, strip)
strip.list:SetSize(300, 200)
local STRIP = strip
ns.Shop.TourPart = function() return STRIP end
GAME.settings.window = "recipes"
GAME.settings.useAH = true

local function Note()
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "title") and rawget(o, "other") then return o end
	end
end
local function value(v) if type(v) == "function" then return v() end return v end

-- ---- the note ---------------------------------------------------------------------------------------
local tour
T.case("after the update: 5.7.0's, 5.6.0's, 5.5.0's, 5.4.0's, 5.3.0's, 5.2.0's, 5.1.0's and 5.0.0's lines, and Start Tour", function()
	Guide.News(false)
	local n = Note()
	T.ok(n and n:IsShown(), "the What's New note shows")
	local text = n.body:GetText()
	T.ok(text:find("5.3.0", 1, true) and text:find("5.2.0", 1, true) and text:find("5.1.0", 1, true) and text:find("5.0.0", 1, true),
		"it names 5.3.0, 5.2.0, 5.1.0 and 5.0.0")
	T.ok(text:find("5.4.0", 1, true) < text:find("5.3.0", 1, true) and text:find("5.3.0", 1, true) < text:find("5.2.0", 1, true), "5.4.0 first, then 5.3.0")
	T.ok(text:find("5.7.0", 1, true) < text:find("5.6.0", 1, true), "5.7.0 first")
	T.ok(text:find("Craft From Bags|r: known recipes that owned materials make now, for skill points.", 1, true), "5.7.0: Craft From Bags")
	T.ok(text:find("Fishing Route|r: with Fishing known, the Cooking route asks |c%x+Gather all with Fishing%?|r."), "5.7.0: the owner's question, accented")
	T.ok(text:find("Vendor Has 5|r: a limited vendor counts for one visit's stock; the rest at the Auction House.", 1, true), "5.7.0: Vendor Has 5")
	T.ok(text:find("5.6.0", 1, true) < text:find("5.5.0", 1, true), "5.6.0 next")
	T.ok(text:find("Docked Pane|r: stays folded while it would cover the Auction House.", 1, true), "5.6.0: the Docked Pane folds")
	T.ok(text:find("5.5.0", 1, true) < text:find("5.4.0", 1, true), "5.5.0 next")
	T.ok(text:find("Queue|r: each recipe and queued entry keeps its own amount.", 1, true), "5.5.0: the queue's amounts")
	T.ok(text:find("Ignore Camping Crafts|r, in the options: no camping items or camp station recipes in suggestions.", 1, true), "5.4.0: Ignore Camping Crafts")
	T.ok(text:find("Farming Blacklist|r: zones and materials never suggested. Shift-click one on a gathering page.", 1, true), "5.4.0: Farming Blacklist")
	-- 5.3.0 (2026-12-10): one line a part, each its keyword in the accent.
	-- (Fix round 1, R5-WHATSNEW-ACCENT: the choice names in the accent too, as the dropdowns name them.)
	T.ok(text:find("Window Placement|r: |c%x+Snap|r beside the Auction House, or |c%x+Floating|r where dragged."), "5.3.0: Window Placement, Snap and Floating accented")
	T.ok(text:find("Recipes Window|r: a drag ends when the button is let go anywhere.", 1, true), "5.3.0: drags end")
	-- (The "..." menu is gone since 5.3.0's Professions page: the line names the page, not a menu.)
	T.ok(text:find("Cooking|r and |c%x+First Aid|r open their recipes from the side tab, the title bar and the Professions page."), "5.3.0: Cooking and First Aid, side tab, title bar and Professions page")
	T.ok(not text:find("the title bar and the menu", 1, true), "5.3.0: no line names the gone menu")
	T.ok(text:find("Professions|r page: every profession in the game's order, its spells, |c%x+Unlearn|r and a |c%x+Character|r picker."), "5.3.0: the Professions page")
	T.ok(text:find("Gathering|r pages: a folding section per profession, materials by category, chances in tooltips.", 1, true), "5.3.0: the Gathering pages")
	T.ok(text:find("Favorites|r at the top of the recipe list; categories in the game's order.", 1, true), "5.3.0: Favorites and categories")
	T.ok(text:find("Price Basis|r: |c%x+Median|r, |c%x+Lowest Posting|r or |c%x+7%-Day Average|r, for every cost and sale."), "5.3.0: Price Basis and its choices accented")
	local part53 = text:sub(text:find("5.3.0", 1, true), text:find("5.2.0", 1, true) - 1)
	local plainLines, n53 = {}, 0
	for line in part53:gmatch("•[^\n]*") do
		n53 = n53 + 1
		if not line:find("|r", 1, true) then plainLines[#plainLines + 1] = line end
	end
	T.eq(n53, 9, "5.3.0: its nine lines looked at")
	T.eq(table.concat(plainLines, " / "), "", "5.3.0: every line has a keyword in the accent")
	T.ok(text:find("Route|r: every tool and rod a step needs, bought or made before it.", 1, true), "5.3.0: the Route's tools")
	T.ok(text:find("Map|r: one switch for everything on maps; loops follow the ground.", 1, true), "5.3.0: the Map group")
	T.ok(text:find("Cooking and First Aid open by their spell", 1, true), "5.2.0: Cooking and First Aid by their spell")
	T.ok(text:find("While There", 1, true), "5.2.0: While There")
	T.ok(text:find("Professionally Lost", 1, true) and text:find("is part of Glowey's Recipes now", 1, true), "5.1.0: Professionally Lost joined")
	T.ok(text:find("/proflost", 1, true), "and where /proflost goes")
	T.ok(not text:find("3.2.0", 1, true), "and only what wasn't read")
	T.ok(not text:find("function", 1, true) and not text:find("%s", 1, true), "every line drawn, every blank filled")
	T.ok(text:find("Leveling Guide", 1, true) and text:find("removed", 1, true), "it says plainly the Leveling Guide is removed")
	T.ok(text:find("Trainers", 1, true), "and what 4.2.1 adds: what trainers ask")
	local bullets = select(2, text:gsub("•", ""))
	T.eq(bullets, 9 + 5 + 4 + 2 + 9 + 8 + 6 + 8, "nine lines, five, four, two, nine, eight, six and eight")
	T.ok(text:find("farm loop, minimap pin", 1, true), "5.2.0: the gathering extras, one line")
	T.ok(text:find("patterns from bank or mail", 1, true), "5.2.0: the route extras, one line")
	T.ok(text:find("|r tab: the Auction House prices line and |c", 1, true), "keywords in the accent")
	T.eq(n.main.text:GetText(), "Start Tour", "Start Tour: a step can run")
	T.eq(DaylightRecipesDB.guide.newsSeen, "5.7.0", "read")
	n:Hide()
	tour = Guide.Tour(Guide.NEWS_TOUR)
	T.ok(tour and tour.news and #tour.steps == 19, "the tour of 5.7.0, 5.4.0, 5.3.0, 5.1.0 and 5.0.0: eight steps, one, three, two and five (" .. tostring(tour and #tour.steps) .. ")")
end)
tour = tour or Guide.Tour(Guide.NEWS_TOUR)

-- ---- each step's words ------------------------------------------------------------------------
local byTitle = {}
T.case("every step: a title, short words, a key point said once", function()
	for i, step in ipairs(tour.steps) do
		local what = ("step %d (%s)"):format(i, tostring(step.title))
		byTitle[step.title] = step
		T.ok(type(step.title) == "string" and step.title ~= "", what .. ": a title")
		local text, key = value(step.text), value(step.key)
		T.ok(type(text) == "string" and #text > 20 and #text <= 420, what .. ": its words")
		T.ok(not text:find("%%s") and not text:find("%%d"), what .. ": blanks filled")
		T.ok(type(key) == "string" and #key >= 10 and #key <= 90, what .. ": a key point, 10 to 90 letters")
		T.eq(key:sub(-1), ".", what .. ": a whole sentence")
		T.ok(not text:find(key:sub(1, -2), 1, true), what .. ": the text doesn't say it again")
		T.ok(step.target ~= nil, what .. ": points at something")
		T.ok(not text:lower():find("leveling guide", 1, true), what .. ": no tour step about the Leveling Guide")
	end
	for _, title in ipairs({ "Window Placement", "Price Basis", "Draw on Maps", "Route", "Estimate or Exact", "Profession Icons", "Auction House Prices", "Alt Pages", "The Strip's List", "Enchant Next" }) do
		T.ok(byTitle[title] ~= nil, "a step: " .. title)
	end
end)

-- ---- open, target, close on the stand-ins ---------------------------------------------------------
T.case("each step opens what it shows, lights the real part, and closes it", function()
	local function walk(title)
		local step = byTitle[title]
		local okO = pcall(step.open or function() end)
		T.ok(okO, title .. ": open() runs")
		local ok, got = pcall(step.target)
		T.ok(ok, title .. ": target() runs")
		return step, got
	end
	local _, got = walk("Route")
	T.eq(tabbed[#tabbed], "route", "Route: the Route tab opened")
	T.ok(got and got[1] == tabOf.route and got[2] == routeStep, "its tab and the step card")
	_, got = walk("Estimate or Exact")
	T.ok(got and got[1] == tabOf.route and got[2] == routeTotals, "Estimate or Exact: the tab and the totals")

	_, got = walk("Profession Icons")
	T.eq(got, chipBar, "Profession Icons: the title bar's chips")
	T.eq(tabbed[#tabbed], "recipes", "on the Recipes tab")
	T.ok(ns.Window.tourRaised, "the window raised")

	_, got = walk("Auction House Prices")
	T.eq(tabbed[#tabbed], "queue", "Auction House Prices: the Queue tab opened")
	T.ok(got and got[1] == tabOf.queue and got[2] == scanRow, "its tab and the scan's row")
	scanRow:Hide()
	got = byTitle["Auction House Prices"].target()
	T.ok(got and got[1] == tabOf.queue and got[2] == body, "no scan row: the tab and its page")
	scanRow:Show()
	scanRow.bottom = -500
	got = byTitle["Auction House Prices"].target()
	T.eq(got[2], body, "a scan row below the page's view: the page")
	scanRow.bottom = nil

	local step
	step, got = walk("Alt Pages")
	T.ok(W.alt and W.alt.guid == "Player-2" and W.alt.line == 171, "Alt Pages: the first alt by name, on a crafting profession")
	T.eq(got, nameButton, "the name with its arrow")
	step.close(nil)
	T.eq(W.alt, nil, "close(): back from the alt's page")

	_, got = walk("The Strip's List")
	T.ok(got and got[1] == strip and got[2] == strip.list, "The Strip's List: the strip and its list")

	step, got = walk("Enchant Next")
	T.eq(ns.Window.tourRaised, nil, "the window lowered for the options")
	T.ok(OPT.open and OPT.opened == "recipes", "Enchant Next: the options on the Recipes page")
	T.eq(OPT.jumped[#OPT.jumped], "enchantNextKey", "jumped to its row")
	T.eq(got, OPT.rows.enchantNextKey, "lit: the Enchant Next Key row")
	step.close({ optionsStep = true })
	T.ok(OPT.open, "close() toward another options step: the options stay")
	step.close(nil)
	T.ok(not OPT.open, "close() at the end: the options closed")

	-- 5.3.0's options steps (fix round 1, R5-HELP-TOUR): each opens the Recipes page, jumps to its row
	-- and lights it.
	for _, e in ipairs({ { "Window Placement", "winPlace" }, { "Price Basis", "priceBasis" }, { "Draw on Maps", "mapDraw" } }) do
		ns.Window.ShowForTour()
		step, got = walk(e[1])
		T.eq(ns.Window.tourRaised, nil, e[1] .. ": the window lowered for the options")
		T.ok(OPT.open and OPT.opened == "recipes", e[1] .. ": the options on the Recipes page")
		T.eq(OPT.jumped[#OPT.jumped], e[2], e[1] .. ": jumped to its row")
		T.eq(got, OPT.rows[e[2]], e[1] .. ": lit: its row")
		T.ok(step.optionsStep, e[1] .. ": an options step")
		step.close({ optionsStep = true })
		T.ok(OPT.open, e[1] .. ": close() toward another options step: the options stay")
		step.close(nil)
		T.ok(not OPT.open, e[1] .. ": close() at the end: the options closed")
	end
end)

-- The Enchant Next Key row can be found by that key (Core.lua's alsoKeys, Daylight UI's page Find).
T.case("the options row has the key the step jumps to", function()
	local f = assert(io.open(ADDON_ROOT .. "/Core.lua", "r"))
	local src = f:read("*a")
	f:close()
	T.ok(src:find('label = L%["Enchant Next Key"%][^\n]*alsoKeys = { "enchantNextKey" }'), "Core.lua: alsoKeys on the Enchant Next Key button")
	T.ok(not src:find('key = "plGather"', 1, true) and not src:find('key = "plStep"', 1, true), "and no Professionally Lost switch is left")
end)

-- ---- when() ---------------------------------------------------------------------------------------
T.case("when(): left out where it doesn't apply", function()
	local function on(title) local w = byTitle[title].when return w == nil or w() == true end
	T.ok(on("Profession Icons") and on("Auction House Prices") and on("Alt Pages") and on("Route"), "all on")
	LAYOUT = true
	T.ok(not on("Profession Icons") and not on("Alt Pages"), "Blizzard Layout: no icons, no alt page step")
	T.ok(on("Auction House Prices"), "but its Queue tab's")
	LAYOUT = false
	GAME.settings.window = "pane"
	T.ok(not on("Profession Icons") and not on("Auction House Prices") and not on("Alt Pages"), "not Recipes' window: none of its steps")
	GAME.settings.window = "recipes"
	GAME.settings.useAH = false
	T.ok(not on("Auction House Prices"), "Auction House prices off: no step about them")
	GAME.settings.useAH = true
	local alts = ALTS
	ALTS = { ["Player-4"] = { name = "Gat", prof = { [182] = { skill = 1, max = 75 } } } }
	T.ok(not on("Alt Pages"), "an alt with only a gathering profession: no alt page step")
	ALTS = alts
	GAME.settings.altProfs = false
	T.ok(not on("Alt Pages"), "Show Alts' Professions off: none")
	GAME.settings.altProfs = nil
	ns.ExtraTabs = nil
	T.ok(not on("Route") and not on("Estimate or Exact"), "no Route tab: no step about it")
	ns.ExtraTabs = { route = {} }
	T.ok(on("The Strip's List") and on("Enchant Next"), "the strip's and Enchant Next's: always asked")
	-- 5.3.0's: Window Placement only with the Recipes Window (grayed otherwise), Price Basis only with
	-- Auction House prices on, Draw on Maps always.
	T.ok(on("Window Placement") and on("Price Basis") and on("Draw on Maps"), "5.3.0: all on")
	GAME.settings.window = "pane"
	T.ok(not on("Window Placement") and on("Price Basis") and on("Draw on Maps"), "5.3.0, Docked Pane: no Window Placement step")
	GAME.settings.window = "recipes"
	GAME.settings.useAH = false
	T.ok(not on("Price Basis") and on("Draw on Maps"), "5.3.0, Auction House prices off: no Price Basis step")
	GAME.settings.useAH = true
end)

-- ---- a run, through the engine -------------------------------------------------------------------
local function Run()
	OPT.open = false
	Guide.Run(Guide.NEWS_TOUR)
	local seen = {}
	for _ = 1, 30 do
		if not Guide.Running() then break end
		-- (Long enough for every left-out step before a card: about 0.9 s each, 5.7.0's eight here.)
		T.run(10)
		if not Guide.Running() then break end
		seen[#seen + 1] = Guide._Card().title:GetText()
		Guide.Next()
	end
	T.run(2)
	T.ok(not Guide.Running(), "the run ends")
	return seen
end
T.case("a run shows what applies, in order, and puts everything back", function()
	local seen = Run()
	T.eq(table.concat(seen, ","), "Window Placement,Price Basis,Draw on Maps,Route,Estimate or Exact,Profession Icons,Auction House Prices,Alt Pages,The Strip's List,Enchant Next",
		"everything up: all ten, the newest first")
	T.eq(ns.Window.tourRaised, nil, "the window lowered at the end")
	T.ok(not OPT.open, "the options closed at the end")
	T.eq(W.alt, nil, "not left on an alt's page")
	STRIP = nil
	seen = Run()
	T.eq(table.concat(seen, ","), "Window Placement,Price Basis,Draw on Maps,Route,Estimate or Exact,Profession Icons,Auction House Prices,Alt Pages,Enchant Next",
		"away from a vendor: the strip's step left out silently")
	GAME.settings.window = "pane"
	seen = Run()
	T.eq(table.concat(seen, ","), "Price Basis,Draw on Maps,Enchant Next", "the Docked Pane: 5.3.0's options steps and Enchant Next")
	GAME.settings.window, STRIP = "recipes", strip
end)

-- ---- Glowey's settings window (no Daylight UI): the row scrolled into view ------------------------
T.case("without Daylight UI: the row found by its label and scrolled into view", function()
	ns.standalone = true
	GloweyOptions = NewObj("Frame", "GloweyOptions")
	local w = GloweyOptions
	w.scroll = NewObj("ScrollFrame", nil, w)
	w.scroll:SetSize(500, 300)
	w.scroll.bottom = 100
	w.body = NewObj("Frame", nil, w.scroll)
	w.body:SetSize(500, 600)
	w.body.bottom = -200
	local row = NewObj("Frame", nil, w.body)
	row:SetSize(500, 20)
	row.bottom = 10
	row:CreateFontString():SetText("Enchant Next Key")
	local scrolled
	w.scroll.SetVerticalScroll = function(_, v) scrolled = v row.bottom = 10 + v end
	OPT.open = false
	byTitle["Enchant Next"].open()
	T.ok(OPT.open and OPT.opened == "recipes", "the settings window on the Recipes page")
	local got = byTitle["Enchant Next"].target()
	T.eq(scrolled, 300, "scrolled as far as the row needs (the most it goes)")
	T.eq(got, row, "and lit once in view")
	scrolled = nil
	w.scroll.SetVerticalScroll = function(_, v) scrolled = v end
	row.bottom = 10
	T.eq(byTitle["Enchant Next"].target(), nil, "a row that can't be brought into view: nothing (the step is left out)")
	T.eq(scrolled, 300, "after trying to scroll to it")
	byTitle["Enchant Next"].close(nil)
	ns.standalone = nil
end)

-- ---- every word of 5.1.0 and 5.0.0 in the six languages -------------------------------------------------------
T.case("every L key of the entry has a line in all six languages", function()
	local function read(path)
		local f = assert(io.open(ADDON_ROOT .. "/" .. path, "r"))
		local s = f:read("*a")
		f:close()
		return s
	end
	local src = read("RecipesGuide.lua")
	local from = src:find("-- ---- What's New in 5.0.0", 1, true)
	local to = src:find('{ version = "3.2.0"', 1, true)
	T.ok(from and to and from < to, "the entry's part of RecipesGuide.lua")
	local part = src:sub(from, to)
	local keys, n = {}, 0
	for key in part:gmatch('L%["(.-)"%]') do
		if not keys[key] then keys[key] = true n = n + 1 end
	end
	T.ok(n >= 30, "its keys (" .. n .. ")")
	local function holes(s) return select(2, s:gsub("%%s", "")) end
	for _, lang in ipairs({ "deDE", "frFR", "esES", "ruRU", "koKR", "zhCN" }) do
		local file = read("Locales/" .. lang .. ".lua")
		for key in pairs(keys) do
			local at = file:find('L["' .. key .. '"] = "', 1, true)
			T.ok(at ~= nil, lang .. " has: " .. key)
			if at then
				local line = file:match('[^\n]*', at)
				local tr = line:match('= "(.*)"%s*$') or ""
				T.eq(holes(tr), holes(key), lang .. ": the same blanks in " .. key)
			end
		end
	end
end)

return T.done()
