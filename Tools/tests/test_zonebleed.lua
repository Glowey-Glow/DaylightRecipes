-- Each spawn in the zone it belongs to, on the real data (DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua, made by
-- Tools/proflost.py's assign_zones from the client's UiMapAssignment): a zone no longer lists the
-- spawns of a neighbor whose map rectangle overlaps its own (the review of 2026-11-27: Black Lotus in
-- Elwynn Forest, Mulgore first for Medium Leather, the Barrens' creatures in Mulgore; 21% of creature
-- spawns more than 8 levels outside their zone's range).
-- luacheck: globals ADDON_ROOT
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local ns = { ok = true }
load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", ns)
load("GatherLanes.lua", ns)
ns.Faction = function() return "H" end
load("Zone.lua", ns)
load("Gathering.lua", ns)
local G, Z = ns.Gathering, ns.GatherZones
local ELWYNN, BURNING_STEPPES, MULGORE, BARRENS = 1429, 1428, 1412, 1413
local BLACK_LOTUS = 176589
local MEDIUM_LEATHER = 2319

T.case("Black Lotus grows in Burning Steppes, not in Elwynn Forest", function()
	T.eq(Z[ELWYNN].nodes and Z[ELWYNN].nodes[BLACK_LOTUS], nil, "none in Elwynn Forest")
	T.ok(Z[BURNING_STEPPES].nodes[BLACK_LOTUS] ~= nil, "Burning Steppes keeps its own")
	local list = G.Farm(13468, { level = 60, faction = "A", skills = { [182] = 300 } })
	for _, f in ipairs(list or {}) do T.ok(f.zone ~= ELWYNN, "Farm in Zone never sends you to Elwynn Forest for it") end
end)

T.case("Medium Leather: Mulgore is not where to farm it", function()
	for _, side in ipairs({ "H", "A" }) do
		local list = G.Farm(MEDIUM_LEATHER, { level = 20, faction = side, skills = { [393] = 100 } })
		T.ok(list and list[1] ~= nil, side .. ": somewhere to farm it")
		T.ok(list[1].zone ~= MULGORE, side .. ": not Mulgore first")
		for _, f in ipairs(list) do T.ok(f.zone ~= MULGORE, side .. ": Mulgore not among its zones") end
	end
end)

T.case("the Barrens' creatures stay in the Barrens", function()
	-- (Ornery Plainstrider, levels 16-17: the Barrens' own.)
	T.eq(Z[MULGORE].mobs[3245], nil, "not in Mulgore")
	T.ok(Z[BARRENS].mobs[3245] ~= nil, "in the Barrens")
	-- Mulgore's creatures are Mulgore's levels (6-9), give or take a few: one odd spawn at most.
	local far = 0
	for entry, row in pairs(Z[MULGORE].mobs) do
		local m = ns.GatherMobs[entry]
		if m[1] > Z[MULGORE].hi + 8 then far = far + row[1] end
	end
	T.ok(far <= 2, "Mulgore lists no Barrens creatures (" .. far .. " spawns over level 17)")
end)

T.case("creature spawns fit their zone's levels", function()
	local total, far = 0, 0
	for _, z in pairs(Z) do
		if not z.inst and z.lo and z.hi then
			for entry, row in pairs(z.mobs or {}) do
				local m = ns.GatherMobs[entry]
				if m then
					total = total + row[1]
					if m[1] > z.hi + 8 or m[2] < z.lo - 8 then far = far + row[1] end
				end
			end
		end
	end
	T.ok(total > 10000, "(the data has its creatures: " .. total .. " spawns)")
	T.ok(far / total < 0.05, ("under 5%% more than 8 levels outside their zone's range (%.1f%%, was 21%%)"):format(far / total * 100))
end)

return T.done()
