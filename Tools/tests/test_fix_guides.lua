-- Regressions for CLAUDE_TEAM/NEXT_FIXES.md, after 5.8.0: the guide, the saved gathering skills and the profit question.
--   L1  Start Tour behind another guide, Daylight UI's setup window or a fight: it is said, and the tour comes after it
--   L2  Daylight UI's question box (DaylightUIAsk) holds What's New up
--   L6  the profit question is marked asked only once its box shows
--   L5  an empty list of professions leaves the saved gathering skills as they are
-- Real: Guide.lua, Pages.lua, Pane.lua, Store.lua, Prices.lua, each loaded into a table of its own.
-- Each part leaves its stand-ins behind for the next, which sets its own: their order counts.
-- "FAULT": a one-line break the case catches; "(guard)": passes on 5.8.0 too.
-- luacheck: no global
local FIGHT = false
function InCombatLockdown() return FIGHT end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local function Load(file, ns) assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", ns) end

-- ---- L1, L2: the guide ---------------------------------------------------------------------------------------
NS.API.Fade = function(region, alpha) region.fadedTo = alpha end
NS.API.MainButton = function() return true end
DaylightUI = { API = NS.API, Set = function(_, _, key, value) GAME.settings[key] = value end, Get = function() return true end }
DaylightRecipesDB = { guide = { welcomed = true, newsSeen = "1.0.0", tours = {} }, chars = {} }

local own = setmetatable({}, { __index = NS })
Load("Guide.lua", own)
local Guide = own.Guide
local NEWS = {
	{ version = "2.0.0", lines = { "Thing one." }, tour = { { title = "New", text = "A card." } } },
	{ version = "1.0.0", lines = { "Old thing." } },
}
Guide.Setup({ name = "Test", db = function() return DaylightRecipesDB end, tour = "main", news = NEWS })
Guide.AddTour("main", { steps = { { title = "Main", text = "Main." } } })
Fire("ADDON_LOADED", "DaylightRecipes")

local function Note()
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "title") and rawget(o, "other") then return o end
	end
end
local function NoteUp() local n = Note() return n ~= nil and n:IsShown() end
local function Reset()
	FIGHT = false
	T.run(60)
	if Guide.Running() then Guide.Close() end
	if NoteUp() then Note():Hide() end
	DaylightRecipesDB.guide.newsSeen = "1.0.0"
	CHAT = {}
end

local CLOSES, FIGHTS = "Test: The tour starts when this guide closes.", "Test: The tour waits until the fight ends."
local window
local HELD = {
	{ what = "another guide", line = CLOSES, hold = function() DaylightGuides.Other = true end,
		free = function() DaylightGuides.Other = nil Fire("GLOBAL_MOUSE_UP") end },
	{ what = "Daylight UI's setup window", line = CLOSES,
		hold = function()
			window = window or NewObj("Frame", "DaylightUIInstaller")
			window:Show()
		end,
		free = function() window:Hide() end },
	{ what = "a fight", line = FIGHTS, hold = function() FIGHT = true end, free = function() FIGHT = false Fire("PLAYER_REGEN_ENABLED") end },
}

-- FAULT: `Guide.Run(tour, false)` alone behind the button: nothing happens, now or later.
for _, h in ipairs(HELD) do
	T.case("L1 Start Tour behind " .. h.what .. ": said once, and the tour comes once that is over", function()
		Reset()
		Guide.News(true)
		T.eq(Note().main.text:GetText(), "Start Tour", "(the note offers it)")
		h.hold()
		Note().main:Click()
		T.run(30)
		T.eq(Guide.Running(), false, "no tour yet")
		T.eq(table.concat(CHAT, "\n"), h.line, "the player is told, once")
		h.free()
		T.run(1)
		T.eq(Guide.Running(), true, "over: the tour")
		T.eq(Guide._Card().title:GetText(), "New", "What's New's own")
		Guide.Close()
		T.run(700)
		T.eq(Guide.Running(), false, "once")
	end)
end

-- FAULT: the line in the fight alone ("waits until the fight ends"), with nothing that waits.
T.case("L1 Retake Tour in a fight: said once, and the tour comes after it", function()
	Reset()
	local tour = NEWS[1].tour
	NEWS[1].tour = nil
	local ok, err = pcall(function()
		Guide.News(true)
		T.eq(Note().other.text:GetText(), "Retake Tour", "(the note offers it)")
		FIGHT = true
		Note().other:Click()
		T.run(30)
		T.eq(Guide.Running(), false, "no tour in the fight")
		T.eq(table.concat(CHAT, "\n"), FIGHTS, "the player is told, once")
		FIGHT = false
		Fire("PLAYER_REGEN_ENABLED")
		T.run(1)
		T.eq(Guide.Running(), true, "over: the tour")
		T.eq(Guide._Card().title:GetText(), "Main", "the plugin's own")
		Guide.Close()
	end)
	NEWS[1].tour = tour
	if not ok then error(err, 0) end
end)

