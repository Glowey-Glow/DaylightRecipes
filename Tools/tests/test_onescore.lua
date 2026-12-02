-- The Leveling Guide rates every recipe one way, and counts what you gather, hold and have mailed,
-- on the plugin's real Plan.lua, Calc.lua and Where.lua over its real data files, with a mocked game
-- (the harness of test_makeit.lua, with settings, alts' holdings and Auction House price steps):
--   * a step's figure a skill point, its Other Choices and Also Good Right Now are worked out the same
--     way (Plan's Rater: a cost over the chance, a profit times it), and only choices no better than
--     the step are offered, in order;
--   * Craft Next ranks your recipes for the route's goal, not their materials' cost alone;
--   * the route picks on what its materials cost for the amount it buys (the average up the Auction
--     House's price steps), so a thin cheap step never picks a recipe whose card then costs more;
--   * Gather It Yourself: what you gather is "gather N", never on the buy list, and the step says
--     that gathering made it the pick;
--   * Whole Route Cost (every material at market) and Gold You Still Need (the Materials tab's To Buy
--     and the recipes to learn) are told apart, and agree with the buy list;
--   * Use Your Alts' Materials: off, an alt's stock is only mentioned; on, it is mailed ("mail 4 from
--     Barnacle") and only the rest is bought and priced.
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
	Has = function() return true end,
	Get = function(id)
		local v = W.ah[id]
		if v == false then return nil end
		return v or 100
	end,
	Age = function(id) return W.age[id] or 3600 end,
	Quantity = function(id) return W.q[id] end,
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
local COPPER_ORE, COPPER_BAR = 2770, 2840
local ROUGH_STONE, COARSE_STONE = 2835, 2836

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
	W.altHeld, W.steps = {}, {}
	for k in pairs(SET) do SET[k] = nil end
	char.prof, char.known, char.name = nil, nil, "Jorkt"
	W.history = nil
end
local function crafts(route)
	local out = {}
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" then out[#out + 1] = s end
	end
	return out
end
local function rowOf(shopping, itemID)
	for _, r in ipairs(shopping.rows) do
		if r.itemID == itemID then return r end
	end
end
-- Blacksmithing from 1 with its first recipes, copper bars dear and their ore cheap.
local function CopperWorld()
	reset()
	W.ah[COPPER_BAR], W.ah[COPPER_ORE], W.ah[ROUGH_STONE], W.ah[COARSE_STONE] = 400, 10, 5000, 5000
	at(BLACKSMITHING, 1, 75, 40, "cost", "start")
end

local FIRST_AID = 129
local WOOL, BRUISEWEED, LESSER_HEALING_ITEM = 2592, 2453, 858
local LINEN = 2589
local LESSER_HEALING, HEALING_POTION = 1244432, 1244433
local LINEN_BANDAGE = 3275
local function plainRun()
	ns.Store.version = ns.Store.version + 1
	Calc.Forget()
	Plan.Forget()
	return Plan.Get()
end

-- ---- One way to rate a recipe a point -------------------------------------------------------------
T.case("a point's figure: a cost over the chance, a profit times it", function()
	T.eq(Plan.PerPoint(100, 0.5), 200, "a cost of 1s at one craft in two: 2s a point")
	T.eq(Plan.PerPoint(-100, 0.5), -50, "a profit of 1s at one craft in two: counted at 50c")
	T.eq(Plan.PerPoint(-100, 1, 2), -50, "a craft giving two points shares its profit between them")
end)

T.case("Other Choices: on the step's own scale, no better than it, in order; the step has its own figure", function()
	for _, goal in ipairs({ "auction", "cost", "vendor" }) do
		reset()
		W.ah[LESSER_HEALING_ITEM], W.q[LESSER_HEALING_ITEM] = 2000, 100
		at(FIRST_AID, 83, 150, 150, goal)
		local route = Plan.Get().route
		local n = 0
		for _, s in ipairs(crafts(route)) do
			T.ok(type(s.perPoint) == "number", goal .. ": " .. ns.SpellName(s.spell) .. " has its figure a skill point")
			local last
			for _, a in ipairs(s.alts or {}) do
				if not a.find and type(s.perPoint) == "number" then
					n = n + 1
					T.ok(a.perPoint >= s.perPoint - 1e-6, ("%s: %s (%s) is no better than the step %s (%s)"):format(goal,
						ns.SpellName(a.spell), tostring(a.perPoint), ns.SpellName(s.spell), tostring(s.perPoint)))
					T.ok(not last or a.perPoint >= last - 1e-6, goal .. ": the choices in order")
					last = a.perPoint
				end
			end
		end
		T.ok(n > 0, goal .. ": some choices offered (" .. n .. ")")
	end
end)

T.case("Craft Next ranks for the goal: a recipe that sells well first when selling, not when buying cheapest", function()
	reset()
	-- (20s each, 100 listed: the market is taken to buy 10 of them.)
	W.ah[LESSER_HEALING_ITEM], W.q[LESSER_HEALING_ITEM] = 2000, 100
	at(FIRST_AID, 83, 150, 150, "auction")
	local top = Plan.CraftNext(1)[1]
	T.eq(top and ns.SpellName(top.spell), ns.SpellName(LESSER_HEALING), "selling: the potion that sells for 20s")
	T.ok(top and top.perPoint and top.perPoint < 0, "a profit")
	at(FIRST_AID, 83, 150, 150, "cost")
	top = Plan.CraftNext(1)[1]
	T.ok(top and top.spell ~= LESSER_HEALING, "cheapest materials: not the potion (" .. tostring(top and ns.SpellName(top.spell)) .. ")")
	T.ok(top and top.perPoint and top.perPoint > 0, "a cost")
end)

T.case("Also Good Right Now: only your recipes at least as good as the step, rated the same way", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "cost")
	local list = Plan.CraftNext(10)
	T.ok(#list >= 3, "several recipes give points at 83 (" .. #list .. ")")
	local best, worst = list[1], list[#list]
	local none = Plan.AlsoGood({ kind = "craft", spell = best.spell }, 3)
	for _, e in ipairs(none) do T.ok(e.rank <= best.rank + 1e-6, "the step is the best: only one as good (" .. ns.SpellName(e.spell) .. ")") end
	local also = Plan.AlsoGood({ kind = "craft", spell = worst.spell }, 3)
	T.ok(#also > 0 and #also <= 3, "a dear step: the better ones offered (" .. #also .. ")")
	for i, e in ipairs(also) do
		T.ok(e.rank <= worst.rank + 1e-6, ns.SpellName(e.spell) .. " is at least as good as the step")
		T.eq(e.spell, list[i].spell, "best first, as Craft Next has them")
		T.ok(e.spell ~= worst.spell, "never the step itself")
	end
end)

-- ---- Priced for the amount the route buys -----------------------------------------------------------
-- First Aid 1 to 75 with Linen Cloth's Auction House steps read: 10 at 5c, then 3s. On its one cheapest
-- price a Linen Bandage costs 5c and was the pick; its card then cost about 3s a craft (Repriced, after
-- the choice) while its alternatives were still shown at 5c a cloth.
T.case("a thin cheap price step: the route picks on the average for what it buys, cards and choices alike", function()
	reset()
	W.steps[LINEN] = { { q = 10, p = 5 }, { q = 1000, p = 300 } }
	at(FIRST_AID, 1, 75, 75, "cost")
	local route = Plan.Get().route
	local offered = false
	for _, s in ipairs(crafts(route)) do
		T.ok(s.spell ~= LINEN_BANDAGE, "not Linen Bandage at 5c a cloth: " .. s.from .. "-" .. s.to)
		T.ok(math.abs(s.cost - s.count * s.unit) < 0.01, ns.SpellName(s.spell) .. ": its card is what it was picked on")
		for _, a in ipairs(s.alts or {}) do
			if a.spell == LINEN_BANDAGE then
				offered = true
				T.ok(a.perPoint > 250, "Linen Bandage offered at the average, not 5c (" .. tostring(a.perPoint) .. ")")
			end
		end
	end
	T.ok(offered, "Linen Bandage is still offered as a choice")
end)

-- ---- Gather It Yourself: gather it, don't buy it ------------------------------------------------------
-- First Aid 115, Wool Cloth at 1.50s and Bruiseweed at 3s, Bruiseweed one you can gather.
local function gathering(on)
	SET.gatherSelf = on or nil
	ns.Gathering = on and { Has = function() return true end, Self = function(id) return id == BRUISEWEED end,
		SkillKey = function() return "182=150" end } or nil
end
T.case("Gather It Yourself: gather N on the step and the list, never bought, and why the step", function()
	reset()
	W.ah[WOOL], W.ah[BRUISEWEED] = 150, 300
	gathering(true)
	at(FIRST_AID, 115, 150, 150, "cost")
	local plan = Plan.Get()
	local first = crafts(plan.route)[1]
	T.eq(first and first.spell, HEALING_POTION, "Healing Potion, its Bruiseweed gathered")
	T.eq(first and first.why, "gather", "the step says gathering made it the pick")
	local got = first and first.got and first.got[BRUISEWEED]
	T.ok(got and got.gather > 0 and got.buy == 0, "its checklist: gather " .. tostring(got and got.gather) .. ", buy none")
	local row = rowOf(plan.shopping, BRUISEWEED)
	T.ok(row and row.gather == row.need and row.buy == 0, "the list: gather " .. tostring(row and row.gather) .. " of " .. tostring(row and row.need))
	T.eq(row and row.cost, nil, "and nothing to pay for it")
	local sum = 0
	for _, r in ipairs(plan.shopping.rows) do sum = sum + (r.cost or 0) end
	T.eq(plan.shopping.buyTotal, sum, "To buy is the rows bought")
	T.ok(plan.route.total > plan.shopping.buyTotal + 1, "the whole route still counts it at market")
	T.ok(char.plans[FIRST_AID] and char.plans[FIRST_AID].gather and char.plans[FIRST_AID].gather[BRUISEWEED],
		"saved with the plan: the buy lists leave it out")
	gathering(false)
	plan = plainRun()
	local again = rowOf(plan.shopping, BRUISEWEED)
	T.ok(not again or again.gather == nil, "off: nothing gathered")
end)

-- ---- Whole Route Cost and Gold You Still Need ------------------------------------------------------
T.case("Whole Route Cost and Gold You Still Need: one at market, one what the Materials tab buys and the recipes", function()
	CopperWorld()
	W.held[COPPER_BAR] = 6
	local plan = plainRun()
	local learn, sum = 0, 0
	for _, s in ipairs(plan.route.steps) do learn = learn + (s.learn or 0) end
	for _, r in ipairs(plan.shopping.rows) do sum = sum + (r.cost or 0) end
	T.eq(plan.shopping.buyTotal, sum, "the Materials tab's To Buy is its rows")
	T.ok(type(plan.still) == "number" and math.abs(plan.still - (sum + learn)) < 0.01, "Gold You Still Need: To Buy and the recipes")
	T.ok(plan.route.total - plan.still >= 6 * 400 - 0.01, "the whole route counts the 6 bars you hold at market; what you still need doesn't")
end)

-- ---- Use Your Alts' Materials -------------------------------------------------------------------------
-- Blacksmithing from 1, copper bars 4s each and none of yours; Barnacle holds 4 of them.
T.case("Use Your Alts' Materials: off, mentioned; on, mail 4 from Barnacle and buy only the rest", function()
	CopperWorld()
	W.altHeld[COPPER_BAR] = { { "Barnacle", 4, 1000 } }
	local plan = plainRun()
	local off = rowOf(plan.shopping, COPPER_BAR)
	T.ok(off and off.need > 4, "the route needs copper bars (" .. tostring(off and off.need) .. ")")
	T.eq(off and off.buy, off and off.need, "off: all bought")
	T.eq(off and off.mail, nil, "and nothing mailed")
	local stillOff, totalOff = plan.still or 0, plan.route.total
	SET.altMats = true
	plan = plainRun()
	local on = rowOf(plan.shopping, COPPER_BAR)
	T.ok(on and on.mail and on.mail[1] and on.mail[1].name == "Barnacle" and on.mail[1].n == 4, "on: mail 4 from Barnacle")
	T.eq(on and on.buy, off and off.need - 4, "buy only the rest")
	T.ok(on and on.cost and math.abs(on.cost - (off.need - 4) * 400) < 0.01, "priced only for what is bought")
	T.ok(type(plan.still) == "number" and math.abs((stillOff - plan.still) - 4 * 400) < 0.01, "Gold You Still Need is 16s less")
	T.ok(math.abs(totalOff - plan.route.total) < 0.01, "the whole route, at market, is the same")
	local step
	for _, s in ipairs(plan.route.steps) do
		if s.got and s.got[COPPER_BAR] and #s.got[COPPER_BAR].mail > 0 then step = s break end
	end
	T.ok(step ~= nil, "the step using them says who mails them")
	T.eq(step and step.got[COPPER_BAR].mail[1].at, 1000, "with when their bags were read")
	-- More than the route needs: only what it needs is mailed, nothing bought.
	W.altHeld[COPPER_BAR] = { { "Barnacle", 400, 1000 } }
	plan = plainRun()
	on = rowOf(plan.shopping, COPPER_BAR)
	T.ok(on and on.buy == 0 and on.mail and on.mail[1].n == on.need, "Barnacle has plenty: mail what is needed, buy none")
	SET.altMats = nil
end)

return T.done()
