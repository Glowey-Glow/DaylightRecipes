-- Make n More and Not Available Now (owner decisions 1 and 2, 2026-12-16, from the phase-8 report's open
-- items). The solver prices a made material at its making cost while making it is cheaper (or the only
-- priced way); the plan counted only what its steps' crafts make and listed the rest as bought (Engineering
-- with no Auction House price: 10 Bronze Tube to buy, 1 at a vendor and 9 "No Price Yet", though the
-- route's own step makes them). Now the last step before that makes the material says "Make n More",
-- makes them, and its materials in all and the costs follow; a part cheaper bought (RouteSolver's
-- steps.bought) stays bought. A gap-fill step (the solve's filter refused its recipe; nothing else
-- gives the points) says "Not Available Now". Every case fails on 0d03b49.
-- luacheck: globals C_TradeSkillUI GetTime
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local ENGINEERING, TAILORING = 202, 197
local BRONZE_TUBE, BRONZE_TUBE_SPELL, BRONZE_BAR = 4371, 3938, 2841
local BOLT_SILK, BOLT_SILK_SPELL, SILK = 4305, 3839, 4306
local BOLT_MAGE, BOLT_MAGE_SPELL = 4339, 3865

-- A route from skill 1 with the line's automatic recipes known. `price(item, vendor)`: the Auction
-- House's price at the basis (nil: none), over Calc's own route price rules.
local function Solve(line, side, price)
	local w = RW.World{ side = side, line = line, skill = 1, max = 300, level = 60 }
	for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == line then w.Know(spell) end end
	local Calc = w.Calc
	Calc.PlanCost, Calc.RoutePrice = w.real.PlanCost, w.real.RoutePrice
	Calc.PriceInfo = function(item)
		local p = price(item, Calc.Vendor(item))
		if p then return { price = p, basis = p, grade = "fresh" } end
		return nil
	end
	Calc.Forget()
	w.Route.Forget("t")
	return w, w.Route.Solve(line)
end

-- Units of `item` the plan buys (need less held, over the steps), and the units its steps name as unpriced.
local function Bought(plan, item)
	local n, none = 0, 0
	for _, st in ipairs(plan.steps) do
		local all = st.all or {}
		if all.need and all.need[item] then
			n = n + all.need[item] - (all.have and all.have[item] or 0)
			local s = all.src and all.src[item]
			none = none + (s and s.none or 0)
		end
	end
	return n, none
end
local function StepOf(plan, spell)
	for i, st in ipairs(plan.steps) do if st.spell == spell then return st, i end end
end
-- What the route's later steps use of `item`, and what the steps that make it make (crafts and extra).
local function Balance(w, plan, item)
	local use, make = 0, 0
	for _, st in ipairs(plan.steps) do
		local r = st.spell and w.ns.Recipes[st.spell]
		for i = 1, r and #r[3] or 0, 2 do
			if r[3][i] == item then use = use + r[3][i + 1] * (st.crafts or 0) end
		end
		local out = r and r[4]
		if type(out) == "table" and out[1] == item then
			make = make + ((st.crafts or 0) + (st.makeMore and st.makeMore.crafts or 0)) * (out[2] or 1)
		end
	end
	return use, make
end

