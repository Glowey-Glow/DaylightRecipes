-- The What's New tour (Guide.lua, as GloweyLib's Guide MINOR 4): after an update the note offers
-- Start Tour (main) and Okay only when a listed version has a tour step that can run; the tour
-- walks the new steps, leaving out silently a step whose when() is false, whose target shows
-- nothing or whose open() fails; Escape skips it (the toast names What's New), a fight ends it,
-- newsSeen is set once, and it never starts over another plugin's guide. Loads Guide.lua itself
-- with a spec of its own (RecipesGuide.lua's news are the release's, not these).
-- Then what comes before a tour: a news entry's offer (the note's main button) and spec.first (the
-- welcome's Start Tour, on the note and on its page in Daylight UI's setup guide). The tour isn't
-- lost to either and never runs twice, whatever they do. And a window of ours that is up (Guide.Hold):
-- nothing of the guide comes over it, and no other of ours in the moment before a tour.
-- luacheck: globals GAME ERRORS CHAT DaylightUI DaylightRecipesDB NS DaylightGuides DaylightUIInstaller StaticPopup_Visible
-- luacheck: read globals T Fire NewObj ADDON_ROOT ALL
local ns = NS

ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end
DaylightUI = { API = ns.API, Set = function(_, _, key, value) GAME.settings[key] = value end,
	Get = function() return true end }

DaylightRecipesDB = { guide = { welcomed = true, newsSeen = "1.0.0", tours = {} }, chars = {} }
local chunk = assert(loadfile(ADDON_ROOT .. "/Guide.lua"))
chunk("DaylightRecipes", ns)
local Guide = ns.Guide

local LOG = {}
local function log(s) LOG[#LOG + 1] = s end
local LIT = NewObj("Frame", "NewsTourLit")
LIT:SetSize(100, 40)
local WHEN_OK = true
local NEWS = {
	{ version = "2.0.0", lines = { "Thing one." }, tour = {
		{ title = "Lit", text = "On the frame.", key = "Look here.",
		  target = function() return LIT end,
		  open = function() log("open1") end, close = function(n) log("close1:" .. tostring(n and n.title)) end },
		{ title = "Never", text = "When says no.", when = function() return false end, target = function() return LIT end },
		{ title = "Gone", text = "No target.", target = function() return nil end,
		  open = function() log("open3") end, close = function() log("close3") end },
		{ title = "Broken", text = "Open fails.", target = function() return LIT end,
		  open = function() error("boom") end, close = function() log("close4") end },
		{ title = "Last", text = "A card.", when = function() return WHEN_OK end },
	} },
	{ version = "1.0.0", lines = { "Old thing." } },
}
Guide.Setup({ name = "Test", db = function() return DaylightRecipesDB end, tour = "main", news = NEWS })
Guide.AddTour("main", { steps = { { title = "M", text = "Main." } } })
Fire("ADDON_LOADED", "DaylightRecipes")

local function Note()
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "title") and rawget(o, "other") then return o end
	end
end
local function NoteUp() local n = Note() return n ~= nil and n:IsShown() end
local function Toasted(words)
	for _, o in ipairs(ALL) do
		local t = rawget(o, "textValue")
		if type(t) == "string" and t:find("Tour skipped", 1, true) and t:find(words, 1, true) then return true end
	end
	return false
end
local function Reset(seen)
	T.run(60)
	if Guide.Running() then Guide.Close() end
	if NoteUp() then Note():Hide() end
	DaylightRecipesDB.guide.newsSeen = seen
	LOG = {}
	WHEN_OK = true
end

