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
-- 2026-12-09 (R3, owner decisions D1/D17): Price Basis, in Prices, three choices, Median by default.
local basis = groupOf.priceBasis
check("Price Basis: on the Recipes page, in Prices", basis and basis.page == "recipes" and basis.group == "Prices"
	and basis.item.type == "dropdown", basis and (basis.page .. " / " .. basis.group))
check("its three choices", basis and basis.item.values.median == "Median" and basis.item.values.lowest == "Lowest Posting"
	and basis.item.values.average == "7-Day Average")
check("Median by default", mod.defaults.priceBasis == "median" and ns.Calc.BasisKey() == "median")
check("its description fits one line", basis and #basis.item.desc <= 70, basis and #basis.item.desc)
check("Mark the Route Step: on the Recipes page, in Help Around the Game",
	marks and marks.page == "recipes" and marks.group == "Help Around the Game" and marks.item.label == "Mark the Route Step")

-- Phase 2 of the Professionally Lost merge: the Gathering group (bag marks, recording, vendor alerts).
-- (Record Gathering Spots merged into Recorded Spots, 9c: checked below.)
for key, label in pairs({ bagMarks = "Mark Materials in Bags", zoneVendors = "Pattern Vendor Alerts" }) do
	local g = groupOf[key]
	check(label .. ": on the Recipes page, in Gathering", g and g.page == "recipes" and g.group == "Gathering"
		and g.item.label == label and g.item.type == "toggle", g and (g.page .. " / " .. g.group))
	check(label .. ": on by default", mod.defaults[key] == true and ns.Get(key) ~= false)
end
check("Specialization Notes: in Route, on", groupOf.specNotes and groupOf.specNotes.group == "Route"
	and mod.defaults.specNotes == true)
-- 2026-12-09 (owner item 5, M5): a "Map" group right after Gathering: Draw on Maps (the master
-- switch), then one switch per layer, grayed while Draw on Maps is off; Loop on Minimap last, grayed
-- while Draw on Maps or Gathering Loop is off.
-- 2026-12-16 (routes redesign 9c, owner-approved): Loop in Accent Color + Loop Color are one Loop
-- Color row (get/set, the accent until a color is picked; Use Accent Color, a button only without
-- Daylight UI, follows it), and Recorded Spots moved to Gathering as the one record-and-show switch.
local MAP_ROWS = { { "mapDraw", "Draw on Maps", true }, { "mapLoop", "Gathering Loop", true },
	{ "loopColor", "Loop Color", nil, "color" }, { "useAccent", "Use Accent Color", nil, "button" },
	{ "mapGrind", "Skinning Grind Spots", true },
	{ "mapVendors", "Pattern Vendor Pins", true }, { "mapButton", "Loop Button", true },
	{ "followLoop", "Loop on Minimap", false } }
local groupNames, mapItems = {}, nil
for _, p in ipairs(mod.options.pages) do
	if p.id == "recipes" then
		for _, g in ipairs(p.groups) do
			groupNames[#groupNames + 1] = g.label
			if g.label == "Map" then mapItems = g.items end
		end
	end
end
local gatherAt
for i, n in ipairs(groupNames) do if n == "Gathering" then gatherAt = i end end
check("Map: a group right after Gathering", gatherAt and groupNames[gatherAt + 1] == "Map", table.concat(groupNames, ","))
local onGet = function(k) return ns.Get(k) end
local drawOff = function(k) if k == "mapDraw" then return false end return ns.Get(k) end
local loopOff = function(k) if k == "mapLoop" then return false end return ns.Get(k) end
for i, w in ipairs(MAP_ROWS) do
	local item = mapItems and mapItems[i]
	local kind = w[4] or "toggle"
	local merged = w[1] == "loopColor" or w[1] == "useAccent"
	check(w[2] .. ": row " .. i .. " of Map, a " .. kind, item and (merged and item.key == nil or item.key == w[1])
		and item.label == w[2] and item.type == kind and (w[1] == "useAccent" or item.hidden == nil), item and item.key)
	if kind == "toggle" then
		check(w[2] .. ": default " .. tostring(w[3]), mod.defaults[w[1]] == w[3] and (ns.Get(w[1]) ~= false) == w[3])
	end
	if w[1] ~= "useAccent" then
		check(w[2] .. ": description fits one line (70)", item and type(item.desc) == "string" and #item.desc <= 70,
			item and item.desc and #item.desc)
	end
	if w[1] == "loopColor" then
		check("Loop Color: grayed only while Draw on Maps or Gathering Loop is off", item and item.disabled
			and item.disabled(onGet) == false and item.disabled(drawOff) == true and item.disabled(loopOff) == true)
		check("Loop Color: found by both old keys", item and item.alsoKeys and item.alsoKeys[1] == "loopAccent"
			and item.alsoKeys[2] == "loopColor")
		local c = mod.defaults.loopColor
		check("Loop Color: both old keys keep their defaults", mod.defaults.loopAccent == true and type(c) == "table"
			and type(c[1]) == "number" and type(c[3]) == "number")
		check("Loop Color: the accent by default (not set)", item and item.isSet() == false)
	elseif w[1] == "useAccent" then
		local own = function(k) if k == "loopAccent" then return false end return ns.Get(k) end
		check("Use Accent Color: hidden with Daylight UI", item and item.hidden(onGet) == true and item.hidden(own) == true)
		-- (Without Daylight UI (Host.lua's options: no reset arrow on a row) it is the way back to the
		-- accent, shown only while a color of its own is picked.)
		local was = ns.standalone
		ns.standalone = true
		check("Use Accent Color: without Daylight UI, shown only while a color is picked", item
			and item.hidden(own) == false and item.hidden(onGet) == true)
		ns.standalone = was

	elseif i > 1 then
		check(w[2] .. ": grayed while Draw on Maps is off, not while on", item and item.disabled
			and item.disabled(drawOff) == true and item.disabled(onGet) == false)
	else
		check("Draw on Maps: never grayed", item and item.disabled == nil)
	end
end
-- Recorded Spots: one switch in Gathering for recording and the map pins, found by both old keys.
local spots
for _, p in ipairs(mod.options.pages) do
	for _, g in ipairs(p.groups) do
		for _, item in ipairs(g.items) do
			if item.label == "Recorded Spots" then spots = { page = p.id, group = g.label, item = item } end
		end
	end
end
check("Recorded Spots: on the Recipes page, in Gathering, a toggle", spots and spots.page == "recipes"
	and spots.group == "Gathering" and spots.item.type == "toggle", spots and (spots.page .. " / " .. spots.group))
check("Recorded Spots: found by recordFinds and mapFinds", spots and spots.item.alsoKeys
	and spots.item.alsoKeys[1] == "recordFinds" and spots.item.alsoKeys[2] == "mapFinds")
check("Recorded Spots: on by default, both old keys kept", spots and spots.item.get() == true
	and mod.defaults.recordFinds == true and mod.defaults.mapFinds == true and spots.item.default() == true)
check("Recorded Spots: description fits one line (70)", spots and #spots.item.desc <= 70)
local fl = groupOf.followLoop
check("Loop on Minimap: grayed while Gathering Loop is off", fl and fl.item.disabled(loopOff) == true)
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
for _, key in ipairs({ "ahCut", "priceBasis", "marks", "bagMarks", "mapLoop", "recordFinds", "mapFinds", "loopAccent", "loopColor",
	"specNotes", "zoneVendors", "followLoop", "winPlace",
	"mapDraw", "mapGrind", "mapVendors", "mapButton" }) do
	local card, row
	if pf and pf.Find then card, row = pf.Find(key) end
	check(key .. ": a row Daylight UI built, shown", type(row) == "table" and card:IsVisible() == true
		and (not row.IsVisible or row:IsVisible() == true), tostring(row))
	-- (The words on it, as drawn.)
	local label = row and row.item and row.item.label
	local want = ({ ahCut = "Auction House Cut", priceBasis = "Price Basis", marks = "Mark the Route Step", bagMarks = "Mark Materials in Bags",
		mapLoop = "Gathering Loop", recordFinds = "Recorded Spots", loopAccent = "Loop Color", loopColor = "Loop Color",
		mapFinds = "Recorded Spots", specNotes = "Specialization Notes", zoneVendors = "Pattern Vendor Alerts",
		followLoop = "Loop on Minimap", winPlace = "Window Placement", mapDraw = "Draw on Maps",
		mapGrind = "Skinning Grind Spots", mapVendors = "Pattern Vendor Pins", mapButton = "Loop Button" })[key]
	check(key .. ": labeled " .. tostring(label), label == want)
end
do
	local card, row
	if pf and pf.Find then card, row = pf.Find("winReset") end
	check("Window Position: a row Daylight UI built, shown (found by its alsoKeys)", type(row) == "table" and card and card:IsVisible() == true
		and (not row.IsVisible or row:IsVisible() == true), tostring(row))
end
-- (9c: the merged rows on Daylight UI's real options: a pick, its reset, the switch.)
do
	local page = D.Options.GetPage("DaylightRecipes.recipes")
	local crow, srow
	if pf and pf.Find then
		crow = select(2, pf.Find("loopColor"))
		srow = select(2, pf.Find("mapFinds"))
	end
	local item = crow and crow.item
	check("Loop Color: Daylight UI calls it the default (no reset arrow) while on the accent",
		page and item and D.Options.IsDefault(page, item) == true)
	if page and item then
		D.Options.Set(page, item, { 0.2, 0.4, 0.6 })
		Advance(0.5)
	end
	local c = ns.Get("loopColor")
	check("a color picked: saved in loopColor, loopAccent off", ns.Get("loopAccent") == false and type(c) == "table"
		and math.abs((c[1] or 0) - 0.2) < 1e-6 and math.abs((c[3] or 0) - 0.6) < 1e-6)
	local r, g, b = ns.GatherMap.LineColor()
	check("the loop's line is drawn in it", math.abs(r - 0.2) < 1e-6 and math.abs(g - 0.4) < 1e-6 and math.abs(b - 0.6) < 1e-6)
	check("its row shows it", item and math.abs(item.get()[2] - 0.4) < 1e-6)
	check("Daylight UI offers its reset", page and item and D.Options.IsDefault(page, item) == false)
	if page and item then
		D.Options.ResetItem(page, item)
		Advance(0.5)
	end
	check("reset: back on the accent (loopAccent on)", ns.Get("loopAccent") ~= false and item and item.isSet() == false)
	local spotsItem = srow and srow.item
	if page and spotsItem then
		D.Options.Set(page, spotsItem, false)
		Advance(0.5)
	end
	check("Recorded Spots off: neither recorded nor pinned", ns.Get("recordFinds") == false and ns.Get("mapFinds") == false
		and ns.GatherFinds.On() == false)
	if page and spotsItem then
		D.Options.Set(page, spotsItem, true)
		Advance(0.5)
	end
	check("on again: both", ns.Get("recordFinds") == true and ns.Get("mapFinds") == true and ns.GatherFinds.On() == true)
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
D:Set("DaylightRecipes", "priceBasis", "lowest")
Advance(0.5)
check("picked Lowest Posting: Recipes reads it", ns.Calc.BasisKey() == "lowest"
	and _G.DaylightRecipes.API.Basis() == "lowest", tostring(ns.Get("priceBasis")))
D:Set("DaylightRecipes", "priceBasis", "median")
Advance(0.5)
check("back on Median", ns.Calc.BasisKey() == "median")
D:Set("DaylightRecipes", "marks", false)
Advance(0.5)
check("Mark the Route Step off: API.RouteMarks says so (Gear carries it once)", _G.DaylightRecipes.API.RouteMarks() == false)
D:Set("DaylightRecipes", "marks", true)
if P.IsShown() then P.Toggle() end

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #errs, table.concat(errs, "\n--\n"))
