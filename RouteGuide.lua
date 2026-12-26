-- The route's skill-up and trainer logic: the chance one craft gives a point at a skill (per point,
-- never the live color: Calc.RouteThresholds corrects the thresholds once, RouteData puts them on the
-- recipe), how many crafts a range takes, the trainer visits a route needs, rank caps and level gates,
-- and cutting a step at a cap. Pure logic over RouteData's guide shape: no frames, no events, so the
-- tests run it headless.
-- Ported from Professionally Lost's Engine/Guide.lua by PinnoWasHere (used with its author's
-- permission), changed to Recipes' data: ranks come from Ranks.lua (Ranks.ForRoute), and every word a
-- page shows is the page's (RoutePage.lua): this file hands out facts only.
local _, ns = ...
if not ns.ok then return end

local Guide = {}
ns.RouteGuide = Guide

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local HUGE = math.huge

-- Skill-up chance multiplier: 1 + Overtime's bonus (Calc.Talents), set by RoutePlan before a solve.
Guide.boost = 1

-- PM (director decision 3, DDS-04's contract, 2026-12-20): a limited pattern's "Or Craft" recipes (st.ors) are a stand-by
-- the player learns only if the pattern can't be had; the plan never schedules them and the ranking never charges them.
-- true: TrainStops still teaches them at their visit, but their fee is optional (stop.optional, stop.optionalFee), never
-- in stop.fee nor VisitFees' per-trainer fees, so never in Total Training Cost or a saving. false: r-1's rule (their fee
-- in the visit's). The one switch for PM, read in VisitFees and TrainStops' second pass.
Guide.ORS_OPTIONAL = true

-- How deep a made material's own made materials count (Unstable Trigger's Solid Blasting Powder).
Guide.PREP_DEPTH = 3

-- The skill where a recipe turns green: the data's green threshold, else halfway.
function Guide.GreenFrom(r)
	return r.green or floor((r.yellow + r.grey) / 2)
end

-- Chance that one craft at skill `s` gives a point: Calc.ChanceFor's formula (the recipe page's and
-- Calc.ChanceAt's), on the thresholds RouteData took from Calc.RouteThresholds, with Overtime.
function Guide.Chance(r, s)
	return ns.Calc.ChanceFor(r.yellow, r.grey, s, Guide.boost)
end

-- Expected crafts from skill `from` to `to`, with fractions (math.huge when a point can't be had).
function Guide.CraftsRaw(r, from, to)
	local total = 0
	for s = from, to - 1 do
		local p = Guide.Chance(r, s) * (r.ups or 1)
		if p <= 0 then return HUGE end
		total = total + 1 / p
	end
	return total
end

-- Expected crafts from `from` to `to`, rounded up once for the whole range.
function Guide.Crafts(r, from, to)
	local raw = Guide.CraftsRaw(r, from, to)
	if raw == HUGE then return HUGE end
	return ceil(raw - 1e-9)
end

-- True when every craft from `from` to `to` gives a point: orange, or lifted to 100% by Overtime.
function Guide.Sure(r, from, to)
	return from < to and (to <= r.yellow or Guide.Chance(r, to - 1) >= 1)
end

-- The skill `crafts` crafts of `r` take the player to from `from`, point by point with fractions.
-- It stops at gray.
function Guide.Play(r, from, crafts)
	local x, left = from, crafts
	while left > 1e-9 do
		local s = floor(x)
		local p = Guide.Chance(r, s) * (r.ups or 1)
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

-- ---------------------------------------------------------------------------------------------
-- Trainer visits
-- ---------------------------------------------------------------------------------------------

-- What trainer `npc` charges for `r`: its own fee where the data gives one, else the lowest.
function Guide.Fee(r, npc)
	return r.fees and npc and r.fees[npc] or r.fee or 0
end

-- Where visit `stop` sends the player: its first recipe, with `npcs` cut to the trainers who teach
-- every recipe of the visit (an apprentice trainer teaches the early recipes only).
function Guide.VisitTarget(stop)
	if stop.target then return stop.target end
	local first = stop.recipes[1]
	local teaches, listed = {}, 0
	for _, r in ipairs(stop.recipes) do
		if r.npcs and #r.npcs > 0 then listed = listed + 1 end
		for _, npc in ipairs(r.npcs or {}) do teaches[npc] = (teaches[npc] or 0) + 1 end
	end
	local all = {}
	for _, npc in ipairs(first.npcs or {}) do
		if teaches[npc] == listed then all[#all + 1] = npc end
	end
	local target = first
	if #all > 0 and #all < #(first.npcs or {}) then
		target = setmetatable({ npcs = all }, { __index = first })
	end
	stop.target = target
	return target
end

-- True when a trainer teaches every recipe of visit `stop` and `r` too. A recipe with no trainer
-- list goes with any visit.
local function SharesTrainer(stop, r)
	if not (r.npcs and #r.npcs > 0) then return true end
	local teaches, listed = {}, 0
	for _, other in ipairs(stop.recipes) do
		if other.npcs and #other.npcs > 0 then
			listed = listed + 1
			for _, npc in ipairs(other.npcs) do teaches[npc] = (teaches[npc] or 0) + 1 end
		end
	end
	if listed == 0 then return true end
	for _, npc in ipairs(r.npcs) do
		if teaches[npc] == listed then return true end
	end
	return false
end

-- What each trainer of the player's side charges for `stop`, cheapest first, where they differ.
local function VisitFees(guide, stop)
	local varies = false
	for _, r in ipairs(stop.recipes) do
		if r.fees then varies = true end
	end
	if not varies then return {} end
	local out = {}
	for _, npc in ipairs(Guide.VisitTarget(stop).npcs or {}) do
		local who = guide.npcs and guide.npcs[npc]
		if not who or who.side == "N" or who.side == guide.side then
			local fee = 0
			for i, r in ipairs(stop.recipes) do
				-- (PM: an "or" recipe's fee is optional, never in what the visit charges.)
				if not (Guide.ORS_OPTIONAL and stop.optional and stop.optional[stop.spells[i]]) then fee = fee + Guide.Fee(r, npc) end
			end
			out[#out + 1] = { npc = npc, fee = fee }
		end
	end
	table.sort(out, function(a, b) return a.fee < b.fee or a.fee == b.fee and a.npc < b.npc end)
	return out
end

-- One word for where an unlearned recipe comes from: "trainer", "quest" or "pattern".
function Guide.SourceWord(r)
	if r.src == "trainer" or r.src == "specialization" or r.src == "auto" then return "trainer" end
	if r.src == "quest" then return "quest" end
	return "pattern"
end

-- The trainer visits a route needs: one per skill where a step first uses an unlearned trainer
-- recipe (never below `skill`). In skill order: { skill, recipes = { r... }, spells, fee, fees,
-- before (index into `steps`), pattern }. A maker of a step's material (guide.prep) the bags
-- (`held`, item -> count) don't cover is taught before the first step that needs it: a trainer one
-- rides the last visit from its learn skill, a pattern one gets a stop of its own (`pattern`). A made
-- material the route buys (guide.bought: RouteSolver's steps.bought) needs no maker.
function Guide.TrainStops(guide, steps, learned, skill, held)
	local bySkill, order, trained = {}, {}, {}
	local prep = guide.prep or {}

	local function NewStop(at, pattern)
		bySkill[at] = bySkill[at] or {}
		local stop = { skill = at, recipes = {}, spells = {}, fee = 0, seen = {}, pattern = pattern }
		local n = #bySkill[at] + 1
		stop.nth = n > 1 and n or nil
		bySkill[at][n] = stop
		order[#order + 1] = stop
		return stop
	end

	local function Teach(stop, id, r, i)
		trained[id] = true
		if not stop.seen[id] then
			stop.seen[id] = true
			stop.recipes[#stop.recipes + 1] = r
			stop.spells[#stop.spells + 1] = id
			if not stop.pattern then stop.fee = stop.fee + (r.fee or 0) end
		end
		if i then stop.need = min(stop.need or i, i) end
	end

	local function TeachMaker(i, st, id, r)
		if learned[id] or trained[id] then return end
		if r.src == "auto" or r.src == "specialization" then return end
		local start = max(skill, st.from or skill)
		local at = max(start, r.learn or 1)
		if Guide.SourceWord(r) ~= "trainer" then return Teach(NewStop(at, true), id, r, i) end
		local ride
		for _, stop in ipairs(order) do
			if not stop.pattern and stop.skill >= max(skill, r.learn or 1) and stop.skill <= start
				and SharesTrainer(stop, r) and (not ride or stop.skill >= ride.skill) then
				ride = stop
			end
		end
		if not ride then
			for _, s in ipairs(bySkill[at] or {}) do
				if not s.pattern and SharesTrainer(s, r) then ride = s break end
			end
		end
		Teach(ride or NewStop(at), id, r, i)
	end

	local left = {}
	for item, n in pairs(held or {}) do
		if prep[item] then left[item] = n end
	end
	local function NeedMade(i, st, item, count, depth)
		local id = not (guide.bought and guide.bought[item]) and prep[item]
		local r = id and guide.recipes[id]
		if not r or count <= 0 then return end
		local take = min(left[item] or 0, count)
		left[item] = (left[item] or 0) - take
		count = count - take
		if count <= 1e-9 then return end
		TeachMaker(i, st, id, r)
		if depth >= Guide.PREP_DEPTH then return end
		local runs = ceil(count / (r.yield or 1))
		for _, pair in ipairs(r.reagents or {}) do NeedMade(i, st, pair[1], pair[2] * runs, depth + 1) end
	end

	for i, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r and r.src == "trainer" and not learned[st.spell] and not trained[st.spell] then
			local at = max(skill, st.from or skill, r.learn or 1)
			local stop
			for _, s in ipairs(bySkill[at] or {}) do
				if not s.pattern and SharesTrainer(s, r) then stop = s break end
			end
			Teach(stop or NewStop(at), st.spell, r)
		end
		if r then
			for _, pair in ipairs(r.reagents or {}) do
				local crafts = st.crafts or 0
				if crafts < HUGE then NeedMade(i, st, pair[1], pair[2] * crafts, 1) end
			end
		end
	end
	table.sort(order, function(a, b) return a.skill < b.skill or a.skill == b.skill and (a.nth or 1) < (b.nth or 1) end)
	-- A step's "or" rows join the last visit from their learn skill up to the step's start whose
	-- trainer teaches them too; with none, a visit of their own at that skill.
	-- (PM, Guide.ORS_OPTIONAL: their fee optional, stop.optional[spell] = fee and stop.optionalFee, never in stop.fee. A
	-- recipe the plan needs anyway was taught above (`trained`): mandatory wins. The visit and its spells as before.)
	for _, st in ipairs(steps) do
		for _, spell in ipairs(st.ors or {}) do
			local r = guide.recipes[spell]
			if r and r.src == "trainer" and not learned[spell] and not trained[spell] then
				local visit, shared
				for _, stop in ipairs(order) do
					if not stop.pattern and stop.skill >= max(skill, r.learn or 1) and stop.skill <= (st.from or skill) then
						visit = stop
						if SharesTrainer(stop, r) then shared = stop end
					end
				end
				if visit and not shared then
					local same = bySkill[visit.skill]
					shared = { skill = visit.skill, recipes = {}, spells = {}, fee = 0, nth = #same + 1 }
					same[#same + 1] = shared
					local at = #order + 1
					for k, stop in ipairs(order) do
						if stop == same[#same - 1] then at = k + 1 end
					end
					table.insert(order, at, shared)
				end
				if shared then
					trained[spell] = true
					shared.recipes[#shared.recipes + 1] = r
					shared.spells[#shared.spells + 1] = spell
					if Guide.ORS_OPTIONAL then
						shared.optional = shared.optional or {}
						shared.optional[spell] = r.fee or 0
						shared.optionalFee = (shared.optionalFee or 0) + (r.fee or 0)
					else
						shared.fee = shared.fee + (r.fee or 0)
					end
				end
			end
		end
	end
	for _, stop in ipairs(order) do
		local fees = VisitFees(guide, stop)
		if #fees > 0 then
			stop.fee = fees[1].fee
			if fees[#fees].fee > fees[1].fee then stop.fees = fees end
		end
		stop.seen = nil
		stop.before = #steps + 1
		for i, st in ipairs(steps) do
			if (st.from or 0) >= stop.skill then
				stop.before = i
				break
			end
		end
		if stop.need and stop.need < stop.before then stop.before = stop.need end
		stop.need = nil
	end
	return order
end

-- ---------------------------------------------------------------------------------------------
-- Ranks and gates (guide.ranks: Ranks.ForRoute's { skill, cap, kind, name, fee, npcs, level, item })
-- ---------------------------------------------------------------------------------------------

-- True when `rank` lifts the player's cap `maxSkill` and character `level` is below what it asks.
function Guide.LevelLocked(rank, maxSkill, level)
	return rank.cap == maxSkill and rank.level ~= nil and level ~= nil and level < rank.level
end

-- A rank the player's `skill` has opened but their `level` is too low for: { need, have, rank }.
function Guide.LevelShort(rank, skill, level)
	if not (rank.level and level and skill) or level >= rank.level or skill < rank.skill then return nil end
	return { need = rank.level, have = level, rank = rank }
end

-- The ranks still to learn while some step climbs past their cap, each where the first step past
-- its cap starts: { { rank, before (index into steps), at } }.
function Guide.PendingRanks(guide, maxSkill, steps)
	local out = {}
	for _, rank in ipairs(guide.ranks or {}) do
		if (maxSkill or 0) <= rank.cap then
			for i, st in ipairs(steps) do
				if st.to > rank.cap then
					out[#out + 1] = { rank = rank, before = i, at = max(rank.skill, st.from or 0) }
					break
				end
			end
		end
	end
	return out
end

-- The rank that holds the player at their cap: `skill` has reached `maxSkill` and a rank lifts it.
function Guide.CapRank(guide, skill, maxSkill)
	if not (skill and maxSkill) or maxSkill <= 0 or skill < maxSkill then return nil end
	for _, rank in ipairs(guide.ranks or {}) do
		if rank.cap == maxSkill then return rank end
	end
	return nil
end

-- The rank a step from `from` waits on: the one that lifts `maxSkill` once the step starts there.
function Guide.PastCap(guide, from, skill, maxSkill)
	from = max(from or 0, skill or 0)
	if not maxSkill or maxSkill <= 0 or from < maxSkill then return nil end
	return Guide.CapRank(guide, from, maxSkill)
end

-- The trainer visit a pending rank rides: the first from its learn skill up to below its cap, at or
-- before the step the rank stands before. None for a book or quest rank, or one the level can't train.
function Guide.RankVisit(p, visits, level, maxSkill)
	if p.rank.kind ~= "trainer" or Guide.LevelLocked(p.rank, maxSkill, level) then return nil end
	for _, stop in ipairs(visits) do
		if not stop.pattern and stop.skill >= p.rank.skill and stop.skill < p.rank.cap and stop.before <= p.before then
			return stop
		end
	end
	return nil
end

-- Step `st` from `from` to `to`, its crafts counted for that stretch.
function Guide.StepPart(guide, st, from, to)
	local part = {}
	for k, v in pairs(st) do part[k] = v end
	part.from, part.to = from, to
	if from ~= st.from then part.since = nil end
	local r = st.spell and guide.recipes[st.spell]
	if r then
		local crafts = Guide.Crafts(r, from, to)
		if crafts < HUGE then part.crafts = crafts end
	end
	return part
end

-- Step `st` cut at `at` into two parts whose crafts add up to the step's own count: the tail counts
-- its own range, the head the rest (never below 0). One count, so the parts never sum to more.
function Guide.Cut(guide, st, at)
	local head, tail = Guide.StepPart(guide, st, st.from, at), Guide.StepPart(guide, st, at, st.to)
	if (st.crafts or HUGE) < HUGE and (tail.crafts or HUGE) < HUGE then
		tail.crafts = min(tail.crafts, st.crafts)
		head.crafts = st.crafts - tail.crafts
	end
	return head, tail
end

-- ONE ITEM, ONE STEP (owner, 2026-12-21): `steps` ({ spell, from, to, locked }) with the same recipe going on in
-- the next one as one step, locked when a part of it is. With `maxSkill` the border at the cap of a rank still to learn
-- stays: SplitAtCaps cuts a step there and nowhere else. New tables, without crafts: count the joined range.
function Guide.Join(guide, steps, maxSkill)
	local caps, out = {}, {}
	for _, rank in ipairs(maxSkill and guide.ranks or {}) do
		if maxSkill <= rank.cap then caps[rank.cap] = true end
	end
	for _, st in ipairs(steps) do
		local last = out[#out]
		if last and st.spell and last.spell == st.spell and last.to == st.from and not caps[st.from] then
			last.to, last.locked = st.to, last.locked or st.locked
		else
			out[#out + 1] = { spell = st.spell, from = st.from, to = st.to, locked = st.locked }
		end
	end
	return out
end

-- `steps` with one count for a step that stands in parts next to each other (cut at a rank's cap): what Guide.Cut
-- gives the whole step, never each part rounded up by itself. Changes the steps. (For what is left of a kept plan, whose
-- steps are cut already: RoutePlan's CountLeft. A solve counts joined steps, Guide.Join, before SplitAtCaps cuts them.)
function Guide.CountOnce(guide, steps)
	local i = 1
	while i <= #steps do
		local last, r = i, steps[i].spell and guide.recipes[steps[i].spell]
		while r and steps[last + 1] and steps[last + 1].spell == steps[i].spell and steps[last + 1].from == steps[last].to do last = last + 1 end
		local rest = 0
		for j = last, last > i and i or last + 1, -1 do
			local crafts = Guide.Crafts(r, steps[j].from, steps[last].to)
			if crafts == HUGE then break end
			steps[j].crafts, rest = crafts - rest, crafts
		end
		i = last + 1
	end
	return steps
end

-- The pending trainer ranks that ride a trainer visit before their cap: a set of ranks.
function Guide.RidingRanks(guide, steps, maxSkill, level, learned, held)
	local out = {}
	local first = steps[1]
	if not first then return out end
	local visits = Guide.TrainStops(guide, steps, learned or {}, first.from, held)
	for _, p in ipairs(Guide.PendingRanks(guide, maxSkill, steps)) do
		if Guide.RankVisit(p, visits, level, maxSkill) then out[p.rank] = true end
	end
	return out
end

-- `steps` with the step that climbs past a rank's cap cut at the cap, so the rank sits between its
-- parts. Only ranks the player still needs count; one that rides an earlier trainer visit cuts
-- nothing, unless the character's level can't train it yet (then it rides nothing).
function Guide.SplitAtCaps(guide, steps, maxSkill, level, learned, held)
	local out = steps
	local riding = Guide.RidingRanks(guide, steps, maxSkill, level, learned, held)
	for _, rank in ipairs(guide.ranks or {}) do
		if (maxSkill or 0) <= rank.cap and not riding[rank] then
			for i, st in ipairs(out) do
				if st.to > rank.cap then
					if st.from < rank.cap then
						local cut = {}
						for j = 1, i - 1 do cut[j] = out[j] end
						cut[i], cut[i + 1] = Guide.Cut(guide, st, rank.cap)
						for j = i + 1, #out do cut[#cut + 1] = out[j] end
						out = cut
					end
					break
				end
			end
		end
	end
	return out
end

-- What to hold on to from each step: crafted items later steps use. `held` (item -> count) is drawn
-- on first. { [step index] = { count, spells = { spell... } } }.
function Guide.Keeps(guide, steps, held)
	local supply, out, last = {}, {}, {}
	for item, n in pairs(held or {}) do supply[item] = { { index = 0, left = n } } end
	local prep, craftOnly = guide.prep or {}, guide.craftOnly or {}
	local function Into(index, n, spell)
		local k = out[index] or { count = 0, spells = {}, seen = {} }
		out[index] = k
		k.count = k.count + n
		if not k.seen[spell] then
			k.seen[spell] = true
			k.spells[#k.spells + 1] = spell
		end
	end
	for i, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r then
			for _, pair in ipairs(r.reagents) do
				local item = pair[1]
				local need = pair[2] * (st.crafts or 0)
				if last[item] == nil then
					last[item] = false
					for _, src in ipairs(supply[item] or {}) do
						if src.index > 0 then last[item] = src end
					end
				end
				local into = last[item] or nil
				for _, src in ipairs(supply[item] or {}) do
					if src.index > 0 and not into then into = src end
					if need <= 0 then break end
					local take = min(src.left, need)
					if take > 0 then
						src.left, need = src.left - take, need - take
						Into(src.index, take, st.spell)
					end
				end
				if need > 0 and into and (prep[item] or craftOnly[item]) then Into(into.index, need, st.spell) end
			end
			if r.makes then
				supply[r.makes] = supply[r.makes] or {}
				table.insert(supply[r.makes], { index = i, left = (st.crafts or 0) * (r.yield or 1) })
			end
		end
	end
	out[0] = nil
	for _, k in pairs(out) do
		k.seen = nil
		k.count = ceil(k.count)
	end
	return out
end

-- Whether the player can learn an unlearned recipe yet, as facts: nil when nothing blocks it, else
-- { kind = "skill" | "rank" | "level", need, rank, early }. `early`: a vendor pattern, buyable before
-- the skill. `prof` = { skill, max, level }.
function Guide.LearnGate(guide, r, prof)
	if not (r and prof and prof.skill) then return nil end
	local req = r.learn or 0
	if r.src == "vendor" or r.src == "reputation" then
		if req > prof.skill then return { kind = "skill", need = req, early = true } end
		return nil
	end
	if req > prof.skill then
		if Guide.SourceWord(r) == "trainer" and prof.max and req > prof.max then
			local best
			for _, rank in ipairs(guide and guide.ranks or {}) do
				if rank.cap >= prof.max and (best == nil or rank.cap < best.cap) then best = rank end
			end
			if best then return { kind = "rank", need = req, rank = best } end
		end
		return { kind = "skill", need = req }
	end
	if r.level and prof.level and prof.level < r.level and Guide.SourceWord(r) == "trainer" then
		return { kind = "level", need = r.level }
	end
	return nil
end
