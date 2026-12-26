-- Glowey's Recipes: Pick a Look. Three pages of sample cards (UI/StyleCards.lua draws them) in Daylight UI's setup window,
-- else in a window of our own. Contract: CLAUDE_TEAM/STYLE_PICKER_PLAN.md, its last amendment (STYLE_PICKER_FIXES.md) first.
--   Styles.Open(after)   after(), when given, is called once: right after Daylight UI's window opened (Guide.lua's wait
--                        then lasts until it is gone), as our own window closes, or at once when nothing opens
-- The picks live in memory and only Finish writes them (Commit), so closing, a fight, a reload or a logout leaves nothing
-- to undo. Card Look goes on and off through WindowPreview.lua's SetCards alone.
-- Finish is for every character. Saved: the account's picks, DaylightRecipesDB.lookPicks = { at (when), look, cardMaterials,
-- cardChance, pinnedLook }, and in each settings profile lookTaken, the `at` it last took (0: none). A login in a profile
-- with another `at` writes the picks there, once (Take). What is changed by hand later stays until the next Finish.
-- luacheck: globals DaylightRecipesDB
-- luacheck: read globals CreateFrame C_Timer geterrorhandler time
local ADDON, ns = ...
if not ns.ok then return end

local L = ns.L

local Styles = {}
ns.Styles = Styles

local WIDTH = 558           -- the page in our window, as wide as in Daylight UI's (StyleCards.lua's win.page)

