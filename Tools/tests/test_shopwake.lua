-- What wakes a shop strip (Shop.lua, "WHEN A STRIP LOOKS AGAIN"): Daylight UI's windows and the
-- game's are hooked by their scripts only, never by method (DaylightUI/API.md); Glowey's own frames
-- and DaylightMogul's by method as before; a drag's end is heard as GLOBAL_MOUSE_UP, registered only
-- while a strip shows and dropped once none does (no listening while idle). Checked against Daylight
-- UI 2.5.4's real Auction House window in the validation run of 2026-11-30; here on the mocked game.
-- luacheck: globals GAME NS DaylightUI DaylightRecipesDB AuctionHouseFrame DaylightUIAuctionHouse hooksecurefunc C_AddOns EVENTS
-- luacheck: read globals T Fire NewObj
local Shop = NS.Shop

C_AddOns.GetAddOnMetadata = function(addon, field)
	if addon == "DaylightUI" and field == "Version" then return "2.5.4" end
end

-- ---- method hooks: ours and DaylightMogul's only ----------------------------------------------
local hooked = {}
local realHook = hooksecurefunc
hooksecurefunc = function(f, method) hooked[#hooked + 1] = tostring(f:GetName()) .. ":" .. method end
local function named(name)
	local f = NewObj("Frame", name)
	rawset(f, "GetName", function() return name end)
	return f
end
T.case("Daylight UI's and the game's windows: scripts only; ours: by method", function()
	hooked = {}
	local dui, game, gear = named("DaylightUIAuctionHouseX"), named("AuctionHouseFrameX"), named("GloweyGearWindowX")
	Shop.WatchHost(dui)
	Shop.WatchHost(game)
	T.eq(#hooked, 0, "no method hooks on Daylight UI's or the game's frames")
	T.ok(dui.scripts.OnShow ~= nil and dui.scripts.OnHide ~= nil and dui.scripts.OnSizeChanged ~= nil
		and dui.scripts.OnMouseDown ~= nil, "their scripts hooked")
	-- (Glowey's Gear's window: GloweyLib's Dock says when it docks or goes, 2026-12-08. No hook.)
	Shop.WatchHost(gear)
	T.eq(#hooked, 0, "Glowey's Gear's window is not hooked by method any more")
	Shop.WatchHost(named("DaylightMogulMainX"))
	T.eq(#hooked, 8, "DaylightMogul's window still is, as before")
	T.ok(EVENTS.UI_SCALE_CHANGED ~= nil and EVENTS.DISPLAY_SIZE_CHANGED ~= nil, "the UI scale events heard")
end)
hooksecurefunc = realHook

-- ---- GLOBAL_MOUSE_UP only while a strip is up -------------------------------------------------
AuctionHouseFrame = NewObj("Frame", "AuctionHouseFrame")
AuctionHouseFrame.w, AuctionHouseFrame.h = 800, 538
AuctionHouseFrame.SearchBar = { SearchBox = NewObj("EditBox") }
DaylightUI = { GetModule = function() return nil end }
local function listeners()
	local out = {}
	for f in pairs(EVENTS.GLOBAL_MOUSE_UP or {}) do out[#out + 1] = f end
	return out
end
T.case("GLOBAL_MOUSE_UP: heard while the strip shows, dropped when it hides, again at the next", function()
	GAME.queue, GAME.bags = { [2320] = 5 }, {}
	DaylightRecipesDB = { shop = { auction = true } }
	AuctionHouseFrame.shown = true
	T.eq(#listeners(), 0, "nothing listens before a strip shows")
	GAME.ahOpen = true
	Fire("AUCTION_HOUSE_SHOW")
	T.run(2)
	local s = _G.DaylightRecipesAHStrip
	T.ok(s and s:IsShown(), "the strip is up")
	local l = listeners()
	T.eq(#l, 1, "one frame listens for the mouse button let go")
	-- (The mocks' UnregisterEvent is a no-op for test_login's sake: a real one on this frame.)
	local f = l[1]
	rawset(f, "UnregisterEvent", function(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end)
	-- a mouse-up looks at the strip again (its Check)
	local looks = 0
	local check = s.Check
	s.Check = function(self) looks = looks + 1 return check(self) end
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	T.run(1)
	T.ok(looks > 0, "a mouse-up looks at the strip again")
	s.Check = check
	GAME.ahOpen = false
	Fire("AUCTION_HOUSE_CLOSED")
	T.run(2)
	T.ok(not s:IsShown(), "the strip is gone")
	T.eq(#listeners(), 0, "and nothing listens for the mouse any more")
	GAME.ahOpen = true
	Fire("AUCTION_HOUSE_SHOW")
	T.run(2)
	T.ok(s:IsShown(), "up again")
	T.eq(#listeners(), 1, "listening again")
	GAME.ahOpen = false
	Fire("AUCTION_HOUSE_CLOSED")
	T.run(2)
end)

return T.done()
