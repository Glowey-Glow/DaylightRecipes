-- Alts, stage 2: the lists one character sends another (Data/WorkLists.lua) and their pages (UI/WorkListPage.lua), from
-- CLAUDE_TEAM/ALTS_BUILD_PLAN.md, part 3 and its rulings, and ALTS_DESIGN.md, 2, 3 and 6, written before the code.
--   W1-W3 sending     W4 the amount            W5-W7 what is gathered and what arrives, never twice; W7c, W7d whose letter it was; W7e by hand
--   W8 what is held   W9 Mark as Sent          W10 what is promised     W11-W12 states, and who may do what
--   W13 a reload      W14 a damaged file       W15 a newer version's    W16 rename, unlearn, a deleted alt
--   W17 thirty days   W18 reads and changes    W19 ALTS_WAVE1.md's fixtures      W20 Dismiss
--   P1-P6 the two pages and the login lines    P7 a declined list                P8 Mark as Received (ruling 11)
--   P9 a newer list   P10 CanUndo (ruling 14)  P11 every button pressed twice, with two lists for one item (ruling 10)
-- Real: Store.lua, WorkLists.lua, AltLines.lua, WorkListPage.lua, and in P11 Doc.lua. A session is the files loaded anew over a copy of the saved table, as after a
-- login. The test's own: the characters, and what AltSources says of them (test_alt_sources has that).
-- Not here: loot, the buy list and the pages these are drawn on (test_worklists_flow), how it looks, the letter itself.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local HERB, ALCHEMY = 182, 171
local MAIN, MOO, TAL = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C"
local A, B = 2447, 785           -- two herbs
local ROUTE = { line = ALCHEMY, key = "g", skill = 160, target = 225 }
local DAY = 86400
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
	if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Dump(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- ---- sessions --------------------------------------------------------------------------------------------------------
local WHO, NAMES, REFUSE, CHECKED, KIND, SAID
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
UnitLevel = function() return 34 end
C_Map = { GetMapInfo = function() return { name = "Desolace", mapType = 3 } end }

-- That character logs in. pages: WorkListPage.lua too; "doc": with the real Doc.lua. (The last session's timers run out while it is still on.)
local function Login(guid, pages)
	local said = SAID
	SAID = {}
	T.run(30)
	SAID, WHO = said, guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	local w = { changed = 0 }
	local ns = { ok = true, Recipes = {}, state = {}, Faction = function() return "A" end, Get = Nothing, ShowingPlan = function() return false end }
	w.ns = ns
	ns.Print = function(text) SAID[#SAID + 1] = PG.Plain(text) end
	ns.Changed = function() w.changed, w.at = w.changed + 1, ns.Store.version end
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
		-- (An alt whose gathering was read without Herbalism has unlearned it.)
		local function Record(g) return ns.Store.DB().chars[g] end
		local function Can(g, item)
			local c = Record(g)
			return c and not REFUSE[item] and (c.gather == nil or c.gather[HERB] ~= nil)
		end
		ns.AltSources = {
			Check = function(g, items, kind)
				CHECKED, KIND = g, kind
				local good, refused = {}, {}
				for _, i in ipairs(items) do
					if Can(g, i.item) then good[#good + 1] = i
					else refused[#refused + 1] = { item = i.item, want = i.want, why = "rank", need = 125, line = HERB } end
				end
				return good, refused
			end,
			-- (Both herbs ask 1, a refused one 125; can, need, line, why: test_alt_sources S16 has the real one.)
			Able = function(g, item)
				local c, need = Record(g), REFUSE[item] and 125 or 1
				if not (c and c.gather) then return nil, need, HERB, "unread" end
				local p = c.gather[HERB]
				if p and p.skill >= need then return true, need, HERB end
				return false, need, HERB, "rank"
			end,
			For = function() return {} end, Assist = function() return {} end,
			Zone = function() return { zone = 1443, lo = 30, hi = 39, level = 34, short = 0, state = "fine" } end,
		}
		Load("Data/WorkLists.lua", ns)
		if pages then
			PG.Doc(ns)
			ns.Tips = { LineName = function(line) return line == ALCHEMY and "Alchemy" or line == HERB and "Herbalism" or "Profession" end }
			ns.ItemNameOf = function(id) return "Item " .. id end
			ns.Calc = { Money = tostring, Forget = Nothing, ItemInfo = function(id) return "Item " .. id end }
			if pages == "doc" then
				ns.API = setmetatable({ Bar = function(parent) return NewObj("StatusBar", nil, parent) end }, { __index = NS.API })
				ns.Host = NS.Host
				Load("Doc.lua", ns)
			end
			ns.Gathering = setmetatable({ ZoneName = function() return "Desolace" end,
				ZoneFor = function(_, who) return { zone = 1443, lo = 30, hi = 39, level = who.level, short = 0, state = "fine" } end,
				Skills = function()
					local out = {}
					for line, p in pairs(ns.Store.Char().gather or {}) do out[line] = p.skill end
					return out
				end }, { __index = function() return Nothing end })
			Load("UI/AltLines.lua", ns)
			Load("UI/WorkListPage.lua", ns)
		end
	end)
	CreateFrame = plain
	if not ok then error(err, 0) end
	w.Store, w.WL, w.Page = ns.Store, ns.WorkLists, ns.WorkListPage
	for _, f in ipairs(frames) do
		local on = f:GetScript("OnEvent")
		if on and EVENTS.PLAYER_LOGIN and EVENTS.PLAYER_LOGIN[f] then on(f, "PLAYER_LOGIN") end
	end
	T.run(30)
	-- What it has in its bags now.
	function w.Bags(bags)
		w.Store.Char().bags = bags
		w.Store.version = w.Store.version + 1
	end
	function w.Item(id, item)
		for _, i in ipairs(w.WL.Get(id).items) do if i.item == item then return i end end
	end
	-- "done/got/sent of want"
	function w.Is(id, item)
		local i = w.Item(id, item)
		return i and ("%d/%d/%d of %d"):format(i.done or 0, i.got or 0, i.sent or 0, i.want) or "none"
	end
	return w
end
-- A new account with three characters of one server and side.
local function Start()
	DaylightRecipesDB, REFUSE, CHECKED, SAID = {}, {}, nil, {}
	NAMES = { [MAIN] = "Main", [MOO] = "Moo", [TAL] = "Tal" }
	GAME.clock = 1700000000
	Login(TAL)
	Login(MOO)
	return Login(MAIN)
end
local function Send(w, to, items, parent)
	local list = {}
	for i, e in ipairs(items) do list[i] = { item = e[1], want = e[2] } end
	GAME.clock = GAME.clock + 60
	return w.WL.Send(to, "gather", list, ROUTE, parent)
end
-- Main asks Moo for `n` of A, and Moo is on. Returns Moo's session and the list.
local function Asked(n)
	local id = Send(Start(), MOO, { { A, n } })
	T.ok(type(id) == "number", "(sent)")
	return Login(MOO), id
end

-- ---- sending -----------------------------------------------------------------------------------------------------------
-- FAULT: the whole of `items` kept where Check refused some; or the sender's name for the receiver's.
T.case("W1 a list is sent: what is on it, what was refused, and both sides see it", function()
	local w = Start()
	REFUSE[B] = true
	local id, refused = Send(w, MOO, { { A, 40 }, { B, 5 } })
	T.eq(type(id), "number", "its number")
	T.eq(CHECKED, MOO, "the alt's skill was asked")
	T.eq(KIND, "gather", "and for gathering, not for making it (test_alt_sources S14)")
	T.eq(#refused .. " " .. refused[1].item .. " " .. refused[1].why, "1 " .. B .. " rank", "the other one stays, with the reason")
	local l = w.WL.Get(id)
	T.eq(l.from .. l.to .. l.fromName .. l.toName .. l.kind, MAIN .. MOO .. "MainMoo" .. "gather", "from, to and what for")
	T.eq(l.rules .. " " .. l.faction, "US-PvE A", "server and side")
	T.eq(l.v .. " " .. l.made .. " " .. l.id, "1 " .. GAME.clock .. " " .. id, "version, time, number")
	T.eq(Dump(l.route), Dump(ROUTE), "the route it is for")
	T.eq(#l.items .. " " .. w.Is(id, A), "1 0/0/0 of 40", "the possible one alone")
	T.eq(#w.WL.From() .. " " .. #w.WL.For(), "1 0", "Main has sent one")
	w = Login(MOO)
	T.eq(#w.WL.From() .. " " .. #w.WL.For(), "0 1", "Moo has got one")
	T.eq(w.WL.For()[1].id, id, "the same")
	T.eq(DaylightRecipesDB.version, 2, "the saved table's version stays 2")
	T.eq(w.WL.Sent, nil, "WorkLists.Sent dropped out: the player presses Mark as Sent")
end)

-- FAULT: a list saved before the last of the checks.
T.case("W2 not sent: to oneself, to nobody, nothing possible, in a circle; and nothing is saved then", function()
	local w = Start()
	local function No(why, to, items, parent)
		local id, said = Send(w, to, items, parent)
		T.eq(id, nil, why .. ": no list")
		T.eq(said, why, why .. ": why")
	end
	No("self", MAIN, { { A, 5 } })
	No("gone", "Player-1-0000FFFF", { { A, 5 } })
	No("empty", MOO, {})
	REFUSE[A] = true
	No("empty", MOO, { { A, 5 } })
	local _, _, refused = Send(w, MOO, { { A, 5 } })
	T.eq(type(refused) == "table" and refused[1] and refused[1].item, A, "empty: with what was refused")
	T.eq(#w.WL.From(), 0, "nothing was saved")
	REFUSE = {}
	local first = Send(w, MOO, { { A, 5 } })
	w = Login(MOO)
	No("loop", MAIN, { { B, 5 } }, first)
	local second = Send(w, TAL, { { B, 5 } }, first)
	T.eq(type(second), "number", "on to a third character: fine")
	w = Login(TAL)
	No("loop", MOO, { { A, 1 } }, second)
	No("loop", MAIN, { { A, 1 } }, second)
end)

-- FAULT: a second list beside the first: twice the amount promised.
T.case("W3 the same material to the same alt again: the amount is set, not added", function()
	local w = Start()
	Send(w, MOO, { { A, 40 } })
	Send(w, MOO, { { A, 30 } })
	T.eq(w.WL.Promised(A), 30, "30, not 70")
	Send(w, MOO, { { B, 10 } })
	T.eq(w.WL.Promised(B), 10, "another one: its own amount")
	Send(w, TAL, { { A, 7 } })
	T.eq(w.WL.Promised(A), 37, "and another alt's is added")
end)

-- FAULT: math.max(n, 0): below what is gathered already.
T.case("W4 the amount: never below what is gathered; Buy Instead is 0; only the sender's to change", function()
	local moo, id = Asked(40)
	T.eq(moo.WL.SetWant(id, A, 50), nil, "Moo can't")
	T.eq(moo.WL.Gained(A, "g", 10), 10, "(Moo gathers 10)")
	local w = Login(MAIN)
	T.eq(w.WL.SetWant(id, A, 25), 25, "25")
	T.eq(w.Is(id, A), "10/0/0 of 25", "kept")
	T.eq(w.WL.SetWant(id, A, 5), 10, "5: the 10 gathered stay asked for")
	T.eq(w.WL.SetWant(id, A, 40), 40, "up again (Wait for Moo)")
	T.eq(w.WL.SetWant(id, A, 0), 10, "Buy Instead: the 10, the rest is bought")
	T.eq(w.WL.Promised(A), 10, "and only those are waited for")
	T.eq(w.WL.SetWant(id, B, 5), nil, "one that isn't on the list")
end)

-- ---- what is gathered, what arrives ----------------------------------------------------------------------------------------
-- FAULT: "b" or "c" taken like "g"; or no limit at what is asked.
T.case("W5 looted counts on Moo's list, up to the amount; bought, made and unknown add nothing", function()
	local w, id = Asked(40)
	T.eq(w.WL.Gained(A, "g", 10), 10, "10 looted")
	T.eq(w.Is(id, A), "10/0/0 of 40", "10 done")
	for _, how in ipairs({ "b", "c", "u" }) do
		for _, from in ipairs({ MOO, MAIN }) do T.eq(w.WL.Gained(A, how, 5, from), 0, how .. " from " .. NAMES[from] .. ": none") end
	end
	T.eq(w.WL.Gained(B, "g", 5), 0, "another herb: none")
	T.eq(w.WL.Gained(A, "g", 0) + w.WL.Gained(A, "g", -3), 0, "nothing gained: none")
	T.eq(w.Is(id, A), "10/0/0 of 40", "still 10")
	T.eq(w.WL.Gained(A, "g", 100), 30, "100 more: 30 of them")
	T.eq(w.WL.Gained(A, "g", 1), 0, "full")
	w = Login(MAIN)
	T.eq(w.WL.Gained(A, "g", 5), 0, "Main's own gathering is nothing Moo did")
	T.eq(w.Is(id, A), "40/0/0 of 40", "40, and none of it has arrived")
end)

-- FAULT: every list given the whole of n.
T.case("W6 two lists for one herb: each unit once, the oldest list first", function()
	local first = Send(Start(), MOO, { { A, 10 } })
	local second = Send(Login(TAL), MOO, { { A, 10 } })
	local w = Login(MOO)
	T.eq(w.WL.For()[1].id .. " " .. w.WL.For()[2].id, first .. " " .. second, "oldest first")
	T.eq(w.WL.Gained(A, "g", 15), 15, "15 looted")
	T.eq(w.Is(first, A) .. " | " .. w.Is(second, A), "10/0/0 of 10 | 5/0/0 of 10", "10 and 5")
	T.eq(w.WL.Gained(A, "g", 9), 5, "9 more: 5 are left to do")
end)

-- (DDS-01's ruling 9: by hand up to what is asked; goods handed over by trade or bank may never have been counted as gathered.)
-- FAULT: Gained's `got` up to `want`: an unrelated letter with the same herb counts. MarkReceived's up to `done`, or no limit.
T.case("W7 what arrives counts once: by itself up to what the alt has gathered, by hand up to what is asked", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	w = Login(MAIN)
	T.eq(w.WL.Gained(A, "b", 5, MOO), 0, "bought ones never")
	T.eq(w.WL.Gained(A, "u", 25, MOO), 10, "25 in Moo's letter: 10 can be the list's")
	T.eq(w.Is(id, A), "10/10/0 of 40", "arrived")
	T.eq(w.WL.Gained(A, "u", 25, MOO), 0, "no more of them")
	T.eq(w.WL.MarkReceived(id, A, 5), true, "5 by hand: more than was gathered")
	T.eq(w.Is(id, A), "15/15/15 of 40", "15 are here, so 15 were gathered and handed over (ruling 18)")
	T.eq(w.WL.Promised(A), 25, "25 to come")
	T.eq(w.WL.MarkReceived(id, A, 99), true, "99 by hand")
	T.eq(w.Is(id, A), "40/40/40 of 40", "the 40 asked, no more")
	T.eq(w.WL.MarkReceived(id, A, 1), false, "full")
	T.eq(w.Is(id, A), "40/40/40 of 40", "still 40")
end)

-- (Ruling 18: what is here was gathered and handed over. With the page and the letter: test_worklists_flow F4f.)
-- FAULT: `done` and `sent` left behind `got`: the alt's next 15 fill up to 15, not 40; or set to `got` when they are above it.
T.case("W7e by hand raises gathered and sent to what is here, never lowers them, and the rest still arrives", function()
	-- (Gathered before, marked as sent before, then the list after 25 by hand.)
	for _, v in ipairs({ { 0, 0, "25/25/25 of 40" }, { 10, 0, "25/25/25 of 40" }, { 30, 0, "30/25/25 of 40" }, { 30, 28, "30/25/28 of 40" } }) do
		local w, id = Asked(40)
		local what = v[1] .. " gathered, " .. v[2] .. " sent before"
		if v[1] > 0 then w.WL.Gained(A, "g", v[1]) end
		if v[2] > 0 then w.WL.MarkSent(id, A, v[2]) end
		T.eq(Login(MAIN).WL.MarkReceived(id, A, 25), true, what .. ": 25 by hand")
		w = Login(MOO)
		T.eq(w.Is(id, A), v[3], what .. ": after it")
		local left = 40 - math.max(v[1], 25)
		T.eq(w.WL.Gained(A, "g", 99), left, what .. ": what is left to gather")
		T.eq(w.WL.MarkSent(id, A), true, what .. ": the rest marked as sent")
		T.eq(w.Is(id, A), "40/25/40 of 40", what .. ": all of it on its way")
		w = Login(MAIN)
		T.eq(w.WL.Gained(A, "u", 15, MOO), 15, what .. ": the letter's 15 count")
		T.eq(w.Is(id, A), "40/40/40 of 40", what .. ": all here")
		T.eq(tostring(w.WL.Get(id).why) .. " " .. w.WL.Promised(A), "done 0", what .. ": closed, nothing to come")
	end
end)

T.case("W7b marked as received by hand, then the letter is counted too: once", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	T.eq(w.WL.MarkReceived(id, A, 5), false, "Moo can't say what arrived")
	w = Login(MAIN)
	T.eq(w.WL.MarkReceived(id, A, 4), true, "4 by hand")
	T.eq(w.WL.Gained(A, "u", 10, MOO), 6, "the letter's 10: 6 more")
	T.eq(w.Is(id, A), "10/10/4 of 40", "10 in all; the 4 by hand were handed over (ruling 18)")
end)

-- FAULT: `from` not compared with the list's `to`: Moo's letter fills Tal's list; or no sender, or an unknown one, taken for anybody.
T.case("W7c two alts asked for one herb: a letter counts for its sender's list alone, and for none without a sender", function()
	local w = Start()
	local moos, tals = Send(w, MOO, { { A, 10 } }), Send(w, TAL, { { A, 10 } })
	T.eq(Login(MOO).WL.MarkSent(moos, A, 10), true, "(Moo sends 10)")
	T.eq(Login(TAL).WL.MarkSent(tals, A, 10), true, "(Tal sends 10)")
	w = Login(MAIN)
	T.eq(w.WL.Gained(A, "u", 15, MOO), 10, "15 from Moo: his 10")
	T.eq(w.Is(moos, A) .. " | " .. w.Is(tals, A), "0/10/10 of 10 | 0/0/10 of 10", "none of them on Tal's")
	T.eq(w.WL.Gained(A, "u", 5, TAL), 5, "5 from Tal")
	T.eq(w.Is(tals, A), "0/5/10 of 10", "on Tal's")
	-- (5 of Tal's are still to come: there is something to count wrongly.)
	T.eq(w.WL.Gained(A, "u", 5), 0, "from nobody: none")
	T.eq(w.WL.Gained(A, "u", 5, "Player-1-0000FFFF"), 0, "from one no list went to: none")
	T.eq(w.WL.Gained(A, "u", 5, MAIN), 0, "from Main itself: none")
	T.eq(w.WL.Gained(A, "u", 5, MOO), 0, "from Moo again: his list is full")
	T.eq(w.Is(moos, A) .. " | " .. w.Is(tals, A), "0/10/10 of 10 | 0/5/10 of 10", "the lists as they were")
	T.eq(w.WL.Promised(A), 5, "Tal's 5 are still waited for")
end)

-- (Two open lists to one alt for one herb: only where one of them serves another list, `parent`. The rest are joined: W3.)
-- FAULT: the newest list first; or each given the whole letter.
T.case("W7d two lists to one alt: its letter fills the lower number first, then the other", function()
	Start()
	local w = Login(TAL)
	local parent = Send(w, MAIN, { { B, 5 } })
	w = Login(MAIN)
	local first, second = Send(w, MOO, { { A, 10 } }, parent), Send(w, MOO, { { A, 10 } })
	T.ok(type(first) == "number" and type(second) == "number" and first < second, "(two lists)")
	local moo = Login(MOO)
	T.ok(moo.WL.MarkSent(first, A, 10) and moo.WL.MarkSent(second, A, 10), "(10 sent on each)")
	w = Login(MAIN)
	T.eq(w.WL.Gained(A, "u", 15, MOO), 15, "15 from Moo: all of them")
	T.eq(w.Is(first, A) .. " | " .. w.Is(second, A), "0/10/10 of 10 | 0/5/10 of 10", "10, then 5")
	T.eq(tostring(w.WL.Get(first).why) .. " " .. tostring(w.WL.Get(second).closed), "done nil", "the first is over, the other open")
end)

-- FAULT: `done = done + held`: what was looted for the list and is in the bags counts again.
T.case("W8 Count On Hand: once, and never what is counted already", function()
	local w, id = Asked(40)
	w.Bags({ [A] = 14 })
	T.eq(w.Is(id, A), "0/0/0 of 40", "held, not counted by itself")
	T.eq(w.WL.CountHeld(id, A), true, "one press")
	T.eq(w.Is(id, A), "14/0/0 of 40", "14")
	T.eq(w.WL.CountHeld(id, A), false, "again: nothing new")
	w.WL.Gained(A, "g", 10)
	w.Bags({ [A] = 24 })
	T.eq(w.WL.CountHeld(id, A), false, "10 more looted, counted as they came")
	T.eq(w.Is(id, A), "24/0/0 of 40", "24")
	w.WL.MarkSent(id, A, 24)
	w.Bags({ [A] = 3 })
	w.WL.CountHeld(id, A)
	T.eq(w.Is(id, A), "27/0/24 of 40", "24 in the mail and 3 new ones held: 27")
	w = Login(MAIN)
	w.Bags({ [A] = 99 })
	T.eq(w.WL.CountHeld(id, A), false, "Main's bags are nothing Moo has")
end)

T.case("W8b looted first, then the press; more held than asked; two lists for one herb", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	w.Bags({ [A] = 10 })
	T.eq(w.WL.CountHeld(id, A), false, "the 10 held are the 10 looted")
	T.eq(w.Is(id, A), "10/0/0 of 40", "10")
	w.Bags({ [A] = 500 })
	w.WL.CountHeld(id, A)
	T.eq(w.Is(id, A), "40/0/0 of 40", "never over the amount")
	local first = Send(Start(), MOO, { { A, 10 } })
	local second = Send(Login(TAL), MOO, { { A, 10 } })
	w = Login(MOO)
	w.Bags({ [A] = 14 })
	w.WL.CountHeld(first, A)
	w.WL.CountHeld(second, A)
	T.eq(w.Item(first, A).done + w.Item(second, A).done, 14, "14 held: 14 on both lists together")
end)

-- FAULT: a letter counted at Main both from `sent` and from `done`.
T.case("W9 Mark as Sent: by the alt; it arrives once", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	T.eq(w.WL.MarkSent(id, A, 10), true, "10 sent")
	T.eq(w.Is(id, A), "10/0/10 of 40", "in the mail")
	w = Login(MAIN)
	T.eq(w.WL.MarkSent(id, A, 1), false, "Main can't say what was sent")
	T.eq(w.WL.Promised(A), 40, "in the mail is still waited for")
	T.eq(w.WL.Gained(A, "u", 20, MOO), 10, "the letter: 10, not 20")
	T.eq(w.WL.Promised(A), 30, "30 to come")
end)

-- (DDS-01's ruling 1: held ones go in the mail too, so what is asked is the limit, not what was counted as gathered.)
-- FAULT: the amount set instead of added; an undo that takes back what has arrived; no limit at all.
T.case("W9b the amount marked: added, at most what is asked; below 0 takes back, never what has arrived", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	T.eq(w.WL.MarkSent(id, A, 4), true, "4")
	T.eq(w.WL.MarkSent(id, A, 3), true, "and 3")
	T.eq(w.Is(id, A), "10/0/7 of 40", "7 in the mail")
	T.eq(w.WL.MarkSent(id, A), true, "no amount: the rest of what is gathered")
	T.eq(w.Is(id, A), "10/0/10 of 40", "10")
	T.eq(w.WL.MarkSent(id, A), false, "none left of it")
	T.eq(w.WL.MarkSent(id, A, 0), false, "0: nothing")
	T.eq(w.WL.MarkSent(id, A, 99), true, "99")
	T.eq(w.Is(id, A), "10/0/40 of 40", "the 40 asked, no more")
	T.eq(w.WL.MarkSent(id, A, 1), false, "full")
	T.eq(w.WL.MarkSent(id, A, -5), true, "5 back")
	T.eq(w.Is(id, A), "10/0/35 of 40", "35")
	T.eq(Login(MAIN).WL.MarkReceived(id, A, 12), true, "(12 are there)")
	w = Login(MOO)
	T.eq(w.WL.MarkSent(id, A, -99), true, "99 back")
	T.eq(w.Is(id, A), "12/12/12 of 40", "the 12 that arrived stay sent, and gathered (ruling 18)")
	T.eq(w.WL.MarkSent(id, A, -1), false, "nothing more to take back")
	T.eq(w.WL.MarkSent(id, B, 1), false, "one that isn't on the list")
end)

-- FAULT: want - done.
T.case("W10 promised: asked for and not arrived, on the sender's open lists alone", function()
	local w, id = Asked(40)
	T.eq(w.WL.Promised(A), 0, "Moo is promised nothing")
	w.WL.Gained(A, "g", 15)
	w = Login(MAIN)
	T.eq(w.WL.Promised(A), 40, "gathered isn't arrived")
	T.eq(w.WL.Promised(B), 0, "another herb")
	w.WL.Gained(A, "u", 15, MOO)
	T.eq(w.WL.Promised(A), 25, "15 are here")
	T.eq(w.WL.Cancel(id), true, "cancelled")
	T.eq(w.WL.Promised(A), 0, "nothing any more")
end)

-- ---- states ------------------------------------------------------------------------------------------------------------
-- FAULT: Cancel or Decline open to both sides.
T.case("W11 new, open, done, cancelled, declined; each by the one it belongs to; a closed one doesn't count", function()
	local w, id = Asked(10)
	T.eq(w.WL.Status(id), "new", "new")
	T.eq(w.WL.Cancel(id), false, "Moo can't cancel it")
	w = Login(MAIN)
	T.eq(w.WL.Seen(id), false, "Main's look isn't Moo's")
	T.eq(w.WL.Decline(id), false, "nor can Main decline")
	T.eq(w.WL.Status(id), "new", "still new")
	w = Login(MOO)
	T.eq(w.WL.Seen(id), true, "Moo looks")
	T.eq(w.WL.Status(id), "open", "open")
	w.WL.Gained(A, "g", 10)
	w = Login(MAIN)
	w.WL.Gained(A, "u", 10, MOO)
	T.eq(w.WL.Status(id), "done", "all arrived: done")
	T.eq(w.WL.Promised(A), 0, "nothing to wait for")
	T.eq(w.WL.Cancel(id), false, "over: not cancelled after")
	w, id = Asked(10)
	T.eq(w.WL.Decline(id), true, "Moo declines")
	T.eq(w.WL.Status(id), "declined", "declined")
	T.eq(w.WL.Gained(A, "g", 5), 0, "and gathers for himself")
	w = Login(MAIN)
	T.eq(w.WL.Status(id), "declined", "Main sees it")
	T.eq(w.WL.Promised(A), 0, "and waits for nothing")
	id = Send(w, MOO, { { A, 10 } })
	w.WL.Cancel(id)
	T.eq(w.WL.Status(id), "cancelled", "cancelled")
	T.eq(Login(MOO).WL.Gained(A, "g", 5), 0, "Moo's loot isn't counted for it")
	T.eq(w.WL.Status(987654), nil, "no such list")
	T.eq(w.WL.Get(987654), nil, "none")
end)

-- FAULT: closed once it is gathered: the sender buys what is in the mail.
T.case("W11b all gathered is done, and not over: still waited for until it has arrived", function()
	local w, id = Asked(10)
	w.WL.Gained(A, "g", 10)
	T.eq(w.WL.Status(id), "done", "Moo: nothing left to gather")
	T.eq(w.WL.Get(id).closed, nil, "not closed")
	w = Login(MAIN)
	T.eq(w.WL.Status(id) .. " " .. w.WL.Promised(A), "done 10", "Main: done, and 10 to come")
	T.eq(w.WL.Gained(A, "u", 9, MOO), 9, "(9 arrive)")
	T.eq(tostring(w.WL.Get(id).closed) .. " " .. w.WL.Promised(A), "nil 1", "one is missing: still not closed")
	w.WL.Gained(A, "u", 1, MOO)
	T.ok(w.WL.Get(id).closed ~= nil, "the last one: closed")
	T.eq(w.WL.Get(id).why, "done", "as done")
end)

-- FAULT: From and For without asking who is on.
T.case("W12 a third character has nothing of it and changes nothing", function()
	local moo, id = Asked(10)
	-- (5 gathered and not arrived: there is something a letter could be counted for.)
	T.eq(moo.WL.Gained(A, "g", 5), 5, "(Moo gathers 5)")
	local w = Login(TAL)
	local before = Dump(DaylightRecipesDB.workLists)
	T.eq(#w.WL.For() + #w.WL.From(), 0, "no list")
	T.eq(w.WL.Seen(id) or w.WL.Cancel(id) or w.WL.Decline(id) or w.WL.CountHeld(id, A) or w.WL.MarkSent(id, A, 1) or w.WL.MarkReceived(id, A, 1)
		or w.WL.Dismiss(id), false, "every press refused")
	T.eq(w.WL.SetWant(id, A, 1), nil, "the amount too")
	T.eq(w.WL.Gained(A, "g", 5) + w.WL.Gained(A, "u", 5, MOO) + w.WL.Promised(A), 0, "nothing counted")
	T.eq(Dump(DaylightRecipesDB.workLists), before, "the lists as they were")
end)

-- ---- the saved table --------------------------------------------------------------------------------------------------------
-- FAULT: a cached count written at logout only; or `next` starting at 1 each session.
T.case("W13 after a reload everything is there, and a new list has a new number", function()
	local w, id = Asked(40)
	w.WL.Seen(id)
	w.WL.Gained(A, "g", 10)
	w.WL.MarkSent(id, A, 10)
	local before = Dump(w.WL.Get(id))
	w = Login(MOO)
	T.eq(Dump(w.WL.Get(id)), before, "Moo's, after a reload")
	w = Login(MAIN)
	T.eq(Dump(w.WL.Get(id)), before, "Main's, the same list")
	local other = Send(w, TAL, { { A, 5 } })
	T.ok(type(other) == "number" and other ~= id, "a number of its own")
	T.eq(#w.WL.From(), 2, "both")
end)

-- FAULT: ipairs(l.items) on what isn't a table; or the good list thrown out with the bad one.
local DAMAGE = {
	{ "the whole table is a word", function(db) db.workLists = "x" end, false },
	{ "no lists in it", function(db) db.workLists = { v = 1 } end, false },
	{ "its lists are a number", function(db) db.workLists.lists = 7 end, false },
	{ "its next number is gone", function(db) db.workLists.next = nil end, true },
	{ "its next number is a word", function(db) db.workLists.next = "x" end, true },
	{ "entries that are no lists", function(db) db.workLists.lists[50], db.workLists.lists.x, db.workLists.lists[51] = "x", 5, {} end, true },
	{ "a list without materials", function(db) db.workLists.lists[50] = { id = 50, v = 1, kind = "gather", from = MAIN, to = MOO, items = "x" } end, true },
	{ "materials without a number", function(db)
		db.workLists.lists[50] = { id = 50, v = 1, kind = "gather", from = MAIN, to = MOO, made = 1, items = { "x", {}, { item = A }, { item = "x", want = "y" } } }
	end, true },
}
for _, bad in ipairs(DAMAGE) do
	T.case("W14 a damaged file, " .. bad[1] .. ": no error, the good list stays, a new one can be sent", function()
		local id = Send(Start(), MOO, { { A, 40 } })
		bad[2](DaylightRecipesDB)
		for _, who in ipairs({ MOO, MAIN }) do
			local w = Login(who)
			local lists = who == MOO and w.WL.For() or w.WL.From()
			T.eq(type(lists), "table", NAMES[who] .. ": the lists")
			for _, l in ipairs(lists) do w.WL.Status(l.id) end
			w.WL.Gained(A, who == MOO and "g" or "u", 1, MOO)
			T.ok(type(w.WL.Promised(A)) == "number", NAMES[who] .. ": a number promised")
			if bad[3] then T.eq(w.Item(id, A) and w.Item(id, A).want, 40, NAMES[who] .. ": the good list is there") end
		end
		local w = Login(MAIN)
		local new = Send(w, TAL, { { B, 3 } })
		T.eq(type(new), "number", "a new one goes out")
		if bad[3] then T.ok(new ~= id and w.Item(id, A) ~= nil, "without taking the good one's place") end
		T.eq(#Login(TAL).WL.For(), 1, "and arrives")
	end)
end

-- FAULT: v not looked at; or what isn't known taken out while reading.
T.case("W15 a list from a newer version: shown, never changed", function()
	local moo, id = Asked(40)
	-- (10 gathered and not arrived: of this version's list a letter from Moo would count.)
	T.eq(moo.WL.Gained(A, "g", 10), 10, "(Moo gathers 10)")
	local l = DaylightRecipesDB.workLists.lists[id]
	l.v, l.later = 2, { x = 1 }
	l.items[1].later = "y"
	local before = Dump(l)
	for _, who in ipairs({ MOO, MAIN }) do
		local w = Login(who)
		T.eq(#(who == MOO and w.WL.For() or w.WL.From()), 1, NAMES[who] .. ": shown")
		T.eq(w.WL.Status(id), "newer", NAMES[who] .. ": as a newer one")
		local copy = w.WL.Get(id)
		T.eq(tostring(copy.newer) .. " " .. copy.items[1].want, "true 40", NAMES[who] .. ": with what this version knows of it")
		copy.items[1].want = 1
		w.Bags({ [A] = 9 })
		T.eq(w.WL.Seen(id) or w.WL.Cancel(id) or w.WL.Decline(id) or w.WL.CountHeld(id, A) or w.WL.MarkSent(id, A, 1) or w.WL.MarkReceived(id, A, 1), false,
			NAMES[who] .. ": every press refused")
		T.eq(w.WL.SetWant(id, A, 1), nil, NAMES[who] .. ": the amount too")
		T.eq(w.WL.Gained(A, "g", 5) + w.WL.Gained(A, "u", 5, MOO), 0, NAMES[who] .. ": nothing counted on it")
		GAME.clock = GAME.clock + 40 * DAY
	end
	Login(MAIN)
	T.eq(Dump(DaylightRecipesDB.workLists.lists[id]), before, "in the saved file every field as it was")
end)

T.case("W15b the whole table from a newer version: left alone, and nothing is sent", function()
	Start()
	DaylightRecipesDB.workLists = { v = 9, next = 3, lists = { [2] = { id = 2, v = 1, from = MAIN, to = MOO, kind = "gather",
		items = { { item = A, want = 5, done = 5, sent = 0, got = 0 } } } }, box = { "x" } }
	local before = Dump(DaylightRecipesDB.workLists)
	local w = Login(MAIN)
	T.eq(type(w.WL.For()) .. type(w.WL.From()), "tabletable", "no error")
	local id, why = Send(w, MOO, { { A, 5 } })
	T.eq(tostring(id) .. " " .. tostring(why), "nil newer", "not sent, for that")
	T.eq(w.WL.Gained(A, "u", 5, MOO), 0, "Moo's 5 aren't counted")
	w.WL.Cancel(2)
	T.eq(Dump(DaylightRecipesDB.workLists), before, "as it was")
end)

-- FAULT: the alt looked up by its name.
T.case("W16 the alt renamed: the list goes with it; unlearned: the counts stay; deleted: said, and cancelled", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	NAMES[MOO] = "Moofasa"
	w = Login(MOO)
	T.eq(#w.WL.For() .. " " .. w.Is(id, A), "1 10/0/0 of 40", "renamed: the same list")
	w.Store.Char().gather = { [186] = { skill = 1, max = 75, at = GAME.clock } }
	w = Login(MOO)
	T.eq(w.Is(id, A), "10/0/0 of 40", "Herbalism unlearned: the counts are kept")
	DaylightRecipesDB.chars[MOO] = nil
	w = Login(MAIN)
	T.eq(w.WL.Status(id), "gone", "deleted: gone")
	T.eq(w.Is(id, A), "10/0/0 of 40", "its list is still there")
	T.eq(w.WL.Cancel(id), true, "and can be cancelled")
	T.eq(w.WL.Promised(A), 0, "nothing waited for")
end)

-- FAULT: the whole amount promised for good by a character that is gone.
T.case("W16b the alt deleted: only what was marked as sent is still waited for", function()
	local w, id = Asked(40)
	w.WL.Gained(A, "g", 10)
	w.WL.MarkSent(id, A, 4)
	DaylightRecipesDB.chars[MOO] = nil
	w = Login(MAIN)
	T.eq(w.WL.Status(id) .. " " .. w.WL.Promised(A), "gone 4", "4 in the mail, the rest nobody gathers")
	T.eq(w.WL.Gained(A, "u", 4, MOO), 4, "(the letter)")
	T.eq(w.WL.Promised(A), 0, "they arrived")
end)

-- FAULT: the thirty days counted from `made`: an open list goes too.
T.case("W17 a closed list goes after thirty days, an open one never", function()
	local w = Start()
	local over, open = Send(w, MOO, { { A, 5 } }), Send(w, TAL, { { A, 5 } })
	w.WL.Cancel(over)
	GAME.clock = GAME.clock + 29 * DAY
	T.ok(Login(MAIN).WL.Get(over) ~= nil, "after 29 days: there")
	GAME.clock = GAME.clock + 2 * DAY
	w = Login(MAIN)
	T.eq(w.WL.Get(over), nil, "after 31: gone")
	T.eq(w.WL.Status(open), "new", "the open one stays")
end)

-- FAULT: ns.Changed before the version is raised: the page is drawn from the old answers.
T.case("W18 a hundred reads change nothing; every change raises the version, then says so", function()
	local w, id = Asked(40)
	local before, version, changed = Dump(DaylightRecipesDB), w.Store.version, w.changed
	for _ = 1, 100 do
		w.WL.For()
		w.WL.From()
		w.WL.Get(id)
		w.WL.Status(id)
		w.WL.Promised(A)
	end
	T.eq(Dump(DaylightRecipesDB), before, "nothing written")
	T.eq(w.Store.version .. " " .. w.changed, version .. " " .. changed, "nobody told")
	local function Tells(what, fn)
		version, changed = w.Store.version, w.changed
		fn()
		T.ok(w.changed > changed, what .. ": the pages are told")
		T.ok(w.at > version, what .. ": with the version raised already")
	end
	Tells("Seen", function() w.WL.Seen(id) end)
	Tells("Gained", function() w.WL.Gained(A, "g", 5) end)
	Tells("MarkSent", function() w.WL.MarkSent(id, A, 5) end)
	w.Bags({ [A] = 9 })
	Tells("CountHeld", function() w.WL.CountHeld(id, A) end)
	w = Login(MAIN)
	Tells("SetWant", function() w.WL.SetWant(id, A, 30) end)
	Tells("MarkReceived", function() w.WL.MarkReceived(id, A, 1) end)
	Tells("Send", function() Send(w, TAL, { { A, 5 } }) end)
	Tells("Cancel", function() w.WL.Cancel(id) end)
end)

-- ---- ALTS_WAVE1.md's fixtures ---------------------------------------------------------------------------------------------------
-- FAULT: `next` = 1 beside a list 4; the damaged one lost; or moved to `bad` once more at each load.
T.case("W19 lists 3 (a word) and 4 (good): 4 stays, 3 is kept in bad, the next is 5; a second load changes nothing", function()
	Start()
	DaylightRecipesDB.workLists = { v = 1, lists = { [3] = "x", [4] = { id = 4, v = 1, kind = "gather", from = MAIN, to = MOO, fromName = "Main", toName = "Moo",
		made = GAME.clock, items = { { item = A, want = 5 } } } } }
	local function Read(w)
		w.WL.For()
		w.WL.From()
		return DaylightRecipesDB.workLists
	end
	local w = Login(MAIN)
	local t = Read(w)
	T.eq(w.Is(4, A), "0/0/0 of 5", "4 stays")
	T.eq(t.lists[3], nil, "3 is no list any more")
	T.eq(type(t.bad) == "table" and #t.bad, 1, "one put aside")
	T.eq(t.bad[1].id .. " " .. tostring(t.bad[1].rec), "3 x", "3, as it was")
	T.eq(t.next, 5, "the next is 5")
	local before = Dump(t)
	T.eq(Dump(Read(Login(MAIN))), before, "loaded again: the same")
	T.eq(Dump(Read(Login(MOO))), before, "and by the other character")
end)

T.case("W19b no table of lists: reading makes none", function()
	local w = Start()
	w.WL.For()
	w.WL.From()
	w.WL.Get(1)
	w.WL.Status(1)
	w.WL.Promised(A)
	w.WL.Held(A)
	w.WL.Gained(A, "g", 5)
	w.WL.Cancel(1)
	w.WL.Dismiss(1)
	T.eq(DaylightRecipesDB.workLists, nil, "still none")
end)

-- ---- Dismiss ----------------------------------------------------------------------------------------------------------------------
-- Main's list for `n` of A, declined by Moo, and Main is on. Returns Main's session and the list.
local function Declined(n)
	local w, id = Asked(n)
	T.eq(w.WL.Decline(id), true, "(declined)")
	return Login(MAIN), id
end
-- Dismiss(id) says no and changes nothing: not the lists, not the version, and nobody is told.
local function Refused(w, id, what)
	local before, version, changed = Dump(DaylightRecipesDB.workLists), w.Store.version, w.changed
	T.eq(w.WL.Dismiss(id), false, what .. ": refused")
	T.eq(Dump(DaylightRecipesDB.workLists), before, what .. ": the lists as they were")
	T.eq(w.Store.version .. " " .. w.changed, version .. " " .. changed, what .. ": no version, nobody told")
end

-- FAULT: the list only marked, so it is drawn again; the version raised twice; or ns.Changed left to the page alone.
T.case("W20 Dismiss: the sender takes a declined list away, once", function()
	local w, id = Declined(10)
	local version, changed = w.Store.version, w.changed
	T.eq(w.WL.Dismiss(id), true, "dismissed")
	T.eq(tostring(w.WL.Get(id)) .. " " .. #w.WL.From(), "nil 0", "the list is gone")
	T.eq(w.Store.version - version, 1, "the version raised once")
	T.eq(w.changed - changed, 1, "the pages told once")
	Refused(w, id, "a second press")
	Refused(w, nil, "no list named")
	Refused(w, 987654, "a list that isn't there")
	T.eq(Login(MOO).WL.Get(id), nil, "gone for Moo too")
end)

-- FAULT: any of the conditions left out.
T.case("W20b Dismiss is refused to the receiver, to a third character and while nobody is known", function()
	local w, id = Declined(10)
	WHO = nil
	Refused(w, id, "no GUID")
	WHO = MAIN
	Refused(Login(MOO), id, "Moo")
	Refused(Login(TAL), id, "Tal")
	T.eq(Login(MAIN).WL.Dismiss(id), true, "(and Main still can)")
end)

for _, s in ipairs({
	{ "new", Nothing }, { "open", function(moo, id) moo.WL.Seen(id) end },
	{ "done", function(moo) moo.WL.Gained(A, "g", 10) end, "all gathered" },
	{ "done", function(moo) moo.WL.Gained(A, "g", 10) end, "all arrived", function(w) w.WL.Gained(A, "u", 10, MOO) end },
	{ "cancelled", Nothing, nil, function(w, id) w.WL.Cancel(id) end },
	{ "gone", function() DaylightRecipesDB.chars[MOO] = nil end },
}) do
	T.case("W20c Dismiss is refused for a list that is " .. (s[3] or s[1]), function()
		local moo, id = Asked(10)
		s[2](moo, id)
		local w = Login(MAIN)
		if s[4] then s[4](w, id) end
		T.eq(w.WL.Status(id), s[1], "(" .. s[1] .. ")")
		Refused(w, id, s[3] or s[1])
	end)
end

T.case("W20d Dismiss is refused for a newer list and in a newer table", function()
	local _, id = Declined(10)
	DaylightRecipesDB.workLists.lists[id].v = 2
	Refused(Login(MAIN), id, "the list")
	_, id = Declined(10)
	DaylightRecipesDB.workLists.v = 9
	Refused(Login(MAIN), id, "the table")
end)

-- FAULT: `next` set back to the number that is free again: a list that names it as its parent gets another one.
T.case("W20e Dismiss leaves everything else: other lists, one that serves it, what was damaged, the next number", function()
	local moo, id = Asked(10)
	local child = Send(moo, TAL, { { B, 3 } }, id)
	T.eq(type(child), "number", "(Moo passed it on)")
	moo.WL.Decline(id)
	local w = Login(MAIN)
	local other = Send(w, TAL, { { A, 7 } })
	DaylightRecipesDB.workLists.bad = { { id = 99, at = 1, rec = "x" } }
	w = Login(MAIN)
	w.WL.From()
	local t = DaylightRecipesDB.workLists
	local kept, nextID = Dump({ t.lists[child], t.lists[other], t.bad }), t.next
	T.eq(w.WL.Dismiss(id), true, "dismissed")
	T.eq(Dump({ t.lists[child], t.lists[other], t.bad }), kept, "the rest as it was")
	T.eq(t.next .. " " .. t.lists[child].parent, nextID .. " " .. id, "the next number, and what the other list serves")
	local new = Send(Login(MAIN), MOO, { { A, 5 } })
	T.eq(new, nextID, "after a reload the next list has a number never used")
end)

-- ---- the pages ---------------------------------------------------------------------------------------------------------------
-- The page drawn with what it kept from the last time.
local function Drawn(w, part, state, guid)
	local d = PG.NewDoc()
	d.state = state or {}
	-- (Each button's tooltip too, which the page's stand-in doesn't keep.)
	d.tips = {}
	function d:Buttons(list)
		for _, spec in ipairs(list) do self.tips[spec.text] = spec.tip end
		return getmetatable(self).__index.Buttons(self, list)
	end
	return d, w.Page[part](d, guid)
end
local function Says(d, ...)
	for _, text in ipairs({ ... }) do T.ok(d:Has(text), text .. "\n   on the page: " .. table.concat(d:Texts(), " | ")) end
end
-- Presses that button until fn() holds (one more press where the page asks first).
local function Press(w, part, text, fn)
	local state = {}
	for _ = 1, 2 do
		if fn() then return end
		local d = Drawn(w, part, state)
		d:Click(text)
	end
	T.ok(fn(), text .. " did it")
end

-- FAULT: From for For; the heading drawn with no list.
T.case("P1 the alt's Gathering page: whose list, what for, how far, and the zone; no list: nothing", function()
	local _, id = Asked(40)
	local w = Login(MOO, true)
	w.WL.Gained(A, "g", 10)
	local d, drew = Drawn(w, "Gathering")
	T.eq(drew, true, "it drew")
	Says(d, "Gathering List From Main", "For Alchemy 160-225", "Item " .. A, "10 / 40", "Desolace (30-39)", "Level 34, Fine")
	T.ok(not d:Has("All gathered"), "not all of it yet")
	w.WL.Gained(A, "g", 30)
	Says((Drawn(w, "Gathering")), "40 / 40", "All gathered. Mail it to Main.")
	T.eq(w.WL.Get(id) ~= nil, true, "(the list)")
	w = Login(TAL, true)
	d, drew = Drawn(w, "Gathering")
	T.ok(not drew, "Tal has none")
	T.eq(#d.items, 0, "nothing drawn")
	d, drew = Drawn(w, "Professions")
	T.ok(not drew and #d.items == 0, "nor on the Professions page")
end)

-- The amounts open: the first row of A is the one with - and +.
local function Amount(w)
	local d = Drawn(w, "Gathering")
	return d:Find("Item " .. A).right, d
end

-- FAULT: the first press marks at once; Undo takes `sent` to 0, or is there with nothing to take back.
T.case("P2 Mark as Sent takes two presses: the amounts, then the mark; Undo takes the last mark back", function()
	local _, id = Asked(40)
	local w = Login(MOO, true)
	T.eq(Drawn(w, "Gathering"):Button("Undo"), nil, "nothing to undo")
	Drawn(w, "Gathering"):Click("Mark as Sent")
	local n, d = Amount(w)
	T.eq(n, "0", "nothing gathered, nothing held: 0")
	T.ok(d:Button("Mark as Sent").off, "and nothing to mark")
	d:Click("Cancel")
	T.ok(Drawn(w, "Gathering"):Button("Decline") ~= nil, "Cancel: the amounts are closed")
	T.eq(w.WL.Status(id) ~= "cancelled", true, "and the list stays")
	w.WL.Gained(A, "g", 10)
	Drawn(w, "Gathering"):Click("Mark as Sent")
	T.eq(w.Is(id, A), "10/0/0 of 40", "the first press marks nothing")
	n, d = Amount(w)
	T.eq(n, "10", "filled in with the 10 gathered")
	d:Click("Mark as Sent")
	T.eq(w.Is(id, A), "10/0/10 of 40", "the second: 10 in the mail")
	d = Drawn(w, "Gathering")
	Says(d, "In Mail 10")
	T.eq(d:Button("+"), nil, "the amounts are closed")
	w.WL.Gained(A, "g", 5)
	Drawn(w, "Gathering"):Click("Mark as Sent")
	select(2, Amount(w)):Click("Mark as Sent")
	T.eq(w.Is(id, A), "15/0/15 of 40", "5 more")
	Drawn(w, "Gathering"):Click("Undo")
	T.eq(w.Is(id, A), "15/0/10 of 40", "the last mark taken back, the first letter stays")
end)

-- FAULT: Held left out of the amount, or counted beside what was gathered of it; + past what is unsent.
T.case("P2b the amount: from what is held, changed with - and +, never over what is still unsent", function()
	local _, id = Asked(40)
	local w = Login(MOO, true)
	w.WL.Gained(A, "g", 10)
	w.WL.MarkSent(id, A, 10)
	w.Bags({ [A] = 14 })
	Drawn(w, "Gathering"):Click("Mark as Sent")
	local n, d = Amount(w)
	T.eq(n, "14", "the 14 in the bags")
	d:Click("-")
	n, d = Amount(w)
	T.eq(n, "9", "- : 5 less")
	T.eq(w.Is(id, A), "10/0/10 of 40", "nothing marked yet")
	for _ = 1, 10 do
		if d:Button("+").off then break end
		d:Click("+")
		n, d = Amount(w)
	end
	T.eq(n, "30", "+ stops at the 30 of 40 still unsent")
	for _ = 1, 10 do
		if d:Button("-").off then break end
		d:Click("-")
		n, d = Amount(w)
	end
	T.eq(n, "0", "- stops at none")
	d:Click("+")
	select(2, Amount(w)):Click("Mark as Sent")
	T.eq(w.Is(id, A), "10/0/15 of 40", "5 marked")
	w.Bags({ [A] = 500 })
	Drawn(w, "Gathering"):Click("Mark as Sent")
	T.eq((Amount(w)), "25", "500 held: the 25 still unsent")
	-- What was gathered for the list and is in the bags is one and the same.
	Asked(40)
	w = Login(MOO, true)
	w.WL.Gained(A, "g", 10)
	w.Bags({ [A] = 10 })
	Drawn(w, "Gathering"):Click("Mark as Sent")
	T.eq((Amount(w)), "10", "10 gathered are the 10 held: 10, not 20")
end)

-- FAULT: the button's number from the bags without what is counted already.
T.case("P3 Count 14 On Hand, and Decline", function()
	local _, id = Asked(40)
	local w = Login(MOO, true)
	w.Bags({ [A] = 14 })
	Drawn(w, "Gathering"):Click("Count 14 On Hand")
	T.eq(w.Is(id, A), "14/0/0 of 40", "counted")
	T.eq(Drawn(w, "Gathering"):Button("Count 14 On Hand"), nil, "the button is gone")
	Press(w, "Gathering", "Decline", function() return w.WL.Status(id) == "declined" end)
end)

T.case("P4 Herbalism unlearned: said, Can't Do, and the counts are kept", function()
	local moo, id = Asked(40)
	moo.WL.Gained(A, "g", 10)
	moo.Store.Char().gather = { [186] = { skill = 1, max = 75, at = GAME.clock } }
	local w = Login(MOO, true)
	Says((Drawn(w, "Gathering")), "Moo no longer has Herbalism. The counts are kept.", "Can't Do", "Gathered 10")
	T.eq(w.Is(id, A), "10/0/0 of 40", "kept")
end)

-- FAULT: the guid not looked at; Buy Instead that cancels the list.
T.case("P5 the sender's Professions page: waiting on whom, Buy Instead, Wait, Cancel; one alt's page has its own lists alone", function()
	local moo, id = Asked(40)
	moo.WL.Gained(A, "g", 10)
	local w = Login(MAIN, true)
	local d, drew = Drawn(w, "Professions")
	T.eq(drew, true, "it drew")
	Says(d, "Waiting on Moo", "Item " .. A, "Gathered 10")
	T.ok(Drawn(w, "Professions", nil, MOO):Has("Item " .. A), "on Moo's own page too")
	T.ok(not Drawn(w, "Professions", nil, TAL):Has("Item " .. A), "not on Tal's")
	Drawn(w, "Professions"):Click("Buy Instead")
	T.eq(w.Is(id, A), "10/0/0 of 10", "Buy Instead: the 10 gathered are still waited for")
	T.eq(w.WL.Status(id) ~= "cancelled", true, "the list stays")
	Says((Drawn(w, "Professions")), "Buying the Other 30")
	Drawn(w, "Professions"):Click("Wait for Moo")
	T.eq(w.Is(id, A), "10/0/0 of 40", "Wait for Moo: the 40 asked before")
	Press(w, "Professions", "Cancel", function() return w.WL.Status(id) == "cancelled" end)
end)

-- FAULT: a login line for a closed list, or at every login for one that was finished and seen.
T.case("P6 the login lines, one each way", function()
	local moo = Asked(40)
	moo.WL.Gained(A, "g", 10)
	local function Lines(who)
		SAID = {}
		Login(who, true)
		return table.concat(SAID, "\n")
	end
	T.eq(Lines(MOO), "Gathering List from Main: 30 left.", "Moo is told what is left")
	T.eq(Lines(TAL), "", "Tal nothing")
	T.eq(Lines(MAIN), "", "Main nothing yet")
	Login(MOO).WL.Gained(A, "g", 30)
	T.eq(Lines(MAIN), "Moo finished a Gathering List.", "Main is told it is finished")
	local w = Login(MAIN)
	w.WL.Cancel(w.WL.From()[1].id)
	T.eq(Lines(MOO), "", "a list that is over says nothing")
end)

-- FAULT: the declined list drawn as an open one; or gone from the page before the player has read it.
T.case("P7 a declined list stays on the sender's page until Dismiss, and asks nothing else", function()
	local w, id = Asked(40)
	w.WL.Decline(id)
	for _ = 1, 2 do
		w = Login(MAIN, true)
		local d, drew = Drawn(w, "Professions")
		T.eq(drew, true, "it drew")
		Says(d, "Moo declined this list.", "Item " .. A)
		T.ok(d:Button("Dismiss") ~= nil, "Dismiss is there")
		for _, text in ipairs({ "Cancel", "Buy Instead", "Wait for Moo", "Mark as Received" }) do T.eq(d:Button(text), nil, "no " .. text) end
		T.ok(not d:Has("Waiting on Moo"), "nothing is waited for")
		T.eq(w.WL.Promised(A), 0, "it is to buy again")
	end
	T.ok(Drawn(w, "Professions", nil, MOO):Has("Moo declined this list."), "on Moo's own page too")
	T.ok(not Drawn(w, "Professions", nil, TAL):Has("declined"), "not on Tal's")
	Drawn(w, "Professions"):Click("Dismiss")
	T.eq(w.WL.Get(id), nil, "dismissed")
	local d, drew = Drawn(w, "Professions")
	T.ok(not drew and #d.items == 0, "and off the page")
	w = Login(MOO, true)
	d, drew = Drawn(w, "Gathering")
	T.ok(not drew and #d.items == 0, "Moo has none")
end)

-- The sender's page with the amount of A that Mark as Received has, opened first where the page asks for that. Returns the amount as
-- drawn (a number alone, beside - and +), the page, and a function that draws it again.
local function Receiving(w)
	local state, tip = {}, nil
	local function Again()
		local d = Drawn(w, "Professions", state)
		tip = tip or d.tips["Mark as Received"]
		for _, e in ipairs(d.items) do
			if e.kind == "row" and e.left == "Item " .. A and (e.right or ""):find("^%d+$") then return e.right, d, tip end
		end
		return nil, d, tip
	end
	local n, d = Again()
	T.ok(d:Button("Mark as Received") ~= nil, "Mark as Received is there\n   on the page: " .. table.concat(d:Texts(), " | "))
	if not n then
		d:Click("Mark as Received")
		n, d = Again()
	end
	T.ok(n ~= nil and d:Button("-") ~= nil and d:Button("+") ~= nil, "an amount, with - and +\n   on the page: " .. table.concat(d:Texts(), " | "))
	return n, d, Again
end

-- (ALTS_WAVE1.md, ruling 11: goods can come through the bank or a trade, and nobody pressed Mark as Sent then.)
-- FAULT: the button only with some marked as sent; the amount from `sent` or `done` without what arrived; + past what is missing.
T.case("P8 Mark as Received: for all that hasn't arrived, sent or not, with an amount", function()
	local moo, id = Asked(40)
	moo.WL.Gained(A, "g", 25)
	T.eq((Receiving(Login(MAIN, true))), "25", "nothing sent: the 25 gathered")
	Login(MOO).WL.MarkSent(id, A, 10)
	local w = Login(MAIN, true)
	w.WL.Gained(A, "u", 4, MOO)
	local n, d, Again = Receiving(w)
	T.eq(n, "6", "10 sent, 4 counted: the other 6")
	T.eq(w.Is(id, A), "25/4/10 of 40", "nothing counted before the press")
	local tip, said = select(3, Again()), {}
	T.ok(tip ~= nil, "a tooltip")
	tip({ SetText = function(_, text) said[#said + 1] = text end, AddLine = function(_, text) said[#said + 1] = text end })
	T.eq(table.concat(said, " | "), "Mark as Received | Use this if you got the items another way, or the list didn't count the mail.", "that says when")
	d:Click("Mark as Received")
	T.eq(w.Is(id, A), "25/10/10 of 40", "the 10 sent have arrived")
	T.eq(w.WL.Promised(A), 30, "30 to come")
	n, d = Receiving(w)
	T.eq(n, "15", "all that was sent is here: the 15 gathered and not arrived")
	d:Click("Mark as Received")
	T.eq(w.Is(id, A), "25/25/25 of 40", "25 are here")
	n, d, Again = Receiving(w)
	T.eq(n, "1", "nothing sent or gathered is missing: 1")
	for _ = 1, 40 do
		if d:Button("+").off then break end
		d:Click("+")
		n, d = Again()
	end
	T.eq(n, "15", "+ stops at the 15 still asked")
	d:Click("Mark as Received")
	T.eq(w.Is(id, A), "40/40/40 of 40", "all 40")
	T.eq(w.WL.Status(id) .. " " .. w.WL.Promised(A), "done 0", "done, nothing to come")
	T.ok(w.WL.Get(id).closed ~= nil, "and over")
	T.ok(not select(2, Drawn(w, "Professions")), "off the page")
end)

-- FAULT: Buy Instead gone once all is gathered (`done < want`).
T.case("P8b all of it gathered and none here: Buy Instead and Mark as Received are both still there", function()
	local moo = Asked(40)
	moo.WL.Gained(A, "g", 40)
	local d = Drawn(Login(MAIN, true), "Professions")
	for _, text in ipairs({ "Buy Instead", "Mark as Received" }) do T.ok(d:Button(text) ~= nil, text) end
end)

-- FAULT: a button on a list this version may not write: a press that does nothing.
T.case("P9 a newer version's list: shown on both pages, with nothing to press", function()
	local _, id = Asked(40)
	DaylightRecipesDB.workLists.lists[id].v = 2
	local w = Login(MOO, true)
	w.Bags({ [A] = 14 })
	local d = Drawn(w, "Gathering")
	Says(d, "Gathering List From Main", "Item " .. A)
	for _, e in ipairs(d.items) do T.ok(e.kind ~= "button", "Moo: no button " .. tostring(e.text)) end
	d = Drawn(Login(MAIN, true), "Professions")
	Says(d, "Waiting on Moo", "Item " .. A)
	for _, e in ipairs(d.items) do T.ok(e.kind ~= "button", "Main: no button " .. tostring(e.text)) end
end)

-- (GP.Has asks CanUndo: test_worklists_flow F10.)
-- FAULT: CanUndo that is true of any list, or answers nil; the finished list off the page before its Undo.
T.case("P10 all of it marked as sent, without a gathering profession: the page stays while Undo is possible", function()
	local _, id = Asked(40)
	local w = Login(MOO, true)
	w.WL.Gained(A, "g", 40)
	w.Store.Char().gather = {}
	T.eq(w.Page.CanUndo(), false, "nothing marked: no")
	local function Mark()
		Drawn(w, "Gathering"):Click("Mark as Sent")
		Drawn(w, "Gathering"):Click("Mark as Sent")
		T.eq(w.Is(id, A), "40/0/40 of 40", "(all 40 marked)")
	end
	Mark()
	T.eq(w.Page.CanUndo(), true, "marked: yes")
	local d, drew = Drawn(w, "Gathering")
	T.ok(drew == true and d:Button("Undo") ~= nil, "the list is there, with Undo")
	d:Click("Undo")
	T.eq(w.Is(id, A), "40/0/0 of 40", "taken back")
	T.eq(w.Page.CanUndo(), false, "nothing more to take back")
	Mark()
	w = Login(MOO, true)
	T.eq(w.Page.CanUndo(), false, "after a reload: no")
	T.ok(not select(2, Drawn(w, "Gathering")), "and the finished list is off the page")
end)

-- ---- P11: the same frame pressed twice ------------------------------------------------------------------------------------------
-- One of the pages on the real Doc.lua, whose frames are used again when a page is drawn anew.
local function RealPage(w, part)
	local p = { d = w.ns.Doc.New(CreateFrame("Frame", nil, UIParent), { width = 420 }) }
	function p.Draw()
		p.d:Begin()
		w.Page[part](p.d)
		p.d:Finish()
	end
	-- The shown buttons with that text, by their place on the page.
	function p.All(text)
		local out = {}
		for _, pool in pairs(p.d.pools) do
			for _, b in ipairs(pool.list) do
				if rawget(b, "SetOff") and b:IsShown() and PG.Plain(b.text:GetText()) == text then out[#out + 1] = b end
			end
		end
		table.sort(out, function(a, b) return a.points[1][5] > b.points[1][5] end)
		return out
	end
	function p.Press(text, nth)
		local b = p.All(text)[nth or 1]
		T.ok(b ~= nil and b:IsEnabled(), "(a button to press: " .. text .. ")")
		b:Click()
		p.Draw()
		return b
	end
	-- Everything on the page, each text with its place.
	function p.Reads()
		local out = {}
		for kind, pool in pairs(p.d.pools) do
			for _, f in ipairs(pool.list) do
				if f:IsShown() then
					local said = { f.kind == "FontString" and f:GetText() or "" }
					for _, k in ipairs({ "text", "left", "right", "sub" }) do
						local fs = rawget(f, k)
						if type(fs) == "table" and fs:IsShown() then said[#said + 1] = tostring(fs:GetText()) end
					end
					out[#out + 1] = ("%s %s %s"):format(tostring(f.points[1] and f.points[1][5]), kind, table.concat(said, " / "))
				end
			end
		end
		table.sort(out)
		return table.concat(out, "\n")
	end
	p.Draw()
	return p
end
-- The saved lists without list `id`, or, with an item, without that item's row on it.
local function Rest(id, item)
	local t = Copy(DaylightRecipesDB.workLists)
	if not item then
		t.lists[id] = "x"
	else
		for n, i in ipairs(t.lists[id] and t.lists[id].items or {}) do if i.item == item then t.lists[id].items[n] = "x" end end
	end
	return Dump(t)
end
-- Presses the first `text` on the page, which is list `id`'s for A; did() says whether it worked; then the same frame once more.
-- same: the second press leaves the whole page as it is, too.
local function Twice(p, id, text, did, same)
	local others = Rest(id)
	local b = p.Press(text)
	T.eq(Rest(id), others, text .. ": the first press leaves the other list alone")
	T.ok(did(), text .. ": the first press did it")
	local reads
	others, reads = Rest(id, A), p.Reads()
	b:Click()
	p.Draw()
	T.eq(Rest(id, A), others, text .. ": the second press changes no other list and no other item")
	if same then T.eq(p.Reads(), reads, text .. ": and nothing on the page") end
end
-- Two lists for Moo with the same two items, from Main (10 of A) and from Tal (40), and Moo is on. before(w): what Moo did.
local function ToMoo(before)
	local first = Send(Start(), MOO, { { A, 10 }, { B, 5 } })
	local second = Send(Login(TAL), MOO, { { A, 40 }, { B, 7 } })
	local w = Login(MOO, "doc")
	if before then before(w) end
	return w, first, second, RealPage(w, "Gathering")
end
-- Two lists of Main's with the same two items, to Moo and to Tal, and Main is on. before(w, first, second): what Main did.
local function FromMain(before)
	local w = Start()
	local first, second = Send(w, MOO, { { A, 10 }, { B, 5 } }), Send(w, TAL, { { A, 40 }, { B, 7 } })
	if before then before(w, first, second) end
	w = Login(MAIN, "doc")
	return w, first, second, RealPage(w, "Professions")
end
local function Looted(w) w.WL.Gained(A, "g", 15) end     -- (10 for the first list, 5 for the second)
-- A case with the game's globals Doc.lua calls without asking whether they are there (wipe is at the top), for that case alone.
local function DocCase(name, fn)
	T.case(name, function()
		local add, was = { GameTooltip = setmetatable({}, { __index = function() return Nothing end }),
			IsShiftKeyDown = function() return false end, IsModifiedClick = function() return false end }, {}
		for k, v in pairs(add) do
			was[k] = rawget(_G, k)
			if was[k] == nil then _G[k] = v end
		end
		local ok, err = pcall(fn)
		for k in pairs(add) do _G[k] = was[k] end
		if not ok then error(err, 0) end
	end)
end

-- FAULT, in each: one pool for all lists ("list-decline"), or one for each item ("list-buy:" .. item): the second list's button is
-- drawn on the frame the first one's was.
DocCase("P11Decline", function()
	local w, first, second, p = ToMoo()
	Twice(p, first, "Decline", function() return w.WL.Status(first) == "declined" end)
	T.eq(w.WL.Status(second), "open", "Tal's list is still open")
end)

DocCase("P11Count On Hand", function()
	local w, first, second, p = ToMoo(function(w) w.Bags({ [A] = 14 }) end)
	Twice(p, first, "Count 10 On Hand", function() return w.Item(first, A).done == 10 end)
	T.eq(w.Is(second, A), "0/0/0 of 40", "Tal's list: not counted")
	T.eq(#p.All("Count 4 On Hand"), 1, "(its own button is there, for the other 4)")
end)

DocCase("P11Mark as Sent, and Undo", function()
	local w, first, second, p = ToMoo(Looted)
	Twice(p, first, "Mark as Sent", function() return #p.All("+") > 0 end)
	T.eq(w.Item(first, A).sent + w.Item(second, A).sent, 0, "opened with two presses: nothing marked")
	-- (Both lists' amounts open: the second button is Tal's.)
	p.Press("Mark as Sent", 2)
	Twice(p, first, "Mark as Sent", function() return w.Item(first, A).sent == 10 end)
	T.eq(w.Item(second, A).sent, 0, "Tal's list: nothing marked")
	p.Press("Mark as Sent", 2)
	T.eq(w.Item(second, A).sent, 5, "(now it is)")
	T.eq(#p.All("Undo"), 2, "(an Undo on each)")
	Twice(p, first, "Undo", function() return w.Item(first, A).sent == 0 end)
	T.eq(w.Item(second, A).sent, 5, "Tal's list: its mark stays")
end)

DocCase("P11the amounts' Cancel, and their - and +", function()
	local w, first, second, p = ToMoo(Looted)
	local function Both()
		p.Press("Mark as Sent", 1)
		p.Press("Mark as Sent", 2)
	end
	Both()
	Twice(p, first, "Cancel", function() return #p.All("Decline") == 1 end, true)
	p.Press("Mark as Sent", 1)
	-- (The first list's -, then its amounts are closed: Tal's move up to their place.)
	for _, sign in ipairs({ "-", "+" }) do
		local b = p.Press(sign == "+" and "-" or sign)
		if sign == "+" then b = p.Press("+") end
		p.Press("Cancel")
		local reads = p.Reads()
		b:Click()
		p.Draw()
		T.eq(p.Reads(), reads, sign .. ": Tal's amounts stay")
		p.Press("Mark as Sent", 1)
	end
	T.eq(w.Item(first, A).sent + w.Item(second, A).sent, 0, "nothing marked by any of it")
end)

DocCase("P11the sender's Cancel", function()
	local w, first, second, p = FromMain()
	Twice(p, first, "Cancel", function() return w.WL.Status(first) == "cancelled" end)
	T.eq(w.WL.Status(second), "new", "Tal's list is still open")
end)

DocCase("P11Buy Instead, and Wait for", function()
	local w, first, second, p = FromMain()
	Twice(p, first, "Buy Instead", function() return w.Item(first, A).want == 0 end)
	T.eq(w.Item(second, A).want .. " " .. w.Item(first, B).want, "40 5", "Tal's 40 and the other item's 5 are still waited for")
	w, first, second, p = FromMain(function(on, one, two)
		on.WL.SetWant(one, A, 0)
		on.WL.SetWant(two, A, 0)
	end)
	Twice(p, first, "Wait for Moo", function() return w.Item(first, A).want == 10 end)
	T.eq(w.Item(second, A).want, 0, "Tal's: still bought instead")
end)

DocCase("P11Mark as Received", function()
	local w, first, second, p = FromMain()
	-- (The press that opens the amount, then the one that counts it.)
	Twice(p, first, "Mark as Received", function() return #p.All("+") > 0 end)
	T.eq(w.Item(second, A).got, 0, "Tal's list: nothing arrived")
	if w.Item(first, A).got == 0 then Twice(p, first, "Mark as Received", function() return w.Item(first, A).got > 0 end) end
	T.eq(w.Item(second, A).got, 0, "still nothing")
end)

DocCase("P11Dismiss", function()
	local w, first, second, p = FromMain(function(_, one, two)
		T.ok(Login(MOO).WL.Decline(one) and Login(TAL).WL.Decline(two), "(both declined)")
	end)
	Twice(p, first, "Dismiss", function() return w.WL.Get(first) == nil end)
	T.eq(w.WL.Status(second), "declined", "Tal's stays until it is dismissed itself")
end)

return T.done()
