-- Swap.lua and Daylight UI's own profession window: the hold through me.Override (never saved, swapped
-- at once, no reload), its let-go when "Docked pane" is picked, the one-time give-back of 4.0.1's
-- saved write (db.duiCraftWas), and the player's own switch winning. Then the swap button in the
-- header row of Daylight UI's window: joined only from 1.8.4 and only while its fields read as such;
-- else beside the X's neighbour, nothing of Daylight UI's written. On a stand-in for Daylight UI here;
-- run against Daylight UI 2.5.4's real Core/API/Craft/Windows files in the validation of 2026-11-30.
-- luacheck: globals DaylightRecipesDB DaylightUI C_AddOns C_TradeSkillUI InCombatLockdown
-- luacheck: read globals T NewObj ADDON_ROOT
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local file = assert(io.open(ADDON_ROOT .. "/Swap.lua", "rb")) local src = file:read("*a") file:close()
local W, ns, on
-- prof: the active Daylight UI profile's own Recipes settings (where Daylight UI keeps a plugin's
-- settings: one table per profile); a fresh one unless given.
local function world(saved, window, db, prof)
	W = { saved = saved, live = saved, overrides = 0, offs = 0, sets = {}, module = true, window = window }
	on = {}
	DaylightRecipesDB = db or {}
	DaylightUI = {
		Set = function(_, scope, path, value)
			if not W.module then return false end
			W.sets[#W.sets + 1] = value
			W.saved, W.live = value, value
			if on.SettingChanged then on.SettingChanged(scope, path, value) end
			return true
		end,
	}
	ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }) }
	ns.DUI = DaylightUI
	ns.standalone = false
	W.prof = prof or {}
	ns.Get = function(k) if k == "window" then return W.window end return W.prof[k] end
	ns.Set = function(k, v) W.prof[k] = v return true end
	ns.API = setmetatable({
		GetSetting = function(scope, path)
			if scope == "Professions" and path == "enabled" and W.module then return W.live end
		end,
		Off = function(h)
			W.offs = W.offs + 1
			W.live = h.was
			if on.SettingChanged then on.SettingChanged("Professions", "enabled", h.was) end
		end,
	}, { __index = function() return Any end })
	ns.me = { On = function(ev, fn)
		local prev = on[ev]
		on[ev] = prev and function(...) prev(...) fn(...) end or fn
	end, Override = function(scope, path, value)
		W.overrides = W.overrides + 1
		local h = { was = W.live }
		W.live = value      -- (Daylight UI writes it, but puts it back at logout: not saved)
		if on.SettingChanged then on.SettingChanged(scope, path, value) end
		return h
	end }
	setmetatable(ns, { __index = function() return Any end })
	assert(loadstring(src, "@Swap.lua"))("DaylightRecipes", ns)
end
local function login() on.Login() end
-- The choice changed in the options: the new value is in place as Swap.Picked hears of it (Core.lua).
local function pick(value) W.window = value ns.Swap.Picked(value) end

