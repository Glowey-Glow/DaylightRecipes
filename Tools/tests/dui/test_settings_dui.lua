-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The settings of 2026-12-08 on Daylight UI's REAL options window: Auction House Cut (ahCut) and
-- Mark the Route Step (marks, now the route step's mark only: Glowey's Gear's arrow has its own
-- switch on Gear's page). Daylight UI's own registry finds nothing wrong with any row of Recipes'
-- page; each row is on the Recipes page, in its group, shown when the page opens; a pick in the
-- dropdown Daylight UI built is what Recipes reads.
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

local mod = D:GetModule("DaylightRecipes")
check("Recipes is registered with Daylight UI", mod ~= nil and mod.options ~= nil)
local problems, groupOf = {}, {}
for _, p in ipairs(mod and mod.options and mod.options.pages or {}) do
	for _, g in ipairs(p.groups) do
		for _, e in ipairs(D.Options.Validate(g.items, mod.defaults or {}, nil, "DaylightRecipes." .. p.id)) do
			problems[#problems + 1] = e
		end
		for _, item in ipairs(g.items) do
			if item.key then groupOf[item.key] = { page = p.id, group = g.label, item = item } end
		end
	end
end
check("Daylight UI's Options.Validate passes every row", #problems == 0, table.concat(problems, "; "))

local cut, marks = groupOf.ahCut, groupOf.marks
check("Auction House Cut: on the Recipes page, in Prices", cut and cut.page == "recipes" and cut.group == "Prices",
	cut and (cut.page .. " / " .. cut.group))
check("its two choices", cut and cut.item.values.faction == "5% (Faction)" and cut.item.values.neutral == "15% (Neutral)")
check("Mark the Route Step: on the Recipes page, in Help Around the Game",
	marks and marks.page == "recipes" and marks.group == "Help Around the Game" and marks.item.label == "Mark the Route Step")

-- Phase 2 of the Professionally Lost merge: the Gathering group (bag marks, the map loop, recorded spots).
for key, label in pairs({ bagMarks = "Mark Materials in Bags", mapLoop = "Gathering Loop on Map",
	recordFinds = "Record Gathering Spots", mapFinds = "Recorded Spots on Map" }) do
	local g = groupOf[key]
	check(label .. ": on the Recipes page, in Gathering", g and g.page == "recipes" and g.group == "Gathering"
		and g.item.label == label and g.item.type == "toggle", g and (g.page .. " / " .. g.group))
	check(label .. ": on by default", mod.defaults[key] == true and ns.Get(key) ~= false)
end
-- 5.2.0: Specialization Notes (Route, on), Route Pattern Vendors (Gathering, on), Loop on Minimap
-- (Gathering, off; grayed only while Gathering Loop on Map is off).
for key, w in pairs({ specNotes = { "Route", "Specialization Notes", true },
	zoneVendors = { "Gathering", "Route Pattern Vendors", true }, followLoop = { "Gathering", "Loop on Minimap", false } }) do
	local g = groupOf[key]
	check(w[2] .. ": on the Recipes page, in " .. w[1], g and g.page == "recipes" and g.group == w[1]
		and g.item.label == w[2] and g.item.type == "toggle" and g.item.hidden == nil, g and (g.page .. " / " .. g.group))
	check(w[2] .. ": default " .. tostring(w[3]), mod.defaults[key] == w[3] and (ns.Get(key) ~= false) == w[3])
end
local fl = groupOf.followLoop
check("Loop on Minimap: not grayed with the map loop on", fl and fl.item.disabled(function(k) return ns.Get(k) end) == false)
local gm2
for _, p in ipairs(mod.options.pages) do
	for _, g in ipairs(p.groups) do
		for _, item in ipairs(g.items) do if item.label == "GatherMate2 Spots" then gm2 = item end end
	end
end
check("GatherMate2 Spots: an Import button, hidden without GatherMate2", gm2 and gm2.type == "button"
	and gm2.text == "Import" and gm2.hidden() == true)

-- 2026-12-09 (owner item 4, W2): Window Placement (Snap, the default; Floating) and Window
-- Position's Reset, in Profession Window right after Window Height, grayed only without the Recipes
-- Window.
local wp = groupOf.winPlace
local profRows, after = {}, nil
for _, p in ipairs(mod.options.pages) do
	for _, g in ipairs(p.groups) do
		if p.id == "recipes" and g.label == "Profession Window" then
			for i, item in ipairs(g.items) do
				profRows[#profRows + 1] = item.key or item.label
				if item.key == "winHeight" then after = g.items[i + 1] and (g.items[i + 1].key or g.items[i + 1].label) end
			end
		end
	end
end
local resetRow
for _, p in ipairs(mod.options.pages) do
	for _, g in ipairs(p.groups) do
		for _, item in ipairs(g.items) do if item.label == "Window Position" then resetRow = item end end
	end
end
check("Window Placement: on the Recipes page, in Profession Window, after Window Height",
	wp and wp.page == "recipes" and wp.group == "Profession Window" and wp.item.label == "Window Placement"
	and wp.item.type == "dropdown" and after == "winPlace", table.concat(profRows, ","))
check("its choices: Snap and Floating, in that order", wp and wp.item.values.snap == "Snap" and wp.item.values.float == "Floating"
	and wp.item.order[1] == "snap" and wp.item.order[2] == "float")
check("Snap by default", mod.defaults.winPlace == "snap" and ns.Get("winPlace") == "snap" and ns.Window.Floating() == false)
local getW = function(k) if k == "window" then return "recipes" end return ns.Get(k) end
local getG = function(k) if k == "window" then return "game" end return ns.Get(k) end
check("not grayed with the Recipes Window, grayed with another", wp and wp.item.disabled(getW) == false and wp.item.disabled(getG) == true)
check("its description fits one line (70)", wp and #wp.item.desc <= 70, wp and #wp.item.desc)
check("Window Position: a Reset button right after it", resetRow and resetRow.type == "button" and resetRow.text == "Reset"
	and (function() for i, k in ipairs(profRows) do if k == "winPlace" then return profRows[i + 1] == "Window Position" end end end)()
	and type(resetRow.func) == "function" and resetRow.disabled(getW) == false
	and resetRow.disabled(getG) == true and resetRow.hidden == nil)

local ok, err = pcall(P.Show, "DaylightRecipes.recipes")
Advance(1)
check("the Recipes page opens", ok and P.IsShown() == true, tostring(err) .. " " .. tostring(P.Current()))
local pf = P.PageFrame and P.PageFrame()
for _, key in ipairs({ "ahCut", "marks", "bagMarks", "mapLoop", "recordFinds", "mapFinds", "specNotes", "zoneVendors", "followLoop", "winPlace" }) do
	local card, row
	if pf and pf.Find then card, row = pf.Find(key) end
	check(key .. ": a row Daylight UI built, shown", type(row) == "table" and card:IsVisible() == true
		and (not row.IsVisible or row:IsVisible() == true), tostring(row))
	-- (The words on it, as drawn.)
	local label = row and row.item and row.item.label
	local want = ({ ahCut = "Auction House Cut", marks = "Mark the Route Step", bagMarks = "Mark Materials in Bags",
		mapLoop = "Gathering Loop on Map", recordFinds = "Record Gathering Spots",
		mapFinds = "Recorded Spots on Map", specNotes = "Specialization Notes", zoneVendors = "Route Pattern Vendors",
		followLoop = "Loop on Minimap", winPlace = "Window Placement" })[key]
	check(key .. ": labeled " .. tostring(label), label == want)
end
do
	local card, row
	if pf and pf.Find then card, row = pf.Find("winReset") end
	check("Window Position: a row Daylight UI built, shown (found by its alsoKeys)", type(row) == "table" and card and card:IsVisible() == true
		and (not row.IsVisible or row:IsVisible() == true), tostring(row))
end
D:Set("DaylightRecipes", "winPlace", "float")
Advance(0.5)
check("picked Floating: Recipes reads it", ns.Get("winPlace") == "float" and ns.Window.Floating() == true)
D:Set("DaylightRecipes", "winPlace", "snap")
Advance(0.5)
check("back on Snap", ns.Window.Floating() == false)
check("Auction House Cut reads Faction (5%) by default", ns.Get("ahCut") == "faction" and ns.Calc.Cut() == 0.05,
	tostring(ns.Get("ahCut")))
D:Set("DaylightRecipes", "ahCut", "neutral")
Advance(0.5)
check("picked Neutral: Recipes reads 15%", ns.Get("ahCut") == "neutral" and ns.Calc.Cut() == 0.15
	and ns.Calc.CutPercent() == 15, tostring(ns.Get("ahCut")))
check("and Profit is told 15% (API.AHCut)", _G.DaylightRecipes.API.AHCut() == 0.15)
D:Set("DaylightRecipes", "ahCut", "faction")
Advance(0.5)
check("back on Faction: 5%", ns.Calc.Cut() == 0.05)
D:Set("DaylightRecipes", "marks", false)
Advance(0.5)
check("Mark the Route Step off: API.RouteMarks says so (Gear carries it once)", _G.DaylightRecipes.API.RouteMarks() == false)
D:Set("DaylightRecipes", "marks", true)
if P.IsShown() then P.Toggle() end

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #errs, table.concat(errs, "\n--\n"))
