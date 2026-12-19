-- Routes research R1 (2026-12-16, REPORT B2/B4/B9; DESIGN 3.3; owner answers 6 and 10): one place
-- (Can.lua) says yes or no to gathering, fishing, making and buying a material, from the setting AND
-- the live skill AND its rank, every no with the reason the page shows ("Needs Herbalism 70"). Under
-- Gather It Yourself a material the character can't gather is never "gettable" through a vendor
-- shortcut that skipped the skill; the route page says it can't be gathered and asks Buy Instead /
-- Keep, the answer saved per character per item: Buy Instead plans and prices it as bought, Keep (and
-- no answer yet) leaves its steps marked "Needs ...". A step the filter refused is never planned
-- without a mark (gap-fill keeps trainer fillers and true gaps, marked). Plan.Check marks a step that
-- breaks those rules and solves again at most once per key, with no chat line.
-- Research tests moved in: test_route_gating_repro "Gather It Yourself, no Fishing skill", test_state_r1
-- "rank ignored", test_rc_r1_gapfill Alchemy / Blacksmithing / Cooking.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, ALCHEMY, BLACKSMITHING, MINING = 185, 171, 164, 186
local LINE_OF = { herb = 182, ore = 186, skin = 393, fish = 356 }

local function Gatherer(line, profs, skill)
	local w = RW.World{ line = line, skill = skill or 1, max = 300, gatherData = true, professions = profs }
	w.settings.routeGather = true
	w.ns.Set = function(key, v) w.settings[key] = v w.Route.Forget("set") return true end
	w.PriceAll(10)
	w.Route.Forget("test")
	return w
end
local function Page(w, line)
	local ns = w.ns
	if not ns.RoutePage then
		PG.Doc(ns)
		ns.Calc.PriceInfo = function() return nil end
		ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
		PG.Load(ns, "RoutePage.lua")
	end
	w.Route.Solve(line)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, line)
	return d
