-- The Leveling Guide's and Materials tab's helpers from Professionally Lost's feature list, rebuilt
-- (Pages.lua): Learn Pattern on a step whose recipe item is in your bags (a secure stand-in that uses
-- the item), drawn on a doc that keeps what was drawn, over a stand-in plan.
-- luacheck: globals ADDON_ROOT C_Item InCombatLockdown UnitLevel
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })

local PATTERN, RECIPE, KNOWN = 4350, 3866, 3865
local BAGS = {}
C_Item = { GetItemCount = function(id) return BAGS[id] or 0 end }
local fight = false
function InCombatLockdown() return fight end
function UnitLevel() return 20 end

local ns = { ok = true, state = {} }
local S = ns.state
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Plural = function(n, one, many) return n == 1 and one or many end
ns.Get = function() return nil end
ns.Print = function() end
ns.Doc = setmetatable({ Color = function() return 1, 1, 1 end, Hex = function() return "" end,
	ItemName = function(id) return "Item " .. id, "icon" end, ItemTip = function() return function() end end,
	SpellTip = function() return function() end end, Pct = function(v) return tostring(v) end,
	RecipeName = function(id) return "Recipe " .. id end, DiffColor = function() return 1, 1, 1 end }, { __index = function() return Any end })
ns.Calc = setmetatable({ Money = function(c) return c .. "c" end, Materials = function() return {} end, Step = function() return 1 end },
	{ __index = function() return Any end })
ns.Where = setmetatable({ Teach = function(spell) return spell == RECIPE and PATTERN or nil end,
	NearestSeller = function() return { name = "Borya", place = { zone = "Orgrimmar" } } end,
	RankInfo = function() return nil end }, { __index = function() return Any end })
local PLAN = { target = 75, route = { crafts = 4, total = 1000, complete = true, steps = {
	{ kind = "craft", spell = RECIPE, from = 10, to = 12, count = 4, cost = 1000, complete = true, learn = 500, source = "vendor", alts = {} },
	{ kind = "craft", spell = KNOWN, from = 12, to = 20, count = 9, cost = 900, complete = true, alts = {} },
} } }
ns.Plan = setmetatable({ Peek = function() return PLAN end, Working = function() return false end, Goal = function() return "cost" end,
	Targets = function() return { 75 } end, CraftNext = function() return {} end, GOALS = {}, GOAL_WORDS = {} },
	{ __index = function() return Any end })
ns.HasData = function() return true end
setmetatable(ns, { __index = function() return Any end })
load("Pages.lua", ns)
local Pages = ns.Pages

