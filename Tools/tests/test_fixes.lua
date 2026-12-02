-- Data/Fixes.lua (Tools/fixes.py): the learn skills and trainer fees put right for WoW Forever, set
-- over ForeverRecipes' trainer rows as the data addon loads them, on the real data files in the data
-- addon's .toc order, with the real Calc.lua, Where.lua and API.lua: the skill a recipe is learned
-- at, and the fee, as every page reads them. Fees are full prices; nothing of ours lowers a trainer's
-- fee for your reputation (the game's own price is used at the trainer, Shop.lua), so a fee is
-- discounted at most once: by the game.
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
-- Honored with every faction (reaction 6: Calc.lua's 10% for a vendor).
C_Reputation = { GetFactionDataByID = function(id) return { factionID = id, reaction = 6 } end }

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

T.case("fees are full prices, discounted once at most (by the game, at the trainer)", function()
	local mana = Named("Mana Potion")
	Every(mana, 2, 5000, "Mana Potion's fee 5000 (warcraftdb's full price; was the Honored 4500)")
	T.eq(API.TrainerCost(mana), 5000, "API.TrainerCost: 5000 at Honored, not lowered again")
	local rows = Where.TrainerRows(mana)
	T.ok(rows ~= nil and rows[1] ~= nil and rows[1][2] == 5000, "a trainer row as the pages read it: 5000")
	Every(Named("Rugged Armor Kit"), 2, 5000, "Rugged Armor Kit 5000 (warcraftdb's Honored 4500 / 0.9)")
	Every(Named("Guardian Gloves"), 2, 2160, "Guardian Gloves 2160 (warcraftdb; Una/Hahrana only)")
	-- (A vendor's price is the one Calc lowers for reputation: its rule untouched.)
	T.ok(ns.Calc.Vendor ~= nil, "Calc.Vendor still there")
end)

return T.done()
