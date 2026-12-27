-- Glowey's Recipes: Card Look's joined views (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md part 2): what a page of cards needs from
-- several of the read-only views, in one answer. Read only: no frames, nothing saved, no solve started (they take the
-- plan RoutePage.Parts.PlanOr gave, the only door). Asked once a draw, never kept: only the bar's answer is handed to the page
-- under it, in that same draw (Said). The tables are not to be written to.
-- line: a profession's line; st: a step of plan.steps (the plan's own table); spell, itemID: ids; money in copper.
--
--   Known(spell)                whether it is one of the open profession's own recipes
--   Recipe(spell, d)            name, icon (nil: not known)
--   Current(plan)               the step the plan's skill stands in, or nil: every step is done
--   Picked(plan, line)          the step picked on the Route tab, else the current one, else nil
--   Near(plan, st, by)          the step by (-1 or 1) from st, gaps passed over, or nil
--   NextAction(plan, line, st)  the first thing a step asks for. st: nil = the current step
--       { kind, label, amount, amountInk, where, button, go, more, tip, waits }, all but kind and label may be nil
--       kind    "rank", "learn", "tools", "bank", "craft", "queue"; "step" (a later step that asks for nothing yet);
--               "none" (no step to do: label says so)
--       label, amount (a fee, a price or a count), where: ready texts
--       button  what does it; go: the way there; more: a second thing (Queue to Skill n). Each a table as D:Buttons
--               takes (text, onClick, off, tip, secure, after): hand it over as it is
--       waits   item ids whose names aren't known yet: d:Wait each
--       nil: linked recipes, no profession, no route yet
--       second: what it asked of RoutePage.Parts on the way, by its name there { Gate, Learn, Bank = a Recorder }, or nil
--   Said(plan, line, st)        NextAction's answers for the page under the bar: the bar's own, where it asked for this step in this
--                               same draw of the window and nothing they rest on has moved; else asked anew
--   Bar(ctx)                    what the Next Action bar shows now (Cards.Bar): { label, title, amount, amountInk, where,
--                               buttons = { D:Buttons' tables in their order, main = true on one }, waits }, or nil
--   Road(plan, line, d)         { stops, flags, from, to, today, highest, highestAt, costAH, missing, picked, current }
--       stops   one for each of plan.steps: { step, view (RoutePage.StepView, no training), name, icon, label (its number), from, to,
--               cost (nil: no price), costLabel (what that cost is, Estimate said), costAH, missing, picked, now, done };
--               a gap: { step, gap = true, from, to }
--       flags   one for each rank: { row (plan.ranks' own, for Parts.Rank), at (skill), before (the place in stops it
--               stands before; #stops + 1: after the last), text, amount, where }
--       highest, highestAt: the largest cost and its place in stops (nil: no step has a price; a tie: the first)
--   Totals(plan, d)             { purchase, toBuy, training, patterns }, each { copper (nil: No Price Yet), ah, missing,
--                               label (says Estimate where an Auction House price is in it, Known where one is missing) };
--                               patterns also sub: those with no price, and what others cost in something other than gold
--   StepPrices(plan, st)        what the step's prices rest on, for RoutePage.PriceState
--   Largest(plan, st)           the material that costs most of the step: itemID, copper, ah, units; or nil
--   Crafts(list)                the crafts of queue entries (Queue.Of's), in all
--   Recorder(state), Replay(d, items, from, to, instead), Any(list)     a page's own functions run without drawing, their
--                               pieces drawn on a doc after, and whether any would draw something
--   Parts(plan, st)             the step's materials, in the recipe's order, then those of its parts and tools:
--                               { itemID, need, held, left, gather, make, dust, buy (units), done, made (an earlier step
--                               makes all of it: need is nil), each (one craft takes), word (its source, or nil),
--                               alt (Plan With Alts: units another character gets, not in buy; nil: none) }
--   Materials(line, plan, from) from = "queue" (this profession's part of it) or "route". nil: not known yet
--       { list, lanes, done, rest, removed, ready, count, total }
--       list    every material: { itemID, need, held (the page's number; the queue's counts what other professions keep),
--               left (still to get, what is off the list too), queue (true: the queue's), gather, make, dust, vendorUnits, ahUnits, missing, removed,
--               vendor, ah (copper; both nil: no price), done, word, place, parts, buyAt, buyWord (Pages.QueueMaterials'),
--               alt, altWord (Plan With Alts: units another character gets, in no lane, and whose; nil: none) }
--       lanes   { key ("gather", "vendor", "ah", "none"), title, label, units, copper (nil for gather and none), rows =
--               { { m (of list), units, copper } } }: only those with rows. A route's item bought at both places has its
--               units in both and its price once, in the Auction House's (withAH = true on its vendor row)
--       done    all held; rest: neither done nor in a lane (made on the way, disenchanted, taken off the list)
--               An item of list also has waiting (the queue's: units an alt's list has promised, part of left, in no lane) and
--               promised (the route's: the same, a note only; those units are in its lanes and its cost too)
--       waiting { m, units } an alt gathers, the queue's or the route's
--       removed { m, units } taken off the queue's list by the player (Shop.PutBack("queue") puts all back)
--       ready, count: how many of the materials are all held, and how many there are
--       total   { copper (nil: nothing has a price), ah, missing, tools (copper of tools in it, which have no row),
--               any (something is to buy), label }
--   Card(m, key, units, copper, withAH)  a material's texts for Cards.Part, Cards.Tile and a Lane's rows. key: a lane's, or
--               nil for the whole of it (a route's item bought at both places names both, with its units at each). held: what
--               the icon shows, full only when nothing is left to get. parts: the lines under it, a list, or nil, in
--               partsInk; said = true: its prices are in them, so price isn't said again. In a lane they are the words that
--               aren't about its units or price. word: its place or what to do for it, without the number that `amount` is;
--               line: the same with it, or nil; buyAt, buyWord: the one of parts that repeats `amount`, and it without
--   Chance(plan, line, st)      { points, bands, from, to (the step), lo, hi, today, grey, slow (the line about its slow
--                               end, or nil) } for Cards.Graph; nil: not known
--   At(view, line, st, s)       at skill s of that view: { p (points a craft), crafts (to the step's end; nil: not known),
--                               text (To Skill ...), each (About n Crafts per Point; gray; nil: a sure one) }
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local V = {}
ns.LookViews = V

local function Parts() return ns.RoutePage and ns.RoutePage.Parts or nil end
local function Money(copper) return ns.Calc.Money(copper) end

-- (RoutePage.lua's Known: the open profession's own recipes.)
local function Known(spell)
	local S, W = ns.state, ns.Where
	if S.line and not S.linked and W and W.KnownSet then
		local set = W.KnownSet()
		return type(set) == "table" and set[spell] and true or false
	end
	return false
end
V.Known = Known

function V.Recipe(spell, d)
	local out = ns.Ask and ns.Ask("GetRecipeOutputItemData", spell)
	local icon = type(out) == "table" and out.icon or nil
	if not icon and ns.state.line and ns.Route and ns.Route.Kept then
		-- (Not learned yet: the item its recipe makes, by the route's data.)
		local k = ns.Route.Kept(ns.state.line)
		local r = k and k.ctx.guide.recipes[spell]
		if r and r.makes then icon = select(2, ns.Doc.ItemName(r.makes, d)) end
	end
	if not icon and C_Spell and C_Spell.GetSpellTexture then
		local ok, tex = pcall(C_Spell.GetSpellTexture, spell)
		icon = ok and tex or nil
	end
	return ns.Doc.RecipeName(spell), icon
end

-- ---------------------------------------------------------------------------------------------
-- Steps
-- ---------------------------------------------------------------------------------------------

function V.Current(plan)
	for _, st in ipairs(type(plan) == "table" and plan.steps or {}) do
		if st.spell and st.to > (plan.skill or 0) then return st end
	end
end

function V.Picked(plan, line)
	local P = Parts()
	return P and P.PickedStep(plan, line) or V.Current(plan)
end

function V.Near(plan, st, by)
	local at
	for i, s in ipairs(plan.steps) do if s == st then at = i end end
	if not at then return nil end
	local i = at + by
	while plan.steps[i] and not plan.steps[i].spell do i = i + by end
	return plan.steps[i]
end

-- ---------------------------------------------------------------------------------------------
-- The next action
-- ---------------------------------------------------------------------------------------------

-- A doc that only keeps what a page's own functions would draw: the same words, fee, seller and buttons. items: every
-- piece in order, { its D function's name, n = how many arguments, the arguments }, for V.Replay.
local function Recorder(state)
	local rec = { rows = {}, items = {}, waits = {}, state = state or {}, y = 0, pad = 14, width = 420 }
	local function Keep(name, ...) rec.items[#rec.items + 1] = { name, n = select("#", ...), ... } end
	function rec.Row(_, o)
		rec.rows[#rec.rows + 1] = o
		Keep("Row", o)
	end
	function rec.Buttons(_, list, ...)
		if not rec.buttons and #list > 0 then rec.buttons, rec.at = list, #rec.rows end
		Keep("Buttons", list, ...)
	end
	function rec.Wait(_, id) rec.waits[#rec.waits + 1] = id end
	-- (A section that folds: its heading alone, what is in it isn't asked.)
	function rec.Fold(_, o)
		Keep("Fold", o)
		return false
	end
	for _, name in ipairs({ "Line", "Gap", "Heading", "Pickers", "Rule", "Bar" }) do
		rec[name] = function(_, ...) Keep(name, ...) end
	end
	return rec
end
V.Recorder = Recorder

-- Draws the from-th to the to-th of a recorder's items on a doc; instead(i, name, ...): true when it drew that one itself.
function V.Replay(d, items, from, to, instead)
	for i = from or 1, math.min(to or #items, #items) do
		local it = items[i]
		if not (instead and instead(i, it[1], unpack(it, 2, it.n + 1))) then d[it[1]](d, unpack(it, 2, it.n + 1)) end
	end
end

-- Whether any of `list` ({ function, its arguments after the doc }, ...) would draw something. Asked in order, up to the
-- first that does.
function V.Any(list)
	for _, e in ipairs(list) do
		local rec = Recorder()
		e[1](rec, unpack(e, 2, e.n or #e))
		for _, it in ipairs(rec.items) do if it[1] ~= "Gap" then return true end end
	end
	return false
end

local function Join(...)
	local out = {}
	for i = 1, select("#", ...) do
		local s = select(i, ...)
		if s and s ~= "" then out[#out + 1] = s end
	end
	return #out > 0 and table.concat(out, " · ") or nil
end

-- A row function run on a recorder of its own.
local function Run(fn, ...)
	local rec = Recorder()
	fn(rec, ...)
	return rec
end

-- The first row it drew and the first buttons, as an action; nil when it drew no row.
local function Action(kind, rec)
	local row = rec.rows[1]
	if not row then return nil end
	local a = { kind = kind, label = row.left, amount = row.right, amountInk = row.rightInk, where = row.sub, tip = row.tip, waits = rec.waits, rows = rec.rows }
	-- (A tool made first: its buttons are its recipe's learn row's, which is said too.)
	local by = kind == "tools" and rec.at and rec.at > 1 and rec.rows[rec.at] or nil
	if by then
		a.where = Join(row.sub, by.left, by.sub)
		if not a.amount then a.amount, a.amountInk = by.right, by.rightInk end
	end
	for _, b in ipairs(rec.buttons or {}) do
		if b.text == L["Go"] then a.go = a.go or b else a.button = a.button or b end
	end
	return a
end
local function Ask(kind, fn, ...) return Action(kind, Run(fn, ...)) end

local function Range(st) return L["Skill %s"]:format(("%d-%d"):format(st.from, st.to)) end

local function CraftsWord(n, sure)
	if sure then return ns.Plural(n, "%d Craft", "%d Crafts"):format(n) end
	return ns.Plural(n, "About %d Craft", "About %d Crafts"):format(n)
end

-- Craft Next, when the queue's next entry of this profession is the step's recipe or one of its parts.
local function CraftNext(st, line)
	local Q, Craft = ns.Queue, ns.Craft
	local e = Q and Q.NextHere and Craft and Q.NextHere() or nil
	if not e then return nil end
	local route = type(e.route) == "table" and e.route or nil
	local part = route and route.part == st.spell and (route.line or e.line) == line
	if e.spell ~= st.spell and not part then return nil end
	local name = ns.Doc.RecipeName(e.spell)
	local a = { kind = "craft", waits = {}, button = { text = L["Craft Next"], off = true } }
	if Craft.Count(e.spell) < 1 then
		-- (Still to learn, how; else short of materials.)
		local learn = ns.Pages and ns.Pages.LearnWord and ns.Pages.LearnWord(e.spell)
		a.label = learn or L["Materials Needed"]
		a.where = name
		if not learn then
			a.go = { text = L["Check Materials"], onClick = function() ns.Window.SetTab("materials") end }
		end
		return a
	end
	a.label = L["Craft Next: %s x %d"]:format(name, Craft.Will(e.spell, e.count, nil, e))
	a.where = Range(st)
	a.button.off = Craft.Making() ~= nil
	a.button.onClick = function()
		-- (Its count now, not the one drawn: one may have been made or trimmed since. As Pages.Queue.)
		if Q.Place(e) then Craft.Make(e.spell, e.count, nil, e) end
	end
	return a
end

function V.NextAction(plan, line, st)
	local P, S = Parts(), ns.state
	if not P or not line or S.linked or type(plan) ~= "table" or type(plan.steps) ~= "table" then return nil end
	local now = V.Current(plan)
	st = st or now
	if not st then
		-- (Every step done: a rank the route has after the last one.)
		for _, row in ipairs(plan.ranks or {}) do
			if (row.before or 1) > #plan.steps and (row.at or 0) <= (plan.skill or 0) then
				local a = Ask("rank", P.Rank, row, plan)
				if a then return a end
			end
		end
		local gap = plan.steps[1]
		if gap and gap.gap then return { kind = "none", label = L["No Recipe Gives Skill Here"], where = Range(gap), waits = {} } end
		return { kind = "none", label = L["No steps left."], waits = {} }
	end
	if st.gap or not st.spell then return { kind = "none", label = L["No Recipe Gives Skill Here"], where = Range(st), waits = {} } end
	-- (The page draws these same rows under its own heading: kept for it, with nothing in them too.)
	local a
	local asked = {}
	local function Rows(kind, part, ...)
		asked[part] = Run(P[part], ...)
		return Action(kind, asked[part])
	end
	if st.gate and st.gate.rank then
		a = Rows("rank", "Gate", st, plan)
		if a then return a, asked end
	end
	if st.learn and not Known(st.spell) then
		a = Rows("learn", "Learn", st)
		-- (Its pattern in the bank or the mailbox, neither open: the way there, which names it too.)
		if a and a.button and a.button.off then a = Rows("bank", "Bank", st) or a end
		if a then return a, asked end
	end
	-- (One tool at a time, so a tool never gets the next one's button.)
	for _, need in ipairs(st.tools or {}) do
		a = Ask("tools", P.Tools, { spell = st.spell, all = st.all, tools = { need } })
		if a then return a, asked end
	end
	a = Rows("bank", "Bank", st)
	if a then return a, asked end
	local name = ns.Doc.RecipeName(st.spell)
	if st ~= now then return { kind = "step", label = name, amount = CraftsWord(st.crafts or 0, st.sure), where = Range(st), waits = {} }, asked end
	a = CraftNext(st, line)
	if a then return a, asked end
	local R = ns.Route
	local crafts = st.crafts or 0
	if R.CraftsLeft and R.SkillOf then crafts = R.CraftsLeft(line, st, (R.SkillOf(line)) or plan.skill or 0) end
	local list = P.StepButtons(nil, plan, st, line, plan.stale and L["Updating the route..."] or nil)
	-- (0: endless by the chances, not none: no count said.)
	return { kind = "queue", label = name, amount = crafts > 0 and CraftsWord(crafts, st.sure) or nil, where = Range(st), button = list[1], more = list[2], waits = {} }, asked
end

-- What an answer of NextAction rests on inside one draw of the window: that draw (W.tabKeys: a new table in each, Window.lua's
-- PaintTabs; false: no draw of the window), the plan, what Route.Get changes in it in place, the step, what is owned.
local function Rests(plan, line, st)
	local W, R, Store = ns.Win, ns.Route, ns.Store
	return { W and W.tabKeys or false, plan, line or false, st or false, plan.skill or false, plan.stale or false,
		R and R.version or false, Store and Store.version or false }
end

-- The bar's, { rests, a, asked }: for the first page that asks after it, gone with the next bar.
local handed
function V.Said(plan, line, st)
	local was = handed
	handed = nil
	if was and was.rests[1] then
		local same = true
		for i, v in ipairs(Rests(plan, line, st)) do same = same and v == was.rests[i] end
		if same then return was.a, was.asked end
	end
	return V.NextAction(plan, line, st)
end

-- The Route tab: the step picked there, and the way to the ones beside it. Every other tab: the current step, and the
-- way to it.
function V.Bar(ctx)
	handed = nil
	local S, R, P = ns.state, ns.Route, Parts()
	local line = S.line
	if S.linked or not line or not (R and R.Get and P) then return nil end
	local plan = R.Get(line, true)
	if type(plan) ~= "table" then return nil end
	local now = V.Current(plan)
	local route = ns.Win and ns.Win.tab == "route"
	local st = route and V.Picked(plan, line) or now
	-- (Taken before it is asked: anything that moves meanwhile, and the page asks for itself.)
	local rests = route and Rests(plan, line, st) or nil
	local a, asked = V.NextAction(plan, line, st)
	if not a then return nil end
	if rests then handed = { rests = rests, a = a, asked = asked } end
	local out = { label = L["Next Action"], title = a.label, amount = a.amount, amountInk = a.amountInk, where = a.where, waits = a.waits, buttons = {} }
	local function Show(step, text, tab)
		-- (key: what a press does; the bar ignores a press that comes right after it changed. Cards.Bar)
		return { text = text, off = step == nil, key = "nav:" .. text, onClick = function()
			-- (Another tab: picked first, then the tab draws it.)
			ns.RoutePage.Pick(line, step.spell, not tab and ctx or nil, step.from)
			if tab then ns.Window.SetTab(tab) end
		end }
	end
	local main, second = a.button, a.go or a.more
	-- (A craft is started only where the page may start one, as on the Queue tab.)
	if a.kind == "craft" and not (ctx and ctx.make) then main = nil end
	if not main then main, second = second, nil end
	local away = st ~= nil and st ~= now
	if away then
		local view = ns.RoutePage.StepView(plan, st, line)
		out.label = L["Step %d of %d"]:format(view.index or 0, view.count or 0)
	end
	if not second and now and (away or not route) then
		local seen = ns.RoutePage.StepView(plan, now, line)
		second = Show(now, L["Show Step %d"]:format(seen.index or 1), not route and "route" or nil)
	end
	-- place: whose frame it is on the bar, so one button's frame never becomes another's.
	local function Put(spec, place)
		if spec then
			local b = {}
			for k, v in pairs(spec) do b[k] = v end
			b.main, b.place = place == "main" or nil, place
			b.key = b.key or (a.kind .. ":" .. tostring(b.text) .. ":" .. tostring(st and st.spell) .. ":" .. tostring(a.label))
			out.buttons[#out.buttons + 1] = b
		end
	end
	if route and st then Put(Show(V.Near(plan, st, -1), L["Previous"]), "previous") end
	Put(main, "main")
	Put(second, "second")
	if route and st then Put(Show(V.Near(plan, st, 1), L["Next"]), "next") end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- The road and the totals
-- ---------------------------------------------------------------------------------------------

-- What a step's cost is: all of it, or (Gather It Yourself) what is still bought; only a known part of it, an estimate.
local function CostLabel(view, gather)
	local ah, known = view.costAH, view.missing and view.cost ~= nil
	if gather then
		if known then return ah and L["Still to Buy (Known, Estimate)"] or L["Still to Buy (Known Prices)"] end
		return ah and L["Still to Buy (Estimate)"] or L["Still to Buy"]
	end
	if known then return ah and L["Known Purchase Estimate"] or L["Known Purchase Cost"] end
	return ah and L["Total Purchase Estimate"] or L["Total Purchase Cost"]
end

-- The same in short, beside the amount in a list; nil: all of it, no estimate. (The step list's own words.)
local function CostWord(view)
	if view.cost == nil then return nil end
	if view.costAH then return view.missing and L["Known Cost Estimate"] or L["Cost Estimate"] end
	return view.missing and L["Known Cost"] or nil
end

function V.Road(plan, line, d)
	local P = Parts()
	if not P or type(plan) ~= "table" then return nil end
	local steps = plan.steps or {}
	local out = { stops = {}, flags = {}, today = plan.skill, costAH = false, missing = false,
		current = V.Current(plan), picked = V.Picked(plan, line) }
	out.from, out.to = steps[1] and steps[1].from or plan.skill, steps[1] and steps[#steps].to or plan.skill
	local places = ns.RoutePage.StepPlaces(plan)
	for i, st in ipairs(steps) do
		local view = ns.RoutePage.StepView(plan, st, line, places)
		if view.gap then
			out.stops[i] = { step = st, gap = true, from = st.from, to = st.to, view = view }
		else
			local name, icon = V.Recipe(st.spell, d)
			out.stops[i] = { step = st, view = view, name = name, icon = icon, label = tostring(view.index or i), from = st.from, to = st.to,
				cost = view.cost, costLabel = CostLabel(view, plan.mode == "gather"), costWord = CostWord(view), costAH = view.costAH or false, missing = view.missing or false, picked = st == out.picked, now = view.now, done = view.done }
			if view.cost and view.cost > (out.highest or 0) then out.highest, out.highestAt = view.cost, i end
			out.costAH = out.costAH or view.costAH or false
			out.missing = out.missing or view.missing or false
		end
	end
	for _, row in ipairs(plan.ranks or {}) do
		local before = math.min(row.before or 1, #steps + 1)
		local a = Ask("rank", P.Rank, row, plan)
		if a then
			for _, id in ipairs(d and a.waits or {}) do d:Wait(id) end
			local at = row.at or (row.rank and row.rank.skill) or (steps[before] and steps[before].from) or out.to
			out.flags[#out.flags + 1] = { row = row, at = at, before = before, text = a.label, amount = a.amount, where = a.where,
					rows = a.rows }
		end
	end
	return out
end

-- The route's patterns: whether one of them has no price anywhere, and the words for what is paid in something other than
-- gold, then those without a price (nil: neither).
local function Patterns(plan, d)
	local RP, P = ns.RoutePage, Parts()
	if not (P and P.UnpricedPatterns) then return false, nil end
	local none, words = P.UnpricedPatterns(plan), {}
	if ns.Preview and ns.Preview.On() and RP.OtherTotals and RP.OtherWords then
		for i, e in ipairs(RP.OtherTotals(plan, d)) do words[i] = RP.OtherWords(e) end
	end
	if none[1] then words[#words + 1] = L["No Price: %s"]:format(RP.Names(none, d)) end
	return none[1] ~= nil, words[1] and table.concat(words, " · ") or nil
end

function V.Totals(plan, d)
	local t = type(plan) == "table" and plan.total
	if type(t) ~= "table" then return nil end
	local missing = (t.unpriced or 0) + (t.old or 0) > 0
	local to = t.toSkill or plan.target or 0
	-- (words: the whole; the whole, an estimate; a known part; that, an estimate.)
	local function Amount(copper, ah, short, words)
		copper, ah = copper or 0, ah == true
		local none = short and copper <= 0
		local i = (short and not none) and (ah and 4 or 3) or (ah and 2 or 1)
		return { copper = not none and copper or nil, ah = ah, missing = short, label = words[i]:format(to) }
	end
	local training, patterns = { L["Total Training Cost to %d"], L["Total Training Estimate to %d"] }, L["Patterns to %d"]
	local noPrice, said = Patterns(plan, d)
	local out = {
		toBuy = Amount(t.toBuy, t.toBuyAH, missing, { L["Still to Buy to %d"], L["Still to Buy to %d (Estimate)"],
			L["Still to Buy to %d (Known Prices)"], L["Still to Buy to %d (Known, Estimate)"] }),
		training = Amount(t.training, t.trainingAH, false, training),
		patterns = Amount(t.patterns, false, noPrice, { patterns, patterns, patterns, patterns }),
	}
	out.patterns.sub = said
	-- (Gather It Yourself: what is bought is the materials' part, as the page's own total.)
	local mats, ah = t.cost or 0, t.ah
	if plan.mode == "gather" then mats, ah = t.toBuy or 0, t.toBuyAH end
	local whole = mats + (t.training or 0) + (t.patterns or 0)
	out.purchase = Amount((missing and mats <= 0) and 0 or whole, ah or t.trainingAH, missing or noPrice, { L["Total Purchase Cost to %d"],
		L["Total Purchase Estimate to %d"], L["Known Purchase Cost to %d"], L["Known Purchase Estimate to %d"] })
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Materials
-- ---------------------------------------------------------------------------------------------

-- Where an item comes from, in the Queue tab's words. inBags: what the bags hold, for one that is all held. sold: its
-- listings are read and none is left (still the Auction House, as Pages.QueueMaterials says it).
local function Source(itemID, inBags, need, sold)
	local Calc, Pages = ns.Calc, ns.Pages
	if not (Pages and Pages.SourceWord and Calc.Unit) then return nil end
	local _, kind = Calc.Unit(itemID)
	if not kind and sold then kind = "ah" end
	return Pages.SourceWord(itemID, kind, nil, kind == "ah" and Calc.Stale(itemID) == true, inBags, need)
end

local function Held(itemID)
	local c = ns.Store and ns.Store.Count and ns.Store.Count(itemID)
	return type(c) == "table" and c or {}
end
local function InBags(itemID) return Held(itemID).bags or 0 end

-- Whether what a material misses is known not to be for sale: its listings are read (Check Prices). A route's row can miss
-- a price while some are listed (its price basis has none): there only an empty list says so.
local function NoneLeft(m)
	local Calc = ns.Calc
	local steps = m.missing > 0 and Calc.Steps and Calc.Steps(m.itemID) or nil
	if not steps then return false end
	return m.queue == true or (type(steps.list) == "table" and #steps.list == 0)
end

-- The source words a lane's own title says already (Pages.SourceWord's).
local PLAIN = { [L["Vendor"]] = true, [L["Gather"]] = true, [L["Auction House"]] = true, [L["No Price Yet"]] = true }

-- What a material's card says besides its place, units and price, in the order of the Queue tab's row (Pages.lua's
-- QueueParts): where yours are, what other professions keep, the price's age, what isn't for sale, what is off the list, an
-- alt's. key: the lane it is in, or nil for the whole of it. own: the card's own words, put after where yours are. Then
-- whether one of them is a warning.
local function Words(m, key, own)
	local have, Calc, Pages = Held(m.itemID), ns.Calc, ns.Pages
	local bags, bank, mail = have.bags or 0, have.bank or 0, have.mail or 0
	local out, warn = {}, false
	-- (In a lane, whose name is all it says of the place: a vendor's stock, or why nothing has it.)
	local place
	if key == "vendor" and Pages and Pages.SourceWord then
		place = Pages.SourceWord(m.itemID, "vendor")
	elseif key == "none" and m.vendorUnits + m.ahUnits == 0 and not NoneLeft(m) then
		place = m.word or Source(m.itemID)
	end
	if place and not PLAIN[place] then out[#out + 1] = place end
	if bags < m.need and bank > 0 then out[#out + 1] = L["In Bank %d"]:format(bank) end
	if bags < m.need and mail > 0 then out[#out + 1] = L["In Mail %d"]:format(mail) end
	if m.done then return out, false end
	if m.queue and m.left > 0 then
		local kept = math.min(have.mine or bags + bank + mail, m.need) - (m.need - m.left)
		if kept > 0 then out[#out + 1] = L["%d Kept for Other Professions"]:format(kept) end
	end
	for _, text in ipairs(own or {}) do out[#out + 1] = text end
	if (key == "ah" or (not key and m.ah)) and Calc.Stale and Pages and Pages.StaleText then
		local old, age = Calc.Stale(m.itemID)
		if old == true then out[#out + 1], warn = Pages.StaleText(age), true end
	end
	if (key == "vendor" or key == "ah" or not key) and m.missing > 0 and m.missing < m.vendorUnits + m.ahUnits + m.missing then
		out[#out + 1] = (NoneLeft(m) and L["%d Short, No More for Sale"] or L["%d with No Price Yet"]):format(m.missing)
		warn = true
	end
	-- (The queue's waiting, or the route's note: the same words.)
	local owed = (m.waiting or 0) + (m.promised or 0)
	if owed > 0 and Pages and Pages.WaitWord then out[#out + 1] = Pages.WaitWord(m.itemID, owed) end
	if m.removed > 0 then out[#out + 1] = L["%d Removed From the List"]:format(m.removed) end
	local alert = m.left > 0 and have.alts and Pages and Pages.AltAlert and Pages.AltAlert(have)
	if alert then out[#out + 1] = alert end
	return out, warn
end

function V.Parts(_plan, st)
	local all = type(st) == "table" and st.all
	if type(all) ~= "table" then return {} end
	local rows, seen, rest = {}, {}, {}
	local function Put(item, each, made)
		if seen[item] then return end
		seen[item] = true
		local need = all.need and all.need[item]
		if not need then
			if made then rows[#rows + 1] = { itemID = item, made = true, each = each, held = 0, left = 0, gather = 0, make = 0, dust = 0, buy = 0,
				done = false, word = L["Made on the Route"] } end
			return
		end
		local src = all.src and all.src[item] or {}
		local held = math.min(need, all.have and all.have[item] or 0)
		local gather, make, dust = all.gather and all.gather[item] or 0, all.make and all.make[item] or 0, src.dust or 0
		-- (Plan With Alts: what another character gets isn't bought. No field without one.)
		local by = all.alt and all.alt[item]
		local r = { itemID = item, need = need, held = held, left = need - held, gather = gather, make = make, dust = dust,
			buy = math.max(0, need - held - gather - make - dust - (by and by.n or 0)), done = held >= need, each = each, alt = by and by.n or nil }
		if r.done then
			local bags = InBags(item)
			r.word = bags >= need and Source(item, bags, need) or nil
		elseif gather > 0 then
			r.word = L["Gather"]
		elseif make > 0 then
			r.word = L["To Make"]
		elseif r.buy > 0 then
			-- (The number is large above it: the buy phrase without one. Bought at both places, by the plan's own count: Buy
			-- alone, also where the vendor's stock is limited; a cell has no room for two phrases, the Materials tab has both.
			-- Else what says more than the place stays (No Price Yet; Vendor Has 5, unless the plan buys all of it on the Auction
			-- House), and the place is the plan's: with no count for this item, Buy alone. A plan with no counts at all: today's place.)
			local counts = all.buyAHUnits
			local atAH = counts and counts[item]
			r.word = Source(item)
			if atAH and atAH > 0 and atAH < r.buy then
				r.word = ns.Pages.BuyWord(nil)
			elseif r.word == L["Vendor"] or r.word == L["Auction House"] then
				local kind
				if atAH then
					kind = atAH > 0 and "ah" or "vendor"
				elseif not counts then
					kind = r.word == L["Vendor"] and "vendor" or "ah"
				end
				r.word = ns.Pages.BuyWord(kind)
			elseif atAH and atAH > 0 and r.word and not PLAIN[r.word] and r.word == ns.Pages.SourceWord(item, "vendor") then
				-- (A vendor's stock, and none of it bought there.)
				r.word = ns.Pages.BuyWord("ah")
			end
		elseif by then
			r.word = ns.RoutePage.AltWord(by)
		else
			r.word = L["%d From Disenchanting"]:format(dust)
		end
		rows[#rows + 1] = r
	end
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do Put(m[1], m[2], m[3]) end
	for item in pairs(all.need or {}) do if not seen[item] then rest[#rest + 1] = item end end
	table.sort(rest)
	for _, item in ipairs(rest) do Put(item) end
	return rows
end

local LANES = { { "gather", L["Farm"], L["Total to Gather"] }, { "vendor", L["Vendor"], L["Total Vendor Price"] },
	{ "ah", L["Auction House"], L["Total AH Estimate"] }, { "none", L["No Price Yet"], nil } }

function V.Materials(line, plan, from)
	local out = { list = {}, lanes = {}, done = {}, rest = {}, removed = {}, waiting = {}, ready = 0, count = 0 }
	if from == "route" then
		if type(plan) ~= "table" or not ns.RoutePage then return nil end
		local rows, total, about = ns.RoutePage.RouteMaterials(plan)
		if not rows then return nil end
		local Promised = ns.Pages and ns.Pages.Promised
		for i, r in ipairs(rows) do
			local priced = r.buy > 0
			out.list[i] = { itemID = r.itemID, need = r.need, held = r.held, left = math.max(0, r.need - r.held), gather = r.gather, make = r.make,
				dust = r.dust, vendorUnits = r.vendorUnits, ahUnits = r.ahUnits, missing = r.missing, removed = 0, waiting = 0, done = r.done,
				promised = Promised and math.min(math.max(0, r.need - r.held - r.make - r.dust), Promised(r.itemID)) or 0,
				vendor = priced and r.ahUnits <= 0 and r.buy or nil, ah = priced and r.ahUnits > 0 and r.buy or nil,
				both = r.ahUnits > 0 and r.vendorUnits > 0 or nil,
				alt = r.alt, altWord = r.altBy and ns.RoutePage.AltWord(r.altBy) or nil }
			out.any = out.any or priced or r.missing > 0
		end
		out.any = out.any or about.tools > 0
		out.total = { copper = total, ah = about.ah, missing = about.missing, tools = about.tools }
	else
		local q = ns.Pages and ns.Pages.QueueMaterials and ns.Pages.QueueMaterials(line)
		if not q then return nil end
		for i, r in ipairs(q.rows) do
			-- (held counts what other professions' entries keep, as the Queue tab's number does; left is what is still to get.)
			out.list[i] = { itemID = r.itemID, need = r.need, held = math.min(r.held, r.need), left = r.gather + r.buy + r.removed + r.waiting, queue = true, gather = r.gather,
				make = 0, dust = 0, vendorUnits = r.vendorUnits, ahUnits = r.ahUnits, missing = r.missing, removed = r.removed, waiting = r.waiting,
				promised = 0, done = r.done,
				vendor = r.vendor, ah = r.ah, word = r.word, place = r.place, parts = r.parts, buyAt = r.buyAt, buyWord = r.buyWord }
		end
		out.any = q.costs.buying
		out.total = { copper = q.costs.cost, ah = q.costs.ah, missing = q.costs.missing, tools = 0 }
	end
	-- (Nothing of what is to buy has a price: No Price Yet, never 0.)
	local t = out.total
	t.any = out.any == true
	out.any = nil
	if t.missing and t.copper <= 0 then t.copper = nil end
	local known = t.missing and t.copper ~= nil
	t.label = t.ah and (known and L["Known Purchase Estimate"] or L["Total Purchase Estimate"])
		or (known and L["Known Purchase Cost"] or L["Total Purchase Cost"])

	local lane = {}
	for _, l in ipairs(LANES) do lane[l[1]] = { key = l[1], title = l[2], label = l[3], units = 0, rows = {} } end
	for _, m in ipairs(out.list) do
		out.count = out.count + 1
		local placed = false
		local function Put(key, units, copper, withAH)
			if units <= 0 then return end
			placed = true
			local to = lane[key]
			to.rows[#to.rows + 1] = { m = m, units = units, copper = copper, withAH = withAH }
			to.units = to.units + units
			if copper then to.copper = (to.copper or 0) + copper end
		end
		if m.done then
			out.ready = out.ready + 1
			out.done[#out.done + 1] = m
		else
			Put("gather", m.gather)
			Put("vendor", m.vendorUnits, m.vendor, m.both)
			Put("ah", m.ahUnits, m.ah)
			Put("none", m.missing)
			if not placed then out.rest[#out.rest + 1] = m end
		end
		if m.removed > 0 then out.removed[#out.removed + 1] = { m = m, units = m.removed } end
		if m.waiting + m.promised > 0 then out.waiting[#out.waiting + 1] = { m = m, units = m.waiting + m.promised } end
	end
	-- (All of its rows sold out: so is the lane. One of them not: each such row says it.)
	local none = lane.none.rows[1] ~= nil
	for _, r in ipairs(lane.none.rows) do none = none and NoneLeft(r.m) end
	if none then lane.none.title = L["Sold Out"] end
	for _, l in ipairs(LANES) do
		if lane[l[1]].rows[1] then out.lanes[#out.lanes + 1] = lane[l[1]] end
	end
	return out
end

local LANE_WORDS = { gather = L["Gather"], none = L["No Price Yet"] }

-- What is to buy of a route's material, said once: a phrase for each place, its number left out when it is `units`, the
-- large one beside it; and the same with every number (line). Before them what the place says besides its name.
local function BuyLines(m, units, sold)
	local Pages = ns.Pages
	local place = not m.both and Pages.PlaceWord(Source(m.itemID, nil, nil, sold)) or nil
	local all = table.concat(Pages.BuyWords(m.vendorUnits, m.ahUnits, m.missing, sold), " · ")
	local kind = m.vendorUnits > 0 and "vendor" or (m.ahUnits > 0 or sold) and "ah" or nil
	local count = kind == "vendor" and m.vendorUnits or m.ahUnits > 0 and m.ahUnits or m.missing
	local bare = not m.both and count == units and Pages.BuyWord(kind) or all
	return Join(place, bare), Join(place, all)
end

function V.Card(m, key, units, copper, withAH)
	units = units or m.left
	-- (held: what the icon fills by and has its check for. What other professions keep isn't there for these.)
	local o = { itemID = m.itemID, held = m.done and m.need or math.max(0, m.need - m.left), need = m.need, done = m.done,
		sub = L["On Hand %d of %d"]:format(m.held, m.need), subInk = m.done and "GOOD" or (m.queue and "WARN") or nil, tip = ns.Doc.ItemTip(m.itemID) }
	-- (The queue's own words, their prices in them; a finished one's too: where yours are.)
	local parts, warn = not key and m.parts or nil, false
	if m.done then
		o.amount, o.amountInk = tostring(m.need), "GOOD"
		local bags = InBags(m.itemID)
		o.word = m.word or (bags >= m.need and Source(m.itemID, bags, m.need)) or nil
		parts = parts or Words(m)
		if parts[1] then o.parts, o.partsInk = parts, "TEXT" end
		return o
	end
	o.amount = tostring(units)
	local sold, buy = NoneLeft(m), m.vendorUnits + m.ahUnits + m.missing
	-- (o.line: the word with its number, where no large one stands by it.)
	if key == "vendor" or key == "ah" then
		o.word, o.line = ns.Pages.BuyWord(key), ns.Pages.BuyWord(key, units)
	elseif key then
		o.word = key == "none" and sold and L["Sold Out"] or LANE_WORDS[key]
	elseif parts then
		-- (buyAt, buyWord: the one of its words that says the large number again, and what to say in its place.)
		o.word, o.buyAt, o.buyWord = m.place, m.buyAt, m.buyWord
	elseif m.gather > 0 and buy == 0 then
		o.word = L["Gather"]
	elseif buy > 0 then
		if m.gather > 0 or m.make > 0 or m.dust > 0 or m.alt then
			-- (More to get than what is bought: the phrases go with the others, below.)
			o.word = not m.both and ns.Pages.PlaceWord(Source(m.itemID, nil, nil, sold)) or nil
		else
			o.word, o.line = BuyLines(m, units, sold)
		end
	elseif m.make > 0 then
		o.word = L["To Make"]
	elseif m.dust > 0 then
		o.word = L["%d From Disenchanting"]:format(m.dust)
	else
		-- (All of it off the list, or an alt's to gather: the words under it say so. Planned with one: whose it is.)
		o.word = m.word or m.altWord
	end
	local ah = key == "ah" or (not key and m.ah ~= nil)
	if not key then copper = (m.vendor or m.ah) and (m.vendor or 0) + (m.ah or 0) or nil end
	if copper then
		if not key and m.missing > 0 then
			-- (Some of it has no price: what this is, a known part.)
			o.price, o.priceInk = (ah and L["Known Cost Estimate"] or L["Known Cost"]) .. ": " .. Money(copper), "WARN"
		else
			o.price = ah and L["Estimate: %s"]:format(Money(copper)) or Money(copper)
		end
	elseif key == "none" or (not key and m.missing > 0) or ((key == "vendor" or key == "ah") and not withAH) then
		o.price, o.priceInk = sold and L["Sold Out"] or L["No Price Yet"], "WARN"
	end
	-- (The tile's word says No Price Yet, or Sold Out, already.)
	if key == "none" then o.price = nil end
	if parts then
		o.said = true
	else
		-- (From more than one place: how many from each.)
		local own = {}
		if not key then
			if m.gather > 0 then own[#own + 1] = L["To Gather %d"]:format(m.gather) end
			if m.make > 0 then own[#own + 1] = L["To Make"] end
			if m.dust > 0 then own[#own + 1] = L["%d From Disenchanting"]:format(m.dust) end
			if m.altWord then own[#own + 1] = m.altWord end
			-- (Bought alone: the card's word says it.)
			if own[1] then
				for _, text in ipairs(ns.Pages.BuyWords(m.vendorUnits, m.ahUnits, m.missing, sold)) do own[#own + 1] = text end
			end
			if #own < 2 then own = {} end
		end
		parts, warn = Words(m, key, own)
	end
	if parts[1] then o.parts, o.partsInk = parts, (m.queue or warn) and "WARN" or nil end
	return o
end

-- How many crafts a list of queue entries (Queue.Of's) has in all.
function V.Crafts(list)
	local n = 0
	for _, it in ipairs(list or {}) do n = n + (it[1].count or 0) end
	return n
end

-- ---------------------------------------------------------------------------------------------
-- A step's own
-- ---------------------------------------------------------------------------------------------

-- What its prices rest on, as RoutePage.PriceState takes it: its bought materials, each once. (The step's ledger.)
function V.StepPrices(plan, st)
	local all, per, gather = st.all or {}, st.perCraft or {}, plan.mode == "gather"
	local items, seen = {}, {}
	for _, m in ipairs(per.mats or {}) do
		if not m[3] and not seen[m[1]] then
			seen[m[1]] = true
			items[#items + 1] = m[1]
		end
	end
	local ah = all.ah == true
	if gather and all.toBuy then ah = all.toBuyAH == true end
	return { exact = all.exact, ah = ah, unpriced = per.unpriced, old = per.old, items = items, showExact = not gather }
end

-- The material that takes most of its cost, by the plan's own sums: itemID, copper, whether that is an estimate, units. nil
-- in Gather It Yourself, or with none priced. A tie: the lower id.
function V.Largest(plan, st)
	local all = st.all or {}
	if plan.mode == "gather" or type(all.costOf) ~= "table" then return nil end
	local best, most = nil, 0
	for item, c in pairs(all.costOf) do
		if c > most or (c == most and best and item < best) then best, most = item, c end
	end
	if not best then return nil end
	return best, most, all.costAH ~= nil and all.costAH[best] == true, all.need and all.need[best]
end

-- ---------------------------------------------------------------------------------------------
-- The chance of a point
-- ---------------------------------------------------------------------------------------------

local MOST = 120     -- skill points across

function V.Chance(plan, line, st)
	if type(plan) ~= "table" or type(st) ~= "table" or not st.spell then return nil end
	local RP = ns.RoutePage
	local bands = ns.Pages and ns.Pages.SkillMarks and ns.Pages.SkillMarks(st.spell) or nil
	local lo, hi = st.from, st.to
	if bands and bands[1] then
		lo = math.min(lo, bands[1][2])
		local last = bands[#bands]
		hi = math.max(hi, last[2] + (last[1] == 4 and 5 or 0))
	end
	hi = math.max(st.to, math.min(hi, ns.Route and ns.Route.TOP or hi))
	if hi - lo > MOST then lo = math.max(lo, math.min(st.from, hi - MOST)) end
	if hi - lo > MOST then hi = math.max(st.to, lo + MOST) end
	-- (Past the step one point isn't known: the step's own alone.)
	local points, grey = RP.ChancePoints(line, st.spell, lo, hi)
	if not points then
		lo, hi = st.from, st.to
		points, grey = RP.ChancePoints(line, st.spell, lo, hi)
	end
	if not points or not points[1] then return nil end
	-- (The step's end is slow, it turns gray there: the ledger's own line.)
	local slow, last = nil, points[st.to - lo]
	if not st.sure and last and grey and grey <= st.to and last.p > 0 and last.p < 1 then
		local n = 1 / last.p
		local whole = math.floor(n + 0.5)
		local in_ = (n < 10 and math.abs(n - whole) > 0.05) and ("%.1f"):format(n) or tostring(whole)
		slow = L["Turns gray at %d. At %d, about 1 craft in %s gives a point."]:format(grey, last.s, in_)
	end
	return { points = points, bands = bands or {}, from = st.from, to = st.to, lo = lo, hi = hi, today = plan.skill, grey = grey, slow = slow }
end

function V.At(view, line, st, s)
	local e = view.points[s - view.lo + 1]
	local out = { p = e and e.p or nil }
	-- (The recipe page's words, Pages.Skill. A sure point says 100% already.)
	if out.p and out.p <= 0 then
		out.each = L["Gray: it gives no more points."]
	elseif out.p and 1 / out.p > 1.05 then
		out.each = L["About %.1f Crafts per Point"]:format(1 / out.p)
	end
	local R = ns.Route
	-- (Before the step: another step's crafts. From there nothing is said.)
	if s < st.from then return out end
	if s >= st.to then
		out.crafts = 0
	elseif s == view.today and R.CraftsLeft then
		-- (The player's own skill: the page's own count, the bags in it. 0 there is an endless one, not none.)
		local n = R.CraftsLeft(line, st, s)
		out.crafts = n and n > 0 and n or nil
	elseif R.CraftsFrom then
		out.crafts = R.CraftsFrom(line, st, s)
	end
	if out.crafts and out.crafts > 0 then
		out.text = ns.Plural(out.crafts, "To Skill %d: About %d Craft", "To Skill %d: About %d Crafts"):format(st.to, out.crafts)
	end
	return out
end
