-- The Leveling Guide makes what it can instead of buying it, and counts right, on the plugin's real
-- Plan.lua, Calc.lua and Where.lua over its real data files, with a mocked game (the harness of
-- test_market.lua):
--   * a material is made with a recipe of another of your professions (a miner's Blacksmithing
--     smelts its own bars, a prep step "in Mining"), one the profession teaches by itself, or one an
--     earlier step of the route learns (Bolt of Silk Cloth at 100 makes the bolts after it); never
--     with an alt's recipe: that is only mentioned, and only for an alt you can mail;
--   * what you hold is spent once: a prep step's own materials come from it too, and the buy list
--     takes off only what's left (Engineering's Target Dummy with 30 bolts held needs 40);
--   * a step's crafts and the buy list say how far bad luck may take them (19 times in 20);
--   * what a step makes for later steps is worth what making it costs: no profit in "cheapest
--     materials" for a step of Coarse Grinding Stones.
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
local W = { known = {}, ah = {}, sell = {}, age = {}, q = {}, bind = {}, held = {}, standing = {}, alts = {} }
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
ns.Get = function(key)
	if key == "useAH" or key == "talents" then return true end
	return nil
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
	Count = function(id)
		local n = W.held[id] or 0
		return { mine = n, bags = n, bank = 0, mail = 0, alts = {}, altTotal = 0 }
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
}
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("Plan.lua")
local Calc, Plan = ns.Calc, ns.Plan
Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end

