-- Alts: Plan With Alts (`routeAlts`), from CLAUDE_TEAM/ALTS_STAGE34.md, sections 2, 3 and 5 (tests 1, 7, 8, 9 and the limits). Written from
-- the plan, before the code.
--   R1 off, on in Buy mode, on without a usable alt: the steps, totals, ctx.key and saved keys as without the setting; off asks nothing
--   R7 on: what only an alt gathers or makes is its, on every count that says what is bought or gathered here; the keys then
--   R7b what an alt's unit weighs in the solve           R8 which alts and which items never count
--   R9 the character's own skill, and Buy Instead        L1 worked out once a line and stamp
--   L2 50 alts: a solve on a stamp whose alts are worked out takes at most 5% more loop steps than with one; working them out at most 300 an
--      alt, once a stamp
-- Real: Store, RoutePlan, RouteSolver, RouteSourcing, RouteData, Can, Character, Gathering, Cooldowns, AltSources, RoutePage, LookViews, all the recipes
-- and gathering data. The test's own: the alts' saved records, the prices, an herb, a fish and three recipes; in R7 to R9 and L1 a guide of
-- one recipe (test_route_gather_parts.lua's R2 way: a cheap solve), which takes 2 of the herb and 3 of a made part a craft.
-- WHAT THIS CAN'T SHOW: that R1's plans are those of 5.8.1. It has no copy of that source: it holds today's plan against today's plan with the
-- setting absent, and ctx.key to the 18 parts it had (RoutePlan.lua, Context). The plans themselves are pinned by test_route_plan,
-- test_route_retention and test_route_gather_parts, the pages by test_look_off.
-- One world for the whole file, and one solve at a time (the 1 GB limit): R1 takes each profession on one side, in both modes.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global

-- ---- the loop steps, counted as test_alt_speed.lua counts them (in place before any of the addon's files; STEPS nil: not counted) ----------------
local STEPS
do
	local ipairs0, next0, pairs0 = ipairs, next, pairs
	local step0 = ipairs0({})
	local function IStep(t, i)
		local k, v = step0(t, i)
		if k ~= nil and STEPS then STEPS = STEPS + 1 end
		return k, v
	end
	local function PStep(t, key)
		local k, v = next0(t, key)
		if k ~= nil and STEPS then STEPS = STEPS + 1 end
		return k, v
	end
	ipairs = function(t)
		local f, s, c = ipairs0(t)
		return STEPS and IStep or f, s, c
	end
	pairs = function(t)
		local f, s, c = pairs0(t)
		return STEPS and PStep or f, s, c
	end
end

local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local function Nothing() end
local ME, MOO, TAL = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C"
local FIRST_AID, ALCHEMY, OTHER = 129, 171, 755      -- (OTHER: Jewelcrafting, a profession Main doesn't have; the made-up recipes are its)
local HERBALISM, FISHING = 182, 356
local ZONE, LOW, NEED = 1443, 30, 50                 -- the made-up herb's one zone, its lowest level, and the Herbalism the herb asks
local HERB, NODE = 990910, 990911
local STEP = 9000041                                 -- the made-up guide's one recipe
local MADE, MAKE = 990920, 9000042                   -- a part, and its recipe
local SLOW, SLOWLY = 990921, 9000043                 -- one whose recipe has a cooldown
local FISH = 6291                                    -- Raw Brilliant Smallfish
local NOW = GAME.clock

local function Dump(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Dump(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- ---- the world -----------------------------------------------------------------------------------------------------------
local W, MISSING      -- (MISSING: why there is no world. Said by every case, without making another one each time.)
local BOUND, HIDDEN, CALLS = {}, {}, { Route = 0, ZoneFor = 0, items = 0 }
local GUIDE           -- the made-up guide while it is in use
local function World()
	if W then return W end
	if MISSING then error(MISSING, 0) end
	MISSING = "(the world wasn't made: see the first case)"
	local w = RW.World{ line = FIRST_AID, skill = 60, max = 300, level = 60, gatherData = true }
	local ns = w.ns
	-- (Before anything asks who makes what.)
	ns.Recipes[MAKE] = { OTHER, { 1, 2, 3, 4 }, { HERB, 2 }, { MADE, 1 } }
	ns.Recipes[SLOWLY] = { OTHER, { 1, 2, 3, 4 }, { HERB, 1 }, { SLOW, 1 } }
	ns.RecipeMeta = ns.RecipeMeta or {}
	ns.RecipeMeta[SLOWLY] = { cooldown = 86400 }
	-- The herb: one node, in one zone.
	ns.GatherLoot.odd = { HERB, 100, 1 }
	ns.GatherNodes[NODE] = { NEED, "odd", HERBALISM, "Oddweed" }
	local zone = ns.GatherZones[ZONE]
	zone.lo, zone.hi, zone.nodes = LOW, LOW + 9, zone.nodes or {}
	local _, other = next(zone.nodes)
	zone.nodes[NODE] = { 40, other and other[2] or "" }
	if type(ns.GatherItems) == "table" then ns.GatherItems[HERB] = true end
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
	-- (Which recipes have a cooldown of days: AltSources asks it. mocks_route.lua's world has none.)
	PG.Load(ns, "Cooldowns.lua")
	T.ok(ns.Cooldowns.IsCooldownRecipe(SLOWLY) and not ns.Cooldowns.IsCooldownRecipe(MAKE), "(the made-up recipes: one with a cooldown, one without)")
	PG.Load(ns, "Modules/AltSources.lua")
	-- The two views that say what is bought.
	PG.Doc(ns)
	ns.Calc.PriceInfo = Nothing
	ns.Tips = { LineName = function(line) return RW.NAME[line] or "Profession" end }
	ns.Win, ns.CostItems, ns.FocusNames = {}, {}, {}
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing }
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function() return 0 end, Make = Nothing }
	for _, file in ipairs({ "WindowPreview.lua", "Pages.lua", "RoutePage.lua", "Modules/Cards.lua", "Modules/LookViews.lua" }) do PG.Load(ns, file) end
	-- What is counted. (A missing AltSources.Route fails here, not as a count of 0.)
	local function Watch(owner, name, key, only)
		local fn = owner[name]
		if type(fn) ~= "function" then
			MISSING = "not there yet: " .. name
			error(MISSING, 0)
		end
		owner[name] = function(...)
			if only == nil or only == (...) then CALLS[key] = CALLS[key] + 1 end
			return fn(...)
		end
	end
	Watch(ns.AltSources, "Route", "Route")
	Watch(ns.Gathering, "ZoneFor", "ZoneFor")
	Watch(ns.Route, "Forget", "items", "items")
	-- (Plan for Enchanting would tie one profession's plan to another's kept one.)
	w.settings.routeEnchant = false
	local Build = w.RD.Build
	w.RD.Build = function(line)
		if GUIDE and line == FIRST_AID then return GUIDE end
		return Build(line)
	end
	W = w
	return w
end

-- An alt's saved record. o: name, skill (Herbalism; nil: never read), gather, prof, known, level (false: not known), at.
local function Alt(o)
	local w = World()
	local gather = o.gather or o.skill and { [HERBALISM] = { skill = o.skill, max = 300, at = NOW } } or nil
	local level = o.level
	if level == nil then level = 60 elseif level == false then level = nil end
	return { name = o.name or "Moo", named = true, faction = w.side, rules = "US-PvE", class = "MAGE", level = level, prof = o.prof or {},
		known = o.known or {}, gather = gather, bags = {}, bank = {}, mail = {}, bagsAt = o.at or NOW }
end
-- The account's other characters are these alone.
local function Alts(list)
	local w = World()
	local chars = w.ns.Store.DB().chars
	for guid in pairs(chars) do if guid ~= ME then chars[guid] = nil end end
	for guid, c in pairs(list) do chars[guid] = c end
	w.ns.Store.version = w.ns.Store.version + 1
	local want, n = 0, 0
	for _ in pairs(list) do want = want + 1 end
	for _ in pairs(w.ns.Store.Alts()) do n = n + 1 end
	T.eq(n, want, "(the alts are Store.Alts')")
	return w.ns.AltSources
end
local MAKES = { prof = { [OTHER] = { skill = 300, max = 300, at = NOW } }, known = { [OTHER] = { [MAKE] = true, [SLOWLY] = true } } }
-- One that gathers the herb and makes the part.
local function Handy(o)
	o = o or {}
	return Alt{ name = o.name, skill = o.skill or 300, level = o.level, prof = MAKES.prof, known = MAKES.known }
end

-- Main's professions, its open one, and what is set. Nothing of a route is saved then.
local function Main(line, skill, max, profs, settings)
	local w = World()
	w.SetProfessions(profs or { { line, skill, max } })
	w.line = line
	w.ns.Character.Forget()
	w.SetSkill(skill, max)
	w.settings.routeGather, w.settings.routeAlts = settings.gather == true, settings.alts
	local c = w.ns.Store.Char()
	c.route, c.buyInstead, c.partBuy = nil, nil, nil
	return w
end

-- What a plan says, in words: its steps with every count and price, its totals, and the page's materials.
local function Said(w, plan)
	local out = {}
	for i, st in ipairs(plan.steps) do
		local all = st.all or {}
		out[i] = table.concat({ tostring(st.spell), st.from, st.to, tostring(st.crafts), Dump(all.cost), Dump(all.toBuy), Dump(all.need), Dump(all.have), Dump(all.gather),
			Dump(all.make), Dump(all.src), Dump(all.buyOf), "alt " .. Dump(all.alt) }, " ")
	end
	out[#out + 1] = Dump(plan.total)
	out[#out + 1] = Dump((w.ns.RoutePage.RouteMaterials(plan)))
	return table.concat(out, "\n")
end
-- The keys a line's routes are saved under.
local function Saved(w, line)
	local r = w.ns.Store.Char().route
	local keys = {}
	for key in pairs(r and r[line] and r[line].committed or {}) do keys[#keys + 1] = key end
	table.sort(keys)
	return table.concat(keys, " ")
end
local function Parts(key)
	local _, n = key:gsub("|", "")
	return n + 1
end

-- ---- R1 ------------------------------------------------------------------------------------------------------------------
-- FAULT: "a0" or an empty part put on ctx.key when off; SettingsKey's "a" by the setting alone; the alts asked in Buy mode; or sources of no
-- alt taken for some.
T.case("R1 off, on in Buy mode, on without a usable alt: the plan, ctx.key and the saved keys as without the setting", function()
	local w = World()
	-- An alt that gathers everything and knows every recipe; and one that can do nothing.
	local all = Alt{ gather = {} }
	for _, line in ipairs({ HERBALISM, 186, 393, FISHING }) do all.gather[line] = { skill = 300, max = 300, at = NOW } end
	for spell, data in pairs(w.ns.Recipes) do
		all.prof[data[1]] = { skill = 300, max = 300, at = NOW }
		all.known[data[1]] = all.known[data[1]] or {}
		all.known[data[1]][spell] = true
	end
	local none = Alt{ gather = {} }
	for i, line in ipairs({ FIRST_AID, 185, ALCHEMY, 164, 165, 197, 202, 333 }) do
		w.side = i % 2 == 1 and "A" or "H"
		all.faction, none.faction = w.side, w.side
		for _, mode in ipairs({ "g", "b" }) do
			local what = ("%s, %s, %s"):format(RW.NAME[line], w.side, mode == "g" and "Gather It Yourself" or "Buy")
			Alts{}
			local skill = line < 200 and i < 3 and 1 or 150
			Main(line, skill, 300, nil, { gather = mode == "g" })
			w.PriceAll(5000)
			local function Solve(alts, setting)
				Alts(alts)
				-- (No Route.Forget: it is counted in the key.)
				w.settings.routeAlts = setting
				w.ns.Store.Char().route = nil
				local plan = w.Route.Solve(line)
				T.ok(plan and plan.steps[1], what .. ": (a route)")
				return Said(w, plan), w.Route.Kept(line).ctx.key, Saved(w, line)
			end
			local said, key, saved = Solve({}, nil)
			T.eq(Parts(key), 18, what .. ": ctx.key has the 18 parts it had: " .. key)
			T.eq(saved, mode, what .. ": saved under")
			local tries = mode == "g" and { { "off, with a usable alt", { [MOO] = all }, false },
				{ "on, " .. (i % 2 == 1 and "with no alt" or "with one that can do nothing"), i % 2 == 1 and {} or { [MOO] = none }, true } }
				or { { "on, with a usable alt", { [MOO] = all }, true } }
			for _, t in ipairs(tries) do
				CALLS.Route = 0
				local s, k, c = Solve(t[2], t[3])
				T.ok(s == said, what .. ", " .. t[1] .. ": the same plan\n--- without the setting\n" .. said:sub(1, 1500) .. "\n--- now\n" .. s:sub(1, 1500))
				T.eq(k, key, what .. ", " .. t[1] .. ": ctx.key")
				T.eq(c, saved, what .. ", " .. t[1] .. ": saved under")
				if t[3] == false then T.eq(CALLS.Route, 0, what .. ", " .. t[1] .. ": AltSources.Route asked") end
			end
		end
		collectgarbage()
	end
	w.side = "A"
end)

-- ---- R7 to R9: the made-up guide -----------------------------------------------------------------------------------------
-- One recipe, orange from 60 to 70 and gray from it: 10 crafts, 20 of the herb and 30 of the part. The other items are there for R8: the
-- route never takes them.
local function Guide()
	local function Rec(yellow, green, grey, reagents) return { learn = 1, yellow = yellow, green = green, grey = grey, ups = 1, src = "trainer", step = true,
		reagents = reagents, npcs = {}, fee = 0 } end
	return { line = FIRST_AID, side = "A", recipes = { [STEP] = Rec(70, 70, 70, { { HERB, 2 }, { MADE, 3 } }),
		[STEP + 100] = Rec(1, 2, 3, { { SLOW, 1 }, { FISH, 1 } }) },
		items = { [HERB] = {}, [MADE] = { craftedBy = { OTHER } }, [SLOW] = { craftedBy = { OTHER } }, [FISH] = {} },
		prep = {}, craftOnly = {}, ranks = {}, npcs = {}, tools = {} }
end
-- Main at First Aid 60 with that guide, solved. o: profs (more professions), off (the setting), before(w) (called before the solve).
local function Small(alts, o)
	o = o or {}
	local w = World()
	GUIDE = Guide()
	Alts(alts)
	local profs = { { FIRST_AID, 60, 300 } }
	for _, p in ipairs(o.profs or {}) do profs[#profs + 1] = p end
	Main(FIRST_AID, 60, 300, profs, { gather = true, alts = not o.off })
	w.price[HERB], w.price[MADE] = o.herb or 10, o.made or 1000
	if o.herb == false then w.price[HERB] = nil end
	w.Know(STEP)
	w.ns.Store.Char().route = { [FIRST_AID] = { committed = { [o.off and "g" or "ga"] = { steps = { { 60, 70, STEP } }, skill = 60 } } } }
	if o.before then o.before(w) end
	w.Route.Forget("test")
	local plan = w.Route.Solve(FIRST_AID)
	local st = plan and plan.steps[1]
	T.ok(st and st.spell == STEP and st.crafts == 10, "(10 crafts of the one recipe)")
	return w, plan, st
end
-- A made-up guide is only this case's.
local function Case(name, fn)
	T.case(name, function()
		World().side = "A"
		local ok, err = pcall(fn)
		GUIDE, BOUND, HIDDEN = nil, {}, {}
		if not ok then error(err, 0) end
	end)
end
local function RowOf(rows, item) for _, r in ipairs(rows or {}) do if r.itemID == item then return r end end end

-- FAULT: the alt's units put in all.gather, or left in buyOf; RouteMaterials or LookViews.Parts not taking them off; "a" not in the key.
Case("R7 on: 20 herbs and 30 parts only an alt has are the alt's on every count, and neither bought nor to gather here", function()
	local w, plan, st = Small({ [MOO] = Handy() }, { off = true })
	T.eq(st.all.toBuy, 20 * 10 + 30 * 1000, "(off: all of it bought)")
	T.eq(plan.total.toBuy, st.all.toBuy, "(off: and in the route's Still to Buy)")
	T.eq(st.all.alt and next(st.all.alt), nil, "off: nothing is an alt's")
	local cost, off = st.all.cost, w.Route.Kept(FIRST_AID).ctx.key
	w, plan, st = Small({ [MOO] = Handy() })
	local all = st.all
	for item, want in pairs({ [HERB] = { 20, "gather" }, [MADE] = { 30, "make", MAKE } }) do
		local what = want[2]
		local a = all.alt and all.alt[item]
		T.ok(a ~= nil, what .. ": in all.alt")
		T.eq(("%s %s %s %s"):format(a.n, a.guid, a.kind, tostring(a.spell)), ("%d %s %s %s"):format(want[1], MOO, want[2], tostring(want[3])), what .. ": how many, whose, how")
		T.eq(all.src[item].alt, want[1], what .. ": in all.src")
		T.eq(all.gather[item], nil, what .. ": not in all.gather")
		T.eq(all.buyOf[item], nil, what .. ": not bought")
		T.eq(all.need[item], want[1], what .. ": still needed")
		local row = RowOf(w.ns.RoutePage.RouteMaterials(plan), item)
		T.eq(("%d %d %d %d %d %d %d"):format(row.need, row.alt or -1, row.ahUnits, row.vendorUnits, row.missing, row.buy, row.gather), want[1] .. " " .. want[1] .. " 0 0 0 0 0",
			what .. ": RouteMaterials: needed, the alt's, at the AH, at a vendor, without a price, their cost, to gather")
		row = RowOf(w.ns.LookViews.Parts(plan, st), item)
		T.eq(("%d %d %d %d"):format(row.need, row.left, row.buy, row.gather), want[1] .. " " .. want[1] .. " 0 0", what .. ": LookViews.Parts: needed, left, to buy, to gather")
	end
	T.eq(all.toBuy .. " " .. plan.total.toBuy, "0 0", "Still to Buy: the step's, the route's")
	T.eq(all.cost, cost, "the step's cost is what it was")
	T.eq((select(2, w.ns.RoutePage.RouteMaterials(plan))), 0, "the materials' total")
	for _, e in ipairs(w.ns.RoutePage.FarmList(plan)) do T.ok(e.item ~= HERB and e.item ~= MADE, "not under Where to Farm") end
	local mine = w.Route.Gathers()
	T.eq(tostring(mine[HERB]) .. tostring(mine[MADE]), "nilnil", "nor in Route.Gathers")
	-- The keys.
	local key = w.Route.Kept(FIRST_AID).ctx.key
	T.ok(Parts(key) > 18 and key ~= off, "ctx.key says so: " .. key)
	T.eq(Saved(w, FIRST_AID), "ga", "saved apart: a last")
	-- Held units first, then the alt's.
	w, plan, st = Small({ [MOO] = Handy() }, { before = function(x)
		x.ns.Store.Char().bags = { [HERB] = 6 }
		x.ns.Store.version = x.ns.Store.version + 1
	end })
	T.eq((st.all.have[HERB] or 0) .. " " .. st.all.alt[HERB].n .. " " .. plan.total.toBuy, "6 14 0", "6 held: 14 for the alt")
	w.ns.Store.Char().bags = {}
end)

-- FAULT: the 1.25 left out, or put on the materials alone; or a price of 0 where nothing is known.
Case("R7b an alt's unit weighs 1.25 times its loots, or 1.25 times what making it takes; with nothing known it has no weight", function()
	local function Weights(o)
		local w = Small({ [MOO] = Handy() }, o)
		local ctx = w.Route.Kept(FIRST_AID).ctx
		local herb, how = ctx.price(HERB, ctx.guide.items[HERB])
		return herb, (ctx.price(MADE, ctx.guide.items[MADE])), how, ctx
	end
	local function Near(a, b, what) T.ok(type(a) == "number" and math.abs(a - b) < 1e-9, ("%s: %s, not %s"):format(what, b, tostring(a))) end
	-- (The herb: every loot has one, so 1 loot a unit. The part: 2 herbs and one craft, 0.1.)
	local herb, made, how = Weights({ herb = 5000 })
	Near(herb, 1.25, "gathered")
	T.eq(how, "alt", "gathered: how")
	Near(made, (2 * 5000 / 2500 + 0.1) * 1.25, "made of herbs at 5,000 copper, 2 loots each")
	herb, made = Weights({ herb = 10 })
	Near(herb, 1.25, "gathered, at 10 copper: its loots all the same")
	Near(made, (2 * 0.1 + 0.1) * 1.25, "made of herbs at 10 copper: never under a vendor good's 0.1")
	herb, made = Weights({ herb = false })
	Near(herb, 1.25, "gathered, without a price: its loots all the same")
	Near(made, (2 * 1 + 0.1) * 1.25, "made of herbs without a price: their loots")
end)

-- FAULT: any one of the plan's "never counts" left out; "short" taken for fine; or the best alt by skill alone.
Case("R8 which alts and items count: zone 30, level 28 yes, 27 and unknown no; and what never does", function()
	local w = Small({ [MOO] = Handy() })
	local AS, stamp = w.ns.AltSources, 0
	-- Who Route has for an item with these alts (a stamp of its own each time: nothing kept).
	local function Who(alts, item)
		Alts(alts)
		stamp = stamp + 1
		local list, key = AS.Route(GUIDE, "test " .. stamp)
		T.eq(list == nil, key == nil, "(a list and its key come together)")
		if list then T.ok(next(list) ~= nil, "(no usable alt: nil, never an empty list)") end
		local e = list and list[item]
		return e and e.guid or "nobody"
	end
	local function Herbs(o) return Who({ [MOO] = Alt(o) }, HERB) end
	T.eq(Herbs({ skill = 300, level = 28 }), MOO, "level 28")
	T.eq(Herbs({ skill = 300, level = 27 }), "nobody", "level 27: short")
	T.eq(Herbs({ skill = 300, level = false }), "nobody", "a level nobody knows")
	T.eq(Herbs({ skill = NEED }), MOO, "the skill it asks")
	T.eq(Herbs({ skill = NEED - 1 }), "nobody", "one less")
	T.eq(Herbs({}), "nobody", "its gathering never read")
	T.eq(Who({ [MOO] = Alt{ skill = 300, level = 10 }, [TAL] = Alt{ name = "Tal", skill = 100 } }, HERB), TAL, "the better herbalist too low for the zone: the other one")
	T.eq(Who({}, HERB), "nobody", "no alts")
	T.eq(Who({ [MOO] = Handy() }, MADE), MOO, "a part whose recipe it knows")
	T.eq(Who({ [MOO] = Alt{ prof = MAKES.prof, known = { [OTHER] = {} } } }, MADE), "nobody", "read, and not known")
	T.eq(Who({ [MOO] = Alt{ prof = MAKES.prof } }, MADE), "nobody", "its recipes never read")
	T.eq(Who({ [MOO] = Handy() }, SLOW), "nobody", "a recipe with a cooldown")
	T.eq(w.RD.Gather(FISH), "fish", "(a fish)")
	T.eq(Who({ [MOO] = Alt{ gather = { [FISHING] = { skill = 300, max = 300, at = NOW } } } }, FISH), "nobody", "a fish")
	BOUND[HERB], BOUND[MADE] = true, true
	T.eq(Who({ [MOO] = Handy() }, HERB) .. " " .. Who({ [MOO] = Handy() }, MADE), "nobody nobody", "bound when picked up")
	BOUND[HERB], BOUND[MADE] = nil, nil
	local Items = w.ns.Ignore.Items
	w.ns.Ignore.Items = function() return { [HERB] = true } end
	w.RD.ForgetGather()
	local who = Who({ [MOO] = Handy() }, HERB)
	w.ns.Ignore.Items = Items
	w.RD.ForgetGather()
	T.eq(who, "nobody", "on the player's blacklist")
	T.eq(Who({ [MOO] = Handy() }, HERB), MOO, "(and off it again)")
end)

-- FAULT: a bind type not loaded taken for "not bound"; no ask for it; or a Forget for every answer instead of one after the last.
Case("R8b whether two items bind isn't loaded yet: nobody's; asked for, and one Route.Forget(\"items\") after the last answer", function()
	local w = Small({ [MOO] = Handy() })
	local AS, Items = w.ns.AltSources, w.ns.Items
	Alts{ [MOO] = Handy() }
	HIDDEN[HERB], HIDDEN[MADE] = true, true
	local list = AS.Route(GUIDE, "hidden")
	T.eq(tostring(list and list[HERB]) .. tostring(list and list[MADE]), "nilnil", "neither counts")
	T.ok(Items.Waiting(HERB) and Items.Waiting(MADE), "both are asked for")
	CALLS.items = 0
	HIDDEN[HERB] = nil
	Items.OnEvent("GET_ITEM_INFO_RECEIVED", HERB, true)
	T.run(1)
	T.eq(CALLS.items, 0, "one answer of two: nothing yet")
	HIDDEN[MADE] = nil
	Items.OnEvent("GET_ITEM_INFO_RECEIVED", MADE, true)
	T.run(1)
	T.eq(CALLS.items, 1, "the last one: once")
	list = AS.Route(GUIDE, "loaded")
	T.ok(list and list[HERB] and list[MADE], "and both count then")
end)

-- FAULT: the alts asked before the character's own answer; or after its Buy Instead.
Case("R9 own skill enough: never the alt; too low: the alt; Buy Instead answered: bought", function()
	local _, _, st = Small({ [MOO] = Handy() }, { profs = { { HERBALISM, NEED, 300 } } })
	T.eq((st.all.gather[HERB] or 0) .. " " .. tostring(st.all.alt and st.all.alt[HERB]), "20 nil", "own Herbalism enough: 20 to gather here")
	T.eq(st.all.alt[MADE].n, 30, "(the part is still the alt's)")
	_, _, st = Small({ [MOO] = Handy() }, { profs = { { HERBALISM, NEED - 1, 300 } } })
	T.eq(tostring(st.all.gather[HERB]) .. " " .. st.all.alt[HERB].n, "nil 20", "one less: the alt's")
	_, _, st = Small({ [MOO] = Handy() }, { profs = { { OTHER, 300, 300 } } })
	T.eq(tostring(st.all.alt and st.all.alt[MADE]), "nil", "made by a profession of its own: not the alt's")
	local w
	w, _, st = Small({ [MOO] = Handy() }, { before = function(x) x.ns.Can.SetBuyInstead(HERB, true) end })
	T.eq(tostring(st.all.alt and st.all.alt[HERB]) .. " " .. (st.all.buyOf[HERB] or 0), "nil 200", "Buy Instead: 20 bought at 10")
	w.ns.Can.ResetBuyInstead()
end)

-- ---- the limits ----------------------------------------------------------------------------------------------------------
-- FAULT: the sources kept by Store.version, or not at all: every bag change goes through every alt's zones again.
Case("L1 on: worked out once a line and stamp; drawn again, or after a bag change, no zone is looked for", function()
	local w = Small({ [MOO] = Handy(), [TAL] = Handy({ name = "Tal", skill = 200 }) })
	local function Zones(what, fn)
		CALLS.ZoneFor = 0
		fn()
		T.eq(CALLS.ZoneFor, 0, what .. ": ZoneFor calls")
	end
	local n = 0
	local function BagChange()
		n = n + 1
		w.ns.Store.Char().bags = { [HERB] = n }
		w.ns.Store.version = w.ns.Store.version + 1
	end
	local function Ask()
		local plan = w.Route.Get(FIRST_AID)
		T.eq(plan and plan.stale, nil, "(the kept plan still fits)")
		w.ns.RoutePage.RouteMaterials(plan)
	end
	Zones("asked again", function() for _ = 1, 5 do Ask() end end)
	Zones("after each of 5 bag changes", function()
		for _ = 1, 5 do
			BagChange()
			Ask()
		end
	end)
	Zones("solved again on the same stamp", function() w.Route.Solve(FIRST_AID) end)
	T.eq(w.Route.Kept(FIRST_AID).plan.steps[1].all.alt[HERB].n, 20 - n, "(and it follows the bags)")
	w.ns.Store.Char().bags = {}
	-- (The counter sees it when it is worked out: a new stamp.)
	CALLS.ZoneFor = 0
	w.Route.Forget("test")
	w.Route.Solve(FIRST_AID)
	T.ok(CALLS.ZoneFor > 0, "(a new stamp: looked for)")
end)

-- (A real Alchemy route: the made-up one is so short that going through 50 alts once would be most of it. Each of the 49 others is a little
-- worse at Herbalism, so the answers are Moo's either way. Two bounds, as the two are different work: who gets what is worked out once a stamp
-- and goes through every alt; the solve itself has no reason to. So each list is solved twice on one stamp: only the first works it out.
-- Two solves first, uncounted: the gathering data's own indexes.)
-- FAULT: the alts gone through at every price the solver asks (the second solve); the sources not kept, so worked out at every question; or
-- more than one pass over the alts for an item.
T.case("L2 50 alts: a solve takes at most 5% more loop steps than with 1, for the same route; who gets what at most 300 an alt, once", function()
	local w = World()
	w.side = "A"
	local one, fifty = { [MOO] = Alt{ skill = 300 } }, { [MOO] = Alt{ skill = 300 } }
	for i = 1, 49 do fifty[("Player-1-%08X"):format(4096 + i)] = Alt{ name = "Alt" .. i, skill = 299 } end
	-- The loop steps fn takes, and what it gives.
	local function Count(fn, ...)
		STEPS = 0
		local ok, out = pcall(fn, ...)
		local steps = STEPS
		STEPS = nil
		if not ok then error(out, 0) end
		return steps, out
	end
	-- Two solves on one stamp: { first, again (their loop steps), said, plan (the second's) }.
	local function Solve(alts)
		Alts(alts)
		Main(ALCHEMY, 1, 300, nil, { gather = true, alts = true })
		w.PriceAll(5000)
		w.Route.Forget("test")
		local out = {}
		out.first = Count(w.Route.Solve, ALCHEMY)
		out.again, out.plan = Count(w.Route.Solve, ALCHEMY)
		out.said = Said(w, out.plan)
		return out
	end
	Solve(one)
	Solve(fifty)
	local a, b = Solve(one), Solve(fifty)
	local herbs = 0
	for _, st in ipairs(a.plan.steps) do for _, e in pairs(st.all and st.all.alt or {}) do herbs = herbs + e.n end end
	T.ok(herbs > 0, "(the route takes herbs of the alt's: " .. herbs .. ")")
	T.ok(a.said == b.said, "the same route")
	SAY("ALTS", ("an Alchemy solve: %d loop steps with 1 alt, then %d on the same stamp; %d and %d with 50"):format(a.first, a.again, b.first, b.again))
	-- The solve itself.
	T.ok(a.again * 2 >= a.first, ("(the second solve is a whole one too: %d loop steps after %d)"):format(a.again, a.first))
	T.ok(b.again <= a.again * 1.05, ("on a stamp worked out already: %d loop steps with 1 alt, %d with 50: %.1f%% more"):format(a.again, b.again, (b.again / a.again - 1) * 100))
	-- Who gets what, in a solve: what the first took over the second, for the 49 alts more.
	local each = ((b.first - b.again) - (a.first - a.again)) / 49
	T.ok(each <= 300, ("worked out in a solve: %.0f loop steps an alt, 300 at most (more: not only once)"):format(each))
	-- And asked for by itself, nothing of it kept.
	local AS, guide = w.ns.AltSources, w.Route.Kept(ALCHEMY).ctx.guide
	local function Sources(alts, stamp)
		Alts(alts)
		local steps, list = Count(AS.Route, guide, stamp)
		T.ok(list and next(list) ~= nil, "(there are some)")
		return steps
	end
	local few, many = Sources(one, "L2 one"), Sources(fifty, "L2 fifty")
	T.ok(many > few, "(the counter sees the alts gone through)")
	T.ok((many - few) / 49 <= 300, ("asked for: %.0f loop steps an alt, 300 at most"):format((many - few) / 49))
	local more = Count(function() for _ = 1, 100 do AS.Route(guide, "L2 fifty") end end)
	T.ok(more < many, ("asked 100 times more on that stamp: %d loop steps, less than working it out once more (%d)"):format(more, many))
end)

return T.done()
