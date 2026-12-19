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
local _, ns = ...
if not ns.ok then return end

local Queue = {}
ns.Queue = Queue

local Trim
local dirty = false   -- a skill may have moved: route entries are trimmed before the next read

local function List()
	local c = ns.Store and ns.Store.Char()
	if not c then return nil end
	c.queue = type(c.queue) == "table" and c.queue or {}
	if dirty then
		dirty = false
		Trim(c.queue)
	end
	return c.queue
end

local function Changed()
	if ns.Changed then ns.Changed() end
	if ns.Shop then ns.Shop.Refresh() end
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
function Queue.Add(spell, count, tag)
	local q = List()
	if not q or type(spell) ~= "number" then return end
	count = math.max(1, math.floor(tonumber(count) or 1))
	local route = type(tag) == "table" and type(tag.route) == "table" and tag.route or nil
	for _, e in ipairs(q) do
		local same = (route and type(e.route) == "table" and SameStep(e.route, route)) or (not route and not e.route)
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

-- Trims the route's entries now (Queue.Trim), and tells the window and strips when one changed.
function Queue.Trim()
	local c = ns.Store and ns.Store.Char()
	if not c or type(c.queue) ~= "table" then return false end
	dirty = false
	local gone = Trim(c.queue)
	if gone and ns.Shop then ns.Shop.Refresh() end
	return gone
end

-- A skill may have moved: the next read of the queue trims the route's entries first (a flag only:
-- the game's list updates on every bag change too).
function Queue.SkillMoved() dirty = true end

-- The parts queued for a route step's entry `e` (Queue.SetParts) leave with it. Only its own: not another
-- step's of the same recipe, nor its Make n More crafts' (theirs have a till), nor the player's entries.
local function DropParts(q, e)
	local step = type(e.route) == "table" and e.route or nil
	if not step or step.part then return end
	for i = #q, 1, -1 do
		local r = type(q[i].route) == "table" and q[i].route or nil
		if r and r.part == e.spell and (r.line or q[i].line) == (step.line or e.line) and r.to == step.to
			and (r.till ~= nil) == (step.more and true or false) then
			table.remove(q, i)
		end
	end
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
-- recipe's first), gone at none.
function Queue.Made(spell, entry)
	local q = List()
	local e = q and Queue.Entry(spell, entry)
	if not e then return end
	e.count = e.count - 1
	if e.count <= 0 then table.remove(q, Queue.Place(e)) end
	Changed()
end

-- The first entry of the open profession (your own): the entry and its place, or nil.
function Queue.NextHere()
	local open = OpenLine()
	if not open then return nil end
	for i, e in ipairs(Queue.List()) do
		if LineOf(e) == open then return e, i end
	end
end

-- What the queue's own crafts make (itemID -> count, at the least a craft makes): a bolt queued
-- before the shirt that uses it covers the shirt's bolts, so they aren't to buy as well (Profit's
-- plan queues what it makes on the way first).
local function Made()
	local made = {}
	for _, e in ipairs(Queue.List()) do
		local itemID, each
		if Kept(e) and ns.Calc.Output then itemID, each = ns.Calc.Output(e.spell) end
		if itemID then
			local lo = math.floor(each or 1)
			made[itemID] = (made[itemID] or 0) + math.max(1, lo) * e.count
		end
	end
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
-- profession's entries (they are crafted by no one: nothing is bought for them).
function Queue.Needs()
	local out = {}
	for _, e in ipairs(Queue.List()) do
		for _, m in ipairs(Kept(e) and ns.Calc.Materials(e.spell) or {}) do
			out[m[1]] = (out[m[1]] or 0) + m[2] * e.count
		end
	end
	for itemID, n in pairs(Made()) do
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
