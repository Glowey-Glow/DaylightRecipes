-- Stage Materials, the plan: which stacks go from the character's bank to the bags and back, slot by slot, in an order
-- that has room at every step (CLAUDE_TEAM/STAGE_MATERIALS.md). Pure: no client calls, no state, and its input is never
-- written to. Amounts are units. Whole stacks only.
--
--   StagePlan.Plan(input)     input: { bags, bank = { slots = { { bag, slot, item, count, locked, special } }, free = { { bag,
--                             slot } } }, target = { [item] = units the bags should hold }, order = items first in line or nil,
--                             protected = { [item] = true }, mayDeposit(item), stackOf(item) (nil: unknown, takes a new slot),
--                             depositsOff = a reason or nil, account = { [item] = units in the Account Bank } or nil }
--                             special: a slot that isn't used again once it is empty (a bag for some items only). The
--                             reagent bag's are, said or not.
--                             A plan: { moves = { { kind = "withdraw"|"deposit", item, count, fromBag, fromSlot, toBag, toSlot,
--                             merge, toCount (what the target holds before; 0: empty) } } in order, withdraw, deposit, extra
--                             (withdrawn past the need, as whole stacks) = { [item] = units }, left = { { item, count (what of
--                             the need or the deposit stays undone), kind, why = "noSpace"|"locked"|"accountBank" } },
--                             freeBags, freeBank = { before, after }, depositsOff (as given: deposits off have no row in left) }
local _, ns = ...
if not ns.ok then return end

local StagePlan = {}
ns.StagePlan = StagePlan

local REAGENT_BAG = 5       -- (Enum.BagIndex.ReagentBag)
local EMPTY = {}

local function BySlot(a, b)
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

-- Most units first, then by slot.
local function ByCount(a, b)
	if a.count ~= b.count then return a.count > b.count end
	return BySlot(a, b)
end

