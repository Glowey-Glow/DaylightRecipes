-- Where you shop and train: one 32 px strip, docked flush to the window you are at, from your
-- crafting queue (what it needs) and your professions (the next rank at a trainer).
--   Vendor:   under the vendor's window, as wide as it: how many needed items this vendor sells,
--             their total cost, List, and Buy All Needed. Nothing at all shows at a vendor that
--             sells nothing you need. List drops a 320-wide list of one-line rows under the strip's
--             left end (six rows, then it scrolls); a press on a row buys that item at once, exactly
--             the number needed; what this vendor doesn't sell is folded under "Not Sold Here".
--             Buy All Needed asks once, with the total (the "Ask Before Buying All" option), and
--             buys in list order what your gold, the vendor's stock and your bags allow, then says
--             in chat what was left out. Counts are this character's (bags, bank, mail); an alt's
--             stock is a note in brackets, never taken off.
--   Trainer:  under the trainer's window: the next rank of its profession once you're at your cap
--             (or the game lets you train it), the recipes the crafting route learns from this
--             trainer (Route.LearnHere), their cost, and Learn All Recommended. Hidden when there
--             is nothing to learn here.
--   Auction House: a strip flush under the window, as wide as it (its left and right edges the
--             window's, sharing its bottom border; under the game's tab row where there is one;
--             the same on Daylight UI's window, the game's and DaylightMogul's), the window's
--             child: how many items are still to buy, what they cost there, List (a press on a row
--             searches for the item) and Check Prices or, with Auctionator, a shopping list. Buying
--             on the Auction House stays your own action. Beside the window's right edge at its
--             foot instead, past Glowey's Gear's window docked there, where there is no room under
--             it (see "Auction House" below). Its place counts in GloweyLib's Dock (the layout
--             shared with Gear and the profession window).
--   Every strip's list hangs from its right end, at the host's bottom right corner: under it,
--             else beside the host's right edge, else upward over the host's lower right corner
--             (Shop.ListPlace). Never on the host's left. The Auction House's list, under its
--             strip, is the strip's whole width: one straight column (the owner's decision of
--             2026-12-08).
-- Each strip docks to whichever window is showing: DaylightMogul's, Daylight UI's, or the game's.
--
-- One list: the vendor's and the Auction House's strip each show what the crafting queue needs.
-- (The Guide List beside it went with the Leveling Guide; DaylightRecipesDB.shop.pick, its pick,
-- is dropped where it is still saved: Saved.)
-- An automatic source filter (Shop.Sift, by Calc.Unit's cheaper source): the Auction House strip
-- leaves out what is cheapest at a vendor, the vendor's strip what is cheapest on the Auction
-- House; an item with no price from either stays on the Auction House's list and shows at a vendor
-- only when that vendor sells it. Nothing is dropped unsaid: a line at the list's end says how
-- many were left out and why ("N more are cheaper..."; at a vendor, apart from it, "N more to look
-- for on the Auction House" for the unpriced ones it doesn't sell), and a press on it shows them
-- for this visit (and again hides them). The lead's count, the cost and Buy All Needed cover only
-- what is listed: Buy All Needed never buys what the filter left out, shown or not (Begin,
-- NextCall); a press on such a row, once the player has asked to see it, buys that one.
-- Remove: a Shift-click on a row (Doc's o.shift; the row reads "Remove" while Shift is held over
-- it), or the Menu button on the left of a controller, takes the item off that list for this
-- character (Shop.Remove: c.removed[kind][itemID] = the need then; the queue is not
-- changed), out of its rows, counts, cost, Buy All Needed (looked at again before every purchase,
-- since NextCall reads Shop.List) and Auctionator's list. It ends when the list needs the item no
-- more or more than then; the list's last line, "N removed from this list: put them back", puts
-- all of that list's back.
-- On the Auction House's list a row under the mouse reads "Left Click to Search" in its right
-- text's place (Doc's o.hover), since a press there searches and buys nothing.
-- Profession tags, at the list's top, where the list on show has items for two or more professions:
-- "All" and one a profession (Tags, TagRow, SetTag). A tag shows only that profession's items,
-- each with its share (Shop.List(kind, tag): the smaller of what is still to buy in all and what
-- the profession needs); the strip's count, cost, Buy All Needed, Auctionator's list and the
-- lines at the list's end follow it, and the strip names
-- the profession in the place of "Needed Here" / "To Buy". Remembered account-wide
-- (DaylightRecipesDB.shop.tag), one for both strips. A run keeps the tag of its press.
-- A strip stays up while there is anything to say: at a vendor while it sells anything the list
-- needs (listed, left out by the filter, or removed), at the Auction House while the list has
-- anything; counting none ("0 Needed Here") where nothing is listed.
-- Auction House prices follow what is really for sale when an item's price steps are known
-- (Prices.Steps: read from any search result, and for the whole list by "Check Prices"; carried
-- over from 2.7.0): an Auction House row's cost walks the steps cheapest first (Calc.AHCost), says
-- "only 40 for sale" when there are fewer than needed, and its tooltip lists the steps the
-- purchase takes. Without steps the cost is the count times the lowest price, said on the row. Either way it
-- says Estimate (owner, 2026-12-21: the prices vary so often).
-- Where a vendor sells the item too, only the units cheaper than the vendor are the Auction
-- House's (Calc.Split, in Shop.Sift): the rest is the vendor strip's, so the two ask for the whole
-- between them and nothing twice. Check Prices / Stop is a line of the Auction House strip's list
-- (under the tags) and the strip's own button where Auctionator List doesn't have it.
-- A purchase at the Auction House takes its units off the item's steps (Store.NoteWon).
-- The countdown: what a list still needs is the need less what this character holds (Have: the
-- snapshot of bags, bank and mail, the game's own bag count where that is more, and what was
-- bought at the Auction House since the mailbox was read: Store.lua), less what was bought here
-- and is not in the bags yet (Shop.Bought). A row leaves when that reaches zero.
--
-- Buying, read from the source before it was written:
--   * BuyMerchantItem(index [, quantity]) is a plain global: it has no entry in the client's API
--     documentation (Blizzard_APIDocumentationGenerated has no "BuyMerchantItem"), and the game's own
--     right-click calls it straight from Lua (Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua:704).
--   * Both references make several purchases from one press by spacing them on a timer, none of
--     them needing a click of their own: Daylight UI buys a stack every 0.2 s (DaylightUI/Npc/
--     Shop.lua:138, 178-196, checking the slot still holds the same item) and Professionally Lost
--     makes "the first purchase inside the click, the rest one per 0.2 s" (ProfessionallyLost/UI/
--     Buying.lua:150, 200-227). So the same is done here: the first inside the press, the next
--     every 0.2 s, each one checked against the shelf and your gold just before it is made.
--   * quantity counts items and is capped by GetMerchantItemMaxStack(index); goods sold in lots
--     (stackCount > 1) are only sold by the whole lot: the game's own amount box steps by the lot
--     (MerchantFrame.lua:735: OpenStackSplitFrame(max, self, ..., info.stackCount)). So a lot is
--     bought with one plain call each, and a need of 3 from lots of 5 buys one lot.
--   * Limits that are the server's, each looked at before a call: stock (numAvailable, in lots;
--     -1 or less = no limit: MerchantFrameDocumentation.lua:134, DaylightUI/Npc/Shop.lua:163),
--     gold (GetMoney), bag space (C_Container.GetContainerNumFreeSlots: ContainerDocumentation.lua
--     :297), goods paid in tokens (hasExtendedCost: never bought from here), goods you may not buy
--     (isPurchasable false).
--   * The game asks before a purchase of MERCHANT_HIGH_PRICE_COST (150g) or more, in Lua, before
--     it calls BuyMerchantItem (MerchantFrame.lua:672, 701-704): a direct call would skip that
--     question, so a row that dear is asked about here too, even though single rows otherwise buy
--     on one press.
-- luacheck: read globals GetPhysicalScreenSize
local ADDON, ns = ...
if not ns.ok then return end
local L, Plural = ns.L, ns.Plural

local API = ns.API
local Doc, Calc = ns.Doc, ns.Calc
local Color = Doc.Color

local Shop = {}
ns.Shop = Shop

local TOP = 300              -- a profession's top skill
local STRIP_H = 32
local EDGE, GAP = 14, 8      -- the strip's side padding, the gap between its buttons
local LIST_W = 320
local LIST_ROWS = 6          -- one-line rows a list shows at the least (when it has as many)
local LIST_MOST = 16         -- and at the most, where there is room: past that it scrolls
local ROW_H = 22             -- Doc's one-line row: 20, and 2 to the next
local ROW_H2 = 36            -- a row with its line under it (Doc: 34, and 2): the vendor's and
                             -- the Auction House's lists, whose rows say what they cover there
