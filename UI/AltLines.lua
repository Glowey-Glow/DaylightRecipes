-- Glowey's Recipes: what an alt can do for a route, drawn on the page's own doc (Doc.lua; in Card Look the same doc through
-- Cards.Fit). The answers are AltSources', the list is WorkLists': nothing is worked out or saved here.
--   AltLines.Assist(d, plan, line)     a line for each alt and profession, what Plan With Alts leaves to them, and Send
--                                      Gathering List and Send Pre-Craft List with their form
--   AltLines.Item(d, item, indent)     under a material's row: who can get it, with its zone, or why not
--   AltLines.Items(d, items)           the same for many, under one heading (items: ids, or tables with item or itemID)
-- Each answers true when it drew something. With no usable alt nothing is drawn, not even a gap.
local _, ns = ...
if not ns.ok then return end

local L, Plural = ns.L, ns.Plural

local AltLines = {}
ns.AltLines = AltLines

local NARROW = 340              -- a page narrower than this has a zone and its verdict on two lines
local MOST = 3                  -- lines shown before "+2 More"
local TIP_MOST = 10             -- alts named in a tooltip
local OLD = 7 * 86400           -- a reading older than this says from when it is
local STEP = 5                  -- units a press on - or + changes
local BUTTON, BUTTON_GAP = 22, 2

local function LineName(line) return ns.Tips and ns.Tips.LineName(line) or tostring(line) end

-- An item's name without its quality color, waited for on the doc.
local function PlainName(item, d)
	local name = ns.Calc and ns.Calc.ItemInfo and ns.Calc.ItemInfo(item)
	if not name then
		if d and d.Wait then d:Wait(item) end
		name = ns.ItemNameOf and ns.ItemNameOf(item)
	end
	return name or L["Item %d"]:format(item)
end
AltLines.PlainName = PlainName

-- This character's name.
function AltLines.Me()
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	return c and c.name or L["Character"]
end

local function Narrow(d) return (tonumber(d.width) or 0) < NARROW end
AltLines.Narrow = Narrow

-- The pool (D:Buttons' and D:Row's `pool`) for the one thing `key` names: a list, an item of it, an alt. A controller presses the
-- frame it has selected, wherever the page went meanwhile, so a frame answers to one key. Past FRAMES a page, a new key takes the
-- frame not drawn for the longest, never one of this draw or the last: more are made only when two draws need more.
local FRAMES = 100
local owned = setmetatable({}, { __mode = "k" })   -- a doc's pools (Card Look's doc has the same) -> its keys and their frames
-- kind: "row" for a row's (never a button's frame, so counted apart); left out: a button's.
function AltLines.Own(d, key, kind)
	local pools = d.pools
	if type(pools) ~= "table" then return key end
	kind = kind or "button"
	owned[pools] = owned[pools] or {}
	local o = owned[pools][kind]
	if not o then
		o = { n = 0, draw = 0, slots = {}, keys = {}, last = {} }
		owned[pools][kind] = o
	end
	-- (D:Begin makes a new `at` for each draw.)
	if o.at ~= d.at then o.at, o.draw = d.at, o.draw + 1 end
	local slot = o.slots[key]
	if not slot then
		if o.n >= FRAMES then
			for i = 1, o.n do
				if o.last[i] < o.draw - 1 and (not slot or o.last[i] < o.last[slot]) then slot = i end
			end
		end
		if slot then
			o.slots[o.keys[slot]] = nil
		else
			o.n = o.n + 1
			slot = o.n
		end
		o.slots[key], o.keys[slot] = slot, key
	end
	o.last[slot] = o.draw
	return "own-" .. kind .. ":" .. slot
end
local Own = AltLines.Own

local function Gathers(line)
	local lines = ns.Store and ns.Store.GATHER_LINES
	return lines ~= nil and lines[line] == true
end

-- ---------------------------------------------------------------------------------------------
-- Zones
-- ---------------------------------------------------------------------------------------------

