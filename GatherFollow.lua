-- The gathering loop on the minimap (Professionally Lost's minimap loop, RouteLines.lua/MapPins.lua, by
-- PinnoWasHere, used and changed with its author's permission, 2026-12-04): Professionally Lost drew
-- the loop's lines on the minimap and moved them every frame (HereBeDragons' OnUpdate follow), which
-- Glowey's Recipes' rules forbid (no forever OnUpdate). Here the game draws it: the loop's next stop
-- is the game's own map pin (C_Map.SetUserWaypoint, tracked: the minimap, the world map and the
-- navigation marker show it, Where.lua's GamePin notes), and each herb or ore gathered moves it to the
-- stop after the nearest one (GatherFinds.GATHER's spells, UNIT_SPELLCAST_SUCCEEDED). Entering a zone
-- or turning it on picks the stop nearest the player. Setting "followLoop" (off by default).
-- Nothing runs between those events. 2026-12-09: never over another addon's waypoint (Polestar's
-- arrow, Daylight UI Quests' route): paused with one chat line a session (M9, D10); the cast event
-- only reads the loop kept, and a stale loop is worked out once right after it (M10).
local _, ns = ...
if not ns.ok then return end

local Follow = {}
ns.GatherFollow = Follow

local at = {}      -- zone -> the stop index pinned now
local mine = false -- the game's pin while it is ours: { zone, x, y }
local said = false -- the "paused" chat line, once a session
local queued = false

function Follow.On()
	return ns.Get("followLoop") == true and ns.Get("mapLoop") ~= false and ns.Get("mapDraw") ~= false
end

local function PlayerAt(zone)
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetPlayerMapPosition) ~= "function" then return nil end
	local ok, pos = pcall(C.GetPlayerMapPosition, zone, "player")
	if not ok or type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
	local x, y = pos:GetXY()
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(x) or secret(y)) then return nil end
	if type(x) ~= "number" or type(y) ~= "number" or x == 0 then return nil end
	return x, y
end

-- The stop of `loop` nearest (x, y) on a zone of w x h yards.
local function Nearest(loop, x, y, w, h)
	local best, bestD
	for i, s in ipairs(loop) do
		local dx, dy = (s.x - x) * w, (s.y - y) * h
		local d = dx * dx + dy * dy
		if not bestD or d < bestD then best, bestD = i, d end
	end
	return best
end

-- Where our pin was set, kept for this character (Store.Slot("followPin")): the game keeps a user
-- waypoint over a /reload, this file's locals don't (round 2, M9).
local function Saved()
	local S = ns.Store
	local t = S and S.Slot and S.Slot("followPin")
	return type(t) == "table" and t or nil
end
local function Remember(pin)
	local t = Saved()
	if not t then return end
	t.zone, t.x, t.y = pin and pin.zone or nil, pin and pin.x or nil, pin and pin.y or nil
end

local function Near(zone, x, y, m, px, py)
	return zone == m and type(px) == "number" and type(py) == "number" and type(x) == "number" and type(y) == "number"
		and math.abs(px - x) <= 0.0005 and math.abs(py - y) <= 0.0005
end

-- The game's waypoint now: "none", "ours" or "other" (another addon's, e.g. Polestar's arrow or
-- Daylight UI Quests' route, or one the player placed). After a /reload or relog our own pin is
-- known again by where it was saved, or by standing on a stop of the loop kept for its zone.
local function Owner()
	local C = rawget(_G, "C_Map")
	if not (C and C.GetUserWaypoint) then return mine and "ours" or "none" end
	if C.HasUserWaypoint then
		local ok, has = pcall(C.HasUserWaypoint)
		if ok and has == false then return "none" end
	end
	local ok, p = pcall(C.GetUserWaypoint)
	if not ok then return "other" end
	if p == nil then return "none" end
	if type(p) ~= "table" then return "other" end
	local pos = p.position
	local px, py = pos and pos.x, pos and pos.y
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(px) or secret(py) or secret(p.uiMapID)) then return "other" end
	local m = p.uiMapID
	if mine then
		return Near(mine.zone, mine.x, mine.y, m, px, py) and "ours" or "other"
	end
	local t = Saved()
	if t and Near(t.zone, t.x, t.y, m, px, py) then
		mine = { zone = t.zone, x = t.x, y = t.y }
		return "ours"
	end
	local Loop = ns.GatherLoop
	local res = Loop and Loop.Kept and type(m) == "number" and Loop.Kept(m)
	for _, s in ipairs(res and res.loop or {}) do
		if Near(m, s.x, s.y, m, px, py) then
			mine = { zone = m, x = s.x, y = s.y }
			return "ours"
		end
	end
	return "other"
end
Follow.Owner = Owner

local function Paused()
	if said then return end
	said = true
	if ns.Print then ns.Print(ns.L["Loop on Minimap paused: another waypoint is set."]) end
end

