-- Alts, stage 2: a Gathering List from sending to arriving, through what is there already (Origins, Shop, Pages, LookViews,
-- PinnedList, GatherPage, WindowMenu), from CLAUDE_TEAM/ALTS_BUILD_PLAN.md, parts 1, 2 and 4, ALTS_DESIGN.md, 3 and 6, and the rulings
-- and repairs of ALTS_WAVE1.md.
--   F1-F4 Origins counts what is looted and what is taken from that alt's letters, and nothing else (rulings 7 and 12); F4e goods
--      that came through the bank, by Mark as Received (ruling 11); F4b3 who is still waited for, by name;
--      F4b4 a letter older than the list (17); F4c3, F4c4 a sender read late (19); F4f a part by hand, the rest by mail (18)
--   F5 the buy list       F6 Buy All Needed                 F7 gather + buy + removed + waiting = what is missing
--   F8 one promise under two professions, over the real queue
--   F9 the Queue tab, the Card Look's view, the pinned list F10 the Gathering page  F11 the Professions page
--   F12 the whole way: sent from the Route page, gathered, marked, taken from the mail, done, with the buy list at each stage
-- Real: Store, Origins and WorkLists in F1 to F4; Shop, Pages, Queue, LookViews, PinnedList, GatherPage, WindowMenu after; in F4b, F4e, F4f and F12
-- Store, Origins, WorkLists, Zone, Gathering, Can, AltSources, AltLines, WorkListPage, Queue, Pages, RoutePage and Shop together.
-- The test's own: the characters, the loot, the letters, the bank, the vendor, what is promised in F5 to F9; in F12 the route's plan
-- (mocks_page.lua's), one zone with one herb, and RouteData's word that it is one.
-- Not here: WorkLists by itself (test_worklists), the Card Look pages drawn with a waiting material (test_alt_lines L7), the game's own
-- mail and bank windows: which of its events comes first no file says, so both orders are played (F4c).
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
local function Dump(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Dump(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- ---- F1 to F4: sessions with the real Store, Origins and WorkLists -------------------------------------------------------
local MAIN, MOO, TAL = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C"
local HERB, ORE, BAR, SMELT = 2447, 2770, 2840, 2657
local NAMES = { [MAIN] = "Main", [MOO] = "Moo", [TAL] = "Tal" }
local WHO, HELD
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
-- (The bags as the game lists them: one slot an item, all in the first bag. The bank, BANKED[guid]: its one tab, bag 6, and the
-- account's, bag 12, BANKED.shared; each with a free slot.)
local BANKED = {}
local function Slots(bag)
	local from = bag == 0 and HELD and HELD[WHO] or bag == 6 and BANKED[WHO] or bag == 12 and BANKED.shared or {}
	local out = {}
	for item, n in pairs(from) do out[#out + 1] = { itemID = item, stackCount = n } end
	table.sort(out, function(a, b) return a.itemID < b.itemID end)
	return out
end
C_Container.GetContainerNumSlots = function(bag) return (bag == 0 or bag == 6 or bag == 12) and #Slots(bag) + 1 or 0 end
C_Container.GetContainerItemInfo = function(bag, slot) return Slots(bag)[slot] end
C_Bank = { FetchPurchasedBankTabIDs = function(kind) return kind == 0 and { 6 } or kind == 2 and { 12 } or {} end }
Enum.BankType = { Character = 0, Guild = 1, Account = 2 }
-- The inbox: INBOX[guid] = { { sender, subject, cod, returned, gm, invoice, items = { { item, n }, ... } }, ... }. (GetInboxHeaderInfo's
-- places: Blizzard_MailFrame/MailFrame.lua:340, where the sender can be missing: :351.) sender: left out, Moo; false, none.
-- (Store.lua's Senders says in which form the game gives it, and from where that is known. Ruling 12: with a realm part it counts nothing.)
local INBOX = {}
local HIDDEN = "Moo-Secret"      -- (a name the game shows and doesn't let an addon read)
issecretvalue = function(v) return v == HIDDEN end
local function Letters() return INBOX[WHO] or {} end
function GetInboxNumItems() return #Letters(), #Letters() end
function GetInboxHeaderInfo(i)
	local l = Letters()[i]
	if not l then return nil end
	local sender = l.sender
	if sender == nil then sender = "Moo" elseif sender == false then sender = nil end
	return nil, nil, sender, l.subject or "Herbs", 0, l.cod or 0, 30, #l.items, false, l.returned or false, false, true, l.gm or false
end
function GetInboxItem(i, j)
	local a = Letters()[i] and Letters()[i].items[j]
	if a then return "Item " .. a[1], a[1], 136240, a[2] end
end
function GetInboxInvoiceInfo(i) return Letters()[i] and Letters()[i].invoice or nil end
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"

-- (A session's own timers run out while it is still on, then its frames hear nothing more.)
local on = {}
local function Logout()
	T.run(10)
	for _, list in pairs(EVENTS) do for _, f in ipairs(on) do list[f] = nil end end
	on = {}
end
-- What a session's character does. w: { ns, Store, O (Origins), WL (WorkLists) }.
local function Hands(w)
	-- What this character has now, read and settled.
	function w.Now(bags, bank, mail)
		local c = w.Store.Char()
		if bags then HELD[WHO], c.bags = bags, Copy(bags) end
		if bank then c.bank = bank end
		if mail then c.mail = mail end
		w.Store.version = w.Store.version + 1
		w.O.Settle()
	end
	-- n of an item looted, on top of what is in the bags.
	function w.Loot(item, n)
		w.O.Note("g", item, n)
		local bags = Copy(HELD[WHO] or {})
		bags[item] = (bags[item] or 0) + n
		w.Now(bags)
	end
	-- The same by the game's own events: Store reads the bags, the bank and the inbox itself.
	function w.Tell(event)
		for _, f in ipairs(on) do
			local heard = f:GetScript("OnEvent")
			if heard and EVENTS[event] and EVENTS[event][f] then heard(f, event) end
		end
	end
	function w.BagsMoved()
		w.Tell("BAG_UPDATE_DELAYED")
		T.run(1)
	end
	-- The mailbox opened, fn() done there, and closed. bagsFirst: the bags are heard of before the inbox.
	function w.Mail(fn, bagsFirst)
		w.Tell("MAIL_SHOW")
		w.Tell("MAIL_INBOX_UPDATE")
		T.run(1)
		if fn then
			fn()
			if bagsFirst then w.BagsMoved() end
			w.Tell("MAIL_INBOX_UPDATE")
			w.BagsMoved()
		end
		w.Tell("MAIL_CLOSED")
		T.run(5)
	end
	-- Everything in the first letter, or in every one, into the bags.
	function w.Take(all)
		local bags = Copy(HELD[WHO] or {})
		repeat
			local l = table.remove(INBOX[WHO], 1)
			for _, a in ipairs(l and l.items or {}) do bags[a[1]] = (bags[a[1]] or 0) + a[2] end
		until not (all and INBOX[WHO][1])
		HELD[WHO] = bags
	end
	function w.Bank(fn)
		w.Tell("BANKFRAME_OPENED")
		T.run(1)
		if fn then
			fn()
			w.BagsMoved()
		end
		w.Tell("BANKFRAME_CLOSED")
		T.run(5)
	end
	-- "done/got of want"
	function w.Is(id, item)
		for _, i in ipairs(w.WL.Get(id).items) do
			if i.item == item then return ("%d/%d of %d"):format(i.done or 0, i.got or 0, i.want) end
		end
	end
	return w
end
local function Login(guid)
	Logout()
	WHO = guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	local ns = { ok = true, state = {}, Faction = function() return "A" end, Get = Nothing, ShowingPlan = function() return false end, Print = Nothing,
		Changed = Nothing, Recipes = { [SMELT] = { 186, { 1, 25, 47, 70 }, { ORE, 1 }, { BAR, 1 } }, [1] = { 171, { 1, 2, 3, 4 }, { HERB, 1, BAR, 1 }, { 9999, 1 } } } }
	LoadGloweyLib(ns)
	Load("Locales/Locales.lua", ns)
	local frames, plain = {}, CreateFrame
	CreateFrame = function(...)
		local f = plain(...)
		frames[#frames + 1] = f
		return f
	end
	local ok, err = pcall(function()
		Load("Store.lua", ns)
		Load("Origins.lua", ns)
		ns.AltSources = { Check = function(_, items) return items, {} end }
		Load("Data/WorkLists.lua", ns)
	end)
	CreateFrame, on = plain, frames
	if not ok then error(err, 0) end
	for _, f in ipairs(frames) do
		local heard = f:GetScript("OnEvent")
		if heard and EVENTS.PLAYER_LOGIN and EVENTS.PLAYER_LOGIN[f] then heard(f, "PLAYER_LOGIN") end
	end
	T.run(10)
	return Hands({ ns = ns, Store = ns.Store, O = ns.Origins, WL = ns.WorkLists })
end
local function Start()
	DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
	Login(TAL)
	Login(MOO)
	return Login(MAIN)
end
-- A letter to a character. o: sender, subject, cod, returned, gm, invoice.
local function Post(to, item, n, o)
	local l = { items = { { item, n } } }
	for k, v in pairs(o or {}) do l[k] = v end
	INBOX[to] = INBOX[to] or {}
	table.insert(INBOX[to], l)
end
local function Send(w, to, item, want)
	GAME.clock = GAME.clock + 60
	local id = w.WL.Send(to, "gather", { { item = item, want = want } }, { line = 171, key = "g", skill = 1, target = 75 })
	T.eq(type(id), "number", "(sent)")
	return id
end

-- FAULT: Gained called with the whole rise, or for "b"; or the bank and the mail counted as gains.
T.case("F1 14 held, 40 asked, 10 looted: 10 done; buying, the bank and the mail add nothing", function()
	local id = Send(Start(), MOO, HERB, 40)
	HELD[MOO] = { [HERB] = 14 }
	local w = Login(MOO)
	w.Now()
	T.eq(w.Is(id, HERB), "0/0 of 40", "the 14 aren't counted by themselves")
	w.Loot(HERB, 10)
	T.eq(w.Is(id, HERB), "10/0 of 40", "10 looted: 10")
	w.O.Won(HERB, 5)
	w.Now({ [HERB] = 29 })
	T.eq(w.Is(id, HERB), "10/0 of 40", "5 bought: 10")
	w.Now({}, { [HERB] = 29 })
	T.eq(w.Is(id, HERB), "10/0 of 40", "into the bank: 10")
	w.Now({ [HERB] = 29 }, {})
	w.Now({}, nil, { [HERB] = 29 })
	w.Now({ [HERB] = 29 }, nil, {})
	T.eq(w.Is(id, HERB), "10/0 of 40", "out of it, and through the mail: 10")
	w.Now({})
	w.Now({ [HERB] = 29 })
	T.eq(w.Is(id, HERB), "10/0 of 40", "from nowhere it saw: 10")
	w.Loot(HERB, 1)
	T.eq(w.Is(id, HERB), "11/0 of 40", "one more looted: 11")
end)

-- FAULT: Gained called from FromPool too: its "g" is what a craft made of gathered things.
T.case("F2 bars smelted from mined ore add nothing; looted ones do", function()
	local id = Send(Start(), MOO, BAR, 10)
	local w = Login(MOO)
	w.Loot(ORE, 5)
	w.O.NoteCraft(SMELT)
	w.Now({ [BAR] = 5 })
	T.eq(Dump(w.Store.Char().origins[BAR]), Dump({ { "g", 5 } }), "(the ledger calls the bars gathered)")
	T.eq(w.Is(id, BAR), "0/0 of 10", "smelted: none")
	T.run(200)
	w.Loot(BAR, 2)
	T.eq(w.Is(id, BAR), "2/0 of 10", "2 looted: 2")
end)

-- FAULT: Gained called once for each list with the whole of n.
T.case("F3 two lists for one herb never count more than was looted; a hundred settles change nothing", function()
	local first = Send(Start(), MOO, HERB, 10)
	local second = Send(Login(TAL), MOO, HERB, 10)
	local w = Login(MOO)
	w.Loot(HERB, 15)
	T.eq(w.Is(first, HERB) .. " | " .. w.Is(second, HERB), "10/0 of 10 | 5/0 of 10", "15 looted: 10 and 5")
	local before = Dump(DaylightRecipesDB.workLists)
	for _ = 1, 100 do w.O.Settle() end
	T.eq(Dump(DaylightRecipesDB.workLists), before, "as they were")
end)

-- At every step what Main has and what Main waits for make 40: no unit is in neither or in both.
-- FAULT: a letter taken out counted once more; or what is marked as sent taken off the promise before it is there.
T.case("F4 gathered, mailed, received: each unit counted once, at every step", function()
	local main = Start()
	local id = Send(main, MOO, HERB, 40)
	local function Main(what, is, held)
		local n = main.Store.Count(HERB).mine
		T.eq(n, held, what .. ": held")
		T.eq(main.WL.Promised(HERB), 40 - held, what .. ": waited for")
		T.eq(main.Is(id, HERB), is, what .. ": the list")
	end
	Main("sent", "0/0 of 40", 0)
	local w = Login(MOO)
	w.Loot(HERB, 25)
	w.Now({})
	w.WL.MarkSent(id, HERB, 25)
	Post(MAIN, HERB, 25)
	main = Login(MAIN)
	Main("25 in the mail", "25/0 of 40", 0)
	main.Mail(function()
		T.eq(main.Is(id, HERB), "25/0 of 40", "the letter seen, not taken: not here yet")
		main.Take()
	end)
	Main("taken out", "25/25 of 40", 25)
	main.Mail()
	Main("the empty mailbox once more", "25/25 of 40", 25)
	main.Bank(function() HELD[MAIN], BANKED[MAIN] = {}, { [HERB] = 25 } end)
	Main("into the bank", "25/25 of 40", 25)
	main.Bank(function() HELD[MAIN], BANKED[MAIN] = { [HERB] = 25 }, {} end)
	Main("and out of it", "25/25 of 40", 25)
	main = Login(MAIN)
	Main("after a reload", "25/25 of 40", 25)
	w = Login(MOO)
	w.Loot(HERB, 15)
	w.WL.MarkSent(id, HERB, 15)
	w.Now({})
	Post(MAIN, HERB, 15)
	main = Login(MAIN)
	main.Mail(main.Take)
	Main("the rest", "40/40 of 40", 40)
	T.eq(main.WL.Status(id), "done", "done")
	T.ok(main.WL.Get(id).closed ~= nil, "and over")
end)

-- Moo has gathered 25 of 40 and marked them as sent (unmarked: nobody pressed that); Main is on, and no letter is there yet.
local function Underway(unmarked)
	local id = Send(Start(), MOO, HERB, 40)
	local w = Login(MOO)
	w.Loot(HERB, 25)
	w.Now({})
	if not unmarked then w.WL.MarkSent(id, HERB, 25) end
	return Login(MAIN), id
end

-- (F4b, a letter left in the mailbox, asks the real Shop: it is before F12, where every file is loaded.)

-- FAULT: only one order of the two events counted; or the Auction House's goods taken for Moo's.
T.case("F4c what is taken from Moo's letter counts, whichever event comes first; the Auction House's and the like never", function()
	for what, bagsFirst in pairs({ ["the inbox first"] = false, ["the bags first"] = true }) do
		local main, id = Underway()
		Post(MAIN, HERB, 25)
		main.Mail(main.Take, bagsFirst)
		T.eq(main.Is(id, HERB), "25/25 of 40", what .. ": 25")
	end
	for what, o in pairs({ ["an auction won"] = { subject = "Auction won: Peacebloom" }, ["one with an invoice"] = { invoice = "buyer" },
		["a returned one"] = { returned = true }, ["cash on delivery"] = { cod = 500 }, ["a game master's"] = { gm = true } }) do
		local main, id = Underway()
		Post(MAIN, HERB, 25, o)
		main.Mail(main.Take)
		T.eq(main.Is(id, HERB), "25/0 of 40", what .. ": none")
		T.eq(main.Store.Count(HERB).mine, 25, what .. ": (and it was taken)")
	end
	local main, id = Underway()
	Post(MAIN, HERB, 10, { subject = "Auction won: Peacebloom" })
	Post(MAIN, HERB, 30)
	main.Mail(function() main.Take(true) end)
	T.eq(main.Is(id, HERB), "25/25 of 40", "30 of Moo's beside 10 bought: the 25 that were sent, no more")
end)

-- (Ruling 12: only the character a list is out to, by the name as the game gives it. With a realm part it may be somebody else's.)
-- FAULT: any player's letter counted; a realm part cut off before the names are compared; a name that only begins alike; no name taken
-- for a yes.
T.case("F4c2 who sent it: Moo; not Moo with a realm part, nobody else, and not one that can't be read", function()
	for _, v in ipairs({ { "Moo", 25 }, { "Moo-Whitemane", 0 },{ "Buddy", 0 }, { "Buddy-Whitemane", 0 }, { "Mooey", 0 }, { "Tal", 0, "(an alt without a list)" },
		{ false, 0 }, { "", 0 }, { HIDDEN, 0, "(not to be read)" } }) do
		local main, id = Underway()
		Post(MAIN, HERB, 25, { sender = v[1] })
		main.Mail(main.Take)
		local what = "from " .. tostring(v[1]) .. " " .. (v[3] or "")
		T.eq(main.Store.Count(HERB).mine, 25, what .. ": (taken)")
		T.eq(main.Is(id, HERB), "25/" .. v[2] .. " of 40", what)
	end
	local main, id = Underway()
	Post(MAIN, HERB, 10, { sender = "Buddy" })
	Post(MAIN, HERB, 15)
	main.Mail(main.Take)
	T.eq(main.Is(id, HERB), "25/0 of 40", "the friend's 10 taken, Moo's 15 left lying: none")
	main.Mail(main.Take)
	T.eq(main.Is(id, HERB), "25/15 of 40", "Moo's 15 taken: 15")
end)

-- (Ruling 19: until a reading names its sender a letter is nobody's, and being named is neither a gain nor a loss.)
-- FAULT: what the unread letter holds summed with the other letters: once named they are missed there, and the bags' gain is taken for that.
T.case("F4c3 a letter first read without its sender, then with Moo's name, then taken: counted once", function()
	for _, unread in ipairs({ { false, "no sender" }, { HIDDEN, "one not to be read" } }) do
		for what, bagsFirst in pairs({ ["the inbox first"] = false, ["the bags first"] = true }) do
			what = unread[2] .. ", " .. what
			local main, id = Underway()
			Post(MAIN, HERB, 25, { sender = unread[1] })
			main.Mail(function()
				INBOX[MAIN][1].sender = "Moo"
				main.Tell("MAIL_INBOX_UPDATE")
				T.run(1)
				T.eq(main.Is(id, HERB), "25/0 of 40", what .. ": named, not taken")
				main.Take()
			end, bagsFirst)
			T.eq(main.Store.Count(HERB).mine, 25, what .. ": (taken)")
			T.eq(main.Is(id, HERB), "25/25 of 40", what .. ": 25")
			main.Mail()
			T.eq(main.Is(id, HERB), "25/25 of 40", what .. ": the empty mailbox once more: still 25")
		end
	end
end)

-- FAULT: a letter without a sender given to the only alt with a list; or being named taken for goods that left a letter.
T.case("F4c4 never named, then taken: none; named and left lying: none, until it is taken itself", function()
	local main, id = Underway()
	Post(MAIN, HERB, 25, { sender = false })
	main.Mail(function()
		main.Tell("MAIL_INBOX_UPDATE")
		T.run(1)
		main.Take()
	end)
	T.eq(main.Store.Count(HERB).mine .. " " .. main.Is(id, HERB), "25 25/0 of 40", "never named: taken, and none counted")
	main, id = Underway()
	Post(MAIN, HERB, 25, { sender = "Buddy" })
	Post(MAIN, HERB, 25, { sender = false })
	main.Mail(function()
		INBOX[MAIN][2].sender = "Moo"
		main.Tell("MAIL_INBOX_UPDATE")
		T.run(1)
		main.Take()
	end)
	T.eq(HELD[MAIN][HERB] .. " " .. main.Is(id, HERB), "25 25/0 of 40", "Moo's named and left lying, a friend's 25 taken: none")
	main.Mail(main.Take)
	T.eq(HELD[MAIN][HERB] .. " " .. main.Is(id, HERB), "50 25/25 of 40", "Moo's taken at the next visit: 25")
end)

-- FAULT: Gained called with "u" for every rise nothing explains (the bank's first reading among them).
T.case("F4d the bank, first read or later, the account's bank and a trade are no arrival (F4e: Mark as Received is for those)", function()
	local main, id = Underway(true)
	BANKED[MAIN] = { [HERB] = 20 }
	main.Bank()
	T.eq(main.Store.Count(HERB).mine, 20, "(the bank read for the first time: 20 there)")
	T.eq(main.Is(id, HERB), "25/0 of 40", "the first reading: none")
	BANKED.shared = { [HERB] = 5 }
	main.Bank()
	T.eq(main.Is(id, HERB), "25/0 of 40", "5 more in the account's bank: none")
	main.Bank(function() HELD[MAIN], BANKED[MAIN], BANKED.shared = { [HERB] = 25 }, {}, {} end)
	T.eq(main.Store.Count(HERB).mine .. " " .. main.Is(id, HERB), "25 25/0 of 40", "all of it into the bags: none")
	HELD[MAIN] = { [HERB] = 32 }
	main.BagsMoved()
	T.run(5)
	T.eq(main.Store.Count(HERB).mine .. " " .. main.Is(id, HERB), "32 25/0 of 40", "7 by trade: none")
end)

-- ---- F5 to F8: the buy list -------------------------------------------------------------------------------------------------
Logout()
local function RowOf(list, item) for _, r in ipairs(list) do if r.itemID == item then return r end end end
do     -- (F5 to F11 share the runner's own NS; F12 and its kin, after the end of this block, make their own.)
-- What is promised: item -> units, all by Moo.
local PROMISED = {}
local ns, Shop = NS, NS.Shop
ns.WorkLists = {
	Promised = function(item) return PROMISED[item] or 0 end,
	For = function() return {} end, Status = function() return "open" end, Get = Nothing,
	From = function()
		local items = {}
		for item, n in pairs(PROMISED) do items[#items + 1] = { item = item, want = n, asked = n, done = 0, sent = 0, got = 0 } end
		return items[1] and { { id = 1, v = 1, kind = "gather", from = MAIN, to = MOO, fromName = "Main", toName = "Moo", made = GAME.clock, items = items } } or {}
	end,
}
local THREAD = 2320
local function Queued(promised)
	GAME.queue, GAME.bags, GAME.removed, GAME.queueBy = { [THREAD] = 40 }, { [THREAD] = 10 }, {}, nil
	GAME.vendorPrice, GAME.money, GAME.limit, GAME.total, GAME.bought, GAME.deliver = { [THREAD] = 10 }, 100000, {}, {}, {}, nil
	PROMISED = { [THREAD] = promised }
	ns.Store.version = ns.Store.version + 1
	ns.Calc.Forget()
end

-- FAULT: Promised not taken off `buy`; or taken off the need, so held units are lost.
T.case("F5 what an alt was sent for isn't bought; back on the list after Cancel; never under nothing", function()
	-- (ALTS_WAVE1.md's vectors, 30 short: what is promised, then what is waited for and what is bought.)
	for _, v in ipairs({ { 0, 0, 30 }, { 10, 10, 20 }, { 30, 30, 0 }, { 50, 30, 0 } }) do
		Queued(v[1])
		local list, _, _, _, waits = Shop.List()
		local waiting, buy = RowOf(waits, THREAD), RowOf(list, THREAD)
		T.eq((waiting and waiting.waiting or 0) .. " " .. (buy and buy.buy or 0), v[2] .. " " .. v[3], v[1] .. " promised: waited for, to buy")
	end
	local lists = ns.WorkLists
	ns.WorkLists = nil
	local ok, list, _, _, _, waits = pcall(Shop.List)
	ns.WorkLists = lists
	T.ok(ok, "without the lists' file: no error (" .. tostring(list) .. ")")
	T.eq(RowOf(list, THREAD).buy .. " " .. #waits, "30 0", "without the lists' file: 30 to buy")
	Queued(12)
	T.eq(RowOf(Shop.List(), THREAD).buy, 18, "40 needed, 10 held, 12 promised: 18")
	T.eq(RowOf(Shop.List(), THREAD).need, 40, "still 40 needed")
	PROMISED = {}
	ns.Store.version = ns.Store.version + 1
	T.eq(RowOf(Shop.List(), THREAD).buy, 30, "cancelled: 30 again")
	Queued(30)
	T.eq(RowOf(Shop.List(), THREAD), nil, "all promised: nothing to buy")
	Queued(500)
	T.eq(RowOf(Shop.List(), THREAD), nil, "more promised than needed: nothing, no error")
end)

-- FAULT: the strip counting its own units from the need.
T.case("F6 Buy All Needed never buys a promised unit", function()
	Queued(12)
	GAME.limit = { [THREAD] = 18 }
	GAME.deliver = 0.1
	GAME.npc = GAME.npc or NewObj("Frame", "FakeNpcWindow")
	GAME.npc.w, GAME.npc.h = 520, 540
	T.vendor({ { id = THREAD, price = 10, stack = 1, max = 20 } })
	T.run(2)
	local strip = _G.DaylightRecipesBuyStrip
	T.ok(strip and strip:IsShown(), "(the strip is up)")
	strip.main:Click()
	local confirm = _G.DaylightRecipesConfirm
	if confirm and confirm:IsShown() then confirm.yes:Click() end
	T.run(20)
	T.eq((T.boughtOf(THREAD)), 18, "18 bought")
	T.leave()
	T.run(20)
	T.vendor({ { id = THREAD, price = 10, stack = 1, max = 20 } })
	T.run(2)
	T.ok(not strip:IsShown(), "28 held and 12 to come: no strip at the next vendor")
	T.leave()
	T.run(20)
end)

local function Sum(row, what)
	T.eq(type(row.waiting), "number", what .. ": it says how many are waited for")
	return row.gather + row.buy + row.removed + row.waiting
end
-- FAULT: `waiting` beside an unchanged `buy`; or `removed` still the whole of what is missing.
T.case("F7 the queue's costs: gather, buy, removed and waiting make up what is missing", function()
	local Gatherable = ns.Pages.Gatherable
	local function Row(what, gather, buy, removed, waiting)
		local costs = Shop.QueueCosts()
		local r = costs.rows[THREAD]
		T.ok(r ~= nil, what .. ": a row")
		T.eq(Sum(r, what), 30, what .. ": 30 in all")
		T.eq(("%d %d %d %d"):format(r.gather, r.buy, r.removed, r.waiting), ("%d %d %d %d"):format(gather, buy, removed, waiting), what .. ": each")
		T.eq(costs.cost, buy * 10, what .. ": only what is bought costs")
	end
	Queued(12)
	Row("some", 0, 18, 0, 12)
	Queued(30)
	Row("all", 0, 0, 0, 30)
	Queued(99)
	Row("more than is missing", 0, 0, 0, 30)
	Queued(0)
	Row("none", 0, 30, 0, 0)
	Queued(12)
	T.eq(Shop.Remove("queue", THREAD), true, "(taken off the list)")
	Row("the rest off the list", 0, 0, 18, 12)
	Queued(12)
	ns.Pages.Gatherable = function(item) return item == THREAD end
	local ok, err = pcall(Row, "the rest gathered", 18, 0, 0, 12)
	ns.Pages.Gatherable = Gatherable
	if not ok then error(err, 0) end
end)

-- ---- F8, F9: over the real queue, and the pages of the queue (test_look_queueview's world) ------------------------------------------------------------------
local CLOTH, SHIRT, OIL = 2589, 990001, 990002     -- (OIL: an Alchemy recipe that takes thread too)
local char, GATHERED
local function Pages(promised)
	if not ns.LookViews then
		PG.Doc(ns)
		ns.Recipes = { [SHIRT] = { 197 }, [OIL] = { 171 } }
		ns.Calc.Materials = function(spell) return spell == SHIRT and { { THREAD, 2 }, { CLOTH, 3 } } or spell == OIL and { { THREAD, 1 } } or {} end
		ns.Calc.Output, ns.Calc.VendorStock = Nothing, Nothing
		ns.Store.Char = function() return char end
		ns.Store.Slot = function(key)
			char[key] = char[key] or {}
			return char[key]
		end
		ns.Store.Count = function(id)
			local n = GAME.bags[id] or 0
			return { bags = n, bank = 0, mail = 0, mine = n, alts = {}, altTotal = 0 }
		end
		ns.Tips = { LineName = function() return "Tailoring" end }
		ns.Craft = { Count = function() return 0 end, Making = Nothing }
		ns.Can = { Gather = function(id) if GATHERED[id] then return { ok = true, how = "gather" } end end }
		ns.Where = { KnownSet = function() return {} end }
		for _, file in ipairs({ "Pages.lua", "Queue.lua", "Modules/LookViews.lua", "Modules/PinnedList.lua" }) do PG.Load(ns, file) end
		ns.Pages.Prices = Nothing
	end
	char, GATHERED = { prof = {}, known = {}, removed = {}, queue = {} }, {}
	GAME.bags, GAME.vendorPrice = { [CLOTH] = 10 }, { [THREAD] = 10 }
	GAME.db.prices["Realm-A"] = { items = { [CLOTH] = { p = 30, t = GAME.clock, q = 50 } } }
	PROMISED = promised
	ns.state.line, ns.state.linked, ns.state.skill = 197, false, 100
	ns.Store.version = ns.Store.version + 1
	ns.Calc.Forget()
	ns.Queue.Add(SHIRT, 10)
	ns.Queue.SetView("all")
end

-- FAULT: the whole promise under every profession (repair 1); or what is held handed out in another order than the promise.
T.case("F8 two professions, one promise: each unit under one of them, in the queue's order, and together the untagged list", function()
	-- 20 thread for the shirts, then 10 for the oil, 10 held. promised -> { line -> waiting, buy }.
	-- (With nothing promised each profession is shown the smaller of its need and what is missing, as before the lists: Shop.List's
	-- own head. The two can then be more than the whole; repair 1 is about a promise.)
	for promised, want in pairs({ [5] = { [197] = "5 5", [171] = "0 10" }, [12] = { [197] = "10 0", [171] = "2 8" },
		[20] = { [197] = "10 0", [171] = "10 0" }, [99] = { [197] = "10 0", [171] = "10 0" } }) do
		Pages({ [THREAD] = promised })
		GAME.bags[THREAD] = 10
		ns.Queue.Add(OIL, 10)
		local what = promised .. " promised"
		local all, sum, cost = Shop.QueueCosts(), { gather = 0, buy = 0, removed = 0, waiting = 0 }, 0
		for line, said in pairs(want) do
			local r = Shop.QueueCosts(line).rows[THREAD]
			T.ok(r ~= nil, what .. ", " .. line .. ": a row")
			T.eq(r.waiting .. " " .. r.buy, said, what .. ", " .. line .. ": waited for, to buy")
			T.eq(Sum(r, line), 10, what .. ", " .. line .. ": its 10 missing")
			for k, n in pairs(sum) do sum[k] = n + r[k] end
			cost = cost + (r.vendor or 0) + (r.ah or 0)
		end
		local r = all.rows[THREAD]
		T.eq(Sum(r, what), 20, what .. ": 20 missing in all")
		for k, n in pairs(sum) do T.eq(n, r[k], what .. ": " .. k .. " under the two makes the untagged list's") end
		T.eq(cost, (r.vendor or 0) + (r.ah or 0), what .. ": and the cost")
		T.eq(r.waiting, math.min(20, promised), what .. ": no unit of it twice, none lost")
	end
end)

-- FAULT: a recipe marked Gather gathers what an alt was sent for as well.
T.case("F8b the shirts marked Gather, 5 promised: 5 waited for, 5 to gather, the oil's 10 to buy", function()
	Pages({ [THREAD] = 5 })
	GAME.bags[THREAD] = 10
	ns.Queue.Add(OIL, 10)
	T.eq(ns.Queue.SetGather(ns.Queue.List()[1], THREAD, true), true, "(marked)")
	ns.Preview = { On = function() return true end }
	local ok, err = pcall(function()
		local r = Shop.QueueCosts().rows[THREAD]
		T.eq(("%d %d %d %d"):format(r.waiting, r.gather, r.buy, r.removed), "5 5 10 0", "in all")
		r = Shop.QueueCosts(197).rows[THREAD]
		T.eq(("%d %d %d"):format(r.waiting, r.gather, r.buy), "5 5 0", "Tailoring")
		r = Shop.QueueCosts(171).rows[THREAD]
		T.eq(("%d %d %d"):format(r.waiting, r.gather, r.buy), "0 0 10", "Alchemy")
	end)
	ns.Preview = nil
	if not ok then error(err, 0) end
end)

-- mocks_page.lua's page with what the Pop Out List button asks of it besides: the page's frame, and Take as Doc.lua's D:Take has it (a
-- piece made once for each place of its kind, its old points off, shown).
local function PageWithPieces()
	local d = PG.NewDoc()
	d.child, d.pools = CreateFrame("Frame", nil, UIParent), {}
	function d:Take(kind, make)
		local p = self.pools[kind]
		if not p then
			p = { list = {}, used = 0 }
			self.pools[kind] = p
		end
		p.used = p.used + 1
		local piece = p.list[p.used]
		if not piece then
			piece = make()
			p.list[p.used] = piece
		end
		piece:ClearAllPoints()
		piece:Show()
		return piece
	end
	return d
end

-- FAULT: `left` or `done` worked out from gather + buy + removed: a material that is only waited for reads as held.
T.case("F9 the Queue tab, the Card Look's view and the pinned list: 30 cloth, 10 held, 12 promised, 8 to buy", function()
	Pages({ [CLOTH] = 12 })
	local r = RowOf(ns.Pages.QueueMaterials().rows, CLOTH)
	T.eq(Sum(r, "the Queue tab"), 20, "the Queue tab: 20 missing")
	T.eq(r.buy .. " " .. r.waiting .. " " .. r.ahUnits .. " " .. tostring(r.ah), "8 12 8 240", "8 bought for 240, 12 waited for")
	T.eq(tostring(r.done), "false", "not done")
	T.eq(r.held, 10, "10 held, not 22")
	T.eq(r.need, 30, "of 30")
	-- (Each number with its words, among a list's parts.)
	local function Says(parts, what, ...)
		local said = {}
		for _, text in ipairs(parts or {}) do said[text] = true end
		for _, text in ipairs({ ... }) do T.ok(said[text], what .. ": " .. text .. ", in: " .. table.concat(parts or {}, " · ")) end
	end
	local words = table.concat(r.parts, " · ")
	T.ok(words:find("Waiting on Moo", 1, true) ~= nil, "it says on whom: " .. words)
	T.ok(words:find("Buy On AH 8", 1, true) ~= nil and not words:find("Buy On AH 20", 1, true), "and to buy 8: " .. words)
	Says(r.parts, "the Queue tab", "Buy On AH 8", "Waiting on Moo 12")
	local d = PageWithPieces()
	ns.Pages.Queue(d, { redraw = Nothing })
	T.ok(d:Has("Waiting on Moo"), "on the page itself")
	local drawn = d:Find("Item " .. CLOTH, true)
	T.ok(drawn ~= nil, "the cloth's row on the page")
	T.eq(drawn.right, "10 / 30", "the page: 10 held of 30")
	T.eq(drawn.sub, words, "the page: the 8 and the 12 under it")
	local mats = ns.LookViews.Materials(nil, nil, "queue")
	local m = RowOf(mats.list, CLOTH)
	T.eq(("%d %d %d %d"):format(m.need, m.held, m.waiting, m.ahUnits), "30 10 12 8", "the cards: needed, held, waited for, to buy")
	local card = ns.LookViews.Card(m)
	T.eq(card.held .. " / " .. card.need, "10 / 30", "the card: 10 held of 30")
	T.eq(card.sub, "On Hand 10 of 30", "the card says so")
	Says(card.parts, "the card", "Buy On AH 8", "Waiting on Moo 12")
	T.eq(Sum({ gather = m.gather, buy = m.vendorUnits + m.ahUnits + m.missing, removed = m.removed, waiting = m.waiting }, "the cards"), 20, "the cards: 20 missing")
	T.eq(m.left, 20, "the cards: 20 left to get")
	T.eq(RowOf(mats.done, CLOTH), nil, "the cards: not among the finished")
	T.ok(table.concat(ns.LookViews.Card(m).parts or {}, " · "):find("Waiting on Moo", 1, true) ~= nil, "the card says on whom")
	local tab = ns.PinnedList.View().tabs.ah
	T.eq(tab.units, 8, "the pinned list: 8 at the Auction House")
	local e = RowOf(tab.rows, CLOTH)
	T.ok(e ~= nil, "the pinned list: the cloth's row")
	T.eq(("%d %d %d"):format(e.need, e.held, e.units), "30 10 8", "the pinned list: needed, held, to buy")
	Says(e.card.parts, "the pinned list", "Waiting on Moo 12")
end)

-- FAULT: as above, where it is the whole of what is missing.
T.case("F9b all of it promised: nothing to buy, and still not done", function()
	Pages({ [CLOTH] = 20 })
	local r = RowOf(ns.Pages.QueueMaterials().rows, CLOTH)
	T.ok(r ~= nil, "still a row")
	T.eq(Sum(r, "the Queue tab"), 20, "20 missing")
	T.eq(r.buy .. " " .. r.waiting .. " " .. tostring(r.done) .. " " .. r.held, "0 20 false 10", "none to buy, 20 waited for, not done, 10 held")
	local mats = ns.LookViews.Materials(nil, nil, "queue")
	T.eq(RowOf(mats.done, CLOTH), nil, "the cards: not among the finished")
	T.eq(RowOf(mats.list, CLOTH).left, 20, "the cards: 20 left to get")
	T.eq(ns.PinnedList.View().tabs.ah.units, 0, "the pinned list: none at the Auction House")
end)

-- ---- F10, F11: where the lists stand -----------------------------------------------------------------------------------------------
local Any
Any = setmetatable({}, { __index = function(_, k) if type(k) == "string" then return Any end end, __call = function() return Any end })
-- A stand-in for WorkListPage that draws one line and notes what it was asked for.
local function Lists(asked)
	local function Part(name)
		return function(d, guid)
			asked[#asked + 1] = name .. " " .. tostring(guid)
			d:Line("(the lists)")
			return true
		end
	end
	return { Gathering = Part("Gathering"), Professions = Part("Professions"), CanUndo = function() return asked.undo == true end }
end

-- FAULT: the call put after the page's early returns: whoever unlearned Herbalism never sees the list; or under the zones.
T.case("F10 the Gathering page: the lists once, on top; without a gathering profession the lists alone, and only with one to show", function()
	local asked = {}
	local own = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), Plural = function(n, one, many) return n == 1 and one or many end,
		Faction = function() return "A" end, GatherZones = {}, GatherLoot = {}, GatherNodes = {}, GatherMobs = {}, state = {}, WorkListPage = Lists(asked) }
	Load("Zone.lua", own)
	Load("Gathering.lua", own)
	setmetatable(own, { __index = function(_, k)
		if type(k) == "string" and k:find("^Gather") then return nil end
		return Any
	end })
	Load("GatherPage.lua", own)
	local GP = own.GatherPage
	own.Gathering.Here = Nothing
	GP.Blacklist, GP.ZonePicker, GP.Patterns = Nothing, Nothing, Nothing
	GP.PartSections = function() return {} end
	for what, mine in pairs({ ["with Herbalism"] = { { game = 182, line = 182, name = "Herbalism", skill = 30, max = 75 } }, ["without"] = {} }) do
		wipe(asked)
		GP.Mine = function() return mine end
		local d = PG.NewDoc()
		GP.PartPage(d)
		T.eq(#asked, 1, what .. ": once")
		T.eq(d:Texts()[1], "(the lists)", what .. ": before anything else on the page")
		-- (DDS-06's reading of repair 4: without a gathering profession there is no page under them.)
		T.eq(#d:Texts() > 1, what == "with Herbalism", what .. ": the page under it only with a gathering profession")
	end
	-- Whether the page is offered at all (its chip and its entry go by this), without a gathering profession.
	GP.Mine = function() return {} end
	local list, status
	own.WorkLists = { For = function() return list and { list } or {} end, Status = function() return status end }
	local function Has(what, want, o)
		list, status, asked.undo = nil, nil, o and o.undo
		if o then
			list = { id = 1, v = 1, kind = o.kind or "gather", from = MAIN, to = MOO, closed = o.closed,
				items = { { item = HERB, want = 10, asked = 10, done = o.done or 0, sent = o.sent or 0, got = 0 } } }
			status = o.status
		end
		T.eq(GP.Has() == true, want, what)
	end
	Has("no list", false)
	Has("a new list", true, { status = "new" })
	Has("an open one", true, { status = "open" })
	Has("all gathered, not marked as sent", true, { status = "done", done = 10 })
	Has("all gathered and sent", false, { status = "done", done = 10, sent = 10 })
	-- (Ruling 14; WorkListPage's own CanUndo: test_worklists P10.) FAULT: the page gone with the press that finished the list.
	Has("all gathered and sent, and Undo still possible", true, { status = "done", done = 10, sent = 10, undo = true })
	Has("a declined one", false, { status = "declined", closed = GAME.clock })
	Has("one that has arrived", false, { status = "done", done = 10, closed = GAME.clock })
	Has("a later kind of list", false, { status = "open", kind = "craft" })
	GP.Mine = function() return { { game = 182, line = 182, name = "Herbalism", skill = 30, max = 75 } } end
	Has("Herbalism, no list", true)
end)

-- FAULT: the call only on this character's own page (an alt's returns first), or without saying whose it is.
T.case("F11 the Professions page: the lists once, this character's or the picked alt's", function()
	local asked = {}
	local own = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), Plural = function(n, one, many) return n == 1 and one or many end,
		state = {}, LINES = { [171] = true }, Get = Nothing, Ask = Nothing, NameLess = function(a, b) return a < b end, WorkListPage = Lists(asked),
		Store = { Char = function() return { name = "Main", prof = {} } end,
			Alts = function() return { [MOO] = { name = "Moo", prof = { [171] = { skill = 100, max = 150, at = GAME.clock } }, known = {}, bagsAt = GAME.clock } } end },
		Tips = { LineName = function() return "Alchemy" end }, Window = { Render = Nothing } }
	PG.Doc(own)
	own.Doc.Text = function() return NewObj("FontString") end
	setmetatable(own.Doc, { __index = function() return Nothing end })
	setmetatable(own, { __index = function() return Any end })
	WHO = MAIN
	GetProfessions = nil
	Load("WindowMenu.lua", own)
	local Menu = own.WinMenu
	Menu.Entries, Menu.Parts = function() return {} end, function() return {} end
	local function Page(who)
		wipe(asked)
		Menu.profsWho = who
		local d = PG.NewDoc()
		Menu.ProfessionsPage(d)
		return d
	end
	Page(nil)
	T.eq(table.concat(asked, ", "), "Professions nil", "this character's page: all of them, once")
	local d = Page(MOO)
	T.eq(table.concat(asked, ", "), "Professions " .. MOO, "Moo's page: those with Moo, once")
	T.ok(d:Has("Alchemy"), "(with Moo's professions on it)")
end)
end     -- (F5 to F11)

-- ---- F12: the whole way ----------------------------------------------------------------------------------------------------------
-- A session with every file a list passes through, in the .toc's order where it matters. (Last in this file: it sets the game's
-- professions and map, and Bootstrap makes GAME's price table anew.)
local function Full(guid)
	Logout()
	WHO = guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	GAME.queue, GAME.bags, GAME.queueBy, GAME.vendorPrice, GAME.removed = {}, {}, nil, {}, {}
	GetProfessions = function() if WHO ~= MAIN then return 1 end end
	GetProfessionInfo = function() return "Herbalism", 136246, 100, 150, 0, 0, 182 end
	C_Map = { GetMapInfo = function() return { name = "Desolace", mapType = 3 } end }
	local ns, frames, plain = {}, {}, CreateFrame
	-- (Heard by w.Tell: the frames of the files that read the game and of the login lines.)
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
	ns.Faction = function() return "A" end
	ns.state = { mode = "win", line = 197, skill = 150, max = 300, linked = false }
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	ns.Recipes = { [1] = { 171, { 1, 2, 3, 4 }, { HERB, 1 }, { 9999, 1 } } }
	ns.Tips = { LineName = function(line) return line == 182 and "Herbalism" or line == 171 and "Alchemy" or "Tailoring" end }
	ns.Win, ns.CostItems, ns.FocusNames, ns.Ask = {}, {}, {}, Nothing
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing }
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function() return 0 end, Make = Nothing }
	ns.Where = { Npc = Nothing, Go = Nothing, KnownSet = function() return {} end, Required = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end }
	-- One zone with one herb that asks Herbalism 1.
	ns.GatherLoot = { herb = { HERB, 100, 1 } }
	ns.GatherNodes = { [10] = { 1, "herb", 182, "Peacebloom" } }
	ns.GatherMobs = {}
	ns.GatherZones = { [1443] = { lo = 30, hi = 39, w = 4000, h = 3000, map = 1, nodes = { [10] = { 40, "" } }, mobs = {} } }
	ns.RouteData = { Gather = function(item) return item == HERB and "herb" or nil end, KIND_LINE = { herb = 182 }, Makers = function() return {} end }
	Load("Locales/Locales.lua", ns)
	ns.Store = nil
	Heard("Store.lua")
	Heard("Origins.lua")
	for _, file in ipairs({ "Calc.lua", "Prices.lua", "Shop.lua" }) do Load(file, ns) end
	AfterLoad(ns)
	ns.Calc.Materials = function(spell) return spell == 1 and { { HERB, 1 } } or {} end
	ns.Calc.Output, ns.Calc.VendorStock = Nothing, Nothing
	ns.Calc.PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end
	ns.Calc.PlanCost = function() return nil, false, "none" end
	ns.Prices.CanCheck, ns.Prices.Checking = function() return false end, Nothing
	PG.Doc(ns)
	for _, file in ipairs({ "Data/WorkLists.lua", "Zone.lua", "Gathering.lua", "Can.lua", "Modules/AltSources.lua", "RouteGuide.lua" }) do Load(file, ns) end
	-- The route: 40 of the herb for its first step, none held.
	local plan = PG.Plan()
	local step = plan.steps[1]
	step.crafts, step.perCraft.mats = 40, { { HERB, 1 } }
	step.all.need, step.all.have, step.all.src = { [HERB] = 40 }, {}, { [HERB] = { none = 40 } }
	PG.Route(ns, { [197] = plan })
	for _, file in ipairs({ "WindowPreview.lua", "Pages.lua", "Queue.lua", "RoutePage.lua", "UI/AltLines.lua" }) do Load(file, ns) end
	Heard("UI/WorkListPage.lua")
	on = frames
	for _, f in ipairs(frames) do
		local heard = f:GetScript("OnEvent")
		if heard and EVENTS.PLAYER_LOGIN and EVENTS.PLAYER_LOGIN[f] then heard(f, "PLAYER_LOGIN") end
	end
	ns.Store.SaveGathering()     -- (Core.lua's call at login)
	T.run(10)
	local w = Hands({ ns = ns, Store = ns.Store, O = ns.Origins, WL = ns.WorkLists })
	-- One of WorkListPage's pages, drawn anew, with one memory for the session.
	local memory = {}
	function w.Page(part)
		local d = PG.NewDoc()
		d.state = memory
		return d, ns.WorkListPage[part](d)
	end
	-- "to buy/waited for" of the herb, on the buy list.
	function w.Buys()
		local list, _, _, _, waits = ns.Shop.List()
		local buy, wait = RowOf(list, HERB), RowOf(waits, HERB)
		return (buy and buy.buy or 0) .. "/" .. (wait and wait.waiting or 0)
	end
	return w
end
local function Shows(d, what, ...)
	for _, text in ipairs({ ... }) do T.ok(d:Has(text), what .. ": " .. text .. "\n   on the page: " .. table.concat(d:Texts(), " | ")) end
end
-- Mark as Sent on Moo's page: the press that opens the amounts, then the one that marks them.
local function MarkAll(w)
	w.Page("Gathering"):Click("Mark as Sent")
	w.Page("Gathering"):Click("Mark as Sent")
end

-- (Store.Count has the letter's goods from the moment the inbox is read, taken or not; the list, WorkLists.Promised, waits for them
-- until they are taken. Shop.Promised takes those in Moo's letter off (rulings 8 and 12). ALTS_DESIGN.md 6: "goods in the mail stay
-- counted", "each arrival counted once". A friend's 25: held, and Moo's 40 are still to come. 60 less 25 is 35 short, all of it
-- covered by the 40: 0 to buy.
-- Ruling 17: a letter takes off no more than Moo has gathered or marked and hasn't arrived. He has gathered 25 in every row that
-- doesn't say otherwise, so a letter that takes nothing off does so for its sender.)
-- FAULT: Shop.Promised without Store.InLetters: 25 too few on the buy list while the letter lies there; or every letter taken off.
T.case("F4b a letter seen and left in the mailbox: its 25 are held or waited for, not both", function()
	-- (Needed, asked of Moo, in the letter, the letter; then Shop.Promised, and the buy list's "to buy/waited for"; then what Moo has
	-- gathered, 25 when left out, and marked as sent.)
	for _, v in ipairs({
		{ 60, 40, 25, nil, 30, "5/30", 10 },
		{ 60, 40, 25, nil, 40, "0/35", 0 },
		{ 60, 40, 25, nil, 15, "20/15", 0, 25 },
		{ 60, 40, 25, nil, 15, "20/15" },
		{ 60, 40, 0, nil, 40, "20/40" },
		{ 60, 25, 25, nil, 0, "35/0" },
		-- (An auction's are not Moo's: all 40 are still to come, and 35 are short.)
		{ 60, 40, 25, { subject = "Auction won: Peacebloom" }, 40, "0/35" },
		{ 60, 40, 25, { sender = "Moo-Whitemane" }, 40, "0/35" },
		{ 60, 40, 25, { sender = "Buddy" }, 40, "0/35" },
		{ 60, 40, 25, { sender = "Tal" }, 40, "0/35" },
		{ 60, 40, 25, { sender = false }, 40, "0/35" },
		{ 60, 40, 25, { sender = HIDDEN }, 40, "0/35" },
	}) do
		local o = v[4] or {}
		local done, sent = v[7] or 25, v[8] or 0
		local what = ("%d needed, %d asked, %d gathered, %d marked, %d in a letter from %s"):format(v[1], v[2], done, sent, v[3],
			o.subject or o.sender == false and "nobody" or o.sender or "Moo")
		DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
		Full(MOO)
		local main = Full(MAIN)
		main.ns.Queue.Add(1, v[1])
		local id = Send(main, MOO, HERB, v[2])
		local moo = Full(MOO)
		if done > 0 then moo.Loot(HERB, done) end
		if sent > 0 then T.eq(moo.WL.MarkSent(id, HERB, sent), true, what .. ": (marked)") end
		moo.Now({})
		main = Full(MAIN)
		if v[3] > 0 then Post(MAIN, HERB, v[3], v[4]) end
		main.Mail()
		T.eq(main.Store.Count(HERB).mine, v[3], what .. ": (held, by the count)")
		T.eq(main.Is(id, HERB), done .. "/0 of " .. v[2], what .. ": (none arrived, by the list)")
		T.eq(main.ns.Shop.Promised(HERB), v[5], what .. ": still to come")
		T.eq(main.Buys(), v[6], what .. ": to buy/waited for")
	end
end)

-- A new account with Moo and Main, 60 queued by Main, 40 of them asked of Moo. Returns Main's session and the list.
local function Asked40()
	DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
	Full(MOO)
	local main = Full(MAIN)
	main.ns.Queue.Add(1, 60)
	return main, Send(main, MOO, HERB, 40)
end

-- (Ruling 12: what an older version saved of the mailbox has no senders.)
-- FAULT: the old units taken for Moo's; or the new reading lost with a relog.
T.case("F4b2 a reading saved without senders counts nothing; the next one, with Moo's letter, does, after a relog too", function()
	Asked40()
	local moo = Full(MOO)
	moo.Loot(HERB, 25)
	moo.Now({})
	local saved = DaylightRecipesDB.chars[MAIN]
	saved.mail, saved.letters = { [HERB] = 25 }, { [HERB] = 25 }
	local main = Full(MAIN)
	T.eq(main.Store.Count(HERB).mine, 25, "(held, by the count)")
	T.eq(main.ns.Shop.Promised(HERB), 40, "the old reading: all 40 still to come")
	T.eq(main.Buys(), "0/35", "the old reading: to buy/waited for")
	Post(MAIN, HERB, 25)
	main.Mail()
	T.eq(main.ns.Shop.Promised(HERB) .. " " .. main.Buys(), "15 20/15", "read again, from Moo")
	main = Full(MAIN)
	T.eq(main.ns.Shop.Promised(HERB) .. " " .. main.Buys(), "15 20/15", "and after a relog")
end)

-- FAULT: WaitWord naming every open list's alt (Moo, whose 10 lie in the mailbox); or the letter's 10 taken off Tal's 5 too.
T.case("F4b3 two alts, one's whole share in the mailbox: only the other is waited for", function()
	DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
	Full(TAL)
	Full(MOO)
	local main = Full(MAIN)
	Send(main, MOO, HERB, 10)
	Send(main, TAL, HERB, 5)
	-- (Both have gathered their share: only whose letter it is tells them apart.)
	for who, n in pairs({ [MOO] = 10, [TAL] = 5 }) do
		local alt = Full(who)
		alt.Loot(HERB, n)
		alt.Now({})
	end
	main = Full(MAIN)
	local Pages, Shop = main.ns.Pages, main.ns.Shop
	T.eq(Pages.WaitWord(HERB), "Waiting on Moo, Tal", "no letter yet: both")
	T.eq(Shop.Promised(HERB), 15, "and 15 to come")
	Post(MAIN, HERB, 10)
	main.Mail()
	T.eq(main.Store.Count(HERB).mine, 10, "(Moo's letter seen, not taken)")
	T.eq(Pages.WaitWord(HERB), "Waiting on Tal", "Moo's 10 in the mailbox: Tal alone")
	T.eq(Pages.WaitWord({ [HERB] = true }, Shop.Promised(HERB)), "Waiting on Tal 5", "asked of a set of items, with the number")
	T.eq(Shop.Promised(HERB), 5, "5 to come")
end)

-- FAULT: Store.InLetters taken off whole: the 25 that lay there before the list come off its 35 too, and 25 are bought for nothing.
T.case("F4b4 a letter older than the list takes nothing off it: 25 read, then 35 asked, at every step to the last", function()
	DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
	Full(MOO)
	local main = Full(MAIN)
	main.ns.Queue.Add(1, 60)
	Post(MAIN, HERB, 25)
	main.Mail()
	T.eq(main.Store.Count(HERB).mine .. " " .. main.Buys(), "25 35/0", "25 seen in Moo's letter, no list yet: 35 to buy")
	local id = Send(main, MOO, HERB, 35)
	T.eq(main.Buys(), "0/35", "35 asked: all of them waited for")
	main.Mail()
	T.eq(main.ns.Shop.Promised(HERB) .. " " .. main.Buys(), "35 0/35", "the mailbox read again, the old letter still there")
	main.Mail(main.Take)
	T.eq(HELD[MAIN][HERB] .. " " .. main.Is(id, HERB), "25 0/0 of 35", "taken: held, and none of it the list's")
	T.eq(main.ns.Shop.Promised(HERB) .. " " .. main.Buys(), "35 0/35", "taken: as before")
	local moo = Full(MOO)
	moo.Loot(HERB, 35)
	MarkAll(moo)
	moo.Now({})
	Post(MAIN, HERB, 35)
	main = Full(MAIN)
	T.eq(main.Is(id, HERB) .. " " .. main.Buys(), "35/0 of 35 0/35", "gathered and mailed, not seen yet: still waited for")
	main.Mail()
	T.eq(main.Store.Count(HERB).mine, 60, "(the new letter seen: 60 held, by the count)")
	T.eq(main.ns.Shop.Promised(HERB) .. " " .. main.Buys(), "0 0/0", "seen: nothing to buy, nothing waited for")
	main.Mail(main.Take)
	T.eq(main.Is(id, HERB) .. " " .. main.Buys(), "35/35 of 35 0/0", "taken: all here, nothing to buy")
	T.eq(tostring(main.WL.Get(id).why), "done", "and over")
end)

-- (Ruling 18.)
-- FAULT: MarkReceived raising `got` alone: Moo reads 0 / 40, his last 15 look like the first 15, and the list never ends.
T.case("F4f 25 of 40 by hand, the other 15 gathered and mailed: the alt's page follows, and the list ends", function()
	for _, before in ipairs({ 0, 10 }) do
		local what = before .. " gathered before the hand-over"
		local _, id = Asked40()
		local moo = Full(MOO)
		if before > 0 then moo.Loot(HERB, before) end
		moo.Now({})
		local main = Full(MAIN)
		HELD[MAIN] = { [HERB] = 25 }
		main.BagsMoved()
		T.run(5)
		T.eq(main.WL.MarkReceived(id, HERB, 25), true, what .. ": 25 marked as received")
		T.eq(main.Is(id, HERB) .. " " .. main.Buys(), "25/25 of 40 20/15", what .. ": 25 here, 15 waited for, 20 to buy")
		moo = Full(MOO)
		Shows(moo.Page("Gathering"), what .. ", Moo's page", "25 / 40")
		moo.Loot(HERB, 15)
		T.eq(moo.Is(id, HERB), "40/25 of 40", what .. ": 15 looted")
		Shows(moo.Page("Gathering"), what .. ", Moo's page after it", "40 / 40", "All gathered. Mail it to Main.")
		moo.Page("Gathering"):Click("Mark as Sent")
		local d = moo.Page("Gathering")
		T.eq(d:Find("Item " .. HERB).right, "15", what .. ": Mark as Sent opens at 15")
		d:Click("Mark as Sent")
		T.eq(moo.WL.Get(id).items[1].sent, 40, what .. ": 25 by hand and 15 in the mail")
		Shows(moo.Page("Gathering"), what .. ", Moo's page, marked", "In Mail 15")
		moo.Now({})
		Post(MAIN, HERB, 15)
		main = Full(MAIN)
		main.Mail(main.Take)
		T.eq(main.Is(id, HERB) .. " " .. main.Buys(), "40/40 of 40 20/0", what .. ": all 40 here, 20 to buy")
		T.eq(tostring(main.WL.Get(id).why), "done", what .. ": and over")
	end
end)

-- (Ruling 11. Nobody pressed Mark as Sent. The list can't see the bank, so 40 are held and waited for at once until the press.)
-- FAULT: Mark as Received only with some marked as sent; or its press counted beside what the bank brought.
T.case("F4e 60 needed, 40 asked, 40 through the account's bank, nothing marked: Mark as Received, then 20 to buy", function()
	-- (What Moo's list has of it: the 40 looted; or none, had from before.)
	for _, v in ipairs({ { 40, "40" }, { 0, "1" } }) do
		local _, id = Asked40()
		local what = v[1] .. " counted by Moo"
		local moo = Full(MOO)
		if v[1] > 0 then moo.Loot(HERB, v[1]) end
		moo.Now({})
		BANKED.shared = { [HERB] = 40 }
		local main = Full(MAIN)
		main.Bank()
		T.eq(main.Store.Count(HERB).mine, 40, what .. ": (40 held)")
		T.eq(main.Is(id, HERB) .. " " .. main.WL.Get(id).items[1].sent, v[1] .. "/0 of 40 0", what .. ": (none arrived by itself, none marked)")
		T.eq(main.Buys(), "0/20", what .. ": (before the press: too few to buy)")
		-- The amount as drawn: a number alone on the herb's row.
		local d
		local function Amount()
			d = main.Page("Professions")
			for _, e in ipairs(d.items) do
				if e.kind == "row" and e.left == "Item " .. HERB and (e.right or ""):find("^%d+$") then return e.right end
			end
		end
		local n = Amount()
		Shows(d, what, "Waiting on Moo")
		T.ok(d:Button("Mark as Received") ~= nil, what .. ": Mark as Received is offered")
		if not n then
			d:Click("Mark as Received")
			n = Amount()
		end
		T.eq(n, v[2], what .. ": the amount filled in")
		for _ = 1, 60 do
			if d:Button("+").off then break end
			d:Click("+")
			n = Amount()
		end
		T.eq(n, "40", what .. ": + stops at the 40 asked")
		d:Click("Mark as Received")
		T.eq(main.Is(id, HERB), "40/40 of 40", what .. ": all 40 are here")
		T.eq(main.Buys(), "20/0", what .. ": 20 to buy, nothing waited for")
		T.eq(Full(MAIN).Buys(), "20/0", what .. ": after a reload too")
	end
end)

-- FAULT: any of the links left out: the list, what is gathered, what is taken from the mail, or the promise on the buy list.
T.case("F12 sent from the Route page, gathered, marked as sent, taken from the mail, done; the buy list at every stage", function()
	DaylightRecipesDB, HELD, BANKED, INBOX = {}, {}, {}, {}
	Full(MOO)
	local main = Full(MAIN)
	main.ns.Queue.Add(1, 60)
	T.eq(main.Buys(), "60/0", "60 queued: all to buy")

	-- The Route page, with one memory across its draws.
	local memory = {}
	local function Route()
		local d = PG.NewDoc()
		d.state = memory
		main.ns.RoutePage.Draw(d, { redraw = Nothing }, 197)
		return d
	end
	local d = Route()
	Shows(d, "the Route page", "an assist with every step that needs Herbalism")
	d:Click("Send Gathering List")
	T.eq(#main.WL.From(), 0, "the first press opens the form, and sends nothing")
	d = Route()
	Shows(d, "the form", "Items to Send", "Desolace (30-39)", "Level 60, Fine")
	d:Click("Send to Moo")
	T.eq(#main.WL.From(), 1, "one list")
	local id = main.WL.From()[1].id
	T.eq(main.Is(id, HERB), "0/0 of 40", "for the route's 40")
	T.eq(main.Buys(), "20/40", "sent: 40 waited for, 20 to buy")
	d = Route()
	T.eq(d:Button("Send Gathering List"), nil, "nothing left to send")
	Shows(d, "the Route page again", "Waiting on Moo")

	local moo = Full(MOO)
	d = moo.Page("Gathering")
	Shows(d, "Moo's Gathering page", "Gathering List From Main", "0 / 40", "Desolace (30-39)", "Level 60, Fine")
	moo.Loot(HERB, 25)
	T.eq(moo.Is(id, HERB), "25/0 of 40", "25 looted")
	Shows(moo.Page("Gathering"), "Moo's page after it", "25 / 40")
	main = Full(MAIN)
	T.eq(main.Buys(), "20/40", "gathered, still with Moo: as before")

	moo = Full(MOO)
	MarkAll(moo)
	T.eq(moo.WL.Get(id).items[1].sent, 25, "the 25 marked as sent")
	moo.Now({})
	Post(MAIN, HERB, 25)
	main = Full(MAIN)
	T.eq(main.Buys(), "20/40", "in the mail, not taken: as before")
	Shows(main.Page("Professions"), "Main's Professions page", "Waiting on Moo", "0 / 40", "In Mail 25")
	main.Mail(main.Take)
	T.eq(main.Is(id, HERB), "25/25 of 40", "taken out")
	T.eq(main.Buys(), "20/15", "25 here, 15 waited for, 20 to buy")

	moo = Full(MOO)
	moo.Loot(HERB, 15)
	Shows(moo.Page("Gathering"), "Moo's page, all of it gathered", "All gathered. Mail it to Main.")
	MarkAll(moo)
	T.eq(moo.WL.Get(id).items[1].sent, 40, "all 40 marked as sent")
	moo.Now({})
	Post(MAIN, HERB, 15)
	main = Full(MAIN)
	T.eq(main.Buys(), "20/15", "the last 15 in the mail: as before")
	main.Mail(main.Take)
	T.eq(main.Is(id, HERB), "40/40 of 40", "all of it here")
	T.eq(main.Buys(), "20/0", "nothing waited for, and the same 20 to buy")
	T.eq(main.WL.Status(id), "done", "done")
	T.ok(main.WL.Get(id).closed ~= nil, "and over")
	T.eq(#main.Page("Professions").items, 0, "off Main's page")
	T.eq(#Full(MOO).Page("Gathering").items, 0, "and off Moo's")
	T.eq(Full(MAIN).Buys(), "20/0", "after a reload the same")
end)

return T.done()
