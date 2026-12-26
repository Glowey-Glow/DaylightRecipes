-- Glowey's Recipes: Professionally Lost retires into it (5.1.0). Professionally Lost by PinnoWasHere
-- is part of Glowey's Recipes now (its author's permission, 2026-12-04: LICENSE.md "Portions"):
-- its routes, specializations and gathering are in the Recipes window. This file is all that is
-- left of it here:
--
--   1. The guard. Professionally Lost stops a second copy of itself: its Core/Guard.lua (PL 1.11.1,
--      :11-27) finds a table in the global ProfLost that isn't its own namespace, sets `stopped`,
--      and every later file of it returns at once ("if CP.stopped then return end"). So, as this
--      file loads (before Professionally Lost: "DaylightRecipes" sorts first, both after
--      DaylightUI; Untested in game, `/dump ProfLost and ProfLost.name`), a table is put there when
--      the global is still free and Professionally Lost is installed. It then runs nothing: no
--      window, tooltip, button, scan or slash command; its saved variables still load, untouched.
--      Its guard prints one chat line at the first PLAYER_ENTERING_WORLD ("... Turn one of them
--      off"): one line of ours follows it, saying which one. Loaded first after all (the global is
--      its own), it runs this session, and only the question below is asked.
--      (Core.lua aborted, ns.ok false: this file returns, and Professionally Lost runs as before.)
--   2. The import, once per account and once per character, at Login: its settings that differ
--      from its defaults, onto Recipes' settings still at their defaults (PLAN-FINAL C#14), and the
--      character's specialization picks and disenchant ignore list, and its gathering finds
--      (GatherFinds.lua's F.ImportProfLost, once per account, also run by Turn Off before it turns
--      it off: a turned-off addon's saved variables never load). Nothing else (its prices, peers,
--      committed routes, picks in its list, window places: PLAN-FINAL 6). Off for this character
--      with its finds never brought over: one chat line, once per account, says to log in a
--      character that has it on.
--   3. The question, once per character while Professionally Lost is on for it: Turn Off and
--      Reload (C_AddOns.DisableAddOn for this character, then the game's own /reload through
--      GloweyLib's secure key, in the click; never in a fight) or Later (asked again at the next login). Through GloweyLib's Handover.AskOnce on
--      Guide.lua's note: never over the welcome, What's New, a tour or another plugin's guide.
--   4. /proflost, while the name is free: the Route tab; "gather": the gathering page; any other
--      word: the options. Its addon menu entry (ProfLost_Open/OnEnter/OnLeave, named in its .toc)
--      opens the Route tab while the guard is ours.
--
-- Forever API (AddOnsDocumentation.lua, wow-api forever 1.60.1.71309): C_AddOns.DisableAddOn(name,
-- character = "0"), GetAddOnEnableState(name, character = "0") -> state, DoesAddOnExist(name),
-- IsAddOnLoaded(name), GetAddOnMetadata(name, field). The character is the player's GUID, as the
-- game's AddOns list passes it (DaylightUI/InstallerPages.lua:650-658 Pages.Character, and its
-- Clashes.lua:67-71 call DisableAddOn with it).
-- Professionally Lost's saved shapes (PL 1.11.1): ProfLostDB (Core/Init.lua:12-37 DEFAULTS,
-- Core/Settings.lua:41 deEnchant, Pricing/Provider.lua:47-58 priceSource keys);
-- ProfLostCharDB.specPicks[line][group] = spell (Engine/Specs.lua:185-193),
-- ProfLostCharDB.deIgnore[itemID] = true (UI/DisenchantTab.lua:37-40, 168).
-- luacheck: globals ProfLost ProfLost_Open ProfLost_OnEnter ProfLost_OnLeave SLASH_PROFLOST1
-- luacheck: read globals ProfLostDB ProfLostCharDB

local ADDON, ns = ...
if not ns.ok then return end

local L = ns.L
local R = {}
ns.Retire = R

local FOLDER = "ProfessionallyLost"
R.FOLDER = FOLDER

local function AddOns() return type(C_AddOns) == "table" and C_AddOns or nil end

local function Call(name, ...)
	local A = AddOns()
	local fn = A and A[name]
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
end

-- This character as the AddOns list names it (its GUID), or nil while the game can't say.
local function Me()
	local guid = UnitGUID and UnitGUID("player")
	local secret = rawget(_G, "issecretvalue")
	if type(guid) ~= "string" or guid == "" or (secret and secret(guid)) then return nil end
	return guid
end

-- ---------------------------------------------------------------------------------------------
-- 1. The guard
-- ---------------------------------------------------------------------------------------------

