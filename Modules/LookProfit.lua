-- Glowey's Recipes: Card Look's Profit tab, both styles (Modules/Look.lua has the contract). Glowey's Recipes: Profit draws
-- its own page on a doc of ours (ns.ExtraTabs.profit): here that page is run without drawing (LookViews.Recorder), its
-- recipes become cards with their cost and sale as bars, and everything else, the pickers, the plan with its buttons and
-- the notes, is drawn as the plugin has it, in its own words. The figures are the plugin's view's. Standard has the pickers
-- and the plan on the right; Bold goes across the page, two cards to a line and every recipe with its place in the list.
--   LookProfit.Draw(left, right, ctx, bold)
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local LookProfit = {}
ns.LookProfit = LookProfit

local LEFT = 460
local ACROSS = 2            -- cards to a line across the page (Bold): none half empty
local FOLD = "look-profit"

local function Extra() return ns.ExtraTabs and ns.ExtraTabs.profit or nil end

-- (An older Profit hands out no view: its own page, across the frame.)
function LookProfit.Columns(_, bold)
	local extra = Extra()
	return not bold and extra and extra.view and LEFT or ns.Look.WIDE
end

-- The largest amount of the rows on show: one scale for every bar.
local function Most(rows)
	local most = 0
	for _, r in ipairs(rows) do most = math.max(most, r.cost or 0, r.sale or 0, math.abs(r.profit or 0)) end
	return most
end

-- Draws the from-th to the to-th of the page's pieces; its first #rows rows are the recipes', each a card with the row's own
-- presses and tooltip. notes: a row -> its note's words and whether they warn. across: Bold's cards, ACROSS to a line, kept
-- until the last of them or any other piece comes, so the order of the page stays.
local function Section(d, items, from, to, rows, notes, most, ranked, across)
	local at, cards = 0, {}
	local function Out()
		if cards[1] then ns.Cards.Row(d, cards, ACROSS) end
		cards = {}
	end
	ns.LookViews.Replay(d, items, from, to, function(_, name, o)
		if name ~= "Row" or at >= #rows then
			Out()
			return false
		end
		at = at + 1
		local r = rows[at]
		local text, warned = notes[r][1], notes[r][2]
		-- (A Shift-click queues one; a right-click, a controller's Y, has it in a menu.)
		local queue = o.shift and o.shift.run or nil
		local onClick = (o.onClick or queue) and function(button, card)
			if button == "RightButton" then
				ns.API.Menu(card, { "queue" }, { queue = L["Queue 1"] }, nil, function() queue() end, 140, { atCursor = true })
			elseif o.onClick then
				o.onClick(button, card)
			end
		end or nil
		local spec = { itemID = r.itemID, rank = ranked and at or nil, cost = r.cost, costAH = r.ah, sale = r.sale, saleAH = true,
			profit = r.profit, most = most, ink = r.suspect and "WARN" or nil, note = text, noteInk = warned and "WARN" or nil,
			under = across, dim = not r.known, tip = o.tip, onClick = onClick, rightClick = queue ~= nil or nil, shift = queue and { run = queue } or nil }
		if across then cards[#cards + 1] = { "Profit", spec } else ns.Cards.Profit(d, spec) end
		return true
	end)
	Out()
end

-- Whether the recipes' rows among the from-th to the to-th of the page's pieces are the view's `rows`, in its order: the
-- section's first rows, each with a tooltip, the item's name and its profit. No other row there has a tooltip.
local function Matches(items, from, to, rows)
	local at = 0
	for i = from, to do
		local o = items[i][1] == "Row" and items[i][2] or nil
		if o then
			at = at + 1
			local r = rows[at]
			if (r ~= nil) ~= (o.tip ~= nil) then return false end
			if r and (o.right ~= ns.Calc.Money(r.profit) or o.left ~= (ns.Doc.ItemName(r.itemID))) then return false end
		end
	end
	return at >= #rows
end

-- The plugin's page, run without drawing, and its parts by its headings: Best Profit (when there is one), the plan, the
-- recipes; before them the note on the prices, the pickers and the lines under them. nil: not the page known here (its search
-- isn't done, or its pieces aren't the view's). Nothing is drawn. An error in it is the caller's.
local function Prepare(extra, left, side, ctx)
	local view = extra.view and extra.view(left) or nil
	if not view or view.state ~= "ready" then return nil end
	local rec = ns.LookViews.Recorder(left.state)
	-- (Its Change Floors link goes to the pickers: their fold.)
	rec.Top = function()
		side.state.fold = side.state.fold or {}
		side.state.fold[FOLD] = true
		side:Top()
		ctx.redraw()
	end
	extra.draw(rec, ctx)

	local items, heads, pickers = rec.items, {}, nil
	for i, it in ipairs(items) do
		if it[1] == "Heading" then heads[#heads + 1] = i end
		if it[1] == "Pickers" and not pickers and not heads[1] then pickers = i end
	end
	if not pickers or #heads < 2 or #heads > 3 then return nil end
	local plan, list = heads[#heads - 1], heads[#heads]

	-- (The recipes it lists, each a row with a tooltip; Show More and Change Floors have none.)
	local shown = {}
	for i = list + 1, #items do
		if items[i][1] == "Row" and items[i][2].tip then shown[#shown + 1] = view.rows[#shown + 1] end
	end
	local best = view.best or {}
	if not heads[3] and best[1] then return nil end
	if heads[3] and not Matches(items, heads[1], plan - 1, best) or not Matches(items, list, #items, shown) then return nil end
	local notes = {}
	for _, rows in ipairs({ best, shown }) do
		for _, r in ipairs(rows) do notes[r] = { view.note(r) } end
	end
	return { view = view, items = items, waits = rec.waits, heads = heads, pickers = pickers, plan = plan, list = list, best = best, shown = shown,
		notes = notes, most = math.max(Most(best), Most(shown)) }
end

function LookProfit.Draw(left, right, ctx, bold)
	local extra = Extra()
	if not extra then return end
	-- (Where the pickers' fold and the plan are: the right column; across the page, over and under the recipes.)
	local side = right or left
	local ok, p = pcall(Prepare, extra, left, side, ctx)
	if not ok then geterrorhandler()(p) end
	-- (Another page than the one known here: today's, whole.)
	if not ok or not p then return extra.draw(left, ctx) end
	for _, id in ipairs(p.waits) do left:Wait(id) end
	local view, items, heads, pickers, plan, list = p.view, p.items, p.heads, p.pickers, p.plan, p.list
	local function Settings()
		if side:Fold({ key = FOLD, title = L["Settings"], open = false, redraw = ctx.redraw }) then
			ns.LookViews.Replay(side, items, pickers, pickers)
		end
		-- (A price basis short of its days, prices being worked out again: said whether the pickers show or not.)
		ns.LookViews.Replay(side, items, pickers + 1, (heads[1] or #items + 1) - 1)
	end
	ns.LookViews.Replay(left, items, 1, pickers - 1)
	if not right then
		Settings()
		left:Gap(8)
	end
	local top = view.best and view.best[1]
	if top and top.profit then
		ns.Cards.Title(left, { label = L["Best Profit per Craft (Estimate)"], title = (ns.Doc.ItemName(top.itemID, left)),
			right = ns.Calc.Money(top.profit), rightInk = "GOOD", rightPx = 18 })
	end
	if heads[3] then Section(left, items, heads[1], plan - 1, p.best, p.notes, p.most, true, bold) end
	Section(left, items, list, #items, p.shown, p.notes, p.most, bold == true, bold)
	if right then Settings() end
	ns.LookViews.Replay(side, items, plan, list - 1)
end
