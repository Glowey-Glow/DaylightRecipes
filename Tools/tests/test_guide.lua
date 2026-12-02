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
local W = { known = {}, color = {}, ah = {}, sell = {}, age = {} }   -- the world now (age: how long ago a price was seen)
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
	-- (Seen an hour ago, unless the case says otherwise.)
	Age = function(id) return W.age[id] or 3600 end,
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

-- ---- trainers that disagree by 25: one value, the lower (Data/Fixes.lua) ---------------------------
-- (In game, 2026-12-02: at Blacksmithing 86, next to Therum Deepforge in Stormwind, the guide sent the
-- owner to Duskwood for Rough Bronze Leggings: the data had Therum at 105, Clarise Gnarltree at
-- 80, and Therum teaches it at 86.)
T.case("trainers that disagree by 25 all teach at the lower skill", function()
	local W2 = ns.Where
	local LEGGINGS = 2668
	local asks = {}
	for _, rec in ipairs(ns.Trainers[LEGGINGS]) do asks[rec[3]] = true end
	T.ok(asks[80] and not asks[105], "Rough Bronze Leggings: every trainer at 80, none at 105")
	local therum
	for _, rec in ipairs(ns.Trainers[LEGGINGS]) do if rec[1] == 5511 then therum = rec end end
	T.ok(therum and therum[3] <= 86, "Therum Deepforge (Stormwind) teaches it at 86")
	-- Every recipe whose trainers asked N and N + 25 now asks N everywhere.
	for _, id in ipairs({ 2668, 2672, 3117, 8768 }) do
		local seen = {}
		for _, rec in ipairs(ns.Trainers[id]) do seen[rec[3]] = true end
		local n = 0
		for _ in pairs(seen) do n = n + 1 end
		T.eq(n, 1, ns.SpellName(id) .. ": one skill at every trainer")
	end
	T.ok(W2.NearestTrainer(LEGGINGS, 86) ~= nil, "at 86 a trainer is named")
end)

