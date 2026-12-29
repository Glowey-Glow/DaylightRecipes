-- The Missing tab over every profession, on the plugin's real data files (Data/Client.lua's 424
-- recipes the upstream data dropped among them), its real Calc.lua, Where.lua and Pages.lua, with
-- a character who knows nothing: every recipe listed has a name of its own, thresholds, a chance
-- and materials with item names in the data; and the compact window's pages for it (the list, and
-- the detail column's page for each recipe) draw without an error. Also what Data/Client.lua must
-- hold to: its recipes are in the plugin's tables, its threshold corrections are read by
-- Calc.Thresholds, a known-only recipe is not listed as missing, a nameless trainer record is no one.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI GetItemInfo UnitFactionGroup UnitLevel wipe bit GameTooltip
-- luacheck: read globals T EVENTS LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/DaylightRecipes_Data/Data/Client.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "DaylightRecipes_Data/Data/Client.lua not found")

function UnitFactionGroup() return "Alliance" end
function UnitLevel() return 60 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
-- (The game knows no item by name here: an item's name must come from the plugin's own data.)
function GetItemInfo() return nil end
C_TradeSkillUI = {
	GetAllRecipeIDs = function() return {} end,
	GetRecipeInfo = function() return { learned = false, canSkillUp = false, numSkillUps = 0 } end,
}

local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
GameTooltip = Any

