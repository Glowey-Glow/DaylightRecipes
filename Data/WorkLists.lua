-- The lists one of the account's characters sends another: what to gather or craft for it, how
-- many, and how far along that is. Account wide, DaylightRecipesDB.workLists, characters by GUID:
--   { v = 1, next = 8, lists = { [7] = { id, v, kind = "gather"|"craft", from, to (GUIDs),
--     fromName, toName (fallbacks), rules, faction, made, seen, closed, why = "done"|"cancelled"|"declined",
--     route = { line, key, skill, target } or nil, parent = the id of the list this one serves or nil,
--     items = { { item, want, asked, done, sent, got, spell }, ... } } }, bad = { ... } }
-- Of each item: want = the whole amount asked, asked = the last amount above 0 (what "Wait for" puts
-- back after Buy Instead), done = gathered or crafted for this list, sent = marked as mailed, got = arrived,
-- spell = the recipe to craft it by (always there on a craft list). All amounts are units, never crafts.
-- The sender writes want, got, cancel and dismiss, and raises done and sent to got (MarkReceived); the
-- receiver writes seen, done, sent and decline.
--
-- The version of the saved file (Store's DB_VERSION) doesn't change for this table: an older version
-- of the plugin never reads it and keeps it. The table and each list have a version of their own (v):
-- a later one is shown and never written. What is damaged is moved to `bad` (a list's own damaged
-- items to that list's `bad`), never thrown away, and the rest goes on.
--
-- Nothing here listens to an event or runs on a timer. Every change raises Store.version, then calls
-- ns.Changed (which draws once a frame however often it is called).
local _, ns = ...
if not ns.ok then return end

local WorkLists = {}
ns.WorkLists = WorkLists

local VERSION = 1
WorkLists.KEEP_DAYS = 30       -- days a closed list stays
WorkLists.KEEP_CLOSED = 100    -- closed lists kept at most, the newest (an open one never goes by itself)
WorkLists.MAX_WANT = 100000    -- the most of one item

local KINDS = { gather = true, craft = true }
local WHY = { done = true, cancelled = true, declined = true }

local floor, min, max = math.floor, math.min, math.max

-- A finite number, or nil.
local function Num(v)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- A whole amount, 0 for anything else.
local function Amount(v) return min(max(floor(Num(v) or 0), 0), WorkLists.MAX_WANT) end

local function Newer(t) return (tonumber(t.v) or VERSION) > VERSION end

local function Me() return UnitGUID and UnitGUID("player") or nil end

-- What the receiver has had for an item: counted, or already marked as sent without being counted.
local function Have(i) return max(i.done, i.sent) end

-- ---------------------------------------------------------------------------------------------
-- The saved table
-- ---------------------------------------------------------------------------------------------

-- One list made safe to read: false when it can't be one.
local function RepairList(id, l)
	if type(l) ~= "table" or type(l.items) ~= "table" or type(l.kind) ~= "string" then return false end
	if type(l.from) ~= "string" or type(l.to) ~= "string" or l.from == "" or l.to == "" or l.from == l.to then return false end
	local keys, bad = {}, {}
	for k, i in pairs(l.items) do
		-- (To craft without a recipe: damaged too, Send never makes one.)
		if Num(k) and type(i) == "table" and Num(i.item) and Num(i.want) and (l.kind ~= "craft" or Num(i.spell)) then keys[#keys + 1] = k else bad[#bad + 1] = i end
	end
	if #keys == 0 then return false end
	table.sort(keys)
	local items = {}
	for n, k in ipairs(keys) do
		local i = l.items[k]
		i.want, i.done, i.sent, i.got = Amount(i.want), Amount(i.done), Amount(i.sent), Amount(i.got)
		i.asked = Num(i.asked) and Amount(i.asked) or i.want
		items[n] = i
	end
	l.items = items
	if #bad > 0 then
		if type(l.bad) ~= "table" then l.bad = {} end
		for _, i in ipairs(bad) do l.bad[#l.bad + 1] = i end
	end
	l.id, l.v = id, VERSION
	l.fromName = type(l.fromName) == "string" and l.fromName or ""
	l.toName = type(l.toName) == "string" and l.toName or ""
	l.made, l.seen, l.parent = Num(l.made) or 0, Num(l.seen), Num(l.parent)
	if type(l.route) ~= "table" then l.route = nil end
	if l.closed ~= nil then
		-- (A time that is damaged or still to come counts as now, so the list stays its full time.)
		l.closed = min(Num(l.closed) or time(), time())
	end
	return true
end

-- Closed lists past their time, and the oldest closed ones past the limit. Open and newer ones stay.
local function Prune(w)
	local closed, now = {}, time()
	for id, l in pairs(w.lists) do
		if type(l) == "table" and not Newer(l) and l.closed then
			if now - l.closed > WorkLists.KEEP_DAYS * 86400 then
				w.lists[id] = nil
			else
				closed[#closed + 1] = l
			end
		end
	end
	if #closed <= WorkLists.KEEP_CLOSED then return end
	table.sort(closed, function(a, b)
		if a.closed ~= b.closed then return a.closed > b.closed end
		return a.id > b.id
	end)
	for n = WorkLists.KEEP_CLOSED + 1, #closed do w.lists[closed[n].id] = nil end
end

local checked       -- the saved table Repair has gone through this session
local function Repair(w)
	if checked == w then return end
	checked = w
	if Newer(w) then return end
	w.v = VERSION
	local bad = {}
	if type(w.lists) ~= "table" then
		if w.lists ~= nil then bad[1] = { at = time(), rec = w.lists } end
		w.lists = {}
	end
	local top = 0
	for id, l in pairs(w.lists) do
		local whole = Num(id) and id >= 1 and id == floor(id)
		if whole then top = max(top, id) end
		if not (type(l) == "table" and Newer(l)) and not (whole and RepairList(id, l)) then
			bad[#bad + 1] = { id = id, at = time(), rec = l }
			w.lists[id] = nil
		end
	end
	if #bad > 0 then
		if type(w.bad) ~= "table" then w.bad = {} end
		for _, b in ipairs(bad) do w.bad[#w.bad + 1] = b end
	end
	-- (Never an id that was used: a list that names it as its parent would get another one.)
	w.next = max(floor(Num(w.next) or 1), top + 1, 1)
	Prune(w)
end

-- DaylightRecipesDB.workLists, nil when there is none yet (made with `make`).
local function Ledger(make)
	local Store = ns.Store
	local db = Store and Store.DB and Store.DB()
	if type(db) ~= "table" then return nil end
	local w = db.workLists
	if type(w) ~= "table" then
		if not make then return nil end
		-- (Something else under that name: kept beside it, as Slot puts a new table there.)
		if w ~= nil and db.workListsBad == nil then db.workListsBad = w end
		w = Store.Slot("workLists", true)
		if type(w) ~= "table" then return nil end
	end
	Repair(w)
	return w
end

local function Touch()
	local Store = ns.Store
	Store.version = (Store.version or 0) + 1
	if ns.Changed then ns.Changed() end
end

-- A list this version can't write, as a copy with every field a page reads in its known shape.
local function View(id, l)
	local out = { id = id, v = l.v, newer = true, items = {}, made = Num(l.made) or 0, seen = Num(l.seen), closed = Num(l.closed) }
	for _, key in ipairs({ "kind", "from", "to", "fromName", "toName", "rules", "faction", "why" }) do
		if type(l[key]) == "string" then out[key] = l[key] end
	end
	out.fromName, out.toName = out.fromName or "", out.toName or ""
	if type(l.route) == "table" then
		out.route = {}
		for k, v in pairs(l.route) do out.route[k] = v end
	end
	for _, i in ipairs(type(l.items) == "table" and l.items or {}) do
		if type(i) == "table" and Num(i.item) then
			local want = Amount(i.want)
			out.items[#out.items + 1] = { item = i.item, want = want, asked = want, done = Amount(i.done),
				sent = Amount(i.sent), got = Amount(i.got), spell = Num(i.spell) }
		end
	end
	return out
end

-- Every list `test` takes, oldest first.
local function Collect(test)
	local w = Ledger()
	local out = {}
	if not w or type(w.lists) ~= "table" then return out end
	for id, l in pairs(w.lists) do
		if Num(id) and type(l) == "table" and test(l) then
			out[#out + 1] = (Newer(w) or Newer(l)) and View(id, l) or l
		end
	end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

-- The open lists this version may write whose `side` ("from" or "to") is this character, oldest first.
local function Open(side)
	local w, me = Ledger(), Me()
	if not w or Newer(w) or not me then return {} end
	return Collect(function(l) return l[side] == me and not l.closed and not Newer(l) end)
end

-- One of those by its id, or nil.
local function Mine(id, side)
	local w, me = Ledger(), Me()
	if not w or Newer(w) or not me or id == nil then return nil end
	local l = w.lists[id]
	if type(l) ~= "table" or Newer(l) or l.closed or l[side] ~= me then return nil end
	return l
end

local function Row(l, item)
	for _, i in ipairs(l and l.items or {}) do
		if i.item == item then return i end
	end
	return nil
end

local function Close(l, why)
	l.closed, l.why = time(), why
	local w = Ledger()
	if w then Prune(w) end
end

-- Closed as done once everything still asked for has arrived. (With nothing asked any more, all of it
-- bought instead, it stays open: the sender can still wait for it again, or cancel.)
local function CloseWhenIn(l)
	local asked = false
	for _, i in ipairs(l.items) do
		if i.want > 0 then
			asked = true
			if i.got < i.want then return end
		end
	end
	if asked then Close(l, "done") end
end

-- Whether the receiver can't be sent to any more: its record is gone, or the two characters are known
-- to be on different sides or rules now. Not known counts as still there.
local function Gone(l)
	local Store = ns.Store
	local db = Store and Store.DB and Store.DB()
	local chars = type(db) == "table" and type(db.chars) == "table" and db.chars or {}
	local to, from = chars[l.to], chars[l.from]
	if type(to) ~= "table" then return true end
	if type(from) ~= "table" then return false end
	if to.faction and from.faction and to.faction ~= from.faction then return true end
	local a, b
	if Store.RulesOf then a, b = Store.RulesOf(to), Store.RulesOf(from) end
	return a ~= nil and b ~= nil and a ~= b
end

-- ---------------------------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------------------------

-- The lists sent to this character, and by it. Closed ones too, while they are kept (Status says which).
function WorkLists.For()
	local me = Me()
	return Collect(function(l) return me ~= nil and l.to == me end)
end
function WorkLists.From()
	local me = Me()
	return Collect(function(l) return me ~= nil and l.from == me end)
end

function WorkLists.Get(id)
	if id == nil then return nil end
	local w = Ledger()
	local l = w and type(w.lists) == "table" and w.lists[id]
	if type(l) ~= "table" then return nil end
	return (Newer(w) or Newer(l)) and View(id, l) or l
end

-- "done": nothing left to gather or craft. Until all of it has arrived the list isn't closed (closed == nil).
function WorkLists.Status(id)
	local l = WorkLists.Get(id)
	if not l then return nil end
	if l.newer then return "newer" end
	if l.closed then return WHY[l.why] and l.why or "cancelled" end
	if Gone(l) then return "gone" end
	local asked, left = false, false
	for _, i in ipairs(l.items) do
		if i.want > 0 then
			asked = true
			if max(Have(i), i.got) < i.want then left = true end
		end
	end
	if asked and not left then return "done" end
	return l.seen and "open" or "new"
end

-- How many of an item are still to come from this character's open lists. Of a list whose receiver is
-- gone, only what was marked as sent: the rest nobody will gather.
function WorkLists.Promised(item)
	local n = 0
	for _, l in ipairs(Open("from")) do
		local gone
		for _, i in ipairs(l.items) do
			if i.item == item then
				if gone == nil then gone = Gone(l) end
				n = n + max((gone and min(i.sent, i.want) or i.want) - i.got, 0)
			end
		end
	end
	return n
end

-- How many of an item this character has in its bags and own bank that no list has counted: what
-- CountHeld can count. (Not the account's bank: the sender counts that as its own already.)
function WorkLists.Held(item)
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if not c then return 0 end
	local n = Amount(type(c.bags) == "table" and c.bags[item]) + Amount(type(c.bank) == "table" and c.bank[item])
	for _, l in ipairs(Open("to")) do
		for _, i in ipairs(l.items) do
			-- (Sent or arrived, a letter nobody marked too: not in its bags any more.)
			if i.item == item then n = n - max(i.done - max(i.sent, i.got), 0) end
		end
	end
	return max(n, 0)
end

-- ---------------------------------------------------------------------------------------------
-- The sender
-- ---------------------------------------------------------------------------------------------

-- Whether a list may serve `parent`: nil, or why not. At most three characters in a row, none twice.
local function ParentRefused(w, parent, me, to)
	local p = w.lists[parent]
	if type(p) ~= "table" then return "gone" end
	if Newer(p) then return "newer" end
	if p.closed or p.to ~= me then return "gone" end
	if p.from == to or p.parent ~= nil then return "loop" end
	return nil
end

local function SameRoute(a, b)
	if a == nil or b == nil then return a == b end
	return a.line == b.line and a.key == b.key
end

-- items: { { item, want, spell or nil }, ... }, want = how many are needed now, on top of what already
-- arrived. An item an open list to that character has already is set to it there, not added; the
-- others join the open list of the same route, or make a new one.
function WorkLists.Send(to, kind, items, route, parent)
	local me = Me()
	if not me or type(to) ~= "string" then return nil, "gone", {} end
	if to == me then return nil, "self", {} end
	local w = Ledger()
	if w and Newer(w) then return nil, "newer", {} end
	local alts = ns.Store and ns.Store.Alts and ns.Store.Alts()
	local alt = type(alts) == "table" and alts[to]
	if type(alt) ~= "table" then return nil, "gone", {} end
	kind = kind or "gather"

	local ask, at = {}, {}
	for _, i in ipairs(type(items) == "table" and items or {}) do
		local item, want = type(i) == "table" and Num(i.item), type(i) == "table" and Amount(i.want) or 0
		if item and want > 0 then
			if at[item] then
				at[item].want = Amount(at[item].want + want)
				at[item].spell = at[item].spell or Num(i.spell)
			else
				at[item] = { item = item, want = want, spell = Num(i.spell) }
				ask[#ask + 1] = at[item]
			end
		end
	end
	if #ask == 0 or not KINDS[kind] then return nil, "empty", {} end
	if parent ~= nil then
		local why = "gone"
		if w then why = ParentRefused(w, parent, me, to) end
		if why then return nil, why, {} end
	end

	-- (To craft without a recipe named: Check would take any recipe for the item, so it isn't asked.)
	local nameless = {}
	if kind == "craft" then
		local named = {}
		for _, i in ipairs(ask) do
			if i.spell then
				named[#named + 1] = i
			else
				nameless[#nameless + 1] = { item = i.item, want = i.want, why = "unknown" }
			end
		end
		if #named == 0 then return nil, "empty", nameless end
		ask = named
	end

	-- What that character can't do stays here. With no answer nothing is sent: not known is never yes.
	local copies = {}
	for n, i in ipairs(ask) do copies[n] = { item = i.item, want = i.want, spell = i.spell } end
	local fine, ok, refused = false, nil, nil
	if ns.AltSources and ns.AltSources.Check then fine, ok, refused = pcall(ns.AltSources.Check, to, copies, kind) end
	if not fine or (not ok and (type(refused) ~= "table" or #refused == 0)) then
		if ns.AltSources and not fine and geterrorhandler then geterrorhandler()(ok) end
		refused = {}
		for n, i in ipairs(ask) do refused[n] = { item = i.item, want = i.want, why = "unknown" } end
	end
	if type(refused) ~= "table" then refused = {} end
	local no = {}
	for _, r in ipairs(refused) do
		if type(r) == "table" and r.item then no[r.item] = true end
	end
	local send = {}
	for _, i in ipairs(ask) do if not no[i.item] then send[#send + 1] = i end end
	for _, r in ipairs(nameless) do refused[#refused + 1] = r end
	if #send == 0 then return nil, "empty", refused end

	w = Ledger(true)
	if not w then return nil, "gone", refused end
	local open = {}
	for _, l in ipairs(Open("from")) do
		if l.to == to and l.kind == kind and l.parent == parent then open[#open + 1] = l end
	end
	local first, new = nil, {}
	for _, s in ipairs(send) do
		local row, on
		for _, l in ipairs(open) do
			row = Row(l, s.item)
			if row then on = l break end
		end
		if row then
			row.want = max(Amount(row.got + s.want), Have(row))
			row.asked = row.want
			row.spell = s.spell or row.spell
			first = first or on
		else
			new[#new + 1] = { item = s.item, want = s.want, asked = s.want, done = 0, sent = 0, got = 0, spell = s.spell }
		end
	end

	local way
	if type(route) == "table" then
		way = {}
		for k, v in pairs(route) do
			if type(v) ~= "table" and type(v) ~= "function" and type(v) ~= "userdata" then way[k] = v end
		end
	end
	local list
	for _, l in ipairs(open) do
		if SameRoute(l.route, way) then list = l break end
	end
	if list then list.route = way end
	if #new > 0 then
		if not list then
			local mine = ns.Store.Char and ns.Store.Char()
			local id = w.next
			w.next = id + 1
			list = { id = id, v = VERSION, kind = kind, from = me, to = to,
				fromName = mine and mine.name or "", toName = alt.name or "",
				rules = ns.Store.RulesKey and ns.Store.RulesKey() or nil, faction = ns.Faction and ns.Faction() or nil,
				made = time(), route = way, parent = parent, items = {} }
			w.lists[id] = list
		end
		for _, i in ipairs(new) do list.items[#list.items + 1] = i end
		first = list
	end
	Touch()
	return first.id, refused
end

function WorkLists.Cancel(id)
	local l = Mine(id, "from")
	if not l then return false end
	Close(l, "cancelled")
	Touch()
	return true
end

-- Takes a declined list away before its time. Its id isn't used again (`next` stays).
function WorkLists.Dismiss(id)
	local me = Me()
	if not me or WorkLists.Status(id) ~= "declined" then return false end
	local w = Ledger()
	if w.lists[id].from ~= me then return false end
	w.lists[id] = nil
	Touch()
	return true
end

-- The whole amount asked of an item, never under what was gathered, sent or arrived. The amount kept.
function WorkLists.SetWant(id, item, n)
	local l = Mine(id, "from")
	local i = Row(l, item)
	if not i or not Num(n) then return nil end
	local want = max(Amount(n), Have(i), i.got)
	if Amount(n) > 0 then i.asked = want end
	if want ~= i.want then
		i.want = want
		CloseWhenIn(l)
		Touch()
	end
	return want
end

-- Arrived in a way nothing saw: the player's press. All that is missing when `n` isn't given. What is here
-- was gathered and handed over, so done and sent are at least got: the alt goes on from there.
function WorkLists.MarkReceived(id, item, n)
	local l = Mine(id, "from")
	local i = Row(l, item)
	if not i then return false end
	local k = min(n == nil and i.want or Amount(n), i.want - i.got)
	if k <= 0 then return false end
	i.got = i.got + k
	i.done, i.sent = max(i.done, i.got), max(i.sent, i.got)
	CloseWhenIn(l)
	Touch()
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The receiver
-- ---------------------------------------------------------------------------------------------

function WorkLists.Seen(id)
	local l = Mine(id, "to")
	if not l or l.seen then return false end
	l.seen = time()
	Touch()
	return true
end

function WorkLists.Decline(id)
	local l = Mine(id, "to")
	if not l then return false end
	Close(l, "declined")
	Touch()
	return true
end

-- How many of an item are still to gather or make for a list. nil: not an open list to this character that
-- this version may write, or the item isn't on it.
function WorkLists.Left(id, item)
	local i = Row(Mine(id, "to"), item)
	return i and max(i.want - max(Have(i), i.got), 0) or nil
end

-- Counts what this character held already (Held). A second press finds nothing more to count.
function WorkLists.CountHeld(id, item)
	local l = Mine(id, "to")
	local i = Row(l, item)
	if not i then return false end
	local k = min(WorkLists.Held(item), i.want - Have(i))
	if k <= 0 then return false end
	i.done = Have(i) + k
	Touch()
	return true
end

-- Mark as Sent: `n` more of an item are in the mail (all that was gathered and not sent when `n` isn't
-- given). Below 0 takes that many back (Undo), never what has arrived.
function WorkLists.MarkSent(id, item, n)
	local l = Mine(id, "to")
	local i = Row(l, item)
	if not i or (n ~= nil and not Num(n)) then return false end
	local k
	if n == nil then
		k = i.done - i.sent
	elseif n < 0 then
		k = -min(Amount(-n), i.sent - min(i.sent, i.got))
	else
		k = min(Amount(n), max(i.want, i.done) - i.sent)
	end
	if k == 0 or (k < 0 and (n == nil or n >= 0)) then return false end
	i.sent = i.sent + k
	Touch()
	return true
end

-- ---------------------------------------------------------------------------------------------
-- What Origins saw
-- ---------------------------------------------------------------------------------------------

-- What this character got itself counts for its lists of one kind only.
local OWN = { g = "gather", c = "craft" }

-- `n` more of an item: gathered ("g") or crafted ("c") by this character, or taken from a letter of the
-- character `from` (its GUID; "u"), for the lists of either kind sent to that one only: without `from`
-- none. (A trade or a bank never counts.) Each unit counts for one list, the oldest first; a letter's
-- first for what was marked as sent, as the same item can be on a list of each kind. How many were used.
function WorkLists.Gained(item, how, n, from)
	n = Amount(n)
	local kind = OWN[how]
	if n <= 0 or not (kind or (how == "u" and from ~= nil)) then return 0 end
	local left = n
	if kind then
		for _, l in ipairs(Open("to")) do
			for _, i in ipairs(l.kind == kind and l.items or {}) do
				local k = i.item == item and min(left, i.want - Have(i)) or 0
				if k > 0 then
					i.done = Have(i) + k
					left = left - k
				end
			end
		end
	else
		local lists, took = Open("from"), {}
		for pass = 1, 2 do
			for _, l in ipairs(lists) do
				for _, i in ipairs(l.to == from and l.items or {}) do
					local k = i.item == item and min(left, (pass == 1 and i.sent or Have(i)) - i.got) or 0
					if k > 0 then
						i.got = i.got + k
						left = left - k
						took[l] = true
					end
				end
			end
		end
		for _, l in ipairs(lists) do if took[l] then CloseWhenIn(l) end end
	end
	if left < n then Touch() end
	return n - left
end
