-- Can.lua's answer cache (DDS-06c, batch 20261220-165000-025407; CURRENT.md "Cache and Craft"; prior 15.md P3-2).
-- Can.BySkill kept every answer by item, `skills` or not (`local key = skills and nil or item` is always item), so an
-- answer worked out for one skills table was returned for another and for the character's own (live) list, while
-- Character.version held: the first asker decided. Contract (DDS-04, reports/04.md 1): an explicit skills table never
-- reads nor fills the character's answers; the live answer stays kept per line and item and goes when Character.version
-- moves or on Can.Forget; the blacklist (G.Blocked) is asked on every call, never taken from a kept answer.
-- Expected values come from the skills each call is given and the gathering data's lowest need (G.Sources/G.Need,
-- read here directly), never from an earlier Can answer. Fish 13758 asks Fishing 201 (DDS-14, measured in the prior
-- batch's t_fishrank, "F 13758 T 201"): checked against the data below.
-- Fails on r-1 (the cache returns the first answer); passes with the fix.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COOKING, FISHING, MINING, BLACKSMITHING = 185, 356, 186, 164
local FISH, FISH_NEED = 13758, 201
local NO_DATA = 1   -- (no item: no gathering source, so no need is known and the line alone answers)

local function Str(a) return a and (tostring(a.ok) .. "/" .. tostring(a.ok and a.how or a.why)) or "nil" end
local function FishWorld(rank)
	local profs = { { COOKING, 1, 300 } }
	if rank then profs[2] = { FISHING, rank, 300 } end
	return RW.World{ line = COOKING, skill = 1, max = 300, gatherData = true, level = 60, professions = profs }
end
-- The lowest skill the gathering data asks of `item` on `line`, read from the data itself.
local function DataNeed(w, item, line)
	local G, low = w.ns.Gathering, nil
	for _, src in ipairs(G.Sources(item) or {}) do
		local l, n = G.Need(src)
		if l == line then n = tonumber(n) or 1 if not low or n < low then low = n end end
	end
	return low
end
-- A Blacksmithing world with Mining at `rank` (nil: none), Gather It Yourself on, and the ore of its recipes with the
-- highest Mining need above 1 (so ranks can fall on either side of it).
local function OreWorld(rank)
	local profs = { { BLACKSMITHING, 1, 300 } }
	if rank then profs[2] = { MINING, rank, 300 } end
	local w = RW.World{ line = BLACKSMITHING, skill = 1, max = 300, gatherData = true, level = 60, professions = profs }
	w.settings.routeGather = true
	local ore, need
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == BLACKSMITHING then
			for i = 1, #data[3], 2 do
				local item = data[3][i]
				if w.RD.Gather(item) == "ore" then
					local n = DataNeed(w, item, MINING)
					if n and n > 1 and n < 300 and (not need or n > need or (n == need and item < ore)) then ore, need = item, n end
				end
			end
		end
	end
	return w, ore, need
end
-- What an answer must be for a rank against a need: nil rank "noskill", below "rank", else ok.
local function Want(rank, need) if not rank then return "noskill" end if need and rank < need then return "rank" end return "ok" end
local function Got(a) if a.ok then return "ok" end return a.why end

T.case("the data: fish 13758 asks Fishing 201; an ore with a Mining need above 1", function()
	T.eq(DataNeed(FishWorld(300), FISH, FISHING), FISH_NEED, "fish 13758's lowest Fishing need")
	local _, ore, need = OreWorld(300)
	SAY("ORE", ore, "Mining", need)
	T.ok(ore ~= nil and need ~= nil and need > 1, "an ore with a need above 1")
end)

T.case("explicit skills: different ranks and no skill, each its own answer, both orders", function()
	local snaps = {
		{ "no Fishing", { [COOKING] = 1 }, nil },
		{ "Fishing 1", { [COOKING] = 1, [FISHING] = 1 }, 1 },
		{ "Fishing 200", { [COOKING] = 1, [FISHING] = FISH_NEED - 1 }, FISH_NEED - 1 },
		{ "Fishing 201", { [COOKING] = 1, [FISHING] = FISH_NEED }, FISH_NEED },
		{ "Fishing 300", { [COOKING] = 1, [FISHING] = 300 }, 300 },
	}
	for _, reverse in ipairs({ false, true }) do
		local w = FishWorld(300)
		for k = 1, #snaps do
			local s = snaps[reverse and (#snaps + 1 - k) or k]
			local a = w.ns.Can.Fish(FISH, s[2], true)
			T.eq(Got(a), Want(s[3], FISH_NEED), (reverse and "high first, " or "low first, ") .. s[1] .. " (" .. Str(a) .. ")")
		end
	end
	for _, reverse in ipairs({ false, true }) do
		local w, ore, need = OreWorld(300)
		local ranks = { false, need - 1, need, 300 }
		for k = 1, #ranks do
			local r = ranks[reverse and (#ranks + 1 - k) or k] or nil
			local a = w.ns.Can.Gather(ore, { [BLACKSMITHING] = 1, [MINING] = r })
			T.eq(Got(a), Want(r, need), (reverse and "ore, high first, " or "ore, low first, ") .. "Mining " .. tostring(r) .. " (" .. Str(a) .. ")")
		end
	end
end)

T.case("limited then live, and live then limited (Fishing 300 in the game's list)", function()
	local w = FishWorld(300)
	local Can = w.ns.Can
	local a = Can.Fish(FISH, { [COOKING] = 1 }, true)
	local live = Can.Fish(FISH, nil, true)
	T.eq(Got(a), "noskill", "limited first: no Fishing in it (" .. Str(a) .. ")")
	T.eq(Got(live), "ok", "then live: Fishing 300 catches it (" .. Str(live) .. ")")
	w = FishWorld(300)
	Can = w.ns.Can
	live = Can.Fish(FISH, nil, true)
	a = Can.Fish(FISH, { [COOKING] = 1 }, true)
	T.eq(Got(live), "ok", "live first (" .. Str(live) .. ")")
	T.eq(Got(a), "noskill", "then limited: still no Fishing in it (" .. Str(a) .. ")")
	T.eq(Got(Can.Fish(FISH, nil, true)), "ok", "and live again")
	-- (The same for an ore through Can.Get, the solve's asker.)
	local w2, ore, need = OreWorld(300)
	local guide = w2.RD.Build(BLACKSMITHING)
	local g1 = w2.ns.Can.Get(guide, ore, { [BLACKSMITHING] = 1 }, false, true)
	local g2 = w2.ns.Can.Get(guide, ore, nil, false, true)
	SAY("ORE Get limited", Str(g1), "live", Str(g2), "need", need)
	T.ok(g1.how ~= "gather", "ore, limited: not gathered (" .. Str(g1) .. ")")
	T.ok(g2.ok == true and g2.how ~= g1.how, "ore, then live (Mining 300): got, another way than limited (" .. Str(g2) .. ")")
end)

T.case("repeated calls: the same answers; the live one kept, an explicit table followed as it is now", function()
	local w = FishWorld(300)
	local Can = w.ns.Can
	local first = Can.Fish(FISH, nil, true)
	for i = 1, 3 do
		local again = Can.Fish(FISH, nil, true)
		T.ok(rawequal(again, first), "live, call " .. i .. ": the kept answer (caching stays)")
	end
	local t = { [COOKING] = 1, [FISHING] = 1 }
	for i = 1, 3 do T.eq(Got(Can.Fish(FISH, t, true)), "rank", "Fishing 1, call " .. i) end
	t[FISHING] = 300
	T.eq(Got(Can.Fish(FISH, t, true)), "ok", "the same table, now Fishing 300")
	t[FISHING] = nil
	T.eq(Got(Can.Fish(FISH, t, true)), "noskill", "the same table, Fishing gone")
	T.ok(rawequal(Can.Fish(FISH, nil, true), first), "live: still the kept answer")
end)

T.case("live rank gain and loss: the answer follows Character.version; explicit asks between don't stick", function()
	local w = FishWorld(1)
	local Can, C = w.ns.Can, w.ns.Character
	T.eq(Got(Can.Fish(FISH, nil, true)), "rank", "Fishing 1: below 201")
	w.Learn(FISHING, 300, 300)
	C.Forget()
	T.eq(Got(Can.Fish(FISH, { [COOKING] = 1 }, true)), "noskill", "an explicit ask without Fishing, after the gain")
	T.eq(Got(Can.Fish(FISH, nil, true)), "ok", "gain to 300: live catches it")
	w.Learn(FISHING, 150, 300)
	C.Forget()
	T.eq(Got(Can.Fish(FISH, { [COOKING] = 1, [FISHING] = 300 }, true)), "ok", "an explicit ask at 300, after the loss")
	T.eq(Got(Can.Fish(FISH, nil, true)), "rank", "loss to 150: live below 201")
	w.Unlearn(FISHING)
	C.Forget()
	T.eq(Got(Can.Fish(FISH, { [COOKING] = 1, [FISHING] = 300 }, true)), "ok", "an explicit ask at 300, Fishing unlearned")
	T.eq(Got(Can.Fish(FISH, nil, true)), "noskill", "Fishing unlearned: live noskill")
end)

T.case("two worlds: each its own answers", function()
	-- (The mock's GetProfessions is the newest world's: A reads its list before B is made, and keeps it.)
	local a = FishWorld(300)
	T.eq(Got(a.ns.Can.Fish(FISH, nil, true)), "ok", "world A live: 300")
	T.eq(Got(a.ns.Can.Fish(FISH, { [COOKING] = 1 }, true)), "noskill", "world A, limited after live")
	local b = FishWorld(1)
	T.eq(Got(b.ns.Can.Fish(FISH, { [COOKING] = 1, [FISHING] = 300 }, true)), "ok", "world B, explicit 300 first")
	T.eq(Got(b.ns.Can.Fish(FISH, nil, true)), "rank", "world B live: 1")
	T.eq(Got(a.ns.Can.Fish(FISH, nil, true)), "ok", "world A live again: 300, not B's")
	T.eq(Got(a.ns.Can.Fish(FISH, { [COOKING] = 1, [FISHING] = 1 }, true)), "rank", "world A, explicit 1")
	T.eq(Got(b.ns.Can.Fish(FISH, { [COOKING] = 1 }, true)), "noskill", "world B, limited")
end)

T.case("missing data: no source in the gathering data, and no gathering data loaded", function()
	local w = FishWorld(300)
	local Can = w.ns.Can
	T.eq(DataNeed(w, NO_DATA, FISHING), nil, "(item 1: no source)")
	T.eq(Got(Can.Fish(NO_DATA, { [COOKING] = 1, [FISHING] = 1 }, true)), "ok", "no need known: any Fishing rank")
	T.eq(Got(Can.Fish(NO_DATA, { [COOKING] = 1 }, true)), "noskill", "then without Fishing")
	T.eq(Got(Can.Fish(NO_DATA, nil, true)), "ok", "then live (Fishing 300)")
	local bare = RW.World{ line = COOKING, skill = 1, max = 300, level = 60, professions = { { COOKING, 1, 300 }, { FISHING, 1, 300 } } }
	local B = bare.ns.Can
	T.eq(Got(B.Fish(FISH, { [COOKING] = 1 }, true)), "noskill", "no gathering data, limited")
	T.eq(Got(B.Fish(FISH, { [COOKING] = 1, [FISHING] = 1 }, true)), "ok", "no gathering data: Fishing 1 answers (no need known)")
	T.eq(Got(B.Fish(FISH, nil, true)), "ok", "no gathering data, live Fishing 1")
	T.eq(Got(B.Fish(FISH, { [COOKING] = 1 }, true)), "noskill", "and limited again")
end)

T.case("gathering availability: Ignore the ore, then not; live and explicit asks follow at once", function()
	-- (Through Can.Gather / Can.Get the Ignore stops at Kind: RouteData's GatherInfo asks G.Blocked first and Ignore's
	-- Changed forgets it (RD.ForgetGather), so the answer is "none". Not ok is what is promised.)
	local w, ore = OreWorld(300)
	local Can, I = w.ns.Can, w.ns.Ignore
	local full = { [BLACKSMITHING] = 1, [MINING] = 300 }
	local function Off(a) return a.ok ~= true and (a.why == "none" or a.why == "blocked") end
	T.eq(Got(Can.Gather(ore, full)), "ok", "open: gathered")
	T.eq(Got(Can.Gather(ore)), "ok", "open, live (Mining 300): gathered, and kept")
	local v = w.ns.Character.version
	I.SetItem(ore, true)
	local a, b = Can.Gather(ore, full), Can.Gather(ore)
	T.ok(Off(a), "Ignored: not gathered (" .. Str(a) .. ")")
	T.ok(Off(b), "Ignored, live: not gathered, though Character.version held (" .. Str(b) .. ")")
	T.eq(w.ns.Character.version, v, "(Character.version did not move)")
	I.SetItem(ore, false)
	T.eq(Got(Can.Gather(ore, full)), "ok", "open again")
	T.eq(Got(Can.Gather(ore)), "ok", "open again, live")
	T.eq(w.ns.Character.version, v, "(still the same version)")
end)

T.case("gathering availability through Can.Fish (no Kind gate): Ignore the fish, then not", function()
	-- (Can.Fish goes to BySkill directly: G.Blocked must be asked before a kept answer.)
	local w = FishWorld(300)
	local Can, I = w.ns.Can, w.ns.Ignore
	local full = { [COOKING] = 1, [FISHING] = 300 }
	T.eq(Got(Can.Fish(FISH, nil, true)), "ok", "open, live: caught, and kept")
	T.eq(Got(Can.Fish(FISH, full, true)), "ok", "open, explicit 300")
	local v = w.ns.Character.version
	I.SetItem(FISH, true)
	T.eq(Got(Can.Fish(FISH, nil, true)), "blocked", "Ignored, live: blocked, though Character.version held")
	T.eq(Got(Can.Fish(FISH, full, true)), "blocked", "Ignored, explicit 300: blocked")
	T.eq(w.ns.Character.version, v, "(Character.version did not move)")
	I.SetItem(FISH, false)
	T.eq(Got(Can.Fish(FISH, nil, true)), "ok", "open again, live")
	T.eq(Got(Can.Fish(FISH, full, true)), "ok", "open again, explicit")
end)

T.case("one item, two lines: the live answer is kept per line", function()
	-- (OreWorld has Mining 300 and no Fishing: the ore asked as a fish is noskill, as an ore gathered.)
	local w, ore = OreWorld(300)
	local Can = w.ns.Can
	T.eq(Got(Can.Fish(ore, nil, true)), "noskill", "as a fish, live: no Fishing")
	T.eq(Got(Can.Gather(ore)), "ok", "then as an ore, live: Mining 300")
	T.eq(Got(Can.Fish(ore, nil, true)), "noskill", "and as a fish again")
end)

return T.done()
