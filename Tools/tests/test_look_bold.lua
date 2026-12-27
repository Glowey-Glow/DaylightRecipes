-- Card Look (Preview), slice 4: the Bold pages against today's and against Standard, from CLAUDE_TEAM/REVAMP_BUILD_PLAN.md,
-- part 4, column Bold, and its part "DDS-01". The world, the readers and the states are test_look_standard.lua's (a test
-- file can't load another); a change there belongs here too.
-- What Bold says in a place of its own, and how it is found here:
--   a step's row    its stop on the road: name, skills and cost in its tooltip; pressed, its poster
--   a rank's row    its flag: words and fee on it, the place in its tooltip; pressed, its card
--   the chances     the graph, a point at a time, or the blocks
-- Everything is found by its words and by being pressed or hovered, never by a page's inner names. Figures by hand.
--   B1 states        B2 the same amounts as Standard   B3 presses          B4 the road
--   B5 the graph     B6 no chance known                B7 kept choices     B8 materials, the route
--   B9 the queue's   B10 Standard to Bold and back     B11 Profit           B12 the compact sizes
--   B13 how many materials are ready, said once        B14 a heading with its button on the same line
--   R-B1 to R-B10    the repairs B1 to B10 of the plan's part "DDS-01", by its own numbers; in Standard, Lanes and Wall where
--                    they are a material's (B5: test_look_standard S14; B7 and B9 on the pieces: test_look_cards)
-- Not here: the window around the pages and the saved table itself (test_look_shell), the pieces alone (test_look_cards),
-- how any of it looks, and what only the game can show.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LINE, ALCHEMY = 197, 171
-- (B3 makes a world for every press: each file is read once and run anew for each, as mocks_page.lua's Load runs it.)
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
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		if k == "GetUnboundedStringWidth" then return function(self) return 6 * #PG.Plain(rawget(self, "textValue")) end end
		-- (Kept for the material's icon: its check, and the gray copy of what isn't there. R-B1.)
		if k == "SetAtlas" then return function(self, atlas) rawset(self, "atlasName", atlas) end end
		if k == "SetDesaturated" then return function(self, on) rawset(self, "grayed", on == true) end end
		-- (A text's own height, where it was given one: B12.)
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

local function Widgets(ns)
	ns.API.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	ns.API.Menu = function(_, keys, _, _, fn)
		Log("menu", keys)
		ns.menu = fn
	end
	ns.Pad.Into, ns.Pad.Skip = Nothing, Nothing
	ns.SecureOver = { Arm = function(b, fn) rawset(b, "armed", fn) end, Hide = Nothing, HideIn = Nothing, Place = Nothing }
end

-- The look's two docs and its tabs, drawn as Modules/Look.lua's DrawPage does, in the style w.bold says.
local function Tabs(w)
	local ns = w.ns
	w.frame = CreateFrame("Frame", nil, UIParent)
	w.bar = CreateFrame("Frame", nil, w.frame)
	w.left, w.right = ns.Doc.New(w.frame, { redraw = Nothing }), ns.Doc.New(w.frame, { redraw = Nothing })
	ns.Look = { WIDE = 760, LEFT = 400, RIGHT = 360, Memory = function() return w.memory end }
	ns.WinList = { DetailPage = function(d) d:Line("(the recipe's page)") end }
	-- (Which pieces a tab put side by side since w.drawn was last emptied: what proves that Wall or Blocks is drawn, not only set.)
	w.drawn = {}
	local Row = ns.Cards.Row
	ns.Cards.Row = function(d, list, ...)
		local on = w.drawn[w.tab or "?"] or {}
		w.drawn[w.tab or "?"] = on
		for _, e in ipairs(list) do on[e[1]] = true end
		return Row(d, list, ...)
	end
	-- (Every fold of a doc open, on today's doc and the look's alike.)
	function w.Open(d) d.state.fold = setmetatable({}, { __index = function() return true end }) end
	function w.Style(bold)
		w.bold = bold
		GAME.settings.cardStyle = bold and "bold" or "standard"
	end
	function w.Tab(tab)
		ns.Win.tab, w.tab = tab, tab
		local bold = w.bold == true
		local page = tab == "route" and (bold and ns.LookRoad or ns.LookRoute) or tab == "materials" and ns.LookMaterials
			or tab == "profit" and ns.LookProfit or ns.LookBook
		local cols = page.Columns(tab, bold)
		local wide = cols > ns.Look.WIDE - 100
		w.wide = wide
		local left, right = tab ~= "recipes" and w.left or nil, not wide and w.right or nil
		w.left.fixed, w.right.fixed = cols, wide and 360 or 760 - cols - 1
		w.left.scroll:SetShown(left ~= nil)
		w.right.scroll:SetShown(right ~= nil)
		for _ = 1, 2 do
			if left then left:Begin() end
			if right then right:Begin() end
			page.Draw(left and ns.Cards.Fit(left), right and ns.Cards.Fit(right), w.ctx, bold)
			if not (left and left:Redo()) then break end
		end
		if left then left:Finish() end
		if right then right:Finish() end
		if tab ~= "profit" then ns.Cards.Bar(w.bar, w.ctx, bold) end
	end
	w.ctx.redraw = function() if w.tab then w.Tab(w.tab) end end
end

-- o: plan (a plan, or { why = }), setup(w), closed (folds as they come), standard (that style), memory (what the pages keep), materials
-- and chance (the options' Materials View and Chance View, their settings' values; left out: the defaults, lanes and graph);
-- what setup may set on w before a draw: w.have[itemID] = { bags, bank, mail }, w.known[spell], w.R (the route), w.ns.
local function World(o)
	o = o or {}
	ALL, EVENTS = {}, {}
	SHIFT, CURSOR, DOWN = false, 0, false
	local ns = {}
	GAME.settings = { useAH = true, newLayout = true, cardLook = true, cardStyle = "bold", window = "recipes", routeGather = false,
		cardMaterials = o.materials or "lanes", cardChance = o.chance or "graph" }
	GAME.bags, GAME.vendorPrice, GAME.reagents, GAME.on = {}, {}, nil, {}
	Bootstrap(ns)
	Widgets(ns)
	local w = { ns = ns, plan = o.plan or PG.Plan(), have = {}, known = {}, memory = o.memory or { from = "route" }, ctx = {} }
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
		"Modules/LookRoute.lua", "Modules/LookRoad.lua", "Modules/LookMaterials.lua", "Modules/LookBook.lua", "Modules/LookProfit.lua" }) do PG.Load(ns, file) end
	GAME.db.prices["Realm-A"] = { items = { [CLOTH] = { p = 30, t = GAME.clock, q = 50 }, [VIAL] = { p = 9, t = GAME.clock, q = 50 } } }
	GAME.vendorPrice = { [THREAD] = 10, [VIAL] = 4 }
	Calc.Forget()
	Tabs(w)
	w.Style(not o.standard)
	if not o.closed then
		w.Open(w.left)
		w.Open(w.right)
	end
	if o.setup then o.setup(w) end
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

-- A press the player can make: a lit button, a card with something to do, a row's secure stand-in.
local function Live(o)
	if rawget(o, "FitWidth") then return o.enabled ~= false end
	local spec = rawget(o, "o")
	return rawget(o, "armed") ~= nil or rawget(o, "onClick") ~= nil or (type(spec) == "table" and (spec.onClick or spec.shift) ~= nil)
end
-- (A second later than the one before: never the second press of a double click.)
local function Press(b, button)
	GAME.now = GAME.now + 1
	if rawget(b, "armed") then Log("secure", b.armed()) return end
	b.scripts.OnClick(b, button or "LeftButton")
end
-- The press on show with all of `texts` on it; Named: the button that reads just `text`.
local function Find(w, texts)
	for _, e in ipairs(Frames(w)) do
		if e.frame.kind == "Button" and Live(e.frame) then
			local all = true
			for _, text in ipairs(texts) do all = all and Holds(e, text) end
			if all then return e.frame end
		end
	end
end
local function Named(w, text)
	for _, e in ipairs(Frames(w)) do
		if rawget(e.frame, "FitWidth") and Live(e.frame) and e.texts[1] == text then return e.frame end
	end
end
local function PressNamed(w, text, what)
	local b = Named(w, text)
	T.ok(b, (what or "to press") .. ": " .. text)
	Press(b)
end

-- Whether a tab's page was drawn with a piece (w.drawn, above); Fresh: drawn anew, and only that draw counted.
local function Drew(w, tab, piece) return (w.drawn[tab] or {})[piece] == true end
local function Fresh(w, tab)
	w.drawn = {}
	w.Tab(tab)
end
-- The choices of the options that were buttons in the window: none may be one again, on the tab on show.
local CHOICES = { "Card Look", "Standard", "Bold", "Lanes", "Wall", "Graph", "Blocks" }
local function NoChoices(w, what)
	for _, e in ipairs(Frames(w)) do
		for _, word in ipairs(CHOICES) do T.ok(not (rawget(e.frame, "FitWidth") and e.texts[1] == word), what .. ": no button " .. word) end
	end
end

-- What hovering a frame says.
local function Tip(b)
	TIP.lines = {}
	if b.scripts.OnEnter then b.scripts.OnEnter(b) end
	local lines = TIP.lines
	if b.scripts.OnLeave then b.scripts.OnLeave(b) end
	TIP.lines = {}
	return lines
