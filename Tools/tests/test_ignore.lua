-- Ignore.lua: Ignore Camping Crafts (routes, make-or-buy; the Missing tab's part is in
-- test_missing.lua) and the farming blacklist (zones and materials: Farm In, leveling zones, waters,
-- loops, grind spots, Gather It Yourself), on the real recipe data and on a small gathering world.
-- luacheck: globals C_Map UnitLevel
-- luacheck: read globals T ADDON_ROOT
local ROOT = ADDON_ROOT
local RW = dofile(ROOT .. "/Tools/tests/mocks_route.lua")
local PW = dofile(ROOT .. "/Tools/tests/mocks_prices.lua")
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

-- ---- camping ----------------------------------------------------------------------------------------
T.case("a camping craft: a camping item, or made at a camp station; never at an anvil or a cooking fire", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local I, ns = w.ns.Ignore, w.ns
	T.ok(I.CampCraft(1229432), "Camp Tent")
	T.ok(I.CampCraft(1229737), "Basic Campfire")
	local names = { ["Fermenter"] = 1, ["Tanning Rack"] = 1, ["Spinning Wheel"] = 1, ["Iron Oven"] = 1, ["Molten Foundry"] = 1,
		["Master Forge"] = 1, ["Sewing Machine"] = 1, ["Loom"] = 1, ["Arcane Forge"] = 1, ["Anarchist's Workbench"] = 1 }
	local camp, town = 0, 0
	local items = {}
	for _, c in ipairs(ns.Camping) do items[c[1]] = true end
	for spell, focus in pairs(ns.RecipeFocus) do
		if names[ns.FocusNames[focus]] then
			camp = camp + 1
			T.ok(I.CampCraft(spell), "made at a " .. ns.FocusNames[focus] .. ": " .. spell)
		elseif not items[spell] then
			town = town + 1
			T.ok(not I.CampCraft(spell), "made at " .. tostring(ns.FocusNames[focus]) .. ": " .. spell)
		end
	end
	T.ok(camp > 300 and town > 500, ("both kinds there: %d, %d"):format(camp, town))
	T.eq(I.Craft(1229432), false, "ignored only with the setting on")
	w.settings.ignoreCamping = true
	T.eq(I.Craft(1229432), true, "on: ignored")
end)

