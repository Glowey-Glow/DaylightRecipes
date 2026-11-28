-- The controller in a fight: the game's controller code (Blizzard_GamepadSmartNavigation/
-- SecureHelper.lua) refuses addon code while the combat restriction is on and says "Interface action
-- failed because of an AddOn" itself, with no error to catch. So Guide.lua's ns.Pad makes no call to
-- Daylight UI's kit or the game's SmartNavigation_* marks in a fight; the ones asked for wait, and
-- run once after it (PLAYER_REGEN_ENABLED, or the restriction's own end), the latest ask winning.
-- Loads Guide.lua itself (not in the runner's list: it needs Daylight UI's table).
-- luacheck: globals GAME DaylightUI DaylightRecipesDB NS InCombatLockdown C_RestrictedActions GamepadMode
-- luacheck: globals SmartNavigation_MarkFrameIgnored SmartNavigation_AddJumpNavigationOverride SMART_NAV_INPUT_DIRECTION
-- luacheck: globals Enum
-- luacheck: read globals T Fire NewObj ADDON_ROOT
local ns = NS

local FIGHT, RESTRICT = false, false
InCombatLockdown = function() return FIGHT end
Enum = rawget(_G, "Enum") or {}
Enum.AddOnRestrictionType = Enum.AddOnRestrictionType or { Combat = 0 }
C_RestrictedActions = { IsAddOnRestrictionActive = function(kind) return RESTRICT and kind == Enum.AddOnRestrictionType.Combat end }

local calls, marked = {}, {}
local function log(name) return function(...) calls[#calls + 1] = { name, ... } end end
local function count(name)
	local n = 0
	for _, c in ipairs(calls) do if c[1] == name then n = n + 1 end end
	return n
end
local function last(name)
	local got
	for _, c in ipairs(calls) do if c[1] == name then got = c end end
	return got
end
SmartNavigation_MarkFrameIgnored = function(f) marked[#marked + 1] = f end
SmartNavigation_AddJumpNavigationOverride = function(b, dir) calls[#calls + 1] = { "Edge", b, dir } end
SMART_NAV_INPUT_DIRECTION = { UP = "up", DOWN = "down" }
local other = NewObj("Frame")
GamepadMode = { FrameControlsManager = { GetActiveFrame = function() return other end } }

ns.API.Fade = function(region, alpha) region.fadedTo = alpha end
ns.API.MainButton = function() return true end
DaylightUI = { API = ns.API, Set = function(_, _, key, value) GAME.settings[key] = value end,
	Get = function() return true end,
	Pad = { On = function() return true end, Follow = log("Follow"), Settle = log("Settle"), Rescan = log("Rescan"),
		KeepOff = log("KeepOff"), Remember = log("Remember"), Scrolls = log("Scrolls"), Leaving = log("Leaving"),
		Returning = log("Returning"), Popup = log("Popup") } }
DaylightRecipesDB = { guide = { welcomed = true, reset = "2026-11-16", newsSeen = "2.5.0", tours = {} }, chars = {} }

assert(loadfile(ADDON_ROOT .. "/Guide.lua"))("DaylightRecipes", ns)
local Pad = ns.Pad
T.ok(type(Pad) == "table" and type(Pad.Settle) == "function", "Guide.lua's ns.Pad")

local win = NewObj("Frame", nil, UIParent)
local second = NewObj("Frame", nil, UIParent)
second.padSecond = true
local row = NewObj("Button", nil, win)
Pad.Follow(win, function() end)
Pad.Follow(second, function() end)

T.case("out of a fight every call goes straight through", function()
	local n = #calls
	Pad.Settle(row)
	T.eq(count("Settle"), 1, "the kit settles at once")
	T.eq(last("Settle")[2], row, "on the aim")
	Pad.Rescan(win)
	T.eq(count("Rescan"), 1, "and rescans at once")
	T.ok(#calls > n, "calls made")
end)

T.case("in a fight nothing reaches the kit or the game, and it all runs once after", function()
	calls, marked = {}, {}
	FIGHT = true
	Pad.Settle("first")
	Pad.Settle(row)
	Pad.Rescan(win)
	Pad.KeepOff(win)
	Pad.Remember(win)
	Pad.Front(win)
	Pad.Back(second)
	Pad.Skip(row)
	Pad.Edge(row, "UP", function() return true end)
	Pad.Stick(win, NewObj("ScrollFrame"))
	Pad.Leaving(win)
	Pad.Returning(win)
	T.eq(#calls, 0, "no call in the fight")
	T.eq(#marked, 0, "no mark in the fight")
	FIGHT = false
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(count("Settle"), 1, "one settle after it")
	T.eq(last("Settle")[2], row, "on the latest aim")
	T.eq(count("Rescan"), 1, "the rescan")
	T.eq(count("KeepOff"), 1, "keep off")
	T.eq(count("Remember"), 1, "remember")
	T.eq(count("Scrolls"), 1, "the right stick's scroll frame")
	T.eq(#marked, 1, "the skip mark")
	T.eq(count("Edge"), 1, "the edge")
	-- (Front and Back give the cursor back: Leaving then Returning, once each, after the fight.)
	T.eq(count("Leaving"), 2, "front and back leave once each")
	T.eq(count("Returning"), 2, "and return once each")
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(count("Settle"), 1, "nothing twice")
end)

T.case("the restriction outlasting the lockdown keeps them waiting", function()
	calls = {}
	FIGHT = true
	Pad.Settle(row)
	FIGHT, RESTRICT = false, true
	Fire("PLAYER_REGEN_ENABLED")
	T.eq(count("Settle"), 0, "the lockdown is over, the restriction is not")
	RESTRICT = false
	Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
	T.eq(count("Settle"), 1, "its end runs it")
end)

T.case("with Host.lua's AfterFight the waiting goes through it", function()
	calls = {}
	local waiting = {}
	ns.Host.Fighting = function() return FIGHT end
	ns.Host.AfterFight = function(fn, key, part)
		if not FIGHT then fn() return true end
		waiting[#waiting + 1] = { fn, key, part }
		return false
	end
	FIGHT = true
	Pad.Settle(row)
	Pad.Rescan(win)
	T.eq(#calls, 0, "no call in the fight")
	T.eq(#waiting, 2, "both handed to Host")
	T.eq(waiting[1][2], "settle", "keyed")
	T.eq(waiting[2][3], win, "per window")
	FIGHT = false
	for _, w in ipairs(waiting) do w[1]() end
	T.eq(count("Settle") + count("Rescan"), 2, "and run by it after the fight")
	ns.Host.Fighting, ns.Host.AfterFight = nil, nil
end)

return T.done()
