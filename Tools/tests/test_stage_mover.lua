-- Stage Materials: the mover (ns.StageMover). Written from the contract in CLAUDE_TEAM/STAGE_MATERIALS.md, not from the code.
--   M1 a normal run, one move at a time     M2 the bank closes          M3 a fight
--   M4 the cursor is busy                   M5 a slot changed           M6 a slot is locked
--   M7 a move never lands                   M8 stopped by a press       M9 the client takes or puts nothing
--   M10 a fresh plan after a stop           M11 a Start while one runs  M12 an empty plan
--   M13 the player's own item on the cursor as it ends                M14 a refused drop, and one let go late or never
--   M15 a stop, a bank close or a fight with a stack still on the cursor
--   (M14 and M15: with ClearCursor's events inside the call and a frame later.)
-- The stand-in (World) is strict: a pickup while a move is on its way, from an empty or locked slot, onto another item or over a
-- stack, in a fight, at a closed bank or after the end is noted (Bad) and fails the case, as is every call that uses, sells,
-- splits, equips or deletes. Its clock is its own, so a timer left behind is seen.
-- WHAT THIS CAN'T SHOW: whether the live client takes these calls from a timer, the server's pace, the real order of its events.
-- Left open by the contract, so not asserted: how long a move may take.
-- "FAULT": a break the case catches.
-- luacheck: no global
local A, B, C, D, E = 1001, 1002, 1003, 1004, 1009

local W          -- the world now
local function Bad(what) W.bad[#W.bad + 1] = what end
local function Key(bag, slot) return bag .. ":" .. slot end
local function At(bag, slot) return W.slots[Key(bag, slot)] end
local function Readable(bag) return bag < 6 or W.bankOpen end

-- ---- the clock ----------------------------------------------------------------------------------------------------------------
local function Later(delay, fn, theirs)
	local t = { at = W.now + (delay or 0), fn = fn, theirs = theirs, n = #W.timers + 1 }
	W.timers[#W.timers + 1] = t
	if theirs then W.made = W.made + 1 end
	return t
end
local function Play(seconds)
	local stop, guard = W.now + seconds, 0
	while true do
		local best
		for _, t in ipairs(W.timers) do
			if not t.gone and t.at <= stop and (not best or t.at < best.at or (t.at == best.at and t.n < best.n)) then best = t end
		end
		if not best then break end
		guard = guard + 1
		if guard > 5000 then error("timers without an end", 0) end
		best.gone = true
		W.now = math.max(W.now, best.at)
		best.fn()
	end
	W.now = stop
end
GetTime = function() return W.now end
C_Timer = {
	After = function(delay, fn) Later(delay, fn, true) end,
	NewTimer = function(delay, fn)
		local t
		t = { Cancel = function() t.entry.gone = true end, IsCancelled = function() return t.entry.gone == true end }
		t.entry = Later(delay, function() fn(t) end, true)
		return t
	end,
	NewTicker = function() Bad("a ticker") return { Cancel = function() end, IsCancelled = function() return true end } end,
}

-- ---- frames and events ----------------------------------------------------------------------------------------------------------
local function Listening()
	local out = {}
	for event, frames in pairs(W.events) do if next(frames) then out[#out + 1] = event end end
	table.sort(out)
	return table.concat(out, " ")
end
CreateFrame = function(kind, _, parent)
	local o = NewObj(kind, nil, parent)
	function o.RegisterEvent(self, e)
		W.events[e] = W.events[e] or {}
		W.events[e][self] = true
		return true
	end
	o.RegisterUnitEvent = o.RegisterEvent
	function o.UnregisterEvent(self, e) if W.events[e] then W.events[e][self] = nil end return true end
	function o.UnregisterAllEvents(self) for _, frames in pairs(W.events) do frames[self] = nil end end
	function o.IsEventRegistered(self, e) return W.events[e] ~= nil and W.events[e][self] == true end
	function o.SetScript(self, what, fn)
		if what == "OnUpdate" and fn then Bad("an OnUpdate") end
		self.scripts[what] = fn
	end
	return o
end
local function Tell(event, ...)
	local list = {}
	for f in pairs(W.events[event] or {}) do list[#list + 1] = f end
	for _, f in ipairs(list) do
		if W.events[event][f] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
	end
end
InCombatLockdown = function() return W.combat end
UnitAffectingCombat = function() return W.combat end

-- ---- the containers and the cursor ----------------------------------------------------------------------------------------------
local function Info(bag, slot)
	local s = Readable(bag) and At(bag, slot)
	if not s then return nil end
	return { itemID = s.item, stackCount = s.count, isLocked = s.locked == true, hyperlink = "|Hitem:" .. s.item .. "|h", itemName = "Item " .. s.item,
		iconFileID = 1, quality = 1, isBound = false, hasNoValue = false, isReadable = false, hasLoot = false, isFiltered = false }
end
local function Moved(bag, slot) Tell("ITEM_LOCK_CHANGED", bag, slot) end
-- inside: the events come within the call, else on the next frame. Which one the client does is in no file, so M14 and M15 play both.
local function Drop(inside)
	local c = W.cursor
	if not c then return end
	W.cursor = nil
	if c.player then W.playersPutBack = true return end
	if c.given and not c.landed then Bad("a good drop taken back") return end
	W.cleared = W.cleared + 1
	c.from.locked = nil
	local function Told()
		Moved(c.bag, c.slot)
		Tell("BAG_UPDATE", c.bag)
		if c.bag >= 6 then Tell("PLAYERBANKSLOTS_CHANGED", 1) end
		Tell("BAG_UPDATE_DELAYED")
	end
	if inside then Told() else Later(0, Told) end
end
local function Land(f)
	if f.dropped then return end
	W.flight, f.cursor.landed = nil, true
	local from, to = At(f.bag, f.slot), At(f.toBag, f.toSlot)
	W.slots[Key(f.bag, f.slot)] = nil
	if to then to.count, to.locked = to.count + from.count, nil
	else W.slots[Key(f.toBag, f.toSlot)] = { item = from.item, count = from.count } end
	W.landed[#W.landed + 1] = { item = from.item, count = from.count, kind = f.bag >= 6 and "withdraw" or "deposit" }
	if W.onLand then W.onLand(#W.landed) end
	-- (quiet: it has landed, but no event has told of it yet.)
	if W.quiet then return end
	Moved(f.bag, f.slot)
	Tell("BAG_UPDATE", f.bag)
	Tell("BAG_UPDATE", f.toBag)
	if f.bag >= 6 or f.toBag >= 6 then Tell("PLAYERBANKSLOTS_CHANGED", 1) end
	Tell("BAG_UPDATE_DELAYED")
end
local function Pickup(bag, slot)
	W.pickups = W.pickups + 1
	if W.over then Bad("a pickup after the end") end
	if W.combat then Bad("a pickup in a fight") end
	if not Readable(bag) then Bad("a pickup at a closed bank") return end
	local s = At(bag, slot)
	if not W.cursor then
		if W.flight then Bad("a second move while one is on its way") end
		if not s then Bad("an empty slot picked up") return end
		if s.locked then Bad("a locked slot picked up") return end
		-- (Nothing taken: the second call of the pair would pick the target's stack up.)
		if W.takes == false then
			if bag < 6 then Bad("the target picked up with an empty cursor") end
			return
		end
		s.locked = true
		W.cursor = { item = s.item, count = s.count, from = s, bag = bag, slot = slot }
		Later(0, function() Moved(bag, slot) end)
		return
	end
	local c = W.cursor
	if c.player then Bad("what the player holds put down") return end
	if c.given then Bad("a pickup with the last drop still on the cursor") return end
	if s == c.from then Drop() return end
	if W.puts == false then return end
	if s then
		if s.locked then Bad("put on a locked slot") return end
		if s.item ~= c.item then Bad("a swap") return end
		if s.count + c.count > 20 then Bad("a merge over the stack") return end
		s.locked = true
	end
	-- (gives: seconds until the cursor lets go of a good drop; nil: at once.)
	if W.gives then
		c.given = true
		Later(W.gives, function() if W.cursor == c then W.cursor = nil end end)
	else W.cursor = nil end
	W.flight = { bag = c.bag, slot = c.slot, toBag = bag, toSlot = slot, from = c.from, to = s, cursor = c }
	local f = W.flight
	if W.lag then Later(W.lag, function() Land(f) end) end
end
local function Never(name) return function() Bad(name .. " called") end end
C_Container = { PickupContainerItem = Pickup, GetContainerItemInfo = Info,
	GetContainerItemID = function(bag, slot) local i = Info(bag, slot) return i and i.itemID end,
	GetContainerItemLink = function(bag, slot) local i = Info(bag, slot) return i and i.hyperlink end,
	GetContainerNumSlots = function(bag) return Readable(bag) and 10 or 0 end,
	GetContainerNumFreeSlots = function() return 5, 0 end,
	GetContainerItemQuestInfo = function() return { isQuestItem = false, isActive = false } end }
for _, name in ipairs({ "UseContainerItem", "SplitContainerItem", "SocketContainerItem", "SortBags", "SortBank", "SortBankBags", "ContainerRefundItemPurchase" }) do
	C_Container[name] = Never(name)
end
for _, name in ipairs({ "DeleteCursorItem", "UseContainerItem", "PickupContainerItem", "SplitContainerItem", "EquipCursorItem", "AutoEquipCursorItem", "UseItemByName",
	"PutItemInBackpack", "PutItemInBag", "PickupMerchantItem", "SellCursorItem", "DropItemOnUnit", "PlaceAuctionBid", "ClickSendMailItemButton", "ClickTradeButton", "ConfirmBindOnUse" }) do
	_G[name] = Never(name)
end
C_Item = { GetItemMaxStackSizeByID = function() return 20 end, UseItemByName = Never("C_Item.UseItemByName"), EquipItemByName = Never("C_Item.EquipItemByName"),
	LockItem = Never("C_Item.LockItem"), UnlockItem = Never("C_Item.UnlockItem"), DropItemOnUnit = Never("C_Item.DropItemOnUnit") }
GetCursorInfo = function()
	local c = W.cursor
	if not c then return nil end
	if c.money then return "money", c.money end
	return "item", c.item, "|Hitem:" .. c.item .. "|h"
end
CursorHasItem = function() return W.cursor ~= nil and not W.cursor.money end
ClearCursor = function() Drop(W.inside) end
C_Cursor = { GetCursorItem = function() return W.cursor and not W.cursor.money and { bagID = W.cursor.bag, slotIndex = W.cursor.slot } or nil end }
Enum = Enum or {}
Enum.BankType = { Character = 0, Guild = 1, Account = 2 }
C_Bank = { CanViewBank = function() return W.bankOpen end, CanUseBank = function() return W.bankOpen end,
	FetchPurchasedBankTabIDs = function(kind) return kind == 0 and W.bankOpen and { 6 } or {} end }

-- ---- the world -------------------------------------------------------------------------------------------------------------------
-- Four moves: a merge, one into an empty slot, a deposit, and one into the slot the first move emptied.
local function Moves()
	return {
		{ kind = "withdraw", item = A, count = 5, fromBag = 6, fromSlot = 1, toBag = 0, toSlot = 1, merge = true, toCount = 10 },
		{ kind = "withdraw", item = B, count = 20, fromBag = 6, fromSlot = 2, toBag = 0, toSlot = 2, merge = false, toCount = 0 },
		{ kind = "deposit", item = C, count = 7, fromBag = 0, fromSlot = 3, toBag = 6, toSlot = 3, merge = false, toCount = 0 },
		{ kind = "deposit", item = D, count = 9, fromBag = 0, fromSlot = 4, toBag = 6, toSlot = 1, merge = false, toCount = 0 },
	}
end
local function PlanOf(moves)
	local plan = { moves = moves, withdraw = {}, deposit = {}, extra = {}, left = {}, freeBags = { before = 6, after = 7 }, freeBank = { before = 8, after = 8 } }
	for _, m in ipairs(moves) do plan[m.kind][m.item] = (plan[m.kind][m.item] or 0) + m.count end
	return plan
end
local function Totals()
	local out = {}
	for _, s in pairs(W.slots) do out[s.item] = (out[s.item] or 0) + s.count end
	return ("%d %d %d %d"):format(out[A] or 0, out[B] or 0, out[C] or 0, out[D] or 0)
end
local function World(o)
	W = { now = 100, timers = {}, made = 0, events = {}, bad = {}, landed = {}, pickups = 0, cleared = 0, bankOpen = true, combat = false, lag = 0.3,
		results = {}, steps = {}, slots = {
			["0:1"] = { item = A, count = 10 }, ["0:3"] = { item = C, count = 7 }, ["0:4"] = { item = D, count = 9 },
			["6:1"] = { item = A, count = 5 }, ["6:2"] = { item = B, count = 20 } } }
	for k, v in pairs(o or {}) do W[k] = v end
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), Print = function() end, state = {},
		Get = function() return true end, Store = { version = 1, BankOpen = function() return W.bankOpen end } }
	ns.Stage = { Open = function() return W.bankOpen end }
	local f, why = loadfile(ADDON_ROOT .. "/Modules/StageMover.lua")
	if not f then error("not there yet: Modules/StageMover.lua (" .. tostring(why) .. ")", 0) end
	f("DaylightRecipes", ns)
	W.M = ns.StageMover
	T.eq(W.M.Running() and true or false, false, "(not running yet)")
	return W
end
local function Start(moves)
	return W.M.Start(PlanOf(moves or Moves()), function(r) W.results[#W.results + 1] = r end, function(done, all) W.steps[#W.steps + 1] = { done, all } end)
end
local function CloseBank()
	W.bankOpen = false
	-- (What was on its way doesn't arrive.)
	local f = W.flight
	if f then
		f.dropped, W.flight, f.from.locked = true, nil, nil
		if f.to then f.to.locked = nil end
	end
	Tell("BANKFRAME_CLOSED")
	Tell("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
end
local function Fight()
	W.combat = true
	Tell("PLAYER_REGEN_DISABLED")
end
local EVERY = { "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYERBANKSLOTS_CHANGED", "CURSOR_CHANGED", "PLAYER_REGEN_ENABLED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
	"PLAYER_REGEN_DISABLED" }

-- What every ending has in common. want: the reason (nil: done as planned).
local function Ended(want, totals)
	T.eq(#W.bad, 0, "nothing forbidden was done: " .. table.concat(W.bad, ", "))
	T.eq(#W.results, 1, "told once that it is over")
	local r = W.results[1]
	T.eq(r.ok and true or false, want == nil, "ok")
	T.eq(r.why, want, "why")
	T.eq(W.playersPutBack, nil, "the player's own item wasn't put back")
	T.eq(W.M.Running() and true or false, false, "not running any more")
	T.ok(W.cursor == nil or W.cursor.player, "nothing of the bags or the bank on the cursor")
	T.eq(Listening(), "", "no event stays registered")
	T.eq(r.all, W.all or 4, "all")
	T.ok(r.done <= #W.landed, "no more moves counted than landed: " .. tostring(r.done) .. " of " .. #W.landed)
	local landed = { withdraw = {}, deposit = {} }
	for _, l in ipairs(W.landed) do landed[l.kind][l.item] = (landed[l.kind][l.item] or 0) + l.count end
	for kind, items in pairs(landed) do
		for item, n in pairs(r.moved[kind]) do T.ok(n <= (items[item] or 0), kind .. " " .. item .. ": no more said than moved") end
	end
	T.eq(Totals(), totals or "15 20 7 9", "nothing lost")
	-- Afterward: every event, and five minutes. Nothing may answer.
	local steps, before = #W.steps, W.pickups
	W.over, W.bankOpen, W.combat = true, true, false
	for _, e in ipairs(EVERY) do Tell(e, 0, 1) end
	Play(300)
	for _, e in ipairs(EVERY) do Tell(e, 0, 1) end
	T.eq(W.pickups, before, "no pickup afterward")
	T.eq(#W.results, 1, "not told a second time")
	T.eq(#W.steps, steps, "no step afterward")
	T.eq(#W.bad, 0, "nothing afterward: " .. table.concat(W.bad, ", "))
	T.eq(Listening(), "", "and still no event")
	return r
end

-- ---- the cases ---------------------------------------------------------------------------------------------------------------------

-- FAULT: the next move sent without waiting; another bag event taken for the answer; what was planned said instead of what moved.
T.case("M1 a normal run: every move, one at a time, at any pace, also with other bag events in between", function()
	for _, lag in ipairs({ 0.05, 0.3, 0.9 }) do
		for _, noise in ipairs({ false, true }) do
			World{ lag = lag }
			if noise then
				for i = 1, 60 do Later(i * 0.07, function()
					Tell("BAG_UPDATE", 0)
					Tell("BAG_UPDATE_DELAYED")
					Tell("ITEM_LOCK_CHANGED", 0, 9)
				end) end
			end
			Start()
			T.eq(W.M.Running() and true or false, true, "running")
			Play(120)
			local r = Ended(nil)
			T.eq(r.done, 4, "4 done")
			T.eq(#W.landed, 4, "4 landed")
			T.eq((r.moved.withdraw[A] or 0) .. " " .. (r.moved.withdraw[B] or 0) .. " " .. (r.moved.deposit[C] or 0) .. " " .. (r.moved.deposit[D] or 0), "5 20 7 9", "moved")
			T.eq(At(0, 1).count, 15, "merged in the bags")
			T.eq(At(0, 2).item, B, "in the empty slot")
			T.eq(At(6, 3).item .. " " .. At(6, 1).item, C .. " " .. D, "deposited, the last into the slot the first emptied")
			local last = 0
			for i, s in ipairs(W.steps) do
				T.ok(s[1] >= last and s[1] <= 4 and s[2] == 4, "step " .. i .. ": " .. tostring(s[1]) .. " of " .. tostring(s[2]))
				last = s[1]
			end
			T.eq(last, 4, "the last step says 4 of 4")
		end
	end
end)

-- FAULT: BANKFRAME_CLOSED not heard; or the next move sent on the timer after it.
T.case("M2 the bank closes: before the first move, with one on its way, and between two", function()
	World{ bankOpen = false }
	Start()
	Play(60)
	Ended("bankClosed")
	T.eq(W.pickups, 0, "closed at the start: nothing picked up")
	World()
	Start()
	Play(0.1)
	CloseBank()
	Play(60)
	T.eq(Ended("bankClosed").done, 0, "the one on its way didn't arrive")
	World()
	W.onLand = function(n) if n == 2 then Later(0, CloseBank) end end
	Start()
	Play(60)
	T.ok(#W.landed < 4, "stopped on the way")
	Ended("bankClosed")
end)

-- FAULT: only InCombatLockdown at the start asked.
T.case("M3 a fight: at the start, with a move on its way, and as one lands", function()
	World{ combat = true }
	Start()
	Play(60)
	Ended("combat")
	T.eq(W.pickups, 0, "in a fight at the start: nothing picked up")
	World()
	Start()
	Play(0.1)
	Fight()
	Play(60)
	T.eq(#W.landed, 1, "what was on its way lands, nothing after it")
	Ended("combat")
	World()
	W.onLand = function(n) if n == 2 then Fight() end end
	Start()
	Play(60)
	T.eq(#W.landed, 2, "two landed")
	Ended("combat")
end)

-- FAULT: the first PickupContainerItem puts down what the player holds.
T.case("M4 the cursor is busy: an item or money, at the start and between two moves", function()
	for _, held in ipairs({ { player = true, item = 777, bag = 1, slot = 1 }, { player = true, money = 500 } }) do
		World{ cursor = held }
		Start()
		Play(60)
		Ended("cursor")
		T.eq(W.pickups, 0, "nothing picked up")
		T.eq(W.cursor, held, "what the player holds is still held")
		World()
		W.onLand = function(n) if n == 1 then W.cursor = held end end
		Start()
		Play(60)
		T.eq(#W.landed, 1, "one landed, then the player took something")
		Ended("cursor")
		T.eq(W.cursor, held, "and still holds it")
	end
end)

-- FAULT: the source checked by its item alone; the target not checked at all.
T.case("M5 a slot isn't as planned: it stops, and never swaps or takes something else", function()
	local function Case(what, totals, before, change)
		World()
		if before then change() else W.onLand = function(n) if n == 1 then change() end end end
		Start()
		Play(60)
		T.eq(#W.landed, before and 0 or 1, what .. ": landed")
		T.eq(Ended("changed", totals).done, before and 0 or 1, what .. ": counted")
	end
	Case("another item in the source", "15 0 7 9", false, function() W.slots["6:2"] = { item = E, count = 20 } end)
	Case("another count in the source", "15 13 7 9", false, function() W.slots["6:2"].count = 13 end)
	Case("the source is empty", "15 0 7 9", false, function() W.slots["6:2"] = nil end)
	Case("something in the empty slot", nil, false, function() W.slots["0:2"] = { item = E, count = 1 } end)
	Case("the same item in the empty slot", "15 21 7 9", false, function() W.slots["0:2"] = { item = B, count = 1 } end)
	Case("another count in the merge's slot", "21 20 7 9", true, function() W.slots["0:1"].count = 16 end)
	Case("the merge's slot is empty", "5 20 7 9", true, function() W.slots["0:1"] = nil end)
end)

-- FAULT: isLocked not looked at.
T.case("M6 a locked slot is never taken from or put on, and a lock that stays ends it", function()
	for what, key in pairs({ source = "6:2", ["merge's slot"] = "0:1" }) do
		World()
		W.slots[key].locked = true
		Start()
		Play(120)
		T.eq(#W.landed, key == "6:2" and 1 or 0, "the " .. what .. ": what came before it landed")
		Ended("timeout")
	end
end)

-- FAULT: no timer behind a move; or a timer that starts itself again and again.
T.case("M7 a move never lands: it ends by one bounded timer, and an answer after that changes nothing", function()
	World{ lag = false }
	Start()
	Play(120)
	T.ok(W.made <= 3, "no polling: " .. W.made .. " timers for one move")
	T.eq(W.pickups, 2, "one move tried, once")
	local late = W.flight
	T.ok(late, "(it is still on its way)")
	-- (The answer comes among the events and minutes that Ended plays.)
	Later(10, function() Land(late) end)
	T.eq(Ended("timeout").done, 0, "none counted")
	T.eq(#W.landed, 1, "(the late answer came)")
	T.eq(#W.results, 1, "and nothing was said again")
end)

-- FAULT: Stop only marks it; or it leaves its timer and events.
T.case("M8 stopped by a press: with a move on its way, and with nothing running", function()
	World()
	Start()
	Play(0.1)
	W.M.Stop("stopped")
	Play(60)
	T.ok(#W.landed <= 1, "nothing after the one on its way")
	Ended("stopped")
	World()
	W.M.Stop("stopped")
	Play(60)
	T.eq(#W.results .. " " .. W.pickups .. " " .. Listening(), "0 0 ", "nothing running: nothing happens")
end)

-- FAULT: ClearCursor only on the good way out.
T.case("M9 the client puts nothing down, or takes nothing: the cursor is empty at the end", function()
	World{ puts = false }
	Start()
	Play(120)
	T.eq(#W.landed, 0, "nothing moved")
	Ended("timeout")
	T.ok(At(6, 1) and not At(6, 1).locked, "back in its slot")
	World{ takes = false }
	Start()
	Play(120)
	T.eq(#W.landed, 0, "nothing moved")
	Ended("timeout")
end)

-- FAULT: something of the last run left in the module.
T.case("M10 after a stop, a fresh plan runs to its end", function()
	World()
	Start()
	Play(0.1)
	W.M.Stop("stopped")
	Play(60)
	T.eq(#W.results, 1, "the first is over")
	local left = {}
	for _, m in ipairs(Moves()) do
		local s = At(m.fromBag, m.fromSlot)
		if s and s.item == m.item then left[#left + 1] = m end
	end
	W.results, W.steps, W.landed, W.all = {}, {}, {}, #left
	T.ok(#left >= 3, "(moves left)")
	Start(left)
	Play(60)
	T.eq(Ended(nil).done, #left, "all of the second")
end)

-- FAULT: the second Start takes the first one's plan or its listeners away.
T.case("M11 a Start while one runs: false, and the first goes on as if nothing was", function()
	World()
	Start()
	Play(0.1)
	local pickups, other = W.pickups, 0
	local function Other() other = other + 1 end
	T.eq(W.M.Start(PlanOf({ Moves()[4] }), Other, Other), false, "refused")
	T.eq(W.pickups, pickups, "nothing picked up for it")
	T.eq(W.M.Running() and true or false, true, "still running")
	Play(60)
	T.eq(Ended(nil).done, 4, "the first, all of it")
	T.eq(other, 0, "the second's listeners are never called")
end)

-- FAULT: an empty plan waits for a move that never comes.
T.case("M12 an empty plan ends at once, well", function()
	World{ all = 0 }
	Start({})
	Play(0)
	T.eq(#W.results, 1, "over at once")
	T.eq(Ended(nil).done, 0, "none done")
	T.eq(W.pickups, 0, "nothing picked up")
end)

-- FAULT: ClearCursor on every way out, whoever's item it is.
T.case("M13 the player took an item with a move on its way, then it ends: the player still holds it", function()
	for why, End in pairs({ stopped = function() W.M.Stop("stopped") end, bankClosed = CloseBank, combat = Fight }) do
		local held = { player = true, item = 777, bag = 1, slot = 1 }
		World()
		Start()
		Play(0.1)
		T.eq(W.cursor, nil, "(the move is on its way)")
		W.cursor = held
		End()
		Play(60)
		Ended(why)
		T.eq(W.cursor, held, why .. ": still on the cursor")
	end
end)

-- FAULT: our stack cleared on the next frame, or left on the cursor until the timeout; a good drop taken for a refused one, or
-- counted twice; the check of a good drop still acting on the next move; whatever is on the cursor then cleared.
local function M14(New)     -- (New: World, with when ClearCursor's events come)
	New{ puts = false }
	Start()
	Play(0)
	T.eq(W.pickups, 2, "(picked up, and the drop tried)")
	T.ok(W.cursor, "the next frame: not cleared yet")
	-- (0.4375 and 0.0625: exact in binary, so the half second is met to the point.)
	Play(0.4375)
	Tell("BAG_UPDATE", 0)
	Tell("ITEM_LOCK_CHANGED", 0, 9)
	T.ok(W.cursor, "before half a second: not cleared yet, whatever events come")
	T.eq(#W.results, 0, "and not over")
	Play(0.0625)
	T.eq(W.cursor, nil, "at half a second: nothing on the cursor")
	T.ok(At(6, 1) and not At(6, 1).locked, "back in its slot")
	T.eq(#W.results, 1, "and it is over, the 5 seconds not waited for")
	T.eq(Ended("timeout").done, 0, "none counted")
	-- (A good drop that the cursor gives up late: before it lands at 0.3, and after.)
	for _, gives in ipairs({ 0.1, 0.4 }) do
		New{ gives = gives }
		Start()
		Play(0.35)
		if gives < 0.3 then T.eq(W.pickups, 4, "landed and off the cursor: the next move is made, the check not waited for") end
		Play(60)
		local r = Ended(nil)
		T.eq(r.done .. " " .. #W.landed, "4 4", "given up after " .. gives .. ": all go on, each counted once")
		T.eq((r.moved.withdraw[A] or 0) .. " " .. (r.moved.withdraw[B] or 0) .. " " .. (r.moved.deposit[C] or 0) .. " " .. (r.moved.deposit[D] or 0), "5 20 7 9",
			"given up after " .. gives .. ": moved")
	end
	-- (It lands at 0.3, but the cursor lets go only after the check, or never. FAULT: counted as over ("timeout"), or counted
	-- and left on the cursor, where the next move finds it.)
	for what, gives in pairs({ ["at 0.6"] = 0.6, never = 1e9 }) do
		New{ gives = gives }
		Start()
		Play(0.4375)
		Tell("BAG_UPDATE", 0)
		T.eq(#W.landed .. " " .. W.pickups .. " " .. W.cleared, "1 2 0", "let go " .. what .. ", before the check: landed, not cleared, no next move")
		T.ok(W.cursor, "let go " .. what .. ": (still on the cursor)")
		Play(0.0625)
		Play(0.03)
		T.eq(W.cleared, 1, "let go " .. what .. ", at the check: cleared")
		T.eq(#W.steps, 1, "let go " .. what .. ": counted")
		T.eq(#W.results .. " " .. W.pickups, "0 4", "let go " .. what .. ": not over, the next move is made")
		Play(60)
		local r = Ended(nil)
		T.eq(r.done .. " " .. #W.landed .. " " .. #W.steps .. " " .. W.cleared, "4 4 4 4", "let go " .. what .. ": to its end, each counted and cleared once")
		T.eq((r.moved.withdraw[A] or 0) .. " " .. (r.moved.withdraw[B] or 0) .. " " .. (r.moved.deposit[C] or 0) .. " " .. (r.moved.deposit[D] or 0), "5 20 7 9",
			"let go " .. what .. ": moved")
	end
	-- (The first drop is good and lands at 0.3, the second, made then, is refused: only its own check, at 0.8, may act.)
	New{ gives = 0.1 }
	W.onLand = function(n) if n == 1 then W.puts = false end end
	Start()
	Play(0.55)
	T.eq(#W.landed .. " " .. W.pickups, "1 4", "(one landed, the second drop tried)")
	T.ok(W.cursor, "the good drop's check is off: it doesn't clear the second's stack")
	Play(0.2)
	T.ok(W.cursor, "not half a second after the second drop yet")
	T.eq(#W.results, 0, "and not over")
	Play(0.1)
	T.eq(W.cursor, nil, "half a second after the second drop: nothing on the cursor")
	T.eq(#W.results, 1, "and it is over")
	T.eq(Ended("timeout").done, 1, "one counted")
	-- (Our stack went back and the player took one before the check: another item, or the same one from another slot.)
	for _, item in ipairs({ 777, A }) do
		local held = { player = true, item = item, bag = 1, slot = 1 }
		New{ puts = false }
		Start()
		ClearCursor()
		W.cursor = held
		Play(0.4)
		T.eq(W.cursor, held, item .. ": still held before the check")
		Play(0.2)
		T.eq(W.cursor, held, item .. ": and after it")
		Play(60)
		Ended("timeout")
		T.eq(W.cursor, held, item .. ": and at the end")
	end
end
for _, inside in ipairs({ false, true }) do
	T.case("M14 a refused drop: our stack is off the cursor half a second after it, the player's own item never is (ClearCursor's events "
		.. (inside and "inside the call)" or "a frame later)"), function()
		M14(function(o)
			o.inside = inside
			return World(o)
		end)
	end)
end

-- By the contract a closed bank can't be read: a move that landed just before the bank closed, with no event yet, isn't counted,
-- in either direction. At a stop or a fight it is.
-- FAULT: a landed move counted and its stack then left on the cursor; one not counted at a stop or a fight; one counted unseen at
-- a bank close; ClearCursor without a look at whose item it is.
T.case("M15 stopped, the bank closed or a fight before the check, a refused or a landed drop still on the cursor", function()
	local all, ends = Moves(), { stopped = function() W.M.Stop("stopped") end, bankClosed = CloseBank, combat = Fight }
	local function One(why, kind, moves, landed, item, inside)
		World{ puts = landed, lag = 0.1, gives = landed and 1e9 or nil, all = 2, quiet = why == "bankClosed", inside = inside }
		Start(moves)
		Play(0.2)
		T.ok(W.cursor and not W.cursor.player, "(our stack is on the cursor)")
		T.eq(#W.landed .. " " .. #W.results, (landed and 1 or 0) .. " 0", "(landed or not, still running)")
		local held
		if item then
			held = { player = true, item = item, bag = 1, slot = 1 }
			if not landed then ClearCursor() end
			W.cursor = held
		end
		ends[why]()
		T.eq(W.cursor, held, "the cursor at once")
		Play(60)
		local r = Ended(why)
		local counted = landed and why ~= "bankClosed"
		T.eq(r.done, counted and 1 or 0, "counted")
		T.eq(r.moved[kind][moves[1].item] or 0, counted and moves[1].count or 0, "moved")
		T.eq(W.cursor, held, "the cursor at the end")
	end
	-- (Every combination is played, whatever fails before it: one run shows them all.)
	local played, failed = 0, {}
	for _, why in ipairs({ "stopped", "bankClosed", "combat" }) do
		for _, kind in ipairs({ "withdraw", "deposit" }) do
			local moves = kind == "withdraw" and { all[1], all[2] } or { all[3], all[2] }
			for _, landed in ipairs({ false, true }) do
				-- (false: our stack stays there. Else the player has taken an item instead: another, or the same from another slot.)
				for _, item in ipairs({ false, 777, moves[1].item }) do
					for _, inside in ipairs({ false, true }) do
						played = played + 1
						local ok, err = pcall(One, why, kind, moves, landed, item, inside)
						if ok and #ERRORS > 0 then ok, err = false, "an error reached the error handler: " .. ERRORS[1] end
						ERRORS = {}
						if not ok then
							failed[#failed + 1] = ("%s, a %s, %s, the player's item: %s, ClearCursor's events %s: %s"):format(why, kind, landed and "landed" or "refused",
								tostring(item), inside and "inside the call" or "a frame later", tostring(err))
						end
					end
				end
			end
		end
	end
	T.eq(played, 72, "(every combination played)")
	T.eq(#failed, 0, "of " .. played .. " combinations: " .. table.concat(failed, " | "))
end)

return T.done()
