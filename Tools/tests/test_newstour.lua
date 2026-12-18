-- The What's New tour (Guide.lua, as GloweyLib's Guide MINOR 4): after an update the note offers
-- Start Tour (main) and Okay only when a listed version has a tour step that can run; the tour
-- walks the new steps, leaving out silently a step whose when() is false, whose target shows
-- nothing or whose open() fails; Escape skips it (the toast names What's New), a fight ends it,
-- newsSeen is set once, and it never starts over another plugin's guide. Loads Guide.lua itself
-- with a spec of its own (RecipesGuide.lua's news are the release's, not these).
-- luacheck: globals GAME DaylightUI DaylightRecipesDB NS DaylightGuides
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
	Note().main:Click()
	T.ok(not Guide.Running(), "Start Tour refused while another guide is up")
	DaylightGuides.Other = nil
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

return T.done()
