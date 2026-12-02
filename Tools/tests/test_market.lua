-- The Leveling Guide sells only what the market takes, and plans only recipes you can get, on the
-- plugin's real Plan.lua, Calc.lua and Where.lua over its real data files, with a mocked game (the
-- harness of test_guide.lua):
--   * what a route makes is sold on the Auction House only as far as the market takes it (a tenth
--     of what's listed, at least 1 and at most 10; with nothing known, none), the rest vendored;
--     the steps say how many of each, and the route's total agrees;
--   * a profit under a tenth of the materials never outranks a recipe that costs less than that;
--   * a value too high to believe is held at six times the materials (never a vendor's);
--   * an unpriced product, a stale price or a single listing counts at its vendor value;
--   * a recipe item is bought on the Auction House only while it is listed and its price fresh,
--     never one bound on pickup; one in your bags or bank is free; a reputation's recipe waits for
--     the standing; a vendor's gold price counts (not Merchant's Favor); a recipe whose item only
--     drops is never a step, only another choice "if you find its recipe";
--   * Gold Needed First is the materials to buy and the recipes to learn.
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
local W = { known = {}, ah = {}, sell = {}, age = {}, q = {}, bind = {}, held = {}, standing = {} }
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

local FIRST_AID, COOKING, TAILORING = 129, 185, 197
local LESSER_HEALING, POTION = 1244432, 858      -- Lesser Healing Potion (First Aid): {55, 85, 105, 125}
local WOOL, WOOL_BANDAGE_ITEM = 2592, 3530      -- Wool Cloth, and what Wool Bandage (3277) makes

-- A character: this profession at this skill and cap, aiming for `target`, with this goal; knowing
-- every recipe of it learnable by then, or (known = "trainer") only the ones a trainer teaches by
-- then and those every character has.
local function at(line, skill, cap, target, goal, known)
	S.line, S.name, S.skill, S.max, S.linked = line, "Profession", skill, cap, false
	W.known = {}
	for spell, data in pairs(ns.Recipes) do
		if data[1] == line and type(data[2]) == "table" then
			if known == "trainer" then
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
	Calc.Forget()
	Plan.Forget()
end
local function reset()
	W.ah, W.sell, W.age, W.q, W.bind, W.held, W.standing = {}, {}, {}, {}, {}, {}, {}
	W.history = nil
end
local function crafts(route)
	local out = {}
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" then out[#out + 1] = s end
	end
	return out
end
-- One craft's materials at the price the route charges them (each bought: none of these is made).
local function Mats(spell)
	local m = 0
	for _, x in ipairs(Calc.Materials(spell)) do m = m + Calc.Unit(x[1]) * x[2] end
	return m
end
local function Steps(plan, spell)
	local out = {}
	for _, s in ipairs(crafts(plan.route)) do
		if s.spell == spell then out[#out + 1] = s end
	end
	return out
end

-- ---- Sell only what the market takes ------------------------------------------------------------
-- First Aid 83, Auction House goal: Lesser Healing Potion is orange and yellow up to 105 and its
-- potion sells for half again its materials. 30 are listed: the market takes 3.
T.case("the Auction House takes a tenth of what's listed: the rest is vendored, and the totals agree", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "auction")
	local m = Mats(LESSER_HEALING)
	W.ah[POTION], W.q[POTION], W.sell[POTION] = math.floor(m * 1.5), 30, 7
	Calc.Forget()
	Plan.Forget()
	local plan = Plan.Get()
	local steps = Steps(plan, LESSER_HEALING)
	T.ok(#steps > 0, "the route makes the potion")
	local sold, made = 0, 0
	local sale = math.floor(W.ah[POTION] * 0.95 + 0.5)
	for _, s in ipairs(steps) do
		T.ok(s.sell ~= nil and s.rest ~= nil, "a step says how many it sells and vendors")
		sold = sold + (s.sell or 0)
		made = made + s.count
		-- (Its cost: the materials, less what sells at the Auction House's price and the rest at the vendor's.)
		local want = s.count * m - ((s.sell or 0) * sale + (s.rest or 0) * 7)
		T.ok(math.abs(s.cost - want) < 0.01, ("its cost %.2f is the materials less 3 sold and the rest vendored (%.2f)"):format(s.cost, want))
	end
	T.ok(math.abs(sold - 3) < 1e-6, "the route sells 3 potions on the Auction House in all (" .. sold .. ")")
	T.ok(made > 3, "and makes more than that (" .. made .. "): those are vendored")
	local total = 0
	for _, s in ipairs(plan.route.steps) do total = total + (s.cost or 0) + (s.learn or 0) end
	T.ok(math.abs(total - plan.route.total) < 0.01, "the route's total is its steps'")
end)

T.case("with nothing said about how many are listed, nothing is counted as sold there", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "auction")
	local m = Mats(LESSER_HEALING)
	W.ah[POTION], W.sell[POTION] = math.floor(m * 1.5), 7
	Calc.Forget()
	Plan.Forget()
	T.eq(Calc.Takes(POTION, 2), 0, "the market takes none, by what's known")
	for _, s in ipairs(Steps(Plan.Get(), LESSER_HEALING)) do
		T.eq(s.sell, 0, "none sold on the Auction House")
		T.ok(math.abs(s.cost - s.count * (m - 7)) < 0.01, "every one at the vendor's price")
	end
end)

T.case("Calc.Takes: a tenth of what's listed (1 to 10), or what sells a day times the days", function()
	reset()
	Calc.Forget()
	W.q[POTION] = 31
	T.eq(Calc.Takes(POTION, 2), 3, "31 listed: 3")
	W.q[POTION] = 5
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 1, "5 listed: at least 1")
	W.q[POTION] = 5000
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 10, "5000 listed: at most 10")
	W.q[POTION] = 0
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 0, "none listed: none")
	-- (A history reader's days, which know how many were listed: 1000, 960, 920, 880 at one price:
	-- about 40 go a day; two days of them: 80.)
	local today = math.floor(time() / 86400)
	Calc.AddHistory(function(id)
		if id ~= POTION or not W.history then return nil end
		return { today - 3, 500, 1000, today - 2, 500, 960, today - 1, 500, 920, today, 500, 880 }
	end)
	W.q[POTION], W.history = 880, true
	Calc.Forget()
	local s = Calc.Signal(POTION)
	T.ok(s and math.abs((s.sold or 0) - 40) < 1e-6, "the history says about 40 go a day")
	T.eq(s and s.usual, 500, "and its usual price is the week's median")
	T.eq(Calc.Takes(POTION, 2), 80, "the market takes 80 over two days")
	W.ah[POTION] = 900
	Calc.Forget()
	T.eq(Calc.SellPrice(POTION), 500, "a price above the usual sells at the usual")
