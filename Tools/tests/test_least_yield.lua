-- A recipe that makes 2 to 4 (audit 2026-12-26, ruling 7): the crafts for a number of units, and what queued crafts cover,
-- go by the fewest one makes. They went by the average, 3: 20 units were 7 crafts, which can make 14. What a craft costs and
-- sells for stays the average's.
-- Real: Calc.lua, Store.lua, API.lua, Queue.lua, Data/WorkLists.lua, UI/AltLines.lua.
-- luacheck: no global
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end

local ENGINEERING = 202
local POWDER, BOMB, ROCKET, BOLT, SCREW, PLATE = 4357, 4360, 4361, 4359, 4362, 4363
local BOMBS, ROCKETS, BOLTS, SCREWS, PLATES, NOTHING, ZERO = 3920, 3921, 3922, 3923, 3924, 3925, 3926
local ME, ALT = "Player-6800-0000BBBB", "Player-6800-0000CCCC"
local STEPS = { 1, 10, 20, 30 }
local RECIPES = {
	[BOMBS] = { ENGINEERING, STEPS, { POWDER, 1 }, { BOMB, 3 } },
	[ROCKETS] = { ENGINEERING, STEPS, { BOMB, 20 }, { ROCKET, 1 } },
	[BOLTS] = { ENGINEERING, STEPS, { POWDER, 2 }, { BOLT, 2 } },         -- always two
	[SCREWS] = { ENGINEERING, STEPS, { POWDER, 2 }, { SCREW, 2.5 } },     -- the game gives none, the data an average
	[PLATES] = { ENGINEERING, STEPS, { POWDER, 2 }, { PLATE } },          -- the data names no count
	[NOTHING] = { ENGINEERING, STEPS, { POWDER, 2 } },                    -- makes no item
	[ZERO] = { ENGINEERING, STEPS, { POWDER, 2 }, { PLATE, 1 } },
}
local function Makes(item, least, most, mat, n)
	return { outputItemID = item, quantityMin = least, quantityMax = most,
		reagentSlotSchematics = { { reagentType = 1, quantityRequired = n, reagents = { { itemID = mat } } } } }
end
local SCHEMATIC = { [BOMBS] = Makes(BOMB, 2, 4, POWDER, 1), [BOLTS] = Makes(BOLT, 2, 2, POWDER, 2), [ZERO] = Makes(PLATE, 0, 1, POWDER, 2) }

local function World(lists)
	local known = {}
	for spell in pairs(RECIPES) do known[spell] = true end
	local w = PW.World({ recipes = RECIPES, known = known, state = { line = ENGINEERING, name = "Engineering", skill = 100, max = 150 },
		db = { version = 2, account = {}, chars = {}, prices = {}, vendors = {}, workLists = lists },
		beforeLogin = function(w)
			w.ns.Ask = function(name, spell) if name == "GetRecipeSchematic" then return SCHEMATIC[spell] end end
		end })
	w.ns.Plural = function(n, one, many) return n == 1 and one or many end
	for _, file in ipairs({ "Data/WorkLists.lua", "Queue.lua", "UI/AltLines.lua" }) do
		assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", w.ns)
	end
	return w, w.ns.Queue
end

T.case("20 units of what makes 2 to 4", function()
	local _, Queue = World()
	T.eq(Queue.CraftsFor(BOMBS, 20), 10, "20 units at 2 to 4 a craft: 10 crafts")
end)

