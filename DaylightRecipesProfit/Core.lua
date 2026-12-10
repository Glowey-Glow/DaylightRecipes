-- Glowey's Recipes: Profit. A plugin for Glowey's Recipes: a Profit tab in its profession window.
--   Market.lua   what the market says of an item (Glowey's Recipes' price history): its usual price, its trend, and a
--                small guess of how many the market takes
--   Profit.lua   the search (what sells for more than its materials) and the plan for a budget
--   Page.lua     the tab's page
-- Everything of Glowey's Recipes' is read through its public API (DaylightRecipes.API, its
-- API.lua), never its own tables: prices, recipes, what you know, the queue, its look and words.
-- Its own saved data (its two choices) is in DaylightRecipesProfitDB, so
-- Glowey's Recipes' saved data doesn't grow with it. Without this plugin Glowey's Recipes is as it
-- was: nothing of this runs there.
local _, ns = ...

-- The one line said without Glowey's Recipes' words (below): this plugin's name, then Glowey's
-- Recipes'. (Machine drafts, as the rest of the six languages.)
ns.NEEDS = {
	enUS = "%s needs %s 5.3.0 or newer: update it to see the Profit tab.",
	deDE = "%s benötigt %s 5.3.0 oder neuer: Aktualisiert es, um den Reiter Gewinn zu sehen.",
	esES = "%s necesita %s 5.3.0 o posterior: actualízalo para ver la pestaña Beneficio.",
	frFR = "%s nécessite %s 5.3.0 ou plus récent : mettez-le à jour pour voir l'onglet Bénéfice.",
	koKR = "%s에는 %s 5.3.0 이상이 필요합니다: 업데이트하면 이익 탭이 보입니다.",
	ruRU = "%s требует %s 5.3.0 или новее: обновите его, чтобы увидеть вкладку «Прибыль».",
	zhCN = "%s 需要 %s 5.3.0 或更新版本：更新后即可看到利润标签。",
}
ns.NEEDS.esMX = ns.NEEDS.esES

local R = _G.DaylightRecipes and _G.DaylightRecipes.API
if type(R) ~= "table" or R.major ~= 1 or (tonumber(R.minor) or 0) < 2 then
	-- A Glowey's Recipes from before 5.3.0 (its API's minor 2: Price Basis; minor 1, 5.1.0: one
	-- price pipeline, one cost, the profit floors): say so once at login rather than show nothing.
	-- (Its own six languages: the words are Glowey's Recipes', and this one has none for us. The
	-- two names in the game's gold.)
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_LOGIN")
	f:SetScript("OnEvent", function(self)
		self:UnregisterAllEvents()
		local chat = _G.DEFAULT_CHAT_FRAME
		if chat then
			local loc = _G.GetLocale and _G.GetLocale()
			local line = ns.NEEDS[loc] or ns.NEEDS.enUS
			local function Gold(s) return "|cffffd100" .. s .. "|r" end
			chat:AddMessage(line:format(Gold("Glowey's Recipes: Profit"), Gold("Glowey's Recipes")))
		end
	end)
	return
end
ns.R = R
ns.ok = true

-- Glowey's Recipes' words (the same in your language where it has them; English otherwise).
ns.L = R.L or setmetatable({}, { __index = function(_, k) return k end })
ns.Plural = R.Plural

-- The saved data: { scope, share }. (market and marketV: the price history kept before 5.1.0, read
-- once by Glowey's Recipes into its own and no longer written.)
function ns.DB()
	local db = _G.DaylightRecipesProfitDB
	if type(db) ~= "table" then
		db = {}
		_G.DaylightRecipesProfitDB = db
	end
	return db
end
