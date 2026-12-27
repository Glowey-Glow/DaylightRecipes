-- Alts, stage 1: whether a gathering zone suits an alt's level (Gathering.lua's G.ZoneFor, AltSources.Zone, Store.SaveLevel), from
-- CLAUDE_TEAM/ALTS_BUILD_PLAN.md, part 3, and ALTS_DESIGN.md, 0b, written before the code.
--   Z1 the level against the zone's low one   Z2 an easy and a hard zone       Z3 a zone the skill can use
--   Z4 no level, no range: unknown            Z5 zones nobody is sent to       Z6 the creature's own level
--   Z7 the player's own guide and ZoneFor agree, for every zone of the data and every level from 1 to 60
--   Z8 the level is saved                     Z9 an alt's own level, skill and side, and this character's
--   Z10, Z11 fishing (ALTS_FIXES_20261226.md, 2): only a zone whose base + 95 the skill has, in open water and for a pool
-- Real: Gathering.lua, Store.lua, AltSources.lua and, in Z7, the data's zones with their levels and grounds. The test's own: small
-- worlds. The rule by hand: fine while the zone's low level is at most 2 over the character's; short counts to the low level itself.
-- Not here: the words (test_alt_lines); that a zone too high doesn't stop a list (test_alt_sources S10, test_worklists).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local HERB, SKIN, FISH = 182, 393, 356
local function Load(file, ns) assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", ns) end
local function Find(...)
	for _, file in ipairs({ ... }) do
		local f = io.open(ADDON_ROOT .. "/" .. file, "rb")
		if f then
			f:close()
			return file
		end
	end
	error("not there yet: " .. (...), 2)
