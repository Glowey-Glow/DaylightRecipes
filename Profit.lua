-- Profit: which of the open profession's recipes sell on the Auction House for more than their
-- materials cost, and a plan of what to craft and how many for the gold you put in.
-- (The idea, a whole profession searched for profit and the picks turned into a shopping list,
-- is OneForAll's Profit page, by Smoergi (GPL-3.0). Only the idea: none of its code is used, and
-- this addon is All Rights Reserved (LICENSE.md). Worked out here in our own way, on our own prices
-- and Glowey's Recipes' API.)
--   Sells for  Market.SellPrice: the lower of the price now and the usual one (the week's median),
--              so one undercut or one dear listing doesn't make a recipe look better than it is;
--              times what a craft makes, less the Auction House's 5% cut. (The deposit isn't taken
--              off: it's paid back when the item sells.)
--   Costs      each material the cheaper of buying it (R.Unit: a vendor or the Auction House)
--              and making it with a recipe of this profession you know (a bolt from cloth, a bar
--              from ore), two levels down. What you own isn't free here: it could be sold instead.
--   Market     Market.Signal's trend for what it makes, and how many the market takes
--              (Market.Takes: a small guess from what's listed, 0 when nothing says).
--   Plan       Profit.Plan: the best return on the gold first (profit over cost), each as many
--              crafts as the market takes and the budget allows, and one at most while what it
--              makes has no usual price yet (one sighting isn't a market). Bought in bulk, a material costs
--              what its price steps say (R.BuyCost, when they're fresh: the dearer listings
--              too), across the whole plan, so two recipes using the same cloth don't both count
--              the cheapest stack; a pick that stops paying is cut down until it pays again.
--              Queued (Profit.QueuePlan), the materials made on the way come first, and the
--              strips at vendors and the Auction House then list what's left to buy. What one
--              pick makes to sell and another would buy is counted once (Settle): the queue uses
--              those rather than buy them, so they are neither sold nor bought in the totals.
-- Left out entirely: what's bound when made (Profit.Bound: it can't be sold), so it's no row, no
-- pick, and not counted in the search's stats (the "N recipes have a price" line) or any total.
-- Listed but left out of the plan: a price over six times its materials (a bad price more often
-- than a bargain; shown with a warning), a margin under MIN_MARGIN (a price's day-to-day wobble or
-- one undercut takes it), what nothing says the market takes (Market.Takes 0), and a recipe
-- cooling down now (R.ReadyIn); one with a cooldown that's ready is planned one craft at a time.
-- Profit.Plan says why of each (plan.why). Recipes you don't know yet are searched with "Learnable Too",
-- never planned: only the ones you could learn now, your skill at or past what they ask (R.LearnAt; not one whose
-- requirement isn't known, or that asks a character level).
-- Worked out a slice at a time (SLICE_MS a frame) when the Profit tab asks and the answer is
-- out of date (prices, recipes known, the profession, the scope), then kept: nothing runs while
-- nobody looks. Glowey's Recipes is read through its API only (R, Core.lua).
local _, ns = ...
if not ns.ok then return end

local Profit = {}
ns.Profit = Profit

local R = ns.R
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

Profit.CUT = 0.05
local WILD = 6              -- a sale over this many times its materials: a bad price, not planned
local DEPTH = 2             -- materials made from materials, this many levels down
local SLICE_MS = 4
local MIN_MARGIN = 0.10     -- the plan's least return on the gold (profit over cost)

-- ---------------------------------------------------------------------------------------------
-- Settings (per account)
-- ---------------------------------------------------------------------------------------------

local function Saved() return ns.DB() end

-- "known" (the recipes you know) or "all" (the ones you could learn too).
function Profit.Scope() return Saved().scope == "all" and "all" or "known" end
function Profit.SetScope(v)
	Saved().scope = v == "all" and "all" or nil
	R.Redraw()
end

-- The plan's budget: a share of the gold you carry (percent), so it grows and shrinks with you.
-- (It was a fixed amount of gold, saved as "budget": that one is no longer read.)
Profit.SHARES = { 10, 25, 50, 75, 100 }
local SHARE = 50
function Profit.Share()
	local v = tonumber(Saved().share)
	for _, s in ipairs(Profit.SHARES) do if v == s then return v end end
	return SHARE
end
function Profit.SetShare(v)
	Saved().share = tonumber(v) or SHARE
	R.Redraw()
end

-- Your gold on hand (in gold), or nil where the game doesn't say.
function Profit.Gold()
	local f = _G.GetMoney
	local c = f and f()
	return type(c) == "number" and c / 10000 or nil
end

-- The gold the plan may spend (the share of your gold), and your gold; nil, nil where the game
-- doesn't say how much you have (then no limit).
function Profit.Spendable()
	local have = Profit.Gold()
	if not have then return nil, nil end
	return have * Profit.Share() / 100, have
end

-- Whether the Profit tab is on show now: Glowey's Recipes' API.Showing (4.1.1). An older Recipes
-- without it: taken as showing (Redraw then only draws what's open, as before).
local function Showing()
	local f = R.Showing
	if type(f) ~= "function" then return true end
	return f("profit") == true
end
Profit._Showing = Showing

-- Your gold changed: the plan is drawn again (once, a moment after a run of purchases), only
-- while the Profit tab is on show. Shown later, the page is drawn then, from the gold of that
-- moment (Page.lua reads Profit.Spendable at each draw), so nothing is missed.
do
	local due = false
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_MONEY")
	watch:SetScript("OnEvent", function()
		if due or not Showing() then return end
		due = true
		local after = _G.C_Timer and _G.C_Timer.After
		local function Go()
			due = false
			if Showing() then R.Redraw() end
		end
		if after then after(0.5, Go) else Go() end
	end)
end

-- ---------------------------------------------------------------------------------------------
-- The recipes and what they make
-- ---------------------------------------------------------------------------------------------

local Cooldown = R.Cooldown

-- A recipe with a cooldown: seconds until it's ready (0: ready) and that wait as text, from
-- Glowey's Recipes' cooldowns (R.ReadyIn); nil for one without (or a Glowey's Recipes without
-- R.ReadyIn: then nothing is said of it, and it's taken as ready).
function Profit.Cooling(spell)
	local f = R.ReadyIn
	if type(f) ~= "function" then return nil end
	return f(spell)
end

-- Whether an item binds when it's made (the game's bind type 1, bound on pickup): it can't be sold
-- on the Auction House, so it's no part of Profit; and whether the game has the item's data yet.
-- (Without it the bind type isn't known: taken as sellable meanwhile, and the search keeps it in
-- found.unsure, so it's looked at again when it comes: Profit.Peek.)
function Profit.Bound(itemID)
	local name, _, _, _, _, bind = R.ItemInfo(itemID)
	return bind == 1, name ~= nil
end
local Bound = Profit.Bound

-- itemID -> { spell, ... } of the open profession: who makes a material (made once a working-out).
local function MakersOf(line)
	local out = {}
	for spell, data in pairs(R.Recipes()) do
		local o = data[1] == line and data[4]
		if type(o) == "table" and o[1] then
			local list = out[o[1]] or {}
			out[o[1]] = list
			list[#list + 1] = spell
		end
	end
	return out
end

-- How a recipe you don't know is learned: cost, "trainer" | "vendor" | "auction", or nil.
local function Learn(spell, data)
	local c = R.TrainerCost(spell)
	if c then return c, "trainer" end
	if data[5] then
		local v = R.Vendor(data[5])
		local a = R.Price(data[5])
		if v and (not a or v <= a) then return v, "vendor" end
		if a then return a, "auction" end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Working it out
-- ---------------------------------------------------------------------------------------------

local function Clock()
	local f = _G.debugprofilestop
	return f and f() or os.clock() * 1000
end
local co, sliceFrom
local function Slice()
	if not co or coroutine.running() ~= co then return end
	if Clock() - sliceFrom >= SLICE_MS then
		coroutine.yield()
		sliceFrom = Clock()
	end
end

-- The whole search: { rows = { row, ... } best profit first, stats = { checked, priced, costed },
-- unit = fn(itemID) -> copper, how ("buy" | spell made with), makers, unsure = { itemID, ... } }.
-- row: { spell, itemID, each, cost, sale (all a craft makes, after the cut), profit, margin,
-- complete, known, learn, learnHow, learnAt, suspect, cooldown, signal, takes (crafts), matTrend,
-- stale }.
local function Search(line, scope)
	local known = R.Known()
	local auto = setmetatable({}, { __index = function(t, spell)
		local v = R.Automatic(spell)
		t[spell] = v
		return v
	end })
	local mine = R.Faction()
	local mats = {}       -- spell -> its materials (R.Materials copies them: once a search)
	local function Materials(spell)
		local m = mats[spell]
		if not m then
			m = R.Materials(spell)
			mats[spell] = m
		end
		return m
	end
	local makers = MakersOf(line)
	-- (Your skill in this profession: a recipe you don't know is listed once you could learn it.)
	local prof = R.Profession()
	local skill = prof and prof.line == line and tonumber(prof.skill) or nil
	local book = ns.Market and ns.Market.Book()
	local recorded = {}
	local function Record(itemID)
		if book and not recorded[itemID] then
			recorded[itemID] = true
			ns.Market.Record(itemID, book)
		end
	end
	-- One of a material: the cheaper of buying and making it (a recipe of yours, DEPTH down).
	local units, hows, busy = {}, {}, {}
	local function Unit(itemID, depth)
		depth = depth or DEPTH
		local kept = units[itemID]
		if kept ~= nil and depth == DEPTH then return kept or nil, hows[itemID] end
		Record(itemID)
		local best, how = R.Unit(itemID), "buy"
		if depth > 0 and not busy[itemID] then
			busy[itemID] = true
			for _, spell in ipairs(makers[itemID] or {}) do
				if known[spell] or auto[spell] then
					local total, ok = 0, true
					for _, m in ipairs(Materials(spell)) do
						local u = Unit(m[1], depth - 1)
						if not u then ok = false break end
						total = total + u * m[2]
					end
					local _, each = R.Output(spell)
					local u = total / max(1, each or 1)
					if ok and (not best or u < best) then best, how = u, spell end
				end
			end
			busy[itemID] = nil
		end
		if depth == DEPTH then
			units[itemID] = best or false
			hows[itemID] = how
		end
		return best, how
	end
	local rows, stats = {}, { checked = 0, priced = 0, costed = 0 }
	local unsure = {}     -- what's taken as sellable before the game had its data (its bind type)
	local function Sellable(itemID)
		local bound, sure = Bound(itemID)
		if not sure then unsure[#unsure + 1] = itemID end
		return not bound
	end
	for spell, data in pairs(R.Recipes()) do
		Slice()
		if data[1] == line then
			local variant = R.VariantFaction(spell)
			local isKnown = (known[spell] or auto[spell]) and true or false
			local learn, learnHow
			if not isKnown and scope == "all" then
				local at = R.LearnAt(spell)
				if skill and type(at) == "number" and at <= skill then learn, learnHow = Learn(spell, data) end
			end
			local itemID, each = R.Output(spell)
			if itemID and (not variant or variant == mine) and (isKnown or learnHow) and Sellable(itemID) then
				stats.checked = stats.checked + 1
				Record(itemID)
				local sell, signal = ns.Market.SellPrice(itemID)
				if sell then
					stats.priced = stats.priced + 1
					local cost, complete, now, usual = 0, true, 0, 0
					for _, m in ipairs(Materials(spell)) do
						local u, how = Unit(m[1])
						if u then
							cost = cost + u * m[2]
							-- (The materials' trend: the ones bought, against their usual price.)
							local s = how == "buy" and ns.Market.Signal(m[1])
							if s and s.usual then
								now, usual = now + u * m[2], usual + s.usual * m[2]
							end
						else
							complete = false
						end
					end
					if complete and cost > 0 then stats.costed = stats.costed + 1 end
					each = each or 1
					local sale = sell * each * (1 - Profit.CUT)
					if complete and cost > 0 and sale > cost then
						local cd = Cooldown(spell)
						-- (Crafts: what the market takes, over what a craft makes; none when nothing says.)
						local t = ns.Market.Takes(itemID)
						local takes = t > 0 and max(1, ceil(t / each)) or 0
						if cd then takes = min(takes, 1) end
						rows[#rows + 1] = { spell = spell, itemID = itemID, each = each, cost = cost, sale = sale,
							profit = sale - cost, margin = (sale - cost) / cost, complete = true, known = isKnown,
							learn = learn, learnHow = learnHow, learnAt = R.LearnAt(spell),
							suspect = sale > cost * WILD, cooldown = cd, signal = signal, takes = takes,
							matTrend = usual > 0 and (now - usual) / usual or nil,
							stale = R.Stale(itemID) or false }
					end
				end
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.profit ~= b.profit then return a.profit > b.profit end
		return a.spell < b.spell
	end)
	return { rows = rows, stats = stats, unit = Unit, materials = Materials, makers = makers, line = line,
		unsure = unsure }
end

-- ---------------------------------------------------------------------------------------------
-- The plan
-- ---------------------------------------------------------------------------------------------

-- What n crafts of a recipe take, the made materials broken down as the search priced them:
-- buy (itemID -> count) and make ({ { spell, crafts } } in the order to make them, deepest first).
local function Takes(found, spell, n, buy, make, depth)
	depth = depth or 0
	for _, m in ipairs(found.materials(spell)) do
		local need = m[2] * n
		local _, how = found.unit(m[1])
		if type(how) == "number" and depth < DEPTH then
			local _, each = R.Output(how)
			local crafts = ceil(need / max(1, each or 1))
			Takes(found, how, crafts, buy, make, depth + 1)
			make[#make + 1] = { spell = how, crafts = crafts }
		else
			buy[m[1]] = (buy[m[1]] or 0) + need
		end
	end
end

-- What buying these costs, after `bought` (itemID -> already planned: their cheapest steps are
-- taken). nil when something has no price.
local function BuyCost(buy, bought)
	local total = 0
	for itemID, count in pairs(buy) do
		local c = R.BuyCost(itemID, count, bought[itemID] or 0)
		if not c then return nil end
		total = total + c
	end
	return total
end

-- Each item the plan makes is counted once: sold, or used by another pick, never both. Queued, the
-- crafting queue takes what its own crafts make off what it has you buy (Glowey's Recipes' Queue:
-- "a bolt queued before the shirt that uses it covers the shirt's bolts"), so where one pick buys a
-- material another pick makes to sell, that many are used rather than sold and aren't bought. The
-- selling pick's sale and the buying pick's cost drop to match (the dearest ones are the ones not
-- bought); the plan's totals follow. A selling pick left with no profit by that (its crafts would
-- only stand in for what's cheaper bought) leaves the plan, and the rest is settled again.
-- Returns the copper no longer spent.
local function Settle(out, bought)
	local spent0 = out.cost
	while true do
		local sells = {}          -- itemID -> { pick, ... }: the picks that make it to sell
		for _, p in ipairs(out.picks) do
			p.cost, p.profit = p.cost0, p.profit0
			local id = p.row.itemID
			sells[id] = sells[id] or {}
			table.insert(sells[id], p)
		end
		local losing
		for itemID, list in pairs(sells) do
			local total = bought[itemID] or 0
			if total > 0 then
				-- (Counted as the queue counts what a craft makes: at least one, whole ones.)
				local made = 0
				for _, p in ipairs(list) do made = made + p.n * max(1, floor(p.row.each)) end
				local used = min(made, total)
				local full = R.BuyCost(itemID, total, 0)
				local rest = total - used > 0 and R.BuyCost(itemID, total - used, 0) or 0
				if used > 0 and full and rest then
					local spared = max(0, full - rest)
					for _, p in ipairs(list) do
						-- (The sale lost: this pick's share of what's used, at its sale price for one.)
						local share = p.n * max(1, floor(p.row.each)) / made
						p.profit = p.profit - used * share * p.row.sale / p.row.each
					end
					for _, p in ipairs(out.picks) do
						local n = p.buy and p.buy[itemID]
						if n and n > 0 then
							local cut = spared * n / total
							p.cost, p.profit = p.cost - cut, p.profit + cut
						end
					end
					for _, p in ipairs(list) do
						if p.profit <= 0 and not losing then losing = p end
					end
				end
			end
		end
		if not losing then break end
		for i, p in ipairs(out.picks) do
			if p == losing then
				table.remove(out.picks, i)
				break
			end
		end
		for itemID, count in pairs(losing.buy or {}) do
			bought[itemID] = max(0, (bought[itemID] or 0) - count)
		end
	end
	out.cost, out.profit = 0, 0
	for _, p in ipairs(out.picks) do out.cost, out.profit = out.cost + p.cost, out.profit + p.profit end
	return spent0 - out.cost
end

-- Whether a recipe is cooling down now (Profit.Cooling over a row's cooldown flag).
local function CoolingNow(r)
	if not r.cooldown then return false end
	local s = Profit.Cooling(r.spell)
	return s ~= nil and s > 0
end

-- The plan for this budget (gold; nil: no limit, 0: nothing to spend) from a search: { picks = { { row, n, cost, profit,
-- make } }, cost, profit, left (gold not spent, nil without a budget), why = { [row] = "return" |
-- "sales" | "cooldown" | "budget" } (why a listed recipe you know isn't in it; a suspect price and
-- one to learn say so on their own) }. Left out: a recipe you don't know, a suspect price, a thin
-- margin, what nothing says sells, one cooling down (and what's bound when made, never a row:
-- Search). One without a usual price yet: one craft at most.
function Profit.Plan(found, budget)
	local out = { picks = {}, cost = 0, profit = 0, why = {} }
	if not found then return out end
	local why = out.why
	local left = budget and max(0, floor(budget * 10000)) or nil
	local order = {}
	for _, r in ipairs(found.rows) do
		-- (Bound: the search leaves it out; asked again for an item whose data came in since.)
		if r.known and not r.suspect and not Bound(r.itemID) then
			if r.margin < MIN_MARGIN then
				why[r] = "return"
			elseif CoolingNow(r) then
				why[r] = "cooldown"
			elseif (r.takes or 0) < 1 then
				why[r] = "sales"
			else
				order[#order + 1] = r
			end
		end
	end
	table.sort(order, function(a, b)
		if a.margin ~= b.margin then return a.margin > b.margin end
		return a.spell < b.spell
	end)
	local bought = {}
	for _, r in ipairs(order) do
		local n = r.takes
		-- (No usual price yet: one sighting, maybe one dear listing. One craft at most.)
		if not (r.signal and r.signal.usual) then n = min(n, 1) end
		if left then n = min(n, floor(left / r.cost)) end
		if left and n < 1 then why[r] = "budget" end
		while n >= 1 do
			local buy, make = {}, {}
			Takes(found, r.spell, n, buy, make)
			local cost = BuyCost(buy, bought)
			local profit = cost and (r.sale * n - cost)
			if cost and profit > 0 and (not left or cost <= left) then
				for itemID, count in pairs(buy) do bought[itemID] = (bought[itemID] or 0) + count end
				out.picks[#out.picks + 1] = { row = r, n = n, cost = cost, profit = profit, make = make, buy = buy,
					cost0 = cost, profit0 = profit }
				out.cost, out.profit = out.cost + cost, out.profit + profit
				if left then left = left - cost end
				break
			end
			-- (Dearer than the steps first said, or past the budget: fewer.)
			n = n > 1 and floor(n / 2) or 0
			if n < 1 and left then why[r] = "budget" end
		end
		if left and left < 1 then
			-- (Nothing left to spend: the rest are past the budget.)
			local seen = false
			for _, rest in ipairs(order) do
				if seen and not why[rest] then why[rest] = "budget" end
				if rest == r then seen = true end
			end
			break
		end
	end
	local saved = Settle(out, bought)
	if left then left = left + saved end
	out.left = left
	return out
end

-- A plan's picks as text (each recipe and its crafts): the same plan worked out again (new prices
-- that change nothing in it) reads the same.
local function Picks(plan)
	local parts = {}
	for _, p in ipairs(plan.picks) do parts[#parts + 1] = p.row.spell .. "x" .. p.n end
	return table.concat(parts, ",")
end
local queuedPicks         -- the last plan queued (this session)

-- Whether this plan was queued already.
function Profit.Queued(plan)
	return plan ~= nil and #plan.picks > 0 and Picks(plan) == queuedPicks
end

-- The plan into the crafting queue: what's made on the way first, then each pick. True when
-- anything was queued; false, "queued" when this plan was queued already (pressed again, nothing
-- is added twice).
function Profit.QueuePlan(plan)
	if not (plan and #plan.picks > 0) then return false end
	if Profit.Queued(plan) then return false, "queued" end
	for _, p in ipairs(plan.picks) do
		for _, m in ipairs(p.make or {}) do R.Queue(m.spell, m.crafts) end
		R.Queue(p.row.spell, p.n)
	end
	queuedPicks = Picks(plan)
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Kept answers, and the working-out spread over frames
-- ---------------------------------------------------------------------------------------------

local kept, keptKey       -- the last search, and what it was for
local wantKey             -- the search under way is for this
local driver

local function Key(line, scope)
	local known = 0
	for _ in pairs(R.Known()) do known = known + 1 end
	-- (A skill-up opens recipes to learn: with Learnable Too, the search is done again.)
	local prof = R.Profession()
	local skill = scope == "all" and prof and prof.skill or 0
	return table.concat({ tostring(line), scope, tostring(R.Version()), known, tostring(skill) }, ":")
end

local function Start(line, scope, key)
	wantKey = key
	local c
	c = coroutine.create(function()
		local found = Search(line, scope)
		if co == c then kept, keptKey = found, key end
	end)
	co = c
	if not driver then
		driver = CreateFrame("Frame")
		driver:Hide()
		driver:SetScript("OnUpdate", function(self)
			local c2 = co
			if not c2 then return self:Hide() end
			sliceFrom = Clock()
			local ok, err = coroutine.resume(c2)
			if not ok then
				co = nil
				self:Hide()
				geterrorhandler()(err)
				return
			end
			if coroutine.status(c2) == "dead" then
				co = nil
				self:Hide()
				R.Redraw()
			end
		end)
	end
	driver:Show()
end

-- The search for the open profession: the kept one when it's up to date, else the kept one (or
-- nil) and true, with a new one started. Never works the whole search out in one frame.
function Profit.Peek()
	local prof = R.Profession()
	if not prof or prof.linked then return nil end
	local scope = Profit.Scope()
	local key = Key(prof.line, scope)
	-- (What the search took as sellable before the game had its data: one that came in bound since
	-- makes the search out of date, rows, counts and plan; the page asks for them, Page.lua.)
	if kept and keptKey == key then
		local list, stale = kept.unsure, false
		for i = #(list or {}), 1, -1 do
			local bound, sure = Bound(list[i])
			if bound then stale = true end
			if sure then table.remove(list, i) end
		end
		if not stale then return kept, false end
		kept, keptKey = nil, nil
	end
	if not (co and wantKey == key) then Start(prof.line, scope, key) end
	-- (An older answer for this profession stands meanwhile: better than an empty page.)
	return kept and kept.line == prof.line and kept or nil, true
end

function Profit.Working() return co ~= nil end

-- (For the tests: the whole search at once.)
Profit._Search = Search