-- Engineering: vendor goods have no Auction House price (a vendor's few a visit), the rest 50 silver.
local function NoAH(_, vendor) if vendor then return nil end return 5000 end

T.case("Engineering, no Auction House price: Make 10 More on the Bronze Tube step, no tube bought", function()
	for _, side in ipairs({ "A", "H" }) do
		local w, plan = Solve(ENGINEERING, side, NoAH)
		local st = StepOf(plan, BRONZE_TUBE_SPELL)
		T.ok(st ~= nil, side .. ": the route makes Bronze Tube (" .. BRONZE_TUBE_SPELL .. ")")
		local mm = st and st.makeMore
		T.ok(mm ~= nil, side .. ": its step says Make n More")
		-- (On 0d03b49 the step made 11 and 10 more were bought: 1 at the vendor, 9 with no price.)
		T.eq(mm and mm.item, BRONZE_TUBE, side .. ": of Bronze Tube")
		T.eq(mm and mm.crafts, 10, side .. ": 10 more crafts")
		local n, none = Bought(plan, BRONZE_TUBE)
		T.eq(n, 0, side .. ": no Bronze Tube bought")
		T.eq(none, 0, side .. ": no Bronze Tube with No Price Yet")
		local use, make = Balance(w, plan, BRONZE_TUBE)
		T.ok(make >= use and use > 0, side .. ": the route makes what it uses (" .. make .. " for " .. use .. ")")
		-- The extra crafts' materials join the step's in all: 2 Bronze Bar a craft, 11 + 10 crafts.
		T.eq(st and st.all.need[BRONZE_BAR], 2 * (st.crafts + 10), side .. ": Bronze Bar for every craft, the extra too")
		-- (No unpriced material left in the route; every amount is priced.)
		T.eq(plan.total.unpriced, 0, side .. ": nothing unpriced in the route")
		-- No skill points from them: the step's crafts and range are the solver's.
		T.eq(st and st.crafts, 11, side .. ": the step's own crafts unchanged")
	end
end)

T.case("Engineering's route page: Make 10 More on the Bronze Tube step's row and card", function()
	local w = Solve(ENGINEERING, "A", NoAH)
	local ns = w.ns
	PG.Doc(ns)
	ns.Tips = { LineName = function() return "Engineering" end }
	ns.SpellName = function(spell) return w.ns.RecipeNames[spell] or ("Spell " .. spell) end
	PG.Load(ns, "RoutePage.lua")
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, ENGINEERING)
	local row
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.left:find(w.ns.RecipeNames[BRONZE_TUBE_SPELL], 1, true) and e.left:find("135", 1, true) then row = e end
	end
	T.ok(row ~= nil, "the Bronze Tube step's row")
	T.ok(row and row.sub and row.sub:find("Make 10 More", 1, true), "its line says Make 10 More (" .. tostring(row and row.sub) .. ")")
	T.ok(not d:Has("No Price Yet"), "no material without a price on the page")
	-- The card, with that step current (RoutePage's CurrentStep: the first step past the plan's skill).
	local plan = w.Route.Get(ENGINEERING, true)
	local st = StepOf(plan, BRONZE_TUBE_SPELL)
	plan.skill = st.from
	d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, ENGINEERING)
	local card = d:Find("Make 10 More")
	T.ok(card ~= nil, "the card's Make 10 More row")
	T.ok(card and card.sub and card.sub ~= "", "under it, the steps it feeds")
end)

T.case("Tailoring: Bolt of Silk made where making is cheaper; Bolt of Mageweave bought where buying is", function()
	-- (Silk Cloth, Linen Cloth and Wool Cloth at 3 silver: a Bolt of Silk, 4 Silk, costs 12 silver made
	-- against 50 bought. Mageweave Cloth at 11 silver: a Bolt of Mageweave, 5 of them, costs 55 made
	-- against 50 bought.)
	local cheap = { [SILK] = 300, [2589] = 300, [2592] = 300, [4338] = 1100 }
	local function price(item, vendor) return cheap[item] or (vendor and vendor * 2) or 5000 end
	local w, plan = Solve(TAILORING, "A", price)
	local st = StepOf(plan, BOLT_SILK_SPELL)
	T.ok(st ~= nil, "the route makes Bolt of Silk (" .. BOLT_SILK_SPELL .. ")")
	local mm = st and st.makeMore
	T.ok(mm ~= nil and mm.item == BOLT_SILK, "its step says Make n More")
	T.eq(Bought(plan, BOLT_SILK), 0, "no Bolt of Silk bought")
	local use, make = Balance(w, plan, BOLT_SILK)
	T.ok(make >= use and use > 0, "the route makes the bolts it uses (" .. make .. " for " .. use .. ")")
	T.eq(mm and mm.count, use - st.crafts, "Make n More covers what its crafts leave short (" .. tostring(mm and mm.count) .. ")")
	T.eq(st and st.all.need[SILK], 4 * (st.crafts + (mm and mm.crafts or 0)), "4 Silk Cloth for every craft, the extra too")
	-- Bolt of Mageweave costs less bought: what its step makes feeds the later step, the rest is bought.
	local guide = w.Route.Kept(TAILORING).ctx.guide
	T.ok(guide.bought and guide.bought[BOLT_MAGE], "the solve buys Bolt of Mageweave's shortfall")
	local mage = StepOf(plan, BOLT_MAGE_SPELL)
	T.ok(mage ~= nil, "the route has a Bolt of Mageweave step")
	T.eq(mage and mage.makeMore, nil, "no Make n More on it")
	local mUse, mMake = Balance(w, plan, BOLT_MAGE)
	T.ok(mUse > mMake, "the later step uses more than it makes (" .. mUse .. " for " .. mMake .. ")")
	T.eq(Bought(plan, BOLT_MAGE), mUse - mMake, "the rest bought")
end)

