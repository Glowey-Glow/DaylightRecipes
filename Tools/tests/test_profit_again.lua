-- Profit's "Queue the Plan" after the queue was cleared (audit 2026-12-26, ruling 6): the button said "Plan Queued" and
-- refused for the rest of the session, with nothing in the queue. It is queued only while the queue has it all.
-- Pressed again with the same picks, it adds only what is missing, up to the plan's counts, what is made on the way too (6a).
-- Crafts made since the press are done, not missing (6b), and a pick made in full needs no parts any more (6c).
-- Real: Calc.lua, Prices.lua, Store.lua, API.lua, Queue.lua and Profit's four files; the page's own button is pressed.
-- luacheck: no global
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
local PROFIT = ADDON_ROOT .. "/DaylightRecipesProfit"

local SCALE, BELT, HIDE, CLOAK = 6522, 6468, 6523, 6469
local BELTS, CLOAKS = 2002, 2004
local RECIPES = {
	[BELTS] = { 165, { 1, 10, 20, 30 }, { SCALE, 10 }, { BELT, 1 } },
	[CLOAKS] = { 165, { 1, 10, 20, 30 }, { HIDE, 10 }, { CLOAK, 1 } },
}
-- The belts of straps instead, which nobody sells: ten straps a craft, so ten strap crafts are made on the way.
local STRAP, STRAPS = 6470, 2006
local WITHPARTS = {
	[STRAPS] = { 165, { 1, 10, 20, 30 }, { SCALE, 10 }, { STRAP, 10 } },
	[BELTS] = { 165, { 1, 10, 20, 30 }, { STRAP, 10 }, { BELT, 1 } },
	[CLOAKS] = RECIPES[CLOAKS],
}

local function Recorder()
	local d = { state = {}, buttons = {} }
	for _, name in ipairs({ "Line", "Heading", "Row", "Pickers", "Gap" }) do d[name] = function() end end
	function d.Buttons(_, list) for _, b in ipairs(list) do d.buttons[#d.buttons + 1] = b end end
	return d
end

-- Two recipes that pay: ten belts and ten cloaks are the plan (a tenth of the 100 listed of each).
local function World(parts)
	DaylightRecipesProfitDB = {}
	local w = PW.World({ recipes = parts and WITHPARTS or RECIPES, known = { [BELTS] = true, [CLOAKS] = true, [STRAPS] = parts },
		state = { line = 165, name = "Leatherworking", skill = 150, max = 225 } })
	local ns = w.ns
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.Doc.ItemName = function(id) return "Item " .. id, nil end
	ns.Doc.RecipeName = function(spell) return "Recipe " .. spell end
	ns.Doc.Color = function() return 1, 1, 1 end
	ns.Where.Required = function() return nil end
	GAME.money = 1000 * 10000
	for item, price in pairs({ [SCALE] = 1000, [HIDE] = 1000 }) do
		w.Days(item, { price, price, price }, 400)
		w.Own(item, price, 60, 400)
	end
	for item, price in pairs({ [BELT] = 14000, [CLOAK] = 15000 }) do
		w.Days(item, { price, price, price }, 100)
		w.Own(item, price, 60, 100)
	end
	assert(loadfile(ADDON_ROOT .. "/Queue.lua"))("DaylightRecipes", ns)
	-- (Kept wrapped: Profit makes its search's frame later.)
	local real = CreateFrame
	local wrapped = function(...)
		local f = real(...)
		w.frames[#w.frames + 1] = f
		return f
	end
	CreateFrame = wrapped
	local pns = {}
	for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do
		assert(loadfile(PROFIT .. "/" .. file))("DaylightRecipesProfit", pns)
	end
	T.ok(pns.ok, "(Profit runs on this API)")
	local R, d = w.API, nil
	R.Showing = function(key) return key == "profit" end
	R.Redraw = function()
		d = Recorder()
		pns.Page.Draw(d, { pick = function() end })
	end
	-- The page's first button as it is drawn now, the search played to its end.
	function w.Button()
		CreateFrame = wrapped
		R.Redraw()
		w.Updates()
		R.Redraw()
		CreateFrame = real
		if not d.buttons[1] then error("(the page has no plan)", 0) end
		return d.buttons[1]
	end
	function w.Queued()
		local n = { [BELTS] = 0, [CLOAKS] = 0 }
		for _, e in ipairs(ns.Queue.List()) do n[e.spell] = (n[e.spell] or 0) + e.count end
		return n[BELTS] .. " belts, " .. n[CLOAKS] .. " cloaks"
	end
	function w.Entry(spell)
		for _, e in ipairs(ns.Queue.List()) do if e.spell == spell then return e end end
	end
	return w, ns.Queue
end
-- The plan queued by a press.
local function Planned()
	local w, Queue = World()
	local b = w.Button()
	T.eq(b.text, "Queue the Plan", "(nothing queued yet)")
	b.onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "(the press queues the plan)")
	return w, Queue
end

T.case("queued, cleared: the button offers it again", function()
	local w, Queue = Planned()
	Queue.Clear()
	T.eq(w.Button().text, "Queue the Plan", "the queue cleared: the button says Queue the Plan")
end)

T.case("queued, cleared, queued again", function()
	local w, Queue = Planned()
	Queue.Clear()
	w.Button().onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "the queue cleared: a press queues the plan again")
	T.eq(w.Button().text, "Plan Queued", "and the button says so")
end)

T.case("one of its recipes removed from the queue", function()
	local w, Queue = Planned()
	Queue.Remove(w.Entry(CLOAKS))
	T.eq(w.Button().text, "Queue the Plan", "the cloaks removed: the plan is not queued any more")
	w.Button().onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "a press adds the cloaks alone, and no belt twice")
	T.eq(w.Button().text, "Plan Queued", "and the button says so")
end)

