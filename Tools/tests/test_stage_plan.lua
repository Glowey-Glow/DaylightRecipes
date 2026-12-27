-- Stage Materials: the plan (ns.StagePlan.Plan). Written from the contract in CLAUDE_TEAM/STAGE_MATERIALS.md, not from the code.
--   P1 withdraw           P2 fewest stacks, extra     P3 what is never deposited    P4 locked slots
--   P5 depositsOff        P6 full merges first        P7 partial fits, named        P8 one side full, both full
--   P9 the reagent bag    P10 unknown stack size      P11 the account bank          P12 order
--   P13 same input, same plan, nothing written into it, no client call
--   P14 generated cases, each played move by move on a copy of both sides (Play, used by every other case too)
-- WHAT THIS CAN'T SHOW: whether the client takes the moves.
-- The note's "Rulings on what was open" are in P2 and P14 (equally few stacks: the least extra, then the lowest slots), P3 (a surplus), P5 (no `left` row for routes), P7 (the
-- count under `left`), P9 (`special` slots) and P14.
-- "FAULT": a break the case catches.
-- luacheck: globals C_Container C_Item C_Bank CreateFrame
-- luacheck: read globals T ADDON_ROOT SAY
local A, B, C, D = 1001, 1002, 1003, 1004

local loaded
local function Load()
	if loaded then return loaded end
	local ns ={ ok = true, L = setmetatable({}, { __index = function(_, k) return k end }) }
	local f, why = loadfile(ADDON_ROOT .. "/Modules/StagePlan.lua")
	if not f then error("not there yet: Modules/StagePlan.lua (" .. tostring(why) .. ")", 0) end
	f("DaylightRecipes", ns)
	loaded = ns.StagePlan
	return loaded
end

-- A plan made with the client's tables out of reach: it is a pure function.
local function Ask(input)
	local plan = Load()
	local was = { C_Container, C_Item, C_Bank, CreateFrame }
	local trap = setmetatable({}, { __index = function(_, k) error("the plan asked the client: " .. tostring(k), 2) end })
	C_Container, C_Item, C_Bank = trap, trap, trap
	CreateFrame = function() error("the plan made a frame", 2) end
	local ok, out = pcall(plan.Plan, input)
	C_Container, C_Item, C_Bank, CreateFrame = was[1], was[2], was[3], was[4]
	if not ok then error(out, 0) end
	return out
end

