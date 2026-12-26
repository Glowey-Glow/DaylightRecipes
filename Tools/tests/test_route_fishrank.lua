-- 06f, batch 20261220-144123-588860, track 2 (a): a Fishing rank that crosses a catch threshold, with no setting
-- touched and the Cooking page kept open (no reopen). DDS-04 ruling (reports/04.md, Track 2): the live plan key
-- already moves with the rank (Character.version); the gaps are (1) nothing draws the page again, so Route.Forget
-- asks ns.ChangedSoon() when a kept plan that fishes has another Fishing rank than the live one, and (2) while the
-- plan is stale Shop / Buy All decide each fish from the live rank (Can.Fish). Warm, fresh, restored and
-- after-event plans at one rank must agree; totals equal a fresh solve's; locks (the saved route) are kept.
-- Expected values are worked out here from the recipes, the counts and the flat test price (100 a unit).
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, FISHING = 185, 356
local P = 100

local function Copy(v)
	if type(v) ~= "table" then return v end
	local o = {}
	for k, x in pairs(v) do o[k] = Copy(x) end
	return o
end
-- A table written the same way whatever order pairs() walks it.
local function Ser(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Ser(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- Cooking 1/300, the Fishing Route answered Yes, Buy mode, every material at 100. fishing: the rank, or nil (none).
local function Cook(o)
	local profs = { { COOKING, 1, 300 } }
	if o.fishing then profs[#profs + 1] = { FISHING, o.fishing, 300 } end
	local w = RW.World{ line = COOKING, skill = 1, max = 300, professions = profs, gatherData = true, level = 60 }
	w.settings.routeGather = false
	w.PriceAll(P)
	w.Route.SetFishingRoute(true)
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	if o.char then for k, v in pairs(Copy(o.char)) do w.char[k] = v end end
	w.soon = 0
	w.ns.ChangedSoon = function() w.soon = w.soon + 1 end
	w.Route.Forget("t")
	return w
end
-- The game's list moves (no event yet): Fishing at `rank`, or unlearned (nil).
local function SetFish(w, rank)
	if rank == nil then
		w.Unlearn(FISHING)
		return
	end
	for _, p in pairs(w.profs) do
		if p.line == FISHING then
			p.rank = rank
			return
		end
	end
	w.Learn(FISHING, rank, 300)
end
local function Shop(w)
	local ns = w.ns
	if not ns.Shop or not ns.Shop.List then
		PG.Doc(ns)
		ns.API = setmetatable({}, { __index = function() return function() end end })
		PG.Load(ns, "Shop.lua")
	end
	return ns.Shop
end
local function IsFish(w, item) return w.RD.Gather(item) == "fish" end
-- (Can.lua keeps each item's answer whatever skills were passed: BySkill's `local key = skills and nil or item` is
-- always the item (Can.lua 85-90), so a second rank asked of the same item gets the first rank's answer until
-- Character.version moves. Forgotten before and after each ask here, so every rank is really asked and the plan's
-- own later asks are not handed this one.)
local function Catch(w, item, rank)
	if rank == nil then return false end
	local Can = w.ns.Can
	Can.Forget()
	local ok = Can.Fish(item, { [FISHING] = rank }, true).ok == true
	Can.Forget()
	return ok
end
-- Every unit each step takes, less what earlier steps make: { [item] = units }, and the items some step makes.
local function Ledger(w, plan)
	local guide = w.Route.Kept(COOKING).ctx.guide
	local units, made, supply = {}, {}, {}
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r then
			local crafts = (st.crafts or 0) + (st.makeMore and st.makeMore.crafts or 0)
			for _, pair in ipairs(r.reagents) do
				local n = pair[2] * crafts
				local take = math.min(supply[pair[1]] or 0, n)
				supply[pair[1]] = (supply[pair[1]] or 0) - take
				units[pair[1]] = (units[pair[1]] or 0) + n - take
			end
			if r.makes then
				made[r.makes] = true
				supply[r.makes] = (supply[r.makes] or 0) + crafts * (r.yield or 1)
			end
		end
	end
	return units, made
end
local function OwnedSum(t) local o = t.owned or {} return (o.gathered or 0) + (o.bought or 0) + (o.unknown or 0) end
-- What a plan says against the rank given (the live one): its totals, what it lists to catch, what it lists to catch
-- that the rank doesn't catch, and Total Purchase Cost worked out from the ledger (a fish the rank catches: 0).
local function Measure(w, plan, rank)
	local units, made = Ledger(w, plan)
	local expect = 0
	for item, n in pairs(units) do
		if not made[item] and not (IsFish(w, item) and Catch(w, item, rank)) then expect = expect + n * P end
	end
	local gather, bad, spells = 0, 0, {}
	for _, st in ipairs(plan.steps) do
		if st.spell then spells[#spells + 1] = st.spell .. "@" .. tostring(st.to) end
		for item, n in pairs(st.all and st.all.gather or {}) do
			gather = gather + n
			if IsFish(w, item) and not Catch(w, item, rank) then bad = bad + n end
		end
	end
	local t = plan.total
	return { cost = t.cost, toBuy = t.toBuy, receipt = t.toBuy + OwnedSum(t) + (t.dust or 0), expect = expect,
		gather = gather, bad = bad, route = table.concat(spells, " ") }
end
-- Shop as the strip reads it now: fish to buy the rank catches, fish reminded the rank doesn't catch, and totals.
local function ShopNow(w, rank)
	local rows, _, gathering = Shop(w).List()
	local m = { buyCatch = 0, buyOver = 0, buyOther = 0, remindCatch = 0, remindOver = 0 }
	for _, r in ipairs(rows) do
		if IsFish(w, r.itemID) then
			if Catch(w, r.itemID, rank) then m.buyCatch = m.buyCatch + r.buy else m.buyOver = m.buyOver + r.buy end
		else
			m.buyOther = m.buyOther + r.buy
		end
	end
	for _, r in ipairs(gathering or {}) do
		if Catch(w, r.itemID, rank) then m.remindCatch = m.remindCatch + r.gather else m.remindOver = m.remindOver + r.gather end
	end
	return m
end
local function Say(label, m)
	local keys = {}
	for k in pairs(m) do keys[#keys + 1] = k end
	table.sort(keys)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(m[k]) end
	SAY(label, table.concat(out, " "))
end

-- The saved routes' committed entries that were there before and are not as they were (a lock lost or moved). A new
-- entry under another settings key (the solve's own commit, Run: e.g. "b" beside "bf" once Fishing is gone) is no
-- change to a lock: listed apart.
local function Locks(before, after)
	local moved, added = {}, {}
	for line, t in pairs(before or {}) do
		local now = after and after[line]
		for key, entry in pairs(type(t) == "table" and type(t.committed) == "table" and t.committed or {}) do
			local x = type(now) == "table" and type(now.committed) == "table" and now.committed[key]
			if Ser(x) ~= Ser(entry) then moved[#moved + 1] = line .. "/" .. key end
		end
	end
	for line, t in pairs(after or {}) do
		local was = before and before[line]
		for key in pairs(type(t) == "table" and type(t.committed) == "table" and t.committed or {}) do
			if not (type(was) == "table" and type(was.committed) == "table" and was.committed[key]) then added[#added + 1] = line .. "/" .. key end
		end
	end
	table.sort(moved)
	table.sort(added)
	return table.concat(moved, " "), table.concat(added, " ")
end

-- The smallest rank at which `item` is caught (nil: never by 300).
local function Threshold(w, item)
	for r = 1, 300 do if Catch(w, item, r) then return r end end
	return nil
end

-- One crossing: solved and queued at r0, the rank moves to r1 with the page kept open, then the event.
-- Then the same character restored at r1 (its saved tables copied into a new world) and a fresh one at r1.
local function Cross(label, r0, r1)
	local w = Cook{ fishing = r0 }
	local p0 = w.Route.Solve(COOKING)
	T.ok(p0 and p0.steps and #p0.steps > 0, label .. ": a route at the first rank")
	w.Route.Queue(COOKING, 300)
	local saved0 = Copy(w.char.route)
	SetFish(w, r1)
	-- Warm: the game hasn't said anything yet; the kept plan is what it was.
	local warm = w.Route.Get(COOKING, true)
	T.ok(warm == p0, label .. ": warm, before the event: the kept plan")
	w.Fire("SKILL_LINES_CHANGED")
	-- Invalidation: the live key moved (Character.version); the kept plan is stale, a page's ask solves.
	local _, why = w.Route.Get(COOKING, true)
	T.eq(why, "stale", label .. ": after the event the kept plan is stale (key moved)")
	-- No reopen: the page must be told to draw again (DDS-04: Route.Forget asks ns.ChangedSoon).
	T.ok(w.soon > 0, label .. ": the open page is asked to draw again (ChangedSoon)")
	-- Shop / Buy All while stale: fish by the live rank.
	local s1 = ShopNow(w, r1)
	Say(label .. " shop while stale:", s1)
	T.eq(s1.remindOver, 0, label .. ": stale: no reminder to catch a fish the rank no longer catches")
	T.eq(s1.buyCatch, 0, label .. ": stale: Buy All lists no fish the rank now catches")
	-- The page's ask: a solve, then the after-event plan.
	local _, why2 = w.Route.Get(COOKING)
	T.eq(why2, "solving", label .. ": the page's ask solves again")
	w.Updates()
	local pe = w.Route.Get(COOKING)
	T.ok(pe and not pe.stale, label .. ": solved")
	if not (pe and pe.steps) then return end
	local me = Measure(w, pe, r1)
	Say(label .. " after event:", me)
	T.eq(me.bad, 0, label .. ": after event: lists to catch only what the rank catches")
	T.eq(me.cost, me.expect, label .. ": after event: Total Purchase Cost = the ledger at the new rank")
	T.eq(me.cost, me.receipt, label .. ": after event: the receipt adds up")
	local s2 = ShopNow(w, r1)
	Say(label .. " shop after solve:", s2)
	T.eq(s2.remindOver, 0, label .. ": after solve: no reminder to catch what the rank doesn't catch")
	-- (A solve may commit a new route under its settings key, as Run does on core: checked against the reopen path in
	-- "locks" below, not here.)
	local moved, added = Locks(saved0, w.char.route)
	SAY(label, "committed entries moved:", moved ~= "" and moved or "none", "added:", added ~= "" and added or "none")
	local snapshot = Copy(w.char)
	-- Restored: the same saved tables in a new session at r1.
	local w3 = Cook{ fishing = r1, char = snapshot }
	local pr = w3.Route.Solve(COOKING)
	local mr = Measure(w3, pr, r1)
	Say(label .. " restored:", mr)
	T.eq(mr.route, me.route, label .. ": restored = after event: the same steps")
	T.eq(mr.cost, me.cost, label .. ": restored = after event: Total Purchase Cost")
	T.eq(mr.toBuy, me.toBuy, label .. ": restored = after event: Still to Buy")
	T.eq(mr.gather, me.gather, label .. ": restored = after event: to catch")
	-- Fresh: a new character at r1 (no saved route).
	local w2 = Cook{ fishing = r1 }
	local pf = w2.Route.Solve(COOKING)
	local mf = Measure(w2, pf, r1)
	Say(label .. " fresh:", mf)
	T.eq(mf.bad, 0, label .. ": fresh: lists to catch only what the rank catches")
	T.eq(mf.cost, mf.expect, label .. ": fresh: Total Purchase Cost = the ledger")
	-- (The saved route can keep the after-event plan on its route; then the fresh one is its offer at most.)
	if mf.route == me.route then
		T.eq(mf.cost, me.cost, label .. ": fresh = after event (same route): Total Purchase Cost")
		T.eq(mf.toBuy, me.toBuy, label .. ": fresh = after event (same route): Still to Buy")
	else
		SAY(label, "fresh route differs from the kept one; kept offers", pe.better and pe.better.saves or "nothing")
	end
end

T.case("rank gain 1 -> 300, page kept open", function() Cross("gain", 1, 300) end)
T.case("rank loss 300 -> 1, page kept open", function() Cross("loss", 300, 1) end)
T.case("Fishing unlearned (300 -> none), page kept open", function() Cross("missing", 300, nil) end)

-- A bag read, no rank change: the plan is dressed again, never made wrong. warm (dressed) = fresh = restored.
local function Bags(label, pick, rank)
	local w0 = Cook{ fishing = rank }
	local p0 = w0.Route.Solve(COOKING)
	local item, n = pick(w0, p0)
	T.ok(item ~= nil, label .. ": an item to hold")
	if not item then return end
	local h = math.floor(n / 2)
	SAY(label, "item", item, "needed", n, "held", h)
	local w = Cook{ fishing = rank }
	local p1 = w.Route.Solve(COOKING)
	w.Route.Queue(COOKING, 300)
	local before = Measure(w, p1, rank)
	local shop0 = ShopNow(w, rank)
	Say(label .. " shop before:", shop0)
	local saved0 = Copy(w.char.route)
	w.held[item] = h
	w.ns.Store.version = w.ns.Store.version + 1
	local pw, why = w.Route.Get(COOKING, true)
	SAY(label, "cached ask after the bag read:", why or "current")
	if why then
		w.Route.Get(COOKING)
		w.Updates()
		pw = w.Route.Get(COOKING)
	end
	local mw = Measure(w, pw, rank)
	Say(label .. " warm:", mw)
	T.eq(mw.cost, before.cost, label .. ": Total Purchase Cost doesn't move for what is held")
	T.eq(mw.cost, mw.receipt, label .. ": the receipt adds up")
	local shop1 = ShopNow(w, rank)
	Say(label .. " shop:", shop1)
	T.eq(shop1.buyCatch, 0, label .. ": Buy All: no caught fish")
	T.eq((Locks(saved0, w.char.route)), "", label .. ": every saved lock as it was")
	local snapshot = Copy(w.char)
	local held = { [item] = h }
	local w3 = Cook{ fishing = rank, char = snapshot, held = held }
	local mr = Measure(w3, w3.Route.Solve(COOKING), rank)
	T.eq(mr.cost, mw.cost, label .. ": restored = warm: Total Purchase Cost")
	T.eq(mr.toBuy, mw.toBuy, label .. ": restored = warm: Still to Buy")
	T.eq(mr.gather, mw.gather, label .. ": restored = warm: to catch")
	local w2 = Cook{ fishing = rank, held = held }
	local mf = Measure(w2, w2.Route.Solve(COOKING), rank)
	if mf.route == mw.route then
		T.eq(mf.cost, mw.cost, label .. ": fresh = warm: Total Purchase Cost")
		T.eq(mf.toBuy, mw.toBuy, label .. ": fresh = warm: Still to Buy")
		T.eq(mf.gather, mw.gather, label .. ": fresh = warm: to catch")
	else
		SAY(label, "fresh route differs from the kept one")
	end
	return before, mw, shop0, shop1, h
end

T.case("caught fish in the bags: had, at 0; to catch and the reminder go down by them", function()
	local before, mw, shop0, shop1, h = Bags("caught fish held", function(w, plan)
		local best, n = nil, 0
		for _, st in ipairs(plan.steps) do
			for item, k in pairs(st.all and st.all.gather or {}) do
				if IsFish(w, item) and k > n then best, n = item, k end
			end
		end
		return best, n
	end, 300)
	if not before then return end
	T.eq(mw.toBuy, before.toBuy, "Still to Buy unchanged: the fish were never bought")
	T.eq(mw.gather, before.gather - h, "to catch: less the held ones")
	T.eq(shop1.remindCatch, shop0.remindCatch - h, "the Shop reminder: less the held ones")
end)

T.case("Fishing 1, partly bought supplies in the bags: Still to Buy goes down by them, the total doesn't", function()
	local before, mw, shop0, shop1, h = Bags("bought supply held", function(w, plan)
		local units, made = Ledger(w, plan)
		local best, n = nil, 0
		for item, k in pairs(units) do
			if not made[item] and not IsFish(w, item) and k > n and k >= 2 then best, n = item, k end
		end
		return best, n
	end, 1)
	if not before then return end
	T.eq(mw.toBuy, before.toBuy - h * P, "Still to Buy: less the held units")
	T.eq(shop1.buyOther, shop0.buyOther - h, "Buy All: less the held units")
end)


-- Locks. A solve takes a cheaper route by the solver's own rule and commits it under its settings key (Run,
-- RoutePlan 1860-1865); the event path (SKILL_LINES_CHANGED, page kept open, ChangedSoon) must commit exactly what
-- the path core already had does: the profession window opened again (TRADE_SKILL_SHOW, Character.Dispatch) and the
-- page asking. Same start, same rank move: the saved tables must be equal. No dependence on ChangedSoon: runs on core.
local function Path(r0, r1, event)
	local w = Cook{ fishing = r0 }
	w.Route.Solve(COOKING)
	w.Route.Queue(COOKING, 300)
	local before = Copy(w.char.route)
	SetFish(w, r1)
	w.Fire(event)
	w.Route.Get(COOKING)
	w.Updates()
	local plan = w.Route.Get(COOKING)
	local moved, added = Locks(before, w.char.route)
	return Ser(w.char.route), moved, added, plan and plan.total and plan.total.cost
end
T.case("locks: the event path saves what reopening the window saves (gain, loss, missing)", function()
	for _, c in ipairs({ { "gain", 1, 300 }, { "loss", 300, 1 }, { "missing", 300, nil } }) do
		local a, movedA, addedA, costA = Path(c[2], c[3], "SKILL_LINES_CHANGED")
		local b, movedB, addedB, costB = Path(c[2], c[3], "TRADE_SKILL_SHOW")
		SAY(c[1], "event path: moved", movedA, "added", addedA, "| reopen path: moved", movedB, "added", addedB)
		T.eq(a, b, c[1] .. ": the saved route after the event = after reopening the window")
		T.eq(movedA, movedB, c[1] .. ": the same locks moved on both paths")
		T.eq(costA, costB, c[1] .. ": the same Total Purchase Cost")
	end
end)

-- The threshold, from the data: every fish the Cooking guide uses, with the rank it is caught from (Can.Fish over
-- the gathering data: the lowest source's zone base - 4, Gathering.lua G.Need). Taken from what the Fishing 1 route
-- itself needs (st.all.need) when one of its fish is caught only above rank 1; else from the guide, and then said:
-- the crossing is real data but the Fishing t-1 route may not use that fish.
T.case("threshold: a fish caught only from rank t, rank t-1 -> t, page kept open", function()
	local w = Cook{ fishing = 1 }
	local plan = w.Route.Solve(COOKING)
	local guide = w.Route.Kept(COOKING).ctx.guide
	local all, routeFish = {}, {}
	for item in pairs(guide.items) do
		if IsFish(w, item) then all[#all + 1] = item end
	end
	table.sort(all)
	for _, st in ipairs(plan.steps) do
		for item, n in pairs(st.all and st.all.need or {}) do
			if IsFish(w, item) and n > 0 then routeFish[item] = (routeFish[item] or 0) + n end
		end
	end
	local seen, best, bestGuide = {}, nil, nil
	for _, item in ipairs(all) do
		local t = Threshold(w, item)
		w.ns.Can.Forget()
		local a = w.ns.Can.Fish(item, { [FISHING] = 1 }, true)
		w.ns.Can.Forget()
		seen[#seen + 1] = ("%d:%s%s(%s)"):format(item, tostring(t), routeFish[item] and ("*" .. routeFish[item]) or "", tostring(a.why or "ok"))
		if t and t > 1 then
			if routeFish[item] and (not best or t < best.t) then best = { item = item, t = t } end
			if not bestGuide or t < bestGuide.t then bestGuide = { item = item, t = t } end
		end
	end
	SAY("Cooking guide fish item:caught-from[*units the Fishing 1 route needs](why at rank 1):", table.concat(seen, " "))
	if not best and bestGuide then
		SAY("no fish of the Fishing 1 route is caught only above rank 1; SYNTHETIC crossing on the guide's", bestGuide.item, "from", bestGuide.t)
		best = bestGuide
	end
	T.ok(best ~= nil, "some Cooking fish is caught only above rank 1")
	if not best then return end
	SAY("threshold fish", best.item, "caught from", best.t)
	T.ok(not Catch(w, best.item, best.t - 1) and Catch(w, best.item, best.t), "not caught at " .. (best.t - 1) .. ", caught at " .. best.t)
	Cross("threshold " .. best.item, best.t - 1, best.t)
end)

return T.done()
