-- What a player sees at login, and in which order: the What's New note for a player updating (from
-- 2.5.2: the window is suddenly small, they are told why; from 5.0.0: Professionally Lost joined),
-- then, only after it is closed and only with Professionally Lost on for the character, the
-- question that retires it (Retire.lua, through GloweyLib's Handover.AskOnce on Guide.lua's note).
-- Never two at once, never over Daylight UI's own guide or another Daylight plugin's. Loads
-- Guide.lua, RecipesGuide.lua, GloweyLib's Handover.lua and Retire.lua itself.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI DaylightRecipesDB NS DaylightGuides DaylightUIInstaller
-- luacheck: globals ProfLost ProfLostDB ProfLostCharDB UnitGUID ReloadUI CreateFrame
-- luacheck: read globals T Fire NewObj ADDON_ROOT ALL InstallRetiredPL LoadGloweyLib
local ns = NS

ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end
DaylightUI = { API = ns.API, Set = function(_, _, key, value) GAME.settings[key] = value end,
	Get = function() return true end }
-- (What Retire.lua reads of Core.lua's.)
ns.DEFAULTS = { window = "recipes" }
ns.LINES = { [197] = true }
ns.Set = function(key, value) GAME.settings[key] = value return true end
ns.Gold = function(text) return text end
-- (Store.lua's character record is the saved one: Retire.lua files under DaylightRecipesDB.chars.)
ns.Store = nil
UnitGUID = function() return "Player-1-0000AAAA" end
-- Reloading as this client allows it (2026-12-08, [ADDON_ACTION_BLOCKED] 'Reload()' from the
-- question's own button): never from addon code (ReloadUI counts a blocked call), only the game's
-- own /reload, here a secure button's "/reload" macro (SecureTemplates.lua: SECURE_ACTIONS.macro
-- runs it through C_Macro.RunMacroText): PreClick, then the macro, then PostClick.
local reloads, blocked = 0, 0
ReloadUI = function() blocked = blocked + 1 end
local made = CreateFrame
CreateFrame = function(kind, name, parent, template)
	local o = made(kind, name, parent, template)
	if template == "SecureActionButtonTemplate" then
		rawset(o, "attrs", {})
		rawset(o, "SetAttribute", function(self, k, v) self.attrs[k] = v end)
		rawset(o, "GetAttribute", function(self, k) return self.attrs[k] end)
		rawset(o, "Click", function(self, button)
			button = button or "LeftButton"
			local s = self.scripts
			if s.PreClick then s.PreClick(self, button, false) end
			if self.attrs.type == "macro" and self.attrs.macrotext == "/reload" then reloads = reloads + 1 end
			if s.PostClick then s.PostClick(self, button) end
		end)
	end
	return o
end
-- Where the mouse is (IsMouseOver is the game's rect test).
local mouseOn
local function MouseOn(b)
	mouseOn = b
	-- (The mock's API.Button keeps no height: the game's is BTN_H tall, Guide.lua.)
	if (b:GetHeight() or 0) < 4 then b:SetHeight(24) end
	rawset(b, "IsMouseOver", function(self) return mouseOn == self end)
	local enter = b:GetScript("OnEnter")
	if enter then enter(b) end
end
InstallRetiredPL()

-- As 2.5.2 left an account: the welcome answered, its notes read up to 2.5.0, the old window used.
local function From252()
	return { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "2.5.0", tours = {} }, chars = {}, lastLine = 197,
		win = { point = { "CENTER", 0, 0 } } }
end
local LATEST = "5.10.0"
DaylightRecipesDB = From252()

for _, file in ipairs({ "Guide.lua", "RecipesGuide.lua" }) do
	assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns, { "Handover" })
assert(loadfile(ADDON_ROOT .. "/Retire.lua"))("DaylightRecipes", ns)
local Guide = ns.Guide
Fire("ADDON_LOADED", "DaylightRecipes")

-- The note (the welcome, What's New and the question share one frame, made the first time one shows).
local function Note()
	for _, o in ipairs(ALL) do
		if rawget(o, "body") and rawget(o, "main") and rawget(o, "title") and rawget(o, "other") then return o end
	end
end
local function NoteUp()
	local n = Note()
	return n ~= nil and n:IsShown()
end
local QUESTION = "Professionally Lost Is Now Part of Glowey's Recipes"
local function Asking()
	return NoteUp() and Note().title:GetText() == QUESTION
end
local function Login()
	Fire("PLAYER_LOGIN")
	GAME.on.Login()
end
-- Time played forward a step at a time.
local function Play(seconds)
	local steps = math.ceil(seconds / 0.5)
	for _ = 1, steps do T.run(seconds / steps) end
end
-- Everything of the last case put away, and its timers run out (the question looks for its moment
-- for three minutes).
local function Reset(db)
	T.run(400)
	if NoteUp() then Note():Hide() end
	DaylightRecipesDB = db
	GAME.plEnabled = true
	GAME.disabled = nil
end

T.case("M4: a player updating from 2.5.2 is told what changed", function()
	Reset(From252())
	Login()
	T.run(3.5)
	T.ok(not NoteUp(), "nothing in the first seconds")
	T.run(1)
	T.ok(NoteUp(), "four seconds in: the What's New note")
	local n = Note()
	T.eq(n.title:GetText(), "What's New in Glowey's Recipes", "its title")
	local body = n.body:GetText()
	T.ok(body:find("3.2.0", 1, true), "an older release's entry")
	T.ok(body:find("A compact window: one column at the screen's left", 1, true), "says why the window is small now")
	T.ok(body:find("profession tags, Shift-click Remove", 1, true) and body:find("Check Prices", 1, true), "what the strips carry from 2.6 to 2.8, in one line")
	T.ok(body:find("thin strip", 1, true), "the strips")
	T.ok(body:find("Tours no longer start on their own", 1, true), "the tours")
	T.ok(body:find("Professionally Lost", 1, true) and body:find("is part of Glowey's Recipes now", 1, true), "Professionally Lost joined (5.1.0)")
	T.ok(not body:find("2.5.0", 1, true), "and not the notes they read before")
	T.ok(body:find(LATEST, 1, true), "and the newest one's")
	T.eq(DaylightRecipesDB.guide.newsSeen, LATEST, "read now: not shown again at the next login")
	T.eq(n.main.text:GetText(), "Start Tour", "the new releases have a tour: Start Tour")
	T.eq(n.other.text:GetText(), "Okay", "and Okay")
	n.other:Click()
	T.ok(not NoteUp(), "Okay closes it")
	T.eq(Guide.Running(), false, "without a tour")
end)

T.case("M4b: a renamed pre-release seen (6.0.0, released as 5.1.0): no note listing every release", function()
	local db = From252()
	db.guide.newsSeen = "6.0.0"
	Reset(db)
	Login()
	T.run(6)
	local up = NoteUp() and Note().title:GetText() or ""
	T.ok(not up:find("What's New", 1, true), "no What's New note (owner saw every release back to 2.2.0, 2026-12-08): " .. up)
	T.eq(DaylightRecipesDB.guide.newsSeen, LATEST, "newsSeen moves to the newest")
	Reset(From252())
	DaylightRecipesDB.guide.newsSeen = "5.0.5"
	Login()
	T.run(6)
	T.ok(NoteUp() and Note().title:GetText():find("What's New", 1, true), "seen 5.0.5 (not a release): the What's New note")
	local body = NoteUp() and Note().body:GetText() or ""
	T.ok(body:find(LATEST, 1, true) and not body:find("5.0.0", 1, true) and not body:find("2.2.0", 1, true),
		"only what's newer than 5.0.5")
end)

T.case("What's New first, the question only after it is closed", function()
	Reset(From252())
	Login()
	Play(6)
	T.ok(NoteUp() and not Asking(), "the note is up, not the question")
	T.eq(DaylightGuides.DaylightRecipes, true, "the other Daylight plugins' guides wait for the note")
	Play(60)
	T.ok(NoteUp() and not Asking(), "the question waits while the note is open")
	Note().other:Click()
	T.ok(not NoteUp(), "the note closed")
	Play(6)
	T.ok(Asking(), "now the question")
	T.eq(Note().main.text:GetText(), "Turn Off and Reload", "its main button")
	T.eq(Note().other.text:GetText(), "Later", "and Later")
	T.ok(Note().body:GetText():find("Settings brought over.", 1, true), "its body")
	T.eq(DaylightGuides.DaylightRecipes, true, "it holds the shared mark while it is up")
	Note().other:Click()
	T.eq(DaylightGuides.DaylightRecipes, nil, "closed: the mark is given up")
	T.eq(GAME.disabled, nil, "Later turns nothing off")
end)

T.case("Later asks again at the next login; Turn Off and Reload ends it", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	Login()
	Play(10)
	T.ok(Asking(), "nothing new to read: the question comes by itself")
	Note().other:Click()
	Reset(DaylightRecipesDB)
	Login()
	Play(10)
	T.ok(Asking(), "the next login: asked again")
	-- The mouse on Turn Off and Reload: GloweyLib's secure key lies over it, and the click is its.
	MouseOn(Note().main)
	T.ok(ns.Handover.ReloadOver(Note().main), "the secure /reload key over the button")
	local key = _G.GloweyReloadKey
	key:Click("LeftButton")
	T.eq(GAME.disabled and GAME.disabled[1], "ProfessionallyLost@Player-1-0000AAAA", "turned off for this character, in the click")
	T.eq(reloads, 1, "and reloaded: the game's own /reload")
	T.eq(blocked, 0, "never ReloadUI from addon code (the game's blocked-action error)")
	MouseOn(UIParent)
	Reset(DaylightRecipesDB)
	Login()
	Play(60)
	T.ok(not NoteUp(), "answered: never asked again")
end)

T.case("Turn Off and Reload's own click (no secure key: keyboard, a controller): off, then told to type /reload", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	reloads, blocked = 0, 0
	local printed = #PRINTS
	Login()
	Play(10)
	T.ok(Asking(), "the question")
	Note().main:Click()
	T.eq(GAME.disabled and GAME.disabled[1], "ProfessionallyLost@Player-1-0000AAAA", "turned off for this character")
	T.eq(blocked, 0, "no ReloadUI from addon code: no blocked-action error")
	T.eq(reloads, 0, "no reload without the game's own /reload")
	local said = ""
	for i = printed + 1, #PRINTS do
		local line = tostring(PRINTS[i])
		if line:find("to finish.", 1, true) then said = line end
	end
	T.ok(said:find("Type ", 1, true) and said:find("/reload", 1, true), "a chat line says to type /reload (" .. said .. ")")
	T.ok(not NoteUp(), "the note goes")
end)

T.case("a controller's A on Turn Off and Reload clicks the same secure key", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	reloads, blocked = 0, 0
	Login()
	Play(10)
	T.ok(Asking(), "the question")
	local n = Note()
	n.main:SetHeight(24)
	local a = n.padKeys and n.padKeys[1]
	T.ok(a and a.key == "A" and a.when(n.main), "an A entry on the main button")
	T.eq(a.when(n.other), false, "not on Later")
	local attrs = a.secure(n.main)
	T.ok(type(attrs) == "table" and attrs.type == "click" and attrs.clickbutton == _G.GloweyReloadKey, "it clicks the secure key")
	-- (Daylight UI's secure twin: SECURE_ACTIONS.click clicks clickbutton.)
	attrs.clickbutton:Click("LeftButton")
	T.eq(GAME.disabled and GAME.disabled[1], "ProfessionallyLost@Player-1-0000AAAA", "turned off")
	T.eq(reloads, 1, "and reloaded")
	T.eq(blocked, 0, "never the blocked-action error")
end)

T.case("both wait for Daylight UI's own guide, then come in order", function()
	Reset(From252())
	DaylightUIInstaller = NewObj("Frame", "DaylightUIInstaller")
	rawset(DaylightUIInstaller, "GetAlpha", function() return 1 end)
	local ok, err = pcall(function()
		Login()
		Play(40)
		T.ok(not NoteUp(), "nothing of ours over Daylight UI's guide")
		DaylightUIInstaller:Hide()
		Play(6)
		T.ok(NoteUp() and not Asking(), "the note comes first")
		Note().other:Click()
		Play(6)
		T.ok(Asking(), "then the question")
	end)
	DaylightUIInstaller.shown = false
	if not ok then error(err, 0) end
end)

T.case("another Daylight plugin's guide is waited for too", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	DaylightGuides.DaylightFishing = true
	local ok, err = pcall(function()
		Login()
		Play(40)
		T.ok(not NoteUp(), "the question waits for another plugin's guide")
		DaylightGuides.DaylightFishing = nil
		-- (No GloweyLib Guide here: a guide that tells nobody as it frees the flag, as an older
		-- plugin release's. Guide.lua asks again at the next click, GLOBAL_MOUSE_UP, not every 5 s.)
		Fire("GLOBAL_MOUSE_UP")
		Play(10)
		T.ok(Asking(), "and comes after it")
	end)
	DaylightGuides.DaylightFishing = nil
	if not ok then error(err, 0) end
end)

T.case("a new install: the welcome, and the question only once it is answered", function()
	Reset(nil)
	Fire("ADDON_LOADED", "DaylightRecipes")
	Login()
	Play(6)
	T.ok(NoteUp(), "the welcome")
	T.eq(Note().title:GetText(), "Welcome to Glowey's Recipes", "its title")
	Play(60)
	T.ok(not Asking(), "the question waits for its answer")
	Note().other:Click()
	Play(10)
	T.ok(Asking(), "then the question")
	T.eq(Guide.Running(), false, "and no tour started by itself")
end)

T.case("another question of ours up (the Docked Pane's): the question waits for it", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	Guide.Hold("profit", true)
	Login()
	Play(60)
	T.ok(not NoteUp(), "not over it")
	Guide.Hold("profit", false)
	Play(10)
	T.ok(Asking(), "and comes once it is answered")
	Note().other:Click()
end)

T.case("Professionally Lost off for this character: nothing asked", function()
	local db = From252()
	db.guide.newsSeen = LATEST
	Reset(db)
	GAME.plEnabled = false
	Login()
	Play(60)
	T.ok(not NoteUp(), "no question")
end)

Reset({ guide = { welcomed = true, newsSeen = LATEST, tours = {} } })
return T.done()
