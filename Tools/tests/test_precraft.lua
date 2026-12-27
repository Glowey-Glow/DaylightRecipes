-- Alts: a Pre-Craft List from sending to arriving, from CLAUDE_TEAM/ALTS_STAGE34.md, sections 1, 3 and 5 (tests 2 to 6 and 10 to 12), and
-- the rulings of ALTS_WAVE1.md. Written from the plan, before the code.
--   C2 crafts from units, a second press, casts      C3 the alt's own recipes don't take the sender's parts
--   C4 crafted and mailed goods in one settle        C5 what was held before the list
--   C6 one item on a gathering and a craft list      C7 a cast's goods before, with and after the craft note
--   C8 a note whose goods never came                 C9 presses twice, on both kinds of lists
--   C10 the sender's buy list                        C11 cancelled, lowered or declined
--   C12 refusals, and a damaged saved list           C13 the order of the presses
--   C14 the profession unlearned                     C15 the whole way, from the Route page to the mailbox
--   C16 to C19 (ruling 6 of 5b) whose work a cast is: its own entry's, the list's, by hand, a route's
--   C20 to C22 (ruling 7) made with the bank or the mailbox open; marked as sent there
--   C23 (ruling 8) sent again with another recipe   C24 Add to Queue after some were made at an open bank or mailbox
--   C25 an inbox update after the mailbox closed, or before it opened
-- Real: Store, Origins, Calc (Materials and Output over the recipes below), Shop, WorkLists, Zone, Gathering, Can, Character, AltSources, Queue,
-- Craft (a cast is the game's own two events, and what they set off), Pages, RoutePage, AltLines, WorkListPage. The test's own: the characters, their professions, five recipes, the bags, the letters, the
-- route's plan (mocks_page.lua's) and RouteData's word on what is gathered and who makes what.
-- WHAT THIS CAN'T SHOW: which comes first in the game, the cast's event or the bags' (C7 plays the orders); a yield that varies; the window.
-- (test_worklists_flow.lua's Full and Hands: a test file can't load another. A change there belongs here too.)
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local function Nothing() end
local function Load(file, ns)
	local f, why = loadfile(ADDON_ROOT .. "/" .. file)
	if not f then error("not there yet: " .. file .. " (" .. tostring(why) .. ")", 0) end
	f("DaylightRecipes", ns)
end
local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end

-- ---- the world -----------------------------------------------------------------------------------------------------------
local MAIN, MOO = "Player-1-0000000A", "Player-1-0000000B"
local NAMES = { [MAIN] = "Main", [MOO] = "Moo" }
local HERBALISM, SMITH, TAILOR = 182, 164, 197
local ORE, PART, BOTH, GADGET, COAT = 2770, 990101, 990102, 990103, 990104
-- TWO makes the part two at a time of 3 ore; ONE one at a time of 5; OWN, the alt's own, takes 4 parts; SEW, the sender's, takes 1;
-- BREW makes what is gathered too; WEAR takes that (Origins follows only what some recipe takes).
local TWO, ONE, OWN, BREW, SEW, WEAR = 990001, 990002, 990003, 990004, 990005, 990006
local SKILL = { 1, 2, 3, 4 }
local function Recipes()
	return { [TWO] = { SMITH, SKILL, { ORE, 3 }, { PART, 2 } }, [ONE] = { SMITH, SKILL, { ORE, 5 }, { PART, 1 } },
		[OWN] = { SMITH, SKILL, { PART, 4 }, { GADGET, 1 } }, [BREW] = { SMITH, SKILL, { ORE, 1 }, { BOTH, 1 } },
		[SEW] = { TAILOR, SKILL, { PART, 1 }, { COAT, 1 } }, [WEAR] = { TAILOR, SKILL, { BOTH, 1 }, { COAT, 1 } } }
end
local LINES = { [HERBALISM] = "Herbalism", [SMITH] = "Blacksmithing", [TAILOR] = "Tailoring" }

local WHO, HELD, INBOX = nil, {}, {}
local PROFS, KNOWN = {}, {}      -- [guid] = { line, ... }; the Blacksmithing recipes Moo has read (nil: never read)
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
C_Map = { GetMapInfo = function() return { name = "Desolace", mapType = 3 } end }
GetProfessions = function()
	local list = PROFS[WHO] or {}
	return list[1] and 1 or nil, list[2] and 2 or nil
end
GetProfessionInfo = function(index)
	local line = (PROFS[WHO] or {})[index]
	if line then return LINES[line], 136246, 300, 300, 0, 0, line end
