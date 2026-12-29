-- Tours never start by themselves: Guide.Offer shows one toast per tour and account, after the
-- welcome is answered, and never runs a tour; the Help card starts each of them. Loads Guide.lua
-- and RecipesGuide.lua itself (they are not in the runner's list: they need Daylight UI's table).
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS
-- luacheck: read globals T Fire NewObj ADDON_ROOT
local ns = NS

-- Daylight UI, as much of it as the guide's engine touches.
ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end
DaylightUI = { API = ns.API, Set = function(_, _, key, value) GAME.settings[key] = value end,
	Get = function() return true end }

-- A player from before this version: the welcome answered, no tour taken.
DaylightRecipesDB = { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "2.5.0", tours = {} }, chars = {} }

for _, file in ipairs({ "Guide.lua", "RecipesGuide.lua" }) do
	local chunk = assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
local Guide = ns.Guide
T.ok(Guide and Guide.Offer, "the guide loaded")
Fire("ADDON_LOADED", "DaylightRecipes")

local function offered() return DaylightRecipesDB.guide.offered or {} end

-- The window shows for the first time: a toast, not a tour.
Guide.Offer("window")
T.run(3)
T.eq(Guide.Running(), false, "no tour starts by itself")
T.eq(offered().window, true, "the window's tour was offered by a toast")
T.eq(DaylightRecipesDB.guide.tours.window, nil, "and is not marked as taken")

-- Its tabs and the same window again: no second toast for the same tour.
local before = offered()
Guide.Offer("tab-queue")
Guide.Offer("tab-missing")
Guide.Offer("window")
T.run(3)
T.eq(Guide.Running(), false, "a tab does not start a tour either")
T.eq(offered(), before, "one toast per tour, ever")
T.eq(offered()["tab-queue"], nil, "a tab belongs to the window's tour")

-- A strip and the enchanting row have tours of their own.
Guide.Offer("shop")
Guide.Offer("enchant")
T.run(3)
T.eq(offered().shop, true, "the strips' tour is offered once")
T.eq(offered().enchant, true, "and the enchanting runs'")
T.eq(Guide.Running(), false, "still no tour running")

-- A tour already taken is not offered.
DaylightRecipesDB.guide.offered = nil
DaylightRecipesDB.guide.tours.window = true
Guide.Offer("window")
Guide.Offer("tab-queue")
T.run(3)
T.eq(offered().window, nil, "no toast for a tour the player has taken")

-- Before the welcome is answered nothing is offered; once it is, the toast comes.
DaylightRecipesDB.guide.tours = {}
DaylightRecipesDB.guide.offered = nil
DaylightRecipesDB.guide.welcomed = nil
Guide.Offer("shop")
T.run(6)
T.eq(offered().shop, nil, "the toast waits for the welcome")
-- (Answered: the welcome note hides and our busy flag clears, the moment Guide.Offer asks again; no
-- retry every 2 s. Stood in for by a Hold let go, which clears the same flag: Guide.lua Mark.)
Guide.Hold("welcome", true)
DaylightRecipesDB.guide.welcomed = true
Guide.Hold("welcome", false)
T.run(6)
T.eq(offered().shop, true, "and comes once it is answered")

-- Asked for, a tour runs: the Help card's buttons.
local help = Guide.HelpGroup()
local labels = {}
for _, item in ipairs(help.items) do labels[#labels + 1] = item.label end
T.eq(labels[1], "Retake Tour", "the Help card starts the window's tour")
T.eq(labels[2], "Shop Strip Tour", "and the strips'")
T.eq(labels[3], "Enchanting Runs Tour", "and the enchanting runs'")
T.eq(labels[4], "Route Tour", "and the Route tab's")
T.eq(labels[5], "What's New", "then What's New")
T.eq(help.items[4].hidden, nil, "the Route tour's button is always there")
T.eq(help.items[2].hidden, nil, "and the other tours' buttons")
help.items[2].func()
T.eq(Guide.Running(), true, "Shop Strip Tour runs when asked")
-- (Away from a vendor, a trainer and the Auction House: no strip is up, and every step's card
-- stands alone. The tour runs through all the same.)
local walked = 0
for _ = 1, 30 do
	if not Guide.Running() then break end
	T.run(1)
	walked = walked + 1
	Guide.Next()
end
T.eq(Guide.Running(), false, "it runs to its end with nothing to point at")
T.eq(walked, #Guide.Tour("shop").steps, "every one of its steps shown")
T.eq(DaylightRecipesDB.guide.tours.shop, true, "a tour taken is remembered")

-- ==================================================================================================
-- Every step of every tour against what the plugin now is
-- ==================================================================================================
local function read(file)
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "r"))
	local src = f:read("*a")
	f:close()
	return src