T.case("one of its counts lowered", function()
	local w, Queue = Planned()
	T.ok(Queue.SetCount(w.Entry(BELTS), 9), "(nine belts)")
	T.eq(w.Button().text, "Queue the Plan", "one belt fewer: the plan is not queued any more")
	w.Button().onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "a press adds the one belt")
end)

T.case("what is made on the way: only what is missing of it too", function()
	local w, Queue = World(true)
	local function Straps() local e = w.Entry(STRAPS) return e and e.count or 0 end
	w.Button().onClick()
	T.eq(w.Queued() .. ", " .. Straps() .. " straps", "10 belts, 10 cloaks, 10 straps", "(the first press queues it in full)")
	T.ok(Queue.SetCount(w.Entry(STRAPS), 4), "(four strap crafts)")
	Queue.Remove(w.Entry(CLOAKS))
	w.Button().onClick()
	T.eq(w.Queued() .. ", " .. Straps() .. " straps", "10 belts, 10 cloaks, 10 straps", "the cloaks and six strap crafts came back")
end)

-- ---- crafts made since the press (6b) -------------------------------------------------------------------------------------
-- (As Craft.lua counts each finished cast: Queue.Made with the entry it was made for.)
local function Make(w, Queue, spell, n, entry)
	for _ = 1, n do Queue.Made(spell, entry or w.Entry(spell)) end
end

T.case("6b four belts made: they are done, not missing", function()
	local w, Queue = Planned()
	Make(w, Queue, BELTS, 4)
	T.eq(w.Queued(), "6 belts, 10 cloaks", "(four belts made)")
	T.eq(w.Button().text, "Plan Queued", "four belts made: the plan is still queued")
	w.Button().onClick()
	T.eq(w.Queued(), "6 belts, 10 cloaks", "a press adds nothing")
	Queue.Remove(w.Entry(CLOAKS))
	T.eq(w.Button().text, "Queue the Plan", "the cloaks removed: they are missing")
	w.Button().onClick()
	T.eq(w.Queued(), "6 belts, 10 cloaks", "a press adds the cloaks, and none of the four belts again")
	T.eq(w.Button().text, "Plan Queued", "and the button says so")
end)

T.case("6b some made, the rest removed: only the rest comes back", function()
	local w, Queue = Planned()
	Make(w, Queue, BELTS, 4)
	Queue.Remove(w.Entry(BELTS))
	T.eq(w.Button().text, "Queue the Plan", "four belts made, six removed: six are missing")
	w.Button().onClick()
	T.eq(w.Queued(), "6 belts, 10 cloaks", "a press adds those six")
end)

