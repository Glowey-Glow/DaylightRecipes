-- Card Look (Preview), slice 3: the Standard pages against today's, from CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 4,
-- column Std. In each state today's page is drawn on mocks_page.lua's doc and the look's tabs on real ones (Doc.lua),
-- from the same plan, queue and prices. Then what today's page says must be on the look's tabs:
--   a row      its words and its amount together, on one row, card or figure
--   the rest   its line under it, headings, lines, folds, pickers, buttons (on or off alike)
--   a press    done once on each, in a world of its own: what reaches the route, the queue, the map or the settings is
--              the same
-- Everything is found by its words and by being pressed, never by a page's inner names. Folds are open on both sides
-- (S2 has them closed). Figures an item has only in the look, and the totals, are worked out by hand (S3 to S6).
--   S1 states  S2 folds closed  S3-S6 figures by hand  S7 a step picked  S8 presses  S9 the queue  S10 a removed material
--   S11 specialization  S12 every tab after every other  S13 Profit  S14 Profit's page not as expected (the plan's B5)
--   S15 the compact sizes: nothing past an edge, no text over 18  S16 a double click on a queue that moves
--   S17 the graph of a step's chances: dragged, by its buttons, another step, no chances known
-- A step that isn't picked: what stands in its way (how it is learned, a need, Not Available Now) is on its own card.
-- Not here: the window around the pages (test_look_shell), the pieces and the bars' heights (test_look_cards), the chance
-- of each point (test_look_routeview C2), Bold (test_look_bold, which has this file's world and states), how any of it
-- looks, and what only the game can show.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LINE, ALCHEMY = 197, 171
-- (S8 makes a world for every press: each file is read once and run anew for each, as mocks_page.lua's Load runs it.)
do
	local chunks = {}
	function PG.Load(ns, file)
		chunks[file] = chunks[file] or assert(loadfile(ADDON_ROOT .. "/" .. file))
		chunks[file]("DaylightRecipes", ns)
	end
end

-- ---- what mocks.lua hasn't -------------------------------------------------------------------------------------
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local SHIFT, CURSOR, DOWN = false, 0, false
function IsShiftKeyDown() return SHIFT end
function IsModifiedClick() return false end
function IsMouseButtonDown() return DOWN end
InputUtil = { GetCursorPosition = function() return CURSOR, 0 end }
-- The tooltip: whose it is and its lines.
local TIP = { lines = {} }
GameTooltip = setmetatable(TIP, { __index = function() return function() end end })
function TIP:SetOwner(o) self.owner, self.lines = o, {} end
function TIP:IsOwned(o) return rawget(self, "owner") == o end
function TIP:Hide() self.owner = nil end
function TIP:SetText(text) self.lines = { PG.Plain(text) } end
function TIP:AddLine(text) self.lines[#self.lines + 1] = PG.Plain(text) end
-- (Hiding a frame hides what is on it: every frame of it that was seen hears OnHide, as in the game and in test_look_cards. S17)
local function Hide(self)
	local list = self.shown and { self } or {}
	local function Below(o)
		for _, kid in ipairs(rawget(o, "kids") or {}) do
			if kid.shown then
				list[#list + 1] = kid
				Below(kid)
			end
		end
	end
	if self.shown and self:IsVisible() then Below(self) end
	rawset(self, "shown", false)
	for _, o in ipairs(list) do if o.scripts.OnHide then o.scripts.OnHide(o) end end
end
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		if k == "Hide" then return Hide end
		if k == "GetUnboundedStringWidth" then return function(self) return 6 * #PG.Plain(rawget(self, "textValue")) end end
		-- (A text's own height, where it was given one: S15.)
		if k == "SetFontHeight" then return function(self, px) rawset(self, "px", px) end end
		return base(t, k)
	end
end
-- (And the name of the size every other text was made with.)
local function Sized(ns)
	local Text = ns.API.Text
	ns.API.Text = function(parent, size, ...)
		local fs = Text(parent, size, ...)
		rawset(fs, "sizeName", size)
		return fs
	end
end

local function Nothing() end
-- What a press did, one entry a call.
local LOG = {}
local function Flat(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Flat(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function Log(...)
	local out = {}
	for i = 1, select("#", ...) do out[i] = Flat((select(i, ...))) end
	LOG[#LOG + 1] = table.concat(out, " ")
end
local function Logs(name, answer) return function(...) Log(name, ...) return answer end end

-- ---- a world: today's page and the look's on one plan ----------------------------------------------------------
local THREAD, CLOTH, VIAL, GEM, TOOL, PATTERN = 2320, 2589, 3371, 7777, 5956, 99001
local SHIRT, FLASK = 990001, 990002
local MATS = { [SHIRT] = { { THREAD, 2 }, { CLOTH, 3 }, { VIAL, 1 } }, [FLASK] = { { VIAL, 2 }, { GEM, 1 } } }
local CHANCE = { [3839] = { yellow = 155, grey = 185, ups = 1 }, [8762] = { yellow = 170, grey = 200, ups = 1 } }

-- What the pieces and the docs draw with, in a namespace that has GloweyLib's services.
local function Widgets(ns)
	ns.API.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	ns.API.Menu = function(_, keys, _, _, fn)
		Log("menu", keys)
		ns.menu = fn
	end
	ns.Pad.Into, ns.Pad.Skip = Nothing, Nothing
	ns.SecureOver = { Arm = function(b, fn) rawset(b, "armed", fn) end, Hide = Nothing, HideIn = Nothing, Place = Nothing }
end

local KNOWN = {}        -- the last world's known recipes

-- The look's two docs and its tabs, drawn as Modules/Look.lua's DrawPage does.
local function Tabs(w)
	local ns = w.ns
	w.frame = CreateFrame("Frame", nil, UIParent)
	w.bar = CreateFrame("Frame", nil, w.frame)
	w.left, w.right = ns.Doc.New(w.frame, { redraw = Nothing }), ns.Doc.New(w.frame, { redraw = Nothing })
	ns.Look = { WIDE = 760, LEFT = 400, RIGHT = 360, Memory = function() return w.memory end }
	ns.WinList = { DetailPage = function(d) d:Line("(the recipe's page)") end }
	-- (Every fold of a doc open, on today's doc and the look's alike.)
	function w.Open(d) d.state.fold = setmetatable({}, { __index = function() return true end }) end
	function w.Tab(tab)
		ns.Win.tab, w.tab = tab, tab
		local page = tab == "route" and ns.LookRoute or tab == "materials" and ns.LookMaterials or tab == "profit" and ns.LookProfit or ns.LookBook
		local cols = page.Columns(tab, false)
		local wide = cols > ns.Look.WIDE - 100
		local left, right = tab ~= "recipes" and w.left or nil, not wide and w.right or nil
		-- (w.force: both docs at that width instead. S15)
		w.left.fixed, w.right.fixed = w.force or cols, w.force or (wide and 360 or 760 - cols - 1)
		w.left.scroll:SetShown(left ~= nil)
		w.right.scroll:SetShown(right ~= nil)
		for _ = 1, 2 do
			if left then left:Begin() end
			if right then right:Begin() end
			page.Draw(left and ns.Cards.Fit(left), right and ns.Cards.Fit(right), w.ctx, false)
			if not (left and left:Redo()) then break end
		end
		if left then left:Finish() end
		if right then right:Finish() end
		-- (Beside another tab: its bar.)
		if tab ~= "profit" then ns.Cards.Bar(w.bar, w.ctx, false) end
	end
	w.ctx.redraw = function() if w.tab then w.Tab(w.tab) end end
end

-- o: plan (a plan, or { why = }), setup(w), closed (folds as they come), and what setup may set on w before a draw:
-- w.have[itemID] = { bags, bank, mail }, w.known[spell], w.R (the route), w.ns.
local function World(o)
	o = o or {}
	ALL, EVENTS = {}, {}
	SHIFT, CURSOR, DOWN = false, 0, false
	local ns = {}
	GAME.settings = { useAH = true, newLayout = true, cardLook = true, cardStyle = "standard", window = "recipes", routeGather = false }
	GAME.bags, GAME.vendorPrice, GAME.reagents, GAME.on = {}, {}, nil, {}
	Bootstrap(ns)
	Widgets(ns)
	local w = { ns = ns, plan = o.plan or PG.Plan(), have = {}, known = {}, memory = { from = "route" }, ctx = {} }
	KNOWN = w.known
	LoadGloweyLib(ns)
	for _, file in ipairs({ "Locales/Locales.lua", "Calc.lua", "Prices.lua", "Shop.lua" }) do PG.Load(ns, file) end
	AfterLoad(ns)
	ns.state = { mode = "win", line = LINE, skill = w.plan.skill or 150, max = 300, linked = false }
	ns.Get = function(key) return GAME.settings[key] end
	ns.Set = function(key, value)
		Log("set", key, value)
		GAME.settings[key] = value
		return true
	end
	ns.Changed = function() w.changed = (w.changed or 0) + 1 end
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	ns.Tips = { LineName = function(line) return line == LINE and "Tailoring" or line == ALCHEMY and "Alchemy" or "Blacksmithing" end }
	ns.Recipes = { [SHIRT] = { LINE }, [FLASK] = { ALCHEMY } }
	ns.Win, ns.CostItems, ns.FocusNames, ns.Ask = {}, {}, { [7] = "Loom" }, Nothing
	ns.Window = { SetTab = Logs("tab"), OpenProfession = Logs("open"), DetailTop = Nothing,
		OpenAttrs = function(line) return { type = "spell", spell = line } end }
	local Calc = ns.Calc
	Calc.Materials = function(spell) return MATS[spell] or {} end
	Calc.Output = Nothing
	Calc.VendorStock = function(id) return id == VIAL and 5 or nil end
	Calc.PriceInfo = function() return { price = 100, age = w.age or 3600, grade = "fresh" } end
	Calc.PlanCost = function() return nil, false, "none" end
	Calc.Thresholds = function(spell)
		local r = CHANCE[spell]
		return r and { r.yellow - 10, r.yellow, (r.yellow + r.grey) / 2, r.grey } or nil
	end
	ns.Where = {
		-- (Two sellers in two places, so a Go to the wrong one shows.)
		Npc = function(id)
			if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end
			if id == 3005 then return "Una", { zone = "Orgrimmar", mapID = 1454, x = 60, y = 50 } end
		end,
		Go = function(name, place) Log("go", name, place.zone) return true end,
		KnownSet = function() return w.known end, Required = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end,
	}
	w.char = { prof = {}, known = {}, removed = {}, queue = {} }
	ns.Store.Char = function() return w.char end
	ns.Store.Count = function(id)
		local h = w.have[id] or {}
		local bags, bank, mail = h.bags or 0, h.bank or 0, h.mail or 0
		return { bags = bags, bank = bank, mail = mail, mine = bags + bank + mail, alts = {}, altTotal = 0 }
	end
	ns.Store.BankOpen = function() return w.bankOpen == true end
	ns.Store.Fetch = Logs("fetch")
	ns.Prices.Mogul, ns.Prices.Checking, ns.Prices.LastScan = function() return false end, Nothing, Nothing
	ns.Prices.CanCheck = function() return w.ahOpen == true end
	ns.Prices.Check = function(ids)
		local set = {}
		for _, id in ipairs(ids) do set[id] = true end
		Log("check", set)
		return true
	end
	ns.Prices.ScanState, ns.Prices.Scan = function() return "ready", "Scan Auction House Prices" end, Logs("scan")
	ns.Craft = { Count = function() return w.can or 0 end, Making = Nothing, Will = function(_, n) return math.min(n, w.can or 0) end,
		Make = function(spell, n) Log("make", spell, n) end }
	w.ctx.pick, w.ctx.pickMissing, w.ctx.make = function(spell) Log("pick", spell) end, function(spell) Log("missing", spell) end, true
	Sized(ns)
	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "RouteGuide.lua")
	w.plans = { [LINE] = w.plan }
	w.R = PG.Route(ns, w.plans)
	w.R.Kept = function(line)
		return line == LINE and w.plan.steps and { plan = w.plan, ctx = { guide = { recipes = CHANCE } } } or nil
	end
	for _, file in ipairs({ "Queue.lua", "WindowPreview.lua", "Pages.lua", "RoutePage.lua", "Modules/Cards.lua", "Modules/LookViews.lua",
		"Modules/LookRoute.lua", "Modules/LookMaterials.lua", "Modules/LookBook.lua", "Modules/LookProfit.lua" }) do PG.Load(ns, file) end
	GAME.db.prices["Realm-A"] = { items = { [CLOTH] = { p = 30, t = GAME.clock, q = 50 }, [VIAL] = { p = 9, t = GAME.clock, q = 50 } } }
	GAME.vendorPrice = { [THREAD] = 10, [VIAL] = 4 }
	Calc.Forget()
	Tabs(w)
	if not o.closed then
		w.Open(w.left)
		w.Open(w.right)
	end
	if o.setup then o.setup(w) end
	-- Today's page of a tab (the Route tab's has the look's Route, Materials of the route and Specialization).
	function w.Today(tab)
		local d = PG.NewDoc()
		if not o.closed then w.Open(d) end
		local ctx = { redraw = Nothing, pick = w.ctx.pick, pickMissing = w.ctx.pickMissing, make = true }
		if tab == "queue" then ns.Pages.Queue(d, ctx) else ns.RoutePage.Draw(d, ctx, LINE) end
		return d
	end
	LOG = {}
	return w
end

-- ---- reading the look --------------------------------------------------------------------------------------------
local function Under(o, top)
	while o do
		if o == top then return true end
		o = rawget(o, "parent")
	end
	return false
end
-- What is on show, frame by frame: { frame, texts = { ... } }, frames in the order they were made.
local function Frames(w, list)
	local out, at = list or {}, {}
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and Under(o, w.frame) and not Under(o, w.bar) then
			-- (A line broken before an amount reads as one: "Estimate:" and its amount on the next. Where it may break: test_look_cards.)
			local text = (PG.Plain(rawget(o, "textValue")):gsub("\n", " "))
			if text ~= "" then
				local e = at[o.parent]
				if not e then
					e = { frame = o.parent, texts = {}, off = o.parent.enabled == false }
					at[o.parent] = e
					out[#out + 1] = e
				end
				e.texts[#e.texts + 1] = text
			end
		end
	end
	return out
end
-- Several tabs, drawn one after the other.
local function Read(w, tabs)
	local out = {}
	for _, tab in ipairs(tabs) do
		w.Tab(tab)
		Frames(w, out)
	end
	return out
end
-- `text` in t as whole words and numbers ("40c" is not in "140c").
local function In(t, text)
	text = text:gsub("\n", " ")
	local at = 1
	while true do
		local a, b = t:find(text, at, true)
		if not a then return false end
		local before, after = a > 1 and t:sub(a - 1, a - 1) or "", t:sub(b + 1, b + 1)
		if not (before:find("%w") and text:find("^%w")) and not (after:find("%w") and text:find("%w$")) then return true end
		at = a + 1
	end
end
local function Holds(e, text)
	for _, t in ipairs(e.texts) do if In(t, text) then return true end end
	return false
end
-- The first frame that holds all of `texts`.
local function Together(seen, texts)
	for _, e in ipairs(seen) do
		local all = true
		for _, text in ipairs(texts) do all = all and Holds(e, text) end
		if all then return e end
	end
end
local function Split(text)
	local out = {}
	for part in (text .. " · "):gmatch("(.-) · ") do if part ~= "" then out[#out + 1] = part end end
	return out
end
local function All(seen)
	local out = {}
	for _, e in ipairs(seen) do for _, t in ipairs(e.texts) do out[#out + 1] = t end end
	table.sort(out)
	return table.concat(out, "\n")
end

-- ---- today's page against it -------------------------------------------------------------------------------------
-- Today's words the plan has under another name, and headings of lists that are cards now.
local SAME = { ["A Cheaper Route Saves"] = "Cheaper Route Saves", ["Total Materials"] = "Materials Needed",
	["Short of materials for the next one: see below."] = "Materials Needed" }
local GONE = { ["Steps"] = true, ["Across the Route"] = true, ["No Switch Applied"] = true }

-- What hovering a frame says.
local function Tip(b)
	TIP.lines = {}
	if b.scripts.OnEnter then b.scripts.OnEnter(b) end
	local lines = TIP.lines
	if b.scripts.OnLeave then b.scripts.OnLeave(b) end
	TIP.lines = {}
	return lines
end
-- What today's row of a step that isn't picked says of how it is had, on the step's own card on the path or in its tooltip: how it
-- is learned, a need, Not Available Now. (Today's word -> the card's; its other words are on the right once it is picked.)
local HAD = { ["Learn at Trainer"] = "Learn at Trainer", ["Buy Pattern"] = "Pattern", ["Learn Pattern"] = "Pattern", ["Quest"] = "Quest",
	["Not Available Now"] = "Not Available Now" }
local function LaterStep(e, seen, what)
	local range, name = e.left:match("^(%d+%-%d+)  (.+)$")
	local card = Together(seen, { name, range })
	local learned = KNOWN[tonumber(name:match("^Spell (%d+)$"))]
	for _, part in ipairs(card and Split(e.sub) or {}) do
		-- (A station, "Needs Loom", is the page's More: not a need of the step's own. How a recipe already learned was
		-- learned is not on the card: test_look_routeview C1.7.)
		local want = HAD[part] or (part:find("^Needs ") and part ~= "Needs Loom" and part) or nil
		if learned and part ~= "Not Available Now" and HAD[part] then want = nil end
		if want then
			T.ok(Holds(card, want) or Together({ { texts = Tip(card.frame) } }, { want }), what .. ": on the card of " .. name .. ", " .. range .. ": " .. part)
		end
	end
	-- (What its amount is, beside the amount on the card: the whole word, "Known Cost" isn't "Known Cost Estimate". With no
	-- amount: No Price Yet.)
	for _, part in ipairs(Split(e.sub)) do
		if part == "Cost Estimate" or part:find("^Known Cost") then
			local want, said = e.right and part or "No Price Yet", false
			for _, s in ipairs(seen) do
				if Holds(s, name) and Holds(s, range) and (not e.right or Holds(s, e.right)) then
					for _, t in ipairs(s.texts) do for _, word in ipairs(Split(t)) do said = said or word == want end end
				end
			end
			T.ok(said, what .. ": on the card of " .. name .. ", " .. range .. ", with its amount: " .. want)
		end
	end
end

local function Compare(d, seen, what)
	local function Need(texts, of)
		T.ok(Together(seen, texts), what .. ": " .. of .. ": not found together: " .. table.concat(texts, " | "))
	end
	local function Each(text, of)
		for _, part in ipairs(Split(SAME[text] or text)) do if not GONE[part] then Need({ part }, of) end end
	end
	-- (The picked step's row says in short what the look has as rows of their own, and names a way of learning the pattern
	-- in the bags hasn't any more. "Known Cost" with no amount beside it is a step without a price.)
	local function Step(e)
		for _, part in ipairs(Split(e.sub)) do
			local other = part:match("^Or Craft: (.+)$")
			if not Together(seen, { part }) then
				if other then
					Need({ "Or Craft Instead" }, "a step")
					Need({ other }, "a step")
				elseif part == "Buy Pattern" then
					Need({ "Learn Pattern" }, "a step")
				elseif part:find("^Known Cost") and not e.right then
					Need({ "No Price Yet" }, "a step")
				else
					Need({ part }, "a step")
				end
			end
		end
	end
	local rows = 0
	for _, e in ipairs(d.items) do
		-- (The chances skill by skill are the graph's columns: their heading alone is asked here.)
		if e.kind == "row" and not GONE[e.left] and not e.left:find("^Skill %d") then
			rows = rows + 1
			local range, name = e.left:match("^(%d+%-%d+)  (.+)$")
			local entry, n = e.left:match("^(.+) x (%d+)$")
			local want = range and { range, name } or entry and { entry, "x " .. n } or Split(SAME[e.left] or e.left)
			if e.right and e.right ~= "" then want[#want + 1] = e.right end
			Need(want, "a row")
			-- (A step's other words are on the right once it is picked.)
			if e.sub and range then
				if e.marked then Step(e) else LaterStep(e, seen, what) end
			elseif e.sub then
				Each(e.sub, "under " .. e.left)
			end
		elseif e.kind == "line" then
			Each(e.text, "a line")
		elseif e.kind == "heading" then
			Each(e.text, "a heading")
		elseif e.kind == "fold" then
			Each(e.left, "a fold")
		elseif e.kind == "picker" then
			Need({ e.label }, "a picker")
			Need({ e.text }, "its choice")
		elseif e.kind == "button" then
			local found = false
			for _, s in ipairs(seen) do
				if s.texts[1] == e.text and rawget(s.frame, "FitWidth") and s.off == (e.off == true) then found = true end
			end
			T.ok(found, what .. ": a button" .. (e.off and ", off" or "") .. ": " .. e.text)
		end
	end
	return rows
end
-- The items of today's page `d` that `was`, the same page before a press, hasn't: what the press alone brought.
local function Brought(was, d)
	local function Key(e)
		local out = {}
		for i, k in ipairs({ "kind", "text", "left", "right", "sub", "label", "off", "marked" }) do out[i] = tostring(e[k]) end
		return table.concat(out, "|")
	end
	local n, out = {}, {}
	for _, e in ipairs(was.items) do n[Key(e)] = (n[Key(e)] or 0) + 1 end
	for _, e in ipairs(d.items) do
		local k = Key(e)
		if (n[k] or 0) > 0 then
			n[k] = n[k] - 1
		elseif e.kind ~= "row" or e.marked or not e.left:find("^%d+%-%d+  ") then
			-- (The row of the step picked before, its mark gone, isn't news.)
			out[#out + 1] = e
		end
	end
	return { items = out }
end
-- Never 0 for an amount that isn't known.
local function NoZero(seen, what)
	for _, e in ipairs(seen) do T.ok(not Holds(e, "0c"), what .. ": an amount of 0: " .. table.concat(e.texts, " | ")) end
end

-- ---- the states ---------------------------------------------------------------------------------------------------
-- A plan with where each bought unit comes from. By hand: 28 of 4306 at 1000 and 12 of 2321 at 1000 are step 1's 40000,
-- 60 of 4306 at 1400 step 2's 84000: 124000, its own Still to Buy. 2321 is the Auction House's.
local function Priced(both)
	local plan = PG.Plan()
	local a, b, total = plan.steps[1], plan.steps[2], plan.total
	a.all.src = { [4306] = both and { vendor = 5, ah = 23 } or { vendor = 28 }, [2321] = { ah = 12 } }
	a.all.buyOf, a.all.buyAH = { [4306] = 28000, [2321] = 12000 }, { [2321] = true, [4306] = both or nil }
	a.all.buyAHUnits = { [2321] = 12, [4306] = both and 23 or 0 }   -- (0: all a vendor's, as RoutePlan's Spend writes it)
	a.all.costOf, a.all.costAH = { [4306] = 42000, [2321] = 12000 }, { [2321] = true }
	b.all.src, b.all.buyOf, b.all.costOf = { [4306] = { vendor = 60 } }, { [4306] = 84000 }, { [4306] = 84000 }
	a.perCraft.ah, a.all.ah, a.all.toBuyAH, total.ah, total.toBuyAH = true, true, true, true, true
	return plan
end
local function Pattern(change)
	local plan = PG.Plan()
	plan.steps[1].learn, plan.steps[1].gate = { how = "vendor", item = PATTERN, fee = 700, npcs = { 3004 } }, nil
	plan.ranks, plan.total.training, plan.total.patterns = {}, 0, 700
	if change then change(plan) end
	return plan
end
local function Unpriced()
	local plan = PG.Plan()
	for i = 1, 2 do
		local st = plan.steps[i]
		st.perCraft.cost, st.all.cost, st.all.toBuy, st.perPoint = 0, 0, 0, nil
		st.perCraft.unpriced = i == 1 and { 4306, 2321 } or { 4306 }
	end
	local t = plan.total
	t.cost, t.toBuy, t.unpriced, t.unpricedItems = 0, 0, 2, { 4306, 2321 }
	return plan
end
-- Step 2 alone from the Auction House: 60 of 4470 at 1400, its 84000. Step 1 is all a vendor's.
local function LaterAH()
	local plan = PG.Plan()
	local a, b, total = plan.steps[1].all, plan.steps[2].all, plan.total
	a.src, a.buyOf, a.costOf = { [4306] = { vendor = 28 }, [2321] = { vendor = 12 } }, { [4306] = 28000, [2321] = 12000 }, { [4306] = 42000, [2321] = 12000 }
	plan.steps[2].perCraft.mats, b.need = { { 4470, 2 } }, { [4470] = 60 }
	b.src, b.buyOf, b.costOf = { [4470] = { ah = 60 } }, { [4470] = 84000 }, { [4470] = 84000 }
	b.buyAH, b.buyAHUnits, b.costAH = { [4470] = true }, { [4470] = 60 }, { [4470] = true }
	plan.steps[2].perCraft.ah, b.ah, b.toBuyAH, total.ah, total.toBuyAH = true, true, true, true, true
	return plan
end
-- Step 2 alone with a material that has no price: its 84000 are a known part.
local function LaterKnown()
	local plan = PG.Plan()
	local b = plan.steps[2]
	b.perCraft.mats[2], b.perCraft.unpriced, b.all.need[999] = { 999, 1 }, { 999 }, 30
	plan.total.unpriced, plan.total.unpricedItems = 1, { 999 }
	return plan
end

-- name, words that show today's page is in that state, what World takes.
local STATES = {
	{ "first step, learn at a trainer, rank due", "Learn at Trainer", function() return {} end },
	{ "middle", "Step 2 of 2", function()
		local plan = PG.Plan()
		plan.skill = 170
		plan.ranks = {}
		return { plan = plan, setup = function(w) w.known[3839] = true end }
	end },
	{ "last step, a rank after it", "Train Artisan", function()
		local plan = PG.Plan()
		plan.skill, plan.steps[3] = 170, nil
		plan.ranks = { { rank = { name = "Artisan", kind = "trainer", fee = 25000, skill = 190, cap = 190, level = 35, npcs = { 3004 } }, before = 3, at = 190 } }
		return { plan = plan, setup = function(w) w.known[3839] = true end }
	end },
	{ "a gap, recipes that still give skill", "Known Recipes Still Giving Skill", function()
		local plan = PG.Plan()
		plan.skill, plan.steps, plan.ranks = 190, { plan.steps[3] }, {}
		plan.fallbacks = { { spell = 8762, chance = 0.5, can = 3 } }
		return { plan = plan }
	end },
	{ "every step done", "No steps left.", function()
		local plan = PG.Plan()
		plan.skill, plan.steps[3], plan.ranks = 190, nil, {}
		return { plan = plan, setup = function(w) w.known[3839], w.known[8762] = true, true end }
	end },
	{ "buy and learn a pattern", "Buy Pattern", function() return { plan = Pattern() } end },
	{ "a pattern with no price", "No Price: Item 99001", function()
		return { plan = Pattern(function(p) p.steps[1].learn.fee, p.total.patterns = nil, 0 end) }
	end },
	{ "the pattern in the bags", "Learn Pattern", function() return { plan = Pattern(), setup = function(w) w.have[PATTERN] = { bags = 1 } end } end },
	{ "the pattern in the bank", "Take Pattern", function() return { plan = Pattern(), setup = function(w) w.have[PATTERN] = { bank = 1 } end } end },
	{ "the pattern in the bank, the bank open", "Take Pattern", function()
		return { plan = Pattern(), setup = function(w) w.have[PATTERN], w.bankOpen = { bank = 1 }, true end }
	end },
	{ "a quest", "Quest First", function()
		local plan = PG.Plan()
		plan.steps[1].learn = { how = "quest", npcs = { 3004 } }
		local rank = { name = "Expert", kind = "quest", quest = 6610, questName = "Clamlette Surprise", skill = 125, cap = 150, level = 20, npcs = { 3004 } }
		plan.steps[1].gate.rank, plan.ranks[1].rank = rank, rank
		plan.bring = { [plan.ranks[1]] = { { item = 12207, have = 2, need = 12, cost = 900, ah = true } } }
		return { plan = plan }
	end },
	{ "a tool to buy", "Buy Item 5956", function()
		local plan = PG.Plan()
		plan.steps[1].tools = { { item = TOOL, kind = "buy", price = 1800, npcs = { 3004 } } }
		return { plan = plan }
	end },
	{ "two sellers, a Go for each", "Una, Orgrimmar", function()
		local plan = PG.Plan()
		plan.steps[1].tools = { { item = TOOL, kind = "buy", price = 1800, npcs = { 3005 } } }
		return { plan = plan }
	end },
	{ "a later step: a pattern, a need, not to be had now", "Not Available Now", function()
		local plan = PG.Plan()
		local b = plan.steps[2]
		b.learn, b.gapfill = { how = "vendor", item = PATTERN, fee = 700, npcs = { 3005 } }, true
		b.needs = { text = "Needs Herbalism 150", items = { { item = 4306, text = "Needs Herbalism 150" } } }
		plan.total.patterns = 700
		return { plan = plan }
	end },
	{ "a later step from a quest", "Quest", function()
		local plan = PG.Plan()
		plan.steps[2].learn = { how = "quest", npcs = { 3005 } }
		return { plan = plan }
	end },
	{ "a later step from the Auction House", "Cost Estimate", function() return { plan = LaterAH() } end },
	{ "a later step, a part of its price known", "Known Cost", function() return { plan = LaterKnown() } end },
	{ "a tool to make first", "Make Item 6218 First", function()
		local plan = PG.Plan()
		plan.steps[1].tools = { { item = 6218, kind = "make", spell = 7421, learn = { how = "trainer", fee = 100, npcs = { 3004 } }, mats = { { 4470, 1 } } } }
		return { plan = plan }
	end },
	{ "bank and mailbox", "Go to Mailbox", function()
		return { setup = function(w) w.have[4306], w.have[2321] = { bags = 8, bank = 10 }, { mail = 5 } end }
	end },
	{ "Gather It Yourself, a part to make", "Still to Make", function()
		local plan = PG.Plan({ gather = true })
		plan.toMake = { { item = 2997, spell = 2964, count = 5, dearer = true, buy = 300, make = 400, learn = { how = "trainer" } } }
		return { plan = plan, setup = function(w)
			GAME.settings.routeGather = true
			w.ns.Can = { PartBuy = Nothing, SetPartBuy = Logs("part"), BuyInstead = Nothing, SetBuyInstead = Logs("instead") }
		end }
	end },
	{ "a material that can't be gathered", "Can't Be Gathered", function()
		local plan = PG.Plan({ gather = true })
		plan.steps[1].needs = { text = "Needs Herbalism 150", items = { { item = 4306, text = "Needs Herbalism 150" } } }
		return { plan = plan, setup = function(w)
			GAME.settings.routeGather = true
			w.ns.Can = { PartBuy = Nothing, SetPartBuy = Logs("part"), BuyInstead = Nothing, SetBuyInstead = Logs("instead") }
		end }
	end },
	{ "Gather all with Fishing?", "Gather all with Fishing?", function()
		return { setup = function(w) w.R.AskFishing, w.R.SetFishingRoute = function() return true end, Logs("fishing") end }
	end },
	{ "no prices", "No Price Yet", function() return { plan = Unpriced() } end },
	{ "some prices", "Known Purchase Cost", function() return { plan = PG.Plan({ unpriced = 999 }) } end },
	{ "a price over three days old", "Prices Over 3 Days Old", function() return { plan = PG.Plan({ old = 998 }) } end },
	{ "Auction House prices, two days old", "Prices 2 Days Old", function()
		return { plan = Priced(), setup = function(w) w.age = 2 * 86400 + 5 end }
	end },
	{ "Check Prices", "Check Prices", function() return { plan = Priced(), setup = function(w) w.ahOpen = true end } end },
	{ "one item from a vendor and the Auction House", "Vendor Has 5", function()
		return { plan = Priced(true), setup = function(w) w.ns.Can = { Stock = function(id) if id == 4306 then return 5 end end } end }
	end },
	{ "limited stock", "Limited Stock", function() return { plan = PG.Plan({ limited = true }) } end },
	{ "a cheaper route", "Cheaper Route Saves", function() return { plan = PG.Plan({ better = 1200 }) } end },
	{ "patterns only the Auction House has", "AH Patterns Save (Estimate)", function()
		local plan = PG.Plan()
		plan.offer = { saves = 2300, price = 5100, spells = { 8762 } }
		return { plan = plan }
	end },
	{ "the cap past the step", "Queue to Skill 225", function() return { plan = PG.Plan({ cap = 225 }) } end },
	{ "kept, more made, a loom, every point sure", "Make 4 More", function()
		local plan = PG.Plan({ sure = true })
		local a = plan.steps[1]
		a.station, a.ups, a.keep, a.makeMore = 7, 9, { count = 6, spells = { 8762 } }, { crafts = 4, spells = { 8762 } }
		return { plan = plan }
	end },
	{ "Craft From Bags", "Craft From Bags", function()
		local plan = PG.Plan()
		plan.bags = { { spell = 5555, chance = 0.25, can = 2 } }
		return { plan = plan }
	end },
	{ "from disenchanting", "From Disenchanting", function()
		local plan = PG.Plan()
		plan.dust = { items = { { item = 10940, used = 14, lines = { [LINE] = 14 }, bags = 0 } } }
		return { plan = plan }
	end },
	{ "the other ways of a step", "No Pattern? Or Craft", function()
		local plan = Pattern()
		local st = plan.steps[1]
		st.fallback, st.side = { spell = 5555, crafts = 9, upto = 160 }, { spell = 5556, rare = 7912, crafts = 3, upto = 155 }
		st.noFish, st.supplements = { spell = 5557, crafts = 4 }, { { spell = 5558, crafts = 2, points = 3 } }
		st.cause = { lines = { 164 }, items = { { item = 2321, line = 164, kind = "make" } } }
		return { plan = plan }
	end },
	{ "two professions", "All Professions", function()
		return { setup = function(w)
			w.plans[164] = PG.Plan()
			w.plans[164].line = 164
		end }
	end },
	{ "a newer route on its way", "Updating the route...", function()
		local plan = PG.Plan()
		plan.stale = true
		return { plan = plan }
	end },
	{ "working", "Working out the route...", function() return { plan = { why = "solving" } } end },
	{ "in a fight", "The route is worked out after the fight.", function() return { plan = { why = "combat" } } end },
	{ "no route", "No route for this profession.", function() return { plan = { why = "noline" } } end },
	{ "linked recipes", "Linked recipes have no route.", function() return { setup = function(w) w.ns.state.linked = true end } end },
	{ "no data", "is missing or turned off.", function() return { setup = function(w) w.ns.HasData = function() return false end end } end },
}
local TABS = { "route", "materials", "spec", "queue", "recipes" }
local function StateOf(name)
	for _, s in ipairs(STATES) do if s[1] == name then return s[3]() end end
	error("no state " .. name, 2)
end

-- FAULT: leave out any one part of a page (P.Bags, P.Tools, P.Trip...); a wrong amount or label on a card; "0" for no price;
-- a tab that errors without a plan; costWord left off a step's card (the picked step's figures say it, a later step's nowhere).
for _, s in ipairs(STATES) do
	T.case("S1 " .. s[1] .. ": all of today's Route page is on the look's tabs", function()
		local w = World(s[3]())
		local d = w.Today("route")
		T.ok(d:Has(s[2]), "(today's page says " .. s[2] .. ")")
		local seen = Read(w, { "route", "materials", "spec" })
		Compare(d, seen, s[1])
		NoZero(seen, s[1])
		-- (No tab errors in this state, with the queue's materials on the Materials tab too.)
		w.memory.from = "queue"
		for _, tab in ipairs(TABS) do w.Tab(tab) end
		T.noErrors(s[1])
	end)
end

-- FAULT: open = false for More About This Step; or its fold left out of what a tool asks.
T.case("S2 folds as they come: closed, open while a tool is still to get; what must be seen is outside", function()
	local w = World({ plan = PG.Plan({ limited = true }), closed = true })
	local seen = Read(w, { "route" })
	T.ok(Together(seen, { "More About This Step" }), "the fold is there")
	T.ok(not Together(seen, { "Limited Stock" }), "closed: what is in it isn't on show")
	for _, text in ipairs({ "Next Action", "Learn at Trainer", "Capped at 150", "Queue This Step", "About 12", "8/36" }) do
		T.ok(Together(seen, { text }), "on show without a press: " .. text)
	end
	local o = StateOf("a tool to buy")
	o.closed = true
	seen = Read(World(o), { "route" })
	T.ok(Together(seen, { "Buy Item 5956", "1800c" }), "a tool to buy: open by itself")
end)

-- ---- figures by hand ----------------------------------------------------------------------------------------------
-- FAULT: a step's cost from perCraft; the training left out of the whole; Estimate dropped, or said of step 2 as well.
T.case("S3 the Route tab: steps, totals and training by hand", function()
	local w = World({ plan = Priced() })
	local seen = Read(w, { "route" })
	local function Is(texts) T.ok(Together(seen, texts), "together: " .. table.concat(texts, " | ")) end
	Is({ "Spell 3839", "150-165", "54000c", "Cost Estimate", "Now" })
	Is({ "Spell 8762", "165-190", "84000c" })
	T.ok(not Together(seen, { "Spell 8762", "84000c", "Cost Estimate" }), "step 2 is a vendor's: no estimate")
	Is({ "Total Purchase Estimate", "54000c", "About 12", "+15" })
	Is({ "Item 4306", "8/36" })
	Is({ "Item 2321", "0/12" })
	Is({ "Still to Buy (Estimate)", "40000c" })
	Is({ "Largest Cost", "42000c" })
	-- (5500 for the recipe, 10000 for Expert.)
	Is({ "Total Training Cost", "15500c" })
	Is({ "Total Training Cost to 190", "15500c" })
	Is({ "Still to Buy to 190 (Estimate)", "124000c" })
	-- (54000 + 84000 + 15500.)
	Is({ "Total Purchase Estimate to 190", "153500c" })
end)

-- Whether the button that reads just `text` is lit; nil without one.
local function Lit(seen, text)
	for _, e in ipairs(seen) do if rawget(e.frame, "FitWidth") and e.texts[1] == text then return e.frame.active == true end end
end

-- FAULT: held of the first step alone; a passed step still counted; the Auction House's units in the vendor's total.
T.case("S4 the Materials tab, the whole route: held, needed, where, how much, by hand", function()
	local w = World({ plan = Priced() })
	local seen = Read(w, { "materials" })
	local function Is(texts) T.ok(Together(seen, texts), "together: " .. table.concat(texts, " | ")) end
	-- (Titled Materials for both; whose they are is the lit button's to say.)
	Is({ "Materials" })
	T.ok(not Together(seen, { "Materials for the" }), "not the old title")
	T.ok(Lit(seen, "Whole Route") == true and Lit(seen, "Queue") == false, "Whole Route lit, Queue not")
	Is({ "Item 4306", "On Hand 8 of 96", "112000c" })
	Is({ "Item 2321", "On Hand 0 of 12", "Estimate: 12000c" })
	Is({ "Total Vendor Price", "112000c", "Buy From Vendor 88" })
	Is({ "Total AH Estimate", "12000c", "Buy On AH 12" })
	Is({ "Total Purchase Estimate", "124000c" })
	-- (At 170 the first step is passed: 60 of 4306, all at a vendor, nothing of 2321.)
	local plan = Priced()
	plan.skill = 170
	seen = Read(World({ plan = plan }), { "materials" })
	Is({ "Item 4306", "On Hand 0 of 60", "84000c" })
	Is({ "Total Purchase Cost", "84000c" })
	T.ok(not Together(seen, { "Item 2321" }) and not Together(seen, { "Estimate" }), "nothing of the passed step's, no estimate")
end)

-- FAULT: the price of an item bought at both places counted in both totals; or shown as No Price Yet at the vendor.
T.case("S5 one item from both places: its price once; nothing priced: said, never 0", function()
	local seen = Read(World({ plan = Priced(true) }), { "materials" })
	T.ok(Together(seen, { "Total Purchase Estimate", "124000c" }), "the whole: 124000, as from one place")
	T.ok(Together(seen, { "Total AH Estimate", "124000c" }), "both items' prices are in the Auction House's")
	T.ok(not Together(seen, { "No Price Yet" }), "nothing is unpriced")
	seen = Read(World({ plan = Unpriced() }), { "route", "materials" })
	T.ok(Together(seen, { "Spell 8762", "No Price Yet" }), "a step without a price")
	T.ok(Together(seen, { "Total Purchase Cost to 190", "No Price Yet" }), "the whole route")
	T.ok(Together(seen, { "Total Purchase Cost", "No Price Yet" }), "the materials")
	T.ok(Together(seen, { "Item 4306", "On Hand 8 of 96", "No Price Yet" }), "a material")
	NoZero(seen, "nothing priced")
end)

-- FAULT: cost = all.cost in Gather It Yourself; or the gathered units among those to buy.
T.case("S6 Gather It Yourself: what is bought and what is gathered, by hand", function()
	local o = StateOf("Gather It Yourself, a part to make")
	-- (28 of 4306 gathered; 12 of 2321 at 1000 each; the second step's 60 at 1400.)
	local a, b, total = o.plan.steps[1], o.plan.steps[2], o.plan.total
	a.all.toBuy, a.all.src, a.all.buyOf = 12000, { [2321] = { vendor = 12 } }, { [2321] = 12000 }
	b.all.src, b.all.buyOf = { [4306] = { vendor = 60 } }, { [4306] = 84000 }
	total.toBuy = 96000
	local seen = Read(World(o), { "route", "materials" })
	local function Is(texts) T.ok(Together(seen, texts), "together: " .. table.concat(texts, " | ")) end
	Is({ "Spell 3839", "150-165", "12000c" })
	Is({ "Still to Buy", "12000c", "About 12" })
	Is({ "Total to Gather", "28" })
	Is({ "Total Vendor Price", "96000c", "Buy From Vendor 72" })
	-- (96000 + 15500 of training.)
	Is({ "Total Purchase Cost to 190", "111500c" })
	Is({ "Still to Make" })
	Is({ "Item 2997", "5", "Make with Spell 2964" })
	Is({ "Buying Costs Less: 300c vs 400c" })
end)

-- ---- presses ------------------------------------------------------------------------------------------------------
local function Live(o)
	if rawget(o, "FitWidth") then return o.enabled ~= false end
	local spec = rawget(o, "o")
	return rawget(o, "armed") ~= nil or rawget(o, "onClick") ~= nil or (type(spec) == "table" and (spec.onClick or spec.shift) ~= nil)
end
-- The press on show with all of `texts` on it (or the piece around it: a card's own button), the first of them.
local function Find(w, texts)
	for _, e in ipairs(Frames(w)) do
		if e.frame.kind == "Button" and Live(e.frame) then
			local all = true
			for _, text in ipairs(texts) do all = all and Holds(e, text) end
			if all then return e.frame end
		end
	end
end
-- (Quick: at the same moment as the press before it. Press: a second later, never the second press of a double click.)
local function Quick(b, button)
	if rawget(b, "armed") then Log("secure", b.armed()) return end
	b.scripts.OnClick(b, button or "LeftButton")
end
local function Press(b, button)
	GAME.now = GAME.now + 1
	Quick(b, button)
end
-- A card's button: the one that reads `text` on the card that holds `texts`.
local function OnCard(w, texts, ...)
	-- (More than one card may hold those words: the first with the button.)
	local seen, any = Frames(w), false
	for _, card in ipairs(seen) do
		if Together({ card }, texts) then
			any = true
			for _, e in ipairs(seen) do
				for i = 1, select("#", ...) do
					if e.frame.parent == card.frame and e.texts[1] == (select(i, ...)) then return e.frame end
				end
			end
		end
	end
	T.ok(any, "a card with " .. table.concat(texts, " | "))
end

-- FAULT: Previous opens step 1 whatever is picked; a card's press picks the recipe's first step; the right column kept on now.
T.case("S7 a step picked on the path: its own figures on the right, as today's page draws them under its row", function()
	for i, name in ipairs({ "Spell 3839", "Spell 8762" }) do
		local w = World({ plan = Priced(), setup = function(w) w.known[8762] = true end })
		-- (Today's page has the current step's card and the picked step's figures on one page; the look has one after the
		-- other: what it says before the press counts too.)
		local seen, was = Read(w, { "route", "materials", "spec" }), w.Today("route")
		w.Tab("route")
		Press(Find(w, { name, i == 1 and "150-165" or "165-190" }))
		T.ok(Together(Frames(w), { ("Step %d of 2"):format(i), name, i == 1 and "54000c" or "84000c" }), name .. ": on the right")
		T.eq(#LOG, 0, name .. ": a look at it queues and buys nothing")
		-- (The page's memory of the pick is one for both. What the pick alone brings today must be there after the press.)
		local after, now = Read(w, { "route" }), w.Today("route")
		Compare(Brought(was, now), after, name .. ", what its pick brings")
		for _, e in ipairs(after) do seen[#seen + 1] = e end
		Compare(now, seen, name .. " picked")
	end
	local plan = PG.Plan()
	plan.steps[2].learn, plan.steps[2].station = { how = "vendor", item = PATTERN, fee = 700, npcs = { 3004 } }, 7
	plan.total.patterns = 700
	for _, more in ipairs({ false, true }) do
		-- (more: a need of its own and not to be had now, too.)
		if more then
			plan.steps[2].gapfill = true
			plan.steps[2].needs = { text = "Needs Herbalism 150", items = { { item = 4306, text = "Needs Herbalism 150" } } }
		end
		local what = "a later step's pattern" .. (more and ", its need, not to be had now" or "")
		local w = World({ plan = plan })
		local seen, was = Read(w, { "route", "materials", "spec" }), w.Today("route")
		w.Tab("route")
		Press(Find(w, { "Spell 8762", "165-190" }))
		local after, now = Read(w, { "route" }), w.Today("route")
		local news = Brought(was, now)
		T.ok(#news.items > 3, "(today's page brings the picked step's own rows)")
		Compare(news, after, what .. ", what its pick brings")
		for _, e in ipairs(after) do seen[#seen + 1] = e end
		Compare(now, seen, what)
	end
end)

-- (Repair V11 of the plan.)
-- FAULT: the bars counted off beside the rows (parts[at]): a repeated material, or one without a need, moves every later bar
-- under another material's row.
T.case("S7b a step with a repeated material and one without a need: each bar belongs to the row above it", function()
	local plan = PG.Plan()
	local a = plan.steps[1]
	-- (999 isn't in the step's need; 8 of 36 held of 4306, 6 of 12 of 2321.)
	a.perCraft.mats = { { 4306, 2 }, { 999, 1 }, { 4306, 1 }, { 2321, 1 } }
	a.all.have[2321] = 6
	local w = World({ plan = plan, setup = function(w)
		w.ns.API.Bar = function(parent)
			local bar = NewObj("StatusBar", nil, parent)
			rawset(bar, "SetValue", function(self, v) rawset(self, "value", v) end)
			return bar
		end
	end })
	w.Tab("route")
	local function Down(o) return -(o.points[1][5] or 0) end
	local got, rows = {}, {}
	for _, e in ipairs(Frames(w)) do
		if e.frame.kind == "Button" and e.frame.parent == w.right.child and not rawget(e.frame, "FitWidth") then rows[#rows + 1] = e end
	end
	for _, bar in ipairs(ALL) do
		if bar.kind == "StatusBar" and bar:IsVisible() and bar.parent == w.right.child then
			local over
			for _, e in ipairs(rows) do
				if Down(e.frame) < Down(bar) and (not over or Down(e.frame) > Down(over.frame)) then over = e end
			end
			T.ok(over, "a bar has a row over it")
			got[#got + 1] = { at = Down(bar), text = ("%s %.3f"):format(over.texts[1], rawget(bar, "value") or -1) }
		end
	end
	table.sort(got, function(x, y) return x.at < y.at end)
	for i, g in ipairs(got) do got[i] = g.text end
	T.ok(Together(rows, { "Item 999", "1 per Craft" }), "(the one without a need has its row)")
	T.eq(table.concat(got, ", "), "Item 4306 0.222, Item 4306 0.222, Item 2321 0.500", "8 of 36, twice; none under Item 999; 6 of 12")
end)

-- What a press reached: the calls, the route's own, and the recipe shown after.
local function Reached(w)
	for _, c in ipairs(w.R.calls) do Log("route", c) end
	Log("shows", w.ns.RoutePage.DetailSpell(LINE) or "nothing")
	return table.concat(LOG, "\n")
end
-- The row a button of today's page belongs to: the last one before it.
local function RowOver(items, at)
	for i = at - 1, 1, -1 do if items[i].kind == "row" then return items[i].left end end
end
-- The same for a button of the look: the card it is on, else the lowest row over it on its page.
local function Over(w, seen, b)
	local function Down(o) return -(o.points[1][5] or 0) end
	local best
	for _, e in ipairs(seen) do
		-- (The page itself holds the lines' words: no card.)
		if e.frame == b.parent and b.parent ~= w.left.child and b.parent ~= w.right.child then return e end
		if e.frame.parent == b.parent and e.frame ~= b and not rawget(e.frame, "FitWidth") and e.frame.points and e.frame.points[1]
			and Down(e.frame) < Down(b) and (not best or Down(e.frame) > Down(best.frame)) then best = e end
	end
	return best
end
-- What reads just `text` on show and can be pressed. owner: the words of the row it must belong to; nil: any.
local function ToPress(w, text, owner)
	local seen = Frames(w)
	for _, f in ipairs(seen) do
		if f.frame.kind == "Button" and Live(f.frame) then
			for _, t in ipairs(f.texts) do
				if t == text then
					local over = owner and Over(w, seen, f.frame) or nil
					if not owner or (over and Holds(over, owner)) then return f.frame end
				end
			end
		end
	end
end
local pressed = {}
-- FAULT: Queue This Step calls R.Queue; Go without its place, or to the step's first seller whichever row it stands under;
-- Check Prices reading the step's items alone; Yes and No swapped; a secure row drawn without its spell; a switch that sets
-- another setting.
for _, s in ipairs(STATES) do
	T.case("S8 " .. s[1] .. ": what can be pressed today can be pressed in the look, and does the same", function()
		local items, times = World(s[3]()).Today("route").items, {}
		for _, item in ipairs(items) do
			local text = item.kind == "button" and not item.off and item.text or nil
			if text then times[text] = (times[text] or 0) + 1 end
		end
		for at, item in ipairs(items) do
			local text = item.text or item.left
			local acts = (item.kind == "button" or item.kind == "row") and not item.off and (item.onClick or item.secure)
			-- (A step's row, and the head of the current step's card, which picks it too: S7. The list of a specialization: S11.
			-- Every other one, in every state it is in; of buttons that read the same, each by its own row.)
			if item.right and item.right:find("^Step %d+ of %d+$") then acts = false end
			if acts and not text:find("^%d+%-%d+  ") and text ~= "Recipe List" then
				pressed[text] = true
				local owner = (times[text] or 0) > 1 and RowOver(items, at) or nil
				local called = text .. (owner and ", under " .. owner or "")
				local was = World(s[3]())
				local e = was.Today("route").items[at]
				LOG, was.R.calls = {}, was.R.calls
				wipe(was.R.calls)
				if e.secure then Log("secure", e.secure()) else e.onClick("LeftButton", e) end
				local want = Reached(was)
				local w = World(s[3]())
				local found
				for _, tab in ipairs({ "route", "materials", "spec" }) do
					if not found then
						w.Tab(tab)
						found = ToPress(w, text, owner)
					end
				end
				T.ok(found, "to press: " .. called)
				if found then
					LOG = {}
					wipe(w.R.calls)
					Press(found)
					T.eq(Reached(w), want, "pressing " .. called)
				end
			end
		end
	end)
end
-- FAULT: a state whose page can't be pressed at all goes unseen.
T.case("S8 the presses met", function()
	for _, text in ipairs({ "Queue This Step", "Queue to Skill 225", "Go", "Learn Pattern", "Take Pattern", "Switch", "Yes", "No", "Buy Instead", "Keep",
		"Make", "Gather It Yourself", "Estimate", "Blacksmithing  150", "Spell 5555" }) do
		T.ok(pressed[text], "met on today's page: " .. text)
	end
	-- (Both sellers' Go in one state, each reaching its own.)
	local w = World(StateOf("two sellers, a Go for each"))
	local reached = {}
	for _, item in ipairs(w.Today("route").items) do
		if item.text == "Go" then
			LOG = {}
			item.onClick()
			reached[#reached + 1] = table.concat(LOG, "\n")
		end
	end
	local all = table.concat(reached, "\n")
	T.ok(all:find("go Tepa Thunder Bluff", 1, true) and all:find("go Una Orgrimmar", 1, true), "(today's page has a Go for each seller)")
end)

-- ---- the queue ----------------------------------------------------------------------------------------------------
-- 10 shirts and 5 flasks; 10 cloth in the bags.
local function Queued(change)
	return { setup = function(w)
		w.have[CLOTH] = { bags = 10 }
		w.ns.Queue.Add(SHIRT, 10)
		w.ns.Queue.Add(FLASK, 5)
		w.ns.Queue.SetView("all")
		if change then change(w, w.ns.Queue) end
	end }
end
-- FAULT: leave out Also Queued, the picker, Clear, the unlearned entries or the price row; "Nothing queued." with entries of
-- an unlearned profession alone; a count of the wrong entry.
for _, q in ipairs({
	{ "all professions", "Known Purchase Estimate" },
	{ "one profession", "Also Queued", function(_, Q) Q.SetView(LINE) end },
	{ "another profession than the open one", "Open Alchemy", function(_, Q) Q.SetView(ALCHEMY) end },
	{ "Craft Next", "Craft Next: ", function(w) w.can = 3 end },
	{ "Craft Next, short of materials", "Short of materials", Nothing },
	{ "a route's entries and the player's own", "Make 4 More", function(_, Q)
		Q.Add(SHIRT, 6, { route = { line = LINE, from = 150, to = 165 } })
		Q.Add(SHIRT, 4, { route = { line = LINE, from = 150, to = 165, more = true, till = 190 } })
	end },
	{ "an unlearned profession", "Unlearned Professions", function(w)
		w.ns.Character = { Ready = function() return true end, Has = function(line) return line ~= ALCHEMY end }
	end },
	{ "an unlearned profession alone", "Unlearned Professions", function(w)
		table.remove(w.char.queue, 1)
		w.ns.Character = { Ready = function() return true end, Has = function(line) return line ~= ALCHEMY end }
	end },
	{ "nothing for the profession on show", "Nothing queued for", function(w, Q) table.remove(w.char.queue, 1) Q.SetView(LINE) end },
	{ "empty", "Nothing queued.", function(w) w.char.queue = {} end },
	{ "nothing priced", "No Price Yet", function(w)
		GAME.vendorPrice, GAME.db.prices["Realm-A"].items = {}, {}
		w.ns.Calc.Forget()
	end },
	{ "linked recipes", "All Professions", function(w) w.ns.state.linked = true end },
	{ "holdings not known yet", "Queued", function(w)
		local costs = w.ns.Shop.QueueCosts
		w.ns.Shop.QueueCosts = function() return costs and nil end
	end },
}) do
	T.case("S9 the queue, " .. q[1] .. ": all of today's Queue page is on the tab", function()
		local w = World(Queued(q[3]))
		local d = w.Today("queue")
		T.ok(d:Has(q[2]), "(today's page says " .. q[2] .. ")")
		local seen = Read(w, { "queue" })
		Compare(d, seen, q[1])
		NoZero(seen, q[1])
	end)
end

-- FAULT: - and + on the route's entry; `e.count + 1` of the first entry whatever is pressed; Remove by place.
T.case("S9b its cards: count, Remove, the menu, the recipe; a route's entry keeps its count", function()
	local o = Queued(function(_, Q) Q.Add(SHIRT, 6, { route = { line = LINE, from = 150, to = 165 } }) end)
	local w = World(o)
	w.Tab("queue")
	local list = w.char.queue
	local own, flask, step = list[1], list[2], list[3]
	T.ok(type(step.route) == "table" and step.count == 6, "(the route's entry)")
	local function Count(name, count, ...) return OnCard(w, { name, "x " .. count }, ...) end
	Press(Count("Spell " .. SHIRT, 10, "+", "＋"))
	T.ok(own.count == 11 and flask.count == 5 and step.count == 6, "+: that entry alone")
	w.Tab("queue")
	Press(Count("Spell " .. FLASK, 5, "-", "−"))
	T.ok(flask.count == 4 and own.count == 11, "-: that entry alone")
	w.Tab("queue")
	T.eq(Count("Spell " .. SHIRT, 6, "+", "＋", "-", "−"), nil, "a route's: no - or +")
	LOG = {}
	Press(Find(w, { "Spell " .. SHIRT, "x 11" }))
	T.eq(table.concat(LOG, "\n"), "pick " .. SHIRT, "a press shows its recipe, as today")
	LOG = {}
	local card = Find(w, { "Spell " .. FLASK, "x 4" })
	Press(card, "RightButton")
	T.eq(table.concat(LOG, "\n"), "menu {1=up,2=down,3=remove}", "a right-click: today's menu")
	w.ns.menu("up")
	T.ok(list[1] == flask and list[2] == own, "Move Up")
	T.eq(type(card.padMore and card:padMore()), "function", "a controller's Y has it too")
	w.Tab("queue")
	Press(Count("Spell " .. SHIRT, 6, "Remove"))
	T.ok(#list == 2 and w.ns.Queue.Place(step) == nil, "Remove, on the route's entry too: it alone")
	w.Tab("queue")
	T.ok(Together(Frames(w), { "Spell " .. SHIRT, "x 11" }) and not Together(Frames(w), { "Spell " .. SHIRT, "x 6" }), "drawn without it")
	-- The first of two removed: the next entry's card comes to its frame, and its Remove to that button.
	local b = Count("Spell " .. FLASK, 4, "Remove")
	Press(b)
	T.ok(#list == 1 and list[1] == own, "Remove: the flask alone")
	w.Tab("queue")
	T.ok(b:IsVisible() and b == Count("Spell " .. SHIRT, 11, "Remove"), "(the shirt's Remove is under the mouse now)")
	Quick(b)
	T.ok(#list == 1 and list[1] == own, "a second press at once, meant for the flask: nothing")
	Press(b)
	T.eq(#list, 0, "a second later it is the shirt's")
end)

-- FAULT: Craft.Make of the whole queue; Clear with no view; the unlearned entries' Clear taking the rest.
T.case("S9c its buttons do what today's do", function()
	for _, b in ipairs({ { "Craft Next: Spell 990001 x 3", function(w) w.can = 3 end }, { "Clear All" }, { "Clear Tailoring", function(_, Q) Q.SetView(LINE) end },
		{ "Clear", function(w) w.ns.Character = { Ready = function() return true end, Has = function(line) return line ~= ALCHEMY end } end },
		{ "Open Alchemy", function(_, Q) Q.SetView(ALCHEMY) end }, { "Scan Auction House Prices" } }) do
		local function After(w)
			for _, e in ipairs(w.char.queue) do Log("left", e.spell, e.count) end
			return table.concat(LOG, "\n")
		end
		local was = World(Queued(b[2]))
		local e
		for _, item in ipairs(was.Today("queue").items) do if not e and (item.text or item.left) == b[1] then e = item end end
		T.ok(e, "(on today's page: " .. b[1] .. ")")
		LOG = {}
		if e.secure then Log("secure", e.secure()) else e.onClick("LeftButton", e) end
		local want = After(was)
		local w = World(Queued(b[2]))
		w.Tab("queue")
		local found
		for _, f in ipairs(Frames(w)) do if not found and f.texts[1] == b[1] and Live(f.frame) then found = f.frame end end
		T.ok(found, "to press: " .. b[1])
		LOG = {}
		Press(found)
		T.eq(After(w), want, "pressing " .. b[1])
	end
end)

-- FAULT: the removed units still in the total; Put Back missing; the queue of every profession on this tab.
T.case("S10 a material taken off the queue's list, and put back; figures by hand", function()
	local w = World(Queued(function(own) table.remove(own.char.queue, 2) own.memory.from = "queue" end))
	local function Is(texts) T.ok(Together(Frames(w), texts), "together: " .. table.concat(texts, " | ")) end
	w.Tab("materials")
	-- (10 shirts: 30 cloth, 10 held, 20 at 30; 20 thread at 10; 10 vials, 5 at the vendor's 4 and 5 at 9: 600 + 200 + 20 + 45.)
	Is({ "Materials" })
	T.ok(Lit(Frames(w), "Queue") == true and Lit(Frames(w), "Whole Route") == false, "Queue lit, Whole Route not")
	Is({ "Item 2589", "On Hand 10 of 30" })
	Is({ "Item 2320", "On Hand 0 of 20" })
	Is({ "Total Purchase Estimate", "865c" })
	SHIFT = true
	Press(Find(w, { "Item 2589" }))
	SHIFT = false
	T.eq(w.char.removed.queue and w.char.removed.queue[CLOTH] ~= nil, true, "a Shift-click takes it off, as on the strips")
	w.Tab("materials")
	Is({ "20 Removed From the List", "Item 2589" })
	Is({ "Total Purchase Estimate", "265c" })
	Press(OnCard(w, { "20 Removed From the List" }, "Put Back"))
	w.Tab("materials")
	Is({ "Total Purchase Estimate", "865c" })
	T.ok(not Together(Frames(w), { "Removed From the List" }), "back on it")
	w.char.queue = {}
	w.Tab("materials")
	Is({ "Nothing queued." })
end)

-- FAULT: Shop.PutBack for everything, then Shop.Remove for the rest: that takes off only what is still to buy, and at the need
-- of now, not of then.
T.case("S10b Put Back brings back its own profession's materials; another's removal stays, with its need", function()
	for _, s in ipairs({ { "nothing left to buy of the other's", 5 }, { "the other's still to buy, fewer than then", 0 } }) do
		local w = World(Queued(function(own) own.memory.from = "queue" end))
		local Shop, flask = w.ns.Shop, w.char.queue[2]
		local function Listed(list, id)
			for _, r in ipairs(list) do if r.itemID == id then return true end end
			return false
		end
		T.ok(Shop.Remove("queue", CLOTH) and Shop.Remove("queue", GEM), "(a material of each profession taken off)")
		T.eq(w.char.removed.queue[GEM], 5, "(5 flasks: 5 gems needed then)")
		-- (3 flasks now, so 3 gems.)
		w.have[GEM] = { bags = s[2] }
		T.ok(w.ns.Queue.SetCount(flask, 3), "(fewer flasks)")
		local _, gone = Shop.List("queue")
		T.eq(Listed(gone, GEM), s[2] == 0, "(" .. s[1] .. ")")
		w.Tab("materials")
		Press(OnCard(w, { "20 Removed From the List" }, "Put Back"))
		w.Tab("materials")
		T.ok(not Together(Frames(w), { "Removed From the List" }), s[1] .. ": this profession has nothing off the list now")
		T.eq(w.char.removed.queue and w.char.removed.queue[CLOTH], nil, s[1] .. ": the cloth's removal is gone")
		T.eq(w.char.removed.queue and w.char.removed.queue[GEM], 5, s[1] .. ": the gems' stays, with the need it was made at")
		-- (As many flasks as then, no gems held: no more needed than when they were taken off, so still off.)
		w.have[GEM] = nil
		T.ok(w.ns.Queue.SetCount(flask, 5), "(5 flasks again)")
		local list
		list, gone = Shop.List("queue")
		T.ok(Listed(list, CLOTH), s[1] .. ": the cloth is to buy again")
		T.ok(Listed(gone, GEM) and not Listed(list, GEM), s[1] .. ": the gems are not, as the player had them")
		-- (Without items, as the strips' own line has it: everything.)
		Shop.PutBack("queue")
		T.ok(Listed((Shop.List("queue")), GEM), s[1] .. ": Shop.PutBack of the whole list brings them back too")
		T.noErrors(s[1])
	end
end)

-- ---- specialization -------------------------------------------------------------------------------------------------
-- FAULT: one press picks; Cancel picks; the list of its recipes, its turn-ins or Opens at left out.
T.case("S11 specialization: its rows, a pick in two presses; none: no error", function()
	local function Specs(w)
		w.R.specs[LINE] = { { group = "main", opens = 200, at = 200, level = 40, list = {
			{ spell = 26797, unlocks = 2, recipes = { 3839, 8762 }, turnIns = { { 4306, 10 } }, quest = 5301 }, { spell = 26798, unlocks = 1 } } } }
	end
	local w = World({ setup = Specs })
	Compare(w.Today("route"), Read(w, { "route", "materials", "spec" }), "specialization")
	local function Go(text)
		w.Tab("spec")
		Press(Find(w, { text }))
		w.Tab("spec")
	end
	Go("Recipe List")
	T.ok(Together(Frames(w), { "Spell 8762" }), "its recipes, after a press")
	Go("Pick")
	T.eq(#w.R.calls, 0, "Pick alone picks nothing")
	Go("Cancel")
	T.ok(#w.R.calls == 0 and not Find(w, { "Confirm Pick" }), "Cancel takes it back")
	Go("Pick")
	Go("Confirm Pick")
	T.eq(Flat(w.R.calls), Flat({ { "SetSpec", LINE, "main", 26797 } }), "Confirm Pick picks it")
	w = World()
	T.eq(#Read(w, { "spec" }), 0, "a profession without one: nothing on it")
end)

-- FAULT: Rest(f, ...) left out of a piece; a doc not begun on a tab; a card's text of the tab before.
T.case("S12 every tab after every other reads as on its own", function()
	local function Rich()
		local o = StateOf("the other ways of a step")
		local queue = Queued().setup
		o.setup = function(w)
			queue(w)
			w.R.specs[LINE] = { { group = "main", opens = 200, level = 40, list = { { spell = 26797, unlocks = 2 } } } }
		end
		return World(o)
	end
	local alone = {}
	for _, tab in ipairs(TABS) do
		alone[tab] = All(Read(Rich(), { tab }))
		T.ok(alone[tab] ~= "", tab .. ": (something on it)")
	end
	local w = Rich()
	for _, a in ipairs(TABS) do
		for _, b in ipairs(TABS) do
			w.Tab(a)
			T.eq(All(Read(w, { b })), alone[b], b .. " after " .. a)
		end
	end
	local made = #ALL
	for _, tab in ipairs(TABS) do w.Tab(tab) end
	T.eq(#ALL, made, "drawn once more: no frame made")
end)

-- ---- Profit ---------------------------------------------------------------------------------------------------------
-- The real Profit plugin over the real prices (mocks_prices.lua), as test_look_off.lua has it, and the look's page beside it.
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local SCALE, BELT, BOLT, NEW, NEWMAT = 6522, 6468, 2996, 7001, 7002
local MADE = {
	[2001] = { 165, { 1, 100, 120, 140 }, { CLOTH, 2 }, { BOLT, 1 } },
	[2002] = { 165, { 1, 130, 170, 200 }, { SCALE, 10 }, { BELT, 1 } },
	[2003] = { 165, { 1, 160, 170, 180 }, { NEWMAT, 1 }, { NEW, 1 } },
}
-- o: prices (false: none), linked, noProfession, settings, work (false: the search not done yet), off (no plugin)
local function Market(o)
	ALL, EVENTS = {}, {}
	DaylightRecipesProfitDB = {}
	GAME.money = 10000000
	local base, names = {}, {}
	Bootstrap(base)
	Widgets(base)
	for _, id in ipairs({ CLOTH, SCALE, BELT, BOLT, NEW, NEWMAT }) do names[id] = { name = "Item " .. id } end
	local pw = PW.World({ recipes = MADE, known = { [2001] = true, [2002] = true, [2003] = true }, settings = o.settings, items = names,
		state = { mode = "win", line = not o.noProfession and 165 or nil, name = "Leatherworking", skill = 150, max = 225, linked = o.linked or false },
		vendors = { [NEWMAT] = 100 } })
	local ns = pw.ns
	local w = { ns = ns, memory = {}, ctx = { pick = function(spell) Log("pick", spell) end, pickMissing = function(spell) Log("missing", spell) end } }
	ns.API, ns.Host, ns.Pad, ns.SecureOver, ns.Win = base.API, base.Host, base.Pad, base.SecureOver, {}
	ns.Plural = ns.Plural or function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	ns.SpellName, ns.ItemNameOf = function(id) return "Spell " .. id end, function(id) return "Item " .. id end
	ns.HasData = function() return true end
	ns.Where.Required, ns.Where.TrainerRows = Nothing, Nothing
	ns.Tips = { LineName = function() return "Leatherworking" end }
	-- (What Profit asks the queue: what was added is in it, nothing is crafted here.)
	local queued, add = {}, Logs("add")
	ns.Queue = {
		Add = function(spell, count, ...)
			queued[#queued + 1] = { spell = spell, count = count }
			return add(spell, count, ...)
		end,
		List = function() return queued end,
		Crafted = function() return 0 end,
	}
	Sized(ns)
	PG.Load(ns, "Doc.lua")
	PG.Load(ns, "Pages.lua")
	PG.Load(ns, "RoutePage.lua")
	if o.prices ~= false then
		for _, p in ipairs({ { SCALE, 1019, 323 }, { BELT, 14000, 100 }, { CLOTH, 72, 500 }, { BOLT, 154, 200 }, { NEW, 500, 50 } }) do
			pw.Days(p[1], p[1] == NEW and { p[2] } or { p[2], p[2], p[2], p[2] }, p[3])
			pw.Own(p[1], p[2], 3600, p[3])
		end
	end
	local frames, plain = {}, CreateFrame
	CreateFrame = function(...)
		local f = plain(...)
		frames[#frames + 1] = f
		return f
	end
	local plugin = {}
	if not o.off then
		for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do PG.Load(plugin, "DaylightRecipesProfit/" .. file) end
	end
	local extra = ns.ExtraTabs.profit
	if extra and o.work ~= false then
		extra.draw(PG.NewDoc(), w.ctx)
		for _ = 1, 2000 do
			local any = false
			for _, f in ipairs(frames) do
				local up = f:GetScript("OnUpdate")
				if up and f:IsShown() then any = true up(f, 0.016) end
			end
			if not any then break end
		end
		pw.Updates()
	end
	CreateFrame = plain
	-- (After the plugin: its own frames, not these, are played above.)
	ns.Window = { SetTab = Logs("tab"), Shown = function() return false end, Showing = function() return true end }
	for _, file in ipairs({ "Modules/Cards.lua", "Modules/LookViews.lua", "Modules/LookProfit.lua" }) do PG.Load(ns, file) end
	Tabs(w)
	w.Open(w.right)
	function w.Today()
		local d = PG.NewDoc()
		extra.draw(d, w.ctx)
		return d
	end
	LOG = {}
	return w, extra
end

-- FAULT: a card with another row's profit; cost and sale swapped; the pickers, the plan's buttons or a note not drawn; rows
-- drawn as cards and again as rows.
for _, s in ipairs({
	{ "ready", "Total Crafting Estimate", {} },
	{ "working", "Working out what sells", { work = false } },
	{ "no plan clears the floors", "No plan clears the floors.", { settings = { useAH = true, profitPlan = 100000 } } },
	{ "linked", "Another player's recipes", { linked = true } },
	{ "no profession", "No recipe data for this profession.", { noProfession = true } },
	{ "no prices", "Needs Auction House prices", { prices = false, settings = { useAH = false } } },
}) do
	T.case("S13 Profit, " .. s[1] .. ": all of today's page is on the tab, with each recipe's cost, sale and profit", function()
		local w, extra = Market(s[3])
		local d = w.Today()
		T.ok(d:Has(s[2]), "(today's page says " .. s[2] .. ")")
		local seen = Read(w, { "profit" })
		-- (A recipe's line under it is a card's figures and its note.)
		local notes = {}
		for _, e in ipairs(d.items) do
			if e.kind == "row" and e.sub and e.sub:find("^Profit per Craft %(Estimate%)") then
				notes[#notes + 1] = e.sub:gsub("^Profit per Craft %(Estimate%)", "")
				e.sub = nil
			end
		end
		for _, note in ipairs(notes) do
			for _, part in ipairs(Split(note)) do T.ok(Together(seen, { part }), "a recipe's note: " .. part) end
		end
		Compare(d, seen, s[1])
		local view = extra.view(PG.NewDoc())
		for _, r in ipairs(view.rows or {}) do
			local function Money(c) return PG.Plain(w.ns.Calc.Money(c)) end
			T.ok(Together(seen, { "Item " .. r.itemID, Money(r.cost), Money(r.sale), Money(r.profit), "Estimate" }),
				"item " .. r.itemID .. ": cost, sale and profit on its card, an estimate")
		end
	end)
end

-- FAULT: onClick lost on a card; Shift-click opening the recipe; Queue the Plan without its plan.
T.case("S13b Profit's presses do what today's do; with the plugin off: no error, nothing drawn", function()
	local function Row(w) return w.ns.ExtraTabs.profit.view(PG.NewDoc()).rows[1] end
	local was = Market({})
	local d, name = was.Today(), "Item " .. Row(was).itemID
	LOG = {}
	d:Find(name).onClick("LeftButton")
	local wantRow = table.concat(LOG, "\n")
	LOG = {}
	d:Click("Queue the Plan")
	local wantPlan = table.concat(LOG, "\n")
	T.ok(wantRow:find("^pick ") and wantPlan:find("add ", 1, true) and wantPlan:find("tab queue", 1, true), "(today's)")
	local w = Market({})
	w.Tab("profit")
	Press(Find(w, { name }))
	T.eq(table.concat(LOG, "\n"), wantRow, "a press on a recipe")
	LOG, SHIFT = {}, true
	Press(Find(w, { name }))
	SHIFT = false
	T.eq(table.concat(LOG, "\n"), "add " .. Row(w).spell .. " 1", "a Shift-click queues one")
	LOG = {}
	Press(Find(w, { "Queue the Plan" }))
	T.eq(table.concat(LOG, "\n"), wantPlan, "Queue the Plan")
	w = Market({ off = true })
	T.eq(w.ns.ExtraTabs.profit, nil, "(no plugin)")
	T.eq(#Read(w, { "profit" }), 0, "nothing on its page")
end)

-- (Repair B5 of the plan.) A Profit of another version, or one that fails: today's page whole, as its own draw function draws
-- it on a doc, each row once. (What failed may be reported: `fails`.) Its page here: a line, a picker, a plan, two recipes.
-- FAULT: extra.view or extra.draw outside a pcall; a page with four headings taken apart by the last two; rows labeled with
-- another recipe's cost because their number differs from the view's.
local function StandIn(w, change)
	local x = { heads = { "Crafting Plan", "All Recipes" }, listed = 2, state = "ready", rows = {
		{ itemID = SCALE, spell = 1, cost = 100, sale = 300, profit = 200, known = true }, { itemID = BELT, spell = 2, cost = 50, sale = 90, profit = 40, known = true } } }
	function x.Row(d, n)
		local r = x.rows[n] or { itemID = NEW, profit = 7 }
		d:Row({ left = (w.ns.Doc.ItemName(r.itemID)), right = w.ns.Calc.Money(r.profit), sub = "Its own words " .. n, tip = "t", onClick = Logs("pick " .. n) })
	end
	x.draw = function(d)
		d:Line("What sells, by the prices", "small", "TEXT")
		d:Pickers({ { label = "Profession", keys = { "a" }, values = { a = "Leather" }, current = "a", onPick = Nothing } })
		for i, head in ipairs(x.heads) do
			d:Heading(head)
			if i == #x.heads then
				for n = 1, x.listed do x.Row(d, n) end
			else
				d:Row({ left = "Under " .. head, right = i .. "c" })
			end
		end
		if x.last then x.last(d) end
	end
	x.view = function() return { state = x.state, rows = x.rows, best = {}, note = function() return nil end } end
	change(x)
	return x
end
for _, s in ipairs({
	{ "its view fails", function(x) x.view = function() error("a view of another version") end end, fails = true },
	{ "its view isn't a table", function(x) x.view = function() return "ready" end end, fails = true },
	{ "its view has no rows", function(x) x.view = function() return { state = "ready", note = Nothing } end end, fails = true },
	{ "its view has no note", function(x) x.view = function() return { state = "ready", rows = x.rows, best = {} } end end, fails = true },
	{ "four headings", function(x) x.heads = { "Best", "Crafting Plan", "Another", "All Recipes" } end },
	{ "one heading", function(x) x.heads = { "All Recipes" } end },
	{ "no pickers", function(x)
		x.draw = function(d)
			d:Heading("Crafting Plan")
			d:Heading("All Recipes")
			for n = 1, 2 do x.Row(d, n) end
		end
	end },
	{ "more rows than its view has", function(x) x.listed = 3 end },
	{ "a doc's function the recorder lacks", function(x)
		-- (Room: a method of every doc, Doc.lua, that a page may call.)
		x.last = function(d)
			d:Room("profit")
			d:Line("Its last line")
		end
	end, fails = true },
	{ "no view at all", function(x) x.view = nil end },
}) do
	T.case("S14 Profit not as expected, " .. s[1] .. ": its own page, whole, each row once", function()
		for _, bold in ipairs({ false, true }) do
			local what = s[1] .. (bold and ", Bold" or "")
			local w = Market({})
			local x = StandIn(w, s[2])
			w.ns.ExtraTabs.profit = { draw = x.draw, view = x.view }
			-- (Its page as it draws itself, on a doc that takes any call.)
			local d = PG.NewDoc()
			rawset(d, "Room", Nothing)
			x.draw(d, w.ctx)
			w.ns.Win.tab = "profit"
			local ok, err = pcall(function()
				w.left.fixed, w.right.fixed = w.ns.LookProfit.Columns("profit", bold), 360
				w.left.scroll:SetShown(true)
				w.right.scroll:SetShown(not bold)
				w.left:Begin()
				w.right:Begin()
				local Fit = w.ns.Cards.Fit
				w.ns.LookProfit.Draw(Fit(w.left), not bold and Fit(w.right) or nil, w.ctx, bold)
				w.left:Finish()
				w.right:Finish()
			end)
			T.ok(ok, what .. ": the page stands (" .. tostring(err) .. ")")
			T.ok(#ERRORS <= 1, what .. ": reported once at most")
			if s.fails then ERRORS = {} end
			T.noErrors(what)
			local seen = Frames(w)
			for _, e in ipairs(d.items) do
				if e.kind == "row" then
					local n = 0
					for _, f in ipairs(seen) do
						for _, t in ipairs(f.texts) do if t == e.left then n = n + 1 end end
					end
					T.eq(n, 1, what .. ": once: " .. e.left)
					T.ok(Together(seen, { e.left, e.right }), what .. ": with its amount: " .. e.left)
					if e.sub then T.ok(Together(seen, { e.left, e.sub }), what .. ": and its own words under it: " .. e.left) end
				elseif e.kind ~= "rule" then
					T.ok(Together(seen, { e.text or e.label }), what .. ": " .. tostring(e.text or e.label))
				end
			end
		end
	end)
end
-- FAULT: the guard so tight that the page it knows is never drawn as cards.
T.case("S14 the same page as expected: its recipes are cards", function()
	local w = Market({})
	local x = StandIn(w, Nothing)
	w.ns.ExtraTabs.profit = { draw = x.draw, view = x.view }
	w.Tab("profit")
	local want = { "Item " .. SCALE }
	for _, copper in ipairs({ 100, 300, 200 }) do want[#want + 1] = PG.Plain(w.ns.Calc.Money(copper)) end
	T.ok(Together(Frames(w), want), "cost, sale and profit on one card")
	T.noErrors("as expected")
end)

-- ---- the compact sizes (Development/Design/card-look-compact.md) -------------------------------------------------------
-- How wide a piece is: a text on one line as wide as its words. Where its left is, from its page's; nil: not placed from a
-- corner of what it is on.
local function WideOf(o)
	if o.kind == "FontString" and o.w == 0 then return o:GetUnboundedStringWidth() end
	return o.w
end
local function LeftOf(o, page)
	if o == page then return 0 end
	local p = o.points and o.points[1]
	if not p or p[2] ~= o.parent or p[1] ~= p[3] then return nil end
	local from = LeftOf(o.parent, page)
	if not from then return nil end
	if p[1] == "TOPLEFT" then return from + (p[4] or 0) end
	if p[1] == "TOPRIGHT" then return from + o.parent.w + (p[4] or 0) - WideOf(o) end
end
-- Everything on show inside its page and inside what it is on; answers how many pieces were looked at.
local function Inside(w, what)
	local n = 0
	for _, d in ipairs({ w.left, w.right }) do
		if d.scroll:IsShown() then
			for _, o in ipairs(ALL) do
				local at = o ~= d.child and o.kind ~= "StatusBar" and o:IsVisible() and Under(o, d.child) and LeftOf(o, d.child) or nil
				local text = o.kind == "FontString" and PG.Plain(rawget(o, "textValue")) or nil
				if at and text ~= "" then
					local wide, words = WideOf(o), o.kind .. " " .. tostring(text or "")
					n = n + 1
					T.ok(at >= -0.01 and at + wide <= d.width + 0.01, ("%s: %s from %.1f, %.1f wide, on a page of %d"):format(what, words, at, wide, d.width))
					if o.kind == "FontString" and o.parent ~= d.child then
						local own = at - LeftOf(o.parent, d.child)
						T.ok(own >= -0.01 and own + wide <= o.parent.w + 0.01, ("%s: %s from %.1f, %.1f wide, on a piece of %.1f"):format(what, words, own, wide, o.parent.w))
					end
				end
			end
		end
	end
	return n
end
-- The texts on show over 18 high, and those of 18.
local function Large(w)
	local over, large = {}, {}
	for _, o in ipairs(ALL) do
		if o.kind == "FontString" and o:IsVisible() and Under(o, w.frame) then
			local text, px = PG.Plain(rawget(o, "textValue")), rawget(o, "px") or w.ns.Doc.SIZES[rawget(o, "sizeName") or "body"] or 0
			if text ~= "" and px > 18 then over[#over + 1] = text elseif text ~= "" and px == 18 then large[#large + 1] = text end
		end
	end
	return over, large
end
-- FAULT: a column's width left at the old window's (a page past 760); a width of a piece not taken from its card; the right text's room not taken off the left one's.
T.case("S15 nothing on a page passes its edge or its card's: at the pages' own widths, and at 760, 400 and 360", function()
	local o = StateOf("the other ways of a step")
	local queue = Queued().setup
	o.setup = function(w)
		queue(w)
		w.R.specs[LINE] = { { group = "main", opens = 200, level = 40, list = { { spell = 26797, unlocks = 2 } } } }
	end
	local w = World(o)
	local function Try(world, tab, from)
		world.memory.from = from
		for _, width in ipairs({ 0, 760, 400, 360 }) do
			world.force = width > 0 and width or nil
			world.Tab(tab)
			local n = Inside(world, tab .. (from and " (" .. from .. ")" or "") .. (width > 0 and " at " .. width or ""))
			T.ok(n > ((tab == "recipes" or tab == "spec") and 0 or 5), tab .. ": (pieces looked at: " .. n .. ")")
		end
		world.force = nil
	end
	for _, tab in ipairs(TABS) do Try(w, tab, "route") end
	Try(w, "materials", "queue")
	-- (The window's two columns together are no wider than it.)
	for _, tab in ipairs(TABS) do
		w.Tab(tab)
		local both = (w.left.scroll:IsShown() and w.left.fixed or 0) + (w.right.scroll:IsShown() and w.right.fixed or 0)
		T.ok(both <= 760, tab .. ": " .. both .. " of 760")
	end
	Try(Market({}), "profit")
end)

-- FAULT: Cards.Title's old heights; a second poster with a large name; a doc's "title" text beside a large one.
T.case("S15b no text over 18 high, and at most one of 18 on a page", function()
	local met = {}
	local function Look(w, tab, what)
		w.Tab(tab)
		local over, large = Large(w)
		T.eq(table.concat(over, " | "), "", what .. ", " .. tab .. ": over 18")
		T.ok(#large <= 1, what .. ", " .. tab .. ": one large text, not " .. #large .. ": " .. table.concat(large, " | "))
		-- (The design's table of large texts: "Queue, Recipes | none".)
		if tab == "queue" or tab == "recipes" then T.eq(table.concat(large, " | "), "", what .. ", " .. tab .. ": no text of 18") end
		if large[1] then met[tab] = true end
	end
	for _, s in ipairs(STATES) do
		local w = World(s[3]())
		for _, tab in ipairs(TABS) do Look(w, tab, s[1]) end
	end
	local w = World(Queued())
	w.memory.from = "queue"
	for _, tab in ipairs(TABS) do Look(w, tab, "a queue") end
	Look(Market({}), "profit", "Profit")
	-- (The design's: the step's name, the materials' total, the best profit.)
	T.ok(met.route and met.materials and met.profit, "Route, Materials and Profit have theirs")
end)

-- ---- two quick clicks on the queue ---------------------------------------------------------------------------------------
-- FAULT: the card's key its recipe (e.spell): the second click of a double click opens the next entry of the same recipe.
T.case("S16 a queue card pressed twice while the queue moves up under it: the entry that came there takes no press at once", function()
	local w = World({ setup = function(w)
		w.ns.Queue.Add(SHIRT, 10)
		w.ns.Queue.Add(SHIRT, 6, { route = { line = LINE, from = 150, to = 165 } })
		w.ns.Queue.SetView("all")
	end })
	w.ctx.pick = function(spell, e) Log("pick", spell, e and e.count) end
	w.Tab("queue")
	local list = w.char.queue
	T.eq(#list, 2, "(two entries for one recipe)")
	local card = Find(w, { "Spell " .. SHIRT, "x 10" })
	T.ok(card, "the first entry's card")
	Press(card)
	T.eq(table.concat(LOG, "\n"), "pick " .. SHIRT .. " 10", "pressed: the first entry")
	-- (Crafted, or removed: the second moves up.)
	w.ns.Queue.Remove(list[1])
	w.Tab("queue")
	T.eq(Find(w, { "Spell " .. SHIRT, "x 6" }), card, "(the second entry's card is that same frame now)")
	LOG = {}
	Quick(card)
	Quick(card, "RightButton")
	T.eq(#LOG, 0, "at once: nothing, left or right")
	Press(card)
	T.eq(table.concat(LOG, "\n"), "pick " .. SHIRT .. " 6", "a second later: the second entry")
end)

-- ---- the graph of a step's chances (the owner, 2026-12-22: its drag "works on Bold not standard") ---------------------------
-- Step 1 at skill 160, by hand, as in test_look_bold's B5: orange from 145, yellow 155, green 170, gray 185; a point is sure
-- below 155, then (185 - skill) of 30. Crafts to 165 are 1 / chance for each point, summed and rounded up. The graph goes from the
-- first color to 5 past gray: 145 to 190, 45 points, on the right column's 379 less a margin of 14 at each side: 351.
local FIRST, POINTS, ACROSS = 145, 45, 351
local function Graph(skill)
	local plan = PG.Plan()
	plan.skill = skill or 160
	local w = World({ plan = plan, setup = function(w)
		w.known[3839] = true
		-- (Bold's own choices in the options: Standard has the graph and the cards whatever they say.)
		GAME.settings.cardChance, GAME.settings.cardMaterials = "blocks", "wall"
		w.R.CraftsFrom = function(_, st, s)
			if s >= st.to then return 0 end
			return w.ns.RouteGuide.Crafts(CHANCE[st.spell], math.max(s, st.from), st.to)
		end
	end })
	w.Tab("route")
	return w
end
-- Its mouse frame; nil: no graph on show.
local function Plot(w)
	for _, o in ipairs(ALL) do if o.scripts.OnMouseDown and o:IsVisible() and Under(o, w.frame) then return o end end
end
local function Named(w, text)
	for _, e in ipairs(Frames(w)) do
		if rawget(e.frame, "FitWidth") and Live(e.frame) and e.texts[1] == text then return e.frame end
	end
end
local function PressNamed(w, text)
	local b = Named(w, text)
	T.ok(b, "to press: " .. text)
	Press(b)
end
local function Middle(s) return (s - FIRST + 0.5) * ACROSS / POINTS end
local function To(s) CURSOR = 100 + Middle(s) end
-- What it says for one skill: chance, skill and color, crafts to the step's end (nil: nothing said of them); and its marker there.
local function Says(w, what, chance, head, crafts)
	local found
	for _, e in ipairs(Frames(w)) do for _, t in ipairs(e.texts) do if t == head then found = e end end end
	T.ok(found, what .. ": " .. head)
	if not found then return end
	local pct, line = false, nil
	for _, t in ipairs(found.texts) do
		if t == chance then pct = true end
		if t:find("^To Skill %d") then line = t end
	end
	T.ok(pct, what .. ": " .. chance)
	T.eq(line, crafts and ((crafts == 1 and "To Skill 165: About %d Craft" or "To Skill 165: About %d Crafts"):format(crafts)) or nil, what .. ": crafts")
end
local function MarkerAt(w, what, s)
	local plot, marker = Plot(w), nil
	for _, o in ipairs(ALL) do if o.kind == "Frame" and plot and o.parent == plot and o:IsVisible() then marker = o end end
	T.ok(marker, what .. ": a marker")
	local x = marker and marker.points[1] and marker.points[1][4]
	T.ok(type(x) == "number" and math.abs(x - Middle(s)) < 0.01, ("%s: the marker over %d, at %.2f, not %s"):format(what, s, Middle(s), tostring(x)))
	-- (The number on it.)
	local flag
	for _, e in ipairs(Frames(w)) do if e.frame == marker then flag = e.texts[1] end end
	T.eq(flag, tostring(s), what .. ": the marker's number")
end
-- How high a text is, on the frame that holds `texts`.
local function HighOf(w, texts, text)
	local e = Together(Frames(w), texts)
	for _, o in ipairs(ALL) do
		if e and o.kind == "FontString" and o.parent == e.frame and o:IsVisible() and PG.Plain(rawget(o, "textValue")) == text then
			return rawget(o, "px") or w.ns.Doc.SIZES[rawget(o, "sizeName") or "body"]
		end
	end
end

-- FAULT: Standard's columns without a mouse again; the point beside the mouse's; the drag kept after the button is up.
T.case("S17 the graph, pressed and dragged: marker, chance, skill and crafts follow the mouse, and stay when it is let go", function()
	local w = Graph()
	local plot = Plot(w)
	T.ok(plot, "a graph with a mouse, in Standard")
	T.ok(plot:IsMouseEnabled(), "it takes the mouse")
	T.ok(Under(plot, w.right.child), "on the right, with the step")
	T.ok(math.abs(plot.w - ACROSS) < 0.01, "the column's width less its margins: " .. tostring(plot.w))
	T.eq(plot.h, 40, "40 high")
	Says(w, "at first", "83.3%", "Current: 160 · Yellow", 7)
	MarkerAt(w, "at first", 160)
	To(170)
	DOWN = true
	plot.scripts.OnMouseDown(plot, "RightButton")
	Says(w, "the right button", "83.3%", "Current: 160 · Yellow", 7)
	plot.scripts.OnMouseDown(plot, "LeftButton")
	Says(w, "pressed", "50.0%", "Skill 170 · Green", nil)
	MarkerAt(w, "pressed", 170)
	for _, at in ipairs({ { 164, "70.0%", "Skill 164 · Yellow", 2 }, { 150, "100%", "Skill 150 · Orange", 17 }, { 161, "80.0%", "Skill 161 · Yellow", 6 } }) do
		To(at[1])
		plot.scripts.OnUpdate(plot, 0.02)
		Says(w, "dragged", at[2], at[3], at[4])
		MarkerAt(w, "dragged", at[1])
	end
	-- (Past both ends, far outside the graph: its first and its last point.)
	CURSOR = -4000
	plot.scripts.OnUpdate(plot, 0.02)
	Says(w, "past the left end", "100%", "Skill 145 · Orange", nil)
	MarkerAt(w, "past the left end", 145)
	CURSOR = 9000
	plot.scripts.OnUpdate(plot, 0.02)
	Says(w, "past the right end", "0%", "Skill 189 · Gray", nil)
	MarkerAt(w, "past the right end", 189)
	To(164)
	plot.scripts.OnUpdate(plot, 0.02)
	DOWN = false
	To(150)
	plot.scripts.OnUpdate(plot, 0.02)
	T.eq(plot.scripts.OnUpdate, nil, "let go: nothing runs")
	Says(w, "let go", "70.0%", "Skill 164 · Yellow", 2)
	MarkerAt(w, "let go", 164)
	GAME.now = GAME.now + 5
	w.Tab("route")
	Says(w, "drawn again later", "70.0%", "Skill 164 · Yellow", 2)
	MarkerAt(w, "drawn again later", 164)
	T.eq(#LOG, 0, "nothing queued, bought or switched")
	T.noErrors("the drag")
end)

-- FAULT: a redraw that ends the drag, or sends the marker home; one that goes on with the button up.
T.case("S17b the page drawn again during a drag: it goes on with the button down, and not with it up", function()
	local w = Graph()
	To(170)
	DOWN = true
	Plot(w).scripts.OnMouseDown(Plot(w), "LeftButton")
	w.Tab("route")
	Says(w, "drawn again", "50.0%", "Skill 170 · Green", nil)
	local plot = Plot(w)
	T.ok(plot.scripts.OnUpdate, "the button is still down: still dragged")
	To(164)
	if plot.scripts.OnUpdate then plot.scripts.OnUpdate(plot, 0.02) end
	Says(w, "dragged on", "70.0%", "Skill 164 · Yellow", 2)
	MarkerAt(w, "dragged on", 164)
	DOWN = false
	To(150)
	w.Tab("route")
	plot = Plot(w)
	T.eq(plot.scripts.OnUpdate, nil, "drawn again with the button up: no drag")
	Says(w, "the button up", "70.0%", "Skill 164 · Yellow", 2)
	MarkerAt(w, "the button up", 164)
	-- (The button down again somewhere else: that isn't this drag.)
	DOWN = true
	w.Tab("route")
	T.eq(Plot(w).scripts.OnUpdate, nil, "the button pressed elsewhere: no drag")
	-- (Another tab, and back: the graph was hidden, so its drag ended.)
	Plot(w).scripts.OnMouseDown(Plot(w), "LeftButton")
	w.Tab("queue")
	GAME.now = GAME.now + 1
	w.Tab("route")
	T.eq(Plot(w).scripts.OnUpdate, nil, "another tab and back: no drag")
	T.noErrors("drawn again")
end)

-- FAULT: 1 - p; the band of the next point; Current shown where the skill isn't on the graph; the marker kept for another step.
T.case("S17c -1, +1, Step Start and Current; another step begins anew", function()
	local w = Graph()
	for _, b in ipairs({ { "-1", 159, "86.7%", "Skill 159 · Yellow", 8 }, { "+1", 160, "83.3%", "Current: 160 · Yellow", 7 },
		{ "+1", 161, "80.0%", "Skill 161 · Yellow", 6 }, { "Step Start", 150, "100%", "Skill 150 · Orange", 17 },
		{ "-1", 149, "100%", "Skill 149 · Orange" }, { "Current", 160, "83.3%", "Current: 160 · Yellow", 7 } }) do
		PressNamed(w, b[1])
		Says(w, b[1], b[3], b[4], b[5])
		MarkerAt(w, b[1], b[2])
	end
	for _, end_ in ipairs({ { "-1", 145 }, { "+1", 189 } }) do
		for _ = 1, 50 do PressNamed(w, end_[1]) end
		MarkerAt(w, end_[1] .. " fifty times", end_[2])
	end
	T.eq(#LOG, 0, "the marker does nothing but show")
	-- (Orange from 160, the other step's first point; the step itself starts at 165.)
	Press(Find(w, { "Spell 8762", "165-190" }))
	Says(w, "another step", "100%", "Current: 160 · Orange", nil)
	PressNamed(w, "+1")
	Press(Find(w, { "Spell 3839", "150-165" }))
	Says(w, "the first step again", "83.3%", "Current: 160 · Yellow", 7)
	-- At skill 150 the second step's graph begins past the player's: it starts at the step's own start, with no Current.
	w = Graph(150)
	T.ok(Named(w, "Current"), "(the current step has its Current)")
	Press(Find(w, { "Spell 8762", "165-190" }))
	local e = Together(Frames(w), { "Skill 165 · Orange" })
	T.ok(e and Holds(e, "100%"), "a step past the player's skill: from its start")
	T.eq(Named(w, "Current"), nil, "no Current where it isn't on the graph")
	for _, text in ipairs({ "-1", "+1", "Step Start" }) do T.ok(Named(w, text), "still there: " .. text) end
end)

-- FAULT: Bold's choice buttons or blocks here; its label under the heading; the step's name as large as the chance; an empty graph.
T.case("S17d its heading and no label, no Graph or Blocks; the step's name 15 beside a graph, 18 without one", function()
	local w = Graph()
	T.ok(Together(Frames(w), { "Chance by Skill Point" }), "its heading")
	T.ok(not Together(Frames(w), { "Chance of Skill Up" }), "no second name for it")
	for _, text in ipairs({ "Graph", "Blocks" }) do T.eq(Named(w, text), nil, "no button " .. text) end
	T.eq(HighOf(w, { "Step 1 of 2", "Spell 3839" }, "Spell 3839"), 15, "the step's name")
	T.eq(HighOf(w, { "Current: 160 · Yellow", "83.3%" }, "83.3%"), 18, "the chance")
	for _, known in ipairs({ true, false }) do
		local what = known and "its colors known, not its chances" or "nothing known"
		w = World({ setup = function(own)
			own.R.Kept = function() return { plan = own.plan, ctx = { guide = { recipes = {} } } } end
			own.ns.Calc.ChanceAt = Nothing
			own.ns.Calc.Thresholds = known and function() return { 145, 155, 170, 185 } end or Nothing
		end })
		w.Tab("route")
		T.eq(Plot(w), nil, what .. ": no graph")
		T.ok(not Together(Frames(w), { "Chance by Skill Point" }), what .. ": no heading over nothing")
		for _, text in ipairs({ "-1", "+1", "Step Start", "Current" }) do T.eq(Named(w, text), nil, what .. ": no button " .. text) end
		T.eq(HighOf(w, { "Step 1 of 2", "Spell 3839" }, "Spell 3839"), 18, what .. ": the step's name")
		T.noErrors(what)
	end
end)

-- ---- S18: the queue's materials, a block each (Development/Design/queue-rows.md; the block alone: test_look_cards K17) ------------
do
	-- The blocks on show, from the top; and the grounds on the right column, a block's or not.
	local function Blocks(w)
		local pool, out = w.right.pools["look:Material"], {}
		for _, f in ipairs(pool and pool.list or {}) do if f:IsVisible() then out[#out + 1] = f end end
		table.sort(out, function(a, b) return a.points[1][5] > b.points[1][5] end)
		return out
	end
	local function Grounds(w)
		local out = {}
		for _, o in ipairs(ALL) do
			-- (The fills: VALUE at 0.10 here; nothing else on this page has one.)
			local c = o.kind == "Texture" and rawget(o, "color")
			if c and c[4] == 0.1 and o:IsVisible() and Under(o, w.right.child) then out[#out + 1] = o end
		end
		return out
	end
	-- A block as the player reads it: name, count, the line under it with its breaks as the dots between two facts again.
	local function Read1(f)
		local function Of(fs) return fs:IsShown() and (PG.Plain(rawget(fs, "textValue")):gsub("\n", " · ")) or "" end
		return Of(f.title) .. " | " .. Of(f.right) .. " | " .. Of(f.sub)
	end
	local function Today(w)
		local out, on = {}, false
		for _, e in ipairs(w.Today("queue").items) do
			if e.kind == "heading" then on = e.text:find("^Materials for") ~= nil end
			if on and e.kind == "row" and (e.right or ""):find("^%d+ / %d+$") then out[#out + 1] = e.left .. " | " .. e.right .. " | " .. (e.sub or "") end
		end
		return out
	end
	local function Q(style, change)
		local w = World(Queued(change))
		GAME.settings.cardStyle, GAME.settings.cardMaterials, GAME.settings.cardChance = style, "lanes", "graph"
		w.Tab("queue")
		return w, Blocks(w)
	end

	for _, style in ipairs({ "standard", "bold" }) do
		-- FAULT: m.held or m.need of another row; parts of the lane; the blocks in another order; a plain row left beside them.
		T.case("S18.1 " .. style .. ": a block for each material, with today's name, count, words and order; by hand too", function()
			local w, blocks = Q(style)
			local want, got = Today(w), {}
			for i, f in ipairs(blocks) do got[i] = Read1(f) end
			T.eq(#want, 4, "(four materials)")
			T.eq(table.concat(got, "\n"), table.concat(want, "\n"), "as on today's page")
			T.eq(#Grounds(w), 4, "a ground each, none besides")
			-- (10 shirts and 5 flasks, 10 cloth held: 30 cloth, 20 thread, 20 vials, 5 gems. The words by CLAUDE_TEAM/TEXT_STANDARD.md, part 2.)
			for _, line in ipairs({ "Item 2589 | 10 / 30 | Buy On AH 20 · Total AH Estimate: 600c", "Item 2320 | 0 / 20 | Buy From Vendor 20 · Total Vendor Price: 200c",
				"Item 3371 | 0 / 20 | Buy From Vendor 5 · Buy On AH 15 · Total Vendor Price: 20c · Total AH Estimate: 135c", "Item 7777 | 0 / 5 | Buy 5 · No Price Yet" }) do
				local said = false
				for _, t in ipairs(got) do said = said or t == line end
				T.ok(said, "a block: " .. line)
			end
			for i, f in ipairs(blocks) do
				if blocks[i + 1] then T.eq(-blocks[i + 1].points[1][5] + f.points[1][5] - f.h, 3, "3 between block " .. i .. " and the next") end
			end
			T.noErrors(style)
		end)

		-- FAULT: the total as a block too; its rule without a total.
		T.case("S18.2 " .. style .. ": the total under them, 6 after the last, a rule and a row without a ground; nothing to buy: neither", function()
			local w, blocks = Q(style)
			local function Rules()
				local out = {}
				for _, o in ipairs(ALL) do if o.kind == "Texture" and o.parent == w.right.child and o.h == 1 and o:IsVisible() then out[#out + 1] = o end end
				return out
			end
			local last, rules, row = blocks[#blocks], Rules(), Together(Frames(w), { "Known Purchase Estimate", "955c" })
			T.ok(row, "the total's row: 600, 200, 20 and 135")
			T.eq(#rules, 1, "one rule")
			-- (Doc's rule draws itself 2 down.)
			T.eq(-rules[1].points[1][5] - (-last.points[1][5] + last.h), 8, "6 after the last block, and the rule's own 2")
			for _, o in ipairs(Grounds(w)) do T.ok(o.parent ~= row.frame, "no ground on it") end
			w, blocks = Q(style, function(own) own.have = { [CLOTH] = { bags = 30 }, [THREAD] = { bags = 20 }, [VIAL] = { bags = 20 }, [GEM] = { bags = 5 } } end)
			T.eq(#blocks, 4, "all held: a block each still")
			T.eq(#Rules(), 0, "no rule")
			T.ok(not Together(Frames(w), { "Purchase" }), "no total")
		end)

		-- FAULT: `m.done` not asked for one of the two inks; finished ones left out or put last.
		T.case("S18.3 " .. style .. ": a finished one keeps its place and its ground, its count and words in their quiet colors", function()
			local w = World(Queued(function(own) own.have[THREAD] = { bags = 5, bank = 20 } end))
			GAME.settings.cardStyle = style
			w.Tab("queue")
			-- (What the block is told: every color is white in this file. That it paints them so: test_look_cards K17.9.)
			local blocks, inks = Blocks(w), {}
			for _, f in ipairs(blocks) do
				local id, count, line = Read1(f):match("^Item (%d+)[^|]* | (.-) | (.*)$")
				if id then inks[tonumber(id)] = { f.spec.rightInk, f.spec.partsInk, count, line } end
			end
			local done, other = inks[THREAD], inks[CLOTH]
			T.ok(done and done[1] == "GOOD" and done[2] == "TEXT", "20 thread held, most in the bank: GOOD and TEXT")
			T.ok(done and done[3] == "20 / 20" and done[4] == "In Bank 20", "its words: " .. tostring(done and done[3]) .. " | " .. tostring(done and done[4]))
			T.ok(other and other[1] == "WARN" and other[2] == "WARN", "cloth still to buy: WARN both")
			local want, got = Today(w), {}
			for i, f in ipairs(blocks) do got[i] = Read1(f) end
			T.eq(table.concat(got, "\n"), table.concat(want, "\n"), "in today's order")
			T.eq(#Grounds(w), #blocks, "a ground each")
		end)

		-- FAULT: blocks without counts before the holdings are known.
		T.case("S18.4 " .. style .. ": holdings not known yet: today's plain rows, no block; known: blocks", function()
			local known = false
			local w = World(Queued(function(own)
				local costs = own.ns.Shop.QueueCosts
				own.ns.Shop.QueueCosts = function(...) if known then return costs(...) end end
			end))
			GAME.settings.cardStyle = style
			w.Tab("queue")
			T.eq(#Blocks(w), 0, "no block")
			T.eq(#Grounds(w), 0, "no ground")
			T.ok(Together(Frames(w), { "Item 2589", "10 / 30" }), "the plain row")
			known = true
			w.Tab("queue")
			T.eq(#Blocks(w), 4, "known: four blocks")
			T.eq(#Grounds(w), 4, "a ground each")
			known = false
			w.Tab("queue")
			T.eq(#Blocks(w) + #Grounds(w), 0, "not known again: none left")
		end)

		-- FAULT: the blocks hidden by the page in place of by the doc.
		T.case("S18.5 " .. style .. ": another tab, fewer materials, the queue empty, the other style: no block left over", function()
			local w = Q(style)
			for _, tab in ipairs({ "materials", "route", "recipes" }) do
				w.Tab(tab)
				T.eq(#Blocks(w), 0, tab .. ": no block")
				T.eq(#Grounds(w), 0, tab .. ": no ground")
			end
			w.ns.Queue.Remove(w.char.queue[1])
			w.Tab("queue")
			T.eq(#Blocks(w), 2, "the flasks alone: vials and gems")
			T.eq(#Grounds(w), 2, "two grounds")
			GAME.settings.cardStyle = style == "bold" and "standard" or "bold"
			w.Tab("queue")
			T.ok(#Blocks(w) == 2 and #Grounds(w) == 2, "the other style: the same two")
			w.ns.Queue.Remove(w.char.queue[1])
			w.Tab("queue")
			T.eq(#Blocks(w) + #Grounds(w), 0, "nothing queued: none")
		end)
	end
end

return T.done()
