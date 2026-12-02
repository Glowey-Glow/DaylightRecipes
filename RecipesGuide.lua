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
-- The Blizzard Layout in use now (WindowLayout.lua): some steps say it its own way.
local function Layout()
	local W = ns.Win
	return W ~= nil and W.Lay ~= nil and W.Lay.Active() == true
end
local function Parts() return ns.Window and ns.Window.TourParts and ns.Window.TourParts() or {} end

-- Newest first. An entry is keyed by the release it ships in (CHANGELOG.md's heading), and its
-- lines are in all six language files. A player updating sees every entry above the one they
-- read last (Guide.News), so 3.0.0's is what says why the window is suddenly small.
local NEWS = {
	{ version = "3.2.0", lines = {
		L["Prices from your Auction House addon: Auctionator, TradeSkillMaster, AuctionMaster, AHDB, Auctioneer, ForeverForge Auction or Oribos Exchange. A window asks once whose prices to use; change it in Plugins > Recipes > Prices."],
	} },
	{ version = "3.1.0", lines = {
		L["Works without Daylight UI: its settings are in Glowey's settings (/glowey), and the Blizzard Style look dresses the window in the game's own frames, tabs, bars and scroll bars. With Daylight UI it follows its language, look and scale."],
		L["Blizzard Layout (in the options, off to start): the window laid out like the game's profession window, with your professions as tabs down its left side and Alts, Cooldowns and Tracking as pages of their own. The Leveling Guide shows its step's recipe on the right."],
		L["Chance of Skill Up takes the chance's own color, Also Known By lists only your other characters, Camping folds each profession's items, and Link to Chat can post to a channel or whisper someone."],
	} },
	{ version = "3.0.2", lines = {
		L["Your professions are chips across the title bar: one press opens another, with no menu to open first. A right-click on a chip links or unlearns it, and the three dots at the end have your alts, Cooldowns and Tracking. Menus and lists are solid boxes now, whatever Window Opacity is set to."],
	} },
	{ version = "3.0.0", lines = {
		L["A compact window: one column at the left of the screen. Details slide out from the Details button (Y on a controller), Roll Up folds it to one bar that says what it will make, and your professions are across the title bar, with your alts, Cooldowns and Tracking behind the three dots at its end."],
		L["Vendors, trainers and the Auction House: the panels are now a thin strip under the window, only where there is something for you. List shows the items, a press on one buys or learns it, and Buy All Needed asks first."],
		L["The strips carry everything the Buy List gained in 2.6 to 2.8: Queue List and Guide List, profession tags, Remove with a Shift-click, and Check Prices at the Auction House."],
		L["Tours no longer start by themselves. Retake Tour, Shop Strip Tour and Enchanting Runs Tour are in Plugins > Recipes > Help."],
		L["With Professionally Lost installed, a window asks once which of the two addons does each job. Nothing changes until you press Apply, and Put Everything Back in the options undoes it."],
	} },
	{ version = "2.5.0", lines = {
		L["Enchanting in the Docked Pane: the item slot, Auto-Replace and enchant runs beside Daylight UI's or DaylightMogul's profession window, as in the Recipes window."],
	} },
	{ version = "2.4.0", lines = {
		L["Cooldowns: your recipes with a cooldown (transmutes, Mooncloth and more) above Tracking, with the time left. Click one to open it."],
		L["Controller support: the whole window, the shopping panels and the tours work with a controller."],
	} },
	{ version = "2.3.0", lines = {
		L["Tracking: Find Minerals and Find Herbs under your professions on the left. Click one to turn it on or off."],
	} },
	{ version = "2.2.0", lines = {
		L["Tours: the window, the Leveling Guide, the Missing and Queue tabs, the shopping panels and enchanting runs each explain themselves the first time. Retake Tour in the options shows the window's again."],
		L["Shift-click your profession's icon (or the profession on the left) to link it to chat."],
		L["Recipes marked at vendors, and \"Can Learn\" in recipe tooltips with your characters who could use them."],
		L["Tells you when a newer version is out (once a session; switch it off under Updates)."],
		L["Revert in the options gives you back the profession window you had."],
	} },
	{ version = "2.1.0", lines = {
		L["Leveling Guide: a light runs round the step you're on, and round its recipe in the list."],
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
	intro = L["A profession window with costs, skill-up chances, a Leveling Guide, a crafting queue and the recipes you're missing. Open a profession, or type /recipes."],
	takes = function()
		local list = {
			string.format(L["Your profession window: Glowey's Recipes' own opens in place of %s. The swap button beside its X opens the game's window any time."], (Theirs())),
			L["Vendors, trainers and the Auction House: a thin strip under their window with what to buy or learn, only where there is something for you."],
			L["Recipe tooltips: who knows the recipe and who can still learn it."],
		}
		if DaylightHasCraft() and not Loaded("DaylightMogul") then
			list[#list + 1] = L["Daylight UI's profession window is switched off while Glowey's Recipes' window is in use."]
		end
		-- (Nothing is handed over before the player answers that window: ProfLost.lua.)
		if ns.ProfLost and ns.ProfLost.Loaded() then
			list[#list + 1] = L["Professionally Lost is installed too: a window asks you which of the two does each job."]
		end
		return list
	end,
	tour = "window",
	-- Tours are never started for the player: the first time a place shows, a toast names the Help
	-- card, which starts each of them.
	help = L["Plugins > Recipes > Help"],
	offerTour = function(id)
		if id == "shop" or id == "enchant" or id == "proflost" then return id end
		return "window"
	end,
	moreTours = {
		{ id = "shop", label = L["Shop Strip Tour"],
		  desc = L["What the strip under a vendor, a trainer and the Auction House does."] },
		{ id = "enchant", label = L["Enchanting Runs Tour"],
		  desc = L["How a run of enchants goes, one click at a time."] },
		-- (Only with Professionally Lost installed: ProfLost.lua offers it then.)
		{ id = "proflost", label = L["Professionally Lost Tour"],
		  desc = L["What Glowey's Recipes now does itself, and what stays with Professionally Lost."],
		  when = function() return ns.ProfLost ~= nil and ns.ProfLost.Loaded() == true end },
	},
	accept = function()
		if Get("window") == "recipes" then
			if ns.Swap then ns.Swap.Picked("recipes") end
		else
			pcall(DUI.Set, DUI, ADDON, "window", "recipes")
		end
	end,
	-- (Someone who already uses another window keeps exactly that one.)
	decline = { label = L["Keep My Window"], fn = function() if Get("window") == "recipes" then GiveBack() end end },
	news = NEWS,
	-- (2026-11-16: everyone gets the welcome and the tours once more with this release.)
	reset = "2026-11-16",
	revert = {
		label = L["Profession Window"],
		text = function() local _, _, label = Theirs() return label end,
		desc = L["Puts the profession window you had back in place of Glowey's Recipes' window. Glowey's Recipes' window comes back from the Profession Window choice above."],
		available = function() return Get("window") == "recipes" end,
		fn = GiveBack,
	},
})

-- The Leveling Guide and Materials tabs are not there for a profession whose guide is handed to
-- Professionally Lost (ProfLost.lua): their steps are left out of a run.
local function OwnGuide()
	local P, S = ns.ProfLost, ns.state
	return not (P and S and P.Handed("guide", S.line))
end

local function Settings()
	if ns.standalone then
		return string.format(L["Everything is in Glowey's settings: %s."], Pop("/glowey"))
	end
	return string.format(L["Everything is in Daylight UI's options: %s."], Pop(L["Plugins > Recipes"]))
end

-- A tab opened for its step, lit with the page under it.
local function OnTab(key)
	return function() if ns.Window and ns.Window.SetTab then ns.Window.SetTab(key) end end
end
local function TabPage(key)
	return function()
		local p = Parts()
		local b = p.tabOf and p.tabOf[key]
		if b and p.body then return { b, p.body } end
		return p.body
	end
end

-- Every step that has something to do or remember puts that one thing in `key` (Guide.lua draws it
-- as a "key point" band under the text, in the warning color), and the text doesn't say it again.
Guide.AddTour("window", {
	start = function() if Get("window") == "recipes" and ns.Window then ns.Window.ShowForTour() end end,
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
		{ title = L["Your Professions"],
		  text = function()
			if Layout() then
				return string.format(L["Your professions are tabs down the window's left side, Camping after them, then %s, %s and %s, each a page of its own. The open one is lit. A right-click on a profession's tab (Y on a controller) has %s and %s."],
					Pop(L["Your Alts"]), Pop(L["Cooldowns"]), Pop(L["Tracking"]), Pop(L["Link to Chat"]), Pop(L["Unlearn"]))
			end
			return string.format(L["Your professions are icons across the title bar, Camping after them; point at one for its name. The open one is lit and shows its skill. A right-click on one (Y on a controller) has %s and %s. The three dots at the end have your alts' professions, your cooldowns and tracking. %s in the options hides your alts' professions."], Pop(L["Link to Chat"]), Pop(L["Unlearn"]), Pop(L["Show Your Alts' Professions"]))
		  end,
		  key = function()
			if Layout() then return L["Press a profession's tab to open it."] end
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
				return string.format(L["Every recipe you know, by category; the arrow before a name is how surely it gives a point, and the number after it how many you can make. %s narrows the list to what you can make or what gives points. Shift-click links a recipe."], Pop(L["Filter"]))
			end
			return L["Every recipe you know, sorted by skill-up color. Pick one: its chance to skill up, cost per craft and sale value show in one line above the craft bar. Shift-click links it."]
		  end,
		  key = L["The marked recipe is the cheapest to skill up with now."],
		  enter = OnTab("recipes"),
		  part = function()
			local p = Parts()
			local b = p.tabOf and p.tabOf.recipes
			return { b, p.list }
		  end },
		{ title = L["Crafting"],
		  text = string.format(L["%s fills in all you can make; Queue adds it to your queue instead. What the queue needs shows on the strips at vendors and the Auction House."], Pop(L["Max"])),
		  key = L["Set how many, then press Create (X on a controller)."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().craft end },
		-- (The Blizzard Layout: the recipe is always on the right, and the rank bar's link button.)
		{ title = L["The Recipe"],
		  text = string.format(L["The picked recipe, on the right: its materials with what you hold of each, the cost per craft, %s in the chance's own color, what it sells for, and which of your other characters know it."], Pop(L["Chance of Skill Up"])),
		  key = L["Red means a point is unlikely; green means it's sure."],
		  enter = OnTab("recipes"), when = Layout,
		  part = function() return Parts().detail end },
		{ title = L["Link to Chat"],
		  text = string.format(L["With the chat box open, the link goes into it; else it asks where to post it (Guild, Party, Raid, a channel) or %s someone by name."], Pop(L["Whisper..."])),
		  key = L["Press the button after the skill bar to link your profession."],
		  enter = OnTab("recipes"), when = function() return Layout() and Parts().link ~= nil end,
		  part = function() return Parts().link end },
		{ title = L["Details"],
		  when = function() return not Layout() end,
		  text = string.format(L["The picked recipe's chance, cost per craft and sale value are in one line above the craft bar; %s opens its full page beside the list too. Open or closed is remembered for each tab."], Pop(L["Details"])),
		  key = L["Press the line above the craft bar (Y on a controller) for the full page."],
		  enter = OnTab("recipes"),
		  part = function()
			local p = Parts()
			return { p.summary, p.details }
		  end },
		-- (The window is shown unrolled for a tour, so the step lights the button; what the rolled-up
		-- bar says is told in words.)
		{ title = L["Roll Up"],
		  text = string.format(L["Folds the window to its header and one bar while you craft. Rolled up, the bar says what it will make: the next craft in your queue, with %s, or else the picked recipe."], Pop(L["Craft Next"])),
		  key = L["Press Roll Up again to unroll the window."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().roll end },
		-- Leveling Guide
		{ title = L["Leveling Guide"],
		  text = function()
			local base = string.format(L["The way from your skill to the next goal, step by step, with trainer visits and what to buy. Every step uses a recipe that still gives skill points at that skill (orange or yellow). %s and %s at the top set where it leads and what it aims for: the least gold, or the most back from what you make."], Pop(L["Goal"]), Pop(L["Route Goal"]))
			if Layout() then return base .. " " .. L["Its recipe shows on the right."] end
			return base
		  end,
		  key = L["The lit step is the one you're on: do it first."],
		  enter = OnTab("guide"), part = TabPage("guide"), when = OwnGuide },
		{ title = L["Each Step"],
		  text = string.format(L["%s adds it to your queue instead, and %s picks the recipe in the list. %s lists other recipes that give points right now."], Pop(L["Queue"]), Pop(L["Show Recipe"]), Pop(L["Other Choices"])),
		  key = L["Press Make to craft the step's recipe."],
		  enter = OnTab("guide"), part = TabPage("guide"), when = OwnGuide },
		-- Materials
		{ title = L["Materials"],
		  text = L["Everything the Leveling Guide's route needs, what you already have of it, and what's left to get, with its price."],
		  key = L["Buy what's left from the strips at vendors and the Auction House."],
		  enter = OnTab("materials"), part = TabPage("materials"), when = OwnGuide },
		-- Queue
		{ title = L["Queue"],
		  text = L["What you plan to craft, for this character. Its materials are the Queue List on the strips at vendors and the Auction House."],
		  key = L["Make the next one from here or from the rolled-up window."],
		  enter = OnTab("queue"), part = TabPage("queue") },
		-- Missing
		{ title = L["Missing Recipes"],
		  text = L["Every recipe you don't know yet, with where it comes from: trainers, vendors, drops and quests. With TomTom installed the pin is a TomTom waypoint. The search box above narrows the list."],
		  key = L["Click a place to put a pin on your map."],
		  enter = OnTab("missing"), part = TabPage("missing") },
		-- (Camping's page, told while it shows.)
		{ title = L["Camping"],
		  text = L["Every camping item of your professions, and the others' under Other Professions. Click a profession's name to fold its items away."],
		  key = L["Click an item for what it takes, how to learn it and how to make it."],
		  when = function() return ns.Win ~= nil and ns.Win.gather == ns.Win.CAMP end },
		{ title = L["The Swap Button"],
		  text = L["Opens the game's profession window instead."],
		  key = L["On the game's window, the same button brings this one back."],
		  enter = OnTab("recipes"),
		  part = function() return Parts().swap end },
		-- Only where they apply: Professionally Lost installed; the Docked Pane in use beside a
		-- Daylight UI window that shows cost and profit itself (Pane.ProfitCould).
		{ title = L["Professionally Lost"],
		  text = L["Professionally Lost is installed too. Which of the two addons does each job (the Leveling Guide, buy lists, the trainer strip, the tooltip's guide line, its step) is set by the switches under Professionally Lost in the options."],
		  key = L["Put Everything Back in the options gives every job back to Glowey's Recipes."],
		  when = function() return ns.ProfLost ~= nil and ns.ProfLost.Loaded() == true end },
		{ title = L["Cost and Profit"],
		  text = L["Beside Daylight UI's profession window, the Docked Pane leaves a recipe's materials total and Auction House profit to that window, which shows them itself."],
		  key = L["Change it with Leave Cost and Profit to Daylight UI in the options."],
		  when = function()
			return Get("window") ~= "recipes" and ns.Pane ~= nil and ns.Pane.ProfitCould ~= nil and ns.Pane.ProfitCould() == true
		  end },
		-- (The option to lay the window out like the game's, told while it's off.)
		{ title = L["Blizzard Layout"],
		  text = string.format(L["%s in the options lays this window out like the game's own profession window: your professions as tabs down its left side, the recipe always on the right, its pages as tabs under it."], Pop(L["Blizzard Layout"])),
		  key = L["Turn on Blizzard Layout in the options to try it."],
		  when = function() return Get("window") == "recipes" and Get("blizzardLayout") ~= true end },
		{ title = L["Settings"], text = Settings, key = L["Retake Tour on the Help card shows this tour again."] },
	},
})

-- The strips at vendors, trainers and the Auction House (Shop.lua): the one on show is lit; away
-- from all three the card stands alone.
local function Strip() return ns.Shop and ns.Shop.TourPart and ns.Shop.TourPart() or nil end

-- (A step about the list lights the strip and its list when the list is open, else the strip; with
-- no strip up at all, part() answers nothing and the card stands alone: the same rule for every step.)
local function StripAndList()
	local strip = Strip()
	if strip and strip.list and strip.list:IsShown() then return { strip, strip.list } end
	return strip
end

Guide.AddTour("shop", { steps = {
	{ title = L["The Strip"],
	  text = L["Where a vendor, a trainer or the Auction House has something for your queue or Leveling Guide, a thin strip docks under its window (at the Auction House, under its bottom right corner): how many items there are for you and what they cost."],
	  key = L["No strip means nothing there for you to buy or learn."],
	  part = Strip },
	{ title = L["Buying and Learning"],
	  text = string.format(L["At a vendor, %s buys everything on the list that the vendor sells; short of gold, it reads %s and buys what your gold reaches. At a trainer, %s learns the recipes your Leveling Guide uses."], Pop(L["Buy All Needed"]), Pop(L["Buy What I Can Afford"]), Pop(L["Learn All Recommended"])),
	  key = L["Buy All Needed asks once, with the total, before it spends anything."],
	  part = Strip },
	{ title = L["The List"],
	  text = string.format(L["%s opens the list at the strip's right end. At the Auction House a press searches for the item: the row reads %s under the mouse (A on a controller)."], Pop(L["List"]), Pop(L["Search"])),
	  key = L["A press on a row buys or learns it at once, exactly what you need."],
	  part = StripAndList },
	{ title = L["Two Lists"],
	  text = string.format(L["%s is what your crafting queue needs and %s what your Leveling Guides need, each with its count. When a list covers more than one profession, tags under them (%s first) narrow it to one."], Pop(L["Queue List"]), Pop(L["Guide List"]), Pop(L["All"])),
	  key = L["Press the other list's button to switch lists (Menu-right on a controller)."],
	  part = StripAndList },
	{ title = L["The Cheapest Place"],
	  text = string.format(L["A vendor leaves out what the Auction House sells for less, and the other way round. A line at the end of the list says how many were left out, and %s brings them back for that visit."], Pop(L["Show"])),
	  key = L["Each place lists only what is cheapest there."],
	  part = StripAndList },
	{ title = L["Remove"],
	  text = string.format(L["The row reads %s while Shift is held. The last line of the list puts removed items back."], Pop(L["Remove"])),
	  key = L["Shift-click a row (Menu-left on a controller) to take it off the list."],
	  part = StripAndList },
	{ title = L["Check Prices"],
	  text = string.format(L["At the Auction House, %s reads how many are for sale at each price. A cost that says \"about\" is an estimate from the lowest price, and \"no more for sale\" under a row means there are fewer than you need."], Pop(L["Check Prices"])),
	  key = L["Press Check Prices before you buy, so each row shows its real cost."],
	  part = Strip },
	{ title = L["What You Buy"],
	  text = L["That goes for the vendor and for the Auction House too, where purchases arrive by mail and are counted before you visit a mailbox."],
	  key = L["What you buy comes off the lists at once."],
	  part = StripAndList },
} })

-- With Professionally Lost installed too (offered by a toast from ProfLost.lua, started from the
-- Help card): what Glowey's Recipes does itself now, what stays Professionally Lost's, and where
-- the switches are. Cards only: nothing is lit, nothing opened.
local function SettingsPlace()
	if ns.standalone then return Pop("/glowey") end
	return Pop(L["Plugins > Recipes"])
end
Guide.AddTour("proflost", { steps = {
	{ title = L["Gathering in Glowey's Recipes"],
	  text = function()
		return string.format(L["Glowey's Recipes now does gathering itself: creatures, herbs, ore veins and fishing pools say what your gathering professions get from them, and a raw material says where to farm it, on its tooltip and as %s on the Materials tab."], Pop(L["Farm in Zone"]))
	  end,
	  key = L["Gathering works with or without Professionally Lost."] },
	{ title = L["What Stays with Professionally Lost"],
	  text = L["Glowey's Recipes never reads its scanned Auction House prices: prices come from your Auction House addon, or from Glowey's Recipes' own scan."],
	  key = L["Its guides, gathering panel and routes stay Professionally Lost's own."] },
	{ title = L["Where the Switches Are"],
	  text = function()
		return string.format(L["Which addon does the Leveling Guide, buy lists, the trainer strip, the tooltip's guide line, gathering loot and Farm In on tooltips, and its step is set under %s in %s. %s and %s are under %s."],
			Pop(L["Professionally Lost"]), SettingsPlace(), Pop(L["Gathering Loot in Tooltips"]), Pop(L["Farm in Zone"]), Pop(L["Help Around the Game"]))
	  end,
	  key = L["Put Everything Back gives every job back to Glowey's Recipes."] },
} })

Guide.AddTour("enchant", { steps = {
	{ title = L["Enchanting Runs"],
	  text = L["The game needs a click for every enchant, so a run goes one at a time."],
	  key = L["Press Next for each enchant, and Done to stop."],
	  -- (The docked pane's enchant section while the pane is in use, else the window's craft bar.)
	  part = function()
		local pane = ns.Pane and ns.Pane.EnchantPart and ns.Pane.EnchantPart()
		return pane or Parts().craft
	  end },
} })