T.case("6b the whole plan made: offered anew, in full", function()
	local w, Queue = Planned()
	Make(w, Queue, BELTS, 10)
	T.eq(w.Button().text, "Plan Queued", "the belts made, the cloaks still to make: queued")
	Make(w, Queue, CLOAKS, 10)
	T.eq(w.Queued(), "0 belts, 0 cloaks", "(all of it made)")
	T.eq(w.Button().text, "Queue the Plan", "all made: the button offers the plan again")
	w.Button().onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "a press queues all of it")
	T.eq(w.Button().text, "Plan Queued", "and the button says so")
	Make(w, Queue, BELTS, 3)
	Queue.Remove(w.Entry(BELTS))
	w.Button().onClick()
	T.eq(w.Queued(), "7 belts, 10 cloaks", "the count starts over with it: three made since, seven come back")
end)

T.case("6b belts made for a route aren't the plan's", function()
	local w, Queue = Planned()
	Queue.Add(BELTS, 3, { route = { line = 165, from = 150, to = 160 } })
	local route
	for _, e in ipairs(Queue.List()) do if e.route then route = e end end
	T.ok(route and route.count == 3, "(three belts of a route's own)")
	Make(w, Queue, BELTS, 3, route)
	T.eq(w.Queued(), "10 belts, 10 cloaks", "(the route's are made, the plan's still queued)")
	T.eq(w.Button().text, "Plan Queued", "nothing of the plan is missing")
	Queue.Remove(w.Entry(BELTS))
	w.Button().onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "the plan's belts removed: all ten come back, not seven")
end)

-- ---- parts of a pick already made (6c) --------------------------------------------------------------------------------------
local function WithStraps()
	local w, Queue = World(true)
	local function All()
		local e = w.Entry(STRAPS)
		return w.Queued() .. ", " .. (e and e.count or 0) .. " straps"
	end
	w.Button().onClick()
	T.eq(All(), "10 belts, 10 cloaks, 10 straps", "(the press queues it in full)")
	return w, Queue, All
end

T.case("6c all belts made: a second press adds no straps for them", function()
	local w, Queue, All = WithStraps()
	Make(w, Queue, STRAPS, 4)
	Queue.Remove(w.Entry(STRAPS))          -- (the other straps came from elsewhere)
	Make(w, Queue, BELTS, 10)
	Queue.Remove(w.Entry(CLOAKS))
	T.eq(w.Button().text, "Queue the Plan", "(the cloaks are missing)")
	w.Button().onClick()
	T.eq(All(), "0 belts, 10 cloaks, 0 straps", "the cloaks come back, and no straps: every belt is made")
	T.eq(w.Button().text, "Plan Queued", "and the button says so")
end)

T.case("6c some belts still to make: the straps missing do come back", function()
	local w, Queue, All = WithStraps()
	Make(w, Queue, STRAPS, 4)
	Queue.Remove(w.Entry(STRAPS))
	Make(w, Queue, BELTS, 3)
	Queue.Remove(w.Entry(CLOAKS))
	w.Button().onClick()
	T.eq(All(), "7 belts, 10 cloaks, 6 straps", "the cloaks, and the six strap crafts not made")
end)

-- ---- what must not change -----------------------------------------------------------------------------------------------
T.case("pressed twice: refused, and nothing is doubled", function()
	local w = World()
	local b = w.Button()
	b.onClick()
	w.printed = nil
	b.onClick()                    -- (the same button, before it is drawn again)
	T.eq(w.Queued(), "10 belts, 10 cloaks", "the counts stay")
	T.ok(tostring(w.printed):find("Plan already queued", 1, true), "the chat says it is queued already")
	b = w.Button()
	T.eq(b.text, "Plan Queued", "drawn again: Plan Queued")
	b.onClick()
	T.eq(w.Queued(), "10 belts, 10 cloaks", "a press on that: the counts stay")
end)

T.case("more in the queue than the plan has: still queued", function()
	local w, Queue = Planned()
	T.ok(Queue.SetCount(w.Entry(BELTS), 12), "(twelve belts)")
	T.eq(w.Button().text, "Plan Queued", "twelve belts of ten: queued")
	w.Button().onClick()
	T.eq(w.Queued(), "12 belts, 10 cloaks", "a press adds nothing")
end)

DaylightRecipesDB, DaylightRecipesProfitDB = nil, nil
return T.done()