T.case("the note offers Start Tour and Okay; the tour leaves out what can't show", function()
	Reset("1.0.0")
	Fire("PLAYER_LOGIN")
	T.run(5)
	T.ok(NoteUp(), "the What's New note after the update")
	local n = Note()
	T.eq(n.main.text:GetText(), "Start Tour", "its main button: Start Tour")
	T.eq(n.other.text:GetText(), "Okay", "and Okay")
	T.eq(DaylightRecipesDB.guide.newsSeen, "2.0.0", "newsSeen set as it shows")
	n.main:Click()
	T.ok(not NoteUp(), "the note goes")
	T.ok(Guide.Running(), "the tour runs")
	T.run(1)
	local card = Guide._Card()
	T.eq(card.title:GetText(), "Lit", "step 1: the lit frame")
	T.eq(card.count:GetText(), "1 / 4", "the when() = false step is not counted")
	T.eq(LOG[1], "open1", "open() ran")
	Guide.Next()
	T.run(3)
	T.eq(card.title:GetText(), "Last", "the missing target and the failing open() left out")
	T.eq(card.count:GetText(), "2 / 2", "the count follows")
	local all = table.concat(LOG, ",")
	T.ok(all:find("close1:Gone", 1, true), "close() told the next step (" .. all .. ")")
	T.ok(all:find("close3", 1, true) and all:find("close4", 1, true), "a left-out step's close() runs")
	Guide.Back()
	T.run(3)
	T.eq(card.title:GetText(), "Lit", "Back: to the first step")
	Guide.Next()
	T.run(3)
	Guide.Next()
	T.run(1)
	T.ok(not Guide.Running(), "Done ends it")
	T.eq(DaylightRecipesDB.guide.tours.whatsnew, true, "taken")
	T.eq(DaylightGuides.DaylightRecipes, nil, "the busy flag cleared")
	Fire("PLAYER_LOGIN")
	T.run(10)
	T.ok(not NoteUp(), "the next login: no note (newsSeen set once)")
end)

T.case("no step that can run: Okay and Retake Tour, as before", function()
	Reset("1.0.0")
	local tour = NEWS[1].tour
	NEWS[1].tour = { { title = "Never", text = "x", when = function() return false end } }
	Fire("PLAYER_LOGIN")
	T.run(5)
	T.ok(NoteUp(), "the note shows")
	T.eq(Note().main.text:GetText(), "Okay", "Okay is the main button")
	T.eq(Note().other.text:GetText(), "Retake Tour", "and Retake Tour")
	Note().main:Click()
	T.ok(not Guide.Running(), "no tour")
	NEWS[1].tour = nil
	Guide.News(true)
	T.eq(Note().main.text:GetText(), "Okay", "an entry without a tour: Okay")
	Note().main:Click()
	NEWS[1].tour = tour
	-- The options' What's New row offers it too.
	for _, it in ipairs(Guide.HelpGroup().items) do if it.label == "What's New" then it.func() end end
	T.eq(Note().main.text:GetText(), "Start Tour", "the What's New row offers Start Tour")
	Note().main:Click()
	T.run(1)
	T.ok(Guide.Running(), "and runs it")
	Guide.Close()
end)

T.case("Escape skips it, a fight ends it", function()
	Reset("1.0.0")
	Guide.News(false)
	Note().main:Click()
	T.run(1)
	local card = Guide._Card()
	T.ok(Guide.Running(), "running")
	card.scripts.OnKeyDown(card, "ESCAPE")
	T.ok(not Guide.Running(), "Escape skips it")
	T.ok(Toasted("What's New"), "the toast names What's New")
	T.ok(table.concat(LOG, ","):find("close1", 1, true), "close() ran")
	LOG = {}
	Guide.News(true)
	Note().main:Click()
	T.run(1)
	T.ok(Guide.Running(), "running again")
	Fire("PLAYER_REGEN_DISABLED")
	T.ok(not Guide.Running(), "a fight ends it")
	T.ok(table.concat(LOG, ","):find("close1", 1, true), "close() ran in the fight")
	T.eq(DaylightGuides.DaylightRecipes, nil, "not busy after")
end)

T.case("never over another plugin's guide", function()
	Reset("1.0.0")
	DaylightGuides.Other = true
	Fire("PLAYER_LOGIN")
	T.run(12)
	T.ok(not NoteUp(), "the note waits while another guide is up")
	T.eq(DaylightRecipesDB.guide.newsSeen, "1.0.0", "newsSeen not set while waiting")
	DaylightGuides.Other = nil
	-- (A guide that tells nobody as it frees the flag, as an older plugin release's: Guide.lua asks
	-- again at the next click, GLOBAL_MOUSE_UP, not every 5 s.)
	Fire("GLOBAL_MOUSE_UP")
	T.run(6)
	T.ok(NoteUp(), "then shows")
	DaylightGuides.Other = true
	CHAT = {}
	Note().main:Click()
	T.run(30)
	T.ok(not Guide.Running(), "Start Tour: not over another guide")
	T.eq(table.concat(CHAT, "\n"), "Test: The tour starts when this guide closes.", "the player is told, once")
	DaylightGuides.Other = nil
	Fire("GLOBAL_MOUSE_UP")
	T.run(0.1)
	T.ok(Guide.Running(), "and it starts once that guide is gone")
	Guide.Close()
end)

