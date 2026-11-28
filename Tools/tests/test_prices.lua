-- Prices.Get: only our own prices (what was browsed or scanned), never older than two weeks.
-- Without Professionally Lost, and with it loaded, its scan full of prices and the old "Scanned
-- Prices" switch (plPrices, before 4.0.0) still on in a profile: nothing of its is ever read.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI ProfLost ProfLostCharDB ProfLost_Open ProfLost_Panel DaylightRecipesDB
-- luacheck: read globals NS T Fire NewObj InstallProfLost
local ns = NS
local Prices = ns.Prices
local DAY = 24 * 3600
local now = GAME.clock

local book = { items = {} }
GAME.db.prices["Realm-A"] = book

-- Ours only.
book.items[2589] = { p = 100, t = now - 3 * DAY }
T.eq(Prices.Get(2589), 100, "our own price")
T.eq(Prices.Get(9999), nil, "no price")
T.eq(Prices.Has(), true, "we have prices")
book.items[2592] = { p = 300, t = now - 15 * DAY }
T.eq(Prices.Get(2592), nil, "ours older than two weeks is not used")

-- How old a price is, and "Stale" past a day (Calc.STALE); none, or too old to use, has no age.
local Calc = ns.Calc
T.eq(Prices.Age(2589), 3 * DAY, "a price's age")
T.eq(Prices.Age(2592), nil, "one too old to use has none")
T.eq(Prices.Age(9999), nil, "no price, no age")
book.items[2590] = { p = 50, t = now - 3600 }
T.eq(Calc.STALE, DAY, "stale after a day")
T.eq((Calc.Stale(2590)), false, "an hour old: not stale")
local old, age = Calc.Stale(2589)
T.eq(old, true, "three days old: stale")
T.eq(age, 3 * DAY, "and its age with it")
T.eq((Calc.Stale(9999)), false, "no price: not stale")
book.items[2590] = nil

-- Professionally Lost loaded with prices of its own: nothing of its is read, switch or not.
local reads = 0
InstallProfLost({ prices = {
	[2589] = { 80, now - 1 * DAY },      -- seen later than ours
	[2592] = { 250, now - 2 * DAY },     -- ours is too old
	[4306] = { 500, now - 5 * DAY },     -- we have none
	[2318] = { 40, now - 20 * DAY },     -- its own is too old
	[2319] = { 60, now - 6 * DAY },      -- ours was seen later
} })
local price = ProfLost.Scan.Price
ProfLost.Scan.Price = function(itemID)
	reads = reads + 1
	return price(itemID)
end
T.snapshot()
book.items[2319] = { p = 70, t = now - 1 * DAY }
for _, on in ipairs({ false, true }) do
	-- (true: an old profile's "Scanned Prices", saved before 4.0.0.)
	GAME.settings.plPrices = on
	local what = on and "old switch on" or "old switch off"
	T.eq(Prices.Get(2589), 100, what .. ": ours, though its was seen later")
	T.eq(Prices.Get(2592), nil, what .. ": ours is too old, and its is not used")
	T.eq(Prices.Get(4306), nil, what .. ": only it has one: none")
	T.eq(Prices.Get(2319), 70, what .. ": ours")
	T.eq(Prices.Age(4306), nil, what .. ": and no age from it")
	T.eq(reads, 0, what .. ": its scan is not even read")
end
-- "Any prices at all" counts only ours.
book.items = {}
T.eq(Prices.Has(), false, "none of ours: none, whatever it scanned")
book.items[2589] = { p = 100, t = now - 3 * DAY }
T.eq(Prices.Has(), true, "ours count")
-- Its scan telling of new prices changes nothing of ours.
local version = Calc.version
ProfLost.Scan.notify()
T.run(5)
T.eq(Calc.version, version, "its scan's signal is not heard")
T.eq(reads, 0, "and still nothing of its is read")
-- (The test's own changes to the stand-in are undone before its tables are compared.)
ProfLost.Scan.Price = price
T.untouched("the whole test")

return T.done()
