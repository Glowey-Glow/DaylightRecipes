-- DataLink.lua: the recipe, source, NPC, camping, gathering and disenchant tables, from Glowey's
-- Recipes: Data. That data is two load-on-demand addons of its own (each its own folder, GPL-3.0-only
-- license and LICENSE.md), which this file loads itself:
--   * DaylightRecipes_Data ("Glowey's Recipes: Data"): recipes, sources, NPCs, camping, disenchanting,
--     and which items have a place to farm them (GatherItems). Nearly everything reads it from the
--     first tooltip on, so it is loaded right here, as Glowey's Recipes loads (C_AddOns.LoadAddOn: a
--     load-on-demand addon loads at once, and nothing loads it unless we do).
--   * DaylightRecipes_GatherData ("Glowey's Recipes: Gathering Data"): the gathering tables
--     (GatherLoot, GatherMobs, GatherNodes, GatherZones; about a quarter of the data). Loaded the first
--     time a gathering feature asks (ns.NeedGather, from Gathering.lua's G.Has: a gathering page, a
--     creature or node tooltip with a gathering profession, Farm In on an item GatherItems names),
--     never in a fight: asked in one, it loads when the fight ends.
-- (Neither is in our .toc's OptionalDeps: that only orders addons that load anyway. A load-on-demand
-- addon loads when C_AddOns.LoadAddOn is called: Blizzard_APIDocumentationGenerated's
-- AddOnsDocumentation.lua.)
-- Each Export.lua sets one global, { format = 1, tables = { name = table } } (DaylightRecipesData,
-- DaylightRecipesGatherData; the data README.md has the format); here each table we read is put into
-- ns under its own name, so the rest of the addon reads ns.Recipes, ns.Npcs, ns.GatherZones and the
-- others. Nothing of those addons' is in this one: only the names of the tables. Without one (not
-- installed, turned off, or a format we don't know) its tables stay nil: every reader guards
-- ("ns.X and ns.X[id]"), crafting through the game's own profession API keeps working, ns.HasData()
-- is false (the chat line at login, Core.lua, and the notice on the pages that need the data,
-- Pages.lua), and ns.GatherState() says "missing" (the gathering pages' notice).
-- Loaded right after ErrorTag.lua, before anything reads the tables.

local ADDON, ns = ...

ns.DATA_ADDON = "DaylightRecipes_Data"
ns.DATA_TITLE = "Glowey's Recipes: Data"   -- (its name, never translated)
ns.GATHER_ADDON = "DaylightRecipes_GatherData"
ns.GATHER_TITLE = "Glowey's Recipes: Gathering Data"
local FORMAT = 1

-- Every table the code reads (Tools/tests/test_missing.lua checks the code against this list).
ns.DATA_TABLES = {
	-- ForeverRecipes' (Data/Recipes.lua, Data/Sources.lua, Data/Npcs.lua, Data/Disenchant.lua)
	"Recipes", "RecipeMeta", "RecipeNames", "ItemNames",
	"Trainers", "AutomaticRecipes", "AutomaticQuests", "Sellers", "Drops", "OtherDrops", "QuestRewards",
	"VendorSellers", "RecipeVendorCosts", "RecipeItemBinding",
	"Npcs", "Quests", "QuestMeta",
	-- The side a quest is for and who gives it (Data/EGLink.lua: Efficient Games' EG Link, CC BY 4.0)
	"QuestSides", "QuestGivers",
	-- An item a vendor price is paid in: English name -> item id (Data/EGLink.lua; Calc.CostText)
	"CostItems",
	-- A currency a vendor price is paid in: English name -> currency id (Calc.CostText); a vendor's faction and the
	-- standing a window of hers was recorded at, a faction's starting reputation, the quests that give it, who drops a
	-- price item and which quests take it (Data/EGLink.lua, candidate rows of DDS batch 20261220-222224-812760;
	-- RoutePage.lua's ledger, New Layout (Preview))
	"CostCurrencies", "VendorFaction", "FactionStart", "RepQuests", "CostItemDrops", "CostItemSpenders",
	"DisenchantProfiles", "DisenchantExcluded", "DisenchantItems", "DisenchantRules",
	-- From the game client (Data/Client.lua)
	"ClientRanges", "RecipeTools", "ToolItems", "RecipeFocus", "FocusNames",
	-- Polestar's (Data/Polestar.lua)
	"PolestarTeach", "PolestarRep", "PolestarSources", "PolestarNpcs", "PolestarNames", "FactionVendors",
	"CampTrainers", "Camping", "CampReagents",
	-- QuestieDB's (Data/Corrections.lua)
	"CorrectionSources", "CorrectionNpcs", "CorrectionNames",
	-- The items the gathering data has a place for (Data/GatherItems.lua, from Professionally Lost's
	-- GPL data files, as the gathering tables: read by Gathering.lua before it loads them)
	"GatherItems",
	-- Gathering, from Professionally Lost's GPL data files (the gathering addon's Gather.lua; read
	-- by Gathering.lua)
	"GatherLoot", "GatherMobs", "GatherNodes", "GatherZones", "GatherTerritory", "GatherSides", "GatherEstimate",
	-- Vendor patterns sold in limited stock (Data/VendorLimited.lua: CMaNGOS classic-db's npc_vendor
	-- maxcount, kept where ForeverRecipes' sellers confirm the vendor; read by the route)
	"VendorLimited", "VendorRestock",
	-- Materials' and tools' stock at each vendor players saw sell them (Data/EGLink.lua: Efficient Games'
	-- EG Link, CC BY 4.0; read by Calc.SellerStock): limited, unlimited, the smallest where every seller is limited
	"VendorStock", "VendorUnlimited", "VendorStockFloor",
	-- The open world's bankers (Data/Banks.lua: TrinityCore's Forever world database, GPL-2.0-or-later, and
	-- EG Link's recorded places, CC BY 4.0; read by RoutePage.lua's Go to Bank)
	"Banks",
	-- The trainers that teach only a profession specialization's recipes (Data/Specs.lua, from
	-- ForeverRecipes' Trainers; read by RouteSpecs.lua)
	"SpecTrainers",
	-- The reputation faction of each NPC (Data/NpcFactions.lua: CMaNGOS classic-db's creature
	-- factions through the game client's; read by Calc.lua for the reputation discount)
	"NpcFactions",
	-- How a profession's recipes are grouped in the list (Data/Shelves.lua, from the game client's
	-- own tables; read by Shelves.lua)
	"ShelfOrder", "ShelfCats", "ShelfSpells", "ShelfSpellCats",
}
-- The tables the gathering addon gives (the rest come from DaylightRecipes_Data).
ns.GATHER_TABLES = { GatherLoot = true, GatherMobs = true, GatherNodes = true, GatherZones = true,
	GatherTerritory = true, GatherSides = true, GatherEstimate = true }

local function Linkable(D)
	return type(D) == "table" and D.format == FORMAT and type(D.tables) == "table"
end

-- Puts the data addons' tables into ns; true when the main one was there in a format we read.
-- (A table already in ns is kept: the offline tests load the data files into ns themselves.)
function ns.LinkData()
	local main, gather = rawget(_G, "DaylightRecipesData"), rawget(_G, "DaylightRecipesGatherData")
	for _, name in ipairs(ns.DATA_TABLES) do
		local D = ns.GATHER_TABLES[name] and gather or main
		local t = Linkable(D) and D.tables[name]
		if ns[name] == nil and type(t) == "table" then ns[name] = t end
	end
	return Linkable(main)
end

-- Whether there is recipe data to read (however it got here).
function ns.HasData()
	return type(ns.Recipes) == "table" and next(ns.Recipes) ~= nil
end

-- Whether the gathering tables are here (however they got here).
local function HasGather()
	return type(ns.GatherZones) == "table" and type(ns.GatherLoot) == "table"
end

-- ---------------------------------------------------------------------------------------------
-- Loading the two addons
-- ---------------------------------------------------------------------------------------------

-- Loads a load-on-demand addon: true when it's loaded (now, or before), else false and the game's
-- reason ("MISSING", "DISABLED", "INTERFACE_VERSION", ...; C_AddOns.LoadAddOn's second answer).
local function Load(addon)
	local A = rawget(_G, "C_AddOns")
	if type(A) ~= "table" then return false, "MISSING" end
	if type(A.IsAddOnLoaded) == "function" then
		local ok, loaded = pcall(A.IsAddOnLoaded, addon)
		if ok and loaded then return true end
	end
	if type(A.LoadAddOn) ~= "function" then return false, "MISSING" end
	local ok, loaded, reason = pcall(A.LoadAddOn, addon)
	if ok and loaded then return true end
	return false, ok and type(reason) == "string" and reason or "MISSING"
end

-- Installed and switched on for this character, without loading it (the game's own addon list:
-- asked by GUID, as the AddOns list asks; by name it answers for every character).
local function Loadable(addon)
	local A = rawget(_G, "C_AddOns")
	if type(A) ~= "table" or type(A.DoesAddOnExist) ~= "function" or type(A.GetAddOnEnableState) ~= "function" then
		return false
	end
	local okE, exists = pcall(A.DoesAddOnExist, addon)
	if not okE or not exists then return false end
	local okG, guid = pcall(UnitGUID, "player")
	local okS, state
	if okG and type(guid) == "string" then okS, state = pcall(A.GetAddOnEnableState, addon, guid) end
	if not okS or type(state) ~= "number" then okS, state = pcall(A.GetAddOnEnableState, addon) end
	return okS and type(state) == "number" and state > 0 or false
end

local function Fighting()
	local f = rawget(_G, "InCombatLockdown")
	return type(f) == "function" and f() and true or false
end

-- Told once, when the gathering tables arrive (Gathering.lua forgets what it worked out without them).
local onGather, gatherTold = {}, false
function ns.OnGather(fn)
	if type(fn) == "function" then onGather[#onGather + 1] = fn end
end
local function TellGather()
	if gatherTold or not HasGather() then return end
	gatherTold = true
	for _, fn in ipairs(onGather) do
		local ok, err = pcall(fn)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

local events = type(CreateFrame) == "function" and CreateFrame("Frame") or nil
local gatherFailed       -- the game's reason the gathering addon didn't load: not asked again
local gatherWaits = false

-- The gathering tables, loaded now if they aren't yet: true when they're here. In a fight they load
-- when it ends (false until then); not installed or turned off: false, and not asked again.
function ns.NeedGather()
	if HasGather() then return true end
	if gatherFailed then return false end
	if Fighting() then
		if not gatherWaits and events then
			gatherWaits = true
			events:RegisterEvent("PLAYER_REGEN_ENABLED")
		end
		return false
	end
	local ok, reason = Load(ns.GATHER_ADDON)
	ns.LinkData()
	if HasGather() then
		TellGather()
		return true
	end
	gatherFailed = ok and "NO_DATA" or reason
	return false
end

-- "ready" (the gathering tables are here), "wait" (installed and on, loading after the fight) or
-- "missing" (not installed, turned off, or not one we can read).
function ns.GatherState()
	if HasGather() then return "ready" end
	if gatherFailed or not Loadable(ns.GATHER_ADDON) then return "missing" end
	return "wait"
end

if events then
	-- (A data addon loaded by anyone else, or an older copy that still loads by itself: linked as
	-- it arrives.)
	events:RegisterEvent("ADDON_LOADED")
	events:SetScript("OnEvent", function(self, event, name)
		if event == "PLAYER_REGEN_ENABLED" then
			self:UnregisterEvent("PLAYER_REGEN_ENABLED")
			gatherWaits = false
			ns.NeedGather()
		elseif name == ns.DATA_ADDON or name == ns.GATHER_ADDON then
			ns.LinkData()
			TellGather()
		elseif name == ADDON and not ns.HasData() then
			-- (All our files are in: asked once more, should the game have said no while we loaded.)
			Load(ns.DATA_ADDON)
			ns.LinkData()
		end
	end)
end

-- The main data, now: what the Missing tab, the tooltips and the shop strips read.
-- (Not loaded, for whatever reason the game gives: the same "missing or turned off" as before.)
Load(ns.DATA_ADDON)
ns.LinkData()
