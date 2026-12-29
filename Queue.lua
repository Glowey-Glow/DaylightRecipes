-- The crafting queue: recipes to make and how many, kept per character (any of its professions).
-- Added from the Recipes tab (and Glowey's Recipes: Profit's plan); "Craft next" in the Queue tab
-- makes the first one of the open profession. Every cast of a queued recipe takes one off it,
-- however it was started. What the queue needs is on the strips at vendors and the Auction House.
-- The Queue tab shows one profession's entries at a time (Queue.View: the open one unless another, or
-- all of them, is picked on it); the tab's count ("Queue (3)"), its materials and its Clear are that
-- view's. The strips, the bag marks and the Gathering page go on reading the whole queue.
-- The Route tab's Queue This Step and Queue to Skill N add entries tagged with the step
-- (`route = { line, to }`): once the skill reaches the step's end the entry goes, and the current
-- step's count follows the route (Queue.Trim). Entries the player added are never touched by that.
-- A step's Make n More crafts (Route.QueueStep / Queue) are an entry of their own, `route.more`: the
-- skill passing their step doesn't take them (later steps use what they make); they go as they are
-- made, removed, or once the skill passes the last step they feed (`route.till`).
-- The parts a Gather It Yourself step is short of (Queue.SetParts) are entries right before it, `route.part`
-- = the step's recipe: they go with the step, or at `route.till` when they are for its Make n More crafts.
-- Their counts are worked out when a queue button is pressed, and stay until the next press (Trim never lowers them).
-- (No part and no till on entries saved before 2026-12-18: the step's own, as ever.)
-- Entries of a profession the character no longer has (Character.lua's live list, routes redesign
-- invariant I7, owner answer 3 of 2026-12-16) stay in the queue but apart: Queue.Of, Lines, Needs and
-- NeedsByLine leave them out (so no buy list, strip or bag mark asks for their materials), Queue.Unlearned
-- lists them for the Queue tab's Unlearned Professions section and its Clear. Relearning the profession
-- brings them back as they were. Nothing deletes them without a press.
-- Gather for one recipe (New Layout (Preview), director decision 4 of 2026-12-20): `entry.gather[itemID] = true`
-- on an entry takes that entry's shortfall of the item off the buy list (Queue.GatherShort, read by Shop.List
-- while the preview is on); Buy Instead clears it. Entries saved without it read as none. Nothing is bought or
-- crafted by it; the route's own gathering (Route.Gathers) is apart and unchanged.
-- What another character's Pre-Craft List asks for (Queue.Add with { list = its id, item = the item }) is an entry of
-- its own, `e.list` and `e.listItem`: its count is set, never stacked, and follows what is left to make
-- (WorkLists.Left): lower as that falls, never higher without a press, gone when nothing is left or the list is over.
-- Its materials are needed as any entry's are; what it makes is the other character's, and covers nothing here (Made).
local _, ns = ...
if not ns.ok then return end

local Queue = {}
ns.Queue = Queue

local Trim, TrimLists
local dirty = false   -- a skill may have moved: route entries are trimmed before the next read
local listsAt         -- Store.version the lists' entries were last trimmed at
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return dirty, listsAt end, function(a, b) dirty, listsAt = a, b end, function() return false end)
end

local function List()
	local c = ns.Store and ns.Store.Char()
	if not c then return nil end
	c.queue = type(c.queue) == "table" and c.queue or {}
	if dirty then
		dirty = false
		Trim(c.queue)
	end
	-- (Every change to a list and every changed reading of what is held moves the version.)
	local now = ns.Store.version
	if now ~= listsAt then
		listsAt = now
		TrimLists(c.queue)
	end
	return c.queue
end

Queue.version = 0     -- bumped by every change of the entries (not by a trim): Modules/Stage.lua compares it while it moves

local function Changed()
	Queue.version = Queue.version + 1
	if ns.Changed then ns.Changed() end
	if ns.Shop then ns.Shop.Refresh() end
	if ns.Stage then ns.Stage.Changed() end
end

-- { { spell, count, line }, ... } in the order they're made.
function Queue.List() return List() or {} end

function Queue.Count()
	local q = List()
	return q and #q or 0
