-- Forever's own gathering content and the Forever guides' leveling bands (owner approval 2026-12-14 of the
-- wow-professions.com review, D1, D2, D4), on the real generated files:
--   * D1: EG Link's players' loot windows (DaylightRecipes_Data/Tools/eggather.py, run by proflost.py) add
--     Riverglades' and Zephras Isle's skinnable creatures, the Riverglades gnolls' Silk, and Forever's
--     starter nodes (Poor Copper Vein, Wilted Peacebloom, Stunted Silverleaf; skill from the client's Lock
--     table through EG Link's object_details);
--   * D2: Forever's bonus materials (Pyrite, Pristine Leather and the rest) get a gather source, and every
--     chance EG Link gave is named in GatherEstimate, so the pages add "Chances Recorded by Players";
--   * D4: GatherLanes.lua's bands follow wow-professions.com's Forever guides where the owner chose them
--     (Tools/lanes.py's SITE_FOREVER), and every zone a band names has something of that profession to gather.
-- Facts (EG Link, data/wowf, all builds added up, pulled 2026-12-14; the client export 1.60.1.71309):
--   Glade Viper 263307, levels 37-38, 77 skins: Medium Leather 4234 62 times; Redridge gnolls 255769/255770/
--   255772/255774 drop Silk 4306 at Riverglades (2548); Hippogryph Youth 251291 (22 skins) and Protector
--   251284 at Zephras Isle (2521); Poor Copper Vein 562111: object_details lock 38 = Lock row 38 Mining 1;
--   Wilted Peacebloom 656160 / Stunted Silverleaf 656161: lock 29 = Herbalism 1; Copper Vein 1731: Pyrite
--   249391 5 times in 277 windows; Rabid Dire Wolf 565: Pristine Leather 249427 once in 81 skins.
-- luacheck: globals ADDON_ROOT C_Map UnitLevel GetProfessions GetProfessionInfo C_Item wipe
-- luacheck: read globals T
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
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
local function load(file, ns, addon)
	assert(loadstring(read(file), "@" .. file))(addon or "DaylightRecipes", ns)
end

-- The real data, and the real Gathering.lua over it.
local ns = { ok = true }
load(GATHER .. "Gather.lua", ns, "DaylightRecipes_GatherData")
load("DaylightRecipes_Data/Data/GatherItems.lua", ns, "DaylightRecipes_Data")
load("GatherLanes.lua", ns)
ns.Faction = function() return "A" end
load("Zone.lua", ns)
load("Gathering.lua", ns)
local G = ns.Gathering

local function rowOf(key, item)
	local rows = ns.GatherLoot[key] or {}
	for i = 1, #rows, 3 do
		if rows[i] == item then return rows[i + 1], rows[i + 2] end
	end
end
local function skinKey(npc)
	local mob = ns.GatherMobs[npc]
	for i = 3, #(mob or {}), 2 do
		if mob[i] == 393 then return mob[i + 1] end
	end
end

T.case("D1: Riverglades' and Zephras Isle's skinnable creatures, with their spawns", function()
	local viper = ns.GatherMobs[263307]
	T.ok(viper ~= nil, "Glade Viper is in the data")
	T.eq(viper and viper[1], 37, "its lowest level")
	T.eq(viper and viper[2], 38, "its highest")
	local key = skinKey(263307)
	T.ok(key ~= nil, "it is skinned")
	local pct = rowOf(key, 4234)
	T.ok(type(pct) == "number" and math.abs(pct - 100 * 62 / 77) < 0.01, "Medium Leather: 62 of 77 skins: " .. tostring(pct))
	T.ok(G.Estimate(key, 4234), "a chance from players' loot windows")
	local z = ns.GatherZones[2548]
	T.ok(z.mobs[263307] ~= nil and z.mobs[263307][1] > 0, "it spawns in Riverglades")
	for _, npc in ipairs({ 263343, 262473, 262477, 255901 }) do
		T.ok(z.mobs[npc] ~= nil and skinKey(npc) ~= nil, "Riverglades' skinnable creature " .. npc)
	end
	for _, npc in ipairs({ 251291, 251284 }) do
		T.ok(ns.GatherZones[2521].mobs[npc] ~= nil and skinKey(npc) ~= nil, "Zephras Isle's hippogryph " .. npc)
	end
	-- (Rares and creatures with under 5 skins stay out: Ombassa 263315 is a rare, Hyjal Bear 244525 has 1 skin.)
	T.eq(ns.GatherMobs[263315], nil, "a rare stays out")
	T.eq(ns.GatherMobs[244525], nil, "1 skin is too few for a chance")
	-- What the page does with it: Riverglades is a place to skin Medium Leather at skill 185-190.
	local found = false
	for _, src in ipairs(G.Sources and G.Sources(4234) or {}) do
		if src.kind == "mob" and src.entry == 263307 then found = true end
	end
	T.ok(found, "Medium Leather's sources include the Glade Viper")
end)

T.case("D1: the Riverglades gnolls' Silk", function()
	local cloth = ns.GatherZones[2548].cloth
	T.ok(cloth ~= nil and cloth[4306] ~= nil, "Riverglades has Silk droppers")
	local band
	for _, b in ipairs(cloth and cloth[4306] or {}) do
		if b[2] <= 37 and b[3] >= 37 then band = b end
	end
	T.ok(band ~= nil, "a band holding the gnolls (levels 35-38)")
	T.ok(band and band[4] > 0 and band[5] > 0 and band[5] < 2, "kills and Silk a kill")
	T.eq(band and band[7], 7, "humanoids (creature_details type 7)")
	T.ok(ns.GatherItems[4306], "Silk has a place to farm it")
end)

T.case("D1: Forever's starter nodes, skill from the client's Lock table", function()
	local cases = { { 562111, 1, 186, "Poor Copper Vein", 2770, 1411 }, { 656160, 1, 182, "Wilted Peacebloom", 2447, 1420 },
		{ 656161, 1, 182, "Stunted Silverleaf", 765, 1429 } }
	for _, c in ipairs(cases) do
		local node = ns.GatherNodes[c[1]]
		T.ok(node ~= nil, c[4] .. " is in the data")
		if node then
			T.eq(node[1], c[2], c[4] .. ": skill")
			T.eq(node[3], c[3], c[4] .. ": its profession")
			T.eq(node[4], c[4], c[4] .. ": its English name")
			T.eq(rowOf(node[2], c[5]), 100, c[4] .. ": every window gave " .. c[5])
			T.ok(G.Estimate(node[2], c[5]), c[4] .. ": a chance from players' loot windows")
			T.ok(ns.GatherZones[c[6]].nodes[c[1]] ~= nil, c[4] .. ": spawns in " .. c[6])
		end
	end
	T.ok(ns.GatherZones[2521].nodes[562111] ~= nil, "Poor Copper Vein on Zephras Isle too")
end)

T.case("D2: Forever's bonus materials have a gather source, marked as players' records", function()
	-- Copper Vein: its own row now, the classic rows kept, Pyrite added.
	local key = ns.GatherNodes[1731][2]
	T.eq(rowOf(key, 2770), 100, "Copper Ore as before (classic)")
	T.ok(not G.Estimate(key, 2770), "the classic chance is not marked")
	local pct = rowOf(key, 249391)
	T.ok(type(pct) == "number" and math.abs(pct - 100 * 5 / 277) < 0.01, "Pyrite: 5 of 277 windows: " .. tostring(pct))
	T.ok(G.Estimate(key, 249391), "Pyrite's chance is marked")
	-- The shared classic row other veins use is left as it was. (Copper Vein's further entries have its row.)
	local shared, further = 0, { [2055] = true, [3763] = true, [103713] = true }
	for entry, node in pairs(ns.GatherNodes) do
		if node[2] == key and entry ~= 1731 and not (further[entry] and node[4] == "Copper Vein") then shared = shared + 1 end
	end
	T.eq(shared, 0, "the row with Pyrite is Copper Vein's own")
	T.ok(rowOf(skinKey(565), 249427) ~= nil, "Pristine Leather from the Rabid Dire Wolf")
	T.ok(G.Estimate(skinKey(565), 249427), "marked")
	for _, item in ipairs({ 249391, 249399, 249425, 249426, 249427, 249428, 249429 }) do
		T.ok(ns.GatherItems[item], "a place to farm " .. item)
	end
end)

T.case("every EG Link chance is named in GatherEstimate, and only those", function()
	local n = 0
	for key, items in pairs(ns.GatherEstimate) do
		T.ok(ns.GatherLoot[key] ~= nil, key .. ": a loot row")
		for item in pairs(items) do
			n = n + 1
			T.ok(rowOf(key, item) ~= nil, key .. ": gives " .. item)
		end
	end
	T.ok(n > 50, "chances named: " .. n)
	for key, rows in pairs(ns.GatherLoot) do
		if key:find("^[eo]%d+$") then
			-- (A source's own row: EG Link's whole row, or a classic copy with the bonus.)
			local any = false
			for i = 1, #rows, 3 do any = any or G.Estimate(key, rows[i]) end
			T.ok(any, key .. ": a row EG Link added to")
		elseif key:find("^[cfgs]%d+$") then
			T.eq(ns.GatherEstimate[key], nil, key .. ": a classic row has no players' chance")
		end
	end
end)

T.case("the credit EG Link's license asks, in each file that carries its facts", function()
	local line = "Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0"
	T.ok(read(GATHER .. "Gather.lua"):sub(1, 3000):find(line, 1, true) ~= nil, "Gather.lua")
	T.ok(read("DaylightRecipes_Data/Data/GatherItems.lua"):sub(1, 3000):find(line, 1, true) ~= nil, "GatherItems.lua")
end)

local function band(line, side, from, to)
	for _, b in ipairs(ns.GatherBands[line][side]) do
		if b[1] == from and b[2] == to then return b end
	end
end
local function has(b, zone)
	for _, z in ipairs(b and b[3] or {}) do if z == zone then return true end end
	return false
end

T.case("D4: the Forever guides' bands", function()
	for _, side in ipairs({ "A", "H" }) do
		T.ok(has(band(186, side, 1, 65), 2521), side .. " Mining 1-65: Zephras Isle")
		T.ok(has(band(186, side, 125, 175), 2548), side .. " Mining 125-175: Riverglades")
		T.ok(has(band(182, side, 1, 70), 2521), side .. " Herbalism 1-70: Zephras Isle")
		T.ok(has(band(393, side, 150, 225), 1424), side .. " Skinning 150-225: Hillsbrad Foothills")
		T.ok(has(band(393, side, 225, 250), 1444), side .. " Skinning 225-250: Feralas")
		T.ok(has(band(393, side, 250, 300), 1449), side .. " Skinning from 250: Un'Goro Crater")
		T.eq(band(393, side, 280, 300), nil, side .. ": not from 280")
	end
	T.ok(has(band(186, "A", 65, 125), 1437), "Alliance Mining 65-125: Wetlands")
	T.ok(has(band(186, "H", 65, 125), 1421), "Horde Mining 65-125: Silverpine Forest")
	T.ok(has(band(393, "A", 150, 225), 1431), "Alliance Skinning 150-225: Duskwood")
	for _, b in ipairs(ns.GatherBands[393].A) do T.ok(not has(b, 1417), "Arathi Highlands is no Alliance Skinning band") end
	-- The page's guide pick follows them: Hillsbrad is a guide zone for Skinning at 170.
	T.ok(G.BandZones(393, 170, "A")[1424], "G.BandZones: Hillsbrad at Skinning 170")
	T.ok(G.BandZones(186, 150, "H")[2548], "G.BandZones: Riverglades at Mining 150")
end)

-- A band pointing at a zone with nothing of that profession to gather is a bug (the brief's rule): each zone of
-- each band has a node of the profession (its skill) or a skinnable creature (G.SkinNeed of its highest level)
-- that gives skill points somewhere in the band (G.Band > 0: under 100 past it).
T.case("every band's zones have something of that profession to gather in the band", function()
	local function gives(line, zone, from, to)
		local z = ns.GatherZones[zone]
		if not z then return false end
		if line == 393 then
			for entry in pairs(z.mobs or {}) do
				local mob = ns.GatherMobs[entry]
				for i = 3, #mob, 2 do
					if mob[i] == 393 then
						local req = G.SkinNeed(mob[2])
						if req <= to and req + 100 > from then return true end
					end
				end
			end
		else
			for entry in pairs(z.nodes or {}) do
				local node = ns.GatherNodes[entry]
				if node[3] == line and node[1] and node[1] <= to and node[1] + 100 > from then return true end
			end
		end
		return false
	end
	local n = 0
	for line, sides in pairs(ns.GatherBands) do
		for side, list in pairs(sides) do
			for _, b in ipairs(list) do
				for _, zone in ipairs(b[3]) do
					n = n + 1
					T.ok(gives(line, zone, b[1], b[2]), ("%d %s %d-%d: zone %d has something to gather"):format(line, side, b[1], b[2], zone))
				end
			end
		end
	end
	T.ok(n > 60, "zones checked: " .. n)
end)

-- What the page shows: an EG Link chance carries the note in Also From and Gathered From.
T.case("the page: a chance from players' loot windows carries the note", function()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local world = { ok = true,
		GatherLoot = { g1502 = { 2770, 100, 1 }, o1731 = { 2770, 100, 1, 249391, 1.805, 1 }, g1505 = { 2772, 100, 1, 249391, 0, 1 } },
		GatherNodes = { [1731] = { 1, "o1731", 186, "Copper Vein" }, [1732] = { 65, "g1502", 186, "Tin Vein" } },
		GatherMobs = {},
		GatherZones = { [100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10,
			nodes = { [1731] = { 12, "!!!!\"" }, [1732] = { 4, "!!!!\"" } } } },
		GatherEstimate = { o1731 = { [249391] = true } },
		GatherTerritory = {}, GatherLanes = { A = {}, H = {} }, GatherBands = {} }
	world.Faction = function() return "A" end
	load("Zone.lua", world)
	load("Gathering.lua", world)
	world.Get = function() return nil end
	world.L = setmetatable({}, { __index = function(_, k) return k end })
	world.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	world.Tips = { LineName = function(line) return ({ [186] = "Mining" })[line] end }
	world.ItemNameOf = function(id) return "Item " .. id end
	world.Calc = { ItemInfo = function(id) return "Item " .. id end }
	world.Doc = setmetatable({ Color = function() return 1, 1, 1 end, ItemName = function(id) return "Item " .. id, "icon" end },
		{ __index = function() return Any end })
	world.Queue = { Needs = function() return {} end }
	world.Store = { Char = function() return {} end, Count = function() return { mine = 0 } end }
	world.PolestarNames = { quest = {} }
	world.ProfLost = {}
	world.API, world.me = Any, { On = function() end }
	C_Map = { GetMapInfo = function() return { name = "Littlewood" } end, GetBestMapForUnit = function() return 100 end }
	setmetatable(world, { __index = function() return Any end })
	load("Ranks.lua", world)
	load("GatherTips.lua", world)
	load("Where.lua", world)
	load("Pages.lua", world)
	load("GatherLoop.lua", world)
	load("GatherPage.lua", world)
	world.Gathering.Forget()
	local GP = world.GatherPage
	local function Tip(fn)
		local t = { lines = {}, pairs = {} }
		local tip = { AddLine = function(_, s) t.lines[#t.lines + 1] = s end, AddDoubleLine = function(_, l, r) t.pairs[l] = r end }
		fn(tip)
		function t.has(s) for _, v in ipairs(t.lines) do if v == s then return true end end return false end
		return t
	end
	local from = Tip(function(tip) GP.FromLines(tip, 249391) end)
	T.ok(from.has("Gathered From"), "Pyrite: Gathered From")
	T.eq(from.pairs["Item 2770 Node"], "2%", "Copper Vein, 1.8%")
	T.ok(from.has("Chances Recorded by Players"), "the note under it")
	local ore = Tip(function(tip) GP.FromLines(tip, 2770) end)
	T.ok(ore.has("Gathered From"), "Copper Ore: Gathered From")
	T.ok(not ore.has("Chances Recorded by Players"), "a classic chance: no note")
	local others, own, players = world.Gathering.Drops(2770, { o1731 = true })
	T.ok(players, "G.Drops: a row with an EG Link chance says so")
	T.eq(others[1] and others[1].item, 249391, "Pyrite among the vein's other drops")
	local _, _, plain = world.Gathering.Drops(2772, { g1505 = true })
	T.ok(not plain, "a classic row alone: not players'")
	T.ok(own ~= nil, "Copper Ore's own chance")
	C_Map = nil
end)

return T.done()
