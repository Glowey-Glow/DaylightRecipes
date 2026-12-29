-- Glowey's Recipes' welcome, what's new and tours (the engine: Guide.lua). Loaded before Core.lua,
-- so its options can show the Help card; Window.lua and the rest are looked up when needed.
-- luacheck: read globals C_AddOns
local ADDON, ns = ...
local Guide = ns.Guide
if not Guide then return end
local L = ns.L
local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)
local Pop = Guide.Pop

local function Loaded(name)
	return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) or false
end

-- DaylightUI's own profession window is the one to go back to: it's on, or Glowey's Recipes
-- holds it off (Swap.lua: Swap.Holding, db.duiCraftHeld; db.duiCraftWas up to 4.0.1, until given
-- back). Read after login, when DaylightUI's modules are up.
local function DaylightHasCraft()
	if ns.standalone then return false end
	if ns.Swap and ns.Swap.Holding and ns.Swap.Holding() then return true end
	local db = _G.DaylightRecipesDB
	if type(db) == "table" and (db.duiCraftHeld or db.duiCraftWas) then return true end
	local API = ns.API
	local ok, on = pcall(API.GetSetting, "Professions", "enabled")
	return ok and on ~= false and on ~= nil
end

-- The window Glowey's Recipes takes the place of, and the "Profession window" choice that gives it
-- back ("pane": DaylightUI's or DaylightMogul's window, which Swap.lua turns back on).
local function Theirs()
	if Loaded("DaylightMogul") then return L["DaylightMogul's profession window"], "pane", L["Revert to DaylightMogul's Window"] end
	if DaylightHasCraft() then return L["Daylight UI's profession window"], "pane", L["Revert to Daylight UI's Window"] end
	return L["the game's profession window"], "game", L["Revert to the Game's Window"]
end
local function GiveBack()
	local _, mode = Theirs()
	pcall(DUI.Set, DUI, ADDON, "window", mode)
end

local function Get(key) return ns.Get and ns.Get(key) end

-- Where the settings are, for text that sends the player there: asked each time the text is drawn,
-- never kept. With Daylight UI, GloweyLib Hub's Path gives the options rail's own words ("Plugins >
-- Glowey's Recipes > Recipes" on Daylight UI 3.0.1 and later, where each plugin has its own section
-- under its RegisterPlugin title; "Plugins > Glowey's > Recipes" while an older one folds Glowey's
-- plugins; Hub.lua MINOR 6, I.Path). Without it (nil), Glowey's own window: /glowey, whose list
-- names the page (Host.lua I.Rail: e.label). group: the label of a group on the page, or nil.
function ns.SettingsPath(group)
	local Hub = ns.Hub
	local ok, path = false, nil
	if Hub and type(Hub.Path) == "function" then ok, path = pcall(Hub.Path, ADDON, L["Recipes"]) end
	if not ok or type(path) ~= "string" or path == "" then path = "/glowey > " .. L["Recipes"] end
	if type(group) == "string" and group ~= "" then path = path .. " > " .. group end
	return path
end
-- The Blizzard Layout in use now (WindowLayout.lua): some steps say it its own way.
local function Layout()
	local W = ns.Win
	return W ~= nil and W.Lay ~= nil and W.Lay.Active() == true
end
-- Card Look in use now (Modules/Look.lua): the recipe always on the right as well, no Details button and no line above
-- the craft bar.
local function CardLook() return ns.Look ~= nil and ns.Look.On() == true end
local function Parts() return ns.Window and ns.Window.TourParts and ns.Window.TourParts() or {} end

-- The strips at vendors, trainers and the Auction House (Shop.lua): the one on show, else nil.
local function Strip() return ns.Shop and ns.Shop.TourPart and ns.Shop.TourPart() or nil end

-- (A step about the list lights the strip and its list when the list is open, else the strip; with
-- no strip up at all, nothing.)
local function StripAndList()
	local strip = Strip()
	if strip and strip.list and strip.list:IsShown() then return { strip, strip.list } end
	return strip
end

-- ---- What's New in 5.0.0: the tour of what it adds ------------------------------------------------
-- (Guide.lua's What's New tour: target / open / close / when. A step whose target isn't on screen
-- is left out by the engine, silently: a strip away from a vendor, a page not open.)

