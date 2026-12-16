-- Tools on the route (owner rule 2026-12-09): no step asks for a tool the route never gives. What a
-- recipe asks to be carried is the game client's (SpellTotems through Data/Client.lua's
-- ns.RecipeTools / ns.ToolItems, Tools/client.py); where a tool is sold, Data/ToolVendors.lua.
-- Before: Enchanting's route opened with Runed Copper Bracers (7418) and no Runed Copper Rod,
-- Engineering's Rough Copper Bomb (3922) with no Blacksmith Hammer, and nothing said so.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local LINES = { 129, 164, 165, 171, 185, 197, 202, 333 }

-- (`byPoint`: the point-by-point route alone (RouteSolver.WHOLE off), for the cases about one named tool:
-- at this file's made-up 10 copper prices the whole-route check finds routes that never need a Runed
-- Arcanite Rod, a micro-adjustor or a bolt of one's own, 2026-12-11.)
local function Solve(line, held, byPoint)
	local w = RW.World{ line = line, skill = 1, max = 300 }
	w.Solver.WHOLE = not byPoint
	for _, data in pairs(w.ns.Recipes) do
		for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
	end
	for item, n in pairs(held or {}) do w.held[item] = n end
	w.SetSkill(1, 300)
	return w, w.Route.Solve(line), w.RD.Build(line)
end

-- Every step's tools given at or before it: held, made by an earlier step, made first (its maker
-- usable there), or bought from a vendor of the side. Round 2 (owner route rule, PL-TOOLS-1/2/3): a
-- tool made first also has its maker learned (known, or a learn row: trainer and fee, or the
-- formula's vendor and price), its maker's own tools given before it, and what one craft of it takes
-- in the step's materials in all (so on the shopping list and in the cost); a bought tool's price is
-- in the route's totals once. Returns the problems, and the given rows.
local function Check(plan, guide, learned)
	learned = learned or {}
	local given, bad, rows = {}, {}, {}
	local stepSum, buys = 0, 0
	for _, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do
			rows[#rows + 1] = { st = st, need = need }
			if need.kind == "none" then
				bad[#bad + 1] = ("%d@%d: no way to tool %d"):format(st.spell, st.from, need.key)
			elseif need.kind == "make" then
				local m = guide.recipes[need.spell]
				if not m or (m.learn or 0) > st.from then bad[#bad + 1] = ("%d@%d: maker %d not usable yet"):format(st.spell, st.from, need.spell) end
				-- (Its maker learned, or how to learn it said: who teaches or sells it, at what price.)
				if m and not learned[need.spell] and m.src ~= "auto" then
					local l = need.learn
					if not (l and l.npcs and l.npcs[1] and (l.fee or l.words)) then
						bad[#bad + 1] = ("%d@%d: maker %d (%s) never learned on the route"):format(st.spell, st.from, need.spell, tostring(m.src))
					elseif m.src == "vendor" and not (l.how == "vendor" and l.item == m.pattern) then
						bad[#bad + 1] = ("%d@%d: maker %d's formula %s not bought"):format(st.spell, st.from, need.spell, tostring(m.pattern))
					end
				end
				-- (Its own tools given before it.)
				for _, k in ipairs(m and m.tools or {}) do
					if not given[k] then bad[#bad + 1] = ("%d@%d: maker %d's tool %d not given first"):format(st.spell, st.from, need.spell, k) end
				end
				-- (What one craft of it takes: in the step's materials in all.)
				for _, pair in ipairs(m and m.reagents or {}) do
					local n = (st.all and st.all.need and st.all.need[pair[1]]) or 0
					if n < pair[2] then
						bad[#bad + 1] = ("%d@%d: maker %d's %d x%d not in Materials in All"):format(st.spell, st.from, need.spell, pair[1], pair[2])
					end
				end
				given[need.key] = true
			elseif need.kind == "buy" then
				if not (need.npcs and need.npcs[1] and need.price) then bad[#bad + 1] = ("%d: buy row with no vendor"):format(st.spell) end
				buys = buys + (need.price or 0)
				given[need.key] = true
			else
				given[need.key] = true
			end
		end
		stepSum = stepSum + (st.all and st.all.cost or 0)
		local r = st.spell and guide.recipes[st.spell]
		for _, key in ipairs(r and r.tools or {}) do
			if not given[key] then bad[#bad + 1] = ("%d@%d: tool %d never given"):format(st.spell, st.from, key) end
		end
	end
	if plan.total and plan.total.cost < stepSum + buys then
		bad[#bad + 1] = ("route total %d leaves out a bought tool (steps %d + tools %d)"):format(plan.total.cost, stepSum, buys)
	end
	return bad, rows
end

-- (Lines whose routes have steps asking for a tool, from the client's SpellTotems: Blacksmithing and
-- Engineering a hammer, Enchanting a rod. The check above is never empty for them: round 2,
-- TEST-VACUOUS: before RouteData gave r.tools, it passed with nothing checked.)
local TOOLED = { [164] = true, [202] = true, [333] = true }

T.case("every profession: no step needs a tool, recipe or material the route never gives", function()
	for _, line in ipairs(LINES) do
		local _, plan, guide = Solve(line)
		T.ok(plan and plan.steps[1], line .. ": a route")
		local bad, rows = Check(plan, guide)
		T.ok(#bad == 0, line .. ": " .. table.concat(bad, "; "))
		if TOOLED[line] then
			local asks = 0
			for _, st in ipairs(plan.steps) do
				local r = st.spell and guide.recipes[st.spell]
				if r and r.tools and r.tools[1] then asks = asks + 1 end
			end
			T.ok(asks > 0 and #rows > 0, ("%d: %d steps ask for a tool, %d tool rows: checked, not empty"):format(line, asks, #rows))
		end
	end
end)

-- The same from the middle of each route: a character starting at 75, 150, 200 or 250 with nothing.
T.case("every profession from 75/150/200/250: the same, nothing held", function()
	for _, line in ipairs(LINES) do
		for _, sk in ipairs({ 75, 150, 200, 250 }) do
			local w = RW.World{ line = line, skill = sk, max = 300 }
			for _, data in pairs(w.ns.Recipes) do
				for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
			end
			w.SetSkill(sk, 300)
			local plan = w.Route.Solve(line)
			if plan and plan.steps[1] and plan.steps[1].spell then
				local bad = Check(plan, w.RD.Build(line))
				T.ok(#bad == 0, ("%d@%d: %s"):format(line, sk, table.concat(bad, "; ")))
			end
		end
	end
end)

local function Rows(plan)
	local out = {}
	for i, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do out[need.key] = { i = i, st = st, need = need } end
	end
	return out
end

T.case("Enchanting: each Runed Rod made before the first step needing it, never earlier than its recipe", function()
	local _, plan, guide = Solve(333, nil, true)
	local rows = Rows(plan)
	local first = plan.steps[1]
	T.eq(first.spell, 7418, "the route opens with Enchant Bracer - Minor Health (7418)")
	T.ok(rows[373] and rows[373].i == 1 and rows[373].need.kind == "make" and rows[373].need.spell == 7421,
		"Runed Copper Rod (7421) made first, on that step")
	for key, maker in pairs({ [374] = 7795, [375] = 13628, [376] = 13702, [377] = 20051 }) do
		local learn = guide.recipes[maker].learn
		for i, st in ipairs(plan.steps) do
			local r = st.spell and guide.recipes[st.spell]
			for _, k in ipairs(r and r.tools or {}) do
				if k == key then
					T.ok(st.from >= learn, ("step %d (%d at %d) needs tool %d: not before its maker's %d"):format(i, st.spell, st.from, key, learn))
				end
			end
		end
		if rows[key] then
			local n = rows[key].need
			T.ok(n.kind == "make" or n.kind == "made", ("tool %d: made (%s)"):format(key, n.kind))
			T.ok(n.spell == maker or guide.recipes[n.spell], ("tool %d by %s"):format(key, tostring(n.spell)))
		end
	end
	T.ok(rows[377] and rows[377].need.spell == 20051, "Runed Arcanite Rod (20051) made before the first Arcanite step")
end)

T.case("Enchanting: no Golden Rod step below 150 even when the cheapest enchant there wants one", function()
	local _, plan, guide = Solve(333, nil, true)
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		for _, k in ipairs(r and r.tools or {}) do
			T.ok(not (k == 375 and st.from < 150), ("Golden Rod step %d at %d"):format(st.spell, st.from))
		end
	end
	T.ok(guide.recipes[13646].gate == 150, "13646 waits for skill 150 (Runed Golden Rod's recipe)")
	-- A Golden Rod in the bags: no wait, no make row.
	local _, plan2, guide2 = Solve(333, { [11130] = 1 })
	T.ok(not guide2.recipes[13646].gate, "held: no wait")
	local rows = Rows(plan2)
	T.ok(not rows[375] or rows[375].need.kind == "held", "held: no make row")
	T.ok(rows[373] and rows[373].need.kind == "held" and rows[373].need.item == 11130, "a Golden Rod counts for the Copper Rod too")

end)

T.case("Engineering and Blacksmithing: the hammer bought, the spanner and the adjustor made first", function()
	local _, plan = Solve(202, nil, true)
	local rows = Rows(plan)
	T.ok(rows[162] and rows[162].need.kind == "buy" and rows[162].need.item == 5956 and rows[162].st.spell == 3922,
		"Blacksmith Hammer bought before Rough Copper Bomb (3922)")
	T.ok(rows[162].need.price == 18, "at the client's price (18 copper)")
	T.ok(rows[14] and rows[14].need.kind == "make" and rows[14].need.spell == 7430, "Arclight Spanner (7430) made first")
	T.ok(rows[14].st.from >= 50, "not before its recipe (50)")
	T.ok(rows[15] and rows[15].need.kind == "make" and rows[15].need.spell == 12590, "Gyromatic Micro-Adjustor (12590) made first")
	local _, bs = Solve(164, nil, true)
	local b = Rows(bs)
	T.ok(b[162] and b[162].need.kind == "buy", "Blacksmithing: the hammer bought before the first step needing it")
end)
-- Round 2 (PL-TOOLS-1/2): the case the owner named. Runed Arcanite Rod's formula (16243) is sold only
-- by a vendor; the Silver/Golden/Truesilver rods' recipes are trained. Each is learned on the route
-- before the step that needs the rod, and each rod's own materials (the Arcanite Rod, the pearl, the
-- essences and shards; the Copper Rod and its Mote of Magic at step 1) are on the shopping list.
T.case("Enchanting: every Runed Rod's recipe learned and its materials bought before it is needed", function()
	local _, plan = Solve(333, nil, true)
	local rows = Rows(plan)
	local copper = rows[373] and rows[373].need
	T.ok(copper and copper.kind == "make" and not copper.learn, "Runed Copper Rod: known from the start (auto), no learn row")
	local first = plan.steps[1].all.need
	T.ok((first[6217] or 0) >= 1 and (first[247786] or 0) >= 1, "step 1 buys a Copper Rod (6217) and a Mote of Magic (247786)")
	local copperMat
	for _, mat in ipairs(copper and copper.mats or {}) do if mat[1] == 6217 then copperMat = mat end end
	T.ok(copperMat and copperMat.npcs and copperMat.npcs[1], "the Copper Rod: where a vendor sells it")
	local trained = { [374] = { 7795, 6338 }, [375] = { 13628, 11128 }, [376] = { 13702, 11144 } }
	for key, e in pairs(trained) do
		local r = rows[key]
		T.ok(r and r.need.kind == "make" and r.need.spell == e[1], ("tool %d: made by %d"):format(key, e[1]))
		local l = r and r.need.learn
		T.ok(l and l.how == "trainer" and (l.fee or 0) > 0 and l.npcs and l.npcs[1], ("%d: learned at a trainer, its fee"):format(e[1]))
		T.ok(r and (r.st.all.need[e[2]] or 0) >= 1, ("%d's rod %d on that step's shopping list"):format(e[1], e[2]))
	end
	local arc = rows[377]
	local l = arc and arc.need.learn
	T.ok(l and l.how == "vendor" and l.item == 16243 and l.fee == 22000, "Formula: Runed Arcanite Rod (16243) bought at its vendor, 22000 copper")
	T.ok(l and l.npcs and l.npcs[1] == 12022, "from Lorelae Wintersong (12022)")
	local need = arc and arc.st.all.need or {}
	T.ok((need[16206] or 0) >= 1 and (need[13926] or 0) >= 1 and (need[16204] or 0) >= 10 and (need[16203] or 0) >= 4
		and (need[14343] or 0) >= 4 and (need[14344] or 0) >= 2,
		"Arcanite Rod, Golden Pearl, 10 Illusion Dust, 4 Greater Eternal Essence, 4 Small and 2 Large Brilliant Shards")
	-- The trainer fees in the training total.
	T.ok(plan.total.training >= 1000 + 2500 + 4000, ("training %d counts the three rod recipes' fees"):format(plan.total.training))
	-- (Round 2 fix PATTERN-NOT-IN-TOTAL: every pattern or formula the route buys, the rod's included,
	-- in the route's Patterns total, each once.)
	local want, seen = 0, {}
	local function add(learn, spell)
		if learn and learn.how ~= "trainer" and (learn.fee or 0) > 0 and not seen[spell] then
			seen[spell] = true
			want = want + learn.fee
		end
	end
	for _, st in ipairs(plan.steps) do
		add(st.learn, st.spell)
		for _, n in ipairs(st.tools or {}) do add(n.learn, n.spell) end
	end
	T.ok(want >= 22000, "the route buys formulas, the Runed Arcanite Rod's among them")
	T.eq(plan.total.patterns, want, "Patterns total: every formula bought, once")
	-- (Fix round 1, PATTERN-TOTAL-COUNTS-OWNED: a formula already held (bags, bank or mail: Store.Count's
	-- mine) is learned, not bought, and is not in Patterns to N.)
	local _, held = Solve(333, { [16243] = 1 }, true)
	local hl = Rows(held)[377]
	T.ok(hl and hl.need.learn and hl.need.learn.item == 16243, "held formula: its learn row is still there (Learn Pattern)")
	T.eq(held.total.patterns, want - 22000, "held formula: Patterns total leaves out the Runed Arcanite Rod's 22000")
end)

T.case("Engineering: the spanner's and adjustor's recipes trained, their bars bought, the hammer first", function()
	local _, plan = Solve(202, nil, true)
	local rows = Rows(plan)
	for key, e in pairs({ [14] = { 7430, 2840, 6 }, [15] = { 12590, 3859, 4 } }) do
		local r = rows[key]
		T.ok(r and r.need.kind == "make" and r.need.learn and r.need.learn.how == "trainer", ("%d: learn row at a trainer"):format(e[1]))
		T.ok(r and (r.st.all.need[e[2]] or 0) >= e[3], ("%d's %d x%d on the shopping list"):format(e[1], e[2], e[3]))
	end
	local hammer = rows[162]
	T.ok(hammer and rows[14] and (hammer.st.from <= rows[14].st.from), "the hammer comes no later than the spanner it makes")
	-- The hammer's 18 copper in the route's cost.
	local sum = 0
	for _, st in ipairs(plan.steps) do sum = sum + (st.all and st.all.cost or 0) end
	T.ok(plan.total.cost == sum + 18, ("route cost %d = steps %d + the hammer's 18"):format(plan.total.cost, sum))
end)

-- Round 2 (PL-STATIONS): each step carries the station its recipe is made at, from the client's
-- SpellCastingRequirements (Data/Client.lua's RecipeFocus): Blacksmithing at an anvil, Tailoring
-- at a loom or spinning wheel, Cooking at a fire.
T.case("stations: every step's station is the client's for its recipe", function()
	for _, line in ipairs(LINES) do
		local w, plan = Solve(line, nil, true)
		local seen = 0
		for _, st in ipairs(plan.steps) do
			if st.spell then
				T.eq(st.station, w.ns.RecipeFocus[st.spell], ("%d step %d: its station"):format(line, st.spell))
				if st.station then
					seen = seen + 1
					T.ok(type(w.ns.FocusNames[st.station]) == "string", ("station %d has a name"):format(st.station))
				end
			end
		end
		if line == 164 or line == 185 or line == 197 then T.ok(seen > 0, line .. ": some steps need a station") end
	end
end)

-- A maker already known: no learn row, and its fee not counted.
T.case("a rod recipe already known: no learn row", function()
	local w = RW.World{ line = 333, skill = 1, max = 300, known = { 7795 } }
	-- (Trips off: with every price alike, Lesser Stamina's own trainer trip is left out, and its rod
	-- with it: TRAINER TRIPS.)
	w.ns.RouteSolver.TRIPS = false
	for _, data in pairs(w.ns.Recipes) do
		for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
	end
	w.SetSkill(1, 300)
	local plan = w.Route.Solve(333)
	local rows = Rows(plan)
	T.ok(rows[374] and rows[374].need.spell == 7795 and not rows[374].need.learn, "Runed Silver Rod known: no learn row")
end)
return T.done()
