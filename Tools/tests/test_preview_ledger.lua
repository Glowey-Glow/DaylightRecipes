-- New Layout (Preview), R1-R3 on the Route tab (RoutePage.lua, DDS batch 20261220-211615-032550, owner
-- request 2026-12-20): a click on ANY step shows that step's ledger (the card's own rows, one shared
-- function), with the chance per skill point from the route's own formula (RouteGuide.Chance over the
-- kept solve's recipe), the slow end said plainly, the material that costs most (RoutePlan's all.costOf),
-- the cheaper ways the page knows (never switched from here); the step list says Now and About N; a
-- pattern paid in something other than gold is named with its amount on the step, the learn row and
-- Patterns to N, and totaled apart from gold; the standing a pattern asks (Open when unknown).
-- Fixture plans in RoutePlan.lua's shape (mocks_page.lua) for the drawing; the real route engine and data
-- (mocks_route.lua) for the numbers: 1257492 at 295-300 = 69 crafts, 1 in 30 at 299; all.costOf sums to
-- all.cost; the repaired data prices 254134 in beads (DDS-07); 19328's standing.
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib NS
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local CUFFS, BAG = 1257487, 1257492
local MOONCLOTH, BOLT, BEADS = 14342, 14048, 263439

-- A Tailoring plan at 252: Runecloth Cuffs twice (252-270, 270-295: one recipe, two steps), then the
-- Mooncloth Reagent Bag 295-300 from Dala Fairmaw's pattern, with a tool made first whose pattern is
-- priced in beads too.
local function Plan(o)
	o = o or {}
	local function Step(spell, from, to, crafts, mats, extra)
		local need, costOf, cost = {}, {}, 0
		for _, m in ipairs(mats) do
			need[m[1]] = m[2] * crafts
			costOf[m[1]] = m[3] * m[2] * crafts
			cost = cost + costOf[m[1]]
		end
		local st = { spell = spell, from = from, to = to, crafts = crafts,
			perCraft = { mats = { { mats[1][1], mats[1][2] }, mats[2] and { mats[2][1], mats[2][2] } or nil }, cost = cost / crafts,
				exact = false, unpriced = {}, old = {} },
			all = { cost = cost, toBuy = cost, exact = false, need = need, have = {}, gather = {}, costOf = (not o.noCostOf) and costOf or nil },
			perPoint = math.floor(cost / (to - from)) }
		for k, v in pairs(extra or {}) do st[k] = v end
		return st
	end
	local a = Step(CUFFS, 252, 270, o.cuffsA or 40, { { BOLT, 3, 9000 } })
	local b = Step(CUFFS, 270, 295, 93, { { BOLT, 3, 9000 } }, { keep = { count = 276, spells = { BAG } } })
	local c = Step(BAG, 295, 300, 69, { { MOONCLOTH, 1, 41500 }, { BOLT, 4, 9000 } },
		{ learn = { how = "vendor", item = 254134, npcs = { 256629 }, rep = o.rep },
		  tools = o.tool and { { kind = "make", item = 99001, spell = 99002, mats = {},
			learn = { how = "vendor", item = 274424, npcs = { 256629 } } } } or nil })
	local steps = { a, b, c }
	if o.dropB then steps = { a, c } end
	return { line = 197, skill = 252, cap = 300, target = 300, mode = "buy", solvedAt = 1, steps = steps, visits = {}, ranks = {},
		total = { cost = 1, training = 0, patterns = 0, unpriced = 0, old = 0, toSkill = 300, toBuy = 1, unpricedItems = {}, oldItems = {} },
		least = o.least and { saves = 321300 } or nil,
		offer = o.offer and { saves = 321300, price = 5300, spells = { BAG }, least = true } or nil }
end