end)

T.case("a profit under a tenth of the materials never outranks a recipe that costs less than that", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "auction")
	-- Wool Bandage (orange at 83) costs one copper a craft and sells for it: no cost, no profit.
	W.ah[WOOL], W.ah[WOOL_BANDAGE_ITEM], W.q[WOOL_BANDAGE_ITEM] = 1, 1, 1000
	W.q[POTION] = 1000
	local m = Mats(LESSER_HEALING)
	-- The potion: a profit of 5% of its materials.
	W.ah[POTION] = math.ceil(m * 1.05 / 0.95)
	Calc.Forget()
	Plan.Forget()
	local first = crafts(Plan.Get().route)[1]
	T.ok(first and first.spell ~= LESSER_HEALING, "a 5% profit is not taken over a recipe costing nothing ("
		.. tostring(first and ns.SpellName(first.spell)) .. ")")
	-- A profit of a fifth: it is.
	W.ah[POTION] = math.ceil(m * 1.2 / 0.95)
	Calc.Forget()
	Plan.Forget()
	first = crafts(Plan.Get().route)[1]
	T.eq(first and first.spell, LESSER_HEALING, "a 20% profit is")
end)

T.case("a value too high to believe is held at six times the materials, and said; a vendor's never", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "auction")
	local m = Mats(LESSER_HEALING)
	W.ah[POTION], W.q[POTION] = m * 20, 1000
	Calc.Forget()
	Plan.Forget()
	local steps = Steps(Plan.Get(), LESSER_HEALING)
	T.ok(#steps > 0, "the potion is made")
	for _, s in ipairs(steps) do
		T.ok(s.odd == true, "its price is marked as too high")
		T.ok(math.abs(s.sale - 6 * m) < 1, ("it counts at six times its materials (%.1f, not %.1f)"):format(s.sale, 6 * m))
	end
	-- The vendor goal: a vendor's price far over the materials is a fact.
	reset()
	at(FIRST_AID, 83, 150, 150, "vendor")
	W.sell[POTION] = math.floor(m * 10)
	Calc.Forget()
	Plan.Forget()
	steps = Steps(Plan.Get(), LESSER_HEALING)
	T.ok(#steps > 0, "vendor goal: the potion is made")
	for _, s in ipairs(steps) do
		T.ok(not s.odd, "a vendor's price isn't marked")
		T.ok(math.abs(s.cost - s.count * (m - W.sell[POTION])) < 0.01, "it counts in full")
	end
end)

T.case("an unpriced product, a stale price or a single listing counts at the vendor's price", function()
	for _, how in ipairs({ "unpriced", "stale", "single" }) do
		reset()
		at(FIRST_AID, 83, 150, 150, "auction")
		local m = Mats(LESSER_HEALING)
		W.sell[POTION] = math.floor(m * 0.5)
		if how == "unpriced" then W.ah[POTION] = false end
		if how == "stale" then W.ah[POTION], W.q[POTION], W.age[POTION] = math.floor(m * 2), 1000, 3 * 86400 end
		if how == "single" then W.ah[POTION], W.q[POTION] = math.floor(m * 2), 1 end
		Calc.Forget()
		Plan.Forget()
		local steps = Steps(Plan.Get(), LESSER_HEALING)
		T.ok(#steps > 0, how .. ": the potion is made (worth half its materials at the vendor)")
		for _, s in ipairs(steps) do
			T.ok(math.abs(s.cost - s.count * (m - W.sell[POTION])) < 0.01, how .. ": each craft at the vendor's price")
			T.eq(s.sell, 0, how .. ": none sold on the Auction House")
		end
	end
end)

T.case("Gold You Still Need: the materials to buy and the recipes to learn", function()
	reset()
	at(FIRST_AID, 83, 150, 150, "auction")
	Calc.Forget()
	Plan.Forget()
	local plan = Plan.Get()
	local want = plan.shopping.buyTotal
	for _, s in ipairs(plan.route.steps) do want = want + (s.learn or 0) end
	T.ok(type(plan.still) == "number" and math.abs(plan.still - want) < 0.01, "the buy list's total and the recipes' prices")
end)

-- ---- Only plan recipes you can get --------------------------------------------------------------
-- (A recipe item of Cooking that ForeverRecipes sells nowhere and Polestar's vendors sell for gold:
-- Grilled Squid's, 13942, Polestar: a vendor at 1g 60s.)
local GRILLED_SQUID, SQUID_RECIPE = 18240, 13942
T.case("how a recipe you don't know is learned: listed and fresh on the Auction House, or a vendor's gold", function()
	reset()
	at(COOKING, 225, 300, 300, "cost", "trainer")
	T.ok(type(Plan.ItemSource) == "function", "Plan.ItemSource is there")
	if not Plan.ItemSource then return end
	-- Every recipe item is on the Auction House at 1s and seen an hour ago: cheaper than any vendor.
	local copper, source = Plan.ItemSource(GRILLED_SQUID)
	T.eq(source, "auction", "listed and fresh: the Auction House")
	T.eq(copper, 100, "at its price")
	W.q[SQUID_RECIPE] = 0
	Calc.Forget()
	copper, source = Plan.ItemSource(GRILLED_SQUID)
	T.eq(source, "vendor", "none listed: its vendor")
	T.eq(copper, 16000, "for gold")
	W.q[SQUID_RECIPE], W.age[SQUID_RECIPE] = 5, 2 * 86400
	Calc.Forget()
	copper, source = Plan.ItemSource(GRILLED_SQUID)
	T.eq(source, "vendor", "a stale price: its vendor")
	T.eq(copper, 16000, "for gold")
	W.age[SQUID_RECIPE], W.ah[SQUID_RECIPE] = nil, false
	W.held[SQUID_RECIPE] = 1
	Calc.Forget()
	copper, source = Plan.ItemSource(GRILLED_SQUID)
	T.eq(source, "held", "in your bags: free")
	T.eq(copper, 0, "at no cost")
end)

T.case("bound on pickup, a reputation not reached, Merchant's Favor, a drop", function()
	reset()
	at(COOKING, 225, 300, 300, "cost", "trainer")
	if not Plan.ItemSource then return T.ok(false, "Plan.ItemSource is there") end
	-- A recipe item bound on pickup that the data says nothing of (not in RecipeItemBinding).
	local bop
	for spell, data in pairs(ns.Recipes) do
		local teach = data[5]
		if teach and not (ns.RecipeItemBinding and ns.RecipeItemBinding[teach]) and not ns.Where.RecipeVendor(spell)
			and not (ns.PolestarRep and ns.PolestarRep[teach]) and not ns.Trainers[spell] then
			bop = spell
			break
		end
	end
	T.ok(bop ~= nil, "(a recipe item to bind)")
	local teach = ns.Where.Teach(bop)
	T.eq(select(2, Plan.ItemSource(bop)), "auction", "not bound: the Auction House")
	W.bind[teach] = 1
	Calc.Forget()
	T.ok(select(2, Plan.ItemSource(bop)) ~= "auction", "bound on pickup: never the Auction House")
	-- A reputation's recipe: not before the standing it asks.
	local rep
	for spell, data in pairs(ns.Recipes) do
		local item = ns.Where.Teach(spell)
		if data[1] and item and ns.PolestarRep and ns.PolestarRep[item] then rep = spell break end
	end
	local item = ns.Where.Teach(rep)
	local need = ns.PolestarRep[item]
	W.standing[need[1]] = need[2] - 1
	Calc.Forget()
	T.eq(Plan.ItemSource(rep), nil, "a standing short: not learnable")
	W.standing[need[1]] = need[2]
	Calc.Forget()
	T.ok(Plan.ItemSource(rep) ~= nil, "at the standing: learnable")
	-- Merchant's Favor is no gold price: a recipe item sold only for it.
	local favor
	for spell, data in pairs(ns.Recipes) do
		local costs = data[5] and ns.RecipeVendorCosts and ns.RecipeVendorCosts[data[5]]
		if costs then
			local gold = false
			for _, text in pairs(costs) do if tostring(text):find("copper") then gold = true end end
			if not gold then favor = spell break end
		end
	end
	T.ok(favor ~= nil, "(a recipe item sold for Merchant's Favor only)")
	T.eq(ns.Where.RecipeVendor(favor), nil, "no gold vendor for it")
	-- A drop: only "find" when nothing sells it.
	local drop
	for spell, data in pairs(ns.Recipes) do
		local it = data[5]
		if it and ns.Drops[it] and #ns.Drops[it] > 0 and not ns.Where.RecipeVendor(spell) and not ns.Trainers[spell]
			and not (ns.PolestarRep and ns.PolestarRep[it]) then drop = spell break end
	end
	local dropItem = ns.Where.Teach(drop)
	W.ah[dropItem] = false
	Calc.Forget()
	T.eq(select(2, Plan.ItemSource(drop)), "find", "a drop no one sells: only if you find it")
end)

T.case("Cooking 225 to 300 with only the trainers' recipes and no recipe on the Auction House: vendors' recipes close the gap", function()
	reset()
	-- (No recipe item for sale on the Auction House.)
	for spell, data in pairs(ns.Recipes) do
		if data[1] == COOKING then
			local item = ns.Where.Teach(spell)
			if item then W.ah[item] = false end
		end
	end
	at(COOKING, 225, 300, 300, "cost", "trainer")
	local plan = Plan.Get()
	for _, s in ipairs(plan.route.steps) do
		T.ok(s.kind ~= "gap", ("no gap (one at %s)"):format(tostring(s.at)))
	end
	local vendor = false
	for _, s in ipairs(crafts(plan.route)) do
		if s.source == "vendor" then vendor = true end
		T.ok(s.source ~= "auction", "no recipe bought on the Auction House: none is for sale")
		T.ok(s.source ~= "find", "no step on a recipe that only drops")
	end
	T.ok(vendor, "a vendor's recipe is learned on the way")
end)

T.case("Tailoring 240 to 300, Alliance, no recipe on the Auction House: the Runecloth vendor's patterns", function()
	reset()
	for spell, data in pairs(ns.Recipes) do
		if data[1] == TAILORING then
			local item = ns.Where.Teach(spell)
			if item then W.ah[item] = false end
		end
	end
	at(TAILORING, 240, 300, 300, "cost", "trainer")
	local plan = Plan.Get()
	local names = {}
	for _, s in ipairs(crafts(plan.route)) do
		names[ns.SpellName(s.spell)] = true
		T.ok(s.source ~= "find" and s.source ~= "auction", "no step on a recipe you can't get")
	end
	T.ok(names["Runecloth Gloves"] or names["Runecloth Cuffs"] or names["Runecloth Cloak"],
		"a Runecloth pattern from the vendor is used")
	-- (A recipe that only drops is offered as another choice, never planned.)
	local offered = false
	for _, s in ipairs(crafts(plan.route)) do
		for _, a in ipairs(s.alts or {}) do if a.find then offered = true end end
	end
	T.ok(offered, "a dropped recipe is offered as another choice somewhere")
end)

return T.done()
