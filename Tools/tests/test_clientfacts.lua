-- The data addon's game facts against the game client's own tables (the local export of the
-- installed client, build 1.60.1.71309; the game-data skill's gd.py reads the same): the client is
-- the truth. On the real data files in the data addon's .toc order, with the real Calc.lua,
-- Where.lua and API.lua (as test_fixes.lua loads them). Each value names its table and row.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI C_Reputation GetItemInfo UnitFactionGroup wipe bit
-- luacheck: read globals T LoadGloweyLib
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
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo() return nil end
C_TradeSkillUI = {
	GetAllRecipeIDs = function() return {} end,
	GetRecipeInfo = function() return { learned = false, canSkillUp = false, numSkillUps = 0 } end,
}
C_Reputation = { GetFactionDataByID = function(id) return { factionID = id, reaction = 4 } end }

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
local toc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_Data.toc", "r"))
for line in toc:lines() do
	local name = line:gsub("\r", ""):match("^Data[\\/](.+%.lua)$")
	if name then load("DaylightRecipes_Data/Data/" .. name) end
end
toc:close()
T.eq(ns.ClientLearn, nil, "Data/Client.lua set its learn skills and left")
T.eq(ns.ClientCooldowns, nil, "Data/Client.lua set its cooldowns and left")

ns.Get = function() return nil end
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

local function Has(list, id, count)
	for i = 1, #list, 2 do
		if list[i] == id then return list[i + 1] == count end
	end
	return false
end

T.case("the 300-330 recipes the old partial client copy lacked (Grovekeeper Trousers)", function()
	-- SkillLineAbility Spell=1292920: SkillLine 165, TrivialSkillLineRankLow 320, High 330.
	-- SpellReagents: 274030 x5, 15407 x4, 248825 x24, 14341 x8. SpellEffect (24): 273884.
	-- ItemXItemEffect / ItemEffect (TriggerType 6): item 273952 teaches it; ItemSparse 273952
	-- RequiredSkillRank 300.
	local row = ns.Recipes[1292920]
	T.ok(type(row) == "table", "Grovekeeper Trousers is in the data")
	T.eq(row[1], 165, "Leatherworking")
	T.eq(row[2][1], 300, "learned at 300 (its pattern asks 300)")
	T.eq(row[2][2], 320, "yellow 320")
	T.eq(row[2][4], 330, "gray 330")
	T.ok(Has(row[3], 274030, 5) and Has(row[3], 15407, 4) and Has(row[3], 248825, 24) and Has(row[3], 14341, 8), "its four materials")
	T.eq(row[4][1], 273884, "makes Grovekeeper Trousers")
	T.eq(row[5], 273952, "taught by Pattern: Grovekeeper Trousers")
	T.eq(ns.RecipeNames[1292920], "Grovekeeper Trousers", "SpellName")
	-- Smoking Heart of the Mountain (SkillLineAbility 15596: 285 / 325; ItemSparse 11813 asks 265).
	local heart = ns.Recipes[15596]
	T.ok(type(heart) == "table", "Smoking Heart of the Mountain is in the data")
	T.eq(heart[2][1], 265, "learned at 265")
	T.eq(heart[2][2], 285, "yellow 285")
	T.eq(heart[2][4], 325, "gray 325")
	T.eq(heart[5], 11813, "taught by Formula: Smoking Heart of the Mountain")
end)

T.case("learn skill of a recipe only an item teaches: the item's RequiredSkillRank", function()
	-- ItemSparse 274049 (Schematic: 9-60 Battery Pack) RequiredSkillRank 125; the data had 0 and
	-- requirementKnown false, so no skill was asked at all.
	T.eq(ns.Recipes[1293088][2][1], 125, "9-60 Battery Pack: learned at 125")
	T.eq(Where.Required(1293088), 125, "Where.Required: 125")
	-- ItemSparse 273096 (Pattern: Tanning Rack) RequiredSkillRank 125; the data had 140.
	T.eq(Where.Required(1263031), 125, "Tanning Rack: 125")
	-- ItemSparse 241651 (Recipe: Major Discolored Healing Potion) RequiredSkillRank 250; ForeverDB.app 290.
	T.eq(Where.Required(1231583), 250, "Major Discolored Healing Potion: 250")
	-- A trainer teaches the Novice sashes: the trainer's skill stays (the item asks 50, the trainers 35).
	T.eq(Where.Required(1257368), 35, "Novice Arcanist's Sash keeps its trainers' 35")
end)

T.case("cooldowns: the client's SpellCooldowns and SpellCategory", function()
	-- SpellCategories 17187 -> Category 310; SpellCooldowns 17187 CategoryRecoveryTime 169200000 ms.
	T.eq(ns.RecipeMeta[17187].cooldown, 169200, "Transmute: Arcanite, 47 hours")
	T.eq(ns.RecipeMeta[17559].cooldown, 82800, "Transmute: Air to Fire, 23 hours")
	-- SpellCooldowns 18560 RecoveryTime 342000000 ms.
	T.eq(ns.RecipeMeta[18560].cooldown, 342000, "Mooncloth, 95 hours")
	T.eq(API.Cooldown(17187), true, "API.Cooldown: Transmute: Arcanite")
	-- 19047 Cured Rugged Hide: no SpellCooldowns or SpellCategories row in the client.
	T.eq(ns.RecipeMeta[19047] and ns.RecipeMeta[19047].cooldown, nil, "Cured Rugged Hide: none in the data")
end)

T.case("Polestar's recipe items: only items the client has", function()
	-- Item 7988 (Plans: Ornate Mithril Boots in Classic) has no ItemSparse row in this client.
	T.eq(ns.PolestarTeach[9979], nil, "Ornate Mithril Boots: no item named")
	T.eq(ns.PolestarTeach[26086], nil, "Felcloth Bag: item 21369 has no ItemSparse row")
	-- ItemSparse 7192 Schematic: Goblin Rocket Boots, teaches 8895 (ItemXItemEffect).
	T.eq(ns.PolestarTeach[8895], 7192, "Goblin Rocket Boots keeps its schematic")
end)

-- Data/Banks.lua (owner report 2026-12-17: a Dwarf in Ironforge sent to the bank): the open world's
-- bankers, each in ns.Npcs with its side and a place, Where.Nearest's way. Ironforge's Vault is there.
T.case("bankers: every one placed, Ironforge's for the Alliance", function()
	T.ok(type(ns.Banks) == "table" and #ns.Banks >= 20, "the bankers: " .. tostring(ns.Banks and #ns.Banks))
	local ironforge
	for _, id in ipairs(ns.Banks) do
		local rec = ns.Npcs[id]
		T.ok(type(rec) == "table" and type(rec[3]) == "table" and rec[3][2] and rec[3][3], "banker " .. id .. " has a place")
		if rec and rec[3] and rec[3][2] == 1455 and rec[2] == "A" then ironforge = id end
	end
	T.ok(ironforge, "an Alliance banker in Ironforge (uiMap 1455)")
	local name, place = ns.Where.Nearest(ns.Banks)
	T.ok(name and place and place.mapID, "Where.Nearest places one")
end)

return T.done()
