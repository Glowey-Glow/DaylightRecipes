-- The profit search and plan (Profit.lua), what the market says (Market.lua) and the page
-- (Page.lua), on the plugin's real files over a stand-in for Glowey's Recipes' API
-- (DaylightRecipes.API, minor 2): prices, recipes, what's known, the floors and the queue are the
-- test's own. The stand-in's Worth / WorthIt / MakeOrBuy / PlanCost follow Calc.lua's rules in
-- small; test_real.lua runs the same plugin on Glowey's Recipes' real Calc.lua.
-- luacheck: globals T ADDON_ROOT DaylightRecipes DaylightRecipesProfitDB GetLocale DEFAULT_CHAT_FRAME GetMoney
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/Market.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "Market.lua not found")
local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end

local floor = math.floor
local DAY = 86400
local clock = 100 * DAY + 3600
function time() return clock end
local AHP, AGE, QTY, VENDOR, DAYS, USUAL, STEPS = {}, {}, {}, {}, {}, {}, {}
local BIND = {}       -- itemID -> the game's bind type (1: bound on pickup, as made)
local NODATA = {}     -- itemID -> true: the game hasn't the item's data yet
local WAITED = {}     -- itemID -> true: the page asked for it (R.ItemName with the doc)
local SHOWING = {}    -- tab key -> on show (R.Showing, when the case gives it)
local COOLDOWN = {}   -- spell -> true: a recipe with a cooldown
local READY = {}      -- spell -> seconds until it's ready (0 or nil: ready)
local DEPOSIT = {}    -- itemID -> the deposit the game says (R.Deposit)
local INK = { OFF = 0.5 }
local PRINTED = {}
local CHECK = { can = false, asked = nil, done = nil }   -- Check Prices: can start, ids asked, its onDone
-- AUTOUSUAL: every priced item has three days at its price now, so a usual price (the plan's cases).
local AUTOUSUAL = true
local KNOWN = { [100] = true, [101] = true, [103] = true }
local RECIPES = {
	[100] = { 197, nil, { 1000, 2 }, { 2000, 1 } },             -- a bolt: 2 cloth
	[101] = { 197, nil, { 2000, 3, 1001, 1 }, { 3000, 1 } },    -- a shirt: 3 bolts, 1 thread
	[102] = { 197, nil, { 1000, 5 }, { 3001, 1 } },             -- a cloak, from a trainer
	[103] = { 197, nil, { 1000, 1 }, { 3002, 1 } },             -- priced far past its materials
	[200] = { 164, nil, { 1000, 1 }, { 4000, 1 } },             -- another profession's
}
local version = 1
local LEARNAT, SKILL = {}, 200
local queue, tabs = {}, {}
-- The floors (Glowey's Recipes' settings). Loose ones for the cases about other rules; the owner's
-- defaults for the cases about the floors.
local FLOORS
local function Loose() FLOORS = { margin = 0.10, craft = 1, plan = 1, days = 3 } end
local function Defaults() FLOORS = { margin = 0.20, craft = 2500, plan = 20000, days = 3 } end
Loose()

local function Usable(g) return g == "exact" or g == "fresh" or g == "stale" end
-- Price Basis (Glowey's Recipes' setting): median (the usual price, else the price now: short),
-- lowest (the price now, else the usual one), average (here: as median).
local BASIS = "median"
local COVERAGE, COVERED = nil, 0
local function BasisOf(info)
	if not info then return nil end
	if BASIS == "lowest" then
		if info.price then return info.price, "lowest", false end
		if info.usual then return info.usual, "median", true end
		return nil
	end
	if info.usual then return info.usual, BASIS, false end
	if info.price then return info.price, "lowest", true end
end
local function Grade(age)
	if age == nil then return "stale" end
	if age <= DAY then return "fresh" end
	if age <= 3 * DAY then return "stale" end
	if age <= 14 * DAY then return "old" end
	return "none"
end
local function Info(id)
	local p = AHP[id]
	local days = DAYS[id] or (AUTOUSUAL and p and 3) or 0
	local usual = USUAL[id] or (AUTOUSUAL and p and days >= 3 and p) or nil
	if not p and not usual then return nil end
	local age = AGE[id]
	if age == false then age = nil elseif age == nil then age = 0 end
	local grade = p and (STEPS[id] and "exact" or Grade(age)) or "none"
	local out = { price = p, age = age, grade = grade, days = days, usual = usual, listed = QTY[id], need = FLOORS.days }
	out.basis, out.basisHow, out.basisShort = BasisOf(out)
	return out
end
-- Calc.PlanCost in small: a vendor exact; the Auction House at Price Basis (an Estimate), or its
-- price steps (exact); over three days old or none: nil.
local function PlanCost(id, n)
	local v = VENDOR[id]
	local info = Info(id)
	local unit
	if info and info.price and Usable(info.grade) then
		unit = STEPS[id] and info.price or info.basis
	end
	if unit and (not v or unit < v) then return floor(unit * n + 0.5), STEPS[id] == true, info.grade, "auction" end
	if v then return floor(v * n + 0.5), true, "exact", "vendor" end
	return nil, false, info and info.grade or "none"
end
-- Calc.MakeOrBuy in small: this profession's recipes known, depth down, a cooldown maker one craft.
local function MOB(id, n, depth, line, busy)
	local bc, bex, bg, bhow = PlanCost(id, n)
	-- (The fifth: an Auction House price is in it.)
	local best = bc and { bc, bex, bg, bhow, bhow == "auction" } or nil
	if depth > 0 and line and not busy[id] then
		busy[id] = true
		local spells = {}
		for spell in pairs(RECIPES) do spells[#spells + 1] = spell end
		table.sort(spells)
		for _, spell in ipairs(spells) do
			local data = RECIPES[spell]
			if data[1] == line and data[4][1] == id and KNOWN[spell] and not (COOLDOWN[spell] and (READY[spell] or 0) > 0) then
				local each = data[4][2] or 1
				local crafts, rest = n / each, 0
				if COOLDOWN[spell] and crafts > 1 then crafts, rest = 1, n - each end
				local total, ex, ok, ah = 0, true, true, false
				for i = 1, #data[3], 2 do
					local r = MOB(data[3][i], data[3][i + 1] * crafts, depth - 1, line, busy)
					if not r[1] then ok = false break end
					total, ex, ah = total + r[1], ex and r[2], ah or r[5]
				end
				if ok and rest > 0 then
					local rc, rex, _, rhow = PlanCost(id, rest)
					if rc then total, ex, ah = total + rc, ex and rex, ah or rhow == "auction" else ok = false end
				end
				if ok and (not best or total < best[1]) then best = { total, ex, "fresh", spell, ah } end
			end
		end
		busy[id] = nil
	end
	return best or { nil, false, bg or "none" }
end

local Self      -- (the stand-in itself, for its own calls)
local R = {
	major = 1,
	minor = 2,
	L = setmetatable({}, { __index = function(_, k) return k end }),
	Plural = function(n, one, many) return n == 1 and one or many end,
	Price = function(id) return AHP[id] end,
	Listed = function(id) return QTY[id] end,
	HasPrices = function() return true end,
	Vendor = function(id) return VENDOR[id] end,
	Materials = function(spell)
		local m, out = RECIPES[spell][3], {}
		for i = 1, #m, 2 do out[#out + 1] = { m[i], m[i + 1] } end
		return out
	end,
	Output = function(spell) local o = RECIPES[spell][4] return o[1], o[2] end,
	ItemInfo = function(id)
		if NODATA[id] then return nil end
		return "x", nil, nil, nil, nil, BIND[id]
	end,
	Recipes = function() return RECIPES end,
	Cooldown = function(spell) return COOLDOWN[spell] == true end,
	ReadyIn = function(spell)
		if not COOLDOWN[spell] then return nil end
		local s = READY[spell] or 0
		if s <= 0 then return 0, nil end
		return s, ("%dh %dm"):format(floor(s / 3600), floor(s % 3600 / 60))
	end,
	Known = function() return KNOWN end,
	Automatic = function() return false end,
	LearnAt = function(spell) local v = LEARNAT[spell] if v == false then return nil end return v or 0 end,
	TrainerCost = function(spell) return spell == 102 and 5000 or nil end,
	Faction = function() return "A" end,
	VariantFaction = function() return nil end,
	Profession = function() return { line = 197, skill = SKILL, max = 225, linked = false } end,
	Version = function() return version end,
	Queue = function(spell, count)
		for _, e in ipairs(queue) do
			if e.spell == spell then e.count = e.count + count return end
		end
		queue[#queue + 1] = { spell = spell, count = count }
	end,
	Queued = function(spell)
		for _, e in ipairs(queue) do if e.spell == spell then return e.count end end
		return 0
	end,
	Crafted = function() return 0 end,
	RegisterTab = function(key, label, draw) tabs[key] = { label = label, draw = draw } return true end,
	SetTab = function() end,
	Redraw = function() end,
	Money = function(c) return tostring(floor(c)) end,
	ItemName = function(id, d)
		if d and NODATA[id] then WAITED[id] = true end
		return "Item " .. id
	end,
	RecipeName = function(spell) return "Recipe " .. spell end,
	Color = function(ink) local v = INK[ink] or 1 return v, v, v end,
	PricesNote = function() end,
	Print = function(msg) PRINTED[#PRINTED + 1] = msg end,
	PriceInfo = function(id) return Info(id) end,
	Grade = function(age) return Grade(age) end,
	PlanCost = function(id, n) return PlanCost(id, n or 1) end,
	MakeOrBuy = function(id, n, depth, line)
		local r = MOB(id, n or 1, depth or 2, line, {})
		return r[1], r[2], r[3], {}, r[4], r[5] == true
	end,
	Worth = function(spell)
		local data = RECIPES[spell]
		local id, count = data[4][1], data[4][2] or 1
		local out = { itemID = id, count = count, routes = {}, unpriced = {} }
		local total, ok, ex, ah = 0, true, true, false
		for i = 1, #data[3], 2 do
			local c, e, _, _, _, byAH = Self.MakeOrBuy(data[3][i], data[3][i + 1], 2, data[1])
			if c then total, ex, ah = total + c, ex and e, ah or byAH else ok = false end
		end
		if ok then out.cost, out.costAH = total, ah end
		out.costExact = ok and ex
		local info = Info(id)
		if info and info.price and Usable(info.grade) then
			local each = info.basis or info.price
			local r = { label = "Auction House", value = floor(each * count * 0.95 + 0.5), cost = out.cost, info = info,
				grade = info.grade }
			if out.cost then
				r.profit = r.value - out.cost
				r.margin = out.cost > 0 and r.profit / out.cost or nil
			end
			out.routes[1] = r
		end
		return out
	end,
	WorthIt = function(spell, label)
		local w = Self.Worth(spell)
		local route = label == "Auction House" and w.routes[1] or nil
		if not route then return false, { "price" }, {} end
		local fails = {}
		local info = route.info
		if not route.profit then fails[#fails + 1] = "price" end
		if (info.days or 0) < FLOORS.days then fails[#fails + 1] = "days" end
		if type(info.listed) == "number" and info.listed < 1 then fails[#fails + 1] = "listed" end
		if route.profit then
			if not route.margin or route.margin < FLOORS.margin then fails[#fails + 1] = "margin" end
			if route.profit < FLOORS.craft then fails[#fails + 1] = "craft" end
		end
		local sure = w.costExact and (info.days or 0) >= 5 and info.age ~= nil and info.age <= DAY
		return #fails == 0, fails, { profit = route.profit, margin = route.margin,
			confidence = sure and "sure" or "likely", exact = w.costExact, days = info.days, need = FLOORS.days }
	end,
	Floors = function() return { margin = FLOORS.margin, craft = FLOORS.craft, plan = FLOORS.plan, days = FLOORS.days } end,
	SetFloor = function(key, value)
		FLOORS[key] = value
		version = version + 1
		return true
	end,
	FloorChoices = function()
		return { { key = "profitMargin", field = "margin", default = 0.20, choices = { 0.10, 0.20, 0.30, 0.50 } },
			{ key = "profitCraft", field = "craft", default = 2500, choices = { 500, 2500, 10000, 50000 } },
			{ key = "profitPlan", field = "plan", default = 20000, choices = { 10000, 20000, 50000, 100000 } },
			{ key = "profitDays", field = "days", default = 3, choices = { 2, 3, 5, 7 } } }
	end,
	Basis = function(id)
		if id == nil then return BASIS end
		return BasisOf(Info(id))
	end,
	SetBasis = function(key)
		if key ~= "median" and key ~= "lowest" and key ~= "average" then return false end
		BASIS = key
		version = version + 1
		return true
	end,
	BasisChoices = function()
		return { { key = "median", label = "Median", word = "Median (14 Days)" },
			{ key = "lowest", label = "Lowest Posting", word = "Lowest Posting" },
			{ key = "average", label = "7-Day Average", word = "7-Day Average" } }
	end,
	BasisWord = function(key)
		return key == "lowest" and "Lowest Posting" or key == "average" and "7-Day Average" or "Median (14 Days)"
	end,
	-- (The count: the case sets COVERAGE (else all covered once counted); a call asks for one,
	-- counted in COVERED, done at once.)
	BasisCoverage = function(fn)
		COVERED = COVERED + 1
		COVERAGE = COVERAGE or { basis = BASIS, total = 0, short = 0, none = 0 }
		if fn then fn(COVERAGE) end
		return true
	end,
	Coverage = function() return COVERAGE end,
	CoverageLines = function() return {} end,
	DataNote = function(days, need)
		if type(days) ~= "number" or days >= (need or FLOORS.days) then return nil end
		if days <= 0 then return "No Price History" end
		return ("Price Days: %d of 14"):format(days)
	end,
	Duration = function() return 3, "24 Hours" end,
	CanCheckPrices = function() return CHECK.can end,
	CheckPrices = function(ids, onDone)
		CHECK.asked, CHECK.done = ids, onDone
		return true
	end,
	Deposit = function(id) return DEPOSIT[id] end,
}
Self = R
DaylightRecipes = { API = R }
DaylightRecipesProfitDB = nil

-- (Every frame the plugin makes, and the one-shot timers it asks for.)
local FRAMES, TIMERS = {}, {}
local makeFrame = CreateFrame
function CreateFrame(...)
	local f = makeFrame(...)
	FRAMES[#FRAMES + 1] = f
	return f
end
C_Timer.After = function(delay, fn) TIMERS[#TIMERS + 1] = { delay = delay, fn = fn } end

local ns = {}
for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do
	assert(loadstring(read(file), "@" .. file))("DaylightRecipesProfit", ns)
end
local Market, Profit = ns.Market, ns.Profit

local function Prices()
	AHP = { [1000] = 100, [1001] = 50, [2000] = 400, [3000] = 1000, [3001] = 600, [3002] = 100000 }
	AGE, VENDOR, DAYS, USUAL, STEPS, COOLDOWN, READY, DEPOSIT = {}, {}, {}, {}, {}, {}, {}, {}
	-- (Fifty of each product listed: the market takes a tenth, five.)
	QTY = { [2000] = 50, [3000] = 50, [3001] = 50, [3002] = 50 }
	AUTOUSUAL = true
	CHECK.can, CHECK.asked, CHECK.done = false, nil, nil
	Loose()
	version = version + 1
	DaylightRecipesProfitDB = {}
end

local function Row(found, spell)
	for _, r in ipairs(found.rows) do if r.spell == spell then return r end end
end
local function Pick(plan, spell)
	for _, p in ipairs(plan.picks) do if p.row.spell == spell then return p end end
end

local function PlayFrames(most)
	for n = 0, most do
		local any = false
		for _, f in ipairs(FRAMES) do
			if f.shown and f.scripts.OnUpdate then
				any = true
				f.scripts.OnUpdate(f, 0.016)
			end
		end
		if not any then return n end
	end
	return nil
end

local function Recorder()
	local d = { state = {}, items = {} }
	local function put(kind)
		return function(self, a, b, c) self.items[#self.items + 1] = { kind = kind, a = a, b = b, c = c } end
	end
	d.Line, d.Heading, d.Row, d.Buttons, d.Pickers, d.Gap = put("line"), put("heading"), put("row"), put("buttons"), put("pickers"), put("gap")
	return d
end
local function Drawn(d, kind, text)
	for _, it in ipairs(d.items) do
		if it.kind == kind and (text == nil or it.a == text or (type(it.a) == "table" and it.a.left == text)) then return it end
	end
end
local function DrawDone()
	local wasRedraw = R.Redraw
	R.Redraw = function() end
	ns.Page.Draw(Recorder(), { pick = function() end })
	PlayFrames(50)
	local d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	R.Redraw = wasRedraw
	return d
end
local function Lines(d)
	local out = {}
	for _, it in ipairs(d.items) do if it.kind == "line" then out[#out + 1] = it.a end end
	return out
end
local function Says(d, text)
	for _, t in ipairs(Lines(d)) do if t == text then return true end end
	return false
end
ns._DrawDone, ns._Drawn, ns._Lines, ns._Says = DrawDone, Drawn, Lines, Says

-- ---------------------------------------------------------------------------------------------
-- The search
-- ---------------------------------------------------------------------------------------------

T.case("the search: Glowey's Recipes' numbers, a suspect price last", function()
	Prices()
	local found = Profit._Search(197, "known")
	local shirt = Row(found, 101)
	T.ok(shirt, "the shirt clears the floors")
	T.eq(shirt.cost, 650, "three bolts made from cloth (200 each, not 400 bought) and a thread: R.Worth's cost")
	T.eq(shirt.sale, 950, "1000 less the 5% cut: R.Worth's value")
	T.eq(shirt.profit, 300, "its profit")
	T.ok(Row(found, 100), "the bolt (380 for 200)")
	T.ok(Row(found, 103).suspect, "a price over six times its materials is marked")
	T.eq(Row(found, 102), nil, "a recipe not known isn't searched by default")
	T.eq(Row(found, 200), nil, "another profession's recipe isn't either")
	-- D11: the suspect row (99,900 profit) sorts last, not first.
	T.eq(found.rows[1].spell, 101, "the best clean profit first (the shirt), not the suspect price")
	T.eq(found.rows[#found.rows].spell, 103, "the suspect price last")
end)

T.case("a recipe the player ignores (Ignore Camping Crafts) is never searched", function()
	Prices()
	DaylightRecipes.API.Ignored = function(spell) return spell == 101 end
	local found = Profit._Search(197, "known")
	DaylightRecipes.API.Ignored = nil
	T.eq(Row(found, 101), nil, "the ignored shirt: no row")
	T.ok(Row(found, 100), "the bolt stays")
	T.ok(Row(Profit._Search(197, "known"), 101), "not ignored: back")
end)

T.case("Learnable Too: the trainer's recipe, what learning it costs and how many crafts pay it back", function()
	Prices()
	local cloak = Row(Profit._Search(197, "all"), 102)
	T.ok(cloak and not cloak.known, "the cloak shows, as one to learn")
	T.eq(cloak.learn, 5000, "its trainer's fee")
	T.eq(cloak.learnHow, "trainer", "from a trainer")
	-- D10: 5000 to learn, 70 profit a craft (570 - 500): 72 crafts.
	T.eq(cloak.payback, 72, "pays back in 72 crafts")
	T.eq(ns.Page._Warnings(cloak)[1].text, "Learn It First, Pays Back in 72 Crafts", "said on its line")
end)

T.case("Learnable Too: only the recipes the skill can learn now", function()
	Prices()
	LEARNAT[102] = 210
	T.eq(Row(Profit._Search(197, "all"), 102), nil, "asks 210 of a 200 skill: not listed")
	SKILL = 210
	T.ok(Row(Profit._Search(197, "all"), 102), "at 210 it is")
	LEARNAT[102] = false
	T.eq(Row(Profit._Search(197, "all"), 102), nil, "what it asks isn't known: not listed")
	LEARNAT[102], SKILL = nil, 200
	T.ok(Row(Profit._Search(197, "known"), 101), "what's known is listed whatever it asks")
end)

-- ---------------------------------------------------------------------------------------------
-- The floors (owner, 2026-12-07): 20% margin, 25s per craft, 2g per plan, 3 price days
-- ---------------------------------------------------------------------------------------------

-- D1: "3c for gold". A profit under the floors is no row: one count line and Change Floors.
T.case("D1: a 2c profit is no row; one count line and the Change Floors link", function()
	Prices()
	Defaults()
	-- The cloak, known: 5 cloth at 100 (500); sold at 528 after the cut is 501.6 -> 502: 2c.
	KNOWN[102] = true
	AHP[3001] = 528
	version = version + 1
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 102), nil, "the 2c cloak is not a row")
	T.ok(found.stats.under >= 1, "counted under the floors")
	local d = ns._DrawDone()
	T.eq(ns._Drawn(d, "row", "Item 3001"), nil, "nor drawn")
	local n = found.stats.under
	T.ok(ns._Says(d, (n == 1 and "%d recipe under the floors." or "%d recipes under the floors."):format(n)),
		"the count line: " .. table.concat(ns._Lines(d), " | "))
	local link = ns._Drawn(d, "row", "Change Floors")
	T.ok(link and link.a.leftInk == "ACCENT" and link.a.onClick, "a Change Floors link, a row a controller reaches")
	local topped = false
	d.Top = function() topped = true end
	link.a.onClick()
	T.ok(topped, "it scrolls to the floors' pickers at the top")
	KNOWN[102] = nil
end)

-- D2 (a): margin 19.8% and 22s per craft: under Least Return and Least per Craft.
T.case("D2: 22s per craft at 19.8% is under the floors; no usual price is 1 craft (D4)", function()
	Prices()
	Defaults()
	-- One recipe: 111 cloth at 100 = 11100; sold at 14000 -> 13300 after the cut: 2200 (22s), 19.8%.
	RECIPES[300] = { 197, nil, { 1000, 111 }, { 5000, 1 } }
	KNOWN[300] = true
	AHP[5000], QTY[5000] = 14000, 50
	version = version + 1
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 300), nil, "not listed")
	local ok, fails = R.WorthIt(300, "Auction House")
	T.ok(not ok and table.concat(fails, ","):find("craft") and table.concat(fails, ","):find("margin"), "fails margin and craft")
	-- (c) Two days of prices (Price Days 3): no usual price, so 1 craft at most (the owner's
	-- decision 2026-12-02, D4 2026-12-09): listed after the rest as thin, its days said.
	AHP[5000] = 40000
	DAYS[5000] = 2
	version = version + 1
	found = Profit._Search(197, "known")
	local thin = Row(found, 300)
	T.ok(thin and thin.thin, "a 2-day product: listed, thin")
	T.eq(thin and thin.takes, 1, "1 craft at most")
	local at, lastPass = 0, 0
	for i, row in ipairs(found.rows) do
		if row == thin then at = i elseif not row.suspect and not row.thin then lastPass = i end
	end
	T.ok(at > lastPass, "after the rows that pass (" .. at .. " > " .. lastPass .. ")")
	-- (A smaller recipe with its days: 10 cloth at 100 = 1000; sold at 5000 -> 4750: 3750 a craft.)
	RECIPES[301] = { 197, nil, { 1000, 10 }, { 5001, 1 } }
	KNOWN[301] = true
	AHP[5001], QTY[5001] = 5000, 50
	version = version + 1
	found = Profit._Search(197, "known")
	thin = Row(found, 300)
	local thinPlan = Profit.Plan(found, nil)
	local tp = Pick(thinPlan, 300)
	T.eq(tp and tp.n, 1, "planned for 1 craft")
	-- (R3-P5-5: the plan takes budget in the list's order: a thin row after every row with its days,
	-- however big its profit.)
	local tpAt, passAt = 0, 0
	for i, p in ipairs(thinPlan.picks) do
		if p.row == thin then tpAt = i elseif not p.row.thin then passAt = i end
	end
	T.ok(passAt > 0, "a row with its days is planned too")
	T.ok(tpAt > passAt, "the thin row is planned after them (" .. tpAt .. " > " .. passAt .. ")")
	T.ok(thin.profit > Row(found, 301).profit, "(its profit is bigger, so profit alone would put it first)")
	RECIPES[301], KNOWN[301], AHP[5001], QTY[5001] = nil, nil, nil, nil
	version = version + 1
	found = Profit._Search(197, "known")
	thin = Row(found, 300)
	local _, f2 = R.WorthIt(300, "Auction House")
	T.eq(f2[1], "days", "why: days")
	local w = ns.Page._Warnings(thin)
	T.eq(w[1] and w[1].text, "Price Days: 2 of 14", "the row says its days plainly (D2)")
	-- No price at all: nothing planned.
	T.eq(Market.Takes(4242), 0, "no price: 0")
	DAYS[5000] = 3
	version = version + 1
	found = Profit._Search(197, "known")
	local r = Row(found, 300)
	T.ok(r and r.profit >= 2500, "three days and a big profit: listed")
	T.ok(Pick(Profit.Plan(found, nil), 300), "and planned")
	RECIPES[300], KNOWN[300], AHP[5000], QTY[5000], DAYS[5000] = nil, nil, nil, nil, nil
end)

-- D2 (b): picks that each clear the row floors but make under 2g together: no plan.
T.case("D2: a plan under Least per Plan is no plan; the floor is named, no amount", function()
	Prices()
	Defaults()
	FLOORS.craft = 500
	-- The bolt alone: 2 cloth at 100 (200), sold at 1000 -> 950: 750 per craft, 5 crafts: 3750.
	AHP[2000], AHP[3000], AHP[3002] = 1000, nil, nil
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	T.eq(#plan.picks, 0, "3750 is under 2g: no picks")
	T.eq(plan.short, 3750, "the plan short of the floor, 37s 50c")
	T.eq(plan.why[Row(found, 100)], "plan", "why")
	local d = ns._DrawDone()
	T.ok(ns._Says(d, "No plan clears the floors."), "said: " .. table.concat(ns._Lines(d), " | "))
	T.eq(ns._Drawn(d, "row", "Best Plan"), nil, "no Best Plan row")
	T.ok(ns._Says(d, "Profit If All Sell, Under |cffffd100Least per Plan|r"), "the floor it missed, named")
	for _, it in ipairs(d.items) do
		T.ok(not (it.kind == "row" and it.a.right == "3750"), "the plan's 37s 50c is never drawn")
		T.ok(not (it.kind == "line" and tostring(it.a):find("3750", 1, true)), "not in a line either")
	end
	T.ok(ns._Drawn(d, "row", "Change Floors"), "and the link")
	T.eq(ns._Drawn(d, "buttons"), nil, "no Queue the Plan for no plan")
	-- Least per Plan 1g: the plan stands.
	FLOORS.plan = 2000
	version = version + 1
	T.eq(#Profit.Plan(Profit._Search(197, "known"), nil).picks, 1, "under a 20s floor it's a plan")
end)

-- Review: a recipe a few copper over its materials is under the floors: the empty plan draws no
-- money for it (no "closest" row, no tiny-profit amount anywhere on the page).
T.case("review: a 2c profit under the floors draws no amount on the empty-plan page", function()
	Prices()
	Defaults()
	-- The bolt: 2 cloth at 100 (200); sold at 213 -> 202 after the 5% cut: about 2c per craft.
	AHP[2000], AHP[3000], AHP[3001], AHP[3002] = 213, nil, nil, nil
	version = version + 1
	local found = Profit._Search(197, "known")
	T.eq(#found.rows, 0, "nothing clears")
	T.ok((found.stats.under or 0) >= 1, "the bolt is counted under the floors")
	T.eq(found.closest, nil, "no closest row kept")
	local d = ns._DrawDone()
	T.ok(ns._Says(d, "No plan clears the floors."), "said")
	for _, it in ipairs(d.items) do
		if it.kind == "row" then
			T.eq(it.a.right, nil, "no amount on any row: " .. tostring(it.a.left))
		end
	end
	T.ok(ns._Drawn(d, "row", "Change Floors"), "the Change Floors link")
end)

-- D3: a price over three days old is never planned; up to three days is an Estimate.
T.case("D3: a 4-day-old price is no row; a 2-day-old one is planned as an Estimate", function()
	Prices()
	AGE[3000] = 4 * DAY
	version = version + 1
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 101), nil, "the shirt's price is 4 days old: not a row")
	T.eq(Pick(Profit.Plan(found, nil), 101), nil, "not planned")
	AGE[3000] = 2 * DAY
	version = version + 1
	found = Profit._Search(197, "known")
	local shirt = Row(found, 101)
	T.ok(shirt and shirt.confidence == "likely", "2 days old: listed, likely")
	local p = Pick(Profit.Plan(found, nil), 101)
	T.ok(p and p.exact == false, "planned, its cost not exact")
end)

-- D4: bulk materials at the dearer of now and usual (Estimate), exact only from price steps.
T.case("D4: a pick's costs are an Estimate until Check Prices, and after it", function()
	Prices()
	-- The bolt: cloth now 100, usual 110 -> costed at 110 (220 a bolt), 5 bolts: 1100.
	USUAL[1000] = 110
	AHP[3000], AHP[3002] = nil, nil
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local bolt = Pick(plan, 100)
	T.eq(bolt.cost, 1100, "50 cloth... 10 cloth at the dearer of now (100) and usual (110)")
	T.eq(bolt.exact, false, "not exact")
	T.eq(plan.exact, false, "the plan is an Estimate")
	local d = ns._DrawDone()
	T.ok(ns._Says(d, "Estimate · Prices 1 Hour Old") or ns._Says(d, "Estimate"),
		"the plan says Estimate (AH shut): " .. table.concat(ns._Lines(d), " | "))
	T.eq(ns._Drawn(d, "line", "Exact Costs"), nil, "not Exact")
	-- At the Auction House: Check Prices.
	CHECK.can = true
	d = ns._DrawDone()
	T.ok(ns._Says(d, "Estimate · Check Prices"), "the AH open: Estimate · Check Prices")
	local buttons = ns._Drawn(d, "buttons").a
	T.eq(buttons[2] and buttons[2].text, "Check Prices", "with the button")
	buttons[2].onClick()
	T.eq(table.concat(CHECK.asked, ","), "1000", "it asks the plan's buy list: the cloth")
	-- The steps come: exact, at the cheapest step (100).
	STEPS[1000] = true
	version = version + 1
	CHECK.done()
	found = Profit._Search(197, "known")
	plan = Profit.Plan(found, nil)
	bolt = Pick(plan, 100)
	T.eq(bolt.cost, 1000, "10 cloth at its steps' 100")
	T.ok(bolt.exact and plan.exact, "exact")
	d = ns._DrawDone()
	-- (Owner, 2026-12-21: an Auction House price is always an estimate, just checked or not.)
	T.eq(ns._Drawn(d, "line", "Exact Costs"), nil, "checked Auction House prices: never Exact Costs")
	T.ok(ns._Says(d, "Estimate · Prices Checked 1 Min Ago"), "an estimate, with when they were checked: " .. table.concat(ns._Lines(d), " | "))
	T.ok(ns._Drawn(d, "row", "Total Crafting Estimate"), "Total Crafting Estimate")
	T.eq(ns._Drawn(d, "row", "Total Crafting Estimate").a.right, "1000", "the amount the same")
end)

T.case("a plan bought at vendors alone: a cost, Exact Costs; its sale still an estimate", function()
	Prices()
	VENDOR[1000] = 50
	AHP[3000], AHP[3002] = nil, nil
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	T.ok(Row(found, 100).ah == false and plan.exact == true and not plan.ah, "no Auction House price in its costs")
	T.eq(Pick(plan, 100).ah and true or false, false, "nor in the pick's")
	local d = ns._DrawDone()
	T.ok(ns._Says(d, "Exact Costs"), "Exact Costs")
	T.ok(ns._Drawn(d, "row", "Total Crafting Cost") and not ns._Drawn(d, "row", "Total Crafting Estimate"), "Total Crafting Cost")
	T.ok(ns._Drawn(d, "row", "Profit If All Sell (Estimate)"), "sold on the Auction House: the profit an estimate")
	-- One material from the Auction House: the costs are an estimate too.
	VENDOR[1000] = nil
	version = version + 1
	found = Profit._Search(197, "known")
	plan = Profit.Plan(found, nil)
	T.ok(Row(found, 100).ah == true and plan.ah == true and Pick(plan, 100).ah == true, "cloth from the Auction House: said on the row, the pick and the plan")
end)

-- C#6: after Check Prices, a pick that no longer clears the floors leaves the plan.
T.case("after Check Prices the plan is worked out again: a pick that fails the floors drops", function()
	Prices()
	Defaults()
	FLOORS.plan = 1
	-- The shirt: 3 bolts from 6 cloth + a thread. Make it clear 25s at the estimate.
	AHP[3000], AHP[3002] = 3600, nil      -- 3420 after the cut
	AHP[2000] = 5000                      -- (the bolt sells too, but over the budget below)
	QTY[2000] = nil
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local shirt = Pick(plan, 101)
	T.ok(shirt, "the shirt clears at the estimate: " .. tostring(Row(found, 101) and Row(found, 101).profit))
	-- Check Prices: the cloth's listings are dearer (its steps say 400).
	AHP[1000], STEPS[1000] = 400, true
	version = version + 1
	found = Profit._Search(197, "known")
	plan = Profit.Plan(found, nil)
	T.eq(Pick(plan, 101), nil, "on the steps it doesn't clear: dropped")
end)

T.case("the floors' pickers: on the page under Spend, each pick saved through Glowey's Recipes", function()
	Prices()
	local redraws = 0
	local wasRedraw = R.Redraw
	R.Redraw = function() redraws = redraws + 1 end
	local d = ns._DrawDone()
	local list = ns._Drawn(d, "pickers").a
	local labels = {}
	for _, p in ipairs(list) do labels[#labels + 1] = p.label end
	T.eq(table.concat(labels, ","), "Show Recipes,Spend,Price Basis,Least Return,Least per Craft,Least per Plan,Price Days",
		"Price Basis after Spend, then all four floors in plain sight")
	local basis = list[3]
	local bshown = {}
	for _, k in ipairs(basis.keys) do bshown[#bshown + 1] = basis.values[k] end
	T.eq(table.concat(bshown, ","), "Median,Lowest Posting,7-Day Average", "Price Basis' choices")
	T.eq(basis.current, "median", "the one in use")
	redraws = 0
	local v0 = version
	basis.onPick("lowest")
	T.eq(BASIS, "lowest", "picked: saved as Glowey's Recipes' setting")
	T.ok(version > v0, "the prices' version moved (the search re-keys)")
	T.eq(redraws, 1, "the page drawn again")
	basis.onPick("median")
	table.remove(list, 3)
	local margin = list[3]
	local shown = {}
	for _, k in ipairs(margin.keys) do shown[#shown + 1] = margin.values[k] end
	T.eq(table.concat(shown, ","), "10%,20%,30%,50%", "Least Return's choices")
	T.eq(margin.values[margin.current], "10%", "the one in use")
	T.eq(list[4].values["2500"], "2500", "Least per Craft in money")
	T.eq(list[6].values["5"], "5", "Price Days")
	T.eq(list[6].values["2"], "2", "Price Days 2 (P1)")
	redraws = 0
	list[3].onPick("0.3")
	T.eq(FLOORS.margin, 0.3, "picked: saved as Glowey's Recipes' setting")
	T.eq(redraws, 1, "and the page drawn again")
	R.Redraw = wasRedraw
end)

-- ---------------------------------------------------------------------------------------------
-- The plan
-- ---------------------------------------------------------------------------------------------

T.case("the plan: best profit per craft first, the made materials first, the suspect price left out", function()
	Prices()
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	T.eq(#plan.picks, 2, "the shirt and the bolt")
	-- D11: by profit per craft (shirt 300, bolt 180), not by margin (bolt 90%).
	T.eq(plan.picks[1].row.spell, 101, "the shirt's 300 a craft comes first")
	T.eq(plan.picks[1].n, 5, "five crafts: a tenth of the fifty listed")
	T.eq(plan.picks[1].make[1].spell, 100, "its bolts are made on the way")
	T.eq(plan.picks[1].make[1].crafts, 15, "three each for five shirts")
	T.eq(plan.picks[1].cost, 15 * 200 + 5 * 50, "its cost is the cloth and thread bought")
	T.eq(plan.picks[2].row.spell, 100, "then the bolt")
	T.eq(Pick(plan, 103), nil, "the suspect price isn't planned")
	-- D8: one pick alone costs what its row says, times its crafts.
	T.eq(plan.picks[1].cost, Row(found, 101).cost * 5, "pick cost = row cost x crafts (one decision)")
	local small = Profit.Plan(found, 0.1)   -- 10 silver
	T.ok(small.cost <= 1000, "a budget is never overspent")
	T.eq(small.picks[1].row.spell, 101, "one shirt fits first")
	T.eq(small.picks[1].n, 1, "one")
end)

T.case("Queue the Plan: what it makes on the way first, then each pick", function()
	Prices()
	for i = #queue, 1, -1 do queue[i] = nil end
	local plan = Profit.Plan(Profit._Search(197, "known"), nil)
	T.ok(Profit.QueuePlan(plan), "queued")
	T.eq(queue[1].spell, 100, "the bolts first")
	T.eq(queue[1].count, 20, "fifteen for the shirts and five to sell, in one entry")
	T.eq(queue[2].spell, 101, "then the shirts")
	T.eq(queue[2].count, 5, "five of them")
end)

-- A vendor sells bolts at 150, under the 200 of making one: the shirt buys its bolts, and the bolt
-- pick makes bolts to sell. Queued, the queue's own bolts cover the shirt's: each is counted once.
T.case("the plan: a pick's product another pick buys is counted once, never sold and used", function()
	Prices()
	VENDOR[2000] = 150
	version = version + 1
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 101).cost, 3 * 150 + 50, "the shirt's bolts are bought (150 each)")
	local plan = Profit.Plan(found, nil)
	T.eq(#plan.picks, 1, "only the shirt: bolts made to sell would all go into the shirts")
	T.eq(plan.picks[1].row.spell, 101, "the shirt")
	T.eq(plan.picks[1].n, 5, "five of them")
	T.eq(plan.cost, 15 * 150 + 5 * 50, "fifteen bolts bought and five threads")
	T.eq(plan.profit, 5 * 950 - (15 * 150 + 5 * 50), "what the queue really makes of it")
	T.eq(plan.why[Row(found, 100)], "floors", "the bolt left: under the floors once counted once")
	VENDOR[2000] = nil
end)

T.case("the plan: a pick's product another pick buys, partly: the rest still sold", function()
	Prices()
	VENDOR[2000] = 150
	AHP[2000] = 1000
	QTY[3000] = 10
	version = version + 1
	local plan = Profit.Plan(Profit._Search(197, "known"), nil)
	local bolt, shirt = Pick(plan, 100), Pick(plan, 101)
	T.ok(bolt and shirt, "both picked")
	local made, bought = bolt.n, shirt.n * 3
	local used = math.min(made, bought)
	T.ok(used > 0, "some of the bolts made go into the shirts")
	local truth = (made - used) * 950 + shirt.n * 950 - (made * 200 + (bought - used) * 150 + shirt.n * 50)
	T.eq(plan.profit, truth, "each bolt sold or used, once")
end)

-- (2026-12-21: a pick whose units are all a vendor's was an estimate when an earlier pick took Auction House ones.)
-- A vendor at 10, five on the Auction House at 8: R.PlanCost's fifth answer says how many of the n are the Auction House's.
T.case("an estimate only where the pick's own units include Auction House ones; no amount moves", function()
	Prices()
	local real, units = R.PlanCost, true
	local function Cost(id, n)
		if id ~= 1000 then return real(id, n) end
		local a = math.min(n, 5)
		return a * 8 + (n - a) * 10, true, "exact", "auction", units and a or nil
	end
	local good, err = pcall(function()
		R.PlanCost = Cost
		local function Buys(n, before, cost, ah, what)
			local c, exact, byAH = Profit._BuyCost({ [1000] = n }, { [1000] = before })
			T.ok(c == cost and exact == true and byAH == ah, ("%s: %s, %s"):format(what, tostring(c), tostring(byAH)))
		end
		Buys(5, nil, 40, true, "the first five")
		Buys(5, 5, 50, false, "the next five, a vendor's")
		Buys(10, nil, 90, true, "ten at once")
		-- A vendor with 3, the rest on the Auction House at 12.
		R.PlanCost = function(_, n)
			local a = math.min(n, 5)
			local v = math.min(n - a, 3)
			return a * 8 + v * 10 + (n - a - v) * 12, true, "exact", "auction", n - v
		end
		Buys(5, 5, 54, true, "past a vendor's stock")
		-- An older Recipes, four answers: as before, by the whole amount.
		R.PlanCost, units = Cost, false
		Buys(5, 5, 50, true, "how many not said")
		units = true
		-- The plan: two picks of five, one cloth a craft.
		RECIPES[301] = { 197, nil, { 1000, 1 }, { 5001, 1 } }
		RECIPES[302] = { 197, nil, { 1000, 1 }, { 5002, 1 } }
		local function Hand(spell, item, profit)
			return { spell = spell, itemID = item, known = true, takes = 5, each = 1, sale = 100, cost = 10, profit = profit }
		end
		local first, second = Hand(301, 5001, 92), Hand(302, 5002, 90)
		local plan = Profit.Plan({ line = 197, rows = { first, second }, stats = {} }, nil)
		local a, b = Pick(plan, 301), Pick(plan, 302)
		T.ok(a and b, "(both picked)")
		T.ok(a.cost == 40 and a.ah == true, "the first pick: 40, an estimate")
		T.ok(b.cost == 50 and b.ah == false, "the second: 50, none")
		T.ok(plan.cost == 90 and plan.ah == true, "the plan: 90, an estimate")
	end)
	R.PlanCost, RECIPES[301], RECIPES[302] = real, nil, nil
	if not good then error(err, 0) end
end)

-- D9: a craft that makes 1.5 on average: the value moved is at 1.5 a craft, not 1.
T.case("D9: what a craft makes is its average everywhere a value is worked out", function()
	Prices()
	-- (Bolts bought at 100 beat making them: 2 cloth for 1.5 bolts is 133 a bolt.)
	VENDOR[2000] = 100
	AHP[2000] = 700
	QTY[3000] = 10
	RECIPES[100][4] = { 2000, 1.5 }
	version = version + 1
	local plan = Profit.Plan(Profit._Search(197, "known"), nil)
	RECIPES[100][4] = { 2000, 1 }
	version = version + 1
	local bolt, shirt = Pick(plan, 100), Pick(plan, 101)
	T.ok(bolt and shirt, "both picked")
	T.eq(bolt.n, 4, "five the market takes, 1.5 a craft: four crafts")
	local made, bought = bolt.n * 1.5, shirt.n * 3
	local used = math.min(made, bought)
	local sale = math.floor(700 * 1.5 * 0.95 + 0.5)
	T.eq(used, 3, "six made (4 x 1.5, not 4 x 1), three used by the shirt")
	T.eq(bolt.profit, bolt.profit0 - used * sale / 1.5, "the sale moved: used x the sale of one (sale / 1.5)")
end)

-- D7: a maker with a cooldown makes one craft; the rest is bought.
T.case("D7: a cooldown material is made once, the rest bought", function()
	Prices()
	COOLDOWN[100] = true
	AHP[2000] = 250      -- (3 bolts: 750 bought, or 1 made (200) and 2 bought (500): 700)
	version = version + 1
	local buy, make = {}, {}
	-- (The plan's breakdown for 1 shirt: 3 bolts, made at 200 a craft vs 400 bought.)
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local shirt = Pick(plan, 101)
	T.ok(shirt, "the shirt is planned")
	local crafts = 0
	for _, m in ipairs(shirt.make) do if m.spell == 100 then crafts = crafts + m.crafts end end
	T.ok(crafts <= 1, "the bolt with a cooldown: made once at most (" .. crafts .. ")")
	T.eq(shirt.buy[2000], shirt.n * 3 - 1, "the rest of the bolts bought")
	-- Cooling down: none made.
	READY[100] = 3600
	version = version + 1
	plan = Profit.Plan(Profit._Search(197, "known"), nil)
	shirt = Pick(plan, 101)
	T.ok(shirt and #shirt.make == 0, "cooling down: none made, all bought")
	T.eq(buy[1], nil, "(nothing leaks)")
	T.eq(make[1], nil, "(nothing leaks)")
end)

T.case("no sales known: a small guess from what's listed, never hundreds; 1 with a price and no count (P3)", function()
	Prices()
	QTY[3000] = 3000
	T.eq(Market.Takes(3000), 10, "a pile of 3000 listed: ten at most")
	QTY[3000] = 40
	T.eq(Market.Takes(3000), 4, "40 listed: a tenth")
	QTY[3000] = 3
	T.eq(Market.Takes(3000), 1, "at least one")
	QTY[3000] = nil
	T.eq(Market.Takes(3000), 1, "nothing says how many are listed (DaylightMogul): 1, it has a price")
	version = version + 1
	local found = Profit._Search(197, "known")
	local shirt = Row(found, 101)
	T.ok(shirt, "the shirt is still listed")
	T.eq(shirt.takes, 1, "1 craft for the plan")
	local plan = Profit.Plan(found, nil)
	T.eq(Pick(plan, 101) and Pick(plan, 101).n, 1, "planned for 1 (the plan was empty with DaylightMogul)")
	AHP[3000] = nil
	T.eq(Market.Takes(3000), 0, "no price at all: none")
end)

T.case("what the market says: Glowey's Recipes' usual price and the trend", function()
	Prices()
	USUAL[3000], DAYS[3000], AHP[3000] = 1000, 5, 900
	version = version + 1
	local s = Market.Signal(3000)
	T.eq(s.days, 5, "five days")
	T.eq(s.usual, 1000, "the usual price")
	T.ok(math.abs(s.trend + 0.1) < 1e-9, "10% under it now")
	T.eq(Market.SellPrice, nil, "no second sale rule here: Glowey's Recipes' Worth only (P10)")
	T.eq(s.basis, 1000, "the price at Price Basis (Median)")
	T.eq(ns.Page._MarketText(s), "10% Under Usual Price", "the market line")
	T.eq(ns.Page._MarketText({ days = 1 }), "Price Days: 1 of 14", "a day's history says so plainly")
	T.eq(ns.Page._MarketText({ days = 0 }), "No Price History", "none at all")
	FLOORS.days = 5
	T.eq(ns.Page._MarketText({ days = 3, usual = 1000, trend = 0 }), "Price Days: 3 of 14",
		"Price Days 5: three days is short of it")
	T.eq(ns.Page._MarketText({ days = 5, usual = 1000, trend = 0 }), "At Usual Price", "five days: the market line")
	FLOORS.days = 3
	T.eq(DaylightRecipesProfitDB.market, nil, "no history of Profit's own is written")
end)

T.case("the budget: a share of the gold carried", function()
	Prices()
	GetMoney = function() return 30000 end   -- 3 gold
	T.eq(Profit.Share(), 50, "half to start")
	local budget, have = Profit.Spendable()
	T.eq(have, 3, "3 gold on hand")
	T.eq(budget, 1.5, "so 1.5 gold to spend")
	Profit.SetShare(10)
	T.eq(Profit.Spendable(), 0.3, "10%: 30 silver")
	Profit.SetShare(33)
	T.eq(Profit.Share(), 50, "a share not offered falls back to half")
	GetMoney = function() return 0 end
	local plan = Profit.Plan(Profit._Search(197, "known"), (Profit.Spendable()))
	T.eq(#plan.picks, 0, "no gold: nothing planned")
	GetMoney = nil
	T.eq(Profit.Spendable(), nil, "where the game doesn't say: no limit")
end)

-- ---------------------------------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------------------------------


T.case("the page: its choices in plain sight, the plan and Queue the Plan, the list", function()
	Prices()
	QTY[2000] = 60    -- (six bolts: a plan of its own, not one an earlier case queued)
	local redraws, tab = 0, nil
	local wasRedraw, wasSetTab = R.Redraw, R.SetTab
	R.Redraw = function() redraws = redraws + 1 end
	R.SetTab = function(k) tab = k end
	GetMoney = function() return 100 * 10000 end
	local d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	T.ok(Drawn(d, "line", "Working out what sells...") or Drawn(d, "line", "Updating prices..."),
		"first: the search is under way, said so")
	T.ok(Drawn(d, "pickers"), "the choices are there before any answer")
	local frames = PlayFrames(50)
	T.ok(frames and frames >= 1, "the search ran over frames and stopped")
	T.eq(redraws, 1, "and asked for one redraw when done")
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	local pickers = Drawn(d, "pickers").a
	T.eq(pickers[1].label, "Show Recipes", "Show Recipes")
	T.eq(pickers[1].values[pickers[1].keys[2]], "Known and Learnable", "Known and Learnable")
	T.eq(pickers[2].label, "Spend", "Spend")
	T.ok(Drawn(d, "heading", "Plan"), "the plan's heading")
	T.ok(Drawn(d, "line", "Up to 500000 of 1000000."), "what it may spend")
	local cost, gain = Drawn(d, "row", "Total Crafting Estimate"), Drawn(d, "row", "Profit If All Sell (Estimate)")
	T.ok(cost and gain and cost.a.leftInk == "LABEL" and gain.a.rightInk == "GOOD",
		"the plan's totals: Total Crafting Estimate, Profit If All Sell (Estimate) (D5)")
	T.eq(Drawn(d, "row", "Profit in All"), nil, "not 'Profit in All'")
	local planRows = 0
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" and type(it.a.left) == "string" and it.a.left:find(" x %d+$") then
			planRows = planRows + 1
			T.ok(not it.a.right:find("[+-]"), "a plan row's right side is the amount alone: " .. it.a.right)
			T.ok(it.a.sub:find("Profit If All Sell (Estimate) · Total Crafting Estimate ", 1, true) == 1, "its line says both are for all its crafts: " .. it.a.sub)
		end
	end
	T.ok(planRows > 0, "the plan has rows (" .. planRows .. ")")
	local buttons = Drawn(d, "buttons").a
	T.eq(buttons[1].text, "Queue the Plan", "its button")
	for i = #queue, 1, -1 do queue[i] = nil end
	buttons[1].onClick()
	T.ok(#queue > 0, "the button queues the plan")
	T.eq(tab, "queue", "and shows the queue")
	T.ok(Drawn(d, "heading", "Recipes That Sell for More"), "the list's heading")
	local shirt = Drawn(d, "row", "Item 3000")
	T.ok(shirt and shirt.a.right == "300", "a recipe's row: its profit alone on the right")
	T.ok(shirt.a.sub:find("Profit per Craft (Estimate)", 1, true) == 1, "and its line says it is per craft, an estimate: " .. tostring(shirt.a.sub))
	T.ok(shirt.a.shift and shirt.a.shift.text == "Queue 1", "Shift-click queues one")
	redraws = 0
	pickers[1].onPick("all")
	T.eq(Profit.Scope(), "all", "Known and Learnable is kept")
	pickers[2].onPick("25")
	T.eq(Profit.Share(), 25, "25% is kept")
	T.eq(redraws, 2, "each pick draws the page again")
	Profit.SetScope("known")
	PlayFrames(50)
	R.Redraw, R.SetTab, GetMoney = wasRedraw, wasSetTab, nil
end)

T.case("no live polling: every frame and timer of the plugin stops by itself", function()
	Prices()
	local redraws = 0
	local wasRedraw = R.Redraw
	R.Redraw = function() redraws = redraws + 1 end
	local watch
	for _, f in ipairs(FRAMES) do if f.scripts.OnEvent and not f.scripts.OnUpdate then watch = f end end
	T.ok(watch, "the gold watch")
	for i = #TIMERS, 1, -1 do TIMERS[i] = nil end
	for _ = 1, 20 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	T.eq(#TIMERS, 1, "twenty changes: one one-shot timer")
	TIMERS[1].fn()
	T.eq(redraws, 1, "then one redraw")
	-- The search: over frames, then nothing runs.
	ns.Page.Draw(Recorder(), { pick = function() end })
	T.ok(PlayFrames(50) ~= nil, "the search stops by itself")
	T.eq(PlayFrames(50), 0, "nothing runs after")
	R.Redraw = wasRedraw
end)

T.case("bound when made: no row, no plan, not counted", function()
	Prices()
	BIND[3000] = 1
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 101), nil, "the shirt isn't a row")
	T.eq(found.stats.checked, 2, "searched: the bolt and the dear item, not the shirt")
	local plan = Profit.Plan(found, nil)
	T.eq(Pick(plan, 101), nil, "the shirt isn't planned")
	T.eq(#plan.picks, 1, "the bolt alone")
	T.eq(plan.cost, 5 * 200, "the plan's totals: the bolts' cloth alone")
	BIND = {}
end)

T.case("bound when made: the empty list says what's true of the sellable ones", function()
	Prices()
	GetMoney = function() return 100 * 10000 end
	BIND[3000], BIND[3002] = 1, 1
	AHP[2000] = 150    -- the bolt sells for less than its cloth
	version = version + 1
	local d = DrawDone()
	T.ok(Says(d, "1 recipe under the floors."), "the bolt's loss: one under the floors: " .. table.concat(Lines(d), " | "))
	T.eq(Drawn(d, "row", "Item 2000"), nil, "and no row")
	BIND[2000], BIND[3000], BIND[3002] = 1, 1, 1
	version = version + 1
	d = DrawDone()
	T.ok(Says(d, "Nothing these recipes make can be sold on the Auction House."),
		"all bound: said so: " .. table.concat(Lines(d), " | "))
	BIND = {}
	GetMoney = nil
end)

T.case("bound when made, its data in late: out of the plan and the counts once it comes", function()
	Prices()
	GetMoney = function() return 100 * 10000 end
	for k in pairs(WAITED) do WAITED[k] = nil end
	NODATA[3000] = true
	BIND[3000] = 1
	version = version + 1
	local d = DrawDone()
	T.ok(Drawn(d, "row", "Item 3000"), "not known yet: listed meanwhile")
	T.ok(WAITED[3000], "the page waits for its data")
	NODATA[3000] = nil
	d = DrawDone()
	for _, it in ipairs(d.items) do
		T.ok(not (it.kind == "row" and type(it.a) == "table" and tostring(it.a.left):find("Item 3000", 1, true)),
			"the shirt is no row and no pick once it's known bound")
	end
	local cost = Drawn(d, "row", "Total Crafting Estimate")
	local gain = Drawn(d, "row", "Profit If All Sell (Estimate)")
	T.ok(cost and cost.a.right == "1000" and gain and gain.a.right == "900", "the plan's totals without it")
	BIND, NODATA, GetMoney = {}, {}, nil
end)

T.case("gold changes: a redraw only while the Profit tab shows", function()
	Prices()
	local redraws = 0
	local wasRedraw = R.Redraw
	R.Redraw = function() redraws = redraws + 1 end
	R.Showing = function(key) return SHOWING[key] == true end
	local watch
	for _, f in ipairs(FRAMES) do if f.scripts.OnEvent and not f.scripts.OnUpdate then watch = f end end
	for i = #TIMERS, 1, -1 do TIMERS[i] = nil end
	SHOWING.profit = false
	for _ = 1, 5 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	T.eq(#TIMERS, 0, "not showing: no timer")
	SHOWING.profit = true
	for _ = 1, 5 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	T.eq(#TIMERS, 1, "showing: one one-shot timer")
	TIMERS[1].fn()
	T.eq(redraws, 1, "then one redraw")
	GetMoney = function() return 40 * 10000 end
	local d = DrawDone()
	T.ok(Says(d, "Up to 200000 of 400000."), "the gold of now")
	R.Showing, R.Redraw, GetMoney = nil, wasRedraw, nil
	SHOWING = {}
end)

local MINOR = { a = 1, an = 1, the = 1, ["and"] = 1, but = 1, ["or"] = 1, nor = 1, ["for"] = 1, of = 1,
	on = 1, ["in"] = 1, at = 1, to = 1, by = 1, as = 1, per = 1, via = 1, vs = 1, with = 1 }
local function TitleCase(label)
	local words = {}
	for w in label:gmatch("%S+") do words[#words + 1] = w end
	for i, w in ipairs(words) do
		local bare = w:gsub("^[%(%[\"']+", ""):gsub("[%)%]\"',.:;]+$", "")
		local first = bare:sub(1, 1)
		if first:match("%l") then
			if not MINOR[bare] or i == 1 or i == #words then return false, w end
		elseif MINOR[bare:lower()] and i ~= 1 and i ~= #words then
			return false, w
		end
	end
	return true
end

T.case("a recipe's tooltip: Title Case labels, price days, the deposit only when the game says (D6)", function()
	Prices()
	local labels, rights = {}, {}
	local tip = {
		SetItemByID = function() end,
		AddLine = function() end,
		AddDoubleLine = function(_, left, right) labels[#labels + 1] = left rights[left] = right end,
	}
	local r = { spell = 101, itemID = 3000, each = 2, cost = 650, sale = 1900, profit = 1250, known = true,
		signal = { usual = 1000, days = 5, basis = 1000, basisHow = "median" } }
	ns.Page._RowTip(r)(tip)
	local want = { "Materials per Craft", "Sale Estimate After the 5% Cut (Makes 2)", "Profit per Craft (Estimate)",
		"Median (14 Days)", "Price Days", "Listed at Last Scan" }
	T.eq(table.concat(labels, " | "), table.concat(want, " | "), "the labels: the basis by its word, the median once")
	T.eq(rights["Price Days"], "5 of 14", "price days: 5 of 14")
	T.eq(rights["Median (14 Days)"], "1000", "the price at the basis")
	-- Lowest Posting: its price, and the usual (14-day median) beside it.
	labels, rights = {}, {}
	r.signal = { usual = 1000, days = 5, basis = 900, basisHow = "lowest" }
	ns.Page._RowTip(r)(tip)
	T.eq(rights["Lowest Posting"], "900", "Lowest Posting's price")
	T.eq(rights["Usual Price (14-Day Median)"], "1000", "and the usual price")
	r.signal = { usual = 1000, days = 5, basis = 1000, basisHow = "median" }
	labels, rights = {}, {}
	for _, l in ipairs(labels) do
		local good, word = TitleCase(l)
		T.ok(good, "'" .. l .. "' is Title Case (" .. tostring(word) .. ")")
	end
	DEPOSIT[3000] = 300
	labels, rights = {}, {}
	ns.Page._RowTip(r)(tip)
	T.eq(rights["Deposit If Unsold (24 Hours)"], "300", "the deposit, when the game says it, for the duration it's for (P4)")
	for _, l in ipairs(labels) do T.ok(TitleCase(l), "'" .. l .. "' is Title Case") end
	T.ok(TitleCase("Profit If All Sell (Estimate)") and TitleCase("Total Crafting Cost") and TitleCase("Total Crafting Estimate")
		and TitleCase("Change Floors") and TitleCase("Exact Costs"), "the page's new labels are Title Case")
	T.eq(rights["Profit per Craft (Estimate)"], "1250", "and the profit unchanged by it (paid back on a sale)")
	-- A material from the Auction House: the materials are an estimate too.
	T.eq(rights["Materials per Craft"], "650", "vendors alone: a cost")
	labels, rights = {}, {}
	r.ah = true
	ns.Page._RowTip(r)(tip)
	T.eq(rights["Materials per Craft (Estimate)"], "650", "an Auction House price in it: an estimate, the same amount")
end)

local function TipLines(r, why, planned)
	local lines, colors = {}, {}
	local tip = { SetItemByID = function() end, AddDoubleLine = function() end,
		AddLine = function(_, text, red) lines[#lines + 1] = text colors[text] = red end }
	ns.Page._RowTip(r, why, planned)(tip)
	local raw = table.concat(lines, " | ")
	return (raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), raw, colors
end
T.case("a row's line: Profit per craft and the one note that matters most", function()
	Prices()
	local W = ns.Page._Warnings
	local base = { spell = 101, itemID = 3000, each = 1, cost = 650, sale = 1900, profit = 1250, margin = 0.38,
		known = true, confidence = "sure", signal = { usual = 1000, days = 5 } }
	local function with(t)
		local r = {}
		for k, v in pairs(base) do r[k] = v end
		for k, v in pairs(t) do r[k] = v end
		return r
	end
	T.eq(#W(base), 0, "sure, known: no note")
	T.eq(#W(with({ confidence = "likely" })), 0, "likely: no note (every profit's own words say Estimate)")
	local r = with({ known = false, learnHow = "trainer", learn = 15000, learnAt = 275, confidence = "likely" })
	T.eq(W(r)[1].text, "Learn It First", "learn it first, before all")
	T.eq(W(with({ learnHow = "auction", known = false }))[1].text, "Buy the Recipe First", "buy the recipe first")
	T.eq(W(with({ suspect = true, confidence = "likely" }))[1].text, "Over 6x Materials: Check Price", "a suspect price")
	-- (One craft pays it back: singular.)
	T.eq(W(with({ known = false, learnHow = "trainer", learn = 100, payback = 1 }))[1].text,
		"Learn It First, Pays Back in 1 Craft", "1 craft, not 1 crafts")
	-- D2 / ADV-10: a thin row's line always says its Price Days, before the learn note.
	local LN = ns.Page._LineNote
	local thinRow = with({ known = false, learnHow = "trainer", learn = 100, payback = 1, thin = true,
		confidence = "likely", signal = { days = 2, need = 3 } })
	local text, warn = LN(thinRow)
	T.eq(text, "Price Days: 2 of 14 · Learn It First, Pays Back in 1 Craft", "days first, then learn")
	T.ok(warn, "in the warning ink")
	text, warn = LN(with({ thin = true, confidence = "likely", signal = { days = 0, need = 3 } }))
	T.eq(text, "No Price History", "thin alone: its note, not Estimate")
	T.ok(warn, "warned")
	T.eq(LN(with({ confidence = "likely" })), nil, "not thin, nothing to warn of: no note")
	T.eq(LN(base), nil, "nothing: no note")
	local tip, raw, colors = TipLines(r)
	T.ok(tip:find("First, learn from a trainer (15000) at 275.", 1, true), "how to learn it: " .. tip)
	T.ok(tip:find("Market: At Usual Price", 1, true), "the market in one line")
	T.ok(tip:find("38% return on gold.", 1, true), "the margin")
	T.ok(raw:find("|cffffd10038%|r return on gold.", 1, true), "in gold")
	T.ok(tip:find("Estimate: costs and sale at the Median (14 Days).", 1, true), "an estimate says its basis")
	T.ok(TipLines(base):find("Estimate: checked costs, a price under a day old, 5 of 14 days.", 1, true), "a sure one says what it rests on, an estimate still")
	T.eq(colors["Sale priced at the Median (14 Days)."], 0.5, "the method note, by the basis, in the quiet ink")
	R.SetBasis("lowest")
	T.ok(TipLines(base):find("Sale priced at the Lowest Posting.", 1, true), "another basis: its words")
	R.SetBasis("median")
	T.ok(TipLines(with({ signal = { usual = 1000, days = 1 } })):find("Price Days: 1 of 14", 1, true),
		"too few days: said plainly (D2)")
	COOLDOWN[101] = true
	READY[101] = 3 * 3600 + 5 * 60
	tip = TipLines(with({ cooldown = true }))
	T.ok(tip:find("On cooldown: 3h 5m left.", 1, true), "cooling down: said: " .. tip)
	COOLDOWN, READY = {}, {}
	tip = TipLines(base, nil, true)
	T.ok(tip:find("Click: Recipe", 1, true) and not tip:find("Shift", 1, true), "the plan's row: Click: Recipe alone")
	T.ok(TipLines(base, "floors"):find("Not in the plan: under the floors at this count.", 1, true), "why: floors")
	T.ok(TipLines(base, "plan"):find("Not in the plan: plan under Least per Plan.", 1, true), "why: plan")
	T.ok(TipLines(base, "sales"):find("Not in the plan: sales not known.", 1, true), "why: sales")
	T.ok(not TipLines(base, "cooldown"):find("Not in the plan", 1, true), "a cooldown says so itself")
	-- The page: one line per row.
	local d = DrawDone()
	local listed = 0
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" and it.a.tip and not tostring(it.a.left):find(" x %d+$") then
			listed = listed + 1
			local line = it.a.sub or ""
			local _, dots = line:gsub(" · ", "")
			T.ok(line:find("^Profit per Craft") and dots <= 1, "one fact and at most one note: " .. line)
		end
	end
	T.ok(listed > 0, "rows were drawn (" .. listed .. ")")
end)

T.case("a recipe cooling down stays out of the plan; ready, one craft", function()
	Prices()
	COOLDOWN[101] = true
	version = version + 1
	local plan = Profit.Plan(Profit._Search(197, "known"), nil)
	local shirt = Pick(plan, 101)
	T.ok(shirt and shirt.n == 1, "ready: planned, one craft")
	READY[101] = 3600
	local d = DrawDone()
	plan = Profit.Plan(Profit.Peek(), nil)
	T.eq(Pick(plan, 101), nil, "cooling down: not planned")
	T.eq(plan.why[Row(Profit.Peek(), 101)], "cooldown", "and why")
	T.eq(Drawn(d, "row", "Item 3000 x 1"), nil, "nor on the page's plan")
	READY[101] = 0
	d = DrawDone()
	T.ok(Drawn(d, "row", "Item 3000 x 1"), "ready again: back in the plan")
	COOLDOWN, READY = {}, {}
end)

T.case("Queue the Plan twice: queued once, and said so", function()
	Prices()
	QTY[2000] = 70
	GetMoney = nil
	for i = #queue, 1, -1 do queue[i] = nil end
	for i = #PRINTED, 1, -1 do PRINTED[i] = nil end
	local wasSetTab = R.SetTab
	R.SetTab = function() end
	local d = DrawDone()
	local button = Drawn(d, "buttons").a[1]
	T.eq(button.text, "Queue the Plan", "the button")
	button.onClick()
	local counts = {}
	for _, e in ipairs(queue) do counts[#counts + 1] = e.spell .. "x" .. e.count end
	local once = table.concat(counts, ",")
	button.onClick()
	counts = {}
	for _, e in ipairs(queue) do counts[#counts + 1] = e.spell .. "x" .. e.count end
	T.eq(table.concat(counts, ","), once, "pressed again: nothing added")
	T.eq(PRINTED[#PRINTED], "Plan already queued: see the |cffffd100Queue|r tab.", "and it says so")
	version = version + 1
	d = DrawDone()
	T.eq(Drawn(d, "buttons").a[1].text, "Plan Queued", "the button says so")
	QTY[3000] = 20
	version = version + 1
	d = DrawDone()
	T.eq(Drawn(d, "buttons").a[1].text, "Queue the Plan", "a plan that changed can be queued")
	R.SetTab = wasSetTab
end)

T.case("one line for what needs a material price", function()
	Prices()
	GetMoney = function() return 100 * 10000 end
	RECIPES[104] = { 197, nil, { 1002, 1 }, { 3001, 1 } }
	KNOWN[104] = true
	version = version + 1
	local d = DrawDone()
	T.ok(Says(d, "1 more needs a material price."), "one priced product with a material unpriced: " .. table.concat(Lines(d), " | "))
	RECIPES[104], KNOWN[104] = nil, nil
	GetMoney = function() return 1000 end   -- 10 silver: 5 to spend, under one shirt's 6.5
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, Profit.Spendable())
	T.eq(plan.why[Row(found, 101)], "budget", "the shirts don't fit the budget: why, budget")
	GetMoney = nil
end)

T.case("another player's recipes, learnable rows, the login line", function()
	Prices()
	local d = Recorder()
	local was = R.Profession
	R.Profession = function() return { line = 197, skill = 200, max = 225, linked = true } end
	ns.Page.Draw(d, {})
	T.ok(Says(d, "Another player's recipes: Profit covers only this character's."), "linked")
	R.Profession = was
	Profit.SetScope("all")
	local picked
	local wasRedraw = R.Redraw
	R.Redraw = function() end
	ns.Page.Draw(Recorder(), {})
	PlayFrames(50)
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end, pickMissing = function(spell) picked = spell end })
	local cloak = Drawn(d, "row", "Item 3001")
	T.ok(cloak and cloak.a.onClick, "the cloak to learn can be clicked")
	cloak.a.onClick()
	T.eq(picked, 102, "its recipe on the Missing tab")
	T.eq(cloak.a.shift, nil, "no Queue 1 for a recipe not known")
	Profit.SetScope("known")
	PlayFrames(50)
	R.Redraw = wasRedraw
	-- Without Glowey's Recipes 5.3.0's API (minor 2): the login line in the game's language.
	local said
	local wasLocale, wasDR = rawget(_G, "GetLocale"), DaylightRecipes
	GetLocale = function() return "deDE" end
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) said = msg end }
	DaylightRecipes = { API = { major = 1 } }    -- a 5.x Recipes: its API without minor
	local before = #FRAMES
	local ns1 = {}
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", ns1)
	T.eq(ns1.ok, nil, "an API without minor 1: Profit stays off")
	local f = FRAMES[before + 1]
	f.UnregisterAllEvents = function() end
	f.scripts.OnEvent(f, "PLAYER_LOGIN")
	T.eq(said, "|cffffd100Glowey's Recipes: Profit|r benötigt |cffffd100Glowey's Recipes|r 5.3.0 oder neuer: Aktualisiert es, um den Reiter Gewinn zu sehen.", "German")
	-- A 5.1.0/5.2.0 Recipes (minor 1, no Price Basis): off too.
	DaylightRecipes = { API = { major = 1, minor = 1 } }
	local ns3 = {}
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", ns3)
	T.eq(ns3.ok, nil, "an API with minor 1: Profit stays off (needs minor 2)")
	local ns2 = {}
	DaylightRecipes = nil
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", ns2)
	for _, loc in ipairs({ "enUS", "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
		local _, n = (ns2.NEEDS[loc] or ""):gsub("%%s", "")
		T.eq(n, 2, loc .. ": both names")
	end
	GetLocale, DaylightRecipes, DEFAULT_CHAT_FRAME = wasLocale, wasDR, nil
end)

T.case("Price Basis short on some items: one warning line under the pickers while it lasts", function()
	Prices()
	COVERAGE, COVERED = nil, 0
	local d = DrawDone()
	T.ok(COVERED >= 1, "the page asked for the count")
	for _, t in ipairs(Lines(d)) do T.ok(not t:find("short on", 1, true), "all covered: no line (" .. t .. ")") end
	COVERAGE = { basis = "median", total = 1240, short = 812, none = 0 }
	d = DrawDone()
	local line = Drawn(d, "line", "Median short on 812 of 1240 items: Lowest Posting used.")
	T.ok(line ~= nil, "the line: " .. table.concat(Lines(d), " | "))
	T.eq(line and line.c, "WARN", "in the warning ink")
	COVERAGE = { basis = "lowest", total = 10, short = 3, none = 0 }
	d = DrawDone()
	T.ok(Says(d, "Lowest Posting short on 3 of 10 items: Median used."), "Lowest Posting: the median stands in")
	COVERAGE = nil
end)

-- ---------------------------------------------------------------------------------------------
-- Best Profit
-- ---------------------------------------------------------------------------------------------

-- What the page draws under Best Profit: its rows and lines, up to the plan.
local function BestDrawn(d)
	local rows, lines, inside, at = {}, {}, false, {}
	for i, it in ipairs(d.items) do
		if it.kind == "heading" then
			inside = it.a == "Best Profit"
			at[it.a] = i
		elseif inside and it.kind == "row" then rows[#rows + 1] = it.a.left .. " " .. it.a.right
		elseif inside and it.kind == "line" then lines[#lines + 1] = it.a end
	end
	return table.concat(rows, ", "), table.concat(lines, " | "), at
end
-- Four more recipes known, each from one of a material of its own (100): 95% of the price less 100.
local function More(fn)
	Prices()
	GetMoney = function() return 100 * 10000 end
	for i = 1, 4 do
		RECIPES[300 + i] = { 197, nil, { 1100 + i, 1 }, { 5000 + i, 1 } }
		KNOWN[300 + i] = true
		AHP[1100 + i], AHP[5000 + i], QTY[5000 + i] = 100, 200 + 100 * i, 50
	end
	-- (5001 at 300: 185; 5002: 280; 5003: 375; 5004: 470. The shirt: 300.)
	fn()
	for i = 1, 4 do RECIPES[300 + i], KNOWN[300 + i] = nil, nil end
	BIND, GetMoney = {}, nil
end

T.case("Best Profit: the top three, above the plan, never the suspect price", function()
	More(function()
		local rows, lines, at = BestDrawn(DrawDone())
		T.eq(rows, "Item 5004 470, Item 5003 375, Item 3000 300", "the three best")
		T.eq(lines, "", "fresh prices: no note")
		T.ok(at["Best Profit"] < at["Plan"], "above the plan")
	end)
end)

T.case("Best Profit: a price over a day old, the product's or a material's, is left out and a rescan asked", function()
	More(function()
		AGE[5004] = 2 * DAY
		local rows, lines = BestDrawn(DrawDone())
		T.eq(rows, "Item 5003 375, Item 3000 300, Item 5002 280", "the next best in its place")
		T.eq(lines, "1 recipe has stale prices. Rescan the Auction House for updated prices.", "one")
		AGE[1103] = 2 * DAY
		version = version + 1
		rows, lines = BestDrawn(DrawDone())
		T.eq(rows, "Item 3000 300, Item 5002 280, Item 5001 185", "a stale material leaves it out too")
		T.eq(lines, "2 recipes have stale prices. Rescan the Auction House for updated prices.", "two")
		-- A day passes with nothing read: the search is the one kept, the prices are stale all the same.
		for id in pairs(AHP) do AGE[id] = 2 * DAY end
		rows, lines = BestDrawn(DrawDone())
		T.eq(rows, "", "all stale: no row")
		T.ok(lines:find("stale prices. Rescan the Auction House for updated prices.", 1, true), "and the rescan: " .. lines)
	end)
end)

T.case("Best Profit: a stale price nobody buys at doesn't count; a recipe cooling down and a bound one are left out", function()
	More(function()
		AGE[2000] = 2 * DAY    -- (the shirt's bolts are made, not bought)
		COOLDOWN[304], READY[304] = true, 3600
		BIND[5003] = 1
		local rows, lines = BestDrawn(DrawDone())
		T.eq(rows, "Item 3000 300, Item 5002 280, Item 5001 185", "the shirt stays")
		T.eq(lines, "1 recipe has stale prices. Rescan the Auction House for updated prices.", "the bolt's own sale alone is stale")
	end)
end)

T.case("Best Profit: a source that keeps no age says so", function()
	More(function()
		AGE[5004] = false
		local rows, lines = BestDrawn(DrawDone())
		T.ok(rows:find("^Item 5004"), "shown")
		T.eq(lines, "Price age not known.", "and said")
	end)
end)

return T.done()