-- 1. 4.0.1 wrote it off and kept duiCraftWas: given back once (saved true), held live.
world(false, "recipes", { duiCraftWas = true })
login()
T.eq(W.saved, true, "the saved value given back")
T.eq(W.live, false, "held off for this session")
T.eq(W.prof.duiCraftChecked, true, "this profile marked done")
T.eq(DaylightRecipesDB.duiCraftHeld, true, "the new note")
local PROF1 = W.prof
T.eq(ns.Swap.Holding(), true, "holding")
-- 2. next login: no more writes, held again
local sets = #W.sets
W.live = W.saved   -- (logout put it back)
world(W.saved, "recipes", DaylightRecipesDB, PROF1)
login()
T.eq(#W.sets, 0, "no saved write at a later login")
T.eq(W.live, false, "held again")
-- 3. Docked pane picked: note dropped at once, let go a frame later, never inside the option's own
-- action (Daylight UI 3.2 lists that as the player's change, and its Undo saves its window as off)
pick("pane")
T.eq(DaylightRecipesDB.duiCraftHeld, nil, "note dropped")
T.eq(W.offs, 0, "not let go inside the option's own action")
T.eq(W.live, false, "still held off until the next frame")
T.run(0)
T.eq(W.offs, 1, "let go a frame later")
T.eq(W.live, true, "given back live")
T.eq(ns.Swap.Holding(), false, "not holding")
-- 4. Recipes picked: held at once, no reload popup
pick("recipes")
T.eq(W.live, false, "held at once")
T.eq(W.saved, true, "saved value untouched")
-- 4a. Docked pane picked, then Recipes again before the frame: never let go, the note back
pick("pane")
pick("recipes")
T.run(0)
T.eq(W.offs, 1, "picked back: not let go")
T.eq(W.live, false, "picked back: still held off")
T.eq(ns.Swap.Holding(), true, "picked back: still holding")
T.eq(DaylightRecipesDB.duiCraftHeld, true, "picked back: held at the next login too")
-- 4b. there, back and there again within the frame: let go once
pick("pane")
pick("recipes")
pick("pane")
T.run(0)
T.eq(W.offs, 2, "let go once, by the last pick")
T.eq(W.live, true, "given back")
T.eq(DaylightRecipesDB.duiCraftHeld, nil, "no note")
-- 4c. the player switches Daylight UI's window on while the let-go waits: nothing left to let go
pick("recipes")
pick("pane")
W.live = true
on.SettingChanged("Professions", "enabled", true)
T.run(0)
T.eq(W.offs, 2, "the player's own switch: not let go again")
T.eq(ns.Swap.Holding(), false, "the player's own switch: not holding")
T.eq(DaylightRecipesDB.duiCraftHeld, nil, "the player's own switch: no note")
pick("recipes")
-- 5. the player switches it on themself: hold dropped; note dropped a frame later
on.SettingChanged("Professions", "enabled", true)
T.eq(ns.Swap.Holding(), false, "hold dropped")
T.run(0.1)
T.eq(DaylightRecipesDB.duiCraftHeld, nil, "player's pick wins")
-- 6. migration refused (Professions module off): kept for next login
world(false, "recipes", { duiCraftWas = true })
W.module = false
login()
T.eq(DaylightRecipesDB.duiCraftWas, true, "kept while it can't be written")
T.eq(W.prof.duiCraftChecked, nil, "the profile not marked: tried again next login")
-- 7. on already (this character's Daylight UI profile is not the one 4.0.1 wrote, or the player put it
-- back): nothing written, not held, and the note kept for the profile that still reads off
world(true, "recipes", { duiCraftWas = true })
login()
T.eq(#W.sets, 0, "no write")
T.eq(DaylightRecipesDB.duiCraftWas, true, "note kept: the account's, the write was one profile's")
T.eq(ns.Swap.Holding(), false, "not held")
T.eq(W.prof.duiCraftChecked, true, "this (on) profile marked done")
local PROF_ON = W.prof
-- 7a. (the note still kept) the player later switches it off themself in the profile that read on: never written back
world(false, "pane", DaylightRecipesDB, PROF_ON)
login()
T.eq(#W.sets, 0, "a profile already looked at is never written again")
T.eq(W.saved, false, "the player's own off stays off")
-- 7b. then a character on the profile 4.0.1 wrote off: given back there, held from then on
world(false, "recipes", DaylightRecipesDB)
login()
T.eq(W.saved, true, "that profile given back")
T.eq(DaylightRecipesDB.duiCraftHeld, true, "held from now on")
T.eq(W.prof.duiCraftChecked, true, "that profile marked done")
-- 8. pane picked with the old note: given back, not held
world(false, "pane", { duiCraftWas = true })
login()
T.eq(W.saved, true, "given back")
T.eq(ns.Swap.Holding(), false, "not held with the docked pane")

-- 9. (2026-12-15) The game's window picked (options): Daylight UI's held off too, so it never parks the
-- game's window under its 0.001 holder nor answers the key over the game's window.
world(true, "game", {})
login()
ns.Swap.Picked("game")
T.eq(W.live, false, "held off with the game's window picked")
T.eq(DaylightRecipesDB.duiCraftHeld, true, "and held at the next login")
T.eq(W.saved, true, "never written to Daylight UI's saved setting")
-- 10. (owner's reload, 2026-12-15) The game's window saved as the pick before, no note: held at login.
world(true, "game", {})
login()
T.eq(W.live, false, "held off at login with the game's window picked")
T.eq(DaylightRecipesDB.duiCraftHeld, true, "noted")
-- 11. then the player switches Daylight UI's own window on (its link on the game's window): its
-- window is their pick, so Recipes' choice becomes the Docked Pane, and it isn't held next login.
local picked
DaylightUI.Set = function(_, scope, path, value) if scope == "DaylightRecipes" and path == "window" then picked = value end return true end
on.SettingChanged("Professions", "enabled", true)
T.run(0.1)
T.eq(picked, "pane", "Recipes' choice follows to the Docked Pane")
T.eq(DaylightRecipesDB.duiCraftHeld, nil, "no hold noted")

-- ---- the header row (R16) ------------------------------------------------------------------------
local VERSION
C_AddOns.GetAddOnMetadata = function(addon, field)
	if addon == "DaylightUI" and field == "Version" then return VERSION end
end
local function duiWindow()
	local f = NewObj("Frame", nil)
	f.shown = true
	f.close = NewObj("Button", nil, f)
	f.title = NewObj("FontString", nil, f)
	f.swap = NewObj("Button", nil, f)
	f.swap:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
	f.headerRight, f.headerRoom = f.swap, 26
	f.tabs = { NewObj("Button", nil, f), NewObj("Button", nil, f) }
	f.tabs[2]:SetPoint("RIGHT", f.swap, "LEFT", -14, 0)
	f.tabs[1]:SetPoint("RIGHT", f.tabs[2], "LEFT", -14, 0)
	-- (GetNumPoints, the client's, which the mocks leave out.)
	for _, c in ipairs({ f.close, f.title, f.swap, f.tabs[1], f.tabs[2] }) do
		rawset(c, "GetNumPoints", function(self) return #self.points end)
	end
	return f
end
-- (What a frame's RIGHT hangs on now: the mocks keep every SetPoint, the client its last per point.)
local function rightOf(b)
	local rel
	for _, p in ipairs(b.points) do if p[1] == "RIGHT" then rel = p[2] end end
	return rel
end
local function header(version, mess)
	VERSION = version
	world(true, "pane", {})
	local f = duiWindow()
	if mess then mess(f) end
	ns.Pane = { HostWindow = function() return f end }
	ns.Swap.PlaceOther()
	return f
end
-- 2.5.4: ours joins the row left of Daylight UI's swap icon, the tabs and title move over
local f = header("2.5.4")
T.ok(f.headerRight ~= f.swap and f.headerRight ~= nil, "headerRight is ours")
T.eq(f.headerRoom, 26 + 20 + 6, "its room added (button 20, gap 6)")
ns.Swap.PlaceOther()
T.eq(f.headerRoom, 26 + 20 + 6, "once: placed again, no more room taken")
T.eq(rightOf(f.tabs[2]), f.headerRight, "the rightmost tab hangs on ours")
-- 1.8.3: the floor fails; ours beside the X's neighbour, nothing of Daylight UI's written
f = header("1.8.3")
T.eq(f.headerRight, f.swap, "headerRight untouched below 1.8.4")
T.eq(f.headerRoom, 26, "room untouched")
T.eq(rightOf(f.tabs[2]), f.swap, "tabs untouched")
-- fields not as 1.8.4 made them: never written
f = header("2.5.4", function(w) w.headerRoom = "wide" end)
T.eq(f.headerRight, f.swap, "a headerRoom not a number: headerRight untouched")
T.eq(f.headerRoom, "wide", "nor the room")
f = header("2.5.4", function(w) w.headerRight = {} end)
T.eq(type(f.headerRight.GetPoint), "nil", "a headerRight that is no frame: left alone")

-- 5.2.0: ours showing Cooking's page (no trade skill open), swapped to the game's window: the
-- profession opened by skill line, OpenTradeSkill(185), and the game opened Fishing. Now a
-- secondary one is cast by the secure button over the swap button (FlipAttrs), never by line.
do
	world(true, "recipes", {})
	local asked = {}
	local wasTS, wasFight = rawget(_G, "C_TradeSkillUI"), rawget(_G, "InCombatLockdown")
	C_TradeSkillUI = { OpenTradeSkill = function(line) asked[#asked + 1] = line return true end,
		GetBaseProfessionInfo = function() return nil end }
	InCombatLockdown = function() return false end
	ns.state = { line = 185 }
	ns.Take = { Open = function() return false end, ToScreen = function() end }
	local profs = { [185] = { name = "Cooking", line = 185, game = 185, primary = false, spell = 2550 },
		[197] = { name = "Tailoring", line = 197, game = 197, primary = true, spell = 3908 } }
	ns.Window = { Prof = function(line) return profs[line] end,
		OpensByLine = function(line) return not profs[line] or profs[line].primary end,
		OpenAttrs = function(line) return profs[line] and { type = "spell", spell = profs[line].spell } end }
	local a = ns.Swap.FlipAttrs and ns.Swap.FlipAttrs()
	T.ok(a and a.type == "spell" and a.spell == 2550, "Cooking's page: the swap carries Cooking's spell")
	ns.Swap.Flip()
	T.eq(asked[1], nil, "the swap never asks for Cooking by line (it opened Fishing)")
	world(true, "recipes", {})
	ns.state = { line = 197 }
	ns.Take = { Open = function() return false end, ToScreen = function() end }
	ns.Window = { Prof = function(line) return profs[line] end,
		OpensByLine = function(line) return not profs[line] or profs[line].primary end,
		OpenAttrs = function(line) return profs[line] and { type = "spell", spell = profs[line].spell } end }
	T.eq(ns.Swap.FlipAttrs(), nil, "a primary one: no secure cast")
	ns.Swap.Flip()
	T.eq(asked[1], 197, "it opens by line, as before")

	-- 2026-12-21: the game's window on its professions book (Take.BookOn): the game would hide that page
	-- inside our OpenTradeSkill, as our code, so any profession goes by its spell. And with none open the
	-- game's answer is 0, not a line. (OpensByLine: Window.lua's rule; its own test is test_window_smoke.)
	local function Page(line, book)
		world(true, "recipes", {})
		asked = {}
		C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 0 } end
		ns.state = { line = line }
		ns.Take = { Open = function() return false end, ToScreen = function() end, BookOn = function() return book end }
		ns.Window = { Prof = function(l) return profs[l] end,
			OpensByLine = function(l) return not profs[l] or (profs[l].primary and not book) end,
			OpenAttrs = function(l) return profs[l] and { type = "spell", spell = profs[l].spell } end }
	end
	Page(197, true)
	a = ns.Swap.FlipAttrs()
	T.ok(a and a.type == "spell" and a.spell == 3908, "the book on: the swap carries Tailoring's spell")
	ns.Swap.Flip(true)
	T.eq(#asked, 0, "cast: nothing asked by line")
	Page(197, true)
	ns.Swap.Flip()
	T.eq(#asked, 0, "a plain click with the book on: nothing asked by line either")
	Page(999, true)
	T.eq(ns.Swap.FlipAttrs(), nil, "one that isn't yours: no spell")
	ns.Swap.Flip()
	T.eq(#asked, 0, "nor asked by line with the book on")
	Page(197, false)
	T.eq(ns.Swap.FlipAttrs(), nil, "the book not on: no secure cast")
	ns.Swap.Flip()
	T.eq(asked[1], 197, "the page's own line asked for, never 0")
	C_TradeSkillUI, InCombatLockdown = wasTS, wasFight
end
return T.done() .. " (" .. sets .. ")"