-- One side, copied: its stacks and its free slots, by slot.
local function Side(from)
	local side = { slots = {}, free = {} }
	for _, s in ipairs(from and from.slots or EMPTY) do
		side.slots[#side.slots + 1] = { bag = s.bag, slot = s.slot, item = s.item, count = s.count or 1, locked = s.locked and true or false,
			special = s.special or s.bag == REAGENT_BAG }
	end
	for _, s in ipairs(from and from.free or EMPTY) do side.free[#side.free + 1] = { bag = s.bag, slot = s.slot } end
	table.sort(side.slots, BySlot)
	table.sort(side.free, BySlot)
	return side
end

-- The needed items: `order` first, the others by id.
local function Items(target, order)
	local out, seen, rest = {}, {}, {}
	for _, item in ipairs(order or EMPTY) do
		if (target[item] or 0) > 0 and not seen[item] then
			seen[item] = true
			out[#out + 1] = item
		end
	end
	for item, n in pairs(target) do
		if n > 0 and not seen[item] then rest[#rest + 1] = item end
	end
	table.sort(rest)
	for _, item in ipairs(rest) do out[#out + 1] = item end
	return out
end

-- The fewest of `stacks` (by slot) that hold `need` (no more than all of them do); of equally few, the ones with the least
-- over the need, then the ones in the lowest bags, then slots. In line: the largest first.
local function Pick(stacks, need)
	local large, few, most = {}, 0, { [0] = 0 }
	for i, s in ipairs(stacks) do large[i] = s end
	table.sort(large, ByCount)
	-- (most[k]: what the k largest hold.)
	while most[few] < need do
		few = few + 1
		most[few] = most[few - 1] + large[few].count
	end
	local out = {}
	if few == #stacks then return large end
	-- sets[k][sum]: k stacks that hold `sum`, as a chain by slot. From the last slot back, so a chain that begins in a lower
	-- slot takes the place of a later one. Left out: what can't reach the need with the largest in its other places.
	local sets = { [0] = { [0] = {} } }
	for k = 1, few do sets[k] = {} end
	for i = #stacks, 1, -1 do
		local s = stacks[i]
		for k = few, 1, -1 do
			for sum, behind in pairs(sets[k - 1]) do
				local all = sum + s.count
				if all + most[few - k] >= need then sets[k][all] = { stack = s, behind = behind } end
			end
		end
	end
	local least
	for sum in pairs(sets[few]) do
		if not least or sum < least then least = sum end
	end
	local at = sets[few][least]
	while at.stack do
		out[#out + 1] = at.stack
		at = at.behind
	end
	table.sort(out, ByCount)
	return out
end

function StagePlan.Plan(input)
	local target, protected = input.target or EMPTY, input.protected or EMPTY
	local bags, bank = Side(input.bags), Side(input.bank)
	local plan = { moves = {}, withdraw = {}, deposit = {}, extra = {}, left = {}, depositsOff = input.depositsOff,
		freeBags = { before = #bags.free }, freeBank = { before = #bank.free } }

	local function Left(item, count, kind, why)
		if count > 0 then plan.left[#plan.left + 1] = { item = item, count = count, kind = kind, why = why } end
	end

	-- Moves stack `s` to the other side: onto the fullest stack that takes all of it, else (new) to a free slot. False
	-- with neither.
	local function Move(kind, s, new)
		local from, to = bags, bank
		if kind == "withdraw" then from, to = bank, bags end
		local most, onto = input.stackOf and input.stackOf(s.item), nil
		for _, t in ipairs(most and to.slots or EMPTY) do
			if t.item == s.item and not t.locked and not t.gone and t.count + s.count <= most and (not onto or t.count > onto.count) then
				onto = t
			end
		end
		local slot = onto or new and table.remove(to.free, 1)
		if not slot then return false end
		plan.moves[#plan.moves + 1] = { kind = kind, item = s.item, count = s.count, fromBag = s.bag, fromSlot = s.slot,
			toBag = slot.bag, toSlot = slot.slot, merge = onto ~= nil, toCount = onto and onto.count or 0 }
		if onto then
			onto.count = onto.count + s.count
		else
			to.slots[#to.slots + 1] = { bag = slot.bag, slot = slot.slot, item = s.item, count = s.count }
		end
		s.gone = true
		if not s.special then from.free[#from.free + 1] = { bag = s.bag, slot = s.slot } end
		plan[kind][s.item] = (plan[kind][s.item] or 0) + s.count
		return true
	end

	-- What each side has to give.
	local items, need, locked, missing = Items(target, input.order), {}, {}, {}
	local outs, ins = {}, {}
	for _, item in ipairs(items) do
		local n, stacks, there, shut = target[item], {}, 0, 0
		for _, s in ipairs(bags.slots) do if s.item == item then n = n - s.count end end
		if n > 0 then
			for _, s in ipairs(bank.slots) do
				if s.item == item and s.locked then
					shut = shut + s.count
				elseif s.item == item then
					stacks[#stacks + 1], there = s, there + s.count
				end
			end
			need[item] = math.min(n, there)
			locked[item] = math.min(n - need[item], shut)
			missing[item] = n - need[item] - locked[item]
			for _, s in ipairs(need[item] > 0 and Pick(stacks, need[item]) or EMPTY) do outs[#outs + 1] = s end
		end
	end
	-- (What is in the target is protected, said or not: its surplus stays in the bags.)
	local may, given = {}, {}
	for _, s in ipairs(input.depositsOff and EMPTY or bags.slots) do
		local item = s.item
		if may[item] == nil then
			may[item] = not protected[item] and target[item] == nil and input.mayDeposit ~= nil and input.mayDeposit(item) == true
			if may[item] then given[#given + 1] = item end
		end
		if may[item] and not s.locked then ins[#ins + 1] = s end
	end
	table.sort(given)

	-- Full merges: they take no slot.
	for _, s in ipairs(outs) do Move("withdraw", s) end
	for _, s in ipairs(ins) do Move("deposit", s) end
	-- Withdrawals while the bags have room.
	for _, s in ipairs(outs) do if not s.gone then Move("withdraw", s, true) end end
	-- Then in turn, each making room for the other. While something waits for the bags, what frees an ordinary slot
	-- goes first.
	local function Next(kind, list, special)
		for _, s in ipairs(list) do
			if not s.gone and (special or not s.special) and Move(kind, s, true) then return true end
		end
		return false
	end
	local moved
	repeat
		local waits = false
		for _, s in ipairs(outs) do waits = waits or not s.gone end
		moved = waits and Next("deposit", ins, false) or Next("deposit", ins, true)
		if waits then moved = Next("withdraw", outs, true) or moved end
	until not moved

	-- What stays, and why.
	for _, item in ipairs(items) do
		if need[item] then
			local got = plan.withdraw[item] or 0
			if got > need[item] then plan.extra[item] = got - need[item] end
			Left(item, need[item] - got, "withdraw", "noSpace")
			Left(item, locked[item], "withdraw", "locked")
			Left(item, math.min(missing[item], input.account and input.account[item] or 0), "withdraw", "accountBank")
		end
	end
	-- (Deposits off: only plan.depositsOff says so.)
	for _, item in ipairs(given) do
		local full, shut = 0, 0
		for _, s in ipairs(bags.slots) do
			if s.item == item and s.locked then shut = shut + s.count elseif s.item == item and not s.gone then full = full + s.count end
		end
		Left(item, full, "deposit", "noSpace")
		Left(item, shut, "deposit", "locked")
	end
	plan.freeBags.after, plan.freeBank.after = #bags.free, #bank.free
	return plan
end