-- G.ZoneFor's answer in words: text, ink, and whether the character's level is what isn't known. Fine and short are words,
-- never a color alone; neither is said when it isn't known.
function AltLines.ZoneText(z, narrow)
	if type(z) ~= "table" then return L["Zone Level Unknown"], "OFF", false end
	local G = ns.Gathering
	local name = G and G.ZoneName and G.ZoneName(z.zone)
	local ranged = z.lo ~= nil and z.hi ~= nil
	local place = name and ranged and L["%s (%d-%d)"]:format(name, z.lo, z.hi) or name
	local word, ink = nil, "OFF"
	if z.state == "fine" and z.level then
		word, ink = L["Level %d, Fine"]:format(z.level), "GOOD"
	elseif z.state == "short" and z.level and z.short then
		word, ink = Plural(z.short, "Level %d, %d Level Short", "Level %d, %d Levels Short"):format(z.level, z.short), "WARN"
	elseif z.level or not ranged then
		word = L["Zone Level Unknown"]
	end
	if not (place and word) then return place or word or L["Zone Level Unknown"], ink, z.level == nil end
	return place .. (narrow and "\n" or " · ") .. word, ink, z.level == nil
end

local function ZoneOf(guid, item)
	local A = ns.AltSources
	return A and A.Zone and A.Zone(guid, item) or nil
end

local function LevelUnknown(name) return L["%s's level isn't known yet. Log in on %s once."]:format(name, name) end

-- ---------------------------------------------------------------------------------------------
-- One material
-- ---------------------------------------------------------------------------------------------

-- What one of AltSources.For's entries says: text, ink, a second text for the row's right end or nil.
local function Say(e)
	if e.can == true then
		return L["%s Can Assist"]:format(e.name), "GOOD", L["%s %d"]:format(LineName(e.line), e.skill or 0)
	end
	if e.why == "unread" then
		if e.kind == "gather" then return L["Log in on %s once to check %s."]:format(e.name, LineName(e.line)), "WARN" end
		return L["Open %s on %s once to check."]:format(LineName(e.line), e.name), "WARN"
	end
	if e.can == false then
		if e.why == "rank" and e.need then
			return L["Needs %s %d"]:format(LineName(e.line), e.need), "WARN", L["%s Has %d"]:format(e.name, e.skill or 0)
		end
		return e.name, "WARN", e.why == "recipe" and L["Doesn't know the recipe"] or L["Can't Do"]
	end
	return e.name, "OFF", L["Can't tell"]
end

-- The alt named for an item (the best one that can; else the first, with its reason), and all of them; nil without any.
local function Best(item)
	local A = ns.AltSources
	local list = A and A.For and A.For(item)
	if type(list) ~= "table" or not list[1] then return nil end
	for _, e in ipairs(list) do if e.can == true then return e, list end end
	return list[1], list
end