end

-- The plugin's own files (the .toc's, those in Modules\ and UI\ too), without the one the tours are written in and without
-- the languages (Locales\): each of those has every key, on screen or not.
local sources = {}
for line in read("DaylightRecipes.toc"):gmatch("[^\r\n]+") do
	local path = line:gsub("\\", "/")
	local file = path:match("^([%w_]+%.lua)$") or path:match("^(Modules/[%w_]+%.lua)$") or path:match("^(UI/[%w_]+%.lua)$")
	-- (Guide.lua has the Help card's own buttons, which the tours name: Retake Tour.)
	if file and file ~= "RecipesGuide.lua" then sources[#sources + 1] = read(file) end
end
T.ok(#sources > 20, "the plugin's files are read (" .. #sources .. ")")
local function onScreen(label)
	local needle = 'L["' .. label .. '"]'
	for _, src in ipairs(sources) do
		if src:find(needle, 1, true) then return true end
	end
	return false
end

-- No step names a label that is not on screen any more: every label a tour puts in a pop
-- (Pop(L["..."])) is a string some other file of the plugin still shows.
local guideSrc = read("RecipesGuide.lua")
local popped = 0
for label in guideSrc:gmatch('Pop%(L%["(.-)"%]%)') do
	popped = popped + 1
	T.ok(onScreen(label), ("the tours name \"%s\": it is still a label of the plugin"):format(label))
end
T.ok(popped >= 20, "the tours' labels were found (" .. popped .. ")")
-- And every title that is a control's own name is that control's name.
for _, title in ipairs({ "Roll Up", "Details", "Queue", "Recipes", "Remove", "Check Prices",
	"Route", "Gather It Yourself" }) do
	T.ok(onScreen(title), "a step titled " .. title .. ": the control of that name exists")
end

-- The window's parts, as Window.TourParts really names them (read from Window.lua), each a frame.
local windowSrc = read("Window.lua")
local body = windowSrc:match("function Window%.TourParts%(%)(.-)\nend")
T.ok(body ~= nil, "Window.TourParts is there")
local partKeys = {}
for key in body:match("return (%b{})"):gmatch("([%a_]+) = ") do partKeys[key] = true end
for _, key in ipairs({ "menu", "tabs", "tabOf", "list", "craft", "body", "swap", "details", "roll", "summary" }) do
	T.ok(partKeys[key], "the window still hands the tour its part: " .. key)
end
local TABS = { "recipes", "queue", "missing" }
local stateSrc = read("WindowState.lua")
for _, key in ipairs(TABS) do
	T.ok(stateSrc:find('"' .. key .. '"', 1, true), "the window still has the tab: " .. key)
end
local parts, tabbed = {}, {}
for key in pairs(partKeys) do parts[key] = NewObj("Frame") end
parts.tabOf, parts.tabs = {}, {}
for i, key in ipairs(TABS) do
	parts.tabOf[key] = NewObj("Button")
	parts.tabs[i] = parts.tabOf[key]
end
parts.tab = "recipes"
ns.Window = {
	TourParts = function() return parts end,
	SetTab = function(key) tabbed[#tabbed + 1] = key parts.tab = key end,
	ShowForTour = function() end, TourDone = function() end,
}
-- (Camping's page is opened for its card: the window's own names for it.)
ns.Win = ns.Win or {}
ns.Win.CAMP = "camp"
ns.Window.ShowGather = function(key) ns.Win.gather = key end
local isTab = {}
for _, key in ipairs(TABS) do isTab[key] = true end

-- A step's part resolved: a frame, or a list of frames with none missing.
local function isFrame(v) return type(v) == "table" and rawget(v, "kind") ~= nil end
local function resolves(got)
	if isFrame(got) then return true end
	if type(got) ~= "table" then return false end
	local n = 0
	for k, v in pairs(got) do
		if type(k) ~= "number" or not isFrame(v) then return false end
		n = n + 1
	end
	return n > 0 and n == #got
end
local function words(step)
	local text = step.text
	if type(text) == "function" then text = text() end
	return text
end
local function keyOf(step)
	local key = step.key
	if type(key) == "function" then key = key() end
	return key
end
local function sound(id, step, i)
	local what = ("%s step %d (%s)"):format(id, i, tostring(step.title))
	T.ok(type(step.title) == "string" and step.title ~= "", what .. ": a title")
	local text = words(step)
	T.ok(type(text) == "string" and #text > 20, what .. ": its words")
	T.ok(not text:find("%%s") and not text:find("%%d"), what .. ": every blank in them is filled")
	T.ok(#text <= 420, what .. ": short enough for the card (" .. #text .. " letters)")
	-- Its key point: the one thing to do or remember, one short sentence, not said again above it.
	local key = keyOf(step)
	T.ok(type(key) == "string" and #key >= 10, what .. ": a key point")
	if type(key) == "string" then
		T.ok(#key <= 90, what .. ": the key point is short (" .. #key .. " letters)")
		T.ok(key:sub(-1) == ".", what .. ": a whole sentence")
		T.ok(not text:find(key:sub(1, -2), 1, true), what .. ": the text doesn't say it again")
	end
	T.ok(not text:find("auction house", 1, true) and not (key or ""):find("auction house", 1, true),
		what .. ": one spelling, Auction House")
end

-- ---- the window's tour ---------------------------------------------------------------------------
local window = Guide.Tour("window")
T.ok(window and #window.steps >= 10 and #window.steps <= 20, "the window's tour: every part, compact or Blizzard Layout, some only where they apply (" .. #window.steps .. ")")
local titles = {}
for i, step in ipairs(window.steps) do
	sound("window", step, i)
	titles[step.title] = step
	tabbed = {}
	if step.enter then step.enter() end
	for _, key in ipairs(tabbed) do T.ok(isTab[key], ("window step %d opens a tab that exists: %s"):format(i, key)) end
	if step.part then
		local ok, got = pcall(step.part)
		T.ok(ok and resolves(got), ("window step %d (%s): what it points at is there"):format(i, step.title))
	end
end
for _, title in ipairs({ "Professions", "Recipes", "Crafting", "Details", "Roll Up",
	"Queue", "To Learn", "The Swap Button", "Cost and Profit", "Settings" }) do

	T.ok(titles[title] ~= nil, "the window's tour has the step: " .. title)
end
-- What is new is said where it is met.
T.ok(words(titles["Professions"]):find("Show Alts' Professions", 1, true), "the menu's step names the option that hides alts' professions")
T.ok(words(titles["Roll Up"]):find("Craft Next", 1, true) and words(titles["Roll Up"]):find("queue", 1, true),
	"Roll Up's step says the rolled-up bar is the queue's next, with Craft Next")
T.eq(titles["Leveling Guide"], nil, "no step about the Leveling Guide: it is gone")
T.eq(titles["Materials"], nil, "nor about its Materials tab")
T.eq(titles["Professionally Lost"], nil, "no step about Professionally Lost: it is part of Glowey's Recipes now")
T.ok(words(titles["Queue"]):find("strips at vendors", 1, true), "the queue's step says its materials are on the strips")
T.ok(keyOf(titles["To Learn"]):find("pin it on the map", 1, true), "the To Learn step's key point says how to find a source")
-- The Crafting card: Max fills in the count; in the Blizzard Layout the button is Create All and crafts at once.
-- FAULT: the card with Max's words in both layouts.
do
	local wasWin, layout = rawget(ns, "Win"), false
	local function said() return (words(titles["Crafting"]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local MAX = "Max fills in all you can make; Queue queues it instead. Queue materials show on the strips at vendors and the Auction House."
	rawset(ns, "Win", { Lay = { Active = function() return layout end } })
	local ok, err = pcall(function()
		T.eq(said(), MAX, "Crafting, the compact window: Max fills in the count")
		layout = true
		T.eq(said(), "Create All (Enchant All for enchants) makes all you can at once; Shift-click only fills in the count. Queue queues it instead. "
			.. "Queue materials show on the strips at vendors and the Auction House.", "Crafting, the Blizzard Layout: Create All crafts at once")
		sound("window (Blizzard Layout)", titles["Crafting"], 0)
		layout = false
		T.eq(said(), MAX, "asked each time the card is drawn")
	end)
	rawset(ns, "Win", wasWin)
	if not ok then error(err, 0) end
end
-- The Blizzard Layout card: in every look but its own, Card Look (the start look) too, since turning it on turns that off
-- (Core.lua's BlizzardSet).
-- FAULT: the card left out while New Layout or Card Look draws.
do
	local wasPreview, card = rawget(ns, "Preview"), titles["Blizzard Layout"]
	local wasLayout, wasWindow = GAME.settings.blizzardLayout, GAME.settings.window
	local ok, err = pcall(function()
		GAME.settings.window = "recipes"
		T.eq(card.when(), true, "Blizzard Layout: told in the compact window")
		rawset(ns, "Preview", { On = function() return true end, Cards = function() return "standard" end })
		T.eq(card.when(), true, "and in Card Look")
		GAME.settings.blizzardLayout = true
		T.eq(card.when(), false, "not while it is on")
		GAME.settings.blizzardLayout = nil
		GAME.settings.window = "pane"
		T.eq(card.when(), false, "nor with another window in use")
	end)
	rawset(ns, "Preview", wasPreview)
	GAME.settings.blizzardLayout, GAME.settings.window = wasLayout, wasWindow
	if not ok then error(err, 0) end
end
-- A missing part is no error: the card stands alone (a part of a window that is not open).
parts.roll, parts.summary, parts.details = nil, nil, nil
for i, step in ipairs(window.steps) do
	if step.part then T.ok((pcall(step.part)), ("window step %d: a part that is not there raises nothing"):format(i)) end
end

-- The two steps that are only for some players: not in a run without what they are about.
local function runLength(id)
	Guide.Run(id)
	local n = 0
	for _ = 1, 40 do
		if not Guide.Running() then break end
		T.run(1)
		n = n + 1
		Guide.Next()
	end
	T.eq(Guide.Running(), false, id .. ": runs to its end")
	return n
end
GAME.settings.window = "recipes"
ns.Pane = { ProfitCould = function() return false end }
local plain = runLength("window")
-- (Nor, in the compact window, the Blizzard Layout's two (The Recipe, Link to Chat) and Camping's,
-- told only with camping recipes, nor the card for another window in use.)
T.eq(plain, #window.steps - 5, "without the Docked Pane's hand-off: not its step")
ns.Pane.ProfitCould = function() return true end
T.eq(runLength("window"), plain, "Daylight UI could show profit, but Recipes' own window is in use: no step about the pane")
GAME.settings.window = "pane"
-- (Its step in and the first card saying whose window is shown, the Blizzard Layout's out: that is about Recipes' own
-- window, not in use here.)
T.eq(runLength("window"), plain + 1, "the Docked Pane beside a Daylight UI that shows cost and profit: its step, and not the Blizzard Layout's")
ns.Pane.ProfitCould = function() return false end
T.eq(runLength("window"), plain, "the pane without that: no step (and no Blizzard Layout step)")
GAME.settings.window = "recipes"

-- ---- the strips' tour ------------------------------------------------------------------------------
local shop = Guide.Tour("shop")
T.ok(shop and #shop.steps >= 6 and #shop.steps <= 10, "the strips' tour: no more than ten steps (" .. #shop.steps .. ")")
local shopTitles = {}
for i, step in ipairs(shop.steps) do
	sound("shop", step, i)
	shopTitles[step.title] = step
	T.ok(type(step.part) == "function", ("shop step %d points at the strip that is up"):format(i))
	local ok, got = pcall(step.part)
	T.ok(ok and got == nil, ("shop step %d: with no strip up it points at nothing, and raises nothing"):format(i))
end
for _, title in ipairs({ "The Strip", "Buying and Learning", "The List", "Profession Tags", "The Cheapest Place", "Remove",
	"Check Prices", "Purchases" }) do
	T.ok(shopTitles[title] ~= nil, "the strips' tour has the step: " .. title)
end
T.ok(words(shopTitles["The Strip"]):find("bottom right corner", 1, true), "the strip's step says where it is at the Auction House")
T.ok(words(shopTitles["Buying and Learning"]):find("Buy What I Can Afford", 1, true)
	and words(shopTitles["Buying and Learning"]):find("Learn All Recommended", 1, true), "buying and learning names both buttons")
T.ok(words(shopTitles["The List"]):find("right end", 1, true) and words(shopTitles["The List"]):find("Search", 1, true)
	and words(shopTitles["The List"]):find("A on a controller", 1, true),
	"the list's step says where it opens and what a press does at the Auction House")
GAME.settings.vendorStrip = false
T.ok(keyOf(shopTitles["The Strip"]):find("Show Vendor Strip", 1, true), "Show Vendor Strip off: the strip's key point says so")
GAME.settings.vendorStrip = nil
T.eq(shopTitles["Two Lists"], nil, "one list: no step about two")
T.ok(words(shopTitles["Profession Tags"]):find("All", 1, true), "the tags' step names All")
T.ok(words(shopTitles["Buying and Learning"]):find("next rank", 1, true), "a trainer's strip: the next rank")
do
	local said = words(shopTitles["Check Prices"])
	T.ok(said:find("\"From the Lowest Price\" marks a row not checked yet", 1, true)
		and said:find("\"No More for Sale\" means fewer than you need", 1, true),
		"Check Prices says what \"From the Lowest Price\" and \"No More for Sale\" mean")
	T.ok(not said:find("\"about\"", 1, true), "and not \"about\", which no row says any more")
end
-- At a vendor with something needed: every step points at the real strip, and the list's steps at
-- the strip and its list once the list is open.
GAME.npc = NewObj("Frame", "FakeNpcWindow")
GAME.npc.w, GAME.npc.h = 520, 540
GAME.queue = { [2320] = 5 }
GAME.vendorPrice = { [2320] = 10 }
GAME.money = 100000
DaylightRecipesDB.shop = { vendor = true }
T.vendor({ { id = 2320, price = 10, stack = 1, max = 20 } })
T.run(1)
local strip = _G.DaylightRecipesBuyStrip
T.ok(strip and strip:IsShown() and strip.list:IsShown(), "(a vendor's strip is up, its list open)")
for i, step in ipairs(shop.steps) do
	local ok, got = pcall(step.part)
	T.ok(ok and resolves(got), ("shop step %d (%s): it points at the strip"):format(i, step.title))
	if isFrame(got) then
		T.eq(got, strip, ("shop step %d: the strip itself"):format(i))
	else
		T.ok(got[1] == strip and got[2] == strip.list, ("shop step %d: the strip and its list"):format(i))
	end
end
strip.listButton:Click()
for i, step in ipairs(shop.steps) do
	local ok, got = pcall(step.part)
	T.ok(ok and got == strip, ("shop step %d: with the list shut, the strip alone"):format(i))
end
T.leave()

-- ---- the Route tour ------------------------------------------------------------------------------
-- The Route tab's (RoutePage.lua): offered by a toast the first time the tab opens, never started by
-- itself; each card lights its part of the page (Window.TourParts' route parts, else the page), or
-- stands alone while there is no Route tab.
local route = Guide.Tour("route")
T.ok(route and #route.steps >= 2 and #route.steps <= 5, "two to five cards (" .. (route and #route.steps or 0) .. ")")
for i, step in ipairs(route.steps) do sound("route", step, i) end
local gather
for _, step in ipairs(route.steps) do if step.title == "Gather It Yourself" then gather = step end end
T.ok(gather and words(gather):find("counts to gather", 1, true) and not words(gather):lower():find("effort", 1, true),
	"Gather It Yourself: counts, never effort")
-- No Route tab: every card alone, nothing raises.
GAME.settings.window = "recipes"
ns.ExtraTabs = nil
for i, step in ipairs(route.steps) do
	if step.part then T.eq(step.part(), nil, ("route step %d: no Route tab, a card alone"):format(i)) end
end
-- The Route tab there: its steps open it and light the page under it.
ns.ExtraTabs = { route = {} }
parts.tabOf.route = NewObj("Button")
for i, step in ipairs(route.steps) do
	tabbed = {}
	if step.enter then step.enter() end
	if step.enter then T.eq(tabbed[1], "route", ("route step %d opens the Route tab"):format(i)) end
	if step.part then T.ok(resolves(step.part()), ("route step %d (%s): what it points at is there"):format(i, step.title)) end
end
T.eq(runLength("route"), #route.steps, "every card shown")
-- Another tab on show than the one asked for (a profession with only its Recipes tab): nothing is lit, never that page.
do
	local set = ns.Window.SetTab
	ns.Window.SetTab = function() parts.tab = "recipes" end
	for i, step in ipairs(route.steps) do
		if step.enter then
			step.enter()
			T.eq(step.part(), nil, ("route step %d: the Recipes tab instead, nothing lit"):format(i))
		end
	end
	for _, title in ipairs({ "Queue", "To Learn" }) do
		titles[title].enter()
		T.eq(titles[title].part(), nil, title .. ": the Recipes tab instead, nothing lit")
	end
	ns.Window.SetTab = set
end
ns.ExtraTabs, parts.tabOf.route = nil, nil
DaylightRecipesDB.guide.offered = nil
DaylightRecipesDB.guide.tours.route = nil
Guide.Offer("tab-route")
T.run(3)
T.eq((DaylightRecipesDB.guide.offered or {}).route, true, "the Route tab's first opening: a toast for its tour")
T.eq(Guide.Running(), false, "and not started")
T.eq(Guide.Tour("proflost"), nil, "no Professionally Lost tour any more")

-- ---- the enchanting runs' tour -----------------------------------------------------------------
local enchant = Guide.Tour("enchant")
T.eq(#enchant.steps, 1, "the enchanting runs' tour is its one step")
sound("enchant", enchant.steps[1], 1)
parts.craft = parts.craft or NewObj("Frame")
ns.Pane.EnchantPart = function() return nil end
T.ok(resolves(enchant.steps[1].part()), "it points at the window's craft bar")

-- ---- the key point band (Guide.lua) ---------------------------------------------------------------
-- A step's key is drawn under its text in a band of the warning color; the card is as much taller.
-- A step without one has no band.
Guide.AddTour("band-test", { steps = {
	{ title = "With", text = "Some words for the card, long enough.", key = "Do this one thing." },
	{ title = "Without", text = "Some words for the card, long enough." },
	{ title = "Empty", text = "Some words for the card, long enough.", key = function() return "" end },
} })
local tinted = {}
local realTint = ns.Host.Tint
ns.Host.Tint = function(tex, role, alpha, vertex)
	tinted[tex] = { role = role, alpha = alpha }
	return realTint(tex, role, alpha, vertex)
end
Guide.Run("band-test")
T.run(1)
local card = Guide._Card()
T.ok(card and card.key, "the card has a key point band")
T.ok(card.key:IsShown(), "shown for a step with a key")
T.eq(card.key.text.textValue, "Do this one thing.", "with the key's words")
local withH = card:GetHeight()
local fill, edge = tinted[card.key.fill], tinted[card.key.edges[1]]
T.ok(fill and fill.role == "WARN" and math.abs(fill.alpha - 0.15) < 0.001, "a faint fill of the warning color (0.15), following the look")
T.ok(edge and edge.role == "WARN" and math.abs(edge.alpha - 0.6) < 0.001, "a 1 px border of it (0.6)")
ns.Host.Tint = realTint
T.eq(card.key:GetHeight(), 14 + 16, "8 px of padding round its words")
Guide.Next()
T.run(1)
T.ok(not card.key:IsShown(), "no band for a step without a key")
T.eq(withH - card:GetHeight(), 8 + 14 + 16, "and the card is shorter by the band and its gap")
Guide.Next()
T.run(1)
T.ok(not card.key:IsShown(), "an empty key: no band either")
Guide.Close()

-- W8 (audit 2026-12-09): the tour's full-screen layer blocks clicks only while a card is drawn. From
-- Next until the next card shows (up to 0.3 s plus four looks 0.2 s apart) it takes none, nor once
-- the tour is over; a look that errors ends the tour instead of leaving the dim up.
local layer = card:GetParent()
Guide.AddTour("w8", { steps = {
	{ title = "One", text = "Click-blocking card." },
	{ title = "Two", text = "Opens something first.", enter = function() end },
	{ title = "Three", text = "Its card fails to draw." },
} })
T.ok(Guide.Run("w8"), "a tour with a click-blocking first card runs")
T.run(1)
T.eq(layer:IsMouseEnabled(), true, "its card drawn: the layer blocks clicks behind it")
Guide.Next()
T.eq(layer:IsMouseEnabled(), false, "between steps (no card drawn yet): no click-block")
T.run(1)
T.eq(layer:IsMouseEnabled(), true, "the next card drawn: blocking again")
-- (The third card's drawing fails: its title can't be set.)
rawset(card.title, "SetText", function() error("drawing the card failed") end)
local errsBefore = #ERRORS
Guide.Next()
T.run(2)
rawset(card.title, "SetText", nil)
T.eq(Guide.Running(), false, "a step whose card errors ends the tour")
T.eq(layer:IsShown(), false, "and the dim is gone")
T.eq(layer:IsMouseEnabled(), false, "taking no click")
T.ok(#ERRORS > errsBefore, "the error is reported")
ERRORS = {}

return T.done()
