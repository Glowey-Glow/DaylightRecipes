-- The Profit tab in Glowey's Recipes' window, drawn on its doc as its own pages are (R.RegisterTab:
-- its Doc.lua's d:Line, d:Row, d:Pickers...): where the prices come from, the pickers (the recipes
-- searched, the plan's budget, the four profit floors), Best Profit (the top three
-- from prices at most a day old), the plan (what to craft and how many, the
-- gold it takes and makes if all sell, Estimate (Exact Costs from vendors alone), Check Prices, Queue the Plan), and
-- every recipe that clears the floors, best first, with one count line for the ones under them and
-- a Change Floors link. The numbers are Glowey's Recipes' (Profit.lua's header).
local _, ns = ...
if not ns.ok then return end

local R, Profit = ns.R, ns.Profit
local L, Plural = ns.L, ns.Plural
local ItemName, RecipeName, Money, Color = R.ItemName, R.RecipeName, R.Money, R.Color
local Page = {}
ns.Page = Page

local SHOWN = 25          -- recipes listed before "Show More"
local DAY, HOUR = 86400, 3600

-- A keyword or amount in the game's gold, inside a longer line.
local function Pop(text) return "|cffffd100" .. tostring(text) .. "|r" end

local function Pct(v) return L["%d%%"]:format(math.floor(math.abs(v) * 100 + 0.5)) end

-- What the market says of an item, in a few words, and its ink: the tooltip's "Market: ..." line
-- (or, with fewer days of history than Price Days asks, Glowey's Recipes' plain note: "Price Days:
-- 1 of 14" or "No Price History", in the warning ink: owner decision D2).
local function MarketText(sig)
	local floors = Profit.Floors and Profit.Floors()
	local want = tonumber(floors and floors.days) or 3
	local days = sig and tonumber(sig.days) or 0
	local note = R.DataNote(days, want)
	if note then return note, "WARN", true end
	if not (sig and sig.usual) then return L["Price Days: %d of %d"]:format(days, 14), "TEXT", true end
	local t = sig.trend or 0
	if t >= 0.05 then return L["%s Over Usual Price"]:format(Pct(t)), "TEXT" end
	if t <= -0.05 then return L["%s Under Usual Price"]:format(Pct(t)), "TEXT" end
	return L["At Usual Price"], "TEXT"
end

-- The notes a recipe's line can have, the most important first: it can't be crafted yet (learn it,
-- and how many crafts pay that back), the price is probably not real (over 6x its materials). The
-- row's line says the first; the tooltip the rest. (That the profit is an estimate, always, its own
-- words say.) warn: said in the warning ink.
local function Warnings(r)
	local out = {}
	if not r.known then
		local text = r.learnHow == "auction" and L["Buy the Recipe First"] or L["Learn It First"]
		if r.payback then
			text = Plural(r.payback, "%s, Pays Back in %d Craft", "%s, Pays Back in %d Crafts"):format(text, r.payback)
		end
		out[#out + 1] = { key = "learn", text = text, warn = true }
	end
	-- (Thin: only Price Days short, 1 craft at most; its days said plainly.)
	if r.thin then
		local s = r.signal
		out[#out + 1] = { key = "thin", text = R.DataNote(s and s.days or 0, s and s.need, s and s.window) or L["Estimate"], warn = true }
	end
	if r.suspect then out[#out + 1] = { key = "suspect", text = L["Over 6x Materials: Check Price"], warn = true } end
	return out
end

-- The note a row's line says: Price Days' when short (owner decision D2: the amount it sits next to
-- must say when too few days back it, whatever else is first), then the first other warning. text,
-- warn (said in the warning ink), or nil.
local function LineNote(r)
	local list = Warnings(r)
	local thin, first
	for _, w in ipairs(list) do
		if w.key == "thin" then thin = thin or w else first = first or w end
	end
	if not thin then
		if first then return first.text, first.warn end
		return nil
	end
	if first and first.warn then return thin.text .. " · " .. first.text, true end
	return thin.text, true
end
Page._LineNote = LineNote

local function LearnText(r)
	local cost = (r.learn or 0) > 0 and Money(r.learn) or L["free"]
	local at = r.learnAt and r.learnAt > 0 and r.learnAt
	if r.learnHow == "vendor" then
		return at and L["learn from a vendor (%s) at %d"]:format(cost, at) or L["learn from a vendor (%s)"]:format(cost)
	elseif r.learnHow == "auction" then
		return L["buy the recipe on the Auction House (Estimate: %s)"]:format(cost)
	end
	return at and L["learn from a trainer (%s) at %d"]:format(cost, at) or L["learn from a trainer (%s)"]:format(cost)
end

-- Why a recipe known isn't in the plan (Profit.Plan's plan.why), in a few words.
local WHY = {
	sales = L["sales not known"],
	budget = L["over the budget"],
	floors = L["under the floors at this count"],
	price = L["a material has no price"],
	plan = L["plan under Least per Plan"],
}

-- The Auction House's cut as a whole percent: Glowey's Recipes' Auction House Cut setting (5 at a
-- faction house, 15 at a neutral one; its API.AHCut), 5 from a Recipes that has no such call.
local function CutPercent()
	local cut = type(R.AHCut) == "function" and tonumber(R.AHCut()) or 0.05
	return math.floor(cut * 100 + 0.5)
end

-- The tooltip of a recipe's row. why: why it isn't in the plan (a list row; nil on the plan's own
-- rows). planned: a row of the plan (it has no Shift-click).
local function RowTip(r, why, planned)
	return function(tip)
		if tip.SetItemByID then tip:SetItemByID(r.itemID) else tip:SetSpellByID(r.spell) end
		tip:AddLine(" ")
		local each = r.each ~= 1 and (" " .. L["(Makes %s)"]:format(r.each)) or ""
		-- (The sale is an Auction House price, so it and the profit are always an estimate; the materials when one
		-- of them is bought there: r.ah.)
		tip:AddDoubleLine(r.ah and L["Materials per Craft (Estimate)"] or L["Materials per Craft"], Money(r.cost), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine(L["Sale Estimate After the %d%% Cut"]:format(CutPercent()) .. each, Money(r.sale), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine(L["Profit per Craft (Estimate)"], Money(r.profit), 1, 1, 1, Color("GOOD"))
		local s = r.signal
		-- (The price the sale is worked out at, by the basis used: Price Basis, or the one that stood
		-- in for it. The 14-day median besides only when that isn't it.)
		if s and s.basis then
			tip:AddDoubleLine(R.BasisWord(s.basisHow), Money(s.basis), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		if s and s.usual and s.basisHow ~= "median" then
			tip:AddDoubleLine(L["Usual Price (14-Day Median)"], Money(s.usual), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		if s and s.days then
			tip:AddDoubleLine(L["Price Days"], L["%d of %d"]:format(s.days, s.window or 14), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		local listed = R.Listed(r.itemID)
		if type(listed) == "number" and listed > 0 then
			tip:AddDoubleLine(L["Listed at Last Scan"], tostring(listed), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		-- (Paid back when it sells: never part of the profit. Said only when the game tells it.)
		local deposit = R.Deposit and R.Deposit(r.itemID, math.max(1, math.floor(r.each or 1)))
		if type(deposit) == "number" and deposit > 0 then
			-- (For the duration the game's sell frame is set to, in the game's words: "24 Hours".)
			local _, words = R.Duration()
			local label = words and L["Deposit If Unsold (%s)"]:format(words) or L["Deposit If Unsold"]
			tip:AddDoubleLine(label, Money(deposit), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		local warns = Warnings(r)
		local also = {}
		for i, w in ipairs(warns) do
			if w.key == "learn" then
				tip:AddLine(L["First, %s."]:format(LearnText(r)), Color("WARN"))
			elseif i > 1 then
				also[#also + 1] = w.text
			end
		end
		if #also > 0 then tip:AddLine(L["Also: %s"]:format(table.concat(also, " · ")), Color("WARN")) end
		local words, ink, early = MarketText(s)
		tip:AddLine(early and words or L["Market: %s"]:format(words), Color(ink))
		tip:AddLine(L["%s return on gold."]:format(Pop(Pct(r.margin or 0))), Color("TEXT"))
		local basis = R.BasisWord(Profit.Basis())
		if r.confidence == "sure" then
			tip:AddLine(L["Estimate: checked costs, a price under a day old, 5 of 14 days."], Color("GOOD"))
		else
			tip:AddLine(L["Estimate: costs and sale at the %s."]:format(basis), Color("OFF"))
		end
		if r.cooldown then
			local left, wait = Profit.Cooling(r.spell)
			if left and left > 0 and wait then
				tip:AddLine(L["On cooldown: %s left."]:format(Pop(wait)), Color("WARN"))
			end
		end
		if why and WHY[why] then tip:AddLine(L["Not in the plan: %s."]:format(WHY[why]), Color("WARN")) end
		if r.matTrend and math.abs(r.matTrend) >= 0.05 then
			tip:AddLine((r.matTrend < 0 and L["Materials %s under usual price: good time to buy."]
				or L["Materials %s over usual price."]):format(Pop(Pct(r.matTrend))), Color(r.matTrend < 0 and "GOOD" or "WARN"))
		end
		-- (The basis the sale was really priced at: the one that stood in when Price Basis lacked its
		-- days, said as such, never the setting's name over another number.)
		local lr, lg, lb = Color("OFF")
		if s and s.basisHow and s.basisShort then
			tip:AddLine(L["Sale priced at the %s, in place of the %s."]:format(R.BasisWord(s.basisHow), basis), lr, lg, lb, true)
		else
			tip:AddLine(L["Sale priced at the %s."]:format(s and s.basisHow and R.BasisWord(s.basisHow) or basis), lr, lg, lb, true)
		end
		if planned then
			tip:AddLine(L["Click: Recipe"], Color("LABEL"))
		elseif r.known then
			tip:AddLine(L["Click: Recipe · Shift-click: Queue 1"], Color("LABEL"))
		end
	end
end

-- Whether each recipe with a cooldown is cooling down now, as text: part of what the plan is kept
-- for (one that comes ready is planned again).
local function CoolingKey(found)
	local parts = {}
	for _, r in ipairs(found.rows) do
		if r.cooldown then
			local left = Profit.Cooling(r.spell)
			parts[#parts + 1] = (left and left > 0) and "1" or "0"
		end
	end
	return table.concat(parts)
end

-- The plan, kept for one search, budget, set of prices, floors and cooldowns.
local planOf, planFor
local function PlanFor(found, budget)
	local f = Profit.Floors()
	local key = tostring(found) .. ":" .. tostring(budget) .. ":" .. R.Version() .. ":" .. CoolingKey(found)
		.. ":" .. tostring(f.plan) .. ":" .. tostring(f.craft) .. ":" .. tostring(f.margin)
	if planFor ~= key then
		planOf, planFor = Profit.Plan(found, budget), key
	end
	return planOf
end

-- The four floors' pickers (R.FloorChoices: Glowey's Recipes' choices), each choice's words.
local FLOOR_LABELS = { margin = L["Least Return"], craft = L["Least per Craft"], plan = L["Least per Plan"],
	days = L["Price Days"] }
local function FloorWord(field, v)
	if field == "margin" then return Pct(v) end
	if field == "days" then return tostring(v) end
	return Money(v)
end
local function FloorPickers(list)
	local floors = Profit.Floors()
	local choices = R.FloorChoices and R.FloorChoices() or {}
	for _, f in ipairs(choices) do
		local field = f.field
		if FLOOR_LABELS[field] then
			local keys, values = {}, {}
			for _, v in ipairs(f.choices or {}) do
				local k = tostring(v)
				keys[#keys + 1] = k
				values[k] = FloorWord(field, v)
			end
			list[#list + 1] = { label = FLOOR_LABELS[field], keys = keys, values = values,
				current = tostring(floors[field]), onPick = function(k) Profit.SetFloor(field, tonumber(k)) end }
		end
	end
end

local function Pickers(d)
	local scopes = { known = L["Known"], all = L["Known and Learnable"] }
	local budgets, keys = {}, {}
	for _, share in ipairs(Profit.SHARES) do
		local k = tostring(share)
		keys[#keys + 1] = k
		budgets[k] = L["%d%% of Gold"]:format(share)
	end
	local list = {
		{ label = L["Show Recipes"], keys = { "known", "all" }, values = scopes, current = Profit.Scope(),
		  onPick = function(k) Profit.SetScope(k) end },
		{ label = L["Spend"], keys = keys, values = budgets, current = tostring(Profit.Share()),
		  onPick = function(k) Profit.SetShare(tonumber(k)) end },
	}
	-- Price Basis: Glowey's Recipes' setting (the options row writes the same). Its warning in chat
	-- comes from Glowey's Recipes' settings hook, whichever wrote it.
	local bases, bkeys = {}, {}
	for _, c in ipairs(R.BasisChoices()) do
		bkeys[#bkeys + 1] = c.key
		bases[c.key] = c.label
	end
	list[#list + 1] = { label = L["Price Basis"], keys = bkeys, values = bases, current = Profit.Basis(),
		onPick = function(k) Profit.SetBasis(k) end }
	FloorPickers(list)
	d:Pickers(list)
	-- While the basis is short on some of this profession's items, one line says so (the count is
	-- Glowey's Recipes', worked out a slice a frame when this page asks; drawn again once done).
	local c = R.Coverage()
	if not c then
		R.BasisCoverage(function() if Profit._Showing() then R.Redraw() end end)
	elseif c.short > 0 then
		local used = c.basis == "lowest" and "median" or "lowest"
		local word
		for _, ch in ipairs(R.BasisChoices()) do
			if ch.key == c.basis then word = ch.label end
			if ch.key == used then used = ch.label end
		end
		d:Line(L["%s short on %d of %d items: %s used."]:format(word or c.basis, c.short, c.total, used), "small", "WARN")
	end
end

-- The Change Floors link: the floors' pickers are at the top of the page, so it scrolls there.
-- (A row: the mouse and a controller reach it alike.)
local function ChangeFloors(d)
	d:Row({ left = L["Change Floors"], leftInk = "ACCENT", onClick = function()
		if type(d.Top) == "function" then d:Top() end
	end })
end

-- How old the oldest Auction House price a plan buys with is, in words ("Prices 2 Days Old").
local function AgeWords(plan)
	local oldest
	for itemID in pairs(plan.buy or {}) do
		local s = ns.Market.Signal(itemID)
		if s and type(s.age) == "number" and (not oldest or s.age > oldest) then oldest = s.age end
	end
	if not oldest then return nil end
	if oldest >= DAY then
		local n = math.floor(oldest / DAY)
		return Plural(n, "Prices %d Day Old", "Prices %d Days Old"):format(n)
	end
	local n = math.max(1, math.floor(oldest / HOUR))
	return Plural(n, "Prices %d Hour Old", "Prices %d Hours Old"):format(n)
end

-- What a plan's Auction House prices, all just read by Check Prices, are: still an estimate, with how long ago the
-- oldest was read.
local function CheckedWords(plan)
	local oldest
	for itemID, count in pairs(plan.buy or {}) do
		local _, _, _, how = R.PlanCost(itemID, count)
		local s = how == "auction" and ns.Market.Signal(itemID)
		if s and type(s.age) == "number" and (not oldest or s.age > oldest) then oldest = s.age end
	end
	if not oldest then return L["Estimate"] end
	return L["Estimate · Prices Checked %d Min Ago"]:format(math.max(1, math.floor(oldest / 60)))
end

-- Nothing clears the floors: said, and which floor the best plan missed, with no amount (an amount
-- under the floors is never drawn: owner decisions 7 and 8). The Change Floors link follows.
local function NothingClears(d, plan)
	d:Line(L["No plan clears the floors."], "small", "OFF")
	if plan.short and plan.short > 0 then
		d:Line(L["Profit If All Sell, Under %s"]:format(Pop(L["Least per Plan"])), "small", "OFF")
	end
end

-- Why the page has nothing to list: "linked" | "nodata" | "noprices", or nil.
local function Blocked()
	local prof = R.Profession()
	if prof and prof.linked then return "linked" end
	if not prof then return "nodata" end
	if not R.HasPrices() then return "noprices" end
	return nil
end

-- What the page shows, read only (R.RegisterTab's view; the page draws from it):
--   { state = "linked" (another player's recipes) | "nodata" (no profession) | "noprices" (no Auction House prices) |
--       "working" (the first search under way: nothing to list yet) | "ready",
--     updating (true: a newer search is under way; the rows are the last one's),
--     note (LineNote(row): the words on a row's line, whether they warn), tip (RowTip(row, why, planned)),
--     and when ready: rows (every recipe that clears the floors, best first), best (Best Profit's rows), stale (how many
--     have stale prices), ageless (a price of `best` has no known age), plan (Profit.Plan's), budget, have (gold the plan
--     may spend, gold on hand; nil: not known), under (how many are under the floors), stats (the search's) }
-- Amounts are copper a craft on the rows, in all on the plan. A sale or profit is always an estimate; a cost is one when
-- its `ah` is set (row.ah, pick.ah, plan.ah).
-- Asked as the page is drawn: like it, it starts the search when the answer is out of date (Profit.Peek).
function Page.View(d)
	local v = { state = Blocked(), updating = false, note = LineNote, tip = RowTip }
	if v.state then return v end
	local found, working = Profit.Peek()
	v.updating = working and true or false
	if not found then
		v.state = "working"
		return v
	end
	v.state = "ready"
	-- (An item the game has no data for yet: the doc is drawn again once it has.)
	for _, id in ipairs(found.unsure or {}) do ItemName(id, d) end
	v.best, v.stale, v.ageless = Profit.Best(found)
	v.budget, v.have = Profit.Spendable()
	v.plan = PlanFor(found, v.budget)
	v.rows = {}
	for _, r in ipairs(found.rows) do
		if not Profit.Bound(r.itemID) then v.rows[#v.rows + 1] = r end
	end
	v.stats, v.under = found.stats, found.stats.under or 0
	return v
end

local function PlanPart(d, ctx, v)
	local budget, have, plan = v.budget, v.have, v.plan
	d:Heading(L["Plan"])
	if budget then
		d:Line(L["Up to %s of %s."]:format(Money(math.floor(budget * 10000)), Money(math.floor(have * 10000))), "small", "LABEL")
	end
	if #plan.picks == 0 then
		NothingClears(d, plan)
		return plan
	end
	d:Row({ left = plan.ah and L["Total Crafting Estimate"] or L["Total Crafting Cost"], leftInk = "LABEL", right = Money(plan.cost), rightInk = "VALUE" })
	d:Row({ left = L["Profit If All Sell (Estimate)"], leftInk = "LABEL", right = Money(plan.profit), rightInk = "GOOD" })
	-- Exact only with everything bought at vendors; else an Estimate, with how old its prices are.
	local buttons = {}
	local queued = Profit.Queued(plan)
	buttons[1] = { text = queued and L["Plan Queued"] or L["Queue the Plan"], onClick = function()
		local ok, why = Profit.QueuePlan(plan)
		if ok then
			R.Print(L["Plan queued: the vendor and Auction House strips list what to buy."])
			R.SetTab("queue")
		elseif why == "queued" then
			R.Print(L["Plan already queued: see the %s tab."]:format(Pop(L["Queue"])))
		end
	end }
	if plan.exact and not plan.ah then
		d:Line(L["Exact Costs"], "small", "GOOD")
	elseif plan.exact then
		d:Line(CheckedWords(plan), "small", "TEXT")
	elseif R.CanCheckPrices and R.CanCheckPrices() then
		d:Line(L["Estimate · Check Prices"], "small", "WARN")
		buttons[2] = { text = L["Check Prices"], onClick = function() Profit.CheckPrices(plan) end }
	else
		local age = AgeWords(plan)
		d:Line(age and (L["Estimate"] .. " · " .. age) or L["Estimate"], "small", "WARN")
	end
	d:Buttons(buttons)
	for _, p in ipairs(plan.picks) do
		local r = p.row
		local name, icon = ItemName(r.itemID, d)
		local made = {}
		for _, m in ipairs(p.make) do made[#made + 1] = ("%s x %d"):format(RecipeName(m.spell), m.crafts) end
		local sub = L["Profit If All Sell (Estimate)"] .. " · "
			.. (p.ah and L["Total Crafting Estimate %s"] or L["Total Crafting Cost %s"]):format(Money(p.cost))
		if #made > 0 then sub = sub .. " · " .. L["First Make %s"]:format(table.concat(made, ", ")) end
		local note, warned = LineNote(r)
		if warned then sub = sub .. " · " .. note end
		d:Row({ icon = icon, left = ("%s x %d"):format(name, p.n), right = Money(p.profit), rightInk = "GOOD",
			sub = sub, subInk = warned and "WARN" or "TEXT", tip = RowTip(r, nil, true),
			onClick = ctx.pick and function() ctx.pick(r.spell) end or nil })
	end
	return plan
end

-- A recipe's row, in Best Profit and in the list under the plan.
local function RecipeRow(d, ctx, r, plan)
	local name, icon = ItemName(r.itemID, d)
	-- One line: the scale of the amount, then the one note that matters most (Warnings).
	local note, warned = LineNote(r)
	local sub = L["Profit per Craft (Estimate)"] .. (note and " · " .. note or "")
	local row = { icon = icon, left = name, dim = not r.known,
		right = Money(r.profit), rightInk = r.suspect and "WARN" or "GOOD",
		sub = sub, subInk = warned and "WARN" or "OFF", tip = RowTip(r, plan.why[r]) }
	if r.known then
		row.onClick = ctx.pick and function() ctx.pick(r.spell) end or nil
		row.shift = { text = L["Queue 1"], run = function() R.Queue(r.spell, 1) end }
	elseif ctx.pickMissing then
		row.onClick = function() ctx.pickMissing(r.spell) end
	end
	d:Row(row)
end

-- Best Profit: the top three from prices at most a day old (Profit.Best). Recipes with a
-- stale price aren't in it: counted, and the Auction House to be scanned again.
local function BestPart(d, ctx, v)
	local rows, stale, ageless = v.best, v.stale, v.ageless
	if #rows == 0 and stale == 0 then return end
	d:Heading(L["Best Profit"])
	if stale > 0 then
		d:Line(Plural(stale, "%d recipe has stale prices. Rescan the Auction House for updated prices.",
			"%d recipes have stale prices. Rescan the Auction House for updated prices."):format(stale), "small", "WARN")
	end
	for _, r in ipairs(rows) do RecipeRow(d, ctx, r, v.plan) end
	if ageless then d:Line(L["Price age not known."], "tiny", "OFF") end
end

-- Why the list is empty. (The stats count only what can be sold.)
local function Empty(d, st)
	if st.checked == 0 then
		d:Line(L["Nothing these recipes make can be sold on the Auction House."], "small", "OFF")
	elseif st.priced == 0 then
		d:Line(L["Nothing made here has a recent Auction House price: scan the Auction House."], "small", "OFF")
	elseif st.costed == 0 then
		d:Line(L["Some products have prices; some materials don't yet."], "small", "OFF")
	end
end

function Page.Draw(d, ctx)
	local blocked = Blocked()
	if blocked == "linked" then
		d:Line(L["Another player's recipes: Profit covers only this character's."], "small", "OFF")
		return
	end
	if blocked == "nodata" then
		d:Line(L["No recipe data for this profession."], "small", "OFF")
		return
	end
	R.PricesNote(d)
	if blocked == "noprices" then
		d:Line(L["Needs Auction House prices: turn on %s in the options, then scan or browse the Auction House."]:format(Pop(L["Use Auction House Prices"])), "small", "WARN")
		return
	end
	Pickers(d)
	-- (After the pickers, so a search starts where it did.)
	local v = Page.View(d)
	if v.state ~= "ready" then
		d:Line(L["Working out what sells..."], "small", "OFF")
		return
	end
	if v.updating then d:Line(L["Updating prices..."], "tiny", "OFF") end
	BestPart(d, ctx, v)
	local plan = PlanPart(d, ctx, v)
	d:Heading(L["Recipes That Sell for More"])
	local rows, stats = v.rows, v.stats
	if #rows == 0 then Empty(d, stats) end
	local st = d.state
	local limit = st.profitMore and #rows or math.min(#rows, SHOWN)
	for i = 1, limit do
		RecipeRow(d, ctx, rows[i], plan)
	end
	if #rows > limit then
		d:Row({ left = L["Show %d More"]:format(#rows - limit), leftInk = "ACCENT",
			onClick = function()
				st.profitMore = true
				if ctx.redraw then ctx.redraw() end
			end })
	end
	-- (Under the floors: not listed, one count line and the way to change them.)
	local under = v.under
	if under > 0 then
		d:Line(Plural(under, "%d recipe under the floors.", "%d recipes under the floors."):format(under), "small", "OFF")
	end
	-- (Priced, but a material isn't: not listed. Said so, unless the empty list's line says it.)
	local hidden = stats.priced - stats.costed
	if hidden > 0 and stats.costed > 0 then
		d:Line(Plural(hidden, "%d more needs a material price.", "%d more need a material price."):format(hidden), "small", "OFF")
	end
	if under > 0 or #plan.picks == 0 then ChangeFloors(d) end
	d:Gap(6)
	d:Line(L["Sales aren't known: a plan makes a tenth of what's listed, else 1."], "tiny", "OFF")
end

R.RegisterTab("profit", L["Profit"], Page.Draw, Page.View)

-- (For the tests.)
Page._MarketText = MarketText
Page._RowTip = RowTip
Page._Warnings = Warnings
