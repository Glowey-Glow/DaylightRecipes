-- What the buy list holds for a given queue and bags; what a vendor's shelf makes of it; and
-- that nothing of ours shows at a vendor that sells nothing needed.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB C_AddOns NS
-- luacheck: read globals T Fire NewObj
local ns = NS
local Shop = ns.Shop

local function byItem(list)
	local out = {}
	for _, r in ipairs(list) do out[r.itemID] = r end
	return out
end

-- The crafting queue (Tailoring 197 and Alchemy 171); some of it held already; an alt holds some.
GAME.queue = { [2320] = 40, [2604] = 30, [4291] = 5, [3371] = 10, [14341] = 2 }
GAME.queueBy = { [197] = { [2320] = 30, [2604] = 30, [4291] = 5, [14341] = 2 }, [171] = { [3371] = 10, [2320] = 10 } }
GAME.bags = { [2320] = 10, [2604] = 30, [4291] = 1 }
GAME.alts = { [4291] = 12 }

local list = Shop.List()
local rows = byItem(list)
T.eq(#list, 4, "four items still to buy")
T.eq(rows[2320].need, 40, "the queue's need")
T.eq(rows[2320].buy, 30, "what this character holds is taken off")
T.eq(rows[2604], nil, "an item held in full is not on the list")
T.eq(rows[4291].buy, 4, "an alt's stock is never taken off")
T.eq(rows[4291].alert, "Mira Has 12 (Mail Them)", "an alt's stock is a note")
T.eq(rows[3371].buy, 10, "another profession's item")
T.eq(rows[14341].buy, 2, "a small one")
T.eq(rows[2320].lines.queue, 40, "the queue's share is kept")
T.eq(rows[2320].by[197], 30, "and each profession's")
T.eq(rows[2320].by[171], 10, "(both of them)")
T.eq(list[1].itemID, 2320, "most needed first")
T.eq(list[4].itemID, 14341, "least needed last")
T.eq(#Shop.List("queue"), 4, "the Queue List is the same list")
T.eq(#Shop.List("guide"), 4, "an old list name gives the queue's too (the Guide List is gone)")
-- A saved option of the Leveling Guide's (Use Your Alts' Materials) changes nothing now.
GAME.settings.altMats = true
T.eq(byItem(Shop.List())[4291].buy, 4, "an alt's stock is still only a note")
GAME.settings.altMats = nil
GAME.queueBy = nil

-- A vendor's shelf: single goods, goods sold in lots of 5, limited stock; one item it doesn't sell.
GAME.merchant = true
GAME.shelf = {
	{ id = 2320, price = 10, stack = 1, max = 20 },
	{ id = 4291, price = 500, stack = 5, max = 5 },
	{ id = 3371, price = 4, stack = 1, max = 20, left = 4 },
	{ id = 9999, price = 77, stack = 1 },
	{ id = 14341, price = 100, stack = 1, extended = true },
}
local shelf = Shop.Shelf()
T.eq(shelf[9999].index, 4, "the shelf is read by slot")
T.eq(shelf[14341], nil, "an item that costs tokens is never ours to buy")
T.eq(shelf[4291].unit, 100, "a lot's price is divided over its items")
local here, away, cost = Shop.Offer(list, shelf)
T.eq(#here, 3, "three needed items are sold here")
T.eq(#away, 1, "one is not")
T.eq(away[1].itemID, 14341, "the one not sold here")
local h = {}
for _, row in ipairs(here) do h[row.itemID] = row end
T.eq(h[2320].count, 30, "single goods: exactly the number needed")
T.eq(h[2320].price, 300, "and their price")
T.eq(h[4291].lots, 1, "4 needed from lots of 5: one whole lot (the game sells no part of a lot)")
T.eq(h[4291].count, 5, "a lot's items")
T.eq(h[3371].lots, 4, "limited stock: no more than the vendor has")
T.eq(h[3371].only, 4, "and the row can say how many are here")
T.eq(cost, 300 + 500 + 16, "the total of what is needed and sold here")

-- The same list at a vendor that sells none of it: nothing of ours appears.
GAME.npc = NewObj("Frame", "FakeNpcWindow")
GAME.npc.w, GAME.npc.h = 520, 540
GAME.shelf = { { id = 9999, price = 77, stack = 1 }, { id = 9998, price = 5, stack = 1 } }
Fire("MERCHANT_SHOW")
T.run(2)
T.eq(_G.DaylightRecipesBuyStrip, nil, "no strip at a vendor that sells nothing needed")
T.eq(GAME.offered, nil, "and no tour offered there")
Fire("MERCHANT_CLOSED")

-- At one that sells something needed, the strip shows, as wide as its host, with the count; what
-- other vendors sell cheapest is "not sold here" (the items with no price anywhere: test_lists.lua).
GAME.vendorPrice = { [2320] = 10, [4291] = 100, [3371] = 4, [14341] = 100 }
GAME.shelf = { { id = 2320, price = 10, stack = 1, max = 20 }, { id = 9999, price = 77, stack = 1 } }
GAME.money = 100000
Fire("MERCHANT_SHOW")
T.run(2)
local strip = _G.DaylightRecipesBuyStrip
T.ok(strip and strip:IsShown(), "the strip shows where something needed is sold")
T.ok(strip.lead:GetText():find("1", 1, true), "it counts the needed items sold here")
T.eq(strip.note:GetText(), "+3 Not Sold Here", "and the ones not sold here are one quiet note")
T.eq(strip.main.text:GetText(), "Buy All Needed", "the main button")
T.eq(strip.host, GAME.npc, "docked to the vendor window")
T.ok(not strip.list:IsShown(), "the list is shut until asked for")
T.eq(GAME.offered, "shop", "the first strip offers its tour by toast, not the tour itself")
-- Y / List opens the list: one row a needed item, then the folded "Not Sold Here".
strip.listButton:Click()
T.ok(strip.list:IsShown(), "List opens the list")
T.eq(#(strip.head.buttons or {}), 0, "no pair of lists at the list's top (one profession: no tags either)")
T.eq(#strip.doc.rows, 2, "one row for the item sold here, one folded heading for the rest")
T.eq(strip.doc.rows[1].left:sub(1, 14), "Item 2320 x 30", "the queue's number of it")
T.eq(strip.doc.rows[2].left, "Not Sold Here (3)", "the folded heading counts them")
strip.doc.rows[2].onClick()
T.eq(#strip.doc.rows, 5, "opened, the heading is followed by its three rows")
T.eq(strip.doc.rows[3].onClick, nil, "a row not sold here does nothing when pressed")
-- A row's tooltip: what is on hand, place by place. With Daylight UI's bags listing the bags and the bank there itself, only
-- the mail is said, without "On Hand", which is more than the mail.
T.case("a row's tooltip: On Hand with every place; In Mail alone where Daylight UI's bags say the rest", function()
	local was = { HaveText = ns.Pages.HaveText, IsModuleEnabled = ns.API.IsModuleEnabled, GetAddOnMetadata = C_AddOns.GetAddOnMetadata }
	local text, have = "In Bags 10, In Bank 4, In Mail 3", { bags = 10, bank = 4, mail = 3, altHeld = 0 }
	ns.Pages.HaveText = function() return text, have end
	local bags = false
	ns.API.IsModuleEnabled = function(name) return name == "Bags" and bags end
	C_AddOns.GetAddOnMetadata = function(name, field) if name == "DaylightUI" and field == "Version" then return "2.1.1" end end
	local function Held()
		local out = {}
		strip.doc.rows[1].tip({ SetItemByID = function() end, AddDoubleLine = function() end, AddLine = function(_, line)
			if line:find("On Hand", 1, true) or line:find("In Mail", 1, true) then out[#out + 1] = line end
		end })
		return table.concat(out, " | ")
	end
	local good, err = pcall(function()
		T.eq(Held(), "On Hand: In Bags 10, In Bank 4, In Mail 3", "without them: the whole")
		bags = true
		T.eq(Held(), "In Mail 3", "with them: the mail alone")
		text, have = "In Bags 10, In Bank 4", { bags = 10, bank = 4, mail = 0, altHeld = 0 }
		T.eq(Held(), "", "nothing in the mail: no line")
		text, have = "In Bags 10, In Mail 3", { bags = 10, bank = 0, mail = 3, altHeld = 0 }
		T.eq(Held(), "On Hand: In Bags 10, In Mail 3", "none in a bank: they list nothing, so the whole")
	end)
	ns.Pages.HaveText, ns.API.IsModuleEnabled, C_AddOns.GetAddOnMetadata = was.HaveText, was.IsModuleEnabled, was.GetAddOnMetadata
	if not good then error(err, 0) end
end)
T.eq(DaylightRecipesDB.shop.vendor, true, "the open list is remembered")
T.eq(DaylightRecipesDB.shop.away, true, "and so is the open fold")
Fire("MERCHANT_CLOSED")
T.ok(not strip:IsShown(), "the strip goes with the vendor")

return T.done()
