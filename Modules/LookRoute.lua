-- Glowey's Recipes: Card Look's Route tab, Standard (Modules/Look.lua has the contract). The Leveling Path on the left, a
-- card a step and a card a rank stop where it comes, with the route's switches and totals under it; on the right the step
-- picked there, else the current one: its figures, its next action, its materials, its chances and everything else the
-- page knows of it. The rows are RoutePage's own (RoutePage.Parts), the figures the read-only views'.
--   LookRoute.Draw(left, right, ctx, bold)
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local LookRoute = {}
ns.LookRoute = LookRoute

local LEFT = 380            -- the path; the step has the rest
local GRAPH = 40            -- how high the columns of its chances get

function LookRoute.Columns() return LEFT end

local function Range(st) return ("%d-%d"):format(st.from, st.to) end

-- ---------------------------------------------------------------------------------------------
-- The path
-- ---------------------------------------------------------------------------------------------

local BADGES = { trainer = L["Learn at Trainer"], pattern = L["Pattern"], quest = L["Quest"] }

-- A rank to train on the way: its card, then what its quest asks to bring.
local function StopCard(d, flag)
	ns.Cards.Card(d, { title = flag.text, titleInk = "WARN", right = flag.amount, sub = flag.where, indent = 12 })
	for i = 2, #flag.rows do d:Row(flag.rows[i]) end
end

