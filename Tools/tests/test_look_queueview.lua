-- Card Look (Preview), slice 0a: the Queue tab's read-only view and the count of a queued entry, from their
-- contracts (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 2), written before the code.
--   C5  Pages.QueueMaterials(tag) -> { rows, costs }: the Queue tab's own material rows, in its order, with its
--       words, and what each costs; nil before the character's holdings are known.
--   C10 Queue.SetCount(entry, n) -> true when changed; false: no longer queued, a route's entry, n < 1, the count it
--       has already. A part of a craft is dropped.
-- The rows are held against numbers worked out by hand from the recipes, the bags and the prices below, never against
-- Shop.QueueCosts, and against what Pages.Queue draws (recorded on mocks_page.lua's doc). The page draws from this
-- view itself, so only the figures by hand are independent of it; that the page didn't change is test_look_off's.
-- Real: Pages.lua, Queue.lua, Shop.lua, Calc.lua's price math. The test's own: recipes, bags, prices, what can be
-- gathered. "FAULT": a one-line break of the contract that the case catches.
-- luacheck: globals GAME NS
-- luacheck: read globals T ADDON_ROOT
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local ns = NS
local Shop, Calc = ns.Shop, ns.Calc

local THREAD, CLOTH, VIAL, GEM, TOOL = 2320, 2589, 3371, 7777, 5956
local SHIRT, FLASK = 990001, 990002
local TAILORING, ALCHEMY = 197, 171
local MATS = { [SHIRT] = { { THREAD, 2 }, { CLOTH, 3 }, { VIAL, 1 } }, [FLASK] = { { VIAL, 2 }, { GEM, 1 } } }

local char, BANK, GATHER, TOOLS, refreshed
local book = { items = {} }
GAME.db.prices["Realm-A"] = book

PG.Doc(ns)
ns.Recipes = { [SHIRT] = { TAILORING }, [FLASK] = { ALCHEMY } }
Calc.Materials = function(spell) return MATS[spell] or {} end
Calc.Output = function() return nil end
Calc.VendorStock = function(id) return id == VIAL and 5 or nil end
ns.Store.Char = function() return char end
ns.Store.Count = function(id)
	local bags, bank = GAME.bags[id] or 0, BANK[id] or 0
	return { bags = bags, bank = bank, mail = 0, mine = bags + bank, alts = {}, altTotal = 0 }
end
ns.Tips = { LineName = function(line) return line == TAILORING and "Tailoring" or "Alchemy" end }
ns.Craft = { Count = function() return 0 end, Making = function() return nil end }
ns.Can = { Gather = function(id) if GATHER[id] then return { ok = true, how = "gather" } end end }
ns.Route = { ToolsToGet = function() return TOOLS, { [TOOL] = TAILORING } end }
PG.Load(ns, "Pages.lua")
PG.Load(ns, "Queue.lua")
local Pages, Queue = ns.Pages, ns.Queue
Pages.Prices = function() end
local Refresh = Shop.Refresh
Shop.Refresh = function(...) refreshed = refreshed + 1 return Refresh(...) end

-- 10 shirts and 5 flasks queued: 30 cloth (4 in the bags, 6 in the bank), 20 thread, 20 vials (10 each), 5 gems.
-- Thread 10 at a vendor; cloth 30 on the Auction House; a vial 4 at a vendor with 5 in stock, 9 on the Auction
-- House; a gem has no price; the tool 18 at a vendor.
local function Fresh()
	char = { prof = {}, known = {}, removed = {}, queue = {} }
	BANK, GATHER, TOOLS = { [CLOTH] = 6 }, {}, {}
	GAME.bags = { [CLOTH] = 4 }
	GAME.vendorPrice = { [THREAD] = 10, [VIAL] = 4, [TOOL] = 18 }
	GAME.settings.routeGather = false
	book.items = { [CLOTH] = { p = 30, t = GAME.clock, q = 50 }, [VIAL] = { p = 9, t = GAME.clock, q = 50 } }
	Calc.Forget()
	ns.state.line, ns.state.linked, ns.state.skill = TAILORING, false, 100
	refreshed = 0
	Queue.Add(SHIRT, 10)
	Queue.Add(FLASK, 5)
	Queue.SetView("all")
end

-- The page's material rows and its last money row, as the player reads them.
local function Drawn()
	local d = PG.NewDoc()
	Pages.Queue(d, { redraw = function() end })
	local rows, total, on = {}, nil, false
	for _, e in ipairs(d.items) do
		if e.kind == "heading" then on = e.text:find("^Materials for") ~= nil end
		if on and e.kind == "row" then
			-- (A material by its count, "10 / 30": its name has no place beside it where the line under it says where to buy it.)
			if (e.right or ""):find("^%d+ / %d+$") then
				rows[#rows + 1] = ("%s | %s | %s | %s"):format(e.left, e.right, e.sub or "", e.rightInk)
			else
				total = e.left .. " | " .. e.right
			end
		end
	end
	return rows, total
end

-- The view's rows and costs in the page's own form.
local function Said(v)
	local rows = {}
	for i, r in ipairs(v.rows) do
		T.eq(type(r.parts), "table", "row " .. i .. ": its parts are a list")
		rows[i] = ("%s | %d / %d | %s | %s"):format("Item " .. r.itemID .. (r.place and " · " .. r.place or ""), r.held, r.need,
			table.concat(r.parts, " · "), r.done and "GOOD" or "WARN")
	end
	local c = v.costs
	if not c.buying then return rows, nil end
	if c.cost <= 0 and c.missing then return rows, (c.ah and "Total Purchase Estimate" or "Total Purchase Cost") .. " | No Price Yet" end
	return rows, ("%s Purchase %s | %s"):format(c.missing and "Known" or "Total", c.ah and "Estimate" or "Cost", Calc.Money(c.cost))
end

local function Same(tag, most, what)
	local want, wantTotal = Drawn()
	T.eq(#want, most, what .. ": rows on the page")
	local v = Pages.QueueMaterials(tag)
	T.eq(type(v), "table", what .. ": a view")
	local got, gotTotal = Said(v)
	T.eq(table.concat(got, "\n"), table.concat(want, "\n"), what .. ": the page's rows, in its order")
	T.eq(gotTotal, wantTotal, what .. ": the page's total")
	-- (What is still to buy is in one place each, and nothing is lost.)
	for _, r in ipairs(v.rows) do
		T.eq((r.vendorUnits or 0) + (r.ahUnits or 0) + (r.missing or 0), r.buy, what .. ", " .. r.itemID .. ": both places and the unpriced make up what is bought")
	end
	return v
end
local function RowOf(v, id)
	for _, r in ipairs(v.rows) do if r.itemID == id then return r end end
	error("no row for item " .. id, 2)
end
-- need, held, bank, gather, buy, vendor (copper), ah (copper), units at a vendor, at the Auction House, missing, removed
local FIELDS = { "need", "held", "bank", "gather", "buy", "vendor", "ah", "vendorUnits", "ahUnits", "missing", "removed" }
local function Is(v, id, want, what)
	local r = RowOf(v, id)
	for i, key in ipairs(FIELDS) do T.eq(r[key] or 0, want[i], what .. ": " .. key) end
end

-- FAULT: sort the rows by itemID; or give vendorUnits the whole of `buy` where the stock is short.
T.case("Q1 the whole queue: vendor alone, Auction House alone, both, and no price", function()
	Fresh()
	local v = Same(nil, 4, "all professions")
	Is(v, CLOTH, { 30, 10, 6, 0, 20, 0, 600, 0, 20, 0, 0 }, "cloth, Auction House")
	Is(v, THREAD, { 20, 0, 0, 0, 20, 200, 0, 20, 0, 0, 0 }, "thread, vendor")
	Is(v, VIAL, { 20, 0, 0, 0, 20, 20, 135, 5, 15, 0, 0 }, "vials, 5 at the vendor and 15 on the Auction House")
	Is(v, GEM, { 5, 0, 0, 0, 5, 0, 0, 0, 0, 5, 0 }, "gems, no price")
	T.eq(v.costs.cost, 600 + 200 + 20 + 135, "the sum by hand")
	T.eq(v.costs.vendorCost, 200 + 20, "of it at vendors")
	T.eq(v.costs.ahCost, 600 + 135, "of it on the Auction House")
	T.ok(v.costs.ah == true and v.costs.missing == true and v.costs.buying == true, "an estimate, some of it unpriced")
end)

-- The owner's words and CLAUDE_TEAM/TEXT_STANDARD.md, parts 1 and 2: the phrase first, then its number; the place once a row, so not
-- beside the name where the line says where to buy it; bank and mail as parts of what is held.
-- id, the name with its place, the words under it.
local function Reads(v, id, left, line, what)
	local r = RowOf(v, id)
	T.eq("Item " .. id .. (r.place and " · " .. r.place or ""), left, what .. ": the name")
	T.eq(table.concat(r.parts, " · "), line, what .. ": the line under it")
	-- (buyAt: which part is the one phrase, buyWord: it without its number. Both, or neither.)
	T.eq(r.buyAt ~= nil, r.buyWord ~= nil, what .. ": the phrase and its place in the line")
	if r.buyAt then T.eq(r.parts[r.buyAt], r.buyWord .. " " .. r.buy, what .. ": the phrase, then how many") end
end
-- FAULT: leave the place beside the name; or `buy 20` again; or say one place for vials bought at two.
T.case("Q1b each row's words, by the text standard", function()
	Fresh()
	local v = Same(nil, 4, "the words")
	Reads(v, CLOTH, "Item 2589", "In Bank 6 · Buy On AH 20 · Total AH Estimate: " .. Calc.Money(600), "cloth")
	Reads(v, THREAD, "Item 2320", "Buy From Vendor 20 · Total Vendor Price: " .. Calc.Money(200), "thread")
	Reads(v, VIAL, "Item 3371", "Buy From Vendor 5 · Buy On AH 15 · Total Vendor Price: " .. Calc.Money(20) .. " · Total AH Estimate: " .. Calc.Money(135), "vials")
	Reads(v, GEM, "Item 7777", "Buy 5 · No Price Yet", "gems")
	T.eq(RowOf(v, CLOTH).buyWord, "Buy On AH", "cloth: the phrase alone")
	T.eq(RowOf(v, THREAD).buyWord, "Buy From Vendor", "thread: the phrase alone")
	T.eq(RowOf(v, GEM).buyWord, "Buy", "gems: no place to name")
	T.eq(RowOf(v, VIAL).buyWord, nil, "vials: two phrases, none of them the whole")
	GAME.bags[THREAD] = 25
	Reads(Same(nil, 4, "thread held"), THREAD, "Item 2320 · In Bags", "", "thread, all held")
	Fresh()
	book.items[CLOTH].t = GAME.clock - 2 * 86400
	Calc.Forget()
	Reads(Same(nil, 4, "an old price"), CLOTH, "Item 2589", "In Bank 6 · Buy On AH 20 · Total AH Estimate: " .. Calc.Money(600) .. " · Stale (2 Days Old)", "cloth, an old price")
	book.items[CLOTH].t = GAME.clock - 86400 - 60
	Calc.Forget()
	Reads(Same(nil, 4, "a day old"), CLOTH, "Item 2589", "In Bank 6 · Buy On AH 20 · Total AH Estimate: " .. Calc.Money(600) .. " · Stale (1 Day Old)", "cloth, a day old")
	Fresh()
	GATHER[CLOTH], GAME.settings.routeGather = true, true
	Reads(Same(nil, 4, "gathered"), CLOTH, "Item 2589 · Gather", "In Bank 6 · Need 20 More", "cloth, gathered")
	Fresh()
	Shop.Remove("queue", CLOTH)
	Reads(Same(nil, 4, "off the list"), CLOTH, "Item 2589 · Auction House", "In Bank 6 · 20 Removed From the List", "cloth, taken off")
end)

-- FAULT: call Shop.QueueCosts() without the tag, or read Queue.Needs() for a tag.
T.case("Q2 one profession: its own need, and what the others keep", function()
	Fresh()
	GAME.bags[VIAL] = 10
	Queue.SetView(TAILORING)
	local v = Same(TAILORING, 3, "Tailoring")
	Is(v, VIAL, { 10, 10, 0, 0, 10, 20, 45, 5, 5, 0, 0 }, "its 10 vials: the 10 held are the flasks'")
	T.eq(RowOf(v, VIAL).parts[1], "10 Kept for Other Professions", "said in words")
	Reads(v, VIAL, "Item 3371", "10 Kept for Other Professions · Buy From Vendor 5 · Buy On AH 5 · Total Vendor Price: " .. Calc.Money(20) .. " · Total AH Estimate: "
		.. Calc.Money(45), "its vials")
	Queue.SetView(ALCHEMY)
	v = Same(ALCHEMY, 2, "Alchemy")
	T.eq(RowOf(v, GEM).need, 5, "its gems")
end)

-- FAULT: leave out items with no row in the costs.
T.case("Q3 a material all held: a row, done, with nothing to get", function()
	Fresh()
	GAME.bags[THREAD] = 25
	local v = Same(nil, 4, "thread held")
	Is(v, THREAD, { 20, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, "25 held of 20")
	T.ok(RowOf(v, THREAD).done and RowOf(v, THREAD).word == "In Bags", "done, In Bags")
	T.ok(not RowOf(v, CLOTH).done, "cloth isn't")
end)

-- FAULT: read the word from Calc.Unit alone; or add the gathered units to ahUnits.
T.case("Q4 Gather It Yourself on and off", function()
	Fresh()
	GATHER[CLOTH] = true
	local off = Same(nil, 4, "off")
	T.eq(RowOf(off, CLOTH).word, "Auction House", "off: bought")
	GAME.settings.routeGather = true
	local v = Same(nil, 4, "on")
	Is(v, CLOTH, { 30, 10, 6, 20, 0, 0, 0, 0, 0, 0, 0 }, "on: 20 to gather, no price")
	T.eq(RowOf(v, CLOTH).word, "Gather", "its word")
	T.eq(v.costs.cost, 355, "not in the sum")
end)

-- FAULT: drop `removed` from the row, or count the removed units as bought.
T.case("Q5 a material taken off the list", function()
	Fresh()
	T.eq(Shop.Remove("queue", CLOTH), true, "(taken off)")
	local v = Same(nil, 4, "removed")
	Is(v, CLOTH, { 30, 10, 6, 0, 0, 0, 0, 0, 0, 0, 20 }, "20 removed, none bought")
	T.ok(not RowOf(v, CLOTH).done, "still needed")
	T.eq(v.costs.cost, 355, "in no price")
end)

-- FAULT: build the rows from the queue's needs only.
T.case("Q6 a tool to get, on the list and not among the materials: a row too", function()
	Fresh()
	TOOLS = { [TOOL] = 1 }
	Is(Same(nil, 5, "with a tool"), TOOL, { 1, 0, 0, 0, 1, 18, 0, 1, 0, 0, 0 }, "the tool")
end)

-- FAULT: `return { rows = {}, costs = {} }` where Shop.QueueCosts answers nil.
T.case("Q7 holdings not known: nil; known with nothing queued: no rows", function()
	Fresh()
	local was = char
	char = nil
	T.eq(Pages.QueueMaterials(nil), nil, "no character read yet")
	T.eq(Pages.QueueMaterials(TAILORING), nil, "nor for one profession")
	char = was
	local store = ns.Store
	ns.Store = nil
	local ok, v = pcall(Pages.QueueMaterials, nil)
	ns.Store = store
	T.ok(ok and v == nil, "no Store: nil, no error (" .. tostring(v) .. ")")
	char.queue = {}
	v = Pages.QueueMaterials(nil)
	T.ok(type(v) == "table" and #v.rows == 0, "nothing queued: an empty list")
end)

-- FAULT: write the row's need into Queue.NeedsByLine's own table, or a count into the queue.
T.case("Q8 a view only reads: the page and the queue stay as they were", function()
	Fresh()
	local before = table.concat(Drawn(), "\n")
	local redraws, asked = GAME.redraws, refreshed
	Pages.QueueMaterials(nil)
	Pages.QueueMaterials(TAILORING)
	T.eq(table.concat(Drawn(), "\n"), before, "the page")
	T.ok(#char.queue == 2 and char.queue[1].count == 10 and char.queue[2].count == 5, "the queue")
	T.ok(next(char.removed) == nil and GAME.redraws == redraws and refreshed == asked, "nothing saved, no redraw asked")
end)

-- ---- C10 ----------------------------------------------------------------------------------------------------
local function Moved(fn)
	local redraws, asked = GAME.redraws or 0, refreshed
	local ok, answer = pcall(fn)
	T.ok(ok, "no error (" .. tostring(answer) .. ")")
	return answer, (GAME.redraws or 0) - redraws, refreshed - asked
end

-- FAULT: `entry.count = entry.count + n`; or leave out Changed().
T.case("Q9 SetCount: up and down, told to the window and the strips once each", function()
	Fresh()
	local e = char.queue[1]
	for _, n in ipairs({ 12, 1, 7 }) do
		local answer, redraws, asked = Moved(function() return Queue.SetCount(e, n) end)
		T.ok(answer == true and e.count == n, "set to " .. n .. " (" .. tostring(e.count) .. ")")
		T.ok(redraws == 1 and asked == 1, "one redraw, one refresh")
		T.eq(Queue.Needs()[THREAD], 2 * n, "its materials follow")
	end
	T.ok(#char.queue == 2 and char.queue[1] == e and char.queue[2].count == 5, "same place, the other entry untouched")
	T.eq(Queue.SetCount(e, 3.7), true, "a part of a craft")
	T.eq(e.count, 3, "is dropped, as Queue.Add drops it")
	local answer, redraws, asked = Moved(function() return Queue.SetCount(e, 3.2) end)
	T.ok(answer == false and e.count == 3 and redraws == 0 and asked == 0, "3.2 is the 3 it has: not changed")
end)

-- FAULT: clamp n to 1 (math.max(1, n)); or answer true without looking at the old count.
T.case("Q10 SetCount: under 1, not a number, or the same count: nothing changes", function()
	Fresh()
	local e = char.queue[1]
	for _, n in ipairs({ 0, -3, 0.5, "", "abc", false }) do
		local answer, redraws = Moved(function() return Queue.SetCount(e, n or nil) end)
		T.ok(answer == false and e.count == 10 and redraws == 0, "refused: " .. tostring(n) .. " (" .. tostring(answer) .. ", " .. tostring(e.count) .. ")")
	end
	local answer, redraws = Moved(function() return Queue.SetCount(e, 10) end)
	T.ok(answer == false and e.count == 10 and redraws == 0, "the same count: false, nothing told")
end)

-- FAULT: skip the `entry.route` test; or skip Queue.Place.
T.case("Q11 SetCount: a route's entry and one no longer queued are left alone", function()
	Fresh()
	Queue.Add(SHIRT, 6, { route = { line = TAILORING, from = 100, to = 110 } })
	local own, step = char.queue[1], char.queue[3]
	T.ok(step and type(step.route) == "table", "(the route's own entry)")
	local answer, redraws = Moved(function() return Queue.SetCount(step, 9) end)
	T.ok(answer == false and step.count == 6 and redraws == 0, "a route's entry")
	T.ok(Queue.SetCount(own, 9) == true and own.count == 9 and step.count == 6, "the player's own of that recipe: only it")
	Queue.Remove(own)
	answer, redraws = Moved(function() return Queue.SetCount(own, 4) end)
	T.ok(answer == false and own.count == 9 and redraws == 0 and #char.queue == 2, "no longer queued")
	T.eq(Moved(function() return Queue.SetCount(nil, 4) end), false, "no entry")
	char = nil
	T.eq(Moved(function() return Queue.SetCount(step, 4) end), false, "no character read yet")
end)

return T.done()