end
-- (The bags: a slot an item, all in the first bag.)
local function Slots(bag)
	local out = {}
	for item, n in pairs(bag == 0 and HELD[WHO] or {}) do out[#out + 1] = { itemID = item, stackCount = n } end
	table.sort(out, function(a, b) return a.itemID < b.itemID end)
	return out
end
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #Slots(bag) + 1 or 0 end
C_Container.GetContainerItemInfo = function(bag, slot) return Slots(bag)[slot] end
-- (INBOX[guid] = { { item, n }, ... }: every letter is Moo's.)
local function Letters() return INBOX[WHO] or {} end
function GetInboxNumItems() return #Letters(), #Letters() end
function GetInboxHeaderInfo(i)
	if Letters()[i] then return nil, nil, "Moo", "Parts", 0, 0, 30, 1, false, false, false, true, false end
end
function GetInboxItem(i, j)
	local l = Letters()[i]
	if l and j == 1 then return "Item " .. l[1], l[1], 136240, l[2] end
end
function GetInboxInvoiceInfo() return nil end
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"
-- (The trade skill, for Craft.lua: every recipe of the open profession learned, and as many as the bags make.)
C_TradeSkillUI = { GetRecipeInfo = function() return { learned = true } end, CraftRecipe = Nothing,
	GetCraftableCount = function(spell)
		local data, most = Recipes()[spell], nil
		for i = 1, #(data and data[3] or {}), 2 do
			local n = math.floor(((HELD[WHO] or {})[data[3][i]] or 0) / data[3][i + 1])
			most = math.min(most or n, n)
		end
		return most or 0
	end }

local on = {}      -- the frames of the session's files that read the game
local function Logout()
	T.run(10)
	for _, list in pairs(EVENTS) do for _, f in ipairs(on) do list[f] = nil end end
	on = {}
end
-- (The files' frames hear an event in the order they were made, or the other way round: no file says which the game keeps to.)
local BACKWARD = false
local function Tell(event, ...)
	for i = 1, #on do
		local f = on[BACKWARD and #on + 1 - i or i]
		local heard = f:GetScript("OnEvent")
		if heard and EVENTS[event] and EVENTS[event][f] then heard(f, event, ...) end
	end
end

-- That character logs in, with every file a list passes through.
local function Login(guid)
	Logout()
	WHO = guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	GAME.queue, GAME.bags, GAME.queueBy, GAME.vendorPrice, GAME.removed = {}, {}, nil, {}, {}
	GAME.clock = GAME.clock + 60
	local ns, frames, plain = {}, {}, CreateFrame
	local function Heard(file)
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
	local line = guid == MAIN and TAILOR or SMITH
	ns.Faction = function() return "A" end
	ns.state = { mode = "win", line = line, skill = 300, max = 300, linked = false }
	ns.HasData, ns.DATA_TITLE, ns.LINES = function() return true end, "Glowey's Recipes: Data", { [SMITH] = true, [TAILOR] = true }
	ns.Recipes = Recipes()
	ns.Tips = { LineName = function(l) return LINES[l] or "Profession" end }
	ns.Win, ns.CostItems, ns.FocusNames, ns.Ask = {}, {}, {}, Nothing
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing, ShowGather = Nothing,
		CraftChanged = Nothing }
	ns.Where = { Npc = Nothing, Go = Nothing, KnownSet = function() return {} end, Required = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end }
	ns.GatherLoot, ns.GatherMobs = { both = { BOTH, 100, 1 } }, {}
	ns.GatherNodes = { [10] = { 1, "both", HERBALISM, "Bothweed" } }
	ns.GatherZones = { [1443] = { lo = 30, hi = 39, w = 4000, h = 3000, map = 1, nodes = { [10] = { 40, "" } }, mobs = {} } }
	local makers = { [PART] = { TWO, ONE }, [BOTH] = { BREW } }
	ns.RouteData = { Gather = function(item) return item == BOTH and "herb" or nil end, KIND_LINE = { herb = HERBALISM },
		Makers = function(item) return makers[item] or {} end }
	Load("Locales/Locales.lua", ns)
	ns.Store = nil
	Heard("Store.lua")
	Heard("Origins.lua")
	for _, file in ipairs({ "Calc.lua", "Prices.lua", "Shop.lua" }) do Load(file, ns) end
	AfterLoad(ns)
	ns.Calc.VendorStock = Nothing
	ns.Calc.PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end
	ns.Calc.PlanCost = function() return nil, false, "none" end
	ns.Prices.CanCheck, ns.Prices.Checking = function() return false end, Nothing
	PG.Doc(ns)
	Heard("Character.lua")
	for _, file in ipairs({ "Data/WorkLists.lua", "Zone.lua", "Gathering.lua", "Can.lua", "Modules/AltSources.lua", "RouteGuide.lua" }) do Load(file, ns) end
	-- (The route: 48 parts for its first step, none held.)
	local plan = PG.Plan()
	local step = plan.steps[1]
	step.crafts, step.perCraft.mats = 48, { { PART, 1 } }
	step.all.need, step.all.have, step.all.src = { [PART] = 48 }, {}, { [PART] = { none = 48 } }
	PG.Route(ns, { [TAILOR] = plan })
	-- (Queue before Craft, as the .toc has them. Queue's own frame hears no event told here.)
	for _, file in ipairs({ "WindowPreview.lua", "Pages.lua", "Queue.lua" }) do Load(file, ns) end
	Heard("Craft.lua")
	for _, file in ipairs({ "RoutePage.lua", "UI/AltLines.lua" }) do Load(file, ns) end
	Heard("UI/WorkListPage.lua")
	on = frames
	-- (A login always the same way round: BACKWARD is for the casts.)
	local back = BACKWARD
	BACKWARD = false
	Tell("PLAYER_LOGIN")
	BACKWARD = back
	ns.Store.SaveGathering()     -- (Core.lua's call at login)
	if guid == MOO and KNOWN[MOO] then ns.Store.SaveKnown(SMITH, KNOWN[MOO]) end
	T.run(10)

	local w = { ns = ns, Store = ns.Store, O = ns.Origins, WL = ns.WorkLists, Queue = ns.Queue }
	-- What is in the bags now, read and settled.
	function w.Now(bags)
		if bags then HELD[WHO], w.Store.Char().bags = bags, Copy(bags) end
		w.Store.version = w.Store.version + 1
		w.O.Settle()
	end
	function w.Loot(item, n)
		w.O.Note("g", item, n)
		local bags = Copy(HELD[WHO] or {})
		bags[item] = (bags[item] or 0) + n
		w.Now(bags)
	end
	function w.BagsMoved() Tell("BAG_UPDATE_DELAYED") end
	-- A cast begun and done, by the game's two events alone: the queue and the lists hear of it as in the game.
	function w.Event(spell)
		Tell("UNIT_SPELLCAST_START", "player", "Cast-1", spell)
		Tell("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", spell)
	end
	-- What one craft takes and makes, in the bags; read a moment later (Store's 0.5 seconds).
	function w.Goods(spell, crafts)
		local data, bags = ns.Recipes[spell], Copy(HELD[WHO] or {})
		for i = 1, #data[3], 2 do bags[data[3][i]] = (bags[data[3][i]] or 0) - data[3][i + 1] * (crafts or 1) end
		bags[data[4][1]] = (bags[data[4][1]] or 0) + data[4][2] * (crafts or 1)
		for item, n in pairs(bags) do if n <= 0 then bags[item] = nil end end
		HELD[WHO] = bags
		w.BagsMoved()
	end
	-- `n` more of an item (less when below 0), in a way nothing says: a trade, a letter sent.
	function w.Moved(item, n)
		local bags = Copy(HELD[WHO] or {})
		bags[item] = (bags[item] or 0) + n
		if bags[item] <= 0 then bags[item] = nil end
		HELD[WHO] = bags
		w.BagsMoved()
	end
	-- An entry's craft button pressed: the whole entry, or `n`.
	function w.Press(entry, n)
		T.ok(ns.Craft.Make(entry.spell, n or entry.count, nil, entry), "(the press makes something)")
	end
	-- The player's own entry of a recipe (route: a route step's), or nil.
	function w.OwnEntry(spell)
		for _, e in ipairs(w.Queue.List()) do if e.spell == spell and e.list == nil then return e end end
	end
	function w.Sent(id) return w.WL.Get(id).items[1].sent end
	-- One cast by the game's events. order: "cast" (its event, then the bags': the same moment), "bags" (the other way round), "late" (the
	-- bags only once the cast's own settle has run: the order test_origins.lua and Origins.lua's own words give the game), "early" (the
	-- bags read and settled before the cast's event).
	function w.Cast(spell, order)
		order = order or "cast"
		if order == "bags" or order == "early" then
			w.Goods(spell)
			if order == "early" then T.run(5) end
			w.Event(spell)
		else
			w.Event(spell)
			if order == "late" then T.run(w.O.SETTLE + 0.1) end
			w.Goods(spell)
		end
		T.run(5)
	end
	-- "done/got of want"
	function w.Is(id, item)
		local list = w.WL.Get(id)
		for _, i in ipairs(list and list.items or {}) do
			if i.item == item then return ("%d/%d of %d"):format(i.done or 0, i.got or 0, i.want) end
		end
		return "not on it"
	end
	local memory = {}
	function w.Page()
		local d = PG.NewDoc()
		d.state = memory
		ns.WorkListPage.Professions(d)
		return d
	end
	-- The list's own entry in the queue, and how many crafts it has (0: none).
	function w.Crafts(id)
		local found
		for _, e in ipairs(w.Queue.List()) do
			if e.list == id then
				T.ok(not found, "one entry for the list, not two")
				found = e
			end
		end
		return found and found.count or 0, found
	end
	-- The player's own crafts of a recipe.
	function w.Own(spell)
		local n = 0
		for _, e in ipairs(w.Queue.List()) do if e.spell == spell and e.list == nil then n = n + e.count end end
		return n
	end
	-- "to buy/waited for" of an item, on the buy list.
	function w.Buys(item)
		local list, _, _, _, waits = ns.Shop.List()
		local function Row(rows) for _, r in ipairs(rows or {}) do if r.itemID == item then return r end end end
		local buy, wait = Row(list), Row(waits)
		return (buy and buy.buy or 0) .. "/" .. (wait and wait.waiting or 0)
	end
	return w
end

-- A new account: Moo, a smith and herbalist who knows `known`, with `bags`; then Main, the tailor.
local function Start(known, bags)
	DaylightRecipesDB, HELD, INBOX = {}, {}, {}
	PROFS = { [MAIN] = { TAILOR }, [MOO] = { SMITH, HERBALISM } }
	KNOWN = { [MOO] = known }
	local moo = Login(MOO)
	moo.Now(bags or { [ORE] = 200 })
	return Login(MAIN)
end
local SMITHING = { [TWO] = true, [ONE] = true, [OWN] = true, [BREW] = true }
local function Send(w, kind, item, want, spell)
	local id, why = w.WL.Send(MOO, kind, { { item = item, want = want, spell = spell } }, { line = TAILOR, key = "b", skill = 1, target = 75 })
	T.eq(type(id), "number", "(sent: " .. tostring(why) .. ")")
	return id
end
local function PressIfThere(d, text)
	local b = d:Button(text)
	if b and not b.off and b.onClick then b.onClick() end
end

-- ---- the cases -----------------------------------------------------------------------------------------------------------

-- FAULT: units taken for crafts; Queue.Add adding for a list; or a cast counted as one unit.
T.case("C2 want 10, two a craft: 5 crafts, two presses still 5; 3 casts: 6 done, 2 left in the queue", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	T.eq(w.Queue.CraftsFor(TWO, 10), 5, "10 units: 5 crafts")
	T.eq(w.Queue.CraftsFor(TWO, 9), 5, "9 units: 5 too")
	T.eq(w.Queue.CraftsFor(TWO, 1) .. " " .. w.Queue.CraftsFor(ONE, 7), "1 7", "1 unit: 1; one at a time, 7: 7")
	local d = w.Page()
	T.ok(d:Has("Pre-Craft List From Main"), "Moo's Professions page has the list: " .. table.concat(d:Texts(), " | "))
	T.ok(d:Has("Makes 2 per Craft"), "and what a craft makes")
	d:Click("Add to Queue")
	T.eq((w.Crafts(id)), 5, "one press: 5 crafts")
	-- (The same drawn button once more, then whatever the page has there now.)
	d:Click("Add to Queue")
	PressIfThere(w.Page(), "Add to Queue")
	T.eq((w.Crafts(id)), 5, "pressed again: still 5")
	w.Queue.Add(TWO, 5, { list = id, item = PART })
	T.eq((w.Crafts(id)), 5, "asked of the queue itself once more: still 5")
	T.eq(w.Queue.Count(), 1, "one entry")
	for _ = 1, 3 do w.Cast(TWO) end
	T.eq(w.Is(id, PART), "6/0 of 10", "3 casts: 6")
	T.eq(w.WL.Left(id, PART), 4, "4 to make")
	T.eq((w.Crafts(id)), 2, "2 crafts left")
	T.ok(w.Page():Has("6 / 10"), "the page says so")
	for _ = 1, 2 do w.Cast(TWO) end
	T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "10/0 of 10 0", "2 more: done, and out of the queue")
	T.ok(w.Page():Has("All made. Mail it to Main."), "and what to do next")
end)

-- FAULT: Queue's Made() without its look at `list`: the sender's parts cover the alt's own recipe.
T.case("C3 the alt's own recipe takes 4 of the part, the list wants 10: materials for all 14, whichever was queued first", function()
	for _, first in ipairs({ "the list", "its own" }) do
		local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
		local w = Login(MOO)
		w.Now({})
		if first == "its own" then w.Queue.Add(OWN, 1) end
		w.Queue.Add(TWO, 5, { list = id, item = PART })
		if first == "the list" then w.Queue.Add(OWN, 1) end
		local needs = w.Queue.Needs()
		T.eq((needs[ORE] or 0) .. " " .. (needs[PART] or 0), "15 4", first .. " first: ore for the 10, and its own 4 parts still to get")
		-- (Its own crafts of the same recipe: an entry apart, and those do make its parts.)
		w.Queue.Add(TWO, 2)
		T.eq(w.Crafts(id) .. " " .. w.Own(TWO), "5 2", first .. " first: never one entry with its own")
		needs = w.Queue.Needs()
		T.eq((needs[ORE] or 0) .. " " .. (needs[PART] or 0), "21 0", first .. " first: ore for all 14")
		local by = w.Queue.NeedsByLine()[SMITH] or {}
		T.eq((by[ORE] or 0) .. " " .. (by[PART] or 0), "21 0", first .. " first: the same by profession")
	end
end)

-- FAULT: Tell(made, "c") with the whole rise.
T.case("C4 5 crafted and 20 out of the mail in one settle: 5 counted; the same with 20 looted", function()
	for _, other in ipairs({ "mail", "loot" }) do
		local id = Send(Start(SMITHING), "craft", PART, 40, ONE)
		local w = Login(MOO)
		w.Now({ [ORE] = 100 })
		if other == "loot" then w.O.Note("g", PART, 20) end
		for _ = 1, 5 do w.O.NoteCraft(ONE) end
		w.Now({ [ORE] = 75, [PART] = 25 })
		T.eq(w.Is(id, PART), "5/0 of 40", other .. ": 5")
		T.run(5)
		w.Now()
		T.eq(w.Is(id, PART), "5/0 of 40", other .. ": and no more at the next settle")
	end
end)

-- FAULT: the first settle's units told as crafted; or Trim only for closed lists.
T.case("C5 6 held before the list: none done; Count On Hand: 6, once, and the queue is cut to what is left", function()
	local id = Send(Start(SMITHING, { [ORE] = 200, [PART] = 6 }), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	T.eq(w.Is(id, PART), "0/0 of 10", "nothing by itself")
	w.Queue.Add(TWO, 5, { list = id, item = PART })
	local d = w.Page()
	d:Click("Count 6 On Hand")
	T.eq(w.Is(id, PART), "6/0 of 10", "Count On Hand: 6")
	d:Click("Count 6 On Hand")
	T.eq(w.Is(id, PART), "6/0 of 10", "pressed again: still 6")
	w.Queue.Trim()
	T.eq((w.Crafts(id)), 2, "4 left: 2 crafts")
end)

-- FAULT: Gained("c") for any kind of list; the craft's pool taking the looted units; or what is over given to the other list.
T.case("C6 one item on a gathering and a craft list: 3 looted and 3 crafted give 3 each", function()
	for _, how in ipairs({ "one settle", "looted first", "crafted first" }) do
		local main = Start(SMITHING)
		local gather, craft = Send(main, "gather", BOTH, 10), Send(main, "craft", BOTH, 10, BREW)
		T.ok(gather ~= craft, "(two lists)")
		local w = Login(MOO)
		w.Now({ [ORE] = 100 })
		local function Craft(n, ore, both)
			for _ = 1, n do w.O.NoteCraft(BREW) end
			w.Now({ [ORE] = ore, [BOTH] = both })
		end
		if how == "one settle" then
			w.O.Note("g", BOTH, 3)
			Craft(3, 97, 6)
		elseif how == "looted first" then
			w.Loot(BOTH, 3)
			Craft(3, 97, 6)
		else
			Craft(3, 97, 3)
			w.Loot(BOTH, 3)
		end
		T.eq(w.Is(gather, BOTH) .. " | " .. w.Is(craft, BOTH), "3/0 of 10 | 3/0 of 10", how .. ": 3 each")
		Craft(9, 88, 15)
		T.eq(w.Is(gather, BOTH) .. " | " .. w.Is(craft, BOTH), "3/0 of 10 | 10/0 of 10", how .. ": 9 more crafted, 7 of them wanted")
	end
end)

-- (Origins.lua's own words, and test_origins.lua: in the game the bags are read 0.5 s after their event, the cast's settle runs 0.3 s after
-- it. Ruling 4 of the plan drops the note at the first settle that found nothing: on "late", and with the real waits on "cast" and "bags"
-- too, that settle comes before the goods. A real craft has to count, so these stand whatever the rule becomes.)
-- FAULT: the note dropped at the cast's own settle.
T.case("C7 a cast whose bags are read after its own settle counts, whichever event came first; three in a row too", function()
	for _, order in ipairs({ "cast", "bags", "late" }) do
		local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
		local w = Login(MOO)
		w.Now()
		w.Cast(TWO, order)
		T.eq(w.Is(id, PART), "2/0 of 10", order .. ": one cast, 2")
		w.Cast(TWO, order)
		w.Cast(TWO, order)
		T.eq(w.Is(id, PART), "6/0 of 10", order .. ": three casts, 6")
	end
end)

-- (Goods settled before the note: booked as unknown by then. Whether the note may still claim them the plan leaves open; Count On Hand
-- has to bring it to the right number either way.)
-- FAULT: the same units counted by the note and by Count On Hand.
T.case("C7b goods settled before the craft note: never more than was made, and right after Count On Hand", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	w.Cast(TWO, "early")
	local done = w.WL.Get(id).items[1].done
	T.ok(done == 0 or done == 2, "0 or 2, not " .. tostring(done))
	w.WL.CountHeld(id, PART)
	T.eq(w.Is(id, PART), "2/0 of 10", "Count On Hand: the 2 that were made")
	w.WL.CountHeld(id, PART)
	T.eq(w.Is(id, PART), "2/0 of 10", "and no more")
end)

-- (Within WAIT the plan has two answers: dropped at the first settle that found nothing, or kept. Only what holds for both is asked here.)
-- FAULT: `crafted` without its time, or never taken down by what it counted.
T.case("C8 a craft note counts its goods once; one whose goods never came counts nothing after WAIT", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	w.Cast(TWO)
	local bags = Copy(HELD[MOO])
	bags[PART] = bags[PART] + 5
	w.Now(bags)
	T.eq(w.Is(id, PART), "2/0 of 10", "5 by trade after a craft that is counted: still 2")
	w.O.NoteCraft(TWO)
	T.run(w.O.WAIT + 5)
	w.Now()
	bags = Copy(HELD[MOO])
	bags[PART] = bags[PART] + 5
	w.Now(bags)
	T.eq(w.Is(id, PART), "2/0 of 10", "a note without goods, then 5 by trade after WAIT: still 2")
end)

-- FAULT: Send adding to what is asked already; Mark as Sent or Cancel done twice.
T.case("C9 every press twice, on a gathering and on a craft list: once", function()
	for _, kind in ipairs({ "gather", "craft" }) do
		local spell = kind == "craft" and BREW or nil
		local main = Start(SMITHING)
		local id = Send(main, kind, BOTH, 10, spell)
		T.eq(Send(main, kind, BOTH, 10, spell), id, kind .. ": Send twice: one list")
		T.eq(#main.WL.From() .. " " .. main.WL.Promised(BOTH), "1 10", kind .. ": for 10")
		local w = Login(MOO)
		w.Now()
		if kind == "gather" then w.Loot(BOTH, 4) else for _ = 1, 4 do w.Cast(BREW) end end
		T.eq(w.Is(id, BOTH), "4/0 of 10", kind .. ": (4 done)")
		w.WL.CountHeld(id, BOTH)
		w.WL.CountHeld(id, BOTH)
		T.eq(w.Is(id, BOTH), "4/0 of 10", kind .. ": nothing else on hand to count")
		T.eq(tostring(w.WL.MarkSent(id, BOTH)) .. " " .. tostring(w.WL.MarkSent(id, BOTH)), "true false", kind .. ": Mark as Sent twice")
		T.eq(w.WL.Get(id).items[1].sent, 4, kind .. ": 4 sent")
		main = Login(MAIN)
		T.eq(tostring(main.WL.Cancel(id)) .. " " .. tostring(main.WL.Cancel(id)), "true false", kind .. ": Cancel twice")
		T.eq(main.WL.Promised(BOTH), 0, kind .. ": nothing to come")
	end
end)

-- FAULT: the part's materials put on the sender's list; or a craft list left out of Promised.
T.case("C10 48 short and 48 sent: 48 waited for, none to buy, no materials; Cancel or Decline: 48 to buy", function()
	local main = Start(SMITHING, { [ORE] = 10 })
	main.Queue.Add(SEW, 48)
	T.eq(main.Buys(PART), "48/0", "before: 48 to buy")
	local id = Send(main, "craft", PART, 48, TWO)
	T.eq(main.Buys(PART), "0/48", "sent: none to buy, 48 waited for")
	T.eq(main.Buys(ORE), "0/0", "its ore isn't Main's to buy")
	T.eq(main.Queue.Count(), 1, "nor is anything in Main's queue but its own")
	T.eq(main.Queue.Needs()[ORE], nil, "nor asked for by it")
	local w = Login(MOO)
	w.Page():Click("Add to Queue")
	T.eq((w.Crafts(id)), 24, "Moo: 24 crafts")
	T.eq(w.Buys(ORE), "62/0", "Moo buys the ore: 72, less the 10 it has")
	main = Login(MAIN)
	T.eq(main.Buys(PART), "0/48", "after a reload the same")
	T.eq(main.WL.Cancel(id), true, "(cancelled)")
	T.eq(main.Buys(PART), "48/0", "Cancel: 48 to buy")
	id = Send(main, "craft", PART, 48, TWO)
	Login(MOO).Page():Click("Decline")
	main = Login(MAIN)
	T.eq(main.WL.Status(id), "declined", "(declined)")
	T.eq(main.Buys(PART), "48/0", "Decline: 48 to buy")
end)

-- FAULT: Trim by recipe instead of by list; or no Trim in Login, so the ore for a cancelled list is still bought.
T.case("C11 cancelled or lowered while the alt is away, or declined by it: its entry follows, its own one of that recipe stays", function()
	-- (What happens to the list, and the crafts it has left then: 4 units, two a craft.)
	for _, v in ipairs({ { "cancelled", 0 }, { "bought instead", 0 }, { "lowered to 4", 2 }, { "declined", 0 } }) do
		local what = v[1]
		local id = Send(Start(SMITHING, { [PART] = 1 }), "craft", PART, 10, TWO)
		local w = Login(MOO)
		w.Queue.Add(TWO, 3)
		w.Page():Click("Add to Queue")
		T.eq(w.Crafts(id) .. " " .. w.Own(TWO), "5 3", what .. ": (5 for the list, 3 of its own)")
		if what == "declined" then
			w.Page():Click("Decline")
		else
			local main = Login(MAIN)
			if what == "cancelled" then main.WL.Cancel(id) else main.WL.SetWant(id, PART, what == "bought instead" and 0 or 4) end
			w = Login(MOO)
		end
		-- (The saved table itself: nothing has asked the queue anything since.)
		local left, own = 0, 0
		for _, e in ipairs(w.Store.Char().queue) do
			if e.list then left = left + e.count elseif e.spell == TWO then own = own + e.count end
		end
		T.eq(left .. " " .. own, v[2] .. " 3", what .. ": the list's crafts, its own")
		T.eq(w.Buys(ORE), 3 * (3 + v[2]) .. "/0", what .. ": ore for those only")
	end
end)

-- FAULT: Check asked without `spell`; "unknown" for a recipe never read; or the refused kept as a list.
T.case("C12 knows X, sent Y: recipe; never read: unread; no recipe named: refused; nothing is saved of any", function()
	local function Said(known, spell)
		local main = Start(known)
		local id, why, refused = main.WL.Send(MOO, "craft", { { item = PART, want = 10, spell = spell } })
		T.eq(id, nil, "not sent")
		T.eq(why, "empty", "nothing left to send")
		T.eq(#main.WL.From() .. " " .. main.WL.Promised(PART), "0 0", "no list, nothing promised")
		return tostring(refused[1] and refused[1].why) .. " " .. #refused
	end
	T.eq(Said({ [TWO] = true }, ONE), "recipe 1", "knows the other one")
	T.eq(Said(nil, TWO), "unread 1", "its recipes never read")
	T.eq(Said(SMITHING, nil), "unknown 1", "no recipe named")
	-- (One that can and one that can't: the one goes.)
	local main = Start({ [TWO] = true })
	local id, refused = main.WL.Send(MOO, "craft", { { item = PART, want = 10, spell = TWO }, { item = BOTH, want = 5, spell = BREW } })
	T.eq(type(id), "number", "one of two: sent")
	T.eq(#main.WL.Get(id).items .. " " .. #refused .. " " .. tostring(refused[1] and refused[1].why), "1 1 recipe", "one of two: the other refused")
end)

-- FAULT: Trim or the page reading `spell` of a list that has none, or of what isn't a list.
T.case("C12b damaged saved data: a craft list without a recipe, a queue entry of a list that is gone: no error, nothing to buy", function()
	local id = Send(Start(SMITHING, {}), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Page():Click("Add to Queue")
	T.eq((w.Crafts(id)), 5, "(queued)")
	DaylightRecipesDB.workLists.lists[id].items[1].spell = nil
	table.insert(w.Store.Char().queue, { spell = TWO, count = 7, line = SMITH, list = 4711, listItem = PART })
	w = Login(MOO)
	w.Page()
	T.eq(#w.Store.Char().queue, 0, "both entries gone")
	T.eq(w.Buys(ORE), "0/0", "no ore to buy")
	T.noErrors("damaged data")
end)

-- FAULT: what is counted before Add to Queue asked for again, or what is counted after it left in the queue.
T.case("C13 4 held, 10 wanted: Add to Queue and Count On Hand in either order, then the casts: the same end", function()
	for _, order in ipairs({ { "Add to Queue", "Count 4 On Hand" }, { "Count 4 On Hand", "Add to Queue" } }) do
		local what = order[1] .. " first"
		local id = Send(Start(SMITHING, { [ORE] = 200, [PART] = 4 }), "craft", PART, 10, TWO)
		local w = Login(MOO)
		w.Now()
		for _, press in ipairs(order) do w.Page():Click(press) end
		w.Queue.Trim()
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "4/0 of 10 3", what .. ": 6 left, 3 crafts")
		for _ = 1, 3 do w.Cast(TWO) end
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "10/0 of 10 0", what .. ": all made, none queued")
	end
	-- (Made before Add to Queue is pressed at all.)
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	w.Cast(TWO)
	w.Page():Click("Add to Queue")
	T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "2/0 of 10 4", "one craft first: 4 more")
end)

-- FAULT: the counts dropped with the profession, or its crafts still bought for.
T.case("C14 Blacksmithing unlearned: Can't Do, the counts kept, nothing bought", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	w.Page():Click("Add to Queue")
	w.Cast(TWO)
	PROFS[MOO] = { HERBALISM }
	KNOWN[MOO] = nil
	HELD[MOO] = {}
	w = Login(MOO)
	T.eq(w.Is(id, PART), "2/0 of 10", "the 2 are kept")
	local d = w.Page()
	T.ok(d:Has("Can't Do"), "the page says so: " .. table.concat(d:Texts(), " | "))
	T.eq(d:Button("Add to Queue") and not d:Button("Add to Queue").off or false, false, "nothing to add to the queue")
	T.eq(w.Buys(ORE), "0/0", "no ore to buy")
end)

-- FAULT: any link left out: the kind or the recipe on the way out, the crafts, the letter, or the promise on the buy list.
T.case("C15 sent from the Route page, made, marked as sent, taken from the mail, done; the buy list at each stage", function()
	local main = Start(SMITHING)
	main.Queue.Add(SEW, 48)
	local memory = {}
	local function Route()
		local d = PG.NewDoc()
		d.state = memory
		main.ns.RoutePage.Draw(d, { redraw = Nothing }, TAILOR)
		return d
	end
	Route():Click("Send Pre-Craft List")
	T.eq(#main.WL.From(), 0, "the first press opens the form, and sends nothing")
	Route():Click("Send to Moo")
	T.eq(#main.WL.From(), 1, "one list")
	local list = main.WL.From()[1]
	local id = list.id
	T.eq(("%s %s"):format(list.kind, tostring(list.items[1].spell)), "craft " .. TWO, "a craft list, by the lowest recipe Moo knows")
	T.eq(main.Is(id, PART) .. " " .. main.Buys(PART), "0/0 of 48 0/48", "for the route's 48, waited for")
	T.eq(Route():Button("Send Pre-Craft List"), nil, "nothing left to send")

	local moo = Login(MOO)
	moo.Now()
	local d = PG.NewDoc()
	moo.ns.WorkListPage.Gathering(d)
	T.ok(not d:Has("Pre-Craft List"), "not on the Gathering page")
	moo.Page():Click("Add to Queue")
	for _ = 1, 24 do moo.Cast(TWO) end
	T.eq(moo.Is(id, PART) .. " " .. moo.Crafts(id), "48/0 of 48 0", "24 casts: 48")
	moo.Page():Click("Mark as Sent")
	moo.Page():Click("Mark as Sent")
	T.eq(moo.WL.Get(id).items[1].sent, 48, "marked as sent")
	HELD[MOO] = {}
	INBOX[MAIN] = { { PART, 48 } }

	main = Login(MAIN)
	T.eq(main.Buys(PART), "0/48", "in the mail, not taken: as before")
	Tell("MAIL_SHOW")
	Tell("MAIL_INBOX_UPDATE")
	T.run(1)
	HELD[MAIN], INBOX[MAIN] = { [PART] = 48 }, {}
	Tell("MAIL_INBOX_UPDATE")
	main.BagsMoved()
	T.run(1)
	Tell("MAIL_CLOSED")
	T.run(5)
	T.eq(main.Is(id, PART) .. " " .. main.Buys(PART), "48/48 of 48 0/0", "taken out: here, nothing to buy")
	T.eq(tostring(main.WL.Get(id).why), "done", "and over")
	T.eq(#Login(MOO).Page().items, 0, "off Moo's page")
end)

-- ---- ruling 6: whose work a cast is ------------------------------------------------------------------------------------------
-- Main's list for 10 of the part, by TWO (5 crafts), at Moo's, nothing of it held.
local function Ten()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Now()
	return w, id
end
local function Casts(w, spell, n) for _ = 1, n do w.Cast(spell) end end
-- (Every order of the frames: BACKWARD.)
local function EachWay(fn)
	for _, back in ipairs({ false, true }) do
		BACKWARD = back
		local ok, err = pcall(fn, back and ", the frames the other way round" or "")
		BACKWARD = false
		if not ok then error(err, 0) end
	end
end

-- FAULT: every cast of the recipe counted for the list, whichever entry it took down; or the entry looked for once it is gone (the last craft of
-- its own entry counts then).
T.case("C16 its own 4 first in the queue, then the list's 10, all made: 14, the list's 10 by its own crafts alone, the 4 left to use", function()
	EachWay(function(way)
		local w, id = Ten()
		w.Queue.Add(TWO, 2)
		w.Queue.Add(TWO, 5, { list = id, item = PART })
		w.Cast(TWO)
		T.eq(w.Is(id, PART) .. " " .. w.Own(TWO) .. " " .. w.Crafts(id), "0/0 of 10 1 5", "1 cast" .. way .. ": its own")
		w.Cast(TWO)
		T.eq(w.Is(id, PART) .. " " .. w.Own(TWO) .. " " .. w.Crafts(id), "0/0 of 10 0 5", "2 casts" .. way .. ": its own done, none of it the list's")
		w.Cast(TWO)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "2/0 of 10 4", "3 casts" .. way .. ": the list's first")
		Casts(w, TWO, 4)
		T.eq(w.Is(id, PART) .. " " .. w.Queue.Count(), "10/0 of 10 0", "7 casts" .. way .. ": all made, nothing queued")
		T.eq(HELD[MOO][PART] .. " " .. w.WL.Held(PART), "14 4", "14 in the bags" .. way .. ", 4 of them its own")
	end)
	-- (Both casts before the bags are read once: the two notes are apart.)
	local w, id = Ten()
	w.Queue.Add(TWO, 1)
	w.Queue.Add(TWO, 5, { list = id, item = PART })
	w.Event(TWO)
	w.Event(TWO)
	w.Goods(TWO, 2)
	T.run(5)
	T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "2/0 of 10 4", "one of each in one settle: 2")
end)

-- FAULT: no cast counted while the character has an entry of its own for the recipe; or its own casts counted once the list's entry is gone.
T.case("C17 the list's first, then its own: counted from the first cast to the list's last, and not after", function()
	EachWay(function(way)
		local w, id = Ten()
		-- (More asked than its entry has: what its own casts would add has room.)
		w.Queue.Add(TWO, 3, { list = id, item = PART })
		w.Queue.Add(TWO, 2)
		w.Cast(TWO)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id) .. " " .. w.Own(TWO), "2/0 of 10 2 2", "1 cast" .. way .. ": the list's")
		Casts(w, TWO, 2)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id) .. " " .. w.Own(TWO), "6/0 of 10 0 2", "3 casts" .. way .. ": its entry made")
		Casts(w, TWO, 2)
		T.eq(w.Is(id, PART) .. " " .. w.Queue.Count(), "6/0 of 10 0", "5 casts" .. way .. ": the last two its own")
	end)
end)

-- FAULT: the queue's order asked though the entry that was pressed is known.
T.case("C18 an entry's own button: that entry's work, whichever stands first in the queue", function()
	EachWay(function(way)
		local w, id = Ten()
		w.Queue.Add(TWO, 5, { list = id, item = PART })
		w.Queue.Add(TWO, 2)
		w.Press(w.OwnEntry(TWO))
		Casts(w, TWO, 2)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id) .. " " .. w.Own(TWO), "0/0 of 10 5 0", "its own pressed, the list's first" .. way .. ": not the list's")
		w, id = Ten()
		w.Queue.Add(TWO, 2)
		w.Queue.Add(TWO, 5, { list = id, item = PART })
		w.Press((select(2, w.Crafts(id))))
		Casts(w, TWO, 5)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id) .. " " .. w.Own(TWO), "10/0 of 10 0 2", "the list's pressed, its own first" .. way .. ": the list's")
	end)
end)

-- FAULT: only a cast that took the list's entry down counted (nothing made by hand, or before Add to Queue, ever counts); or a route step's entry
-- taken for nobody's.
T.case("C19 made by hand with nothing queued: counted; a route step's own entry: not", function()
	EachWay(function(way)
		local w, id = Ten()
		Casts(w, TWO, 2)
		T.eq(w.Is(id, PART) .. " " .. w.Queue.Count(), "4/0 of 10 0", "by hand, no queue" .. way .. ": 4")
		-- (Only other recipes queued: none has this one.)
		w.Queue.Add(OWN, 1)
		w.Cast(ONE)
		T.eq(w.Is(id, PART) .. " " .. w.Own(OWN), "5/0 of 10 1", "by another recipe, none of it queued" .. way .. ": 1 more")
		-- (To 315: past the skill of 300, or the step is over and its entry goes.)
		w, id = Ten()
		w.Queue.Add(TWO, 2, { route = { line = SMITH, from = 1, to = 315 } })
		w.Queue.Add(TWO, 5, { list = id, item = PART })
		Casts(w, TWO, 2)
		T.eq(w.Is(id, PART) .. " " .. w.Own(TWO) .. " " .. w.Crafts(id), "0/0 of 10 0 5", "a route step's" .. way .. ": its own work")
		w.Cast(TWO)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "2/0 of 10 4", "and then the list's" .. way)
	end)
end)

