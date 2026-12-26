-- held/routedata-tie.diff (RouteData.lua Makers: each item's maker list sorted, lowest spell first). The maker lists were
-- filled in the order pairs walks ns.Recipes, which has no order of its own, and the first of equals is the one named or
-- used. Here every pairs walk inside RouteData.lua is handed a shuffled order (20 seeds, its own generator) and the
-- answers must not move: each item's makers, the guide's prep, craftedBy and tool makers, Can.Get's answer for every
-- material of the line ("Needs Mining" or "Needs Alchemy"), and the whole Gather It Yourself route of Tailoring and
-- Blacksmithing from 1 and from 60. Control: the same walks in the natural order (no shuffle) agree with seed 1's answer on
-- the fixed copy. FAILS on i-1 (the answers move with the order), passes with the held diff.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local TAILOR, SMITH, MINING, ALCHEMY = 197, 164, 186, 171
local SEEDS = 20

local realLoad = loadstring
local function Rng(seed)
	local x = seed
	return function(n)
		x = (x * 1103515245 + 12345) % 2147483648
		return math.floor(x / 65536) % n + 1
	end
end
local function KeyLess(a, b)
	local ta, tb = type(a), type(b)
	if ta ~= tb then return ta < tb end
	if ta == "number" or ta == "string" then return a < b end
	return tostring(a) < tostring(b)
end
-- pairs in a seeded random order (keys removed meanwhile are skipped, as pairs would).
local function Shuffled(rand)
	return function(t)
		local keys = {}
		for k in next, t do keys[#keys + 1] = k end
		table.sort(keys, KeyLess)
		for i = #keys, 2, -1 do
			local j = rand(i)
			keys[i], keys[j] = keys[j], keys[i]
		end
		local i = 0
		return function()
			while true do
				i = i + 1
				local k = keys[i]
				if k == nil then return nil end
				local v = rawget(t, k)
				if v ~= nil then return k, v end
			end
		end, t, nil
	end
end

-- A world whose RouteData.lua walks its tables in seed's order (nil: pairs itself).
local function World(seed)
	-- luacheck: globals loadstring (stood in for, then put back)
	local rand = seed and Rng(seed)
	loadstring = function(src, name)
		local f, e = realLoad(src, name)
		if f and rand and name == "@RouteData.lua" then
			setfenv(f, setmetatable({ pairs = Shuffled(rand) }, { __index = _G, __newindex = _G }))
		end
		return f, e
	end
	local good, w = pcall(RW.World, { line = TAILOR, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { TAILOR, 1, 300 }, { SMITH, 1, 300 } } })
	loadstring = realLoad
	if not good then error(w, 0) end
	w.settings.routeGather = true
	-- (Prices: the spread test_route_offer uses, 20 to 2019 copper by item, for every material of the two lines.)
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == TAILOR or data[1] == SMITH then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = 20 + (data[3][i] * 7919) % 2000 end
		end
	end
	return w
end

local function Sorted(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, KeyLess)
	return keys
end
-- Everything order could move, as text.
local function Answers(w)
	local out = {}
	local function add(...) local t = { ... } for i = 1, #t do t[i] = tostring(t[i]) end out[#out + 1] = table.concat(t, " ") end
	for _, line in ipairs({ TAILOR, SMITH }) do
		local g = w.RD.Build(line)
		for _, item in ipairs(Sorted(g.items)) do
			local m = w.RD.Makers(item)
			if m and #m > 1 then add("makers", line, item, table.concat(m, ",")) end
			local info = g.items[item]
			if info.craftedBy then add("craftedBy", line, item, table.concat(info.craftedBy, ",")) end
			if g.prep[item] then add("prep", line, item, g.prep[item]) end
			-- (Only this line had, at 1: what the page would name for a material another line makes.)
			local a = w.ns.Can.Get(g, item, { [line] = 1 }, false, true)
			add("can", line, item, a.ok, a.how, a.why, a.line, a.need)
		end
		for _, key in ipairs(Sorted(g.tools)) do add("tool", line, key, table.concat(g.tools[key].makers, ",")) end
	end
	for _, line in ipairs({ TAILOR, SMITH }) do
		for _, skill in ipairs({ 1, 60 }) do
			w.line = line
			w.char.route = nil                  -- (a fresh solve, nothing restored)
			w.SetSkill(skill, 300)
			local plan = w.Route.Solve(line)
			local steps = {}
			for _, st in ipairs(plan and plan.steps or {}) do
				local needs = st.needs and st.needs.text or ""
				if st.spell then steps[#steps + 1] = st.spell .. ":" .. st.from .. "-" .. st.to .. "x" .. tostring(st.crafts) .. needs end
			end
			local t = plan and plan.total or {}
			add("route", line, skill, "cost", t.cost, "training", t.training, "patterns", t.patterns, "|", table.concat(steps, " "))
		end
	end
	return out
end
local function Diff(a, b)
	local seen, n, first = {}, 0, nil
	for _, x in ipairs(a) do seen[x] = (seen[x] or 0) + 1 end
	for _, x in ipairs(b) do
		if seen[x] and seen[x] > 0 then seen[x] = seen[x] - 1 else n = n + 1 first = first or x end
	end
	return n + math.abs(#a - #b), first
end

local natural = Answers(World(nil))
local runs = {}
T.case("Tailoring and Blacksmithing, " .. SEEDS .. " shuffled table orders: every answer the same", function()
	local base, moved, kinds = nil, {}, {}
	for seed = 1, SEEDS do
		local got = Answers(World(seed))
		runs[seed] = got
		if not base then
			base = got
			SAY("SEED 1", #got, "answers")
			for _, x in ipairs(got) do
				if x:find("^route") or x:find("^makers") or (x:find("^can") and (x:find(" " .. MINING .. " ") or x:find(" " .. ALCHEMY .. " "))) then
					SAY("  ", x)
				end
			end
		else
			moved[seed] = Diff(base, got)
			-- (What moved, by kind: every answer of this seed not among seed 1's.)
			local have = {}
			for _, x in ipairs(base) do have[x] = true end
			for _, x in ipairs(got) do
				if not have[x] then
					local kind = x:match("^(%a+) %d+") .. " " .. (x:match("^%a+ (%d+ %d+)") or "")
					if not kinds[kind] then kinds[kind] = true SAY("MOVED seed", seed, x:sub(1, 220)) end
				end
			end
		end
	end
	for seed = 2, SEEDS do T.eq(moved[seed], 0, "seed " .. seed .. " against seed 1") end
end)
T.case("control: the natural order gives the same answers", function()
	T.ok(#natural > 50, "(answers read: " .. #natural .. ")")
	local n, first = Diff(runs[1] or {}, natural)
	if n > 0 then SAY("NATURAL differs from seed 1 in", n, "lines; first:", first) end
	T.eq(n, 0, "natural against seed 1")
end)
T.case("the case named: Gold and Truesilver Bar each have a Mining and an Alchemy maker", function()
	local w = World(nil)
	for _, item in ipairs({ 3577, 6037 }) do
		local lines = {}
		for _, spell in ipairs(w.RD.Makers(item) or {}) do lines[w.ns.Recipes[spell][1]] = true end
		T.ok(lines[MINING] and lines[ALCHEMY], item .. ": made by Mining and by Alchemy")
	end
end)
return T.done()
