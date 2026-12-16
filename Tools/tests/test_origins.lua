-- Origins.lua: where owned materials came from (owner, 2026-12-15). The ledger only explains the counts
-- Store reads: a rise takes what events just said (loot: gathered; Auction House or vendor: bought, with
-- what was paid), a fall takes the oldest, a craft's product takes what the craft used, and what none
-- explains is unknown. The first settle books what is held as unknown; none runs while the bank or the
-- mailbox is open.
-- luacheck: globals GetTime C_Timer CreateFrame GetMerchantNumItems GetMerchantItemID C_MerchantFrame
-- luacheck: read globals T ADDON_ROOT
local NOW = 1000
GetTime = function() return NOW end
C_Timer = { After = function() end }   -- (settles are run by hand here)
CreateFrame = nil

local LINEN, BOLT, ORE = 2589, 2996, 2770
local function World()
	local w = { mine = {}, busy = false, char = {} }
	local ns = { ok = true }
	w.ns = ns
	ns.Recipes = {
		[2963] = { 197, { 1, 25, 37, 50 }, { LINEN, 2 }, { BOLT, 1 } },          -- Bolt of Linen Cloth
		[2964] = { 197, { 1, 25, 37, 50 }, { BOLT, 1, ORE, 1 }, { 9999, 1 } },  -- (uses the bolt and ore)
	}
	ns.Store = { version = 0, Char = function() return w.char end, Mine = function() return w.mine end,
		Busy = function() return w.busy end }
	local f = assert(io.open(ADDON_ROOT .. "/Origins.lua", "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@Origins.lua"))("DaylightRecipes", ns)
	w.O = ns.Origins
	function w.Settle() return w.O.Settle() end
	function w.Ledger(item) return w.char.origins and w.char.origins[item] end
	return w
end

local function Show(list)
	local out = {}
	for _, e in ipairs(list or {}) do out[#out + 1] = e[1] .. e[2] .. (e[3] and ("@" .. e[3]) or "") end
	return table.concat(out, " ")
end

T.case("the first settle books what is held as unknown", function()
	local w = World()
	w.mine = { [LINEN] = 20, [12345] = 3 }
	T.ok(w.Settle(), "settled")
	T.eq(Show(w.Ledger(LINEN)), "u20", "20 Linen Cloth, unknown")
	T.eq(w.Ledger(12345), nil, "an item no recipe uses is not kept")
end)

T.case("loot is gathered; a rise no event explains is unknown", function()
	local w = World()
	w.mine = { [LINEN] = 2 }
	w.Settle()
	w.O.Note("g", LINEN, 5)
	w.mine[LINEN] = 9
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "u2 g5 u2", "2 held before, 5 looted, 2 more from nowhere it saw")
end)

T.case("the Auction House: bought at the quote it confirmed; a single item without a price", function()
	local w = World()
	w.Settle()
	w.O.Quote(475)
	w.O.Won(ORE, 10)
	w.mine[ORE] = 10
	w.Settle()
	T.eq(Show(w.Ledger(ORE)), "b10@475", "10 Copper Ore bought at 475 each")
	w.O.Won(LINEN, 1, true)
	w.mine[LINEN] = 1
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "b1", "a single item: bought, no price")
	-- (A quote over a minute old is not this purchase's.)
	NOW = NOW + 61
	w.O.Won(ORE, 2)
	w.mine[ORE] = 12
	w.Settle()
	T.eq(Show(w.Ledger(ORE)), "b10@475 b2", "an old quote: bought, no price")
end)

T.case("a vendor: what its window sells, bought at its price for one, while open and just after", function()
	local w = World()
	w.mine = { [ORE] = 3 }
	w.Settle()
	local items = { LINEN, ORE, 12345 }
	GetMerchantNumItems = function() return #items end
	GetMerchantItemID = function(i) return items[i] end
	C_MerchantFrame = { GetItemInfo = function(i)
		if i == 1 then return { price = 100, stackCount = 5 } end
		return { price = 0, stackCount = 1, hasExtendedCost = true }
	end }
	w.O.ReadShop()
	w.mine[LINEN] = 10
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "b10@20", "Linen Cloth sold in lots of 5 for 100: 10 bought at 20 each")
	w.O.Note("g", LINEN, 2)
	w.mine[LINEN] = 12
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "b10@20 g2", "a loot at the vendor stays gathered")
	w.mine[ORE] = 4
	w.Settle()
	T.eq(Show(w.Ledger(ORE)), "u3 b1", "sold for items or a currency: bought, no gold price")
	w.O.ShopClosed()
	NOW = NOW + 2
	w.mine[LINEN] = 13
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "b10@20 g2 b1@20", "just after it closed: still bought there")
	NOW = NOW + w.O.SHOP_AFTER
	w.Settle()
	w.mine[LINEN] = 14
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "b10@20 g2 b1@20 u1", "long after: unknown")
	GetMerchantNumItems, GetMerchantItemID, C_MerchantFrame = nil, nil, nil
