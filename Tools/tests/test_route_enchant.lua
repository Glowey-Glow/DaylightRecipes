-- Plan for Enchanting (routeEnchant; RoutePlan.lua's EnchantCredit, ported from Professionally Lost's
-- Shared.CreditFor): with Enchanting known and its route kept, another profession's route favors crafts
-- that disenchant into dust Enchanting still needs. A steer only: the costs shown stay Calc's.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local DUST = 10938   -- Lesser Magic Essence (Enchanting's route at even prices needs it)

-- A Tailoring world whose character also has Enchanting, its route solved and kept.
local function World(enchantOn)
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.settings.routeEnchant = enchantOn
	w.char.prof[333] = { skill = 1, max = 300 }
	w.Learn(333, 1, 300)   -- (in the game's list: a saved-only Enchanting no longer counts, 2026-12-16)
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == 333 or data[1] == 197 then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
		end
	end
	w.SetSkill(1, 300)
	return w
end

local function Uses(plan, ns)
	local out, crafts = {}, 0
	for _, st in ipairs(plan.steps) do
		if st.spell then
			out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to
			local data = ns.Recipes[st.spell]
			local de = data and data[4] and ns.Calc.Disenchant(data[4][1])
			for _, m in ipairs(de and de.mats or {}) do
				if m.itemID == DUST then crafts = crafts + (st.crafts or 0) end
			end
		end
	end
	return table.concat(out, " "), crafts
end

T.case("the steer changes the Tailoring pick toward greens that disenchant into dust Enchanting needs", function()
	local w = World(true)
	local ench = w.Route.Solve(333)
	T.ok(ench and ench.steps[1], "an Enchanting route")
	local needsDust = false
	for _, st in ipairs(ench.steps) do
		if st.all and (st.all.need[DUST] or 0) > 0 then needsDust = true end
	end
	T.ok(needsDust, "Enchanting's route needs Lesser Magic Essence")
	-- (Worth a lot now: Enchanting's kept route stays as it was solved.)
	w.price[DUST] = 2000
	local on = w.Route.Solve(197)
	local onSteps, onDust = Uses(on, w.ns)

	local off = World(false)
	off.Route.Solve(333)
	off.price[DUST] = 2000
	local plain = off.Route.Solve(197)
	local offSteps, offDust = Uses(plain, off.ns)
	T.ok(onSteps ~= offSteps, "the picks differ with Plan for Enchanting on")
	T.ok(onDust > offDust, ("more crafts that disenchant into Lesser Magic Essence (%d on, %d off)"):format(onDust, offDust))
	-- 5.2.0 "Changed because...": a step the plain plan wouldn't take at its start names Enchanting.
	local changed, wrong = 0, 0
	for _, st in ipairs(on.steps) do
		if st.cause then
			changed = changed + 1
			if st.cause.lines[1] ~= 333 then wrong = wrong + 1 end
		end
	end
	T.ok(changed > 0, "some step says it changed (" .. changed .. ")")
	T.eq(wrong, 0, "and names Enchanting")
	for _, st in ipairs(plain.steps) do T.eq(st.cause, nil, "Plan for Enchanting off: no step changed") end

	-- Without Enchanting: no steer, whatever the setting.
	local none = World(true)
	none.Route.Solve(333)
	none.price[DUST] = 2000
	none.char.prof[333] = nil
	none.Unlearn(333)
	none.Fire("SKILL_LINES_CHANGED")
	local alone = select(1, Uses(none.Route.Solve(197), none.ns))
	T.eq(alone, offSteps, "no Enchanting: the plain route")
end)

T.case("the costs shown stay Calc's: no credit in perCraft.cost or the totals", function()
	local w = World(true)
	w.Route.Solve(333)
	w.price[DUST] = 2000
	local plan = w.Route.Solve(197)
	local Calc = w.ns.Calc
	local checked = 0
	for _, st in ipairs(plan.steps) do
		if st.spell and st.perCraft then
			local made = false
			for _, m in ipairs(st.perCraft.mats) do if m[3] then made = true end end
			if not made then
				local sum = 0
				for _, m in ipairs(st.perCraft.mats) do sum = sum + Calc.PlanCost(m[1], m[2]) end
				T.eq(st.perCraft.cost, sum, "step " .. st.spell .. ": per craft at Calc's prices")
				checked = checked + 1
			end
		end
	end
	T.ok(checked > 0, "(steps checked)")
	-- The steer itself lowers a green's weight, never under a quarter.
	local ctx = { enchantNeeds = { [DUST] = 100 } }
	local credit, take = w.Route.EnchantCredit(ctx, function(item) return item == DUST and 5000 or nil end)
	local r = { makes = 2572, yield = 1 }   -- Red Linen Robe: disenchants into Lesser Magic Essence (profile 1)
	-- (Profile 1: 20% for 1-2, 0.3 each, at 5000: 1500 off a 1000 craft, held at the quarter.)
	T.eq(credit(nil, r, 1000), 250, "a 1000 craft steers at 250 (the floor) with dust worth more")
	T.eq(credit(nil, r, 2000), 500, "a 2000 craft: 1500 off")
	local spent = {}
	take(spent, r, 1000)
	T.eq(credit(nil, r, 1000, spent), 1000, "the need met: no credit")
	T.eq(w.Route.EnchantCredit({}, function() return 1 end), nil, "no needs: no steer")
end)

-- 5.2.0: the steer worked only once Enchanting's route had been worked out this session
-- (kept[333]); asked cold, another route was solved with no Enchanting needs at all. Now a cold
-- ask solves Enchanting's first: at once for Route.Solve, over frames (sliced) for Route.Get.
T.case("cold start: no Enchanting route kept, the steer is still applied", function()
	-- (The warm way, for the answer: Enchanting first, then Tailoring.)
	local warm = World(true)
	warm.Route.Solve(333)
	local want = select(1, Uses(warm.Route.Solve(197), warm.ns))
	local off = World(false)
	local plain = select(1, Uses(off.Route.Solve(197), off.ns))
	-- Cold, in one go: Enchanting's route solved first, the same Tailoring route as warm.
	local cold = World(true)
	T.eq(cold.Route.Get(333, true), nil, "(no Enchanting route kept)")
	local got = select(1, Uses(cold.Route.Solve(197), cold.ns))
	T.ok(cold.Route.Get(333, true) ~= nil, "Enchanting's route worked out first")
	T.eq(got, want, "the Tailoring route is the steered one")
	T.ok(want ~= plain, "(the steer changes it: " .. want .. " vs " .. plain .. ")")
	-- Cold, over frames: Route.Get queues Enchanting's solve first, then Tailoring's.
	local slow = World(true)
	local plan, why = slow.Route.Get(197)
	T.eq(plan, nil, "nothing yet")
	T.eq(why, "solving", "being worked out")
	slow.Updates(100000)
	T.ok(slow.Route.Get(333, true) ~= nil, "Enchanting's route was solved first, sliced")
	T.eq(slow.Route.Get(197, true), nil, "Tailoring's not yet (asked again when the page draws)")
	slow.Route.Get(197)
	slow.Updates(100000)
	local done = slow.Route.Get(197, true)
	T.ok(done ~= nil, "then Tailoring's")
	T.eq(done and select(1, Uses(done, slow.ns)), want, "steered, as a warm solve")
	-- Setting off, or no Enchanting: nothing solved for Enchanting.
	local none = World(false)
	none.Route.Solve(197)
	T.eq(none.Route.Get(333, true), nil, "Plan for Enchanting off: Enchanting's route not solved")
end)

-- B2 (2026-12-18): the list alone, cold. Its ask solves Enchanting first; a redraw must then solve its own line.
T.case("B2: the list warms Tailoring after Enchanting's route, no Route tab", function()
	local w = World(true)
	w.Route.Warm(197)
	for _ = 1, 20 do w.Route.Warm(197) end   -- (redraws while Enchanting's is under way)
	w.Updates(100000)
	T.ok(w.Route.Get(333, true) ~= nil, "Enchanting's route first")
	w.Route.Warm(197)
	w.Updates(100000)
	T.ok(w.Route.Step(197), "then Tailoring's step")
	local warm = World(true)
	warm.Route.Solve(333)
	local want = select(1, Uses(warm.Route.Solve(197), warm.ns))
	T.eq(select(1, Uses(w.Route.Get(197, true), w.ns)), want, "steered, as a warm solve")
end)

T.case("B2: Enchanting's solve always erroring is tried a few times, not once a redraw", function()
	local w = World(true)
	local n, reported = 0, 0
	w.Solver.Plan = function() n = n + 1 error("forced solve failure") end
	local was = rawget(_G, "geterrorhandler")
	rawset(_G, "geterrorhandler", function() return function() reported = reported + 1 end end)
	local ok, err = pcall(function()
		for _ = 1, 20 do
			w.Route.Warm(197)
			w.Updates(100000)
		end
	end)
	rawset(_G, "geterrorhandler", was)
	T.ok(ok, tostring(err))
	-- (Enchanting's 2, then Tailoring's own 2: a line each.)
	T.eq(n, 4, "20 redraws: solves")
	T.eq(reported, 4, "each reported")
end)

-- (Calls fn with the game's error handler off, and puts it back.)
local function Quiet(fn)
	local was = rawget(_G, "geterrorhandler")
	rawset(_G, "geterrorhandler", function() return function() end end)
	local ok, err = pcall(fn)
	rawset(_G, "geterrorhandler", was)
	if not ok then error(err, 0) end
end

T.case("B2: from the Route tab too, Enchanting and the line have 2 tries each", function()
	local w = World(true)
	local n = 0
	w.Solver.Plan = function() n = n + 1 error("forced solve failure") end
	Quiet(function()
		for _ = 1, 20 do
			w.Route.Get(197)
			w.Updates(100000)
		end
		T.eq(n, 4, "20 draws of Tailoring's tab")
		T.eq(select(2, w.Route.Get(197)), "failed", "Tailoring: why")
		T.eq(select(2, w.Route.Get(333)), "failed", "Enchanting: why")
		w.Updates(100000)
		T.eq(n, 4, "Enchanting's tab: no more tries")
	end)
end)

T.case("B2: only Enchanting's solve fails: 2 tries, then Tailoring's route without it", function()
	local w = World(true)
	local real, n = w.Solver.Plan, 0
	w.Solver.Plan = function(guide, ...)
		if guide.recipes[7418] then   -- (an Enchanting recipe: its guide)
			n = n + 1
			error("forced solve failure")
		end
		return real(guide, ...)
	end
	Quiet(function()
		for _ = 1, 20 do
			w.Route.Warm(197)
			w.Updates(100000)
		end
	end)
	T.eq(n, 2, "Enchanting's tries")
	T.ok(w.Route.Step(197), "Tailoring's step")
end)

return T.done()
