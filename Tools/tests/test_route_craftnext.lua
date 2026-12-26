-- 06f, batch 20261220-144123-588860, track 2 (b): automatic, learned and unlearned makers through the queue, the
-- Queue tab's Craft Next and Craft.Make. DDS-04 ruling (reports/04.md, Track 2): a recipe is craftable only when
-- C_TradeSkillUI.GetRecipeInfo(spell) is a table with learned == true AND GetCraftableCount(spell) is a number of
-- at least 1 (the game's own Create button asks learned: Blizzard_ProfessionsCrafting.lua:713); anything else is 0.
-- Craft.Count applies it; Craft.Make refuses at the press (a kept item's enchant: learned only). Unknown
-- craftability never starts a craft. Engineering: Arclight Spanner (item 6219, maker 7430).
-- luacheck: globals C_TradeSkillUI GetTime DaylightRecipesDB NS
-- luacheck: read globals T ADDON_ROOT SAY CreateFrame UIParent Fire
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local ENG, MAKER = 202, 7430

-- The Engineering world (its automatic recipes known, as tooltrain's), the real Craft.lua over a game whose
-- GetCraftableCount answers w.can[spell] (nil: no answer) and whose CraftRecipe is recorded.
-- o: skill, max, professions, price (every material's).
local function World(o)
	o = o or {}
	local w = RW.World{ line = ENG, skill = o.skill or 1, max = o.max or 300, side = "A", level = 60, gatherData = true,
		professions = o.professions or { { ENG, 1, 300 } } }
	for spell in pairs(w.ns.AutomaticRecipes or {}) do
		if w.ns.Recipes[spell] and w.ns.Recipes[spell][1] == ENG then w.Know(spell) end
	end
	w.PriceAll(o.price or 100)
	w.Route.Forget("t")
	w.can, w.asked = {}, {}
	C_TradeSkillUI.GetCraftableCount = function(spell) return w.can[spell] end
	C_TradeSkillUI.CraftRecipe = function(spell, count) w.asked[#w.asked + 1] = { spell = spell, count = count } end
	GetTime = GetTime or function() return 0 end
	w.ns.Changed = function() end
	assert(loadfile(ADDON_ROOT .. "/Craft.lua"))("DaylightRecipes", w.ns)
	w.Craft = w.ns.Craft
	return w
end
local function Pages(w)
	local ns = w.ns
	if not ns.Pages then
		PG.Doc(ns)
		ns.API = setmetatable({}, { __index = function() return function() end end })
		PG.Load(ns, "Shop.lua")
		ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
		ns.Calc.Stale = function() return false end
		PG.Load(ns, "Pages.lua")
		ns.Pages.Prices = function() end
	end
	return ns.Pages
end
-- The Queue tab's Craft Next button: drawn, and its press as the player's (only when it isn't off).
local function CraftNext(w)
	local d = PG.NewDoc()
	Pages(w).Queue(d, { make = true, redraw = function() end })
	for _, e in ipairs(d.items) do
		if e.kind == "button" and e.text:sub(1, #"Craft Next") == "Craft Next" then return e end
	end
end
-- `spell`'s entry brought to the front of the open profession's queue (the entries before it taken out).
local function Front(w, spell)
	local q = w.Queue.List()
	local at
	for i, e in ipairs(q) do if e.spell == spell then at = at or i end end
	if not at then return nil end
	local ahead = {}
	for i = 1, at - 1 do ahead[#ahead + 1] = q[i] end
	for _, e in ipairs(ahead) do w.Queue.Remove(e) end
	local here = w.Queue.NextHere()
	return here and here.spell == spell and here or nil
end
local function AnyRecipe(w, learned)
	local ids = {}
	for id, data in pairs(w.ns.Recipes) do
		if data[1] == ENG and (w.known[id] == true) == learned then ids[#ids + 1] = id end
	end
	table.sort(ids)
	return ids[1]
end

T.case("Craft.Count: learned and a number of at least 1, else 0", function()
	local w = World()
	local known, unknown = AnyRecipe(w, true), AnyRecipe(w, false)
	T.ok(known and unknown, "a learned and an unlearned Engineering recipe")
	w.can[known], w.can[unknown] = 3, 6
	T.eq(w.Craft.Count(known), 3, "learned, 3: 3")
	T.eq(w.Craft.Count(unknown), 0, "not learned, the game says 6: 0")
	w.can[known] = nil
	T.eq(w.Craft.Count(known), 0, "learned, no answer: 0")
	w.can[known] = 0
	T.eq(w.Craft.Count(known), 0, "learned, 0: 0")
	local info = C_TradeSkillUI.GetRecipeInfo
	C_TradeSkillUI.GetRecipeInfo = function() return nil end
	w.can[known] = 3
	T.eq(w.Craft.Count(known), 0, "no recipe info: 0")
	C_TradeSkillUI.GetRecipeInfo = function() error("refused") end
	T.eq(w.Craft.Count(known), 0, "recipe info errors: 0")
	C_TradeSkillUI.GetRecipeInfo = info
	C_TradeSkillUI.GetCraftableCount = function() error("refused") end
	T.eq(w.Craft.Count(known), 0, "count errors: 0")
end)

T.case("Craft.Make refuses at the press: not learned, or no answer", function()
	local w = World()
	local known, unknown = AnyRecipe(w, true), AnyRecipe(w, false)
	w.can[unknown] = 6
	T.eq(w.Craft.Make(unknown, 2), false, "not learned (the game says 6): refused")
	T.eq(#w.asked, 0, "nothing asked of the game")
	w.can[known] = nil
	T.eq(w.Craft.Make(known, 2), false, "learned, no count answer: refused")
	T.eq(#w.asked, 0, "nothing asked of the game")
	-- Control.
	w.can[known] = 3
	T.ok(w.Craft.Make(known, 2), "learned, 3 makeable: made")
	T.eq(#w.asked, 1, "one call to the game")
	T.eq(w.asked[1] and w.asked[1].spell, known, "for that recipe")
	w.Craft.Cancel()
end)

T.case("unlearned step, maker taught with it and queued: Craft Next never makes it", function()
	local w = World()
	w.Route.Solve(ENG)
	w.Route.Queue(ENG, 300)
	T.ok(not w.known[MAKER], "the maker isn't learned")
	local here = Front(w, MAKER)
	T.ok(here ~= nil, "the maker queued (taught at its step) and first")
	if not here then return end
	for _, case in ipairs({ { nil, "no answer" }, { 0, "0" }, { 6, "6 (unproven what the game says)" } }) do
		w.can[MAKER] = case[1]
		local b = CraftNext(w)
		T.ok(b ~= nil, "Craft Next drawn")
		T.ok(b and b.off == true, "Craft Next off: count " .. case[2])
		if b then b.onClick() end
		T.eq(#w.asked, 0, "pressed anyway (count " .. case[2] .. "): nothing made")
		T.eq(w.Craft.Make(MAKER, here.count, nil, here), false, "Craft.Make refuses (count " .. case[2] .. ")")
		T.eq(#w.asked, 0, "nothing asked of the game")
	end
end)

-- (Gather It Yourself, Rough Boomstick learned, Copper Tube not, 53-75: 11 tubes the route's visit teaches, first.)
local BOLTS, TUBE, GUN = 3922, 3924, 3925
local function TubesFirst()
	local w = World{ skill = 53, max = 75, price = 5000, professions = { { ENG, 53, 75 }, { 186, 100, 150 } } }
	w.Know(BOLTS)
	w.Know(GUN)
	w.held[2840], w.held[4359] = 52, 20
	w.settings.routeGather = true
	w.char.route = { [ENG] = { committed = { g = { steps = { { 53, 75, GUN } }, skill = 53 } } } }
	w.Route.Forget("t")
	w.Route.Solve(ENG)
	w.Route.QueueStep(ENG)
	return w, w.Queue.NextHere()
end
T.case("learned step, its part's maker still to learn and first: never cast; learned, Craft Next goes on with it", function()
	local w, here = TubesFirst()
	T.eq(here and here.spell .. " x" .. here.count, TUBE .. " x11", "the tubes first")
	if not here then return end
	T.ok(not w.known[TUBE], "(not learned)")
	w.can[TUBE], w.can[GUN] = 5, 0
	local b = CraftNext(w)
	T.ok(b and b.off == true, "Craft Next off")
	if b then b.onClick() end
	T.eq(w.Craft.Make(TUBE, here.count, nil, here), false, "Craft.Make refuses")
	T.eq(#w.asked, 0, "nothing asked of the game")
	T.eq(here.count, 11, "its count as it was")
	w.Know(TUBE)
	b = CraftNext(w)
	T.ok(b and not b.off, "learned: Craft Next on")
	if b and not b.off then b.onClick() end
	T.eq(w.asked[1] and w.asked[1].spell .. " x" .. w.asked[1].count, TUBE .. " x5", "the tubes the bags make")
	w.Craft.Cancel()
end)

-- WHY CRAFT NEXT IS OFF (DDS-01 ruling, 2026-12-21): its first entry is still to learn, so it says how, in the Route
-- tab's words, in its three places; once learned, short of materials or nothing, as before.
local SHORT = "Short of materials for the next one: see below."
-- The Queue tab drawn: the line under its buttons (nil: none), the first row that starts with `left`,
-- Craft Next.
local function Tab(w, left)
	local d = PG.NewDoc()
	Pages(w).Queue(d, { make = true, redraw = function() end })
	local said, button
	for _, e in ipairs(d.items) do
		if e.kind == "heading" then break end
		if e.kind == "line" and e.ink == "WARN" then said = e.text end
		if e.kind == "button" and e.text:sub(1, #"Craft Next") == "Craft Next" then button = e end
	end
	return said, d:Find(left, true), button
end
-- The rolled-up window's craft bar, painted: the real WindowList.lua over the mock's widgets.
local function Bar(w)
	local ns = w.ns
	Pages(w)
	ns.state.mode = "win"
	if not ns.WinList then
		DaylightRecipesDB = { win = { v = 2, rolled = true } }
		ns.Pad, ns.Doc.Text = nil, NS.Doc.Text
		ns.API = { Button = NS.API.Button, Accent = NS.API.Accent, Input = function(parent) return CreateFrame("EditBox", nil, parent) end }
		ns.EnchantRow = { New = function(parent) return CreateFrame("Frame", nil, parent) end }
		PG.Load(ns, "WindowState.lua")
		PG.Load(ns, "WindowList.lua")
		ns.WinList.BuildCraftBar(UIParent)
	end
	ns.WinList.PaintCraftBar()
	local bar = ns.Win.craftBar
	return bar.what.text:GetText(), bar
end
-- The queue's strip under a docked profession window, its list open: the plugin's own Shop.lua (NS), reading this
-- world, after `event`.
local host
local function Strip(w, event)
	Pages(w)
	host = host or CreateFrame("Frame", nil, UIParent)
	host:SetSize(700, 500)
	w.ns.state.mode = "dui"
	NS.Queue, NS.Craft, NS.Pages, NS.state = w.ns.Queue, w.Craft, w.ns.Pages, w.ns.state
	NS.Doc.RecipeName = w.ns.Doc.RecipeName
	NS.Pane = { HostWindow = function() return host end }
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	DaylightRecipesDB.shop = { craftqueue = true }
	Fire(event)
	T.run(0.5)
	local s = _G.DaylightRecipesQueueStrip
	return s and s.note:IsShown() and s.note:GetText() or nil, s
end

T.case("the Queue tab: a first entry still to learn says Learn at Trainer; learned, the reason is gone", function()
	local w, here = TubesFirst()
	T.eq(here and here.spell, TUBE, "Copper Tube first")
	local name = w.ns.SpellName(TUBE)
	w.can[TUBE], w.can[GUN] = 0, 0
	local said, row, b = Tab(w, name .. " x 11")
	T.eq(said, name .. " · Learn at Trainer", "the reason, naming the recipe")
	T.eq(row and row.sub, "Learn at Trainer", "and on its row")
	T.ok(b and b.off == true, "Craft Next off")
	local _, gun = Tab(w, w.ns.SpellName(GUN) .. " x ")
	T.eq(gun and gun.sub, "Can Make 0", "a learned recipe's row as before")
	w.Know(TUBE)
	said, row = Tab(w, name .. " x 11")
	T.eq(said, SHORT, "learned, the bags make none: short of materials")
	T.eq(row and row.sub, "Can Make 0", "its row too")
	w.can[TUBE] = 5
	said, row, b = Tab(w, name .. " x 11")
	T.eq(said, nil, "learned, the bags make 5: no reason")
	T.eq(row and row.sub, "Can Make 5", "its row")
	T.ok(b and not b.off, "Craft Next on")
end)

T.case("the rolled-up bar: Learn at Trainer, nothing cast; learned, the reason is gone", function()
	local w = TubesFirst()
	local name = w.ns.SpellName(TUBE)
	w.can[TUBE] = 5     -- (Whatever the game counts for it.)
	local text, bar = Bar(w)
	T.eq(text:sub(1, #("Queue: " .. name .. " x 11")), "Queue: " .. name .. " x 11", "names the recipe")
	T.eq(text:match("\n(.*)$"), "Learn at Trainer", "the reason")
	T.ok(bar.make.off == true, "Craft Next off")
	bar.make.scripts.OnClick(bar.make)
	T.eq(#w.asked, 0, "pressed anyway: nothing made")
	w.Know(TUBE)
	w.can[TUBE] = 0
	T.eq(Bar(w):match("\n(.*)$"), "Short of Materials", "learned, the bags make none: short of materials")
	w.can[TUBE] = 5
	text = Bar(w)
	T.eq(text:match("\n(.*)$"), nil, "learned, the bags make 5: no reason")
	T.ok(not bar.make.off, "Craft Next on")
end)

T.case("the queue's strip: Learn at Trainer, nothing cast; NEW_RECIPE_LEARNED takes the reason away", function()
	local w = TubesFirst()
	local name = w.ns.SpellName(TUBE)
	w.can[TUBE] = 5
	local note, s = Strip(w, "TRADE_SKILL_SHOW")
	T.ok(s ~= nil and s:IsShown(), "the strip is up")
	if not s then return end
	T.eq(note, "Learn at Trainer", "the reason")
	T.ok(s.main.off == true, "Craft Next off")
	local row
	for _, r in ipairs(s.doc.rows) do if r.left == name .. " x 11" then row = r end end
	T.eq(row and row.sub, "Learn at Trainer", "and on its row")
	s.main.scripts.OnClick(s.main)
	T.eq(#w.asked, 0, "pressed anyway: nothing made")
	w.Know(TUBE)
	note = Strip(w, "NEW_RECIPE_LEARNED")
	T.eq(note, nil, "learned: the event redraws it, no reason")
	T.ok(not s.main.off, "Craft Next on")
	s:Hide()
end)

T.case("a recipe not learned at a trainer: the Route tab's word for it; no way in the data: as before", function()
	local w = TubesFirst()
	local name, r = w.ns.SpellName(TUBE), w.RD.Build(ENG).recipes[TUBE]
	T.eq(r.src, "trainer", "(Copper Tube: a trainer's)")
	for _, case in ipairs({ { "vendor", "Buy Pattern" }, { "reputation", "Buy Pattern" }, { "pattern", "Learn Pattern" },
		{ "quest", "Quest" }, { "auto" }, { false } }) do
		r.src = case[1] or nil
		T.eq((Tab(w, "")), case[2] and name .. " · " .. case[2] or SHORT, "source " .. tostring(case[1]))
	end
	-- Its pattern in the bags: learned from it, not bought.
	r.src, r.pattern = "vendor", 9100001
	w.held[9100001] = 1
	T.eq((Tab(w, "")), name .. " · Learn Pattern", "the pattern held")
	-- No answer from the game: nothing said about learning.
	local info = C_TradeSkillUI.GetRecipeInfo
	C_TradeSkillUI.GetRecipeInfo = function() return nil end
	T.eq((Tab(w, "")), SHORT, "no recipe info: as before")
	C_TradeSkillUI.GetRecipeInfo = info
end)

T.case("learned maker queued before a learned step: Craft Next makes it", function()
	local w = World()
	local plan = w.Route.Solve(ENG)
	local step
	for _, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do if need.kind == "make" and need.spell == MAKER then step = step or st end end
	end
	T.ok(step ~= nil, "a step needs the Spanner made")
	if not step then return end
	w.Know(step.spell)
	w.Know(MAKER)
	w.Route.Forget("t")
	w.Route.Solve(ENG)
	w.Route.Queue(ENG, 300)
	local here = Front(w, MAKER)
	T.ok(here ~= nil, "the learned maker queued and first")
	if not here then return end
	w.can[MAKER] = 2
	local b = CraftNext(w)
	T.ok(b and not b.off, "Craft Next on")
	if b and not b.off then b.onClick() end
	T.eq(#w.asked, 1, "made")
	T.eq(w.asked[1] and w.asked[1].spell, MAKER, "the maker")
	w.Craft.Cancel()
end)

T.case("an automatic recipe queued: learned, so Craft Next makes it when the bags do", function()
	local w = World()
	local auto
	for spell in pairs(w.ns.AutomaticRecipes or {}) do
		if w.ns.Recipes[spell] and w.ns.Recipes[spell][1] == ENG and (not auto or spell < auto) then auto = spell end
	end
	T.ok(auto ~= nil, "an automatic Engineering recipe")
	if not auto then return end
	w.Queue.Add(auto, 2)
	local here = Front(w, auto)
	T.ok(here ~= nil, "queued and first")
	w.can[auto] = nil
	local b = CraftNext(w)
	T.ok(b and b.off == true, "no count answer: off")
	if b then b.onClick() end
	T.eq(#w.asked, 0, "nothing made")
	w.can[auto] = 5
	b = CraftNext(w)
	T.ok(b and not b.off, "5 makeable: on")
	if b and not b.off then b.onClick() end
	T.eq(#w.asked, 1, "made")
	w.Craft.Cancel()
end)

return T.done()