T.case("Calc.Least: the fewest one craft makes", function()
	local w = World()
	local Least = w.Calc.Least
	T.ok(type(Least) == "function", "Calc.Least is there")
	local function Said(spell)
		local item, n = Least(spell)
		return tostring(item) .. " x " .. tostring(n)
	end
	T.eq(Said(BOMBS), BOMB .. " x 2", "the game's 2 to 4")
	T.eq(Said(BOLTS), BOLT .. " x 2", "always 2")
	T.eq(Said(SCREWS), SCREW .. " x 2", "the data's 2.5, floored")
	T.eq(Said(PLATES), PLATE .. " x 1", "no count in the data")
	T.eq(Said(ZERO), PLATE .. " x 1", "never under 1")
	T.eq((Least(NOTHING)), nil, "a recipe that makes no item")
	-- (Asked again, after the average was asked for: neither answer takes the other's place.)
	T.eq(select(2, w.Calc.Output(BOMBS)), 3, "the average beside it")
	T.eq(Said(BOMBS), BOMB .. " x 2", "and still the fewest")
end)

T.case("queued crafts cover only what they are sure to make", function()
	local _, Queue = World()
	Queue.Add(BOMBS, 7)
	Queue.Add(ROCKETS, 1)
	T.eq(Queue.Needs()[BOMB], 6, "7 crafts of 2 to 4 for 20 units: 6 still needed")
	T.eq((Queue.NeedsByLine()[ENGINEERING] or {})[BOMB], 6, "the profession's own list: 6 still needed")
	Queue.SetCount(Queue.List()[1], 10)
	T.eq(Queue.Needs()[BOMB], nil, "10 crafts: none")
end)

local function List(done)
	return { v = 1, next = 2, lists = { [1] = { id = 1, v = 1, kind = "craft", from = ALT, to = ME, fromName = "Alt", toName = "Moo",
		made = GAME.clock, seen = GAME.clock, items = { { item = BOMB, want = 20, asked = 20, done = done or 0, sent = 0, got = 0, spell = BOMBS } } } } }
end

T.case("a list from an alt: its 10 crafts stay 10", function()
	local w, Queue = World(List())
	Queue.Add(BOMBS, 10, { list = 1, item = BOMB })
	w.Store.version = w.Store.version + 1      -- (the bags read: the lists' entries are looked at again)
	local e = Queue.List()[1]
	T.eq(e and e.count, 10, "an alt's 20 units: 10 crafts stay queued")
end)

T.case("the amount an alt is asked for, in crafts", function()
	local w = World()
	T.eq(w.ns.AltLines.Crafts(BOMBS, 20), 10, "Send Pre-Craft List, 20 units: 10 crafts")
	T.eq(w.ns.AltLines.CraftWords(BOMBS, 20), "10 Crafts · Makes 2 per Craft", "Send Pre-Craft List: its words")
end)

-- ---- what must not change -----------------------------------------------------------------------------------------------
T.case("costs and sales go by the average", function()
	local w = World()
	w.Days(POWDER, { 100, 100, 100 }, 200)
	w.Own(POWDER, 100, 60, 200)
	local item, n = w.Calc.Output(BOMBS)
	T.eq(item .. " x " .. n, BOMB .. " x 3", "Calc.Output")
	T.eq(select(2, w.API.Output(BOMBS)), 3, "the plugins' Output")
	T.eq(w.Calc.Worth(BOMBS).count, 3, "what one craft sells")
	T.eq((w.Calc.MakeOrBuy(BOMB, 6, 2, ENGINEERING)), 200, "6 units made: two crafts' powder")
end)

T.case("a recipe that always makes the same: as before", function()
	local w, Queue = World()
	T.eq(Queue.CraftsFor(BOLTS, 5), 3, "5 units, 2 a craft")
	T.eq(Queue.CraftsFor(BOLTS, 4), 2, "4 units, 2 a craft")
	T.eq(Queue.CraftsFor(SCREWS, 4), 2, "4 units, the data's 2.5 a craft")
	T.eq(Queue.CraftsFor(NOTHING, 4), 4, "nothing known of what it makes: one a craft")
	T.eq(Queue.CraftsFor(BOMBS, 0), 0, "no units: no crafts")
	T.eq(w.ns.AltLines.CraftWords(PLATES, 3), "3 Crafts", "one a craft: no more words")
end)

T.case("a list from an alt that is finished leaves the queue", function()
	local w, Queue = World(List(20))
	Queue.Add(BOLTS, 2)
	Queue.Add(BOMBS, 10, { list = 1, item = BOMB })
	w.Store.version = w.Store.version + 1
	T.eq(#Queue.List() .. " " .. Queue.List()[1].spell, "1 " .. BOLTS, "only the player's own entry is left")
end)

DaylightRecipesDB = nil
return T.done()
