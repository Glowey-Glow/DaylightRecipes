-- Glowey's Recipes: WindowPreview.lua. The New Layout (Preview) setting (Core.lua's "newLayout",
-- DDS batch 20261220-211615-032550, contract C1-C6 and DDS-01's gate ruling): one boolean in the addon's
-- own settings, read here and only here. On, with the Recipes window in use (setting "window" is
-- "recipes"), the window's own layout draws with the preview's parts (the route's step ledger on any
-- step clicked, RoutePage.lua; the recipe book's coverage and materials, WindowList.lua and Pages.lua)
-- and the Blizzard Layout is not drawn (WindowLayout.lua's Lay.On), its own setting not written here: off
-- again, the window is laid out by it. (Blizzard Layout turned on turns this off: Core.lua's BlizzardSet.)
-- With no look ever picked, it is on: the start look (Core.lua's ns.Get). Off, or another window in use, the pages draw without it.
-- In a fight a switch's new layout waits for the fight's end (Window.lua's SettingChanged, through
-- Host.AfterFight), and so does this read: Preview.Hold keeps the value last applied (every paint in the fight,
-- WindowList's rows, WindowLayout's Lay.On, the route's ledger, reads the layout on screen), Preview.Release at
-- the fight's end lets the setting through. (DDS-14 D1 / DDS-15 P3-1.)
-- Card Look (Preview) ("cardLook", and its "cardStyle": standard or bold) is read here too, and only on top of New
-- Layout: Preview.Cards. The three settings wait for a fight's end together. Preview.SetCards is its one switch.
local _, ns = ...
if not ns.ok then return end

local Preview = {}
ns.Preview = Preview

local KEYS = { "newLayout", "cardLook", "cardStyle" }
local held       -- while a switch waits for a fight's end: { [key] = the value applied before it }, else nil
local last = {}  -- the settings as last read outside a hold: the layout on screen

local function Read(key)
	local Get = ns.Get
	local v
	if type(Get) == "function" then v = Get(key) end
	if key == "cardStyle" then return v == "bold" and "bold" or "standard" end
	return v == true
end

-- The setting, or, while a switch waits for a fight's end, the value still on screen.
local function Now(key)
	if held then return held[key] end
	last[key] = Read(key)
	return last[key]
end

local function Recipes() return type(ns.Get) == "function" and ns.Get("window") == "recipes" end

-- On: New Layout, and the Recipes window the one in use. A pure read, safe before the window exists.
function Preview.On()
	return Now("newLayout") and Recipes()
end

-- Card Look: "standard" or "bold" while it is on (and New Layout with it), else nil.
function Preview.Cards()
	-- (All three read each time: Hold keeps what was read last.)
	local layout, cards, style = Now("newLayout"), Now("cardLook"), Now("cardStyle")
	if layout and cards and Recipes() then return style end
	return nil
end

-- A switch in a fight (Window.lua): the values on screen kept until Release. A second switch in the same fight
-- keeps the first one's: what is on screen hasn't changed. path: the setting just switched (newLayout when left out;
-- false: none yet); never read before, it was the other value until now.
function Preview.Hold(path)
	if held then return end
	if path == nil then path = "newLayout" end
	local values = {}
	for _, key in ipairs(KEYS) do
		local v = last[key]
		if v == nil then
			v = Read(key)
			if key == path and type(ns.Get) == "function" then
				if key == "cardStyle" then v = v == "bold" and "standard" or "bold" else v = not v end
			end
		end
		values[key] = v
	end
	held = values
end
-- The fight over (Host.AfterFight): the settings read again.
function Preview.Release() held = nil end
function Preview.Holding() return held ~= nil end

-- CARD LOOK ON OR OFF, the one way its switch uses (Core.lua's option row). On turns New
-- Layout on too and remembers whether it was on already (the hidden setting "cardLookBefore", so per profile as the
-- others); off puts New Layout back only where this turned it on and it is still on. Preview.quiet: one of the two is
-- being written on the way, so Window.lua lays the window out once, at the write after it.
local function Before(value)
	if (ns.Get("cardLookBefore") == true) ~= value then pcall(ns.Set, "cardLookBefore", value) end
end
function Preview.SetCards(on)
	on = on and true or false
	local Get, Set = ns.Get, ns.Set
	if type(Get) ~= "function" or type(Set) ~= "function" then return end
	local layout, cards = Get("newLayout") == true, Get("cardLook") == true
	local want = nil      -- (New Layout's new value, where it changes)
	if on then
		if layout and cards then return end
		Before(layout)
		if not layout then want = true end
	else
		if cards and layout and Get("cardLookBefore") ~= true then want = false end
		Before(false)
	end
	if want == nil and cards == on then return end
	-- (In a fight: what is on screen is held before the first write, all three together.)
	local H = ns.Host
	local mine = false
	if not held and H and H.Fighting and H.AfterFight and H.Fighting() then
		Preview.Cards()
		Preview.Hold(false)
		mine = true
	end
	if want ~= nil then
		Preview.quiet = cards ~= on or nil
		pcall(Set, "newLayout", want)
		Preview.quiet = nil
	end
	if cards ~= on then pcall(Set, "cardLook", on) end
	-- (Nothing was written, so nothing waits for the fight's end: no hold left behind.)
	if mine and (Get("newLayout") == true) == layout and (Get("cardLook") == true) == cards then Preview.Release() end
end

-- New Layout turned off by hand (Window.lua's SettingChanged, in a fight after its Hold): Card Look off with it and
-- nothing remembered, so New Layout turned on again later comes without it. Nothing while New Layout is on.
function Preview.LayoutOff()
	local Get, Set = ns.Get, ns.Set
	if type(Get) ~= "function" or type(Set) ~= "function" then return end
	if Get("newLayout") == true or Get("cardLook") ~= true then return end
	Preview.quiet = true
	pcall(Set, "cardLook", false)
	Preview.quiet = nil
	Before(false)
end
