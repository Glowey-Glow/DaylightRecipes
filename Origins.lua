-- Where the materials a character owns came from: gathered (picked, mined, skinned, fished or looted),
-- bought (at the Auction House or a vendor, with what was paid when the game said), or unknown (owned
-- before this was kept, or come by mail, trade or a way none of these sees). The route's totals take
-- what is owned off Total Purchase Cost by these (owner, 2026-12-15: "keep track of if the player gained
-- the materials through their own foraging or if they purchased it").
--
-- The game keeps no origin on an item: twenty Thick Leather in the bags are alike. So this is a ledger
-- per character, Store.Char().origins[item] = { { origin, count, paid each (copper) or nil }, ... },
-- oldest first, and it only explains the counts Store reads (bags, bank, mail, Auction House purchases
-- not in the mail yet: Store.Mine), which stay the truth:
--   * a count that grows takes the origins events just reported for that item (Origins.Note), in order;
--     what none explains is unknown;
--   * a count that falls takes from the oldest first (crafted, sold, mailed, destroyed);
--   * a craft's product takes the origins of what the craft used (the falls in the same settle), so a bar
--     smelted from mined ore is gathered and one from bought ore is bought.
-- The first settle for a character books what it holds as unknown. A settle waits while the bank or the
-- mailbox is open (an item moved there shows in two counts for a moment) and runs once they close.
--
-- Events (all in Forever's API docs or Blizzard's own Forever code; nothing polls):
--   LOOT_READY (LootDocumentation) and GetLootSlotLink / GetLootSlotInfo (LootFrame.lua:228): gathered.
--   Store.NoteWon (COMMODITY_PURCHASED / _SUCCEEDED / ITEM_PURCHASED), priced by COMMODITY_PRICE_UPDATED
--     (AuctionHouseDocumentation: updatedUnitPrice), the quote the purchase confirms: bought.
--   A vendor's window (MERCHANT_SHOW to MERCHANT_CLOSED, and MERCHANT_UPDATE): what it sells and for how
--     much, read as Store's ReadMerchant reads it (GetMerchantItemID, as Blizzard's MerchantFrame.lua:359;
--     C_MerchantFrame.GetItemInfo: price for stackCount). A rise of one of those while it is open (or just
--     closed), that no loot explains, is bought there at its price. (No hook on the game's BuyMerchantItem:
--     guard's hook rule. A buyback of an item the vendor also sells counts as bought there.)
--   UNIT_SPELLCAST_SUCCEEDED of one of ns.Recipes' spells: its product is crafted.
-- luacheck: read globals GetLootSlotInfo GetMerchantNumItems GetMerchantItemID
local _, ns = ...
if not ns.ok then return end

local Origins = {}
ns.Origins = Origins

Origins.WAIT = 120      -- seconds an event's note waits for its count to grow
Origins.SETTLE = 0.3    -- seconds after a change before a settle (one timer a burst)

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end end
local function Now() return (GetTime and GetTime()) or 0 end

-- Items any recipe uses (the only ones kept).
local tracked
local function Tracked()
	if tracked then return tracked end
	tracked = {}
	for _, data in pairs(ns.Recipes or {}) do
		local mats = type(data) == "table" and data[3]
		for i = 1, #(type(mats) == "table" and mats or {}), 2 do tracked[mats[i]] = true end
	end
	return tracked
end
function Origins.Forget() tracked = nil end

local function Ledger(make)
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if not c then return nil end
	if make and type(c.origins) ~= "table" then c.origins = {} end
	return type(c.origins) == "table" and c.origins or nil, c
end

local function Total(list)
	local n = 0
	for _, e in ipairs(list or {}) do n = n + (e[2] or 0) end
	return n
end

local function Push(list, o, n, p)
	if n <= 0 then return end
	local last = list[#list]
	if last and last[1] == o and last[3] == p then
		last[2] = last[2] + n
	else
		list[#list + 1] = { o, n, p }
	end
end

-- Takes `n` from the oldest entries of `list`; what it took, in the same shape.
local function TakeOldest(list, n)
	local took = {}
	while n > 0 and list[1] do
		local e = list[1]
		local k = min(e[2], n)
		took[#took + 1] = { e[1], k, e[3] }
		e[2] = e[2] - k
		n = n - k
		if e[2] <= 0 then table.remove(list, 1) end
	end
	return took
end

-- ---------------------------------------------------------------------------------------------
-- What events say, waiting for the counts
-- ---------------------------------------------------------------------------------------------

local notes = {}      -- item -> { { origin, count, paid each, at }, ... } in order
local crafts = {}     -- product item -> at (a craft of it landed; kept WAIT, as notes: the bags are read
                      -- after the cast's own settle, Store.lua's BAG_UPDATE_DELAYED)
local crafted = {}    -- product item -> { { units, at, spell =, own =, heard =, held = }, ... }: how many the casts made, one
                      -- entry each, for the lists between characters. No file says whether the cast or the bags' change
                      -- is heard first, and the bags are read after the cast's own settle: a cast's units wait WAIT, as
                      -- notes. own: for the character's own queue entry (CastFor), told to no list; heard: CastFor said
                      -- which; held: the bank or the mailbox kept it from settling, so it waits past WAIT until one runs.
local words = {}      -- spell -> { at =, own or not, ... }: CastFor's words on casts NoteCraft hasn't heard of yet
local SAME = 0.1      -- seconds within which the two words on a cast (both on its one event) are about the same cast
local settledAt       -- GetTime() of the last settle that ran
local shopOpen = false
local shop = {}      -- item -> copper each: what the open vendor sells (no gold price: false)
local shopUntil       -- GetTime() its window closed at, plus SHOP_AFTER; nil while open or none
Origins.SHOP_AFTER = 5   -- seconds after a vendor closes that a late count still counts as bought there

-- An event's word on `n` of `item`: origin "g" (gathered) or "b" (bought, `paid` copper each or nil).
function Origins.Note(origin, item, n, paid)
	if type(item) ~= "number" or type(n) ~= "number" or n <= 0 or not Tracked()[item] then return end
	local list = notes[item] or {}
	notes[item] = list
	list[#list + 1] = { origin, n, paid, Now() }
	Origins.SettleSoon()
end

function Origins.NoteCraft(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	local made = type(data) == "table" and type(data[4]) == "table" and data[4][1]
	if type(made) ~= "number" or not Tracked()[made] then return end
	crafts[made] = Now()
	local each
	if ns.Calc and ns.Calc.Output then each = select(2, ns.Calc.Output(spell)) end
	each = tonumber(each) or tonumber(data[4][2]) or 1
	local note = { max(1, ceil(each)), Now(), spell = spell, held = ns.Store and ns.Store.Busy and ns.Store.Busy() or nil }
	local w = words[spell]
	if w and note[2] - w.at <= SAME and w[1] ~= nil then note.own, note.heard = table.remove(w, 1), true end
	crafted[made] = crafted[made] or {}
	table.insert(crafted[made], note)
	Origins.SettleSoon()
end

-- Whose work the cast of `spell` just finished was, from where the queue counts it (Queue.Made, once a cast): own = it
-- took down an entry of the character's own. Not own: a list's entry, or no entry has the recipe. Heard before or after
-- NoteCraft on the same event: the two are matched one to one. A cast nothing is said of counts for the lists.
function Origins.CastFor(spell, own)
	own = own and true or false
	local now = Now()
	local data = ns.Recipes and ns.Recipes[spell]
	local made = type(data) == "table" and type(data[4]) == "table" and data[4][1]
	for _, e in ipairs(made and crafted[made] or {}) do
		if e.spell == spell and not e.heard and now - e[2] <= SAME then
			e.own, e.heard = own, true
			return
		end
	end
	local w = words[spell]
	if not w or now - w.at > SAME then
		w = {}
		words[spell] = w
	end
	w.at = now
	w[#w + 1] = own
end

local function Waits(e, now) return e.held or now - e[2] <= Origins.WAIT end

-- Of `more` new units of an item, how many the casts still waiting made, and how many of those are for the lists; those
-- casts are used up. The lists' first: what an own cast's note has over (a craft made fewer than noted) takes none of theirs.
local function FromCasts(item, more, now)
	local list, n, forLists = crafted[item], 0, 0
	for pass = 1, 2 do
		local i = 1
		while list and list[i] and n < more do
			local e = list[i]
			if (e.own == true) ~= (pass == 2) then
				i = i + 1
			else
				local k = Waits(e, now) and min(e[1], more - n) or 0
				n, e[1] = n + k, e[1] - k
				if pass == 1 then forLists = forLists + k end
				if k == 0 or e[1] <= 0 then table.remove(list, i) end
			end
		end
	end
	if list and not list[1] then crafted[item] = nil end
	return n, forLists
end

-- A settle put off by the bank or the mailbox: the casts no settle has seen yet wait for the first one after it closes.
local function Hold()
	for _, list in pairs(crafted) do
		for _, e in ipairs(list) do
			if settledAt == nil or e[2] >= settledAt then e.held = true end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Settling the ledger against the counts
-- ---------------------------------------------------------------------------------------------

-- What a craft's product gets from what crafts used in this settle: `n` split by the used units'
-- origins (gathered, bought with what was paid, unknown), in that order.
local function FromPool(pool, n, into)
	local g, b, u, paid = 0, 0, 0, 0
	for _, e in ipairs(pool) do
		if e[1] == "g" then g = g + e[2]
		elseif e[1] == "b" then b = b + e[2]; paid = paid + (e[3] or 0) * e[2]
		else u = u + e[2] end
	end
	local all = g + b + u
	if all == 0 then
		Push(into, "u", n)
		return
	end
	local ng = floor(n * g / all + 0.5)
	local nb = min(n - ng, floor(n * b / all + 0.5))
	Push(into, "g", ng)
	if nb > 0 then Push(into, "b", nb, paid > 0 and floor(paid / nb + 0.5) or nil) end
	Push(into, "u", n - ng - nb)
end

-- What a settle saw come in, told to the lists between this account's characters (Data/WorkLists.lua): { [item] = units },
-- how: "g" gathered, "c" crafted by this character, "u" taken from the letters of a list's receiver (Store.TakenMail),
-- from: that character's GUID. Its trouble never undoes a settle.
local function Tell(rises, how, from)
	local W = ns.WorkLists
	if not (W and W.Gained) then return end
	for item, n in pairs(rises) do
		local ok, err = pcall(W.Gained, item, how, n, from)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

function Origins.Settle()
	local Store = ns.Store
	if not (Store and Store.Mine) then return false end
	if Store.Busy and Store.Busy() then
		Hold()
		return false
	end
	local mine = Store.Mine()
	if type(mine) ~= "table" then return false end
	local ledger, c = Ledger(true)
	if not ledger then return false end
	local want = Tracked()
	local changed = false
	-- (The first settle: what is held now, unknown.)
	if not c.originsSince then
		c.originsSince = time and time() or 0
		for item, n in pairs(mine) do
			if want[item] and n > 0 then ledger[item] = { { "u", n } } end
		end
		wipe(notes)
		wipe(crafts)
		wipe(crafted)
		return true
	end
	local now = Now()
	settledAt = now
	-- Falls first: the oldest go. What crafts used is kept for their products.
	local pool = {}
	local crafting = next(crafts) ~= nil
	for item, list in pairs(ledger) do
		local had, has = Total(list), mine[item] or 0
		if had > has then
			local took = TakeOldest(list, had - has)
			if crafting then for _, e in ipairs(took) do pool[#pool + 1] = e end end
			changed = true
		end
		if #list == 0 then ledger[item] = nil end
	end
	-- Rises: a craft's product from the pool, then the events' notes in order, then unknown.
	-- (For the lists between characters: gathered is only what the notes say was, crafted only what this character's
	-- casts made, but for its own queue entries. No unit is both: the casts' come first, and the notes explain only units
	-- past those.)
	local gathered, made = {}, {}
	for item, has in pairs(mine) do
		if want[item] then
			local list = ledger[item] or {}
			local more = has - Total(list)
			if more > 0 then
				local waiting = notes[item]
				local own, forLists = FromCasts(item, more, now)
				if forLists > 0 then made[item] = forLists end
				if crafts[item] and pool[1] then
					local noted = min(more - own, Total(waiting))
					FromPool(pool, more - noted, list)
					more, own = noted, 0
				end
				more = more - own
				while more > 0 and waiting and waiting[1] do
					local e = waiting[1]
					local k = min(e[2], more)
					Push(list, e[1], k, e[3])
					if e[1] == "g" then gathered[item] = (gathered[item] or 0) + k end
					e[2], more = e[2] - k, more - k
					if e[2] <= 0 then table.remove(waiting, 1) end
				end
				more = more + own
				if more > 0 and shop[item] ~= nil and (shopUntil == nil or now <= shopUntil) then
					Push(list, "b", more, shop[item] or nil)
					more = 0
				end
				Push(list, "u", more)
				ledger[item] = list
				changed = true
			end
		end
	end
	-- What events said that no count took within WAIT goes.
	for item, list in pairs(notes) do
		for i = #list, 1, -1 do
			if now - (list[i][4] or 0) > Origins.WAIT then table.remove(list, i) end
		end
		if #list == 0 then notes[item] = nil end
	end
	for item, at in pairs(crafts) do
		if now - at > Origins.WAIT then crafts[item] = nil end
	end
	for item, list in pairs(crafted) do
		-- (This is the settle a held one waited for: from here on its own time counts.)
		for i = #list, 1, -1 do
			list[i].held = nil
			if not Waits(list[i], now) then table.remove(list, i) end
		end
		if not list[1] then crafted[item] = nil end
	end
	if shopUntil and now > shopUntil then
		wipe(shop)
		shopUntil = nil
	end
	if changed then Store.version = (Store.version or 0) + 1 end
	Tell(gathered, "g")
	Tell(made, "c")
	-- (Not the unknown rises above: a letter's goods are in the count from the mail's first reading, taken or not, and the
	-- bank, a trade or anything else unseen is no arrival. Only what was taken from letters.)
	if Store.TakenMail then
		for from, items in pairs(Store.TakenMail()) do Tell(items, "u", from) end
	end
	return changed
end

local settleTimer = false
function Origins.SettleSoon()
	if settleTimer or not (C_Timer and C_Timer.After) then return end
	settleTimer = true
	C_Timer.After(Origins.SETTLE, function()
		settleTimer = false
		local ok, changed = pcall(Origins.Settle)
		if not ok then
			if geterrorhandler then geterrorhandler()(changed) end
			return
		end
		if changed and ns.ChangedSoon and ns.ShowingPlan and ns.ShowingPlan() then ns.ChangedSoon() end
	end)
end

-- ---------------------------------------------------------------------------------------------
-- What the route asks: the owned units it uses, by origin
-- ---------------------------------------------------------------------------------------------

-- Of `item`'s owned units, oldest first, the `n` after the first `skip`: { g = n, b = n, u = n,
-- paid = copper for the bought ones whose price is known, unpaid = bought ones with no price }.
-- Units past the ledger (none kept yet) are unknown.
function Origins.Split(item, skip, n)
	local out = { g = 0, b = 0, u = 0, paid = 0, unpaid = 0 }
	if (n or 0) <= 0 then return out end
	local ledger = Ledger(false)
	local list = ledger and ledger[item] or {}
	skip = skip or 0
	for _, e in ipairs(list) do
		if n <= 0 then break end
		local k = e[2]
		if skip > 0 then
			local s = min(skip, k)
			skip, k = skip - s, k - s
		end
		k = min(k, n)
		if k > 0 then
			if e[1] == "g" then
				out.g = out.g + k
			elseif e[1] == "b" then
				out.b = out.b + k
				if e[3] then out.paid = out.paid + e[3] * k else out.unpaid = out.unpaid + k end
			else
				out.u = out.u + k
			end
			n = n - k
		end
	end
	out.u = out.u + max(n, 0)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- The events
-- ---------------------------------------------------------------------------------------------

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

-- The loot window: each item slot, gathered.
function Origins.Looted()
	local num = GetNumLootItems and plain(GetNumLootItems()) or 0
	if type(num) ~= "number" then return end
	local itemType = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1
	for slot = 1, num do
		local kind = GetLootSlotType and plain(GetLootSlotType(slot))
		local link = GetLootSlotLink and plain(GetLootSlotLink(slot))
		if (kind == nil or kind == itemType) and type(link) == "string" then
			local id = tonumber(link:match("item:(%d+)"))
			local qty = GetLootSlotInfo and plain(select(3, GetLootSlotInfo(slot)))
			if id then Origins.Note("g", id, type(qty) == "number" and qty > 0 and qty or 1) end
		end
	end
end

-- The open vendor's window: each material it sells, at its price for one (false: not for gold).
function Origins.ReadShop()
	wipe(shop)
	shopUntil = nil
	local n = GetMerchantNumItems and plain(GetMerchantNumItems()) or 0
	if type(n) ~= "number" or not GetMerchantItemID then return end
	local want = Tracked()
	for i = 1, n do
		local id = plain(GetMerchantItemID(i))
		if type(id) == "number" and want[id] then
			local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
			local stack = type(info) == "table" and max(plain(info.stackCount) or 1, 1) or 1
			local price = type(info) == "table" and plain(info.price) or nil
			local extended = type(info) == "table" and info.hasExtendedCost
			shop[id] = (type(price) == "number" and price > 0 and not extended) and floor(price / stack + 0.5) or false
		end
	end
end

function Origins.ShopClosed()
	shopUntil = Now() + Origins.SHOP_AFTER
	Origins.SettleSoon()
end

-- The Auction House's quote for the commodity being bought (what COMMODITY_PURCHASED then confirms).
local quote
function Origins.Quote(unit)
	quote = (type(unit) == "number" and unit > 0) and { unit = unit, at = Now() } or nil
end
-- An Auction House purchase Store counted: a commodity at the quote it confirmed; a single item
-- (ITEM_PURCHASED, no price in its payload) with no price.
function Origins.Won(item, count, single)
	local each
	if not single and quote and Now() - quote.at < 60 then each = quote.unit end
	Origins.Note("b", item, count, each)
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "LOOT_READY", "COMMODITY_PRICE_UPDATED", "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	if type(f.RegisterUnitEvent) == "function" then
		pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
	end
	f:SetScript("OnEvent", function(_, event, a, _, c)
		if event == "LOOT_READY" then
			Origins.Looted()
		elseif event == "COMMODITY_PRICE_UPDATED" then
			Origins.Quote(plain(a))
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			local spell = plain(c)
			if type(spell) == "number" then Origins.NoteCraft(spell) end
		elseif event == "MERCHANT_SHOW" then
			-- (Forever can show the vendor's window a moment after the event: Store.lua's MERCHANT_SHOW.)
			wipe(shop)
			shopUntil, shopOpen = nil, true
			if C_Timer and C_Timer.After then
				C_Timer.After(0.3, function() if shopOpen then Origins.ReadShop() end end)
			end
		elseif event == "MERCHANT_UPDATE" then
			-- (Only while open: an update after MERCHANT_CLOSED would keep the vendor open for good.)
			if shopOpen then Origins.ReadShop() end
		elseif event == "MERCHANT_CLOSED" then
			shopOpen = false
			Origins.ShopClosed()
		end
	end)
end
