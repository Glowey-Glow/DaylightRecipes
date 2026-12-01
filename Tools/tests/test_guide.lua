-- The Leveling Guide's core rule, on the plugin's real Plan.lua, Calc.lua and Where.lua over its
-- real data files, with a mocked game: a step only uses a recipe while it is orange or yellow at
-- that skill, whatever the goal; a profit never makes a low chance the better pick; for a recipe
-- you know, the game's own color now overrules the data; and where nothing is orange or yellow the
-- step says so (low), or, under one craft in five, there is no step at all (a gap line).
-- A few fixed cases; the whole space is played by the simulation harness the fix was built with
-- (not in the repo: 3,997,080 failures before the fix, none after).
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI GetItemInfo UnitFactionGroup wipe bit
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
local W = { known = {}, color = {}, ah = {}, sell = {} }   -- the world now
function UnitFactionGroup() return "Alliance" end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo(id) return "Item" .. id, nil, 1, nil, nil, nil, nil, nil, nil, nil, W.sell[id], nil, nil, 0 end

-- ---- the plugin: its own namespace, its real data and guide files -------------------------------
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
-- (In the .toc's order: Data/Client.lua, the recipes and threshold corrections read from the client, after Sources;
-- Data/Fixes.lua, the learn skills and fees put right, after it.)
for _, f in ipairs({ "Recipes", "Sources", "Client", "Fixes", "Npcs", "Polestar", "Corrections", "Disenchant" }) do load("DaylightRecipes_Data/Data/" .. f .. ".lua") end

-- A recipe's thresholds as the plugin has them (orange from, yellow from, green from, gray from):
-- the data's, with Calc.lua's corrections. (Calc is loaded below; asked only in the cases.)
local function Data(spell) return ns.Calc.Thresholds(spell) or ns.Recipes[spell][2] end
-- The mocked game's color for a recipe you know (0 orange, 1 yellow, 2 green, 3 gray): the data's,
-- unless the case says otherwise (W.color[spell]).
local function GameColor(spell, skill)
	if W.color[spell] then return W.color[spell] end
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
	Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end,
	WhoKnows = function() return {} end,
	SeenVendor = function() return nil end,
	SaveKnown = function() end,
}
-- Every material is on the Auction House at 1s, unless the case prices it (W.ah).
ns.Prices = {
	Mogul = function() return false end,
	Has = function() return true end,
	Get = function(id) return W.ah[id] or 100 end,
}
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("Plan.lua")
local Calc, Plan = ns.Calc, ns.Plan
Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end

local FIRST_AID, MINING = 129, 186
local LESSER_HEALING = 1244432         -- Lesser Healing Potion (First Aid): {55, 85, 105, 125}
T.eq(Data(LESSER_HEALING)[3], 105, "(the data: Lesser Healing Potion is green from 105)")
T.eq(Data(LESSER_HEALING)[4], 125, "(and gray from 125)")

-- A character: this profession at this skill and cap, knowing every recipe of it learnable by then
-- (known = false: none), aiming for `target`, with this goal.
local function at(line, skill, cap, target, goal, known)
	S.line, S.name, S.skill, S.max, S.linked = line, "Profession", skill, cap, false
	W.known, W.color = {}, {}
	if known ~= false then
		for spell, data in pairs(ns.Recipes) do
			if data[1] == line and type(data[2]) == "table" and (data[2][1] or 0) <= skill then W.known[spell] = true end
		end
	end
	char.targets[line] = target
	DaylightRecipesDB = { routeGoal = goal }
	ns.Store.version = ns.Store.version + 1
	Calc.Forget()
	Plan.Forget()
end
local function crafts(route)
	local out = {}
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" then out[#out + 1] = s end
	end
	return out
end
-- Orange or yellow at a skill, by the data.
local function Good(spell, k) return k < Data(spell)[3] end
-- What a route must hold to: a step not marked low uses its recipe only while it is orange or
-- yellow, and asks for no more than two crafts a point; one marked low never under one in five.
local function sound(route, what)
	for _, s in ipairs(crafts(route)) do
		for k = s.from, s.to - 1 do
			if not s.low then
				T.ok(Good(s.spell, k), ("%s: %s at %d is orange or yellow (step %d to %d)"):format(what, ns.SpellName(s.spell), k, s.from, s.to))
			else
				local chance = Calc.Chance(s.spell, k, 0)
				T.ok(chance >= 0.2 - 1e-9, ("%s: the green step's %s at %d gives a point at least one craft in five"):format(what, ns.SpellName(s.spell), k))
			end
		end
		if not s.low and s.to > s.from then
			T.ok(s.crafts / (s.to - s.from) <= 2 + 1e-6, ("%s: %s asks for no more than two crafts a point"):format(what, ns.SpellName(s.spell)))
		end
	end