end

-- An entry's profession: its recipe's own by the data, else the one it was queued under. (A route's
-- entries too: each lands under its recipe's profession, whichever route queued it.)
local function LineOf(e)
	local data = ns.Recipes and ns.Recipes[e.spell]
	return data and data[1] or e.line
end
Queue.LineOf = LineOf

-- Whether a profession is one the character no longer has: only on the game's own list read now
-- (Character.Has); before the game gives its list (Character.Ready), none is.
local function Gone(line)
	local C = rawget(ns, "Character")
	if not (line and C and C.Ready and C.Has) then return false end
	return C.Ready() and not C.Has(line)
end
Queue.LineGone = Gone
local function Kept(e) return not Gone(LineOf(e)) end

local function OpenLine()
	local S = ns.state
	return not S.linked and S.line or nil
end

-- The entries of a profession (nil: every one), in order: { { entry, its place in the queue }, ... }.
-- (An unlearned profession's entries are never among them: Queue.Unlearned.)
function Queue.Of(line)
	local out = {}
	for i, e in ipairs(Queue.List()) do
		if (not line or LineOf(e) == line) and Kept(e) then out[#out + 1] = { e, i } end
	end
	return out
end

-- The entries of professions the character no longer has, in order: { { entry, its place }, ... }.
function Queue.Unlearned()
	local out = {}
	for i, e in ipairs(Queue.List()) do
		if not Kept(e) then out[#out + 1] = { e, i } end
	end
	return out
end

-- Takes every unlearned profession's entries out of the queue (their section's Clear).
function Queue.ClearUnlearned()
	local q = List()
	if not q then return end
	local gone = false
	for i = #q, 1, -1 do
		if not Kept(q[i]) then
			table.remove(q, i)
			gone = true
		end
	end
	if gone then Changed() end
end

-- The professions with something queued, in the queue's order, and how many entries each has:
-- { line, ... }, { [line] = entries }.
function Queue.Lines()
	local order, count = {}, {}
	for _, e in ipairs(Queue.List()) do
		local line = Kept(e) and LineOf(e) or nil
		if line then
			if not count[line] then order[#order + 1] = line end
			count[line] = (count[line] or 0) + 1
		end
	end
	return order, count
end

-- What the Queue tab shows: a profession's line, or nil for all of them. The open profession's,
-- unless another was picked on the tab (until the open profession changes) or All Professions was
-- (until something else is picked). With none open: all.
local view, viewAt
if ns.Sim then
	ns.Sim.Keep(function() return view, viewAt end, function(a, b) view, viewAt = a, b end)
end
function Queue.View()
	if view == "all" then return nil end
	local open = OpenLine()
	if view and viewAt ~= open then view = nil end
	return view or open
end

-- Picks it: a line, or "all".
function Queue.SetView(key)
	view, viewAt = key, OpenLine()
	if view == viewAt then view = nil end
end

-- An entry's place now, or nil once it's gone. (Entries are told apart by their own table: places
-- move as crafts finish.)
function Queue.Place(entry)
	for i, e in ipairs(Queue.List()) do
		if e == entry then return i end
	end
end

-- The entry a craft of this recipe counts on: the one asked for while it is still queued, else the
-- recipe's first.
function Queue.Entry(spell, entry)
	if entry and entry.spell == spell and Queue.Place(entry) then return entry end
	for _, e in ipairs(Queue.List()) do
		if e.spell == spell then return e end
	end
end

-- Whether two route tags are the same step: the same end, or skill ranges that overlap (the step
-- worked out again since it was queued: a new price or a cheaper route moved its end).
local function SameStep(a, b)
	-- (A step's Make n More entry is never its own crafts' entry.)
	if (a.more and true or false) ~= (b.more and true or false) then return false end
	-- (Nor is a part's. One for the step's Make n More crafts, with a till, is apart from one for its own.)
	if a.part ~= b.part or (a.part and (a.till == nil) ~= (b.till == nil)) then return false end
	if a.to == b.to then return true end
	return a.from ~= nil and b.from ~= nil and a.to ~= nil and b.to ~= nil and a.from < b.to and b.from < a.to
end

-- Adds `count` of a recipe (to its entry when it's queued already). `tag` = { route = { line, from,
-- to } } for a route step's crafts: those go in an entry of their own (one per step), so trimming
-- them never takes from what the player queued, and a second add of the same step sets the larger
-- count instead of adding. A step worked out again with another end replaces its old entry.
-- `tag` = { list = a Pre-Craft List's id, item = its item }: an entry of its own, its count set to `count`.
function Queue.Add(spell, count, tag)
	local q = List()
	if not q or type(spell) ~= "number" then return end
	count = math.max(1, math.floor(tonumber(count) or 1))
	if type(tag) == "table" and tag.list ~= nil and tag.item ~= nil then
		local entry
		for _, e in ipairs(q) do
			if e.spell == spell and e.list == tag.list and e.listItem == tag.item then
				entry = e
				break
			end
		end
		if not entry then
			local data = ns.Recipes and ns.Recipes[spell]
			entry = { spell = spell, line = data and data[1] or ns.state.line, list = tag.list, listItem = tag.item }
			q[#q + 1] = entry
		end
		entry.count = count
		Changed()
		return
	end
	local route = type(tag) == "table" and type(tag.route) == "table" and tag.route or nil
	for _, e in ipairs(q) do
		local same = (route and type(e.route) == "table" and SameStep(e.route, route)) or (not route and not e.route and not e.list)
		if e.spell == spell and same then
			-- (A route step's count is set, never stacked: Queue to Skill N pressed twice, or after
			-- Queue This Step, queues the step once. The player's own adds still add up.)
			if route and e.route.to ~= route.to then
				e.count, e.route.from, e.route.to = count, route.from, route.to
				if route.more then e.route.till = route.till end
			elseif route then
				e.count = math.max(e.count, count)
				e.route.from = e.route.from or route.from
			else
				e.count = e.count + count
			end
			Changed()
			return
		end
	end
	local data = ns.Recipes and ns.Recipes[spell]
	local line = data and data[1] or (route and route.line) or ns.state.line
	q[#q + 1] = { spell = spell, count = count, line = line,
		route = route and { line = route.line or line, from = route.from, to = route.to,
			more = route.more and true or nil, till = route.more and route.till or nil } or nil }
	Changed()
end

-- How many crafts of a recipe make at least `units` of what it makes, at the least a craft makes (1 when the data
-- doesn't say). 0 for no units.
function Queue.CraftsFor(spell, units)
	units = tonumber(units) or 0
	if not (units > 0) then return 0 end   -- luacheck: ignore 581 (refuses NaN too)
	local each
	if ns.Calc and ns.Calc.Least then each = select(2, ns.Calc.Least(spell)) end
	return math.ceil(units / (each or 1))
end

-- The parts the steps of `line`'s route are short of (RoutePlan's QueueParts), all of them at once: `sets` =
-- { { entry (a queued step's, or its Make n More crafts'), parts = { { spell, crafts } } in the order to make
-- them } }. Each part is an entry of its own right before that one, its count set exactly. `line`'s part
-- entries not among them go: no longer short, or their step is out of the queue or worked out again. Never
-- the player's own entries, the steps', or another route's parts.
function Queue.SetParts(line, sets)
	local q = List()
	if not q then return end
	local old = {}
	for i = #q, 1, -1 do
		local r = type(q[i].route) == "table" and q[i].route or nil
		if r and r.part and (r.line or q[i].line) == line then old[#old + 1] = table.remove(q, i) end
	end
	if not sets[1] and not old[1] then return end
	for _, set in ipairs(sets) do
		local step = set.entry.route
		for _, p in ipairs(set.parts) do
			-- (till: for Make n More crafts, as theirs. Trim.)
			local route = { line = line, part = set.entry.spell, from = step.from, to = step.to,
				till = step.more and (step.till or step.to) or nil }
			-- (The same table kept: a run under way counts on it, Queue.Entry.)
			local e
			for i, was in ipairs(old) do
				if was.spell == p.spell and SameStep(was.route, route) then
					e = table.remove(old, i)
					break
				end
			end
			e = e or { spell = p.spell }
			local data = ns.Recipes and ns.Recipes[p.spell]
			e.count, e.line, e.route = p.crafts, data and data[1] or line, route
			table.insert(q, Queue.Place(set.entry) or #q + 1, e)
		end
	end
	Changed()
end

-- A profession's skill now: the open one's live skill, else the last saved.
local function SkillOf(line)
	if ns.Route and ns.Route.SkillOf then return ns.Route.SkillOf(line) end
	local S = ns.state or {}
	if S.line == line and not S.linked then return S.skill end
	return nil
end

-- The route's entries trimmed: one whose step the skill has passed goes; the current step's entry
-- takes the count the kept route says is left (never more than queued). Player entries stay.
function Trim(q)
	local gone = false
	for i = #q, 1, -1 do
		local e = q[i]
		local r = type(e.route) == "table" and e.route or nil
		local skill = r and SkillOf(r.line or e.line)
		if r and (r.more or r.part and r.till) then
			-- (Make n More: needed until the last step it feeds is passed.)
			if skill and r.till and skill >= r.till then
				table.remove(q, i)
				gone = true
			end
		elseif r and skill and r.to and skill >= r.to then
			table.remove(q, i)
			gone = true
		elseif r and not r.part and skill and ns.Route and ns.Route.Step then
			local st = ns.Route.Step(r.line or e.line)
			if st and st.spell == e.spell and st.to == r.to and (st.crafts or 0) > 0 and st.crafts < e.count then
				e.count = st.crafts
				gone = true
			end
		end
	end
	if gone and ns.Changed then ns.Changed() end
	return gone
end

-- Whether list `l` asks for `item` by another recipe than `spell` (sent again with another one).
local function OtherRecipe(l, item, spell)
	for _, i in ipairs(type(l) == "table" and type(l.items) == "table" and l.items or {}) do
		if i.item == item then return type(i.spell) == "number" and i.spell ~= spell end
	end
	return false
end

-- The lists' entries trimmed: never more crafts than what is left to make takes; one with nothing left, whose list
-- is over (or not this character's), or whose list asks for another recipe now, goes. A list a newer version wrote is left alone, as is every entry without
-- WorkLists to ask.
function TrimLists(q)
	local W = ns.WorkLists
	if not (W and W.Left) then return false end
	local gone = false
	for i = #q, 1, -1 do
		local e = q[i]
		if e.list then
			local left = W.Left(e.list, e.listItem)
			local l = W.Get and W.Get(e.list)
			if not (l and l.newer) then
				local crafts = OtherRecipe(l, e.listItem, e.spell) and 0 or Queue.CraftsFor(e.spell, left)
				if crafts <= 0 then
					table.remove(q, i)
					gone = true
				elseif crafts < e.count then
					e.count = crafts
					gone = true
				end
			end
		end
	end
	if gone and ns.Changed then ns.Changed() end
	return gone
end

-- Trims the route's and the lists' entries now (Queue.Trim), and tells the window and strips when one changed.
function Queue.Trim()
	local c = ns.Store and ns.Store.Char()
	if not c or type(c.queue) ~= "table" then return false end
	dirty = false
	listsAt = ns.Store.version
	local gone = Trim(c.queue)
	gone = TrimLists(c.queue) or gone
	if gone and ns.Shop then ns.Shop.Refresh() end
	return gone
end

-- A skill may have moved: the next read of the queue trims the route's entries first (a flag only:
-- the game's list updates on every bag change too).
function Queue.SkillMoved() dirty = true end

-- Whether entry `p` is a part queued for the route step's entry `e` (Queue.SetParts). Only its own: not another
-- step's of the same recipe, nor its Make n More crafts' (theirs have a till), nor the player's entries.
local function PartOf(p, e)
	local r, step = type(p.route) == "table" and p.route or nil, type(e.route) == "table" and e.route or nil
	if not (r and step) or step.part then return false end
	return r.part == e.spell and (r.line or p.line) == (step.line or e.line) and r.to == step.to
		and (r.till ~= nil) == (step.more and true or false)
end

-- A route step's parts leave with its entry `e`.
local function DropParts(q, e)
	for i = #q, 1, -1 do
		if PartOf(q[i], e) then table.remove(q, i) end
	end
end

-- The entries of `list` (one recipe's, in the queue's order) made one, which it answers: the one being crafted, so its
-- casts go on counting on it (Queue.Made), else the first; at the first's place, with the Gather marks of all.
local function Fold(q, list)
	local Craft = rawget(ns, "Craft")
	local run = Craft and Craft.Making and Craft.Making() or nil
	local keep, at = list[1], 1
	for _, e in ipairs(list) do if run and run.entry == e then keep = e end end
	for i = #q, 1, -1 do
		for _, e in ipairs(list) do
			if q[i] == e then
				table.remove(q, i)
				at = i
				break
			end
		end
	end
	table.insert(q, at, keep)
	for _, e in ipairs(list) do
		for item, on in pairs(e ~= keep and type(e.gather) == "table" and e.gather or {}) do
			if on == true then
				if type(keep.gather) ~= "table" then keep.gather = {} end
				keep.gather[item] = true
			end
		end
	end
	return keep
end

-- Entries of one route step (`list`: two or more, in the queue's order) made one of `count` crafts over `route`
-- (RoutePlan's QueueCrafts). Their parts become that one's, one entry a recipe; Queue.SetParts counts them after.
function Queue.Merge(list, count, route)
	local q = List()
	if not q or not list[2] then return end
	local parts, order = {}, {}
	for _, p in ipairs(q) do
		for _, e in ipairs(list) do
			if PartOf(p, e) then
				if not parts[p.spell] then
					parts[p.spell] = {}
					order[#order + 1] = p.spell
				end
				table.insert(parts[p.spell], p)
				break
			end
		end
	end
	for _, spell in ipairs(order) do
		local r = Fold(q, parts[spell]).route
		r.from, r.to = route.from, route.to
		if r.till then r.till = route.till or route.to end
	end
	local keep = Fold(q, list)
	keep.count, keep.route.from, keep.route.to = count, route.from, route.to
	if route.more then keep.route.till = route.till end
	Changed()
end

-- Removes an entry, and a route step's parts with it. (entry: the entry's own table, or its place.)
function Queue.Remove(entry)
	local q = List()
	local i = type(entry) == "table" and Queue.Place(entry) or entry
	if q and q[i] then
		DropParts(q, table.remove(q, i))
		Changed()
	end
end

-- Sets how many crafts one of the player's own entries has: true when it changed. False for an entry no longer
-- queued, a route's or a list's (they own its count), and anything under 1 (Queue.Remove takes an entry out).
function Queue.SetCount(entry, n)
	if type(entry) ~= "table" or type(entry.route) == "table" or entry.list or not Queue.Place(entry) then return false end
	n = tonumber(n)
	if not n or not (n >= 1) or n == math.huge then return false end   -- luacheck: ignore 581 (refuses NaN too)
	n = math.floor(n)
	if entry.count == n then return false end
	entry.count = n
	Changed()
	return true
end

-- Whether the player marked Gather for this entry's item (false for an entry saved without the field).
function Queue.Gathers(entry, itemID)
	return type(entry) == "table" and type(entry.gather) == "table" and entry.gather[itemID] == true or false
end

-- Gather (on) or Buy Instead (off) for one queued entry's item: true when it changed. The same answer
-- again changes nothing (a second press, or a stale button). An entry no longer queued is left alone.
function Queue.SetGather(entry, itemID, on)
	if type(entry) ~= "table" or type(itemID) ~= "number" or not Queue.Place(entry) then return false end
	on = on and true or false
	if Queue.Gathers(entry, itemID) == on then return false end
	if on then
		if type(entry.gather) ~= "table" then entry.gather = {} end
		entry.gather[itemID] = true
	else
		entry.gather[itemID] = nil
		if next(entry.gather) == nil then entry.gather = nil end
	end
	Changed()
	return true
end

-- Of `buy` (what is still to buy of an item for the whole queue: its need less the bags, what was just
-- bought and what the queue makes), the share of the entries marked Gather (line: only that profession's).
-- What is held goes to the entries in the queue's order (the order they are made), so each entry's shortfall
-- is its own need less what is left for it; the shortfalls add up to `buy`. Never below 0, never more than
-- the marked entries need. covered: line -> what the route gathers of the item for that profession's route entries
-- (Shop.List's Gathered): it takes their shortfalls first, in the queue's order, so a marked route entry's share
-- the route already gathers is not taken off twice (another entry's purchase stays).
function Queue.GatherShort(itemID, buy, line, covered)
	local out = 0
	for _, t in ipairs(Queue.Shares(itemID, buy, covered)) do
		local e = t[1]
		if Queue.Gathers(e, itemID) and (line == nil or LineOf(e) == line) then out = out + t[2] end
	end
	return out
end

-- Each kept entry's own shortfall of an item, by the allocation GatherShort adds up: { {entry, short}, ... } in the
-- queue's order, marked or not (Pages.Cost's Gather button and its "To Gather n": the queued entry's own share, not
-- the count box's. DDS-09/10 D7). buy and covered: as GatherShort's.
function Queue.Shares(itemID, buy, covered)
	local raw, takes = 0, {}
	for _, e in ipairs(Queue.List()) do
		if Kept(e) then
			for _, m in ipairs(ns.Calc.Materials(e.spell)) do
				if m[1] == itemID then
					local n = m[2] * e.count
					raw = raw + n
					takes[#takes + 1] = { e, n }
				end
			end
		end
	end
	local held = math.max(0, raw - math.max(0, tonumber(buy) or 0))
	local left = {}
	for k, v in pairs(type(covered) == "table" and covered or {}) do left[k] = v end
	local out = {}
	for _, t in ipairs(takes) do
		local e, n = t[1], t[2]
		local from = math.min(held, n)
		held = held - from
		local short = n - from
		local rl = type(e.route) == "table" and (e.route.line or e.line) or nil
		if rl and (left[rl] or 0) > 0 then
			local c = math.min(left[rl], short)
			left[rl] = left[rl] - c
			short = short - c
		end
		out[#out + 1] = { e, short }
	end
	return out
end

-- Moves an entry (its table, or its place) up (-1) or down (1). line: past the next entry of that
-- profession (the ones between aren't on show, and stay where they are).
function Queue.Move(entry, by, line)
	local q = List()
	local i = type(entry) == "table" and Queue.Place(entry) or entry
	if not q or not q[i] then return end
	local j = i + by
	while line and q[j] and LineOf(q[j]) ~= line do j = j + by end
	if not q[j] then return end
	q[i], q[j] = q[j], q[i]
	Changed()
end

-- A profession unlearned: its recipes leave the queue.
function Queue.ForgetLine(line)
	local q = List()
	if not q or not line then return end
	local gone = false
	for i = #q, 1, -1 do
		if LineOf(q[i]) == line then
			table.remove(q, i)
			gone = true
		end
	end
	if gone then Changed() end
end

-- Empties the queue, or takes one profession's entries out of it (line).
function Queue.Clear(line)
	if line then return Queue.ForgetLine(line) end
	local q = List()
	if q and #q > 0 then
		wipe(q)
		Changed()
	end
end

-- One of a queued recipe made: one off its entry (the one the craft was started for, else the
-- recipe's first), gone at none. Origins hears whose work it was: an entry of the character's own (the player's, a
-- route's or its parts') counts for no list; a list's entry does, and so does a cast no entry has the recipe of.
local crafted = {}        -- spell -> crafts taken off entries with no route and no list, this session
function Queue.Made(spell, entry)
	local q = List()
	local e = q and Queue.Entry(spell, entry)
	local O = ns.Origins
	if O and O.CastFor then O.CastFor(spell, e and not e.list) end
	if not e then return end
	if not e.route and not e.list then crafted[spell] = (crafted[spell] or 0) + 1 end
	e.count = e.count - 1
	if e.count <= 0 then table.remove(q, Queue.Place(e)) end
	Changed()
end

-- How many crafts of a recipe came off its entry with no route and no list by being made, this session (API.Crafted).
function Queue.Crafted(spell) return crafted[spell] or 0 end

-- The first entry of the open profession (your own): the entry and its place, or nil.
function Queue.NextHere()
	local open = OpenLine()
	if not open then return nil end
	for i, e in ipairs(Queue.List()) do
		if LineOf(e) == open then return e, i end
	end
end

-- Whether an entry's materials are in Route.Needs already: a route queued it, and that route is kept and still has its
-- step (Route.HasStep). Any other route entry counts as the player's own.
local function InRoute(e)
	local r, R = type(e.route) == "table" and e.route or nil, ns.Route
	return r ~= nil and R ~= nil and R.HasStep ~= nil and R.HasStep(r.line or e.line, e.spell, r)
end

-- What the queue's own crafts make and the queue takes (itemID -> count, at the least a craft makes): a bolt
-- queued before the shirt that uses it covers the shirt's bolts, so they aren't to buy as well (Profit's
-- plan queues what it makes on the way first). A route's entries are crafted in their order, so what one makes
-- covers only the route entries after it, never one before. An entry with no route, the player's or Profit's,
-- gives to every entry and takes from every one, wherever it stands. What a list's entry makes is mailed away: it
-- gives to none. (unrouted: only the entries Route.Needs doesn't have give and take, Queue.Needs.)
local function Made(unrouted)
	local left, byHand, covered, short, hand = {}, {}, {}, {}, {}
	local function Plus(t, item, n) t[item] = (t[item] or 0) + n end
	for _, e in ipairs(Queue.List()) do
		if Kept(e) and not (unrouted and InRoute(e)) then
			local route = type(e.route) == "table"
			for _, m in ipairs(ns.Calc.Materials(e.spell)) do
				local n = m[2] * e.count
				if route then
					local take = math.min(left[m[1]] or 0, n)
					Plus(left, m[1], -take)
					Plus(covered, m[1], take)
					Plus(short, m[1], n - take)
				else
					Plus(hand, m[1], n)
				end
			end
			local itemID, each
			if ns.Calc.Least and not e.list then itemID, each = ns.Calc.Least(e.spell) end
			if itemID then Plus(route and left or byHand, itemID, each * e.count) end
		end
	end
	local made = {}
	for item, n in pairs(left) do
		local take = math.min(n, hand[item] or 0)
		made[item] = (covered[item] or 0) + take
		Plus(hand, item, -take)
	end
	for item, n in pairs(byHand) do Plus(made, item, math.min(n, (hand[item] or 0) + (short[item] or 0))) end
	return made
end

-- What the queue takes, profession by profession: line -> { itemID -> count } (the profession of
-- each queued recipe; for the strips' profession tags, Shop.lua). Together they are Queue.Needs().
-- What the queue makes itself is taken off (Made), from the first lines that need it (in the queue's
-- order, so the same one every time).
function Queue.NeedsByLine()
	local out = {}
	local order = Queue.Lines()
	for _, e in ipairs(Queue.List()) do
		local line = Kept(e) and LineOf(e) or nil
		if line then
			out[line] = out[line] or {}
			for _, m in ipairs(ns.Calc.Materials(e.spell)) do
				out[line][m[1]] = (out[line][m[1]] or 0) + m[2] * e.count
			end
		end
	end
	local made = Made()
	for _, line in ipairs(order) do
		local items = out[line]
		for itemID, n in pairs(items) do
			local have = made[itemID]
			if have and have > 0 then
				local take = math.min(have, n)
				made[itemID] = have - take
				items[itemID] = n - take > 0 and n - take or nil
			end
		end
	end
	return out
end

-- What the whole queue takes: itemID -> count (less what it makes itself). Never an unlearned
-- profession's entries (they are crafted by no one: nothing is bought for them). unrouted: without the entries
-- whose materials Route.Needs has already (InRoute; Modules/Stage.lua).
function Queue.Needs(unrouted)
	local out = {}
	for _, e in ipairs(Queue.List()) do
		local counts = Kept(e) and not (unrouted and InRoute(e))
		for _, m in ipairs(counts and ns.Calc.Materials(e.spell) or {}) do
			out[m[1]] = (out[m[1]] or 0) + m[2] * e.count
		end
	end
	for itemID, n in pairs(Made(unrouted)) do
		local need = out[itemID]
		if need then out[itemID] = need - n > 0 and need - n or nil end
	end
	return out
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE" }) do pcall(f.RegisterEvent, f, e) end
	f:SetScript("OnEvent", Queue.SkillMoved)
end