-- ---- ruling 7: made with the bank or the mailbox open --------------------------------------------------------------------------
local function Later(w)
	T.run(w.O.WAIT + 5)
	w.Now()
end
-- Mark as Sent as a player does it: the button, then the amounts' own (nothing when it is off).
local function Mark(w)
	PressIfThere(w.Page(), "Mark as Sent")
	PressIfThere(w.Page(), "Mark as Sent")
end
local function MailboxOpens()
	Tell("MAIL_SHOW")
	Tell("MAIL_INBOX_UPDATE")
	T.run(1)
end
local function MailboxCloses()
	Tell("MAIL_CLOSED")
	T.run(5)
end

-- FAULT: a cast's units dropped WAIT seconds after it though no settle could run since; or kept for good once one has.
T.case("C20 20 made over 150 seconds at an open bank: all counted once it closes, once; a cast whose goods never came counts nothing later", function()
	local id = Send(Start(SMITHING), "craft", PART, 20, TWO)
	local w = Login(MOO)
	w.Now()
	w.Page():Click("Add to Queue")
	Tell("BANKFRAME_OPENED")
	T.run(1)
	T.ok(w.Store.Busy(), "(the bank is open)")
	for _ = 1, 10 do
		w.Cast(TWO)
		T.run(10)
	end
	T.eq(w.Is(id, PART), "0/0 of 20", "while it is open: nothing yet")
	Tell("BANKFRAME_CLOSED")
	T.run(5)
	T.eq(w.Is(id, PART) .. " " .. w.Queue.Count(), "20/0 of 20 0", "closed: all 20")
	Later(w)
	T.eq(w.Is(id, PART), "20/0 of 20", "and later")

	w, id = Ten()
	Tell("BANKFRAME_OPENED")
	T.run(1)
	w.Event(TWO)
	T.run(w.O.WAIT + 30)
	Tell("BANKFRAME_CLOSED")
	T.run(5)
	Later(w)
	w.Moved(PART, 5)
	T.run(5)
	T.eq(w.Is(id, PART), "0/0 of 10", "no goods: 5 by trade long after it closed are not its")
end)

