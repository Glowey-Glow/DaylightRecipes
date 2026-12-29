-- What's New in 5.1.0 and 5.0.0 (RecipesGuide.lua): their lines and the tour of what they add. Every step's
-- open, target and close run on stand-ins for the window, the strips and Daylight UI's options
-- (and Glowey's settings window without it); each step's when() leaves it out where it doesn't
-- apply; a step whose target isn't up is left out of a run by the engine; every L key of the
-- entry has a line in all six language files, with the same blanks. Then
-- 5.10.0's two lines; 5.9.0's and 5.8.0's Pick a Look (Modules/Styles.lua, a stand-in here): the note's main button and a new
-- player's Start Tour open it, the tour follows; and the window tour's cards about the list and the
-- recipe, in each layout. Loads Guide.lua and RecipesGuide.lua itself, as test_tours.lua does.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS GloweyOptions
-- luacheck: read globals T Fire NewObj ADDON_ROOT ALL
local ns = NS
local LATEST = "5.10.0"  -- the newest entry (RecipesGuide.lua's first)
local BEFORE = "5.9.0"   -- the one after it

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
	TourParts = function() return { menu = W.named and nameButton or chipBar, body = body, tabOf = tabOf, tab = tabbed[#tabbed],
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
T.case("after the update: " .. LATEST .. "'s, " .. BEFORE .. "'s, 5.8.0's, 5.7.0's, 5.6.0's, 5.5.0's, 5.4.0's, 5.3.0's, 5.2.0's, 5.1.0's and 5.0.0's lines, and Start Tour", function()
	Guide.News(false)
	local n = Note()
	T.ok(n and n:IsShown(), "the What's New note shows")
	local text = n.body:GetText()
	T.ok(text:find("5.3.0", 1, true) and text:find("5.2.0", 1, true) and text:find("5.1.0", 1, true) and text:find("5.0.0", 1, true),
		"it names 5.3.0, 5.2.0, 5.1.0 and 5.0.0")
	T.ok(text:find("5.4.0", 1, true) < text:find("5.3.0", 1, true) and text:find("5.3.0", 1, true) < text:find("5.2.0", 1, true), "5.4.0 first, then 5.3.0")
	-- The three newest entries: a line a part, each begun by its name in the accent, the names as the screen has them.
	local function Entry(version, following, lines)
		local at, after = text:find(version, 1, true), text:find(following, 1, true)
		T.ok(at and after and at < after, version .. " before " .. following)
		local part = text:sub(at or 1, (after or 1) - 1)
		local named, inked = 0, 0
		for line in part:gmatch("•[^\n]*") do
			named = named + 1
			-- (After the dot's own "|r".)
			if line:find("^•|r  |c%x%x%x%x%x%x%x%x") then inked = inked + 1 end
		end
		T.eq(named, #lines, version .. ": its " .. #lines .. " lines")
		T.eq(inked, named, version .. ": each begins with a name in the accent")
		local words = part:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		for _, line in ipairs(lines) do
			T.ok(words:find("•  " .. line .. "\n", 1, true), version .. ": " .. line)
		end
	end
	Entry(LATEST, BEFORE, {
		"Retake Tour: shows a marked sample profession, vendor and enchanting run. No profession needed.",
		"Camping: now the last icon on the title bar, after Gathering." })
	Entry(BEFORE, "5.8.0", {
		"Card Look: now the look Recipes starts with. A look picked in Pick a Look stays.",
		"Pick a Look: the window from before is there too, as Compact Layout.",
		"Alts on the Route tab: which alt can assist, and through which step, based on skill.",
		"Send Gathering List: what an alt can gather for the route, on that alt's Gathering page. Each zone says if the alt's level is high enough.",
		"Send Pre-Craft List: what an alt can make for the route, on that alt's Professions page.",
		"Plan With Alts, under Gather It Yourself: the route counts what alts can gather or make. Off by default.",
		"Queue tab: what an alt is still getting or making is left out of what to buy.",
		"Mark as Received: for items the list didn't count. Mail from the alt counts by itself when taken.",
		"Stage Materials at the character bank: withdraws needed crafting materials and deposits unneeded ones. Checks space first." })
	Entry("5.8.0", "5.7.0", {
		"Pick a Look: a sample of each look, picked with a click.",
		"Card Look: the window's pages as cards, Standard or Bold.",
		"Recipes Window: closes when combat starts and can't be opened until it ends.",
		"Pop Out List on the Queue tab: what the queue needs in a small window, under Farm, Vendor and AH.",
		"Queue tab: what each material still to buy costs, with the total below.",
		"Buy From Vendor and Buy On AH: where to get what is still to buy.",
		"Estimate: on every cost with an Auction House price in it, even after Check Prices.",
		"Multiple Sellers on the Route tab: Cheapest or Nearest (5 More), for a pattern paid in items.",
		"Map: clicks on a pin now reach the map under it." })
	T.ok(not text:find("(Preview)", 1, true), "Card Look is no preview any more")
	T.ok(text:find("5.7.0", 1, true) < text:find("5.6.0", 1, true), "5.7.0 next")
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
		-- (After the dot's own "|r": every line has that one, so looking for any "|r" could never fail.)
		if not line:find("^•|r  |c%x%x%x%x%x%x%x%x") then plainLines[#plainLines + 1] = line end
	end
	T.eq(n53, 9, "5.3.0: its nine lines looked at")
	T.eq(table.concat(plainLines, " / "), "", "5.3.0: every line begins with its keyword in the accent")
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
	T.eq(bullets, 2 + 9 + 9 + 11 + 5 + 4 + 2 + 9 + 8 + 6 + 8, "two lines, nine, nine, eleven, five, four, two, nine, eight, six and eight")
	T.ok(text:find("farm loop, minimap pin", 1, true), "5.2.0: the gathering extras, one line")
	T.ok(text:find("patterns from bank or mail", 1, true), "5.2.0: the route extras, one line")
	T.ok(text:find("|r tab: the Auction House prices line and |c", 1, true), "keywords in the accent")
	T.eq(n.main.text:GetText(), "Start Tour", "Start Tour: a step can run")
	T.eq(DaylightRecipesDB.guide.newsSeen, LATEST, "read")
	n:Hide()
	tour = Guide.Tour(Guide.NEWS_TOUR)
	T.ok(tour and tour.news and #tour.steps == 21, "the tour of 5.7.0, 5.4.0, 5.3.0, 5.1.0 and 5.0.0: ten steps, one, three, two and five (" .. tostring(tour and #tour.steps) .. ")")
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
	for _, title in ipairs({ "Window Placement", "Price Basis", "Draw on Maps", "Route", "Estimates", "Profession Icons", "Auction House Prices", "Alt Pages", "The Strip's List", "Enchant Next" }) do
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
	_, got = walk("Estimates")
	T.ok(got and got[1] == tabOf.route and got[2] == routeTotals, "Estimates: the tab and the totals")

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
	T.ok(not on("Route") and not on("Estimates"), "no Route tab: no step about it")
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
		-- (Long enough for every left-out step before a card: about 0.9 s each, 5.7.0's ten here.)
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
	T.eq(table.concat(seen, ","), "Window Placement,Price Basis,Draw on Maps,Route,Estimates,Profession Icons,Auction House Prices,Alt Pages,The Strip's List,Enchant Next",
		"everything up: all ten, the newest first")
	T.eq(ns.Window.tourRaised, nil, "the window lowered at the end")
	T.ok(not OPT.open, "the options closed at the end")
	T.eq(W.alt, nil, "not left on an alt's page")
	STRIP = nil
	seen = Run()
	T.eq(table.concat(seen, ","), "Window Placement,Price Basis,Draw on Maps,Route,Estimates,Profession Icons,Auction House Prices,Alt Pages,Enchant Next",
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
	local newAt = src:find('{ version = "' .. LATEST .. '"', 1, true)
	local newTo = src:find('{ version = "' .. BEFORE .. '"', 1, true)
	T.ok(newAt and newTo and from < newAt and newAt < newTo and newTo < to, "the newest entry, then " .. BEFORE .. "'s")
	local keys, n = {}, 0
	for key in src:sub(from, to):gmatch('L%["(.-)"%]') do
		if not keys[key] then keys[key] = true n = n + 1 end
	end
	for _, key in ipairs({ "Card Look", "%s: the window's pages as cards, %s or %s." }) do
		T.ok(keys[key], "still said: " .. key)
	end
	-- (30 without the newest entry's own keys, which are counted too: at most 30 of them.)
	T.ok(n >= 60, "its keys (" .. n .. ")")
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

-- ---- Pick a Look, before the tour -----------------------------------------------------------------------
-- fn(opened) with a stand-in for Modules/Styles.lua: opened = what each Open was given ({ after, options = whether the
-- options were still open }). All of it put back after it.
local function WithPicker(fn)
	local opened = {}
	ns.Styles = { Open = function(after) opened[#opened + 1] = { after = after, options = OPT.open } end }
	local ok, err = pcall(fn, opened)
	ns.Styles, OPT.open, GAME.settings.window = nil, false, "recipes"
	if Guide.Running() then Guide.Close() end
	if Note():IsShown() then Note():Hide() end
	T.run(2)
	if not ok then error(err, 0) end
end
-- The note for a player who read up to this version, and its two buttons.
local function Buttons(seen)
	DaylightRecipesDB.guide.newsSeen = seen
	Guide.News(false)
	return Note().main.text:GetText() .. " / " .. Note().other.text:GetText()
end

T.case("What's New: Pick a Look is the main button, a tour in the note follows it", function()
	WithPicker(function(opened)
		T.eq(Buttons("3.2.0"), "Pick a Look / Start Tour", "with releases that have a tour")
		OPT.open = true
		Note().main:Click()
		T.eq(#opened, 1, "pressed: opened, once")
		T.eq(opened[1].options, false, "the options closed first")
		T.run(5)
		T.ok(not Guide.Running(), "no tour while it is up")
		opened[1].after()
		T.run(1)
		T.ok(Guide.Running(), "What's New's tour after it")
		Guide.Close()
		T.eq(Buttons("5.7.0"), "Pick a Look / Okay", "from 5.7.0: no tour in the note")
		Note().main:Click()
		T.eq(#opened, 2, "pressed: opened")
		T.eq(opened[2].after, nil, "nothing to follow")
		-- (5.8.1 has no entry of its own: its players read up to 5.8.0's, so only the two after it are listed.)
		-- FAULT: 5.9.0 without its own offer: the players whose look just changed are not shown the way back.
		T.eq(Buttons("5.8.0"), "Pick a Look / Okay", "from 5.8.0 or 5.8.1: offered again, by " .. BEFORE .. "'s own entry")
		local text = Note().body:GetText()
		T.ok(text:find(LATEST, 1, true) and text:find(BEFORE, 1, true) and not text:find("5.8.0", 1, true), "and only " .. LATEST .. "'s and " .. BEFORE .. "'s lines")
		OPT.open = true
		Note().main:Click()
		T.eq(#opened, 3, "pressed: opened")
		T.eq(opened[3].options, false, "the options closed first")
		T.eq(opened[3].after, nil, "nothing to follow")
	end)
end)

T.case("What's New without it: another window in use, or no Modules/Styles.lua", function()
	T.eq(Buttons("5.7.0"), "Okay / Retake Tour", "not loaded")
	T.eq(Buttons(BEFORE), "Okay / Retake Tour", "not loaded, from " .. BEFORE)
	T.eq(Buttons("3.2.0"), "Start Tour / Okay", "not loaded, with a tour")
	WithPicker(function(opened)
		for _, window in ipairs({ "game", "pane" }) do
			GAME.settings.window = window
			T.eq(Buttons("5.7.0"), "Okay / Retake Tour", window)
			T.eq(Buttons(BEFORE), "Okay / Retake Tour", window .. ", from " .. BEFORE)
			T.eq(Buttons("3.2.0"), "Start Tour / Okay", window .. ", with a tour")
		end
		T.eq(#opened, 0, "never opened")
	end)
end)

T.case("a new player's Start Tour: Pick a Look, then the window's tour", function()
	WithPicker(function(opened)
		Guide.Welcome()
		T.eq(Note().main.text:GetText(), "Start Tour", "the welcome's main button")
		OPT.open = true
		Note().main:Click()
		T.eq(#opened, 1, "pressed: opened, once")
		T.eq(opened[1].options, false, "the options closed first")
		T.run(5)
		T.ok(not Guide.Running(), "no tour while it is up")
		opened[1].after()
		T.run(2)
		T.ok(Guide.Running() and Guide._Card().title:GetText() == "Professions", "the window's tour after it")
		Guide.Close()
		-- (Modules/Styles.lua not loaded: the tour at once.)
		ns.Styles = nil
		Guide.Welcome()
		Note().main:Click()
		T.ok(Guide.Running(), "without it: the tour at once")
		T.eq(#opened, 1, "and nothing else")
	end)
end)

-- (Card Look keeps the recipe on the right as the Blizzard Layout does, with no Details button and no line above the
-- craft bar: Modules/Look.lua, Look.Shape.)
T.case("the window's tour: The Recipe in the Blizzard Layout and in Card Look, else Details", function()
	local cards = false
	local function Card()
		local out = {}
		for _, step in ipairs(Guide.Tour("window").steps) do
			if (step.title == "The Recipe" or step.title == "Details") and step.when() then out[#out + 1] = step.title end
		end
		return table.concat(out, ", ")
	end
	T.eq(Card(), "Details", "Modules/Look.lua not loaded")
	ns.Look = { On = function() return cards end }
	local ok, err = pcall(function()
		T.eq(Card(), "Details", "the compact window")
		cards = true
		T.eq(Card(), "The Recipe", "Card Look")
		cards, LAYOUT = false, true
		T.eq(Card(), "The Recipe", "the Blizzard Layout")
	end)
	ns.Look, LAYOUT = nil, false
	if not ok then error(err, 0) end
end)

-- FAULT: the Recipes card without its Card Look words: it says the chance, cost and sale value show above the craft bar.
T.case("the window's tour: the Recipes card in each layout, and no card about the line Card Look hides", function()
	local cards = false
	local function Plain(v) return (tostring(value(v)):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	-- The Recipes card's words, and the titles of the cards on show that speak of that line.
	local function Read()
		local recipes, line = nil, {}
		for _, step in ipairs(Guide.Tour("window").steps) do
			if step.when == nil or step.when() then
				local text = Plain(step.text)
				if step.title == "Recipes" then recipes = text end
				if (text .. Plain(step.key)):find("above the craft bar", 1, true) then line[#line + 1] = step.title end
			end
		end
		return recipes, table.concat(line, ", ")
	end
	ns.Look = { On = function() return cards end }
	local ok, err = pcall(function()
		local text, line = Read()
		T.ok(text:find("^Known recipes by category%. Pick one:"), "the compact window: by category, as Shelves.lua lists them")
		T.eq(line, "Recipes, Details", "the compact window has the line")
		cards = true
		text, line = Read()
		T.eq(text, "Favorites at the top of the recipe list; categories in the game's order.\nShift-click: Link to Chat", "Card Look")
		T.eq(line, "", "Card Look: no card speaks of it")
		cards, LAYOUT = false, true
		text, line = Read()
		T.ok(text:find("^Known recipes by category%."), "the Blizzard Layout: as it was")
		T.eq(line, "", "nor in the Blizzard Layout")
	end)
	ns.Look, LAYOUT = nil, false
	if not ok then error(err, 0) end
end)

return T.done()