end)

T.case("a fall takes the oldest", function()
	local w = World()
	w.mine = { [LINEN] = 5 }
	w.Settle()
	w.O.Note("g", LINEN, 3)
	w.mine[LINEN] = 8
	w.Settle()
	w.mine[LINEN] = 2
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "g2", "6 gone: the 5 unknown first, then 1 gathered")
	w.mine[LINEN] = 0
	w.Settle()
	T.eq(w.Ledger(LINEN), nil, "none left: nothing kept")
end)

T.case("a craft's product takes what the craft used", function()
	local w = World()
	w.Settle()
	w.O.Note("g", LINEN, 4)
	w.mine[LINEN] = 4
	w.Settle()
	w.O.NoteCraft(2963)
	w.mine[LINEN], w.mine[BOLT] = 0, 2
	w.Settle()
	T.eq(Show(w.Ledger(BOLT)), "g2", "bolts from gathered cloth: gathered")
	-- (Half gathered, half bought at 10: one bolt each way, the bought one at what its cloth cost.)
	w.O.Note("g", LINEN, 2)
	w.O.Note("b", LINEN, 2, 10)
	w.mine[LINEN] = 4
	w.Settle()
	w.O.NoteCraft(2963)
	w.mine[LINEN], w.mine[BOLT] = 0, 4
	w.Settle()
	T.eq(Show(w.Ledger(BOLT)), "g3 b1@20", "one more gathered, one bought at 20 (2 cloth at 10)")
end)

-- In game the cast's own settle runs before the bags are read (Origins.SETTLE 0.3 s; Store.lua reads
-- the bags 0.5 s after BAG_UPDATE_DELAYED): the craft waits for the counts (release triage, finding 1).
T.case("a craft waits for the bags: settled before the counts change, the product still inherits", function()
	local w = World()
	w.Settle()
	w.O.Note("g", LINEN, 2)
	w.mine[LINEN] = 2
	w.Settle()
	w.O.NoteCraft(2963)
	w.Settle()   -- (the cast's own settle: nothing changed yet)
	w.mine[LINEN], w.mine[BOLT] = 0, 1
	w.Settle()
	T.eq(Show(w.Ledger(BOLT)), "g1", "the bag read after it: the bolt is gathered")
	-- (A craft noted, then the same item bought with nothing used: the purchase, not unknown.)
	w.O.Quote(30)
	w.O.Won(BOLT, 2)
	w.mine[BOLT] = 3
	w.Settle()
	T.eq(Show(w.Ledger(BOLT)), "g1 b2@30", "bought after a craft: bought")
end)

T.case("no settle while the bank or the mailbox is open", function()
	local w = World()
	w.mine = { [LINEN] = 5 }
	w.Settle()
	w.busy = true
	w.mine[LINEN] = 0
	T.eq(w.Settle(), false, "busy: not settled")
	T.eq(Show(w.Ledger(LINEN)), "u5", "the ledger as it was")
	w.busy = false
	w.mine[LINEN] = 5
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "u5", "closed again, the item back where it was: nothing changed")
end)

T.case("what an event said goes after a while if no count took it", function()
	local w = World()
	w.Settle()
	w.O.Note("g", LINEN, 5)
	NOW = NOW + w.O.WAIT + 1
	w.Settle()
	w.mine[LINEN] = 5
	w.Settle()
	T.eq(Show(w.Ledger(LINEN)), "u5", "a loot too long ago: the later rise is unknown")
end)

T.case("Split: the route's owned units, oldest first, past the ledger unknown", function()
	local w = World()
	w.char.origins = { [LINEN] = { { "g", 4 }, { "b", 3, 50 }, { "u", 2 } } }
	local s = w.O.Split(LINEN, 0, 5)
	T.eq(s.g .. "/" .. s.b .. "/" .. s.u .. "/" .. s.paid, "4/1/0/50", "the first 5: 4 gathered, 1 bought at 50")
	s = w.O.Split(LINEN, 5, 6)
	T.eq(s.g .. "/" .. s.b .. "/" .. s.u .. "/" .. s.paid, "0/2/4/100", "the next 6: 2 bought, 2 unknown, 2 past the ledger")
	w.char.origins[LINEN][2][3] = nil
	s = w.O.Split(LINEN, 0, 9)
	T.eq(s.unpaid, 3, "bought with no price: counted apart")
end)

return T.done()