-- FAULT: Mark as Sent taking what is on hand and not counted yet with the mailbox open: the settle after it counts the same units again.
T.case("C21 5 made at an open mailbox can't be marked before they are counted: 5 as it closes, never 10; those counted before can", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, ONE)
	local w = Login(MOO)
	w.Now()
	MailboxOpens()
	T.ok(w.Store.Busy(), "(the mailbox is open)")
	Casts(w, ONE, 5)
	Mark(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "0/0 of 10 0", "made there: neither counted nor marked yet")
	MailboxCloses()
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "5/0 of 10 0", "closed with them in the bags: 5")
	Later(w)
	T.eq(w.Is(id, PART), "5/0 of 10", "and later")
	Mark(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "5/0 of 10 5", "marked then: 5")

	id = Send(Start(SMITHING), "craft", PART, 10, ONE)
	w = Login(MOO)
	w.Now()
	Casts(w, ONE, 5)
	MailboxOpens()
	Casts(w, ONE, 5)
	Mark(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "5/0 of 10 5", "5 counted before, 5 made there: the 5 can be marked")
	MailboxCloses()
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "10/0 of 10 5", "closed: the other 5 counted, not marked")
	Later(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "10/0 of 10 5", "and later")
end)

-- FAULT: Mark as Sent off at every open mailbox, where it is used most; or a unit marked and counted once more as the mailbox closes.
T.case("C22 the usual order: made, the mailbox opened, mailed, marked, closed: 5 made and 5 sent", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, ONE)
	local w = Login(MOO)
	w.Now()
	Casts(w, ONE, 5)
	T.eq(w.Is(id, PART), "5/0 of 10", "(made and counted)")
	MailboxOpens()
	w.Moved(PART, -5)
	T.run(1)
	Mark(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "5/0 of 10 5", "marked there")
	MailboxCloses()
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id), "5/0 of 10 5", "closed")
	Later(w)
	T.eq(w.Is(id, PART) .. " " .. w.Sent(id) .. " " .. w.WL.Left(id, PART), "5/0 of 10 5 5", "and later: 5 to make")