local function NewDoc()
	local d = { rows = {}, lines = {}, buttons = {}, state = {}, waiting = {}, y = 0 }
	function d:Heading(t) self.lines[#self.lines + 1] = t end
	function d:Line(t, _, ink)
		self.lines[#self.lines + 1] = t
		self.inks = self.inks or {}
		self.inks[t] = ink
	end
	function d:Row(o) self.rows[#self.rows + 1] = o end
	function d:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	function d.Gap() end
	function d.Bar() end
	function d.Pickers() end
	function d.GlowFrom() end
	return d
end
local function Has(list, text)
	for _, l in ipairs(list) do if type(l) == "string" and l:find(text, 1, true) then return true end end
	return false
end
-- (Any row's line under it holding the text.)
local function HasSub(d, text)
	for _, o in ipairs(d.rows) do if type(o.sub) == "string" and o.sub:find(text, 1, true) then return true end end
	return false
end
-- Nothing on a row's right wraps: it holds an amount or a count, short enough for one line (the words
-- for what it is go on the left or in the line under it).
local function RightsShort(d)
	for _, o in ipairs(d.rows) do
		local r = o.right
		if type(r) == "string" and #r > 12 then return false, r end
	end
	return true
end
local function Button(d, text)
	for _, b in ipairs(d.buttons) do if b.text == text then return b end end
end

T.case("Learn Pattern: the step's recipe item in your bags, used from there", function()
	S.line, S.skill, S.max, S.linked, S.name = 333, 10, 75, false, "Enchanting"
	BAGS = {}
	local d = NewDoc()
	Pages.Guide(d, {})
	T.ok(HasSub(d, "Buy it from a vendor"), "not in your bags: where to buy it, under the Learn line")
	T.eq(Button(d, "Learn Pattern"), nil, "and no Learn Pattern")
	BAGS[PATTERN] = 1
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(HasSub(d, "Its recipe is in your bags"), "in your bags: said")
	T.ok(not HasSub(d, "Buy it from a vendor"), "and no trip to the vendor")
	local b = Button(d, "Learn Pattern")
	T.ok(b ~= nil, "a Learn Pattern button")
	local attrs = b.secure()
	T.eq(attrs.type, "item", "a secure item use")
	T.eq(attrs.item, "item:" .. PATTERN, "of the recipe item")
	BAGS[PATTERN] = nil
	T.eq(b.secure(), nil, "gone from the bags by the press: nothing used")
	BAGS[PATTERN] = 1
	fight = true
	d = NewDoc()
	Pages.Guide(d, {})
	b = Button(d, "Learn Pattern")
	T.eq(b.off, true, "in a fight: off")
	T.eq(b.secure(), nil, "and nothing secure")
	fight = false
	T.eq(Pages.TeachInBags(KNOWN), nil, "a recipe with no recipe item: none")
end)

T.case("Shared With: a material your other professions' guides need too", function()
	S.line = 333
	local CHAR = { prof = { [333] = {}, [197] = {}, [165] = {} }, plans = {
		[333] = { need = { [2589] = 10 } },
		[197] = { need = { [2589] = 24, [2996] = 3 } },
		[165] = { need = { [2589] = 6 } },
		[171] = { need = { [2589] = 99 } },   -- (a profession no longer yours)
	} }
	local was = ns.Store
	ns.Store = { Char = function() return CHAR end }
	local names = { [197] = "Tailoring", [165] = "Leatherworking" }
	ns.Tips = { LineName = function(line) return names[line] or tostring(line) end }
	T.eq(Pages.SharedWith(2589), "Shared With: Tailoring (24), Leatherworking (6)", "the others' needs, most first, not this one's")
	T.eq(Pages.SharedWith(4306), nil, "nobody else needs it: nothing")
	-- On the Materials tab: under the row.
	local d = NewDoc()
	local have = { mine = 0, bags = 0, bank = 0, mail = 0, altTotal = 0, alts = {} }
	Pages.Shopping(d, { shopping = { rows = { { itemID = 2589, need = 10, short = 10, buy = 10, cost = 500, have = have } },
		buyTotal = 500, complete = true } })
	T.ok(Has(d.lines, "Shared With: Tailoring (24), Leatherworking (6)"), "said on the Materials tab")
	-- The same plans as For Your Guides (Pages.LivePlans): not one that rests, nor one Professionally
	-- Lost has taken over.
	CHAR.plans[165].rested = true
	T.eq(Pages.SharedWith(2589), "Shared With: Tailoring (24)", "a plan that rests: left out")
	local plWas = rawget(ns, "ProfLost")
	ns.ProfLost = { PlanQuiet = function(line) return line == 197 end }
	T.eq(Pages.SharedWith(2589), nil, "Tailoring's handed to Professionally Lost: left out too")
	local live = Pages.LivePlans()
	T.ok(live[333] ~= nil and live[197] == nil and live[165] == nil and live[171] == nil, "the plans that count, for both")
	ns.ProfLost = plWas
	CHAR.plans[165].rested = nil
	ns.Store = was
end)

-- Prices Outdated on the Leveling Guide (as Glowey's Gear's list): the route resting on an Auction
-- House price seen over a day ago says so under the total in the warning ink, with how old; the
-- total, each step and alternate resting on one are grayed; a stale material says so in You Need.
-- (Plan.RouteStale / StaleAge: test_guide.lua, on the real Plan.lua.)
T.case("Prices Outdated: said, with its age, and what rests on it grayed", function()
	S.line, S.skill, S.max, S.linked, S.name = 333, 10, 75, false, "Enchanting"
	BAGS = {}
	local DAY, MAT, ALT = 24 * 3600, 777, 999
	local first = PLAN.route.steps[1]
	local saved = { RouteStale = rawget(ns.Plan, "RouteStale"), StaleAge = rawget(ns.Plan, "StaleAge"),
		Materials = rawget(ns.Calc, "Materials"), Unit = rawget(ns.Calc, "Unit"), Stale = rawget(ns.Calc, "Stale"),
		Ago = rawget(ns.Doc, "Ago"), Store = rawget(ns, "Store"), alts = first.alts }
	local staleAt = { [MAT] = 2 * DAY }
	ns.Doc.Ago = function(stamp) return math.floor((time() - stamp) / DAY + 0.5) .. " days ago" end
	ns.Calc.Materials = function() return { { MAT, 2 } } end
	ns.Calc.Unit = function() return 100, "ah" end
	ns.Calc.Stale = function(id) local a = staleAt[id] return a ~= nil and a > DAY, a end
	ns.Store = { Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end }
	first.alts = { { spell = ALT, perPoint = 50, complete = true } }
	ns.Plan.StaleAge = function(spell) return spell == ALT and 3 * DAY or nil end
	ns.Plan.RouteStale = function(route) return 2 * DAY, { [route.steps[2]] = 2 * DAY } end
	local function row(d, text)
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then return o end end
	end
	local d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "Prices Outdated"), "Prices Outdated: said")
	T.eq(d.inks["Prices Outdated"], "WARN", "in the warning ink")
	T.ok(Has(d.lines, "were seen 2 days ago, so its recipes and cost may change. Scan the Auction House again"),
		"with how old, and what to do")
	T.eq(row(d, "Whole Route Cost").rightInk, "OFF", "the whole route's cost grayed")
	T.eq(row(d, "2.  Make 9 x").rightInk, "OFF", "the step resting on it grayed")
	T.ok(row(d, "Make 4 x"
		).rightInk ~= "OFF", "the step that doesn't: not")
	T.eq(row(d, "Recipe " .. ALT).rightInk, "OFF", "an alternate resting on one: grayed")
	local m = row(d, "Item " .. MAT)
	T.ok(m and m.sub and m.sub:find("Stale, seen 2 days ago", 1, true), "You Need: the stale material says so")
	-- all fresh: none of it
	staleAt[MAT] = 3600
	ns.Plan.StaleAge = function() return nil end
	ns.Plan.RouteStale = function() return nil, {} end
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(not Has(d.lines, "Prices Outdated"), "fresh: no Prices Outdated")
	T.eq(row(d, "Whole Route Cost").rightInk, "VALUE", "the whole route's cost as ever")
	T.ok(row(d, "2.  Make 9 x").rightInk ~= "OFF", "the step as ever")
	T.ok(row(d, "Recipe " .. ALT).rightInk ~= "OFF", "the alternate as ever")
	m = row(d, "Item " .. MAT)
	T.ok(m and not (m.sub or ""):find("Stale", 1, true), "no stale word")
	ns.Plan.RouteStale, ns.Plan.StaleAge = saved.RouteStale, saved.StaleAge
	ns.Calc.Materials, ns.Calc.Unit, ns.Calc.Stale = saved.Materials, saved.Unit, saved.Stale
	ns.Doc.Ago, ns.Store, first.alts = saved.Ago, saved.Store, saved.alts
	BAGS = {}
end)

-- Checklist cards (option A of the task-board designs): the step you're on is a checklist of what it
-- needs, each line with the game's ready-check mark, in color when done and grayed while not; its
-- title says how many are ready. The steps after it are short cards under Up Next saying what each
-- needs; a prep step (made first, no skill points) shows under the step it's for, with its number.
T.case("Checklist cards: what the step needs, checked; Up Next says what the rest need", function()
	S.line, S.skill, S.max, S.linked, S.name = 333, 12, 75, false, "Enchanting"
	BAGS = {}
	local MAT, BOLT, PREP = 777, 888, 4001
	local saved = { Materials = rawget(ns.Calc, "Materials"), Store = rawget(ns, "Store"), Peek = rawget(ns.Plan, "Peek"),
		RouteStale = rawget(ns.Plan, "RouteStale") }
	local held = { [MAT] = 0, [BOLT] = 0 }
	local mats = { [KNOWN] = { { MAT, 1 }, { BOLT, 2 } }, [PREP] = { { MAT, 3 } } }
	ns.Calc.Materials = function(spell) return mats[spell] or {} end
	saved.Unit = rawget(ns.Calc, "Unit")
	ns.Calc.Unit = function() return 100, "ah" end
	ns.Store = { Count = function(id) return { mine = held[id] or 0, bags = held[id] or 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end }
	ns.Plan.RouteStale = function() return nil, {} end
	local craft = { kind = "craft", spell = KNOWN, from = 12, to = 20, count = 9, cost = 900, complete = true, alts = {} }
	local later = { kind = "craft", spell = RECIPE, from = 20, to = 30, count = 5, cost = 700, complete = true, learn = 500, source = "vendor", alts = {} }
	local route = { target = 75, route = { crafts = 14, total = 1400, complete = true, steps = { craft, later } } }
	ns.Plan.Peek = function() return route end
	local function rows(d, text)
		local out = {}
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then out[#out + 1] = o end end
		return out
	end
	local function row(d, text) return rows(d, text)[1] end
	-- 1. on a craft step: its recipe and each material, checked or not, and how many are ready
	local d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "Now: Step 1 · Skill 12 to 20"), "the card says Now, its number and skill")
	local title = row(d, "Make 9 x Recipe " .. KNOWN)
	T.ok(title ~= nil, "what to make")
	T.eq(title and title.sub, "1 of 3 Ready", "how many of what it needs are ready (the recipe, not the two materials)")
	T.eq(title and title.right, nil, "the title alone on its row: nothing beside it to wrap")
	local all, each = row(d, "Cost in All"), row(d, "Cost per Craft")
	T.eq(all and all.right, "900c", "the whole step's cost: a label row, the amount alone on the right")
	T.eq(each and each.right, "100c", "one craft's: its own label row")
	local at
	for i, o in ipairs(d.rows) do if o == title then at = i end end
	T.eq(at and d.rows[at + 1] == all and d.rows[at + 2] == each, true, "right under the title, the whole step first")
	-- the route, as label rows
	T.eq(row(d, "Crafts Left") and row(d, "Crafts Left").right, "about 14", "Crafts Left: about 14")
	T.eq(row(d, "Whole Route Cost") and row(d, "Whole Route Cost").right, "1400c", "the whole route's cost")
	local ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	T.eq(title and title.subInk, "WARN", "in the warning ink")
	local known = row(d, "Recipe Known")
	T.ok(known and known.icon == Pages.CHECK, "Recipe Known: checked")
	local m = row(d, "Item " .. MAT)
	T.ok(m and m.icon == Pages.BOX and Pages.BOX ~= Pages.CHECK, "a material you lack: an empty box, not a check")
	T.eq(m and m.right, "0 / 9", "with what you hold of what it needs")
	T.eq(m and m.sub, "buy 9 · Auction House", "how many to buy and where: buy 9 · Auction House")
	held[MAT], held[BOLT] = 9, 18
	d = NewDoc()
	Pages.Guide(d, {})
	title = row(d, "Make 9 x Recipe " .. KNOWN)
	T.eq(title and title.sub, "Ready", "all of it in hand: Ready")
	T.eq(title and title.subInk, "GOOD", "in the done ink")
	m = row(d, "Item " .. MAT)
	T.ok(m and m.icon == Pages.CHECK, "a material you hold enough of: checked")
	-- 1b. a material from a vendor: the vendor by name, and "Map Marker" where the data says where they
	-- stand; a click on the line sets a waypoint there
	local was = { Unit = ns.Calc.Unit, Vendor = rawget(ns.Calc, "Vendor"), Npc = rawget(ns.Where, "Npc"), Go = rawget(ns.Where, "Go") }
	local went
	ns.Calc.Unit = function(id) if id == BOLT then return 4, "vendor" end return 100, "ah" end
	ns.Calc.Vendor = function(id) if id == BOLT then return 4, "Tharynn Bouden", 99 end end
	ns.Where.Npc = function(id) if id == 99 then return "Tharynn Bouden", { zone = "Undercity", mapID = 1458, x = 50, y = 60 } end end
	ns.Where.Go = function(name, place) went = { name, place } return true end
	held[MAT], held[BOLT] = 0, 0
	d = NewDoc()
	Pages.Guide(d, {})
	local v = row(d, "Item " .. BOLT)
	T.ok(v and v.sub and v.sub:find("Tharynn Bouden", 1, true), "the vendor by name, not just Vendor")
	T.ok(v and v.sub and v.sub:find("Map Marker", 1, true), "and Map Marker")
	T.ok(v and type(v.onClick) == "function", "a click on the line")
	if v and v.onClick then v.onClick() end
	T.ok(went and went[1] == "Tharynn Bouden" and went[2].mapID == 1458 and went[2].x == 50, "sets a waypoint to the vendor")
	-- no place in the data: the name alone, nothing to click
	ns.Where.Npc = function() return "Tharynn Bouden", { zone = "Undercity" } end
	d = NewDoc()
	Pages.Guide(d, {})
	v = row(d, "Item " .. BOLT)
	T.ok(v and v.sub == "buy 18 · Tharynn Bouden" and v.onClick == nil, "no spot on the map: the name alone, no Map Marker")
	ns.Calc.Unit, ns.Calc.Vendor, ns.Where.Npc, ns.Where.Go = was.Unit, was.Vendor, was.Npc, was.Go
	held[MAT], held[BOLT] = 9, 18
	-- 2. Up Next: the later step's card says what it needs
	T.ok(Has(d.lines, "Up Next"), "Up Next under the card")
	local nxt = row(d, "2.  Make 5 x Recipe " .. RECIPE)
	T.ok(nxt ~= nil, "the next step: its number and what it makes")
	T.eq(nxt and nxt.sub, "Cost in all · 20 to 30 · buy the recipe first for 500c", "what its amount is, its skill range, its recipe to learn and its price")
	T.eq(nxt and nxt.right, "700c", "the amount alone on the right")
	-- short enough for one line: a recipe from the Auction House says only to buy it first (where is on
	-- its own card), and the route says what it counts without naming the picker's choice again
	later.source = "auction"
	local goal = ns.Plan.Goal
	ns.Plan.Goal = function() return "auction" end
	d = NewDoc()
	Pages.Guide(d, {})
	nxt = row(d, "2.  Make 5 x Recipe " .. RECIPE)
	T.eq(nxt and nxt.sub, "Cost in all · 20 to 30 · buy the recipe first for 500c", "an Auction House recipe: buy the recipe first")
	local whole = row(d, "Whole Route Cost")
	T.eq(whole and whole.sub, "After selling what you make", "the route: what it counts, in one short line")
	ns.Plan.Goal = goal
	later.source = "vendor"
	-- 3. a learn step on the card: its recipe to learn is the first line, unchecked
	route.route.steps = { later }
	d = NewDoc()
	Pages.Guide(d, {})
	local learn = row(d, "Learn Recipe " .. RECIPE .. " First")
	T.ok(learn and learn.icon == Pages.BOX, "a recipe to learn: an empty box")
	title = row(d, "Make 5 x Recipe " .. RECIPE)
	T.eq(title and title.left, "Make 5 x Recipe " .. RECIPE, "the title says Make, never Then: the learn line is under it")
	T.eq(title and title.sub, "0 of 1 Ready", "and counted as not ready")
	T.eq(row(d, "Then Make"), nil, "no Then Make anywhere on the card")
	-- the recipe's price said once: on its Learn line, not again in how to learn it or by the vendor
	local priced = 0
	for _, o in ipairs(d.rows) do if o.right == "500c" then priced = priced + 1 end end
	T.eq(priced, 1, "the recipe's price on one line only")
	T.ok(not Has(d.lines, "500c"), "not in the words under it")
	T.eq(learn and learn.sub, "Buy it from a vendor: see the Missing tab.", "how to learn it: the Learn line's own line, without the price")
	ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	-- 4. a prep step first: made first, no skill points, for the step after it; under Up Next, that
	-- step keeps its number
	held[MAT], held[BOLT] = 0, 0
	local prep = { kind = "prep", spell = PREP, item = BOLT, count = 18, each = 1, of = 20, forStep = craft, unit = 300, complete = true, cost = 0 }
	route.route.steps = { prep, craft, later }
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "Now"), "a prep step: Now")
	title = row(d, "Craft 18 of 20 Recipe " .. PREP .. " for Step 1")
	T.ok(title ~= nil, "Craft x of n for Step n")
	T.eq(title and title.sub, "No skill points · 0 of 1 Ready", "no skill points, and how ready (the step isn't said again)")
	T.eq(title and title.right, nil, "its cost is the step's")
	T.eq(row(d, "Cost in All"), nil, "no money rows of its own")
	T.eq(row(d, "Recipe Known"), nil, "no recipe line: a prep step's recipe is known")
	T.ok(row(d, "1.  Make 9 x Recipe " .. KNOWN) ~= nil, "the step it's for: Up Next, number 1")
	T.ok(row(d, "2.  Make 5 x Recipe " .. RECIPE) ~= nil, "and the one after, number 2")
	-- 5. a prep step under Up Next: indented, no number, under the step it's for
	local mid = { kind = "craft", spell = 4002, from = 10, to = 12, count = 2, cost = 100, complete = true, alts = {} }
	route.route.steps = { mid, prep, craft }
	d = NewDoc()
	Pages.Guide(d, {})
	local p = row(d, "Craft 18 of 20 Recipe " .. PREP .. " for Step 2")
	T.ok(p and p.indent == 18, "under Up Next: Craft x of n for Step 2, indented")
	T.eq(p and p.sub, "No skill points", "and only that under it")
	-- 6. a step whose crafts a later step uses: "4 of 26 for Step 2", on its card and under Up Next
	mid.feeds = { { step = craft, item = BOLT, n = 2, of = 20 } }
	d = NewDoc()
	Pages.Guide(d, {})
	title = row(d, "Make 2 x Recipe 4002")
	T.ok(title and title.sub:find("2 of 20 for Step 2", 1, true), "the card: 2 of 20 for Step 2")
	route.route.steps = { later, mid, craft }
	d = NewDoc()
	Pages.Guide(d, {})
	local fed = row(d, "2.  Make 2 x Recipe 4002")
	T.ok(fed and fed.sub:find("2 of 20 for Step 3", 1, true), "Up Next: 2 of 20 for Step 3")
	mid.feeds = nil
	ns.Calc.Materials, ns.Store, ns.Plan.Peek, ns.Plan.RouteStale = saved.Materials, saved.Store, saved.Peek, saved.RouteStale
	ns.Calc.Unit = saved.Unit
	BAGS = {}
