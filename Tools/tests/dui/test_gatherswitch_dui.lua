-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- Gather It Yourself (routeGather) on Daylight UI's REAL options window, both ways round (players'
-- report 2026-12-18: "on is off"): its switch there, the route page's own switch row, and what the
-- route reads (Can.Gather's "setting" answer) always agree, after a press in either place.
Login()
Advance(3)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
Advance(0.5)
local D = DaylightUI
local P = D.OptionsPanel
local ns = NSOF.DaylightRecipes
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	out[#out + 1] = (ok and "ok   " or "FAIL ") .. tag .. (detail and ("  [" .. tostring(detail) .. "]") or "")
	if not ok then fails[#fails + 1] = tag end
end

-- The route page's switch rows, as RoutePage.Switches draws them (a Doc stand-in: rows only).
local function RouteRow()
	local rows = {}
	local d = { Gap = function() end, Row = function(_, r) rows[#rows + 1] = r end }
	ns.RoutePage.Switches(d, 197)
	for _, r in ipairs(rows) do if r.left == "Gather It Yourself" then return r end end
end
-- What the route reads: the setting answer Can.Gather gives (why = "setting" only while off).
local function RouteReadsOn()
	return ns.Get("routeGather") == true
end

local ok, err = pcall(P.Show, "DaylightRecipes.recipes")
Advance(1)
check("the Recipes page opens", ok and P.IsShown() == true, tostring(err))
local pf = P.PageFrame and P.PageFrame()
local _, row = pf.Find("routeGather")
local sw = row and row.control
check("Gather It Yourself: a switch Daylight UI built", sw ~= nil and row.item and row.item.label == "Gather It Yourself")

local function State(tag, want)
	Advance(0.5)
	-- (no forced redraw: what the player sees)
	_, row = pf.Find("routeGather")
	sw = row and row.control
	local r = RouteRow()
	check(tag .. ": saved " .. tostring(want), (D.API.GetSetting("DaylightRecipes", "routeGather") == true) == want,
		tostring(D.API.GetSetting("DaylightRecipes", "routeGather")))
	check(tag .. ": Recipes reads " .. tostring(want), RouteReadsOn() == want, tostring(ns.Get("routeGather")))
	check(tag .. ": Daylight UI's switch shows " .. (want and "on" or "off"), sw and (sw.on == true) == want, sw and tostring(sw.on))
	check(tag .. ": the route page's row says " .. (want and "On" or "Off"), r and r.right == (want and "On" or "Off"), r and r.right)
	return r
end

State("default", false)
sw:Click()
State("Daylight UI's switch pressed", true)
sw:Click()
local r = State("pressed again", false)
r.onClick()
r = State("the route page's row pressed", true)
r.onClick()
State("the route page's row pressed again", false)
-- (Both ways mixed: on from the route page, off from Daylight UI's switch.)
RouteRow().onClick()
State("on from the route page", true)
sw:Click()
State("off from Daylight UI's switch", false)
if P.IsShown() then P.Toggle() end

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #errs, table.concat(errs, "\n--\n"))
