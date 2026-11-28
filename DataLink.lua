-- DataLink.lua: the recipe, source, NPC, camping, gathering and disenchant tables, from Glowey's Recipes: Data
-- (the DaylightRecipes_Data addon: its own folder, its own GPL-3.0-only license and LICENSE.md, and
-- listed in our .toc's OptionalDeps so it loads first). Its Export.lua sets the global
-- DaylightRecipesData = { format = 1, tables = { name = table } } (its README.md has the format);
-- here each table we read is put into ns under its own name, so the rest of the addon reads
-- ns.Recipes, ns.Npcs and the others as before. Nothing of that addon's is in this one: only the
-- names of the tables. Without it (not installed, turned off, or a format we don't know) the
-- tables stay nil: every reader guards ("ns.X and ns.X[id]"), crafting through the game's own
-- profession API keeps working, and ns.HasData() is false (the chat line at login, Core.lua, and
-- the notice on the pages that need the data, Pages.lua).
-- Loaded right after ErrorTag.lua, before anything reads the tables.

local _, ns = ...

ns.DATA_ADDON = "DaylightRecipes_Data"
ns.DATA_TITLE = "Glowey's Recipes: Data"   -- (its name, never translated)
local FORMAT = 1

-- Every table the code reads (Tools/tests/test_missing.lua checks the code against this list).
ns.DATA_TABLES = {
	-- ForeverRecipes' (Data/Recipes.lua, Data/Sources.lua, Data/Npcs.lua, Data/Disenchant.lua)
	"Recipes", "RecipeMeta", "RecipeNames", "ItemNames",
	"Trainers", "AutomaticRecipes", "AutomaticQuests", "Sellers", "Drops", "OtherDrops", "QuestRewards",
	"VendorSellers", "RecipeVendorCosts",
	"Npcs", "Quests", "QuestMeta",
	"DisenchantProfiles", "DisenchantExcluded", "DisenchantItems", "DisenchantRules",
	-- From the game client (Data/Client.lua)
	"ClientRanges",
	-- Polestar's (Data/Polestar.lua)
	"PolestarTeach", "PolestarRep", "PolestarSources", "PolestarNpcs", "PolestarNames", "FactionVendors",
	"CampTrainers", "Camping", "CampReagents",
	-- QuestieDB's (Data/Corrections.lua)
	"CorrectionSources", "CorrectionNpcs", "CorrectionNames",
	-- Gathering, from Professionally Lost's GPL data files (Data/Gather.lua; read by Gathering.lua)
	"GatherLoot", "GatherMobs", "GatherNodes", "GatherZones",
}

-- Puts the data addon's tables into ns; true when it was there in a format we read.
-- (A table already in ns is kept: the offline tests load the data files into ns themselves.)
function ns.LinkData()
	local D = rawget(_G, "DaylightRecipesData")
	if type(D) ~= "table" or D.format ~= FORMAT or type(D.tables) ~= "table" then return false end
	for _, name in ipairs(ns.DATA_TABLES) do
		local t = D.tables[name]
		if ns[name] == nil and type(t) == "table" then ns[name] = t end
	end
	return true
end

-- Whether there is recipe data to read (however it got here).
function ns.HasData()
	return type(ns.Recipes) == "table" and next(ns.Recipes) ~= nil
end

ns.LinkData()
