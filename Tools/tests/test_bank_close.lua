-- The bank closed right after something was moved (audit 2026-12-26, ruling 1): what is counted and what the buy list asks
-- for. Store.lua read the bank half a second after the last event and not at all once it was closed, so a stack taken out
-- was in the bags and still in the bank (too little on the buy list), one put in was in neither (too much).
-- Real: Store.lua, Queue.lua, Shop.lua, Calc.lua, StagePlan.lua, StageMover.lua, Stage.lua. The test's own: the bags, the
-- bank's tabs, the cursor.
-- WHAT THIS CAN'T SHOW: the live client's order of events at the bank, and when its slots stop being readable.
-- luacheck: no global
dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")   -- (the game facts Store.lua's rules key is made of)
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end

local ns = NS
local CLOTH, SHIRT, JUNK, OTHER = 2589, 4344, 2934, 4345
local SEW, SCRAP = 3915, 3916
ns.Recipes = {
	[SEW] = { 197, { 1, 10, 20, 30 }, { CLOTH, 10 }, { SHIRT, 1 } },
	[SCRAP] = { 197, { 1, 10, 20, 30 }, { JUNK, 1 }, { OTHER, 1 } },
}
ns.Ask = function() return nil end
ns.Faction = function() return "H" end
ns.state = { line = 197 }

-- ---- the bags, the bank and the cursor --------------------------------------------------------------------------------
local BANK, BANK2, SHARED = 6, 7, 15
local W = { slots = {}, size = {}, open = false, looks = {}, closedLooks = 0 }
local function Key(bag, slot) return bag .. ":" .. slot end
local function Size(bag)
	if bag >= BANK and not W.open then return 0 end
	return W.size[bag] or 0
end
local function At(bag, slot) return slot <= Size(bag) and W.slots[Key(bag, slot)] or nil end
local function Look(bag) if bag >= BANK and not W.open then W.closedLooks = W.closedLooks + 1 end end
local function Free(bag)
	local out = {}
	for slot = 1, Size(bag) do if not At(bag, slot) then out[#out + 1] = slot end end
	return out
end
C_Container = {
	GetContainerNumSlots = function(bag) Look(bag) return Size(bag) end,
	GetContainerItemInfo = function(bag, slot)
		Look(bag)
		W.looks[Key(bag, slot)] = (W.looks[Key(bag, slot)] or 0) + 1
		if bag == W.broken then error("bag " .. bag .. " can't be read") end
		local s = At(bag, slot)
		return s and { itemID = s.item, stackCount = s.count, isLocked = s.locked == true, hyperlink = "|Hitem:" .. s.item .. "|h",
			iconFileID = 1, quality = 1, isBound = false, hasNoValue = false } or nil
	end,
	GetContainerItemID = function(bag, slot) local s = At(bag, slot) return s and s.item end,
	GetContainerItemQuestInfo = function() return { isQuestItem = false, isActive = false } end,
	GetContainerNumFreeSlots = function(bag) return #Free(bag), 0 end,
	GetContainerFreeSlots = Free,
}
Enum.BankType = { Character = 0, Guild = 1, Account = 2 }
Enum.BagIndex = { Keyring = -1, Backpack = 0, ReagentBag = 5, CharacterBankTab_1 = 6, AccountBankTab_1 = 15 }
C_Bank = { CanViewBank = function() return W.open end,
	FetchPurchasedBankTabIDs = function(kind)
		if not W.open then return {} end
		if kind == 0 then return { BANK, BANK2 } end
		return kind == 2 and W.account and { SHARED } or {}
	end }

for _, file in ipairs({ "Store.lua", "Queue.lua" }) do
	assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", ns)
end
local Store, Queue, Shop = ns.Store, ns.Queue, ns.Shop

-- ---- what a player does -------------------------------------------------------------------------------------------------
local function OpenBank()
	W.open = true
	Fire("BANKFRAME_OPENED")
end
local function CloseBank()
	W.open = false
	Fire("BANKFRAME_CLOSED")
end
local function Changed(bankToo)
	Fire("BAG_UPDATE", 0)
	Fire("BAG_UPDATE_DELAYED")
	if bankToo then Fire("PLAYERBANKSLOTS_CHANGED", 1) end
end
local function Put(bag, slot, item, count) W.slots[Key(bag, slot)] = item and { item = item, count = count } or nil end
local function Move(bag, slot, toBag, toSlot)
	W.slots[Key(toBag, toSlot)], W.slots[Key(bag, slot)] = W.slots[Key(bag, slot)], nil
end
-- (Three shirts are queued: 30 cloth.) stock: { bag, slot, item, count }, ... ; read with the bank open, once each.
local function Start(stock, account)
	if W.open then CloseBank() end
	T.run(20)
	DaylightRecipesDB = { version = 2, account = {}, chars = {}, prices = {}, vendors = {} }
	W.slots, W.account, W.broken = {}, account, nil
	W.size = { [0] = 8, [BANK] = 8, [BANK2] = 8, [SHARED] = 8 }
	for _, s in ipairs(stock) do Put(s[1], s[2], s[3], s[4]) end
	Queue.Add(SEW, 3)
	Changed()
	T.run(2)
	OpenBank()
	T.run(2)
	W.looks, W.closedLooks = {}, 0
end
local function Counts(item)
	local n = Store.Count(item or CLOTH, true)
	return n.bags .. " in the bags, " .. n.bank .. " in the bank"
end
local function ToBuy()
	for _, row in ipairs((Shop.List())) do if row.itemID == CLOTH then return row.buy end end
	return 0
end

-- ---- closed a moment after --------------------------------------------------------------------------------------------
T.case("10 taken out, the bank closed 0.1 s later", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	T.eq(Counts() .. ", " .. ToBuy() .. " to buy", "0 in the bags, 10 in the bank, 20 to buy", "(before)")
	Move(BANK, 1, 0, 1)
	Changed(true)
	T.run(0.1)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "10 in the bags, 0 in the bank", "10 taken out: counted once")
	T.eq(ToBuy(), 20, "10 taken out: still 20 to buy")
	T.eq(W.closedLooks, 0, "no slot of the bank asked for once it was closed")
end)

