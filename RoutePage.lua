-- Glowey's Recipes: RoutePage.lua. The Route tab: the step to craft now (a card), the steps to the
-- top with each one's total cost, the ranks and specializations on the way, the totals and the
-- price state, and every profession's next step. Drawn on a doc (Doc.lua) in the window's page
-- (Window.lua, WindowLayout.lua) and the docked pane's Route tab (Pane.lua). The route itself is
-- RoutePlan.lua's (ns.Route): this file only draws its plan (the contract in RoutePlan.lua's header).
-- Route steps and the specialization pick come from Professionally Lost's guide window by
-- PinnoWasHere (its code and art used and changed with its author's permission, 2026-12-04); the
-- page itself is Recipes' own, on its Doc grid.
-- The text rules (PLAN-FINAL section 5): every amount says its scale (per Craft, Total, per Skill
-- Point, to N) in its label or the heading over it; amounts alone on the right; an unpriced or old
-- material adds nothing and is named; "Estimate" unless every cost is exact; no sale or profit here.
local _, ns = ...
if not ns.ok then return end

local Doc = ns.Doc
local L, Plural = ns.L, ns.Plural
local S = ns.state

local RoutePage = {}
ns.RoutePage = RoutePage

local picked = {}      -- line -> the step recipe the detail column shows (the player's click)
local confirm          -- { line, group, spell }: a specialization pick waiting on its Confirm Pick

local function Money(copper) return ns.Calc.Money(copper) end
-- (Doc's held-slot calls, on a doc that has them: a test's recording doc may not.)
local function Held(d, name, ...)
	local f = d[name]
	if type(f) == "function" then return f(d, ...) end
end
local function Route() return ns.Route end
-- New Layout (Preview) (WindowPreview.lua): every R1-R3 part below draws only while it is on (C3, C6).
local function Preview() return ns.Preview ~= nil and ns.Preview.On() == true end
local pickedFrom = {}  -- line -> the picked step's first skill (preview: a recipe in two steps is two picks)
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return picked, pickedFrom, confirm end, function(a, b, c) picked, pickedFrom, confirm = a, b, c end,
		function() return {}, {} end)
end

-- ---------------------------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------------------------

-- Up to four item names, then "and n More".
local function Names(ids, d)
	local out = {}
	for i, id in ipairs(ids or {}) do
		if i > 4 then
			return L["%s and %d More"]:format(table.concat(out, ", "), #ids - 4)
		end
		out[#out + 1] = (Doc.ItemName(id, d))
	end
	return table.concat(out, ", ")
end
RoutePage.Names = Names

local function LineName(line)
	local T = ns.Tips
	if T and T.LineName then return T.LineName(line) end
	return tostring(line)
end

-- The NPC of `npcs` nearest the player (Where.Nearest: your zone, then your continent by distance,
-- then elsewhere), as a name, place, its text ("Tepa, Thunder Bluff") and its id. The lists come in
-- fee or data order: the first of them can stand across the world (owner report, 2026-12-10).
local function Npc(npcs)
	local W = ns.Where
	if not W or type(npcs) ~= "table" then return nil end
	local name, place, rec
	if W.Nearest then
		name, place, rec = W.Nearest(npcs)
	elseif W.Npc then
		-- (A Where without Nearest: the first the data places.)
		for _, id in ipairs(npcs) do
			name, place = W.Npc(id)
			if name then rec = id break end
		end
	end
	if not name then return nil end
	local id = type(rec) == "table" and (rec.id or rec[1]) or rec
	return name, place, place and place.zone and (name .. ", " .. place.zone) or name, id
end
RoutePage.Npc = Npc

-- The fee at the NPC a row names: its own where the fees differ (`fees`, by id), else `fee`.
local function FeeAt(fee, fees, id)
	if type(fees) == "table" and id ~= nil and type(fees[id]) == "number" then return fees[id] end
	return fee
end

local function GoButton(name, place)
	if not (place and place.mapID and ns.Where and ns.Where.Go) then return nil end
	return { text = L["Go"], onClick = function() ns.Where.Go(name, place) end }
end

local function Known(spell)
	local W = ns.Where
	if S.line and not S.linked and W and W.KnownSet then
		local set = W.KnownSet()
		if type(set) == "table" and set[spell] then return true end
	end
	return false
end

local function Holds(item)
	local St = ns.Store
	if not (St and St.Count) then return 0 end
	local c = St.Count(item)
	return type(c) == "table" and (c.bags or 0) or 0
end

-- What the bank and the mailbox hold of an item: bank, mail.
local function Stored(item)
	local St = ns.Store
	if not (St and St.Count) then return 0, 0 end
	local c = St.Count(item)
	if type(c) ~= "table" then return 0, 0 end
	return c.bank or 0, c.mail or 0
end

-- The steps that hold a recipe (gap rows left out), and where `st` is among them.
local function Counted(plan, st)
	local n, at = 0, nil
	for _, s in ipairs(plan.steps) do
		if s.spell then
			n = n + 1
			if s == st then at = n end
		end
	end
	return at, n
end

local function CurrentStep(plan)
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > plan.skill then return st end
	end
	return nil
end

local function Range(st) return ("%d-%d"):format(st.from, st.to) end

-- ---------------------------------------------------------------------------------------------
-- The price state (shared with the recipe page: Pages.PriceState)
-- ---------------------------------------------------------------------------------------------

-- The age of the oldest Auction House price among `ids`, seconds (nil: none has an age), leaving
-- out the ids in `skip` (named already: no price, or over three days old, never in an amount).
-- With every id left out, false: no price in the amounts comes from the Auction House.
-- (The age of the price now on purpose: whatever the basis, how fresh the market reading is.)
local function OldestAge(ids, skip)
	local Calc, oldest, any = ns.Calc, nil, false
	for _, id in ipairs(ids or {}) do
		if not skip[id] then
			any = true
			local info = Calc.PriceInfo and Calc.PriceInfo(id)
			if info and info.price and type(info.age) == "number" and not (Calc.Vendor and Calc.Vendor(id)) then
				oldest = math.max(oldest or 0, info.age)
			end
		end
	end
	if not any then return false end
	return oldest
end

-- "Estimate · Prices 2 Days Old" from an age in seconds.
function RoutePage.AgeWords(age)
	if not age or age < 86400 then return L["Estimate · Prices Under a Day Old"] end
	local days = math.floor(age / 86400)
	return Plural(days, "Estimate · Prices %d Day Old", "Estimate · Prices %d Days Old"):format(days)
end

-- What Auction House prices Check Prices has all just read are: still an estimate (they change by the
-- minute), with how long ago the oldest of them was read.
function RoutePage.CheckedWords(ids)
	local Calc, oldest = ns.Calc, nil
	for _, id in ipairs(ids or {}) do
		local info = Calc.PriceInfo and Calc.PriceInfo(id)
		if info and info.price and info.grade == "exact" and type(info.age) == "number" then
			oldest = math.max(oldest or 0, info.age)
		end
	end
	if not oldest then return L["Estimate"] end
	return L["Estimate · Prices Checked %d Min Ago"]:format(math.max(1, math.floor(oldest / 60)))
end

-- What the costs above rest on: st = { exact, ah (an Auction House price is in them), unpriced =
-- { item... }, old = { item... }, items = { item... } (their prices' age), check = { item... } (what
-- Check Prices reads; items when left out), oldShown (the old ones are named on their own rows
-- already), showExact (say "Exact" when they are), said (a set shared by the price states of one
-- page: No price, Prices Over 3 Days Old and the Check Prices row are drawn once a page; that its
-- amounts are an estimate, each says itself), redraw }.
--   No Price: A, B                    (WARN)
--   Prices Over 3 Days Old: A, B      (WARN)
--   Estimate · Check Prices           (WARN, a press reads the prices: Auction House open)
--   Estimate · Prices 2 Days Old      (WARN, Auction House shut, or the page has its Check Prices row; the
--                                      age of the prices in the amounts: the unpriced and old ones named
--                                      above are not)
--   Estimate · Prices Checked 3 Min Ago  (all of them just read by Check Prices)
--   Exact                             (only with showExact, and no Auction House price in them)
function RoutePage.PriceState(d, st)
	local said = st.said or {}
	local function Say(text, ink)
		if said[text] then return end
		said[text] = true
		d:Line(text, "small", ink)
	end
	local skip = {}
	if st.unpriced and #st.unpriced > 0 then
		for _, id in ipairs(st.unpriced) do skip[id] = true end
		Say(L["No Price: %s"]:format(Names(st.unpriced, d)), "WARN")
	end
	if st.old and #st.old > 0 then
		for _, id in ipairs(st.old) do skip[id] = true end
		if not st.oldShown then Say(L["Prices Over 3 Days Old: %s"]:format(Names(st.old, d)), "WARN") end
	end
	if st.exact then
		if st.ah then d:Line(RoutePage.CheckedWords(st.items), "small", "TEXT")
		elseif st.showExact then Say(L["Exact"], "GOOD") end
		return
	end
	local P = ns.Prices
	local done, total
	if P and P.Checking then done, total = P.Checking() end
	local check = st.check or st.items
	if done then
		Say(L["Checking Prices: %d of %d"]:format(done, total), "ACCENT")
	elseif not said.check and P and P.CanCheck and P.CanCheck() and check and #check > 0 then
		-- (One Check Prices a page: the first price state's, reading what the page's amounts use.)
		said.check = true
		d:Row({ left = L["Estimate"], leftInk = "WARN", right = L["Check Prices"], rightInk = "ACCENT",
			onClick = function()
				P.Check(check, function() if st.redraw then st.redraw() elseif ns.Changed then ns.Changed() end end)
				if st.redraw then st.redraw() end
			end })
	else
		local age = OldestAge(st.items, skip)
		if age ~= false then d:Line(RoutePage.AgeWords(age), "small", "WARN") end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The card: the step to craft now
-- ---------------------------------------------------------------------------------------------

-- (Literal L[] keys, so Tools/locales.py sees every one.)
local LEARN_WORDS = { trainer = L["Learn at Trainer"], vendor = L["Buy Pattern"], rep = L["Buy Pattern"], quest = L["Quest"],
	pattern = L["Learn Pattern"] }
-- How a rank is learned, the same words on the step card and the step list: trained, or read from
-- a book or learned by a quest (Cooking, First Aid, Fishing ranks: Ranks.lua's kind).
local RANK_WORDS = { trainer = L["Train %s"], book = L["Learn %s"], quest = L["Learn %s"] }

-- "Needs Timbermaw Hold Honored": the standing a reputation pattern asks (the faction's name and
-- the standing's word the game's own), or nil.
local function RepNeed(rep)
	local W = ns.Where
	if type(rep) ~= "table" or not (W and W.Faction and W.StandingName) then return nil end
	local name = W.Faction(rep.faction)
	-- (New Layout (Preview): a faction with no standing in any source: no words, never a guess (R3; L["Open"] is the
	-- verb in every locale, DDS-12 D1). Off: as before.)
	if rep.standing == nil and Preview() then return nil end
	return L["Needs %s %s"]:format(name, W.StandingName(rep.standing))
end
RoutePage.RepNeed = RepNeed

-- R2 (preview): what learning a pattern costs in something other than gold, from the data's own text
-- (ns.RecipeVendorCosts[pattern][npc] = "<amount> <English name>", Glowey's Recipes: Data; the same text
-- Calc.CostText turns into learn.words), read before it is put in the player's language:
-- { amount, key (the English name), item (ns.CostItems' id), text (Calc.CostText's words), npc }; text
-- alone when it can't be read as "<amount> <name>" (said as it is, never summed); nil for gold or none.
-- A pattern the route prices in gold (learn.fee) is gold here too (RouteData.PatternPrice's order).
-- at: the vendor the row names (its own text first: sellers keep their own amounts). With none, or none of its own:
-- the lowest amount among the pattern's sellers in the first currency met, and that seller (DDS-15 P3-2).
local function OtherCost(learn, at)
	if type(learn) ~= "table" or not learn.item or learn.how == "trainer" then return nil end
	if type(learn.fee) == "number" and learn.fee > 0 then return nil end
	local costs = ns.RecipeVendorCosts and ns.RecipeVendorCosts[learn.item]
	if type(costs) ~= "table" then return nil end
	local function Read(npc)
		local text = costs[npc]
		if type(text) ~= "string" or text:match("^%d+ copper$") then return nil end
		local words = ns.Calc and ns.Calc.CostText and ns.Calc.CostText(text, npc) or text
		local n, what = text:match("^(%d+) (.+)$")
		if not n then return { text = words, npc = npc } end
		return { amount = tonumber(n), key = what, item = ns.CostItems and ns.CostItems[what], text = words, npc = npc }
	end
	if at ~= nil then
		local own = Read(at)
		if own then return own end
	end
	-- (The sellers the route names, then any other vendor the data prices it at, in id order.)
	local order, seen = {}, {}
	for _, npc in ipairs(learn.npcs or {}) do
		if not seen[npc] then seen[npc] = true order[#order + 1] = npc end
	end
	local named = #order
	local rest = {}
	for npc in pairs(costs) do if not seen[npc] then rest[#rest + 1] = npc end end
	table.sort(rest)
	for _, npc in ipairs(rest) do order[#order + 1] = npc end
	local best
	for i, npc in ipairs(order) do
		-- (Past the route's sellers only when none of them has a text.)
		if best and i > named then break end
		local oc = Read(npc)
		if oc then
			if not best then
				best = oc
			elseif oc.amount and best.amount and oc.key == best.key and oc.amount < best.amount then
				best = oc
			end
		end
	end
	return best
end

-- Whether the pattern's sellers ask different amounts (the step list then names the seller its words are at).
local function SellersDiffer(learn)
	local costs = type(learn) == "table" and learn.item and ns.RecipeVendorCosts and ns.RecipeVendorCosts[learn.item]
	if type(costs) ~= "table" then return false end
	local first
	for _, npc in ipairs(learn.npcs or {}) do
		local text = costs[npc]
		if type(text) == "string" then
			if first == nil then first = text elseif text ~= first then return true end
		end
	end
	return false
end
RoutePage.OtherCost = OtherCost

-- The nearest and the cheapest of a token pattern's sellers (`takes`, two or more, each with a token text): the nearest,
-- and { near, cheap, extra, pick } when it asks more than the cheapest (owner, 2026-12-21: the player chooses), else nil:
-- the nearest is suggested. extra: whole tokens more, in the nearest one's own currency (two are never compared). pick:
-- "cheapest", "nearest" or nil, not chosen yet (Route.SellerPick). Sellers as near as each other (no spot known, another
-- continent): the cheapest of them is the nearest; of those as cheap as each other, the nearest one. nil: none of them
-- placed, or the nearest's text not "<amount> <name>".
local function NearAndCheap(learn, takes)
	local W, R = ns.Where, Route()
	if not (W and W.NearestTied and W.Npc) then return nil end
	local tied = W.NearestTied(takes)
	local first = tied[1] and OtherCost(learn, tied[1].rec)
	if not (first and first.amount) then return nil end
	local function Asks(npc)
		local oc = OtherCost(learn, npc)
		return oc and oc.npc == npc and oc.key == first.key and oc.amount or nil
	end
	local near, most = tied[1].rec, first.amount
	for i = 2, #tied do
		local n = Asks(tied[i].rec)
		if n and n < most then near, most = tied[i].rec, n end
	end
	local least, lows = most, {}
	for _, npc in ipairs(takes) do
		local n = Asks(npc)
		-- (W.Npc: none of the other faction's.)
		if n and n < most and n <= least and W.Npc(npc) then
			if n < least then least, lows = n, {} end
			lows[#lows + 1] = npc
		end
	end
	if not lows[1] then return near end
	local cheap = lows[1]
	if lows[2] then
		local at = W.NearestTied(lows)
		cheap = at[1] and at[1].rec or cheap
	end
	return near, { near = near, cheap = cheap, extra = most - least, pick = R and R.SellerPick and R.SellerPick(learn.item) or nil }
end

-- The ONE seller a pattern is bought at (D14-5): every row that says what learning it costs reads this, Buy Pattern,
-- How to Get, Spent At, the step list, Patterns to N, Other Costs to N, Also Costs / Also Saves and While There, so no
-- row says one seller's amount while a total counts another's. It is the seller the learn row names, among the sellers
-- who take what the route prices it in: a gold pattern (learn.fee: a copper alternative wins, RouteData.PatternPrice,
-- director decision 2) at one with no token text, a token pattern at one with a token text. The nearest (Npc,
-- Where.Nearest: rank, distance, zone, name), except a token pattern whose nearest seller asks more than the cheapest:
-- the one the player chose, the cheapest until then (NearAndCheap; the choice returned second). None placed (no Where,
-- none of this side): the seller of the lowest amount (OtherCost with none named), which the rows then name. nil: no
-- seller at all. A trainer, or a pattern with no price texts: Npc(learn.npcs), as before.
local function PickSeller(learn)
	if type(learn) ~= "table" or type(learn.npcs) ~= "table" then return nil end
	local list = learn.npcs
	local costs = learn.how ~= "trainer" and learn.item and ns.RecipeVendorCosts and ns.RecipeVendorCosts[learn.item]
	if type(costs) == "table" then
		local gold = type(learn.fee) == "number" and learn.fee > 0
		local takes = {}
		for _, npc in ipairs(learn.npcs) do
			local text = costs[npc]
			local token = type(text) == "string" and not text:match("^%d+ copper$")
			if token ~= gold then takes[#takes + 1] = npc end
		end
		if takes[1] then list = takes end
		if takes[2] and not gold then
			local near, choice = NearAndCheap(learn, takes)
			if choice and choice.pick ~= "nearest" then return choice.cheap, choice end
			if near ~= nil then return near, choice end
		end
	end
	local _, _, _, id = Npc(list)
	if id ~= nil then return id end
	local low = OtherCost(learn)
	return low and low.npc or nil
end
local function SellerFor(learn) return (PickSeller(learn)) end
RoutePage.SellerFor = SellerFor
function RoutePage.Choice(learn) return (select(2, PickSeller(learn))) end

-- Whether a pattern still to buy waits on that choice: its amounts count the cheapest, and say so.
local function Open(learn, spell, choice)
	if not choice or choice.pick or Known(spell) then return false end
	local bank, mail = Stored(learn.item)
	return Holds(learn.item) + bank + mail == 0
end

-- The choice, under the learn row: "Multiple Sellers - Click to Choose", its menu each seller by name and price. After
-- a pick the button says the answer in short, and stays, to change it. (The button's words are no entry of the menu:
-- Doc's D:Pickers shows values[current].)
local function SellerPicker(d, learn, choice)
	local near, cheap = OtherCost(learn, choice.near), OtherCost(learn, choice.cheap)
	local nearName, cheapName = (Npc({ choice.near })), (Npc({ choice.cheap }))
	local button = L["Multiple Sellers - Click to Choose"]
	if choice.pick == "cheapest" then button = L["Cheapest"]
	elseif choice.pick == "nearest" then button = L["Nearest (%d More)"]:format(choice.extra) end
	d:Pickers({ { label = L["Sold By"], keys = { "cheapest", "nearest" }, current = "button",
		values = { button = button, cheapest = L["Cheapest: %s, %s"]:format(cheapName or "?", cheap.text),
			nearest = L["Nearest (%d More): %s, %s"]:format(choice.extra, nearName or "?", near.text) },
		onPick = function(key)
			local R = Route()
			if R and R.SetSellerPick then R.SetSellerPick(learn.item, key) end
		end } }, 4)
end

-- An other cost's name in the player's language: the item's, else the words after the amount.
local function OtherName(oc, d)
	if oc.item then
		local name = Doc.ItemName(oc.item, d)
		if name and not name:match("^Item %d+$") then return name end
	end
	return (oc.text and oc.text:match("^%d+ (.+)$")) or oc.key or oc.text or "?"
end

-- The bank (or mailbox) stop before a step: what of it is there and not in the bags, the step's
-- pattern (one not known yet) and its materials short in the bags, as "Go to Bank" with the nearest
-- banker of the character's side (Data/Banks.lua) and a Go button; "Go to Mailbox" for what only the
-- mail holds. (Owner report 2026-12-17: a pattern "In Bank" under Learn Pattern, with a grayed Take
-- Pattern, never said to go to the bank.) Counts only: Craft From Bags plans nothing here.
local function BankRows(d, st)
	local bankList, mailList = {}, {}
	local function add(item, short)
		if short <= 0 then return end
		local bank, mail = Stored(item)
		local name = Doc.ItemName(item, d) or "?"
		local fromBank = math.min(bank, short)
		if fromBank > 0 then bankList[#bankList + 1] = fromBank > 1 and ("%s x%d"):format(name, fromBank) or name end
		local fromMail = math.min(mail, short - fromBank)
		if fromMail > 0 then mailList[#mailList + 1] = fromMail > 1 and ("%s x%d"):format(name, fromMail) or name end
	end
	local learn = st.learn
	if learn and learn.item and not Known(st.spell) and Holds(learn.item) == 0 then add(learn.item, 1) end
	-- (Each item once, from the step's combined need: its own materials, those of a tool made first, then
	-- what its Still to Make parts take, by item id.)
	local all = st.all or {}
	local seen, rest = {}, {}
	local function material(item)
		local need = all.need and all.need[item]
		if not need or seen[item] then return end
		seen[item] = true
		add(item, need - Holds(item))
	end
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do material(m[1]) end
	for _, tool in ipairs(st.tools or {}) do
		for _, mat in ipairs(tool.kind == "make" and tool.mats or {}) do material(mat[1]) end
	end
	for item in pairs(all.need or {}) do
		if not seen[item] then rest[#rest + 1] = item end
	end
	table.sort(rest)
	for _, item in ipairs(rest) do material(item) end
	if #bankList > 0 then
		local side = ns.Faction and ns.Faction() or nil
		local banks = {}
		for _, id in ipairs(ns.Banks or {}) do
			local rec = ns.Npcs and ns.Npcs[id]
			local s = type(rec) == "table" and rec[2]
			if not side or not s or s == side then banks[#banks + 1] = id end
		end
		local name, place, where = Npc(banks)
		local sub = table.concat(bankList, ", ")
		if where then sub = sub .. " · " .. where end
		d:Row({ left = L["Go to Bank"], leftInk = "WARN", sub = sub, subInk = "TEXT" })
		local go = GoButton(name, place)
		if go then d:Buttons({ go }, 4) end
	end
	if #mailList > 0 then
		d:Row({ left = L["Go to Mailbox"], leftInk = "WARN", sub = table.concat(mailList, ", "), subInk = "TEXT" })
	end
end

-- The learn row of a step the character doesn't know yet: how, the fee (a trainer's or the
-- pattern's, what this character pays; a currency's count where the vendor asks one), who and a Go
-- button; a reputation pattern says the standing it needs; a pattern in the bags gets Learn Pattern
-- (the item used through a secure button, SecureOver.lua). A pattern still to buy whose nearest seller asks
-- more than the cheapest: the choice (SellerPicker; noPicker: drawn beside it already).
local function LearnRows(d, st, noButtons, noPicker)
	local learn = st.learn
	local name, place, where, npcID = Npc(learn.npcs)
	-- (The pattern's one seller, PickSeller: the row names where the totals count it. D14-5)
	local seller, choice = PickSeller(learn)
	if seller ~= nil and seller ~= npcID then
		name, place, where = Npc({ seller })
		npcID = seller
	end
	local fee = FeeAt(learn.fee, learn.fees, npcID)
	if not fee and not learn.words and learn.item and ns.Calc.Vendor then fee = ns.Calc.Vendor(learn.item) end
	local inBags = learn.item and Holds(learn.item) > 0
	local word = inBags and L["Learn Pattern"] or LEARN_WORDS[learn.how] or L["Buy Pattern"]
	-- (A currency price is words, too long for the right side: under the row, before the place.)
	local right, parts = nil, {}
	-- (Bought already, in the bank or the mailbox: Professionally Lost's "In your bank/mail".)
	local bank, mail = 0, 0
	if not inBags and learn.item then bank, mail = Stored(learn.item) end
	if bank > 0 then parts[#parts + 1] = L["In Bank"] elseif mail > 0 then parts[#parts + 1] = L["In Mail"] end
	local rightInk
	if not inBags and bank == 0 and mail == 0 then
		-- (The words at the vendor this row names, where that vendor has its own: sellers keep their own amounts.
		-- DDS-15 P3-2.)
		local here = learn.words and npcID ~= nil and OtherCost(learn, npcID)
		local said = learn.words and (here and here.npc == npcID and here.text or learn.words)
		local other = not learn.words and Preview() and OtherCost(learn, npcID)
		if fee and fee > 0 then right = Money(fee) elseif said then parts[#parts + 1] = said
		elseif other then parts[#parts + 1] = other.text
		elseif not fee and learn.item and learn.how ~= "trainer" then
			-- (A pattern with no price anywhere: said, never a silent 0. Patterns to N names it too, Totals.)
			right, rightInk = L["No Price Yet"], "WARN"
		end
	end
	parts[#parts + 1] = RepNeed(learn.rep)
	if bank > 0 or mail > 0 then word = L["Learn Pattern"] else parts[#parts + 1] = where end
	local sub = #parts > 0 and table.concat(parts, " · ") or nil
	-- (A pattern's own tooltip: the game's "Requires <profession> (n)" for learning it, beside the
	-- recipe's spell tooltip on the step row.)
	d:Row({ left = word, leftInk = "LABEL", right = right, rightInk = rightInk, sub = sub, subInk = "TEXT",
		tip = learn.item and Doc.ItemTip(learn.item) or nil })
	if choice and not noPicker and not inBags and bank == 0 and mail == 0 and not Known(st.spell) then SellerPicker(d, learn, choice) end
	local buttons = {}
	if inBags then
		local item = learn.item
		buttons[#buttons + 1] = { text = L["Learn Pattern"],
			secure = function() return { type = "item", item = "item:" .. item } end,
			after = function() if ns.Changed then ns.Changed() end end }
	end
	if bank > 0 or mail > 0 then
		local St = ns.Store
		local open = St and ((bank > 0 and St.BankOpen and St.BankOpen()) or (mail > 0 and St.MailOpen and St.MailOpen()))
		buttons[#buttons + 1] = { text = L["Take Pattern"], off = not open,
			tip = function(tip)
				tip:SetText(L["Take Pattern"])
				tip:AddLine(bank > 0 and L["Open the bank first."] or L["Open the mailbox first."], nil, nil, nil, true)
			end,
			onClick = function() if St and St.Fetch then St.Fetch(learn.item) end end }
	end
	local go = GoButton(name, place)
	if go and bank == 0 and mail == 0 then buttons[#buttons + 1] = go end
	-- (The preview's ledger of a picked step: rows only, its actions stay on the card. DDS-09 0.)
	if #buttons > 0 and not noButtons then d:Buttons(buttons, 4) end
end

-- The tools this step is the first to need (RouteData.ToolNeeds): made first, bought, or taken from
-- the bank or the mailbox. One in the bags needs no row. A tool made first: how its recipe is
-- learned when it isn't yet (the same rows as a step's: trainer and fee, or the formula's vendor,
-- price and Go), then what one craft of it takes, have/need on the right (owner route rule).
local function ToolRows(d, st)
	for _, need in ipairs(st.tools or {}) do
		local item = need.item
		local name = item and (Doc.ItemName(item, d)) or "?"
		if need.kind == "held" and item and Holds(item) == 0 then
			local bank = Stored(item)
			d:Row({ left = (bank > 0 and L["Take %s From Bank"] or L["Take %s From Mail"]):format(name), leftInk = "WARN" })
		elseif need.kind == "make" then
			d:Row({ left = L["Make %s First"]:format(name), leftInk = "WARN", sub = Doc.RecipeName(need.spell), subInk = "TEXT",
				tip = Doc.SpellTip(need.spell) })
			if need.learn and not Known(need.spell) then LearnRows(d, { learn = need.learn }) end
			for _, mat in ipairs(need.mats or {}) do
				local m, n = mat[1], mat[2]
				local mname, icon = Doc.ItemName(m, d)
				-- (Where to buy it: the vendor that sells it, else the Auction House.)
				local _, _, where = Npc(mat.npcs)
				where = where or L["Auction House"]
				-- (Owned already and not all in the bags: where it is, as Go to Bank above says.)
				if (mat[3] or Holds(m)) >= n and Holds(m) < (st.all and st.all.need and st.all.need[m] or n) then
					local bank, mail = Stored(m)
					if bank > 0 then where = L["In Bank"] elseif mail > 0 then where = L["In Mail"] end
				end
				local sub = L["For %s"]:format(name) .. " · " .. where
				d:Row({ icon = icon, left = mname, right = ("%d/%d"):format(math.min(mat[3] or Holds(m), n), n), rightInk = "VALUE",
					sub = sub, subInk = "OFF", indent = 8, tip = Doc.ItemTip(m) })
			end
		elseif need.kind == "buy" then
			local npc, place, where = Npc(need.npcs)
			d:Row({ left = L["Buy %s"]:format(name), leftInk = "WARN", right = need.price and need.price > 0 and Money(need.price) or nil,
				sub = where, subInk = "TEXT" })
			local go = GoButton(npc, place)
			if go then d:Buttons({ go }, 4) end
		elseif need.kind == "none" then
			d:Row({ left = L["Needs %s"]:format(name), leftInk = "WARN" })
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Quest gates (Professionally Lost's quest steps, made plain): a rank learned by a quest (Cooking's
-- Clamlette Surprise, First Aid's Triage, Fishing's Nat Pagle) and a specialization's quest say
-- "Quest First: <name>" in WARN until it is turned in, with "In Quest Log" once taken and "Done"
-- once turned in (C_QuestLog.IsQuestFlaggedCompleted / IsOnQuest, QuestLogDocumentation.lua on
-- Forever). QUEST_ACCEPTED and QUEST_TURNED_IN draw the page again (below), nothing else.
-- ---------------------------------------------------------------------------------------------

-- A quest's state for this character: "done" (turned in), "active" (in the quest log) or nil.
local function QuestState(id)
	local Q = rawget(_G, "C_QuestLog")
	if type(id) ~= "number" or type(Q) ~= "table" then return nil end
	local secret = rawget(_G, "issecretvalue")
	if type(Q.IsQuestFlaggedCompleted) == "function" then
		local ok, done = pcall(Q.IsQuestFlaggedCompleted, id)
		if ok and not (secret and secret(done)) and done == true then return "done" end
	end
	if type(Q.IsOnQuest) == "function" then
		local ok, on = pcall(Q.IsOnQuest, id)
		if ok and not (secret and secret(on)) and on == true then return "active" end
	end
	return nil
end
RoutePage.QuestState = QuestState

-- A quest's name: the game's (or the data's), else `fallback` (Ranks.lua's English name).
local function QuestTitle(id, fallback)
	local W = ns.Where
	local name = W and W.QuestName and type(id) == "number" and W.QuestName(id) or nil
	if (not name or name == L["Quest %d"]:format(id or 0)) and fallback then name = fallback end
	return name or (id and L["Quest %d"]:format(id)) or "?"
end

local QUEST_STATE_WORDS = { done = L["Done"], active = L["In Quest Log"] }
local QUEST_STATE_INK = { done = "GOOD", active = "VALUE" }

-- The words and ink of a quest gate: "Quest First: <name>" (WARN until turned in), its state.
local function QuestGate(id, fallback)
	local state = QuestState(id)
	return L["Quest First: %s"]:format(QuestTitle(id, fallback)), state ~= "done" and "WARN" or "TEXT",
		QUEST_STATE_WORDS[state], QUEST_STATE_INK[state]
end
RoutePage.QuestGate = QuestGate

-- The quest of a specialization spell for this side, or nil.
local function SpecQuest(spec)
	local Sp = ns.RouteSpecs
	local e = Sp and Sp.Info and Sp.Info(spec)
	return e and Sp.Quest and Sp.Quest(e) or nil
end

-- The station a step's recipe is made at (Data/Client.lua's RecipeFocus: an anvil, a forge, a loom):
-- the game's own name where it says one unmistakably (C_TradeSkillUI.GetRecipeRequirements of a
-- recipe that asks for nothing else: its one entry), kept for the session; else the client data's
-- English name (FocusNames).
local stationNames = {}
local function StationName(focus, spell)
	if stationNames[focus] then return stationNames[focus] end
	local TS = rawget(_G, "C_TradeSkillUI")
	if type(TS) == "table" and type(TS.GetRecipeRequirements) == "function" and type(spell) == "number" then
		local tools = ns.RecipeTools and ns.RecipeTools[spell]
		local ok, list = pcall(TS.GetRecipeRequirements, spell)
		local e = ok and type(list) == "table" and #list == 1 and not tools and list[1]
		local name = type(e) == "table" and e.name
		local secret = rawget(_G, "issecretvalue")
		if type(name) == "string" and name ~= "" and not (secret and secret(name)) then
			stationNames[focus] = name
			return name
		end
	end
	return ns.FocusNames and ns.FocusNames[focus] or nil
end
RoutePage.StationName = StationName

-- What holds the step back: the rank cap, the level, a specialization (WARN). A rank or
-- specialization learned by a quest says the quest first.
local BringRows
local function GateRows(d, st, plan)
	local gate = st.gate
	if gate.rank then
		local rank = gate.rank
		local name, place, where, npcID = Npc(rank.npcs)
		local how = (RANK_WORDS[rank.kind] or L["Train %s"]):format(rank.name or "")
		local fee = FeeAt(rank.fee, rank.paid, npcID)
		local right, rightInk = fee and fee > 0 and Money(fee) or nil, nil
		-- (A quest rank: the quest named, its state on the right: In Quest Log, Done.)
		if rank.kind == "quest" and rank.quest then
			local words, _, state, ink = QuestGate(rank.quest, rank.questName)
			how = words
			if state then right, rightInk = state, ink end
		end
		d:Row({ left = L["Capped at %d"]:format(rank.cap or st.from), leftInk = "WARN",
			right = right, rightInk = rightInk,
			sub = how .. (rank.skill and (" · " .. Doc.SkillAt(rank.skill, rank.level)) or "") .. (where and (" · " .. where) or ""),
			subInk = "WARN" })
		local go = GoButton(name, place)
		if go then d:Buttons({ go }, 4) end
		-- (What its quest asks to bring: the rank row's own list, plan.bring.)
		for _, row in ipairs(plan and plan.ranks or {}) do
			if row.rank and row.rank.name == rank.name and plan.bring and plan.bring[row] then BringRows(d, plan.bring[row]) end
		end
	end
	if gate.level then d:Row({ left = L["Minimum Level %d"]:format(gate.level), leftInk = "WARN" }) end
	if gate.spec then
		local q = SpecQuest(gate.spec)
		local left, ink, right, rightInk
		if q then left, ink, right, rightInk = QuestGate(q) end
		d:Row({ left = L["Needs %s"]:format(ns.SpellName(gate.spec) or tostring(gate.spec)), leftInk = "WARN",
			sub = left, subInk = ink, right = right, rightInk = rightInk })
	end
end

-- A material a vendor sells only a few of a visit (Can.Stock: EG Link's limited stock): where the step's
-- bought units come from, under its row. "Vendor Has 5" (the units planned from it: one visit's stock in
-- all, no restock assumed), then the Auction House's, or No Price Yet, for the rest (DESIGN 2.1, 5.2).
-- "(Max Qty Unknown)": nobody recorded that vendor's stock; the smallest seen elsewhere (owner, 2026-12-16).
local function StockRows(d, item, src)
	local Can = ns.Can
	local stock, guess
	if Can and Can.Stock then stock, guess = Can.Stock(item) end
	if type(stock) ~= "number" or type(src) ~= "table" then return end
	if not ((src.vendor or 0) > 0 or (src.ah or 0) > 0 or (src.none or 0) > 0) then return end
	if (src.vendor or 0) > 0 then
		local word = guess and L["Vendor Has %d (Max Qty Unknown)"] or L["Vendor Has %d"]
		d:Row({ left = word:format(stock), leftInk = "TEXT", indent = 8, right = tostring(src.vendor), rightInk = "VALUE" })
	end
	if (src.ah or 0) > 0 then
		d:Row({ left = L["Auction House"], leftInk = "TEXT", indent = 8, right = tostring(src.ah), rightInk = "VALUE" })
	end
	if (src.none or 0) > 0 then
		d:Row({ left = L["No Price Yet"], leftInk = "WARN", indent = 8, right = tostring(src.none), rightInk = "WARN" })
	end
end

-- WHERE TO FARM (owner, 2026-12-18): the best zones to farm a material Gather It Yourself has the
-- character gather, by Gathering.lua's G.Farm (best first: the blacklist, faction, level and continent
-- kept; kept per item and zone there). Up to `most` of them, or nil: not a farmable material (G.Farm
-- asks the small GatherItems list first, so the gathering data is loaded only for one: DataLink, after
-- a fight), or no zone known. A fish never: its row says where it bites (Fish %d in %s).
local function FarmZones(item, most)
	local G, X = ns.Gathering, ns.RouteExtras
	if not (G and G.Farm and G.ZoneName) or (X and X.IsFish and X.IsFish(item)) then return nil end
	local out = {}
	for _, z in ipairs(G.Farm(item) or {}) do
		local name = G.ZoneName(z.zone)
		if name then out[#out + 1] = { zone = z.zone, name = name } end
		if #out >= most then break end
	end
	return out[1] and out or nil
end

-- Plan With Alts: whose a material is, by the plan's word (st.all.alt's { guid, name, kind }): "Thrall Gathers It".
function RoutePage.AltWord(a)
	local name = a.name
	if not name then
		local alt = ns.Store and ns.Store.Alts and ns.Store.Alts()[a.guid]
		name = type(alt) == "table" and alt.name or "?"
	end
	return (a.kind == "make" and L["%s Makes It"] or L["%s Gathers It"]):format(name)
end

-- The materials of a step in all: have/need on the right, the count a craft takes under it.
-- (gather: Gather It Yourself; a material it gathers, short in the bags, says its best zone: Farm in.)
local function MaterialRows(d, st, fishing, fishKnown, gather)
	local all = st.all or {}
	local X = ns.RouteExtras
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
		local item, n, made = m[1], m[2], m[3]
		local need = all.need and all.need[item]
		local name, icon = Doc.ItemName(item, d)
		local sub = L["%d per Craft"]:format(n)
		if made then sub = sub .. " · " .. L["Made on the Route"] end
		if all.gather and all.gather[item] then
			sub = sub .. " · " .. L["To Gather"]
			local zones = gather and all.gather[item] > 0 and FarmZones(item, 1)
			if zones then sub = sub .. " · " .. L["Farm in %s"]:format(zones[1].name) end
		end
		if all.make and all.make[item] then sub = sub .. " · " .. L["To Make"] end
		if all.alt and all.alt[item] then sub = sub .. " · " .. RoutePage.AltWord(all.alt[item]) end
		-- (A material the character can't get under Gather It Yourself: its reason, Can.lua.)
		for _, e in ipairs(st.needs and st.needs.items or {}) do
			if e.item == item and e.text then sub = sub .. " · " .. e.text break end
		end
		-- (Cooking's fish, with Fishing known (plan.fishKnown; nothing of fishing without it, 2026-12-16):
		-- where it bites, or bought when fish aren't planned.)
		if fishKnown and X and X.IsFish and X.IsFish(item) then
			local short = (need or 0) - (all.have and all.have[item] or 0)
			local _, zone = X.FishWater(item)
			if fishing and short > 0 and zone then
				sub = sub .. " · " .. L["Fish %d in %s"]:format(short, zone)
			elseif not fishing then
				sub = sub .. " · " .. L["Buy or Fish"]
			end
		end
		local right
		if need then right = ("%d/%d"):format(math.min(all.have and all.have[item] or 0, need), need) end
		-- (Short in the bags with more in the bank: Professionally Lost's "Bank: X xN".)
		local inBags = Holds(item)
		local bank = need and inBags < need and select(1, Stored(item)) or 0
		if bank > 0 then sub = sub .. " · " .. L["In Bank %d"]:format(bank) end
		local dust = all.src and all.src[item] and all.src[item].dust
		if dust then sub = sub .. " · " .. L["%d From Disenchanting"]:format(dust) end
		-- (An alt gathers it: said, with no number, as a list isn't for one step. The step's costs stay.)
		local owed = need and need - (all.have and all.have[item] or 0) - (all.make and all.make[item] or 0) - (dust or 0) or 0
		if owed > 0 and ns.Pages and ns.Pages.WaitWord then
			local wait = ns.Pages.WaitWord(item)
			if wait then sub = sub .. " · " .. wait end
		end
		-- (The item after the row, which D:Row doesn't read: Card Look's bars go by it. LookRoute.lua's WithBars.)
		d:Row({ icon = icon, left = name, right = right, rightInk = "VALUE", sub = sub, subInk = "OFF",
			tip = Doc.ItemTip(item) }, item)
		StockRows(d, item, all.src and all.src[item])
		-- (Who else can get what is still short, not made here, disenchanted or a vendor's: UI/AltLines.lua, which draws
		-- nothing without such an alt. As AltSources' Wanted.)
		local AL = ns.AltLines
		if AL and AL.Item and need then
			local src = all.src and all.src[item] or {}
			local short = need - (all.have and all.have[item] or 0) - (all.make and all.make[item] or 0) - (src.dust or 0) - (src.vendor or 0)
			if short > 0 then AL.Item(d, item, 8) end
		end
	end
end

-- A cost row: the amount, or "No Price Yet" when nothing in it has a usable price (a known part of
-- 0 is no cost, as the recipe page says it: Pages.lua Cost per Craft).
-- The owned materials a route uses, by where they came from (RoutePlan's total.owned: Origins.lua), each
-- taken off Total Purchase Cost: gathered (what it saves), bought earlier (worth now, what was paid in
-- its name and tooltip: already paid for, not savings), unknown (owned before this was kept). ah: the
-- total they are part of is an estimate, so named one.
local function OwnedRows(d, owned, ah)
	if type(owned) ~= "table" then return end
	if (owned.gathered or 0) > 0 then
		d:Row({ left = L["Gathered (Saves)"], leftInk = "GOOD", indent = 8, right = Money(owned.gathered), rightInk = "GOOD",
			sub = owned.gatheredAH and L["Estimate"] or nil, subInk = "OFF" })
	end
	if (owned.bought or 0) > 0 then
		local paidKnown = (owned.unpaid or 0) == 0 and (owned.paid or 0) > 0
		d:Row({ left = paidKnown and L["Bought Earlier (Paid %s)"]:format(Money(owned.paid)) or L["Bought Earlier"],
			leftInk = "TEXT", indent = 8, right = Money(owned.bought), rightInk = "TEXT",
			sub = owned.boughtAH and L["Worth Now (Estimate)"] or nil, subInk = "OFF",
			tip = function(tip)
				tip:SetText(L["Bought Earlier"])
				tip:AddDoubleLine(owned.boughtAH and L["Worth Now (Estimate)"] or L["Worth Now"], Money(owned.bought), 1, 1, 1, 1, 1, 1)
				if (owned.paid or 0) > 0 then tip:AddDoubleLine(L["Paid"], Money(owned.paid), 1, 1, 1, 1, 1, 1) end
				if (owned.unpaid or 0) > 0 then
					tip:AddLine(L["%d Bought with No Price Recorded"]:format(owned.unpaid), nil, nil, nil, true)
				end
				tip:AddLine(ah and L["Already paid for: not savings. Part of Total Purchase Estimate."]
					or L["Already paid for: not savings. Part of Total Purchase Cost."], nil, nil, nil, true)
			end })
	end
	if (owned.unknown or 0) > 0 then
		d:Row({ left = L["Owned, Origin Unknown"], leftInk = "OFF", indent = 8, right = Money(owned.unknown), rightInk = "OFF",
			sub = owned.unknownAH and L["Worth Now (Estimate)"] or nil, subInk = "OFF",
			tip = function(tip)
				tip:SetText(L["Owned, Origin Unknown"])
				tip:AddLine(L["Owned before Glowey's Recipes kept where materials came from, or got by mail, trade or the account bank."], nil, nil, nil, true)
			end })
	end
end

local function CostRow(d, known, whole, cost, missing)
	if missing and (cost or 0) <= 0 then
		d:Row({ left = whole, leftInk = "LABEL", right = L["No Price Yet"], rightInk = "WARN" })
	else
		d:Row({ left = missing and known or whole, leftInk = "LABEL", right = Money(cost) })
	end
end

-- PM: the "or" recipes' fees, optional (RouteGuide.TrainStops: stop.optional, never in the training): spell -> fee.
local function OptionalFees(plan)
	local fees = {}
	for _, stop in ipairs(plan.visits or {}) do
		for spell, fee in pairs(not stop.pattern and stop.optional or {}) do fees[spell] = fees[spell] or fee end
	end
	return fees
end

-- What the step pays trainers: its recipe when a trainer teaches it, the rank its cap waits on (a
-- trainer's or a book's, as the route's totals count it), and a tool's recipe a trainer teaches;
-- each at the fee of the trainer the card names.
local function TrainingCost(st)
	local sum = 0
	local learn = st.learn
	if learn and learn.how == "trainer" then
		local _, _, _, npcID = Npc(learn.npcs)
		sum = sum + (FeeAt(learn.fee, learn.fees, npcID) or 0)
	end
	local rank = st.gate and st.gate.rank
	if rank and (rank.kind == "trainer" or rank.kind == "book") then
		local _, _, _, npcID = Npc(rank.npcs)
		sum = sum + (FeeAt(rank.fee, rank.paid, npcID) or 0)
	end
	for _, need in ipairs(st.tools or {}) do
		local l = need.kind == "make" and need.learn
		if l and l.how == "trainer" then sum = sum + (l.fee or 0) end
	end
	return sum
end

-- The step's money rows (never a stand-in: a step with an unpriced or old material says "Known"; an
-- amount with an Auction House price in it says "Estimate", the plan's ah flags).
local function MoneyRows(d, st, gather)
	local per, all = st.perCraft or {}, st.all or {}
	local missing = #(per.unpriced or {}) + #(per.old or {}) > 0
	local toBuyWord = all.toBuyAH and L["Still to Buy (Estimate)"] or L["Still to Buy"]
	if gather then
		if (all.toBuy or 0) > 0 then d:Row({ left = toBuyWord, leftInk = "LABEL", right = Money(all.toBuy) }) end
		return
	end
	if per.cost then
		CostRow(d, per.ah and L["Known Cost per Craft (Estimate)"] or L["Known Cost per Craft"],
			per.ah and L["Cost per Craft (Estimate)"] or L["Cost per Craft"], per.cost, missing)
	end
	-- (Total Purchase Cost: every material the step uses, bought; Still to Buy under it when owned
	-- materials take some off: owner, 2026-12-15. The step's owned rows by origin are the route's totals'.)
	if all.cost then
		CostRow(d, all.ah and L["Known Purchase Estimate"] or L["Known Purchase Cost"],
			all.ah and L["Total Purchase Estimate"] or L["Total Purchase Cost"], all.cost, missing)
		if all.toBuy and all.toBuy ~= all.cost then
			CostRow(d, all.toBuyAH and L["Still to Buy (Known, Estimate)"] or L["Still to Buy (Known Prices)"], toBuyWord, all.toBuy, missing)
		end
	end
	if st.perPoint and not missing then
		d:Row({ left = all.ah and L["Cost per Skill Point (Estimate)"] or L["Cost per Skill Point"], leftInk = "LABEL", right = Money(st.perPoint) })
		-- (Why not all guaranteed points: what the cheapest recipe sure to give one costs there.)
		local o = st.other
		if o then
			d:Row({ left = L["Some Crafts Give No Point"], leftInk = "LABEL", subInk = "TEXT",
				sub = o.none and L["No sure recipe at this skill."]
					or (o.ah and L["Sure Recipe: %s, %s per Point (Estimate)"] or L["Sure Recipe: %s, %s per Point"]):format(Doc.RecipeName(o.spell), Money(o.each)),
				tip = o.spell and Doc.SpellTip(o.spell) or nil })
		end
	end
end

-- What Check Prices reads for a step: its bought materials and the ones with no price.
local function StepItems(st)
	local out, seen = {}, {}
	local function add(id)
		if not seen[id] then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
		if not m[3] then add(m[1]) end
	end
	return out
end

-- Whether the amount a step shows has an Auction House price in it: what is still bought in Gather It
-- Yourself, else the whole step's (RoutePlan's flags).
local function StepAH(all, gather)
	if gather and all.toBuy then return all.toBuyAH == true end
	return all.ah == true
end

-- What a step costs as the step list says it: copper (what is still bought in Gather It Yourself, else the whole step's;
-- nil: not worked out), whether a material of it has no usable price, and whether an Auction House price is in it.
local function StepCost(plan, st)
	local gather, all, per = plan.mode == "gather", st.all or {}, st.perCraft or {}
	return gather and all.toBuy or all.cost, #(per.unpriced or {}) + #(per.old or {}) > 0, StepAH(all, gather)
end

-- The rank rows by the step they come before (its place in plan.steps; one past the last: after them all).
local function StopsAt(plan)
	local at = {}
	for _, row in ipairs(plan.ranks or {}) do
		local i = row.before or 1
		at[i] = at[i] or {}
		table.insert(at[i], row)
	end
	return at
end

-- Every item Check Prices reads for the route: each step's (StepItems), the current step's first.
local function RouteItems(plan, first)
	local out, seen = {}, {}
	local function add(st)
		for _, id in ipairs(StepItems(st)) do
			if not seen[id] then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end
	if first then add(first) end
	for _, st in ipairs(plan.steps) do add(st) end
	return out
end

-- No step applies (the route's end, or no allowed recipe gives the next point): the learned
-- recipes that still give points (plan.fallbacks: RoutePlan's Fallbacks, Professionally Lost's
-- Fallback list), each with its skill-up chance; "Can Make n" when the bags hold the materials.
-- A click shows the recipe, as a step's does.
local function FallbackRows(d, plan, ctx, line)
	local list = plan.fallbacks
	if type(list) ~= "table" or #list == 0 then return end
	d:Gap(4)
	d:Row({ left = L["Known Recipes Still Giving Skill"], leftInk = "LABEL", right = L["Chance"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local spell = e.spell
		d:Row({ left = Doc.RecipeName(spell), leftInk = "TEXT", right = Doc.Pct(math.min(1, e.chance or 0)),
			rightInk = (e.chance or 0) >= 1 and "GOOD" or "VALUE",
			sub = (e.can or 0) > 0 and L["Can Make %d"]:format(e.can) or nil, subInk = "OFF", tip = Doc.SpellTip(spell),
			onClick = function() RoutePage.Pick(line, spell, ctx) end })
	end
end

-- Craft From Bags (plan.bags: RoutePlan's BagCrafts, owner decision 2026-12-16): above the steps, in
-- both modes, the learned recipes that still give points and that the owned materials make now, each
-- with its skill-up chance and how many. A click shows the recipe, as a fallback row's does.
local function BagRows(d, plan, ctx, line)
	local list = plan.bags
	if type(list) ~= "table" or #list == 0 then return end
	d:Gap(6)
	d:Row({ left = L["Craft From Bags"], leftInk = "LABEL", right = L["Chance"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local spell = e.spell
		d:Row({ left = Doc.RecipeName(spell), leftInk = "TEXT", right = Doc.Pct(math.min(1, e.chance or 0)),
			rightInk = (e.chance or 0) >= 1 and "GOOD" or "VALUE",
			sub = L["Can Make %d"]:format(e.can or 0), subInk = "OFF", tip = Doc.SpellTip(spell),
			onClick = function() RoutePage.Pick(line, spell, ctx) end })
	end
end

-- A step on a pattern not learned yet (not limited stock): what to craft if the pattern can't be
-- had (st.fallback: a known or trainer recipe over the step's points; Professionally Lost's
-- "If you can't get the pattern above").
local function PatternFallbackRows(d, st, ctx, line)
	local f = st.fallback
	if type(f) ~= "table" or not f.spell then return end
	d:Row({ left = L["No Pattern? Or Craft"], leftInk = "LABEL" })
	local parts = {}
	if f.upto and f.upto < st.to then parts[#parts + 1] = L["Until Skill %d"]:format(f.upto) end
	if not f.learned then parts[#parts + 1] = L["Learn at Trainer"] end
	d:Row({ left = Doc.RecipeName(f.spell), leftInk = "TEXT", indent = 8, right = L["About %d"]:format(f.crafts or 0),
		rightInk = "VALUE", sub = #parts > 0 and table.concat(parts, " · ") or nil, subInk = "OFF", tip = Doc.SpellTip(f.spell),
		onClick = function() RoutePage.Pick(line, f.spell, ctx) end })
end

-- How often a limited pattern's vendors restock (Data/VendorLimited.lua's VendorRestock, CMaNGOS
-- classic-db incrtime: Professionally Lost's "Restocks every ~2 h"): "Restocks Every ~2 Hours",
-- "~20 Min-2 Hours" across vendors that differ, or "Restocks Over Time" without a known interval.
local function Span(secs)
	if secs < 3600 then return L["%d Min"]:format(math.max(1, math.floor(secs / 60 + 0.5))) end
	if secs >= 2 * 86400 then return L["%d Days"]:format(math.floor(secs / 86400 + 0.5)) end
	local h = math.floor(secs / 1800 + 0.5) / 2
	-- (By h == 1: ns.Plural takes the whole part alone, so 1.5 would read as one.)
	return Plural(h == 1 and 1 or math.max(2, h), "%s Hour", "%s Hours"):format(h == math.floor(h) and ("%d"):format(h) or ("%.1f"):format(h))
end
function RoutePage.RestockText(item)
	local r = item and ns.VendorRestock and ns.VendorRestock[item]
	if type(r) ~= "table" then return L["Restocks Over Time"] end
	local lo, hi = Span(r[1]), Span(r[2])
	return L["Restocks Every ~%s"]:format(lo == hi and lo or (lo .. "-" .. hi))
end

-- ---------------------------------------------------------------------------------------------
-- The route's extras (RouteExtras.lua: Professionally Lost's side crafts, supplements, "While
-- you're there" and the dust its gear gives Enchanting), on the step card
-- ---------------------------------------------------------------------------------------------

local function CraftsWord(n) return Plural(n, "%d Craft", "%d Crafts"):format(n) end

-- Why the step differs from the plan without the character's other professions (st.cause:
-- RoutePlan's Plain, Professionally Lost's "Changed because..."): which, and what each gives it.
local function CauseWords(cause)
	local names = {}
	for _, l in ipairs(cause.lines or {}) do names[#names + 1] = LineName(l) end
	return table.concat(names, ", ")
end
local function CauseRows(d, st)
	local cause = st.cause
	if type(cause) ~= "table" or #(cause.lines or {}) == 0 then return end
	local parts, seen = {}, {}
	for _, it in ipairs(cause.items or {}) do
		if not seen[it.item] then
			seen[it.item] = true
			local word = it.kind == "gather" and L["%s Gathers %s"] or L["%s Makes %s"]
			parts[#parts + 1] = word:format(LineName(it.line), (Doc.ItemName(it.item, d)))
		end
	end
	for _, l in ipairs(cause.lines) do
		if l == 333 and not seen.dust then
			seen.dust = true
			parts[#parts + 1] = L["Its Gear Disenchants for Enchanting"]
		end
	end
	d:Row({ left = L["Changed by %s"]:format(CauseWords(cause)), leftInk = "LABEL", sub = table.concat(parts, " · "), subInk = "TEXT" })
end

-- Cooking: a recipe without fish beside a fish step (st.noFish), or, fish left out of the plan,
-- the fish recipe for the step's points (st.withFish).
local function FishRows(d, st, ctx, line)
	local f, label = st.noFish, L["No Fish? Or Craft"]
	if not f then f, label = st.withFish, L["With Fishing: Or Craft"] end
	if type(f) ~= "table" or not f.spell then return end
	d:Row({ left = label, leftInk = "LABEL" })
	local parts = {}
	if f.upto then parts[#parts + 1] = L["Until Skill %d"]:format(f.upto) end
	if not f.learned then parts[#parts + 1] = L["Learn at Trainer"] end
	d:Row({ left = Doc.RecipeName(f.spell), leftInk = "TEXT", indent = 8, right = L["About %d"]:format(f.crafts or 0),
		rightInk = "VALUE", sub = #parts > 0 and table.concat(parts, " · ") or nil, subInk = "OFF", tip = Doc.SpellTip(f.spell),
		onClick = function() RoutePage.Pick(line, f.spell, ctx) end })
end

-- A stock-only material the bags hold, used by a known recipe instead of the step (st.side).
local function SideRows(d, st, ctx, line)
	local s = st.side
	if type(s) ~= "table" or not s.spell then return end
	d:Row({ left = L["Or Craft Instead"], leftInk = "LABEL" })
	local parts = { L["Uses %s in Bags"]:format((Doc.ItemName(s.rare, d))) }
	if s.upto then parts[#parts + 1] = L["Until Skill %d"]:format(s.upto) end
	d:Row({ left = Doc.RecipeName(s.spell), leftInk = "TEXT", indent = 8, right = CraftsWord(s.crafts or 0), rightInk = "VALUE",
		sub = table.concat(parts, " · "), subInk = "OFF", tip = Doc.SpellTip(s.spell),
		onClick = function() RoutePage.Pick(line, s.spell, ctx) end })
end

-- Known (or trainer) recipes giving points now from loot already in the bags (st.supplements).
local function SupplementRows(d, st, ctx, line, skill)
	local list = st.supplements
	if type(list) ~= "table" or #list == 0 then return end
	d:Row({ left = L["Extra Points From Loot in Bags"], leftInk = "LABEL" })
	local from = math.max(skill or 0, st.from)
	for _, s in ipairs(list) do
		-- (Under one point expected, RouteExtras' Play: the skill alone, never "150-150".)
		local upto = math.floor(from + (s.points or 0))
		local parts = { L["Skill %s"]:format(upto > from and ("%d-%d"):format(from, upto) or tostring(from)) }
		if s.covers then parts[#parts + 1] = L["Covers the Step"] end
		if not s.learned then parts[#parts + 1] = L["Learn at Trainer"] end
		d:Row({ left = Doc.RecipeName(s.spell), leftInk = "TEXT", indent = 8, right = CraftsWord(s.crafts or 0), rightInk = "VALUE",
			sub = table.concat(parts, " · "), subInk = "OFF", tip = Doc.SpellTip(s.spell),
			onClick = function() RoutePage.Pick(line, s.spell, ctx) end })
	end
end

-- A step sending the player to a far trainer or vendor: what else that town has for the routes.
local function TripRows(d, plan, st, line)
	local R, X = Route(), ns.RouteExtras
	if not (X and X.Trip and R and R.Kept) then return end
	local k = R.Kept(line)
	if not k then return end
	local others = {}
	for _, other in ipairs(R.KeptLines and R.KeptLines() or {}) do
		local ok = other ~= line and R.Kept(other)
		if ok then others[#others + 1] = { line = other, plan = ok.plan, guide = ok.ctx.guide } end
	end
	local level = UnitLevel and UnitLevel("player")
	-- (A token pattern's town: the seller the learn row names, PickSeller. Others: the nearest, as X.Trip finds it.)
	local seller = st.learn and st.learn.words and SellerFor(st.learn) or nil
	local trip = X.Trip(plan, st, k.ctx.guide, others, type(level) == "number" and level or nil, nil, seller)
	if not trip then return end
	local function names(list) return X.Names(list, function(spell) return Doc.RecipeName(spell) end) end
	d:Row({ left = L["While There"], leftInk = "LABEL" })
	if #trip.train > 0 then d:Row({ left = L["Train"], leftInk = "TEXT", indent = 8, sub = names(trip.train), subInk = "OFF" }) end
	if #trip.buy > 0 then d:Row({ left = L["Buy Pattern"], leftInk = "TEXT", indent = 8, sub = names(trip.buy), subInk = "OFF" }) end
	for _, o in ipairs(trip.others) do
		d:Row({ left = L["%s Trainer"]:format(LineName(o.line)), leftInk = "TEXT", indent = 8, sub = names(o.items), subInk = "OFF" })
	end
	if trip.gold > 0 then
		d:Row({ left = L["Total Trip Cost"], leftInk = "LABEL", indent = 8, right = Money(trip.gold),
			sub = trip.unpriced and L["Plus the Patterns"] or nil, subInk = "WARN" })
	end
end

-- What the step's gear disenchants into that Enchanting's route still needs (Plan for Enchanting).
local function DustRows(d, st, line)
	local R, X = Route(), ns.RouteExtras
	if not (X and X.DustFor and R and R.EnchantWants and R.Kept) then return end
	local k = R.Kept(line)
	local dust = k and X.DustFor(k.ctx.guide, st.spell, R.EnchantWants(line))
	if not dust then return end
	local parts = {}
	for _, pair in ipairs(dust) do parts[#parts + 1] = ("%s x%d"):format((Doc.ItemName(pair[1], d)), pair[2]) end
	d:Row({ left = L["Disenchant for Enchanting"], leftInk = "GOOD", sub = table.concat(parts, ", "), subInk = "TEXT" })
end

-- ---------------------------------------------------------------------------------------------
-- THE STEP LEDGER (owner request R1, 2026-12-20): what a step takes and why, the same rows for the card
-- (the current step) and, with New Layout (Preview) on, for any step picked. Only numbers the route put
-- on the step (st.crafts, ups, keep, makeMore, all, perCraft, perPoint, other, all.costOf) and the page's
-- own savings (plan.better / least / offer); the chance per point from the route's own formula. No
-- buttons in the preview's parts: inspecting a step crafts, buys, queues and switches nothing.
-- ---------------------------------------------------------------------------------------------

-- The chance one craft gives a point at `skill` (points per craft: the chance times the recipe's ups) and
-- the skill it turns gray at: RouteGuide.Chance (RouteGuide.lua:38-40) on the kept solve's own recipe
-- record (the thresholds and Overtime st.crafts was counted with, RouteGuide.Crafts :43-57), else
-- Calc.ChanceAt (Calc.lua:297-303: the same formula, Calc.ChanceFor :289, on Calc.RouteThresholds). nil
-- when neither knows the recipe. k: Route.Kept(line), when the caller has it.
local function PointChance(line, spell, skill, k)
	local R, G = Route(), ns.RouteGuide
	k = k or (R and R.Kept and R.Kept(line))
	local recipes = k and k.ctx and k.ctx.guide and k.ctx.guide.recipes
	local r = type(recipes) == "table" and recipes[spell] or nil
	if r and r.yellow and r.grey and G and G.Chance then return G.Chance(r, skill) * (r.ups or 1), r.grey end
	local C = ns.Calc
	if C and C.ChanceAt and C.RouteThresholds then
		local p, per = C.ChanceAt(spell, skill)
		if p then return per or p, (select(4, C.RouteThresholds(spell))) end
	end
	return nil
end
RoutePage.PointChance = PointChance

-- "6", "7.5", "30": how many crafts a point takes on average at a chance (one decimal under 10).
local function OneIn(p)
	local n = 1 / p
	local whole = math.floor(n + 0.5)
	if n < 10 and math.abs(n - whole) > 0.05 then return ("%.1f"):format(n) end
	return tostring(whole)
end

-- The chance of a point at each skill from `from` up to the one before `to`: { { s (the skill), p (points per craft,
-- 0 when gray) }, ... } and the skill the recipe turns gray at (nil: not known). nil when any of them isn't known.
function RoutePage.ChancePoints(line, spell, from, to)
	local pts, grey, R = {}, nil, Route()
	local k = R and R.Kept and R.Kept(line)
	for s = from, to - 1 do
		local p, g = PointChance(line, spell, s, k)
		if not p then return nil end
		grey = grey or g
		pts[#pts + 1] = { s = s, p = p }
	end
	return pts, grey
end

-- The reason under Crafts when the end is slow (the step ends where the recipe turns gray), and the
-- chance per point in a fold (closed until opened; the doc keeps it): sure points as one row, the
-- last 8 others one each (9 when there are 9), two or more before them as one row, highest chance to lowest.
local function ChanceRows(d, line, st)
	if st.sure or not st.spell or not (st.to > st.from) then return end   -- luacheck: ignore 581
	local pts, grey = RoutePage.ChancePoints(line, st.spell, st.from, st.to)
	if not pts then return end
	local last = pts[#pts]
	if grey and grey <= st.to and last.p > 0 and last.p < 1 then
		d:Line(L["Turns gray at %d. At %d, about 1 craft in %s gives a point."]:format(grey, last.s, OneIn(last.p)), "small", "TEXT")
	end
	if not d:Fold({ key = "ledger-chance", title = L["Chance by Skill Point"], open = false, gap = 2 }) then return end
	local sure, chancy = {}, {}
	for _, e in ipairs(pts) do
		if e.p >= 1 then sure[#sure + 1] = e else chancy[#chancy + 1] = e end
	end
	if #sure > 0 then
		local a, b = sure[1].s, sure[#sure].s
		d:Row({ left = a == b and L["Skill %d · Every Craft"]:format(a) or L["Skill %d-%d · Every Craft"]:format(a, b),
			leftInk = "TEXT", indent = 8 })
	end
	local first = math.max(1, #chancy - 7)
	-- (One point before them: a row of its own like theirs, never "161-161".)
	if first == 2 then first = 1 end
	if first > 1 then
		local lo, hi = chancy[first - 1].p, chancy[1].p
		d:Row({ left = L["Skill %d-%d · %s to %s"]:format(chancy[1].s, chancy[first - 1].s, Doc.Pct(hi), Doc.Pct(lo)),
			leftInk = "TEXT", indent = 8 })
	end
	for i = first, #chancy do
		local e = chancy[i]
		-- (The word on the left, the number alone on the right: a short column in every language. DDS-12 D3)
		d:Row({ left = L["Skill %d · %s · Crafts"]:format(e.s, Doc.Pct(e.p)), leftInk = "TEXT", indent = 8,
			right = e.p > 0 and OneIn(e.p) or L["No Point"], rightInk = e.p > 0 and "VALUE" or "WARN" })
	end
end

-- The material that takes most of the step's cost (all.costOf: RoutePlan's own per-item sums, the same
-- ones in Total Purchase Cost), only when the plan carries them. Buy mode.
local function DriverRow(d, st, gather)
	local all = st.all or {}
	if gather or type(all.costOf) ~= "table" then return end
	local best, most = nil, 0
	for item, c in pairs(all.costOf) do
		if c > most or (c == most and best and item < best) then best, most = item, c end
	end
	if not best or most <= 0 then return end
	local name, icon = Doc.ItemName(best, d)
	local n = all.need and all.need[best]
	d:Row({ icon = icon, left = all.costAH and all.costAH[best] and L["Largest Cost (Estimate)"] or L["Largest Cost"], leftInk = "LABEL", right = Money(most),
		sub = n and ("%s x%d"):format(name, n) or name, subInk = "TEXT", tip = Doc.ItemTip(best) })
end

-- What the totals' cheaper route saves, in words: an estimate when either route has an Auction House price.
local function SavesWord(plan, claim)
	if claim.ah then
		return plan.better and L["Cheaper Route Saves (Estimate)"] or L["Cheaper Route Saves at Least (Estimate)"]
	end
	return plan.better and L["Cheaper Route Saves"] or L["Cheaper Route Saves at Least"]
end
-- (Patterns only the Auction House has: always an estimate.)
local function OfferWord(offer)
	return offer.least and L["AH Patterns Save at Least (Estimate)"] or L["AH Patterns Save (Estimate)"]
end

-- The cheaper ways the page already knows (Totals' Switch and Auction House patterns), said on the step:
-- across the whole route, never switched from here.
local function WayOutRows(d, plan)
	local claim = plan.better or plan.least
	if claim and (claim.saves or 0) > 0 then
		d:Row({ left = claim.ah and SavesWord(plan, claim)
			or plan.better and L["A Cheaper Route Saves"] or L["A Cheaper Route Saves at Least"], leftInk = "GOOD",
			right = Money(claim.saves), sub = L["Across the Route · No Switch Applied"], subInk = "TEXT" })
	end
	local offer = plan.offer
	if offer and (offer.saves or 0) > 0 then
		d:Row({ left = OfferWord(offer), leftInk = "GOOD",
			right = Money(offer.saves), sub = L["Across the Route · No Switch Applied"], subInk = "TEXT" })
	end
end

-- A map's name in the player's language (the data's uiMap ids: ns.CostItemDrops' and ns.CostItemSpenders' map), or
-- nil. Guarded as GatherFinds.lua:243-246 reads C_Map.GetMapInfo (MapDocumentation.lua): pcall, a table, a name.
local function MapName(map)
	local C = rawget(_G, "C_Map")
	if type(map) ~= "number" or type(C) ~= "table" or type(C.GetMapInfo) ~= "function" then return nil end
	local ok, info = pcall(C.GetMapInfo, map)
	if not ok or type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return nil end
	return info.name
end

-- The quests that take a price item (ns.CostItemSpenders, Glowey's Recipes: Data's candidate rows, DDS-07): said as a
-- cost of the item, never as a source. "Beads for Brerufa Takes 8 (+150 Barkskin Burrow)", and where its giver
-- stands (the data's map and spot). In GetRows' fold (preview).
local function SpenderRows(d, item)
	for _, s in ipairs(ns.CostItemSpenders and ns.CostItemSpenders[item] or {}) do
		if type(s) == "table" and type(s.quest) == "number" and type(s.amount) == "number" then
			local W = ns.Where
			local faction = s.faction and W and W.Faction and W.Faction(s.faction) or nil
			local title = QuestTitle(s.quest, s.title)
			local text = (faction and type(s.rep) == "number") and L["%s Takes %d (+%d %s)"]:format(title, s.amount, s.rep, faction)
				or L["%s Takes %d"]:format(title, s.amount)
			local zone = MapName(s.map)
			if zone and type(s.x) == "number" and type(s.y) == "number" then
				text = text .. " · " .. L["%s (%.1f, %.1f)"]:format(zone, s.x, s.y)
			elseif zone then
				text = text .. " · " .. zone
			end
			d:Row({ left = L["Also Spent On"], leftInk = "LABEL", sub = text, subInk = "TEXT" })
		end
	end
end

-- Who drops a price item (ns.CostItemDrops): each creature with the items recorded from it and its zone, said as
-- counted, never summed and never as a rate (few records; the report's 17 loots and the creatures' 21 don't agree,
-- so neither a total nor a per-creature loot count is given).
local function DropRows(d, item, name)
	local drops = ns.CostItemDrops and ns.CostItemDrops[item]
	if type(drops) ~= "table" or not drops[1] then return end
	d:Row({ left = L["Recorded Drops"], leftInk = "LABEL", sub = L["Few records: counts seen, not drop rates."], subInk = "TEXT" })
	for _, c in ipairs(drops) do
		if type(c[1]) == "number" and type(c.seen) == "number" then
			-- (The beads seen only: the rows' loot-window counts add to 21 where the evidence says 17, so no window
			-- number is shown (the data keeps it). DDS-15 P2-1.)
			local sub = L["%d %s Recorded"]:format(c.seen, name)
			local zone = MapName(c.map)
			if zone then sub = sub .. " · " .. zone end
			d:Row({ left = type(c[2]) == "string" and c[2] or L["Creature %d"]:format(c[1]), leftInk = "VALUE", indent = 8,
				sub = sub, subInk = "TEXT" })
		end
	end
end

-- Reputation bounds the data's start value is read against (EG Link game_rules standings, as DDS-07 cites them:
-- 07-data.md:138 and addendum 01 section 2): Hostile -6000..-3000, Unfriendly -3000..0. Only these two are held:
-- a start or recorded standing outside them gets no words.
local REP_FLOOR = { [2] = -6000, [3] = -3000 }
local REP_CEIL = { [2] = -3000, [3] = 0 }

-- The vendor's faction (preview), ns.VendorFaction: the standing a window of hers was recorded open at (recorded
-- working, never a proven minimum); then the player's standing now when the game gives one (Where.Faction,
-- C_Reputation.GetFactionDataByID), else the faction's starting reputation (ns.FactionStart) and how far short of
-- the recorded standing it is; and the quests that give it (ns.RepQuests), each once (whether any repeats is not
-- recorded, so nothing is said of it), a quest that takes a price item saying so. True when something was drawn.
local function VendorRepRows(d, npc, item, name)
	local vf = type(npc) == "number" and ns.VendorFaction and ns.VendorFaction[npc]
	if type(vf) ~= "table" or type(vf[1]) ~= "number" then return false end
	local W = ns.Where
	if not (W and W.Faction and W.StandingName) then return false end
	local faction, now = W.Faction(vf[1])
	local recorded = type(vf[2]) == "number" and vf[2] or nil
	local sub = recorded and L["Recorded Trading at %s"]:format(W.StandingName(recorded)) or nil
	local right
	if now then
		right = W.StandingName(now)
	else
		local start = ns.FactionStart and ns.FactionStart[vf[1]]
		local word
		for id, low in pairs(REP_FLOOR) do
			if type(start) == "number" and start >= low and start < REP_CEIL[id] then word = W.StandingName(id) end
		end
		local floor = recorded and REP_FLOOR[recorded]
		if word then
			local said = (floor and start < floor) and L["Starts %s (%d): %d Short of %s"]:format(word, start, floor - start, W.StandingName(recorded))
				or L["Starts %s (%d)"]:format(word, start)
			sub = sub and (sub .. " · " .. said) or said
		end
	end
	d:Row({ left = faction, leftInk = "VALUE", right = right and L["Now %s"]:format(right) or nil, rightInk = "VALUE",
		sub = sub, subInk = "TEXT" })
	local quests = ns.RepQuests and ns.RepQuests[vf[1]]
	if type(quests) ~= "table" or not quests[1] then return true end
	local sum = 0
	for _, q in ipairs(quests) do sum = sum + (type(q[2]) == "number" and q[2] or 0) end
	-- (A quest that takes the page's price item (`item`, said as `name`): its row says what it takes, so its
	-- reputation isn't read as free. DDS-09/10 D5.)
	local takes = {}
	for _, s in ipairs(item and ns.CostItemSpenders and ns.CostItemSpenders[item] or {}) do
		if type(s) == "table" and type(s.quest) == "number" and type(s.amount) == "number" and name then
			takes[s.quest] = L["Takes %d %s"]:format(s.amount, name)
		end
	end
	if d:Fold({ key = "ledger-rep", title = Plural(#quests, "%d Quest · +%d Reputation", "%d Quests · +%d Reputation"):format(#quests, sum),
		open = false, gap = 2, indent = 8, tip = L["Each quest counted once."] }) then
		for _, q in ipairs(quests) do
			if type(q[1]) == "number" and type(q[2]) == "number" then
				d:Row({ left = QuestTitle(q[1], q[4]), leftInk = "VALUE", right = "+" .. q[2], rightInk = "VALUE", indent = 16,
					sub = takes[q[1]], subInk = "WARN" })
			end
		end
	end
	return true
end

-- R2/R3 for one step's pattern (preview): what its other cost is (the item, where it is spent, and a quest that takes
-- it too, on show), and in one closed fold where it drops and the vendor's reputation (Glowey's Recipes: Data's
-- candidate rows; DDS-09/10 D1: the ledger's budget). Then the standing the pattern itself asks: Polestar's
-- PolestarRep (learn.rep, RouteData's LearnOf). A pattern with none there asks none (the client gates 96 recipe items;
-- PolestarRep holds 95 of them, 96 with 20253's repair: DDS-07 addendum 01): "Pattern Needs No Reputation".
local function GetRows(d, st)
	local learn = st.learn
	if type(learn) ~= "table" or Known(st.spell) then return end
	-- (The vendor the learn row names (SellerFor), so How to Get and Spent At say its own amount. D14-5)
	local oc = OtherCost(learn, SellerFor(learn))
	local name
	if oc then
		d:Heading(L["How to Get"])
		name = oc.amount and OtherName(oc, d) or oc.text
		local zones = oc.item and FarmZones(oc.item, 2)
		local sub
		if zones then
			sub = zones[2] and L["Farm in %s or %s"]:format(zones[1].name, zones[2].name) or L["Farm in %s"]:format(zones[1].name)
		end
		d:Row({ left = name, leftInk = "VALUE", right = oc.amount and tostring(oc.amount) or nil, rightInk = "VALUE",
			sub = sub, subInk = "TEXT", tip = oc.item and Doc.ItemTip(oc.item) or nil })
		local _, _, where = Npc({ oc.npc })
		if where then d:Row({ left = L["Spent At"], leftInk = "LABEL", sub = where, subInk = "TEXT" }) end
	end
	if learn.how == "trainer" or not learn.item then return end
	local rep = learn.rep
	if type(rep) == "table" and rep.faction then
		local W = ns.Where
		local faction = W and W.Faction and W.Faction(rep.faction) or tostring(rep.faction)
		local standing = rep.standing and W and W.StandingName and W.StandingName(rep.standing) or nil
		-- (No standing in any source: the row left out, never a guess or the verb "Open". DDS-12 D1)
		if standing then
			d:Row({ left = L["Standing Needed"], leftInk = "LABEL", right = standing, rightInk = "VALUE", sub = faction, subInk = "TEXT" })
		end
	else
		-- (What the data proves: the pattern itself asks no standing (the client's ItemSparse and ItemExtendedCost
		-- MinFactionID 0; PolestarRep holds the client's gated recipe items, DDS-07 addendum 01 §1). The vendor's own
		-- standing is apart: below. Vendor patterns only: a drop or quest pattern isn't bought. DDS-14 D2, DDS-15 P4(d).)
		if learn.how == "vendor" then d:Row({ left = L["Pattern Needs No Reputation"], leftInk = "LABEL" }) end
	end
	-- (Where the item drops, the quests that also take it and the vendor's faction: one fold, closed until pressed
	-- (DDS-09/10 D1: the item and Spent At stay on show). Its own key, apart from the chance fold's
	-- "ledger-chance" and the quests' "ledger-rep".)
	local npc = oc and oc.npc or (learn.npcs and learn.npcs[1])
	local drops = oc and oc.item and ns.CostItemDrops and ns.CostItemDrops[oc.item]
	local spends = oc and oc.item and ns.CostItemSpenders and ns.CostItemSpenders[oc.item]
	local vf = type(npc) == "number" and ns.VendorFaction and ns.VendorFaction[npc]
	local W = ns.Where
	local hasDrops = (type(drops) == "table" and drops[1] ~= nil) or (type(spends) == "table" and spends[1] ~= nil)
	local hasRep = type(vf) == "table" and type(vf[1]) == "number" and W and W.Faction and W.StandingName and true or false
	if not (hasDrops or hasRep) then return end
	local title = (hasDrops and hasRep) and L["Where to Farm · Reputation"] or hasDrops and L["Where to Farm"] or L["Reputation"]
	if d:Fold({ key = "ledger-get", title = title, open = false, gap = 2 }) then
		if oc and oc.item then
			DropRows(d, oc.item, name)
			SpenderRows(d, oc.item)
		end
		if hasRep then VendorRepRows(d, npc, oc and oc.item, name) end
	end
end

-- The ledger: Crafts and why (preview), Keep for Later, Make n More, then `between` (the card's learn, tool
-- and gate rows; the preview's own learn rows), Total Materials with the step's money, and (preview) what
-- costs most and the cheaper ways. Returns whether the route gathers (Gather It Yourself).
local function Ledger(d, plan, st, line, between)
	local crafts = st.crafts or 0
	local pv = Preview()
	-- (More crafts than the skill range takes: the rest are made for later steps. 5.2.0)
	d:Row({ left = L["Crafts"], leftInk = "LABEL", right = st.sure and tostring(crafts) or L["About %d"]:format(crafts),
		sub = st.ups and L["%d for Skill-Ups"]:format(st.ups) or nil, subInk = "TEXT" })
	if pv then ChanceRows(d, line, st) end
	if st.keep then
		local names = {}
		for _, spell in ipairs(st.keep.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = L["Keep %d for Later"]:format(st.keep.count), leftInk = "WARN", sub = table.concat(names, ", "), subInk = "TEXT" })
	end
	-- (Make n More: extra crafts for the later steps that use more than the step's crafts make. No
	-- skill points; their materials are in the step's Total Materials. RoutePlan's MakeMore.)
	if st.makeMore then
		local names = {}
		for _, spell in ipairs(st.makeMore.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = L["Make %d More"]:format(st.makeMore.crafts), leftInk = "WARN", sub = table.concat(names, ", "), subInk = "TEXT" })
	end
	if between then between() end
	local gather = plan.mode == "gather"
	d:Heading(L["Total Materials"])
	MaterialRows(d, st, plan.fishing, plan.fishKnown, gather)
	MoneyRows(d, st, gather)
	if pv then
		DriverRow(d, st, gather)
		WayOutRows(d, plan)
	end
	return gather
end

-- A picked step's ledger (preview): its head (Now on the current step, else where it stands), the ledger,
-- its learn rows without buttons, How to Get, and what its prices are. (The sellers' choice on a later step's: the
-- card has the current one's. Check Prices is the card's and the recipe's under it: no button of its own.)
local function StepLedger(d, plan, st, line)
	local at, n = Counted(plan, st)
	local now = st == CurrentStep(plan)
	d:Row({ left = Doc.RecipeName(st.spell), leftInk = "VALUE",
		right = now and L["Now"] or L["Step %d of %d"]:format(at or 0, n), rightInk = now and "ACCENT" or "LABEL",
		sub = L["Skill %s"]:format(Range(st)), subInk = "TEXT", tip = Doc.SpellTip(st.spell) })
	local gather = Ledger(d, plan, st, line, function()
		if st.learn and not Known(st.spell) then LearnRows(d, st, true, now) end
		GetRows(d, st)
	end)
	local all, per = st.all or {}, st.perCraft or {}
	RoutePage.PriceState(d, { exact = all.exact, ah = StepAH(all, gather), unpriced = per.unpriced, old = per.old,
		items = StepItems(st), said = { check = true }, showExact = not gather })
end

-- The step a pick means in `plan` (preview): the same recipe at the same first skill, else its first step;
-- nil for a recipe that isn't a step (a fallback's, Craft From Bags'). With no pick, the current step.
local function PickedStep(plan, line)
	local spell = picked[line]
	if not spell then return CurrentStep(plan) end
	local from, first = pickedFrom[line], nil
	for _, st in ipairs(plan.steps or {}) do
		if st.spell == spell then
			if from == nil or st.from == from then return st end
			first = first or st
		end
	end
	return first
end

-- A step on a pattern with limited stock: that, what else to craft, and the pattern's Auction House price.
local function LimitedRows(d, plan, st)
	if st.limited then
		local item = st.learn and st.learn.item
		d:Row({ left = L["Limited Stock"], leftInk = "WARN", sub = RoutePage.RestockText(item), subInk = "TEXT" })
		-- (PM: each one's optional fee on its own row, when a visit teaches it: in no total, no saving.)
		local optional = OptionalFees(plan)
		for _, spell in ipairs(st.ors or {}) do
			local fee = optional[spell]
			fee = fee and fee > 0 and fee or nil
			d:Row({ left = L["Or Craft: %s"]:format(Doc.RecipeName(spell)), leftInk = "TEXT", indent = 8, tip = Doc.SpellTip(spell),
				right = fee and Money(fee) or nil, rightInk = "OFF", sub = fee and L["Optional Training"] or nil, subInk = "OFF" })
		end
		-- (A pattern that trades: its Auction House price, from the one price pipeline. A vendor's price, which
		-- the pipeline answers when it is the cheaper one, is not this row's.)
		local info = item and rawget(_G, "GetItemInfo")
		local bound = info and select(14, info(item)) == 1   -- (bindType 1: binds when picked up)
		local ah, how
		if item and not bound and ns.Calc.PlanCost then
			local c, _, _, h = ns.Calc.PlanCost(item, 1)
			ah, how = c, h
		end
		if how == "auction" and ah and ah > 0 then
			d:Row({ left = L["Buy Pattern on Auction House (Estimate)"], leftInk = "TEXT", indent = 8, right = Money(ah) })
		end
	end
end

-- The current step's queue buttons, as D:Buttons takes them (nothing drawn: the doc, first, isn't used). wait: the line
-- about a route on its way (PlanOr's), or nil.
local function StepButtons(_, plan, st, line, wait)
	local crafts = st.crafts or 0
	local R = Route()
	-- (Switch pressed: the route shown is the one turned down; or a newer one is being worked out, out of a fight
	-- (Route.QueueHeld). Its buttons' tooltips say the line above the card. In a fight the route shown is queued.)
	local held = R.QueueHeld and R.QueueHeld(line, plan) or plan.switched == true
	local function Off(text)
		return held and wait and function(tip)
			tip:SetText(text)
			tip:AddLine(wait, nil, nil, nil, true)
		end or nil
	end
	local buttons = { { text = L["Queue This Step"], pool = "queue-step", off = crafts <= 0 or held, tip = Off(L["Queue This Step"]), onClick = function()
		R.QueueStep(line)
		if ns.Changed then ns.Changed() end
	end } }
	local cap = plan.cap or 0
	if cap > st.to and cap > plan.skill then
		local text = L["Queue to Skill %d"]:format(cap)
		buttons[#buttons + 1] = { text = text, pool = "queue-skill", off = held, tip = Off(text), onClick = function()
			R.Queue(line, cap)
			if ns.Changed then ns.Changed() end
		end }
	end
	return buttons
end

-- The step card for `plan` (Route.Get's), ctx: the page's (redraw). page (the whole Route page
-- under it, RoutePage.Draw): { said (the page's price-state set), check (the route's items) }.
-- wait: the line above it about a route on its way (PlanOr), or nil.
local function DrawCard(d, plan, ctx, line, page, wait)
	local st = CurrentStep(plan)
	if not st then
		local gap = plan.steps[1]
		if gap and gap.gap then
			d:Row({ left = L["No Recipe Gives Skill Here"], leftInk = "WARN", sub = L["Skill %s"]:format(Range(gap)), subInk = "TEXT" })
		else
			d:Line(L["No steps left."], "body", "OFF")
		end
		FallbackRows(d, plan, ctx, line)
		return
	end
	local at, n = Counted(plan, st)
	local icon
	local out = ns.Ask and ns.Ask("GetRecipeOutputItemData", st.spell)
	if type(out) == "table" then icon = out.icon end
	d:Row({ icon = icon, left = Doc.RecipeName(st.spell), leftInk = "VALUE", right = L["Step %d of %d"]:format(at, n),
		rightInk = "LABEL", sub = L["Skill %s"]:format(Range(st)), subInk = "TEXT", tip = Doc.SpellTip(st.spell),
		onClick = function() RoutePage.Pick(line, st.spell, ctx, st.from) end })
	-- (The step ledger, shared with the preview's picked step: above.)
	local gather = Ledger(d, plan, st, line, function()
		-- (A gap-fill step: the solve's filter refused its recipe, but nothing else gives these points.)
		if st.gapfill then d:Row({ left = L["Not Available Now"], leftInk = "WARN" }) end
		BankRows(d, st)
		if st.learn then LearnRows(d, st) end
		-- (Preview: How to Get, unless the expanded window's detail column already draws this step's ledger with it
		-- (RoutePage.Detail: the picked step, with no pick the current one). Never twice on screen. DDS-09/10 D8.)
		if Preview() then
			local Win = ns.Window
			local beside = Win and Win.Showing and Win.Mode and Win.Showing("route") and Win.Mode() == "expanded"
				and PickedStep(plan, line) == st
			if not beside then GetRows(d, st) end
		end
		if st.tools then ToolRows(d, st) end
		-- (Where it is made: an anvil, a forge, a loom; PL's crafting stations.)
		local station = st.station and StationName(st.station, st.spell)
		if station then d:Row({ left = L["Needs %s"]:format(station), leftInk = "LABEL" }) end
		if st.gate then GateRows(d, st, plan) end
	end)
	local per = st.perCraft or {}
	RoutePage.PriceState(d, { exact = st.all and st.all.exact, ah = StepAH(st.all or {}, gather), unpriced = per.unpriced, old = per.old, items = StepItems(st),
		check = page and page.check or nil, said = page and page.said or nil, showExact = not gather,
		redraw = ctx and ctx.redraw })
	local training = TrainingCost(st)
	if training > 0 then
		d:Gap(6)
		d:Row({ left = L["Total Training Cost"], leftInk = "LABEL", right = Money(training) })
	end
	LimitedRows(d, plan, st)
	CauseRows(d, st)
	PatternFallbackRows(d, st, ctx, line)
	FishRows(d, st, ctx, line)
	SideRows(d, st, ctx, line)
	SupplementRows(d, st, ctx, line, plan.skill)
	DustRows(d, st, line)
	if st.learn or (st.gate and st.gate.rank) then TripRows(d, plan, st, line) end
	d:Buttons(StepButtons(d, plan, st, line, wait))
end

-- ---------------------------------------------------------------------------------------------
-- The step list, ranks and totals
-- ---------------------------------------------------------------------------------------------

-- What a quest rank asks the player to bring (RoutePlan's plan.bring): one row each, have/need on the
-- right, what the rest costs under it (in Total Training Cost).
function BringRows(d, list)
	for _, b in ipairs(list or {}) do
		local name, icon = Doc.ItemName(b.item, d)
		local sub
		if b.cost == nil then sub = L["No Price Yet"] elseif b.cost > 0 then sub = b.ah and L["Estimate: %s"]:format(Money(b.cost)) or Money(b.cost) end
		d:Row({ icon = icon, left = name, indent = 8, right = ("%d/%d"):format(b.have, b.need), rightInk = "VALUE",
			sub = sub, subInk = b.cost == nil and "WARN" or "OFF", tip = Doc.ItemTip(b.item) })
	end
end

local function RankRow(d, row, plan)
	local rank = row.rank or {}
	local word = RANK_WORDS[rank.kind] or L["Train %s"]
	local sub
	-- (A rank a quest teaches: the quest is the row, "Learn Artisan" under it.)
	if rank.kind == "quest" and rank.quest then
		local left, ink, right, rightInk = QuestGate(rank.quest, rank.questName)
		local _, _, where = Npc(rank.npcs)
		local need = rank.skill or row.at or 0
		local parts = { word:format(rank.name or ""), Doc.SkillAt(need, rank.level) }
		if row.at and row.at > need then parts[#parts + 1] = L["Visit at Skill %d"]:format(row.at) end
		if where then parts[#parts + 1] = where end
		-- (Below the rank's level: the same words, in the warning ink.)
		local subInk = row.levelShort and "WARN" or "TEXT"
		d:Row({ left = left, leftInk = ink, right = right, rightInk = rightInk, sub = table.concat(parts, " · "), subInk = subInk })
		BringRows(d, plan and plan.bring and plan.bring[row])
		return
	end
	if rank.kind == "book" and rank.item then
		sub = (Doc.ItemName(rank.item, d))
	elseif rank.kind == "quest" and rank.questName then
		sub = L["Quest: %s"]:format(rank.questName)
	end
	local _, _, where, npcID = Npc(rank.npcs)
	local fee = FeeAt(rank.fee, rank.paid, npcID)
	if where then sub = sub and (sub .. " · " .. where) or where end
	-- (What the rank asks, then where the route plans the visit when that is later: the row stands at
	-- the visit, among the steps.)
	local need = rank.skill or row.at or 0
	local at = Doc.SkillAt(need, rank.level)
	if row.at and row.at > need then at = at .. " · " .. L["Visit at Skill %d"]:format(row.at) end
	sub = sub and (at .. " · " .. sub) or at
	local ink = row.levelShort and "WARN" or "TEXT"
	d:Row({ left = word:format(rank.name or ""), leftInk = "LABEL",
		right = fee and fee > 0 and Money(fee) or nil, sub = sub, subInk = ink })
end

local function StepList(d, plan, ctx, line, card)
	local current = CurrentStep(plan)
	local show = picked[line]
	d:Gap(6)
	d:Row({ left = L["Steps"], leftInk = "LABEL", right = L["Total Cost"], rightInk = "LABEL" })
	local ranksAt = StopsAt(plan)
	local learned = {}   -- (a recipe is learned once: only its first step says how)
	-- (What the card above says of the current step is not said again here: the rank its cap gate
	-- names, and how its recipe is learned. Only with the card drawn: the whole page.)
	local gateRank = card and current and current.gate and current.gate.rank and current.gate.rank.name
	local marked = false  -- (one row marked: the picked recipe's first step, else the current step)
	local lastStation
	-- (New Layout (Preview): Now and About N on every row, the card hides nothing; the picked step marked by
	-- its own first skill, its ledger under it where no detail column shows it.)
	local pv = Preview()
	local pickSt = pv and picked[line] and PickedStep(plan, line) or nil
	local Win = ns.Window
	local inline = pv and not (Win and Win.Mode and Win.Showing and Win.Showing("route") and Win.Mode() == "expanded")
	for i, st in ipairs(plan.steps) do
		local hideCur = card and st == current and not pv
		for _, row in ipairs(ranksAt[i] or {}) do
			if not (gateRank and row.rank and row.rank.name == gateRank) then RankRow(d, row, plan) end
		end
		if st.gap or not st.spell then
			d:Row({ left = Range(st) .. "  " .. L["No Recipe Gives Skill Here"], leftInk = "WARN" })
		else
			local amount, missing, ah = StepCost(plan, st)
			local sub
			if pv then
				local parts = {}
				if st == current then parts[#parts + 1] = L["Now"] end
				local n = st.crafts or 0
				parts[#parts + 1] = st.sure and Plural(n, "%d Craft", "%d Crafts"):format(n) or Plural(n, "About %d Craft", "About %d Crafts"):format(n)
				sub = table.concat(parts, " · ")
			end
			if st.learn and st.spell and not learned[st.spell] and not hideCur then
				local word = LEARN_WORDS[st.learn.how] or L["Buy Pattern"]
				sub = sub and (sub .. " · " .. word) or word
				-- (Preview: what the pattern costs when it isn't gold, or that it has no price. R2)
				if pv then
					-- (The pattern's one seller's amount (PickSeller, as its learn row and the totals: D14-5), and where the
					-- sellers differ, whose. P3-2. Not chosen yet: Multiple Sellers.)
					local seller, choice = PickSeller(st.learn)
					local low = OtherCost(st.learn, seller)
					local other = (low and low.text) or st.learn.words
					if other and Open(st.learn, st.spell, choice) then
						other = other .. " · " .. L["Multiple Sellers"]
					elseif low and low.npc and SellersDiffer(st.learn) then
						local who = Npc({ low.npc })
						if who then other = L["%s at %s"]:format(other, who) end
					end
					local fee = st.learn.fee
					if other then sub = sub .. " · " .. other
					elseif not (fee and fee > 0) and st.learn.item and st.learn.how ~= "trainer" and not (ns.Calc.Vendor and ns.Calc.Vendor(st.learn.item)) then
						sub = sub .. " · " .. L["No Price Yet"]
					end
				end
				local need = RepNeed(st.learn.rep)
				if need then sub = sub .. " · " .. need end
			end
			if st.spell then learned[st.spell] = true end
			-- (A station other than the step before's, and a tool to make or buy before this step: said
			-- on the card for the current step.)
			local station = st.station and st.station ~= lastStation and StationName(st.station, st.spell)
			lastStation = st.station
			if station and not hideCur then
				sub = (sub and (sub .. " · ") or "") .. L["Needs %s"]:format(station)
			end
			if not hideCur then
				for _, need in ipairs(st.tools or {}) do
					local word = (need.kind == "make" and L["Make %s First"]) or (need.kind == "buy" and L["Buy %s"]) or nil
					if word and need.item then sub = (sub and (sub .. " · ") or "") .. word:format((Doc.ItemName(need.item, d))) end
				end
			end
			-- (The amount on the right, said to be an estimate on the row itself: the list's heading scrolls away.)
			local costWord = missing and L["Known Cost"] or nil
			if amount and amount > 0 and ah then costWord = missing and L["Known Cost Estimate"] or L["Cost Estimate"] end
			if costWord then sub = (sub and (sub .. " · ") or "") .. costWord end
			if st.keep and not hideCur then
				sub = (sub and (sub .. " · ") or "") .. L["Keep %d for Later"]:format(st.keep.count)
			end
			if st.makeMore and not hideCur then
				sub = (sub and (sub .. " · ") or "") .. L["Make %d More"]:format(st.makeMore.crafts)
			end
			if st.gapfill and not hideCur then sub = (sub and (sub .. " · ") or "") .. L["Not Available Now"] end
			if st.cause and not hideCur then
				sub = (sub and (sub .. " · ") or "") .. L["Changed by %s"]:format(CauseWords(st.cause))
			end
			if st.needs and st.needs.text then sub = (sub and (sub .. " · ") or "") .. st.needs.text end
			-- (A side craft from stock on hand, said on the card for the current step.)
			if st.side and st.side.spell and not hideCur then
				sub = (sub and (sub .. " · ") or "") .. L["Or Craft: %s"]:format(Doc.RecipeName(st.side.spell))
			end
			local spell = st.spell
			local mark = not marked and ((show and spell == show) or (not show and st == current))
			if pv then mark = not marked and ((pickSt and st == pickSt) or (not pickSt and st == current)) end
			if mark then marked = true end
			-- (New Layout (Preview): the pressed row stays where it was on screen when the redraw takes away the ledger
			-- above it and stacks its own under it, as far as the page scrolls: near its top the row moves up instead, never
			-- blank space above the page (D:Keep, as the folds). While a Switch is on its way its slot is the one held: Totals.)
			local hold = pv and Held(d, "Keep", "step:" .. tostring(spell) .. ":" .. tostring(st.from)) or nil
			d:Row({ left = Range(st) .. "  " .. Doc.RecipeName(spell),
				leftInk = st == current and "VALUE" or "TEXT",
				right = amount and amount > 0 and Money(amount) or nil, sub = sub, subInk = missing and "WARN" or "OFF",
				marked = mark, tip = Doc.SpellTip(spell),
				onClick = function()
					if hold then hold() end
					RoutePage.Pick(line, spell, ctx, st.from)
				end })
			-- (Its ledger under it, stacked: no detail column to show it. The current step's is the card.)
			if pv and inline and mark and pickSt == st and not (card and st == current) then
				StepLedger(d, plan, st, line)
				d:Rule()
			end
		end
	end
	for _, row in ipairs(ranksAt[#plan.steps + 1] or {}) do RankRow(d, row, plan) end
end

-- The patterns the route buys (a step's or a tool maker's, each once, as RoutePlan's Dress counts Patterns to
-- N) that have no price anywhere: no fee, no currency, no vendor price, none held. Their item IDs. (The
-- ranking steers by a stand-in for them, RouteSolver's UNKNOWN_PRICE; the page says they have none.)
local function UnpricedPatterns(plan)
	local out, seen = {}, {}
	local Vendor = ns.Calc and ns.Calc.Vendor
	local function Add(learn, spell)
		if learn and spell and not seen[spell] and learn.how ~= "trainer" and learn.item and learn.fee == nil
			and not learn.words and not (Vendor and Vendor(learn.item)) and not (Preview() and OtherCost(learn)) then
			seen[spell] = true
			local bank, mail = Stored(learn.item)
			if Holds(learn.item) + bank + mail == 0 then out[#out + 1] = learn.item end
		end
	end
	for _, st in ipairs(plan.steps or {}) do
		Add(st.learn, st.spell)
		for _, need in ipairs(st.tools or {}) do Add(need.learn, need.spell) end
	end
	return out
end

-- The currency-priced patterns a cheaper route buys that this one doesn't, and the other way: their own words ("90
-- Merchant's Favor"), never copper (RoutePlan's Compare: claim.costs, claim.spares). nil when the routes buy the same.
-- Each at the seller its rows name (SellerFor, on the pattern's learn: claim.costsOf, claim.sparesOf, the same order),
-- worked out at each draw as theirs is; with no price at a seller, the claim's own words. One still open: Cheapest.
local function CurrencyWords(claim)
	local parts = {}
	local function Say(word, list, learns)
		if not list then return end
		local out, open = {}, false
		for i, words in ipairs(list) do
			local learn = learns and learns[i]
			local seller, choice = PickSeller(learn)
			local oc = OtherCost(learn, seller)
			out[i] = oc and oc.text or words
			if learn and Open(learn, nil, choice) then open = true end
		end
		parts[#parts + 1] = word:format(table.concat(out, ", "))
		if open then parts[#parts + 1] = L["Cheapest"] end
	end
	Say(L["Also Costs %s"], claim.costs, claim.costsOf)
	Say(L["Also Saves %s"], claim.spares, claim.sparesOf)
	return parts[1] and table.concat(parts, " · ") or nil
end

-- R2 (preview): the route's costs in something other than gold, each pattern once (as Patterns to N
-- counts them: a step's and a tool maker's) and only one still to buy (none held, in the bank or the mail):
-- { { key, amount (summed), name, item, spells, open }, ... } in the order met; words that can't be read as
-- "<amount> <name>" each a row of their own, never summed. Never turned into gold. open: one of its patterns
-- waits on the sellers' choice, counted at the cheapest.
local function OtherTotals(plan, d)
	local out, at, seen = {}, {}, {}
	local function Add(learn, spell)
		if not (learn and spell) or seen[spell] or Known(spell) then return end
		seen[spell] = true
		-- (At the seller its rows name, PickSeller: the total counts what the rows say. D14-5)
		local seller, choice = PickSeller(learn)
		local oc = OtherCost(learn, seller)
		if not oc then return end
		local bank, mail = Stored(learn.item)
		if Holds(learn.item) + bank + mail > 0 then return end
		local key = oc.amount and oc.key or ("text:" .. tostring(oc.text))
		local e = at[key]
		if not e then
			e = { key = key, amount = oc.amount and 0 or nil, name = oc.amount and OtherName(oc, d) or oc.text, item = oc.item, spells = {} }
			at[key] = e
			out[#out + 1] = e
		end
		if oc.amount then e.amount = e.amount + oc.amount end
		if choice and not choice.pick then e.open = true end
		e.spells[#e.spells + 1] = spell
	end
	for _, st in ipairs(plan.steps or {}) do
		Add(st.learn, st.spell)
		for _, need in ipairs(st.tools or {}) do Add(need.learn, need.spell) end
	end
	return out
end
RoutePage.OtherTotals = OtherTotals
local function OtherWords(e)
	local words = e.amount and L["%d %s"]:format(e.amount, e.name) or e.name
	return e.open and words .. " · " .. L["Cheapest"] or words
end
RoutePage.OtherWords = OtherWords

-- What an alt gathers of the route's materials, under the total: how many units and which. The total above keeps its cost, as
-- the route is planned without the lists. (Nothing is worked out while no list owes anything.)
local function WaitingRow(d, plan)
	local P = ns.Pages
	if not (P and P.WaitWord and P.Promised) or not ns.WorkLists or #ns.WorkLists.From() == 0 then return end
	local items, names, units = {}, {}, 0
	for _, r in ipairs(RoutePage.RouteMaterials(plan) or {}) do
		local n = math.min(math.max(0, r.need - r.held - r.make - r.dust), P.Promised(r.itemID))
		if n > 0 then
			items[r.itemID], units = true, units + n
			names[#names + 1] = (Doc.ItemName(r.itemID, d))
		end
	end
	local word = units > 0 and P.WaitWord(items)
	if word then d:Row({ left = word, leftInk = "LABEL", right = tostring(units), sub = table.concat(names, ", "), subInk = "TEXT" }) end
end

local function Totals(d, plan, ctx, line, said, wait)
	local total = plan.total or {}
	local target = total.toSkill or plan.target or plan.skill
	local gather = plan.mode == "gather"
	d:Gap(6)
	local missing = (total.unpriced or 0) + (total.old or 0) > 0
	-- A receipt (owner, 2026-12-15): every row that costs money above the line (Still to Buy, the
	-- owned materials by where they came from, training, patterns), a rule, and Total Purchase Cost as
	-- the bottom line, the sum of the rows above it. What saves money (a cheaper route, Auction House
	-- patterns) comes after, apart. Gather It Yourself: what is still bought (gathered materials are
	-- not bought), training and patterns.
	local training, patterns = total.training or 0, total.patterns or 0
	local noPrice = UnpricedPatterns(plan)
	local owned = not gather and total.toBuy and total.cost and total.toBuy ~= total.cost
	local materials = gather and (total.toBuy or 0) or (total.cost or 0)
	local above = 0
	-- (An Auction House price in an amount: its row says Estimate. anyAH: in the bottom line, the materials it
	-- counts or the quest items in the training. Then the words of the materials row.)
	local anyAH = total.trainingAH
	if gather then anyAH = anyAH or total.toBuyAH else anyAH = anyAH or total.ah end
	local function StillRow(cost, ah)
		CostRow(d, (ah and L["Still to Buy to %d (Known, Estimate)"] or L["Still to Buy to %d (Known Prices)"]):format(target),
			(ah and L["Still to Buy to %d (Estimate)"] or L["Still to Buy to %d"]):format(target), cost or 0, missing)
	end
	if gather or owned then
		StillRow(total.toBuy, total.toBuyAH)
		above = above + 1
		if owned then
			OwnedRows(d, total.owned, anyAH)
			if (total.dust or 0) > 0 then
				d:Row({ left = L["From Disenchanting (Estimate)"], leftInk = "GOOD", indent = 8, right = Money(total.dust), rightInk = "GOOD" })
			end
		end
	elseif training > 0 or patterns > 0 or #noPrice > 0 then
		-- (Nothing owned: every material is still bought, the one materials row.)
		StillRow(total.cost, total.ah)
		above = above + 1
	end
	if training > 0 then
		-- (Quest items a rank asks for are in it: RoutePlan's total.trainingAH.)
		d:Row({ left = (total.trainingAH and L["Total Training Estimate to %d"] or L["Total Training Cost to %d"]):format(target), leftInk = "LABEL", right = Money(training) })
		above = above + 1
	end
	local others = Preview() and OtherTotals(plan, d) or {}
	if #others > 0 then
		-- (Preview: the patterns paid in other things named with their amounts beside the gold and the unpriced. R2)
		local parts = {}
		for _, e in ipairs(others) do parts[#parts + 1] = OtherWords(e) end
		if #noPrice > 0 then parts[#parts + 1] = L["No Price: %s"]:format(Names(noPrice, d)) end
		d:Row({ left = L["Patterns to %d"]:format(target), leftInk = "LABEL",
			right = patterns > 0 and Money(patterns) or (#noPrice > 0 and L["No Price Yet"]) or nil,
			rightInk = (patterns <= 0 and #noPrice > 0) and "WARN" or nil,
			sub = table.concat(parts, " · "), subInk = #noPrice > 0 and "WARN" or "TEXT" })
		above = above + 1
	elseif patterns > 0 or #noPrice > 0 then
		d:Row({ left = L["Patterns to %d"]:format(target), leftInk = "LABEL",
			right = patterns > 0 and Money(patterns) or L["No Price Yet"], rightInk = patterns <= 0 and "WARN" or nil,
			sub = #noPrice > 0 and L["No Price: %s"]:format(Names(noPrice, d)) or nil, subInk = "WARN" })
		above = above + 1
	end
	if above > 0 then d:Rule() end
	-- (No material priced at all: No Price Yet, never training alone read as the whole.)
	CostRow(d, (anyAH and L["Known Purchase Estimate to %d"] or L["Known Purchase Cost to %d"]):format(target),
		(anyAH and L["Total Purchase Estimate to %d"] or L["Total Purchase Cost to %d"]):format(target),
		(missing and materials <= 0) and 0 or (materials + training + patterns), missing or #noPrice > 0)
	WaitingRow(d, plan)
	-- (Preview: each cost not in gold its own total, beside the gold one, never added to it. R2)
	if #others > 0 then
		d:Heading(L["Other Costs to %d"]:format(target))
		for _, e in ipairs(others) do
			local names = {}
			for _, spell in ipairs(e.spells) do names[#names + 1] = Doc.RecipeName(spell) end
			d:Row({ left = OtherWords(e), leftInk = e.amount and "VALUE" or "TEXT", sub = table.concat(names, ", "), subInk = "TEXT",
				tip = e.item and Doc.ItemTip(e.item) or nil })
		end
	end
	-- (Switch pressed, or its saving not said while the route is worked out again: the button stays, off. Gone, the
	-- next button drawn, a specialization's Pick, would take its frame, and a second press with it.)
	-- (A cheaper route: its saving exact (plan.better) or at least so much, some prices this route lacks (plan.least).)
	local claim = plan.better or plan.least
	local held = not claim and (plan.held or plan.switched)
	-- (Switch pressed on this page: its row and button keep their place, off, through the solve and on the route it
	-- took, so presses meant for Switch land on nothing else. Kept until the page has an offer again or the plan
	-- changes for another reason (a new solve). The page's own memory: d.state, never saved.)
	local sw = d.state.switched
	if sw and sw.line ~= line then sw = nil end
	if sw then
		if claim then
			sw = nil
		elseif not (plan.switched or plan.held or plan.stale) then
			-- (The turned-down plan back, nothing on its way: the switch never took, as when its solves fail.)
			if plan == sw.from then sw = nil else sw.to = sw.to or plan end
			if sw and plan ~= sw.to then sw = nil end
		end
		if not sw then d.state.switched = nil end
	end
	if claim or plan.offer or held or sw then d:Gap(6) end
	local items = {}
	for _, st in ipairs(plan.steps) do
		for _, id in ipairs(StepItems(st)) do items[#items + 1] = id end
	end
	RoutePage.PriceState(d, { exact = total.exact, ah = anyAH, unpriced = total.unpricedItems, old = total.oldItems, items = items, said = said,
		redraw = ctx and ctx.redraw })
	-- (Where Switch's slot begins: held on screen after its press (Doc's D:Pin), through the solve and on the route
	-- it took, whether the route above comes back longer or shorter.)
	Held(d, "Spot", "switch")
	-- (The switched row as tall as the saving row was where it stood (a language can wrap one and not the other), so
	-- what follows the slot stays put too.)
	local function SwitchedRow(tip)
		local top = d.y
		d:Row({ left = L["Switched to Cheaper Route"], leftInk = "OFF", tip = tip })
		if sw.h and d.y - top < sw.h then d:Gap(sw.h - (d.y - top)) end
	end
	if claim and (claim.saves or 0) > 0 then
		local top = d.y
		d:Row({ left = SavesWord(plan, claim), leftInk = "GOOD",
			right = Money(claim.saves), sub = CurrencyWords(claim), subInk = "TEXT" })
		local high = d.y - top
		d:Buttons({ { text = L["Switch"], pool = "switch", onClick = function()
			-- (Held until the new route lands, whatever fold or step is pressed meanwhile.)
			Held(d, "Pin", "switch", function()
				local on = d.state.switched
				return on ~= nil and not on.to
			end)
			if Route().Switch(line) then d.state.switched = { line = line, from = plan, h = high } end
			if ctx and ctx.redraw then ctx.redraw() end
		end } })
	elseif sw and not sw.to then
		-- (Its route on its way: the row, and Switch kept on its frame, off.)
		SwitchedRow(nil)
		d:Buttons({ { text = L["Switch"], pool = "switch", off = true, tip = wait and function(tip)
			tip:SetText(L["Switch"])
			tip:AddLine(wait, nil, nil, nil, true)
		end or nil } })
	elseif sw then
		-- (The route it took: the row, and the slot's frame still there, off, saying so: a press there does nothing, and
		-- a controller's cursor on it stays on a frame it can see (SmartNavigation clicks only an enabled frame).)
		local function Said(tip) tip:SetText(L["Already switched."]) end
		SwitchedRow(Said)
		d:Buttons({ { text = L["Switched"], pool = "switch", off = true, tip = Said } })
	elseif held then
		-- (Off: its tooltip says the line above the card, as the off queue buttons' do.)
		d:Buttons({ { text = L["Switch"], pool = "switch", off = true, tip = wait and function(tip)
			tip:SetText(L["Switch"])
			tip:AddLine(wait, nil, nil, nil, true)
		end or nil } })
	end
	-- (Patterns only the Auction House has: never in the route, so what they would save is said.)
	local offer = plan.offer
	if offer then
		local names = {}
		for _, spell in ipairs(offer.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		local sub = L["Pattern Estimate %s: %s"]:format(Money(offer.price), table.concat(names, ", "))
		local words = CurrencyWords(offer)
		d:Row({ left = OfferWord(offer), leftInk = "GOOD",
			right = Money(offer.saves), subInk = "TEXT", sub = words and sub .. " · " .. words or sub })
	end
end

-- ---------------------------------------------------------------------------------------------
-- Specializations: a pick in two presses (Pick, then Confirm Pick or Cancel), on the page
-- ---------------------------------------------------------------------------------------------

local GROUP_WORDS = { main = L["Specialization"], master = L["Master Specialization"] }

-- What a specialization's turn-ins cost, the items with no price, and whether an Auction House price is in it.
local function TurnInCost(e)
	local Calc = ns.Calc
	local sum, unpriced, ah = 0, {}, false
	for _, pair in ipairs(e.turnIns or {}) do
		local c, how
		if Calc.PlanCost then
			local cost, _, _, h = Calc.PlanCost(pair[1], pair[2])
			c, how = cost, h
		end
		if c then
			sum = sum + c
			if how == "auction" and c > 0 then ah = true end
		else
			unpriced[#unpriced + 1] = pair[1]
		end
	end
	return sum, unpriced, ah
end

-- The recipes a specialization unlocks, folded under it (a click shows them, another folds them
-- again; kept while the window is open): each by name, its tooltip on the mouse.
local function SpecRecipes(d, e, ctx)
	local list = e.recipes
	if type(list) ~= "table" or #list == 0 then return end
	local st = d.state
	st.specOpen = st.specOpen or {}
	local open = st.specOpen[e.spell] == true
	-- (A fold like Doc's: its row stays put, no blank space left (D:Keep).)
	local hold = Held(d, "Keep", "spec:" .. tostring(e.spell))
	d:Row({ left = L["Recipe List"], leftInk = "LABEL", right = open and L["Hide"] or L["Show"], rightInk = "ACCENT", indent = 8,
		onClick = function()
			st.specOpen[e.spell] = not open or nil
			if hold then hold() end
			if ctx and ctx.redraw then ctx.redraw() end
		end })
	if not open then return end
	local names = {}
	for _, id in ipairs(list) do names[#names + 1] = { id = id, name = Doc.RecipeName(id) or tostring(id) } end
	table.sort(names, function(a, b) return a.name < b.name end)
	for _, n in ipairs(names) do
		d:Row({ left = n.name, leftInk = "TEXT", indent = 16, tip = Doc.SpellTip(n.id) })
	end
end

local function SpecRows(d, line, ctx)
	local R = Route()
	local rows = R.Specs and R.Specs(line) or {}
	for _, row in ipairs(rows) do
		d:Heading(GROUP_WORDS[row.group] or L["Specialization"])
		-- (The group's own opening skill, not the character's: row.at is past it once the skill is.)
		local opens = row.opens or row.at
		if opens and row.level then
			d:Line(L["Opens at %s."]:format(Doc.SkillAt(opens, row.level)), "small", "TEXT")
		end
		for _, e in ipairs(row.list or {}) do
			local isPick = row.entry and row.entry.spell == e.spell
			local sub
			if (e.unlocks or 0) > 0 then sub = Plural(e.unlocks, "Unlocks %d Recipe", "Unlocks %d Recipes"):format(e.unlocks) end
			if e.used then sub = (sub and (sub .. " · ") or "") .. L["The Route Uses Its Recipes"] end
			d:Row({ left = ns.SpellName(e.spell) or tostring(e.spell), leftInk = isPick and "VALUE" or "TEXT",
				right = isPick and L["Picked"] or nil, rightInk = "GOOD", sub = sub, subInk = "OFF", tip = Doc.SpellTip(e.spell) })
			-- (Its quest, the gate to it: Quest First until turned in.)
			if e.quest then
				local left, ink, right, rightInk = QuestGate(e.quest)
				d:Row({ left = left, leftInk = ink, right = right, rightInk = rightInk, indent = 8 })
			end
			if e.turnIns and #e.turnIns > 0 then
				local sum, unpriced, ah = TurnInCost(e)
				-- (Nothing priced: no amount, only the line naming what has no price.)
				if sum > 0 then
					local known = ah and L["Known Total Turn-In Estimate"] or L["Known Total Turn-In Cost"]
					local whole = ah and L["Total Turn-In Estimate"] or L["Total Turn-In Cost"]
					d:Row({ left = #unpriced > 0 and known or whole, leftInk = "LABEL", right = Money(sum), indent = 8 })
				end
				if #unpriced > 0 then d:Line(L["No Price: %s"]:format(Names(unpriced, d)), "small", "WARN", 8) end
			end
			SpecRecipes(d, e, ctx)
			local waiting = confirm and confirm.line == line and confirm.group == row.group and confirm.spell == e.spell
			-- (Each specialization's own frames: no other button's frame becomes its Pick, Cancel or Confirm Pick, and
			-- its own go with it once picked.)
			local pool = "spec:" .. tostring(row.group) .. ":" .. e.spell
			if waiting then
				-- (Cancel first, on Pick's frame and in its place, at least as wide as Pick was (keep): a second press
				-- anywhere on Pick's spot takes the pick back. Confirm Pick beside it on frames of its own, past where Pick
				-- was: only a press made for it.)
				d:Buttons({
					{ text = L["Cancel"], pool = pool, keep = true, onClick = function()
						confirm = nil
						if ctx and ctx.redraw then ctx.redraw() end
					end },
					{ text = L["Confirm Pick"], pool = pool .. ":confirm", onClick = function()
						confirm = nil
						R.SetSpec(line, row.group, e.spell)
						if ctx and ctx.redraw then ctx.redraw() end
					end },
				}, 8)
			elseif not isPick then
				d:Buttons({ { text = L["Pick"], pool = pool, onClick = function()
					confirm = { line = line, group = row.group, spell = e.spell }
					if ctx and ctx.redraw then ctx.redraw() end
				end } }, 8)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Every profession's next step
-- ---------------------------------------------------------------------------------------------

local function AllProfessions(d, line)
	local list = Route().All and Route().All() or {}
	if #list < 2 then return end
	d:Gap(6)
	d:Row({ left = L["All Professions"], leftInk = "LABEL", right = L["Total Cost"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local st = e.step
		local all = st and st.all or {}
		local W = ns.Window
		local other = W and W.OpenProfession and e.line ~= line
		local cost = all.cost and all.cost > 0 and all.cost or nil
		local sub = st and st.spell and Doc.RecipeName(st.spell) or nil
		if cost and all.ah then sub = sub and (sub .. " · " .. L["Cost Estimate"]) or L["Cost Estimate"] end
		-- (Its spell under the click, through the secure button over the row: Window.OpenAttrs. Asked
		-- by line, Cooking's and First Aid's opened Fishing.)
		d:Row({ left = LineName(e.line) .. "  " .. (e.skill or 0), leftInk = e.line == line and "VALUE" or "TEXT",
			right = cost and Money(cost) or nil, sub = sub, subInk = "OFF",
			secure = other and W.OpenAttrs and function() return W.OpenAttrs(e.line) end or nil,
			onClick = other and function() W.OpenProfession(e.line) end or nil })
	end
end

-- ---------------------------------------------------------------------------------------------
-- The route's switches, one press each (Professionally Lost's guide-window checkboxes): the same
-- settings as Options > Route; a press writes it (ns.Set) and Core.lua's SettingChanged plans again.
-- ---------------------------------------------------------------------------------------------

local COOKING, ENCHANTING = 185, 333
-- (The Fishing Route: this character's answer to "Gather all with Fishing?", saved on the character, not
-- a setting: RoutePlan.lua. Its row only on Cooking with Fishing known.)
local function FishingOn() return Route() ~= nil and Route().FishingRoute ~= nil and Route().FishingRoute() == true end
local function SetFishing(on) if Route() and Route().SetFishingRoute then Route().SetFishingRoute(on) end end
local function FishingKnown() return Route() ~= nil and Route().FishingRank ~= nil and Route().FishingRank() ~= nil end
local SWITCHES = {
	{ key = "routeGather", label = "Gather It Yourself" },
	-- (Plan With Alts: a part of Gather It Yourself, and only with another character to plan with.)
	{ key = "routeAlts", label = "Plan With Alts", show = function()
		local alts = ns.Get("routeGather") == true and ns.Store and ns.Store.Alts and ns.Store.Alts()
		return type(alts) == "table" and next(alts) ~= nil
	end },
	{ text = L["Fishing Route"], get = FishingOn, set = SetFishing,
	  show = function(line) return line == COOKING and FishingKnown() end },
	{ key = "routeEnchant", label = "Plan for Enchanting" },
	-- (Plan From Bags: the owner's own words under it, 2026-12-16.)
	{ key = "routeOwned", label = "Plan From Bags", beta = true },
	-- (Use Disenchants: Enchanting's route only, 2026-12-19.)
	{ key = "routeDisenchant", label = "Use Disenchants", show = function(line) return line == ENCHANTING end },
}

function RoutePage.Switches(d, line)
	if not ns.Set then return end
	d:Gap(6)
	d:Row({ left = L["Route Switches"], leftInk = "LABEL" })
	for _, s in ipairs(SWITCHES) do
		if not s.show or s.show(line) then
			local on
			if s.get then on = s.get() else on = ns.Get(s.key) == true end
			d:Row({ left = s.text or L[s.label], leftInk = "TEXT", right = on and L["On"] or L["Off"], rightInk = on and "GOOD" or "OFF",
				sub = s.beta and L["May Change Routes Erratically - BETA"] or nil, subInk = s.beta and "WARN" or nil,
				onClick = function() if s.set then s.set(not on) else ns.Set(s.key, not on) end end })
		end
	end
	-- (The Buy Instead / Keep answers of "Can't Be Gathered", saved per character (Can.lua): forgotten in
	-- one press, so the route asks again. Only while some are saved; the right side says how many.)
	-- (Still to Make's Buy Instead / Make answers (Can.PartBuy) too: the same Buy Instead button gave
	-- them, so one row forgets both.)
	local Can = ns.Can
	local n = (Can and Can.BuyInsteadCount and Can.BuyInsteadCount() or 0)
		+ (Can and Can.PartBuyCount and Can.PartBuyCount() or 0)
	if n > 0 then
		d:Row({ left = L["Reset Buy Instead Answers"], leftInk = "TEXT", right = tostring(n), rightInk = "VALUE",
			onClick = function()
				Can.ResetBuyInstead()
				if Can.ResetPartBuy then Can.ResetPartBuy() end
			end })
	end
end

-- ---------------------------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------------------------

local WHY = {
	solving = L["Working out the route..."],
	combat = L["The route is worked out after the fight."],
	noline = L["No route for this profession."],
	nodata = L["No route for this profession."],
	stale = L["Working out the route..."],
}

-- The plan to draw for `line` and the line said over it while a newer one is on its way (in a fight: after it),
-- or nil after a line saying why.
local function PlanOr(d, line)
	local R = Route()
	if not R then
		d:Line(WHY.nodata, "body", "OFF")
		return nil
	end
	if S.linked then
		d:Line(L["Linked recipes have no route."], "body", "OFF")
		return nil
	end
	local plan, why = R.Get(line)
	if not plan then
		d:Line((WHY[why] or WHY.nodata), "body", "OFF")
		return nil
	end
	local wait = plan.stale and (why == "combat" and WHY.combat or L["Updating the route..."]) or nil
	if wait then d:Line(wait, "tiny", "OFF") end
	return plan, wait
end

-- What was answered on this page, per line and ask (the page's own memory, d.state, never saved): an answered ask
-- keeps its place, its buttons' line saying the answer, so a second click there lands on nothing. A mouse follows the
-- spot, not the frame: without it the next ask's button moved up under the pointer (two answers from one double click).
-- Kept until the page's next fresh draw (FreshDraw), never dropped in a press's own draw (that would move what is under
-- the press).
local function Asked(d, line, kind)
	local all = d.state.asked
	if not all then all = {} d.state.asked = all end
	local key = kind .. ":" .. tostring(line)
	all[key] = all[key] or { order = {}, rows = {}, answer = {} }
	return all[key]
end
-- A fresh draw of the page (DDS-04, 2026-12-20): shown again after hiding, another line, or a plan that no press on
-- this page brought. A press (Doc's D:Presses) and the plan its own solve lands are not fresh: d.state.life keeps the
-- plan drawn when it was pressed (`from`) and the first other plan after it (`to`), whatever its state: a solve that
-- lands is a new plan, and a later change can mark it stale at once (Route.Get relaunches), before it is ever drawn
-- settled. At a fresh draw the slot held on screen (D:Unpin) and every answered row go.
local function FreshDraw(d, line, plan)
	local life, presses = d.state.life, Held(d, "Presses") or 0
	local hid = d.hid
	d.hid = nil
	if not hid and life and life.line == line then
		if presses ~= life.presses then
			life.presses, life.from, life.to, life.pressed = presses, life.last, nil, true
		end
		life.last = plan
		-- (The plan pressed on stays itself while its solve runs (stale, held, switched: the same plan, marked).)
		if plan == life.from or plan == life.to then return false end
		if life.pressed and not life.to then
			life.to = plan
			return false
		end
	end
	d.state.life = { line = line, presses = presses, from = plan, last = plan }
	return true
end
-- `list` ({ { item... } }, the plan's order) with the items answered here kept where they were. gone[item]: answered
-- here and no longer in `list` (its row as it was; no number of the plan's on it).
local function KeepPlaces(mem, list)
	local now, out, seen, gone = {}, {}, {}, {}
	for _, e in ipairs(list) do now[e.item] = e end
	for _, item in ipairs(mem.order) do
		local e = now[item] or (mem.answer[item] ~= nil and mem.rows[item]) or nil
		if e and not seen[item] then
			seen[item] = true
			out[#out + 1] = e
			if not now[item] then gone[item] = true end
		end
	end
	for _, e in ipairs(list) do
		if not seen[e.item] then
			seen[e.item] = true
			out[#out + 1] = e
		end
	end
	for i = #mem.order, 1, -1 do mem.order[i] = nil end
	for i, e in ipairs(out) do
		mem.order[i] = e.item
		mem.rows[e.item] = e
	end
	return out, gone
end
-- In place of an answered ask's buttons: the answer, small, on a line as tall as the buttons' (D:Buttons: 24, 6 under).
local function Answered(d, text, indent)
	local y = d.y
	d:Line(text, "small", "OFF", indent)
	if d.y - y < 30 then d:Gap(30 - (d.y - y)) end
end

-- "Gather all with Fishing?" (owner's words, 2026-12-16): asked on the Cooking route of a character
-- with Fishing until answered; Yes / No are the page's own buttons (the controller's cursor reaches
-- them like every Doc button; no popup). The answer: the Fishing Route, RoutePlan.lua.
local function FishingAsk(d, line)
	local R = Route()
	local mem = Asked(d, line, "fishing")
	local asking = R and R.AskFishing and R.AskFishing(line)
	if asking then mem.answer.fishing = nil end
	local said = mem.answer.fishing
	if not asking and said == nil then return end
	d:Row({ left = L["Gather all with Fishing?"], leftInk = "WARN" })
	if said ~= nil then
		-- (The answer saved now, when there is one (another window can change it): the line says what holds.)
		local saved = R and R.FishingRoute and R.FishingRoute()
		if saved ~= nil then said = saved end
		Answered(d, said and L["Yes"] or L["No"], 4)
		return
	end
	-- (Frames of their own, as Switch's: a controller's next press lands on nothing else; answered here, the line
	-- keeps its place for a mouse's.)
	d:Buttons({ { text = L["Yes"], pool = "ask-fishing", onClick = function() mem.answer.fishing = true R.SetFishingRoute(true) end },
		{ text = L["No"], pool = "ask-fishing", onClick = function() mem.answer.fishing = false R.SetFishingRoute(false) end } }, 4)
end

-- Owner answer 6 (2026-12-16): under Gather It Yourself, the materials the route's steps need that the
-- character can't gather (their steps marked "Needs ...": RoutePlan's Mark), not answered yet, in the
-- order the steps need them: { { item, text } }.
function RoutePage.CantGather(line)
	local R, Can = Route(), ns.Can
	local k = R and R.Kept and R.Kept(line)
	local plan = k and k.plan
	local out, seen = {}, {}
	if not (plan and plan.mode == "gather" and Can) then return out end
	for _, st in ipairs(plan.steps or {}) do
		for _, e in ipairs(st.needs and st.needs.items or {}) do
			if not seen[e.item] and Can.BuyInstead(e.item) == nil then
				seen[e.item] = true
				out[#out + 1] = { item = e.item, text = e.text }
			end
		end
	end
	return out
end

-- The alert: "Can't Be Gathered", each material with its reason and Buy Instead / Keep, the page's
-- own buttons (the controller's cursor reaches them like every Doc button; no popup). The answer is
-- saved on the character per item (Can.SetBuyInstead): Buy Instead plans and prices it as bought;
-- Keep leaves its steps marked.
local function CantGatherAsk(d, line)
	local mem = Asked(d, line, "gather")
	local open = RoutePage.CantGather(line)
	-- (Asked again, its answer reset: no longer answered here.)
	for _, e in ipairs(open) do mem.answer[e.item] = nil end
	local list = KeepPlaces(mem, open)
	if not list[1] then return end
	local Can = ns.Can
	d:Heading(L["Can't Be Gathered"])
	for _, e in ipairs(list) do
		local name, icon = Doc.ItemName(e.item, d)
		d:Row({ left = name, icon = icon, leftInk = "TEXT", sub = e.text, subInk = "WARN" })
		local said = mem.answer[e.item]
		if said ~= nil then
			local saved = Can.BuyInstead(e.item)
			if saved ~= nil then said = saved end
			Answered(d, said and L["Buy Instead"] or L["Keep"], 4)
		else
			-- (Each material's own frames: a controller's next press stays on this material's answer, never the next
			-- one's or a specialization's Pick. Answered here, the line keeps its place for a mouse's next click.)
			local pool = "ask-gather:" .. e.item
			d:Buttons({ { text = L["Buy Instead"], pool = pool, onClick = function() mem.answer[e.item] = true Can.SetBuyInstead(e.item, true) end },
				{ text = L["Keep"], pool = pool, onClick = function() mem.answer[e.item] = false Can.SetBuyInstead(e.item, false) end } }, 4)
		end
	end
end

-- Gather It Yourself's "Still to Make" (owner, 2026-12-18): the parts the route uses that no step makes
-- (their maker gone gray), made from the maker's materials, never bought (RoutePlan's plan.toMake): how
-- many, the recipe, and how to learn it when it isn't known.
local function StillToMake(d, plan)
	local mem = Asked(d, plan.line, "part")
	local Can = ns.Can
	if plan.mode == "gather" then
		for _, e in ipairs(plan.toMake or {}) do
			if e.dearer and Can and Can.PartBuy and Can.PartBuy(e.item) == nil then mem.answer[e.item] = nil end
		end
	end
	local list, gone = {}, {}
	if plan.mode == "gather" then list, gone = KeepPlaces(mem, plan.toMake or {}) end
	if not list[1] then return end
	d:Heading(L["Still to Make"])
	for _, e in ipairs(list) do
		local name, icon = Doc.ItemName(e.item, d)
		-- (Most recipes are named as what they make: "Cured Heavy Hide, Make with Cured Heavy Hide" says nothing. The
		-- recipe is named only when its name differs; the item's has its quality color.)
		local recipe = Doc.RecipeName(e.spell)
		local plain = tostring(name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		local sub = recipe ~= plain and L["Make with %s"]:format(recipe) or nil
		if e.learn then
			local word = LEARN_WORDS[e.learn.how] or L["Buy Pattern"]
			sub = sub and (sub .. " · " .. word) or word
		end
		-- (Answered here and no longer made (Buy Instead: the route buys it now): no count, the one it had is not the
		-- route's.)
		d:Row({ icon = icon, left = name, right = not gone[e.item] and tostring(e.count) or nil, rightInk = "VALUE", sub = sub,
			subInk = "OFF", tip = Doc.ItemTip(e.item) })
		-- MAKE OR BUY (owner, 2026-12-18): bought it costs less than what making it still buys (RoutePlan's
		-- e.dearer, both at Calc.PlanCost's prices): said, with Buy Instead / Make, the page's own buttons as
		-- CantGatherAsk's (the controller's cursor reaches them like every Doc button), until answered
		-- (Can.PartBuy, per character). Buy Instead: the route buys it (it leaves this list); Make: kept, unsaid.
		local costsLess = e.ah and L["Buying Costs Less (Estimate): %s vs %s"] or L["Buying Costs Less: %s vs %s"]
		local said = mem.answer[e.item]
		if said ~= nil then
			local saved = Can and Can.PartBuy and Can.PartBuy(e.item)
			if saved ~= nil then said = saved end
			local word = said and L["Buy Instead"] or L["Make"]
			if not gone[e.item] and e.dearer and e.buy and e.make then
				-- (Answered here, still made and still dearer: the same line, the plan's own amounts, and the answer where
				-- its buttons were, as CantGatherAsk's.)
				d:Line(costsLess:format(Money(e.buy), Money(e.make)), "small", "WARN", 8)
				Answered(d, word, 4)
			else
				-- (Its amounts no longer the plan's: the answer on their line, and the buttons' room under it.)
				d:Line(word, "small", "OFF", 8)
				d:Gap(30)
			end
		elseif e.dearer and Can and Can.PartBuy and Can.PartBuy(e.item) == nil then
			d:Line(costsLess:format(Money(e.buy), Money(e.make)), "small", "WARN", 8)
			local pool = "ask-part:" .. e.item     -- (its own frames, as CantGatherAsk's)
			d:Buttons({ { text = L["Buy Instead"], pool = pool, onClick = function() mem.answer[e.item] = true Can.SetPartBuy(e.item, true) end },
				{ text = L["Make"], pool = pool, onClick = function() mem.answer[e.item] = false Can.SetPartBuy(e.item, false) end } }, 4)
		end
	end
end

-- USE DISENCHANTS (RoutePlan's plan.dust, Enchanting only): each material disenchanting is expected to
-- cover, how many of it the route counts on, and where from. A profession still being worked out says so.
local function FromDisenchanting(d, plan)
	local dust = plan.dust
	if not dust then return end
	d:Heading(L["From Disenchanting"])
	for _, e in ipairs(dust.items) do
		local name, icon = Doc.ItemName(e.item, d)
		local from, lines = {}, {}
		for line in pairs(e.lines) do lines[#lines + 1] = line end
		table.sort(lines)
		-- (An average under half of one isn't worth naming.)
		for _, line in ipairs(lines) do
			if e.lines[line] >= 0.5 then from[#from + 1] = LineName(line) .. " " .. math.floor(e.lines[line] + 0.5) end
		end
		if e.bags >= 0.5 then from[#from + 1] = L["Bags"] .. " " .. math.floor(e.bags + 0.5) end
		d:Row({ icon = icon, left = name, right = tostring(e.used), rightInk = "VALUE",
			sub = from[1] and L["Expected: %s"]:format(table.concat(from, " · ")) or nil, subInk = "OFF", tip = Doc.ItemTip(e.item) })
	end
	for _, line in ipairs(dust.waiting or {}) do
		d:Row({ left = LineName(line), leftInk = "TEXT", sub = L["Working out the route..."], subInk = "OFF" })
	end
	if dust.items[1] then
		d:Line(L["An estimate, at average yields. Disenchant before buying."], "small", "TEXT")
		d:Line(L["Classic yields: not yet checked on Forever."], "tiny", "OFF")
	elseif not dust.waiting then
		d:Line(L["No planned craft or bag gear gives what this route needs."], "small", "OFF")
	end
end

-- WHERE TO FARM (owner, 2026-12-18: "recommended places to farm the materials in Gather It Yourself mode
-- if the user doesn't have enough"): every material the route has the character gather (RoutePlan's
-- st.all.gather, the bags already taken off; a Still to Make part's materials too), summed over the
-- steps, in the order the steps need them: { { item, count } }. Fish left out (their rows say where).
function RoutePage.FarmList(plan)
	local out, at = {}, {}
	if not (plan and plan.mode == "gather") then return out end
	local X = ns.RouteExtras
	for i, st in ipairs(plan.steps or {}) do
		for item, n in pairs(st.all and st.all.gather or {}) do
			if n > 0 and not (X and X.IsFish and X.IsFish(item)) then
				local e = at[item]
				if not e then
					e = { item = item, count = 0, step = i }
					at[item] = e
					out[#out + 1] = e
				end
				e.count = e.count + n
			end
		end
	end
	-- (pairs gives no order: within a step, by item id, so the list is the same every draw.)
	table.sort(out, function(a, b)
		if a.step ~= b.step then return a.step < b.step end
		return a.item < b.item
	end)
	return out
end

-- The section, after Still to Make, before the totals: a row a material with a zone known (FarmZones):
-- the item, how many still to gather on the right, the best zone (and the next) under it. A click sets
-- a waypoint on the busiest spot of the best zone, a right-click pins it (GatherPage's GP.Press, the
-- Route Needs rows' own). Nothing short, or no zone known for any: no section.
local function WhereToFarm(d, plan)
	local list = RoutePage.FarmList(plan)
	if not list[1] then return end
	local GP = ns.GatherPage
	local headed = false
	for _, e in ipairs(list) do
		local zones = FarmZones(e.item, 2)
		if zones then
			if not headed then
				d:Heading(L["Where to Farm"])
				headed = true
			end
			local name, icon = Doc.ItemName(e.item, d)
			local sub = zones[2] and L["Farm in %s or %s"]:format(zones[1].name, zones[2].name)
				or L["Farm in %s"]:format(zones[1].name)
			local press = GP and GP.Press and GP.Press(zones[1].zone, e.item) or nil
			d:Row({ icon = icon, left = name, right = tostring(e.count), rightInk = "VALUE", sub = sub, subInk = "TEXT",
				tip = function(tip)
					if not pcall(tip.SetItemByID, tip, e.item) then tip:SetText(name) end
					if press then tip:AddLine(L["Click for a waypoint on its busiest spot."], nil, nil, nil, true) end
					if press and GP.PinHint then GP.PinHint(tip) end
				end,
				rightClick = press ~= nil or nil, onClick = press })
		end
	end
end

-- The step a click picked for the detail column: shown there (the details opened), or, without a
-- detail column (the pane), picked in the profession window beside when it's known.
function RoutePage.Pick(line, spell, ctx, from)
	picked[line] = spell
	local Win = ns.Window
	-- (New Layout (Preview): the step by its first skill too; the page drawn again with its ledger, in the
	-- detail column when that shows, else under its row. Details never opened by a pick: no saved state
	-- changes on inspection.)
	if Preview() then
		pickedFrom[line] = from
		-- (The window expanded: the step's ledger heads the detail column, shown from its top. Window.DetailTop. Card
		-- Look's right column, "cards", the same: another step of the same recipe is a new pick too.)
		local mode = Win and Win.Showing and Win.Showing("route") and Win.Mode and Win.Mode()
		if (mode == "expanded" or mode == "cards") and Win.DetailTop then Win.DetailTop() end
		if ctx and ctx.redraw then ctx.redraw() end
		return
	end
	if Win and Win.Showing and Win.Showing("route") then
		if Win.SetDetails then Win.SetDetails(true) end
		if ctx and ctx.redraw then ctx.redraw() end
	elseif ctx and ctx.pick and Known(spell) then
		ctx.pick(spell)
	end
end

-- The recipe the detail column shows on the Route tab: the one picked, else the current step's.
function RoutePage.DetailSpell(line)
	line = line or S.line
	if picked[line] then return picked[line] end
	local st = Route() and Route().Step(line)
	return st and st.spell or nil
end

-- The detail column on the Route tab (Window.lua's and WindowLayout.lua's DetailPage): the step's
-- recipe, known (its chance, costs and value) or not (where to get it, then its costs).
function RoutePage.Detail(d)
	local spell = RoutePage.DetailSpell(S.line)
	if not spell then
		d:Line(L["Pick a step."], "body", "OFF")
		return
	end
	local Pages = ns.Pages
	-- (New Layout (Preview): the picked step's ledger over its recipe. R1)
	if Preview() then
		local R = Route()
		local plan = R and not S.linked and R.Get(S.line, true)
		local st = type(plan) == "table" and plan.steps and PickedStep(plan, S.line)
		if st and st.spell == spell then
			StepLedger(d, plan, st, S.line)
			d:Rule()
		end
	end
	if Known(spell) then
		d:Row({ left = Doc.RecipeName(spell), leftInk = "VALUE", tip = Doc.SpellTip(spell) })
		local chance = Pages.Skill(d, spell)
		Pages.Cost(d, spell, chance)
		Pages.Worth(d, spell)
	else
		Pages.MissingDetail(d, spell)
		Pages.Cost(d, spell)
	end
end

-- The step card alone (the pane's top, tours).
function RoutePage.Card(d, line, ctx)
	line = line or S.line
	local plan, wait = PlanOr(d, line)
	if plan then DrawCard(d, plan, ctx, line, nil, wait) end
	return plan
end

-- The Route tab's page.
local function DrawRoute(d, ctx, line)
	if ns.Pages and ns.Pages.NoData and ns.Pages.NoData(d) then return end
	local plan, wait = PlanOr(d, line)
	if not plan then return end
	if FreshDraw(d, line, plan) then
		Held(d, "Unpin")
		d.state.asked = nil
	end
	-- (The card's price state and the totals' share one set: an unpriced item the card named, the totals don't
	-- name again, and the one Check Prices reads the whole route. That it is an estimate, each says.)
	local page = { said = {}, check = RouteItems(plan, CurrentStep(plan)) }
	DrawCard(d, plan, ctx, line, page, wait)
	FishingAsk(d, line)
	CantGatherAsk(d, line)
	-- (Above the steps, only with a step to do: without one, the card lists the same recipes.)
	if CurrentStep(plan) then BagRows(d, plan, ctx, line) end
	StepList(d, plan, ctx, line, true)
	if ns.AltLines and ns.AltLines.Assist then ns.AltLines.Assist(d, plan, line) end
	StillToMake(d, plan)
	WhereToFarm(d, plan)
	FromDisenchanting(d, plan)
	-- (The route's switches above the totals: a new route can be shorter, and what is drawn under the totals moves up
	-- under where Switch was. Below them only the specializations, whose Pick takes two presses. Above them the room
	-- that holds Switch's slot where it was on screen when the route above it came back shorter: Doc's D:Pin.)
	Held(d, "Room", "switch")
	RoutePage.Switches(d, line)
	Totals(d, plan, ctx, line, page.said, wait)
	SpecRows(d, line, ctx)
	AllProfessions(d, line)
end
function RoutePage.Draw(d, ctx, line)
	line = line or S.line
	DrawRoute(d, ctx, line)
	-- (Room added above Switch's held slot: once more from the top, so it lands exactly where it was. Nothing drawn
	-- depends on where it sits, so one more pass is enough.)
	if Held(d, "Redo") then
		d:Begin()
		-- (What the caller drew above the route went with Begin: Pane.lua's lists.)
		if ctx and ctx.again then ctx.again(d) end
		DrawRoute(d, ctx, line)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Read-only views (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md part 2): the page's figures for a page drawn another way. They read
-- the plan they are given, start no solve and write nothing; what they hand out of the plan is not to be written to.
-- ---------------------------------------------------------------------------------------------

-- One step of `plan`: { spell, from, to, crafts, sure (every craft gives a point), gain (skill points), index, count
-- (Step n of m), now (the current step), done (the plan's skill is past it), cost (copper, as the step list has it: what
-- is still bought in Gather It Yourself, else the whole step's; nil when nothing in it has a price), costAH (that cost
-- is an estimate), missing (a material has no usable price: a known part only; in Gather It Yourself only one with units
-- still to buy), training (copper, 0: none), badge
-- ("trainer" | "pattern" | "quest": still to learn, on the recipe's first step; else nil), keep, makeMore (the plan's),
-- station (its name) | nil, stops (the rank rows before it, plan.ranks' own) }. A gap: { gap = true, from, to }.
-- nil without a plan or a step.
-- places: StepPlaces(plan) of the same draw, for a page that asks for every step: the same answer without going over the
-- route again, but training is nil (not worked out: the nearest trainer of every step).
function RoutePage.StepView(plan, st, line, places)
	if type(plan) ~= "table" or type(st) ~= "table" then return nil end
	if st.gap or not st.spell then return { gap = true, from = st.from, to = st.to } end
	local index, count
	if places then index, count = places.index[st], places.count else index, count = Counted(plan, st) end
	local cost, missing, ah = StepCost(plan, st)
	-- (Gather It Yourself: only what is still bought counts, so what is gathered or held with no price isn't missing. A
	-- made part's own materials, and a tool's, are in no per-craft list: RoutePlan's flag says them, in both modes.)
	local short = st.all ~= nil and st.all.short == true
	missing = short or (plan.mode ~= "gather" and missing)
	if missing and (cost or 0) <= 0 then cost = nil end
	local place, first
	if places then
		place, first = places.place[st], places.first[st.spell]
	else
		for i, s in ipairs(plan.steps) do
			if s == st then place = i end
			if not first and s.spell == st.spell then first = s end
		end
	end
	local now, stops
	if places then now, stops = places.current, places.stops else now, stops = CurrentStep(plan), place and StopsAt(plan) end
	local badge
	if st.learn and first == st and not Known(st.spell) then
		local how = st.learn.how
		badge = (how == "trainer" or how == "quest") and how or "pattern"
	end
	return { spell = st.spell, from = st.from, to = st.to, crafts = st.crafts or 0, sure = st.sure == true, gain = st.to - st.from,
		index = index, count = count, now = st == now, done = st.to <= plan.skill,
		cost = cost, costAH = cost ~= nil and cost > 0 and ah, missing = missing, training = not places and TrainingCost(st) or nil, badge = badge,
		keep = st.keep, makeMore = st.makeMore, station = st.station and StationName(st.station, st.spell) or nil,
		stops = place and stops[place] or {}, line = line }
end

-- What StepView looks up over the whole route, worked out once, for its `places`: { index (step -> its number), count,
-- place (step -> its place in plan.steps), first (spell -> its first step), current (the current step), stops (StopsAt) }.
-- For one draw, never kept: a plan's skill and ranks change.
function RoutePage.StepPlaces(plan)
	local out = { index = {}, count = 0, place = {}, first = {}, stops = StopsAt(plan) }
	for i, s in ipairs(plan.steps or {}) do
		out.place[s] = i
		if s.spell then
			out.count = out.count + 1
			out.index[s] = out.count
			out.first[s.spell] = out.first[s.spell] or s
			if not out.current and s.to > plan.skill then out.current = s end
		end
	end
	return out
end

-- What the steps the skill hasn't passed take in all, in the order the steps need it: rows, total, about.
--   rows = { { itemID, need, held, gather, make, dust (units: to gather, to make, expected from disenchanting), vendorUnits,
--     ahUnits (units to buy at each), buy (copper of those, both places together), ah (an Auction House price is in `buy`:
--     an estimate), missing (units with no usable price: not in `buy`), done (all of it held),
--     alt, altBy (Plan With Alts: units another character gets, in none of the others, and st.all.alt's entry; nil: none) }, ... }
--   total = copper: every row's `buy` and the tools the steps buy (the plan's own Still to Buy, passed steps left out)
--   about = { ah (total is an estimate), missing (some units have no price: total is a known part), tools (copper of the
--     tools in total; they have no row) }
-- nil without a plan.
function RoutePage.RouteMaterials(plan)
	if type(plan) ~= "table" then return nil end
	local Calc, skill = ns.Calc, plan.skill or 0   -- (passed by the plan's skill, as StepView's done and the page)
	local rows, at, step = {}, {}, {}
	local total, about = 0, { ah = false, missing = false, tools = 0 }
	-- How many units `copper` pays for, of an item a vendor sells only a few of and nobody else has a price for (every one
	-- it pays for is at the vendor's price). nil for any other item: a price for one is a price for all of them.
	local function PaidUnits(item, copper)
		if not (Calc and Calc.VendorStock and Calc.PlanCost) then return nil end
		local stock = Calc.VendorStock(item)
		if not stock then return nil end
		local ok, past = pcall(Calc.PlanCost, item, stock + 1)
		if not ok or past then return nil end
		local okOne, one = pcall(Calc.PlanCost, item, 1)
		if not (okOne and one and one > 0) then return nil end
		return math.floor(copper / one + 0.5)
	end
	-- (What disenchanting gives a tool made first is on no step's src: the plan's own count less what the steps say.)
	local dusted = {}
	for _, e in ipairs(plan.dust and plan.dust.items or {}) do dusted[e.item] = e.used or 0 end
	for _, st in ipairs(plan.steps or {}) do
		for item, src in pairs(st.all and st.all.src or {}) do
			if dusted[item] then dusted[item] = dusted[item] - (src.dust or 0) end
		end
	end
	for i, st in ipairs(plan.steps or {}) do
		local all = st.spell and st.to > skill and st.all or nil
		for item, need in pairs(all and all.need or {}) do
			local row = at[item]
			if not row then
				row = { itemID = item, need = 0, held = 0, gather = 0, make = 0, dust = 0, vendorUnits = 0, ahUnits = 0, buy = 0,
					ah = false, missing = 0, done = false }
				at[item], step[row] = row, i
				rows[#rows + 1] = row
			end
			local src = all.src and all.src[item] or {}
			local held, gather, make = all.have and all.have[item] or 0, all.gather and all.gather[item] or 0, all.make and all.make[item] or 0
			local dust, vendor, auction, none = src.dust or 0, src.vendor or 0, src.ah or 0, src.none or 0
			-- (The materials of a tool made first: in need, on no src. From disenchanting, else where one is bought.)
			local by = all.alt and all.alt[item]
			local rest = need - held - gather - make - dust - vendor - auction - none - (by and by.n or 0)
			if by then row.alt, row.altBy = (row.alt or 0) + by.n, by end
			if rest > 0 and (dusted[item] or 0) > 0 then
				local take = math.min(rest, dusted[item])
				dusted[item], dust, rest = dusted[item] - take, dust + take, rest - take
			end
			if rest > 0 then
				local ok, copper, how, _
				if Calc and Calc.PlanCost then ok, copper, _, _, how = pcall(Calc.PlanCost, item, 1) end
				if ok and copper and how == "vendor" then vendor = vendor + rest
				elseif ok and copper and how == "auction" then auction = auction + rest
				else none = none + rest end
			end
			local buy = all.buyOf and all.buyOf[item] or 0
			if vendor + auction > 0 then
				if buy <= 0 then
					-- (Units to buy the plan has no price for, past a vendor's stock: never bought for 0.)
					vendor, auction, none = 0, 0, none + vendor + auction
				elseif all.short and PaidUnits(item, buy) then
					-- (A vendor's stock and no price past it: `buy` pays for these, the rest of the step's have no price.)
					local units = vendor + auction + none
					vendor, auction = math.min(units, PaidUnits(item, buy)), 0
					none = units - vendor
				elseif all.buyAHUnits and all.buyAHUnits[item] then
					-- (Which of them are the Auction House's, the plan's own count: src can't say it for a tool's materials.)
					local units = vendor + auction
					auction = math.min(units, all.buyAHUnits[item])
					vendor = units - auction
				end
			end
			row.need, row.held, row.gather, row.make = row.need + need, row.held + held, row.gather + gather, row.make + make
			row.dust, row.vendorUnits, row.ahUnits, row.missing = row.dust + dust, row.vendorUnits + vendor, row.ahUnits + auction, row.missing + none
			row.buy, total = row.buy + buy, total + buy
			if all.buyAH and all.buyAH[item] then row.ah, about.ah = true, true end
			if none > 0 then about.missing = true end
		end
		for _, need in ipairs(all and st.tools or {}) do
			if need.kind == "buy" and (need.price or 0) > 0 then
				about.tools, total = about.tools + need.price, total + need.price
			end
		end
	end
	for _, row in ipairs(rows) do row.done = row.held >= row.need end
	-- (pairs gives no order: within a step, by item id, as FarmList.)
	table.sort(rows, function(a, b)
		if step[a] ~= step[b] then return step[a] < step[b] end
		return a.itemID < b.itemID
	end)
	return rows, total, about
end

-- The page's own drawing parts, for a page that places them elsewhere: the same rows, words and buttons.
RoutePage.Parts = {
	Bank = BankRows,                        -- (d, st)
	Learn = LearnRows,                      -- (d, st, noButtons, noPicker)
	Tools = ToolRows,                       -- (d, st)
	Gate = GateRows,                        -- (d, st, plan)
	Get = GetRows,                          -- (d, st)
	WayOut = WayOutRows,                    -- (d, plan)
	Cause = CauseRows,                      -- (d, st)
	PatternFallback = PatternFallbackRows,  -- (d, st, ctx, line)
	Fish = FishRows,                        -- (d, st, ctx, line)
	Side = SideRows,                        -- (d, st, ctx, line)
	Supplement = SupplementRows,            -- (d, st, ctx, line, skill)
	Trip = TripRows,                        -- (d, plan, st, line)
	Dust = DustRows,                        -- (d, st, line)
	Rank = RankRow,                         -- (d, row, plan)
	Materials = MaterialRows,               -- (d, st, fishing, fishKnown, gather)
	Money = MoneyRows,                      -- (d, st, gather)
	Fallback = FallbackRows,                -- (d, plan, ctx, line)
	Bags = BagRows,                         -- (d, plan, ctx, line)
	LimitedRows = LimitedRows,              -- (d, plan, st)
	StepButtons = StepButtons,              -- (d, plan, st, line, wait): the button list, nothing drawn
	FishingAsk = FishingAsk,                -- (d, line)
	CantGatherAsk = CantGatherAsk,          -- (d, line)
	StillToMake = StillToMake,              -- (d, plan)
	FromDisenchanting = FromDisenchanting,  -- (d, plan)
	WhereToFarm = WhereToFarm,              -- (d, plan)
	Totals = Totals,                        -- (d, plan, ctx, line, said, wait)
	Spec = SpecRows,                        -- (d, line, ctx)
	All = AllProfessions,                   -- (d, line)
	PlanOr = PlanOr,                        -- (d, line): plan, wait
	FreshDraw = FreshDraw,                  -- (d, line, plan)
	PickedStep = PickedStep,                -- (plan, line): no doc
	UnpricedPatterns = UnpricedPatterns,    -- (plan): item ids of the patterns with no price anywhere, no doc
}

-- A quest taken or turned in: the quest gates drawn again (their state), only while one of our
-- windows shows (QuestLogDocumentation.lua on Forever: QUEST_ACCEPTED, QUEST_TURNED_IN).
function RoutePage.QuestEvent()
	if ns.Shown and ns.Shown() and ns.Changed then ns.Changed() return true end
	return false
end
if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "QUEST_ACCEPTED")
	pcall(f.RegisterEvent, f, "QUEST_TURNED_IN")
	f:SetScript("OnEvent", function() RoutePage.QuestEvent() end)
end

-- The tab, after Missing (WindowState.TAB_KEYS has "route"; its words and page come from here).
ns.ExtraTabs = ns.ExtraTabs or {}
ns.ExtraTabs.route = { label = L["Route"], draw = function(d, ctx) RoutePage.Draw(d, ctx) end }