-- ---- the input ------------------------------------------------------------------------------------------------------------
-- slots: { { bag, slot, item, count, locked, special } } (the reagent bag's are always special); free: { { bag, slot } }.
local function Side(slots, free)
	local out = { slots = {}, free = {} }
	for i, s in ipairs(slots or {}) do
		out.slots[i] = { bag = s[1], slot = s[2], item = s[3], count = s[4], locked = s[5] or false, special = (s[6] or s[1] == 5) and true or nil }
	end
	for i, s in ipairs(free or {}) do out.free[i] = { bag = s[1], slot = s[2] } end
	return out
end
-- o: bags, bagsFree, bank, bankFree, target, order, keep (more protected items; the target's always are), refuse (what mayDeposit
-- says no to), stack (item -> size, false: unknown; else 20), off, account.
local function Input(o)
	local protected = {}
	for item in pairs(o.target or {}) do protected[item] = true end
	for item in pairs(o.keep or {}) do protected[item] = true end
	return { bags = Side(o.bags, o.bagsFree), bank = Side(o.bank, o.bankFree), target = o.target or {}, order = o.order,
		protected = protected, depositsOff = o.off, account = o.account,
		mayDeposit = function(item) return not (o.refuse and o.refuse[item]) end,
		stackOf = function(item)
			local n = o.stack and o.stack[item]
			if n == false then return nil end
			return n or 20
		end }
end

local function N(t, key) return t and t[key] or 0 end
local function Left(plan, item, kind, why)
	local n, found = 0, false
	for _, l in ipairs(plan.left or {}) do
		if l.item == item and (not kind or l.kind == kind) and (not why or l.why == why) then n, found = n + (l.count or 0), true end
	end
	return n, found
end
local function Sum(slots, item, test)
	local n = 0
	for _, s in ipairs(slots) do if s.item == item and (not test or test(s)) then n = n + s.count end end
	return n
end
local function Open(s) return not s.locked end
-- (`routes` is only the plan's depositsOff, never a row.)
local WHY = { noSpace = true, locked = true, accountBank = true }

-- ---- the plan played on a copy ----------------------------------------------------------------------------------------------
-- Every step must be legal as things stand then, and the end must be what the plan says. Returns both sides at the end.
local function Play(input, plan, at)
	at = at and at .. ": " or ""
	local where = { bags = {}, bank = {} }
	local function Key(bag, slot) return tostring(bag) .. ":" .. tostring(slot) end
	local function Lay(side, name)
		for _, s in ipairs(side.slots) do
			where[name][Key(s.bag, s.slot)] = { item = s.item, count = s.count, locked = s.locked, special = s.special, was = true }
		end
		for _, s in ipairs(side.free) do where[name][Key(s.bag, s.slot)] = { ordinary = true } end
	end
	Lay(input.bags, "bags")
	Lay(input.bank, "bank")
	local function Total(name, item)
		local n = 0
		for _, s in pairs(where[name]) do if s.item == item then n = n + s.count end end
		return n
	end
	local items = {}
	for _, side in ipairs({ input.bags, input.bank }) do for _, s in ipairs(side.slots) do items[s.item] = true end end
	local before = {}
	for item in pairs(items) do before[item] = { bags = Total("bags", item), bank = Total("bank", item) } end

	local moved = { withdraw = {}, deposit = {} }
	local plainYet, turns, merges, last = false, 0, 0, nil
	for i, m in ipairs(plan.moves) do
		local say = at .. "move " .. i .. " "
		T.ok(m.kind == "withdraw" or m.kind == "deposit", say .. "has a kind")
		local from = where[m.kind == "withdraw" and "bank" or "bags"]
		local to = where[m.kind == "withdraw" and "bags" or "bank"]
		local source, goal = from[Key(m.fromBag, m.fromSlot)], to[Key(m.toBag, m.toSlot)]
		T.ok(source and source.item, say .. "takes from a slot with something in it, on its side")
		T.ok(goal, say .. "goes to a slot of the other side that may be used")
		T.eq(source.item, m.item, say .. "item")
		T.eq(source.count, m.count, say .. "takes the whole stack")
		T.ok(not source.locked, say .. "doesn't take from a locked slot")
		T.ok(source.was, say .. "doesn't move the same units twice")
		if m.kind == "deposit" then
			T.ok(not input.depositsOff, say .. "is no deposit while deposits are off")
			T.ok(not input.protected[m.item], say .. "deposits nothing protected")
			T.ok(input.mayDeposit(m.item), say .. "deposits nothing refused")
		else
			T.ok(N(input.target, m.item) > 0, say .. "withdraws only what is needed")
		end
		if m.merge then
			local size = input.stackOf(m.item)
			T.eq(goal.item, m.item, say .. "merges with its own kind")
			T.ok(not goal.locked, say .. "doesn't go to a locked slot")
			T.ok(size and goal.count + m.count <= size, say .. "merges with nothing left over, on a known size")
			T.eq(m.toCount, goal.count, say .. "toCount")
			if goal.was and not goal.touched then T.ok(not plainYet, say .. "(a full merge) comes before the moves into empty slots") end
			goal.count, goal.touched = goal.count + m.count, true
			merges = merges + 1
		else
			T.ok(goal.item == nil, say .. "goes to an empty slot")
			T.ok(goal.ordinary, say .. "goes to an ordinary slot, not the reagent bag's or a profession bag's")
			T.eq(m.toCount, 0, say .. "toCount of an empty slot")
			goal.item, goal.count, goal.was = m.item, m.count, nil
			plainYet = true
			if last and last ~= m.kind then turns = turns + 1 end
			last = m.kind
		end
		source.item, source.count, source.was, source.touched = nil, nil, nil, nil
		-- (A special slot, the reagent bag's or a profession bag's, is no room once emptied.)
		source.ordinary = not source.special
		moved[m.kind][m.item] = N(moved[m.kind], m.item) + m.count
	end

	for item in pairs(items) do
		local out, into = N(moved.withdraw, item), N(moved.deposit, item)
		T.eq(N(plan.withdraw, item), out, at .. item .. ": withdraw is what the moves withdraw")
		T.eq(N(plan.deposit, item), into, at .. item .. ": deposit is what the moves deposit")
		T.ok(out == 0 or into == 0, at .. item .. ": not both ways")
		local bags, bank = Total("bags", item), Total("bank", item)
		T.eq(bags + bank, before[item].bags + before[item].bank, at .. item .. ": nothing lost or made")
		T.eq(bags, before[item].bags + out - into, at .. item .. ": in the bags at the end")
		local need = math.max(0, N(input.target, item) - before[item].bags)
		T.eq(N(plan.extra, item), math.max(0, out - need), at .. item .. ": extra")
	end
	for _, t in ipairs({ plan.withdraw, plan.deposit, plan.extra }) do
		for item, n in pairs(t) do T.ok(n == 0 or items[item], at .. item .. ": named without being there") end
	end
	local function Empty(name)
		local n = 0
		for _, s in pairs(where[name]) do if not s.item and s.ordinary then n = n + 1 end end
		return n
	end
	T.eq(plan.freeBags.before, #input.bags.free, at .. "free in the bags before")
	T.eq(plan.freeBank.before, #input.bank.free, at .. "free in the bank before")
	T.eq(plan.freeBags.after, Empty("bags"), at .. "free in the bags after")
	T.eq(plan.freeBank.after, Empty("bank"), at .. "free in the bank after")
	T.eq(plan.depositsOff, input.depositsOff, at .. "depositsOff is passed on")
	for _, l in ipairs(plan.left or {}) do
		T.ok(WHY[l.why], at .. "a known reason under left: " .. tostring(l.why))
		T.ok((l.count or 0) > 0, at .. "an amount under left")
		T.ok(l.kind == "withdraw" or l.kind == "deposit", at .. "a kind under left")
	end
	return where, { moved = moved, turns = turns, merges = merges }
end
local function Run(o, at)
	local input = Input(o)
	local plan = Ask(input)
	local where, facts = Play(input, plan, at)
	return plan, where, facts, input
end

-- ---- the cases ----------------------------------------------------------------------------------------------------------------

-- FAULT: the target taken without the bags; or more asked than the bank has.
T.case("P1 withdraw: the need less the bags, at most what the bank holds, nothing when the bags have it", function()
	local free = { { 0, 5 }, { 0, 6 }, { 0, 7 } }
	local p = Run({ bags = { { 0, 1, A, 10 } }, bagsFree = free, bank = { { 6, 1, A, 20 }, { 6, 2, A, 20 } }, target = { [A] = 30 } }, "20 short")
	T.eq(N(p.withdraw, A), 20, "30 needed, 10 held: 20")
	p = Run({ bags = { { 0, 1, A, 5 } }, bagsFree = free, bank = { { 6, 1, A, 20 } }, target = { [A] = 100 } }, "the bank has less")
	T.eq(N(p.withdraw, A), 20, "95 short, the bank has 20: 20")
	p = Run({ bags = { { 0, 1, A, 20 }, { 5, 1, A, 10 } }, bagsFree = free, bank = { { 6, 1, A, 20 } }, target = { [A] = 30 } }, "held")
	T.eq(#p.moves, 0, "held already, a part of it in the reagent bag: no move")
	T.eq(#p.left, 0, "and nothing left out")
	p = Run({ bagsFree = free, bank = { { 6, 1, B, 20 } }, target = { [A] = 30 } }, "not there")
	T.eq(#p.moves, 0, "none in the bank, and what isn't needed stays there")
end)

-- FAULT: stacks taken in slot order.
T.case("P2 the fewest whole stacks that cover the need, and how much too many", function()
	local free = { { 0, 1 }, { 0, 2 }, { 0, 3 }, { 0, 4 }, { 0, 5 } }
	local p = Run({ bagsFree = free, bank = { { 6, 1, A, 2 }, { 6, 2, A, 3 }, { 6, 3, A, 20 }, { 6, 4, A, 4 }, { 6, 5, A, 15 } },
		target = { [A] = 34 } })
	T.eq(#p.moves, 2, "34 of 2, 3, 20, 4, 15: two stacks")
	T.eq(N(p.withdraw, A), 35, "20 and 15")
	T.eq(N(p.extra, A), 1, "1 extra")
	p = Run({ bags = { { 0, 9, A, 13 } }, bagsFree = free, bank = { { 6, 1, A, 20 } }, target = { [A] = 20 } }, "7 short")
	T.eq(N(p.withdraw, A) .. " " .. N(p.extra, A), "20 13", "the whole stack for 7")
	p = Run({ bagsFree = free, bank = { { 6, 1, A, 20 } }, target = { [A] = 20 } }, "exact")
	T.eq(N(p.extra, A), 0, "exact: no extra")
	-- (Equally few stacks: the least extra, then the lowest bag, then slot, in whatever order they are listed. FAULT: the first
	-- that are enough taken, whatever they hold; or the least extra bought with one stack more.)
	local function From(bank, need, want, at)
		p = Run({ bagsFree = free, bank = bank, target = { [A] = need } }, at)
		local from = {}
		for i, m in ipairs(p.moves) do from[i] = m.fromBag .. ":" .. m.fromSlot end
		table.sort(from)
		T.eq(table.concat(from, " "), want, at)
	end
	From({ { 7, 1, A, 20 }, { 6, 5, A, 20 }, { 6, 2, A, 20 } }, 20, "6:2", "three alike: the lowest bag, then slot")
	From({ { 6, 1, A, 5 }, { 6, 2, A, 20 } }, 5, "6:1", "either is enough: the small one, the first")
	From({ { 6, 1, A, 20 }, { 6, 2, A, 5 } }, 5, "6:2", "either is enough: the small one, though it is the second")
	T.eq(N(p.extra, A), 0, "and no extra")
	From({ { 6, 1, A, 10 }, { 6, 2, A, 20 }, { 6, 3, A, 20 } }, 25, "6:1 6:2", "any two are enough: 10 and the first 20")
	From({ { 6, 1, A, 20 }, { 6, 2, A, 20 }, { 7, 1, A, 6 }, { 7, 2, A, 5 } }, 25, "6:1 7:2", "two are enough: 20 and 5, in the last slot")
	-- (Several pairs with the same extra: 12+8, 15+5 and 10+10 for 20.)
	From({ { 6, 1, A, 12 }, { 6, 2, A, 15 }, { 6, 3, A, 5 }, { 6, 4, A, 8 }, { 6, 5, A, 10 }, { 6, 6, A, 10 } }, 20, "6:1 6:4", "three exact pairs: the one with the lowest slot")
	From({ { 6, 1, A, 7 }, { 6, 2, A, 7 }, { 6, 3, A, 7 }, { 6, 4, A, 20 } }, 21, "6:1 6:4", "three of 7 would be exact: two stacks all the same")
	-- (A locked stack is no choice, though it would be exact.)
	From({ { 6, 1, A, 5, true }, { 6, 2, A, 20 }, { 6, 3, A, 9 } }, 5, "6:3", "the exact one is locked: the next least")
end)

-- FAULT: a deposit without asking protected or mayDeposit.
T.case("P3 never deposited: what is protected, in any amount, and what mayDeposit refuses", function()
	local p = Run({ bags = { { 0, 1, A, 20 }, { 0, 2, A, 20 }, { 0, 3, B, 5 }, { 0, 4, C, 7 } }, bank = { { 6, 9, A, 3 }, { 6, 8, B, 3 } },
		bankFree = { { 6, 1 }, { 6, 2 }, { 6, 3 }, { 6, 4 } }, keep = { [A] = true }, refuse = { [B] = true } })
	T.eq(N(p.deposit, A), 0, "protected stays, also where it would merge")
	T.eq(N(p.deposit, B), 0, "refused stays, also where it would merge")
	T.eq(N(p.deposit, C), 7, "the other goes")
	T.eq(#p.moves, 1, "one move")
	p = Run({ bags = { { 0, 1, A, 20 }, { 0, 2, A, 20 } }, bankFree = { { 6, 1 }, { 6, 2 } }, target = { [A] = 5 } }, "a surplus")
	T.eq(#p.moves .. " " .. #p.left, "0 0", "5 needed, 40 held: the surplus stays, and isn't named")
end)

-- FAULT: `locked` read on one side only, or not for a merge's target.
T.case("P4 a locked slot is neither taken from nor merged into, and is named", function()
	local p = Run({ bags = { { 0, 1, C, 7, true }, { 0, 2, D, 4 } }, bagsFree = { { 0, 5 }, { 0, 6 } },
		bank = { { 6, 1, A, 20, true }, { 6, 2, D, 5, true } }, bankFree = { { 6, 3 }, { 6, 4 } }, target = { [A] = 20 } })
	T.eq(N(p.withdraw, A), 0, "locked in the bank: not withdrawn")
	T.eq((Left(p, A, "withdraw", "locked")), 20, "and named")
	T.eq(N(p.deposit, C), 0, "locked in the bags: not deposited")
	T.eq((Left(p, C, "deposit", "locked")), 7, "and named")
	T.eq(N(p.deposit, D), 4, "a locked stack of the same in the bank: into an empty slot")
	T.eq(p.moves[1].merge and true or false, false, "no merge")
	-- (Another stack that isn't locked covers it.)
	p = Run({ bagsFree = { { 0, 5 } }, bank = { { 6, 1, A, 20, true }, { 6, 2, A, 20 } }, target = { [A] = 20 } }, "the other stack")
	T.eq(N(p.withdraw, A), 20, "from the slot that isn't locked")
	T.eq(p.moves[1].fromSlot, 2, "that one")
	-- (Units in a locked bag slot are still held.)
	p = Run({ bags = { { 0, 1, A, 20, true } }, bagsFree = { { 0, 5 } }, bank = { { 6, 2, A, 20 } }, target = { [A] = 20 } }, "held, locked")
	T.eq(#p.moves, 0, "held in a locked slot: enough")
end)

-- FAULT: depositsOff read as "nothing at all", or left out for merges.
T.case("P5 depositsOff: it withdraws only, and says so", function()
	local p = Run({ bags = { { 0, 1, C, 7 }, { 0, 2, D, 9 } }, bagsFree = { { 0, 5 } }, bank = { { 6, 1, A, 20 }, { 6, 2, C, 5 } },
		bankFree = { { 6, 3 } }, target = { [A] = 20 }, off = "routes" })
	T.eq(p.depositsOff, "routes", "the reason")
	T.eq(N(p.withdraw, A), 20, "withdrawn")
	T.eq(next(p.deposit), nil, "nothing deposited")
	T.eq(#p.moves, 1, "one move")
	T.eq(#p.left, 0, "no row under left for it")
end)

-- FAULT: merges after the empty slots are used; a merge with a remainder.
T.case("P6 full merges first, and never one that leaves a remainder", function()
	local p = Run({ bags = { { 0, 1, A, 10 }, { 0, 2, C, 5 } }, bagsFree = { { 0, 8 } }, bank = { { 6, 1, B, 20 }, { 6, 2, A, 10 }, { 6, 3, C, 15 } },
		bankFree = { { 6, 8 } }, target = { [A] = 20, [B] = 20 }, order = { B, A } })
	T.eq(#p.moves, 3, "three moves")
	T.ok(p.moves[1].merge and p.moves[2].merge, "the two merges first, though B is first in line")
	T.ok(not p.moves[3].merge, "then the empty slot")
	T.eq(p.freeBags.after, 1, "C's slot is free, B took the other")
	p = Run({ bags = { { 0, 1, A, 11 } }, bagsFree = { { 0, 8 } }, bank = { { 6, 2, A, 10 } }, target = { [A] = 20 } }, "21 on a stack of 20")
	T.eq(p.moves[1].merge and true or false, false, "no merge")
	T.eq(p.moves[1].toSlot, 8, "the empty slot")
	-- (No room but for merges: they still go, and the slot they empty is used.)
	p = Run({ bags = { { 0, 1, C, 5 } }, bank = { { 6, 1, C, 10 }, { 6, 2, A, 20 } }, target = { [A] = 20 } }, "both full, a merge")
	T.eq(N(p.deposit, C) .. " " .. N(p.withdraw, A), "5 20", "the merge makes the room")
	T.eq(#p.left, 0, "nothing left")
end)

-- FAULT: what doesn't fit dropped without a word.
T.case("P7 a partial fit: what fits moves, the rest is named with its reason", function()
	local p = Run({ bagsFree = { { 0, 1 } }, bank = { { 6, 1, A, 20 }, { 6, 2, A, 20 }, { 6, 3, A, 20 } }, target = { [A] = 60 } }, "withdraw")
	T.eq(N(p.withdraw, A), 20, "one stack fits")
	T.eq((Left(p, A, "withdraw", "noSpace")), 40, "40 don't")
	p = Run({ bags = { { 0, 1, C, 7 }, { 0, 2, D, 9 } }, bankFree = { { 6, 1 } } }, "deposit")
	T.eq(N(p.deposit, C) + N(p.deposit, D) + (Left(p, C, "deposit", "noSpace")) + (Left(p, D, "deposit", "noSpace")), 16, "each moved or named")
	T.eq(#p.moves, 1, "one fits")
	-- (Never more than the need, though the stack holds more.)
	p = Run({ bank = { { 6, 1, A, 20 } }, target = { [A] = 5 } }, "5 of a stack of 20, no room")
	T.eq((Left(p, A, "withdraw", "noSpace")), 5, "5 are named, not 20")
	p = Run({ bagsFree = { { 0, 1 } }, bank = { { 6, 1, A, 20, true } }, target = { [A] = 5 } }, "5 of a locked stack of 20")
	T.eq((Left(p, A, "withdraw", "locked")), 5, "5 are named, not 20")
end)

-- FAULT: withdrawals and deposits each planned against the space at the start.
T.case("P8 one side full: in turn, all of it; both full: No Space, no swap", function()
	local bags = { { 0, 1, B, 1 }, { 0, 2, C, 7 }, { 0, 3, D, 9 } }
	local bank = { { 6, 1, A, 20 }, { 6, 2, A, 20 }, { 6, 3, 1009, 20 } }
	local o = { bags = bags, bank = bank, target = { [A] = 40 }, keep = { [B] = true } }
	o.bankFree = { { 6, 9 } }
	local p, _, facts = Run(o, "bags full")
	T.eq(N(p.withdraw, A) .. " " .. N(p.deposit, C) .. " " .. N(p.deposit, D), "40 7 9", "bags full, one slot in the bank: all of it")
	T.eq(p.moves[1].kind, "deposit", "a deposit makes the room")
	T.ok(facts.turns >= 1, "in turn")
	T.eq(#p.left, 0, "nothing left")
	o.bankFree, o.bagsFree = nil, { { 0, 9 } }
	p = Run(o, "bank full")
	T.eq(N(p.withdraw, A) .. " " .. N(p.deposit, C) .. " " .. N(p.deposit, D), "40 7 9", "bank full, one slot in the bags: all of it")
	T.eq(p.moves[1].kind, "withdraw", "a withdrawal makes the room")
	T.eq(#p.left, 0, "nothing left")
	o.bagsFree = nil
	p = Run(o, "both full")
	T.eq(#p.moves, 0, "both full: nothing moves")
	T.eq((Left(p, A, "withdraw", "noSpace")), 40, "the need named")
	T.eq((Left(p, C, "deposit", "noSpace")) + (Left(p, D, "deposit", "noSpace")), 16, "the deposits named")
	T.eq(p.freeBags.after + p.freeBank.after, 0, "no room")
	p = Run({ bags = bags, bank = { { 6, 3, 1009, 20 } }, keep = { [B] = true } }, "bank full, nothing to withdraw")
	T.eq(#p.moves, 0, "a full bank with nothing to take from it: nothing moves")
end)

-- FAULT: the slot a deposit empties in the reagent bag taken for a free one.
T.case("P9 the reagent bag and a profession bag (special): their materials go to the bank, their slots aren't room", function()
	for _, bag in ipairs({ 5, 4 }) do
		local at = "bag " .. bag
		local p = Run({ bags = { { 0, 1, B, 1 }, { bag, 1, C, 7, false, true } }, bank = { { 6, 1, A, 20 } }, bankFree = { { 6, 2 } },
			target = { [A] = 20 }, keep = { [B] = true } }, at)
		T.eq(N(p.deposit, C), 7, at .. ": deposited from it")
		T.eq(N(p.withdraw, A), 0, at .. ": nothing planned into it")
		T.eq((Left(p, A, "withdraw", "noSpace")), 20, at .. ": named instead")
	end
	-- (The same bag 4 without a family is room.)
	local p = Run({ bags = { { 0, 1, B, 1 }, { 4, 1, C, 7 } }, bank = { { 6, 1, A, 20 } }, bankFree = { { 6, 2 } }, target = { [A] = 20 }, keep = { [B] = true } }, "ordinary")
	T.eq(N(p.withdraw, A), 20, "an ordinary bag's slot is room once emptied")
end)

-- FAULT: 20 or the count itself assumed for an unknown size.
T.case("P10 an unknown stack size takes a new slot, both ways", function()
	local p = Run({ bags = { { 0, 1, A, 1 }, { 0, 2, C, 1 } }, bagsFree = { { 0, 5 } }, bank = { { 6, 1, A, 1 }, { 6, 2, C, 1 } }, bankFree = { { 6, 5 } },
		target = { [A] = 2 }, stack = { [A] = false, [C] = false } })
	T.eq(#p.moves, 2, "both move")
	for i, m in ipairs(p.moves) do T.eq(m.merge and true or false, false, "move " .. i .. " is no merge") end
	p = Run({ bags = { { 0, 1, A, 1 } }, bank = { { 6, 1, A, 1 } }, target = { [A] = 2 }, stack = { [A] = false } }, "no slot")
	T.eq(#p.moves, 0, "no empty slot: it stays")
	T.eq((Left(p, A, "withdraw", "noSpace")), 1, "and is named")
end)

-- FAULT: the account bank counted as the bank, or named when nothing is short.
T.case("P11 the account bank: named for what is still short, never a move", function()
	local o = { bagsFree = { { 0, 1 }, { 0, 2 } }, bank = { { 6, 1, A, 10 } }, target = { [A] = 30 }, account = { [A] = 20, [B] = 50 } }
	local p = Run(o)
	T.eq(N(p.withdraw, A), 10, "the character bank's")
	T.eq((Left(p, A, "withdraw", "accountBank")), 20, "the other 20 are in the account bank")
	T.eq(select(2, Left(p, B)), false, "what isn't needed isn't named")
	o.bank = { { 6, 1, A, 20 }, { 6, 2, A, 10 } }
	p = Run(o, "covered")
	T.eq(select(2, Left(p, A)), false, "covered by the character bank: not named")
end)

-- FAULT: order ignored.
T.case("P12 room for one: the first in line gets it", function()
	for _, order in ipairs({ { A, B }, { B, A } }) do
		local p = Run({ bagsFree = { { 0, 1 } }, bank = { { 6, 1, A, 20 }, { 6, 2, B, 20 } }, target = { [A] = 20, [B] = 20 }, order = order }, "first " .. order[1])
		T.eq(N(p.withdraw, order[1]), 20, "the first in line: " .. order[1])
		T.eq((Left(p, order[2], "withdraw", "noSpace")), 20, "the other is named: " .. order[2])
	end
end)

-- ---- generated cases ------------------------------------------------------------------------------------------------------------
local seed
local function Rnd(n)
	seed = (seed * 16807) % 2147483647
	return seed % n + 1
end
local ITEMS = 9
local function Generate(number)
	seed = number * 7919 + 17
	for _ = 1, 3 do Rnd(2) end
	local o = { bags = {}, bagsFree = {}, bank = {}, bankFree = {}, target = {}, keep = {}, refuse = {}, stack = {} }
	for i = 1, ITEMS do
		local item = 1000 + i
		o.stack[item] = ({ 20, 10, 5, 200, false, 20 })[Rnd(6)]
		local role = Rnd(6)
		if role <= 3 then o.target[item] = Rnd(60) elseif role == 4 then o.keep[item] = true elseif role == 5 and Rnd(2) == 1 then o.refuse[item] = true end
	end
	-- (From nearly empty to full, each side by itself.)
	local function Fill(slots, free, bags, size, full)
		for _, bag in ipairs(bags) do
			for slot = 1, size do
				if Rnd(10) <= full then
					local item = 1000 + Rnd(ITEMS)
					local most = math.min(o.stack[item] or 20, 20)
					slots[#slots + 1] = { bag, slot, item, Rnd(3) == 1 and most or Rnd(most), Rnd(12) == 1, bag == 4 }
				elseif bag ~= 5 and bag ~= 4 then
					free[#free + 1] = { bag, slot }
				end
			end
		end
	end
	-- (4: a profession bag. 5: the reagent bag.)
	Fill(o.bags, o.bagsFree, { 0, 1, 4, 5 }, 4, 3 + Rnd(8))
	Fill(o.bank, o.bankFree, { 6, 7 }, 6, 3 + Rnd(8))
	if Rnd(3) == 1 then
		o.order = {}
		for i = ITEMS, 1, -1 do if o.target[1000 + i] then o.order[#o.order + 1] = 1000 + i end end
	end
	if Rnd(8) == 1 then o.off = "routes" end
	return o
end

-- Of all sets of `n` of these stacks (by bag and slot) that hold at least `need`: the least over it, and the slots of the first such
-- set, counted out one by one.
local function Least(stacks, n, need)
	local best, first
	local set = {}
	local function Go(at, left, sum)
		if left == 0 then
			if sum >= need and (not best or sum - need < best) then
				best = sum - need
				first = table.concat(set, " ")
			end
			return
		end
		for i = at, #stacks - left + 1 do
			set[#set + 1] = stacks[i].bag .. ":" .. stacks[i].slot
			Go(i + 1, left - 1, sum + stacks[i].count)
			set[#set] = nil
		end
	end
	Go(1, n, 0)
	return best, first
end

local function Text(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Text(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
-- The same content in a table whose keys came in the other way round, after others that are gone.
local function Turned(t)
	local keys, out = {}, {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return a > b end)
	for i = 1, 40 do out["x" .. i] = true end
	for _, k in ipairs(keys) do out[k] = t[k] end
	for i = 1, 40 do out["x" .. i] = nil end
	return out
end

-- FAULT: a walk over pairs() decides who moves first; or the input's own tables used as the work copy.
T.case("P13 the same input gives the same plan, and is left as it was", function()
	for number = 1, 150 do
		local o = Generate(number)
		local input = Input(o)
		local was = Text({ input.bags, input.bank, input.target, input.protected, input.order or {} })
		local first = Text(Ask(input))
		T.eq(Text({ input.bags, input.bank, input.target, input.protected, input.order or {} }), was, "case " .. number .. ": the input is untouched")
		T.eq(Text(Ask(input)), first, "case " .. number .. ": asked again")
		local other = Input(o)
		other.target, other.protected = Turned(other.target), Turned(other.protected)
		T.eq(Text(Ask(other)), first, "case " .. number .. ": the same amounts in tables built another way")
	end
end)

T.case("P14 generated: legal step by step, nothing lost, the end as planned, nothing left that fits", function()
	local seen = { moves = 0, merges = 0, turns = 0, noSpace = 0, full = 0, off = 0, choice = 0 }
	for number = 1, 2500 do
		local o = Generate(number)
		local at = "case " .. number
		local plan, _, facts, input = Run(o, at)
		seen.moves, seen.merges, seen.turns = seen.moves + #plan.moves, seen.merges + facts.merges, seen.turns + facts.turns
		if o.off then seen.off = seen.off + 1 end
		if #o.bagsFree == 0 and #o.bankFree == 0 then seen.full = seen.full + 1 end
		for i = 1, ITEMS do
			local item = 1000 + i
			local say = at .. ", " .. item .. ": "
			-- Withdrawals: enough, in the fewest stacks; short only without room, and then said.
			local need = math.max(0, N(o.target, item) - Sum(input.bags.slots, item))
			local can = math.min(need, Sum(input.bank.slots, item, Open))
			local got, taken = N(plan.withdraw, item), 0
			for _, m in ipairs(plan.moves) do if m.kind == "withdraw" and m.item == item then taken = taken + 1 end end
			local stacks, fewest, sum = {}, 0, 0
			for _, s in ipairs(input.bank.slots) do if s.item == item and Open(s) then stacks[#stacks + 1] = s.count end end
			table.sort(stacks, function(a, b) return a > b end)
			while sum < can do
				fewest = fewest + 1
				sum = sum + stacks[fewest]
			end
			T.ok(taken <= fewest, say .. taken .. " stacks, " .. fewest .. " are enough")
			if got < can then
				T.eq(plan.freeBags.after, 0, say .. "short with room in the bags")
				T.ok(select(2, Left(plan, item, "withdraw", "noSpace")), say .. "short and not said")
				seen.noSpace = seen.noSpace + 1
			else
				T.eq(select(2, Left(plan, item, "withdraw", "noSpace")), false, say .. "said to be short, and isn't")
				-- (All of it came: from the set with the least extra of the fewest, and of those the first by slot.)
				if can > 0 then
					local open, from = {}, {}
					for _, s in ipairs(input.bank.slots) do if s.item == item and Open(s) then open[#open + 1] = s end end
					for _, m in ipairs(plan.moves) do if m.kind == "withdraw" and m.item == item then from[#from + 1] = m end end
					table.sort(from, function(a, b) return a.fromBag * 100 + a.fromSlot < b.fromBag * 100 + b.fromSlot end)
					for n, m in ipairs(from) do from[n] = m.fromBag .. ":" .. m.fromSlot end
					local extra, first = Least(open, fewest, can)
					T.eq(got - can, extra, say .. "extra, the least there is")
					T.eq(table.concat(from, " "), first, say .. "the slots it comes from")
					if #open > fewest then seen.choice = seen.choice + 1 end
				end
			end
			-- (What the bank holds of the need, locked or not, and doesn't come.)
			T.eq((Left(plan, item, "withdraw")), math.max(0, math.min(need, Sum(input.bank.slots, item)) - got), say .. "what of the need stays undone")
			-- Deposits: every stack that may go, or it is said.
			local may = not o.off and not input.protected[item] and input.mayDeposit(item)
			local rest = may and Sum(input.bags.slots, item, Open) - N(plan.deposit, item) or 0
			if rest > 0 then
				T.eq(plan.freeBank.after, 0, say .. "not deposited with room in the bank")
				seen.noSpace = seen.noSpace + 1
			end
			local held = may and Sum(input.bags.slots, item, function(s) return s.locked end) or 0
			T.eq((Left(plan, item, "deposit", "noSpace")), rest, say .. "deposits said not to fit")
			T.eq((Left(plan, item, "deposit", "locked")), held, say .. "deposits said to be locked")
		end
	end
	SAY("P14 moves", seen.moves, "merges", seen.merges, "turns", seen.turns, "short", seen.noSpace, "both full", seen.full, "off", seen.off, "a choice of stacks", seen.choice)
	for what, n in pairs(seen) do T.ok(n >= 10, "the cases reach " .. what .. ": " .. n) end
end)

return T.done()
