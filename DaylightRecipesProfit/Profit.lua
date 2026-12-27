-- Profit: which of the open profession's recipes clear the profit floors on the Auction House, and
-- a plan of what to craft and how many for the gold put in.
-- (The idea, a whole profession searched for profit and the picks turned into a shopping list,
-- is OneForAll's Profit page, by Smoergi (GPL-3.0). Only the idea: none of its code is used, and
-- this addon is All Rights Reserved (LICENSE.md).)
-- Every number is Glowey's Recipes' (its API, minor 1: one price pipeline, one cost, one profit and
-- its floors), never worked out here a second way:
--   A row      R.Worth(spell)'s Auction House way: the sale at Glowey's Recipes' Price Basis
--              (Median, Lowest Posting or 7-Day Average: R.Basis), times what a craft makes, less
--              the Auction House's cut (5%, or 15% with Glowey's Recipes' Auction House Cut on
--              Neutral) (no deposit: paid back on a sale); each material the cheaper of buying it
--              (an Auction House price at the same basis, an Estimate, until Check Prices reads its
--              listings) and making it with a recipe of this profession the character knows, two
--              levels down (R.MakeOrBuy).
--              Listed when R.WorthIt passes: the product seen on Price Days of the last 14 and
--              priced at most 3 days ago, something listed, every material priced at most 3 days
--              ago, Least Return and Least per Craft met. A row failing only Price Days is listed
--              after them as thin (its days said) and planned for 1 craft at most: no usual price
--              means 1 craft (the owner's decision 2026-12-02, D4). The rest are one count line.
--   The plan   the best profit per craft first, each as many crafts as the market takes
--              (Market.Takes) and the budget allows, each pick checked again at its real count
--              (R.PlanCost over the whole plan: a material two picks use isn't counted cheapest
--              twice), halved until it clears Least Return and Least per Craft, dropped when it
--              can't; the whole plan must make Least per Plan, else no plan. A recipe cooling down
--              isn't planned; one with a cooldown that's ready is planned one craft at a time.
--              Queued (Profit.QueuePlan), the materials made on the way come first. What one pick
--              makes to sell and another would buy is counted once (Settle).
--   Exact      a plan's costs are Exact only when all of them are vendors' (exact, and `ah` not set).
--              Any Auction House price in an amount makes it an Estimate, also one Check Prices just
--              read (`ah` on rows, picks and the plan: words only). After Check Prices the plan is
--              worked out again from the new prices, so a pick that no longer clears the floors
--              leaves it.
-- Left out entirely: what's bound when made (Profit.Bound). Listed but not planned: a price over
-- six times its materials (a bad price more often than a bargain), what nothing says the market
-- takes, a recipe cooling down, recipes not known yet ("Known and Learnable": listed with what
-- learning costs and how many crafts pay it back).
-- Worked out a slice at a time (SLICE_MS a frame) when the Profit tab asks and the answer is
-- out of date (prices, floors, recipes known, the profession, the scope), then kept: nothing runs
-- while nobody looks. Glowey's Recipes is read through its API only (R, Core.lua).
local _, ns = ...
if not ns.ok then return end

local Profit = {}
ns.Profit = Profit

local R = ns.R
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local AH = "Auction House"  -- R.Worth's label of the Auction House way (code, not shown)
local WILD = 6              -- a sale over this many times its materials: a bad price, not planned
local DEPTH = 2             -- materials made from materials, this many levels down (R.MakeOrBuy's)
local SLICE_MS = 4

-- ---------------------------------------------------------------------------------------------
-- Settings (per account)
-- ---------------------------------------------------------------------------------------------

local function Saved() return ns.DB() end

-- "known" (the recipes known) or "all" (the ones that could be learned now too).
function Profit.Scope() return Saved().scope == "all" and "all" or "known" end
function Profit.SetScope(v)
	Saved().scope = v == "all" and "all" or nil
	R.Redraw()
end

-- The plan's budget: a share of the gold carried (percent).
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

-- Price Basis: Glowey's Recipes' setting (Options > Recipes > Prices, and this page's picker):
-- "median" | "lowest" | "average".
function Profit.Basis() return R.Basis() end
function Profit.SetBasis(key)
	local ok = R.SetBasis(key)
	R.Redraw()
	return ok
end

-- The profit floors: Glowey's Recipes' settings (Options > Glowey's Recipes > Profit Floors, and
-- this page's pickers). { margin (0.20), craft (copper), plan (copper), days }.
function Profit.Floors() return R.Floors() end

-- One floor set from a player's pick on the page: field "margin" | "craft" | "plan" | "days".
function Profit.SetFloor(field, value)
	local ok = R.SetFloor(field, value)
	R.Redraw()
	return ok
end

-- Gold on hand (in gold), or nil where the game doesn't say.
function Profit.Gold()
	local f = _G.GetMoney
	local c = f and f()
	return type(c) == "number" and c / 10000 or nil
end

-- The gold the plan may spend (the share picked), and the gold on hand; nil, nil where the game
-- doesn't say how much there is (then no limit).
function Profit.Spendable()
	local have = Profit.Gold()
	if not have then return nil, nil end
	return have * Profit.Share() / 100, have
end

-- Whether the Profit tab is on show now (R.Showing; an older Recipes without it: taken as showing).
local function Showing()
	local f = R.Showing
	if type(f) ~= "function" then return true end
	return f("profit") == true
end
Profit._Showing = Showing

-- Gold changed: the plan is drawn again (once, a moment after a run of purchases), only while the
-- Profit tab is on show. Shown later, the page is drawn then, with the gold of that moment.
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

-- A recipe with a cooldown: seconds until it's ready (0: ready) and that wait as text (R.ReadyIn);
-- nil for one without.
function Profit.Cooling(spell)
	local f = R.ReadyIn
	if type(f) ~= "function" then return nil end
	return f(spell)
end

-- Whether an item binds when it's made (bind type 1): it can't be sold, so it's no part of Profit;
-- and whether the game has the item's data yet (without it: taken as sellable meanwhile, kept in
-- found.unsure and looked at again when it comes: Profit.Peek).
function Profit.Bound(itemID)
	local name, _, _, _, _, bind = R.ItemInfo(itemID)
	return bind == 1, name ~= nil
end
local Bound = Profit.Bound

-- How a recipe not known is learned: cost, "trainer" | "vendor" | "auction", or nil. A recipe
-- item on the Auction House is priced as a plan buys it (R.PlanCost: Price Basis, one bought).
local function Learn(spell, data)
	local c = R.TrainerCost(spell)
	if c then return c, "trainer" end
	if data[5] then
		local v = R.Vendor(data[5])
		local a, _, _, how = R.PlanCost(data[5], 1)
		if how ~= "auction" then a = nil end
		if v and (not a or v <= a) then return v, "vendor" end
		if a then return a, "auction" end
	end
end

-- R.Worth's Auction House way, or nil.
local function AHWay(w)
	for _, r in ipairs(w and w.routes or {}) do
		if r.label == AH then return r end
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

-- The whole search: { rows = { row, ... } (the ones that clear the floors, best profit per craft
-- first, a suspect price last), stats = { checked, priced, costed, under,
-- old (no row: the sale's or a material's price is over three days old) }, line,
-- unsure = { itemID, ... } }. (Rows under the floors are only counted: nothing of them is drawn.)
-- row: { spell, itemID, each, cost, sale (all a craft makes, after the cut), profit, margin,
-- confidence ("sure" | "likely"), exact (costs), known, learn, learnHow, learnAt, payback (crafts
-- that pay the learning back), suspect, cooldown, signal, takes (crafts), matTrend, fails, thin
-- (only Price Days short: 1 craft at most), ah (an Auction House price is in the cost) }.
local function Search(line, scope)
	local known = R.Known()
	local mine = R.Faction()
	local prof = R.Profession()
	local skill = prof and prof.line == line and tonumber(prof.skill) or nil
	local rows, stats = {}, { checked = 0, priced = 0, costed = 0, under = 0, old = 0 }
	local unsure = {}
	local function Sellable(itemID)
		local bound, sure = Bound(itemID)
		if not sure then unsure[#unsure + 1] = itemID end
		return not bound
	end
	for spell, data in pairs(R.Recipes()) do
		Slice()
		-- (Never what the player ignores: Recipes' API, minor 3.)
		if data[1] == line and not (R.Ignored and R.Ignored(spell)) then
			local variant = R.VariantFaction(spell)
			local isKnown = (known[spell] or R.Automatic(spell)) and true or false
			local learn, learnHow
			if not isKnown and scope == "all" then
				local at = R.LearnAt(spell)
				if skill and type(at) == "number" and at <= skill then learn, learnHow = Learn(spell, data) end
			end
			local itemID = R.Output(spell)
			if itemID and (not variant or variant == mine) and (isKnown or learnHow) and Sellable(itemID) then
				stats.checked = stats.checked + 1
				local w = R.Worth(spell)
				local way = AHWay(w)
				if not (way and way.profit) then
					local _, fails = R.WorthIt(spell, AH)
					for _, why in ipairs(fails or {}) do
						if why == "age" then stats.old = stats.old + 1 break end
					end
				end
				if way then
					stats.priced = stats.priced + 1
					if way.profit then
						stats.costed = stats.costed + 1
						local ok, fails, v = R.WorthIt(spell, AH)
						local each = (w.count and w.count > 0) and w.count or 1
						local r = { spell = spell, itemID = itemID, each = each, cost = way.cost, sale = way.value,
							profit = way.profit, margin = way.margin or 0, confidence = v and v.confidence or "likely",
							exact = v and v.exact or false, ah = w.costAH == true, known = isKnown, learn = learn, learnHow = learnHow,
							learnAt = R.LearnAt(spell), suspect = way.cost > 0 and way.value > way.cost * WILD,
							cooldown = R.Cooldown(spell), signal = ns.Market.Signal(itemID), fails = fails }
						-- (Only Price Days short: thin, 1 craft at most.)
						local thin = not ok and #fails == 1 and fails[1] == "days"
						if ok or thin then
							local t = ns.Market.Takes(itemID)
							r.takes = t > 0 and max(1, ceil(t / each)) or 0
							if r.cooldown or thin then r.takes = min(r.takes, 1) end
							if thin then r.thin, r.confidence = true, "likely" end
							if learn and learn > 0 and r.profit > 0 then r.payback = ceil(learn / r.profit) end
							-- (The materials' trend: the ones bought, against their usual price.)
							local now, usual = 0, 0
							for _, m in ipairs(R.Materials(spell)) do
								local s = ns.Market.Signal(m[1])
								if s and s.now and s.usual then now, usual = now + s.now * m[2], usual + s.usual * m[2] end
							end
							r.matTrend = usual > 0 and (now - usual) / usual or nil
							rows[#rows + 1] = r
						else
							stats.under = stats.under + 1
						end
					end
				end
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.suspect ~= b.suspect then return not a.suspect end
		if (a.thin == true) ~= (b.thin == true) then return not a.thin end
		if a.profit ~= b.profit then return a.profit > b.profit end
		return a.spell < b.spell
	end)
	return { rows = rows, stats = stats, line = line, unsure = unsure }
end

-- ---------------------------------------------------------------------------------------------
-- The plan
-- ---------------------------------------------------------------------------------------------

-- What n crafts of a recipe take, made or bought as R.MakeOrBuy decides at each level (the same
-- decision the row's cost was made with): buy (itemID -> count) and make ({ { spell, crafts } } in
-- the order to make them, deepest first). A maker with a cooldown makes one craft at most; the
-- rest is bought.
local function Takes(line, spell, n, buy, make, depth)
	depth = depth or 0
	for _, m in ipairs(R.Materials(spell)) do
		local need = m[2] * n
		local _, _, _, _, how = R.MakeOrBuy(m[1], need, DEPTH - depth, line)
		if type(how) == "number" and depth < DEPTH then
			local _, each = R.Output(how)
			each = (each and each > 0) and each or 1
			local crafts = ceil(need / each)
			if R.Cooldown(how) and crafts > 1 then
				buy[m[1]] = (buy[m[1]] or 0) + max(0, need - each)
				crafts = 1
			end
			Takes(line, how, crafts, buy, make, depth + 1)
			make[#make + 1] = { spell = how, crafts = crafts }
		else
			buy[m[1]] = (buy[m[1]] or 0) + need
		end
	end
end

-- R.PlanCost's cost and exact, and how many of the n are the Auction House's (not said: all of them when
-- it prices any).
local function Units(itemID, n)
	local cost, exact, _, how, units = R.PlanCost(itemID, n)
	if type(units) ~= "number" then units = how == "auction" and n or 0 end
	return cost, exact, units
end

-- What buying these costs after `bought` (itemID -> already in the plan: the cheapest of each are
-- taken), whether every one of them is exact, and whether any of these (not of the ones before them) is
-- an Auction House one. nil when something has no price (or one over three days old).
local function BuyCost(buy, bought)
	local total, exact, ah = 0, true, false
	for itemID, count in pairs(buy) do
		local before = bought[itemID] or 0
		local all, ex, units = Units(itemID, before + count)
		if not all then return nil, false end
		local was, had, _ = 0, 0, nil
		if before > 0 then
			was, _, had = Units(itemID, before)
			if not was then return nil, false end
		end
		if units > had then ah = true end
		total, exact = total + (all - was), exact and ex == true
	end
	return total, exact, ah
end
Profit._BuyCost = BuyCost

-- A pick's numbers clear Least Return and Least per Craft.
local function Clears(profit, cost, n, floors)
	if not (profit and cost and cost > 0 and n >= 1) then return false end
	return profit / n >= floors.craft and profit / cost >= floors.margin
end

-- Each item the plan makes is counted once: sold, or used by another pick, never both. Where one
-- pick buys a material another pick makes to sell, the queue uses those rather than buy them, so
-- the selling pick's sale and the buying pick's cost drop to match (the dearest ones are the ones
-- not bought). A pick left under the floors by that leaves the plan, and the rest is settled again.
-- Returns the copper no longer spent.
local function Settle(out, bought, floors)
	local spent0 = out.cost
	while true do
		local sells = {}          -- itemID -> { pick, ... }: the picks that make it to sell
		for _, p in ipairs(out.picks) do
			p.cost, p.profit, p.ah = p.cost0, p.profit0, p.ah0
			local id = p.row.itemID
			sells[id] = sells[id] or {}
			table.insert(sells[id], p)
		end
		for itemID, list in pairs(sells) do
			local total = bought[itemID] or 0
			if total > 0 then
				-- (What a craft makes on average: the value; whole counts are the queue's.)
				local made = 0
				for _, p in ipairs(list) do made = made + p.n * p.row.each end
				local used = min(made, total)
				local full, _, fullAH = Units(itemID, total)
				local rest, restAH = 0, 0
				if total - used > 0 then
					rest, _, restAH = Units(itemID, total - used)
					if not rest then rest, restAH = 0, 0 end
				end
				if used > 0 and full then
					local spared = max(0, full - rest)
					-- (Auction House ones spared: every cost the cut goes into holds such a price.)
					local cutAH = spared > 0 and fullAH > restAH
					for _, p in ipairs(list) do
						-- (The sale lost: this pick's share of what's used, at its sale price for one.)
						local share = p.n * p.row.each / made
						p.profit = p.profit - used * share * p.row.sale / p.row.each
					end
					for _, p in ipairs(out.picks) do
						local n = p.buy and p.buy[itemID]
						if n and n > 0 then
							local cut = spared * n / total
							p.cost, p.profit = p.cost - cut, p.profit + cut
							if cutAH then p.ah = true end
						end
					end
				end
			end
		end
		local losing
		for _, p in ipairs(out.picks) do
			if not losing and not Clears(p.profit, p.cost, p.n, floors) then losing = p end
		end
		if not losing then break end
		for i, p in ipairs(out.picks) do
			if p == losing then
				table.remove(out.picks, i)
				break
			end
		end
		out.why[losing.row] = "floors"
		for itemID, count in pairs(losing.buy or {}) do
			bought[itemID] = max(0, (bought[itemID] or 0) - count)
		end
	end
	out.cost, out.profit, out.exact, out.ah = 0, 0, #out.picks > 0, false
	for _, p in ipairs(out.picks) do
		out.ah = out.ah or p.ah
		out.cost, out.profit = out.cost + p.cost, out.profit + p.profit
		out.exact = out.exact and p.exact
	end
	return spent0 - out.cost
end

-- Whether a recipe is cooling down now.
local function CoolingNow(r)
	if not r.cooldown then return false end
	local s = Profit.Cooling(r.spell)
	return s ~= nil and s > 0
end

-- The plan for this budget (gold; nil: no limit, 0: nothing to spend) from a search:
-- { picks = { { row, n, cost, profit, exact, ah, make, buy } }, cost, profit, exact, ah (an Auction
-- House price is in what is bought: the pick's cost, the plan's), left (gold not
-- spent, nil without a budget), buy (itemID -> count: what the plan buys, for Check Prices),
-- short (the profit of the best plan found when it's under Least per Plan; then no picks), why =
-- { [row] = "cooldown" | "sales" | "budget" | "floors" | "price" | "plan" } (why a listed recipe
-- known isn't in it; a suspect price and one to learn say so on their own) }.
function Profit.Plan(found, budget)
	local out = { picks = {}, cost = 0, profit = 0, why = {}, buy = {}, exact = false }
	if not found then return out end
	local floors = Profit.Floors()
	local why = out.why
	local left = budget and max(0, floor(budget * 10000)) or nil
	local order = {}
	for _, r in ipairs(found.rows) do
		if r.known and not r.suspect and not Bound(r.itemID) then
			if CoolingNow(r) then
				why[r] = "cooldown"
			elseif (r.takes or 0) < 1 then
				why[r] = "sales"
			else
				order[#order + 1] = r
			end
		end
	end
	-- (A thin row, short only on Price Days, takes budget after every row with its days behind it,
	-- as the list ranks them.)
	table.sort(order, function(a, b)
		if (a.thin == true) ~= (b.thin == true) then return not a.thin end
		if a.profit ~= b.profit then return a.profit > b.profit end
		return a.spell < b.spell
	end)
	local bought = {}
	for _, r in ipairs(order) do
		local n = r.takes
		if left and r.cost > 0 then n = min(n, floor(left / r.cost)) end
		if n < 1 then why[r] = "budget" end
		while n >= 1 do
			local buy, make = {}, {}
			Takes(found.line, r.spell, n, buy, make)
			local cost, exact, ah = BuyCost(buy, bought)
			if not cost then
				why[r] = "price"
				break
			end
			local profit = r.sale * n - cost
			local fits = not left or cost <= left
			if fits and Clears(profit, cost, n, floors) then
				for itemID, count in pairs(buy) do bought[itemID] = (bought[itemID] or 0) + count end
				out.picks[#out.picks + 1] = { row = r, n = n, cost = cost, profit = profit, exact = exact, ah = ah, make = make,
					buy = buy, cost0 = cost, profit0 = profit, ah0 = ah }
				out.cost, out.profit = out.cost + cost, out.profit + profit
				if left then left = left - cost end
				break
			end
			-- (Dearer than the estimate at this count, or past the budget: fewer.)
			n = n > 1 and floor(n / 2) or 0
			if n < 1 then why[r] = fits and "floors" or "budget" end
		end
		if left and left < 1 then
			local seen = false
			for _, rest in ipairs(order) do
				if seen and not why[rest] then why[rest] = "budget" end
				if rest == r then seen = true end
			end
			break
		end
	end
	local saved = Settle(out, bought, floors)
	if left then left = left + saved end
	out.left = left
	-- The whole plan must make Least per Plan: else no plan, and what the best one made.
	if #out.picks > 0 and out.profit < floors.plan then
		out.short = out.profit
		for _, p in ipairs(out.picks) do why[p.row] = "plan" end
		out.picks, out.cost, out.profit, out.exact, out.ah = {}, 0, 0, false, false
		if budget then out.left = max(0, floor(budget * 10000)) end
	end
	for _, p in ipairs(out.picks) do
		for itemID, count in pairs(p.buy) do out.buy[itemID] = (out.buy[itemID] or 0) + count end
	end
	return out
end

-- The best recipes to craft now, from prices at most a day old (R.Grade: "fresh"): at most BEST rows
-- of the search, in its order (best profit per craft first, the ones short on Price Days after), how
-- many recipes have a stale price (those over three days old, found.stats.old, too), and whether a shown one has a price whose
-- source keeps no age (TSM, Auctioneer, DaylightMogul: it can't be called stale or fresh). Every
-- Auction House price behind a row is judged: the sale's, and each material bought there. Asked as
-- the page is drawn, not kept with the search: a price goes stale without R.Version moving. Left out
-- as in the plan: a suspect price, what binds when made, a recipe cooling down.
local BEST = 3
local function AuctionItems(line, r)
	if r.auction then return r.auction end
	local buy, ids = {}, { r.itemID }
	Takes(line, r.spell, 1, buy, {})
	for itemID, count in pairs(buy) do
		local _, _, _, how = R.PlanCost(itemID, count)
		if how == "auction" then ids[#ids + 1] = itemID end
	end
	r.auction = ids
	return ids
end
function Profit.Best(found)
	local rows, stale, ageless = {}, found and found.stats.old or 0, false
	for _, r in ipairs(found and found.rows or {}) do
		if not r.suspect and not Bound(r.itemID) and not CoolingNow(r) then
			local old, unknown = false, false
			for _, itemID in ipairs(AuctionItems(found.line, r)) do
				local info = R.PriceInfo(itemID)
				local age = info and info.age
				if age == nil then unknown = true elseif R.Grade(age) ~= "fresh" then old = true end
			end
			if old then
				stale = stale + 1
			elseif #rows < BEST then
				rows[#rows + 1] = r
				ageless = ageless or unknown
			end
		end
	end
	return rows, stale, ageless
end

-- What a plan buys, as a list of item IDs (for Check Prices).
function Profit.BuyList(plan)
	local ids = {}
	for itemID in pairs(plan and plan.buy or {}) do ids[#ids + 1] = itemID end
	table.sort(ids)
	return ids
end

-- Check Prices on what a plan buys (at the Auction House): the plan is worked out again from the
-- prices read (R.Version moves with them), and the page drawn again. false when it can't start.
function Profit.CheckPrices(plan)
	if not (R.CanCheckPrices and R.CanCheckPrices()) then return false end
	local ids = Profit.BuyList(plan)
	if #ids == 0 then return false end
	return R.CheckPrices(ids, function() R.Redraw() end) ~= false
end

-- A plan's picks as text (each recipe and its crafts).
local function Picks(plan)
	local parts = {}
	for _, p in ipairs(plan.picks) do parts[#parts + 1] = p.row.spell .. "x" .. p.n end
	return table.concat(parts, ",")
end
-- The last plan queued (this session): { picks (Picks' text), order = { spell, ... }, want (spell -> crafts, a recipe that
-- is a pick and made on the way to another: together), at (spell -> R.Crafted when it was queued), of (each pick's spell ->
-- { spell -> crafts }: its share of want, its own crafts and its parts') }.
local last

-- Whether Recipes says what is in the queue and what was crafted off it (an older one: the picks alone are compared).
local function Counted() return R.Queued ~= nil and R.Crafted ~= nil end
-- The crafts of the last plan's recipe made since it was queued.
local function Done(spell) return R.Crafted(spell) - last.at[spell] end
-- Whether all of a pick's crafts are made.
local function Made(pick) return Done(pick) >= last.want[pick] end
-- A recipe's crafts neither made nor in the queue, for the picks not all made yet: a pick all made needs its parts no more,
-- and what was made of them went into it first.
local function Missing(spell)
	local open, spent = 0, 0
	for pick, crafts in pairs(last.of) do
		local n = crafts[spell] or 0
		if Made(pick) then spent = spent + n else open = open + n end
	end
	return open - max(0, Done(spell) - spent) - R.Queued(spell)
end

-- The same picks as the last plan queued, and not all of them made yet (then it is a new plan, offered in full).
local function Again(plan)
	if not (last and plan and #plan.picks > 0 and Picks(plan) == last.picks) then return false end
	if not Counted() then return true end
	for _, p in ipairs(plan.picks) do
		if not Made(p.row.spell) then return true end
	end
	return false
end

-- Whether this plan is queued: the same picks, and each pick's crafts still in the queue or made since. (What is made on
-- the way isn't asked for.)
function Profit.Queued(plan)
	if not Again(plan) then return false end
	for _, p in ipairs(Counted() and plan.picks or {}) do
		if Missing(p.row.spell) > 0 then return false end
	end
	return true
end

-- The plan into the crafting queue: what's made on the way first, then each pick. True when
-- anything was queued; false, "queued" when this plan was queued already. The same picks again with
-- some out of the queue: only what is missing of each recipe is added, up to the plan's count less what was made, and no
-- parts for a pick already made in full.
-- (Added at the queue's end: a part whose entry is gone comes after the pick that takes it.)
function Profit.QueuePlan(plan)
	if not (plan and #plan.picks > 0) then return false end
	if Profit.Queued(plan) then return false, "queued" end
	if Again(plan) then
		for _, spell in ipairs(last.order) do
			local missing = Missing(spell)
			if missing > 0 then R.Queue(spell, missing) end
		end
		return true
	end
	last = { picks = Picks(plan), order = {}, want = {}, at = {}, of = {} }
	local function Add(spell, crafts, pick)
		local of = last.of[pick] or {}
		last.of[pick] = of
		of[spell] = (of[spell] or 0) + crafts
		if not last.want[spell] then
			last.order[#last.order + 1] = spell
			last.at[spell] = R.Crafted and R.Crafted(spell) or 0
		end
		last.want[spell] = (last.want[spell] or 0) + crafts
		R.Queue(spell, crafts)
	end
	for _, p in ipairs(plan.picks) do
		for _, m in ipairs(p.make or {}) do Add(m.spell, m.crafts, p.row.spell) end
		Add(p.row.spell, p.n, p.row.spell)
	end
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
	local prof = R.Profession()
	local skill = scope == "all" and prof and prof.skill or 0
	local f = Profit.Floors()
	return table.concat({ tostring(line), scope, tostring(R.Version()), known, tostring(skill),
		tostring(f.margin), tostring(f.craft), tostring(f.days), tostring(R.Basis()) }, ":")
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
	return kept and kept.line == prof.line and kept or nil, true
end

function Profit.Working() return co ~= nil end

-- (For the tests: the whole search at once.)
Profit._Search = Search
