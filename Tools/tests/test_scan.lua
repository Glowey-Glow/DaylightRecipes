-- Professionally Lost's scan tells its listeners of every step and of the Auction House opening
-- and closing. Since 3.4.1 its scanned prices are never used (Prices.lua), so its scan is not
-- listened to at all: whatever it does, and whatever an old profile's "Scanned Prices" switch says,
-- our prices are never thrown away for it and the window is never drawn again for it. Its guide's
-- step is still heard.
-- luacheck: globals GAME PRINTS ERRORS DaylightUI ProfLost ProfLostCharDB ProfLost_Open ProfLost_Panel DaylightRecipesDB
-- luacheck: read globals NS T Fire NewObj InstallProfLost
local ns = NS
local PL = ns.ProfLost

local CP = InstallProfLost({ prices = { [2589] = { 95, GAME.clock - 10 } }, scan = true })
GAME.settings.plPrices = true                 -- (an old profile's switch)
GAME.settings.plGuide, GAME.settings.plStep = true, true
GAME.scan.last = GAME.clock - 3600
local subscribed = 0
local onChange = CP.Scan.OnChange
CP.Scan.OnChange = function(fn)
	subscribed = subscribed + 1
	return onChange(fn)
end
T.snapshot()

local heard = {}
PL.OnChange(function(what) heard[#heard + 1] = what end)
PL.Listen()
PL.Listen()
T.eq(subscribed, 0, "its scan is never listened to")
local forgot = ns.Calc.version

-- A whole scan: it starts, steps, finishes.
GAME.scan.running = true
CP.Scan.notify()
for _ = 1, 40 do
	T.run(0.5)
	CP.Scan.notify()
end
GAME.scan.running = false
GAME.scan.last = GAME.clock
CP.Scan.notify()
T.run(5)
T.eq(#heard, 0, "nothing is heard of its scan")
T.eq(ns.Calc.version, forgot, "our prices are never thrown away for it")
T.eq(GAME.redraws or 0, 0, "and the window is not drawn again")

-- Its guide moving on is still heard, once.
CP:Emit("ProfLost_NEEDS")
CP:Emit("ProfLost_NEEDS")
T.run(5)
T.eq(#heard, 1, "its step: one change")
T.eq(heard[1], "step", "that its step moved")
T.noErrors("its scan and its step")
CP.Scan.OnChange = onChange
T.untouched("listening to it")

return T.done()
