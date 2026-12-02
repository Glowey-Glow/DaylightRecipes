-- Craft cooldowns (Cooldowns.lua): only recipes with a cooldown of their own are listed. Right after
-- a craft the game reports the global cooldown (1.5 s) on every recipe at once; that is never a
-- recipe's cooldown (every recipe the character knew used to be listed, 2026-11-28). The list
-- saved before the fix is cleared once, keeping a cooldown still running for real.
-- Cooldowns.lua itself, loaded over this test's own saved tables and trade skill answers.
-- luacheck: globals C_TradeSkillUI time wipe
-- luacheck: read globals T CreateFrame Fire
local ROOT = rawget(_G, "ADDON_ROOT") or "."
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
local L = setmetatable({}, { __index = function(_, k) return k end })

local TAILORING = 197
local BOLT, MOONCLOTH, SHIRT, OWN = 2963, 18560, 2386, 99001
local NOW = 1000000

local function Load(account, char)
	local ns = { ok = true, L = L, state = { mode = "craft", line = TAILORING } }
	ns.RecipeNames = { [BOLT] = "Bolt of Linen Cloth", [MOONCLOTH] = "Mooncloth", [SHIRT] = "Brown Linen Shirt" }
	ns.Recipes = { [BOLT] = { TAILORING }, [MOONCLOTH] = { TAILORING }, [SHIRT] = { TAILORING } }
	local db = { account = account or {} }
	local c = char or {}
	c.known = c.known or { [TAILORING] = { [BOLT] = true, [MOONCLOTH] = true, [SHIRT] = true } }
	ns.Store = { DB = function() return db end, Char = function() return c end, version = 1 }
	assert(loadfile(ROOT .. "/Cooldowns.lua"))("DaylightRecipes", ns)
	return ns, db, c
end

-- The game's answers: cd[spell] = seconds left on GetRecipeCooldown.
local function Game(cd)
	C_TradeSkillUI = C_TradeSkillUI or {}
	local real = {}
	for _, k in ipairs({ "GetRecipeCooldown", "GetAllRecipeIDs", "GetRecipeInfo" }) do real[k] = C_TradeSkillUI[k] end
	C_TradeSkillUI.GetRecipeCooldown = function(spell) return cd[spell] or 0, false, 0, 0 end
	C_TradeSkillUI.GetAllRecipeIDs = function() return { BOLT, MOONCLOTH, SHIRT } end
	C_TradeSkillUI.GetRecipeInfo = function() return { learned = true } end
	return function() for k, fn in pairs(real) do C_TradeSkillUI[k] = fn end end
end