-- FAULT: a wait without an end: a tour out of nowhere, long after the press.
T.case("L1 (guard) held for over ten minutes: the tour no longer comes", function()
	Reset()
	Guide.News(true)
	DaylightGuides.Other = true
	Note().main:Click()
	T.run(700)
	DaylightGuides.Other = nil
	Fire("GLOBAL_MOUSE_UP")
	T.run(5)
	T.eq(Guide.Running(), false, "none")
end)

-- FAULT: "DaylightUIAsk" missing from the windows asked for (the note over the question), or from those whose closing wakes the wait.
T.case("L2 Daylight UI's question is up at login: What's New waits, and comes as it closes", function()
	Reset()
	local ask = NewObj("Frame", "DaylightUIAsk")
	local ok, err = pcall(function()
		Fire("PLAYER_LOGIN")
		T.run(30)
		T.eq(NoteUp(), false, "not over the question")
		T.eq(DaylightRecipesDB.guide.newsSeen, "1.0.0", "nor taken for read")
		ask:Hide()
		T.run(0.05)
		T.eq(NoteUp(), true, "a frame after it closes")
		T.eq(DaylightRecipesDB.guide.newsSeen, "2.0.0", "and read")
	end)
	DaylightUIAsk = nil
	if NoteUp() then Note():Hide() end
	if not ok then error(err, 0) end
end)

-- ---- L6: the profit question -----------------------------------------------------------------------------------
-- FAULT: `db.duiProfitAsked = true` before StaticPopup_Show, or without asking what it answers.
T.case("L6 the game shows no box: the profit question isn't marked asked, its hold is let go, and it comes another time", function()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	GameTooltip, StaticPopupDialogs = Any, {}
	DaylightGuides, DaylightUIInstaller = nil, nil
	DaylightRecipesDB = {}
	C_AddOns.GetAddOnMetadata = function(addon, field) if addon == "DaylightUI" and field == "Version" then return "2.1.2" end end
	DaylightUI = { AuctionPrices = { Item = function() end, CUT = 0.05 }, Set = function() end }
	local asked, box, holds = 0, nil, {}
	function StaticPopup_Show(name)
		if name == "DAYLIGHTRECIPES_DUI_PROFIT" then asked = asked + 1 end
		return box
	end
	local ns = { ok = true, state = { mode = "dui", recipe = 1 }, L = setmetatable({}, { __index = function(_, k) return k end }),
		Plural = function(_, one) return one end, me = Any, DUI = DaylightUI, Doc = Any, Calc = Any,
		Get = function(path) if path == "duiProfit" then return true end end,
		API = setmetatable({ IsModuleEnabled = function(name) return name == "Professions" end,
			GetSetting = function(scope, path) if scope == "Professions" and path == "profit" then return true end end },
			{ __index = function() return Any end }),
		Guide = { Busy = function() return next(holds) ~= nil end, Welcoming = function() return false end,
			Hold = function(key, on) holds[key] = on and true or nil end, Offer = function() end },
		Retire = { Due = function() return false end },
		Sources = { Due = function() return false end, External = function() return nil end } }
	setmetatable(ns, { __index = function() return Any end })
	Load("Pages.lua", ns)
	Load("Pane.lua", ns)
	T.eq(ns.Pane.ProfitApplies(), true, "(there is something to ask)")
	ns.Pane.AskProfit()
	T.run(1.5)
	T.eq(asked, 1, "(the game was asked for the box)")
	T.eq(DaylightRecipesDB.duiProfitAsked, nil, "none shown: not marked asked")
	T.eq(holds.profit, nil, "and nothing held up for it")
	box = {}
	ns.Pane.AskProfit()
	T.run(1.5)
	T.eq(asked, 2, "asked another time")
	T.eq(DaylightRecipesDB.duiProfitAsked, true, "its box shows: marked")
	T.eq(holds.profit, true, "and held while it is up")
	ns.Pane.AskProfit()
	T.run(1.5)
	T.eq(asked, 2, "never again")
end)

