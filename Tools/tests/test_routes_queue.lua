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

-- (Owner, 2026-12-23: the place is named once a row. What is still to buy says it in its buy phrase, under the name;
-- a row with nothing to buy keeps its one word beside the name.)
T.case("material rows: the place named once, the amount alone on the right", function()
	local w = World()
	w.ns.Calc.Unit = function(item)
		if item == BOAR then return 50, "ah" end
		if item == ORE then return 10, "vendor" end
	end
	w.held[ORE] = 10
	w.Queue.SetView("all")   -- (every profession's materials)
	local d = QueuePage(w)
	local function Under(r, words) return r ~= nil and r.sub ~= nil and r.sub:find(words, 1, true) == 1 end
	local boar = d:Find("Item769")
	T.ok(boar ~= nil, "Boar Meat to buy: its name alone")
	T.ok(Under(boar, "Buy On AH 4 · Total AH Estimate: "), "and under it the place, once, with how many: " .. tostring(boar and boar.sub))
	T.ok(not d:Has("Auction House"), "the place is not said a second time")
	T.eq(boar and boar.right, "0 / 4", "the amount alone on the right")
	T.ok(d:Find("Item2770 · In Bags") ~= nil, "Copper Ore held in the bags: In Bags")
	w.held[ORE] = 0
	local ore = QueuePage(w):Find("Item2770")
	T.ok(Under(ore, "Buy From Vendor 10 · Total Vendor Price: "), "none held: the vendor, once: " .. tostring(ore and ore.sub))
	w.ns.Calc.Unit = function() return nil end
	boar = QueuePage(w):Find("Item769")
	T.eq(boar and boar.sub, "Buy 4 · No Price Yet", "no price: No Price Yet, once, and no place")
end)

-- (Review, 2026-12-23: a plain row, Camping's or the queue's before the holdings are known, put every unit at the one place
-- Calc.Unit names: "Buy On AH 20" for 3 there. The real Shop.BuyPrice and Calc.Split; 20 of an item, none held. By hand:
-- TEXT_STANDARD.md 2. FAILS before, from the first split on.)
T.case("a plain material row: units that split are said at each place, the same as the Queue tab's", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75, professions = { { COOKING, 40, 75 } } }
	w.Fire("PLAYER_LOGIN")
	w.Queue.Add(ROAST, 20)
	w.Queue.SetView("all")
	local P, C = Pages(w), w.ns.Calc
	local vendor, ah, steps, stock, old, age
	C.Vendor, C.AH = function() return vendor end, function() return ah end
	C.Steps, C.VendorStock = function() return steps end, function() return stock end
	C.VendorLot, C.Stale = function() return 1 end, function() return old, age end
	local function Plain(word)
		local d = PG.NewDoc()
		P.MaterialRow(d, BOAR, 20, 12, word)
		return d.items[1]
	end
	local function Phrases(line)
		local out = {}
		for part in (tostring(line) .. " · "):gmatch("(.-) · ") do if part:find("^Buy ") then out[#out + 1] = part end end
		return table.concat(out, " · ")
	end
	local function Says(what, line, phrases)
		local r = Plain()
		T.eq(r.left, "Item769", what .. ": the name alone")
		T.eq(r.right, "0 / 20", what .. ": the count")
		T.eq(r.sub, line, what)
		local tab = QueuePage(w):Find("Item769", true)
		T.eq(Phrases(tab and tab.sub), phrases, what .. ": the Queue tab's buy phrases")
		T.eq(Phrases(r.sub), phrases, what .. ": and the plain row's")
	end
	vendor = 10
	Says("a vendor alone", "Buy From Vendor 20", "Buy From Vendor 20")
	vendor, ah = nil, 12
	Says("the Auction House alone", "Buy On AH 20", "Buy On AH 20")
	vendor, ah, steps = 10, 5, { at = 1, list = { { q = 3, p = 5 }, { q = 50, p = 30 } }, full = true }
	Says("3 of 20 cheaper on the Auction House", "Buy From Vendor 17 · Buy On AH 3", "Buy From Vendor 17 · Buy On AH 3")
	vendor, ah, steps, stock = 10, 12, nil, 5
	Says("a vendor holding 5", "Buy From Vendor 5 · Buy On AH 15", "Buy From Vendor 5 · Buy On AH 15")
	T.eq(Plain(true).left, "Item769 · Vendor Has 5", "its stock may stand beside the phrase")
	old, age = true, 2 * 86400
	Says("the same, the Auction House's price old", "Buy From Vendor 5 · Buy On AH 15 · Stale (2 Days Old)", "Buy From Vendor 5 · Buy On AH 15")
	old, age, ah = false, nil, nil
	Says("a vendor holding 5, no other price", "Buy From Vendor 5 · 15 with No Price Yet", "Buy From Vendor 5")
	vendor, ah, stock, steps = nil, 5, nil, { at = 1, list = { { q = 3, p = 5 } }, full = true }
	Says("3 for sale and no vendor", "Buy On AH 3 · 17 Short, No More for Sale", "Buy On AH 3")
	steps = { at = 1, list = {}, full = true }
	Says("none for sale", "Buy On AH 20 · Sold Out", "Buy On AH 20")
	-- (No last price either. FAILS before: "Need 20 More" here, the Queue tab "Buy On AH 20 · Sold Out".)
	ah = nil
	Says("none for sale, never a price", "Buy On AH 20 · Sold Out", "Buy On AH 20")
	T.eq(Plain(true).left, "Item769", "its place once, no No Price Yet beside the name")
	steps = nil
	T.eq(Plain().sub, "Need 20 More", "never read, never priced: needed, no place")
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
	T.eq(ah and ah.sub, "Estimate: 10c Each", "the line under it: the price each, an estimate, not Auction House again")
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

-- (Owner, 2026-12-21: the Queue tab's cost is per item that can't be gathered while Gather It Yourself is on. The real
-- Can, Queue, Shop and Pages; a recipe the player queued himself. FAILS before: "buy 3 · Total AH Estimate: 30c".)
T.case("the Queue tab, Gather It Yourself on: a herb the character can gather is to gather, unpriced", function()
	local HERB, POTION = 2450, 2335           -- (Briarthorn, Herbalism 70; Swiftness Potion: 1 of it, 1 Swiftthistle, 1 vial)
	local w = RW.World{ line = ALCHEMY, skill = 60, max = 75, gatherData = true,
		professions = { { ALCHEMY, 60, 75 }, { 182, 69, 150 } } }
	w.settings.routeGather = true
	w.Fire("PLAYER_LOGIN")
	w.held[2452], w.held[3371] = 50, 50
	w.Queue.Add(POTION, 3)
	local P = Pages(w)
	w.ns.Calc.Unit = function(item) if item == HERB then return 10, "ah" end end
	w.ns.Calc.Money = function(c) return c .. "c" end
	local function Row(word)               -- (word: beside the name; nil: the name alone, the buy phrase says the place)
		local d = QueuePage(w)
		return d:Find("Item" .. HERB .. (word and " · " .. word or "")), d
	end
	local function Bought(what)
		local r, d = Row(nil)
		T.eq(r and r.sub, "Buy On AH 3 · Total AH Estimate: 30c", what .. ": bought on the Auction House, its price")
		T.ok(d:Find("Total Purchase Estimate") and d:Find("Total Purchase Estimate").right == "30c", what .. ": and the total")
		T.eq((P.Gatherable(HERB)), false, what .. ": not gatherable")
	end
	for _, view in ipairs({ "all", ALCHEMY }) do
		w.Queue.SetView(view)
		w.settings.routeGather = true
		w.Learn(182, 69, 150)
		w.Fire("SKILL_LINES_CHANGED")
		Bought("Herbalism 69, one short")
		w.Learn(182, 70, 150)
		w.Fire("SKILL_LINES_CHANGED")
		local r, d = Row("Gather")
		T.eq(r and r.sub, "Need 3 More", "Herbalism 70: to gather, no price")
		T.eq(r and r.right, "0 / 3", "the count")
		T.ok(not d:Has("Purchase"), "nothing to buy: no total")
		T.ok(not d:Has("30c"), "its price nowhere")
		T.eq((P.Gatherable(HERB)), true, "the rule of the word Gather")
		T.eq(Buys(w, HERB), 3, "the shopping list keeps it")
		w.settings.routeGather = false
		Bought("Gather It Yourself off")
	end
end)

-- (DDS-01's rulings, 2026-12-21: the player's own Buy Instead is bought and priced; one he took off the list says so.
-- FAILS before: "need 3 more" for both, and "need 5 more" for the two shares.)
T.case("the Queue tab, Gather It Yourself on: Buy Instead is priced, a removed herb says removed", function()
	local HERB, POTION = 2450, 2335
	local w = RW.World{ line = ALCHEMY, skill = 60, max = 75, gatherData = true,
		professions = { { ALCHEMY, 60, 75 }, { 182, 70, 150 } } }
	w.settings.routeGather = true
	w.Fire("PLAYER_LOGIN")
	w.held[2452], w.held[3371] = 50, 50
	w.Queue.Add(POTION, 3)
	local P, S, Can = Pages(w), Shop(w), w.ns.Can
	w.ns.Calc.Unit = function(item) if item == HERB then return 10, "ah" end end
	w.ns.Calc.Money = function(c) return c .. "c" end
	w.Queue.SetView(ALCHEMY)
	-- (word: beside the name; nil: the name alone, the buy phrase says the place.)
	local function Says(what, word, sub, right, total)
		local d = QueuePage(w)
		local r = d:Find("Item" .. HERB .. (word and " · " .. word or ""))
		T.eq(r and r.sub, sub, what)
		T.eq(r and r.right, right, what .. ": the count")
		local t = d:Find("Total Purchase Estimate")
		T.eq(t and t.right, total, what .. ": the total")
	end
	local BUY = "Buy On AH 3 · Total AH Estimate: 30c"
	Says("not answered", "Gather", "Need 3 More", "0 / 3", nil)
	Can.SetBuyInstead(HERB, false)
	Says("Keep", "Gather", "Need 3 More", "0 / 3", nil)
	Can.SetBuyInstead(2452, true)
	Says("another herb's Buy Instead", "Gather", "Need 3 More", "0 / 3", nil)
	Can.SetBuyInstead(HERB, true)
	Says("Buy Instead", nil, BUY, "0 / 3", "30c")
	T.eq((P.Gatherable(HERB)), false, "Buy Instead: the rule says bought")
	Can.ResetBuyInstead()
	Says("the answers reset", "Gather", "Need 3 More", "0 / 3", nil)
	Can.SetPartBuy(HERB, true)
	Says("Still to Make's Buy Instead", nil, BUY, "0 / 3", "30c")
	Can.ResetPartBuy()
	-- Taken off the list, whatever the answer: its words as before, no price.
	T.eq(S.Remove("queue", HERB), true, "taken off the list")
	Says("removed", "Gather", "3 Removed From the List", "0 / 3", nil)
	Can.SetBuyInstead(HERB, true)
	Says("removed, Buy Instead", "Auction House", "3 Removed From the List", "0 / 3", nil)
	S.PutBack("queue")
	-- Two recipes' shares: a route's entry whose two the kept route gathers, the player's own three bought.
	w.Route.Step = function() return nil end
	w.Route.Gathers = function() return { [HERB] = 2 }, { [ALCHEMY] = { [HERB] = 2 } } end
	w.Queue.Add(POTION, 2, { route = { line = ALCHEMY, from = 60, to = 75 } })
	Says("two shares", nil, "Need 2 More · " .. BUY, "0 / 5", "30c")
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
