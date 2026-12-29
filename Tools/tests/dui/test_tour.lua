-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The 5.3.0 and 5.0.0 What's New tours' options steps (RecipesGuide.lua: Price Basis, Draw on Maps, Enchant Next) on
-- Daylight UI's REAL options window: each step's open() reaches Recipes' page, its target() is a
-- shown row (the Enchant Next Key button row, found by its alsoKeys),
-- its close() closes the options unless the next step is on them too. Then the engine walks Help's
-- tour with Daylight UI's motion on (a closing window fades, and counts as closed from the fade's
-- start: its Motion.Shown; Advance plays the fade out): Done on its options step, then a skip there,
-- each ends with the options closed; options open before the tour come back on their page. And
-- Daylight UI's options window sits above the Recipes window and the Docked Pane (strata).
Login()
Advance(3)
-- (Daylight UI's own first-run guide is up on a fresh profile. Once it closes, Daylight UI's What's New follows in the
-- same window, 0.4 s later (its Welcome.lua, atLogin): closed too, so Recipes' welcome comes up there 4 s after login.)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
Advance(0.5)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
local D = DaylightUI
local P = D.OptionsPanel
local ns = NSOF.DaylightRecipes
local Guide = ns.Guide
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	out[#out + 1] = (ok and "ok   " or "FAIL ") .. tag .. (detail and ("  [" .. tostring(detail) .. "]") or "")
	if not ok then fails[#fails + 1] = tag end
end
local function visible(t)
	if type(t) ~= "table" then return false end
	if t.IsVisible then return t:IsVisible() == true end
	if #t == 0 then return false end
	for _, f in ipairs(t) do if not (f.IsVisible and f:IsVisible()) then return false end end
	return true
end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function optionsOpen() return P.IsShown() == true end
-- (Professionally Lost is part of Recipes now: no step or option row of its own is left.)
check("no Professionally Lost bridge", ns.ProfLost == nil)
-- (The game's own profession window in use: the tour is the two options steps.)
D:Set("DaylightRecipes", "window", "game")
Advance(0.5)

local TOUR = ns.WhatsNewTour
check("the 5.0.0 tour is there", type(TOUR) == "table" and type(TOUR.steps) == "table", TOUR)
local TOUR53 = ns.WhatsNewTour53
local TOUR57 = ns.WhatsNewTour57
check("the 5.7.0 tour is there", type(TOUR57) == "table" and type(TOUR57.steps) == "table", TOUR57)
check("the 5.3.0 tour is there", type(TOUR53) == "table" and type(TOUR53.steps) == "table", TOUR53)
local steps = {}
-- (5.7.0's Plan From Bags, then 5.3.0's that apply with the game's window (Window Placement is the
-- Recipes Window's), then 5.0.0's.)
for _, t in ipairs({ TOUR57, TOUR53, TOUR }) do
	for _, s in ipairs(t and t.steps or {}) do
		if s.optionsStep and (not s.when or s.when()) then steps[#steps + 1] = s end
	end
end
check("four options steps", #steps == 4, #steps)
local L = ns.L
local want = { { L["Plan From Bags"] }, { L["Price Basis"] }, { L["Draw on Maps"] }, { L["Enchant Next Key"] } }

-- Each step alone, motion off (a closed window is gone at once).
D.Motion.On = function() return false end
for i, s in ipairs(steps) do
	local okW = not s.when or s.when()
	check("step " .. i .. " (" .. plain(s.title) .. ") runs", okW == true)
	local okO, errO = pcall(s.open)
	Advance(1)
	check("step " .. i .. ": open() opens the options", okO and optionsOpen(), errO)
	check("step " .. i .. ": on Recipes' page", P.Current() == "DaylightRecipes.recipes", P.Current())
	local tgt = s.target()
	check("step " .. i .. ": target() a shown row", visible(tgt), tostring(tgt))
	local rows = type(tgt) == "table" and tgt.IsVisible and { tgt } or tgt or {}
	for k, label in ipairs(want[i]) do
		local row = rows[k]
		check("step " .. i .. ": lights the row " .. label, row ~= nil and Guide.FindText(row, label) ~= nil)
	end
	-- (Between the two options steps the options stay; after the last they close.)
	local nextStep = steps[i + 1]
	pcall(s.close, nextStep)
	Advance(1)
	if nextStep then
		check("step " .. i .. ": close() before another options step keeps them", optionsOpen())
	else
		check("step " .. i .. ": close() at the end closes them", not optionsOpen())
	end
end
if optionsOpen() then P.Toggle() end
Advance(0.5)

-- Strata: Daylight UI's options window over the Recipes window (MEDIUM, FULLSCREEN only while a
-- tour lights it and lowered again before an options step) and over the Docked Pane (a child of
-- Daylight UI's profession window, MEDIUM: Craft/Window.lua's Pane, Windows/Frame.lua's strata).
local ORDER = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local opt = _G.DaylightUIOptions
check("Daylight UI's options window: DIALOG", opt and opt:GetFrameStrata() == "DIALOG", opt and opt:GetFrameStrata())
local craft = D.Craft and D.Craft.Window
local pane = craft and craft.Pane and craft.Pane("DaylightRecipes", 300)
if pane then
	local host = pane:GetParent()
	check("the Docked Pane's host below the options", host and ORDER[host:GetFrameStrata()] < ORDER.DIALOG, host and host:GetFrameStrata())
end
-- The Recipes window raised for the tour, then an options step: lowered under the options.
D:Set("DaylightRecipes", "window", "recipes")
Advance(0.5)
if ns.Window and ns.Window.ShowForTour then
	pcall(ns.Window.ShowForTour)
	Advance(0.5)
	local win = _G.DaylightRecipesWindow
	steps[1].open()
	Advance(1)
	if win then
		check("Recipes window under the options on an options step", ORDER[win:GetFrameStrata()] < ORDER.DIALOG, win:GetFrameStrata())
	end
	steps[1].close(nil)
	if ns.Window.tourRaised then ns.Window.TourDone() end
	Advance(1)
end
D:Set("DaylightRecipes", "window", "game")
Advance(0.5)
if optionsOpen() then P.Toggle() end

-- The engine, motion on: the What's New tour through to its end, skipped, and over open options.
D.Motion.On = function() return true end
local function start()
	-- (Daylight UI's setup window, the first time with Recipes' welcome in it, and a popup: out of the way. A What's New
	-- tour never starts over that window.)
	for _, nm in ipairs({ "DaylightUIInstaller", "StaticPopup1" }) do if _G[nm] then _G[nm]:Hide() end end
	-- (Help's What's New: the newest three releases (Guide.lua NEWS_MAX). From 5.3.0 on that is past
	-- 5.0.0's Enchant Next step, fix round 1 R5-HELP-TOUR; since 5.6.0 also past 5.3.0's steps.
	-- 5.0.0's step is checked alone above. Since 5.10.0 none of them has a tour: the note after an update
	-- from 5.6.0, which still lists 5.7.0's.)
	DaylightRecipesDB.guide.newsSeen = "5.6.0"
	Guide.News(false)
	Advance(0.5)
	local okR = Guide.Run(Guide.NEWS_TOUR, false) == true
	Advance(1.5)
	return okR
end
local function why()
	local t = {}
	for _, nm in ipairs({ "DaylightUIInstaller", "DaylightUITour", "DaylightUITourAsk", "StaticPopup1" }) do
		local f = _G[nm] t[#t + 1] = nm .. "=" .. tostring(f and f:IsShown())
	end
	for k, v in pairs(_G.DaylightGuides or {}) do t[#t + 1] = tostring(k) .. ":" .. tostring(v) end
	t[#t + 1] = "running=" .. tostring(Guide.Running()) .. " combat=" .. tostring(InCombatLockdown())
	return table.concat(t, " ")
end
check("Recipes' welcome is what is up", D.InstallerPlugins.Running() == true)
check("the tour starts", start(), why())
check("closed, the welcome counts as answered", not Guide.Welcoming())
local titles = {}
for _ = 1, 10 do
	if not Guide.Running() then break end
	local c = Guide._Card and Guide._Card()
	titles[#titles + 1] = c and plain(c.title:GetText()) or "?"
	if #titles == 1 then check("on the last step the options show", optionsOpen()) end
	Guide.Next()
	Advance(1.5)
end
-- (5.10.0, 5.9.0 and 5.8.0 have no tour: with the game's window, 5.7.0's Plan From Bags is the only step the note
-- reaches; its route, queue and window cards are the Recipes Window's.)
check("it walked 5.7.0's options step", table.concat(titles, ", ") == L["Plan From Bags"], table.concat(titles, ", "))
check("Done on the last options step: options closed", not Guide.Running() and not optionsOpen())
check("skip: it starts again", start())
check("skip: step 1 on the options", optionsOpen())
Guide.Skip()
Advance(1.5)
check("skipped on the first options step: options closed", not optionsOpen())
P.Show("DaylightUI.home")
P.Show("home")
Advance(0.5)
local before = P.Current()
check("open before: it starts", start())
check("open before: the step shows Recipes' page", P.Current() == "DaylightRecipes.recipes", P.Current())
for _ = 1, 5 do
	if not Guide.Running() then break end
	Guide.Next()
	Advance(1.5)
end
check("open before: open again after Done, on their page", optionsOpen() and P.Current() == before,
	tostring(P.Current()) .. " / " .. tostring(before))
D.Motion.On = function() return false end
if optionsOpen() then P.Toggle() end

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #errs, table.concat(errs, "\n--\n"))
