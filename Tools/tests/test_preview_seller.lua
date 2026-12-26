-- D14-5 (DDS-14, batch 20261220-222224-812760): one pattern, one seller on every row of the Route page in New Layout
-- (Preview). Buy Pattern, How to Get (its amount and Spent At), the step row, Patterns to N and Other Costs to N all
-- say the amount of the seller the learn row names (RoutePage.SellerFor), and each pattern still to buy is counted
-- once. Shipped data, nothing injected unless a case says so (EGLink.lua RecipeVendorCosts, in Carved Centaur Totem):
-- PATTERNS below. The sellers are the built route's own (RouteData.Build), never a list written here: DDS-15 P2-1, ten
-- patterns had lost Gorhak. The nearest seller comes from the real Where.lua over the real NPC tables (Polestar:
-- both in Desolace, map 1443, 66.2/79.3 and 35.6/92.2); the player is moved with the harness's C_Map stand-in.
-- The owner's choice (2026-12-21): the nearest seller asking more than the cheapest, the page offers both (a picker) and
-- counts the cheapest until the player picks; the nearest the cheapest too, it is shown with no picker.
-- Cases: each pattern near each seller, open and picked; walking away; no spot known (the cheapest, named); no seller
-- placed at all (the lowest, its seller); a step repeated and a tool learning the same pattern (counted once); learned
-- or owned (not counted, no picker); mixed vendors (copper at one, a token at the other: the copper one wins, director
-- decision 2, and the row names it); the data scan (exactly the ten patterns gain a seller); the saved answer and the
-- "Also Costs" / "Also Saves" claim (P3-1) over the real planner.
-- Not here (the lab's scenarios): the real Doc picker and menu pressed, an Auction House offer with such a pattern, and
-- the solved steps compared for every profession and skill.
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
-- luacheck: globals C_Map C_Reputation CreateFrame ALL EVENTS
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
-- (A finished world can be collected, as in test_route_paid: each world's CreateFrame wraps the one before it, and
-- mocks.lua lists every frame in ALL and EVENTS.)
local NewWorld, PlainFrame = RW.World, CreateFrame
ALL = setmetatable({}, { __mode = "v" })
EVENTS = setmetatable({}, { __index = function(t, event)
	t[event] = setmetatable({}, { __mode = "k" })
	return t[event]
end })
function RW.World(o)
	CreateFrame = PlainFrame
	return NewWorld(o)
end
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local GORHAK, MOLKAR = 253139, 253140
local HOOF, HOOF_SPELL = 274491, 1294289       -- (Client.lua: 1294289 is taught by 274491)
local POT, POT_SPELL = 250979, 1251732         -- (Recipes.lua: 1251732 is taught by 250979)
local TOTEM = "Carved Centaur Totem"
-- { pattern, recipe, its profession, Gorhak's amount, Molkar's }. The first ten had only Molkar on the route.
local PATTERNS = {
	{ POT, POT_SPELL, 171, 15, 60 }, { 250985, 1251738, 171, 15, 60 }, { 251390, 1252287, 164, 15, 60 },
	{ 251458, 1252355, 164, 15, 60 }, { 269901, 1286792, 202, 15, 60 }, { 269903, 1286796, 202, 15, 60 },
	{ 249486, 1248460, 333, 60, 15 }, { 252833, 1255074, 165, 60, 15 }, { 253974, 1257412, 197, 60, 15 },
	{ 254682, 12063, 197, 60, 15 }, { HOOF, HOOF_SPELL, 165, 60, 15 },
}
local TEN = 10
local OPEN = "Multiple Sellers - Click to Choose"

local w = RW.World{ line = 165, skill = 150, max = 300 }
local ns, RD = w.ns, w.RD
local MAP_C = C_Map

-- The player: on Desolace (1443) at x, y; on another map (no spot of the sellers' map); or no map API at all.
local function Stand(where)
	if where == "none" then C_Map = nil return end
	C_Map = {
		GetBestMapForUnit = function() return where.map end,
		GetPlayerMapPosition = function() return { GetXY = function() return where.x, where.y end } end,
		GetMapInfo = MAP_C.GetMapInfo,
	}
end
local NEAR_GORHAK = { map = 1443, x = 0.65, y = 0.78 }
local NEAR_MOLKAR = { map = 1443, x = 0.36, y = 0.91 }
local ELSEWHERE = { map = 1454, x = 0.5, y = 0.5 }

-- A pattern's recipe in the built route, and its learn as RoutePlan's LearnOf gives it: that recipe's own sellers and
-- price, the priced seller first.
local function Built(item)
	for _, p in ipairs(PATTERNS) do
		if p[1] == item then return RD.Build(p[3]).recipes[p[2]] end
	end
end
local function Learn(item)
	local r = Built(item)
	local list = { r.priceAt }
	for _, id in ipairs(r.npcs) do if id ~= r.priceAt then list[#list + 1] = id end end
	return { how = r.src, item = r.pattern, npcs = list, fee = r.price, words = r.priceWords }
end

-- fn with t[key] = value, put back after, whatever happens; the guides built again both times.
local function With(t, key, value, fn)
	local was = t[key]
	t[key] = value
	RD.Forget()
	local good, err = pcall(fn)
	t[key] = was
	RD.Forget()
	if not good then error(err, 0) end
end

local function Step(spell, from, to, learn)
	return { spell = spell, from = from, to = to, crafts = 10, sure = true, perPoint = 0, learn = learn,
		perCraft = { mats = {}, cost = 0, exact = true, unpriced = {}, old = {} },
		all = { cost = 0, exact = true, toBuy = 0, need = {}, have = {}, gather = {} } }
end

local function Plan(steps, patterns)
	return { line = 165, skill = 150, cap = 300, target = 300, mode = "buy", solvedAt = 1, steps = steps, visits = {},
		ranks = {}, total = { cost = 0, training = 0, patterns = patterns or 0, unpriced = 0, old = 0, exact = true,
		toSkill = 300, toBuy = 0, unpricedItems = {}, oldItems = {} } }
end

-- The Route page over `plan` with the real Where (o.where: a stand-in instead), New Layout on.
local function Page(plan, o)
	o = o or {}
	local p = { ok = true, state = { mode = "win", line = 165, skill = 150, max = 300, linked = false } }
	LoadGloweyLib(p)
	PG.Load(p, "Locales/Locales.lua")
	PG.Doc(p)
	p.Doc.ItemName = function(id) return "Item " .. id, 1 end
	p.Get = function(k) return ({ newLayout = true, window = "recipes" })[k] end
	p.SpellName = function(id) return "Spell " .. id end
	p.Changed = function() end
	p.Tips = { LineName = function() return "Leatherworking" end }
	p.Calc = { CostText = w.Calc.CostText, Money = function(c) return "g" .. tostring(c) end, Vendor = function() return nil end,
		PriceInfo = function() return nil end, PlanCost = function() return nil, false, "none" end }
	p.Where = o.where or ns.Where
	p.Store = { Count = function(item)
		return { bags = (o.bags and o.bags[item]) or 0, bank = (o.bank and o.bank[item]) or 0, mail = (o.mail and o.mail[item]) or 0 }
	end }
	p.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	for _, name in ipairs({ "RecipeVendorCosts", "CostItems", "CostCurrencies", "CostItemDrops", "CostItemSpenders",
		"VendorFaction", "FactionStart", "RepQuests", "PolestarRep" }) do p[name] = ns[name] end
	PG.Load(p, "RouteGuide.lua")
	local R = PG.Route(p, { [165] = plan })
	-- (o.picks: the sellers' choice as saved, pattern item -> answer.)
	for item, pick in pairs(o.picks or {}) do R.picks[item] = pick end
	PG.Load(p, "WindowPreview.lua")
	PG.Load(p, "RoutePage.lua")
	local pg = { ns = p, RP = p.RoutePage, R = R }
	function pg.Draw()
		local d = PG.NewDoc()
		local ctx = {}
		ctx.redraw = function() d:Begin() pg.RP.Draw(d, ctx, 165) end
		ctx.redraw()
		pg.d, pg.ctx = d, ctx
		return d
	end
	return pg
end

local function Row(d, left, prefix)
	for _, e in ipairs(d.items) do
		if (e.kind == "row" or e.kind == "fold") and e.left and (e.left == left or (prefix and e.left:sub(1, #left) == left)) then return e end
	end
end
local function StepRow(d, st) return Row(d, ("%d-%d  "):format(st.from, st.to), true) end
local function Others(d)
	local out, on = {}, false
	for _, e in ipairs(d.items) do
		if e.kind == "heading" then on = e.text == "Other Costs to 300" elseif on and e.kind == "row" then out[#out + 1] = e end
	end
	return out
end
local function Pickers(d)
	local out = {}
	for _, e in ipairs(d.items) do if e.kind == "picker" then out[#out + 1] = e end end
	return out
end

-- Every row that says what learning `st`'s pattern costs, read off the page with `st` picked.
local function Say(pg, st)
	local d = pg.Draw()
	local row = StepRow(d, st)
	local out = { step = row and row.sub, patterns = Row(d, "Patterns to 300") }
	out.others = Others(d)
	row.onClick()
	d = pg.d
	out.learn = Row(d, "Buy Pattern")
	out.get = Row(d, TOTEM)
	out.spent = Row(d, "Spent At")
	out.pickers = Pickers(d)
	return out
end

-- RoutePage.SellerFor (absent before D14-5: nil, so the rows' own checks still run and show what they say).
local function Seller(pg, learn) return pg.RP.SellerFor and pg.RP.SellerFor(learn) or nil end

-- All six surfaces name `who` (a name, or nil when no place is said) and its `amount`; open: not chosen yet, which the
-- step row and the totals say.
local function Same(tag, s, amount, who, open)
	local words = ("%d %s"):format(amount, TOTEM)
	T.ok(s.learn and s.learn.sub and s.learn.sub:find(words, 1, true) == 1, tag .. ": Buy Pattern says " .. words .. ": " .. tostring(s.learn and s.learn.sub))
	T.eq(s.get and s.get.right, tostring(amount), tag .. ": How to Get " .. amount)
	if who then
		T.ok(s.learn.sub:find(who .. ", ", 1, true) ~= nil, tag .. ": Buy Pattern at " .. who .. ": " .. tostring(s.learn.sub))
		T.ok(s.spent and s.spent.sub and s.spent.sub:find(who, 1, true) == 1, tag .. ": Spent At " .. who .. ": " .. tostring(s.spent and s.spent.sub))
		local at = open and " · Multiple Sellers" or " at " .. who
		T.ok(s.step and s.step:find(words .. at, 1, true) ~= nil, tag .. ": the step row " .. words .. at .. ": " .. tostring(s.step))
	else
		T.ok(s.step and s.step:find(words, 1, true) ~= nil, tag .. ": the step row " .. words .. ": " .. tostring(s.step))
	end
	local total = open and words .. " · Cheapest" or words
	T.eq(s.patterns and s.patterns.sub, total, tag .. ": Patterns to 300")
	T.eq(#s.others, 1, tag .. ": Other Costs to 300: one row")
	T.eq(s.others[1] and s.others[1].left, total, tag .. ": Other Costs to 300")
end

T.case("the built route: each of the ten patterns sold by both, once each, at a vendor; the lowest words 15", function()
	for i = 1, TEN do
		local item = PATTERNS[i][1]
		local r = Built(item)
		T.eq(r and r.pattern, item, item .. ": the recipe's pattern")
		T.eq(table.concat(r.npcs or {}, ","), MOLKAR .. "," .. GORHAK, item .. ": Molkar as before, then Gorhak")
		T.eq(r.src, "vendor", item .. ": a vendor's")
		T.eq(r.priceWords, "15 " .. TOTEM, item .. ": the lowest words")
		T.eq(r.price, nil, item .. ": no gold")
	end
	local r = Built(HOOF)
	T.ok(r.src == "vendor" and r.priceWords == "15 " .. TOTEM, "274491, both sellers before too: as it was")
end)

for _, p in ipairs(PATTERNS) do
	local item, spell, gorhak, molkar = p[1], p[2], p[4], p[5]
	local cheap, dear = "Gorhak", "Molkar"
	if molkar < gorhak then cheap, dear = dear, cheap end
	local ids = { Gorhak = GORHAK, Molkar = MOLKAR }
	local spots = { Gorhak = NEAR_GORHAK, Molkar = NEAR_MOLKAR }

	T.case(("%d near %s, the cheapest too: it is shown, no picker, whatever is saved"):format(item, cheap), function()
		Stand(spots[cheap])
		local learn = Learn(item)
		local st = Step(spell, 150, 165, learn)
		for _, saved in ipairs({ "none", "nearest", "cheapest" }) do
			local pg = Page(Plan({ st }), { picks = saved ~= "none" and { [item] = saved } or nil })
			local s = Say(pg, st)
			Same(item .. " saved " .. saved, s, 15, cheap)
			T.eq(#s.pickers, 0, "no picker")
			T.eq(Seller(pg, learn), ids[cheap], "SellerFor: " .. cheap)
		end
	end)

	T.case(("%d near %s, the dearer: open, 15 at %s; then each pick through the picker"):format(item, dear, cheap), function()
		Stand(spots[dear])
		local learn = Learn(item)
		T.eq(learn.words, "15 " .. TOTEM, "the route's words: the lowest")
		T.eq(learn.fee, nil, "no gold")
		local st = Step(spell, 150, 165, learn)
		local pg = Page(Plan({ st }))
		local s = Say(pg, st)
		Same(item .. " open", s, 15, cheap, true)
		T.eq(#s.pickers, 1, "one picker")
		local pick = s.pickers[1]
		T.eq(pick.label, "Sold By", "its label")
		T.eq(pick.text, OPEN, "its button, open")
		T.eq(table.concat(pick.keys, ","), "cheapest,nearest", "two entries, the cheapest first")
		T.eq(pick.values.cheapest, ("Cheapest: %s, 15 %s"):format(cheap, TOTEM), "the menu's cheapest: seller and price")
		T.eq(pick.values.nearest, ("Nearest (45 More): %s, 60 %s"):format(dear, TOTEM), "the menu's nearest: seller and price")
		pick.onPick("nearest")
		T.eq(pg.R.SellerPick(item), "nearest", "saved as the answer, not the seller")
		s = Say(pg, st)
		Same(item .. " nearest", s, 60, dear)
		T.eq(s.pickers[1] and s.pickers[1].text, "Nearest (45 More)", "the button, short, still there")
		T.eq(Seller(pg, learn), ids[dear], "SellerFor: " .. dear)
		s.pickers[1].onPick("cheapest")
		s = Say(pg, st)
		Same(item .. " cheapest", s, 15, cheap)
		T.eq(s.pickers[1] and s.pickers[1].text, "Cheapest", "the button, short")
		T.eq(Seller(pg, learn), ids[cheap], "SellerFor: " .. cheap)
	end)
end

T.case("\"nearest\" saved and walking: the rows and totals follow the nearest on the next draw, there and back", function()
	local learn = Learn(HOOF)
	local st = Step(HOOF_SPELL, 150, 165, learn)
	local pg = Page(Plan({ st }), { picks = { [HOOF] = "nearest" } })
	Stand(NEAR_GORHAK)
	local s = Say(pg, st)
	Same("near Gorhak", s, 60, "Gorhak")
	T.eq(#s.pickers, 1, "near Gorhak: the picker")
	Stand(NEAR_MOLKAR)
	s = Say(pg, st)
	Same("moved to Molkar", s, 15, "Molkar")
	T.eq(#s.pickers, 0, "at the cheapest: no picker")
	Stand(NEAR_GORHAK)
	s = Say(pg, st)
	Same("back at Gorhak", s, 60, "Gorhak")
	T.eq(s.pickers[1] and s.pickers[1].text, "Nearest (45 More)", "the answer still there")
end)

T.case("no spot known: which is nearer isn't known, so the cheapest, named on every row, and no picker", function()
	for _, here in ipairs({ ELSEWHERE, "none" }) do
		local tag = here == "none" and "no map API" or "on another map"
		Stand(here)
		for _, item in ipairs({ HOOF, POT }) do
			for _, turned in ipairs({ false, true }) do
				local learn = Learn(item)
				-- (The route's own list, and the same turned round: the order never decides.)
				if turned then
					local back = {}
					for i = #learn.npcs, 1, -1 do back[#back + 1] = learn.npcs[i] end
					learn.npcs = back
				end
				local st = Step(item == HOOF and HOOF_SPELL or POT_SPELL, 150, 165, learn)
				local pg = Page(Plan({ st }), { picks = { [item] = "nearest" } })
				local s = Say(pg, st)
				local who = item == HOOF and "Molkar" or "Gorhak"
				Same(tag .. ", " .. item, s, 15, who)
				T.eq(#s.pickers, 0, tag .. ": no picker")
				T.eq(Seller(pg, learn), item == HOOF and MOLKAR or GORHAK, tag .. ", sellers " .. table.concat(learn.npcs, ",") .. ": " .. who)
			end
		end
	end
end)

T.case("Where.NearestTied: the nearest alone with a spot, all of them without one, none of the other side", function()
	local W = ns.Where
	Stand(NEAR_GORHAK)
	local at = W.NearestTied({ MOLKAR, GORHAK })
	T.eq(#at, 1, "one nearest")
	T.eq(at[1].rec, GORHAK, "Gorhak")
	T.eq((select(3, W.Nearest({ MOLKAR, GORHAK }))), GORHAK, "Where.Nearest: the same")
	Stand(ELSEWHERE)
	at = W.NearestTied({ MOLKAR, GORHAK })
	T.eq(#at, 2, "elsewhere: both")
	T.eq(at[1].rec, GORHAK, "Where.Nearest's own first (same zone, by name)")
	T.eq((select(3, W.Nearest({ MOLKAR, GORHAK }))), GORHAK, "Where.Nearest: as before")
	T.eq(#W.NearestTied({ 3004 }), 0, "a Horde trainer, for the Alliance: none")
	T.eq(#W.NearestTied({}), 0, "an empty list: none")
	T.eq(#W.NearestTied(nil), 0, "no list: none")
end)

T.case("no seller placed (no Where answer): the lowest amount's seller, the same on every row and the totals", function()
	Stand(NEAR_GORHAK)
	local where = setmetatable({ Nearest = function() return nil end, NearestTied = function() return {} end, Npc = function() return nil end },
		{ __index = ns.Where })
	local learn = Learn(HOOF)
	local st = Step(HOOF_SPELL, 150, 165, learn)
	local pg = Page(Plan({ st }), { where = where })
	local s = Say(pg, st)
	Same("unplaced", s, 15, nil)
	T.eq(s.spent, nil, "no place to say")
	T.eq(#s.pickers, 0, "no picker")
	T.eq(Seller(pg, learn), MOLKAR, "SellerFor: Molkar (15, the lowest)")
end)

T.case("each obligation once: a repeated step and a tool learning the same pattern; two patterns sum at their own sellers", function()
	Stand(NEAR_GORHAK)
	local hoof = Learn(HOOF)
	local a = Step(HOOF_SPELL, 150, 160, hoof)
	local b = Step(POT_SPELL, 160, 170, Learn(POT))
	local again = Step(HOOF_SPELL, 170, 180, hoof)
	again.tools = { { kind = "make", item = 1, spell = HOOF_SPELL, learn = hoof, mats = {} } }
	local plan = Plan({ a, b, again })
	local pg = Page(plan)
	local tot = pg.RP.OtherTotals(plan, PG.NewDoc())
	T.eq(#tot, 1, "one currency")
	T.eq(tot[1] and tot[1].amount, 30, "open: 15 (274491 at Molkar) + 15 (250979 at Gorhak), each once")
	T.eq(tot[1] and #tot[1].spells, 2, "two patterns")
	local d = pg.Draw()
	T.eq(Row(d, "Patterns to 300").sub, "30 " .. TOTEM .. " · Cheapest", "Patterns to 300: 30, one still open")
	T.eq(Others(d)[1] and Others(d)[1].left, "30 " .. TOTEM .. " · Cheapest", "Other Costs to 300: the same")
	pg.R.SetSellerPick(HOOF, "nearest")
	tot = pg.RP.OtherTotals(plan, PG.NewDoc())
	T.eq(tot[1] and tot[1].amount, 75, "nearest: 60 (274491 at Gorhak) + 15 (250979 at Gorhak), each once")
	d = pg.Draw()
	T.eq(Row(d, "Patterns to 300").sub, "75 " .. TOTEM, "Patterns to 300: 75")
	local o = Others(d)
	T.eq(o[1] and o[1].left, "75 " .. TOTEM, "Other Costs to 300: 75")
	T.eq(o[1] and o[1].sub, "Spell " .. HOOF_SPELL .. ", Spell " .. POT_SPELL, "each recipe named once")
	local r = StepRow(d, again)
	T.ok(r and not r.sub:find("Buy Pattern", 1, true), "the repeated step asks no second purchase: " .. tostring(r and r.sub))
end)

T.case("learned or owned: not counted; the other pattern still is, at its own seller", function()
	Stand(NEAR_GORHAK)
	local a = Step(HOOF_SPELL, 150, 160, Learn(HOOF))
	local b = Step(POT_SPELL, 160, 170, Learn(POT))
	local plan = Plan({ a, b })
	w.known[HOOF_SPELL] = true
	local tot = Page(plan).RP.OtherTotals(plan, PG.NewDoc())
	T.eq(tot[1] and tot[1].amount, 15, "274491 learned: only 250979's 15 at Gorhak")
	T.eq(tot[1] and tot[1].open, nil, "and nothing left to choose")
	w.known[HOOF_SPELL] = nil
	tot = Page(plan, { bags = { [POT] = 1 } }).RP.OtherTotals(plan, PG.NewDoc())
	T.eq(tot[1] and tot[1].amount, 15, "250979 in the bags: only 274491, open: 15 at Molkar")
	T.eq(tot[1] and tot[1].open, true, "said as open")
	tot = Page(plan, { bags = { [POT] = 1 }, picks = { [HOOF] = "nearest" } }).RP.OtherTotals(plan, PG.NewDoc())
	T.eq(tot[1] and tot[1].amount, 60, "the same, nearest picked: 60 at Gorhak")
	local pg = Page(plan, { bags = { [HOOF] = 1, [POT] = 1 } })
	T.eq(#pg.RP.OtherTotals(plan, PG.NewDoc()), 0, "both owned: nothing counted")
	local d = pg.Draw()
	T.eq(Row(d, "Patterns to 300"), nil, "no Patterns to 300 row")
	T.eq(#Others(d), 0, "no Other Costs to 300")
	-- (The card's learn row for a pattern in the bags: Learn Pattern, no price. The step list's own words for an owned
	-- pattern are as before this change, apart: reported, not part of D14-5.)
	local learn = Row(d, "Learn Pattern")
	T.ok(learn ~= nil and not (learn.sub or ""):find(TOTEM, 1, true), "the card: Learn Pattern, no totems: " .. tostring(learn and learn.sub))
	T.eq(Row(d, "Buy Pattern"), nil, "no Buy Pattern row on the card")
	-- (Nothing to choose for a pattern the character has or needs no more: bags, bank, mail, learned.)
	local one = Plan({ a })
	for _, where in ipairs({ "bags", "bank", "mail", "learned" }) do
		if where == "learned" then w.known[HOOF_SPELL] = true end
		d = Page(one, { [where] = { [HOOF] = 1 } }).Draw()
		w.known[HOOF_SPELL] = nil
		T.eq(#Pickers(d), 0, where .. ": no picker")
		T.eq(Row(d, "Patterns to 300"), nil, where .. ": no Patterns to 300 row")
		T.ok(not d:Has("Multiple Sellers"), where .. ": no open mark")
	end
end)

T.case("a tool's pattern: its picker on the card; a later step's in its ledger; the current step's once", function()
	Stand(NEAR_GORHAK)
	local tool = Step(POT_SPELL, 150, 165, nil)
	tool.tools = { { kind = "make", item = 1, spell = HOOF_SPELL, learn = Learn(HOOF), mats = {} } }
	local d = Page(Plan({ tool })).Draw()
	T.eq(#Pickers(d), 1, "the tool's pattern: one picker")
	T.eq(Pickers(d)[1] and Pickers(d)[1].text, OPEN, "open")
	T.eq(Others(d)[1] and Others(d)[1].left, "15 " .. TOTEM .. " · Cheapest", "counted at the cheapest")

	local now = Step(HOOF_SPELL, 150, 160, Learn(HOOF))
	local later = Step(PATTERNS[8][2], 160, 170, Learn(PATTERNS[8][1]))
	local plan = Plan({ now, later })
	-- (The page alone: the later step pressed, its ledger is under its row.)
	local pg = Page(plan)
	T.eq(#Pickers(pg.Draw()), 1, "the card's alone")
	StepRow(pg.d, now).onClick()
	T.eq(#Pickers(pg.d), 1, "the current step pressed: still the card's alone")
	StepRow(pg.d, later).onClick()
	T.eq(#Pickers(pg.d), 2, "the later step pressed: its own too")
	Pickers(pg.d)[2].onPick("nearest")
	T.eq(pg.R.SellerPick(PATTERNS[8][1]), "nearest", "the second is the later step's pattern")
	T.eq(pg.R.SellerPick(HOOF), nil, "the current step's still open: one answer a pattern")
	-- (The expanded window: the ledger in the detail column beside the card.)
	pg = Page(plan)
	pg.ns.Window = { Mode = function() return "expanded" end, Showing = function(tab) return tab == "route" end }
	pg.ns.Pages = { MissingDetail = function() end, Cost = function() end }
	pg.Draw()
	local side = PG.NewDoc()
	pg.RP.Detail(side)
	T.ok(Row(side, "Buy Pattern") ~= nil, "beside: the current step's ledger")
	T.eq(#Pickers(pg.d) + #Pickers(side), 1, "one picker, on the card")
	StepRow(pg.d, later).onClick()
	side = PG.NewDoc()
	pg.RP.Detail(side)
	T.eq(#Pickers(side), 1, "the later step beside: its own")
end)

T.case("sellers of other kinds (texts and a third seller injected, put back after): what is offered, what never is", function()
	-- (Dala Fairmaw 256629, another zone; Tepa 3004, the Horde's.)
	local DALA, TEPA = 256629, 3004
	local function Try(tag, here, texts, who, extra, cheap)
		With(ns.RecipeVendorCosts, HOOF, texts, function()
			Stand(here)
			local learn = { how = "vendor", item = HOOF, npcs = { MOLKAR, DALA, TEPA, GORHAK }, words = "tokens" }
			local pg = Page(Plan({}))
			T.eq(Seller(pg, learn), who, tag .. ": SellerFor")
			local c = pg.RP.Choice(learn)
			T.eq(c and c.extra, extra, tag .. ": how many more")
			T.eq(c and c.cheap, cheap, tag .. ": the cheapest")
		end)
	end
	local G, M = "60 " .. TOTEM, "15 " .. TOTEM
	Try("15, 40, 60", NEAR_GORHAK, { [GORHAK] = G, [DALA] = "40 " .. TOTEM, [MOLKAR] = M }, MOLKAR, 45, MOLKAR)
	Try("the cheapest in another zone", NEAR_GORHAK, { [GORHAK] = G, [DALA] = "10 " .. TOTEM, [MOLKAR] = M }, DALA, 50, DALA)
	Try("two as cheap: the nearer", NEAR_GORHAK, { [GORHAK] = G, [DALA] = M, [MOLKAR] = M }, MOLKAR, 45, MOLKAR)
	Try("equal prices", NEAR_GORHAK, { [GORHAK] = G, [MOLKAR] = G }, GORHAK, nil, nil)
	Try("one more", NEAR_GORHAK, { [GORHAK] = "16 " .. TOTEM, [MOLKAR] = M }, MOLKAR, 1, MOLKAR)
	Try("two currencies, near Gorhak", NEAR_GORHAK, { [GORHAK] = G, [MOLKAR] = "5 Deadwood Tribal Beads" }, GORHAK, nil, nil)
	Try("two currencies, near Molkar", NEAR_MOLKAR, { [GORHAK] = G, [MOLKAR] = "5 Deadwood Tribal Beads" }, MOLKAR, nil, nil)
	Try("Molkar with no price, near him", NEAR_MOLKAR, { [GORHAK] = G }, GORHAK, nil, nil)
	Try("the nearest's text not an amount", NEAR_GORHAK, { [GORHAK] = "Some Tokens", [MOLKAR] = M }, GORHAK, nil, nil)
	Try("the other side's cheapest", NEAR_GORHAK, { [GORHAK] = G, [TEPA] = "1 " .. TOTEM, [MOLKAR] = M }, MOLKAR, 45, MOLKAR)
end)

T.case("While There reads the town of the seller the row names; a gold pattern's as before", function()
	-- (What the page hands X.Trip; X.Trip itself is the next case: Gorhak and Molkar stand 33 apart, X.TOWN is 8.)
	Stand(NEAR_GORHAK)
	local learn = Learn(HOOF)
	local st = Step(HOOF_SPELL, 150, 160, learn)
	local gold = { how = "vendor", item = 1, npcs = learn.npcs, fee = 100 }
	for _, c in ipairs({ { nil, learn, MOLKAR }, { "nearest", learn, GORHAK }, { "cheapest", learn, MOLKAR }, { nil, gold, nil } }) do
		st.learn = c[2]
		local plan = Plan({ st })
		local pg = Page(plan, { picks = { [HOOF] = c[1] } })
		local calls, seller = 0, nil
		pg.R.Kept = function() return { plan = plan, ctx = { guide = {} } } end
		pg.ns.RouteExtras = { Trip = function(_, _, _, _, _, _, who) calls, seller = calls + 1, who return nil end }
		pg.Draw()
		T.eq(calls, 1, "the town asked for once")
		T.eq(seller, c[3], tostring(c[1]) .. ", " .. (c[2] == gold and "gold" or "tokens") .. ": the seller")
	end
end)

T.case("While There lists a later token pattern only in the town of the seller its own row names; a gold one in both", function()
	-- (The page with the real RouteExtras.lua in its own world. MYSTIC: 252833, Gorhak 60, Molkar 15. The gold pattern,
	-- sold by both, is on the lowest other recipe of the built route. force: the sellers' own map, where nearest differs.)
	local MYSTIC, MYSTIC_SPELL = PATTERNS[8][1], PATTERNS[8][2]
	local guide, goldSpell = RD.Build(165), nil
	for id in pairs(guide.recipes) do
		if id ~= HOOF_SPELL and id ~= MYSTIC_SPELL and (not goldSpell or id < goldSpell) then goldSpell = id end
	end
	local st = Step(HOOF_SPELL, 150, 160, Learn(HOOF))
	local later = Step(MYSTIC_SPELL, 160, 170, Learn(MYSTIC))
	local gold = Step(goldSpell, 170, 180, { how = "vendor", item = 1, npcs = { MOLKAR, GORHAK }, fee = 100 })
	local plan = Plan({ st, later, gold })
	local pg = Page(plan)
	PG.Load(pg.ns, "RouteExtras.lua")
	local X = pg.ns.RouteExtras
	local function Buys(tag, at, x, want, force)
		local trip = X.Trip(plan, st, guide, {}, 60, force, at)
		T.eq(trip and trip.at.x, x, tag .. ": the town")
		local got = {}
		for _, it in ipairs(trip and trip.buy or {}) do got[#got + 1] = it.spell end
		T.eq(table.concat(got, ","), want, tag .. ": the patterns listed")
		T.eq(trip and trip.gold, 100, tag .. ": the gold pattern's fee alone")
	end
	local both, one = MYSTIC_SPELL .. "," .. goldSpell, tostring(goldSpell)
	Stand(NEAR_GORHAK)
	Buys("open, Gorhak's town", GORHAK, 66.2, one, true)
	Buys("open, Molkar's town", MOLKAR, 35.6, both, true)
	pg.R.SetSellerPick(MYSTIC, "nearest")
	T.eq(Seller(pg, later.learn), GORHAK, "nearest: its row names Gorhak")
	Buys("nearest, Gorhak's town", GORHAK, 66.2, both, true)
	Buys("nearest, Molkar's town", MOLKAR, 35.6, one, true)
	Stand(NEAR_MOLKAR)
	Buys("nearest, walked to Molkar, his town", MOLKAR, 35.6, both, true)
	Buys("nearest, walked to Molkar, Gorhak's town", GORHAK, 66.2, one, true)
	-- (On another map: which is nearer isn't known, so the cheapest, whatever is saved.)
	Stand(ELSEWHERE)
	Buys("elsewhere, Gorhak's town", GORHAK, 66.2, one)
	Buys("elsewhere, Molkar's town", MOLKAR, 35.6, both)
	Buys("no seller named: Where.Nearest's, as before", nil, 66.2, one)

	-- (The rows as the player reads them: the current step's pattern at Molkar, then one at Gorhak.)
	local function There(current)
		local p = Plan({ current, later })
		local page = Page(p)
		PG.Load(page.ns, "RouteExtras.lua")
		page.R.Kept = function() return { plan = p, ctx = { guide = guide } } end
		local on
		for _, e in ipairs(page.Draw().items) do
			if e.left == "While There" then on = true elseif on and e.left == "Buy Pattern" then return e.sub end
		end
		return on and "While There alone" or nil
	end
	T.eq(There(st), "Spell " .. MYSTIC_SPELL, "at Molkar for 274491: 252833 listed")
	T.eq(There(Step(POT_SPELL, 150, 160, Learn(POT))), nil, "at Gorhak for 250979: nothing listed, no While There")
end)

T.case("mixed vendors: copper at one seller, a token at the other: the copper one wins and every row names it", function()
	-- (Test-only: Molkar's 274491 text made "7000 copper" for this case, restored after. Shipped data has no pattern
	-- with both a copper text and a token text; this is the rule itself, as test_preview_data's R2-g.)
	local costs = ns.RecipeVendorCosts[HOOF]
	local saved = costs[MOLKAR]
	costs[MOLKAR] = "7000 copper"
	RD.Forget()
	local ok, err = pcall(function()
		for _, here in ipairs({ NEAR_GORHAK, NEAR_MOLKAR }) do
			Stand(here)
			local learn = Learn(HOOF)
			T.ok(type(learn.fee) == "number" and learn.fee > 0, "PatternPrice: gold (the copper alternative wins)")
			T.eq(learn.words, nil, "no token words")
			local st = Step(HOOF_SPELL, 150, 165, learn)
			local pg = Page(Plan({ st }, learn.fee))
			local s = Say(pg, st)
			T.eq(s.learn and s.learn.right, "g" .. learn.fee, "Buy Pattern: the gold price")
			T.ok(s.learn and s.learn.sub and s.learn.sub:find("Molkar, ", 1, true) == 1, "Buy Pattern at Molkar, never at the token seller: " .. tostring(s.learn and s.learn.sub))
			T.ok(not s.learn.sub:find(TOTEM, 1, true), "no totems on the row")
			T.eq(s.get, nil, "no How to Get for a gold pattern")
			T.eq(#s.others, 0, "no Other Costs")
			T.eq(s.patterns and s.patterns.right, "g" .. learn.fee, "Patterns to 300: the gold")
			T.ok(s.patterns and not (s.patterns.sub or ""):find(TOTEM, 1, true), "no totems in Patterns to 300")
			T.eq(Seller(pg, learn), MOLKAR, "SellerFor: Molkar, the copper seller, wherever the player stands")
			T.eq(#s.pickers, 0, "no picker for a gold pattern")
		end
	end)
	costs[MOLKAR] = saved
	RD.Forget()
	if not ok then error(err, 0) end
end)

T.case("a trainer and a one-seller pattern: the seller is the nearest, as before", function()
	Stand(NEAR_GORHAK)
	local pg = Page(Plan({}))
	local one = { how = "vendor", item = 254134, npcs = { 256629 } }
	T.eq(Seller(pg, one), 256629, "254134: Dala, its only seller")
	local trainer = { how = "trainer", fee = 100, npcs = { GORHAK, MOLKAR } }
	T.eq(Seller(pg, trainer), GORHAK, "a trainer list: Npc's nearest")
	T.eq(Seller(pg, { how = "vendor", item = HOOF }), nil, "no sellers: nil")
	for _, learn in ipairs({ one, trainer }) do T.eq(pg.RP.Choice(learn), nil, "no choice") end
end)

-- ---------------------------------------------------------------------------------------------
-- The data: which patterns gain a seller, and which never do
-- ---------------------------------------------------------------------------------------------

T.case("every profession, both sides: exactly the ten patterns' sellers change, and only the six dearer ones' words", function()
	-- (Before: the same world with every seller row of Corrections.lua taken out, its other rows kept.)
	local all, before = ns.CorrectionSources, {}
	for item, fix in pairs(all) do
		local add
		for _, s in ipairs(fix.add or {}) do
			if s[1] ~= "v" then add = add or {} add[#add + 1] = s end
		end
		before[item] = { remove = fix.remove, add = add }
	end
	local ten = {}
	for i = 1, TEN do ten[PATTERNS[i][1]] = PATTERNS[i] end
	local function Rest(r)
		return table.concat({ tostring(r.src), tostring(r.step), tostring(r.price), tostring(r.priceAt), tostring(r.limited),
			tostring(r.faction), tostring(r.standing), tostring(r.fee), tostring(r.learn), tostring(r.pattern) }, "|")
	end
	local lines = {}
	for line in pairs(RW.NAME) do lines[#lines + 1] = line end
	table.sort(lines)
	local function Scan(s)
		w.side = s
		local changed, read = {}, 0
		for _, line in ipairs(lines) do
			local old
			With(ns, "CorrectionSources", before, function() old = RD.Build(line) end)
			local new = RD.Build(line)
			-- (Both lists, each way: a recipe only one of them has is an error, never skipped.)
			local was, now = old and old.recipes or {}, new and new.recipes or {}
			for spell in pairs(was) do
				if not now[spell] then error(s .. " " .. line .. " " .. spell .. ": gone from the new build", 0) end
			end
			for spell, r in pairs(now) do
				local o = was[spell]
				read = read + 1
				if not o or Rest(o) ~= Rest(r) then error(s .. " " .. spell .. ": " .. Rest(r) .. " was " .. (o and Rest(o) or "missing"), 0) end
				local p = ten[r.pattern]
				if table.concat(o.npcs or {}, ",") ~= table.concat(r.npcs or {}, ",") then
					changed[#changed + 1] = r.pattern
					T.ok(p ~= nil, s .. " " .. tostring(r.pattern) .. ": sellers changed, one of the ten")
				end
				if o.priceWords ~= r.priceWords then
					T.ok(p and p[5] == 60, s .. " " .. tostring(r.pattern) .. ": words changed, one of the six")
					T.eq(tostring(o.priceWords) .. " > " .. tostring(r.priceWords), "60 " .. TOTEM .. " > 15 " .. TOTEM, s .. " " .. r.pattern .. ": the words")
				end
			end
		end
		T.eq(#changed, TEN, s .. ": ten patterns changed")
		T.ok(read > 500, s .. ": recipes read: " .. read)
	end
	-- (The side put back whatever a check says, as With does.)
	local side = w.side
	local good, err = pcall(function() for _, s in ipairs({ "A", "H" }) do Scan(s) end end)
	w.side = side
	RD.Forget()
	if not good then error(err, 0) end
end)

T.case("missing or other seller rows: never added, never a 0", function()
	local function Sellers(tag, npcs, words)
		local r = Built(POT)
		T.eq(table.concat(r.npcs or {}, ","), npcs, tag .. ": the sellers")
		T.eq(r.priceWords, words, tag .. ": the words")
		T.eq(r.price, nil, tag .. ": no gold")
	end
	local costs, dear, low = ns.RecipeVendorCosts, "60 " .. TOTEM, "15 " .. TOTEM
	With(ns, "CorrectionSources", nil, function() Sellers("no corrections", tostring(MOLKAR), dear) end)
	With(ns, "CorrectionSources", {}, function() Sellers("empty corrections", tostring(MOLKAR), dear) end)
	With(costs, POT, { [MOLKAR] = dear }, function() Sellers("Gorhak's price gone", tostring(MOLKAR), dear) end)
	With(costs, POT, { [MOLKAR] = dear, [GORHAK] = "500 copper" }, function() Sellers("Gorhak in copper", tostring(MOLKAR), dear) end)
	With(costs, POT, { [MOLKAR] = dear, [3004] = "1 " .. TOTEM }, function()
		With(ns.CorrectionSources, POT, { add = { { "v", 3004 } } }, function() Sellers("the other side's", tostring(MOLKAR), dear) end)
	end)
	With(ns.Sellers, POT, { MOLKAR, GORHAK }, function() Sellers("in both tables", MOLKAR .. "," .. GORHAK, low) end)
	Sellers("put back", MOLKAR .. "," .. GORHAK, low)
	local function Taught(line, item)
		for _, r in pairs(RD.Build(line).recipes) do if r.pattern == item then return r end end
	end
	T.eq(Taught(333, 249489).src, "quest", "249489: a quest's, as before")
	T.eq(Taught(164, 17051).src, "reputation", "17051 (Lokhtos): a reputation's, as before")
end)

T.case("Barkskin Burrow: its name from the data while the game gives none; the game's own wins", function()
	local was = C_Reputation
	local ok, err = pcall(function()
		C_Reputation = { GetFactionDataByID = function() return nil end }
		local name, standing = ns.Where.Faction(2747)
		T.eq(name, "Barkskin Burrow", "no answer: the data's name")
		T.eq(standing, nil, "no standing said")
		C_Reputation = { GetFactionDataByID = function() return { name = "The Game's", reaction = 3 } end }
		name, standing = ns.Where.Faction(2747)
		T.eq(name, "The Game's", "the game's name")
		T.eq(standing, 3, "and standing")
	end)
	C_Reputation = was
	if not ok then error(err, 0) end
end)

-- ---------------------------------------------------------------------------------------------
-- The real planner (last: each new world takes the harness's globals over)
-- ---------------------------------------------------------------------------------------------

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end

T.case("the answer saved per character: kept after a reload, open on a second one; an unknown value is open", function()
	local R = w.Route
	local drawn = w.changed
	T.eq(R.SellerPick(HOOF), nil, "nothing saved: open")
	R.SetSellerPick(HOOF, "nearest")
	T.eq(R.SellerPick(HOOF), "nearest", "saved")
	T.eq(w.char.sellerPick[HOOF], "nearest", "on the character, the answer and not the seller")
	T.eq(R.SellerPick(POT), nil, "another pattern: its own answer")
	T.eq(w.changed, drawn + 1, "the pages drawn again once")
	R.SetSellerPick(HOOF, "dearest")
	R.SetSellerPick(HOOF, nil)
	R.SetSellerPick("x", "nearest")
	T.eq(R.SellerPick(HOOF), "nearest", "a value not known, or none: nothing written")
	T.eq(w.char.sellerPick.x, nil, "no pattern: nothing written")
	T.eq(w.changed, drawn + 1, "and nothing drawn")
	local saved = Copy(w.char)
	local two = RW.World{ line = 165, skill = 150, max = 300 }
	T.eq(two.Route.SellerPick(HOOF), nil, "a second character: open")
	for k, v in pairs(saved) do two.char[k] = v end
	T.eq(two.Route.SellerPick(HOOF), "nearest", "the first one loaded again: kept")
	two.char.sellerPick = { [HOOF] = "banana" }
	T.eq(two.Route.SellerPick(HOOF), nil, "a value not known: open")
	two.char.sellerPick = 5
	T.eq(two.Route.SellerPick(HOOF), nil, "not a table: open, no error")
	two.Route.SetSellerPick(HOOF, "cheapest")
	T.eq(two.Route.SellerPick(HOOF), "cheapest", "and saved over")
end)

-- test_route_savings_bound's way to a route with a cheaper one beside it: Leatherworking 1, solved at one set of prices
-- and again at another; then one recipe only one of them uses is given 274491's own sellers and words, from the built route
-- (after the solve: no prices make the solver differ by it below 75).
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * 100) % 7))) end
local function Solved(price, save)
	local v = RW.World{ line = 165, skill = 1, max = 75, side = "A", level = 60, professions = { { 165, 1, 75 }, { 393, 300, 300 } } }
	v.settings.routeGather = false
	for _, data in pairs(v.ns.Recipes) do
		if data[1] == 165 then
			for i = 1, #data[3], 2 do v.price[data[3][i]] = price(data[3][i]) end
		end
	end
	for k, x in pairs(save or {}) do v.char[k] = Copy(x) end
	v.Route.Forget("test")
	return v, v.Route.Solve(165)
end
for _, which in ipairs({ "alt", "shown" }) do
	T.case("the claim, only the " .. (which == "alt" and "cheaper" or "shown") .. " route buying the pattern: the rows' seller's amount", function()
		Stand(NEAR_GORHAK)
		local v, plan = Solved(Moved, (Solved(Spread)).char)
		local alt = plan and plan.others and plan.others.alt
		T.ok(alt, "a cheaper route beside the shown one")
		local shown, other, ors = {}, {}, {}
		for _, st in ipairs(plan.steps) do
			if st.spell then shown[st.spell] = true end
			for _, id in ipairs(st.ors or {}) do ors[id] = true end
		end
		for _, st in ipairs(alt.steps) do
			if st.spell then other[st.spell] = true end
			for _, id in ipairs(st.ors or {}) do ors[id] = true end
		end
		local spell
		for id in pairs(which == "alt" and other or shown) do
			if not (which == "alt" and shown or other)[id] and not ors[id] and (not spell or id < spell) then spell = id end
		end
		T.ok(spell, "a recipe only that route uses")
		local recipes = v.RD.Build(165).recipes
		local r, hoof = recipes[spell], recipes[HOOF_SPELL]
		T.ok(hoof.pattern == HOOF and hoof.priceWords == "15 " .. TOTEM, "274491 on the built route")
		r.src, r.fee, r.fees, r.price, r.priceAt = "vendor", nil, nil, nil, nil
		r.pattern, r.npcs, r.priceWords = hoof.pattern, hoof.npcs, hoof.priceWords
		v.ns.Store.version = v.ns.Store.version + 1
		v.Route.Get(165)
		v.Updates(100000)
		plan = v.Route.Get(165)
		PG.Doc(v.ns)
		v.ns.Tips = { LineName = function() return "Profession" end }
		v.ns.Calc.Money = function(c) return "<" .. tostring(c) .. ">" end
		PG.Load(v.ns, "RoutePage.lua")
		local function Claim()
			local d = PG.NewDoc()
			v.ns.RoutePage.Draw(d, { redraw = function() end }, 165)
			local row = Row(d, "Cheaper Route Saves", true)
			return row and row.sub, row and row.right
		end
		local word = which == "alt" and "Also Costs " or "Also Saves "
		local route = which == "alt" and plan.others.alt or plan
		local sub, gold = Claim()
		T.eq(sub, word .. "15 " .. TOTEM .. " · Cheapest", "open: the cheapest, said so")
		-- (The proof of the claim's own seller: before, it printed the lowest words, 15, whatever the rows said.)
		v.Route.SetSellerPick(HOOF, "nearest")
		local near, same = Claim()
		T.eq(near, word .. "60 " .. TOTEM, "nearest saved, near Gorhak: 60")
		T.eq(same, gold, "the gold saving as it was")
		T.eq(v.Route.Get(165), plan, "the plan kept: no new solve for an answer")
		-- (By name. Both routes also buy 252833 for its recipe 1255074, not chosen yet: 15 at Molkar. The claim leaves it
		-- out, as both do; each route's own total has it. Leatherworking's token patterns in totems are these two alone,
		-- EGLink.lua costs. Each pattern's own amount: the total of a route of that pattern alone.)
		local MYSTIC_SPELL = PATTERNS[8][2]
		local function Totems(p)
			for _, e in ipairs(v.ns.RoutePage.OtherTotals(p, PG.NewDoc())) do if e.key == TOTEM then return e end end
			return { amount = 0, spells = {} }
		end
		local function Named(p)
			local learns, names, sum = {}, {}, 0
			for _, st in ipairs(p.steps) do
				if st.learn and st.spell then learns[st.spell] = st.learn end
				for _, need in ipairs(st.tools or {}) do if need.learn and need.spell then learns[need.spell] = need.learn end end
			end
			local e = Totems(p)
			for _, id in ipairs(e.spells) do
				local own = Totems({ steps = { { spell = id, learn = learns[id] } } }).amount
				names[#names + 1], sum = id .. "=" .. own, sum + own
			end
			table.sort(names)
			return table.concat(names, " "), e.amount, sum
		end
		local two = { spell .. "=60", MYSTIC_SPELL .. "=15" }
		table.sort(two)
		local names, amount, sum = Named(route)
		T.eq(names, table.concat(two, " "), "that route's total, by recipe: the moved one's 60 and 252833's 15, each once")
		T.eq(amount, sum, "that route's total: the sum of " .. names)
		T.eq(amount, 75, "that route's total: 60 + 15, from " .. names)
		names, amount = Named(route == plan and plan.others.alt or plan)
		T.eq(names, MYSTIC_SPELL .. "=15", "the other route: 252833 alone, so the claim leaves it out")
		T.eq(amount, 15, "the other route's total: 15, from " .. names)
		v.Route.SetSellerPick(HOOF, "cheapest")
		T.eq((Claim()), word .. "15 " .. TOTEM, "cheapest saved: 15, nothing open")
		v.Route.SetSellerPick(HOOF, "nearest")
		Stand(NEAR_MOLKAR)
		T.eq((Claim()), word .. "15 " .. TOTEM, "walked to Molkar: 15 on the next draw")
	end)
end

C_Map = MAP_C
return T.done()