end)

T.case("Selling: the steps say how many sell and how many are vendored; Gold You Still Need; a recipe held; one to find", function()
	S.line, S.skill, S.max, S.linked, S.name = 333, 12, 75, false, "Enchanting"
	BAGS = {}
	local saved = { Peek = rawget(ns.Plan, "Peek"), Goal = ns.Plan.Goal, Store = rawget(ns, "Store"), RouteStale = rawget(ns.Plan, "RouteStale"),
		StaleAge = rawget(ns.Plan, "StaleAge"), Materials = rawget(ns.Calc, "Materials") }
	ns.Calc.Materials = function() return {} end
	ns.Plan.RouteStale = function() return nil, {} end
	ns.Plan.StaleAge = function() return nil end
	local inBank = {}
	ns.Store = { Count = function(id)
		local n = inBank[id] or 0
		return { mine = n, bags = 0, bank = n, mail = 0, alts = {}, altTotal = 0 }
	end }
	local now = { kind = "craft", spell = KNOWN, from = 12, to = 20, count = 9, cost = -900, complete = true, sell = 3, rest = 6,
		lowWay = "vendor", alts = { { spell = 4002, perPoint = -50, complete = true, find = true } } }
	local later = { kind = "craft", spell = RECIPE, from = 20, to = 30, count = 5, cost = 700, complete = true, learn = 0,
		source = "held", sell = 0, rest = 5, lowWay = "disenchant", odd = true, alts = {} }
	local plan = { target = 75, still = 4321, route = { crafts = 14, total = -200, complete = true, steps = { now, later } } }
	ns.Plan.Peek = function() return plan end
	ns.Plan.Goal = function() return "auction" end
	local function row(d, text)
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then return o end end
	end
	local d = NewDoc()
	Pages.Guide(d, {})
	local title = row(d, "Make 9 x Recipe " .. KNOWN)
	T.ok(title and title.sub and title.sub:find("sell 3 · vendor 6", 1, true), "the step you're on: sell 3 · vendor 6")
	local nxt = row(d, "2.  Make 5 x Recipe " .. RECIPE)
	T.ok(nxt and nxt.sub and nxt.sub:find("disenchant 5", 1, true), "a later step: disenchant 5")
	T.ok(nxt and nxt.sub and not nxt.sub:find("sell 0", 1, true), "nothing said of none sold")
	T.ok(nxt and nxt.sub and nxt.sub:find("price looks too high: counted lower", 1, true), "a price too high to believe: said")
	local first = row(d, "Gold You Still Need")
	T.eq(first and first.right, "4321c", "Gold You Still Need: the amount alone on the right")
	T.ok(first and first.sub and first.sub:find("before anything sells", 1, true), "and what it is under it")
	T.ok(first and first.sub and first.sub:find("the Materials tab", 1, true), "named as the Materials tab's To Buy")
	T.ok(HasSub(d, "if you find its recipe"), "a recipe that only drops: offered if you find it")
	local ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	-- The cheapest-materials goal: nothing sells, so none of that is said.
	ns.Plan.Goal = function() return "cost" end
	d = NewDoc()
	Pages.Guide(d, {})
	first = row(d, "Gold You Still Need")
	T.eq(first and first.right, "4321c", "Cheapest: Gold You Still Need too")
	T.ok(first and first.sub and not first.sub:find("sells", 1, true), "nothing said of selling")
	local whole = row(d, "Whole Route")
	T.eq(whole and whole.sub, "Every material at market price, what you hold too.", "the whole route: at market, said in one line")
	title = row(d, "Make 9 x Recipe " .. KNOWN)
	T.ok(title and title.sub and not title.sub:find("sell", 1, true), "no sell count")
	-- A recipe to learn whose item is in your bank: said where it is.
	plan.route.steps = { later }
	inBank[PATTERN] = 1
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(HasSub(d, "Its recipe is in your bank: take it out to learn it."), "its recipe in the bank: said")
	ns.Plan.Peek, ns.Plan.Goal, ns.Store, ns.Plan.RouteStale, ns.Plan.StaleAge, ns.Calc.Materials =
		saved.Peek, saved.Goal, saved.Store, saved.RouteStale, saved.StaleAge, saved.Materials
end)

