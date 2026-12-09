-- 5.2.0 Take Pattern (Store.Fetch; Professionally Lost's "Fetch pattern from the bank or mail"): with
-- the bank open, the item's bank tab slot is used (the game moves it to the bags); with the mailbox
-- open, the letter's attachment is taken; with neither open, nothing.
-- luacheck: globals C_Container C_Bank Enum GetInboxNumItems GetInboxItem GetInboxHeaderInfo TakeInboxItem C_Timer
-- luacheck: read globals T ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")

T.case("bank or mailbox open: the item taken out; neither: nothing", function()
	local w = PW.World{}
	local S = w.Store
	T.ok(S.Fetch, "Store.Fetch")
	local used, taken = {}, {}
	Enum.BankType = { Character = 0, Account = 2 }
	C_Bank = { FetchPurchasedBankTabIDs = function(t) return t == 0 and { 6, 7 } or {} end, CanViewBank = function() return true end }
	local bank = { [7] = { [3] = 7114 } }
	C_Container = C_Container or {}
	local was = {}
	for k, v in pairs(C_Container) do was[k] = v end
	C_Container.GetContainerNumSlots = function(bag) return (bag == 6 or bag == 7) and 4 or (was.GetContainerNumSlots and was.GetContainerNumSlots(bag) or 0) end
	C_Container.GetContainerItemID = function(bag, slot) return bank[bag] and bank[bag][slot] or nil end
	C_Container.UseContainerItem = function(bag, slot) used[#used + 1] = bag .. ":" .. slot end
	GetInboxNumItems = function() return 2, 2 end
	GetInboxHeaderInfo = function(i) return nil, nil, nil, nil, nil, i == 1 and 500 or 0 end   -- letter 1: cash on delivery
	GetInboxItem = function(_, j) if j == 2 then return "x", 7114, nil, 1 end end
	TakeInboxItem = function(i, j) taken[#taken + 1] = i .. ":" .. j end
	T.eq(S.Fetch(7114), nil, "nothing open: nothing")
	T.eq(#used + #taken, 0, "nothing touched")
	w.Fire("BANKFRAME_OPENED")
	T.eq(S.BankOpen(), true, "the bank open")
	T.eq(S.Fetch(7114), "bank", "from the bank")
	T.eq(used[1], "7:3", "its tab's slot used")
	w.Fire("BANKFRAME_CLOSED")
	w.Fire("MAIL_SHOW")
	T.eq(S.Fetch(7114), "mail", "from the mailbox")
	T.eq(taken[1], "2:2", "the letter without cash on delivery")
	w.Fire("MAIL_CLOSED")
	T.eq(S.MailOpen(), false, "closed")
	T.eq(S.Fetch(7114), nil, "closed: nothing")
	for k in pairs(C_Container) do C_Container[k] = was[k] end
	C_Bank, GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo, TakeInboxItem = nil, nil, nil, nil, nil
end)

T.case("5.2.0 Bought N X: one line per needed item once a burst goes quiet; nothing for an item nothing needs", function()
	local w = PW.World{}
	local S = w.Store
	local said = {}
	w.ns.Print = function(m) said[#said + 1] = m end
	w.ns.ItemNameOf = function(id) return "Item " .. id end
	w.ns.Route = { Needs = function() return { [2318] = { need = 30, have = 0 } } end }
	w.ns.Queue = { Needs = function() return { [2318] = 5 } end }
	local later = {}
	local was = C_Timer
	C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
	S.NoteBoughtLine(2318, 10)
	S.NoteBoughtLine(2318, 10)
	S.NoteBoughtLine(999, 4)
	T.eq(#later, 1, "one timer for the burst")
	T.eq(#said, 0, "nothing said yet")
	later[1]()
	T.eq(#said, 1, "one line: the unneeded item left out")
	T.ok(said[1] and said[1]:find("Bought 20 Item 2318 (", 1, true) and said[1]:find("/35)", 1, true), "summed, with the need: " .. tostring(said[1]))
	C_Timer = was
end)

return T.done()