T.case("Tailoring, bolts cheaper bought (v5.6.1's 144 Bolt of Silk case): still bought, no Make n More", function()
	-- (Every material 50 silver, vendor goods twice the vendor's price: a Bolt of Silk is 2 gold made
	-- (4 Silk) against 50 silver bought. The same Make n More rule as above, so this case fails on
	-- 0d03b49 only through its last check: the step there had no makeMore to read.)
	local w, plan = Solve(TAILORING, "A", function(_, vendor) return vendor and vendor * 2 or 5000 end)
	local st = StepOf(plan, BOLT_SILK_SPELL)
	T.ok(st ~= nil, "the route has a Bolt of Silk step")
	local guide = w.Route.Kept(TAILORING).ctx.guide
	T.ok(guide.bought and guide.bought[BOLT_SILK], "the solve buys the shortfall")
	T.eq(st and st.makeMore, nil, "no Make n More")
	local use, make = Balance(w, plan, BOLT_SILK)
	T.eq(Bought(plan, BOLT_SILK), use - make, "the rest bought (" .. (use - make) .. ")")
	T.ok(use - make > 100, "well over 100 bolts")
	-- (The rule is written down where the plan reads it.)
	local src = io.open(ADDON_ROOT .. "/RoutePlan.lua", "rb"):read("*a")
	T.ok(src:find("MAKE N MORE", 1, true) ~= nil, "RoutePlan.lua's Make n More rule")
end)

-- ---- Make n More in the queue and on the craft button (owner decision, 2026-12-16) ---------------------
-- Queueing a step queues its Make n More crafts too, in an entry of their own the queue names as the extra
-- ones; the craft button's count includes them; the skill passing the step doesn't take them (later steps
-- use them); making them takes them off; a step without makeMore queues as before. Each fails on af6ef83.