T.case("Made in another of your professions, and bad luck: on the cards and the Materials tab", function()
	S.line, S.skill, S.max, S.linked, S.name = 164, 12, 75, false, "Blacksmithing"
	BAGS = {}
	local saved = { Peek = rawget(ns.Plan, "Peek"), Goal = ns.Plan.Goal, Store = rawget(ns, "Store"), RouteStale = rawget(ns.Plan, "RouteStale"),
		StaleAge = rawget(ns.Plan, "StaleAge"), Materials = rawget(ns.Calc, "Materials"), Tips = rawget(ns, "Tips") }
	ns.Calc.Materials = function() return {} end
	ns.Plan.RouteStale = function() return nil, {} end
	ns.Plan.StaleAge = function() return nil end
	ns.Plan.Goal = function() return "cost" end
	local have = { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 }
	ns.Store = { Count = function() return have end }
	ns.Tips = { LineName = function(line) return line == 186 and "Mining" or "Blacksmithing" end }
	local craft = { kind = "craft", spell = KNOWN, from = 12, to = 20, count = 51, most = 55, cost = 900, complete = true, alts = {} }
	local smelt = { kind = "prep", spell = 2657, item = 2840, count = 36, each = 1, of = 36, forStep = craft, line = 186,
		cost = 0, complete = true }
	local later = { kind = "craft", spell = RECIPE, from = 20, to = 30, count = 5, most = 7, cost = 700, complete = true, alts = {} }
	local sure = { kind = "craft", spell = 4003, from = 30, to = 35, count = 5, most = 5, cost = 100, complete = true, alts = {} }
	local plan = { target = 75, route = { crafts = 97, total = 1700, complete = true, steps = { smelt, craft, later, sure } } }
	ns.Plan.Peek = function() return plan end
	local function row(d, text)
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then return o end end
	end
	local d = NewDoc()
	Pages.Guide(d, { make = true, pick = function() end })
	T.ok(row(d, "Make 36 of 36 Item 2840 in Mining for Step 1"), "the prep card says what it makes and in which profession")
	T.ok(Has(d.lines, "Open Mining to make them."), "and where to make them")
	for _, b in ipairs(d.buttons) do
		T.ok(b.text ~= "Show Recipe" and not b.text:find("^Make"), "no button that would look for it in this window: " .. b.text)
	end
	T.ok(Button(d, "Queue") ~= nil, "it can still be queued")
	local step1 = row(d, "1.  Make 51 x Recipe " .. KNOWN)
	T.ok(step1 and step1.sub and step1.sub:find("up to about 55 if unlucky", 1, true), "Up Next: up to about 55 if unlucky")
	local step3 = row(d, "3.  Make 5 x Recipe 4003")
	T.ok(step3 and step3.sub and not step3.sub:find("unlucky", 1, true), "a sure step says nothing of luck")
	-- The step you're on says it too.
	plan.route.steps = { craft, later }
	d = NewDoc()
	Pages.Guide(d, {})
	local title = row(d, "Make 51 x Recipe " .. KNOWN)
	T.ok(title and title.sub and title.sub:find("up to about 55 if unlucky", 1, true), "the Now card: up to about 55 if unlucky")
	-- The Materials tab: what it may come to buy with bad luck, under the row.
	d = NewDoc()
	Pages.Shopping(d, { shopping = { rows = { { itemID = 2840, need = 40, short = 40, buy = 40, most = 46, cost = 500, have = have } },
		buyTotal = 500, complete = true } })
	T.ok(HasSub(d, "buy up to about 46 if unlucky"), "buy up to about 46 if unlucky")
	local ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	ns.Plan.Peek, ns.Plan.Goal, ns.Store, ns.Plan.RouteStale, ns.Plan.StaleAge, ns.Calc.Materials, ns.Tips =
		saved.Peek, saved.Goal, saved.Store, saved.RouteStale, saved.StaleAge, saved.Materials, saved.Tips
end)