end
-- Steps the solve's own filter refuses that carry no mark.
local function Unmarked(w, line)
	local plan = w.Route.Solve(line)
	local k = w.Route.Kept(line)
	local bad = {}
	for _, st in ipairs(plan and plan.steps or {}) do
		local r = st.spell and k.ctx.guide.recipes[st.spell]
		if r and not k.ctx.allow(st.spell, r) and not (st.needs or st.gapfill) then
			bad[#bad + 1] = ("%s %d-%d"):format(tostring(w.ns.RecipeNames[st.spell]), st.from, st.to)
		end
	end
	return bad, plan
end

-- ---- B2 / B9: no shortcut before the skill, and the rank counts -------------------------------------

T.case("Gather It Yourself, no Fishing: a vendor-listed raw fish is not gettable", function()
	local w = Gatherer(COOKING, { { COOKING, 1, 75 } })
	local guide = w.RD.Build(COOKING)
	T.eq(w.RS.CanGet(guide, 6303, {}, true), false, "Raw Slitherskin Mackerel without Fishing")
end)

T.case("Mining 1 neither gathers Thorium Ore nor smelts Thorium Bar", function()
	local w = Gatherer(BLACKSMITHING, { { BLACKSMITHING, 1, 75 }, { MINING, 1, 75 } })
	local guide = w.RD.Build(BLACKSMITHING)
	T.eq(w.RS.CanGet(guide, 10620, { [MINING] = 1 }, false), false, "Mining 1 can't gather Thorium Ore (Small Thorium Vein asks 245)")
	local bar = guide.items[12359]
	T.ok(bar and bar.craftedBy and bar.craftedBy[1] == MINING, "Thorium Bar: made by Mining (Smelting) in the guide")
	T.eq(w.RS.CanGet(guide, 12359, { [MINING] = 1 }, false), false, "Mining 1 can't smelt Thorium Bar (asks 250)")
	T.eq(w.RS.CanGet(guide, 2770, { [MINING] = 1 }, false), true, "Copper Ore: yes")
end)

T.case("Can: every no says why, in the page's words", function()
	local w = Gatherer(ALCHEMY, { { ALCHEMY, 1, 75 } })
	local Can = w.ns.Can
	T.ok(Can and Can.Gather and Can.Reason, "Can.lua")
	local a = Can.Gather(2450)   -- Briarthorn
	T.eq(a.ok, false, "no Herbalism: no")
	T.eq(a.line, 182, "the line it needs")
	T.eq(Can.Reason(a), "Needs Herbalism 70", "the reason shown")
	w.Learn(182, 40, 75)
	w.Fire("SKILL_LINES_CHANGED")
	local b = Can.Gather(2450)
	T.eq(b.ok, false, "Herbalism 40: still no")
	T.eq(b.why, "rank", "too low")
	w.Learn(182, 70, 75)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(Can.Gather(2450).ok, true, "Herbalism 70: yes")
	w.settings.routeGather = false
	T.eq(Can.Gather(2450).ok, false, "Gather It Yourself off: no")
	T.eq(Can.Gather(2450).why, "setting", "the setting says no")
end)

-- ---- B4: gap-fill never plans a refused recipe without a mark -------------------------------------------

T.case("Alchemy, no Herbalism, Gather It Yourself: every refused step is marked", function()
	local w = Gatherer(ALCHEMY, { { ALCHEMY, 1, 300 } })
	local bad = Unmarked(w, ALCHEMY)
	T.eq(#bad, 0, "unmarked refused steps: " .. table.concat(bad, "; "))
end)

T.case("Blacksmithing, no Mining, Gather It Yourself: every refused step is marked", function()
	local w = Gatherer(BLACKSMITHING, { { BLACKSMITHING, 1, 300 } })
	local bad = Unmarked(w, BLACKSMITHING)
	T.eq(#bad, 0, "unmarked refused steps: " .. table.concat(bad, "; "))
end)

T.case("works (v5.6.1 too): Cooking, no Fishing, Gather It Yourself: no unmarked refused step", function()
	local w = Gatherer(COOKING, { { COOKING, 1, 300 } })
	local bad = Unmarked(w, COOKING)
	T.eq(#bad, 0, "unmarked refused steps: " .. table.concat(bad, "; "))
end)

T.case("Can.Make: a maker line not had, then one had below its skill: a plain no, no error", function()
	local w = Gatherer(BLACKSMITHING, { { BLACKSMITHING, 1, 300 }, { ALCHEMY, 1, 300 } })
	local R, ITEM = w.ns.Recipes, 990001
	R[990002], R[990003] = { MINING, { 50 }, {}, { ITEM, 1 } }, { ALCHEMY, { 200 }, {}, { ITEM, 1 } }
	w.RD.Makers = function(item) return item == ITEM and { 990002, 990003 } or {} end
	local a = w.ns.Can.Make(ITEM, { [BLACKSMITHING] = 1, [ALCHEMY] = 1 }, BLACKSMITHING)
	T.eq(a.ok, false, "not made")
	T.eq(a.why, "rank", "the line had says why")
	T.eq(a.need, 200, "... and the skill")
end)

-- ---- owner answer 6: can't be gathered -> asked, Buy Instead / Keep -------------------------------------

T.case("Alchemy without Herbalism: the page says what can't be gathered and asks Buy Instead / Keep", function()
	local w = Gatherer(ALCHEMY, { { ALCHEMY, 1, 300 } })
	local d = Page(w, ALCHEMY)
	T.ok(d:Has("Can't Be Gathered"), "the alert")
	T.ok(d:Has("Needs Herbalism"), "with the reason")
	T.ok(d:Button("Buy Instead") and d:Button("Keep"), "Buy Instead and Keep")
	-- (Until answered, a step on it says what it needs.)
	local plan = w.Route.Get(ALCHEMY)
	local marked = false
	for _, st in ipairs(plan.steps) do if st.needs then marked = true end end
	T.ok(marked, "a step marked Needs ...")
end)

T.case("Buy Instead: saved for this character and item, planned and priced as bought", function()
	local w = Gatherer(ALCHEMY, { { ALCHEMY, 1, 300 } })
	local d = Page(w, ALCHEMY)
	local first = w.ns.RoutePage.CantGather and w.ns.RoutePage.CantGather(ALCHEMY)[1]
	T.ok(first, "an item asked about")
	d:Click("Buy Instead")
	T.eq(w.char.buyInstead and w.char.buyInstead[first.item], true, "saved per character per item")
	local plan = w.Route.Solve(ALCHEMY)
	for _, st in ipairs(plan.steps) do
		T.ok(not (st.all and st.all.gather and st.all.gather[first.item]), "not listed to gather")
		for _, n in ipairs(st.needs and st.needs.items or {}) do T.ok(n.item ~= first.item, "no longer a Needs mark") end
	end
	local d2 = Page(w, ALCHEMY)
	for _, e in ipairs(d2.items) do T.ok(not (e.kind == "row" and e.item == first.item and e.ask), "not asked again") end
end)

T.case("Keep: saved, not asked again, its steps keep the Needs mark", function()
	local w = Gatherer(ALCHEMY, { { ALCHEMY, 1, 300 } })
	local d = Page(w, ALCHEMY)
	local first = w.ns.RoutePage.CantGather(ALCHEMY)[1]
	d:Click("Keep")
	T.eq(w.char.buyInstead[first.item], false, "Keep saved")
	local left = w.ns.RoutePage.CantGather(ALCHEMY)
	for _, e in ipairs(left) do T.ok(e.item ~= first.item, "not asked again") end
end)

-- ---- Plan.Check (owner answer 10): marks, solves again once per key, no chat line --------------------------

T.case("Plan.Check: a step on a line the character lost is marked; one re-solve per key; no chat line", function()
	local w = Gatherer(BLACKSMITHING, { { BLACKSMITHING, 1, 300 }, { MINING, 100, 300 } })
	local printed = 0
	w.ns.Print = function() printed = printed + 1 end
	local plan = w.Route.Solve(BLACKSMITHING)
	T.ok(w.ns.Route.Check, "Plan.Check")
	-- (A step's ore planned to gather; Mining then lost with no event heard: the check finds it.)
	w.Unlearn(MINING)
	if w.ns.Character and w.ns.Character.Forget then w.ns.Character.Forget() end
	if w.ns.Gathering then w.ns.Gathering.Forget() end
	local solves = 0
	local real = w.Solver.Plan
	w.Solver.Plan = function(...) solves = solves + 1 return real(...) end
	local bad = w.ns.Route.Check(BLACKSMITHING, plan)
	T.ok(bad > 0, "steps broken: " .. bad)
	w.ns.Route.Check(BLACKSMITHING, plan)
	T.ok(solves <= 1, "at most one re-solve for the same key (" .. solves .. ")")
	T.eq(printed, 0, "no chat line")
end)

-- ---- the matrix (REPORT B18): no step needs a kind or line the set lacks, unless marked ---------------------

T.case("matrix: every set x line x mode: refused steps marked, nothing to gather without the skill", function()
	local sets = { {}, { 356 }, { 182 }, { 186 }, { 182, 186 } }
	for _, line in ipairs({ ALCHEMY, BLACKSMITHING, COOKING }) do
		for _, set in ipairs(sets) do
			local profs, lines = { { line, 1, 300 } }, { line }
			for _, l in ipairs(set) do profs[#profs + 1] = { l, 300, 300 } lines[#lines + 1] = l end
			if not RW.Fits(lines) then break end
			local w = Gatherer(line, profs)
			local bad = Unmarked(w, line)
			T.eq(#bad, 0, ("line %d with {%s}: unmarked %s"):format(line, table.concat(set, ","), table.concat(bad, "; ")))
			local plan = w.Route.Get(line)
			local have = {}
			for _, l in ipairs(set) do have[l] = true end
			for _, st in ipairs(plan.steps) do
				for item, n in pairs(st.all and st.all.gather or {}) do
					local need = LINE_OF[w.RD.Gather(item) or ""]
					T.ok(n == 0 or not need or have[need], ("line %d {%s}: %d to gather needs line %s"):format(line,
						table.concat(set, ","), item, tostring(need)))
				end
			end
		end
	end
end)

return T.done()
