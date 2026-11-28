-- The game's profession window taken into ours (Take.lua) in a fight: it holds nothing secure, so it
-- is moved aside then too and our window shows at once. Before, the game's window showed for the
-- whole fight and ours only after it (2026-11-28). A protected one still waits for the fight's end.
-- luacheck: globals InCombatLockdown ProfessionsFrame C_TradeSkillUI hooksecurefunc C_AddOns
-- luacheck: read globals T CreateFrame UIParent Fire C_Timer
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local FIGHT = false
local realLock = InCombatLockdown
InCombatLockdown = function() return FIGHT end
hooksecurefunc = rawget(_G, "hooksecurefunc") or function() end

local started = 0
local ns = { ok = true, Get = function(k) if k == "window" then return "recipes" end end,
	Window = { SessionStarted = function() started = started + 1 end, SessionEnded = function() end } }
C_TradeSkillUI = C_TradeSkillUI or {}

local protected = false
local frame = { parent = UIParent, shown = false }
function frame:SetParent(p) if FIGHT and protected then error("blocked: protected") end self.parent = p end
function frame:GetParent() return self.parent end
function frame:IsShown() return self.shown end
function frame.IsProtected() return protected, protected end
function frame.HookScript() end
ProfessionsFrame = frame

assert(loadfile(ROOT .. "/Take.lua"))("DaylightRecipes", ns)

T.case("a profession opened in a fight shows in our window at once", function()
	FIGHT = true
	frame.shown = true
	started = 0
	Fire("TRADE_SKILL_SHOW")
	T.ok(frame.parent ~= UIParent, "the game's window is moved aside, in the fight")
	T.eq(started, 1, "our window opens now, not after the fight")
	Fire("TRADE_SKILL_CLOSE")
	FIGHT = false
end)

T.case("a protected window still waits for the fight's end", function()
	Fire("TRADE_SKILL_CLOSE")
	frame.parent, frame.shown, protected = UIParent, true, true
	FIGHT = true
	started = 0
	Fire("TRADE_SKILL_SHOW")
	T.eq(frame.parent, UIParent, "left where it is: never a blocked call")
	T.eq(started, 0, "ours waits")
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
	T.ok(frame.parent ~= UIParent, "taken once the fight ends")
	T.eq(started, 1, "and ours opens then")
	Fire("TRADE_SKILL_CLOSE")
	protected = false
end)

T.case("Forever's window (protected by its book's spell buttons): put out of sight as the fight starts", function()
	Fire("TRADE_SKILL_CLOSE")
	Fire("PLAYER_REGEN_ENABLED")
	frame.parent, frame.shown, protected = UIParent, false, true
	-- (The fight starts: the game still lets a closed window be moved in this moment.)
	Fire("PLAYER_REGEN_DISABLED")
	FIGHT = true
	T.ok(frame.parent ~= UIParent, "the closed window goes under our holder as the fight starts")
	started = 0
	frame.shown = true
	Fire("TRADE_SKILL_SHOW")
	T.ok(frame.parent ~= UIParent, "a profession opened in the fight opens there, out of sight")
	T.eq(started, 1, "and ours shows it at once")
	Fire("TRADE_SKILL_CLOSE")
	frame.shown = false
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(frame.parent, UIParent, "the fight over with nothing open: the game's again")
	protected = false
end)

-- The game's window loaded ahead of the first fight: at login, when our window is picked, and as a
-- fight ends when the login or reload came in one (LoadAddOn is not asked in a fight).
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
InCombatLockdown = realLock
ProfessionsFrame = nil
return T.done()