-- What a row for an item says: { text, ink, right, sub, subInk, tip }, or nil without an alt.
local function Answer(item, narrow)
	local e, list = Best(item)
	if not e then return nil end
	local out = {}
	out.text, out.ink, out.right = Say(e)
	if e.can == true and e.kind == "gather" then
		local unknown
		out.sub, out.subInk, unknown = AltLines.ZoneText(ZoneOf(e.guid, item), narrow)
		if unknown then out.sub = out.sub .. "\n" .. LevelUnknown(e.name) end
	end
	-- (The other alts, each with its own answer.)
	if list[2] then
		out.tip = function(tip)
			tip:SetText(L["Alts"])
			for i, o in ipairs(list) do
				if i > TIP_MOST then
					tip:AddLine(L["+%d More"]:format(#list - TIP_MOST), 1, 1, 1)
					break
				end
				local text, _, right = Say(o)
				tip:AddLine(right and text .. " · " .. right or text, 1, 1, 1, true)
			end
		end
	end
	return out
end

function AltLines.Item(d, item, indent)
	local a = Answer(item, Narrow(d))
	if not a then return false end
	d:Row({ left = a.text, leftInk = a.ink, right = a.right, rightInk = "TEXT", sub = a.sub, subInk = a.subInk,
		indent = indent or 8, tip = a.tip })
	return true
end

function AltLines.Items(d, items)
	local headed, seen = false, {}
	for _, it in ipairs(items or {}) do
		local item = type(it) == "table" and (it.item or it.itemID or it[1]) or it
		local a = type(item) == "number" and not seen[item] and Answer(item, Narrow(d)) or nil
		if a then
			seen[item] = true
			if not headed then
				headed = true
				d:Heading(L["Alts"])
			end
			local said = a.right and a.text .. " · " .. a.right or a.text
			if d.fitted and ns.Cards and ns.Cards.Card then
				-- (Card Look: a card, as its materials are.)
				ns.Cards.Card(d, { itemID = item, sub = said, subInk = a.ink, note = a.sub, noteInk = a.subInk, tip = a.tip or ns.Doc.ItemTip(item) })
			else
				local name, icon = ns.Doc.ItemName(item, d)
				d:Row({ icon = icon, left = name, sub = said, subInk = a.ink, tip = a.tip or ns.Doc.ItemTip(item) })
				if a.sub then d:Line(a.sub, "small", a.subInk, 22) end
			end
		end
	end
	return headed
end

-- ---------------------------------------------------------------------------------------------
-- The route: how far an alt can assist
-- ---------------------------------------------------------------------------------------------

-- What the route still needs and no list has yet: { { item, n, row (RouteMaterials'), vendor (units a vendor sells: never an
-- alt's, as in AltSources.Assist) }, ... }
local function Wanted(plan)
	local out = {}
	local R, W = ns.RoutePage, ns.WorkLists
	for _, row in ipairs(R and R.RouteMaterials and R.RouteMaterials(plan) or {}) do
		local vendor = row.vendorUnits or 0
		local n = (row.need or 0) - (row.held or 0) - (row.make or 0) - (row.dust or 0) - vendor
		-- (Shop's leaves out what already lies in the mailbox: `held` has that.)
		local Promised = ns.Shop and ns.Shop.Promised or W and W.Promised
		if n > 0 and Promised then n = n - (Promised(row.itemID) or 0) end
		n = math.ceil(n)
		if n > 0 then out[#out + 1] = { item = row.itemID, n = n, row = row } end
		if vendor > 0 then out[#out + 1] = { item = row.itemID, n = math.ceil(vendor), row = row, vendor = true } end
	end
	return out
end

-- A list's kind -> the kind of AltSources.For's entries that go on it.
local ENTRY = { gather = "gather", craft = "make" }

-- An alt's entry for one of Wanted's on a list of `kind` (its best: one it can do before one it can't), or nil. line: only
-- that profession's. (The item's answer is asked for once and kept by alt on `w`, which Wanted makes anew for each draw: going
-- through all of it for every alt would take the square of their number.)
local function EntryOf(w, guid, kind, line)
	if w.vendor then return nil end
	local by = w.by
	if not by then
		by = {}
		for _, e in ipairs(ns.AltSources.For(w.item) or {}) do
			local own = by[e.guid]
			if own then own[#own + 1] = e else by[e.guid] = { e } end
		end
		w.by = by
	end
	local own, found = by[guid], nil
	if not own then return nil end
	for _, e in ipairs(own) do
		if e.kind == ENTRY[kind] and (line == nil or e.line == line) then
			if e.can == true then return e end
			found = found or e
		end
	end
	return found
end

-- Whether an entry can go on a list of `kind`. (A craft is asked for by its recipe: without one, never.)
local function Sendable(e, kind) return e ~= nil and e.can == true and (kind ~= "craft" or e.spell ~= nil) end

local function HasSome(wanted, guid, kind)
	for _, w in ipairs(wanted) do
		if Sendable(EntryOf(w, guid, kind), kind) then return true end
	end
	return false
end

-- Whether one of Assist's lines is for a profession a list of `kind` asks something of. (Mining gathers and makes.)
local function Serves(a, wanted, kind)
	if kind == "gather" then return Gathers(a.line) end
	for _, w in ipairs(wanted) do
		if EntryOf(w, a.guid, kind, a.line) then return true end
	end
	return false
end

-- What a craft makes at the least, and the crafts for that many units (Queue's own count, once it is there).
local function Yield(spell)
	local each
	if spell and ns.Calc and ns.Calc.Output then each = select(2, ns.Calc.Output(spell)) end
	return math.max(1, math.floor(tonumber(each) or 1))
end
function AltLines.Crafts(spell, units)
	local Q = ns.Queue
	local n = Q and Q.CraftsFor and tonumber((Q.CraftsFor(spell, units)))
	return n or math.ceil(units / Yield(spell))
end

-- "10 Crafts · Makes 2 per Craft".
function AltLines.CraftWords(spell, units)
	local n, each = AltLines.Crafts(spell, units), Yield(spell)
	local text = Plural(n, "%d Craft", "%d Crafts"):format(n)
	return each > 1 and text .. " · " .. L["Makes %d per Craft"]:format(each) or text
end

-- "Has a Cooldown · Ready in 2d 4h"; readyAt nil or past: the first part alone.
function AltLines.CooldownWords(readyAt)
	local text, C = L["Has a Cooldown"], ns.Cooldowns
	if type(readyAt) == "number" and readyAt > time() and C and C.Left then
		text = text .. " · " .. L["Ready in %s"]:format(C.Left(readyAt))
	end
	return text
end

-- Plan With Alts: what the route's remaining steps leave to alts (all.alt: { n, guid, kind, spell } an item), noted on
-- Wanted's own as `planned`, at most what no list has yet. Returns those, in Wanted's order.
local function Planned(plan, wanted)
	local sum, out = {}, {}
	local function Take(all)
		for item, a in pairs(type(all) == "table" and type(all.alt) == "table" and all.alt or {}) do
			if type(a) == "table" and (tonumber(a.n) or 0) > 0 and a.guid then
				local s = sum[item]
				if s then s.n = s.n + a.n else sum[item] = { n = a.n, guid = a.guid, kind = a.kind } end
			end
		end
	end
	for _, st in ipairs(plan.steps or {}) do
		if st.spell and (st.to or 0) > (plan.skill or 0) then Take(st.all) end
	end
	if not next(sum) then Take(plan.all) end
	for _, w in ipairs(wanted) do
		local s = not w.vendor and sum[w.item]
		if s then
			s.n = math.min(math.ceil(s.n), w.n)
			w.planned = s
			out[#out + 1] = w
		end
	end
	return out
end

-- "Thrall Gathers It" or "Thrall Makes It".
local function PlannedWords(p)
	local c = ns.Store and ns.Store.Alts and ns.Store.Alts()[p.guid]
	local name = type(c) == "table" and c.name or "?"
	return (p.kind == "make" and L["%s Makes It"] or L["%s Gathers It"]):format(name)
end

-- Whether a login is all it takes to have a profession read. (Mining is read at login too, but not its recipes: a skill that is
-- known means those.)
local function NeedsLogin(a) return Gathers(a.line) and not a.skill end

-- How to have a profession read.
local function Unread(a)
	if NeedsLogin(a) then return L["Log in on %s once to check %s."]:format(a.name, LineName(a.line)) end
	return L["Open %s on %s once to check."]:format(LineName(a.line), a.name)
end

-- An alt's line for one profession, and what stops it under that.
local function SkillLines(d, a, wanted)
	local prof = LineName(a.line)
	if a.state == "unread" or not a.skill then
		d:Line(Unread(a), "body", "WARN")
		return
	end
	local skill, max = a.skill, a.max or 0
	if a.state == "all" then
		-- (Of this profession's steps only: another's may stop it. With whose skill it is, and how much.)
		d:Line(("%s · %s · %d/%d"):format(a.name, L["Can assist with every step that needs %s"]:format(prof), skill, max), "body", "GOOD")
	else
		local through = tonumber(a.through) or 0
		local size = through > 0 and "small" or "body"
		if through > 0 then
			d:Line(L["%s can assist through step %d of %d, based on %d/%d %s."]:format(a.name, through, a.count or 0, skill, max, prof), "body", "GOOD")
		end
		-- (What it needs isn't known: said so, never as a no.)
		if a.why == "unread" then
			d:Line(Unread(a), size, "WARN")
		elseif a.why == "recipe" then
			d:Line(L["Step %d needs a recipe %s doesn't know."]:format(a.stop or 0, a.name), size, "WARN")
		elseif a.state == "unknown" or a.why == "unknown" or not a.need then
			d:Line((through > 0 and "" or a.name .. " · ") .. L["Can't tell"], size, "OFF")
		else
			local what = a.item and PlainName(a.item, d) or prof
			if through > 0 then
				d:Line(L["Step %d needs %d (%s)."]:format(a.stop or 0, a.need, what), "small", "WARN")
			else
				d:Line(L["%s can't assist yet: %d/%d %s, step %d needs %d (%s)."]:format(a.name, skill, max, prof, a.stop or 0, a.need, what), "body", "WARN")
			end
		end
		if type(a.also) == "table" and a.also[1] then
			d:Line(L["Also possible: steps %s."]:format(table.concat(a.also, ", ")), "small", "TEXT")
		end
		-- (Not from the first step on, and still something to send: said, so the button under it doesn't seem to disagree.)
		if through == 0 then
			local function Still(kind, words)
				local names = {}
				for _, w in ipairs(wanted) do
					if Sendable(EntryOf(w, a.guid, kind, a.line), kind) then names[#names + 1] = PlainName(w.item, d) end
				end
				if names[1] then d:Line(words:format(a.name, table.concat(names, ", ")), "small", "TEXT") end
			end
			if Gathers(a.line) then Still("gather", L["%s can still gather: %s."]) end
			Still("craft", L["%s can still make: %s."])
		end
	end
	if a.at and time() - a.at > OLD then d:Line(L["As of %s"]:format(ns.Doc.AgoLabel(a.at)), "tiny", "OFF") end
end

-- What Assist draws of AltSources.Assist's list, in its order: { { a (its entry), logins }, ... }. Two or more alts that need a
-- login for the same profession are one, where the first of them was; logins: how many. (The list is shared: not written to.)
local function Folded(list)
	local out, at = {}, {}
	for _, a in ipairs(list) do
		local first = NeedsLogin(a) and at[a.line]
		if first then
			first.logins = first.logins + 1
		else
			local row = { a = a, logins = 1 }
			out[#out + 1] = row
			if NeedsLogin(a) then at[a.line] = row end
		end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Sending a list
-- ---------------------------------------------------------------------------------------------

-- What the player has open and picked for a route, on the doc's own memory: { open (a list's kind), all, gather, craft }, those
-- two { guid, picks = { [item] = { off, n } } }: each kind's picks are its own.
local function Memory(d, line)
	local st = d.state
	if type(st) ~= "table" then
		st = {}
		d.state = st
	end
	st.altLines = st.altLines or {}
	local key = line or 0
	st.altLines[key] = st.altLines[key] or { gather = { picks = {} }, craft = { picks = {} } }
	return st.altLines[key]
end

-- preset: the amount before the player changes it (left out: all of it).
local function PickOf(form, w, preset)
	local p = form.picks[w.item]
	if not p then
		p = {}
		form.picks[w.item] = p
	end
	return p, math.max(1, math.min(p.n or preset or w.n, w.n))
end

-- Why an item stays with this character: words and ink.
local function Stays(e, w, kind, guid)
	if e then
		if e.can == false then
			if e.why == "rank" and e.need then
				return L["Needs %s %d"]:format(LineName(e.line), e.need) .. " · " .. L["%s Has %d"]:format(e.name, e.skill or 0), "WARN"
			end
			return e.why == "recipe" and L["Doesn't know the recipe"] or L["Can't Do"], "WARN"
		end
		if e.why == "unread" then
			return kind == "craft" and L["Open %s on %s once to check."]:format(LineName(e.line), e.name) or L["Not Checked Yet"], "WARN"
		end
		return L["Can't tell"], "OFF"
	end
	local row = w.row
	if w.vendor then return L["Buy From Vendor"], "OFF" end
	if w.planned and (w.planned.guid ~= guid or w.planned.kind ~= ENTRY[kind]) then return PlannedWords(w.planned), "OFF" end
	if (row.ahUnits or 0) > 0 then return L["Buy On AH"], "OFF" end
	if (row.gather or 0) > 0 then return L["To Gather"], "OFF" end
	return nil
end

-- What is still to come of an item from this alt's open list of that kind. WorkLists.Send sets the amount an open list has
-- (the oldest with the item), it doesn't add to it: this goes on top of what is sent now.
local function Already(guid, item, kind)
	local W = ns.WorkLists
	for _, list in ipairs(W.From and W.From() or {}) do
		if list.to == guid and list.kind == kind and not list.closed and not list.newer and list.parent == nil then
			for _, it in ipairs(list.items or {}) do
				if it.item == item then return math.max(0, (it.want or 0) - (it.got or 0)) end
			end
		end
	end
	return 0
end

-- Says in chat what a Pre-Craft List left out, and why (WorkLists.Send's refused). True when there was something.
local function SayRefused(refused, name)
	if type(refused) ~= "table" or not refused[1] then return false end
	for _, r in ipairs(refused) do
		local why = L["Can't tell"]
		if r.why == "recipe" then
			why = L["Doesn't know the recipe"]
		elseif r.why == "unread" and r.line then
			why = L["Open %s on %s once to check."]:format(LineName(r.line), name)
		elseif r.why == "rank" and r.need and r.line then
			why = L["Needs %s %d"]:format(LineName(r.line), r.need)
		end
		ns.Print(PlainName(r.item) .. ": " .. why)
	end
	return true
end

local function Send(mem, kind, plan, line, guid, name, picked)
	local items, form = {}, mem[kind]
	for i, p in ipairs(picked) do items[i] = { item = p.item, want = p.n + Already(guid, p.item, kind), spell = p.spell } end
	-- (The second answer: sent, the items refused; not sent, why, and then the items refused.)
	local id, rest, refused = ns.WorkLists.Send(guid, kind, items,
		{ line = line, key = plan.mode == "gather" and "g" or "b", skill = plan.skill, target = plan.target })
	if not id then
		if not (kind == "craft" and rest == "empty" and SayRefused(refused, name)) then
			ns.Print(rest == "gone" and L["That character isn't on this realm and faction."]
				or rest == "newer" and L["This character's lists were saved by a newer version of Recipes. Update Recipes to change them."]
				or L["Nothing to send."])
		end
	else
		-- (Something refused since it was drawn: the form stays, with the reason on it and nothing picked, so a second press
		-- of Send never sends what was left out.)
		if type(rest) == "table" and rest[1] then
			for _, p in ipairs(picked) do form.picks[p.item] = { off = true } end
		else
			mem.open, form.picks = nil, {}
			-- (Next time the alt the route plans the rest with.)
			for _, p in ipairs(picked) do if p.planned then form.guid = nil end end
		end
		ns.Print((kind == "craft" and L["Pre-Craft List sent to %s."] or L["Gathering List sent to %s."]):format(name))
		if kind == "craft" then SayRefused(rest, name) end
	end
	ns.Changed()
end

-- A row (D:Row's `row`) with - and + beside it, for an amount n from `least` to `most`; set(n) keeps the new one. off: both
-- off. step: units a press (left out: STEP). key: what the amount is of (Own).
function AltLines.AmountRow(d, key, row, n, least, most, set, off, step)
	step = step or STEP
	local wide = BUTTON * 2 + BUTTON_GAP + 2
	local top = d.y
	row.trail = wide + 6
	d:Row(row)
	local low = d.y
	local function Change(by)
		return function()
			set(math.max(least, math.min(most, n + by)))
			ns.Changed()
		end
	end
	d.y = top + 1
	d:Buttons({ { text = "-", width = BUTTON, off = off or n <= least, pool = Own(d, key .. ":less"), onClick = Change(-step) },
		{ text = "+", width = BUTTON, off = off or n >= most, pool = Own(d, key .. ":more"), onClick = Change(step) } },
		d.width - d.pad * 2 - wide, { height = 18, gap = BUTTON_GAP })
	d.y = math.max(low, d.y)
end

-- A material to send (c: Form's `can`): a press picks it or leaves it out, - and + beside it change the amount.
local function SendRow(d, form, c, key)
	local w = c.w
	local p, n = PickOf(form, w, c.preset)
	local on = not p.off
	local name, icon = ns.Doc.ItemName(w.item, d)
	local text = c.text
	if c.spell then
		text = AltLines.CraftWords(c.spell, n)
		if c.cooldown then text = text .. "\n" .. c.cooldown end
	end
	key = key .. ":" .. w.item
	AltLines.AmountRow(d, key, { pool = Own(d, key .. ":pick", "row"), icon = icon, left = name, leftInk = on and "VALUE" or "OFF", right = tostring(on and n or 0), rightInk = on and "VALUE" or "OFF",
		sub = on and text or L["Not Picked"], subInk = on and c.ink or "OFF", marked = on, dim = not on,
		tip = ns.Doc.ItemTip(w.item), onClick = function()
			p.off = on or nil
			ns.Changed()
		end }, n, 1, w.n, function(v) p.n = v end, not on, c.step)
end

-- The form of a list of mem.open's kind.
local function Form(d, plan, line, mem, list, wanted, planned)
	local kind = mem.open
	local craft, form = kind == "craft", mem[kind]
	-- The alts with a profession for it, in the list's order.
	local keys, values, first = {}, {}, nil
	for _, a in ipairs(list) do
		if Serves(a, wanted, kind) then
			local word = (a.state == "unread" or not a.skill) and L["Not Checked Yet"] or L["%s %d"]:format(LineName(a.line), a.skill)
			if values[a.guid] then
				values[a.guid] = values[a.guid] .. ", " .. word
			else
				keys[#keys + 1], values[a.guid] = a.guid, a.name .. " · " .. word
				if not first and HasSome(wanted, a.guid, kind) then first = a.guid end
			end
		end
	end
	-- (The alt the route plans with goes before the first that can.)
	for _, w in ipairs(planned) do
		local p = w.planned
		if p.kind == ENTRY[kind] and values[p.guid] and HasSome(wanted, p.guid, kind) then
			first = p.guid
			break
		end
	end
	if not values[form.guid or ""] then form.guid = first or keys[1] end
	local guid, name = form.guid, nil
	-- (Its buttons' frames: this route's, to this alt, for this kind of list.)
	local key = "alt:" .. tostring(line or 0) .. ":" .. (craft and "craft:" or "") .. tostring(guid)
	d:Line(craft and L["Pre-Craft List"] or L["Gathering List"], "head", "TITLE")
	d:Pickers({ { label = L["Character"], keys = keys, values = values, current = guid, onPick = function(who)
		form.guid = who
		ns.Changed()
	end } })
	for _, a in ipairs(list) do
		if a.guid == guid then
			name = a.name
			if Serves(a, wanted, kind) then SkillLines(d, a, wanted) end
		end
	end

	-- What the alt can get now, then what stays here and why.
	local can, stay, unknown = {}, {}, false
	for _, w in ipairs(wanted) do
		local e = EntryOf(w, guid, kind)
		if craft and Sendable(e, kind) then
			-- (With a cooldown: one craft, until the player asks for more.)
			local one = e.cooldown and Yield(e.spell) or nil
			can[#can + 1] = { w = w, spell = e.spell, ink = one and "WARN" or "TEXT", preset = one, step = one,
				cooldown = one and AltLines.CooldownWords(e.readyAt) or nil }
		elseif Sendable(e, kind) then
			local z = ZoneOf(guid, w.item)
			local text, ink, noLevel = AltLines.ZoneText(z, Narrow(d))
			unknown = unknown or noLevel
			can[#can + 1] = { w = w, text = text, ink = ink, short = type(z) == "table" and z.state == "short" }
		else
			local why, ink = Stays(e, w, kind, guid)
			stay[#stay + 1] = { w = w, n = w.n, why = why, ink = ink }
		end
	end
	local picked, over = {}, 0
	if can[1] then
		if unknown then d:Line(LevelUnknown(name), "small", "WARN") end
		d:Heading(L["Items to Send"])
		for _, c in ipairs(can) do
			SendRow(d, form, c, key)
			local p, n = PickOf(form, c.w, c.preset)
			if p.off then
				stay[#stay + 1] = { w = c.w, n = c.w.n, why = L["Not Picked"], ink = "OFF" }
			else
				picked[#picked + 1] = { item = c.w.item, n = n, spell = c.spell, planned = c.w.planned }
				if c.short then over = over + 1 end
				if n < c.w.n then stay[#stay + 1] = { w = c.w, n = c.w.n - n, why = L["Rest of the Amount"], ink = "OFF" } end
			end
		end
	end
	if stay[1] then
		d:Heading(L["Stays with %s"]:format(AltLines.Me()))
		for _, s in ipairs(stay) do
			local item, icon = ns.Doc.ItemName(s.w.item, d)
			d:Row({ icon = icon, left = item, right = tostring(s.n), sub = s.why, subInk = s.ink, tip = ns.Doc.ItemTip(s.w.item) })
		end
	end
	-- (A warning only: the list can be sent all the same.)
	if over > 0 then
		d:Line(Plural(over, "%d item is in a zone above %s's level. The list can still be sent.",
			"%d items are in a zone above %s's level. The list can still be sent."):format(over, name), "small", "WARN")
	end
	if not picked[1] then d:Line(L["Nothing to send."], "small", "OFF") end
	d:Gap(4)
	d:Buttons({ { text = L["Send to %s"]:format(name), off = not picked[1], pool = Own(d, key .. ":send"), onClick = function() Send(mem, kind, plan, line, guid, name, picked) end },
		{ text = L["Cancel"], pool = Own(d, key .. ":cancel"), onClick = function()
			mem.open = nil
			ns.Changed()
		end } })
end

function AltLines.Assist(d, plan, line)
	local A = ns.AltSources
	if not (A and A.Assist and A.For) or type(plan) ~= "table" then return false end
	local list = A.Assist(plan)
	if type(list) ~= "table" or not list[1] then return false end
	line = line or plan.line
	local mem = Memory(d, line)
	local wanted = Wanted(plan)
	local planned = Planned(plan, wanted)
	-- (Which kinds of list some alt could be sent.)
	local some = {}
	if ns.WorkLists and ns.WorkLists.Send then
		for _, a in ipairs(list) do
			if not some.gather and Gathers(a.line) and HasSome(wanted, a.guid, "gather") then some.gather = true end
			if not some.craft and HasSome(wanted, a.guid, "craft") then some.craft = true end
			if some.gather and some.craft then break end
		end
	end
	d:Heading(L["Alts"])
	if mem.open and some[mem.open] then
		Form(d, plan, line, mem, list, wanted, planned)
		return true
	end
	mem.open = nil
	-- (One more than the most isn't worth a row that says so.)
	local rows = Folded(list)
	local n = (mem.all or #rows <= MOST + 1) and #rows or MOST
	for i = 1, n do
		local r = rows[i]
		if r.logins > 1 then
			d:Line(Plural(r.logins, "Log in on %d character once to check %s.", "Log in on %d characters once each to check %s."):format(r.logins, LineName(r.a.line)), "body", "WARN")
		else
			SkillLines(d, r.a, wanted)
		end
	end
	if n < #rows then
		d:Row({ left = L["+%d More"]:format(#rows - n), leftInk = "ACCENT", pool = Own(d, "alt:" .. tostring(line or 0) .. ":all", "row"), onClick = function()
			mem.all = true
			ns.Changed()
		end })
	end
	if planned[1] then
		d:Heading(L["Planned With Alts"])
		for _, w in ipairs(planned) do
			local name, icon = ns.Doc.ItemName(w.item, d)
			d:Row({ icon = icon, left = name, right = tostring(w.planned.n), sub = PlannedWords(w.planned), subInk = "GOOD", tip = ns.Doc.ItemTip(w.item) })
		end
		d:Line(L["Not sent yet: the Queue tab still buys these."], "small", "WARN")
	end
	-- (A frame each: a second press never reaches the other list, nor Send, which is drawn on another.)
	local buttons = {}
	if some.gather then
		buttons[1] = { text = L["Send Gathering List"], pool = Own(d, "alt:" .. tostring(line or 0) .. ":open"), onClick = function()
			mem.open = "gather"
			ns.Changed()
		end }
	end
	if some.craft then
		buttons[#buttons + 1] = { text = L["Send Pre-Craft List"], pool = Own(d, "alt:" .. tostring(line or 0) .. ":open-craft"), onClick = function()
			mem.open = "craft"
			ns.Changed()
		end }
	end
	if buttons[1] then d:Buttons(buttons) end
	return true
end
