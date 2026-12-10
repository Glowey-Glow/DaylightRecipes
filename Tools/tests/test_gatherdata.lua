-- The gathering data Tools/proflost.py writes: Glowey's Recipes: Gathering Data (an addon of its
-- own, DaylightRecipes_Data/DaylightRecipes_GatherData: Gather.lua) and Glowey's Recipes: Data's
-- Data/GatherItems.lua, read the way the addons load them: every table in the shape the README.md
-- gives, every key a row names there, nothing of ItemTree's (no "i<entry>" rows), Forever's new zones
-- marked as GatherLite's, the notices the licenses ask for kept in each file's header, and the
-- gathering addon loaded on demand only.
-- luacheck: globals ADDON_ROOT
-- luacheck: read globals T
local GATHER = "DaylightRecipes_Data/DaylightRecipes_GatherData/"
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/" .. GATHER .. "Gather.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, GATHER .. "Gather.lua not found")

local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
local ns = {}
local gather = read(GATHER .. "Gather.lua")
assert(loadstring(gather, "@Gather.lua"))("DaylightRecipes_GatherData", ns)
local itemsSrc = read("DaylightRecipes_Data/Data/GatherItems.lua")
assert(loadstring(itemsSrc, "@Data/GatherItems.lua"))("DaylightRecipes_Data", ns)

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
local function tocLines(file)
	local at, n = {}, 0
	for line in read(file):gsub("\r", ""):gmatch("[^\n]+") do
		if not line:find("^#") then
			n = n + 1
			at[line:gsub("\\", "/")] = n
		end
	end
	return at
end
local function tocField(file, field)
	return read(file):match("## " .. field:gsub("%-", "%%-") .. ":%s*([^\r\n]*)")
end

