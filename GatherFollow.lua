-- The gathering loop on the minimap (Professionally Lost's minimap loop, RouteLines.lua/MapPins.lua, by
-- PinnoWasHere, used and changed with its author's permission, 2026-12-04): Professionally Lost drew
-- the loop's lines on the minimap and moved them every frame (HereBeDragons' OnUpdate follow), which
-- Glowey's Recipes' rules forbid (no forever OnUpdate). Here the game draws it: the loop's next stop
-- is the game's own map pin (C_Map.SetUserWaypoint, tracked: the minimap, the world map and the
-- navigation marker show it, Where.lua's GamePin notes), and each herb or ore gathered moves it to the
-- stop after the nearest one (GatherFinds.GATHER's spells, UNIT_SPELLCAST_SUCCEEDED). Entering a zone
-- or turning it on picks the stop nearest the player. Setting "followLoop" (off by default).
-- Nothing runs between those events.
local _, ns = ...
if not ns.ok then return end

local Follow = {}
ns.GatherFollow = Follow

local at = {}      -- zone -> the stop index pinned now
local mine = false -- whether the game's pin is ours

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

-- The game's pin on `zone`'s stop i; true when set.
local function PinStop(zone, s)
	local C, P, ST = rawget(_G, "C_Map"), rawget(_G, "UiMapPoint"), rawget(_G, "C_SuperTrack")
	if not (C and C.SetUserWaypoint and P and P.CreateFromCoordinates) then return false end
	local ok = pcall(C.SetUserWaypoint, P.CreateFromCoordinates(zone, s.x, s.y))
	if ok and ST and ST.SetSuperTrackedUserWaypoint then pcall(ST.SetSuperTrackedUserWaypoint, true) end
	mine = ok and { zone = zone, x = s.x, y = s.y } or false
	return ok
end

-- Takes our pin away; a waypoint the player set since (another map or spot) stays.
local function Clear()
	if not mine then return end
	local was = mine
	mine = false
	local C = rawget(_G, "C_Map")
	if not (C and C.ClearUserWaypoint) then return end
	if C.GetUserWaypoint then
		local ok, p = pcall(C.GetUserWaypoint)
		if ok and p == nil then return end
		if ok and type(p) == "table" and p.uiMapID ~= nil then
			local pos = p.position
			local px, py = pos and pos.x, pos and pos.y
			if p.uiMapID ~= was.zone or type(px) ~= "number" or type(py) ~= "number"
				or math.abs(px - was.x) > 0.0005 or math.abs(py - was.y) > 0.0005 then
				return
			end
		end
	end
	pcall(C.ClearUserWaypoint)
end

-- The zone the player gathers in now and its loop: zone, loop result, its yards.
local function Here()
	local G, Loop = ns.Gathering, ns.GatherLoop
	local zone = G and G.Has and G.Has() and G.Here and G.Here()
	if not zone or not Loop then return nil end
	local res = Loop.For(zone)
	local z = ns.GatherZones and ns.GatherZones[zone]
	if not (res and res.loop and #res.loop > 0 and z) then return nil end
	return zone, res, z.w or 1000, z.h or 1000
end

-- Pins the stop nearest the player (start), or the one after it (after a gather). Returns the
-- index pinned, or nil.
function Follow.Step(after)
	if not Follow.On() then return nil end
	local zone, res, w, h = Here()
	if not zone then Clear() return nil end
	local x, y = PlayerAt(zone)
	local loop = res.loop
	local i
	if x then i = Nearest(loop, x, y, w, h) else i = at[zone] or 1 end
	if after then i = i % #loop + 1 end
	at[zone] = i
	if PinStop(zone, loop[i]) then return i end
	return nil
end

-- The setting changed: on picks the nearest stop, off takes our pin away.
function Follow.Changed()
	if Follow.On() then Follow.Step(false) else Clear() end
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
	f:SetScript("OnEvent", function(_, _, _, _, spell)
		local F = ns.GatherFinds
		if Follow.On() and F and F.GATHER and F.GATHER[spell] then Follow.Step(true) end
	end)
end
if ns.Zone and ns.Zone.On then
	ns.Zone.On(function() if Follow.On() then Follow.Step(false) end end)
end