-- Daylight UI's options as its real code behaves (Options/Panel.lua Show/Toggle/IsShown, Motion.lua's
-- Vanish: shown at full alpha while it fades, closed in IsShown's word from the fade's start; Show
-- stops the fade), the fade never ending, as the moment after a step's close() in the game. Host's
-- own reads as Host.lua's: OptionsShown by the window's alpha, ToggleOptions as "/dui".
T.case("the options end as they were before the tour, whatever its steps did", function()
	Reset("1.0.0")
	local frame = { shown = false, alpha = 1 }
	local P, current = {}, "home"
	function P.IsShown() return frame.shown and not frame.vanishing end
	function P.Show(id) current = id or current frame.vanishing = nil frame.alpha = 1 frame.shown = true end
	function P.Toggle() if P.IsShown() then frame.vanishing = true else P.Show() end end
	function P.Current() return current end
	local was = { DaylightUI.OptionsPanel, ns.Host.OptionsShown, ns.Host.ToggleOptions, ns.Host.OpenOptions }
	DaylightUI.OptionsPanel = P
	ns.Host.OptionsShown = function() return frame.shown and frame.alpha > 0.5 end
	ns.Host.ToggleOptions = function() P.Toggle() end
	ns.Host.OpenOptions = function(page) P.Show("DaylightRecipes." .. tostring(page)) end
	local function Tour(n, close)
		local steps = { { title = "Opt", text = "On the options.", target = function() return LIT end,
			open = function() Guide.OpenOptions("p") end,
			close = close ~= false and function() if P.IsShown() then P.Toggle() end end or nil } }
		for i = 2, n do steps[i] = { title = "Card" .. i, text = "A card." } end
		NEWS[1].tour = steps
	end
	local function Start()
		Guide.News(true)
		Note().main:Click()
		return Guide.Running()
	end
	local tour = NEWS[1].tour
	Tour(1)
	T.ok(Start(), "a one-step tour runs")
	T.run(1)
	T.ok(P.IsShown(), "its step opened the options")
	Guide.Next()
	T.run(1)
	T.ok(not Guide.Running(), "done")
	T.ok(not P.IsShown(), "the last step closed the options: they stay closed")
	Tour(3)
	T.ok(Start(), "a three-step tour runs")
	T.run(1)
	T.ok(P.IsShown(), "the options open on step 1")
	Guide.Skip()
	T.run(1)
	T.ok(not P.IsShown(), "skipped on the options step: closed, as before the tour")
	Tour(1, false)
	T.ok(Start(), "runs again")
	T.run(1)
	Guide.Next()
	T.run(1)
	T.ok(not P.IsShown(), "left open by a step: closed at the end")
	for _, how in ipairs({ "Next", "Skip" }) do
		Tour(how == "Next" and 1 or 2)
		P.Show("Other.page")
		T.ok(Start(), how .. ": runs over open options")
		T.run(1)
		T.ok(P.IsShown() and P.Current() == "DaylightRecipes.p", how .. ": the step's page shows")
		Guide[how]()
		T.run(1)
		T.ok(P.IsShown(), how .. ": the options open again after the tour")
		T.eq(P.Current(), "Other.page", how .. ": on the page they were on")
		frame.shown, frame.vanishing = false, nil
	end
	P.Show("x")
	P.Toggle()
	Guide.CloseOptions()
	T.ok(not P.IsShown(), "CloseOptions on a fading window: still closed")
	NEWS[1].tour = tour
	DaylightUI.OptionsPanel, ns.Host.OptionsShown, ns.Host.ToggleOptions, ns.Host.OpenOptions = was[1], was[2], was[3], was[4]
end)

