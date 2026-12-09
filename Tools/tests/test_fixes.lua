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
	Every(Named("Mithril Plate Pants"), 3, 195, "Mithril Plate Pants at 195 (the guide crafts it from 195; was 205)")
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

T.case("Basic Campfire: learned at Cooking 1 (a character knows it at 4), orange at 1", function()
	local fire = 1229737
	T.eq(Where.Required(fire), 1, "Where.Required: 1 (was 20)")
	T.eq(API.LearnAt(fire), 1, "API.LearnAt: 1")
	local t = ns.Calc.Thresholds(fire)
	T.ok(type(t) == "table" and t[1] == 1 and t[2] == 1 and t[3] == 3 and t[4] == 5,
		"thresholds 1 / 1 / 3 / 5 (was orange 20 above yellow 1): " .. table.concat(t or {}, "/"))
	T.eq(ns.OrangeFixes, nil, "Data/Fixes.lua set its orange rows and left")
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
	T.eq(Note(mana, "trainer"), ns.Calc.Money(5000), "Friendly: the recipe page's Trainer line 50s")
	T.eq(Note(7256, "vendor", "Christoph Jeffcoat"), ns.Calc.Money(900), "Friendly: Christoph Jeffcoat's pattern 9s")
	REP.reaction = 6
	T.eq(API.TrainerCost(mana), 4500, "Honored: Mana Potion 45s")
	T.eq(Note(mana, "trainer"), ns.Calc.Money(4500), "Honored: the recipe page's Trainer line 45s")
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

return T.done()
