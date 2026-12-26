-- The Route tab's page (RoutePage.lua) as the player reads it: the step card, the step list, the
-- totals, the price state, the specialization pick and every profession's next step, drawn from
-- fixture plans in RoutePlan.lua's shape (mocks_page.lua) and, last, from the real route engine on
-- the real First Aid data (mocks_route.lua). The text rules (PLAN-FINAL section 5, C#10/C#12/C#18):
--   every money amount says its scale (per Craft, Total, per Skill Point, to N) in its label or
--   the column heading over it; amounts alone on the right, 12 characters at most, never negative;
--   "About 12" unless every point is orange; an unpriced or old material is named, never priced;
--   "Estimate" with Check Prices (Auction House open) or the prices' age (shut), and in the name of
--   every amount with an Auction House price in it (owner, 2026-12-21), checked or not; "Exact" only
--   when exact and without one; Cheaper Route Saves with Switch; the spec pick in two presses; no "you"/"your".
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
-- luacheck: globals C_QuestLog C_TradeSkillUI
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local DAY = 86400

-- A namespace with the real locale service and money text, Doc's helpers, and the stand-ins the
-- page asks of the rest of the plugin.
local function World(plans, o)
	o = o or {}
	local ns = { ok = true, state = { mode = "win", line = 197, skill = 150, max = 150, linked = o.linked or false } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Get = function() return nil end
	ns.Changed = function() end
	ns.Tips = { LineName = function(line) return line == 164 and "Blacksmithing" or "Tailoring" end }
	local w = { checked = nil, went = nil, ages = o.ages or {} }
	ns.Calc = {
		Money = function(c) return ns.Text.Money(c) end,
		Vendor = function() return nil end,
		PriceInfo = function(id) return { price = 100, age = w.ages[id] or o.age or 3600, grade = "fresh" } end,
		PlanCost = function(id, n)
			if o.priced and o.priced[id] then return o.priced[id] * n, false, "fresh", o.how or "auction" end
			return nil, false, "none"
		end,
	}
	ns.Where = {
		Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = function(name) w.went = name return true end,
		KnownSet = function() return o.known or {} end,
	}
	ns.Store = { Count = function(id) return { bags = (o.bags and o.bags[id]) or 0 } end }
	ns.Prices = {
		CanCheck = function() return o.ahOpen == true end,
		Checking = function() return nil end,
		Check = function(ids, cb) w.checked = ids w.cb = cb return true end,
	}
	w.R = PG.Route(ns, plans)
	PG.Load(ns, "RoutePage.lua")
	w.ns, w.RP = ns, ns.RoutePage
	function w.Draw(line)
		local d = PG.NewDoc()
		local ctx = {}
		ctx.redraw = function()
			d:Begin()
			w.RP.Draw(d, ctx, line or 197)
		end
		ctx.redraw()
		w.d = d
		return d
	end
	function w.Money(c) return PG.Plain(ns.Text.Money(c)) end
	return w
end

-- The scale rule over a whole page: every row with money on its right says per Craft / Total /
-- per Skill Point / "to N" in its left label, or stands under a column heading that does ("Total
-- Cost"); a one-off fee (Learn at Trainer, Train Expert, Capped at 150) is the price of that one
-- visit. No right side over 12 characters, none negative.
local SCALE = { "per Craft", "per Skill Point", " to %d+", "^Total ", "^Known Total ", "^Known Purchase Cost", "^Known Purchase Estimate", "^Still to Buy",
	"^Gathered %(Saves%)", "^Bought Earlier", "^Owned, Origin Unknown", "^From Disenchanting %(Estimate%)" }
-- (Owned materials taken off Total Purchase Cost, by origin: the only amounts said with a minus, 2026-12-15.)
local TAKEN = { "^Gathered %(Saves%)", "^Bought Earlier", "^Owned, Origin Unknown" }
local function Taken(left)
	for _, word in ipairs(TAKEN) do if left and left:find(word) then return true end end
	return false
end
local FEE = { "^Learn", "^Train ", "^Buy ", "^Capped at", "^Quest" }
local function IsMoney(s) return s and (s:match("%d+g") or s:match("%d+s") or s:match("%d+c")) ~= nil end
local function Rules(d, what)
	local column = false
	for _, e in ipairs(d.items) do
		if e.kind == "heading" then column = false end
		if e.kind == "row" then
			if e.right == "Total Cost" then column = true end
			if e.right then
				local taken = Taken(e.left)
				T.ok(#e.right <= (taken and 13 or 12), what .. ": right side '" .. e.right .. "' is 12 characters at most (a minus besides)")
				T.ok(e.right:sub(1, 1) ~= "-" or taken, what .. ": no negative amount on the right but what is taken off ('" .. e.right .. "')")
			end
			if IsMoney(e.right) then
				local said = false
				for _, word in ipairs(SCALE) do if e.left:find(word) then said = true end end
				for _, word in ipairs(FEE) do if e.left:find(word) then said = true end end
				if column and (e.left:match("^%d+%-%d+") or e.left:match("%s%s%d+$")) then said = true end
				T.ok(said, what .. ": the amount of '" .. e.left .. "' says its scale")
			end
		end
	end
	for _, text in ipairs(d:Texts()) do
		local low = " " .. text:lower():gsub("[^%a']", " ") .. " "
		T.ok(not low:find(" you ") and not low:find(" your ") and not low:find(" you're "), what .. ": no you/your in '" .. text .. "'")
	end
end

T.case("the step card: recipe, step, crafts, learn, gate, materials and money with their scale", function()
	local w = World({ [197] = PG.Plan() }, { ahOpen = true })
	local d = w.Draw()
	local title = d:Find("Spell 3839")
	T.ok(title, "the step's recipe heads the card")
	T.eq(title.right, "Step 1 of 2", "Step 1 of 2 (the gap row is no step)")
	T.eq(title.sub, "Skill 150-165", "its skill range under it")
	T.eq(d:Find("Crafts").right, "About 12", "a step with yellow or green points: About 12")
	local learn = d:Find("Learn at Trainer")
	T.ok(learn and learn.right == w.Money(5500), "Learn at Trainer with its fee")
	T.eq(learn.sub, "Tepa, Thunder Bluff", "who teaches it and where")
	d:Click("Go")
	T.eq(w.went, "Tepa", "Go: a waypoint to the trainer")
	local gate = d:Find("Capped at 150")
	T.ok(gate and gate.leftInk == "WARN" and gate.sub:find("Train Expert", 1, true), "the rank cap, in the warning ink, with the rank to train")
	T.ok(gate and gate.sub:find("Skill 125 (Minimum Level 20)", 1, true),
		"the cap card says what the rank asks: Skill 125 (Minimum Level 20) (" .. tostring(gate and gate.sub) .. ")")
	T.ok(d:Has("Total Materials"), "the materials heading says Total")
	local mat = d:Find("Item 4306")
	T.eq(mat.right, "8/36", "a material: held / needed on the right")
	T.eq(mat.sub, "3 per Craft", "what one craft takes, under it")
	T.eq(d:Find("Cost per Craft").right, w.Money(4500), "Cost per Craft")
	-- (2026-12-15, owner: Total Purchase Cost is every material the step uses, bought; Still to Buy
	-- under it while owned materials take some off. Materials and training apart, 2026-12-14.)
	T.eq(d:Find("Total Purchase Cost").right, w.Money(54000), "Total Purchase Cost: every material, bought")
	T.eq(d:Find("Still to Buy").right, w.Money(40000), "Still to Buy (it differs)")
	T.ok(not d:Has("in All") and not d:Find("Total Cost") and not d:Find("Total Material Cost")
		and not d:Find("With Owned Materials"), "the old names are gone")
	-- (Training: the recipe's trainer fee 5500 and the Expert rank's 10000, after a gap.)
	T.eq(d:Find("Total Training Cost").right, w.Money(15500), "Total Training Cost: the recipe and the rank")
	local mi, ti
	for i, r in ipairs(d.items) do
		if r.kind == "row" and r.left == "Still to Buy" then mi = i end
		if r.kind == "row" and r.left == "Total Training Cost" then ti = i end
	end
	T.ok(mi and ti and ti > mi, "training under the materials")
	T.eq(d:Find("Cost per Skill Point").right, w.Money(3600), "Cost per Skill Point")
	T.ok(not d:Has("Profit") and not d:Has("Sells"), "no sale or profit on the route page")
	Rules(d, "card")
end)

-- Review: a rank learned from a book (Cooking, First Aid Expert) says Learn, on the card as on the
-- step list, never Train.
T.case("review: a book rank's cap gate says Learn, not Train", function()
	local plan = PG.Plan()
	plan.steps[1].gate.rank.kind = "book"
	local w = World({ [197] = plan }, { ahOpen = true })
	local d = w.Draw()
	local gate = d:Find("Capped at 150")
	T.ok(gate, "the cap gate")
	T.ok(not gate.sub:find("^Train"), "the card's sub does not start with Train: " .. tostring(gate.sub))
	T.ok(gate.sub:find("^Learn Expert"), "it says Learn Expert")
end)

T.case("crafts: 12 only when every point is orange", function()
	local w = World({ [197] = PG.Plan({ sure = true }) })
	T.eq(w.Draw():Find("Crafts").right, "12", "every point orange: 12")
end)

T.case("Estimate with Check Prices at the Auction House; a press reads the step's materials", function()
	local w = World({ [197] = PG.Plan() }, { ahOpen = true })
	local d = w.Draw()
	local est = d:Find("Estimate")
	T.ok(est and est.right == "Check Prices" and est.leftInk == "WARN", "Estimate · Check Prices, in the warning ink")
	est.onClick()
	T.ok(w.checked and #w.checked == 2 and w.checked[1] == 4306 and w.checked[2] == 2321, "Check Prices reads the step's two materials")
	T.ok(not d:Line1("Exact"), "no Exact while it is an estimate")
end)

T.case("Estimate with the prices' age while the Auction House is shut", function()
	local w = World({ [197] = PG.Plan() }, { age = 2 * DAY + 5 })
	local d = w.Draw()
	T.ok(d:Line1("Estimate · Prices 2 Days Old"), "Estimate · Prices 2 Days Old")
	T.ok(not d:Find("Estimate"), "no Check Prices row with the Auction House shut")
	w = World({ [197] = PG.Plan() }, { age = 3600 })
	T.ok(w.Draw():Line1("Estimate · Prices Under a Day Old"), "an hour old: Under a Day Old")
end)

T.case("Exact only when every cost is", function()
	local w = World({ [197] = PG.Plan({ exact = true }) }, { ahOpen = true })
	local d = w.Draw()
	local exact = d:Line1("Exact")
	T.ok(exact and exact.text == "Exact", "Exact")
	T.ok(not d:Has("Estimate"), "and no Estimate")
end)

-- ---- every amount with an Auction House price in it says Estimate (owner, 2026-12-21) ---------------------
-- The fixture plan with RoutePlan's flags on: all of the first step's and the route's materials from the Auction House.
local function AHPlan(o)
	local plan = PG.Plan(o)
	for i = 1, 2 do
		local st = plan.steps[i]
		st.perCraft.ah, st.all.ah, st.all.toBuyAH = true, true, true
	end
	plan.total.ah, plan.total.toBuyAH = true, true
	return plan
end
-- Every amount of a page, in order, whatever its label.
local function Amounts(d)
	local out = {}
	for _, e in ipairs(d.items) do if e.kind == "row" and IsMoney(e.right) then out[#out + 1] = e.right end end
	return table.concat(out, " ")
end

T.case("Auction House prices in the amounts: every label says Estimate, no amount moves", function()
	local w = World({ [197] = AHPlan() })
	local d = w.Draw()
	for left, copper in pairs({ ["Cost per Craft (Estimate)"] = 4500, ["Total Purchase Estimate"] = 54000,
		["Still to Buy (Estimate)"] = 40000, ["Cost per Skill Point (Estimate)"] = 3600,
		["Still to Buy to 190 (Estimate)"] = 124000, ["Total Purchase Estimate to 190"] = 138000 + 15500 }) do
		T.eq(d:Find(left) and d:Find(left).right, w.Money(copper), left)
	end
	T.eq(d:Find("Total Training Cost to 190").right, w.Money(15500), "trainers' fees alone: a cost")
	for _, left in ipairs({ "Cost per Craft", "Total Purchase Cost", "Still to Buy", "Cost per Skill Point", "Still to Buy to 190", "Total Purchase Cost to 190" }) do
		T.ok(not d:Find(left), "never the plain word: " .. left)
	end
	for _, range in ipairs({ "150-165  Spell 3839", "165-190  Spell 8762" }) do
		local row = d:Find(range)
		T.ok(row and row.sub and row.sub:find("Cost Estimate", 1, true), "the step list says it on the row: " .. tostring(row and row.sub))
	end
	T.eq(select(2, table.concat(d:Texts(), "\n"):gsub("Estimate · Prices Under a Day Old", "")), 2, "the card and the totals each say how old")
	T.eq(Amounts(d), Amounts(World({ [197] = PG.Plan() }).Draw()), "every amount as without the flags, in the same order")
	Rules(d, "estimate labels")
	-- Some of it with no price: Known, and an estimate.
	d = World({ [197] = AHPlan({ unpriced = 999 }) }).Draw()
	for _, left in ipairs({ "Known Cost per Craft (Estimate)", "Known Purchase Estimate", "Still to Buy (Known, Estimate)",
		"Still to Buy to 190 (Known, Estimate)", "Known Purchase Estimate to 190" }) do T.ok(d:Find(left), left) end
	Rules(d, "known estimate labels")
end)

T.case("vendors alone: no amount says Estimate", function()
	local w = World({ [197] = PG.Plan({ exact = true }) })
	local d = w.Draw()
	T.ok(d:Find("Total Purchase Cost") and d:Find("Total Purchase Cost to 190") and not d:Has("Estimate"), "costs, plain")
end)

T.case("everything from the Auction House held already: Still to Buy plain, the whole an estimate", function()
	local plan = AHPlan()
	plan.steps[1].all.toBuy, plan.steps[1].all.toBuyAH = 900, nil
	plan.total.toBuy, plan.total.toBuyAH = 900, nil
	plan.total.owned = { gathered = 8200, bought = 2476, unknown = 3324, paid = 0, unpaid = 0, gatheredAH = true, boughtAH = true, unknownAH = true }
	local w = World({ [197] = plan })
	local d = w.Draw()
	T.eq(d:Find("Still to Buy").right, w.Money(900), "what is left is a vendor's: Still to Buy")
	T.eq(d:Find("Still to Buy to 190").right, w.Money(900), "the route's too")
	T.ok(d:Find("Total Purchase Estimate") and d:Find("Total Purchase Estimate to 190"), "the whole has Auction House prices: an estimate")
	T.eq(d:Find("Gathered (Saves)").sub, "Estimate", "what gathering saves goes by them")
	T.eq(d:Find("Bought Earlier").sub, "Worth Now (Estimate)", "what the bought ones are worth")
	T.eq(d:Find("Owned, Origin Unknown").sub, "Worth Now (Estimate)", "and the unknown ones")
end)

T.case("Gather It Yourself: Estimate goes by what is still bought", function()
	local plan = AHPlan({ gather = true })
	local w = World({ [197] = plan })
	T.ok(w.Draw():Find("Still to Buy (Estimate)"), "bought on the Auction House: an estimate")
	plan.steps[1].all.toBuyAH, plan.steps[2].all.toBuyAH, plan.total.toBuyAH = nil, nil, nil
	local d = w.Draw()
	T.ok(d:Find("Still to Buy") and d:Find("Total Purchase Cost to 190") and not d:Has("Cost Estimate"),
		"the Auction House ones all gathered: a cost")
end)

T.case("right after Check Prices: an estimate, with when; Exact only without an Auction House price", function()
	local w = World({ [197] = AHPlan({ exact = true }) }, { ahOpen = true })
	w.ns.Calc.PriceInfo = function() return { price = 100, age = 190, grade = "exact" } end
	local d = w.Draw()
	local n = select(2, table.concat(d:Texts(), "\n"):gsub("Estimate · Prices Checked 3 Min Ago", ""))
	T.eq(n, 2, "Estimate · Prices Checked 3 Min Ago, under the card and under the totals")
	T.ok(not d:Line1("Exact"), "never Exact")
	T.ok(not d:Find("Estimate"), "no Check Prices row: they were just checked")
	T.ok(d:Find("Total Purchase Estimate"), "Total Purchase Estimate")
end)

T.case("quest items and savings at Auction House prices: estimates", function()
	local plan = PG.Plan({ exact = true, better = 1200 })
	plan.total.trainingAH, plan.better.ah = true, true
	plan.steps[1].perPoint, plan.steps[1].all.ah = 2500, true
	plan.steps[1].other = { spell = 3915, each = 4200, ah = true }
	plan.bring = { [plan.ranks[1]] = { { item = 8932, need = 20, have = 0, cost = 2000, ah = true }, { item = 159, need = 5, have = 0, cost = 25 } } }
	local w = World({ [197] = plan })
	local d = w.Draw()
	T.eq(d:Find("Total Training Estimate to 190").right, w.Money(15500), "the training holds quest items bought there")
	T.ok(d:Find("Total Purchase Estimate to 190"), "and the bottom line holds the training")
	T.eq(d:Find("Cheaper Route Saves (Estimate)").right, w.Money(1200), "the cheaper route's saving")
	T.ok(d:Find("Some Crafts Give No Point").sub:find(w.Money(4200) .. " per Point (Estimate)", 1, true), "the sure recipe's cost")
	local cheese, water = d:Find("Item 8932"), d:Find("Item 159")
	T.ok(cheese == nil or cheese.sub == "Estimate: " .. w.Money(2000), "a quest item from the Auction House: " .. tostring(cheese and cheese.sub))
	T.ok(water == nil or water.sub == w.Money(25), "one from a vendor: its price alone")
	T.ok(cheese and water, "both rows drawn")
end)

T.case("an unpriced material is named, never priced; the totals say Known", function()
	local w = World({ [197] = PG.Plan({ unpriced = 999 }) })
	local d = w.Draw()
	T.ok(d:Line1("No Price: Item 999"), "No Price: Item 999")
	T.eq(d:Find("Known Cost per Craft").right, w.Money(4500), "Known Cost per Craft: the known part only")
	T.eq(d:Find("Known Purchase Cost").right, w.Money(54000), "Known Purchase Cost: the known part, all bought")
	T.eq(d:Find("Still to Buy (Known Prices)").right, w.Money(40000), "Still to Buy (Known Prices): the known part still bought")
	T.ok(not d:Find("Cost per Craft") and not d:Find("Total Purchase Cost") and not d:Find("Still to Buy"),
		"no plain Cost row that would read as the whole")
	T.ok(not d:Find("Cost per Skill Point"), "no cost per point from a partial cost")
	T.eq(d:Find("Known Purchase Cost to 190").right, w.Money(138000 + 15500), "the route's total: Known Purchase Cost to 190, training in it")
	T.eq(d:Find("Still to Buy to 190 (Known Prices)").right, w.Money(124000), "and Still to Buy to 190 (Known Prices)")
	T.eq(d:Find("Item 999").right, "0/24", "the unpriced material still counts held / needed")
	Rules(d, "unpriced")
end)

T.case("a recipe used in two steps says Learn at Trainer on the first only", function()
	local plan = PG.Plan()
	local again = {}
	for k, v in pairs(plan.steps[1]) do again[k] = v end
	again.from, again.to = 190, 200
	plan.steps[1].learn = { how = "trainer" }
	again.learn = { how = "trainer" }
	plan.steps[#plan.steps + 1] = again
	local d = World({ [197] = plan }).Draw()
	local n = 0
	for _, r in ipairs(d.items) do   -- (the card's row, and the step list's subs: "from-to  name")
		if r.kind == "row" and r.left == "Learn at Trainer" then n = n + 1 end
		if r.kind == "row" and type(r.sub) == "string" and r.left:find("^%d+%-%d+") and r.sub:find("Learn at Trainer", 1, true) then n = n + 1 end
	end
	T.eq(n, 1, "one Learn at Trainer on the page for the recipe's two steps (the card's: the first is the current step)")
end)

T.case("a step with no usable price says No Price Yet, never a cost of 0", function()
	local plan = PG.Plan({ old = 998 })
	local st = plan.steps[1]
	st.perCraft.cost, st.all.cost, st.all.toBuy = 0, 0, 0
	plan.total.cost, plan.total.toBuy = 0, 0
	local w = World({ [197] = plan })
	local d = w.Draw()
	local per, all = d:Find("Cost per Craft"), d:Find("Total Purchase Cost")
	T.ok(per and per.right == "No Price Yet" and per.rightInk == "WARN", "Cost per Craft: No Price Yet, in the warning ink")
	T.ok(all and all.right == "No Price Yet", "Total Purchase Cost: No Price Yet")
	T.ok(not d:Find("Known Cost per Craft") and not d:Find("Known Purchase Cost"), "no Known Cost row reading 0")
	local tot = d:Find("Total Purchase Cost to 190")
	T.ok(tot and tot.right == "No Price Yet", "the route total: No Price Yet")
end)

T.case("a price over three days old is named, never in an amount", function()
	local w = World({ [197] = PG.Plan({ old = 998 }) })
	local d = w.Draw()
	T.ok(d:Line1("Prices Over 3 Days Old: Item 998"), "Prices Over 3 Days Old: Item 998")
	T.ok(d:Find("Known Purchase Cost"), "the step's cost is Known")
end)

-- 5.2.0: Professionally Lost's fallbacks on the page. No step to do: the learned recipes that still
-- give points. A pattern step not learned: what to craft without the pattern.
T.case("fallbacks: no step to do, and a pattern step's stand-in", function()
	local plan = PG.Plan()
	plan.steps = { { from = 150, to = 300, crafts = 0, gap = true } }
	plan.fallbacks = { { spell = 3914, chance = 1, can = 3 }, { spell = 2394, chance = 0.4, can = 0 } }
	local w = World({ [197] = plan })
	local d = w.Draw()
	T.ok(d:Find("No Recipe Gives Skill Here"), "the gap card")
	local head = d:Find("Known Recipes Still Giving Skill")
	T.ok(head and head.right == "Chance", "the list's heading, its column")
	local a, b = d:Find("Spell 3914"), d:Find("Spell 2394")
	T.ok(a and a.right == "100%" and a.sub == "Can Make 3", "a sure one first, what the bags make")
	T.ok(b and b.right == "40%" and b.sub == nil, "then the next, its chance")
	T.ok(a and a.onClick ~= nil, "a click shows the recipe (a controller stop)")
	Rules(d, "fallbacks")
	-- The end of the route: the same list under "No steps left."
	plan.steps = {}
	d = World({ [197] = plan }).Draw()
	T.ok(d:Line1("No steps left.") and d:Find("Known Recipes Still Giving Skill"), "no steps left: the list too")
	-- A pattern step: its stand-in.
	local p2 = PG.Plan()
	p2.steps[1].fallback = { spell = 3915, crafts = 12, upto = 160, learned = false }
	d = World({ [197] = p2 }).Draw()
	T.ok(d:Find("No Pattern? Or Craft"), "the stand-in's label")
	local f = d:Find("Spell 3915")
	T.ok(f and f.right == "About 12", "its crafts")
	T.eq(f and f.sub, "Until Skill 160 · Learn at Trainer", "where it goes gray, and how it's learned")
	Rules(d, "pattern fallback")
end)

T.case("5.2.0 route extras on the card: side craft, supplements, while there, dust for Enchanting", function()
	local plan = PG.Plan()
	local first = plan.steps[1]
	first.side = { spell = 3915, crafts = 3, upto = 160, rare = 13468 }
	first.supplements = { { spell = 2394, crafts = 8, points = 8.4, covers = false, learned = true },
		{ spell = 2395, crafts = 15, points = 15, covers = true, learned = false, fee = 900 } }
	plan.steps[2].side = { spell = 3916, crafts = 2, rare = 13468 }
	plan.steps[2].learn = { how = "trainer", fee = 2000, npcs = { 3004 } }
	local w = World({ [197] = plan })
	local ns = w.ns
	PG.Load(ns, "RouteExtras.lua")
	-- (The kept solve, Enchanting's wants and the map the player is on: stand-ins.)
	local guide = { recipes = { [3839] = { makes = 7000 }, [8762] = { learn = 150 } } }
	w.R.Kept = function(line) return line == 197 and { plan = plan, ctx = { guide = guide } } or nil end
	w.R.KeptLines = function() return { 197 } end
	w.R.EnchantWants = function() return { [10940] = 27 } end
	ns.Calc.Disenchant = function(item) return item == 7000 and { mats = { { itemID = 10940 } } } or nil end
	rawset(_G, "C_Map", { GetBestMapForUnit = function() return 1411 end })
	local d = w.Draw()
	local side = d:Find("Or Craft Instead")
	T.ok(side and side.leftInk == "LABEL", "the side craft's label")
	local s = d:Find("Spell 3915")
	T.ok(s and s.right == "3 Crafts" and s.sub == "Uses Item 13468 in Bags · Until Skill 160", "the side craft: crafts, the stock it uses")
	T.ok(s and s.onClick, "a click shows the recipe (a controller stop)")
	T.ok(d:Find("Extra Points From Loot in Bags"), "the supplements' label")
	local a, b = d:Find("Spell 2394"), d:Find("Spell 2395")
	T.ok(a and a.right == "8 Crafts" and a.sub == "Skill 150-158", "a supplement: crafts and the points it gives")
	T.ok(b and b.sub == "Skill 150-165 · Covers the Step · Learn at Trainer", "covering the step, from a trainer")
	T.ok(d:Find("While There"), "a far trainer: while there")
	local train = d:Find("Train")
	T.ok(train and train.sub == "Spell 8762", "the other recipe the trainer has")
	local cost = d:Find("Total Trip Cost")
	T.ok(cost and cost.right == w.Money(2000), "the gold to bring, in all")
	local dust = d:Find("Disenchant for Enchanting")
	T.ok(dust and dust.sub == "Item 10940 x27", "the dust Enchanting still needs from this gear")
	local later = d:Find("165-190  Spell 8762")
	T.ok(later and later.sub and later.sub:find("Or Craft: Spell 3916", 1, true), "a later step's side craft in the list")
	Rules(d, "route extras")
	rawset(_G, "C_Map", nil)
end)

T.case("a supplement worth under one point: its skill alone, not a range with equal ends", function()
	local plan = PG.Plan()
	plan.steps[1].supplements = { { spell = 2394, crafts = 1, points = 0.7, covers = false, learned = true },
		{ spell = 2395, crafts = 1, points = 1, covers = false, learned = true } }
	local d = World({ [197] = plan }).Draw()
	local a, b = d:Find("Spell 2394"), d:Find("Spell 2395")
	T.eq(a and a.sub, "Skill 150", "0.7 points: Skill 150")
	T.eq(b and b.sub, "Skill 150-151", "one point: Skill 150-151")
end)

-- Chance by Skill Point (New Layout's ledger), its fold open: yellow at 160, gray at 180, so 161 is 95% and each
-- point after it 5% less. The last 8 chancy points have a row each; what stands between them and "Every Craft":
-- one point is written as they are (owner's test, 2026-12-21: "Skill 161-161 · 95.0% to 95.0%"), more as a range.
T.case("Chance by Skill Point: one, two or no points between Every Craft and the listed rows", function()
	local function Rows(to)
		local plan = PG.Plan({ cap = 225 })
		plan.skill = 155
		plan.steps[1].from, plan.steps[1].to, plan.steps[2].from = 155, to, to
		local w = World({ [197] = plan })
		w.ns.Preview = { On = function() return true end }
		w.R.Kept = function() return nil end
		w.ns.Calc.RouteThresholds = function() return 140, 160, 170, 180, 1 end
		w.ns.Calc.ChanceAt = function(_, s)
			local p = s < 160 and 1 or (180 - s) / 20
			return p, p
		end
		local d = PG.NewDoc()
		d.state.fold = { ["ledger-chance"] = true }
		w.RP.Draw(d, { redraw = function() end }, 197)
		local out, byLeft = {}, {}
		for _, e in ipairs(d.items) do
			if e.kind == "row" and e.left:find("^Skill %d") and e.left:find(" · ", 1, true) then
				out[#out + 1] = e.left
				byLeft[e.left] = e
			end
		end
		return table.concat(out, "\n"), byLeft
	end
	local function Want(range, from, last)
		local out = { "Skill 155-160 · Every Craft" }
		if range then out[2] = range end
		for s = from, last do out[#out + 1] = ("Skill %d · %d%% · Crafts"):format(s, (180 - s) * 5) end
		return table.concat(out, "\n")
	end
	local got, row = Rows(170)
	T.eq(got, Want(nil, 161, 169), "one point: a row like the eight below it")
	local one = row["Skill 161 · 95% · Crafts"]
	T.eq(one and one.right, "1.1", "with its crafts, as theirs")
	T.eq((Rows(171)), Want("Skill 161-162 · 95% to 90%", 163, 170), "two points: a range")
	T.eq((Rows(169)), Want(nil, 161, 168), "none: the eight right after Every Craft")
end)

T.case("5.2.0 Cooking's fish: where it bites, or bought; the no-fish and with-fish rows", function()
	local plan = PG.Plan({ gather = true })
	plan.fishing = true
	plan.fishKnown = true   -- (Fishing known: without it nothing of fishing is said, test_routes_gates.lua)
	plan.steps[1].noFish = { spell = 2545, crafts = 9, upto = 160, learned = false }
	local w = World({ [197] = plan })
	w.ns.RouteExtras = { IsFish = function(item) return item == 4306 end,
		FishWater = function() return 40, "Westfall", 0.3 end }
	local d = w.Draw()
	T.ok(d:Find("Item 4306").sub:find("Fish 28 in Westfall", 1, true), "the fish: how many to catch, and where (36 need, 8 held)")
	T.ok(d:Find("No Fish? Or Craft"), "a recipe without fish")
	local nf = d:Find("Spell 2545")
	T.ok(nf and nf.right == "About 9" and nf.sub == "Until Skill 160 · Learn at Trainer", "its crafts, where it goes gray")
	plan.fishing = false
	plan.steps[1].noFish = nil
	plan.steps[1].withFish = { spell = 2546, crafts = 4, learned = true }
	d = w.Draw()
	T.ok(d:Find("Item 4306").sub:find("Buy or Fish", 1, true), "fish not planned: buy or fish")
	T.ok(d:Find("With Fishing: Or Craft") and d:Find("Spell 2546"), "the fish recipe beside the step")
	Rules(d, "fish")
end)

T.case("5.2.0 changed because: the professions behind a step, and what each gives it", function()
	local plan = PG.Plan()
	plan.steps[1].cause = { lines = { 164, 333 }, items = { { item = 2840, line = 164, kind = "make" } } }
	plan.steps[2].cause = { lines = { 164 }, items = {} }
	local d = World({ [197] = plan }).Draw()
	local row = d:Find("Changed by Blacksmithing, Tailoring")
	T.ok(row, "the card names them")
	T.eq(row and row.sub, "Blacksmithing Makes Item 2840 · Its Gear Disenchants for Enchanting", "what each gives the step")
	local later = d:Find("165-190  Spell 8762")
	T.ok(later.sub and later.sub:find("Changed by Blacksmithing", 1, true), "a later step says it in the list")
	Rules(d, "changed because")
end)

T.case("5.2.0 a pattern in the bank or the mailbox: Take Pattern; a material short in the bags, in the bank", function()
	local plan = PG.Plan()
	plan.steps[1].learn = { how = "vendor", fee = 5500, npcs = { 3004 }, item = 7114 }
	plan.steps[1].gate = nil
	local w = World({ [197] = plan })
	local held = { [7114] = { bank = 1 }, [4306] = { bags = 2, bank = 30 } }
	local open, fetched = false, nil
	w.ns.Store = { Count = function(id) local h = held[id] or {} return { bags = h.bags or 0, bank = h.bank or 0, mail = h.mail or 0 } end,
		BankOpen = function() return open end, MailOpen = function() return false end,
		Fetch = function(item) fetched = item return "bank" end }
	local d = w.Draw()
	local learn = d:Find("Learn Pattern")
	T.ok(learn and learn.sub == "In Bank" and learn.right == nil, "bought already: in the bank, no price")
	local shown
	T.ok(learn and type(learn.tip) == "function", "the learn row has the pattern's tooltip")
	if learn and learn.tip then learn.tip({ SetItemByID = function(_, id) shown = id end }) end
	T.eq(shown, 7114, "its tooltip is the pattern item's own (its learn skill)")
	local take = d:Button("Take Pattern")
	T.ok(take and take.off, "Take Pattern, off with the bank shut")
	T.eq(d:Button("Go"), nil, "no trip to the vendor")
	open = true
	d = w.Draw()
	take = d:Button("Take Pattern")
	T.ok(take and not take.off, "the bank open: on")
	take.onClick()
	T.eq(fetched, 7114, "takes the pattern")
	T.ok(d:Find("Item 4306").sub:find("In Bank 30", 1, true), "a material short in the bags: what the bank holds")
	held[7114] = { mail = 1 }
	d = w.Draw()
	T.eq(d:Find("Learn Pattern").sub, "In Mail", "in the mailbox")
	Rules(d, "fetch")
end)

-- Owner report 2026-12-17: step 1's pattern sat in the bank ("Learn Pattern / In Bank", a grayed Take
-- Pattern) and nothing said to go to the bank. Now a Go to Bank stop comes first, naming what to take
-- (the pattern, the materials the bags are short) and the nearest banker of the character's side.
T.case("a pattern and materials in the bank: Go to Bank before the step, the nearest banker, a Go button", function()
	local plan = PG.Plan()
	plan.steps[1].learn = { how = "vendor", fee = 5500, npcs = { 3004 }, item = 7114 }
	plan.steps[1].gate = nil
	local w = World({ [197] = plan })
	local held = { [7114] = { bank = 1 }, [4306] = { bags = 2, bank = 30 } }
	w.ns.Store = { Count = function(id) local h = held[id] or {} return { bags = h.bags or 0, bank = h.bank or 0, mail = h.mail or 0 } end,
		BankOpen = function() return false end, MailOpen = function() return false end }
	w.ns.Faction = function() return "A" end
	w.ns.Banks = { 2460, 3309 }
	w.ns.Npcs = { [2460] = { "Barnum Stonemantle", "A" }, [3309] = { "Karus", "H" } }
	local asked
	w.ns.Where.Nearest = function(ids)
		if ids[1] ~= 3004 then asked = ids end
		if ids[1] == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 }, 3004 end
		return "Barnum Stonemantle", { zone = "Ironforge", mapID = 1455, x = 35, y = 58.4 }, ids[1]
	end
	local d = w.Draw()
	local bank = d:Find("Go to Bank")
	T.ok(bank, "a Go to Bank row")
	local order = {}
	for i, e in ipairs(d.items) do if e.kind == "row" then order[e.left] = order[e.left] or i end end
	T.ok(bank and order["Go to Bank"] < order["Learn Pattern"], "before the step's Learn Pattern")
	T.ok(bank and bank.sub:find("Item 7114", 1, true), "takes the pattern: " .. tostring(bank and bank.sub))
	T.ok(bank and bank.sub:find("Item 4306", 1, true), "and the material short in the bags")
	T.ok(bank and bank.sub:find("Barnum Stonemantle, Ironforge", 1, true), "the nearest banker")
	T.ok(asked and #asked == 1 and asked[1] == 2460, "of the character's side only")
	local go
	for _, e in ipairs(d.items) do if e.kind == "button" and e.text == "Go" then go = e break end end
	T.ok(go, "a Go button")
	go.onClick()
	T.eq(w.went, "Barnum Stonemantle", "to the banker")
	held = { [7114] = { mail = 1 }, [4306] = { bags = 99 } }
	d = w.Draw()
	T.eq(d:Find("Go to Bank"), nil, "nothing in the bank: no bank stop")
	T.ok(d:Find("Go to Mailbox") and d:Find("Go to Mailbox").sub:find("Item 7114", 1, true), "the mail's: Go to Mailbox")
end)

-- C1, C3 (2026-12-18): what a tool made first and a part still to make take is in the bank stop too, each
-- item once, at the step's whole need less the bags: the bank first, then the mail.
local function StockPage(stock, edit)
	local plan = PG.Plan()
	local st = plan.steps[1]
	st.learn, st.gate = nil, nil
	edit(st)
	local w = World({ [197] = plan })
	w.ns.Store = { Count = function(id)
		local h = stock[id] or {}
		return { bags = h.bags or 0, bank = h.bank or 0, mail = h.mail or 0 }
	end, BankOpen = function() return false end, MailOpen = function() return false end }
	local d = w.Draw()
	local bank, mail = d:Find("Go to Bank"), d:Find("Go to Mailbox")
	return bank and bank.sub or "", mail and mail.sub or "", d
end
local function Times(text, word)
	local n, at = 0, 1
	while true do
		local a, b = text:find(word, at, true)
		if not a then return n end
		n, at = n + 1, b + 1
	end
end
-- (The step's own materials in the bags: only the case's item is short.)
local function RodStep(st)
	st.tools = { { kind = "make", key = 373, item = 6218, spell = 7421, mats = { { 6217, 1, 1 }, { 247786, 1, 1 } } } }
	st.all.need[6217], st.all.have[6217], st.all.need[247786], st.all.have[247786] = 1, 1, 1, 1
end
local function Full(extra)
	local out = { [4306] = { bags = 99 }, [2321] = { bags = 99 }, [247786] = { bags = 1 } }
	for id, h in pairs(extra) do out[id] = h end
	return out
end

T.case("C1: a tool's Copper Rod only in the bank, or only in the mail: the stop names it", function()
	local bank, mail, d = StockPage(Full({ [6217] = { bank = 1 } }), RodStep)
	T.eq(Times(bank, "Item 6217"), 1, "Go to Bank names the Copper Rod once: " .. bank)
	T.eq(mail, "", "no mailbox stop")
	T.ok(not (bank .. mail):find("Item 6218", 1, true), "never the Runed Copper Rod it makes")
	Rules(d, "tool material in the bank")
	bank, mail = StockPage(Full({ [6217] = { mail = 1 } }), RodStep)
	T.eq(bank, "", "no bank stop")
	T.eq(Times(mail, "Item 6217"), 1, "Go to Mailbox names it once: " .. mail)
	bank, mail = StockPage(Full({ [6217] = { bags = 1, bank = 5 } }), RodStep)
	T.eq(bank .. mail, "", "in the bags: no stop")
end)

T.case("C1: Silk Cloth for a bolt still to make: bags, then bank, then mail", function()
	local function BoltStep(st)
		st.perCraft.mats = { { 4305, 1 } }
		st.all.need, st.all.have = { [4305] = 4, [4306] = 16 }, { [4305] = 0, [4306] = 16 }
		st.all.make = { [4305] = 4 }
	end
	local bank, mail = StockPage({ [4306] = { bags = 3, bank = 4, mail = 20 } }, BoltStep)
	T.ok(bank:find("Item 4306 x4", 1, true), "4 from the bank: " .. bank)
	T.ok(mail:find("Item 4306 x9", 1, true), "the other 9 from the mail: " .. mail)
	T.ok(not (bank .. mail):find("Item 4305", 1, true), "the bolt itself is made, not fetched")
end)

T.case("C3: an item the step and its tool share: one bank entry for all of it", function()
	local bank, mail = StockPage({ [2840] = { bags = 4, bank = 12 } }, function(st)
		st.perCraft.mats = { { 2840, 1 } }
		st.all.need, st.all.have = { [2840] = 16 }, { [2840] = 16 }
		st.tools = { { kind = "make", key = 14, item = 6219, spell = 7430, mats = { { 2840, 6, 6 } } } }
	end)
	T.eq(Times(bank, "Item 2840"), 1, "named once")
	T.ok(bank:find("Item 2840 x12", 1, true), "10 and 6 less the 4 in the bags: " .. bank)
	T.eq(mail, "", "no mailbox stop")
end)

T.case("5.2.0 keep for later and skill-ups: on the card and in the list", function()
	local plan = PG.Plan()
	plan.steps[1].keep = { count = 12, spells = { 2546 } }
	plan.steps[1].ups = 5
	local w = World({ [197] = plan })
	local d = w.Draw()
	local keep = d:Find("Keep 12 for Later")
	T.ok(keep and type(keep.sub) == "string" and keep.sub ~= "", "Keep 12 for Later, naming the recipe")
	T.eq(d:Find("Crafts").sub, "5 for Skill-Ups", "how many crafts give points")
	Rules(d, "keep")
end)

T.case("5.2.0 the route's switches on the page: one press each", function()
	local w = World({ [197] = PG.Plan(), [185] = PG.Plan() })
	local set = { routeEnchant = true }
	w.ns.Get = function(k) return set[k] end
	w.ns.Set = function(k, v) set[k] = v return true end
	local d = w.Draw()
	T.ok(d:Find("Route Switches"), "the heading")
	local g = d:Find("Gather It Yourself")
	T.eq(g and g.right, "Off", "Gather It Yourself: off")
	T.eq(d:Find("Plan for Enchanting").right, "On", "Plan for Enchanting: on")
	T.eq(d:Find("Fishing Route"), nil, "not Cooking: no fish switch")
	g.onClick()
	T.eq(set.routeGather, true, "a press turns it on")
	d = w.Draw(185)
	T.eq(d:Find("Gather It Yourself").right, "On", "drawn on")
	-- (2026-12-16: the Fishing Route row only with Fishing known; this character has none.)
	T.eq(d:Find("Fishing Route"), nil, "Cooking without Fishing: no fish switch")
	Rules(d, "switches")
end)

-- 2026-12-16 (owner decision): Plan From Bags, off by default, with the owner's disclaimer under it;
-- Craft From Bags above the steps (plan.bags, RoutePlan's BagCrafts), in both modes.
T.case("Plan From Bags switch: off, the owner's disclaimer under it, one press", function()
	local w = World({ [197] = PG.Plan() })
	local set = {}
	w.ns.Get = function(k) return set[k] end
	w.ns.Set = function(k, v) set[k] = v return true end
	local d = w.Draw()
	local b = d:Find("Plan From Bags")
	T.ok(b ~= nil, "the switch is on the page")
	T.eq(b and b.right, "Off", "off by default")
	T.eq(b and b.sub, "May Change Routes Erratically - BETA", "the owner's words under it")
	T.eq(b and b.subInk, "WARN", "as a warning")
	b.onClick()
	T.eq(set.routeOwned, true, "a press turns it on (a controller stop)")
	T.eq(w.Draw():Find("Plan From Bags").right, "On", "drawn on")
	Rules(d, "plan from bags")
end)

T.case("Use Disenchants: the switch on Enchanting only; the section, the saving's row, the material's note", function()
	local plan = PG.Plan()
	local set = { routeDisenchant = true }
	local w = World({ [197] = PG.Plan(), [333] = plan })
	w.ns.Get = function(k) return set[k] end
	w.ns.Set = function(k, v) set[k] = v return true end
	T.eq(w.Draw(197):Find("Use Disenchants"), nil, "Tailoring: no switch")
	T.eq(w.Draw(197):Has("From Disenchanting"), false, "and no section")
	plan.dust = { items = { { item = 10940, used = 54, bags = 4.2, lines = { [197] = 49.6, [164] = 0.2 } } }, waiting = { 164 } }
	plan.total.toBuy, plan.total.cost, plan.total.dust = 7000, 10000, 3000
	plan.total.owned = { gathered = 0, bought = 0, unknown = 0 }
	local d = w.Draw(333)
	local sw = d:Find("Use Disenchants")
	T.eq(sw and sw.right, "On", "Enchanting: the switch")
	T.ok(d:Has("From Disenchanting"), "the section")
	local row = d:Find("Item 10940")
	T.eq(row and row.right, "54", "how many the route counts on")
	T.eq(row and row.sub, "Expected: Tailoring 50 · Bags 4", "where from; under half of one unnamed")
	local wait = d:Find("Blacksmithing")
	T.eq(wait and wait.sub, "Working out the route...", "a route still being worked out says so")
	local saves = d:Find("From Disenchanting (Estimate)")
	T.eq(saves and saves.right, w.Money(3000), "its own row in the totals")
	Rules(d, "use disenchants")
	sw.onClick()
	T.eq(set.routeDisenchant, false, "a press turns it off (a controller stop)")
	plan.dust = { items = {} }
	T.ok(w.Draw(333):Has("No planned craft or bag gear gives what this route needs."), "nothing to count: said")
end)

T.case("Craft From Bags: above the steps, its chance and how many; none, no block", function()
	for _, mode in ipairs({ "buy", "gather" }) do
		local plan = PG.Plan()
		plan.mode = mode
		plan.bags = { { spell = 3914, chance = 1, can = 20 }, { spell = 2394, chance = 0.4, can = 3 } }
		local d = World({ [197] = plan }).Draw()
		local head = d:Find("Craft From Bags")
		T.ok(head and head.right == "Chance", mode .. ": the block's heading, its column")
		local a, b = d:Find("Spell 3914"), d:Find("Spell 2394")
		T.ok(a and a.right == "100%" and a.sub == "Can Make 20", mode .. ": a sure one, how many the bags make")
		T.ok(b and b.right == "40%" and b.sub == "Can Make 3", mode .. ": then by chance")
		T.ok(a and a.onClick ~= nil, mode .. ": a click shows the recipe (a controller stop)")
		local at, steps
		for i, e in ipairs(d.items) do
			if e == head then at = i end
			if e.kind == "row" and e.left == "Steps" then steps = i end
		end
		T.ok(at and steps and at < steps, mode .. ": above the steps")
		Rules(d, "craft from bags " .. mode)
	end
	local plan = PG.Plan()
	T.eq(World({ [197] = plan }).Draw():Find("Craft From Bags"), nil, "nothing owned: no block")
	plan.steps = { { from = 150, to = 300, crafts = 0, gap = true } }
	plan.bags = { { spell = 3914, chance = 1, can = 2 } }
	plan.fallbacks = { { spell = 3914, chance = 1, can = 2 } }
	T.eq(World({ [197] = plan }).Draw():Find("Craft From Bags"), nil, "no step to do: the card's list says it, not twice")
end)

T.case("the step list, ranks, gap row and totals", function()
	local w = World({ [197] = PG.Plan() })
	local d = w.Draw()
	local head = d:Find("Steps")
	T.eq(head.right, "Total Cost", "the step list's column heading says Total")
	local first = d:Find("150-165  Spell 3839")
	T.ok(first and first.right == w.Money(54000) and first.marked, "the current step: its cost in all, marked")
	T.eq(first.sub, nil, "how it's learned is the card's (Learn at Trainer above), not said again")
	T.eq(d:Find("165-190  Spell 8762").right, w.Money(84000), "the next step")
	local gap = d:Find("190-300  No Recipe Gives Skill Here")
	T.ok(gap and gap.leftInk == "WARN" and not gap.right, "the gap row: no recipe gives points, no amount")
	T.ok(not d:Find("Train Expert"), "the rank the card's cap gate names (Capped at 150 · Train Expert) is not a list row too")
	-- (A rank the card doesn't name: a row of the list, with its fee and skill.)
	local plan = PG.Plan()
	plan.steps[1].gate = nil
	d = World({ [197] = plan }).Draw()
	local rank = d:Find("Train Expert")
	T.ok(rank and rank.right == w.Money(10000), "the rank: Train Expert, its fee")
	-- (What the rank asks, 125, first; then the visit the route plans at 150, as its own words: the
	-- row never says the visit skill as if the trainer asked it.)
	local want = "Skill 125 (Minimum Level 20) · Visit at Skill 150"
	T.ok(rank and rank.sub:sub(1, #want) == want, "under it: " .. want .. " (" .. tostring(rank and rank.sub) .. ")")
	T.ok(rank and not rank.sub:find("Needs Level", 1, true) and rank.subInk == "TEXT", "the level said once, plain ink at the level")
	-- (A visit at the skill the rank asks: said once.)
	plan = PG.Plan()
	plan.steps[1].gate = nil
	plan.ranks[1].at = 125
	d = World({ [197] = plan }).Draw()
	rank = d:Find("Train Expert")
	T.ok(rank and rank.sub:sub(1, #"Skill 125 (Minimum Level 20)") == "Skill 125 (Minimum Level 20)" and not rank.sub:find("Visit at", 1, true),
		"visit at 125: Skill 125 (Minimum Level 20) alone (" .. tostring(rank and rank.sub) .. ")")
	plan = PG.Plan()
	plan.steps[1].gate = nil
	d = World({ [197] = plan }).Draw()
	T.eq(d:Find("Total Purchase Cost to 190").right, w.Money(138000 + 15500), "Total Purchase Cost to 190: every material bought, and training")
	T.eq(d:Find("Still to Buy to 190").right, w.Money(124000), "Still to Buy to 190: what is still bought")
	T.eq(d:Find("Total Training Cost to 190").right, w.Money(15500), "Total Training Cost to 190: every fee")
	T.ok(not d:Find("Route Cost to 190") and not d:Find("Left to Buy to 190") and not d:Find("Training to 190"), "the old names are gone")
	Rules(d, "list")
end)

-- The route's totals as a receipt (owner, 2026-12-15): Still to Buy; the owned materials by where they
-- came from (gathered: what it saves; bought earlier: worth now, what was paid in its name; unknown),
-- no minus signs; a rule; Total Purchase Cost as the bottom line, the rows above adding up to it.
-- Training after a gap.
T.case("a receipt: Still to Buy, owned by origin, a rule, Total Purchase Cost", function()
	local plan = PG.Plan()
	plan.steps[1].gate = nil
	plan.total.owned = { gathered = 8200, bought = 2476, unknown = 3324, paid = 2100, unpaid = 0, boughtN = 12 }
	local w = World({ [197] = plan })
	local d = w.Draw()
	-- (Owner, 2026-12-15 later: every row that costs money above the line, training and patterns too.)
	local order, at = { "Still to Buy to 190", "Gathered (Saves)", "Bought Earlier (Paid " .. w.Money(2100) .. ")",
		"Owned, Origin Unknown", "Total Training Cost to 190", "(rule)", "Total Purchase Cost to 190" }, {}
	for i, r in ipairs(d.items) do
		for k, left in ipairs(order) do
			if (r.kind == "row" and r.left == left) or (r.kind == "rule" and left == "(rule)") then at[k] = i end
		end
	end
	for k, left in ipairs(order) do T.ok(at[k] ~= nil, "a row: " .. left) end
	for k = 2, #order do T.ok(at[k] and at[k - 1] and at[k] > at[k - 1], order[k] .. " under " .. order[k - 1]) end
	T.eq(d:Find("Total Purchase Cost to 190").right, w.Money(138000 + 15500), "Total Purchase Cost to 190: every material bought, and training")
	local g = d:Find("Gathered (Saves)")
	T.eq(g.right, w.Money(8200), "Gathered: what it saves, part of the total, no minus")
	T.eq(g.rightInk, "GOOD", "in the good ink")
	local b = d:Find("Bought Earlier (Paid " .. w.Money(2100) .. ")")
	T.eq(b.right, w.Money(2476), "Bought Earlier: what they are worth now, no minus")
	local tip = {}
	b.tip({ SetText = function(_, x) tip[#tip + 1] = x end, AddLine = function(_, x) tip[#tip + 1] = x end,
		AddDoubleLine = function(_, l, r) tip[#tip + 1] = l .. " " .. r end })
	tip = table.concat(tip, " | ")
	T.ok(tip:find("Worth Now " .. w.Money(2476), 1, true) and tip:find("Paid " .. w.Money(2100), 1, true), "its tooltip: worth now and paid: " .. tip)
	T.ok(tip:find("Already paid for: not savings.", 1, true) ~= nil, "already paid for: not savings")
	T.eq(d:Find("Owned, Origin Unknown").right, w.Money(3324), "unknown, no minus")
	T.eq(d:Find("Still to Buy to 190").right, w.Money(124000), "Still to Buy to 190")
	T.eq(d:Find("Total Purchase Cost to 190").right, w.Money(124000 + 8200 + 2476 + 3324 + 15500),
		"the bottom line: the sum of every row above the line, training in it")
	-- (Nothing owned: no owned rows and no rule, Total Purchase Cost alone.)
	local none = PG.Plan()
	none.steps[1].gate = nil
	none.total.toBuy = none.total.cost
	local dn = World({ [197] = none }).Draw()
	local rules = 0
	for _, r in ipairs(dn.items) do if r.kind == "rule" then rules = rules + 1 end end
	T.eq(rules, 1, "nothing owned, training to pay: the rule over the bottom line")
	T.eq(dn:Find("Still to Buy to 190").right, w.Money(138000), "every material still to buy, above the line")
	T.eq(dn:Find("Total Purchase Cost to 190").right, w.Money(138000 + 15500), "and the bottom line, training in it")
	-- (A bought one with no price recorded: no Paid in the name.)
	plan.total.owned.unpaid = 2
	d = World({ [197] = plan }).Draw()
	T.ok(d:Find("Bought Earlier") ~= nil, "a price missing: Bought Earlier alone")
	-- (Nothing gathered or unknown: no row for it.)
	plan.total.owned = { gathered = 0, bought = 14000, unknown = 0, paid = 9000, unpaid = 0, boughtN = 3 }
	d = World({ [197] = plan }).Draw()
	T.ok(not d:Find("Gathered (Saves)") and not d:Find("Owned, Origin Unknown"), "no row for what is 0")
	Rules(d, "owned")
end)

T.case("Cheaper Route Saves, positive, with Switch", function()
	local w = World({ [197] = PG.Plan({ better = 1200 }) })
	local d = w.Draw()
	local row = d:Find("Cheaper Route Saves")
	T.ok(row and row.right == w.Money(1200), "the saving, a positive amount")
	d:Click("Switch")
	T.ok(w.R.calls[1] and w.R.calls[1][1] == "Switch" and w.R.calls[1][2] == 197, "Switch takes the cheaper route")
	w = World({ [197] = PG.Plan() })
	T.ok(not w.Draw():Find("Cheaper Route Saves"), "none without a cheaper route")
end)

T.case("why some crafts give no point, and what Auction House patterns would save", function()
	local plan = PG.Plan()
	plan.offer = { saves = 270000, price = 12000, spells = { 3915, 2385 } }
	plan.steps[1].perPoint, plan.steps[1].other = 2500, { spell = 3915, each = 4200 }
	local w = World({ [197] = plan })
	local d = w.Draw()
	local row = d:Find("Some Crafts Give No Point")
	T.ok(row and row.sub:find("Sure Recipe: ", 1, true) and row.sub:find(w.Money(4200) .. " per Point", 1, true), "the sure recipe, its cost a point")
	row = d:Find("AH Patterns Save (Estimate)")
	T.ok(row and row.right == w.Money(270000) and row.sub:find("Pattern Estimate " .. w.Money(12000) .. ": ", 1, true), "the saving, the patterns and their price: estimates")
	plan.steps[1].other, plan.offer = { none = true }, nil
	d = w.Draw()
	T.eq(d:Find("Some Crafts Give No Point").sub, "No sure recipe at this skill.", "none")
	T.ok(not d:Find("AH Patterns Save (Estimate)"), "nothing offered, nothing said")
end)

T.case("Queue This Step and Queue to Skill", function()
	local w = World({ [197] = PG.Plan() })
	local d = w.Draw()
	d:Click("Queue This Step")
	T.ok(w.R.calls[1][1] == "QueueStep" and w.R.calls[1][2] == 197, "Queue This Step queues the step")
	T.ok(not d:Button("Queue to Skill 150"), "capped at the step's own start: no Queue to Skill")
	w = World({ [197] = PG.Plan({ cap = 225 }) })
	d = w.Draw()
	d:Click("Queue to Skill 225")
	T.ok(w.R.calls[1][1] == "Queue" and w.R.calls[1][3] == 225, "Queue to Skill 225")
end)

-- A reputation pattern (2026-12-08): its learn row names the standing it needs, the faction's and
-- the standing's names the game's own; a Merchant's Favor price is the currency's count, under the
-- row (too long for the right side), never money.
T.case("a reputation pattern says what it needs; a Merchant's Favor price is the currency", function()
	local plan = PG.Plan()
	plan.steps[1].learn = { how = "rep", fee = 1800, npcs = { 3004 }, item = 17722,
		rep = { faction = 576, standing = 6 } }
	local w = World({ [197] = plan }, { ahOpen = true })
	w.ns.Where.Faction = function(id) return id == 576 and "Timbermaw Hold" or "Faction" end
	w.ns.Where.StandingName = function(id) return ({ [5] = "Friendly", [6] = "Honored" })[id] end
	local d = w.Draw()
	local row = d:Find("Buy Pattern")
	T.ok(row ~= nil, "Buy Pattern row")
	T.eq(row and row.right, w.Money(1800), "its price on the right")
	T.eq(row and row.sub, "Needs Timbermaw Hold Honored · Tepa, Thunder Bluff", "the standing it needs, then who: " .. tostring(row and row.sub))
	local list = PG.Plain(table.concat(d:Texts(), " "))
	T.ok(list:find("Needs Timbermaw Hold Honored", 1, true), "said on the page")
	Rules(d, "reputation pattern")

	plan = PG.Plan()
	plan.steps[1].learn = { how = "vendor", words = "180 Merchant's Favor", npcs = { 3004 }, item = 249537 }
	w = World({ [197] = plan }, { ahOpen = true })
	d = w.Draw()
	row = d:Find("Buy Pattern")
	T.eq(row and row.right, nil, "no money on the right")
	T.eq(row and row.sub, "180 Merchant's Favor · Tepa, Thunder Bluff", "the currency, then who: " .. tostring(row and row.sub))
	Rules(d, "favor pattern")
end)

-- The recipe page's reputation line says the same: "Needs Timbermaw Hold Honored", then the
-- character's standing (Pages.RepLine).
T.case("the recipe page's reputation line: Needs Timbermaw Hold Honored", function()
	local w = World({ [197] = PG.Plan() }, {})
	local ns = w.ns
	ns.Where.StandingName = function(id) return ({ [4] = "Neutral", [5] = "Friendly", [6] = "Honored" })[id] end
	ns.Doc.ItemName = ns.Doc.ItemName or function() return "Item" end
	PG.Load(ns, "Pages.lua")
	local d = PG.NewDoc()
	ns.Pages.RepLine(d, { faction = 576, name = "Timbermaw Hold", standing = 6, mine = 5 }, 0)
	ns.Pages.RepLine(d, { faction = 576, name = "Timbermaw Hold", standing = 6 }, 0)
	T.eq(d.items[1] and d.items[1].text, "Needs Timbermaw Hold Honored (Current Rep: Friendly).", "met the faction: " .. tostring(d.items[1] and d.items[1].text))
	T.eq(d.items[2] and d.items[2].text, "Needs Timbermaw Hold Honored; not met yet.", "not met: " .. tostring(d.items[2] and d.items[2].text))
end)

T.case("limited stock and its or rows", function()
	local w = World({ [197] = PG.Plan({ limited = true }) })
	local d = w.Draw()
	T.ok(d:Find("Limited Stock"), "Limited Stock")
	T.ok(d:Find("Or Craft: Spell 8762"), "Or Craft: the other recipe")
	-- 5.2.0: when it restocks (VendorRestock), and the pattern on the Auction House (the price pipeline).
	local plan = PG.Plan({ limited = true })
	plan.steps[1].learn = { how = "vendor", fee = 5500, npcs = { 3004 }, item = 7114 }
	local w2 = World({ [197] = plan }, { priced = { [7114] = 12000 } })
	w2.ns.VendorRestock = { [7114] = { 1200, 7200 }, [14630] = { 9000, 9000 }, [14631] = { 3600, 3600 },
		[14632] = { 172800, 172800 } }
	d = w2.Draw()
	T.eq(d:Find("Limited Stock").sub, "Restocks Every ~20 Min-2 Hours", "the restock, across its vendors")
	local ah = d:Find("Buy Pattern on Auction House (Estimate)")
	T.ok(ah and ah.right == w2.Money(12000), "the pattern's Auction House price, an estimate")
	-- (The price pipeline answers the cheaper place: a vendor's price is never called the Auction House's.)
	local w3 = World({ [197] = plan }, { priced = { [7114] = 5500 }, how = "vendor" })
	T.ok(not w3.Draw():Find("Buy Pattern on Auction House", true), "a vendor's price: no Auction House row")
	T.eq(w2.RP.RestockText(14630), "Restocks Every ~2.5 Hours", "one vendor: 2.5 hours")
	T.eq(w2.RP.RestockText(14631), "Restocks Every ~1 Hour", "one hour: singular")
	T.eq(w2.RP.RestockText(14632), "Restocks Every ~2 Days", "two days")
	T.eq(w2.RP.RestockText(1), "Restocks Over Time", "no interval known")
	Rules(d, "limited stock")
end)

-- (Review, 2026-12-23: "1.5 Hour". GloweyLib's own Locale.lua is loaded here (World); its Plural goes by the whole part.)
T.case("a restock in hours: 1 Hour, and Hours for 1.5 and 2", function()
	local w = World({ [197] = PG.Plan() })
	T.eq(w.ns.Plural(1.5, "%s Hour", "%s Hours"), "%s Hour", "(the real Plural: 1.5 by its whole part)")
	w.ns.VendorRestock = { [1] = { 3600, 3600 }, [2] = { 5400, 5400 }, [3] = { 7200, 7200 }, [4] = { 3600, 5400 } }
	for item, want in ipairs({ "1 Hour", "1.5 Hours", "2 Hours", "1 Hour-1.5 Hours" }) do
		T.eq(w.RP.RestockText(item), "Restocks Every ~" .. want, want)
	end
end)

-- (Review, 2026-12-23: 23 of 28 on the Auction House read "Buy From Vendor" on the step's part. The units are the plan's
-- own, all.buyAHUnits; the number is large above the word. FAILS before: at both places, and where the plan and today's
-- cheaper place differ.)
T.case("a step's part names a place only when all of its units are bought there", function()
	local plan = PG.Plan()
	local w = World({ [197] = plan })
	local ns, kinds = w.ns, { [4306] = "vendor", [2321] = "ah" }
	ns.Calc.Unit = function(id) if kinds[id] then return 1000, kinds[id] end end
	ns.Calc.Stale = function() return false end
	PG.Load(ns, "Pages.lua")
	PG.Load(ns, "Modules/LookViews.lua")
	local st = plan.steps[1]
	local function Word(item, units)
		st.all.buyAHUnits = { [item] = units }
		for _, r in ipairs(ns.LookViews.Parts(plan, st)) do if r.itemID == item then return r.word, r.buy end end
	end
	local word, buy = Word(4306, 23)
	T.eq(buy, 28, "(36 needed, 8 held)")
	T.eq(word, "Buy", "5 at a vendor, 23 on the Auction House: no place")
	T.eq(Word(4306, 1), "Buy", "one of them there: the same")
	T.eq(Word(4306, 0), "Buy From Vendor", "none there: the vendor")
	T.eq(Word(4306, 28), "Buy On AH", "all there, whatever is cheaper today")
	T.eq(Word(2321, 12), "Buy On AH", "all 12 of the other")
	T.eq(Word(2321, 0), "Buy From Vendor", "all 12 a vendor's")
	-- (FAILS before: today's place.)
	T.eq(Word(4306, nil), "Buy", "the plan has counts, none for this one: no place, a vendor's today")
	T.eq(Word(2321, nil), "Buy", "nor the Auction House's")
	local function Bare(item)               -- (a plan with no counts at all)
		st.all.buyAHUnits = nil
		for _, r in ipairs(ns.LookViews.Parts(plan, st)) do if r.itemID == item then return r.word end end
	end
	T.eq(Bare(4306), "Buy From Vendor", "no counts at all: today's place, a vendor")
	T.eq(Bare(2321), "Buy On AH", "and the Auction House")
	-- What isn't bought never says Buy, its count missing too.
	st.all.gather = { [4306] = 28 }
	T.eq(Word(4306, nil), "Gather", "the rest gathered")
	st.all.gather, st.all.make = {}, { [4306] = 28 }
	T.eq(Word(4306, nil), "To Make", "the rest made")
	st.all.make = nil
	local held = st.all.have[4306]
	st.all.have[4306] = 36
	local count = ns.Store.Count
	ns.Store.Count = function() return { bags = 36 } end
	word, buy = Word(4306, nil)
	T.eq(word, "In Bags", "all on hand, the bags hold all 36")
	T.eq(buy, 0, "nothing to buy")
	ns.Store.Count = function() return { bags = 35, bank = 1 } end
	word, buy = Word(4306, nil)
	T.eq(word, nil, "all on hand, one of them in the bank: no source word")
	T.eq(buy, 0, "(its row is there, nothing to buy)")
	ns.Store.Count = count
	st.all.have[4306] = held
	ns.Can = { Stock = function() return 5 end }
	-- (FAILS before: Vendor Has 5, though none of the 28 is bought there.)
	T.eq(Word(4306, 28), "Buy On AH", "a vendor holding 5, all 28 bought on the Auction House: the plan's place")
	T.eq(Word(4306, 23), "Buy", "a vendor holding 5 and the Auction House: no place")
	T.eq(Word(4306, 0), "Vendor Has 5", "all at a vendor with a stock: what says more stays")
	kinds[4306] = nil
	T.eq(Word(4306, nil), "No Price Yet", "no price: said")
end)

T.case("tools (owner rule 2026-12-09): made first, bought where, taken from the bank; none in the bags", function()
	local plan = PG.Plan()
	plan.steps[1].tools = { { kind = "make", key = 373, item = 6218, spell = 7421 },
		{ kind = "buy", key = 162, item = 5956, price = 18, npcs = { 3004 } },
		{ kind = "held", key = 14, item = 6219 }, { kind = "held", key = 15, item = 10498 } }
	local w = World({ [197] = plan }, { bags = { [10498] = 1 } })
	w.ns.Store.Count = function(id)
		if id == 10498 then return { bags = 1 } end
		if id == 6219 then return { bags = 0, bank = 1 } end
		return { bags = 0 }
	end
	local d = w.Draw()
	local make = d:Find("Make Item 6218 First")
	T.ok(make and make.sub == "Spell 7421", "Make Runed Copper Rod First, its recipe under it")
	local buy = d:Find("Buy Item 5956")
	T.ok(buy and buy.right == w.Money(18) and buy.sub == "Tepa, Thunder Bluff", "Buy the hammer: its price, where")
	T.ok(d:Button("Go"), "a Go button to the vendor")
	T.ok(d:Find("Take Item 6219 From Bank"), "a spanner in the bank: take it")
	T.ok(not d:Has("Item 10498"), "the adjustor in the bags: no row")
	Rules(d, "tools")
end)

-- Round 2 (owner route rule): a tool made first says how its recipe is learned when it isn't yet
-- (Formula: Runed Arcanite Rod at its vendor, the price, a Go button) and lists what one craft takes,
-- have/need, where a vendor sells it. The step list says it on a later step's row.
T.case("tools round 2: the maker's learn row and its materials under Make First; the list says it too", function()
	local plan = PG.Plan()
	plan.steps[1].tools = { { kind = "make", key = 377, item = 16207, spell = 20051,
		learn = { how = "vendor", fee = 22000, item = 16243, npcs = { 3004 } },
		mats = { { 16206, 1, 0 }, { 6217, 1, 1, npcs = { 3004 } } } } }
	plan.steps[2].tools = { { kind = "buy", key = 162, item = 5956, price = 18, npcs = { 3004 } } }
	local w = World({ [197] = plan })
	local d = w.Draw()
	local make = d:Find("Make Item 16207 First")
	T.ok(make and make.sub == "Spell 20051", "Make Runed Arcanite Rod First, its recipe under it")
	local learn = d:Find("Buy Pattern")
	T.ok(learn and learn.right == w.Money(22000) and learn.sub == "Tepa, Thunder Bluff", "the formula: bought, its price, where")
	T.ok(d:Button("Go"), "a Go button to the formula's vendor")
	local rod = d:Find("Item 16206")
	-- (No vendor sells it: the Auction House said, round 2 fix ROUTE-MAT-NO-SOURCE.)
	T.ok(rod and rod.right == "0/1" and rod.sub == "For Item 16207 · Auction House", "the Arcanite Rod: 0/1, for the Runed Arcanite Rod, on the Auction House")
	-- (Said once on the page: under Make First, not again under the step's materials.)
	local n = 0
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == "Item 16206" then n = n + 1 end end
	T.eq(n, 1, "the Arcanite Rod listed once")
	local copper = d:Find("Item 6217")
	T.ok(copper and copper.right == "1/1" and copper.sub == "For Item 16207 · Tepa, Thunder Bluff", "a vendor material: where it is sold")
	local later = d:Find("165-190  Spell 8762")
	T.ok(later and later.sub and later.sub:find("Buy Item 5956", 1, true), "the step list: the later step says Buy the hammer")
	Rules(d, "tools round 2")
	-- (The route's patterns bought, round 2 fix PATTERN-NOT-IN-TOTAL: their own total row.)
	plan.total.patterns = 22000
	d = w.Draw()
	local pat = d:Find("Patterns to " .. (plan.total.toSkill or plan.target or plan.skill))
	T.ok(pat and pat.right == w.Money(22000), "Patterns to N: the formulas' prices")
	Rules(d, "tools round 2 patterns")
end)

-- Round 2 (PL-QUEST-GATES): every quest gate is plain. A rank a quest teaches (First Aid's Triage)
-- and a specialization's quest say "Quest First: <name>" in WARN until turned in, "In Quest Log"
-- once taken, "Done" once turned in (C_QuestLog.IsQuestFlaggedCompleted / IsOnQuest), and a quest
-- taken or turned in draws the page again while a window shows.
T.case("quest gates: Quest First until turned in, its state, a redraw on QUEST_TURNED_IN", function()
	local quests = { done = {}, on = {} }
	C_QuestLog = { IsQuestFlaggedCompleted = function(id) return quests.done[id] == true end,
		IsOnQuest = function(id) return quests.on[id] == true end,
		GetTitleForQuestID = function(id) return id == 6624 and "Triage" or nil end }
	local plan = PG.Plan()
	plan.line = 129
	plan.ranks = { { rank = { name = "Artisan", kind = "quest", quest = 6624, questName = "Triage", npcs = { 3004 },
		skill = 225, cap = 225, level = 35 }, before = 2, at = 225 } }
	plan.steps[1].gate = { spec = 9788 }
	local w = World({ [197] = plan })
	w.ns.RouteSpecs = { Info = function(spell) return spell == 9788 and { spell = 9788, quests = { A = 5283 } } or nil end,
		Quest = function(e) return e.quests.A end }
	w.ns.Where.QuestName = function(id) return id == 6624 and "Triage" or ("Quest " .. id) end
	local d = w.Draw()
	local row = d:Find("Quest First: Triage")
	T.ok(row and row.leftInk == "WARN" and row.right == nil, "the rank's quest: Quest First: Triage, in WARN, nothing done")
	T.ok(row and row.sub:find("Learn Artisan", 1, true) and row.sub:find("Skill 225 (Minimum Level 35)", 1, true)
		and row.sub:find("Tepa, Thunder Bluff", 1, true), "under it: Learn Artisan, the skill it needs, where")
	local spec = d:Find("Needs Spell 9788")
	T.ok(spec and spec.sub == "Quest First: Quest 5283", "the specialization gate: its quest")
	-- The step card's cap at a quest rank: the quest named (the list then leaves the row to the card).
	plan.steps[1].gate.rank = { name = "Artisan", kind = "quest", quest = 6624, questName = "Triage", npcs = { 3004 }, cap = 225 }
	local cap = w.Draw():Find("Capped at 225")
	T.ok(cap and cap.sub:find("Quest First: Triage", 1, true), "the step card's cap gate names the quest")
	plan.steps[1].gate.rank = nil
	quests.on[6624] = true
	d = w.Draw()
	row = d:Find("Quest First: Triage")
	T.ok(row and row.right == "In Quest Log" and row.leftInk == "WARN", "taken: In Quest Log")
	quests.done[6624], quests.on[6624] = true, nil
	d = w.Draw()
	row = d:Find("Quest First: Triage")
	T.ok(row and row.right == "Done" and row.leftInk ~= "WARN", "turned in: Done, no longer a warning")
	-- The events: a redraw only while a window shows.
	local drawn = 0
	w.ns.Changed = function() drawn = drawn + 1 end
	w.ns.Shown = function() return false end
	T.ok(not w.RP.QuestEvent() and drawn == 0, "no window: nothing drawn")
	w.ns.Shown = function() return true end
	T.ok(w.RP.QuestEvent() and drawn == 1, "a window shows: drawn again")
	Rules(d, "quest gates")
	C_QuestLog = nil
end)

T.case("quest gates: a specialization's quest under it on the specializations list", function()
	local quests = { done = { [5283] = true } }
	C_QuestLog = { IsQuestFlaggedCompleted = function(id) return quests.done[id] == true end, IsOnQuest = function() return false end }
	local w = World({ [164] = PG.Plan() })
	w.ns.state.line = 164
	w.ns.Where.QuestName = function(id) return "Quest " .. id end
	w.R.specs[164] = { { group = "main", state = "available", at = 200, level = 40, list = {
		{ spell = 9788, unlocks = 2, quest = 5283, turnIns = {} }, { spell = 9787, unlocks = 0, quest = 5284, turnIns = {} } } } }
	local d = w.Draw(164)
	local a, b = d:Find("Quest First: Quest 5283"), d:Find("Quest First: Quest 5284")
	T.ok(a and a.right == "Done", "Armorsmith's quest turned in: Done")
	T.ok(b and b.leftInk == "WARN" and b.right == nil, "Weaponsmith's quest: Quest First, in WARN")
	C_QuestLog = nil
end)

-- Round 2 (PL-STATIONS): the station a step's recipe is made at (an anvil, a loom) is said on the
-- card, and in the list where it changes: the game's own name when GetRecipeRequirements gives it
-- unmistakably (one entry, no tool), else the client data's English name.
T.case("stations: Needs Anvil on the card, Needs Loom in the list where it changes", function()
	local plan = PG.Plan()
	plan.steps[1].station, plan.steps[2].station = 1, 2265
	local w = World({ [197] = plan })
	w.ns.FocusNames = { [1] = "Anvil", [2265] = "Loom" }
	local d = w.Draw()
	T.ok(d:Find("Needs Anvil"), "the card: Needs Anvil")
	local later = d:Find("165-190  Spell 8762")
	T.ok(later and later.sub and later.sub:find("Needs Loom", 1, true), "the list: the next step's station, where it changes")
	-- The game's own (localized) name, when it says it unmistakably.
	C_TradeSkillUI = { GetRecipeRequirements = function(id) if id == 3839 then return { { name = "Amboss", met = false } } end return {} end }
	w = World({ [197] = plan })
	w.ns.FocusNames = { [1] = "Anvil", [2265] = "Loom" }
	T.ok(w.Draw():Find("Needs Amboss"), "the game's name for it")
	-- A recipe that also asks for a tool: two entries, none taken; the data's name.
	C_TradeSkillUI = { GetRecipeRequirements = function() return { { name = "Schmiedehammer" }, { name = "Amboss" } } end }
	w = World({ [197] = plan })
	w.ns.FocusNames = { [1] = "Anvil", [2265] = "Loom" }
	w.ns.RecipeTools = { [3839] = { 162 } }
	T.ok(w.Draw():Find("Needs Anvil"), "with a tool too: the data's name, never the tool's")
	C_TradeSkillUI = nil
	Rules(d, "stations")
end)

T.case("Gather It Yourself: counts, and gold only for what is bought", function()
	local w = World({ [197] = PG.Plan({ gather = true }) })
	local d = w.Draw()
	T.ok(d:Find("Item 4306").sub:find("To Gather", 1, true), "a gathered material says To Gather")
	T.ok(not d:Find("Cost per Craft") and not d:Find("Total Cost"), "no cost of what is gathered")
	T.eq(d:Find("Still to Buy").right, w.Money(40000), "Still to Buy: what is bought")
	T.ok(not d:Has("effort") and not d:Has("Effort"), "never effort")
	Rules(d, "gather")
end)

T.case("why there is no route", function()
	T.ok(World({ [197] = { why = "solving" } }).Draw():Line1("Working out the route..."), "solving")
	T.ok(World({ [197] = { why = "combat" } }).Draw():Line1("The route is worked out after the fight."), "in a fight")
	T.ok(World({}).Draw():Line1("No route for this profession."), "no data")
	T.ok(World({ [197] = PG.Plan() }, { linked = true }).Draw():Line1("Linked recipes have no route."), "a linked profession")
	local plan = PG.Plan()
	plan.stale = true
	T.ok(World({ [197] = plan }).Draw():Line1("Updating the route..."), "a stale plan says it is being updated")
end)

T.case("a specialization: picked in two presses, an unpriced turn-in named", function()
	local w = World({ [164] = PG.Plan() }, { priced = { [776] = 50 } })
	w.ns.state.line = 164
	w.R.specs[164] = { { group = "main", state = "available", at = 200, level = 40, list = {
		{ spell = 9788, unlocks = 2, used = true, turnIns = { { 776, 10 }, { 777, 4 } } },
		{ spell = 9787, unlocks = 0, turnIns = {} } } } }
	local d = w.Draw(164)
	T.ok(d:Has("Specialization"), "the specialization heading")
	T.ok(d:Line1("Opens at Skill 200 (Minimum Level 40)."), "where it opens")
	-- Past the opening skill (at 239), the line still says the group's own skill, not the character's.
	w.R.specs[164][1].at, w.R.specs[164][1].opens = 239, 200
	T.ok(w.Draw(164):Line1("Opens at Skill 200 (Minimum Level 40)."), "at skill 239: still opens at 200")
	T.ok(not w.Draw(164):Line1("Opens at Skill 239 (Minimum Level 40)."), "never the character's skill")
	w.R.specs[164][1].at, w.R.specs[164][1].opens = 200, nil
	local turn = d:Find("Known Total Turn-In Estimate")
	T.ok(turn and turn.right == w.Money(500), "the turn-in cost: the priced part, labeled Known, Total; at Auction House prices an estimate")
	local bought = World({ [164] = PG.Plan() }, { priced = { [776] = 50 }, how = "vendor" })
	bought.ns.state.line = 164
	bought.R.specs[164] = w.R.specs[164]
	T.ok(bought.Draw(164):Find("Known Total Turn-In Cost"), "at a vendor's price: a cost")
	T.ok(d:Line1("No Price: Item 777"), "the unpriced turn-in named, no stand-in")
	T.ok(not d:Button("Confirm Pick"), "nothing to confirm yet")
	d:Click("Pick")
	T.ok(d:Button("Confirm Pick") and d:Button("Cancel"), "Pick: Confirm Pick and Cancel on the page")
	T.eq(#w.R.calls, 0, "nothing saved by Pick alone")
	d:Click("Confirm Pick")
	local c = w.R.calls[1]
	T.ok(c and c[1] == "SetSpec" and c[2] == 164 and c[3] == "main" and c[4] == 9788, "Confirm Pick saves the pick")
	T.ok(not d:Button("Confirm Pick"), "and the confirm is gone")
	d:Click("Pick")
	d:Click("Cancel")
	T.eq(#w.R.calls, 1, "Cancel saves nothing")
	Rules(d, "specs")
end)

-- 5.2.0: nothing priced showed the turn-in cost as 0c over the "No price" line.
T.case("a specialization's turn-ins, none priced: no amount, only the No price line", function()
	local w = World({ [164] = PG.Plan() })
	w.ns.state.line = 164
	w.R.specs[164] = { { group = "main", state = "available", at = 200, level = 40, list = {
		{ spell = 9788, unlocks = 2, turnIns = { { 776, 10 }, { 777, 4 } } } } } }
	local d = w.Draw(164)
	T.ok(not d:Has("Turn-In Cost") and not d:Has("Turn-In Estimate"), "no cost row with nothing priced")
	for _, e in ipairs(d.items) do T.ok(e.right ~= w.Money(0), "never an amount of 0c: " .. tostring(e.left)) end
	T.ok(d:Line1("No Price: Item 776, Item 777") or d:Line1("No Price: Item 776"), "the unpriced turn-ins named")
end)

-- 5.2.0: the recipes a specialization unlocks (Specs.Recipes) were counted but never named. A
-- fold-out under each one lists them by name (PL's SpecPreview).
T.case("a specialization's recipe list: folded, then each recipe by name", function()
	local w = World({ [164] = PG.Plan() })
	w.ns.state.line = 164
	w.R.specs[164] = { { group = "main", state = "available", at = 200, level = 40, list = {
		{ spell = 9788, unlocks = 2, recipes = { 9974, 9959 }, turnIns = {} },
		{ spell = 9787, unlocks = 0, recipes = {}, turnIns = {} } } } }
	local d = w.Draw(164)
	local fold = d:Find("Recipe List")
	T.ok(fold ~= nil and fold.right == "Show", "a Recipe List row under the one with recipes, folded")
	T.ok(not d:Find("Spell 9974"), "its recipes not listed while folded")
	local count = 0
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == "Recipe List" then count = count + 1 end end
	T.eq(count, 1, "none under the one with no recipes")
	T.ok(fold and fold.onClick ~= nil, "a click on it (a controller stop)")
	fold.onClick()
	d = w.d
	T.eq(d:Find("Recipe List").right, "Hide", "open: Hide")
	local a, b = d:Find("Spell 9959"), d:Find("Spell 9974")
	T.ok(a and b, "each recipe by name")
	local ia, ib
	for i, e in ipairs(d.items) do if e == a then ia = i elseif e == b then ib = i end end
	T.ok(ia and ib and ia < ib, "by name")
	d:Find("Recipe List").onClick()
	T.ok(not w.d:Find("Spell 9974"), "a second click folds them again")
end)

T.case("all professions: each one's next step, its cost in all", function()
	local w = World({ [197] = PG.Plan(), [164] = PG.Plan() })
	local d = w.Draw()
	local head = d:Find("All Professions")
	T.eq(head.right, "Total Cost", "the column heading says Total")
	local row = d:Find("Blacksmithing  150")
	T.ok(row and row.right == w.Money(54000) and row.sub == "Spell 3839", "Blacksmithing at 150: its next step and cost")
	T.ok(d:Find("Tailoring  150"), "and this one")
	Rules(d, "all professions")
	T.ok(not World({ [197] = PG.Plan() }).Draw():Find("All Professions"), "one profession: no such section")
end)

T.case("a step's click shows its recipe in the detail column", function()
	local w = World({ [197] = PG.Plan() })
	local opened
	w.ns.Window = { Showing = function(key) return key == "route" end, SetDetails = function(on) opened = on end }
	T.eq(w.RP.DetailSpell(197), 3839, "the current step's recipe by default")
	local d = w.Draw()
	d:Find("165-190  Spell 8762").onClick()
	T.eq(w.RP.DetailSpell(197), 8762, "the clicked step's recipe")
	T.eq(opened, true, "the details open for it")
end)

-- The real engine: First Aid from skill 1, every material at 10c (mocks_route.lua).
T.case("the real First Aid route drawn: rules hold, Queue This Step queues the step's crafts", function()
	local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "First Aid" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(129)
	T.ok(plan and plan.steps[1], "a route")
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 129)
	local st = w.Route.Step(129)
	local title = d:Find(ns.SpellName(st.spell))
	T.ok(title and title.right:match("^Step 1 of %d+$"), "the card: Step 1 of the route's steps")
	T.ok(d:Find("Crafts").right:find(tostring(st.crafts), 1, true), "its crafts")
	Rules(d, "First Aid")
	d:Click("Queue This Step")
	local q = w.char.queue
	T.ok(q[1] and q[1].spell == st.spell and q[1].count == st.crafts and q[1].route, "the queue holds the step's recipe, its crafts, tagged")
end)

-- ---------------------------------------------------------------------------------------------
-- Double suggestions: nothing on the Route page is said twice
-- ---------------------------------------------------------------------------------------------

-- Every line the page draws, counted (by its words before a colon: "Prices Over 3 Days Old"), and
-- the Check Prices rows.
local function Counts(d)
	local n = {}
	for _, e in ipairs(d.items) do
		if e.kind == "line" then
			local key = e.text:match("^(.-):") or e.text
			n[key] = (n[key] or 0) + 1
		end
		if e.kind == "row" and e.right == "Check Prices" then n["Check Prices"] = (n["Check Prices"] or 0) + 1 end
	end
	return n
end

T.case("the card and the totals: an old price named once on the page, each its own estimate line", function()
	-- (The card's step and the route share the same old material and the same age.)
	local plan = PG.Plan({ old = 998 })
	plan.steps[2].perCraft.mats = { { 4306, 2 } }
	local w = World({ [197] = plan }, { ages = { [998] = 5 * DAY }, age = 3600 })
	local d = w.Draw()
	local n = Counts(d)
	T.eq(n["Prices Over 3 Days Old"], 1, "the old material named once (the card), not again under the totals")
	-- (2026-12-21: a screen apart, so each says its amounts are an estimate; before, the totals were silent.)
	T.eq(n["Estimate · Prices Under a Day Old"], 2, "the estimate's age under the card's amounts and under the totals")
	-- (The age is that of the prices in the amounts: the old one, named above, isn't one of them.)
	T.ok(not d:Has("Estimate · Prices 5 Days Old"), "no age line restating the old price")
end)

T.case("one Check Prices on the page, reading the whole route, the step's first", function()
	local w = World({ [197] = PG.Plan() }, { ahOpen = true })
	local d = w.Draw()
	T.eq(Counts(d)["Check Prices"], 1, "one Estimate · Check Prices row")
	d:Find("Estimate").onClick()
	T.eq(w.checked[1], 4306, "the step's materials first")
	T.eq(#w.checked, 2, "then the route's others (4306 and 2321: the second step's 4306 once)")
end)

T.case("A-B-A: one row marked, the current step", function()
	local plan = PG.Plan()
	local again = {}
	for k, v in pairs(plan.steps[1]) do again[k] = v end
	again.from, again.to, again.learn, again.gate = 190, 200, nil, nil
	table.insert(plan.steps, 3, again)
	local d = World({ [197] = plan }).Draw()
	local marked = 0
	for _, e in ipairs(d.items) do if e.kind == "row" and e.marked then marked = marked + 1 end end
	T.eq(marked, 1, "only the current step's row, not the recipe's later step too")
	T.ok(d:Find("150-165  Spell 3839").marked, "the current one")
end)

-- The real engine on every crafting profession's real data: each page, from skill 1 and from mid
-- skills, has no line twice, no recipe learned twice, no rank twice, one marked row, one Check
-- Prices, steps that follow on (each starts where the last ended), and nothing the card says of
-- the current step (its learn, its cap's rank) repeated in the step list.
T.case("every profession's real route: nothing said twice", function()
	local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
	local CAP = { [1] = 75, [93] = 150, [200] = 225, [150] = 150 }
	for _, line in ipairs({ 171, 164, 333, 202, 165, 197, 185, 129, 356 }) do
		for _, skill in ipairs({ 1, 93, 150, 200 }) do
			local w = RW.World{ line = line, skill = skill, max = CAP[skill], level = 60 }
			w.PriceAll(10)
			local k = 0
			for item in pairs(w.price) do
				k = k + 1
				if k % 5 == 0 then w.grade[item] = "old" end
			end
			local ns = w.ns
			PG.Doc(ns)
			ns.Calc.PriceInfo = function(id)
				if not w.price[id] then return nil end
				return { price = w.price[id], age = w.grade[id] == "old" and 5 * DAY or 7200, grade = w.grade[id] or "fresh" }
			end
			ns.Prices = { CanCheck = function() return skill == 93 end, Checking = function() return nil end,
				Check = function() return true end }
			ns.Tips = { LineName = function(l) return tostring(l) end }
			PG.Load(ns, "RoutePage.lua")
			local plan = w.Route.Solve(line)
			local what = line .. " at " .. skill
			if plan and plan.steps[1] then
				local d = PG.NewDoc()
				ns.RoutePage.Draw(d, { redraw = function() end }, line)
				local lines, learn, ranks, marked, checks = {}, {}, {}, 0, 0
				local inList, last, gate, cardLearn = false, nil, nil, false
				for _, e in ipairs(d.items) do
					if e.kind == "line" then
						-- (The estimate line: the card's and the totals', one each.)
						local most = e.text:find("^Estimate · ") and 2 or 1
						lines[e.text] = (lines[e.text] or 0) + 1
						T.ok(lines[e.text] <= most, what .. ": '" .. e.text .. "' " .. most .. " at most")
					end
					if e.kind == "row" then
						if e.right == "Check Prices" then checks = checks + 1 end
						if e.marked then marked = marked + 1 end
						if e.left == "Steps" then inList = true end
						if not inList and e.left:find("^Capped at") then gate = e.sub:match("^%a+ (%a+)") end
						if not inList and (e.left == "Learn at Trainer" or e.left == "Buy Pattern" or e.left == "Quest") then cardLearn = true end
						local a, b, name = e.left:match("^(%d+)%-(%d+)  (.+)$")
						if inList and a then
							if last then T.eq(tonumber(a), last, what .. ": " .. e.left .. " starts where the last step ended") end
							T.ok(tonumber(a) < tonumber(b), what .. ": " .. e.left .. " is a range")
							last = tonumber(b)
							if e.sub and (e.sub:find("Learn") or e.sub:find("Buy Pattern") or e.sub:find("Quest")) then
								T.ok(not learn[name], what .. ": " .. name .. " learned once")
								learn[name] = true
								T.ok(not (cardLearn and e.marked), what .. ": the current step's learn is the card's only")
							end
						elseif inList and (e.left:find("^Train ") or e.left:find("^Learn ")) then
							T.ok(not ranks[e.left], what .. ": " .. e.left .. " once")
							ranks[e.left] = true
							T.ok(not (gate and e.left:find(gate, 1, true)), what .. ": " .. e.left .. " is the card's cap gate already")
						end
					end
				end
				T.ok(marked <= 1, what .. ": one marked row at most (" .. marked .. ")")
				T.ok(checks <= 1, what .. ": one Check Prices at most")
			end
		end
	end
end)

-- Round 2 fix (PL-QUEST-GATES-CARD): the real engine, not a hand-made gate. Capped at 225 in First
-- Aid or Cooking, the step card's cap gate names the quest that teaches Artisan (Ranks.lua: Triage
-- 6624/6622, Clamlette Surprise 6610) with its state on the right; before, RoutePlan.Dress copied
-- the rank without its quest, so the card read "Learn Artisan" and the list's quest row was hidden.
T.case("capped at a quest rank: the real route's step card names the quest", function()
	local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
	local quests = { on = {} }
	C_QuestLog = { IsQuestFlaggedCompleted = function() return false end,
		IsOnQuest = function(id) return quests.on[id] == true end }
	for _, case in ipairs({ { 129, "A", "Triage", 6624 }, { 129, "H", "Triage", 6622 }, { 185, "A", "Clamlette Surprise", 6610 } }) do
		local line, side, name, id = case[1], case[2], case[3], case[4]
		local w = RW.World{ line = line, side = side, skill = 225, max = 225, level = 60 }
		w.PriceAll(10)
		local ns = w.ns
		PG.Doc(ns)
		ns.Calc.PriceInfo = function() return nil end
		ns.Tips = { LineName = function(l) return tostring(l) end }
		PG.Load(ns, "RoutePage.lua")
		local what = line .. " " .. side
		local plan = w.Route.Solve(line)
		T.ok(plan and plan.steps[1], what .. ": a route past 225")
		local rank = plan and plan.steps[1] and plan.steps[1].gate and plan.steps[1].gate.rank
		T.ok(rank and rank.quest == id and rank.questName == name, what .. ": the plan's cap gate carries quest " .. id)
		local d = PG.NewDoc()
		ns.RoutePage.Draw(d, { redraw = function() end }, line)
		local cap = d:Find("Capped at 225")
		T.ok(cap and cap.sub and cap.sub:find("Quest First: " .. name, 1, true), what .. ": the card says Quest First: " .. name
			.. " (got " .. tostring(cap and cap.sub) .. ")")
		quests.on[id] = true
		d = PG.NewDoc()
		ns.RoutePage.Draw(d, { redraw = function() end }, line)
		cap = d:Find("Capped at 225")
		T.ok(cap and cap.right == "In Quest Log", what .. ": taken, the card says In Quest Log")
		quests.on[id] = nil
		Rules(d, what .. " capped")
	end
	C_QuestLog = nil
end)

T.case("C1: the real Enchanting route, the Copper Rod in the bank: Go to Bank names it", function()
	local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
	local w = RW.World{ line = 333, skill = 1, max = 300 }
	w.Solver.WHOLE = false   -- (test_route_tools' way: the route opens with the rod's step)
	for _, data in pairs(w.ns.Recipes) do
		for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
	end
	w.ns.Store.Count = function(id)
		local n = id == 6217 and 1 or 0
		return { mine = n, bags = 0, bank = n, mail = 0, alts = {}, altTotal = 0 }
	end
	w.SetSkill(1, 300)
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Enchanting" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(333)
	T.ok((plan.steps[1].all.need[6217] or 0) >= 1, "(step 1 makes the Runed Copper Rod)")
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 333)
	local bank = d:Find("Go to Bank")
	T.ok(bank and bank.sub and bank.sub:find(ns.Doc.ItemName(6217), 1, true), "named: " .. tostring(bank and bank.sub))
end)

return T.done()
