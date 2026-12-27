-- Alts, stage 1: what the pages say of an alt (UI/AltLines.lua) and where, from CLAUDE_TEAM/ALTS_BUILD_PLAN.md, parts 2 and 3,
-- and the English of ALTS_TEXT.md, written before the code.
--   L1 the skill line, state by state    L2 a material: who, the zone, or why not    L3 nobody to name: nothing drawn
--   L4 Send Gathering List               L4b its buttons pressed twice (ALTS_WAVE1.md, ruling 10), on the real Doc.lua
--   L5 every page of the plan's part 2 has each line once
--   L6 no alts: every page as it is without the new files. Both are today's code, not 5.8.1's: look_off_base.lua can't stand in for
--      5.8.1 here, it holds sums (no texts) of source 3b01bc94 with the words of before 2026-12-23, and no Card Look page.
--      test_look_off holds the Compact and New Layout pages, without the new files, against it.
--   L7 the Card Look's Materials page, both styles, with a material a list was sent for (ALTS_WAVE1.md)
--   L8 a row with frames of its own (Doc.lua, D:Row's `pool`): no press while it isn't drawn or its page is hidden
--   L9 alts that only need a login: one line a profession, with their number (ALTS_FIXES_20261226.md, 1)
--   L10 "level isn't known yet. Log in": only for a zone that was found and an alt without a saved level (DDS-01's ruling)
-- Real: AltLines.lua, RoutePage.lua, the Card Look pages, Doc.lua (L5, L6 in the Card Look). The test's own: what AltSources and
-- WorkLists answer (test_alt_sources and test_worklists have those), the plan, the characters. The Card Look's world is
-- test_look_bold.lua's (a test file can't load another); a change there belongs here too.
-- Not here: how any of it looks or fits, "As of" (no file says from what age), and what only the game can show.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LINE, HERB, ALCHEMY = 197, 182, 171
local MOO = "Player-1-0000000B"
local GOOD, BAD = 2321, 4306        -- the plan's materials: the one the alt can get, the one it can't
local FILE = "UI/AltLines.lua"
do
	local chunks = {}
	function PG.Load(ns, file)
		if not chunks[file] then
			local f, why = loadfile(ADDON_ROOT .. "/" .. file)
			if not f then error("not there yet: " .. file .. " (" .. tostring(why) .. ")", 0) end
			chunks[file] = f
		end
		chunks[file]("DaylightRecipes", ns)
	end
end
local function Nothing() end

-- ---- what the new files are told ---------------------------------------------------------------------------------------
-- A: assist (AltSources.Assist's list), of (item -> AltSources.For's list), zone (item -> G.ZoneFor's answer), level,
-- promised (item -> units on an open list to the alt), refuse (why WorkLists.Send doesn't take it).
local A
local SENT, CHATTED = {}, {}
local function Entry(o)
	local e = { guid = MOO, name = "Moo", line = HERB, kind = "gather", skill = 100, max = 150, need = 50, can = true, at = GAME.clock }
	for k, v in pairs(o or {}) do if v == "none" then e[k] = nil else e[k] = v end end
	return e
end
local function Step(o)
	local a = { guid = MOO, name = "Moo", line = HERB, skill = 100, max = 150, at = GAME.clock, state = "part", through = 1, count = 2, stop = 2, need = 125,
		why = "rank", item = BAD, also = {} }
	-- (state "none" is one of the plan's own: not yet.)
	for k, v in pairs(o or {}) do if v == "none" and k ~= "state" then a[k] = nil else a[k] = v end end
	return a
end
local FINE = { zone = 1443, lo = 30, hi = 39, level = 34, short = 0, state = "fine" }
local function ZoneName(id) return id == 1443 and "Desolace" or "Map " .. id end
C_Map = { GetMapInfo = function(id) return { name = ZoneName(id), mapType = 3 } end }
-- (Every world has it, with the new files and without.)
local function Ground(ns) ns.Gathering = setmetatable({ ZoneName = ZoneName }, { __index = function() return Nothing end }) end
local function Answers(ns)
	ns.AltSources = {
		For = function(item) return A.of[item] or {} end,
		Assist = function() return A.assist end,
		Zone = function(_, item) return A.zone[item] end,
		Check = function(_, items)
			local ok, refused = {}, {}
			for _, i in ipairs(items) do
				local e = (A.of[i.item] or {})[1]
				if e and e.can == true then ok[#ok + 1] = i
				else refused[#refused + 1] = { item = i.item, want = i.want, why = e and e.why or "rank", need = e and e.need, line = HERB } end
			end
			return ok, refused
		end,
	}
	ns.WorkLists = { Send = function(to, kind, items, route)
		if A.refuse then return nil, A.refuse, {} end
		SENT[#SENT + 1] = { to = to, kind = kind, items = items, route = route }
		return 1, {}
	end, For = function() return {} end, Status = function() return "open" end,
	From = function()
		local items = {}
		for item, n in pairs(A.promised or {}) do items[#items + 1] = { item = item, want = n, asked = n, done = 0, sent = 0, got = 0 } end
		return items[1] and { { id = 1, v = 1, kind = "gather", from = "Player-1-0000000A", to = MOO, fromName = "Main", toName = "Moo", made = GAME.clock,
			items = items } } or {}
	end, Promised = function(item) return A.promised and A.promised[item] or 0 end }
	local Alts = { [MOO] = { name = "Moo", level = A.level, gather = {}, prof = {}, known = {} } }
	ns.Store = ns.Store or {}
	ns.Store.version = ns.Store.version or 1
	-- (Store.lua's own list: Herbalism, Mining, Skinning, Fishing.)
	ns.Store.GATHER_LINES = { [182] = true, [186] = true, [393] = true, [356] = true }
	ns.Store.Alts = function() return next(A.of) and Alts or {} end
	ns.Store.Char = ns.Store.Char or function() return { name = "Main", prof = {}, known = {} } end
end
-- The usual one: an alt that can get GOOD in Desolace and not BAD.
local function Usual()
	SENT, CHATTED = {}, {}
	A = { level = 34, assist = { Step() }, zone = { [GOOD] = FINE },
		of = { [GOOD] = { Entry() }, [BAD] = { Entry({ can = false, why = "rank", need = 125 }) } } }
	return A
end
local function Nobody()
	SENT, CHATTED = {}, {}
	A = { assist = {}, zone = {}, of = {} }
end

-- AltLines.lua alone on mocks_page.lua's doc. real: with the real Doc.lua (its frames are L4b's).
local function Lines(real)
	local ns = { ok = true, state = { line = LINE, skill = 150, max = 300 } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	ns.Get, ns.Changed = Nothing, Nothing
	ns.Print = function(text) CHATTED[#CHATTED + 1] = PG.Plain(text) end
	-- What the plan's steps still take, a row an item (RoutePage.RouteMaterials' shape; its own is in L5 to L7).
	ns.RoutePage = { RouteMaterials = function(plan)
		local rows, at = {}, {}
		for _, st in ipairs(plan.steps) do
			for item, need in pairs(st.all and st.all.need or {}) do
				local r = at[item]
				if not r then
					r = { itemID = item, need = 0, held = 0, gather = 0, make = 0, dust = 0, vendorUnits = 0, ahUnits = 0, buy = 0, missing = 0 }
					at[item], rows[#rows + 1] = r, r
				end
				local have = st.all.have and st.all.have[item] or 0
				r.need, r.held, r.missing = r.need + need, r.held + have, r.missing + need - have
			end
		end
		table.sort(rows, function(a, b) return a.itemID < b.itemID end)
		return rows, 0, { ah = false, missing = true, tools = 0 }
	end }
	ns.Tips = { LineName = function(line) return line == HERB and "Herbalism" or line == ALCHEMY and "Alchemy" or "Tailoring" end }
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.Calc = { Money = tostring, ItemInfo = function(id) return "Item " .. id end }
	if real then
		ns.API, ns.Host = NS.API, NS.Host
		PG.Load(ns, "Doc.lua")
	end
	Ground(ns)
	Answers(ns)
	PG.Load(ns, FILE)
	return ns.AltLines, ns
end
-- Step 1 takes GOOD, step 2 takes BAD.
local function Plan()
	local plan = PG.Plan()
	local a = plan.steps[1]
	a.perCraft.mats = { { GOOD, 1 } }
	a.all.need, a.all.have = { [GOOD] = 12 }, { [GOOD] = 2 }
	return plan
end
local function Says(d, text, what) T.ok(d:Has(text), what .. ": " .. text .. "\n   on the page: " .. table.concat(d:Texts(), " | ")) end
local function Never(d, what, ...)
	for _, text in ipairs({ ... }) do T.ok(not d:Has(text), what .. ": never \"" .. text .. "\"") end
end

-- ---- L1 ----------------------------------------------------------------------------------------------------------------
-- (Every step: ALTS_WAVE1.md, ruling 13. It is about the steps that need this profession, not all of the route's.)
-- FAULT: any state drawn with another's words; "unread" or "unknown" falling through to a yes or a no.
local STATES = {
	{ "every step", function() A.assist = { Step({ state = "all", through = 2, stop = "none", need = "none", why = "none", item = "none", skill = 150 }) } end,
		{ "Moo", "an assist with every step that needs Herbalism" }, { "every step,", "can't assist", "through step" } },
	{ "partly", Nothing, { "Moo can assist through step 1 of 2, based on 100/150 Herbalism.", "Step 2 needs 125 (Item 4306)." },
		{ "every step", "can't assist", "Also possible" } },
	{ "partly, more after it", function() A.assist = { Step({ count = 6, also = { 5, 6 } }) } end,
		{ "Moo can assist through step 1 of 6, based on 100/150 Herbalism.", "Also possible: steps 5" }, { "every step" } },
	{ "not yet, but something to gather", function()
		A.assist = { Step({ state = "none", through = 0, stop = 1, need = 50, item = GOOD, skill = 40, max = 75 }) }
		A.of = { [GOOD] = { Entry({ can = false, why = "rank", skill = 40, max = 75 }) }, [BAD] = { Entry({ need = 1, skill = 40, max = 75 }) } }
	end, { "Moo can't assist yet: 40/75 Herbalism, step 1 needs 50 (Item 2321).", "Moo can still gather: Item 4306." }, { "Moo can assist" } },
	{ "a recipe it doesn't know", function()
		A.assist = { Step({ line = ALCHEMY, need = "none", why = "recipe", spell = 2 }) }
		A.of = { [GOOD] = { Entry({ line = ALCHEMY, kind = "make", spell = 1 }) }, [BAD] = { Entry({ line = ALCHEMY, kind = "make", spell = 2, can = false, why = "recipe" }) } }
	end, { "Moo can assist through step 1 of 2, based on 100/150 Alchemy.", "Step 2 needs a recipe Moo doesn't know." }, { "every step" } },
	{ "gathering never read", function()
		A.assist = { Step({ state = "unread", skill = "none", max = "none", through = 0, stop = 1, need = 50, why = "unread", item = GOOD }) }
		A.of = { [GOOD] = { Entry({ can = "none", why = "unread", skill = "none", max = "none" }) } }
	end, { "Log in on Moo once to check Herbalism." }, { "can assist", "can't assist", "can still gather" } },
	{ "a profession never opened", function()
		A.assist = { Step({ line = ALCHEMY, state = "unread", through = 0, stop = 1, need = "none", why = "unread", item = GOOD }) }
		A.of = { [GOOD] = { Entry({ line = ALCHEMY, kind = "make", can = "none", why = "unread" }) } }
	end, { "Open Alchemy on Moo once to check." }, { "can assist", "can't assist" } },
	{ "a skill nobody knows", function()
		A.assist = { Step({ state = "unknown", through = 0, stop = 1, need = "none", why = "unknown", item = GOOD }) }
		A.of = { [GOOD] = { Entry({ can = "none", why = "unknown", need = "none" }) } }
	end, { "Moo", "Can't tell" }, { "can assist", "can't assist", "Can't Do", "Skill Needed Unknown" } },
	{ "partly, then a skill nobody knows", function() A.assist = { Step({ need = "none", why = "unknown" }) } end,
		{ "Moo can assist through step 1 of 2, based on 100/150 Herbalism.", "Can't tell" }, { "Can't Do", "Step 2 needs", "every step" } },
}
for _, s in ipairs(STATES) do
	T.case("L1 the skill line, " .. s[1], function()
		Usual()
		s[2]()
		local AL = Lines()
		local d = PG.NewDoc()
		T.eq(AL.Assist(d, Plan(), LINE), true, "it drew")
		for _, text in ipairs(s[3]) do Says(d, text, s[1]) end
		Never(d, s[1], unpack(s[4]))
	end)
end

-- ---- L2 ----------------------------------------------------------------------------------------------------------------
-- FAULT: "Levels" for one level; the level's unknown and the range's unknown said alike; short said without the number.
local ZONES = {
	{ "fine", Nothing, { "Desolace (30-39)", "Level 34, Fine" }, { "Short" } },
	{ "eight short", function() A.level, A.zone[GOOD] = 22, { zone = 1443, lo = 30, hi = 39, level = 22, short = 8, state = "short" } end,
		{ "Desolace (30-39)", "Level 22, 8 Levels Short" }, { "Fine", "can't enter" } },
	{ "one short", function() A.level, A.zone[GOOD] = 27, { zone = 1443, lo = 28, hi = 39, level = 27, short = 1, state = "short" } end,
		{ "Desolace (28-39)", "Level 27, 1 Level Short" }, { "Levels Short", "Fine" } },
	{ "no level saved", function() A.level, A.zone[GOOD] = nil, { zone = 1443, lo = 30, hi = 39, state = "unknown" } end,
		{ "Moo's level isn't known yet. Log in on Moo once." }, { "Fine", "Short" } },
	{ "a zone without a range", function() A.level, A.zone[GOOD] = 60, { zone = 1443, level = 60, state = "unknown" } end,
		{ "Zone Level Unknown" }, { "Fine", "Short", "isn't known yet" } },
}
for _, s in ipairs(ZONES) do
	T.case("L2 a material's zone, " .. s[1], function()
		Usual()
		s[2]()
		local AL = Lines()
		local d = PG.NewDoc()
		T.eq(AL.Item(d, GOOD), true, "it drew")
		Says(d, "Moo", s[1])
		for _, text in ipairs(s[3]) do Says(d, text, s[1]) end
		Never(d, s[1], unpack(s[4]))
	end)
end

-- FAULT: can == nil read as false ("Needs Herbalism"), or as true (a zone line).
T.case("L2 a material the alt can't get, or nobody knows: why, and never the wrong one", function()
	Usual()
	local AL = Lines()
	local d = PG.NewDoc()
	T.eq(AL.Item(d, BAD), true, "too low: it drew")
	Says(d, "Needs Herbalism 125", "too low")
	Says(d, "Moo Has 100", "too low")
	Never(d, "too low", "Can Assist", "Fine")
	A.of[BAD] = { Entry({ can = "none", why = "unread", skill = "none", max = "none" }) }
	d = PG.NewDoc()
	AL.Item(d, BAD)
	T.ok(d:Has("Not Checked Yet") or d:Has("Log in on Moo once"), "never read: that it isn't checked yet")
	Never(d, "never read", "Needs Herbalism", "Can Assist", "Moo Has")
	A.of[BAD] = { Entry({ can = "none", why = "unknown", need = "none" }) }
	d = PG.NewDoc()
	AL.Item(d, BAD)
	Says(d, "Moo", "unknown")
	Says(d, "Can't tell", "unknown")
	Never(d, "unknown", "Needs Herbalism", "Can Assist", "Can't Do", "Skill Needed Unknown")
	A.of[BAD] = { Entry({ line = ALCHEMY, kind = "make", spell = 2, can = false, why = "recipe" }) }
	d = PG.NewDoc()
	AL.Item(d, BAD)
	Says(d, "Doesn't know the recipe", "a recipe")
	Never(d, "a recipe", "Needs Alchemy", "Can Assist", "Can't Do", "Can't tell")
end)

-- FAULT: the heading drawn before anyone is asked for.
T.case("L3 nobody to name: nothing drawn, and it says so", function()
	Nobody()
	local AL = Lines()
	local d = PG.NewDoc()
	T.ok(not AL.Assist(d, Plan(), LINE), "the skill line")
	T.ok(not AL.Item(d, GOOD), "a material")
	T.ok(not AL.Items(d, {}), "no materials")
	T.eq(#d.items, 0, "not a heading, not a gap's rule")
end)

-- ---- L4 ----------------------------------------------------------------------------------------------------------------
-- Presses Send Gathering List and, where the page then asks once more, Send to Moo. Everything said until the list goes.
local function Send(AL)
	local plan, state, said = Plan(), {}, {}
	for _ = 1, 3 do
		if #SENT > 0 then break end
		local d = PG.NewDoc()
		d.state = state
		AL.Assist(d, plan, LINE)
		for _, text in ipairs(d:Texts()) do said[#said + 1] = text end
		local b = d:Button("Send to Moo") or d:Button("Send Gathering List")
		T.ok(b ~= nil, "a button to press")
		if b.off then break end
		b.onClick()
	end
	return table.concat(said, "\n")
end
-- FAULT: the whole need sent (12) with 2 in the bags; the refused material sent too; the warning turned into a block.
T.case("L4 a list is sent: what the alt can get and isn't held yet; a zone too high warns first and stops nothing", function()
	Usual()
	A.level, A.zone[GOOD] = 22, { zone = 1443, lo = 30, hi = 39, level = 22, short = 8, state = "short" }
	local said = Send((Lines()))
	T.eq(#SENT, 1, "sent once")
	local s = SENT[1]
	T.eq(s.to .. " " .. s.kind, MOO .. " gather", "to the alt, to gather")
	T.eq(#s.items, 1, "one material")
	T.eq(s.items[1].item .. " x" .. s.items[1].want, GOOD .. " x10", "10 of the 12: 2 are held")
	T.ok(said:find("1 item is in a zone above Moo's level. The list can still be sent.", 1, true) ~= nil, "the warning came before it")
	T.ok(not said:find("can't enter", 1, true), "never that the alt can't go there")
end)

-- FAULT: the button drawn whatever the alt can get.
T.case("L4 nothing the alt can get: nothing goes", function()
	Usual()
	A.assist = { Step({ state = "none", through = 0, stop = 1, need = 50 }) }
	A.of[GOOD] = { Entry({ can = false, why = "rank" }) }
	local AL = Lines()
	local d = PG.NewDoc()
	AL.Assist(d, Plan(), LINE)
	for _, text in ipairs({ "Send Gathering List", "Send to Moo" }) do
		local b = d:Button(text)
		if b and not b.off then b.onClick() end
	end
	T.eq(#SENT, 0, "no list")
end)

-- FAULT: only the rest sent (6): WorkLists.Send sets the amount an open list has, it doesn't add to it.
T.case("L4 4 of the 10 are on a list already: the list is set to all 10, not to 6 and not to 14", function()
	Usual()
	A.promised = { [GOOD] = 4 }
	Send((Lines()))
	T.eq(#SENT, 1, "sent once")
	T.eq(SENT[1].items[1].item .. " x" .. SENT[1].items[1].want, GOOD .. " x10", "10 in all")
	Usual()
	A.promised = { [GOOD] = 10 }
	local AL = Lines()
	local d = PG.NewDoc()
	AL.Assist(d, Plan(), LINE)
	T.eq(d:Button("Send Gathering List"), nil, "all of it on a list: nothing left to send")
end)

-- FAULT: "Nothing to send." for a file this version may not write.
T.case("L4 a list that isn't taken: why, in chat, and never that it was sent", function()
	for why, text in pairs({ newer = "This character's lists were saved by a newer version of Recipes. Update Recipes to change them.",
		gone = "That character isn't on this realm and faction." }) do
		Usual()
		A.refuse = why
		Send((Lines()))
		local said = table.concat(CHATTED, "\n")
		T.ok(said:find(text, 1, true) ~= nil, why .. ": " .. text .. "\n   in chat: " .. said)
		T.ok(not said:find("Gathering List sent", 1, true), why .. ": not that it went")
	end
end)

-- ---- L10 ---------------------------------------------------------------------------------------------------------------
-- A login saves the alt's level, so it is asked for while none is saved and a zone was found to hold it against. With no zone found
-- (AltSources.Zone's nil) it isn't, whatever is saved: a login wouldn't find one. (DDS-01's ruling, 2026-12-26.)
local LOGIN = "Moo's level isn't known yet. Log in on Moo once."
local ALIKE = { zone = 1443, lo = 30, hi = 39, state = "unknown" }     -- (a zone, for an alt without a saved level)
local LEVELS = {      -- what, the saved level, the zones found, "Zone Level Unknown" said, the login asked for
	{ "a level saved, no zone found", 34, {}, true, false },
	{ "no level saved, no zone found", nil, {}, true, false },
	{ "no level saved, a zone found", nil, { [GOOD] = ALIKE, [BAD] = ALIKE }, false, true },
	{ "a level saved, a zone that suits", 34, { [GOOD] = FINE, [BAD] = FINE }, false, false },
	{ "a level saved, a zone for one of the two", 34, { [BAD] = FINE }, true, false },
}
local function Times(d, text)
	local n = 0
	for _, said in ipairs(d:Texts()) do
		local from = 1
		while true do
			local at, to = said:find(text, from, true)
			if not at then break end
			n, from = n + 1, to + 1
		end
	end
	return n
end
-- (GOOD and BAD can both be had, so the form lists two materials.)
local function AtLevel(s)
	Usual()
	A.level, A.zone, A.of[BAD] = s[2], s[3], { Entry() }
end
for _, s in ipairs(LEVELS) do
	-- FAULT: the hint shown for a zone that is nil (AltLines.ZoneText's third answer true there), or never.
	T.case("L10 under a material, " .. s[1], function()
		AtLevel(s)
		local d = PG.NewDoc()
		T.eq((Lines()).Item(d, GOOD), true, "it drew")
		Says(d, "Moo Can Assist", s[1])
		T.eq(d:Has("Zone Level Unknown"), s[4], "\"Zone Level Unknown\" is said")
		T.eq(Times(d, LOGIN), s[5] and 1 or 0, "times the login is asked for")
		if not s[5] then Never(d, s[1], "isn't known yet", "Log in on") end
	end)
	-- FAULT: the same in the form; the hint once for each material; a list that can't be sent for want of a level.
	T.case("L10 in the send form, " .. s[1], function()
		AtLevel(s)
		local AL, state = Lines(), {}
		local function Draw()
			local d = PG.NewDoc()
			d.state = state
			AL.Assist(d, Plan(), LINE)
			return d
		end
		Draw():Click("Send Gathering List")
		local d = Draw()
		Says(d, "Items to Send", "the form is open")
		T.eq(d:Has("Zone Level Unknown"), s[4], "\"Zone Level Unknown\" is said")
		T.eq(Times(d, LOGIN), s[5] and 1 or 0, "times the login is asked for")
		if not s[5] then Never(d, s[1], "isn't known yet", "Log in on") end
		d:Click("Send to Moo")
		T.eq(#SENT, 1, "the list goes all the same")
		T.eq(#SENT[1].items, 2, "with both materials")
	end)
end

-- The form on the real Doc.lua, where a button's frame is used again: a second press of the same frame, after the page is drawn anew,
-- does nothing to another item and sends nothing more.
local function RealForm()
	local AL, ns = Lines(true)
	local p, plan = { d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { width = 420 }) }, Plan()
	function p.Draw()
		p.d:Begin()
		AL.Assist(p.d, plan, LINE)
		p.d:Finish()
	end
	-- The first shown button with that text, by its place on the page.
	function p.Button(text)
		local found
		for _, pool in pairs(p.d.pools) do
			for _, b in ipairs(pool.list) do
				if rawget(b, "SetOff") and b:IsShown() and PG.Plain(b.text:GetText()) == text
					and (not found or b.points[1][5] > found.points[1][5]) then found = b end
			end
		end
		return found
	end
	-- Presses it, draws the page again, and gives its frame.
	function p.Press(text)
		p.Draw()
		local b = p.Button(text)
		T.ok(b ~= nil and b:IsEnabled(), "(a button to press: " .. text .. ")")
		b:Click()
		p.Draw()
		return b
	end
	function p.Again(b)
		b:Click()
		p.Draw()
	end
	return p
end
-- The game's globals Doc.lua calls without asking whether they are there, for fn() alone (below, the Card Look's world has its own).
local function WithDocGlobals(fn)
	local add, was = { wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
		GameTooltip = setmetatable({}, { __index = function() return Nothing end }),
		IsShiftKeyDown = function() return false end, IsModifiedClick = function() return false end }, {}
	for k, v in pairs(add) do
		was[k] = rawget(_G, k)
		if was[k] == nil then _G[k] = v end
	end
	local ok, err = pcall(fn)
	for k in pairs(add) do _G[k] = was[k] end
	if not ok then error(err, 0) end
end
-- FAULT: Cancel or Send to Moo on the frame of Send Gathering List; a frame shared by two items' - and +.
T.case("L4b each button of the form pressed twice: the second press sends nothing and changes no other item", function() WithDocGlobals(function()
	Usual()
	A.of[BAD] = { Entry() }
	local p = RealForm()
	p.Again(p.Press("Send Gathering List"))
	T.eq(#SENT, 0, "opened twice: nothing sent")
	T.ok(p.Button("Send to Moo") ~= nil, "and the form is open")
	p.Again(p.Press("Cancel"))
	T.eq(#SENT, 0, "canceled twice: nothing sent")
	T.ok(p.Button("Send to Moo") == nil and p.Button("Send Gathering List") ~= nil, "and the form is closed")
	p.Press("Send Gathering List")
	-- (The first item's -, then that item leaves the form: the other one moves up to its place.)
	local less = p.Press("-")
	A.of[GOOD] = { Entry({ can = false, why = "rank", need = 125 }) }
	p.Draw()
	p.Again(less)
	local send = p.Press("Send to Moo")
	T.eq(#SENT, 1, "sent once")
	T.eq(#SENT[1].items .. ": " .. SENT[1].items[1].item .. " x" .. SENT[1].items[1].want, "1: " .. BAD .. " x60", "the other item's 60, untouched")
	p.Again(send)
	T.eq(#SENT, 1, "Send to Moo again: no second list")
end) end)

-- ---- L5, L6: the pages ---------------------------------------------------------------------------------------------------
-- What was drawn, call by call: kinds, texts, inks, gaps, what is off, and what can be pressed.
local function Calls(d)
	local out = {}
	for n, e in ipairs(d.items) do
		local parts = {}
		for k, v in pairs(e) do parts[#parts + 1] = k .. "=" .. ((type(v) == "function" or type(v) == "table") and type(v) or tostring(v)) end
		table.sort(parts)
		out[n] = table.concat(parts, "; ")
	end
	return table.concat(out, "\n")
end
-- Compact and New Layout: RoutePage.Draw on mocks_page.lua's doc (test_look_routeview's page). Its texts, and its calls.
local function Page(preview, with)
	local ns = { ok = true, state = { mode = "win", line = LINE, skill = 150, max = 300, linked = false } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	local SET = { newLayout = preview, window = "recipes" }
	ns.Get = function(key) return SET[key] end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.Changed, ns.Print = Nothing, Nothing
	ns.Tips = { LineName = function(line) return line == HERB and "Herbalism" or "Tailoring" end }
	ns.Calc = { Money = function(c) return ns.Text.Money(c) end, Vendor = Nothing, PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end, ChanceFor = NS.Calc.ChanceFor }
	ns.Where = { Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = function() return true end, KnownSet = function() return {} end, Faction = function(id) return "Faction " .. id end,
		StandingName = function(s) return "Standing " .. tostring(s) end }
	ns.Store = { Count = function() return { bags = 0 } end }
	ns.Prices = { CanCheck = function() return false end, Checking = Nothing, Check = function() return true end }
	ns.CostItems, ns.FocusNames = {}, {}
	Ground(ns)
	PG.Load(ns, "RouteGuide.lua")
	PG.Route(ns, { [LINE] = PG.Plan() })
	PG.Load(ns, "WindowPreview.lua")
	PG.Load(ns, "RoutePage.lua")
	if with then
		Answers(ns)
		PG.Load(ns, FILE)
	end
	local d = PG.NewDoc()
	function d:Gap(n) self.items[#self.items + 1] = { kind = "gap", n = n } end
	ns.RoutePage.Draw(d, { redraw = Nothing }, LINE)
	return d:Texts(), Calls(d)
end

-- The Card Look (test_look_bold's world, with one plan and nothing queued).
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
IsShiftKeyDown, IsModifiedClick, IsMouseButtonDown = function() return false end, function() return false end, function() return false end
InputUtil = { GetCursorPosition = function() return 0, 0 end }
GameTooltip = setmetatable({}, { __index = function() return function() end end })
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		if k == "GetUnboundedStringWidth" then return function(self) return 6 * #PG.Plain(rawget(self, "textValue")) end end
		return base(t, k)
	end
end
local function Card(tab, bold, with)
	ALL, EVENTS = {}, {}
	local ns = {}
	GAME.settings = { useAH = true, newLayout = true, cardLook = true, cardStyle = bold and "bold" or "standard", window = "recipes", routeGather = false,
		cardMaterials = "lanes", cardChance = "graph" }
	GAME.bags, GAME.vendorPrice, GAME.reagents, GAME.on = {}, {}, nil, {}
	Bootstrap(ns)
	ns.API.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	ns.API.Menu = Nothing
	ns.Pad.Into, ns.Pad.Skip = Nothing, Nothing
	ns.SecureOver = { Arm = Nothing, Hide = Nothing, HideIn = Nothing, Place = Nothing }
	LoadGloweyLib(ns)
	for _, file in ipairs({ "Locales/Locales.lua", "Calc.lua", "Prices.lua", "Shop.lua" }) do PG.Load(ns, file) end
	AfterLoad(ns)
	local plan = PG.Plan()
	local chance = { [3839] = { yellow = 155, grey = 185, ups = 1 }, [8762] = { yellow = 170, grey = 200, ups = 1 } }
	ns.state = { mode = "win", line = LINE, skill = 150, max = 300, linked = false }
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	ns.Tips = { LineName = function(line) return line == HERB and "Herbalism" or "Tailoring" end }
	ns.Recipes, ns.Win, ns.CostItems, ns.FocusNames, ns.Ask = {}, {}, {}, {}, Nothing
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing }
	local Calc = ns.Calc
	Calc.Materials, Calc.Output, Calc.VendorStock = function() return {} end, Nothing, Nothing
	Calc.PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end
	Calc.PlanCost = function() return nil, false, "none" end
	Calc.Thresholds = function(spell)
		local r = chance[spell]
		return r and { r.yellow - 10, r.yellow, (r.yellow + r.grey) / 2, r.grey } or nil
	end
	ns.Where = { Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = Nothing, KnownSet = function() return {} end, Required = Nothing, Faction = function(id) return "Faction " .. id end,
		StandingName = function(s) return "Standing " .. tostring(s) end }
	local char = { prof = {}, known = {}, removed = {}, queue = {} }
	ns.Store.Char = function() return char end
	ns.Store.Count = function() return { bags = 0, bank = 0, mail = 0, mine = 0, alts = {}, altTotal = 0 } end
	ns.Store.BankOpen, ns.Store.Fetch = function() return false end, Nothing
	ns.Prices.Mogul, ns.Prices.Checking, ns.Prices.LastScan = function() return false end, Nothing, Nothing
	ns.Prices.CanCheck, ns.Prices.Check = function() return false end, Nothing
	ns.Prices.ScanState, ns.Prices.Scan = function() return "off" end, Nothing
	ns.Craft = { Count = function() return 0 end, Making = Nothing, Will = function() return 0 end, Make = Nothing }
	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "RouteGuide.lua")
	PG.Route(ns, { [LINE] = plan }).Kept = function(line)
		return line == LINE and { plan = plan, ctx = { guide = { recipes = chance } } } or nil
	end
	for _, file in ipairs({ "Queue.lua", "WindowPreview.lua", "Pages.lua", "RoutePage.lua", "Modules/Cards.lua", "Modules/LookViews.lua",
		"Modules/LookRoute.lua", "Modules/LookRoad.lua", "Modules/LookMaterials.lua" }) do PG.Load(ns, file) end
	Calc.Forget()
	Ground(ns)
	if with then
		Answers(ns)
		PG.Load(ns, FILE)
	end
	local frame = CreateFrame("Frame", nil, UIParent)
	local left, right = ns.Doc.New(frame, { redraw = Nothing }), ns.Doc.New(frame, { redraw = Nothing })
	ns.Look = { WIDE = 760, LEFT = 400, RIGHT = 360, Memory = function() return { from = "route" } end }
	ns.WinList = { DetailPage = Nothing }
	for _, d in ipairs({ left, right }) do d.state.fold = setmetatable({}, { __index = function() return true end }) end
	ns.Win.tab = tab
	local ctx = { redraw = Nothing, pick = Nothing, pickMissing = Nothing, make = true }
	local page = tab == "materials" and ns.LookMaterials or bold and ns.LookRoad or ns.LookRoute
	local cols = page.Columns(tab, bold)
	local wide = cols > ns.Look.WIDE - 100
	left.fixed, right.fixed = cols, wide and 360 or 760 - cols - 1
	left.scroll:SetShown(true)
	right.scroll:SetShown(not wide)
	for _ = 1, 2 do
		left:Begin()
		if not wide then right:Begin() end
		page.Draw(ns.Cards.Fit(left), not wide and ns.Cards.Fit(right) or nil, ctx, bold)
		if not left:Redo() then break end
	end
	left:Finish()
	if not wide then right:Finish() end
	local out = {}
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() then
			local top = o
			while top and top ~= frame do top = rawget(top, "parent") end
			local text = (PG.Plain(rawget(o, "textValue")):gsub("\n", " "))
			if top and text ~= "" then out[#out + 1] = text end
		end
	end
	return out
end

-- name, the texts it draws, whether the skill line belongs on it
local PAGES = {
	{ "Route, Compact", function(with) return Page(false, with) end, true },
	{ "Route, New Layout", function(with) return Page(true, with) end, true },
	{ "Route, Card Look Standard", function(with) return Card("route", false, with) end, true },
	{ "Route, Card Look Bold", function(with) return Card("route", true, with) end, true },
	{ "Materials, Card Look Standard", function(with) return Card("materials", false, with) end, false },
	{ "Materials, Card Look Bold", function(with) return Card("materials", true, with) end, false },
}
local function TextsWith(texts, text)
	local n = 0
	for _, t in ipairs(texts) do if t:find(text, 1, true) then n = n + 1 end end
	return n
end
for _, p in ipairs(PAGES) do
	-- FAULT: the hook left out of one page; or called for the step and again for its materials.
	T.case("L5 " .. p[1] .. ": each line once" .. (p[3] and "" or ", and no skill line"), function()
		Usual()
		A.of[BAD] = nil
		local texts = p[2](true)
		T.ok(#texts > 5, "(the page is drawn)")
		T.eq(TextsWith(texts, "Moo can assist through step 1 of 2, based on 100/150 Herbalism."), p[3] and 1 or 0, "the skill line")
		T.eq(TextsWith(texts, "Desolace (30-39)"), 1, "the material's zone")
	end)
	-- FAULT: a heading, a rule or a row drawn whether or not there is an alt.
	T.case("L6 " .. p[1] .. ": no alts, the page as it is without the new files", function()
		Nobody()
		local want, wantCalls = p[2](false)
		local got, gotCalls = p[2](true)
		T.ok(#want > 5, "(the page is drawn)")
		T.eq(table.concat(got, "\n"), table.concat(want, "\n"), "the same words in the same order")
		-- (Compact and New Layout: inks, gaps and presses too. The Card Look's: its words alone.)
		T.eq(gotCalls, wantCalls, "and the same calls")
	end)
end

-- FAULT: the waited-for units left out of the card or of the totals; or the material offered to the alt again.
for _, bold in ipairs({ false, true }) do
	T.case("L7 Materials, Card Look " .. (bold and "Bold" or "Standard") .. ": the 12 a list was sent for", function()
		Usual()
		A.of[BAD] = nil
		A.promised = { [GOOD] = 12 }
		local texts = Card("materials", bold, true)
		local all = table.concat(texts, " | ")
		T.ok(#texts > 5, "(the page is drawn)")
		T.eq(TextsWith(texts, "Waiting on Moo 12"), 1, "on its card, with the number: " .. all)
		local row
		for i, t in ipairs(texts) do if t == "Waiting on Moo" then row = i end end
		T.ok(row ~= nil, "and a row of its own in the totals: " .. all)
		T.eq(TextsWith(texts, "Desolace (30-39)"), 0, "not offered to Moo again")
		-- (With 5 promised the other 7 are still offered.)
		A.promised = { [GOOD] = 5 }
		texts = Card("materials", bold, true)
		T.eq(TextsWith(texts, "Waiting on Moo 5"), 1, "5 of the 12: said")
		T.eq(TextsWith(texts, "Desolace (30-39)"), 1, "and the rest offered")
	end)
end

-- (A controller presses the frame it has selected, shown or not. The mock's Click does too.)
-- FAULT: IsShown for IsVisible (the row on a hidden page answers); or every row held to it, `pool` or not.
T.case("L8 a press on a row of its own pool counts only while it is drawn and its page is on show; any other row's as before", function()
	Usual()
	local _, ns = Lines(true)
	local page = CreateFrame("Frame", nil, UIParent)
	local d, own, plain = ns.Doc.New(page, { width = 420 }), 0, 0
	local function Draw(rows)
		local a, b
		d:Begin()
		if rows then
			a = d:Row({ left = "Own", pool = "test-own", onClick = function() own = own + 1 end })
			b = d:Row({ left = "Plain", onClick = function() plain = plain + 1 end })
		end
		d:Finish()
		return a, b
	end
	local function Press(what, row, other, wantOwn, wantPlain)
		own, plain = 0, 0
		row:Click()
		other:Click()
		T.eq(own, wantOwn, what .. ": the row of its own pool")
		T.eq(plain, wantPlain, what .. ": the other row")
	end
	local a, b = Draw(true)
	T.ok(a ~= b and a:IsVisible() and b:IsVisible(), "(two rows, both on show)")
	Press("drawn", a, b, 1, 1)
	Draw(false)
	T.ok(not a:IsShown() and not b:IsShown(), "(neither drawn)")
	Press("not drawn", a, b, 0, 1)
	local a2, b2 = Draw(true)
	T.ok(a2 == a and b2 == b, "(the same frames again)")
	Press("drawn again", a, b, 1, 1)
	page:Hide()
	T.ok(a:IsShown() and not a:IsVisible(), "(drawn, on a hidden page)")
	Press("its page hidden", a, b, 0, 1)
	page:Show()
	Press("its page shown again", a, b, 1, 1)
end)

-- ---- L9 ----------------------------------------------------------------------------------------------------------------
local MINING, FISHING = 186, 356
local function Login(n, line, name)
	return Step({ guid = "Player-1-" .. (line or HERB) .. "-" .. n, name = name or "Newbie" .. n, line = line or HERB, state = "unread", skill = "none", max = "none",
		at = "none", through = 0, stop = 1, need = 50, why = "unread", item = GOOD })
end
local function Known(n) return Step({ guid = "Player-1-known-" .. n, name = "Known" .. n }) end
-- `known` alts with a skill, then `unread` ones that need a login for Herbalism.
local function Mixed(known, unread)
	local list = {}
	for i = 1, known do list[#list + 1] = Known(i) end
	for i = 1, unread do list[#list + 1] = Login(i) end
	return list
end
local function Deep(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Deep(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
-- The page for that list: the first line of each alt or login, and "+N More", in order. again: a page drawn before, for its memory.
local function Drawn(list, again)
	Usual()
	A.assist = list
	local AL, ns = Lines()
	local names = { [HERB] = "Herbalism", [MINING] = "Mining", [FISHING] = "Fishing" }
	ns.Tips = { LineName = function(line) return names[line] or "Profession " .. line end }
	local d = PG.NewDoc()
	if again then d.state = again.state end
	T.eq(AL.Assist(d, Plan(), LINE), true, "it drew")
	local out = {}
	for _, e in ipairs(d.items) do
		local text = e.kind == "line" and e.text or e.kind == "row" and e.left or ""
		local known = text:match("^(Known%d+) can assist through")
		if known then out[#out + 1] = known
		elseif text:find("^Log in on") or text:find("^Open ") or text:find("^%+%d+ More$") then out[#out + 1] = text end
	end
	return table.concat(out, " | "), d
end
local function Many(n, prof) return ("Log in on %d characters once each to check %s."):format(n, prof or "Herbalism") end

-- FAULT: a line an alt, as before 2026-12-26; or one alt folded too, its name lost.
T.case("L9 alts that need a login: none and one as before, more are one line with their number and no name", function()
	T.eq((Drawn(Mixed(1, 0))), "Known1", "none")
	T.eq((Drawn(Mixed(0, 1))), "Log in on Newbie1 once to check Herbalism.", "one: named")
	for _, n in ipairs({ 2, 12 }) do
		local said, d = Drawn(Mixed(0, n))
		T.eq(said, Many(n), n .. ": one line, and no +N More")
		Never(d, tostring(n), "Newbie")
	end
	T.eq((Drawn({ Login(1, HERB, "Twin"), Login(2, HERB, "Twin") })), Many(2), "two of the same name: 2")
end)

-- FAULT: all logins in one line, whatever the profession.
T.case("L9 two professions: a line each, and the one that is alone keeps its name", function()
	T.eq((Drawn({ Login(1), Login(2), Login(3, MINING), Login(4, MINING), Login(5, MINING) })), Many(2) .. " | " .. Many(3, "Mining"), "2 and 3")
	T.eq((Drawn({ Login(1), Login(3, MINING), Login(2) })), Many(2) .. " | Log in on Newbie3 once to check Mining.", "2 and 1, mixed: where the first of them was")
end)

-- FAULT: the most rows counted over the alts, not over the lines they make.
T.case("L9 with alts whose skill is known: those first, and +N More counts lines", function()
	T.eq((Drawn(Mixed(1, 5))), "Known1 | " .. Many(5), "1 and 5")
	T.eq((Drawn(Mixed(3, 5))), "Known1 | Known2 | Known3 | " .. Many(5), "3 and 5: four rows, all shown")
	local said, d = Drawn(Mixed(4, 5))
	T.eq(said, "Known1 | Known2 | Known3 | +2 More", "4 and 5")
	local more = d:Find("+2 More")
	T.ok(more ~= nil and more.onClick ~= nil, "(a row to press)")
	more.onClick()
	T.eq((Drawn(Mixed(4, 5), d)), "Known1 | Known2 | Known3 | Known4 | " .. Many(5), "pressed: all five")
end)

-- FAULT: every "unread" folded: opening a profession's window isn't a login. Or the shared list written to.
T.case("L9 Mining with a skill, its recipes never read: Open, for each alt; and the list handed in is as it was", function()
	local function Smelter(n) return Step({ guid = "Player-1-smelter-" .. n, name = "Smelter" .. n, line = MINING, state = "unread", through = 0, stop = 1, need = "none", why = "unread" }) end
	local list = { Smelter(1), Smelter(2), Login(1, MINING), Login(2, MINING) }
	local before, first = Deep(list), list[3]
	T.eq((Drawn(list)), "Open Mining on Smelter1 once to check. | Open Mining on Smelter2 once to check. | " .. Many(2, "Mining"), "two to open, two to log in")
	T.eq(Deep(list), before, "nothing in the list changed")
	T.ok(#list == 4 and list[3] == first, "nor its entries")
end)

return T.done()
