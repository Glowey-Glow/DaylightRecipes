-- Routes redesign phase 7 (2026-12-16, invariant I7; DESIGN 2.4, 7 step 4; owner answer 3): queue entries
-- of a profession the character no longer has (Character.lua's live list) stay in the queue but apart:
-- the Queue tab lists them under "Unlearned Professions", grayed, with their own Clear; the buy lists
-- (Shop.List, the strips, the bag marks, the Gathering page's queue materials: Queue.Needs/NeedsByLine)
-- never ask for their materials; relearning the profession brings them back. Unlearning from Recipes'
-- own box no longer deletes them. The Queue's and the Recipe detail's material rows read "name · source
-- word" with the amount alone on the right (DESIGN 2.1). The route switches get "Reset Buy Instead
-- Answers" for the phase 4 Buy Instead / Keep answers.
-- Every case fails on v5.6.1 (no Character.lua there, so no line is ever "unlearned"; Shop.List buys for
-- every entry; no Unlearned Professions section, source word or reset row).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, MINING, ALCHEMY = 185, 186, 171
local ROAST, SMELT = 2540, 2657            -- Roasted Boar Meat (Boar Meat 769 x1), Smelt Copper (Copper Ore 2770 x1)
local BOAR, ORE = 769, 2770

local function World()
	local w = RW.World{ line = COOKING, skill = 40, max = 75, professions = { { COOKING, 40, 75 }, { MINING, 30, 75 } } }
	w.Fire("PLAYER_LOGIN")
	w.Queue.Add(ROAST, 4)
	w.Queue.Add(SMELT, 10)
	return w
end

-- The real Shop.lua's buy list over this world's real Queue.lua.
local function Shop(w)
	local ns = w.ns
	if not ns.Shop or not ns.Shop.List then
		PG.Doc(ns)
		ns.API = setmetatable({}, { __index = function() return function() end end })
		PG.Load(ns, "Shop.lua")
	end
	return ns.Shop
end
local function Buys(w, item)
	for _, r in ipairs((Shop(w).List())) do
		if r.itemID == item then return r.buy end
	end
	return nil
end

local function Pages(w)
	local ns = w.ns
	if not ns.Pages then
		Shop(w)
		ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
		ns.Craft = { Count = function() return 0 end, Will = function(_, n) return n end, Making = function() return nil end }
		ns.Calc.Stale = function() return false end
		PG.Load(ns, "Pages.lua")
		ns.Pages.Prices = function() end
	end
	return ns.Pages
end
local function QueuePage(w)
	local d = PG.NewDoc()
	Pages(w).Queue(d, { redraw = function() end })
	return d
end

T.case("T-QUEUE: an unlearned profession's entries stay queued but nothing is bought for them", function()
	local w = World()
	T.eq(Buys(w, ORE), 10, "Mining known: Copper Ore is on the buy list")
	T.eq(Buys(w, BOAR), 4, "Boar Meat too")
	w.Unlearn(MINING)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(#w.Queue.List(), 2, "both entries are still in the queue (nothing deleted)")
	T.eq(Buys(w, ORE), nil, "Mining unlearned: no Copper Ore to buy")
	T.eq(Buys(w, BOAR), 4, "Cooking's still bought")
	T.eq(w.Queue.Needs()[ORE], nil, "Queue.Needs leaves it out (strips, Gathering page)")
	T.eq(w.Queue.NeedsByLine()[MINING], nil, "Queue.NeedsByLine too (bag marks, strip tags)")
	T.eq(#w.Queue.Of(nil), 1, "the queue's own list: Cooking's only")
	local gone = w.Queue.Unlearned()
	T.ok(#gone == 1 and gone[1][1].spell == SMELT, "Smelt Copper is under Unlearned Professions")
	local order = w.Queue.Lines()
	T.ok(#order == 1 and order[1] == COOKING, "the profession picker lists Cooking only")
	-- Relearned: back as it was.
	w.Learn(MINING, 1, 75)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(#w.Queue.Unlearned(), 0, "relearned: nothing apart")
	T.eq(Buys(w, ORE), 10, "and Copper Ore is bought again, the same 10")
end)

T.case("before the game gives its list nothing is called unlearned", function()
	local w = World()
	w.SetProfessions({})
	w.ns.Character.Forget()
	T.eq(w.ns.Character.Ready(), false, "an empty read: not ready")
	T.eq(#w.Queue.Unlearned(), 0, "nothing apart")
	T.eq(Buys(w, ORE), 10, "the buy list as it was")
end)

T.case("the Queue tab: Unlearned Professions, grayed, with its own Clear", function()
	local w = World()
	w.Unlearn(MINING)
	w.Fire("SKILL_LINES_CHANGED")
	local d = QueuePage(w)
	T.ok(d:Has("Unlearned Professions"), "the section's heading")
	local row = d:Find("Smelt Copper (Mining)")
	T.ok(row ~= nil, "its entry with its profession")
	T.eq(row and row.right, "10", "its count alone on the right")
	T.eq(row and row.leftInk, "OFF", "grayed")
	T.ok(d:Find("Roasted Boar Meat x 4") ~= nil, "Cooking's entry under Queued")
	T.ok(not d:Has("Item2770"), "no Copper Ore among the queue's materials")
	d:Click("Clear")
	T.eq(#w.Queue.List(), 1, "Clear takes the unlearned entries out")
	T.eq(w.Queue.List()[1].spell, ROAST, "Cooking's entry stays")
	T.ok(not QueuePage(w):Has("Unlearned Professions"), "and the section goes")
end)

T.case("only unlearned entries left: the tab says nothing is queued, and lists them apart", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75, professions = { { COOKING, 40, 75 }, { MINING, 30, 75 } } }
	w.Fire("PLAYER_LOGIN")
	w.Queue.Add(SMELT, 3)
	w.Unlearn(MINING)
	w.Fire("SKILL_LINES_CHANGED")
	local d = QueuePage(w)
	T.ok(d:Has("Nothing queued."), "nothing to make")
	T.ok(d:Find("Smelt Copper (Mining)") ~= nil and d:Button("Clear") ~= nil, "the unlearned entry, with Clear")
end)

T.case("unlearning in Recipes' own box keeps the queue entries", function()
	local f = assert(io.open(ADDON_ROOT .. "/WindowMenu.lua", "rb"))
	local src = f:read("*a")
	f:close()
	local body = src:match("local function Forgotten%(p%)(.-)\nend")
	T.ok(body ~= nil, "WindowMenu's Forgotten")
	T.ok(not body:find("ForgetLine", 1, true) or body:find("Tips.ForgetLine", 1, true) and not body:find("Queue.ForgetLine", 1, true),
		"it no longer calls Queue.ForgetLine")
end)

T.case("material rows: name and one source word on the left, the amount alone on the right", function()
	local w = World()
	w.ns.Calc.Unit = function(item)
		if item == BOAR then return 50, "ah" end
		if item == ORE then return 10, "vendor" end
	end
	w.held[ORE] = 10
	w.Queue.SetView("all")   -- (every profession's materials)
	local d = QueuePage(w)
	local boar = d:Find("Item769 · Auction House")
	T.ok(boar ~= nil, "Boar Meat · Auction House")
	T.eq(boar and boar.right, "0 / 4", "the amount alone on the right")
	T.ok(d:Find("Item2770 · In Bags") ~= nil, "Copper Ore held in the bags: In Bags")
	w.held[ORE] = 0
	T.ok(QueuePage(w):Find("Item2770 · Vendor") ~= nil, "none held: Vendor")
	w.ns.Calc.Unit = function() return nil end
	T.ok(QueuePage(w):Find("Item769 · No Price Yet") ~= nil, "no price: No Price Yet")
end)

T.case("the Recipe detail's materials: the same words", function()
	local w = World()
	local P = Pages(w)
	w.ns.Calc.Cost = function()
		return { rows = { { itemID = BOAR, count = 2, unit = 10, total = 20, kind = "ah" },
			{ itemID = ORE, count = 1, unit = 5, total = 5, kind = "vendor", who = "Vendy" },
			{ itemID = 2840, count = 1, unit = 7, total = 7, kind = "make", spell = SMELT },
			{ itemID = 2589, count = 1 } }, total = 32, complete = false }
	end
	w.ns.Calc.Money = function(c) return c .. "c" end
	w.ns.Calc.HasAH = function() return true end
	local d = PG.NewDoc()
	P.Cost(d, ROAST)
	local ah = d:Find("Item769  x2 · Auction House")
	T.ok(ah ~= nil and ah.right == "20c", "Auction House, its cost on the right")
	T.eq(ah and ah.sub, "10c each", "the line under it: the price each, not Auction House again")
	T.ok(d:Find("Item2770 · Vendor") ~= nil, "Vendor")
	T.ok(d:Find("Item2840 · Made by Mining") ~= nil, "Made by Mining")
	T.ok(d:Find("Item2589 · No Price Yet") ~= nil, "No Price Yet")
end)

T.case("Gather It Yourself: a herb the character can't gather says what it needs", function()
	local w = RW.World{ line = ALCHEMY, skill = 1, max = 75, gatherData = true, professions = { { ALCHEMY, 1, 75 } } }
	w.settings.routeGather = true
	local P = Pages(w)
	T.eq(P.SourceWord(2450, nil), "Needs Herbalism 70", "Briarthorn, no Herbalism, no price")
	w.Learn(182, 80, 150)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(P.SourceWord(2450, "ah"), "Gather", "with Herbalism 80: Gather")
	w.settings.routeGather = false
	T.eq(P.SourceWord(2450, "ah"), "Auction House", "Gather It Yourself off: bought")
end)

T.case("route switches: Reset Buy Instead Answers forgets the answers", function()
	local w = RW.World{ line = ALCHEMY, skill = 1, max = 75, gatherData = true, professions = { { ALCHEMY, 1, 75 } } }
	w.settings.routeGather = true
	w.ns.Set = function(key, v) w.settings[key] = v w.Route.Forget("set") return true end
	w.PriceAll(10)
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
	PG.Load(ns, "RoutePage.lua")
	local function Draw()
		w.Route.Solve(ALCHEMY)
		local d = PG.NewDoc()
		ns.RoutePage.Draw(d, { redraw = function() end }, ALCHEMY)
		return d
	end
	T.eq(Draw():Find("Reset Buy Instead Answers"), nil, "no answers: no row")
	ns.Can.SetBuyInstead(2450, true)
	ns.Can.SetBuyInstead(2452, false)
	local row = Draw():Find("Reset Buy Instead Answers")
	T.ok(row ~= nil, "answers saved: the row, under the route switches")
	T.eq(row and row.right, "2", "how many")
	row.onClick()
	T.eq(w.char.buyInstead, nil, "the answers are gone")
	T.eq(ns.Can.BuyInstead(2450), nil, "Briarthorn: not answered (the route asks again)")
	T.eq(Draw():Find("Reset Buy Instead Answers"), nil, "and the row goes")
end)

return T.done()
