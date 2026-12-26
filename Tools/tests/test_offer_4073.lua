-- held/test-offer-4073.diff, checked on its own terms: the Leatherworking 60 route kept at one set of prices and read at
-- another (test_route_offer's Kept(LEATHER, false, 1)). What the page says Cheaper Route Saves, what the page's Total
-- Purchase Estimate falls by when its Switch button is pressed, the route then restored from the character's save, and the
-- by-hand reason: the kept route makes its own Heavy Leather (4234) before the kits that use it, so 11906, the amount
-- that also charged those, less 7 x 1119 is 4073. Prices are the test's own (test_route_offer's Spread and Moved).
-- Passes on i-1 too: the held diff changes a test, not the addon; test_route_offer's pinned 11906 is what fails there.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING, HEAVY = 165, 393, 4234

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
local function World(price, save)
	local w = RW.World{ line = LEATHER, skill = 60, max = 75, side = "A", level = 60,
		professions = { { LEATHER, 60, 75 }, { SKINNING, 300, 300 } } }
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == LEATHER then for i = 1, #data[3], 2 do w.price[data[3][i]] = price(data[3][i]) end end
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.Forget("test")
	return w, w.Route.Solve(LEATHER)
end
local function Kept()
	local a = World(Spread)
	return World(Moved(1), a.char)
end
local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to end end
	return table.concat(out, " ")
end
local function InAll(plan) return plan.total.cost + plan.total.training + plan.total.patterns end
-- The page as drawn (RoutePage.lua over a recording doc), its money as plain copper.
local function Page(w)
	PG.Doc(w.ns)
	w.ns.Tips = { LineName = function() return "Profession" end }
	w.ns.Calc.Money = function(c) return "<" .. math.floor((c or 0) + 0.5) .. ">" end
	PG.Load(w.ns, "RoutePage.lua")
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, LEATHER)
	return d
end
local function Copper(d, prefix)
	for _, e in ipairs(d.items) do
		if e.kind == "row" and (e.left or ""):sub(1, #prefix) == prefix then return tonumber((e.right or ""):match("<(%-?%d+)>")) end
	end
end

T.case("by hand: the kept route makes 7 Heavy Leather at 1119 that its later steps use", function()
	local w, plan = Kept()
	T.eq(w.price[HEAVY], 1119, "Heavy Leather's price at the read prices")
	local makeAt, useAt, made = nil, nil, 0
	for i, st in ipairs(plan.steps) do
		local data = st.spell and w.ns.Recipes[st.spell]
		if data and type(data[4]) == "table" and data[4][1] == HEAVY then
			made = made + (st.crafts or 0) * (data[4][2] or 1)
			makeAt = makeAt or i
		end
		if data then
			for j = 1, #data[3], 2 do if data[3][j] == HEAVY then useAt = useAt or i end end
		end
	end
	SAY("HEAVY LEATHER made", made, "at step", makeAt, "first used at step", useAt, "route", Steps(plan))
	T.eq(made, 7, "7 made by the route")
	T.ok(makeAt and useAt and makeAt < useAt, "made before the step that uses it")
	T.eq(11906 - made * w.price[HEAVY], 4073, "11906 - 7 x 1119")
end)
T.case("the page: Cheaper Route Saves 4073, and Switch on the page lowers its total by that", function()
	local w, plan = Kept()
	T.eq(plan.better and plan.better.saves, 4073, "the plan's offer")
	local d = Page(w)
	T.eq(Copper(d, "Cheaper Route Saves"), 4073, "the row")
	local before = Copper(d, "Total Purchase Estimate to ")
	T.ok(before and before > 0, "(the page's total: " .. tostring(before) .. ")")
	T.eq(before, InAll(plan), "the page's total is the plan's in all")
	d:Click("Switch")                              -- (the page's own button: Route.Switch, then a redraw)
	local after = w.Route.Solve(LEATHER)
	T.ok(Steps(after) ~= Steps(plan), "the route changed")
	T.eq(InAll(plan) - InAll(after), 4073, "the plan's total falls by 4073")
	local d2 = Page(w)
	T.eq(before - Copper(d2, "Total Purchase Estimate to "), 4073, "the page's total falls by 4073")
	T.eq(after.better, nil, "nothing more offered")
	T.eq(d2:Button("Switch"), nil, "no Switch after")
	-- Restored: a new session from the character's save, at the same prices.
	local w3, restored = World(Moved(1), Copy(w.char))
	T.eq(Steps(restored), Steps(after), "restored: the route switched to")
	T.eq(InAll(restored), InAll(after), "restored: the same total")
	T.eq(restored.better, nil, "restored: nothing offered")
	T.eq(Copper(Page(w3), "Total Purchase Estimate to "), before - 4073, "restored: the page's total")
	SAY("TOTALS kept", InAll(plan), "after Switch", InAll(after), "restored", InAll(restored), "page before", before)
end)
T.case("control: with nothing moved, nothing offered and nothing to switch", function()
	local a = World(Spread)
	local w, plan = World(Spread, a.char)
	T.eq(plan.better, nil, "no offer at the prices it was saved at")
	T.eq(Page(w):Button("Switch"), nil, "no Switch")
end)
return T.done()
