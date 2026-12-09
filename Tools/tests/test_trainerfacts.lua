-- TrainerFacts.lua: what trainers really ask, read at the trainer's window and kept for the account,
-- then laid over the recipe data wherever a trainer's skill or fee for an NPC is read.
--   Part 1, on mocks.lua's strict trainer (and the real Shop.lua's service-to-recipe match): what a
--   window read keeps (only what the data doesn't already say, a full fee only at Neutral or Friendly), a secret
--   GUID and a fight read nothing, a row seen agreeing with the data again is dropped.
--   Part 2, on the real data files, Where.lua and API.lua (as test_fixes.lua loads them): the nearest
--   trainer is the one who'd teach you by what was read (Therum Deepforge, Rough Bronze Leggings),
--   the fee read wins, a split is settled by the lowest value read, and a reading never raises another
--   trainer's row.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI C_Reputation GetItemInfo UnitFactionGroup wipe bit
-- luacheck: globals issecretvalue UnitGUID UnitReaction InCombatLockdown C_Map
-- luacheck: read globals T Fire LoadGloweyLib
local ROOT = ADDON_ROOT

-- ---- the game's side, as TrainerFacts.lua asks it -------------------------------------------------
local W = { npc = 5511, reaction = 4, secret = false, fight = false }
function issecretvalue(v) return W.secret and type(v) == "string" and v:find("^Creature") ~= nil end
function UnitGUID(unit)
	if unit ~= "npc" or not W.npc then return nil end
	return ("Creature-0-4170-0-12-%d-0000ABCDEF"):format(W.npc)
end
function UnitReaction(unit, other)
	assert(unit == "npc" and other == "player", "UnitReaction asked of the trainer, toward you")
	return W.reaction
end
function InCombatLockdown() return W.fight end

local function Load(file, into)
	assert(loadfile(ROOT .. "/" .. file))("DaylightRecipes", into)
end

-- ===================================================================================================
-- Part 1: the window read
-- ===================================================================================================
-- Spell 2668's trainers disagree (105 at Therum Deepforge, 80 at Clarise Gnarltree); 2669's agree.
NS.Recipes = { [2668] = { 164 }, [2669] = { 164 }, [2670] = { 164 } }
NS.Trainers = {
	[2668] = { { 5511, 300, 105 }, { 3136, 300, 80 } },
	[2669] = { { 5511, 200, 90 }, { 3136, 200, 90 } },
	[2670] = { { 3136, 100, 50 } },
}
Load("TrainerFacts.lua", NS)
local TF = NS.TrainerFacts
local db = NS.Store.DB()

local function Service(spell, kind, req, cost)
	return { name = "Spell " .. spell, kind = kind, req = req, cost = cost, spell = spell }
end
local function Visit(services)
	T.trainer(services)
	T.run(1)
	T.leaveTrainer()
	T.run(1)
end
local function Kept(npc, spell) return db.trainers and db.trainers[npc] and db.trainers[npc][spell] end

T.case("a trainer's window: what the data doesn't say is kept, the rest isn't", function()
	W.npc, W.reaction = 5511, 4
	local was, store = TF.version, NS.Store.version
	Visit({
		{ name = "Blacksmithing", kind = "header" },
		Service(2668, "available", 80, 300),      -- data: 105 here
		Service(2669, "unavailable", 90, 200),    -- the data's own values
		Service(2670, "used", 50, 100),           -- the data names another trainer only
		{ name = "Not A Recipe", kind = "available", req = 10, cost = 5 },
	})
	local e = Kept(5511, 2668)
	T.ok(type(e) == "table", "Therum's 2668 kept")
	T.eq(e.skill, 80, "the skill the trainer asks: 80")
	T.eq(e.fee, 300, "the full fee (Neutral)")
	T.eq(e.at, GAME.clock, "when it was seen")
	T.eq(Kept(5511, 2669), nil, "2669 agrees with the data: not kept")
	local x = Kept(5511, 2670)
	T.ok(x ~= nil and x.skill == 50, "a trainer the data doesn't name for 2670: kept")
	T.eq(x and x.fee, nil, "no fee kept for a service you know already (the game shows none)")
	T.ok(TF.version > was, "the facts' version moved")
	T.ok(NS.Store.version > store, "the Leveling Guide's key moved")
	local n = 0
	for _ in pairs(db.trainers[5511]) do n = n + 1 end
	T.eq(n, 2, "nothing else kept")
end)

T.case("a discounted price keeps the skill only", function()
	W.npc, W.reaction = 3136, 6   -- Honored: 10% off
	Visit({ Service(2668, "available", 80, 270) })
	local e = Kept(3136, 2668)
	T.ok(e ~= nil and e.skill == 80, "2668 is a split: the agreeing 80 is kept as its proof")
	T.eq(e and e.fee, nil, "an Honored price is not the full fee: none kept")
	-- (A full fee read before stays when a later visit is discounted.)
	W.npc, W.reaction = 5511, 6
	Visit({ Service(2668, "available", 80, 270) })
	T.eq(Kept(5511, 2668).fee, 300, "Therum's full fee from the Neutral visit stays")
end)

-- Friendly is no discount on Forever (Calc.lua's DISCOUNT: the prices the account's characters
-- paid at Friendly capitals were the full ones): a Friendly reading is a full fee.
T.case("a Friendly price is the full fee", function()
	W.npc, W.reaction = 3136, 5
	Visit({ Service(2668, "available", 80, 300) })
	local e = Kept(3136, 2668)
	T.eq(e and e.fee, 300, "Friendly: the fee read is kept as the full fee")
end)

T.case("a secret GUID: nothing read", function()
	W.npc, W.reaction, W.secret = 10276, 4, true
	local was = TF.version
	Visit({ Service(2668, "available", 70, 300) })
	W.secret = false
	T.eq(db.trainers[10276], nil, "nothing kept for a trainer whose GUID is secret")
	T.eq(TF.version, was, "nothing changed")
end)

T.case("in a fight: nothing read, the next update after it reads", function()
	W.npc, W.reaction, W.fight = 10276, 4, true
	T.trainer({ Service(2669, "available", 95, 200) })
	T.run(1)
	T.eq(db.trainers[10276], nil, "nothing read in a fight")
	W.fight = false
	Fire("TRAINER_UPDATE")
	T.run(1)
	T.leaveTrainer()
	local e = Kept(10276, 2669)
	T.ok(e ~= nil and e.skill == 95, "read at the next update, out of the fight")
end)

T.case("a row seen agreeing with the data is dropped", function()
	W.npc, W.reaction = 10276, 4
	NS.Trainers[2669][3] = { 10276, 200, 90 }   -- (a newer data addon names this trainer at 90)
	Visit({ Service(2669, "available", 90, 200) })
	T.eq(db.trainers[10276], nil, "the kept row is gone, and its NPC with it")
end)

T.case("closed or not a profession trainer: nothing read", function()
	W.npc = 4258
	GAME.trainer, GAME.services = false, { Service(2669, "available", 1, 1) }
	T.eq(TF.Read(), false, "no trainer open: nothing")
	T.eq(db.trainers[4258], nil, "nothing kept")
end)

-- ===================================================================================================
-- Part 2: the real data, Where.lua and API.lua
-- ===================================================================================================
function UnitFactionGroup() return "Alliance" end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo() return nil end
C_TradeSkillUI = {
	GetAllRecipeIDs = function() return {} end,
	GetRecipeInfo = function() return { learned = false, canSkillUp = false, numSkillUps = 0 } end,
}
C_Reputation = { GetFactionDataByID = function(id) return { factionID = id, reaction = 4 } end }
-- Standing in Stormwind, beside Therum Deepforge (Npcs.lua: Stormwind City 1453, 63.7, 37).
C_Map = {
	GetBestMapForUnit = function() return 1453 end,
	GetPlayerMapPosition = function() return { GetXY = function() return 0.637, 0.371 end } end,
	GetMapInfo = function() return nil end,
}

local ns = { ok = true, state = {} }
local function load(file) Load(file, ns) end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
load("DataLink.lua")
local toc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_Data.toc", "r"))
for line in toc:lines() do
	local name = line:gsub("\r", ""):match("^Data[\\/](.+%.lua)$")
	if name then load("DaylightRecipes_Data/Data/" .. name) end
end
toc:close()
local db2 = {}
ns.Get = function() return nil end
ns.Faction = function() return "A" end
ns.SpellName = function(id) return ns.RecipeNames[id] end
ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
ns.Changed = function() end
ns.Print = function() end
ns.Store = { version = 0, DB = function() return db2 end, Char = function() return { targets = {}, plans = {} } end,
	Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end,
	WhoKnows = function() return {} end, SeenVendor = function() return nil end, SaveKnown = function() end }
ns.Prices = { Mogul = function() return false end, Has = function() return false end, Get = function() return nil end }
load("Floors.lua")
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("API.lua")
load("TrainerFacts.lua")
local Where, API, TF2 = ns.Where, ns.API or DaylightRecipes.API, ns.TrainerFacts
-- (The window's service -> recipe match: Shop.lua's, stood in for by the services' own spells.)
local open = {}
ns.Shop = { ServiceSpell = function(i) return open[i] and open[i].spell end }

-- A trainer's window read: npc, then { spell, skill, fee } services.
local function Read(npc, reaction, list)
	W.npc, W.reaction = npc, reaction or 4
	open = {}
	for i, s in ipairs(list) do open[i] = Service(s[1], "available", s[2], s[3]) end
	GAME.trainer, GAME.services = true, open
	TF2.Read()
	GAME.trainer = false
end
local function Row(spell, npc)
	for _, rec in ipairs(ns.Trainers[spell]) do
		if rec[1] == npc then return rec end
	end
end

-- A trainer's row as every reader sees it (Where.TrainerRows: what was read in game wins).
local function Seen(spell, npc)
	for _, rec in ipairs(Where.TrainerRows(spell) or {}) do
		if rec[1] == npc then return rec end
	end
end

local LEGGINGS, THERUM, CLARISE = 2668, 5511, 3136
T.case("Therum Deepforge read at 80: his row asks 80, with his fee", function()
	T.eq(ns.Npcs[THERUM][1], "Therum Deepforge", "(5511 is Therum Deepforge)")
	-- The data as it was before Data/Fixes.lua's split rule: Therum asking 105.
	Row(LEGGINGS, THERUM)[3] = 105
	Where.ForgetTrainers()
	T.eq(Seen(LEGGINGS, THERUM)[3], 105, "with the data alone: 105")
	Read(THERUM, 4, { { LEGGINGS, 80, 250 } })
	local who = Seen(LEGGINGS, THERUM)
	T.eq(who and who[3], 80, "what Therum asks in game wins: his row asks 80")
	T.eq(who and who[2], 250, "his fee as read")
	T.eq(Row(LEGGINGS, THERUM)[3], 105, "the data's own row is left as it is")
	T.eq(API.TrainerCost(LEGGINGS), 250, "API.TrainerCost: the fee read")
	local trained
	for _, g in ipairs(Where.Sources(LEGGINGS)) do
		if g.kind == "trainer" then trained = g end
	end
	local line
	for _, l in ipairs(trained and trained.lines or {}) do
		if l.name == "Therum Deepforge" then line = l end
	end
	T.eq(line and line.note, ns.Calc.Money(250), "the recipe page's Trainer line: the fee read")
end)

-- A split made for the test over real NPCs: Therum 130, Clarise 105, Rotgath 130.
local SPLIT, ROTGATH = 999001, 10276
ns.Recipes[SPLIT] = { 164, { 130, 140, 150, 160 }, {}, {}, false }
T.case("a split: the lowest value read stands in for the trainers not read", function()
	ns.Trainers[SPLIT] = { { THERUM, 500, 130 }, { CLARISE, 500, 105 }, { ROTGATH, 500, 130 } }
	Where.ForgetTrainers()
	T.eq(Where.Required(SPLIT), 105, "(the data alone: 105, the lowest)")
	T.eq(Seen(SPLIT, THERUM)[3], 130, "(the data alone: Therum asks 130)")
	Read(CLARISE, 6, { { SPLIT, 100, 450 } })
	T.eq(Where.Required(SPLIT), 100, "learn skill: 100, as read")
	local who = Seen(SPLIT, THERUM)
	T.eq(who and who[3], 100, "Therum is taken to teach it at 100 too (the split's best guess)")
	T.ok(who and who.guessed == true, "his row marked as a guess")
	T.eq(API.TrainerCost(SPLIT), 500, "a discounted fee read changes no fee")
end)

T.case("a single reading never raises another trainer's row", function()
	ns.Trainers[SPLIT] = { { THERUM, 500, 130 }, { CLARISE, 500, 105 }, { ROTGATH, 500, 130 } }
	db2.trainers = nil
	TF2.version = TF2.version + 1
	Where.ForgetTrainers()
	Read(THERUM, 4, { { SPLIT, 140, 500 } })
	T.eq(Where.TrainerRows(SPLIT)[1][3], 140, "Therum's own row: 140, as read")
	T.eq(Where.TrainerRows(SPLIT)[2][3], 105, "Clarise's stays 105")
	T.eq(Where.TrainerRows(SPLIT)[3][3], 130, "Rotgath's stays 130")
	T.eq(Where.Required(SPLIT), 105, "the learn skill stays 105")
end)

T.case("no split: another trainer's reading changes nothing else", function()
	ns.Trainers[SPLIT] = { { THERUM, 500, 130 }, { CLARISE, 500, 130 } }
	db2.trainers = nil
	TF2.version = TF2.version + 1
	Where.ForgetTrainers()
	Read(CLARISE, 4, { { SPLIT, 110, 500 } })
	T.eq(Where.TrainerRows(SPLIT)[2][3], 110, "Clarise's own row: 110")
	T.eq(Where.TrainerRows(SPLIT)[1][3], 130, "Therum's stays 130: the data agreed, nothing to settle")
end)

return T.done()
