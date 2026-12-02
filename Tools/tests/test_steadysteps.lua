-- Fewer, steadier steps (the Leveling Guide's route), on the plugin's real Plan.lua, Calc.lua and
-- Where.lua over its real data files, with a mocked game (test_onescore.lua's harness):
--   * a recipe's learning is charged over the points the route really uses it for (worked out
--     again with what the first working-out used), and a switch of recipe costs a little, so the
--     route doesn't buy a recipe for one or two crafts where the market takes only a few;
--   * a step under five points goes into its neighbor when that costs no more than a tenth more
--     (Plan.Merge, on made-up ratings);
--   * with no prices at all the route still keeps to recipes (a stand-in cost: what a vendor pays,
--     or the recipe's skill as a price level) and says its prices are missing.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI GetItemInfo UnitFactionGroup wipe bit C_Reputation
-- luacheck: read globals T LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/Plan.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "Plan.lua not found")

-- ---- the game ----------------------------------------------------------------------------------
-- ah: an item's Auction House price (false: none; every other item 1s), age: how long ago it was
-- seen, q: how many were listed (nil: not told), sell: its vendor price, bind: its bind type,
-- held: how many you hold, standing: your standing with a faction.
local W = { known = {}, ah = {}, sell = {}, age = {}, q = {}, bind = {}, held = {}, standing = {}, alts = {}, altHeld = {}, steps = {} }
function UnitFactionGroup() return "Alliance" end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo(id) return "Item" .. id, nil, 1, nil, nil, nil, nil, nil, nil, nil, W.sell[id], nil, nil, W.bind[id] or 0 end
C_Reputation = { GetFactionDataByID = function(id) return { name = "Faction" .. id, reaction = W.standing[id] or 4 } end }

local ns = { ok = true, state = {} }
local S = ns.state
local function load(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
for _, f in ipairs({ "Recipes", "Sources", "Client", "Fixes", "Npcs", "Polestar", "Corrections", "Disenchant" }) do load("DaylightRecipes_Data/Data/" .. f .. ".lua") end

local function Data(spell) return ns.Calc.Thresholds(spell) or ns.Recipes[spell][2] end
local function GameColor(spell, skill)
	local t = Data(spell)
	if skill >= t[4] then return 3 end
	if skill >= t[3] then return 2 end
	if skill >= t[2] then return 1 end
	return 0
end
C_TradeSkillUI = {
	GetAllRecipeIDs = function()
		local out = {}
		for id in pairs(W.known) do out[#out + 1] = id end
		return out
	end,
	GetRecipeInfo = function(id)
		if not W.known[id] then return { learned = false, canSkillUp = false, numSkillUps = 0 } end
		local color = GameColor(id, S.skill)
		local can = color ~= 3 and not (S.max > 0 and S.skill >= S.max)
		return { learned = true, relativeDifficulty = color, canSkillUp = can, numSkillUps = can and 1 or 0 }
	end,
}
local SET = {}       -- the case's own settings (gatherSelf, altMats)
ns.Get = function(key)
	if key == "useAH" or key == "talents" then return true end
	return SET[key]
end
ns.Ask = function(name, ...)
	local fn = C_TradeSkillUI[name]
	if type(fn) ~= "function" then return nil end
	return fn(...)
end
ns.Faction = function() return "A" end
ns.SpellName = function(id) return ns.RecipeNames[id] or ("Spell" .. id) end
ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
ns.Changed = function() end
ns.Print = function() end
local char = { targets = {}, plans = {} }
ns.Store = {
	version = 0,
	Char = function() return char end,
	-- (W.altHeld[id] = { { name, count, at }, ... }: what your alts hold of it.)
	Count = function(id)
		local n = W.held[id] or 0
		local list, total = {}, 0
		for _, a in ipairs(W.altHeld[id] or {}) do
			list[#list + 1] = { name = a[1], count = a[2], at = a[3] }
			total = total + a[2]
		end
		return { mine = n, bags = n, bank = 0, mail = 0, alts = list, altTotal = total }
	end,
	WhoKnows = function() return {} end,
	Alts = function() return W.alts end,
	SeenVendor = function() return nil end,
	SaveKnown = function() end,
}
ns.Prices = {
	Mogul = function() return false end,
	Has = function() return not W.none end,
	Get = function(id)
		local v = W.ah[id]
		if v == false or W.none then return nil end
		return v or 100
	end,
	Age = function(id) if not W.none then return W.age[id] or 3600 end end,
	Quantity = function(id) if not W.none then return W.q[id] or W.qAll end end,
	-- (An item's Auction House price steps, read: W.steps[id] = { { q, p }, ... } cheapest first.)
	Steps = function(id)
		local list = W.steps[id]
		if list then return { at = 0, list = list, full = true } end
	end,
}
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("Plan.lua")
local Calc, Plan = ns.Calc, ns.Plan
Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end

local BLACKSMITHING = 164

-- A character: this profession at this skill and cap, aiming for `target`, with this goal; knowing
-- every recipe of it learnable by then, or (known = "trainer") only the ones a trainer teaches by
-- then and those every character has, ("start") only the ones from skill 1, ("none") none: the game
-- has listed none yet.
local function at(line, skill, cap, target, goal, known)
	S.line, S.name, S.skill, S.max, S.linked = line, "Profession", skill, cap, false
	W.known = {}
	for spell, data in pairs(ns.Recipes) do
		if data[1] == line and type(data[2]) == "table" and known ~= "none" then
			if known == "start" then
				if (data[2][1] or 0) <= 1 then W.known[spell] = true end
			elseif known == "trainer" then
				local auto = ns.AutomaticRecipes and ns.AutomaticRecipes[spell]
				local req = ns.Where.Required(spell)
				if auto or (ns.Trainers[spell] and req and req <= skill) then W.known[spell] = true end
			elseif (data[2][1] or 0) <= skill then
				W.known[spell] = true
			end
		end
	end
	char.targets[line] = target
	DaylightRecipesDB = { routeGoal = goal }
	ns.Store.version = ns.Store.version + 1
	ns.Where.ForgetKnown()
	Calc.Forget()
	Plan.Forget()
end
local function reset()
	W.ah, W.sell, W.age, W.q, W.bind, W.held, W.standing, W.alts = {}, {}, {}, {}, {}, {}, {}, {}
	W.altHeld, W.steps, W.qAll, W.none = {}, {}, nil, nil
	for k in pairs(SET) do SET[k] = nil end
	char.prof, char.known, char.name = nil, nil, "Jorkt"
	W.history = nil
end

local TAILORING = 197
local function steps(route)
	local out, short = {}, 0
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" then
			out[#out + 1] = s
			if s.to - s.from < 5 then short = short + 1 end
		end
	end
	return out, short
end

-- ---- Learning over the points used, a switch's cost --------------------------------------------------
-- Tailoring and Blacksmithing 1 to 300, every item 1s with 30 of each listed (the market is taken to
-- buy 3 of anything a step makes): before, the Auction House goal bought a recipe for every two or
-- three crafts it could sell (Tailoring: 34 steps, 13 under five points, 1g 90s of recipes; its
-- learning spread over the 20-odd points each could give, not the two it was used for).
local function world(line, goal)
	reset()
	W.qAll = 30
	at(line, 1, 0, 300, goal, "trainer")
	local route = Plan.Get().route
	local list, short = steps(route)
	local learn = 0
	for _, s in ipairs(list) do learn = learn + (s.learn or 0) end
	return route, list, short, learn
end
T.case("a thin market: no recipe bought for a craft or two, few short steps", function()
	for _, line in ipairs({ TAILORING, BLACKSMITHING }) do
		for _, goal in ipairs({ "auction", "cost" }) do
			local route, list, short = world(line, goal)
			T.ok(route.complete, line .. " " .. goal .. ": priced")
			T.ok(short <= 3, ("%d %s: at most 3 steps under five points (%d of %d)"):format(line, goal, short, #list))
			-- (Every point from 1 to 300 still planned, in order.)
			local k = 1
			for _, s in ipairs(route.steps) do
				if s.kind == "craft" then
					T.ok(s.from == k or s.from > k, line .. " " .. goal .. ": steps in order at " .. s.from)
					k = s.to
				end
			end
		end
	end
	local _, list, _, learn = world(TAILORING, "auction")
	T.ok(learn < 6000, "Tailoring, selling: under 60s of recipes bought (" .. learn .. ")")
	T.ok(#list <= 26, "Tailoring, selling: 26 steps at most (" .. #list .. ")")
end)

T.case("the figures shown leave out a switch's cost: the step and its choices on one scale", function()
	for _, goal in ipairs({ "auction", "cost" }) do
		local _, list = world(TAILORING, goal)
		for _, s in ipairs(list) do
			for _, a in ipairs(s.alts or {}) do
				if not a.find and type(s.perPoint) == "number" then
					T.ok(a.perPoint >= s.perPoint - 1e-6, ("%s: %s offered at %s, no better than the step's %s"):format(goal,
						ns.SpellName(a.spell), tostring(a.perPoint), tostring(s.perPoint)))
				end
			end
		end
	end
end)

T.case("part way through a step: it still says where it began", function()
	reset()
	W.qAll = 30
	at(TAILORING, 1, 0, 300, "cost", "trainer")
	local first = steps(Plan.Get().route)[1]
	T.ok(first and first.to - first.from >= 3, "a first step of a few points (" .. tostring(first and first.from) .. "-" .. tostring(first and first.to) .. ")")
	S.skill = first.from + 2
	local now = steps(Plan.Get().route)[1]
	T.eq(now and now.spell, first.spell, "the same step")
	T.eq(now and now.from, first.from + 2, "what's left of it from your skill")
	T.eq(now and now.start, first.from, "and where it began, for its heading and bar")
end)

-- ---- Merge: a short step into its neighbor ----------------------------------------------------------
-- Made-up ratings: recipe 1 for 10-20, recipe 2 for 20-22 (2s a point there), recipe 3 for 22-30.
local function Step(spell, from, to, learn)
	return { kind = "craft", spell = spell, from = from, to = to, exp = {}, var = {}, pp = {}, sc = {}, alts = {}, learn = learn,
		source = learn and "trainer" or nil, complete = true }
end
local function Rated(points)   -- points: { [spell] = { rank a point at 20 and 21, else 1000 } }
	local bySpell, atK = {}, {}
	for spell = 1, 3 do bySpell[spell] = { spell = spell, ups = 1, mats = 100, complete = true } end
	for k = 10, 49 do
		atK[k] = {}
		for spell = 1, 3 do
			local v = (k == 20 or k == 21) and points[spell] or 1000
			if v then atK[k][bySpell[spell]] = { v, 0.5, v, 0 } end
		end
	end
	return atK, bySpell
end
T.case("Merge: a step under five points goes into a neighbor costing no more than a tenth more", function()
	-- (The short step costs 200 for its two points and a switch of 50 (half a craft's materials): 250;
	-- its neighbor may cost up to 275.)
	local list = { Step(1, 10, 20), Step(2, 20, 22), Step(3, 22, 30) }
	local atK, bySpell = Rated({ 130, 100, 160 })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 2, "merged: two steps left")
	T.eq(list[1].to, 22, "into the step before, which now runs to 22")
	T.eq(list[1].pp[21], 130, "with its own figure at those points")
	T.ok(list[1].exp[20] and math.abs(list[1].exp[20] - 2) < 1e-9, "and its own crafts there")
	list = { Step(1, 10, 20), Step(2, 20, 22), Step(3, 22, 30) }
	atK, bySpell = Rated({ 150, 100, 160 })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 3, "a fifth dearer: kept")
	list = { Step(1, 10, 20), Step(2, 20, 22), Step(3, 22, 30) }
	atK, bySpell = Rated({ 150, 100, 120 })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 2, "the cheaper neighbor wins")
	T.eq(list[2].from, 20, "the step after starts at 20")
	-- A recipe bought for the short step alone: its price counts as saved.
	list = { Step(1, 10, 20), Step(2, 20, 22, 500), Step(3, 22, 30) }
	atK, bySpell = Rated({ 300, 100, 1000 })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 2, "its 5s recipe not bought: merged")
	-- Used again later: learned there instead.
	list = { Step(1, 10, 20), Step(2, 20, 22, 500), Step(3, 22, 40), Step(2, 40, 50) }
	atK, bySpell = Rated({ 130, 100, 1000 })
	Plan.Merge(list, atK, bySpell)
	T.eq(list[#list].spell, 2, "the later step of it kept")
	T.eq(list[#list].learn, 500, "and learns it now")
	-- The same recipe on both sides: one step.
	list = { Step(1, 10, 20), Step(2, 20, 22), Step(1, 22, 30) }
	atK, bySpell = Rated({ 130, 100, 1000 })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 1, "one step of it")
	T.ok(list[1].from == 10 and list[1].to == 30, "from 10 to 30")
	-- Not across a rank, nor into a recipe that gives no point there.
	list = { Step(1, 10, 20), { kind = "rank", at = 20, cap = 150 }, Step(2, 20, 22), Step(3, 22, 30) }
	atK, bySpell = Rated({ 130, 100, false })
	Plan.Merge(list, atK, bySpell)
	T.eq(#list, 4, "kept: across a rank, and the step after gives no point there")
end)

-- ---- No prices at all --------------------------------------------------------------------------------
T.case("no prices at all: a steady route on a stand-in, said to be missing prices", function()
	for _, line in ipairs({ TAILORING, BLACKSMITHING }) do
		for _, sells in ipairs({ false, true }) do
			reset()
			W.none = true
			-- (What a vendor pays for an item, when the game has said: the stand-in's base.)
			if sells then for id = 1, 30000 do W.sell[id] = 10 + id % 97 end end
			at(line, 1, 0, 300, "cost", "trainer")
			local route = Plan.Get().route
			local list, short = steps(route)
			T.eq(route.complete, false, line .. ": prices missing, said")
			T.ok(short <= 1, ("%d: at most one step under five points (%d of %d)"):format(line, short, #list))
			T.ok(#list <= 26, ("%d: 26 steps at most (%d)"):format(line, #list))
		end
	end
	reset()
	W.none = true
	at(TAILORING, 1, 0, 300, "cost", "trainer")
	local list = steps(Plan.Get().route)
	T.ok(#list <= 20, "Tailoring, no prices: 20 steps at most (" .. #list .. ")")
end)

return T.done()
