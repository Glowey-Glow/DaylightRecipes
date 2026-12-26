-- Team C's helpers for the page tests (test_route_page, test_pages_worth): a doc that records what
-- a page draws (every line, row and button, as the player would read them, with each row's and
-- button's own click), a stand-in for Doc.lua's helpers, fixture route plans in RoutePlan.lua's
-- shape, and a stand-in ns.Route that hands them out and notes every call.
--   local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
--   PG.Doc(ns)                        ns.Doc's helpers (ItemName, RecipeName, tips, colors)
--   local d = PG.NewDoc()             a page; d.items: { kind, text, left, right, sub, ink... }, pickers too
--   d:Texts() / d:Find(left) / d:Button(text) / d:Has(text)
--   PG.Load(ns, "RoutePage.lua")      one of the plugin's files into ns
--   PG.Plan{ ... }, PG.Route(ns, plans)
-- luacheck: read globals ADDON_ROOT
local PG = {}
local ROOT = rawget(_G, "ADDON_ROOT") or "."

function PG.Load(ns, file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

-- What a string reads as on screen: color codes, textures and links out.
function PG.Plain(text)
	local s = tostring(text or "")
	s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1")
	return s
end

function PG.Doc(ns)
	local D = ns.Doc or {}
	ns.Doc = D
	D.Color = function() return 1, 1, 1 end
	D.SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end
	D.Hex = function() return "|cffffffff" end
	D.DiffColor = function() return 1, 1, 1 end
	D.ChanceColor = function() return 1, 1, 1 end
	D.Pct = function(v) return math.floor((v or 0) * 100 + 0.5) .. "%" end
	D.ItemTip = function(id) return function(tip) if tip.SetItemByID then tip:SetItemByID(id) end end end
	D.SpellTip = function() return function() end end
	D.Ago = function() return "2 days ago" end        -- (in a sentence)
	D.AgoLabel = function() return "2 Days Ago" end    -- (its Title Case twin, on a label)
	D.GlowStyle = function() return false end
	D.ItemName = function(itemID, d)
		local get = rawget(_G, "GetItemInfo")
		local name = get and get(itemID)
		if not name and d and d.Wait then d:Wait(itemID) end
		return name or ("Item " .. itemID), 1
	end
	D.RecipeName = function(spell) return ns.SpellName and ns.SpellName(spell) or ("Spell " .. spell) end
	return D
end

local Rec = {}
Rec.__index = Rec

function PG.NewDoc()
	return setmetatable({ items = {}, waits = {}, state = {}, y = 0, width = 420, pad = 14 }, Rec)
end
function Rec:Begin() self.items = {} end
function Rec.Finish() end
function Rec.Gap() end
function Rec:Rule(indent) self.items[#self.items + 1] = { kind = "rule", indent = indent } end
function Rec.Top() end
function Rec:Wait(id) self.waits[id] = true end
function Rec:Waiting(id) return self.waits[id] == true end
function Rec:Line(text, size, ink, indent)
	local e = { kind = "line", text = PG.Plain(text), size = size, ink = ink, indent = indent }
	self.items[#self.items + 1] = e
	return { SetTextColor = function() end }
end
function Rec:Heading(text)
	self.items[#self.items + 1] = { kind = "heading", text = PG.Plain(text) }
end
function Rec:Row(o)
	local e = { kind = "row", left = PG.Plain(o.left), right = o.right and PG.Plain(o.right) or nil, sub = o.sub and PG.Plain(o.sub) or nil,
		leftInk = o.leftInk, rightInk = o.rightInk, subInk = o.subInk, onClick = o.onClick, marked = o.marked, indent = o.indent,
		secure = o.secure, tip = o.tip }
	self.items[#self.items + 1] = e
	return { right = { SetTextColor = function() end } }
end
-- Doc.lua's D:Fold, as it decides: open from d.state.fold[key], else o.open; the title row with Hide,
-- or folded its count (else Show); a press flips it (the page is drawn again by the caller).
function Rec:Fold(o)
	local st = self.state
	st.fold = st.fold or {}
	local open = st.fold[o.key]
	if open == nil then open = o.open == true end
	local right = "Hide"
	if not open then
		local count = o.count
		if type(count) == "function" then count = count() end
		right = (type(count) == "string" and count ~= "") and count or "Show"
	end
	self.items[#self.items + 1] = { kind = "fold", key = o.key, left = PG.Plain(o.title), right = right, open = open, tip = o.tip,
		onClick = function() st.fold[o.key] = not open end }
	return open
end
function Rec:Buttons(list)
	for _, spec in ipairs(list) do
		self.items[#self.items + 1] = { kind = "button", text = PG.Plain(spec.text), onClick = spec.onClick, off = spec.off,
			secure = spec.secure }
	end
end
function Rec.Bar() end
-- Each picker as Doc.lua's D:Pickers shows it: its label, text (the button's words, values[current]) and what its menu
-- offers (keys, values, onPick(key)).
function Rec:Pickers(list, indent)
	for _, spec in ipairs(list) do
		self.items[#self.items + 1] = { kind = "picker", label = PG.Plain(spec.label), text = PG.Plain(spec.values[spec.current]),
			keys = spec.keys, values = spec.values, current = spec.current, onPick = spec.onPick, indent = indent }
	end
end
-- Every text on the page, in order.
function Rec:Texts()
	local out = {}
	for _, e in ipairs(self.items) do
		for _, k in ipairs({ "text", "left", "right", "sub" }) do
			if e[k] and e[k] ~= "" then out[#out + 1] = e[k] end
		end
	end
	return out
end
function Rec:Has(text)
	for _, t in ipairs(self:Texts()) do
		if t:find(text, 1, true) then return true end
	end
	return false
end
-- The first row whose left text is (or starts with) `left`.
function Rec:Find(left, prefix)
	for _, e in ipairs(self.items) do
		if e.kind == "row" and (e.left == left or (prefix and e.left:sub(1, #left) == left)) then return e end
	end
end
function Rec:Line1(text)
	for _, e in ipairs(self.items) do
		if e.kind == "line" and e.text:find(text, 1, true) then return e end
	end
end
function Rec:Button(text)
	for _, e in ipairs(self.items) do
		if e.kind == "button" and e.text == text then return e end
	end
end
-- A button's press, as the player's (Click on the Doc's button runs spec.onClick).
function Rec:Click(text)
	local b = self:Button(text)
	assert(b, "no button " .. text)
	b.onClick()
end

-- ---------------------------------------------------------------------------------------------
-- Fixture plans (RoutePlan.lua's shape)
-- ---------------------------------------------------------------------------------------------

-- A Tailoring plan at 150/150: a step (Heavy Armor Kit style) needing a trainer, its rank gate and
-- two later steps, all priced unless the opts say otherwise.
--   o.unpriced: an item the first step can't price; o.old: one over three days old
--   o.exact: costs exact; o.sure: every point orange; o.better: the cheaper route's saving
--   o.limited: the first step's pattern is limited, with an "or" recipe; o.gather: Gather It Yourself
function PG.Plan(o)
	o = o or {}
	local per = { mats = { { 4306, 3 }, { 2321, 1 } }, cost = 4500, exact = o.exact == true, unpriced = {}, old = {},
		grade = o.exact and "exact" or "fresh" }
	local all = { cost = 54000, exact = o.exact == true, toBuy = 40000, need = { [4306] = 36, [2321] = 12 },
		have = { [4306] = 8, [2321] = 0 }, gather = {} }
	if o.unpriced then
		per.unpriced = { o.unpriced }
		per.mats[#per.mats + 1] = { o.unpriced, 2 }
		all.need[o.unpriced] = 24
		all.have[o.unpriced] = 0
		per.exact, all.exact = false, false
	end
	if o.old then
		per.old = { o.old }
		per.mats[#per.mats + 1] = { o.old, 1 }
		all.need[o.old] = 12
		all.have[o.old] = 0
		per.exact, all.exact = false, false
	end
	if o.gather then all.gather = { [4306] = 28 } end
	local first = { spell = 3839, from = 150, to = 165, crafts = 12, sure = o.sure == true, perCraft = per, all = all,
		perPoint = 3600, learn = { how = "trainer", fee = 5500, npcs = { 3004 } },
		gate = { rank = { name = "Expert", fee = 10000, npcs = { 3004 }, kind = "trainer", cap = 150, skill = 125, level = 20 } },
		limited = o.limited or nil, ors = o.limited and { 8762 } or nil }
	local second = { spell = 8762, from = 165, to = 190, crafts = 30, perCraft = { mats = { { 4306, 2 } }, cost = 2800,
		exact = o.exact == true, unpriced = {}, old = {} }, all = { cost = 84000, exact = o.exact == true, toBuy = 84000,
		need = { [4306] = 60 }, have = {}, gather = {} }, perPoint = 3360 }
	local gap = { from = 190, to = 300, crafts = 0, gap = true }
	local total = { cost = 138000, training = 15500, unpriced = o.unpriced and 1 or 0, old = o.old and 1 or 0,
		exact = o.exact == true, toSkill = 190, toBuy = 124000, unpricedItems = o.unpriced and { o.unpriced } or {},
		oldItems = o.old and { o.old } or {} }
	return { line = 197, skill = 150, cap = o.cap or 150, target = 190, mode = o.gather and "gather" or "buy", solvedAt = 1,
		steps = { first, second, gap }, visits = {},
		ranks = { { rank = { name = "Expert", kind = "trainer", fee = 10000, skill = 125, cap = 150, level = 20 }, before = 1, at = 150 } },
		total = total, better = o.better and { saves = o.better } or nil }
end

-- ns.Route handing out `plans` (line -> plan, or { nil, why }); every call noted in R.calls.
function PG.Route(ns, plans)
	local R = { calls = {} }
	local function note(...) R.calls[#R.calls + 1] = { ... } end
	function R.Get(line)
		local p = plans[line]
		if type(p) == "table" and p.why then return nil, p.why end
		return p, p and nil or "nodata"
	end
	function R.Step(line)
		local p = plans[line]
		for _, st in ipairs(p and p.steps or {}) do
			if st.spell and st.to > p.skill then return st end
		end
	end
	function R.All()
		local out = {}
		for line, p in pairs(plans) do
			if p.steps then out[#out + 1] = { line = line, skill = p.skill, step = R.Step(line) } end
		end
		table.sort(out, function(a, b) return a.line < b.line end)
		return out
	end
	function R.QueueStep(line) note("QueueStep", line) return 1 end
	function R.Queue(line, to) note("Queue", line, to) return 1 end
	function R.Switch(line) note("Switch", line) return true end
	function R.SetSpec(line, group, spell) note("SetSpec", line, group, spell) end
	R.specs = {}
	function R.Specs(line) return R.specs[line] or {} end
	-- (The sellers' choice, pattern item -> "cheapest" | "nearest": RoutePlan.lua's own is tested over the real planner.)
	R.picks = {}
	function R.SellerPick(item) return R.picks[item] end
	function R.SetSellerPick(item, pick) note("SetSellerPick", item, pick) R.picks[item] = pick end
	ns.Route = R
	return R
end

return PG