-- (Audit OPT-A-4, 2026-12-17: the layer looked at its step every 0.2 s for as long as a tour showed.)
T.case("a step's done() is looked at in bursts after a click or a cast, never every 0.2 s", function()
	Reset("1.0.0")
	local tour = NEWS[1].tour
	local done, asked = false, 0
	NEWS[1].tour = {
		{ title = "Wait", text = "Do it.", target = function() return LIT end,
		  done = function() asked = asked + 1 return done end },
		{ title = "After", text = "Next card." },
	}
	Guide.News(true)
	Note().main:Click()
	T.run(1)
	local card = Guide._Card()
	T.eq(card.title:GetText(), "Wait", "on the waiting step")
	local layer = card:GetParent()
	T.run(5)
	T.eq(layer.scripts.OnUpdate, nil, "no look every 0.2 s on the layer")
	local was = asked
	T.run(30)
	T.eq(asked, was, "nothing happened for 30 s: done() not asked again")
	-- What the step waits for happens, then a click: looked at within the burst.
	done = true
	Fire("GLOBAL_MOUSE_UP")
	T.run(0.5)
	T.eq(card.title:GetText(), "After", "a click: done() seen, the tour moved on")
	-- A cast starts a burst too.
	Guide.Back()
	T.run(1)
	done = false
	T.run(5)
	done = true
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player")
	T.run(0.5)
	T.eq(card.title:GetText(), "After", "a cast: done() seen")
	Guide.Close()
	NEWS[1].tour = tour
end)

-- ---- a news entry's offer ---------------------------------------------------------------------------
-- fn() with these fields of news entry i (false: without that one); they are put back after it, a failed case's too.
local function With(i, fields, fn)
	local entry, was = NEWS[i], {}
	for k, v in pairs(fields) do
		was[k] = entry[k]
		entry[k] = v or nil
	end
	local ok, err = pcall(fn)
	for k in pairs(fields) do entry[k] = was[k] end
	if not ok then error(err, 0) end
end
-- The note's two buttons.
local function Buttons() return Note().main.text:GetText() .. " / " .. Note().other.text:GetText() end

T.case("an offer: the main button beside Start Tour, and the tour once what it opened is over", function()
	Reset("1.0.0")
	local calls, after = 0, nil
	With(1, { offer = { label = "Try It", fn = function(fn) calls, after = calls + 1, fn end } }, function()
		Guide.News(false)
		T.eq(Buttons(), "Try It / Start Tour", "its buttons")
		T.eq(DaylightRecipesDB.guide.newsSeen, "2.0.0", "read as it shows")
		Note().main:Click()
		T.ok(not NoteUp(), "the note goes")
		T.eq(calls, 1, "the offer's fn once")
		T.eq(type(after), "function", "given what to call once the tour may follow")
		T.run(30)
		T.ok(not Guide.Running(), "no tour before that")
		after()
		after()
		T.run(2)
		T.ok(Guide.Running() and Guide._Card().title:GetText() == "Lit", "then What's New's tour")
		Guide.Close()
		after()
		T.run(5)
		T.ok(not Guide.Running(), "once, however often it is called")
		Guide.News(true)
		Note().other:Click()
		T.ok(Guide.Running(), "Start Tour: the tour at once")
		T.eq(calls, 1, "without the offer")
		Guide.Close()
	end)
end)

T.case("an offer and no tour that can run: Okay beside it, nothing given to call", function()
	Reset("1.0.0")
	local never = { { title = "Never", text = "x", when = function() return false end } }
	for _, tour in ipairs({ false, never }) do
		local calls, after = 0, nil
		With(1, { tour = tour, offer = { label = "Try It", fn = function(fn) calls, after = calls + 1, fn end } }, function()
			Guide.News(true)
			T.eq(Buttons(), "Try It / Okay", "its buttons")
			Note().other:Click()
			T.ok(not NoteUp() and calls == 0, "Okay only closes the note")
			Guide.News(true)
			Note().main:Click()
			T.eq(calls, 1, "the offer's fn")
			T.eq(after, nil, "nothing follows it")
			T.run(5)
			T.ok(not Guide.Running(), "no tour")
		end)
	end
end)

