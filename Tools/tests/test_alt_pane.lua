-- Alts: the lists on the Docked Pane's Route tab and the login lines, from CLAUDE_TEAM/ALTS_STAGE34.md, section 5c, rulings 12 and 13.
--   A1 each list once, above an unchanged route    A2 no lists: the page without the feature      A3 RoutePage's second pass
--   A4 a fault in the lists leaves the route       A5 the buttons change the lists                A6 the Recipes Window: as before
--   A7 the Default Window with DaylightMogul       A8 ns.ShowingPlan                              A9 the scroll after Send
--   A10 declined, said at login until dismissed    A11 where to see the lists, by window
-- Real: Core, Store, Origins, Calc, Shop, Character, WorkLists, Zone, Gathering, Can, AltSources, Queue, Craft, Doc, Pages, RoutePage, Pane, AltLines,
-- WorkListPage. The test's own: the characters, two recipes and a herb, the route's plan (mocks_page.lua's), Daylight UI's and
-- DaylightMogul's windows, the page's scroll. (The world is test_precraft.lua's; a test file can't load another.)
-- WHAT THIS CAN'T SHOW: how it looks or fits, the game's own scroll frame, a controller.
-- Every case is written to fail on source 2063a342. "FAULT": a one-line break the case catches.
-- luacheck: no global
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local function Nothing() end
local function Load(file, ns)
	local f, why = loadfile(ADDON_ROOT .. "/" .. file)
	if not f then error("not there yet: " .. file .. " (" .. tostring(why) .. ")", 0) end
	f("DaylightRecipes", ns)
end
local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end

-- ---- the world -----------------------------------------------------------------------------------------------------------
local MAIN, MOO = "Player-1-0000000A", "Player-1-0000000B"
local NAMES = { [MAIN] = "Main", [MOO] = "Moo" }
local HERBALISM, SMITH, TAILOR = 182, 164, 197
local LINES = { [HERBALISM] = "Herbalism", [SMITH] = "Blacksmithing", [TAILOR] = "Tailoring" }
local OPENS = { [MAIN] = TAILOR, [MOO] = SMITH }        -- the crafting profession each has open
local PROFS = { [MAIN] = { TAILOR, HERBALISM }, [MOO] = { SMITH, HERBALISM } }
local ORE, PART, HERB, COAT = 2770, 990101, 990102, 990104
local MAKE, SEW, WEAR = 990001, 990005, 990006
local SKILL = { 1, 2, 3, 4 }
local WIDE, VIEW = 300, 100          -- the page as the pane shows it
local WHO

GetCurrentRegion = function() return 1 end
RegionalUniqueNamesEnabled = function() return true end
C_GameRules = { IsGameRuleActive = function() return false end }
Enum = Enum or {}
Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
GetRealmName = function() return "" end
UnitGUID = function() return WHO end
UnitName = function() return NAMES[WHO] end
UnitClass = function() return "Mage", "MAGE" end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
C_Map = { GetMapInfo = function() return { name = "Desolace", mapType = 3 } end }
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(index)
	local line = (PROFS[WHO] or {})[index]
	if line then return LINES[line], 136246, 300, 300, 0, 0, line end
end
C_Container.GetContainerNumSlots = function() return 0 end
C_Container.GetContainerItemInfo = Nothing
function GetInboxNumItems() return 0, 0 end
C_TradeSkillUI = { GetRecipeInfo = function() return { learned = true } end, CraftRecipe = Nothing, GetCraftableCount = function() return 0 end,
	GetBaseProfessionInfo = function()
		local line = OPENS[WHO]
		return { professionID = line, professionName = LINES[line], skillLevel = 300, maxSkillLevel = 300 }
	end }
GameTooltip = setmetatable({}, { __index = function() return Nothing end })
IsShiftKeyDown, IsModifiedClick = function() return false end, function() return false end
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		if k == "GetUnboundedStringWidth" then return function(self) return 6 * #PG.Plain(rawget(self, "textValue")) end end
		return base(t, k)
	end
end

-- A route: 48 parts for its first step, none held. more: steps added to it; better: a cheaper one is offered.
local function Plan(line, more, better)
	local plan = PG.Plan({ better = better })
	plan.line = line
	local step = plan.steps[1]
	step.crafts, step.perCraft.mats = 48, { { PART, 1 } }
	step.all.need, step.all.have, step.all.src = { [PART] = 48 }, {}, { [PART] = { none = 48 } }
	for i = 1, more or 0 do
		local s = Copy(plan.steps[2])
		s.from, s.to = 189 + i, 190 + i
		table.insert(plan.steps, #plan.steps, s)
	end
	return plan
end

local on, core = {}, {}      -- the frames that hear the game: all of the session's, and Core.lua's
local function Tell(frames, event, ...)
	for _, f in ipairs(frames) do
		local heard = f:GetScript("OnEvent")
		if heard and EVENTS[event] and EVENTS[event][f] then heard(f, event, ...) end
	end
end
local function Logout()
	T.run(10)
	for _, list in pairs(EVENTS) do for _, f in ipairs(on) do list[f] = nil end end
	on, core = {}, {}
end

-- That character logs in. window: the Profession Window setting; alone: without Daylight UI.
local function Login(guid, window, alone)
	Logout()
	WHO = guid
	DaylightRecipesDB = Copy(DaylightRecipesDB)
	CHAT, ALL, SlashCmdList, GloweySettings = {}, { UIParent }, {}, nil
	GAME.queue, GAME.bags, GAME.queueBy, GAME.vendorPrice, GAME.removed = {}, {}, nil, {}, {}
	GAME.clock = GAME.clock + 60
	-- (lookPicked: Compact, so the look a new profile starts with isn't part of this.)
	GAME.dui = { ["DaylightRecipes.window"] = window or "pane", ["DaylightRecipes.lookPicked"] = true }
	local ns, frames, plain, heard = {}, {}, CreateFrame, {}
	local w = { ns = ns, calls = 0, shown = 0, at = 0 }
	local function Heard(file)
		local from = #frames
		CreateFrame = function(...)
			local f = plain(...)
			frames[#frames + 1] = f
			return f
		end
		local ok, err = pcall(Load, file, ns)
		CreateFrame = plain
		if not ok then error(err, 0) end
		return { unpack(frames, from + 1) }
	end
	Bootstrap(ns)
	-- Daylight UI's profession window, with the frame it docks for the pane.
	w.win = NewObj("Frame", nil, UIParent)
	local docked = NewObj("Frame", nil, w.win)
	ns.standalone = alone
	ns.me = { On = function(event, fn)
		heard[event] = heard[event] or {}
		table.insert(heard[event], fn)
	end, AttachCraftPane = function(width)
		docked:SetWidth(width)
		return docked
	end }
	ns.API.major, ns.API.For = 1, function() return ns.me end
	ns.API.Bar = function(parent) return NewObj("StatusBar", nil, parent) end
	ns.API.Input = function(parent) return NewObj("EditBox", nil, parent) end
	ns.API.Menu, ns.API.Fade = Nothing, Nothing
	ns.Host.FoldTab = function(parent) return NewObj("Button", nil, parent) end
	ns.Host.FoldLit, ns.Host.FoldFit = Nothing, function() return 0 end
	LoadGloweyLib(ns)
	ns.HasData, ns.DATA_TITLE = function() return true end, "Glowey's Recipes: Data"
	Load("Locales/Locales.lua", ns)
	core = Heard("Core.lua")
	ns.Recipes = { [MAKE] = { SMITH, SKILL, { ORE, 3 }, { PART, 2 } }, [SEW] = { TAILOR, SKILL, { PART, 1 }, { COAT, 1 } },
		[WEAR] = { TAILOR, SKILL, { HERB, 1 }, { COAT, 1 } } }
	ns.Tips = { LineName = function(l) return LINES[l] or "Profession" end }
	ns.Win, ns.CostItems, ns.FocusNames = { GATHERING = "gathering" }, {}, {}
	ns.Window = { SetTab = Nothing, OpenProfession = Nothing, DetailTop = Nothing, OpenAttrs = Nothing, CraftChanged = Nothing, Render = Nothing,
		Shown = Nothing, ShowingPlan = Nothing, ShowingMissing = Nothing, Waiting = Nothing, ShowGather = function() w.shown = w.shown + 1 end }
	ns.Where = { Npc = Nothing, Go = Nothing, KnownSet = function() return {} end, Required = Nothing, ForgetKnown = Nothing, Refresh = Nothing,
		Faction = function(id) return "Faction " .. id end, StandingName = function(s) return "Standing " .. tostring(s) end }
	ns.GatherLoot, ns.GatherMobs = { herb = { HERB, 100, 1 } }, {}
	ns.GatherNodes = { [10] = { 1, "herb", HERBALISM, "Bothweed" } }
	ns.GatherZones = { [1443] = { lo = 30, hi = 39, w = 4000, h = 3000, map = 1, nodes = { [10] = { 40, "" } }, mobs = {} } }
	ns.RouteData = { Gather = function(item) return item == HERB and "herb" or nil end, KIND_LINE = { herb = HERBALISM },
		Makers = function(item) return item == PART and { MAKE } or {} end }
	ns.EnchantRow = { New = function(parent)
		local row = NewObj("Frame", nil, parent)
		row.Update = Nothing
		return row
	end }
	ns.Store = nil
	Heard("Store.lua")
	Heard("Origins.lua")
	for _, file in ipairs({ "Calc.lua", "Prices.lua", "Shop.lua" }) do Load(file, ns) end
	AfterLoad(ns)
	ns.Shop.Refresh = Nothing
	ns.Calc.VendorStock = Nothing
	ns.Calc.PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end
	ns.Calc.PlanCost = function() return nil, false, "none" end
	ns.Prices.CanCheck, ns.Prices.Checking = function() return false end, Nothing
	Load("Doc.lua", ns)
	-- (The pane's page, with a scroll that keeps its place: mocks.lua's stays at 0.)
	local New = ns.Doc.New
	ns.Doc.New = function(parent, opts)
		local d = New(parent, opts)
		if opts and opts.idle then
			w.doc = d
			d.scroll:SetSize(WIDE, VIEW)
			d.scroll.GetVerticalScroll = function() return w.at end
			d.scroll.SetVerticalScroll = function(_, to) w.at = to end
			d.scroll.GetVerticalScrollRange = function() return math.max(0, d.child:GetHeight() - VIEW) end
		end
		return d
	end
	Heard("Character.lua")
	for _, file in ipairs({ "Data/WorkLists.lua", "Zone.lua", "Gathering.lua", "Can.lua", "Modules/AltSources.lua", "RouteGuide.lua" }) do Load(file, ns) end
	w.plans = { [OPENS[guid]] = Plan(OPENS[guid]) }
	PG.Route(ns, w.plans)
	for _, file in ipairs({ "WindowPreview.lua", "Pages.lua", "Queue.lua" }) do Load(file, ns) end
	Heard("Craft.lua")
	for _, file in ipairs({ "RoutePage.lua", "Pane.lua", "UI/AltLines.lua" }) do Load(file, ns) end
	Heard("UI/WorkListPage.lua")
	on = frames
	local real = ns.WorkListPage.Pane
	if real then
		ns.WorkListPage.Pane = function(d)
			w.calls = w.calls + 1
			return real(d)
		end
	end
	Tell(on, "PLAYER_LOGIN")
	ns.Store.SaveGathering()
	if guid == MOO then ns.Store.SaveKnown(SMITH, { [MAKE] = true }) end
	T.run(10)
	w.WL, w.Pane = ns.WorkLists, ns.Pane

	-- What was said in chat since the login.
	function w.Said()
		local out = {}
		for i, text in ipairs(CHAT) do out[i] = (PG.Plain(text):gsub("^Glowey's Recipes: ", "")) end
		return table.concat(out, "\n")
	end
	-- The profession window beside opens (Daylight UI's, or `event`: the game's word to Core.lua), then the pane's Route tab is pressed.
	function w.Route(event)
		if event then Tell(core, event) else for _, fn in ipairs(heard.CraftShown or {}) do fn() end end
		T.run(1)
		T.ok(w.doc ~= nil and w.Pane.Shown(), "(the pane is up)")
		w.Pane.Root().tabs[3]:Click()
		T.run(1)
		return w.Page()
	end
	-- What is on the page, from the top: { y, x, text, frame, button, row }.
	function w.Page()
		local out = {}
		for _, pool in pairs(w.doc.pools) do
			for i = 1, pool.used do
				local p, texts = pool.list[i], {}
				local function Add(fs)
					local text = PG.Plain(rawget(fs, "textValue"))
					if text ~= "" then texts[#texts + 1] = text end
				end
				local row, button = rawget(p, "left") ~= nil, rawget(p, "SetOff") ~= nil
				if p.kind == "FontString" then
					Add(p)
				elseif row then
					Add(p.left)
					Add(p.right)
					if p.sub:IsShown() then Add(p.sub) end
				elseif rawget(p, "label") then
					Add(p.label)
					Add(p.button.text)
				elseif button then
					Add(p.text)
				end
				local at = p.points[1]
				out[#out + 1] = { x = at[4], y = -at[5], text = table.concat(texts, " | "), frame = p, button = button, row = row }
			end
		end
		table.sort(out, function(a, b)
			if a.y ~= b.y then return a.y < b.y end
			if a.x ~= b.x then return a.x < b.x end
			return a.text < b.text
		end)
		return out
	end
	function w.Draw()
		w.Pane.Render()
		return w.Page()
	end
	-- The page as it is without the feature: WorkListPage without its Pane.
	function w.Without()
		local P = ns.WorkListPage
		local pane = P.Pane
		P.Pane = nil
		local page = w.Draw()
		P.Pane = pane
		return page
	end
	function w.Click(text)
		local said = {}
		for _, e in ipairs(w.Page()) do
			said[#said + 1] = e.text
			if e.button and e.text == text then
				T.ok(e.frame:IsEnabled(), "(" .. text .. " can be pressed)")
				e.frame:Click()
				T.run(1)
				return e
			end
		end
		error("FAILED: no button " .. text .. " on the page: " .. table.concat(said, " / "), 2)
	end
	return w
end

-- A new account, both characters known to each other. Main is on.
local function Start(window)
	DaylightRecipesDB = {}
	Login(MAIN, window)
	Login(MOO, window)
	return Login(MAIN, window)
end
local function Send(w, to, kind, item, want)
	local id, why = w.WL.Send(to, kind, { { item = item, want = want, spell = kind == "craft" and MAKE or nil } },
		{ line = OPENS[WHO], key = "b", skill = 1, target = 75 })
	T.eq(type(id), "number", "(sent: " .. tostring(why) .. ")")
	return id
end

local function Texts(page)
	local out = {}
	for i, e in ipairs(page) do out[i] = e.text end
	return table.concat(out, " / ")
end
local function Count(page, text)
	local n, first = 0, nil
	for _, e in ipairs(page) do
		if e.text:find(text, 1, true) then n, first = n + 1, first or e end
	end
	return n, first
end
local function Once(page, text, what)
	local n, e = Count(page, text)
	T.eq(n, 1, what .. ": \"" .. text .. "\" once\n   on the page: " .. Texts(page))
	return e
end
-- Every piece with its place, to compare two pages.
local function Whole(page)
	local out = {}
	for i, e in ipairs(page) do out[i] = ("%s %s %s %s"):format(e.y, e.x, e.frame.kind, e.text) end
	return table.concat(out, "\n")
end
-- `page` ends in `route`, piece by piece, moved down as one. Returns how many pieces are above it.
local function Under(page, route, what)
	local n = #page - #route
	T.ok(#route > 5, what .. ": (there is a route)")
	T.ok(n > 0, what .. ": something is above the route")
	local by = page[n + 1].y - route[1].y
	T.ok(by > 0, what .. ": the route starts lower")
	for i, e in ipairs(route) do
		T.eq(page[n + i].text, e.text, what .. ": the route's piece " .. i)
		T.eq(page[n + i].y - e.y, by, what .. ": and its place, piece " .. i)
	end
	return n
end

-- ---- the pane ------------------------------------------------------------------------------------------------------------
-- FAULT: Pane.lua without its Lists; Professions called beside Gathering (the received one twice, with a row to a page the pane doesn't have).
T.case("A1 a received Gathering List, a received Pre-Craft List and a sent list: each once, above the same route, nothing leads to another page", function()
	local main = Start()
	Send(main, MOO, "gather", HERB, 10)
	Send(main, MOO, "craft", PART, 10)
	local w = Login(MOO)
	Send(w, MAIN, "gather", HERB, 7)
	w.Route()
	local route = w.Without()
	local page = w.Draw()
	local n = Under(page, route, "the pane")
	local a = Once(page, "Gathering List From Main", "received, to gather")
	local b = Once(page, "Pre-Craft List From Main", "received, to craft")
	local c = Once(page, "Waiting on Main", "sent")
	T.ok(a.y < b.y and b.y < c.y, "the received ones first")
	T.ok(c.y < page[n + 1].y, "all of them above the route")
	T.eq(Count(page, "10 Left"), 0, "not the short row of the Professions page")
	for i = 1, n do if page[i].row then page[i].frame:Click() end end
	T.eq(w.shown, 0, "no row opens the Gathering page")
end)

-- FAULT: a rule, a gap or a heading drawn with no list; or left there after the last one went.
T.case("A2 no lists: exactly the page without the feature, before a list and again after its Cancel", function()
	local w = Start()
	w.Route()
	local plain = Whole(w.Without())
	T.eq(Whole(w.Draw()), plain, "no list yet")
	Send(w, MOO, "craft", PART, 10)
	T.eq((Count(w.Draw(), "Waiting on Moo")) > 0, true, "(a list: drawn)")
	w.Click("Cancel")
	T.eq(Whole(w.Page()), plain, "cancelled: as before it")
end)

-- FAULT: RoutePage.Draw's second pass without ctx.again (the lists gone), or Lists called again without the Begin before it (twice).
T.case("A3 the route drawn twice over (Switch held in its place on a shorter route): the lists once, still above it", function()
	local w = Start()
	Send(w, MOO, "gather", HERB, 10)
	w.plans[TAILOR] = Plan(TAILOR, 4, 5000)
	w.Route()
	w.ns.Route.Switch = function()
		w.plans[TAILOR] = Plan(TAILOR)
		return true
	end
	w.at, w.calls = 0, 0
	local pressed = w.Click("Switch")
	T.eq(w.calls, 2, "(the page was started over once)")
	local page = w.Page()
	Once(page, "Waiting on Moo", "after the second pass")
	T.ok(select(2, Count(page, "Waiting on Moo")).y < 20, "at the top")
	local slot
	for _, e in ipairs(page) do if e.button and e.text == "Switched" then slot = e end end
	T.ok(slot ~= nil, "(the switch was taken)")
	T.eq(slot.y - w.at, pressed.y, "and its button stays where it was pressed")
end)

-- FAULT: Lists without its pcall, or inside the route's.
T.case("A4 a fault while the lists are drawn: said once, and the whole route is still there", function()
	local w = Start()
	Send(w, MOO, "gather", HERB, 10)
	w.Route()
	local route = w.Without()
	w.ns.WorkListPage.Pane = function() error("planted fault") end
	local page = w.Draw()
	local errors = ERRORS
	ERRORS = {}
	T.eq(#errors, 1, "one error")
	T.ok(errors[1]:find("planted fault", 1, true) ~= nil, "the planted one: " .. errors[1])
	T.eq(Under(page, route, "after the fault"), 1, "one line above the route")
	T.eq(page[1].text, "Something went wrong drawing this page.", "that says so")
	T.eq(w.ns.ShowingPlan(), false, "and no lists are on show")
end)

-- FAULT: a page drawn for show, its presses not reaching WorkLists; or no redraw of the pane after one.
T.case("A5 Mark as Sent, Decline and Cancel, pressed in the pane, change the list and the page", function()
	local id = Send(Start(), MOO, "gather", HERB, 10)
	local w = Login(MOO)
	w.WL.Gained(HERB, "g", 4)
	w.Route()
	w.Click("Mark as Sent")
	T.eq(w.WL.Get(id).items[1].sent, 0, "the first press opens the amounts")
	w.Click("Mark as Sent")
	T.eq(w.WL.Get(id).items[1].sent, 4, "the second marks the 4")
	Once(w.Page(), "In Mail 4", "the page says so")

	id = Send(Start(), MOO, "craft", PART, 10)
	w = Login(MOO)
	w.Route()
	w.Click("Decline")
	T.eq(w.WL.Status(id), "declined", "Decline")
	T.eq(Count(w.Page(), "Pre-Craft List From Main"), 0, "and off the page")

	w = Start()
	id = Send(w, MOO, "gather", HERB, 10)
	w.Route()
	w.Click("Cancel")
	T.eq(w.WL.Status(id), "cancelled", "Cancel")
	T.eq(Count(w.Page(), "Waiting on Moo"), 0, "and off the page")
end)

-- FAULT: the lists drawn whatever the setting; or Professions changed for the pane's sake (its row to the Gathering page gone).
T.case("A6 the Recipes Window in use: the pane never asks for the lists, Professions and Gathering as they were", function()
	local main = Start()
	Send(main, MOO, "gather", HERB, 10)
	local w = Login(MOO)
	w.Route()
	T.ok(w.calls > 0, "(with the Docked Pane it does)")
	w = Login(MOO, "recipes")
	local page = w.Route()
	T.eq(w.calls, 0, "never asked")
	T.eq(Count(page, "Gathering List From Main"), 0, "and none on the page")
	T.eq(w.ns.ShowingPlan(), false, "nor waited on")
	local d = PG.NewDoc()
	T.eq(w.ns.WorkListPage.Professions(d), true, "Professions draws")
	local row = d:Find("Gathering List From Main")
	T.ok(row ~= nil and row.sub == "10 Left", "a row for the received list")
	T.eq(d:Button("Mark as Sent"), nil, "without its buttons")
	row.onClick()
	T.eq(w.shown, 1, "that opens the Gathering page")
	d = PG.NewDoc()
	T.eq(w.ns.WorkListPage.Gathering(d), true, "Gathering draws")
	T.ok(d:Find("Gathering List From Main") ~= nil and d:Button("Mark as Sent") ~= nil, "the list with its buttons")
end)

-- FAULT: ns.Get("window") ~= "pane" for == "recipes": attached, and no lists.
T.case("A7 the Default Window while DaylightMogul runs the professions: the pane on its window has the lists too", function()
	local main = Start("game")
	Send(main, MOO, "gather", HERB, 10)
	local w = Login(MOO, "game")
	DaylightMogul = { API = { Craft = { Owns = function() return true end } } }
	DaylightMogulCraft = NewObj("Frame", nil, UIParent)
	local ok, err = pcall(function()
		w.Route("TRADE_SKILL_SHOW")
		T.eq(w.ns.state.mode, "mogul", "(on DaylightMogul's window)")
		local route = w.Without()
		local page = w.Draw()
		Under(page, route, "the pane")
		Once(page, "Gathering List From Main", "received")
		T.eq(w.ns.ShowingPlan(), true, "and what is on hand draws it again")
	end)
	DaylightMogul, DaylightMogulCraft = nil, nil
	if not ok then error(err, 0) end
end)

-- FAULT: Core.lua's ShowingPlan without the pane; or the pane's answer without its tab, its fold or its lists.
T.case("A8 ns.ShowingPlan: only with the pane shown and unfolded, on its Route tab, with lists on it", function()
	local w = Start()
	w.Route()
	T.eq(w.ns.ShowingPlan(), false, "no lists")
	Send(w, MOO, "gather", HERB, 10)
	T.run(1)
	T.eq(w.ns.ShowingPlan(), true, "a list")
	local tabs = w.Pane.Root().tabs
	tabs[1]:Click()
	T.eq(w.ns.ShowingPlan(), false, "another tab")
	tabs[3]:Click()
	T.eq(w.ns.ShowingPlan(), true, "back on Route")
	-- (The fold's slide, played to its end.)
	local function Fold()
		w.Pane.Tab():Click()
		for _, f in ipairs(ALL) do
			local slide = rawget(f, "scripts") and f.scripts.OnUpdate
			if slide then slide(f, 1) end
		end
		T.run(1)
	end
	Fold()
	T.eq(w.ns.ShowingPlan(), false, "folded")
	Fold()
	T.eq(w.ns.ShowingPlan(), true, "unfolded")
	w.win:Hide()
	T.eq(w.ns.ShowingPlan(), false, "the window shut")
	w.win:Show()
	w.Draw()
	w.Click("Cancel")
	T.eq(w.ns.ShowingPlan(), false, "the last list gone")
end)

-- FAULT: Lists without holdLists: the page moves by the new list's height under the mouse; or held at the top too, where the list should be seen.
T.case("A9 Send with the page scrolled: the route stays where it is on screen under the new list; at the top, the list is seen", function()
	for _, from in ipairs({ 60, 0 }) do
		local what = "scrolled to " .. from
		local w = Start()
		w.Route()
		w.Click("Send Pre-Craft List")
		w.at = from
		local first
		for _, e in ipairs(w.Page()) do if not first and e.text ~= "" then first = e end end
		T.eq((Count(w.Page(), first.text)), 1, what .. ": (the route's first line, " .. first.text .. ", is there once)")
		local screen = first.y - w.at
		w.Click("Send to Moo")
		T.eq(#w.WL.From(), 1, what .. ": (sent)")
		local page = w.Page()
		local _, now = Count(page, first.text)
		local _, list = Count(page, "Pre-Craft List · Waiting on Moo")
		T.ok(list ~= nil and now ~= nil and list.y < now.y, what .. ": the list is above the route\n   on the page: " .. Texts(page))
		if from > 0 then
			T.ok(w.doc.scroll:GetVerticalScrollRange() >= from + now.y - first.y, what .. ": (the page is long enough to hold it)")
			T.eq(now.y - w.at, screen, what .. ": the route didn't move on screen")
		else
			T.eq(w.at, 0, what .. ": still at the top")
		end
	end
end)

-- ---- the login lines -----------------------------------------------------------------------------------------------------
local IN_PANE = "The lists are in the Docked Pane (Route tab, with a crafting profession open) or the Recipes Window."
local IN_OPTIONS = "To see the lists, set Profession Window to Recipes Window in the options."
-- Main's list, declined by Moo.
local function Declined(kind)
	local id = Send(Start(), MOO, kind, kind == "craft" and PART or HERB, 10)
	T.eq(Login(MOO).WL.Decline(id), true, "(declined)")
	return id
end

-- FAULT: Login looking at open lists alone; the line said once and never again; or the line about the window said with no other.
T.case("A10 a declined list: one line at every login until it is dismissed, then none, and none about where", function()
	for kind, line in pairs({ gather = "Moo declined a Gathering List.", craft = "Moo declined a Pre-Craft List." }) do
		local id = Declined(kind)
		local w
		for _, time in ipairs({ "first", "second" }) do
			w = Login(MAIN)
			T.eq(w.Said(), line .. "\n" .. IN_PANE, kind .. ": the " .. time .. " login")
		end
		T.eq(w.WL.Dismiss(id), true, "(dismissed)")
		T.eq(Login(MAIN).Said(), "", kind .. ": dismissed: nothing at all")
	end
end)

-- FAULT: the setting's word taken without asking for a window to dock to; or a line for the Recipes Window, which has the pages.
T.case("A11 where to see them: by the window in use, once however many lists, and nothing with the Recipes Window", function()
	Declined("gather")
	local line = "Moo declined a Gathering List."
	T.eq(Login(MAIN, "pane").Said(), line .. "\n" .. IN_PANE, "the Docked Pane")
	T.eq(Login(MAIN, "game").Said(), line .. "\n" .. IN_OPTIONS, "the Default Window")
	T.eq(Login(MAIN, "pane", true).Said(), line .. "\n" .. IN_OPTIONS, "the Docked Pane with nothing to dock to")
	T.eq(Login(MAIN, "recipes").Said(), line, "the Recipes Window: the list's line alone")
	local w = Login(MAIN, "pane")
	Send(w, MOO, "gather", HERB, 10)
	Send(w, MOO, "craft", PART, 10)
	T.eq(Login(MOO, "pane").Said(), "Gathering List from Main: 10 left.\nPre-Craft List from Main: 10 left.\n" .. IN_PANE, "two lists received: said once")
end)

return T.done()
