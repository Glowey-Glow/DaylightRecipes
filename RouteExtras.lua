-- The route's extras (Professionally Lost's phase-2 route features, by PinnoWasHere, ported with its
-- author's permission, 2026-12-04; changed to Recipes): what the Route page shows beside the plan,
-- never changing it.
--   * Supplements (PL's Plan.Supplement, UI/Supplements.lua, Engine/Impromptu.lua): under Gather It
--     Yourself, up to two known (or trainer) recipes that give points now from raw loot already in
--     the bags, beyond what the routes still need, when that is at least BETTER_BY cheaper a point
--     than the current step and the step's own materials are hard to get.
--   * Side crafts (PL's Plan.Sides): under Gather It Yourself, beside a step, a known recipe that
--     uses a stock-only material the bags hold (one no vendor sells and only a cooldown makes).
--   * While you're there (PL's Engine/Trip.lua): a step that sends the player to a far trainer or
--     vendor lists what else that town offers the routes (recipes to train, ranks, patterns to
--     buy, other professions' trainers) and the gold to bring.
--   * Made for Enchanting (PL's DisenchantTab.MadeForDust): gear another route's current step makes
--     whose disenchant gives what Enchanting's route still needs leads the Disenchant page and is
--     never told to be sold.
-- Steer prices (the solve's) only rank and filter here; every amount shown is a fee (trainers,
-- patterns) the page already shows, never a steer weight. No timers, no events: asked by the solve
-- (RoutePlan's Make) and by the page as it draws.
local _, ns = ...
if not ns.ok then return end

local X = {}
ns.RouteExtras = X

local max, min, floor, ceil, huge = math.max, math.min, math.floor, math.ceil, math.huge

X.SUPPLEMENT_MAX = 2       -- offers under the current step, most points first
X.SUPPLEMENT_HARD = 5      -- loots a unit the step's hardest material takes at least (a 20% drop or worse)
X.BETTER_BY = 0.10         -- a supplement shows only at least this much cheaper a point
X.PREP_DEPTH = 2           -- how far down a made material's own materials are followed for its effort
X.STOCK_AHEAD = 50         -- patterns count for steps starting within this many points
X.TOWN = 8                 -- map units (0-100) within which two NPCs stand in one town
X.NAMES = 3                -- names a trip line shows before "+n More"

local TRADE_GOODS = 7
local LOOT_SUBCLASS = { [5] = true, [8] = true }   -- cloth and meat: raw loot when nothing makes them

-- ---------------------------------------------------------------------------------------------
-- Raw loot (Impromptu.IsRaw)
-- ---------------------------------------------------------------------------------------------

local madeSet
local function Made(item)
	if not madeSet then
		madeSet = {}
		for _, data in pairs(ns.Recipes or {}) do
			local out = type(data) == "table" and data[4]
			if type(out) == "table" and type(out[1]) == "number" then madeSet[out[1]] = true end
		end
	end
	return madeSet[item] == true
end

-- Raw material: what is gathered, skinned, fished, looted, or bought from a vendor without limit.
-- Bars, bolts, cured hides and every other made item are not.
function X.IsRaw(guide, item)
	local info = guide and guide.items and guide.items[item]
	if info and info.unlimited then return true end
	if type(ns.GatherItems) == "table" and ns.GatherItems[item] then return true end
	if Made(item) then return false end
	local get = C_Item and C_Item.GetItemInfoInstant
	if type(get) ~= "function" then return false end
	local ok, _, _, _, _, _, classID, subclassID = pcall(get, item)
	return ok and classID == TRADE_GOODS and LOOT_SUBCLASS[subclassID] == true
end

-- Loots one unit of `item` takes (the route's gather weight), through the line's own makers of it.
local function Effort(guide, item, depth)
	local maker = guide.prep and guide.prep[item] and guide.recipes[guide.prep[item]]
	if maker and depth < X.PREP_DEPTH then
		local most = 0
		for _, pair in ipairs(maker.reagents or {}) do most = max(most, Effort(guide, pair[1], depth + 1)) end
		return most
	end
	local RD = ns.RouteData
	return (RD and RD.SteerWeight and RD.SteerWeight(item)) or 0
end

local function Green(r) return r.green or r.grey or huge end

-- ---------------------------------------------------------------------------------------------
-- Supplements (Plan.Supplement)
-- ---------------------------------------------------------------------------------------------

-- `r`'s crafts from `skill` toward `to` while it is orange or yellow, and the points they should
-- give, the skill rising as they land; each count must pass fits(crafts, points).
local function Play(r, skill, to, fits)
	local Guide = ns.RouteGuide
	local stop = min(to, Green(r))
	local s, pts, n = skill, 0, 0
	while s < stop do
		local p = Guide.Chance(r, floor(s)) * (r.ups or 1)
		if p <= 0 or not fits(n + 1, min(pts + p, to - skill)) then break end
		pts, s, n = pts + p, s + p, n + 1
	end
	return n, min(pts, to - skill)
end

local function CraftCost(guide, r, price)
	local ok, c = pcall(ns.RouteSolver.CraftCost, guide, r, price)
	return ok and type(c) == "number" and c < huge and c or nil
end

-- The supplements for the plan's first step `st`: { { spell, crafts, points, covers, learned, fee } }.
-- ctx: the solve's (guide, learned, skill, allow, price); have(item): bags, bank and mail; needs:
-- { [item] = n } every kept route still needs, this one's included.
function X.Supplements(ctx, st, have, needs)
	local guide, Guide = ctx.guide, ns.RouteGuide
	local main = st and st.spell and guide.recipes[st.spell]
	if not (main and ctx.allow and ctx.price) then return nil end
	local skill = max(ctx.skill or 0, st.from or 0)
	if skill >= st.to then return nil end
	local hard = 0
	for _, pair in ipairs(main.reagents or {}) do hard = max(hard, Effort(guide, pair[1], 0)) end
	if hard < X.SUPPLEMENT_HARD then return nil end
	local mainCost = CraftCost(guide, main, ctx.price)
	if not mainCost then return nil end
	local stepUse = {}
	for _, pair in ipairs(main.reagents or {}) do stepUse[pair[1]] = (stepUse[pair[1]] or 0) + pair[2] end
	local out = {}
	for id, r in pairs(guide.recipes) do
		local learned = ctx.learned[id] == true
		local trainer = not learned and (r.src == "trainer" or r.src == "auto") and (r.learn or 0) <= skill
		local ok = id ~= st.spell and (learned or trainer) and r.reagents and #r.reagents > 0
			and skill < Green(r) and Guide.Chance(r, skill) > 0 and ctx.allow(id, r)
		local stock, vendor = {}, {}
		for _, pair in ipairs(ok and r.reagents or {}) do
			local info = guide.items[pair[1]]
			if info and info.unlimited then
				vendor[#vendor + 1] = pair
			elseif X.IsRaw(guide, pair[1]) then
				stock[#stock + 1] = pair
			else
				ok = false
				break
			end
		end
		if ok and #stock > 0 then
			-- (At each count the stock used fits in what is spare, plus what the step's crafts the
			-- points take off would have used of it, never more than the needs hold for it.)
			local function fits(k, pts)
				local upto = min(st.to, skill + pts)
				local raw = upto > skill and Guide.CraftsRaw(main, skill, floor(upto)) or 0
				local freed = raw < huge and floor(raw) or 0
				for _, pair in ipairs(stock) do
					local need = needs[pair[1]] or 0
					local credit = min(need, freed * (stepUse[pair[1]] or 0))
					if k * pair[2] > max(0, have(pair[1]) - need) + credit then return false end
				end
				return true
			end
			local n, pts = Play(r, skill, st.to, fits)
			if n >= 1 and pts > 0 then
				local each = 0
				for _, pair in ipairs(vendor) do each = each + pair[2] * ((ctx.price(pair[1], guide.items[pair[1]])) or 0) end
				local fee = trainer and not ctx.gather and (r.fee or 0) or 0
				local mine = (n * each + fee) / pts
				local upto = min(st.to, ceil(skill + pts))
				local raw = Guide.CraftsRaw(main, skill, upto)
				local theirs = raw < huge and upto > skill and mainCost * raw / (upto - skill) or huge
				if mine <= theirs * (1 - X.BETTER_BY) then
					out[#out + 1] = { spell = id, crafts = n, points = pts, covers = skill + pts >= st.to - 1e-9,
						learned = learned, fee = trainer and (r.fee or 0) or nil, per = mine }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.points ~= b.points then return a.points > b.points end
		if a.per ~= b.per then return a.per < b.per end
		return a.spell < b.spell
	end)
	for i = #out, X.SUPPLEMENT_MAX + 1, -1 do out[i] = nil end
	for _, s in ipairs(out) do s.per = nil end
	return #out > 0 and out or nil
end

-- ---------------------------------------------------------------------------------------------
-- Side crafts (Plan.Sides)
-- ---------------------------------------------------------------------------------------------

-- Beside each step, a known recipe that uses a stock-only material (guide.items' stockOnly) the
-- bags hold: the one likeliest to give a point at the step's start, not green there. Each held
-- unit offered once. Sets st.side = { spell, crafts, upto (where it goes green, inside the step),
-- rare (the material) }.
function X.Sides(ctx, steps, have)
	local guide, Guide = ctx.guide, ns.RouteGuide
	local pool, offered = {}, {}
	local function left(item)
		if pool[item] == nil then pool[item] = have(item) end
		return pool[item]
	end
	for _, st in ipairs(steps) do
		local main = st.spell and guide.recipes[st.spell]
		local best, bestP, bestRare
		for id, r in pairs(main and guide.recipes or {}) do
			if id ~= st.spell and not offered[id] and ctx.learned[id] and (not ctx.allow or ctx.allow(id, r)) then
				local rare, covered = {}, true
				for _, pair in ipairs(r.reagents or {}) do
					local info = guide.items[pair[1]]
					if info and info.stockOnly then
						rare[#rare + 1] = pair
						if left(pair[1]) < pair[2] then covered = false end
					end
				end
				local p = Guide.Chance(r, st.from)
				if #rare > 0 and covered and p > 0 and st.from < Green(r)
					and (not bestP or p > bestP or (p == bestP and id < best)) then
					best, bestP, bestRare = id, p, rare
				end
			end
		end
		if best then
			local r = guide.recipes[best]
			local n = huge
			for _, pair in ipairs(bestRare) do n = min(n, floor(left(pair[1]) / pair[2])) end
			local upto = min(st.to, Green(r))
			local crafts = upto > st.from and Guide.Crafts(r, st.from, upto) or 0
			n = min(n, crafts)
			if n > 0 and n < huge then
				for _, pair in ipairs(bestRare) do pool[pair[1]] = left(pair[1]) - n * pair[2] end
				offered[best] = true
				st.side = { spell = best, crafts = n, upto = upto < st.to and upto or nil, rare = bestRare[1][1] }
			end
		end
	end
end

-- What a solve adds to its plan (RoutePlan's Make, after Dress): side crafts and the first step's
-- supplements, under Gather It Yourself only (their materials are loot; the gathering data they
-- read is loaded only there).
function X.Dress(ctx, plan, have, needs)
	if not (ctx.gather and plan and plan.steps) then return end
	X.Fish(ctx, plan)
	X.Sides(ctx, plan.steps, have)
	local first = plan.steps[1]
	if first and first.spell then first.supplements = X.Supplements(ctx, first, have, needs) end
end

-- ---------------------------------------------------------------------------------------------
-- While you're there (Engine/Trip.lua)
-- ---------------------------------------------------------------------------------------------

local function Spot(npc)
	local W = ns.Where
	if not (W and W.Npc) then return nil end
	local _, place = W.Npc(npc)
	if type(place) == "table" and place.mapID and place.x and place.y then return place end
	return nil
end

-- The first of `npcs` that stands within X.TOWN of `at` on its map, or nil.
local function InTown(at, npcs)
	for _, id in ipairs(npcs or {}) do
		local p = Spot(id)
		if p and p.mapID == at.mapID and (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 <= X.TOWN ^ 2 then return id end
	end
	return nil
end
X.InTown = InTown

-- Whether the player is away from `at`'s map (an NPC elsewhere). Unknown: not far.
local function Far(at)
	local get = C_Map and C_Map.GetBestMapForUnit
	if type(get) ~= "function" then return false end
	local ok, map = pcall(get, "player")
	if not ok or type(map) ~= "number" then return false end
	return map ~= at.mapID
end

local function Holds(item)
	local S = ns.Store
	local c = S and S.Count and S.Count(item)
	return type(c) == "table" and ((c.bags or 0) + (c.bank or 0) + (c.mail or 0)) or 0
end

-- The trip of `line`'s current step `st` in `plan`: what else the NPC's town offers.
-- guide: the route's (kept ctx); others: { { line, plan, guide } } the character's other routes;
-- level: the character's. seller: the one of the step's pattern the page names (RoutePage's SellerFor), its
-- town then, or nil. Returns { npc, train = { name, fee }, others = { { line, items } },
-- buy = { name, fee, unpriced } , gold, unpriced } or nil (no far NPC, nothing more there).
function X.Trip(plan, st, guide, others, level, force, seller)
	if not (plan and st and guide) then return nil end
	local npcs = (st.learn and st.learn.npcs) or (st.gate and st.gate.rank and st.gate.rank.npcs)
	if seller ~= nil then npcs = { seller } end
	-- (The NPC the page names: the nearest one, Where.Nearest, not the list's first.)
	local W, at = ns.Where, nil
	if W and W.Nearest and type(npcs) == "table" then
		local _, place = W.Nearest(npcs)
		if type(place) == "table" and place.mapID and place.x and place.y then at = place end
	end
	for _, id in ipairs(at and {} or npcs or {}) do
		at = Spot(id)
		if at then break end
	end
	if not at or not (force or Far(at)) then return nil end
	local seen = { [st.spell or 0] = true }
	local function ready(learn, need) return (learn or 0) <= (plan.skill or 0) and not (need and level and level < need) end
	local offer = { train = {}, others = {}, buy = {}, gold = 0 }
	-- Whether the town sells a later step's pattern. A token pattern: only the seller its own row names counts
	-- (RoutePage.SellerFor, the page's one pick, asked at each draw), never another of its sellers. A gold one: any.
	local page = ns.RoutePage
	local function sold(learn)
		if learn.words and page and page.SellerFor then return InTown(at, { page.SellerFor(learn) }) end
		return InTown(at, learn.npcs)
	end
	-- One route's trainer recipes and ranks (and, own=true, its patterns) the town has.
	local function scan(p, g, train, buy)
		local skill = p.skill or 0
		for _, row in ipairs(p.ranks or {}) do
			local rank = row.rank
			if rank and rank.kind == "trainer" and not seen[rank] and ready(rank.skill, rank.level) and InTown(at, rank.npcs) then
				seen[rank] = true
				train[#train + 1] = { name = rank.name, fee = rank.fee or 0 }
			end
		end
		for _, s in ipairs(p.steps or {}) do
			local r = s.spell and g.recipes[s.spell]
			local learn = s.learn
			if r and learn and not seen[s.spell] then
				if learn.how == "trainer" and ready(r.learn, r.level) and InTown(at, learn.npcs) then
					seen[s.spell] = true
					train[#train + 1] = { spell = s.spell, fee = learn.fee or 0 }
				elseif buy and learn.how ~= "trainer" and learn.how ~= "quest" and (s.from or 0) <= skill + X.STOCK_AHEAD
					and not (learn.item and Holds(learn.item) > 0) and sold(learn) then
					seen[s.spell] = true
					buy[#buy + 1] = { spell = s.spell, fee = learn.fee, unpriced = not learn.fee }
				end
			end
		end
	end
	scan(plan, guide, offer.train, offer.buy)
	for _, o in ipairs(others or {}) do
		local items = {}
		scan(o.plan, o.guide, items, nil)
		if #items > 0 then offer.others[#offer.others + 1] = { line = o.line, items = items } end
	end
	for _, list in ipairs({ offer.train, offer.buy }) do
		for _, it in ipairs(list) do
			offer.gold = offer.gold + (it.fee or 0)
			if it.unpriced then offer.unpriced = true end
		end
	end
	for _, o in ipairs(offer.others) do
		for _, it in ipairs(o.items) do offer.gold = offer.gold + (it.fee or 0) end
	end
	if #offer.train == 0 and #offer.buy == 0 and #offer.others == 0 then return nil end
	offer.at = at
	return offer
end

-- "A, B, C +2 More" of a trip list (names: Doc.RecipeName for a recipe, the rank's own name).
function X.Names(list, name)
	local out = {}
	for i, it in ipairs(list) do
		if i > X.NAMES then
			out[#out] = out[#out] .. " " .. ns.L["+%d More"]:format(#list - X.NAMES)
			break
		end
		out[#out + 1] = it.name or name(it.spell)
	end
	return table.concat(out, ", ")
end

-- ---------------------------------------------------------------------------------------------
-- Made for Enchanting (DisenchantTab.MadeForDust)
-- ---------------------------------------------------------------------------------------------

-- What `spell`'s product (in `guide`) disenchants into that `wants` holds: { { item, n } } (n:
-- what Enchanting's route still owes of it), or nil.
function X.DustFor(guide, spell, wants)
	local r = wants and guide and spell and guide.recipes[spell]
	local Calc = ns.Calc
	if not (r and r.makes and Calc and Calc.Disenchant) then return nil end
	local ok, de = pcall(Calc.Disenchant, r.makes)
	local out
	for _, m in ipairs(ok and type(de) == "table" and de.mats or {}) do
		if (wants[m.itemID] or 0) > 0 then
			out = out or {}
			out[#out + 1] = { m.itemID, wants[m.itemID] }
		end
	end
	return out
end

-- The current step of a kept plan (the first with points left), or nil.
local function Current(plan)
	for _, st in ipairs(plan and plan.steps or {}) do
		if st.spell and st.to > (plan.skill or 0) then return st end
	end
	return nil
end
X.Current = Current

-- Gear the character's other routes make now for Enchanting's dust: { [item] = true }. A kept
-- route's current step counts when Plan for Enchanting is on and that step's product disenchants
-- into something Enchanting's kept route still needs (Route.EnchantWants). Never starts a solve.
function X.MadeForDust()
	local out = {}
	local R = ns.Route
	if not (R and R.EnchantWants and R.Kept and R.KeptLines) then return out end
	for _, line in ipairs(R.KeptLines()) do
		local wants = R.EnchantWants(line)
		local k = wants and R.Kept(line)
		local st = k and Current(k.plan)
		if st and X.DustFor(k.ctx.guide, st.spell, wants) then out[k.ctx.guide.recipes[st.spell].makes] = true end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Use Disenchants (routeDisenchant): the dust Enchanting's route can count on
-- ---------------------------------------------------------------------------------------------

-- The professions that make weapons and armor: Blacksmithing, Leatherworking, Tailoring, Engineering,
-- Jewelcrafting.
X.GEAR_LINES = { 164, 165, 197, 202, 755 }

-- What disenchanting is expected to give, on average (Calc.Disenchant's yields): { [item] = { n, bags,
-- lines = { [line] = n } } }. From the gear in the bags the Disenchant page lists (DE.Bag: not ignored,
-- not in an equipment set, not worth more sold), and from what the kept routes of `skills`' professions
-- still craft, less the gear a later step of theirs takes (st.keep). Reads kept plans only.
function X.DustSupply(skills)
	local R, Calc, DE = ns.Route, ns.Calc, ns.Disenchant
	local out = {}
	local function Add(de, count, line)
		for _, m in ipairs(type(de) == "table" and de.mats or {}) do
			local n = (m.each or 0) * count
			if n > 0 then
				local e = out[m.itemID]
				if not e then
					e = { n = 0, bags = 0, lines = {} }
					out[m.itemID] = e
				end
				e.n = e.n + n
				if line then e.lines[line] = (e.lines[line] or 0) + n else e.bags = e.bags + n end
			end
		end
	end
	for _, e in ipairs(DE and DE.Bag and DE.Bag() or {}) do
		if not e.sell then Add(e.de, 1) end
	end
	for _, line in ipairs(X.GEAR_LINES) do
		local k = skills and skills[line] and R and R.Kept and R.Kept(line)
		local skill = k and max(k.plan.skill or 0, (R.SkillOf(line)) or 0) or 0
		local current                     -- (The step Route.Step gives: what is left of it, by the same count.)
		for _, st in ipairs(k and k.plan.steps or {}) do
			local left = st.spell and st.to > skill
			local first = left and not current
			if first then current = st end
			local r = left and k.ctx.guide.recipes[st.spell]
			if r and r.makes then
				local crafts = first and R.CraftsLeft(line, st, skill) or st.crafts or 0
				local count = crafts * (r.yield or 1) - (st.keep and st.keep.count or 0)
				if count > 0 then
					local ok, de = pcall(Calc.Disenchant, r.makes)
					if ok then Add(de, count, line) end
				end
			end
		end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Route patterns sold in a zone (Professionally Lost's VendorWatch: the count on entering a zone,
-- the vendors listed, a pin each on the world map)
-- ---------------------------------------------------------------------------------------------

local SELLS = { vendor = true, rep = true }

-- The kept routes' patterns not learned or held yet whose vendor stands in `zone` (a zone's uiMapID,
-- Where.ZoneOf's): { { npc, name, place, spells = { spell... } } }, vendors by name. Never a solve.
function X.PatternsIn(zone)
	local R, W = ns.Route, ns.Where
	if not (zone and R and R.KeptLines and W and W.NpcIn and W.Npc) then return {} end
	local by, out = {}, {}
	for _, line in ipairs(R.KeptLines()) do
		local k = R.Kept(line)
		local seen = {}
		for _, st in ipairs(k and k.plan.steps or {}) do
			local learn = st.learn
			if learn and SELLS[learn.how] and st.spell and not seen[st.spell] and not (learn.item and Holds(learn.item) > 0) then
				seen[st.spell] = true
				for _, npc in ipairs(learn.npcs or {}) do
					if W.NpcIn(npc, zone) then
						local e = by[npc]
						if not e then
							local name, place = W.Npc(npc)
							if name then
								e = { npc = npc, name = name, place = place, spells = {} }
								by[npc] = e
								out[#out + 1] = e
							end
						end
						if e then e.spells[#e.spells + 1] = st.spell end
					end
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

-- How many route patterns `list` (X.PatternsIn's) sells, each recipe once.
function X.PatternCount(list)
	local seen, n = {}, 0
	for _, e in ipairs(list or {}) do
		for _, spell in ipairs(e.spells) do
			if not seen[spell] then seen[spell], n = true, n + 1 end
		end
	end
	return n
end

-- On entering a zone (Zone.lua's one event): one chat line naming how many route patterns its
-- vendors sell, once per zone until another zone is entered ("zoneVendors" option).
local told
function X.OnZone()
	if not (ns.Get and ns.Get("zoneVendors") ~= false) then return nil end
	local W = ns.Where
	local zone = W and W.HereZone and W.HereZone()
	if not zone or zone == told then return nil end
	told = zone
	local n = X.PatternCount(X.PatternsIn(zone))
	if n > 0 and ns.Print then
		ns.Print(ns.Plural(n, "%d route pattern sold in this zone: Gathering page.", "%d route patterns sold in this zone: Gathering page."):format(n))
	end
	return n
end
if ns.Zone and ns.Zone.On then ns.Zone.On(function() X.OnZone() end) end

-- ---------------------------------------------------------------------------------------------
-- Cooking's fish (Professionally Lost's FishText, Plan.AddNoFishSides / AddFishSides), under Gather
-- It Yourself (the gathering data that says what Fishing lands is loaded only there)
-- ---------------------------------------------------------------------------------------------

local COOKING, FISHING = 185, 356

local function IsFish(item)
	local RD = ns.RouteData
	return RD and RD.Gather and RD.Gather(item) == "fish" or false
end
X.IsFish = IsFish

local function UsesFish(r)
	for _, pair in ipairs(r and r.reagents or {}) do
		if IsFish(pair[1]) then return true end
	end
	return false
end

-- Where `item` is best fished at the player's Fishing skill: zone, its name, the chance a catch is
-- it (0-1). The likeliest water whose base skill is reached, else the easiest; your continent's
-- waters first, another continent's only when yours has none (owner report, 2026-12-10); nil when
-- no water lands it.
function X.FishWater(item)
	local G = ns.Gathering
	local list = G and G.Sources and G.Sources(item)
	if type(list) ~= "table" then return nil end
	local skill = G.Skills and G.Skills()[FISHING] or 0
	local zones = ns.GatherZones or {}
	local here = G.Here and G.Here()
	local home = here and zones[here] and zones[here].map
	local offZones = G.Off and G.Off()
	local function Pick(continent)
		local best, low
		for _, s in ipairs(list) do
			if s.kind == "fish" and type(s.chance) == "number" and not (offZones and offZones[s.zone])
				and (continent == nil or (zones[s.zone] and zones[s.zone].map == continent)) then
				if (s.base or 0) <= skill and (not best or s.chance > best.chance) then best = s end
				if not low or (s.base or 0) < (low.base or 0) then low = s end
			end
		end
		return best or low
	end
	local best = home ~= nil and Pick(home) or nil
	best = best or Pick(nil)
	if not best then return nil end
	return best.zone, G.ZoneName and G.ZoneName(best.zone) or nil, best.chance / 100
end

-- The best known or trainer recipe over `st`'s points that `ok(r)` allows, other than the step's own
-- and `skip`: { spell, crafts, upto, learned }, the most points first, then the fewest crafts.
local function Stand(ctx, st, ok, skip)
	local guide, Guide = ctx.guide, ns.RouteGuide
	local best, bestTo, bestN
	for id, r in pairs(guide.recipes) do
		local learned = ctx.learned[id] == true
		if id ~= st.spell and id ~= skip and (learned or ((r.src == "trainer" or r.src == "auto") and (r.learn or 0) <= st.from))
			and Guide.Chance(r, st.from) > 0 and ok(id, r) then
			local upto = min(st.to, r.grey or st.to)
			local n = upto > st.from and Guide.Crafts(r, st.from, upto) or huge
			if n < huge and (not bestTo or upto > bestTo or (upto == bestTo and (n < bestN or (n == bestN and id < best)))) then
				best, bestTo, bestN = id, upto, n
			end
		end
	end
	return best and { spell = best, crafts = bestN, upto = bestTo < st.to and bestTo or nil, learned = ctx.learned[best] == true } or nil
end

-- Cooking's steps: a step on fish gets a recipe without fish (st.noFish: "No Fish? Or Craft"); with
-- fish left out of the plan (Fish for Cooking off, no Fishing), a step gets the fish recipe that
-- would give its points (st.withFish: "With Fishing: Or Craft").
-- (2026-12-16: in Buy mode too, for the Fishing Route; nothing of fishing without Fishing known:
-- plan.fishKnown, routes research B3.)
function X.Fish(ctx, plan)
	if ctx.line ~= COOKING or not plan or not plan.steps then return end
	plan.fishing = ctx.fishing == true
	local R = ns.Route
	plan.fishKnown = R ~= nil and R.FishingRank ~= nil and R.FishingRank() ~= nil
	for i, st in ipairs(plan.steps) do
		local r = st.spell and ctx.guide.recipes[st.spell]
		local nextSpell = plan.steps[i + 1] and plan.steps[i + 1].spell
		st.noFish, st.withFish = nil, nil
		if r and UsesFish(r) then
			st.noFish = Stand(ctx, st, function(id, alt) return not UsesFish(alt) and ctx.allow(id, alt) end, nextSpell)
		elseif r and not ctx.fishing and plan.fishKnown then
			st.withFish = Stand(ctx, st, function(_, alt) return UsesFish(alt) end, nextSpell)
		end
	end
end

-- The kept routes' patterns this vendor's shelf (Shop.Shelf's) sells for gold, not learned or held:
-- { { item, spell, index, price } } (Professionally Lost's patterns-this-vendor-sells question).
function X.PatternsOnShelf(shelf)
	local R = ns.Route
	local out, seen = {}, {}
	if not (shelf and R and R.KeptLines) then return out end
	for _, line in ipairs(R.KeptLines()) do
		local k = R.Kept(line)
		for _, st in ipairs(k and k.plan.steps or {}) do
			local learn = st.learn
			local s = learn and learn.item and shelf[learn.item]
			if s and SELLS[learn.how] and not seen[learn.item] and Holds(learn.item) == 0 then
				seen[learn.item] = true
				out[#out + 1] = { item = learn.item, spell = st.spell, index = s.index, price = math.floor(s.unit * (s.stack or 1) + 0.5) }
			end
		end
	end
	return out
end
