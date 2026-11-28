-- The Leveling Guide's and Materials tab's helpers from Professionally Lost's feature list, rebuilt
-- (Pages.lua): Learn Pattern on a step whose recipe item is in your bags (a secure stand-in that uses
-- the item), drawn on a doc that keeps what was drawn, over a stand-in plan.
-- luacheck: globals ADDON_ROOT C_Item InCombatLockdown UnitLevel
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })

local PATTERN, RECIPE, KNOWN = 4350, 3866, 3865
local BAGS = {}
C_Item = { GetItemCount = function(id) return BAGS[id] or 0 end }
local fight = false
function InCombatLockdown() return fight end
function UnitLevel() return 20 end

local ns = { ok = true, state = {} }
local S = ns.state
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Plural = function(n, one, many) return n == 1 and one or many end
ns.Get = function() return nil end
ns.Print = function() end
ns.Doc = setmetatable({ Color = function() return 1, 1, 1 end, Hex = function() return "" end,
	ItemName = function(id) return "Item " .. id, "icon" end, ItemTip = function() return function() end end,
	SpellTip = function() return function() end end, Pct = function(v) return tostring(v) end,
	RecipeName = function(id) return "Recipe " .. id end, DiffColor = function() return 1, 1, 1 end }, { __index = function() return Any end })
ns.Calc = setmetatable({ Money = function(c) return c .. "c" end, Materials = function() return {} end, Step = function() return 1 end },
	{ __index = function() return Any end })
ns.Where = setmetatable({ Teach = function(spell) return spell == RECIPE and PATTERN or nil end,
	NearestSeller = function() return { name = "Borya", place = { zone = "Orgrimmar" } } end,
	RankInfo = function() return nil end }, { __index = function() return Any end })
local PLAN = { target = 75, route = { crafts = 4, total = 1000, complete = true, steps = {
	{ kind = "craft", spell = RECIPE, from = 10, to = 12, count = 4, cost = 1000, complete = true, learn = 500, source = "vendor", alts = {} },
	{ kind = "craft", spell = KNOWN, from = 12, to = 20, count = 9, cost = 900, complete = true, alts = {} },
} } }
ns.Plan = setmetatable({ Peek = function() return PLAN end, Working = function() return false end, Goal = function() return "cost" end,
	Targets = function() return { 75 } end, CraftNext = function() return {} end, GOALS = {}, GOAL_WORDS = {} },
	{ __index = function() return Any end })
ns.HasData = function() return true end
setmetatable(ns, { __index = function() return Any end })
load("Pages.lua", ns)
local Pages = ns.Pages

local function NewDoc()
	local d = { rows = {}, lines = {}, buttons = {}, state = {}, waiting = {}, y = 0 }
	function d:Heading(t) self.lines[#self.lines + 1] = t end
	function d:Line(t) self.lines[#self.lines + 1] = t end
	function d:Row(o) self.rows[#self.rows + 1] = o end
	function d:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	function d.Gap() end
	function d.Bar() end
	function d.Pickers() end
	function d.GlowFrom() end
	return d
end
local function Has(list, text)
	for _, l in ipairs(list) do if type(l) == "string" and l:find(text, 1, true) then return true end end
	return false
end
local function Button(d, text)
	for _, b in ipairs(d.buttons) do if b.text == text then return b end end
end

T.case("Learn Pattern: the step's recipe item in your bags, used from there", function()
	S.line, S.skill, S.max, S.linked, S.name = 333, 10, 75, false, "Enchanting"
	BAGS = {}
	local d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "First buy the recipe from a vendor"), "not in your bags: where to buy it")
	T.eq(Button(d, "Learn Pattern"), nil, "and no Learn Pattern")
	BAGS[PATTERN] = 1
	d = NewDoc()
	Pages.Guide(d, {})
	T.ok(Has(d.lines, "Its recipe is in your bags"), "in your bags: said")
	T.ok(not Has(d.lines, "First buy the recipe from a vendor"), "and no trip to the vendor")
	local b = Button(d, "Learn Pattern")
	T.ok(b ~= nil, "a Learn Pattern button")
	local attrs = b.secure()
	T.eq(attrs.type, "item", "a secure item use")
	T.eq(attrs.item, "item:" .. PATTERN, "of the recipe item")
	BAGS[PATTERN] = nil
	T.eq(b.secure(), nil, "gone from the bags by the press: nothing used")
	BAGS[PATTERN] = 1
	fight = true
	d = NewDoc()
	Pages.Guide(d, {})
	b = Button(d, "Learn Pattern")
	T.eq(b.off, true, "in a fight: off")
	T.eq(b.secure(), nil, "and nothing secure")
	fight = false
	T.eq(Pages.TeachInBags(KNOWN), nil, "a recipe with no recipe item: none")
end)

T.case("Shared With: a material your other professions' guides need too", function()
	S.line = 333
	local CHAR = { prof = { [333] = {}, [197] = {}, [165] = {} }, plans = {
		[333] = { need = { [2589] = 10 } },
		[197] = { need = { [2589] = 24, [2996] = 3 } },
		[165] = { need = { [2589] = 6 } },
		[171] = { need = { [2589] = 99 } },   -- (a profession no longer yours)
	} }
	local was = ns.Store
	ns.Store = { Char = function() return CHAR end }
	local names = { [197] = "Tailoring", [165] = "Leatherworking" }
	ns.Tips = { LineName = function(line) return names[line] or tostring(line) end }
	T.eq(Pages.SharedWith(2589), "Shared With: Tailoring (24), Leatherworking (6)", "the others' needs, most first, not this one's")
	T.eq(Pages.SharedWith(4306), nil, "nobody else needs it: nothing")
	-- On the Materials tab: under the row.
	local d = NewDoc()
	local have = { mine = 0, bags = 0, bank = 0, mail = 0, altTotal = 0, alts = {} }
	Pages.Shopping(d, { shopping = { rows = { { itemID = 2589, need = 10, short = 10, buy = 10, cost = 500, have = have } },
		buyTotal = 500, complete = true } })
	T.ok(Has(d.lines, "Shared With: Tailoring (24), Leatherworking (6)"), "said on the Materials tab")
	-- The same plans as For Your Guides (Pages.LivePlans): not one that rests, nor one Professionally
	-- Lost has taken over.
	CHAR.plans[165].rested = true
	T.eq(Pages.SharedWith(2589), "Shared With: Tailoring (24)", "a plan that rests: left out")
	local plWas = rawget(ns, "ProfLost")
	ns.ProfLost = { PlanQuiet = function(line) return line == 197 end }
	T.eq(Pages.SharedWith(2589), nil, "Tailoring's handed to Professionally Lost: left out too")
	local live = Pages.LivePlans()
	T.ok(live[333] ~= nil and live[197] == nil and live[165] == nil and live[171] == nil, "the plans that count, for both")
	ns.ProfLost = plWas
	CHAR.plans[165].rested = nil
	ns.Store = was
end)

return T.done()