T.case("10 put in, the bank closed 0.1 s later", function()
	Start({ { 0, 1, CLOTH, 10 } })
	T.eq(Counts() .. ", " .. ToBuy() .. " to buy", "10 in the bags, 0 in the bank, 20 to buy", "(before)")
	Move(0, 1, BANK, 1)
	Changed(true)
	T.run(0.1)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "0 in the bags, 10 in the bank", "10 put in: counted once")
	T.eq(ToBuy(), 20, "10 put in: still 20 to buy")
end)

T.case("taken out before the bank's first read, and closed", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	CloseBank()
	T.run(5)
	OpenBank()
	T.run(0.05)
	Move(BANK, 1, 0, 1)
	Changed(true)
	T.run(0.05)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "10 in the bags, 0 in the bank", "a quick visit: counted once")
end)

T.case("with the bank still open: both counts on the next frame", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	Move(BANK, 1, 0, 1)
	Changed(true)
	T.run(0.05)
	T.eq(Counts(), "10 in the bags, 0 in the bank", "the next frame: both counts are right")
end)

T.case("PLAYERBANKSLOTS_CHANGED alone: the bags are read with the bank", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	Move(BANK, 1, 0, 1)
	Fire("PLAYERBANKSLOTS_CHANGED", 1)
	T.run(2)
	T.eq(Counts(), "10 in the bags, 0 in the bank", "the bank's own event: neither count is ahead of the other")
	T.eq(ToBuy(), 20, "the bank's own event: still 20 to buy")
end)

-- ---- what must not change -----------------------------------------------------------------------------------------------
T.case("several events in a frame: one read", function()
	Start({ { BANK, 1, CLOTH, 10 }, { 0, 1, JUNK, 5 } })
	for _ = 1, 4 do Changed(true) end
	T.run(3)
	T.eq(W.looks[Key(0, 1)], 1, "a bag's slot, looked at")
	T.eq(W.looks[Key(BANK, 1)], 1, "a bank's slot, looked at")
end)

