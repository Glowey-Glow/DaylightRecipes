-- Routes research R1 "has / had / unlearned" (2026-12-16, REPORT B6/B7/B8/B10; DESIGN 3.2): what this
-- character knows comes from ONE live reader (Character.lua: GetProfessions' 7 slots, nil-safe, then
-- GetProfessionInfo, as Forever's Camelot professions book reads them), never the saved table
-- (chars[guid].prof, written when a profession's window opens), which goes stale when a profession is
-- dropped in the game's own book, at a trainer or with Recipes off, and when a skill or cap moves with
-- the window shut. The saved tables become the alts' snapshot: a line is pruned only when a second,
-- later read on a different event also lacks it (an empty read never prunes), and live lines missing
-- there are added. Route.SkillOf, Skills(), Plan for Enchanting and Route.All read live.
-- Research tests moved in: test_state_r1 (4 of 5), test_rc_r1_staleprof (3), test_rc_r1_staleskill,
-- test_route_gating_repro's two stale c.prof cases.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COOKING, MINING, BLACKSMITHING, TAILORING, ENCHANTING, ALCHEMY = 185, 186, 164, 197, 333, 171

local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan and plan.steps or {}) do out[#out + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to end
	return table.concat(out, ",")
end
local function Has(list, v)
	for _, x in ipairs(list) do if x == v then return true end end
	return false
end

-- ---- the harness (REPORT B18): the game's list with its holes, and the profession-set matrix ----------

T.case("harness: the route world's GetProfessions answers 7 slots with nil holes", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75 }
	T.eq(select("#", GetProfessions()), 7, "seven slots")
	local s = { GetProfessions() }
	T.eq(s[1], nil, "no first primary: a hole")
	T.ok(s[5] ~= nil and s[5] ~= 5, "Cooking in slot 5, as a spell-tab index, not the slot")
	T.eq(select(7, GetProfessionInfo(s[5])), COOKING, "GetProfessionInfo's 7th value: the skill line")
	T.eq(select(3, GetProfessionInfo(s[5])), 40, "its rank")
	w.Unlearn(COOKING)
	T.eq(select("#", GetProfessions()), 7, "still seven slots, all holes")
	T.eq((select(5, GetProfessions())), nil, "Cooking gone")
end)

T.case("harness: every set of the matrix builds a world and a route", function()
	for _, set in ipairs(RW.SETS) do
		for _, line in ipairs({ ALCHEMY, BLACKSMITHING, COOKING }) do
			local profs, lines = { { line, 1, 300 } }, { line }
			for _, l in ipairs(set.lines) do profs[#profs + 1] = { l, 150, 300 } lines[#lines + 1] = l end
			if RW.Fits(lines) then
				local w = RW.World{ line = line, skill = 1, max = 300, professions = profs, gatherData = true }
				for _, l in ipairs(set.saved or {}) do w.char.prof[l] = { skill = 150, max = 300 } end
				w.PriceAll(10)
				for _, l in ipairs(set.lines) do T.eq(w.ns.Gathering.Skills()[l], 150, set.name .. ": line " .. l .. " read live") end
				T.ok(w.Route.Solve(line) ~= nil, set.name .. ": a route for " .. line)
			end
		end
	end
end)

-- ---- B6: a profession dropped outside Recipes' own Unlearn box ---------------------------------------

T.case("Cooking unlearned in the game's book: no Cooking skill, no Cooking route", function()
	local w = RW.World{ line = COOKING, skill = 50, max = 75 }
	T.ok(w.Route.Solve(COOKING) ~= nil, "with Cooking: a route")
	w.ns.state.line, w.ns.state.skill = nil, nil   -- (the window closes)
	w.Unlearn(COOKING)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq((w.Route.SkillOf(COOKING)), nil, "Route.SkillOf(Cooking) with no Cooking in the game's list")
	T.eq(w.Route.Solve(COOKING), nil, "no route solved for a profession the character no longer has")
end)

T.case("stale Enchanting (saved, not in the game's list): no skill, never kept, not in Route.All", function()
	local w = RW.World{ line = TAILORING, skill = 100, max = 150 }
	w.PriceAll(10)
	w.char.prof[ENCHANTING] = { skill = 120, max = 150 }
	w.char.known[ENCHANTING] = {}
	w.Route.Forget("test")
	T.eq(w.Route.SkillOf(ENCHANTING), nil, "SkillOf(Enchanting)")
	w.Route.Solve(TAILORING)
	pcall(w.Route.Solve, ENCHANTING)
	T.ok(not Has(w.Route.KeptLines(), ENCHANTING), "no Enchanting route kept: " .. table.concat(w.Route.KeptLines(), ","))
	for _, e in ipairs(w.Route.All()) do T.ok(e.line ~= ENCHANTING, "Route.All lists line " .. e.line) end
	T.eq(w.Route.EnchantWants(TAILORING), nil, "no Plan for Enchanting credit from a stale Enchanting")
end)

-- ---- B7: Skills() is the live list only -----------------------------------------------------------------

T.case("a stale saved Mining doesn't change a Blacksmithing Gather It Yourself route", function()
	local function Plan(stale)
		local w = RW.World{ line = BLACKSMITHING, skill = 1, max = 75 }
		w.settings.routeGather = true
		w.PriceAll(100)
		if stale then w.char.prof[MINING] = { skill = 60, max = 75 } end
		w.Route.Forget("test")
		local plan = w.Route.Solve(BLACKSMITHING)
		local k = w.Route.Kept(BLACKSMITHING)
		return Steps(plan), k and k.ctx.skills[MINING]
	end
	local clean = Plan(false)
	local stale, mining = Plan(true)
	T.eq(mining, nil, "Mining not in ctx.skills")
	T.eq(stale, clean, "the same route with or without a saved Mining the game no longer lists")
end)

-- ---- B8: skill and cap read live with the window shut --------------------------------------------------

T.case("Mining rose by gathering, Smelting window not reopened: the route reads 110", function()
	local w = RW.World{ line = MINING, skill = 60, max = 150 }
	w.ns.state.line, w.ns.state.skill = nil, nil
	w.Learn(MINING, 110, 150)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq((w.Route.SkillOf(MINING)), 110, "the game's 110, not the saved 60")
end)

T.case("a rank trained with the window shut: the cap is read live", function()
	local w = RW.World{ line = COOKING, skill = 75, max = 75 }
	w.ns.state.line, w.ns.state.skill = nil, nil
	w.Learn(COOKING, 75, 150)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(select(2, w.Route.SkillOf(COOKING)), 150, "Journeyman learned: cap 150, not the saved 75")
end)

T.case("Cooking 120 in the game's list, 50 saved, window closed: the route plans from 120", function()
	local w = RW.World{ line = COOKING, skill = 50, max = 150 }
	w.ns.state.line = nil
	w.Learn(COOKING, 120, 150)
	w.Route.Forget("test")
	T.eq((w.Route.SkillOf(COOKING)), 120, "Route.SkillOf(Cooking)")
	local plan = w.Route.Solve(COOKING)
	local first
	for _, st in ipairs(plan and plan.steps or {}) do if st.spell then first = st break end end
	T.ok(first and first.from >= 120, "first step starts at " .. tostring(first and first.from))
end)

-- ---- B10: a profession whose window never opened ----------------------------------------------------

T.case("a profession in the game's list with nothing saved still gets a route and is listed", function()
	local w = RW.World{ line = ALCHEMY, skill = 30, max = 75 }
	w.char.prof = {}
	w.ns.state.line = nil
	w.PriceAll(10)
	w.Route.Forget("test")
	T.eq((w.Route.SkillOf(ALCHEMY)), 30, "its skill from the game")
	T.ok(w.Route.Solve(ALCHEMY) ~= nil, "a route")
	local listed = false
	for _, e in ipairs(w.Route.All()) do if e.line == ALCHEMY then listed = true end end
	T.ok(listed, "in Route.All")
end)

-- ---- the alts' snapshot: reconciled, never pruned on one read (DESIGN 3.2) -------------------------------

T.case("reconcile: live lines added to the saved table, skills and caps brought up to date", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75, professions = { { COOKING, 40, 75 }, { ALCHEMY, 12, 75 } } }
	w.char.prof = { [COOKING] = { skill = 10, max = 75 } }
	w.Fire("PLAYER_LOGIN")
	T.ok(w.char.prof[ALCHEMY] and w.char.prof[ALCHEMY].skill == 12, "Alchemy added from the game's list")
	T.eq(w.char.prof[COOKING].skill, 40, "Cooking's saved skill follows the game")
end)

T.case("reconcile: an empty read prunes nothing; one read without a line only marks it; a later read on another event prunes", function()
	local w = RW.World{ line = TAILORING, skill = 100, max = 150, professions = { { TAILORING, 100, 150 } } }
	w.char.prof[ENCHANTING] = { skill = 120, max = 150 }
	w.char.known[ENCHANTING] = { [7418] = true }
	w.char.route = { [ENCHANTING] = { committed = {} } }
	-- (An empty read: the game hasn't its list yet.)
	local keep = w.profs
	w.profs = {}
	w.Fire("PLAYER_LOGIN")
	T.ok(w.char.prof[ENCHANTING] and w.char.prof[TAILORING], "an empty read pruned nothing")
	w.profs = keep
	w.Fire("SKILL_LINES_CHANGED")
	T.ok(w.char.prof[ENCHANTING] ~= nil, "one read without Enchanting: kept (only marked)")
	w.Fire("SKILL_LINES_CHANGED")
	T.ok(w.char.prof[ENCHANTING] ~= nil, "the same event again: still kept")
	w.Fire("PLAYER_ENTERING_WORLD")
	T.eq(w.char.prof[ENCHANTING], nil, "a later read on another event: pruned")
	T.eq(w.char.known[ENCHANTING], nil, "its known recipes with it")
	T.eq(w.char.route[ENCHANTING], nil, "and its route")
	T.ok(w.char.prof[TAILORING] ~= nil, "Tailoring stays")
end)

T.case("reconcile: a line back before the second read is not pruned", function()
	local w = RW.World{ line = TAILORING, skill = 100, max = 150, professions = { { TAILORING, 100, 150 }, { ENCHANTING, 120, 150 } } }
	w.Fire("PLAYER_LOGIN")
	w.Unlearn(ENCHANTING)
	w.Fire("SKILL_LINES_CHANGED")
	w.Learn(ENCHANTING, 120, 150)
	w.Fire("PLAYER_ENTERING_WORLD")
	w.Unlearn(ENCHANTING)
	w.Fire("TRADE_SKILL_SHOW")
	T.ok(w.char.prof[ENCHANTING] ~= nil, "missing once, back, missing once again: never two reads in a row")
end)

T.case("the live reader never keeps an empty read", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75 }
	local C = w.ns.Character
	T.ok(C and C.Lines, "Character.lua")
	local keep = w.profs
	w.profs = {}
	T.eq(next(C.Lines()), nil, "an empty read answers nothing")
	w.profs = keep
	T.eq((C.Rank(COOKING)), 40, "the next ask reads again, with no event")
end)

T.case("one dispatcher: on SKILL_LINES_CHANGED the gathering skills are fresh before the route's key is made", function()
	local w = RW.World{ line = BLACKSMITHING, skill = 1, max = 75, gatherData = true,
		professions = { { BLACKSMITHING, 1, 75 }, { MINING, 50, 75 } } }
	w.settings.routeGather = true
	w.char.prof[MINING] = { skill = 50, max = 75 }   -- (its Smelting window was open once)
	w.PriceAll(100)
	w.Route.Solve(BLACKSMITHING)
	T.eq(w.Route.Kept(BLACKSMITHING).ctx.skills[MINING], 50, "Mining 50 planned with")
	w.Unlearn(MINING)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(w.ns.Gathering.Skills()[MINING], nil, "G.Skills: no Mining")
	w.Route.Solve(BLACKSMITHING)
	T.eq(w.Route.Kept(BLACKSMITHING).ctx.skills[MINING], nil, "the next solve: no Mining")
end)

-- (Audit REVIEW-A-1, 2026-12-17: a reader's error was caught and thrown away, no BugSack trail.)
T.case("one dispatcher: a reader's error goes to the game's error handler, and the next readers still hear", function()
	local w = RW.World{ line = BLACKSMITHING, skill = 1, max = 75, gatherData = true,
		professions = { { BLACKSMITHING, 1, 75 }, { MINING, 50, 75 } } }
	local reported = {}
	local wasHandler = rawget(_G, "geterrorhandler")
	rawset(_G, "geterrorhandler", function() return function(e) reported[#reported + 1] = tostring(e) end end)
	local wasForget = w.ns.Can.Forget
	w.ns.Can.Forget = function() error("reader broke") end
	local heard = 0
	local wasLines = w.ns.Gathering.LinesChanged
	w.ns.Gathering.LinesChanged = function(...) heard = heard + 1 return wasLines(...) end
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(#reported, 1, "the error reported once")
	T.ok(reported[1] and reported[1]:find("reader broke", 1, true) ~= nil, "its own words: " .. tostring(reported[1]))
	T.eq(heard, 1, "the gathering skills still told")
	w.ns.Can.Forget, w.ns.Gathering.LinesChanged = wasForget, wasLines
	rawset(_G, "geterrorhandler", wasHandler)
end)

-- (Audit OPT-A-1, 2026-12-17: every tooltip draw built the needs again, 0.2 s apart while hovered.)
T.case("Route.Needs(true): one answer until a plan, what is owned or a skill moves", function()
	local w = RW.World{ line = BLACKSMITHING, skill = 1, max = 75 }
	w.PriceAll(100)
	w.Route.Solve(BLACKSMITHING)
	local counted = 0
	local wasCount = w.ns.Store.Count
	w.ns.Store.Count = function(...) counted = counted + 1 return wasCount(...) end
	local a = w.Route.Needs(true)
	T.ok(next(a) ~= nil, "the route needs something")
	local first = counted
	T.ok(first > 0, "worked out once: owned counts read")
	local b = w.Route.Needs(true)
	T.eq(counted, first, "asked again, nothing moved: nothing read again")
	T.ok(a == b, "the same answer")
	-- What is owned moved (a read that changed something bumps Store.version): worked out again.
	w.ns.Store.version = (w.ns.Store.version or 0) + 1
	local c = w.Route.Needs(true)
	T.ok(counted > first, "owned moved: worked out again")
	T.ok(c ~= b, "a new answer")
	-- The live skill moved: worked out again.
	local at = counted
	w.ns.state.skill = (w.ns.state.skill or 1) + 5
	w.Route.Needs(true)
	T.ok(counted > at, "the skill moved: worked out again")
	-- A plan kept again (Route.version): worked out again.
	at = counted
	w.Route.version = w.Route.version + 1
	w.Route.Needs(true)
	T.ok(counted > at, "a plan kept again: worked out again")
	-- (A skip, for the route's own planning: never the cached answer.)
	at = counted
	w.Route.Needs(true, BLACKSMITHING)
	w.Route.Needs(true, BLACKSMITHING)
	T.ok(counted >= at, "a skip asks fresh")
	w.ns.Store.Count = wasCount
end)

T.case("Poisons (a rogue's, never in the game's list): read through WindowMenu, never pruned", function()
	local w = RW.World{ line = COOKING, skill = 40, max = 75 }
	w.char.prof[40] = { skill = 100, max = 300 }
	local rogue = true
	w.ns.WinMenu = { HasPoisons = function() return rogue end, PoisonsRank = function() return 110, 300 end }
	w.ns.state.line = nil
	T.eq((w.Route.SkillOf(40)), 110, "its rank from WindowMenu's reader")
	w.Fire("SKILL_LINES_CHANGED")
	w.Fire("PLAYER_ENTERING_WORLD")
	T.ok(w.char.prof[40] ~= nil, "two reads without it in the game's list: kept")
	rogue = false
	T.eq(w.Route.SkillOf(40), nil, "not a rogue with Poisons: no skill")
end)

-- ---- the matrix: the same route with or without saved-only lines (REPORT B18 "stale saved only") -------

T.case("matrix: saved-only gathering lines never change a route", function()
	for _, line in ipairs({ ALCHEMY, BLACKSMITHING, COOKING }) do
		for _, gather in ipairs({ false, true }) do
			local function Plan(stale)
				local w = RW.World{ line = line, skill = 1, max = 300, gatherData = true }
				w.settings.routeGather = gather
				w.PriceAll(50)
				if stale then
					w.char.prof[182] = { skill = 200, max = 300 }
					w.char.prof[MINING] = { skill = 200, max = 300 }
				end
				w.Route.Forget("test")
				return Steps(w.Route.Solve(line))
			end
			T.eq(Plan(true), Plan(false), ("line %d, %s: same route"):format(line, gather and "gather" or "buy"))
		end
	end
end)

return T.done()
