-- Where the settings are, in text that sends the player there (audit PROOF-A-1 / COUNTER-PROOF-1,
-- 2026-12-17): ns.SettingsPath (RecipesGuide.lua) asks GloweyLib Hub's Path each time the text is
-- drawn ("Plugins > Glowey's Recipes > Recipes" on Daylight UI 3.0.1 and later, "Plugins > Glowey's >
-- Recipes" while an older one folds), and names Glowey's own window (/glowey) without Daylight UI.
-- No player string spells a path of its own any more. Loads Guide.lua and RecipesGuide.lua itself,
-- as test_whatsnew57.lua does.
-- luacheck: globals GAME DaylightUI DaylightRecipesDB NS
-- luacheck: read globals T Fire ADDON_ROOT
local ns = NS

ns.API.MainButton = function() return true end
DaylightUI = { API = ns.API, Set = function() end, Get = function() return true end }
DaylightRecipesDB = { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "5.10.0", tours = {} }, chars = {} }
for _, file in ipairs({ "Guide.lua", "RecipesGuide.lua" }) do
	local chunk = assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunk("DaylightRecipes", ns)
end
local L = ns.L

local function read(file)
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end

T.case("with Daylight UI: the rail's own words, asked each time", function()
	T.ok(type(ns.SettingsPath) == "function", "ns.SettingsPath exists")
	local asked = {}
	local now = "Plugins > Glowey's Recipes > Recipes"
	ns.Hub = { Path = function(addon, page) asked[#asked + 1] = addon .. "|" .. tostring(page) return now end }
	T.eq(ns.SettingsPath(L["Prices"]), "Plugins > Glowey's Recipes > Recipes > Prices", "Prices, unfolded (Daylight UI 3.0.1+)")
	T.eq(asked[1], "DaylightRecipes|Recipes", "Hub.Path asked for this addon and its page")
	-- (An older Daylight UI folds Glowey's plugins under one entry: the path follows, nothing kept.)
	now = "Plugins > Glowey's > Recipes"
	T.eq(ns.SettingsPath(L["Help"]), "Plugins > Glowey's > Recipes > Help", "Help, folded")
	T.eq(ns.SettingsPath(), "Plugins > Glowey's > Recipes", "the page alone")
end)

T.case("without Daylight UI: Glowey's own window", function()
	ns.Hub = { Path = function() return nil end }
	T.eq(ns.SettingsPath(L["Prices"]), "/glowey > Recipes > Prices", "Hub.Path says nil")
	ns.Hub = nil
	T.eq(ns.SettingsPath(L["Help"]), "/glowey > Recipes > Help", "no Hub")
	-- (A Hub.Path that raises is the same as none.)
	ns.Hub = { Path = function() error("broken") end }
	T.eq(ns.SettingsPath(), "/glowey > Recipes", "Hub.Path raised")
	ns.Hub = nil
end)

T.case("no player string spells a settings path of its own", function()
	local files = { "RecipesGuide.lua", "PriceSources.lua", "Guide.lua", "Core.lua",
		"Locales/deDE.lua", "Locales/esES.lua", "Locales/frFR.lua", "Locales/koKR.lua", "Locales/ruRU.lua", "Locales/zhCN.lua" }
	for _, file in ipairs(files) do
		local src = read(file)
		local n = 0
		for key in src:gmatch('L%["(.-)"%]') do
			if key:find("Plugins >", 1, true) then n = n + 1 end
		end
		T.eq(n, 0, file .. ": no L[\"... Plugins > ...\"] key")
	end
end)

return T.done()
