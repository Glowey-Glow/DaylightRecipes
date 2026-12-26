-- Card Look (Preview), slice 0c: the Profit tab's read-only view, from its contract
-- (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 2, C7), written before the code.
--   API.RegisterTab(key, label, draw, view): `view` kept as ExtraTabs[key].view; three arguments work as before.
--   view(d) -> { state = "linked" | "nodata" | "noprices" | "working" | "ready", updating, rows, best, stale,
--   ageless, plan, under, note, tip }, and when ready also budget, have (gold) and stats (the search's).
--   The view starts Profit's search itself when the answer is out of date, as the page does: P3 to P7 ask only it.
-- Held against figures worked out by hand from the recipes below, and against what Page.Draw draws at the same moment (mocks_page.lua's doc), never against Profit.Best or
-- Profit.Plan. Real: API.lua's RegisterTab, Profit's Core, Market, Profit and Page. The test's own: the rest of
-- Glowey's Recipes' API in small (recipes, prices, floors). "FAULT": a one-line break the case catches.
-- luacheck: globals DaylightRecipes DaylightRecipesProfitDB CreateFrame GAME
-- luacheck: read globals T ADDON_ROOT
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local DAY = 86400

-- ---- API.lua's RegisterTab, the real one -------------------------------------------------------------------
local host = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), Changed = function() end,
	Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end, state = {} }
PG.Load(host, "API.lua")
local RegisterTab = DaylightRecipes.API.RegisterTab

-- ---- the rest of the API, in small -------------------------------------------------------------------------
local MAT, MAT_AH, MAT_NONE = 1000, 1001, 1009
local RECIPES, KNOWN, PRICE, AGE, DAYS, BIND, FLOORS, prof, hasPrices, version, searched
local VENDOR = { [MAT] = 1000 }
local function Recipe(spell, mat, count, price, o)
	o = o or {}
	local item = 3000 + spell
	RECIPES[spell] = { 197, nil, { mat, count }, { item, 1 } }
	KNOWN[spell] = not o.learn or nil
	PRICE[item], AGE[item], DAYS[item], BIND[item] = price, o.age or 0, o.days or 5, o.bind
end
local function Info(id)
	local p = PRICE[id]
	if not p then return nil end
	local age = AGE[id] or 0
	if age == "none" then age = nil end
	return { price = p, usual = p, age = age, grade = (age == nil or age > DAY) and "stale" or "fresh", days = DAYS[id] or 5,
		need = FLOORS.days, listed = 50, basis = p, basisHow = "median", basisShort = false }
end
local R
R = {
	major = 1, minor = 4, RegisterTab = RegisterTab,
	L = host.L, Plural = host.Plural,
	Price = function(id) return PRICE[id] end,
	PriceInfo = Info,
	Listed = function(id) return PRICE[id] and 50 or nil end,
	HasPrices = function() return hasPrices end,
	Vendor = function(id) return VENDOR[id] end,
	Materials = function(spell) local m = RECIPES[spell][3] return { { m[1], m[2] } } end,
	Output = function(spell) local o = RECIPES[spell][4] return o[1], o[2] end,
	ItemInfo = function(id) return "x", nil, nil, nil, nil, BIND[id] end,
	Recipes = function() searched = searched + 1 return RECIPES end,
	Known = function() return KNOWN end,
	Cooldown = function() return false end, ReadyIn = function() return nil end, Automatic = function() return false end,
	LearnAt = function() return 50 end,
	TrainerCost = function(spell) return not KNOWN[spell] and 5000 or nil end,
	Faction = function() return "A" end, VariantFaction = function() return nil end,
	Profession = function() return prof end,
	Version = function() return version end,
	Queue = function() end, SetTab = function() end, Redraw = function() end, Print = function() end,
	Money = function(c) return math.floor(c) .. "c" end,
	ItemName = function(id) return "Item " .. id end,
	RecipeName = function(spell) return "Recipe " .. spell end,
	Color = function() return 1, 1, 1 end,
	PricesNote = function(d) d:Line("where the prices come from") end,
	Grade = function(age) return age == nil and "stale" or age <= DAY and "fresh" or "stale" end,
	PlanCost = function(id, n)
		if VENDOR[id] then return VENDOR[id] * n, true, "exact", "vendor" end
		if PRICE[id] then return PRICE[id] * n, false, "fresh", "auction" end
		return nil, false, "none"
	end,
	Floors = function() return { margin = FLOORS.margin, craft = FLOORS.craft, plan = FLOORS.plan, days = FLOORS.days } end,
	FloorChoices = function() return {} end,
	Basis = function() return "median" end, BasisWord = function() return "Median (14 Days)" end,
	BasisChoices = function() return { { key = "median", label = "Median", word = "Median (14 Days)" } } end,
	Coverage = function() return { basis = "median", total = 0, short = 0, none = 0 } end,
	DataNote = function(days, need) if days < (need or 3) then return ("Price Days: %d of 14"):format(days) end end,
	Duration = function() return 3, "24 Hours" end,
	CanCheckPrices = function() return false end,
}
function R.MakeOrBuy(id, n)
	local c, exact, grade, how = R.PlanCost(id, n)
	return c, exact, grade, {}, how, how == "auction"
