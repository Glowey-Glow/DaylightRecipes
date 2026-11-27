-- The price history (Market.lua), the profit search and plan (Profit.lua) and the page's
-- registration (Page.lua), on the plugin's real files over a stand-in for Glowey's Recipes' API
-- (DaylightRecipes.API): prices, recipes, what you know and the queue are the test's own.
-- luacheck: globals T ADDON_ROOT DaylightRecipes DaylightRecipesProfitDB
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
	PriceAge = function(id) return AGE[id] or 0 end,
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
	ItemInfo = function() return "x" end,
	Recipes = function() return RECIPES end,
	Cooldown = function() return false end,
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
	ItemName = function(id) return "Item " .. id end,
	RecipeName = function(spell) return "Recipe " .. spell end,
	Color = function() return 1, 1, 1 end,
	PricesNote = function() end,
	Print = function() end,
	DaylightLows = function(id) return LOWS[id] end,
}
DaylightRecipes = { API = R }
DaylightRecipesProfitDB = nil

local ns = {}
for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do
	assert(loadstring(read(file), "@" .. file))("DaylightRecipesProfit", ns)
end
local Market, Profit = ns.Market, ns.Profit
Market._SetClock(function() return clock end)
local function db() return DaylightRecipesProfitDB end

local function Prices()
	AHP = { [1000] = 100, [1001] = 50, [2000] = 400, [3000] = 1000, [3001] = 600, [3002] = 100000 }
	AGE, QTY, VENDOR = {}, {}, {}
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
	T.eq(plan.picks[1].n, 5, "five crafts when nothing says how many sell")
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

T.case("the tab: registered with Glowey's Recipes, history swept after prices change", function()
	T.ok(tabs.profit and tabs.profit.draw == ns.Page.Draw, "the Profit tab is Glowey's Recipes' to show")
	T.eq(tabs.profit.label, "Profit", "its words")
	T.eq(#heard, 1, "it listens for price changes")
	T.eq(ns.Page._MarketText({ days = 1 }), "price history: 1 day of 3", "a day's history says so")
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
	T.eq(s.sold, nil, "no sales: its days don't say how many were listed")
	T.eq(s.listed, nil, "nor how many are listed")
	T.eq(#db().market.R[3000], 3, "and nothing of its is saved: ours stays our own")
	LOWS = {}
	version = version + 1
end)

T.case("the history: one sighting a day, filed under the day it was seen", function()
	Prices()
	local book = Market.Book()
	Market.Record(3000, book)
	AHP[3000] = 1200
	Market.Record(3000, book)
	T.eq(#book[3000], 3, "the same day: one sighting")
	T.eq(book[3000][2], 1200, "the later one")
	AGE[3001] = 4 * DAY
	Market.Record(3001, book)
	T.eq(book[3001], nil, "a price four days old isn't filed")
	clock = clock + DAY
	AGE[3000] = 2 * DAY
	Market.Record(3000, book)
	T.eq(#book[3000], 3, "a lagging source's older sighting isn't slotted in")
	clock = 100 * DAY + 3600
end)

T.case("what the history says: usual price, trend, sales and pace", function()
	Prices()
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
	T.eq(s.sold, 7.5, "fewer listed while the price held: about 7.5 a day")
	T.eq(s.pace, "selling", "a third of what's listed goes a day")
	T.eq(Market.SellPrice(3000), 900, "sold at the lower of now and usual")
	T.eq(Market.Takes(3000), 8, "the market takes about a day's sales")
	-- More and more listed while the price falls: slow.
	book = Market.Book()
	prices, listed = { 1000, 1000, 950, 900, 850 }, { 10, 12, 15, 18, 20 }
	for i = 1, 5 do
		clock = start + (i - 1) * DAY
		AHP[3001], QTY[3001] = prices[i], listed[i]
		Market.Record(3001, book)
	end
	version = version + 1
	T.eq(Market.Signal(3001).pace, "slow", "a growing pile at a falling price")
	T.eq(Market.Signal(3001).sold, 0, "and none seen to sell")
	T.eq(Market.Takes(3001), 2, "then a tenth of what's listed (20)")
	clock = start
end)

T.case("fewer than three days: nothing said, the price now used", function()
	Prices()
	Market.Record(3000, Market.Book())
	local s = Market.Signal(3000)
	T.eq(s.days, 1, "one day")
	T.eq(s.usual, nil, "no usual price yet")
	T.eq(Market.SellPrice(3000), 1000, "the price now")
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

T.case("no sales known yet: a small guess, never hundreds", function()
	Prices()
	QTY[3000] = 3000
	T.eq(Market.Takes(3000), 10, "a pile of 3000 listed: ten at most")
	QTY[3000] = 40
	T.eq(Market.Takes(3000), 4, "40 listed: a tenth")
	QTY[3000] = 3
	T.eq(Market.Takes(3000), 1, "at least one")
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

return T.done()