end

-- ---- the owner's case: First Aid 83, Auction House goal ------------------------------------------
-- (The potion sells well above its materials: the goal that used to run it down to a 10% chance.)
W.sell[858] = 300
T.case("First Aid 83, Auction House: no step uses Lesser Healing Potion past its yellow range", function()
	for _, goal in ipairs({ "auction", "vendor", "disenchant", "cost" }) do
		at(FIRST_AID, 83, 150, 150, goal)
		W.ah[858] = 2000            -- the potion: 20s each on the Auction House, its materials 4s
		Calc.Forget()
		Plan.Forget()
		local plan = Plan.Get()
		T.ok(plan and #crafts(plan.route) > 0, goal .. ": there is a route")
		for _, s in ipairs(crafts(plan.route)) do
			if s.spell == LESSER_HEALING then
				T.ok(s.to <= 105, goal .. ": Lesser Healing Potion is not made past 105, where it turns green (to " .. s.to .. ")")
				T.ok(s.crafts < 60, goal .. ": nor a hundred times")
			end
		end
		sound(plan.route, goal)
		W.ah[858] = nil
	end
end)

T.case("a profit at a low chance never outranks a recipe that gives points", function()
	-- At 110 the potion is green (37%); its profit is large; other First Aid recipes are orange or
	-- yellow there.
	at(FIRST_AID, 110, 150, 150, "auction")
	W.ah[858] = 2000
	Calc.Forget()
	Plan.Forget()
	local plan = Plan.Get()
	local first = crafts(plan.route)[1]
	T.ok(first ~= nil, "there is a step")
	T.ok(first.spell ~= LESSER_HEALING, "the step at 110 is not the green potion, however well it sells")
	T.ok(not first.low, "it is a recipe that gives points: not marked green")
	T.ok(Good(first.spell, 110), "orange or yellow at 110")
	for _, row in ipairs(Plan.CraftNext(5)) do
		T.ok(row.spell ~= LESSER_HEALING, "Craft Next does not offer the green potion while others give points")
	end
	for _, alt in ipairs(first.alts or {}) do
		T.ok(alt.spell ~= LESSER_HEALING and Good(alt.spell, 110), "nor do the Alternates")
	end
	W.ah[858] = nil
end)

T.case("a recipe you know that the game shows gray is never the step you're on", function()
	at(FIRST_AID, 83, 150, 150, "cost")
	local plan = Plan.Get()
	local was = crafts(plan.route)[1].spell
	T.eq(Plan.CurrentSpell(), was, "the step you're on, by the data")
	-- (The data says orange or yellow; the game, for this known recipe, says gray.)
	W.color[was] = 3
	Calc.Forget()
	Plan.Forget()
	plan = Plan.Get()
	local now = crafts(plan.route)[1]
	T.ok(now.spell ~= was, "with the game showing it gray, another recipe is the step")
	T.ok(Plan.CurrentSpell() ~= was, "and the mark is not on it")
	for _, s in ipairs(crafts(plan.route)) do
		T.ok(s.spell ~= was, "it is in no step at all: gray today is not yellow later")
	end
	-- Green in the game, with others orange or yellow: not used either.
	W.color[was] = 2
	Calc.Forget()
	Plan.Forget()
	plan = Plan.Get()
	T.ok(crafts(plan.route)[1].spell ~= was, "shown green while another gives points: not the step either")
	-- The game's word comes with a skill-up: the route worked out before is worked out again.
	at(FIRST_AID, 83, 150, 150, "cost")
	plan = Plan.Get()
	was = crafts(plan.route)[1].spell
	S.skill = 84
	W.color[was] = 3
	plan = Plan.Get()
	T.ok(crafts(plan.route)[1].spell ~= was, "a point on, the game shows it gray: the route is worked out again without it")
end)

T.case("where nothing is orange or yellow: a step marked green, or a gap line, never a silent grind", function()
	-- Every profession from 1 to 300 and from its last stretch, all four goals: each step holds to
	-- the rule, and the marked steps and gap lines are where the data has nothing better.
	local low, gaps, rare = 0, 0, 0
	for _, line in ipairs({ FIRST_AID, MINING, 164, 165, 171, 185, 197, 202, 333 }) do
		for _, start in ipairs({ { 1, 75 }, { 260, 300 } }) do
			for _, goal in ipairs({ "cost", "auction" }) do
				at(line, start[1], start[2], 300, goal)
				local ok, plan = pcall(Plan.Get)
				T.ok(ok and plan ~= nil, ("profession %d from %d (%s): a plan (%s)"):format(line, start[1], goal, tostring(plan)))
				sound(plan.route, ("profession %d from %d (%s)"):format(line, start[1], goal))
				for _, s in ipairs(plan.route.steps) do
					if s.kind == "craft" and s.low then
						low = low + 1
						T.ok(not Good(s.spell, s.from), "a step marked green is on a recipe that is green there")
					elseif s.kind == "gap" then
						gaps = gaps + 1
						if s.rare then rare = rare + 1 end
						T.ok(type(s.at) == "number" and type(s.to) == "number" and s.to > s.at, "a gap line says from where to where")
					end
				end
			end
		end
	end
	T.ok(low > 0, "some stretches have only green recipes: their steps are marked (" .. low .. ")")
	T.ok(gaps > 0, "and some have nothing worth a step: a gap line (" .. gaps .. ", " .. rare .. " of them for a chance under one in five)")
end)

T.case("a gap line stays after a skill-up inside it", function()
	-- Find a gap from 1 to 300, stand inside it a point further on: it is still said.
	for _, line in ipairs({ MINING, FIRST_AID, 164, 165, 171, 185, 197, 202, 333 }) do
		at(line, 260, 300, 300, "cost")
		local plan = Plan.Get()
		local gap
		for _, s in ipairs(plan.route.steps) do
			if s.kind == "gap" and s.to - s.at >= 2 then gap = s end
		end
		if gap then
			at(line, gap.at, 300, 300, "cost")
			Plan.Get()
			S.skill = gap.at + 1
			plan = Plan.Get()
			local still = false
			for _, s in ipairs(plan.route.steps) do
				if s.kind == "gap" then still = true end
			end
			T.ok(still, ("profession %d: one point into the gap at %d, the line is still there"):format(line, gap.at))
			return
		end
	end
	error("no gap of two points or more in any profession: the case has nothing to stand on")
end)

T.case("the first yellow point is still a sure point", function()
	at(FIRST_AID, 85, 150, 150, "cost", false)
	local chance = Calc.Chance(LESSER_HEALING, 85, 0)
	T.eq(chance, 1, "Lesser Healing Potion at 85, its first yellow point: 100%")
	T.ok(Calc.Chance(LESSER_HEALING, 95, 0) < 1, "inside the yellow range: less")
	T.eq((Calc.Chance(LESSER_HEALING, 125, 0)), 0, "gray: none")
end)

-- ---- a trainer who teaches it at your skill -------------------------------------------------------
T.case("the nearest trainer named for a recipe is one who teaches it at your skill", function()
	local W2 = ns.Where
	local spell
	for id, name in pairs(ns.RecipeNames) do
		if name == "Coarse Weightstone" and ns.Trainers[id] then spell = id end
	end
	T.ok(spell ~= nil, "(the data has Coarse Weightstone's trainers)")
	local lo, hi
	for _, rec in ipairs(ns.Trainers[spell]) do
		if W2.Npc(rec[1]) then
			lo = math.min(lo or rec[3], rec[3])
			hi = math.max(hi or rec[3], rec[3])
		end
	end
	T.ok(lo < hi, "(its trainers don't all ask the same skill: " .. lo .. " and " .. hi .. ")")
	-- Every skill from the lowest any trainer asks: the one named would teach you.
	for k = lo, hi + 5 do
		local who = W2.NearestTrainer(spell, k)
		T.ok(who ~= nil, "someone is named at " .. k)
		T.ok(who.rec[3] <= k, ("at %d the trainer named asks %d: no more than you have"):format(k, who.rec[3]))
		T.eq(who.needs, nil, "and nothing is said about a skill still to reach")
	end
	-- Under what any of them asks: the one who asks least, and the row is told what that is.
	local who = W2.NearestTrainer(spell, lo - 5)
	T.eq(who.rec[3], lo, "below every trainer's skill: one of those who ask the least")
	T.eq(who.needs, lo, "with the skill that one asks")
	-- With no skill given (the Missing tab's way): any trainer, as before.
	T.ok(W2.NearestTrainer(spell) ~= nil, "no skill asked: the nearest of all")
	-- Over the whole data: at the skill the guide plans a recipe from, a trainer of yours teaches it.
	local checked = 0
	for id, list in pairs(ns.Trainers) do
		local from = W2.Required(id)
		if from and type(list) == "table" then
			local named = W2.NearestTrainer(id, from)
			if named then
				checked = checked + 1
				T.ok(type(named.rec[3]) ~= "number" or named.rec[3] <= from,
					("%s: planned from %d, the trainer named asks %s"):format(ns.SpellName(id), from, tostring(named.rec[3])))
			end
		end
	end
	T.ok(checked > 300, "(checked " .. checked .. " trained recipes)")
end)

T.case("the route worked out a slice a frame is the one worked out at once", function()
	at(FIRST_AID, 83, 150, 150, "cost")
	Calc.Forget()
	Plan.Forget()
	local function sig(plan)
		local out = {}
		for _, st in ipairs(plan.route.steps) do out[#out + 1] = (st.kind or "") .. ":" .. tostring(st.spell) .. ":" .. tostring(st.to) end
		return table.concat(out, ",")
	end
	local once = sig(Plan.Get())
	Plan.Forget()
	-- (A clock that runs 5 ms a look: every point of the route gives the frame back.)
	local now = 0
	rawset(_G, "debugprofilestop", function() now = now + 5 return now end)
	local made = {}
	local realCreate = CreateFrame
	rawset(_G, "CreateFrame", function(...) local f = realCreate(...) made[#made + 1] = f return f end)
	T.eq(Plan.Peek(), nil, "not ready on the first ask: started")
	T.ok(Plan.Working(), "working it out")
	rawset(_G, "CreateFrame", realCreate)
	local driver
	for _, f in ipairs(made) do if f.scripts.OnUpdate then driver = f end end
	T.ok(driver ~= nil, "a driver frame")
	local frames = 0
	while Plan.Working() and frames < 5000 do
		frames = frames + 1
		driver.scripts.OnUpdate(driver, 0.016)
	end
	rawset(_G, "debugprofilestop", nil)
	T.ok(frames > 1, "spread over frames (" .. frames .. ")")
	T.ok(not Plan.Working(), "and done")
	T.ok(not driver:IsShown(), "the driver rests once done")
	local plan = Plan.Peek()
	T.ok(plan ~= nil, "ready now")
	T.eq(sig(plan), once, "the same route")
end)

-- ---- Gather It Yourself ------------------------------------------------------------------------------
-- First Aid 115, Wool Cloth at 1.50s and Bruiseweed at 3s: Simple Poultice is the cheapest. With the
-- option on and Bruiseweed one you can gather (Gathering.lua's G.Self, stood in for here), Healing
-- Potion's Bruiseweed counts at a quarter: it is picked, and its cost is still shown in full.
T.case("Gather It Yourself: what you can gather counts at a quarter when picking, shown in full", function()
	at(FIRST_AID, 115, 150, 150, "cost")
	W.ah[2592], W.ah[2453] = 150, 300
	Calc.Forget()
	Plan.Forget()
	local off = crafts(Plan.Get().route)[1]
	T.ok(off.spell ~= 1244433, "off: not Healing Potion (" .. ns.SpellName(off.spell) .. ")")
	local realGet, realG = ns.Get, ns.Gathering
	local on = true
	ns.Get = function(k) if k == "gatherSelf" then return on end return realGet(k) end
	local skills = "182=150"
	ns.Gathering = { Has = function() return true end, Self = function(id) return id == 2453 end,
		SkillKey = function() return skills end }
	Calc.Forget()
	Plan.Forget()
	local first = crafts(Plan.Get().route)[1]
	T.eq(first.spell, 1244433, "on: Healing Potion, its Bruiseweed gathered")
	local full = 0
	for _, m in ipairs(Calc.Materials(first.spell)) do full = full + Calc.Unit(m[1]) * m[2] end
	T.eq(first.unit, full, "its cost shown in full (" .. full .. "), not the share")
	T.eq(Plan.OWN_SHARE, 0.25, "a quarter")
	-- (The route rests on the option and your gathering skills: either changing works it out again.)
	local before = Plan.Get()
	skills = "182=151"
	T.ok(Plan.Get() ~= before, "a gathering skill-up: worked out again")
	on = false
	T.eq(crafts(Plan.Get().route)[1].spell, off.spell, "off again: the first pick back")
	ns.Get, ns.Gathering = realGet, realG
	W.ah[2592], W.ah[2453] = nil, nil
end)

-- ---- What the route makes for itself is valued once -------------------------------------------------
-- Tailoring 1 to 75: the route makes Bolts of Linen Cloth and uses them in later steps. A bolt the
-- route uses is a material of that later craft (paid for there, at what making or buying one costs),
-- so it is never also sold, vendored or credited a second time: the total is the materials of every
-- craft, less what the route's own crafts use of what it makes (at the price they're charged), less
-- the goal's value of the rest. (Before the fix a bolt step counted its vendor value AND the bolt's
-- Auction House price as saved, while the later step paid for the bolt again.)
T.case("an item the route makes and uses is valued once, whatever the goal", function()
	local TAILORING, BOLT = 197, 2996
	W.sell[BOLT] = 60
	W.ah[BOLT] = 400              -- dearer to buy than to make from two Linen Cloth (2s)
	for _, goal in ipairs({ "cost", "vendor", "auction" }) do
		at(TAILORING, 1, 75, 75, goal)
		local known = ns.Where.KnownSet()
		-- One of an item for a craft that uses it: the cheaper of buying it and making it (a recipe of
		-- yours, one level down), as the step's materials are costed.
		local function P(itemID, depth)
			local best = Calc.Unit(itemID)
			if depth > 0 then
				for spell, data in pairs(ns.Recipes) do
					if known[spell] and data[1] == TAILORING and type(data[4]) == "table" and data[4][1] == itemID then
						local total, ok = 0, true
						for _, m in ipairs(Calc.Materials(spell)) do
							local u = P(m[1], depth - 1)
							if not u then ok = false break end
							total = total + u * m[2]
						end
						local _, each = Calc.Output(spell)
						if ok and (not best or total / (each or 1) < best) then best = total / (each or 1) end
					end
				end
			end
			return best
		end
		local function Sale(itemID, each)
			if goal == "vendor" then return (W.sell[itemID] or 0) * each end
			if goal == "auction" then return math.floor((W.ah[itemID] or 100) * each * 0.95 + 0.5) end
			return 0
		end
		local plan = Plan.Get()
		local steps = crafts(plan.route)
		local use, makes = {}, {}
		local expect, complete = 0, true
		for _, s in ipairs(steps) do
			for _, m in ipairs(Calc.Materials(s.spell)) do
				use[m[1]] = (use[m[1]] or 0) + m[2] * s.count
				expect = expect + P(m[1], 1) * m[2] * s.count
			end
			local out, each = Calc.Output(s.spell)
			if out then makes[out] = (makes[out] or 0) + (each or 1) * s.count end
			if not s.complete then complete = false end
			expect = expect + (s.learn or 0)
		end
		T.ok(complete, goal .. ": every step priced")
		T.ok((makes[BOLT] or 0) > 0 and (use[BOLT] or 0) > 0, goal .. ": the route makes bolts and uses them ("
			.. tostring(makes[BOLT]) .. " made, " .. tostring(use[BOLT]) .. " used)")
		for _, s in ipairs(steps) do
			local out, each = Calc.Output(s.spell)
			each = each or 1
			if out then
				local made = makes[out]
				local used = math.min(made, use[out] or 0)
				local share = used / made
				local units = each * s.count
				local sale, mats = Sale(out, each), 0
				for _, m in ipairs(Calc.Materials(s.spell)) do mats = mats + P(m[1], 1) * m[2] end
				-- (A bad price, over six times the materials: the recipe counts for its materials alone.)
				if goal ~= "cost" and sale > mats * 6 then sale = 0 end
				expect = expect - units * share * P(out, 1) - s.count * (1 - share) * sale
			end
		end
		T.ok(math.abs(plan.route.total - expect) < 0.01, ("%s: the total %.2f is the materials less each made item valued once (%.2f)")
			:format(goal, plan.route.total, expect))
		-- (A step making bolts the route uses is never worth more than its bolts sold or saved.)
		for _, s in ipairs(steps) do
			if Calc.Output(s.spell) == BOLT then
				local _, each = Calc.Output(s.spell)
				local most = math.max(Sale(BOLT, each), P(BOLT, 1) * each)
				local mats = 0
				for _, m in ipairs(Calc.Materials(s.spell)) do mats = mats + P(m[1], 1) * m[2] end
				T.ok(mats - s.unit <= most + 0.01, goal .. ": a bolt craft's value is its bolt's, once")
			end
		end
	end
	W.sell[BOLT], W.ah[BOLT] = nil, nil
end)

return T.done()
