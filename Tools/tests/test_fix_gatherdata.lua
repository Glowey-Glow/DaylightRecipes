-- Regressions for CLAUDE_TEAM/NEXT_FIXES.md, the gathering data after 5.8.0, on the real generated files:
--   G1  six zones' level ranges, and Felwood no place for a level 16
--   G2  nodes the game has under a second id: what they give; a node by its name, never by one two different nodes share
--   G3  the skinning guide asks the skill the tooltips and the farming pages ask
-- The numbers are the plan's (researched there from the client's export); this file only holds the data to them.
-- Not here: the new nodes nobody has loot for yet (Indurium 19903, Heavy Thorium 566779, Demonsage 566786, Marefoil 566788,
-- Icecap 619105, Wilting Dreamfoil 677486, Wilting Mountain Silversage 677487).
-- "FAULT": a one-line break the case catches; "(guard)": passes on 5.8.0 too.
-- luacheck: no global
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local GATHER = "DaylightRecipes_Data/DaylightRecipes_GatherData/"
local HERB, MINE, SKIN = 182, 186, 393
local function Load(file, ns, addon) assert(loadfile(ADDON_ROOT .. "/" .. file))(addon or "DaylightRecipes", ns) end

-- Your professions, as the game lists them.
local HAVE = { { HERB, 300 }, { MINE, 300 } }
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i) return "Skill", 1, HAVE[i][2], 300, 0, 0, HAVE[i][1] end

-- Gathering.lua and GatherTips.lua over a table that has the data.
local function Pages(ns)
	ns.ok = true
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.API, ns.me = {}, { On = function() end }
	ns.Get = function(key) return key == "gatherTips" end
	ns.Faction = function() return "A" end
	Load("Zone.lua", ns)
	Load("Gathering.lua", ns)
	Load("GatherTips.lua", ns)
	return ns.Gathering, ns.GatherTips
end
local ns = { ok = true }
Load(GATHER .. "Gather.lua", ns, "DaylightRecipes_GatherData")
Load("DaylightRecipes_Data/Data/GatherItems.lua", ns, "DaylightRecipes_Data")
Load("GatherLanes.lua", ns)
local G, GT = Pages(ns)

