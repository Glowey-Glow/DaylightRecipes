-- Glowey's Recipes without its data and with it: DataLink.lua over the real data addons
-- (DaylightRecipes_Data, and its gathering tables' own DaylightRecipes_GatherData: their .toc's files
-- and Export.lua, loaded as the game loads them, each into a namespace of its own), and the .toc lines
-- that make them separate, load-on-demand addons. Both load only when Glowey's Recipes asks
-- (C_AddOns.LoadAddOn): the main one as DataLink.lua loads, the gathering one the first time a
-- gathering feature needs it (ns.NeedGather), never in a fight. Without an addon's global (not
-- installed, or turned off) or with a format we don't read, no table is linked: ns.HasData() is
-- false (the pages' notice: test_window_smoke.lua's "no data addon" case) and ns.GatherState()
-- "missing"; with them, every table the code reads is the data addon's own, not a copy.
-- luacheck: globals ADDON_ROOT DaylightRecipesData DaylightRecipesGatherData C_AddOns InCombatLockdown
-- luacheck: read globals T Fire
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/DataLink.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "DataLink.lua not found")

local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
local function load(file, addon, ns)
	assert(loadstring(read(file), "@" .. file))(addon, ns)
end
local function tocFiles(file)
	local out = {}
	for line in (read(file) .. "\n"):gmatch("([^\n]*)\n") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:find("^#") then out[#out + 1] = (line:gsub("\\", "/")) end
	end
	return out
end
local function tocField(file, field)
	return read(file):match("## " .. field:gsub("%-", "%%-") .. ":%s*([^\r\n]*)")
end

local DATA_TOC = "DaylightRecipes_Data/DaylightRecipes_Data.toc"
local GATHER_DIR = "DaylightRecipes_Data/DaylightRecipes_GatherData/"
local GATHER_TOC = GATHER_DIR .. "DaylightRecipes_GatherData.toc"
local FOLDERS = { DaylightRecipes_Data = { "DaylightRecipes_Data/", DATA_TOC }, DaylightRecipes_GatherData = { GATHER_DIR, GATHER_TOC } }

-- The game's addon calls, over the real folders: what's installed and on, what loaded, and every
-- LoadAddOn asked (an addon loads as the game loads it: its .toc's files into its own namespace).
local was = { C_AddOns = rawget(_G, "C_AddOns"), InCombatLockdown = rawget(_G, "InCombatLockdown") }
local function Game(installed)
	DaylightRecipesData, DaylightRecipesGatherData = nil, nil
	local game = { loaded = {}, asked = {}, spaces = {}, fight = false }
	C_AddOns = {
		IsAddOnLoaded = function(name) return game.loaded[name] == true end,
		DoesAddOnExist = function(name) return installed[name] ~= nil end,
		GetAddOnEnableState = function(name) return installed[name] == "on" and 2 or 0 end,
		LoadAddOn = function(name)
			game.asked[#game.asked + 1] = name
			if game.loaded[name] then return true end
			if installed[name] == nil then return false, "MISSING" end
			if installed[name] ~= "on" then return false, "DISABLED" end
			local dir, toc = FOLDERS[name][1], FOLDERS[name][2]
			local space = {}
			for _, f in ipairs(tocFiles(toc)) do load(dir .. f, name, space) end
			game.loaded[name], game.spaces[name] = true, space
			return true
		end,
	}
	InCombatLockdown = function() return game.fight end
	return game
end
local function Restore()
	C_AddOns, InCombatLockdown = was.C_AddOns, was.InCombatLockdown
	DaylightRecipesData, DaylightRecipesGatherData = nil, nil
end
local function Count(list, name)
	local n = 0
	for _, v in ipairs(list) do if v == name then n = n + 1 end end
	return n
end

-- ---- the .toc files ----------------------------------------------------------------------------------
T.case("three addons: Recipes' .toc lists no data file; the two data addons load on demand, data only", function()
	local own = tocFiles("DaylightRecipes.toc")
	T.eq(own[1], "Libs/GloweyLib/ErrorTag.lua", "GloweyLib's ErrorTag.lua first")
	T.eq(own[2], "DataLink.lua", "DataLink.lua right after it")
	-- (Data/WorkLists.lua is Recipes' own code, the saved lists. The data addons' files are matched as
	-- their .toc lists them: Recipes has a Disenchant.lua and a Shelves.lua of its own beside theirs in Data/.)
	local listed = {}
	for _, toc in ipairs({ DATA_TOC, GATHER_TOC }) do
		for _, f in ipairs(tocFiles(toc)) do listed[f] = true end
	end
	for _, f in ipairs(own) do
		T.ok(not f:find("DaylightRecipes_Data", 1, true) and not f:find("DaylightRecipes_GatherData", 1, true)
			and not listed[f] and (f == "Data/WorkLists.lua" or not f:find("Data/", 1, true)), "not a data file: " .. f)
	end
	-- (OptionalDeps only orders addons that load anyway: it doesn't load a load-on-demand one, and
	-- one listed that loaded by itself would undo the point of it. DataLink.lua loads them.)
	local deps = ", " .. (tocField("DaylightRecipes.toc", "OptionalDeps") or "") .. ","
	T.ok(deps:find(", DaylightRecipes_Data,", 1, true) == nil, "OptionalDeps doesn't name the data addon: " .. deps)
	T.ok(deps:find("DaylightRecipes_GatherData", 1, true) == nil, "nor the gathering one")
	T.ok(tocField("DaylightRecipes.toc", "Dependencies") == nil, "and Recipes runs without them (no Dependencies)")
	local data = tocFiles(DATA_TOC)
	T.eq(data[#data], "Export.lua", "the data addon's Export.lua last")
	for _, f in ipairs(data) do
		T.ok(f:find("^Data/") or f == "Export.lua", "the data addon loads only its data: " .. f)
	end
	local gather = tocFiles(GATHER_TOC)
	T.eq(table.concat(gather, " "), "Gather.lua Export.lua", "the gathering addon: its data, then Export.lua")
	for _, toc in ipairs({ DATA_TOC, GATHER_TOC }) do
		T.eq(tocField(toc, "LoadOnDemand"), "1", toc .. ": load on demand")
		T.eq(tocField(toc, "X-License"), "GPL-3.0-only", toc .. ": GPL-3.0-only")
		T.eq(tocField(toc, "SavedVariables"), nil, toc .. ": no saved variables")
		T.eq(tocField(toc, "Interface"), tocField("DaylightRecipes.toc", "Interface"), toc .. ": the same game version")
	end
	-- (The zip: both moved out of the DaylightRecipes folder, the gathering one first, from inside the data one.)
	local meta = read(".pkgmeta"):gsub("\r", "")
	local g = meta:find("DaylightRecipes/DaylightRecipes_Data/DaylightRecipes_GatherData: DaylightRecipes_GatherData", 1, true)
	local d = meta:find("DaylightRecipes/DaylightRecipes_Data: DaylightRecipes_Data", 1, true)
	T.ok(g ~= nil and d ~= nil and g < d, ".pkgmeta moves the gathering addon out first, then the data addon")
end)

-- ---- no data addon ------------------------------------------------------------------------------------
T.case("no data addon: nothing linked, HasData false, the gathering data missing and not asked again", function()
	local game = Game({})
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(Count(game.asked, "DaylightRecipes_Data"), 1, "asked for the data addon once, as it loads")
	T.eq(ns.HasData(), false, "HasData")
	T.eq(ns.LinkData(), false, "LinkData says so")
	for _, name in ipairs(ns.DATA_TABLES) do T.eq(ns[name], nil, "ns." .. name .. " stays nil") end
	T.eq(ns.DATA_TITLE, "Glowey's Recipes: Data", "the name the notices use")
	T.eq(ns.GATHER_TITLE, "Glowey's Recipes: Gathering Data", "and the gathering one's")
	T.eq(ns.GatherState(), "missing", "the gathering data: missing")
	T.eq(ns.NeedGather(), false, "NeedGather: no")
	T.eq(ns.NeedGather(), false, "still no")
	T.eq(Count(game.asked, "DaylightRecipes_GatherData"), 1, "asked for once, never again")
	Restore()
end)

T.case("a format we don't read is no data", function()
	for _, bad in ipairs({ { format = 2, tables = { Recipes = { [1] = {} } } }, { format = 1 }, "data" }) do
		Game({})
		DaylightRecipesData = bad
		DaylightRecipesGatherData = bad
		local ns = {}
		load("DataLink.lua", "DaylightRecipes", ns)
		T.eq(ns.HasData(), false, "HasData")
		T.eq(ns.Recipes, nil, "nothing linked")
		T.eq(ns.GatherZones, nil, "no gathering table either")
	end
	Restore()
end)

-- ---- the real data addons -------------------------------------------------------------------------------
T.case("the data addon loaded as Recipes loads, the gathering one on the first need: every table theirs", function()
	local game = Game({ DaylightRecipes_Data = "on", DaylightRecipes_GatherData = "on" })
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(game.loaded.DaylightRecipes_Data, true, "the data addon loaded as DataLink.lua loads")
	T.eq(game.loaded.DaylightRecipes_GatherData, nil, "the gathering one not yet")
	local dataNS = game.spaces.DaylightRecipes_Data
	T.ok(type(DaylightRecipesData) == "table" and DaylightRecipesData.format == 1, "Export.lua sets DaylightRecipesData, format 1")
	T.ok(DaylightRecipesData.tables == dataNS, "its tables are the data addon's namespace")
	T.eq(dataNS.ClientRecipes, nil, "Data/Client.lua merged its rows in and left")
	T.eq(ns.HasData(), true, "HasData")
	for _, name in ipairs(ns.DATA_TABLES) do
		if ns.GATHER_TABLES[name] then
			T.eq(ns[name], nil, "ns." .. name .. ": not yet")
		else
			T.ok(type(ns[name]) == "table" and ns[name] == dataNS[name], "ns." .. name .. " is the data addon's")
		end
	end
	T.ok(ns.GatherItems[2447] == true, "GatherItems: Peacebloom has a place to farm it")
	-- (Data/Client.lua's merge: one of the recipes past 300 ForeverRecipes' export leaves out.)
	T.ok(ns.Recipes[18629] ~= nil, "Runecloth Bandage (Data/Client.lua) is in ns.Recipes")
	local told = 0
	ns.OnGather(function() told = told + 1 end)
	T.eq(ns.GatherState(), "wait", "the gathering data: installed and on, not loaded yet")
	T.eq(ns.NeedGather(), true, "the first need loads it")
	T.eq(game.loaded.DaylightRecipes_GatherData, true, "loaded")
	local gatherNS = game.spaces.DaylightRecipes_GatherData
	T.ok(type(DaylightRecipesGatherData) == "table" and DaylightRecipesGatherData.tables == gatherNS, "Export.lua sets DaylightRecipesGatherData")
	for name in pairs(ns.GATHER_TABLES) do
		T.ok(type(ns[name]) == "table" and ns[name] == gatherNS[name], "ns." .. name .. " is the gathering addon's")
	end
	T.eq(told, 1, "the readers told once")
	T.eq(ns.GatherState(), "ready", "ready")
	T.eq(ns.NeedGather(), true, "asked again: here")
	T.eq(Count(game.asked, "DaylightRecipes_GatherData"), 1, "loaded once")
	Fire("ADDON_LOADED", "DaylightRecipes_GatherData")
	T.eq(told, 1, "still told once")
	Restore()
end)

T.case("in a fight: not loaded, then loaded as the fight ends", function()
	local game = Game({ DaylightRecipes_Data = "on", DaylightRecipes_GatherData = "on" })
	game.fight = true
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(ns.HasData(), true, "the main data loads with Recipes, as every addon loads (a /reload in a fight too)")
	local told = 0
	ns.OnGather(function() told = told + 1 end)
	T.eq(ns.NeedGather(), false, "in a fight: not now")
	T.eq(ns.NeedGather(), false, "nor on the next ask")
	T.eq(Count(game.asked, "DaylightRecipes_GatherData"), 0, "never asked for in the fight")
	T.eq(ns.GatherState(), "wait", "the pages say it loads after the fight")
	game.fight = false
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(game.loaded.DaylightRecipes_GatherData, true, "loaded as the fight ended")
	T.eq(told, 1, "and the readers told (the gathering page drawn again)")
	T.ok(type(ns.GatherZones) == "table", "the tables linked")
	Restore()
end)

T.case("the gathering addon turned off: missing, asked once", function()
	local game = Game({ DaylightRecipes_Data = "on", DaylightRecipes_GatherData = "off" })
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(ns.HasData(), true, "the main data is there")
	T.eq(ns.GatherState(), "missing", "the gathering data: turned off")
	T.eq(ns.NeedGather(), false, "not loaded")
	T.eq(ns.NeedGather(), false, "and not asked again")
	T.eq(Count(game.asked, "DaylightRecipes_GatherData"), 1, "one ask")
	T.eq(ns.GatherZones, nil, "nothing linked")
	Restore()
end)

T.case("an older data addon that loads by itself, after Recipes: linked as it arrives", function()
	local game = Game({})
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(ns.HasData(), false, "nothing yet")
	local space = {}
	for _, f in ipairs(tocFiles(DATA_TOC)) do load("DaylightRecipes_Data/" .. f, "DaylightRecipes_Data", space) end
	game.loaded.DaylightRecipes_Data = true
	Fire("ADDON_LOADED", "DaylightRecipes_Data")
	T.eq(ns.HasData(), true, "linked on its ADDON_LOADED")
	T.ok(ns.Recipes == space.Recipes, "the data addon's own")
	Restore()
end)

return T.done()
