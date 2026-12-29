-- data: real
-- geometry: real
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The window's tour and the Route tour show a sample profession to everyone (Modules/TourSample.lua): on Daylight UI's real
-- code, the plugin's real window and Glowey's Recipes: Data's real tables, for a character with no profession, one with
-- professions but none open, and one with a profession open; in every look; with each Profession Window choice. What is
-- checked is what the player sees in the part a card lights: names, buttons, counts, steps. And that nothing of the sample
-- is ever in what the game saves (looked at on every card: a /reload then would write just that), in the game's calls or
-- in chat, whatever comes in the middle: the game's events, a profession opened or closed, a fight, Skip, an error.
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local Guide, L = ns.Guide, ns.L
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	if not ok then
		if #out < 60 then out[#out + 1] = "FAIL " .. tag .. (detail ~= nil and ("  [" .. tostring(detail):sub(1, 400) .. "]") or "") end
		fails[#fails + 1] = tag
	end
end
D.Motion.On = function() return false end
check("the real data is here", ns.HasData())
local function Set(key, v) D:Set("DaylightRecipes", key, v) Advance(0.3) end
local function up() return ns.Window.Shown() == true end

-- ---- the game: names, professions and an open trade skill ----
C_Spell.GetSpellName = function(id) return ns.RecipeNames[id] end
local MINE = {}          -- { name, line, skill, max }, in GetProfessions' first slots
function GetProfessions() return MINE[1] and 1 or nil, MINE[2] and 2 or nil end
function GetProfessionInfo(i)
	local p = MINE[i]
	if p then return p[1], 134071, p[3], p[4], 1, 10 * i, p[2] end
end
ProfessionsFrame = NewObj("Frame", "ProfessionsFrame", UIParent)     -- (the game's window: ours takes its place)
ProfessionsFrame:Hide()
Fire("ADDON_LOADED", "Blizzard_Professions")
local OPEN                -- the profession open in the game, or nil
local calls = {}          -- the game's trade skill calls that act
for _, name in ipairs({ "CraftRecipe", "CraftEnchant", "OpenTradeSkill", "CloseTradeSkill", "SetRecipeFavorite", "OpenRecipe" }) do
	C_TradeSkillUI[name] = function() calls[#calls + 1] = name return true end
end
local function Knows(id)
	local r = ns.Recipes[id]
	return OPEN ~= nil and r ~= nil and r[1] == OPEN[2] and r[2][1] <= OPEN[3] and not r[5]
end
C_TradeSkillUI.GetBaseProfessionInfo = function()
	if not OPEN then return { professionID = 0, professionName = "", skillLevel = 0, maxSkillLevel = 0 } end
	return { professionID = OPEN[2], professionName = OPEN[1], skillLevel = OPEN[3], maxSkillLevel = OPEN[4] }
end
C_TradeSkillUI.GetAllRecipeIDs = function()
	local t = {}
	for id in pairs(ns.Recipes) do if Knows(id) then t[#t + 1] = id end end
	table.sort(t)
	return t
end
C_TradeSkillUI.GetRecipeInfo = function(id)
	if not Knows(id) then return nil end
	return { recipeID = id, name = ns.RecipeNames[id], learned = true, relativeDifficulty = 1, canSkillUp = true, numSkillUps = 1,
		categoryID = ns.Recipes[id][6] or 0, disabled = false, favorite = false }
end
C_TradeSkillUI.GetCraftableCount = function() return 0 end
C_TradeSkillUI.IsTradeSkillLinked = function() return false end
local function OpenGame(p)
	OPEN = p
	Fire("TRADE_SKILL_SHOW")
	Advance(0.5)
end
local function CloseGame()
	if not OPEN then return end
	OPEN = nil
	Fire("TRADE_SKILL_CLOSE")
	Advance(0.5)
end

-- ---- what the player sees ----
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Read(f, t)
	if f.__kind == "FontString" then
		if f:IsVisible() then t[#t + 1] = plain(f:GetText()) end
		return t
	end
	if not f:IsVisible() then return t end
	for _, r in ipairs(f.__regions) do
		if r.__kind == "FontString" and r:IsShown() and (r:GetText() or "") ~= "" then t[#t + 1] = plain(r:GetText()) end
	end
	for _, k in ipairs(f.__kids) do Read(k, t) end
	return t
end
local function Seen(f) return f and table.concat(Read(f, {}), "\n") or "" end
-- The words in what the card on show lights.
local steps = {}
for _, id in ipairs({ "window", "route" }) do
	for _, step in ipairs(Guide.Tour(id).steps) do steps[id .. step.title] = step end
end
local function Lit(id, title)
	local step = steps[id .. title]
	local got = step and step.part and step.part()
	if type(got) ~= "table" then return nil end
	if got.__kind then return Seen(got) end
	local t = {}
	for i = 1, 4 do if got[i] then t[#t + 1] = Seen(got[i]) end end
	return table.concat(t, "\n")
end
local function Has(text, ...)
	for _, word in ipairs({ ... }) do
		if not (text and text:find(word, 1, true)) then return false end
	end
	return true
end
-- Skinning's camping items: not loaded yet when their page is drawn (LATE.on), named by the game after.
local LATE = { on = true, ids = { 279979, 279969, 279938 }, is = {} }
for _, id in ipairs(LATE.ids) do LATE.is[id] = true end
for _, call in ipairs({ "GetItemNameByID", "GetItemInfo", "IsItemDataCachedByID" }) do
	local was = C_Item[call]
	C_Item[call] = function(id, ...)
		if LATE.is[id] then
			if call == "IsItemDataCachedByID" then return not LATE.on end
			if LATE.on then return nil end
			if call == "GetItemInfo" then return "Late " .. id, "item:" .. id, 1, 1, 1, "", "", 1, "", 134400 end
			return "Late " .. id
		end
		if was then return was(id, ...) end
	end
end
local SENTENCE = "Sample profession, shown for the tour only."
local NONE = "Open a profession from the title bar"
local PICK, KIT = ns.RecipeNames[2166], ns.RecipeNames[2165]
-- What each card's lit part must show.
local MUST = {
	["window" .. L["Professions"]] = function(name, text, look)
		-- (The Blizzard Layout: its tabs are pictures; the skill is on the rank bar.)
		local all = Seen(ns.Win.win)
		check(name .. ": the sample's skill", Has(all, "125") and Has(all, "150"), all)
		if look ~= "Blizzard Layout" then check(name .. ": something is lit", text ~= nil, text) end
	end,
	["window" .. L["Recipes"]] = function(name, text)
		check(name .. ": recipes by name", Has(text, PICK, KIT), text)
		check(name .. ": favorites", Has(text, L["Favorites"]), text)
	end,
	["window" .. L["Crafting"]] = function(name, text, look)
		check(name .. ": the buttons", Has(text, L["Create"], L["Queue"]) and (Has(text, "2") or look == "Blizzard Layout"), text)
	end,
	["window" .. L["The Recipe"]] = function(name, text)
		check(name .. ": the picked recipe", Has(text, PICK, L["Chance of Skill Up"]), text)
	end,
	["window" .. L["Details"]] = function(name, text)
		check(name .. ": the picked recipe's line", Has(text, "%"), text)
	end,
	["window" .. L["Queue"]] = function(name, text)
		check(name .. ": entries", Has(text, KIT, ns.RecipeNames[3763], ns.RecipeNames[2167]), text)
	end,
	["window" .. L["To Learn"]] = function(name, text)
		check(name .. ": recipes not known", Has(text, ns.RecipeNames[3770]) or Has(text, "Not Known"), text)
		-- (2149 Handstitched Leather Boots, 2152 Light Armor Kit: every leatherworker starts with them. Owner's screenshot, 2026-12-29.)
		check(name .. ": no recipe the profession starts with", not Has(text, L["With the Profession"]), text)
		local all = Seen(ns.Win.win)
		check(name .. ": a recipe is picked", not Has(all, L["Pick a recipe."]), all)
	end,
	["window" .. L["Camping"]] = function(name, text)
		check(name .. ": its items", Has(text, "Leatherworking", "Skinning"), text)
		-- (Three names the game sends late, as on the owner's screenshot: there once they came.)
		LATE.on = false
		for _, id in ipairs(LATE.ids) do Fire("ITEM_DATA_LOAD_RESULT", id, true) end
		Advance(1)
		local after = Lit("window", L["Camping"])
		check(name .. ": names that came late", not after:find("Item %d%d%d"), after)
		LATE.on = true
	end,
	["route" .. L["Route"]] = function(name, text) check(name .. ": a step", Has(text, "Crafts"), text) end,
	["route" .. L["The Steps"]] = function(name, text) check(name .. ": steps", Has(text, "Skill 125", "Crafts"), text) end,
	["route" .. L["Estimates"]] = function(name, text) check(name .. ": the totals", Has(text, "300"), text) end,
}

-- ---- what is saved ----
local function Dump(t, skip)
	local seen, keys = {}, {}
	for k in pairs(t) do if k ~= "bagsAt" and k ~= "at" and not (skip and skip[k]) then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for _, k in ipairs(keys) do
		local v = t[k]
		seen[#seen + 1] = tostring(k) .. "=" .. (type(v) == "table" and "{" .. Dump(v) .. "}" or tostring(v))
	end
	return table.concat(seen, ";")
end
-- (guide: which tours were taken, by the guide itself. at, bagsAt: when the player's own were last read.)
local function Saved() return Dump(DaylightRecipesDB, { guide = true }) end
local function State() return Dump(ns.state) end
local function Differ(a, b)
	for i = 1, math.min(#a, #b) do if a:byte(i) ~= b:byte(i) then return a:sub(math.max(1, i - 60), i + 40) .. " >> " .. b:sub(math.max(1, i - 60), i + 40) end end
	return #a .. " / " .. #b
end

local function Burst()
	for _, e in ipairs({ "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "PLAYER_EQUIPMENT_CHANGED" }) do Fire(e) end
	Fire("BAG_UPDATE", 0)
	Advance(0.5)
end

local function Walk(id, name, look, each)
	local saved, state, chat = Saved(), State(), #CHAT
	calls = {}
	check(name .. ": it starts", Guide.Run(id, false) == true)
	Advance(1.5)
	local n, told = 0, false
	for _ = 1, 30 do
		if not Guide.Running() then break end
		n = n + 1
		local c = Guide._Card()
		local title = plain(c.title:GetText())
		local tag = name .. " / " .. title
		if each then each(n, title) end
		told = told or Has(plain(c.text:GetText()), SENTENCE)
		local all = Seen(ns.Win.win)
		check(tag .. ": no empty window", up() and not all:find(NONE, 1, true), all)
		check(tag .. ": marked as a sample", Has(all, "Sample Profession"), all)
		if MUST[id .. title] then MUST[id .. title](tag, Lit(id, title), look) end
		local now = Saved()
		check(tag .. ": nothing of it is saved", now == saved, now ~= saved and Differ(saved, now))
		check(tag .. ": the open profession is the player's", State() == state, State())
		Guide.Next()
		Advance(1.2)
	end
	check(name .. ": it ends", not Guide.Running())
	check(name .. ": the player is told it is a sample", told)
	Advance(0.5)
	local now = Saved()
	check(name .. ": saved data as before", now == saved, now ~= saved and Differ(saved, now))
	check(name .. ": the open profession as before", State() == state, State())
	check(name .. ": the game was asked for nothing", #calls == 0, table.concat(calls, ", "))
	check(name .. ": nothing in chat", #CHAT == chat, CHAT[#CHAT])
	check(name .. ": no tag left", not Has(Seen(ns.Win.win), "Sample Profession"))
	return n
end

-- (lookTaken: with no look ever picked, Card Look is the default. Core.lua's Picked)
local LOOKS = {
	{ "Card Look", { { "blizzardLayout", false }, { "newLayout", true }, { "cardLook", true }, { "cardStyle", "standard" } } },
	{ "Card Look, bold", { { "blizzardLayout", false }, { "newLayout", true }, { "cardLook", true }, { "cardStyle", "bold" } } },
	{ "New Layout", { { "blizzardLayout", false }, { "cardLook", false }, { "newLayout", true } } },
	{ "Compact", { { "blizzardLayout", false }, { "cardLook", false }, { "newLayout", false } } },
	{ "Blizzard Layout", { { "cardLook", false }, { "newLayout", false }, { "blizzardLayout", true } } },
}
Set("lookTaken", true)
local TAILOR, ENCHANTER, MINER = { "Tailoring", 197, 60, 75 }, { "Enchanting", 333, 20, 75 }, { "Mining", 186, 40, 75 }
local WHO = {
	{ "no profession", {} },
	{ "professions, none open", { ENCHANTER, MINER } },
	{ "one open", { TAILOR, ENCHANTER }, TAILOR },
}
-- Prices with a history, and an alt who is a leatherworker, so the sample has the player's own records beside it.
do
	local house = ns.Store.RealmKey()
	local book, history, today = ns.Store.PriceBook(), ns.Store.HistoryBook(house), math.floor(time() / 86400)
	for item, copper in pairs({ [2319] = 220, [4235] = 900, [4304] = 700, [2318] = 90, [2314] = 1500 }) do
		book.items[item] = { copper, time() - 3600, 40 }
		history[item] = { today - 2, copper + 10, 20, 1, today - 1, copper, 40, 1 }
	end
	local me = ns.Store.Char()
	DaylightRecipesDB.chars["Player-1-00000002"] = { name = "Mira", named = true, realm = me.realm, faction = me.faction, rules = me.rules,
		class = "MAGE", level = 40, prof = { [165] = { skill = 200, max = 225, at = time() } }, known = { [165] = { [2166] = true, [3770] = true } },
		bags = { [2319] = 5 }, bank = { [2318] = 8 }, mail = {}, queue = {} }
	ns.Store.version = ns.Store.version + 1
	Advance(0.5)
end

-- (What the addon makes in its saved table the first time each page draws, all empty: made now, so the comparisons below
-- are of what a tour does.)
Set("window", "recipes")
MINE = { TAILOR, ENCHANTER }
Fire("SKILL_LINES_CHANGED")
OpenGame(TAILOR)
check("a profession opened shows the window", up())
for _, tab in ipairs({ "queue", "missing", "route", "recipes" }) do ns.Window.SetTab(tab) Advance(0.5) end
Burst()
CloseGame()
for _, who in ipairs(WHO) do
	for _, window in ipairs(who[3] and { "recipes" } or { "recipes", "pane", "game" }) do
		for _, look in ipairs(LOOKS) do
			MINE = who[2]
			Fire("SKILL_LINES_CHANGED")
			for _, kv in ipairs(look[2]) do Set(kv[1], kv[2]) end
			Set("window", window)
			local name = who[1] .. ", " .. window .. ", " .. look[1]
			if who[3] then
				OpenGame(who[3])
				Advance(0.5)
				ns.Window.SetTab("recipes")
				ns.Window.Select(2387)
				Advance(0.5)
			end
			local before, was = Seen(ns.Win.win), up()
			Walk("window", name, look[1], function(n)
				if n == 2 or n == 5 then Burst() end
				check(name .. ": the look is on", (ns.Look.On() == true) == (window == "recipes" and look[1]:find("Card") ~= nil)
					and (ns.Win.Lay.Active() == true) == (look[1] == "Blizzard Layout"))
			end)
			check(name .. ": the window is as it was, up or not", up() == was)
			if who[3] then check(name .. ": the player's page is back", Seen(ns.Win.win) == before, Differ(before, Seen(ns.Win.win))) end
			Walk("route", name .. ", route", look[1], function(n) if n == 2 then Burst() end end)
			if who[3] then
				check(name .. ", route: the player's page is back", Seen(ns.Win.win) == before, Differ(before, Seen(ns.Win.win)))
				CloseGame()
			end
			if ns.Win.win then ns.Win.win:Hide() end
			Advance(0.5)
		end
	end
end

-- ---- in the middle of it ----
Set("window", "recipes")
MINE = { TAILOR, ENCHANTER }
Fire("SKILL_LINES_CHANGED")
Advance(0.5)
local function Begin(id)
	check("starts", Guide.Run(id or "window", false) == true)
	Advance(1.5)
	Guide.Next()
	Advance(1.2)
end

-- Presses that come past the tour's layer (key bindings, macros): nothing happens.
do
	local saved, chat = Saved(), #CHAT
	calls = {}
	Begin()
	ns.Craft.Make(2166, 1)
	ns.Craft.Make(2387, 1)
	ns.Queue.Add(2387, 3)
	ns.Queue.Clear()
	ns.Shelves.SetFavorite(2166, true)
	ns.Window.OpenProfession(197, 197)
	ns.Window.OpenRecipe(197, 2387)
	ns.Window.LinkOpen()
	ns.Window.Toggle()
	ns.Window.Unlearn({ line = 197, game = 197, name = "Tailoring" })
	ns.Route.Queue(165)
	ns.Win.craftBar.make:GetScript("OnClick")(ns.Win.craftBar.make)
	ns.Win.craftBar.queue:GetScript("OnClick")(ns.Win.craftBar.queue)
	Advance(1)
	check("guard: the game is asked for nothing", #calls == 0, table.concat(calls, ", "))
	check("guard: nothing is saved", Saved() == saved, Differ(saved, Saved()))
	check("guard: nothing in chat", #CHAT == chat, CHAT[#CHAT])
	check("guard: the window is still up", up())
	Guide.Skip()
	Advance(1)
	check("skip: nothing is saved", Saved() == saved, Differ(saved, Saved()))
	check("skip: closed again, as before", not up())
	ns.Queue.Add(2387, 3)
	check("after the tour the queue takes entries again", ns.Queue.Count() == 1, ns.Queue.Count())
	ns.Queue.Clear()
end

-- A profession opened in the middle: the tour goes on, and the player's own shows once it ends.
do
	Begin()
	OpenGame(TAILOR)
	check("opened meanwhile: the sample stays", Has(Seen(ns.Win.win), PICK))
	check("opened meanwhile: the player's own is what is open", ns.state.line == 197 and ns.state.mode == "win", ns.state.line)
	local c = ns.Store.Char()
	check("opened meanwhile: its own skill is saved", c.prof[197] and c.prof[197].skill == 60 and c.prof[165] == nil and c.known[165] == nil)
	Guide.Skip()
	Advance(1)
	check("opened meanwhile: it shows after the tour", up() and Has(Seen(ns.Win.win), ns.RecipeNames[2387]) and not Has(Seen(ns.Win.win), PICK), Seen(ns.Win.win))
	-- Closed in the middle: the window goes with it, at the tour's end.
	Begin()
	CloseGame()
	check("closed meanwhile: the sample stays", up() and Has(Seen(ns.Win.win), PICK))
	Guide.Skip()
	Advance(1)
	check("closed meanwhile: closed after the tour", not up())
end

-- A search typed, a page scrolled and a count typed before the tour are there after it.
do
	OpenGame(TAILOR)
	ns.Window.Select(2387)
	ns.Win.search:SetText("linen")
	local typed = ns.Win.search:GetScript("OnTextChanged")
	if typed then typed(ns.Win.search, true) end
	ns.Win.craftBar.count:SetText("7")
	Advance(1)
	local before = Seen(ns.Win.win)
	Guide.Run("window", false)
	Advance(1.5)
	check("typed: the sample's list is whole", Has(Seen(ns.Win.list), PICK, KIT), Seen(ns.Win.list))
	for _ = 1, 30 do if not Guide.Running() then break end Guide.Next() Advance(1.2) end
	check("typed: the search is back", ns.Win.search:GetText() == "linen", ns.Win.search:GetText())
	check("typed: the count is back", ns.Win.craftBar.count:GetText() == "7", ns.Win.craftBar.count:GetText())
	check("typed: the same page", Seen(ns.Win.win) == before, Differ(before, Seen(ns.Win.win)))
	ns.Win.search:SetText("")
	if typed then typed(ns.Win.search, true) end
	Advance(1)
	CloseGame()
end

-- A fight in the middle ends the tour (Guide.lua): the window goes, and nothing of the sample stays.
do
	local saved, state = Saved(), State()
	Begin()
	COMBAT = true
	Fire("PLAYER_REGEN_DISABLED")
	Advance(0.5)
	check("fight: the tour and the window are gone", not up() and not Guide.Running())
	check("fight: nothing is saved", Saved() == saved and State() == state, Differ(saved, Saved()))
	COMBAT = false
	Fire("PLAYER_REGEN_ENABLED")
	Advance(0.5)
	check("after the fight: the title bar has the player's own professions", #ns.Window.MyProfessions() == 2 and ns.Window.MyProfessions()[1].line == 197)
	ns.Queue.Add(2387, 1)
	check("after the fight: the queue takes entries", ns.Queue.Count() == 1)
	ns.Queue.Clear()
end

-- An error in a draw, and in a step: the player's own is back at once.
do
	local saved, state, n = Saved(), State(), #ERRORS
	Begin()
	local paint = ns.WinList.PaintCraftBar
	ns.WinList.PaintCraftBar = function() error("test") end
	pcall(ns.Window.Render)
	check("error: nothing of the sample is left in place", Saved() == saved and State() == state, Differ(saved, Saved()))
	ns.WinList.PaintCraftBar = paint
	Guide.Skip()
	Advance(1)
	check("error: as before after the tour", Saved() == saved and State() == state)
	for i = #ERRORS, n + 1, -1 do if ERRORS[i]:find("test", 1, true) then table.remove(ERRORS, i) end end
end

-- The Docked Pane out beside Daylight UI's window: its Route tab shows the sample's route, and then the player's page again.
do
	Set("window", "pane")
	DaylightRecipesDB.folded = nil
	local host = D.Craft.Window.frame or D.Craft.Window.Build(D:GetModule("Professions"))
	pcall(D.Win.Open, host)
	Advance(1)
	ns.state.mode = "dui"
	ns.Pane.Render()
	Advance(1)
	local root = ns.Pane.Root()
	local before, saved, state = Seen(root), Saved(), State()
	Guide.Run("route", false)
	Advance(1.5)
	for i = 1, 3 do
		local text = Seen(root)
		check("pane, card " .. i .. ": a route", Has(text, "Skill 125", "Crafts"), text)
		check("pane, card " .. i .. ": marked as a sample", Has(text, "Sample Profession"))
		check("pane, card " .. i .. ": nothing is saved", Saved() == saved and State() == state, Differ(saved, Saved()))
		Guide.Next()
		Advance(1.2)
	end
	Guide.Skip()
	Advance(1)
	check("pane: the player's page is back", Seen(root) == before, Differ(before, Seen(root)))
	check("pane: nothing is saved", Saved() == saved and State() == state)
	pcall(D.Win.Close, host)
	ns.state.mode = nil
	Set("window", "recipes")
end

-- What's New's tours of this window: their targets are there with nothing open.
do
	MINE = {}
	Fire("SKILL_LINES_CHANGED")
	Advance(0.5)
	local saved = Saved()
	for _, t in ipairs({ { "WhatsNewTour51", 2 }, { "WhatsNewTour57", 3 } }) do
		Guide.AddTour("test-" .. t[1], ns[t[1]])
		Guide.Run("test-" .. t[1], false)
		Advance(2)
		local n = 0
		for _ = 1, 20 do
			if not Guide.Running() then break end
			n = n + 1
			check(t[1] .. ": no empty window", not Seen(ns.Win.win):find(NONE, 1, true))
			Guide.Next()
			Advance(2)
		end
		check(t[1] .. ": its cards show", n >= t[2], n)
		check(t[1] .. ": nothing is saved", Saved() == saved, Differ(saved, Saved()))
	end
end

-- The route's solve is spread over frames: no frame takes long.
do
	local clock, NOWMS = os.clock, debugprofilestop
	debugprofilestop = function() return clock() * 1000 end
	ns.Calc.Forget()
	local worst, frames = 0, 0
	Guide.Run("route", false)
	for _ = 1, 400 do
		local t = clock()
		Advance(0.01, 0.01)
		worst = math.max(worst, (clock() - t) * 1000)
		frames = frames + 1
	end
	Advance(1)
	check("solve: the route is there", Has(Seen(ns.Win.win), "Skill 125", "Crafts"), Seen(ns.Win.win))
	out[#out + 1] = string.format("route tour from cold: worst frame %.0f ms of %d", worst, frames)
	Guide.Skip()
	Advance(1)
	debugprofilestop = NOWMS
end

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 600) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #errs, table.concat(errs, "\n--\n", 1, math.min(#errs, 5)))
