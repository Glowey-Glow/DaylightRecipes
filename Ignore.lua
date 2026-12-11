-- What the player wants left out of every suggestion:
--   * camping crafts (the "ignoreCamping" setting): the camping items themselves (ns.Camping) and every
--     recipe made at a station only a camping item places. Left out of the routes (RouteData.lua), the
--     Missing tab (Where.lua), make-or-buy costs (Calc.lua), trainer reminders (Tips.lua), the vendors'
--     marks (Learn.lua) and Profit (API.Ignored). The Recipes list and the queue keep them: a recipe
--     already known can still be crafted there.
--   * the farming blacklist (kept per character, as the Farm Loop's picks are): zones and materials
--     never suggested for farming: Farm In, leveling zones, loops, grind spots, the gathering pages'
--     lists, and what Gather It Yourself routes count as gathered.
-- Nothing runs by itself here: each answer is read where it is used, and a change forgets what was
-- worked out with the old one.
--
--   I.CampCraft(spell)   whether a recipe is a camping craft
--   I.Craft(spell)       whether it is left out now (the setting on)
--   I.Zones(), I.Items() { [uiMapID] = true }, { [itemID] = true }; nil while empty
--   I.SetZone(zone, on), I.SetItem(item, on)
local _, ns = ...
if not ns.ok then return end

local I = {}
ns.Ignore = I

-- The stations camping items place (SpellFocusObject ids, as ns.RecipeFocus has them; each item's
-- "Use:" spell says "Places a ... usable for recipes that require it", client 1.60.1.71346's Spell
-- table, 1307174-1307395, every one cast at SpellFocusObject 2341, Camping Fire). Left out: the Anvil (1) and the
-- Alchemy Lab (663), camping items too, but stations of the original game that stand in the world.
I.STATIONS = {
	[2248] = true,   -- Fermenter
	[2249] = true,   -- Tanning Rack
	[2250] = true,   -- Spinning Wheel
	[2257] = true,   -- Iron Oven
	[2259] = true,   -- Molten Foundry
	[2261] = true,   -- Master Forge
	[2264] = true,   -- Sewing Machine
	[2265] = true,   -- Loom
	[2266] = true,   -- Arcane Forge
	[2267] = true,   -- Anarchist's Workbench
}

local items   -- spell -> true: the recipes of camping items (made once the data is there)
function I.CampCraft(spell)
	if not items and type(ns.Camping) == "table" then
		items = {}
		for _, c in ipairs(ns.Camping) do items[c[1]] = true end
	end
	if items and items[spell] then return true end
	local focus = ns.RecipeFocus and ns.RecipeFocus[spell]
	return focus ~= nil and I.STATIONS[focus] == true
end

function I.CampOff() return ns.Get("ignoreCamping") == true end
function I.Craft(spell) return I.CampOff() and I.CampCraft(spell) end

-- ---------------------------------------------------------------------------------------------
-- The farming blacklist
-- ---------------------------------------------------------------------------------------------

local spare = { farmOffZones = {}, farmOffItems = {} }   -- (before the character is known)
local function Set(key)
	local S = ns.Store
	if S and S.Slot then
		local ok, t = pcall(S.Slot, key)
		if ok and type(t) == "table" then return t end
	end
	return spare[key]
end
local function Filled(key)
	local t = Set(key)
	return next(t) ~= nil and t or nil
end
function I.Zones() return Filled("farmOffZones") end
function I.Items() return Filled("farmOffItems") end

-- Every answer that rested on the old blacklist goes, and what shows is drawn again.
local function Changed()
	if ns.Gathering then ns.Gathering.Forget() end
	if ns.RouteData then ns.RouteData.ForgetGather() end
	if ns.Route then ns.Route.Forget("blacklist") end
	if ns.GatherLoop then ns.GatherLoop.Forget() end
	if ns.GatherMap then ns.GatherMap.Refresh() end
	if ns.GatherFollow then ns.GatherFollow.Changed() end
	if ns.Changed then ns.Changed() end
end

local function Put(key, id, on)
	if type(id) ~= "number" then return end
	Set(key)[id] = on and true or nil
	Changed()
end
function I.SetZone(zone, on) Put("farmOffZones", zone, on) end
function I.SetItem(item, on)
	-- (A material picked for the Farm Loop is picked no more.)
	local Loop = ns.GatherLoop
	if on and Loop and Loop.Farm()[item] then Loop.SetFarm(item, false) end
	Put("farmOffItems", item, on)
end
