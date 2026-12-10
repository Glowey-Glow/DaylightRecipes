-- The route solver: for every skill point from the player's skill to the cap, the recipe with the
-- lowest expected cost a point (one craft's materials over the chance of a point) wins, orange and
-- yellow first, then green, then anything. Clean-up passes then make the route one a player can
-- follow: makers of made materials (bolts, cured hides) sized to what later steps use, no A-B-A
-- returns where merging costs little (RETURNS, below), no runs of one or two points, made-first
-- sizing, locked steps held.
-- Every price here is a steer weight: the solver ranks with it and never shows it. RoutePlan.lua
-- costs the shown steps again from Calc (Calc.PlanCost), so a stand-in for a missing price
-- (UNKNOWN_PRICE) never reaches a shown amount. Pure logic: runs headless (Tools/tests).
-- Ported from Professionally Lost's Engine/Solver.lua by PinnoWasHere (used with its author's
-- permission). Changes: Recipes' guide shape (named item fields: unlimited, stockOnly, cooldown,
-- src), the chance from RouteGuide (RouteData's corrected thresholds), and `opts.yield`, called every
-- few points so RoutePlan can spread one solve over several frames.
local _, ns = ...
if not ns.ok then return end

local Solver = {}
ns.RouteSolver = Solver

local STICKY = 1.15
local MAX_SKILL = 300  -- the top skill in Forever; recipes stay non-grey past it
local UNKNOWN_PRICE = 50000  -- copper; materials with no price are steered around
local UNAVAILABLE = 1e8	  -- copper; a cooldown-made material (Mooncloth) with no auction price

-- What the planner pays for `item`: its price, else a stand-in that steers around it.
local function priced(priceFn, guide, item)
	local gi = guide.items and guide.items[item]
	local p = priceFn(item, gi)
	if p then return p end
	return gi and gi.cooldown and UNAVAILABLE or UNKNOWN_PRICE
end
Solver.MIN_RUN = 3		   -- a shorter run joins a neighbouring step that can carry it
Solver.ABA_SLACK = 1.15	  -- a return to a recipe (A-B-A) is merged when that costs at most 15% more (RETURNS)
Solver.ABA_PASSES = 20	   -- merges looked for at most, one after another
Solver.YIELD_EVERY = 25      -- points a slice plans when the caller spreads a solve over frames
Solver.MAX_RESOLVES = 3	  -- extra solves at most, each dropping coupled recipes that ended with no step
local MISS_MAX = 1		   -- points a sized-again maker row may play from its end (the rowpoints rule's slack)

-- True when `r` is green at skill `s`: from the yellow-grey midpoint to grey, where a
-- craft rarely gives a point (Prof.DifficultyAt's green).
local function isGreen(r, s) return s >= ns.RouteGuide.GreenFrom(r) end

-- Whether recipe `r` can be crafted at skill `s`: known or learnable there, and its tools to be had
-- by then (r.gate: RouteData.ToolGates).
local function open(r, known, s) return (known or r.learn <= s) and (r.gate or 0) <= s end
Solver.IsGreen = isGreen

-- The skill where `r` turns green.
function Solver.GreenFrom(r) return ns.RouteGuide.GreenFrom(r) end

-- Orange or yellow first, then green, each from materials the player can get; a material
-- no one can get (a cooldown-made one with no auction price) only when nothing else gives
-- the point.
local TIERS = { { green = false }, { green = true }, { any = true } }
local NO_TIERS = {}

local function inTier(tier, r, s) return tier.any or isGreen(r, s) == tier.green end
local function affordable(tier, c)
	if c and (tier.any or c < UNAVAILABLE) then return c end
	return nil
end

-- A craft's bill of materials. Plain costs add up. Under Level-as-you-go the materials of
-- one skin or node kind (guide item `src`) share its loots: 8 Heavy Leather and a Heavy Hide
-- take the hide's 33 skins, not 33 plus 16. So a kind costs the most any one of its
-- materials needs. Only Pricing.GetCollect's "collect" effort shares; gold never does.
local function shareOf(how, info)
	return how == "collect" and info and info.src or nil
end
Solver.ShareOf = shareOf

local function billClear(bill)
	for i = 1, bill.n do bill.at[bill.keys[i]] = nil end
	bill.total, bill.n = 0, 0
end

local function billAdd(bill, cost, src)
	if not src then
		bill.total = bill.total + cost
		return
	end
	local was = bill.at[src]
	if not was then
		bill.n = bill.n + 1
		bill.keys[bill.n] = src
		bill.at[src] = cost
	elseif cost > was then
		bill.at[src] = cost
	end
end

-- The bill's sum, the kinds in the order they came, so equal bills sum alike.
local function billSum(bill)
	local total = bill.total
	for i = 1, bill.n do total = total + bill.at[bill.keys[i]] end
	return total
end

local function newBill() return { total = 0, n = 0, keys = {}, at = {} } end
local PREP_DEPTH = 3

-- Cost of one craft, and whether any material had no price. Under Level-as-you-go a prep
-- material (a Cured Heavy Hide, a Bolt of Linen Cloth) costs what making it takes, as the
-- point-by-point pass counts it, so the hide inside it shares its skins with the leather beside it.
function Solver.CraftCost(guide, recipe, priceFn)
	local bill, missing = newBill(), false
	local prep = guide.prep or {}
	local function add(item, n, depth)
		local info = guide.items and guide.items[item]
		local price, how = priceFn(item, info)
		if not price then
			price, missing = priced(priceFn, guide, item), true
		end
		local maker = how == "collect" and depth < PREP_DEPTH and prep[item] and guide.recipes[prep[item]]
		if maker then
			local runs = n / (maker.yield or 1)
			for _, pair in ipairs(maker.reagents) do add(pair[1], pair[2] * runs, depth + 1) end
			return
		end
		billAdd(bill, price * n, shareOf(how, info))
	end
	for _, pair in ipairs(recipe.reagents) do add(pair[1], pair[2], 0) end
	return billSum(bill), missing
end

-- The prices and credit each per-craft cost table came from (Solver.Priced), weak by table.
local pricing = setmetatable({}, { __mode = "k" })

-- Marks `cost` (recipe -> cost of one craft) as priced by `priceFn`, with `credit` (as Solver.Plan's
-- opts.credit) applied, so Solver.RouteTotal can price a route item by item. Returns `cost`.
function Solver.Priced(cost, priceFn, credit)
	pricing[cost] = { price = priceFn, credit = credit }
	return cost
end

-- A recipe that makes craft-only gear `item`, the lowest id when several do.
local function gearMaker(guide, item)
	local best
	for id, r in pairs(guide.recipes) do
		if r.makes == item and (not best or id < best) then best = id end
	end
	return best and guide.recipes[best]
end

-- What a route costs with each item counted once, at the prices `cost` came from. `list` holds the
-- route's steps in order, each { spell, crafts, paid }. A step pays its own materials. A prep or
-- craft-only product comes first from what earlier steps made, and the rest costs what making it
-- takes. A step with `paid` false (a locked one) adds its output and takes its share but costs
-- nothing. A credit (Enchanting's) is sized on the step's whole materials, as the solve sizes it,
-- and taken off what the step pays. Nil when `cost` carries no prices (Solver.Priced).
function Solver.RouteTotal(guide, list, cost)
	local how = pricing[cost]
	if not how then return nil end
	local priceFn, credit = how.price, how.credit
	local prep, craftOnly = guide.prep or {}, guide.craftOnly or {}
	local supply, total, own, whole = {}, 0, newBill(), newBill()

	-- Adds `n` of `item` to `bill`; with `take`, what earlier steps made comes first and free.
	local function add(bill, item, n, depth, take)
		local made = prep[item] or craftOnly[item]
		if made and take then
			local got = math.min(supply[item] or 0, n)
			supply[item] = (supply[item] or 0) - got
			n = n - got
		end
		if n <= 1e-9 then return end
		local maker = made and depth < PREP_DEPTH
			and (prep[item] and guide.recipes[prep[item]] or craftOnly[item] and gearMaker(guide, item))
		if maker then
			local runs = n / (maker.yield or 1)
			for _, pair in ipairs(maker.reagents) do add(bill, pair[1], pair[2] * runs, depth + 1) end
			return
		end
		local info = guide.items and guide.items[item]
		local _, way = priceFn(item, info)
		billAdd(bill, priced(priceFn, guide, item) * n, shareOf(way, info))
	end

	for _, st in ipairs(list) do
		local r = guide.recipes[st.spell]
		billClear(own)
		for _, pair in ipairs(r.reagents) do add(own, pair[1], pair[2] * st.crafts, 0, true) end
		if st.paid and st.crafts > 0 then
			local pays = billSum(own)
			if credit then
				billClear(whole)
				for _, pair in ipairs(r.reagents) do add(whole, pair[1], pair[2], 0) end
				local each = billSum(whole)
				pays = pays - (each - credit(st.spell, r, each)) * st.crafts
			end
			total = total + pays
		end
		if r.makes and (prep[r.makes] or craftOnly[r.makes]) then
			supply[r.makes] = (supply[r.makes] or 0) + st.crafts * (r.yield or 1)
		end
	end
	return total
end

-- True when every material of `a` is also a material of `b`.
local function usesOnly(a, b)
	local has = {}
	for _, pair in ipairs(b.reagents) do has[pair[1]] = true end
	for _, pair in ipairs(a.reagents) do
		if not has[pair[1]] then return false end
	end
	return true
end

-- The settle pass. A maker is a recipe whose product a
-- later step uses: a prep material (bolts, powders, grinding stones) or craft-only gear. Every craft
-- of it those steps need is made anyway, so it is made as early as it gives points, and the points
-- count. Off only for the simulator's self-test.
Solver.SETTLE = true

-- Expected crafts of `r` from skill `from` to `to`, with fractions.
local function craftsBetween(r, from, to)
	local total = 0
	for s = from, to - 1 do
		local p = ns.RouteGuide.Chance(r, s) * (r.ups or 1)
		if p <= 0 then return math.huge end
		total = total + 1 / p
	end
	return total
end

-- The skill `crafts` of `r` take the player to from `from`, point by point with fractions. It stops
-- at grey.
function Solver.Play(r, from, crafts)
	local x, left = from, crafts
	while left > 1e-9 do
		local s = math.floor(x)
		local p = ns.RouteGuide.Chance(r, s) * (r.ups or 1)
		if p <= 0 then break end
		local step = (s + 1 - x) / p
		if left >= step then
			left, x = left - step, s + 1
		else
			x, left = x + left * p, 0
		end
	end
	return x
end

-- Grows each maker's run in `picks` to the end its whole count reaches, played from its start. The
-- count is what later runs use of its product, less the bags. Makers settle lowest start first, and a
-- run only grows. A fixed point, the held current step and a pick that makes craft-only gear are
-- never overwritten; the maker's rest settles again past such a block. Then each maker is sized
-- again on the final picks, down to no less than the pick loop's own run. `usable(id)` says whether
-- the player can craft maker `id`.
local function settle(guide, skill, cap, picks, learned, usable, held, opts, holdId, holdEnd)
	local G = ns.RouteGuide
	local fixed = opts and opts.fixed or {}
	local cuts = opts and opts.cuts or {}
	local craftOnly, prep = guide.craftOnly or {}, guide.prep or {}
	held = held or {}

	local function runsOf()
		local runs, s = {}, skill
		while s < cap do
			local id, from = picks[s], s
			while s < cap and picks[s] == id and not (s > from and cuts[s]) do s = s + 1 end
			if id then runs[#runs + 1] = { id = id, from = from, to = s } end
		end
		return runs
	end

	-- Each maker's product per craft of recipe `id`, cached.
	local uses = {}
	local function usesOf(id, item)
		local key = id .. ":" .. item
		if uses[key] == nil then
			uses[key] = false
			for _, pair in ipairs(guide.recipes[id].reagents) do
				if pair[1] == item then uses[key] = pair[2] end
			end
		end
		return uses[key]
	end

	-- The makers whose product a pick uses, with their start in today's picks.
	local runs = runsOf()
	local makers, seen = {}, {}
	local function add(item, id)
		if seen[id] or not guide.recipes[id] then return end
		local start, used
		for _, run in ipairs(runs) do
			if run.id == id and not start then start = run.from end
			if run.id ~= id and usesOf(run.id, item) then used = used or run.from end
		end
		if not used then return end
		if not start and craftOnly[item] then return end
		seen[id] = true
		makers[#makers + 1] = { item = item, id = id, start = start or used }
	end
	for item, id in pairs(prep) do add(item, id) end
	for _, run in ipairs(runs) do
		local r = guide.recipes[run.id]
		if r.makes and craftOnly[r.makes] then add(r.makes, run.id) end
	end
	table.sort(makers, function(a, b)
		if a.start ~= b.start then return a.start < b.start end
		return a.id < b.id
	end)

	local floor = skill
	for _, m in ipairs(makers) do
		runs = runsOf()
		local M = guide.recipes[m.id]
		local s0, firstEnd
		for _, run in ipairs(runs) do
			if run.id == m.id and run.to > floor then
				s0, firstEnd = math.max(run.from, floor), run.to
				m.own = run.to
				break
			end
		end
		if not s0 and not craftOnly[m.item] then
			for _, run in ipairs(runs) do
				if run.to > floor and run.id ~= m.id and usesOf(run.id, m.item) then
					s0 = math.max(run.from, floor)
					if not learned[m.id] then s0 = math.max(s0, M.learn) end
					s0 = math.max(s0, M.gate or 0)
					firstEnd = s0
					break
				end
			end
		end
		local top = math.min(M.grey, cap)
		local ok = s0 and s0 < top and usable(m.id) and open(M, learned[m.id], s0)
			and G.Chance(M, s0) > 0
		if ok then
			-- Held stock-only materials cap what can be made (Level-as-you-go).
			local rareCap
			if opts and opts.rareFromStock then
				for _, raw in ipairs(M.reagents) do
					local info = guide.items and guide.items[raw[1]]
					if info and info.stockOnly == true then
						local n = (held[raw[1]] or 0) / raw[2]
						rareCap = math.min(rareCap or n, n)
					end
				end
			end
			-- Runs before the maker's start use the stock first.
			local stock = held[m.item] or 0
			for _, run in ipairs(runs) do
				local k = run.id ~= m.id and run.to <= s0 and usesOf(run.id, m.item)
				if k then
					local c = G.Crafts(guide.recipes[run.id], run.from, run.to)
					if c < math.huge then stock = math.max(0, stock - c * k) end
				end
			end
			m.stock, m.rareCap, m.settled = stock, rareCap, true
			local function need(E)
				local n = 0
				for _, run in ipairs(runs) do
					local k = run.id ~= m.id and run.to > E and usesOf(run.id, m.item)
					if k then
						local c = G.Crafts(guide.recipes[run.id], math.max(run.from, E), run.to)
						if c < math.huge then n = n + c * k end
					end
				end
				n = math.max(0, n - stock) / (M.yield or 1)
				if rareCap then n = math.min(n, rareCap) end
				return n
			end
			local function blocked(s)
				local id = picks[s]
				if id == m.id then return false end
				if fixed[s] then return true end
				if holdId and s < holdEnd then return true end
				-- A pick that only uses gear may shrink: the gear it no longer uses stays spare.
				local r = id and guide.recipes[id]
				return r and r.makes and craftOnly[r.makes] and true or false
			end
			local start, lo, done = s0, firstEnd, 0
			while start < top do
				local bestE, bestD
				for E = math.max(lo, start), top do
					local played = Solver.Play(M, start, need(E) - done)
					local d = math.abs(played - E)
					if not bestD or d <= bestD then bestE, bestD = E, d end
					if played < E - 1 then break end
				end
				local s = start
				while s < bestE and not blocked(s) do
					picks[s] = m.id
					s = s + 1
				end
				floor = math.max(floor, s)
				if s >= bestE then break end
				-- Blocked: the rest settles again from the block's end.
				local made = craftsBetween(M, start, s)
				if made == math.huge then break end
				done = done + made
				local b = s
				while b < top and blocked(b) do b = b + 1 end
				if b >= top or G.Chance(M, b) <= 0 then break end
				start, lo = b, b
			end
		end
	end

	-- A later maker's settle can take points from an earlier maker's consumers, so their need falls
	-- after the earlier maker was sized. Each maker is sized again on the final picks, latest first,
	-- and its last run gives its top points to the run after it. A run never ends below the pick
	-- loop's own run of the maker, so no second run is left behind it. A fixed point, the held step
	-- and a run after it that makes or uses craft-only gear stay as they are. A maker run after it
	-- that takes points now starts lower, so it is sized again too.
	local byId = {}
	for _, m in ipairs(makers) do byId[m.id] = m end
	local function gear(id)
		local r = guide.recipes[id]
		if r.makes and craftOnly[r.makes] then return true end
		for _, pair in ipairs(r.reagents) do
			if craftOnly[pair[1]] then return true end
		end
		return false
	end

	local function trim(m)
		local M = guide.recipes[m.id]
		runs = runsOf()
		local last, done = nil, 0
		for _, run in ipairs(runs) do
			if run.id == m.id then
				if last then done = done + craftsBetween(M, last.from, last.to) end
				last = run
			end
		end
		local a, b = last and last.from, last and last.to
		local after = b and b < cap and picks[b]
		local F = after and guide.recipes[after]
		if not (m.settled and F and done < math.huge and not gear(after) and not fixed[b] and not cuts[b]
			and not (m.own and m.own >= b)) then return end
		local nextMaker = F.makes and prep[F.makes] and byId[after]
		if F.makes and prep[F.makes] and not (nextMaker and nextMaker.settled) then return end
		-- The lowest point the run after can take over.
		local low = b
		while low > a do
			local s = low - 1
			local free = not fixed[s] and not (holdId and s < holdEnd)
				and open(F, learned[after], s) and G.Chance(F, s) > 0
				and not (isGreen(F, s) and not isGreen(M, s))
			if not free then break end
			low = s
		end
		local lo = math.max(low, m.own and m.own > a and m.own or a)
		local function need(E)
			local n = 0
			for _, run in ipairs(runs) do
				local k = run.id ~= m.id and run.to > E and usesOf(run.id, m.item)
				if k then
					local from = (run.from == b and run.id == after) and E or math.max(run.from, E)
					local c = G.Crafts(guide.recipes[run.id], from, run.to)
					if c < math.huge then n = n + c * k end
				end
			end
			n = math.max(0, n - m.stock) / (M.yield or 1)
			if m.rareCap then n = math.min(n, m.rareCap) end
			return n
		end
		local bestE, bestD, missB
		for E = lo, b do
			local d = math.abs(Solver.Play(M, a, math.max(0, need(E) - done)) - E)
			if not bestD or d <= bestD then bestE, bestD = E, d end
			if E == b then missB = d end
		end
		if bestE >= b then return end
		local before
		if nextMaker then
			before = {}
			for s = skill, cap - 1 do before[s] = picks[s] end
		end
		for s = bestE, b - 1 do picks[s] = after end
		if nextMaker then
			trim(nextMaker)
			-- Sizing the maker after it can change what its later runs use of this product. When that
			-- leaves this run's count playing more than a point from its end, and worse than it did,
			-- the picks go back to before this trim.
			runs = runsOf()
			local n = 0
			for _, run in ipairs(runs) do
				local k = run.id ~= m.id and run.to > bestE and usesOf(run.id, m.item)
				if k then
					local c = G.Crafts(guide.recipes[run.id], math.max(run.from, bestE), run.to)
					if c < math.huge then n = n + c * k end
				end
			end
			n = math.max(0, n - m.stock) / (M.yield or 1)
			if m.rareCap then n = math.min(n, m.rareCap) end
			local miss = math.abs(Solver.Play(M, a, math.max(0, n - done)) - bestE)
			if miss > MISS_MAX and miss > missB then
				for s = skill, cap - 1 do picks[s] = before[s] end
			end
		end
	end
	for i = #makers, 1, -1 do trim(makers[i]) end
end

-- A step makes first what stock and earlier steps leave short of a prep material no earlier step
-- makes (GuideTab.MakeShort). While that maker still gives points at the step's start, the step's
-- count is the one whose crafts, played after the maker's, end closest to the step's end. Ties keep
-- the larger count. A locked step keeps its count.
local function madeFirst(guide, steps, held, fixed)
	local prep = guide.prep or {}
	local have, makes = {}, {}
	for item in pairs(prep) do have[item] = held and held[item] or 0 end

	local function ended(r, st, crafts)
		local x = st.from
		for _, pair in ipairs(r.reagents) do
			local item = pair[1]
			local M = prep[item] and not makes[item] and guide.recipes[prep[item]]
			local short = M and pair[2] * crafts - have[item] or 0
			if short > 0 and ns.RouteGuide.Chance(M, math.floor(x)) > 0 then
				x = Solver.Play(M, x, math.ceil(short / (M.yield or 1)))
			end
		end
		return Solver.Play(r, x, crafts), x
	end

	for _, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r then
			local x0 = select(2, ended(r, st, st.crafts))
			if x0 > st.from and not fixed[st.from] and st.crafts < math.huge then
				local best, bestD = st.crafts, math.abs(ended(r, st, st.crafts) - st.to)
				for c = st.crafts - 1, 1, -1 do
					local d = math.abs(ended(r, st, c) - st.to)
					if d >= bestD then break end
					best, bestD = c, d
				end
				if best < st.crafts then
					st.cost = st.cost * best / st.crafts
					st.crafts = best
				end
			end
			for _, pair in ipairs(r.reagents) do
				if have[pair[1]] then have[pair[1]] = math.max(0, have[pair[1]] - pair[2] * st.crafts) end
			end
			if r.makes and prep[r.makes] then makes[r.makes] = true end
		end
	end
end

-- Steps from `skill` to the guide's end: { spell, from, to, crafts, cost }.
-- `learned` is a set of known recipe ids; known recipes are usable whatever their
-- learn level, others from their learn level on. `allow(id, recipe)`, when given,
-- drops recipes the player can't use (Sourcing.Filter). Every point goes to the
-- recipe that costs least per expected skill-up at `priceFn`'s prices; what the
-- player owns only lowers the shopping list, never the pick, so crafting or buying
-- materials doesn't reshuffle the guide. `prefer`, when given, is the last plan as
-- skill -> recipe id; its pick stays while within STICKY of the best. A material in
-- `guide.craftOnly` comes only from earlier steps: a recipe needing it is usable only
-- while what earlier picks made, plus `held` (craft-only item -> count in the
-- player's bags), covers it (no Fine Leather Belts made, no Dark Leather Belt).
-- `opts.rareFromStock` (Level-as-you-go) limits stock-only materials (guide item field 5:
-- Black Lotus, cooldown-made ones) to what `held` has, so a recipe uses the ones on hand
-- and other recipes the rest; the next re-plan adds it back as more turn up.
-- `opts.credit(id, recipe, cost)`, when given, returns a craft's cost after what its
-- output saves another guide (greens disenchanted for Enchanting).
-- `opts.plain` = { allow, price, touched(id, recipe), causes(id, recipe) }, when given, is the character
-- without the professions that change this guide: the filter and prices it would have.
-- When a step's recipe is `touched` (another profession let it in, cheapened it, or
-- credits it), the steps' field `plain` holds the plan without any of that, from the
-- same call, so rows can say which steps another profession changed.
-- `opts.fees` (Buy-and-power-level, where costs are gold) adds an unlearned
-- recipe's trainer fee, spread over the points it can give from here.
-- `opts.fillGaps` lets a recipe `allow` drops cover the points no allowed recipe can.
-- `opts.lastResort(id, recipe)` marks gap fillers tried only after the rest (fish recipes).
-- `opts.locked(id, recipe)` marks unlearned recipes the player can't get at all (a
-- pattern sold only at a standing they lack): never planned, not even to fill gaps.
-- `opts.fixed` (skill -> recipe id) holds the player's locked steps: those points take that
-- recipe whatever it costs, no later pass moves them, and the free points plan around them.
-- `opts.cuts` (a set of skills) starts a new step at each, so a locked step keeps its own range.
-- `opts.maker(id, recipe)`, when given, lets in a maker `allow` drops: one the player can craft
-- though its own materials fall outside the filter (the settle pass).
local function solve(guide, skill, learned, priceFn, allow, prefer, held, opts, credit, skip)
	local G = ns.RouteGuide

	-- Each item is priced once per solve. Prices can't change while it runs, and the memo
	-- dies with it.
	local asked, askedHow, rawPrice = {}, {}, priceFn
	priceFn = function(item, info)
		local p = asked[item]
		if p == nil then
			local how
			p, how = rawPrice(item, info)
			p = p or false
			asked[item], askedHow[item] = p, how or false
		end
		return p or nil, askedHow[item] or nil
	end

	local ids, spare, cost, prices, cap = {}, {}, {}, {}, 0
	local locked = opts and opts.locked
	-- (Recipes: a recipe that is no static candidate, `r.step`, can still be one for this solve: a
	-- dropped pattern in the bags. RouteSourcing.Candidate says.)
	local candidate = opts and opts.candidate
	for id, r in pairs(guide.recipes) do
		local allowed = not (skip and skip[id]) and (not allow or allow(id, r))
		local gettable = learned[id] or not (locked and locked(id, r))
		local step = r.step or learned[id] or (candidate and candidate(id, r))
		-- Gap fillers: guide recipes the filter drops, and any trainer recipe.
		local trainer = r.src == "trainer" or r.src == "auto"
		if opts and opts.fillGaps and gettable
			and (step and not allowed or not step and trainer) then
			spare[#spare + 1] = id
			cost[id] = Solver.CraftCost(guide, r, priceFn)
		end
		if step and allowed and gettable then
			ids[#ids + 1] = id
			cost[id] = Solver.CraftCost(guide, r, priceFn)
			if credit then cost[id] = credit(id, r, cost[id]) end
			for _, pair in ipairs(r.reagents) do
				if prices[pair[1]] == nil then
					prices[pair[1]] = priced(priceFn, guide, pair[1])
				end
			end
			if r.grey > cap then cap = r.grey end
		end
	end
	table.sort(ids)
	table.sort(spare)
	for _, id in ipairs(spare) do
		if guide.recipes[id].grey > cap then cap = guide.recipes[id].grey end
	end
	cap = math.min(cap, MAX_SKILL)

	local craftOnly, prep = guide.craftOnly or {}, guide.prep or {}

	-- Stock-only materials limited to what is held (Level-as-you-go), built once per solve.
	local rareSet = {}
	if opts and opts.rareFromStock then
		for item, it in pairs(guide.items or {}) do
			if it.stockOnly == true then rareSet[item] = true end
		end
	end
	local function rare(item) return rareSet[item] end

	local function priceOf(item)
		if prices[item] == nil then
			prices[item] = priced(priceFn, guide, item)
		end
		return prices[item]
	end

	-- Limited supplies on hand: crafted gear, prep and rare materials the player holds,
	-- plus what earlier picks make, minus what later picks use.
	local made, stock = {}, {}
	for item, n in pairs(held or {}) do
		if craftOnly[item] or prep[item] or rare(item) then made[item] = n end
		if prep[item] then stock[item] = n end
	end

	-- The current step: the last plan's recipe at `skill`, through the end of its run.
	-- Prep in the bags is free only after it, so bolts made for later steps don't hand
	-- the step to the cloak they feed. Once the player has gained a point on it (its run
	-- starts below `skill`), a known current step holds to its end while it still gives a
	-- point from materials the player can get, whatever the costs say now. The step it
	-- ends in is picked afresh. A held first step keeps its start as `since`, so the saved
	-- plan says it is under way.
	local usable, allowed = {}, {}
	for _, id in ipairs(ids) do usable[id], allowed[id] = true, true end
	for _, id in ipairs(spare) do usable[id] = true end
	-- A maker the player can craft: one the filter lets in, else one `opts.maker` passes.
	local makerOk = opts and opts.maker
	local function makerUsable(id)
		if not (allowed[id] or makerOk and makerOk(id, guide.recipes[id])) then return false end
		if cost[id] == nil then
			cost[id] = Solver.CraftCost(guide, guide.recipes[id], priceFn)
			if credit then cost[id] = credit(id, guide.recipes[id], cost[id]) end
		end
		return true
	end
	local holdId, holdEnd = prefer and prefer[skill], skill
	if holdId then
		while prefer[holdEnd] == holdId do holdEnd = holdEnd + 1 end
	end
	local reserveEnd = holdEnd
	local since = skill
	while holdId and prefer[since - 1] == holdId do since = since - 1 end
	if not (holdId and learned[holdId] and usable[holdId] and since < skill) then
		holdId, holdEnd = nil, skill
	end

	-- The skin or node kind whose loots `item` shares (shareOf), once per solve.
	local kinds = {}
	local function kindOf(item)
		local k = kinds[item]
		if k == nil then
			local info = guide.items and guide.items[item]
			local _, how = priceFn(item, info)
			k = shareOf(how, info) or false
			kinds[item] = k
		end
		return k or nil
	end

	-- Adds making `count` of a prep material (a Cured Heavy Hide) at skill `s` to `bill`;
	-- false when its recipe isn't usable yet or the rare materials on hand fall short.
	local function prepCost(item, s, count, bill)
		local maker = guide.recipes[prep[item]]
		if not maker or not open(maker, learned[prep[item]], s) then return false end
		local runs = count / (maker.yield or 1)
		for _, pair in ipairs(maker.reagents) do
			if rare(pair[1]) and (made[pair[1]] or 0) + 1e-9 < pair[2] * runs then return false end
			billAdd(bill, pair[2] * runs * priceOf(pair[1]), kindOf(pair[1]))
		end
		return true
	end

	-- Cost of one expected skill point at skill `s`: the craft's materials over the
	-- skill-up chance. Craft-only gear is already paid for by the step that made it
	-- (nil when earlier steps haven't made enough). Prep materials in the player's bags
	-- are free past the current step; the rest cost what making them takes, even when an
	-- earlier pick made them, so a bolt and the cloak that uses it don't trade points one by one.
	-- One bill, cleared for each point's cost: this runs per skill point per recipe.
	local bill = newBill()
	-- Dust the picks so far make (`opts.creditTake` adds to it), so a credit stops once the need is met.
	local spent = credit and opts.creditTake and {} or nil
	local function pointCost(r, p, s)
		billClear(bill)
		for _, pair in ipairs(r.reagents) do
			local item, use = pair[1], pair[2] / p
			if craftOnly[item] then
				if (made[item] or 0) + 1e-9 < use then return nil end
			elseif prep[item] then
				local short = use - (s < reserveEnd and 0 or (stock[item] or 0))
				if short > 0 and not prepCost(item, s, short, bill) then return nil end
			else
				if rareSet[item] and (made[item] or 0) + 1e-9 < use then return nil end
				billAdd(bill, use * (prices[item] or priceOf(item)), kindOf(item))
			end
		end
		local total = billSum(bill)
		-- What the output saves another guide, per craft, spread over the expected point.
		if credit then return credit(nil, r, total * p, spent) / p end
		return total
	end

	-- A trainer fee per point: the fee over the points the recipe gives from `s`.
	local fees = opts and opts.fees
	local function feeShare(id, r, s)
		if not fees or learned[id] or not r.fee or r.fee <= 0 then return 0 end
		return r.fee / math.max(1, r.grey - math.max(s, r.learn))
	end

	local fixed = opts and opts.fixed or {}
	local cuts = opts and opts.cuts or {}
	for s, id in pairs(fixed) do
		if s >= cap and s < MAX_SKILL then cap = s + 1 end
		local r = guide.recipes[id]
		if r and cost[id] == nil then
			cost[id] = Solver.CraftCost(guide, r, priceFn)
			if credit then cost[id] = credit(id, r, cost[id]) end
		end
	end

	local picks, prev = {}, nil
	local boost = G.boost
	-- (A slice ends every YIELD_EVERY points when the caller spreads the solve over frames.)
	local pause = opts and opts.yield
	for s = skill, cap - 1 do
		if pause and (s - skill) % Solver.YIELD_EVERY == Solver.YIELD_EVERY - 1 then pause() end
		local holdP
		if holdId and s < holdEnd then
			local r = guide.recipes[holdId]
			local p = G.Chance(r, s) * (r.ups or 1)
			holdP = p > 0 and pointCost(r, p, s) and p
			-- Blocked: the plan picks afresh from here.
			if not holdP then holdEnd = s end
		end
		-- The pick to hold on to: the last plan's at this skill, else the one before.
		local anchor = (prefer and prefer[s]) or prev
		local best, bestCost, bestP, anchorCost
		local lastResort = opts and opts.lastResort
		if holdP then best, bestP = holdId, holdP end
		local fix = fixed[s] and guide.recipes[fixed[s]]
		local fixP = fix and G.Chance(fix, s) * (fix.ups or 1)
		if fixP and fixP > 0 then
			best, bestP, holdP = fixed[s], fixP, fixP
			anchor = nil
		end
		for _, tier in ipairs(holdP and NO_TIERS or TIERS) do
			for _, id in ipairs(ids) do
				local r = guide.recipes[id]
				if open(r, learned[id], s) and inTier(tier, r, s) then
					-- Guide.Chance, inline: this loop runs per skill point per recipe.
					local grey = r.grey
					local p = s >= grey and 0 or s < r.yellow and 1 or (grey - s) / (grey - r.yellow)
					if boost ~= 1 and p > 0 then p = math.min(1, p * boost) end
					p = p * (r.ups or 1)
					if p > 0 then
						local c = pointCost(r, p, s)
						if c then c = affordable(tier, c + feeShare(id, r, s)) end
						-- Ties go to the recipe already known, then to the surer skill-up.
						local known = learned[id] == true
						if c and (not bestCost or c < bestCost
							or (c == bestCost and known and not learned[best])
							or (c == bestCost and known == (learned[best] == true) and p > bestP)) then
							best, bestCost, bestP = id, c, p
						end
						if c and id == anchor then anchorCost = c end
					end
				end
			end
			-- Nothing allowed gives a point here: the cheapest spare recipe fills the gap,
			-- a last-resort one (fish) only after the rest, an unlearned dropped pattern last.
			for pass = 1, 3 do
				if best then break end
				for _, id in ipairs(spare) do
					local r = guide.recipes[id]
					local rank = r.src == "pattern" and not learned[id] and 3
						or lastResort and lastResort(id, r) and 2 or 1
					if rank == pass and open(r, learned[id], s) and inTier(tier, r, s) then
						local p = G.Chance(r, s) * (r.ups or 1)
						local c = p > 0 and affordable(tier, pointCost(r, p, s))
						if c and (not bestCost or c < bestCost) then best, bestCost, bestP = id, c, p end
					end
				end
			end
			if best then break end
		end
		-- Hold the anchor while it is within STICKY of the best, except that a recipe
		-- unlocking here, or a cheaper one from the same materials (Heavy Wool over
		-- Wool Bandage), takes over at once.
		local unlocked = best and not learned[best] and guide.recipes[best].learn == s and s > skill
		local upgrade = anchorCost and best ~= anchor and usesOnly(guide.recipes[best], guide.recipes[anchor])
		-- A recipe the player knows takes over at once from a held one still to learn
		-- (Brilliant Smallfish, known, over Slitherskin Mackerel's pattern) when it costs no more.
		local known = anchorCost and best and learned[best] and not learned[anchor]
		if anchorCost and best ~= anchor and bestCost <= anchorCost and (unlocked or upgrade or known) then
			anchorCost = nil
		end
		if anchorCost and anchorCost <= bestCost * STICKY then
			best, bestP = anchor, G.Chance(guide.recipes[anchor], s) * (guide.recipes[anchor].ups or 1)
		end
		if best then
			local r = guide.recipes[best]
			if spent then opts.creditTake(spent, r, 1 / bestP) end
			for _, pair in ipairs(r.reagents) do
				local item, use = pair[1], pair[2] / bestP
				if prep[item] then
					-- What stock doesn't cover gets made now, spending its rare materials.
					local short = use - (made[item] or 0)
					local maker = guide.recipes[prep[item]]
					if short > 0 and maker then
						for _, raw in ipairs(maker.reagents) do
							if rare(raw[1]) then
								made[raw[1]] = math.max(0, (made[raw[1]] or 0) - raw[2] * short / (maker.yield or 1))
							end
						end
					end
				end
				if craftOnly[item] or prep[item] or rare(item) then
					made[item] = math.max(0, (made[item] or 0) - use)
				end
				if stock[item] then stock[item] = math.max(0, stock[item] - use) end
			end
			if r.makes and (craftOnly[r.makes] or prep[r.makes]) then
				made[r.makes] = (made[r.makes] or 0) + (r.yield or 1) / bestP
			end
		end
		picks[s] = best or false
		prev = best
	end

	-- Every recipe the point-by-point pass picked, before later passes move points.
	local picked = {}
	for s = skill, cap - 1 do
		if picks[s] then picked[picks[s]] = true end
	end

	if pause then pause() end
	if Solver.SETTLE ~= false then settle(guide, skill, cap, picks, learned, makerUsable, held, opts, holdId, holdEnd) end
	if pause then pause() end

	-- RETURNS (A-B-A): a recipe crafted, left for others, then crafted again (Cloak, then Armor
	-- while the hides last, then Cloak again; A-B-C-A; A-B-A-B) is cheapest point by point, but
	-- asks the player to switch crafts and come back. The rule (owner decision 2026-12-08):
	--   * A's two runs and everything between them (one or more runs of other recipes, no gap)
	--     become one run of A: the recipes between moved whole before it or after it in their own
	--     order, or left out with A carrying their points, whichever costs least;
	--   * taken when it costs no more than Solver.ABA_SLACK over the split order, measured on the
	--     points that change recipe (the split order's cost there: a long run of A around a short
	--     detour doesn't make every detour look small). The cost is the steer cost: one craft's
	--     materials over the chance of a point, point by point;
	--   * a point the move turns green is costed at its green chance (fewer points a craft, so more
	--     crafts), no longer refused outright as before 2026-12-08: that refusal kept Blacksmithing's
	--     Ornate Thorium Handaxe / Huge Thorium Battleaxe A-B-A-B (264-300) even where merging was
	--     cheaper;
	--   * never moved: recipes tied to other steps (making or using craft-only gear or prep: a
	--     maker's crafts are sized to what later steps use, so a return around one stays), a locked
	--     step, the held current step out of first place, a recipe to a point it can't give (not
	--     learned yet, gray);
	--   * looked at again after each merge (a merge can make the next one possible: A-B-A-B), at
	--     most Solver.ABA_PASSES times; each merge leaves fewer runs, so it ends.
	local function spanCost(list, from)
		local total = 0
		for i, id in ipairs(list) do
			local r, s = guide.recipes[id], from + i - 1
			local p = id and open(r, learned[id], s) and G.Chance(r, s) * (r.ups or 1) or 0
			if p <= 0 then return math.huge end
			total = total + cost[id] / p
		end
		return total
	end
	-- Recipes tied to other steps (making or using craft-only gear or prep) keep their
	-- order: a Dark Leather Belt can't move ahead of the Fine Leather Belts it uses.
	local function chained(id)
		local r = guide.recipes[id]
		if r.makes and (craftOnly[r.makes] or prep[r.makes]) then return true end
		for _, pair in ipairs(r.reagents) do
			if craftOnly[pair[1]] then return true end
		end
		return false
	end
	-- The picks as runs: { id, s, e } (id false for a gap), points s to e - 1.
	local function runsOf()
		local out, s = {}, skill
		while s < cap do
			local id, e = picks[s], s
			while e < cap and picks[e] == id do e = e + 1 end
			out[#out + 1] = { id = id, s = s, e = e }
			s = e
		end
		return out
	end
	-- One return merged (true), or none worth it (false).
	local function mergeOne()
		local runs = runsOf()
		for i = 1, #runs - 2 do
			local a = runs[i].id
			if a and not chained(a) then
				local j
				for k = i + 1, #runs do
					local id = runs[k].id
					if not id or chained(id) then break end
					if id == a then j = k break end
				end
				if j and j > i + 1 then
					local s0, e3 = runs[i].s, runs[j].e
					local pinned = false
					for s = s0, e3 - 1 do
						if fixed[s] then pinned = true break end
					end
					if not pinned then
						local old, between, outer = {}, {}, 0
						for s = s0, e3 - 1 do
							old[#old + 1] = picks[s]
							if picks[s] == a then outer = outer + 1 else between[#between + 1] = picks[s] end
						end
						local front, back, all = {}, {}, {}
						for _, id in ipairs(between) do front[#front + 1] = id end
						for _ = 1, outer do front[#front + 1] = a; back[#back + 1] = a end
						for _, id in ipairs(between) do back[#back + 1] = id end
						for n = 1, #old do all[n] = a end
						local was = spanCost(old, s0)
						-- The held current step stays first.
						local holding = s0 == skill and holdEnd > skill
						local f = holding and math.huge or spanCost(front, s0)
						local k = spanCost(back, s0)
						local x = spanCost(all, s0)
						local pick, best = back, k
						if f < best then pick, best = front, f end
						if x < best then pick, best = all, x end
						-- (Measured on the points that change crafts: the old order's cost there, so a
						-- long run of A around a short detour doesn't make any detour look small.)
						local base = 0
						for n = 1, #old do
							if pick[n] ~= old[n] then base = base + spanCost({ old[n] }, s0 + n - 1) end
						end
						if was < math.huge and best < math.huge and best - was <= base * (Solver.ABA_SLACK - 1) then
							for n, id in ipairs(pick) do picks[s0 + n - 1] = id end
							return true
						end
					end
				end
			end
		end
		return false
	end
	for _ = 1, Solver.ABA_PASSES do
		if not mergeOne() then break end
	end

	-- A run of one or two points (Scorpid Surprise for 64-65) joins the step before it,
	-- else the step after, when that recipe still gives points there: nobody buys a
	-- pattern or farms a rare drop for one craft.
	-- A neighbour carries a short run only where it is no greener than the run's own pick.
	-- A locked step's recipe the filter drops (`at` is its point) stays inside its lock.
	local function carries(id, from, to, at)
		local r = id and guide.recipes[id]
		if not (r and usable[id]) or chained(id) then return false end
		if fixed[at] and not allowed[id] then return false end
		local own = guide.recipes[picks[from]]
		for k = from, to - 1 do
			if not open(r, learned[id], k) or G.Chance(r, k) <= 0 then return false end
			if isGreen(r, k) and not isGreen(own, k) then return false end
		end
		return true
	end
	local s1 = skill
	while s1 < cap do
		local id, e = picks[s1], s1
		while e < cap and picks[e] == id and not (e > s1 and cuts[e]) and (fixed[e] ~= nil) == (fixed[s1] ~= nil) do e = e + 1 end
		-- Chained recipes (making or using craft-only gear or prep) keep their runs, and
		-- so do the held current step and the locked steps.
		local holding = (s1 == skill and holdEnd > skill) or fixed[s1] ~= nil
		if id and e - s1 < Solver.MIN_RUN and not chained(id) and not holding then
			local before, after = s1 > skill and picks[s1 - 1] or nil, e < cap and picks[e] or nil
			local into = (carries(before, s1, e, s1 - 1) and before) or (carries(after, s1, e, e) and after) or nil
			if into then
				for k = s1, e - 1 do picks[k] = into end
			end
		end
		s1 = e
	end

	local steps, s = {}, skill
	while s < cap do
		local spell, from = picks[s], s
		while s < cap and picks[s] == spell and not (s > from and cuts[s]) do s = s + 1 end
		if spell then
			local crafts = G.Crafts(guide.recipes[spell], from, s)
			steps[#steps + 1] = { spell = spell, from = from, to = s, crafts = crafts, cost = cost[spell] * crafts,
								  since = from == skill and spell == holdId and holdEnd > skill and since or nil }
		else
			steps[#steps + 1] = { spell = nil, from = from, to = s, crafts = 0, cost = 0 }
		end
	end
	if Solver.SETTLE ~= false then madeFirst(guide, steps, held, fixed) end
	-- Guide.SplitAtCaps reads it to place the trainer visits.
	steps.learned = learned
	return steps, Solver.Priced(cost, priceFn, credit), picked
end

function Solver.Plan(guide, skill, learned, priceFn, allow, prefer, held, opts)
	local credit = opts and opts.credit
	local steps, cost, picked = solve(guide, skill, learned, priceFn, allow, prefer, held, opts, credit)
	local plain = opts and opts.plain
	if not plain then return steps, cost end
	-- A coupled recipe that won points and then lost them all to later passes moved the plan
	-- but shows no row. When no shown step names a profession behind it, solve again without it,
	-- so a profession changes the plan only through rows that can name it.
	local causes, dropped = plain.causes, nil
	for _ = 1, Solver.MAX_RESOLVES do
		local shown, named = {}, {}
		for _, st in ipairs(steps) do
			if st.spell and not shown[st.spell] then
				shown[st.spell] = true
				for _, line in ipairs(causes(st.spell, guide.recipes[st.spell])) do named[line] = true end
			end
		end
		local gone = false
		for id in pairs(picked) do
			if not shown[id] then
				for _, line in ipairs(causes(id, guide.recipes[id])) do
					if not named[line] then
						dropped = dropped or {}
						dropped[id], gone = true, true
						break
					end
				end
			end
		end
		if not gone then break end
		steps, cost, picked = solve(guide, skill, learned, priceFn, allow, prefer, held, opts, credit, dropped)
	end
	local touched = false
	for _, st in ipairs(steps) do
		if st.spell and plain.touched(st.spell, guide.recipes[st.spell]) then touched = true break end
	end
	if touched then
		-- The last plan's touched picks are no anchor without the coupling, and a locked step
		-- on a touched recipe is not held there either. A plan saved by an older release can name
		-- a recipe the guide no longer has, which holds nothing.
		local function untouched(map)
			if not map then return nil end
			local out = {}
			for s, id in pairs(map) do
				local r = guide.recipes[id]
				if r and not plain.touched(id, r) then out[s] = id end
			end
			return out
		end
		local plainOpts = opts
		if opts.fixed then
			plainOpts = {}
			for k, v in pairs(opts) do plainOpts[k] = v end
			plainOpts.fixed = untouched(opts.fixed)
		end
		steps.plain = solve(guide, skill, learned, plain.price, plain.allow, untouched(prefer), held, plainOpts, nil)
	end
	return steps, cost
end
