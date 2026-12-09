-- Tips.GearCompare: Glowey's Gear's comparison beside our item tooltips (GloweyGearAPI.Compare,
-- its version 2): asked with the item the tooltip shows, taken away for a tooltip without one,
-- nothing at all without Gear or with an older Gear, never an error.
-- luacheck: globals GloweyGearAPI
-- luacheck: globals NS GAME
-- luacheck: read globals T ADDON_ROOT
local function read(file)
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
assert(loadstring(read("Tips.lua"), "@Tips.lua"))("DaylightRecipes", NS)
local Tips = NS.Tips

local asked, hid = {}, 0
local function Tip(link) return { GetItem = function() return link and "Name" or nil, link end } end

T.case("without Gear, or an older Gear: nothing, no error", function()
	rawset(_G, "GloweyGearAPI", nil)
	Tips.GearCompare(Tip("item:1"))
	rawset(_G, "GloweyGearAPI", { version = 1, Upgrade = function() return false end })
	Tips.GearCompare(Tip("item:1"))
	T.ok(true, "no error")
end)

T.case("an item tooltip asks Gear; one without an item takes it away", function()
	rawset(_G, "GloweyGearAPI", { version = 2,
		Compare = function(tip, link) asked[#asked + 1] = { tip = tip, link = link } return true end,
		HideCompare = function() hid = hid + 1 end })
	local tip = Tip("item:2589")
	Tips.GearCompare(tip)
	T.eq(#asked, 1, "asked once")
	T.eq(asked[1].tip, tip, "beside our tooltip")
	T.eq(asked[1].link, "item:2589", "with the item it shows")
	Tips.GearCompare(Tip(nil))
	T.eq(#asked, 1, "no item: not asked")
	T.eq(hid, 1, "and Gear's is taken away")
	Tips.GearCompare({})
	T.eq(hid, 2, "a tooltip that can't say: taken away too")
	GloweyGearAPI.Compare = function() error("raises") end
	Tips.GearCompare(tip)
	T.ok(true, "Gear raising never reaches us")
	rawset(_G, "GloweyGearAPI", nil)
end)

T.case("the recipe list's upgrade arrow: Gear's own switch (ShowArrow), not Mark the Route Step", function()
	-- (A recipe making item 2589; GAME.settings is what ns.Get reads.)
	NS.Recipes = NS.Recipes or {}
	NS.Recipes[91001] = { 197, { 1, 10, 20, 30 }, {}, { 2589, 1 } }
	local arrow = true
	rawset(_G, "GloweyGearAPI", { version = 3, Upgrade = function() return true, "+12% over Chest" end,
		ShowArrow = function() return arrow end })
	GAME.settings.marks = false
	T.eq((Tips.GearUp(91001)), true, "Mark the Route Step off: Gear's arrow still shows (its own switch on)")
	arrow = false
	GAME.settings.marks = true
	T.eq((Tips.GearUp(91001)), false, "Gear's switch off: no arrow, whatever Mark the Route Step says")
	-- An older Gear, without the switch: Mark the Route Step decides, as before.
	rawset(_G, "GloweyGearAPI", { version = 2, Upgrade = function() return true end })
	T.eq((Tips.GearUp(91001)), true, "an older Gear, Mark the Route Step on: the arrow")
	GAME.settings.marks = false
	T.eq((Tips.GearUp(91001)), false, "and off: none")
	GAME.settings.marks = nil
	NS.Recipes[91001] = nil
	rawset(_G, "GloweyGearAPI", nil)
end)

return T.done()
