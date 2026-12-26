-- What the queue's own crafts cover on the shopping list (Queue.Needs, Queue.NeedsByLine): a route's entry covers only
-- the route entries after it, as they are crafted in that order. An entry with no route (added by hand, or Profit's)
-- gives to all and takes from all, wherever it stands.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LEATHER, HEAVY = 165, 4234
local MAKE, USE = 20649, 3780               -- Medium Leather into Heavy Leather; Heavy Armor Kit takes 5 Heavy Leather

-- entries: { spell, count, route's from and to or nil }
local function Needs(...)
	local w = RW.World{ line = LEATHER, skill = 150, max = 225 }
	for _, e in ipairs({ ... }) do
		w.Queue.Add(e[1], e[2], e[3] and { route = { from = e[3], to = e[4], line = LEATHER } } or nil)
	end
	T.eq(#w.Queue.List(), select("#", ...), "(each its own entry)")
	local all, line = w.Queue.Needs(), w.Queue.NeedsByLine()[LEATHER] or {}
	T.eq(line[HEAVY], all[HEAVY], "by profession the same")
	return all[HEAVY]
end
T.case("the route's: used, then made: all to buy", function()
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 3, 105, 110 }), 10, "Heavy Leather")
end)
T.case("the route's: made, then used", function()
	T.eq(Needs({ MAKE, 3, 100, 105 }, { USE, 2, 105, 110 }), 7, "Heavy Leather")
end)
T.case("the route's: used, made, used", function()
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 3, 105, 110 }, { USE, 1, 110, 115 }), 12, "the last takes 3 of its 5")
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 30, 105, 110 }, { USE, 1, 110, 115 }), 10, "the first's stay to buy, however much is made after it")
end)
T.case("by hand: in either order, as before", function()
	T.eq(Needs({ USE, 2 }, { MAKE, 3 }), 7, "used, then made")
	T.eq(Needs({ MAKE, 3 }, { USE, 2 }), 7, "made, then used")
	T.eq(Needs({ USE, 2 }, { MAKE, 30 }), nil, "all made")
end)
T.case("by hand with the route's: each covers the other, as before", function()
	T.eq(Needs({ USE, 2 }, { MAKE, 3, 100, 105 }), 7, "by hand first, the route makes")
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 3 }), 7, "the route first, made by hand")
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 3, 105, 110 }, { USE, 1 }), 12, "what the route makes after its own use still serves the player's")
	T.eq(Needs({ USE, 2, 100, 105 }, { MAKE, 3, 105, 110 }, { MAKE, 4 }), 6, "10 short, 4 of them made by hand")
	T.eq(Needs({ MAKE, 3, 100, 105 }, { USE, 1, 105, 110 }, { USE, 1 }, { MAKE, 4 }), 3, "10 taken, 7 made: a unit counts once")
end)
return T.done()
