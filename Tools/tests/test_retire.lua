-- Professionally Lost retires into Glowey's Recipes (Retire.lua, on the real Core.lua and GloweyLib's
-- real Settings and Handover): the guard claim (checked against Professionally Lost's own guard when
-- its folder is installed), the import (each switch only when Professionally Lost's value differs
-- from its default and Recipes' still stands at its own; once per account and per character; the
-- specialization picks and the disenchant ignore list; nothing else), the question (its words, Later
-- asks again at the next login, Turn Off and Reload turns it off for this character and reloads,
-- never in a fight), /proflost and the addon menu entry, and the options' Route and Profit Floors
-- groups as the player sees them. Professionally Lost's own tables are never written to.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB ProfLost ProfLostDB ProfLostCharDB
-- luacheck: globals UnitGUID SlashCmdList SLASH_PROFLOST1 ReloadUI InCombatLockdown DEFAULT_CHAT_FRAME IsLoggedIn
-- luacheck: globals ProfLost_Open ProfLost_OnEnter ProfLost_OnLeave GameTooltip print
-- luacheck: read globals T Fire NewObj ADDON_ROOT LoadGloweyLib InstallRetiredPL PL_DEFAULTS
local ROOT = ADDON_ROOT
local ADDON = "DaylightRecipes"
local PL_FOLDER = "D:/World of Warcraft/_forever_/Interface/AddOns/ProfessionallyLost"

local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end

local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })

