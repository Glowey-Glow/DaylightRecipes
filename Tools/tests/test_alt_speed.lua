-- Alts: how much work the Route page and the Gathering page do with 0, 1, 10 and 50 alts and 110 lists (100 closed, 10 open), when
-- nothing changed, after a bag change and after a mail event. The bounds are DDS-01's, set before the first run.
-- WORK IS COUNTED, not timed: the steps of every ipairs and pairs loop, the comparisons AltSources sorts with, and the calls of the
-- functions in WATCHED. The same on every machine and every run. Not counted: numeric loops, string work. The times (T.Clock) are
-- printed (SAY, and the ok line) and fail nothing.
--   A1 no alts and no lists: no more work than without the new files (an event: at most EXTRA loop steps more, however many
--      items it is about), and the same page
--   A2 nothing changed: the alt index isn't made again      A3 a bag change, a mail event, then one draw: made once
--   A4 the Route page on show through a bag change, drawn whenever the addon asks: made once a draw at most, and two of both at most
--   A5 from 10 to 50 alts: about five times the work, for alts that can gather the materials and for alts that can't
-- Each of them with gathering lists alone, and once more with craft lists (ALTS_STAGE34.md, section 5): every other pair of the 110 is a
-- Pre-Craft List then, Main and the alts know a recipe for each of the 12 materials, Main has its open craft lists in the queue, and the
-- Professions page, the one that draws them, is drawn too. (A1 has no lists: the same recipes, and nobody to send to.)
-- The index is AltSources.lua's own local (its Index): made anew at the first question after Store.version changed, and only then does
-- it ask Store.Alts, so those calls are what is counted. The version is raised by Store.lua itself, and only by a reading of the bags or
-- the inbox that differs from the last one: so every change here does (BagChange and MailEvent stop the test when it wasn't raised).
-- Real: Store, Origins, Calc, Prices, Shop, WorkLists, Zone, Gathering, Can, AltSources, AltLines, WorkListPage, Pages, Queue, RoutePage,
-- GatherPage. The test's own: the plan (mocks_page.lua's, with 12 herbs), one zone, the alts (one saved record, copied), the lists, and
-- the window: its redraws as Core.lua has them (ChangedSoon, 0.12 s), asked for on the Route page alone (Window.ShowingPlan).
-- (test_worklists_flow.lua's Full, a test file can't load another; a change there belongs here too.)
-- WHAT THIS CAN'T SHOW: what drawing costs in the game. The page's doc here only notes what is drawn.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global