local ns = { ok = true, state = {} }
local S = ns.state
local function load(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
-- (DataLink.lua: no data addon's global here, so it links nothing; the data files load below.)
load("DataLink.lua")
-- The data files in the order the data addon's .toc (DaylightRecipes_Data) loads them (run.py has checked the files under test against it; these
-- are read from the .toc here, so a data file added to it is loaded, and one dropped from it is not).
local toc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_Data.toc", "r"))
local dataFiles = {}
for line in toc:lines() do
	local name = line:gsub("\r", ""):match("^Data[\\/](.+%.lua)$")
	if name then dataFiles[#dataFiles + 1] = name end
end
toc:close()
local hasClient = false
for _, name in ipairs(dataFiles) do
	if name == "Client.lua" then hasClient = true end
	load("DaylightRecipes_Data/Data/" .. name)
end
T.ok(hasClient, "Data\\Client.lua is in the data addon's .toc")
T.ok(#dataFiles >= 7, "with the other six data files")
-- And the gathering addon's (DaylightRecipes_GatherData, inside the data addon's folder), as its .toc
-- loads them.
local gatherFiles = {}
local gtoc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_GatherData/DaylightRecipes_GatherData.toc", "r"))
for line in gtoc:lines() do
	local name = line:gsub("\r", ""):match("^([%w_]+%.lua)$")
	if name and name ~= "Export.lua" then
		gatherFiles[#gatherFiles + 1] = name
		load("DaylightRecipes_Data/DaylightRecipes_GatherData/" .. name)
	end
end
gtoc:close()
T.ok(#gatherFiles >= 1, "the gathering addon's data file")

ns.Get = function(key)
	if key == "useAH" or key == "talents" then return true end
	return nil
end
ns.Ask = function(name, ...)
	local fn = C_TradeSkillUI[name]
	if type(fn) ~= "function" then return nil end
	return fn(...)
end
ns.Faction = function() return "A" end
ns.SpellName = function(id) return ns.RecipeNames[id] end
ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
-- (Core.lua's: the game's name for an item. The game knows none here, so the data's own is used.)
ns.ItemNameOf = function() return nil end
ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
ns.Changed = function() end
ns.Print = function() end
ns.Store = {
	version = 0,
	Char = function() return { targets = {}, plans = {} } end,
	Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end,
	WhoKnows = function() return {} end,
	SeenVendor = function() return nil end,
	SaveKnown = function() end,
}
ns.Prices = { Mogul = function() return false end, Has = function() return true end, Get = function() return 100 end }
load("Floors.lua")
load("Calc.lua")
load("Zone.lua")
load("Ignore.lua")
load("Where.lua")
local Calc, Where = ns.Calc, ns.Where
Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end

-- Pages.lua, on a doc that keeps what was drawn.
ns.Doc = setmetatable({ Color = function() return 1, 1, 1 end, Hex = function() return "" end,
	ItemName = function(id) return ns.ItemNames and ns.ItemNames[id] or ("Item " .. id), "icon" end,
	ItemTip = function() return function() end end, SpellTip = function() return function() end end,
	Pct = function(v) return tostring(v) end,
	Ago = function() return "2 days ago" end, AgoLabel = function() return "2 Days Ago" end,
	RecipeName = function(id) return ns.RecipeNames[id] end }, { __index = function() return Any end })
ns.PinnedList = false   -- (Modules/PinnedList.lua isn't loaded here: without this the catch-all below says it is.)
ns.Sim = false   -- (no tour with the sample profession here: Modules/TourSample.lua)
setmetatable(ns, { __index = function() return Any end })
load("Pages.lua")
local Pages = ns.Pages
local function NewDoc()
	local d = { rows = {}, lines = {}, state = {}, waiting = {} }
	function d:Heading(t) self.lines[#self.lines + 1] = t end
	function d:Line(t) self.lines[#self.lines + 1] = t end
	function d:Row(o) self.rows[#self.rows + 1] = o end
	function d.Gap() end
	function d.Bar() return Any end
	function d.Buttons() end
	function d.Pickers() end
	return d
end

local LINES = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [185] = "Cooking", [186] = "Mining",
	[197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [129] = "First Aid", [40] = "Poisons" }

-- ---- the generated data carries every table the plugin reads ------------------------------------------
-- The Data files are generated (Tools/*.py) and regenerated when their sources update. A table one
-- of them stops writing would go unnoticed: every reader guards with "ns.X or {}", so its feature
-- just goes quiet (the Camping page, a source on the Missing tab). So: every table the plugin's
-- code reads from the data is named here, must be in the data, and must hold something; and the
-- code is read for the names, so one it starts reading has to be added here.
local READ = {
	-- Data/Recipes.lua
	"Recipes", "RecipeMeta", "RecipeNames", "ItemNames",
	-- Data/Sources.lua
	"Trainers", "AutomaticRecipes", "AutomaticQuests", "Sellers", "Drops", "OtherDrops", "QuestRewards",
	"VendorSellers", "RecipeVendorCosts", "RecipeItemBinding",
	-- Data/Client.lua
	"ClientRanges", "RecipeTools", "ToolItems", "RecipeFocus", "FocusNames",
	-- Data/Npcs.lua
	"Npcs", "Quests", "QuestMeta",
	-- Data/Polestar.lua
	"PolestarTeach", "PolestarRep", "PolestarSources", "PolestarNpcs", "PolestarNames", "FactionVendors",
	"CampTrainers", "Camping", "CampReagents",
	-- Data/Corrections.lua
	"CorrectionSources", "CorrectionNpcs", "CorrectionNames",
	-- Data/Disenchant.lua
	"DisenchantProfiles", "DisenchantExcluded", "DisenchantItems", "DisenchantRules",
	-- Data/GatherItems.lua
	"GatherItems",
	-- Data/VendorLimited.lua
	"VendorLimited", "VendorRestock",
	-- Data/Specs.lua
	"SpecTrainers",
	-- Data/NpcFactions.lua
	"NpcFactions",
	-- Data/EGLink.lua
	"QuestSides", "QuestGivers", "CostItems", "GatherEstimate", "VendorStock", "VendorUnlimited", "VendorStockFloor",
	"CostCurrencies", "VendorFaction", "FactionStart", "RepQuests", "CostItemDrops", "CostItemSpenders",
	-- Data/Banks.lua
	"Banks",
	-- Data/Shelves.lua
	"ShelfOrder", "ShelfCats", "ShelfSpells", "ShelfSpellCats",
	-- DaylightRecipes_GatherData/Gather.lua
	"GatherLoot", "GatherMobs", "GatherNodes", "GatherZones", "GatherTerritory", "GatherSides",
}
-- (Written empty by their generators today: nothing of the kind is in the sources.)
local MAY_BE_EMPTY = { OtherDrops = true }
T.case("the generated data carries every table the plugin reads", function()
	local listed = {}
	for _, name in ipairs(READ) do
		listed[name] = true
		local t = ns[name]
		T.ok(type(t) == "table", "ns." .. name .. " is in the data")
		if type(t) == "table" and not MAY_BE_EMPTY[name] then
			T.ok(next(t) ~= nil, "ns." .. name .. " holds something")
		end
	end
	-- The tables the data files write, and which of them the plugin's own files read.
	local written = {}
	local paths = {}
	for _, name in ipairs(dataFiles) do paths[#paths + 1] = { "DaylightRecipes_Data/Data/", name } end
	for _, name in ipairs(gatherFiles) do paths[#paths + 1] = { "DaylightRecipes_Data/DaylightRecipes_GatherData/", name } end
	for _, p in ipairs(paths) do
		local f = assert(io.open(ROOT .. "/" .. p[1] .. p[2], "rb"))
		for line in f:lines() do
			local t = line:match("^ns%.([%w_]+)%s*=")
			if t then written[t] = p[2] end
		end
		f:close()
	end
	local toc2 = assert(io.open(ROOT .. "/DaylightRecipes.toc", "r"))
	local files = 0
	for line in toc2:lines() do
		local file = line:gsub("\r", ""):match("^([%w_]+%.lua)$")
		if file then
			files = files + 1
			local f = assert(io.open(ROOT .. "/" .. file, "rb"))
			local src = f:read("*a")
			f:close()
			for t in src:gmatch("ns%.([%w_]+)") do
				if written[t] and not listed[t] then
					T.ok(false, file .. " reads ns." .. t .. " (Data/" .. written[t] .. "): name it in this test's READ list")
					listed[t] = true
				end
			end
		end
	end
	toc2:close()
	T.ok(files >= 25, "the plugin's files were read for the names: " .. files)
	for _, name in ipairs(READ) do
		T.ok(written[name] ~= nil, "ns." .. name .. " is written by a data file in the .toc")
	end
	-- And DataLink.lua takes every one of them from the data addon, and no other.
	local linked = {}
	for _, name in ipairs(ns.DATA_TABLES) do
		linked[name] = true
		T.ok(listed[name], "DataLink.lua's " .. name .. " is one the code reads (in READ)")
	end
	for _, name in ipairs(READ) do T.ok(linked[name], "DataLink.lua takes ns." .. name) end
	-- The shapes the Camping page and the menu read (Camp.lua, WindowMenu.lua).
	T.ok(#ns.Camping >= 30, "camping items for every profession: " .. #ns.Camping)
	local lines = {}
	for i, c in ipairs(ns.Camping) do
		T.ok(type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number" and type(c[4]) == "number"
			and (c[5] == false or type(c[5]) == "number"), "camping item " .. i .. ": { spell, line, skill, item, blueprint or false }")
		lines[c[2]] = true
	end
	for _, line in ipairs({ 129, 164, 165, 171, 185, 186, 197, 202, 333, 182, 393, 356 }) do
		T.ok(lines[line], "camping items for skill line " .. line)
	end
	T.ok(type(ns.PolestarNames.quest) == "table", "quest names (a gathering page's rank quest)")
end)

-- ---- Data/Client.lua ------------------------------------------------------------------------------
T.case("Data/Client.lua: its recipes are in the plugin's tables, its corrections in Calc.Thresholds", function()
	T.ok(type(ns.ClientRanges) == "table" and next(ns.ClientRanges) ~= nil, "the client's threshold corrections are loaded")
	-- A recipe the upstream data dropped: Runecloth Bandage (gray past 300).
	local runecloth
	for spell, name in pairs(ns.RecipeNames) do
		local data = ns.Recipes[spell]
		if name == "Runecloth Bandage" and data and data[1] == 129 then runecloth = spell end
	end
	T.ok(runecloth ~= nil, "Runecloth Bandage is a First Aid recipe again")
	local t = Calc.Thresholds(runecloth)
	T.ok(type(t) == "table" and t[4] > 300, "with thresholds, gray past 300")
	T.ok(#Calc.Materials(runecloth) > 0, "and materials")
	-- A correction: Coarse Grinding Stone gives points to 90, not 75 (2.8.0's changelog), now from
	-- the data, not from a list in Calc.lua.
	local stone
	for spell, name in pairs(ns.RecipeNames) do
		if name == "Coarse Grinding Stone" and ns.Recipes[spell] then stone = spell end
	end
	T.ok(stone ~= nil, "(Coarse Grinding Stone is in the data)")
	T.eq(Calc.Thresholds(stone)[4], 90, "Coarse Grinding Stone is gray from 90, by the client's ranges")
	T.ok(ns.ClientRanges[stone] ~= nil, "which is where that comes from")
	local n = 0
	for _ in pairs(ns.Recipes) do n = n + 1 end
	T.ok(n > 2000, "the recipes of both sources are one table (" .. n .. ")")
end)

-- ---- the Missing tab, every profession -------------------------------------------------------------
T.case("Missing: every recipe of every profession has a name, thresholds, a chance and named materials", function()
	local total, knownOnly = 0, 0
	for line, prof in pairs(LINES) do
		S.line, S.name, S.skill, S.max, S.linked = line, prof, 1, 300, false
		ns.Store.version = ns.Store.version + 1
		Where.Refresh()
		local list = Where.Missing("")
		T.ok(#list > 0, prof .. ": there are recipes to list")
		local seen = {}
		for _, e in ipairs(list) do
			total = total + 1
			local what = ("%s %d"):format(prof, e.spell)
			T.ok(not seen[e.spell], what .. ": listed once")
			seen[e.spell] = true
			T.ok(type(e.name) == "string" and e.name ~= "" and not e.name:find("^Recipe %d"), what .. ": a name of its own (" .. tostring(e.name) .. ")")
			local meta = ns.RecipeMeta[e.spell]
			T.ok(not (meta and meta.knownOnly), what .. ": not a known-only recipe")
			local t = Calc.Thresholds(e.spell)
			if not (meta and meta.thresholdsKnown == false) then
				T.ok(type(t) == "table" and type(t[2]) == "number" and type(t[4]) == "number", what .. ": thresholds")
				local chance, _, state = Calc.Chance(e.spell, math.max(1, (t[2] or 1) - 1), 0)
				T.ok(type(chance) == "number" and chance >= 0 and chance <= 1 and state ~= nil, what .. ": a chance")
			end
			for _, m in ipairs(Calc.Materials(e.spell)) do
				local name = ns.ItemNames[m[1]]
				T.ok(type(name) == "string" and name ~= "", ("%s (%s): material %d has an item name"):format(what, e.name, m[1]))
				T.ok(type(m[2]) == "number" and m[2] > 0, what .. ": and a count")
			end
			-- (Its sources, as the page draws them: every trainer or vendor named is someone.)
			for _, group in ipairs(e.groups or {}) do
				T.ok(type(group) == "table", what .. ": a source group")
			end
		end
		for spell, data in pairs(ns.Recipes) do
			local meta = ns.RecipeMeta[spell]
			if data[1] == line and meta and meta.knownOnly then
				knownOnly = knownOnly + 1
				T.ok(not seen[spell], ("%s %d: a known-only recipe is not listed as missing"):format(prof, spell))
			end
		end
	end
	T.ok(total > 1500, "recipes checked: " .. total)
	T.ok(knownOnly >= 0, "known-only recipes left out: " .. knownOnly)
end)

T.case("Missing: the compact window's list and its detail column draw for every recipe", function()
	local drawn = 0
	for line, prof in pairs(LINES) do
		S.line, S.name, S.skill, S.max, S.linked = line, prof, 1, 300, false
		ns.Store.version = ns.Store.version + 1
		Where.Refresh()
		local list = {}
		for i, e in ipairs(Where.Missing("")) do list[i] = { spell = e.spell, name = e.name } end
		-- The list, every page of it (it shows a page at a time, with "Show N More").
		local d = NewDoc()
		local ctx = { filter = "", redraw = function() end, detail = function() end }
		Pages.Missing(d, ctx)
		for _ = 1, 200 do
			local more = d.rows[#d.rows]
			if not (more and type(more.left) == "string" and more.left:find("Show", 1, true) and more.onClick) then break end
			more.onClick()
			d.rows, d.lines = {}, {}
			Pages.Missing(d, ctx)
		end
		local rows = {}
		for _, r in ipairs(d.rows) do rows[r.left] = (rows[r.left] or 0) + 1 end
		for _, e in ipairs(list) do
			T.ok(rows[e.name] ~= nil, ("%s: the list has a row for %s"):format(prof, e.name))
		end
		-- The detail column's page of each.
		for _, e in ipairs(list) do
			local page = NewDoc()
			local ok, err = pcall(Pages.MissingDetail, page, e.spell)
			T.ok(ok, ("%s: the detail page of %s draws (%s)"):format(prof, e.name, tostring(err)))
			T.eq(page.rows[1] and page.rows[1].left, e.name, prof .. ": headed by the recipe's name")
			drawn = drawn + 1
		end
		-- With the list's own rows opened (the pane's way: the sources under the row).
		d = NewDoc()
		d.state.open = {}
		for _, e in ipairs(list) do d.state.open[e.spell] = true end
		local ok, err = pcall(Pages.Missing, d, { filter = "", redraw = function() end })
		T.ok(ok, prof .. ": the list with every row opened draws (" .. tostring(err) .. ")")
	end
	T.ok(drawn > 1500, "detail pages drawn: " .. drawn)
end)

T.case("Missing: a recipe picked from Profit with no detail column is pinned open at the top", function()
	local line, prof = next(LINES)
	S.line, S.name, S.skill, S.max, S.linked = line, prof, 1, 300, false
	ns.Store.version = ns.Store.version + 1
	Where.Refresh()
	local all = Where.Missing("")
	local e = all[#all]   -- (the last: past the first page of the list)
	T.ok(e ~= nil, "a missing recipe to pick")
	local d = NewDoc()
	local redraws = 0
	-- (A search that hides it: the pin shows it all the same.)
	local ctx = { filter = "zzzz-nothing-matches", redraw = function() redraws = redraws + 1 end, pinSpell = e.spell }
	Pages.Missing(d, ctx)
	local first
	for _, r in ipairs(d.rows) do if type(r.left) == "string" and r.left ~= "" then first = r break end end
	T.eq(first and first.left, e.name, "the picked recipe is the first row")
	T.ok(first and first.marked == true, "marked as the pick")
	-- Its click lets it go.
	first.onClick()
	T.eq(ctx.pinSpell, nil, "a click on it unpins it"); T.eq(redraws, 1, "and redraws")
	-- With the detail column the pin is not drawn: the column shows it.
	d = NewDoc()
	Pages.Missing(d, { filter = "zzzz-nothing-matches", redraw = function() end, detail = function() end, pinSpell = e.spell })
	local pinned = false
	for _, r in ipairs(d.rows) do if r.left == e.name then pinned = true end end
	T.ok(not pinned, "with a detail column: no pin in the list")
	-- One on the list's first page, no search: drawn once, pinned at the top, not again below.
	local top = Where.Missing("")[1]
	d = NewDoc()
	Pages.Missing(d, { filter = "", redraw = function() end, pinSpell = top.spell })
	local seen = 0
	for _, r in ipairs(d.rows) do if r.left == top.name then seen = seen + 1 end end
	T.eq(seen, 1, "the pinned recipe shows once, not again in the list")
end)

T.case("Where: a trainer record with no name is no one; a source named twice shows once", function()
	T.eq((Where.Npc(-12345)), nil, "an id the data has no record of: no one, and no error")
	-- Every trainer the data names for a recipe is someone or no one, never an error.
	local asked = 0
	for _, list in pairs(ns.Trainers or {}) do
		for _, rec in ipairs(type(list) == "table" and list or {}) do
			local id = type(rec) == "table" and rec[1] or rec
			local ok, name = pcall(Where.Npc, id)
			T.ok(ok and (name == nil or (type(name) == "string" and name ~= "")), "trainer " .. tostring(id) .. ": a name or no one")
			asked = asked + 1
		end
	end
	T.ok(asked > 0, "trainer records asked: " .. asked)
	-- Sources: within one kind of a recipe's sources no one is named twice.
	for line, prof in pairs(LINES) do
		S.line, S.name, S.skill, S.max, S.linked = line, prof, 1, 300, false
		ns.Store.version = ns.Store.version + 1
		Where.Refresh()
		for _, e in ipairs(Where.Missing("")) do
			for _, group in ipairs(e.groups or {}) do
				local seen = {}
				for _, l in ipairs(group.lines or {}) do
					T.ok(type(l.name) == "string" and l.name ~= "", ("%s %s: a source line has a name (%s: %s, %s)"):format(prof, e.name, tostring(group.kind), type(l.name), tostring(group.title)))
					local place = type(l.place) == "table" and l.place or {}
					local key = table.concat({ l.name, tostring(l.note), tostring(place.mapID), tostring(place.zone),
						tostring(place.x), tostring(place.y) }, "|")
					-- (People: a trainer or a vendor at one place is one line, also when two of the data's
					-- sources name them. Quests and chests of one name can be several: not held to it.)
					if group.kind == "trainer" or group.kind == "vendor" then
						T.ok(not seen[key], ("%s %s, %s: %s shows once"):format(prof, e.name, tostring(group.title), key))
					end
					seen[key] = true
				end
			end
		end
	end
end)

-- Sold in This Zone: only the recipes a vendor in your zone sells (any spawn of a vendor of yours,
-- by its zone: a city's or a building's map counts as its zone's), on the real data.
T.case("Sold in This Zone: the Missing tab's filter, by the zone you're in", function()
	local TAILORING = 197
	S.line, S.name, S.skill, S.max, S.linked = TAILORING, "Tailoring", 1, 300, false
	ns.Store.version = ns.Store.version + 1
	Where.Refresh()
	-- A missing Tailoring recipe one of your vendors sells, and the zone that vendor stands in.
	local pick, zone
	for _, e in ipairs(Where.Missing("")) do
		for _, g in ipairs(e.groups) do
			if g.kind == "vendor" and not pick then
				for _, id in ipairs(g.ids or {}) do
					local rec = (ns.CorrectionNpcs and ns.CorrectionNpcs[id]) or ns.Npcs[id]
					for i = 3, #(rec or {}) do
						if not pick and type(rec[i]) == "table" and rec[i][2] then pick, zone = e, rec[i][2] end
					end
				end
			end
		end
	end
	T.ok(pick ~= nil, "(a Tailoring recipe sold by a vendor the data places)")
	local CHILD = 999001   -- a building's own map inside that zone
	local was = { Get = ns.Get, C_Map = rawget(_G, "C_Map") }
	rawset(_G, "C_Map", { GetBestMapForUnit = function() return CHILD end,
		GetMapInfo = function(id)
			if id == CHILD then return { name = "Inn", mapType = 5, parentMapID = zone } end
			return { name = "Zone " .. id, mapType = 3, parentMapID = 1 }
		end })
	local all = #Where.Missing("")
	ns.Get = function(key)
		if key == "soldHere" then return true end
		return was.Get(key)
	end
	-- (The zone is read when asked, after a zone change: the game's ZONE_CHANGED_NEW_AREA.)
	for _, frame in ipairs(rawget(_G, "ALL") or {}) do
		local fn = frame.scripts and frame.scripts.OnEvent
		if fn and rawget(_G, "EVENTS") and EVENTS.ZONE_CHANGED_NEW_AREA and EVENTS.ZONE_CHANGED_NEW_AREA[frame] then fn(frame, "ZONE_CHANGED_NEW_AREA") end
	end
	T.eq(Where.HereZone(), zone, "in a building: its zone")
	local here = Where.Missing("")
	T.ok(#here > 0 and #here < all, ("fewer: %d of %d"):format(#here, all))
	local found = false
	for _, e in ipairs(here) do
		if e.spell == pick.spell then found = true end
		T.ok(Where.SoldHere(e), e.name .. ": sold here")
	end
	T.ok(found, "the recipe its vendor there sells is listed")
	ns.Get = was.Get
	rawset(_G, "C_Map", was.C_Map)
	T.eq(#Where.Missing(""), all, "off: every one again")
end)

T.case("Ignore Camping Crafts: the Missing tab leaves them out and says how many", function()
	local all = #Where.Missing("")
	local get = ns.Get
	ns.Get = function(key)
		if key == "ignoreCamping" then return true end
		return get(key)
	end
	local list, ignored = Where.Missing("")
	T.ok(ignored > 0, "some left out: " .. ignored)
	T.eq(#list + ignored, all, "and only those")
	for _, e in ipairs(list) do T.ok(not ns.Ignore.CampCraft(e.spell), e.name .. ": not a camping craft") end
	local d = NewDoc()
	Pages.Missing(d, "")
	local said = false
	for _, t in ipairs(d.lines) do said = said or (type(t) == "string" and t:find("Camping Craft", 1, true) ~= nil and t:find("Ignored", 1, true) ~= nil and t:find(tostring(ignored), 1, true) ~= nil) end
	T.ok(said, "said on the page")
	ns.Get = get
end)

-- (2026-12-21: an open route step's recipe that the tab's filters hide said "Pick a recipe." under it.)
T.case("a recipe's own page: shown whatever To Learn's filters hide; the list still filtered", function()
	S.line, S.name, S.skill, S.max, S.linked = 197, "Tailoring", 1, 300, false
	ns.Store.version = ns.Store.version + 1
	Where.Refresh()
	local all = {}
	for i, e in ipairs(Where.Missing("")) do all[i] = e end
	local get = ns.Get
	ns.Get = function(key)
		if key == "soldHere" or key == "learnableOnly" or key == "ignoreCamping" then return true end
		return get(key)
	end
	local listed, left = {}, 0
	for _, e in ipairs(Where.Missing("")) do listed[e.spell] = true left = left + 1 end
	T.ok(left < #all, ("(the list is filtered: %d of %d)"):format(left, #all))
	local hidden, camping = 0, 0
	for _, e in ipairs(all) do
		if not listed[e.spell] then
			hidden = hidden + 1
			if ns.Ignore.CampCraft(e.spell) then camping = camping + 1 end
			local d = NewDoc()
			Pages.MissingDetail(d, e.spell)
			T.eq(d.rows[1] and d.rows[1].left, e.name, e.name .. ": headed by its name")
			for _, t in ipairs(d.lines) do T.ok(t ~= "Pick a recipe.", e.name .. ": never Pick a recipe.") end
			local one = Where.MissingOne(e.spell)
			T.eq(one.reachable, (not e.required or e.required <= 1) and (not e.level or e.level <= 60), e.name .. ": what skill 1 allows")
		end
	end
	T.ok(hidden > 0, "hidden recipes drawn: " .. hidden)
	T.ok(camping > 0, "camping crafts among them: " .. camping)
	-- One of them picked from Profit with no detail column: pinned at the top all the same.
	local pinned
	for _, e in ipairs(all) do if not listed[e.spell] then pinned = e break end end
	local pd = NewDoc()
	Pages.Missing(pd, { filter = "", redraw = function() end, pinSpell = pinned.spell })
	local top
	for _, r in ipairs(pd.rows) do if type(r.left) == "string" and r.left ~= "" then top = r break end end
	T.eq(top and top.left, pinned.name, "a hidden recipe picked elsewhere: pinned at the top")
	T.eq(top and top.marked, true, "and marked")
	-- The skill moves: worked out again.
	local high
	for _, e in ipairs(all) do if not high and (e.required or 0) > 1 and e.required <= 300 and (e.level or 0) <= 60 then high = e end end
	T.eq(Where.MissingOne(high.spell).reachable, false, "skill 1: not yet")
	S.skill = 300
	T.eq(Where.MissingOne(high.spell).reachable, true, "skill 300: now")
	-- Nothing to show: nothing picked, no such recipe, someone else's recipes, no profession.
	local function Says(spell)
		local d = NewDoc()
		Pages.MissingDetail(d, spell)
		return d.lines[1]
	end
	T.eq(Says(nil), "Pick a recipe.", "nothing picked")
	T.eq(Says(-1), "Pick a recipe.", "no such recipe")
	S.linked = true
	T.eq(Says(high.spell), "Pick a recipe.", "a linked profession")
	S.linked, S.line = false, nil
	T.eq(Says(high.spell), "Pick a recipe.", "no profession")
	S.line = 197
	ns.Get = get
	T.eq(#Where.Missing(""), #all, "the filters off: every one listed again")
end)

-- (2026-12-21: a row said "Gather" and, under it, "buy 96". 2026-12-23: the place is said once, in the buy phrase.)
T.case("a material row whose word is Gather says Need n More, never Buy; one to buy names its place once", function()
	local get, count = ns.Get, ns.Store.Count
	local was = { Vendor = Calc.Vendor, AH = Calc.AH, Unit = Calc.Unit, Stale = Calc.Stale }
	local gather, mine = true, 19
	local answer
	ns.Can = { Gather = function() return { ok = true, how = "gather" } end, BuyInstead = function() return answer end }
	ns.Get = function(key) if key == "routeGather" then return gather end return get(key) end
	ns.Store.Count = function() return { bags = 0, bank = mine, mail = 0, mine = mine, alts = {}, altTotal = 0 } end
	Calc.Vendor, Calc.AH = function() return nil end, function() return 100 end
	Calc.Unit, Calc.Stale = function() return 100, "ah" end, function() return false end
	-- (One place has them all here, Calc.Unit's. The real Shop.BuyPrice, units that split: test_routes_queue.)
	local function BuyPrice(id, n)
		local _, kind = Calc.Unit(id)
		return { missing = 0, vendorUnits = kind == "vendor" and n or 0, ahUnits = kind == "ah" and n or 0 }
	end
	ns.Shop = { BuyPrice = BuyPrice }
	local function Row(word)
		local d = NewDoc()
		Pages.MaterialRow(d, 2592, 115, 0, word)
		return d.rows[1]
	end
	local good, err = pcall(function()
		local r = Row(true)
		T.ok(r.left:find("Gather", 1, true), "its word: Gather (" .. r.left .. ")")
		T.eq(r.sub, "In Bank 19 · Need 96 More", "the rest is needed")
		T.eq(r.right, "19 / 115", "the count as before")
		mine = 115
		T.eq(Row(true).sub, "In Bank 115", "all held: nothing more")
		mine = 19
		local name = ns.ItemNames[2592]
		r = Row(nil)
		T.ok(r.left == name and r.sub == "In Bank 19 · Buy On AH 96", "no word (Camping's rows): the buy phrase says the place (" .. r.left .. ", " .. tostring(r.sub) .. ")")
		answer = true
		r = Row(true)
		T.ok(r.left == name and r.sub == "In Bank 19 · Buy On AH 96", "Buy Instead on the route: bought, its place said once (" .. r.left .. ", " .. tostring(r.sub) .. ")")
		answer = false
		T.ok(Row(true).left:find("Gather", 1, true), "Keep: Gather")
		answer = nil
		gather = false
		r = Row(true)
		T.eq(r.left, name, "not gathering: no Gather, and the place is not beside the name")
		T.eq(r.sub, "In Bank 19 · Buy On AH 96", "it is in the buy phrase")
		Calc.Unit, Calc.Vendor = function() return 5, "vendor" end, function() return 5 end
		r = Row(true)
		T.ok(r.left == name and r.sub == "In Bank 19 · Buy From Vendor 96", "a vendor's alike (" .. r.left .. ", " .. tostring(r.sub) .. ")")
		-- (An Auction House price a day old and more: its age in whole days.)
		Calc.Unit, Calc.Vendor = function() return 100, "ah" end, function() return nil end
		local age = 86400 + 3600
		Calc.Stale = function() return true, age end
		T.eq(Row(true).sub, "In Bank 19 · Buy On AH 96 · Stale (1 Day Old)", "one day: singular")
		age = 2 * 86400
		T.eq(Row(true).sub, "In Bank 19 · Buy On AH 96 · Stale (2 Days Old)", "two days: plural")
		-- Where each unit is bought isn't known: how many, and no place with that number.
		Calc.Stale = function() return false end
		ns.Shop = {}
		T.eq(Row(nil).sub, "In Bank 19 · Buy 96", "no split: Buy alone")
	end)
	ns.Can, ns.Get, ns.Store.Count, ns.Shop = nil, get, count, nil
	for k, v in pairs(was) do Calc[k] = v end
	if not good then error(err, 0) end
end)

-- (Owner, 2026-12-21: the Queue tab says what each material that can't be gathered costs, a vendor's a price, the
-- Auction House's an estimate, and the sum. Shop.QueueCosts' numbers: test_lists.)
T.case("the Queue tab: what a material still costs and where; then the total", function()
	local THREAD, VIAL, CLOTH, GEM, ORE, DUST, TOOL = 2320, 3371, 2589, 7777, 2770, 10940, 5956
	local costs = { cost = 7118, ah = true, missing = true, buying = true, rows = {
		[THREAD] = { need = 118, buy = 118, gather = 0, removed = 0, missing = 0, vendor = 5900, vendorUnits = 118, ahUnits = 0 },
		[CLOTH] = { need = 96, buy = 40, gather = 56, removed = 0, missing = 0, ah = 1200, vendorUnits = 0, ahUnits = 40 },
		[GEM] = { need = 2, buy = 2, gather = 0, removed = 0, missing = 2, vendorUnits = 0, ahUnits = 0 },
		[ORE] = { need = 10, buy = 0, gather = 10, removed = 0, missing = 0, vendorUnits = 0, ahUnits = 0 },
		[DUST] = { need = 5, buy = 0, gather = 0, removed = 5, missing = 0, vendorUnits = 0, ahUnits = 0 },
		[TOOL] = { need = 1, buy = 1, gather = 0, removed = 0, missing = 0, vendor = 18, vendorUnits = 1, ahUnits = 0 } } }
	local kinds = { [THREAD] = "vendor", [VIAL] = "vendor", [CLOTH] = "ah", [ORE] = "ah", [DUST] = "ah", [TOOL] = "vendor" }
	local was = { Unit = Calc.Unit, Stale = Calc.Stale, Steps = Calc.Steps }
	local count, prices = ns.Store.Count, Pages.Prices
	local listings = {}                -- item -> its listings, once checked (Calc.Steps)
	Calc.Steps = function(id) return listings[id] end
	Calc.Unit = function(id) if kinds[id] then return 1, kinds[id] end end
	Calc.Stale = function() return false end
	ns.Store.Count = function(id)
		local n = id == VIAL and 4 or 0
		return { bags = n, bank = 0, mail = 0, mine = n, alts = {}, altTotal = 0 }
	end
	Pages.Prices = function() end
	S.line, S.linked = 197, false
	local entry = { spell = 3839, count = 4, line = 197 }
	ns.Queue = { Count = function() return 1 end, Unlearned = function() return {} end, View = function() return nil end,
		Of = function() return { { entry, 1 } } end, Lines = function() return { 197 }, { [197] = 1 } end,
		NextHere = function() return nil end, LineOf = function() return 197 end,
		Needs = function() return { [THREAD] = 118, [CLOTH] = 96, [GEM] = 2, [ORE] = 10, [DUST] = 5, [VIAL] = 4 } end }
	ns.Craft = { Count = function() return 0 end, Making = function() return nil end }
	ns.Shop = { QueueCosts = function() return costs end }
	ns.Tips = { LineName = function(line) return LINES[line] end }
	local function Draw()
		local d = NewDoc()
		Pages.Queue(d, { redraw = function() end })
		return d
	end
	local function Row(d, id)
		local name = ns.ItemNames[id] or ("Item " .. id)
		-- (The name alone where the buy phrase says the place, else with its one word.)
		for _, r in ipairs(d.rows) do if r.left == name or r.left:find(name .. " · ", 1, true) == 1 then return r end end
		return {}
	end
	local function Total(d)
		for _, r in ipairs(d.rows) do if r.left:find("Purchase", 1, true) then return r end end
	end
	local good, err = pcall(function()
		local d = Draw()
		local r = Row(d, THREAD)
		T.eq(r.sub, "Buy From Vendor 118 · Total Vendor Price: " .. Calc.Money(5900), "a vendor's: how many and their price")
		T.eq(r.left, ns.ItemNames[THREAD], "the place is said once: the name stands alone")
		T.eq(r.right, "0 / 118", "the count alone on the right")
		r = Row(d, CLOTH)
		T.eq(r.sub, "Need 56 More · Buy On AH 40 · Total AH Estimate: " .. Calc.Money(1200), "partly gathered: only the bought ones priced, an estimate")
		T.eq(r.left, ns.ItemNames[CLOTH], "the Auction House once too")
		r = Row(d, GEM)
		T.eq(r.sub, "Buy 2 · No Price Yet", "no price: said, never 0")
		T.ok(r.left ~= nil and not r.left:find("No Price", 1, true), "and once: " .. tostring(r.left))
		-- (After Check Prices what is missing isn't for sale: the Auction House strip's words. 10 needed.)
		local gem = costs.rows[GEM]
		gem.need, gem.buy, gem.missing, gem.ah, gem.ahUnits = 10, 10, 6, 400, 4
		T.eq(Row(Draw(), GEM).sub, "Buy On AH 4 · Total AH Estimate: " .. Calc.Money(400) .. " · 6 with No Price Yet", "partly priced, not checked: the priced ones have the place")
		listings[GEM], kinds[GEM] = { at = 1, list = { { q = 4, p = 100 } }, full = true }, "ah"
		T.eq(Row(Draw(), GEM).sub, "Buy On AH 4 · Total AH Estimate: " .. Calc.Money(400) .. " · 6 Short, No More for Sale", "checked, 4 listed: 4 to buy, never 10")
		listings[GEM], kinds[GEM] = { at = 1, list = {}, full = true }, nil
		gem.missing, gem.ah, gem.ahUnits = 10, nil, 0
		r = Row(Draw(), GEM)
		T.eq(r.sub, "Buy On AH 10 · Sold Out", "checked, none listed: its place, not No Price Yet")
		T.ok(r.left ~= nil and not r.left:find("No Price", 1, true) and not r.left:find("Auction House", 1, true), "and nothing of it beside the name: " .. tostring(r.left))
		listings[GEM] = nil
		gem.need, gem.buy, gem.missing = 2, 2, 2
		r = Row(d, ORE)
		T.ok(r.sub == "Need 10 More" and r.left:find("Gather", 1, true), "gathered: no price")
		T.eq(Row(d, DUST).sub, "5 Removed From the List", "taken off the list: said, no price")
		r = Row(d, VIAL)
		T.ok(r.right == "4 / 4" and r.sub == nil, "all held: no words, no price")
		T.eq(Row(d, TOOL).sub, "Buy From Vendor 1 · Total Vendor Price: " .. Calc.Money(18), "a tool to get, not among the queue's materials: a row too")
		r = Total(d)
		T.ok(r and r.left == "Known Purchase Estimate" and r.right == Calc.Money(7118), "the sum: known prices, with an Auction House one")
		costs.missing = false
		T.eq(Total(Draw()).left, "Total Purchase Estimate", "all priced: Total")
		costs.ah = false
		T.eq(Total(Draw()).left, "Total Purchase Cost", "vendors only: a cost")
		costs.missing = true
		T.eq(Total(Draw()).left, "Known Purchase Cost", "vendors only, one unpriced")
		costs.cost = 0
		T.eq(Total(Draw()).right, "No Price Yet", "nothing priced: never an amount of 0")
		costs.buying = false
		T.eq(Total(Draw()), nil, "nothing to buy: no total")
	end)
	ns.Queue, ns.Craft, ns.Shop, ns.Tips, ns.Store.Count, Pages.Prices = nil, nil, nil, nil, count, prices
	for k, v in pairs(was) do Calc[k] = v end
	if not good then error(err, 0) end
end)

-- (2026-12-21: with one profession shown, "0 / 20" while 20 were held: another profession's entries take them. FAILS there.
-- have: what is held; costs' numbers as Shop.QueueCosts gives them, test_lists' "held for 50".)
T.case("the Queue tab, one profession: the count is what is held, and what others take is said in words", function()
	local THREAD = 2320
	local was = { Unit = Calc.Unit, Stale = Calc.Stale }
	local count, prices = ns.Store.Count, Pages.Prices
	ns.Tips = { LineName = function(line) return LINES[line] end }
	local view, need, mine, cost = 197, 20, 20, nil
	Calc.Unit, Calc.Stale = function() return 1, "vendor" end, function() return false end
	ns.Store.Count = function() return { bags = mine, bank = 0, mail = 0, mine = mine, alts = {}, altTotal = 0 } end
	Pages.Prices = function() end
	S.line, S.linked = 197, false
	local entry = { spell = 3839, count = 4, line = 197 }
	ns.Queue = { Count = function() return 1 end, Unlearned = function() return {} end, View = function() return view end,
		Of = function() return { { entry, 1 } } end, Lines = function() return { 197, 171 }, { [197] = 1, [171] = 1 } end,
		NextHere = function() return nil end, LineOf = function() return 197 end,
		Needs = function() return { [THREAD] = need } end, NeedsByLine = function() return { [197] = { [THREAD] = need } } end }
	ns.Craft = { Count = function() return 0 end, Making = function() return nil end }
	ns.Shop = { QueueCosts = function() return { cost = 0, rows = { [THREAD] = cost } } end }
	local function Row()
		local d = NewDoc()
		Pages.Queue(d, { redraw = function() end })
		for _, r in ipairs(d.rows) do if r.right and r.right:find(" / ", 1, true) then return r end end
		return {}
	end
	local function Costs(o)
		cost = { need = need, buy = o.buy or 0, gather = o.gather or 0, removed = o.removed or 0, missing = 0, vendor = o.buy and o.buy * 10 or nil,
			vendorUnits = o.buy or 0, ahUnits = 0 }
	end
	local function Buy(n) return "Buy From Vendor " .. n .. " · Total Vendor Price: " .. Calc.Money(n * 10) end
	local good, err = pcall(function()
		Costs{ buy = 20 }                       -- (20 held; this one 20, others 30)
		local r = Row()
		T.eq(r.right, "20 / 20", "20 held: 20 / 20, never 0")
		T.eq(r.sub, "20 Kept for Other Professions · " .. Buy(20), "why it still buys")
		T.eq(r.rightInk, "WARN", "something is left to get")
		mine = 25
		Costs{ buy = 5 }                        -- (25 held; this one 20, others 10)
		r = Row()
		T.ok(r.right == "20 / 20" and r.sub == "5 Kept for Other Professions · " .. Buy(5), "25 held, 5 short: " .. tostring(r.sub))
		mine = 5
		Costs{ buy = 20 }                       -- (5 held; this one 20, others 30)
		r = Row()
		T.ok(r.right == "5 / 20" and r.sub == "5 Kept for Other Professions · " .. Buy(20), "5 held: " .. tostring(r.sub))
		Costs{ buy = 15 }                       -- (5 held, all of them this one's)
		r = Row()
		T.ok(r.right == "5 / 20" and r.sub == Buy(15), "none kept for others: not said")
		mine = 0
		Costs{ buy = 20 }
		r = Row()
		T.ok(r.right == "0 / 20" and r.sub == Buy(20), "none held: nothing kept")
		mine = 20
		Costs{ gather = 20 }
		T.eq(Row().sub, "20 Kept for Other Professions · Need 20 More", "to gather alike")
		cost = nil
		r = Row()
		T.ok(r.right == "20 / 20" and r.sub == nil and r.rightInk == "GOOD", "all held, nothing left: no words")
		mine = 5
		Costs{ buy = 10 }                       -- (5 held, 5 bought and on their way to the bags)
		r = Row()
		T.ok(r.right == "10 / 20" and r.sub == Buy(10), "bought ones on their way count, as before")
		view, need, mine = nil, 50, 20
		Costs{ buy = 40 }                       -- (20 held, 40 of 50 to buy: 10 kept, were one profession shown)
		r = Row()
		T.ok(r.right == "20 / 50" and r.sub == Buy(40), "All Professions: never said: " .. tostring(r.sub))
		view = 197
		T.eq(Row().sub, "10 Kept for Other Professions · " .. Buy(40), "(one profession, the same numbers: said)")
	end)
	ns.Queue, ns.Craft, ns.Shop, ns.Tips, ns.Store.Count, Pages.Prices = nil, nil, nil, nil, count, prices
	for k, v in pairs(was) do Calc[k] = v end
	if not good then error(err, 0) end
end)

-- (Owner, 2026-12-23: what is on hand is the bags, the bank and the mail together, the parts say where; the place named
-- once a row, with how many are bought there; an old price's age in days. Texts: TEXT_STANDARD.md 1 to 3.)
T.case("the Queue tab: On Hand is bags, bank and mail; both places with an amount each; the age in days", function()
	local HIDE = 4461
	local was = { Unit = Calc.Unit, Stale = Calc.Stale, Steps = Calc.Steps }
	local count, prices = ns.Store.Count, Pages.Prices
	local kind, old, age, cost = "ah", false, nil, nil
	Calc.Unit = function() if kind then return 200, kind end end
	Calc.Stale = function() return old, age end
	Calc.Steps = function() return nil end
	local held = { bags = 24, bank = 19, mail = 3, mine = 46, alts = {}, altTotal = 0 }
	ns.Store.Count = function() return held end
	Pages.Prices = function() end
	S.line, S.linked = 197, false
	local entry = { spell = 3839, count = 4, line = 197 }
	ns.Queue = { Count = function() return 1 end, Unlearned = function() return {} end, View = function() return nil end,
		Of = function() return { { entry, 1 } } end, Lines = function() return { 197 }, { [197] = 1 } end,
		NextHere = function() return nil end, LineOf = function() return 197 end,
		Needs = function() return { [HIDE] = 148 } end }
	ns.Craft = { Count = function() return 0 end, Making = function() return nil end }
	ns.Shop = { QueueCosts = function() return { cost = 0, rows = { [HIDE] = cost } } end }
	ns.Tips = { LineName = function(line) return LINES[line] end }
	local function Row()
		local d = NewDoc()
		Pages.Queue(d, { redraw = function() end })
		for _, r in ipairs(d.rows) do if r.right and r.right:find(" / ", 1, true) then return r end end
		return {}
	end
	local good, err = pcall(function()
		local name = ns.ItemNames[HIDE] or ("Item " .. HIDE)
		cost = { need = 148, buy = 102, gather = 0, removed = 0, missing = 0, ah = 20400, vendorUnits = 0, ahUnits = 102 }
		local r = Row()
		T.eq(r.right, "46 / 148", "24 in the bags, 19 in the bank, 3 in the mail: 46 on hand")
		T.eq(r.sub, "In Bank 19 · In Mail 3 · Buy On AH 102 · Total AH Estimate: " .. Calc.Money(20400), "where a part of the 46 is, then the rest to buy")
		T.eq(r.left, name, "the place once")
		T.eq((Pages.HaveText(HIDE)), "In Bags 24, In Bank 19, In Mail 3", "what is on hand, place by place")
		-- An old price: whole days, one or more.
		old, age = true, 86400 + 60
		T.eq(Row().sub:match("Stale.*$"), "Stale (1 Day Old)", "a day and a minute: 1 Day")
		age = 2 * 86400 + 60
		T.eq(Row().sub:match("Stale.*$"), "Stale (2 Days Old)", "two days: 2 Days")
		old, age = false, nil
		-- Both places: a phrase each, with its own number.
		cost = { need = 148, buy = 102, gather = 0, removed = 0, missing = 0, vendor = 500, ah = 19400, vendorUnits = 5, ahUnits = 97 }
		r = Row()
		T.eq(r.sub, "In Bank 19 · In Mail 3 · Buy From Vendor 5 · Buy On AH 97 · Total Vendor Price: " .. Calc.Money(500)
			.. " · Total AH Estimate: " .. Calc.Money(19400), "5 at the vendor, 97 on the Auction House")
		T.eq(r.left, name, "neither place beside the name")
		-- No price at either place, nothing on hand.
		kind, held = nil, { bags = 0, bank = 0, mail = 0, mine = 0, alts = {}, altTotal = 0 }
		ns.Queue.Needs = function() return { [HIDE] = 15 } end
		cost = { need = 15, buy = 15, gather = 0, removed = 0, missing = 15, vendorUnits = 0, ahUnits = 0 }
		r = Row()
		T.ok(r.left == name and r.sub == "Buy 15 · No Price Yet" and r.right == "0 / 15", "no place to name: " .. tostring(r.left) .. ", " .. tostring(r.sub))
	end)
	ns.Queue, ns.Craft, ns.Shop, ns.Tips, ns.Store.Count, Pages.Prices = nil, nil, nil, nil, count, prices
	for k, v in pairs(was) do Calc[k] = v end
	if not good then error(err, 0) end
end)

T.case("the buy phrase and the word beside the name", function()
	T.eq(Pages.BuyWord("vendor", 46), "Buy From Vendor 46", "a vendor")
	T.eq(Pages.BuyWord("ah", 102), "Buy On AH 102", "the Auction House")
	T.eq(Pages.BuyWord(nil, 15), "Buy 15", "no place known")
	T.eq(Pages.BuyWord("vendor") .. ", " .. Pages.BuyWord("ah") .. ", " .. Pages.BuyWord(nil), "Buy From Vendor, Buy On AH, Buy", "no number beside a large one")
	T.eq(table.concat(Pages.BuyWords(5, 3, 0), " · "), "Buy From Vendor 5 · Buy On AH 3", "both places")
	T.eq(table.concat(Pages.BuyWords(0, 4, 6, true), " · "), "Buy On AH 4", "4 listed of 10: 4 to buy")
	T.eq(table.concat(Pages.BuyWords(0, 0, 10, true), " · "), "Buy On AH 10", "sold out: still the place")
	T.eq(#Pages.BuyWords(0, 0, 0), 0, "nothing to buy: no phrase")
	T.eq(#Pages.BuyWords(nil, nil, nil), 0, "nothing known: no phrase, no error")
	for _, word in ipairs({ "Vendor", "Auction House", "No Price Yet" }) do T.eq(Pages.PlaceWord(word), nil, word .. ": the phrase says it") end
	for _, word in ipairs({ "Gather", "In Bags", "Vendor Has 5", "Needs Herbalism 70" }) do T.eq(Pages.PlaceWord(word), word, word .. ": says more, stays") end
end)

T.case("Calc.VendorLot: how many a vendor sells at a time, from the data", function()
	local checked = 0
	for id, sellers in pairs(ns.VendorSellers) do
		local lot
		for _, s in ipairs(sellers) do
			local stack = math.max(1, s.stack or 1)
			if lot == nil then lot = stack elseif lot ~= stack then lot = false end
		end
		if lot and lot > 1 and checked < 20 and Calc.Vendor(id) then
			checked = checked + 1
			T.eq(Calc.VendorLot(id), lot, "item " .. id .. ": " .. lot .. " at a time")
		end
	end
	T.ok(checked > 0, "items sold in stacks checked: " .. checked)
	T.eq(Calc.VendorLot(-1), 1, "no vendor recorded: one at a time")
end)

-- (Audit COMPLY-A-2, 2026-12-17: DaylightRecipes_Data/Tools/questie.py --no-questie writes
-- Data/Corrections.lua with its tables empty, so QuestieDB can be dropped from a build, as Polestar's
-- data build can. The plugin must still list every profession's recipes and their sources then.)
T.case("a build without QuestieDB (questie.py --no-questie): To Learn still lists every profession", function()
	local was = { ns.CorrectionSources, ns.CorrectionNpcs, ns.CorrectionNames }
	-- (The file questie.py --no-questie writes, as it writes it.)
	assert(loadstring(table.concat({
		"local _, ns = ...",
		"ns.CorrectionSources = {}",
		"ns.CorrectionNpcs = {}",
		"ns.CorrectionNames = { quest = {}, object = {}, item = {} }",
	}, "\n")))("DaylightRecipes_Data", ns)
	local total = 0
	for line, prof in pairs(LINES) do
		S.line, S.name, S.skill, S.max, S.linked = line, prof, 1, 300, false
		ns.Store.version = ns.Store.version + 1
		Where.Refresh()
		local list = Where.Missing("")
		T.ok(#list > 0, prof .. ": recipes listed without QuestieDB")
		for _, e in ipairs(list) do
			total = total + 1
			for _, group in ipairs(e.groups or {}) do T.ok(type(group) == "table", prof .. " " .. e.spell .. ": a source group") end
		end
	end
	T.ok(total > 1500, "recipes listed: " .. total)
	ns.CorrectionSources, ns.CorrectionNpcs, ns.CorrectionNames = was[1], was[2], was[3]
	Where.Refresh()
end)

return T.done()
