-- The one freshness table (Calc.Grade, PLAN-FINAL §4.2) at its edges, and what it means for an
-- amount the player sees: a price up to three days old is used (an Estimate), an older one is no
-- price at all (Calc.AH nil, so no page draws it), steps read in the last 15 minutes are "exact".
-- On the real Calc.lua, Store.lua and Prices.lua (mocks_prices.lua).
-- luacheck: globals GAME
-- luacheck: read globals T ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY, MIN = PW.DAY, 60
local w = PW.World({ recipes = { [100] = { 197, { 1, 10, 20, 30 }, { 2589, 2 }, { 2996, 1 } } } })
local Calc = w.Calc

T.case("the table's edges", function()
	T.eq(Calc.Grade(0, true), "exact", "steps just read")
	T.eq(Calc.Grade(15 * MIN, true), "exact", "steps 15 minutes old")
	T.eq(Calc.Grade(15 * MIN + 1, true), "fresh", "steps older than 15 minutes: fresh")
	T.eq(Calc.Grade(10, false), "fresh", "a sighting without steps is never exact")
	T.eq(Calc.Grade(DAY), "fresh", "a day old")
	T.eq(Calc.Grade(DAY + 1), "stale", "past a day")
	T.eq(Calc.Grade(3 * DAY), "stale", "three days old")
	T.eq(Calc.Grade(3 * DAY + 1), "old", "past three days")
	T.eq(Calc.Grade(14 * DAY), "old", "two weeks")
	T.eq(Calc.Grade(14 * DAY + 1), "none", "past two weeks")
	T.eq(Calc.Grade(nil), "none", "no sighting")
	T.eq(Calc.STALE, DAY, "the Stale mark the pages draw: past a day")
	T.eq(Calc.Worse("fresh", "old"), "old", "the worse of two")
	T.eq(Calc.Worse("exact", "stale"), "stale", "the worse of two")
end)

T.case("an amount is drawn only from a price up to three days old", function()
	w.Own(2589, 120, 2 * DAY)
	w.Own(2996, 300, 4 * DAY)
	T.eq(Calc.AH(2589), 120, "two days old: priced")
	T.eq(Calc.AH(2996), nil, "four days old: no price for any page")
	local info = Calc.PriceInfo(2996)
	T.eq(info.grade, "old", "but what is known says how old")
	T.eq(info.price, 300, "and what it was")
	T.eq(Calc.PriceInfo(2589).grade, "stale", "two days old: stale (an Estimate)")
	local copper, _, grade = Calc.PlanCost(2996, 5)
	T.eq(copper, nil, "an old price costs nothing in a plan")
	T.eq(grade, "old", "said as old")
	local _, how, g = Calc.RoutePrice(2996)
	T.eq(how, "auction", "the route's solver may still steer by it")
	T.eq(g, "old", "knowing it's old")
end)

T.case("a clock: ages are the server's", function()
	w.Own(2589, 120, 10)
	T.eq(w.Prices.Age(2589), 10, "ten seconds")
	GAME.clock = GAME.clock + DAY + 1
	w.Calc.Forget()
	T.eq(Calc.PriceInfo(2589).grade, "stale", "a day later: stale")
	GAME.clock = GAME.clock - DAY - 1
end)

T.case("an addon that keeps no age: an Estimate, never fresh", function()
	w.ns.Sources = {
		Get = function(id) if id == 4306 then return 500, nil end end,
		External = function() return { id = "tsm", name = "TradeSkillMaster" } end,
		Busy = function() end, ScanHandedOff = function() return false end,
	}
	w.Calc.Forget()
	T.eq(Calc.PriceInfo(4306).grade, "stale", "TSM's price: stale")
	T.eq(Calc.AH(4306), 500, "and shown")
	T.eq((Calc.Stale(4306)), false, "never called Stale on the page: its age isn't known")
	w.ns.Sources = nil
	w.Calc.Forget()
end)

return T.done()