-- ---- the counters --------------------------------------------------------------------------------------------------------
-- (In place before any of the addon's files is loaded. STEPS nil: nothing is counted.)
local STEPS, SORTS, CALLS, DEPTH = nil, 0, nil, 0
do
	local ipairs0, next0, sort0 = ipairs, next, table.sort
	local step0 = ipairs0({})
	local function IStep(t, i)
		local k, v = step0(t, i)
		if k ~= nil and STEPS then STEPS = STEPS + 1 end
		return k, v
	end
	local function PStep(t, key)
		local k, v = next0(t, key)
		if k ~= nil and STEPS then STEPS = STEPS + 1 end
		return k, v
	end
	local pairs0 = pairs
	ipairs = function(t)
		local f, s, c = ipairs0(t)
		return STEPS and IStep or f, s, c
	end
	pairs = function(t)
		local f, s, c = pairs0(t)
		return STEPS and PStep or f, s, c
	end
	-- (Only inside AltSources: the lists' own sorts, 110 at a time, would hide those of the alts.)
	table.sort = function(t, less)
		if not (STEPS and less and DEPTH > 0) then return sort0(t, less) end
		return sort0(t, function(a, b)
			SORTS = SORTS + 1
			return less(a, b)
		end)
	end
end

local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local function Nothing() end
local CHUNKS = {}
local function Load(file, ns)
	if not CHUNKS[file] then
		local f, why = loadfile(ADDON_ROOT .. "/" .. file)
		if not f then error("not there yet: " .. file .. " (" .. tostring(why) .. ")", 0) end
		CHUNKS[file] = f
	end
	CHUNKS[file]("DaylightRecipes", ns)
end
local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end

-- The functions counted; true: AltSources' own, inside which a call of Store.Alts is the index made anew.
local WATCHED = { { "Store", "Alts" }, { "Store", "Count" }, { "Shop", "Promised" }, { "Shop", "PromisedBy" }, { "RoutePage", "RouteMaterials" },
	{ "WorkLists", "From" }, { "WorkLists", "For" }, { "WorkLists", "Status" }, { "AltSources", "For", true }, { "AltSources", "Assist", true },
	{ "AltSources", "Zone", true }, { "AltSources", "Able", true }, { "AltSources", "Check", true } }
-- (Those a page calls without the new files too.)
local OLD = { "Store.Count", "RoutePage.RouteMaterials" }
local function Leave(inside, ...)
	if inside then DEPTH = DEPTH - 1 end
	return ...
end
local function Watch(ns)
	for _, w in ipairs(WATCHED) do
		local owner, name, inside = ns[w[1]], w[2], w[3]
		local fn = owner and owner[name]
		if fn then
			local key = w[1] .. "." .. name
			owner[name] = function(...)
				if CALLS then
					CALLS[key] = (CALLS[key] or 0) + 1
					if key == "Store.Alts" and DEPTH > 0 then CALLS.index = CALLS.index + 1 end
				end
				if inside then DEPTH = DEPTH + 1 end
				return Leave(inside, fn(...))
			end
		end
	end
end
-- What fn does: { steps, sorts, index (how often it was made), draws, most (the index made in any one draw), [function] = calls }.
local function Count(fn)
	STEPS, SORTS, CALLS, DEPTH = 0, 0, { index = 0, draws = 0, most = 0 }, 0
	local ok, err = pcall(fn)
	local out = CALLS
	out.steps, out.sorts = STEPS, SORTS
	STEPS, CALLS, DEPTH = nil, nil, 0
	if not ok then error(err, 0) end
	return out
end
-- Milliseconds one fn() takes: the best of 3 times 10.
local function Time(fn)
	local best
	for _ = 1, 3 do
		local began = T.Clock()
		for _ = 1, 10 do fn() end
		local took = T.Clock() - began
		if not best or took < best then best = took end
	end
	return best * 100
end

-- ---- the world -----------------------------------------------------------------------------------------------------------
local MAIN, MOO, GONE = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000FFFF"
local HERBALISM, LINE, DAY = 182, 197, 86400
local SMITH, ORE, MAKES = 164, 50100, 100      -- (with craft lists: material i is made by recipe MAKES + i, of one ore)
local MATERIALS, CLOSED, OPEN, NEED = 12, 100, 10, 40
local ITEMS, IS_HERB = {}, {}
for i = 1, MATERIALS do
	ITEMS[i] = 50000 + i
	IS_HERB[ITEMS[i]] = true
end
local function AltGuid(i) return ("Player-1-%08X"):format(4096 + i) end

local WHO, HELD, INBOX = nil, {}, {}
local NAMES = { [MAIN] = "Main", [MOO] = "Moo" }
GetCurrentRegion = function() return 1 end
RegionalUniqueNamesEnabled = function() return true end
C_GameRules = { IsGameRuleActive = function() return false end }
Enum = Enum or {}
Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
GetRealmName = function() return "" end
UnitGUID = function() return WHO end
UnitName = function() return NAMES[WHO] end
UnitClass = function() return "Mage", "MAGE" end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
C_Map = { GetMapInfo = function() return { name = "Desolace", mapType = 3 } end, GetBestMapForUnit = function() return 1443 end }
-- (Main is at the top of Herbalism, so its Gathering page works out no leveling zones: they have nothing to do with alts.)
GetProfessions = function() return 1 end
GetProfessionInfo = function()
	local skill, max = 100, 150
	if WHO == MAIN then skill, max = 300, 300 end
	return "Herbalism", 136246, skill, max, 0, 0, HERBALISM
end
-- (Everything held is in the first bag, a slot an item.)
local function Slots(bag)
	local out = {}
	for item, n in pairs(bag == 0 and HELD[WHO] or {}) do out[#out + 1] = { itemID = item, stackCount = n } end
	table.sort(out, function(a, b) return a.itemID < b.itemID end)
	return out
end
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #Slots(bag) + 1 or 0 end
C_Container.GetContainerItemInfo = function(bag, slot) return Slots(bag)[slot] end
-- (INBOX[guid] = { { sender, item, n }, ... }.)
local function Letters() return INBOX[WHO] or {} end
function GetInboxNumItems() return #Letters(), #Letters() end
function GetInboxHeaderInfo(i)
	local l = Letters()[i]
	if l then return nil, nil, l.sender, "Herbs", 0, 0, 30, 1, false, false, false, true, false end
end
function GetInboxItem(i, j)
	local l = Letters()[i]
	if l and j == 1 then return "Item " .. l.item, l.item, 136240, l.n end
end
function GetInboxInvoiceInfo() return nil end
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"

-- The route: two steps of six herbs each, 40 of each, none held.
local function ThePlan()
	local plan = PG.Plan()
	for s = 1, 2 do
		local step = plan.steps[s]
		step.crafts, step.perCraft.mats = NEED, {}
		step.all.need, step.all.have, step.all.src = {}, {}, {}
		for i = 1, MATERIALS / 2 do
			local item = ITEMS[(s - 1) * MATERIALS / 2 + i]
			step.perCraft.mats[i] = { item, 1 }
			step.all.need[item], step.all.src[item] = NEED, { none = NEED }
		end
	end
	return plan
end

local on = {}      -- the frames of the session's files that read the game
local function Logout()
	T.run(10)
	for _, list in pairs(EVENTS) do for _, f in ipairs(on) do list[f] = nil end end
	on = {}
end
-- That character logs in. need: the Herbalism the 12 herbs ask. without: none of the new files. craft: it is a smith too, who knows a recipe
-- for each of the 12.
local NEW = { ["Data/WorkLists.lua"] = true, ["Modules/AltSources.lua"] = true, ["UI/AltLines.lua"] = true, ["UI/WorkListPage.lua"] = true }
local function Login(guid, need, without, craft)
	Logout()
	WHO = guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	GAME.queue, GAME.bags, GAME.queueBy, GAME.vendorPrice, GAME.removed = {}, {}, nil, {}, {}
	local ns, frames, plain = {}, {}, CreateFrame
	local function Heard(file)
		if without and NEW[file] then return end
		CreateFrame = function(...)
			local f = plain(...)
			frames[#frames + 1] = f
			return f
		end
		local ok, err = pcall(Load, file, ns)
		CreateFrame = plain
		if not ok then error(err, 0) end
	end
	Bootstrap(ns)
	LoadGloweyLib(ns)
	ns.Faction = function() return "A" end
	ns.state = { mode = "win", line = LINE, skill = 150, max = 300, linked = false }
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	local mats, flat = {}, {}
	for i, item in ipairs(ITEMS) do
		mats[i] = { item, 1 }
		flat[2 * i - 1], flat[2 * i] = item, 1
	end
	ns.Recipes = { [1] = { 171, { 1, 2, 3, 4 }, flat, { 9999, 1 } } }
	local makers = {}
	for i = 1, craft and MATERIALS or 0 do
		ns.Recipes[MAKES + i] = { SMITH, { 1, 2, 3, 4 }, { ORE, 1 }, { ITEMS[i], 1 } }
		makers[ITEMS[i]] = { MAKES + i }
	end
	ns.Tips = { LineName = function(line) return line == HERBALISM and "Herbalism" or line == 171 and "Alchemy" or line == SMITH and "Blacksmithing" or "Tailoring" end }
	ns.Win, ns.CostItems, ns.FocusNames, ns.Ask = {}, {}, {}, Nothing
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing }
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function() return 0 end, Make = Nothing }
	ns.Where = { Npc = Nothing, Go = Nothing, KnownSet = function() return {} end, Required = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end }
	ns.GatherLoot, ns.GatherNodes, ns.GatherMobs = {}, {}, {}
	local spawns = {}
	for i, item in ipairs(ITEMS) do
		ns.GatherLoot["herb" .. i] = { item, 100, 1 }
		ns.GatherNodes[10 + i] = { need, "herb" .. i, HERBALISM, "Herb " .. i }
		spawns[10 + i] = { 40, "" }
	end
	ns.GatherZones = { [1443] = { lo = 30, hi = 39, w = 4000, h = 3000, map = 1, nodes = spawns, mobs = {} } }
	ns.RouteData = { Gather = function(item) return IS_HERB[item] and "herb" or nil end, KIND_LINE = { herb = HERBALISM },
		Makers = function(item) return makers[item] or {} end }
	Load("Locales/Locales.lua", ns)
	ns.Store = nil
	Heard("Store.lua")
	Heard("Origins.lua")
	for _, file in ipairs({ "Calc.lua", "Prices.lua", "Shop.lua" }) do Load(file, ns) end
	AfterLoad(ns)
	local ore = { { ORE, 1 } }
	ns.Calc.Materials = function(spell) return spell == 1 and mats or spell > MAKES and ore or {} end
	ns.Calc.Output, ns.Calc.VendorStock = Nothing, Nothing
	if craft then ns.Calc.Output = function(spell) if spell > MAKES then return ITEMS[spell - MAKES], 1 end end end
	ns.Calc.PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end
	ns.Calc.PlanCost = function() return nil, false, "none" end
	ns.Prices.CanCheck, ns.Prices.Checking = function() return false end, Nothing
	PG.Doc(ns)
	for _, file in ipairs({ "Data/WorkLists.lua", "Zone.lua", "Gathering.lua", "Can.lua", "Modules/AltSources.lua", "RouteGuide.lua" }) do
		if not (without and NEW[file]) then Load(file, ns) end
	end
	PG.Route(ns, { [LINE] = ThePlan() })
	-- (Route Needs on the Gathering page: the first six. The queue, below, needs all twelve.)
	local needs = {}
	for i = 1, MATERIALS / 2 do needs[ITEMS[i]] = { need = NEED, have = 0, lines = { [LINE] = NEED } } end
	ns.Route.Needs = function() return needs end
	for _, file in ipairs({ "WindowPreview.lua", "Pages.lua", "Queue.lua", "RoutePage.lua", "UI/AltLines.lua" }) do
		if not (without and NEW[file]) then Load(file, ns) end
	end
	Heard("UI/WorkListPage.lua")
	Load("GatherPage.lua", ns)
	ns.GatherPage.Mine = function() return { { game = HERBALISM, line = HERBALISM, name = "Herbalism", skill = 300, max = 300 } } end
	Watch(ns)

	-- The window: w.live, the page on show, drawn again as Core.lua's Changed and ChangedSoon do.
	local w, queued, soon = { ns = ns }, false, false
	ns.ShowingPlan = function() return w.live ~= nil end
	ns.Changed = function()
		if queued or not w.live then return end
		queued = true
		C_Timer.After(0, function()
			queued = false
			if w.live then w.live() end
		end)
	end
	ns.ChangedSoon = function()
		if soon then return end
		soon = true
		C_Timer.After(0.12, function()
			soon = false
			ns.Changed()
		end)
	end
	on = frames
	for _, f in ipairs(frames) do
		local heard = f:GetScript("OnEvent")
		if heard and EVENTS.PLAYER_LOGIN and EVENTS.PLAYER_LOGIN[f] then heard(f, "PLAYER_LOGIN") end
	end
	ns.Store.SaveGathering()     -- (Core.lua's call at login)
	if craft then
		local known = {}
		for i = 1, MATERIALS do known[MAKES + i] = true end
		ns.Store.SaveProfession(SMITH, 300, 300)
		ns.Store.SaveKnown(SMITH, known)
	end
	T.run(10)

	-- (A numeric loop: the test's own steps aren't the addon's, and with the new files there is a frame more to tell.)
	local function Tell(event)
		for i = 1, #on do
			local f = on[i]
			local heard = f:GetScript("OnEvent")
			if heard and EVENTS[event] and EVENTS[event][f] then heard(f, event) end
		end
	end
	-- Runs fn, which has to make Store.lua raise its version.
	local function Raises(what, fn)
		local before = ns.Store.version
		fn()
		if ns.Store.version <= before then error("FAILED: " .. what .. " didn't raise Store.version: nothing changed, so nothing is measured", 0) end
	end
	-- One more or one less of each of the first `items` materials in the bags, and the events' timers run out. (Bags and mail each
	-- have a turn of their own: with one for both, a bag change after a mail event left the bags as they were.)
	local items, bagTurn, mailTurn = 1, 0, 0
	function w.Items(n) items = n end
	function w.BagChange()
		bagTurn = bagTurn + 1
		local bags = {}
		for i = 1, items do bags[ITEMS[i]] = 3 + bagTurn % 2 end
		HELD[MAIN] = bags
		Raises("a bag change", function()
			Tell("BAG_UPDATE_DELAYED")
			T.run(5)
		end)
	end
	-- The mailbox opened, with other letters in it than last time (one an item), read and closed; nothing taken.
	function w.MailEvent()
		mailTurn = mailTurn + 1
		local letters = {}
		for i = 1, items do letters[i] = { sender = NAMES[AltGuid(1)] or "Buddy", item = ITEMS[i], n = 1 + mailTurn % 2 } end
		INBOX[MAIN] = letters
		Raises("a mail event", function()
			Tell("MAIL_SHOW")
			Tell("MAIL_INBOX_UPDATE")
			T.run(1)
			Tell("MAIL_CLOSED")
			T.run(5)
		end)
	end
	-- A page, every fold open, with one memory for all its draws. Gives the doc it drew on.
	function w.Page(which)
		local memory = { fold = setmetatable({}, { __index = function() return true end }) }
		return function()
			local d = PG.NewDoc()
			d.state = memory
			local before = CALLS and CALLS.index
			if CALLS then CALLS.draws = CALLS.draws + 1 end
			if which == "Route" then
				ns.RoutePage.Draw(d, { redraw = Nothing }, LINE)
			elseif which == "Gathering" then
				ns.GatherPage.PartPage(d)
			elseif ns.WorkListPage then
				ns.WorkListPage.Professions(d)
			end
			if CALLS then CALLS.most = math.max(CALLS.most, CALLS.index - before) end
			return d
		end
	end
	return w
end

-- 110 lists: every other one from Main, the rest to it; the last 10 open, 5 of a material each. The alts in turn; with none, a character
-- that is no more. craft: two of every four are craft lists, one each way.
local function Lists(alts, craft)
	local lists = {}
	for id = 1, CLOSED + OPEN do
		local other, mine, over = alts > 0 and AltGuid((id - 1) % alts + 1) or GONE, id % 2 == 1, id <= CLOSED
		local name = NAMES[other] or "Nobody"
		local crafted, nth = craft and id % 4 >= 2, (id - 1) % MATERIALS + 1
		lists[id] = { id = id, v = 1, kind = crafted and "craft" or "gather", from = mine and MAIN or other, to = mine and other or MAIN, fromName = mine and "Main" or name,
			toName = mine and name or "Main", rules = "US-PvE", faction = "A", made = GAME.clock - 2 * DAY, seen = GAME.clock - 2 * DAY,
			closed = over and GAME.clock - DAY or nil, why = over and "done" or nil,
			items = { { item = ITEMS[nth], spell = crafted and MAKES + nth or nil, want = 5, asked = 5, done = over and 5 or 0, sent = over and 5 or 0, got = over and 5 or 0 } } }
	end
	return { v = 1, next = CLOSED + OPEN + 1, lists = lists }
end

local PAGES, CRAFT_PAGES = { "Route", "Gathering" }, { "Route", "Gathering", "Professions" }
local function PagesOf(o) return o and o.craft and CRAFT_PAGES or PAGES end
local ACTIONS = { "redraw", "bag", "mail" }
local SAID, KEPT = {}, {}
-- What the pages do with that many alts. o: cannot (the herbs ask more than any alt has), craft (craft lists too), nolists, without (none of the
-- new files), items (how many materials a bag change and a mail event are about; left out: 1).
-- Worked out once. For each page { redraw, bag, mail (Count's; the last two with one draw after them), again (a redraw after both),
-- text }, and for the Route page { liveBag, liveMail }: on show all the while, drawn when the addon asks.
local function Got(alts, o)
	o = o or {}
	local key = ("%d alts%s%s%s%s%s"):format(alts, o.cannot and " that can't" or "", o.craft and ", crafts too" or "", o.nolists and ", no lists" or ", 110 lists", o.without and ", without the new files" or "",
		o.items and ", " .. o.items .. " items" or "")
	if KEPT[key] then return KEPT[key], key end
	local need = o.cannot and 300 or 1
	DaylightRecipesDB, HELD, INBOX = {}, {}, {}
	Login(MOO, need, o.without, o.craft)
	local db = DaylightRecipesDB
	local record = db.chars[MOO]
	T.ok(record and record.gather and record.gather[HERBALISM] and record.level == 60, "(an alt's record to copy)")
	db.chars = {}
	for i = 1, alts do
		local c = Copy(record)
		c.name = "Alt" .. i
		NAMES[AltGuid(i)] = c.name
		db.chars[AltGuid(i)] = c
	end
	if not o.nolists then db.workLists = Lists(alts, o.craft) end
	local w = Login(MAIN, need, o.without, o.craft)
	local n = 0
	for _ in pairs(w.ns.Store.Alts()) do n = n + 1 end
	T.eq(n, alts, "(" .. key .. ": as many as Store.Alts has)")
	w.Items(o.items or 1)
	w.ns.Queue.Add(1, 60)
	if o.craft and not o.nolists then
		-- (As Add to Queue does for each of Main's open craft lists.)
		local queued = 0
		for _, l in ipairs(w.ns.WorkLists.For()) do
			if l.kind == "craft" and not l.closed then
				w.ns.Queue.Add(l.items[1].spell, 5, { list = l.id, item = l.items[1].item })
				queued = queued + 1
			end
		end
		T.ok(queued > 0, "(" .. key .. ": craft lists for Main, queued)")
	end
	T.run(5)
	local got = {}
	for _, page in ipairs(PagesOf(o)) do
		local draw, r, times = w.Page(page), {}, {}
		local act = { redraw = draw, bag = function() w.BagChange() draw() end, mail = function() w.MailEvent() draw() end }
		-- (Warm: the gathering data's own index, and what is kept until something changes.)
		w.BagChange()
		w.MailEvent()
		draw()
		r.text = table.concat(draw():Texts(), "\n")
		for _, a in ipairs(ACTIONS) do r[a] = Count(act[a]) end
		r.again = Count(draw)
		if page == "Route" then
			w.live = draw
			r.liveBag, r.liveMail = Count(w.BagChange), Count(w.MailEvent)
			w.live = nil
		end
		for i, a in ipairs(ACTIONS) do
			times[i] = ("%s %.2f ms"):format(a, Time(act[a]))
			SAY("ALTS", ("%s | %s | %s | %s, %d loop steps, %d comparisons, index made %d times, From %d, For %d"):format(page, key, a, times[i], r[a].steps, r[a].sorts,
				r[a].index, r[a]["WorkLists.From"] or 0, r[a]["AltSources.For"] or 0))
		end
		SAID[#SAID + 1] = page .. ", " .. key .. ": " .. table.concat(times, ", ")
		got[page] = r
	end
	T.noErrors(key)
	KEPT[key] = got
	return got, key
end
local MANY = { 0, 1, 10, 50 }
local WAYS = { {}, { cannot = true }, { craft = true } }
-- How often AltSources was asked anything. (Each of its functions asks Index first.)
local function Asked(r)
	local n = 0
	for i = 1, #WATCHED do
		local w = WATCHED[i]
		if w[3] then n = n + (r[w[1] .. "." .. w[2]] or 0) end
	end
	return n
end
-- After a change and one draw the index was made exactly once, when anything was asked of it: more is work done twice, less a counter
-- that doesn't see it. On the Route page something always is.
local function MadeOnce(r, page, what)
	local asked = Asked(r)
	if page == "Route" then T.ok(asked > 0, what .. ": AltSources is asked") end
	T.eq(r.index, asked > 0 and 1 or 0, what .. ": index made, asked " .. asked .. " times")
end

-- (A page that draws nothing of the alts is quick: without this the bounds under it mean nothing.)
T.case("A0 the pages show the alts and the lists", function()
	for _, o in ipairs(WAYS) do
		local got, key = Got(10, o)
		if o.craft then
			T.ok(got.Professions.text:find("Pre-Craft List From Alt", 1, true) ~= nil, key .. ": the Professions page has the craft lists sent to Main")
			T.ok(got.Professions.text:find("Waiting on Alt", 1, true) ~= nil, key .. ": and those Main sent")
		end
		T.ok(got.Route.text:find("Alt1", 1, true) ~= nil, key .. ": the Route page names an alt")
		T.ok(got.Route.text:find("Waiting on Alt", 1, true) ~= nil, key .. ": and whom it waits for")
		T.ok(got.Gathering.text:find("Gathering List From Alt", 1, true) ~= nil, key .. ": the Gathering page has the lists sent to Main")
		T.ok(got.Gathering.text:find("Waiting on Alt", 1, true) ~= nil, key .. ": and whom its materials wait for")
		T.ok(got.Route.redraw.steps > 0 and got.Route.redraw.sorts > 0 and (got.Route.redraw["AltSources.For"] or 0) > 0, key .. ": the counters count")
		T.ok(got.Route.bag.index > 0, key .. ": the index made anew after a change is seen")
	end
end)

-- (DDS-01's ruling: an event may cost a small fixed number of loop steps more, never more for more items. A redraw: none.)
-- FAULT: the route's materials added up, or every item looked at, before asking whether there is an alt or a list.
local EXTRA = 5
T.case("A1 no alts and no lists: no more work than without the new files, and the same page", function()
	for _, craft in ipairs({ false, true }) do
		craft = craft or nil
		local more, how = {}, craft and ", crafts too" or ""      -- more[items][page .. action] = loop steps over those without the new files
		for _, items in ipairs({ 1, MATERIALS }) do
			local with = Got(0, { nolists = true, items = items, craft = craft })
			local without = Got(0, { nolists = true, without = true, items = items, craft = craft })
			more[items] = {}
			for _, page in ipairs(PAGES) do
				T.eq(with[page].text, without[page].text, page .. ", " .. items .. " items" .. how .. ": the same words")
				for _, a in ipairs(ACTIONS) do
					local new, old, what = with[page][a], without[page][a], ("%s, %s, %d items%s"):format(page, a, items, how)
					more[items][page .. a] = new.steps - old.steps
					T.ok(new.steps <= old.steps + (a == "redraw" and 0 or EXTRA), ("%s: %d loop steps, %d without the new files"):format(what, new.steps, old.steps))
					for _, name in ipairs(OLD) do
						T.ok((new[name] or 0) <= (old[name] or 0), ("%s: %s %d times, %d without the new files"):format(what, name, new[name] or 0, old[name] or 0))
					end
				end
			end
		end
		for _, page in ipairs(PAGES) do
			for _, a in ipairs(ACTIONS) do
				local one, all = more[1][page .. a], more[MATERIALS][page .. a]
				T.ok(all <= one, ("%s, %s%s: %d loop steps more with 1 item, %d with %d"):format(page, a, how, one, all, MATERIALS))
			end
		end
	end
end)

-- FAULT: the index keyed on anything a draw changes, or not kept at all.
T.case("A2 a page drawn again with nothing changed: the alt index isn't made again", function()
	for _, alts in ipairs(MANY) do
		for _, o in ipairs(WAYS) do
			local got, key = Got(alts, o)
			for _, page in ipairs(PagesOf(o)) do
				-- (The same page's draw after a change does make it: none counted here is none made.)
				MadeOnce(got[page].bag, page, "(" .. page .. ", " .. key .. ", after a bag change)")
				if page == "Route" then T.ok(Asked(got[page].redraw) > 0 and Asked(got[page].again) > 0, page .. ", " .. key .. ": AltSources is asked") end
				T.eq(got[page].redraw.index, 0, page .. ", " .. key .. ": made")
				T.eq(got[page].again.index, 0, page .. ", " .. key .. ", after a bag change and a mail event: made")
			end
		end
	end
end)

-- FAULT: Store.version raised by the draw itself (a list marked as seen in every draw).
T.case("A3 a bag change or a mail event, then one draw: the alt index is made once", function()
	for _, alts in ipairs(MANY) do
		for _, o in ipairs(WAYS) do
			local got, key = Got(alts, o)
			for _, page in ipairs(PagesOf(o)) do
				for _, a in ipairs({ "bag", "mail" }) do
					T.eq(got[page][a].draws, 1, "(one draw)")
					MadeOnce(got[page][a], page, ("%s, %s, %s"):format(page, key, a))
				end
			end
		end
	end
end)

-- (The real page is drawn again: Store.lua's Soon asks ns.ChangedSoon after a reading that changed, while Window.ShowingPlan, which the
-- Route page is. Two draws are 5.8.1's own, without the alts: the bags are read 0.5 s after the event (Store.lua, Soon), and Origins.Settle
-- books the change 0.3 s after that. Each raises Store.version and asks for a draw, and Core.lua's 0.12 s don't join the two. The index is
-- made anew after each raise, so the bound (DDS-01's ruling) is one a draw, and two draws and two made for the whole change. A third of
-- either is the alts' own doing and fails. A mail event's figures are printed only: no bound was set for it.)
-- FAULT: Store.version raised once more by the new files after a bag change, with a draw asked for.
local PER_CHANGE = 2
T.case("A4 the Route page on show through one bag change: the alt index is made once a draw at most, two draws at most", function()
	local missed = {}
	for _, alts in ipairs(MANY) do
		for _, o in ipairs({ {}, { craft = true } }) do
			local got, key = Got(alts, o)
			local bag, mail = got.Route.liveBag, got.Route.liveMail
			SAY("ALTS", ("Route on show | %s | a bag change: %d draws, index made %d times | a mail event: %d draws, index made %d times"):format(key,
				bag.draws, bag.index, mail.draws, mail.index))
			T.ok(bag.draws >= 1, key .. ": it is drawn again")
			if bag.most > 1 or bag.index > bag.draws or bag.index > PER_CHANGE or bag.draws > PER_CHANGE then
				missed[#missed + 1] = ("%s: made %d times in %d draws, %d in one"):format(key, bag.index, bag.draws, bag.most)
			end
		end
	end
	T.eq(table.concat(missed, " | "), "", "over once a draw, or over two for the change")
end)

-- (What 40 more alts add, beside what the 9 from 1 to 10 add: 4.4 times when each costs the same, about 24 when each costs as much as there
-- are others. The bound: half as much again as the first. What the lists and the page cost whatever the alts drops out. Sorting n alts takes
-- n log n comparisons, so those are held to that, with the same half more.)
-- FAULT: for each alt, every alt's answer gone through again.
local STEPS_BOUND = 1.5 * (50 - 10) / (10 - 1)
local SORTS_BOUND = 1.5 * (50 * math.log(50)) / (10 * math.log(10))
T.case("A5 from 10 alts to 50 the work grows with their number, not with its square", function()
	local missed = {}
	for _, o in ipairs(WAYS) do
		local one, ten, fifty = Got(1, o), Got(10, o), Got(50, o)
		for _, page in ipairs(PagesOf(o)) do
			for _, a in ipairs(ACTIONS) do
				local what = page .. ", " .. a .. (o.cannot and ", alts that can't" or ", alts that can") .. (o.craft and ", crafts too" or "")
				local first, more = ten[page][a].steps - one[page][a].steps, fifty[page][a].steps - ten[page][a].steps
				local few, many = ten[page][a].sorts, fifty[page][a].sorts
				SAY("ALTS", ("%s | loop steps with 1, 10, 50 alts: %d, %d, %d | comparisons with 10, 50: %d, %d"):format(what, one[page][a].steps,
					ten[page][a].steps, fifty[page][a].steps, few, many))
				if more > STEPS_BOUND * math.max(first, 1) then
					missed[#missed + 1] = ("%s: 9 more alts add %d loop steps, 40 more add %d, over %.1f times"):format(what, first, more, STEPS_BOUND)
				end
				if many > SORTS_BOUND * math.max(few, 1) then
					missed[#missed + 1] = ("%s: %d comparisons with 10 alts, %d with 50, over %.1f times"):format(what, few, many, SORTS_BOUND)
				end
			end
		end
	end
	T.eq(table.concat(missed, " | "), "", "over the bound")
end)

for _, line in ipairs(SAID) do SAY("ALTS", line) end
return T.done() .. ", a page after each: " .. table.concat(SAID, "; ")