local picks = {}            -- what was clicked in this run: { [field] = the card's key }
local follows = false       -- a tour follows the run in Daylight UI's window
local guide                 -- what Daylight UI was given: ShowInSetup
local page                  -- the page of ours that shows in Daylight UI's window, or the last one that did
local grids = {}            -- the cards: a grid for each page in Daylight UI's window (1 to 3), "own" for our window's page
local win                   -- our window, made when first needed
local open, at = false, 1   -- it is open, also while a fight hides it; its page
local told                  -- what is called as it closes
local asked                 -- the same for what was asked for in a fight

-- fn(...), its error reported and not raised: what comes after it still runs.
local function Safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and geterrorhandler then geterrorhandler()(err) end
	return ok
end

-- Two after()s as one, either may be nil.
local function Both(a, b)
	if not (a and b) then return a or b end
	return function()
		Safe(a)
		Safe(b)
	end
end

-- ---------------------------------------------------------------------------------------------
-- The pages
-- ---------------------------------------------------------------------------------------------

-- The setting a card is a value of. "look" is none by itself: LookOf reads it from three, Switch writes them.
local FIELD = { old = "look", new = "look", standard = "look", bold = "look", lanes = "cardMaterials", wall = "cardMaterials",
	graph = "cardChance", blocks = "cardChance", full = "pinnedLook", slim = "pinnedLook", grid = "pinnedLook" }
-- What a Finish keeps for the account (Keep), each under its name here.
local FIELDS = { "look", "cardMaterials", "cardChance", "pinnedLook" }
-- (What is drawn for a saved value no card stands for: LookMaterials.lua, LookRoad.lua, PinnedList.lua's LookNow.)
local ELSE = { cardMaterials = "lanes", cardChance = "graph", pinnedLook = "slim" }

local function Card(key, name, line, sample) return { key = key, sample = sample or key, name = name, line = line } end

-- (The look without New Layout, by the Blizzard Layout setting: Fill puts the right one first on page 1.)
local COMPACT = Card("old", L["Compact Layout"], L["Narrow window, one line per recipe."], "compact")
local BLIZZARD = Card("old", L["Blizzard Layout"], L["Laid out like the game's window, profession tabs on the left."], "blizzard")

local PAGES = {
	{ fields = { "look" }, columns = 2, title = L["Recipes Window"],
	  desc = L["Click a look. Finish, on the last page, saves the picks for all characters."],
	  list = {
		COMPACT,
		Card("new", L["New Layout"], L["Skill and source under each recipe, costs on route steps."]),
		Card("standard", L["Card Look: Standard"], L["Wide window with cards: lists and details."]),
		Card("bold", L["Card Look: Bold"], L["Wide window with cards: more color, pictures and bars."]),
	  } },
	{ fields = { "cardMaterials", "cardChance" }, columns = 2, title = L["Card Look: Bold"],
	  desc = L["Choices for Card Look: Bold. A click here picks that look too."],
	  list = {
		{ head = L["Materials View"] },
		Card("lanes", L["Lanes"], L["Grouped by source."]),
		Card("wall", L["Wall"], L["One grid of large icons."]),
		{ head = L["Chance View"] },
		Card("graph", L["Graph"], L["Drag along it to see the chance at each skill."]),
		Card("blocks", L["Blocks"], L["One block per skill point, with its chance."]),
	  } },
	{ fields = { "pinnedLook" }, columns = 3, title = L["Pinned List Look"],
	  desc = L["The queue's materials in a small window. Pop Out List or %s opens it."]:format("/recipes list"),
	  list = {
		Card("full", L["Full List"], L["Icons, amounts, costs and bars."]),
		Card("slim", L["Slim Tracker"], L["One line per material."]),
		Card("grid", L["Icon Grid"], L["Icons with the amount still needed."]),
	  } },
}

-- The page a setting's cards are on.
local PAGE = {}
for i, p in ipairs(PAGES) do
	for _, field in ipairs(p.fields) do PAGE[field] = i end
end

-- ---------------------------------------------------------------------------------------------
-- What is saved, and what this run makes of it
-- ---------------------------------------------------------------------------------------------

-- The look three settings make, as WindowPreview.lua reads them: Card Look counts only on top of New Layout.
local function LookOf(newLayout, cardLook, cardStyle)
	if newLayout ~= true then return "old" end
	if cardLook ~= true then return "new" end
	return cardStyle == "bold" and "bold" or "standard"
end

-- The card for what is saved now.
local function Now(field)
	if field == "look" then return LookOf(ns.Get("newLayout"), ns.Get("cardLook"), ns.Get("cardStyle")) end
	local v = ns.Get(field)
	return FIELD[v] == field and v or ELSE[field]
end

-- The outcome: the card clicked in this run, else the one for what is saved.
local function Chosen(field) return picks[field] or Now(field) end

local function InUse() return ns.Get("window") == "recipes" end

-- Whether page i's cards are off, as a pick there would change nothing: the look's two pages while the Recipes window isn't
-- in use.
local function Off(i) return i < 3 and not InUse() end

-- Whether page i has ticks: Bold's choices only with Bold as the outcome. With another look its cards are on all the same,
-- none ticked and none dimmed, and a click on one picks Bold with it (Fill).
local function Ticks(i) return i ~= 2 or Chosen("look") == "bold" end

-- A page whose cards are off says why.
local function Desc(i)
	if Off(i) then return L["Needs the Recipes Window, picked under Profession Window in the settings."] end
	return PAGES[i].desc
end

-- ---------------------------------------------------------------------------------------------
-- The cards
-- ---------------------------------------------------------------------------------------------

-- Page i's cards as the picks stand (Ticks). The rest are dimmed only once one of them was clicked. "Current" is what is in
-- use, so Bold's two choices have it only while Bold itself does.
local function Paint(grid, i)
	local picked, current, clicked = {}, {}, false
	for _, field in ipairs(PAGES[i].fields) do
		if Ticks(i) then
			picked[Chosen(field)] = true
			clicked = clicked or picks[field] ~= nil
		end
		if i ~= 2 or Now("look") == "bold" then current[Now(field)] = true end
	end
	grid.Set(picked, current, Off(i) and "off" or clicked and "picked" or nil)
end

-- Page i's cards into parent; place: which of our grids. The height they take, and the grid.
local function Fill(place, i, parent, width)
	local p = PAGES[i]
	if i == 1 then p.list[1] = ns.Get("blizzardLayout") == true and BLIZZARD or COMPACT end
	local grid = grids[place]
	if not grid then
		grid = ns.StyleCards.Grid(function(key)
			local field = FIELD[key]
			picks[field] = key
			-- (One of Bold's choices: Bold with it. Page 1 has that once it shows again: its Refresh, or Fill.)
			if PAGE[field] == 2 and Chosen("look") ~= "bold" then picks.look = "bold" end
			Paint(grid, PAGE[field])
		end)
		grids[place] = grid
	end
	local height = grid.Fill(parent, p.list, width, p.columns)
	Paint(grid, i)
	return height, grid
end

-- ---------------------------------------------------------------------------------------------
-- Finish
-- ---------------------------------------------------------------------------------------------

-- The account's picks; nil: none kept, or a damaged record.
local function Record()
	local r = type(DaylightRecipesDB) == "table" and DaylightRecipesDB.lookPicks
	return type(r) == "table" and type(r.at) == "number" and r.at > 0 and r or nil
end

-- Keeps out as the account's picks, what it leaves out as it was there, and gives their `at`: now, but always later than the
-- one before (two in a second, a clock set back), as a profile only asks whether it is another one.
local function Keep(out)
	local was = Record() or {}
	local r = { at = math.max(time(), (was.at or 0) + 1) }
	for _, field in ipairs(FIELDS) do r[field] = out[field] or was[field] end
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	DaylightRecipesDB.lookPicks = r
	return r.at
end

-- This profile has those picks. Written last, so after an error the next login tries again. Never on Daylight UI's unsaved
-- start profile: any write makes that one real, and its own setup guide wouldn't come any more (DaylightUI/DB.lua, Keep).
local function Mark(stamp)
	if not ns.Guide.StartProfile() then ns.Set("lookTaken", stamp) end
end

-- Another look. Window.lua's SettingChanged lays the window out at these writes: a style written while Card Look is off draws
-- nothing, so it comes first, and SetCards makes its two writes one layout. SetCards(false) puts New Layout back as it was
-- before Card Look; where the pick is the other one, the window is laid out a second time, in the same frame.
local function Switch(look)
	if look == "standard" or look == "bold" then
		if (ns.Get("cardStyle") == "bold") ~= (look == "bold") then ns.Set("cardStyle", look) end
		ns.Preview.SetCards(true)
		return
	end
	ns.Preview.SetCards(false)
	if (ns.Get("newLayout") == true) ~= (look == "new") then ns.Set("newLayout", look == "new") end
end

-- p's picks into the settings, each only where it differs and a card stands for it. Bold's choices only with Bold, and
-- before the switch to it: until then they draw nothing.
local function Write(p)
	local function Put(field)
		local v = p[field]
		if FIELD[v] == field and v ~= Now(field) then ns.Set(field, v) end
	end
	if p.look == "bold" then Put("cardMaterials") Put("cardChance") end
	Put("pinnedLook")
	if FIELD[p.look] == "look" and p.look ~= Now("look") then Switch(p.look) end
end

-- What is saved, to tell what a Finish changed: the Recipes window's part, then the pinned list's look.
local function Saved()
	return table.concat({ Now("look"), Now("cardMaterials"), Now("cardChance") }, " "), Now("pinnedLook")
end

-- Whether ns.Window or ns.PinnedList is on the screen.
local function OnScreen(M) return M ~= nil and M.Shown() == true end

-- Finish: the run's outcome for the whole account, clicked or not (Keep), and into this profile where it differs. p: the
-- run's picks (its own table, a new run makes another). While the Recipes window isn't in use only the pinned list's look
-- could be picked, so the account keeps its other picks. tour: one follows, which shows the look itself, so no word in chat.
local function Commit(p, tour)
	if ns.Host.Fighting() then
		ns.Host.AfterFight(function() Commit(p, tour) end, "styles-commit")
		return
	end
	local windowWas, listWas = Saved()
	local out = { pinnedLook = p.pinnedLook or Now("pinnedLook") }
	if InUse() then
		for _, field in ipairs(FIELDS) do out[field] = p[field] or Now(field) end
	end
	local stamp = Keep(out)
	Write(out)
	Mark(stamp)
	if tour then return end
	local window, list = Saved()
	-- (Not for what is on the screen: it changed there already, and the command would close it.)
	local command = window ~= windowWas and not OnScreen(ns.Window) and "/recipes"
		or list ~= listWas and not OnScreen(ns.PinnedList) and "/recipes list"
	if command then ns.Print(L["Look saved. Type %s to see it."]:format(command)) end
end

-- At login: the account's picks for a profile that hasn't had them. (After a fight it is all asked again.)
local function Take()
	local r = Record()
	if not r or ns.Get("lookTaken") == r.at or ns.Guide.StartProfile() then return end
	if ns.Host.Fighting() then ns.Host.AfterFight(Take, "styles-account") return end
	Write(r)
	Mark(r.at)
end

-- ---------------------------------------------------------------------------------------------
-- Our own window
-- ---------------------------------------------------------------------------------------------

-- A fight hides it, picks kept, and it comes back on the same page. (Heard only while it is open.)
local fight = CreateFrame("Frame")
fight:SetScript("OnEvent", function(_, event)
	if not open then return end
	if event == "PLAYER_REGEN_ENABLED" then
		win:Show()
	elseif win:IsShown() then
		win:Hide()
		ns.Print(L["Pick a Look opens once the fight ends."])
	end
end)

local function ShowPage(i)
	at = i
	local p = PAGES[i]
	local height, grid = Fill("own", i, win.page, WIDTH)
	win.SetPage({ title = p.title, desc = Desc(i), height = height, back = i > 1, last = i == #PAGES,
		aim = not Off(i) and Ticks(i) and grid.Button(Chosen(p.fields[1])) or nil })
end

-- The one way out: Finish (finished: its picks are written), the X, Escape, or because it couldn't open after all.
local function Shut(finished)
	if not open then return end
	open = false
	local after = told
	told = nil
	fight:UnregisterEvent("PLAYER_REGEN_DISABLED")
	fight:UnregisterEvent("PLAYER_REGEN_ENABLED")
	if win then win:Hide() end
	ns.Guide.Hold("styles", false)
	if finished then Safe(Commit, picks, after ~= nil) end
	if after then Safe(after) end
end

-- Next (1), Finish on the last page, and Back (-1).
local function Turn(dir)
	if not open then return end
	if dir > 0 and at == #PAGES then return Shut(true) end
	local i = at + dir
	if PAGES[i] then ShowPage(i) end
end

local function ShowOwn(after)
	picks = {}
	open, told = true, after
	local ok = Safe(function()
		-- (close: the X hands its own arguments on, which must not read as Finish.)
		win = win or ns.StyleCards.Window({ back = function() Turn(-1) end, next = function() Turn(1) end,
			close = function() Shut() end })
		if not win then return Shut() end
		ShowPage(1)
		fight:RegisterEvent("PLAYER_REGEN_DISABLED")
		fight:RegisterEvent("PLAYER_REGEN_ENABLED")
		ns.Guide.Hold("styles", true)
		win:Show()
	end)
	if not ok then Shut() end
end

-- ---------------------------------------------------------------------------------------------
-- Daylight UI's setup window (its InstallerPlugins.lua, me.AddInstaller)
-- ---------------------------------------------------------------------------------------------

-- The settings page 1's cards go by: which one is first (Fill), and whether they are on (Off).
local function Basis() return tostring(ns.Get("blizzardLayout") == true) .. " " .. tostring(InUse()) end

-- A page as Daylight UI builds it, anew in each run. The first starts the run: its "Setup guide" button doesn't ask us.
local function Build(i, holder, width)
	if i == 1 then
		Shut()
		picks, follows = {}, false
	end
	local height, grid = Fill(i, i, holder, width)
	local basis = i == 1 and Basis()
	-- (Called as the page shows, and on every setting changed, with the window gone too. A page's words stay as they are for
	-- the run: Daylight UI took its copy of them as the run began.)
	holder.Refresh = function()
		if not holder:IsVisible() then return end
		page = holder
		if basis and basis ~= Basis() then
			basis = Basis()
			Fill(i, i, holder, width)
		else
			Paint(grid, i)
		end
	end
	return height
end

-- (Gives nothing back: true would ask for a reload.)
local function Finish() Commit(picks, follows) end

-- Hands the guide over, in place of the one there. Daylight UI shows a page's words from a copy it makes here.
local function Add()
	guide.pages[1].desc = Desc(1)
	guide.pages[2].desc = Desc(2)
	local ok, added = pcall(ns.me.AddInstaller, guide)
	return ok and added ~= false
end

local function SetupShown()
	local shown = ns.API and ns.API.IsSetupShown
	if type(shown) ~= "function" then return false end
	local ok, up = pcall(shown)
	return ok and up == true
end

-- True once our guide shows there. Its version is the one the account has seen, so Daylight UI never shows it by itself
-- (only a number below the version is due), and going through it writes the same number again: the welcome's record, which
-- this guide takes the place of, stays as it is. Never while the welcome is unanswered.
local function ShowInSetup()
	local me = ns.me
	if ns.standalone or type(me) ~= "table" or type(me.AddInstaller) ~= "function" or type(me.InstallerSeen) ~= "function"
		or type(me.ShowInstaller) ~= "function" or ns.Guide.Welcoming() then return false end
	if not guide then
		local pages = {}
		for i, p in ipairs(PAGES) do
			pages[i] = { title = p.title, desc = p.desc, build = function(holder, width) return Build(i, holder, width) end }
		end
		guide = { account = true, title = "Glowey's Recipes", pages = pages, onFinish = Finish }
	end
	-- (Added first, as an account's guide: only then is the number asked for the account's.)
	guide.version = 0
	if not Add() then return false end
	local ok, seen = pcall(me.InstallerSeen)
	if not ok or type(seen) ~= "number" then return false end
	guide.version = seen
	if not Add() then return false end
	local shown
	ok, shown = pcall(me.ShowInstaller)
	return ok and shown == true
end

-- ---------------------------------------------------------------------------------------------

function Styles.Open(after)
	if type(after) ~= "function" then after = nil end
	if ns.Host.Fighting() then
		-- (Asked twice in one fight: AfterFight keeps the last ask alone, so what each wants called is kept here.)
		asked = Both(asked, after)
		ns.Print(L["Pick a Look opens once the fight ends."])
		-- (A frame after the fight: a guide it hid in Daylight UI's setup window is back by then, and left alone.)
		ns.Host.AfterFight(function()
			C_Timer.After(0, function()
				local fn = asked
				asked = nil
				Styles.Open(fn)
			end)
		end, "styles")
		return
	end
	if InUse() and ns.StyleCards then
		if open then
			told = Both(told, after)
			return
		end
		if SetupShown() then
			-- (Not when it is the picker itself, asked for once more or back after a fight: closing it would lose the picks.)
			if not (page and page:IsVisible()) then
				ns.Print(L["Close Daylight UI's setup window, then open Pick a Look again."])
			else
				follows = follows or after ~= nil
			end
		elseif ShowInSetup() then
			follows = after ~= nil
		else
			ShowOwn(after)
			return
		end
	end
	if after then Safe(after) end
end

-- A setting of ours changed: our window is drawn again, as Daylight UI does with its pages, and the guide it keeps gets
-- the words of the look's two pages as they are now (Desc).
-- At login the account's picks (Take): the profile in use is known by then and stays for the session, as Daylight UI only
-- changes it with a reload (its Profiles.lua).
if ns.me and ns.me.On then
	ns.me.On("SettingChanged", function(scope, path)
		if scope ~= ADDON then return end
		if guide and (path == nil or path == "window") then Add() end
		if open and win then ShowPage(at) end
	end)
	ns.me.On("Login", Take)
end
