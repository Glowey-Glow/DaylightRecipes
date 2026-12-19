-- Data/Fixes.lua (Tools/fixes.py): the learn skills and trainer fees put right for WoW Forever, set
-- over ForeverRecipes' trainer rows as the data addon loads them, on the real data files in the data
-- addon's .toc order, with the real Calc.lua, Where.lua and API.lua: the skill a recipe is learned
-- at, and the fee, as every page reads them. The data's fees are full prices (Neutral); the pages
-- show what this character pays: the game's 10% from Honored on with the NPC's faction
-- (Calc.Paid, Data/NpcFactions.lua), never more than once.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI C_Reputation GetItemInfo UnitFactionGroup wipe bit
-- luacheck: read globals T LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/DaylightRecipes_Data/Data/Fixes.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "DaylightRecipes_Data/Data/Fixes.lua not found")

function UnitFactionGroup() return "Alliance" end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo() return nil end
C_TradeSkillUI = {
	GetAllRecipeIDs = function() return {} end,
	GetRecipeInfo = function() return { learned = false, canSkillUp = false, numSkillUps = 0 } end,
}
-- Your standing with every faction: Neutral (4) unless a case sets REP.reaction.
local REP = { reaction = 4 }
C_Reputation = { GetFactionDataByID = function(id) return { factionID = id, reaction = REP.reaction } end }