T.case("an unread bank is never saved as an empty one", function()
	Start({ { BANK, 1, CLOTH, 10 }, { SHARED, 1, JUNK, 7 } }, true)
	T.eq(Counts() .. "; " .. Counts(JUNK), "0 in the bags, 10 in the bank; 0 in the bags, 7 in the bank", "(before)")
	-- Its tabs don't tell their slots: events, the tries, and the close.
	CloseBank()
	T.run(5)
	W.size[BANK], W.size[BANK2], W.size[SHARED] = 0, 0, 0
	OpenBank()
	T.run(0.05)
	Changed(true)
	T.run(6)
	T.eq(Counts(), "0 in the bags, 10 in the bank", "tabs without their slots: the last read stays")
	Changed(true)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "0 in the bags, 10 in the bank", "closed so: it stays")
	T.eq(Counts(JUNK), "0 in the bags, 7 in the bank", "the account's tab too")
	-- An event and the close in one frame: nothing of the bank is read any more, the bags are.
	W.size[BANK], W.size[BANK2], W.size[SHARED] = 8, 8, 8
	OpenBank()
	T.run(2)
	W.closedLooks = 0
	Put(0, 2, CLOTH, 3)
	Changed(true)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "3 in the bags, 10 in the bank", "looted as it closes: the bags read, the bank as it was")
	T.eq(W.closedLooks, 0, "no slot of a closed bank asked for")
end)

T.case("away from the bank: the bags half a second later, as before", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	CloseBank()
	T.run(5)
	W.looks = {}
	Put(0, 1, CLOTH, 4)
	Changed()
	T.run(0.4)
	T.eq(W.looks[Key(0, 1)], nil, "not yet at 0.4 s")
	Changed()
	T.run(0.2)
	T.eq(W.looks[Key(0, 1)], 1, "read once at half a second")
	T.eq(Counts(), "4 in the bags, 10 in the bank", "and counted")
end)

-- ---- an error in one read (ruling 1a) -------------------------------------------------------------------------------------
-- Something moved with the bank open, and this bag's read raises an error. Answers how many errors were reported and how
-- often the buy lists were told.
local function MovedWithout(bag)
	W.broken = bag
	Changed(true)
	local real, told = Shop.Refresh, 0
	Shop.Refresh = function() told = told + 1 end     -- (from here on: Shop.lua hears the events themselves too)
	T.run(1)
	Shop.Refresh = real
	local errors = #ERRORS
	ERRORS, W.broken = {}, nil                        -- (counted here: T.case would fail on one)
	return errors, told
end

T.case("1a an error in the bags' read: the bank is still read, saved and announced", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	Put(BANK, 2, CLOTH, 5)
	local version = Store.version
	local errors, told = MovedWithout(0)
	T.eq(Counts(), "0 in the bags, 15 in the bank", "the bags can't be read: the bank's 15 are counted")
	T.eq(ToBuy(), 15, "and 15 are still to buy")
	T.eq(errors, 1, "the error is reported once")
	T.eq(told, 1, "the buy lists are told")
	T.ok(Store.version > version, "and what is worked out from the counts is out of date")
	Changed(true)
	T.run(1)
	T.eq(Counts(), "0 in the bags, 15 in the bank", "the next read, without an error: the same")
end)

T.case("1a an error in the bank's read: the bags' change is still saved and announced", function()
	Start({ { BANK, 1, CLOTH, 10 } })
	Put(0, 1, CLOTH, 4)
	local version = Store.version
	local errors, told = MovedWithout(BANK)
	T.eq(Counts(), "4 in the bags, 10 in the bank", "the bank can't be read: the bags' 4 are counted, the bank as it was")
	T.eq(ToBuy(), 16, "and 16 are still to buy")
	T.eq(errors, 1, "the error is reported once")
	T.eq(told, 1, "the buy lists are told")
	T.ok(Store.version > version, "and what is worked out from the counts is out of date")
end)

