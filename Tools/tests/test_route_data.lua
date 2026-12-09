-- The route's data (RouteData.lua, RouteSourcing.lua) from Recipes' own tables: the allowed-recipe
-- rule, limited vendor patterns (with "or" recipes, out for the day once the vendor shows none
-- left), and the sources it must never read (ns.TrainerFixes, Professionally Lost's guides).
-- luacheck: read globals T ADDON_ROOT EVENTS
-- luacheck: globals UnitGUID GAME
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local function Source(file)
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

T.case("never read: ns.TrainerFixes, Professionally Lost's guides", function()
	for _, file in ipairs(RW.FILES) do
		if file:match("^Route") then
			local src = Source(file):gsub("%-%-[^\n]*", "")
			T.ok(not src:find("TrainerFixes", 1, true), file .. ": no ns.TrainerFixes")
			T.ok(not src:find("Guides", 1, true), file .. ": no PL guides")
			T.ok(not src:find("ProfessionallyLost", 1, true), file .. ": nothing of Professionally Lost's at run time")
			T.ok(not src:find("ItemTree", 1, true), file .. ": no ItemTree")
		end
	end
	-- And at run time: a TrainerFixes table that fails when read.
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.ns.TrainerFixes = setmetatable({}, { __index = function() error("ns.TrainerFixes read") end })
	w.PriceAll(10)
	T.ok(w.Route.Solve(197), "a Tailoring route, ns.TrainerFixes untouched")
end)

T.case("a recipe's learn skill: a trainer's ask, else the row's orange (never its category field)", function()
	-- (A row's 6th field is the TradeSkillCategoryID: Data/Client.lua rows hold 0, Data/Recipes.lua the
	-- category's number. Read as the skill, a Client.lua recipe was learned "at 0".)
	-- (RD.Build's own word, before RD.Refresh lays Calc's thresholds over it.)
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local guide = w.RD.Build(197)
	local checked, bad = 0, 0
	for spell, r in pairs(guide.recipes) do
		local row = w.ns.Recipes[spell]
		if not (r.npcs and #r.npcs > 0) and type(row) == "table" and type(row[2]) == "table" and row[6] ~= row[2][1] then
			checked = checked + 1
			if r.learn ~= row[2][1] then bad = bad + 1 end
		end
	end
	T.ok(checked > 0, "(recipes with no trainer whose category field differs from the orange)")
	T.eq(bad, 0, "each learned at its row's orange")
end)

T.case("the allowed-recipe rule", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local guide = w.RD.Refresh(w.RD.Build(197))
	local kinds = {}
	for spell, r in pairs(guide.recipes) do
		local ok, why = w.RD.Allowed(guide, spell, { learned = {}, skill = 1 })
		kinds[why] = (kinds[why] or 0) + 1
		if r.src == "trainer" or r.src == "auto" then T.ok(ok, "trainer recipe " .. spell)
		elseif r.src == "vendor" and not r.faction then T.ok(ok, "vendor pattern " .. spell)
		elseif r.faction and not r.knownOnly then
			T.ok(not ok and why == "gated", "reputation pattern " .. spell .. " out, standing not met: " .. tostring(why))
		elseif not r.knownOnly then T.ok(not ok and why == "drop", "drop/quest pattern " .. spell .. " out: " .. tostring(why)) end
	end
	T.ok((kinds.trainer or 0) > 20 and (kinds.drop or 0) > 0, "trainer and drop recipes both there")
	-- A drop pattern: in once learned, or once the pattern is held.
	local drop
	for spell, r in pairs(guide.recipes) do
		if r.pattern and select(2, w.RD.Allowed(guide, spell, { learned = {} })) == "drop" and (not drop or spell < drop) then drop = spell end
	end
	local r = guide.recipes[drop]
	T.ok(w.RD.Allowed(guide, drop, { learned = { [drop] = true } }), "learned: in")
	T.ok(w.RD.Allowed(guide, drop, { learned = {}, held = { [r.pattern] = 1 } }), "pattern in the bags: in")
	-- Gray is out, learned or not.
	T.eq(select(2, w.RD.Allowed(guide, drop, { learned = { [drop] = true }, skill = r.grey })), "grey", "gray: out")
	-- Forever hasn't shown its product: out.
	if r.makes then
		w.hidden[r.makes] = true
		w.RS.ForgetItems()
		w.RS.ItemState(r.makes)
		GAME.now = GAME.now + w.RS.ANSWER_WAIT + 1
		w.RS.ForgetItems()
		local ok, why = w.RD.Allowed(guide, drop, { learned = {}, held = { [r.pattern] = 1 },
			state = function() return "undiscovered" end })
		T.ok(not ok and why == "undiscovered", "undiscovered: out")
	end
	-- The same answer through the interface's (spell, ctx) form.
	T.eq(w.RD.Allowed(drop, { learned = {} }), false, "RouteData.Allowed(spell, ctx)")
end)

-- A reputation pattern (the client's ItemSparse MinFactionID / MinReputation, PolestarRep): out
-- until the character's standing with the faction reaches it, then bought from its vendor; shown on
-- the learn row as "Needs <faction> <standing>".
T.case("reputation patterns: gated by the standing, a candidate once it is reached", function()
	local w = RW.World{ line = 197, skill = 1, max = 300, side = "H" }
	local guide = w.RD.Refresh(w.RD.Build(197))
	local spell, r
	for id, x in pairs(guide.recipes) do
		if x.faction == 576 and x.npcs and #x.npcs > 0 and (not spell or id < spell) then spell, r = id, x end
	end
	T.ok(spell ~= nil, "a Timbermaw Hold Tailoring pattern with a vendor")
	T.ok(r and r.src == "reputation", "its source: reputation")
	local met = { [4] = false, [5] = false, [6] = false, [7] = false, [8] = false }
	for standing in pairs(met) do
		local ok, why = w.RD.Allowed(guide, spell, { learned = {}, standing = function(f) return f == 576 and standing or 4 end })
		met[standing] = ok
		if standing < r.standing then
			T.ok(not ok and why == "gated", ("standing %d < %d: gated (%s)"):format(standing, r.standing, tostring(why)))
		else
			T.ok(ok and why == "reputation", ("standing %d >= %d: in (%s)"):format(standing, r.standing, tostring(why)))
		end
	end
	T.ok(not met[4], "Neutral: out")
	-- Meilosh sells it, and teaches nothing.
	local meilosh = false
	for _, npc in ipairs(r.npcs) do if npc == 11557 then meilosh = true end end
	T.ok(meilosh, "Meilosh sells it")
	for _, x in pairs(guide.recipes) do
		if x.src == "trainer" then
			for _, npc in ipairs(x.npcs or {}) do T.ok(npc ~= 11557, "Meilosh trains nothing") end
		end
	end
	-- Its price: copper (the vendor's), less the Honored 10% at Honored.
	T.ok(type(r.price) == "number" and r.price > 0, "a price for it: " .. tostring(r.price))
end)

T.case("limited patterns: flagged with 'or' recipes, out for the day once sold out", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local guide = w.RD.Build(197)
	local spell, pattern, npc
	for id, r in pairs(guide.recipes) do
		if r.limited and r.pattern and (not spell or id < spell) then spell, pattern = id, r.pattern end
	end
	T.ok(spell, "a Tailoring pattern sold in limited stock")
	local lim, by = w.RD.Limited(spell)
	T.ok(lim, "RouteData.Limited says so")
	npc = next(by)
	T.eq(by[npc], w.ns.VendorLimited[pattern][npc], "the most it holds")
	T.eq(select(2, w.RD.Allowed(guide, spell, { learned = {} })), "limited", "allowed, as limited")
	-- The vendor opens with none left.
	UnitGUID = function() return ("Creature-0-1-2-3-%d-0000"):format(npc) end
	GAME.merchant = true
	GAME.shelf = { { id = pattern, price = 100, left = 0 } }
	T.ok(w.RS.ReadMerchant(), "the merchant read once")
	T.eq(w.RS.Stock(pattern, npc), 0, "none left")
	T.ok(w.RS.SoldOut(197)[spell], "sold out today")
	local ok, why = w.RD.Allowed(guide, spell, { learned = {}, soldOut = w.RS.SoldOut(197) })
	T.ok(not ok and why == "soldout", "out while sold out")
	-- The next game day it is back.
	GAME.clock = GAME.clock + 86400
	T.eq(w.RS.SoldOut(197)[spell], nil, "the next day: back")
	GAME.clock = GAME.clock - 86400
	GAME.merchant, GAME.shelf = false, {}
	UnitGUID = function() return nil end
	-- A route step on a limited pattern carries "or" recipes.
	w.PriceAll(10)
	for id, r in pairs(guide.recipes) do
		if id ~= spell and not r.limited then for _, m in ipairs(r.reagents) do w.price[m[1]] = 100000 end end
	end
	w.char.route = nil
	local plan = w.Route.Solve(197)
	local found
	for _, st in ipairs(plan.steps) do if st.limited then found = st end end
	T.ok(found, "the route takes a limited pattern when the rest is dear")
	T.ok(found and type(found.ors) == "table", "a limited step lists its 'or' recipes")
	for _, id in ipairs(found and found.ors or {}) do T.ok(not guide.recipes[id].limited, "an 'or' is not limited") end
end)

T.case("Gather It Yourself is off by default; on, counts only", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.settings.routeGather = nil
	w.PriceAll(10)
	local plan = w.Route.Solve(197)
	T.eq(plan.mode, "buy", "off by default: buy")
	for _, st in ipairs(plan.steps) do
		T.ok(not (st.all and next(st.all.gather)), "buy mode: nothing to gather")
	end
	w.settings.routeGather = true
	w.Route.Forget("settings")
	plan = w.Route.Solve(197)
	T.eq(plan.mode, "gather", "on: gather")
	for _, st in ipairs(plan.steps) do
		for item, n in pairs(st.all and st.all.gather or {}) do
			T.ok(n == math.floor(n) and n >= 0, "a count of " .. item)
		end
		T.eq(st.effort, nil, "never effort points")
	end
end)

-- Review: specialization recipes are gated. A recipe taught only by Goblin Engineering's trainers
-- (Data/Specs.lua's SpecTrainers, from ForeverRecipes' Trainers) needs Goblin Engineer (20222) held.
T.case("review: a Goblin-only recipe is not allowed without spell 20222, and is with it", function()
	local w = RW.World{ line = 202, skill = 250, max = 300 }
	local goblin = { [8126] = true, [8738] = true }
	local spell
	for id, rows in pairs(w.ns.Trainers) do
		local data = w.ns.Recipes[id]
		if data and data[1] == 202 and rows[1] then
			local only = true
			for _, rec in ipairs(rows) do if not goblin[rec[1]] then only = false end end
			if only and (not spell or id < spell) then spell = id end
		end
	end
	T.ok(spell, "the data has a recipe only Goblin trainers teach")
	T.eq((w.Specs.NeedOf(spell)), 20222, "it needs Goblin Engineer")
	local guide = w.RD.Refresh(w.RD.Build(202))
	local r = guide.recipes[spell]
	T.ok(r, "it is in the guide")
	T.eq(r.src, "trainer", "taught by a trainer")
	local ok, why = w.RD.Allowed(guide, spell, { learned = {}, skill = 250, specHeld = function() return false end })
	T.eq(ok, false, "no Goblin Engineer: not allowed")
	T.eq(why, "spec", "why: spec")
	ok = w.RD.Allowed(guide, spell, { learned = {}, skill = 250, specHeld = function(s) return s == 20222 end })
	T.eq(ok, true, "Goblin Engineer held: allowed")
	ok = w.RD.Allowed(guide, spell, { learned = {}, skill = 250, specHeld = function(s) return s == 20219 end })
	T.eq(ok, false, "Gnomish Engineer held: still not")
	-- A general trainer recipe needs none.
	local general
	for id, rr in pairs(guide.recipes) do
		if rr.src == "trainer" and not rr.spec and (not general or id < general) then general = id end
	end
	T.ok(general and w.RD.Allowed(guide, general, { learned = {}, skill = 1 }), "a general recipe: allowed without a spec")
	-- The step's "Needs <Spec>" warning only while the spec isn't held.
	w.spells[20222] = true
	T.ok(w.Specs.HoldsFor(r), "held: HoldsFor says so")
	w.spells[20222] = nil
	T.eq(w.Specs.HoldsFor(r), false, "not held")
end)

-- Review: a limited pattern listed with no limit (numAvailable -1) is in stock, and clears its mark;
-- a slot whose item id hasn't loaded marks nothing (PL's VendorWatch `unsure`).
T.case("review: numAvailable -1 is in stock; an unloaded slot marks nothing", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local guide = w.RD.Build(197)
	local spell, pattern
	for id, r in pairs(guide.recipes) do
		if r.limited and r.pattern and (not spell or id < spell) then spell, pattern = id, r.pattern end
	end
	local _, by = w.RD.Limited(spell)
	local npc = next(by)
	UnitGUID = function() return ("Creature-0-1-2-3-%d-0000"):format(npc) end
	GAME.merchant = true
	-- An earlier visit marked it sold out.
	w.RS.MarkSoldOut(197, spell)
	T.ok(w.RS.SoldOut(197)[spell], "marked")
	GAME.shelf = { { id = pattern, price = 100, left = -1 } }
	w.RS.ReadMerchant()
	T.eq(w.RS.SoldOut(197)[spell], nil, "listed with no limit: in stock, the mark gone")
	T.eq(w.RS.Stock(pattern, npc), by[npc], "stock: the data's most")
	-- Not listed, but a slot's item hasn't loaded: nothing marked.
	GAME.shelf = { { id = nil, price = 100, left = 1 } }
	w.RS.ReadMerchant()
	T.eq(w.RS.SoldOut(197)[spell], nil, "an unloaded slot: not marked")
	-- Not listed, every slot read: sold out.
	GAME.shelf = { { id = 2589, price = 100, left = -1 } }
	w.RS.ReadMerchant()
	T.ok(w.RS.SoldOut(197)[spell], "not listed: sold out")
	-- Listed with some left: in stock again.
	GAME.shelf = { { id = pattern, price = 100, left = 1 } }
	w.RS.ReadMerchant()
	T.eq(w.RS.SoldOut(197)[spell], nil, "one left: in stock")
	GAME.merchant, GAME.shelf = false, {}
	UnitGUID = function() return nil end
end)

-- Review: no always-on item listeners; an item the client can't describe waits through GloweyLib's
-- Items (its events registered only while something waits).
T.case("review: RouteSourcing has no item-event listener of its own", function()
	local f = assert(io.open(ADDON_ROOT .. "/RouteSourcing.lua", "rb"))
	local src = f:read("*a")
	f:close()
	T.ok(not src:find('"GET_ITEM_INFO_RECEIVED"', 1, true), "no GET_ITEM_INFO_RECEIVED registration")
	T.ok(not src:find('"ITEM_DATA_LOAD_RESULT"', 1, true), "no ITEM_DATA_LOAD_RESULT registration")
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	local item = 999999
	w.hidden[item] = true
	w.RS.ForgetItems()
	T.eq(w.RS.ItemState(item), "asked", "asked")
	T.ok(w.ns.Items.Waiting(item), "GloweyLib Items waits for it")
	w.RS.ForgetItems()
	T.eq(w.ns.Items.Waiting(item), false, "and lets go")
end)

-- Parity (design/route_parity.py, 2026-12-08): a material something gives (ns.GatherItems: leather from
-- skinning) is no prep. As prep, Rugged Leather (made by 22331, learned at 250) kept every Rugged Leather
-- recipe out of the route until 250, and 245-250 went to Skulker's Leather Bracers at 20g a hide.
T.case("parity: gathered leather is bought, not only made; Rugged Leather recipes from 225", function()
	local w = RW.World{ line = 165, skill = 225, max = 300 }
	local guide = w.RD.Refresh(w.RD.Build(165))
	T.eq(guide.prep[8170], nil, "Rugged Leather: no prep")
	T.eq(guide.prep[4304], nil, "Thick Leather: no prep")
	T.ok(guide.prep[4236], "Cured Heavy Hide: still prep (only made)")
	w.PriceAll(100)
	w.price[249428] = 200000   -- Pristine Hide, dear
	w.SetSkill(225, 300)
	local plan = w.Route.Solve(165)
	local rugged = false
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r and st.from < 250 then
			for _, pair in ipairs(r.reagents) do if pair[1] == 8170 then rugged = true end end
		end
		T.ok(st.spell ~= 1255053, "no Skulker's Leather Bracers at 20g a hide")
	end
	T.ok(rugged, "a Rugged Leather recipe before 250")
end)

return T.done()