T.case("A skill point on the Now card; gather and mail on the checklist and the Materials tab; Also Good in the goal's word", function()
	S.line, S.skill, S.max, S.linked, S.name = 164, 12, 75, false, "Blacksmithing"
	BAGS = {}
	local ORE, BAR = 2770, 2840
	local saved = { Peek = rawget(ns.Plan, "Peek"), Goal = ns.Plan.Goal, Store = rawget(ns, "Store"), RouteStale = rawget(ns.Plan, "RouteStale"),
		StaleAge = rawget(ns.Plan, "StaleAge"), Materials = rawget(ns.Calc, "Materials"), Unit = rawget(ns.Calc, "Unit"),
		AltMats = rawget(ns.Plan, "AltMats"), AlsoGood = rawget(ns.Plan, "AlsoGood"), STALE = rawget(ns.Calc, "STALE"),
		Ago = rawget(ns.Doc, "Ago"), CostStale = rawget(ns.Plan, "CostStale") }
	local mats = { [KNOWN] = { { ORE, 33 }, { BAR, 10 } } }
	ns.Calc.Materials = function(spell) return mats[spell] or {} end
	ns.Calc.Unit = function() return 100, "ah" end
	ns.Calc.STALE = 86400
	ns.Doc.Ago = function(at) return math.floor((time() - at) / 86400 + 0.5) .. " days ago" end
	ns.Plan.RouteStale = function() return nil, {} end
	ns.Plan.StaleAge = function() return nil end
	ns.Plan.CostStale = function() return nil end
	ns.Plan.Goal = function() return "cost" end
	ns.Plan.AltMats = function() return true end
	local have = { mine = 0, bags = 0, bank = 0, mail = 0, alts = { { name = "Barnacle", count = 4 } }, altTotal = 4 }
	ns.Store = { Count = function() return have end }
	local now = { kind = "craft", spell = KNOWN, from = 12, to = 20, count = 1, cost = 900, complete = true, alts = {},
		perPoint = 250, why = "gather",
		got = { [ORE] = { held = 0, gather = 33, buy = 0, mail = {} },
			[BAR] = { held = 0, gather = 0, buy = 6, mail = { { name = "Barnacle", n = 4, at = time() - 3 * 86400 } } } } }
	local plan = { target = 75, still = 600, route = { crafts = 1, total = 900, complete = true, steps = { now } } }
	ns.Plan.Peek = function() return plan end
	local picks = {}
	ns.Plan.AlsoGood = function() return picks end
	local function row(d, text)
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then return o end end
	end
	local d = NewDoc()
	Pages.Guide(d, {})
	local point = row(d, "Cost per Skill Point")
	T.eq(point and point.right, "250c", "the Now card: Cost per Skill Point, the amount alone on the right")
	T.ok(Has(d.lines, "Picked because you can gather its Item " .. ORE .. " yourself."), "why this step: gathering")
	local ore = row(d, "Item " .. ORE)
	T.eq(ore and ore.sub, "gather 33", "the ore: gather 33, not bought")
	local bar = row(d, "Item " .. BAR)
	T.ok(bar and bar.sub and bar.sub:find("mail 4 from Barnacle (as of 3 days ago)", 1, true), "the bars: mail 4 from Barnacle, with how old that is")
	T.ok(bar and bar.sub and bar.sub:find("Auction House", 1, true), "and the rest from the Auction House")
	T.ok(bar and bar.sub and not bar.sub:find("Has 4", 1, true), "not also the alt's note")
	T.ok(not Has(d.lines, "Also Good Right Now"), "nothing as good as the step: no Also Good Right Now")
	-- A profit, and recipes as good as the step: said in the goal's word.
	now.perPoint, now.cost = -50, -900
	plan.route.total = -900
	ns.Plan.Goal = function() return "auction" end
	picks = { { spell = 4002, chance = 1, perPoint = -60, rank = -60 } }
	d = NewDoc()
	Pages.Guide(d, {})
	point = row(d, "Rated Profit per Point")
	T.eq(point and point.right, "50c", "a profit: Rated Profit per Point (how the route compares, not the profit a point)")
	T.ok(point and point.sub and point.sub:find("a profit counts for less when a point is less likely", 1, true), "what it counts, under it")
	T.ok(Has(d.lines, "Also Good Right Now"), "Also Good Right Now: one as good")
	local pick = row(d, "Recipe 4002")
	T.eq(pick and pick.right, "60c", "its figure alone on the right")
	T.ok(pick and pick.sub and pick.sub:find("^Rated profit per point"), "in the page's word: Profit")
	-- Fresh alt data: no age said.
	now.got[BAR].mail[1].at = time() - 600
	d = NewDoc()
	Pages.Guide(d, {})
	bar = row(d, "Item " .. BAR)
	T.ok(bar and bar.sub and bar.sub:find("mail 4 from Barnacle", 1, true) and not bar.sub:find("as of", 1, true), "fresh: no age")
	-- The Materials tab: gather on the right, mail under the row, only what is bought priced.
	d = NewDoc()
	Pages.Shopping(d, { shopping = { rows = {
		{ itemID = ORE, need = 33, short = 0, buy = 0, gather = 33, have = have },
		{ itemID = BAR, need = 10, short = 6, buy = 6, cost = 600, have = have, mail = { { name = "Barnacle", n = 4, at = time() - 600 } } },
	}, buyTotal = 600, complete = true } })
	local oreRow, barRow = row(d, "Item " .. ORE), row(d, "Item " .. BAR)
	T.eq(oreRow and oreRow.right, "gather 33", "the ore: gather 33")
	T.eq(barRow and barRow.right, "buy 6  600c", "the bars: buy 6, priced")
	T.ok(Has(d.lines, "mail 4 from Barnacle"), "and mail 4 from Barnacle under it")
	T.ok(Has(d.lines, "To buy: 600c"), "To buy: only what is bought")
	local ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	ns.Plan.Peek, ns.Plan.Goal, ns.Store, ns.Plan.RouteStale, ns.Plan.StaleAge, ns.Calc.Materials, ns.Calc.Unit = saved.Peek, saved.Goal,
		saved.Store, saved.RouteStale, saved.StaleAge, saved.Materials, saved.Unit
	ns.Plan.AltMats, ns.Plan.AlsoGood, ns.Calc.STALE, ns.Doc.Ago, ns.Plan.CostStale = saved.AltMats, saved.AlsoGood, saved.STALE, saved.Ago, saved.CostStale
end)

