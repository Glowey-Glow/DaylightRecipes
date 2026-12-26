-- Card Look (Preview): how long its pages take to draw beside today's, by Development/Benchmarks/card-look.md.
-- One route of 40 steps and 60 materials (10 steps a trainer teaches, 10 by a pattern, a rank to train at the current one;
-- half the materials owned, some of them in the bank, 5 without a price) and a queue of its 40 recipes. Drawn:
--   today      the Route page and its detail column, as in the expanded window with New Layout on; the Queue page
--   the look   Route, Queue and Materials (the queue's and the whole route's), Standard and Bold, each after its bar, as the window does
-- Both on real docs (Doc.lua), in one world. The look's Materials has no page of its own today: it stands beside the Queue page.
-- A figure is the middle of 5 trials of 20 draws, today's and the look's trials in turn, after 3 draws to warm up. Memory is
-- what a draw makes, the collector stopped. Spread: the slowest trial less the fastest, of the middle one; over 10% all is
-- taken again, up to 3 times, and the calmest kept.
-- THE FIGURES ARE RECORDS (SAY): the plan's limit, today's plus 20%, is printed as met or not met and fails nothing. A case
-- fails only on what no clock explains: a page over 5 times today's, or 40 steps over 10 times 10 steps (4 times the steps;
-- time by their square would be 16), each measured again before it counts; on D5's counts of the look's draws; and on D6. A page
-- or state that fails is noted and the ones after it still run: the case fails at its end, every figure printed.
-- NOT MEASURED: the Profit tab, today's or the look's. Nothing here says how long it takes.
-- WHAT THIS CAN'T SHOW: the widgets are mocks.lua's. A texture, an edge, a text laid out or measured costs next to nothing
-- here and is most of the work in the game, and the look sets more of them (D5 counts them). So a limit met here isn't met in
-- the game. Where.Nearest, the route and Daylight UI's skin are stand-ins too, and the window around the pages isn't drawn.
--   D1 every page draws all of it; its first draw    D2 the Route tab in each state    D3 Queue and Materials
--   D4 from 10 steps to 40                           D5 what one draw calls; the road's steps in one pass, the next action
--   D6 when the page may take the bar's answer          asked once, no icon set again
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LINE = 197
local TRIALS, DRAWS, WARM, CALM = 5, 20, 3, 0.10
local PLAN_LIMIT, TIMES_TODAY, TIMES_STEPS = 1.2, 5, 10