end)

-- FAULT: the page asking for the list's full amount while the bank or the mailbox is open: what was made there isn't counted yet, so the entry
-- looks too small, Add to Queue comes back, and the press puts the crafts already made in the queue again.
T.case("C24 want 5, 3 made at an open mailbox or bank: Add to Queue never brings those back, 2 remain", function()
	local places = {
		{ "mailbox", MailboxOpens, MailboxCloses },
		{ "bank", function() Tell("BANKFRAME_OPENED") T.run(1) end, function() Tell("BANKFRAME_CLOSED") T.run(5) end },
	}
	for _, p in ipairs(places) do
		local place, Opens, Closes = p[1], p[2], p[3]
		local id = Send(Start(SMITHING), "craft", PART, 5, ONE)
		local w = Login(MOO)
		w.Now()
		w.Page():Click("Add to Queue")
		T.eq((w.Crafts(id)), 5, place .. ": (5 queued)")
		Opens()
		T.ok(w.Store.Busy(), "(the " .. place .. " is open)")
		Casts(w, ONE, 3)
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "0/0 of 5 2", place .. ": (3 made, not counted yet)")
		PressIfThere(w.Page(), "Add to Queue")
		T.eq((w.Crafts(id)), 2, place .. ": pressed there, if it can be: 2 remain")
		Closes()
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "3/0 of 5 2", place .. " closed: 3 counted, 2 remain")
		T.ok(w.Page():Has("3 / 5"), place .. " closed: the list says so")

		-- (Nothing queued before: pressed there if it can be, and again once it is closed.)
		id = Send(Start(SMITHING), "craft", PART, 5, ONE)
		w = Login(MOO)
		w.Now()
		Opens()
		Casts(w, ONE, 3)
		T.eq(w.Queue.Count(), 0, place .. ": (nothing queued)")
		PressIfThere(w.Page(), "Add to Queue")
		Closes()
		PressIfThere(w.Page(), "Add to Queue")
		T.eq(w.Is(id, PART) .. " " .. w.Crafts(id), "3/0 of 5 2", place .. ", added only after the 3: 2 remain")
	end