-- The game's pin on `zone`'s stop s; true when set. Never over another addon's waypoint (M9, D10):
-- paused instead, with one chat line a session. Super-track only when nothing else is tracked.
local function PinStop(zone, s)
	local C, P, ST = rawget(_G, "C_Map"), rawget(_G, "UiMapPoint"), rawget(_G, "C_SuperTrack")
	if not (C and C.SetUserWaypoint and P and P.CreateFromCoordinates) then return false end
	if C.CanSetUserWaypointOnMap then
		local ok, can = pcall(C.CanSetUserWaypointOnMap, zone)
		if not ok or can ~= true then return false end
	end
	if Owner() == "other" then
		mine = false
		Remember(nil)
		Paused()
		return false
	end
	local tracking = false
	if ST and ST.IsSuperTrackingAnything then
		local ok, any = pcall(ST.IsSuperTrackingAnything)
		tracking = ok and any == true
		if tracking and ST.IsSuperTrackingUserWaypoint then
			local okW, user = pcall(ST.IsSuperTrackingUserWaypoint)
			if okW and user == true then tracking = false end
		end
	end
	-- (Ours before the call: USER_WAYPOINT_UPDATED may come while it runs.)
	mine = { zone = zone, x = s.x, y = s.y }
	local ok = pcall(C.SetUserWaypoint, P.CreateFromCoordinates(zone, s.x, s.y))
	if not ok then
		mine = false
		return false
	end
	Remember(mine)
	if not tracking and ST and ST.SetSuperTrackedUserWaypoint then pcall(ST.SetSuperTrackedUserWaypoint, true) end
	return true
end

-- Takes our pin away; a waypoint the player or another addon set since stays.
local function Clear()
	local owner = Owner()
	if not mine then return end
	mine = false
	Remember(nil)
	local C = rawget(_G, "C_Map")
	if owner ~= "ours" or not (C and C.ClearUserWaypoint) then return end
	pcall(C.ClearUserWaypoint)
end

-- The zone the player gathers in now and its loop: zone, loop result, its yards. `kept`: the loop
-- kept, never worked out here (the cast event).
local function Here(kept)
	local G, Loop = ns.Gathering, ns.GatherLoop
	local zone = G and G.Has and G.Has() and G.Here and G.Here()
	if not zone or not Loop then return nil end
	local res
	if kept then res = Loop.Kept(zone) else res = Loop.For(zone) end
	local z = ns.GatherZones and ns.GatherZones[zone]
	if not (res and res.loop and #res.loop > 0 and z) then return nil end
	return zone, res, z.w or 1000, z.h or 1000
end

local function Combat() return InCombatLockdown and InCombatLockdown() or false end

-- The loop worked out again after the cast event (one C_Timer.After(0), never rescheduled by itself;
-- after a fight when in one). The pin goes to the new stop nearest the one pinned, so it doesn't jump.
function Follow.Resolve()
	if Combat() then
		queued = "fight"
		return nil
	end
	queued = false
	if not Follow.On() then return nil end
	local zone, res, w, h = Here(false)
	if not zone then return nil end
	local i
	if mine and mine.zone == zone then
		i = Nearest(res.loop, mine.x, mine.y, w, h)
	else
		local x, y = PlayerAt(zone)
		i = x and Nearest(res.loop, x, y, w, h) or 1
	end
	at[zone] = i
	if PinStop(zone, res.loop[i]) then return i end
	return nil
end

local function Queue()
	if queued then return end
	queued = true
	local T = rawget(_G, "C_Timer")
	if T and T.After then T.After(0, Follow.Resolve) else Follow.Resolve() end
end

-- Pins the stop nearest the player (start), or the one after it (after a gather: the loop kept,
-- nothing worked out in the cast event; a stale loop is worked out once right after). Returns the
-- index pinned, or nil.
function Follow.Step(after)
	if not Follow.On() then return nil end
	local zone, res, w, h = Here(after)
	if not zone then
		if after then Queue() return nil end
		Clear()
		return nil
	end
	local x, y = PlayerAt(zone)
	local loop = res.loop
	local i
	if x then i = Nearest(loop, x, y, w, h) else i = at[zone] or 1 end
	if after then i = i % #loop + 1 end
	at[zone] = i
	local pinned = PinStop(zone, loop[i])
	if after and ns.GatherLoop.Stale and ns.GatherLoop.Stale(zone) then Queue() end
	if pinned then return i end
	return nil
end

-- The setting changed: on picks the nearest stop, off takes our pin away.
function Follow.Changed()
	if Follow.On() then Follow.Step(false) else Clear() end
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
	pcall(f.RegisterEvent, f, "USER_WAYPOINT_UPDATED")
	pcall(f.RegisterEvent, f, "PLAYER_REGEN_ENABLED")
	f:SetScript("OnEvent", function(_, event, _, _, spell)
		if event == "USER_WAYPOINT_UPDATED" then
			-- (Another addon or the player moved the one waypoint: ours no more, following pauses.)
			if mine and Owner() ~= "ours" then
				mine = false
				Remember(nil)
			end
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			if queued == "fight" then queued = false Queue() end
			return
		end
		local F = ns.GatherFinds
		if Follow.On() and F and F.GATHER and F.GATHER[spell] then Follow.Step(true) end
	end)
end
if ns.Zone and ns.Zone.On then
	ns.Zone.On(function() if Follow.On() then Follow.Step(false) end end)
end