-- Chat: what the player reads.
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) chat[#chat + 1] = msg end }
local function Said(text)
	for _, line in ipairs(chat) do
		if line:find(text, 1, true) then return true end
	end
	return false
end

local GUID = "Player-1-0000AAAA"
UnitGUID = function(unit) if unit == "player" then return GUID end end
local fighting = false
InCombatLockdown = function() return fighting end
-- (Addon code can't reload on this client, [ADDON_ACTION_BLOCKED] 'Reload()' 2026-12-08: a call is
-- counted as blocked. The reload is the click's own, through GloweyLib's secure key: Guide.lua lays
-- it over a main button marked reload = true; test_login.lua clicks it on the real note.)
local reloads = 0
ReloadUI = function() reloads = reloads + 1 end
SlashCmdList = {}
IsLoggedIn = function() return false end
GameTooltip = NewObj("GameTooltip", "GameTooltip")

-- Daylight UI as Core.lua sees it (as in test_services.lua): saved values, DaylightUI:Set firing
-- SettingChanged, and the module spec Core.lua registers (its options pages).
local saved, handlers = {}, {}
local function FireUI(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end
local me = { On = function(event, fn)
	handlers[event] = handlers[event] or {}
	table.insert(handlers[event], fn)
end }
local API = setmetatable({ major = 1, For = function() return me end,
	GetSetting = function(scope, path) return saved[scope .. "." .. path] end,
}, { __index = function() return Any end })
local module
local DUI = setmetatable({ API = API }, { __index = function() return Any end })
function DUI.Set(_, scope, path, value)
	saved[scope .. "." .. path] = value
	FireUI("SettingChanged", scope, path, value)
	return true
end
function DUI.RegisterModule(_, _, spec) module = spec end
function DUI.RegisterPlugin() end

-- What the window and the guide do when asked (Window.lua, Guide.lua), recorded.
local did = {}
local function Window()
	return {
		Shown = function() return did.shown == true end,
		Toggle = function() did.shown = true did[#did + 1] = "toggle" end,
		SetTab = function(key) did[#did + 1] = "tab " .. key end,
		MyProfessions = function() return { { game = 197, crafts = true }, { game = 182, crafts = false } } end,
		ShowGather = function(game) did[#did + 1] = "gather " .. game end,
	}
end
-- Guide.lua's note: shows unless something else is up (busy), as Guide.Note does.
local note = { shown = false }
local busy = false
local guide = {
	Note = function(title, body, main, other, onClose)
		if busy or note.shown then return false end
		note = { shown = true, title = title, body = body, main = main, other = other, onClose = onClose }
		return true
	end,
	OpenOptions = function(page) did[#did + 1] = "options " .. tostring(page) end,
}
local function Press(which)
	local b = note[which]
	note.shown = false
	if which == "x" then note.onClose() else b[2]() end
end

-- A fresh session: Core.lua, then Retire.lua, as the .toc loads them; then Login.
local ns
local function Load(opts)
	opts = opts or {}
	handlers, module, did, note = {}, nil, {}, { shown = false }
	ns = { DUI = DUI, API = API, state = {} }
	-- (GloweyLib's Settings and Handover keep their state in globals across a /reload's worth of
	-- loads here: each session starts them anew, as the game does.)
	_G.GloweySettings, _G.GloweyHandover = nil, nil
	ns.Sources = { CHOICES = { auto = "Automatic", own = "Glowey's Recipes", auctionator = "Auctionator", tsm = "TradeSkillMaster" },
		ORDER = { "auto", "own", "auctionator", "tsm" }, INSTALLED = {}, KINDS = {} }
	LoadGloweyLib(ns)
	LoadGloweyLib(ns, { "Handover" })
	-- (DataLink.lua's: the data addon's name and whether it is on.)
	ns.DATA_TITLE = "Glowey's Recipes: Data"
	ns.HasData = function() return true end
	assert(loadstring(read("Locales/Locales.lua"), "@Locales/Locales.lua"))(ADDON, ns)
	assert(loadstring(read("Floors.lua"), "@Floors.lua"))(ADDON, ns)
	assert(loadstring(read("Core.lua"), "@Core.lua"))(ADDON, ns)
	assert(ns.ok, "Core.lua ran to its end")
	ns.Window = Window()
	ns.ExtraTabs = { route = {} }
	ns.Guide = guide
	if opts.before then opts.before() end
	assert(loadstring(read("Retire.lua"), "@Retire.lua"))(ADDON, ns)
	return ns
end
local function Login()
	FireUI("Login")
	T.run(1)
end
local function Fresh()
	DaylightRecipesDB = {}
	saved = {}
	ProfLost, ProfLostDB, ProfLostCharDB = nil, nil, nil
	SlashCmdList, SLASH_PROFLOST1 = {}, nil
	ProfLost_Open, ProfLost_OnEnter, ProfLost_OnLeave = nil, nil, nil
	GAME.addons.ProfessionallyLost = nil
	GAME.disabled = nil
	chat = {}
	reloads = 0
	busy, fighting = false, false
	GUID = "Player-1-0000AAAA"
	T.run(400)
end

-- ---- 1. the guard ---------------------------------------------------------------------------------

T.case("the guard: claimed only when the name is free and Professionally Lost is installed", function()
	Fresh()
	Load()
	T.eq(rawget(_G, "ProfLost"), nil, "not installed: nothing claimed")
	T.eq(ns.Retire.Holding(), false, "and nothing held")
	Fresh()
	InstallRetiredPL()
	Load()
	T.eq(type(ProfLost), "table", "installed: the name is claimed")
	T.eq(ProfLost.name, "Glowey's Recipes", "under Glowey's Recipes' name (its guard prints it)")
	T.eq(ns.Retire.Holding(), true, "held")
	-- Professionally Lost loaded first: its own namespace is the global; never replaced.
	Fresh()
	InstallRetiredPL()
	local theirs = { name = "ProfessionallyLost" }
	ProfLost = theirs
	Load()
	T.eq(ProfLost, theirs, "its own table stays")
	T.eq(ns.Retire.Holding(), false, "not held: it runs this session")
end)

-- Professionally Lost's real guard (its Core/Guard.lua, read from its folder when installed; a folder the test tool
-- refuses to open raises: not installed there).
local GUARD_CASE = "Professionally Lost's own guard stops it under the claim, naming Glowey's Recipes"
local opened, guardFile = pcall(io.open, PL_FOLDER .. "/Core/Guard.lua", "rb")
if opened and guardFile then
	local src = guardFile:read("*a")
	guardFile:close()
	T.case(GUARD_CASE, function()
		Fresh()
		InstallRetiredPL()
		Load()
		local CP = {}
		local printed = {}
		local was = print
		print = function(line) printed[#printed + 1] = line end
		assert(loadstring(src, "@PL/Core/Guard.lua"))("ProfessionallyLost", CP)
		T.eq(CP.stopped, true, "every later file of it returns ('if CP.stopped then return end')")
		Fire("PLAYER_ENTERING_WORLD")
		T.run(1)
		print = was
		T.ok(printed[1] and printed[1]:find("Glowey's Recipes is already loaded", 1, true), "its line names Glowey's Recipes")
		T.ok(Said("Professionally Lost is part of Glowey's Recipes now. Turn it off in the AddOns list."),
			"and Glowey's Recipes' line says which one to turn off")
	end)
else
	T.skip(GUARD_CASE .. ": its Core/Guard.lua can't be read here")
end

-- Review: a Professionally Lost turned off never loads; the claim stays ours, and no chat line asks
-- the player to turn off what is already off.
T.case("review: the turn-it-off line only when Professionally Lost loaded this session", function()
	Fresh()
	InstallRetiredPL({ enabled = false })
	Load()
	T.eq(ns.Retire.Holding(), true, "the claim is held")
	Fire("PLAYER_ENTERING_WORLD")
	T.run(1)
	T.ok(not Said("Professionally Lost is part of Glowey's Recipes now."), "off: no chat line")
	Fresh()
	InstallRetiredPL()
	Load()
	Fire("PLAYER_ENTERING_WORLD")
	T.run(1)
	T.ok(Said("Professionally Lost is part of Glowey's Recipes now. Turn it off in the AddOns list."), "on: the line")
end)

-- ---- 2. the import --------------------------------------------------------------------------------

T.case("a switch changed in Professionally Lost comes over onto a Recipes default", function()
	Fresh()
	InstallRetiredPL({ db = { fishCook = false, deEnchant = false, itemTooltip = false, unitTooltip = false,
		priceSource = "auctionator", collect = false } })
	Load()
	T.snapshot()
	Login()
	T.eq(saved[ADDON .. ".routeFish"], nil, "its Fish for Cooking is not brought over (the Fishing Route is asked per character)")
	T.eq(ns.Get("routeEnchant"), false, "Plan for Enchanting: off")
	T.eq(ns.Get("farmTips"), false, "Farm in Zone: off (its item tooltip was off)")
	T.eq(ns.Get("gatherTips"), false, "Gathering Loot in Tooltips: off (its creature tooltip was off)")
	T.eq(ns.Get("ahSource"), "auctionator", "Price Addon: Auctionator, its pick")
	T.eq(ns.Get("routeGather"), false, "Gather It Yourself stays off: its collect is never brought over")
	T.eq(saved[ADDON .. ".routeGather"], nil, "(not even written)")
	T.untouched("the import reads Professionally Lost's tables only")
	T.ok(ns.Retire.Imported(), "the account part is done")
	T.ok(Said("Enchant Again") and Said("Enchant Next") and Said("Key Bindings > AddOns"), "one chat line: Enchant Again is now Enchant Next")
end)

T.case("a Recipes setting the player changed is kept; Professionally Lost's defaults bring nothing", function()
	Fresh()
	InstallRetiredPL({ db = { priceSource = "auctionator" } })
	saved[ADDON .. ".ahSource"] = "tsm"
	Load()
	Login()
	T.eq(ns.Get("ahSource"), "tsm", "the Price Addon picked in Recipes stays")
	for _, key in ipairs({ "routeFish", "routeEnchant", "farmTips", "gatherTips", "routeGather" }) do
		T.eq(saved[ADDON .. "." .. key], nil, key .. ": Professionally Lost at its default writes nothing")
	end
	-- An answered price question in Recipes (priceAsk) keeps the Price Addon as it is too.
	Fresh()
	InstallRetiredPL({ db = { priceSource = "tsm" } })
	DaylightRecipesDB = { priceAsk = { TradeSkillMaster = true } }
	Load()
	Login()
	T.eq(ns.Get("ahSource"), "auto", "the price question was answered in Recipes: its answer stands")
	-- Its own scan or Glowey's Recipes: Recipes' own prices.
	Fresh()
	InstallRetiredPL({ db = { priceSource = "scan" } })
	Load()
	Login()
	T.eq(ns.Get("ahSource"), "own", "its scan: Glowey's Recipes' own prices")
	-- Daylight UI's (DaylightMogul) only while DaylightMogul is loaded.
	Fresh()
	InstallRetiredPL({ db = { priceSource = "daylight" } })
	Load()
	Login()
	T.eq(ns.Get("ahSource"), "auto", "DaylightMogul not loaded: Automatic stays")
end)

T.case("once per account and once per character; only the picks and the ignore list come along", function()
	Fresh()
	InstallRetiredPL({ db = { deEnchant = false, prices = { [2589] = { 100, 1 } }, peers = { x = 1 }, finds = { [1] = "" } },
		char = { specPicks = { [164] = { main = 9788, master = 17040 }, [999] = { main = 1 }, [165] = "bad" },
			deIgnore = { [2589] = true, [-1] = true, x = true },
			guidePicks = { [185] = 153 }, committed = { [185] = {} }, nextStep = { [197] = { spell = 3852 } } } })
	Load()
	T.snapshot()
	Login()
	local c = DaylightRecipesDB.chars[GUID]
	T.eq(c.route[164].specPicks.main, 9788, "Blacksmithing's specialization pick")
	T.eq(c.route[164].specPicks.master, 17040, "and its master pick")
	T.eq(c.route[999], nil, "a line Recipes has no data for: left out")
	T.eq(c.route[165], nil, "an odd shape: left out")
	T.eq(c.deIgnore[2589], true, "the disenchant ignore list")
	T.eq(c.deIgnore[-1], nil, "an odd id: left out")
	T.eq(c.deIgnore.x, nil, "a key that isn't an item: left out")
	T.ok(c.plImported ~= nil, "the character part is done")
	-- Nothing else of it is anywhere in Recipes' saved data.
	local found = {}
	local function walk(t, seen)
		if seen[t] then return end
		seen[t] = true
		for k, v in pairs(t) do
			if k == "guidePicks" or k == "committed" or k == "startAt" or k == "peers" or k == "finds" or k == "nextStep" then found[#found + 1] = k end
			if type(v) == "table" then walk(v, seen) end
		end
	end
	walk(DaylightRecipesDB, {})
	T.eq(table.concat(found, ","), "", "no picks in its list, committed routes, peers, finds or steps")
	T.eq(DaylightRecipesDB.prices, nil, "and none of its prices")
	T.untouched("Professionally Lost's tables")
	-- The next login, with its data changed: nothing is imported again.
	saved[ADDON .. ".routeEnchant"] = true
	ProfLostCharDB.specPicks[164].main = 9787
	chat = {}
	Load()
	Login()
	T.eq(ns.Get("routeEnchant"), true, "the account part ran once: a switch set back in Recipes stays")
	T.eq(DaylightRecipesDB.chars[GUID].route[164].specPicks.main, 9788, "the character part ran once")
	T.ok(not Said("Enchant Again"), "and the chat line came once")
	-- Another character of the account: its own part, not the account's again.
	GUID = "Player-1-0000BBBB"
	ProfLostCharDB = { deIgnore = { [4306] = true } }
	Load()
	Login()
	T.eq(DaylightRecipesDB.chars[GUID].deIgnore[4306], true, "another character: its ignore list")
	T.eq(ns.Get("routeEnchant"), true, "and no account part again")
end)

-- ---- 3. the question ------------------------------------------------------------------------------

T.case("the question: its words, Later asks again at the next login", function()
	Fresh()
	InstallRetiredPL()
	Load()
	Login()
	T.ok(note.shown, "shown at login while Professionally Lost is on for this character")
	T.eq(note.title, "Professionally Lost Is Now Part of Glowey's Recipes", "its title")
	T.eq(note.body, "Guides, routes, gathering and shopping lists are in the Recipes window. Settings brought over.", "its body")
	T.eq(note.main[1], "Turn Off and Reload", "the main button")
	T.eq(note.other[1], "Later", "the other")
	Press("other")
	T.eq(GAME.disabled, nil, "Later turns nothing off")
	T.eq(reloads, 0, "and reloads nothing")
	Load()
	Login()
	T.ok(note.shown, "the next login: asked again")
	Press("x")
	Load()
	Login()
	T.ok(note.shown, "the X: asked again too")
end)

T.case("Turn Off and Reload: off for this character only, then a reload; never asked again", function()
	Fresh()
	InstallRetiredPL()
	Load()
	Login()
	Press("main")
	T.eq(GAME.disabled and GAME.disabled[1], "ProfessionallyLost@" .. GUID, "DisableAddOn(ProfessionallyLost, this character's GUID)")
	T.eq(#GAME.disabled, 1, "nothing else turned off")
	T.eq(note.main.reload, true, "the main button reloads: the guide lays the secure /reload key over it")
	T.eq(reloads, 0, "never ReloadUI from addon code (the game blocks it)")
	-- (Still on for another reason, a later login on this character: answered, never again.)
	GAME.plEnabled = true
	Load()
	Login()
	T.ok(not note.shown, "answered on this character: not asked again")
	-- Another character with it on: asked there.
	GUID = "Player-1-0000CCCC"
	Load()
	Login()
	T.ok(note.shown, "another character is asked on its own")
end)

T.case("never in a fight; never over another note; never with Professionally Lost off", function()
	Fresh()
	InstallRetiredPL()
	Load()
	busy = true
	Login()
	T.ok(not note.shown, "something else is up: not shown")
	T.ok(ns.Retire.Due(), "waiting its turn: Due (the price-source question waits behind it)")
	T.run(4)
	T.ok(not note.shown, "still up: still waiting")
	busy = false
	T.run(6)
	T.ok(note.shown, "shown once it is free (a bounded wait)")
	fighting = true
	Press("main")
	T.eq(GAME.disabled, nil, "pressed in a fight: nothing turned off")
	T.eq(reloads, 0, "nothing reloaded")
	T.ok(Said("Not in a fight: asked again at the next login."), "a chat line says why")
	T.ok(not ns.Retire.Due(), "answered: no longer Due")
	fighting = false
	Load()
	Login()
	T.ok(note.shown, "and it is asked again at the next login")
	-- Off for this character already: no question.
	Fresh()
	InstallRetiredPL({ enabled = false })
	Load()
	Login()
	T.ok(not note.shown, "Professionally Lost off here: nothing asked")
	T.ok(not ns.Retire.Due(), "nothing to ask: never Due")
	T.ok(ns.Retire.Imported(), "(its saved settings still come over)")
end)

-- ---- 4. /proflost and the addon menu --------------------------------------------------------------

T.case("/proflost: the Route tab, the gathering page, the options", function()
	Fresh()
	InstallRetiredPL()
	GAME.settings.window = "recipes"
	Load()
	Login()
	T.eq(SLASH_PROFLOST1, "/proflost", "registered")
	SlashCmdList.PROFLOST("")
	T.eq(table.concat(did, ","), "toggle,tab route", "empty: the window opens on the Route tab")
	did = { shown = true }
	SlashCmdList.PROFLOST(" gather")
	T.eq(table.concat(did, ","), "gather 182", "gather: the gathering profession's page")
	did = { shown = true }
	SlashCmdList.PROFLOST("options")
	T.eq(table.concat(did, ","), "options recipes", "any other word: the options")
	-- 5.2.0 "finds": what is recorded, in chat.
	local said
	local printWas, findsWas = ns.Print, ns.GatherFinds
	ns.Print = function(m) said = m end
	ns.GatherFinds = { Count = function() return 3, 42 end, SkinCount = function() return 7 end }
	SlashCmdList.PROFLOST("finds")
	T.eq(said, "Recorded: 42 spots in 3 zones, skins of 7 beasts.", "finds: the counts")
	ns.Print, ns.GatherFinds = printWas, findsWas
	-- Its addon menu entry, while the guard is ours.
	did = { shown = true }
	ProfLost_Open()
	T.eq(did[#did], "tab route", "the addon menu entry opens the Route tab")
	ProfLost_OnEnter(nil, NewObj("Button"))
	ProfLost_OnLeave()
	-- After Turn Off and Reload, Professionally Lost isn't loaded: the command stays.
	Fresh()
	Load()
	Login()
	T.eq(type(SlashCmdList.PROFLOST), "function", "Professionally Lost off: /proflost still works")
	-- Its own, when it runs (loaded first): never taken.
	Fresh()
	InstallRetiredPL()
	local its = function() end
	SlashCmdList.PROFLOST = its
	Load()
	Login()
	T.eq(SlashCmdList.PROFLOST, its, "its own command stays its own")
end)

-- (2026-12-21: Recipes stays closed in a fight. The tab asked for would be saved behind the shut window.)
T.case("/proflost in a fight: the window isn't opened, and its saved tab stays", function()
	Fresh()
	InstallRetiredPL()
	GAME.settings.window = "recipes"
	Load()
	Login()
	local asked = 0
	ns.Window.Blocked = function() asked = asked + 1 return fighting end
	fighting = true
	SlashCmdList.PROFLOST("")
	T.eq(table.concat(did, ","), "", "no toggle, no tab")
	T.eq(asked, 1, "the window says so itself, once")
	SlashCmdList.PROFLOST("gather")
	T.eq(table.concat(did, ","), "", "gather: no page either")
	ProfLost_Open()
	T.eq(table.concat(did, ","), "", "nor from the addon menu")
	fighting = false
	SlashCmdList.PROFLOST("")
	T.eq(table.concat(did, ","), "toggle,tab route", "after the fight: as ever")
end)

-- ---- 5. the options -------------------------------------------------------------------------------

local function Rows()
	local out = {}
	for _, page in ipairs(module.options.pages) do
		for _, group in ipairs(page.groups) do
			for _, item in ipairs(group.items) do
				out[#out + 1] = { group = group.label, item = item }
			end
		end
	end
	return out
end

T.case("the options: Route and Profit Floors as the player sees them; Professionally Lost's group is gone", function()
	Fresh()
	Load()
	T.ok(module ~= nil, "Core.lua registered its options")
	local want = {
		routeGather = { "Route", "Gather It Yourself", false },
		-- (5.9.0: a part of Gather It Yourself, off.)
		routeAlts = { "Route", "Plan With Alts", false },
		routeEnchant = { "Route", "Plan for Enchanting", true },
		-- (2026-12-16: Plan From Bags, the owner's BETA switch, off.)
		routeOwned = { "Route", "Plan From Bags", false },
		routeDisenchant = { "Route", "Use Disenchants", false },
		-- (5.2.0: the rest of Professionally Lost's features.)
		specNotes = { "Route", "Specialization Notes", true },
		zoneVendors = { "Gathering", "Pattern Vendor Alerts", true },
		followLoop = { "Map", "Loop on Minimap", false },
		profitMargin = { "Profit Floors", "Least Return", 0.2, "20%" },
		profitCraft = { "Profit Floors", "Least per Craft", 2500, "25" },
		profitPlan = { "Profit Floors", "Least per Plan", 20000, "2" },
		profitDays = { "Profit Floors", "Price Days", 3, "3" },
		-- (2026-12-08: the Auction House's cut, picked; the route step's mark on its own.)
		ahCut = { "Prices", "Auction House Cut", "faction", "5% (Faction)" },
		marks = { "Help Around the Game", "Mark the Route Step", true },
	}
	local seen = {}
	for _, r in ipairs(Rows()) do
		local item = r.item
		T.ok(item.key ~= "plStep" and item.key ~= "plGather", "no Professionally Lost switch")
		T.ok(r.group ~= "Professionally Lost", "no Professionally Lost group")
		local w = item.key and want[item.key]
		if w then
			seen[item.key] = true
			T.eq(r.group, w[1], item.key .. ": in its group")
			T.eq(item.label, w[2], item.key .. ": its label")
			T.eq(item.hidden, nil, item.key .. ": never hidden")
			T.eq(module.defaults[item.key], w[3], item.key .. ": its default")
			T.eq(ns.Get(item.key), w[3], item.key .. ": read as the default")
			T.eq(type(item.desc), "string", item.key .. ": a description")
			T.ok(#item.desc <= 70, item.key .. ": its description fits one line (" .. #item.desc .. ")")
			if item.type == "dropdown" then
				local shown = item.values[w[3]]
				T.ok(type(shown) == "string" and shown:find(w[4], 1, true) == 1, item.key .. ": its default is one of the choices, shown as " .. tostring(shown))
				T.eq(#item.order, (function() local n = 0 for _ in pairs(item.values) do n = n + 1 end return n end)(), item.key .. ": every choice in order")
				for _, k in ipairs(item.order) do
					T.ok(#(item.values[k]:gsub("|T.-|t", "")) <= 15, item.key .. ": a short choice")
				end
			else
				T.eq(item.type, "toggle", item.key .. ": a switch")
			end
		end
		if item.key == "marks" then T.eq(item.label, "Mark the Route Step", "the marks switch: Mark the Route Step") end
		if item.key == "routeOwned" then
			T.ok(item.desc:find("May Change Routes Erratically - BETA", 1, true) ~= nil, "Plan From Bags: the owner's disclaimer, word for word")
		end
	end
	for key in pairs(want) do T.ok(seen[key], key .. ": on the page") end
	-- (2026-12-16: Fish for Cooking is gone from the options: the Fishing Route is each character's
	-- answer on the Cooking route page and its switches, RoutePlan.lua.)
	for _, r in ipairs(Rows()) do T.ok(r.item.key ~= "routeFish", "no Fish for Cooking row") end
	-- A floor picked from the options is what Recipes reads.
	DUI:Set(ADDON, "profitCraft", 10000)
	T.eq(ns.Get("profitCraft"), 10000, "Least per Craft: 1g, once picked")
end)

local function Row(key)
	for _, r in ipairs(Rows()) do
		if r.item.key == key then return r.item end
	end
end
-- The options' own get: the saved value, else the default, never the start look's.
local function Raw(key)
	local v = saved[ADDON .. "." .. key]
	if v == nil then return module.defaults[key] end
	return v
end

-- FAULT: the row never grayed, or routeAlts left out of Core.lua's ROUTE_KEYS (the old plan stays on the page).
T.case("Plan With Alts: grayed without Gather It Yourself; switched, the route is planned again", function()
	Fresh()
	Load()
	local row = Row("routeAlts")
	T.ok(row ~= nil, "on the page")
	T.eq(row.desc, "Gather It Yourself also plans with what alts can gather or make.", "its description")
	T.eq(row.disabled(Raw), true, "Gather It Yourself off: grayed")
	DUI:Set(ADDON, "routeGather", true)
	T.eq(row.disabled(Raw), false, "on: free")
	local forgot = {}
	ns.Route = { Forget = function(why) forgot[#forgot + 1] = tostring(why) end }
	DUI:Set(ADDON, "routeAlts", true)
	T.eq(table.concat(forgot, ","), "settings", "switched on: the plan forgotten, once")
	DUI:Set(ADDON, "routeAlts", false)
	T.eq(table.concat(forgot, ","), "settings,settings", "switched off: again")
	DUI:Set(ADDON, "winHeight", 600)
	T.eq(#forgot, 2, "a setting that isn't the route's: kept")
	DUI:Set(ADDON, "routeAlts", true)
	DUI:Set(ADDON, "routeGather", false)
	T.eq(row.disabled(Raw), true, "Gather It Yourself off again: grayed")
	T.eq(ns.Get("routeAlts"), true, "its own value kept")
end)

-- The look's four rows (Core.lua): what they show comes from ns.Get, so the start look shows as on while nothing is saved.
-- (Modules and WindowPreview.lua aren't loaded here: test_lookdefault.lua has the switches with them.)
-- FAULT: a row without its get (the raw false is shown), or a set that skips ns.Set (lookPicked not written).
T.case("the look's rows: the start look shown, nothing saved by reading, the first change marks it picked", function()
	local function Start()
		Fresh()
		Load()
		DUI:Set(ADDON, "window", "recipes")
	end
	Start()
	local rows = {}
	for _, key in ipairs({ "cardLook", "newLayout", "cardStyle", "blizzardLayout" }) do
		local row = Row(key)
		T.ok(row ~= nil, key .. ": on the page")
		T.ok(type(row.get) == "function" and type(row.set) == "function", key .. ": its own get and set")
		T.ok(type(row.saves) == "table" and row.saves[1] == ADDON and row.saves[2] == key, key .. ": says what it saves")
		T.ok(not row.label:find("Preview", 1, true), key .. ": no preview any more")
		T.eq(row.disabled(Raw), false, key .. ": free in the start look")
		rows[key] = row
	end
	T.eq(rows.cardLook.get(), true, "Card Look: on")
	T.eq(rows.newLayout.get(), true, "New Layout: on")
	T.eq(rows.cardStyle.get(), "standard", "Card Style: Standard")
	T.eq(rows.blizzardLayout.get(), false, "Blizzard Layout: off")
	T.eq(rows.cardLook.default(), true, "Reset Page: Card Look on")
	T.eq(rows.newLayout.default, nil, "New Layout has no default of its own: it goes with Card Look")
	T.eq(rows.cardStyle.default(), "standard", "Card Style back to Standard")
	T.eq(rows.blizzardLayout.default(), false, "Blizzard Layout back off")
	for _, key in ipairs({ "cardLook", "newLayout", "cardStyle", "blizzardLayout", "lookPicked" }) do
		T.eq(saved[ADDON .. "." .. key], nil, key .. ": not written by reading")
	end
	T.ok(module.defaults.cardLook ~= true and module.defaults.newLayout == false, "the saved defaults stay off (New Layout alone is told from the start look by them)")
	T.eq(Row("detailsDefault").disabled(Raw), true, "Open Details by Default: grayed, Card Look has its details open")
	T.eq(Row("cardMaterials").disabled(Raw), true, "Materials View: grayed in Standard")

	rows.cardLook.set(false)
	T.eq(rows.cardLook.get(), false, "Card Look off: off")
	T.eq(ns.Get("lookPicked"), true, "and picked, so it stays off")
	T.eq(rows.cardStyle.disabled(Raw), true, "Card Style: grayed")

	Start()
	Row("newLayout").set(false)
	T.eq(Row("newLayout").get(), false, "New Layout off: off")
	T.eq(ns.Get("lookPicked"), true, "and picked")

	Start()
	Row("cardStyle").set("bold")
	T.eq(Row("cardStyle").get(), "bold", "Card Style: Bold")
	T.ok(Row("cardLook").get() == true and Row("newLayout").get() == true, "Card Look stays on")
	T.eq(Row("cardMaterials").disabled(Raw), false, "Materials View: free")

	Start()
	Row("blizzardLayout").set(true)
	T.eq(Row("blizzardLayout").get(), true, "Blizzard Layout: on")
	T.ok(Row("cardLook").get() == false and Row("newLayout").get() == false, "Card Look and New Layout off with it")
	Row("blizzardLayout").set(false)
	T.ok(Row("blizzardLayout").get() == false and Row("cardLook").get() == false and Row("newLayout").get() == false,
		"off again: the compact window, not the start look")
end)

T.case("the credits name Pinno's permission; ForeverDB's line stays word for word", function()
	Fresh()
	Load()
	local text
	for _, r in ipairs(Rows()) do
		if r.item.type == "text" and type(r.item.label) == "function" then text = r.item.label() end
	end
	T.ok(text and text:find("Professionally Lost by PinnoWasHere", 1, true), "Pinno and Professionally Lost named")
	T.ok(text:find("permission (2026-12-04)", 1, true), "with the permission's date")
	T.ok(text:find("Data from ForeverDB.net (https://foreverdb.net).", 1, true), "ForeverDB.net's attribution, as it is")
end)

-- ---- 5. Its gathering finds (GatherFinds.lua's F.ImportProfLost, the real file) ----------------------
-- A turned-off addon's saved variables never load: the finds come over while Professionally Lost is
-- on (R.Import at Login, R.TurnOff before it turns it off), with no gathering data loaded (Gathering.lua
-- isn't here: ns.Gathering is nil), and the account mark is set only once ProfLostDB was read.
local HINT = "Log in a character with Professionally Lost on to bring its gathering spots over."
local function WithFinds()
	ns.Store = { DB = function() return DaylightRecipesDB end, Slot = function(key)
		if type(DaylightRecipesDB[key]) ~= "table" then DaylightRecipesDB[key] = {} end
		return DaylightRecipesDB[key]
	end }
	assert(loadstring(read("GatherFinds.lua"), "@GatherFinds.lua"))(ADDON, ns)
end
local function Hints()
	local n = 0
	for _, line in ipairs(chat) do
		if line:find(HINT, 1, true) then n = n + 1 end
	end
	return n
end

T.case("finds: brought over at Login without the gathering data; once per account", function()
	Fresh()
	InstallRetiredPL()
	ProfLostDB.finds = { [1440] = { n = { ["Copper Vein"] = { 38205988, 31285808 }, Peacebloom = { 50005000 } } } }
	Load({ before = WithFinds })
	T.snapshot()
	T.eq(ns.Gathering, nil, "(no gathering data in this session)")
	Login()
	local z = DaylightRecipesDB.finds and DaylightRecipesDB.finds[1440]
	T.ok(z and z["Copper Vein"] and #z["Copper Vein"] == 2, "two Copper Vein spots, kept by name")
	T.ok(z and z.Peacebloom and z.Peacebloom[1] == 50005000, "a Peacebloom spot, as packed")
	T.eq(DaylightRecipesDB.plFindsImported, true, "done for the account")
	T.untouched("finds read only")
	T.eq(Hints(), 0, "Professionally Lost on: no hint")
	ProfLostDB.finds[1440].n.Peacebloom = { 60006000 }
	Load({ before = WithFinds })
	Login()
	T.eq(#DaylightRecipesDB.finds[1440].Peacebloom, 1, "the next login: not again")
end)

T.case("finds: Turn Off brings them over before it turns Professionally Lost off", function()
	Fresh()
	InstallRetiredPL()
	ProfLostDB.finds = { [1440] = { n = { ["Copper Vein"] = { 38205988 } } } }
	Load({ before = WithFinds })
	T.ok(ns.Retire.TurnOff(), "turned off")
	T.ok(DaylightRecipesDB.finds and DaylightRecipesDB.finds[1440]["Copper Vein"][1] == 38205988, "the spot came over")
	T.eq(GAME.disabled and GAME.disabled[1], "ProfessionallyLost@" .. GUID, "then DisableAddOn")
end)

T.case("finds: off on this character, never brought over: no account mark, one hint", function()
	Fresh()
	GAME.addons.ProfessionallyLost = true
	GAME.plEnabled = false
	Load({ before = WithFinds })
	Login()
	T.eq(DaylightRecipesDB.plFindsImported, nil, "ProfLostDB never loaded: not marked done")
	T.eq(Hints(), 1, "chat: log in a character with it on")
	Load({ before = WithFinds })
	Login()
	T.eq(Hints(), 1, "said once")
	-- A character with it on brings them over.
	InstallRetiredPL()
	ProfLostDB.finds = { [1440] = { n = { ["Copper Vein"] = { 38205988 } } } }
	Load({ before = WithFinds })
	Login()
	T.eq(DaylightRecipesDB.plFindsImported, true, "read there: marked done")
	T.eq(#DaylightRecipesDB.finds[1440]["Copper Vein"], 1, "its spot came over")
	-- Not installed: nothing said, nothing marked.
	Fresh()
	Load({ before = WithFinds })
	Login()
	T.eq(Hints(), 0, "Professionally Lost not installed: no hint")
	T.eq(DaylightRecipesDB.plFindsImported, nil, "and not marked done")
end)

Fresh()
return T.done()
