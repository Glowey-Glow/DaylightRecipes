-- What the market takes (Calc.Takes, Calc.Signal, Calc.SellPrice: the public API's Takes, Signal
-- and SellPrice, which Glowey's Recipes: Profit reads), and Craft Next (Plan.lua: the recipe list's
-- mark on the best recipe to skill up with), on the plugin's real Calc.lua, Where.lua and Plan.lua
-- over its real data files, with a mocked game.
-- luacheck: globals GAME NS ADDON_ROOT DaylightRecipesDB C_TradeSkillUI GetItemInfo UnitFactionGroup wipe bit C_Reputation
-- luacheck: read globals T LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/Calc.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "Calc.lua not found")

-- ---- the game ----------------------------------------------------------------------------------
-- ah: an item's Auction House price (false: none; every other item 1s), age: how long ago it was
-- seen, q: how many were listed (nil: not told), sell: its vendor price, bind: its bind type,
-- held: how many you hold, standing: your standing with a faction.
local W = { known = {}, ah = {}, sell = {}, age = {}, q = {}, bind = {}, held = {}, standing = {} }
function UnitFactionGroup() return "Alliance" end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = nil
function GetItemInfo(id) return "Item" .. id, nil, 1, nil, nil, nil, nil, nil, nil, nil, W.sell[id], nil, nil, W.bind[id] or 0 end
C_Reputation = { GetFactionDataByID = function(id) return { name = "Faction" .. id, reaction = W.standing[id] or 4 } end }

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
for _, f in ipairs({ "Recipes", "Sources", "Client", "Fixes", "Npcs", "Polestar", "Corrections", "Disenchant" }) do load("DaylightRecipes_Data/Data/" .. f .. ".lua") end

local function Data(spell) return ns.Calc.Thresholds(spell) or ns.Recipes[spell][2] end
local function GameColor(spell, skill)
	local t = Data(spell)
	if skill >= t[4] then return 3 end
	if skill >= t[3] then return 2 end
	if skill >= t[2] then return 1 end
	return 0
end
C_TradeSkillUI = {
	GetAllRecipeIDs = function()
		local out = {}
		for id in pairs(W.known) do out[#out + 1] = id end
		return out
	end,
	GetRecipeInfo = function(id)
		if not W.known[id] then return { learned = false, canSkillUp = false, numSkillUps = 0 } end
		local color = GameColor(id, S.skill)
		local can = color ~= 3 and not (S.max > 0 and S.skill >= S.max)
		return { learned = true, relativeDifficulty = color, canSkillUp = can, numSkillUps = can and 1 or 0 }
	end,
}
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
ns.SpellName = function(id) return ns.RecipeNames[id] or ("Spell" .. id) end
ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
ns.Changed = function() end
ns.Print = function() end
local char = {}
ns.Store = {
	version = 0,
	Char = function() return char end,
	Count = function(id)
		local n = W.held[id] or 0
		return { mine = n, bags = n, bank = 0, mail = 0, alts = {}, altTotal = 0 }
	end,
	WhoKnows = function() return {} end,
	SeenVendor = function() return nil end,
	SaveKnown = function() end,
}
ns.Prices = {
	Mogul = function() return false end,
	Has = function() return true end,
	Get = function(id)
		local v = W.ah[id]
		if v == false then return nil end
		return v or 100
	end,
	Age = function(id) return W.age[id] or 3600 end,
	Quantity = function(id) return W.q[id] end,
}
load("Calc.lua")
load("Zone.lua")
load("Where.lua")
load("Plan.lua")
local Calc = ns.Calc
Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end

local POTION = 858      -- Lesser Healing Potion's item
local function reset()
	W.ah, W.sell, W.age, W.q, W.bind, W.held, W.standing = {}, {}, {}, {}, {}, {}, {}
	W.history = nil
end

T.case("Calc.Takes: a tenth of what's listed (1 to 10), or what sells a day times the days", function()
	reset()
	Calc.Forget()
	W.q[POTION] = 31
	T.eq(Calc.Takes(POTION, 2), 3, "31 listed: 3")
	W.q[POTION] = 5
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 1, "5 listed: at least 1")
	W.q[POTION] = 5000
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 10, "5000 listed: at most 10")
	W.q[POTION] = 0
	Calc.Forget()
	T.eq(Calc.Takes(POTION, 2), 0, "none listed: none")
	-- (A history reader's days, which know how many were listed: 1000, 960, 920, 880 at one price:
	-- about 40 go a day; two days of them: 80.)
	local today = math.floor(time() / 86400)
	Calc.AddHistory(function(id)
		if id ~= POTION or not W.history then return nil end
		return { today - 3, 500, 1000, today - 2, 500, 960, today - 1, 500, 920, today, 500, 880 }
	end)
	W.q[POTION], W.history = 880, true
	Calc.Forget()
	local s = Calc.Signal(POTION)
	T.ok(s and math.abs((s.sold or 0) - 40) < 1e-6, "the history says about 40 go a day")
	T.eq(s and s.usual, 500, "and its usual price is the week's median")
	T.eq(Calc.Takes(POTION, 2), 80, "the market takes 80 over two days")
	W.ah[POTION] = 900
	Calc.Forget()
	T.eq(Calc.SellPrice(POTION), 500, "a price above the usual sells at the usual")
end)

T.case("Craft Next: your orange and yellow recipes, cheapest a point first", function()
	reset()
	local FIRST_AID = 129
	S.line, S.name, S.skill, S.max, S.linked = FIRST_AID, "First Aid", 40, 75, false
	W.known = {}
	for spell, data in pairs(ns.Recipes) do
		if data[1] == FIRST_AID and type(data[2]) == "table" and (data[2][1] or 0) <= 40 then W.known[spell] = true end
	end
	ns.Store.version = ns.Store.version + 1
	Calc.Forget()
	ns.Plan.Forget()
	local list = ns.Plan.CraftNext(5)
	T.ok(#list >= 1 and #list <= 5, "some recipes, at most five (" .. #list .. ")")
	for i, e in ipairs(list) do
		T.ok(W.known[e.spell], "a recipe you know: " .. e.spell)
		T.ok(e.step <= 2, "orange or yellow now: " .. e.spell)
		T.ok(e.chance > 0, "it gives points")
		if i > 1 and e.perPoint and list[i - 1].perPoint then
			T.ok(list[i - 1].perPoint <= e.perPoint + 1e-6, "cheapest a point first")
		end
	end
	T.eq(ns.Plan.CraftNext(5)[1].spell, list[1].spell, "asked again: the same best")
	T.eq(ns.Plan.RankName(150), ns.L["Journeyman"], "the rank names the pages say")
	S.linked = true
	T.eq(#ns.Plan.CraftNext(5), 0, "someone else's recipes: none")
	S.linked = false
end)

return T.done()