T.case("routes: no camping craft with the setting on, and each still reaches as far", function()
	local before = 0
	for _, line in ipairs({ 197, 165, 164, 171, 185, 202, 333, 129 }) do
		local w = RW.World{ line = line, skill = 1, max = 300 }
		w.PriceAll(1000)
		local I = w.ns.Ignore
		local function Camps(plan)
			local n = 0
			for _, st in ipairs(plan.steps) do if st.spell and I.CampCraft(st.spell) then n = n + 1 end end
			return n
		end
		local was = assert(w.Route.Solve(line), "a route")
		before = before + Camps(was)
		w.settings.ignoreCamping = true
		w.Route.Forget("settings")
		local now = assert(w.Route.Solve(line), "a route without camping: " .. line)
		T.eq(Camps(now), 0, "no camping craft in the route of " .. line)
		T.ok(#now.steps > 0, "steps left: " .. line)
		T.eq(now.steps[#now.steps].to, was.steps[#was.steps].to, "as far as before: " .. line)
		for spell in pairs(w.RD.Build(line).recipes) do T.ok(not I.CampCraft(spell), "none in the guide: " .. spell) end
		w.settings.ignoreCamping = false
		local any = false
		for spell in pairs(w.RD.Build(line).recipes) do any = any or I.CampCraft(spell) end
		T.ok(any, "off again: back in the guide (never the other setting's guide): " .. line)
	end
	T.ok(before > 0, "(with it off the routes did use camping crafts: " .. before .. ")")
end)

T.case("a route kept from before the setting: its camping crafts are not offered at a trainer, nor marked", function()
	local offered, marked = 0, 0
	for _, line in ipairs({ 197, 165, 164, 171, 185, 202, 333 }) do
		local w = RW.World{ line = line, skill = 1, max = 300 }
		w.PriceAll(1000)
		local I, Route = w.ns.Ignore, w.Route
		assert(Route.Solve(line), "a kept route")
		local npcs = Route.Kept(line).ctx.guide.npcs
		local function Count()
			local a, b = 0, 0
			for id in pairs(npcs) do for _, s in ipairs(Route.LearnHere(id)) do if I.CampCraft(s) then a = a + 1 end end end
			for s in pairs(Route.Later(line)) do if I.CampCraft(s) then b = b + 1 end end
			return a, b
		end
		local a, b = Count()
		offered, marked = offered + a, marked + b
		w.settings.ignoreCamping = true   -- (nothing solves the route again)
		a, b = Count()
		T.eq(a, 0, "none offered at a trainer: " .. line)
		T.eq(b, 0, "none marked in the list: " .. line)
	end
	T.ok(offered > 0 and marked > 0, ("(both named some before: %d, %d)"):format(offered, marked))
end)

T.case("make or buy: never made by an ignored camping craft", function()
	local BOLT, CLOTH = 2996, 2589
	local w = PW.World({ recipes = { [2001] = { 197, { 1, 10, 20, 30 }, { CLOTH, 2 }, { BOLT, 1 } } }, known = { [2001] = true },
		vendors = { [CLOTH] = 50 } })
	load("Ignore.lua", w.ns)
	w.ns.Camping = { { 2001, 197, 1, BOLT, false } }
	w.Own(BOLT, 1000, 60)
	local c, _, _, _, how = w.Calc.MakeOrBuy(BOLT, 3, 2, 197)
	T.eq(how, 2001, "off: made")
	T.eq(c, 300, "for its cloth")
	w.settings.ignoreCamping = true
	w.Calc.Forget()
	c, _, _, _, how = w.Calc.MakeOrBuy(BOLT, 3, 2, 197)
	T.eq(how, "auction", "on: bought")
	T.eq(c, 3000, "at the Auction House")
	T.eq(w.API.Ignored(2001), true, "the API says so, for Profit")
end)

T.case("trainer reminders: no ignored camping craft named", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local ns, said = w.ns, {}
	ns.me = setmetatable({}, { __index = function() return function() end end })   -- (events: none here)
	load("Tips.lua", ns)
	ns.Print = function(s) said[#said + 1] = s end
	ns.Route = nil
	w.settings.reminders = true
	-- (A trainer's camp craft, the only one its skill opens or not: every name said is checked.)
	local line, at, name
	for spell, data in pairs(ns.Recipes) do
		local req = ns.Trainers[spell] and ns.Where.Required(spell)
		if ns.Ignore.CampCraft(spell) and req and req > 1 and not ns.Where.KnownSet()[spell] then line, at, name = data[1], req, ns.SpellName(spell) break end
	end
	T.ok(name, "(a camping craft a trainer teaches)")
	-- (Names past the third are only counted: the sentence itself changes.)
	ns.Tips.SkillUp(line, at - 1, at, 300)
	local before = said[1]
	T.ok(before ~= nil, "off: said")
	w.settings.ignoreCamping = true
	ns.me = setmetatable({}, { __index = function() return function() end end })   -- (events: none here)
	load("Tips.lua", ns)
	said = {}
	ns.Tips.SkillUp(line, at - 1, at, 300)
	T.ok(said[1] ~= before, "on: one fewer, or nothing said")
	T.ok(not (said[1] and said[1]:find(name, 1, true)), "its name is not said")
end)

-- ---- the farming blacklist ----------------------------------------------------------------------------
local function P(x, y, n)   -- one point, as the data writes it (base 92)
	local function d(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(n or 1)
end
-- Herb 1 in zones 100 (best) and 200, herb 2 in 100 and 200 (fewer), hide 3 in 100, fish 5 in 400, 500.
local function Data()
	local herbs = P(0.1, 0.1) .. P(0.4, 0.1) .. P(0.4, 0.4) .. P(0.1, 0.4) .. P(0.7, 0.7)
	local function Zone(more)
		local z = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10 }
		for k, v in pairs(more) do z[k] = v end
		return z
	end
	return { GatherLoot = { g1 = { 1, 100, 1 }, g2 = { 2, 100, 1 }, s1 = { 3, 90, 1 }, f1 = { 5, 100, 1 } },
		GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" }, [11] = { 1, "g2", 182, "Highweed" } },
		GatherMobs = { [20] = { 5, 6, 393, "s1" } },
		GatherItems = { [1] = true, [2] = true, [3] = true, [5] = true },
		GatherZones = {
			[100] = Zone{ nodes = { [10] = { 60, herbs }, [11] = { 25, herbs } }, mobs = { [20] = { 30, P(0.5, 0.5, 30) } } },
			[200] = Zone{ nodes = { [10] = { 30, herbs }, [11] = { 25, herbs } } },
			[400] = Zone{ fish = { -70, "f1" } }, [500] = Zone{ fish = { -70, "f1" } } },
		GatherTerritory = {}, GatherLanes = { A = {}, H = {} }, GatherBands = {} }
end
local function World()
	local ns = Data()
	ns.ok = true
	ns.Faction = function() return "A" end
	ns.Get = function() return nil end
	local char, drawn = {}, { n = 0 }
	ns.Store = { Slot = function(key) char[key] = char[key] or {} return char[key] end }
	ns.Changed = function() drawn.n = drawn.n + 1 end
	load("Ignore.lua", ns)
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	load("GatherLoop.lua", ns)
	return ns, ns.Ignore, ns.Gathering, ns.GatherLoop, char, drawn
end
local you = { level = 8, faction = "A", skills = { [182] = 1, [393] = 1, [356] = 1 } }
local function Zones(list)
	local out = {}
	for _, z in ipairs(list or {}) do out[#out + 1] = z.zone end
	table.sort(out)
	return table.concat(out, ",")
end

T.case("a blacklisted zone: never farmed, leveled or fished in, no loop there; back when removed", function()
	local _, I, G, Loop, char, drawn = World()
	T.eq(G.Farm(1, you)[1].zone, 100, "zone 100 is the best for herb 1")
	T.eq(Zones(G.LevelZones(182, 1, you)), "100,200", "and one to level in")
	T.ok(#Loop.Points(100, {}, you.skills) > 0, "with a loop")
	T.ok(#Loop.GrindSpots(100, {}, you.skills) > 0, "and a grind spot")
	I.SetZone(100, true)
	T.eq(drawn.n, 1, "the pages are drawn again")
	T.eq(char.farmOffZones[100], true, "kept with the character")
	T.eq(Zones(G.Farm(1, you)), "200", "herb 1: zone 200 only")
	T.eq(G.Farm(3, you), nil, "hide 3, only there: no zone")
	T.eq(Zones(G.LevelZones(182, 1, you)), "200", "leveling: zone 200 only")
	T.eq(#Loop.Points(100, {}, you.skills), 0, "no loop")
	T.eq(#Loop.Points(100, { [1] = true }, you.skills), 0, "nor for what a route needs")
	T.eq(#Loop.GrindSpots(100, {}, you.skills), 0, "no grind spot")
	T.ok(#Loop.Points(200, {}, you.skills) > 0, "zone 200 keeps its loop")
	for _, z in ipairs(G.Zones()) do T.ok(z ~= 100, "not in the zone picker") end
	T.eq(Zones(G.Waters(1, 8, "A")), "400,500", "two waters")
	I.SetZone(400, true)
	T.eq(Zones(G.Waters(1, 8, "A")), "500", "a blacklisted one is not fished in")
	I.SetZone(100, false)
	T.eq(G.Farm(1, you)[1].zone, 100, "removed: back first")
end)

T.case("a blacklisted material: never farmed, listed, looped or a reason to level somewhere", function()
	local _, I, G, Loop = World()
	I.SetItem(1, true)
	T.eq(G.Farm(1, you), nil, "no zone for herb 1")
	T.ok(G.Farm(2, you) ~= nil, "herb 2 keeps its zones")
	for _, r in ipairs(G.ZoneList(100, you.skills)) do T.ok(r.item ~= 1, "not in a zone's list") end
	for _, p in ipairs(Loop.Points(100, {}, you.skills)) do T.eq(p.entry, 11, "a loop of herb 2 only") end
	T.eq(#Loop.Points(100, { [1] = true }, { [182] = 1 }), 5, "needed by a route: no stop for it, the skill loop (herb 2)")
	for _, z in ipairs(G.LevelZones(182, 1, you)) do T.eq(z.best.item, 2, "leveling names herb 2") end
	T.eq(Zones(G.Waters(1, 8, "A")), "400,500", "(two waters)")
	I.SetItem(5, true)
	T.eq(Zones(G.Waters(1, 8, "A")), "", "a blacklisted fish: no water names it")
	I.SetItem(3, true)
	T.eq(#Loop.GrindSpots(100, {}, you.skills), 0, "no grind spot for a blacklisted hide")
	T.eq(G.Blocked(1), true, "blocked")
	T.eq(G.Blocked(2), false, "herb 2 is not")
	-- A material picked for the Farm Loop is dropped from it.
	Loop.SetFarm(2, true)
	I.SetItem(2, true)
	T.eq(Loop.FarmOn(), false, "its Farm Loop pick goes")
end)

T.case("Gather It Yourself: a blacklisted material, or one in blacklisted zones only, is not gathered", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local ns = w.ns
	for k, v in pairs(Data()) do ns[k] = v end
	load("Gathering.lua", ns)
	local guide, skills = { items = {} }, { [182] = 1, [393] = 1, [197] = 1 }
	local function Can(item) return w.RS.CanGet(guide, item, skills, false) end
	T.eq(w.RD.Gather(1), "herb", "herb 1 is gathered")
	T.ok(Can(1) and Can(3), "herb 1 and hide 3")
	ns.Ignore.SetItem(1, true)
	T.eq(w.RD.Gather(1), nil, "blacklisted: not gathered")
	T.eq(Can(1), false, "nor had that way")
	T.ok(Can(2), "herb 2 still")
	ns.Ignore.SetZone(100, true)
	T.eq(Can(3), false, "hide 3, only in zone 100: not")
	T.ok(Can(2), "herb 2, in zone 200 too: still")
	guide.items[1] = { unlimited = true }
	T.eq(Can(1), true, "sold by a vendor: had")
	guide.items[1] = { craftedBy = { 197 } }
	T.eq(Can(1), true, "made by a profession of theirs: had")
	guide.items[1], guide.items[900] = nil, { campOnly = true }
	T.eq(Can(900), false, "made only by ignored camping crafts: not")
end)

return T.done()