local STEP = 0.2             -- seconds between two purchases of one press (both references' pace)

-- ---------------------------------------------------------------------------------------------
-- What your queue needs
-- ---------------------------------------------------------------------------------------------

-- RULE 5, LATE BAGS (the rules of buying are listed above "The game's side of buying"). What was
-- bought here and is not in the bag snapshot yet: itemID -> { count, base, at }. A purchase is
-- noted the moment it is made, with the number of that item the bag snapshot held then (base); the
-- need is worked out less what is still in flight: count - (bags now - base). So it does not matter
-- when the bags are read again, or how often other things make them be read (the snapshot is read
-- half a second after any bag, bank or mail event: Store.lua's Soon): the note only shrinks by what
-- has really arrived. A note the bags never answer (a purchase the server refused) is dropped
-- FLIGHT seconds after the last purchase of that item.
local FLIGHT = 10
local flight = {}

-- What this character holds of an item: Store.Count's answer (bags, bank, mail, and what was
-- bought at the Auction House since the mailbox was read), with the bags' number raised to what
-- the game counts in them this moment where that is more. The snapshot is read half a second
-- after the bags settle (Store.lua's Soon); the game's own count has what was just bought by hand
-- at the vendor's window, looted or made, at once, so a press that follows it straight away buys
-- no more than is still missing. (C_Item.GetItemCount(itemInfo) -> count, the bags only by
-- default: Blizzard_APIDocumentationGenerated/ItemDocumentation.lua:451-467. Only ever raised:
-- should the two count different bags, the larger is the safe side of rule 1.)
local function Have(itemID)
	local have = ns.Store.Count(itemID)
	local get = C_Item and C_Item.GetItemCount
	if type(get) == "function" then
		local ok, live = pcall(get, itemID)
		if ok and type(live) == "number" and live > (have.bags or 0) then
			have.mine = (have.mine or 0) + live - (have.bags or 0)
			have.bags = live
		end
	end
	return have
end

local function BagsOf(itemID, have)
	have = have or (ns.Store and Have(itemID))
	return type(have) == "table" and tonumber(have.bags) or 0
end

-- How many of an item were bought here and have not shown in the bags yet. have: Store.Count's
-- answer for it, when the caller holds one.
function Shop.Bought(itemID, have)
	local b = flight[itemID]
	if not b then return 0 end
	local left = b.count - math.max(0, BagsOf(itemID, have) - b.base)
	if left <= 0 or GetTime() - b.at > FLIGHT then
		flight[itemID] = nil
		return 0
	end
	return left
end

local function NoteBought(itemID, count)
	if count <= 0 then return end
	-- (The "Bought N X" chat line, Store.lua.)
	if ns.Store and ns.Store.NoteBoughtLine then ns.Store.NoteBoughtLine(itemID, count) end
	-- (An older note is settled first: what of it arrived is taken off, one out of time dropped.)
	Shop.Bought(itemID)
	local b = flight[itemID]
	if b then
		b.count = b.count + count
		b.at = GetTime()
	else
		flight[itemID] = { count = count, base = BagsOf(itemID), at = GetTime() }
	end
end

-- REMOVED FROM A LIST. What the player took off the list (a Shift-click on its row, or the Menu
-- button on the left of a controller): c.removed[kind][itemID] = the list's need of it then, kept
-- with the character. It doesn't change the queue: the item is only left out of that list (its rows, counts, cost, Buy All Needed,
-- Auctionator's list). It ends by itself when that list no longer needs the item at all, and when
-- it needs more of it than when it was removed; and when the player puts the list's removed
-- items back (the list's last line).
local function Removed(c, kind, make)
	if type(c.removed) ~= "table" then
		if not make then return nil end
		c.removed = {}
	end
	local t = c.removed[kind]
	if type(t) ~= "table" then
		if not make then return nil end
		t = {}
		c.removed[kind] = t
	end
	return t
end

-- What each alt still has to bring this character of an item: { [its GUID] = units }, only those above 0. What its open
-- lists promise (WorkLists.Promised's own rule), less what lies in its own letters in the mailbox (Store.InLetters), never
-- in another's: the lists wait for those until they are taken, but Store.Count has them as held already. Never more than
-- an arrival could count now (WorkLists.Gained's rule: gathered or marked as sent, and not arrived): the rest of a letter is
-- from before the list, and the list still brings all of its own.
function Shop.PromisedBy(itemID)
	local W, S = ns.WorkLists, ns.Store
	local by, due = {}, {}
	if not (W and W.From and W.Status) then return by end
	for _, l in ipairs(W.From()) do
		if not l.closed and not l.newer then
			local gone
			for _, i in ipairs(l.items) do
				if i.item == itemID then
					if gone == nil then gone = W.Status(l.id) == "gone" end
					by[l.to] = (by[l.to] or 0) + math.max((gone and math.min(i.sent, i.want) or i.want) - i.got, 0)
					due[l.to] = (due[l.to] or 0) + math.max(math.max(i.done, i.sent) - i.got, 0)
				end
			end
		end
	end
	for guid, n in pairs(by) do
		n = n - math.min(S and S.InLetters and S.InLetters(itemID, guid) or 0, due[guid])
		by[guid] = n > 0 and n or nil
	end
	return by
end

-- How many of an item that is in all. Whoever takes a promise off a need less Store.Count's `mine` asks here, never
-- WorkLists. 0 without the lists.
function Shop.Promised(itemID)
	local W = ns.WorkLists
	if not (W and W.From and W.Status) then return W and W.Promised and W.Promised(itemID) or 0 end
	local n = 0
	for _, units in pairs(Shop.PromisedBy(itemID)) do n = n + units end
	return n
end

-- Every material this character still has to buy for the crafting queue:
-- { { itemID, need, have (Have), buy, lines = { queue = n }, by = { [line] = n } } }
-- most needed first.
-- kind: "queue" (the one list there is; nil means the same).
-- by: the list's need of the item profession by profession (the profession of each queued
-- recipe, Queue.NeedsByLine), for the strips' profession tags.
-- tag: a profession (its line) of that list: only its items, each with that profession's share,
-- buy = the smaller of what is still to buy in all and what that profession needs of it.
-- Second answer: the rows the player removed from that list (the same shape, not in the first).
-- Third: what the kept routes gather or catch for the queue's route entries ({ itemID, need, have, gather }):
-- to get, never to buy (Route.Gathers).
-- Fourth: with withShares, each queued entry's own part (Shop.EntryShare), else nil.
-- Fifth: what your alts have a list to gather for this character and hasn't arrived (Shop.Promised): the same shape,
-- buy = 0, waiting = units, never more than is short. Taken off first, so nothing promised is bought, gathered or removed.
-- Of an item with something promised, what is held and then what is promised go to the entries in the queue's order
-- (Queue.Shares, as EntryShare has it), each unit once: the tags' rows add up to the untagged ones.
-- What your alts hold is only mentioned (row.alert), never taken off.
function Shop.List(_, tag, withShares)
	local c = ns.Store and ns.Store.Char()
	local out, gone, gathering, waits = {}, {}, {}, {}
	if not c then return out, gone, gathering, nil, waits end
	-- (One list: the queue's. Every name asks for it.)
	local kind = "queue"
	local need, lines, by = {}, {}, {}
	if ns.Queue then
		for itemID, n in pairs(ns.Queue.Needs()) do
			need[itemID] = n
			lines[itemID] = { queue = n }
		end
		if type(ns.Queue.NeedsByLine) == "function" then
			for line, items in pairs(ns.Queue.NeedsByLine()) do
				for itemID, n in pairs(items) do
					if type(n) == "number" and n > 0 then
						by[itemID] = by[itemID] or {}
						by[itemID][line] = (by[itemID][line] or 0) + n
					end
				end
			end
		end
	end
	-- (A Make X First tool the queue doesn't make (its maker not learned for that step): got, so listed, one.
	-- Route.ToolsToGet; DDS-01 ruling, 2026-12-20.)
	local toolLine = {}
	if ns.Route and ns.Route.ToolsToGet then
		local tools, lineOf = ns.Route.ToolsToGet()
		toolLine = lineOf or toolLine
		for itemID, n in pairs(tools) do
			need[itemID] = (need[itemID] or 0) + n
			lines[itemID] = { queue = need[itemID] }
			local line = lineOf and lineOf[itemID]
			if line then
				by[itemID] = by[itemID] or {}
				by[itemID][line] = (by[itemID][line] or 0) + n
			end
		end
	end
	-- (A removal that has ended: the list needs the item no more, or more than it did then.)
	local removed = Removed(c, kind)
	if removed then
		for itemID, was in pairs(removed) do
			local n = need[itemID]
			if not n or type(was) ~= "number" or n > was then removed[itemID] = nil end
		end
	end
	-- (What the kept routes gather or catch, Route.Gathers by profession, as far as that profession's own route
	-- entries take it: a reminder row, never bought, never in Buy All Needed (DDS-01 ruling 1, 2026-12-20). The
	-- player's own entries, Profit's, and another profession's route entries still buy theirs (H4).)
	local gathers, gathersByLine = {}, {}
	if ns.Route and ns.Route.Gathers then gathers, gathersByLine = ns.Route.Gathers() end
	gathersByLine = gathersByLine or {}
	local routeUse = {}   -- line -> item -> what that line's route entries take
	if next(gathers or {}) and ns.Queue and ns.Queue.Of then
		for _, pair in ipairs(ns.Queue.Of()) do
			local e = pair[1]
			local line = type(e.route) == "table" and (e.route.line or e.line) or nil
			local own = line and gathersByLine[line]
			if own then
				routeUse[line] = routeUse[line] or {}
				for _, m in ipairs(Calc.Materials(e.spell)) do
					if own[m[1]] then routeUse[line][m[1]] = (routeUse[line][m[1]] or 0) + m[2] * e.count end
				end
			end
		end
	end
	-- (An item's gathered share: each profession's plan up to its own entries' use; under a tag, that one's, or with
	-- `every` still each one's.)
	local function Gathered(itemID, byLine, every)
		local n = 0
		for line, use in pairs(routeUse) do
			if (every or tag == nil or line == tag) and use[itemID] then
				local g = math.min(use[itemID], gathersByLine[line][itemID] or 0)
				n = n + g
				if byLine then byLine[line] = g end
			end
		end
		return n
	end
	local entryGather = ns.Preview ~= nil and ns.Preview.On() == true and ns.Queue ~= nil
		and type(ns.Queue.GatherShort) == "function"
	local shares = (withShares and tag == nil and entryGather and type(ns.Queue.Shares) == "function") and {} or nil
	-- An item with something promised, of which `whole` is short and `rest` still is without the promise: what is waited
	-- for, gathered and bought of it (under the tag: its entries' part), and each entry's own rest (EntryShare's).
	local function Allot(itemID, whole, rest)
		local Q, routeBy = ns.Queue, {}
		Gathered(itemID, routeBy, true)
		local function Of(units, covered) return Q and Q.Shares and Q.Shares(itemID, units, covered) or {} end
		local before, after, own = Of(whole), Of(rest), Of(rest, routeBy)
		local waiting, gather, buy = 0, 0, 0
		for i, t in ipairs(before) do
			local e, short, left = t[1], after[i][2], own[i][2]
			whole, rest = whole - t[2], rest - short
			if tag == nil or Q.LineOf(e) == tag then
				if entryGather and Q.Gathers(e, itemID) then left = 0 end
				waiting, gather, buy = waiting + t[2] - short, gather + short - left, buy + left
			end
		end
		-- (Taken by no entry: a tool the route has the player get.)
		if tag == nil or toolLine[itemID] == tag then waiting, buy = waiting + whole - rest, buy + rest end
		return waiting, gather, buy, own
	end
	for itemID, n in pairs(need) do
		local have = Have(itemID)
		local rowBy = by[itemID]
		-- (What this character lacks: an alt's are only mentioned. Just bought, not in the bag
		-- snapshot yet: taken off already.)
		local buy = math.max(0, n - have.mine - Shop.Bought(itemID, have))
		local whole = buy
		if tag ~= nil then
			local share = by[itemID] and by[itemID][tag]
			buy = share and math.min(buy, share) or 0
		end
		local promised = whole > 0 and Shop.Promised(itemID) or 0
		local gather
		if promised > 0 then
			local waiting, own
			waiting, gather, buy, own = Allot(itemID, whole, whole - math.min(whole, promised))
			if shares then shares[itemID] = own end
			-- (What the queue makes itself can go to other entries here than in NeedsByLine: never less needed than is short.)
			local short = waiting + gather + buy
			if tag ~= nil and short > (rowBy and rowBy[tag] or 0) then
				rowBy = {}
				for line, k in pairs(by[itemID] or {}) do rowBy[line] = k end
				rowBy[tag] = short
			end
			if waiting > 0 then
				waits[#waits + 1] = { itemID = itemID, need = n, have = have, buy = 0, waiting = waiting, lines = lines[itemID],
					by = rowBy }
			end
		else
			local routeBy = entryGather and {} or nil
			gather = math.min(buy, Gathered(itemID, routeBy))
			-- (Asked for (Shop.EntryShare, untagged): each queued entry's own shortfall of the item, the same allocation.)
			if shares then shares[itemID] = ns.Queue.Shares(itemID, whole, routeBy) end
			-- (New Layout (Preview): what the player marked Gather on one queued recipe, that entry's shortfall
			-- (Queue.GatherShort), to get, never bought, as the route's; under a tag, that profession's entries'.
			-- Preview off: not read, the list as before. Director decision 4, 2026-12-20.)
			if entryGather and buy > gather then
				gather = gather + math.min(buy - gather, ns.Queue.GatherShort(itemID, whole, tag, routeBy))
			end
			buy = buy - gather
		end
		if gather > 0 then
			gathering[#gathering + 1] = { itemID = itemID, need = n, have = have, buy = 0, gather = gather, lines = lines[itemID],
				by = rowBy }
		end
		if buy > 0 then
			local row = { itemID = itemID, need = n, have = have, buy = buy, lines = lines[itemID], by = rowBy,
				alert = ns.Pages and ns.Pages.AltAlert(have) }
			if removed and removed[itemID] then gone[#gone + 1] = row else out[#out + 1] = row end
		end
	end
	local function most(a, b)
		if a.buy ~= b.buy then return a.buy > b.buy end
		return a.itemID < b.itemID
	end
	table.sort(out, most)
	table.sort(gone, most)
	table.sort(gathering, function(a, b) return a.itemID < b.itemID end)
	table.sort(waits, function(a, b) return a.itemID < b.itemID end)
	return out, gone, gathering, shares, waits
end

-- What buying n of an item costs, at the prices and by the split of the two strips (Calc.Split with its price
-- steps known, else Calc.Unit's one place):
--   { vendor (copper at a vendor, whole lots as Shop.Offer), ah (copper on the Auction House: an estimate),
--     missing (how many of n have no price, or aren't for sale), vendorUnits, ahUnits (how many of n `vendor` and `ah`
--     pay for: with missing they are n) }
-- A vendor with limited stock (Calc.VendorStock) sells one visit's worth: the rest at the Auction House's price,
-- as Calc.BuyCost has it, else missing.
function Shop.BuyPrice(itemID, n)
	local out = { missing = 0, vendorUnits = 0, ahUnits = 0 }
	local atAH, atVendor, known = Calc.Split(itemID, n)
	local unit, src = Calc.Unit(itemID)
	if not known then
		atAH, atVendor = src == "ah" and n or 0, src == "vendor" and n or 0
		out.missing = n - atAH - atVendor
	end
	if atVendor > 0 then
		local stock = Calc.VendorStock and Calc.VendorStock(itemID)
		local here = stock and math.min(atVendor, stock) or atVendor
		local lot = Calc.VendorLot and Calc.VendorLot(itemID) or 1
		out.vendor = math.floor(math.ceil(here / lot) * lot * (Calc.Vendor(itemID) or 0) + 0.5)
		out.vendorUnits = here
		atAH = atAH + atVendor - here
	end
	if atAH > 0 then
		local cost, covered
		if known then
			cost, covered = Calc.AHCost(itemID, atAH)
		else
			local each = src == "ah" and unit or Calc.AH(itemID)
			cost, covered = each and math.floor(each * atAH + 0.5), each and atAH or 0
		end
		if covered > 0 then out.ah, out.ahUnits = cost, covered end
		out.missing = out.missing + atAH - covered
	end
	return out
end

-- The Queue tab's costs: what the queue (tag: one profession's part of it) still needs, from one Shop.List, each
-- bought item priced as the strips price it. Not the strips' totals with Gather It Yourself on: what the player can
-- gather (Pages.Gatherable, the rule of the row's word Gather) is to gather here, whichever recipe needs it, with no
-- price and not in the sum, while the strips still list it to buy. What he answered Buy Instead for on the route is
-- bought and priced. With it off, or that answer, only what the list itself gathers (a recipe's material marked
-- Gather, a kept route's) has no price: that share alone, the rest of the item is bought.
--   { rows = { [itemID] = { need, buy, gather, removed, waiting, and of `buy` Shop.BuyPrice's vendor, ah, missing, vendorUnits,
--     ahUnits } },
--     cost (the sum of the rows' prices), vendorCost, ahCost (its two parts: ahCost is an estimate), ah (an Auction
--     House price is in it), missing (some have none), buying (something is still to buy) }
-- An item with no row is held, or on its way to the bags. removed: taken off the list by the player (still
-- needed, not bought, in no price, as on the strips; one the player can gather too). waiting: promised by an alt's
-- list, not here yet, in no price. The four add up to what the character is short of. nil before this character's
-- holdings are known.
function Shop.QueueCosts(tag)
	if not (ns.Store and ns.Store.Char and ns.Store.Char()) or not (Calc.Split and Calc.Unit) then return nil end
	local out = { rows = {}, cost = 0, vendorCost = 0, ahCost = 0, ah = false, missing = false, buying = false }
	local list, gone, gathering, _, waits = Shop.List(nil, tag)
	local function RowOf(r)
		local row = out.rows[r.itemID]
		if not row then
			row = { need = tag ~= nil and r.by and r.by[tag] or r.need, buy = 0, gather = 0, removed = 0, waiting = 0, missing = 0,
				vendorUnits = 0, ahUnits = 0 }
			out.rows[r.itemID] = row
		end
		return row
	end
	local Gatherable = ns.Pages and ns.Pages.Gatherable
	for _, r in ipairs(gathering) do RowOf(r).gather = r.gather end
	for _, r in ipairs(gone) do RowOf(r).removed = r.buy end
	for _, r in ipairs(waits) do RowOf(r).waiting = r.waiting end
	for _, r in ipairs(list) do
		local row = RowOf(r)
		if Gatherable and Gatherable(r.itemID) then
			row.gather = row.gather + r.buy
		else
			local p = Shop.BuyPrice(r.itemID, r.buy)
			row.buy, row.vendor, row.ah, row.missing = r.buy, p.vendor, p.ah, p.missing
			row.vendorUnits, row.ahUnits = p.vendorUnits, p.ahUnits
			out.buying = true
			out.cost = out.cost + (p.vendor or 0) + (p.ah or 0)
			out.vendorCost, out.ahCost = out.vendorCost + (p.vendor or 0), out.ahCost + (p.ah or 0)
			out.ah = out.ah or p.ah ~= nil
			out.missing = out.missing or p.missing > 0
		end
	end
	return out
end

-- What one queued entry still needs of an item (New Layout (Preview)): its own share of what the whole list
-- buys or gathers, by Queue.Shares' allocation over Shop.List's numbers (the bags, what was just bought, what
-- the queue makes, what the route gathers). The number Pages.Cost's Gather button and "To Gather n" say, and the
-- one Gather takes off the buy list. 0 with the preview off or the entry not queued. DDS-09/10 D7.
-- memo (optional): a table the caller keeps for one paint, so its rows share one Shop.List instead of one each
-- (DDS-15 P4-3: N rows made N rebuilds; measured, tasks/06/profile_entryshare.lua). Same numbers either way.
function Shop.EntryShare(entry, itemID, memo)
	if type(entry) ~= "table" then return 0 end
	local shares
	if type(memo) == "table" and memo.shares ~= nil then
		shares = memo.shares or nil
	else
		local _, _, _, s = Shop.List(nil, nil, true)
		shares = s
		if type(memo) == "table" then memo.shares = s or false end
	end
	local n = 0
	for _, t in ipairs(shares and shares[itemID] or {}) do
		if t[1] == entry then n = n + t[2] end
	end
	return n
end

-- Takes an item off the list ("queue") for this character: true when it was on it. What the list
-- needs of it now is kept, so the removal can end when that grows.
function Shop.Remove(kind, itemID)
	if kind ~= "queue" then return false end
	local c = ns.Store and ns.Store.Char()
	if not c then return false end
	for _, r in ipairs((Shop.List(kind))) do
		if r.itemID == itemID then
			Removed(c, kind, true)[itemID] = r.need
			return true
		end
	end
	return false
end

-- Puts back everything removed from a list; with items ({ [itemID] = true }), those alone: every other removal stays
-- as it was, the need kept with it too.
function Shop.PutBack(kind, items)
	local c = ns.Store and ns.Store.Char()
	if items then
		local t = c and Removed(c, kind)
		if t then
			for itemID in pairs(items) do t[itemID] = nil end
		end
		return
	end
	if c and type(c.removed) == "table" then c.removed[kind] = nil end
end


-- A row showing part of what its item still needs (the Auction House's share, or the vendor's):
-- a view of the list's row with its own buy; everything else reads through. split: "own" (this
-- place's share, listed) or "other" (the other place's, left out here). (As 2.7.0's Part.)
local function Part(r, n, split)
	return setmetatable({ buy = n, split = split }, { __index = r })
end

-- THE SOURCE FILTER. A list's rows for a place ("vendor", with its shelf, or "auction"):
--   shown:  what that place lists;
--   hidden: what it leaves out because it is cheaper at the other kind of place;
--   look:   at a vendor, what has no price from either and this vendor doesn't sell: something
--           to look for on the Auction House (nothing says it is cheaper there).
-- With an item's Auction House price steps known (Calc.Split, from Prices.Steps: "Check Prices",
-- or any search) the item is shared out between the two: the units cheaper than a vendor are the
-- Auction House's, the rest a vendor's. Each place then lists a row for its own share (a Part with
-- that share as its buy) and leaves the other share out (a Part in `hidden`, counted in the "N
-- more are cheaper..." line as one item, whole or in part), so the two strips together ask for
-- the whole and nothing twice. (As 2.7.0's Placed.)
-- Without steps the item is one place's as a whole, by Calc.Unit's cheaper source (kept on the
-- row, r.src: "ah" | "vendor" | nil; a vendor wins over a nearly sold-out auction there): the
-- Auction House leaves out what is cheapest at a vendor (also what only a vendor has a price
-- for); a vendor leaves out what is cheapest on the Auction House, unless this vendor's own price
-- is no higher than that (2.7.0's Shop.AtVendor). An item with no price from either stays on the
-- Auction House's list and is listed at a vendor only when that vendor sells it. What is a
-- vendor's but not sold by this one stays in `shown`: Offer puts it under "Not Sold Here".
function Shop.Sift(list, place, shelf)
	-- (The price now on purpose, not Price Basis: a buy-now decision at today's listings.)
	local shown, hidden, look = {}, {}, {}
	for _, r in ipairs(list) do
		local best, src = Calc.Unit(r.itemID)
		r.src = src
		local atAH, atVendor, known = Calc.Split(r.itemID, r.buy)
		if known then
			local mine, theirs = atAH, atVendor
			if place ~= "auction" then mine, theirs = atVendor, atAH end
			if mine > 0 then shown[#shown + 1] = theirs > 0 and Part(r, mine, "own") or r end
			if theirs > 0 then hidden[#hidden + 1] = mine > 0 and Part(r, theirs, "other") or r end
		elseif place == "auction" then
			if src == "vendor" then hidden[#hidden + 1] = r else shown[#shown + 1] = r end
		elseif src == "ah" then
			local sold = shelf and shelf[r.itemID]
			if type(sold) == "table" and sold.unit and best and sold.unit <= best then
				shown[#shown + 1] = r
			else
				hidden[#hidden + 1] = r
			end
		elseif src == nil and not (shelf and shelf[r.itemID]) then
			look[#look + 1] = r
		else
			shown[#shown + 1] = r
		end
	end
	return shown, hidden, look
end

-- ---------------------------------------------------------------------------------------------
-- What a vendor can sell of it (no game calls from here to "The game's side": tested offline,
-- Tools/tests)
-- ---------------------------------------------------------------------------------------------

-- A list against a vendor's shelf (Shop.Shelf: itemID -> { index, unit, stack, left, maxStack }):
--   here:  { { itemID, r (the list's row), s (the shelf's), want (items needed), lots (whole lots
--            the vendor has for it), count (items those lots hold), price, soldOut, only (items
--            the vendor has, when fewer than needed) } } in list order;
--   away:  the list's rows this vendor doesn't sell;
--   cost:  what everything needed here costs.
function Shop.Offer(list, shelf)
	local here, away, cost = {}, {}, 0
	for _, r in ipairs(list) do
		local s = shelf[r.itemID]
		if not s then
			away[#away + 1] = r
		else
			-- (Sold by the lot: the fewest whole lots that cover the need.)
			local lots = math.ceil(r.buy / s.stack)
			local only
			if s.left and s.left < lots then
				lots = math.max(0, s.left)
				only = lots * s.stack
			end
			local h = { itemID = r.itemID, r = r, s = s, want = r.buy, lots = lots, count = lots * s.stack,
				price = lots * s.unit * s.stack, soldOut = lots == 0, only = only }
			here[#here + 1] = h
			cost = cost + h.price
		end
	end
	return here, away, cost
end

-- What a press buys of `here`, in list order: never more than needed (Offer's whole lots), never
-- more than the vendor has, than `money` pays for, or than `slots` free bag slots hold
-- (stackOf(itemID): how many of it fit one slot; nil for either = not counted).
--   picks: { { itemID, s, lots, count, price } };
--   out:   what was left out: { { itemID, count (items still needed), why = "stock" | "gold" | "bags" } };
--   total: what the picks cost.
function Shop.Picks(here, money, slots, stackOf)
	local picks, out, total = {}, {}, 0
	for _, h in ipairs(here) do
		local lots, why = h.lots, nil
		local lot = h.s.unit * h.s.stack
		if h.lots * h.s.stack < h.want then why = "stock" end
		if lots > 0 and lot > 0 then
			local can = math.floor(money / lot + 1e-6)
			if can < lots then lots, why = can, "gold" end
		end
		local per = slots and stackOf and stackOf(h.itemID) or nil
		if lots > 0 and per and per > 0 then
			-- (A slot takes `per` of it; partly filled stacks in the bags are not counted on.)
			local fit = math.floor(slots * per / h.s.stack)
			if fit < lots then lots, why = fit, "bags" end
		end
		if lots > 0 then
			local price = lots * lot
			picks[#picks + 1] = { itemID = h.itemID, s = h.s, lots = lots, count = lots * h.s.stack, price = price }
			money = money - price
			total = total + price
			if per and per > 0 then slots = slots - math.ceil(lots * h.s.stack / per) end
		end
		local missing = h.want - lots * h.s.stack
		if missing > 0 then out[#out + 1] = { itemID = h.itemID, count = missing, why = why or "stock" } end
	end
	return picks, out, total
end

-- The purchases for `picks`: { { index, quantity (nil: one lot), itemID, count, price } }. A lot a
-- call for goods sold in lots; single goods in calls of at most the vendor's cap a purchase.
function Shop.Calls(picks)
	local calls = {}
	for _, p in ipairs(picks) do
		local s = p.s
		if s.stack > 1 then
			for _ = 1, p.lots do
				calls[#calls + 1] = { index = s.index, itemID = p.itemID, count = s.stack, price = s.unit * s.stack }
			end
		else
			local left = p.count
			local most = math.max(1, s.maxStack or 1)
			while left > 0 do
				local q = math.min(left, most)
				calls[#calls + 1] = { index = s.index, quantity = q, itemID = p.itemID, count = q, price = s.unit * q }
				left = left - q
			end
		end
	end
	return calls
end

-- ---------------------------------------------------------------------------------------------
-- The game's side of buying
-- ---------------------------------------------------------------------------------------------
-- THE RULES OF BUYING. Whatever is pressed, however fast, with a mouse or a controller, and
-- whenever the bags, the gold or the vendor change under it, these hold; each is kept in ONE place,
-- named here, and Tools/tests/test_buysafety.lua plays each of them against a vendor that raises
-- on any purchase the game would refuse:
--   1. NEVER MORE THAN NEEDED ............ NextCall. No purchase is made from a number worked out
--      earlier (not at the press, not when the list was drawn, not for the question): the size of
--      every single purchase is worked out just before it is made, from what the queue needs
--      now, less what this character holds now, less what is in flight (rule 5), on
--      the shelf as it stands now. Goods sold in lots are the one case that can end over the
--      number: the game sells no part of a lot, so a need of 3 from lots of 5 buys one lot.
--      The need is that of the list the press was made on (the run carries it, and its tag), and
--      a Buy All Needed run buys nothing the source filter leaves out,
--      looked at again before every purchase.
--   2. NEVER MORE THAN THE PRESS SHOWED ... NextCall's cap and budget. A run buys of each item at
--      most the number, and in all at most the gold, that were worked out at its press (what the
--      row or the question said), even if the need grows while it runs or the other list is
--      picked under it: the run goes on with the list of its press and that press's numbers.
--   3. ONLY AT THE VENDOR OF THE PRESS .... Live. Every visit to a vendor has a number (session:
--      one more on every MERCHANT_SHOW and every MERCHANT_CLOSED, the two events the game's own
--      vendor window opens and closes on: Blizzard_APIDocumentationGenerated/
--      MerchantFrameDocumentation.lua:96, 112; Daylight UI's the same, DaylightUI/Npc/Window.lua:
--      692-696). A press, a question and a run carry the number they began in, and nothing is
--      bought under another: a run whose vendor closed is dead for good, also when another
--      vendor opens in the same moment and sells the same goods in the same slot.
--   4. ONE RUN AT A TIME .................. Begin. There is one `run`; while it is set, every
--      press is refused. It stays set until one STEP after its last purchase, so a second press
--      that comes faster than the step timer finds it set, and one that comes later finds the
--      purchase in flight (rule 5) and nothing left to buy.
--   5. LATE BAGS .......................... Shop.Bought (the ledger above Shop.List). A purchase
--      counts as held from the moment it is made until the bag snapshot shows it, however late
--      that is read and whatever else makes it be read in between.
-- What is not ours to rule: a purchase the server takes more than FLIGHT (10) seconds to put in
-- the bags is forgotten by rule 5 (it could not be told from one the server refused).

local merchantOpen = false

-- What this vendor sells: itemID -> { index, unit, stack, left (lots; nil: no limit), maxStack }.
function Shop.Shelf()
	local out = {}
	local n = GetMerchantNumItems and GetMerchantNumItems() or 0
	for i = 1, n do
		local itemID = GetMerchantItemID and GetMerchantItemID(i)
		if itemID then
			local price, stack, avail, buyable, extended
			-- (C_MerchantFrame.GetItemInfo(index) -> MerchantItemInfo: price, stackCount, numAvailable,
			-- isPurchasable, hasExtendedCost: MerchantFrameDocumentation.lua:27, 126-140.)
			local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
			if type(info) == "table" then
				price, stack, avail, buyable, extended = info.price, info.stackCount, info.numAvailable,
					info.isPurchasable, info.hasExtendedCost
			elseif GetMerchantItemInfo then
				local _, _, p, q, a, b, _, e = GetMerchantItemInfo(i)
				price, stack, avail, buyable, extended = p, q, a, b, e
			end
			-- (Only gold prices: an item that costs tokens or currency isn't bought from here.)
			if price and price > 0 and buyable ~= false and not extended then
				stack = math.max(1, stack or 1)
				out[itemID] = { index = i, unit = price / stack, stack = stack,
					left = (avail and avail >= 0) and avail or nil,
					maxStack = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or stack }
			end
		end
	end
	return out
end

-- Free slots in your ordinary bags (a bag for one kind of goods, its family not 0, isn't counted),
-- or nil when the game can't say.
local function FreeSlots()
	local get = C_Container and C_Container.GetContainerNumFreeSlots
	if type(get) ~= "function" then return nil end
	local free = 0
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local ok, n, family = pcall(get, bag)
		if ok and type(n) == "number" and (family == nil or family == 0) then free = free + n end
	end
	return free
end

-- How many of an item fit one bag slot, or nil while the game doesn't know the item yet (then its
-- bag room isn't counted, and the game's own "inventory is full" stops a purchase that doesn't fit).
local function StackOf(itemID)
	-- (C_Item.GetItemMaxStackSizeByID(itemInfo) -> stackSize or nil: ItemDocumentation.lua:816.)
	local get = C_Item and C_Item.GetItemMaxStackSizeByID
	if type(get) ~= "function" then return nil end
	local ok, n = pcall(get, itemID)
	return ok and type(n) == "number" and n > 0 and n or nil
end

local function Money() return GetMoney and GetMoney() or 0 end

local WHY = { gold = L["not enough gold"], stock = L["the vendor has no more"], bags = L["no bag space"] }

local function Name(itemID)
	return Calc.ItemInfo(itemID) or ns.ItemNameOf(itemID) or L["Item %d"]:format(itemID)
end

-- Says in chat what a press left out, and why.
local function SayLeftOut(out)
	if #out == 0 then return end
	local parts = {}
	for i, o in ipairs(out) do
		if i > 6 then
			parts[#parts + 1] = L["+%d more"]:format(#out - 6)
			break
		end
		parts[#parts + 1] = L["%s x %d (%s)"]:format(Name(o.itemID), o.count, WHY[o.why] or WHY.stock)
	end
	ns.Print(L["Left out: %s."]:format(table.concat(parts, ", ")))
end

local session = 0          -- the vendor visit (rule 3)
local run                  -- the one buy run under way, or nil (rule 4)
-- What holds for one visit to a vendor, and for one to the Auction House: reveal (the rows the
-- source filter left out are shown), look (so are the ones to look for on the Auction House).
local visit = { vendor = {}, auction = {} }
function Shop.Buying() return run ~= nil end

-- RULE 3, ONLY AT THE VENDOR OF THE PRESS: whether `r` is the run under way, at the vendor visit
-- it began in, with that vendor still open. Asked before every purchase.
local function Live(r)
	return r ~= nil and r == run and merchantOpen and r.session == session
end

-- A vendor opened (open) or closed: another visit. A run of the last one is dead from here on
-- (its timer finds Live false and does nothing more); it says nothing in chat.
local function NewSession(open)
	session = session + 1
	merchantOpen = open
	run = nil
	visit.vendor = {}
end

-- Some of an item a run did not get to: added to what the press already left out of it (the two
-- never overlap: the press's count is what it could not pick, this is what it picked and missed).
local function Missed(out, itemID, count, why)
	for _, o in ipairs(out) do
		if o.itemID == itemID then
			o.count = o.count + count
			return
		end
	end
	out[#out + 1] = { itemID = itemID, count = count, why = why }
end

-- RULES 1 AND 2, NEVER MORE THAN NEEDED / THAN THE PRESS SHOWED: the next purchase of an item, or
-- nil (and why, when something of it is still needed: "stock", "gold" or "bags"). Everything is
-- read now: the need (Shop.List: the queue's, less what this character holds, less what is
-- in flight), the shelf (which slot holds the item now, its price, stock and cap), the gold and
-- the bag space. cap: how many of it this run may still buy; budget: the gold it may still spend.
-- kind: the list the run's press was made on ("queue"); tag:
-- the profession tag it was made under (nil: none), whichever is picked now. mode: what of the
-- item the run buys, looked at again here as prices stand now (Shop.Sift): "all" (a Buy All Needed
-- run) and "row" (a listed row's press) buy this vendor's share of it, which is all of it unless
-- its price steps say some is cheaper on the Auction House, and nothing once the filter leaves it
-- out; "extra" (a press on a row the player asked to see) buys the share the filter left out.
-- No such share: nil, and no reason, as for an item no longer needed. An item the player removed
-- from the list since the press is not on Shop.List's rows any more: nil the same way.
-- Returns { index, quantity (nil: one lot), itemID, count, price }.
local function NextCall(itemID, cap, budget, kind, mode, tag)
	local row
	for _, r in ipairs((Shop.List(kind, tag))) do
		if r.itemID == itemID then
			row = r
			break
		end
	end
	if not row then return nil end
	local s = Shop.Shelf()[itemID]
	if not s then return nil, "stock" end
	local shown, hidden = Shop.Sift({ row }, "vendor", { [itemID] = s })
	if mode == "extra" then row = hidden[1] else row = shown[1] end
	if not row then return nil end
	local here = Shop.Offer({ row }, { [itemID] = s })
	local picks, out = Shop.Picks(here, math.min(Money(), budget), FreeSlots(), StackOf)
	local call = Shop.Calls(picks)[1]
	if not call then return nil, out[1] and out[1].why or "stock" end
	if call.count > cap then
		-- (A lot larger than the press counted on: the shelf changed under the run.)
		if not call.quantity then return nil, "stock" end
		call.quantity, call.count, call.price = cap, cap, s.unit * cap
	end
	return call
end

local function Finish(r)
	if run == r then run = nil end
	SayLeftOut(r.out)
	Shop.Refresh()
end

-- One purchase of the run, then the next a STEP later (both references' pace: the header). The
-- first is made inside the press. The run ends one STEP after its last purchase (rule 4).
local function Step(r)
	if not Live(r) then return end
	while true do
		local w = r.want[r.at]
		if not w then return Finish(r) end
		local call, why
		if w.left > 0 then call, why = NextCall(w.itemID, w.left, r.budget, r.kind, r.mode, r.tag) end
		if call then
			-- (BuyMerchantItem(index [, quantity]): the header. Guarded, so an error can never
			-- leave the run set; Professionally Lost calls it guarded too, UI/Buying.lua:155-159,
			-- 186-196.)
			local ok, err
			if call.quantity then
				ok, err = pcall(BuyMerchantItem, call.index, call.quantity)
			else
				ok, err = pcall(BuyMerchantItem, call.index)
			end
			if not ok then
				geterrorhandler()(err)
				return Finish(r)
			end
			NoteBought(w.itemID, call.count)
			w.left = w.left - call.count
			r.budget = r.budget - call.price
			C_Timer.After(STEP, function() Step(r) end)
			return
		end
		if w.left > 0 and why then Missed(r.out, w.itemID, w.left, why) end
		r.at = r.at + 1
	end
end

-- RULE 4, ONE RUN AT A TIME: begins a run, unless one is under way or the vendor is not the one
-- of the press any more (token: the visit's number at the press, rule 3). only: one item (a row),
-- nil for everything needed here. What it may buy is worked out here, at the press (or at the
-- question's Yes): in list order, what your gold, the vendor's stock and your bags allow.
-- kind: the list of the press ("queue"), tag: the profession tag of the press (nil:
-- none); the run keeps both, whichever are picked later, so it never grows past what its press
-- showed. Everything needed here is what the source filter lists (Shop.Sift) of what is on the
-- list (not removed from it), each item with this vendor's share of it. One item (only) is its
-- listed share, or, with extra, the share the filter left out, but that only while the player has
-- those rows shown (this visit's `reveal`).
local function Begin(token, only, kind, tag, extra)
	if run ~= nil or not merchantOpen or token ~= session then return false end
	if kind ~= "queue" then return false end
	local shelf = Shop.Shelf()
	local shown, hidden = Shop.Sift((Shop.List(kind, tag)), "vendor", shelf)
	local here = Shop.Offer(shown, shelf)
	if only then
		local from = here
		if extra then from = visit.vendor.reveal and (Shop.Offer(hidden, shelf)) or {} end
		local one = {}
		for _, h in ipairs(from) do
			if h.itemID == only then one[1] = h end
		end
		here = one
	end
	local picks, out, total = Shop.Picks(here, Money(), FreeSlots(), StackOf)
	if #picks == 0 then
		SayLeftOut(out)
		return false
	end
	local r = { session = session, want = {}, out = out, budget = total, at = 1, kind = kind, tag = tag,
		mode = only == nil and "all" or (extra and "extra" or "row") }
	for i, p in ipairs(picks) do r.want[i] = { itemID = p.itemID, left = p.count } end
	run = r
	Step(r)
	Shop.Refresh()
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Helpers of every strip
-- ---------------------------------------------------------------------------------------------

-- Whether DaylightUI's bags list every character's holdings under an item's tooltip: DaylightUI
-- 1.8.3 or later, its Bags module on and its bank and alts viewer not switched off. When that can't
-- be told for sure, no: then our own line stays.
local function AtLeast(version, want)
	if type(version) ~= "string" then return false end
	local a = { version:match("^(%d+)%.(%d+)%.?(%d*)") }
	if not a[1] then return false end
	for i = 1, 3 do
		local x, y = tonumber(a[i]) or 0, want[i]
		if x ~= y then return x > y end
	end
	return true
end

-- Whether the Daylight UI installed is at least `want` ({ major, minor, patch }), by its .toc
-- version ("2.0", "1.9.6"). When that can't be read, no. (As 2.5.3 on main.)
local function DaylightAtLeast(want)
	local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
	if type(meta) ~= "function" then return false end
	local ok, version = pcall(meta, "DaylightUI", "Version")
	return ok and AtLeast(version, want)
end

local function DuiListsHoldings()
	if not DaylightAtLeast({ 1, 8, 3 }) then return false end
	local on, bags = pcall(API.IsModuleEnabled, "Bags")
	if not on or not bags then return false end
	local got, viewer = pcall(API.GetSetting, "Bags", "viewer.enabled")
	if not got then return false end
	-- (Its "Item counts on tooltips" switch off: it adds nothing, DaylightUI_Bags\Saved.lua:265.)
	local read, counts = pcall(API.GetSetting, "Bags", "viewer.tipCounts")
	if read and counts == false then return false end
	return viewer ~= false
end

-- The tooltip of a list row (extra to the row, which says everything needed to act): the item,
-- then what the queue needs of it and what you hold.
-- more(tip): lines of the strip's own after those (the Auction House's price steps).
local function RowTip(r, more)
	return function(tip)
		tip:SetItemByID(r.itemID)
		tip:AddLine(" ")
		for _, n in pairs(r.lines or {}) do
			tip:AddDoubleLine(L["Crafting Queue"], tostring(n), Color("LABEL"))
		end
		local where, have = nil, nil
		if ns.Pages then where, have = ns.Pages.HaveText(r.itemID) end
		-- DaylightUI's bags (1.8.3) add every character's bags and bank to an item's tooltip when an
		-- alt holds it in theirs, and from 2.1.1 also when only your own bank or the account's holds
		-- some (2.1.1 DaylightUI_Bags\Saved.lua:259-273; 2.0 asked for an alt, :266-271): then only
		-- the mail is said here, which DaylightUI doesn't count.
		local listed = (have and have.altHeld or 0) > 0
			or ((have and have.bank or 0) > 0 and DaylightAtLeast({ 2, 1, 1 }))
		if where then where = L["On Hand: %s"]:format(where) end
		if where and have and listed and DuiListsHoldings() then
			-- (A part of what is on hand: without the name of the whole.)
			where = have.mail > 0 and L["In Mail %d"]:format(have.mail) or nil
		end
		if where then tip:AddLine(where, Color("TEXT")) end
		if more then more(tip) end
	end
end

-- The lines an Auction House row's tooltip adds when the item's price steps are known: the steps
-- buying r.buy of it takes (the first few, then how many more), the average for one, a warning
-- when there aren't that many, and when the prices were read. (As 2.7.0's.)
local STEP_LINES = 4
local function StepLines(r)
	return function(tip)
		local cost, covered, known, used = Calc.AHCost(r.itemID, r.buy)
		if not known then return end
		tip:AddLine(" ")
		for i = 1, math.min(#used, STEP_LINES) do
			tip:AddLine(L["%d at %s Each"]:format(used[i].q, Calc.Money(used[i].p)), Color("TEXT"))
		end
		if #used > STEP_LINES then
			local rest = #used - STEP_LINES
			tip:AddLine(Plural(rest, "And %d More Step", "And %d More Steps"):format(rest), Color("LABEL"))
		end
		if covered > 0 then tip:AddLine(L["Average Estimate: %s Each"]:format(Calc.Money(cost / covered)), Color("TEXT")) end
		if covered < r.buy then tip:AddLine(L["Only %d for Sale"]:format(covered), Color("WARN")) end
		local steps = Calc.Steps(r.itemID)
		if steps then tip:AddLine(L["Prices Checked %s"]:format(Doc.AgoLabel(steps.at)), Color("LABEL")) end
	end
end

-- An Auction House row's tooltip line for a price seen over a day ago (Calc.Stale), with Check
-- Prices to read it again. After StepLines (which adds nothing then: a stale price has no steps).
-- Past three days (Calc.Grade "old": too old to plan with) the line says so instead.
local function StaleLine(r, more)
	return function(tip)
		if more then more(tip) end
		local old, age = Calc.Stale(r.itemID)
		if old and ns.Pages then
			local grade = type(Calc.Grade) == "function" and Calc.Grade(age, false) or nil
			if grade == "old" or grade == "none" then
				tip:AddLine(L["Too Old to Plan With (Seen %s)"]:format(Doc.AgoLabel(time() - (age or 0))), Color("WARN"))
			else
				tip:AddLine(ns.Pages.StaleText(age), Color("WARN"))
			end
			tip:AddLine(L["Check Prices or browse the Auction House to update it."], Color("TEXT"))
		end
	end
end

local function Visible(f)
	if type(f) ~= "table" or not f.IsVisible or not f:IsVisible() then return false end
	if f.GetEffectiveAlpha and f:GetEffectiveAlpha() < 0.05 then return false end
	local left = f:GetLeft()
	return left ~= nil and left > -200
end

-- The first of the hosts on show: the frame, and its kind ("daylight": a window in Daylight UI's
-- shell, whose border a docked strip shares; "game": the game's own).
local function FirstShown(list)
	for _, h in ipairs(list) do
		local ok, f = pcall(h[1])
		if ok and Visible(f) then return f, h[2] end
	end
end

-- What is remembered, account-wide: which strips' lists are open and the "Not Sold Here" fold.
local function Saved()
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	local db = DaylightRecipesDB
	-- (2.5's panels folded to a tab, kept here: the strips have none.)
	db.shopFolds = nil
	db.shop = type(db.shop) == "table" and db.shop or {}
	-- (The pick between the Queue List and the Guide List, which went with the Leveling Guide.)
	db.shop.pick = nil
	return db.shop
end

-- The one list.
local KIND = "queue"

-- (Small chips, for the list's head: 20 tall, 12 wider than their words, 4 apart. The head is two
-- short lines at most where the tags fit one line: the tags, Check Prices.)
local CHIPS = { height = 20, gap = 4, pad = 12 }

-- THE PROFESSION TAGS, at the top of the list: "All", then one for each profession the list on show has
-- something to buy for (rows' `by`), by name. Only where there are two or more professions. A
-- press on one shows only that profession's items, each with that profession's share; the one
-- picked is lit; a press on it again, or on All, shows everything. The pick is remembered
-- account-wide beside the list's (DaylightRecipesDB.shop.tag: the profession's line) and is the
-- same on both strips; where the list on show has no tag for it, All shows and the pick is kept.
local function ProfName(line)
	local name = ns.Tips and ns.Tips.LineName and ns.Tips.LineName(line)
	return type(name) == "string" and name or tostring(line)
end

-- The professions of a list's rows: { { line, name } } by name.
local function Tags(list)
	local seen, out = {}, {}
	for _, r in ipairs(list) do
		for line in pairs(r.by or {}) do
			if not seen[line] then
				seen[line] = true
				out[#out + 1] = { line = line, name = ProfName(line) }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return tostring(a.line) < tostring(b.line)
	end)
	return out
end

-- The tag in force for those tags: the remembered one where it is among them, else none (All).
local function Tagged(tags)
	if #tags < 2 then return nil end
	local want = Saved().tag
	if want == nil then return nil end
	for _, t in ipairs(tags) do
		if t.line == want then return want end
	end
	return nil
end

local function TagRow(d, tags, tag, onTag)
	if #tags < 2 then return end
	local buttons = { { text = L["All"], min = 32, active = tag == nil, onClick = function() onTag(nil) end } }
	for _, t in ipairs(tags) do
		local line = t.line
		buttons[#buttons + 1] = { text = t.name, min = 32, active = line == tag, onClick = function() onTag(line) end }
	end
	-- (Doc's line of buttons puts one that doesn't fit on a new line: the tags wrap, none is cut.)
	d:Buttons(buttons, nil, CHIPS)
end

-- One quiet line at a list's end: what was left out or removed, and what a press does about it.
-- open: true / false for a line that shows and hides rows (its right word says which), nil for
-- one that only acts.
local function QuietRow(d, text, open, onPress)
	local right
	if open ~= nil then right = open and L["Hide"] or L["Show"] end
	d:Row({ left = text, leftInk = "LABEL", right = right, rightInk = "LABEL",
		onClick = function()
			onPress()
			ns.Pad.Settle()
		end })
end

-- A window's main action in DaylightUI's look (its Accept, Create, Train): a lifted band, green
-- text and two lights circling its edge. Only with a DaylightUI that has it (1.8 on).
local function Main(button)
	if type(API.MainButton) == "function" then pcall(API.MainButton, button, true) end
end

local function Hex(ink)
	return Doc.Hex(Color(ink))
end

-- Whether a frame wears Daylight UI's shell with a border itself: true / false, or nil when that
-- can't be asked. Daylight UI's own windows do (Windows/Frame.lua:295), and so may a game window its
-- Skins module dressed. Style.GetShell is not part of its API (Style.lua:988; its own threat meter
-- asks the same of its host, ThreatMeter.lua:458), so it is read guarded, never called to change
-- anything, and without it the host's kind decides.
local function Shelled(frame)
	local D = _G.DaylightUI
	local style = type(D) == "table" and D.Style
	local get = type(style) == "table" and style.GetShell
	if type(get) ~= "function" then return nil end
	local ok, shell = pcall(get, frame)
	if not ok then return nil end
	if type(shell) ~= "table" then return false end
	return not (type(shell.opts) == "table" and shell.opts.noBorder == true)
end

-- How far a strip tucks into a host in Daylight UI's shell, so the two share one border line, the
-- way Daylight UI's threat meter hangs on its damage meter (DaylightUI_InfoPanel/ThreatMeter.lua:
-- 455-466: moved in by the host's border). The border's thickness is the player's setting, in
-- screen pixels ("general" > borderPx, default 8: DaylightUI/DB.lua:52; read the sanctioned way,
-- API.GetSetting); a screen pixel is 768 / the screen's height at scale 1 (DaylightUI/Pixel.lua:
-- 11-28; GetPhysicalScreenSize: ScreenDocumentation.lua:19). A host without that shell (the game's
-- own windows, undressed) has no such border: docked at its edge with no gap and no overlap.
-- A shell can have a border thickness of its own (Style.lua:994-1003: its opts.borderPx, a number
-- or a function of the general one), and Daylight UI's own docking asks the host for it
-- (Style.BorderPx(h): ThreatMeter.lua:420, 459): asked the same way here, guarded like GetShell
-- (it is not part of the API either), with the general setting as the fallback.
local function Seam(host, kind)
	local shelled = Shelled(host)
	if shelled == nil then shelled = kind == "daylight" end
	if not shelled then return 0 end
	local px
	local D = _G.DaylightUI
	local style = type(D) == "table" and D.Style
	local own = type(style) == "table" and style.BorderPx
	if type(own) == "function" then
		local got, value = pcall(own, host)
		if got and type(value) == "number" then px = value end
	end
	if px == nil then
		local ok, value = pcall(API.GetSetting, "general", "borderPx")
		if ok then px = value end
	end
	if type(px) ~= "number" or px <= 0 then return 0 end
	local height
	if type(GetPhysicalScreenSize) == "function" then
		local _, h = GetPhysicalScreenSize()
		height = h
	end
	if type(height) ~= "number" or height <= 0 then return 0 end
	local scale = host:GetEffectiveScale()
	if type(scale) ~= "number" or scale <= 0 then return 0 end
	return px * 768 / height / scale
end
Shop.Seam = Seam   -- (UI/StageStrip.lua's too)

-- ---------------------------------------------------------------------------------------------
-- A strip: a lead ("3 Needed Here"), a cost, a note that drops first, List, one main button
-- ---------------------------------------------------------------------------------------------

local strips = {}

local function Width(fs)
	if not fs:IsShown() then return 0 end
	local w = fs:GetStringWidth()
	return type(w) == "number" and math.ceil(w) or 0
end

-- Lays the strip's pieces out in the width it has: everything on one row; else without the note
-- (it drops first); else the words above the buttons; else, where the words are wider than the
-- strip (the game's 336-wide vendor window with "You Have ..." in the cost), the cost on a row of
-- its own under the lead, without its "You Have" half if even that is too wide; else each button
-- on a row of its own. Nothing is ever cut: the strip grows down instead. `fit`: the strip is as
-- wide as its pieces (beside a host, where no width is given).
local function Layout(s)
	local lead, cost, note = s.lead, s.cost, s.note
	note:SetShown(s.noteText ~= nil)
	-- (From the whole cost each time: a wider host gets the "You Have" half back.)
	cost:SetText(s.costText or "")
	local lw, cw, nw = Width(lead), Width(cost), s.noteText and Width(note) or 0
	local listW = s.listButton:GetWidth()
	local mainW = s.main:IsShown() and s.main:GetWidth() or 0
	-- (A second button, between List and the main one: Check Prices where Auctionator List is the
	-- main one. Only ever kept on a strip of one row: Show takes it away again otherwise.)
	local secondW = s.second:IsShown() and s.second:GetWidth() or 0
	local buttons = listW + (secondW > 0 and GAP + secondW or 0) + (mainW > 0 and GAP + mainW or 0)
	local words = lw + (cw > 0 and 12 + cw or 0)
	local wide = s.fit and math.huge or (s.wide or 0)
	-- A compact strip (the Auction House's, at its host's bottom right corner): as wide as its
	-- one row needs and never wider than the host. Its note comes along only while the strip
	-- then still ends right of the host's middle (a note that must be seen, s.noteMust: how far
	-- a check of prices is, up to the host's whole width). Where even the row without the note
	-- is wider than the host, it is as wide as the host and laid out like any strip of that
	-- width: nothing is cut for being compact.
	if s.compact then
		local one = EDGE + words + 16 + buttons + GAP
		if s.steady then
			-- (Steady, the Auction House's (owner, 2026-12-15: a profession tag picked must not change
			-- its size): as wide as its widest row could be, under All or any tag (s.steady.leads),
			-- with the whole list's cost; the note comes along only where it fits in that.)
			local keep, widest = lead:GetText(), lw
			for _, t in ipairs(s.steady.leads or {}) do
				lead:SetText(t)
				widest = math.max(widest, Width(lead))
			end
			lead:SetText(keep)
			local cwMost = cw
			if s.steady.cost then
				cost:SetText(s.steady.cost)
				cwMost = math.max(cwMost, Width(cost))
				cost:SetText(s.costText or "")
			end
			one = math.max(one, EDGE + widest + (cwMost > 0 and 12 + cwMost or 0) + 16 + buttons + GAP)
			-- (A check under way: its note is never dropped, so the strip makes room for it while it runs.)
			if s.noteMust and nw > 0 then one = one + 12 + nw end
			wide = math.min(wide, one)
		else
			local all = one + (nw > 0 and 12 + nw or 0)
			local noteRoom = s.noteMust and wide or wide / 2
			wide = (all <= noteRoom and all) or (one <= wide and one) or wide
		end
		s:SetWidth(wide)
	end
	local rows, showNote, stacked, costRow
	showNote = nw > 0
	if s.fit then
		-- (Beside its host: the words above the buttons, as wide as the wider of the two.)
		rows, showNote = 2, false
		s:SetWidth(math.max(EDGE + words + EDGE, GAP + buttons + GAP))
	elseif EDGE + words + (nw > 0 and 12 + nw or 0) + 16 + buttons + GAP <= wide then
		rows = 1   -- (all of it on one row)
	elseif EDGE + words + 16 + buttons + GAP <= wide then
		rows, showNote = 1, false
	else
		if cw > 0 and EDGE + words + EDGE > wide then
			if EDGE + cw + EDGE > wide and s.costShort and s.costShort ~= s.costText then
				cost:SetText(s.costShort)
				cw = Width(cost)
				words = lw + 12 + cw
			end
			costRow = EDGE + words + EDGE > wide
		end
		local first = costRow and lw or words
		showNote = nw > 0 and EDGE + first + 12 + nw + EDGE <= wide
		stacked = GAP + buttons + GAP > wide and mainW > 0
		rows = 1 + (costRow and 1 or 0) + (stacked and 2 or 1)
	end
	note:SetShown(showNote)
	lead:ClearAllPoints()
	cost:ClearAllPoints()
	note:ClearAllPoints()
	s.listButton:ClearAllPoints()
	s.main:ClearAllPoints()
	s.second:ClearAllPoints()
	if rows == 1 then
		lead:SetPoint("LEFT", s, "LEFT", EDGE, 0)
	else
		lead:SetPoint("LEFT", s, "TOPLEFT", EDGE, -14)
	end
	if costRow then
		cost:SetPoint("LEFT", s, "TOPLEFT", EDGE, -42)
	else
		cost:SetPoint("LEFT", lead, "RIGHT", 12, 0)
	end
	note:SetPoint("LEFT", (cw > 0 and not costRow) and cost or lead, "RIGHT", 12, 0)
	-- (Where the second button stands when it shows: left of the main one, List left of it.)
	s.second:SetPoint("RIGHT", s.main, "LEFT", -GAP, 0)
	if rows == 1 then
		s.main:SetPoint("RIGHT", s, "RIGHT", -GAP, 0)
		if secondW > 0 then
			s.listButton:SetPoint("RIGHT", s.second, "LEFT", -GAP, 0)
		elseif mainW > 0 then
			s.listButton:SetPoint("RIGHT", s.main, "LEFT", -GAP, 0)
		else
			s.listButton:SetPoint("RIGHT", s, "RIGHT", -GAP, 0)
		end
	elseif stacked then
		s.main:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -GAP, 4)
		s.listButton:SetPoint("BOTTOMRIGHT", s.main, "TOPRIGHT", 0, 4)
	else
		s.main:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -GAP, 4)
		if mainW > 0 then
			s.listButton:SetPoint("RIGHT", s.main, "LEFT", -GAP, 0)
		else
			s.listButton:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -GAP, 4)
		end
	end
	-- (One row: 32. Else 28 a row: the words, the cost when it has its own, the buttons, and one
	-- more when each button has its own.)
	s:SetHeight(rows == 1 and STRIP_H or (rows * 28))
	s.rows, s.costRow = rows, costRow or false
end

-- Where a strip's list goes and how tall it is. The list is a head that stays put (the
-- profession tags, Check Prices: `head` tall, 0 for a list without one) over the rows,
-- which scroll only when there are more of them than fit. The list is as tall as its head and
-- all of its rows where there is room for that (sixteen rows at most: LIST_MOST); six rows, or
-- all of fewer, is the least it is given (LIST_ROWS), and what it shows always ends on a whole
-- row (PlaceList cuts at a row's foot). The head never takes from the rows.
-- THE RIGHT CORNER, the same on every window and for every player: the list hangs from the
-- strip's right end, which is the host's bottom right corner, its right edge on the host's.
--   "below": under the strip, while the head and six rows (or all of them) fit above the screen's
--            foot;
--   "right": else beside the host's right edge, its foot level with the host's foot, where the
--            screen has the list's width there;
--   "up":    else upward from the strip's top, over the host's lower RIGHT corner: only ever on
--            the player's own press of List, and List again puts it away.
-- Never left of the host, and never over its lower left: what a player keeps at the bottom left
-- of the screen (the chat) is neither covered by the list nor covers it.
-- Plain sums, so the tests check them:
--   want: the height the rows ask for; below: the room under the strip (nil: not known, taken as
--   enough); right: the room beside the host; up: from the list's foot to the screen's top.
--   (left: the room on the host's left. Not used any more: the list never goes there. Kept in
--   its place so a caller's numbers still mean what they did.)
-- Returns "below" | "right" | "up", and the list's height (head and rows).
-- (rowH: one row's height, ROW_H when left out; ROW_H2 for a list of two-line rows.)
function Shop.ListPlace(want, below, right, left, up, head, rowH)   -- luacheck: ignore 212
	head = head or 0
	rowH = rowH or ROW_H
	-- (All the rows where there is room for them, LIST_MOST at most; six, or all of fewer, at least.)
	local full = head + math.min(want, 16 + LIST_MOST * rowH)
	local least = head + math.min(want, 16 + LIST_ROWS * rowH)
	if below == nil or below >= least then return "below", math.min(full, below or full) end
	-- (Beside the host the list stands on the host's foot: never taller than the screen above it.)
	if (right or 0) >= LIST_W then return "right", math.min(full, up or full) end
	-- (Over the host's corner: six rows and a part at most, to cover no more of it than that.)
	return "up", math.min(head + math.min(want, 16 + (LIST_ROWS + 1) * rowH), up or math.huge)
end

-- Where the strip itself goes at a host that may leave no room under it (Daylight UI 2.0's
-- Auction House window: 620 tall from 116 down, so 32 are left on a 768-high UI space and fewer
-- when the window is scaled up or dragged down). tall: the strip's height less what it tucks into
-- the host; below: the room under the host; right: the room beside it. Under the host while it
-- fits there; else against the host's right edge at its foot, where a strip's width (the list's,
-- at most) fits; else under it all the same, held on the screen by its clamp, which then lays it
-- over the host's lowest edge. Returns "below" | "side".
function Shop.StripPlace(tall, below, right)
	if below == nil or below >= tall then return "below" end
	if (right or 0) >= LIST_W then return "side" end
	return "below"
end

-- A number a frame answers about its place, or nil (a frame not laid out yet answers nothing).
local function Edge(frame, method)
	local fn = frame and frame[method]
	if type(fn) ~= "function" then return nil end
	local v = fn(frame)
	return type(v) == "number" and v or nil
end

-- The list placed for the room there is (Shop.ListPlace). The strip is at its host's effective
-- scale (Dock), so the host's, the strip's and the list's numbers are in the same units; the
-- screen's are UIParent's, brought to them.
local function PlaceList(s, want, head)
	local list, host = s.list, s.host
	head = head or s.listHead or 0
	-- (A strip beside its host: the list beside the strip; else beside what is docked on the host's
	-- right, s.outer: GloweyLib's Dock.Outer, Glowey's Gear's window, never over it.)
	local beside = s.fit and s or s.outer or host
	local bottom = Edge(s, "GetBottom")
	local below, right, up
	local scale, ui = s:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if bottom and host and type(scale) == "number" and scale > 0 and type(ui) == "number" then
		local sw, sh = UIParent:GetWidth() * ui / scale, UIParent:GetHeight() * ui / scale
		below = bottom - 4
		-- (Beside the host the list stands on the host's foot; over its corner, on the strip's top.)
		up = sh - (Edge(beside, "GetBottom") or bottom) - 4
		local r = Edge(beside, "GetRight")
		right = r and sw - r or nil
	end
	-- (The vendor's and the Auction House's rows have a line under them: ROW_H2 each.)
	local rowH = (s.key == "vendor" or s.key == "auction") and ROW_H2 or ROW_H
	local mode, h = Shop.ListPlace(want, below, right, nil, up, head, rowH)
	-- (A list drawn at the strip's whole width that has no room under it: drawn again at LIST_W
	-- for beside or over the host. "redo" tells the caller to draw it again.)
	if s.full and mode ~= "below" and not s.narrow then
		s.narrow = true
		return "redo"
	end
	-- (Not all of the rows fit: the list ends at the foot of the last row that does, never
	-- through one. Doc keeps where each row ends: marks.)
	if h - head < want then
		local foot
		for _, y in ipairs(s.doc.marks or {}) do
			if y <= h - head then foot = y else break end
		end
		if foot then h = head + foot end
	end
	list:ClearAllPoints()
	if mode == "below" and s.full then
		-- (Flush under the strip at its whole width, sharing its bottom border: the host, the strip
		-- and the list one straight column.)
		list:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, Seam(s, "daylight"))
		list:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, Seam(s, "daylight"))
	elseif mode == "right" then
		-- (Against the host's right edge, foot to foot.)
		list:SetPoint("BOTTOMLEFT", beside, "BOTTOMRIGHT", 0, 0)
	elseif mode == "up" then
		-- (From the strip's right end upward: over the host's lower right corner.)
		list:SetPoint("BOTTOMRIGHT", s, "TOPRIGHT", 0, -Seam(s, "daylight"))
	else
		-- (Flush under the strip's right end, which is the host's bottom right corner, sharing the
		-- strip's bottom border: ours is always Daylight UI's shell.)
		list:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, Seam(s, "daylight"))
	end
	list:SetHeight(h)
	-- (Kept, so the strip's Check places the list again when the strip has moved: its host
	-- dragged, or its place not known yet on the frame it first showed.)
	s.listAt, s.listWant, s.listHead, s.listFrom = mode, want, head, bottom
end

local Level                     -- (below: "The layers of a strip")

-- The list: drawn by s.fill(head, rows): its head, and under it six one-line rows and a part at most.
local function DrawList(s)
	-- (The tour's sample says itself whether its list is open: nothing of it is saved, or read.)
	local open = s.fill ~= nil
	if s.sample then open = open and s.sampleOpen == true else open = Saved()[s.key] == true and open end
	s.listButton.SetActive(open)
	if not open then
		s.list:Hide()
		return
	end
	-- The head (s.head: what picks and acts on the list) stays put above the rows (s.doc), which
	-- scroll under it: drawn by s.fill(head, rows). A list with nothing in its head has none.
	local h, d = s.head, s.doc
	-- (Under a strip as wide as its host the list is that wide too: Show's o.full. Else LIST_W.)
	local lw = LIST_W
	if s.full and not s.narrow then
		local sw = Edge(s, "GetRight") and Edge(s, "GetLeft") and (s:GetRight() - s:GetLeft())
		if type(sw) == "number" and sw > LIST_W then lw = sw end
	end
	if math.abs((s.list:GetWidth() or 0) - lw) > 0.5 then s.list:SetWidth(lw) end
	h.fixed, d.fixed = lw, lw
	h:Begin()
	d:Begin()
	local empty = h.y
	local ok, err = pcall(s.fill, h, d)
	if not ok then
		geterrorhandler()(err)
		d:Line(L["Something went wrong drawing this list."], "small", "BAD")
	end
	-- (The head is a plain area, exactly as tall as what was drawn in it: it never scrolls and
	-- has no thumb. Doc's opts.still.)
	local headH = h.y > empty and h.y or 0
	h:Finish()
	d:Finish()
	h.scroll:SetShown(headH > 0)
	h.scroll:SetHeight(math.max(1, headH))
	d.scroll:ClearAllPoints()
	d.scroll:SetPoint("TOPLEFT", s.list, "TOPLEFT", 0, -headH)
	d.scroll:SetPoint("BOTTOMRIGHT", s.list, "BOTTOMRIGHT", 0, 0)
	if PlaceList(s, d.y, headH) == "redo" then return DrawList(s) end
	s.list:Show()
	-- (Rows and chips made just now: every one of them over its window's background. Level.)
	s.leveled = false
	if s.host then Level(s, s.host) end
end

local function ToggleList(s)
	local saved = Saved()
	saved[s.key] = not saved[s.key] or nil
	DrawList(s)
	-- (A controller: the rows just shown are stops now; the cursor stays on List.)
	ns.Pad.Settle(s.listButton)
end

-- B on a controller: the list shut first; then the cursor back to the window the strip hangs on
-- (told to the game again as a second window, which leaves the other one the focus: DaylightUI/
-- Pad.lua:1039-1057, through Guide.lua's guarded Pad).
local function PadBack(s)
	if s.list:IsShown() then
		Saved()[s.key] = nil
		DrawList(s)
		ns.Pad.Settle(s.listButton)
		return
	end
	ns.Pad.Back(s)
end

-- THE LAYERS OF A STRIP. A strip and its list are drawn over the window they hang on and over
-- whatever else is on screen there (the chat, the bars: a strip under a window near the screen's
-- foot lies on them), and inside each of the two every piece is over its background:
--   * One layer up from the host's (a MEDIUM window's strip is HIGH, as 2.5's panels were; a host
--     already in DIALOG or above keeps its layer and the strip takes levels well over it).
--     It used to sit in the host's own layer three levels BEHIND the host, so the host's shadow
--     fell on it: that put it, and its list three more behind, at the very bottom of that layer,
--     under every other frame there, and what it wrote showed through their backgrounds, dim.
--   * Every frame of it is given its level here, by name, each time: the strip, then everything on
--     it one above, then the list above all of that, its head and rows above the list. A window's
--     background is DaylightUI's shell, a child frame it makes one level under the window when the
--     window is dressed (DaylightUI/Style.lua:1019-1021) and its corner caps one ten above (:1085-
--     1087); neither is moved again by DaylightUI when the window's level is, which is why its own
--     code sets them again wherever it re-levels a window (DaylightUI_InfoPanel/ThreatView.lua:139,
--     DaylightUI_Tooltip/Rich/Panel.lua:230-238, Ghost.lua:313-316). So here too: the shell one
--     under its window, the caps over the window's contents, nothing left to how the client
--     carries a level on to a frame's children.
local ABOVE = { BACKGROUND = "HIGH", LOW = "HIGH", MEDIUM = "HIGH", HIGH = "DIALOG" }
local BASE = 10                 -- the strip's level in a layer of its own

-- DaylightUI's shell of a frame (its background and border), or nil. Style.GetShell is not part
-- of its API: read guarded, as Shelled does.
local function ShellOf(frame)
	local D = _G.DaylightUI
	local style = type(D) == "table" and D.Style
	local get = type(style) == "table" and style.GetShell
	if type(get) ~= "function" then return nil end
	local ok, shell = pcall(get, frame)
	return ok and type(shell) == "table" and shell or nil
end

-- Puts a frame at `level` in `strata` with its shell one under it and every frame on it above it
-- (each child one above its parent, its own shell under it, and so on down), its shell's caps
-- over all of those. skip: a child stacked by itself (the strip's list). Returns the highest
-- level used.
local function Stack(frame, level, strata, skip)
	frame:SetFrameStrata(strata)
	frame:SetFrameLevel(level)
	local shell = ShellOf(frame)
	if shell and not shell.SetFrameLevel then shell = nil end
	if shell then
		shell:SetFrameStrata(strata)
		shell:SetFrameLevel(math.max(0, level - 1))
	end
	local top = level
	for _, child in ipairs({ frame:GetChildren() }) do
		if child ~= shell and child ~= skip and type(child) == "table" and child.SetFrameLevel then
			top = math.max(top, Stack(child, level + 1, strata))
		end
	end
	if shell and type(shell.over) == "table" and shell.over.SetFrameLevel then
		top = top + 1
		shell.over:SetFrameStrata(strata)
		shell.over:SetFrameLevel(top)
	end
	return top
end

function Level(s, host)
	local hostStrata = host:GetFrameStrata()
	local strata = ABOVE[hostStrata] or hostStrata
	-- (In the host's own layer, a DIALOG's: well over the host and what is on it.)
	local base = strata == hostStrata and host:GetFrameLevel() + 40 or BASE
	if s.leveled and s.levelBase == base and s.levelStrata == strata then return end
	s.leveled, s.levelBase, s.levelStrata = true, base, strata
	local top = Stack(s, base, strata, s.list)
	-- (The list over the strip and all that is on it: where it opens upward it covers the strip's
	-- top edge and the host's corner, and under the strip it shares the strip's border line.)
	s.listTop = Stack(s.list, top + 2, strata)
end
Shop.Stack = Stack

-- WHEN A STRIP LOOKS AGAIN at its host (its Check). No polling: events and the host's own scripts
-- say it changed. A strip hangs from its host by its anchor, so it goes wherever the host goes on its
-- own; a look is only for what comes after (the room where it stands now, its layer, a width).
--   * Daylight UI's windows and the game's are never hooked by method (DaylightUI/API.md: never
--     hooksecurefunc on Daylight UI's frames or the game's frames' methods). Their scripts are:
--     OnShow, OnHide (looked at at once, so the strip goes with it on the same frame),
--     OnSizeChanged (Daylight UI's NPC window between its pages), OnMouseDown (a click raises it).
--   * A drag ends, and a window clicked is raised, on a mouse button let go: GLOBAL_MOUSE_UP, heard
--     only while a strip is up. (Daylight UI drags with StartMoving / StopMovingOrSizing,
--     Windows/Frame.lua Win.Drag.)
--   * A scale: Daylight UI's settings (a module's "scale", its General scale: StyleChanged) and
--     the game's UI scale (UI_SCALE_CHANGED, DISPLAY_SIZE_CHANGED).
--   * As it shows: a few one-shot looks (BURST), for Daylight UI's fade in and slide.
--   * Frames of Glowey's own and DaylightMogul's (Glowey's Gear's window, which docks against the
--     same edge) are hooked by method as before: SetPoint, SetAlpha, SetScale, StopMovingOrSizing,
--     the layer calls, Raise and Lower.
-- What no longer wakes a strip: Daylight UI moving one of its windows by itself (its slide-aside
-- as another window opens); the strip still goes with it, and its list's room is looked at again
-- at the next of the above.
local BURST = { 0, 0.5, 1, 2, 3 }   -- seconds after a strip shows
local watched = setmetatable({}, { __mode = "k" })
local OURS = { "DaylightMogul", "DaylightRecipes" }   -- frame name starts: hooked by method

local function Wake()
	for _, s in ipairs(strips) do
		if s:IsShown() and s.Check then s.Check(s) end
	end
end
local waking = false
local function WakeSoon()
	if waking then return end
	waking = true
	C_Timer.After(0, function()
		waking = false
		Wake()
	end)
end

-- (A protected frame can't be hooked in a fight: Frame:HookScript is blocked there and the game says
-- "Interface action failed because of an AddOn", 2026-11-28. Such a frame waits for the fight's end.)
local function HookLocked(f)
	if not (InCombatLockdown and InCombatLockdown()) then return false end
	if type(f.IsProtected) ~= "function" then return true end
	local ok, p, explicit = pcall(f.IsProtected, f)
	if not ok then return true end
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(p) or secret(explicit)) then return true end
	return p == true or explicit == true
end

local function WatchHost(f)
	if type(f) ~= "table" or watched[f] then return end
	-- (Asked again as the windows show, after the fight too.)
	if HookLocked(f) then return end
	watched[f] = true
	-- (hooksecurefunc called by name, only on frames named as ours: the guard reads every such call.)
	local name = type(f.GetName) == "function" and select(2, pcall(f.GetName, f)) or nil
	local ours = false
	if type(name) == "string" then
		for _, start in ipairs(OURS) do
			if name:sub(1, #start) == start then ours = true end
		end
	end
	if ours and type(hooksecurefunc) == "function" then
		for _, method in ipairs({ "SetPoint", "SetAlpha", "SetScale", "StopMovingOrSizing", "SetFrameStrata",
			"SetFrameLevel", "Raise", "Lower" }) do
			if type(f[method]) == "function" then pcall(hooksecurefunc, f, method, WakeSoon) end
		end
	end
	if type(f.HookScript) == "function" then
		-- (Hidden: looked at at once, so the strip goes with it on the same frame.)
		pcall(f.HookScript, f, "OnHide", Wake)
		for _, script in ipairs({ "OnShow", "OnSizeChanged", "OnMouseDown" }) do
			pcall(f.HookScript, f, script, WakeSoon)
		end
	end
end
Shop.WatchHost = WatchHost
Shop.Wake = Wake

-- The events above: a mouse button let go only while a strip is up (StripsShown, from each strip's
-- OnShow and OnHide); the scale ones always (rare).
local wakeEvents = CreateFrame("Frame")
for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do pcall(wakeEvents.RegisterEvent, wakeEvents, e) end
wakeEvents:SetScript("OnEvent", WakeSoon)
local function StripsShown()
	local any = false
	for _, s in ipairs(strips) do
		if s:IsShown() then any = true end
	end
	if any then
		pcall(wakeEvents.RegisterEvent, wakeEvents, "GLOBAL_MOUSE_UP")
	else
		pcall(wakeEvents.UnregisterEvent, wakeEvents, "GLOBAL_MOUSE_UP")
	end
end
if ns.me and ns.me.On then
	ns.me.On("StyleChanged", WakeSoon)
	ns.me.On("SettingChanged", function(_, path)
		if type(path) == "string" and path:find("scale", 1, true) then WakeSoon() end
	end)
end

-- sample: one of the tour's (below, "The tour's sample"): no toast, no controller, nothing saved.
local function NewStrip(name, key, sample)
	local s = CreateFrame("Frame", name, UIParent)
	s.key = key
	s.sample = sample == true or nil
	s:SetSize(LIST_W, STRIP_H)
	s:SetClampedToScreen(true)
	s:EnableMouse(true)
	s:Hide()
	ns.SkinWindow(s)
	s.lead = Doc.Text(s, "body")
	s.cost = Doc.Text(s, "body")
	s.note = Doc.Text(s, "small")
	for _, fs in ipairs({ s.lead, s.cost, s.note }) do
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
	end
	s.listButton = API.Button(s, L["List"], 24)
	s.listButton.FitWidth(56)
	s.listButton:SetScript("OnClick", function() ToggleList(s) end)
	s.main = API.Button(s, "", 24)
	Main(s.main)
	s.second = API.Button(s, "", 24)
	s.second:Hide()
	-- (What a button is for and how things stand with it, when its strip says so: its tooltip.)
	for _, b in ipairs({ s.main, s.second }) do
		b:HookScript("OnEnter", function(self)
			if type(self.tipFn) ~= "function" then return end
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			pcall(self.tipFn, GameTooltip)
			GameTooltip:Show()
			-- (Beside the window, never over it: Tips.Place.)
			if ns.Tips and ns.Tips.Place then ns.Tips.Place(GameTooltip, self) end
		end)
		b:HookScript("OnLeave", function(self)
			if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
		end)
	end

	-- The list: a child of the strip, hanging flush under its left end (the corner nearest where
	-- the strip is attached), in its own shell.
	local list = CreateFrame("Frame", nil, s)
	list:SetWidth(LIST_W)
	list:EnableMouse(true)
	-- (Kept on the screen whatever its host does after it is placed, as the strip is.)
	list:SetClampedToScreen(true)
	list:Hide()
	-- (Solid, whatever the window opacity: it opens over the game's window, the chat or the
	-- world, and none of that shows through its rows. The strip's bar follows the opacity.)
	ns.SkinWindow(list, { solid = true })
	s.list = list
	-- Its head (the pair of lists, the profession tags, Check Prices) stays at the top; the rows
	-- scroll under it (DrawList gives the head its height and hangs the rows from its foot).
	s.head = Doc.New(list, { pad = 10, width = LIST_W, still = true })
	s.head.scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0)
	s.head.scroll:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
	s.head.scroll:SetHeight(1)
	s.doc = Doc.New(list, { pad = 10, width = LIST_W })
	s.doc.scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0)
	s.doc.scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)

	-- (The first time a strip shows, on this account: one line saying where its tour is. Guide.lua)
	-- (Not the crafting queue's strip: the shop tour is about buying.)
	if not sample then
		s:HookScript("OnShow", function() if ns.Guide and key ~= "craftqueue" then ns.Guide.Offer("shop") end end)
		-- (A real strip came or went while the tour's sample is up: the sample makes way, or comes back.)
		s:HookScript("OnShow", function() Shop.SampleAgain() end)
		s:HookScript("OnHide", function() Shop.SampleAgain() end)
	end
	-- Gone with the window it hangs from; drawn in that window's layer, tucked under it. A strip as
	-- wide as its host follows the host's width (Daylight UI's NPC window changes size between its
	-- pages). Looked at when something says the host changed (WatchHost, below: its own calls and
	-- scripts), never on every frame.
	local function Check(self)
		if not self:IsShown() then return end
		local host = self.host
		if not Visible(host) then
			self:Hide()
			-- (The Auction House's two windows can swap while it stays open: s.lost then looks for
			-- the one that is up now.)
			if self.lost then self.lost() end
			return
		end
		-- (s.follow: a host the player can drag and scale. Still for a moment after either, the
		-- strip is docked again for the room there is now. As 2.5.3's panel did, main's Watch;
		-- the moment after is a one-shot timer, Settle.)
		if self.follow then
			local l, t, sc = Edge(host, "GetLeft"), Edge(host, "GetTop"), host:GetEffectiveScale()
			if l ~= self.hostL or t ~= self.hostT or sc ~= self.hostS then
				if self.hostS ~= nil then
					self.moved = GetTime()
					self.Settle(self)
				end
				self.hostL, self.hostT, self.hostS = l, t, sc
			elseif self.moved and GetTime() - self.moved > 0.3 then
				self.moved = nil
				if self.redraw then self.redraw() end
				return
			end
		end
		-- (Tabs that come after the strip showed, Auctionator's made as the window opens: looked
		-- for at each of these looks, a few times in the seconds after the strip shows (Burst).
		-- Glowey's Gear's window docking beside the host or going is GloweyLib's Dock's to say:
		-- Shop.Auction's OnPlaced.)
		if self.under and self.redraw then
			local depth = self.under(self) or 0
			if math.abs(depth - (self.dropWas or 0)) > 0.5 then
				self.redraw()
				return
			end
		end
		Level(self, host)
		-- (The open list follows the strip: placed again for the room there is where it stands now.)
		if self.list:IsShown() and self.listWant then
			local bottom = Edge(self, "GetBottom")
			if bottom and (not self.listFrom or math.abs(bottom - self.listFrom) > 0.5) then
				if PlaceList(self, self.listWant) == "redo" then DrawList(self) end
			end
		end
		local w = self.widthOf and self.widthOf(host)
		if w and math.abs(w - (self.wide or 0)) > 0.5 then
			self.wide = w
			if self.sized then self:SetWidth(w) end
			Layout(self)
		end
	end
	s.Check = Check
	-- (A drag or a scale: looked at again once it has been still for a moment.)
	s.Settle = function(self)
		if self.settling then return end
		self.settling = true
		local function again()
			self.settling = false
			if not (self:IsShown() and self.moved) then return end
			local left = 0.31 - (GetTime() - self.moved)
			if left > 0.005 then
				self.settling = true
				return C_Timer.After(left, again)
			end
			Check(self)
		end
		C_Timer.After(0.31, again)
	end
	-- (As it shows: its place is not known on that very frame, and the host's tabs and Gear's
	-- window can come a moment later. A few one-shot looks, then nothing until something changes.)
	s:HookScript("OnHide", StripsShown)
	s:HookScript("OnShow", function(self)
		StripsShown()
		local shown = (self.shownAt or 0) + 1
		self.shownAt = shown
		for _, t in ipairs(BURST) do
			C_Timer.After(t, function()
				if self.shownAt == shown then Check(self) end
			end)
		end
	end)

	if sample then
		strips[#strips + 1] = s
		return s
	end

	-- A controller (Guide.lua's Pad): the cursor reaches the strip with the triggers (LT / RT) from
	-- the window it hangs on (it never takes the cursor as it shows); X is the main action, Y opens
	-- or shuts the list, A presses a row (or a profession tag, or one of its last lines), Menu-left
	-- on a row removes it from the list, B goes back.
	s.padSecond = true
	s.padKeys = {
		{ key = "X", label = function() return s.main.text:GetText() or "" end,
		  when = function() return s.main:IsShown() and not s.main.off end,
		  run = function() s.main:Click() end },
		{ key = "Y", label = L["List"], run = function() ToggleList(s) end },
		-- (Menu-left on a list row that can be removed from its list: what a Shift-click on it
		-- does with a mouse. The kit hands the stop the cursor is on to when and run:
		-- DaylightUI/Pad.lua's entryFor and Pad.Press. Free here: its default, Search, needs a search box.)
		{ key = "MENU_LEFT", label = L["Remove"],
		  when = function(stop) return type(stop) == "table" and type(stop.shift) == "table" end,
		  run = function(stop)
			if type(stop) == "table" and type(stop.shift) == "table" and stop.shift.run then stop.shift.run() end
		  end },
	}
	ns.Pad.Follow(s, function() PadBack(s) end)
	strips[#strips + 1] = s
	return s
end

-- Docks a strip to its host. mode: "below" (flush under it, as wide as it; drop: how far under its
-- foot, to stand clear of a tab row hanging there), "corner" (flush under its bottom right corner,
-- their right edges one line, as wide as its one row needs and no wider than the host: Layout's
-- compact), "side" (flush against its right edge, at its foot; at: the outer edge of what is docked
-- on that side, GloweyLib's Dock.Outer: Glowey's Gear's window, beside which it stands instead).
-- adopt: the strip becomes the host's child (it moves, fades, scales and hides with it), at scale 1.
-- The edge is fixed per host: a strip never moves to another side by itself.
local function Dock(s, host, kind, mode, drop, at, adopt)
	s.host = host
	WatchHost(host)
	s.fit = mode == "side"
	s.compact = mode == "corner"
	if adopt then
		if s:GetParent() ~= host then s:SetParent(host) end
		s:SetScale(1)
	else
		if s:GetParent() ~= UIParent then s:SetParent(UIParent) end
		-- (At the host's scale, so its width is the host's own number.)
		s:SetScale(host:GetEffectiveScale() / UIParent:GetEffectiveScale())
	end
	s.leveled = false
	Level(s, host)
	local seam = Seam(host, kind)
	s:ClearAllPoints()
	s.widthOf, s.sized, s.wide = nil, false, nil
	if mode == "side" then
		s:SetPoint("BOTTOMLEFT", at or host, "BOTTOMRIGHT", -seam, 0)
	elseif mode == "corner" then
		-- (drop: how far under the host's foot, to stand clear of a tab row hanging there: Show.)
		s:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", 0, seam - (drop or 0))
		-- (The most it may be: Layout gives it the width its row needs, up to this.)
		s.widthOf = function(h) return h:GetWidth() end
		s.wide = s.widthOf(host)
	else
		s:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, seam - (drop or 0))
		s:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", 0, seam - (drop or 0))
		s.widthOf = function(h) return h:GetWidth() end
		s.wide = s.widthOf(host)
	end
	-- (The list is placed when it is drawn, for the room there is then: PlaceList.)
end

-- Shows a strip. o: lead, cost (text or nil), costInk, note (text or nil), noteInk, main (the
-- button's words, or nil for none), mainOff, onMain, fill(head, rows) (the list: what stays at
-- its top, and the rows that scroll under it).
local function Show(s, host, kind, mode, o)
	s.lead:SetText(o.lead)
	s.lead:SetTextColor(Color("VALUE"))
	s.costText, s.costShort = o.cost, o.costShort
	s.cost:SetText(o.cost or "")
	s.cost:SetShown(o.cost ~= nil)
	s.cost:SetTextColor(Color(o.costInk or "VALUE"))
	s.noteText = o.note
	s.note:SetText(o.note or "")
	s.note:SetTextColor(Color(o.noteInk or "OFF"))
	s.main:SetShown(o.main ~= nil)
	if o.main then
		s.main.text:SetText(o.main)
		s.main.FitWidth(96)
		s.main.SetOff(o.mainOff == true)
		s.main:SetScript("OnClick", o.onMain)
	end
	s.main.tipFn = o.mainTip
	-- (o.second = { text, off, onClick, tip }: a second button, kept only where the strip is then
	-- still one row; s.secondGone tells the list it was not, so the list can offer it instead.)
	local second = o.second
	s.second:SetShown(second ~= nil)
	s.second.tipFn = second and second.tip or nil
	if second then
		s.second.text:SetText(second.text)
		s.second.FitWidth(64)
		s.second.SetOff(second.off == true)
		s.second:SetScript("OnClick", second.onClick)
	end
	s.secondGone = false
	s.noteMust = o.noteMust == true
	s.steady = o.steady
	s.fill = o.fill
	-- (o.full: the list under the strip at the strip's whole width, one column with it: the
	-- Auction House's (2026-12-08; under its corner since 2026-12-15). o.outer: what the list stands
	-- beside where there is no room under the strip.)
	s.full, s.outer, s.narrow = o.full == true and (mode == "below" or mode == "corner") or nil, o.outer, nil
	Dock(s, host, kind, mode, o.drop, o.at, o.adopt)
	s.dropWas = o.drop or 0
	s:Show()
	Layout(s)
	s.under = o.under
	if second and s.rows > 1 then
		s.second:Hide()
		s.secondGone = true
		Layout(s)
	end
	DrawList(s)
end

local function HideStrip(s)
	if s then s:Hide() end
end

-- The real strip on show, for the tour (RecipesGuide.lua); never the tour's own sample.
function Shop.TourPart()
	for _, s in ipairs(strips) do
		if s:IsShown() and s.key ~= "craftqueue" and not s.sample then return s end
	end
end

-- Tries to show a strip a few times: the window it docks to may show a moment after the event.
local function Soon(show)
	local tries = 0
	local function try()
		tries = tries + 1
		if not show() and tries < 6 then C_Timer.After(0.2, try) end
	end
	C_Timer.After(0, try)
end

-- ---------------------------------------------------------------------------------------------
-- "Are you sure?": what's bought, its total cost, Yes / No (Esc is No)
-- ---------------------------------------------------------------------------------------------

local confirm
local function BuildConfirm()
	local f = CreateFrame("Frame", "DaylightRecipesConfirm", UIParent)
	f:SetSize(260, 150)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:Hide()
	-- (Solid, whatever the window opacity: what's under it doesn't show through. Host.Skin: dressed
	-- again after a look change.)
	ns.Host.Skin(f, { bgAlpha = 1 })
	f.title = Doc.Text(f, "head")
	f.title:SetPoint("TOP", f, "TOP", 0, -18)
	f.title:SetText(L["Are you sure?"])
	f.what = Doc.Text(f, "body")
	f.what:SetPoint("TOP", f.title, "BOTTOM", 0, -12)
	f.what:SetWidth(228)
	f.what:SetWordWrap(true)
	f.what:SetJustifyH("CENTER")
	f.cost = Doc.Text(f, "body")
	f.cost:SetPoint("TOP", f.what, "BOTTOM", 0, -8)
	f.yes = API.Button(f, L["Yes"], 26)
	Main(f.yes)
	f.yes:SetWidth(90)
	f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 18)
	f.no = API.Button(f, L["No"], 26)
	f.no:SetWidth(90)
	f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 18)
	f.no:SetScript("OnClick", function() f:Hide() end)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "DaylightRecipesConfirm") end
	-- A controller: the cursor starts on No (the safe answer), B is No. Guide.lua's Pad
	f.padFirst = function() return f.no end
	ns.Pad.Follow(f, function() f:Hide() end)
	return f
end

-- Asks before buying: what (a line of words), total (copper; nil for none: not a purchase),
-- onYes(). Over `owner`'s middle. opts: title (in place of "Are you sure?"), yes (the Yes button's
-- word), warn (the question in the warning ink).
local function Confirm(owner, what, total, onYes, opts)
	confirm = confirm or BuildConfirm()
	local f = confirm
	local money = Money()
	local short = total ~= nil and total > money
	-- (Whose question it is: a vendor closing takes only the vendor's away, not the Unlearn question
	-- WindowMenu.lua asks through here.)
	f.owner = owner
	f.patterns = opts and opts.patterns or nil
	f.yes.text:SetText(opts and opts.yes or L["Yes"])
	local yesW = math.max(90, math.ceil(f.yes.text:GetStringWidth()) + 24)
	f.yes:SetWidth(yesW)
	-- (Yes ends 6 left of the middle and keeps 16 clear of the edge: a longer word for it widens
	-- the box rather than run out of it.)
	local wide = math.max(260, 2 * yesW + 44)
	f:SetWidth(wide)
	f.what:SetWidth(wide - 32)
	f.title:SetText(opts and opts.title or L["Are you sure?"])
	f.title:SetWidth(wide - 32)
	f.title:SetWordWrap(true)
	f.what:SetText(what)
	-- (Host.Ink: in its role's color again after a look change while the box is up.)
	ns.Host.Ink(f.what, opts and opts.warn and "WARN" or "TEXT")
	if total then
		f.cost:SetText(L["Total Cost: %s"]:format(Calc.Money(total)))
		ns.Host.Ink(f.cost, short and "BAD" or "VALUE")
		f.cost:Show()
	else
		f.cost:SetText("")
		f.cost:Hide()
	end
	ns.Host.Ink(f.title, "VALUE")
	-- (Top 18, the title, 12, the question, 8, the cost, 20 clear above the buttons, 18 under them.)
	local titleExtra = math.max(0, math.ceil(f.title:GetStringHeight()) - 16)
	f:SetHeight((total and 134 or 110) + titleExtra + math.ceil(f.what:GetStringHeight()))
	f.yes.SetOff(short)
	f.yes:SetScript("OnClick", function()
		f:Hide()
		onYes()
	end)
	f:ClearAllPoints()
	if owner and owner:IsVisible() then
		f:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
		f:SetPoint("CENTER", owner, "CENTER", 0, 0)
	else
		f:SetScale(1)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
	f:Show()
end
Shop.Confirm = Confirm

-- ---------------------------------------------------------------------------------------------
-- Vendor
-- ---------------------------------------------------------------------------------------------

local vendor

local function VendorHost()
	return FirstShown({
		{ function() return _G.DaylightMogulVendor end, "daylight" },
		-- (API.GetFrame("npc"): Daylight UI's NPC window, DaylightUI/API.md "Fitting in around Daylight UI".)
		{ function() return API.GetFrame and API.GetFrame("npc") end, "daylight" },
		{ function() return _G.MerchantFrame end, "game" },
	})
end

-- Where a material not sold here comes from, in a word or a name.
local function Elsewhere(r)
	-- (Left out by the source filter as cheapest on the Auction House: that is where. Not the
	-- vendor's own share of an item the two share: that comes from a vendor.)
	if r.src == "ah" and r.split ~= "own" then return L["Auction House"] end
	local _, who = Calc.Vendor(r.itemID)
	if who and who ~= "Vendor" and who ~= L["Vendor"] then return who end
	if not who and Calc.AH(r.itemID) then return L["Auction House"] end
	return L["Elsewhere"]
end

-- A purchase the game's own vendor window asks about before it makes it: a slot whose price (a
-- lot's) is MERCHANT_HIGH_PRICE_COST (150g) or more (Blizzard_UIPanels_Game/Mainline/
-- MerchantFrame.lua:672, 701-704: asked in Lua, before BuyMerchantItem, so a direct call skips it).
local function Dear(s)
	return s.unit * s.stack >= (_G.MERCHANT_HIGH_PRICE_COST or 1500000)
end

-- What the list holds at the open vendor (under a profession tag, or nil for all of
-- it): list (its rows, not removed), gone (the removed ones), here, away and cost (Shop.Offer) of
-- what the source filter lists, hidden (cheaper on the Auction House) and look (no price, not sold
-- here: to look for on the Auction House).
local function AtVendor(kind, shelf, tag)
	local list, gone, gathering, _, waits = Shop.List(kind, tag)
	local shown, hidden, look = Shop.Sift(list, "vendor", shelf)
	local here, away, cost = Shop.Offer(shown, shelf)
	return { list = list, gone = gone, gathering = gathering, waits = waits, here = here, away = away, cost = cost, hidden = hidden, look = look }
end

-- The strips drawn again after the player changed what they show (a tag, an item removed or put
-- back). A Buy All Needed question still up was asked about what showed before:
-- it goes. A run under way goes on with the list, the tag and the numbers of its press (rule 2).
local function Redraw(top)
	if confirm and vendor ~= nil and confirm.owner == vendor then confirm:Hide() end
	if top then
		for _, s in ipairs(strips) do
			if s.key ~= "trainer" and s:IsShown() then s.doc:Top() end
		end
	end
	Shop.Vendor()
	Shop.Auction()
	ns.Pad.Settle()
end

-- The player's pick of a profession tag (its line; nil, or the one picked already: All).
local function SetTag(line)
	local saved = Saved()
	if line == saved.tag then line = nil end
	saved.tag = line
	Redraw(true)
end
Shop.Tag = SetTag

-- A row's Shift action (Doc's o.shift): Remove. The item leaves the list it is drawn for, as a
-- whole, whatever tag is picked; nothing is bought. With a controller it is the Menu button on
-- the left (the strip's padKeys).
local function Remover(kind, itemID)
	return { text = L["Remove"], tip = L["Shift-click to remove from the list."], run = function()
		if Shop.Remove(kind, itemID) then Redraw() end
	end }
end

-- What the route gathers or catches for the queue (Shop.List's third answer): one quiet line, to get, never
-- bought (DDS-01 ruling 1, 2026-12-20), the count on the right. Its tooltip names them. ("To Gather or
-- Catch" with a fish among them: DDS-10/12 wording.)
local function GatherRow(d, rows)
	if not (rows and rows[1]) then return end
	local X, fish = ns.RouteExtras, false
	for _, r in ipairs(rows) do
		if X and X.IsFish and X.IsFish(r.itemID) then fish = true end
	end
	local label = fish and L["To Gather or Catch"] or L["To Gather"]
	d:Row({ left = label, leftInk = "OFF", right = tostring(#rows), rightInk = "OFF", tip = function(tip)
		tip:SetText(label)
		for _, r in ipairs(rows) do tip:AddDoubleLine(Name(r.itemID), r.gather, 1, 1, 1, 1, 1, 1) end
	end })
end

-- What an alt gathers for this character (Shop.List's fifth answer): the same quiet line, "Waiting on Thrall".
local function WaitRow(d, rows)
	if not (rows and rows[1] and ns.Pages and ns.Pages.WaitWord) then return end
	local items = {}
	for _, r in ipairs(rows) do items[r.itemID] = true end
	local label = ns.Pages.WaitWord(items)
	if not label then return end
	d:Row({ left = label, leftInk = "OFF", right = tostring(#rows), rightInk = "OFF", tip = function(tip)
		tip:SetText(label)
		for _, r in ipairs(rows) do tip:AddDoubleLine(Name(r.itemID), r.waiting, 1, 1, 1, 1, 1, 1) end
	end })
end

-- The list's last line when something was removed from it: how many; a press puts them all back.
local function RemovedRow(d, kind, n)
	if n <= 0 then return end
	QuietRow(d, Plural(n, "%d Removed From This List: Put It Back", "%d Removed From This List: Put Them Back"):format(n), nil,
		function()
			Shop.PutBack(kind)
			Redraw()
		end)
end

-- A press on a row: that item, bought now (rule 4's Begin works out how many), on one press with
-- no question, unless the game itself would ask about it (Dear). Only the item's number and the
-- list and tag it was drawn for are taken from the row: what was drawn there is not trusted.
-- extra: the row is one the source filter left out and the player asked to see (the share that
-- is cheaper on the Auction House): Begin buys that share, and only while those rows are shown.
local function BuyRow(itemID, kind, tag, extra)
	if run ~= nil then return end
	local token = session
	local s = Shop.Shelf()[itemID]
	if s and Dear(s) then
		-- (For the question's words: the share a press would buy, as Begin will work it out.)
		local shown, hidden = Shop.Sift((Shop.List(kind, tag)), "vendor", { [itemID] = s })
		local here = {}
		for _, h in ipairs((Shop.Offer(extra and hidden or shown, { [itemID] = s }))) do
			if h.itemID == itemID then here[1] = h end
		end
		local p = Shop.Picks(here, Money(), FreeSlots(), StackOf)[1]
		if p then
			Confirm(vendor, L["Buy %d %s?"]:format(p.count, Name(itemID)), p.price,
				function() Begin(token, itemID, kind, tag, extra) end)
			return
		end
	end
	Begin(token, itemID, kind, tag, extra)
end

-- A press on Buy All Needed: asks first, with the total (the "Ask Before Buying All" option; with
-- it off, still asked when one of the purchases is one the game itself would ask about). What it
-- buys is what the strip counts at the press: the list on show, under the tag picked, less what
-- the source filter left out and what was removed.
local function BuyAll(kind, tag)
	if run ~= nil then return end
	local token = session
	-- (Worked out at the press, for the question's words; again at its Yes, by Begin.)
	local here = AtVendor(kind, Shop.Shelf(), tag).here
	local p, o, t = Shop.Picks(here, Money(), FreeSlots(), StackOf)
	if #p == 0 then return end
	local dear = false
	for _, pick in ipairs(p) do
		if Dear(pick.s) then dear = true end
	end
	if ns.Get("askBuyAll") == false and not dear then
		Begin(token, nil, kind, tag)
		return
	end
	local what = Plural(#p, "Buy %d listed item from this vendor?", "Buy %d listed items from this vendor?"):format(#p)
	if #o > 0 then what = what .. "\n" .. L["Not bought in full: %d (gold, stock or bag space)."]:format(#o) end
	Confirm(vendor, what, t, function() Begin(token, nil, kind, tag) end, { title = L["Buy All Needed"] })
end

function Shop.Vendor()
	if not merchantOpen then return true end
	-- (Show Vendor Strip off: none at any vendor; drawn again when it is turned on, Core.lua.)
	if ns.Get("vendorStrip") == false then
		HideStrip(vendor)
		return true
	end
	local host, hostKind = VendorHost()
	if not host then return false end
	local shelf = Shop.Shelf()
	-- The list, whole (no tag): for whether this vendor sells anything it needs, listed, left out
	-- by the filter or removed.
	local kind = KIND
	local whole, sells = AtVendor(kind, shelf), false
	for _, rows in ipairs({ whole.list, whole.gone }) do
		for _, r in ipairs(rows) do
			if shelf[r.itemID] then sells = true end
		end
	end
	-- This vendor sells nothing the list needs: nothing of ours shows at all. (Where it sells
	-- only what the filter leaves out or the player removed, the strip stays, counting none, so
	-- its list can say so.)
	if not sells then
		HideStrip(vendor)
		return true
	end
	local tags = Tags(whole.list)
	local tag = Tagged(tags)
	local a = tag ~= nil and AtVendor(kind, shelf, tag) or whole
	local here, away, cost, hidden, look, gone = a.here, a.away, a.cost, a.hidden, a.look, a.gone
	vendor = vendor or NewStrip("DaylightRecipesBuyStrip", "vendor")
	local money = Money()
	local picks, out = Shop.Picks(here, money, FreeSlots(), StackOf)
	local short = cost > money
	-- (Short of gold for some of it: the button says what it will do.)
	local shortOfGold = false
	for _, o in ipairs(out) do
		if o.why == "gold" then shortOfGold = true end
	end
	-- One row of the list: an item this vendor sells. A press buys it (BuyRow works it out anew).
	-- extra: a row the filter left out, shown because the player asked.
	local function HereRow(d, h, extra)
		local r = h.r
		local name, icon = Doc.ItemName(r.itemID, d)
		local left = name .. " x " .. r.buy
		if r.alert then left = left .. " · " .. Hex("LABEL") .. r.alert .. "|r" end
		-- (What a press on this row would buy now.)
		local p = Shop.Picks({ h }, money, nil, nil)[1]
		-- The right side holds the amount alone; what it buys is the line under the row.
		local right, ink, sub, subInk
		if h.soldOut then
			right, ink = L["Sold Out"], "OFF"
			sub, subInk = L["Look Again After the Vendor Restocks"], "OFF"
		elseif not p then
			right, ink = L["Can't Afford"], "BAD"
		else
			right, ink = Calc.Money(p.price), "VALUE"
			if p.count < r.buy then
				-- (Fewer here than needed, or fewer than the gold reaches: the line says how many.)
				if h.only then
					sub = L["Buys %d of the %d · Only %d Here"]:format(p.count, r.buy, h.only)
				else
					sub = L["Buys %d of the %d"]:format(p.count, r.buy)
				end
				subInk = "WARN"
			elseif p.count > r.buy then
				-- (Sold in lots: a whole lot is what a press buys.)
				sub = L["Buys %d"]:format(p.count)
			elseif p.count == 2 then
				sub = L["Buys Both"]
			else
				sub = Plural(p.count, "Buys %d", "Buys All %d"):format(p.count)
			end
		end
		local itemID = r.itemID
		d:Row({ icon = icon, dim = p == nil, left = left, right = right, rightInk = ink, sub = sub, subInk = subInk, tip = RowTip(r),
			shift = Remover(kind, itemID), onClick = p and function() BuyRow(itemID, kind, tag, extra) end or nil })
	end
	-- One the vendor doesn't sell: where it comes from.
	local function AwayRow(d, r)
		local name, icon = Doc.ItemName(r.itemID, d)
		d:Row({ icon = icon, dim = true, left = name .. " x " .. r.buy .. (r.alert and (" · " .. r.alert) or ""), leftInk = "OFF",
			right = Elsewhere(r), rightInk = "OFF", tip = RowTip(r), shift = Remover(kind, r.itemID) })
	end
	local v = visit.vendor
	-- (With a tag picked the strip says whose items it counts: the profession's name in the place
	-- of "Needed Here", which is about as long, so the strip is no wider for it.)
	local count = Hex("ACCENT") .. #here .. "|r"
	Show(vendor, host, hostKind, "below", {
		lead = tag ~= nil and (count .. " " .. ProfName(tag)) or L["%s Needed Here"]:format(count),
		cost = #here > 0 and (short and L["Total: %s · Gold: %s"]:format(Calc.Money(cost), Calc.Money(money))
			or L["Total: %s"]:format(Calc.Money(cost))) or nil,
		-- (Without the "You Have" half, for a strip too narrow for both: Layout.)
		costShort = #here > 0 and L["Total: %s"]:format(Calc.Money(cost)) or nil,
		costInk = short and "BAD" or "VALUE",
		note = #away > 0 and L["+%d Not Sold Here"]:format(#away) or nil,
		main = (shortOfGold and #picks > 0) and L["Buy What I Can Afford"] or L["Buy All Needed"],
		mainOff = #picks == 0 or run ~= nil,
		onMain = function() BuyAll(kind, tag) end,
		fill = function(head, d)
			TagRow(head, tags, tag, SetTag)
			if #here == 0 then d:Line(L["Nothing on this list to buy here."], "small", "OFF") end
			for _, h in ipairs(here) do HereRow(d, h) end
			if #away > 0 then
				local open = Saved().away == true
				QuietRow(d, L["Not Sold Here (%d)"]:format(#away), open, function()
					local saved = Saved()
					saved.away = not saved.away or nil
					Shop.Vendor()
				end)
				if open then
					for _, r in ipairs(away) do AwayRow(d, r) end
				end
			end
			-- What the source filter left out: one quiet line each for what is cheaper on the
			-- Auction House and for what has no price and isn't sold here; shown under it when
			-- asked for, for this visit. One this vendor sells can then be bought from its row
			-- (never by Buy All Needed).
			if #hidden > 0 then
				local n = #hidden
				QuietRow(d, Plural(n, "%d More Is Cheaper on the Auction House", "%d More Are Cheaper on the Auction House"):format(n),
					v.reveal == true, function()
						visit.vendor.reveal = not visit.vendor.reveal or nil
						Shop.Vendor()
					end)
				if v.reveal then
					local sold, rest = Shop.Offer(hidden, shelf)
					for _, h in ipairs(sold) do HereRow(d, h, true) end
					for _, r in ipairs(rest) do AwayRow(d, r) end
				end
			end
			if #look > 0 then
				QuietRow(d, L["%d More to Look For on the Auction House"]:format(#look), v.look == true, function()
					visit.vendor.look = not visit.vendor.look or nil
					Shop.Vendor()
				end)
				if v.look then
					for _, r in ipairs(look) do AwayRow(d, r) end
				end
			end
			-- What the player removed from this list: the last line; a press puts them back.
			GatherRow(d, a.gathering)
			WaitRow(d, a.waits)
			RemovedRow(d, kind, #gone)
		end,
	})
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Auction House
-- ---------------------------------------------------------------------------------------------

local auction
local ahOpen = false

-- Daylight UI 2.0 has an Auction House window of its own, the frame "DaylightUIAuctionHouse"
-- (DaylightUI_AuctionHouse/Window.lua:33, 960 x 620 at :34, opening at the screen's TOPLEFT 16,
-- -116 at :277-282 or where the player dragged it; it wears Daylight UI's shell, so the seam is
-- shared as on its other windows). While it is up the game's AuctionHouseFrame stays shown but
-- parked under a veil at alpha 0 (Window.lua:1-10, :449), which Visible turns down, so Daylight
-- UI's window is the host. The game's frame is the host when it is the one on screen: Daylight
-- UI's Auction House off or swapped away (Window.lua:376-399), or a Daylight UI before 2.0, which
-- has no such frame (the global is nil there). With DaylightMogul loaded Daylight UI builds none of
-- it and Mogul's is first. Told by the frame being there and on screen, not by a version.
-- (Read for 2.5.3 on main, whose Shop.lua has the same host and the same search.)
local function DaylightAH() return _G.DaylightUIAuctionHouse end

-- The tabs hanging under the game's Auction House window: its own (AuctionHouseFrame.Tabs: Buy,
-- Sell, Auctions; Blizzard_AuctionHouseFrame.xml/.lua on the forever branch, anchored LEFT to
-- RIGHT along its foot) and Auctionator's beside them (LibAHTab's, AuctionatorAHTabsContainer.Tabs,
-- as Addon Skins' Auctionator pack reads them). The strip, as wide as the window, stands under the
-- deepest of them: how deep, in the host's units (0: none).
local function TabsUnder(s)
	local host = s.host
	local hb = Edge(host, "GetBottom")
	if not hb then return 0 end
	local hs = host:GetEffectiveScale()
	local deepest = 0
	local function look(tabs)
		if type(tabs) ~= "table" then return end
		for _, tab in ipairs(tabs) do
			if type(tab) == "table" and type(tab.IsShown) == "function" and tab:IsShown() then
				local b = Edge(tab, "GetBottom")
				local ts = b and tab:GetEffectiveScale()
				if ts and b * ts < hb * hs - 1 then
					deepest = math.max(deepest, (hb * hs - b * ts) / hs)
				end
			end
		end
	end
	look(host.Tabs)
	local box = _G.AuctionatorAHTabsContainer
	if type(box) == "table" then look(box.Tabs) end
	return deepest
end

-- The screen's room right of a host, in the host's units (nil: not known yet).
local function RoomRight(host)
	local right = Edge(host, "GetRight")
	local scale, ui = host:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if right and type(scale) == "number" and scale > 0 and type(ui) == "number" then
		return UIParent:GetWidth() * ui / scale - right
	end
end

local function AHHost()
	return FirstShown({
		{ function() return _G.DaylightMogulMain end, "daylight" },
		{ DaylightAH, "daylight" },
		{ function() return _G.AuctionHouseFrame end, "game" },
	})
end

-- A search in Daylight UI 2.0's Auction House window, as if the name were typed in its Buy tab's
-- box and Enter pressed. Daylight UI has no public call for this (nothing about the Auction House
-- in its API.md or API.lua), so this goes through its module's own, internal functions, which a
-- later Daylight UI may rename or change without notice:
--   DaylightUI:GetModule("AuctionHouse") (Core.lua:721) is the module, registered with ns = ns
--     (DaylightUI_AuctionHouse/Module.lua:5-8);
--   ns.Window.ShowTab("buy") is what a click on the Buy tab runs (Window.lua:225-233, :438); the
--     window's shown tab is its frame's .tab (Windows/Frame.lua:217-222; read at Window.lua:255);
--   ns.BuyPage.Submit(text) (BuyPage.lua:542-547) is what Enter in the search box and a click on a
--     recent search run (:1772, :1533): it writes the box and starts the search.
-- Safe from plugin code as read in 2.0: Submit only queues a browse query in Daylight UI's own
-- request line (BuyPage.lua:518-538 > Browse.lua:204-224 > AH.Request, AH.lua:228), which sends it
-- when the game is ready and keeps to the game's limits; the game call at the end,
-- C_AuctionHouse.SendBrowseQuery (Browse.lua:187), is not a protected or click-only one, and
-- Daylight UI itself sends it from its queue, outside any click. Nothing here is bought, bid on or
-- posted. So: only on Daylight UI 2.0 or later, every step type-checked and in pcall; false when
-- any of it isn't as read (the caller then says so in chat). Exactly as main's 2.5.3 does it.
local function SearchDaylight(name)
	if not DaylightAtLeast({ 2, 0, 0 }) then return false end
	local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)
	if type(DUI) ~= "table" or type(DUI.GetModule) ~= "function" then return false end
	local got, mod = pcall(DUI.GetModule, DUI, "AuctionHouse")
	local m = got and type(mod) == "table" and mod.ns
	if type(m) ~= "table" then return false end
	local page, win = m.BuyPage, m.Window
	if type(page) ~= "table" or type(page.Submit) ~= "function" then return false end
	-- (On Sell or My Auctions the search would run unseen: the Buy tab first. Without it the
	-- search still runs and shows when the player picks Buy.)
	if type(win) == "table" and type(win.ShowTab) == "function" and type(win.frame) == "table"
		and win.frame.tab ~= "buy" then
		pcall(win.ShowTab, "buy")
	end
	-- (Submit answers false when it couldn't start, and has then said why on its own page.)
	-- (Daylight UI 2.1.2 gave Submit a second argument, `anywhere` (BuyPage.lua:558-566): without it the
	-- search stays inside the category picked on the Buy page, as the game's own does, and a
	-- material outside that category is not found. Its own link search passes true (Window.lua:371);
	-- 2.0 and 2.1 take one argument and ignore the second.)
	return (pcall(page.Submit, name, true))
end

-- The item searched for in the Auction House window that's up: Daylight UI 2.0's own (searched
-- at once), else the game's (the name put in its search box).
local function SearchFor(itemID)
	local name = Calc.ItemInfo(itemID) or ns.ItemNameOf(itemID)
	if type(name) ~= "string" or name == "" then return false end
	if Visible(DaylightAH()) then
		if SearchDaylight(name) then return true end
		-- (Daylight UI's search couldn't be reached, a later version having changed it: the press
		-- isn't silent, the player is told what to type.)
		ns.Print(L["Couldn't start the search. Type %s in the Auction House search box."]:format(name))
		return false
	end
	local f = _G.AuctionHouseFrame
	if not Visible(f) or type(f.SearchBar) ~= "table" then return false end
	local box = f.SearchBar.SearchBox
	if type(box) == "table" and box.SetText then
		box:SetText(name)
		box:SetFocus()
		return true
	end
	return false
end

-- The window the strip hangs from went away with the Auction House still open: Daylight UI 2.0's
-- window and the game's can swap in place (the swap icon on Daylight UI's header and the link back
-- on the game's, DaylightUI_AuctionHouse/Window.lua:376-399), and no game event says so. The strip
-- then looks for the one that's up now (once: the strip's own Check calls this as it hides).
local rehosting = false
function Shop.AuctionLost()
	if rehosting or not ahOpen then return end
	rehosting = true
	Soon(Shop.Auction)
	C_Timer.After(1.5, function() rehosting = false end)
end

function Shop.Auction()
	Shop.placingAuction = false
	if not ahOpen then return true end
	local host, kind = AHHost()
	if not host then return false end
	-- The list, whole (no tag), as the Auction House lists it (Shop.Sift: without what is cheapest
	-- at a vendor): for whether there is anything to say.
	local function At(k, tag)
		local list, gone, gathering, _, waits = Shop.List(k, tag)
		local shown, left = Shop.Sift(list, "auction")
		return { list = list, gone = gone, gathering = gathering, waits = waits, shown = shown, hidden = left }
	end
	local pick = KIND
	local whole = At(pick)
	local any = #whole.list + #whole.gone > 0
	-- The list is empty: no strip. (With everything on them cheaper at a vendor, or removed,
	-- the strip stays, counting none, so its list can say so.)
	if not any then
		HideStrip(auction)
		-- (The strip's own check of prices has no list left to be for. Another page's goes on.)
		if ns.Prices and ns.Prices.StopCheck then ns.Prices.StopCheck("strip") end
		return true
	end
	local tags = Tags(whole.list)
	local tag = Tagged(tags)
	local a = tag ~= nil and At(pick, tag) or whole
	local list, hidden, gone = a.shown, a.hidden, a.gone
	auction = auction or NewStrip("DaylightRecipesAHStrip", "auction")
	-- Daylight UI 2.0's own window is the host: the strip follows it when it is dragged or scaled
	-- and looks for the other window when the two swap; and it sits under the window only where
	-- it fits there (Shop.StripPlace).
	local daylightAH = host == DaylightAH()
	auction.redraw, auction.lost, auction.follow = Shop.Auction, Shop.AuctionLost, daylightAH
	-- The Auction House's layout is GloweyLib's Dock's (Libs\GloweyLib\Dock.lua): the strip and its
	-- list count in the group's box (Glowey's Recipes' profession window stands clear of them), and
	-- the strip is placed again whenever the dock is (Glowey's Gear's window docking or going).
	local Dk = ns.Dock
	if Dk and not auction.docked then
		auction.docked = true
		Dk.Extra("ah", auction, ns.me)
		Dk.Extra("ah", auction.list, ns.me)
		Dk.OnPlaced("ah", function()
			if auction:IsShown() and ahOpen and not Shop.placingAuction then Shop.Auction() end
		end, ns.me)
	end
	-- UNDER THE WINDOW'S BOTTOM RIGHT CORNER, AS WIDE AS ITS ROW NEEDS (Dock's "corner"; owner,
	-- 2026-12-15: "too wide" as wide as the window, the decision of 2026-12-08 undone): its right edge
	-- the window's, sharing its bottom border, under the game's tab row where there is one, never
	-- wider than the window; the list under it at the strip's width (Show's o.full, LIST_W at the
	-- least), one straight column. With no room
	-- under the window it stands beside the window's right edge at its foot instead, past what is
	-- docked there (Dock's "side" at Dock.Outer: Glowey's Gear's window), Shop.StripPlace.
	local gameAH = host == _G.AuctionHouseFrame
	local drop = gameAH and TabsUnder({ host = host }) or 0
	local outer = host
	if Dk and Dk.HostOf("ah") == host then outer = Dk.Outer("ah", "right") or host end
	local mode = "corner"
	do
		local bottom, room = Edge(host, "GetBottom"), RoomRight(outer)
		if Shop.StripPlace(STRIP_H - Seam(host, kind) + drop, bottom, room) == "side" then mode = "side" end
	end
	-- A row's price. A vendor's (a row the player asked to see: the item, or its share, that a
	-- vendor sells for less): the vendor's. On the Auction House, with the item's price steps
	-- known: what r.buy of them cost, step by step (Calc.AHCost), and how many of them are for
	-- sale; else the count times the lowest price, said to be. (As 2.7.0's rows.)
	-- The right side holds the amount alone (or Sold Out / No Price); the line under the row says
	-- what it covers and where ("AH Estimate, for All 16"), and any warning, in the warning ink. (An
	-- Auction House amount is an estimate, checked or not: the listings change by the minute.)
	local function For(place, n)
		if n == 1 then return L["%s, for 1"]:format(place) end
		return L["%s, for All %d"]:format(place, n)
	end
	-- (The price now on purpose, not Price Basis: the strip buys at today's listings.)
	local function Priced(r)
		local ah = Calc.AH(r.itemID)
		local vend = Calc.Vendor(r.itemID)
		if vend and (r.split == "other" or r.src == "vendor") then
			return { r = r, right = Calc.Money(vend * r.buy), ink = "WARN", sub = For(L["Vendor"], r.buy) }
		end
		local cost, covered, known = Calc.AHCost(r.itemID, r.buy)
		if known then
			if covered <= 0 then
				return { r = r, right = L["Sold Out"], ink = "OFF",
					sub = L["%s · Look Again Later"]:format(For(L["Auction House"], r.buy)), subInk = "OFF" }
			end
			if covered < r.buy then
				-- (The amount is what the ones for sale cost: the line says for how many.)
				return { r = r, right = Calc.Money(cost), ink = "WARN", subInk = "WARN",
					sub = L["AH Estimate, for %d of the %d · No More for Sale"]:format(covered, r.buy),
					ah = cost, saved = vend and vend * covered - cost or 0 }
			end
			return { r = r, right = Calc.Money(cost), ink = "GOOD", sub = For(L["AH Estimate"], r.buy),
				ah = cost, saved = vend and vend * covered - cost or 0 }
		elseif r.src == "ah" and ah then
			-- Not checked yet: the line says its amount goes by the lowest price. One seen over a day ago
			-- (Calc.Stale): "Stale (n Days Old)" at the end of the line, which is then in the warning ink.
			local old, age = Calc.Stale(r.itemID)
			local sub = L["%s · From the Lowest Price"]:format(For(L["AH Estimate"], r.buy))
			if old and ns.Pages then sub = sub .. " · " .. ns.Pages.StaleText(age) end
			return { r = r, right = Calc.Money(ah * r.buy), ink = old and "WARN" or "GOOD", sub = sub, subInk = old and "WARN" or nil,
				ah = ah * r.buy, stale = old or nil, saved = vend and (vend - ah) * r.buy or 0 }
		end
		return { r = r, right = L["No Price"], ink = "OFF",
			sub = L["Not on the Auction House Yet: %s Reads It"]:format(ns.Gold(L["Check Prices"])), subInk = "OFF" }
	end
	-- What the list costs on the Auction House, and what that saves over a vendor: estimates, both.
	local ahTotal, saved, stale = 0, 0, 0
	local rows = {}
	for i, r in ipairs(list) do
		rows[i] = Priced(r)
		ahTotal = ahTotal + (rows[i].ah or 0)
		saved = saved + math.max(0, rows[i].saved or 0)
		if rows[i].stale then stale = stale + 1 end
	end
	-- "Check Prices" (Prices.Check, as 2.7.0's FitCheck): asks the Auction House for the price
	-- steps of every item listed, one after another; Stop while it runs. Only where prices can be
	-- checked (Prices.CanCheck: not with DaylightMogul's prices, nor with Auction House prices
	-- off). A check the strip started on another list (another tag, other items) is stopped: sig is
	-- what this one is made of. One started elsewhere (Profit's, a route's) goes on; the strip shows how far
	-- it is, and its Stop ends it.
	local P = ns.Prices
	local check
	if P and P.CanCheck and P.CanCheck() then
		local sig = { pick, tostring(tag) }
		for _, r in ipairs(a.list) do sig[#sig + 1] = r.itemID end
		table.sort(sig, function(x, y) return tostring(x) < tostring(y) end)
		sig = table.concat(sig, ",")
		if P.Checking() and auction.checkSig ~= sig then P.StopCheck("strip") end
		local done, total = P.Checking()
		local ids, seen, oldest = {}, {}, nil
		for _, r in ipairs(list) do
			if not seen[r.itemID] then
				seen[r.itemID] = true
				ids[#ids + 1] = r.itemID
				local steps = Calc.Steps(r.itemID)
				if steps and (not oldest or steps.at < oldest) then oldest = steps.at end
			end
		end
		check = { word = done and L["Stop"] or L["Check Prices"], off = not done and #ids == 0 }
		if done then
			check.status, check.ink = L["Checking Prices: %d of %d"]:format(math.min(done + 1, total), total), "VALUE"
			check.busy = check.status
		elseif oldest then
			check.status, check.ink = L["Prices Checked %s"]:format(Doc.AgoLabel(oldest)), "LABEL"
		end
		local stamp = oldest
		check.tip = function(tip)
			tip:SetText(L["Check Prices"])
			tip:AddLine(L["Reads how many are for sale at each price."], Color("TEXT"))
			if stamp then tip:AddLine(L["Prices Checked %s"]:format(Doc.AgoLabel(stamp)), Color("LABEL")) end
		end
		check.run = function()
			if P.Checking() then
				-- (Only when the button said Stop: a check started elsewhere since it was drawn goes on.)
				if done then P.StopCheck() end
			elseif #ids > 0 then
				auction.checkSig = sig
				P.Check(ids, function() Shop.Refresh() end, "strip")
			end
			Shop.Auction()
			ns.Pad.Settle()
		end
	end
	-- With Auctionator loaded: the list as one of its shopping lists (its own search does the rest).
	local A = _G.Auctionator
	local api = type(A) == "table" and type(A.API) == "table" and A.API.v1
	local lister = type(api) == "table" and type(api.CreateShoppingList) == "function" and type(api.ConvertToSearchString) == "function"
	-- (Auctionator's Shopping tab is on the game's window, parked while Daylight UI's is up: no
	-- button for a list that could not be opened from here.)
	if daylightAH then lister = false end
	local function Row(d, row)
		local r = row.r
		local name, icon = Doc.ItemName(r.itemID, d)
		local left = name .. " x " .. r.buy
		if r.alert then left = left .. " · " .. Hex("LABEL") .. r.alert .. "|r" end
		-- (While the mouse, or a controller's cursor, is on the row its right text says what a
		-- press does: every row here searches. Doc's o.hover; Shift held shows Remove instead.)
		d:Row({ icon = icon, left = left, right = row.right, rightInk = row.ink, sub = row.sub, subInk = row.subInk,
			tip = RowTip(r, StaleLine(r, StepLines(r))),
			hover = { text = L["Search"], ink = "ACCENT" },
			shift = Remover(pick, r.itemID), onClick = function() SearchFor(r.itemID) end })
	end
	-- (With a tag picked the strip says whose items it counts, in the place of "To Buy".)
	local count = Hex("ACCENT") .. #list .. "|r"
	-- (The strip's width is the same under All and every tag (Layout's s.steady): its row as each
	-- of them would say it, at the whole list's count (never fewer digits than a tag's), and the whole
	-- list's cost (the most any tag's can be).)
	local steady
	do
		local most = Hex("ACCENT") .. #whole.shown .. "|r"
		local leads = { L["%s To Buy"]:format(most) }
		for _, t in ipairs(tags) do leads[#leads + 1] = most .. " " .. ProfName(t.line) end
		local wholeTotal = ahTotal
		if tag ~= nil then
			wholeTotal = 0
			for _, r in ipairs(whole.shown) do wholeTotal = wholeTotal + (Priced(r).ah or 0) end
		end
		steady = { leads = leads, cost = wholeTotal > 0 and L["Total AH Estimate: %s"]:format(Calc.Money(wholeTotal)) or nil }
	end
	Shop.placingAuction = true
	Show(auction, host, kind, mode, {
		under = gameAH and TabsUnder or nil,
		drop = drop, at = mode == "side" and outer or nil, adopt = true, full = true, outer = outer,
		lead = tag ~= nil and (count .. " " .. ProfName(tag)) or L["%s To Buy"]:format(count),
		steady = steady,
		cost = ahTotal > 0 and L["Total AH Estimate: %s"]:format(Calc.Money(ahTotal)) or nil,
		-- (While a check runs the note says how far it is; it drops first where the strip is narrow.)
		-- (Prices seen over a day ago, Calc.Stale: how many, before what the list saves. Check
		-- Prices reads them again.)
		note = check and check.busy or (stale > 0 and Plural(stale, "%d Stale Price", "%d Stale Prices"):format(stale))
			or (saved > 0 and L["Saves %s (Estimate)"]:format(Calc.Money(saved)))
			or (not Calc.HasAH() and L["No Auction House Prices Yet"] or nil),
		noteInk = (check and check.busy) and "VALUE" or (stale > 0 and "WARN") or (saved > 0 and "GOOD" or "OFF"),
		noteMust = check ~= nil and check.busy ~= nil,
		-- Check Prices / Stop is the strip's, beside List, not a line of the list: the strip's main
		-- button (a controller's X), or, where Auctionator List is the main one (the game's
		-- window with Auctionator), a second button between List and it. How far a check is, is
		-- the strip's note; what the button is for and when prices were last checked, its tooltip.
		main = lister and L["Auctionator List"] or (check and check.word) or nil,
		mainOff = lister and #list == 0 or (not lister and check ~= nil and check.off),
		mainTip = (not lister and check) and check.tip or nil,
		second = (lister and check) and { text = check.word, off = check.off, onClick = check.run, tip = check.tip } or nil,
		onMain = (not lister and check) and check.run or lister and function()
			local searches = {}
			for _, r in ipairs(list) do
				local name = Calc.ItemInfo(r.itemID) or ns.ItemNameOf(r.itemID)
				if name then
					local ok, text = pcall(api.ConvertToSearchString, "Glowey's Recipes",
						{ searchString = name, isExact = true, quantity = r.buy })
					if ok and type(text) == "string" then searches[#searches + 1] = text end
				end
			end
			if #searches == 0 then return end
			local ok = pcall(api.CreateShoppingList, "Glowey's Recipes", "Glowey's Recipes", searches)
			ns.Print(ok and Plural(#searches, "Auctionator list \"Glowey's Recipes\" made: %d item.",
				"Auctionator list \"Glowey's Recipes\" made: %d items."):format(#searches)
				or L["Auctionator didn't take the list."])
		end or nil,
		fill = function(head, d)
			TagRow(head, tags, tag, SetTag)
			-- (Check Prices is the strip's button. Only where the strip had no room for it on its
			-- one row beside Auctionator List is it a line of the list's head instead.)
			if check and auction.secondGone then
				head:Row({ left = check.status or "", leftInk = check.ink, right = check.word,
					rightInk = check.off and "OFF" or "ACCENT", tip = check.tip,
					onClick = not check.off and check.run or nil })
			end
			if #rows == 0 then d:Line(L["Nothing on this list to buy here."], "small", "OFF") end
			for _, row in ipairs(rows) do Row(d, row) end
			-- What the source filter left out: one quiet line; shown under it when asked for (a
			-- press still searches, as on any row).
			if #hidden > 0 then
				local n = #hidden
				local open = visit.auction.reveal == true
				QuietRow(d, Plural(n, "%d More Is Cheaper at a Vendor", "%d More Are Cheaper at a Vendor"):format(n), open, function()
					visit.auction.reveal = not visit.auction.reveal or nil
					Shop.Auction()
				end)
				if open then
					for _, r in ipairs(hidden) do Row(d, Priced(r)) end
				end
			end
			-- What the player removed from this list: the last line; a press puts them back.
			GatherRow(d, a.gathering)
			WaitRow(d, a.waits)
			RemovedRow(d, pick, #gone)
		end,
	})
	Shop.placingAuction = false
	-- (Where it stands counts in the dock's box: the profession window is looked at again.)
	if Dk then Dk.Run("ah") end
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The crafting queue, under a docked profession window
-- ---------------------------------------------------------------------------------------------
-- With the Docked Pane in use (Daylight UI's profession window, or DaylightMogul's, with our pane
-- beside it) the queue had no place on screen: the Recipes window's Queue tab isn't there (owner,
-- 2026-12-15). So a strip under that window's bottom right corner, as the Auction House's sits
-- (Dock's "corner": its right edge the window's, sharing its bottom border, as wide as its row
-- needs and never wider than the window, one width whatever it says (s.steady)): "Queue (n)",
-- List, and Craft Next. Its list, in the queue's order (the crafting sequence), each row a recipe
-- and its count, how many of them the materials make now, and its profession where the queue
-- holds several; a press on one of the open profession's picks it in the window; Shift-click
-- (Menu-left on a controller) removes it; Clear All at the list's end. Craft Next is the Queue
-- tab's own (Pages.Queue): the open profession's first entry, Craft.Make on the press, its count
-- worked out at the press. Shown while the queue holds anything and the window is up; gone with
-- it. The Recipes window keeps its Queue tab instead (no strip there).
-- Not on the game's own profession window: it is implicitly protected on Forever (it holds the
-- professions book's secure spell buttons: Take.lua), and nothing of ours hangs on it.
-- Not placed in a fight (the windows' frames are the game's rules then); looked at again after it.
local craftQueue
local craftOpen = false

local function QueueHost()
	if ns.Get("window") == "recipes" then return nil end
	local S = ns.state or {}
	if S.mode == "dui" then
		local P = ns.Pane
		return FirstShown({ { function() return P and P.HostWindow and P.HostWindow() end, "daylight" } })
	elseif S.mode == "mogul" then
		return FirstShown({ { function() return _G.DaylightMogulCraft end, "daylight" } })
	end
end

function Shop.Queue()
	local Q, Craft = ns.Queue, ns.Craft
	if not (Q and Craft) then return true end
	if InCombatLockdown() then return true end
	-- (The Recipes window has its Queue tab: no strip.)
	if ns.Get("window") == "recipes" then
		HideStrip(craftQueue)
		return true
	end
	local host, kind
	if craftOpen then host, kind = QueueHost() end
	if not host or Q.Count() == 0 then
		HideStrip(craftQueue)
		return host ~= nil or not craftOpen
	end
	craftQueue = craftQueue or NewStrip("DaylightRecipesQueueStrip", "craftqueue")
	craftQueue.redraw = Shop.Queue
	local S = ns.state or {}
	local here = Q.NextHere()
	local can = here and Craft.Count(here.spell) or 0
	-- (Craft Next off as its recipe is still to learn: the strip's note says so, as the Queue tab does.)
	local LearnWord = ns.Pages and ns.Pages.LearnWord
	local learn = here and can < 1 and LearnWord and LearnWord(here.spell) or nil
	local verb = L["Craft Next"]
	local lines = Q.Lines()
	local several = #lines > 1
	local list = Q.List()
	local count = Hex("ACCENT") .. #list .. "|r"
	local function Row(d, e)
		local line = Q.LineOf(e)
		local mine = line == S.line and not S.linked
		local made = mine and Craft.Count(e.spell) or nil
		local name = Doc.RecipeName(e.spell)
		local sub = several and ProfName(line) or nil
		if made then
			sub = (sub and sub .. " · " or "") .. (made < 1 and LearnWord and LearnWord(e.spell) or L["Can Make %d"]:format(made))
		end
		d:Row({ left = ("%s x %d"):format(name, e.count), leftInk = e == here and "VALUE" or "TEXT",
			right = made and ("%d / %d"):format(math.min(made, e.count), e.count) or nil,
			rightInk = made and (made >= e.count and "GOOD" or "WARN") or nil,
			sub = sub, subInk = "OFF", marked = e == here,
			tip = function(tip) tip:SetSpellByID(e.spell) end,
			shift = { text = L["Remove"], tip = L["Shift-click to remove from the list."], run = function()
				if Q.Place(e) then Q.Remove(e) end
			end },
			onClick = function()
				if mine and S.mode == "dui" and API.SelectCraftRecipe then pcall(API.SelectCraftRecipe, e.spell) end
			end })
	end
	Show(craftQueue, host, kind, "corner", {
		adopt = true, full = true, outer = host,
		lead = L["Queue (%d)"]:format(#list):gsub("%d+", count, 1),
		-- (One width while it counts down: as wide as the row with the longest words it can have.)
		steady = { leads = { L["Queue (%d)"]:format(#list) } },
		-- (The reason Craft Next is off is never dropped for room: the strip is wider while it says it.)
		note = learn, noteInk = "WARN", noteMust = learn ~= nil,
		main = here and Craft.Words(verb, here.spell, here.count, here) or verb,
		mainOff = not here or can < 1 or Craft.Making() ~= nil,
		onMain = function()
			-- (Its entry and count now, not the ones drawn: one may have been made or trimmed since.)
			local e = Q.NextHere()
			if e and not Craft.Making() then Craft.Make(e.spell, e.count, nil, e) end
		end,
		fill = function(_, d)
			for _, e in ipairs(list) do Row(d, e) end
			QuietRow(d, L["Clear All"], nil, function() Q.Clear() end)
		end,
	})
	return true
end

-- A craft began or ended (Craft.lua): Craft Next follows.
function Shop.CraftChanged()
	if craftQueue and craftQueue:IsShown() then Shop.Queue() end
end

-- Daylight UI's window shown or gone (its own events, API.md "The profession window"); DaylightMogul's
-- comes with the trade skill (Core.lua looks for it a frame later). The choice of window changed.
if ns.me and ns.me.On then
	ns.me.On("CraftShown", function() craftOpen = true Soon(Shop.Queue) end)
	ns.me.On("CraftProfessionChanged", function() Soon(Shop.Queue) end)
	ns.me.On("CraftHidden", function() HideStrip(craftQueue) end)
	ns.me.On("SettingChanged", function(scope, path)
		if path == "window" and scope == ADDON then Soon(Shop.Queue) end
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Trainer
-- ---------------------------------------------------------------------------------------------

local trainer
local trainerOpen = false

-- A trainer's service as a recipe: its spell (from the service's tooltip data, else its name).
-- The trainer's names are in the client's language, so the names matched are the game's own for
-- the data's recipes (the English ones only where the game has none). Made once, the first time a
-- name is needed: one name per recipe of the data, a few thousand lookups.
local byName
local function SpellOf(index, name)
	if C_TooltipInfo and C_TooltipInfo.GetTrainerService then
		local ok, data = pcall(C_TooltipInfo.GetTrainerService, index)
		if ok and type(data) == "table" and type(data.id) == "number" and ns.Recipes and ns.Recipes[data.id] then
			return data.id
		end
	end
	if not name then return nil end
	if not byName then
		byName = {}
		for spell in pairs(ns.Recipes or {}) do
			local n = ns.SpellName(spell)
			if n then byName[n] = byName[n] or spell end
		end
	end
	return byName[name]
end
-- (TrainerFacts.lua reads the skill and fee each trainer asks through the same match.)
Shop.ServiceSpell = SpellOf

local function TrainerHost()
	return FirstShown({
		{ function() return API.GetFrame and API.GetFrame("npc") end, "daylight" },
		{ function() return _G.ClassTrainerFrame end, "game" },
	})
end

-- The trainer's recipes you don't know: { index, spell, name, line, icon, available, cost, req }.
-- Also: the spells of the ones you know already (spell -> true), and every recipe's profession it
-- teaches, known or not, for telling which profession the trainer is for.
local function Services()
	local out, used, lines = {}, {}, {}
	local n = GetNumTrainerServices and GetNumTrainerServices() or 0
	for i = 1, n do
		local name, kind, icon = GetTrainerServiceInfo(i)
		local known = kind == "used"
		if name and known then
			local spell = SpellOf(i, name)
			if spell then
				used[spell] = true
				local data = ns.Recipes and ns.Recipes[spell]
				if data then lines[#lines + 1] = { line = data[1] } end
			end
		elseif name and kind ~= "header" then
			local spell = SpellOf(i, name)
			local data = spell and ns.Recipes and ns.Recipes[spell]
			local _, rank = nil, nil
			if GetTrainerServiceSkillReq then _, rank = GetTrainerServiceSkillReq(i) end
			out[#out + 1] = { index = i, spell = spell, name = name, line = data and data[1] or nil, icon = icon,
				available = kind == "available", cost = GetTrainerServiceCost and GetTrainerServiceCost(i) or 0,
				req = rank }
			if data then lines[#lines + 1] = { line = data[1] } end
		end
	end
	return out, used, lines
end

-- Learns a service, if it's still the one at its place (the list moves up as you learn).
-- (BuyTrainerService(index): the game's own Train button calls it from plain Lua,
-- Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:876; Daylight UI's the same, Npc/Train.lua:144.)
local function Learn(s)
	local name = GetTrainerServiceInfo(s.index)
	if name ~= s.name then return false end
	BuyTrainerService(s.index)
	return true
end

-- The trainer's profession: the one most of its recipes belong to (in the recipe data), or nil.
local function TrainerLine(list)
	local votes, best, most = {}, nil, 0
	for _, s in ipairs(list) do
		if s.line then
			votes[s.line] = (votes[s.line] or 0) + 1
			if votes[s.line] > most then best, most = s.line, votes[s.line] end
		end
	end
	return best
end

-- THE RULES OF LEARNING, the same shape as the rules of buying (above "The game's side of
-- buying"), each kept in one place:
--   1. ONLY WHAT THE PRESS SHOWED ....... BeginLearn's `allowed`: the recommended services that
--      could be learned at the press, by recipe (or "the next rank"). A run learns those and
--      nothing that becomes available while it runs (a rank learned opens more: another press).
--   2. ONLY AT THE TRAINER OF THE PRESS .. Learning. Every visit has a number (trainerSession: one
--      more on every TRAINER_SHOW and every TRAINER_CLOSED, the events the game's and Daylight
--      UI's trainer windows open and close on: Blizzard_APIDocumentationGenerated/
--      TrainerDocumentation.lua:45, 63; DaylightUI/Npc/Window.lua:697-714). A run carries the
--      number it began in and learns nothing under another.
--   3. ONE RUN AT A TIME ................. BeginLearn. A row's press is a run of one, so it obeys
--      the same rule; the run stays set until one STEP after its last service.
--   4. EACH SERVICE ONCE A VISIT ......... `taught`: what was sent to the trainer this visit is
--      not recommended, shown or sent again until the trainer is opened anew, however late the
--      trainer's own list drops it.
-- Each service is looked at again just before it is learned: still at its place in the trainer's
-- list (Learn), still available, your gold still enough.
local trainerSession = 0
local learnRun
local taught = {}

local function ServiceKey(s) return s.rank and "rank" or s.spell end

-- The trainer's NPC id, from the game's GUID for "npc" (never a secret one), or nil.
local function TrainerNpc()
	if not UnitGUID then return nil end
	local ok, guid = pcall(UnitGUID, "npc")
	local secret = rawget(_G, "issecretvalue")
	if not ok or type(guid) ~= "string" or (secret and secret(guid)) then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if kind ~= "Creature" then return nil end
	return tonumber(id)
end

-- What to learn at the open trainer: rec (the next rank this trainer offers, with .use,
-- .available; then the recipes the crafting route learns from this trainer, Route.LearnHere, from
-- the routes already worked out: never a solve), the trainer's profession.
local function Recommended()
	local list, _, lines = Services()
	local line = TrainerLine(lines)
	local c = ns.Store and ns.Store.Char()
	-- Maxed out, a profession you don't have, or one the data doesn't know: nothing to recommend.
	-- (The game's list now, Character.lua; the saved skill went stale with a profession dropped or a
	-- skill moved with its window shut: routes research B6/B8.)
	local prof = line and c and type(c.prof) == "table" and c.prof[line]
	local Ch = ns.Character
	if line and Ch and Ch.Rank then
		local rank, max = Ch.Rank(line)
		prof = rank and { skill = rank, max = max } or nil
	end
	if not line or type(prof) ~= "table" or (prof.skill or 0) >= TOP then return {}, line end
	local rec = {}
	-- The next rank (the trainer's own step service: the game's trainer window draws
	-- GetTrainerServiceStepIndex()'s service apart from the list the same way,
	-- Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:462, 830-838). `at`: the cap it lifts,
	-- the profession's own as last read.
	local at = (prof.max or 0) > 0 and prof.max or nil
	if at and GetTrainerServiceStepIndex and not taught.rank then
		local i = GetTrainerServiceStepIndex()
		if type(i) == "number" and i > 0 then
			local name, kind, icon = GetTrainerServiceInfo(i)
			-- (Offered once the game lets you train it, or once you're at the cap anyway.)
			if name and kind ~= "used" and kind ~= "header" and (kind == "available" or (prof.skill or 0) >= at) then
				local _, req = nil, nil
				if GetTrainerServiceSkillReq then _, req = GetTrainerServiceSkillReq(i) end
				-- (The character level the rank asks: Ranks.lua's, keyed by the cap it lifts the skill to.
				-- Forever has no GetTrainerServiceLevelReq: not in its API docs or Blizzard's code.)
				local ranks = ns.Ranks and ns.Ranks[line]
				local nextRank = type(ranks) == "table" and ranks[at + 75]
				table.insert(rec, 1, { index = i, name = name, icon = icon, available = kind == "available", req = req,
					level = type(nextRank) == "table" and nextRank.level or nil,
					cost = GetTrainerServiceCost and GetTrainerServiceCost(i) or 0, use = { at, at }, rank = true })
			end
		end
	end
	local R, npc = ns.Route, TrainerNpc()
	if npc and R and type(R.LearnHere) == "function" then
		local want = {}
		for _, spell in ipairs(R.LearnHere(npc) or {}) do want[spell] = true end
		for _, s in ipairs(list) do
			if s.spell and want[s.spell] and not taught[s.spell] then rec[#rec + 1] = s end
		end
	end
	return rec, line
end

-- RULE 2, ONLY AT THE TRAINER OF THE PRESS: whether `r` is the run under way, at the trainer
-- visit it began in, with that trainer still open. Asked before every service.
local function Learning(r)
	return r ~= nil and r == learnRun and trainerOpen and r.session == trainerSession
end

-- A trainer opened (open) or closed: another visit; a run of the last one is dead from here on.
local function NewTrainerSession(open)
	trainerSession = trainerSession + 1
	trainerOpen = open
	learnRun = nil
	taught = {}
end

-- The run's next service: the first of its own that can still be learned, the trainer's list read
-- again each time because learning moves its places (the way Daylight UI's own Train All goes
-- about it: Npc/Train.lua:219-232, one every 0.2 s). What your gold doesn't reach is said in chat.
local function LearnStep(r)
	if not Learning(r) then return end
	for _, s in ipairs((Recommended())) do
		local key = ServiceKey(s)
		if key and r.allowed[key] and s.available then
			r.allowed[key] = nil
			if (s.cost or 0) > Money() then
				r.skipped[#r.skipped + 1] = s.name
			elseif Learn(s) then
				taught[key] = true
				C_Timer.After(STEP, function() LearnStep(r) end)
				return
			end
		end
	end
	learnRun = nil
	if #r.skipped > 0 then
		ns.Print(L["Left out: %s."]:format(table.concat(r.skipped, ", ") .. " (" .. L["not enough gold"] .. ")"))
	end
	Shop.Refresh()
end

-- RULES 1 AND 3: begins a run of what is recommended and can be learned now (only: one of them,
-- a row's press), unless one is under way or the trainer is not the one of the press any more.
local function BeginLearn(token, only)
	if learnRun ~= nil or not trainerOpen or token ~= trainerSession then return false end
	local allowed, n = {}, 0
	for _, s in ipairs((Recommended())) do
		local key = ServiceKey(s)
		if key and s.available and (only == nil or only == key) then
			allowed[key] = true
			n = n + 1
		end
	end
	if n == 0 then return false end
	local r = { session = trainerSession, allowed = allowed, skipped = {} }
	learnRun = r
	LearnStep(r)
	Shop.Refresh()
	return true
end

function Shop.Learning() return learnRun ~= nil end

function Shop.Trainer()
	if not trainerOpen then return true end
	if IsTradeskillTrainer and not IsTradeskillTrainer() then return true end
	local host, kind = TrainerHost()
	if not host then return false end
	local rec = Recommended()
	local now, later, cost = 0, 0, 0
	for _, s in ipairs(rec) do
		if s.available then
			now = now + 1
			cost = cost + (s.cost or 0)
		else
			later = later + 1
		end
	end
	-- Nothing to learn here now: nothing of ours shows.
	if now == 0 then
		HideStrip(trainer)
		return true
	end
	trainer = trainer or NewStrip("DaylightRecipesTrainStrip", "trainer")
	local money = Money()
	Show(trainer, host, kind, "below", {
		lead = L["%s Recommended"]:format(Hex("ACCENT") .. now .. "|r"),
		cost = Calc.Money(cost),
		costInk = cost > money and "BAD" or "VALUE",
		note = later > 0 and L["+%d Later"]:format(later) or nil,
		main = L["Learn All Recommended"],
		mainOff = learnRun ~= nil,
		onMain = function() BeginLearn(trainerSession) end,
		fill = function(_, d)
			for _, s in ipairs(rec) do
				local left = s.rank and L["%s · Next Rank"]:format(s.name) or s.name
				local right, ink
				if not s.available then
					right, ink = s.req and Doc.SkillAt(s.req, s.level) or L["Later"], "OFF"
				elseif (s.cost or 0) > money then
					right, ink = Calc.Money(s.cost or 0), "BAD"
				else
					right, ink = L["Learn · %s"]:format(Calc.Money(s.cost or 0)), "GOOD"
				end
				-- (A press takes the service's key only: a run of one, worked out anew.)
				local key = ServiceKey(s)
				d:Row({ icon = s.icon, dim = not s.available, left = left, leftInk = s.available and "VALUE" or "TEXT",
					right = right, rightInk = ink, tip = function(tip) tip:SetTrainerService(s.index) end,
					onClick = (key and s.available and (s.cost or 0) <= money)
						and function() BeginLearn(trainerSession, key) end or nil })
			end
		end,
	})
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The tour's sample
-- ---------------------------------------------------------------------------------------------
-- The Shop Strip Tour (RecipesGuide.lua) with something to show for everyone, anywhere: strips made
-- by the code above (NewStrip, Show, Layout, DrawList) under a plain window of ours, filled from the
-- lists here. Every one is marked "Sample".
--   * It can do nothing. Its buttons and rows have no click, no Shift action, no tooltip and no
--     mouse (Dead, after every draw), and it is no window of a controller's (NewStrip).
--   * It is kept nowhere: whether its list is open is on the strip itself, never in Saved().
--   * A real strip that shows what the card says is lit instead. For what it doesn't show, the
--     sample stands clear of it, its list and its window; where there is no room for that, no sample.
-- Goods, prices of a vendor's and the rank's fee are the game's (itemsparse BuyPrice; Ranks.lua);
-- the counts and the Auction House's prices are made up.
do
	local TAILOR, SMITH = 197, 164
	local HOST_H, TOP_AT, MARGIN = 64, 90, 16
	local WIDE = { vendor = 360, trainer = 360, auction = 440 }
	local TITLE = { vendor = L["Sample Vendor"], trainer = L["Sample Trainer"], auction = L["Sample Auction House"] }
	local RANK_FEE = 500
	-- (item, how many, copper for one, whose)
	local VENDOR = {
		{ 2320, 8, 10, TAILOR },     -- Coarse Thread
		{ 2604, 2, 50, TAILOR },     -- Red Dye
		{ 2880, 4, 100, SMITH },     -- Weak Flux
	}
	-- (and at the Auction House: not checked yet; or how many are for sale, fewer than needed)
	local AUCTION = {
		{ 2589, 40, 90, TAILOR },                   -- Linen Cloth
		{ 2840, 20, 150, SMITH, lowest = true },    -- Copper Bar
		{ 2592, 12, 300, TAILOR, only = 7 },        -- Wool Cloth
	}
	-- What each card shows. face: what the first row's right side reads, as under the mouse ("hover")
	-- or with Shift held ("shift"); without: a row left out; light: what is lit.
	local CARDS = {
		strip = { "vendor", light = "host" },
		buying = { "vendor", "trainer", light = "strip" },
		list = { "vendor", "auction", open = true, face = "hover", light = "list" },
		tags = { "vendor", open = true, light = "head" },
		cheapest = { "vendor", "auction", open = true, light = "list" },
		remove = { "vendor", open = true, face = "shift", without = 2, removed = 1, light = "list" },
		prices = { "auction", open = true, light = "list" },
		bought = { "vendor", "auction", open = true, without = 1, light = "list" },
	}
	-- The real strips that show what a card says (cheapest and remove: only the sample surely does).
	local function RealShows(card, s)
		if card == "strip" then return true end
		if card == "buying" then return s.key ~= "auction" end
		if card == "prices" then return s.key == "auction" end
		if not s.list:IsShown() then return false end
		if card == "list" then return true end
		if card == "tags" then return s.key ~= "trainer" and (s.listHead or 0) > 0 end
		return card == "bought" and s.key ~= "trainer"
	end

	local made = {}      -- kind -> its strip (.sampleHost: the window it hangs on)
	local now            -- the card on show, or nil: no tour
	local function Nothing() end

	local function Dead(f, top)
		for _, child in ipairs({ f:GetChildren() }) do Dead(child) end
		f.onClick, f.onDouble, f.shift, f.hover, f.tip, f.tipFn = nil, nil, nil, nil, nil, nil
		if f:IsObjectType("Button") then f:SetScript("OnClick", nil) end
		-- (The window, the strip and the list take the mouse, so a press on them goes nowhere.)
		f:EnableMouse(top == true)
		f:EnableMouseWheel(false)
	end

	local function Host(kind)
		local h = CreateFrame("Frame", nil, UIParent)
		h:SetSize(WIDE[kind], HOST_H)
		h:SetFrameStrata("HIGH")
		h:Hide()
		ns.SkinWindow(h)
		h.title = Doc.Text(h, "head")
		h.title:SetPoint("TOPLEFT", h, "TOPLEFT", EDGE, -12)
		h.title:SetText(TITLE[kind])
		h.title:SetTextColor(Color("VALUE"))
		h.sub = Doc.Text(h, "small")
		h.sub:SetPoint("TOPLEFT", h.title, "BOTTOMLEFT", 0, -6)
		h.sub:SetText(L["For the tour only: nothing here is real."])
		h.sub:SetTextColor(Color("LABEL"))
		h:EnableMouse(true)
		return h
	end

	local function Rows(kind, card)
		local out = {}
		for i, r in ipairs(kind == "vendor" and VENDOR or AUCTION) do
			if i ~= card.without then out[#out + 1] = r end
		end
		return out
	end

	local function Draw(kind, card)
		local s = made[kind]
		if not s then
			s = NewStrip(nil, kind, true)
			s.sampleHost = Host(kind)
			made[kind] = s
		end
		local host = s.sampleHost
		host:Show()
		s.sampleOpen = card.open == true
		local o = {}
		local function Lead(words) return Hex("LABEL") .. L["Sample"] .. "|r · " .. words end
		local function Count(n) return Hex("ACCENT") .. n .. "|r" end
		if kind == "trainer" then
			o.lead = Lead(L["%s Recommended"]:format(Count(1)))
			o.cost = Calc.Money(RANK_FEE)
			o.main = L["Learn All Recommended"]
		else
			local vend = kind == "vendor"
			local rows, total, byLine = Rows(kind, card), 0, {}
			for i, r in ipairs(rows) do
				total = total + (r.only or r[2]) * r[3]
				byLine[i] = { by = { [r[4]] = true } }
			end
			o.lead = Lead((vend and L["%s Needed Here"] or L["%s To Buy"]):format(Count(#rows)))
			o.cost = (vend and L["Total: %s"] or L["Total AH Estimate: %s"]):format(Calc.Money(total))
			o.main = vend and L["Buy All Needed"] or L["Check Prices"]
			o.full = not vend
			o.fill = function(head, d)
				TagRow(head, Tags(byLine), nil, Nothing)
				for i, r in ipairs(rows) do
					local name, icon = Doc.ItemName(r[1], d)
					local n = r.only or r[2]
					local right, ink = Calc.Money(n * r[3]), vend and "VALUE" or "GOOD"
					local sub, subInk
					if vend then
						sub = n == 2 and L["Buys Both"] or Plural(n, "Buys %d", "Buys All %d"):format(n)
					elseif r.only then
						sub, ink, subInk = L["AH Estimate, for %d of the %d · No More for Sale"]:format(r.only, r[2]), "WARN", "WARN"
					else
						sub = L["%s, for All %d"]:format(L["AH Estimate"], n)
						if r.lowest then sub = L["%s · From the Lowest Price"]:format(sub) end
					end
					-- (The hover word is the Auction House's alone: a vendor's row has none.)
					local face = i == 1 and card.face or nil
					if face == "hover" and vend then face = nil end
					if face == "hover" then right, ink = L["Search"], "ACCENT" end
					if face == "shift" then right, ink = L["Remove"], "WARN" end
					local row = d:Row({ icon = icon, left = name .. " x " .. r[2], right = right, rightInk = ink, sub = sub, subInk = subInk })
					row.wash:SetShown(face ~= nil)
				end
				local more = 2
				QuietRow(d, (vend and Plural(more, "%d More Is Cheaper on the Auction House", "%d More Are Cheaper on the Auction House")
					or Plural(more, "%d More Is Cheaper at a Vendor", "%d More Are Cheaper at a Vendor")):format(more), false, Nothing)
				if card.removed then
					QuietRow(d, Plural(card.removed, "%d Removed From This List: Put It Back",
						"%d Removed From This List: Put Them Back"):format(card.removed), nil, Nothing)
				end
			end
		end
		Show(s, host, "daylight", kind == "auction" and "corner" or "below", o)
		Dead(s, true)
		s.list:EnableMouse(true)
		return s
	end

	-- A frame's box in the screen's units, or nil.
	local function Rect(f)
		if not Visible(f) then return nil end
		local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
		if not (l and b and w and h) then return nil end
		local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
		return { l = l * k, b = b * k, r = (l + w) * k, t = (b + h) * k }
	end

	-- What the sample stands clear of: the real strips, their lists, and the vendor's, trainer's and
	-- Auction House's windows.
	local function InTheWay()
		local out = {}
		local function add(f) out[#out + 1] = f and Rect(f) or nil end
		for _, s in ipairs(strips) do
			if not s.sample and s:IsShown() then
				add(s)
				add(s.list)
			end
		end
		if merchantOpen then add((VendorHost())) end
		if trainerOpen then add((TrainerHost())) end
		if ahOpen then add((AHHost())) end
		return out
	end

	local function Put(card)
		local wide, tall = -MARGIN, 0
		for _, kind in ipairs(card) do wide = wide + WIDE[kind] + MARGIN end
		local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
		local function At(x)
			for _, kind in ipairs(card) do
				local h = made[kind] and made[kind].sampleHost
				if h then
					h:ClearAllPoints()
					h:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -TOP_AT)
				end
				x = x + WIDE[kind] + MARGIN
			end
		end
		local middle = (sw - wide) / 2
		for _, kind in ipairs(card) do if not made[kind] then Draw(kind, card) end end
		At(middle)
		for _, kind in ipairs(card) do
			local s = Draw(kind, card)
			tall = math.max(tall, HOST_H + s:GetHeight() + (s.list:IsShown() and s.list:GetHeight() or 0))
		end
		local way = InTheWay()
		for _, x in ipairs({ middle, sw - wide - MARGIN, MARGIN }) do
			local clear = x >= 0 and x + wide <= sw
			for _, r in ipairs(way) do
				if r.l < x + wide and r.r > x and r.b < sh - TOP_AT and r.t > sh - TOP_AT - tall then clear = false end
			end
			if clear then
				At(x)
				return true
			end
		end
		return false
	end

	local function Away(keep)
		for kind, s in pairs(made) do
			local stay = false
			for _, k in ipairs(keep or {}) do if k == kind then stay = true end end
			if not stay then
				s:Hide()
				s.sampleHost:Hide()
			end
		end
	end

	-- A card of the tour comes up: its sample, unless a real strip shows the same.
	function Shop.SampleShow(id)
		local card = CARDS[id]
		if not card then return end
		now = id
		local real = Shop.TourPart()
		if real and RealShows(id, real) then return Away() end
		Away(card)
		if not Put(card) then Away() end
	end

	-- The tour is over, however it ended.
	function Shop.SampleHide()
		now = nil
		Away()
	end

	-- What the card lights of the sample; nil: no sample up.
	function Shop.SampleParts()
		local card = now and CARDS[now]
		if not card then return nil end
		local out = {}
		for _, kind in ipairs(card) do
			local s = made[kind]
			if not (s and s:IsShown()) then return nil end
			out[#out + 1] = s
			if card.light == "host" then out[#out + 1] = s.sampleHost end
			if card.light == "head" then out[#out + 1] = s.head.scroll end
			if card.light == "list" then out[#out + 1] = s.list end
		end
		return out
	end

	-- Something it depends on changed (a real strip or window came or went, an item's name arrived):
	-- looked at again a moment later, once for all of it.
	local again = false
	function Shop.SampleAgain()
		if not now or again then return end
		again = true
		C_Timer.After(0, function()
			again = false
			if not now then return end
			Shop.SampleShow(now)
			if ns.Guide and ns.Guide.Running() then ns.Guide.Paint(true) end
		end)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------------------------

-- Bags, gold, prices, the queue or a hand-off changed: the strips up are drawn again (once, a moment
-- later, after the bag snapshot has been read).
local queued = false
function Shop.Refresh()
	-- (The pinned list counts the same, with no vendor or window open too: Modules/PinnedList.lua.)
	if ns.PinnedList then ns.PinnedList.Refresh() end
	if queued then return end
	if not (merchantOpen or ahOpen or trainerOpen or craftOpen) then return end
	queued = true
	C_Timer.After(0.2, function()
		queued = false
		if merchantOpen then Shop.Vendor() end
		if ahOpen then Shop.Auction() end
		if trainerOpen then Shop.Trainer() end
		if craftOpen then Shop.Queue() end
		-- (A controller: a list drawn again has other rows than the cursor was on. The game finds
		-- its stops again and the cursor leaves one that is gone: DaylightUI/Pad.lua:1153-1175,
		-- through Guide.lua's guarded Pad.)
		for _, s in ipairs(strips) do
			if s:IsShown() and s.list:IsShown() then
				ns.Pad.Settle()
				break
			end
		end
	end)
end

-- The question put away, if it is `owner`'s (a strip's): the Unlearn question, asked over the
-- profession window through the same box (WindowMenu.lua), stays up when a vendor closes.
local function HideQuestion(owner)
	if confirm and ((owner ~= nil and confirm.owner == owner) or confirm.patterns) then confirm:Hide() end
end

-- A vendor selling the routes' patterns (RouteExtras.PatternsOnShelf; Professionally Lost's
-- UI/Buying.lua second question): asked once a visit, "Route Pattern Vendors" on. Yes buys each one
-- (BuyMerchantItem, the first inside the press, the rest STEP apart as a run's are).
local askedPatterns
function Shop.AskPatterns()
	if not merchantOpen or askedPatterns == session or ns.Get("zoneVendors") == false then return true end
	local X = ns.RouteExtras
	local list = X and X.PatternsOnShelf and X.PatternsOnShelf(Shop.Shelf()) or {}
	if #list == 0 then return true end
	askedPatterns = session
	local names, total = {}, 0
	for _, p in ipairs(list) do
		names[#names + 1] = Name(p.item)
		total = total + p.price
	end
	local token = session
	Confirm(nil, table.concat(names, "\n"), total, function()
		for i, p in ipairs(list) do
			local function buy()
				if session ~= token or not merchantOpen then return end
				local s = Shop.Shelf()[p.item]
				if s and s.unit * (s.stack or 1) <= Money() then pcall(BuyMerchantItem, s.index) end
			end
			if i == 1 then buy() else C_Timer.After((i - 1) * STEP, buy) end
		end
	end, { title = Plural(#list, "Buy %d Route Pattern?", "Buy %d Route Patterns?"):format(#list), yes = L["Buy"], patterns = true })
	return true
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE", "AUCTION_HOUSE_SHOW",
	"AUCTION_HOUSE_CLOSED", "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "BAG_UPDATE_DELAYED",
	"PLAYER_MONEY", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "PLAYER_REGEN_ENABLED",
	-- (A recipe learned: the queue's strip says it is to learn no more, and Craft Next follows. Shop.Refresh.)
	"NEW_RECIPE_LEARNED" }) do
	pcall(events.RegisterEvent, events, e)
end
-- An item a strip's list waited on came (its doc's D:Wait, through ns.ItemArrived: GloweyLib's
-- Items.lua hears the item event only while something waits).
function Shop.ItemArrived(itemID)
	for _, s in ipairs(strips) do
		if s.sample and s:IsShown() and s.doc:Waiting(itemID) then Shop.SampleAgain() end
	end
	for _, s in ipairs(strips) do
		if not s.sample and s:IsShown() and s.list:IsShown() and s.doc:Waiting(itemID) then Shop.Refresh() return end
	end
end
-- (The tour's sample stands clear of these windows, which show, and move, a moment after their event.)
local WINDOWS = { MERCHANT_SHOW = true, MERCHANT_CLOSED = true, TRAINER_SHOW = true, TRAINER_CLOSED = true,
	AUCTION_HOUSE_SHOW = true, AUCTION_HOUSE_CLOSED = true }
events:SetScript("OnEvent", function(_, event)
	if WINDOWS[event] then
		for _, t in ipairs({ 0, 0.3, 1 }) do C_Timer.After(t, Shop.SampleAgain) end
	end
	if event == "MERCHANT_SHOW" then
		-- (Another visit, rule 3: also when it comes with no MERCHANT_CLOSED before it.)
		NewSession(true)
		HideQuestion(vendor)
		Soon(Shop.Vendor)
		Soon(Shop.AskPatterns)
	elseif event == "MERCHANT_CLOSED" then
		NewSession(false)
		HideStrip(vendor)
		HideQuestion(vendor)
	elseif event == "AUCTION_HOUSE_SHOW" then
		ahOpen = true
		-- (Another visit: the list on show is settled anew, what the filter left out is hidden again.)
		visit.auction = {}
		Soon(Shop.Auction)
	elseif event == "AUCTION_HOUSE_CLOSED" then
		ahOpen = false
		visit.auction = {}
		HideStrip(auction)
	elseif event == "TRAINER_SHOW" then
		NewTrainerSession(true)
		Soon(Shop.Trainer)
	elseif event == "TRAINER_CLOSED" then
		NewTrainerSession(false)
		HideStrip(trainer)
	elseif event == "TRAINER_UPDATE" then
		if trainerOpen then Soon(Shop.Trainer) end
	elseif event == "TRADE_SKILL_SHOW" then
		-- (The queue's strip, under a docked profession window: Shop.Queue.)
		craftOpen = true
		Soon(Shop.Queue)
	elseif event == "TRADE_SKILL_CLOSE" then
		craftOpen = false
		HideStrip(craftQueue)
	elseif event == "PLAYER_REGEN_ENABLED" then
		if craftOpen then Soon(Shop.Queue) end
	else
		Shop.Refresh()
	end
end)