-- ---- Stage Materials ------------------------------------------------------------------------------------------------------
-- (Loaded last: its own looks into the slots would be counted above.)
InCombatLockdown = function() return false end
C_Timer.NewTimer = function(delay, fn)
	local t = {}
	function t.Cancel() t.gone = true end
	function t.IsCancelled() return t.gone == true end
	C_Timer.After(delay, function() if not t.gone then t.gone = true fn(t) end end)
	return t
end
C_Item.GetItemInfoInstant = function(item) return item, "", "", "", 1, 7, 0 end
C_Item.GetItemMaxStackSizeByID = function() return 20 end
local cursor
ClearCursor = function()
	if cursor then cursor.s.locked = nil end
	cursor = nil
end
CursorHasItem = function() return cursor ~= nil end
GetCursorInfo = function() if cursor then return "item", cursor.s.item end end
-- (A drop lands 0.2 s later, then the events.)
C_Container.PickupContainerItem = function(bag, slot)
	local s, c = At(bag, slot), cursor
	if not c then
		if s and not s.locked then
			s.locked = true
			cursor = { s = s, bag = bag, slot = slot }
		end
		return
	end
	cursor = nil
	C_Timer.After(0.2, function()
		c.s.locked = nil
		if s then
			s.count = s.count + c.s.count
			W.slots[Key(c.bag, c.slot)] = nil
		else
			Move(c.bag, c.slot, bag, slot)
		end
		Fire("ITEM_LOCK_CHANGED", c.bag, c.slot)
		Fire("BAG_UPDATE", c.bag)
		Fire("BAG_UPDATE", bag)
		Fire("BAG_UPDATE_DELAYED")
	end)
end
local real = CreateFrame
CreateFrame = function(...)
	local f = real(...)
	function f.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
	return f
end
for _, file in ipairs({ "StagePlan.lua", "StageMover.lua", "Stage.lua" }) do
	assert(loadfile(ADDON_ROOT .. "/Modules/" .. file))("DaylightRecipes", ns)
end
CreateFrame = real
local Stage = ns.Stage
local drawn                -- (what the strip has: it asks when it is told, and never else)
Stage.OnChange(function() drawn = Stage.State() end)

T.case("Stage Materials at the open bank: the run goes to its end, and the strip follows", function()
	Start({ { BANK, 1, CLOTH, 20 }, { BANK2, 1, CLOTH, 10 }, { 0, 1, JUNK, 5 } })
	T.eq(drawn, "ready", "the strip: ready")
	T.eq(#Stage.Plan().moves, 3, "two stacks to the bags, one to the bank")
	Stage.Press()
	for _ = 1, 100 do
		T.run(0.05)
		T.eq(Store.Count(CLOTH, true).mine + Store.Count(JUNK, true).mine, 35, "on the way: nothing is counted twice or not at all")
		if Stage.Last() then break end
	end
	local last = Stage.Last()
	T.eq(tostring(last and last.ok) .. " " .. tostring(last and last.why), "true nil", "the run: to its end")
	T.eq(last.done .. " of " .. last.all, "3 of 3", "every move")
	T.run(3)
	T.eq(Counts() .. "; " .. Counts(JUNK), "30 in the bags, 0 in the bank; 0 in the bags, 5 in the bank", "what is counted after it")
	T.eq(ToBuy(), 0, "nothing to buy")
	T.eq(drawn .. " " .. Stage.State(), "nothing nothing", "the strip: nothing left, told so")
end)

T.case("Stage Materials: the bank closed 0.1 s after the run's end", function()
	Start({ { BANK, 1, CLOTH, 20 } })
	T.eq(#Stage.Plan().moves, 1, "(one move)")
	Stage.Press()
	for _ = 1, 100 do
		T.run(0.05)
		if Stage.Last() then break end
	end
	T.eq(Stage.Last() and Stage.Last().ok, true, "(the run is over)")
	T.run(0.1)
	CloseBank()
	T.run(5)
	T.eq(Counts(), "20 in the bags, 0 in the bank", "Staged and closed: counted once")
	T.eq(ToBuy(), 10, "Staged and closed: still 10 to buy")
end)

if W.open then CloseBank() end
T.run(20)
DaylightRecipesDB = nil
return T.done()