end
function R.Worth(spell)
	local item, m = RECIPES[spell][4][1], RECIPES[spell][3]
	local cost, exact, _, how = R.PlanCost(m[1], m[2])
	local out = { itemID = item, count = 1, routes = {}, unpriced = {}, cost = cost, costAH = how == "auction", costExact = exact }
	if PRICE[item] then
		local r = { label = "Auction House", value = math.floor(PRICE[item] * 0.95), cost = cost, info = Info(item) }
		if cost then r.profit = r.value - cost r.margin = r.profit / cost end
		out.routes[1] = r
	end
	return out
end
function R.WorthIt(spell)
	local w = R.Worth(spell)
	local r = w.routes[1]
	if not r then return false, { "price" }, {} end
	local fails = {}
	if not r.profit then fails[1] = "price" end
	if r.info.days < FLOORS.days then fails[#fails + 1] = "days" end
	if r.profit and r.margin < FLOORS.margin then fails[#fails + 1] = "margin" end
	if r.profit and r.profit < FLOORS.craft then fails[#fails + 1] = "craft" end
	return #fails == 0, fails, { confidence = "likely", exact = w.costExact }
end

-- The recipes: 101 the best; 102 a price two days old; 103 to learn; 104 far past its materials; 105 under the
-- floors; 106 binds when made; 107 seen on one day only; 108 a price with no age; 109 a material with no price.
local function Fresh()
	RECIPES, KNOWN, PRICE, AGE, DAYS, BIND = {}, {}, {}, {}, {}, {}
	PRICE[MAT_AH] = 600
	Recipe(101, MAT, 1, 3000)
	Recipe(102, MAT_AH, 2, 2800, { age = 2 * DAY })
	Recipe(103, MAT, 1, 2500, { learn = true })
	Recipe(104, MAT, 1, 100000)
	Recipe(105, MAT, 1, 1000)
	Recipe(106, MAT, 1, 2600, { bind = 1 })
	Recipe(107, MAT, 1, 2400, { days = 1 })
	Recipe(108, MAT, 1, 2200, { age = "none" })
	Recipe(109, MAT_NONE, 1, 2000)
	FLOORS = { margin = 0.10, craft = 1, plan = 1, days = 3 }
	prof, hasPrices, searched = { line = 197, skill = 200, max = 225, linked = false }, true, 0
	version = (version or 0) + 1
	GAME.money = 10000000
	DaylightRecipesProfitDB = { scope = "all" }
end
Fresh()

DaylightRecipes = { API = R }
local frames, make = {}, CreateFrame
function CreateFrame(...)
	local f = make(...)
	frames[#frames + 1] = f
	return f
end
local ns = {}
for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do PG.Load(ns, "DaylightRecipesProfit/" .. file) end
local tab = host.ExtraTabs and host.ExtraTabs.profit or {}

-- Every frame's OnUpdate until the search has ended.
local function Work()
	for _ = 1, 2000 do
		local any = false
		for _, f in ipairs(frames) do
			local up = f:GetScript("OnUpdate")
			if up and f:IsShown() then any = true up(f, 0.016) end
		end
		if not any then return end
	end
	error("the search never ended")
end
local function View()
	local d = PG.NewDoc()
	local v = tab.view(d)
	T.eq(type(v), "table", "a view")
	T.eq(#d.items, 0, "the view draws nothing itself")
	return v
end

-- The page, by heading: { [heading] = { rows and lines } }, "" before the first.
local function Drawn(all)
	local d = PG.NewDoc()
	d.state.profitMore = all or nil
	tab.draw(d, { pick = function() end, pickMissing = function() end })
	local out, at = { [""] = {} }, ""
	for _, e in ipairs(d.items) do
		if e.kind == "heading" then at = e.text out[at] = {} else table.insert(out[at], e) end
	end
	return out, d
end
local function Rows(part)
	local out = {}
	for _, e in ipairs(part or {}) do if e.kind == "row" and e.left:find("^Item ") then out[#out + 1] = e end end
	return out
end
-- A tooltip as text.
local function Tip(fn)
	local out = {}
	local function Say(_, a, b) out[#out + 1] = tostring(a) .. (type(b) == "string" and "|" .. b or "") end
	fn({ AddLine = Say, AddDoubleLine = Say, SetItemByID = Say, SetSpellByID = Say })
	return table.concat(out, "\n")
end
local function SameRows(v, list, drawn, what)
	T.eq(#list, #drawn, what .. ": how many")
	for i, r in ipairs(list) do
		local e, name = drawn[i], what .. " " .. i
		T.eq("Item " .. r.itemID, e.left, name .. ": which recipe")
		T.eq(R.Money(r.profit), e.right, name .. ": its profit")
		local note, warn = v.note(r)
		T.eq("Profit per Craft (Estimate)" .. (note and " · " .. note or ""), e.sub, name .. ": its note")
		T.eq(warn and "WARN" or "OFF", e.subInk, name .. ": the note's ink")
		T.eq(Tip(v.tip(r, v.plan.why[r])), Tip(e.tip), name .. ": its tooltip")
	end
end
local function Count(part, pattern)
	for _, e in ipairs(part or {}) do
		if e.kind == "line" and e.text:find(pattern) then return tonumber(e.text:match("%d+")) or 1 end
	end
	return 0
end

-- The whole of a ready view against the page.
local function Same(what)
	local v = View()
	T.eq(v.state, "ready", what .. ": ready")
	local page = Drawn(true)
	SameRows(v, v.best, Rows(page["Best Profit"]), what .. ", Best Profit")
	T.eq(v.stale or 0, Count(page["Best Profit"], "stale prices%. Rescan"), what .. ": recipes with a stale price")
	T.eq(v.ageless == true, Count(page["Best Profit"], "Price age not known") > 0, what .. ": a price with no age")
	SameRows(v, v.rows, Rows(page["Recipes That Sell for More"]), what .. ", the list")
	T.eq(v.under or 0, Count(page["Recipes That Sell for More"], "under the floors"), what .. ": under the floors")
	local picks = Rows(page["Plan"])
	T.eq(#v.plan.picks, #picks, what .. ", the plan: how many")
	for i, p in ipairs(v.plan.picks) do
		T.eq(("Item %d x %d"):format(p.row.itemID, p.n) .. " " .. R.Money(p.profit), picks[i].left .. " " .. picks[i].right, what .. ", the plan " .. i)
	end
	local cost, profit
	for _, e in ipairs(page["Plan"]) do
		if e.kind == "row" and e.left:find("^Total Crafting") then cost = e.right end
		if e.kind == "row" and e.left:find("^Profit If All Sell") then profit = e.right end
	end
	T.eq(#v.plan.picks > 0 and R.Money(v.plan.cost) or nil, cost, what .. ", the plan: its cost")
	T.eq(#v.plan.picks > 0 and R.Money(v.plan.profit) or nil, profit, what .. ", the plan: its profit")
	-- (1000 gold on hand, half of it to spend: Profit's own share until one is picked.)
	T.ok(v.have == 1000 and v.budget == 500, what .. ": the gold on hand and what of it the plan may spend")
	T.eq(page["Plan"][1].text, "Up to 5000000c of 10000000c.", what .. ": as the page says it")
	T.ok(type(v.stats) == "table" and v.stats.under == v.under, what .. ": the search's own counts")
	T.eq(v.updating, false, what .. ": nothing newer under way")
	return v
end

-- ---- RegisterTab -------------------------------------------------------------------------------------------
-- FAULT: `if type(view) ~= "function" then return false end`; or forget `view = view`.
T.case("P1 RegisterTab: three arguments as before, a fourth kept", function()
	local function draw() end
	local function view() end
	T.eq(RegisterTab("plain", "Plain", draw), true, "three arguments: taken")
	local t = host.ExtraTabs.plain
	T.ok(t.draw == draw and t.label == "Plain" and t.view == nil, "its page and words; no view")
	T.eq(RegisterTab("carded", "Carded", draw, view), true, "four: taken")
	T.eq(host.ExtraTabs.carded.view, view, "its view kept")
	T.eq(RegisterTab("carded", "Other", view, draw), false, "a taken key: refused")
	T.ok(host.ExtraTabs.carded.draw == draw and host.ExtraTabs.carded.view == view, "and the first one's kept")
	T.ok(RegisterTab(5, "x", draw, view) == false and RegisterTab("x", "x", nil, view) == false, "no key or no page: refused, as before")
	T.ok(type(tab.draw) == "function" and type(tab.view) == "function", "Profit registers both")
end)

-- ---- the states --------------------------------------------------------------------------------------------
-- FAULT: ask Profit.Peek before the checks; or swap two states.
T.case("P2 linked, no data, no prices: said, and no search started", function()
	Fresh()
	prof.linked = true
	T.eq(View().state, "linked", "another player's recipes")
	T.ok(select(2, Drawn()):Has("Another player's recipes"), "(as the page)")
	prof = nil
	T.eq(View().state, "nodata", "no profession")
	T.ok(select(2, Drawn()):Has("No recipe data for this profession."), "(as the page)")
	Fresh()
	hasPrices = false
	T.eq(View().state, "noprices", "no Auction House prices")
	T.ok(select(2, Drawn()):Has("Needs Auction House prices"), "(as the page)")
	Work()
	T.eq(searched, 0, "nothing searched")
	prof.linked = true
	T.eq(View().state, "linked", "linked first, whatever the prices")
end)

-- FAULT: state = "working" whenever Peek says it works, also with an answer kept; or `updating` left out.
T.case("P3 working, ready, updating", function()
	Fresh()
	prof.line = 164   -- (no answer kept for it)
	for spell in pairs(RECIPES) do RECIPES[spell][1] = 164 end
	local v = View()
	T.eq(v.state, "working", "nothing yet")
	T.ok(v.rows == nil and v.best == nil and v.plan == nil, "no rows, best or plan with it")
	T.ok(type(v.note) == "function" and type(v.tip) == "function", "its words are there in every state")
	T.ok(select(2, Drawn()):Has("Working out what sells"), "(as the page)")
	Work()
	v = View()
	T.ok(v.state == "ready" and not v.updating, "worked out")
	T.ok(not select(2, Drawn()):Has("Updating prices"), "(as the page)")
	version = version + 1
	v = View()
	T.ok(v.state == "ready" and v.updating == true and #v.rows > 0, "prices moved: the old answer, updating")
	T.ok(select(2, Drawn()):Has("Updating prices"), "(as the page)")
	Work()
	T.ok(not View().updating, "done")
end)

-- ---- ready -------------------------------------------------------------------------------------------------
-- FAULT: rows = found.stats; best = the first three of rows; under = #rows; note = Warnings; tip without `why`.
T.case("P4 ready: the page's best, plan, list, notes and tooltips", function()
	Fresh()
	View()
	Work()
	local v = Same("every kind")
	T.eq(#v.rows, 6, "six clear the floors")
	T.eq(#v.best, 3, "three best")
	T.ok(v.stale == 1 and v.ageless == true and v.under == 1, "one stale, one with no age, one under")
	for _, r in ipairs(v.rows) do T.ok(r.itemID ~= 3106, "what binds when made is not in it") end
	T.ok(#v.plan.picks > 0, "a plan")
end)

-- By hand: a sale is the price less 5%, the materials 1000 (102: two at 600). 101 2850 - 1000; 102 2660 - 1200;
-- 103 2375 - 1000; 107 2280 - 1000; 108 2090 - 1000; 104 95000 - 1000. 105 makes 950 - 1000, a loss: under the floors.
local HAND = { [101] = 1850, [102] = 1460, [103] = 1375, [104] = 94000, [107] = 1280, [108] = 1090 }
-- FAULT: way.profit = way.value (the materials left out); or the cut taken twice; or no thin or suspect test in the sort.
T.case("P4b the same, by hand: which recipes, in what order, what each makes", function()
	Fresh()
	View()
	Work()
	local v = View()
	local function Is(list, want, what)
		local got = {}
		for i, r in ipairs(list) do
			got[i] = r.spell
			T.eq(r.profit, HAND[r.spell], what .. ": the profit of " .. r.spell)
			T.eq(r.itemID, 3000 + r.spell, what .. ": what " .. r.spell .. " makes")
		end
		T.eq(table.concat(got, " "), want, what .. ": which, in order")
	end
	-- (Most profit first; then 107, seen on one day only; last 104, over six times its materials.)
	Is(v.rows, "101 102 103 108 107 104", "the list")
	-- (102's price is two days old, 104's not to be believed.)
	Is(v.best, "101 103 108", "Best Profit")
	local seen = {}
	for _, p in ipairs(v.plan.picks) do
		seen[p.row.spell] = true
		T.eq(p.profit, p.n * HAND[p.row.spell], "the plan: " .. p.n .. " of " .. p.row.spell)
	end
	T.ok(seen[101] and not seen[103] and not seen[104], "planned: the best; never one to learn, or a price not to be believed")
end)

-- FAULT: plan = nil when it has no picks.
T.case("P5 no plan clears the floors: an empty plan with its shortfall, the list as it is", function()
	Fresh()
	View()
	Work()
	FLOORS.plan = 1000000000
	local v = Same("Least per Plan out of reach")
	T.ok(#v.plan.picks == 0 and (v.plan.short or 0) > 0, "no picks, what it missed by")
	T.ok(#v.rows == 6, "the list stays")
end)

-- FAULT: cut rows at the page's first 25.
T.case("P6 thirty recipes: all of them, whatever the page has open", function()
	Fresh()
	for i = 1, 30 do Recipe(200 + i, MAT, 1, 2600 + i) end
	version = version + 1
	View()
	Work()
	local v = Same("thirty more")
	T.eq(#v.rows, 36, "36 rows")
	T.eq(#Rows(Drawn()["Recipes That Sell for More"]), 25, "(the page shows 25 first)")
end)

-- FAULT: found.stats.under left nil when the list is empty.
T.case("P7 nothing sells for more: ready, with empty lists", function()
	Fresh()
	-- (Another profession, with no answer kept: the last case's rows are recipes this one hasn't, and a kept answer is drawn
	-- until the new one is there. In the game a recipe never goes.)
	for spell in pairs(RECIPES) do if spell ~= 105 then RECIPES[spell] = nil end end
	prof.line, RECIPES[105][1] = 164, 164
	T.eq(View().state, "working", "(no answer kept for it)")
	Work()
	local v = Same("only one under the floors")
	T.ok(#v.rows == 0 and #v.best == 0 and #v.plan.picks == 0 and v.under == 1, "no rows, one under")
end)

return T.done()