T.case("an offer whose when() says no or fails: the note as without one", function()
	Reset("1.0.0")
	for what, when in pairs({ no = function() return false end, fails = function() error("boom") end }) do
		local offer = { label = "Try It", fn = function() end, when = when }
		With(1, { offer = offer }, function()
			Guide.News(true)
			T.eq(Buttons(), "Start Tour / Okay", what .. ", with a tour")
		end)
		With(1, { offer = offer, tour = false }, function()
			Guide.News(true)
			T.eq(Buttons(), "Okay / Retake Tour", what .. ", without one")
		end)
	end
end)

T.case("several offers: the newest listed entry's that applies", function()
	Reset("1.0.0")
	local on = true
	local new = { label = "New", fn = function() end, when = function() return on end }
	With(1, { offer = new }, function()
		With(2, { offer = { label = "Old", fn = function() end } }, function()
			Guide.News(true)
			T.eq(Buttons(), "New / Start Tour", "both apply")
			on = false
			Guide.News(true)
			T.eq(Buttons(), "Old / Start Tour", "the newest doesn't")
			DaylightRecipesDB.guide.newsSeen = "1.0.0"
			Guide.News(false)
			T.eq(Buttons(), "Start Tour / Okay", "the older one read before: not in this note, nor its offer")
		end)
	end)
end)

