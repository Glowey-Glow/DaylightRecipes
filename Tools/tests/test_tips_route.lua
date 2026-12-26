-- The crafting route on item tooltips (Tips.lua): "Route Needs" have / need for an item the routes
-- already worked out still need (Route.Needs(true): never a solve), ore to bars (an ore says how many
-- of it the route's bars take smelted, a bar says the ore still to mine), and the mark on the route
-- step's recipe in Daylight UI's recipe list (Route.Step). And a craft run of the route's step stops
-- at the step's end (Craft.lua).
-- luacheck: globals wipe ADDON_ROOT GetProfessions GetProfessionInfo UnitClass C_TradeSkillUI CreateFrame
-- luacheck: read globals T Fire LoadGloweyLib
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local L = setmetatable({}, { __index = function(_, k) return k end })

local COPPER_ORE, COPPER_BAR, SMELT = 2770, 2840, 2657
local LINEN, BANDAGE = 2589, 3275
UnitClass = function() return "Mage", "MAGE" end
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
GetProfessions = function() return 1 end
GetProfessionInfo = function() return "Mining", nil, 30, 75, nil, nil, 186 end

local HAVE = {}
local function Ns()
	local ns = { ok = true, L = L, Plural = function(n, one, many) return n == 1 and one or many end, state = {} }
	ns.Recipes = { [SMELT] = { 186, { 1, 25, 47, 70 }, { COPPER_ORE, 1 }, { COPPER_BAR, 1 } },
		[BANDAGE] = { 129, { 1, 30, 45, 60 }, { LINEN, 1 }, { 1251, 1 } } }
	ns.Get = function() return true end
	ns.Print = function() end
	ns.Ask = function() return nil end
	ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
	ns.ItemNameOf = function(id) return ({ [COPPER_ORE] = "Copper Ore", [COPPER_BAR] = "Copper Bar" })[id] end
	ns.Store = { version = 0, Count = function(id) return { mine = HAVE[id] or 0 } end, Char = function() return {} end, DB = function() return {} end }
	ns.API = { Colors = function() return nil end }
	local login
	ns.me = { On = function(_, fn) login = fn end, AddTooltipLines = function(_, fn) ns.itemLines = fn end }
	assert(loadfile(ROOT .. "/Tips.lua"))("DaylightRecipes", ns)
	login()
	return ns
end
local function Lines(ns, itemID)
	local got, order = {}, {}
	ns.itemLines({ Line = function(left, right) got[left] = right order[#order + 1] = left end }, { itemID = itemID })
	return got, order
end

T.case("Route Needs: have / need, from the routes already worked out only", function()
	local ns = Ns()
	local cached
	ns.Route = { Needs = function(c) cached = c return { [LINEN] = { need = 40, have = 12, lines = { [129] = 40 } } } end }
	local got = Lines(ns, LINEN)
	T.eq(cached, true, "asked cached only (a tooltip never starts a solve)")
	T.eq(got["Route Needs"], "12 / 40", "Route Needs 12 / 40")
	ns.Route = { Needs = function() return { [LINEN] = { need = 40, have = 40 } } end }
	got = Lines(ns, LINEN)
	T.eq(got["Route Needs"], nil, "held in full: no line")
	ns.Route = { Needs = function() return {} end }
	got = Lines(ns, LINEN)
	T.eq(got["Route Needs"], nil, "no route worked out yet: no line")
	ns.Route = nil
	got = Lines(ns, LINEN)
	T.eq(got["Route Needs"], nil, "no route engine: no line")
end)

T.case("ore to bars: the ore the route's bars take, and the ore a bar still needs mined", function()
	local ns = Ns()
	HAVE = { [COPPER_ORE] = 5, [COPPER_BAR] = 2 }
	ns.Route = { Needs = function() return { [COPPER_BAR] = { need = 20, have = 2 } } end }
	local ore = Lines(ns, COPPER_ORE)
	T.eq(ore["Smelt for Route"], "5 / 18", "Copper Ore: 18 to smelt for the 18 bars still needed, 5 held")
	local bar = Lines(ns, COPPER_BAR)
	T.eq(bar["Route Needs"], "2 / 20", "Copper Bar: Route Needs 2 / 20")
	T.eq(bar["Ore to Mine"], "Copper Ore 13", "and 13 Copper Ore still to mine (18 less the 5 held)")
	HAVE = { [COPPER_ORE] = 30, [COPPER_BAR] = 2 }
	bar = Lines(ns, COPPER_BAR)
	T.eq(bar["Ore to Mine"], nil, "ore enough held: nothing to mine")
	HAVE = {}
end)

T.case("the list mark: the route step's recipe, read again when the route changes", function()
	local ns = Ns()
	ns.state.line, ns.state.skill = 129, 20
	local step = { spell = BANDAGE, to = 40 }
	ns.Route = { version = 1, Step = function(line) return line == 129 and step or nil end }
	T.eq(ns.Tips.Best(), BANDAGE, "the step's recipe")
	step = nil
	ns.Route.version = 2
	T.eq(ns.Tips.Best(), nil, "no step: no mark")
	ns.Route = nil
	T.eq(ns.Tips.Best(), nil, "no route engine: no mark")
end)

T.case("a craft run of the route's step: marked at the step's end, followed while the game casts", function()
	-- (The game's repeat can't be stopped from an addon on Forever: Classic's StopTradeSkillRepeat isn't
	-- in the client (Interface code, API documentation, Wow.exe). The run stays, with Stop up, to its count.)
	local ns = { ok = true, L = L, state = {}, Plural = function(_, a) return a end }
	LoadGloweyLib(ns)
	ns.Recipes = { [BANDAGE] = { 129, { 1, 30, 45, 60 }, { LINEN, 1 }, { 1251, 1 } } }
	ns.Route = { Step = function(line) return line == 129 and { spell = BANDAGE, to = 40 } or nil end }
	ns.API = { Button = function(parent) local b = CreateFrame("Button", nil, parent) b.text = CreateFrame("Frame") return b end }
	local skill = 38
	GetProfessionInfo = function() return "First Aid", nil, skill, 75, nil, nil, 129 end
	-- (The bandage is a recipe the character knows, with materials for ten: the game's Create asks both, as Craft.Count
	-- does since DDS-04's ruling of 2026-12-20.)
	C_TradeSkillUI = { CraftRecipe = function() end,
		GetRecipeInfo = function(id) return id == BANDAGE and { learned = true } or {} end,
		GetCraftableCount = function(id) return id == BANDAGE and 10 or 0 end }
	local makeFrame = CreateFrame
	CreateFrame = function(...)
		local f = makeFrame(...)
		rawset(f, "RegisterUnitEvent", function(self, e) self:RegisterEvent(e) end)
		return f
	end
	assert(loadfile(ROOT .. "/Craft.lua"))("DaylightRecipes", ns)
	CreateFrame = makeFrame
	local Craft = ns.Craft
	T.ok(Craft.Make(BANDAGE, 10), "ten asked for")
	T.eq(Craft.Making().route and Craft.Making().route.to, 40, "a run of the route's step, to 40")
	Fire("UNIT_SPELLCAST_START", "player", "x", BANDAGE)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", BANDAGE)
	T.ok(Craft.Making() ~= nil, "skill 38: goes on")
	skill = 40
	Fire("SKILL_LINES_CHANGED")
	local run = Craft.Making()
	T.ok(run ~= nil, "skill 40: still followed (the game is still casting the rest)")
	T.eq(run and run.stepDone, true, "and marked: the step is made")
	Fire("UNIT_SPELLCAST_START", "player", "x", BANDAGE)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", BANDAGE)
	T.eq(Craft.Making() and Craft.Making().done, 2, "the game's next cast still counted")
	Craft.Cancel()
	-- A recipe that isn't the step: runs its whole count.
	ns.Route = { Step = function() return { spell = 99999, to = 40 } end }
	Craft.Make(BANDAGE, 10)
	T.eq(Craft.Making().route, nil, "not the route's step: no mark")
	Fire("SKILL_LINES_CHANGED")
	T.ok(Craft.Making() ~= nil, "goes on")
	T.eq(Craft.Making().stepDone, nil, "unmarked")
	Craft.Cancel()
	C_TradeSkillUI = nil
	GetProfessionInfo = function() return "Mining", nil, 30, 75, nil, nil, 186 end
end)

-- Double suggestions: the skill-up chat line and the trainer strip say the same thing. With a route
-- worked out, "New recipes at a trainer" names only the ones the route learns (the trainer strip's
-- recommendations, Route.LearnHere); a rank learned from a book or a quest (Cooking, First Aid) is
-- said as the route's card says it, never "train it at a trainer".
T.case("skill-up chat: the route's new recipes only; a book or quest rank never sent to a trainer", function()
	local ns = Ns()
	local said = {}
	ns.Print = function(s) said[#said + 1] = s end
	ns.Gold = function(s) return s end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Where = { KnownSet = function() return {} end, Required = function(spell) return ({ [11] = 20, [12] = 22, [13] = 25 })[spell] end }
	ns.Recipes = { [11] = { 197 }, [12] = { 197 }, [13] = { 197 } }
	ns.Trainers = { [11] = true, [12] = true, [13] = true }
	-- (No route worked out: every trainer recipe that opened, as before.)
	ns.Tips.SkillUp(197, 19, 25, 75)
	T.ok(said[1] and said[1]:find("Spell 11", 1, true) and said[1]:find("Spell 13", 1, true), "no route: all three named")
	-- (A route that learns Spell 12 only: only it.)
	said = {}
	ns.Route = { Get = function(line, cached)
		T.eq(cached, true, "cached only: a skill-up never starts a solve")
		return line == 197 and { steps = { { spell = 12, from = 22, to = 40, learn = { how = "trainer" } } } } or nil
	end }
	ns.Tips.ForgetLine(197)
	ns.Tips.SkillUp(197, 19, 25, 75)
	T.eq(#said, 1, "one line")
	T.ok(said[1]:find("Spell 12", 1, true) and not said[1]:find("Spell 11", 1, true) and not said[1]:find("Spell 13", 1, true),
		"the route's recipe only: " .. tostring(said[1]))
	-- (A route that learns none of them: no line.)
	said = {}
	ns.Route = { Get = function() return { steps = { { spell = 99, from = 1, to = 40 } } } end }
	ns.Tips.ForgetLine(197)
	ns.Tips.SkillUp(197, 19, 25, 75)
	T.eq(#said, 0, "nothing the route learns opened: no line")
	-- Capped: Cooking's Expert is a book, its Artisan a quest (Ranks.lua); Tailoring's a trainer.
	ns.Ranks = { [185] = { [225] = { how = "book" }, [300] = { how = "quest" } }, [197] = { [225] = {} },
		RankName = function(_, cap) return ({ [225] = "Expert", [300] = "Artisan" })[cap] end }
	said = {}
	ns.Tips.SkillUp(185, 149, 150, 150)
	T.ok(said[1] and said[1]:find("learn Expert from its book", 1, true) and not said[1]:find("trainer", 1, true),
		"Cooking at 150: Expert from its book, no trainer: " .. tostring(said[1]))
	said = {}
	ns.Tips.SkillUp(185, 224, 225, 225)
	T.ok(said[1] and said[1]:find("learn Artisan from its quest", 1, true), "Cooking at 225: Artisan from its quest")
	said = {}
	ns.Tips.SkillUp(197, 149, 150, 150)
	T.ok(said[1] and said[1]:find("train Expert at a", 1, true), "Tailoring at 150: train Expert at a trainer")
end)

return T.done()