-- The trade skill opens and its list is read (as the event handler does, without waiting).
local function Open(ns)
	Fire("TRADE_SKILL_SHOW")   -- (the file's own frame hears it: a profession of yours is open)
	ns.Cooldowns.Record()
end

local realTime = time
local function At(t) time = function() return t end end

T.case("the global cooldown after a craft marks no recipe", function()
	At(NOW)
	local undo = Game({ [BOLT] = 1.5, [MOONCLOTH] = 1.5, [SHIRT] = 1.5 })
	local ns, db = Load()
	Open(ns)
	T.ok(not db.account.cooldownRecipes[BOLT], "Bolt of Linen Cloth: not a cooldown recipe")
	T.ok(not db.account.cooldownRecipes[SHIRT], "Brown Linen Shirt: not a cooldown recipe")
	T.ok(not ns.Cooldowns.IsCooldownRecipe(BOLT), "Bolt of Linen Cloth is not listed")
	T.ok(next(db.account.cooldownRecipes) == nil, "nothing was added to the account's list")
	T.ok(ns.Cooldowns.IsCooldownRecipe(MOONCLOTH), "Mooncloth is, by its name")
	undo()
	time = realTime
end)

T.case("a real cooldown (hours) is found and kept", function()
	At(NOW)
	local undo = Game({ [OWN] = 20 * 3600 })
	local ns, db = Load()
	C_TradeSkillUI.GetAllRecipeIDs = function() return { BOLT, OWN } end
	Open(ns)
	T.ok(db.account.cooldownRecipes[OWN], "a recipe with a 20-hour cooldown is remembered for the account")
	T.ok(not db.account.cooldownRecipes[BOLT], "one with none is not")
	undo()
	time = realTime
end)

T.case("the list saved before the fix is cleared once, a running cooldown kept", function()
	At(NOW)
	local undo = Game({})
	local account = { cooldownRecipes = { [BOLT] = true, [SHIRT] = true, [OWN] = true } }
	local char = { cooldowns = {
		[BOLT] = { at = 0, line = TAILORING },                        -- saved from the bad list: goes
		[SHIRT] = { at = NOW + 1, line = TAILORING },                 -- a GCD's second: goes
		[OWN] = { at = NOW + 3 * 86400, line = TAILORING },           -- three days left: a real one
		[MOONCLOTH] = { at = 0, line = TAILORING },                   -- named: stays
	} }
	local ns, db, c = Load(account, char)
	ns.Cooldowns.ReadyAt(BOLT, TAILORING)   -- (reads both lists: the clean-up runs on first use)
	T.ok(not db.account.cooldownRecipes[BOLT], "the account's old Bolt entry is gone")
	T.eq(db.account.cooldownRecipesV, 2, "the account list is marked clean")
	T.ok(c.cooldowns[BOLT] == nil, "the character's Bolt entry is gone")
	T.ok(c.cooldowns[SHIRT] == nil, "the character's one-second Shirt entry is gone")
	T.ok(c.cooldowns[OWN] ~= nil and db.account.cooldownRecipes[OWN], "the three-day cooldown is kept and seen again")
	T.ok(c.cooldowns[MOONCLOTH] ~= nil, "Mooncloth stays")
	-- (Once: a later bad entry isn't swept, and a fresh real one is never lost.)
	db.account.cooldownRecipes[BOLT] = true
	ns.Cooldowns.IsCooldownRecipe(BOLT)
	T.ok(db.account.cooldownRecipes[BOLT], "the clean-up doesn't run twice")
	undo()
	time = realTime
end)

-- The plugin API's Cooldown and ReadyIn (API.lua, for Glowey's Recipes: Profit): this file's list
-- and times, not names alone. (2026-12-02: Profit said "On cooldown." of every Transmute, ready or
-- not, and API.Cooldown missed a recipe the game reported one for under another name.)
T.case("API.Cooldown and API.ReadyIn: the cooldowns of this file", function()
	At(NOW)
	local undo = Game({})
	local account = { cooldownRecipes = { [OWN] = true }, cooldownRecipesV = 2 }
	local char = { cooldownsV = 2, cooldowns = {
		[MOONCLOTH] = { at = NOW + 3 * 3600 + 5 * 60, line = TAILORING },
		[OWN] = { at = 0, line = TAILORING },
	} }
	local ns = Load(account, char)
	ns.Calc = { AH = function(id) return id ~= 7 and 100 or nil end }
	local wasDR = rawget(_G, "DaylightRecipes")
	assert(loadfile(ROOT .. "/API.lua"))("DaylightRecipes", ns)
	local API = _G.DaylightRecipes.API
	T.ok(API.Cooldown(MOONCLOTH), "Mooncloth has one (its name)")
	T.ok(API.Cooldown(OWN), "a recipe the game reported one for has one (no name tells)")
	T.ok(not API.Cooldown(BOLT), "a bolt hasn't")
	local left, wait = API.ReadyIn(MOONCLOTH)
	T.eq(left, 3 * 3600 + 5 * 60, "Mooncloth: ready in 3h 5m (seconds)")
	T.eq(wait, "3h 5m", "and said so")
	left, wait = API.ReadyIn(OWN)
	T.eq(left, 0, "the other: ready now")
	T.eq(wait, nil, "nothing to say")
	T.eq(API.ReadyIn(BOLT), nil, "a bolt: no cooldown at all")
	At(NOW + 4 * 3600)
	T.eq(API.ReadyIn(MOONCLOTH), 0, "four hours on: Mooncloth is ready")
	-- FromAddon: the price in use is a picked addon's (PriceSources.lua) only when that addon gave it.
	T.eq(API.FromAddon(5), false, "no addon picked: ours")
	ns.Sources = { External = function() return { id = "tsm" } end, Get = function(id) return id == 5 and 100 or nil end }
	T.eq(API.FromAddon(5), true, "TSM picked and it has the price: TSM's")
	T.eq(API.FromAddon(6), false, "TSM picked, no price of its own: ours (the fallback)")
	T.eq(API.FromAddon(7), false, "no price at all")
	_G.DaylightRecipes = wasDR
	undo()
	time = realTime
end)

return T.done()
