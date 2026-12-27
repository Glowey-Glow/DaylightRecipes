-- Glowey's Recipes: the Gathering and Pre-Craft Lists between this account's characters, drawn on the page's own doc (Doc.lua).
-- The lists and their counts are WorkLists': a press here calls it and it redraws (ns.Changed).
--   WorkListPage.Gathering(d)            the Gathering Lists for this character, at the top of the Gathering page
--   WorkListPage.Professions(d, guid)    the Professions page: lists sent and received, a received Pre-Craft List in full (it is
--                                        on no other page); guid: only those with that alt
--   WorkListPage.Pane(d)                 the Docked Pane's Route tab, above the route: every list in full, no row to another page
--   WorkListPage.Login()                 one chat line a list at login, each way, and where to see them without the Recipes Window
--   WorkListPage.CanUndo()               true while Gathering has an Undo to offer, false without one
-- Each drawing function answers true when it drew something. With no list nothing is drawn, not even a gap.
local _, ns = ...
if not ns.ok then return end

local L = ns.L

local WorkListPage = {}
ns.WorkListPage = WorkListPage

local INDENT = 22               -- under a row's words, past its icon
local LOGIN_WAIT = 4            -- seconds after login, past the game's own greeting

-- The last Mark as Sent of each list, by its id, for this session: { { item, n }, ... }.
local undo = {}
-- The lists whose Mark as Sent is open, by id, for this session: { [item] = the amount the player set }.
local marking = {}
-- The items whose Mark as Received is open, by Key, for this session: the amount the player set, false until then.
local receiving = {}
local ONE_BY_ONE = 20           -- up to this many, - and + change it by 1

-- What a button is for: a list, or an item of it. Its frame is that one's alone (AltLines.Own).
local function Key(what, list, item) return "list:" .. list.id .. ":" .. (item and item .. ":" or "") .. what end
local function Own(d, what, list, item) return ns.AltLines.Own(d, Key(what, list, item)) end

local function LineName(line) return ns.Tips and ns.Tips.LineName(line) or tostring(line) end

local function Num(v) return tonumber(v) or 0 end

-- The words for a list's kind.
local function Said(list, gather, craft)
	if list.kind == "craft" then return craft end
	return gather
end

-- A Pre-Craft List changed what is left to make: its crafts in this character's queue follow.
local function TrimQueue(list)
	if list.kind == "craft" and ns.Queue and ns.Queue.Trim then ns.Queue.Trim() end
end