-- Wording (item 8 of the guide review): one word for money a page; the checklist says how many to buy
-- and where; what is only in the bank is not checked as done; an alt's stock in plain words; the Now
-- card from where its step began; the route picker named for its goal; a recipe's price on Up Next;
-- missing prices said.
T.case("Wording: one word a page, buy 9 · Auction House, in the bank, from the step's start, Route Goal", function()
	S.line, S.skill, S.max, S.linked, S.name = 164, 14, 75, false, "Blacksmithing"
	BAGS = {}
	local ORE, BAR = 2770, 2840
	local saved = { Peek = rawget(ns.Plan, "Peek"), Goal = ns.Plan.Goal, Store = rawget(ns, "Store"), RouteStale = rawget(ns.Plan, "RouteStale"),
		StaleAge = rawget(ns.Plan, "StaleAge"), Materials = rawget(ns.Calc, "Materials"), Unit = rawget(ns.Calc, "Unit"),
		AltMats = rawget(ns.Plan, "AltMats"), AlsoGood = rawget(ns.Plan, "AlsoGood"), CostStale = rawget(ns.Plan, "CostStale"),
		Words = ns.Plan.GOAL_WORDS, Goals = ns.Plan.GOALS }
	ns.Calc.Materials = function(spell) return spell == KNOWN and { { ORE, 3 }, { BAR, 1 } } or {} end
	ns.Calc.Unit = function() return 100, "ah" end
	ns.Plan.RouteStale = function() return nil, {} end
	ns.Plan.StaleAge = function() return nil end
	ns.Plan.CostStale = function() return nil end
	ns.Plan.AlsoGood = function() return {} end
	ns.Plan.AltMats = function() return false end
	ns.Plan.GOALS = { "cost", "auction" }
	ns.Plan.GOAL_WORDS = { cost = "Least Gold", auction = "Sell on the Auction House" }
	local held = {
		[ORE] = { mine = 9, bags = 0, bank = 9, mail = 0, alts = {}, altTotal = 0 },
		[BAR] = { mine = 0, bags = 0, bank = 0, mail = 0, alts = { { name = "Barnacle", count = 4 }, { name = "Mira", count = 3 } }, altTotal = 7 },
	}
	ns.Store = { Count = function(id) return held[id] or { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end }
	-- (A step begun at 10, you at 14: what's left of it runs 14 to 20.)
	local now = { kind = "craft", spell = KNOWN, start = 10, from = 14, to = 20, count = 3, cost = 300, complete = true, alts = {},
		perPoint = 50, got = { [BAR] = { held = 0, gather = 0, buy = 3, mail = {} } } }
	local later = { kind = "craft", spell = RECIPE, from = 20, to = 30, count = 5, cost = -700, complete = true, learn = 250,
		source = "trainer", alts = {} }
	local plan = { target = 75, still = 600, route = { crafts = 8, total = -400, complete = true, steps = { now, later } } }
	ns.Plan.Peek = function() return plan end
	ns.Plan.Goal = function() return "auction" end
	local function row(d, text)
		for _, o in ipairs(d.rows) do if type(o.left) == "string" and o.left:find(text, 1, true) then return o end end
	end
	local picked
	local d = NewDoc()
	function d.Pickers(_, list) picked = list end
	Pages.Guide(d, {})
	-- one word: the route comes out ahead, so Profit, a step that costs a minus
	T.eq(row(d, "Whole Route Profit") and row(d, "Whole Route Profit").right, "400c", "Whole Route Profit")
	local all = row(d, "Profit in All")
	T.eq(all and all.right, "-300c", "a step that costs, on a Profit page: Profit in All -300c")
	T.eq(row(d, "Cost in All"), nil, "never Cost on the same page")
	local each = row(d, "Profit per Craft")
	T.eq(each and each.right, "-100c", "per craft too")
	local point = row(d, "Rated Profit per Point")
	T.eq(point and point.right, "-50c", "and its rated figure a point")
	local nxt = row(d, "2.  Make 5 x Recipe " .. RECIPE)
	T.ok(nxt and nxt.sub and nxt.sub:find("^Profit in all"), "Up Next in the same word")
	T.eq(nxt and nxt.right, "700c", "a profit, no minus")
	-- a recipe's price on Up Next
	T.ok(nxt and nxt.sub and nxt.sub:find("learn it first for 250c", 1, true), "Up Next: learn it first for 250c")
	-- the Now card from the step's own start
	T.ok(Has(d.lines, "Now: Step 1 · Skill 10 to 20"), "the heading says where the step began")
	-- in the bank only: not done, its own mark
	local ore = row(d, "Item " .. ORE)
	T.ok(ore and ore.icon ~= Pages.CHECK and ore.atlas == Pages.WAIT, "in the bank: the waiting mark, not a check")
	T.eq(ore and ore.right, "0 / 9", "none in your bags")
	T.ok(ore and ore.sub and ore.sub:find("9 in the bank", 1, true) and not ore.sub:find("buy", 1, true), "9 in the bank, nothing to buy")
	local title = row(d, "Make 3 x Recipe " .. KNOWN)
	T.eq(title and title.sub, "1 of 3 Ready", "the bank's ore isn't ready: crafting takes it from your bags")
	-- buy 3 · Auction House, and the alts in plain words
	local bar = row(d, "Item " .. BAR)
	T.ok(bar and bar.sub and bar.sub:find("buy 3 · Auction House", 1, true), "buy 3 · Auction House")
	T.ok(bar and bar.sub and bar.sub:find("Barnacle has 4 (mail them) · +3 on your other characters", 1, true),
		"Barnacle has 4 (mail them) · +3 on your other characters (" .. tostring(bar and bar.sub) .. ")")
	T.ok(bar and bar.sub and not bar.sub:find("[", 1, true), "no brackets")
	-- the route picker named for its goal
	local goalPicker = picked and picked[#picked]
	T.eq(goalPicker and goalPicker.label, "Route Goal", "the picker: Route Goal")
	T.eq(goalPicker and goalPicker.values[goalPicker.current], "Sell on the Auction House", "its choice says what it does")
	T.ok(not Has(d.lines, "Prices Missing"), "priced: no Prices Missing")
	local ok, long = RightsShort(d)
	T.ok(ok, "nothing on a right that would wrap (" .. tostring(long) .. ")")
	-- the route costing: Cost everywhere, a profit step with a minus
	plan.route.total = 400
	d = NewDoc()
	Pages.Guide(d, {})
	T.eq(row(d, "Whole Route Cost") and row(d, "Whole Route Cost").right, "400c", "Whole Route Cost")
	nxt = row(d, "2.  Make 5 x Recipe " .. RECIPE)
	T.ok(nxt and nxt.sub and nxt.sub:find("^Cost in all"), "Up Next: Cost in all")
	T.eq(nxt and nxt.right, "-700c", "a profit, on a Cost page: a minus")
	T.eq(row(d, "Profit in All"), nil, "never Profit on the same page")
	-- missing prices: said
	plan.route.complete = false
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "Prices Missing"), "Prices Missing")
	T.eq(d.inks["Prices Missing"], "WARN", "in the warning ink")
	plan.route.complete = true
	-- the dead pages are gone
	T.eq(rawget(Pages, "Route"), nil, "no Pages.Route")
	T.eq(rawget(Pages, "CraftNext"), nil, "no Pages.CraftNext")
	ns.Plan.Peek, ns.Plan.Goal, ns.Store, ns.Plan.RouteStale, ns.Plan.StaleAge, ns.Calc.Materials, ns.Calc.Unit = saved.Peek, saved.Goal,
		saved.Store, saved.RouteStale, saved.StaleAge, saved.Materials, saved.Unit
	ns.Plan.AltMats, ns.Plan.AlsoGood, ns.Plan.CostStale = saved.AltMats, saved.AlsoGood, saved.CostStale
	ns.Plan.GOAL_WORDS, ns.Plan.GOALS = saved.Words, saved.Goals
end)

return T.done()