local claim
if rawget(_G, "ProfLost") == nil and Call("DoesAddOnExist", FOLDER) == true then
	claim = { name = "Glowey's Recipes", retired = true }
	ProfLost = claim
end

-- The guard is ours: Professionally Lost runs nothing this session.
function R.Holding() return claim ~= nil and rawget(_G, "ProfLost") == claim end

-- Professionally Lost is on for this character (it may run at the next login).
function R.Enabled()
	local me = Me()
	if not me then return false end
	local state = Call("GetAddOnEnableState", FOLDER, me)
	return type(state) == "number" and state > 0
end

-- ---------------------------------------------------------------------------------------------
-- Opening the window where Professionally Lost's commands went
-- ---------------------------------------------------------------------------------------------

-- The Recipes window up (it is the profession window in use). False with the Docked Pane in use, and in a fight.
local function OpenWindow()
	local W = ns.Window
	if not W then return false end
	if ns.Get("window") ~= "recipes" then
		ns.Print(L["The Docked Pane is in use: set %s to %s in the options."]:format(ns.Gold(L["Profession Window"]), ns.Gold(L["Recipes Window"])))
		return false
	end
	if not W.Shown() then
		-- (Closed in a fight, said in chat: false, so the saved tab isn't changed behind it.)
		if W.Blocked and W.Blocked() then return false end
		W.Toggle()
	end
	return true
end

function R.OpenRoute()
	if not OpenWindow() then return false end
	-- (The Route tab is RoutePage.lua's, through ns.ExtraTabs: only once it is there.)
	if ns.ExtraTabs and ns.ExtraTabs.route and ns.Window.SetTab then ns.Window.SetTab("route") end
	return true
end

function R.OpenGather()
	if not OpenWindow() then return false end
	local W = ns.Window
	for _, p in ipairs(W.MyProfessions and W.MyProfessions() or {}) do
		if not p.crafts and p.game and W.ShowGather then
			W.ShowGather(p.game)
			return true
		end
	end
	return true
end

function R.OpenOptions()
	if ns.Guide and ns.Guide.OpenOptions then
		ns.Guide.OpenOptions("recipes")
	elseif ns.Host and ns.Host.OpenOptions then
		ns.Host.OpenOptions("recipes")
	end
end

function R.Slash(msg)
	local word = type(msg) == "string" and msg:match("^%s*(%S*)"):lower() or ""
	if word == "" then return R.OpenRoute() end
	if word == "gather" then return R.OpenGather() end
	-- (Professionally Lost's "/proflost finds": what is recorded, GatherFinds.lua.)
	if word == "finds" and ns.GatherFinds then
		local F = ns.GatherFinds
		local zones, spots = F.Count()
		ns.Print(L["Recorded: %d spots in %d zones, skins of %d beasts."]:format(spots, zones, F.SkinCount and F.SkinCount() or 0))
		return
	end
	R.OpenOptions()
end

-- /proflost: whenever the name is free (Professionally Lost held by the guard, or off). Asked at
-- login, after every addon's files ran.
local function Slash()
	if type(SlashCmdList) ~= "table" or SlashCmdList.PROFLOST ~= nil then return false end
	SLASH_PROFLOST1 = "/proflost"
	SlashCmdList.PROFLOST = R.Slash
	return true
end
R.RegisterSlash = Slash

-- Its addon menu entry (its .toc's AddonCompartmentFunc names), only while the guard is ours:
-- otherwise they are its own, or nothing calls them.
if claim then
	if rawget(_G, "ProfLost_Open") == nil then
		function ProfLost_Open() R.OpenRoute() end
	end
	if rawget(_G, "ProfLost_OnEnter") == nil then
		function ProfLost_OnEnter(_, button)
			local tip = rawget(_G, "GameTooltip")
			if type(tip) ~= "table" or not button then return end
			tip:SetOwner(button, "ANCHOR_LEFT")
			tip:SetText("Glowey's Recipes")
			tip:AddLine(L["Professionally Lost is part of Glowey's Recipes now."], 1, 1, 1, true)
			tip:Show()
		end
	end
	if rawget(_G, "ProfLost_OnLeave") == nil then
		function ProfLost_OnLeave()
			local tip = rawget(_G, "GameTooltip")
			if type(tip) == "table" and tip.Hide then tip:Hide() end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- 2. The import
-- ---------------------------------------------------------------------------------------------

-- Professionally Lost's switches, by its key: its default, and the Recipes setting it becomes.
-- (Its "collect" is not one: Gather It Yourself starts off for everyone, decision 2026-12-07. Nor
-- is "fishCook": the Fishing Route is each character's own answer, chars[guid].fishRoute, asked
-- once of every fisher, RoutePlan.lua; routeFish is read by nothing.)
local SWITCHES = {
	{ pl = "deEnchant", default = true, key = "routeEnchant" },
	{ pl = "itemTooltip", default = true, key = "farmTips" },
	{ pl = "unitTooltip", default = true, key = "gatherTips" },
}
R.SWITCHES = SWITCHES

-- Its price pick (Pricing/Provider.lua's keys) -> Recipes' Price Addon (PriceSources.lua's ids).
-- "automatic" is both defaults; "daylight" is DaylightMogul's only while it's loaded.
local PRICES = { tsm = "tsm", auctionator = "auctionator", auctioneer = "auctioneer", daylight = "mogul",
	glowey = "own", scan = "own" }
R.PRICES = PRICES

local function DB()
	if type(DaylightRecipesDB) ~= "table" then DaylightRecipesDB = {} end
	return DaylightRecipesDB
end

local function Record()
	local db = DB()
	if type(db.proflost) ~= "table" then db.proflost = {} end
	return db.proflost
end

-- This character's record (Store.lua's chars[guid]), or nil while the game can't say who.
local function Char()
	local me = Me()
	if not me then return nil end
	if ns.Store and ns.Store.Char then
		local ok, c = pcall(ns.Store.Char)
		if ok and type(c) == "table" then return c end
	end
	local db = DB()
	if type(db.chars) ~= "table" then db.chars = {} end
	if type(db.chars[me]) ~= "table" then db.chars[me] = {} end
	return db.chars[me]
end

-- chars[guid][key] (Store.Slot when Store.lua has it).
local function Slot(c, key)
	if ns.Store and ns.Store.Slot then
		local ok, t = pcall(ns.Store.Slot, key)
		if ok and type(t) == "table" then return t end
	end
	if type(c[key]) ~= "table" then c[key] = {} end
	return c[key]
end

-- One Recipes setting, written only while it stands at Recipes' default.
local function Put(key, value)
	local default = ns.DEFAULTS and ns.DEFAULTS[key]
	if default == nil or ns.Get(key) ~= default or value == default then return false end
	return ns.Set(key, value) ~= false
end

local function PriceAskEmpty()
	local ask = DB().priceAsk
	return type(ask) ~= "table" or next(ask) == nil
end

local function ImportAccount(pl)
	local done = {}
	for _, s in ipairs(SWITCHES) do
		local v = rawget(pl, s.pl)
		if type(v) == "boolean" and v ~= s.default and Put(s.key, v) then done[#done + 1] = s.key end
	end
	local pick = PRICES[rawget(pl, "priceSource")]
	if pick == "mogul" and not Call("IsAddOnLoaded", "DaylightMogul") then pick = nil end
	local choices = ns.Sources and ns.Sources.CHOICES or {}
	if pick and (pick == "own" or choices[pick] ~= nil) and PriceAskEmpty() and Put("ahSource", pick) then
		done[#done + 1] = "ahSource"
	end
	return done
end

local function ImportChar(pl, c)
	local specs = rawget(pl, "specPicks")
	if type(specs) == "table" then
		local route = Slot(c, "route")
		for line, picks in pairs(specs) do
			if type(line) == "number" and ns.LINES[line] and type(picks) == "table" then
				for group, spell in pairs(picks) do
					if type(group) == "string" and type(spell) == "number" and spell > 0 then
						if type(route[line]) ~= "table" then route[line] = {} end
						local mine = route[line]
						if type(mine.specPicks) ~= "table" then mine.specPicks = {} end
						if mine.specPicks[group] == nil then mine.specPicks[group] = spell end
					end
				end
			end
		end
	end
	local ignore = rawget(pl, "deIgnore")
	if type(ignore) == "table" then
		local mine = Slot(c, "deIgnore")
		for itemID, on in pairs(ignore) do
			if type(itemID) == "number" and itemID > 0 and on == true then mine[itemID] = true end
		end
	end
end

-- Runs both parts that are still to do. True when the account part ran now.
function R.Import()
	local ran = false
	local pl = rawget(_G, "ProfLostDB")
	local rec = Record()
	if type(pl) == "table" and type(rec.imported) ~= "table" then
		local done = ImportAccount(pl)
		rec.imported = { at = time(), from = Call("GetAddOnMetadata", FOLDER, "Version"), fmt = 1, settings = done }
		ran = true
	end
	local mine = rawget(_G, "ProfLostCharDB")
	local c = type(mine) == "table" and Char() or nil
	if c and not c.plImported then
		ImportChar(mine, c)
		c.plImported = time()
	end
	R.ImportFinds()
	return ran
end

-- Its gathering finds (account-wide, once ProfLostDB was read). Spots added.
function R.ImportFinds()
	local F = ns.GatherFinds
	if not (F and F.ImportProfLost) then return 0 end
	local ok, n = pcall(F.ImportProfLost)
	return ok and n or 0
end

-- Installed but off for this character (its saved variables didn't load) and its finds never brought
-- over: one chat line, once per account, to log in a character that has it on.
function R.FindsHint()
	local saved = ns.Store and ns.Store.DB and ns.Store.DB()
	if type(saved) ~= "table" or saved.plFindsImported or saved.plFindsHinted then return false end
	if type(rawget(_G, "ProfLostDB")) == "table" or Call("DoesAddOnExist", FOLDER) ~= true then return false end
	if not Me() or R.Enabled() or Call("IsAddOnLoaded", FOLDER) then return false end
	saved.plFindsHinted = time()
	ns.Print(L["Log in a character with Professionally Lost on to bring its gathering spots over."])
	return true
end

function R.Imported() return type(Record().imported) == "table" end

-- ---------------------------------------------------------------------------------------------
-- 3. The question
-- ---------------------------------------------------------------------------------------------

local function Asked()
	local c = Char()
	return c ~= nil and c.plRetireAsked ~= nil
end

-- Turns Professionally Lost off for this character. The reload is the click's own: Guide.lua lays
-- GloweyLib's secure "/reload" key (Handover.Reload) over the button and runs this first in that
-- click (main.reload below). Never ReloadUI from here: addon code can't reload on this client
-- ([ADDON_ACTION_BLOCKED] 'Reload()' from Retire.lua:322, the owner's BugGrabber 2026-12-08; the
-- evidence is in Handover.lua's header). False: nothing done, and no reload follows.
function R.TurnOff()
	if InCombatLockdown() then
		ns.Print(L["Not in a fight: asked again at the next login."])
		return false
	end
	local me = Me()
	if not me then return false end
	local c = Char()
	if c then c.plRetireAsked = time() end
	R.ImportFinds()
	Call("DisableAddOn", FOLDER, me)
	return true
end

-- The question is waiting its turn this session (not yet shown and answered, within its bounded
-- wait): the price-source question (PriceSources.lua's Busy) and the Docked Pane's wait for it.
local GAP, TRIES = 5, 36
local waitUntil, answered = nil, false
function R.Due()
	if answered or waitUntil == nil or Asked() then return false end
	return GetTime() < waitUntil
end
local function Answered(fn)
	return function(...)
		answered = true
		if fn then return fn(...) end
	end
end

function R.Ask()
	if not ns.Handover or not R.Enabled() or Asked() then return false, "not now" end
	local shown, why = ns.Handover.AskOnce({
		owner = ADDON, id = "retirePL",
		title = L["Professionally Lost Is Now Part of Glowey's Recipes"],
		body = L["Guides, routes, gathering and shopping lists are in the Recipes window. Settings brought over."],
		main = { L["Turn Off and Reload"], Answered(R.TurnOff), reload = true },
		other = { L["Later"], Answered() },
		onClose = Answered(),
		-- (Asked per character, and only Turn Off and Reload ends the asking: Later and the X ask
		-- again at the next login. AskOnce marks every answer: that mark is a no-op here.)
		asked = Asked,
		setAsked = function() end,
		-- (Never in a fight, and a bounded wait for the welcome or What's New to have had its turn: 3 minutes at most.)
		gap = GAP, tries = TRIES,
	})
	if shown or why == "later" or why == "waiting" then waitUntil = GetTime() + GAP * (TRIES + 1) end
	return shown, why
end

-- ---------------------------------------------------------------------------------------------
-- Login
-- ---------------------------------------------------------------------------------------------

ns.me.On("Login", function()
	Slash()
	local first = R.Import()
	if first then ns.Print(L["%s is now %s (Key Bindings > AddOns)."]:format(ns.Gold(L["Enchant Again"]), ns.Gold(L["Enchant Next"]))) end
	R.FindsHint()
	R.Ask()
end)

-- After Professionally Lost's own guard line (at the first PLAYER_ENTERING_WORLD, PL Core/Guard.lua
-- :17-22): which one to turn off.
if claim then
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", function(self)
		self:UnregisterAllEvents()
		self:SetScript("OnEvent", nil)
		C_Timer.After(0, function()
			-- (Only when it loaded this session: a Professionally Lost turned off never loads, and the
			-- claim stays ours, so R.Holding alone would say this at every login.)
			if R.Holding() and Call("IsAddOnLoaded", FOLDER) then
				ns.Print(L["Professionally Lost is part of Glowey's Recipes now. Turn it off in the AddOns list."])
			end
		end)
	end)
end
