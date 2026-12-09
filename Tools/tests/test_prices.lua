-- Prices.Get: only our own prices (what was browsed or scanned), never older than two weeks (Calc's
-- one freshness table: its "keep"); their ages on the server's clock; "Stale" past a day.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB
-- luacheck: read globals NS T Fire NewObj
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

-- "Any prices at all".
book.items = {}
T.eq(Prices.Has(), false, "none of ours: none")
book.items[2589] = { p = 100, t = now - 3 * DAY }
T.eq(Prices.Has(), true, "ours count")

return T.done()
