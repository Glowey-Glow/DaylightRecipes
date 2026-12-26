-- The route solver. First, point by point: for every skill point from the player's skill to the cap, the
-- recipe with the lowest expected cost a point (one craft's materials over the chance of a point)
-- wins, orange and yellow first, then green, then anything. Clean-up passes make that a route a player
-- can follow: makers of made materials (bolts, cured hides) sized to what later steps use, no A-B-A
-- returns where merging costs little (RETURNS, below), no runs of one or two points. Then the whole
-- route is checked as one (THE WHOLE-ROUTE CHECK, below): fees and patterns paid once, a green or a
-- dearer guaranteed craft where the route is better for it. Last, made-first sizing.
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
Solver.TRIP_SLACK = 1.5      -- a trainer trip is left out when that costs at most 50% more (TRAINER TRIPS)
Solver.TRIPS = true          -- TRAINER TRIPS (off only for the tests of other rules)
Solver.YIELD_EVERY = 25      -- points a slice plans when the caller spreads a solve over frames
Solver.MAX_RESOLVES = 3	  -- extra solves at most, each dropping coupled recipes that ended with no step
Solver.WHOLE = true          -- the whole-route check (off only for the tests that compare)
Solver.CRAFT_PRICE = 250     -- copper; what one craft counts for on top of its materials (opts.craftPrice)
Solver.UNSURE = 1.06         -- a craft that may give no point counts this many times its share
Solver.WHOLE_PASSES = 5      -- rounds of the whole-route check at most
Solver.WHOLE_SLICE = 120     -- work units a slice of it does when the caller spreads a solve over frames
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
-- count is the one whose crafts, played after the maker's, end closest to the step's end. Two ends as
-- far from it: the larger count. A locked step alike: a lock holds its recipe and range, never a count, so a step counts the same
-- new, kept and restored. Parts held give no point (`held`: what is owned as the count is made). A step in parts next to
-- each other (cut at a rank's cap): where the points of parts made for it count, each part takes what ends closest to its
-- own end, from its own start and what the ones before it leave of the held; else as RouteGuide.Cut has it.
-- `canMake(id, item, from)`, when given: whether maker `id` makes `item` for a step from `from` (RoutePlan: the queue's own
-- answer). One that can't gives no point.
local function madeFirst(guide, steps, held, bought, canMake)
	local prep = guide.prep or {}
	local have, makes = {}, {}
	for item in pairs(prep) do have[item] = held and held[item] or 0 end
	-- (A part that costs less bought is not made first.)
	for item in pairs(bought or {}) do makes[item] = true end

	local function ended(r, st, crafts)
		local x = st.from
		for _, pair in ipairs(r.reagents) do
			local item = pair[1]
			local id = not makes[item] and prep[item]
			local M = id and (not canMake or canMake(id, item, st.from)) and guide.recipes[id]
			local short = M and pair[2] * crafts - have[item] or 0
			if short > 0 and ns.RouteGuide.Chance(M, math.floor(x)) > 0 then
				x = Solver.Play(M, x, math.ceil(short / (M.yield or 1)))
			end
		end
		return Solver.Play(r, x, crafts), x
	end
	-- The count, `most` at most, that ends closest to the step's end. (Crafts past the recipe's gray end at the same
	-- skill as fewer do: the fewest that get there.)
	local function closest(r, st, most)
		local best, x = most, (ended(r, st, most))
		for c = most - 1, 1, -1 do
			local y = ended(r, st, c)
			if y < x and math.abs(y - st.to) >= math.abs(x - st.to) then break end
			best, x = c, y
		end
		return best
	end
	local function use(r, crafts)
		for _, pair in ipairs(r.reagents) do
			if have[pair[1]] then have[pair[1]] = math.max(0, have[pair[1]] - pair[2] * crafts) end
		end
	end

	local i = 1
	while i <= #steps do
		local st, first = steps[i], i
		local r = st.spell and guide.recipes[st.spell]
		local after = steps[i + 1]
		while r and after and after.spell == st.spell and after.from == st.to and st.crafts + after.crafts < math.huge do
			st = { spell = st.spell, from = st.from, to = after.to, crafts = st.crafts + after.crafts }
			i = i + 1
			after = steps[i + 1]
		end
		-- (Whether parts made for it give points.)
		local points = r and st.crafts < math.huge and select(2, ended(r, st, st.crafts)) > st.from
		if points and i > first then
			for k = first, i do
				local part = steps[k]
				part.crafts = closest(r, part, math.min(st.crafts, ns.RouteGuide.Crafts(r, part.from, part.to)))
				use(r, part.crafts)
			end
		else
			if points then
				local best = closest(r, st, st.crafts)
				if best < st.crafts then
					st.cost = st.cost and st.cost * best / st.crafts
					st.crafts = best
				end
			end
			local left = st.crafts
			for k = i, first + 1, -1 do
				steps[k].crafts = math.min(steps[k].crafts, left)
				left = left - steps[k].crafts
			end
			steps[first].crafts = left
			if r then use(r, st.crafts) end
		end
		if r and r.makes and prep[r.makes] then makes[r.makes] = true end
		i = i + 1
	end
end
Solver.MadeFirst = madeFirst

-- THE WHOLE-ROUTE CHECK (2026-12-11, the three-team route trial). The
-- point-by-point pass can't see that a trainer's fee or a pattern is paid once, that a made part can
-- be cheaper to buy, or that a dear recipe is bought for three points. Whole prices a full route:
-- every craft's materials, each fee and pattern once, what earlier steps make used by later ones, a
-- shortage of a made part at the cheaper of buying and making it. Improve then changes the route
-- (a recipe over a stretch, a recipe left out, a border moved) while that makes the whole cheaper.
--
-- GUARANTEED OR NOT: about the same money goes to the guaranteed point. A craft that may give no point
-- counts Solver.UNSURE times its share (players' counted crafts took 6% more than the chance line
-- says), and every craft counts Solver.CRAFT_PRICE on top of its materials, so a step that takes more
-- crafts has to save at least that much for each extra one. A point Overtime lifts to 100% is
-- guaranteed. `own.craftPrice` is in the prices' unit (copper; loots under Gather It Yourself).
--
-- NEVER DEARER than the route it is given, in the prices' own unit, whichever of the two known chance
-- rules the game uses: the straight line from yellow to gray (RouteGuide.Chance: what everything shown
-- uses, and what players counted on Classic), or the older server rule of 75% yellow and 25% green.
-- The chance itself isn't proven on Forever.
local NONE = 1e8                  -- a made part or rare material that can't be had: never worth it
-- Whether the route a sum prices has tool `key` already (`know`: Whole's per-sum set). Its own function so a test can
-- turn the check off for one case (test_route_toolonce's negative control); no state.
function Solver.ToolHad(know, key) return know[key] == true end
local function Whole(guide, skill, cap, own)
	local G = ns.RouteGuide
	local recipes, learned = guide.recipes, own.learned
	local prep, craftOnly = guide.prep or {}, guide.craftOnly or {}
	local craftPrice = own.craftPrice or 0
	local paid = own.partsPaid
	local W = {}

	-- What a route pays to learn `id`, once: a trainer's fee or a pattern's price. A pattern in the
	-- bags is paid for; one sold for a currency (Merchant's Favor) or with no known price steers as
	-- a material without a price does, never as free.
	local fees = {}
	local function feeOf(id)
		local f = fees[id]
		if f then return f end
		local r = recipes[id]
		f = 0
		if own.offers and own.offers[id] then
			f = own.offers[id]
		elseif own.fees and not learned[id] then
			if r.src == "trainer" then
				f = r.fee or 0
			elseif not (r.pattern and own.held and (own.held[r.pattern] or 0) > 0) then
				f = r.price or r.pattern and UNKNOWN_PRICE or 0
			end
		end
		fees[id] = f
		return f
	end

	-- What one made part costs away from the route's own steps: { buy, make, crafts, at (the skill it can
	-- be made from), by (its maker), steer }. `steer`: its buy is Gather It Yourself's steer weight ("collect",
	-- loots, no price anyone pays), so it is made whenever it can be, as Solver.CraftCost and the
	-- point-by-point pass count it; bought only while it can't be made. `guess`: a material with no price is
	-- in `make` (at its stand-in).
	local parts = {}
	-- What one of part `sub` costs inside another: money, crafts, the skill it can be made from, whether that is
	-- a guess. (own.partsPaid: the plan makes none for it, so its price when it has one.)
	local function inner(sub)
		if sub.make and (sub.steer or not sub.buy or not paid and sub.make + craftPrice * sub.crafts < sub.buy) then
			return sub.make, sub.crafts, sub.at, sub.guess
		end
		return sub.buy or UNKNOWN_PRICE, 0, 0, not sub.buy
	end
	local function partOf(item, depth)
		local u = parts[item]
		if u then return u end
		local info = guide.items and guide.items[item]
		local buy, how = own.price(item, info)
		u = { buy = buy or nil, crafts = 0, steer = how == "collect" }
		local id = prep[item]
		local m = id and recipes[id]
		-- (how "bought": the player answered Buy Instead for this part (RoutePlan's GatherPrice): never made.)
		if m and depth < PREP_DEPTH and how ~= "bought" and own.makes(id) then
			local cost, crafts, at = 0, 1, math.max(m.gate or 0, learned[id] and 0 or m.learn or 0)
			local bill = newBill()
			for _, pair in ipairs(m.reagents) do
				if own.rare(pair[1]) then
					at = math.huge
				elseif prep[pair[1]] then
					local each, runs, from, guess = inner(partOf(pair[1], depth + 1))
					cost, crafts = cost + each * pair[2], crafts + runs * pair[2]
					at = math.max(at, from)
					u.guess = u.guess or guess
				else
					billAdd(bill, own.priceOf(pair[1]) * pair[2], own.kindOf(pair[1]))
					u.guess = u.guess or not own.known(pair[1])
				end
			end
			if at < math.huge then
				local yield = m.yield or 1
				u.make, u.crafts, u.at, u.by = (cost + billSum(bill)) / yield, crafts / yield, at, id
			end
		end
		parts[item] = u
		return u
	end

	-- A part's steer cost: for proposals only.
	local function partCost(item)
		if craftOnly[item] or own.rare(item) then return 0 end
		local u = partOf(item, 0)
		local make = u.make and u.make + craftPrice * u.crafts
		if make and u.steer then return make end
		return make and u.buy and math.min(make, u.buy) or make or u.buy or NONE
	end

	-- What having tool `key` (a runed rod, a hammer) costs a route first needing it at skill `s`, once, as the page has
	-- the player get it (RouteData.ToolNeeds): 0 held; else made by the first of its makers (lowest learn skill first)
	-- usable at `s` (learned, or its learn skill and gate reached), its fee, materials and own tools; else a vendor's
	-- price. Kept, per tool by skill and depth, is the tool's own part only, never a sum over its sub-tools: { c = its
	-- fee and materials (or price, or 0), guess, by = that maker, fee, subs = the maker's own tool keys }. It hangs on
	-- nothing but the solve (learned, held, prices and fees), never on what a route has paid: a sub-tool's usable maker
	-- follows `s` too, so the top maker alone is no key (DDS-15 F9).
	local tools = {}
	local function toolNode(key, depth, s)
		local t = guide.tools and guide.tools[key]
		local first = 0
		for i, id in ipairs(depth < 4 and t and t.makers or {}) do
			local m = recipes[id]
			if m and (learned[id] or (m.learn or 0) <= s and (m.gate or 0) <= s) then first = i break end
		end
		local at = tools[key]
		if not at then at = {} tools[key] = at end
		local slot = s * 8 + depth
		local node = at[slot]
		if node then return node end
		local c, by, fee, subs
		local guess = false
		for _, item in ipairs(t and t.items or {}) do
			if own.held and (own.held[item] or 0) > 0 then c = 0 end
		end
		if not c and first > 0 then
			by = t.makers[first]
			local m = recipes[by]
			fee = feeOf(by)
			c = fee
			for _, pair in ipairs(m.reagents) do
				c = c + own.priceOf(pair[1]) * pair[2]
				guess = guess or not own.known(pair[1])
			end
			subs = m.tools
		end
		c = c or t and t.buy and t.price or 0
		node = { c = c, guess = guess, by = by, fee = fee or 0, subs = subs }
		at[slot] = node
		return node
	end
	-- What tool `key` adds to the route W.Cost is pricing (`know`: what that route has already, its tools, the recipes it
	-- has taught), first needed at skill `s`: 0 when the route has it; else its own part, less its maker's fee when a step
	-- taught that maker already, and each of the maker's own tools by the same rule. So each tool and each maker's fee
	-- once in the route, nested or direct, in either order, as the page gives each once (RouteData.ToolNeeds, `given`).
	local function toolCost(key, depth, s, know)
		if Solver.ToolHad(know, key) then return 0, false end
		know[key] = true
		local node = toolNode(key, depth, s)
		local c, guess = node.c, node.guess
		if node.by then
			if know[node.by] then c = c - node.fee end
			know[node.by] = true
		end
		for _, k in ipairs(node.subs or {}) do
			local each, g = toolCost(k, depth + 1, s, know)
			c, guess = c + each, guess or g
		end
		return c, guess
	end
	-- The tools an output counts for: item -> { key... }.
	local counts = {}
	for key, t in pairs(guide.tools or {}) do
		for _, item in ipairs(t.items) do
			counts[item] = counts[item] or {}
			table.insert(counts[item], key)
		end
	end

	-- (own.partsPaid: what a step makes that is no part, leather (RouteData leaves it out of prep): a later step
	-- takes what earlier steps made of it before paying, as the page does (RoutePlan's Dress, `reached`).)
	local plainMade = paid and {} or nil
	if plainMade then
		for _, r in pairs(recipes) do
			if r.makes and not (prep[r.makes] or craftOnly[r.makes]) then plainMade[r.makes] = true end
		end
	end

	-- A recipe as the sums read it: where it gives points (lo to hi), the crafts to each skill, the
	-- plain materials of a craft (raw) and the made or rare ones (uses). (routeMats, routeOut: plainMade's.)
	local rows = {}
	local function rowOf(id)
		local x = rows[id]
		if x ~= nil then return x end
		local r = recipes[id]
		local lo = math.max(skill, r.gate or 0, learned[id] and 0 or r.learn or 0)
		local hi = math.min(cap, r.grey or 0)
		x = false
		if lo < hi then
			local C, L, T, c, n, t, yellow, span, ups = {}, {}, {}, 0, 0, 0, r.yellow, r.grey - r.yellow, r.ups or 1
			local green, boost, w = G.GreenFrom(r), G.boost, own.unsure
			for s = lo, hi do
				C[s], L[s], T[s] = c, n, t
				-- (RouteGuide.Chance, inline: every recipe's every point.)
				local p = (s < yellow or span <= 0) and 1 or (r.grey - s) / span
				local q = (s < yellow or span <= 0) and 1 or s < green and 0.75 or 0.25
				if boost ~= 1 then p, q = math.min(1, p * boost), math.min(1, q * boost) end
				if p > 0 then c, n, t = c + (p < 1 and w or 1) / (p * ups), n + 1 / (p * ups), t + 1 / (q * ups) end
			end
			local bill, uses, steer, guess = newBill(), {}, 0, false
			local plainMats = own.owned and {} or nil
			local routeMats
			for _, pair in ipairs(r.reagents) do
				local item = pair[1]
				if prep[item] or craftOnly[item] or own.rare(item) then
					uses[#uses + 1] = pair
					steer = steer + partCost(item) * pair[2]
				end
				if not (prep[item] or craftOnly[item]) then
					billAdd(bill, own.priceOf(item) * pair[2], own.kindOf(item))
					guess = guess or not own.known(item)
					if plainMats and own.owned[item] then plainMats[#plainMats + 1] = pair end
					if plainMade and plainMade[item] then
						routeMats = routeMats or {}
						routeMats[#routeMats + 1] = pair
					end
				end
			end
			x = { id = id, lo = lo, hi = hi, C = C, L = L, T = T, raw = billSum(bill), uses = uses, r = r, guess = guess }
			-- (Plan From Bags: the owned plain materials, free up to where the recipe turns green.)
			if plainMats and plainMats[1] then x.owns, x.green = plainMats, G.GreenFrom(r) end
			x.routeMats = routeMats
			if plainMade and r.makes and plainMade[r.makes] then x.routeOut, x.routeYield = r.makes, r.yield or 1 end
			x.steer = x.raw + steer
			if r.makes and (prep[r.makes] or craftOnly[r.makes]) then x.out, x.yield = r.makes, r.yield or 1 end
			-- (Every tool it asks for: what one costs hangs on the skill the route first needs it at.)
			for _, key in ipairs(r.tools or {}) do x.tools = x.tools or {} x.tools[#x.tools + 1] = key end
			x.gives = r.makes and counts[r.makes]
			if own.credit then x.steer = own.credit(id, r, x.steer) end
			x.steer = x.steer + craftPrice
		end
		rows[id] = x
		return x
	end
	W.Row = rowOf

	-- The picks as runs: three lists side by side (recipe, from, to), and how many.
	local function runsOf(picks, ids, from, to)
		local n, s = 0, skill
		while s < cap do
			local id, a = picks[s], s
			s = s + 1
			while s < cap and picks[s] == id do s = s + 1 end
			n = n + 1
			ids[n], from[n], to[n] = id, a, s
		end
		return n
	end

	-- What the picks cost in all: money (or loots) and crafts.
	local runId, runFrom, runTo = {}, {}, {}
	local supply, know = {}, {}
	local ownedLeft = own.owned and {} or nil   -- (Plan From Bags: what each sum has left of the owned)
	local bought
	-- PARTS PAID (own.partsPaid), as RoutePlan's MakeMore and Dress have it. A part is made only by the last run before
	-- that makes it: `madeAt`, its place in the log of part uses (logItem, and logLeft: what each use left). The plan
	-- makes or buys an item's later shortages all alike, so the first one settles it (`settled`: "make" or "buy").
	-- `lent`: leftovers the extra crafts took, which `supply` still counts, as MakeMore does.
	local madeAt, settled, lent = {}, {}, {}
	local logItem, logLeft, logged = {}, {}, 0
	local plainLeft, took = {}, {}   -- (plainMade: what the runs so far made and left; what this run took of it)
	-- What the parts left over at log place `from` (nil: none) save recipe `id` on `count` of what it makes: money,
	-- crafts. `take`: they are used, and the other parts inside noted as bought.
	local function leftovers(id, count, from, take, depth)
		local money, crafts = 0, 0
		local m = recipes[id]
		for _, pair in ipairs(m.reagents) do
			local item = pair[1]
			if prep[item] then
				local sub = partOf(item, depth)
				local n, free = count * pair[2] / (m.yield or 1), nil
				for i = from and from + 1 or logged + 1, logged do
					if logItem[i] == item and (not free or logLeft[i] < free) then free = logLeft[i] end
				end
				free = math.min(n, free or 0)
				local each, runs = inner(sub)
				money, crafts = money + each * free, crafts + runs * free
				if take and free > 0 then
					lent[item] = (lent[item] or 0) + free
					for i = from + 1, logged do
						if logItem[i] == item then logLeft[i] = logLeft[i] - free end
					end
				end
				if take and bought and n - free > 1e-9 then
					if runs == 0 then
						bought[item] = true
					elseif depth < PREP_DEPTH then
						leftovers(sub.by, n - free, nil, true, depth + 1)
					end
				end
			end
		end
		return money, crafts
	end
	-- A run's use of part `item` leaves `left`: logged, and what it lacks of the lent ones paid (money, crafts).
	local function useLogged(item, left)
		local owed, money, crafts = lent[item] or 0, 0, 0
		if owed > left then
			local each, runs, _, guess = inner(partOf(item, 0))
			money, crafts = each * (owed - left), runs * (owed - left)
			W.guess = W.guess or guess or false
			if bought and runs == 0 and owed - left > 1e-9 then bought[item] = true end
			lent[item], owed = left, left
		end
		logged = logged + 1
		logItem[logged], logLeft[logged] = item, left - owed
		return money, crafts
	end
	-- (`curve`: which crafts count: "C" as the search weighs them, "L" the chance line, "T" 75% / 25%.)
	-- W.guess after it: a stand-in (UNKNOWN_PRICE, UNAVAILABLE, NONE) is in the sum.
	function W.Cost(picks, curve)
		curve = curve or "C"
		local each = curve == "C" and craftPrice or 0   -- (what making a part's crafts count for)
		W.tries = (W.tries or 0) + 1
		local n = runsOf(picks, runId, runFrom, runTo)
		for k in pairs(supply) do supply[k] = nil end
		for k in pairs(know) do know[k] = nil end
		if paid then
			for k in pairs(madeAt) do madeAt[k] = nil end
			for k in pairs(settled) do settled[k] = nil end
			for k in pairs(lent) do lent[k] = nil end
			for k in pairs(plainLeft) do plainLeft[k] = nil end
			logged = 0
		end
		local total, crafts = 0, 0
		W.guess = false
		local spent = own.creditRun and {} or nil
		if ownedLeft then
			for k in pairs(ownedLeft) do ownedLeft[k] = nil end
			for item, v in pairs(own.owned) do ownedLeft[item] = v end
		end
		for k = 1, n do
			local id = runId[k]
			local x = id and rowOf(id)
			local a, b = runFrom[k], runTo[k]
			if x and a >= x.lo and b <= x.hi then
				local c = x[curve][b] - x[curve][a]
				crafts = crafts + c
				W.guess = W.guess or x.guess
				local pays = x.raw * c
				-- (plainMade: what earlier runs made of it, taken first and not paid.)
				for i = 1, x.routeMats and #x.routeMats or 0 do
					local item = x.routeMats[i][1]
					local left = plainLeft[item] or 0
					if left > 0 then
						local take = math.min(left, x.routeMats[i][2] * c)
						plainLeft[item], took[item] = left - take, take
						pays = pays - take * own.priceOf(item)
					end
				end
				-- (Plan From Bags: owned units free over the run's orange and yellow crafts, then used up
				-- by its green ones too; past what earlier runs made.)
				for i = 1, x.owns and #x.owns or 0 do
					local item, per = x.owns[i][1], x.owns[i][2]
					local left = ownedLeft[item] or 0
					if left > 0 then
						local g = math.min(b, x.green)
						local early = g > a and (x[curve][g] - x[curve][a]) or 0
						local rest = per * c - (took[item] or 0)
						local free = math.min(left, per * early, rest)
						pays = math.max(0, pays - free * own.priceOf(item))
						ownedLeft[item] = math.max(0, left - rest)
					end
				end
				for i = 1, x.routeMats and #x.routeMats or 0 do took[x.routeMats[i][1]] = nil end
				if not know[id] then
					know[id] = true
					total = total + feeOf(id)
				end
				-- (Its tools, each once, with their makers' own tools and fees: also when the recipe was taught before
				-- its step, as a tool's maker. What the route has already is free: toolCost.)
				for i = 1, x.tools and #x.tools or 0 do
					local tc, guess = toolCost(x.tools[i], 0, a, know)
					total = total + tc
					W.guess = W.guess or guess or false
				end
				local start = logged
				for i = 1, #x.uses do
					local item = x.uses[i][1]
					local need = x.uses[i][2] * c
					local have = supply[item] or own.held and own.held[item] or 0
					local take = have < need and have or need
					supply[item], need = have - take, need - take
					if paid and prep[item] then
						local money, runs = useLogged(item, have - take)
						pays, crafts = pays + money, crafts + runs
					end
					if need > 1e-9 then
						if craftOnly[item] or own.rare(item) then
							pays = pays + NONE * need
							W.guess = true
						else
							local u = partOf(item, 0)
							local from, kept = madeAt[item], settled[item]
							local can = u.make and u.at <= a
								and not (paid and u.buy and not u.steer and (not from or kept == "buy"))
							local money, runs = 0, 0   -- (what leftovers save)
							if can and from then money, runs = leftovers(u.by, need, from, false, 1) end
							local make = can and (u.make + each * u.crafts) * need - money - each * runs
								+ (know[u.by] and 0 or feeOf(u.by))
							local buy = u.buy and u.buy * need
							if make and (u.steer or not buy or kept == "make" or make < buy) then
								pays, crafts = pays + u.make * need - money, crafts + u.crafts * need - runs
								if paid then leftovers(u.by, need, from, true, 1) end
								if from then settled[item] = "make" end
								W.guess = W.guess or u.guess or false
								if not know[u.by] then
									know[u.by] = true
									total = total + feeOf(u.by)
								end
							else
								pays = pays + (buy or NONE * need)
								W.guess = W.guess or not buy
								if bought then bought[item] = true end
								if from then settled[item] = "buy" end
							end
						end
					end
				end
				if spent then pays = pays - own.creditRun(spent, x.r, (pays / c), c) end
				total = total + pays
				for i = 1, x.gives and #x.gives or 0 do know[x.gives[i]] = true end
				if x.out then supply[x.out] = (supply[x.out] or own.held and own.held[x.out] or 0) + c * x.yield end
				if paid and x.out and prep[x.out] then madeAt[x.out] = start end
				if x.routeOut then plainLeft[x.routeOut] = (plainLeft[x.routeOut] or 0) + c * x.routeYield end
			elseif id then
				total = total + NONE * (b - a)
				W.guess = true
			end
		end
		return total, crafts
	end
	function W.Sum(picks)
		local total, crafts = W.Cost(picks)
		return total + crafts * craftPrice
	end
	-- Without the craft price: by the chance line, and by the 75% / 25% rule.
	function W.Both(picks) return (W.Cost(picks, "L")), (W.Cost(picks, "T")) end
	-- The made parts the picks are short of and that cost less to buy than to make: a set of items. (own.partsPaid:
	-- those the plan buys. Not one a later step has made: RoutePlan reads the set by item, and would buy that too.)
	function W.Bought(picks)
		bought = {}
		W.Cost(picks, "L")
		local out = bought
		bought = nil
		for item, how in pairs(settled) do
			if how == "make" then out[item] = nil end
		end
		return out
	end

	-- Makes `picks` cheaper until no change helps, or Solver.WHOLE_PASSES are over. `frozen(s)`: points that
	-- stay (a locked step, the held one, a gap filler's). `most`, `mostT`: never over this much (W.Both).
	function W.Improve(picks, ids, frozen, most, mostT, pause)
		local sum = W.Sum(picks)
		local nowL, nowT = W.Both(picks)
		local trial, curSum = {}, {}
		for s = skill, cap - 1 do trial[s] = picks[s] end
		local free = {}
		for s = skill, cap - 1 do free[s] = not frozen(s) end
		local list = {}
		for _, id in ipairs(ids) do
			if rowOf(id) and rowOf(id).raw < NONE then list[#list + 1] = id end
		end
		local count, nRuns = {}, 0
		local rId, rFrom, rTo = {}, {}, {}
		local work = 0
		local function rest(n)
			work = work + n
			if work >= Solver.WHOLE_SLICE then
				work = 0
				if pause then pause() end
			end
		end
		-- The steer cost to each skill of the route now, and its runs.
		local function look()
			nRuns = runsOf(picks, rId, rFrom, rTo)
			for k in pairs(count) do count[k] = nil end
			local total = 0
			for k = 1, nRuns do
				local id = rId[k]
				local x = id and rowOf(id)
				if id then count[id] = (count[id] or 0) + rTo[k] - rFrom[k] end
				for s = rFrom[k], rTo[k] - 1 do
					curSum[s] = total
					if x and s >= x.lo and s < x.hi then total = total + x.steer * (x.C[s + 1] - x.C[s]) else total = total + NONE end
				end
			end
			curSum[cap] = total
		end
		-- `trial` holds a change of points a to b - 1: kept when the whole route is cheaper for it.
		local function take(a, b)
			rest(12)
			local s2 = W.Sum(trial)
			if s2 < sum - 0.5 * own.unit then
				rest(24)
				local l, t = W.Both(trial)
				if (l <= most or l < nowL) and (t <= mostT or t < nowT) then
					sum, nowL, nowT = s2, l, t
					for s = a, b - 1 do picks[s] = trial[s] end
					look()
					return true
				end
			end
			for s = a, b - 1 do trial[s] = picks[s] end
			return false
		end
		local function put(id, a, b)
			local changed = false
			for s = a, b - 1 do
				if picks[s] ~= id then
					if not free[s] then
						for t = a, s do trial[t] = picks[t] end
						return false
					end
					trial[s], changed = id, true
				end
			end
			return changed and take(a, b)
		end
		-- Recipe `id` over a stretch: the stretches worth trying by the steer costs (the best one by
		-- points, and each made of whole runs), the most promising first.
		local function stretch(id)
			local x = rowOf(id)
			local fee = not count[id] and feeOf(id) or 0
			local C, u = x.C, x.steer
			-- (What it makes is worth its price while the route is short of it: the sums decide.)
			local worth = x.out and not craftOnly[x.out] and partCost(x.out) * x.yield or 0
			local tied = x.out or #x.uses > 0
			local bestA, bestB, bestD
			local tries = {}
			for round = 1, worth > 0 and worth < NONE and 2 or 1 do
				local each = round == 2 and math.max(0, u - worth) or u
				-- (The best stretch by points: the largest sum of what each point saves.)
				local start, gain = nil, 0
				bestD = 0
				for s = x.lo, x.hi - 1 do
					if not free[s] and picks[s] ~= id then
						start, gain = nil, 0
					else
						if not start then start, gain = s, 0 end
						gain = gain + curSum[s + 1] - curSum[s] - each * (C[s + 1] - C[s])
						if gain <= 0 then
							start, gain = nil, 0
						elseif gain > bestD then
							bestA, bestB, bestD = start, s + 1, gain
						end
					end
				end
				if bestD > 0 and (bestD > fee or tied) then tries[#tries + 1] = { bestA, bestB, fee - bestD } end
			end
			-- (Whole runs: the recipe left out saves its fee.)
			for i = 1, nRuns do
				if rTo[i] > x.lo and rFrom[i] < x.hi then
					local saved = 0
					for j = i, math.min(nRuns, i + 1) do
						local a, b = math.max(rFrom[i], x.lo), math.min(rTo[j], x.hi)
						if b <= a or not rId[j] then break end
						local y = rId[j]
						if y ~= id and rTo[j] - rFrom[j] == count[y] and rFrom[j] >= a and rTo[j] <= b then saved = saved + feeOf(y) end
						local d = u * (C[b] - C[a]) - (curSum[b] - curSum[a]) + fee - saved
						if d < 0 and not (i == j and y == id) then tries[#tries + 1] = { a, b, d } end
					end
				end
			end
			rest(6)
			table.sort(tries, function(p, q)
				if p[3] ~= q[3] then return p[3] < q[3] end
				return p[1] < q[1] or p[1] == q[1] and p[2] < q[2]
			end)
			for i = 1, math.min(#tries, 8) do
				if put(id, tries[i][1], tries[i][2]) then return true end
			end
			return false
		end
		-- Recipe `id` left out, and the makers only it uses: each of their points to the cheapest there of
		-- the route's others and the recipes already known (or, `any`, of every recipe).
		local gone = {}
		local function drop(id, any)
			for k in pairs(gone) do gone[k] = nil end
			gone[id] = true
			for _, pair in ipairs(rowOf(id).uses) do
				local only
				for y in pairs(count) do
					local x = rowOf(y)
					if x and x.out == pair[1] then only = only or y end
				end
				for y in pairs(only and count or {}) do
					if y ~= id then
						for _, other in ipairs(rowOf(y) and rowOf(y).uses or {}) do
							if other[1] == pair[1] then only = nil end
						end
					end
				end
				if only then gone[only] = true end
			end
			local a, b
			for s = skill, cap - 1 do
				if gone[picks[s]] then
					local best, bestC
					for i = 1, free[s] and #list or 0 do
						local y = list[i]
						local x = not gone[y] and (any or count[y] or learned[y]) and rowOf(y)
						if x and s >= x.lo and s < x.hi then
							local c = x.steer * (x.C[s + 1] - x.C[s])
							if not bestC or c < bestC then best, bestC = y, c end
						end
					end
					if not best then
						for t = a or s, s do trial[t] = picks[t] end
						return false
					end
					a, b = a or s, s + 1
					trial[s] = best
				end
			end
			rest(6)
			return a and take(a, b)
		end
		-- The border between two steps a few points either way, when one makes or uses a made part.
		local function shift(k)
			local l, r = rId[k], rId[k + 1]
			local x, y = l and rowOf(l), r and rowOf(r)
			if not (x and y) or not (x.out or y.out or #x.uses > 0 or #y.uses > 0) then return false end
			local at, a, b = rTo[k], rFrom[k], rTo[k + 1]
			for step = 1, 3, 2 do
				if at + step < b and at + step <= x.hi and put(l, at, at + step) then return true end
				if at - step > a and at - step >= y.lo and put(r, at - step, at) then return true end
			end
			return false
		end
		look()
		for _ = 1, Solver.WHOLE_PASSES do
			local better = false
			for i = 1, #list do
				for _ = 1, 3 do
					if not stretch(list[i]) then break end
					better = true
				end
			end
			for i = 1, #list do
				if count[list[i]] and drop(list[i]) then better = true end
				if count[list[i]] and drop(list[i], true) then better = true end
			end
			local k = 1
			while k < nRuns do
				if shift(k) then better = true end
				k = k + 1
			end
			if not better then break end
		end
		return sum
	end

	return W
end

-- Steps from `skill` to the guide's end: { spell, from, to, crafts, cost }.
-- `learned` is a set of known recipe ids; known recipes are usable whatever their
-- learn level, others from their learn level on. `allow(id, recipe)`, when given,
-- drops recipes the player can't use (Sourcing.Filter). Every point goes to the
-- recipe that costs least per expected skill-up at `priceFn`'s prices. THE RULE (the
-- default): what the player owns only lowers the shopping list, never the pick, so
-- crafting or buying materials doesn't reshuffle the guide (the route page's Craft From
-- Bags block, RoutePlan's BagCrafts, names what the bags can make for points instead).
-- THE EXCEPTION, `opts.owned` (item -> count owned, the Plan From Bags setting, routeOwned,
-- off by default, owner decision 2026-12-16: "May Change Routes Erratically - BETA"): the
-- owned units of a plain material cost 0 (already paid for: a sunk cost, so an owned
-- material with no price at all is used too), only while the recipe is orange or yellow
-- at that point (a green craft is never picked for free materials), drawn down by every
-- pick in skill order, in the point-by-point pass and the whole-route sums alike.
-- `prefer`, when given, is the last plan as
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
-- `opts.cuts` (a set of skills): the borders of the locked steps, where the passes that size and merge runs start a
-- new run. The steps never do: the same recipe going on past one is one step (stepsOf).
-- `opts.craftPrice` and `opts.unit` (the whole-route check): what one craft counts for, and the smallest
-- difference that matters, in the prices' unit. `opts.creditRun`: `opts.credit` over a whole run.
-- `opts.offers`: OFFERS, below.
-- `opts.partsBought`: the plan buys a part no earlier step makes, so no step counts points from making one
-- first (madeFirst). The counts only: what the search charges for such a part stays.
-- `opts.canMake`: madeFirst's. The counts only, too.
-- `opts.partsPaid`: such a part costs the route its price (RoutePlan's Buy mode lists it to buy), whatever making it
-- would; one with no price costs its materials, as without it. One an earlier step makes is made or bought, whichever
-- costs less.
-- The steps carry `bought` (the made parts the route buys), `total(list)` (what a list of
-- steps costs in all, fees once, its bought parts, and whether a stand-in for a material with no price is in
-- that cost) and `offer` (OFFERS).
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
	-- Whether `item` has a price: priceOf answers a stand-in without one.
	local function known(item) return priceFn(item, guide.items and guide.items[item]) ~= nil end

	-- Limited supplies on hand: crafted gear, prep and rare materials the player holds,
	-- plus what earlier picks make, minus what later picks use.
	local made, stock = {}, {}
	for item, n in pairs(held or {}) do
		if craftOnly[item] or prep[item] or rare(item) then made[item] = n end
		if prep[item] then stock[item] = n end
	end
	-- Plain materials owned (`opts.owned`, Plan From Bags only): free while orange or yellow, drawn
	-- down by each pick (THE EXCEPTION, above).
	local ownedLeft = opts and opts.owned and {} or nil
	if ownedLeft then
		for item, n in pairs(opts.owned) do
			if not (craftOnly[item] or prep[item]) and n > 0 then ownedLeft[item] = n end
		end
	end
	local ownedStart
	if ownedLeft then
		ownedStart = {}
		for item, n in pairs(ownedLeft) do ownedStart[item] = n end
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
		local free = ownedLeft and not isGreen(r, s)
		for _, pair in ipairs(r.reagents) do
			local item, use = pair[1], pair[2] / p
			if craftOnly[item] then
				if (made[item] or 0) + 1e-9 < use then return nil end
			elseif prep[item] and select(2, priceFn(item, guide.items and guide.items[item])) ~= "bought" then
				-- (A part the player answered Buy Instead for ("bought": RoutePlan's GatherPrice) is priced
				-- as a plain material below, never made.)
				local short = use - (s < reserveEnd and 0 or (stock[item] or 0))
				if short > 0 and not prepCost(item, s, short, bill) then return nil end
			else
				if rareSet[item] and (made[item] or 0) + 1e-9 < use then return nil end
				local pay = use
				if free and ownedLeft[item] then pay = math.max(0, use - ownedLeft[item]) end
				billAdd(bill, pay * (prices[item] or priceOf(item)), kindOf(item))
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
	local ownedPins   -- (Plan From Bags: skill -> the recipe the owned materials won there)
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
						local known = learned[id] == true   -- luacheck: ignore 421/known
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
		local known = anchorCost and best and learned[best] and not learned[anchor]   -- luacheck: ignore 421/known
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
				if ownedLeft and ownedLeft[item] then
					-- (Plan From Bags: a point made from owned units while orange or yellow is pinned below.)
					if ownedLeft[item] > 0 and not fixed[s] and not isGreen(r, s) then
						ownedPins = ownedPins or {}
						ownedPins[s] = best
					end
					ownedLeft[item] = math.max(0, ownedLeft[item] - use)
				end
			end
			if r.makes and (craftOnly[r.makes] or prep[r.makes]) then
				made[r.makes] = (made[r.makes] or 0) + (r.yield or 1) / bestP
			end
		end
		picks[s] = best or false
		prev = best
	end
	-- Plan From Bags: the points the owned materials won stay as picked, as a locked step's do
	-- (`fixed`): the later passes steer by prices that don't know what is owned. A copy: the caller's
	-- opts.fixed is the plain plan's too.
	local settleOpts = opts
	if ownedPins then
		local all = {}
		for at, id in pairs(fixed) do all[at] = id end
		for at, id in pairs(ownedPins) do all[at] = id end
		fixed = all
		settleOpts = setmetatable({ fixed = fixed }, { __index = opts })
	end

	-- Every recipe the point-by-point pass picked, before later passes move points.
	local picked = {}
	for s = skill, cap - 1 do
		if picks[s] then picked[picks[s]] = true end
	end

	if pause then pause() end
	if Solver.SETTLE ~= false then settle(guide, skill, cap, picks, learned, makerUsable, held, settleOpts, holdId, holdEnd) end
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
	-- One return merged (true), or none worth it (false). `sumOf(list, from)`: what a stretch's order costs.
	local function mergeOne(sumOf)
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
						local was = sumOf(old, s0)
						-- The held current step stays first.
						local holding = s0 == skill and holdEnd > skill
						local f = holding and math.huge or sumOf(front, s0)
						local k = sumOf(back, s0)
						local x = sumOf(all, s0)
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
		if not mergeOne(spanCost) then break end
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
	-- With `sumOf` (the whole-route check's) only where that costs at most ABA_SLACK more on its points.
	local function shortRuns(sumOf)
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
				if into and sumOf then
					local now, with = {}, {}
					for n = 1, e - s1 do now[n], with[n] = id, into end
					local worse = sumOf(with, s1) - sumOf(now, s1)
					if worse > spanCost(now, s1) * (Solver.ABA_SLACK - 1) then into = nil end
				end
				if into then
					for k = s1, e - 1 do picks[k] = into end
				end
			end
			s1 = e
		end
	end
	shortRuns()

	-- TRAINER TRIPS (2026-12-14, owner: Alliance Leatherworking went to Drakk Stonehand at 219 for
	-- Nightscape Pants and Artisan, then back at 225 for Rugged Armor Kit, though Nightscape Pants gives
	-- points to 245). A run whose recipe is an unlearned trainer one sends the player to a trainer at
	-- its start. That run is carried instead by the run before it or the run after it, whichever costs
	-- less, when the whole route then costs at most Solver.TRIP_SLACK more on the run's points (owner,
	-- 2026-12-14: 50%; Rugged Armor Kit's was 27%). Money is what counts, by both chance rules (Whole's
	-- W.Both: the fee left out counts, and so do the made parts a run uses), against what the run's
	-- points cost now (the steer cost, as RETURNS measures it). It runs after the never-dearer check,
	-- as the owner's own allowance. Never moved: the held current step, a locked point, a maker whose
	-- crafts other runs use (the run or its carrier), a recipe with another run (its visit stays), a
	-- carrier that can't give every point (not open, gray), and the only visit a trainer rank can ride
	-- (opts.maxSkill, opts.level: RouteGuide.RankVisit's window, rank skill up to below its cap): the
	-- player goes to the trainer there anyway.
	local function newTrainer(id)
		local r = id and guide.recipes[id]
		return r and r.src == "trainer" and not learned[id]
	end
	-- (True when another run of the route uses what `id` makes: its crafts are sized to that use.)
	local uses = {}
	local function feeds(id)
		local r = guide.recipes[id]
		return r.makes ~= nil and uses[r.makes] ~= nil and uses[r.makes] ~= id
	end
	local function canCarry(id, from, to)
		local r = id and guide.recipes[id]
		if not (r and usable[id] and allowed[id]) or feeds(id) then return false end
		for k = from, to - 1 do
			if not open(r, learned[id], k) or G.Chance(r, k) <= 0 then return false end
		end
		return true
	end
	-- (True when the run starting at `at` is the only trainer visit a rank the route needs can ride.)
	local maxSkill, level = opts and opts.maxSkill, opts and opts.level
	local function ranksRide(runs, at)
		if not maxSkill then return false end
		for _, rank in ipairs(guide.ranks or {}) do
			local short = G.LevelLocked(rank, maxSkill, level)
			if rank.kind == "trainer" and maxSkill <= rank.cap and cap > rank.cap and not short
				and at >= rank.skill and at < rank.cap then
				local others = false
				for _, run in ipairs(runs) do
					if run.s ~= at and newTrainer(run.id) and run.s >= rank.skill and run.s < rank.cap then others = true end
				end
				if not others then return true end
			end
		end
		return false
	end
	local function dropTrip(both)
		local runs = runsOf()
		local seen = {}
		for k in pairs(uses) do uses[k] = nil end
		for _, run in ipairs(runs) do
			if run.id then
				seen[run.id] = (seen[run.id] or 0) + 1
				for _, pair in ipairs(guide.recipes[run.id].reagents or {}) do uses[pair[1]] = uses[pair[1]] and true or run.id end
			end
		end
		for i, run in ipairs(runs) do
			local id = run.id
			if newTrainer(id) and seen[id] == 1 and not feeds(id) and not (run.s == skill and holdEnd > skill)
				and not ranksRide(runs, run.s) then
				local pinned = false
				for s = run.s, run.e - 1 do
					if fixed[s] then pinned = true break end
				end
				if not pinned then
					local now = {}
					for n = 1, run.e - run.s do now[n] = id end
					local l, t = both(now, run.s)
					local room = spanCost(now, run.s) * (Solver.TRIP_SLACK - 1)
					local best, into = math.huge, nil
					for _, k in ipairs({ i - 1, i + 1 }) do
						local other = runs[k] and runs[k].id
						if other and other ~= id and canCarry(other, run.s, run.e) then
							local with = {}
							for n = 1, #now do with[n] = other end
							local l2, t2 = both(with, run.s)
							if l2 - l <= room and t2 - t <= room and l2 < best then best, into = l2, other end
						end
					end
					if into and room < math.huge then
						for s = run.s, run.e - 1 do picks[s] = into end
						return true
					end
				end
			end
		end
		return false
	end

	-- The whole route checked (Whole, above); then the returns the changes left, on the same sums.
	local bought, total, offer
	do
		local unit = opts and opts.unit or 1
		local function Sums(paid) return Whole(guide, skill, cap, { learned = learned, held = held, fees = opts and opts.fees, price = priceFn,
			priceOf = priceOf, known = known, kindOf = kindOf, rare = rare, makes = makerUsable, credit = credit,
			creditRun = credit and opts.creditRun or nil, craftPrice = opts and opts.craftPrice or Solver.CRAFT_PRICE,
			unsure = Solver.UNSURE, unit = unit, offers = opts and opts.offers, owned = ownedStart,
			partsPaid = paid }) end
		local whole = Sums()
		local filler = {}
		for s = skill, cap - 1 do filler[s] = not (picks[s] and allowed[picks[s]]) end
		local function frozen(s) return fixed[s] ~= nil or filler[s] or (holdEnd > skill and s < holdEnd) end
		local most, mostT
		local function Search()
			most, mostT = whole.Both(picks)
			local was = {}
			for s = skill, cap - 1 do was[s] = picks[s] end
			whole.Improve(picks, ids, frozen, most, mostT, pause)
			local trial = {}
			local function sumOf(list, from)
				for s = skill, cap - 1 do trial[s] = picks[s] end
				for i, id in ipairs(list) do trial[from + i - 1] = id end
				return whole.Sum(trial)
			end
			for _ = 1, Solver.ABA_PASSES do
				if not mergeOne(sumOf) then break end
			end
			shortRuns(sumOf)
			-- (A merge may cost up to its slack: never so much that the point-by-point route was cheaper.)
			local l, t = whole.Both(picks)
			if l > most or t > mostT then
				for s = skill, cap - 1 do picks[s] = was[s] end
			end
			-- (After that check: a trip left out may cost up to its own slack, which the owner chose.)
			local function bothOf(list, from)
				for s = skill, cap - 1 do trial[s] = picks[s] end
				for i, id in ipairs(list) do trial[from + i - 1] = id end
				return whole.Both(trial)
			end
			for _ = 1, Solver.TRIPS and Solver.ABA_PASSES or 0 do
				if pause then pause() end
				if not dropTrip(bothOf) then break end
			end
		end
		local first = {}
		for s = skill, cap - 1 do first[s] = picks[s] end
		if Solver.WHOLE then Search() end
		-- (opts.partsPaid: the route found can have a part costed at its making that the plan buys, dearer. Only then it
		-- is searched again by what is paid, from that route and from the first picks: the cheapest of the three is it.)
		if opts and opts.partsPaid then
			local said = whole.Both(picks)
			whole = Sums(true)
			local paid = whole.Both(picks)
			if Solver.WHOLE and paid > said + 0.5 * unit then
				local best = {}
				for s = skill, cap - 1 do best[s] = picks[s] end
				for _, from in ipairs({ best, first }) do
					for s = skill, cap - 1 do picks[s] = from[s] end
					Search()
					local sum = whole.Both(picks)
					if sum < paid - 0.5 * unit then
						paid = sum
						for s = skill, cap - 1 do best[s] = picks[s] end
					end
				end
				for s = skill, cap - 1 do picks[s] = best[s] end
			end
		end
		bought = whole.Bought(picks)
		if pause then pause() end

		-- What `list` (steps: { spell, from, to }) costs in all, fees and patterns once; its bought
		-- parts; whether a stand-in is in that cost.
		function total(list)
			local map = {}
			for s = skill, cap - 1 do map[s] = false end
			for _, st in ipairs(list) do
				for s = math.max(st.from, skill), math.min(st.to, cap) - 1 do map[s] = st.spell or false end
			end
			local sum, buys = (whole.Both(map)), whole.Bought(map)
			return sum, buys, whole.guess
		end

		-- OFFERS (`opts.offers`, recipe id -> what its pattern costs on the Auction House): the same
		-- check with those patterns let in. Never in the route: offer = { spells, price (copper, all
		-- of them), steps, bought }, for the caller to price and say.
		if Solver.WHOLE and opts and opts.offers and next(opts.offers) then
			local more, with = {}, {}
			for _, id in ipairs(ids) do more[#more + 1] = id end
			for id in pairs(opts.offers) do
				if not allowed[id] and guide.recipes[id] then more[#more + 1] = id end
			end
			table.sort(more)
			for s = skill, cap - 1 do with[s] = picks[s] end
			whole.Improve(with, more, frozen, most, mostT, pause)
			local used, spells, price = {}, {}, 0
			for s = skill, cap - 1 do
				local id = with[s]
				if id and opts.offers[id] and not used[id] then
					used[id] = true
					spells[#spells + 1] = id
					price = price + opts.offers[id]
				end
			end
			if spells[1] then offer = { spells = spells, price = price, picks = with, bought = whole.Bought(with) } end
		end
	end

	-- The steps of `list` (skill -> recipe): one for each stretch of one recipe, counted once over all of it, whether
	-- or not a part of it is locked (`fixed`, `cuts`). (Owner, 2026-12-21: held materials locked 161-162 and the same
	-- item stood again as 162-163.) Only a rank's cap cuts a step: RouteGuide.SplitAtCaps, after this.
	local function stepsOf(list, buys)
		local steps, s = {}, skill
		while s < cap do
			local spell, from = list[s], s
			while s < cap and list[s] == spell do s = s + 1 end
			if spell then
				local crafts = G.Crafts(guide.recipes[spell], from, s)
				steps[#steps + 1] = { spell = spell, from = from, to = s, crafts = crafts, cost = (cost[spell] or 0) * crafts,
									  since = from == skill and spell == holdId and holdEnd > skill and since or nil }
			else
				steps[#steps + 1] = { spell = nil, from = from, to = s, crafts = 0, cost = 0 }
			end
		end
		if Solver.SETTLE ~= false and not (opts and opts.partsBought) then madeFirst(guide, steps, held, buys, opts and opts.canMake) end
		return steps
	end
	local steps = stepsOf(picks, bought)
	if offer then offer.steps, offer.picks = stepsOf(offer.picks, offer.bought), nil end
	-- Guide.SplitAtCaps reads it to place the trainer visits.
	steps.learned, steps.bought, steps.total, steps.offer = learned, bought, total, offer
	return steps, cost, picked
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
		local plainOpts = {}
		for k, v in pairs(opts) do plainOpts[k] = v end
		plainOpts.fixed, plainOpts.offers = untouched(opts.fixed), nil
		steps.plain = solve(guide, skill, learned, plain.price, plain.allow, untouched(prefer), held, plainOpts, nil)
	end
	return steps, cost
end
