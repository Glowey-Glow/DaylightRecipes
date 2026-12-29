-- The route: for a profession, the steps from the character's skill to the top, each a recipe, a
-- skill range and how many crafts, with what they cost from Calc (the one price pipeline), the
-- trainer visits and ranks on the way, and the plan's state saved per character (the shown route
-- is kept until a new one is at least BETTER_BY cheaper or it can't be done). Public: ns.Route.
-- Ported from Professionally Lost's UI/Plan.lua (commit/lock, BETTER_BY, limited "or" rows) by
-- PinnoWasHere, used with its author's permission; changed to Recipes: no frames here, costs shown
-- only from Calc (never a steer weight), progress from the skill (no cast counting), state under
-- chars[guid].route[line] (never the keys Store's old guide clean-up wiped).
--
-- The plan (RoutePage.lua draws it; a change of shape needs its OK):
--   plan = { line, skill, cap, target, mode = "buy" | "gather", solvedAt,
--     steps = { { spell, from, to, crafts, sure (every craft gives a point), gap (no recipe gives a point),
--        perCraft = { mats = { { item, n, made } }, cost, exact, unpriced = { item... }, old = { item... }, grade },
--        all = { cost, exact, toBuy, need = { [item] = n }, have = { [item] = n }, gather = { [item] = n },
--          costOf = { [item] = copper } (each material's part of cost, the same sums: New Layout (Preview)'s
--          biggest cost row on RoutePage; read for nothing else),
--          buyOf = { [item] = copper } (each material's part of toBuy, the same sums; none still bought: not in it),
--          buyAH = { [item] = true } (an Auction House price is in that part: an estimate): RoutePage.RouteMaterials',
--          buyAHUnits = { [item] = n } (how many of the units still bought are the Auction House's; 0: all a vendor's),
--          short = true | nil (units still to buy, a made part's materials too, have no usable price: StepView's),
--          src = { [item] = { bags, dust, gather, vendor, ah, none, alt } } (where each material's units come from),
--          alt = { [item] = { n, guid, name, kind = "gather" | "make", spell } } | nil (Plan With Alts: units another
--          character gets; in cost, never in gather, toBuy or short),
--          make = { [item] = n } | nil (Gather It Yourself: parts no earlier step makes, from their maker: Still to Make) },
--        other = { spell, each = copper a point } | { none = true } | nil (not all points guaranteed: the
--          dearer craft that is, or that there is none; buy mode),
--        perPoint, learn = { how, fee, words (a currency price), npcs, item, level,
--          rep = { faction, standing } } | nil,
--        gate = { rank = { name, fee, npcs, kind, cap }, level, spec } | nil,
--        tools = { { kind = "held" | "made" | "make" | "buy" | "none", key, item, spell, price } } | nil
--          (RouteData.ToolNeeds: the tools this step is the first to need),
--        station = the SpellFocusObject id the recipe is made at (an anvil, a loom) | nil,
--        limited, ors = { spell... }, fallback = { spell, crafts, upto, learned } | nil, locked,
--        side = { spell, crafts, upto, rare } | nil (Gather It Yourself: RouteExtras.Sides),
--        supplements = { { spell, crafts, points, covers, learned, fee } } | nil (the first step only) } },
--     fallbacks = { { spell, chance, can } } | nil (no step to do: learned recipes still giving points),
--     ranks = { { rank, before, at, capped, levelShort, visit } }, visits = { RouteGuide.TrainStops' },
--     total = { cost, training, patterns, unpriced = n, old = n, exact, toSkill, toBuy, unknown = { [item] = units the
--       sums leave out, no price or an old one } },
--     toMake = { { item, count, spell (its maker), learn (LearnOf, nil when learned), buy (copper, all of them
--       bought), make (copper, what making them still buys), dearer (buy < make, both priced) } } (Gather It
--       Yourself's Still to Make, in step order, counts summed; empty in Buy mode),
--     better = { saves = copper, learning counted, costs, spares (currency words: only the other route's, only
--       this one's), costsOf, sparesOf (those patterns' learn, in the same order: the page words each at its own
--       seller) } | nil (every price known, or the same patterns with no price in both: exact),
--     least = the same | nil (prices this route lacks that the other doesn't: it saves at least `saves`; never with better),
--     switched = true | nil (Switch pressed, the route it takes not solved yet: this one is never queued),
--     held = true | nil (it had a better, not said while the plan is stale: the page keeps Switch's place, off),
--     offer = { saves = copper after paying for the patterns, price = copper, spells, least, costs, spares, costsOf,
--       sparesOf } | nil (patterns on
--       the Auction House a route BETTER_BY cheaper would use: never planned, only said), stale (a newer solve is under way),
--     bought = { [item] = true } (the made parts the solve buys, none: empty; what this plan is read with, WithBought),
--     others = { alt, offer } (each nil or a route weighed against this one, the new solve's not taken and the one with
--       patterns from the Auction House: { steps, target, ranks, bought, visits }, offer with price and spells too;
--       Compare prices them for better and offer, the page draws neither) }
--   Money: copper from Calc.PlanCost only; an unpriced or old material adds nothing and is listed.
--   Crafts: whole numbers; a step cut at a rank's cap keeps one count (RouteGuide.Cut).
local _, ns = ...
if not ns.ok then return end

local Route = {}
ns.Route = Route

local max, min, floor, huge = math.max, math.min, math.floor, math.huge
local Guide = ns.RouteGuide

Route.version = 0
Route.TOP = 300              -- the highest skill a profession has on Forever
Route.BETTER_BY = 0.10       -- the shown route changes only for one at least this much cheaper
Route.SLICE_MS = 1           -- the time a frame a solve spread over frames may take (one slice at least)
local GATHER_VENDOR = 0.1    -- a vendor good's steer weight under Gather It Yourself (loots a unit)
local GATHER_CRAFTED = 1     -- a material another profession of the player's makes
local GATHER_CRAFT = 0.1     -- what one craft counts for under Gather It Yourself, in loots (RouteSolver's CRAFT_PRICE)
local ALT_MORE = 1.25        -- what an alt gets steers this much dearer than the same got here (Plan With Alts)
-- What one loot counts for in copper under Gather It Yourself: one craft is CRAFT_PRICE copper in Buy
-- mode and GATHER_CRAFT loots here, so both modes weigh a craft the same against what is bought.
local LOOT_COPPER = ns.RouteSolver.CRAFT_PRICE / GATHER_CRAFT
local ENCHANTING = 333
local COOKING, FISHING = 185, 356
local POISONS = 40   -- (a rogue's, never in the game's professions list: Character.Has asks WindowMenu)
local MIN_SHARE = 0.25       -- a credited craft still steers at no less than this share of its cost

local kept = {}      -- line -> { key, plan, alt (the cheaper route not taken), costs }
local forgets = 0    -- bumped by Route.Forget: every kept plan is old
local retries = 0    -- as forgets, but not for the game's skill list event alone (FAILED SOLVES)
local job            -- the solve under way: { line, key, co, stamp, passive (the list's, not a page's) }
local wanted         -- a line the list still wants, refused while a solve ran or in a fight (one, never saved)
local failed = {}    -- line -> { n (solves failed), passive (of them, not a page's), none (no route at all), its Stamp }
local MAX_FAILS = 2  -- failed solves of a line before it is left alone
local visit          -- line -> solves failed while the bank is open (Route.WarmAll), whatever moved between them; nil: closed
local moved = 0      -- bumped when a route is worked out or a specialization picked (Route.Changes)
local heldMemo = {}  -- line -> { version (Store.version), guide, held }

-- ---------------------------------------------------------------------------------------------
-- What a solve reads
-- ---------------------------------------------------------------------------------------------

local function Plain(v)
	local secret = rawget(_G, "issecretvalue")
	if secret and secret(v) then return nil end
	return v
end

local function Char()
	return ns.Store and ns.Store.Char and ns.Store.Char() or nil
end

-- The skill and cap of `line`: the open profession's live ones, else the game's list now
-- (Character.lua), nil when the character doesn't have it. (Was: the last saved, which went stale
-- with a profession dropped outside Recipes or a skill moved with its window shut: routes research
-- B6/B8, 2026-12-16. The saved table is the alts' view; read here only without Character.lua.)
function Route.SkillOf(line)
	local S = ns.state or {}
	local Ch = ns.Character
	if S.line == line and not S.linked and S.skill and (not Ch or Ch.Has(line)) then return S.skill, S.max or 0 end
	if Ch then return Ch.Rank(line) end
	local c = Char()
	local p = c and type(c.prof) == "table" and c.prof[line]
	if type(p) == "table" then return tonumber(p.skill) or 0, tonumber(p.max) or 0 end
	return nil
end

-- The recipes the character knows of `line` (none of a line it no longer has).
local function Learned(line)
	local Ch = ns.Character
	if Ch and not Ch.Has(line) then return {} end
	local S = ns.state or {}
	if S.line == line and not S.linked and ns.Where and ns.Where.KnownSet then return ns.Where.KnownSet() end
	local c = Char()
	local set = c and type(c.known) == "table" and c.known[line]
	return type(set) == "table" and set or {}
end

local function LearnedKey(set)
	local n, sum = 0, 0
	for id in pairs(set) do
		n = n + 1
		sum = (sum + id) % 2147483647
	end
	return n .. "." .. sum
end

local function Have(item)
	local St = ns.Store
	if not (St and St.Count) then return 0 end
	-- (true: this character's own only. A solve asks about 90 times, each of them once through every alt otherwise.)
	local ok, c = pcall(St.Count, item, true)
	return ok and type(c) == "table" and (c.mine or 0) or 0
end

-- What the character holds of the route's made and rare materials, and of patterns it could learn.
local function Held(guide)
	local held = {}
	local function Count(item)
		if held[item] ~= nil then return end
		local n = Have(item)
		if n > 0 then held[item] = n end
	end
	for item in pairs(guide.prep) do Count(item) end
	for item in pairs(guide.craftOnly) do Count(item) end
	for _, t in pairs(guide.tools or {}) do
		for _, item in ipairs(t.items) do Count(item) end
	end
	for item, info in pairs(guide.items) do
		if info.stockOnly then Count(item) end
	end
	for _, r in pairs(guide.recipes) do
		if r.pattern and not r.step then Count(r.pattern) end
	end
	return held
end

local function HeldKey(held)
	local list = {}
	for item, n in pairs(held) do list[#list + 1] = item .. "x" .. n end
	table.sort(list)
	return table.concat(list, ",")
end

-- Plan From Bags (routeOwned, off by default; owner decision 2026-12-16, "May Change Routes
-- Erratically - BETA"): every material of the guide's recipes the character owns (Have: bags, bank,
-- mail, as Still to Buy counts), for RouteSolver's opts.owned.
local function OwnedMats(guide)
	local owned, seen = {}, {}
	for _, r in pairs(guide.recipes) do
		for _, pair in ipairs(r.reagents or {}) do
			local item = pair[1]
			if not seen[item] then
				seen[item] = true
				local n = Have(item)
				if n > 0 then owned[item] = n end
			end
		end
	end
	return owned
end

-- The player's profession lines and ranks (for Gather It Yourself: who gathers or makes what): the
-- game's list now (Character.lua; a saved line the game no longer lists never counts, B7).
local function Skills()
	local out = {}
	local Ch = ns.Character
	if Ch then
		for line, p in pairs(Ch.Lines()) do out[line] = p.rank end
		return out
	end
	local c = Char()
	for line, p in pairs(c and type(c.prof) == "table" and c.prof or {}) do
		if type(p) == "table" then out[line] = tonumber(p.skill) or 0 end
	end
	local G = ns.Gathering
	if G and G.Skills then
		for line, rank in pairs(G.Skills()) do out[line] = rank end
	end
	return out
end

-- The professions of `skills`, without their ranks.
local function LinesKey(skills)
	local lines = {}
	for line in pairs(skills) do lines[#lines + 1] = line end
	table.sort(lines)
	return table.concat(lines, ",")
end

-- ---------------------------------------------------------------------------------------------
-- The Fishing Route (owner, 2026-12-16): a character with Fishing on the Cooking route is asked
-- "Gather all with Fishing?" on the route page; Yes plans the fish it catches, in Buy and in Gather It
-- Yourself alike, No plans none. Without Fishing nothing fish-related is planned or said.
-- Saved per character (chars[guid].fishRoute: true / false / nil, nil = not answered yet), as Fishing
-- itself is: a profile setting is shared by characters with and without it. 5.6.1's profile setting
-- routeFish ("Fish for Cooking", default on, only under Gather It Yourself) is not read: an existing
-- player is asked once, never turned into a silent Yes (migration, routes research B3).
-- ---------------------------------------------------------------------------------------------

-- This character's Fishing rank now, from the game's list (Gathering.lua's live G.Skills), or nil.
function Route.FishingRank()
	local G = ns.Gathering
	local rank = G and G.Skills and G.Skills()[FISHING]
	return type(rank) == "number" and rank or nil
end

-- The answer: true (Yes), false (No) or nil (not asked yet).
function Route.FishingRoute()
	local c = Char()
	local v = c and c.fishRoute
	if v == true or v == false then return v end
	return nil
end

function Route.SetFishingRoute(on)
	local c = Char()
	if not c then return end
	c.fishRoute = on == true
	Route.Forget("fishRoute")
	if ns.Changed then ns.Changed() end
end

-- The seller a pattern is bought at, where the nearest asks more than the cheapest (owner, 2026-12-21; RoutePage's
-- PickSeller): this character's answer for the pattern, "cheapest" or "nearest", or nil (not chosen, or a value not
-- known). chars[guid].sellerPick[pattern item]: the answer, never the seller, so "nearest" stays true after moving.
function Route.SellerPick(item)
	local c = Char()
	local v = c and type(c.sellerPick) == "table" and c.sellerPick[item]
	if v == "cheapest" or v == "nearest" then return v end
	return nil
end

-- (No Route.Forget: the steps never depend on it.)
function Route.SetSellerPick(item, pick)
	local c = Char()
	if not c or type(item) ~= "number" or (pick ~= "cheapest" and pick ~= "nearest") then return end
	if type(c.sellerPick) ~= "table" then c.sellerPick = {} end
	c.sellerPick[item] = pick
	if ns.Changed then ns.Changed() end
end

-- Whether `line`'s route page asks the question: Cooking, Fishing known, not answered.
function Route.AskFishing(line)
	return line == COOKING and Route.FishingRank() ~= nil and Route.FishingRoute() == nil
end

-- Whether `line`'s plan has the character catch its fish: Fishing known AND, on the Cooking route,
-- answered Yes (any mode); on another route (Alchemy's oily fish), under Gather It Yourself.
local function Fishing(line, gather)
	if not Route.FishingRank() then return false end
	if line == COOKING then return Route.FishingRoute() == true end
	return gather == true
end

local function Level()
	local level = UnitLevel and Plain(UnitLevel("player"))
	if ns.Sim and ns.Sim.In() then return ns.Sim.Level(level) end   -- (a tour's sample)
	return type(level) == "number" and level or nil
end

local function Get(key)
	return ns.Get and ns.Get(key)
end

-- What Enchanting's kept route still needs, net of what the character holds: { [item] = n } and a
-- signature for the cache key, or nil (the routeEnchant setting off, no Enchanting, no kept
-- Enchanting route yet, `line` Enchanting itself). Read from the kept plan only: never a solve.
-- Third: true when Enchanting's route isn't kept yet (a cold start): Route.Get and Route.Solve
-- solve Enchanting's first (Professionally Lost's Shared.EnchantingNeeds asks for it on demand).
-- (Professionally Lost's Shared.EnchantingNeeds, read off Recipes' kept route. No disenchant skill
-- gate: on Forever any green disenchants from Enchanting 1, Disenchant.lua's header.)
local function EnchantNeeds(line, skills)
	if line == ENCHANTING or Get("routeEnchant") == false or not (skills and skills[ENCHANTING]) then return nil end
	local k = kept[ENCHANTING]
	local plan = k and k.plan
	if not plan then return nil, nil, true end
	local skill = max(plan.skill or 0, (Route.SkillOf(ENCHANTING)) or 0)
	local needs, list = nil, {}
	for _, st in ipairs(plan.steps or {}) do
		if st.to > skill and st.all then
			for item, n in pairs(st.all.need or {}) do
				local owed = n - (st.all.have and st.all.have[item] or 0)
				if owed > 0 then
					needs = needs or {}
					needs[item] = (needs[item] or 0) + owed
				end
			end
		end
	end
	if not needs then return nil end
	for item, n in pairs(needs) do list[#list + 1] = item .. "x" .. n end
	table.sort(list)
	return needs, table.concat(list, ",")
end

-- Everything a solve of `line` hangs on: nil when it can't be planned now.
local function Context(line)
	local skill, cap = Route.SkillOf(line)
	if not skill then return nil, "noline" end
	local guide = ns.RouteData and ns.RouteData.Build(line)
	if not guide or not next(guide.recipes) then return nil, "nodata" end
	local learned = Learned(line)
	-- (What the bags hold changes only when Store reads them again: kept per profession till then.)
	local version = ns.Store and ns.Store.version or 0
	local memo = heldMemo[line]
	if not (memo and memo.version == version and memo.guide == guide) then
		memo = { version = version, guide = guide, held = Held(guide) }
		heldMemo[line] = memo
	end
	local held = memo.held
	-- (Plan From Bags: what is owned steers the pick, its signature in the key, so the plan follows
	-- the bags. Off: never read, the key as before.)
	local owned, ownedKey
	if Get("routeOwned") == true then
		if not memo.owned then
			memo.owned = OwnedMats(guide)
			memo.ownedKey = "o" .. HeldKey(memo.owned)
		end
		owned, ownedKey = memo.owned, memo.ownedKey
	end
	local gather = Get("routeGather") == true
	local RS = ns.RouteSourcing
	local soldOut = RS and RS.SoldOut(line) or {}
	local soldKey = {}
	for spell in pairs(soldOut) do soldKey[#soldKey + 1] = spell end
	table.sort(soldKey)
	local TF, Calc = ns.TrainerFacts, ns.Calc
	local ctx = { line = line, skill = skill, cap = cap, level = Level(), guide = guide, learned = learned,
		held = held, gather = gather, fishing = Fishing(line, gather), soldOut = soldOut,
		skills = Skills(), owned = owned, ownedKey = ownedKey, version = version }
	local enchantKey
	ctx.enchantNeeds, enchantKey, ctx.enchantCold = EnchantNeeds(line, ctx.skills)
	if Calc and Calc.Expire then Calc.Expire() end
	local parts = { line, skill, cap, ctx.level or 0, LearnedKey(learned), HeldKey(held),
		gather and 1 or 0, ctx.fishing and 1 or 0, Get("routeEnchant") == false and 0 or 1, enchantKey or "",
		table.concat(soldKey, ","), ns.RouteSpecs and ns.RouteSpecs.HeldKey(line) or "",
		Calc and Calc.version or 0, ns.RouteData.version, TF and TF.version or 0, forgets, ownedKey or "",
		ns.Character and ns.Character.version or 0 }
	-- (Plan With Alts, under Gather It Yourself only. Off, or with no alt for any of it: nothing asked or added.)
	local AS = ns.AltSources
	if gather and Get("routeAlts") == true and AS and AS.Route then
		local alts, altKey = AS.Route(guide, forgets)
		if alts and altKey then ctx.alts, parts[#parts + 1] = alts, altKey end
	end
	ctx.key = table.concat(parts, "|")
	-- (ctx.rest: the same key but for what a plain skill gain moves, so all that is added to the key is in it too: the
	-- skill, Route.Forget on the game's skill list event, and the ranks in the list. The professions stay in it, and the
	-- Fishing rank of a route that fishes. Fresh compares it.)
	parts[2], parts[16] = "", retries
	parts[18] = LinesKey(ctx.skills) .. (ctx.fishing and "f" .. (ctx.skills[FISHING] or 0) or "")
	ctx.rest = table.concat(parts, "|")
	return ctx
end

-- ---------------------------------------------------------------------------------------------
-- Prices the solver steers by (never shown)
-- ---------------------------------------------------------------------------------------------

-- Buy mode: Calc.RoutePrice (buy-only: a vendor or the Auction House, no make chain). A price over
-- three days old ("old") steers no more than none does (PLAN-FINAL 3.3: the solver's own UNKNOWN_PRICE
-- weight), so a weeks-old cheap listing never pulls the route onto a recipe whose cost can't be shown.
local function BuyPrice(guide, ctx)
	local Calc = ns.Calc
	local RoutePrice = Calc and Calc.RoutePrice
	local RD = ns.RouteData
	return function(item)
		-- (The Fishing Route in Buy mode: a fish the character catches costs no gold; it steers at its
		-- loots a unit, a few copper, as a gathered one does under Gather It Yourself.)
		if ctx and ctx.fishing and RD and RD.Gather and RD.Gather(item) == "fish" then
			-- (Only one the Fishing rank catches, as Dress counts it (Gathered): one over the rank is bought,
			-- at its gold. DDS-01 ruling, 2026-12-20.)
			local Can = ns.Can
			if not (Can and Can.Fish) or Can.Fish(item, ctx.skills, true).ok == true then
				return RD.SteerWeight(item) or 1
			end
		end
		if RoutePrice then
			local ok, p, how, grade = pcall(RoutePrice, item)
			if ok and type(p) == "number" and grade ~= "old" then return p, how end
			return nil
		end
		local info = guide.items[item]
		if info and info.unlimited and info.vendor then return info.vendor, "vendor" end
		return nil
	end
end

-- Gather It Yourself: loots a unit for what the player gathers, a little for vendor goods, one for
-- what another of their professions makes; the rest has no price (steered around). What the plan buys
-- (no gathering data: dust, essences, drops; Buy Instead; a rod's parts) costs gold in Still to Buy, so
-- it steers by that gold, in loots (LOOT_COPPER), never under a vendor good's weight; no price: flat.
local function GatherPrice(guide, ctx)
	local RD, RS = ns.RouteData, ns.RouteSourcing
	-- (No ctx: a fish bought costs its gold too. The Fishing Route's loots a unit are for one caught.)
	local buy = BuyPrice(guide)
	local function Bought(item)
		local copper = buy(item)
		return copper and max(GATHER_VENDOR, copper / LOOT_COPPER) or GATHER_CRAFTED, "collect"
	end
	-- The materials of the route's tools (an enchanting rod's): bought once, whoever could make them.
	local toolMats = {}
	for _, t in pairs(guide.tools or {}) do
		for _, id in ipairs(t.makers or {}) do
			for _, pair in ipairs(guide.recipes[id] and guide.recipes[id].reagents or {}) do toolMats[pair[1]] = true end
		end
	end
	for item, info in pairs(guide.items) do
		local _, src = RD.SteerWeight(item)
		info.src = src
	end
	local Can = ns.Can
	local prep = guide.prep or {}
	-- What an alt gets (Plan With Alts): its loots, or what its craft takes (each material's gold in loots, else its own
	-- loots), dearer by ALT_MORE for the trouble: of two alike, the route's own way is taken. nil: a material of it has
	-- neither. ("alt": RouteSolver neither makes it nor counts it with what one kill or node gives.)
	local altWeights = {}
	local function AltWeight(item, a)
		if altWeights[item] == nil then
			local weight
			if a.kind == "make" then
				weight = GATHER_CRAFT
				for _, m in ipairs(ns.Calc.Materials(a.spell)) do
					local copper = buy(m[1])
					local each = copper and max(GATHER_VENDOR, copper / LOOT_COPPER) or RD.SteerWeight(m[1])
					if not each then
						weight = nil
						break
					end
					weight = weight + each * m[2]
				end
				local _, yield = ns.Calc.Output(a.spell)
				weight = weight and weight / max(1, floor(yield or 1))
			else
				weight = RD.SteerWeight(item) or GATHER_CRAFTED
			end
			altWeights[item] = weight and weight * ALT_MORE or false
		end
		return altWeights[item] or nil, "alt"
	end
	return function(item, info)
		-- (A part the route's profession makes that the character answered Buy Instead for on Still to
		-- Make (Can.PartBuy, owner 2026-12-18): bought, never made, at a made one's weight. "bought", not
		-- "collect": RouteSolver never expands it into its maker's materials nor makes it (partOf,
		-- pointCost), so it lands in steps.bought, Still to Buy, and its maker isn't taught for it.)
		if Can and Can.PartBuy and prep[item] and Can.PartBuy(item) == true then return GATHER_CRAFTED, "bought" end
		-- (Can.lua: a vendor's good at its small weight; a material the character answered Buy Instead
		-- for at a made one's; the rest at its loots.)
		if Can then
			local a = Can.Get(guide, item, ctx.skills, ctx.fishing, true, ctx.alts)
			-- (An alt's. A tool's materials are bought all the same, as below: Dress never leaves those to an alt.)
			if a.how == "alt" then
				if toolMats[item] and not prep[item] and buy(item) then return Bought(item) end
				return AltWeight(item, a)
			end
			-- (Not gettable, but a tool's: the route buys it all the same. With no weight each rod counted as
			-- RouteSolver's UNKNOWN_PRICE, 50,000 loots, in every route, so none was ever BETTER_BY cheaper
			-- and the shown one always stayed.)
			if not a.ok then
				if toolMats[item] and not prep[item] and buy(item) then return Bought(item) end
				return nil
			end
			-- (A vendor's in limited stock: one visit's worth, the rest bought, so at a bought one's weight.)
			if a.how == "vendor" and a.limit then return GATHER_CRAFTED, "collect" end
			if a.how == "vendor" then return GATHER_VENDOR, "collect" end
			if a.how == "buy" then return Bought(item) end
			local weight = RD.SteerWeight(item)
			-- (Loot with no gathering data is never "To gather" (Gathered, below): the plan buys it.)
			if not weight and a.how == "loot" then return Bought(item) end
			return weight or GATHER_CRAFTED, "collect"
		end
		if info and info.unlimited then return GATHER_VENDOR, "collect" end
		if RS.CanGet(guide, item, ctx.skills, ctx.fishing) then
			local weight = RD.SteerWeight(item)
			return weight or GATHER_CRAFTED, "collect"
		end
		return nil
	end
end

-- Plan for Enchanting (routeEnchant; Professionally Lost's Shared.CreditFor / CreditTake, ported):
-- in another profession's route, a craft whose product disenchants into dust Enchanting's kept route
-- still needs steers as if it cost less, by that dust's worth at the solve's own price (never below
-- MIN_SHARE of its cost); once the crafts picked so far make the dust needed, it earns nothing more.
-- A steer weight only: RouteSolver's opts.credit. The costs shown are Dress's, from Calc.
-- Nil without Enchanting's needs (EnchantNeeds) or with nothing to price the dust by.
local function EnchantCredit(ctx, price)
	local needs = ctx.enchantNeeds
	local Calc = ns.Calc
	if not (needs and Calc and Calc.Disenchant) then return nil end
	local terms = {}
	local function Terms(r)
		local t = terms[r]
		if t then return t end
		t = {}
		local ok, de = false, nil
		if r.makes then ok, de = pcall(Calc.Disenchant, r.makes) end
		for _, m in ipairs(ok and type(de) == "table" and de.mats or {}) do
			local want = needs[m.itemID]
			local worth = want and price(m.itemID)
			if type(worth) == "number" and worth > 0 and (m.each or 0) > 0 then
				t[#t + 1] = { item = m.itemID, count = m.each * (r.yield or 1), want = want, worth = worth }
			end
		end
		terms[r] = t
		return t
	end
	local function credit(_, r, cost, spent)
		local c = 0
		for _, term in ipairs(Terms(r)) do
			if term.want - (spent and spent[term.item] or 0) > 0 then c = c + term.count * term.worth end
		end
		if c <= 0 then return cost end
		return max(cost * MIN_SHARE, cost - c)
	end
	-- (What a run of `crafts` crafts of `r` at `each` a craft saves, its dust counted to the need.)
	local function run(spent, r, each, crafts)
		local saved = 0
		for _, term in ipairs(Terms(r)) do
			local n = min(term.count * crafts, max(0, term.want - (spent[term.item] or 0)))
			spent[term.item] = (spent[term.item] or 0) + n
			saved = saved + n * term.worth
		end
		return min(saved, each * crafts * (1 - MIN_SHARE))
	end
	local function take(spent, r, crafts)
		for _, term in ipairs(Terms(r)) do spent[term.item] = (spent[term.item] or 0) + term.count * crafts end
	end
	return credit, take, run
end
Route.EnchantCredit = EnchantCredit   -- (the tests')

-- ---------------------------------------------------------------------------------------------
-- The shown route kept (commit/lock, BETTER_BY)
-- ---------------------------------------------------------------------------------------------

local function SettingsKey(ctx)
	return (ctx.gather and "g" or "b") .. (ctx.fishing and "f" or "") .. (ctx.owned and "o" or "") .. (ctx.alts and "a" or "")
end

-- A step of the kept route can still be done from `from`: its recipe is allowed and gives a point.
local function Doable(ctx, allow, spell, from)
	local r = ctx.guide.recipes[spell]
	if not r then return false end
	if not ctx.learned[spell] and (r.learn or 0) > from then return false end
	if not allow(spell, r) then return false end
	return Guide.Chance(r, from) > 0
end

-- The kept route's steps from the skill on: { from, to, spell, locked }.
local function Thaw(saved, skill)
	local out = {}
	for _, f in ipairs(saved and saved.steps or {}) do
		if f[2] > skill then out[#out + 1] = { from = max(f[1], skill), to = f[2], spell = f[3] } end
	end
	return out
end

-- The steps that stay as they are, whatever a new solve says (PL's Plan.Locks, the owner's rule:
-- never change steps within the player's grasp): the current step (the first, the one under way),
-- each step the player has started on (holds a craft's worth of a material only that step of the
-- route takes first, or a made one it uses), and the earlier steps that make craft-only gear a
-- locked step uses. A step that can't be done is never locked. Indexes into `steps`.
local function Locks(ctx, allow, steps)
	local locks = {}
	if not steps[1] then return locks end
	local guide = ctx.guide
	local function lock(i)
		local st = steps[i]
		if not locks[i] and st and st.spell and Doable(ctx, allow, st.spell, st.from) then locks[i] = true end
	end
	lock(1)
	local first = {}
	for i, st in ipairs(steps) do
		local r = guide.recipes[st.spell]
		for _, pair in ipairs(r and r.reagents or {}) do
			if not first[pair[1]] then first[pair[1]] = { i, pair[2] } end
		end
	end
	for item, at in pairs(first) do
		local i, n = at[1], at[2]
		local made = guide.prep[item] or guide.craftOnly[item]
		if Have(item) >= (made and 1 or n) then lock(i) end
	end
	-- (From the last step back: a locked step's craft-only gear keeps its maker steps, and theirs.)
	local craftOnly = guide.craftOnly or {}
	for i = #steps, 1, -1 do
		local r = locks[i] and guide.recipes[steps[i].spell]
		for _, pair in ipairs(r and r.reagents or {}) do
			if craftOnly[pair[1]] then
				for j = 1, i - 1 do
					local m = guide.recipes[steps[j].spell]
					if m and m.makes == pair[1] then lock(j) end
				end
			end
		end
	end
	return locks
end

local function FixedOf(steps, locks)
	if not next(locks) then return nil, nil end
	local fixed, cuts = {}, {}
	for i in pairs(locks) do
		local st = steps[i]
		for s = st.from, st.to - 1 do fixed[s] = st.spell end
		cuts[st.from], cuts[st.to] = true, true
	end
	return fixed, cuts
end

local function Freeze(steps)
	local out = {}
	for _, st in ipairs(steps) do
		if st.spell then out[#out + 1] = { st.from, st.to, st.spell } end
	end
	return out
end

-- What a route's steps cost by the solve's steer prices (RouteSolver's steps.total: fees and patterns
-- once, a made part at the cheaper of making and buying it), the points they cover, the parts they buy and
-- whether a stand-in for a material with no price is in that cost; nil when a step can't be done.
local function RouteCost(ctx, allow, steps, total)
	local list, points = {}, 0
	for _, st in ipairs(steps) do
		if st.spell and st.to > ctx.skill then
			local from = max(st.from, ctx.skill)
			local r = ctx.guide.recipes[st.spell]
			if not r or Guide.Crafts(r, from, st.to) == huge or not Doable(ctx, allow, st.spell, from) then return nil, points end
			points = points + (st.to - from)
			list[#list + 1] = { spell = st.spell, from = from, to = st.to }
		end
	end
	local cost, bought, guess = total(list)
	return cost, points, bought, guess
end

-- The steps of `steps` with points left, as RouteCost reads them, a step cut at a rank's cap joined again.
-- New tables: the steps themselves stay as they are.
local function Joined(ctx, steps)
	return Guide.Join(ctx.guide, Thaw({ steps = Freeze(steps) }, ctx.skill))
end

-- A step refused only for materials that can't be gathered yet, which the solver still fills a gap with
-- (opts.fillGaps): the recipe can be had (RouteSourcing's Maker), is learned by then and gives every point.
local function GapFilled(ctx, allow, maker, st)
	local r = ctx.guide.recipes[st.spell]
	if not r or allow(st.spell, r) or not maker(st.spell) then return false end
	if not ctx.learned[st.spell] and (r.learn or huge) > st.from then return false end
	return Guide.Crafts(r, st.from, st.to) < huge
end

-- Whether a step of `steps` takes what an earlier one of `gone` makes: itself, inside a part it takes (as deep
-- as the solver makes parts), or as a tool. Without `gone` that would be costed another way, or not at all.
local function Supplied(guide, steps, gone)
	local made, prep = {}, guide.prep or {}
	for _, st in ipairs(gone) do
		local item = guide.recipes[st.spell].makes
		if item then made[item] = min(made[item] or huge, st.from) end
	end
	local function Takes(r, at, depth)
		for _, pair in ipairs(r and r.reagents or {}) do
			local item = pair[1]
			if made[item] and made[item] < at then return true end
			if prep[item] and depth < 3 and Takes(guide.recipes[prep[item]], at, depth + 1) then return true end
		end
		for _, key in ipairs(r and r.tools or {}) do
			local t = guide.tools and guide.tools[key]
			for _, item in ipairs(t and t.items or {}) do
				if made[item] and made[item] < at then return true end
			end
			for _, id in ipairs(depth < 3 and t and t.makers or {}) do
				if Takes(guide.recipes[id], at, depth + 1) then return true end
			end
		end
		return false
	end
	for _, st in ipairs(steps) do
		if Takes(guide.recipes[st.spell], st.from, 0) then return true end
	end
	return false
end

-- Gather It Yourself: the kept route can hold a step that can't be done yet because the solver fills that
-- gap with it, and picks it again now. Its missing material costs a stand-in, so big that no 10% of the
-- whole could reach it: the same recipe over the same points in both routes is left out, and the rest
-- compared. Only when that is fair: the step makes nothing a later one takes (Supplied), it costs both
-- routes the same (one making a part it uses, or paying its tool, doesn't), and no stand-in is left in the
-- rest of either. Returns RouteCost's answers for the two (the kept route's bought parts for all of it), or
-- nil when they can't be compared so: the new route is taken then.
local SAME_COST = 0.01        -- (GATHER's opts.unit: the smallest difference that matters, in loots)
local function CostApart(ctx, allow, maker, old, steps, total)
	if not ctx.gather then return nil end
	local was, now = Joined(ctx, old), Joined(ctx, steps)
	local function Key(st) return st.spell .. ":" .. st.from .. ":" .. st.to end
	local filled, shared = {}, {}
	for _, st in ipairs(now) do if GapFilled(ctx, allow, maker, st) then filled[Key(st)] = true end end
	for _, st in ipairs(was) do shared[Key(st)] = filled[Key(st)] end
	local function Rest(list)
		local rest, gone = {}, {}
		for _, st in ipairs(list) do
			local to = shared[Key(st)] and gone or rest
			to[#to + 1] = st
		end
		return rest, gone
	end
	local wasRest, gone = Rest(was)
	local nowRest = Rest(now)
	if not gone[1] or not wasRest[1] then return nil end
	if Supplied(ctx.guide, wasRest, gone) or Supplied(ctx.guide, nowRest, gone) then return nil end
	local wasCost, wasPoints, _, wasGuess = RouteCost(ctx, allow, wasRest, total)
	if not wasCost or wasGuess then return nil end
	local nowCost, nowPoints, _, nowGuess = RouteCost(ctx, allow, nowRest, total)
	if not nowCost or nowGuess then return nil end
	local wasAll, bought = total(was)
	if math.abs((wasAll - wasCost) - ((total(now)) - nowCost)) > SAME_COST then return nil end
	return wasCost, wasPoints, bought, nowCost, nowPoints
end

-- Patterns the route leaves out because only the Auction House (or luck) has them, at today's price:
-- { [recipe id] = copper }. The solver says what the route would save with them (steps.offer); they are
-- never planned until the pattern is in the bags. Buy mode only.
local function AuctionPatterns(ctx, price)
	if ctx.gather then return nil end
	local RD, RS, Calc = ns.RouteData, ns.RouteSourcing, ns.Calc
	local actx = { learned = ctx.learned, held = ctx.held, skill = ctx.skill, soldOut = ctx.soldOut,
		specHeld = RS.Holds, state = RS.ItemState, standing = Calc and Calc.Standing or nil }
	local out
	for id, r in pairs(ctx.guide.recipes) do
		if r.pattern and not r.faction and not r.knownOnly then
			local ok, why = RD.Allowed(ctx.guide, id, actx)
			local cost = not ok and why == "drop" and price(r.pattern) or nil
			if cost and cost > 0 then
				out = out or {}
				out[id] = cost
			end
		end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- The solve
-- ---------------------------------------------------------------------------------------------

-- Alternatives for a limited pattern's step: known or trainer recipes that give points over its
-- range, cheapest a point first (at most two). `has`: recipes counted as known (the patterns an offer buys).
local function Ors(ctx, allow, price, st, has)
	local guide, out = ctx.guide, {}
	for id, r in pairs(guide.recipes) do
		local known = ctx.learned[id] or has[id]
		if id ~= st.spell and not r.limited and (known or r.src == "trainer" or r.src == "auto")
			and (has[id] or allow(id, r)) and (known or (r.learn or 0) <= st.from) then
			local crafts = Guide.CraftsRaw(r, st.from, st.to)
			if crafts < huge then
				local each = ns.RouteSolver.CraftCost(guide, r, price)
				out[#out + 1] = { spell = id, cost = each * crafts }
			end
		end
	end
	table.sort(out, function(a, b) return a.cost < b.cost or a.cost == b.cost and a.spell < b.spell end)
	local spells = {}
	for i = 1, min(2, #out) do spells[i] = out[i].spell end
	return spells
end

-- Fallbacks (Professionally Lost's Plan.AddFallbacks and Engine/Fallback.lua, ported):
-- A step on a pattern not yet learned, not limited stock, at least MIN_FALLBACK points long: one
-- known or trainer recipe that gives points over its range, in case the pattern can't be had
-- (dropped, sold elsewhere, a standing not reached). Counted up to where it goes gray inside the
-- step; the next step's own recipe is none (the route moves to it anyway); cheapest over its points
-- first (Ors' order). { spell, crafts, upto, learned } or nil.
Route.MIN_FALLBACK = 5
local function PatternFallback(ctx, allow, price, st, nextSpell)
	local guide = ctx.guide
	local r = st.spell and guide.recipes[st.spell]
	if not r or ctx.learned[st.spell] or r.limited or r.src == "trainer" or r.src == "auto" then return nil end
	if st.to - st.from < Route.MIN_FALLBACK then return nil end
	local best
	for id, a in pairs(guide.recipes) do
		local learned = ctx.learned[id] == true
		if id ~= st.spell and id ~= nextSpell and (learned or a.src == "trainer" or a.src == "auto")
			and allow(id, a) and (learned or (a.learn or 0) <= st.from) then
			local upto = min(st.to, a.grey or st.to)
			local crafts = upto > st.from and Guide.Crafts(a, st.from, upto) or huge
			if crafts > 0 and crafts < huge then
				local cost = ns.RouteSolver.CraftCost(guide, a, price) * crafts / (upto - st.from)
				if not best or cost < best.cost or (cost == best.cost and id < best.spell) then
					best = { spell = id, crafts = crafts, upto = upto, learned = learned, cost = cost }
				end
			end
		end
	end
	if best then best.cost = nil end
	return best
end

-- No step applies (the route's end, or no allowed recipe gives the next point): the learned
-- recipes that still give points at the skill, sure ones first, then those the bags can make now,
-- then by name (Professionally Lost's Fallback.Rank). { { spell, chance, can } }, at most 8.
-- `bags` (Craft From Bags, BagCrafts below): only those the owned materials make now (can > 0),
-- sure ones first, then by chance, then the most crafts, at most `most`; `skip` a recipe left out.
Route.FALLBACK_MAX = 8
local function Fallbacks(ctx, bags, most, skip)
	local guide, skill, out = ctx.guide, ctx.skill, {}
	for id in pairs(ctx.learned) do
		local r = id ~= skip and guide.recipes[id]
		local chance = r and r.yellow and r.grey and Guide.Chance(r, skill) or 0
		-- (Craft From Bags is a suggestion: Ignore Camping Crafts leaves those out, as everywhere.)
		if chance > 0 and bags and ns.Ignore and ns.Ignore.Craft(id) then chance = 0 end
		if chance > 0 then
			local can = huge
			for _, pair in ipairs(r.reagents or {}) do
				can = min(can, floor(Have(pair[1]) / max(1, pair[2])))
			end
			if can == huge then can = 0 end
			if not bags or can > 0 then
				out[#out + 1] = { spell = id, chance = chance, can = can, name = ns.SpellName and ns.SpellName(id) or tostring(id) }
			end
		end
	end
	table.sort(out, function(a, b)
		local ao, bo = a.chance >= 1, b.chance >= 1
		if ao ~= bo then return ao end
		if (a.can > 0) ~= (b.can > 0) then return a.can > 0 end
		if a.chance ~= b.chance then return a.chance > b.chance end
		if bags and a.can ~= b.can then return a.can > b.can end
		if a.name ~= b.name then return a.name < b.name end
		return a.spell < b.spell
	end)
	for i = #out, (most or Route.FALLBACK_MAX) + 1, -1 do out[i] = nil end
	for _, e in ipairs(out) do e.name = nil end
	return out
end
Route.Fallbacks = Fallbacks   -- (the tests')

-- Craft From Bags (owner decision 2026-12-16, both modes, whatever the route picks): the learned
-- recipes that still give points at the skill and that the owned materials (Have: what Still to
-- Buy counts) make now, sure ones first, then by chance, then the most crafts. The current step's
-- own recipe is left out (the card above says it). { { spell, chance, can } } or nil when none.
Route.BAGS_MAX = 5
local function BagCrafts(ctx, plan)
	local first = plan.steps[1]
	local list = Fallbacks(ctx, true, Route.BAGS_MAX, first and first.spell or nil)
	return list[1] and list or nil
end
Route.BagCrafts = BagCrafts   -- (the tests')

-- "Changed because..." (Professionally Lost's CAUSE_* lines, GuideTab.lua; RouteSolver's opts.plain):
-- the character without its other professions (no other gathering or crafting skill, no fishing, no
-- Enchanting credit). A recipe is `touched` when one of those lets it in, prices one of its
-- materials, or credits it; `causes` names those professions. The solver then also solves the plain
-- plan (steps.plain), and a shown step whose recipe the plain plan doesn't use at its start says why.
local function PlainCtx(ctx, guide, opts, allow, price)
	local RS = ns.RouteSourcing
	local pctx = {}
	for k, v in pairs(ctx) do pctx[k] = v end
	pctx.skills, pctx.fishing, pctx.enchantNeeds = { [ctx.line] = ctx.skill }, false, nil
	local pAllow = RS.Filter(guide, pctx)
	local pPrice = ctx.gather and GatherPrice(guide, pctx) or BuyPrice(guide, pctx)
	-- (GatherPrice wrote each item's steer source on the guide: the same for both.)
	local credit = opts.credit
	local memo = {}
	local function Why(id, r)
		local m = memo[id]
		if m then return m end
		m = { lines = {}, items = {} }
		local seen = {}
		local function add(line, item, kind)
			if line and not seen[line] then
				seen[line] = true
				m.lines[#m.lines + 1] = line
			end
			if item then m.items[#m.items + 1] = { item = item, line = line, kind = kind } end
		end
		if ctx.gather then
			for _, pair in ipairs(r.reagents or {}) do
				local item = pair[1]
				local info = guide.items[item]
				if (price(item, info)) ~= (pPrice(item, info)) then
					local RD = ns.RouteData
					local kind = RD and RD.Gather and RD.Gather(item)
					local line = kind and RD.KIND_LINE[kind]
					if line and line ~= ctx.line and ctx.skills[line] then
						add(line, item, "gather")
					else
						for _, other in ipairs(info and info.craftedBy or {}) do
							if other ~= ctx.line and ctx.skills[other] then add(other, item, "make") break end
						end
					end
				end
			end
		end
		if credit and credit(nil, r, 1) < 1 then add(ENCHANTING, nil, "dust") end
		memo[id] = m
		return m
	end
	return { allow = pAllow, price = pPrice,
		touched = function(id, r) return #Why(id, r).lines > 0 or (allow(id, r) and not pAllow(id, r)) end,
		causes = function(id, r) return Why(id, r).lines end,
		why = Why }
end

-- A recipe with a fish among its materials (RouteSolver's opts.lastResort: such a gap filler is tried
-- after the rest).
local function UsesFish(_, r)
	local RD = ns.RouteData
	if not (RD and RD.Gather) then return false end
	for _, pair in ipairs(r and r.reagents or {}) do
		if RD.Gather(pair[1]) == "fish" then return true end
	end
	return false
end

-- Solves `ctx` (the solver's per-point loop; `pause` spreads it over frames). Returns the steps,
-- the candidate route (nil when it is the shown one), whether it was taken, the parts it buys, and the
-- Auction House patterns that would save (RouteSolver's steps.offer).
local function Solve(ctx, pause)
	local guide = ns.RouteData.Refresh(ctx.guide)
	-- (A recipe whose tool can't be had yet waits until it can: RouteData.ToolGates.)
	ns.RouteData.ToolGates(guide, ctx.learned, ctx.held)
	local overtime = ns.Calc and ns.Calc.Talents and ns.Calc.Talents() or 0
	Guide.boost = 1 + (tonumber(overtime) or 0)
	local RS = ns.RouteSourcing
	local allow, candidate, locked, maker = RS.Filter(guide, ctx)
	local price = ctx.gather and GatherPrice(guide, ctx) or BuyPrice(guide, ctx)
	local saved = RS.Saved(ctx.line)
	local committed = saved and type(saved.committed) == "table" and saved.committed[SettingsKey(ctx)] or nil
	-- (Plan From Bags: the shown route was planned from other owned materials. A new one is taken as
	-- it comes, its first step too: the setting's "May Change Routes Erratically".)
	if ctx.owned and committed and committed.owned ~= ctx.ownedKey then committed = nil end
	-- (A save can hold one step in parts: by a version that cut it where a lock ended, or at the cap of a rank learned
	-- since. One step then, locked as one; only a rank still to learn keeps its border.)
	local old = Guide.Join(guide, Thaw(committed, ctx.skill), ctx.cap)
	local locks = Locks(ctx, allow, old)
	local fixed, cuts = FixedOf(old, locks)
	-- (The solve is the cheapest route there is, the started steps kept: the shown one stays below
	-- BETTER_BY, compared after.)
	local prefer = {}
	local opts = { fees = not ctx.gather, fillGaps = true, rareFromStock = ctx.gather, locked = locked,
		candidate = candidate, maker = maker, fixed = fixed, cuts = cuts, yield = pause,
		maxSkill = ctx.cap, level = ctx.level, owned = ctx.owned }  -- (the last two: RouteSolver's TRAINER TRIPS, the ranks)
	opts.credit, opts.creditTake, opts.creditRun = EnchantCredit(ctx, price)
	if ctx.gather then opts.craftPrice, opts.unit = GATHER_CRAFT, 0.01 end
	-- (Buy mode makes no part for a step, MakerOf: bought ones give no points, and the crafts must not count any.)
	opts.partsBought = not ctx.gather
	-- (Under Gather It Yourself a step counts the points of the parts the plan makes for it, and no others': none answered
	-- Buy Instead, none whose maker can't be had, nor one learned only after the step starts, which no visit teaches in
	-- time (Guide.TrainStops). The queue makes the same ones: TaughtBy, below.)
	local function CanMake(id, item, from)
		local Can, r = ns.Can, guide.recipes[id]
		if not r or Can and Can.PartBuy and Can.PartBuy(item) == true then return false end
		return (ctx.learned[id] or (r.learn or 0) <= from) and maker(id) and true or false
	end
	opts.canMake = CanMake
	-- (And one no earlier step makes costs what buying it does: what the plan lists and the player pays.)
	opts.partsPaid = not ctx.gather
	-- (A recipe on fish fills a gap only after the rest: RouteSolver's last resort, never passed before
	-- 2026-12-16, routes research B17.)
	opts.lastResort = UsesFish
	opts.offers = AuctionPatterns(ctx, price)
	-- (The extras read the same filter and steer prices: RouteExtras.lua, after Dress.)
	ctx.allow, ctx.price = allow, price
	-- (Only when another profession can change the plan: under Gather It Yourself, or with the
	-- Enchanting credit.)
	local plain = (ctx.gather or opts.credit) and PlainCtx(ctx, guide, opts, allow, price) or nil
	opts.plain = plain
	local steps = ns.RouteSolver.Plan(guide, ctx.skill, ctx.learned, price, allow, prefer, ctx.held, opts)
	local plainSteps, total, offer = steps.plain, steps.total, steps.offer
	guide.bought = steps.bought
	local altBought
	-- (A step cut at a rank's cap keeps its one count. Under Gather It Yourself each part takes what reaches its own end:
	-- MadeFirst, on counts it has made.)
	local function Split(list, buys)
		local out = Guide.SplitAtCaps(guide, list, ctx.cap, ctx.level, ctx.learned, ctx.held)
		if ctx.gather and #out > #list then ns.RouteSolver.MadeFirst(guide, out, ctx.held, buys, CanMake) end
		return out
	end
	steps = Split(steps, guide.bought)
	if pause then pause() end
	-- Keep the shown route unless the new one is BETTER_BY cheaper or the shown one can't be done.
	-- (A step only the solver's own gap filling keeps in both routes is left out of that: CostApart.)
	local take, keptBought = #old == 0, nil
	if not take then
		local was, wasPoints, wasBought = RouteCost(ctx, allow, old, total)
		local now, nowPoints = RouteCost(ctx, allow, steps, total)
		if not was then was, wasPoints, wasBought, now, nowPoints = CostApart(ctx, allow, maker, old, steps, total) end
		keptBought = wasBought
		take = not was or (now and (wasPoints ~= nowPoints or now <= was * (1 - Route.BETTER_BY))) or false
	end
	local shown, alt = steps, nil
	if not take then
		altBought, guide.bought = guide.bought, keptBought
		-- A route as it is shown once kept: a save has each step's recipe and range only, so its count is the
		-- range's. The other route too: Switch saves it so, and what it saves is said by these counts.
		-- (`buys`: its bought parts. Under Gather It Yourself the points of the parts a step makes first count again,
		-- locked or not, as in the solve that saved it.)
		-- (Every step whole first, one count for its range; a rank's cap cuts it again below, if it still does.)
		local function AsKept(list, locked, buys)   -- luacheck: ignore 431/locked
			for i in pairs(locked or {}) do if list[i] then list[i].locked = true end end
			local out = Guide.Join(guide, list)
			for _, st in ipairs(out) do
				local r = guide.recipes[st.spell]
				st.crafts = r and Guide.Crafts(r, st.from, st.to) or 0
			end
			if ctx.gather then ns.RouteSolver.MadeFirst(guide, out, ctx.held, buys, CanMake) end
			-- (The kept steps cut at a rank's cap too, as a fresh solve's are: the rank row sits between
			-- the parts, which keep the step's one count.)
			return Split(out, buys)
		end
		shown = AsKept(old, locks, keptBought)
		alt = AsKept(Thaw({ steps = Freeze(steps) }, ctx.skill), nil, altBought)
	else
		-- (A step that goes on past a lock's end, or starts before it, is locked by the points in it.)
		for _, st in ipairs(steps) do
			for s = st.from, fixed and st.spell and st.to - 1 or st.from - 1 do
				if fixed[s] == st.spell then st.locked = true break end
			end
		end
	end
	-- Why a step differs from the plain plan: the professions behind it and what they give it.
	local function PlainAt(skill)
		for _, p in ipairs(plainSteps or {}) do
			if p.spell and p.from <= skill and skill < p.to then return p.spell end
		end
		return nil
	end
	-- (The routes it is compared with too: an alternative's trainer fee is in a route's training.)
	-- (`paid`: the Auction House patterns an offer buys, known once it is taken: nothing is needed beside those.)
	local function AddOrs(list, paid)
		local has = {}
		for _, spell in ipairs(paid or {}) do has[spell] = true end
		for _, st in ipairs(list or {}) do
			local r = st.spell and guide.recipes[st.spell]
			if r and r.limited and not ctx.learned[st.spell] and not has[st.spell] then st.ors = Ors(ctx, allow, price, st, has) end
		end
	end
	AddOrs(shown)
	AddOrs(alt)
	if offer then AddOrs(offer.steps, offer.spells) end
	for i, st in ipairs(shown) do
		local r = st.spell and guide.recipes[st.spell]
		if r and plain and plainSteps and PlainAt(st.from) ~= st.spell then
			local why = plain.why(st.spell, r)
			if #why.lines > 0 then st.cause = why end
		end
		local nextStep = shown[i + 1]
		st.fallback = PatternFallback(ctx, allow, price, st, nextStep and nextStep.spell)
	end
	return shown, alt, take, altBought, offer
end

-- ---------------------------------------------------------------------------------------------
-- What the shown steps cost (Calc only)
-- ---------------------------------------------------------------------------------------------

local GRADE = { exact = 1, fresh = 2, stale = 3, old = 4, none = 5 }

-- copper | nil, exact, grade, ah: an Auction House price is in it, true or nil. Every sum below carries such a flag (`ah`,
-- `toBuyAH`, ...): the page calls the amount an estimate then. No amount, order or choice goes by it.
-- Fifth: how many of the n are the Auction House's (not said: all of them when it prices any).
local function PlanCost(item, n)
	local Calc = ns.Calc
	if not (Calc and Calc.PlanCost) then return nil, false, "none" end
	local ok, copper, exact, grade, how, units = pcall(Calc.PlanCost, item, n)
	if not ok then return nil, false, "none" end
	if type(copper) ~= "number" then return nil, false, grade == "old" and "old" or "none" end
	if type(units) ~= "number" then units = how == "auction" and n or 0 end
	return copper, exact == true, grade or (exact and "exact" or "fresh"), how == "auction" or nil, units
end

local function Worse(a, b)
	if not a then return b end
	if not b then return a end
	return (GRADE[a] or 5) >= (GRADE[b] or 5) and a or b
end

local function Add(list, seen, item)
	if not seen[item] then
		seen[item] = true
		list[#list + 1] = item
	end
end

local LEARN_HOW = { trainer = "trainer", auto = "trainer", vendor = "vendor", reputation = "rep", pattern = "pattern", quest = "quest" }

-- How an unlearned recipe `r` is learned: { how, fee, words, npcs, item, level, rep } (a step's
-- st.learn, and a tool maker's: RouteData.ToolNeeds' learn).
local function LearnOf(r)
	-- (fee: a trainer's, or a pattern's at its vendor, this character's price; words: a pattern
	-- priced in a currency; rep: the standing a reputation pattern asks.)
	local fee = r.src == "trainer" and (r.fee or 0) or r.price
	local npcs = r.npcs
	if r.priceAt and npcs then
		npcs = { r.priceAt }
		for _, id in ipairs(r.npcs) do
			if id ~= r.priceAt then npcs[#npcs + 1] = id end
		end
	end
	-- (fees: each trainer's own where they differ, for the page that names the nearest one.)
	return { how = LEARN_HOW[r.src] or "pattern", fee = fee, words = r.priceWords,
		fees = r.src == "trainer" and r.fees or nil, npcs = npcs, item = r.pattern, level = r.level,
		rep = r.faction and r.standing and { faction = r.faction, standing = r.standing } or nil }
end

-- Why a step isn't all guaranteed points: the cheapest craft sure to give one at every such point of the
-- step, and its materials a point there ({ spell, each }, when they cost more than the step's own), or { none = true } when the player can craft none. Costs from Calc only.
local function SureCraft(ctx, st)
	local guide, from = ctx.guide, st.from
	local r = guide.recipes[st.spell]
	while from < st.to and Guide.Chance(r, from) >= 1 do from = from + 1 end
	local points = st.to - from
	if points <= 0 or not st.perPoint or not ctx.allow then return nil end
	local best, any
	for id, a in pairs(guide.recipes) do
		local learned = ctx.learned[id]
		if id ~= st.spell and a.yellow and (learned or (a.learn or 0) <= from) and (a.gate or 0) <= from
			and Guide.Chance(a, from) >= 1 and (a.step or learned) and ctx.allow(id, a) then
			any = true
			if Guide.Sure(a, from, st.to) then
				local cost, ah = 0, nil
				for _, pair in ipairs(a.reagents) do
					local c, _, byAH
					if not guide.craftOnly[pair[1]] then c, _, _, byAH = PlanCost(pair[1], pair[2] * points) end
					cost, ah = c and cost and cost + c or nil, ah or byAH
				end
				local each = cost and floor(cost / points + 0.5)
				if each and (not best or each < best.each or each == best.each and id < best.spell) then best = { spell = id, each = each, ah = ah } end
			end
		end
	end
	if not any then return { none = true } end
	return best and best.each > st.perPoint and best or nil
end

-- Each step's money, materials and gates, and the route's totals.
-- Whether the plan has the character gather `item` ("To gather", left out of Still to Buy): a fish
-- only with the plan's Fishing (ctx.fishing: Fishing known, and on Cooking the Fishing Route); under
-- Gather It Yourself a herb, ore or skin only with its gathering profession known now, and loot anyone
-- gets (cloth, drops); never a vendor good. (Was: any gathered kind under Gather It Yourself, with no
-- skill check, routes research B5, 2026-12-16.)
local function Gathered(ctx, guide, item)
	local RD = ns.RouteData
	local kind = RD and RD.Gather and RD.Gather(item)
	if not kind then return false end
	local Can = ns.Can
	-- (Buy mode, the Fishing Route: caught only when the Fishing rank reaches it, as under Gather It
	-- Yourself (Can.Fish); a fish over the rank is bought, at its price. DDS-01 ruling 2, 2026-12-20.)
	if kind == "fish" and not ctx.gather then
		if ctx.fishing ~= true then return false end
		return not (Can and Can.Fish) or Can.Fish(item, ctx.skills, true).ok == true
	end
	if not ctx.gather then return false end
	local line = RD.KIND_LINE[kind]
	-- (Can.lua: gathered only when the skill reaches it; a Buy Instead answer, or a maker, is not.)
	if Can and line then
		local a = Can.Get(guide, item, ctx.skills, ctx.fishing, true)
		return a.ok and (a.how == "gather" or a.how == "fish")
	end
	if kind == "fish" then return ctx.fishing == true end
	if guide.items[item] and guide.items[item].unlimited then return false end
	return line == nil or (ctx.skills ~= nil and ctx.skills[line] ~= nil)
end

-- MAKE N MORE (owner decision 1, 2026-12-16): a made material a later step uses past what the route's
-- steps make and the bags hold is made, not bought, by the last step before it that makes it: that
-- step's st.makeMore = { item, crafts (the extra crafts), count (what they make), spells (the steps
-- they feed) }. Only a prep material (bolts, tubes, powders) the solve didn't buy (guide.bought:
-- RouteSolver's W.Bought, the parts short of what earlier steps make that cost less bought or can't be
-- made), so the plan makes what the solver priced at its making cost. The extra crafts give no skill
-- points (the solver counts them nowhere: madeFirst skips a part an earlier step makes); their
-- materials join the step's in all (Dress). Worked out again on every Dress (the bags change it).
-- Owned parts a step before their maker's uses are gone for the later ones, as Dress counts them.
local function MakeMore(guide, steps, made)
	local prep, bought = guide.prep or {}, guide.bought or {}
	local supply, have, maker = {}, {}, {}
	for _, st in ipairs(steps) do st.makeMore = nil end
	for i, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		local crafts = st.crafts or 0
		if r and crafts < huge then
			for _, pair in ipairs(r.reagents) do
				local item = pair[1]
				local j = maker[item]
				if made[item] and prep[item] and not bought[item] then
					local need = pair[2] * crafts
					local take = min(supply[item] or 0, need)
					supply[item], need = (supply[item] or 0) - take, need - take
					if have[item] == nil then have[item] = Have(item) end
					take = min(have[item], need)
					have[item], need = have[item] - take, need - take
					if j and need > 0 then
						local m = steps[j]
						local mr = guide.recipes[m.spell]
						local yield = mr.yield or 1
						local runs = math.ceil(need / yield - 1e-9)
						local mm = m.makeMore or { item = item, crafts = 0, count = 0, spells = {}, seen = {} }
						m.makeMore = mm
						mm.crafts, mm.count = mm.crafts + runs, mm.count + runs * yield
						if not mm.seen[st.spell] then mm.seen[st.spell] = true mm.spells[#mm.spells + 1] = st.spell end
						supply[item] = supply[item] + runs * yield - need
					end
				end
			end
			local out = r.makes
			if out and made[out] then
				supply[out] = (supply[out] or 0) + crafts * (r.yield or 1)
				maker[out] = i
			end
		end
	end
	for _, st in ipairs(steps) do
		local mm = st.makeMore
		if mm then
			mm.seen = nil
			-- (Keep n for Later counts what the step makes in all now, extra crafts too.)
			local r = guide.recipes[st.spell]
			if st.keep and st.keep.need then
				st.keep.count = min(((st.crafts or 0) + mm.crafts) * (r.yield or 1), st.keep.need)
			end
		end
	end
end

-- The recipe that makes part `item` of a route under Gather It Yourself (nil: bought, or gathered): a prep
-- material (guide.prep) the solve didn't buy and not answered Buy Instead (Can.PartBuy), up to PART_DEPTH
-- parts inside one another (the solver's PREP_DEPTH). Still to Make (Dress) and the queue (PartsFor) alike.
local PART_DEPTH = 3
local function MakerOf(ctx, item, depth)
	local guide, Can = ctx.guide, ns.Can
	if not ctx.gather or depth >= PART_DEPTH or (guide.bought and guide.bought[item]) then return nil end
	if Can and Can.PartBuy and Can.PartBuy(item) == true then return nil end
	local id = guide.prep and guide.prep[item]
	return id and guide.recipes[id] and id or nil
end

local function Dress(ctx, plan)
	local guide = ctx.guide
	local made = {}       -- items a step of the route makes
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r and r.makes and (guide.prep[r.makes] or guide.craftOnly[r.makes]) then made[r.makes] = true end
	end
	MakeMore(guide, plan.steps, made)
	-- The tools each step's recipe asks for, given before the first step needing them (RouteData.ToolNeeds).
	-- (A maker still to learn gets its learn row, as a step's: trainer and fee, or the formula's vendor
	-- and price. Owner route rule, round 2.)
	local tools = ns.RouteData.ToolNeeds(guide, plan.steps, ctx.held, ctx.learned)
	local taught = {}
	for _, stop in ipairs(plan.visits or {}) do
		for _, spell in ipairs(stop.spells or {}) do taught[spell] = true end
	end
	for i, st in ipairs(plan.steps) do
		st.tools = tools[i]
		for _, need in ipairs(st.tools or {}) do
			local m = need.kind == "make" and need.learn and guide.recipes[need.spell]
			if m then need.learn = LearnOf(m) else need.learn = nil end
		end
	end
	local supply, haveLeft = {}, {}
	-- USE DISENCHANTS (routeDisenchant, Enchanting's route only): what planned crafts and bag gear are
	-- expected to give is taken after the bags, before buying: off Still to Buy, never in the pick nor
	-- in what is owned. plan.dust: { items = { { item, used, bags, lines } }, waiting = { line } }.
	plan.dustKey, plan.dust = Route.DustKey(ctx.line), nil
	local dustOf, dustLeft = nil, {}
	if plan.dustKey then
		dustOf = ns.RouteExtras.DustSupply(ctx.skills)
		plan.dust = { items = {}, waiting = Route.DustWaits() }
		for item, e in pairs(dustOf) do dustLeft[item] = floor(e.n + 1e-6) end
	end
	local function FromDust(item, short)
		local take = min(dustLeft[item] or 0, short)
		if take <= 0 then return 0 end
		dustLeft[item] = dustLeft[item] - take
		local e = dustOf[item]
		if not e.used then
			plan.dust.items[#plan.dust.items + 1] = { item = item, used = 0, bags = e.bags, lines = e.lines }
			e.used = plan.dust.items[#plan.dust.items]
		end
		e.used.used = e.used.used + take
		return take
	end
	-- (Bought across the steps, in order: a later step buys up the ladder from where the earlier
	-- ones stopped, so the same cheap listings are never counted twice. Profit's BuyCost alike.)
	-- (Its fourth answer: whether these n include Auction House ones, not whether the ones before them did; the
	-- fifth, how many of these n they are.)
	local used, bought = {}, {}
	local function Next(counts, item, n)
		local before = counts[item] or 0
		local c, exact, grade, _, units = PlanCost(item, before + n)
		if not c then return nil, exact, grade end
		local was, had = 0, 0
		if before > 0 then
			local cost, _, _, _, ah = PlanCost(item, before)
			if cost then was, had = cost, ah end
		end
		counts[item] = before + n
		return c - was, exact, grade, units > had or nil, max(0, min(n, units - had))
	end
	-- Where each step's units come from (st.all.src[item] = { bags, dust, gather, vendor, ah, none }: DESIGN 3.4):
	-- the bags first, then gathered, then a vendor (one visit's stock in all when it sells only a few:
	-- Calc.VendorStock; restock time is unknown, owner answer 7), then the Auction House, else no price.
	local vendorLeft = {}
	local function Sources(item, need, have, gathered, dust)
		local Calc = ns.Calc
		local src = { bags = have, dust = dust > 0 and dust or nil }
		local left = need - have - dust
		if left <= 0 then return src end
		if gathered then src.gather = left return src end
		local ok, _, _, _, how = pcall(Calc.PlanCost, item, 1)
		if not ok then how = nil end
		local stock = how == "vendor" and Calc.VendorStock and Calc.VendorStock(item)
		if stock then
			if vendorLeft[item] == nil then vendorLeft[item] = stock end
			local take = min(left, vendorLeft[item])
			vendorLeft[item] = vendorLeft[item] - take
			if take > 0 then src.vendor = take end
			left = left - take
			if left <= 0 then return src end
			-- (Past the stock: the Auction House's when it has a price for those units, else none.)
			local okA, past = pcall(Calc.PlanCost, item, stock + 1)
			if okA and type(past) == "number" then src.ah = left else src.none = left end
			return src
		end
		if how == "vendor" then src.vendor = left elseif how == "auction" then src.ah = left else src.none = left end
		return src
	end
	local makerUnit = {}  -- item -> { cost of one, exact, grade } from the step that makes it
	local total = { cost = 0, training = 0, unpriced = 0, old = 0, exact = true, toSkill = plan.target, toBuy = 0, dust = 0 }
	-- What the owned materials the route uses are worth (cost less what is still bought), by where they
	-- came from (Origins.lua, the oldest owned first, in step order): gathered, bought (with what was
	-- paid), unknown. Total Purchase Cost less these is Still to Buy.
	local function Owned() return { gathered = 0, bought = 0, unknown = 0, paid = 0, unpaid = 0, boughtN = 0 } end
	total.owned = Owned()
	local ownedAt = {}
	-- (`worth` is the step's cost less what it still buys, even with nothing owned in the step: with a
	-- price ladder, units owned earlier keep lifting the later steps' cost over what they buy. That
	-- part goes by the origins of the units owned so far, so the rows always add up.)
	local function Own(acc, item, have, worth, ah)
		if worth == 0 then return end
		local O = ns.Origins
		local s, n
		if have > 0 then
			s = O and O.Split and O.Split(item, ownedAt[item] or 0, have) or { g = 0, b = 0, u = have, paid = 0, unpaid = 0 }
			n = have
			ownedAt[item] = (ownedAt[item] or 0) + have
		elseif (ownedAt[item] or 0) > 0 then
			n = ownedAt[item]
			s = O and O.Split and O.Split(item, 0, n) or { g = 0, b = 0, u = n }
			s = { g = s.g, b = s.b, u = s.u, paid = 0, unpaid = 0, counted = true }
		else
			n, s = 1, { g = 0, b = 0, u = 1, paid = 0, unpaid = 0, counted = true }
		end
		local wg = worth > 0 and floor(worth * s.g / n + 0.5) or 0
		local wb = worth > 0 and min(worth - wg, floor(worth * s.b / n + 0.5)) or 0
		for _, t in ipairs({ acc, total.owned }) do
			t.gathered = t.gathered + wg
			t.bought = t.bought + wb
			t.unknown = t.unknown + worth - wg - wb
			if ah then
				if wg ~= 0 then t.gatheredAH = true end
				if wb ~= 0 then t.boughtAH = true end
				if worth - wg - wb ~= 0 then t.unknownAH = true end
			end
			t.paid = t.paid + s.paid
			t.unpaid = t.unpaid + s.unpaid
			if not s.counted then t.boughtN = t.boughtN + s.b end
		end
	end
	-- (`worth`: the cost less what is still bought, shared by count between what disenchanting gives and
	-- what is owned, so the rows always add up.)
	local function Share(all, item, have, dust, worth, ah)
		if dust > 0 then
			local part = have > 0 and floor(worth * dust / (have + dust) + 0.5) or worth
			total.dust = total.dust + part
			total.dustAH = total.dustAH or ah
			worth = worth - part
		end
		Own(all.owned, item, have, worth, ah)
	end
	-- A material's cost into the step's: its amount, what is still bought of it (`b`), and whether the Auction House
	-- prices either. bUnits: how many of the units still bought are the Auction House's (nil: none bought).
	local function Spend(all, item, c, exact, ah, b, bAH, bUnits)
		all.cost = all.cost + c
		all.costOf[item] = (all.costOf[item] or 0) + c
		all.exact = all.exact and exact
		if ah then all.ah, all.costAH[item] = true, true end
		all.toBuy = all.toBuy + b
		if b > 0 then all.buyOf[item] = (all.buyOf[item] or 0) + b end
		if bAH and b > 0 then all.toBuyAH, all.buyAH[item] = true, true end
		if bUnits then all.buyAHUnits[item] = (all.buyAHUnits[item] or 0) + bUnits end
	end
	local unpricedAll, oldAll, seenNone, seenOld = {}, {}, {}, {}
	-- (Units of each item the sums leave out, no price or an old one: Compare weighs routes by them.)
	local unknown = {}
	local function Unknown(item, units)
		if units > 0 then unknown[item] = (unknown[item] or 0) + units end
	end
	-- STILL TO MAKE (owner, 2026-12-18): under Gather It Yourself a part the route's profession makes
	-- (guide.prep: a bolt, a tube, a cured hide) that earlier steps make too few of (its maker gone gray, or
	-- its step comes later) and the solve didn't buy is made, not bought: theirs, then the bags, the rest
	-- st.all.make[item] and plan.toMake, never in Still to Buy nor the owned rows. Its maker's materials
	-- for those runs are what the step takes, counted as a step material is; a part inside it (up to the
	-- solver's PREP_DEPTH) alike. Buy mode never comes here.
	plan.toMake = {}
	local prep = guide.prep or {}
	local makeAt = {}
	local reached = {}    -- items whose maker step is behind (any material: leather too, which is no part)
	local function ToMake(item, depth) return MakerOf(ctx, item, depth) end
	-- Whether a step before this one makes `item`. (Buy mode, and gear only the route makes: any step, as ever.)
	local function Earlier(item)
		if ctx.gather and prep[item] then return reached[item] end
		return made[item]
	end
	local Material
	local unpricedN = 0   -- (materials found with no usable price: a maker's run counting one has no make cost)
	-- (A step can take an item twice, for itself and inside a part: each time's own units are added, never
	-- Sources again on the sum, which would count a vendor's stock twice.)
	local function AddSrc(all, item, src)
		local was = all.src[item]
		if not was then all.src[item] = src return end
		for k, v in pairs(src) do was[k] = (was[k] or 0) + v end
	end
	-- The alt a material is left to (Plan With Alts), as Can.Get answers it, or nil: this character's own, or no alt's.
	local function AltFor(item)
		if not (ctx.gather and ctx.alts and ctx.alts[item] and ns.Can) then return nil end
		local a = ns.Can.Get(guide, item, ctx.skills, ctx.fishing, true, ctx.alts)
		return a.how == "alt" and a or nil
	end
	-- What a step takes of a material: where it comes from, its cost, and what is still bought. alt (AltFor): what is
	-- short of it is that alt's (all.alt): in the step's cost, as a gathered one is, never bought nor missing a price.
	local function Charge(all, item, need, have, gathered, alt)
		if gathered then all.gather[item] = (all.gather[item] or 0) + need - have end
		local dust = not gathered and FromDust(item, need - have) or 0
		local short = need - have - dust
		if gathered or short <= 0 then alt = nil end
		if alt then
			all.alt = all.alt or {}
			local row = all.alt[item]
			if row then
				row.n = row.n + short
			else
				all.alt[item] = { n = short, guid = alt.guid, name = alt.name, kind = alt.kind, spell = alt.spell }
			end
		end
		if ns.Calc and ns.Calc.PlanCost then
			AddSrc(all, item, alt and { bags = have, dust = dust > 0 and dust or nil, alt = short } or Sources(item, need, have, gathered, dust))
		end
		-- (Buy mode, the Fishing Route: a fish the plan catches adds nothing to Total Purchase Cost nor the price
		-- ladder, held or still to catch (DDS-01 rulings 1 and F7, 2026-12-20): the held ones are used, at 0, so the
		-- total and Savings never move with the bags. Its need and have rows stay.)
		if gathered and not ctx.gather then return end
		local c, exact, grade, ah = Next(used, item, need)
		if alt then
			if c then
				all.grade = Worse(all.grade, grade)
				Spend(all, item, c, exact, ah, 0)
			else
				all.exact, all.partial = false, true
			end
			return
		end
		local toBuy = not gathered and need - have - dust > 0
		all.grade = Worse(all.grade, grade)
		if c then
			local b, bAH, bUnits, _ = 0, nil, nil, nil
			if toBuy then b, _, _, bAH, bUnits = Next(bought, item, need - have - dust) end
			if not b then b, all.short = 0, true end
			Spend(all, item, c, exact, ah, b, bAH, bUnits)
			-- (c - b holds an Auction House price when either does: the owned ones may have taken the cheap listings.)
			if not gathered then Share(all, item, have, dust, c - b, ah or bAH) end
		else
			all.exact, all.partial = false, true
			if toBuy then all.short = true end
			if not gathered and need - have > 0 then unpricedN = unpricedN + 1 end
			if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
			Unknown(item, ctx.gather and need - have or need)
		end
	end
	-- (over: what the runs made so far leave of a part, for what takes it next, as the queue counts it: PartsFor.)
	local over = {}
	local function MakePart(all, item, count, depth)
		local id = ToMake(item, depth)
		local m = guide.recipes[id]
		all.make = all.make or {}
		all.make[item] = (all.make[item] or 0) + count
		local row = makeAt[item]
		if not row then
			-- (A maker learned with the profession, src "auto", is known: no Learn row, as RouteData.ToolNeeds has it.)
			row = { item = item, count = 0, spell = id, learn = not ctx.learned[id] and m.src ~= "auto" and LearnOf(m) or nil }
			makeAt[item] = row
			plan.toMake[#plan.toMake + 1] = row
		end
		row.count = row.count + count
		-- (MAKE OR BUY: what making it still buys, its maker's materials not gathered nor in the bags, at
		-- Calc.PlanCost's prices as Still to Buy counts them (a part inside it too); unknown with any unpriced.)
		local toBuy, unpriced, toBuyAH = all.toBuy, unpricedN, all.toBuyAH
		all.toBuyAH = nil
		local take = min(over[item] or 0, count)
		local yield = m.yield or 1
		local runs = math.ceil((count - take) / yield - 1e-9)
		over[item] = (over[item] or 0) - take + runs * yield - (count - take)
		for _, pair in ipairs(m.reagents) do if runs > 0 then Material(all, pair[1], pair[2] * runs, depth + 1) end end
		row.buys = (row.buys or 0) + all.toBuy - toBuy
		row.ah = row.ah or all.toBuyAH
		all.toBuyAH = toBuyAH or all.toBuyAH
		if unpricedN ~= unpriced then row.unpriced = true end
	end
	-- (A maker's material, as the step's own: made by a step first, then the bags, then made, gathered or bought.)
	Material = function(all, item, need, depth)
		if Earlier(item) or reached[item] then
			local take = min(supply[item] or 0, need)
			supply[item] = (supply[item] or 0) - take
			need = need - take
		end
		if need <= 0 then return end
		if haveLeft[item] == nil then haveLeft[item] = Have(item) end
		local have = min(haveLeft[item], need)
		haveLeft[item] = haveLeft[item] - have
		all.need[item] = (all.need[item] or 0) + need
		all.have[item] = (all.have[item] or 0) + have
		if ToMake(item, depth) then
			-- (Owned ones of a part a step of the route makes keep their cost and source, as before.)
			if have > 0 and made[item] then Charge(all, item, have, have, false) end
			if need - have > 0 then MakePart(all, item, need - have, depth) end
			return
		end
		Charge(all, item, need, have, Gathered(ctx, guide, item), AltFor(item))
	end
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if not r then
			st.gap = true
		else
			-- (With Make n More: the step's crafts and its extra ones, for its materials and what it makes.)
			local crafts = (st.crafts or 0) + (st.makeMore and st.makeMore.crafts or 0)
			local per = { mats = {}, cost = 0, exact = true, unpriced = {}, old = {}, grade = nil }
			local all = { cost = 0, exact = true, toBuy = 0, need = {}, have = {}, gather = {}, owned = Owned(), src = {}, costOf = {}, costAH = {},
				buyOf = {}, buyAH = {}, buyAHUnits = {} }
			local seenU, seenO = {}, {}
			for _, pair in ipairs(r.reagents) do
				local item, n = pair[1], pair[2]
				local routeMade = Earlier(item) or nil
				local need = n * crafts
				if routeMade or reached[item] then
					local take = min(supply[item] or 0, need)
					supply[item] = (supply[item] or 0) - take
					need = need - take
				end
				-- (A material something gives, leather, that an earlier step also makes: its units count, and it is
				-- the route's own only when they are all the step takes. The rest is bought or gathered, at its price.)
				routeMade = routeMade or (reached[item] and need <= 0) or nil
				per.mats[#per.mats + 1] = { item, n, routeMade }
				local have = 0
				if need > 0 then
					if haveLeft[item] == nil then haveLeft[item] = Have(item) end
					have = min(haveLeft[item], need)
					haveLeft[item] = haveLeft[item] - have
					all.need[item] = (all.need[item] or 0) + need
					all.have[item] = (all.have[item] or 0) + have
				end
				-- Per craft: what one craft's bought materials cost; a route-made one at its maker
				-- step's own cost of one (PLAN-FINAL C#2), counted once in the totals. Still to Make: no
				-- price of its own per craft (its maker's materials are in all).
				local toMake = ToMake(item, 0)
				if routeMade then
					local m = makerUnit[item]
					if m then
						per.cost = per.cost + m.cost * n
						per.exact = per.exact and m.exact
						per.grade = Worse(per.grade, m.grade)
						per.ah = per.ah or m.ah
					else
						Add(per.unpriced, seenU, item)
					end
				elseif not toMake and not (not ctx.gather and Gathered(ctx, guide, item)) then
					-- (Buy mode: a fish the Fishing Route catches costs nothing a craft, as in the total.)
					local c, exact, grade, ah = PlanCost(item, n)
					per.grade = Worse(per.grade, grade)
					if c then
						per.cost = per.cost + c
						per.ah = per.ah or ah
						per.exact = per.exact and exact
					elseif grade == "old" then
						Add(per.old, seenO, item)
					else
						Add(per.unpriced, seenU, item)
					end
				end
				if need > 0 and toMake then
					if have > 0 and made[item] then Charge(all, item, have, have, false) end
					if need - have > 0 then MakePart(all, item, need - have, 0) end
				elseif need > 0 then
					Charge(all, item, need, have, Gathered(ctx, guide, item), AltFor(item))
				end
			end
			-- What one craft of each tool made first takes (RouteData.ToolNeeds' mats): in the step's
			-- materials in all and its cost, never per craft. A tool bought: its price in the route's
			-- totals, once. A maker taught by a trainer: its fee in the training.
			for _, need in ipairs(st.tools or {}) do
				if need.kind == "make" then
					for _, mat in ipairs(need.mats or {}) do
						local item, n = mat[1], mat[2]
						if haveLeft[item] == nil then haveLeft[item] = Have(item) end
						local have = min(haveLeft[item], n)
						haveLeft[item] = haveLeft[item] - have
						mat[3] = have
						local dust = FromDust(item, n - have)
						all.need[item] = (all.need[item] or 0) + n
						all.have[item] = (all.have[item] or 0) + have
						local c, exact, grade, ah = Next(used, item, n)
						all.grade = Worse(all.grade, grade)
						if c then
							local b, bAH, bUnits, _ = 0, nil, nil, nil
							if n - have - dust > 0 then b, _, _, bAH, bUnits = Next(bought, item, n - have - dust) end
							if not b then b, all.short = 0, true end
							Spend(all, item, c, exact, ah, b, bAH, bUnits)
							Share(all, item, have, dust, c - b, ah or bAH)
						else
							all.exact, all.partial = false, true
							if n - have - dust > 0 then all.short = true end
							if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
							Unknown(item, ctx.gather and n - have or n)
						end
					end
					local l = need.learn
					if l and l.how == "trainer" and not taught[need.spell] then
						taught[need.spell] = true
						total.training = total.training + (l.fee or 0)
					end
				elseif need.kind == "buy" and (need.price or 0) > 0 then
					total.cost = total.cost + need.price
					total.toBuy = total.toBuy + need.price
				end
			end
			if #per.unpriced > 0 or #per.old > 0 then per.exact, all.exact = false, false end
			st.perCraft, st.all = per, all
			-- (Per point: the skill crafts' share only, never the Make n More crafts made for later steps.)
			local share = crafts > 0 and (st.crafts or 0) / crafts or 1
			st.perPoint = (st.to > st.from and all.exact ~= nil) and floor(all.cost * share / (st.to - st.from) + 0.5) or nil
			st.sure = Guide.Sure(r, st.from, st.to)
			st.other = not (st.sure or st.keep or ctx.gather or all.partial) and SureCraft(ctx, st) or nil
			st.station = r.focus
			if not ctx.learned[st.spell] and r.src ~= "auto" then st.learn = LearnOf(r) end
			local gate = {}
			local rank = Guide.PastCap(guide, st.from, ctx.skill, ctx.cap)
			-- (A quest rank keeps its quest: the card names it, Quest First: Triage.)
			if rank then
				gate.rank = { name = rank.name, fee = rank.fee, paid = rank.paid, npcs = rank.npcs, kind = rank.kind, cap = rank.cap,
					quest = rank.quest, questName = rank.questName, skill = rank.skill, level = rank.level, item = rank.item }
			end
			if r.level and ctx.level and ctx.level < r.level then gate.level = r.level end
			-- (A specialization only when it isn't held: a learned spec recipe needs no warning.)
			if r.spec and not (ns.RouteSpecs and ns.RouteSpecs.HoldsFor(r)) then gate.spec = r.spec end
			st.gate = next(gate) and gate or nil
			st.limited = (r.limited and not ctx.learned[st.spell]) or nil
			if r.makes then
				reached[r.makes] = true
				local count = crafts * (r.yield or 1)
				supply[r.makes] = (supply[r.makes] or 0) + count
				-- (What one costs, made here: the step's materials over what it makes. Not with a
				-- material unpriced: a part sum is no cost.)
				if count > 0 and not all.partial and #per.unpriced == 0 and #per.old == 0 and not makerUnit[r.makes] then
					makerUnit[r.makes] = { cost = all.cost / count, exact = all.exact, grade = all.grade or per.grade, ah = all.ah }
				end
			end
			total.cost = total.cost + all.cost
			total.toBuy = total.toBuy + all.toBuy
			total.exact = total.exact and all.exact
			total.ah, total.toBuyAH = total.ah or all.ah, total.toBuyAH or all.toBuyAH
		end
	end
	-- MAKE OR BUY (owner, 2026-12-18: "there should be a notification", "let the player choose"): a Still to
	-- Make part whose finished price is under what making it still buys, both priced (Calc.PlanCost, the
	-- page's prices): row.buy, row.make (copper, the route's whole count) and row.dearer. The page says so
	-- with Buy Instead / Make until answered (Can.PartBuy). row.ah: the Auction House prices either of the two.
	for _, row in ipairs(plan.toMake) do
		local buy, _, _, ah = PlanCost(row.item, row.count)
		row.buy, row.ah = buy, row.ah or ah
		row.make = not row.unpriced and row.buys or nil
		row.dearer = (buy and row.make and buy < row.make) or nil
		row.buys, row.unpriced = nil, nil
	end
	-- What a quest rank asks the player to bring (Clamlette Surprise: 12 Giant Egg, 10 Zesty Clam Meat,
	-- 20 Alterac Swiss): what is still bought after the bags, priced as the steps' materials, in the
	-- route's training (learning the rank costs it). plan.bring[row] = { { item, need, have, cost } }.
	plan.bring = {}
	for _, row in ipairs(plan.ranks or {}) do
		if type(row.rank.bring) == "table" then
			local list = {}
			for _, pair in ipairs(row.rank.bring) do
				local item, n = pair[1], pair[2]
				if haveLeft[item] == nil then haveLeft[item] = Have(item) end
				local have = min(haveLeft[item], n)
				haveLeft[item] = haveLeft[item] - have
				local c, ah = 0, nil
				if n - have > 0 then
					local exact, grade
					c, exact, grade, ah = Next(bought, item, n - have)
					if not c then
						if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
						Unknown(item, n - have)
					elseif not exact then
						total.exact = false
					end
				end
				if c then total.training = total.training + c end
				total.trainingAH = total.trainingAH or ah
				list[#list + 1] = { item = item, need = n, have = have, cost = c, ah = ah }
			end
			plan.bring[row] = list
		end
	end
	-- (Each item counted once, whichever steps it is missing a price in.)
	total.unpriced = #unpricedAll
	total.unpricedItems, total.oldItems, total.unknown = unpricedAll, oldAll, unknown
	total.old = #oldAll
	-- (Nothing to cost is no exact amount: a route without steps never reads "Exact".)
	if total.unpriced > 0 or total.old > 0 or not plan.steps[1] then total.exact = false end
	for _, stop in ipairs(plan.visits) do
		if not stop.pattern then total.training = total.training + (stop.fee or 0) end
	end
	for _, row in ipairs(plan.ranks) do
		if row.rank.kind == "trainer" or row.rank.kind == "book" then total.training = total.training + (row.rank.fee or 0) end
	end
	-- (The patterns and formulas the route buys, a step's or a tool maker's, each once: Patterns to N.
	-- One already in the bags, the bank or the mail is learned, not bought: not counted. Its row says
	-- Learn Pattern or Take It From Bank/Mail, RoutePage.lua's LearnRows.)
	total.patterns = 0
	local patterns = {}
	local function Pattern(learn, spell)
		if learn and learn.how ~= "trainer" and (learn.fee or 0) > 0 and spell and not patterns[spell]
			and not (learn.item and Have(learn.item) > 0) then
			patterns[spell] = true
			total.patterns = total.patterns + learn.fee
		end
	end
	for _, st in ipairs(plan.steps) do
		Pattern(st.learn, st.spell)
		for _, need in ipairs(st.tools or {}) do Pattern(need.learn, need.spell) end
	end
	plan.total = total
end

-- USE DISENCHANTS. Whether `line`'s failed solves leave it alone (Blocked, below).
local LeftAlone

-- What the disenchants Enchanting's route counts hang on, or nil (off, or another line): each gear
-- profession's kept route and live skill, and the bag gear. A kept plan dressed with another key is
-- dressed again (Route.Get), never solved again.
function Route.DustKey(line)
	local X = ns.RouteExtras
	if line ~= ENCHANTING or Get("routeDisenchant") ~= true or not (X and X.DustSupply) then return nil end
	local DE, skills = ns.Disenchant, Skills()
	local parts = { DE and DE.Version and DE.Version() or 0 }
	for _, other in ipairs(X.GEAR_LINES) do
		if skills[other] then
			local k = kept[other]
			parts[#parts + 1] = other .. (k and "=" .. k.at or LeftAlone(other) and "x" or "-") .. ":" .. ((Route.SkillOf(other)) or 0)
		end
	end
	return table.concat(parts, "|")
end

-- The gear professions whose route isn't worked out yet (one that can't be is left out): { line }, or nil.
function Route.DustWaits()
	local out
	local skills = Skills()
	for _, line in ipairs(ns.RouteExtras.GEAR_LINES) do
		if skills[line] and not kept[line] and not LeftAlone(line) then
			out = out or {}
			out[#out + 1] = line
		end
	end
	return out
end

-- The rank rows: where each pending rank stands, the trainer visit it rides, and gates.
local function RankRows(ctx, steps, visits)
	local guide, out = ctx.guide, {}
	local capped = Guide.CapRank(guide, ctx.skill, ctx.cap)
	for _, p in ipairs(Guide.PendingRanks(guide, ctx.cap, steps)) do
		local stop = Guide.RankVisit(p, visits, ctx.level, ctx.cap)
		out[#out + 1] = { rank = p.rank, before = stop and stop.before or p.before, at = stop and stop.skill or p.at,
			capped = p.rank == capped or nil, levelShort = Guide.LevelShort(p.rank, ctx.skill, ctx.level), visit = stop }
	end
	return out
end

-- The plan from a solve's shown steps.
-- 5.2.0 (Professionally Lost's GuideTab "Keep N for X" and "N for skill-ups"): a step whose crafts
-- make what later steps use keeps that many for them (st.keep = { count, spells }), and when its
-- crafts are more than its skill range takes, says how many of them give points (st.ups).
function Route.Keep(guide, steps)
	for i, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		local item = r and r.makes
		if item and (st.crafts or 0) > 0 then
			local need, spells, seen = 0, {}, {}
			for j = i + 1, #steps do
				local later = steps[j]
				local lr = later.spell and later.spell ~= st.spell and guide.recipes[later.spell]
				for _, pair in ipairs(lr and lr.reagents or {}) do
					if pair[1] == item then
						need = need + pair[2] * (later.crafts or 0)
						if not seen[later.spell] then seen[later.spell] = true spells[#spells + 1] = later.spell end
					end
				end
			end
			local made = st.crafts * (r.yield or 1)
			if need > 0 then
				st.keep = { count = math.min(made, need), need = need, spells = spells }
				local ok, ups = pcall(Guide.Crafts, r, st.from, st.to)
				if ok and type(ups) == "number" and ups ~= huge and ups < st.crafts then st.ups = ups end
			end
		end
	end
end

-- The marks on steps the solve's own filter refuses (routes research B4, 2026-12-16): RouteSolver's
-- gap-fill plans such a recipe where nothing allowed gives the points (a trainer filler, a true gap).
-- st.needs = { items = { { item, line, need, why, text } }, text }: under Gather It Yourself, the
-- materials the character can't get (Can.lua), each with the page's reason ("Needs Herbalism 70");
-- st.gapfill: refused for another reason (its recipe isn't to be had now). Never unmarked.
local function Mark(ctx, plan)
	local guide, allow, Can = ctx.guide, ctx.allow, ns.Can
	for _, st in ipairs(plan.steps or {}) do
		st.needs, st.gapfill = nil, nil
		local r = st.spell and guide.recipes[st.spell]
		if r and allow and not allow(st.spell, r) then
			local items = {}
			if ctx.gather and Can then
				for _, pair in ipairs(r.reagents or {}) do
					local a = Can.Get(guide, pair[1], ctx.skills, ctx.fishing, true, ctx.alts)
					if not a.ok then
						items[#items + 1] = { item = pair[1], line = a.line, need = a.need, why = a.why, text = Can.Reason(a) }
					end
				end
			end
			if items[1] then
				st.needs = { items = items, text = items[1].text }
			else
				st.gapfill = true
			end
		end
	end
end

-- What hangs on the owned materials, worked out again on every bag, bank or mail read (Store.version;
-- Route.Get calls it on a kept plan): the no-step list or Craft From Bags, each step's have and Still
-- to Buy (Dress), and Gather It Yourself's side crafts and supplements.
local function DressOwned(ctx, plan)
	local steps = plan.steps
	-- (No step to do from the skill: the learned recipes that still give points. Else Craft From Bags.)
	if not (steps[1] and steps[1].spell) then
		plan.fallbacks, plan.bags = Fallbacks(ctx), nil
	else
		plan.fallbacks, plan.bags = nil, BagCrafts(ctx, plan)
	end
	Dress(ctx, plan)
	Mark(ctx, plan)
	if Route.Check then Route.Check(ctx.line, plan) end
	-- Side crafts and supplements (RouteExtras.lua), with what every route still needs: the other
	-- kept routes' and this one's.
	local X = ns.RouteExtras
	-- (The Fishing Route in Buy mode, Fishing known: Cooking's fish rows. Under Gather It Yourself
	-- X.Dress does it.)
	if X and X.Fish and not ctx.gather and Route.FishingRank() then X.Fish(ctx, plan) end
	if X and X.Dress and ctx.gather then
		for _, st in ipairs(steps) do st.side, st.supplements = nil, nil end
		local needs = {}
		for item, e in pairs(Route.Needs(true, ctx.line)) do needs[item] = e.need end
		for _, st in ipairs(steps) do
			for item, n in pairs(st.all and st.all.need or {}) do needs[item] = (needs[item] or 0) + n end
		end
		X.Dress(ctx, plan, Have, needs)
	end
end

-- fn(...) with `bought` as the guide's bought parts (read there by MakeMore, MakerOf and Guide.TrainStops), then
-- the guide's own put back, after an error too. A guide is one table for all solves of its profession: the list
-- in it is the last solve's, under way or dropped, so a kept plan is always read with its own (plan.bought) and
-- a running solve finds its list as it left it. fn never pauses: Lua 5.1 can't yield inside a pcall.
local function WithBought(guide, bought, fn, ...)
	local was = guide.bought
	guide.bought = bought
	local ok, got = pcall(fn, ...)
	guide.bought = was
	if not ok then error(got, 0) end
	return got
end

-- plan.better and plan.offer, from the routes Make keeps beside the plan (plan.others: each its steps and
-- `bought` parts). What one costs in all, its training and patterns with it (a route cheaper in materials can
-- cost more to learn), as the page's Total Purchase Cost says it: under Gather It Yourself what is still bought,
-- else every material. That follows the owned materials, so it is worked out again whenever they are read
-- (Route.Get), never solved again.
-- Prices not known (director decision 2; DDS-04 track 3 ruling and DDS-01's of 2026-12-20): K, a route's sum on the
-- known prices, leaves out the units of materials with no price or an old one, and the patterns with no price at all
-- (no fee, no currency, no vendor price, none held: what RoutePage's UnpricedPatterns names). Each such purchase costs
-- >= 0. The other route with a material it lacks a price for, or a pattern with no price the shown route doesn't buy:
-- no claim and no Switch, as before (j-2: a shared material with no price is no offer, test_route_offer). The same
-- patterns with no price in both and no material lacking one: they cancel, K(shown) - K(other) exact (plan.better, as
-- j-2). The shown route lacking more (its own patterns, any material): K(shown) - K(other) is a lower bound
-- (plan.least, "Saves at Least"), never plan.better. Patterns priced in a currency are no
-- unknown gold: outside K on both sides, named beside the amount where the routes differ (costs, spares), never
-- converted. `bought`: the spells an offer buys at the Auction House, priced by the offer (its price), not counted.
-- Returns the unknowns, those patterns' words (the lowest amount of any seller) and their learn, both by spell.
local function Unknowns(p, bought)
	local Vendor = ns.Calc and ns.Calc.Vendor
	local out, words, learns, seen = {}, {}, {}, {}
	for _, spell in ipairs(bought or {}) do seen[spell] = true end
	local function Add(learn, spell)   -- luacheck: ignore 431/Add
		if learn and spell and not seen[spell] and learn.how ~= "trainer" and learn.item and learn.fee == nil then
			seen[spell] = true
			if Have(learn.item) > 0 then return end
			if learn.words then
				words[spell], learns[spell] = learn.words, learn
			elseif not (Vendor and Vendor(learn.item)) then
				out["s" .. spell] = 1
			end
		end
	end
	for _, st in ipairs(p.steps or {}) do
		Add(st.learn, st.spell)
		for _, need in ipairs(st.tools or {}) do Add(need.learn, need.spell) end
	end
	for item, n in pairs(p.total and p.total.unknown or {}) do out["i" .. item] = n end
	return out, words, learns
end
-- "exact": `other` lacks the same patterns' prices as `mine` and `mine` no material's; "least": `mine` lacks more; nil:
-- `other` lacks a material's price, or a pattern's `mine` has.
local function Within(mine, other)
	for k in pairs(other) do
		if k:sub(1, 1) == "i" or not mine[k] then return nil end
	end
	for k in pairs(mine) do
		if not other[k] then return "least" end
	end
	return "exact"
end
-- The currency words (or the learns) only `other` buys (costs) and only `mine` buys (spares), in spell order; nil when none.
local function Differ(mine, other)
	local function Only(a, b)
		local spells = {}
		for spell in pairs(a) do if not b[spell] then spells[#spells + 1] = spell end end
		if not spells[1] then return nil end
		table.sort(spells)
		local out = {}
		for i, spell in ipairs(spells) do out[i] = a[spell] end
		return out
	end
	return Only(other, mine), Only(mine, other)
end

local function Compare(ctx, plan, pause)
	local guide, others = ctx.guide, plan.others
	plan.better, plan.least, plan.offer = nil, nil, nil
	local function Known(total)
		return (ctx.gather and total.toBuy or total.cost) + total.training + total.patterns
	end
	-- (An Auction House price in that amount. A saving is called an estimate when either route's is.)
	local function ByAH(total)
		if total.trainingAH then return true end
		if ctx.gather then return total.toBuyAH end
		return total.ah
	end
	local mine, words, learns = Unknowns(plan)
	local function Cost(other, bought)
		if pause then pause() end
		WithBought(guide, other.bought, Dress, ctx, other)
		local u, w, l = Unknowns(other, bought)
		local how = Within(mine, u)
		if not how then return nil end
		return Known(other.total), how, u, w, l
	end
	local now = Known(plan.total)
	if others.alt then
		local cost, how, u, w, l = Cost(others.alt)
		if cost and cost < now then
			local claim = { saves = now - cost, ah = ByAH(plan.total) or ByAH(others.alt.total) }
			claim.costs, claim.spares = Differ(words, w)
			claim.costsOf, claim.sparesOf = Differ(learns, l)
			if how == "exact" then plan.better = claim else plan.least = claim end
			now, mine, words, learns = cost, u, w, l
		end
	end
	local offer = others.offer
	if offer then
		local cost, how, _, w, l = Cost(offer, offer.spells)
		local saves = cost and now - cost - offer.price
		if saves and saves > 0 and saves >= now * Route.BETTER_BY then
			plan.offer = { saves = saves, price = offer.price, spells = offer.spells, least = how == "least" or nil }
			plan.offer.costs, plan.offer.spares = Differ(words, w)
			plan.offer.costsOf, plan.offer.sparesOf = Differ(learns, l)
		end
	end
end

local function Make(ctx, shown, alt, altBought, offer, pause)
	local guide = ctx.guide
	local steps, target = {}, ctx.skill
	for _, st in ipairs(shown) do
		if st.to > ctx.skill then
			local from = max(st.from, ctx.skill)
			local copy = { spell = st.spell, from = from, to = st.to, crafts = st.crafts, locked = st.locked, ors = st.ors,
				fallback = st.fallback, cause = st.cause }
			local r = st.spell and guide.recipes[st.spell]
			if r and from ~= st.from then copy.crafts = Guide.Crafts(r, from, st.to) end
			if copy.crafts == huge then copy.crafts = 0 end
			steps[#steps + 1] = copy
			target = max(target, st.to)
		end
	end
	-- (Points no allowed recipe gives, up to the top: one gap row, "No Recipe Gives Skill Here".)
	if target < Route.TOP and (steps[1] or ctx.skill < Route.TOP) then
		steps[#steps + 1] = { from = target, to = Route.TOP, crafts = 0, gap = true }
	end
	Route.Keep(guide, steps)
	local visits = Guide.TrainStops(guide, steps, ctx.learned, ctx.skill, ctx.held)
	local plan = { line = ctx.line, skill = ctx.skill, cap = ctx.cap, target = target, mode = ctx.gather and "gather" or "buy",
		solvedAt = GetTime and GetTime() or 0, steps = steps, visits = visits, ranks = RankRows(ctx, steps, visits),
		bought = guide.bought }
	DressOwned(ctx, plan)
	local function Other(list, buys)
		local other = { steps = {}, target = target, ranks = plan.ranks, bought = buys }
		for _, st in ipairs(list) do
			if st.to > ctx.skill then
				other.steps[#other.steps + 1] = { spell = st.spell, from = max(st.from, ctx.skill), to = st.to, crafts = st.crafts,
					ors = st.ors }
			end
		end
		other.visits = WithBought(guide, buys, Guide.TrainStops, guide, other.steps, ctx.learned, ctx.skill, ctx.held)
		return other
	end
	plan.others = { alt = alt and Other(alt, altBought) or nil, offer = offer and Other(offer.steps, offer.bought) or nil }
	if offer then plan.others.offer.price, plan.others.offer.spells = offer.price, offer.spells end
	Compare(ctx, plan, pause)
	return plan
end

-- Solves and keeps `line`'s route (`pause`: called between slices). The kept route is saved.
local function Run(line, ctx, pause)
	local shown, alt, take, altBought, offer = Solve(ctx, pause)
	local plan = Make(ctx, shown, alt, altBought, offer, pause)
	if take then
		local t = ns.RouteSourcing.Saved(line, true)
		if t then
			t.committed = type(t.committed) == "table" and t.committed or {}
			t.committed[SettingsKey(ctx)] = { steps = Freeze(shown), skill = ctx.skill, owned = ctx.ownedKey }
		end
	end
	kept[line] = { key = ctx.key, plan = plan, alt = alt, ctx = ctx, dressed = ctx.version,
		at = Route.version }
	failed[line] = nil
	if visit then visit[line] = nil end
	moved = moved + 1
	Route.version = Route.version + 1
	return plan
end

-- ---------------------------------------------------------------------------------------------
-- Solves spread over frames (bounded: the driver stops when the solve ends)
-- ---------------------------------------------------------------------------------------------

local function Now()
	local f = rawget(_G, "debugprofilestop")
	if type(f) == "function" then return f() end
	return os.clock() * 1000
end

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

local function Report(err)
	if geterrorhandler then geterrorhandler()(err) end
end

-- FAILED SOLVES. A line whose solve fails is tried MAX_FAILS times, by the list and the page together, then
-- left alone until something its route hangs on moves (its Stamp: the skill, a setting, prices, the data).
-- Not the bags: every change there would try a broken solve again. Nor SKILL_LINES_CHANGED by itself: what it
-- changes (a skill, a cap, the professions: Character.version) is in the Stamp. Route.Solve never asks this.
local function Stamp(line)
	local skill, cap = Route.SkillOf(line)
	local Calc, RD, TF, Ch = ns.Calc, ns.RouteData, ns.TrainerFacts, ns.Character
	return skill or -1, cap or 0, retries, Calc and Calc.version or 0, RD and RD.version or 0,
		TF and TF.version or 0, Ch and Ch.version or 0, ns.HasData ~= nil and ns.HasData()
end

-- (Compared value by value: the list asks on every row it paints, so nothing is made for it.)
local function Same(f, skill, cap, retry, calc, data, facts, who, here)
	return f[1] == skill and f[2] == cap and f[3] == retry and f[4] == calc and f[5] == data
		and f[6] == facts and f[7] == who and f[8] == here
end

-- passive: not a page's solve (the list's or the bank's). Those are forgiven when a bank visit begins or ends (WarmAll).
local function Note(line, stamp, none, passive)
	local f = failed[line]
	if not (f and Same(f, unpack(stamp, 1, 8))) then
		f = { n = 0, unpack(stamp, 1, 8) }
		failed[line] = f
	end
	if none then f.none = true else f.n = f.n + 1 end
	if passive and not none then f.passive = (f.passive or 0) + 1 end
	-- (At the bank they count whatever moved between them: Lacks.)
	if visit and not none then visit[line] = (visit[line] or 0) + 1 end
end

-- A word that differs once a route may be another one: a route worked out, a specialization picked, a setting, an answer,
-- prices, the data or the professions changed. Not for a skill gained nor for what is owned. (Modules/Stage.lua compares it
-- while it moves.)
function Route.Changes()
	local Calc, RD, TF = ns.Calc, ns.RouteData, ns.TrainerFacts
	return table.concat({ moved, retries, Calc and Calc.version or 0, RD and RD.version or 0, TF and TF.version or 0,
		LinesKey(Skills()) }, "|")
end

-- Whether `line` is left alone for now. list: the list asks (no route at all counts too).
local function Blocked(line, list)
	local f = failed[line]
	if not f or not (f.n >= MAX_FAILS or list and f.none) then return false end
	return Same(f, Stamp(line))
end

LeftAlone = function(line) return Blocked(line, true) end

local driver
local told            -- a page asked in a fight ("combat"): drawn again when it ends
local Continue
local warming, WarmNext   -- Route.WarmAll: every profession's route is wanted
local function Finish()
	if driver then driver:SetScript("OnUpdate", nil) end
	job = nil
	if ns.ChangedSoon then ns.ChangedSoon() elseif ns.Changed then ns.Changed() end
	Continue()
	if ns.Stage then ns.Stage.Changed() end
end

local function Step()
	if not job then
		if driver then driver:SetScript("OnUpdate", nil) end
		return
	end
	-- (Never in a fight: the driver stops, and PLAYER_REGEN_ENABLED starts it again. A page that said the route is
	-- on its way is drawn again, once: asked now, it says after the fight, and is told again when it ends.)
	if InCombatLockdown and InCombatLockdown() then
		driver:SetScript("OnUpdate", nil)
		if ns.ChangedSoon then ns.ChangedSoon() elseif ns.Changed then ns.Changed() end
		return
	end
	local began = Now()
	repeat
		local ok, err = coroutine.resume(job.co)
		if not ok then
			Note(job.line, job.stamp, nil, job.passive)
			Finish()
			Report(err)
			return
		end
		if coroutine.status(job.co) == "dead" then
			Finish()
			return
		end
	until Now() - began >= Route.SLICE_MS
end

-- (passive: started for the list, Route.Warm, not for a page that asks.)
local function Start(line, ctx, passive)
	local Sim = ns.Sim
	if job and job.line == line and job.key == ctx.key then
		-- (A tour's sample: a solve a fight stopped goes on at the next ask, not at the fight's end.)
		if Sim and Sim.In() then driver:SetScript("OnUpdate", Sim.Bind(Step)) end
		return
	end
	-- (A page's ask takes the place of the list's solve: that line goes on after it.)
	if job and job.passive and job.line ~= line and not wanted then wanted = job.line end
	if wanted == line then wanted = nil end
	job = { line = line, key = ctx.key, passive = passive, stamp = { Stamp(line) },
		co = coroutine.create(function() Run(line, ctx, coroutine.yield) end) }
	if not driver then driver = CreateFrame("Frame") end
	driver:SetScript("OnUpdate", Sim and Sim.Bind(Step) or Step)
end

-- Starts `line`'s solve, Enchanting's first while Plan for Enchanting waits on it. Enchanting's left alone
-- (Blocked): the line is solved without its needs.
local function Launch(line, ctx, passive)
	if ctx.enchantCold and not Blocked(ENCHANTING) then
		local stamp = { Stamp(ENCHANTING) }
		local ok, first = pcall(Context, ENCHANTING)
		if not ok then
			Note(ENCHANTING, stamp, nil, passive)
			Report(first)
		elseif first then
			Start(ENCHANTING, first, passive)
			if passive then wanted = line end
			return
		end
	end
	Start(line, ctx, passive)
end

-- The list's solve of `line` (nothing running, out of a fight). An error here counts and is said too.
local function Begin(line)
	local stamp = { Stamp(line) }
	local ok, ctx = pcall(Context, line)
	if not ok then
		Note(line, stamp, nil, true)
		Report(ctx)
	elseif not ctx then
		Note(line, stamp, true)
	else
		Launch(line, ctx, true)
	end
end

-- The line the list still wants, once nothing runs (a solve's end, a fight's end): on the same driver. Then those
-- Route.WarmAll still wants.
function Continue()
	local line = wanted
	if job or not (line or warming) or Fighting() then return end
	wanted = nil
	if line and not kept[line] and not Blocked(line, true) then Begin(line) end
	if warming then WarmNext() end
end

-- USE DISENCHANTS, the page asks for Enchanting's route: the gear professions' routes it counts on are
-- worked out too, one at a time after it, when missing or out of date (as Route.Warm: never in a fight
-- nor over a running solve). No loop: they hang on what Enchanting needs, which no disenchant moves.
local function WarmGear()
	if job or Fighting() then return end
	local skills = Skills()
	for _, line in ipairs(ns.RouteExtras.GEAR_LINES) do
		if skills[line] and not Blocked(line, true) then
			local k = kept[line]
			if not k then return Begin(line) end
			local ok, ctx = pcall(Context, line)
			if ok and ctx and k.key ~= ctx.key then return Launch(line, ctx, true) end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------------------------

-- `line`'s route: plan, or nil and why ("noline", "nodata", "combat", "solving", "stale" (cached
-- only)). With `cachedOnly` (tooltips, the list's mark, the queue) nothing is ever solved: the kept
-- plan of that line, with plan.stale set when it no longer fits (a skill point, a price, a recipe
-- learned since), and a solve left for the next page that asks. Its readers follow progress by the
-- live skill (Route.Step, Route.Needs), so a skill-up never silences them. Without it, a
-- plan that no longer fits is solved again over the next frames; the old one comes back meanwhile
-- with plan.stale set (nil, "solving" when there is none).
-- A line left alone after its solves failed (Blocked): the last plan, not marked stale, or nil; why is
-- "failed".
function Route.Get(line, cachedOnly)
	local k = kept[line]
	-- (A cache-only ask with nothing kept: nil at once, without building the context. The recipe
	-- list asks on every row it paints.)
	if cachedOnly and not k then return nil, "stale" end
	local ctx, why = Context(line)
	if not ctx then return nil, why end
	-- (The bags, bank or mail read again since the kept plan was dressed (Store.version, bumped only
	-- by a read that changed something): its have, Still to Buy and Craft From Bags follow, without
	-- a solve. Plan From Bags also changes the key below: a new solve follows.)
	local offered = k and (k.plan.better or k.plan.least) and true or nil
	if k and (k.dressed ~= ctx.version or k.plan.dustKey ~= Route.DustKey(line)) then
		k.dressed = ctx.version
		-- (By its own bought parts, whatever solve runs or was dropped since.)
		WithBought(k.ctx.guide, k.plan.bought, function()
			DressOwned(k.ctx, k.plan)
			Compare(k.ctx, k.plan)
		end)
		Route.version = Route.version + 1
	end
	if k and k.key == ctx.key then
		k.plan.stale, k.plan.held = nil, nil
		if k.unsaid then
			k.unsaid = nil
			WithBought(k.ctx.guide, k.plan.bought, Compare, k.ctx, k.plan)
		end
		if k.plan.dustKey and not cachedOnly then WarmGear() end
		return k.plan
	end
	-- (What the other routes save was worked out for another skill, price or recipe: not said until a solve, or
	-- until the plan fits again.)
	if k then
		if not k.unsaid then k.plan.held = offered end
		k.unsaid, k.plan.better, k.plan.least, k.plan.offer = true, nil, nil, nil
	end
	if cachedOnly then
		if k then
			k.plan.stale = true
			return k.plan, "stale"
		end
		return nil, "stale"
	end
	-- (Never "Updating the route..." for a solve that isn't coming. The page has no words of its own for
	-- "failed": with nothing kept it says No route for this profession.)
	if Blocked(line) then
		-- (Nor the route a Switch took, then: what is shown is all there is, and can be queued.)
		if k then k.plan.stale, k.plan.switched, k.plan.held = nil, nil, nil end
		return k and k.plan or nil, "failed"
	end
	if InCombatLockdown and InCombatLockdown() then
		if k then k.plan.stale = true end
		told = true
		return k and k.plan or nil, "combat"
	end
	-- (Plan for Enchanting, cold: Enchanting's route first, over the next frames as any solve; its
	-- end draws the page again (Finish), and this line's is solved then with Enchanting's needs.)
	Launch(line, ctx)
	if k then
		k.plan.stale = true
		return k.plan, "solving"
	end
	return nil, "solving"
end

-- `line`'s kept solve, read only: { plan, ctx (guide, learned, skill...) } or nil. (RouteExtras:
-- the trip's other routes, the gear made for Enchanting.)
function Route.Kept(line)
	local k = kept[line]
	return k and k.plan and k.ctx and { plan = k.plan, ctx = k.ctx } or nil
end

-- The lines with a kept solve, in order (never starts one).
function Route.KeptLines()
	local out = {}
	for line in pairs(kept) do out[#out + 1] = line end
	table.sort(out)
	return out
end

-- What Enchanting's kept route still needs that `line`'s crafts could disenchant into:
-- { [item] = n } or nil (Plan for Enchanting off, no Enchanting, nothing kept, `line` Enchanting).
function Route.EnchantWants(line)
	local needs = EnchantNeeds(line, Skills())
	return needs
end

-- Solves `line` now, in one go (a click that needs the answer at once, and the tests).
function Route.Solve(line)
	local ctx, why = Context(line)
	if not ctx then return nil, why end
	if job and job.line == line then
		job = nil
		if driver then driver:SetScript("OnUpdate", nil) end
	end
	-- (Plan for Enchanting, cold: Enchanting's route first, in the same go.)
	local warm = ctx.enchantCold and Context(ENCHANTING)
	if warm then
		Run(ENCHANTING, warm)
		ctx = Context(line) or ctx
	end
	return Run(line, ctx)
end

-- (A kept plan can be from before Ignore Camping Crafts went on: those steps are never named or
-- offered, though the plan is solved again only when its page asks.)
local function Ignored(spell) return ns.Ignore ~= nil and ns.Ignore.Craft(spell) end

-- The current step of `line`'s kept route (cached only), or nil.
-- 5.2.0 (Professionally Lost's UI/CraftRows.lua: "faint for later steps"): the recipes of the route's
-- steps after the current one, spell -> true. The kept plan only, never a solve.
function Route.Later(line)
	local plan = Route.Get(line, true)
	local out = {}
	if not plan then return out end
	local skill = max(plan.skill or 0, (Route.SkillOf(line)) or 0)
	local current
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > skill then
			if current and st.spell ~= current and not Ignored(st.spell) then out[st.spell] = true end
			current = current or st.spell
		end
	end
	return out
end

-- The list's route mark with nothing kept yet: start the route's solve, out of a fight. It runs over the
-- next frames as on the Route tab and redraws when done (Finish). Asked on every row painted, so all that
-- says no comes before Context. It never takes a running solve's place: the line is remembered and goes on
-- after it (Continue). A line is done once it is kept, not once it was started.
-- (5.0.1 marked the best recipe in every list from the start; 5.2.0's mark waited for the Route tab.)
function Route.Warm(line)
	if not line or kept[line] then return end
	if job or Fighting() then
		if not job or job.line ~= line then wanted = line end
		return
	end
	if not Blocked(line, true) then Begin(line) end
end

-- EVERY ROUTE AT ONCE (Modules/Stage.lua, at the bank). The character's professions with recipes, in order.
local function OwnLines()
	local out, Ch = {}, ns.Character
	local skills = Skills()
	for line in pairs(skills) do
		if not ns.LINES or ns.LINES[line] then out[#out + 1] = line end
	end
	if Ch and not skills[POISONS] and Ch.Has(POISONS) then out[#out + 1] = POISONS end
	-- (Enchanting first: under Plan for Enchanting the others hang on what its route needs.)
	table.sort(out, function(a, b)
		if (a == ENCHANTING) ~= (b == ENCHANTING) then return a == ENCHANTING end
		return a < b
	end)
	return out
end

-- Whether `line`'s kept route is what a solve now would start from: all of its key the same (Context's ctx.rest), but for a
-- plain skill gain, which its readers follow by the live skill.
local function Fresh(line)
	local k = kept[line]
	if not k then return false end
	-- (Asked first: the plan dressed for what is owned now. A step it can't do any more takes its key away: Route.Check.)
	Route.Get(line, true)
	local now = k.key and Context(line)
	return now and now.rest == k.ctx.rest and now.skill >= k.ctx.skill or false
end

-- What `line`'s route lacks: "solving" (to be worked out: none kept, or one that isn't Fresh), "failed" (left alone after
-- its solves failed, or failed for this visit), or nil: it has one, or there is none to have.
local function Lacks(line)
	if visit and (visit[line] or 0) >= MAX_FAILS then return "failed" end
	if Fresh(line) then return nil end
	if not Blocked(line, true) then return "solving" end
	return (kept[line] or not failed[line].none) and "failed" or nil
end

-- The first line that lacks its route is started; the others follow as each ends (Continue). This ends: a line that can't
-- start counts as failed at its second try, and one still not Fresh after MOST_SOLVES in one go is left alone as a failed one.
local MOST_SOLVES = 5
function WarmNext()
	for _ = 1, MAX_FAILS do
		for _, line in ipairs(OwnLines()) do
			if job or Fighting() then return end
			if Lacks(line) == "solving" then
				warming[line] = (warming[line] or 0) + 1
				if warming[line] > MOST_SOLVES then visit[line] = MAX_FAILS else Begin(line) end
			end
		end
	end
	if not job then warming = nil end
end

-- Works out every route that Route.Ready waits for, one at a time, as Route.Warm does one. false: no further one is
-- started (the one under way ends), and the visit is over: what failed in it may be tried again at the next. The failures
-- of pages' own solves stay counted: a line they blocked stays blocked.
function Route.WarmAll(on)
	if on == false then
		warming, visit = nil, nil
		for line, f in pairs(failed) do
			f.n, f.passive = f.n - (f.passive or 0), nil
			if f.n < 1 and not f.none then failed[line] = nil end
		end
		return
	end
	warming, visit = warming or {}, visit or {}
	WarmNext()
end

-- Whether an empty professions list means none is learned, and not that the game hasn't given it yet. All of these:
-- - no profession is saved for this character (an empty list never removes one: Character.Reconcile, Store.SaveGathering);
-- - the game's skill list has a learned skill in it (weapons, defense, languages; a header is none);
-- - no profession is in that list.
-- C_SkillInfo as Blizzard's Skills tab reads it (SkillInfoDocumentation.lua; Camelot/SkillsFrame.lua:153,
-- PaperDollFrameStats.lua:710); what it answers before its data is there is in no file. A rank under 1 isn't learned.
-- Without an answer: false. (Not Poisons: it is never in the professions list.)
local function NoProfessions()
	local ok, none = pcall(function()
		local S, c = C_SkillInfo, Char()
		if not (S and c) then return false end
		for _, saved in ipairs({ c.prof or {}, c.gather or {} }) do
			for line in pairs(saved) do
				if line ~= POISONS then return false end
			end
		end
		local there = false
		for i = 1, tonumber(Plain(S.GetNumSkillLines())) or 0 do
			local info = S.GetSkillLineInfo(i)
			if info and Plain(info.isHeader) == false and (tonumber(Plain(info.rank)) or 0) >= 1 then
				there = true
				break
			end
		end
		if not there then return false end
		for _, lines in ipairs({ ns.LINES or {}, ns.Store and ns.Store.GATHER_LINES or {} }) do
			for line in pairs(lines) do
				local info = line ~= POISONS and S.GetSkillLineInfoByID(line)
				if info and (tonumber(Plain(info.rank)) or 1) >= 1 then return false end
			end
		end
		return true
	end)
	return ok and none == true
end

-- Whether every profession's route is worked out for how things are now (Fresh), or has none (no profession too): true; else
-- false and "solving" (to be worked out, or under way) or "failed" (it won't be, an older one kept or not; or the game hasn't
-- given the professions). Never starts a solve.
function Route.Ready()
	local Ch = ns.Character
	if Ch and Ch.Ready and not Ch.Ready() and not NoProfessions() then return false, "failed" end
	local why
	for _, line in ipairs(OwnLines()) do
		local lacks = Lacks(line)
		if lacks == "solving" then return false, lacks end
		why = why or lacks
	end
	if why then return false, why end
	return true
end

-- Every item the kept routes' unpassed steps use, in any amount: { [item] = true }, and in line, the nearest steps
-- first. Parts a step of the route makes too, what is made or gathered on the way, the tools with their materials, and what
-- a quest rank asks for. Kept plans only.
function Route.Uses()
	local out, order, at = {}, {}, {}
	local function Put(item)
		if item and not out[item] then
			out[item] = true
			order[#order + 1] = item
		end
	end
	local function PutKeys(t)
		local items = {}
		for item in pairs(t or {}) do items[#items + 1] = item end
		table.sort(items)
		for _, item in ipairs(items) do Put(item) end
	end
	local plans = {}
	for _, line in ipairs(Route.KeptLines()) do
		local plan = Route.Get(line, true)
		local skill, n = plan and max(plan.skill or 0, (Route.SkillOf(line)) or 0), 0
		plans[#plans + 1] = plan
		for _, st in ipairs(plan and plan.steps or {}) do
			if st.spell and st.to > skill then
				n = n + 1
				at[n] = at[n] or {}
				table.insert(at[n], { st = st, r = kept[line].ctx.guide.recipes[st.spell] })
			end
		end
	end
	for _, steps in ipairs(at) do
		for _, s in ipairs(steps) do
			local all = s.st.all
			for _, pair in ipairs(s.r and s.r.reagents or {}) do Put(pair[1]) end
			PutKeys(all and all.need)
			PutKeys(all and all.make)
			for _, need in ipairs(s.st.tools or {}) do
				Put(need.item)
				for _, mat in ipairs(need.mats or {}) do Put(mat[1]) end
			end
		end
	end
	for _, plan in ipairs(plans) do
		for _, row in ipairs(plan.ranks or {}) do
			for _, b in ipairs(plan.bring and plan.bring[row] or {}) do Put(b.item) end
		end
	end
	return out, order
end

-- Whether `line`'s kept route still has the unpassed step a queue entry was made for, and so counts its materials
-- (Route.Needs): `spell` = the entry's recipe, `r` = its route tag (Queue.lua). A step is the same as Queue's SameStep has
-- it: one end, or ranges that overlap. A Make n More entry: while that step still makes more. A part's: while the route
-- makes its parts and doesn't buy this one, or the step takes that tool made first. Reads the kept plan as it is.
function Route.HasStep(line, spell, r)
	local k = line and kept[line]
	local live = k and Route.SkillOf(line)
	if not live then return false end
	local skill, guide = max(k.plan.skill or 0, live), k.ctx.guide
	local step, more = r.part or spell, r.more or r.part and r.till ~= nil
	for _, st in ipairs(k.plan.steps) do
		if st.spell == step and st.to > skill and (st.makeMore or not more)
			and (st.to == r.to or r.from and r.to and r.from < st.to and st.from < r.to) then
			if not r.part then return true end
			local part = k.ctx.gather and guide.recipes[spell]
			if part and guide.prep[part.makes or 0] and not (k.plan.bought and k.plan.bought[part.makes]) then return true end
			for _, need in ipairs(st.tools or {}) do
				if need.kind == "make" and need.spell == spell then return true end
			end
		end
	end
	return false
end

-- Who makes the parts of `line`'s kept `plan`, one answer for what is left of it (CountLeft) and the queue (QueueParts):
-- the recipes known now, and TaughtBy(from), the set the route teaches in time for crafts that start at skill `from`: those
-- of its visits (Guide.TrainStops) at or below it, or the skill now (no craft starts lower than that).
local function PartMakers(line, plan)
	local skill, byFrom = max(plan.skill or 0, (Route.SkillOf(line)) or 0), {}
	return Learned(line), function(from)
		from = max(tonumber(from) or 0, skill)
		if not byFrom[from] then
			local set = {}
			for _, stop in ipairs(plan.visits or {}) do
				if (stop.skill or huge) <= from then
					for _, id in ipairs(stop.spells or {}) do set[id] = true end
				end
			end
			byFrom[from] = set
		end
		return byFrom[from]
	end
end

-- WHAT IS LEFT of a kept plan the skill or the bags have moved on from. Under Gather It Yourself a step's parts give
-- points as they are made and none once held, so the rest is counted as a solve now would (RouteSolver's madeFirst, by
-- what is owned now), never by the range alone: that count grows back with every part made. { [step] = its crafts },
-- from `skill` to `to`.
local function CountLeft(k, plan, skill, to)
	local guide, list, of, held, out = k.ctx.guide, {}, {}, {}, {}
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r and st.from < to and st.to > skill then
			local from, upto = max(st.from, skill), min(st.to, to)
			list[#list + 1] = { spell = st.spell, from = from, to = upto, crafts = Guide.Crafts(r, from, upto) }
			of[#list] = st
			for _, pair in ipairs(r.reagents) do
				if guide.prep[pair[1]] then held[pair[1]] = Have(pair[1]) end
			end
		end
	end
	-- (Only parts the queue makes give points: PartsFor's answer, MakerOf's Buy Instead with it.)
	local Can, learned, TaughtBy = ns.Can, PartMakers(plan.line, plan)
	local function CanMake(id, item, from)
		if Can and Can.PartBuy and Can.PartBuy(item) == true then return false end
		return learned[id] or guide.recipes[id].src == "auto" or TaughtBy(from)[id] or false
	end
	ns.RouteSolver.MadeFirst(guide, Guide.CountOnce(guide, list), held, plan.bought, CanMake)
	for i, st in ipairs(of) do out[st] = list[i].crafts end
	return out
end

-- Whether the parts recipe `r` takes are held in another number than when the plan was made (Gather It Yourself only).
local function PartsMoved(k, plan, r)
	if not (k and k.ctx and k.ctx.gather and r) then return false end
	-- (Neither out of date nor read again since: the same bags.)
	if not plan.stale and k.ctx.version == (ns.Store and ns.Store.version or 0) then return false end
	for _, pair in ipairs(r.reagents) do
		local item = pair[1]
		if k.ctx.guide.prep[item] and Have(item) ~= (k.ctx.held[item] or 0) then return true end
	end
	return false
end

-- What `skill` and the bags leave of the crafts of `st`, the current step of `line`'s kept plan: its own count while
-- neither has moved. One count for the page, the queue and the dust Enchanting expects (RouteExtras.DustSupply). Reads
-- the kept plan as it is: never a solve, never dressed again.
function Route.CraftsLeft(line, st, skill)
	local k = kept[line]
	local plan = k and k.plan
	local r = plan and k.ctx and k.ctx.guide.recipes[st.spell]
	if not r or (skill <= st.from and not PartsMoved(k, plan, r)) then return st.crafts end
	local crafts
	if k.ctx.gather then
		-- (Kept until the skill or the bags move: the list asks on every row it paints.)
		local at, version = k.left, ns.Store and ns.Store.version or 0
		if not (at and at.step == st and at.skill == skill and at.version == version) then
			at = { step = st, skill = skill, version = version, crafts = CountLeft(k, plan, skill, st.to)[st] }
			k.left = at
		end
		crafts = at.crafts
	end
	crafts = crafts or Guide.Crafts(r, max(skill, st.from), st.to)
	return crafts < huge and crafts or 0
end

-- How many crafts step `st`'s recipe takes from skill `s` (the step's first skill when lower or not said) to the step's
-- end, by the chances alone: 0 from its end on, nil without a kept recipe or when a point can't be had. What the parts
-- of Gather It Yourself give is not in it: at the player's own skill Route.CraftsLeft is what the page shows. Reads the
-- kept solve only.
function Route.CraftsFrom(line, st, s)
	local k = kept[line]
	local r = st and st.spell and k and k.ctx and k.ctx.guide.recipes[st.spell]
	if not r then return nil end
	local from = max(tonumber(s) or st.from, st.from)
	if from >= st.to then return 0 end
	local crafts = Guide.Crafts(r, from, st.to)
	return crafts < huge and crafts or nil
end

function Route.Step(line)
	local plan = Route.Get(line, true)
	if not plan then return nil end
	local skill = max(plan.skill or 0, (Route.SkillOf(line)) or 0)
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > skill then
			local k = kept[line]
			local r = k and k.ctx and k.ctx.guide.recipes[st.spell]
			if skill <= st.from and not PartsMoved(k, plan, r) then return st end
			-- (Part of it done since the plan was made: what is left of it, counted from the skill.)
			local left = {}
			for key, v in pairs(st) do left[key] = v end
			left.from = max(skill, st.from)
			left.crafts = Route.CraftsLeft(line, st, skill)
			return left
		end
	end
	return nil
end

-- Every profession of the character's with a kept route: { { line, skill, step } } (cached only).
function Route.All()
	local out = {}
	local c = Char()
	-- (The game's list now: a profession whose window never opened is in it, a dropped one isn't, B10.)
	local Ch = ns.Character
	local lines = Ch and Ch.Lines() or (c and type(c.prof) == "table" and c.prof) or {}
	if Ch and Ch.Has(POISONS) then
		local copy = { [POISONS] = true }
		for line in pairs(lines) do copy[line] = true end
		lines = copy
	end
	for line in pairs(lines) do
		local step = Route.Step(line)
		if step then out[#out + 1] = { line = line, skill = (Route.SkillOf(line)), step = step } end
	end
	table.sort(out, function(a, b) return a.line < b.line end)
	return out
end

-- What the kept routes still need to their end: { [item] = { need, have, lines = { [line] = n } } }.
-- (Tooltips pass cachedOnly: never a solve.) skip: a line left out (the one being solved).
-- The cached-only answer (tooltips, bag marks, the Gathering page, the stock lines: Route.Needs(true)),
-- kept until one of what it is made of moves: the kept plans (Route.version: a plan kept or dressed
-- again), what is owned (Store.version: every bags, bank, mail or purchase read that changed
-- something; also what redresses a kept plan) and each kept line's live skill. A bag item's tooltip
-- is drawn again every 0.2 s while hovered (GameTooltip's TOOLTIP_UPDATE_TIME): one answer, not one
-- each draw. Audit OPT-A-1. The table is shared: callers only read it.
local needsAt, needsKept = nil, nil
local function NeedsKey()
	-- (The professions list read and the Fishing rank: a stale plan's fish are read against the rank now, Route.Gathers.)
	local parts = { Route.version, ns.Store and ns.Store.version or 0, ns.Character and ns.Character.version or 0,
		tostring(Route.FishingRank()) }
	local lines = {}
	for line in pairs(kept) do lines[#lines + 1] = line end
	table.sort(lines)
	for _, line in ipairs(lines) do
		parts[#parts + 1] = line .. "=" .. tostring((Route.SkillOf(line)) or 0)
	end
	return table.concat(parts, ":")
end

function Route.Needs(cachedOnly, skip)
	local cache = cachedOnly ~= false and skip == nil
	if cache and needsKept and needsAt == NeedsKey() then return needsKept end
	local out = {}
	for line in pairs(kept) do
		local plan = line ~= skip and Route.Get(line, cachedOnly ~= false)
		local skill = plan and max(plan.skill or 0, (Route.SkillOf(line)) or 0) or 0
		for _, st in ipairs(plan and plan.steps or {}) do
			-- (A step the skill has passed since the plan was made needs nothing more.)
			for item, n in pairs(st.to > skill and st.all and st.all.need or {}) do
				local e = out[item]
				if not e then
					e = { need = 0, have = Have(item), lines = {} }
					out[item] = e
				end
				e.need = e.need + n
				e.lines[line] = (e.lines[line] or 0) + n
			end
		end
	end
	-- (The key read after the plans were asked: a plan dressed again in Route.Get moved Route.version.)
	if cache then needsAt, needsKept = NeedsKey(), out end
	return out
end

-- What the kept routes plan to gather or catch on the steps the skill hasn't passed (st.all.gather: what
-- the bags don't cover, never bought): { [item] = n }, and by profession: { [line] = { [item] = n } }. Read only,
-- kept plans only (never a solve), cached as Route.Needs(true) is. Shop.List keeps these off what that line's own
-- route entries buy, never another line's (DDS-01 rulings 1, 4 and H4, 2026-12-20).
local gathersAt, gathersKept, gathersByLine = nil, nil, nil
function Route.Gathers()
	if gathersKept and gathersAt == NeedsKey() then return gathersKept, gathersByLine end
	local out, byLine = {}, {}
	local Can, RD = ns.Can, ns.RouteData
	local live
	for line in pairs(kept) do
		local plan = Route.Get(line, true)
		local skill = plan and max(plan.skill or 0, (Route.SkillOf(line)) or 0) or 0
		-- (A plan made for another rank and not solved again yet: each fish a step needs and the bags don't
		-- hold is to catch when the rank now catches it (Can.Fish), else it is bought, whatever the plan said.
		-- DDS-04 ruling, 2026-12-20.)
		local stale = plan and plan.stale and Can and Can.Fish and RD and RD.Gather and true or false
		local fishing
		if stale then
			live = live or Skills()
			fishing = Fishing(line, Get("routeGather") == true)
		end
		for _, st in ipairs(plan and plan.steps or {}) do
			local all = st.to > skill and st.all or nil
			local list = all and all.gather or {}
			if stale and all then
				list = {}
				for item, n in pairs(all.gather or {}) do
					if RD.Gather(item) ~= "fish" then list[item] = n end
				end
				for item, n in pairs(all.need or {}) do
					if RD.Gather(item) == "fish" and Can.Fish(item, live, fishing).ok == true then
						list[item] = n - (all.have and all.have[item] or 0)
					end
				end
			end
			for item, n in pairs(list) do
				if n > 0 then
					out[item] = (out[item] or 0) + n
					byLine[line] = byLine[line] or {}
					byLine[line][item] = (byLine[line][item] or 0) + n
				end
			end
		end
	end
	gathersAt, gathersKept, gathersByLine = NeedsKey(), out, byLine
	return out, byLine
end

-- The Make X First tools the queue's route steps need that the queue doesn't make (QueueParts left the maker out:
-- not learned, nor taught for that step) and that aren't owned: { [item] = 1 }, each tool once, and { [item] = line }.
-- Got, not made:
-- Shop.List lists them (DDS-01 ruling, 2026-12-20). Read only, from the kept plans and the queue as they stand.
function Route.ToolsToGet()
	local out, seen, lineOf = {}, {}, {}
	local Q = ns.Queue
	if not (Q and Q.Of) then return out, lineOf end
	local steps, makes = {}, {}
	for _, pair in ipairs(Q.Of()) do
		local e = pair[1]
		local r = type(e.route) == "table" and e.route or nil
		-- (What a Pre-Craft List's entry makes is another character's.)
		if not e.list then makes[e.spell] = true end
		local line = r and (r.line or e.line)
		if line and not r.part and not r.more then steps[line .. ":" .. e.spell] = true end
	end
	for line in pairs(kept) do
		local plan = Route.Get(line, true)
		for _, st in ipairs(plan and plan.steps or {}) do
			for _, need in ipairs(st.spell and steps[line .. ":" .. st.spell] and st.tools or {}) do
				local key = need.key or need.item
				if need.kind == "make" and need.item and not seen[key] and not makes[need.spell] and Have(need.item) <= 0 then
					seen[key] = true
					out[need.item], lineOf[need.item] = 1, line
				end
			end
		end
	end
	return out, lineOf
end

-- The route's recipes to learn from NPC `npc` (a trainer or a pattern's vendor): { spell... }.
function Route.LearnHere(npc)
	local out, seen = {}, {}
	for line in pairs(kept) do
		local plan = Route.Get(line, true)
		local guide = kept[line].ctx and kept[line].ctx.guide
		for _, st in ipairs(plan and guide and plan.steps or {}) do
			local r = st.learn and not Ignored(st.spell) and guide.recipes[st.spell]
			for _, id in ipairs(r and r.npcs or {}) do
				if id == npc and not seen[st.spell] then
					seen[st.spell] = true
					out[#out + 1] = st.spell
				end
			end
		end
	end
	table.sort(out)
	return out
end

-- Queues a step's crafts, or its Make n More crafts (route.more), as one entry. Queue.Add sets one entry the step
-- overlaps to it; two or more it overlaps are that same step in pieces (queued by a version that cut it, or at the
-- cap of a rank learned since) and would be crafted twice: made one first (Queue.Merge), the one being crafted kept,
-- with the Gather marks of all and of their parts.
local function QueueCrafts(spell, crafts, route)
	local Q, list = ns.Queue, {}
	for _, e in ipairs(Q.List()) do
		local r = e.spell == spell and type(e.route) == "table" and e.route or nil
		if r and not r.part and (r.more and true or false) == (route.more and true or false)
			and (r.to == route.to or r.from and r.to and r.from < route.to and route.from < r.to) then
			list[#list + 1] = e
		end
	end
	if list[2] then Q.Merge(list, crafts, route) end
	Q.Add(spell, crafts, { route = route })
end

-- A step's Make n More crafts (st.makeMore, owner decision 2026-12-16) queued beside its own: an entry
-- of their own, tagged `more`, so the skill passing the step doesn't take them (the later steps they
-- feed still need them). `till`: the end of the last step they feed (past it they are needed no more).
-- Answers the crafts queued.
local function QueueMore(line, plan, st)
	local mm = st.makeMore
	local crafts = mm and mm.crafts or 0
	if crafts <= 0 or crafts == huge then return 0 end
	local feeds, till = {}, nil
	for _, spell in ipairs(mm.spells or {}) do feeds[spell] = true end
	for _, s in ipairs(plan and plan.steps or {}) do
		if s.spell and feeds[s.spell] and s.from >= st.from and (not till or s.to > till) then till = s.to end
	end
	QueueCrafts(st.spell, crafts, { line = line, from = st.from, to = st.to, more = true, till = till })
	return crafts
end

-- PARTS IN THE QUEUE: under Gather It Yourself the parts a queued step is short of (Still to Make) are queued
-- before it, so the shopping list has their materials and not the parts. For `steps` ({ spell }) in order and
-- the crafts queued of each (`counts`): out[i] = { { spell (a part's maker), crafts }... }, a part inside
-- another first. What earlier steps make, then stock(item), then made: whole crafts, what is over going to
-- `supply`. A maker not in `known` is left out: its part stays on the shopping list. Changes only `supply`.
-- A step's `taught` (a set of makers) counts as known for that step's parts: the makers the route teaches in
-- time for it (QueueParts). An automatic maker (src "auto", known with
-- the profession: Calc's Knows, RouteData.ToolNeeds; never a visit) counts as known.
-- Crafts that aren't a step of the route ({ uses = { { item, n } }, makes, each (made a craft) }, a craft's):
-- they take and make as a step does, but what they are short of gets no parts (out[i] empty).
local function PartsFor(ctx, steps, counts, supply, stock, known)
	local guide, left, out = ctx.guide, {}, {}
	-- What is still short of `n` after the supply and the stock.
	local function Take(item, n)
		local take = min(supply[item] or 0, n)
		supply[item], n = (supply[item] or 0) - take, n - take
		if left[item] == nil then left[item] = stock(item) end
		take = min(left[item], n)
		left[item] = left[item] - take
		return n - take
	end
	for i, st in ipairs(steps) do
		local runs, order, parts, placed = {}, {}, {}, {}
		local function Need(item, n, depth)
			n = Take(item, n)
			local id = n > 0 and MakerOf(ctx, item, depth)
			local m = id and guide.recipes[id]
			if not (m and (known[id] or m.src == "auto" or st.taught and st.taught[id])) then return end
			local yield = m.yield or 1
			local crafts = math.ceil(n / yield - 1e-9)
			supply[item] = supply[item] + crafts * yield - n
			if not runs[id] then order[#order + 1] = id end
			runs[id] = (runs[id] or 0) + crafts
			for _, pair in ipairs(m.reagents) do Need(pair[1], pair[2] * crafts, depth + 1) end
		end
		local function Place(id)
			if placed[id] then return end
			placed[id] = true
			for _, pair in ipairs(guide.recipes[id].reagents) do
				local inner = guide.prep[pair[1]]
				if inner and runs[inner] then Place(inner) end
			end
			parts[#parts + 1] = { spell = id, crafts = runs[id] }
		end
		local r, count = st.spell and guide.recipes[st.spell], counts[i] or 0
		if st.uses then
			for _, pair in ipairs(st.uses) do Take(pair[1], pair[2] * count) end
			if st.makes then supply[st.makes] = (supply[st.makes] or 0) + count * (st.each or 1) end
		elseif r and count > 0 then
			for _, pair in ipairs(r.reagents) do Need(pair[1], pair[2] * count, 0) end
			for _, id in ipairs(order) do Place(id) end
			if r.makes then supply[r.makes] = (supply[r.makes] or 0) + count * (r.yield or 1) end
		end
		out[i] = parts
	end
	return out
end
Route.PartsFor = PartsFor   -- (the tests')

-- Queues the parts `line`'s queued steps are short of, each entry's right before it (Queue.SetParts), worked
-- out from the queue as it stands, in its order: every entry takes from what the ones before it make, then
-- from what is owned. So crafts the player queued ahead of a step count, and those behind it don't. Only
-- `line`'s own steps (their Make n More crafts too) get parts; the player's entries and other routes' are never
-- changed. `line`'s parts queued before are left out and set again: pressed twice is pressed once. The counts
-- are exact at the press, and stay as they are until the next one.
local function QueueParts(line)
	local ctx = kept[line] and kept[line].ctx
	if not ctx then return end
	local steps, counts, entries = {}, {}, {}
	-- (THE QUEUE MAKES THE PARTS THE ROUTE PLANS (DDS-01 ruling, 2026-12-21, in place of R1): the learned makers and
	-- those the route teaches at a visit at or below the skill the entry starts from, whether the step's own recipe is
	-- learned or not, as the page counts and lists them. One no visit teaches in time is left out: its part is bought.)
	local learned, TaughtBy = PartMakers(line, kept[line].plan)
	-- (Queue.Of: never an unlearned profession's entries, which nobody crafts.)
	for _, pair in ipairs(ns.Queue.Of()) do
		local e = pair[1]
		local r = type(e.route) == "table" and e.route or nil
		local own = r ~= nil and (r.line or e.line) == line
		if not (own and r.part) then
			local i = #steps + 1
			counts[i] = e.count
			if own and ctx.guide.recipes[e.spell] then
				steps[i], entries[i] = { spell = e.spell, taught = TaughtBy(r.from) }, e
			else
				-- (What it makes as Queue.Needs counts it. A spell with no data: no materials, makes nothing.)
				local makes, each = ns.Calc.Least(e.spell)
				-- (A Pre-Craft List's entry makes for another character: nothing for the steps after it.)
				if e.list then makes = nil end
				steps[i] = { uses = ns.Calc.Materials(e.spell), makes = makes, each = each or 1 }
			end
		end
	end
	local sets = {}
	local found = WithBought(ctx.guide, kept[line].plan.bought, PartsFor, ctx, steps, counts, {}, Have, learned)
	-- MAKE X FIRST (CHANGELOG: "made first, ... its materials on the shopping list"): a tool the plan makes
	-- (st.tools kind "make", RouteData.ToolNeeds) is queued once, one craft, before the first queued entry of the
	-- step that needs it, while none is owned; so the queue and Shop have its materials. A tool held, made by a
	-- step, bought or with no way: nothing queued for it.
	local tools, given = {}, {}
	for _, st in ipairs(kept[line].plan.steps or {}) do
		for _, need in ipairs(st.spell and st.tools or {}) do
			if need.kind == "make" and need.spell and not (need.item and Have(need.item) > 0) then
				tools[st.spell] = tools[st.spell] or {}
				tools[st.spell][#tools[st.spell] + 1] = need
			end
		end
	end
	for i, parts in ipairs(found) do
		local e = entries[i]
		local first = {}
		-- (Its maker as a part's: learned, automatic, or one the route teaches at or before the step, learned or not
		-- itself: a visit's (TaughtBy), or the step's own tool learn (need.learn: its fee or pattern and the tool's
		-- materials are in the route's totals, RouteData.ToolNeeds). Else the tool is got, not made:
		-- Route.ToolsToGet, Shop.)
		local taught = steps[i] and steps[i].taught
		for _, need in ipairs(e and not e.route.more and tools[e.spell] or {}) do
			local m = ctx.guide.recipes[need.spell]
			local can = learned[need.spell] or (m and m.src == "auto") or (taught and (taught[need.spell] or need.learn))
			if can and not given[need.key or need.spell] then
				given[need.key or need.spell] = true
				first[#first + 1] = { spell = need.spell, crafts = 1 }
			end
		end
		if first[1] then
			for _, p in ipairs(parts) do first[#first + 1] = p end
			parts = first
		end
		if e and parts[1] then sets[#sets + 1] = { entry = e, parts = parts } end
	end
	ns.Queue.SetParts(line, sets)
end

-- Queues the current step's crafts (tagged, so the queue trims it as the skill passes the step), and
-- its Make n More crafts (QueueMore), with the parts they are short of (QueueParts). Answers the step's
-- crafts and the more ones, never the parts'.
-- Whether `line`'s kept plan is held from the queue: the route a Switch turned down, or a stale plan made for
-- another route setting (Gather It Yourself, the Fishing Route, Plan From Bags: SettingsKey) or, when it fishes,
-- another Fishing rank, while its solve can run now (out of a fight, not left alone after failed solves). Queued
-- then, its old steps and parts would stay beside the new route's (Queue.Add replaces only an overlapping step).
-- A plan stale for the skill gained along it, a recipe learned or prices is queued as before: Route.Step and
-- Route.Queue count from the skill now. In a fight the solve waits for its end, and the shown route is queued as
-- before (test_route_stale). Nothing queued is touched. DDS-01 ruling, 2026-12-20 (DDS-04 Round 2, question 1).
function Route.QueueHeld(line, plan)
	plan = plan or Route.Get(line, true)
	if not plan then return true end
	if plan.switched then return true end
	if plan.stale ~= true or Fighting() or Blocked(line) then return false end
	local k = kept[line]
	local was = k and k.plan == plan and k.ctx
	local now = was and Context(line)
	if not now then return false end
	if SettingsKey(now) ~= SettingsKey(was) then return true end
	return was.fishing == true and (was.skills and was.skills[FISHING]) ~= (now.skills and now.skills[FISHING])
end

function Route.QueueStep(line)
	local st = Route.Step(line)
	if not (st and st.spell and ns.Queue) or (st.crafts or 0) <= 0 or Route.QueueHeld(line, kept[line].plan) then return 0 end
	QueueCrafts(st.spell, st.crafts, { line = line, from = st.from, to = st.to })
	local more = QueueMore(line, Route.Get(line, true), st)
	QueueParts(line)
	return st.crafts + more
end

-- Queues every step up to skill `toSkill`, as QueueStep does one.
function Route.Queue(line, toSkill)
	local plan = Route.Get(line, true)
	if not (plan and ns.Queue) or Route.QueueHeld(line, plan) then return 0 end
	local added = 0
	local skill = max(plan.skill or 0, (Route.SkillOf(line)) or 0)
	local k = kept[line]
	local counts   -- (Gather It Yourself: CountLeft's, once a step needs it; every step's when the skill has moved.)
	if k.ctx.gather and skill > (plan.skill or 0) then counts = CountLeft(k, plan, skill, toSkill) end
	for _, st in ipairs(plan.steps) do
		if st.spell and st.from < toSkill and st.to > skill and (st.crafts or 0) > 0 then
			local r = k.ctx.guide.recipes[st.spell]
			local crafts = st.crafts
			local from = max(st.from, skill)
			if r and (counts or st.to > toSkill or from ~= st.from or PartsMoved(k, plan, r)) then
				if k.ctx.gather then
					counts = counts or CountLeft(k, plan, skill, toSkill)
					crafts = counts[st]
				else
					crafts = Guide.Crafts(r, from, min(st.to, toSkill))
				end
			end
			if crafts > 0 and crafts < huge then
				QueueCrafts(st.spell, crafts, { line = line, from = from, to = min(st.to, toSkill) })
				added = added + crafts + QueueMore(line, plan, st)
			end
		end
	end
	if added > 0 then QueueParts(line) end
	return added
end

-- Takes the cheaper route the plan offers (plan.better): it becomes the kept one.
function Route.Switch(line)
	local k = kept[line]
	if not (k and k.alt) then return false end
	local t = ns.RouteSourcing.Saved(line, true)
	if not t then return false end
	t.committed = type(t.committed) == "table" and t.committed or {}
	t.committed[SettingsKey(k.ctx)] = { steps = Freeze(k.alt), skill = k.ctx.skill, owned = k.ctx.ownedKey }
	-- (The plan shown until the new route is solved, after a fight even, is the one turned down: not to be queued.)
	k.plan.switched = true
	Route.Forget("switch")
	return true
end

-- Saves a specialization pick (the page's confirm).
function Route.SetSpec(line, group, spell)
	if ns.RouteSpecs then ns.RouteSpecs.SetPick(line, group, spell) end
	Route.version = Route.version + 1
	moved = moved + 1
	if ns.Changed then ns.Changed() end
	if ns.Stage then ns.Stage.Changed() end
end

-- `line`'s specializations, with whether the kept route uses their recipes.
function Route.Specs(line)
	local plan = Route.Get(line, true)
	local used = {}
	for _, st in ipairs(plan and plan.steps or {}) do
		if st.spell then used[st.spell] = true end
	end
	local skill = Route.SkillOf(line) or 0
	return ns.RouteSpecs and ns.RouteSpecs.Rows(line, skill, function(id) return used[id] end) or {}
end

-- Plan.Check (DESIGN 3.6, owner answer 10): whether `line`'s plan still holds for the character as it
-- is now (Character.lua, Can.lua), whatever event was missed: the profession still had, every material
-- it plans to gather still gatherable. A step that breaks it gets its st.needs mark; the kept plan is
-- then solved again at the next ask, at most once per key (a second failure on the same key only
-- marks: no loop). No chat line. Answers how many steps broke.
local checked = {}
function Route.Check(line, plan)
	local k = kept[line]
	plan = plan or (k and k.plan)
	if not plan then return 0 end
	local Ch, Can = ns.Character, ns.Can
	local had = not Ch or Ch.Has(line)
	local guide = k and k.ctx and k.ctx.guide or { items = {} }
	local bad = 0
	for _, st in ipairs(plan.steps or {}) do
		if st.spell then
			local broken = not had
			for item, n in pairs(Can and st.all and st.all.gather or {}) do
				if n > 0 then
					local a = Can.Get(guide, item, nil, plan.fishing, true)
					if not a.ok then
						broken = true
						st.needs = st.needs or { items = {} }
						st.needs.items[#st.needs.items + 1] = { item = item, line = a.line, need = a.need, why = a.why, text = Can.Reason(a) }
						st.needs.text = st.needs.text or Can.Reason(a)
					end
				end
			end
			if broken then bad = bad + 1 end
		end
	end
	if bad > 0 and k and k.plan == plan and k.key and not checked[k.key] then
		checked[k.key] = true
		k.key = nil
	end
	return bad
end

-- Every kept route is old (a setting, an item answer, a sold-out pattern, prices): the next ask
-- solves again. Nothing is solved here. `why`: a word for what changed, or the event's name
-- ("SKILL_LINES_CHANGED" can come with nothing changed: no new tries for a solve that failed).
function Route.Forget(why)
	forgets = forgets + 1
	if why ~= "SKILL_LINES_CHANGED" then retries = retries + 1 end
	-- (After both counts: a run at the bank compares them, Route.Changes.)
	if ns.Stage then ns.Stage.Changed() end
	if why ~= "SKILL_LINES_CHANGED" then return end
	-- (A Fishing rank that moved under a kept plan that fishes: what it catches changed, though the open
	-- profession's skill didn't, and Core.lua draws on this event only with no profession window open. Drawn
	-- soon, so the page asks and the plan is solved again. Memory only. DDS-04 ruling, 2026-12-20.)
	local rank = Route.FishingRank()
	for _, k in pairs(kept) do
		local ctx = k.ctx
		if ctx and ctx.fishing and (ctx.skills and ctx.skills[FISHING]) ~= rank then
			if ns.ChangedSoon then ns.ChangedSoon() elseif ns.Changed then ns.Changed() end
			return
		end
	end
end

-- (A tour's sample has its own, kept for the next one: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function()
		return kept, forgets, retries, job, wanted, failed, visit, moved, heldMemo, driver, told, warming,
			needsAt, needsKept, gathersAt, gathersKept, gathersByLine, checked
	end, function(a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r)
		kept, forgets, retries, job, wanted, failed, visit, moved, heldMemo, driver, told, warming = a, b, c, d, e, f, g, h, i, j, k, l
		needsAt, needsKept, gathersAt, gathersKept, gathersByLine, checked = m, n, o, p, q, r
	end, function(was)
		was = was or {}
		return was[1] or {}, 0, 0, nil, nil, {}, nil, was[8] or 0, was[9] or {}, was[10], nil, nil, nil, nil, nil, nil, nil, {}
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Events: flags only (a solve waits for the next page or card that asks)
-- ---------------------------------------------------------------------------------------------

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	-- (SKILL_LINES_CHANGED through Character.lua's dispatcher when loaded: Route.Forget after the
	-- professions are read again.)
	for _, e in ipairs({ "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP" }) do
		if e ~= "SKILL_LINES_CHANGED" or not ns.Character then pcall(f.RegisterEvent, f, e) end
	end
	f:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			-- (A solve a fight paused goes on; with none, the line the list asked for in it.)
			if job then driver:SetScript("OnUpdate", Step) else Continue() end
			-- (A page was told "after the fight": drawn again, it asks for its route.)
			if told then
				told = nil
				if ns.ChangedSoon then ns.ChangedSoon() elseif ns.Changed then ns.Changed() end
			end
			return
		end
		if event == "NEW_RECIPE_LEARNED" and ns.RouteData then ns.RouteData.ForgetGather() end
		Route.Forget(event)
	end)
end
