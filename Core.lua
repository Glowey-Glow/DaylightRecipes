-- Glowey's Recipes: Profit. A plugin for Glowey's Recipes: a Profit tab in its profession window.
--   Market.lua   a two-week history of each item's price and how many are listed: its usual
--                price, its trend, about how many sell a day
--   Profit.lua   the search (what sells for more than its materials) and the plan for a budget
--   Page.lua     the tab's page
-- Everything of Glowey's Recipes' is read through its public API (DaylightRecipes.API, its
-- API.lua), never its own tables: prices, recipes, what you know, the queue, its look and words.
-- Its own saved data (the price history, its two choices) is in DaylightRecipesProfitDB, so
-- Glowey's Recipes' saved data doesn't grow with it. Without this plugin Glowey's Recipes is as it
-- was: nothing of this runs there.
local _, ns = ...

local R = _G.DaylightRecipes and _G.DaylightRecipes.API
if type(R) ~= "table" or R.major ~= 1 then return end
ns.R = R
ns.ok = true

-- Glowey's Recipes' words (the same in your language where it has them; English otherwise).
ns.L = R.L or setmetatable({}, { __index = function(_, k) return k end })
ns.Plural = R.Plural

-- The saved data: { market = { [house] = { [itemID] = { day, price, listed, ... } } },
-- scope, budget }.
function ns.DB()
	local db = _G.DaylightRecipesProfitDB
	if type(db) ~= "table" then
		db = {}
		_G.DaylightRecipesProfitDB = db
	end
	return db
end