T.case("the gathering addon: Gather.lua then Export.lua, load on demand; GatherItems in the data addon", function()
	local at = tocLines(GATHER .. "DaylightRecipes_GatherData.toc")
	T.eq(at["Gather.lua"], 1, "Gather.lua first")
	T.eq(at["Export.lua"], 2, "Export.lua last")
	T.eq(tocField(GATHER .. "DaylightRecipes_GatherData.toc", "LoadOnDemand"), "1", "loaded on demand")
	T.eq(tocField(GATHER .. "DaylightRecipes_GatherData.toc", "X-License"), "GPL-3.0-only", "GPL-3.0-only")
	T.ok(read(GATHER .. "Export.lua"):find("_G.DaylightRecipesGatherData = { format = 1, tables = ns }", 1, true) ~= nil,
		"Export.lua sets DaylightRecipesGatherData")
	local data = tocLines("DaylightRecipes_Data/DaylightRecipes_Data.toc")
	T.ok(data["Data/GatherItems.lua"] ~= nil and data["Data/GatherItems.lua"] < data["Export.lua"], "GatherItems.lua before the data addon's Export.lua")
	T.eq(data["Data/Gather.lua"], nil, "the gathering tables are not in the data addon")
	T.eq(io.open(ROOT .. "/DaylightRecipes_Data/Data/Gather.lua", "r"), nil, "nor in its Data folder")
	-- (Its guide and disenchant tables were never read by Glowey's Recipes: no longer made.)
	T.eq(data["Data/Facts.lua"], nil, "no Facts.lua in the .toc")
	T.eq(io.open(ROOT .. "/DaylightRecipes_Data/Data/Facts.lua", "r"), nil, "nor in the folder")
end)

T.case("the notices: CMaNGOS, GatherLite, ForeverDB.net's 7(b) line", function()
	for _, f in ipairs({ { "Gather.lua", gather }, { "GatherItems.lua", itemsSrc } }) do
		local h = f[2]:sub(1, 6000)
		T.ok(h:find("\n%-%- Data: ForeverDB%.net %(https://foreverdb%.net%)") ~= nil, f[1] .. " keeps the ForeverDB.net line as it is")
		T.ok(h:find("CMaNGOS", 1, true) ~= nil or h:find("cMaNGOS", 1, true) ~= nil, f[1] .. ": and CMaNGOS'")
		T.ok(h:find("GPL-3.0-only", 1, true) ~= nil, f[1] .. ": and our own license")
	end
	T.ok(gather:sub(1, 6000):find("GatherLite (MIT, Copyright (c) 2019 Wuild)", 1, true) ~= nil, "Gather.lua: GatherLite's notice")
	for _, file in ipairs({ "DaylightRecipes_Data/LICENSE.md", GATHER .. "LICENSE.md" }) do
		local lic = read(file)
		T.ok(lic:find("Data from ForeverDB.net (https://foreverdb.net)", 1, true) ~= nil, file .. " shows ForeverDB.net's attribution")
		T.ok(lic:find("Copyright (c) 2019 Wuild", 1, true) ~= nil, file .. ": and GatherLite's MIT notice")
		T.ok(lic:find("GNU GENERAL PUBLIC LICENSE", 1, true) ~= nil and lic:find("Version 3, 29 June 2007", 1, true) ~= nil,
			file .. ": and the GPL's full text")
	end
end)

T.case("GatherItems: every item the gathering tables give, and no other", function()
	local want = {}
	for _, row in pairs(ns.GatherLoot) do
		for i = 1, #row, 3 do want[row[i]] = true end
	end
	for _, z in pairs(ns.GatherZones) do
		for item in pairs(z.cloth or {}) do want[item] = true end
	end
	local n = 0
	for item in pairs(want) do
		n = n + 1
		T.eq(ns.GatherItems[item], true, "named: " .. item)
	end
	for item, v in pairs(ns.GatherItems) do T.ok(want[item] and v == true, "a gathered item: " .. item) end
	T.ok(n > 150, "about 200 items: " .. n)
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
	T.ok(rows > 1400, "loot rows: " .. rows)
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
	-- (Professionally Lost 1.11.1's t<zone> rows: ItemTree's open-water catches.)
	for key in pairs(ns.GatherLoot) do T.ok(key:sub(1, 1) ~= "t", "no ItemTree catch row: " .. key) end
	T.ok(not gather:find('"t%d+"'), "no t<zone> key anywhere in the file")
	T.eq(ns.GatherZones[1411].fish[2]:sub(1, 1), "f", "Durotar's open water keeps the classic catch, not ItemTree's")
	T.ok(#ns.GatherLoot[ns.GatherZones[1411].fish[2]] > 0, "and that catch is there")
end)

T.case("GatherTerritory and GatherSides: whose ground, whose farm", function()
	T.eq(ns.GatherTerritory[1411], "H", "Durotar is the Horde's ground")
	T.eq(ns.GatherTerritory[1429], "A", "Elwynn Forest is the Alliance's")
	T.eq(ns.GatherTerritory[1433], nil, "Redridge Mountains is contested")
	local n = 0
	for zone, side in pairs(ns.GatherTerritory) do
		n = n + 1
		T.ok(int(zone) and (side == "A" or side == "H"), "a zone and a side: " .. zone)
	end
	T.ok(n >= 15, "zones with a side: " .. n)
	for entry, side in pairs(ns.GatherSides) do
		T.ok(ns.GatherMobs[entry] ~= nil and (side == "A" or side == "H"), "a known creature and a side: " .. entry)
	end
end)

-- 5.2.0: each spawn in the zone whose ground it is on (Tools/proflost.py zone_shapes: the world map's
-- zone highlights), before the levels' rule. Before, the Barrens' herbs round Lushwater Oasis and the
-- Wailing Caverns went to Mulgore (levels 6-9 nearer Peacebloom's than the Barrens' 10-25), and
-- Mulgore's gathering loop was drawn past its eastern ridge.
T.case("5.2.0 each spawn in the zone it stands in: Lushwater Oasis's herbs in the Barrens, not Mulgore", function()
	local DIG = {}
	local n = 0
	for b = 33, 126 do
		if b ~= 34 and b ~= 92 then DIG[b] = n n = n + 1 end
	end
	local function each(zone, entry, fn)
		for e, row in pairs(ns.GatherZones[zone].nodes) do
			if not entry or e == entry then
				local s = row[2]
				for i = 1, #s - 4, 5 do
					local a, b, c, d = s:byte(i, i + 3)
					fn((DIG[a] * 92 + DIG[b]) / 8463, (DIG[c] * 92 + DIG[d]) / 8463)
				end
			end
		end
	end
	-- (Bounds from the client's WorldMapOverlay: Mulgore's eastmost explored area, The Rolling Plains,
	-- ends at x 494 + 253 of 1002; the Barrens' Lushwater Oasis covers x 365-621, y 177-433 of 1002 x 668.)
	local MULGORE, BARRENS, SERPENTBLOOM = 1412, 1413, 13891
	local east = 0
	each(MULGORE, nil, function(x) if x > 747 / 1002 then east = east + 1 end end)
	T.ok(east <= 1, ("Mulgore: no herb or ore past its eastern ridge but the one only it lists (%d)"):format(east))
	local oasis = 0
	each(BARRENS, nil, function(x, y)
		if x > 365 / 1002 and x < 621 / 1002 and y > 177 / 668 and y < 433 / 668 then oasis = oasis + 1 end
	end)
	T.ok(oasis >= 350, ("the Barrens keep Lushwater Oasis's herbs and ores (%d points)"):format(oasis))
	local inMulgore, inBarrens = 0, 0
	each(MULGORE, SERPENTBLOOM, function() inMulgore = inMulgore + 1 end)
	each(BARRENS, SERPENTBLOOM, function() inBarrens = inBarrens + 1 end)
	T.eq(inMulgore, 0, "no Serpentbloom (the Wailing Caverns' mouth) in Mulgore")
	T.ok(inBarrens > 0, "Serpentbloom in the Barrens")
end)

-- 2026-12-09 (M2): the neighbors' spawns Professionally Lost's file pressed onto a map's edge are gone
-- (proflost.py edge_filter): Durotar's Mageroyal at x 0.2 (the Barrens' 45.3, 36.6), both Deadwind
-- Pass points at x 99.6; and in no zone more than a handful of edge points are left (real spawns on
-- the zone's own ground).
T.case("M2: herb and ore points piled on a map edge are dropped", function()
	local DIG = {}
	for v = 0, 91 do
		local b = v + 33
		if b >= 34 then b = b + 1 end
		if b >= 92 then b = b + 1 end
		DIG[b] = v
	end
	local E = 0.005
	local function edgeCount(zone, side)
		local n = 0
		for _, row in pairs(ns.GatherZones[zone] and ns.GatherZones[zone].nodes or {}) do
			local s = row[2]
			for i = 1, #s - 4, 5 do
				local a, b, c, d = s:byte(i, i + 3)
				local x, y = (DIG[a] * 92 + DIG[b]) / 8463, (DIG[c] * 92 + DIG[d]) / 8463
				if (side == "w" and x < E) or (side == "e" and x > 1 - E) or (side == nil and (x < E or x > 1 - E or y < E or y > 1 - E)) then
					n = n + 1
				end
			end
		end
		return n
	end
	T.eq(edgeCount(1411, "w"), 0, "Durotar: nothing on its west edge (the Barrens' Mageroyal)")
	T.eq(edgeCount(1430, "e"), 0, "Deadwind Pass: nothing on its east edge")
	local total = 0
	for zone, z in pairs(ns.GatherZones) do if not z.inst then total = total + edgeCount(zone) end end
	T.ok(total <= 40, ("edge points left in all zones: %d (61-91 before)"):format(total))
end)

return T.done()
