-- Gather It Yourself and the parts the route's own profession makes (RoutePlan.lua GatherPrice):
-- Engineering 53 with Mining, Copper Bars in the bags. A Copper Tube is made from Copper Bars on the
-- route, never bought, though a vendor sells a few. Without the rule the tube steered at a bought
-- part's weight (1), under the 2 bars it takes, so Rough Boomstick came first and bought its tubes.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local ENG, MINING = 202, 186
local BAR, FLUX, TUBE, BOLTS, STOCK = 2840, 2880, 4361, 4359, 4399
local MAKE_TUBE, BOOMSTICK = 3924, 3925

local function World(gather)
	local w = RW.World{ line = ENG, skill = 53, max = 75,
		professions = { { ENG, 53, 75 }, { MINING, 100, 150 } },
		known = { 3918, 3919, 3920, 3922, 3923, MAKE_TUBE, BOOMSTICK, 7430 } }
	w.PriceAll(500)
	w.price[BAR], w.price[FLUX], w.price[TUBE], w.price[BOLTS], w.price[STOCK] = 200, 90, 300, 200, 180
	w.price[2589], w.price[2835] = 24, 30
	w.held[BOLTS], w.held[BAR] = 20, 52
	w.settings.routeGather = gather
	w.Route.Forget("test")
	return w
end

-- The first step of `spell`, by index.
local function First(plan, spell)
	for i, st in ipairs(plan.steps) do if st.spell == spell then return i end end
	return nil
end

T.case("Gather It Yourself: tubes are made on the route, never bought", function()
	local w = World(true)
	local plan = w.Route.Solve(ENG)
	T.ok(plan, "a plan")
	for _, st in ipairs(plan.steps) do
		local src = st.all and st.all.src and st.all.src[TUBE]
		T.ok(not (src and ((src.ah or 0) > 0 or (src.vendor or 0) > 0 or (src.none or 0) > 0)),
			("step %s-%s buys no Copper Tube"):format(st.from, st.to))
	end
	local boom, tube = First(plan, BOOMSTICK), First(plan, MAKE_TUBE)
	if boom then T.ok(tube and tube < boom, "the tube is made before the Boomstick uses it") end
end)

return T.done()
