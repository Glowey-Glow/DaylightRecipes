-- The game's profession window taken into ours (Take.lua), and a fight (owner, 2026-12-21): Recipes
-- closes as one starts and nothing opens it until it ends. The game's window waits under our holder
-- meanwhile, never hidden by us in the fight or at its start (DDS-15's audit, the same day). As the fight
-- ends a profession in it is closed; its book page is handed to the player, never hidden by us: the page's
-- OnHide would run as our code and taint the action bars. Only a game window already on screen as the
-- fight began keeps its profession until the end, when ours takes it over.
-- Before each case: what it does on the source DDS-15 refused (8e7a655a) and on ed351bd4, by reading.
-- The window here is a stand-in: it can't show taint, or what the game really refuses.
-- luacheck: globals InCombatLockdown ProfessionsFrame C_TradeSkillUI hooksecurefunc C_AddOns HideUIPanel
-- luacheck: read globals T CreateFrame UIParent Fire C_Timer
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local FIGHT = false
local realLock = InCombatLockdown
InCombatLockdown = function() return FIGHT end

-- What our window is asked, counted. (oursAtClose: whether the session was still ours as it closed; the
-- real window would end the trade skill itself then.)
local started, ended, blocked, toggled, closedByFight, oursAtClose = 0, 0, 0, 0, 0, nil
local ns
ns = { ok = true, Get = function(k) if k == "window" then return "recipes" end end,
	Window = {
		SessionStarted = function() started = started + 1 end,
		SessionEnded = function() ended = ended + 1 end,
		Shown = function() return false end,
		Toggle = function() toggled = toggled + 1 end,
		Blocked = function() blocked = blocked + 1 return true end,
		FightStarts = function() closedByFight, oursAtClose = closedByFight + 1, ns.Take.OursNow() end,
	} }
C_TradeSkillUI = C_TradeSkillUI or {}
local realClose, realHide = C_TradeSkillUI.CloseTradeSkill, HideUIPanel

-- Whose code runs now: "addon", unless the game's own does something (ByGame). Our handlers are the
-- addon's again inside it (Tell).
local by = "addon"
local function ByGame(fn, ...)
	local was = by
	by = "game"
	fn(...)
	by = was
end
local function Tell(event)
	local was = by
	by = "addon"
	Fire(event)
	by = was
end

local protected = false
local session = false                       -- the game has a trade skill open
local hides = { addon = 0, game = 0 }       -- the game's window hidden, by whom
local bookHides = { addon = 0, game = 0 }   -- its book page's OnHide run, by whom
local refused = 0                           -- "Interface action failed": what the game refused our code
local closes = 0                            -- the trade skill closed straight by us
local crossed = 0                           -- a SetParent that changed whether the window is visible

local hooks = {}
local book = { shown = false }
local frame = { parent = UIParent, shown = false, BookPage = book }
function book:IsShown() return self.shown end
function book.OnHide() bookHides[by] = bookHides[by] + 1 end
function book:Hide()
	local was = self.shown
	self.shown = false
	if was and frame.shown then self.OnHide() end
end

-- (The game's window hears a trade skill close: it stays up on its book, else hides.
-- Camelot\Blizzard_ProfessionsFrame.lua:128-134.)
local function SessionEnds()
	if not session then return end
	session = false
	Tell("TRADE_SKILL_CLOSE")
	if not book.shown then HideUIPanel(frame) end
end
C_TradeSkillUI.CloseTradeSkill = function() closes = closes + 1 SessionEnds() end

-- (UIParentPanelManager.lua:853-861, 905-922: an addon's is refused aloud in a fight.)
HideUIPanel = function(f)
	if not f:IsShown() then return end
	if FIGHT and by == "addon" then refused = refused + 1 return end
	f:Hide()
end

-- (A refused one raises no error: the game blocks it, says so, and a hook on it runs all the same. That
-- hook may ask again: let to 20 times, so a loop is counted, not run without end.)
local asks = 0      -- our SetParent calls the game refused
function frame:SetParent(p)
	if FIGHT and protected and by == "addon" then
		refused, asks = refused + 1, asks + 1
		if asks < 20 and hooks.SetParent then hooks.SetParent(self) end
		return
	end
	local was = self.shown and self.parent:IsVisible()
	self.parent = p
	if was ~= (self.shown and p:IsVisible()) then crossed = crossed + 1 end
	if hooks.SetParent then hooks.SetParent(self) end
end
function frame:GetParent() return self.parent end
function frame:IsShown() return self.shown end
function frame:Show()
	if self.shown then return end
	self.shown = true
	if hooks.OnShow then
		local was = by
		by = "addon"
		hooks.OnShow(self)
		by = was
	end
end
-- (A page shown in it runs its OnHide too, and the window's own ends the trade skill:
-- Blizzard_ProfessionsFrame.lua:534-545.)
function frame:Hide()
	if not self.shown then return end
	if FIGHT and protected and by == "addon" then refused = refused + 1 return end
	hides[by] = hides[by] + 1
	self.shown = false
	if book.shown then book.OnHide() end
	SessionEnds()
end
function frame.IsProtected() return protected, protected end
function frame.HookScript(_, name, fn) hooks[name] = fn end
hooksecurefunc = function(t, name, fn) if t == frame then hooks[name] = fn end end
ProfessionsFrame = frame

assert(loadfile(ROOT .. "/Take.lua"))("DaylightRecipes", ns)

-- A profession opened by its spell: the game shows its window, says so, and leaves the book page
-- (Blizzard_ProfessionsFrame.lua:210-215).
local function Cast()
	ByGame(function()
		session = true
		frame:Show()
		Tell("TRADE_SKILL_SHOW")
		book:Hide()
	end)
end
-- The micro menu's Professions button (ToggleFrame), with no profession chosen in the window: its book.
local function Micro()
	ByGame(function()
		if frame.shown then
			HideUIPanel(frame)
		else
			frame:Show()
			book.shown = true
		end
	end)
end
-- Out of a fight, nothing open, the game's window its own, every count at 0.
local function Fresh()
	FIGHT, protected, session, by = false, false, false, "addon"
	frame.shown, book.shown = false, false
	Fire("TRADE_SKILL_CLOSE")
	Fire("PLAYER_REGEN_ENABLED")
	T.run(1)
	frame.parent = UIParent
	started, ended, blocked, toggled, closedByFight, oursAtClose = 0, 0, 0, 0, 0, nil
	hides.addon, hides.game, bookHides.addon, bookHides.game = 0, 0, 0, 0
	refused, closes, crossed, asks = 0, 0, 0, 0
end
-- The game's own window (protected by its book's spell buttons) as a fight starts, and as it ends.
local function Fight()
	protected = true
	Fire("PLAYER_REGEN_DISABLED")
	FIGHT = true
end
local function Over()
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
end
-- Nothing of ours touched the game's window in the fight.
local function Untouched()
	T.eq(hides.addon, 0, "the game's window never hidden by us in the fight")
	T.eq(closes, 0, "nor its trade skill closed")
	T.eq(refused, 0, "nothing refused aloud")
	T.ok(frame.parent ~= UIParent, "still out of sight under our holder")
end
-- The book after the fight: the player's, on the screen, its OnHide never ours.
local function BookBack()
	T.run(0.1)
	T.eq(hides.addon, 0, "the book is never hidden by us")
	T.eq(bookHides.addon, 0, "its OnHide never runs as our code")
	T.eq(refused, 0, "nothing refused aloud")
	T.ok(frame.shown and book.shown, "the book is still up")
	T.eq(frame.parent, UIParent, "on the screen itself")
	T.eq(crossed, 0, "moved without being hidden or shown on the way")
	T.eq(ns.Take.Holding(), false, "no longer held")
end

-- 8e7a655a passes, ed351bd4 fails (ours opened).
T.case("a profession opened in a fight, the game's window not protected: aside, and ours stays closed", function()
	Fresh()
	FIGHT = true
	Cast()
	T.ok(frame.parent ~= UIParent, "the game's window is moved aside, in the fight")
	T.eq(started, 0, "ours doesn't open")
	T.eq(blocked, 1, "the line is asked for")
	Over()
	T.eq(started, 0, "nor after the fight")
end)

-- Both pass.
T.case("a protected window still waits for the fight's end", function()
	Fresh()
	protected, FIGHT = true, true
	Cast()
	T.eq(frame.parent, UIParent, "left where it is: never a blocked call")
	T.eq(started, 0, "ours waits")
	Over()
	T.ok(frame.parent ~= UIParent, "taken once the fight ends")
	T.eq(started, 1, "and ours opens then")
end)

-- Both fail: ours took it over, the book under the holder.
T.case("the same, its book page up over the profession at the fight's end: left to the player", function()
	Fresh()
	protected, FIGHT = true, true
	Cast()
	book.shown = true
	Over()
	BookBack()
	T.eq(started, 0, "ours doesn't open")
	T.eq(session, true, "the trade skill behind it isn't ours to close")
end)

-- 8e7a655a passes, ed351bd4 fails (ours opened).
T.case("Forever's window (protected by its book's spell buttons): a profession cast in a fight opens nothing", function()
	Fresh()
	-- (The fight starts: the game still lets a closed window be moved in this moment.)
	Fight()
	T.ok(frame.parent ~= UIParent, "the closed window goes under our holder as the fight starts")
	Cast()
	T.run(0.1)
	T.eq(started, 0, "ours stays closed")
	T.eq(blocked, 1, "the line is asked for")
	T.eq(ns.Take.OursNow(), false, "not our session")
	Untouched()
	-- The fight ends: what it opened is closed, and nothing opens by itself.
	Over()
	T.run(0.1)
	T.eq(frame.shown, false, "the fight over: the game's window is hidden")
	T.eq(bookHides.addon, 0, "with no book in it")
	T.eq(session, false, "the trade skill closed")
	T.eq(ns.Take.Open(), false, "and known to be")
	T.eq(frame.parent, UIParent, "the window the game's again")
	T.eq(started, 0, "ours still closed")
	-- The next one opens as ever.
	Cast()
	T.eq(started, 1, "a profession opened after it: ours")
end)

-- 8e7a655a passes, ed351bd4 fails (ours opened).
T.case("closed again in the same fight: the game's window stays out of sight until its end", function()
	Fresh()
	Fight()
	Cast()
	ByGame(HideUIPanel, frame)
	T.run(0.1)
	Untouched()
	Over()
	T.eq(frame.parent, UIParent, "the fight over with nothing open: the game's again")
	T.eq(started, 0, "and ours never opened")
end)

-- Both fail: 8e7a655a hid the book (DDS-15's P2); ed351bd4 opened ours in the fight.
T.case("the professions book from the micro menu in a fight: the line, and the book is the player's after it", function()
	Fresh()
	T.ok(type(hooks.OnShow) == "function", "(the game's window is watched)")
	Fight()
	Micro()
	T.run(0.1)
	T.eq(blocked, 1, "the line is asked for")
	T.eq(toggled, 0, "our window isn't")
	Untouched()
	Over()
	BookBack()
	T.eq(started + toggled, 0, "ours doesn't open")
	-- The player closes it, and the next profession opens as ever.
	Micro()
	T.eq(bookHides.game, 1, "closed by the game's own code")
	T.eq(bookHides.addon, 0, "not by ours")
	Cast()
	T.eq(started, 1, "a profession after it: ours")
end)

-- Both fail: 8e7a655a hid the book; ed351bd4 gave it back to the other holder, out of sight.
T.case("the book, with the game's window under another addon's holder before the fight: on the screen all the same", function()
	Fresh()
	frame.parent = CreateFrame("Frame", nil, UIParent)
	Fight()
	Micro()
	T.run(0.1)
	Over()
	BookBack()
end)

-- 8e7a655a passes, ed351bd4 fails (ours opened).
T.case("the book first and a profession after it, in one fight: closed at its end, the book page left by the game", function()
	Fresh()
	Fight()
	Micro()
	T.run(0.1)
	Cast()
	T.run(0.1)
	T.eq(blocked, 2, "a line for each")
	Untouched()
	Over()
	T.run(0.1)
	T.eq(bookHides.game, 1, "the page's OnHide ran once, the game's")
	T.eq(bookHides.addon, 0, "never ours")
	T.eq(frame.shown, false, "the window is hidden")
	T.eq(session, false, "the trade skill closed")
	T.eq(frame.parent, UIParent, "the window the game's again")
	T.eq(started + toggled, 0, "ours never opened")
end)

-- (The lockdown may be on already in the event that says a fight starts: DaylightUI\Windows\Follow.lua:319-321.)
-- Both fail: 8e7a655a hid the game's window (off) or was refused aloud (on); ed351bd4 left ours open.
for _, lock in ipairs({ false, true }) do
	T.case("a fight starts with a profession open, the lockdown " .. (lock and "on" or "off") .. " in the event: only ours closes", function()
		Fresh()
		Cast()
		T.eq(started, 1, "(open in ours)")
		ended = 0
		protected, FIGHT = true, lock
		Fire("PLAYER_REGEN_DISABLED")
		FIGHT = true
		T.eq(closedByFight, 1, "our window is told to close")
		T.eq(oursAtClose, false, "with the session no longer ours (its closing ends nothing)")
		T.eq(ended, 1, "and that its session is over")
		T.run(0.1)
		Untouched()
		T.ok(frame.shown and session, "the game's window up out of sight, its session open")
		Over()
		T.run(0.1)
		T.eq(frame.shown, false, "the fight over: hidden")
		T.eq(session, false, "which ends the trade skill")
		T.eq(closes, 0, "never closed a second way")
		T.eq(refused, 0, "nothing refused aloud")
		T.eq(bookHides.addon, 0, "no book in it")
		T.eq(frame.parent, UIParent, "the game's again")
		T.eq(started, 1, "and ours doesn't come back by itself")
	end)
end

-- Both fail, all three: 8e7a655a hid the window at the start; ed351bd4 opened ours or asked for no line.
for name, change in pairs({
	["a close and an open"] = function() ByGame(SessionEnds) Cast() end,
	["a change of the open one"] = function() ByGame(Tell, "TRADE_SKILL_DATA_SOURCE_CHANGED") end,
}) do
	T.case("a session left open through the fight, another profession cast (" .. name .. "): the line", function()
		Fresh()
		Cast()
		Fight()
		T.run(0.1)
		change()
		T.run(0.1)
		T.eq(blocked, 1, "the line is asked for")
		T.eq(started, 1, "ours isn't opened again")
		Untouched()
		Over()
		T.run(0.1)
		T.eq(session, false, "the fight over: closed")
		T.eq(frame.parent, UIParent, "the window the game's again")
		T.eq(started, 1, "ours still closed")
	end)
end
T.case("a session left open through the fight, then the book: the player's after it", function()
	Fresh()
	Cast()
	Fight()
	Micro()       -- (the unseen window closes, and the trade skill with it)
	T.run(0.1)
	T.eq(session, false, "(closed by the game)")
	Untouched()
	Micro()
	T.run(0.1)
	T.eq(blocked, 1, "the line for the book")
	Untouched()
	Over()
	BookBack()
	T.eq(started, 1, "ours doesn't open")
end)

-- 8e7a655a fails (hidden at the start), ed351bd4 passes. Escape, and the open profession's own spell cast
-- again, both end the session: no line is asked for (reported to DDS-01, not settled here).
for name, close in pairs({
	["Escape"] = function() ByGame(HideUIPanel, frame) end,
	["the same profession cast again"] = function() ByGame(SessionEnds) end,
}) do
	T.case("a session left open through the fight, ended by " .. name .. ": held until the end", function()
		Fresh()
		Cast()
		Fight()
		T.run(0.1)
		close()
		T.run(0.1)
		T.eq(frame.shown, false, "the game hid its window")
		Untouched()
		Over()
		T.run(0.1)
		T.eq(frame.parent, UIParent, "the fight over: the game's again")
		T.eq(hides.addon, 0, "with nothing for us to hide")
		T.eq(started, 1, "ours stays closed")
	end)
end

-- 8e7a655a passes, ed351bd4 fails (ours opened after the fight).
T.case("a profession cast in the frame the fight starts, the lockdown on before its event: left on the screen", function()
	Fresh()
	protected, FIGHT = true, true
	Cast()
	Fire("PLAYER_REGEN_DISABLED")
	T.run(0.1)
	T.eq(frame.parent, UIParent, "it can't be moved any more")
	T.eq(refused, 0, "and nothing is refused aloud")
	Over()
	T.run(0.1)
	T.eq(hides.addon, 0, "the player's window: not hidden after it")
	T.eq(started, 0, "ours doesn't open")
end)

-- 8e7a655a and c40d4f4e fail: 20 refused calls, each asked again by our own hook on the last.
T.case("the lockdown on before the fight's event, nothing open: the closed window left alone, no loop", function()
	Fresh()
	protected, FIGHT = true, true
	Fire("PLAYER_REGEN_DISABLED")
	T.eq(asks, 0, "a protected window isn't asked to move")
	hooks.SetParent(frame)   -- (another addon's SetParent on it in the same moment)
	T.run(0.1)
	T.eq(asks, 0, "nor from our hook")
	T.eq(refused, 0, "nothing refused aloud")
	T.eq(frame.parent, UIParent, "it stays where it was")
	T.eq(closedByFight, 1, "ours is still told to close")
	Over()
	T.run(0.1)
	T.eq(ns.Take.Holding(), false, "nothing held after it")
	Cast()
	T.eq(started, 1, "a profession after the fight: ours")
	-- Not protected: moved, lockdown or not.
	Fresh()
	FIGHT = true
	Fire("PLAYER_REGEN_DISABLED")
	T.ok(frame.parent ~= UIParent, "one that isn't protected goes under our holder")
	T.eq(asks, 0, "at the first ask")
end)

-- 8e7a655a and c40d4f4e fail: no Take.BookOn there.
T.case("Take.BookOn: the book page's own flag, the window up or not", function()
	Fresh()
	T.eq(ns.Take.BookOn(), false, "no book")
	Micro()
	T.eq(ns.Take.BookOn(), true, "the book up")
	Micro()
	T.eq(frame.shown, false, "(closed)")
	T.eq(ns.Take.BookOn(), true, "still on, out of sight")
	Cast()
	T.eq(ns.Take.BookOn(), false, "until a profession opens")
	book.shown = true
	ProfessionsFrame = nil
	T.eq(ns.Take.BookOn(), false, "the game's window not loaded")
	ProfessionsFrame = frame
	frame.BookPage = nil
	T.eq(ns.Take.BookOn(), false, "a window with no book page")
	frame.BookPage = book
	Fresh()
end)

-- 8e7a655a passes, ed351bd4 fails (ours opened twice).
T.case("a profession cast in the frame the fight ends, just after it: ours, still held a frame later", function()
	Fresh()
	Cast()
	Fight()
	T.run(0.1)
	Over()
	Cast()
	T.run(0.1)
	T.eq(started, 2, "ours opens for it, once")
	T.eq(session, true, "its session stays open")
	T.ok(frame.parent ~= UIParent, "the game's window held")
end)

-- Both fail on the book (hidden by us); the profession passes on both.
T.case("our window closed out of a fight: a profession ends with it, a book page is handed back", function()
	Fresh()
	Cast()
	ns.Take.Close()
	T.eq(hides.addon, 1, "(a profession: the game's window hidden)")
	T.eq(session, false, "(and its session over)")
	Fresh()
	Cast()
	book.shown = true   -- (the swap button pressed on the book, the trade skill still open behind it)
	ended = 0
	ns.Take.Close()
	BookBack()
	T.eq(session, true, "the session left for the game to end")
	T.eq(closes, 0, "never closed by us")
	T.eq(ns.Take.OursNow(), false, "no longer ours")
	T.eq(ended, 1, "and our window knows")
end)

-- Both sources before this one: 8e7a655a passes, ed351bd4 fails (ours never told).
T.case("a fight starts with no trade skill open, or no game window yet: ours is told all the same", function()
	Fresh()
	Fire("PLAYER_REGEN_DISABLED")
	T.eq(closedByFight, 1, "a gathering page or an alt's recipes may be up")
	Fresh()
	ProfessionsFrame = nil
	Fire("PLAYER_REGEN_DISABLED")
	T.eq(closedByFight, 1, "the game's window not loaded")
	ProfessionsFrame = frame
	Fresh()
end)

-- The game's window loaded ahead of the first fight: at login, when our window is picked, and as a
-- fight ends when the login or reload came in one (LoadAddOn is not asked in a fight). Both pass.
local loads = 0
C_AddOns = C_AddOns or {}
local realLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
	if FIGHT then error("loaded in a fight") end
	if name == "Blizzard_Professions" then
		loads = loads + 1
		ProfessionsFrame = frame
	end
	return true
end

T.case("reloaded in a fight: the game's window loaded as the fight ends", function()
	ProfessionsFrame = nil
	loads = 0
	FIGHT = true
	Fire("PLAYER_ENTERING_WORLD")
	T.eq(loads, 0, "never loaded in the fight")
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(loads, 1, "loaded once the fight is over")
	T.eq(ProfessionsFrame, frame, "so it exists as the next fight starts")
	frame.parent, frame.shown = UIParent, false
	Fire("PLAYER_REGEN_DISABLED")
	FIGHT = true
	T.ok(frame.parent ~= UIParent, "and goes out of sight as it starts")
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
end)

T.case("our window picked with no profession opened yet: the game's window loaded then", function()
	ProfessionsFrame = nil
	loads = 0
	ns.Take.Recheck()
	T.eq(loads, 1, "loaded when the choice changes to ours")
	ns.Take.Recheck()
	T.eq(loads, 1, "only once")
end)

C_AddOns.LoadAddOn = realLoad
C_TradeSkillUI.CloseTradeSkill = realClose
HideUIPanel = realHide
InCombatLockdown = realLock
ProfessionsFrame = nil
return T.done()