local ns = { ok = true, state = {} }
local function load(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
load("DataLink.lua")
-- The data files as the data addon's .toc loads them.
local toc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_Data.toc", "r"))
local order, fixesAt, clientAt = {}, nil, nil
for line in toc:lines() do
	local name = line:gsub("\r", ""):match("^Data[\\/](.+%.lua)$")
	if name then
		order[#order + 1] = name
		if name == "Fixes.lua" then fixesAt = #order end
		if name == "Client.lua" then clientAt = #order end
	end
end
toc:close()
T.ok(fixesAt ~= nil, "Data\\Fixes.lua is in the data addon's .toc")
T.ok(clientAt ~= nil and fixesAt > clientAt, "after Data\\Client.lua (whose trainer rows it fixes too)")
for _, name in ipairs(order) do load("DaylightRecipes_Data/Data/" .. name) end
T.eq(ns.TrainerFixes, nil, "Data/Fixes.lua set its rows and left")

ns.Get = function(key) return key == "talents" or nil end
ns.Faction = function() return "A" end
ns.SpellName = function(id) return ns.RecipeNames[id] end
ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
ns.Changed = function() end
ns.Print = function() end
ns.Store = { version = 0, Char = function() return { targets = {}, plans = {} } end,
	Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end,
	WhoKnows = function() return {} end, SeenVendor = function() return nil end, SaveKnown = function() end }
ns.Prices = { Mogul = function() return false end, Has = function() return false end, Get = function() return nil end }
load("Floors.lua")
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("API.lua")
local Where, API = ns.Where, ns.API or DaylightRecipes.API

local function Named(name)
	for id, n in pairs(ns.RecipeNames) do
		if n == name and ns.Trainers[id] then return id end
	end
	error("no trained recipe named " .. name)
end
-- Every trainer row of a recipe asks this skill / this fee.
local function Every(spell, field, value, what)
	local list = ns.Trainers[spell]
	T.ok(type(list) == "table" and #list > 0, what .. ": has trainers")
	for _, rec in ipairs(list) do
		T.eq(rec[field], value, ("%s at %s"):format(what, tostring(ns.Npcs[rec[1]] and ns.Npcs[rec[1]][1] or rec[1])))
	end
end

T.case("learn skills: warcraftdb's, the Blacksmithing rule's, the guide's", function()
	Every(Named("Medium Armor Kit"), 3, 75, "Medium Armor Kit learned at 75 (warcraftdb; was 100)")
	T.eq(Where.Required(Named("Medium Armor Kit")), 75, "Where.Required: 75")
	Every(Named("Guardian Gloves"), 3, 165, "Guardian Gloves learned at 165 (warcraftdb; was 190)")
	T.eq(Where.Required(Named("Guardian Gloves")), 165, "Where.Required: 165")
	Every(Named("Green Iron Bracers"), 3, 140, "Green Iron Bracers at 140 (pattern -25; was 165)")
	Every(Named("Mithril Plate Pants"), 3, 185, "Mithril Plate Pants at 185 (Wowhead Forever; was 205)")
end)

T.case("ours kept where it is right: the Forever dyes", function()
	Every(Named("Cerulean Dye"), 3, 40, "Cerulean Dye stays 40")
	Every(Named("Magenta Dye"), 3, 120, "Magenta Dye stays 120")
	Every(Named("Sulfuric Acid"), 3, 40, "Sulfuric Acid stays 40")
end)

T.case("one skill at every trainer where ours were split", function()
	local hammer = Named("Bronze Warhammer")
	Every(hammer, 3, 100, "Bronze Warhammer at 100")
	local therum
	for _, rec in ipairs(ns.Trainers[hammer]) do
		if ns.Npcs[rec[1]] and ns.Npcs[rec[1]][1] == "Therum Deepforge" then therum = rec end
	end
	T.ok(therum ~= nil and therum[3] == 100, "Therum Deepforge teaches it at 100 (was 125)")
	Every(Named("Copper Chain Pants"), 3, 15, "Copper Chain Pants at 15 (some were 1)")
	Every(Named("Linen Belt"), 3, 15, "Linen Belt at 15 (some were 10)")
end)

T.case("fees are full prices (what a trainer asks at Neutral)", function()
	local mana = Named("Mana Potion")
	Every(mana, 2, 5000, "Mana Potion's fee 5000 (warcraftdb's full price; was the Honored 4500)")
	T.eq(API.TrainerCost(mana), 5000, "API.TrainerCost: 5000 at Neutral")
	local rows = Where.TrainerRows(mana)
	T.ok(rows ~= nil and rows[1] ~= nil and rows[1][2] == 5000, "a trainer row as the pages read it: 5000")
	Every(Named("Rugged Armor Kit"), 2, 5000, "Rugged Armor Kit 5000 (warcraftdb's Honored 4500 / 0.9)")
	Every(Named("Guardian Gloves"), 2, 2400, "Guardian Gloves 2400 (warcraftdb's Una/Hahrana 2160 is the Honored price; ForeverDB.net 2400)")
	-- (A vendor's price is the one Calc lowers for reputation: its rule untouched.)
	T.ok(ns.Calc.Vendor ~= nil, "Calc.Vendor still there")
end)

-- The 2026-12-08 facts check (E:\daylight\pl-merge\verify\facts-A.md, facts-B.md).
T.case("fees ForeverDB.net saw at a Forever trainer, Professionally Lost agreeing: the full price", function()
	local bracers = Named("Green Iron Bracers")
	Every(bracers, 2, 1000, "Green Iron Bracers 1000 (was the Honored 900)")
	T.eq(API.TrainerCost(bracers), 1000, "API.TrainerCost: 1000")
	Every(Named("Heavy Mithril Gauntlet"), 2, 5000, "Heavy Mithril Gauntlet 5000 (was 4500)")
	Every(Named("Solid Sharpening Stone"), 2, 2500, "Solid Sharpening Stone 2500 (was 2250)")
	Every(Named("Green Iron Leggings"), 2, 5000, "Green Iron Leggings 5000 (was 900)")
	-- (Where ForeverDB.net's number is ours / 0.9 and nothing agrees: left alone.)
	Every(Named("Enchant Chest - Intellect"), 2, 2400, "Enchant Chest - Intellect stays 2400")
end)

-- (CurseForge audit FACT-A-2, 2026-12-17: Data/Fixes.lua set its trainers to 1, and the trainers Data/EGLink.lua
-- adds later stayed at 20: 9 rows at 1, 9 at 20. Every trainer window on record asks 20 (EG Link, 17 trainers);
-- the client teaches it with Cooking (SkillLineAbility AcquireMethod 1), so orange stays at 1.)
T.case("Basic Campfire: its trainers ask 20 (EG Link); learned with Cooking, orange at 1", function()
	local fire = 1229737
	Every(fire, 3, 20, "Basic Campfire: skill 20")
	T.eq(Where.Required(fire), 20, "Where.Required: 20, as its trainers ask")
	T.eq(API.LearnAt(fire), 20, "API.LearnAt: 20")
	local t = ns.Calc.Thresholds(fire)
	T.ok(type(t) == "table" and t[1] == 1 and t[2] == 1 and t[3] == 3 and t[4] == 5,
		"thresholds 1 / 1 / 3 / 5 (was orange 20 above yellow 1): " .. table.concat(t or {}, "/"))
	T.eq(ns.OrangeFixes, nil, "Data/Fixes.lua set its orange rows and left")
end)

-- Every trainer of a recipe asks one skill, once every data file has loaded (Data/EGLink.lua's rows, added after
-- Data/Fixes.lua, among them): a page never says "trainer, skill 1" at one and "skill 20" at another.
T.case("every trainer row of a recipe asks the same skill, after the data has loaded", function()
	local split = {}
	for spell, list in pairs(ns.Trainers) do
		local seen
		for _, rec in ipairs(list) do
			local k = type(rec) == "table" and rec[3]
			if type(k) == "number" then
				if seen == nil then seen = k elseif seen ~= k then split[#split + 1] = ("%s %d: %d and %d"):format(
					tostring(ns.RecipeNames[spell]), spell, seen, k) break end
			end
		end
	end
	table.sort(split)
	T.eq(#split, 0, "recipes whose trainers ask different skills: " .. table.concat(split, "; "))
end)

T.case("orange starts at the skill a trainer teaches it at", function()
	local function Marks(spell) return table.concat(ns.Calc.Thresholds(spell), "/") end
	T.eq(Marks(Named("Runecloth Belt")), "210/225/240/255", "Runecloth Belt (was 225 orange)")
	T.eq(Marks(Named("Fine Leather Tunic")), "60/90/105/120", "Fine Leather Tunic (was 85 orange)")
	T.eq(Marks(Named("Gilded Slippers")), "150/145/145/145", "Gilded Slippers: taught at 150, past gray")
	T.eq(Where.Required(Named("Enchant Bracer - Minor Deflect")), 1, "Minor Deflect: learned at 1 (was 20)")
	local bad, seen = {}, 0
	for spell, list in pairs(ns.Trainers) do
		local t = ns.Recipes[spell] and ns.Calc.Thresholds(spell)
		for _, rec in ipairs(t and list or {}) do
			seen = seen + 1
			if rec[3] and rec[3] > 0 and t[1] > rec[3] then bad[#bad + 1] = spell end
		end
	end
	T.ok(seen > 1000 and #bad == 0, "no recipe orange above a trainer's skill: " .. #bad .. " of " .. seen)
end)

-- (The colors as Wowhead's Forever pages list them, read there by the owner, 2026-12-11.)
T.case("the colors shown are the ones a recipe can have", function()
	local was = ns.Doc
	ns.Doc = setmetatable({}, { __index = function() return function() end end })
	if not ns.Pages or not ns.Pages.SkillMarks then assert(loadfile(ROOT .. "/Pages.lua"))("DaylightRecipes", ns) end
	ns.Doc = was
	local function Shown(name)
		local out = {}
		for _, b in ipairs(ns.Pages.SkillMarks(Named(name))) do out[#out + 1] = ("oygG"):sub(b[1], b[1]) .. b[2] end
		return table.concat(out, " ")
	end
	T.eq(Shown("Runecloth Belt"), "o210 y225 g240 G255", "Runecloth Belt")
	T.eq(Shown("Shadoweave Pants"), "y200 g205 G220", "Shadoweave Pants: never orange")
	T.eq(Shown("Shadoweave Robe"), "y200 g210 G225", "Shadoweave Robe: never orange")
	T.eq(Shown("Shadoweave Gloves"), "o200 y205 g220 G235", "Shadoweave Gloves")
	T.eq(Shown("Shadoweave Shoulders"), "o200 y210 g225 G240", "Shadoweave Shoulders")
	T.eq(Shown("Wolfshead Helm"), "o200 y220 g230 G240", "Wolfshead Helm")
	T.eq(Shown("Gilded Slippers"), "G150", "Gilded Slippers: gray as it is taught")
end)

T.case("learn skills read on Wowhead, flagged by the client or calculated", function()
	local want = { ["Linen Bag"] = 5, ["Wolfshead Helm"] = 200, ["Shadoweave Boots"] = 200, ["Cured Thick Hide"] = 175,
		["Rugged Leather"] = 225, ["Feathered Breastplate"] = 225, ["Dragonscale Gauntlets"] = 200,
		["Gauntlets of the Sea"] = 205, ["Helm of Fire"] = 225, ["Dragonscale Breastplate"] = 230,
		["Green Dragonscale Gauntlets"] = 255 }
	for name, skill in pairs(want) do T.eq(Where.Required(Named(name)), skill, name) end
	Every(Named("Wolfshead Helm"), 2, 10000, "Wolfshead Helm costs 1g at both trainers")
	Every(Named("Feathered Breastplate"), 2, 10000, "Feathered Breastplate costs 1g at every trainer")
end)

T.case("every trainer asks what Forever's trainer windows show (EG Link)", function()
	for name, want in pairs({ ["Red Linen Shirt"] = { 25 }, ["Barbaric Linen Vest"] = { 40 }, ["Woolen Bag"] = { 50 },
		["Embossed Leather Cloak"] = { 40 }, ["Big Bronze Knife"] = { 80, 600 }, ["Cured Thick Hide"] = { 175, 2000 },
		["Rugged Leather"] = { 225, 5000 }, ["Novice Arcanist's Sash"] = { 35, 500 }, ["Novice Ardent's Sash"] = { 35, 500 },
		["Linen Bag"] = { 5 }, ["Gilded Slippers"] = { 150 } }) do
		Every(Named(name), 3, want[1], name)
		if want[2] then Every(Named(name), 2, want[2], name .. "'s fee") end
	end
end)

-- Data/EGLink.lua (Tools/eglink.py): sources players' own windows show that the other files lack.
T.case("sources players' windows show are on the page (EG Link)", function()
	ns.ItemNameOf = ns.ItemNameOf or function(id) return "Item " .. id end
	local side = ns.Faction
	local function Lines(name, faction, kind)
		ns.Faction = function() return faction end
		Where.ForgetPrices()
		local out = {}
		for _, g in ipairs(Where.Sources(type(name) == "number" and name or Named(name))) do
			if g.kind == kind then
				for _, l in ipairs(g.lines) do out[#out + 1] = l out[l.name] = l end
			end
		end
		ns.Faction = side
		return out
	end
	local l = Lines("Sandpaper", "H", "trainer")
	T.ok(l["Kaylaena Springwhisper"], "Sandpaper: its trainer")
	T.eq(l["Kaylaena Springwhisper"].place.mapID, 2482, "on Mount Hyjal's map")
	T.eq(Where.Required(Named("Sandpaper")), 120, "Sandpaper: learned at 120")
	T.eq(Where.Required(Named("Viridian Dye")), 215, "Viridian Dye: learned at 215")
	-- (A trainer doesn't hide where its recipe item comes from.)
	T.ok(#Lines("Elixir of Lesser Fortitude", "A", "trainer") > 0, "Elixir of Lesser Fortitude: trainers")
	T.ok(#Lines("Elixir of Lesser Fortitude", "A", "drop") > 0, "Elixir of Lesser Fortitude: its drops still shown")
	local bag
	for spell, n in pairs(ns.RecipeNames) do if n == "Silk Reagent Bag" then bag = spell end end
	l = Lines(bag, "H", "vendor")
	-- (Molkar's price is 15 Carved Centaur Totem, item 254432, the Desolace centaurs' currency: before
	-- 2026-12-14 Tools/eglink.py called that item Merchant's Favor, currency 3402.)
	T.eq(ns.CostItems and ns.CostItems["Carved Centaur Totem"], 254432, "the totem's item id kept with its name")
	local molkar = l["Molkar"] and l["Molkar"].note
	T.eq(molkar, "15 " .. ns.ItemNameOf(254432), "Silk Reagent Bag: Molkar's price, in the game's name for the totem")
	T.ok(molkar and not molkar:find("Favor", 1, true), "not Merchant's Favor")
	-- Quests: your side's only, one line for the zones' versions of one quest, with who gives it.
	for faction in pairs({ A = true, H = true }) do
		local q = Lines(1230161, faction, "quest")
		T.eq(#q, 1, "Lodestone: one Camping 101 line, " .. faction)
		T.eq(q[1].name, "Camping 101: Mining", "its title")
		T.ok(q[1].place and q[1].place.mapID, "with a place")
	end
	T.eq(#Lines(9957, "H", "quest"), 1, "Orcish War Leggings: The Old Ways")
	T.eq(#Lines(9957, "A", "quest"), 0, "not the Alliance's quest")
	T.eq(#Lines(19435, "A", "quest"), 1, "Mooncloth Boots: Sacred Cloth")
	for _, name in ipairs({ "Enchant Bracer - Minor Deflect", "Brown Linen Shirt", "Simple Linen Pants" }) do
		T.eq(API.Automatic(Named(name)), true, name .. " comes with the profession")
	end
	-- Every NPC a source names is one the pages can show to a side.
	local bad, seen = {}, 0
	local function Check(id)
		seen = seen + 1
		if not (ns.Npcs[id] or ns.PolestarNpcs[id] or (ns.CorrectionNpcs and ns.CorrectionNpcs[id])) then bad[#bad + 1] = id end
	end
	for _, rows in pairs(ns.Trainers) do
		local twice = {}
		for _, r in ipairs(rows) do
			Check(r[1])
			T.ok(not twice[r[1]], "a trainer listed once: " .. r[1])
			twice[r[1]] = true
		end
	end
	for _, id in pairs(ns.QuestGivers) do Check(id) end
	T.ok(seen > 5000 and #bad == 0, ("%d NPCs without a record of %d: %s"):format(#bad, seen, table.concat(bad, " ", 1, math.min(#bad, 9))))
end)

T.case("materials as the client has them (build 71309)", function()
	ns.Ask = ns.Ask or function() return nil end   -- (no game schematic: the data's materials)
	local function Count(spell, item)
		for _, m in ipairs(API.Materials(spell)) do
			if m[1] == item then return m[2] end
		end
		return nil
	end
	T.eq(Count(1266893, 2589), 1, "SAF-T Tabs: 1 Linen Cloth")
	T.eq(Count(1266893, 2570), nil, "SAF-T Tabs: no Linen Shirt")
	T.eq(Count(1266906, 2589), 1, "SAF-T Copper Bomb: 1 Linen Cloth")
	T.eq(Count(3758, 2997), 5, "Green Woolen Bag: 5 Bolt of Woolen Cloth (was 4)")
	T.eq(Count(6695, 4305), 6, "Black Silk Pack: 6 Bolt of Silk (was 5)")
	T.eq(Count(1270633, 6889), 1, "Skywall Souffle: 1 Small Egg (was 2)")
	T.eq(Count(1270633, 2678), 1, "Skywall Souffle: 1 Mild Spices")
	-- (The client has Bottomless Bag as our data does: kept, whatever another site says.)
	T.eq(Count(18455, 14342), 12, "Bottomless Bag: 12 Mooncloth, unchanged")
	T.eq(ns.ClientMats, nil, "Data/Client.lua set its material rows and left")
end)

T.case("Data/ForeverDB.lua: vendors seen in game, NPCs placed twice, pattern prices", function()
	local first = assert(io.open(ROOT .. "/DaylightRecipes_Data/Data/ForeverDB.lua", "r"))
	local text = first:read("*a")
	first:close()
	T.ok(text:find("-- Data: ForeverDB.net (https://foreverdb.net). Reuse requires this credit (GPL-3.0 section 7(b)).", 1, true),
		"ForeverDB.net's 7(b) credit line is in the file")
	T.eq(ns.ForeverDBNpcs, nil, "its tables merged and left")
	-- Bronze Tube from Loslor Rudge (Alliance; seen in game at 800): a vendor the data lacked.
	local unit, who = ns.Calc.Vendor(4371)
	T.eq(unit, 800, "Bronze Tube: 800 copper at a vendor")
	T.eq(who, "Loslor Rudge", "from Loslor Rudge")
	-- Bena Winterhoof (Thunder Bluff): a Journeyman Alchemy trainer of Ranks.lua, placed.
	local saved = ns.Faction
	ns.Faction = function() return "H" end
	local name, place = Where.Npc(3009)
	ns.Faction = saved
	T.eq(name, "Bena Winterhoof", "Bena Winterhoof is placed for the Horde")
	T.ok(place and place.mapID == 1456 and math.abs(place.x - 46.7) < 0.2 and math.abs(place.y - 33.6) < 0.2,
		"in Thunder Bluff at 46.7, 33.6")
	-- Recipe: Shadow Protection Potion at Christoph Jeffcoat (Horde, Hillsbrad): the full price, 9s
	-- (was the Honored 8s 10c).
	local shown
	ns.Faction = function() return "H" end
	local groups = Where.Sources(7256)
	ns.Faction = saved
	for _, g in ipairs(groups or {}) do
		if g.kind == "vendor" then
			for _, l in ipairs(g.lines or {}) do
				if l.name == "Christoph Jeffcoat" then shown = l.note end
			end
		end
	end
	T.eq(shown, ns.Calc.Money(900), "the recipe page's Sold By line: " .. tostring(shown))
end)

T.case("the Goblin and Gnomish trainers have a spot on the map (their records' second place)", function()
	for id, map in pairs({ [8126] = 1446, [8738] = 1413, [7406] = 1434 }) do
		local name, place = Where.Npc(id)
		T.ok(name ~= nil and place ~= nil and place.mapID == map and type(place.x) == "number",
			("NPC %d %s: map %d, x %s"):format(id, tostring(name), map, tostring(place and place.x)))
	end
end)

-- The reputation discount (2026-12-08, Calc.lua's DISCOUNT): 10% from Honored on with the NPC's
-- faction, a part copper rounded up; nothing at Friendly; the data's fee itself unchanged.
T.case("Honored: the fee and price this character pays are 10% less; Friendly: the full one", function()
	local mana = Named("Mana Potion")
	local function Note(spell, kind, who)
		Where.ForgetPrices()
		for _, g in ipairs(Where.Sources(spell) or {}) do
			if g.kind == kind then
				for _, l in ipairs(g.lines or {}) do
					if not who or l.name == who then return l.note end
				end
			end
		end
	end
	local saved = ns.Faction
	ns.Faction = function() return "H" end
	REP.reaction = 5
	T.eq(API.TrainerCost(mana), 5000, "Friendly: Mana Potion 50s, the full fee")
	T.eq(Note(mana, "trainer", "Doctor Herbert Halsey"), ns.Calc.Money(5000), "Friendly: the recipe page's Trainer line 50s")
	T.eq(Note(7256, "vendor", "Christoph Jeffcoat"), ns.Calc.Money(900), "Friendly: Christoph Jeffcoat's pattern 9s")
	REP.reaction = 6
	T.eq(API.TrainerCost(mana), 4500, "Honored: Mana Potion 45s")
	T.eq(Note(mana, "trainer", "Doctor Herbert Halsey"), ns.Calc.Money(4500), "Honored: the recipe page's Trainer line 45s")
	Every(mana, 2, 5000, "the data's fee stays the full 5000")
	T.eq(Note(7256, "vendor", "Christoph Jeffcoat"), ns.Calc.Money(810), "Honored: his pattern 8s 10c")
	T.eq((ns.Calc.Paid(25, 3009)), 23, "a part copper rounds up: 25 -> 23")
	T.eq((ns.Calc.Paid(125, 3009)), 113, "125 -> 113")
	REP.reaction = 8
	T.eq(API.TrainerCost(mana), 4500, "Exalted: 10% too (no deeper cut on record)")
	REP.reaction = 4
	ns.Faction = saved
	Where.ForgetPrices()
end)

-- (The client's Faction table, build 1.60.1.71309: 31, 61, 108 and 893 have ReputationIndex -1, no
-- reputation at all. ForeverRecipes names them on vendor rows; the NPC's own faction prices them.)
T.case("a vendor's discount: the NPC's own faction before the data's repFactionID", function()
	local NO_REP = { [31] = true, [61] = true, [108] = true, [893] = true }
	local found, wrong = 0, 0
	for _, sellers in pairs(ns.VendorSellers or {}) do
		for _, s in ipairs(sellers) do
			if NO_REP[s.repFactionID] then
				found = found + 1
				local want = ns.Calc.NpcFaction(s.npc)
				if ns.Calc.SellerFaction(s) ~= want then wrong = wrong + 1 end
			end
		end
	end
	T.ok(found > 0, "(the data has rows naming a faction with no reputation)")
	T.eq(wrong, 0, "none of them priced by that faction: the NPC's own, else none")
	T.eq(ns.Calc.SellerFaction({ npc = -1, repFactionID = 72 }), 72, "no NPC faction: the data's (Stormwind)")
	local npc, fac = next(ns.NpcFactions)
	T.eq(ns.Calc.SellerFaction({ npc = npc, repFactionID = 72 }), fac, "the NPC's own faction first")
end)

T.case("Meilosh (Timbermaw Hold) is no trainer: a vendor of his patterns", function()
	local tailor = 0
	for _, list in pairs(ns.Trainers) do
		for _, rec in ipairs(list) do
			T.ok(rec[1] ~= 11557, "Meilosh in no trainer list")
		end
	end
	for spell, list in pairs(ns.Trainers) do
		if ns.Recipes[spell] and ns.Recipes[spell][1] == 197 then tailor = tailor + #list end
	end
	T.ok(tailor > 0, "Tailoring still has its trainers")
	T.eq(ns.TrainerDrop, nil, "Data/Fixes.lua set its drop rows and left")
	-- Still a vendor of Timbermaw patterns (Polestar's FactionVendors and sources).
	local sells = false
	for _, npc in ipairs(ns.FactionVendors and ns.FactionVendors[576] or {}) do
		if npc == 11557 then sells = true end
	end
	T.ok(sells, "Meilosh sells for Timbermaw Hold (576)")
	T.eq(ns.NpcFactions[11557], 576, "his faction: Timbermaw Hold")
end)

T.case("Merchant's Favor patterns: the currency, never copper", function()
	T.ok(ns.MerchantFavorItems[249537], "Brilliant Wand's formula marked a Merchant's Favor item")
	T.eq(ns.RecipeVendorCosts[249537][248199], "180 Merchant's Favor", "the data's price at Beneris")
	for _, s in ipairs(ns.PolestarSources[249537] or {}) do
		if s[1] == "v" and (s[2] == 248199 or s[2] == 256732) then T.eq(s[3], 0, "no copper on Polestar's row") end
	end
	T.eq(ns.Calc.CostText("180 Merchant's Favor", 248199), "180 Merchant's Favor", "shown as the currency")
	T.eq(ns.Calc.CostText("7500 copper", 248199), ns.Calc.Money(7500), "a copper price as money")
	-- The pattern's Sold By line.
	local shown
	for _, g in ipairs(Where.ItemSources(249537) or {}) do
		if g.kind == "vendor" then
			for _, l in ipairs(g.lines or {}) do shown = shown or l.note end
		end
	end
	T.eq(shown, "180 Merchant's Favor", "the pattern's Sold By line: 180 Merchant's Favor")
end)

T.case("fees settled 2026-12-08 (resolve.md)", function()
	Every(12895, 2, 1500, "Inlaid Mithril Cylinder (12895): 1500 (was the Honored 1350)")
	Every(14932, 2, 3600, "Thick Leather Ammo Pouch: 3600 (was the Honored 3240)")
	Every(Named("Long Silken Cloak"), 2, 1000, "Long Silken Cloak: 1000 (was the Honored 900)")
end)

-- Sellers of materials and tools players recorded (Tools/eglink.py, 2026-12-14): before, 7 Flint and Tinder
-- and 8 Mining Pick sellers where EG Link saw 64 and 88, and no Alterac Swiss seller at all.
T.case("materials and tools: every seller players recorded", function()
	local function count(item)
		local n, seen = 0, {}
		for _, v in ipairs(ns.VendorSellers[item] or {}) do
			if type(v) == "table" and not seen[v.npc] then seen[v.npc] = true n = n + 1 end
		end
		return n
	end
	T.ok(count(8932) >= 10, "Alterac Swiss (Clamlette Surprise): " .. count(8932) .. " sellers")
	T.ok(count(4471) >= 50, "Flint and Tinder: " .. count(4471))
	T.ok(count(2901) >= 50, "Mining Pick: " .. count(2901))
	T.ok(count(7005) >= 50, "Skinning Knife: " .. count(7005))
	-- (Each one placed, so a page can name it; priced in copper.)
	for _, v in ipairs(ns.VendorSellers[8932]) do
		T.ok(ns.Npcs[v.npc] ~= nil, "Alterac Swiss seller " .. v.npc .. " has a record")
		T.ok((v.price or 0) > 0, "and a price")
	end
end)

-- Limited stock (Data/VendorLimited.lua, CMaNGOS: Classic's) players saw unlimited is lifted (Tools/eglink.py,
-- 2026-12-14): 126 of the 132 pairs they saw. One they saw limited stays.
T.case("limited stock: only where players saw it limited", function()
	T.eq(ns.VendorLimited[18650] and ns.VendorLimited[18650][8131], nil, "EZ-Thro Dynamite II at Blizrik Buckshot: no limit")
	T.eq(ns.VendorLimited[6474] and ns.VendorLimited[6474][5783], 2, "Pattern: Deviate Scale Cloak at Kalldan Felmoon: 2")
	T.eq(ns.VendorLimited[5640] and ns.VendorLimited[5640][1669], 2, "Recipe: Rage Potion at Defias Profiteer: 2")
end)

-- An NPC's side as players' windows record it where ours differed (Tools/eglink.py, 2026-12-14): Kor'gar
-- (Riverglades) sells the Thorium Tube schematic to both sides; Polestar had him Alliance.
T.case("sides from players' windows: Kor'gar serves both", function()
	local who, place
	for _, f in ipairs({ "Horde", "Alliance" }) do
		ns.Faction = function() return f == "Horde" and "H" or "A" end
		who, place = Where.Npc(260565)
		T.ok(who ~= nil and place ~= nil, "Kor'gar is placed for the " .. f)
	end
	local r = ns.PolestarNpcs and ns.PolestarNpcs[260565] or ns.Npcs[260565]
	T.eq(r and r[2], false, "no side on his record")
	T.eq(ns.Npcs[267333] and ns.Npcs[267333][2], "A", "Terunne Bearshaper (Teldrassil): Alliance")
end)

-- Camping items (Tools/eglink.py, 2026-12-14): Cooking's first is taught at 20 (trainers' windows; Polestar
-- had 1), and the Expert Campfire Kit, learned at 200, asks 220 to be used (the client's ItemSparse 279974).
T.case("camping: Cooking's first at 20, the Expert Campfire Kit used at 220", function()
	local first, kit
	for _, c in ipairs(ns.Camping) do
		if c[1] == 1229737 then first = c end
		if c[1] == 1291341 then kit = c end
	end
	T.eq(first and first[3], 20, "Cooking's first camping item: skill 20")
	T.eq(kit and kit[3], 200, "the Expert Campfire: learned at 200")
	T.eq(kit and kit[6], 220, "its kit used at 220")
	T.eq(first and first[6], nil, "no use skill where it is the learn skill")
end)

return T.done()