local function World(plan, o)
	o = o or {}
	local ns = { ok = true, state = { mode = "win", line = 197, skill = 252, max = 300, linked = false } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	local SET = { newLayout = o.preview ~= false, window = o.window or "recipes" }
	ns.Get = function(key) return SET[key] end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Changed = function() end
	ns.Tips = { LineName = function() return "Tailoring" end }
	-- (The real formula, Calc.ChanceFor, from the Calc.lua the harness loaded: RouteGuide.Chance reads it.)
	ns.Calc = {
		Money = function(c) return ns.Text.Money(c) end,
		Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end,
		ChanceFor = NS.Calc.ChanceFor,
	}
	ns.Where = {
		Npc = function(id) if id == 256629 then return "Dala Fairmaw", { zone = "Mount Hyjal" } end end,
		Go = function() return true end,
		KnownSet = function() return {} end,
		Faction = function(id) return id == 529 and "Argent Dawn" or ("Faction " .. id) end,
		StandingName = function(s) return ({ [4] = "Neutral", [5] = "Friendly", [6] = "Honored" })[s] or ("Standing " .. tostring(s)) end,
	}
	ns.Store = { Count = function() return { bags = 0 } end }
	ns.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	ns.RecipeVendorCosts = o.costs
	ns.CostItems = { ["Deadwood Tribal Beads"] = BEADS }
	PG.Load(ns, "RouteGuide.lua")
	local w = {}
	w.R = PG.Route(ns, { [197] = plan })
	-- (The kept solve's recipe records: the thresholds the route counted st.crafts with, Recipes.lua's.)
	w.R.Kept = function(line)
		if line ~= 197 then return nil end
		return { plan = plan, ctx = { guide = { recipes = { [CUFFS] = { yellow = 265, grey = 295, ups = 1 }, [BAG] = { yellow = 270, grey = 300, ups = 1 } } } } }
	end
	PG.Load(ns, "WindowPreview.lua")
	PG.Load(ns, "RoutePage.lua")
	w.ns, w.RP, w.SET = ns, ns.RoutePage, SET
	w.redraws = 0
	function w.Draw()
		local d = (w.NewDoc or PG.NewDoc)()
		local ctx = {}
		ctx.redraw = function()
			w.redraws = w.redraws + 1
			d:Begin()
			w.RP.Draw(d, ctx, 197)
		end
		ctx.redraw()
		w.d, w.ctx = d, ctx
		return d
	end
	function w.SetPlan(p) w.R = PG.Route(ns, { [197] = p }) w.R.Kept = function() return nil end end
	function w.Money(c) return PG.Plain(ns.Text.Money(c)) end
	return w
end

-- The step row whose left starts with "<from>-<to>".
local function StepRow(d, range)
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.left:sub(1, #range + 2) == range .. "  " then return e end
	end
end
-- Every item after the first row named `left` whose right is `right` (a ledger's head), up to the next rule.
local function Section(d, left, right)
	local out, on = {}, false
	for _, e in ipairs(d.items) do
		if on and e.kind == "rule" then break end
		if on then out[#out + 1] = e end
		if not on and e.kind == "row" and e.left == left and (right == nil or e.right == right) then on = true out[1] = e end
	end
	return out
end
local function Find(list, left, prefix)
	for _, e in ipairs(list) do
		if (e.kind == "row" or e.kind == "fold") and (e.left == left or (prefix and e.left and e.left:sub(1, #left) == left)) then return e end
	end
end
local function Text(list, text)
	for _, e in ipairs(list) do
		if e.kind == "line" and e.text == text then return e end
	end
end

T.case("off (absent, false, or the docked pane): the page reads exactly as without the preview", function()
	local base = World(Plan({ least = true, offer = true }), { preview = false })
	base.ns.Preview = nil
	local want = table.concat(base.Draw():Texts(), "\n")
	for _, o in ipairs({ { preview = false }, { preview = true, window = "pane" }, { preview = true, window = "default" } }) do
		o.costs = { [254134] = { [256629] = "10 Deadwood Tribal Beads" } }
		local w = World(Plan({ least = true, offer = true }), o)
		local d = w.Draw()
		T.eq(table.concat(d:Texts(), "\n"), want, "the same texts: preview " .. tostring(o.preview) .. ", window " .. tostring(o.window))
		StepRow(d, "295-300").onClick()
		w.ctx.redraw()
		T.eq(StepRow(w.d, "295-300").marked, true, "off: the pick marks the row as before")
		T.ok(not Find(w.d.items, "Largest Cost"), "no ledger part drawn on a pick")
	end
end)

T.case("the step list: Now on the current step, About N on every step", function()
	local w = World(Plan())
	local d = w.Draw()
	T.ok(StepRow(d, "252-270").sub:find("Now · About 40 Crafts", 1, true) == 1, "the current step: Now · About 40 Crafts (" .. StepRow(d, "252-270").sub .. ")")
	T.ok(StepRow(d, "270-295").sub:find("About 93 Crafts", 1, true) == 1, "the next: About 93 Crafts")
	T.ok(StepRow(d, "270-295").sub:find("Keep 276 for Later", 1, true), "its Keep said on the row too (the card hides nothing)")
	local bag = StepRow(d, "295-300").sub
	T.ok(bag:find("About 69 Crafts · Buy Pattern · No Price Yet", 1, true) == 1, "the Bag: About 69, Buy Pattern, No Price Yet: " .. bag)
	T.eq(StepRow(d, "252-270").marked, true, "with no pick the current step is marked")
end)

T.case("a click on any step: its ledger under it (no detail column), the chance per point, the slow end", function()
	local w = World(Plan({ least = true, offer = true }))
	local d = w.Draw()
	local before = w.redraws
	StepRow(d, "295-300").onClick()
	T.eq(w.redraws, before + 1, "the page drawn again")
	d = w.d
	T.eq(StepRow(d, "295-300").marked, true, "the picked step is marked")
	T.ok(StepRow(d, "252-270").leftInk == "VALUE" and not StepRow(d, "252-270").marked, "Now stays apart: its ink, not marked")
	local led = Section(d, "Spell " .. BAG, "Step 3 of 3")
	T.ok(#led > 1, "the Bag's ledger, headed Step 3 of 3")
	T.eq(led[1].sub, "Skill 295-300", "its range")
	T.eq(Find(led, "Crafts").right, "About 69", "Crafts: About 69 (the route's own st.crafts)")
	T.ok(Text(led, "Turns gray at 300. At 299, about 1 craft in 30 gives a point."), "the slow end said plainly")
	local fold = Find(led, "Chance by Skill Point")
	T.ok(fold and not fold.open, "the chance per point in a fold, closed")
	T.ok(not Find(led, "Skill 299 · 3%"), "closed: no rows")
	fold.onClick()
	w.ctx.redraw()
	led = Section(w.d, "Spell " .. BAG, "Step 3 of 3")
	local want = { { 295, "17%", "6" }, { 296, "13%", "7.5" }, { 297, "10%", "10" },
		{ 298, "7%", "15" }, { 299, "3%", "30" } }
	for _, e in ipairs(want) do
		local r = Find(led, ("Skill %d · %s · Crafts"):format(e[1], e[2]))
		T.ok(r ~= nil, "a row for skill " .. e[1])
		T.eq(r and r.right, e[3], "skill " .. e[1] .. ": " .. e[3])
	end
	T.ok(Find(led, "Total Materials") == nil, "Total Materials is a heading")
	T.ok(w.d:Has("Total Materials"), "and there")
	local most = Find(led, "Largest Cost")
	T.ok(most ~= nil, "the biggest cost named")
	T.eq(most.sub, "Item " .. MOONCLOTH .. " x69", "Mooncloth x69")
	T.eq(most.right, w.Money(69 * 41500), "its part of the step's cost (all.costOf)")
	T.eq(Find(led, "A Cheaper Route Saves at Least").sub, "Across the Route · No Switch Applied", "the cheaper route, said, not applied")
	T.ok(Find(led, "AH Patterns Save at Least (Estimate)"), "the Auction House patterns too, always an estimate")
	-- (Owner, 2026-12-21: with an Auction House price in them, the biggest cost and the cheaper route say Estimate too.)
	local ahPlan = Plan({ least = true, offer = true })
	ahPlan.least.ah = true
	ahPlan.steps[3].all.costAH = { [MOONCLOTH] = true }
	local wa = World(ahPlan)
	wa.Draw()
	StepRow(wa.d, "295-300").onClick()
	local ledAH = Section(wa.d, "Spell " .. BAG, "Step 3 of 3")
	most = Find(ledAH, "Largest Cost (Estimate)")
	T.eq(most and most.right, wa.Money(69 * 41500), "Largest Cost (Estimate): the same amount")
	T.ok(Find(ledAH, "Cheaper Route Saves at Least (Estimate)"), "Cheaper Route Saves at Least (Estimate)")
	for _, e in ipairs(led) do T.ok(e.kind ~= "button", "no button in the ledger: " .. tostring(e.text)) end
	T.eq(#w.R.calls, 0, "nothing queued, switched or crafted by looking")
end)

T.case("one recipe in two steps: each pick shows its own step", function()
	local w = World(Plan())
	w.Draw()
	StepRow(w.d, "270-295").onClick()
	local led = Section(w.d, "Spell " .. CUFFS, "Step 2 of 3")
	T.ok(#led > 1, "the second Cuffs step's ledger")
	T.eq(led[1].sub, "Skill 270-295", "its own range")
	T.eq(Find(led, "Crafts").right, "About 93", "its own crafts, not the first step's 40")
	T.eq(StepRow(w.d, "270-295").marked, true, "the second row marked")
	T.ok(not StepRow(w.d, "252-270").marked, "not the first, same recipe")
	T.ok(Find(led, "Keep 276 for Later"), "its Keep for Later")
	T.ok(Text(led, "Turns gray at 295. At 294, about 1 craft in 30 gives a point."), "Cuffs gray at 295")
	StepRow(w.d, "252-270").onClick()
	T.eq(StepRow(w.d, "252-270").marked, true, "the first picked: marked")
	local crafts = 0
	for _, e in ipairs(w.d.items) do if e.kind == "row" and e.left == "Crafts" then crafts = crafts + 1 end end
	T.eq(crafts, 1, "the current step's ledger is the card: no second one under its row")
end)

T.case("a new plan while picked: its numbers, never the old ones; a step gone: the recipe's first", function()
	local w = World(Plan())
	w.Draw()
	StepRow(w.d, "270-295").onClick()
	w.SetPlan(Plan({ cuffsA = 55 }))
	w.ctx.redraw()
	T.eq(Find(Section(w.d, "Spell " .. CUFFS, "Step 2 of 3"), "Crafts").right, "About 93", "redrawn: the same step from the new plan")
	w.SetPlan(Plan({ dropB = true, cuffsA = 55 }))
	w.ctx.redraw()
	T.eq(#Section(w.d, "Spell " .. CUFFS, "Step 2 of 3"), 0, "no ledger of a step that's gone")
	T.eq(StepRow(w.d, "252-270").marked, true, "the recipe's first step marked")
	T.ok(StepRow(w.d, "252-270").sub:find("About 55 Crafts", 1, true), "with the new plan's count")
	-- (Without the kept solve's records: Calc.ChanceAt, absent here, so no chance rows, and nothing raises.)
	StepRow(w.d, "295-300").onClick()
	local led = Section(w.d, "Spell " .. BAG, "Step 2 of 2")
	T.eq(Find(led, "Crafts").right, "About 69", "the Bag again")
	T.ok(not Find(led, "Chance by Skill Point"), "no chance rows without a formula's answer")
end)

T.case("empty data: no steps, a gap only, no plan, a plan without costOf", function()
	local w = World({ line = 197, skill = 300, cap = 300, target = 300, mode = "buy", steps = {}, ranks = {}, visits = {}, total = {} })
	w.Draw()
	T.ok(w.d:Has("No steps left."), "no steps: said")
	w = World({ line = 197, skill = 190, cap = 300, target = 300, mode = "buy", steps = { { from = 190, to = 300, crafts = 0, gap = true } },
		ranks = {}, visits = {}, total = {} })
	w.Draw()
	T.ok(w.d:Has("No Recipe Gives Skill Here"), "a gap: said")
	local d = PG.NewDoc()
	w.RP.Detail(d)
	T.ok(d:Has("Pick a step."), "the detail column with nothing picked and no step: Pick a step.")
	w = World(Plan({ noCostOf = true }))
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	T.ok(not Find(Section(w.d, "Spell " .. BAG, "Step 3 of 3"), "Largest Cost"), "no all.costOf: no driver row")
end)

T.case("the detail column (expanded window): the ledger over the recipe; a pick never opens details", function()
	local w = World(Plan())
	local set = 0
	w.ns.Window = { Showing = function() return true end, Mode = function() return "expanded" end,
		SetDetails = function() set = set + 1 end }
	local drawn = {}
	w.ns.Pages = { MissingDetail = function(_, spell) drawn[#drawn + 1] = "missing " .. spell end,
		Cost = function(_, spell) drawn[#drawn + 1] = "cost " .. spell end }
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	T.eq(set, 0, "no SetDetails: inspection changes no saved state")
	T.eq(#Section(w.d, "Spell " .. BAG, "Step 3 of 3"), 0, "the detail column shows it: nothing under the row")
	local d = PG.NewDoc()
	w.RP.Detail(d)
	local led = Section(d, "Spell " .. BAG, "Step 3 of 3")
	T.ok(#led > 1, "the ledger in the detail column")
	T.eq(Find(led, "Crafts").right, "About 69", "with its crafts")
	T.eq(d.items[#d.items].kind ~= nil, true, "drawn")
	T.eq(drawn[1], "missing " .. BAG, "then the recipe card, as before")
	-- (Off: the detail column as before, no ledger.)
	w.SET.newLayout = false
	d = PG.NewDoc()
	w.RP.Detail(d)
	T.eq(#Section(d, "Spell " .. BAG, "Step 3 of 3"), 0, "off: no ledger in the detail column")
end)

T.case("R2: a pattern paid in beads: on the step, the learn row, Patterns to N, its own total", function()
	local costs = { [254134] = { [256629] = "10 Deadwood Tribal Beads" }, [274424] = { [256629] = "10 Deadwood Tribal Beads" } }
	local w = World(Plan({ tool = true }), { costs = costs })
	local d = w.Draw()
	T.ok(StepRow(d, "295-300").sub:find("Buy Pattern · 10 Deadwood Tribal Beads", 1, true), "the step: " .. StepRow(d, "295-300").sub)
	T.ok(not StepRow(d, "295-300").sub:lower():find("no price", 1, true), "never No Price when the cost is known")
	local pat = d:Find("Patterns to 300")
	T.ok(pat ~= nil, "Patterns to 300")
	T.eq(pat.sub, "20 Deadwood Tribal Beads", "the beads of both patterns, once each")
	T.eq(pat.right, nil, "no gold amount made of them")
	local head
	for i, e in ipairs(d.items) do if e.kind == "heading" and e.text == "Other Costs to 300" then head = i end end
	T.ok(head ~= nil, "a total of its own, apart from gold")
	T.eq(d.items[head + 1].left, "20 Deadwood Tribal Beads", "20 Deadwood Tribal Beads")
	T.eq(d.items[head + 1].sub, "Spell " .. BAG .. ", Spell 99002", "for which patterns")
	StepRow(d, "295-300").onClick()
	local led = Section(w.d, "Spell " .. BAG, "Step 3 of 3")
	local learn = Find(led, "Buy Pattern")
	T.ok(learn and learn.sub:find("10 Deadwood Tribal Beads", 1, true), "the learn row names it: " .. tostring(learn and learn.sub))
	T.eq(learn.right, nil, "and no gold")
	local get = Find(led, "Deadwood Tribal Beads")
	T.ok(get ~= nil, "How to Get: the beads")
	T.eq(get.right, "10", "10 of them")
	T.eq(get.sub, nil, "no drop data in the runtime tables: no line written, never Open or a guess")
	T.ok(not w.d:Has("Open"), "no Open anywhere on the page")
	T.ok(Find(led, "Pattern Needs No Reputation") ~= nil, "a vendor pattern with no PolestarRep gate: the pattern needs no reputation")
	T.ok(not w.d:Has("None Needed") and not w.d:Has("Reputation to Buy"), "never 'None Needed': the vendor's own standing isn't in runtime data")
	T.eq(Find(led, "Spent At").sub, "Dala Fairmaw, Mount Hyjal", "where they are spent")
	-- (Words that aren't "<amount> <name>": said as they are, never summed.)
	costs[254134][256629] = "Barter"
	w.ctx.redraw()
	T.ok(w.d:Find("Patterns to 300").sub:find("Barter", 1, true), "unreadable words said as they are")
	T.ok(w.d:Find("Patterns to 300").sub:find("10 Deadwood Tribal Beads", 1, true), "the readable one alone summed")
end)

T.case("R2: a pattern held already, or priced in gold, is no other cost", function()
	local costs = { [254134] = { [256629] = "10 Deadwood Tribal Beads" } }
	local w = World(Plan(), { costs = costs })
	w.ns.Store.Count = function(id) return { bags = id == 254134 and 1 or 0 } end
	w.Draw()
	T.ok(not w.d:Has("Other Costs to 300"), "the pattern in the bags: nothing to pay")
	local oc = w.RP.OtherCost({ how = "vendor", item = 254134, npcs = { 256629 }, fee = 500 })
	T.eq(oc, nil, "a gold fee on the step: gold (RouteData.PatternPrice's order kept)")
	oc = w.RP.OtherCost({ how = "vendor", item = 254134, npcs = { 256629 } })
	T.eq(oc.amount, 10, "10")
	T.eq(oc.item, BEADS, "the beads' item id (ns.CostItems)")
end)

T.case("R3: the standing a pattern asks (PolestarRep); none there: Pattern Needs No Reputation (vendor patterns only)", function()
	local w = World(Plan({ rep = { faction = 529, standing = 6 } }))
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	local led = Section(w.d, "Spell " .. BAG, "Step 3 of 3")
	local need = Find(led, "Standing Needed")
	T.eq(need and need.right, "Honored", "Honored")
	T.eq(need.sub, "Argent Dawn", "with Argent Dawn")
	T.ok(not Find(led, "Pattern Needs No Reputation"), "no 'needs no reputation' row beside it")
	w = World(Plan({ rep = { faction = 2747 } }))
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	led = Section(w.d, "Spell " .. BAG, "Step 3 of 3")
	T.eq(Find(led, "Standing Needed"), nil, "a gated item with no standing (never in today's data): the row left out")
	T.eq(Find(led, "Pattern Needs No Reputation"), nil, "and never 'needs no reputation' for a gated item")
	T.ok(not w.d:Has("Open"), "no Open (the verb in every locale) anywhere")
	local learn = StepRow(w.d, "295-300").sub
	T.ok(not learn:find("Faction 2747 ", 1, true), "the step's sub names no standing it doesn't know: " .. learn)
end)

-- (DDS-14 D6: the "no Open" checks must catch the iteration-1 wording, "Needs <faction> Open" on the step's sub
-- line and "Standing Needed: Open" in its ledger, in any language. L["Open"] read as a German player sees it.)
T.case("no Open in any language: a gated pattern with no standing, L['Open'] = 'Öffnen'", function()
	local w = World(Plan({ rep = { faction = 2747 } }))
	local L = w.ns.L
	local was = rawget(L, "Open")
	rawset(L, "Open", "Öffnen")
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	local all = table.concat(w.d:Texts(), "\n")
	rawset(L, "Open", was)
	T.ok(not all:find("Öffnen", 1, true), "no Öffnen anywhere (the verb, as every locale reads L['Open'])")
	T.ok(not all:find("%f[%a]Open%f[%A]"), "no Open anywhere")
	T.ok(not all:find("Faction 2747", 1, true), "the faction not named with a standing nobody knows")
	-- (The scan itself sees what iteration 1 drew: its row and its sub line.)
	local d = PG.NewDoc()
	d:Row({ left = "270-295  Spell", sub = "About 69 Crafts · Needs Faction 2747 Öffnen" })
	d:Row({ left = "Standing Needed", right = "Öffnen" })
	local v1 = table.concat(d:Texts(), "\n")
	T.ok(v1:find("Öffnen", 1, true) ~= nil, "the scan catches iteration 1's sub line and row")
end)

-- (DDS-15 P3-2: the card's head is the current step; with its recipe in an earlier step too, a press on it shows
-- the current step's ledger, never the earlier, finished one's.)
T.case("the card's head: a recipe in two steps, the card on the later one: its own ledger", function()
	local p = Plan()
	p.skill = 275
	local w = World(p)
	local tops = 0
	w.ns.Window = { Showing = function() return true end, Mode = function() return "expanded" end, DetailTop = function() tops = tops + 1 end }
	w.ns.Pages = { MissingDetail = function() end, Cost = function() end }
	w.Draw()
	local head
	for _, e in ipairs(w.d.items) do
		if e.kind == "row" and e.left == "Spell " .. CUFFS and e.onClick then head = e break end
	end
	T.ok(head ~= nil, "the card's head row")
	head.onClick()
	local d = PG.NewDoc()
	w.RP.Detail(d)
	local led = Section(d, "Spell " .. CUFFS)
	T.ok(#led > 1, "a ledger in the detail column")
	T.eq(led[1].sub, "Skill 270-295", "the current step's (270-295), not the finished 252-270")
	T.eq(Find(led, "Crafts").right, "About 93", "its own crafts")
end)

-- ---- the real engine and data --------------------------------------------------------------------
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("real data: the Mooncloth Reagent Bag at 295-300 takes about 69 crafts, 1 in 30 at 299", function()
	local w = RW.World{ line = 197, skill = 295, max = 300 }
	local guide = w.RD.Refresh(w.RD.Build(197))
	local r = guide.recipes[BAG]
	T.ok(r ~= nil, "the Bag in the guide")
	T.eq(r.yellow, 270, "yellow 270 (SkillLineAbility 55547)")
	T.eq(r.grey, 300, "gray 300")
	T.eq(w.Guide.Crafts(r, 295, 300), 69, "69 crafts for 295-300")
	local p = w.Guide.Chance(r, 299) * (r.ups or 1)
	T.ok(math.abs(1 / p - 30) < 1e-9, "1 in 30 at 299")
	local cuffs = guide.recipes[CUFFS]
	T.eq(w.Guide.Crafts(cuffs, 252, 295), 133, "Runecloth Cuffs 252-295: 133 (DDS-07's calculation)")
end)

T.case("real data: the repaired data prices 254134 in beads, never gold (DDS-07's rows, batch 20261220-222224-812760)", function()
	local w = RW.World{ line = 197, skill = 295, max = 300 }
	local ns = w.ns
	T.eq(ns.RecipeVendorCosts and ns.RecipeVendorCosts[254134] and ns.RecipeVendorCosts[254134][256629], "10 Deadwood Tribal Beads",
		"the data's row for 254134 at Dala Fairmaw")
	T.eq(ns.CostItems and ns.CostItems["Deadwood Tribal Beads"], BEADS, "the beads' name is known (EGLink.lua)")
	local copper, who, words = w.RD.PatternPrice(254134, { 256629 })
	T.ok(copper == nil and who == nil, "no gold price")
	T.eq(words, "10 Deadwood Tribal Beads", "the words: the page names the beads, never No price")
	PG.Load(ns, "WindowPreview.lua")
	PG.Load(ns, "RoutePage.lua")
	local oc = ns.RoutePage.OtherCost({ how = "vendor", item = 254134, npcs = { 256629 } })
	T.eq(oc and oc.amount, 10, "the other cost: 10")
	T.eq(oc and oc.item, BEADS, "of the beads")
end)

T.case("real data: Pattern: Dawn Treaders asks Argent Dawn Honored (PolestarRep)", function()
	local w = RW.World{ line = 165, skill = 285, max = 300 }
	local rep = w.ns.PolestarRep and w.ns.PolestarRep[19328]
	T.ok(type(rep) == "table", "a standing for 19328")
	T.eq(rep[1], 529, "Argent Dawn")
	T.eq(rep[2], 6, "Honored (1-based)")
end)

T.case("real engine: each step's all.costOf sums to its all.cost (RoutePlan, the Tailoring route)", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.PriceAll(100)
	local plan = w.Route.Solve(197)
	local n = 0
	for _, st in ipairs(plan.steps) do
		if st.all and st.spell then
			local sum = 0
			for _, c in pairs(st.all.costOf or {}) do sum = sum + c end
			T.ok(math.abs(sum - (st.all.cost or 0)) < 1e-6, ("step %d-%d: costOf %s = cost %s"):format(st.from, st.to, sum, tostring(st.all.cost)))
			n = n + 1
		end
	end
	T.ok(n > 5, "every step checked (" .. n .. ")")
end)

-- Doc.lua's held slots and kept rows as they reckon (D:Pin, D:Spot, D:Room, D:Keep, and Finish's part of it: Land),
-- on the recording doc: each item 20 tall, a view of 100. (The arithmetic is Doc's, and test_route_held has the real
-- one; here it shows the page calls it at the right places.)
local function HeldDoc()
	local d = PG.NewDoc()
	d.scrollY, d.rooms, d.gapY = 0, {}, 0
	d.Keep = function(self, spot)
		local y, keep = self:Y(), self.keep
		if keep and keep.spot == spot then keep.want = y - keep.o end
		return function()
			local pin = self.pin
			if pin and pin.holds and pin.holds() then return end
			self.pin = nil
			self.keep = { spot = spot, o = y - self.scrollY }
		end
	end
	d.Land = function(self)
		local keep = self.keep
		self.keep = nil
		if keep and keep.want then self.scrollY = math.max(0, math.min(keep.want, self:Y() - 100)) end
	end
	local begin = d.Begin
	d.Begin = function(self) self.gapY = 0 return begin(self) end
	d.Y = function(self, n) return (n or #self.items) * 20 + self.gapY end
	d.Spot = function(self, key)
		self.at = self.at or {}
		local y = self:Y()
		self.at[key] = y
		local pin = self.pin
		if not (pin and pin.key == key) then return end
		local want = y - pin.o
		if want < 0 then pin.room, pin.redo, want = (pin.room or 0) - want, true, 0 end
		pin.want = want
		self.scrollY = want
	end
	d.Pin = function(self, key, holds)
		local y = self.at and self.at[key]
		if y then self.pin = { key = key, o = y - self.scrollY, holds = holds } end
	end
	d.Room = function(self, key)
		local pin = self.pin
		if not (pin and pin.key == key) then return end
		self.rooms[#self.rooms + 1] = key
		self.gapY = self.gapY + (pin.room or 0)
	end
	d.Unpin = function(self) self.pin = nil end
	d.Redo = function(self)
		local pin = self.pin
		if pin and pin.redo then pin.redo = nil return true end
		return false
	end
	return d
end
local function ItemAt(d, e) for i, x in ipairs(d.items) do if x == e then return i end end end

-- (The ruling of 2026-12-21: no layout puts room above the page for a picked step. The row stays where it was as far as the
-- page scrolls, else it moves up. FAILS on ed351bd4: a held slot, with room above.)
T.case("a pressed step: in place as far as the page scrolls, never room above; pressed again, still the pick", function()
	local w = World(Plan())
	w.NewDoc = HeldDoc
	w.Draw()
	local function Press(range)
		StepRow(w.d, range).onClick()
		w.d:Land()
	end
	local function ScreenY(range) return w.d:Y(ItemAt(w.d, StepRow(w.d, range)) - 1) - w.d.scrollY end
	local function NoRoom(what)
		T.eq(w.d.pin, nil, what .. ": no slot held")
		T.eq(w.d.gapY, 0, what .. ": no room above the page")
		T.eq(#w.d.rooms, 0, what .. ": none asked for")
	end
	local function Bag(what)
		T.eq(StepRow(w.d, "295-300").marked, true, what .. ": step 3 is the pick")
		T.ok(#Section(w.d, "Spell " .. BAG, "Step 3 of 3") > 1, what .. ": its ledger under it")
		T.eq(#Section(w.d, "Spell " .. CUFFS, "Step 2 of 3"), 0, what .. ": step 2's ledger gone")
	end
	-- (Step 2 picked at the page's top: its ledger opens under it, nothing above it changes.)
	local was = ScreenY("270-295")
	Press("270-295")
	T.ok(#Section(w.d, "Spell " .. CUFFS, "Step 2 of 3") > 1, "step 2's ledger under its row")
	T.eq(ScreenY("270-295"), was, "step 2 in place")
	NoRoom("step 2")
	-- (How much goes from above step 3 when it is picked: step 2's ledger.)
	local ledger = (ItemAt(w.d, StepRow(w.d, "295-300")) - ItemAt(w.d, StepRow(w.d, "270-295")) - 1) * 20
	T.ok(ledger > 0, "(" .. ledger .. " tall)")
	-- At the page's top there is nothing to scroll back: step 3 moves up by it.
	was = ScreenY("295-300")
	Press("295-300")
	NoRoom("step 3 at the top")
	Bag("step 3 at the top")
	T.eq(w.d.scrollY, 0, "still at the top")
	T.eq(ScreenY("295-300"), was - ledger, "the row moved up by step 2's ledger")
	-- Pressed again and again: the same pick, nothing moves.
	was = ScreenY("295-300")
	for i = 1, 3 do
		Press("295-300")
		Bag("press " .. i)
		NoRoom("press " .. i)
		T.eq(ScreenY("295-300"), was, "press " .. i .. ": the row in place")
	end
	-- Scrolled further than that ledger is tall: step 3 stays exactly where it was on screen.
	Press("270-295")
	w.d.scrollY = ledger + 40
	was = ScreenY("295-300")
	Press("295-300")
	Bag("step 3, scrolled")
	NoRoom("step 3, scrolled")
	T.eq(ScreenY("295-300"), was, "scrolled: the row in place")
	T.eq(w.d.scrollY, 40, "the page scrolled back by step 2's ledger")
	-- A Switch still on its way keeps its held slot when a step is picked meanwhile; once its route is in, not.
	local redraw = w.ctx.redraw
	w.ctx.redraw = function() end
	local function OnItsWay()
		local s = w.d.state.switched
		return s ~= nil and not s.to
	end
	w.d.pin, w.d.state.switched = { key = "switch", o = 0, holds = OnItsWay }, { line = 197 }
	StepRow(w.d, "270-295").onClick()
	T.eq(w.d.pin and w.d.pin.key, "switch", "a Switch on its way: its slot still held")
	T.eq(w.d.keep, nil, "and the step's row not kept")
	w.d.state.switched.to = {}
	StepRow(w.d, "270-295").onClick()
	T.eq(w.d.pin, nil, "its route in: the slot let go")
	T.eq(w.d.keep and w.d.keep.spot, "step:" .. CUFFS .. ":270", "the pressed row kept, by its spell and first skill")
	w.d.state.switched, w.ctx.redraw = nil, redraw
	-- (Off: neither.)
	w.SET.newLayout = false
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	T.eq(w.d.pin, nil, "off: no step pinned")
	T.eq(w.d.keep, nil, "nor kept")
end)

-- (The owner's checklist, 2026-12-21: "Cured Heavy Hide", "Make with Cured Heavy Hide". Item 4236 and its recipe 3818
-- share the name. FAILS while the recipe is named all the same.)
T.case("Still to Make: a recipe named as its item isn't said again; another name, or how to learn it, is", function()
	local p = Plan()
	p.mode = "gather"
	p.toMake = { { item = 4236, count = 4, spell = 3818 }, { item = 4237, count = 2, spell = 3819, learn = { how = "trainer" } },
		{ item = 4238, count = 1, spell = 3820 } }
	local w = World(p)
	local function Item(id) return PG.Plain((w.ns.Doc.ItemName(id))) end
	w.ns.SpellName = function(id) return (id == 3818 and Item(4236)) or (id == 3819 and Item(4237)) or ("Spell " .. id) end
	w.ns.Doc.ItemName = (function(real) return function(...) local n, i = real(...) return "|cffffffff" .. n .. "|r", i end end)(w.ns.Doc.ItemName)
	w.Draw()
	local a, b, c = w.d:Find(Item(4236)), w.d:Find(Item(4237)), w.d:Find(Item(4238))
	T.ok(a and b and c, "the three rows")
	T.eq(a.right, "4", "its count")
	T.eq(a.sub, nil, "the same name: nothing under it")
	T.eq(b.sub, "Learn at Trainer", "still to learn: how, alone")
	T.eq(c.sub, "Make with Spell 3820", "another name: said")
end)

T.case("expanded window: a pick shows the detail column from its top (Window.DetailTop); compact: never", function()
	local w = World(Plan())
	local tops, mode = 0, "expanded"
	w.ns.Window = { Showing = function() return true end, Mode = function() return mode end, DetailTop = function() tops = tops + 1 end,
		SetDetails = function() error("no SetDetails in the preview") end }
	w.Draw()
	StepRow(w.d, "295-300").onClick()
	T.eq(tops, 1, "expanded: the detail column from its top")
	mode = "compact"
	StepRow(w.d, "270-295").onClick()
	T.eq(tops, 1, "compact: no detail column, nothing scrolled")
end)

return T.done()
