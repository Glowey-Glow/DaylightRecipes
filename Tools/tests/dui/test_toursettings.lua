-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The Recipes window's tour and the Route tour with every setting that moves what they show, on Daylight UI's real code
-- and the plugin's real window: each Profession Window choice, each look, no profession icons, no To Learn view. Every
-- card about a page has that page on show in Recipes' own window, and afterward everything is as the player had it: the
-- setting, the window (closed again when another one is in use), the tab, rolled up or not, the options' page.
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local D = DaylightUI
local P = D.OptionsPanel
local ns = NSOF.DaylightRecipes
local Guide, L = ns.Guide, ns.L
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	if not ok then
		out[#out + 1] = "FAIL " .. tag .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")
		fails[#fails + 1] = tag
	end
end
D.Motion.On = function() return false end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Set(key, v) D:Set("DaylightRecipes", key, v) Advance(0.3) end
local function up() return ns.Window.Shown() == true end
-- (Glowey's Recipes: Data isn't loaded here: a camping recipe, so the professions have their Camping entry.)
if not ns.Camping or #ns.Camping == 0 then ns.Camping = { {1230117,129,20,279968,false} } end
local asked = 0
local realOpen = C_TradeSkillUI.OpenTradeSkill
C_TradeSkillUI.OpenTradeSkill = function(...) asked = asked + 1 return realOpen and realOpen(...) end

local PAGE = { [L["Recipes"]] = "recipes", [L["Queue"]] = "queue", [L["To Learn"]] = "missing" }
local ROUTE = { [L["Route"]] = true, [L["The Steps"]] = true, [L["Estimates"]] = true }

local function Walk(id, name)
	local seen = {}
	check(name .. ": it starts", Guide.Run(id, false) == true)
	Advance(1.5)
	for _ = 1, 30 do
		if not Guide.Running() then break end
		local c = Guide._Card()
		local title = plain(c.title:GetText())
		seen[#seen + 1] = title
		seen[title] = plain(c.text:GetText())
		check(name .. " / " .. title .. ": Recipes' window is up", up())
		local want = id == "route" and ROUTE[title] and "route" or id == "window" and PAGE[title] or nil
		if want then check(name .. " / " .. title .. ": on its page", ns.Window.TourParts().tab == want and ns.Win.gather == nil, ns.Window.TourParts().tab) end
		if title == L["Camping"] then check(name .. " / Camping: its page", ns.Win.gather == ns.Win.CAMP, ns.Win.gather) end
		Guide.Next()
		Advance(1.5)
	end
	check(name .. ": it ends", not Guide.Running())
	return seen
end

local LOOKS = {
	{ "Card Look", { blizzardLayout = false, newLayout = true, cardLook = true } },
	{ "New Layout", { blizzardLayout = false, newLayout = true, cardLook = false } },
	{ "Compact", { blizzardLayout = false, newLayout = false, cardLook = false } },
	{ "Blizzard Layout", { blizzardLayout = true, newLayout = false, cardLook = false } },
}
for _, window in ipairs({ "pane", "game", "recipes" }) do
	for _, look in ipairs(LOOKS) do
		for _, plainHead in ipairs({ false, true }) do
			for key, v in pairs(look[2]) do Set(key, v) end
			Set("window", window)
			Set("profChips", not plainHead)
			Set("showMissing", not plainHead)
			local name = window .. ", " .. look[1] .. (plainHead and ", no icons, no To Learn" or "")
			local db = ns.Win.DB()
			db.tab, db.rolled = "queue", true
			local last = ns.Window.Last()
			last.gather = nil
			asked = 0
			P.Show("home")
			Advance(0.5)
			local page = P.Current()
			local seen = Walk("window", name)
			Advance(1)
			check(name .. ": the first card says whose window it is, only with another in use", (seen[1] == L["Recipes Window"]) == (window ~= "recipes"), seen[1])
			check(name .. ": To Learn is told only while it is there", (seen[L["To Learn"]] ~= nil) == not plainHead)
			check(name .. ": Camping is told", seen[L["Camping"]] ~= nil)
			local head = seen[L["Professions"]] or ""
			if look[1] ~= "Blizzard Layout" then
				check(name .. ": Professions says what the title bar has", (head:find("Professions are icons", 1, true) == nil) == plainHead, head)
			end
			check(name .. ": the game was never asked for a profession", asked == 0, asked)
			check(name .. ": the setting is the player's", ns.Get("window") == window)
			check(name .. ": the tab is back", db.tab == "queue", db.tab)
			check(name .. ": rolled up again", db.rolled == true)
			check(name .. ": Camping isn't the page /recipes opens next", last.gather == nil, last.gather)
			if window ~= "recipes" then check(name .. ": Recipes' window is closed again", not up()) end
			check(name .. ": the options are back on their page", P.IsShown() and P.Current() == page, P.Current())
			P.Toggle()
			Advance(0.5)
			Walk("route", name .. ", route")
			Advance(1)
			if window ~= "recipes" then check(name .. ", route: closed again", not up()) end
			if _G.DaylightRecipesWindow then _G.DaylightRecipesWindow:Hide() end
			Advance(0.5)
		end
	end
end
C_TradeSkillUI.OpenTradeSkill = realOpen

-- The Docked Pane in use and out beside Daylight UI's profession window: the Route tour lights the pane's own Route tab,
-- Recipes' window stays away, and the pane's tab is the player's again. Folded away: Recipes' window shows instead.
do
	Set("window", "pane")
	DaylightRecipesDB.folded = nil
	local Craft = D.Craft.Window
	local host = Craft.frame or Craft.Build(D:GetModule("Professions"))
	pcall(D.Win.Open, host)
	Advance(1)
	ns.state.mode = "dui"
	ns.Pane.Render()
	Advance(1)
	check("pane out: on its Recipe tab", ns.Pane.Showing("recipe"))
	Guide.Run("route", false)
	Advance(1.5)
	local n = 0
	for _ = 1, 10 do
		if not Guide.Running() then break end
		n = n + 1
		check("pane out, card " .. n .. ": the pane's Route tab is on show", ns.Pane.Showing("route"))
		check("pane out, card " .. n .. ": Recipes' window stays away", not up())
		Guide.Next()
		Advance(1.5)
	end
	check("pane out: every card shown", n == #Guide.Tour("route").steps, n)
	check("pane out: its tab is back", ns.Pane.Showing("recipe"))
	DaylightRecipesDB.folded = true
	ns.Pane.SetFolded(true)
	Advance(1)
	Guide.Run("route", false)
	Advance(1.5)
	check("pane folded: Recipes' window shows the Route tab", up() and ns.Window.TourParts().tab == "route")
	Guide.Skip()
	Advance(1.5)
	check("pane folded: closed again after a skip", not up())
	DaylightRecipesDB.folded = nil
	pcall(D.Win.Close, host)
	ns.state.mode = nil
	Advance(1)
end

-- The options go back to the page they were on after a tour whose own steps opened another one (not a What's New tour).
Guide.AddTour("options-test", { steps = {
	{ title = "Options", text = "A step on the options.", enter = function() Guide.OpenOption("recipes", "mapDraw") end },
} })
P.Show("home")
Advance(0.5)
local page = P.Current()
Guide.Run("options-test", false)
Advance(1.5)
check("the step is on Recipes' page", P.Current() == "DaylightRecipes.recipes", P.Current())
Guide.Next()
Advance(1.5)
check("the options are back on the player's page", P.IsShown() and P.Current() == page, P.Current())

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #errs, table.concat(errs, "\n--\n"))
