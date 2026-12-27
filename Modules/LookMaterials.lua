-- Glowey's Recipes: Card Look's Materials tab, both styles (Modules/Look.lua has the contract): every material of the queue
-- (the open profession's part of it) or of the whole route. Standard: a card each with what is held of what is needed, and
-- on the right what is still to get, by where it comes from, and how old the prices are. Bold, across the page: a lane for
-- each place it comes from, or a wall of large pictures that fill (Materials View in the options), those totals under it.
-- The figures are LookViews.Materials'.
--   LookMaterials.Draw(left, right, ctx, bold)
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local LookMaterials = {}
ns.LookMaterials = LookMaterials

local LEFT = 460

function LookMaterials.Columns(_, bold) return bold and ns.Look.WIDE or LEFT end

local function Money(copper) return ns.Calc.Money(copper) end

-- Which materials: the player's last pick, else the queue's while something of this profession is queued.
local function From(line)
	local kept = ns.Look.Memory().from
	if kept == "queue" or kept == "route" then return kept end
	return ns.Queue and #ns.Queue.Of(line) > 0 and "queue" or "route"
end

-- ---------------------------------------------------------------------------------------------
-- What is on show
-- ---------------------------------------------------------------------------------------------

-- (gather, vendor and ah are lanes of the view: each shows its own units and price.)
local FILTERS = { { key = "all", text = L["All"] }, { key = "gather", text = L["Gather"], lane = true }, { key = "vendor", text = L["Vendor"], lane = true },
	{ key = "ah", text = L["Auction House"], lane = true }, { key = "missing", text = L["Missing"] } }

local function Pick(d, ctx, key, value)
	return function()
		d.state[key] = value
		d:Top()
		ctx.redraw()
	end
end

local FILTER_BUTTONS = { height = 20, pad = 20, gap = 2 }     -- one choice, so close together on every line they take

-- The filter's buttons; answers the one picked.
local function Filters(d, ctx)
	local picked = FILTERS[1]
	for _, f in ipairs(FILTERS) do if f.key == d.state.lookFilter then picked = f end end
	local buttons = {}
	for i, f in ipairs(FILTERS) do buttons[i] = { text = f.text, active = f == picked, onClick = Pick(d, ctx, "lookFilter", f.key) } end
	d:Buttons(buttons, nil, FILTER_BUTTONS)
	d:Gap(6)
	return picked
end

-- The materials a filter shows, what is all held last: { { m, its lane's row and that lane's key under a lane's filter }, ... }
local function Shown(view, filter)
	local out = {}
	if filter.lane then
		for _, lane in ipairs(view.lanes) do
			if lane.key == filter.key then
				for i, r in ipairs(lane.rows) do out[i] = { r.m, r, lane.key } end
			end
		end
		return out
	end
	for _, done in ipairs({ false, true }) do
		for _, m in ipairs(view.list) do
			if (m.done == true) == done and not (done and filter.key == "missing") then out[#out + 1] = { m } end
		end
	end
	return out
end

local function CardOf(m, r, key)
	if r then return ns.LookViews.Card(m, key, r.units, r.copper, r.withAH) end
	return ns.LookViews.Card(m)
end

-- Off the queue's buy list: a Shift-click, or the menu a press opens (a controller's way to it).
-- (ns.Changed: the strips at a vendor and the Auction House list the same.)
local function Removable(spec, m, from)
	if from ~= "queue" or m.vendorUnits + m.ahUnits + m.missing <= 0 then return spec end
	local function Remove() if ns.Shop.Remove("queue", m.itemID) then ns.Changed() end end
	spec.shift = { tip = L["Shift-click to remove from the list."], run = Remove }
	spec.rightClick = true
	spec.onClick = function(_, card)
		ns.API.Menu(card, { "remove" }, { remove = L["Remove"] }, nil, function() Remove() end, 140, { atCursor = true })
	end
	return spec
end

-- What the player took off the queue's list, under it.
local function RemovedCard(d, removed)
	if not removed[1] then return end
	local names, units = {}, 0
	for _, r in ipairs(removed) do
		names[#names + 1] = (ns.Doc.ItemName(r.m.itemID, d))
		units = units + r.units
	end
	-- (What it stands for: a press meant for the card there before does nothing. Cards' key.)
	local ids, mine = {}, {}
	for i, r in ipairs(removed) do ids[i], mine[r.m.itemID] = r.m.itemID, true end
	table.sort(ids)
	local key = "removed:" .. table.concat(ids, ",")
	ns.Cards.Card(d, { title = L["%d Removed From the List"]:format(units), titleInk = "TEXT", sub = table.concat(names, ", "), key = key,
		buttons = { { text = L["Put Back"], key = key, onClick = function()
			-- (What this card counts alone: another profession's removals stay.)
			ns.Shop.PutBack("queue", mine)
			ns.Changed()
		end } } })
end

-- What a lane comes to: { text, ink, units (those with a price of their own to say), known (a word: only a part has a
-- price), shared (units whose one price is in the Auction House's lane), names (theirs) }.
local INKS = { gather = "GOOD", none = "WARN" }

local function Figure(lane, d)
	local f, bare, names = { units = 0, shared = 0 }, false, {}
	for _, r in ipairs(lane.rows) do
		if r.withAH then
			f.shared = f.shared + r.units
			names[#names + 1] = (ns.Doc.ItemName(r.m.itemID, d))
		else
			f.units = f.units + r.units
			bare = bare or not r.copper
		end
	end
	f.names = table.concat(names, ", ")
	if (lane.key ~= "vendor" and lane.key ~= "ah") or f.units == 0 then
		f.text, f.ink = tostring(lane.units), INKS[lane.key]
	elseif lane.copper then
		f.text, f.money = Money(lane.copper), true
		if bare then f.known = lane.key == "ah" and L["Known Cost Estimate"] or L["Known Cost"] end
	else
		f.text, f.ink, f.money = L["No Price Yet"], "WARN", true
	end
	return f
end

-- ---------------------------------------------------------------------------------------------
-- Standard: a card each
-- ---------------------------------------------------------------------------------------------

local function MaterialCard(d, m, from, r, key)
	local c = CardOf(m, r, key)
	local spec = { itemID = m.itemID, held = c.held, need = c.need, right = c.sub, rightInk = c.subInk or "VALUE",
		sub = c.line or (r and c.word .. " " .. c.amount) or c.word, tip = c.tip }
	if c.parts then
		spec.note = table.concat(c.parts, " · ")
		-- (The queue's words have their prices in them.)
		if c.price and not c.said then spec.note = spec.note .. " · " .. c.price end
	else
		spec.note = c.price
	end
	spec.noteInk = c.partsInk or c.priceInk or (m.done and "TEXT" or "VALUE")
	ns.Cards.Card(d, Removable(spec, m, from))
end

-- ---------------------------------------------------------------------------------------------
-- Bold: lanes, or a wall of tiles
-- ---------------------------------------------------------------------------------------------

local ACROSS = 5
local LANE_INKS = { gather = "GOOD", vendor = "VALUE", ah = "ACCENT", none = "WARN" }

local function Tiles(d, list, from)
	local tiles = {}
	for i, e in ipairs(list) do
		local m = e[1]
		local c = CardOf(m, e[2], e[3])
		if c.parts then
			-- (Its number is large on the tile: where to buy it is said without one.)
			local lines = { c.word }
			lines[#lines + 1] = c.buyWord
			for at, text in ipairs(c.parts) do if at ~= c.buyAt then lines[#lines + 1] = text end end
			c.word, c.wordInk = table.concat(lines, "\n"), c.partsInk
			if c.said then c.price = nil end
		end
		tiles[i] = { "Tile", Removable(c, m, from) }
	end
	if tiles[1] then ns.Cards.Row(d, tiles, ACROSS) end
end

-- Answers true when it said how many materials are ready (the heading over the finished ones).
local function Lanes(d, view, from, filter)
	local lanes = {}
	for _, lane in ipairs(view.lanes) do
		if not filter.lane or filter.key == lane.key then
			local rows, f = {}, Figure(lane, d)
			for i, r in ipairs(lane.rows) do
				local c = CardOf(r.m, r, lane.key)
				c.note, c.noteInk = c.parts and table.concat(c.parts, " · ") or nil, c.partsInk
				-- (Sold out in a lane whose title says No Price Yet, for the others.)
				if lane.key == "none" and c.word ~= lane.title then c.note, c.noteInk = c.word .. (c.note and " · " .. c.note or ""), "WARN" end
				rows[i] = Removable(c, r.m, from)
			end
			-- (An amount never without its name; units under the lane's own title need none.)
			local label = lane.label
			if lane.key == "vendor" or lane.key == "ah" then label = f.money and (f.known or lane.label) or nil end
			lanes[#lanes + 1] = { "Lane", { title = lane.title, ink = LANE_INKS[lane.key], label = label, total = f.text, totalInk = f.ink, rows = rows } }
		end
	end
	if lanes[1] then ns.Cards.Row(d, lanes, #lanes == 4 and 2 or #lanes) end
	if filter.lane then return end
	-- (In no lane: made on the way, from disenchanting, taken off the list, an alt's to gather; then what is all held.)
	local rest, done = {}, {}
	for i, m in ipairs(view.rest) do rest[i] = { m } end
	Tiles(d, rest, from)
	if filter.key == "missing" or not view.done[1] then return end
	for i, m in ipairs(view.done) do done[i] = { m } end
	d:Heading(L["%d of %d Materials Ready"]:format(view.ready, view.count))
	Tiles(d, done, from)
	return true
end

-- Answers what Lanes does.
local function List(d, view, from, ctx, bold)
	local filter = Filters(d, ctx)
	local list, said = Shown(view, filter), nil
	if not list[1] then
		d:Line(L["None"], "small", "OFF")
	elseif not bold then
		for _, e in ipairs(list) do MaterialCard(d, e[1], from, e[2], e[3]) end
	elseif ns.Get("cardMaterials") == "wall" then
		Tiles(d, list, from)
	else
		said = Lanes(d, view, from, filter)
	end
	RemovedCard(d, view.removed)
	return said
end

-- ---------------------------------------------------------------------------------------------
-- The totals
-- ---------------------------------------------------------------------------------------------

-- said: how many materials are ready is on the page already.
local function Totals(d, view, from, plan, ctx, said)
	local t = view.total
	local ready = L["%d of %d Materials Ready"]:format(view.ready, view.count)
	if t.any then
		ns.Cards.Title(d, { label = t.label, title = t.copper and Money(t.copper) or L["No Price Yet"], ink = not t.copper and "WARN" or nil, px = 18 })
		if not said then d:Line(ready, "small", "LABEL") end
	elseif not said then
		ns.Cards.Title(d, { title = ready })
	end
	-- (No title over the rows: the first one has room and a rule before it, apart from the finished tiles.)
	local apart = said and not t.any
	local function Row(o)
		if apart then
			d:Gap(6)
			d:Rule()
			apart = false
		end
		d:Row(o)
	end
	for _, lane in ipairs(view.lanes) do
		local f, sub = Figure(lane, d), nil
		if f.money then
			sub = (f.known and f.known .. " · " or "") .. ns.Pages.BuyWord(lane.key, f.units)
		elseif lane.key == "none" then
			local names = {}
			for _, r in ipairs(lane.rows) do names[#names + 1] = (ns.Doc.ItemName(r.m.itemID, d)) end
			sub = table.concat(names, ", ")
		end
		if f.units > 0 then
			Row({ left = lane.label or lane.title, leftInk = "LABEL", right = f.text, rightInk = f.ink, sub = sub, subInk = "TEXT" })
		end
		-- (Bought at both places: this one's units; the one price is on the Auction House's line.)
		if f.shared > 0 then
			Row({ left = lane.title, leftInk = "LABEL", right = tostring(f.shared), sub = f.names, subInk = "TEXT" })
		end
	end
	-- (What an alt gathers. The queue doesn't buy it; the route's cost stays as it is, with this beside it.)
	if view.waiting[1] then
		local items, names, units = {}, {}, 0
		for i, r in ipairs(view.waiting) do
			items[r.m.itemID], names[i], units = true, (ns.Doc.ItemName(r.m.itemID, d)), units + r.units
		end
		local word = ns.Pages.WaitWord(items)
		if word then Row({ left = word, leftInk = "LABEL", right = tostring(units), sub = table.concat(names, ", "), subInk = "TEXT" }) end
	end
	if (t.tools or 0) > 0 then Row({ left = L["Total Tool Cost"], leftInk = "LABEL", right = Money(t.tools) }) end
	d:Gap(6)
	-- (What the amounts rest on; Check Prices reads every material bought at the Auction House or with no price.)
	local items, unpriced = {}, {}
	for _, m in ipairs(view.list) do
		if m.ahUnits > 0 or m.missing > 0 then items[#items + 1] = m.itemID end
		if m.missing > 0 then unpriced[#unpriced + 1] = m.itemID end
	end
	local whole = from == "route" and plan and plan.total or {}
	if items[1] then
		ns.RoutePage.PriceState(d, { exact = whole.exact, ah = t.ah, unpriced = unpriced, old = whole.oldItems, items = items, redraw = ctx.redraw })
	end
	if from == "queue" then ns.Pages.Prices(d) end
end

-- ---------------------------------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------------------------------

function LookMaterials.Draw(left, right, ctx, bold)
	local line, from = ns.state.line, From(ns.state.line)
	-- (Pop Out List at the right end of the title's line: PinnedList.lua's own button. It adds no height.)
	local pop = ns.PinnedList and ns.PinnedList.Button(left, left.y)
	-- (The title is the same for both: the lit button says which, and neither moves as it is pressed.)
	local function Choice(key, text)
		return { text = text, key = "from:" .. key, active = from == key, onClick = function()
			ns.Look.Memory().from = key
			left:Top()
			ctx.redraw()
		end }
	end
	ns.Cards.Strip(left, { title = L["Materials"], choice = { Choice("queue", L["Queue"]), Choice("route", L["Whole Route"]) },
		room = pop and pop:GetWidth() or 0 })
	local P, plan = ns.RoutePage.Parts, nil
	if from == "route" then
		if ns.Pages.NoData(left) then return end
		plan = P.PlanOr(left, line)
		if not plan then return end
		if P.FreshDraw(left, line, plan) then
			left:Unpin()
			left.state.asked = nil
		end
		P.CantGatherAsk(left, line)
	end
	local view = ns.LookViews.Materials(line, plan, from)
	if not view or view.count == 0 then
		if from == "queue" and #ns.Queue.Of(line) > 0 then
			-- (Before the holdings are known: what the queue takes, without prices, as the Queue tab.)
			local ids, needs = {}, ns.Queue.NeedsByLine()[line] or {}
			for id in pairs(needs) do ids[#ids + 1] = id end
			table.sort(ids)
			for _, id in ipairs(ids) do ns.Pages.MaterialRow(left, id, needs[id], 0, true) end
			if not ids[1] then left:Line(L["None"], "small", "OFF") end
		elseif from == "queue" then
			left:Line(L["Nothing queued."], "body", "OFF")
			left:Line(L["Queue a recipe from the Recipes tab."], "small", "OFF")
		else
			left:Line(L["No steps left."], "body", "OFF")
		end
	else
		local said = List(left, view, from, ctx, bold)
		-- (Across the page they stand under the materials.)
		Totals(right or left, view, from, plan, ctx, said)
	end
	if plan then
		-- (What the route still has to gather or buy at the Auction House: who else can get it. UI/AltLines.lua.)
		local AL, items = ns.AltLines, {}
		for _, m in ipairs(AL and AL.Items and view and view.list or {}) do
			local n = m.gather + m.ahUnits + m.missing - m.promised
			if n > 0 then items[#items + 1] = { item = m.itemID, want = n } end
		end
		if items[1] then AL.Items(left, items) end
		P.StillToMake(left, plan)
		P.WhereToFarm(left, plan)
		P.FromDisenchanting(left, plan)
	end
end
