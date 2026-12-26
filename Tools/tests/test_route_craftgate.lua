-- The craft gate (Craft.lua, DDS-04 ruling 2026-12-20): Craft.Count counts a recipe only when the game says it is learned
-- (C_TradeSkillUI.GetRecipeInfo(spell).learned == true, as Blizzard's own Create button asks:
-- Blizzard_Professions/Blizzard_ProfessionsCrafting.lua:713 on Forever 1.60.1.71542) and GetCraftableCount answers a
-- number of 1 or more; Craft.Make asks the same again at the press (an enchant on a kept item: learned only).
-- Negative controls, so a fixture that marks recipes learned (test_tips_route, test_enchantnext, test_stepcount) can't
-- hide a broken gate: an unlearned recipe, an unknown one (no answer from GetRecipeInfo) and an automatic one the game
-- doesn't report learned are never counted or cast; a learned one is (positive control).
-- "Automatic" here: a recipe learned with the profession (the data's ns.AutomaticRecipes; RouteData.lua gives it src
-- "auto", and the route counts it known without a visit). Craft.lua has no rule of its own for it: like Blizzard's Create,
-- only the game's learned answer counts, so an automatic recipe is made exactly when the game reports it learned.
-- The spells are stand-ins in a stand-in game; the automatic mark is set here, not read from the data.
-- Expected: passes on r-1 and later copies with the gate; FAILS on j-2 (no gate: Count is GetCraftableCount alone).
-- luacheck: globals C_TradeSkillUI CreateFrame
-- luacheck: read globals T LoadGloweyLib
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local L = setmetatable({}, { __index = function(_, k) return k end })

local LEARNED, UNLEARNED, UNKNOWN, AUTO_ON, AUTO_OFF, NO_COUNT = 90001, 90002, 90003, 90004, 90005, 90006
local ENCHANT_OFF = 90007
local LINE = 129

-- The game: what GetRecipeInfo answers for each recipe (nil: no answer at all), and how many the bags make.
local INFO = {
	[LEARNED] = { learned = true },
	[UNLEARNED] = { learned = false },
	[AUTO_ON] = { learned = true },
	[AUTO_OFF] = { learned = false },
	[NO_COUNT] = { learned = true },
	[ENCHANT_OFF] = { learned = false, isEnchantingRecipe = true },
}
local CAN = { [LEARNED] = 5, [UNLEARNED] = 5, [UNKNOWN] = 5, [AUTO_ON] = 5, [AUTO_OFF] = 5, [NO_COUNT] = nil, [ENCHANT_OFF] = 5 }
local casts = {}

local function Load()
	local ns = { ok = true, L = L, state = {}, Plural = function(_, a) return a end }
	LoadGloweyLib(ns)
	ns.Recipes = {}
	for _, id in ipairs({ LEARNED, UNLEARNED, UNKNOWN, AUTO_ON, AUTO_OFF, NO_COUNT, ENCHANT_OFF }) do
		ns.Recipes[id] = { LINE, { 1, 30, 45, 60 }, { 2589, 1 } }
	end
	ns.AutomaticRecipes = { [AUTO_ON] = true, [AUTO_OFF] = true }
	ns.Route = { Step = function() return nil end }
	ns.API = { Button = function(parent) local b = CreateFrame("Button", nil, parent) b.text = CreateFrame("Frame") return b end }
	C_TradeSkillUI = {
		GetRecipeInfo = function(id) return INFO[id] end,
		GetCraftableCount = function(id) return CAN[id] end,
		CraftRecipe = function(spell, n) casts[#casts + 1] = { spell = spell, n = n } end,
		CraftEnchant = function(spell, n) casts[#casts + 1] = { spell = spell, n = n, enchant = true } end,
	}
	local makeFrame = CreateFrame
	CreateFrame = function(...)
		local f = makeFrame(...)
		rawset(f, "RegisterUnitEvent", function(self, e) self:RegisterEvent(e) end)
		return f
	end
	assert(loadfile(ROOT .. "/Craft.lua"))("DaylightRecipes", ns)
	CreateFrame = makeFrame
	return ns.Craft
end
local Craft = Load()

-- A press: what Make answered and what reached the game.
local function Press(spell, n, target)
	local before = #casts
	local ok = Craft.Make(spell, n, target)
	local cast = #casts > before
	Craft.Cancel()
	return ok, cast
end

T.case("a learned recipe with materials: counted and cast (positive control)", function()
	T.eq(Craft.Count(LEARNED), 5, "counted: what the bags make")
	local ok, cast = Press(LEARNED, 3)
	T.ok(ok, "Create pressed")
	T.ok(cast, "the game asked to craft")
end)

T.case("an unlearned recipe: never counted, never cast", function()
	T.eq(Craft.Count(UNLEARNED), 0, "not counted, whatever the bags make")
	local ok, cast = Press(UNLEARNED, 3)
	T.ok(not ok, "Create refused")
	T.ok(not cast, "nothing asked of the game")
end)

T.case("an unknown recipe (GetRecipeInfo answers nothing): never counted, never cast", function()
	T.eq(Craft.Count(UNKNOWN), 0, "not counted")
	local ok, cast = Press(UNKNOWN, 3)
	T.ok(not ok, "Create refused")
	T.ok(not cast, "nothing asked of the game")
end)

T.case("an automatic recipe: made exactly when the game reports it learned", function()
	T.eq(Craft.Count(AUTO_ON), 5, "reported learned: counted")
	local ok, cast = Press(AUTO_ON, 2)
	T.ok(ok and cast, "and cast")
	T.eq(Craft.Count(AUTO_OFF), 0, "automatic in the data but not reported learned: not counted")
	ok, cast = Press(AUTO_OFF, 2)
	T.ok(not ok and not cast, "nor cast")
end)

T.case("a learned recipe with no number from the game: not counted, not cast", function()
	T.eq(Craft.Count(NO_COUNT), 0, "no number: 0")
	local ok, cast = Press(NO_COUNT, 1)
	T.ok(not ok and not cast, "Create refused")
end)

T.case("an unlearned enchant on a kept item: not cast", function()
	local target = { guid = "bag-guid-1", location = { kind = "bag", IsEquipmentSlot = function() return false end } }
	local ok, cast = Press(ENCHANT_OFF, 1, target)
	T.ok(not ok, "refused")
	T.ok(not cast, "nothing asked of the game")
end)

return T.done()
