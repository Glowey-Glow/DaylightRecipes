-- The Profit tab in Glowey's Recipes' window, drawn on its doc as its own pages are (R.RegisterTab:
-- its Doc.lua's d:Line, d:Row, d:Pickers...): where the prices come
-- from, two pickers (the recipes searched, the plan's budget), the plan (what to craft and how
-- many, the gold it takes and makes, Queue the Plan), and every recipe that sells for more than
-- it costs, best first, with what the market says of it. The numbers are Profit.lua's and
-- Market.lua's: see their headers.
local _, ns = ...
if not ns.ok then return end

local R, Profit = ns.R, ns.Profit
local L, Plural = ns.L, ns.Plural
local ItemName, RecipeName, Money, Color = R.ItemName, R.RecipeName, R.Money, R.Color
local Page = {}
ns.Page = Page

local SHOWN = 25          -- recipes listed before "Show More"

local function Pct(v) return L["%d%%"]:format(math.floor(math.abs(v) * 100 + 0.5)) end

-- What the market says of an item, in a few words, and its ink: the tooltip's "Market: ..." line
-- (or, with under three days of history, "Price history: 1 day of 3", in the quiet ink).
local function MarketText(sig)
	if not sig or not sig.usual then
		local days = sig and sig.days or 0
		return Plural(days, "Price history: %d day of 3", "Price history: %d days of 3"):format(days), "OFF", true
	end
	local parts, ink = {}, "TEXT"
	local t = sig.trend or 0
	if t >= 0.05 then
		parts[#parts + 1] = L["up %s on its usual price"]:format(Pct(t))
	elseif t <= -0.05 then
		parts[#parts + 1] = L["down %s on its usual price"]:format(Pct(t))
	else
		parts[#parts + 1] = L["at its usual price"]
	end
	if sig.pace == "selling" then
		parts[#parts + 1] = L["selling well"]
		ink = "GOOD"
	elseif sig.pace == "slow" then
		parts[#parts + 1] = L["selling slowly"]
		ink = "WARN"
	end
	if sig.sold and sig.sold >= 1 then
		local n = math.floor(sig.sold + 0.5)
		parts[#parts + 1] = Plural(n, "about %d sells a day", "about %d sell a day"):format(n)
	end
	return table.concat(parts, " · "), ink
end

-- The warnings a recipe can have, the most important first: you can't craft it yet (learn it /
-- buy the recipe), the profit is probably not real (check this price), it may have moved (price is
-- stale), it may sit on the Auction House (selling slowly). The row's line says the first; the
-- tooltip the rest (Also: ...), selling slowly left to its Market line.
local function Warnings(r)
	local out = {}
	if not r.known then
		out[#out + 1] = { key = "learn", text = r.learnHow == "auction" and L["buy the recipe first"] or L["learn it first"] }
	end
	if r.suspect then out[#out + 1] = { key = "suspect", text = L["check this price: over six times its materials"] } end
	if r.stale then out[#out + 1] = { key = "stale", text = L["price is stale"] } end
	local sig = r.signal
	if sig and sig.usual and sig.pace == "slow" then out[#out + 1] = { key = "slow", text = L["selling slowly"] } end
	return out
end

local function LearnText(r)
	local cost = (r.learn or 0) > 0 and Money(r.learn) or L["free"]
	local at = r.learnAt and r.learnAt > 0 and r.learnAt
	if r.learnHow == "vendor" then
		return at and L["learn it from a vendor (%s) at %d"]:format(cost, at) or L["learn it from a vendor (%s)"]:format(cost)
	elseif r.learnHow == "auction" then
		return L["buy the recipe on the Auction House (%s)"]:format(cost)
	end
	return at and L["learn it from a trainer (%s) at %d"]:format(cost, at) or L["learn it from a trainer (%s)"]:format(cost)
end

-- The tooltip of a recipe's row: what it makes, its numbers, and what the market says.
local function RowTip(r)
	return function(tip)
		if tip.SetItemByID then tip:SetItemByID(r.itemID) else tip:SetSpellByID(r.spell) end
		tip:AddLine(" ")
		local each = r.each ~= 1 and (" " .. L["(Makes %s)"]:format(r.each)) or ""
		-- (One craft's numbers, labeled as the Leveling Guide's: a craft's sale is all it makes.)
		tip:AddDoubleLine(L["Materials per Craft"], Money(r.cost), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine(L["Auction House, After the 5% Cut"] .. each, Money(r.sale), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine(L["Profit per Craft"], Money(r.profit), 1, 1, 1, Color("GOOD"))
		local s = r.signal
		if s and s.usual then
			tip:AddDoubleLine(L["Usual Price (the Week's Median)"], Money(s.usual), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
		end
		if s and s.listed then tip:AddDoubleLine(L["Listed at Your Last Scan"], tostring(s.listed), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8) end
		-- What the row's line leaves out: how to learn it, the other warnings, the market, the margin,
		-- a cooldown. Warnings first, in the warning ink.
		local warns = Warnings(r)
		local also = {}
		for i, w in ipairs(warns) do
			if w.key == "learn" then
				tip:AddLine(L["First, %s."]:format(LearnText(r)), Color("WARN"))
			elseif i > 1 and w.key ~= "slow" then
				also[#also + 1] = w.text
			end
		end
		if #also > 0 then tip:AddLine(L["Also: %s"]:format(table.concat(also, " · ")), Color("WARN")) end
		local words, ink, early = MarketText(s)
		tip:AddLine(early and words or L["Market: %s"]:format(words), Color(ink))
		tip:AddLine(L["Returns %s on the gold."]:format(Pct(r.margin or 0)), Color("TEXT"))
		if r.cooldown then tip:AddLine(L["It's on a cooldown."], Color("TEXT")) end
		if r.matTrend and math.abs(r.matTrend) >= 0.05 then
			tip:AddLine((r.matTrend < 0 and L["Its materials are %s under their usual price: a good time to buy."]
				or L["Its materials are %s over their usual price."]):format(Pct(r.matTrend)), Color(r.matTrend < 0 and "GOOD" or "WARN"))
		end
		tip:AddLine(L["It sells at the lower of the price now and its usual price."], 0.62, 0.62, 0.62, true)
		if r.known then
			tip:AddLine(L["Click to see the recipe · Shift-click to queue one"], Color("LABEL"))
		end
	end
end

-- The plan, kept for one search, budget (what may be spent: nil, no limit) and set of prices.
local planOf, planFor
local function PlanFor(found, budget)
	local key = tostring(found) .. ":" .. tostring(budget) .. ":" .. R.Version()
	if planFor ~= key then
		planOf, planFor = Profit.Plan(found, budget), key
	end
	return planOf
end

local function Pickers(d)
	local scopes = { known = L["Known"], all = L["Known and Learnable"] }
	local budgets, keys = {}, {}
	for _, share in ipairs(Profit.SHARES) do
		local k = tostring(share)
		keys[#keys + 1] = k
		budgets[k] = L["%d%% of My Gold"]:format(share)
	end
	d:Pickers({
		{ label = L["Show Recipes"], keys = { "known", "all" }, values = scopes, current = Profit.Scope(),
		  onPick = function(k) Profit.SetScope(k) end },
		{ label = L["Spend"], keys = keys, values = budgets, current = tostring(Profit.Share()),
		  onPick = function(k) Profit.SetShare(tonumber(k)) end },
	})
end

local function PlanPart(d, ctx, found)
	local budget, have = Profit.Spendable()
	local plan = PlanFor(found, budget)
	d:Heading(L["Plan"])
	-- (What it may spend: the share of your gold picked.)
	if budget then
		d:Line(L["Up to %s of your %s."]:format(Money(math.floor(budget * 10000)), Money(math.floor(have * 10000))), "small", "LABEL")
	end
	if #plan.picks == 0 then
		d:Line(budget and L["Nothing you know pays for itself within this budget right now."]
			or L["Nothing you know pays for itself right now."], "small", "OFF")
		return
	end
	-- (The whole plan's totals, as the Leveling Guide's step card labels them.)
	d:Row({ left = L["Cost in All"], leftInk = "LABEL", right = Money(plan.cost), rightInk = "VALUE" })
	d:Row({ left = L["Profit in All"], leftInk = "LABEL", right = Money(plan.profit), rightInk = "GOOD" })
	d:Buttons({ { text = L["Queue the Plan"], onClick = function()
		if Profit.QueuePlan(plan) then
			R.Print(L["The plan is in your crafting queue: the strips at vendors and the Auction House list what to buy."])
			R.SetTab("queue")
		end
	end } })
	for _, p in ipairs(plan.picks) do
		local r = p.row
		local name, icon = ItemName(r.itemID, d)
		local made = {}
		for _, m in ipairs(p.make) do made[#made + 1] = ("%s x %d"):format(RecipeName(m.spell), m.crafts) end
		-- (A pick's amounts are for all its crafts: said so.)
		local sub = L["Profit in all"] .. " · " .. L["Cost in all %s"]:format(Money(p.cost))
		if #made > 0 then sub = sub .. " · " .. L["first make %s"]:format(table.concat(made, ", ")) end
		d:Row({ icon = icon, left = ("%s x %d"):format(name, p.n), right = Money(p.profit), rightInk = "GOOD",
			sub = sub, subInk = "TEXT", tip = RowTip(r),
			onClick = ctx.pick and function() ctx.pick(r.spell) end or nil })
	end
end

-- Why the list is empty. (The stats count only what can be sold: what's bound when made is no
-- part of the search, Profit.lua's Search.)
local function Empty(d, found)
	local st = found.stats
	if st.checked == 0 then
		d:Line(L["Nothing these recipes make can be sold on the Auction House."], "small", "OFF")
	elseif st.priced == 0 then
		d:Line(L["None of what these recipes make has an Auction House price yet: scan the Auction House, then look again."], "small", "OFF")
	elseif st.costed == 0 then
		d:Line(L["Some of what they make has a price, but their materials don't all have one yet."], "small", "OFF")
	else
		d:Line(Plural(st.costed, "%d recipe has a price: it doesn't sell for more than its materials cost right now.",
			"%d recipes have a price: none sells for more than its materials cost right now."):format(st.costed), "small", "OFF")
	end
end

function Page.Draw(d, ctx)
	local prof = R.Profession()
	if prof and prof.linked then
		d:Line(L["These are someone else's recipes. Profit is worked out for your own."], "small", "OFF")
		return
	end
	if not prof then
		d:Line(L["There's no recipe data for this profession."], "small", "OFF")
		return
	end
	R.PricesNote(d)
	if not R.HasPrices() then
		d:Line(L["Profit needs Auction House prices: turn on Auction House prices in the options, then scan or browse the Auction House."], "small", "WARN")
		return
	end
	Pickers(d)
	local found, working = Profit.Peek()
	if not found then
		d:Line(L["Working out what sells..."], "small", "OFF")
		return
	end
	if working then d:Line(L["Updating with the latest prices..."], "tiny", "OFF") end
	-- (What the search took as sellable before the game had its data: asked for with the doc, so the
	-- page is drawn again when it comes, and Profit.Peek looks at its bind type then.)
	for _, id in ipairs(found.unsure or {}) do ItemName(id, d) end
	PlanPart(d, ctx, found)
	d:Heading(L["Recipes That Sell for More"])
	-- (What's bound when made isn't among them: Profit.lua's Search leaves it out. One whose data
	-- came in since the search is left out here too.)
	local rows = {}
	for _, r in ipairs(found.rows) do
		if not Profit.Bound(r.itemID) then rows[#rows + 1] = r end
	end
	if #rows == 0 then
		Empty(d, found)
	else
		local st = d.state
		local limit = st.profitMore and #rows or math.min(#rows, SHOWN)
		for i = 1, limit do
			local r = rows[i]
			local name, icon = ItemName(r.itemID, d)
			-- One line: the scale of the amount, then the one warning that matters most (Warnings),
			-- in the warning ink; with none, the line is quiet. The rest is in the tooltip.
			local warn = Warnings(r)[1]
			local sub = warn and (L["Profit per craft"] .. " · " .. warn.text) or L["Profit per craft"]
			local row = { icon = icon, left = name, dim = not r.known,
				right = Money(r.profit), rightInk = r.suspect and "WARN" or "GOOD",
				sub = sub, subInk = warn and "WARN" or "OFF", tip = RowTip(r) }
			if r.known then
				row.onClick = ctx.pick and function() ctx.pick(r.spell) end or nil
				row.shift = { text = L["Queue 1"], run = function() R.Queue(r.spell, 1) end }
			end
			d:Row(row)
		end
		if #rows > limit then
			d:Row({ left = L["Show %d More"]:format(#rows - limit), leftInk = "ACCENT",
				onClick = function()
					st.profitMore = true
					if ctx.redraw then ctx.redraw() end
				end })
		end
	end
	d:Gap(6)
	d:Line(L["Sales are guessed from your scans: the more days, the better."], "tiny", "OFF")
end

R.RegisterTab("profit", L["Profit"], Page.Draw)

-- (For the tests.)
Page._MarketText = MarketText
Page._RowTip = RowTip
Page._Warnings = Warnings