-- The Engineering world with the Bronze Tube step current, and the real Craft.lua over a game that
-- records the count Create asks for.
local function TubeWorld()
	local w, plan = Solve(ENGINEERING, "A", NoAH)
	local st = StepOf(plan, BRONZE_TUBE_SPELL)
	w.SetSkill(st.from, 300)
	local asked = {}
	C_TradeSkillUI.GetCraftableCount = function() return 999 end
	-- (The game's Create makes only a learned recipe: Craft.Count asks GetRecipeInfo's learned, DDS-04 ruling
	-- 2026-12-20. The recipes this test crafts, w.learned, are learned in the game's answer, as the world answers
	-- for a known one; nothing else changes.)
	w.learned = {}
	local info = C_TradeSkillUI.GetRecipeInfo
	C_TradeSkillUI.GetRecipeInfo = function(id)
		if not w.learned[id] or w.known[id] then return info(id) end
		w.known[id] = true
		local r = info(id)
		w.known[id] = nil
		return r
	end
	w.learned[BRONZE_TUBE_SPELL] = true
	C_TradeSkillUI.CraftRecipe = function(spell, count) asked[#asked + 1] = { spell = spell, count = count } end
	GetTime = GetTime or function() return 0 end
	w.ns.Changed = function() end
	assert(loadfile(ADDON_ROOT .. "/Craft.lua"))("DaylightRecipes", w.ns)
	w.Craft, w.asked = w.ns.Craft, asked
	return w, st
end
local function Entries(w, spell)
	local own, more = nil, nil
	for _, e in ipairs(w.char.queue or {}) do
		if e.spell == spell and e.route then
			if e.route.more then more = e else own = e end
		end
	end
	return own, more
end

T.case("Queue This Step on the Bronze Tube step: its crafts and the 10 more, the extra ones apart", function()
	local w, st = TubeWorld()
	local cur = w.Route.Step(ENGINEERING)
	T.eq(cur and cur.spell, BRONZE_TUBE_SPELL, "the tube step is current")
	T.eq(cur and cur.makeMore and cur.makeMore.crafts, 10, "with Make 10 More")
	T.eq(w.Route.QueueStep(ENGINEERING), st.crafts + 10, "queued: the step's crafts and the 10 more")
	local own, more = Entries(w, BRONZE_TUBE_SPELL)
	T.eq(own and own.count, st.crafts, "the step's own entry")
	T.eq(more and more.count, 10, "an entry of the 10 more")
	-- (Pressed again: set, never stacked.)
	w.Route.QueueStep(ENGINEERING)
	more = select(2, Entries(w, BRONZE_TUBE_SPELL))
	T.eq(more and more.count, 10, "pressed twice: still 10 more")
	local n = 0
	for _, e in ipairs(w.char.queue) do if e.spell == BRONZE_TUBE_SPELL then n = n + 1 end end
	T.eq(n, 2, "two entries for the recipe")
	-- The Queue tab names them as the extra ones.
	local ns = w.ns
	PG.Doc(ns)
	ns.Tips = { LineName = function() return "Engineering" end }
	ns.state.line = ENGINEERING
	PG.Load(ns, "Pages.lua")
	ns.Craft = w.Craft
	local d = PG.NewDoc()
	ns.Pages.Queue(d, {})
	local name = w.ns.RecipeNames[BRONZE_TUBE_SPELL]
	T.ok(d:Find(name .. " · Make 10 More") ~= nil, "the queue row: " .. name .. " · Make 10 More")
	T.ok(d:Find(name .. " x " .. st.crafts) ~= nil, "the step's own row as before")
end)

T.case("the craft button's count on the Bronze Tube step includes the 10 more", function()
	local w, st = TubeWorld()
	local n, need = w.Craft.StepCount(BRONZE_TUBE_SPELL)
	T.eq(need, st.crafts + 10, "the step's need: its crafts and the 10 more")
	T.eq(n, st.crafts + 10, "materials for 999: all of them")
	T.ok(w.Craft.Make(BRONZE_TUBE_SPELL, 999), "Create pressed")
	T.eq(w.asked[1] and w.asked[1].count, st.crafts + 10, "asks the game for the step's crafts and the 10 more")
	w.Craft.Cancel()
end)

T.case("the skill passing the Bronze Tube step keeps the 10 more; making them clears them", function()
	local w, st = TubeWorld()
	w.Route.QueueStep(ENGINEERING)
	w.SetSkill(st.to, 300)
	w.Fire("SKILL_LINES_CHANGED")
	w.Queue.SkillMoved()
	w.Queue.List()
	local own, more = Entries(w, BRONZE_TUBE_SPELL)
	T.eq(own, nil, "the step's own entry goes as the skill passes the step")
	T.eq(more and more.count, 10, "the 10 more stay: later steps use them")
	T.ok(more and more.route.till and more.route.till > st.to, "kept until the last step they feed ends")
	for _ = 1, 10 do w.Queue.Made(BRONZE_TUBE_SPELL, more) end
	more = select(2, Entries(w, BRONZE_TUBE_SPELL))
	T.eq(more, nil, "made: gone")
end)

T.case("Queue to Skill N through the Bronze Tube step queues the 10 more too", function()
	local w, st = TubeWorld()
	w.Route.Queue(ENGINEERING, st.to)
	local own, more = Entries(w, BRONZE_TUBE_SPELL)
	T.eq(own and own.count, st.crafts, "the step's own entry")
	T.eq(more and more.count, 10, "and the 10 more")
end)

T.case("a step without Make n More queues as before", function()
	local w = TubeWorld()
	local plan = w.Route.Get(ENGINEERING, true)
	local plain
	for _, s in ipairs(plan.steps) do
		if s.spell and not s.makeMore and (s.crafts or 0) > 0 and s.crafts < math.huge then plain = s break end
	end
	T.ok(plain ~= nil, "a step without Make n More")
	w.SetSkill(plain.from, 300)
	local cur = w.Route.Step(ENGINEERING)
	T.eq(cur and cur.spell, plain.spell, "it is current")
	local q0 = #(w.char.queue or {})
	T.eq(w.Route.QueueStep(ENGINEERING), cur.crafts, "its crafts alone")
	T.eq(#w.char.queue, q0 + 1, "one entry")
	local e = w.char.queue[#w.char.queue]
	T.eq(e.route.more, nil, "not a Make n More entry")
	T.eq(e.count, cur.crafts, "its count")
	-- (StepCount: the step's crafts alone; Craft.lua needs the game's CraftRecipe stand-in above.)
	T.eq(select(2, w.Craft.StepCount(plain.spell)), math.ceil(cur.crafts), "the craft button: its crafts alone")
end)

-- ---- Not Available Now ---------------------------------------------------------------------------------

T.case("Not Available Now: on a gap-fill step only, on its row and its card", function()
	local w = RW.World{ side = "A", line = 185, skill = 40, max = 75, professions = { { 185, 40, 75 } } }
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Cooking" end }
	PG.Load(ns, "RoutePage.lua")
	local function Step(spell, from, to, gapfill)
		return { spell = spell, from = from, to = to, crafts = 10, gapfill = gapfill,
			perCraft = { mats = { { 2672, 1 } }, unpriced = {}, old = {} },
			all = { cost = 100, need = { [2672] = 10 }, have = {}, gather = {}, src = { [2672] = { vendor = 10 } } } }
	end
	local plan = { line = 185, skill = 40, cap = 75, target = 75, mode = "buy", solvedAt = 1, visits = {}, ranks = {},
		total = { cost = 300, training = 0, unpriced = 0, old = 0, exact = true, toSkill = 75, toBuy = 300 },
		steps = { Step(2540, 40, 50), Step(2541, 50, 60, true), Step(2542, 60, 75) } }
	w.Route.Get = function() return plan end
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 185)
	local said = {}
	for _, e in ipairs(d.items) do
		if e.kind == "row" and (e.left == "Not Available Now" or (e.sub and e.sub:find("Not Available Now", 1, true))) then
			said[#said + 1] = e.left
		end
	end
	T.eq(#said, 1, "said once: " .. table.concat(said, " | "))
	T.ok(said[1] and said[1]:find("50-60", 1, true) ~= nil, "on the gap-fill step's row (" .. tostring(said[1]) .. ")")
	-- Its card, with the gap-fill step current.
	plan.skill = 50
	d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 185)
	local card = d:Find("Not Available Now")
	T.ok(card ~= nil, "the card's Not Available Now row")
	T.eq(card and card.leftInk, "WARN", "in the warning ink")
	-- A step that isn't one: never.
	plan.skill = 60
	d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 185)
	T.eq(d:Find("Not Available Now"), nil, "not on another step's card")
end)

T.case("the two labels: Title Case, in all six languages, no wider than Keep %d for Later", function()
	local function Read(lang)
		local fh = assert(io.open(ADDON_ROOT .. "/Locales/" .. lang .. ".lua", "rb"))
		local s = fh:read("*a")
		fh:close()
		return s
	end
	local function Width(s)
		local n, i = 0, 1
		while i <= #s do
			local c = s:byte(i)
			local len, cp
			if c < 0x80 then len, cp = 1, c
			elseif c < 0xE0 then len, cp = 2, (c % 0x20) * 64 + (s:byte(i + 1) % 64)
			elseif c < 0xF0 then len, cp = 3, (c % 0x10) * 4096 + (s:byte(i + 1) % 64) * 64 + (s:byte(i + 2) % 64)
			else len, cp = 4, 0x10000 end
			n = n + (cp >= 0x1100 and 2 or 1)
			i = i + len
		end
		return n
	end
	local function Value(src, key)
		local esc = key:gsub("%p", "%%%0")
		return src:match('L%["' .. esc .. '"%] = "(.-)"\r?\n')
	end
	local widest = Width("Keep %d for Later")
	local texts = { ["Make %d More"] = {}, ["Not Available Now"] = {} }
	for _, lang in ipairs({ "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
		local src = Read(lang)
		local keep = Value(src, "Keep %d for Later")
		if keep and Width(keep) > widest then widest = Width(keep) end
		for key, out in pairs(texts) do out[lang] = Value(src, key) end
	end
	for key, out in pairs(texts) do
		T.ok(Width(key) <= widest, key .. " fits")
		for _, lang in ipairs({ "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
			local v = out[lang]
			T.ok(v ~= nil and v ~= "", key .. ": " .. lang)
			T.ok(v and Width(v) <= widest, key .. " (" .. lang .. "): " .. tostring(v) .. " fits in " .. widest)
			if key == "Make %d More" then T.ok(v and select(2, v:gsub("%%d", "")) == 1, lang .. ": one %d") end
		end
	end
end)

return T.done()