end
local function P(x, y, n)   -- one point, as the data writes it (base 92; test_gatherpage's)
	local function d(v)
		local b = v + 33
		if b >= 34 then b = b + 1 end
		if b >= 92 then b = b + 1 end
		return string.char(b)
	end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(n or 1)
end
local SPOT = P(0.5, 0.5)

-- A zone of 2 km2 with these nodes (entry -> spawns).
local function Zone(lo, hi, nodes, more)
	local z = { map = 0, w = 2000, h = 1000, lo = lo, hi = hi, nodes = {} }
	for entry, n in pairs(nodes or {}) do z.nodes[entry] = { n, SPOT } end
	for k, v in pairs(more or {}) do z[k] = v end
	return z
end
-- Node 10 asks 1, node 11 asks 150: both give item 1. Creature 20 (35 and 36, skinned: 180) gives item 3. The water "f1" gives
-- item 5, and node 12, a fishing pool, item 6.
local function World(zones, land, off)
	local ns = { ok = true, Faction = function() return "A" end,
		GatherLoot = { g1 = { 1, 100, 1 }, s1 = { 3, 90, 1 }, f1 = { 5, 50, 1 }, p1 = { 6, 85, 1 } },
		GatherNodes = { [10] = { 1, "g1", HERB, "Testbloom" }, [11] = { 150, "g1", HERB, "Highweed" }, [12] = { false, "p1", FISH, "Test School" } },
		GatherMobs = { [20] = { 35, 36, SKIN, "s1" } }, GatherZones = zones, GatherTerritory = land or {} }
	if off then ns.Ignore = { Zones = function() return off end, Items = function() end } end
	Load("Zone.lua", ns)
	Load("Gathering.lua", ns)
	T.ok(ns.Gathering.ZoneFor ~= nil, "G.ZoneFor is there")
	return ns.Gathering, ns
end
local function Who(level, skill, side) return { level = level, faction = side or "A", skills = { [HERB] = skill or 300, [SKIN] = 300 } } end
local function Said(a) return a and ("%s %s %d"):format(tostring(a.zone), tostring(a.state), a.short or 0) or "none" end

-- FAULT: +3 for +2 (Where to Farm's rule), or `short` counted to the low level less 2.
T.case("Z1 a zone of 30-39: fine at 30 and 28, three short at 27, eight at 22", function()
	local G = World{ [100] = Zone(30, 39, { [10] = 30 }) }
	local a = G.ZoneFor(1, Who(30))
	T.eq(a.zone .. " " .. a.lo .. "-" .. a.hi, "100 30-39", "the zone and its levels")
	for level, want in pairs({ [60] = "100 fine 0", [30] = "100 fine 0", [28] = "100 fine 0", [27] = "100 short 3", [22] = "100 short 8" }) do
		T.eq(Said(G.ZoneFor(1, Who(level))), want, "level " .. level)
	end
end)

-- FAULT: the richest zone named, whatever its level; or, with none that suits, the first one instead of the lowest.
T.case("Z2 the same herb in an easy and a hard zone: the one that suits; none does: the lowest", function()
	local G = World{ [100] = Zone(30, 39, { [10] = 400 }), [200] = Zone(10, 20, { [10] = 30 }), [300] = Zone(20, 30, { [10] = 90 }) }
	T.eq(Said(G.ZoneFor(1, Who(12))), "200 fine 0", "level 12: the easy one, poorer as it is")
	T.eq(Said(G.ZoneFor(1, Who(5))), "200 short 5", "level 5: the lowest, five short")
	T.eq(G.ZoneFor(1, Who(40)).state, "fine", "level 40: fine")
end)

-- FAULT: the skill not asked: the easy zone named, whose herb the alt can't pick.
T.case("Z3 a zone counts only if the alt's skill can take the herb there", function()
	local G = World{ [100] = Zone(30, 39, { [10] = 30 }), [200] = Zone(10, 20, { [11] = 30 }) }
	T.eq(Said(G.ZoneFor(1, Who(12, 149))), "100 short 18", "149: only the hard zone's herb")
	T.eq(Said(G.ZoneFor(1, Who(12, 150))), "200 fine 0", "150: the easy zone's too")
end)

-- FAULT: `Safe` as it is: no level or no range is "true", so fine.
T.case("Z4 no saved level, or a zone without a range: unknown, never fine", function()
	local G = World{ [100] = Zone(1, 5, { [10] = 30 }) }
	T.eq(G.ZoneFor(1, { faction = "A", skills = { [HERB] = 300 } }).state, "unknown", "no level, even for a zone of 1-5")
	G = World{ [100] = Zone(nil, nil, { [10] = 30 }) }
	T.eq(G.ZoneFor(1, Who(60)).state, "unknown", "no range, even at 60")
	G = World{ [100] = Zone(nil, nil, { [10] = 300 }), [200] = Zone(10, 20, { [10] = 30 }) }
	T.eq(Said(G.ZoneFor(1, Who(20))), "200 fine 0", "one with a range that suits goes before it")
end)

-- FAULT: any one of the exclusions left out.
T.case("Z5 never the other side's ground, an instance, a capital, the starting isle, a tiny map, a blacklisted zone", function()
	local herb = { [10] = 400 }
	local zones = { [101] = Zone(1, 5, herb), [100900] = Zone(1, 5, herb, { inst = 900 }), [1453] = Zone(1, 5, herb), [2521] = Zone(1, 5, herb),
		[102] = Zone(1, 5, herb, { w = 500, h = 500 }), [103] = Zone(1, 5, herb) }
	local G = World(zones, { [101] = "H" }, { [103] = true })
	T.eq(Said(G.ZoneFor(1, Who(60))), "none", "no other zone has it: none is named")
	zones[200] = Zone(40, 50, { [10] = 30 })
	G = World(zones, { [101] = "H" }, { [103] = true })
	T.eq(Said(G.ZoneFor(1, Who(5))), "200 short 35", "the one that is left")
	T.eq(Said(G.ZoneFor(1, Who(5, 300, "H"))), "101 fine 0", "the Horde's ground, for one of the Horde")
end)

-- FAULT: only the zone's low level looked at.
T.case("Z6 a creature far over the alt in a low zone: not fine", function()
	local G = World{ [100] = Zone(5, 12, {}, { mobs = { [20] = { 60, SPOT } } }) }
	local a = G.ZoneFor(3, Who(10))
	T.ok(a == nil or a.state ~= "fine", "level 10 against creatures of 35 and 36")
	T.eq(G.ZoneFor(3, Who(40)).state, "fine", "level 40: fine")
end)

-- FAULT: a rule of ZoneFor's own beside Safe, or the data's range where G.ZONE_LEVELS has another.
T.case("Z7 every zone of the data, levels 1 to 60, both sides: fine exactly where the player's own guide goes", function()
	local data = {}
	Load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	-- (Every real zone with its size, levels and ground, and one herb of its own in it: item, node and zone share a number.)
	local ns = { ok = true, GatherLoot = {}, GatherNodes = {}, GatherZones = {}, GatherTerritory = data.GatherTerritory }
	local zones = {}
	for id, z in pairs(data.GatherZones) do
		zones[#zones + 1] = id
		ns.GatherLoot["g" .. id] = { id, 100, 1 }
		ns.GatherNodes[id] = { 1, "g" .. id, HERB, "Herb " .. id }
		ns.GatherZones[id] = { map = z.map, w = z.w, h = z.h, lo = z.lo, hi = z.hi, inst = z.inst, nodes = { [id] = { 30, SPOT } } }
	end
	table.sort(zones)
	for _, side in ipairs({ "A", "H" }) do
		ns.Faction = function() return side end
		Load("Zone.lua", ns)
		Load("Gathering.lua", ns)
		local G, wrong, fine = ns.Gathering, {}, 0
		for level = 1, 60 do
			local goes = {}
			for _, z in ipairs(G.GuideZones(HERB, 1, { level = level, side = side })) do goes[z.zone] = true end
			for _, id in ipairs(zones) do
				local a = G.ZoneFor(id, Who(level, 1, side))
				local says = a ~= nil and a.state == "fine"
				if says then fine = fine + 1 end
				if says ~= (goes[id] == true) then wrong[#wrong + 1] = id .. "@" .. level end
			end
		end
		T.eq(table.concat(wrong, " ", 1, math.min(#wrong, 8)), "", side .. ": the two agree")
		T.ok(fine > 500, side .. ": (and not by finding nothing: " .. fine .. ")")
	end
	-- (Two zones whose range was far too low at one end: build plan, part 6.)
	T.eq(ns.Gathering.ZoneFor(1448, Who(16, 1, "H")).state, "short", "Felwood at 16")
	T.eq(ns.Gathering.ZoneFor(1430, Who(34, 1, "H")).state, "short", "Deadwind Pass at 34")
end)

-- ---- the saved level and an alt's zone, over the real Store ------------------------------------------------------------
local ME, MOO = "Player-1-0000000A", "Player-1-0000000B"
local LEVEL = 22
local function Saved()
	GetCurrentRegion = function() return 1 end
	RegionalUniqueNamesEnabled = function() return true end
	C_GameRules = { IsGameRuleActive = function() return false end }
	Enum = Enum or {}
	Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
	GetRealmName = function() return "" end
	UnitGUID = function() return ME end
	UnitName = function() return "Main" end
	UnitClass = function() return "Mage", "MAGE" end
	UnitFactionGroup = function() return "Alliance" end
	UnitLevel = function() return LEVEL end
	DaylightRecipesDB = {}
	local _, ns = World({ [100] = Zone(30, 39, { [10] = 400 }), [200] = Zone(10, 20, { [11] = 30 }) })
	ns.state, ns.Recipes = {}, {}
	ns.Get, ns.Print, ns.Changed = function() end, function() end, function() end
	ns.ShowingPlan = function() return false end
	LoadGloweyLib(ns)
	Load("Locales/Locales.lua", ns)
	local frames, plain = {}, CreateFrame
	CreateFrame = function(...)
		local f = plain(...)
		frames[#frames + 1] = f
		return f
	end
	local ok, err = pcall(Load, "Store.lua", ns)
	CreateFrame = plain
	if not ok then error(err, 0) end
	function ns.Tell(event, ...)
		local heard = false
		for _, f in ipairs(frames) do
			local on = f:GetScript("OnEvent")
			if on and EVENTS[event] and EVENTS[event][f] then
				heard = true
				on(f, event, ...)
			end
		end
		return heard
	end
	return ns, ns.Store
end

-- FAULT: UnitLevel("player") read at PLAYER_LEVEL_UP: still the old level then.
T.case("Z8 the level: saved at login, then from the event's own number; nothing wipes it", function()
	LEVEL = 22
	local ns, Store = Saved()
	ns.Tell("PLAYER_LOGIN")
	T.eq(Store.Char().level, 22, "at login")
	local version = Store.version
	T.ok(ns.Tell("PLAYER_LEVEL_UP", 23), "a level gained is heard")
	T.eq(Store.Char().level, 23, "the event's 23, while UnitLevel still says 22")
	T.ok(Store.version > version, "what hangs on the version is worked out again")
	version = Store.version
	Store.SaveLevel(24)
	T.eq(Store.Char().level, 24, "SaveLevel itself")
	T.ok(Store.version > version, "and its version")
	Store.SaveLevel(nil)
	Store.SaveLevel(0)
	T.eq(Store.Char().level, 24, "no number: the saved one stays")
end)

-- FAULT: G.You() handed on: the player's own level, skill and side.
T.case("Z9 AltSources.Zone: by the alt's own level, skill and side", function()
	LEVEL = 60
	local file = Find("Modules/AltSources.lua", "AltSources.lua")
	local ns, Store = Saved()
	ns.Tell("PLAYER_LOGIN")
	Store.Char().gather = { [HERB] = { skill = 300, max = 300, at = GAME.clock } }
	ns.RouteData = { Gather = function(item) return item == 1 and "herb" or nil end, KIND_LINE = { herb = HERB }, Makers = function() end }
	Load(file, ns)
	local c = { name = "Moo", named = true, faction = "A", rules = "US-PvE", level = 12, prof = {}, known = {}, bags = {}, bank = {}, mail = {},
		gather = { [HERB] = { skill = 149, max = 150, at = GAME.clock } } }
	Store.DB().chars[MOO] = c
	Store.version = Store.version + 1
	T.eq(Said(ns.AltSources.Zone(MOO, 1)), "100 short 18", "level 12, Herbalism 149: the hard zone, 18 short")
	c.gather[HERB].skill = 150
	Store.version = Store.version + 1
	T.eq(Said(ns.AltSources.Zone(MOO, 1)), "200 fine 0", "150: the easy zone")
	c.level = nil
	Store.version = Store.version + 1
	T.eq(ns.AltSources.Zone(MOO, 1).state, "unknown", "no level saved yet: unknown")
	-- The plan's vector: the hard zone alone (skill 149), low level 30.
	c.gather[HERB].skill = 149
	for level, want in pairs({ [28] = "100 fine 0", [27] = "100 short 3" }) do
		c.level = level
		Store.version = Store.version + 1
		T.eq(Said(ns.AltSources.Zone(MOO, 1)), want, "level " .. level)
	end
	T.eq(Said(ns.AltSources.Zone(ME, 1)), "100 fine 0", "this character: level 60 and Herbalism 300, the richer zone")
	T.eq(ns.AltSources.Zone("Player-1-0000FFFF", 1), nil, "nobody of that GUID: no answer")
end)

-- ---- fishing ---------------------------------------------------------------------------------------------------------
-- (Asked as the pages ask for an alt: AltSources.Zone, here over a Store of the test's own with one alt of level 60.)
local function ZoneOfAlt(ns)
	local c = { name = "Moo", level = 60, prof = {}, known = {} }
	ns.Store = { version = 0, Alts = function() return { [MOO] = c } end }
	Load(Find("Modules/AltSources.lua", "AltSources.lua"), ns)
	return function(item, skill, side)
		c.faction, c.gather = side or "A", { [FISH] = { skill = skill, max = 300, at = GAME.clock } }
		ns.Store.version = ns.Store.version + 1
		return ns.AltSources.Zone(MOO, item)
	end
end
local function Asked(zones) return ZoneOfAlt((select(2, World(zones)))) end

-- FAULT: a pool taken for Fishing 1, no base for 0, or open water from its lowest need (base - 4) on.
T.case("Z10 a fishing zone counts from its base + 95; a pool where the zone has no base never does", function()
	local At = Asked{ [100] = Zone(30, 39, {}, { fish = { 55, "f1" } }), [200] = Zone(10, 20, {}, { fish = { -20, "f1" } }) }
	for skill, want in pairs({ [1] = "none", [74] = "none", [75] = "200 fine 0", [149] = "200 fine 0" }) do
		T.eq(Said(At(5, skill)), want, "open water, at " .. skill)
	end
	At = Asked{ [100] = Zone(30, 39, {}, { fish = { 55, "f1" } }) }
	T.eq(Said(At(5, 149)) .. ", " .. Said(At(5, 150)), "none, 100 fine 0", "base 55 alone: at 149 and 150")
	At = Asked{ [300] = Zone(10, 20, { [12] = 400 }) }
	for _, skill in ipairs({ 1, 95, 300 }) do T.eq(Said(At(6, skill)), "none", "a pool with no base, at " .. skill) end
	At = Asked{ [300] = Zone(10, 20, { [12] = 400 }), [400] = Zone(30, 39, { [12] = 5 }, { fish = { 130, "f1" } }) }
	T.eq(Said(At(6, 224)), "none", "and one of base 130, at 224")
	T.eq(Said(At(6, 225)), "400 fine 0", "at 225: that one, poorer as it is")
end)

-- FAULT: the richest pool named, whatever its zone's base.
T.case("Z11 the project's data: Stonescale Eel in Stranglethorn Vale from 225; Firefin Snapper never in Hillsbrad below 150", function()
	local EEL, FIREFIN = 13422, 6359
	local ns = { ok = true, Faction = function() return "A" end }
	Load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", ns)
	Load("Zone.lua", ns)
	Load("Gathering.lua", ns)
	local Zoned = ZoneOfAlt(ns)
	local function At(item, skill, side) return Said(Zoned(item, skill, side)) end
	for _, side in ipairs({ "A", "H" }) do
		for _, skill in ipairs({ 1, 136, 224 }) do T.eq(At(EEL, skill, side), "none", side .. ": Eel at " .. skill) end
		T.eq(At(EEL, 225, side), "1434 fine 0", side .. ": Eel at 225")
		T.eq(At(FIREFIN, 74, side), "none", side .. ": Firefin at 74")
	end
	-- (The Barrens are the Horde's ground: no zone for an alt of the Alliance until 150.)
	for _, skill in ipairs({ 75, 136, 149 }) do
		T.eq(At(FIREFIN, skill, "H"), "1413 fine 0", "H: Firefin at " .. skill .. ", in the Barrens")
		T.eq(At(FIREFIN, skill, "A"), "none", "A: Firefin at " .. skill)
	end
	local a = Zoned(FIREFIN, 150, "A")
	T.ok(a and ns.GatherZones[a.zone].fish[1] + 95 <= 150, "A: Firefin at 150: a zone whose base is 55 at most")
end)

return T.done()