T.case("an offer that fails: said, and the tour still comes, once", function()
	for what, fn in pairs({ before = function() error("the offer broke") end,
		after = function(after) after() error("the offer broke") end }) do
		Reset("1.0.0")
		With(1, { offer = { label = "Try It", fn = fn } }, function()
			Guide.News(false)
			Note().main:Click()
			T.ok(#ERRORS == 1 and ERRORS[1]:find("the offer broke", 1, true), what .. " it called: its error reported")
			ERRORS = {}
			T.run(2)
			T.ok(Guide.Running(), what .. " it called: the tour")
			Guide.Close()
			T.run(5)
			T.ok(not Guide.Running(), what .. " it called: once")
		end)
	end
end)

-- ---- a window of ours up (Guide.Hold) -----------------------------------------------------------------
-- fn(close) with one up until close(), or until the end.
local function WithOurs(fn)
	local function close() Guide.Hold("ours", false) end
	Guide.Hold("ours", true)
	local ok, err = pcall(fn, close)
	close()
	if not ok then error(err, 0) end
end

T.case("What's New waits for a window of ours, and comes as it closes", function()
	Reset("1.0.0")
	WithOurs(function(close)
		Fire("PLAYER_LOGIN")
		T.run(30)
		T.ok(not NoteUp(), "not over it")
		T.eq(DaylightRecipesDB.guide.newsSeen, "1.0.0", "nor taken for read")
		close()
		T.run(0.05)
		T.ok(NoteUp(), "a frame after it closes")
		Note().other:Click()
	end)
end)

T.case("the tour an offer is followed by: over no window of ours, and none of them in the moment before it", function()
	Reset("2.0.0")
	Fire("PLAYER_LOGIN")
	T.run(5)
	T.eq(Guide.Busy(), false, "(nothing up or still to come)")
	local after
	With(1, { offer = { label = "Try It", fn = function(fn) after = fn end } }, function()
		Guide.News(true)
		Note().main:Click()
		after()
		T.eq(Guide.Busy(), true, "the tour is due: the others wait from then on")
		WithOurs(function(close)
			T.run(30)
			T.ok(not Guide.Running(), "one is up all the same: no tour over it")
			close()
			T.eq(Guide.Busy(), true, "it closes: still the tour's turn")
			T.run(0.05)
			T.ok(Guide.Running(), "a frame later: the tour")
		end)
		Guide.Close()
		T.run(5)
		T.eq(Guide.Busy(), false, "over: the others' turn")
	end)
end)

T.case("the window an offer opened holds back the others, not its own tour", function()
	for what, finish in pairs({ ["let go before after()"] = function(after) Guide.Hold("styles", false) after() end,
		["let go behind it"] = function(after) after() Guide.Hold("styles", false) end }) do
		Reset("1.0.0")
		local after
		With(1, { offer = { label = "Try It", fn = function(fn) after = fn Guide.Hold("styles", true) end } }, function()
			Guide.News(false)
			Note().main:Click()
			T.run(1000)
			finish(after)
			T.run(0.6)
			T.ok(Guide.Running(), what .. ": the tour")
			Guide.Close()
		end)
	end
end)

T.case("held for one of the game's boxes: let go when the game shows none", function()
	Reset("2.0.0")
	local box
	StaticPopup_Visible = function(which) return which == "DAYLIGHTRECIPES_DUI_PROFIT" and box or nil end
	local ok, err = pcall(function()
		Guide.Hold("profit", true)
		T.eq(DaylightGuides.DaylightRecipes, true, "held as it is asked")
		T.run(0.05)
		T.eq(DaylightGuides.DaylightRecipes, nil, "none on the screen: let go a frame later")
		box = "StaticPopup1"
		Guide.Hold("profit", true)
		T.run(30)
		T.eq(DaylightGuides.DaylightRecipes, true, "on the screen: held until it closes")
		Guide.Hold("profit", false)
		box = nil
		WithOurs(function()
			T.run(30)
			T.eq(DaylightGuides.DaylightRecipes, true, "a window of our own isn't looked for there")
		end)
	end)
	StaticPopup_Visible = nil
	Guide.Hold("profit", false)
	if not ok then error(err, 0) end
end)

-- ---- spec.first: what the welcome's Start Tour shows before the tour ----------------------------------
-- (Another Setup in the same file: from here on the guide has no news.)
-- The welcome of a plugin with these fields, its main button pressed (or the other: "other").
local function Welcomed(fields, button)
	Reset("2.0.0")
	local s = { name = "Test", db = function() return DaylightRecipesDB end, tour = "main" }
	for k, v in pairs(fields) do s[k] = v end
	Guide.Setup(s)
	Guide.Welcome()
	Note()[button or "main"]:Click()
end
-- fn() with a stand-in for Daylight UI's setup window, shown.
local function WithSetup(fn)
	DaylightUIInstaller = NewObj("Frame", "DaylightUIInstaller")
	local ok, err = pcall(fn, DaylightUIInstaller)
	DaylightUIInstaller.shown = false
	DaylightUIInstaller = nil
	if not ok then error(err, 0) end
end
-- The error of a first that failed ("boom"), said once.
local function Failed(what)
	T.ok(#ERRORS == 1 and ERRORS[1]:find("boom", 1, true), what .. ": its error reported")
	ERRORS = {}
end

T.case("first takes over: the tour once it says so, once", function()
	local asked, after = 0, nil
	Welcomed({ first = function(fn) asked, after = asked + 1, fn return true end })
	T.eq(asked, 1, "asked once")
	T.run(30)
	T.ok(not Guide.Running(), "no tour before it says so")
	after()
	after()
	T.run(2)
	T.ok(Guide.Running() and Guide._Card().title:GetText() == "M", "then the plugin's tour")
	Guide.Close()
	after()
	T.run(5)
	T.ok(not Guide.Running(), "once, however often it is called")
end)

T.case("first doesn't take over, or fails: the tour at once, and none after it", function()
	for what, answer in pairs({ no = function() return false end, nothing = function() end, fails = function() error("boom") end }) do
		local after
		Welcomed({ first = function(fn) after = fn return answer() end })
		if what == "fails" then Failed(what) end
		T.ok(Guide.Running(), what .. ": the tour at once")
		Guide.Close()
		after()
		T.run(5)
		T.ok(not Guide.Running(), what .. ": told later, no second one")
	end
end)

T.case("first is over before it returns: one tour, whatever it answers", function()
	for what, answer in pairs({ yes = function() return true end, no = function() return false end, fails = function() error("boom") end }) do
		Welcomed({ first = function(after) after() return answer() end })
		if what == "fails" then Failed(what) end
		T.run(2)
		T.ok(Guide.Running(), what .. ": the tour")
		Guide.Close()
		T.run(5)
		T.ok(not Guide.Running(), what .. ": once")
	end
end)

T.case("first belongs to Start Tour alone, and a plugin without it is as before", function()
	local asked, opened, no = 0, 0, 0
	local first = function() asked = asked + 1 return true end
	Welcomed({ first = first, main = { label = "Open It", fn = function() opened = opened + 1 end } })
	T.eq(opened, 1, "a main button of the plugin's own: that")
	Welcomed({ first = first, decline = { label = "No", fn = function() no = no + 1 end } }, "other")
	T.eq(no, 1, "the second answer: that")
	T.run(5)
	T.eq(asked, 0, "first is asked by neither")
	T.ok(not Guide.Running(), "and no tour")
	Welcomed({})
	T.ok(Guide.Running(), "without first: the tour at once")
	Guide.Close()
end)

-- A guide of its own (Guide.lua once more) for a new player, whose welcome is a page of Daylight UI's setup guide. Its
-- guide, and the page's first button.
local function NewPlayer(fields)
	local page
	local own = setmetatable({ me = { AddInstaller = function(s) page = s return true end } }, { __index = ns })
	chunk("DaylightRecipes", own)
	local db = {}
	local s = { name = "Own", db = function() return db end, tour = "main" }
	for k, v in pairs(fields) do s[k] = v end
	own.Guide.Setup(s)
	own.Guide.AddTour("main", { steps = { { title = "Own", text = "Main." } } })
	Fire("PLAYER_LOGIN")
	return own.Guide, page.pages[1].buttons[1]
end

T.case("the setup guide's Start Tour says what comes next", function()
	Reset("2.0.0")
	local first = function() return true end
	for _, e in ipairs({
		{ {}, "The tour starts when this guide closes." },
		{ { first = first }, "When this guide closes: Pick a Look, then the tour." },
		{ { first = first, main = { label = "Open It", fn = function() end } }, "Opens when this guide closes." } }) do
		local own, button = NewPlayer(e[1])
		T.eq(button.onClick(), e[2], "its answer")
		T.run(5)
		if own.Running() then own.Close() end
	end
end)

T.case("from the setup guide: first as its window goes, the tour as the window first opened goes", function()
	Reset("2.0.0")
	WithSetup(function(window)
		local asked = 0
		-- (As Modules/Styles.lua does with Daylight UI: shown in the same window, and said at once.)
		local own, button = NewPlayer({ first = function(after)
			asked = asked + 1
			window:Show()
			after()
			return true
		end })
		button.onClick()
		T.run(60)
		T.eq(asked, 0, "nothing while the setup guide is up")
		window:Hide()
		T.run(0.05)
		T.eq(asked, 1, "a frame after it goes: first")
		T.run(60)
		T.ok(not own.Running(), "no tour while its window is up")
		window:Hide()
		T.run(0.05)
		T.ok(own.Running(), "a frame after that goes: the tour")
		own.Close()
		T.run(5)
		T.ok(asked == 1 and not own.Running(), "each once")
	end)
end)

T.case("from the setup guide: a first that fails is reported, and the tour comes once", function()
	Reset("2.0.0")
	WithSetup(function(window)
		local own, button = NewPlayer({ first = function() error("boom") end })
		button.onClick()
		T.run(5)
		T.eq(#ERRORS, 0, "not asked while the setup guide is up")
		window:Hide()
		T.run(0.05)
		Failed("as its window goes")
		T.ok(own.Running(), "the tour")
		own.Close()
		T.run(5)
		T.ok(not own.Running(), "once")
	end)
end)

T.case("no time limit for the tour after first; the setup guide's own Start Tour keeps its ten minutes", function()
	Reset("2.0.0")
	WithSetup(function(window)
		local own, button = NewPlayer({ first = function(after)
			window:Show()
			after()
			return true
		end })
		button.onClick()
		window:Hide()
		T.run(3600)
		T.ok(window:IsShown() and not own.Running(), "what first opened is up for an hour: no tour yet")
		window:Hide()
		T.run(0.05)
		T.ok(own.Running(), "a frame after it goes: the tour")
		own.Close()
	end)
	WithSetup(function(window)
		local own, button = NewPlayer({})
		button.onClick()
		T.run(700)
		window:Hide()
		T.run(5)
		T.ok(not own.Running(), "the setup guide left open for over ten minutes after its Start Tour: none")
	end)
end)

return T.done()
