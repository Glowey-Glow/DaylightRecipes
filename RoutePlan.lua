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
--     total = { cost, training, patterns, unpriced = n, old = n, exact, toSkill, toBuy },
--     toMake = { { item, count, spell (its maker), learn (LearnOf, nil when learned), buy (copper, all of them
--       bought), make (copper, what making them still buys), dearer (buy < make, both priced) } } (Gather It
--       Yourself's Still to Make, in step order, counts summed; empty in Buy mode),
--     better = { saves = copper, learning counted } | nil,
--     offer = { saves = copper after paying for the patterns, price = copper, spells } | nil (patterns on
--       the Auction House a route BETTER_BY cheaper would use: never planned, only said), stale (a newer solve is under way) }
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
local failed = {}    -- line -> { n (solves failed), none (no route at all), its Stamp }
local MAX_FAILS = 2  -- failed solves of a line before it is left alone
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
	local ok, c = pcall(St.Count, item)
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
	ctx.key = table.concat({ line, skill, cap, ctx.level or 0, LearnedKey(learned), HeldKey(held),
		gather and 1 or 0, ctx.fishing and 1 or 0, Get("routeEnchant") == false and 0 or 1, enchantKey or "",
		table.concat(soldKey, ","), ns.RouteSpecs and ns.RouteSpecs.HeldKey(line) or "",
		Calc and Calc.version or 0, ns.RouteData.version, TF and TF.version or 0, forgets, ownedKey or "",
		ns.Character and ns.Character.version or 0 }, "|")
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
			return RD.SteerWeight(item) or 1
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
	return function(item, info)
		-- (A part the route's profession makes that the character answered Buy Instead for on Still to
		-- Make (Can.PartBuy, owner 2026-12-18): bought, never made, at a made one's weight. "bought", not
		-- "collect": RouteSolver never expands it into its maker's materials nor makes it (partOf,
		-- pointCost), so it lands in steps.bought, Still to Buy, and its maker isn't taught for it.)
		if Can and Can.PartBuy and prep[item] and Can.PartBuy(item) == true then return GATHER_CRAFTED, "bought" end
		-- (Can.lua: a vendor's good at its small weight; a material the character answered Buy Instead
		-- for at a made one's; the rest at its loots.)
		if Can then
			local a = Can.Get(guide, item, ctx.skills, ctx.fishing, true)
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
	return (ctx.gather and "g" or "b") .. (ctx.fishing and "f" or "") .. (ctx.owned and "o" or "")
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
-- once, a made part at the cheaper of making and buying it), the points they cover and the parts they
-- buy; nil when a step can't be done.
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
	local cost, bought = total(list)
	return cost, points, bought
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
-- range, cheapest a point first (at most two).
local function Ors(ctx, allow, price, st)
	local guide, out = ctx.guide, {}
	for id, r in pairs(guide.recipes) do
		if id ~= st.spell and not r.limited and (ctx.learned[id] or r.src == "trainer" or r.src == "auto")
			and allow(id, r) and (ctx.learned[id] or (r.learn or 0) <= st.from) then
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
	local old = Thaw(committed, ctx.skill)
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
	steps = Guide.SplitAtCaps(guide, steps, ctx.cap, ctx.level, ctx.learned, ctx.held)
	if pause then pause() end
	-- Keep the shown route unless the new one is BETTER_BY cheaper or the shown one can't be done.
	local take, keptBought = #old == 0, nil
	if not take then
		local was, wasPoints, wasBought = RouteCost(ctx, allow, old, total)
		local now, nowPoints = RouteCost(ctx, allow, steps, total)
		keptBought = wasBought
		take = not was or (now and (wasPoints ~= nowPoints or now <= was * (1 - Route.BETTER_BY))) or false
	end
	local shown, alt = steps, nil
	if not take then
		altBought, guide.bought = guide.bought, keptBought
		shown = {}
		for _, st in ipairs(old) do
			local r = guide.recipes[st.spell]
			shown[#shown + 1] = { spell = st.spell, from = st.from, to = st.to,
				crafts = r and Guide.Crafts(r, st.from, st.to) or 0 }
		end
		for i in pairs(locks) do if shown[i] then shown[i].locked = true end end
		-- (The kept steps cut at a rank's cap too, as a fresh solve's are: the rank row sits between
		-- the parts, and Guide.Cut keeps the step's one count.)
		shown = Guide.SplitAtCaps(guide, shown, ctx.cap, ctx.level, ctx.learned, ctx.held)
		alt = steps
	else
		for i, st in ipairs(steps) do
			if fixed and st.spell and fixed[st.from] == st.spell then steps[i].locked = true end
		end
	end
	-- Why a step differs from the plain plan: the professions behind it and what they give it.
	local function PlainAt(skill)
		for _, p in ipairs(plainSteps or {}) do
			if p.spell and p.from <= skill and skill < p.to then return p.spell end
		end
		return nil
	end
	for i, st in ipairs(shown) do
		local r = st.spell and guide.recipes[st.spell]
		if r and plain and plainSteps and PlainAt(st.from) ~= st.spell then
			local why = plain.why(st.spell, r)
			if #why.lines > 0 then st.cause = why end
		end
		if r and r.limited and not ctx.learned[st.spell] then st.ors = Ors(ctx, allow, price, st) end
		local nextStep = shown[i + 1]
		st.fallback = PatternFallback(ctx, allow, price, st, nextStep and nextStep.spell)
	end
	return shown, alt, take, altBought, offer
end

-- ---------------------------------------------------------------------------------------------
-- What the shown steps cost (Calc only)
-- ---------------------------------------------------------------------------------------------

local GRADE = { exact = 1, fresh = 2, stale = 3, old = 4, none = 5 }

local function PlanCost(item, n)
	local Calc = ns.Calc
	if not (Calc and Calc.PlanCost) then return nil, false, "none" end
	local ok, copper, exact, grade = pcall(Calc.PlanCost, item, n)
	if not ok then return nil, false, "none" end
	if type(copper) ~= "number" then return nil, false, grade == "old" and "old" or "none" end
	return copper, exact == true, grade or (exact and "exact" or "fresh")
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
				local cost = 0
				for _, pair in ipairs(a.reagents) do
					local c = not guide.craftOnly[pair[1]] and PlanCost(pair[1], pair[2] * points)
					cost = c and cost and cost + c or nil
				end
				local each = cost and floor(cost / points + 0.5)
				if each and (not best or each < best.each or each == best.each and id < best.spell) then best = { spell = id, each = each } end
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
	if kind == "fish" and not ctx.gather then return ctx.fishing == true end
	if not ctx.gather then return false end
	local line = RD.KIND_LINE[kind]
	-- (Can.lua: gathered only when the skill reaches it; a Buy Instead answer, or a maker, is not.)
	local Can = ns.Can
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
				if j and prep[item] and not bought[item] then
					local need = pair[2] * crafts
					local take = min(supply[item] or 0, need)
					supply[item], need = (supply[item] or 0) - take, need - take
					if have[item] == nil then have[item] = Have(item) end
					take = min(have[item], need)
					have[item], need = have[item] - take, need - take
					if need > 0 then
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
	local used, bought = {}, {}
	local function Next(counts, item, n)
		local before = counts[item] or 0
		local c, exact, grade = PlanCost(item, before + n)
		if not c then return nil, exact, grade end
		local was = 0
		if before > 0 then was = PlanCost(item, before) or 0 end
		counts[item] = before + n
		return c - was, exact, grade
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
	local function Own(acc, item, have, worth)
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
			t.paid = t.paid + s.paid
			t.unpaid = t.unpaid + s.unpaid
			if not s.counted then t.boughtN = t.boughtN + s.b end
		end
	end
	-- (`worth`: the cost less what is still bought, shared by count between what disenchanting gives and
	-- what is owned, so the rows always add up.)
	local function Share(all, item, have, dust, worth)
		if dust > 0 then
			local part = have > 0 and floor(worth * dust / (have + dust) + 0.5) or worth
			total.dust = total.dust + part
			worth = worth - part
		end
		Own(all.owned, item, have, worth)
	end
	local unpricedAll, oldAll, seenNone, seenOld = {}, {}, {}, {}
	-- STILL TO MAKE (owner, 2026-12-18): under Gather It Yourself a part the route's profession makes
	-- (guide.prep: a bolt, a tube, a cured hide) that earlier steps make too few of (its maker gone gray, or
	-- its step comes later) and the solve didn't buy is made, not bought: theirs, then the bags, the rest
	-- st.all.make[item] and plan.toMake, never in Still to Buy nor the owned rows. Its maker's materials
	-- for those runs are what the step takes, counted as a step material is; a part inside it (up to the
	-- solver's PREP_DEPTH) alike. Buy mode never comes here.
	plan.toMake = {}
	local prep = guide.prep or {}
	local makeAt = {}
	local reached = {}    -- items whose maker step is behind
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
	-- What a step takes of a material: where it comes from, its cost, and what is still bought.
	local function Charge(all, item, need, have, gathered)
		if gathered then all.gather[item] = (all.gather[item] or 0) + need - have end
		local dust = not gathered and FromDust(item, need - have) or 0
		if ns.Calc and ns.Calc.PlanCost then AddSrc(all, item, Sources(item, need, have, gathered, dust)) end
		local c, exact, grade = Next(used, item, need)
		all.grade = Worse(all.grade, grade)
		if c then
			all.cost = all.cost + c
			all.exact = all.exact and exact
			local b = 0
			if not gathered and need - have - dust > 0 then
				b = Next(bought, item, need - have - dust) or 0
				all.toBuy = all.toBuy + b
			end
			if not gathered then Share(all, item, have, dust, c - b) end
		else
			all.exact, all.partial = false, true
			if not gathered and need - have > 0 then unpricedN = unpricedN + 1 end
			if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
		end
	end
	local function MakePart(all, item, count, depth)
		local id = ToMake(item, depth)
		local m = guide.recipes[id]
		all.make = all.make or {}
		all.make[item] = (all.make[item] or 0) + count
		local row = makeAt[item]
		if not row then
			row = { item = item, count = 0, spell = id, learn = not ctx.learned[id] and LearnOf(m) or nil }
			makeAt[item] = row
			plan.toMake[#plan.toMake + 1] = row
		end
		row.count = row.count + count
		-- (MAKE OR BUY: what making it still buys, its maker's materials not gathered nor in the bags, at
		-- Calc.PlanCost's prices as Still to Buy counts them (a part inside it too); unknown with any unpriced.)
		local toBuy, unpriced = all.toBuy, unpricedN
		local runs = math.ceil(count / (m.yield or 1) - 1e-9)
		for _, pair in ipairs(m.reagents) do Material(all, pair[1], pair[2] * runs, depth + 1) end
		row.buys = (row.buys or 0) + all.toBuy - toBuy
		if unpricedN ~= unpriced then row.unpriced = true end
	end
	-- (A maker's material, as the step's own: made by a step first, then the bags, then made, gathered or bought.)
	Material = function(all, item, need, depth)
		if Earlier(item) then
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
		Charge(all, item, need, have, Gathered(ctx, guide, item))
	end
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if not r then
			st.gap = true
		else
			-- (With Make n More: the step's crafts and its extra ones, for its materials and what it makes.)
			local crafts = (st.crafts or 0) + (st.makeMore and st.makeMore.crafts or 0)
			local per = { mats = {}, cost = 0, exact = true, unpriced = {}, old = {}, grade = nil }
			local all = { cost = 0, exact = true, toBuy = 0, need = {}, have = {}, gather = {}, owned = Owned(), src = {} }
			local seenU, seenO = {}, {}
			for _, pair in ipairs(r.reagents) do
				local item, n = pair[1], pair[2]
				local routeMade = Earlier(item) or nil
				per.mats[#per.mats + 1] = { item, n, routeMade }
				local need = n * crafts
				if routeMade then
					local take = min(supply[item] or 0, need)
					supply[item] = (supply[item] or 0) - take
					need = need - take
				end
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
					else
						Add(per.unpriced, seenU, item)
					end
				elseif not toMake then
					local c, exact, grade = PlanCost(item, n)
					per.grade = Worse(per.grade, grade)
					if c then
						per.cost = per.cost + c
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
					Charge(all, item, need, have, Gathered(ctx, guide, item))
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
						local c, exact, grade = Next(used, item, n)
						all.grade = Worse(all.grade, grade)
						if c then
							all.cost = all.cost + c
							all.exact = all.exact and exact
							local b = n - have - dust > 0 and (Next(bought, item, n - have - dust) or 0) or 0
							all.toBuy = all.toBuy + b
							Share(all, item, have, dust, c - b)
						else
							all.exact, all.partial = false, true
							if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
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
			if not ctx.learned[st.spell] then st.learn = LearnOf(r) end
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
			if r.makes and made[r.makes] then
				reached[r.makes] = true
				local count = crafts * (r.yield or 1)
				supply[r.makes] = (supply[r.makes] or 0) + count
				-- (What one costs, made here: the step's materials over what it makes. Not with a
				-- material unpriced: a part sum is no cost.)
				if count > 0 and not all.partial and #per.unpriced == 0 and #per.old == 0 and not makerUnit[r.makes] then
					makerUnit[r.makes] = { cost = all.cost / count, exact = all.exact, grade = all.grade or per.grade }
				end
			end
			total.cost = total.cost + all.cost
			total.toBuy = total.toBuy + all.toBuy
			total.exact = total.exact and all.exact
		end
	end
	-- MAKE OR BUY (owner, 2026-12-18: "there should be a notification", "let the player choose"): a Still to
	-- Make part whose finished price is under what making it still buys, both priced (Calc.PlanCost, the
	-- page's prices): row.buy, row.make (copper, the route's whole count) and row.dearer. The page says so
	-- with Buy Instead / Make until answered (Can.PartBuy).
	for _, row in ipairs(plan.toMake) do
		local buy = PlanCost(row.item, row.count)
		row.buy = buy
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
				local c = 0
				if n - have > 0 then
					local exact, grade
					c, exact, grade = Next(bought, item, n - have)
					if not c then
						if grade == "old" then Add(oldAll, seenOld, item) else Add(unpricedAll, seenNone, item) end
					elseif not exact then
						total.exact = false
					end
				end
				if c then total.training = total.training + c end
				list[#list + 1] = { item = item, need = n, have = have, cost = c }
			end
			plan.bring[row] = list
		end
	end
	-- (Each item counted once, whichever steps it is missing a price in.)
	total.unpriced = #unpricedAll
	total.unpricedItems, total.oldItems = unpricedAll, oldAll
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
		local visit = Guide.RankVisit(p, visits, ctx.level, ctx.cap)
		out[#out + 1] = { rank = p.rank, before = visit and visit.before or p.before, at = visit and visit.skill or p.at,
			capped = p.rank == capped or nil, levelShort = Guide.LevelShort(p.rank, ctx.skill, ctx.level), visit = visit }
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
					local a = Can.Get(guide, pair[1], ctx.skills, ctx.fishing, true)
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
		solvedAt = GetTime and GetTime() or 0, steps = steps, visits = visits, ranks = RankRows(ctx, steps, visits) }
	DressOwned(ctx, plan)
	-- What another route costs in all, its training and patterns with it (a route cheaper in materials
	-- can cost more to learn); nil when a price is missing.
	local function InAll(total)
		if total.unpriced ~= 0 or total.old ~= 0 then return nil end
		return total.cost + total.training + total.patterns
	end
	local function Other(list, buys)
		if pause then pause() end
		local other = { steps = {}, target = target, ranks = plan.ranks }
		for _, st in ipairs(list) do
			if st.to > ctx.skill then
				other.steps[#other.steps + 1] = { spell = st.spell, from = max(st.from, ctx.skill), to = st.to, crafts = st.crafts }
			end
		end
		local bought = guide.bought
		guide.bought = buys
		other.visits = Guide.TrainStops(guide, other.steps, ctx.learned, ctx.skill, ctx.held)
		-- (Its own bought parts for Make n More too: MakeMore reads guide.bought.)
		Dress(ctx, other)
		guide.bought = bought
		return InAll(other.total)
	end
	local now = InAll(plan.total)
	if alt and now then
		local cost = Other(alt, altBought)
		if cost and cost < now then
			plan.better = { saves = now - cost }
			now = cost
		end
	end
	if offer and now then
		local cost = Other(offer.steps, offer.bought)
		local saves = cost and now - cost - offer.price
		if saves and saves > 0 and saves >= now * Route.BETTER_BY then
			plan.offer = { saves = saves, price = offer.price, spells = offer.spells }
		end
	end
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

local function Note(line, stamp, none)
	local f = failed[line]
	if not (f and Same(f, unpack(stamp, 1, 8))) then
		f = { n = 0, unpack(stamp, 1, 8) }
		failed[line] = f
	end
	if none then f.none = true else f.n = f.n + 1 end
end

-- Whether `line` is left alone for now. list: the list asks (no route at all counts too).
local function Blocked(line, list)
	local f = failed[line]
	if not f or not (f.n >= MAX_FAILS or list and f.none) then return false end
	return Same(f, Stamp(line))
end

LeftAlone = function(line) return Blocked(line, true) end

local driver
local Continue
local function Finish()
	if driver then driver:SetScript("OnUpdate", nil) end
	job = nil
	if ns.ChangedSoon then ns.ChangedSoon() elseif ns.Changed then ns.Changed() end
	Continue()
end

local function Step()
	if not job then
		if driver then driver:SetScript("OnUpdate", nil) end
		return
	end
	-- (Never in a fight: the driver stops, and PLAYER_REGEN_ENABLED starts it again.)
	if InCombatLockdown and InCombatLockdown() then
		driver:SetScript("OnUpdate", nil)
		return
	end
	local began = Now()
	repeat
		local ok, err = coroutine.resume(job.co)
		if not ok then
			Note(job.line, job.stamp)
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
	if job and job.line == line and job.key == ctx.key then return end
	-- (A page's ask takes the place of the list's solve: that line goes on after it.)
	if job and job.passive and job.line ~= line and not wanted then wanted = job.line end
	if wanted == line then wanted = nil end
	job = { line = line, key = ctx.key, passive = passive, stamp = { Stamp(line) },
		co = coroutine.create(function() Run(line, ctx, coroutine.yield) end) }
	if not driver then driver = CreateFrame("Frame") end
	driver:SetScript("OnUpdate", Step)
end

-- Starts `line`'s solve, Enchanting's first while Plan for Enchanting waits on it. Enchanting's left alone
-- (Blocked): the line is solved without its needs.
local function Launch(line, ctx, passive)
	if ctx.enchantCold and not Blocked(ENCHANTING) then
		local stamp = { Stamp(ENCHANTING) }
		local ok, first = pcall(Context, ENCHANTING)
		if not ok then
			Note(ENCHANTING, stamp)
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
		Note(line, stamp)
		Report(ctx)
	elseif not ctx then
		Note(line, stamp, true)
	else
		Launch(line, ctx, true)
	end
end

-- The line the list still wants, once nothing runs (a solve's end, a fight's end): on the same driver.
function Continue()
	local line = wanted
	if job or not line or Fighting() then return end
	wanted = nil
	if not kept[line] and not Blocked(line, true) then Begin(line) end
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
	if k and (k.dressed ~= ctx.version or k.plan.dustKey ~= Route.DustKey(line)) then
		k.dressed = ctx.version
		DressOwned(k.ctx, k.plan)
		Route.version = Route.version + 1
	end
	if k and k.key == ctx.key then
		k.plan.stale = nil
		if k.plan.dustKey and not cachedOnly then WarmGear() end
		return k.plan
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
		if k then k.plan.stale = nil end
		return k and k.plan or nil, "failed"
	end
	if InCombatLockdown and InCombatLockdown() then
		if k then k.plan.stale = true end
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

function Route.Step(line)
	local plan = Route.Get(line, true)
	if not plan then return nil end
	local skill = max(plan.skill or 0, (Route.SkillOf(line)) or 0)
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > skill then
			if skill <= st.from then return st end
			-- (Part of it done since the plan was made: what is left of it, counted from the skill.)
			local k = kept[line]
			local r = k and k.ctx and k.ctx.guide.recipes[st.spell]
			local left = {}
			for key, v in pairs(st) do left[key] = v end
			left.from = skill
			if r then
				local crafts = Guide.Crafts(r, skill, st.to)
				left.crafts = crafts < huge and crafts or 0
			end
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
	local parts = { Route.version, ns.Store and ns.Store.version or 0 }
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
	ns.Queue.Add(st.spell, crafts, { route = { line = line, from = st.from, to = st.to, more = true, till = till } })
	return crafts
end

-- PARTS IN THE QUEUE: under Gather It Yourself the parts a queued step is short of (Still to Make) are queued
-- before it, so the shopping list has their materials and not the parts. For `steps` ({ spell }) in order and
-- the crafts queued of each (`counts`): out[i] = { { spell (a part's maker), crafts }... }, a part inside
-- another first. What earlier steps make, then stock(item), then made: whole crafts, what is over going to
-- `supply`. A maker not in `known` is left out: its part stays on the shopping list. Changes only `supply`.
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
			if not (id and known[id]) then return end
			local m = guide.recipes[id]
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
	-- (Queue.Of: never an unlearned profession's entries, which nobody crafts.)
	for _, pair in ipairs(ns.Queue.Of()) do
		local e = pair[1]
		local r = type(e.route) == "table" and e.route or nil
		local own = r ~= nil and (r.line or e.line) == line
		if not (own and r.part) then
			local i = #steps + 1
			counts[i] = e.count
			if own and ctx.guide.recipes[e.spell] then
				steps[i], entries[i] = { spell = e.spell }, e
			else
				-- (What it makes as Queue.Needs counts it. A spell with no data: no materials, makes nothing.)
				local makes, each = ns.Calc.Output(e.spell)
				steps[i] = { uses = ns.Calc.Materials(e.spell), makes = makes, each = max(1, floor(each or 1)) }
			end
		end
	end
	local sets = {}
	for i, parts in ipairs(PartsFor(ctx, steps, counts, {}, Have, Learned(line))) do
		if entries[i] and parts[1] then sets[#sets + 1] = { entry = entries[i], parts = parts } end
	end
	ns.Queue.SetParts(line, sets)
end

-- Queues the current step's crafts (tagged, so the queue trims it as the skill passes the step), and
-- its Make n More crafts (QueueMore), with the parts they are short of (QueueParts). Answers the step's
-- crafts and the more ones, never the parts'.
function Route.QueueStep(line)
	local st = Route.Step(line)
	if not (st and st.spell and ns.Queue) or (st.crafts or 0) <= 0 then return 0 end
	ns.Queue.Add(st.spell, st.crafts, { route = { line = line, from = st.from, to = st.to } })
	local more = QueueMore(line, Route.Get(line, true), st)
	QueueParts(line)
	return st.crafts + more
end

-- Queues every step up to skill `toSkill`, as QueueStep does one.
function Route.Queue(line, toSkill)
	local plan = Route.Get(line, true)
	if not (plan and ns.Queue) then return 0 end
	local added = 0
	local skill = max(plan.skill or 0, (Route.SkillOf(line)) or 0)
	for _, st in ipairs(plan.steps) do
		if st.spell and st.from < toSkill and st.to > skill and (st.crafts or 0) > 0 then
			local r = kept[line].ctx.guide.recipes[st.spell]
			local crafts = st.crafts
			local from = max(st.from, skill)
			if r and (st.to > toSkill or from ~= st.from) then crafts = Guide.Crafts(r, from, min(st.to, toSkill)) end
			if crafts > 0 and crafts < huge then
				ns.Queue.Add(st.spell, crafts, { route = { line = line, from = from, to = min(st.to, toSkill) } })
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
	Route.Forget("switch")
	return true
end

-- Saves a specialization pick (the page's confirm).
function Route.SetSpec(line, group, spell)
	if ns.RouteSpecs then ns.RouteSpecs.SetPick(line, group, spell) end
	Route.version = Route.version + 1
	if ns.Changed then ns.Changed() end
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
			return
		end
		if event == "NEW_RECIPE_LEARNED" and ns.RouteData then ns.RouteData.ForgetGather() end
		Route.Forget(event)
	end)
end
