-- Our full Auction House scan (Prices.lua) shares the house: it isn't offered while another addon
-- holds it (Glowey's Gear's sweep, AHDB's flag set by someone else) and the scan row names who;
-- it stops paging the moment someone else's browse replaces ours (C#19: the list shrinks, our
-- pages only add) or someone else claims the house; a finished scan is said with its time.
-- On the real Calc.lua, Store.lua, Prices.lua and GloweyLib's AH.lua (mocks_prices.lua).
-- luacheck: globals AuctionDB
-- luacheck: read globals T GAME ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local RECIPES = { [100] = { 197, { 1, 10, 20, 30 }, { 2589, 2, 2592, 1 }, { 2996, 1 } } }
local function row(id, p) return { itemKey = { itemID = id }, minPrice = p, totalQuantity = 5 } end

T.case("not offered while Glowey's Gear sweeps, and the row says so", function()
	local w = PW.World({ recipes = RECIPES })
	local P = w.Prices
	local state, text = P.ScanState()
	T.eq(state, "off", "the Auction House shut, no prices yet: nothing to start")
	T.eq(text, "No Auction House prices yet: scan from here at the Auction House, or browse it.", "what to do")
	w.Fire("AUCTION_HOUSE_SHOW")
	state, text = P.ScanState()
	T.eq(state, "ready", "open: ready")
	T.eq(text, "Scan Auction House Prices", "the row's words")
	T.ok(P.CanScan(), "offered")
	w.ns.AH.Claim("GloweyGear", true)
	T.ok(not P.CanScan(), "Glowey's Gear sweeping: not offered")
	state, text = P.ScanState()
	T.eq(state, "busy", "busy")
	T.eq(text, "Glowey's Gear is using the Auction House.", "named")
	w.ns.AH.Claim("GloweyGear", false)
	T.ok(P.CanScan(), "offered again once it's done")
	-- Our own price check holds a claim too: it's ours, not someone else's.
	w.ns.AH.Claim("DaylightRecipes:check", true)
	T.eq(P.Holder(), nil, "our own claim names nobody")
	w.ns.AH.Claim("DaylightRecipes:check", false)
	-- AHDB's flag set by another addon.
	AuctionDB = { LastPrice = function() end, ahBusy = true }
	T.eq(P.Holder(), "Auction House DataBase", "AHDB's flag, not ours: named")
	T.ok(not P.CanScan(), "not offered")
	AuctionDB = nil
end)

T.case("someone else's browse replaces ours: the scan stops paging", function()
	local w = PW.World({ recipes = RECIPES })
	local P = w.Prices
	w.Fire("AUCTION_HOUSE_SHOW")
	PW.asked, PW.full = 0, false
	P.Scan()
	T.ok(P.Scanning(), "scanning")
	T.eq((P.ScanState()), "scanning", "the row says so")
	PW.browse = { row(2589, 100), row(2592, 200), row(2996, 300) }
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	T.run(0.2)
	T.eq(PW.asked, 1, "the next page asked for")
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { row(2589, 90) })
	T.run(0.2)
	T.eq(PW.asked, 2, "and the next")
	-- Another addon's browse: a list of one, shorter than the four our pages brought.
	PW.browse = { row(2589, 95) }
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	T.run(1)
	T.ok(not P.Scanning(), "our scan stopped")
	T.eq(PW.asked, 2, "no page of theirs asked for")
	T.eq(w.printed, "Another browse took the Auction House: prices read so far are kept.", "said in chat")
	w.Updates()
	T.eq(P.Get(2589), 90, "what was read is kept (the lowest of the visit)")
	T.eq(P.LastScan(), nil, "not a finished scan")
end)

T.case("someone else claims the house mid-scan: stopped, named", function()
	local w = PW.World({ recipes = RECIPES })
	local P = w.Prices
	w.Fire("AUCTION_HOUSE_SHOW")
	P.Scan()
	PW.browse = { row(2589, 100) }
	w.ns.AH.Claim("GloweyGear", true)
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	T.run(1)
	T.ok(not P.Scanning(), "stopped")
	T.eq(w.printed, "Glowey's Gear is using the Auction House: prices read so far are kept.", "who, in chat")
	w.ns.AH.Claim("GloweyGear", false)
end)

T.case("a scan that finishes: its time kept, the row says when", function()
	local w = PW.World({ recipes = RECIPES })
	local P = w.Prices
	w.Fire("AUCTION_HOUSE_SHOW")
	P.Scan()
	PW.browse, PW.full = { row(2589, 100) }, true
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	T.run(1)
	w.Updates()
	T.ok(not P.Scanning(), "done")
	T.eq(P.LastScan(), GAME.clock, "its time")
	w.Fire("AUCTION_HOUSE_CLOSED")
	local state, text = P.ScanState()
	T.eq(state, "done", "shut: done")
	T.eq(text, "Auction House prices from your scan 0 s ago.", "the row's words")
	PW.full = false
end)

return T.done()
