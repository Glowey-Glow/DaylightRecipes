-- Glowey's Recipes without its data and with it: DataLink.lua over the real data addon
-- (DaylightRecipes_Data: its .toc's files and Export.lua, loaded as the game loads that addon, into
-- a namespace of its own), and the .toc lines that make the two separate addons. Without the data
-- addon's global (not installed, or turned off) or with a format we don't read, no table is linked
-- and ns.HasData() is false (the pages' notice: test_window_smoke.lua's "no data addon" case);
-- with it, every table the code reads is the data addon's own, not a copy.
-- luacheck: globals ADDON_ROOT DaylightRecipesData
-- luacheck: read globals T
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

-- ---- the two .toc files ------------------------------------------------------------------------------
T.case("two addons: Recipes' .toc lists no data file, the data addon's no Recipes code", function()
	local own = tocFiles("DaylightRecipes.toc")
	T.eq(own[1], "Libs/GloweyLib/ErrorTag.lua", "GloweyLib's ErrorTag.lua first")
	T.eq(own[2], "DataLink.lua", "DataLink.lua right after it")
	for _, f in ipairs(own) do
		T.ok(not f:find("Data/", 1, true) and not f:find("DaylightRecipes_Data", 1, true), "not a data file: " .. f)
	end
	local deps = tocField("DaylightRecipes.toc", "OptionalDeps") or ""
	T.ok((", " .. deps .. ","):find(", DaylightRecipes_Data,", 1, true) ~= nil, "OptionalDeps names DaylightRecipes_Data: " .. deps)
	T.ok(tocField("DaylightRecipes.toc", "Dependencies") == nil, "and Recipes runs without it (no Dependencies)")
	local data = tocFiles("DaylightRecipes_Data/DaylightRecipes_Data.toc")
	T.eq(data[#data], "Export.lua", "the data addon's Export.lua last")
	for _, f in ipairs(data) do
		T.ok(f:find("^Data/") or f == "Export.lua", "the data addon loads only its data: " .. f)
	end
	T.eq(tocField("DaylightRecipes_Data/DaylightRecipes_Data.toc", "X-License"), "GPL-3.0-only", "the data addon is GPL-3.0-only")
	T.eq(tocField("DaylightRecipes_Data/DaylightRecipes_Data.toc", "SavedVariables"), nil, "with no saved variables")
end)

-- ---- no data addon ------------------------------------------------------------------------------------
T.case("no data addon: nothing linked, HasData false", function()
	DaylightRecipesData = nil
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(ns.HasData(), false, "HasData")
	T.eq(ns.LinkData(), false, "LinkData says so")
	for _, name in ipairs(ns.DATA_TABLES) do T.eq(ns[name], nil, "ns." .. name .. " stays nil") end
	T.eq(ns.DATA_TITLE, "Glowey's Recipes: Data", "the name the notices use")
end)

T.case("a format we don't read is no data", function()
	for _, bad in ipairs({ { format = 2, tables = { Recipes = { [1] = {} } } }, { format = 1 }, "data" }) do
		DaylightRecipesData = bad
		local ns = {}
		load("DataLink.lua", "DaylightRecipes", ns)
		T.eq(ns.HasData(), false, "HasData")
		T.eq(ns.Recipes, nil, "nothing linked")
	end
	DaylightRecipesData = nil
end)

-- ---- the real data addon -------------------------------------------------------------------------------
T.case("the data addon loaded first: every table linked, the data addon's own", function()
	DaylightRecipesData = nil
	local dataNS = {}
	for _, f in ipairs(tocFiles("DaylightRecipes_Data/DaylightRecipes_Data.toc")) do
		load("DaylightRecipes_Data/" .. f, "DaylightRecipes_Data", dataNS)
	end
	T.ok(type(DaylightRecipesData) == "table" and DaylightRecipesData.format == 1, "Export.lua sets DaylightRecipesData, format 1")
	T.ok(DaylightRecipesData.tables == dataNS, "its tables are the data addon's namespace")
	T.eq(dataNS.ClientRecipes, nil, "Data/Client.lua merged its rows in and left")
	local ns = {}
	load("DataLink.lua", "DaylightRecipes", ns)
	T.eq(ns.HasData(), true, "HasData")
	for _, name in ipairs(ns.DATA_TABLES) do
		T.ok(type(ns[name]) == "table" and ns[name] == dataNS[name], "ns." .. name .. " is the data addon's")
	end
	-- (Data/Client.lua's merge: one of the recipes past 300 ForeverRecipes' export leaves out.)
	T.ok(ns.Recipes[18629] ~= nil, "Runecloth Bandage (Data/Client.lua) is in ns.Recipes")
	DaylightRecipesData = nil
end)

return T.done()