local BLACKSMITHING, MINING, TAILORING, ENGINEERING = 164, 186, 197, 202
local SMELT_COPPER, COPPER_ORE, COPPER_BAR = 2657, 2770, 2840
local ROUGH_STONE, COARSE_STONE = 2835, 2836
local BOLT_OF_SILK, SILK_BOLT_ITEM, LINEN_BOLT_ITEM = 3839, 4305, 2996
local TARGET_DUMMY, COPPER_MODULATOR, COPPER_BOLTS, MODULATOR_ITEM, BOLTS_ITEM = 3932, 3926, 3922, 4363, 4359
local SILVERED_SHOULDERS, BRONZE_BAR = 3330, 2841
local COARSE_GRINDING, COARSE_GRINDING_ITEM = 3326, 3478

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
local function preps(route, spell)
	local out = {}
	for _, st in ipairs(route.steps) do
		if st.kind == "prep" and (not spell or st.spell == spell) then out[#out + 1] = st end
	end
	return out
end
local function rowOf(shopping, itemID)
	for _, r in ipairs(shopping.rows) do
		if r.itemID == itemID then return r end
	end
end
-- (A worked-out route of one step, as Route leaves it: its expected crafts and their spread at each
-- point, at the chance its thresholds give.)
local function OneStep(spell, from, to, made)
	local t = Data(spell)
	local exp, var = {}, {}
	for k = from, to - 1 do
		local p = k < t[2] and 1 or (t[4] - k) / (t[4] - t[2])
		exp[k], var[k] = 1 / p, (1 - p) / (p * p)
	end
	return { from = from, steps = { { kind = "craft", spell = spell, from = from, to = to, exp = exp, var = var, alts = {},
		unit = 0, complete = true, mats = 0, sale = 0, made = made, each = 1 } } }
end
-- Blacksmithing from 1 with its first recipes, copper bars dear and their ore cheap.
local function CopperWorld()
	reset()
	W.ah[COPPER_BAR], W.ah[COPPER_ORE], W.ah[ROUGH_STONE], W.ah[COARSE_STONE] = 400, 10, 5000, 5000
	at(BLACKSMITHING, 1, 75, 40, "cost", "start")
end
local function Again()
	ns.Store.version = ns.Store.version + 1
	Plan.Forget()
	return Plan.Get()
end

-- ---- Make it instead of buying it ----------------------------------------------------------------
T.case("a miner's Blacksmithing smelts its own bars: a prep step in Mining, ore on the buy list", function()
	CopperWorld()
	char.prof = { [BLACKSMITHING] = { skill = 1, max = 75 }, [MINING] = { skill = 30, max = 75 } }
	char.known = { [MINING] = { [SMELT_COPPER] = true } }
	local plan = Again()
	local smelt = preps(plan.route, SMELT_COPPER)
	T.ok(#smelt > 0, "a prep step smelts the bars")
	T.eq(smelt[1] and smelt[1].line, MINING, "made in Mining, not this window")
	T.eq(smelt[1] and smelt[1].item, COPPER_BAR, "making Copper Bars")
	local bar, ore = rowOf(plan.shopping, COPPER_BAR), rowOf(plan.shopping, COPPER_ORE)
	T.ok(not (bar and bar.buy > 0), "no Copper Bar to buy")
	T.ok(ore and ore.buy > 0, "Copper Ore to buy in its place")
	local made = 0
	for _, st in ipairs(smelt) do made = made + st.count end
	T.ok(ore and ore.need >= made, "as much ore as the bars smelted take")
	T.eq(Plan.CurrentSpell() ~= SMELT_COPPER, true, "the list's mark is never on another window's recipe")
	-- (Mining unlearned: its recipes are no one's to make with.)
	char.prof = { [BLACKSMITHING] = { skill = 1, max = 75 } }
	plan = Again()
	T.eq(#preps(plan.route, SMELT_COPPER), 0, "without Mining: no smelting")
end)

T.case("an alt who can smelt is only mentioned, and only an alt you can mail", function()
	CopperWorld()
	char.prof = { [BLACKSMITHING] = { skill = 1, max = 75 } }
	W.alts = { alt1 = { name = "Barnacle", known = { [MINING] = { [SMELT_COPPER] = true } } } }
	-- (Store.WhoKnows walks every character saved, the other faction's and other servers' too.)
	local was = ns.Store.WhoKnows
	ns.Store.WhoKnows = function(spell) return spell == SMELT_COPPER and { "Barnacle", "Hordie" } or {} end
	local plan = Again()
	T.eq(#preps(plan.route, SMELT_COPPER), 0, "Barnacle's recipe is never counted on")
	local bar = rowOf(plan.shopping, COPPER_BAR)
	T.ok(bar and bar.buy > 0, "the bars are bought")
	local who = Plan.MadeBy(COPPER_BAR)
	T.eq(who and table.concat(who, ","), "Barnacle", "Barnacle can make them; Hordie (not an alt you can mail) isn't named")
	ns.Store.WhoKnows = was
end)

T.case("Tailoring from 1: the bolts are made with the recipes learned with the profession and on the way", function()
	reset()
	-- (Cloth and bolts at what they fetch: a bolt dearer than the cloth it takes.)
	W.ah[2589], W.ah[LINEN_BOLT_ITEM], W.ah[2592], W.ah[2997], W.ah[4306], W.ah[SILK_BOLT_ITEM] = 24, 51, 127, 385, 175, 859
	at(TAILORING, 1, 75, 150, "cost", "none")
	local plan = Plan.Get()
	local linen, silk = rowOf(plan.shopping, LINEN_BOLT_ITEM), rowOf(plan.shopping, SILK_BOLT_ITEM)
	T.ok(not (linen and linen.buy > 0), "no Bolt of Linen Cloth bought: it's learned with the profession")
	T.ok(not (silk and silk.buy > 0), "no Bolt of Silk Cloth bought: the route learns it at 100")
	-- (The silk bolts are made only after the step that learns them.)
	local learnedAt
	for i, st in ipairs(plan.route.steps) do
		if st.kind == "craft" and st.spell == BOLT_OF_SILK and not learnedAt then learnedAt = i end
		if st.kind == "prep" and st.spell == BOLT_OF_SILK then
			T.ok(learnedAt and learnedAt < i, "a silk bolt prep step comes after Bolt of Silk Cloth is learned")
		end
	end
	T.ok(#preps(plan.route, BOLT_OF_SILK) > 0, "silk bolts are made for the steps after it")
end)

-- ---- Correct the counts --------------------------------------------------------------------------
T.case("what you hold is spent once: 10 Target Dummies with 30 bolts held need 10 more bolts", function()
	reset()
	W.ah[COPPER_BAR], W.ah[BOLTS_ITEM], W.ah[MODULATOR_ITEM] = 20, 500, 3000
	W.held[BOLTS_ITEM] = 30
	at(ENGINEERING, 120, 150, 130, "cost")
	local full = OneStep(TARGET_DUMMY, 120, 130, 4366)
	for k = 120, 129 do full.steps[1].exp[k], full.steps[1].var[k] = 1, 0 end
	local route, shopping = Plan.Counted(full, 120)
	-- Each dummy takes 2 bolts and a Copper Modulator, which takes 2 more: 40 bolts.
	local made = 0
	for _, st in ipairs(preps(route, COPPER_BOLTS)) do made = made + st.count * st.each end
	local bolts = rowOf(shopping, BOLTS_ITEM)
	local held = bolts and math.min(bolts.have.mine, bolts.need) or 0
	local bought = bolts and bolts.buy or 0
	T.eq(held + bought + made, 40, ("the 40 bolts: %d held, %d bought, %d made"):format(held, bought, made))
	T.eq(held, 30, "all 30 held are used")
	T.ok(#preps(route, COPPER_MODULATOR) > 0, "the modulators are made")
end)

T.case("bad luck: the step and the buy list say how far the crafts may run over", function()
	reset()
	at(BLACKSMITHING, 100, 150, 145, "cost")
	local route, shopping = Plan.Counted(OneStep(SILVERED_SHOULDERS, 100, 145, 3481), 100)
	local st = route.steps[1]
	T.eq(st.count, 51, "51 crafts expected")
	T.ok(st.most and st.most > st.count and st.most <= st.count + 8, "up to about " .. tostring(st.most) .. " with bad luck")
	local bronze = rowOf(shopping, BRONZE_BAR)
	T.eq(bronze and bronze.buy, 408, "408 Bronze Bars to buy, as expected")
	T.ok(bronze and bronze.most and bronze.most > bronze.buy, "and up to about " .. tostring(bronze and bronze.most) .. " with bad luck")
	-- (A sure point every craft: no spread, nothing more said.)
	route, shopping = Plan.Counted(OneStep(SILVERED_SHOULDERS, 100, 110, 3481), 100)
	T.eq(route.steps[1].most, route.steps[1].count, "orange: the crafts are sure")
	bronze = rowOf(shopping, BRONZE_BAR)
	T.eq(bronze and bronze.most, nil, "and the buy list says no more")
end)

T.case("a step making Coarse Grinding Stones for later steps shows no profit in cheapest materials", function()
	reset()
	local px = { [2840] = 40, [2841] = 150, [2842] = 300, [1210] = 150, [2835] = 5, [3470] = 60, [2836] = 10, [3478] = 80,
		[2838] = 20, [3575] = 300, [3577] = 600, [1705] = 1000, [4234] = 100, [3466] = 200, [3486] = 200, [2880] = 100, [2319] = 150 }
	for id, v in pairs(px) do W.ah[id] = v end
	at(BLACKSMITHING, 65, 150, 150, "cost", "start")
	local plan = Plan.Get()
	local saw = false
	for _, st in ipairs(crafts(plan.route)) do
		T.ok(st.cost >= -0.5, ("%s: no profit in cheapest materials (%.1f)"):format(ns.SpellName(st.spell), st.cost))
		if st.spell == COARSE_GRINDING then saw = true end
	end
	T.ok(saw, "the route makes Coarse Grinding Stones")
	local stones = rowOf(plan.shopping, COARSE_GRINDING_ITEM)
	T.ok(not (stones and stones.buy > 0), "and never buys them")
	local total = 0
	for _, st in ipairs(plan.route.steps) do total = total + (st.cost or 0) + (st.learn or 0) end
	T.ok(math.abs(total - plan.route.total) < 0.01, "the route's total is its steps'")
end)

return T.done()

