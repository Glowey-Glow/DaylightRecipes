-- 5.2.0 triage item 9: Tailoring 280-300 ends on 108 crafts of Mooncloth Reagent Bag (1257492),
-- 552g against Professionally Lost's 474g (design/route_parity.py). Investigated: not a solver or
-- data fault. From skill 1 with nothing learned, the Bag is the only recipe the route may plan
-- that still gives points past 285 (every other one there is a world-drop pattern, Wizardweave
-- Turban 18450 among them, or a reputation one); per point it is the cheaper of the two left at
-- 280 (Runecloth Cuffs 1257487 goes gray at 295). PL's guide ends on Wizardweave Turban, a drop.
-- Once the Turban is learned, the route uses it.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("Tailoring past 285: only the Bag is plannable from skill 1; a learned drop pattern is used", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.PriceAll(100)
	local guide = w.RD.Refresh(w.RD.Build(197))
	local ctx = { learned = {}, skill = 1, specHeld = function() return false end }
	local open = {}
	for id, r in pairs(guide.recipes) do
		if (r.grey or 0) > 295 and (r.learn or 0) <= 295 and w.Guide.Chance(r, 295) > 0 and w.RD.Allowed(guide, id, ctx) then
			open[#open + 1] = id
		end
	end
	table.sort(open)
	T.eq(table.concat(open, ","), "1257492", "past 295, only the Mooncloth Reagent Bag is allowed from skill 1")
	local ok, why = w.RD.Allowed(guide, 18450, ctx)
	T.ok(not ok and why == "drop", "Wizardweave Turban: a drop pattern, not planned until learned (" .. tostring(why) .. ")")
	local plan = w.Route.Solve(197)
	local last = plan.steps[#plan.steps]
	T.eq(last and last.spell, 1257492, "the route ends on the Bag")
	w.Know(18450)
	local again = w.Route.Solve(197)
	local uses = false
	for _, st in ipairs(again.steps) do if st.spell == 18450 and st.to == 300 then uses = true end end
	T.ok(uses, "the Turban learned: the route ends on it")
end)

return T.done()
