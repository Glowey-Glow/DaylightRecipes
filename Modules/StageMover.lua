-- Stage Materials, the moves: carries out a plan of StagePlan.lua, one whole stack at a time, each looked at before and
-- after (CLAUDE_TEAM/STAGE_MATERIALS.md, decisions 5 and 6). Every move is C_Container.PickupContainerItem on the stack's
-- slot, then on the target's, in one go: nothing is ever used, split or destroyed.
--
--   StageMover.Start(plan, onDone, onStep)   true when it began (the first move is made at once). False, and nothing changes:
--                             one is running, or it is no plan. A plan with no moves is over at once: ok, all = 0.
--                             onStep(done, all) after each move that landed; onDone(result), once: { ok, why, moved = {
--                             withdraw, deposit = { [item] = units } }, done, all }, why = nil or "bankClosed", "combat",
--                             "cursor" (something was on it), "changed" (a slot isn't as planned any more), "timeout" (a move
--                             didn't land, its drop was refused, a slot stayed locked, or the stack couldn't be picked up),
--                             "stopped", or the word given to Stop
--   StageMover.Stop(why, after)   ends it ("stopped" when not said). What moved stays moved. after: a move under way lands
--                             first and counts (it was the last one: ok; it doesn't land: "timeout")
--   StageMover.Running()
--
-- What the calls do, from Blizzard's own Forever code (1.60.1.71542): the item is on the cursor right after the first call
-- (Blizzard_FrameXML/Mainline/EquipmentManager.lua:97-101), the second puts it into a bank slot (:204;
-- BankFrameTemplates.lua:253, 441), ClearCursor sends it back. What the cursor holds right after a refused second call is in
-- none of its files, nor in the API documentation: Try looks half a second later. The bank's tabs tell of a change by BAG_UPDATE and
-- ITEM_LOCK_CHANGED (BankFrameTemplates.lua:622-629). SpellIsTargeting is not in the API documentation: used by
-- SecureTemplates.lua:183.
-- luacheck: read globals GetCursorInfo CursorHasItem ClearCursor SpellIsTargeting
local _, ns = ...
if not ns.ok then return end

local StageMover = {}
ns.StageMover = StageMover

StageMover.TIMEOUT = 5      -- seconds a move may take to land, and before it a locked slot to open
StageMover.DROP_CHECK = 0.5 -- seconds after a drop until its stack, still on the cursor, goes back

local EVENTS = { "BAG_UPDATE", "ITEM_LOCK_CHANGED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED" }

local frame
-- The run: { plan, onDone, onStep, moved, done, all, at (the move's place), move, busy (inside the two calls), halt (why it
-- has to end, heard while busy), last (why it ends once the move landed), held (its stack may be on the cursor), sent (dropped, not landed yet), waits (a slot of
-- the move is locked: tried again when it opens), waitAt (the move whose wait has its timer),
-- look (the timer of the look at the cursor after a drop) }
local run

local function Call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function Listen(on)
	for _, e in ipairs(EVENTS) do pcall(on and frame.RegisterEvent or frame.UnregisterEvent, frame, e) end
end

-- ---------------------------------------------------------------------------------------------
-- What is so now
-- ---------------------------------------------------------------------------------------------

local function BankOpen()
	local S, B, kind = ns.Store, C_Bank, Enum and Enum.BankType and Enum.BankType.Character
	if not (S and S.BankOpen and S.BankOpen()) then return false end
	return not (B and B.CanViewBank and kind) or B.CanViewBank(kind) == true
end

local function CursorBusy()
	return GetCursorInfo() ~= nil or CursorHasItem() or (SpellIsTargeting ~= nil and SpellIsTargeting()) or false
end

-- Whether the cursor holds the stack move `m` picked up: that item, from that slot.
local function Holds(m)
	local kind, item = GetCursorInfo()
	if kind ~= "item" or item ~= m.item then return false end
	local at = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
	if type(at) ~= "table" or at.bagID == nil or at.slotIndex == nil then return true end
	return at.bagID == m.fromBag and at.slotIndex == m.fromSlot
end

local function Info(bag, slot)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	return type(info) == "table" and info.itemID and info or nil
end

-- Whether a slot holds just that, unlocked (count 0: whether it is there and empty). locked: locked will do too.
local function Is(bag, slot, item, count, locked)
	local info, C = Info(bag, slot), C_Container
	if info then return info.itemID == item and (info.stackCount or 1) == count and (locked or not info.isLocked) end
	return count == 0 and not (C.GetContainerItemID and C.GetContainerItemID(bag, slot))
		and slot <= (C.GetContainerNumSlots(bag) or 0)
end

local function TargetReady(m) return Is(m.toBag, m.toSlot, m.item, m.toCount or 0) end

-- Whether the stack is where it was to go, and its slot let go of it. Never at a closed bank: one of the two is in it, and a
-- slot that can't be read proves nothing.
local function Landed(m)
	if not BankOpen() or not Is(m.toBag, m.toSlot, m.item, (m.toCount or 0) + m.count) then return false end
	local from = Info(m.fromBag, m.fromSlot)
	if not from then return Is(m.fromBag, m.fromSlot, m.item, 0) end
	return not (from.isLocked or (from.itemID == m.item and (from.stackCount or m.count) == m.count))
end

-- Why move `m` can't be made now, or nil. "locked": both slots are as planned, but one is locked.
local function Refused(m)
	if not BankOpen() then return "bankClosed" end
	if InCombatLockdown() then return "combat" end
	if CursorBusy() then return "cursor" end
	if Is(m.fromBag, m.fromSlot, m.item, m.count) and TargetReady(m) then return nil end
	local planned = Is(m.fromBag, m.fromSlot, m.item, m.count, true) and Is(m.toBag, m.toSlot, m.item, m.toCount or 0, true)
	return planned and "locked" or "changed"
end

-- ---------------------------------------------------------------------------------------------
-- The run
-- ---------------------------------------------------------------------------------------------

local function DropLook(r)
	if r.look then r.look:Cancel() end
	r.look = nil
end

local function Count(r)
	DropLook(r)
	local m = r.move
	local moved = r.moved[m.kind]
	moved[m.item] = (moved[m.item] or 0) + m.count
	r.done, r.sent = r.done + 1, false
end

-- Takes the move's own stack off the cursor, also after it was counted; anything else there is the player's. (sent is false
-- by then: an event out of ClearCursor counts nothing and ends nothing.)
local function PutBack(r)
	local ours = r.held and Holds(r.move)
	r.held = false
	if ours then ClearCursor() end
end

-- (Ended with a move under way: counted when it landed, but not at a bank close, which Store may hear after this file.)
local function Finish(why)
	local r = run
	if not r then return end
	DropLook(r)
	if r.sent and why ~= "bankClosed" and Landed(r.move) then Count(r) end
	r.sent = false
	PutBack(r)
	run = nil
	Listen(false)
	Call(r.onDone, { ok = why == nil, why = why, moved = r.moved, done = r.done, all = r.all })
end

local Step, Try

-- The move under way, looked at after an event: once it landed, the next one on the next frame. One that waits for a lock
-- is tried on the next frame once it is gone (or something else is in the way). due: a look's time is up, so a move both
-- slots show counts with its stack still on the cursor too, and that is cleared.
local function Check(due)
	local r = run
	if r and r.waits and Refused(r.move) ~= "locked" then
		r.waits = false
		C_Timer.After(0, function() if run == r then Try() end end)
		return
	end
	if not (r and r.sent) then return end
	if r.held and not Holds(r.move) then r.held = false end
	if (r.held and not due) or not Landed(r.move) then return end
	Count(r)
	PutBack(r)
	if run ~= r then return end
	Call(r.onStep, r.done, r.all)
	if run ~= r then return end
	if r.at >= r.all then return Finish() end
	if r.last then return Finish(r.last) end
	C_Timer.After(0, function() if run == r then Step() end end)
end

function Step()
	run.at = run.at + 1
	run.move = run.plan.moves[run.at]
	Try()
end

-- Makes the move, or waits for a locked slot: one timer for all of a move's waiting.
function Try()
	local r = run
	local m, at = r.move, r.at
	local why = Refused(m)
	if why == "locked" then
		r.waits = true
		if r.waitAt == at then return end
		r.waitAt = at
		C_Timer.After(StageMover.TIMEOUT, function()
			if run == r and r.waitAt == at then Finish("timeout") end
		end)
		return
	end
	if why then return Finish(why) end
	r.busy = true
	Call(C_Container.PickupContainerItem, m.fromBag, m.fromSlot)
	r.held = Holds(m)
	-- (The bank can close, or a fight start, inside the call: looked at again before the drop.)
	if r.halt or not BankOpen() then
		why = r.halt or "bankClosed"
	elseif not r.held then
		why = CursorBusy() and "cursor" or "timeout"
	elseif not TargetReady(m) then
		why = "changed"
	else
		r.sent, r.waitAt = true, nil
		Call(C_Container.PickupContainerItem, m.toBag, m.toSlot)
		why = r.halt
	end
	r.busy = false
	if why then return Finish(why) end
	-- (One look when the time is up: not landed, it is over. held: only when its stack is still on the cursor.)
	local function Look(held)
		if run ~= r or r.at ~= at or not r.sent then return end
		Check(true)
		if run == r and r.at == at and r.sent and (r.held or not held) then Finish("timeout") end
	end
	C_Timer.After(StageMover.TIMEOUT, function() Look() end)
	Check()
	-- (Still on the cursor: refused, or not taken off it yet; no call tells which. Looked at once more after DROP_CHECK,
	-- then it goes back. Nothing else starts until then, unless the move lands: that cancels the look.)
	if run == r and r.at == at and r.sent and r.held then
		r.look = C_Timer.NewTimer(StageMover.DROP_CHECK, function() Look(true) end)
	end
end

function StageMover.Running() return run ~= nil end

function StageMover.Stop(why, after)
	if not run then return end
	if after and (run.busy or run.sent) then
		run.last = why or "stopped"
	elseif run.busy then
		run.halt = run.halt or why or "stopped"
	else
		Finish(why or "stopped")
	end
end

function StageMover.Start(plan, onDone, onStep)
	local moves = type(plan) == "table" and plan.moves
	if run or type(moves) ~= "table" then return false end
	if not moves[1] then
		Call(onDone, { ok = true, moved = { withdraw = {}, deposit = {} }, done = 0, all = 0 })
		return true
	end
	run = { plan = plan, onDone = onDone, onStep = onStep, moved = { withdraw = {}, deposit = {} }, done = 0, all = #moves, at = 0 }
	if not frame then
		frame = CreateFrame("Frame")
		frame:SetScript("OnEvent", function(_, event)
			if not run then return end
			if event == "BANKFRAME_CLOSED" then
				StageMover.Stop("bankClosed")
			elseif event == "PLAYER_REGEN_DISABLED" then
				StageMover.Stop("combat")
			elseif not run.busy then
				Check()
			end
		end)
	end
	Listen(true)
	Step()
	return true
end
