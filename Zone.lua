-- Zone.lua: the zone you're in, one source for every feature that follows it: Sold in This Zone
-- (Where.lua's Where.HereZone, the Missing tab) and the gathering pages' In This Zone (Gathering.lua's
-- G.Here). One event frame for all of them: when the game says you went into another zone
-- (ZONE_CHANGED_NEW_AREA, or a loading screen: PLAYER_ENTERING_WORLD) every reader is told (Zone.On),
-- forgets the zone it kept and works it out again from the game's map when next asked (Zone.Map). Each
-- reader keeps its own answer: Sold in This Zone the zone a map is in (a city's or a building's map
-- counts as its zone), the gathering pages the nearest map the gathering data has. No polling.
--
--   Zone.Map()     the map the game puts you on now (C_Map.GetBestMapForUnit: a uiMapID), or nil
--   Zone.On(fn)    fn() each time you go into another zone, in the order they were added
--   Zone.Moved()   you went into another zone: every reader told (the event's handler)
local _, ns = ...

local Zone = {}
ns.Zone = Zone

local secret = rawget(_G, "issecretvalue")

function Zone.Map()
	local C = rawget(_G, "C_Map")
	if type(C) ~= "table" or type(C.GetBestMapForUnit) ~= "function" then return nil end
	local ok, map = pcall(C.GetBestMapForUnit, "player")
	if not ok or (secret and secret(map)) or type(map) ~= "number" then return nil end
	return map
end

local readers = {}
function Zone.On(fn)
	if type(fn) == "function" then readers[#readers + 1] = fn end
end

function Zone.Moved()
	for _, fn in ipairs(readers) do
		local ok, err = pcall(fn)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", Zone.Moved)
end