-- ---- a trainer who teaches it at your skill -------------------------------------------------------
T.case("the nearest trainer named for a recipe is one who teaches it at your skill", function()
	local W2 = ns.Where
	-- (A recipe whose trainers of your faction still ask different skills: since Data/Fixes.lua's
	-- "split -25, the lower" rule, Coarse Weightstone's 40 / 65 is one value; a split of another size
	-- stays. The first such recipe in id order.)
	local spell
	local ids = {}
	for id in pairs(ns.Trainers) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local seen, n = {}, 0
		for _, rec in ipairs(ns.Trainers[id]) do
			if type(rec) == "table" and W2.Npc(rec[1]) and type(rec[3]) == "number" and not seen[rec[3]] then seen[rec[3]], n = true, n + 1 end
		end
		if n > 1 and not spell then spell = id end
	end
	T.ok(spell ~= nil, "(the data has a recipe whose trainers ask different skills)")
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
			-- (The Auction House goal: nothing here says how many are listed, so nothing says anyone
			-- buys them there: each craft counts at its vendor value, as the market-takes rule has it.)
			if goal == "auction" then return (W.sell[itemID] or 0) * each end
			return 0
		end
		local plan = Plan.Get()
		local steps = crafts(plan.route)
		-- (In the route's order: a step uses what the steps before it made, never what a later one
		-- makes. usedOf[step]: how many of what it made later steps use.)
		local stock, usedOf, makes, useBolt = {}, {}, {}, 0
		local expect, complete = 0, true
		for _, s in ipairs(steps) do
			for _, m in ipairs(Calc.Materials(s.spell)) do
				local need = m[2] * s.count
				expect = expect + P(m[1], 1) * need
				for _, lot in ipairs(stock[m[1]] or {}) do
					local take = math.min(lot.left, need)
					lot.left, need = lot.left - take, need - take
					usedOf[lot.step] = (usedOf[lot.step] or 0) + take
					if m[1] == BOLT then useBolt = useBolt + take end
				end
			end
			local out, each = Calc.Output(s.spell)
			if out then
				makes[out] = (makes[out] or 0) + (each or 1) * s.count
				stock[out] = stock[out] or {}
				table.insert(stock[out], { step = s, left = math.floor((each or 1) * s.count) })
			end
			if not s.complete then complete = false end
			expect = expect + (s.learn or 0)
		end
		T.ok(complete, goal .. ": every step priced")
		T.ok((makes[BOLT] or 0) > 0 and useBolt > 0, goal .. ": the route makes bolts and uses them ("
			.. tostring(makes[BOLT]) .. " made, " .. tostring(useBolt) .. " used)")
		for _, s in ipairs(steps) do
			local out, each = Calc.Output(s.spell)
			each = each or 1
			if out then
				local made = each * s.count
				local share = math.min(1, (usedOf[s] or 0) / made)
				local units = each * s.count
				local sale, mats = Sale(out, each), 0
				for _, m in ipairs(Calc.Materials(s.spell)) do mats = mats + P(m[1], 1) * m[2] end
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

-- ---- Prices Outdated: the stale prices under the route (Plan.RouteStale) -----------------------------
-- Tailoring 75 to 110, cheapest: Woolen Cape steps (a Bolt of Woolen Cloth and Fine Thread each), then
-- Bolt of Silk Cloth. A price seen over a day ago (Calc.STALE) under a step marks that step and the
-- route with its age; one an hour old, or one the route doesn't pay (the bolt it makes, not buys),
-- marks nothing.
T.case("a stale price under the route marks the step it is under, with its age", function()
	local TAILORING, WBOLT, WOOL, THREAD, SILK = 197, 2997, 2592, 2321, 4306
	local DAY = 24 * 3600
	-- (Tailoring opened at this skill: its known recipes read again, as the game's opening does.)
	local function open(goal)
		at(TAILORING, 75, 150, 110, goal)
		ns.Where.ForgetKnown()
		Plan.Forget()
	end
	local function step(route, mat)
		for _, s in ipairs(route.steps) do
			if s.kind == "craft" then
				for _, m in ipairs(Calc.Materials(s.spell)) do if m[1] == mat then return s end end
			end
		end
	end
	open("cost")
	local route = Plan.Get().route
	local cape, silk = step(route, WBOLT), step(route, SILK)
	T.ok(cape ~= nil and silk ~= nil, "(the route: Woolen Cape steps, then Bolt of Silk Cloth)")
	if not (cape and silk) then return end
	local old, by = Plan.RouteStale(route)
	T.eq(old, nil, "every price an hour old: nothing stale")
	T.eq(next(by), nil, "no step marked")
	-- the bolt the capes use, bought on the Auction House, seen two days ago
	W.age[WBOLT] = 2 * DAY
	old, by = Plan.RouteStale(route)
	T.eq(old, 2 * DAY, "the route: stale, two days")
	T.eq(by[cape], 2 * DAY, "the cape step rests on it")
	T.eq(by[silk], nil, "the silk step doesn't")
	-- exactly a day: not yet (Calc.STALE is "over a day")
	W.age[WBOLT] = DAY
	T.eq((Plan.RouteStale(route)), nil, "a day to the second: not stale yet")
	-- what a step's materials rest on is the price the route charges for them (bought, or made from
	-- what is bought: MatUnit), on Woolen Cape (a Bolt of Woolen Cloth and Fine Thread)
	local CAPE = cape.spell
	W.age[WBOLT], W.age[WOOL] = 5 * DAY, 3 * DAY
	open("cost")
	T.eq(Plan.StaleAge(CAPE, 0, false), 5 * DAY, "a bolt bought (1s, under making it from 3 wool): its own price")
	W.ah[WBOLT] = 1000
	open("cost")
	T.eq(Plan.StaleAge(CAPE, 0, false), 3 * DAY, "a bolt made (10s to buy): the wool's price, not the bolt's")
	W.age[WOOL] = nil
	T.eq(Plan.StaleAge(CAPE, 0, false), nil, "the wool fresh: nothing, however old the bolt's unpaid price")
	W.age[WBOLT], W.ah[WBOLT] = nil, nil
	-- the Auction House goal: what a step makes is sold there, so its price counts too
	open("auction")
	route = Plan.Get().route
	silk = step(route, SILK)
	T.ok(silk ~= nil and (silk.sale or 0) > 0, "(the silk bolts are sold for the goal)")
	if not silk then return end
	W.age[Calc.Output(silk.spell)] = 4 * DAY
	old, by = Plan.RouteStale(route)
	T.eq(by[silk], 4 * DAY, "Auction House goal: the stale price of what it sells")
	T.eq(old, 4 * DAY, "and the route says so")
	open("cost")
	route = Plan.Get().route
	silk = step(route, SILK)
	old, by = Plan.RouteStale(route)
	T.eq(by[silk], nil, "cheapest goal: nothing is sold, so that price is not under it")
	T.eq(old, nil, "nor under the route")
	W.age[Calc.Output(silk.spell)] = nil
	-- Craft Next's own figure (Calc.Cost: each material at Calc.Unit)
	-- (Fine Thread is a vendor's: never an Auction House price, however old one seen there is.)
	W.age[THREAD] = 9 * DAY
	T.eq(Plan.CostStale(CAPE), nil, "Craft Next: a vendor's thread is never stale")
	W.age[WBOLT] = 2 * DAY
	T.eq(Plan.CostStale(CAPE), 2 * DAY, "Craft Next: the bolt's stale price")
	W.age[WBOLT], W.age[THREAD] = nil, nil
	T.eq(Plan.CostStale(CAPE), nil, "and none once it is fresh")
	ns.Where.ForgetKnown()
end)

-- ---- Made, not bought: prep steps (Ledger) ------------------------------------------------------------
-- The route prices a material at the cheaper of buying it and making it from what is bought (MatUnit).
-- Where it is made, the route says so: a "prep" step right before the step that needs it, making what
-- the steps before it haven't (no skill points counted on), and the shopping list buys what that is
-- made from. (Before: the route was priced on making the bolts, the list bought them at their price.)
local TAILORING, WBOLT, WOOL = 197, 2997, 2592
local function open(line, skill, target, goal, known)
	at(line, skill, 300, target, goal, known)
	ns.Where.ForgetKnown()
	Plan.Forget()
end
local function row(plan, item)
	for _, r in ipairs(plan.shopping.rows) do if r.itemID == item then return r end end
end
local function needOf(s, item)
	for _, m in ipairs(Calc.Materials(s.spell)) do if m[1] == item then return m[2] * s.count end end
	return 0
end

T.case("a bolt cheaper to make than to buy: made in a prep step, its cloth on the list", function()
	W.ah[WBOLT] = 1000            -- 10s to buy; three Wool Cloth at 1s make one
	open(TAILORING, 75, 110, "cost")
	local plan = Plan.Get()
	local steps = plan.route.steps
	local prep, at_
	for i, s in ipairs(steps) do if s.kind == "prep" and s.item == WBOLT then prep, at_ = s, i break end end
	T.ok(prep ~= nil, "a prep step makes Bolts of Woolen Cloth")
	if not prep then W.ah[WBOLT] = nil return end
	T.eq(Calc.Output(prep.spell), WBOLT, "with the recipe that makes them")
	T.eq(steps[at_ + 1], prep.forStep, "right before the step that needs them")
	-- as many as that step needs past what earlier steps made: no fewer, and not a craft more
	local before = 0
	for i = 1, at_ - 1 do
		local s = steps[i]
		if (s.kind == "craft" or s.kind == "tool") and Calc.Output(s.spell) == WBOLT then
			local _, each = Calc.Output(s.spell)
			before = before + math.floor((each or 1) * s.count)
		end
	end
	local short = needOf(prep.forStep, WBOLT) - before
	T.ok(prep.count * prep.each >= short, ("enough: %d made for %d short"):format(prep.count * prep.each, short))
	T.ok((prep.count - 1) * prep.each < short, "and not a craft more")
	T.eq(prep.cost, 0, "its cost is in the step it's for")
	T.eq(prep.of, needOf(prep.forStep, WBOLT), "of: all the step it's for needs (Craft x of n for Step n)")
	-- an earlier step's bolts used by it: noted on that step, how many of how many
	if before > 0 then
		local maker
		for i = 1, at_ - 1 do
			if steps[i].kind == "craft" and Calc.Output(steps[i].spell) == WBOLT then maker = steps[i] end
		end
		local f = maker and maker.feeds and maker.feeds[1]
		T.ok(f and f.step == prep.forStep and f.n == before and f.of == needOf(prep.forStep, WBOLT),
			("the bolt step feeds it: %s of %s"):format(tostring(f and f.n), tostring(f and f.of)))
	end
	T.eq(row(plan, WBOLT), nil, "no bolt on the shopping list")
	-- the list's Wool Cloth: every woolen bolt the route makes, prep steps' too
	local boltCrafts = 0
	for _, s in ipairs(steps) do
		if (s.kind == "craft" or s.kind == "prep") and Calc.Output(s.spell) == WBOLT then boltCrafts = boltCrafts + s.count end
	end
	local wool = row(plan, WOOL)
	T.eq(wool and wool.need, 3 * boltCrafts, "Wool Cloth for every woolen bolt made, " .. boltCrafts .. " crafts")
	-- what the list costs is what the route says, but for what the prep steps make over (one craft's
	-- worth at most, each) and what is learned
	local over, learn = 0, 0
	for _, s in ipairs(steps) do
		if s.kind == "prep" then over = over + s.unit end
		learn = learn + (s.learn or 0)
	end
	T.ok(plan.shopping.buyTotal + learn >= plan.route.total - 0.01 and plan.shopping.buyTotal + learn <= plan.route.total + over + 0.01,
		("the list (%d) and the route (%d) agree"):format(plan.shopping.buyTotal + learn, plan.route.total))
	T.eq(plan.route.crafts >= prep.count, true, "the prep crafts count in the crafts to go")
	-- what you hold counts first: the prep step makes only the rest, and is gone once you have them all
	local count = ns.Store.Count
	local function holding(n)
		ns.Store.Count = function(id)
			return { mine = id == WBOLT and n or 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 }
		end
		ns.Store.version = ns.Store.version + 1
		Plan.Forget()
		local p2 = Plan.Get()
		for _, st in ipairs(p2.route.steps) do if st.kind == "prep" and st.item == WBOLT then return st, p2 end end
		return nil, p2
	end
	local less = holding(10)
	T.ok(less ~= nil and less.count * less.each >= short - 10 and (less.count - 1) * less.each < short - 10,
		("holding 10: the prep step makes the rest (%s)"):format(tostring(less and less.count)))
	local none, p3 = holding(short)
	T.eq(none, nil, "holding them all: no prep step")
	-- (On the list as what the route takes of what you hold: none to buy.)
	local held = row(p3, WBOLT)
	T.ok(held == nil or (held.buy == 0 and held.need == short), "and none bought")
	ns.Store.Count = count
	ns.Store.version = ns.Store.version + 1
	-- cheaper to buy (1s): no prep step, the bolts on the list
	W.ah[WBOLT] = nil
	open(TAILORING, 75, 110, "cost")
	plan = Plan.Get()
	local any = false
	for _, s in ipairs(plan.route.steps) do if s.kind == "prep" and s.item == WBOLT then any = true end end
	T.ok(not any, "cheaper to buy: no prep step")
	T.ok(row(plan, WBOLT) ~= nil, "and the bolts on the list")
	ns.Where.ForgetKnown()
end)

T.case("every profession: nothing on the list is cheaper made from what it is made of", function()
	-- Every crafted item dear on the Auction House (5x its parts at 1s): wherever a recipe you know
	-- (not one left out of routes: a cooldown, a transmute) makes one from bought materials for less,
	-- the list must not buy it.
	local outs, lines = {}, {}
	for spell, d in pairs(ns.Recipes) do
		if type(d[2]) == "table" then lines[d[1]] = true end
		if type(d[4]) == "table" and d[4][1] then outs[d[4][1]] = outs[d[4][1]] or {}; table.insert(outs[d[4][1]], spell) end
	end
	local was = {}
	for item, makers in pairs(outs) do
		local mats = 0
		for _, m in ipairs(Calc.Materials(makers[1])) do mats = mats + m[2] end
		local _, each = Calc.Output(makers[1])
		was[item] = W.ah[item]
		W.ah[item] = math.max(200, math.floor(500 * mats / math.max(1, each or 1)))
	end
	local order = {}
	for l in pairs(lines) do order[#order + 1] = l end
	table.sort(order)
	local routes, bad, preps, cooldownPrep, short = 0, 0, 0, 0, 0
	-- (Three times: with crafted items dear; then at the world's 1s, where buying them is cheaper;
	-- then so, for a character who knows no recipe yet and learns each on the way, whose route
	-- will need something before a later step of its own makes it.)
	for pass = 1, 3 do
	if pass == 2 then for item in pairs(outs) do W.ah[item] = was[item] end end
	local knowsNone = nil
	if pass == 3 then knowsNone = false end
	for _, line in ipairs(order) do
		for _, skill in ipairs({ 1, 50, 100, 150, 200, 250 }) do
			open(line, skill, math.min(300, skill + 75), "cost", knowsNone)
			local plan = Plan.Get()
			routes = routes + 1
			local known = ns.Where.KnownSet()
			for _, s in ipairs(plan.route.steps) do
				if s.kind == "prep" then
					preps = preps + 1
					if Plan.Excluded(s.spell) then cooldownPrep = cooldownPrep + 1 end
				end
			end
			-- Played in order with what the list buys: no step ever short (a step uses what the steps
			-- before it made, never what a later one makes).
			local stock = {}
			for _, r in ipairs(plan.shopping.rows) do stock[r.itemID] = r.need end
			for _, s in ipairs(plan.route.steps) do
				if s.kind == "craft" or s.kind == "tool" or s.kind == "prep" then
					for _, m in ipairs(Calc.Materials(s.spell)) do
						local need = m[2] * s.count
						if (stock[m[1]] or 0) < need then
							short = short + 1
							T.ok(false, ("line %d, %d to %d: %s needs %d of item %d, has %d by then"):format(line, skill, plan.target,
								ns.SpellName(s.spell), need, m[1], stock[m[1]] or 0))
						end
						stock[m[1]] = (stock[m[1]] or 0) - need
					end
					local out, each = Calc.Output(s.spell)
					if out then stock[out] = (stock[out] or 0) + math.floor((each or 1) * s.count) end
				end
			end
			for _, r in ipairs(plan.shopping.rows) do
				if r.buy > 0 and r.unit then
					for _, spell in ipairs(outs[r.itemID] or {}) do
						if known[spell] and ns.Recipes[spell][1] == line and not Plan.Excluded(spell) then
							local t, ok = 0, true
							for _, m in ipairs(Calc.Materials(spell)) do
								local u = Calc.Unit(m[1])
								if not u then ok = false break end
								t = t + u * m[2]
							end
							local _, each = Calc.Output(spell)
							if ok and t / math.max(1, each or 1) < r.unit then
								bad = bad + 1
								T.ok(false, ("line %d, %d to %d: buys %d of item %d at %d, made for %.0f"):format(line, skill,
									plan.target, r.buy, r.itemID, r.unit, t / math.max(1, each or 1)))
							end
						end
					end
				end
			end
		end
	end
	end
	T.ok(routes >= 150, ("(%d routes, %d prep steps)"):format(routes, preps))
	T.ok(preps > 0, "prep steps were made")
	T.eq(bad, 0, "no list buys what is cheaper made")
	T.eq(short, 0, "played in order, no step runs short of what the list buys and earlier steps make")
	T.eq(cooldownPrep, 0, "no prep step uses a recipe left out of routes (Mooncloth, transmutes)")
	for item in pairs(outs) do W.ah[item] = was[item] end
	ns.Where.ForgetKnown()
end)

-- ---- A vendor's map marker: which vendor sells a material, and where they stand -----------------------
-- Calc.Vendor names the data's NPC of the vendor it picked, so the guide's checklist can set a
-- waypoint to them (Pages: "Map Marker"). On the real data: Fine Thread, a trade supplies vendor's.
T.case("the vendor Calc.Vendor picks: its NPC in the data, with a place on the map", function()
	at(197, 75, 150, 110, "cost")
	local price, who, npc = Calc.Vendor(2321)
	T.ok(type(price) == "number" and price > 0, "Fine Thread: a vendor's price")
	T.ok(type(npc) == "number", "and the vendor's NPC (" .. tostring(npc) .. ")")
	local name, place = ns.Where.Npc(npc)
	T.eq(name, who, "the same vendor by name: " .. tostring(who))
	T.ok(place and place.mapID and type(place.x) == "number", "standing somewhere on the map: a waypoint can go there")
end)

return T.done()
