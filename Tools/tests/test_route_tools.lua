-- Tools on the route (owner rule 2026-12-09): no step asks for a tool the route never gives. What a
-- recipe asks to be carried is the game client's (SpellTotems through Data/Client.lua's
-- ns.RecipeTools / ns.ToolItems, Tools/client.py); where a tool is sold, Data/ToolVendors.lua.
-- Before: Enchanting's route opened with Runed Copper Bracers (7418) and no Runed Copper Rod,
-- Engineering's Rough Copper Bomb (3922) with no Blacksmith Hammer, and nothing said so.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local LINES = { 129, 164, 165, 171, 185, 197, 202, 333 }

local function Solve(line, held)
	local w = RW.World{ line = line, skill = 1, max = 300 }
	for _, data in pairs(w.ns.Recipes) do
		for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
	end
	for item, n in pairs(held or {}) do w.held[item] = n end
	w.SetSkill(1, 300)
	return w, w.Route.Solve(line), w.RD.Build(line)
end

-- Every step's tools given at or before it: held, made by an earlier step, made first (its maker
-- usable there), or bought from a vendor of the side. Returns the problems, and the given rows.
local function Check(plan, guide)
	local given, bad, rows = {}, {}, {}
	for _, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do
			rows[#rows + 1] = { st = st, need = need }
			if need.kind == "none" then
				bad[#bad + 1] = ("%d@%d: no way to tool %d"):format(st.spell, st.from, need.key)
			elseif need.kind == "make" then
				local m = guide.recipes[need.spell]
				if not m or (m.learn or 0) > st.from then bad[#bad + 1] = ("%d@%d: maker %d not usable yet"):format(st.spell, st.from, need.spell) end
				given[need.key] = true
			elseif need.kind == "buy" then
				if not (need.npcs and need.npcs[1] and need.price) then bad[#bad + 1] = ("%d: buy row with no vendor"):format(st.spell) end
				given[need.key] = true
			else
				given[need.key] = true
			end
		end
		local r = st.spell and guide.recipes[st.spell]
		for _, key in ipairs(r and r.tools or {}) do
			if not given[key] then bad[#bad + 1] = ("%d@%d: tool %d never given"):format(st.spell, st.from, key) end
		end
	end
	return bad, rows
end

T.case("every profession: no step needs a tool the route never gives", function()
	for _, line in ipairs(LINES) do
		local _, plan, guide = Solve(line)
		T.ok(plan and plan.steps[1], line .. ": a route")
		local bad = Check(plan, guide)
		T.ok(#bad == 0, line .. ": " .. table.concat(bad, "; "))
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
	local _, plan, guide = Solve(333)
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
	local _, plan, guide = Solve(333)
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
	local _, plan = Solve(202)
	local rows = Rows(plan)
	T.ok(rows[162] and rows[162].need.kind == "buy" and rows[162].need.item == 5956 and rows[162].st.spell == 3922,
		"Blacksmith Hammer bought before Rough Copper Bomb (3922)")
	T.ok(rows[162].need.price == 18, "at the client's price (18 copper)")
	T.ok(rows[14] and rows[14].need.kind == "make" and rows[14].need.spell == 7430, "Arclight Spanner (7430) made first")
	T.ok(rows[14].st.from >= 50, "not before its recipe (50)")
	T.ok(rows[15] and rows[15].need.kind == "make" and rows[15].need.spell == 12590, "Gyromatic Micro-Adjustor (12590) made first")
	local _, bs = Solve(164)
	local b = Rows(bs)
	T.ok(b[162] and b[162].need.kind == "buy", "Blacksmithing: the hammer bought before the first step needing it")
end)
return T.done()