-- ---- L5: the saved gathering skills ----------------------------------------------------------------------------
-- The game's list of professions: { name, skill, most, line } each.
local LIST = {}
local function Skilled(character)
	GetCurrentRegion = function() return 1 end
	RegionalUniqueNamesEnabled = function() return true end
	C_GameRules = { IsGameRuleActive = function() return false end }
	Enum = Enum or {}
	Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
	GetRealmName = function() return "" end
	UnitGUID = function() return "Player-6800-0000AAAA" end
	UnitName = function() return "Moo" end
	UnitClass = function() return "Mage", "MAGE" end
	UnitFactionGroup = function() return "Horde" end
	GetProfessions = function()
		local out = {}
		for i = 1, #LIST do out[i] = i end
		return unpack(out)
	end
	GetProfessionInfo = function(i) local p = LIST[i] return p[1], 1, p[2], p[3], 0, 0, p[4] end
	DaylightRecipesDB = nil
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), Recipes = {}, state = {},
		Faction = function() return "H" end, Get = function(key) if key == "useAH" then return true end end,
		ShowingPlan = function() return false end, Print = function() end }
	local frames, plain = {}, CreateFrame
	CreateFrame = function(...)
		local f = plain(...)
		frames[#frames + 1] = f
		return f
	end
	local ok, err = pcall(function()
		LoadGloweyLib(ns)
		Load("Store.lua", ns)
		Load("Prices.lua", ns)
		if character then Load("Character.lua", ns) end
	end)
	CreateFrame = plain
	if not ok then error(err, 0) end
	for _, f in ipairs(frames) do
		local on = f:GetScript("OnEvent")
		if on then on(f, "PLAYER_LOGIN") end
	end
	return ns.Store, ns.Character
end
local FISHING, MINING, COOKING = { "Fishing", 40, 75, 356 }, { "Mining", 12, 75, 186 }, { "Cooking", 20, 75, 185 }

-- FAULT: `c.gather = now` whatever was read: at a login the list can still be empty, and every alt's view loses the skills.
T.case("L5 an empty list of professions: the saved gathering skills stay", function()
	local S = Skilled()
	LIST = { FISHING, MINING }
	S.SaveGathering()
	local c = S.Char()
	T.ok(c.gather[356] and c.gather[356].skill == 40 and c.gather[186] and c.gather[186].skill == 12, "(both saved)")
	LIST = {}
	S.SaveGathering()
	T.ok(c.gather[356] ~= nil and c.gather[186] ~= nil, "both still there")
	T.eq(c.gather[356] and c.gather[356].skill, 40, "Fishing as it was")
end)

-- FAULT: `any = true` only for a gathering line: one that was unlearned would stay for good.
T.case("L5 (guard) a list without them: an unlearned one goes", function()
	local S = Skilled()
	LIST = { FISHING, MINING }
	S.SaveGathering()
	LIST = { COOKING, FISHING }
	S.SaveGathering()
	local c = S.Char()
	T.ok(c.gather[186] == nil and c.gather[356] ~= nil, "Mining unlearned: gone, Fishing there")
	LIST = { COOKING }
	S.SaveGathering()
	T.eq(next(c.gather), nil, "only Cooking left: no gathering skill")
end)

-- The only profession unlearned: the game's list is empty then, as at a login too early. What confirms it is WindowMenu.lua: after our
-- box's AbandonSkill, SKILL_LINES_CHANGED with the line gone from the list calls Store.ForgetProfession(line) (Forgotten), which is
-- Character.Prune. Core.lua's SaveGathering hears the same event, before it or after: no file says which.
-- FAULT: Character.Prune without c.gather: every alt's view keeps the Mining for good.
for _, first in ipairs({ "the save", "the unlearn" }) do
	T.case("L5 the only profession, Mining, unlearned (" .. first .. " hears of it first): it goes", function()
		LIST = { MINING }
		local S, Character = Skilled(true)
		S.SaveGathering()
		local c = S.Char()
		T.ok(c.gather[186] and c.gather[186].skill == 12, "(saved)")
		LIST = {}
		if first == "the save" then S.SaveGathering() end
		Character.Dispatch("SKILL_LINES_CHANGED")
		S.ForgetProfession(186)
		S.SaveGathering()
		T.eq(c.gather and c.gather[186], nil, "Mining gone")
	end)
end

-- FAULT: the repair taking an empty list for an unlearn.
T.case("L5 (guard) an empty list alone, on every event: the only profession's skill stays", function()
	LIST = { MINING }
	local S, Character = Skilled(true)
	S.SaveGathering()
	LIST = {}
	for _, event in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED" }) do
		S.SaveGathering()
		Character.Dispatch(event)
	end
	local c = S.Char()
	T.eq(c.gather and c.gather[186] and c.gather[186].skill, 12, "Mining as it was")
end)

-- FAULT: Prune clearing all of c.gather.
T.case("L5 (guard) Mining unlearned, Fishing still there: only Mining goes", function()
	LIST = { FISHING, MINING }
	local S = Skilled(true)
	S.SaveGathering()
	LIST = { FISHING }
	S.ForgetProfession(186)
	S.SaveGathering()
	local c = S.Char()
	T.ok(c.gather[186] == nil and c.gather[356] and c.gather[356].skill == 40, "Fishing as it was")
end)

GetProfessions, GetProfessionInfo = nil, nil
return T.done()