end)

-- FAULT: the mailbox taken for open at every MAIL_INBOX_UPDATE (Store.lua): one after MAIL_CLOSED leaves it open until the next visit.
T.case("C25 a late inbox update after the mailbox closed: still closed, Add to Queue works; one before MAIL_SHOW: open, then closed", function()
	local id = Send(Start(SMITHING), "craft", PART, 5, ONE)
	local w = Login(MOO)
	w.Now()
	local function Offered(what)
		T.eq(w.Store.Busy(), false, what .. ": closed")
		local b = w.Page():Button("Add to Queue")
		T.ok(b and not b.off and b.onClick, what .. ": Add to Queue is offered")
	end
	MailboxOpens()
	T.eq(w.Store.Busy(), true, "(the mailbox is open)")
	Tell("MAIL_CLOSED")
	Tell("MAIL_INBOX_UPDATE")
	Offered("an update right after it closed")
	T.run(5)
	Tell("MAIL_INBOX_UPDATE")
	T.run(5)
	Offered("another, seconds later")

	Tell("MAIL_INBOX_UPDATE")
	Tell("MAIL_SHOW")
	T.eq(w.Store.Busy(), true, "an update before MAIL_SHOW: open")
	T.run(1)
	T.eq(w.Store.Busy(), true, "and a moment later")
	MailboxCloses()
	Offered("closed after that")
	Tell("MAIL_INBOX_UPDATE")
	PressIfThere(w.Page(), "Add to Queue")
	T.eq((w.Crafts(id)), 5, "pressed: 5 crafts")
end)

