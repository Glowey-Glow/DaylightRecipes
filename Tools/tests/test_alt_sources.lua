-- Alts, stage 1: who can get a material (AltSources.lua, Can.Need), from CLAUDE_TEAM/ALTS_BUILD_PLAN.md, part 3, and
-- ALTS_DESIGN.md, 0a and 6, written before the code.
--   S1 the skill at the need  S2 the order  S3 not known is neither yes nor no  S4 a recipe has to be known
--   S5 a need nobody knows    S6 who and what never counts     S7 it follows the saved data and writes none of it
--   S8 how far an alt gets on a route written out here         S9 the same on a real Alchemy route
--   S10 what may be sent      S11 an empty list of professions  S12 the plan's step vector, and nobody at all
--   S13 skinning: up to creature level 20 only Skinning 100 is a yes (ALTS_WAVE1.md's ruling)
--   S14 a gathering list refuses what can only be made         S15 a craft list asks for the recipe that was sent
--   S16 Able, for an alt and for this character
--   S17 to S22 an alt's fishing (ALTS_FIXES_20261226.md, 2): yes only from a zone's base + 95, in open water and in a pool; the
--       player's own answers stay as they are
--   S23 Route: an item whose data never comes is let go 10 seconds after the last ask, once (test_route_alts R8b: all of it comes)
-- Real: Store.lua, Can.lua, RouteData.lua, Gathering.lua, RoutePage.StepPlaces, the recipes and the gathering data. The test's
-- own: the saved characters. The skill an herb asks is read here from the nodes themselves, never from the new code.
-- Not here: a recipe's cooldown (the plan's answers have no field for it), the words (test_alt_lines), zones (test_alt_zone).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local HERB, MINE, ALCHEMY, SMITH = 182, 186, 171, 164
local VIAL = 3371
local ME, MOO, TAL, ZUG, KIM = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C", "Player-1-0000000D", "Player-1-0000000E"
local ODD, ODD_NODE = 990900, 990901      -- an herb of the test's own, whose node says no skill
local SKIN, HIDE20, HIDE21 = 393, 990910, 990911      -- the test's own hides: from a creature of level 20, and from one of 21
local BAR, SMELT = 2840, 2657             -- Copper Bar, Smelt Copper (Mining)
local FISHING, EEL, FIREFIN, BASS = 356, 13422, 6359, 13756      -- Stonescale Eel, Raw Firefin Snapper (pools too), Raw Summer Bass (none)
local DRY, DRY_NODE = 990920, 990921      -- the test's own fish: open water of base 330, and a pool in a zone with no base
local NOW = GAME.clock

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
local function Dump(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Dump(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- ---- one world for the whole file ----------------------------------------------------------------------------------
local W, BOUND, HIDDEN = nil, {}, {}      -- (HIDDEN: items whose data the game hasn't loaded)
local function World()
	if W then return W end
	-- (Asked first: without the file every case fails here, not after a world and a solve each.)
	local file = Find("Modules/AltSources.lua", "AltSources.lua")
	local w = RW.World{ line = ALCHEMY, skill = 1, max = 75, level = 60, gatherData = true }
	local ns = w.ns
	w.PriceAll(10)
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function(line) return RW.NAME[line] or "Profession" end }
	PG.Load(ns, "RoutePage.lua")
	w.plan = w.Route.Solve(ALCHEMY)
	-- An herb whose node says no skill, in Elwynn. (Gathering.lua anew: its list of sources may be made already.)
	ns.GatherLoot.odd = { ODD, 100, 1 }
	ns.GatherNodes[ODD_NODE] = { nil, "odd", HERB, "Oddweed" }
	local _, other = next(ns.GatherZones[1429].nodes)
	ns.GatherZones[1429].nodes[ODD_NODE] = { 40, other[2] }
	-- Two creatures of the test's own to skin, there too.
	local zone = ns.GatherZones[1429]
	zone.mobs = zone.mobs or {}
	for level, hide in pairs({ [20] = HIDE20, [21] = HIDE21 }) do
		ns.GatherLoot["hide" .. level] = { hide, 100, 1 }
		ns.GatherMobs[990900 + level] = { level, level, SKIN, "hide" .. level }
		zone.mobs[990900 + level] = { 40, other[2] }
	end
	-- A fish of its own. (An item only a pool has isn't a fish to RouteData: this one is in one open water too, of base 330.)
	ns.GatherLoot.dry = { DRY, 85, 1 }
	ns.GatherNodes[DRY_NODE] = { false, "dry", FISHING, "Odd School" }
	for id, z in pairs(ns.GatherZones) do
		if not z.fish and not z.inst and (not w.dry or id < w.dry) then w.dry = id end
	end
	assert(w.dry, "(a zone with no base)")
	ns.GatherZones[w.dry].nodes = ns.GatherZones[w.dry].nodes or {}
	ns.GatherZones[w.dry].nodes[DRY_NODE] = { 40, other[2] }
	for id, z in pairs(ns.GatherZones) do
		if z.fish and z.fish[1] == 330 and (not w.sea or id < w.sea) then w.sea = id end
	end
	local sea = ns.GatherLoot[ns.GatherZones[w.sea].fish[2]]
	sea[#sea + 1], sea[#sea + 2], sea[#sea + 3] = DRY, 5, 1
	if type(ns.GatherItems) == "table" then for _, item in ipairs({ ODD, HIDE20, HIDE21, DRY }) do ns.GatherItems[item] = true end end
	PG.Load(ns, "Gathering.lua")
	ns.RouteData.ForgetGather()
	-- The real Store over a saved table of the test's own.
	GetCurrentRegion = function() return 1 end
	RegionalUniqueNamesEnabled = function() return true end
	C_GameRules = { IsGameRuleActive = function() return false end }
	Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
	GetRealmName = function() return "" end
	UnitGUID = function() return ME end
	UnitName = function() return "Main" end
	UnitClass = function() return "Mage", "MAGE" end
	function GetItemInfo(id)
		if HIDDEN[id] then return nil end
		return "Item" .. id, nil, 1, nil, nil, nil, nil, nil, nil, nil, 0, nil, nil, BOUND[id] and 1 or 0
	end
	DaylightRecipesDB = {}
	local first = #w.frames
	PG.Load(ns, "Store.lua")
	for i = first + 1, #w.frames do
		local on = w.frames[i]:GetScript("OnEvent")
		if on then on(w.frames[i], "PLAYER_LOGIN") end
	end
	first = #w.frames
	PG.Load(ns, file)
	w.made = #w.frames - first
	W = w
	return w
end

-- An alt's saved record. o: name, skill (Herbalism; false: read, without it), gather, prof, known, level, rules, faction, at.
local function Alt(o)
	local gather = o.gather
	if gather == nil and o.skill ~= nil then
		gather = o.skill and { [HERB] = { skill = o.skill, max = o.max or 300, at = o.at or NOW } } or { [MINE] = { skill = 1, max = 75, at = NOW } }
	end
	return { name = o.name or "Moo", named = true, faction = o.faction or "A", rules = o.rules or "US-PvE", class = "MAGE", level = o.level or 60,
		prof = o.prof or {}, known = o.known or {}, gather = gather or nil, bags = {}, bank = {}, mail = {}, bagsAt = o.at or NOW }
end
-- The account's other characters are these alone.
local function Alts(list)
	local w = World()
	local chars = w.ns.Store.DB().chars
	for guid in pairs(chars) do if guid ~= ME then chars[guid] = nil end end
	for guid, c in pairs(list) do chars[guid] = c end
	w.ns.Store.version = w.ns.Store.version + 1
	return w.ns.AltSources, w
end

-- The lowest skill a node of `line` with `item` in it asks.
local function Asks(item, line)
	local low
	for _, node in pairs(World().ns.GatherNodes) do
		if node[3] == line and node[1] then
			local rows = World().ns.GatherLoot[node[2]] or {}
			for i = 1, #rows, 3 do
				if rows[i] == item and (not low or node[1] < low) then low = node[1] end
			end
		end
	end
	return low
end
-- An herb by its node, checked to ask what the case is written for.
local function Herb(entry, asks)
	local ns = World().ns
	local item = ns.Gathering.MainItem(ns.GatherNodes[entry][2])
	T.eq(ns.RouteData.Gather(item), "herb", "(item " .. tostring(item) .. " is an herb)")
	T.eq(Asks(item, HERB), asks, "(and asks " .. asks .. ")")
	return item
end
local function Peacebloom() return Herb(1618, 1) end
local function Mageroyal() return Herb(1620, 50) end
local function Bruiseweed() return Herb(1622, 100) end
local function Kingsblood() return Herb(1624, 125) end
-- A smith's recipe that is the only one for its product, which nobody gathers: spell, product.
local function Smithed()
	local ns, spells = World().ns, {}
	for spell, data in pairs(ns.Recipes) do if data[1] == SMITH then spells[#spells + 1] = spell end end
	table.sort(spells)
	for _, spell in ipairs(spells) do
		local out = ns.Recipes[spell][4]
		if type(out) == "table" and out[1] and #(ns.RouteData.Makers(out[1]) or {}) == 1 and not ns.RouteData.Gather(out[1]) then return spell, out[1] end
	end
	error("(no such recipe in the data)")
end

-- FAULT: `skill > need`, or the highest node's need for the lowest one's.
T.case("S1 an herb that asks 125: no at 124, yes at 125 and 126", function()
	local item = Kingsblood()
	for skill, can in pairs({ [124] = false, [125] = true, [126] = true }) do
		local AS = Alts{ [MOO] = Alt{ skill = skill, max = 150 } }
		local list = AS.For(item)
		T.eq(#list, 1, skill .. ": the alt")
		local e = list[1]
		T.eq(e.guid .. " " .. e.name, MOO .. " Moo", skill .. ": who")
		T.eq(e.kind .. " " .. e.line, "gather " .. HERB, skill .. ": how")
		T.eq(e.skill .. "/" .. e.max, skill .. "/150", skill .. ": its skill and most")
		T.eq(e.need, 125, skill .. ": what it asks")
		T.eq(e.can, can, skill .. ": can")
		T.eq(e.why, not can and "rank" or nil, skill .. ": why not")
		T.eq(e.at, NOW, skill .. ": when that was read")
	end
	T.eq(World().ns.Can.Need(item, HERB), 125, "Can.Need says the same")
end)

-- FAULT: no sort at all, or the lowest skill first.
T.case("S2 best first: the highest skill, then the last seen, then the GUID", function()
	local item = Kingsblood()
	local AS = Alts{ [MOO] = Alt{ name = "Old", skill = 200, at = NOW - 9000 }, [TAL] = Alt{ name = "Fresh", skill = 200 },
		[ZUG] = Alt{ name = "Lower", skill = 130 }, [KIM] = Alt{ name = "Short", skill = 40 } }
	local names = {}
	for i, e in ipairs(AS.For(item)) do names[i] = e.name end
	T.eq(table.concat(names, " "), "Fresh Old Lower Short", "in this order")
	AS = Alts{ [ZUG] = Alt{ name = "Z", skill = 200 }, [MOO] = Alt{ name = "B", skill = 200 }, [TAL] = Alt{ name = "C", skill = 200 } }
	names = {}
	for i, e in ipairs(AS.For(item)) do names[i] = e.name end
	T.eq(table.concat(names, " "), "B C Z", "alike in both: by GUID")
end)

-- FAULT: `skill or 0`: gathering never read becomes "can't".
T.case("S3 gathering never read: not yes, not no, and the route asks for a login; read without Herbalism: not named", function()
	local item, w = Peacebloom(), World()
	local AS = Alts{ [MOO] = Alt{} }
	for _, e in ipairs(AS.For(item)) do
		T.eq(e.can, nil, "never read: neither")
		T.eq(e.why, "unread", "never read: that is why")
	end
	local plan = { line = ALCHEMY, skill = 1, cap = 75, target = 30, mode = "buy", visits = {}, ranks = {}, total = {},
		steps = { { spell = 1, from = 1, to = 30, crafts = 5, perCraft = { mats = { { item, 1 } } }, all = { need = { [item] = 5 }, have = {}, gather = {} } } } }
	local a = AS.Assist(plan)[1]
	T.eq(a and a.state, "unread", "the route: not checked yet")
	T.eq(a and a.line, HERB, "Herbalism it is")
	AS = Alts{ [MOO] = Alt{ skill = false } }
	T.eq(#AS.For(item), 0, "its list read, no Herbalism in it: not named")
	T.eq(#AS.Assist(plan), 0, "nor on the route")
	T.ok(w.ns.Store.Alts()[MOO] ~= nil, "(it is an alt)")
end)

-- FAULT: `rank >= learn` taken for knowing the recipe, as Can.Make does for the player's own.
T.case("S4 a crafted part: the recipe known; the skill alone isn't enough; recipes never read", function()
	local spell, item = Smithed()
	local prof = { [SMITH] = { skill = 300, max = 300, at = NOW } }
	local e = Alts{ [MOO] = Alt{ prof = prof, known = { [SMITH] = { [spell] = true } } } }.For(item)[1]
	T.ok(e and e.can == true and e.kind == "make" and e.line == SMITH and e.spell == spell, "known: can make it, with that recipe")
	e = Alts{ [MOO] = Alt{ prof = prof, known = { [SMITH] = { [1] = true } } } }.For(item)[1]
	T.eq(e and e.can, false, "300 of 300 without the recipe: can't")
	T.eq(e and e.why, "recipe", "for the recipe")
	e = Alts{ [MOO] = Alt{ prof = prof } }.For(item)[1]
	T.ok(e ~= nil, "recipes never read: named")
	T.eq(e.can, nil, "neither yes nor no")
	T.eq(e.why, "unread", "not read")
	T.eq(#Alts{ [MOO] = Alt{} }.For(item), 0, "no Blacksmithing: not named")
end)

-- FAULT: `tonumber(need) or 1`, as Can's own Needs has it: a node with no known skill asks 1.
T.case("S5 a skill nobody knows: Can.Need has no number, the alt neither can nor can't", function()
	local w = World()
	T.eq(w.ns.RouteData.Gather(ODD), "herb", "(the odd one is an herb)")
	T.eq(w.ns.Can.Need(ODD, HERB), nil, "no number")
	T.eq(w.ns.Can.Need(Kingsblood(), MINE), nil, "nor for a profession it has nothing to do with")
	for _, skill in ipairs({ 1, 300 }) do
		local e = Alts{ [MOO] = Alt{ skill = skill } }.For(ODD)[1]
		T.ok(e ~= nil, skill .. ": named")
		T.eq(e.can, nil, skill .. ": neither")
		T.eq(e.why, "unknown", skill .. ": not known")
		T.eq(e.need, nil, skill .. ": no number")
	end
end)

-- FAULT: DB().chars gone through instead of Store.Alts(); or no look at the blacklist or at what binds.
T.case("S6 never: another server, the other faction, this character, a blacklisted material, one that binds", function()
	local item, w = Peacebloom(), World()
	local AS = Alts{ [MOO] = Alt{ skill = 300, rules = "US-PvP" }, [TAL] = Alt{ skill = 300, faction = "H" } }
	w.ns.Store.Char().gather = { [HERB] = { skill = 300, max = 300, at = NOW } }
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(#AS.For(item), 0, "none of the three")
	w.ns.Store.Char().gather = nil
	AS = Alts{ [MOO] = Alt{ skill = 300 } }
	T.eq(#AS.For(item), 1, "(one that counts)")
	local Items = w.ns.Ignore.Items
	w.ns.Ignore.Items = function() return { [item] = true } end
	w.ns.RouteData.ForgetGather()
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(#AS.For(item), 0, "on the player's blacklist")
	w.ns.Ignore.Items = Items
	w.ns.RouteData.ForgetGather()
	local spell, made = Smithed()
	local maker = { [MOO] = Alt{ prof = { [SMITH] = { skill = 300, max = 300, at = NOW } }, known = { [SMITH] = { [spell] = true } } } }
	AS = Alts(maker)
	T.eq(#AS.For(made), 1, "(made, and can be mailed)")
	BOUND[made] = true
	w.ns.Calc.Forget()
	AS = Alts(maker)
	T.eq(#AS.For(made), 0, "it binds when picked up: never")
	BOUND[made] = nil
	w.ns.Calc.Forget()
	Alts{}
	T.eq(#AS.For(item), 0, "no alts: nobody")
end)

-- FAULT: the index kept for the session; or a record filled in while reading.
T.case("S7 a skill saved later is seen; a hundred reads write nothing; no frame, no event", function()
	local item = Kingsblood()
	local c = Alt{ skill = 100 }
	local AS, w = Alts{ [MOO] = c }
	T.eq(AS.For(item)[1].can, false, "100: no")
	c.gather[HERB].skill = 130
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(AS.For(item)[1].can, true, "130 saved: yes")
	local before, version = Dump(DaylightRecipesDB), w.ns.Store.version
	for _ = 1, 100 do
		AS.For(item)
		AS.Assist(w.plan)
		AS.Zone(MOO, item)
		AS.Check(MOO, { { item = item, want = 5 } })
	end
	T.eq(Dump(DaylightRecipesDB), before, "the saved table is as it was")
	T.eq(w.ns.Store.version, version, "and so is its version")
	T.eq(w.made, 0, "the file makes no frame, so hears no event")
end)

-- ---- a route written out here ----------------------------------------------------------------------------------------
-- rows: { need = { [item] = n }, have = { ... } } or "gap", 25 points each from 1.
local function Plan(rows, skill)
	local plan = { line = ALCHEMY, skill = skill or 1, cap = 300, target = 300, mode = "buy", visits = {}, ranks = {}, total = {}, steps = {} }
	for i, r in ipairs(rows) do
		local from, to = (i - 1) * 25 + 1, i * 25
		if r == "gap" then
			plan.steps[i] = { from = from, to = to, crafts = 0, gap = true }
		else
			local mats = {}
			for item in pairs(r.need) do mats[#mats + 1] = { item, 1 } end
			plan.steps[i] = { spell = 990000 + i, from = from, to = to, crafts = 25, perCraft = { mats = mats },
				all = { need = r.need, have = r.have or {}, gather = {} } }
		end
	end
	return plan
end
local function Only(list, what)
	T.eq(#list, 1, what .. ": one line")
	return list[1]
end
local function Also(a) return table.concat(a.also or {}, " ") end

-- FAULT: the place in plan.steps for the step's number (a gap counts then); or the last possible step for `through`.
T.case("S8 how far: through the last step before the first refused one, and what is possible after it", function()
	local P, M, B, K = Peacebloom(), Mageroyal(), Bruiseweed(), Kingsblood()
	local plan = Plan{ { need = { [P] = 20 } }, "gap", { need = { [M] = 20 } }, { need = { [VIAL] = 20 } }, { need = { [K] = 20 } }, { need = { [B] = 20 } },
		{ need = { [P] = 5 } } }
	local AS, w = Alts{ [MOO] = Alt{ skill = 100, max = 150 } }
	T.eq(w.ns.RouteData.Gather(VIAL), nil, "(nobody gathers a vial)")
	local places = w.ns.RoutePage.StepPlaces(plan)
	local a = Only(AS.Assist(plan), "100")
	T.eq(a.state, "part", "100: partly")
	T.eq(a.count, places.count, "100: of as many steps as the page counts")
	T.eq(a.count, 6, "100: six, the gap isn't one")
	T.eq(a.stop, places.index[plan.steps[5]], "100: stops at the page's number of the Kingsblood step")
	T.eq(a.through, 3, "100: through step 3, the vials don't stop it")
	T.eq(a.need, 125, "100: what that step asks")
	T.eq(Also(a), "5 6", "100: steps 5 and 6 are possible again")
	T.eq(a.skill .. "/" .. a.max .. " " .. a.line .. " " .. a.name, "100/150 182 Moo", "100: whose numbers")
	a = Only(Alts{ [MOO] = Alt{ skill = 99 } }.Assist(plan), "99")
	T.eq(a.stop .. " " .. Also(a), "4 6", "99: Bruiseweed isn't")
	a = Only(Alts{ [MOO] = Alt{ skill = 125 } }.Assist(plan), "125")
	T.eq(a.state, "all", "125: every step")
	T.eq(a.count, 6, "125: of six")
	T.eq(Also(a), "", "125: nothing after a stop")
	a = Only(Alts{ [MOO] = Alt{ skill = 49 } }.Assist(plan), "49")
	T.eq(a.state .. " " .. a.through .. " " .. a.stop, "part 1 2", "49: one step")
	a = Only(Alts{ [MOO] = Alt{ skill = 40 } }.Assist(Plan{ { need = { [M] = 5 } }, { need = { [P] = 5 } } }), "40")
	T.eq(a.state .. " " .. a.stop .. " " .. a.need, "none 1 50", "40, the first step asks 50: not yet")
end)

-- FAULT: a step counted once one of its materials is possible; or the held units asked for; or passed steps left out of the numbers.
T.case("S8b a step takes every part of it; held units aren't asked for; passed steps keep their number", function()
	local P, K, M = Peacebloom(), Kingsblood(), Mageroyal()
	local AS = Alts{ [MOO] = Alt{ skill = 50 } }
	local a = Only(AS.Assist(Plan{ { need = { [P] = 5 } }, { need = { [P] = 5, [K] = 5 } } }), "one of two")
	T.eq(a.state .. " " .. a.stop, "part 2", "Peacebloom alone doesn't make the step")
	a = Only(AS.Assist(Plan{ { need = { [P] = 5 } }, { need = { [K] = 5 }, have = { [K] = 5 } } }), "held")
	T.eq(a.state, "all", "the Kingsblood is held: nothing refused")
	a = Only(AS.Assist(Plan{ { need = { [P] = 5 } }, { need = { [K] = 5 }, have = { [K] = 4 } } }), "one short")
	T.eq(a.state .. " " .. a.stop, "part 2", "one short of it: refused")
	local plan = Plan({ { need = { [K] = 5 } }, { need = { [M] = 5 } }, { need = { [K] = 5 } } }, 25)
	a = Only(AS.Assist(plan), "step 1 passed")
	T.eq(a.state .. " " .. a.through .. " " .. a.stop .. " " .. a.count, "part 2 3 3", "the passed Kingsblood step stops nothing, and the third is still step 3")
	T.eq(#AS.Assist(Plan{ { need = { [VIAL] = 5 } } }), 0, "a route that asks for nothing an alt gets: no line")
end)

-- FAULT: one line an alt; or only the best alt's.
T.case("S8c one line for each alt and profession, each with its own numbers", function()
	local P, K, w = Peacebloom(), Kingsblood(), World()
	local ore = w.ns.Gathering.MainItem(w.ns.GatherNodes[1735][2])
	T.eq(w.ns.RouteData.Gather(ore), "ore", "(iron is an ore)")
	local iron = Asks(ore, MINE)
	local plan = Plan{ { need = { [P] = 5 } }, { need = { [ore] = 5 } }, { need = { [K] = 5 } } }
	local both = { [HERB] = { skill = 10, max = 75, at = NOW }, [MINE] = { skill = iron, max = 300, at = NOW } }
	local said = {}
	for _, a in ipairs(Alts{ [MOO] = Alt{ gather = both }, [TAL] = Alt{ name = "Tal", skill = 125 } }.Assist(plan)) do
		said[#said + 1] = ("%s %d %s %s"):format(a.name, a.line, a.state, tostring(a.stop))
	end
	table.sort(said)
	T.eq(table.concat(said, " | "), "Moo 182 part 3 | Moo 186 all nil | Tal 182 all nil", "three lines")
end)

-- FAULT: "recipe" and "unread" both taken for "can't".
T.case("S8d a crafted part on the route: known, not known, never read; and a need nobody knows", function()
	local spell, item = Smithed()
	local P = Peacebloom()
	local plan = Plan{ { need = { [VIAL] = 1 } }, { need = { [item] = 5 } } }
	local prof = { [SMITH] = { skill = 200, max = 225, at = NOW } }
	local a = Only(Alts{ [MOO] = Alt{ prof = prof, known = { [SMITH] = { [spell] = true } } } }.Assist(plan), "known")
	T.eq(a.state .. " " .. a.line, "all " .. SMITH, "known: every step")
	a = Only(Alts{ [MOO] = Alt{ prof = prof, known = { [SMITH] = { [1] = true } } } }.Assist(plan), "not known")
	T.ok(a.state == "part" or a.state == "none", "not known: not every step")
	T.eq(a.stop, 2, "not known: stops at step 2")
	a = Only(Alts{ [MOO] = Alt{ prof = prof } }.Assist(plan), "never read")
	T.eq(a.state, "unread", "never read: that, not a no")
	a = Only(Alts{ [MOO] = Alt{ skill = 300 } }.Assist(Plan{ { need = { [ODD] = 5 } }, { need = { [P] = 5 } } }), "unknown need")
	T.eq(a.state, "unknown", "a skill nobody knows: unknown, not a yes")
end)

-- FAULT: any count of the steps but the page's.
T.case("S9 a real Alchemy route: the refused step is the first whose herb asks more, by the page's own number", function()
	local w = World()
	local plan = w.plan
	T.ok(plan and plan.steps and plan.steps[1], "(a route)")
	local places = w.ns.RoutePage.StepPlaces(plan)
	-- (What each step still asks of Herbalism, from the nodes.)
	local asks, most = {}, 0
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > plan.skill then
			local all = st.all
			for item, n in pairs(all.need or {}) do
				-- (Not held, not made on the way, not from disenchanting, not a vendor's: ALTS_WAVE1.md.)
				local src = all.src and all.src[item] or {}
				n = n - (all.have and all.have[item] or 0) - (all.make and all.make[item] or 0) - (src.dust or 0) - (src.vendor or 0)
				if n > 0 and w.ns.RouteData.Gather(item) == "herb" then
					asks[st] = math.max(asks[st] or 0, Asks(item, HERB) or 0)
				end
			end
			most = math.max(most, asks[st] or 0)
		end
	end
	T.ok(most > 50, "(it takes herbs that ask more than 50: " .. most .. ")")
	for _, skill in ipairs({ 1, math.floor(most / 2), most - 1, most }) do
		local stop
		for _, st in ipairs(plan.steps) do
			if not stop and (asks[st] or 0) > skill then stop = places.index[st] end
		end
		local a
		for _, e in ipairs(Alts{ [MOO] = Alt{ skill = skill } }.Assist(plan)) do if e.line == HERB then a = e end end
		T.ok(a ~= nil, skill .. ": a line")
		T.eq(a.stop, stop, skill .. ": the first refused step")
		T.eq(a.count, places.count, skill .. ": of all")
		T.eq(a.state == "all", stop == nil, skill .. ": every step only with none refused")
		if stop and a.state == "part" then T.eq(a.through, stop - 1, skill .. ": through the one before") end
	end
end)

-- FAULT: Check answers with the whole list once one of it is possible; or refuses for the zone's level.
T.case("S10 what may be sent: the possible ones alone, the others with the reason", function()
	local P, K = Peacebloom(), Kingsblood()
	local c = Alt{ skill = 75, max = 150, level = 1 }
	local AS, w = Alts{ [MOO] = c }
	local items = { { item = P, want = 20 }, { item = K, want = 10 }, { item = VIAL, want = 5 } }
	local asked = Dump(items)
	local ok, refused = AS.Check(MOO, items)
	T.eq(#ok .. " " .. ok[1].item .. " x" .. ok[1].want, "1 " .. P .. " x20", "Peacebloom goes")
	T.eq(#refused, 2, "two stay")
	local by = {}
	for _, r in ipairs(refused) do by[r.item] = r end
	T.ok(by[K] and by[VIAL], "Kingsblood and the vials")
	T.eq(("%s %s %s %s"):format(by[K].why, by[K].need, by[K].line, by[K].want), "rank 125 182 10", "Kingsblood: the skill it asks, and how many")
	T.eq(Dump(items), asked, "what was asked is as it was")
	ok, refused = AS.Check(MOO, { { item = K, want = 10 } })
	T.eq(#ok .. " " .. #refused, "0 1", "none possible: none")
	c.gather[HERB].skill = 125
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(#(AS.Check(MOO, { { item = K, want = 10 } })), 1, "at 125, level 1: it goes, the zone only warns")
	c.gather[HERB].skill = 60
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(#(AS.Check(MOO, { { item = K, want = 10 } })), 0, "saved lower after that: refused again")
	c.gather = nil
	w.ns.Store.version = w.ns.Store.version + 1
	ok, refused = AS.Check(MOO, { { item = P, want = 1 } })
	T.eq(#ok .. " " .. tostring(refused[1] and refused[1].why), "0 unread", "never read: stays, for that")
	c.gather = { [MINE] = { skill = 1, max = 75, at = NOW } }
	w.ns.Store.version = w.ns.Store.version + 1
	ok, refused = AS.Check(MOO, { { item = K, want = 1 } })
	T.eq(#ok .. (" %s %s %s"):format(refused[1].why, tostring(refused[1].need), tostring(refused[1].line)), "0 rank 125 182", "read, without Herbalism: what it asks")
end)

-- FAULT: `c.gather = now` with nothing read (test_fix_guides L5 has the unlearned one).
T.case("S11 an empty list of professions at login keeps the saved skills", function()
	local w = World()
	local c = w.ns.Store.Char()
	c.gather = { [HERB] = { skill = 120, max = 150, at = NOW } }
	w.SetProfessions({})
	w.ns.Store.SaveGathering()
	T.eq(c.gather[HERB] and c.gather[HERB].skill, 120, "Herbalism as it was")
	-- (Accepted in ALTS_WAVE1.md: else an alt with no profession asks for a login forever.)
	c.gather = nil
	w.ns.Store.SaveGathering()
	T.eq(Dump(c.gather), "{}", "nothing saved before: read, and none")
	c.gather = nil
end)

-- FAULT: `also` left out of a "part", or a new table made where nobody is named.
T.case("S12 yes, yes, no, yes: part, through 2, stop 3, also 4; no alts: {}", function()
	local P, M, B, K = Peacebloom(), Mageroyal(), Bruiseweed(), Kingsblood()
	local plan = Plan{ { need = { [P] = 5 } }, { need = { [M] = 5 } }, { need = { [K] = 5 } }, { need = { [B] = 5 } } }
	local a = Only(Alts{ [MOO] = Alt{ skill = 100, max = 150 } }.Assist(plan), "100")
	T.eq(("%s %d %d also %s"):format(a.state, a.through, a.stop, Also(a)), "part 2 3 also 4", "the plan's vector")
	T.eq(("%s %d %d"):format(tostring(a.why), a.need, a.item), "rank 125 " .. K, "why it stops there")
	local AS = Alts{}
	T.eq(Dump(AS.For(P)) .. Dump(AS.Assist(plan)), "{}{}", "no alts: two empty tables")
end)

-- FAULT: G.SkinNeed's 100 for level 20 said as a need: 99 becomes a no nobody can prove.
T.case("S13 skinning: a creature of 20 is unknown at 99 and yes at 100; one of 21 asks 105", function()
	local w = World()
	T.eq(w.ns.RouteData.Gather(HIDE20) .. " " .. w.ns.RouteData.Gather(HIDE21), "skin skin", "(both are hides)")
	local function Said(skill, item)
		local AS = Alts{ [MOO] = Alt{ gather = { [SKIN] = { skill = skill, max = 300, at = NOW } } } }
		local e = AS.For(item)[1]
		local can, _, line, why = AS.Able(MOO, item)
		T.eq(("%s %s"):format(tostring(can), tostring(why)), ("%s %s"):format(tostring(e.can), tostring(e.why)), skill .. ": Able says as For")
		T.eq(line, SKIN, skill .. ": Skinning")
		return ("%s %s %s"):format(tostring(e.can), tostring(e.why), tostring(e.need))
	end
	T.eq(Said(1, HIDE20), "nil unknown nil", "20, at 1")
	T.eq(Said(99, HIDE20), "nil unknown nil", "20, at 99: not known, and no number")
	T.eq(Said(100, HIDE20):match("^%S+ %S+"), "true nil", "20, at 100: yes under either rule")
	T.eq(Said(104, HIDE21), "false rank 105", "21, at 104: no")
	T.eq(Said(105, HIDE21), "true nil 105", "21, at 105: yes")
end)

-- FAULT: Check without its `kind`: a bar goes on a Gathering List, and what is smelted is never counted there.
T.case("S14 a bar the alt can only smelt: refused for a gathering list, fine for a craft list", function()
	T.eq(World().ns.RouteData.KIND_LINE[World().ns.RouteData.Gather(BAR) or ""], nil, "(nobody mines a bar)")
	local mining = { [MINE] = { skill = 300, max = 300, at = NOW } }
	local AS = Alts{ [MOO] = Alt{ gather = mining, prof = mining, known = { [MINE] = { [SMELT] = true } } } }
	local ok, refused = AS.Check(MOO, { { item = BAR, want = 5 } }, "gather")
	T.eq(#ok .. " " .. #refused .. " " .. tostring(refused[1] and refused[1].item), "0 1 " .. BAR, "gather: refused")
	ok, refused = AS.Check(MOO, { { item = BAR, want = 5 } }, "craft")
	T.eq(#ok .. " " .. #refused, "1 0", "craft: it goes")
	local herb = Peacebloom()
	ok, refused = Alts{ [MOO] = Alt{ skill = 300 } }.Check(MOO, { { item = herb, want = 5 } }, "craft")
	T.eq(#ok .. " " .. #refused, "0 1", "an herb isn't crafted")
end)

-- FAULT: any known recipe of the item taken for the one that was sent.
T.case("S15 a craft list names a recipe: another one for the same item isn't enough", function()
	local ns = World().ns
	-- (The lowest item two recipes of one profession make.)
	local item, line, X, Y
	for made in pairs((function()
		local all = {}
		for _, data in pairs(ns.Recipes) do if type(data[4]) == "table" and data[4][1] then all[data[4][1]] = true end end
		return all
	end)()) do
		local by = {}
		for _, spell in ipairs(ns.RouteData.Makers(made) or {}) do
			if not (ns.Ignore and ns.Ignore.Craft and ns.Ignore.Craft(spell)) then
				local l = ns.Recipes[spell][1]
				if by[l] and (not item or made < item) then item, line, X, Y = made, l, by[l], spell end
				by[l] = by[l] or spell
			end
		end
	end
	T.ok(item ~= nil and X ~= Y, "(such an item)")
	local prof = { [line] = { skill = 300, max = 300, at = NOW } }
	local function Said(known, spell)
		local ok, refused = Alts{ [MOO] = Alt{ prof = prof, known = known } }.Check(MOO, { { item = item, want = 2, spell = spell } }, "craft")
		return #ok == 1 and "goes" or tostring(refused[1] and refused[1].why)
	end
	T.eq(Said({ [line] = { [X] = true } }, X), "goes", "knows X, sent X")
	T.eq(Said({ [line] = { [X] = true } }, Y), "recipe", "knows X, sent Y")
	T.eq(Said({ [line] = { [X] = true } }, nil), "goes", "no recipe named: any will do")
	T.eq(Said({ [line] = {} }, X), "recipe", "read, and knows none")
	T.eq(Said({}, X), "unread", "never read: that, not a no")
end)

-- FAULT: nil for a profession that is gone, so the page can't say what it needs; or this character answered from the alts alone.
T.case("S16 Able: can, need, line and why, for an alt and for this character", function()
	local K, w = Kingsblood(), World()
	local function Said(AS, guid, item)
		local can, need, line, why = AS.Able(guid, item)
		return ("%s %s %s %s"):format(tostring(can), tostring(need), tostring(line), tostring(why))
	end
	local function At(o, item) return Said(Alts{ [MOO] = Alt(o) }, MOO, item or K) end
	T.eq(At({ skill = 124 }), "false 125 182 rank", "124")
	T.eq(At({ skill = 125 }), "true 125 182 nil", "125")
	T.eq(At({}), "nil 125 182 unread", "never read")
	T.eq(At({ skill = false }), "false 125 182 rank", "read, without Herbalism: still what it asks")
	T.eq(At({ skill = 300 }, ODD), "nil nil 182 unknown", "a need nobody knows")
	T.eq(At({ skill = 300 }, VIAL), "nil nil nil unknown", "what nobody gathers")
	local AS, c = Alts{}, w.ns.Store.Char()
	T.eq(Said(AS, MOO, K), "nil nil nil unknown", "nobody of that GUID")
	c.gather = { [HERB] = { skill = 125, max = 150, at = NOW } }
	T.eq(Said(AS, ME, K), "true 125 182 nil", "this character, at 125")
	c.gather[HERB].skill = 124
	T.eq(Said(AS, ME, K), "false 125 182 rank", "this character at 124, with no version raised")
	c.gather = {}
	T.eq(Said(AS, ME, K), "false 125 182 rank", "this character without Herbalism")
	c.gather = nil
end)

-- ---- an alt's fishing ------------------------------------------------------------------------------------------------
-- What the data has of a fish, read from its tables here: the lowest base + 95 of a zone with it (open water or a pool), the lowest
-- open-water need (base - 4), and whether a pool gives it.
local function Waters(item)
	local ns = World().ns
	local function Gives(key)
		local rows = ns.GatherLoot[key] or {}
		for i = 1, #rows, 3 do if rows[i] == item then return true end end
		return false
	end
	local enough, need, pool
	for _, z in pairs(ns.GatherZones) do
		local base, here = z.fish and z.fish[1], false
		if z.fish and Gives(z.fish[2]) then
			here = true
			need = math.min(need or math.huge, math.max(1, base - 4))
		end
		for entry in pairs(z.nodes or {}) do
			local node = ns.GatherNodes[entry]
			if node and node[3] == FISHING and Gives(node[2]) then here, pool = true, true end
		end
		if here and base then enough = math.min(enough or math.huge, base + 95) end
	end
	return enough, need, pool
end
local function Fisher(skill) return Alts{ [MOO] = Alt{ gather = { [FISHING] = { skill = skill, max = 300, at = NOW } } } } end
-- "yes", "unknown" or "rank 201", the same from For, Able and Check.
local function Fishes(skill, item)
	local AS = Fisher(skill)
	local list = AS.For(item)
	T.eq(#list, 1, item .. " at " .. skill .. ": the alt")
	local e = list[1]
	T.eq(e.kind .. " " .. e.line, "gather " .. FISHING, item .. " at " .. skill .. ": by Fishing")
	local said = e.can == true and "yes" or e.can == nil and tostring(e.why) or e.can == false and tostring(e.why) .. " " .. tostring(e.need)
	local can, _, line, why = AS.Able(MOO, item)
	T.eq(("%s %s %s"):format(tostring(can), tostring(why), tostring(line)), ("%s %s %d"):format(tostring(e.can), tostring(e.why), FISHING),
		item .. " at " .. skill .. ": Able says as For")
	local ok, refused = AS.Check(MOO, { { item = item, want = 5 } }, "gather")
	T.eq(#ok .. " " .. #refused, e.can == true and "1 0" or "0 1", item .. " at " .. skill .. ": Check takes it only for a yes")
	T.eq(refused[1] and refused[1].why, e.why, item .. " at " .. skill .. ": and says why")
	return said, AS
end

-- FAULT: a pool taken for Fishing 1; or the zone found by another rule than the yes.
T.case("S17 a fish pools give: Stonescale Eel unknown at 136 and 224, yes at 225; Firefin Snapper unknown at 74, yes at 75", function()
	local ns = World().ns
	T.eq(ns.RouteData.Gather(EEL) .. " " .. ns.RouteData.Gather(FIREFIN), "fish fish", "(both are fish)")
	T.eq(Waters(EEL) .. " " .. Waters(FIREFIN), "225 75", "(and the data has them at these)")
	for _, skill in ipairs({ 1, 136, 224 }) do T.eq((Fishes(skill, EEL)), "unknown", "Eel at " .. skill) end
	local said, AS = Fishes(225, EEL)
	T.eq(said, "yes", "Eel at 225")
	T.eq((AS.Zone(MOO, EEL) or {}).zone, 1434, "Eel at 225: in Stranglethorn Vale")
	for _, skill in ipairs({ 1, 74 }) do T.eq((Fishes(skill, FIREFIN)), "unknown", "Firefin at " .. skill) end
	T.eq((Fishes(75, FIREFIN)), "yes", "Firefin at 75")
	said, AS = Fishes(136, FIREFIN)
	T.eq(said, "yes", "Firefin at 136")
	T.ok((AS.Zone(MOO, FIREFIN) or {}).zone ~= 1424, "Firefin at 136: never Hillsbrad, which asks 150")
end)

-- FAULT: open water still a yes from its lowest need on; or that no become "unknown" with the rest.
T.case("S18 a fish of open water alone, base 205: no at 200 (rank 201), unknown from 201 to 299, yes at 300", function()
	local enough, need, pool = Waters(BASS)
	T.eq(("%s %s %s"):format(tostring(enough), tostring(need), tostring(pool)), "300 201 nil", "(what the data has of it)")
	for skill, want in pairs({ [1] = "rank 201", [200] = "rank 201", [201] = "unknown", [299] = "unknown", [300] = "yes" }) do
		T.eq((Fishes(skill, BASS)), want, "at " .. skill)
	end
end)

-- FAULT: no base read as 0 (a yes at 95), or as nothing to ask.
T.case("S19 a pool in a zone with no base gives no yes, and no \"no\" either", function()
	T.eq(World().ns.RouteData.Gather(DRY), "fish", "(it is a fish)")
	local enough, need, pool = Waters(DRY)
	T.eq(("%s %s %s"):format(tostring(enough), tostring(need), tostring(pool)), "425 326 true", "(its one base is 330)")
	for _, skill in ipairs({ 1, 95, 300 }) do T.eq((Fishes(skill, DRY)), "unknown", "at " .. skill) end
end)

-- FAULT: Check with a rule of its own; or a route's step counted as possible for a fish that isn't known.
T.case("S20 a fish that is unknown isn't sent and stops the route; the same fish at a skill that is enough goes", function()
	local plan = Plan{ { need = { [EEL] = 5 } } }
	local ok, refused = Fisher(136).Check(MOO, { { item = FIREFIN, want = 3 }, { item = EEL, want = 5 } }, "gather")
	T.eq(#ok .. " " .. tostring(ok[1] and ok[1].item), "1 " .. FIREFIN, "136: Firefin Snapper goes")
	T.eq(#refused .. (" %s %s %s x%s"):format(tostring(refused[1].item), tostring(refused[1].why), tostring(refused[1].line), tostring(refused[1].want)),
		"1 " .. EEL .. " unknown " .. FISHING .. " x5", "136: Stonescale Eel stays, not known")
	T.eq(Only(Fisher(136).Assist(plan), "136").state, "unknown", "136: the route")
	T.eq(#(Fisher(225).Check(MOO, { { item = EEL, want = 5 } }, "gather")), 1, "225: it goes")
	T.eq(Only(Fisher(225).Assist(plan), "225").state, "all", "225: the route")
end)

-- FAULT: the rule right for the fish named above and wrong for another; a zone named where the skill isn't enough.
T.case("S21 every fish of the data, by the ruling: yes, not known or no, and a zone its skill is enough for", function()
	local ns, items, wrong, yes, zones = World().ns, {}, {}, 0, 0
	local seen = {}
	local function Take(key)
		local rows = ns.GatherLoot[key] or {}
		for i = 1, #rows, 3 do
			local item = rows[i]
			if not seen[item] and ns.RouteData.Gather(item) == "fish" then items[#items + 1] = item end
			seen[item] = true
		end
	end
	for _, z in pairs(ns.GatherZones) do if z.fish then Take(z.fish[2]) end end
	table.sort(items)
	T.ok(#items > 15, "(" .. #items .. " fish)")
	for _, skill in ipairs({ 1, 24, 25, 50, 51, 74, 75, 125, 126, 149, 150, 200, 201, 224, 225, 299, 300 }) do
		local AS = Fisher(skill)
		for _, item in ipairs(items) do
			local enough, need, pool = Waters(item)
			local want = enough and skill >= enough and "yes" or not pool and need and skill < need and "rank" or "unknown"
			local e = AS.For(item)[1] or {}
			local got = e.can == true and "yes" or tostring(e.why)
			if (e.can == false) ~= (got == "rank") then wrong[#wrong + 1] = ("%d@%d can %s, %s"):format(item, skill, tostring(e.can), got) end
			if got ~= want then wrong[#wrong + 1] = ("%d@%d %s, not %s"):format(item, skill, got, want) end
			if want == "yes" then
				yes = yes + 1
				local z = AS.Zone(MOO, item)
				local fish = z and ns.GatherZones[z.zone].fish
				if z then zones = zones + 1 end
				if z and not (fish and skill >= fish[1] + 95) then wrong[#wrong + 1] = ("%d@%d in %d"):format(item, skill, z.zone) end
			end
		end
	end
	T.eq(table.concat(wrong, "; ", 1, math.min(#wrong, 8)), "", #wrong .. " wrong")
	T.ok(yes > 50 and zones > 50, "(and not by finding nothing: " .. yes .. " yes, " .. zones .. " zones)")
end)

-- (Right before the fix too: what must not change with it.)
-- FAULT: the alts' rule written into G.Need, or into the needs Can keeps for the player.
T.case("S22 the player's own answers are unchanged: Can.Fish, Can.Gather and G.Need", function()
	local ns = World().ns
	local Can, G = ns.Can, ns.Gathering
	local function Said(a) return ("%s %s %s"):format(tostring(a.ok), tostring(a.how or a.why), tostring(a.line)) end
	for _, item in ipairs({ EEL, FIREFIN }) do
		T.eq(Said(Can.Fish(item, { [FISHING] = 1 }, true)), "true fish 356", item .. ", a pool gives it: at Fishing 1")
		T.eq(Said(Can.Gather(item, { [FISHING] = 1 })), "true fish 356", item .. ": Can.Gather too")
		T.eq(Said(Can.Fish(item, {}, true)), "false noskill 356", item .. ": not without Fishing")
		T.eq(Said(Can.Fish(item, { [FISHING] = 300 }, false)), "false setting 356", item .. ": nor when the plan doesn't fish")
	end
	for _, ask in ipairs({ function(skills) return Can.Fish(BASS, skills, true) end, function(skills) return Can.Gather(BASS, skills) end }) do
		local a = ask({ [FISHING] = 200 })
		T.eq(Said(a) .. " " .. tostring(a.need), "false rank 356 201", "open water of base 205: no at 200")
		a = ask({ [FISHING] = 201 })
		T.eq(Said(a) .. " " .. tostring(a.need), "true fish 356 201", "and yes at 201")
	end
	local water, pools = 0, 0
	for _, item in ipairs({ EEL, FIREFIN, BASS, DRY }) do
		for _, src in ipairs(G.Sources(item)) do
			local line, need = G.Need(src)
			if src.kind == "fish" then
				water = water + 1
				T.eq(line .. " " .. need, FISHING .. " " .. math.max(1, ns.GatherZones[src.zone].fish[1] - 4), item .. ": the water of " .. src.zone)
			elseif src.line == FISHING then
				pools = pools + 1
				T.eq(line .. " " .. tostring(need), FISHING .. " nil", item .. ": pool " .. src.entry)
			end
		end
	end
	T.ok(water > 3 and pools > 3, "(both looked at: " .. water .. ", " .. pools .. ")")
end)

-- FAULT: the 10 seconds counted from the first ask; no end to the wait, so what did come never counts; or a Forget at every timer.
T.case("S23 item data that never comes: let go 10 seconds after the last ask, with one Route.Forget(\"items\") for what did come", function()
	local P, M, K = Peacebloom(), Mageroyal(), Kingsblood()
	local AS, w = Alts{ [MOO] = Alt{ skill = 300 } }
	local Items, Forget, forgets = w.ns.Items, w.ns.Route.Forget, 0
	w.ns.Route.Forget = function(why) if why == "items" then forgets = forgets + 1 end end
	for _, item in ipairs({ P, M, K }) do HIDDEN[item] = true end
	-- What is waited for, and how often the routes were forgotten.
	local function Now()
		return ("%s %s %s, %d"):format(tostring(Items.Waiting(P)), tostring(Items.Waiting(M)), tostring(Items.Waiting(K)), forgets)
	end
	local ok, err = pcall(function()
		AS.Route({ line = ALCHEMY, items = { [P] = {}, [M] = {} } }, "S23 first")
		T.eq(Now(), "true true false, 0", "two asked for")
		T.run(6)
		AS.Route({ line = ALCHEMY, items = { [K] = {} } }, "S23 second")
		T.eq(Now(), "true true true, 0", "a third, 6 seconds later")
		HIDDEN[M] = nil
		Items.OnEvent("GET_ITEM_INFO_RECEIVED", M, true)
		T.eq(Now(), "true false true, 0", "one answers, two are still waited for")
		T.run(9.5)
		T.eq(Now(), "true false true, 0", "15.5 seconds after the first ask, 9.5 after the last: still waited for")
		T.run(1)
		T.eq(Now(), "false false false, 1", "10.5 after the last: let go, and the one that came counts")
		Items.OnEvent("GET_ITEM_INFO_RECEIVED", P, true)
		T.run(60)
		T.eq(Now(), "false false false, 1", "a late answer and a minute more: nothing again")
	end)
	w.ns.Route.Forget, HIDDEN = Forget, {}
	if not ok then error(err, 0) end
end)

return T.done()
