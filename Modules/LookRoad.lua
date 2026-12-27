-- Glowey's Recipes: Card Look's Route tab, Bold (Modules/Look.lua has the contract). The whole route as one road across the
-- page: a stop a step with its cost as a column, the ranks and Current as flags. Under it the step picked there, else the
-- current one: a poster with its parts beside its chances, as a graph with a marker or as blocks (Chance View in the options).
-- Then the same rows as Standard has, in its order (LookRoute.Parts), the route's switches and its totals.
--   LookRoad.Draw(d, nil, ctx, true)
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local LookRoad = {}
ns.LookRoad = LookRoad

local APART = 12            -- between the page's two halves

function LookRoad.Columns() return ns.Look.WIDE end

local function Money(copper) return ns.Calc.Money(copper) end

-- ---------------------------------------------------------------------------------------------
-- The road
-- ---------------------------------------------------------------------------------------------

local function StepKey(st) return st and (st.spell .. ":" .. st.from) or "" end
local function FlagKey(flag, line) return line .. ":" .. tostring(flag.at) .. ":" .. tostring(flag.text) end

-- A rank's card: where to train it, what it costs, then what its quest asks to bring.
local function FlagCard(d, flag)
	ns.Cards.Card(d, { title = flag.text, titleInk = "WARN", right = flag.amount, sub = flag.where, note = L["Skill %d"]:format(flag.at) })
	for i = 2, #flag.rows do d:Row(flag.rows[i]) end
end