-- Glowey's Recipes' own window is the one in use (not the game's, not the Docked Pane).
local function OwnWindow() return Get("window") == "recipes" and ns.Window ~= nil end

-- The window up for a step, above everything (Window.ShowForTour), on a tab; and down again for
-- a step in the options (it would cover them: Window.TourDone puts back the tab it had).
local function Raise(tab)
	local Win = ns.Window
	if not Win then return end
	Win.ShowForTour()
	if tab and Win.SetTab then Win.SetTab(tab) end
end
local function Lower()
	local Win = ns.Window
	if Win and Win.tourRaised and Win.TourDone then Win.TourDone() end
end

-- Whether f lies inside area (top to bottom), both on screen.
local function Inside(f, area)
	if not (f and area and f.GetTop and area.GetTop) then return false end
	local t, b, at, ab = f:GetTop(), f:GetBottom(), area:GetTop(), area:GetBottom()
	return t ~= nil and b ~= nil and at ~= nil and ab ~= nil and t <= at + 1 and b >= ab - 1
end

-- A setting's row in the options, for a target. Daylight UI's JumpTo has scrolled to it
-- (Guide.OpenOption); Glowey's settings window (no Daylight UI) is scrolled here until it shows.
local function OptionTarget(key, label)
	local row = Guide.OptionRow(key, label)
	local w = ns.standalone and _G.GloweyOptions or nil
	local sc, body = w and w.scroll, w and w.body
	if row and sc and body and sc.SetVerticalScroll and not Inside(row, sc) then
		local top, rt = body:GetTop(), row:GetTop()
		if top and rt then
			local most = math.max(0, (body:GetHeight() or 0) - (sc:GetHeight() or 0))
			sc:SetVerticalScroll(math.max(0, math.min(most, top - rt - 12)))
		end
		if not Inside(row, sc) then return nil end
	end
	return row
end

-- What a step asks and says is asked with the tours' sample profession in while a tour shows it (Modules/TourSample.lua).
local function WithSample(def)
	for _, step in ipairs(def.steps) do
		for _, key in ipairs({ "when", "part", "target", "text", "key" }) do
			local fn = step[key]
			if type(fn) == "function" then
				step[key] = function(...)
					if ns.Sim then return ns.Sim.Do(fn, ...) end
					return fn(...)
				end
			end
		end
	end
	return def
end
-- (The first card about a page with it says so; the window's tag does too.)
local function Told(text)
	if not (ns.Sim and ns.Sim.On()) then return text end
	return L["Sample profession, shown for the tour only."] .. " " .. text
end

-- An alt with a crafting profession on record (the professions menu's "Alts", WindowMenu.lua's
-- AltRows): the first by name, so a run shows the same one.
local function FirstAlt()
	if Get("altProfs") == false or not (ns.Store and ns.Store.Alts and ns.LINES) then return nil end
	local best
	for guid, c in pairs(ns.Store.Alts()) do
		if type(c) == "table" and type(c.prof) == "table" then
			for line, p in pairs(c.prof) do
				if type(p) == "table" and ns.LINES[line] then
					local name = tostring(c.name or guid)
					if not best or name < best.name or (name == best.name and line < best.line) then
						best = { guid = guid, line = line, name = name }
					end
				end
			end
		end
	end
	return best
end

local TOUR_5_0_0 = WithSample({
	start = function() if OwnWindow() then ns.Window.ShowForTour() end end,
	finished = Lower,
	steps = {
		-- The title bar's chips: each profession's icon (were made-up abbreviations).
		{ title = L["Profession Icons"],
		  text = L["Each profession is its icon on the title bar; point at one for its name."],
		  key = L["The lit icon is open and shows its skill."],
		  when = function() return OwnWindow() and not Layout() end,
		  open = function() Raise("recipes") end,
		  target = function()
			local W = ns.Win
			return (W and not W.named) and Parts().menu or nil
		  end },
		-- The Queue tab's foot: whose Auction House prices, how old, and the scan (were the Leveling
		-- Guide's and Materials tabs'). Pages.Prices.
		{ title = L["Auction House Prices"],
		  text = function()
			return string.format(L["The %s tab ends with whose Auction House prices are in use, and how old."], Pop(L["Queue"]))
		  end,
		  key = function()
			local X = ns.Sources and ns.Sources.External and ns.Sources.External()
			if X and X.scans then return L["Scan the Auction House with %s for fresh prices."]:format(X.name) end
			return L["At the Auction House, %s reads today's."]:format(L["Scan Auction House Prices"])
		  end,
		  when = function() return OwnWindow() and Get("useAH") ~= false end,
		  open = function() Raise("queue") end,
		  target = function()
			local p = Parts()
			local tab = p.tabOf and p.tabOf.queue
			if not (tab and p.body) then return nil end
			-- (The scan's row when it's there and on screen, else the page.)
			local scan = Guide.FindText(p.body, L["Scan Auction House Prices"])
			if scan and Inside(scan, p.body) then return { tab, scan } end
			return { tab, p.body }
		  end },
		-- An alt's page: its profession's icon before the name, the name's arrow opening the Professions page.
		{ title = L["Alt Pages"],
		  text = L["An alt's page shows its profession's icon and skill."],
		  key = L["Press the name for the Professions page."],
		  when = function() return OwnWindow() and not Layout() and FirstAlt() ~= nil end,
		  open = function()
			local a = FirstAlt()
			Raise()
			if a and ns.Window.ShowAlt then ns.Window.ShowAlt(a.guid, a.line) end
		  end,
		  close = function()
			if ns.Win and ns.Win.alt and ns.Window.tourRaised then ns.Window.TourRaise() end
		  end,
		  target = function()
			if not (ns.Win and ns.Win.alt and ns.Win.named) then return nil end
			return Parts().menu
		  end },
		-- The strips list the crafting queue's materials (the Guide List is gone), with profession
		-- tags at the top and two-line rows. Only at a vendor or the Auction House with a strip up.
		{ title = L["The Strip's List"],
		  text = L["The strip lists what the queue needs. Each row: the amount on the right, what it covers under it."],
		  key = L["Press a tag to show only that profession's items."],
		  target = StripAndList },
		-- Enchant Next casts the enchant picked in the window (it followed the guide's step).
		{ title = L["Enchant Next"],
		  text = function()
			return string.format(L["%s casts the enchant picked in the window on the item in the enchant slot."], Pop(L["Enchant Next"]))
		  end,
		  key = function()
			return L["Set it in the game's Key Bindings: AddOns > Glowey's Recipes > %s."]:format(L["Enchant Next"])
		  end,
		  open = function()
			Lower()
			Guide.OpenOption("recipes", "enchantNextKey")
		  end,
		  close = function(nextStep)
			if not (nextStep and nextStep.optionsStep) then Guide.CloseOptions() end
		  end,
		  optionsStep = true,
		  target = function() return OptionTarget("enchantNextKey", L["Enchant Next Key"]) end },
	},
})

ns.WhatsNewTour = TOUR_5_0_0   -- (for the tests: Tools/tests/dui/test_tour.lua)

-- ---- What's New in 5.1.0: Professionally Lost joins; the Route tab --------------------------------
-- The Route tab is RoutePage.lua's (ns.ExtraTabs.route); its parts for a tour come from
-- Window.TourParts() (routeStep: the step card, routeSteps: the step list, routeTotals: the totals),
-- each step lighting the tab and its page when a part isn't there.

local function HasRoute() return OwnWindow() and ns.ExtraTabs ~= nil and ns.ExtraTabs.route ~= nil end

-- The Route tab's button, with part (or the page under the tab when the part isn't drawn). Another tab on show (a
-- profession the data has no recipes for has only its Recipes tab): nothing.
local function RoutePart(name)
	return function()
		local p = Parts()
		if p.tab ~= "route" then return nil end
		local tab = p.tabOf and p.tabOf.route
		local part = p[name] or p.body
		if tab and part then return { tab, part } end
		return part or tab
	end
end

local TOUR_5_1_0 = WithSample({
	start = function() if OwnWindow() then ns.Window.ShowForTour() end end,
	finished = Lower,
	steps = {
		{ title = L["Route"],
		  text = function()
			return string.format(L["%s is part of Glowey's Recipes now: the %s tab plans the cheapest way to the next skill cap."], Pop("Professionally Lost"), Pop(L["Route"]))
		  end,
		  key = L["Each step: the recipe, about how many crafts, the materials."],
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RoutePart("routeStep") },
		{ title = L["Estimates"],
		  text = L["Any amount with an Auction House price says Estimate. Prices over 3 days old are listed, never added."],
		  key = L["At the Auction House, Check Prices reads today's listings."],
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RoutePart("routeTotals") },
	},
})
ns.WhatsNewTour51 = TOUR_5_1_0   -- (for the tests)

-- ---- What's New in 5.3.0: its new options ------------------------------------------------------
-- Help's What's New lists the newest three releases (Guide.lua NEWS_MAX); from 5.3.0 on, 5.0.0's
-- options step is past them, so 5.3.0 brings its own: steps on the options page, for every
-- Profession Window choice (Window Placement only while the Recipes Window is in use: grayed
-- otherwise, Core.lua's WindowOff; Price Basis only with Auction House prices on: NoAH).
local function OptionStep(t)
	t.optionsStep = true
	t.open = function()
		Lower()
		Guide.OpenOption("recipes", t.optKey)
	end
	t.close = function(nextStep)
		if not (nextStep and nextStep.optionsStep) then Guide.CloseOptions() end
	end
	t.target = function() return OptionTarget(t.optKey, t.title) end
	return t
end

local TOUR_5_3_0 = {
	finished = Lower,
	steps = {
		OptionStep({ title = L["Window Placement"], optKey = "winPlace",
		  text = function()
			return L["%s docks beside the Auction House; %s stays where dragged."]:format(Pop(L["Snap"]), Pop(L["Floating"]))
		  end,
		  key = function() return L["%s puts it back at its default spot."]:format(Pop(L["Reset"])) end,
		  when = OwnWindow }),
		OptionStep({ title = L["Price Basis"], optKey = "priceBasis",
		  text = function()
			return L["%s, %s or %s: what every cost and sale is priced at."]:format(Pop(L["Median"]), Pop(L["Lowest Posting"]), Pop(L["7-Day Average"]))
		  end,
		  key = function() return L["%s, under %s: the days a price needs."]:format(Pop(L["Price Days"]), Pop(L["Profit Floors"])) end,
		  when = function() return Get("useAH") ~= false end }),
		OptionStep({ title = L["Draw on Maps"], optKey = "mapDraw",
		  text = L["Off: hides every loop, pin and button on the world map and minimap."],
		  key = L["Below it: one switch per loop, pin and button."] }),
	},
}
ns.WhatsNewTour53 = TOUR_5_3_0   -- (for the tests)

-- ---- What's New in 5.4.0: the Blacklist options (Ignore.lua) ------------------------------------
local TOUR_5_4_0 = {
	finished = Lower,
	steps = {
		OptionStep({ title = L["Ignore Camping Crafts"], optKey = "ignoreCamping",
		  text = L["Leaves camping items and camp station recipes out of suggestions."],
		  key = function() return L["Below it: %s, zones and materials never suggested."]:format(Pop(L["Farming Blacklist"])) end }),
	},
}
ns.WhatsNewTour54 = TOUR_5_4_0   -- (for the tests)

-- ---- What's New in 5.7.0: the routes redesign (2026-12-16) ---------------------------------------
-- Each card lights the row it tells of, found by its words on the page under the tabs (Guide.FindText),
-- so a card whose row isn't drawn (no Craft From Bags list, no Cooking route with Fishing, nothing that
-- can't be gathered, no limited vendor, nothing unlearned queued) is left out by the engine. A row
-- below the page's view lights its tab and the page.

-- The frame holding a visible text that matches pattern under root (Guide.FindText's walk, for words
-- with a number in them: "Vendor Has 5"), or nil.
local function FindLike(root, pattern)
	if type(root) ~= "table" or not (root.IsVisible and root:IsVisible()) then return nil end
	local seen, budget = {}, 3000
	local function walk(f)
		budget = budget - 1
		if budget < 0 or seen[f] then return nil end
		seen[f] = true
		for _, r in ipairs({ f:GetRegions() }) do
			if r.GetText and r.IsVisible and r:IsVisible() then
				local ok, t = pcall(r.GetText, r)
				if ok and type(t) == "string" and t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find(pattern) then return f end
			end
		end
		for _, c in ipairs({ f:GetChildren() }) do
			if c.IsVisible and c:IsVisible() then
				local got = walk(c)
				if got then return got end
			end
		end
		return nil
	end
	return walk(root)
end

-- A format string ("Vendor Has %d") as a pattern for the start of its text ("^Vendor Has %d+").
local function Starts(fmt)
	local pat = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%d", "%%d+")
	return "^" .. pat
end

-- A tab's button with the row find(body) returns, the page when the row is below its view; nil
-- without the row.
local function RowOn(tabKey, find)
	return function()
		local p = Parts()
		local row = p.body and find(p.body)
		if not row then return nil end
		if not Inside(row, p.body) then row = p.body end
		local tab = p.tabOf and p.tabOf[tabKey]
		if tab then return { tab, row } end
		return row
	end
end
local function Words(text) return function(body) return Guide.FindText(body, text) end end
-- (A vendor's stock as the route says it, for an example: "Vendor Has 5".)
local function Five(fmt) return Pop(fmt:format(5)) end

-- The same words anywhere in a text (a step's line joins its notes with " · "): "Make %d More".
local function Within(fmt) return Starts(fmt):sub(2) end

local TOUR_5_7_0 = WithSample({
	start = function() if OwnWindow() then ns.Window.ShowForTour() end end,
	finished = Lower,
	steps = {
		-- The Recipes tab's To Learn switch (was the Missing tab): WindowList.lua's W.learn.
		{ title = L["To Learn"],
		  text = L["The switch beside the search box lists recipes not known yet, with their sources. It replaces the Missing tab."],
		  key = L["Press it again for the known recipes."],
		  when = OwnWindow,
		  open = function() Raise("recipes") end,
		  target = function()
			local p = Parts()
			return p.learn and p.learn:IsVisible() and p.learn or nil
		  end },
		-- Route tab: Craft From Bags (RoutePage.lua's BagRows), only with a list drawn.
		{ title = L["Craft From Bags"],
		  text = L["Known recipes that still give skill points and that owned materials make now, sure ones first."],
		  key = L["Click one to show the recipe."],
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", Words(L["Craft From Bags"])) },
		-- The Cooking route of a character with Fishing: the question, else its switch (RoutePage.lua).
		{ title = L["Fishing Route"],
		  text = function()
			return L["With Fishing, the Cooking route asks %s. Yes plans the fish caught."]:format(Pop(L["Gather all with Fishing?"]))
		  end,
		  key = function() return L["%s under %s changes the answer."]:format(Pop(L["Fishing Route"]), Pop(L["Route Switches"])) end,
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", function(body)
			return Guide.FindText(body, L["Gather all with Fishing?"]) or Guide.FindText(body, L["Fishing Route"])
		  end) },
		-- Gather It Yourself: what the character can't gather (RoutePage.lua's CantGatherAsk).
		{ title = L["Can't Be Gathered"],
		  text = function()
			return L["Materials this character can't gather. %s plans and prices one as bought; %s leaves its step marked."]:format(Pop(L["Buy Instead"]), Pop(L["Keep"]))
		  end,
		  key = L["Each answer is kept per character."],
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", Words(L["Can't Be Gathered"])) },
		-- A limited vendor's stock under a step's material (RoutePage.lua's StockRows).
		{ title = L["Vendor Stock"],
		  text = function()
			return L["A vendor selling a few at a time counts for one visit: %s. The rest comes from the Auction House."]:format(Five(L["Vendor Has %d"]))
		  end,
		  key = function() return L["%s: no one recorded that vendor's stock."]:format(Five(L["Vendor Has %d (Max Qty Unknown)"])) end,
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", function(body) return FindLike(body, Starts(L["Vendor Has %d"])) end) },
		-- Make n More: a step's card row, or the words in its line on the step list (RoutePage.lua).
		{ title = L["Make More"],
		  text = function()
			return L["%s: later steps need more than this step's crafts make, and making them costs less than buying."]:format(Five(L["Make %d More"]))
		  end,
		  key = function() return L["Extra crafts give no skill points; their materials are in %s."]:format(Pop(L["Total Materials"])) end,
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", function(body) return FindLike(body, Within(L["Make %d More"])) end) },
		-- Not Available Now: a gap-fill step's card row, or the words in its line (RoutePage.lua).
		{ title = L["Not Available Now"],
		  text = L["Its recipe can't be had at the moment, but no other recipe gives these skill points."],
		  key = L["The route plans it anyway, marked."],
		  when = HasRoute,
		  open = function() Raise("route") end,
		  target = RowOn("route", function(body) return FindLike(body, Within(L["Not Available Now"])) end) },
		-- The Queue's Unlearned Professions section (Pages.lua's UnlearnedRows).
		{ title = L["Unlearned Professions"],
		  text = L["Queued recipes of a profession no longer known wait here, grayed. Shopping lists leave them out."],
		  key = function() return L["Relearn the profession to bring them back, or press %s."]:format(Pop(L["Clear"])) end,
		  when = OwnWindow,
		  open = function() Raise("queue") end,
		  target = RowOn("queue", Words(L["Unlearned Professions"])) },
		-- The one Gathering page (GatherPage.lua's PartPage), from the professions menu.
		{ title = L["Gathering"],
		  text = L["One page for every gathering profession: each section holds its leveling, its guide, camping items and zones."],
		  -- (No chips with Show Profession Icons off, nor in the Blizzard Layout: no key point.)
		  key = function()
			if Layout() or Get("profChips") == false then return nil end
			return L["A gathering profession's chip opens its section."]
		  end,
		  when = function()
			return OwnWindow() and ns.GatherPage ~= nil and ns.GatherPage.Has ~= nil and ns.GatherPage.Has() == true
		  end,
		  open = function()
			Raise()
			local W = ns.Win
			if W and W.GATHERING and ns.Window.ShowGather then ns.Window.ShowGather(W.GATHERING) end
		  end,
		  close = function()
			if ns.Win and ns.Win.gather and ns.Window and ns.Window.tourRaised then ns.Window.TourRaise() end
		  end,
		  target = function()
			local W, p = ns.Win, Parts()
			if not (W and W.gather ~= nil and W.gather == W.GATHERING and p.body and p.body:IsVisible()) then return nil end
			if p.menu then return { p.menu, p.body } end
			return p.body
		  end },
		-- Options > Route: Plan From Bags, with the owner's words.
		OptionStep({ title = L["Plan From Bags"], optKey = "routeOwned",
		  text = function()
			return L["%s. On: owned materials steer the route, which changes as the bags do."]:format(Pop(L["May Change Routes Erratically - BETA"]))
		  end,
		  key = L["Off by default."] }),
	},
})
ns.WhatsNewTour57 = TOUR_5_7_0   -- (for the tests)

-- Pick a Look (Modules/Styles.lua, looked up at the press) as an entry's offer: the note's main button. The options go
-- first: the note can be opened from there, and Daylight UI's setup window would come up under them.
local PICK_A_LOOK = { label = L["Pick a Look"],
	fn = function(after) Guide.CloseOptions() ns.Styles.Open(after) end,
	when = function() return Get("window") == "recipes" and ns.Styles ~= nil end }

-- Newest first. An entry is keyed by the release it ships in (CHANGELOG.md's heading), and its
-- lines are in all six language files. A player updating sees every entry above the one they
-- read last (Guide.News), so 3.0.0's is what says why the window is suddenly small.
local NEWS = {
	-- (Lines are functions: their keywords in the accent of the moment, Guide.lua's Bullets.)
	-- (The newest: its key is the release's number, CHANGELOG.md's heading, written nowhere else in this
	-- file. No tour: it is about the tours. Modules/TourSample.lua; the title bar: WindowMenu.lua.)
	{ version = "5.10.0", lines = {
		function() return L["%s: shows a marked sample profession, vendor and enchanting run. No profession needed."]:format(Pop(L["Retake Tour"])) end,
		function() return L["%s: now the last icon on the title bar, after %s."]:format(Pop(L["Camping"]), Pop(L["Gathering"])) end,
	} },
	-- (5.9.0. The start look: Core.lua's ns.Get. Alts and their lists: UI/AltLines.lua, UI/WorkListPage.lua. No tour: the
	-- alts' part needs an alt and a route, and shows where it is used. Its own offer: a player from 5.8.x doesn't see
	-- 5.8.0's entry, and the look may just have changed for them.)
	{ version = "5.9.0", offer = PICK_A_LOOK, lines = {
		function() return L["%s: now the look Recipes starts with. A look picked in %s stays."]:format(Pop(L["Card Look"]), Pop(L["Pick a Look"])) end,
		function() return L["%s: the window from before is there too, as %s."]:format(Pop(L["Pick a Look"]), Pop(L["Compact Layout"])) end,
		function() return L["%s on the %s tab: which alt can assist, and through which step, based on skill."]:format(Pop(L["Alts"]), Pop(L["Route"])) end,
		function() return L["%s: what an alt can gather for the route, on that alt's %s page. Each zone says if the alt's level is high enough."]:format(Pop(L["Send Gathering List"]), Pop(L["Gathering"])) end,
		function() return L["%s: what an alt can make for the route, on that alt's %s page."]:format(Pop(L["Send Pre-Craft List"]), Pop(L["Professions"])) end,
		function() return L["%s, under %s: the route counts what alts can gather or make. Off by default."]:format(Pop(L["Plan With Alts"]), Pop(L["Gather It Yourself"])) end,
		function() return L["%s tab: what an alt is still getting or making is left out of what to buy."]:format(Pop(L["Queue"])) end,
		function() return L["%s: for items the list didn't count. Mail from the alt counts by itself when taken."]:format(Pop(L["Mark as Received"])) end,
		function() return L["%s at the character bank: withdraws needed crafting materials and deposits unneeded ones. Checks space first."]:format(Pop(L["Stage Materials"])) end,
	} },
	-- (5.8.0. No tour: what it adds shows where it is used, and Pick a Look has a sample of every look.)
	{ version = "5.8.0", offer = PICK_A_LOOK, lines = {
		function() return L["%s: a sample of each look, picked with a click."]:format(Pop(L["Pick a Look"])) end,
		function() return L["%s: the window's pages as cards, %s or %s."]:format(Pop(L["Card Look"]), Pop(L["Standard"]), Pop(L["Bold"])) end,
		function() return L["%s: closes when combat starts and can't be opened until it ends."]:format(Pop(L["Recipes Window"])) end,
		function() return L["%s on the %s tab: what the queue needs in a small window, under %s, %s and %s."]:format(Pop(L["Pop Out List"]), Pop(L["Queue"]), Pop(L["Farm"]), Pop(L["Vendor"]), Pop(L["AH"])) end,
		function() return L["%s tab: what each material still to buy costs, with the total below."]:format(Pop(L["Queue"])) end,
		function() return L["%s and %s: where to get what is still to buy."]:format(Pop(L["Buy From Vendor"]), Pop(L["Buy On AH"])) end,
		function() return L["%s: on every cost with an Auction House price in it, even after %s."]:format(Pop(L["Estimate"]), Pop(L["Check Prices"])) end,
		function() return L["%s on the %s tab: %s or %s, for a pattern paid in items."]:format(Pop(L["Multiple Sellers"]), Pop(L["Route"]), Pop(L["Cheapest"]), Five(L["Nearest (%d More)"])) end,
		function() return L["%s: clicks on a pin now reach the map under it."]:format(Pop(L["Map"])) end,
	} },
	-- (5.7.0: the routes redesign of 2026-12-16; its key is the release's number, CHANGELOG.md's heading.)
	{ version = "5.7.0", tour = TOUR_5_7_0, lines = {
		function() return L["%s: known recipes that owned materials make now, for skill points."]:format(Pop(L["Craft From Bags"])) end,
		function() return L["%s (BETA, off by default): owned materials steer the route."]:format(Pop(L["Plan From Bags"])) end,
		function() return L["%s: with Fishing known, the Cooking route asks %s."]:format(Pop(L["Fishing Route"]), Pop(L["Gather all with Fishing?"])) end,
		function() return L["%s: %s or %s for each material the character can't gather."]:format(Pop(L["Can't Be Gathered"]), Pop(L["Buy Instead"]), Pop(L["Keep"])) end,
		function() return L["%s: a limited vendor counts for one visit's stock; the rest at the Auction House."]:format(Five(L["Vendor Has %d"])) end,
		function() return L["%s: made, not bought, where later steps need more and making costs less."]:format(Five(L["Make %d More"])) end,
		function() return L["%s: a step whose recipe can't be had now, kept because nothing else gives its points."]:format(Pop(L["Not Available Now"])) end,
		function() return L["%s: a switch beside the search box, in place of the Missing tab."]:format(Pop(L["To Learn"])) end,
		function() return L["%s: one page; each profession's section holds its leveling and guide."]:format(Pop(L["Gathering"])) end,
		function() return L["%s on the %s tab: entries of professions no longer known."]:format(Pop(L["Unlearned Professions"]), Pop(L["Queue"])) end,
		function() return L["%s: herb and ore pins only where the skill can gather them."]:format(Pop(L["Map"])) end,
	} },
	{ version = "5.6.0", lines = {
		function() return L["%s: material totals read like a receipt; %s is the bottom line."]:format(Pop(L["Route"]), Pop(L["Total Purchase Cost"])) end,
		function() return L["%s: owned ones listed by where they came from: %s, %s or %s."]:format(Pop(L["Materials"]), Pop(L["Gathered (Saves)"]), Pop(L["Bought Earlier"]), Pop(L["Owned, Origin Unknown"])) end,
		function() return L["%s under the profession window while something is queued, with %s."]:format(Pop(L["Queue"]), Pop(L["Craft Next"])) end,
		function() return L["%s: stays folded while it would cover the Auction House."]:format(Pop(L["Docked Pane"])) end,
		function() return L["%s tooltip: each herb and ore in the zone, with its spawn points."]:format(Pop(L["Gathering Loop"])) end,
	} },
	{ version = "5.5.0", lines = {
		function() return L["%s: each recipe and queued entry keeps its own amount."]:format(Pop(L["Queue"])) end,
		function() return L["%s menu on the %s tab: one profession's entries at a time."]:format(Pop(L["Profession"]), Pop(L["Queue"])) end,
		function() return L["%s: the whole route is priced together; a guaranteed skill point wins at about the same cost."]:format(Pop(L["Route"])) end,
		function() return L["%s: what a guaranteed skill point costs, and Auction House patterns that make it cheaper."]:format(Pop(L["Route"])) end,
	} },
	{ version = "5.4.0", tour = TOUR_5_4_0, lines = {
		function() return L["%s, in the options: no camping items or camp station recipes in suggestions."]:format(Pop(L["Ignore Camping Crafts"])) end,
		function() return L["%s: zones and materials never suggested. Shift-click one on a gathering page."]:format(Pop(L["Farming Blacklist"])) end,
	} },
	{ version = "5.3.0", tour = TOUR_5_3_0, lines = {
		function() return L["%s: %s beside the Auction House, or %s where dragged."]:format(Pop(L["Window Placement"]), Pop(L["Snap"]), Pop(L["Floating"])) end,
		function() return L["%s: a drag ends when the button is let go anywhere."]:format(Pop(L["Recipes Window"])) end,
		function() return L["%s page: every profession in the game's order, its spells, %s and a %s picker."]:format(Pop(L["Professions"]), Pop(L["Unlearn"]), Pop(L["Character"])) end,
		function() return L["%s pages: a folding section per profession, materials by category, chances in tooltips."]:format(Pop(L["Gathering"])) end,
		function() return L["%s and %s open their recipes from the side tab, the title bar and the Professions page."]:format(Pop(L["Cooking"]), Pop(L["First Aid"])) end,
		function() return L["%s at the top of the recipe list; categories in the game's order."]:format(Pop(L["Favorites"])) end,
		function() return L["%s: %s, %s or %s, for every cost and sale."]:format(Pop(L["Price Basis"]), Pop(L["Median"]), Pop(L["Lowest Posting"]), Pop(L["7-Day Average"])) end,
		function() return L["%s: every tool and rod a step needs, bought or made before it."]:format(Pop(L["Route"])) end,
		function() return L["%s: one switch for everything on maps; loops follow the ground."]:format(Pop(L["Map"])) end,
	} },
	{ version = "5.2.0", lines = {
		L["Cooking and First Aid open by their spell, never Fishing."],
		function() return L["%s: known recipes still giving skill when no step is left, and a stand-in for a pattern not learned."]:format(Pop(L["Route"])) end,
		function() return L["%s: side crafts and extra points from loot in your bags, with %s."]:format(Pop(L["Route"]), Pop(L["Gather It Yourself"])) end,
		function() return L["%s: what a far trainer's town also has, and the gold to bring."]:format(Pop(L["While There"])) end,
		function() return L["%s: gear that disenchants into dust Enchanting needs leads the Disenchant page."]:format(Pop(L["Plan for Enchanting"])) end,
		function() return L["Specializations: a %s of what each unlocks."]:format(Pop(L["Recipe List"])) end,
		function() return L["%s: farm loop, minimap pin, pattern vendors, grind spots."]:format(Pop(L["Gathering"])) end,
		function() return L["%s: switches on the page, restock times, patterns from bank or mail."]:format(Pop(L["Route"])) end,
	} },
	{ version = "5.1.0", tour = TOUR_5_1_0, lines = {
		function() return L["%s is part of Glowey's Recipes now: routes, specializations, gathering."]:format(Pop("Professionally Lost")) end,
		function() return L["%s tab: the cheapest steps to the next skill cap, trainers on the way."]:format(Pop(L["Route"])) end,
		L["Route costs use prices up to 3 days old; older ones are listed, never added."],
		function() return L["Profit shows only above the %s, in the options."]:format(Pop(L["Profit Floors"])) end,
		function() return L["%s is now %s (Key Bindings > AddOns)."]:format(Pop(L["Enchant Again"]), Pop(L["Enchant Next"])) end,
		function() return L["%s opens the Route tab."]:format(Pop("/proflost")) end,
	} },
	{ version = "5.0.0", tour = TOUR_5_0_0, lines = {
		function() return L["The crafting %s is removed: its tabs, route and options. Gathering pages keep theirs."]:format(Pop(L["Leveling Guide"])) end,
		function() return L["%s tab: the Auction House prices line and %s."]:format(Pop(L["Queue"]), Pop(L["Scan Auction House Prices"])) end,
		function() return L["%s casts the enchant picked in the window."]:format(Pop(L["Enchant Next"])) end,
		L["Title bar: profession icons. An alt's page shows its icon too."],
		L["Strips list the queue's materials; each row says what it covers."],
		L["Money says its scale: per craft, in all, per skill point."],
		L["Trainers: the skill and fee each one asks, read at its window."],
		L["Tours: each step's key point in its own band."],
	} },
	{ version = "3.2.0", lines = {
		function() return L["Prices from your Auction House addon: Auctionator, TradeSkillMaster, AuctionMaster, AHDB, Auctioneer, ForeverForge Auction or Oribos Exchange. A window asks once whose to use; change it in %s."]:format(ns.SettingsPath(L["Prices"])) end,
	} },
	{ version = "3.1.0", lines = {
		L["Works without Daylight UI: settings are in Glowey's settings (/glowey); the Blizzard Style look uses the game's own frames, tabs, bars and scroll bars. With Daylight UI it follows its language, look and scale."],
		L["Blizzard Layout (options, off by default): laid out like the game's profession window, professions as tabs on the left, Alts, Cooldowns and Tracking as their own pages."],
		L["Chance of Skill Up shows in its own color, Also Known By lists only alts, Camping folds per profession, and Link to Chat posts to a channel or whispers."],
	} },
	{ version = "3.0.2", lines = {
		L["Professions are chips on the title bar: one press switches, no menu first. Right-click a chip to link or unlearn it; the three dots hold alts, Cooldowns and Tracking. Menus and lists are solid, whatever the Window Opacity."],
	} },
	{ version = "3.0.0", lines = {
		L["A compact window: one column at the screen's left. Details slides out (Y on a controller), Roll Up folds it to one bar naming the next craft, and professions sit on the title bar, with alts, Cooldowns and Tracking behind its three dots."],
		L["Vendors, trainers and the Auction House: the panels are now a thin strip under the window, only when there's something for you. List shows the items; press one to buy or learn it; Buy All Needed asks first."],
		L["The strips keep all the Buy List gained in 2.6 to 2.8: profession tags, Shift-click Remove, and Check Prices at the Auction House."],
		function() return L["Tours no longer start on their own. Retake Tour, Shop Strip Tour and Enchanting Runs Tour are in %s."]:format(ns.SettingsPath(L["Help"])) end,
	} },
	{ version = "2.5.0", lines = {
		L["Enchanting in the Docked Pane: the item slot, Auto-Replace and enchant runs beside Daylight UI's or DaylightMogul's profession window, as in the Recipes window."],
	} },
	{ version = "2.4.0", lines = {
		L["Cooldowns: recipes with a cooldown (transmutes, Mooncloth and more) above Tracking, with time left. Click one to open it."],
		L["Controller support: the whole window, shopping panels and tours."],
	} },
	{ version = "2.3.0", lines = {
		L["Tracking: Find Minerals and Find Herbs under the professions on the left. Click one to toggle it."],
	} },
	{ version = "2.2.0", lines = {
		L["Shift-click a profession's icon (or the profession on the left) to link it to chat."],
		L["Recipes marked at vendors, and \"Can Learn\" in recipe tooltips with the characters who can use them."],
		L["Says when a newer version is out (once a session; off under Updates)."],
		L["Revert in the options restores the previous profession window."],
	} },
}

Guide.Setup({
	name = "Glowey's Recipes",
	db = function() return _G.DaylightRecipesDB end,
	existing = function()
		local db = _G.DaylightRecipesDB
		if type(db) ~= "table" then return false end
		for k in pairs(db) do
			if k ~= "guide" and k ~= "updateCheck" and k ~= "windowAsked" then return true end
		end
		return false
	end,
	intro = L["A profession window with costs, skill-up chances, a crafting queue and missing recipes. Open a profession, or type /recipes."],
	takes = function()
		local list = {
			string.format(L["Profession window: Glowey's Recipes' own opens in place of %s. The swap button beside its X opens the game's any time."], (Theirs())),
			L["Vendors, trainers and the Auction House: a thin strip under their window with what to buy or learn, only when there's something for you."],
			L["Recipe tooltips: who knows the recipe and who can still learn it."],
		}
		if DaylightHasCraft() and not Loaded("DaylightMogul") then
			list[#list + 1] = L["Daylight UI's profession window is off while Glowey's Recipes' window is in use."]
		end
		return list
	end,
	tour = "window",
	-- (Pick a Look before the tour, so the tour runs in the look picked. Modules/Styles.lua; without it, the tour at once.)
	first = function(after)
		if not (ns.Styles and ns.Styles.Open) then return false end
		Guide.CloseOptions()
		ns.Styles.Open(after)
		return true
	end,
	-- Tours are never started for the player: the first time a place shows, a toast names the Help
	-- card, which starts each of them.
	-- (A function: the way there is asked as the toast is drawn, ns.SettingsPath.)
	help = function() return ns.SettingsPath(L["Help"]) end,
	offerTour = function(id)
		if id == "shop" or id == "enchant" then return id end
		-- (The Route tab, the first time it opens: Window.SetTab offers "tab-route".)
		if id == "tab-route" or id == "route" then return "route" end
		return "window"
	end,
	moreTours = {
		{ id = "shop", label = L["Shop Strip Tour"],
		  desc = L["The strip under vendors, trainers and the Auction House."] },
		{ id = "enchant", label = L["Enchanting Runs Tour"],
		  desc = L["A run of enchants, one click at a time."] },
		{ id = "route", label = L["Route Tour"],
		  desc = L["The Route tab: steps, costs and settings."] },
	},
	accept = function()
		if Get("window") == "recipes" then
			if ns.Swap then ns.Swap.Picked("recipes") end
		else
			pcall(DUI.Set, DUI, ADDON, "window", "recipes")
		end
	end,
	-- (Someone who already uses another window keeps exactly that one. again: the choice as it stands by then.)
	decline = { label = L["Keep Current Window"], fn = function() if Get("window") == "recipes" then GiveBack() end end,
		again = function() pcall(DUI.Set, DUI, ADDON, "window", Get("window")) end },
	news = NEWS,
	-- (2026-11-16: everyone gets the welcome and the tours once more with this release.)
	reset = "2026-11-16",
	revert = {
		label = L["Profession Window"],
		text = function() local _, _, label = Theirs() return label end,
		desc = L["Restores the previous profession window. Glowey's Recipes' window returns via Profession Window above."],
		available = function() return Get("window") == "recipes" end,
		fn = GiveBack,
	},
})

local function Settings()
	return string.format(L["Settings: %s."], Pop(ns.SettingsPath()))
end

-- A tab opened for its step, lit with the page under it.
local function OnTab(key)
	return function() if ns.Window and ns.Window.SetTab then ns.Window.SetTab(key) end end
end
-- (Another tab on show, as a profession the data has no recipes for has only Recipes: nothing lit, never the wrong page.)
local function TabPage(key)
	return function()
		local p = Parts()
		if p.tab ~= key then return nil end
		local b = p.tabOf and p.tabOf[key]
		if b and p.body then return { b, p.body } end
		return p.body
	end
end

-- Every step that has something to do or remember puts that one thing in `key` (Guide.lua draws it
-- as a "key point" band under the text, in the warning color), and the text doesn't say it again.
Guide.AddTour("window", WithSample({
	-- (Whichever profession window is in use: with another one, Recipes' own shows for the tour alone, Window.ShowForTour.)
	start = function() if ns.Window then ns.Window.ShowForTour() end end,
	-- (The window goes back to the tab and the rolled-up state it was left in: Window.TourDone.)
	finished = function()
		if ns.Window and ns.Window.TourDone then ns.Window.TourDone() end
	end,
	steps = {
		-- (The window's parts are Window.TourParts(), as its own comment in Window.lua lists them: `menu`
		-- is the title bar's row of profession chips, which with its "more" chip took the old
		-- sidebar's place (on an alt's page or someone's recipes: the name there); `summary`
		-- the picked recipe's line above the craft bar; `details` and `roll` the header's two buttons.
		-- The window is always unrolled for a tour: Window.ShowForTour.)
		{ title = L["Recipes Window"],
		  text = L["Glowey's Recipes' own window, shown for this tour only: another profession window is in use."],
		  key = function() return L["To use it, set %s to %s in the options."]:format(Pop(L["Profession Window"]), Pop(L["Recipes Window"])) end,
		  when = function() return Get("window") ~= "recipes" end,
		  part = function() return Parts().win end },
		{ title = L["Professions"],
		  text = function()
			if Layout() then
				return Told(string.format(L["Professions are tabs down the left: the %s page on top, then each profession, Camping last. The lit one is open. Right-click a profession's tab (Y on a controller): %s, %s."],
					Pop(L["Professions"]), Pop(L["Link to Chat"]), Pop(L["Unlearn"])))
			end
			-- (Show Profession Icons off: the name in their place, Window.lua's PaintHead.)
			if Get("profChips") == false then
				return Told(string.format(L["The title bar names the open profession and its skill. The name opens the %s page: every profession, alts, cooldowns, spells. %s in the options puts icons there instead."], Pop(L["Professions"]), Pop(L["Show Profession Icons"])))
			end
			return Told(string.format(L["Professions are icons on the title bar, Camping last; point at one for its name. The lit one is open and shows its skill. Right-click (Y on a controller): %s, %s. The last icon opens the %s page: alts, cooldowns, spells. %s in the options hides alts there."], Pop(L["Link to Chat"]), Pop(L["Unlearn"]), Pop(L["Professions"]), Pop(L["Show Alts' Professions"])))
		  end,
		  key = function()
			if Layout() then return L["Press a profession's tab to open it."] end
			if Get("profChips") == false then return L["Press the name to switch professions."] end
			return L["Press a profession's icon to open it."]
		  end,
		  part = function()
			local p = Parts()
			return p.menu or p.side
		  end },
		-- Recipes
		{ title = L["Recipes"],
		  text = function()
			if Layout() then
				return string.format(L["Known recipes by category. The arrow before a name shows how surely it gives a point; the number after, how many you can make. %s narrows to makeable or point-giving. Shift-click links."], Pop(L["Filter"]))
			end
			-- (Card Look: no line above the craft bar; the next card tells what the right column has.)
			if CardLook() then
				return string.format(L["%s at the top of the recipe list; categories in the game's order."], Pop(L["Favorites"])) .. "\n" .. L["Shift-click: Link to Chat"]
			end
			return L["Known recipes by category. Pick one: skill-up chance, cost per craft and sale value show above the craft bar. Shift-click links it."]
		  end,
		  key = L["Marked: the cheapest recipe to skill up with now."],
		  enter = OnTab("recipes"),
		  part = function()
			local p = Parts()
			-- (Not the tab: the row of tabs is wider than the list, and the light's edge would cut through one.)
			return { p.search, p.list }
		  end },
		{ title = L["Crafting"],
		  text = function()
			-- (The Blizzard Layout: the same button is Create All, WindowList.lua's cb.max and WindowLayout.lua's Lay.FitBar.)
			if Layout() then
				return L["Create All (Enchant All for enchants) makes all you can at once; Shift-click only fills in the count. Queue queues it instead. Queue materials show on the strips at vendors and the Auction House."]
			end
			return string.format(L["%s fills in all you can make; Queue queues it instead. Queue materials show on the strips at vendors and the Auction House."], Pop(L["Max"]))
		  end,
		  key = L["Set how many, then press Create (X on a controller)."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().craft end },
		-- (The Blizzard Layout and Card Look: the recipe is always on the right. The Blizzard Layout: the rank bar's
		-- link button.)
		{ title = L["The Recipe"],
		  text = string.format(L["The picked recipe, on the right: materials with what you hold, cost per craft, %s in its own color, sale price, and which alts know it."], Pop(L["Chance of Skill Up"])),
		  key = L["Red means a point is unlikely; green means it's sure."],
		  enter = OnTab("recipes"), when = function() return Layout() or CardLook() end,
		  part = function() return Parts().detail end },
		{ title = L["Link to Chat"],
		  text = string.format(L["With the chat box open, the link goes there; else it asks where to post (Guild, Party, Raid, a channel) or %s someone."], Pop(L["Whisper..."])),
		  key = L["Press the button after the skill bar to link the profession."],
		  enter = OnTab("recipes"), when = function() return Layout() and Parts().link ~= nil end,
		  part = function() return Parts().link end },
		{ title = L["Details"],
		  when = function() return not (Layout() or CardLook()) end,
		  text = string.format(L["The picked recipe's chance, cost per craft and sale value sit in one line above the craft bar; %s opens its full page beside the list. Open or closed is kept per tab."], Pop(L["Details"])),
		  key = L["Press the line above the craft bar (Y on a controller) for the full page."],
		  enter = OnTab("recipes"),
		  part = function()
			local p = Parts()
			return { p.summary, p.details }
		  end },
		-- (The window is shown unrolled for a tour, so the step lights the button; what the rolled-up
		-- bar says is told in words.)
		{ title = L["Roll Up"],
		  text = string.format(L["Folds the window to its header and one bar while you craft. The bar names what it makes: the next queued craft, with %s, else the picked recipe."], Pop(L["Craft Next"])),
		  key = L["Press Roll Up again to unroll."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().roll end },
		-- Queue
		{ title = L["Queue"],
		  text = L["What you plan to craft, on this character. Profession picks whose entries show. The materials of the whole queue are listed on the strips at vendors and the Auction House."],
		  key = L["Make the next one here or from the rolled-up window."],
		  enter = OnTab("queue"), part = TabPage("queue") },
		-- To Learn (the Recipes tab's view since 2026-12-16; was the Missing tab): its switch lit.
		{ title = L["To Learn"],
		  text = L["Every recipe you don't know, with its source: trainers, vendors, drops, quests. With TomTom, the pin is a TomTom waypoint. The search box narrows the list."],
		  key = L["Click a place to pin it on the map."],
		  enter = OnTab("missing"), part = function()
			local p = Parts()
			if p.tab ~= "missing" then return nil end
			if p.learn and p.body then return { p.learn, p.body } end
			return p.body
		  end,
		  -- (Only with the view there: Show Missing Tab, WindowState.MissingOn.)
		  when = function() return not ns.MissingOn or ns.MissingOn() end },

		-- (Camping's page, opened for its step: with its entry in the professions, WindowMenu.lua's ReadEntries.)
		{ title = L["Camping"],
		  text = L["Camping items of your professions; the rest under Other Professions. Click a profession's name to fold its items."],
		  key = L["Click an item for its materials, how to learn it and how to make it."],
		  when = function()
			return ns.Win ~= nil and ns.Win.CAMP ~= nil and ns.Window ~= nil and ns.Window.ShowGather ~= nil
				and ns.Camp ~= nil and ns.Camping ~= nil and #ns.Camping > 0
		  end,
		  enter = function() ns.Window.ShowGather(ns.Win.CAMP) end,
		  leave = function()
			if ns.Win.gather and ns.Window.tourRaised then ns.Window.TourRaise() end
		  end,
		  part = function()
			local p = Parts()
			if ns.Win.gather ~= ns.Win.CAMP then return nil end
			return { p.menu, p.body }
		  end },
		{ title = L["The Swap Button"],
		  text = L["Opens the game's profession window instead."],
		  key = L["On the game's window, the same button comes back here."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().swap end },
		-- Only where it applies: the Docked Pane in use beside a Daylight UI window that shows cost and
		-- profit itself (Pane.ProfitCould).
		{ title = L["Cost and Profit"],
		  text = L["Beside Daylight UI's profession window, the Docked Pane leaves materials total and Auction House profit to that window, which shows them."],
		  key = L["Change it with Leave Cost and Profit to Daylight UI in the options."],
		  when = function()
			return Get("window") ~= "recipes" and ns.Pane ~= nil and ns.Pane.ProfitCould ~= nil and ns.Pane.ProfitCould() == true
		  end },
		-- (The option to lay the window out like the game's, told while it's off. In Card Look and New Layout too: turning
		-- it on turns those off, Core.lua's BlizzardSet.)
		{ title = L["Blizzard Layout"],
		  text = string.format(L["%s in the options lays this window out like the game's: professions as tabs on the left, the recipe always on the right, its pages as tabs under it."], Pop(L["Blizzard Layout"])),
		  key = L["Turn on Blizzard Layout in the options to try it."],
		  when = function()
			return Get("window") == "recipes" and Get("blizzardLayout") ~= true
		  end },
		{ title = L["Settings"], text = Settings, key = L["Retake Tour on the Help card replays this tour."] },
	},
}))

-- The Route tab (RoutePage.lua; offered the first time it opens, Window.SetTab's "tab-route"). Each
-- card lights its part of the page (Window.TourParts' route parts), else the card stands alone.
-- With the Docked Pane in use and out beside the profession window, its own Route tab is the one shown and lit; with
-- another window in use and no pane there, Recipes' own shows for the tour (Window.ShowForTour).
local function AnyRoute() return ns.Window ~= nil and ns.ExtraTabs ~= nil and ns.ExtraTabs.route ~= nil end
local routeInPane = false
local function RouteTourPart(name)
	return function()
		if routeInPane then return ns.Pane.Root() end
		if not AnyRoute() then return nil end
		return RoutePart(name)()
	end
end
local function OnRoute()
	if not routeInPane then OnTab("route")() end
end
Guide.AddTour("route", WithSample({
	start = function()
		local P = ns.Pane
		routeInPane = Get("window") ~= "recipes" and ns.RoutePage ~= nil and P ~= nil and P.TourShow ~= nil and P.TourShow("route") == true
		if not routeInPane and AnyRoute() then ns.Window.ShowForTour() end
	end,
	finished = function()
		if routeInPane then
			routeInPane = false
			ns.Pane.TourDone()
			return
		end
		if ns.Window and ns.Window.TourDone then ns.Window.TourDone() end
	end,
	steps = {
		{ title = L["Route"],
		  text = function() return Told(L["The cheapest way from the skill now to the next cap: one step per recipe, trainers and ranks on the way."]) end,
		  key = L["Done steps drop off as the skill rises."],
		  enter = OnRoute, part = RouteTourPart("routeStep") },
		{ title = L["The Steps"],
		  text = L["Each step: the recipe, about how many crafts, and its total cost."],
		  key = L["Amounts say their scale: per craft or total."],
		  enter = OnRoute, part = RouteTourPart("routeSteps") },
		{ title = L["Estimates"],
		  text = L["Any amount with an Auction House price says Estimate. Prices over 3 days old are listed, never added."],
		  key = L["At the Auction House, Check Prices reads today's listings."],
		  enter = OnRoute, part = RouteTourPart("routeTotals") },
		{ title = L["Gather It Yourself"],
		  text = function()
			return string.format(L["Off: routes price every material. On: counts to gather, gold only for what's bought. In the options under %s."], Pop(L["Route"]))
		  end,
		  key = L["Off by default."] },
	},
}))

-- The strips at vendors, trainers and the Auction House (Shop.lua, Strip and StripAndList above):
-- the one on show is lit where it shows what the card says; else Shop.lua's sample, made for that
-- card (Shop.SampleShow), so there is something to see anywhere. With neither the card stands alone
-- (part, not a What's New target: an ordinary tour's step is never left out).
local function Sample(card)
	return function() if ns.Shop and ns.Shop.SampleShow then ns.Shop.SampleShow(card) end end
end
local function OrSample(real)
	return function()
		local S = ns.Shop
		return S and S.SampleParts and S.SampleParts() or real()
	end
end

Guide.AddTour("shop", {
finished = function() if ns.Shop and ns.Shop.SampleHide then ns.Shop.SampleHide() end end,
steps = {
	{ title = L["The Strip"],
	  text = L["When a vendor, trainer or the Auction House has something for your queue or your next rank, a thin strip docks under its window (Auction House: its bottom right corner) with the item count and cost."],
	  key = function()
		if Get("vendorStrip") == false then return L["%s is off in the options: no strip at vendors."]:format(Pop(L["Show Vendor Strip"])) end
		return L["No strip: nothing there to buy or learn."]
	  end,
	  enter = Sample("strip"), part = OrSample(Strip) },
	{ title = L["Buying and Learning"],
	  text = string.format(L["At a vendor, %s buys everything listed there; short of gold, it reads %s and buys what you can afford. At a trainer, %s learns your next rank."], Pop(L["Buy All Needed"]), Pop(L["Buy What I Can Afford"]), Pop(L["Learn All Recommended"])),
	  key = L["Buy All Needed asks once, with the total, before spending."],
	  enter = Sample("buying"), part = OrSample(Strip) },
	{ title = L["The List"],
	  text = string.format(L["%s opens the list at the strip's right end. At the Auction House, pressing a row searches for it: the row reads %s under the mouse (A on a controller)."], Pop(L["List"]), Pop(L["Search"])),
	  key = L["Press a row to buy or learn exactly what you need, at once."],
	  enter = Sample("list"), part = OrSample(StripAndList) },
	{ title = L["Profession Tags"],
	  text = string.format(L["With several professions on the list, tags at its top (%s first) narrow it to one."], Pop(L["All"])),
	  key = L["Press a tag to show only that profession's items."],
	  enter = Sample("tags"), part = OrSample(StripAndList) },
	{ title = L["The Cheapest Place"],
	  text = string.format(L["A vendor leaves out what the Auction House sells cheaper, and the reverse. The last line counts what was left out; %s brings it back for that visit."], Pop(L["Show"])),
	  key = L["Each place lists only what's cheapest there."],
	  enter = Sample("cheapest"), part = OrSample(StripAndList) },
	{ title = L["Remove"],
	  text = string.format(L["The row reads %s while Shift is held. The list's last line puts removed items back."], Pop(L["Remove"])),
	  key = L["Shift-click a row (Menu-left on a controller) to remove it."],
	  enter = Sample("remove"), part = OrSample(StripAndList) },
	{ title = L["Check Prices"],
	  text = string.format(L["At the Auction House, %s reads how many sell at each price. \"From the Lowest Price\" marks a row not checked yet; \"No More for Sale\" means fewer than you need."], Pop(L["Check Prices"])),
	  key = L["Press Check Prices before buying, so each row shows today's price."],
	  enter = Sample("prices"), part = OrSample(Strip) },
	{ title = L["Purchases"],
	  text = L["Vendor and Auction House alike: Auction House purchases count before they reach the mailbox."],
	  key = L["What you buy comes off the lists at once."],
	  enter = Sample("bought"), part = OrSample(StripAndList) },
} })

-- A run of the player's own under way, on screen: the docked pane's enchant section while the pane is
-- in use, else the window's craft bar. (Only a run has Next and Done to show.)
local function RunPart()
	local pane = ns.Pane and ns.Pane.EnchantPart and ns.Pane.EnchantPart()
	return pane or Parts().craft
end
local function RealRun()
	if not (ns.Craft and ns.Craft.Making and ns.Craft.Making()) then return nil end
	local part = RunPart()
	return part and part.IsVisible and part:IsVisible() and part or nil
end

Guide.AddTour("enchant", {
finished = function() if ns.EnchantRow then ns.EnchantRow.SampleHide() end end,
steps = {
	{ title = L["Enchanting Runs"],
	  text = L["The game needs a click per enchant, so a run goes one at a time."],
	  key = L["Press Next for each enchant, Done to stop."],
	  -- (No run under way: EnchantRow.lua's sample of one.)
	  enter = function() if ns.EnchantRow and not RealRun() then ns.EnchantRow.SampleShow() end end,
	  part = function()
		local E, run = ns.EnchantRow, RealRun()
		if run and E then E.SampleHide() end
		return run or E and E.SamplePart() or RunPart()
	  end },
} })