local function StepCard(d, stop, _plan, line, ctx)
	local st, v = stop.step, stop.view
	local words = {}
	if stop.now then words[1] = L["Now"] end
	words[#words + 1] = L["Skill %s"]:format(Range(st))
	local n = v.crafts
	words[#words + 1] = v.sure and ns.Plural(n, "%d Craft", "%d Crafts"):format(n) or ns.Plural(n, "About %d Craft", "About %d Crafts"):format(n)
	if BADGES[v.badge] then words[#words + 1] = BADGES[v.badge] end
	-- (What the amount is, then what stands in the way of the step.)
	local notes, warn = {}, false
	if stop.cost and stop.cost > 0 and stop.costWord then notes[1] = stop.costWord end
	if st.gapfill then notes[#notes + 1], warn = L["Not Available Now"], true end
	if st.needs and st.needs.text then notes[#notes + 1], warn = st.needs.text, true end
	local right, ink
	if stop.cost and stop.cost > 0 then
		right = ns.Calc.Money(stop.cost)
	elseif stop.cost == nil and stop.missing then
		right, ink = L["No Price Yet"], "WARN"
	end
	ns.Cards.Card(d, { icon = stop.icon, title = stop.label .. ". " .. stop.name, titleInk = stop.done and "OFF" or "VALUE",
		right = right, rightInk = ink, sub = table.concat(words, " · "), subInk = stop.now and "ACCENT" or "TEXT",
		note = notes[1] and table.concat(notes, " · ") or nil, noteInk = (warn or stop.missing) and "WARN" or "LABEL",
		picked = stop.picked, dim = stop.done, tip = ns.Doc.SpellTip(st.spell),
		onClick = function() ns.RoutePage.Pick(line, st.spell, ctx, st.from) end })
end

local function Path(d, plan, line, ctx, road)
	local at = road.current and ns.RoutePage.StepView(plan, road.current, line)
	ns.Cards.Title(d, { label = at and L["Step %d of %d"]:format(at.index or 0, at.count or 0) or nil, title = L["Leveling Path"],
		right = ("%d-%d"):format(road.from or 0, road.to or 0) })
	local function Stops(before)
		for _, flag in ipairs(road.flags) do if flag.before == before then StopCard(d, flag) end end
	end
	for i, stop in ipairs(road.stops) do
		Stops(i)
		if stop.gap then
			ns.Cards.Card(d, { title = L["No Recipe Gives Skill Here"], titleInk = "WARN", sub = L["Skill %s"]:format(Range(stop)) })
		else
			StepCard(d, stop, plan, line, ctx)
		end
	end
	-- (A rank after the last step belongs to no step.)
	Stops(#road.stops + 1)
end

local function Left(d, plan, wait, ctx, line, road)
	local P, V = ns.RoutePage.Parts, ns.LookViews
	P.FishingAsk(d, line)
	P.CantGatherAsk(d, line)
	if not V.Current(plan) then
		local gap = plan.steps[1]
		if not (gap and gap.gap) then d:Line(L["No steps left."], "body", "OFF") end
		P.Fallback(d, plan, ctx, line)
	end
	Path(d, plan, line, ctx, road)
	if ns.AltLines and ns.AltLines.Assist then ns.AltLines.Assist(d, plan, line) end
	if V.Current(plan) then P.Bags(d, plan, ctx, line) end
	-- (Switch's slot is held on screen after its press: the page's own order. RoutePage's DrawRoute.)
	d:Room("switch")
	ns.RoutePage.Switches(d, line)
	P.Totals(d, plan, ctx, line, {}, wait)
	P.All(d, line)
end

-- ---------------------------------------------------------------------------------------------
-- The step
-- ---------------------------------------------------------------------------------------------

-- What asks for something first is first: the row that is the next action stands right under its heading.
local ORDER = { rank = { "Gate", "Bank", "Learn" }, learn = { "Learn", "Bank", "Gate" } }
local USUAL = { "Bank", "Learn", "Gate" }

-- What another recorder holds, after what `rows` has.
local function Add(rows, rec)
	for _, it in ipairs(rec.items) do rows.items[#rows.items + 1] = it end
	for _, id in ipairs(rec.waits) do rows.waits[#rows.waits + 1] = id end
end

local function NextAction(d, plan, st, line, wait, ctx)
	local P, V = ns.RoutePage.Parts, ns.LookViews
	-- (A step the skill has passed asks for nothing any more.)
	if st.to <= (plan.skill or 0) then return end
	local a, asked = V.Said(plan, line, st)
	if not a then return end
	for _, id in ipairs(a.waits or {}) do d:Wait(id) end
	local now = st == V.Current(plan)
	-- (The parts the action was found with are in `asked`, in this same draw: not run again.)
	local rows = V.Recorder()
	for _, part in ipairs(ORDER[a.kind] or USUAL) do
		if (part ~= "Learn" or (st.learn and not V.Known(st.spell))) and (part ~= "Gate" or st.gate) then
			local rec = asked and asked[part]
			if rec then Add(rows, rec) else P[part](rows, st, part == "Gate" and plan or nil) end
		end
	end
	-- (A later step that asks for nothing yet: nothing to say.)
	if not now and a.kind == "step" and not rows.items[1] then return end
	d:Heading(L["Next Action"])
	if a.kind == "craft" or a.kind == "tools" then
		-- (Its buttons are on the bar, or on the tool's own rows below; Craft Next's here too, as on the Queue tab.)
		local button = a.kind == "craft" and ctx.make and a.button or nil
		local buttons = {}
		if button then buttons[1] = { text = button.text, off = button.off, onClick = button.onClick, key = a.label } end
		if a.kind == "craft" and a.go then buttons[#buttons + 1] = { text = a.go.text, onClick = a.go.onClick, key = a.go.text } end
		ns.Cards.Card(d, { title = a.label, right = a.amount, rightInk = a.amountInk, sub = a.where, picked = true, buttons = buttons })
	end
	V.Replay(d, rows.items)
	-- (Drawn for the doc, so a name still on its way draws the page again.)
	for _, id in ipairs(rows.waits) do d:Wait(id) end
	if now then d:Buttons(P.StepButtons(d, plan, st, line, wait)) end
end

-- A doc that draws like `d`, with a bar of what is held under each material's row, found by the item the row names. None
-- under a row without an item (a vendor's limited stock) or without a need (made on the route).
local function WithBars(d, parts)
	local of = {}
	for _, m in ipairs(parts) do of[m.itemID] = m end
	return setmetatable({ Row = function(_, o, itemID)
		d:Row(o)
		local m = itemID and of[itemID]
		if m and m.need then d:Bar(m.need > 0 and m.held / m.need or 1) end
	end }, { __index = function(_, key)
		local v = d[key]
		if type(v) ~= "function" then return v end
		return function(_, ...) return v(d, ...) end
		-- (What a row function keeps on its doc, RoutePage's FreshDraw, belongs on the doc itself.)
	end, __newindex = function(_, key, value) d[key] = value end })
end

local function Materials(d, plan, st)
	local P, V = ns.RoutePage.Parts, ns.LookViews
	local gather = plan.mode == "gather"
	d:Gap(6)
	ns.Cards.Strip(d, { title = L["Materials Needed"], px = 12, ink = "LABEL", link = { text = L["Full List"], key = "link:list", onClick = function()
		ns.Look.Memory().from = "route"
		ns.Window.SetTab("materials")
	end } })
	P.Materials(WithBars(d, V.Parts(plan, st)), st, plan.fishing, plan.fishKnown, gather)
	P.Money(d, st, gather)
	local item, copper, ah, units = V.Largest(plan, st)
	if item then
		local name, icon = ns.Doc.ItemName(item, d)
		d:Row({ icon = icon, left = ah and L["Largest Cost (Estimate)"] or L["Largest Cost"], leftInk = "LABEL", right = ns.Calc.Money(copper),
			sub = units and ("%s x%d"):format(name, units) or name, subInk = "TEXT", tip = ns.Doc.ItemTip(item) })
	end
	-- (Check Prices is on the path's totals, which read every step's.)
	local prices = V.StepPrices(plan, st)
	prices.said = { check = true }
	ns.RoutePage.PriceState(d, prices)
end

local function Names(spells)
	local out = {}
	for _, spell in ipairs(spells or {}) do out[#out + 1] = ns.Doc.RecipeName(spell) end
	return table.concat(out, ", ")
end

-- What Cards.Graph and Cards.Blocks take for a step's chances (LookViews.Chance), in both styles; its id starts the marker
-- anew at another step.
local function ChanceSpec(chance, st, line, view)
	return { view = chance, id = line .. ":" .. st.spell .. ":" .. st.from, label = L["Chance of Skill Up"],
		reach = L["Step %d: %d to %d"]:format(view.index or 0, st.from, st.to), at = function(s)
			local a = ns.LookViews.At(chance, line, st, s)
			return a.text, a.each
		end }
end

local function Chances(d, chance, st, line, view)
	if not chance then return end
	d:Heading(L["Chance by Skill Point"])
	local spec = ChanceSpec(chance, st, line, view)
	-- (The heading right above says what it is.)
	spec.label, spec.high = nil, GRAPH
	ns.Cards.Graph(d, spec)
	if chance.slow then d:Line(chance.slow, "small", "TEXT") end
end

-- Everything else the page knows of the step, folded; open by itself while a tool of it is still to make, buy or take.
local function More(d, plan, st, line, ctx, view)
	local P, V = ns.RoutePage.Parts, ns.LookViews
	local tools = V.Any({ { P.Tools, st } })
	local list = { { P.Tools, st }, { P.Get, st }, { P.LimitedRows, plan, st }, { P.Cause, st }, { P.PatternFallback, st, ctx, line },
		{ P.Fish, st, ctx, line }, { P.Side, st, ctx, line }, { P.Supplement, st, ctx, line, plan.skill }, { P.Dust, st, line } }
	if st.learn or (st.gate and st.gate.rank) then list[#list + 1] = { P.Trip, plan, st, line } end
	local own = st.gapfill or view.station or (view.training or 0) > 0 or (st.needs and st.needs.text)
	if not (own or tools or V.Any(list)) then return end
	if not d:Fold({ key = "look-more:" .. st.spell .. ":" .. st.from, title = L["More About This Step"], open = tools, redraw = ctx.redraw }) then return end
	if st.gapfill then d:Row({ left = L["Not Available Now"], leftInk = "WARN" }) end
	if st.needs and st.needs.text then d:Row({ left = st.needs.text, leftInk = "WARN" }) end
	if view.station then d:Row({ left = L["Needs %s"]:format(view.station), leftInk = "LABEL" }) end
	if (view.training or 0) > 0 then d:Row({ left = L["Total Training Cost"], leftInk = "LABEL", right = ns.Calc.Money(view.training) }) end
	for _, e in ipairs(list) do e[1](d, unpack(e, 2)) end
end

-- Every step done, none picked: a rank the route still has, else nothing.
local function NoStep(d, plan, line)
	local a = ns.LookViews.Said(plan, line)
	if a and a.kind == "rank" then
		d:Heading(L["Next Action"])
		for _, row in ipairs(a.rows or {}) do d:Row(row) end
	else
		d:Line(L["Pick a step."], "body", "OFF")
	end
end

-- (The recipe's own page: what it sells for, Gather or Buy Instead, every source.)
local function See(d, st, ctx)
	local see = ns.LookViews.Known(st.spell) and ctx.pick or ctx.pickMissing
	if see then d:Buttons({ { text = L["View Recipe"], onClick = function() see(st.spell) end } }) end
end

-- For the road (LookRoad.lua), which has the same rows under its poster.
LookRoute.Parts = { BADGES = BADGES, Range = Range, Names = Names, ChanceSpec = ChanceSpec, NextAction = NextAction, Materials = Materials, More = More, NoStep = NoStep, See = See }

local function Right(d, plan, wait, ctx, line, road)
	local V = ns.LookViews
	local st = V.Picked(plan, line)
	if not st then return NoStep(d, plan, line) end
	local view = ns.RoutePage.StepView(plan, st, line)
	local name, icon = V.Recipe(st.spell, d)
	local place = L["Step %d of %d"]:format(view.index or 0, view.count or 0)
	local cost, label, missing
	for _, stop in ipairs(road.stops) do
		if stop.step == st then cost, label, missing = stop.cost, stop.costLabel, stop.missing end
	end
	local facts = { { L["Crafts"], view.sure and tostring(view.crafts) or L["About %d"]:format(view.crafts) },
		{ L["Skill Gained"], "+" .. view.gain } }
	if cost then
		facts[3] = { label, ns.Calc.Money(cost), missing and "WARN" or nil }
	elseif missing then
		facts[3] = { label, L["No Price Yet"], "WARN" }
	end
	-- (One text of 18 a page: the chance over the graph, the step's name where there is none.)
	local chance = V.Chance(plan, line, st)
	ns.Cards.Poster(d, { icon = icon, size = 40, large = not chance, under = true, label = view.now and (place .. " · " .. L["Now"]) or place, title = name,
		sub = L["Skill %s"]:format(Range(st)) .. (st.ups and " · " .. L["%d for Skill-Ups"]:format(st.ups) or ""), facts = facts,
		tip = ns.Doc.SpellTip(st.spell) })
	NextAction(d, plan, st, line, wait, ctx)
	if st.keep then
		ns.Cards.Card(d, { title = L["Keep %d for Later"]:format(st.keep.count), titleInk = "WARN", sub = Names(st.keep.spells) })
	end
	if st.makeMore then
		ns.Cards.Card(d, { title = L["Make %d More"]:format(st.makeMore.crafts), titleInk = "WARN", sub = Names(st.makeMore.spells) })
	end
	Materials(d, plan, st)
	Chances(d, chance, st, line, view)
	More(d, plan, st, line, ctx, view)
	See(d, st, ctx)
end

function LookRoute.Draw(left, right, ctx)
	local RP, line = ns.RoutePage, ns.state.line
	if ns.Pages and ns.Pages.NoData and ns.Pages.NoData(left) then return end
	local plan, wait = RP.Parts.PlanOr(left, line)
	if not plan then return end
	if RP.Parts.FreshDraw(left, line, plan) then
		left:Unpin()
		left.state.asked = nil
	end
	local road = ns.LookViews.Road(plan, line, left)
	Left(left, plan, wait, ctx, line, road)
	if right then Right(right, plan, wait, ctx, line, road) end
end