-- What the alt has had of an item: counted, or marked as sent without being counted (WorkLists' own rule).
local function Have(it) return math.max(Num(it.done), Num(it.sent)) end
-- Gathered, and neither marked as sent nor arrived.
local function Unsent(it) return math.max(0, Num(it.done) - math.max(Num(it.sent), Num(it.got))) end
-- What the sender buys instead (WorkLists' asked: the amount before Buy Instead).
local function Bought(it) return math.max(0, Num(it.asked) - Num(it.want)) end

-- The other character's name now, else the one kept with the list.
local function NameOf(guid, kept)
	local c = ns.Store and ns.Store.Alts and ns.Store.Alts()[guid]
	return type(c) == "table" and c.name or kept or "?"
end

local function Lists(which)
	local W = ns.WorkLists
	local lists = W and W[which] and W[which]() or nil
	return type(lists) == "table" and lists or {}
end

-- A list's gathered and wanted units; how many aren't sent yet, and how many haven't arrived.
local function Sums(list)
	local done, want, unsent, away = 0, 0, 0, 0
	for _, it in ipairs(list.items or {}) do
		local w = Num(it.want)
		done, want = done + math.min(Have(it), w), want + w
		unsent = unsent + Unsent(it)
		away = away + math.max(0, w - Num(it.got))
	end
	return done, want, unsent, away
end

-- ---------------------------------------------------------------------------------------------
-- The alt's side
-- ---------------------------------------------------------------------------------------------

-- Whether this character can gather an item now: true; false, the profession, the skill it needs (nil: the profession is gone);
-- nil: not known. (The answer is AltSources', so a skill it doesn't know is never shown as one.)
local function Able(item, skills)
	local A, guid = ns.AltSources, UnitGUID("player")
	if not (skills and guid and A and A.Able) then return nil end
	local can, need, line, why = A.Able(guid, item)
	if can then return true end
	if not line or why == "unread" then return nil end
	if not skills[line] then return false, line end
	if can == false and need then return false, line, need end
	return nil
end

-- This character's gathering skills; nil while the game hasn't listed its professions (then nothing is said to be missing).
local function Skills()
	local G, Ch = ns.Gathering, ns.Character
	local skills = G and G.Skills and G.Skills() or nil
	if skills and not next(skills) and not (Ch and Ch.Lines and next(Ch.Lines())) then return nil end
	return skills
end

local function MyZone(item, skills)
	local G = ns.Gathering
	if not (G and G.ZoneFor) then return nil end
	local level = UnitLevel("player")
	return G.ZoneFor(item, { level = type(level) == "number" and level > 0 and level or nil, faction = ns.Faction(), skills = skills or {}, sure = true })
end

-- What Count would count: WorkLists.CountHeld's own amount.
local function Uncounted(it)
	local W = ns.WorkLists
	return math.min(W.Held and Num(W.Held(it.item)) or 0, Num(it.want) - Have(it))
end

-- Whether the bank or the mailbox is open: Origins' settle waits for it, so what was just gathered or made isn't on the list yet.
local function Busy() return ns.Store and ns.Store.Busy and ns.Store.Busy() or false end

-- What just came in is on its list first, or the press would count it and the settle again. False: not possible now.
local function Settled()
	if Busy() then return false end
	local O = ns.Origins
	if not (O and O.Settle) then return true end
	local ok, err = pcall(O.Settle)
	if not ok and geterrorhandler then geterrorhandler()(err) end
	return ok
end

local counting = false          -- a page with items to count or mark was drawn since the bank or the mailbox last opened or closed

-- The amount Mark as Sent has for an item, the most it can have now, and all that is still unsent. Filled in with what is on
-- hand: gathered for the list and unsent, and Held, which leaves those out. The player's own amount, once changed.
-- counted: only what is on the list already (with the bank or the mailbox open, the rest is counted once it closes).
local function ToSend(list, it, counted)
	local W, there = ns.WorkLists, Unsent(it)
	local all = math.max(0, math.max(Num(it.want), Num(it.done)) - math.max(Num(it.sent), Num(it.got)))
	local most = counted and there or all
	local own = marking[list.id] and marking[list.id][it.item]
	return math.min(most, own or there + (not counted and W.Held and Num(W.Held(it.item)) or 0)), most, all
end

-- The amounts shown ({ [item] = n }), never more: the bank or the mailbox may have closed since. (Some that arrived without
-- being marked is marked with it, or In Mail would be short by it; Undo leaves that part.)
local function MarkSent(list, shown)
	local W, last = ns.WorkLists, {}
	local counted = not Settled()
	for _, it in ipairs(list.items) do
		local n = math.min(ToSend(list, it, counted), Num(shown[it.item]))
		if n > 0 and W.MarkSent(list.id, it.item, n + math.max(0, Num(it.got) - Num(it.sent))) then last[#last + 1] = { item = it.item, n = n } end
	end
	if last[1] then undo[list.id] = last end
	marking[list.id] = nil
	TrimQueue(list)
	ns.Changed()
end

-- Why Mark as Sent is off with the bank or the mailbox open: nothing on the list is counted yet.
local function SentLater(tip)
	tip:SetText(L["Mark as Sent"])
	tip:AddLine(L["Items not counted yet can be marked once the bank or mailbox closes."], 1, 1, 1, true)
end

-- Mark as Sent, opened: an amount for each item with something unsent.
local function SentForm(d, list)
	local own, any, can, shown, counted = marking[list.id], false, false, {}, Busy()
	for _, it in ipairs(list.items) do
		local n, most, all = ToSend(list, it, counted)
		if all > 0 then
			any, can = any or n > 0, can or most > 0
			shown[it.item] = n
			local name, icon = ns.Doc.ItemName(it.item, d)
			-- (A small amount one by one.)
			ns.AltLines.AmountRow(d, Key("sent", list, it.item), { icon = icon, left = name, right = tostring(n), rightInk = n > 0 and "VALUE" or "OFF", tip = ns.Doc.ItemTip(it.item) },
				n, 0, most, function(v) own[it.item] = v end, false, most <= ONE_BY_ONE and 1 or nil)
		end
	end
	d:Gap(4)
	d:Buttons({ { text = L["Mark as Sent"], off = not any, pool = Own(d, "sent", list), onClick = function() MarkSent(list, shown) end,
			tip = counted and not can and SentLater or nil },
		{ text = L["Cancel"], pool = Own(d, "sent-cancel", list), onClick = function()
			marking[list.id] = nil
			ns.Changed()
		end } })
end

-- The last press can be taken back until some of it has arrived.
local function CanUndo(list)
	local last = undo[list.id]
	if not last then return false end
	for _, e in ipairs(last) do
		for _, it in ipairs(list.items) do
			if it.item == e.item and Num(it.sent) - e.n < Num(it.got) then
				undo[list.id] = nil
				return false
			end
		end
	end
	return true
end

local function Undo(list)
	for _, e in ipairs(undo[list.id] or {}) do ns.WorkLists.MarkSent(list.id, e.item, -e.n) end
	undo[list.id] = nil
	ns.Changed()
end

-- Count 14 On Hand, or nil with nothing to count, or with the bank or the mailbox open.
local function CountButton(d, list, it)
	counting = true
	if Busy() then return nil end
	local n = Uncounted(it)
	if n <= 0 then return nil end
	return { text = L["Count %d On Hand"]:format(n), pool = Own(d, "count", list, it.item), onClick = function()
		if Settled() then
			ns.WorkLists.CountHeld(list.id, it.item)
			TrimQueue(list)
		end
		ns.Changed()
	end }
end

local function MyItem(d, list, it, able, line, need, skills, fixed)
	local done, want, bought = Have(it), Num(it.want), Bought(it) > 0
	local mail = math.max(0, Num(it.sent) - Num(it.got))
	local full, cannot = done >= want, able == false
	-- (Of the whole amount, as it was asked.)
	if bought then want = Num(it.asked) end
	local name, icon = ns.Doc.ItemName(it.item, d)
	local parts, ink = {}, "OFF"
	if full and bought then
		parts[1] = L["%s Buys the Rest"]:format(NameOf(list.from, list.fromName))
	elseif full then
		parts[1], parts[2] = L["Done"], L["Gathered %d"]:format(done)
	elseif cannot then
		if need then parts[1] = L["Needs %s %d"]:format(LineName(line), need) end
		parts[#parts + 1], ink = L["Gathered %d"]:format(done), "WARN"
	else
		parts[1], ink = ns.AltLines.ZoneText(MyZone(it.item, skills), ns.AltLines.Narrow(d))
	end
	if mail > 0 then parts[#parts + 1] = L["In Mail %d"]:format(mail) end
	local right, rightInk = ("%d / %d"):format(done, want), full and not bought and "GOOD" or "VALUE"
	if cannot and not full then right, rightInk = L["Can't Do"], "WARN" end
	d:Row({ icon = icon, left = name, leftInk = cannot and not full and "OFF" or "VALUE", right = right, rightInk = rightInk,
		sub = table.concat(parts, " · "), subInk = ink, tip = ns.Doc.ItemTip(it.item) })
	d:Bar(want > 0 and math.min(1, done / want) or 1, ns.Doc.Color(full and not bought and "GOOD" or "WARN"))
	if fixed or full or cannot then return end
	local count = CountButton(d, list, it)
	if count then d:Buttons({ count }, INDENT) end
end

-- A list's own row and bar: whose it is, what for, how far.
local function ListHead(d, list, from, done, want)
	local parts, route = {}, list.route
	if type(route) == "table" and route.line and route.skill and route.target then
		parts[1] = L["For %s %d-%d"]:format(LineName(route.line), route.skill, route.target)
	end
	if list.made then parts[#parts + 1] = L["Sent %s"]:format(ns.Doc.AgoLabel(list.made)) end
	d:Row({ left = Said(list, L["Gathering List From %s"], L["Pre-Craft List From %s"]):format(from), right = ("%d / %d"):format(done, want),
		rightInk = done >= want and "GOOD" or "VALUE", sub = parts[1] and table.concat(parts, " · ") or nil })
	d:Bar(want > 0 and done / want or 1)
end

-- A list's own buttons: Mark as Sent (or its amounts, opened), Decline, Undo.
local function ListButtons(d, list, status)
	-- (left: can be marked now; unsent: may be once the bank or the mailbox closes, so amounts already open stay open.)
	local left, unsent, counted = false, false, Busy()
	for _, it in ipairs(list.items) do
		local _, most, all = ToSend(list, it, counted)
		left, unsent = left or most > 0, unsent or all > 0
	end
	if not unsent then marking[list.id] = nil end
	if status == "newer" then return end
	counting = counting or unsent
	if marking[list.id] then
		SentForm(d, list)
		return
	end
	-- (Opens the amounts: the press that marks them is on another frame.)
	local buttons = { { text = L["Mark as Sent"], off = not left, pool = Own(d, "sent-open", list), onClick = function()
		marking[list.id] = {}
		ns.Changed()
	end, tip = counted and unsent and not left and SentLater or nil } }
	if status == "new" or status == "open" then
		buttons[#buttons + 1] = { text = L["Decline"], pool = Own(d, "decline", list), onClick = function()
			ns.WorkLists.Decline(list.id)
			TrimQueue(list)
			ns.Changed()
		end }
	end
	d:Buttons(buttons)
	-- (On a line of its own: Decline never takes its place, so a second press there never declines the list.)
	if CanUndo(list) then d:Buttons({ { text = L["Undo"], pool = Own(d, "undo", list), onClick = function() Undo(list) end } }) end
end

local function MyList(d, list, status, skills)
	-- (From a newer version of the addon: shown, never changed.)
	local fixed = status == "newer"
	local from = NameOf(list.from, list.fromName)
	local done, want, unsent = Sums(list)
	ListHead(d, list, from, done, want)

	-- What this character can do of it now: its skills may have changed since it was sent.
	local able, gone = {}, {}
	for i, it in ipairs(list.items) do
		local yes, line, need = Able(it.item, skills)
		able[i] = { yes, line, need }
		if yes == false and not need and not gone[line] then
			gone[line] = true
			d:Line(L["%s no longer has %s. The counts are kept."]:format(ns.AltLines.Me(), LineName(line)), "small", "WARN")
		end
	end
	if want > 0 and done >= want and unsent > 0 then d:Line(L["All gathered. Mail it to %s."]:format(from), "small", "GOOD") end
	ListButtons(d, list, status)
	-- What is left first.
	for _, finished in ipairs({ false, true }) do
		for i, it in ipairs(list.items) do
			if (Have(it) >= Num(it.want)) == finished then MyItem(d, list, it, able[i][1], able[i][2], able[i][3], skills, fixed) end
		end
	end
end

-- Whether this character can make an item of a Pre-Craft List now: true; false, the profession (it is gone), or false, nil (it
-- doesn't know the recipe); nil, the profession: its recipes were never read (nil, nil: the recipe isn't in the data).
local function CanMake(it)
	local data = it.spell and ns.Recipes and ns.Recipes[it.spell]
	local line = data and data[1]
	if not line then return nil end
	if ns.Queue and ns.Queue.LineGone and ns.Queue.LineGone(line) then return false, line end
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	local known = c and type(c.known) == "table" and c.known[line]
	if type(known) ~= "table" then return nil, line end
	if known[it.spell] then return true end
	return false
end

-- The units of an item still to make.
local function LeftOf(list, it)
	local W = ns.WorkLists
	return W.Left and tonumber((W.Left(list.id, it.item))) or math.max(0, Num(it.want) - Have(it))
end

-- Whether this character's queue has `crafts` of the item's recipe for the list (nil: any number).
local function InQueue(list, it, crafts)
	for _, e in ipairs(ns.Queue.List and ns.Queue.List() or {}) do
		if e.list == list.id and e.listItem == it.item and e.spell == it.spell then return crafts == nil or e.count == crafts end
	end
	return false
end

-- What the crafts still to do take, as have/need. used: what the items drawn before it take of each material.
local function MakeMaterials(d, it, crafts, used)
	local mats = ns.Calc and ns.Calc.Materials and ns.Calc.Materials(it.spell) or {}
	if not mats[1] then return end
	d:Line(L["Total Materials"], "small", "LABEL", INDENT)
	for _, m in ipairs(mats) do
		local item, need = m[1], m[2] * crafts
		local held = ns.Store and ns.Store.Count and ns.Store.Count(item) or nil
		local have = math.max(0, math.min(need, Num(held and held.mine) - Num(used[item])))
		used[item] = Num(used[item]) + need
		local name, icon = ns.Doc.ItemName(item, d)
		d:Row({ icon = icon, left = name, right = ("%d/%d"):format(have, need), rightInk = have >= need and "GOOD" or "VALUE",
			sub = L["%d per Craft"]:format(m[2]), subInk = "OFF", indent = INDENT, tip = ns.Doc.ItemTip(item) })
	end
end

local function MyCraft(d, list, it, fixed, used)
	local AL, spell = ns.AltLines, it.spell
	local able, line = CanMake(it)
	local done, want, bought = Have(it), Num(it.want), Bought(it) > 0
	local mail = math.max(0, Num(it.sent) - Num(it.got))
	local full, cannot = done >= want, able == false
	local crafts = not full and spell and AL.Crafts(spell, LeftOf(list, it)) or 0
	-- (Of the whole amount, as it was asked.)
	if bought then want = Num(it.asked) end
	local name, icon = ns.Doc.ItemName(it.item, d)
	local parts, ink = {}, "OFF"
	if full and bought then
		parts[1] = L["%s Buys the Rest"]:format(NameOf(list.from, list.fromName))
	elseif full then
		parts[1], parts[2] = L["Done"], L["Made %d"]:format(done)
	elseif cannot then
		if not line then parts[1] = L["Doesn't know the recipe"] end
		parts[#parts + 1], ink = L["Made %d"]:format(done), "WARN"
	elseif spell then
		parts[1], ink = AL.CraftWords(spell, LeftOf(list, it)), "TEXT"
	else
		parts[1] = L["Can't tell"]
	end
	if mail > 0 then parts[#parts + 1] = L["In Mail %d"]:format(mail) end
	local right, rightInk = ("%d / %d"):format(done, want), full and not bought and "GOOD" or "VALUE"
	if cannot and not full then right, rightInk = L["Can't Do"], "WARN" end
	d:Row({ icon = icon, left = name, leftInk = cannot and not full and "OFF" or "VALUE", right = right, rightInk = rightInk,
		sub = table.concat(parts, " · "), subInk = ink, tip = ns.Doc.ItemTip(it.item) })
	d:Bar(want > 0 and math.min(1, done / want) or 1, ns.Doc.Color(full and not bought and "GOOD" or "WARN"))
	if full or cannot then return end
	if able == nil and line then d:Line(L["Open %s on %s once to check."]:format(LineName(line), AL.Me()), "small", "WARN", INDENT) end
	local C = ns.Cooldowns
	if spell and C and C.IsCooldownRecipe and C.IsCooldownRecipe(spell) then
		d:Line(AL.CooldownWords(C.ReadyAt and C.ReadyAt(spell, line) or nil), "small", "WARN", INDENT)
	end
	if crafts > 0 then MakeMaterials(d, it, crafts, used) end
	if fixed then return end
	local buttons = {}
	if crafts > 0 and ns.Queue and ns.Queue.Add then
		-- (One frame for both words: a second press finds it off.)
		-- (With the bank or the mailbox open, what was made there is still in `crafts`: nothing is added until it closes.)
		local busy = Busy()
		local there = InQueue(list, it, not busy and crafts or nil)
		buttons[1] = { text = there and L["In Queue"] or L["Add to Queue"], off = there or busy, pool = Own(d, "queue", list, it.item),
			onClick = not (there or busy) and function()
				-- (Counted at the press: some may have been made, or the bank or the mailbox opened, since the page was drawn.)
				local left = Busy() and 0 or LeftOf(list, it)
				if left > 0 then ns.Queue.Add(spell, AL.Crafts(spell, left), { list = list.id, item = it.item }) end
				ns.Changed()
			end or nil,
			tip = busy and not there and function(tip)
				tip:SetText(L["Add to Queue"])
				tip:AddLine(L["Available once the bank or mailbox closes."], 1, 1, 1, true)
			end or nil }
	end
	buttons[#buttons + 1] = CountButton(d, list, it)
	if buttons[1] then d:Buttons(buttons, INDENT) end
end

-- A Pre-Craft List for this character, in full.
local function MyCraftList(d, list, status, used)
	local fixed = status == "newer"
	local from = NameOf(list.from, list.fromName)
	local done, want, unsent = Sums(list)
	ListHead(d, list, from, done, want)
	local gone = {}
	for _, it in ipairs(list.items) do
		local yes, line = CanMake(it)
		if yes == false and line and not gone[line] then
			gone[line] = true
			d:Line(L["%s no longer has %s. The counts are kept."]:format(ns.AltLines.Me(), LineName(line)), "small", "WARN")
		end
	end
	if want > 0 and done >= want and unsent > 0 then d:Line(L["All made. Mail it to %s."]:format(from), "small", "GOOD") end
	ListButtons(d, list, status)
	-- What is left first.
	for _, finished in ipairs({ false, true }) do
		for _, it in ipairs(list.items) do
			if (Have(it) >= Num(it.want)) == finished then MyCraft(d, list, it, fixed, used) end
		end
	end
end

local OPEN = { new = true, open = true, newer = true, gone = true }

-- The lists for this character that still ask something of it: gathering, sending, or a press that can be taken back.
-- kind: "gather" when left out.
local function Mine(guid, kind)
	local out, W = {}, ns.WorkLists
	for _, list in ipairs(Lists("For")) do
		if list.kind == (kind or "gather") and not list.closed and type(list.items) == "table" and (guid == nil or list.from == guid) then
			local status = W.Status(list.id)
			local _, _, unsent = Sums(list)
			if OPEN[status] or (status == "done" and (unsent > 0 or CanUndo(list))) then out[#out + 1] = { list, status } end
		end
	end
	return out
end

-- Whether one of the Gathering Lists has an Undo.
function WorkListPage.CanUndo()
	if not next(undo) then return false end
	for _, e in ipairs(Mine()) do
		if e[2] ~= "newer" and CanUndo(e[1]) then return true end
	end
	return false
end

function WorkListPage.Gathering(d)
	local mine = Mine()
	if not mine[1] then return false end
	local skills = Skills()
	for i, e in ipairs(mine) do
		if i > 1 then d:Gap(8) end
		MyList(d, e[1], e[2], skills)
	end
	d:Rule()
	d:Gap(4)
	-- (Seen once: from then on it isn't new.)
	for _, e in ipairs(mine) do if e[2] == "new" then ns.WorkLists.Seen(e[1].id) end end
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The sender's side
-- ---------------------------------------------------------------------------------------------

-- The amount Mark as Received has for an item, and the most it can have (all that hasn't arrived). Filled in with what is marked
-- as sent and hasn't arrived, else with what is gathered and hasn't, else 1. The player's own amount, once changed.
local function ToReceive(list, it)
	local got = Num(it.got)
	local most = math.max(0, Num(it.want) - got)
	local n = receiving[Key("received", list, it.item)]
	if not n then n = Num(it.sent) > got and Num(it.sent) - got or Num(it.done) > got and Num(it.done) - got or 1 end
	return math.min(most, n), most
end

-- Mark as Received, opened under its item: the amount, and the press that marks it.
local function ReceivedForm(d, list, it, label, icon)
	local key, item = Key("received", list, it.item), it.item
	local n, most = ToReceive(list, it)
	ns.AltLines.AmountRow(d, key, { icon = icon, left = label, right = tostring(n), tip = ns.Doc.ItemTip(item) },
		n, 1, most, function(v) receiving[key] = v end, false, most <= ONE_BY_ONE and 1 or nil)
	d:Buttons({ { text = L["Mark as Received"], pool = Own(d, "received", list, item), onClick = function()
		receiving[key] = nil
		ns.WorkLists.MarkReceived(list.id, item, n)
		ns.Changed()
	end }, { text = L["Cancel"], pool = Own(d, "received-cancel", list, item), onClick = function()
		receiving[key] = nil
		ns.Changed()
	end } }, INDENT)
end

local function SentItem(d, list, it, name, fixed)
	local id, item = list.id, it.item
	local done, want, got = Have(it), Num(it.want), Num(it.got)
	local mail = math.max(0, Num(it.sent) - got)
	local other = Bought(it)
	local label, icon = ns.Doc.ItemName(item, d)
	local parts = { Said(list, L["Gathered %d"], L["Made %d"]):format(done) }
	if mail > 0 then parts[2] = L["In Mail %d"]:format(mail) end
	if other > 0 then parts[#parts + 1] = L["Buying the Other %d"]:format(other) end
	d:Row({ icon = icon, left = label, right = ("%d / %d"):format(got, want), sub = table.concat(parts, " · "),
		subInk = mail > 0 and "GOOD" or done > 0 and "TEXT" or "OFF", tip = ns.Doc.ItemTip(item) })
	if fixed then return end
	-- (A frame each: a second press on one never does what another says. Buy Instead keeps its place while anything is to come,
	-- and is off when the rest is gathered: SetWant never goes under that.)
	local buttons, open, key = {}, false, Key("received", list, item)
	if want > got then
		buttons[1] = { text = L["Buy Instead"], off = done >= want, pool = Own(d, "buy", list, item), onClick = function()
			ns.WorkLists.SetWant(id, item, 0)
			ns.Changed()
		end }
	end
	if other > 0 then
		buttons[#buttons + 1] = { text = L["Wait for %s"]:format(name), pool = Own(d, "wait", list, item), onClick = function()
			ns.WorkLists.SetWant(id, item, it.asked)
			ns.Changed()
		end }
	end
	if want > got then
		open = receiving[key] ~= nil
		if not open then
			buttons[#buttons + 1] = { text = L["Mark as Received"], pool = Own(d, "received-open", list, item), onClick = function()
				receiving[key] = false
				ns.Changed()
			end, tip = function(tip)
				tip:SetText(L["Mark as Received"])
				tip:AddLine(L["Use this if you got the items another way, or the list didn't count the mail."], 1, 1, 1, true)
			end }
		end
	else
		receiving[key] = nil
	end
	if buttons[1] then d:Buttons(buttons, INDENT) end
	if open then ReceivedForm(d, list, it, label, icon) end
end

local function SentList(d, list, status)
	local name, fixed = NameOf(list.to, list.toName), status == "newer"
	local wait, there = {}, {}
	for _, it in ipairs(list.items) do
		if Num(it.got) < Num(it.want) or Bought(it) > 0 then
			wait[#wait + 1] = it
		elseif Num(it.got) > 0 then
			there[#there + 1] = it
		end
	end
	if not wait[1] then return false end
	local heading = L["Waiting on %s"]:format(name)
	d:Heading(Said(list, heading, L["Pre-Craft List"] .. " · " .. heading))
	for _, it in ipairs(wait) do SentItem(d, list, it, name, fixed) end
	if there[1] then
		d:Heading(L["Arrived"])
		for _, it in ipairs(there) do
			local label, icon = ns.Doc.ItemName(it.item, d)
			d:Row({ icon = icon, left = label, right = ("%d / %d"):format(Num(it.got), Num(it.want)), rightInk = "GOOD", tip = ns.Doc.ItemTip(it.item) })
		end
	end
	if not fixed then
		d:Gap(4)
		d:Buttons({ { text = L["Cancel"], pool = Own(d, "cancel", list), onClick = function()
			ns.WorkLists.Cancel(list.id)
			ns.Changed()
		end } })
	end
	return true
end

-- A list the alt declined, until the player dismisses it. (Closed: Promised leaves its items out, so they are to buy again.)
local function DeclinedList(d, list)
	d:Heading(Said(list, L["Gathering List"], L["Pre-Craft List"]))
	d:Line(L["%s declined this list."]:format(NameOf(list.to, list.toName)), "body", "WARN")
	for _, it in ipairs(list.items) do
		if Num(it.want) > 0 then
			local label, icon = ns.Doc.ItemName(it.item, d)
			d:Row({ icon = icon, left = label, right = ("%d / %d"):format(Num(it.got), Num(it.want)), tip = ns.Doc.ItemTip(it.item) })
		end
	end
	-- (Its own frame for each list: a second press never dismisses the next one. Dismiss redraws by itself.)
	if ns.WorkLists.Dismiss then
		d:Gap(4)
		d:Buttons({ { text = L["Dismiss"], pool = Own(d, "dismiss", list), onClick = function() ns.WorkLists.Dismiss(list.id) end } })
	end
end

-- The Pre-Craft Lists for this character, in full. True when there was one.
local function ReceivedCrafts(d, guid)
	local crafts, used = Mine(guid, "craft"), {}
	for _, e in ipairs(crafts) do
		d:Gap(8)
		MyCraftList(d, e[1], e[2], used)
	end
	for _, e in ipairs(crafts) do if e[2] == "new" then ns.WorkLists.Seen(e[1].id) end end
	return crafts[1] ~= nil
end

-- The lists this character sent, declined ones too. True when one was drawn.
local function SentLists(d, guid)
	local drew = false
	for _, list in ipairs(Lists("From")) do
		if (list.kind == "gather" or list.kind == "craft") and type(list.items) == "table" and (guid == nil or list.to == guid) then
			local status = ns.WorkLists.Status(list.id)
			if status == "declined" then
				DeclinedList(d, list)
				drew = true
			elseif not list.closed and (OPEN[status] or status == "done") and SentList(d, list, status) then
				drew = true
			end
		end
	end
	return drew
end

function WorkListPage.Professions(d, guid)
	local drew = false
	-- (Received: a row each. The list itself is on the Gathering page.)
	for _, e in ipairs(Mine(guid)) do
		local list = e[1]
		if not drew then
			drew = true
			d:Heading(L["Gathering List"])
		end
		local done, want = Sums(list)
		d:Row({ left = L["Gathering List From %s"]:format(NameOf(list.from, list.fromName)), right = ("%d / %d"):format(done, want),
			sub = L["%d Left"]:format(math.max(0, want - done)), pool = ns.AltLines.Own(d, Key("show", list), "row"), onClick = function()
				if ns.Window and ns.Win and ns.Win.GATHERING then ns.Window.ShowGather(ns.Win.GATHERING) end
			end })
	end
	-- (Pre-Craft Lists received: in full, as no other page has them.)
	if ReceivedCrafts(d, guid) then drew = true end
	if SentLists(d, guid) then drew = true end
	return drew
end

-- (Gathering ends in a line of its own; the others get theirs here, so the route under them starts apart.)
function WorkListPage.Pane(d)
	local gather = WorkListPage.Gathering(d)
	local crafts = ReceivedCrafts(d)
	local sent = SentLists(d)
	if crafts or sent then
		d:Rule()
		d:Gap(4)
	end
	return gather or crafts or sent
end

-- ---------------------------------------------------------------------------------------------
-- Login
-- ---------------------------------------------------------------------------------------------

-- Where the lists are, with another window than the Recipes Window in use. (No window to dock a pane to: as the game's.)
local function SayWhere()
	local window = ns.Get("window")
	if window == "pane" and ns.CanDock and not ns.CanDock() then window = "game" end
	if window == "pane" then
		ns.Print(L["The lists are in the %s (%s tab, with a crafting profession open) or the %s."]:format(ns.Gold(L["Docked Pane"]), ns.Gold(L["Route"]), ns.Gold(L["Recipes Window"])))
	elseif window == "game" then
		ns.Print(L["To see the lists, set %s to %s in the options."]:format(ns.Gold(L["Profession Window"]), ns.Gold(L["Recipes Window"])))
	end
end

function WorkListPage.Login()
	local W = ns.WorkLists
	if not (W and W.Status) then return end
	-- (Cancelled or bought instead while this character was away: its crafts leave the queue.)
	if ns.Queue and ns.Queue.Trim then ns.Queue.Trim() end
	local said = false
	local function Say(text)
		said = true
		ns.Print(text)
	end
	local function Status(list) return (list.kind == "gather" or list.kind == "craft") and W.Status(list.id) or nil end
	for _, list in ipairs(Lists("For")) do
		local status = Status(list)
		if status == "new" or status == "open" then
			local done, want = Sums(list)
			if done < want then
				Say(Said(list, L["Gathering List from %s: %d left."], L["Pre-Craft List from %s: %d left."]):format(NameOf(list.from, list.fromName), want - done))
			end
		end
	end
	-- (Finished and not all here yet: said until it has arrived. Declined: until it is dismissed.)
	for _, list in ipairs(Lists("From")) do
		local status = Status(list)
		if status == "declined" then
			Say(Said(list, L["%s declined a Gathering List."], L["%s declined a Pre-Craft List."]):format(NameOf(list.to, list.toName)))
		elseif status == "new" or status == "open" or status == "done" then
			local done, want, _, away = Sums(list)
			if want > 0 and done >= want and away > 0 then Say(Said(list, L["%s finished a Gathering List."], L["%s finished a Pre-Craft List."]):format(NameOf(list.to, list.toName))) end
		end
	end
	if said then SayWhere() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
-- (Store's own redraw for these is for the window's tabs; the lists are on none of them: Window.ShowingPlan. ns.Changed draws
-- the Docked Pane too.)
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "MAIL_SHOW", "MAIL_CLOSED" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(self, event)
	if event ~= "PLAYER_LOGIN" then
		-- (Drawn a moment later, when Store has heard it too.)
		if counting then
			counting = false
			local draw = ns.ChangedSoon or ns.Changed
			draw()
		end
		return
	end
	self:UnregisterEvent("PLAYER_LOGIN")
	C_Timer.After(LOGIN_WAIT, function() WorkListPage.Login() end)
end)