-- (Each file is read once and run anew for each world, as mocks_page.lua's Load runs it.)
do
	local chunks = {}
	function PG.Load(ns, file)
		chunks[file] = chunks[file] or assert(loadfile(ADDON_ROOT .. "/" .. file))
		chunks[file]("DaylightRecipes", ns)
	end
end

-- ---- what mocks.lua hasn't -------------------------------------------------------------------------------------
local function Nothing() end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
function IsShiftKeyDown() return false end
function IsModifiedClick() return false end
function IsMouseButtonDown() return false end
InputUtil = { GetCursorPosition = function() return 0, 0 end }
GameTooltip = setmetatable({ IsOwned = function() return false end }, { __index = function() return Nothing end })
-- (Every item's icon and quality are known: today's rows have their icons too, and no page waits for one.)
C_Item.GetItemIconByID = function() return 134400 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemQualityColor = function() return 1, 1, 1 end

-- COUNT: nil, or while D5's world is made and drawn, method -> its calls. The timed worlds' widgets have no counter on them.
local COUNT
local COUNTED = { SetTexture = true, SetText = true, GetStringHeight = true }
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	local function OneLine(self) return self:GetStringWidth() end
	MT.__index = function(t, k)
		if k == "GetUnboundedStringWidth" then
			rawset(t, k, OneLine)
			return OneLine
		end
		local fn = base(t, k)
		if not (COUNT and fn and COUNTED[k]) then return fn end
		local function Counting(...)
			COUNT[k] = (COUNT[k] or 0) + 1
			return fn(...)
		end
		rawset(t, k, Counting)
		return Counting
	end
end

-- ---- the workload ------------------------------------------------------------------------------------------------
local FIRST_ITEM, FIRST_SPELL, MOST = 50000, 1000, 60
local PER, CRAFTS, NOW = 2, 7, 3           -- a material's units a craft, crafts a step, the current step
local START, SPAN = 100, 5                 -- the first step's skill, the skill a step gives
local PATTERN = 90000                      -- (and the step's number)
local NO_PRICE = { [7] = true, [19] = true, [31] = true, [43] = true, [55] = true }

-- The n-th material: its price and where from; nil without one.
local function PriceOf(n)
	if NO_PRICE[n] then return nil end
	if n % 3 == 0 then return 10 + n, "vendor" end
	return 20 + n, "ah"
end
-- What is held of it: one in four all of it, one in four a part, some of that in the bank.
local function HeldOf(n)
	if n % 4 == 0 then return 1000, 0 end
	if n % 4 == 2 then return 3, 2 end
	return 0, 0
end

-- The sellers and trainers, over two maps; the player is on the first.
local NPCS, HERE = {}, { mapID = 1456, x = 50, y = 50 }
for i = 1, 12 do
	NPCS[3000 + i] = { "Npc " .. i, { zone = i % 3 == 0 and "Orgrimmar" or "Thunder Bluff", mapID = i % 3 == 0 and 1454 or 1456,
		x = (i * 37) % 100, y = (i * 53) % 100 } }
end
local BANKERS = { 3010, 3011, 3012 }
local function Npc(id)
	local e = NPCS[id]
	if e then return e[1], e[2] end
end
local function Nearest(list)
	local best, rank, dist
	for _, id in ipairs(list) do
		local name, place = Npc(id)
		if name then
			local r = place.mapID == HERE.mapID and 1 or 2
			local dx, dy = place.x - HERE.x, place.y - HERE.y
			local far = math.sqrt(dx * dx + dy * dy)
			if not best or r < rank or (r == rank and far < dist) then best, rank, dist = id, r, far end
		end
	end
	if not best then return nil end
	local name, place = Npc(best)
	return name, place, best
end

local function Sellers(i) return { 3001 + i % 9, 3001 + (i + 3) % 9, 3001 + (i + 6) % 9 } end
local function Spell(i) return FIRST_SPELL + i end
local function From(i) return START + SPAN * (i - 1) end

-- A route of `steps` steps in RoutePlan.lua's shape. Answers it and what goes with it: mats and recipes (by spell), learned.
local function Workload(steps)
	local rank = { name = "Expert", kind = "trainer", fee = 10000, skill = 110, cap = 150, level = 20, npcs = Sellers(0) }
	local plan = { line = LINE, skill = From(NOW) + 2, cap = 150, target = START + SPAN * steps, mode = "buy", solvedAt = 1, visits = {},
		steps = {}, ranks = { { rank = rank, before = NOW, at = 110 } } }
	local total = { cost = 0, toBuy = 0, training = rank.fee, patterns = 0, unpriced = 0, old = 0, exact = false, ah = true, toBuyAH = true,
		toSkill = plan.target, unpricedItems = {}, oldItems = {} }
	plan.total = total
	local mats, recipes, learned, left, named = {}, {}, {}, {}, {}
	for i = 1, steps do
		local spell, from = Spell(i), From(i)
		local per = { mats = {}, cost = 0, exact = false, unpriced = {}, old = {}, ah = false }
		local all = { cost = 0, toBuy = 0, exact = false, ah = false, toBuyAH = false, need = {}, have = {}, gather = {}, src = {}, costOf = {},
			costAH = {}, buyOf = {}, buyAH = {}, buyAHUnits = {} }
		for k = 2 * i - 2, 2 * i - 1 do
			local n = k % MOST + 1
			local item, need = FIRST_ITEM + n, PER * CRAFTS
			local price, how = PriceOf(n)
			if left[n] == nil then
				local bags, bank = HeldOf(n)
				left[n] = bags + bank
			end
			-- (What a passed step held is for the steps after it.)
			local held = math.min(need, left[n])
			if i >= NOW then left[n] = left[n] - held end
			local rest = need - held
			per.mats[#per.mats + 1] = { item, PER }
			all.need[item], all.have[item] = need, held
			all.src[item] = { bags = held, [how or "none"] = rest }
			if price then
				per.cost, all.cost = per.cost + PER * price, all.cost + need * price
				all.toBuy, all.costOf[item] = all.toBuy + rest * price, need * price
				if rest > 0 then all.buyOf[item] = rest * price end
				if how == "ah" then
					per.ah, all.ah, all.costAH[item] = true, true, true
					if rest > 0 then all.toBuyAH, all.buyAH[item], all.buyAHUnits[item] = true, true, rest end
				end
			else
				per.unpriced[#per.unpriced + 1] = item
				if i >= NOW and not named[item] then
					named[item] = true
					total.unpricedItems[#total.unpricedItems + 1] = item
				end
			end
		end
		local st = { spell = spell, from = from, to = from + SPAN, crafts = CRAFTS, ups = CRAFTS, perCraft = per, all = all, perPoint = all.cost / SPAN }
		if i % 4 == 0 then
			st.learn = { how = "trainer", fee = 500 + i, npcs = Sellers(i) }
			total.training = total.training + st.learn.fee
		elseif i % 4 == 2 then
			st.learn = { how = "vendor", item = PATTERN + i, fee = 300 + i, npcs = Sellers(i) }
			total.patterns = total.patterns + st.learn.fee
		else
			learned[spell] = true
		end
		if i == NOW then st.gate = { rank = rank } end
		if i >= NOW then total.cost, total.toBuy = total.cost + all.cost, total.toBuy + all.toBuy end
		plan.steps[i], mats[spell] = st, per.mats
		recipes[spell] = { yellow = from + 1, grey = from + 15, ups = 1 }
	end
	total.unpriced = #total.unpricedItems
	return plan, mats, recipes, learned
end

-- ---- a world: the plan, its prices and holdings, and the addon's pages over them -----------------------------------
-- (test_look_standard.lua's, a test file can't load another; its settings its own, so two can be drawn in turn.)
local function World(steps)
	ALL, EVENTS = {}, {}
	local ns = {}
	local plan, mats, recipes, learned = Workload(steps)
	local w = { ns = ns, plan = plan, steps = steps, materials = math.min(MOST, 2 * steps), memory = {}, held = {},
		settings = { useAH = true, newLayout = true, cardLook = false, cardStyle = "standard", window = "recipes", routeGather = false } }
	GAME.settings, GAME.bags, GAME.vendorPrice, GAME.reagents, GAME.on = w.settings, {}, {}, nil, {}
	Bootstrap(ns)
	ns.API.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	ns.API.Menu = Nothing
	ns.Pad.Into, ns.Pad.Skip = Nothing, Nothing
	ns.SecureOver = { Arm = Nothing, Hide = Nothing, HideIn = Nothing, Place = Nothing }
	LoadGloweyLib(ns)
	for _, file in ipairs({ "Locales/Locales.lua", "Calc.lua", "Prices.lua", "Shop.lua" }) do PG.Load(ns, file) end
	AfterLoad(ns)
	ns.state = { mode = "win", line = LINE, skill = plan.skill, max = 300, linked = false }
	ns.Get = function(key) return w.settings[key] end
	ns.Set = function(key, value)
		w.settings[key] = value
		return true
	end
	ns.Changed = Nothing
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	ns.Tips = { LineName = function() return "Tailoring" end }
	ns.Recipes = {}
	for spell in pairs(mats) do ns.Recipes[spell] = { LINE } end
	ns.Win, ns.CostItems, ns.FocusNames = {}, {}, {}
	local picture = { icon = 134400 }
	ns.Ask = function(what) if what == "GetRecipeOutputItemData" then return picture end end
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, Mode = function() return w.mode end,
		Showing = function(tab) return ns.Win.tab == tab end }

	local Calc, prices = ns.Calc, {}
	for n = 1, MOST do
		local item, price, how = FIRST_ITEM + n, PriceOf(n)
		if how == "vendor" then GAME.vendorPrice[item] = price elseif how then prices[item] = { p = price, t = GAME.clock, q = 5000 } end
		local bags, bank = HeldOf(n)
		w.held[item] = { bags = bags, bank = bank }
	end
	GAME.db.prices["Realm-A"] = { items = prices }
	Calc.Materials = function(spell) return mats[spell] or {} end
	Calc.Output, Calc.VendorStock = Nothing, Nothing
	Calc.PriceInfo = function(item)
		local e = prices[item]
		return e and { price = e.p, basis = e.p, age = 3600, grade = "fresh" } or nil
	end
	Calc.Thresholds = function(spell)
		local r = recipes[spell]
		return r and { r.yellow - 10, r.yellow, (r.yellow + r.grey) / 2, r.grey } or nil
	end
	ns.Where = { Npc = Npc, Nearest = Nearest, Go = Nothing, KnownSet = function() return learned end, Required = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end,
		-- (One not learned: who teaches or sells it, for today's detail column.)
		MissingOne = function(spell)
			local name, place = Nearest(Sellers(spell - FIRST_SPELL))
			return { spell = spell, name = "Spell " .. spell, required = plan.skill, reachable = true,
				groups = { { title = "Sold By", kind = "vendor", lines = { { name = name, place = place } }, more = 0 } } }
		end }
	ns.Banks, ns.Npcs = BANKERS, NPCS
	ns.Faction = Nothing

	local char = { prof = {}, known = {}, removed = {}, queue = {} }
	for i = 1, steps do char.queue[i] = { spell = Spell(i), count = CRAFTS, line = LINE } end
	ns.Store.Char = function() return char end
	ns.Store.Count = function(id)
		local h = w.held[id]
		local bags, bank = h and h.bags or 0, h and h.bank or 0
		return { bags = bags, bank = bank, mail = 0, mine = bags + bank, alts = {}, altTotal = 0 }
	end
	ns.Store.BankOpen, ns.Store.Fetch = function() return false end, Nothing
	ns.Prices.Mogul, ns.Prices.Checking, ns.Prices.LastScan = function() return false end, Nothing, Nothing
	ns.Prices.CanCheck, ns.Prices.Check = function() return false end, Nothing
	ns.Prices.ScanState, ns.Prices.Scan = function() return "ready", "Scan Auction House Prices" end, Nothing
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function(_, n) return n end, Make = Nothing }

	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "RouteGuide.lua")
	local R = PG.Route(ns, { [LINE] = plan })
	local kept = { plan = plan, ctx = { guide = { recipes = recipes } } }
	R.Kept = function(line) return line == LINE and kept or nil end
	R.CraftsFrom = function(_, st, s)
		if s >= st.to then return 0 end
		return ns.RouteGuide.Crafts(recipes[st.spell], math.max(s, st.from), st.to)
	end
	for _, file in ipairs({ "Queue.lua", "WindowPreview.lua", "Pages.lua", "RoutePage.lua", "Modules/Cards.lua", "Modules/LookViews.lua",
		"Modules/LookRoute.lua", "Modules/LookRoad.lua", "Modules/LookMaterials.lua", "Modules/LookBook.lua" }) do PG.Load(ns, file) end
	ns.Look = { WIDE = 760, LEFT = 400, RIGHT = 360, Memory = function() return w.memory end }
	ns.WinList = { DetailPage = Nothing }
	Calc.Forget()
	return w
end

-- ---- the pages -----------------------------------------------------------------------------------------------------
-- tab; today: today's page; bold; from: whose materials (Look.Memory().from); last(w): a text of the last step or material,
-- which is on show when all of it was drawn.
local function LastSpell(w) return "Spell " .. Spell(w.steps) end
local function LastItem(w) return "Item " .. (FIRST_ITEM + w.materials) end
local TODAY_ROUTE = { name = "Route today", tab = "route", today = true, last = LastSpell }
local TODAY_QUEUE = { name = "Queue today", tab = "queue", today = true, last = LastSpell }
-- (The road says a step by its number; its name is in the stop's tooltip.)
local ROUTE = { { name = "Route Standard", tab = "route", last = LastSpell },
	{ name = "Route Bold", tab = "route", bold = true, alone = true, last = function(w) return tostring(w.steps) end } }
local LISTS = { { name = "Queue Standard", tab = "queue", last = LastSpell }, { name = "Queue Bold", tab = "queue", bold = true, last = LastSpell },
	{ name = "Materials Standard, queue", tab = "materials", from = "queue", last = LastItem },
	{ name = "Materials Bold, queue", tab = "materials", from = "queue", bold = true, last = LastItem },
	{ name = "Materials Standard, route", tab = "materials", from = "route", last = LastItem },
	{ name = "Materials Bold, route", tab = "materials", from = "route", bold = true, last = LastItem } }

-- A page of `w` on two docs of its own: s.Draw() draws all of it, as Window.lua and Modules/Look.lua's DrawPage do.
local function Subject(w, o)
	local ns, settings, ctx = w.ns, w.settings, { make = true, pick = Nothing, pickMissing = Nothing, redraw = Nothing }
	local s = { name = o.name, w = w, last = o.last(w), alone = o.alone, lookRoute = o.tab == "route" and not o.today }
	s.frame = CreateFrame("Frame", nil, UIParent)
	local bar = CreateFrame("Frame", nil, s.frame)
	local left, right = ns.Doc.New(s.frame, { redraw = Nothing }), ns.Doc.New(s.frame, { redraw = Nothing })
	left.fixed, right.fixed = 400, 360
	-- (Every fold of both docs open, or as they come.)
	function s.Folds(open)
		for _, d in ipairs({ left, right }) do d.state.fold = open and setmetatable({}, { __index = function() return true end }) or {} end
	end
	if o.today then
		function s.Draw()
			settings.cardLook, w.mode, ns.Win.tab = false, "expanded", o.tab
			left:Begin()
			if o.tab == "route" then
				ns.RoutePage.Draw(left, ctx, LINE)
				left:Finish()
				right:Begin()
				ns.RoutePage.Detail(right)
				right:Finish()
			else
				ns.Pages.Queue(left, ctx)
				left:Finish()
			end
		end
		return s
	end
	local bold = o.bold == true
	local page = o.tab == "route" and (bold and ns.LookRoad or ns.LookRoute) or o.tab == "materials" and ns.LookMaterials or ns.LookBook
	s.look = true
	function s.Draw()
		settings.cardLook, settings.cardStyle, w.mode, ns.Win.tab, w.memory.from = true, bold and "bold" or "standard", "cards", o.tab, o.from
		-- (The window's order: the tabs' keys, a new table in every draw (Window.lua's PaintTabs), then the bar, then the page, which takes
		-- what the bar has found as long as that table is the same (Modules/Look.lua's Shape, LookViews.lua's Said).)
		ns.Win.tabKeys = {}
		ns.Cards.Bar(bar, ctx, bold)
		local cols = page.Columns(o.tab, bold)
		local beside = cols <= ns.Look.WIDE - 100 and right or nil
		left.fixed, right.fixed = cols, beside and 760 - cols - 1 or 360
		right.scroll:SetShown(beside ~= nil)
		for _ = 1, 2 do
			left:Begin()
			if beside then beside:Begin() end
			page.Draw(ns.Cards.Fit(left), beside and ns.Cards.Fit(beside), ctx, bold)
			if not left:Redo() then break end
		end
		left:Finish()
		if beside then beside:Finish() end
	end
	return s
end
local function Subjects(w, ...)
	local out = {}
	for _, list in ipairs({ ... }) do for _, o in ipairs(list) do out[#out + 1] = Subject(w, o) end end
	return out
end

-- Whether a text on show in the page's frame says s.last, as whole words and numbers; s.alone: and nothing else ("Step 3 of 40"
-- isn't the stop 40).
local function Shows(s)
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() then
			local said = " " .. PG.Plain(rawget(o, "textValue")) .. " "
			local a, b = said:find(s.last, 1, true)
			if a and not said:sub(a - 1, a - 1):find("%w") and not said:sub(b + 1, b + 1):find("%w")
				and (not s.alone or said == " " .. s.last .. " ") then
				local top = o
				while top and top ~= s.frame do top = rawget(top, "parent") end
				if top then return true end
			end
		end
	end
	return false
end

-- ---- the clock -----------------------------------------------------------------------------------------------------
-- `draws` draws of a page, change(w, i) before each: milliseconds and KB a draw. (The collector runs again whatever fails.)
local function Trial(s, draws, change)
	collectgarbage("collect")
	collectgarbage("stop")
	local ok, sec, kb = pcall(function()
		local made, began = collectgarbage("count"), T.Clock()
		for i = 1, draws do
			if change then change(s.w, i) end
			s.Draw()
		end
		local took = T.Clock() - began
		return took, collectgarbage("count") - made
	end)
	collectgarbage("restart")
	if not ok then error(sec, 0) end
	return sec * 1000 / draws, kb / draws
end

local function Middle(list)
	local sorted = {}
	for i, v in ipairs(list) do sorted[i] = v end
	table.sort(sorted)
	local mid = sorted[math.floor(#sorted / 2) + 1]
	return mid, mid > 0 and (sorted[#sorted] - sorted[1]) / mid or 0
end

-- Pages drawn in turn: for each { ms, kb, spread }, in their order.
local function Once(list, change)
	local out, worst = {}, 0
	for i, s in ipairs(list) do
		out[i] = { times = {}, sizes = {} }
		for n = 1, WARM do
			if change then change(s.w, n) end
			s.Draw()
		end
	end
	for _ = 1, TRIALS do
		for i, s in ipairs(list) do
			local ms, kb = Trial(s, DRAWS, change)
			table.insert(out[i].times, ms)
			table.insert(out[i].sizes, kb)
		end
	end
	for _, r in ipairs(out) do
		r.ms, r.spread = Middle(r.times)
		r.kb = Middle(r.sizes)
		worst = math.max(worst, r.spread)
	end
	return out, worst
end
-- (No more retakes 4 minutes in: a test is stopped at 9.)
local BEGAN, RETAKES = os.clock(), 240
local function Measure(list, change)
	local best, calm
	for _ = 1, 3 do
		local out, worst = Once(list, change)
		if not best or worst < calm then best, calm = out, worst end
		if calm <= CALM or os.clock() - BEGAN > RETAKES then break end
	end
	return best
end

-- One page or state on its own: what fails or raises in it goes into `missed`, and the next one still runs. NoneMissed ends the
-- case.
local function Alone(missed, name, fn, ...)
	local ok, why = pcall(fn, ...)
	if not ok then missed[#missed + 1] = name .. ": " .. tostring(why) end
end
local function NoneMissed(missed) T.eq(table.concat(missed, " | "), "", "what failed") end

-- The first page of the list is today's. Prints each beside it; one over TIMES_TODAY times it, measured again twice, is missed.
local function OneState(missed, list, state, change)
	local got = Measure(list, change)
	local w, today = list[1].w, got[1]
	local ratio = {}
	for i, r in ipairs(got) do
		ratio[i] = r.ms / today.ms
		local beside = "the limit's measure"
		if i > 1 then
			beside = ("%.2f times today's, %.2f times its memory, today's plus 20%%: %s"):format(ratio[i], r.kb / math.max(today.kb, 0.001),
				ratio[i] <= PLAN_LIMIT and "met" or "NOT MET")
		end
		SAY("SPEED", ("%s | %s | %d steps, %d materials, %d draws | %.3f ms, %.1f KB a draw, spread %.0f%%%s | %s"):format(state, list[i].name,
			w.steps, w.materials, TRIALS * DRAWS, r.ms, r.kb, r.spread * 100, r.spread > CALM and " (still over 10%: run the test again)" or "", beside))
	end
	for i = 2, #list do
		for _ = 1, 2 do
			if ratio[i] <= TIMES_TODAY then break end
			local again = Once({ list[1], list[i] }, change)
			ratio[i] = math.min(ratio[i], again[2].ms / again[1].ms)
			SAY("SPEED", ("%s | %s | measured again: at best %.2f times today's"):format(state, list[i].name, ratio[i]))
		end
	end
	for i = 2, #list do
		-- (Not `>`: a ratio that is no number, 0 / 0, is missed too.)
		if not (ratio[i] <= TIMES_TODAY) then   -- luacheck: ignore 581
			missed[#missed + 1] = ("%s, %s: %.2f times today's draw, over %d"):format(state, list[i].name, ratio[i], TIMES_TODAY)
		end
	end
	T.ok(today.ms > 0, "the clock runs")
end
local function BesideToday(missed, list, state, change) Alone(missed, state, OneState, missed, list, state, change) end

SAY("SPEED", "Mock widgets: these figures don't show what textures and text cost in the game. Records, not the game's times.")

-- ---- D1 --------------------------------------------------------------------------------------------------------------
-- (A page that stops early is quick: without this the figures under it mean nothing. Each in a world of its own, so what an
-- addon keeps after a first draw is made in it.)
-- FAULT: a page returns before its last step or material.
T.case("D1 every page draws all of the route or the queue; what its first draw takes", function()
	local missed = {}
	local function First(o)
		local s = Subject(World(40), o)
		local ms, kb = Trial(s, 1)
		SAY("SPEED", ("first draw | %s | 40 steps, 60 materials, 1 draw | %.3f ms, %.1f KB"):format(s.name, ms, kb))
		T.ok(Shows(s), s.name .. ": " .. s.last .. " is on show")
		s.Draw()
		T.ok(Shows(s), s.name .. ": and drawn again")
		T.noErrors(s.name)
	end
	for _, list in ipairs({ { TODAY_ROUTE }, ROUTE, { TODAY_QUEUE }, LISTS }) do
		for _, o in ipairs(list) do Alone(missed, o.name, First, o) end
	end
	NoneMissed(missed)
end)

-- ---- D2, D3 ----------------------------------------------------------------------------------------------------------
-- (One material's bags, as a bag event leaves them. The plan's own counts stay: working it out again isn't a draw.)
local function BagChange(w, i)
	w.held[FIRST_ITEM + 2 * NOW].bags = 3 + i % 2
	w.ns.Store.version = w.ns.Store.version + 1
end
local function SkillUp(w, i)
	w.plan.skill = From(NOW) + 2 + i % 2
	w.ns.state.skill = w.plan.skill
end
-- (6, by a pattern, and 7, known, in turn.)
local function PickStep(w, i)
	local n = 6 + i % 2
	w.ns.RoutePage.Pick(LINE, Spell(n), nil, From(n))
end

-- FAULT: anything that makes a draw of the look's Route tab over 5 times as long as today's, in any one state. Less than that
-- is only printed, so a lost one-pass repair (StepPlaces) may well pass here: D5 counts it.
T.case("D2 the Route tab beside today's Route page, in each state", function()
	local w, missed = World(40), {}
	local list = Subjects(w, { TODAY_ROUTE }, ROUTE)
	BesideToday(missed, list, "same draw again")
	BesideToday(missed, list, "a bag change", BagChange)
	BesideToday(missed, list, "skill up", SkillUp)
	SkillUp(w, 0)
	for _, s in ipairs(list) do s.Folds(true) end
	BesideToday(missed, list, "every fold open")
	for _, s in ipairs(list) do s.Folds(false) end
	BesideToday(missed, list, "another step picked", PickStep)
	NoneMissed(missed)
	T.noErrors("the Route tab")
end)

-- FAULT: the queue's needs worked out anew for each material.
T.case("D3 the Queue and Materials tabs beside today's Queue page", function()
	local list, missed = Subjects(World(40), { TODAY_QUEUE }, LISTS), {}
	BesideToday(missed, list, "same draw again")
	BesideToday(missed, list, "a bag change", BagChange)
	NoneMissed(missed)
	T.noErrors("the lists")
end)

-- ---- D4 --------------------------------------------------------------------------------------------------------------
-- (The materials grow with the steps: 20 at 10 steps, 60 at 40.)
-- FAULT: work that grows with the square of the steps or faster AND is most of the page's draw at 40 steps. The same work as a
-- small part of a draw stays under 10 times and passes: for the road's steps D5 counts it, elsewhere nothing here does.
T.case("D4 from 10 steps to 40: no page's time grows much faster than the steps", function()
	local few, many, missed = World(10), World(40), {}
	local function Grows(o)
		local pair = { Subject(few, o), Subject(many, o) }
		local got = Measure(pair)
		local times = got[2].ms / got[1].ms
		SAY("SPEED", ("10 to 40 steps | %s | %.3f ms to %.3f ms: %.2f times (the steps: 4), memory %.2f times, spread %.0f%% and %.0f%%"):format(o.name,
			got[1].ms, got[2].ms, times, got[2].kb / math.max(got[1].kb, 0.001), got[1].spread * 100, got[2].spread * 100))
		T.ok(got[1].ms > 0, "the clock runs")
		for _ = 1, 2 do
			if times <= TIMES_STEPS then break end
			local again = Once(pair)
			times = math.min(times, again[2].ms / again[1].ms)
			SAY("SPEED", ("10 to 40 steps | %s | measured again: at best %.2f times"):format(o.name, times))
		end
		T.ok(times <= TIMES_STEPS, ("%.2f times, over %d"):format(times, TIMES_STEPS))
	end
	for _, list in ipairs({ { TODAY_ROUTE }, ROUTE, { TODAY_QUEUE }, LISTS }) do
		for _, o in ipairs(list) do Alone(missed, o.name, Grows, o) end
	end
	NoneMissed(missed)
end)

-- ---- D5 --------------------------------------------------------------------------------------------------------------
-- (Untimed, in a world of its own, and after every timed case, since its widgets count for good. StopsAt is RoutePage's own local: once in
-- each StepPlaces, and in each StepView asked without them. "with places": a StepView given what StepPlaces answered in this
-- draw, and that used it, so it worked out no training.)
-- Gate, Learn and Bank are what the Next Action asks (RoutePage's Parts), counted at step 3 (a rank to train), 6 (its pattern to buy) and
-- 7 (known). An icon that fills (Cards.lua's SetIcon) keeps two pictures of its item. Drawn again with nothing changed, it sets neither.
-- FAULT, any of them caught: V.Road calls StepView without `places`; StepPlaces is made anew for each step; StepView works out
-- the training (a trainer looked for) though it has places; the road asks for each step twice; the page asks for the bar's answer again;
-- SetIcon sets a picture it already has.
local FEW = 4                              -- StepViews beside the road's own: the page's heading and the step picked, and two to spare
local ASKS = { "Gate", "Learn", "Bank" }
T.case("D5 what one draw calls, once warm; the look asks for the road's steps in one pass, for the next action once, and sets no icon again", function()
	COUNT = {}
	local w, missed = World(40), {}
	local RP, Where = w.ns.RoutePage, w.ns.Where
	local StepView, StepPlaces, NearestOne, made = RP.StepView, RP.StepPlaces, Where.Nearest, nil
	local function Count(name) COUNT[name] = (COUNT[name] or 0) + 1 end
	for _, name in ipairs(ASKS) do
		local part = RP.Parts[name]
		RP.Parts[name] = function(...)
			Count(name)
			return part(...)
		end
	end
	function RP.StepPlaces(...)
		Count("StepPlaces")
		made = StepPlaces(...)
		return made
	end
	function RP.StepView(plan, st, line, places)
		Count("StepView")
		local view = StepView(plan, st, line, places)
		if places ~= nil and places == made and view and view.training == nil then Count("with places") end
		return view
	end
	function Where.Nearest(...)
		Count("Nearest")
		return NearestOne(...)
	end
	local function Calls(s)
		for _ = 1, WARM do s.Draw() end
		COUNT, made = {}, nil
		s.Draw()
		local out = {}
		for i, name in ipairs({ "StepView", "with places", "StepPlaces", "Nearest", "SetTexture", "SetText", "GetStringHeight" }) do
			out[i] = name .. " " .. (COUNT[name] or 0)
		end
		SAY("SPEED", ("calls a draw | %s | 40 steps, 60 materials | %s"):format(s.name, table.concat(out, ", ")))
		T.ok((COUNT.SetText or 0) > 0, "the counters count")
		if s.lookRoute then
			local views, given = COUNT.StepView or 0, COUNT["with places"] or 0
			T.eq(COUNT.StepPlaces or 0, 1, "StepPlaces once a draw")
			T.ok(given >= w.steps, ("every step's StepView gets the places and uses them: %d of %d"):format(given, w.steps))
			T.ok(views <= w.steps + FEW, ("StepView %d times, over %d steps and %d more"):format(views, w.steps, FEW))
		end
	end
	-- (The step as it comes: the current one, NOW. Picked: the other two.)
	local function Asked(s, n)
		RP.Pick(LINE, n ~= NOW and Spell(n) or nil, nil, n ~= NOW and From(n) or nil)
		for _ = 1, WARM do s.Draw() end
		COUNT = {}
		s.Draw()
		local said, most = {}, 0
		for i, name in ipairs(ASKS) do
			said[i], most = name .. " " .. (COUNT[name] or 0), math.max(most, COUNT[name] or 0)
		end
		SAY("SPEED", ("calls a draw | %s, step %d | %s"):format(s.name, n, table.concat(said, ", ")))
		T.ok(most > 0, "the counters count")
		T.ok(most <= 1, "asked more than once in one draw: " .. table.concat(said, ", "))
	end
	local function Icons(s, must)
		for _ = 1, WARM do s.Draw() end
		local icons, set = 0, 0
		for _, o in ipairs(ALL) do
			if rawget(o, "gray") and rawget(o, "full") and rawget(o, "rim") and o:IsVisible() then
				local top = o
				while top and top ~= s.frame do top = rawget(top, "parent") end
				if top then
					icons = icons + 1
					for _, key in ipairs({ "gray", "full" }) do
						local tex = rawget(o, key)
						local SetTexture = tex.SetTexture
						rawset(tex, "SetTexture", function(...)
							set = set + 1
							return SetTexture(...)
						end)
					end
				end
			end
		end
		s.Draw()
		SAY("SPEED", ("icons that fill | %s | %d on show, %d SetTexture in a draw with nothing changed"):format(s.name, icons, set))
		if must then T.ok(icons > 0, "it has icons that fill") end
		T.eq(set, 0, "SetTexture on icons that are to look just as they do")
	end
	local subjects = Subjects(w, { TODAY_ROUTE }, ROUTE, { TODAY_QUEUE }, LISTS)
	for _, s in ipairs(subjects) do Alone(missed, s.name, Calls, s) end
	for _, s in ipairs(subjects) do
		if s.lookRoute then for _, n in ipairs({ 6, 7, NOW }) do Alone(missed, s.name .. ", step " .. n, Asked, s, n) end end
	end
	for _, s in ipairs(subjects) do if s.look then Alone(missed, s.name .. ", its icons", Icons, s, s.lookRoute) end end
	NoneMissed(missed)
	T.noErrors("the counts")
end)

-- ---- D6 --------------------------------------------------------------------------------------------------------------
-- (Counted at V.NextAction, which the bar and the page both ask. The page's answer may be the bar's only in the same draw of the window, for
-- the first page that asks, and while the plan, its skill, whether it is being worked out, the profession, the step, the route and what is owned
-- are as they were: else a page would say what to do of a moment ago.)
-- FAULT: any one of the eight not compared; the answer handed out twice, or without a draw of the window.
T.case("D6 the page takes the bar's next action only while nothing it rests on has changed", function()
	-- (COUNT stays a table: a widget D5 has counted goes on counting, and one of them may be shared.)
	local w = World(10)
	local ns, plan = w.ns, w.plan
	local V, ctx, asked = ns.LookViews, { make = true, pick = Nothing, pickMissing = Nothing, redraw = Nothing }, 0
	local NextAction = V.NextAction
	function V.NextAction(...)
		asked = asked + 1
		return NextAction(...)
	end
	w.settings.cardLook, w.mode, ns.Win.tab = true, "cards", "route"
	local st = V.Current(plan)
	T.eq(st and st.spell, Spell(NOW), "the current step")
	-- `change`: what happens between the bar and the page. It may answer another plan, profession or step for the page to ask with.
	local function Page(want, say, change)
		ns.Win.tab, ns.Win.tabKeys = "route", {}
		asked = 0
		V.Bar(ctx)
		T.eq(asked, 1, say .. ": the bar asks")
		local p, l, s
		if change then p, l, s = change() end
		asked = 0
		local a = V.Said(p or plan, l or LINE, s or st)
		T.eq(asked, want, say .. ": asked again by the page")
		T.ok(l ~= nil or a ~= nil, say .. ": the page has an answer")
	end
	Page(0, "nothing changed")
	asked = 0
	V.Said(plan, LINE, st)
	T.eq(asked, 1, "a second page in the same draw: asked again")
	Page(1, "another draw", function() ns.Win.tabKeys = {} end)
	Page(1, "no draw of the window", function() ns.Win.tabKeys = nil end)
	Page(1, "another plan", function()
		local other = {}
		for k, v in pairs(plan) do other[k] = v end
		return other
	end)
	Page(1, "another profession", function() return nil, LINE + 1 end)
	Page(1, "another step", function() return nil, nil, V.Near(plan, st, 1) end)
	Page(1, "a skill point", function() plan.skill = plan.skill + 1 end)
	Page(1, "the route being worked out again", function() plan.stale = true end)
	Page(1, "the route worked out again", function() plan.stale = nil end)
	Page(1, "the route's version", function() ns.Route.version = (ns.Route.version or 0) + 1 end)
	Page(1, "the bags", function() ns.Store.version = (ns.Store.version or 0) + 1 end)
	Page(0, "nothing changed any more")
	-- (A bar drawn with no table, or on another tab, hands on nothing.)
	ns.Win.tabKeys, asked = nil, 0
	V.Bar(ctx)
	V.Said(plan, LINE, st)
	T.eq(asked, 2, "the bar and the page without a draw of the window: each asks")
	ns.Win.tab, ns.Win.tabKeys = "queue", {}
	V.Bar(ctx)
	ns.Win.tab, asked = "route", 0
	V.Said(plan, LINE, st)
	T.eq(asked, 1, "after the bar of another tab: asked again")
	T.noErrors("the next action")
end)

return T.done()
