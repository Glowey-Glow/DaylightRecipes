-- The crafting queue: recipes to make and how many, kept per character (any of its professions).
-- Added from the Recipes tab (and Glowey's Recipes: Profit's plan); "Craft next" in the Queue tab
-- makes the first one of the open profession. Every cast of a queued recipe takes one off it,
-- however it was started. What the queue needs is on the strips at vendors and the Auction House.
-- Its count is on the window's Queue tab ("Queue (3)") and, rolled up, on its craft bar.
-- The Route tab's Queue This Step and Queue to Skill N add entries tagged with the step
-- (`route = { line, to }`): once the skill reaches the step's end the entry goes, and the current
-- step's count follows the route (Queue.Trim). Entries the player added are never touched by that.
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

-- Whether two route tags are the same step: the same end, or skill ranges that overlap (the step
-- worked out again since it was queued: a new price or a cheaper route moved its end).
local function SameStep(a, b)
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
		route = route and { line = route.line or line, from = route.from, to = route.to } or nil }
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
		if r and skill and r.to and skill >= r.to then
			table.remove(q, i)
			gone = true
		elseif r and skill and ns.Route and ns.Route.Step then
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

function Queue.Remove(i)
	local q = List()
	if q and q[i] then
		table.remove(q, i)
		Changed()
	end
end

-- Moves an entry up (-1) or down (1).
function Queue.Move(i, by)
	local q = List()
	local j = i + by
	if not q or not q[i] or not q[j] then return end
	q[i], q[j] = q[j], q[i]
	Changed()
end

-- A profession unlearned: its recipes leave the queue.
function Queue.ForgetLine(line)
	local q = List()
	if not q or not line then return end
	local gone = false
	for i = #q, 1, -1 do
		if q[i].line == line then
			table.remove(q, i)
			gone = true
		end
	end
	if gone then Changed() end
end

function Queue.Clear()
	local q = List()
	if q and #q > 0 then
		wipe(q)
		Changed()
	end
end

-- One of a queued recipe made: one off its entry, gone at none.
function Queue.Made(spell)
	local q = List()
	if not q then return end
	for i, e in ipairs(q) do
		if e.spell == spell then
			e.count = e.count - 1
			if e.count <= 0 then table.remove(q, i) end
			Changed()
			return
		end
	end
end

-- The first entry of the open profession (your own): the entry and its place, or nil.
function Queue.NextHere()
	local S = ns.state
	if not S.line or S.linked then return nil end
	for i, e in ipairs(Queue.List()) do
		if e.line == S.line then return e, i end
	end
end

-- What the queue's own crafts make (itemID -> count, at the least a craft makes): a bolt queued
-- before the shirt that uses it covers the shirt's bolts, so they aren't to buy as well (Profit's
-- plan queues what it makes on the way first).
local function Made()
	local made = {}
	for _, e in ipairs(Queue.List()) do
		local itemID, each
		if ns.Calc.Output then itemID, each = ns.Calc.Output(e.spell) end
		if itemID then
			local lo = math.floor(each or 1)
			made[itemID] = (made[itemID] or 0) + math.max(1, lo) * e.count
		end
	end
	return made
end

-- What the queue takes, profession by profession: line -> { itemID -> count } (the profession of
-- each queued recipe; for the strips' profession tags, Shop.lua). Together they are Queue.Needs().
-- What the queue makes itself is taken off (Made), from the first lines that need it.
function Queue.NeedsByLine()
	local out = {}
	for _, e in ipairs(Queue.List()) do
		local data = ns.Recipes and ns.Recipes[e.spell]
		local line = data and data[1] or e.line
		if line then
			out[line] = out[line] or {}
			for _, m in ipairs(ns.Calc.Materials(e.spell)) do
				out[line][m[1]] = (out[line][m[1]] or 0) + m[2] * e.count
			end
		end
	end
	local made = Made()
	for _, items in pairs(out) do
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

-- What the whole queue takes: itemID -> count (less what it makes itself).
function Queue.Needs()
	local out = {}
	for _, e in ipairs(Queue.List()) do
		for _, m in ipairs(ns.Calc.Materials(e.spell)) do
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
