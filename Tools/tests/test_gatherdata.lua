-- The gathering data Tools/proflost.py writes (DaylightRecipes_Data/Data/Gather.lua and Facts.lua),
-- read the way the data addon loads it: every table in the shape its README.md gives, every key a
-- row names there, nothing of ItemTree's (no "i<entry>" rows), Forever's new zones marked as
-- GatherLite's, and the notices the licenses ask for kept in each file's header.
-- luacheck: globals ADDON_ROOT
-- luacheck: read globals T
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/DaylightRecipes_Data/Data/Gather.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "DaylightRecipes_Data/Data/Gather.lua not found")

local function read(file)
	local f = assert(io.open(ROOT .. "/DaylightRecipes_Data/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
local ns = {}
local gather, facts = read("Data/Gather.lua"), read("Data/Facts.lua")
assert(loadstring(gather, "@Data/Gather.lua"))("DaylightRecipes_Data", ns)
assert(loadstring(facts, "@Data/Facts.lua"))("DaylightRecipes_Data", ns)

local function num(v) return type(v) == "number" and v == v end
local function int(v) return num(v) and v == math.floor(v) end
-- Base-92 points: 5 characters each, every one a digit (ASCII 33-126, not " or \).
local function points(s)
	if type(s) ~= "string" or #s == 0 or #s % 5 ~= 0 then return false end
	for i = 1, #s do
		local b = s:byte(i)
		if b < 33 or b > 126 or b == 34 or b == 92 then return false end
	end
	return true
end

T.case("the files are in the data addon's .toc, before Export.lua", function()
	local toc = read("DaylightRecipes_Data.toc"):gsub("\r", "")
	local at = {}
	local n = 0
	for line in toc:gmatch("[^\n]+") do
		if not line:find("^#") then
			n = n + 1
			at[line:gsub("\\", "/")] = n
		end
	end
	T.ok(at["Data/Gather.lua"] ~= nil and at["Data/Facts.lua"] ~= nil, "both listed")
	T.ok(at["Data/Gather.lua"] < at["Export.lua"] and at["Data/Facts.lua"] < at["Export.lua"], "before Export.lua")
end)

T.case("the notices: CMaNGOS, GatherLite, ForeverDB.net's 7(b) line, GUIDZ", function()
	local head = gather:sub(1, 6000)
	T.ok(head:find("\n%-%- Data: ForeverDB%.net %(https://foreverdb%.net%)") ~= nil, "Gather.lua keeps the ForeverDB.net line as it is")
	T.ok(head:find("GatherLite (MIT, Copyright (c) 2019 Wuild)", 1, true) ~= nil, "and GatherLite's notice")
	T.ok(head:find("CMaNGOS", 1, true) ~= nil or head:find("cMaNGOS", 1, true) ~= nil, "and CMaNGOS'")
	T.ok(head:find("GPL-3.0-only", 1, true) ~= nil, "and our own license")
	local fhead = facts:sub(1, 6000)
	T.ok(fhead:find("\n%-%- Data: ForeverDB%.net %(https://foreverdb%.net%)") ~= nil, "Facts.lua keeps the guides' ForeverDB.net line")
	T.ok(fhead:find("GUIDZ, MIT License, Copyright (c) 2026 Martin Pipal", 1, true) ~= nil, "and GUIDZ's notice")
	local lic = read("LICENSE.md")
	T.ok(lic:find("Data from ForeverDB.net (https://foreverdb.net)", 1, true) ~= nil, "LICENSE.md shows ForeverDB.net's attribution")
	T.ok(lic:find("Copyright (c) 2019 Wuild", 1, true) ~= nil and lic:find("Copyright (c) 2026 Martin Pipal", 1, true) ~= nil,
		"and both MIT notices")
end)

T.case("GatherLoot: flat triples of item, chance and count; nothing of ItemTree's", function()
	local rows = 0
	for key, row in pairs(ns.GatherLoot) do
		rows = rows + 1
		T.ok(type(key) == "string" and key:find("^[cfgs]%d+$") ~= nil, "a loot key of a kept kind: " .. tostring(key))
		T.ok(type(row) == "table" and #row > 0 and #row % 3 == 0, key .. ": item, chance, count, ...")
		for i = 1, #row, 3 do
			T.ok(int(row[i]) and row[i] > 0, key .. ": an item id")
			T.ok(num(row[i + 1]) and row[i + 1] > 0 and row[i + 1] <= 100, key .. ": a chance in percent")
			T.ok(num(row[i + 2]) and row[i + 2] > 0, key .. ": an average count")
		end
	end
	T.ok(rows > 1500, "loot rows: " .. rows)
end)

T.case("GatherMobs and GatherNodes: their loot is there", function()
	local mobs, skin = 0, 0
	for entry, row in pairs(ns.GatherMobs) do
		mobs = mobs + 1
		T.ok(int(entry) and int(row[1]) and int(row[2]) and row[1] <= row[2], entry .. ": its levels")
		T.ok(#row >= 4 and #row % 2 == 0, entry .. ": at least one skill line and loot key")
		for i = 3, #row, 2 do
			T.ok(row[i] == 393 or row[i] == 185 or row[i] == 182 or row[i] == 186, entry .. ": a gathering line")
			T.ok(ns.GatherLoot[row[i + 1]] ~= nil, entry .. ": its loot row " .. tostring(row[i + 1]))
			if row[i] == 393 then skin = skin + 1 end
		end
	end
	T.ok(mobs > 1000 and skin > 600, "creatures: " .. mobs .. ", skinnable: " .. skin)
	local nodes = 0
	for entry, row in pairs(ns.GatherNodes) do
		nodes = nodes + 1
		T.ok(row[1] == false or int(row[1]), entry .. ": its skill, or false for a pool")
		T.ok(ns.GatherLoot[row[2]] ~= nil, entry .. ": its loot")
		T.ok(row[3] == 182 or row[3] == 186 or row[3] == 356, entry .. ": Herbalism, Mining or Fishing")
		T.ok(type(row[4]) == "string" and row[4] ~= "", entry .. ": its English name (matched, never shown)")
		T.ok((row[1] == false) == (row[3] == 356), entry .. ": only pools have no skill")
	end
	T.ok(nodes >= 50, "nodes: " .. nodes)
	T.eq(ns.GatherNodes[1618][1], 1, "Peacebloom needs skill 1")
	T.eq(ns.GatherNodes[2040][3], 186, "Mithril Deposit is Mining's")
end)

T.case("GatherZones: sizes, levels, spawns and points", function()
	local zones, gl = 0, {}
	for id, z in pairs(ns.GatherZones) do
		zones = zones + 1
		T.ok(int(id) and int(z.map) and num(z.w) and num(z.h) and z.w > 0 and z.h > 0, id .. ": its map and size")
		T.ok(int(z.lo) and int(z.hi) and z.lo <= z.hi, id .. ": its levels")
		T.eq(id >= 100000, z.inst ~= nil, id .. ": an instance, and only one, has inst")
		if z.from then gl[id] = z.from end
		for _, kind in ipairs({ "mobs", "nodes" }) do
			for entry, e in pairs(z[kind] or {}) do
				T.ok(type(e) == "table" and num(e[1]) and e[1] > 0 and points(e[2]), id .. " " .. kind .. " " .. entry .. ": spawns, points")
				local known = kind == "mobs" and ns.GatherMobs[entry] or ns.GatherNodes[entry]
				T.ok(known ~= nil, id .. " " .. kind .. " " .. entry .. ": a known " .. kind)
			end
		end
		if z.fish then T.ok(num(z.fish[1]) and ns.GatherLoot[z.fish[2]] ~= nil, id .. ": its fishing level and catch") end
		for item, bands in pairs(z.cloth or {}) do
			for _, b in ipairs(bands) do
				T.ok(int(item) and int(b[1]) and int(b[2]) and int(b[3]) and num(b[4]) and num(b[5]) and points(b[6]),
					id .. " cloth " .. item .. ": need, levels, kills, per kill, points")
				T.ok(b[8] == nil or b[8] == "A" or b[8] == "H", id .. " cloth " .. item .. ": a faction, if any")
				T.ok(type(b[7]) == "number", id .. " cloth " .. item .. ": a creature type, no names")
			end
		end
	end
	T.ok(zones >= 70, "zones: " .. zones)
	for _, id in ipairs({ 2482, 2521, 2548, 2652 }) do T.eq(gl[id], "GatherLite", id .. " is marked as GatherLite's") end
	local n = 0
	for _ in pairs(gl) do n = n + 1 end
	T.eq(n, 4, "and only Forever's four new zones")
	T.ok(ns.GatherZones[1429].nodes[1731] ~= nil, "Elwynn Forest has Copper Veins")
end)

T.case("nothing of ItemTree's, nor of the creature with no loot", function()
	for key in pairs(ns.GatherLoot) do T.ok(key:sub(1, 1) ~= "i" and key ~= "x393", "no ItemTree row: " .. key) end
	T.ok(not gather:find('"i%d+"'), "no i<entry> key anywhere in the file")
	T.eq(ns.GatherMobs[69], nil, "Timber Wolf (only ItemTree's skins) is left out")
	T.eq(ns.GatherMobs[256492], nil, "Fernfeather (no loot) is left out")
end)

T.case("Facts.lua: the clean guide facts and disenchant tables", function()
	for spell, spec in pairs(ns.GuideSpecs) do T.ok(int(spell) and int(spec), "a recipe and its specialization") end
	for tool, also in pairs(ns.GuideTools) do
		T.ok(int(tool) and type(also) == "table" and #also > 0, tool .. ": the items that serve for it")
	end
	for item, spell in pairs(ns.GuidePrep) do T.ok(int(item) and int(spell), "a material and the recipe that makes it") end
	for _, name in ipairs({ "GuideRare", "GuideCooldown" }) do
		for item, yes in pairs(ns[name]) do T.ok(int(item) and yes == true, name .. ": an item marked") end
	end
	for g, row in pairs(ns.DisenchantGroups) do T.ok(int(g) and #row % 3 == 0 and #row > 0, "group " .. g) end
	for q, band in pairs(ns.DisenchantBands) do
		T.ok(type(band.armor) == "table" and type(band.weapon) == "table", "quality " .. q .. ": armor and weapon bands")
		for _, b in ipairs(band.armor) do T.ok(ns.DisenchantGroups[b[2]] ~= nil, "a band's group is known") end
	end
	-- (Nothing that went in with ItemTree's rows: no learn levels, trainers, fees, vendors or prices.)
	for _, bad in ipairs({ "learn", "npcs", "fee", "vendors", "seller", "limited" }) do
		T.ok(not facts:find("%f[%w]" .. bad .. "%s*="), "no " .. bad .. " field")
	end
end)

return T.done()