-- ---- ruling 8 --------------------------------------------------------------------------------------------------------------------
-- FAULT: TrimLists by the list and the item alone: the old recipe's crafts stay, and Add to Queue puts the new one's beside them.
T.case("C23 sent again with another recipe: the old one's entry goes, its own stays, Add to Queue adds the right one", function()
	local id = Send(Start(SMITHING), "craft", PART, 10, TWO)
	local w = Login(MOO)
	w.Queue.Add(TWO, 3)
	w.Page():Click("Add to Queue")
	T.eq(w.Crafts(id) .. " " .. w.Own(TWO), "5 3", "(5 for the list, 3 of its own)")
	T.eq(Send(Login(MAIN), "craft", PART, 10, ONE), id, "(the same list)")
	w = Login(MOO)
	T.eq(w.WL.Get(id).items[1].spell, ONE, "(by the other recipe now)")
	-- (The saved table itself, as in C11.)
	local list, own = 0, 0
	for _, e in ipairs(w.Store.Char().queue) do
		if e.list then list = list + 1 elseif e.spell == TWO then own = own + e.count end
	end
	T.eq(list .. " " .. own, "0 3", "at login: the list's old entry gone, its own 3 there")
	w.Page():Click("Add to Queue")
	local crafts, entry = w.Crafts(id)
	T.eq(crafts .. " " .. tostring(entry and entry.spell) .. " " .. w.Own(TWO), "10 " .. ONE .. " 3", "added: 10 crafts, one at a time")
end)

return T.done()