end
-- The road's stops and flags, by what their tooltips say: a step its place, a rank or a gap its skill.
local function Road(w)
	local road = { stops = {}, flags = {}, gaps = {} }
	for _, o in ipairs(ALL) do
		if o.kind == "Button" and not rawget(o, "FitWidth") and o:IsVisible() and Under(o, w.frame) and not Under(o, w.bar) then
			local lines = Tip(o)
			local second = lines[2] or ""
			local e = { frame = o, texts = lines }
			if second:find("^Step %d+ of %d+") then road.stops[#road.stops + 1] = e
			elseif second:find("^Skill %d+%-%d+$") then road.gaps[#road.gaps + 1] = e
			elseif second:find("^Skill %d+$") then road.flags[#road.flags + 1] = e end
		end
	end
	return road
end
local function Stop(w, name, range)
	local e = Together(Road(w).stops, { name, range })
	T.ok(e, "a stop for " .. name .. ", " .. range)
	return e.frame
end

-- Several tabs, drawn one after the other; the road's tooltips and each rank's card with them.
local function Read(w, tabs)
	local out = {}
	for _, tab in ipairs(tabs) do
		w.Tab(tab)
		Frames(w, out)
		if w.bold and tab == "route" then
			local road = Road(w)
			for _, list in ipairs({ road.stops, road.gaps, road.flags }) do for _, e in ipairs(list) do out[#out + 1] = e end end
			for i = 1, #road.flags do
				Press(Road(w).flags[i].frame)
				Frames(w, out)
				Press(Road(w).flags[i].frame)
			end
		end
	end
	return out
end

-- ---- today's page against it -------------------------------------------------------------------------------------
-- Today's words the look has under another name, and headings of lists that are pictures now.
local SAME = { ["A Cheaper Route Saves"] = "Cheaper Route Saves", ["Total Materials"] = "Materials Needed",
	["Short of materials for the next one: see below."] = "Materials Needed" }
local GONE = { ["Steps"] = true, ["Across the Route"] = true, ["No Switch Applied"] = true }
-- A step row's short words, as the poster and the rows under it have them.
local STEP = { ["Buy Pattern"] = { "Learn Pattern" }, ["Cost Estimate"] = { "Total Purchase Estimate", "Still to Buy (Estimate)" },
	["Known Cost"] = { "Known Purchase Cost", "Still to Buy (Known Prices)" },
	["Known Cost Estimate"] = { "Known Purchase Estimate", "Still to Buy (Known, Estimate)" } }

-- What the amount of a step that isn't picked is, in its stop's own tooltip beside the amount. With no amount: No Price Yet.
local function LaterStop(e, seen, what)
	local range, name = e.left:match("^(%d+%-%d+)  (.+)$")
	for _, part in ipairs(Split(e.sub)) do
		if part == "Cost Estimate" or part:find("^Known Cost") then
			local said = false
			for _, s in ipairs(seen) do
				local place = s.texts[2] or ""
				if s.texts[1] == name and place:find("^Step %d+ of %d+ · Skill ") and In(place, range) and (not e.right or Holds(s, e.right)) then
					for _, word in ipairs(e.right and STEP[part] or { "No Price Yet" }) do said = said or Holds(s, word) end
				end
			end
			T.ok(said, what .. ": in the tooltip of the stop " .. name .. ", " .. range .. ", with its amount: " .. part)
		end
	end
end

local function Compare(d, seen, what)
	local function Need(texts, of)
		T.ok(Together(seen, texts), what .. ": " .. of .. ": not found together: " .. table.concat(texts, " | "))
	end
	local function Any(list, of)
		local found = false
		for _, text in ipairs(list) do found = found or Together(seen, { text }) ~= nil end
		T.ok(found, what .. ": " .. of .. ": none of: " .. table.concat(list, " | "))
	end
	local function Each(text, of)
		for _, part in ipairs(Split(SAME[text] or text)) do
			if part == "Chance by Skill Point" then
				Any({ part, "Chance of Skill Up" }, of)
			elseif not GONE[part] then
				Need({ part }, of)
			end
		end
	end
	local function Step(e)
		for _, part in ipairs(Split(e.sub)) do
			if not Together(seen, { part }) then
				local n, other = part:match("^(.+) Crafts?$"), part:match("^Or Craft: (.+)$")
				if n then
					Need({ "Crafts", n }, "a step")
				elseif other then
					Need({ "Or Craft Instead" }, "a step")
					Need({ other }, "a step")
				elseif part:find("^Known Cost") and not e.right then
					Need({ "No Price Yet" }, "a step")
				else
					Any(STEP[part] or { part }, "a step")
				end
			end
		end
	end
	local rows = 0
	for _, e in ipairs(d.items) do
		-- (The chances skill by skill are the graph's: B5.)
		if e.kind == "row" and not GONE[e.left] and not e.left:find("^Skill %d") then
			rows = rows + 1
			local range, name = e.left:match("^(%d+%-%d+)  (.+)$")
			local entry, n = e.left:match("^(.+) x (%d+)$")
			local want = range and { range, name } or entry and { entry, "x " .. n } or Split(SAME[e.left] or e.left)
			if e.right and e.right ~= "" then want[#want + 1] = e.right end
			Need(want, "a row")
			-- (A step's other words are on its poster once it is picked; what its amount is, on its stop before that.)
			if e.sub and range then
				if e.marked then Step(e) else LaterStop(e, seen, what) end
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

-- ---- the states (test_look_standard.lua's) --------------------------------------------------------------------------
-- By hand: 28 of 4306 at 1000 and 12 of 2321 at 1000 are step 1's 40000, 60 of 4306 at 1400 step 2's 84000: 124000, the
-- plan's own Still to Buy. 2321 is the Auction House's.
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

-- ---- B1: the states ------------------------------------------------------------------------------------------------
-- FAULT: leave out any one part of a page (P.Bags, P.Totals, the road's flags...); a wrong amount or label on a stop, a lane
-- or a tile; "0" for no price; a tab that errors without a plan; Estimate or Known lost from the tooltip of a stop not picked.
local MET = {}        -- how many states each view was drawn in
for _, s in ipairs(STATES) do
	for _, view in ipairs({ { chance = "graph", materials = "lanes" }, { chance = "blocks", materials = "wall" } }) do
		local blocks = view.chance == "blocks"
		local as = blocks and "Blocks and Wall" or "Graph and Lanes"
		T.case("B1 " .. s[1] .. ", " .. as .. ": all of today's Route page is on Bold's tabs", function()
			local o = s[3]()
			o.memory, o.chance, o.materials = { from = "route" }, view.chance, view.materials
			local w = World(o)
			local d = w.Today("route")
			T.ok(d:Has(s[2]), "(today's page says " .. s[2] .. ")")
			local seen = Read(w, { "route", "materials", "spec" })
			T.ok(not Drew(w, "route", blocks and "Graph" or "Blocks"), "the chances as picked in the options")
			T.ok(not (blocks and Drew(w, "materials", "Lane")), "the materials as picked in the options")
			for _, e in ipairs({ { "route", blocks and "Blocks" or "Graph" }, { "materials", blocks and "Tile" or "Lane" } }) do
				if Drew(w, e[1], e[2]) then MET[as .. e[2]] = (MET[as .. e[2]] or 0) + 1 end
			end
			Compare(d, seen, s[1])
			NoZero(seen, s[1])
			w.memory.from = "queue"
			for _, tab in ipairs(TABS) do
				w.Tab(tab)
				NoChoices(w, s[1] .. ", " .. tab)
			end
			T.noErrors(s[1])
		end)
	end
end
-- (Without this the cases above could pass on the defaults alone, as they would have with the choice still written where nothing
-- reads it. A state without a step or a plan has no chances and no materials: more than half have both.)
-- FAULT: LookRoad or LookMaterials reads Look.Memory() for the view; a setting's key or value spelled another way in one of them.
T.case("B1a both views of the chances and of the materials were drawn in more than half of the states", function()
	for _, key in ipairs({ "Graph and LanesGraph", "Graph and LanesLane", "Blocks and WallBlocks", "Blocks and WallTile" }) do
		T.ok((MET[key] or 0) > #STATES / 2, key .. ": " .. tostring(MET[key]) .. " of " .. #STATES)
	end
end)

-- FAULT: Columns answers LEFT in Bold (the page drawn 380 or 460 wide, a right column with nothing on it).
T.case("B1b Route, Materials and Profit go across the page in Bold; Standard keeps its two columns", function()
	local w = World()
	for _, tab in ipairs({ "route", "materials" }) do
		w.Style(true)
		w.Tab(tab)
		T.ok(w.wide and w.left.width == 760 and not w.right.scroll:IsShown(), tab .. ": 760, no right column")
		w.Style(false)
		w.Tab(tab)
		T.ok(not w.wide and w.right.scroll:IsShown(), tab .. ": Standard beside it")
	end
end)

-- ---- B2: the same amounts ------------------------------------------------------------------------------------------
-- Every amount of money said on the frames, each once.
local function Amounts(seen)
	local set, out = {}, {}
	for _, e in ipairs(seen) do
		for _, t in ipairs(e.texts) do for a in t:gmatch("%f[%w]%d+c%f[%W]") do set[a] = true end end
	end
	for a in pairs(set) do out[#out + 1] = a end
	table.sort(out)
	return table.concat(out, " ")
end
-- FAULT: a cost of Bold's own reckoning (perCraft for all.cost, the need for what is to buy); an amount only one style says.
for _, s in ipairs(STATES) do
	T.case("B2 " .. s[1] .. ": every amount Standard says, Bold says, and none besides, for each step and for the materials", function()
		local function Said(standard)
			local o = s[3]()
			o.standard, o.memory, o.materials = standard, { from = "route" }, "wall"
			local w = World(o)
			local out = { route = { Amounts(Read(w, { "route" })) } }
			for i, st in ipairs(w.plan.steps or {}) do
				if st.spell and not w.ns.state.linked then
					w.ns.RoutePage.Pick(LINE, st.spell, nil, st.from)
					out.route[i + 1] = Amounts(Read(w, { "route" }))
				end
			end
			out.materials = Amounts(Read(w, { "materials" }))
			T.ok(not Drew(w, "materials", "Lane"), "(no lane)")
			if standard then
				T.ok(not Drew(w, "materials", "Tile"), "(no wall in Standard)")
			elseif out.materials ~= "" then
				T.ok(Drew(w, "materials", "Tile"), "(Bold's wall is drawn)")
			end
			return out
		end
		local std, bold = Said(true), Said(false)
		for i, want in pairs(std.route) do T.eq(bold.route[i], want, i == 1 and "Route" or "Route, step " .. (i - 1) .. " picked") end
		T.eq(bold.materials, std.materials, "Materials, as a wall")
	end)
end

-- ---- B3: presses ---------------------------------------------------------------------------------------------------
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
-- A press that reads `text`, on any of the tabs, a rank's card included. owner: the words of the row it must belong to; nil: any.
local function OnTabs(w, text, owner)
	local function Here()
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
	for _, tab in ipairs({ "route", "materials", "spec" }) do
		w.Tab(tab)
		local found = Here()
		if found then return found end
		for i = 1, tab == "route" and #Road(w).flags or 0 do
			Press(Road(w).flags[i].frame)
			found = Here()
			if found then return found end
		end
	end
end
local pressed = {}
-- FAULT: Bold's page without StepButtons; Go without its place, or to the step's first seller whichever row it stands under;
-- Check Prices reading one step's items; a secure row drawn without its spell; a switch that sets another setting.
for _, s in ipairs(STATES) do
	T.case("B3 " .. s[1] .. ": what can be pressed today can be pressed in Bold, and does the same", function()
		local items, times = World(s[3]()).Today("route").items, {}
		for _, item in ipairs(items) do
			local text = item.kind == "button" and not item.off and item.text or nil
			if text then times[text] = (times[text] or 0) + 1 end
		end
		for at, item in ipairs(items) do
			local text = item.text or item.left
			local acts = (item.kind == "button" or item.kind == "row") and not item.off and (item.onClick or item.secure)
			-- (A step's row, and the head of the current step's card: B4. Every other one, in every state it is in; of buttons
			-- that read the same, each by its own row.)
			if item.right and item.right:find("^Step %d+ of %d+$") then acts = false end
			if acts and not text:find("^%d+%-%d+  ") and text ~= "Recipe List" then
				pressed[text] = true
				local owner = (times[text] or 0) > 1 and RowOver(items, at) or nil
				local called = text .. (owner and ", under " .. owner or "")
				local was = World(s[3]())
				local e = was.Today("route").items[at]
				LOG = {}
				wipe(was.R.calls)
				if e.secure then Log("secure", e.secure()) else e.onClick("LeftButton", e) end
				local want = Reached(was)
				local w = World(s[3]())
				local found = OnTabs(w, text, owner)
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
T.case("B3 the presses met", function()
	for _, text in ipairs({ "Queue This Step", "Queue to Skill 225", "Go", "Learn Pattern", "Take Pattern", "Switch", "Yes", "No", "Buy Instead", "Keep",
		"Make", "Gather It Yourself", "Estimate", "Blacksmithing  150", "Spell 5555" }) do
		T.ok(pressed[text], "met on today's page: " .. text)
	end
end)

-- ---- B4: the road --------------------------------------------------------------------------------------------------
-- A stop's cost column: 16 wide, on the stop itself.
local function Column(stop)
	for _, o in ipairs(ALL) do if o.kind == "Texture" and o.parent == stop and o.w == 16 and o:IsVisible() then return o end end
end
local function Near(a, b, what) T.ok(type(a) == "number" and math.abs(a - b) < 0.01, what .. " (got " .. tostring(a) .. ", wanted " .. b .. ")") end

-- FAULT: costs of perCraft on the road; the training left out of the head's total; Estimate dropped, or said of step 2 as well;
-- a column scaled by the total instead of the highest.
T.case("B4.1 head, stops, columns, flags and poster by hand", function()
	local w = World({ plan = Priced() })
	local seen = Read(w, { "route" })
	local function Is(texts) T.ok(Together(seen, texts), "together: " .. table.concat(texts, " | ")) end
	Is({ "Step 1 of 2", "Leveling Path", "150-300" })
	-- (54000 + 84000 of materials, 5500 for the recipe, 10000 for Expert.)
	Is({ "Total Purchase Estimate to 190", "153500c" })
	Is({ "Total Training Cost to 190", "15500c" })
	Is({ "Largest Cost", "Spell 8762", "84000c" })
	Is({ "Train Expert", "10000c" })
	Is({ "Step 1 of 2", "Now", "Spell 3839", "Skill 150-165", "Crafts", "About 12", "Skill Gained", "+15", "Total Purchase Estimate", "54000c" })
	local road = Road(w)
	T.ok(#road.stops == 2 and #road.gaps == 1 and #road.flags == 1, "two steps, the gap, the rank")
	T.ok(Together(road.stops, { "Spell 3839", "Step 1 of 2", "150-165", "Total Purchase Estimate", "54000c", "Learn at Trainer" }), "the first stop's tooltip")
	T.ok(Together(road.stops, { "Spell 8762", "Step 2 of 2", "165-190", "Total Purchase Cost", "84000c" }), "the second's: no estimate")
	T.ok(Together(road.gaps, { "No Recipe Gives Skill Here", "190-300" }) and not Live(road.gaps[1].frame), "the gap says so and takes no press")
	T.ok(Together(road.flags, { "Train Expert", "Skill 150" }), "the rank's skill")
	-- (48 for the highest: 54000 of 84000 is 30.86.)
	Near(Column(Stop(w, "Spell 8762", "165-190")).h, 48, "step 2's column")
	Near(Column(Stop(w, "Spell 3839", "150-165")).h, 48 * 54 / 84, "step 1's column")
	T.eq(Column(road.gaps[1].frame), nil, "the gap: none")
end)

-- FAULT: `s.cost or 0` for the column; "0c" for a step without a price.
T.case("B4.2 a column for each step with a price, none without, and No Price Yet said", function()
	local plan = PG.Plan()
	local a = plan.steps[1]
	a.perCraft.cost, a.all.cost, a.all.toBuy, a.perPoint, a.perCraft.unpriced = 0, 0, 0, nil, { 4306, 2321 }
	plan.total.cost, plan.total.toBuy, plan.total.unpriced, plan.total.unpricedItems = 84000, 84000, 1, { 4306, 2321 }
	local w = World({ plan = plan })
	w.Tab("route")
	local road = Road(w)
	T.eq(Column(Stop(w, "Spell 3839", "150-165")), nil, "without a price: no column")
	T.ok(Together(road.stops, { "Spell 3839", "No Price Yet" }), "said in its tooltip")
	T.ok(Together(Frames(w), { "Step 1 of 2", "Spell 3839", "Crafts", "No Price Yet" }), "and on its poster")
	Near(Column(Stop(w, "Spell 8762", "165-190")).h, 48, "the only price: as high as they go")
	NoZero(Read(w, { "route" }), "one step without a price")
	w = World({ plan = Unpriced() })
	w.Tab("route")
	for _, e in ipairs(Road(w).stops) do T.eq(Column(e.frame), nil, e.texts[1] .. ": nothing priced, no column") end
end)

-- FAULT: a stop's press picks the recipe's first step; the poster kept on now; the picked step's rows taken from the current one.
T.case("B4.3 every stop pressed: its own step under the road, as today's page draws it", function()
	for i, name in ipairs({ "Spell 3839", "Spell 8762" }) do
		local w = World({ plan = Priced(), setup = function(w) w.known[8762] = true end })
		-- (Today's page has the current step's card and the picked one's figures on one page; the look has one after the other.)
		local seen, was = Read(w, { "route", "materials", "spec" }), w.Today("route")
		w.Tab("route")
		Press(Stop(w, name, i == 1 and "150-165" or "165-190"))
		T.ok(Together(Frames(w), { ("Step %d of 2"):format(i), name, i == 1 and "54000c" or "84000c", i == 1 and "+15" or "+25" }), name .. ": its poster")
		T.eq(#LOG, 0, name .. ": a look at it queues and buys nothing")
		-- (What the pick alone brings today must be there after the press.)
		local after, now = Read(w, { "route" }), w.Today("route")
		local news = Brought(was, now)
		if i == 2 then T.ok(#news.items > 3, "(today's page brings the picked step's own rows)") end
		Compare(news, after, name .. ", what its pick brings")
		for _, e in ipairs(after) do seen[#seen + 1] = e end
		Compare(now, seen, name .. " picked")
	end
	-- (A later step with a pattern and a station; then with a need of its own and not to be had now, too. As test_look_standard S7.)
	local later = PG.Plan()
	later.steps[2].learn, later.steps[2].station = { how = "vendor", item = PATTERN, fee = 700, npcs = { 3004 } }, 7
	later.total.patterns = 700
	for _, more in ipairs({ false, true }) do
		if more then
			later.steps[2].gapfill = true
			later.steps[2].needs = { text = "Needs Herbalism 150", items = { { item = 4306, text = "Needs Herbalism 150" } } }
		end
		local what = "a later step's pattern" .. (more and ", its need, not to be had now" or "")
		local w = World({ plan = later })
		local seen, was = Read(w, { "route", "materials", "spec" }), w.Today("route")
		w.Tab("route")
		Press(Stop(w, "Spell 8762", "165-190"))
		local after, now = Read(w, { "route" }), w.Today("route")
		local news = Brought(was, now)
		T.ok(#news.items > 3, "(today's page brings the picked step's own rows)")
		Compare(news, after, what .. ", what its pick brings")
		for _, e in ipairs(after) do seen[#seen + 1] = e end
		Compare(now, seen, what)
	end
	-- (The same recipe on two steps: the second one's own.)
	local plan = PG.Plan()
	plan.steps[2].spell = 3839
	local w = World({ plan = plan })
	w.Tab("route")
	Press(Stop(w, "Spell 3839", "165-190"))
	T.ok(Together(Frames(w), { "Step 2 of 2", "Spell 3839", "+25", "84000c" }), "the later step of the same recipe")
end)

-- FAULT: `if not current then return end` before the road; or Step without its NoStep.
T.case("B4.4 after the last step: every stop still there and pressed, a rank after them all", function()
	local plan = PG.Plan()
	plan.skill, plan.steps[3] = 190, nil
	plan.ranks = { { rank = { name = "Artisan", kind = "trainer", fee = 25000, skill = 190, cap = 190, level = 35, npcs = { 3004 } }, before = 3, at = 190 } }
	local w = World({ plan = plan, setup = function(w) w.known[3839], w.known[8762] = true, true end })
	w.Tab("route")
	T.ok(Together(Frames(w), { "No steps left." }), "said")
	T.eq(#Road(w).stops, 2, "both stops")
	T.ok(Together(Frames(w), { "Train Artisan" }), "the rank left to train is the next action")
	for i, name in ipairs({ "Spell 3839", "Spell 8762" }) do
		Press(Stop(w, name, i == 1 and "150-165" or "165-190"))
		T.ok(Together(Frames(w), { ("Step %d of 2"):format(i), name, i == 1 and "54000c" or "84000c" }), name .. ": its poster")
	end
	local flags = Road(w).flags
	T.eq(#flags, 1, "the rank's flag")
	Press(flags[1].frame)
	T.ok(Together(Frames(w), { "Train Artisan", "25000c", "Thunder Bluff", "Skill 190" }), "pressed: fee, place and skill")
end)

-- FAULT: the flag's card left open under another step; or its quest's items not drawn.
T.case("B4.5 a rank's card: opened and closed by its flag, gone with another step, its quest's items on it", function()
	local w
	for _, s in ipairs(STATES) do if s[1] == "a quest" then w = World(s[3]()) end end
	w.Tab("route")
	-- (Counted: the current step's own next action may ask for the same quest.)
	local function Items()
		local n = 0
		for _, e in ipairs(Frames(w)) do if Holds(e, "Item 12207") and Holds(e, "2/12") and Holds(e, "Estimate: 900c") then n = n + 1 end end
		return n
	end
	local before = Items()
	Press(Road(w).flags[1].frame)
	T.eq(Items(), before + 1, "pressed: what the quest asks, with its price")
	Press(Road(w).flags[1].frame)
	T.eq(Items(), before, "pressed again: closed")
	Press(Road(w).flags[1].frame)
	Press(Stop(w, "Spell 8762", "165-190"))
	T.eq(Items(), 0, "another step picked: closed")
	T.eq(#LOG, 0, "nothing queued, bought or switched")
end)

-- (A stop is 40 wide at least: 18 to a line of 732, so two lines hold up to 36 steps; past that a third, so a stop stays
-- readable.)
-- FAULT: ceil(n / rows) left out; STOP over 40; a stop dropped at a line's end.
T.case("B4.6 up to 18 steps in one line, up to 36 in two, 37 and 40 in three, each there and pressed", function()
	for _, c in ipairs({ { 1, 1 }, { 12, 1 }, { 18, 1 }, { 25, 2 }, { 32, 2 }, { 36, 2 }, { 37, 3 }, { 40, 3 } }) do
		local n = c[1]
		local plan = PG.Plan()
		plan.steps, plan.ranks = {}, {}
		for i = 1, n do
			local from = 145 + 5 * i
			plan.steps[i] = { spell = 1000 + i, from = from, to = from + 5, crafts = 5, perCraft = { mats = { { 2321, 1 } }, cost = 10 * i, unpriced = {}, old = {} },
				all = { cost = 50 * i, toBuy = 50 * i, need = { [2321] = 5 }, have = {}, gather = {} } }
		end
		plan.target, plan.total.toSkill = 150 + 5 * n, 150 + 5 * n
		local w = World({ plan = plan, setup = function(w) w.ns.Calc.ChanceAt = Nothing end })
		w.Tab("route")
		local stops, lines, count = Road(w).stops, {}, 0
		T.eq(#stops, n, n .. " steps: a stop each")
		for i = 1, n do
			local e = Together(stops, { "Spell " .. (1000 + i), ("Step %d of %d"):format(i, n), (50 * i) .. "c" })
			T.ok(e, n .. " steps: stop " .. i .. " with its own cost")
			local p = e.frame.points[1]
			local x, y = p[4] or 0, p[5] or 0
			if not lines[y] then
				lines[y], count = 0, count + 1
			end
			T.ok(x >= lines[y] - 0.01, n .. " steps: stop " .. i .. " clear of the one before")
			lines[y] = x + e.frame.w
			T.ok(e.frame.w >= 40 and lines[y] <= 732.01, n .. " steps: stop " .. i .. " readable, inside the page")
			T.ok(Column(e.frame), n .. " steps: stop " .. i .. ": its column")
		end
		T.eq(count, c[2], n .. " steps: lines")
		Press(Stop(w, "Spell " .. (1000 + n), ("%d-%d"):format(145 + 5 * n, 150 + 5 * n)))
		T.ok(Together(Frames(w), { ("Step %d of %d"):format(n, n), "Spell " .. (1000 + n), (50 * n) .. "c" }), n .. " steps: the last one pressed")
	end
end)

-- ---- B5: the graph -------------------------------------------------------------------------------------------------
-- Step 1 at skill 160, by hand: orange from 145, yellow 155, green 170, gray 185; a point is sure below 155, then
-- (185 - skill) of 30. Crafts to 165 are 1 / chance for each point, summed and rounded up: from 160, 1.2 + 1.25 + 1.304 +
-- 1.364 + 1.429 = 6.55, so 7. The graph goes from the first color to 5 past gray: 145 to 190, 45 points on 360.
local function Graph(o)
	local plan = PG.Plan()
	plan.skill = 160
	o = o or {}
	o.plan, o.setup = plan, function(w)
		w.known[3839] = true
		w.R.CraftsFrom = function(_, st, s)
			if s >= st.to then return 0 end
			return w.ns.RouteGuide.Crafts(CHANCE[st.spell], math.max(s, st.from), st.to)
		end
	end
	local w = World(o)
	w.Tab("route")
	return w
end
-- Its mouse frame; nil: no graph on show.
local function Plot(w)
	for _, o in ipairs(ALL) do if o.scripts.OnMouseDown and o:IsVisible() and Under(o, w.frame) then return o end end
end
-- What it says for one skill: chance, skill and color, crafts to the step's end (nil: nothing said of them).
local function Says(w, what, chance, head, crafts)
	local found
	for _, e in ipairs(Frames(w)) do for _, t in ipairs(e.texts) do if t == head then found = e end end end
	T.ok(found, what .. ": " .. head)
	local pct, line = false, nil
	for _, t in ipairs(found.texts) do
		if t == chance then pct = true end
		if t:find("^To Skill %d") then line = t end
	end
	T.ok(pct, what .. ": " .. chance)
	T.eq(line, crafts and ((crafts == 1 and "To Skill 165: About %d Craft" or "To Skill 165: About %d Crafts"):format(crafts)) or nil, what .. ": crafts")
end

-- FAULT: 1 - p; the band of the next point; crafts to the graph's end instead of the step's; `<=` at the step's end.
T.case("B5.1 Current, Step Start, -1, +1 and both ends by the buttons alone, by hand", function()
	local w = Graph()
	Says(w, "at first", "83.3%", "Current: 160 · Yellow", 7)
	-- (No place of the page left with the old word: the road's flag, the graph's mark, button and head.)
	for _, e in ipairs(Frames(w)) do for _, t in ipairs(e.texts) do T.ok(not In(t, "Today"), "no Today on the page: " .. t) end end
	PressNamed(w, "-1")
	Says(w, "-1", "86.7%", "Skill 159 · Yellow", 8)
	PressNamed(w, "+1")
	PressNamed(w, "+1")
	Says(w, "+1", "80.0%", "Skill 161 · Yellow", 6)
	PressNamed(w, "Step Start")
	Says(w, "Step Start", "100%", "Skill 150 · Orange", 17)
	PressNamed(w, "-1")
	Says(w, "before the step", "100%", "Skill 149 · Orange", nil)
	for _ = 1, 10 do PressNamed(w, "-1") end
	Says(w, "the left end", "100%", "Skill 145 · Orange", nil)
	for _ = 1, 25 do PressNamed(w, "+1") end
	Says(w, "past the step", "50.0%", "Skill 170 · Green", nil)
	for _ = 1, 40 do PressNamed(w, "+1") end
	Says(w, "the right end", "0%", "Skill 189 · Gray", nil)
	PressNamed(w, "Current")
	Says(w, "Current", "83.3%", "Current: 160 · Yellow", 7)
	T.eq(#LOG, 0, "the marker does nothing but show")
end)

-- FAULT: the point beside the mouse's (floor for ceil); the drag kept after the button is up; a redraw that sends it home.
T.case("B5.2 a point dragged to says the same as its button would", function()
	local w = Graph()
	local plot = Plot(w)
	Near(plot.w, 360, "half the page less the room between")
	local function To(s) CURSOR = 100 + (s - 145 + 0.5) * 8 end
	To(170)
	DOWN = true
	plot.scripts.OnMouseDown(plot, "LeftButton")
	Says(w, "pressed", "50.0%", "Skill 170 · Green", nil)
	To(164)
	plot.scripts.OnUpdate(plot, 0.02)
	Says(w, "dragged", "70.0%", "Skill 164 · Yellow", 2)
	DOWN = false
	plot.scripts.OnUpdate(plot, 0.02)
	T.eq(plot.scripts.OnUpdate, nil, "let go: nothing runs")
	w.Tab("route")
	Says(w, "drawn again", "70.0%", "Skill 164 · Yellow", 2)
	Press(Stop(w, "Spell 8762", "165-190"))
	-- (Orange from 160, the graph's first point; the step itself starts at 165.)
	Says(w, "another step", "100%", "Current: 160 · Orange", nil)
end)

-- FAULT: the past not told from today; the blocks one short; Blocks without today's words.
T.case("B5.3 Blocks: one for each point of the step, colors by word and skill, today's chance over them", function()
	local w = Graph({ chance = "blocks" })
	T.ok(Drew(w, "route", "Blocks") and not Drew(w, "route", "Graph"), "(the blocks are drawn)")
	T.eq(Plot(w), nil, "no graph")
	for _, text in ipairs({ "-1", "+1", "Step Start", "Current" }) do T.eq(Named(w, text), nil, "no button of the graph's: " .. text) end
	local n = 0
	for _, o in ipairs(ALL) do if o.kind == "Texture" and o.w == 22 and o.h == 22 and o:IsVisible() and Under(o, w.frame) then n = n + 1 end end
	T.eq(n, 15, "150 to 164")
	T.ok(Together(Frames(w), { "Orange 150", "Yellow 155" }), "both colors by word")
	Says(w, "over them", "83.3%", "Current: 160 · Yellow", 7)
end)

-- (Repair B10 of the plan.)
-- FAULT: At's `each` not handed over; or said of a sure point, or of the skill before.
T.case("R-B10.1 how many crafts a point takes, at the skill the graph stands on", function()
	local w = Graph()
	-- (1 / (25 / 30) is 1.2; at 170 the chance is a half.)
	T.ok(Together(Frames(w), { "Current: 160 · Yellow", "About 1.2 Crafts per Point" }), "today")
	for _ = 1, 10 do PressNamed(w, "+1") end
	T.ok(Together(Frames(w), { "Skill 170 · Green", "About 2.0 Crafts per Point" }), "ten points on")
	PressNamed(w, "Step Start")
	T.ok(not Together(Frames(w), { "Crafts per Point" }), "a sure point: its 100% says it")
	for _ = 1, 39 do PressNamed(w, "+1") end
	T.ok(Together(Frames(w), { "Skill 189 · Gray", "Gray: it gives no more points." }), "past gray")
end)

-- FAULT: a block's chance that of the point beside it; its press moving nothing; the block kept for another step.
T.case("R-B10.2 Blocks: each point's chance on it, and a press moves to it", function()
	local w = Graph({ chance = "blocks" })
	T.ok(Drew(w, "route", "Blocks"), "(the blocks are drawn)")
	-- (100% below 155, then (185 - skill) of 30, by hand.)
	local seen = Frames(w)
	for _, pct in ipairs({ "100%", "97%", "93%", "90%", "87%", "83%", "80%", "77%", "73%", "70%" }) do
		T.ok(Together(seen, { pct }), "a block of " .. pct)
	end
	local function Block(s)
		for _, o in ipairs(ALL) do
			if o.kind == "Button" and not rawget(o, "FitWidth") and o:IsVisible() and Under(o, w.left.child) and Live(o) then
				if Tip(o)[1] and Tip(o)[1]:find("^Skill " .. s .. " · ") then return o end
			end
		end
	end
	local b = Block(164)
	T.ok(b, "164 can be pressed, and says which it is")
	Press(b)
	Says(w, "164 pressed", "70.0%", "Skill 164 · Yellow", 2)
	w.Tab("route")
	Says(w, "drawn again", "70.0%", "Skill 164 · Yellow", 2)
	Press(Block(150))
	Says(w, "150 pressed", "100%", "Skill 150 · Orange", 17)
	T.eq(#LOG, 0, "nothing queued, bought or switched")
	T.eq(Block(165), nil, "no block past the step")
end)

-- FAULT: the gap's words in its tooltip alone.
T.case("R-B10.3 a gap on the road is said beside the road, without hovering it", function()
	local w = World()
	w.Tab("route")
	T.ok(Together(Frames(w), { "No Recipe Gives Skill Here", "190-300" }), "its words and its skills")
	local plan = PG.Plan()
	plan.steps[3] = nil
	w = World({ plan = plan })
	w.Tab("route")
	T.eq(Together(Frames(w), { "No Recipe Gives Skill Here" }), nil, "no gap: nothing said of one")
end)

-- ---- B6: no chance known -------------------------------------------------------------------------------------------
-- FAULT: an empty graph; 0% for a chance not known; the known words left out.
T.case("B6 a step whose chances aren't known: no graph, what is known in words", function()
	for _, known in ipairs({ true, false }) do
		local w = World({ setup = function(w)
			w.R.Kept = function() return { plan = w.plan, ctx = { guide = { recipes = {} } } } end
			w.ns.Calc.ChanceAt = Nothing
			w.ns.Calc.Thresholds = known and function() return { 145, 155, 170, 185 } end or Nothing
		end })
		w.Tab("route")
		local seen = Frames(w)
		T.eq(Plot(w), nil, "no graph")
		for _, text in ipairs({ "Graph", "Blocks", "Current", "Step Start", "-1", "+1" }) do T.eq(Named(w, text), nil, "no button " .. text) end
		T.ok(Together(seen, { "Chance by Skill Point" }), "its heading")
		if known then
			T.ok(Together(seen, { "Orange 145", "Yellow 155", "Green 170", "Gray 185" }), "the skills its colors change at")
		else
			T.ok(Together(seen, { "Its skill-up range isn't known." }), "said")
		end
		for _, e in ipairs(seen) do for _, t in ipairs(e.texts) do T.ok(not t:find("%d%%"), "no chance made up: " .. t) end end
		T.ok(Together(seen, { "Step 1 of 2", "Spell 3839", "About 12", "54000c" }), "the poster as ever")
	end
end)

-- ---- B7: kept choices ----------------------------------------------------------------------------------------------
-- (The two choices are the options' now, Chance View and Materials View: settings, no buttons. What is drawn is asked of the
-- pieces themselves, Drew. The settings' own draw: test_look_shell S15.7.)
-- FAULT: a page reads the choice from Look.Memory() or keeps it on its doc; both under one setting; any value but the default
-- taken for the other view; a page that writes either setting.
T.case("B7 Graph or Blocks, Lanes or Wall: kept apart, there again after a reload, and never changed from the window", function()
	local w
	local function Is(blocks, wall, what)
		Fresh(w, "route")
		T.ok(Drew(w, "route", blocks and "Blocks" or "Graph") and not Drew(w, "route", blocks and "Graph" or "Blocks"),
			what .. (blocks and ": Blocks" or ": the graph"))
		T.eq(Plot(w) ~= nil, not blocks, what .. ": a graph to press")
		NoChoices(w, what .. ", route")
		Fresh(w, "materials")
		T.eq(Drew(w, "materials", "Lane"), not wall, what .. ": lanes")
		if wall then T.ok(Drew(w, "materials", "Tile"), what .. ": the wall") end
		NoChoices(w, what .. ", materials")
	end
	w = Graph()
	Is(false, false, "at first")
	w.ns.Set("cardChance", "blocks")
	Is(true, false, "Blocks picked")
	w.ns.Set("cardMaterials", "wall")
	Is(true, true, "Wall too")
	-- (A reload: everything new but the saved values.)
	w = Graph({ chance = GAME.settings.cardChance, materials = GAME.settings.cardMaterials })
	Is(true, true, "after a reload")
	w.ns.Set("cardChance", "graph")
	Is(false, true, "the graph again")
	w.ns.Set("cardMaterials", "lanes")
	Is(false, false, "and the lanes")
	-- (Values nobody writes: the usual ones, no error.)
	for _, broken in ipairs({ 7, {}, true, "Blocks", "Wall", "" }) do
		w = Graph({ chance = broken, materials = broken })
		Is(false, false, "a broken value, " .. type(broken) .. " " .. tostring(type(broken) == "table" and "" or broken))
	end
	-- (What 6.0's test builds kept in the window's own table: nothing reads it, and the page adds nothing to it.)
	w = Graph({ memory = { from = "route", chance = "blocks", lanes = "wall" } })
	Is(false, false, "the old saved choices")
	PressNamed(w, "Whole Route")
	T.ok(w.memory.from == "route" and GAME.settings.cardChance == "graph" and GAME.settings.cardMaterials == "lanes", "a press on the page writes neither setting")
	T.noErrors("the two views")
end)

-- ---- B8: the route's materials -------------------------------------------------------------------------------------
-- FAULT: a lane's total of its needs; units held counted as to buy; the Auction House's price without Estimate; a picture that
-- fills by what is left.
T.case("B8.1 Lanes and Wall, the whole route: held, needed, where, how much, by hand", function()
	local w = World({ plan = Priced() })
	w.Tab("materials")
	local seen
	local function Is(texts) T.ok(Together(seen, texts), "together: " .. table.concat(texts, " | ")) end
	-- (A lane: its name and its total's on one frame, each a text of its own. The totals under the materials say
	-- "Total Vendor Price" too, without the name; a row or a tile is a frame of its own, never a lane's.)
	local function Lane(name, total)
		for _, e in ipairs(seen) do
			local named, summed = false, false
			for _, t in ipairs(e.texts) do named, summed = named or t == name, summed or t == total end
			if named and summed then return true end
		end
		return false
	end
	seen = Frames(w)
	T.ok(Lane("Vendor", "Total Vendor Price") and Lane("Auction House", "Total AH Estimate"), "Lanes: a lane for each place")
	-- (8 of 96 held, 88 to buy: 28000 and 84000. 12 at 1000.)
	Is({ "Vendor", "Total Vendor Price", "112000c" })
	Is({ "Auction House", "Total AH Estimate", "12000c" })
	Is({ "Item 4306", "88", "On Hand 8 of 96", "112000c" })
	Is({ "Item 2321", "12", "On Hand 0 of 12", "Estimate: 12000c" })
	Is({ "Total Purchase Estimate", "124000c" })
	Is({ "0 of 2 Materials Ready" })
	T.ok(Drew(w, "materials", "Lane"), "(the lanes are drawn)")
	-- (The lane's title names the place, so its rows have no buy phrase; the totals under them have one, with the units.)
	for _, item in ipairs({ "Item 4306", "Item 2321" }) do
		local e = Together(seen, { item })
		T.ok(e and not Holds(e, "Buy From Vendor") and not Holds(e, "Buy On AH"), "Lanes: no buy phrase on the row of " .. item)
	end
	Is({ "Total Vendor Price", "112000c", "Buy From Vendor 88" })
	Is({ "Total AH Estimate", "12000c", "Buy On AH 12" })
	w.ns.Set("cardMaterials", "wall")
	Fresh(w, "materials")
	T.ok(Drew(w, "materials", "Tile") and not Drew(w, "materials", "Lane"), "(the wall is drawn)")
	seen = Frames(w)
	-- (A tile has its number large: the phrase beside it has none.)
	for _, t in ipairs({ { "Item 4306", "Buy From Vendor" }, { "Item 2321", "Buy On AH" } }) do
		local e = Together(seen, { t[1] })
		T.ok(e and Holds(e, t[2]), "Wall: " .. t[1] .. " says " .. t[2])
		for _, text in ipairs(e and e.texts or {}) do T.ok(not text:find(t[2] .. " %d"), "Wall: the number once on " .. t[1] .. ": " .. text) end
	end
	Is({ "Item 4306", "88", "On Hand 8 of 96", "112000c" })
	Is({ "Item 2321", "12", "On Hand 0 of 12", "Estimate: 12000c" })
	Is({ "Total Purchase Estimate", "124000c" })
	T.ok(not Together(seen, { "Item 4306", "Item 2321" }), "a tile each")
	T.ok(not Lane("Vendor", "Total Vendor Price") and not Lane("Auction House", "Total AH Estimate"), "Wall: no lane left")
end)

-- FAULT: the price of an item bought at both places in both lanes; or No Price Yet on its vendor row.
T.case("B8.2 one item from both places: its units in both lanes, its price once", function()
	local w = World({ plan = Priced(true) })
	w.Tab("materials")
	local seen = Frames(w)
	-- (5 and 60 at the vendor, 23 at the Auction House, 112000 for all of them.)
	local vendor, ah
	for _, e in ipairs(seen) do
		if e.frame.kind == "Button" and Holds(e, "Item 4306") then
			if Holds(e, "65") then vendor = e elseif Holds(e, "23") then ah = e end
		end
	end
	T.ok(vendor and ah, "a row in each lane")
	T.ok(not Holds(vendor, "112000c") and not Holds(vendor, "No Price Yet"), "the vendor's: units alone")
	T.ok(Holds(ah, "Estimate: 112000c"), "the Auction House's: the price")
	T.ok(Together(seen, { "Total AH Estimate", "124000c" }), "both items' prices in its total")
	T.ok(Together(seen, { "Total Purchase Estimate", "124000c" }), "the whole: once")
end)

-- FAULT: a filter that empties the page's totals; Missing showing what is all held; All not coming back.
T.case("B8.3 the filters, in both pictures", function()
	for _, lanes in ipairs({ "lanes", "wall" }) do
		local plan = Priced()
		-- (All 12 of 2321 held: nothing of it to buy.)
		local all = plan.steps[1].all
		all.have[2321], all.toBuy, all.toBuyAH = 12, 28000, false
		all.buyOf[2321], all.src[2321], all.buyAH[2321], all.buyAHUnits[2321] = nil, nil, nil, nil
		plan.total.toBuy, plan.total.toBuyAH = 112000, false
		local w = World({ plan = plan, materials = lanes })
		w.Tab("materials")
		T.ok(Drew(w, "materials", "Tile") and Drew(w, "materials", "Lane") == (lanes == "lanes"), "(the " .. lanes .. " drawn, the finished one a tile in both)")
		local function On(item) return Together(Frames(w), { "Item " .. item }) ~= nil end
		T.ok(On(4306) and On(2321), lanes .. ": all, what is all held too")
		PressNamed(w, "Missing")
		T.ok(On(4306) and not On(2321), lanes .. ": Missing: not the one all held")
		PressNamed(w, "Vendor")
		T.ok(On(4306) and not On(2321), lanes .. ": Vendor")
		PressNamed(w, "Auction House")
		T.ok(not On(4306) and Together(Frames(w), { "None" }), lanes .. ": Auction House: none, said")
		PressNamed(w, "All")
		T.ok(On(4306) and On(2321), lanes .. ": all again")
	end
end)

-- ---- B9: the queue's -----------------------------------------------------------------------------------------------
-- FAULT: the removed units still in the total; Put Back missing; no way to remove without Shift.
T.case("B9 the queue's materials by hand; one taken off the list, by Shift-click and by the menu, and put back", function()
	for _, lanes in ipairs({ "lanes", "wall" }) do
		local w = World({ memory = { from = "queue" }, materials = lanes, setup = function(w)
			w.have[CLOTH] = { bags = 10 }
			w.ns.Queue.Add(SHIRT, 10)
			w.ns.Queue.SetView("all")
		end })
		local function Is(texts) T.ok(Together(Frames(w), texts), lanes .. ": together: " .. table.concat(texts, " | ")) end
		w.Tab("materials")
		-- (30 cloth, 10 held, 20 at 30; 20 thread at 10; 10 vials, 5 at the vendor's 4 and 5 at 9: 600 + 200 + 20 + 45.)
		T.ok(Drew(w, "materials", lanes == "wall" and "Tile" or "Lane") and Drew(w, "materials", "Lane") == (lanes == "lanes"), "(the " .. lanes .. " drawn)")
		-- (Titled Materials for both; whose they are is the lit button's to say.)
		local titled = false
		for _, e in ipairs(Frames(w)) do for _, t in ipairs(e.texts) do titled = titled or t == "Materials" end end
		T.ok(titled, lanes .. ": its title")
		T.ok(Named(w, "Queue").active == true and Named(w, "Whole Route").active == false, lanes .. ": Queue lit")
		Is({ "Item 2589", "20", "On Hand 10 of 30" })
		Is({ "Item 2320", "20", "On Hand 0 of 20" })
		Is({ "Total Vendor Price", "220c" })
		Is({ "Total AH Estimate", "645c" })
		Is({ "Total Purchase Estimate", "865c" })
		for _, way in ipairs({ "Shift", "the menu" }) do
			local card = Find(w, { "Item 2589" })
			T.ok(card, lanes .. ": the cloth can be pressed")
			LOG = {}
			if way == "Shift" then
				SHIFT = true
				Press(card)
				SHIFT = false
			else
				Press(card)
				T.eq(table.concat(LOG, "\n"), "menu {1=remove}", lanes .. ": a press offers Remove")
				w.ns.menu("remove")
			end
			w.Tab("materials")
			Is({ "20 Removed From the List", "Item 2589" })
			Is({ "Total Purchase Estimate", "265c" })
			PressNamed(w, "Put Back", lanes)
			w.Tab("materials")
			Is({ "Total Purchase Estimate", "865c" })
			T.ok(not Together(Frames(w), { "Removed From the List" }), lanes .. ": back on it after " .. way)
		end
		w.char.queue = {}
		w.Tab("materials")
		Is({ "Nothing queued." })
	end
end)

-- ---- the plan's B1 to B8: a material's card says what today's row says ------------------------------------------------
-- Each in the three pictures there are: Standard's cards, Bold's lanes and its wall.
-- (Standard with the wall picked, which it never draws.) Every draw of the tab is asked whether it was that picture.
local PICTURES = { { "Standard", standard = true, materials = "wall" }, { "Lanes", materials = "lanes" }, { "Wall", materials = "wall" } }
local function Kept(picture, from, setup, plan)
	local w = World({ plan = plan, standard = picture.standard, memory = { from = from }, materials = picture.materials, setup = setup })
	local Tab = w.Tab
	function w.Tab(tab)
		w.drawn = {}
		Tab(tab)
		if tab ~= "materials" then return end
		-- (picture.done: everything is held, so there is no lane to draw.)
		T.eq(Drew(w, tab, "Lane"), picture[1] == "Lanes" and not picture.done, "(" .. picture[1] .. ": lanes)")
		if picture.standard then
			T.ok(not Drew(w, tab, "Tile"), "(Standard: no tile)")
		elseif picture[1] == "Wall" then
			T.ok(Drew(w, tab, "Tile"), "(the wall is drawn)")
		end
	end
	return w
end
-- Every card, tile or lane row of an item on show: { e (its words), check, gray (a part of it isn't there) }.
local function Cards(w, item)
	local out = {}
	for _, e in ipairs(Frames(w)) do
		if Holds(e, "Item " .. item) then
			local icon, check, gray = false, false, false
			for _, o in ipairs(ALL) do
				if o.kind == "Texture" and Under(o, e.frame) then
					if rawget(o, "atlasName") == "common-icon-checkmark" then
						icon, check = true, o:IsVisible()
					elseif rawget(o, "grayed") and o:IsVisible() then
						gray = true
					end
				end
			end
			if icon then out[#out + 1] = { e = e, check = check, gray = gray } end
		end
	end
	return out
end
-- How many units its cards ask for, by the number that stands alone on each (Standard: the phrase before it, "Buy On AH 12").
local function Units(cards)
	local n = 0
	for _, c in ipairs(cards) do
		for _, t in ipairs(c.e.texts) do
			local alone = t:match("^(%d+)$")
			if alone then n = n + tonumber(alone) break end
		end
	end
	return n
end

-- By hand: 10 flasks take 20 vials, 20 shirts another 20, and 20 are in the bags. Today's row of Tailoring: "20 / 20" with
-- "20 Kept for Other Professions", and 20 still to buy.
-- FAULT: left = need - held for the queue; the check by held alone.
T.case("R-B1 a material kept for another profession: not there for this one, so no check, not full, 20 still to get", function()
	for _, picture in ipairs(PICTURES) do
		local function Shared(held)
			local w = Kept(picture, "queue", function(w)
				w.have[VIAL] = { bags = held }
				w.ns.Queue.Add(FLASK, 10)
				w.ns.Queue.Add(SHIRT, 20)
				w.ns.Queue.SetView(LINE)
			end)
			local today = w.Today("queue")
			w.Tab("materials")
			return Cards(w, VIAL), today
		end
		local cards, today = Shared(20)
		T.ok(today:Has("20 Kept for Other Professions") and today:Has("Buy From Vendor 5 · Buy On AH 15"), "(today's row: 20 kept, 5 from the vendor and 15 from the Auction House)")
		T.ok(cards[1], picture[1] .. ": it is there")
		for _, c in ipairs(cards) do
			T.eq(c.check, false, picture[1] .. ": no check")
			T.eq(c.gray, true, picture[1] .. ": its picture isn't full")
			T.ok(Holds(c.e, "20 Kept for Other Professions"), picture[1] .. ": and why")
		end
		if not picture.standard then T.eq(Units(cards), 20, picture[1] .. ": 20 to get") end
		-- (40 in the bags: enough for both.)
		cards = Shared(40)
		T.ok(cards[1] and cards[1].check and not cards[1].gray, picture[1] .. ": enough for both: full, with its check")
	end
end)

-- FAULT: Words left out for a finished material; or for the route's.
T.case("R-B2 where yours are: on a finished material and on the route's too", function()
	for _, picture in ipairs(PICTURES) do
		local w = Kept(picture, "queue", function(w)
			w.have[THREAD] = { bags = 5, bank = 25, mail = 10 }
			w.ns.Queue.Add(SHIRT, 20)
			w.ns.Queue.SetView(LINE)
		end)
		local today = w.Today("queue")
		T.ok(today:Has("In Bank 25") and today:Has("In Mail 10"), "(today's row says both)")
		w.Tab("materials")
		local cards = Cards(w, THREAD)
		T.eq(#cards, 1, picture[1] .. ": all 40 held, one card")
		T.ok(cards[1] and cards[1].check and Holds(cards[1].e, "In Bank 25") and Holds(cards[1].e, "In Mail 10"),
			picture[1] .. ": its check, and where they are")
		-- (The route's: 8 of 36 in the plan, 10 more in the bank.)
		w = Kept(picture, "route", function(own) own.have[4306] = { bags = 8, bank = 10 } end, Priced())
		w.Tab("materials")
		cards = Cards(w, 4306)
		T.ok(cards[1] and Holds(cards[1].e, "In Bank 10"), picture[1] .. ": the route's too")
	end
end)

-- FAULT: `m.word = LANE_WORDS[key]` in place of the row's own words under a filter; the price's age on the vendor's card.
T.case("R-B3 under a filter the card keeps the words that aren't about units or price", function()
	for _, picture in ipairs(PICTURES) do
		local w = Kept(picture, "queue", function(w)
			w.have[VIAL] = { bags = 15, bank = 5 }
			-- (Over three days old, and still the price used.)
			GAME.db.prices["Realm-A"].items[VIAL].t = GAME.clock - 5 * 86400
			w.ns.Calc.Forget()
			w.ns.Queue.Add(FLASK, 10)
			w.ns.Queue.Add(SHIRT, 20)
			w.ns.Queue.SetView(LINE)
		end)
		local today = w.Today("queue")
		for _, text in ipairs({ "In Bank 5", "20 Kept for Other Professions", "Stale (5 Days Old)" }) do T.ok(today:Has(text), "(today's: " .. text .. ")") end
		w.Tab("materials")
		for _, filter in ipairs({ "Vendor", "Auction House" }) do
			PressNamed(w, filter)
			local cards = Cards(w, VIAL)
			local what = picture[1] .. ", " .. filter
			T.eq(#cards, 1, what .. ": one card")
			local e = cards[1] and cards[1].e or { texts = {} }
			T.ok(Holds(e, "In Bank 5") and Holds(e, "20 Kept for Other Professions"), what .. ": where yours are, and what is kept")
			T.eq(Holds(e, "Stale (5 Days Old)"), filter == "Auction House", what .. ": the age of an Auction House price, there alone")
		end
	end
end)

-- FAULT: "No Price Yet" for every unit without a price, its listings read or not.
T.case("R-B4 its listings read and none left: Sold Out, never No Price Yet", function()
	for _, picture in ipairs(PICTURES) do
		local function Sold(list)
			local w = Kept(picture, "queue", function(w)
				GAME.db.prices["Realm-A"].items[CLOTH] = nil
				w.ns.Prices.Steps = function(id) if id == CLOTH then return list and { list = list, at = GAME.clock } or nil end end
				w.ns.Calc.Forget()
				w.ns.Queue.Add(SHIRT, 20)
				w.ns.Queue.SetView(LINE)
			end)
			local today = w.Today("queue")
			w.Tab("materials")
			return Cards(w, CLOTH), today, w
		end
		local cards, today, w = Sold({})
		T.ok(today:Has("Sold Out"), "(today's row: Sold Out)")
		T.ok(cards[1], picture[1] .. ": it is there")
		-- (A lane says it in its title.)
		T.ok(Together(Frames(w), { "Sold Out" }), picture[1] .. ": said")
		for _, c in ipairs(cards) do T.ok(not Holds(c.e, "No Price Yet"), picture[1] .. ": not as if nobody had looked") end
		-- (60 needed, 5 on offer.)
		cards, today = Sold({ { p = 30, q = 5 } })
		T.ok(today:Has("55 Short, No More for Sale"), "(today's row: 55 short)")
		local said = false
		for _, c in ipairs(cards) do
			if Holds(c.e, "55 Short, No More for Sale") then said = true end
			T.ok(not Holds(c.e, "No Price Yet"), picture[1] .. ": the rest isn't a price nobody knows")
		end
		T.ok(said, picture[1] .. ": 55 Short, No More for Sale")
		-- (Not read: nobody knows.)
		cards = Sold(nil)
		T.ok(cards[1] and not Holds(cards[1].e, "Sold Out"), picture[1] .. ": listings not read: not Sold Out")
	end
end)

-- FAULT: the removed units said by the word and by the parts too; Shop.PutBack for every profession's.
T.case("R-B6, R-B8 a removed material: said once on its card; Put Back brings back what the card counts, nothing else", function()
	for _, picture in ipairs(PICTURES) do
		local w = Kept(picture, "queue", function(w)
			GAME.db.prices["Realm-A"].items[GEM] = { p = 50, t = GAME.clock, q = 50 }
			w.ns.Calc.Forget()
			w.ns.Queue.Add(SHIRT, 20)
			w.ns.Queue.Add(FLASK, 10)
			w.ns.Queue.SetView(LINE)
		end)
		T.ok(w.ns.Shop.Remove("queue", CLOTH) and w.ns.Shop.Remove("queue", GEM), "(a material of each profession taken off)")
		w.Tab("materials")
		local texts = 0
		for _, c in ipairs(Cards(w, CLOTH)) do
			local n = 0
			for _, t in ipairs(c.e.texts) do for _ in t:gmatch("Removed From the List") do n = n + 1 end end
			T.ok(n <= 1, picture[1] .. ": said once on a card, not " .. n .. " times")
			texts = texts + n
		end
		T.ok(texts > 0, picture[1] .. ": and said")
		T.ok(Together(Frames(w), { "60 Removed From the List" }), picture[1] .. ": 60 cloth, this profession's alone")
		PressNamed(w, "Put Back")
		local gone = w.char.removed.queue or {}
		T.eq(gone[CLOTH], nil, picture[1] .. ": the cloth is back")
		T.ok(gone[GEM] ~= nil, picture[1] .. ": the other profession's gems stay off, as the player had them")
	end
end)

-- FAULT: a card's key left out (the second press of a double click takes the next material off).
T.case("R-B7 a second press at once on what came to its place does nothing", function()
	for _, picture in ipairs(PICTURES) do
		local w = Kept(picture, "queue", function(w)
			w.ns.Queue.Add(SHIRT, 20)
			w.ns.Queue.SetView(LINE)
		end)
		local function Off(id) return ((w.char.removed or {}).queue or {})[id] ~= nil end
		w.Tab("materials")
		local card = Find(w, { "Item " .. THREAD })
		T.ok(card, picture[1] .. ": the thread can be pressed")
		SHIFT = true
		Press(card)
		T.ok(Off(THREAD), picture[1] .. ": off the list")
		-- (Another material on that same frame: the thread bought, say.)
		w.have[THREAD] = { bags = 40 }
		w.Tab("materials")
		local moved
		for _, id in ipairs({ CLOTH, VIAL }) do
			for _, e in ipairs(Frames(w)) do if e.frame == card and Holds(e, "Item " .. id) and Live(card) then moved = id end end
		end
		T.ok(moved, picture[1] .. ": (another material came to that frame)")
		card.scripts.OnClick(card, "LeftButton")
		T.ok(not Off(moved), picture[1] .. ": the press after it reaches nothing")
		Press(card)
		T.ok(Off(moved), picture[1] .. ": a second later it does")
		-- (The pieces' own case is test_look_cards R-B7.)
		SHIFT = false
		T.noErrors(picture[1])
	end
end)

-- ---- B10: Standard to Bold and back --------------------------------------------------------------------------------
-- FAULT: the right column's doc not begun or hidden when a page goes across; Rest(f, ...) left out of a piece; a frame made at
-- every switch.
T.case("B10 Standard to Bold and back on every tab: each reads as on its own, and no frame more", function()
	local function Rich(standard)
		local o
		for _, s in ipairs(STATES) do if s[1] == "the other ways of a step" then o = s[3]() end end
		o.standard = standard
		o.setup = function(w)
			w.have[CLOTH] = { bags = 10 }
			w.ns.Queue.Add(SHIRT, 10)
			w.ns.Queue.Add(FLASK, 5)
			w.ns.Queue.SetView("all")
			w.R.specs[LINE] = { { group = "main", opens = 200, level = 40, list = { { spell = 26797, unlocks = 2 } } } }
		end
		return World(o)
	end
	local function Text(w, tab)
		w.Tab(tab)
		return All(Frames(w))
	end
	local alone = {}
	for _, tab in ipairs(TABS) do
		local std, bold = Text(Rich(true), tab), Text(Rich(false), tab)
		alone[tab] = bold
		T.ok(std ~= "" and bold ~= "", tab .. ": (something on both)")
		local w = Rich(true)
		local made
		for round = 1, 3 do
			w.Style(false)
			T.eq(Text(w, tab), std, tab .. ": Standard, round " .. round)
			w.Style(true)
			T.eq(Text(w, tab), bold, tab .. ": Bold, round " .. round)
			if round == 1 then made = #ALL end
		end
		T.eq(#ALL, made, tab .. ": no frame made by the later rounds")
	end
	-- (Over the tabs too: Bold's page of one after Standard's of another.)
	local w = Rich(true)
	for _, a in ipairs(TABS) do
		for _, b in ipairs(TABS) do
			w.Style(false)
			w.Tab(a)
			w.Style(true)
			T.eq(Text(w, b), alone[b], "Bold's " .. b .. " after Standard's " .. a)
		end
	end
end)

-- ---- B11: Profit ---------------------------------------------------------------------------------------------------
-- The real Profit plugin over the real prices (mocks_prices.lua), as test_look_standard.lua's S13.
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local SCALE, BELT, BOLT, NEW, NEWMAT = 6522, 6468, 2996, 7001, 7002
local MADE = {
	[2001] = { 165, { 1, 100, 120, 140 }, { CLOTH, 2 }, { BOLT, 1 } },
	[2002] = { 165, { 1, 130, 170, 200 }, { SCALE, 10 }, { BELT, 1 } },
	[2003] = { 165, { 1, 160, 170, 180 }, { NEWMAT, 1 }, { NEW, 1 } },
}
-- Of these prices the belt alone clears the floors: its scales cost 10190, it brings 13300. With TWO the bolt does too, by
-- hand: 2 cloth at 1500 are 3000, a bolt at 8000 less 5% brings 7600.
local ONE = { { SCALE, 1019, 323 }, { BELT, 14000, 100 }, { CLOTH, 72, 500 }, { BOLT, 154, 200 }, { NEW, 500, 50 } }
local TWO = { ONE[1], ONE[2], { CLOTH, 1500, 500 }, { BOLT, 8000, 200 }, ONE[5] }
-- o: prices (false: none; else a list, nil: ONE), linked, noProfession, settings, work (false: the search not done yet), off (no
-- plugin), standard
local function Market(o)
	ALL, EVENTS = {}, {}
	SHIFT, CURSOR, DOWN = false, 0, false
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
		for _, p in ipairs(o.prices or ONE) do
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
	ns.Window = { SetTab = Logs("tab"), Shown = function() return false end, Showing = function() return true end }
	for _, file in ipairs({ "Modules/Cards.lua", "Modules/LookViews.lua", "Modules/LookProfit.lua" }) do PG.Load(ns, file) end
	Tabs(w)
	w.Style(not o.standard)
	w.Open(w.left)
	w.Open(w.right)
	function w.Today()
		local d = PG.NewDoc()
		extra.draw(d, w.ctx)
		return d
	end
	LOG = {}
	return w, extra
end

local MARKETS = {
	{ "ready", "Total Crafting Estimate", {} },
	{ "ready, two recipes", "Total Crafting Estimate", { prices = TWO } },
	{ "working", "Working out what sells", { work = false } },
	{ "no plan clears the floors", "No plan clears the floors.", { settings = { useAH = true, profitPlan = 100000 } } },
	{ "linked", "Another player's recipes", { linked = true } },
	{ "no profession", "No recipe data for this profession.", { noProfession = true } },
	{ "no prices", "Needs Auction House prices", { prices = false, settings = { useAH = false } } },
}
-- FAULT: a card with another row's profit; cost and sale swapped; the settings, the plan's buttons or a note lost without the
-- right column; a place counted from the Best Profit cards on.
for _, s in ipairs(MARKETS) do
	T.case("B11.1 Profit, " .. s[1] .. ": all of today's page across Bold's, each recipe with its place, cost, sale and profit", function()
		local w, extra = Market(s[3])
		local d = w.Today()
		T.ok(d:Has(s[2]), "(today's page says " .. s[2] .. ")")
		local seen = Read(w, { "profit" })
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
		for i, r in ipairs(extra.view(PG.NewDoc()).rows or {}) do
			local function Money(c) return PG.Plain(w.ns.Calc.Money(c)) end
			T.ok(Together(seen, { i .. ".  Item " .. r.itemID, Money(r.cost), Money(r.sale), Money(r.profit), "Estimate" }),
				"item " .. r.itemID .. ": place " .. i .. ", cost, sale and profit on its card, an estimate")
		end
	end)
end

-- By hand: costs of 3000 and 10190, the most of the page the belt's sale, 13300. Bold's cards stand two to a line, (732 - 4) / 2
-- wide, their bars across them less 8 at each side: 348. Standard's are 160, beside their words. All are 8 high.
-- FAULT: `under` not handed over (Standard's short bars); a scale for each card (two bars of one length for two costs).
T.case("B11.2 Profit's bars: across the card in Bold, 160 in Standard, 8 high, all on one scale", function()
	local function Bars(w)
		local out = {}
		w.Tab("profit")
		for _, e in ipairs(Frames(w)) do
			local top
			for _, o in ipairs(ALL) do
				if o.kind == "Texture" and o.parent == e.frame and o.h == 8 and o:IsVisible() then
					local down = -(o.points[1][5] or 0)
					if not top or down < top.down then top = { down = down, w = o.w } end
				end
			end
			local cost
			for _, t in ipairs(e.texts) do cost = cost or t:match("^Cost per Craft.-: (.+)$") end
			if top and cost then out[cost] = top.w end
		end
		return out
	end
	for _, standard in ipairs({ false, true }) do
		local style, whole = standard and "Standard" or "Bold", standard and 160 or 348
		local w, extra = Market({ prices = TWO, standard = standard })
		local rows = extra.view(PG.NewDoc()).rows
		T.ok(#rows == 2 and rows[1].cost == 3000 and rows[2].cost == 10190, "(two recipes, two costs)")
		T.ok(rows[2].sale == 13300 and rows[1].sale == 7600, "(their sales)")
		local bars = Bars(w)
		for _, r in ipairs(rows) do
			Near(bars[PG.Plain(w.ns.Calc.Money(r.cost))], whole * r.cost / 13300, style .. ", item " .. r.itemID .. ": its cost on the one scale")
		end
	end
end)

-- FAULT: onClick lost on a large card; Shift-click opening the recipe; Queue the Plan without its plan.
T.case("B11.3 Profit's presses do what today's do; Standard and back leaves nothing; with the plugin off: nothing, no error", function()
	local was, extra = Market({})
	local row = extra.view(PG.NewDoc()).rows[1]
	local d, name = was.Today(), "Item " .. row.itemID
	LOG = {}
	d:Find(name).onClick("LeftButton")
	local wantRow = table.concat(LOG, "\n")
	LOG = {}
	d:Click("Queue the Plan")
	local wantPlan = table.concat(LOG, "\n")
	T.ok(wantRow:find("^pick ") and wantPlan:find("add ", 1, true) and wantPlan:find("tab queue", 1, true), "(today's)")
	local w = Market({})
	w.Tab("profit")
	T.ok(w.wide, "across the page")
	Press(Find(w, { name }))
	T.eq(table.concat(LOG, "\n"), wantRow, "a press on a recipe")
	LOG, SHIFT = {}, true
	Press(Find(w, { name }))
	SHIFT = false
	T.eq(table.concat(LOG, "\n"), "add " .. row.spell .. " 1", "a Shift-click queues one")
	LOG = {}
	Press(Find(w, { "Queue the Plan" }))
	T.eq(table.concat(LOG, "\n"), wantPlan, "Queue the Plan")
	w = Market({})
	w.Tab("profit")
	local bold = All(Frames(w))
	w.Style(false)
	w.Tab("profit")
	local std = All(Frames(w))
	T.ok(std ~= bold and Amounts(Frames(w)) ~= "", "(Standard's page)")
	w.Style(true)
	w.Tab("profit")
	T.eq(All(Frames(w)), bold, "Bold after Standard")
	local amounts, made = Amounts(Frames(w)), #ALL
	w.Style(false)
	w.Tab("profit")
	T.eq(All(Frames(w)), std, "Standard after Bold")
	T.eq(Amounts(Frames(w)), amounts, "the same amounts in both")
	w.Style(true)
	w.Tab("profit")
	T.eq(#ALL, made, "no frame made")
	w = Market({ off = true })
	T.eq(w.ns.ExtraTabs.profit, nil, "(no plugin)")
	T.eq(#Read(w, { "profit" }), 0, "nothing on its page")
end)

-- ---- B12: the compact sizes (Development/Design/card-look-compact.md) -------------------------------------------------
-- (WideOf, LeftOf, Inside and Large are test_look_standard.lua's.)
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
-- FAULT: a lane, a tile or a poster wider than its share of 732; the graph's width left at the old page's; the poster beside the
-- chance large too (large = false lost), so two large texts; a size of the old look.
T.case("B12 nothing passes the edge of 760 or of its card; no text over 18 high, and at most one of 18 on a page", function()
	local met = {}
	local function Look(w, tab, what)
		w.Tab(tab)
		what = what .. ", " .. tab
		T.ok(Inside(w, what) > 0, what .. ": (something on it)")
		local over, large = Large(w)
		T.eq(table.concat(over, " | "), "", what .. ": over 18")
		T.ok(#large <= 1, what .. ": one large text, not " .. #large .. ": " .. table.concat(large, " | "))
		if large[1] then met[tab] = true end
	end
	for _, s in ipairs(STATES) do
		for _, view in ipairs({ {}, { chance = "blocks", materials = "wall" } }) do
			local o = s[3]()
			o.chance, o.materials = view.chance, view.materials
			local w = World(o)
			for _, tab in ipairs({ "route", "materials" }) do Look(w, tab, s[1] .. (view.chance and ", Blocks and Wall" or "")) end
			if Drew(w, "route", "Blocks") then met.Blocks = true end
			if Drew(w, "route", "Graph") then met.Graph = true end
			if Drew(w, "materials", "Lane") then met.Lane = true elseif Drew(w, "materials", "Tile") then met.Wall = true end
			T.ok(not (view.chance and (Drew(w, "route", "Graph") or Drew(w, "materials", "Lane"))), s[1] .. ": (Blocks and Wall as set)")
		end
	end
	for _, lanes in ipairs({ "lanes", "wall" }) do
		local w = World({ memory = { from = "queue" }, materials = lanes, setup = function(w)
			w.have[CLOTH] = { bags = 10 }
			w.ns.Queue.Add(SHIRT, 10)
		end })
		Look(w, "materials", "a queue, " .. lanes)
		T.eq(Drew(w, "materials", "Lane"), lanes == "lanes", "a queue: (the " .. lanes .. ")")
	end
	T.ok(met.Blocks and met.Graph and met.Lane and met.Wall, "(each of the four views was looked at)")
	Look(Market({ prices = TWO }), "profit", "two recipes")
	-- (The design's: the chance, the materials' total, the best profit.)
	T.ok(met.route and met.materials and met.profit, "Route, Materials and Profit have theirs")
end)

-- ---- B13: how many are ready, said once, and the rule before the totals (Development/Design/card-look-controls.md, 6 and 7.10) --
-- Ten shirts: 20 thread, 30 cloth, 10 vials. held: { [item] = in the bags }; gather: { [item] = true }, what you gather.
local function Ten(picture, held, gather)
	local w = Kept(picture, "queue", function(w)
		GAME.settings.routeGather = true
		w.ns.Can = { Gather = function(id) if gather[id] then return { ok = true, how = "gather" } end end, PartBuy = Nothing, SetPartBuy = Nothing,
			BuyInstead = Nothing, SetBuyInstead = Nothing }
		for id, n in pairs(held) do w.have[id] = { bags = n } end
		w.ns.Queue.Add(SHIRT, 10)
		w.ns.Queue.SetView(LINE)
	end)
	w.Tab("materials")
	return w
end
-- How often it is said, and the rules drawn on the page itself: how far down each is.
local function Ready(w, text)
	local n, rules = 0, {}
	for _, e in ipairs(Frames(w)) do
		for _, t in ipairs(e.texts) do
			if t:find("Materials Ready", 1, true) then
				n = n + 1
				T.eq(t, text, "what it says")
			end
		end
	end
	for _, d in ipairs({ w.left, w.right }) do
		for _, o in ipairs(ALL) do
			if o.kind == "Texture" and o.parent == d.child and o.h == 1 and o:IsVisible() then rules[#rules + 1] = -o.points[1][5] end
		end
	end
	return n, rules
end
-- The page's own row (never a lane's) that says all of `texts`.
local function PageRow(w, texts)
	for _, e in ipairs(Frames(w)) do
		if e.frame.kind == "Button" and (e.frame.parent == w.left.child or e.frame.parent == w.right.child) then
			local all = true
			for _, text in ipairs(texts) do all = all and Holds(e, text) end
			if all then return e.frame end
		end
	end
end
local LANES = PICTURES[2]
local SOME, NONE, REST = { [CLOTH] = 30 }, {}, { [THREAD] = true, [VIAL] = true }

-- FAULT: `if not said` left out (17 more, the same words twice); Lanes answers nothing; the rule after the first row, or for each.
T.case("B13.1 Lanes, one finished, the rest gathered: how many once, one rule, right over the first row", function()
	local w = Ten(LANES, SOME, REST)
	local n, rules = Ready(w, "1 of 3 Materials Ready")
	T.eq(n, 1, "said once")
	T.eq(#rules, 1, "one rule")
	local row, tile = PageRow(w, { "Total to Gather", "30" }), Together(Frames(w), { "Item " .. CLOTH })
	T.ok(row and tile, "(the row of the totals and the finished cloth)")
	local top, foot = -row.points[1][5], -tile.frame.points[1][5] + tile.frame.h
	T.ok(rules[1] >= foot + 6, ("the rule %.1f, the finished ones end at %.1f: room between them"):format(rules[1], foot))
	T.ok(rules[1] < top and top - rules[1] <= 6, ("and the row right under it, at %.1f"):format(top))
end)

-- FAULT: the rule drawn before the loop, whether a row follows or not.
T.case("B13.2 Lanes, all finished: how many once, no rule, as no row follows", function()
	local n, rules = Ready(Ten({ "Lanes", materials = "lanes", done = true }, { [CLOTH] = 30, [THREAD] = 20, [VIAL] = 10 }, {}), "3 of 3 Materials Ready")
	T.eq(n, 1, "said once")
	T.eq(#rules, 0, "no rule")
end)

-- (10 vials: 5 at the vendor's 4, 5 at 9 on the Auction House: 65.)
-- FAULT: the total's title left out with the count; `apart = said` alone (a rule under the title too).
T.case("B13.3 Lanes, one finished, one to buy: the total with its amount, how many once, no rule", function()
	local w = Ten(LANES, SOME, { [THREAD] = true })
	local n, rules = Ready(w, "1 of 3 Materials Ready")
	T.eq(n, 1, "said once")
	T.eq(#rules, 0, "no rule: the total stands before the rows")
	T.ok(Together(Frames(w), { "Total Purchase Estimate", "65c" }), "the total")
	T.ok(PageRow(w, { "Total to Gather", "20" }), "and the rows")
end)

-- FAULT: Lanes answers true whether it drew the heading or not (then nobody says it).
T.case("B13.4 none finished: how many once, in the totals, no rule; all gathered and all bought", function()
	for _, picture in ipairs(PICTURES) do
		local n, rules = Ready(Ten(picture, NONE, { [THREAD] = true, [CLOTH] = true, [VIAL] = true }), "0 of 3 Materials Ready")
		T.eq(n, 1, picture[1] .. ", all gathered: said once")
		T.eq(#rules, 0, picture[1] .. ", all gathered: no rule")
		n, rules = Ready(Ten(picture, NONE, {}), "0 of 3 Materials Ready")
		T.eq(n, 1, picture[1] .. ", all bought: said once")
		T.eq(#rules, 0, picture[1] .. ", all bought: no rule")
	end
end)

-- FAULT: `said` true wherever something is finished: Standard, Wall and a lane's filter have no heading that says it.
T.case("B13.5 one finished in Standard, in Wall, and under the filter Gather and Missing: how many once, no rule", function()
	for _, picture in ipairs(PICTURES) do
		local w = Ten(picture, SOME, REST)
		if picture ~= LANES then
			local n, rules = Ready(w, "1 of 3 Materials Ready")
			T.eq(n, 1, picture[1] .. ": said once")
			T.eq(#rules, 0, picture[1] .. ": no rule")
		end
		for _, filter in ipairs({ "Gather", "Missing" }) do
			PressNamed(w, filter)
			T.eq(Named(w, filter).active, true, "(the filter is on)")
			local n, rules = Ready(w, "1 of 3 Materials Ready")
			T.eq(n, 1, picture[1] .. ", " .. filter .. ": said once")
			T.eq(#rules, 0, picture[1] .. ", " .. filter .. ": no rule")
		end
	end
end)

-- ---- B14: a heading with its button on the same line (card-look-controls.md, 2C and 7.8) -----------------------------------
-- FAULT: the button on a line of its own again; its key or its press lost; LookBook's saying "route".
T.case("B14 Full List and Check Materials stand at the right end of their heading's line and open Materials on the right choice", function()
	for _, standard in ipairs({ true, false }) do
		for _, e in ipairs({ { "route", "Full List", "Materials Needed", "route" }, { "queue", "Check Materials", "Materials for Tailoring", "queue" } }) do
			local w = World({ standard = standard, memory = { from = e[4] == "route" and "queue" or "route" }, setup = function(w)
				w.ns.Queue.Add(SHIRT, 10)
				w.ns.Queue.SetView(LINE)
			end })
			w.Tab(e[1])
			local what = (standard and "Standard, " or "Bold, ") .. e[2]
			local b = Named(w, e[2])
			T.ok(b, what .. ": there")
			local strip = b.parent
			local d = Under(b, w.left.child) and w.left or w.right
			local title
			for _, o in ipairs(ALL) do
				if o.kind == "FontString" and o.parent == strip and o:IsVisible() and PG.Plain(rawget(o, "textValue")) == e[3] then title = o end
			end
			T.ok(title, what .. ": on one piece with its heading, " .. e[3])
			T.eq(strip.h, 20, what .. ": one line of 20")
			T.ok(b.h == 20 and (b.points[1][5] or 0) == 0, what .. ": the button all of it high")
			Near(LeftOf(b, d.child) + b.w, d.width - 14, what .. ": its right edge 14 from the column's")
			T.ok(LeftOf(title, d.child) + title:GetUnboundedStringWidth() + 16 <= LeftOf(b, d.child), what .. ": 16 at least after the heading")
			LOG = {}
			Press(b)
			T.eq(table.concat(LOG, "\n"), "tab materials", what .. ": opens Materials")
			T.eq(w.memory.from, e[4], what .. ": on that choice")
		end
	end
end)

return T.done()
