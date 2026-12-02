-- The price history (Market.lua), the profit search and plan (Profit.lua) and the page's
-- registration (Page.lua), on the plugin's real files over a stand-in for Glowey's Recipes' API
-- (DaylightRecipes.API): prices, recipes, what you know and the queue are the test's own.
-- luacheck: globals T ADDON_ROOT DaylightRecipes DaylightRecipesProfitDB GetLocale DEFAULT_CHAT_FRAME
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

local DAY = 86400
local clock = 100 * DAY + 3600
function time() return clock end
local AHP, AGE, QTY, VENDOR, LOWS = {}, {}, {}, {}, {}
local BIND = {}       -- itemID -> the game's bind type (1: bound on pickup, as made)
local NODATA = {}     -- itemID -> true: the game hasn't the item's data yet (GetItemInfo answers nothing)
local WAITED = {}     -- itemID -> true: the page asked for it (R.ItemName with the doc: Recipes' d:Wait)
local SHOWING = {}    -- tab key -> on show in Glowey's Recipes' window (R.Showing, when the case gives it)
local COOLDOWN = {}   -- spell -> true: a recipe with a cooldown (R.Cooldown)
local READY = {}      -- spell -> seconds until it's ready (R.ReadyIn; 0 or nil: ready)
local ADDON = {}      -- itemID -> true: the price in use is another addon's (R.FromAddon)
local INK = { OFF = 0.5 }   -- R.Color's gray of an ink (1 for the rest)
local PRINTED = {}    -- what the plugin printed (R.Print)
-- AUTOUSUAL: Daylight UI's lows give every priced item three days at its price now, so a usual
-- price is there (the plan's cases); off for the cases about the history itself.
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
local LEARNAT, SKILL = {}, 200   -- what a recipe asks to learn (false: not known), your skill
local queue, tabs, heard = {}, {}, {}

local function Unit(id)
	local a, v = AHP[id], VENDOR[id]
	if a and (not v or a < v) then return a, "ah" end
	if v then return v, "vendor" end
end
local R = {
	major = 1,
	L = setmetatable({}, { __index = function(_, k) return k end }),
	Plural = function(n, one, many) return n == 1 and one or many end,
	Price = function(id) return AHP[id] end,
	PriceAge = function(id) if AGE[id] == false then return nil end return AGE[id] or 0 end,
	FromAddon = function(id) return ADDON[id] == true end,
	Listed = function(id) return QTY[id] end,
	Stale = function() return false end,
	HasPrices = function() return true end,
	Unit = Unit,
	Vendor = function(id) return VENDOR[id] end,
	BuyCost = function(id, n)
		local u = Unit(id)
		return u and math.floor(u * n + 0.5) or nil, false
	end,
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
		return s, ("%dh %dm"):format(math.floor(s / 3600), math.floor(s % 3600 / 60))
	end,
	Known = function() return KNOWN end,
	Automatic = function() return false end,
	LearnAt = function(spell) local v = LEARNAT[spell] if v == false then return nil end return v or 0 end,
	TrainerCost = function(spell) return spell == 102 and 5000 or nil end,
	Faction = function() return "A" end,
	VariantFaction = function() return nil end,
	Profession = function() return { line = 197, skill = SKILL, max = 225, linked = false } end,
	Version = function() return version end,
	HouseKey = function() return "R" end,
	Queue = function(spell, count)
		for _, e in ipairs(queue) do
			if e.spell == spell then e.count = e.count + count return end
		end
		queue[#queue + 1] = { spell = spell, count = count }
	end,
	RegisterTab = function(key, label, draw) tabs[key] = { label = label, draw = draw } return true end,
	SetTab = function() end,
	Redraw = function() end,
	OnPrices = function(fn) heard[#heard + 1] = fn end,
	Money = function(c) return tostring(math.floor(c)) end,
	ItemName = function(id, d)
		if d and NODATA[id] then WAITED[id] = true end
		return "Item " .. id
	end,
	RecipeName = function(spell) return "Recipe " .. spell end,
	Color = function(ink) local v = INK[ink] or 1 return v, v, v end,
	PricesNote = function() end,
	Print = function(msg) PRINTED[#PRINTED + 1] = msg end,
	DaylightLows = function(id)
		if LOWS[id] then return LOWS[id] end
		if AUTOUSUAL and AHP[id] then
			local today = math.floor(clock / DAY)
			return { today - 2, AHP[id], today - 1, AHP[id], today, AHP[id] }
		end
	end,
}
DaylightRecipes = { API = R }
DaylightRecipesProfitDB = nil

-- (Every frame the plugin makes, and the one-shot timers it asks for: the cases below play them as
-- the game would, to see that nothing keeps running.)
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
Market._SetClock(function() return clock end)
local function db() return DaylightRecipesProfitDB end

local function Prices()
	AHP = { [1000] = 100, [1001] = 50, [2000] = 400, [3000] = 1000, [3001] = 600, [3002] = 100000 }
	AGE, VENDOR, LOWS, ADDON, COOLDOWN, READY = {}, {}, {}, {}, {}, {}
	-- (Fifty of each product listed: the market takes a tenth, five.)
	QTY = { [2000] = 50, [3000] = 50, [3001] = 50, [3002] = 50 }
	AUTOUSUAL = true
	version = version + 1
	DaylightRecipesProfitDB = {}
end

local function Row(found, spell)
	for _, r in ipairs(found.rows) do if r.spell == spell then return r end end
end

T.case("the search: materials at the cheaper of buying and making, sale after the cut", function()
	Prices()
	local found = Profit._Search(197, "known")
	local shirt = Row(found, 101)
	T.ok(shirt, "the shirt pays")
	T.eq(shirt.cost, 650, "three bolts made from cloth (200 each, not 400 bought) and a thread")
	T.eq(shirt.sale, 950, "1000 less the 5% cut")
	T.eq(shirt.profit, 300, "its profit")
	T.ok(Row(found, 100), "the bolt itself pays too (380 for 200)")
	T.ok(Row(found, 103).suspect, "a price over six times its materials is marked")
	T.eq(Row(found, 102), nil, "a recipe you don't know isn't searched by default")
	T.eq(Row(found, 200), nil, "another profession's recipe isn't either")
	T.eq(found.rows[1].spell, 103, "best profit first")
	T.ok(db().market.R[3000], "what it makes was filed in the history")
	T.ok(db().market.R[1000], "and its materials")
end)

T.case("Learnable Too: the trainer's recipe with what learning it costs", function()
	Prices()
	local cloak = Row(Profit._Search(197, "all"), 102)
	T.ok(cloak and not cloak.known, "the cloak shows, as one to learn")
	T.eq(cloak.learn, 5000, "its trainer's fee")
	T.eq(cloak.learnHow, "trainer", "from a trainer")
end)

T.case("the plan: best return first, the made materials first, the suspect price left out", function()
	Prices()
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	T.eq(#plan.picks, 2, "the bolt and the shirt")
	T.eq(plan.picks[1].row.spell, 100, "the bolt's 90% return comes first")
	T.eq(plan.picks[1].n, 5, "five crafts: a tenth of the fifty listed")
	T.eq(plan.picks[2].row.spell, 101, "then the shirt")
	T.eq(plan.picks[2].make[1].spell, 100, "its bolts are made on the way")
	T.eq(plan.picks[2].make[1].crafts, 15, "three each for five shirts")
	T.eq(plan.picks[2].cost, 15 * 200 + 5 * 50, "its cost is the cloth and thread bought")
	local small = Profit.Plan(found, 0.1)   -- 10 silver
	T.ok(small.cost <= 1000, "a budget is never overspent")
	T.eq(small.picks[1].n, 5, "five bolts fit 10 silver exactly")
	T.eq(#small.picks, 1, "nothing else fits")
end)

T.case("Queue the Plan: what it makes on the way first, then each pick", function()
	Prices()
	for i = #queue, 1, -1 do queue[i] = nil end
	local plan = Profit.Plan(Profit._Search(197, "known"), nil)
	T.ok(Profit.QueuePlan(plan), "queued")
	T.eq(queue[1].spell, 100, "the bolts first")
	T.eq(queue[1].count, 20, "five to sell and fifteen for the shirts, in one entry")
	T.eq(queue[2].spell, 101, "then the shirts")
	T.eq(queue[2].count, 5, "five of them")
end)

-- A vendor sells bolts at 150, under the 200 of making one: the shirt buys its bolts, and the bolt
-- pick makes bolts to sell. Queued, the queue's own bolts cover the shirt's (Recipes' Queue.Needs),
-- so they'd be counted sold and used. Each is counted once: the bolts the shirt would buy come from
-- the bolt pick (not sold, not bought); and as making them for the shirt only costs more than buying
-- them, the bolt pick leaves the plan.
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
	-- (Every bolt sold or used, never both: what the queue buys and sells is the plan's own sum.)
	for i = #queue, 1, -1 do queue[i] = nil end
	Profit.QueuePlan(plan)
	local made, need = {}, {}
	for _, e in ipairs(queue) do
		local id, each = R.Output(e.spell)
		made[id] = (made[id] or 0) + each * e.count
		for _, m in ipairs(R.Materials(e.spell)) do need[m[1]] = (need[m[1]] or 0) + m[2] * e.count end
	end
	local spent, got = 0, 0
	for id, n in pairs(need) do
		local net = n - math.min(n, made[id] or 0)
		if net > 0 then spent = spent + R.BuyCost(id, net) end
	end
	for id, n in pairs(made) do
		local left = n - math.min(n, need[id] or 0)
		if left > 0 then got = got + left * (AHP[id] * 0.95) end
	end
	T.eq(got - spent, plan.profit, "the queue's buys and sales come to the plan's profit")
	VENDOR[2000] = nil
end)

T.case("the plan: a pick's product another pick buys, partly: the rest still sold", function()
	Prices()
	VENDOR[2000] = 150
	-- (A bolt that sells at 1000: worth making more than the shirts use.)
	AHP[2000] = 1000
	-- (Ten shirts listed: the market takes one, three bolts, of the five made.)
	QTY[3000] = 10
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local bolt, shirt
	for _, p in ipairs(plan.picks) do
		if p.row.spell == 100 then bolt = p elseif p.row.spell == 101 then shirt = p end
	end
	T.ok(bolt and shirt, "both picked")
	local made = bolt.n
	local bought = shirt.n * 3
	local used = math.min(made, bought)
	T.ok(used > 0, "some of the bolts made go into the shirts")
	local truth = (made - used) * 950 + shirt.n * 950 - (made * 200 + (bought - used) * 150 + shirt.n * 50)
	T.eq(plan.profit, truth, "each bolt sold or used, once")
	VENDOR[2000] = nil
end)

T.case("the tab: registered with Glowey's Recipes, history swept after prices change", function()
	T.ok(tabs.profit and tabs.profit.draw == ns.Page.Draw, "the Profit tab is Glowey's Recipes' to show")
	T.eq(tabs.profit.label, "Profit", "its words")
	T.eq(#heard, 1, "it listens for price changes")
	T.eq(ns.Page._MarketText({ days = 1 }), "Price history: 1 day of 3", "a day's history says so")
end)

T.case("Daylight UI's daily lows fill the days we lack: a usual price from the first day", function()
	Prices()
	local today = math.floor(clock / DAY)
	-- Its last five days, the newest today (900): ours has only today, at 1000.
	LOWS[3000] = { today - 4, 1000, today - 3, 1000, today - 2, 1100, today - 1, 1000, today, 900 }
	Market.Record(3000, Market.Book())
	version = version + 1
	local s = Market.Signal(3000)
	T.eq(s.days, 5, "five days from the first")
	T.eq(s.usual, 1000, "the median of its lows and our day")
	T.ok(s.trend and s.trend == 0, "today is ours (1000, not its 900), on its usual price")
	T.eq(#db().market.R[3000], 2, "and nothing of its is saved: ours stays our own (a day and a price)")
	LOWS = {}
	version = version + 1
end)

T.case("the history: one sighting a day, filed under the day it was seen", function()
	Prices()
	local book = Market.Book()
	Market.Record(3000, book)
	AHP[3000] = 1200
	Market.Record(3000, book)
	T.eq(#book[3000], 2, "the same day: one sighting (its day and price)")
	T.eq(book[3000][2], 1200, "the later one")
	AGE[3001] = 4 * DAY
	Market.Record(3001, book)
	T.eq(book[3001], nil, "a price four days old isn't filed")
	clock = clock + DAY
	AGE[3000] = 2 * DAY
	Market.Record(3000, book)
	T.eq(#book[3000], 2, "a lagging source's older sighting isn't slotted in")
	clock = 100 * DAY + 3600
end)

T.case("what the history says: usual price and trend, never sales", function()
	Prices()
	AUTOUSUAL = false
	local book = Market.Book()
	local start = clock
	local prices, listed = { 1000, 1000, 1100, 1000, 900 }, { 40, 30, 20, 15, 10 }
	for i = 1, 5 do
		clock = start + (i - 1) * DAY
		AHP[3000], QTY[3000] = prices[i], listed[i]
		Market.Record(3000, book)
	end
	version = version + 1
	local s = Market.Signal(3000)
	T.eq(s.days, 5, "five days")
	T.eq(s.usual, 1000, "the median")
	T.ok(math.abs(s.trend + 0.1) < 1e-9, "10% under it now")
	-- 2026-12-02 (verdict): "sold a day" and the pace were made up from listings that ran out as
	-- much as sold. Gone: a falling count says nothing of sales.
	T.eq(s.sold, nil, "no sales a day, however the count fell")
	T.eq(s.pace, nil, "no pace")
	T.eq(s.listed, nil, "nor a count from the history")
	T.eq(#book[3000], 10, "the history keeps a day and a price, no count")
	T.eq(Market.SellPrice(3000), 900, "sold at the lower of now and usual")
	T.eq(Market.Takes(3000), 1, "the market takes a tenth of the 10 listed now, not a day's 'sales'")
	-- (The tooltip's market line: the trend alone.)
	local tip = ns.Page._MarketText(s)
	T.eq(tip, "10% under usual price", "the market line: " .. tip)
	clock = start
end)

T.case("fewer than three days: nothing said, the price now used", function()
	Prices()
	AUTOUSUAL = false
	Market.Record(3000, Market.Book())
	local s = Market.Signal(3000)
	T.eq(s.days, 1, "one day")
	T.eq(s.usual, nil, "no usual price yet")
	T.eq(Market.SellPrice(3000), 1000, "the price now")
end)

-- The saved history of the pilot builds kept day, price, listed: read once, it's day, price.
T.case("the history kept before: made day and price once", function()
	Prices()
	AUTOUSUAL = false
	DaylightRecipesProfitDB = { market = { R = { [3000] = { 98, 900, 12, 99, 1000, 11, 100, 1100, -1 } },
		X = { [5] = { 99, 7, 3 } } } }
	local book = Market.Book()
	T.eq(table.concat(book[3000], ","), "98,900,99,1000,100,1100", "its days and prices, the counts dropped")
	T.eq(table.concat(db().market.X[5], ","), "99,7", "every house's")
	T.eq(db().marketV, 2, "once")
	Market.Record(3000, book)
	T.eq(table.concat(book[3000], ","), "98,900,99,1000,100,1000", "today's price after it: read as pairs")
	Market.Book()
	T.eq(#book[3000], 6, "not made again")
end)

T.case("Learnable Too: only the recipes your skill can learn now", function()
	Prices()
	LEARNAT[102] = 210
	T.eq(Row(Profit._Search(197, "all"), 102), nil, "asks 210 of a 200 skill: not listed")
	SKILL = 210
	T.ok(Row(Profit._Search(197, "all"), 102), "at 210 it is")
	LEARNAT[102] = false
	T.eq(Row(Profit._Search(197, "all"), 102), nil, "what it asks isn't known: not listed")
	LEARNAT[102], SKILL = nil, 200
	T.ok(Row(Profit._Search(197, "known"), 101), "what you know is listed whatever it asks")
end)

T.case("no sales known: a small guess from what's listed, never hundreds, none from nothing", function()
	Prices()
	QTY[3000] = 3000
	T.eq(Market.Takes(3000), 10, "a pile of 3000 listed: ten at most")
	QTY[3000] = 40
	T.eq(Market.Takes(3000), 4, "40 listed: a tenth")
	QTY[3000] = 3
	T.eq(Market.Takes(3000), 1, "at least one")
	-- 2026-12-02 (verdict): nothing known counted as five; the rule is none.
	QTY[3000] = nil
	T.eq(Market.Takes(3000), 0, "nothing says how many are listed: none")
	version = version + 1
	local found = Profit._Search(197, "known")
	local shirt = Row(found, 101)
	T.ok(shirt, "the shirt is still listed")
	T.eq(shirt.takes, 0, "with no crafts for the plan")
	local plan = Profit.Plan(found, nil)
	for _, p in ipairs(plan.picks) do T.ok(p.row.spell ~= 101, "and isn't planned") end
	T.eq(plan.why[shirt], "sales", "why: sales not known")
end)

T.case("the plan leaves out a thin margin", function()
	Prices()
	AHP[2000] = 210   -- a bolt: 200 of cloth, sold at 210 less the cut (about 0% return)
	AHP[3000] = nil   -- (no shirt price: the bolt alone)
	local found = Profit._Search(197, "known")
	local bolt = Row(found, 100)
	T.eq(bolt, nil, "199.5 for 200: not even listed")
	AHP[2000] = 215   -- 204.25 for 200: 2% return
	version = version + 1
	found = Profit._Search(197, "known")
	bolt = Row(found, 100)
	T.ok(bolt and bolt.margin < 0.1, "listed, at about 2%")
	local plan = Profit.Plan(found, nil)
	for _, pk in ipairs(plan.picks) do T.ok(pk.row.spell ~= 100, "but not planned") end
end)

T.case("the budget: a share of the gold you carry", function()
	Prices()
	local was = rawget(_G, "GetMoney")
	GetMoney = function() return 30000 end   -- 3 gold
	T.eq(Profit.Share(), 50, "half your gold to start")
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
	GetMoney = was
	T.eq(Profit.Spendable(), nil, "where the game doesn't say: no limit")
end)

-- The frames with an OnUpdate that are shown, played one frame each; how many frames until none is
-- (nil: still running after `most`).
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

-- A doc that keeps what the page drew on it, as Glowey's Recipes' Doc.lua would show it.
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

T.case("the page: its two choices in plain sight, the plan and Queue the Plan, the list", function()
	Prices()
	local redraws, tab = 0, nil
	local wasRedraw, wasSetTab = R.Redraw, R.SetTab
	R.Redraw = function() redraws = redraws + 1 end
	R.SetTab = function(k) tab = k end
	GetMoney = function() return 100 * 10000 end   -- 100 gold
	DaylightRecipesProfitDB = {}
	local d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	T.ok(Drawn(d, "line", "Working out what sells..."), "first: the search is under way, said so")
	T.ok(Drawn(d, "pickers"), "the choices are there before any answer")
	-- (The search, a slice a frame: it stops by itself, then asks once for the page again.)
	local frames = PlayFrames(50)
	T.ok(frames and frames >= 1, "the search ran over frames and stopped")
	T.eq(redraws, 1, "and asked for one redraw when done")
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	local pickers = Drawn(d, "pickers").a
	T.eq(pickers[1].label, "Show Recipes", "the first choice says what it does: Show Recipes")
	T.eq(pickers[1].values[pickers[1].keys[1]], "Known", "Known")
	T.eq(pickers[1].values[pickers[1].keys[2]], "Known and Learnable", "or Known and Learnable")
	T.eq(pickers[1].current, "known", "Known to start")
	T.eq(pickers[2].label, "Spend", "the second: Spend")
	local shown = {}
	for _, k in ipairs(pickers[2].keys) do shown[#shown + 1] = pickers[2].values[k] end
	T.eq(table.concat(shown, ","), "10% of Gold,25% of Gold,50% of Gold,75% of Gold,100% of Gold",
		"a share of your gold, said so")
	T.eq(pickers[2].current, "50", "half to start")
	T.ok(Drawn(d, "heading", "Plan"), "the plan's heading")
	T.ok(Drawn(d, "line", "Up to 500000 of 1000000."), "what it may spend, in plain words, the share said once")
	local cost, gain = Drawn(d, "row", "Cost in All"), Drawn(d, "row", "Profit in All")
	T.ok(cost and gain and cost.a.leftInk == "LABEL" and gain.a.rightInk == "GOOD",
		"the plan's totals are label rows: Cost in All, Profit in All")
	T.ok(not Drawn(d, "line", "Put in 1000, about 900 profit after the 5% cut."), "no sentence with the totals in it")
	local planRows = 0
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" and type(it.a.left) == "string" and it.a.left:find(" x %d+$") then
			planRows = planRows + 1
			T.ok(not it.a.right:find("+", 1, true), "a plan row's right side is the amount alone: " .. it.a.right)
			T.ok(it.a.sub:find("^Profit in all · Cost in all "), "its line says both are for all its crafts: " .. it.a.sub)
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
	T.ok(shirt.a.sub:find("^Profit per craft"), "and its line says it is per craft: " .. tostring(shirt.a.sub))
	T.ok(shirt.a.shift and shirt.a.shift.text == "Queue 1", "Shift-click queues one")
	-- The choices, picked: kept, and the page drawn again.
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
	-- Gold changing in a run (a stack of purchases): one timer, one redraw.
	local watch
	for _, f in ipairs(FRAMES) do if f.scripts.OnEvent and not f.scripts.OnUpdate then watch = f end end
	T.ok(watch, "the gold watch")
	for i = #TIMERS, 1, -1 do TIMERS[i] = nil end
	for _ = 1, 20 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	T.eq(#TIMERS, 1, "twenty changes: one one-shot timer")
	T.eq(TIMERS[1].delay, 0.5, "half a second on")
	TIMERS[1].fn()
	T.eq(redraws, 1, "then one redraw")
	watch.scripts.OnEvent(watch, "PLAYER_MONEY")
	T.eq(#TIMERS, 2, "a later change: another")
	TIMERS[2].fn()
	-- The sweep after prices change: a few hundred items a frame, then it stops.
	local book = Market.Book()
	for id = 1, 700 do AHP[id] = 100 end
	for id = 1, 700 do Market.Record(id, book) end
	Market.Soon()
	local frames = PlayFrames(50)
	T.eq(frames, 3, "700 items: three frames, then nothing runs")
	Market.Soon()
	T.eq(PlayFrames(50), 0, "prices again within the hour: no sweep")
	R.Redraw = wasRedraw
end)

-- The page as it stands once its search is done (the search played over frames first).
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

-- 2026-11-30 (owner): what's bound when made can't be sold, so Profit disregards it entirely: no
-- row, no pick, not counted among the recipes priced (the page hid the row but still counted it,
-- and the search, the stats and the plan's input all carried it).
T.case("bound when made: no row, no plan, not counted", function()
	Prices()
	BIND[3000] = 1   -- the shirt binds when made
	local found = Profit._Search(197, "known")
	T.eq(Row(found, 101), nil, "the shirt isn't a row")
	for _, r in ipairs(found.rows) do T.ok(r.itemID ~= 3000, "no row of the shirt's anywhere") end
	T.eq(found.stats.checked, 2, "searched: the bolt and the dear item, not the shirt")
	T.eq(found.stats.priced, 2, "priced: those two")
	T.eq(found.stats.costed, 2, "costed: those two")
	local plan = Profit.Plan(found, nil)
	for _, p in ipairs(plan.picks) do T.ok(p.row.itemID ~= 3000, "the shirt isn't planned") end
	T.eq(#plan.picks, 1, "the bolt alone")
	T.eq(plan.cost, 5 * 200, "the plan's totals: the bolts' cloth alone")
	BIND = {}
end)

T.case("bound when made: the empty list says what's true of the sellable ones", function()
	Prices()
	DaylightRecipesProfitDB = {}
	GetMoney = function() return 100 * 10000 end
	-- Every profitable one binds when made; the bolt, the one sellable, sells for less than its cloth.
	BIND[3000], BIND[3002] = 1, 1
	AHP[2000] = 150
	version = version + 1
	local d = DrawDone()
	T.ok(Says(d, "1 recipe priced: it doesn't sell for more than its materials."),
		"one sellable recipe priced, said in the singular: " .. table.concat(Lines(d), " | "))
	-- Two sellable ones, neither paying.
	BIND[3002] = nil
	AHP[3002] = 10
	version = version + 1
	d = DrawDone()
	T.ok(Says(d, "2 recipes priced: none sells for more than its materials."),
		"two, in the plural: " .. table.concat(Lines(d), " | "))
	-- Everything they make binds when made: nothing to sell at all.
	BIND[2000], BIND[3000], BIND[3002] = 1, 1, 1
	version = version + 1
	d = DrawDone()
	T.ok(Says(d, "Nothing these recipes make can be sold on the Auction House."),
		"all bound: said so, not \"scan the Auction House\": " .. table.concat(Lines(d), " | "))
	BIND = {}
	GetMoney = nil
end)

-- 2026-11-30 (fact check): an item the game hadn't sent yet when the search ran was taken as
-- sellable (its bind type unknown), and when it came in bound the plan kept it: the plan is kept
-- per search (Page.lua PlanFor), and the search per prices, so the bound pick stayed in the plan and
-- its totals, and the empty list's line still counted it, until the next price change.
T.case("bound when made, its data in late: out of the plan and the counts once it comes", function()
	Prices()
	DaylightRecipesProfitDB = {}
	GetMoney = function() return 100 * 10000 end
	for k in pairs(WAITED) do WAITED[k] = nil end
	-- The shirt's data isn't in yet: taken as sellable for now, the page asks for it.
	NODATA[3000] = true
	BIND[3000] = 1
	version = version + 1
	local d = DrawDone()
	T.ok(Drawn(d, "row", "Item 3000"), "not known yet: listed meanwhile")
	T.ok(WAITED[3000], "the page waits for its data (drawn again when it comes)")
	-- It comes, bound: the next draw (the one its arrival asks for) has it nowhere.
	NODATA[3000] = nil
	d = DrawDone()
	for _, it in ipairs(d.items) do
		T.ok(not (it.kind == "row" and type(it.a) == "table" and tostring(it.a.left):find("Item 3000", 1, true)),
			"the shirt is no row and no pick of the plan once it's known bound")
	end
	local plan = Profit.Plan(Profit.Peek(), nil)
	for _, p in ipairs(plan.picks) do T.ok(p.row.itemID ~= 3000, "nor in the plan worked out again") end
	local cost = Drawn(d, "row", "Cost in All")
	local gain = Drawn(d, "row", "Profit in All")
	T.ok(cost and cost.a.right == "1000" and gain and gain.a.right == "900", "the plan's totals without it")
	-- Only the late one made anything sellable: the empty list says what's true once it comes.
	BIND[2000], BIND[3002] = 1, 1
	NODATA[3000] = true
	version = version + 1
	DrawDone()
	NODATA[3000] = nil
	d = DrawDone()
	T.ok(Says(d, "Nothing these recipes make can be sold on the Auction House."),
		"all bound, one known late: said so: " .. table.concat(Lines(d), " | "))
	-- One that comes in sellable changes nothing.
	BIND = {}
	NODATA[3000] = true
	version = version + 1
	DrawDone()
	NODATA[3000] = nil
	d = DrawDone()
	T.ok(Drawn(d, "row", "Item 3000"), "sellable when it came: still listed")
	-- One not listed (the bolt, priced under its cloth) is asked for too: it counts in the line.
	AHP[2000] = 150
	NODATA[2000] = true
	version = version + 1
	DrawDone()
	for k in pairs(WAITED) do WAITED[k] = nil end
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	T.eq(Drawn(d, "row", "Item 2000"), nil, "the bolt isn't listed")
	T.ok(WAITED[2000], "but the page waits for its data all the same")
	BIND, NODATA, GetMoney = {}, {}, nil
end)

-- The gold watch: with Glowey's Recipes' API.Showing, PLAYER_MONEY draws again only while the
-- Profit tab is on show; shown later, the page is drawn then, with the gold of that moment.
T.case("your gold changes: a redraw only while the Profit tab shows", function()
	Prices()
	DaylightRecipesProfitDB = {}
	local redraws = 0
	local wasRedraw = R.Redraw
	R.Redraw = function() redraws = redraws + 1 end
	R.Showing = function(key) return SHOWING[key] == true end
	local watch
	for _, f in ipairs(FRAMES) do if f.scripts.OnEvent and not f.scripts.OnUpdate then watch = f end end
	for i = #TIMERS, 1, -1 do TIMERS[i] = nil end
	-- Another tab (or the window shut): nothing asked of Glowey's Recipes, no timer.
	SHOWING.profit = false
	for _ = 1, 5 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	for _, t in ipairs(TIMERS) do t.fn() end
	T.eq(redraws, 0, "the Profit tab not showing: no redraw")
	T.eq(#TIMERS, 0, "and no timer")
	-- On show: one redraw for a run of changes.
	SHOWING.profit = true
	for _ = 1, 5 do watch.scripts.OnEvent(watch, "PLAYER_MONEY") end
	T.eq(#TIMERS, 1, "showing: one one-shot timer")
	TIMERS[1].fn()
	T.eq(redraws, 1, "then one redraw")
	-- Gone between the change and the timer: no redraw.
	watch.scripts.OnEvent(watch, "PLAYER_MONEY")
	SHOWING.profit = false
	TIMERS[2].fn()
	T.eq(redraws, 1, "the tab left before the timer: no redraw")
	-- The next draw (the tab shown again) has the gold of that moment.
	GetMoney = function() return 100 * 10000 end
	local d = DrawDone()
	T.ok(Says(d, "Up to 500000 of 1000000."), "100 gold: half of it")
	GetMoney = function() return 40 * 10000 end
	watch.scripts.OnEvent(watch, "PLAYER_MONEY")
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	T.ok(Says(d, "Up to 200000 of 400000."), "shown again at 40 gold: the gold of now, not before")
	R.Showing, R.Redraw, GetMoney = nil, wasRedraw, nil
	SHOWING = {}
end)

-- Labels are Title Case (title-case-labels: minor words lower unless first or last).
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
			return false, w   -- (a minor word inside stays lowercase: "Recipes That Sell for More")
		end
	end
	return true
end

T.case("a recipe's tooltip: its labels in Title Case", function()
	Prices()
	local labels = {}
	local tip = {
		SetItemByID = function() end,
		AddLine = function() end,
		AddDoubleLine = function(_, left) labels[#labels + 1] = left end,
	}
	local r = { spell = 101, itemID = 3000, each = 2, cost = 650, sale = 1900, profit = 1250, known = true,
		signal = { usual = 1000, listed = 12 } }
	ns.Page._RowTip(r)(tip)
	local want = { "Materials per Craft", "Sale After the 5% Cut (Makes 2)", "Profit per Craft",
		"Usual Price (Week's Median)", "Listed at Last Scan" }
	T.eq(table.concat(labels, " | "), table.concat(want, " | "), "the labels")
	for _, l in ipairs(labels) do
		local good, word = TitleCase(l)
		T.ok(good, "'" .. l .. "' is Title Case (" .. tostring(word) .. ")")
	end
end)

-- Profit 2: one line under a row (the scale, then the one warning that matters most); the rest in
-- the tooltip.
local function TipLines(r, why, planned)
	local lines, colors = {}, {}
	local tip = { SetItemByID = function() end, AddDoubleLine = function() end,
		AddLine = function(_, text, red) lines[#lines + 1] = text colors[text] = red end }
	ns.Page._RowTip(r, why, planned)(tip)
	local raw = table.concat(lines, " | ")
	-- (Plain words to compare; the raw line keeps the gold keywords.)
	return (raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), raw, colors
end
T.case("a row's line: Profit per craft and the one warning that matters most", function()
	Prices()
	local W = ns.Page._Warnings
	local base = { spell = 101, itemID = 3000, each = 1, cost = 650, sale = 1900, profit = 1250, margin = 0.38, known = true }
	local function with(t)
		local r = {}
		for k, v in pairs(base) do r[k] = v end
		for k, v in pairs(t) do r[k] = v end
		return r
	end
	T.eq(#W(with({ signal = { usual = 1000 } })), 0, "a usual price, nothing else: no warning")
	local r = with({ known = false, learnHow = "trainer", learn = 15000, learnAt = 275, stale = true,
		signal = { usual = 1000 } })
	local w = W(r)
	T.eq(w[1].text, "learn it first", "a recipe you don't know: learn it first, before all")
	T.eq(w[2].text, "stale price", "then the stale price")
	T.eq(#w, 2, "nothing more")
	T.eq(W(with({ learnHow = "auction", known = false, signal = { usual = 1 } }))[1].text, "buy the recipe first", "a recipe from the Auction House: buy the recipe first")
	T.eq(W(with({ suspect = true, stale = true }))[1].text, "check price: over 6x materials", "a suspect price before a stale one")
	T.eq(W(with({ signal = { days = 1 } }))[1].text, "no usual price yet", "no usual price: said on the line")
	-- Its tooltip: how to learn it, the warnings the line left out, the market, the margin.
	local tip, raw, colors = TipLines(r)
	T.ok(tip:find("First, learn from a trainer (15000) at 275.", 1, true), "how to learn it: " .. tip)
	T.ok(tip:find("Also: stale price", 1, true), "the warning the line left out")
	T.ok(tip:find("Market: at usual price", 1, true), "the market in one line")
	T.ok(not tip:find("sell", 1, true), "no word of sales: " .. tip)
	T.ok(tip:find("38% return on gold.", 1, true), "the margin as a sentence")
	T.ok(raw:find("|cffffd10038%|r return on gold.", 1, true), "the margin's amount in gold")
	T.eq(colors["Sale priced at the lower of now and usual."], 0.5, "the method note in the quiet ink (OFF), not a gray of its own")
	tip = TipLines(with({ signal = { days = 1 } }))
	T.ok(tip:find("Price history: 1 day of 3", 1, true) and not tip:find("Market:", 1, true), "under three days: the history, not Market")
	T.ok(not tip:find("Also: no usual price yet", 1, true), "the missing usual price left to the history line")
	-- 2026-12-02 (verdict): "On cooldown." was said of every recipe with a cooldown, ready or not.
	COOLDOWN[101] = true
	tip = TipLines(with({ cooldown = true, signal = { usual = 1000 } }))
	T.ok(not tip:find("cooldown", 1, true), "a cooldown that's ready: nothing said: " .. tip)
	READY[101] = 3 * 3600 + 5 * 60
	tip, raw = TipLines(with({ cooldown = true, signal = { usual = 1000 } }))
	T.ok(tip:find("On cooldown: 3h 5m left.", 1, true), "cooling down: said, with the time left: " .. tip)
	T.ok(raw:find("|cffffd1003h 5m|r", 1, true), "the time in gold")
	COOLDOWN, READY = {}, {}
	-- A row of the plan: no Shift-click there, so its hint doesn't offer one.
	tip = TipLines(with({ signal = { usual = 1000 } }), nil, true)
	T.ok(tip:find("Click: Recipe", 1, true) and not tip:find("Shift", 1, true), "the plan's row: Click: Recipe alone: " .. tip)
	tip = TipLines(with({ signal = { usual = 1000 } }))
	T.ok(tip:find("Shift-click: Queue 1", 1, true), "the list's row: Shift-click too")
	-- Why a listed recipe isn't in the plan.
	T.ok(TipLines(with({ signal = { usual = 1000 } }), "return"):find("Not in the plan: under 10% return.", 1, true), "a thin return")
	T.ok(TipLines(with({ signal = { usual = 1000 } }), "sales"):find("Not in the plan: sales not known.", 1, true), "no sales known")
	T.ok(TipLines(with({ signal = { usual = 1000 } }), "budget"):find("Not in the plan: over the budget.", 1, true), "the budget")
	T.ok(not TipLines(with({ signal = { usual = 1000 } }), "cooldown"):find("Not in the plan", 1, true), "a cooldown says so itself")

	-- The page: one line per row.
	local d = DrawDone()
	local listed = 0
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" and it.a.tip and not tostring(it.a.left):find(" x %d+$") then
			listed = listed + 1
			local line = it.a.sub or ""
			local _, dots = line:gsub(" · ", "")
			T.ok(line:find("^Profit per craft") and dots <= 1, "one fact and at most one warning: " .. line)
			T.ok(not line:find("margin", 1, true), "no margin on the line")
		end
	end
	T.ok(listed > 0, "rows were drawn (" .. listed .. ")")
end)

-- ---------------------------------------------------------------------------------------------
-- 2026-12-02: the verdict's changes (scratchpad profitreview/BUILD.md, items 4-10)
-- ---------------------------------------------------------------------------------------------

local function Pick(plan, spell)
	for _, p in ipairs(plan.picks) do if p.row.spell == spell then return p end end
end

-- 5. A product with no usual price yet (one sighting, maybe one dear listing): one craft at most.
T.case("no usual price: one craft at most, and the plan's row says why", function()
	Prices()
	AUTOUSUAL = false
	-- (The shirt has its usual price from Daylight UI's lows; the bolt has none.)
	local today = math.floor(clock / DAY)
	LOWS[3000] = { today - 2, 1000, today - 1, 1000, today, 1000 }
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local bolt, shirt = Pick(plan, 100), Pick(plan, 101)
	T.ok(bolt and shirt, "both planned")
	T.eq(bolt.n, 1, "the bolt, with no usual price: one craft (the market's five aside)")
	T.eq(shirt.n, 5, "the shirt, with one: five")
	-- The plan's rows: the bolt's line carries its warning, in the warning ink.
	GetMoney = nil
	local d = DrawDone()
	local boltRow, shirtRow
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" then
			if it.a.left == "Item 2000 x 1" then boltRow = it.a elseif it.a.left == "Item 3000 x 5" then shirtRow = it.a end
		end
	end
	T.ok(boltRow and boltRow.sub:find(" · no usual price yet$") and boltRow.subInk == "WARN",
		"the bolt's plan row says it: " .. tostring(boltRow and boltRow.sub))
	T.ok(shirtRow and not shirtRow.sub:find("usual", 1, true) and shirtRow.subInk == "TEXT", "the shirt's doesn't")
	T.ok(boltRow.sub:find("^Profit in all · Cost in all "), "its amounts' scale first")
	-- A stale product isn't left out (that would empty the plan on a house scanned now and then).
	version = version + 1
	found = Profit._Search(197, "known")
	for _, r in ipairs(found.rows) do r.stale = true end
	T.ok(#Profit.Plan(found, nil).picks > 0, "stale prices: still planned")
end)

-- 6. Cooldowns: Glowey's Recipes' own (R.ReadyIn), not every Transmute's name.
T.case("a recipe cooling down stays out of the plan; ready, one craft", function()
	Prices()
	COOLDOWN[101] = true
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, nil)
	local shirt = Pick(plan, 101)
	T.ok(shirt and shirt.n == 1, "ready: planned, one craft")
	READY[101] = 3600
	local d = DrawDone()
	plan = Profit.Plan(Profit.Peek(), nil)
	T.eq(Pick(plan, 101), nil, "cooling down: not planned")
	T.eq(plan.why[Row(Profit.Peek(), 101)], "cooldown", "and why")
	T.eq(Drawn(d, "row", "Item 3000 x 1"), nil, "nor on the page's plan")
	-- Ready again, nothing else changed: the page plans it again (the plan is kept per cooldowns too).
	READY[101] = 0
	d = DrawDone()
	T.ok(Drawn(d, "row", "Item 3000 x 1"), "ready again: back in the plan")
	COOLDOWN, READY = {}, {}
end)

-- 7. Queue the Plan: once a plan.
T.case("Queue the Plan twice: queued once, and said so", function()
	Prices()
	QTY[2000] = 70   -- (seven bolts: a plan of its own, not one an earlier case queued)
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
	T.ok(#queue > 0, "queued: " .. once)
	button.onClick()
	counts = {}
	for _, e in ipairs(queue) do counts[#counts + 1] = e.spell .. "x" .. e.count end
	T.eq(table.concat(counts, ","), once, "pressed again: nothing added")
	T.eq(PRINTED[#PRINTED], "Plan already queued: see the |cffffd100Queue|r tab.", "and it says so")
	-- Drawn again (new prices that change nothing in it): still queued.
	version = version + 1
	d = DrawDone()
	button = Drawn(d, "buttons").a[1]
	T.eq(button.text, "Plan Queued", "the button says so")
	T.ok(button.off ~= true, "and stays a button (a controller reaches it)")
	-- Another plan (fewer listed): queued afresh.
	QTY[3000] = 20
	version = version + 1
	d = DrawDone()
	button = Drawn(d, "buttons").a[1]
	T.eq(button.text, "Queue the Plan", "a plan that changed can be queued")
	R.SetTab = wasSetTab
end)

-- 8. Why recipes are hidden, and why listed ones aren't planned.
T.case("one line for what's hidden; each unplanned row says why", function()
	Prices()
	GetMoney = function() return 100 * 10000 end
	-- (The cloak's cloth and a new recipe's material: the cloak known, its material unpriced.)
	KNOWN[102] = true
	RECIPES[104] = { 197, nil, { 1002, 1 }, { 3001, 1 } }
	KNOWN[104] = true
	local d = DrawDone()
	T.ok(Says(d, "1 more needs a material price."), "one priced product with a material unpriced: " .. table.concat(Lines(d), " | "))
	-- A thin margin: listed, its tooltip says why it isn't planned.
	AHP[3001] = 540   -- the cloak: 500 of cloth, 513 after the cut, 2.6%
	RECIPES[104] = nil
	KNOWN[104] = nil
	version = version + 1
	d = DrawDone()
	local cloak = Drawn(d, "row", "Item 3001")
	T.ok(cloak, "the thin cloak is listed")
	local lines = {}
	cloak.a.tip({ SetItemByID = function() end, AddDoubleLine = function() end,
		AddLine = function(_, text) lines[#lines + 1] = text end })
	T.ok(table.concat(lines, " | "):find("Not in the plan: under 10% return.", 1, true), "and why it isn't planned")
	-- A budget too small for the shirt: why, budget.
	KNOWN[102] = nil
	GetMoney = function() return 1500 end   -- 15 silver: 7.5 to spend
	version = version + 1
	local found = Profit._Search(197, "known")
	local plan = Profit.Plan(found, Profit.Spendable())
	T.eq(plan.why[Row(found, 101)], "budget", "the shirts don't fit the budget: why, budget")
	GetMoney = nil
end)

-- 9. A price from an addon that keeps no age (TSM, Auctioneer): its day isn't known.
T.case("another addon's price without an age: not filed, and Daylight UI's lows not mixed in", function()
	Prices()
	AUTOUSUAL = false
	local book = Market.Book()
	ADDON[3000], AGE[3000] = true, false
	Market.Record(3000, book)
	T.eq(book[3000], nil, "not filed as today")
	local today = math.floor(clock / DAY)
	LOWS[3000] = { today - 2, 500, today - 1, 500, today, 500 }
	version = version + 1
	T.eq(Market.Signal(3000), nil, "Daylight UI's lows aren't its history")
	-- With an age (Auctionator), or our own: filed as before.
	AGE[3000] = 3600
	Market.Record(3000, book)
	T.ok(book[3000], "an addon that keeps an age: filed")
	ADDON[3000], AGE[3000] = nil, nil
	version = version + 1
	T.eq(Market.Signal(3000).usual, 500, "our own price: the lows fill its days")
end)

-- 10. Words and clicks.
T.case("another player's recipes, learnable rows, the login line", function()
	Prices()
	local d = Recorder()
	local was = R.Profession
	R.Profession = function() return { line = 197, skill = 200, max = 225, linked = true } end
	ns.Page.Draw(d, {})
	T.ok(Says(d, "Another player's recipes: Profit covers only this character's."), "linked: " .. table.concat(Lines(d), " | "))
	R.Profession = was
	-- A recipe to learn opens where it's taught (the Missing tab), mouse and controller alike.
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
	d = Recorder()
	ns.Page.Draw(d, { pick = function() end })
	T.eq(Drawn(d, "row", "Item 3001").a.onClick, nil, "an older Glowey's Recipes without pickMissing: no click")
	Profit.SetScope("known")
	PlayFrames(50)
	R.Redraw = wasRedraw
	-- Without Glowey's Recipes' API: the login line in the game's language, the names in gold.
	local said
	local wasLocale, wasDR = rawget(_G, "GetLocale"), DaylightRecipes
	GetLocale = function() return "deDE" end
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) said = msg end }
	DaylightRecipes = nil
	local before = #FRAMES
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", {})
	local f = FRAMES[before + 1]
	f.UnregisterAllEvents = function() end
	f.scripts.OnEvent(f, "PLAYER_LOGIN")
	T.eq(said, "|cffffd100Glowey's Recipes: Profit|r benötigt |cffffd100Glowey's Recipes|r 3.3.0 oder neuer: Aktualisiert es, um den Reiter Gewinn zu sehen.", "German")
	GetLocale = function() return "xxXX" end
	f = nil
	before = #FRAMES
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", {})
	f = FRAMES[before + 1]
	f.UnregisterAllEvents = function() end
	f.scripts.OnEvent(f, "PLAYER_LOGIN")
	T.ok(said:find("needs |cffffd100Glowey's Recipes|r 3.3.0 or newer", 1, true), "English otherwise: " .. said)
	local ns2 = {}
	assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipesProfit", ns2)
	for _, loc in ipairs({ "enUS", "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
		local line = ns2.NEEDS[loc]
		local _, n = (line or ""):gsub("%%s", "")
		T.eq(n, 2, loc .. ": both names")
	end
	GetLocale, DaylightRecipes, DEFAULT_CHAT_FRAME = wasLocale, wasDR, nil
end)

return T.done()