local function Road(d, plan, line, ctx, road)
	local at = road.current and ns.RoutePage.StepView(plan, road.current, line)
	local heads = { { "Title", { label = at and L["Step %d of %d"]:format(at.index or 0, at.count or 0) or nil, title = L["Leveling Path"],
		right = ("%d-%d"):format(road.from or 0, road.to or 0) } } }
	local totals = ns.LookViews.Totals(plan, d)
	if totals then
		local t = totals.purchase
		heads[2] = { "Title", { label = t.label, title = t.copper and Money(t.copper) or L["No Price Yet"], ink = not t.copper and "WARN" or nil } }
	end
	ns.Cards.Row(d, heads, nil, APART)
	-- (Only ranks left: no road for their flags to stand on.)
	if not road.stops[1] then
		for _, flag in ipairs(road.flags) do FlagCard(d, flag) end
		return
	end
	-- (A pressed flag's card shows until it is pressed again or another step is picked.)
	local shown, step = d.state.lookFlag, StepKey(road.picked)
	if shown and shown.step ~= step then shown = nil end
	ns.Cards.Road(d, { road = road, onPick = function(stop)
		d.state.lookFlag = nil
		ns.RoutePage.Pick(line, stop.step.spell, ctx, stop.step.from)
	end, onFlag = function(flag)
		local key = FlagKey(flag, line)
		d.state.lookFlag = not (shown and shown.key == key) and { key = key, step = step } or nil
		ctx.redraw()
	end })
	for _, flag in ipairs(road.flags) do
		if shown and shown.key == FlagKey(flag, line) then FlagCard(d, flag) end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The step
-- ---------------------------------------------------------------------------------------------

local function PosterSpec(d, plan, st, view, road)
	local V, R = ns.LookViews, ns.LookRoute.Parts
	local name, icon = V.Recipe(st.spell, d)
	local label = L["Step %d of %d"]:format(view.index or 0, view.count or 0)
	if view.now then label = label .. " · " .. L["Now"] end
	local sub = L["Skill %s"]:format(R.Range(st))
	if st.ups then sub = sub .. " · " .. L["%d for Skill-Ups"]:format(st.ups) end
	if R.BADGES[view.badge] then sub = sub .. " · " .. R.BADGES[view.badge] end
	local facts = { { L["Crafts"], view.sure and tostring(view.crafts) or L["About %d"]:format(view.crafts) },
		{ L["Skill Gained"], "+" .. view.gain } }
	for _, stop in ipairs(road.stops) do
		if stop.step == st then
			if stop.cost then
				facts[3] = { stop.costLabel, Money(stop.cost), stop.missing and "WARN" or nil }
			elseif stop.missing then
				facts[3] = { stop.costLabel, L["No Price Yet"], "WARN" }
			end
		end
	end
	local notes = {}
	if st.gapfill then notes[#notes + 1] = L["Not Available Now"] end
	if st.needs and st.needs.text then notes[#notes + 1] = st.needs.text end
	if st.keep then notes[#notes + 1] = L["Keep %d for Later"]:format(st.keep.count) .. ": " .. R.Names(st.keep.spells) end
	if st.makeMore then notes[#notes + 1] = L["Make %d More"]:format(st.makeMore.crafts) .. ": " .. R.Names(st.makeMore.spells) end
	-- (The page's one large text is the chance beside it: large = false.)
	return { icon = icon, size = 48, large = false, under = true, label = label, title = name, sub = sub, facts = facts, parts = V.Parts(plan, st),
		note = notes[1] and table.concat(notes, "\n") or nil, tip = ns.Doc.SpellTip(st.spell) }
end

-- No chance known for its points: what is known of the recipe's colors, in words.
local function KnownWords(d, st)
	d:Heading(L["Chance by Skill Point"])
	local words, out = { L["Orange %d"], L["Yellow %d"], L["Green %d"], L["Gray %d"] }, {}
	for i, band in ipairs(ns.Pages and ns.Pages.SkillMarks and ns.Pages.SkillMarks(st.spell) or {}) do
		out[i] = ns.Doc.Hex(ns.Doc.DiffColor(band[1])) .. words[band[1]]:format(band[2]) .. "|r"
	end
	if out[1] then
		d:Line(table.concat(out, "  "), "body", "TEXT")
	else
		d:Line(L["Its skill-up range isn't known."], "body", "OFF")
	end
end

local function Step(d, plan, line, ctx, wait, road)
	local V, R = ns.LookViews, ns.LookRoute.Parts
	local st = road.picked
	if not st then return R.NoStep(d, plan, line) end
	local view = ns.RoutePage.StepView(plan, st, line)
	local poster, chance = PosterSpec(d, plan, st, view, road), V.Chance(plan, line, st)
	if chance then
		local piece = ns.Get("cardChance") == "blocks" and "Blocks" or "Graph"
		ns.Cards.Row(d, { { "Poster", poster }, { piece, R.ChanceSpec(chance, st, line, view) } }, { 1, 1 }, APART)
		if chance.slow then d:Line(chance.slow, "small", "TEXT") end
	else
		ns.Cards.Poster(d, poster)
		KnownWords(d, st)
	end
	R.NextAction(d, plan, st, line, wait, ctx)
	R.Materials(d, plan, st)
	R.More(d, plan, st, line, ctx, view)
	R.See(d, st, ctx)
end

-- ---------------------------------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------------------------------

function LookRoad.Draw(d, _, ctx)
	local RP, V, line = ns.RoutePage, ns.LookViews, ns.state.line
	local P = RP.Parts
	if ns.Pages and ns.Pages.NoData and ns.Pages.NoData(d) then return end
	local plan, wait = P.PlanOr(d, line)
	if not plan then return end
	if P.FreshDraw(d, line, plan) then
		d:Unpin()
		d.state.asked = nil
	end
	P.FishingAsk(d, line)
	P.CantGatherAsk(d, line)
	local current = V.Current(plan)
	if not current then
		local gap = plan.steps[1]
		if not (gap and gap.gap) then d:Line(L["No steps left."], "body", "OFF") end
		P.Fallback(d, plan, ctx, line)
	end
	local road = V.Road(plan, line, d)
	Road(d, plan, line, ctx, road)
	Step(d, plan, line, ctx, wait, road)
	if ns.AltLines and ns.AltLines.Assist then ns.AltLines.Assist(d, plan, line) end
	if current then P.Bags(d, plan, ctx, line) end
	-- (Switch's slot is held on screen after its press: the page's own order. RoutePage's DrawRoute.)
	d:Room("switch")
	RP.Switches(d, line)
	P.Totals(d, plan, ctx, line, {}, wait)
	P.All(d, line)
end