-- ---- G1 --------------------------------------------------------------------------------------------------------
-- FAULT: a zone's range taken from every creature near it, its neighbors' too (Felwood 18-51).
T.case("G1 the six zones' level ranges", function()
	local wrong = {}
	for _, z in ipairs({ { 1448, 47, 54, "Felwood" }, { 1439, 11, 19, "Darkshore" }, { 2482, 55, 60, "Mount Hyjal" },
		{ 1430, 50, 57, "Deadwind Pass" }, { 2521, 1, 12, "Zephras Isle" }, { 1450, 50, 60, "Moonglade" } }) do
		local got = ns.GatherZones[z[1]]
		T.ok(got ~= nil, "(" .. z[4] .. " is in the data)")
		if got.lo ~= z[2] or got.hi ~= z[3] then
			wrong[#wrong + 1] = ("%s %s-%s, not %d-%d"):format(z[4], tostring(got.lo), tostring(got.hi), z[2], z[3])
		end
	end
	T.eq(table.concat(wrong, "; "), "", "their ranges")
end)

T.case("G1 a level 16 with Herbalism 220 isn't sent to Felwood", function()
	local list = G.LevelZones(HERB, 220, { level = 16, faction = "A", here = 1439, skills = { [HERB] = 220 } })
	T.ok(#list > 0, "(there is an answer)")
	-- (With `level` the row says itself which level it asks for first.)
	for _, z in ipairs(list) do T.ok(z.zone ~= 1448 or z.level ~= nil, "Felwood only with the level it asks for") end
end)

-- ---- G2 --------------------------------------------------------------------------------------------------------
-- { the second id, the known node, its skill }
local SECOND = {
	{ 3724, 1618, 1 }, { 3725, 1617, 1 }, { 3726, 1619 }, { 3727, 1620 }, { 3729, 1621 }, { 3730, 1622 },
	{ 3763, 1731, 1 }, { 2055, 1731, 1 }, { 3764, 1732, 65 }, { 103711, 1732, 65 }, { 2054, 1732, 65 }, { 105569, 1733, 75 },
	{ 1667, 1610, 65 }, { 150080, 1734, 155 }, { 176645, 2040, 175 }, { 150079, 2040, 175 }, { 150081, 2047, 230 }, { 181108, 2047, 230 },
	{ 176643, 324, 245 }, { 150082, 324, 245 }, { 176642, 142141, 220 }, { 176636, 142142, 230 }, { 176637, 142145, 250 },
	{ 176638, 176583, 260 }, { 176639, 176584, 270 }, { 176640, 176586, 280 }, { 176641, 176587, 285 },
}
local ALL_SKILLS = { [HERB] = 300, [MINE] = 300 }

-- FAULT: a second id left out (its tooltip has no line of ours), or given another node's skill or loot.
T.case("G2 a known node under its second id gives what the known one gives, at the same skill", function()
	local missing = {}
	for _, s in ipairs(SECOND) do
		local known, second = G.NodeLoot(s[2], ALL_SKILLS), G.NodeLoot(s[1], ALL_SKILLS)
		T.ok(known ~= nil, "(node " .. s[2] .. " is in the data)")
		if not second then
			missing[#missing + 1] = s[1]
		else
			T.eq(second[1].line, known[1].line, s[1] .. ": the profession")
			T.eq(second[1].need, known[1].need, s[1] .. ": the skill")
			if s[3] then T.eq(second[1].need, s[3], s[1] .. ": the skill in the client's Lock table") end
			T.eq(second[1].loot[1], known[1].loot[1], s[1] .. ": the material")
		end
	end
	-- (Its name has no source, only that the game has it.)
	if not G.NodeLoot(103713, ALL_SKILLS) then missing[#missing + 1] = 103713 end
	T.eq(table.concat(missing, " "), "", "ids that give nothing")
end)

T.case("G2 the plan's two: 176645 with Mining 300, 3724 with Herbalism 1", function()
	T.ok(G.NodeLoot(176645, { [MINE] = 300 }) ~= nil, "176645")
	local herb = G.NodeLoot(3724, { [HERB] = 1 })
	T.ok(herb ~= nil, "3724")
	T.eq(herb[1].difficulty, 1, "3724: orange at 1")
	T.eq(G.NodeLoot(176645, { [HERB] = 300 }), nil, "without Mining: nothing")
end)

-- FAULT: `entry = entry or G.NodeByName(name)`: an id the data hasn't is kept, and its name never asked.
T.case("G2 an id nobody knows: the node its name stands for", function()
	local list = GT.ForNode(999999, "Copper Vein")
	T.ok(list ~= nil, "Copper Vein under an unknown id: its lines")
	T.eq(list[1].loot[1], G.NodeLoot(1731, ALL_SKILLS)[1].loot[1], "copper")
	T.eq(GT.ForNode(999999, "No Such Vein"), nil, "a name nobody knows either: none")
	T.eq(GT.ForNode(999999), nil, "and no name: none")
end)

-- FAULT: a name two different nodes share answered with either: the wrong skill and loot on a tooltip.
T.case("G2 a name is only asked where it is one node's alone", function()
	local small = { GatherZones = {}, GatherMobs = {}, GatherLoot = { a = { 1, 100, 1 }, b = { 2, 100, 1 }, c = { 3, 100, 1 } },
		GatherNodes = { [10] = { 1, "a", HERB, "Twin" }, [11] = { 100, "b", HERB, "Twin" }, [12] = { 50, "c", HERB, "Solo" },
			[13] = { 50, "c", HERB, "Solo" } } }
	local _, tips = Pages(small)
	local function Item(entry, name)
		local list = tips.ForNode(entry, name)
		return list and list[1].loot[1]
	end
	T.eq(Item(99, "Solo"), 3, "an unknown id, one node's name (under two ids): its material")
	T.eq(Item(nil, "Solo"), 3, "no id: the same")
	T.eq(Item(99, "Twin"), nil, "an unknown id, a name of two different nodes: nothing")
	T.eq(Item(nil, "Twin"), nil, "no id: nothing either")
	T.eq(Item(11, "Solo"), 2, "a known id counts, whatever the name")
	T.eq(Item(10, "Twin"), 1, "a known id with a shared name: its own")
end)

-- ---- G3 --------------------------------------------------------------------------------------------------------
-- The guide's own source for a creature at a skill, wherever it is.
local function Guided(npc, skill)
	for _, z in ipairs(G.GuideZones(SKIN, skill, { side = "A" })) do
		for _, src in ipairs(z.targets) do if src.entry == npc then return src end end
	end
end

-- FAULT: the skill by a creature's middle level: the guide sends you to one your knife fails on half the time.
T.case("G3 creature 2071 (levels 19 and 20): the guide asks the skill G.Need asks", function()
	local need
	for _, src in ipairs(G.Sources(2318) or {}) do
		if src.kind == "mob" and src.entry == 2071 then need = select(2, G.Need(src)) end
	end
	T.eq(need, 100, "(G.Need: its highest level's)")
	local src = Guided(2071, 100)
	T.ok(src ~= nil, "(the guide has it at 100)")
	T.eq(src.req, need, "the same skill in the guide")
	T.eq(src.level, 19, "its level for your own safety stays the middle one")
	T.eq(Guided(2071, 95), nil, "at 95 it isn't one yet")
end)

GetProfessions, GetProfessionInfo = nil, nil
return T.done()
