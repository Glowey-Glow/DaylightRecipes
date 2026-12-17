-- Guide.lua waits without polling (as GloweyLib's Guide MINOR 7): the What's New note at login
-- (Greet), the first-time tour toast (Guide.Offer) and what waits for Daylight UI's setup guide are
-- asked once, then again only at a moment what held them can have gone: a fight's end
-- (PLAYER_REGEN_ENABLED), our own busy flag clearing, Daylight UI's setup window hiding, another
-- plugin's guide of GloweyLib MINOR 7 freeing its flag (impl.Freed), and, only while a guide that
-- tells nobody holds the shared flag, the next click (GLOBAL_MOUSE_UP). No timer is scheduled while
-- held; the old limits stay (10 min for the note, 60 s for the toast). Our flag clearing tells
-- GloweyLib's guides (impl.Freed, state.heard). Each case fails on 105ba45 (retries every 5 s / 2 s).
-- luacheck: globals GAME DaylightUI DaylightRecipesDB NS DaylightGuides DaylightUIInstaller GloweyGuide
-- luacheck: globals InCombatLockdown C_Timer EVENTS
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
Guide.Setup({ name = "Test", db = function() return DaylightRecipesDB end, tour = "main",
	news = { { version = "2.0.0", lines = { "Thing one." } }, { version = "1.0.0", lines = { "Old." } } } })
Guide.AddTour("main", { steps = { { title = "M", text = "Main." } } })
Guide.AddTour("shop", { steps = { { title = "S", text = "Shop." } } })
Fire("ADDON_LOADED", "DaylightRecipes")

-- Every timer asked for from here on, with the time it was asked.
local SCHED = {}
local realAfter = C_Timer.After
C_Timer.After = function(delay, fn)
	SCHED[#SCHED + 1] = { at = GAME.now, delay = delay }
	return realAfter(delay, fn)
end
local function TimersSince(t0)
	local n = 0
	for _, s in ipairs(SCHED) do if s.at > t0 then n = n + 1 end end
	return n
end

local function Note()
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "title") and rawget(o, "other") then return o end
	end
end
local function NoteUp() local n = Note() return n ~= nil and n:IsShown() end
local function Toasted()
	for _, o in ipairs(ALL) do
		local t = rawget(o, "textValue")
		if type(t) == "string" and t:find("Take the Tour", 1, true) and o:IsShown() then return true end
	end
	return false
end
local fighting = false
InCombatLockdown = function() return fighting end

-- (Every wait of the case before given up: past the 10-minute limit.)
local function Reset()
	fighting = false
	for k in pairs(DaylightGuides) do DaylightGuides[k] = nil end
	T.run(700)
	if NoteUp() then Note():Hide() end
	T.run(1)
	DaylightRecipesDB.guide.newsSeen = "1.0.0"
	DaylightRecipesDB.guide.welcomed = true
	DaylightRecipesDB.guide.tours = {}
	DaylightRecipesDB.guide.offered = nil
	for _, o in ipairs(ALL) do
		local t = rawget(o, "textValue")
		if type(t) == "string" and t:find("Take the Tour", 1, true) then o:Hide() end
	end
end

T.case("held by a guide that tells nobody: no timer while held, the next click shows it", function()
	Reset()
	DaylightGuides.OldPlugin = true
	Fire("PLAYER_LOGIN")
	T.run(5)
	local t0 = GAME.now
	T.run(300)
	T.ok(not NoteUp(), "the note waits while another guide is up")
	T.eq(TimersSince(t0), 0, "no timer asked for while held (was a retry every 5 s)")
	DaylightGuides.OldPlugin = nil
	Fire("GLOBAL_MOUSE_UP")
	T.run(0.05)
	T.ok(NoteUp(), "the next click: it shows")
end)

T.case("a fight: no timer while it lasts, shown as it ends", function()
	Reset()
	fighting = true
	Fire("PLAYER_LOGIN")
	T.run(5)
	local t0 = GAME.now
	T.run(120)
	T.ok(not NoteUp(), "nothing in a fight")
	T.eq(TimersSince(t0), 0, "no timer asked for in the fight")
	fighting = false
	Fire("PLAYER_REGEN_ENABLED")
	T.run(0.05)
	T.ok(NoteUp(), "shown a frame after the fight ends")
end)

T.case("Daylight UI's setup window: no timer while it is up, shown as it hides", function()
	Reset()
	DaylightUIInstaller = NewObj("Frame", "DaylightUIInstaller")
	rawset(DaylightUIInstaller, "GetAlpha", function() return 1 end)
	local ok, err = pcall(function()
		Fire("PLAYER_LOGIN")
		T.run(5)
		local t0 = GAME.now
		T.run(200)
		T.ok(not NoteUp(), "nothing over Daylight UI's setup guide")
		T.eq(TimersSince(t0), 0, "no timer asked for while it is up")
		DaylightUIInstaller:Hide()
		T.run(0.05)
		T.ok(NoteUp(), "shown a frame after it hides")
	end)
	DaylightUIInstaller.shown = false
	DaylightUIInstaller = nil
	if not ok then error(err, 0) end
end)

T.case("the note's 10-minute limit is kept", function()
	Reset()
	DaylightGuides.OldPlugin = true
	Fire("PLAYER_LOGIN")
	T.run(4 + 590)
	DaylightGuides.OldPlugin = nil
	Fire("GLOBAL_MOUSE_UP")
	T.run(0.05)
	T.ok(NoteUp(), "freed at 9 min 50 s: shown")
	Reset()
	DaylightGuides.OldPlugin = true
	Fire("PLAYER_LOGIN")
	T.run(4 + 610)
	DaylightGuides.OldPlugin = nil
	Fire("GLOBAL_MOUSE_UP")
	T.run(10)
	T.ok(not NoteUp(), "freed after 10 min: it waits for the next login")
end)

T.case("the tour toast: waits for the welcome without a timer, comes as the welcome note closes, 60 s limit", function()
	Reset()
	DaylightRecipesDB.guide.newsSeen = "2.0.0"
	DaylightRecipesDB.guide.welcomed = nil
	Guide.Offer("shop")
	T.run(1)
	local t0 = GAME.now
	T.run(30)
	T.ok(not Toasted(), "no toast before the welcome is answered")
	T.eq(TimersSince(t0), 0, "no timer asked for while it waits (was a retry every 2 s)")
	-- (The welcome answered: its note hides, our busy flag clears.)
	Guide.Hold("welcome-note", true)
	DaylightRecipesDB.guide.welcomed = true
	Guide.Hold("welcome-note", false)
	T.run(0.05)
	T.ok(Toasted(), "the toast as our flag clears")
	Reset()
	DaylightRecipesDB.guide.newsSeen = "2.0.0"
	DaylightRecipesDB.guide.welcomed = nil
	Guide.Offer("shop")
	T.run(62)
	Guide.Hold("welcome-note", true)
	DaylightRecipesDB.guide.welcomed = true
	Guide.Hold("welcome-note", false)
	T.run(5)
	T.ok(not Toasted(), "after 60 s it gives up, as before")
end)

T.case("our flag clearing tells GloweyLib's guides: impl.Freed, state.heard", function()
	Reset()
	local freed = 0
	local saved = rawget(_G, "GloweyGuide")
	GloweyGuide = { minor = 7, state = {}, impl = { Freed = function() freed = freed + 1 end,
		Wait = function() end } }
	local ok, err = pcall(function()
		Guide.Hold("q", true)
		T.eq(GloweyGuide.state.heard and GloweyGuide.state.heard.DaylightRecipes, true, "heard while busy")
		T.eq(freed, 0, "not freed while busy")
		Guide.Hold("q", false)
		T.eq(freed, 1, "impl.Freed once as the flag clears")
		Guide.Hold("q", false)
		T.eq(freed, 1, "not again while already free")
	end)
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

T.case("another plugin's guide (real GloweyLib Guide MINOR 7) frees its flag: ours shows a frame later", function()
	Reset()
	local saved = rawget(_G, "GloweyGuide")
	GloweyGuide = nil
	local other = { API = ns.API }
	assert(loadfile(ADDON_ROOT .. "/Libs/GloweyLib/Guide.lua"))("DaylightFishing", other)
	local ok, err = pcall(function()
		T.ok((GloweyGuide.minor or 0) >= 7, "the library's Guide is MINOR 7 or newer")
		GloweyGuide.state.heard.DaylightFishing = true
		DaylightGuides.DaylightFishing = true
		Fire("PLAYER_LOGIN")
		T.run(5)
		local t0 = GAME.now
		T.run(100)
		T.ok(not NoteUp(), "waits for the other plugin's guide")
		T.eq(TimersSince(t0), 0, "no timer asked for while held")
		-- (What the library's SetBusy(false) does: Guide.lua MINOR 7.)
		DaylightGuides.DaylightFishing = nil
		GloweyGuide.impl.Freed()
		T.run(0.05)
		T.ok(NoteUp(), "shown as the library's waits wake")
	end)
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

-- The library's wait that wakes ours (Bridge) is cancelled once ours are all done (impl.Cancel,
-- GloweyLib 1.6.0): nothing of the library's stays waiting or listening for Recipes. A library
-- without impl.Cancel keeps today's behavior. Each "Cancel" check fails on af6ef83.
T.case("ours all done: the library's bridge wait is cancelled (impl.Cancel)", function()
	Reset()
	local saved = rawget(_G, "GloweyGuide")
	local made, cancelled = {}, {}
	GloweyGuide = { minor = 7, state = {}, impl = { Freed = function() end,
		Wait = function(try, seconds) local w = { try = try, seconds = seconds } made[#made + 1] = w return w end,
		Cancel = function(w) cancelled[#cancelled + 1] = w end } }
	local ok, err = pcall(function()
		fighting = true
		Fire("PLAYER_LOGIN")
		T.run(5)
		T.eq(#made, 1, "one bridge wait while ours wait")
		T.eq(#cancelled, 0, "not cancelled while ours wait")
		fighting = false
		Fire("PLAYER_REGEN_ENABLED")
		T.run(0.05)
		T.ok(NoteUp(), "shown as the fight ends")
		T.eq(#cancelled, 1, "Cancel called once ours are all done")
		T.ok(cancelled[1] == made[1], "with the bridge wait it registered")
		Fire("PLAYER_REGEN_ENABLED")
		T.run(0.05)
		T.eq(#cancelled, 1, "not cancelled twice")
	end)
	fighting = false
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

T.case("a longer wait: the bridge before it is cancelled, one bridge at a time", function()
	Reset()
	local saved = rawget(_G, "GloweyGuide")
	local made, cancelled = {}, {}
	GloweyGuide = { minor = 7, state = {}, impl = { Freed = function() end,
		Wait = function(try, seconds) local w = { try = try, seconds = seconds } made[#made + 1] = w return w end,
		Cancel = function(w) cancelled[#cancelled + 1] = w end } }
	local ok, err = pcall(function()
		DaylightRecipesDB.guide.newsSeen = "2.0.0"
		DaylightRecipesDB.guide.welcomed = nil
		Guide.Offer("shop")           -- (60 s)
		T.run(1)
		T.eq(#made, 1, "the toast's bridge")
		fighting = true
		Fire("PLAYER_LOGIN")          -- (the note: 10 min, longer)
		T.run(5)
		T.eq(#made, 2, "a longer bridge")
		T.eq(#cancelled, 1, "the shorter one cancelled")
		T.ok(cancelled[1] == made[1], "the first one")
	end)
	fighting = false
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

T.case("a library without impl.Cancel: no error, the bridge says done at its next wake", function()
	Reset()
	local saved = rawget(_G, "GloweyGuide")
	local made = {}
	GloweyGuide = { minor = 7, state = {}, impl = { Freed = function() end,
		Wait = function(try) made[#made + 1] = try end } }
	local ok, err = pcall(function()
		fighting = true
		Fire("PLAYER_LOGIN")
		T.run(5)
		T.eq(#made, 1, "one bridge wait")
		fighting = false
		Fire("PLAYER_REGEN_ENABLED")
		T.run(0.05)
		T.ok(NoteUp(), "shown as the fight ends")
		T.eq(made[1](), true, "the bridge says done when the library asks it")
	end)
	fighting = false
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

T.case("real GloweyLib Guide: ours done, the library waits for nothing and lets its events go", function()
	Reset()
	local saved = rawget(_G, "GloweyGuide")
	GloweyGuide = nil
	local other = { API = ns.API }
	assert(loadfile(ADDON_ROOT .. "/Libs/GloweyLib/Guide.lua"))("DaylightFishing", other)
	-- (The library's waiter, made here with a real UnregisterEvent: mocks.lua keeps it a no-op.)
	local wf = NewObj("Frame")
	rawset(wf, "UnregisterEvent", function(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end)
	wf:SetScript("OnEvent", function() GloweyGuide.impl.Freed() end)
	GloweyGuide.state.waiter = wf
	local function Hears(e) return (EVENTS[e] or {})[wf] == true end
	local ok, err = pcall(function()
		T.eq(type(GloweyGuide.impl.Cancel), "function", "the library has impl.Cancel")
		fighting = true
		Fire("PLAYER_LOGIN")
		T.run(5)
		T.eq(#GloweyGuide.state.waits, 1, "the library holds our bridge")
		T.ok(Hears("PLAYER_REGEN_ENABLED"), "and hears the fight's end")
		fighting = false
		-- (Ours alone is woken: the library's waiter misses this one.)
		EVENTS.PLAYER_REGEN_ENABLED[wf] = nil
		Fire("PLAYER_REGEN_ENABLED")
		T.run(0.05)
		T.ok(NoteUp(), "shown as the fight ends")
		T.eq(#GloweyGuide.state.waits, 0, "the bridge cancelled: the library waits for nothing")
		T.ok(not Hears("PLAYER_REGEN_ENABLED") and not Hears("GLOBAL_MOUSE_UP"), "nor listens")
	end)
	fighting = false
	GloweyGuide = saved
	if not ok then error(err, 0) end
end)

return T.done()
