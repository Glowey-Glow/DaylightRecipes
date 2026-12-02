-- The plan for the open profession: what to craft next, the cheapest way to your target skill, and
-- what that takes.
--   Craft next: your recipes that still give points now, best first as the route rates them
--               (Rater: for the route's goal; the game's own color and points per craft for each).
--   The route:  for every skill point from yours to the target, the recipe with the cheapest
--               expected cost per point at that skill, among the ones you know and the ones a
--               trainer will teach by then (its training cost spread over the points the route uses
--               it for) that give a point at least every other craft there (orange or yellow). The
--               chance at each skill comes from its thresholds, so a yellow one counts its misses:
--               the crafts are what you can expect to make, not one per point. Only where nothing
--               gives a point that often does it take a recipe that gives one less often, and the
--               step says so. For a recipe you know, the game's own color at your skill overrules
--               the data. At a rank cap it stops for the next rank. Points in a row on one recipe
--               make a step; changing recipe costs a little, and a step under five points goes
--               into a neighbor that does them for little more (fewer, steadier steps).
--   Shopping:   what the route's crafts use, less what the route itself makes on the way (bars,
--               bolts), split into what's in your bags, bank and mail, what you gather yourself
--               (Gather It Yourself), what your alts mail you (Use Your Alts' Materials), and
--               what's left to buy, with its price.
-- Worked out when asked for and kept until something it depends on changes (the skill, the cap,
-- the target, a recipe learned, prices).
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local Plan = {}
ns.Plan = Plan

local Calc = ns.Calc
local S = ns.state
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

local RANK_CAPS = { 75, 150, 225, 300 }
local RANK_NAMES = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }   -- kept in saved plans
local RANK_SHOWN = { [75] = L["Apprentice"], [150] = L["Journeyman"], [225] = L["Expert"], [300] = L["Artisan"] }
local RANK_LEVEL = { [150] = 10, [225] = 20, [300] = 35 }   -- the character level each rank asks
local TOP = 300
-- A recipe with a material that has no price ranks after every recipe whose materials all have one
-- (this much is added to its figure a point), and among those like it by a stand-in for what the
-- missing ones cost (STAND_IN times what a vendor pays for one, or, when the game hasn't said that
-- yet, a copper for each skill point the recipe is learned at: a rough price level), so a route
-- with no prices at all still keeps to the recipes taking the least, rather than one picked at
-- random at every point. Such a route says its prices are missing (route.complete false).
local UNPRICED = 1e9
local STAND_IN = 3

-- ---------------------------------------------------------------------------------------------
-- Targets: per character and profession
-- ---------------------------------------------------------------------------------------------

-- The skills worth aiming for from here: each rank cap above your skill, up to the top.
function Plan.Targets()
	local out = {}
	for _, cap in ipairs(RANK_CAPS) do
		if cap > (S.skill or 0) then out[#out + 1] = cap end
	end
	return out
end

function Plan.Target()
	local c = ns.Store.Char()
	local saved = c and c.targets and c.targets[S.line]
	local skill = S.skill or 0
	if type(saved) == "number" and saved > skill then return saved end
	-- Your cap, or the next rank's once you're at it.
	local cap = S.max or 0
	if cap > skill then return cap end
	return min(TOP, max(cap, skill) + 75)
end

function Plan.SetTarget(v)
	local c = ns.Store.Char()
	if not c or not S.line then return end
	c.targets = c.targets or {}
	c.targets[S.line] = v
	ns.Changed()
end

-- ---------------------------------------------------------------------------------------------
-- What the route aims for
-- ---------------------------------------------------------------------------------------------
-- Its goal: the cheapest materials (as it was), or the least it costs once the crafts are vendored,
-- disenchanted or sold on the Auction House (each craft's value taken off its materials' cost).
-- Kept per account (DaylightRecipesDB.routeGoal).

Plan.GOALS = { "cost", "vendor", "disenchant", "auction" }
-- (The Route Goal picker's words: what each goal does, by name.)
Plan.GOAL_WORDS = { cost = L["Least Gold"], vendor = L["Vendor What You Make"], disenchant = L["Disenchant What You Make"],
	auction = L["Sell on the Auction House"] }
Plan.GOAL_LONG = { cost = L["cheapest materials"], vendor = L["after vendoring what you make"],
	disenchant = L["after disenchanting what you make"], auction = L["after selling what you make"] }

function Plan.Goal()
	local db = DaylightRecipesDB
	local g = type(db) == "table" and db.routeGoal or nil
	return Plan.GOAL_WORDS[g] and g or "cost"
end

function Plan.SetGoal(g)
	if not Plan.GOAL_WORDS[g] then return end
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	DaylightRecipesDB.routeGoal = g
	Plan.Forget()
	ns.Changed()
end

-- A recipe "gives skill-ups" at a skill while the game shows it orange or yellow there: a sure point,
-- then a chance that runs down to one craft in two. Green runs from there down to none ("sometimes a
-- skill point"), gray gives none. Whatever the goal, the route and Craft Next only take a green
-- recipe where nothing you know or can learn is orange or yellow, and then say so. So no step asks
-- for more than two crafts a point unless it is marked as a low chance.
local YELLOW, GREEN = 2, 3    -- Calc.Step's colors: 1 orange, 2 yellow, 3 green, 4 gray
-- A green recipe is only planned while it still gives a point one craft in five: under that the
-- guide says that nothing gives points often enough there, rather than ask for dozens of crafts
-- (and their materials) for one point.
local RARE = 0.2
-- A value from the Auction House (a sale, a disenchant's dust) over 6x the materials (a 500% margin)
-- is taken for a bad price: it counts at the item's usual price when that is lower, else at 6x, and
-- the step says its price looks too high. Never a vendor's: a vendor's price is a fact.
local WILD_MARGIN = 6
-- A profit outranks a recipe that only costs when it is at least a tenth of its materials: a thinner
-- one is gone with one undercut, so it ranks as costing what it falls short of that tenth.
local MIN_MARGIN = 0.10
-- The days a step's crafts are taken to have to sell in (Calc.Takes: about what sells a day, times
-- this): a leveling step is played in a sitting and its crafts listed then, and auctions run a day
-- or two (most are posted for 24 hours, the longest for 48), so what hasn't sold in two days is
-- undercut or comes back. Kept short on purpose: a plan that waits a week on sales is no plan.
local SELL_DAYS = 2
local SWITCH = 0.05           -- a step's recipe gives way only to one this much cheaper a point
-- Fewer, steadier steps. Every change of recipe is a new shopping list, a new item to sell and
-- often a recipe to learn: a recipe taken over the step's own costs one craft's materials more,
-- once (SWITCH_CRAFTS: a small fixed cost per switch, at the price level of the recipe), spread
-- like its learning over the points it can be expected to run (Rater's Run). Only the ranking
-- counts it, never a figure shown. And a step under MERGE_POINTS points goes into the step before
-- or after it when that recipe can do those points for no more than MERGE_MORE more (Merge).
local SWITCH_CRAFTS = 0.5
local MERGE_POINTS = 5
local MERGE_MORE = 0.10
-- Gather It Yourself (the "gatherSelf" option, off by default): a material your gathering
-- professions can take now (Gathering.lua's G.Self) counts at this share of its price when the
-- route picks its recipes. What the guide shows as a step's cost stays the full price.
local OWN_SHARE = 0.25
Plan.OWN_SHARE = OWN_SHARE

-- Recipes left out of every route: ones on a cooldown (a route can't wait days between crafts) and
-- the holiday ones (their materials and vendors are only there for a few weeks a year).
local EXCLUDE = { "^Transmute", "Mooncloth$", "Campfire", "Firework", "Winter Veil", "Gingerbread", "Egg Nog",
	"Smokywood", "Snowball", "Holiday", "Hallow" }
local excluded = {}
local function Excluded(spell)
	local v = excluded[spell]
	if v ~= nil then return v end
	v = false
	-- (Data/Client.lua's recipes say so themselves.)
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	if meta and meta.cooldown then v = true end
	local name = ns.RecipeNames and ns.RecipeNames[spell]
	if type(name) == "string" then
		for _, pattern in ipairs(EXCLUDE) do
			if string.find(name, pattern) then v = true break end
		end
	end
	excluded[spell] = v
	return v
end
-- (For the tests and the pages: whether a recipe is left out of routes.)
Plan.Excluded = Excluded

-- ---------------------------------------------------------------------------------------------
-- Tools the recipes need (Enchanting's rods, Engineering's tools)
-- ---------------------------------------------------------------------------------------------
-- The recipe data doesn't say which recipe needs which tool: the game's own list of a recipe's
-- requirements does (GetRecipeRequirements), and where it says nothing, an enchant needs the best
-- rod there is at the skill it's learned at (Copper from the start, Silver from 100, Golden from 150,
-- Truesilver from 200). A route that picks a recipe needing a tool you haven't got makes the tool
-- first (the step before), so the guide never sends you to an enchant you can't cast.

local TOOLS = {
	[333] = { { spell = 7421, item = 6218, at = 1 }, { spell = 7795, item = 6339, at = 100 },
		{ spell = 13628, item = 11130, at = 150 }, { spell = 13702, item = 11145, at = 200 } },
	[202] = { { spell = 7430, item = 6219, at = 50 }, { spell = 12590, item = 10498, at = 175 } },
}
local isTool = {}
for _, list in pairs(TOOLS) do
	for _, tool in ipairs(list) do isTool[tool.spell] = tool end
end

-- The game's list gives the tool's name in the client's language, so the names matched are the
-- game's too (the rod's recipe and the rod itself), folded the same way on both sides. An item name
-- the game hasn't cached yet leaves the table to be made again on the next ask.
local toolNames     -- folded name -> tool
local toolNamesWhole = false
local function ToolByName(name)
	if not toolNames or not toolNamesWhole then
		toolNames, toolNamesWhole = {}, true
		for _, tool in pairs(isTool) do
			local a = ns.SpellName(tool.spell)
			local b
			if C_Item and C_Item.GetItemNameByID then
				local ok, n = pcall(C_Item.GetItemNameByID, tool.item)
				if ok then b = n end
			end
			if not b and GetItemInfo then b = GetItemInfo(tool.item) end
			if not b then
				toolNamesWhole = false
				b = ns.ItemNames and ns.ItemNames[tool.item]
			end
			if a then toolNames[ns.Fold(a)] = tool end
			if b then toolNames[ns.Fold(b)] = tool end
		end
	end
	return type(name) == "string" and toolNames[ns.Fold(name)] or nil
end

local toolOf = {}   -- spell -> its tool, or false
local function ToolFor(spell, data, learnAt)
	local v = toolOf[spell]
	if v ~= nil then return v or nil end
	v = false
	local tools = TOOLS[data[1]]
	if tools and not isTool[spell] then
		local reqs = ns.Ask("GetRecipeRequirements", spell)
		if type(reqs) == "table" then
			for _, r in ipairs(reqs) do
				local tool = type(r) == "table" and ToolByName(r.name)
				if tool then v = tool break end
			end
		end
		-- (An enchant the list names no rod for, whether it's empty or only names something else,
		-- such as a place: the best rod there is at the skill it's learned at.)
		if not v and data[1] == 333 and data[4] == false then
			for _, tool in ipairs(tools) do
				if tool.at <= (learnAt or 0) then v = tool end
			end
		end
	end
	toolOf[spell] = v
	return v or nil
end

-- (Store.Count goes through your bags, bank, mail and every alt, and a route asks about the same
-- few tools at every point for every recipe, twice over. Plan.Get starts each working-out with an
-- empty `holding`, so each tool is counted once a working-out; nothing else asks Owns.)
local holding = {}    -- tool -> whether you have one, for the working-out under way
local function Owns(tool)
	local v = holding[tool]
	if v == nil then
		v = (ns.Store and ns.Store.Count(tool.item).mine > 0) or false
		holding[tool] = v
	end
	return v
end

-- ---------------------------------------------------------------------------------------------
-- The recipes the plan can use
-- ---------------------------------------------------------------------------------------------

-- The cheapest of a recipe's trainers you can reach (your faction's): copper, or nil.
-- (The rows as Where.TrainerRows has them: a fee seen at a trainer in game wins over the data's.)
local function TrainerCost(spell)
	local list = ns.Where.TrainerRows(spell)
	if type(list) ~= "table" then return nil end
	local best
	for _, rec in ipairs(list) do
		if type(rec) == "table" and ns.Where.Npc(rec[1]) then
			local copper = type(rec[2]) == "number" and rec[2] or 0
			if not best or copper < best then best = copper end
		end
	end
	return best
end

-- itemID -> { spell, ... }: the recipes that make an item (made once).
local makers
local function Makers(itemID)
	if not makers then
		makers = {}
		for spell, data in pairs(ns.Recipes or {}) do
			local out = data[4]
			if type(out) == "table" and out[1] then
				local list = makers[out[1]] or {}
				makers[out[1]] = list
				list[#list + 1] = spell
			end
		end
	end
	return makers[itemID]
end

-- What this character can make a material with: spell -> true. The open profession's recipes you
-- know; your other professions' (Store.Char's known recipes, saved each time their window is open,
-- for a profession you still have: so a miner's Blacksmithing smelts its own bars); and the ones a
-- profession teaches by itself (AutomaticRecipes) once its skill reaches them. Never an alt's: what
-- an alt can make is only mentioned (Plan.MadeBy). A route adds the recipes its own steps learn
-- (With). Kept until the profession, skill, known recipes or what's saved changes; makesSig names
-- the set for the route's key.
local makesSet, makesKey, makesSig
local function Makes()
	local known = ns.Where.KnownSet()
	local St = ns.Store
	local key = table.concat({ tostring(S.line), S.skill or 0, St and St.version or 0, tostring(known) }, ":")
	if makesKey == key then return makesSet end
	local out = {}
	local skills = {}
	if S.line then skills[S.line] = S.skill or 0 end
	for spell in pairs(known) do
		local data = ns.Recipes and ns.Recipes[spell]
		if data and data[1] == S.line then out[spell] = true end
	end
	local c = St and St.Char and St.Char()
	if type(c) == "table" and type(c.prof) == "table" then
		for line, p in pairs(c.prof) do
			if line ~= S.line and type(p) == "table" then
				skills[line] = tonumber(p.skill) or 0
				local set = type(c.known) == "table" and c.known[line]
				for spell in pairs(type(set) == "table" and set or {}) do
					local data = ns.Recipes and ns.Recipes[spell]
					if data and data[1] == line then out[spell] = true end
				end
			end
		end
	end
	for spell in pairs(ns.AutomaticRecipes or {}) do
		local data = ns.Recipes and ns.Recipes[spell]
		local skill = data and skills[data[1]]
		if skill then
			local t = Calc.Thresholds(spell)
			if (ns.Where.Required(spell) or (t and t[1]) or 0) <= skill then out[spell] = true end
		end
	end
	-- (Of the other professions' recipes only: the open one's are in the route's key already.)
	local n, sum = 0, 0
	for spell in pairs(out) do
		local data = ns.Recipes[spell]
		if data[1] ~= S.line then n, sum = n + 1, (sum + spell) % 2147483647 end
	end
	makesSet, makesKey, makesSig = out, key, n .. "/" .. sum
	return out
end

-- A set of recipes to make materials with: `base`, and the ones in `more` (spell -> true) too.
local function With(base, more)
	if not more or next(more) == nil then return base end
	local out = {}
	for spell in pairs(more) do out[spell] = true end
	return setmetatable(out, { __index = base })
end

-- One material's price for the route: the cheaper of buying it and making it with a recipe in
-- `known` (Makes, With: a bolt from cloth, a bar from ore), one level down. own(itemID): you can
-- gather it yourself (Gather It Yourself): then its price counts at OWN_SHARE.
-- aged: also return how old the oldest stale Auction House price (Calc.Stale: over a day) is that
-- the price picked rests on, in seconds (nil: none is). Asked only when a page is drawn, never while
-- a route is worked out.
local function Older(a, b)
	if a and (not b or a > b) then return a end
	return b
end
local function StaleAH(itemID)
	local stale, age = Calc.Stale(itemID)
	if stale == true then return age end
	return nil
end
-- Also returns via: the recipe the price is made with, when making it is the cheaper way (nil:
-- bought). A recipe on a cooldown or left out of routes (Excluded: Mooncloth, transmutes) is never
-- one: it can't be made a few dozen at a time.
-- avg: itemID -> one's price at the average of what the route buys of it (Averages: walked up the
-- Auction House's price steps), in place of Calc.Unit's cheapest step; nil: Calc.Unit's.
local function Unit(itemID, avg)
	local a = avg and avg[itemID]
	if a then return a, "ah" end
	return Calc.Unit(itemID)
end
local function MatUnit(itemID, known, depth, own, aged, avg)
	local best, kind = Unit(itemID, avg)
	local old = aged and best and kind == "ah" and StaleAH(itemID) or nil
	local via
	if best and own and own(itemID) then best = best * OWN_SHARE end
	if depth > 0 then
		for _, spell in ipairs(Makers(itemID) or {}) do
			local data = ns.Recipes[spell]
			if known[spell] and data and not Excluded(spell) then
				local total, ok, worst = 0, true, nil
				for _, m in ipairs(Calc.Materials(spell)) do
					local u, a = MatUnit(m[1], known, depth - 1, own, aged, avg)
					if not u then ok = false break end
					total = total + u * m[2]
					worst = Older(a, worst)
				end
				local _, each = Calc.Output(spell)
				local unit = total / max(1, each or 1)
				if ok and (not best or unit < best) then best, old, via = unit, worst, spell end
			end
		end
	end
	return best, old, via
end

-- Whether someone on the account can disenchant: this character (Disenchant.lua's DE.Known), or
-- this one or an alt you can mail (Store.Alts) with Enchanting.
local ENCHANTING = 333
local function CanDisenchant()
	local DE = ns.Disenchant
	if DE and DE.Known and DE.Known() then return true end
	local St = ns.Store
	local c = St and St.Char and St.Char()
	if c and type(c.prof) == "table" and c.prof[ENCHANTING] then return true end
	if St and St.Alts then
		for _, alt in pairs(St.Alts()) do
			if type(alt) == "table" and type(alt.prof) == "table" and alt.prof[ENCHANTING] then return true end
		end
	end
	return false
end

-- What one craft is worth for the route's goal (nothing for "cheapest materials"):
--   sale     a craft sold the goal's way (vendored, disenchanted, or on the Auction House at
--            Calc.SellPrice, after its cut)
--   low      a craft the market doesn't take: vendored, or disenchanted when someone on the
--            account can and that's worth more (the Auction House goal); the same as sale otherwise
--   takes    how many of what it makes the Auction House takes over the whole route (Calc.Takes),
--            nil when every craft gets `sale` (other goals, or nothing to sell there)
--   odd      true when its value from the Auction House was too high to believe (WILD_MARGIN)
--   lowWay   "vendor" or "disenchant": what happens to the crafts valued at `low`
-- On the Auction House goal, a product bound on pickup, with no price, a stale one (Calc.Stale), a
-- price resting on one listing, or one that sells for no more than `low`, counts at `low` only.
-- A disenchant goal falls back on the vendor for what can't be disenchanted.
local function Worth(spell, goal, mats, canDE)
	if goal == "cost" then return 0, 0 end
	local w = Calc.Worth(spell)
	if not w then return 0, 0 end
	local vendor = w.vendor or 0
	local de = w.de and w.de.value > 0 and floor(w.de.value * (w.count or 1) + 0.5) or nil
	local odd = nil
	local function Clamp(v, usual)
		local top = mats * WILD_MARGIN
		if mats > 0 and v > top then
			odd = true
			if usual and usual < top then return usual end
			return top
		end
		return v
	end
	if goal == "vendor" then return vendor, vendor, nil, nil, "vendor" end
	if goal == "disenchant" then
		if de then
			local v = Clamp(de)
			return v, v, nil, odd, "disenchant"
		end
		return vendor, vendor, nil, nil, "vendor"
	end
	local low, lowWay = vendor, "vendor"
	if de and canDE then
		local v = Clamp(de)
		if v > low then low, lowWay = v, "disenchant" end
	end
	local item, count = w.itemID, w.count or 1
	if w.bound or not Calc.AH(item) or Calc.Stale(item) or Calc.Listed(item) == 1 then return low, low, nil, odd, lowWay end
	local price, signal = Calc.SellPrice(item)
	local keep = (1 - Calc.AH_CUT) * count
	local usual = signal and signal.usual and floor(signal.usual * keep + 0.5) or nil
	local sale = Clamp(floor(price * keep + 0.5), usual)
	if sale <= low then return low, low, nil, odd, lowWay end
	return sale, low, Calc.Takes(item, SELL_DAYS), odd, lowWay
end

-- ---------------------------------------------------------------------------------------------
-- How a recipe you don't know is learned
-- ---------------------------------------------------------------------------------------------
-- From a trainer (Trainers), or from its recipe item (Where.Teach):
--   * not at all while the item asks a standing you haven't reached (ns.PolestarRep);
--   * "held": it's in your bags, bank or mail already: free;
--   * "vendor": a vendor of your faction sells it for gold (Where.RecipeVendor: ForeverRecipes' or
--     Polestar's prices; one asking Merchant's Favor is no gold price), or one whose price is known
--     (Calc.Vendor);
--   * "auction": up for sale on the Auction House now (Calc.OnSale: a fresh price, listed), and not
--     bound on pickup;
--   * "find": none of those, but it drops: never planned, only offered as another choice "if you
--     find its recipe";
--   * else not at all.
local function Holds(item)
	local St = ns.Store
	local have = St and St.Count and St.Count(item)
	return type(have) == "table" and (tonumber(have.mine) or 0) > 0
end

local function RepMet(item)
	local rep = ns.PolestarRep and ns.PolestarRep[item]
	if type(rep) ~= "table" then return true end
	local _, mine = ns.Where.Faction(rep[1])
	return type(mine) == "number" and mine >= (rep[2] or 0)
end

local function Bound(item)
	local b = ns.RecipeItemBinding and ns.RecipeItemBinding[item]
	if b == "none" then return false end
	if b == "pickup" then return true end
	local bind = select(6, Calc.ItemInfo(item))
	return bind == 1
end

local function ItemSource(spell)
	local teach = ns.Where.Teach(spell)
	if not teach or not RepMet(teach) then return nil end
	if Holds(teach) then return 0, "held" end
	local best, source = ns.Where.RecipeVendor(spell), nil
	if best then source = "vendor" end
	local v = Calc.Vendor(teach)
	if v and (not best or v < best) then best, source = v, "vendor" end
	if Calc.OnSale(teach) and not Bound(teach) then
		local a = Calc.AH(teach)
		if a and (not best or a < best) then best, source = a, "auction" end
	end
	if best then return best, source end
	if ns.Where.Dropped(spell) then return 0, "find" end
	return nil
end
-- (For the tests: how a recipe you don't know would be learned, copper and source.)
Plan.ItemSource = ItemSource

-- The recipe items of the open profession's recipes you don't know that you hold (they make those
-- recipes free to learn): part of the route's key, made again only when what you hold changes.
local heldKey, heldAt
local function HeldRecipes()
	local at = tostring(S.line) .. ":" .. tostring(ns.Store and ns.Store.version or 0)
	if heldAt == at then return heldKey end
	local known = ns.Where.KnownSet()
	local out = {}
	for spell, data in pairs(ns.Recipes or {}) do
		if data[1] == S.line and not known[spell] then
			local teach = ns.Where.Teach(spell)
			if teach and Holds(teach) then out[#out + 1] = teach end
		end
	end
	table.sort(out)
	heldKey, heldAt = table.concat(out, ","), at
	return heldKey
end

-- At your rank's cap nothing can give a point until the next rank is trained, and the game may show
-- every recipe as giving none: its word on a recipe is not taken there.
local function Capped()
	return (S.max or 0) > 0 and (S.skill or 0) >= S.max
end

-- { spell, t (thresholds), cost (per craft, after its value as the first crafts get it), mats (its
-- materials' cost), complete, known, learnAt, learnCost, source ("trainer", "vendor", "auction",
-- "held", "unknown", "find"), find (true: only ever offered as another choice), ups, tool, live } for
-- every recipe of the open profession the plan can use, plus sale, fallback (Worth's low), takes, odd and
-- (Worth: one craft's value for the goal and how far the market takes it), made and each (what it
-- makes, how many). credit: itemID -> price, for what the route itself needs (a recipe making one
-- is worth what the route's crafts are charged for it, MatUnit; in place of its sale value, never
-- on top of it): r.credit, one craft's worth so. For a recipe you know, the game's own
-- word at your skill now, nil when the game doesn't say: liveStep (its color, Calc.Step) and live
-- (its chance of a point by that color, Calc.Chance).
-- With Gather It Yourself on: what says you can gather a material yourself (G.Self), else nil.
function Plan.OwnGather()
	if ns.Get("gatherSelf") ~= true then return nil end
	local G = ns.Gathering
	if not (G and G.Has()) then return nil end
	return function(itemID) return G.Self(itemID) end
end

-- Use Your Alts' Materials (the "altMats" option, off by default): what your alts you can mail
-- (Store.Count's alts: your faction, your server) hold counts as yours for the buy list and Gold
-- You Still Need, mailed over ("mail 4 from Barnacle"); off, it is only mentioned. Like what you
-- hold yourself, it never makes a recipe the pick: what you hold is worth what it sells for, so a
-- recipe using it costs what it costs. (Tried, 2026-12-01, on the owner's Blacksmithing 86 with
-- what they hold counted at a quarter: the route broke into one-point steps as the stock ran out,
-- cost 1g 20s more at market, and saved 2s of gold to spend.)
function Plan.AltMats() return ns.Get("altMats") == true end

-- A material with no price, for ranking only (UNPRICED): STAND_IN times what a vendor pays for one,
-- else a copper for each skill point of the recipe using it (learnAt).
local function StandIn(itemID, learnAt)
	local sell = select(5, Calc.ItemInfo(itemID))
	if type(sell) == "number" and sell > 0 then return sell * STAND_IN end
	return max(1, learnAt or 1)
end

-- guess: a recipe missing a price, its missing materials' stand-in (StandIn), else nil.
-- makes: the recipes its materials can be made with (Makes, and what the route learns: With).
-- avg: the route's average prices (MatUnit). only: spell -> true, the recipes to look at (nil: all
-- of the open profession's).
local function Candidates(goal, credit, makes, avg, only)
	local out = {}
	local known = ns.Where.KnownSet()
	local own = Plan.OwnGather()
	local mine = ns.Faction()
	local capped = Capped()
	local canDE = goal == "auction" and CanDisenchant()
	for spell, data in pairs(ns.Recipes or {}) do
		if data[1] == S.line and not Excluded(spell) and (not only or only[spell]) then
			local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
			local variant = meta and meta.variantFaction
			local t = Calc.Thresholds(spell)
			if t and t[4] and t[4] > 0 and (not variant or variant == mine) then
				local isKnown = known[spell] or false
				local auto = ns.AutomaticRecipes and ns.AutomaticRecipes[spell]
				local learnCost, source
				if not isKnown and not auto then
					learnCost = TrainerCost(spell)
					if learnCost then
						source = "trainer"
					elseif meta and meta.trainerUnknown then
						-- (Taught by a trainer nobody has reported yet: planned, with no place or price.)
						learnCost, source = 0, "unknown"
					else
						-- (A recipe item: yours already, a vendor's, the Auction House's, or one that
						-- drops: ItemSource.)
						learnCost, source = ItemSource(spell)
					end
				end
				if isKnown or auto or learnCost then
					local mats, complete, picked, guess = 0, true, 0, 0
					local learnAt = ns.Where.Required(spell) or t[1] or 0
					for _, m in ipairs(Calc.Materials(spell)) do
						local u = MatUnit(m[1], makes, 1, nil, nil, avg)
						if u then
							mats = mats + u * m[2]
						else
							complete = false
							guess = guess + StandIn(m[1], learnAt) * m[2]
						end
						-- (Gather It Yourself: the same, what you can gather counted at a share.)
						if own then
							local w = MatUnit(m[1], makes, 1, own, nil, avg)
							if w then picked = picked + w * m[2] end
						end
					end
					local sale, low, takes, odd, lowWay = Worth(spell, goal, mats, canDE)
					local made, each = Calc.Output(spell)
					-- What it makes is either sold (the goal's value) or used by the route's later
					-- crafts (credit: what those are charged for it), never both: a credited recipe
					-- is ranked by what it saves alone. (Trim splits a step's crafts between the two
					-- once the route says how many are used.)
					local credited = credit and made and credit[made] and credit[made] * (each or 1) or nil
					-- (Its value as the first crafts get it: Route's ValueAt has it point by point.)
					local value = credited or sale
					local liveStep = isKnown and not capped and Calc.Step(spell) or nil
					local live = liveStep and Calc.Chance(spell, S.skill or 0) or nil
					out[#out + 1] = { spell = spell, t = t, cost = mats - value, mats = mats, complete = complete,
						guess = not complete and guess or nil,
						sale = sale, fallback = low, takes = takes, odd = odd, lowWay = lowWay, credit = credited,
						made = made, each = each or 1, picked = own and picked or nil,
						pick = own and (picked - value) or nil, find = source == "find" or nil,
						known = isKnown or auto and true or false, learnAt = learnAt,
						learnCost = learnCost, source = source, ups = isKnown and Calc.SkillUps(spell) or 1,
						tool = ToolFor(spell, data, learnAt), live = live, liveStep = liveStep }
				end
			end
		end
	end
	return out
end

-- The chance of a point at skill k, from the thresholds (talents in).
local function ChanceAt(r, k, overtime)
	local t = r.t
	local yellow, grey = t[2], t[4]
	local base
	if k >= grey then
		base = 0
	elseif k < yellow then
		base = 1
	elseif grey <= yellow then
		base = 1
	else
		base = (grey - k) / (grey - yellow)
	end
	return min(1, base * (1 + overtime))
end

-- The skill a recipe turns green at by its thresholds (gray, for one that goes straight to gray):
-- up to there it is orange or yellow.
local function GoodTo(r)
	local t = r.t
	return min(t[3] or t[4], t[4])
end

-- ---------------------------------------------------------------------------------------------
-- One way to rate a recipe a point: the route, its Other Choices, the Now card and Also Good Right
-- Now all use it
-- ---------------------------------------------------------------------------------------------
-- What a craft nets (c: its materials less what it is worth; over 0 a cost, under 0 a profit) a
-- skill point, at chance p of a point and ups points a point-giving craft:
--   a cost:   over the chance (the misses are paid for too), shared among the points;
--   a profit: times the chance. A profit over the chance would grow as the chance falls (a nearly
--             gray recipe with a copper of profit would beat everything, and the step would ask for
--             hundreds of crafts), and the profit of crafts that give no point is no reason to pick
--             a recipe for skilling up. Times the chance, a profit counts for the crafts that give
--             the point: at a sure point it is the profit a point, less the lower the chance.
-- Either way a better chance never rates a recipe lower, and a cheaper craft never does. The
-- figure shown for a recipe (a step's, an alternative's, Also Good Right Now's) is this one, so
-- what is shown is what is ranked (less a switch's cost, which only steadies the route: Rater).
local function PerPoint(c, p, ups)
	ups = ups or 1
	if c >= 0 then return c / (p * ups) end
	return c * p / ups
end
Plan.PerPoint = PerPoint

-- A rater for one working-out (a route, or the recipes now): bySpell (spell -> candidate, for the
-- tools), the target, learned (spell -> true: learned by now), owned (tool -> true: made by now) and
-- spans (spell -> { points, runs }: how many points an earlier working-out of the route used each
-- recipe for, over how many steps; nil the first time).
--   R.Value(r, p)       one craft's value at chance p: what the route uses (credit) at that price;
--                       else the crafts a point asks for (each makes `each`) sold as far as the
--                       market still takes them (R.sold: itemID -> how many the points so far sell
--                       there), the rest at the low value. Also the share of them sold.
--   R.Score(r, p, low, k, cur)  rank, shown, once: the recipe's figure a point at skill k (PerPoint,
--                       a profit sold on the Auction House less MIN_MARGIN), with what it costs once
--                       spread over the points it can be expected to run (Run): its learning, the
--                       tool it needs and, for ranking only, a switch from `cur` (the recipe of the
--                       step before, SWITCH_CRAFTS). For ranking (what you gather counted at Gather It
--                       Yourself's share; a switch counted) and as shown (every material at its price,
--                       no switch: what the ranking would be without Gather It Yourself, which tells
--                       when that made the choice). once: the part of rank that is paid once. nil: it
--                       can't be used there (a tool it can't make).
--   R.Run(r, p, low, k) the points a recipe taken at k can be expected to run: an earlier working-out's
--                       (spans: learning over all the points it was used for, a switch over one
--                       step's), else up to where it turns green (gray for a low step) or the
--                       target, and no further than the market takes what it makes (Worth's takes):
--                       one charged over 25 points it is never used for looks 25 times cheaper.
local function Rater(bySpell, target, learned, owned, spans)
	local R = { sold = {} }
	function R.Value(r, p)
		if r.credit then return r.credit, 0 end
		if not r.takes then return r.sale, 0 end
		local left = r.takes - (R.sold[r.made] or 0)
		if left <= 0 then return r.fallback, 0 end
		local made = r.each / (p * r.ups)
		local share = min(1, left / made)
		return share * r.sale + (1 - share) * r.fallback, share
	end
	function R.Run(r, p, low, k)
		local useful = max(1, min(low and r.t[4] or r.goodTo or GoodTo(r), target) - k)
		local seen = spans and spans[r.spell]
		if seen then return min(useful, max(1, seen.points)), min(useful, max(1, seen.points / max(1, seen.runs))) end
		local run = useful
		if r.takes and not r.credit and p > 0 then
			local left = r.takes - (R.sold[r.made] or 0)
			if left > 0 then run = min(run, max(1, left * p * r.ups / max(r.each, 1e-9))) end
		end
		return run, run
	end
	function R.Score(r, p, low, k, cur)
		local have = r.known or learned[r.spell]
		local value, onAH = R.Value(r, p)
		-- (A material with no price: its stand-in, so recipes missing prices still rank among
		-- themselves; all of them after every priced one, UNPRICED.)
		local guess = r.complete and 0 or (r.guess or 0)
		local each = r.mats + guess - value
		-- (What is sold on the Auction House counts a tenth of the materials less (MIN_MARGIN): a
		-- profit under that tenth counts as costing what it falls short of it, so it never outranks
		-- a recipe that costs less than that, and one of a tenth or more is a profit. Shown so too:
		-- a choice never looks better than the one the route took.)
		local plain = each + MIN_MARGIN * r.mats * onAH
		local pick = plain
		if r.picked then pick = r.picked + guess - value + MIN_MARGIN * r.picked * onAH end
		-- Learning it now is spread over the points it will run for (Run).
		local learnRun, stepRun = R.Run(r, p, low, k)
		local extra = 0
		if not have and r.learnCost and r.learnCost > 0 then extra = r.learnCost / learnRun end
		-- So is the tool it needs, when you haven't got it.
		local tool = r.tool
		if tool and not owned[tool] and not Owns(tool) then
			local made = bySpell[tool.spell]
			if not made or not (made.known or learned[made.spell] or made.learnAt <= k) then return nil end
			extra = extra + (made.mats + ((made.known or learned[made.spell]) and 0 or (made.learnCost or 0))) / learnRun
		end
		-- And, for ranking only, taking it over the step before's recipe (cur).
		local switch = 0
		if cur and cur ~= r.spell then switch = SWITCH_CRAFTS * (r.mats + guess) / stepRun end
		local unpriced = r.complete and 0 or UNPRICED
		return PerPoint(pick, p, r.ups) + extra + switch + unpriced, PerPoint(plain, p, r.ups) + extra + unpriced, extra + switch
	end
	return R
end

-- ---------------------------------------------------------------------------------------------
-- Craft next
-- ---------------------------------------------------------------------------------------------

local function Craftable(spell)
	local n = ns.Ask("GetCraftableCount", spell)
	if type(n) == "number" then return n end
	local info = ns.Ask("GetRecipeInfo", spell)
	return type(info) == "table" and tonumber(info.numAvailable) or 0
end

-- The recipes rated now, at your skill, the route's way (Rater: the goal's value, its materials as
-- the route prices them, learning spread over the points it can give, what you gather):
-- spell -> { rank, shown, chance, r }. set: spell -> true, the ones to rate. A recipe you know rates
-- at the game's own chance now (Calc.Chance), one you don't at its thresholds'. Prices and what is
-- made or used are the worked-out route's (credit, makes, avg) when there is one.
local full, fullKey       -- the whole route from the skill it was worked out at (Plan.Get)
local function RateNow(set)
	local out = {}
	local route = full
	local cands = Candidates(Plan.Goal(), route and route.credit, route and route.makes or Makes(), route and route.avg, set)
	local bySpell = {}
	for _, r in ipairs(cands) do
		bySpell[r.spell] = r
		r.goodTo = GoodTo(r)
	end
	local skill = S.skill or 0
	local overtime = (ns.Get("talents") and Calc.Talents()) or 0
	local R = Rater(bySpell, Plan.Target(), {}, {})
	for _, r in ipairs(cands) do
		local p
		if r.known then p = Calc.Chance(r.spell, skill, S.max) else p = ChanceAt(r, skill, overtime) end
		if p and p > 0 then
			local rank, shown = R.Score(r, p, false, skill)
			if rank then out[r.spell] = { rank = rank, shown = shown, chance = p, r = r } end
		end
	end
	return out
end

-- { { spell, chance, perPoint (copper a point, as the route shows it: Rater; nil when unpriced),
-- rank (what the route ranks it by), can (how many you can make now) } }, best first, at most
-- `count`. Only recipes that are orange or yellow now; when none of yours is, the green ones that
-- come nearest the best chance there is (each with low = true).
-- (Asked on every draw of the Leveling Guide, and for the recipe list's mark: the list is kept
-- until the profession, skill, cap, known recipes, prices, the game's colors, the goal, what you
-- hold (Store.version) or the route change; how many you can make is asked again each time. Read-only to the
-- callers.)
local nextKept = {}   -- count -> { key, list }
local function NextKey()
	local known = ns.Where.KnownSet()
	return table.concat({ S.line, S.skill or 0, S.max or 0, Calc.version, Calc.liveVersion,
		ns.Store and ns.Store.version or 0, tostring(known), Plan.Goal(), tostring(Plan.OwnGather() ~= nil),
		tostring(fullKey) }, ":")
end
function Plan.CraftNext(count)
	local out = {}
	if not S.line or S.linked then return out end
	local known = ns.Where.KnownSet()
	local key = NextKey()
	local kept = nextKept[count or 5]
	if kept and kept[1] == key then
		for _, e in ipairs(kept[2]) do e.can = Craftable(e.spell) end
		return kept[2]
	end
	local set = {}
	for spell in pairs(known) do
		local data = ns.Recipes and ns.Recipes[spell]
		if data and data[1] == S.line then set[spell] = true end
	end
	for spell, e in pairs(RateNow(set)) do
		-- (Its color: the game's own, else the data's.)
		local step = Calc.Step(spell)
		if not step then
			local t = Calc.Thresholds(spell)
			step = t and (S.skill or 0) >= min(t[3] or t[4], t[4]) and GREEN or YELLOW
		end
		out[#out + 1] = { spell = spell, chance = e.chance, step = step, complete = e.r.complete, rank = e.rank,
			perPoint = e.r.complete and e.shown or nil }
	end
	-- (A cheap recipe that hardly ever gives a point is no way to skill up: a green one is left out
	-- while another is orange or yellow. With none that is, those within half of the best chance.)
	local good, top = false, 0
	for _, e in ipairs(out) do
		if e.step <= YELLOW then good = true end
		top = max(top, e.chance)
	end
	for i = #out, 1, -1 do
		local e = out[i]
		if good and e.step > YELLOW or not good and e.chance < top / 2 then
			table.remove(out, i)
		elseif not good then
			e.low = true
		end
	end
	table.sort(out, function(a, b)
		if (a.perPoint ~= nil) ~= (b.perPoint ~= nil) then return a.perPoint ~= nil end
		if a.rank ~= b.rank then return a.rank < b.rank end
		if a.chance ~= b.chance then return a.chance > b.chance end
		return a.spell < b.spell
	end)
	for i = #out, (count or 5) + 1, -1 do out[i] = nil end
	-- (Only the ones kept are asked how many you can make.)
	for _, e in ipairs(out) do e.can = Craftable(e.spell) end
	nextKept[count or 5] = { key, out }
	return out
end

-- Also Good Right Now: of Craft Next's recipes, the ones at least as good as the step you're on,
-- rated the same way at your skill now (its learning in, when it is still to learn); none of them
-- a green one. At most `count`, best first; empty when none is.
local nowKept
function Plan.AlsoGood(step, count)
	local out = {}
	if not (step and step.kind == "craft" and step.spell) or not S.line or S.linked then return out end
	local key = NextKey() .. ":" .. step.spell
	local now
	if nowKept and nowKept[1] == key then
		now = nowKept[2]
	else
		local e = RateNow({ [step.spell] = true })[step.spell]
		now = e and e.rank or false
		nowKept = { key, now }
	end
	if not now then return out end
	for _, e in ipairs(Plan.CraftNext(count + 1)) do
		if #out >= count then break end
		if e.spell ~= step.spell and not e.low and e.perPoint and e.rank <= now + 1e-6 then out[#out + 1] = e end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- The route
-- ---------------------------------------------------------------------------------------------

-- steps: { kind = "craft", spell, from, to, crafts, cost, complete, learn = copper or nil, source,
--          low = true (no recipe gives a point every other craft there: this one comes nearest),
--          alts = { { spell, perPoint, score }, ... } (the next best at the skill the step is cut to,
--          no better than it), perPoint and score (the step's own at that skill), why ("gather":
--          what you gather of its materials made it the pick) }
--        { kind = "tool", spell, at, cost, complete, learn, source, item } (a rod or tool to make first)
--        { kind = "rank", at, cap, name, level }
--        { kind = "gap", at, to, rare } (no recipe in the data gives points from `at`, or with rare
--          only under one craft in five; planning goes on at `to`)
-- plus total (copper), complete, crafts.
--
-- At each point the recipes that are orange or yellow there are ranked by what a point costs or
-- earns (Rater: PerPoint), and the best is taken. A craft's value is what the market takes of it
-- (Worth's takes, used up point by point: R.Value), and what is sold on the Auction House counts a
-- tenth of the materials less for ranking (MIN_MARGIN): only a profit of a tenth or more ranks as
-- a profit. What you gather yourself (Gather It Yourself) makes a recipe rank cheaper, never look
-- cheaper.
-- Where no recipe is orange or yellow, the green one with the best chance there is taken (the cheapest
-- of them, when several share it), and the step is marked low; where even the best is under one craft in five (RARE),
-- no step is made at all (a gap). The figures shown (a step's, an alternative's a point) are the
-- real expected ones on the ranking's scale, without what only the ranking counts.
-- A working-out spread over frames (Plan.Warm): inside its coroutine, Route gives the frame back
-- once it has used SLICE_MS of it, and goes on the next frame. Called anywhere else (Plan.Get, the
-- tests), it never yields: the route is worked out at once, as before.
local SLICE_MS = 4
local function Clock()
	local f = _G.debugprofilestop
	return f and f() or os.clock() * 1000
end
local sliceCo, sliceFrom
local function Slice()
	if not sliceCo or coroutine.running() ~= sliceCo then return end
	local now = Clock()
	if now - sliceFrom >= SLICE_MS then
		coroutine.yield()
		sliceFrom = Clock()
	end
end

-- Plain(s): a figure a point without UNPRICED's weight, so recipes missing prices compare among
-- themselves by their stand-ins (a share of 1e9 would hold any of them over any other).
local function Plain(s)
	if s >= UNPRICED / 2 then return s - UNPRICED end
	return s
end

local Merge
local function Route(from, target, cap, goal, credit, makes, avg, spans)
	local cands = Candidates(goal, credit, makes, avg)
	local bySpell = {}
	local overtime = (ns.Get("talents") and Calc.Talents()) or 0
	for _, r in ipairs(cands) do
		bySpell[r.spell] = r
		r.goodTo = GoodTo(r)
	end
	local steps = {}
	local learned = {}
	local owned = {}
	local k = from
	local guard = 0
	-- What the Auction House is taken to buy is used up point by point (R.sold: itemID -> how many
	-- of it the points so far sell there, of a recipe's takes, Worth). A craft past that is worth its
	-- low value (vendored, disenchanted), so once the market is full the route moves on to what's
	-- cheaper then.
	local R = Rater(bySpell, target, learned, owned, spans)
	local sold = R.sold
	-- (Each point's ratings kept for Merge: atK[k] = scoreOf there, r -> { rank, chance, shown, once }.)
	local atK = {}
	local curSpell     -- the recipe of the last craft step: taking another costs a switch

	-- A recipe's chance of a point at a skill. For one you know, the game's own color at your skill
	-- now stands in for the data there, and the chance never rises with skill: one the game shows
	-- green or gray today is not planned as yellow tomorrow on the data's word.
	local function Chance(r, at)
		local p = ChanceAt(r, at, overtime)
		local live = r.live
		if live then
			if at <= from then return live end
			if live < p then return live end
		end
		return p
	end

	-- Whether a recipe is orange or yellow at a skill: by the game's color at your skill now for one
	-- you know (green today is never yellow later), by its thresholds from there on.
	local function Good(r, at)
		local step = r.liveStep
		if step then
			if step >= GREEN then return false end
			if at <= from then return true end
		end
		return at < r.goodTo
	end

	while k < target and guard < 600 do
		guard = guard + 1
		Slice()
		if cap > 0 and k >= cap then
			if cap >= TOP then break end
			local nextCap = cap + 75
			for _, c in ipairs(RANK_CAPS) do if c > cap then nextCap = c break end end
			steps[#steps + 1] = { kind = "rank", at = k, cap = nextCap, name = RANK_SHOWN[nextCap], level = Plan.RankLevel(nextCap) }
			cap = nextCap
		else
			-- The cheapest three a point here (the best and the next two, for the alternatives), among
			-- the orange and yellow ones; with none, among the green ones with the best chance there is.
			local top = {}
			local scoreOf = {}
			local low = false
			-- (A recipe whose item only drops: never the step, but the best of them is offered as
			-- another choice where it would do better, "if you find its recipe".)
			local found
			-- (The best by what is shown, without what you gather counted at a share.)
			local plainBest, plainScore
			local function Rank(least)
				for _, r in ipairs(cands) do
					local have = r.known or learned[r.spell]
					if (have or r.learnAt <= k) and not isTool[r.spell] and (low or Good(r, k)) then
						local p = Chance(r, k)
						if p > 0 and p >= least and r.find then
							local s, shown = R.Score(r, p, low, k, curSpell)
							if s and (not found or s < found[2]) then found = { r, s, p, shown } end
						elseif p > 0 and p >= least then
							local s, shown, once = R.Score(r, p, low, k, curSpell)
							if s then
								scoreOf[r] = { s, p, shown, once }
								if not plainScore or shown < plainScore then plainBest, plainScore = r, shown end
								local i = #top + 1
								while i > 1 and top[i - 1][2] > s do i = i - 1 end
								if i <= 3 then
									table.insert(top, i, { r, s, p, shown })
									top[4] = nil
								end
							end
						end
					end
				end
			end
			Rank(0)
			local most = 0
			if #top == 0 then
				-- (The best chance there is among the ones usable here: a tool that can't be made yet
				-- rules a recipe out, so it's found by ranking them all once.)
				low = true
				Rank(0)
				for _, v in pairs(scoreOf) do most = max(most, v[2]) end
				top, scoreOf, found, plainBest, plainScore = {}, {}, nil, nil, nil
				-- (Only the ones with that best chance: the step says nothing does better, so nothing may.)
				if most >= RARE then Rank(most - 1e-9) end
			end
			if #top == 0 then
				-- Nothing gives points here: said, and planning goes on where something does.
				local nextAt
				for _, r in ipairs(cands) do
					if not isTool[r.spell] and not r.find and r.learnAt > k and r.learnAt < target and (not nextAt or r.learnAt < nextAt)
						and ChanceAt(r, r.learnAt, overtime) > 0 then
						nextAt = r.learnAt
					end
				end
				-- (rare: recipes do give points here, but under one craft in five.)
				steps[#steps + 1] = { kind = "gap", at = k, to = nextAt or target, rare = most > 0 or nil }
				if not nextAt then break end
				k = nextAt
			else
				local best, bestScore, bestChance = top[1][1], top[1][2], top[1][3]
				-- The step's recipe stays unless another is clearly cheaper (no flip-flopping). Only
				-- while it is still among the ones ranked here: never held into a low chance.
				local last = steps[#steps]
				if last and last.kind == "craft" and last.spell ~= best.spell and (last.low or false) == low then
					local cur = bySpell[last.spell]
					local held = cur and scoreOf[cur]
					if held and held[1] <= bestScore + math.abs(Plain(bestScore)) * SWITCH then
						best, bestScore, bestChance = cur, held[1], held[2]
					end
				end
				-- Its tool first, when you haven't got it.
				local tool = best.tool
				if tool and not owned[tool] and not Owns(tool) then
					local made = bySpell[tool.spell]
					local have = made.known or learned[made.spell]
					steps[#steps + 1] = { kind = "tool", spell = tool.spell, item = tool.item, at = k,
						unit = made.mats, complete = made.complete,
						learn = (not have) and (made.learnCost or 0) or nil, source = (not have) and made.source or nil }
					if not have then learned[made.spell] = true end
					owned[tool] = true
					last = nil
				end
				local expect = 1 / (bestChance * best.ups)
				if not (last and last.kind == "craft" and last.spell == best.spell and (last.low or false) == low) then
					local have = best.known or learned[best.spell]
					-- (Why: picked over the one that would be the pick without Gather It Yourself, for
					-- what you gather of its materials.)
					local why
					if plainBest and plainBest ~= best and best.picked and best.picked < best.mats then why = "gather" end
					last = { kind = "craft", spell = best.spell, from = k, to = k, exp = {}, var = {}, alts = {}, pp = {}, sc = {},
						low = low or nil, why = why,
						unit = best.mats - (R.Value(best, bestChance)), complete = best.complete, mats = best.mats,
						sale = best.sale, fallback = best.fallback, takes = best.takes, odd = best.odd, lowWay = best.lowWay,
						made = best.made, each = best.each,
						learn = (not have) and (best.learnCost or 0) or nil, source = (not have) and best.source or nil }
					steps[#steps + 1] = last
					if not have then learned[best.spell] = true end
				end
				-- (What this point's crafts sell on the Auction House comes off what the market takes;
				-- what you hold of their materials is spent.)
				if best.takes and not best.credit then
					local left = best.takes - (sold[best.made] or 0)
					if left > 0 then sold[best.made] = (sold[best.made] or 0) + min(left, best.each * expect) end
				end
				-- (Each point's expected crafts kept: a skill-up trims the route rather than redo it.
				-- So are the step's own figure a point and the next best at each point, rated the same
				-- way: the ones offered instead are the ones that are good at the skill you're at, not
				-- at the skill the step began, and only ones no better than the step by the route's
				-- own ranking (it would have taken a better one), in that order.)
				-- (Never one that only a switch's cost kept out: one that shows cheaper is no
				-- "other choice" below the step.)
				local bestShown = scoreOf[best] and scoreOf[best][3] or bestScore
				local alts = {}
				for i = 1, #top do
					local e = top[i]
					if e[1] ~= best and #alts < 2 and e[2] >= bestScore - 1e-9 and e[4] >= bestShown - 1e-9 then
						alts[#alts + 1] = { spell = e[1].spell, perPoint = e[4], score = e[2], complete = e[1].complete }
					end
				end
				if found and found[2] < bestScore then
					alts[#alts + 1] = { spell = found[1].spell, perPoint = found[4], score = found[2], complete = found[1].complete, find = true }
				end
				last.alts[k] = alts
				last.exp[k] = expect
				last.pp[k] = scoreOf[best] and scoreOf[best][3] or nil
				last.sc[k] = bestScore
				-- (And how far that may run over: the crafts until a point comes up are a run of tries
				-- at chance p, which spreads by (1 - p) / p^2; a craft giving `ups` points shares it
				-- among them. Trim adds it up for the buy list's margin for bad luck.)
				last.var[k] = (1 - bestChance) / (bestChance * bestChance * best.ups)
				last.to = k + 1
				atK[k] = scoreOf
				curSpell = best.spell
				k = k + 1
			end
		end
	end
	Merge(steps, atK, bySpell)
	return { steps = steps, from = from }
end

-- A step under MERGE_POINTS points goes into the step right before or after it (the same kind of
-- step: not across a rank, a gap or a tool made for it) when that one's recipe gives points there
-- too and does them for no more than MERGE_MORE more than the short step costs with what it costs
-- once: its learning (when no later step uses it) and the switches into and out of it. Its points
-- then take that recipe's own figures there (atK: each point's ratings, kept by Route), and two
-- steps of one recipe that end up side by side become one. The cheaper of the two neighbors wins.
-- (A short step of a priced recipe never goes into one missing a price.)
Merge = function(steps, atK, bySpell)
	-- (A recipe's per-point figures over points [a, b), without what it costs once; nil when it
	-- gives no point at one of them.)
	local function Over(r, a, b)
		if not r then return nil end
		local sum = 0
		for k = a, b - 1 do
			local e = atK[k] and atK[k][r]
			if not e then return nil end
			sum = sum + Plain(e[1]) - e[4]
		end
		return sum
	end
	local function Later(i, spell)
		for j = i + 1, #steps do
			local st = steps[j]
			if (st.kind == "craft" or st.kind == "tool") and st.spell == spell then return st end
		end
	end
	-- (Points [a, b) done with `into`'s recipe: its figures there, and the other choices there no
	-- better than it, in order.)
	local function Take(into, a, b)
		local r = bySpell[into.spell]
		for k = a, b - 1 do
			local e = atK[k][r]
			into.exp[k] = 1 / (e[2] * r.ups)
			into.var[k] = (1 - e[2]) / (e[2] * e[2] * r.ups)
			into.pp[k], into.sc[k] = e[3], e[1]
			local list = {}
			for other, o in pairs(atK[k]) do
				if other ~= r and o[1] >= e[1] - 1e-9 and o[3] >= e[3] - 1e-9 then
					list[#list + 1] = { spell = other.spell, perPoint = o[3], score = o[1], complete = other.complete }
				end
			end
			table.sort(list, function(x, y)
				if x.score ~= y.score then return x.score < y.score end
				return x.spell < y.spell
			end)
			for n = #list, 3, -1 do list[n] = nil end
			into.alts[k] = list
		end
	end
	local function Same(x, s)
		return x and x.kind == "craft" and (x.low or false) == (s.low or false) and (not s.complete or x.complete) and x or nil
	end
	local changed = true
	while changed do
		changed = false
		for i, s in ipairs(steps) do
			local prev = steps[i - 1]
			if s.kind == "craft" and s.to - s.from < MERGE_POINTS and not (prev and prev.kind == "tool") then
				local r = bySpell[s.spell]
				local keepSum = Over(r, s.from, s.to)
				local P, N = Same(prev, s), Same(steps[i + 1], s)
				if keepSum and (P or N) then
					local once = 0
					if s.learn and not Later(i, s.spell) then once = s.learn end
					local switches = (P and N and P.spell == N.spell) and 2 or 1
					once = once + switches * SWITCH_CRAFTS * (r.mats + (r.complete and 0 or (r.guess or 0)))
					local keep = keepSum + once
					local limit = keep + math.abs(keep) * MERGE_MORE + 1e-6
					local into, sum
					for _, x in ipairs({ P or false, N or false }) do
						local v = x and Over(bySpell[x.spell], s.from, s.to)
						if v and v <= limit and (not sum or v < sum) then into, sum = x, v end
					end
					if into then
						Take(into, s.from, s.to)
						if into == P then into.to = s.to else into.from = s.from end
						-- (Its recipe learned where it is used next, if anywhere.)
						local later = s.learn and Later(i, s.spell)
						if later and not later.learn then later.learn, later.source = s.learn, s.source end
						table.remove(steps, i)
						-- (Two steps of one recipe side by side: one step.)
						local a, b = steps[i - 1], steps[i]
						if a and b and a.kind == "craft" and b.kind == "craft" and a.spell == b.spell and (a.low or false) == (b.low or false) then
							for k = b.from, b.to - 1 do
								a.exp[k], a.var[k], a.pp[k], a.sc[k], a.alts[k] = b.exp[k], b.var[k], b.pp[k], b.sc[k], b.alts[k]
							end
							a.to = b.to
							a.learn, a.source = a.learn or b.learn, a.source or b.source
							table.remove(steps, i)
						end
						changed = true
						break
					end
				end
			end
		end
	end
end
-- (For the tests: Merge on a route's steps and made-up ratings.)
Plan.Merge = function(steps, atK, bySpell) return Merge(steps, atK, bySpell) end

-- ---------------------------------------------------------------------------------------------
-- What each step takes, in the route's order
-- ---------------------------------------------------------------------------------------------
-- The route is walked step by step, as it is played: each step's materials come first from what
-- earlier steps made (bolts a step made at 75 for capes at 77; never what a later step will make),
-- and the rest is taken from outside the route: from what you hold, then bought, or made in a step
-- of its own put right before it when making is the cheaper way (MatUnit's via: the price the
-- route was worked out with). A prep step is made with a recipe you know in any of your
-- professions (Makes: Mining's Smelt Copper for a blacksmith's bars, prep.line says which when it
-- isn't the open one), or one an earlier step of the route learned. A "prep" step gives no skill
-- points to count on, and its cost is in the step it's for, which was charged for the item at the
-- price of making it.
--   prep step: { kind = "prep", spell, item, count, each, forStep, of (all forStep needs of the
--                item), unit (one craft's materials), complete, cost = 0, line (another
--                profession's recipe: its line) }, put right before forStep.
-- What you already hold counts first, for everything taken from outside, the prep steps' own
-- materials too: UseHeld is the one place it is spent, so nothing held is counted twice, and a
-- prep step makes only what you don't hold.
-- Returns, per step that makes something, how many of what it made later steps use (used[step]);
-- per item how many the route takes from outside (need[item]: what you hold of it, what your alts
-- mail you, what you gather, then bought) and how many of those are bought (buy[item]); per item
-- how far the crafts may run over with bad luck (spread[item]: the variance of how many it takes;
-- see Trim); per item how many you gather (gather[item], Gather It Yourself) and who mails how
-- many (mail[item] = { { name, n, at }, ... }, Use Your Alts' Materials).
local PREP_DEPTH = 1   -- (MatUnit's depth for a material: made from what is bought, one level down)
local PREP_LEVELS = 2  -- (Prep steps: for a step's materials, and for those prep steps' own)
local function Ledger(steps, avg)
	-- (What can make a material at each step: what you can make now, and each recipe the route has
	-- used by then.)
	local has = setmetatable({}, { __index = Makes() })
	local stock = {}         -- itemID -> { { step, left }, ... } what earlier steps made, oldest first
	local used, need, buy, spread, gather, mail = {}, {}, {}, {}, {}, {}
	local out = {}
	local heldLeft = {}
	local altLeft = {}       -- itemID -> { { name, left, at }, ... } (Use Your Alts' Materials)
	local alts = Plan.AltMats()
	local own = Plan.OwnGather()
	-- Where a step's materials from outside the route come from, noted on it for its checklist:
	-- step.got[itemID] = { held, gather, buy, mail = { { name, n, at }, ... } }.
	local function Note(by, itemID)
		if not by then return nil end
		by.got = by.got or {}
		local g = by.got[itemID]
		if not g then
			g = { held = 0, gather = 0, buy = 0, mail = {} }
			by.got[itemID] = g
		end
		return g
	end
	local function Mail(list, name, n, at)
		for _, e in ipairs(list) do
			if e.name == name then
				e.n = e.n + n
				return
			end
		end
		list[#list + 1] = { name = name, n = n, at = at }
	end
	-- What you hold, spent once: yours first, then (Use Your Alts' Materials) what your alts hold,
	-- most first, to be mailed over.
	local function UseHeld(itemID, n, by)
		local left = heldLeft[itemID]
		if left == nil then
			local have = ns.Store and ns.Store.Count and ns.Store.Count(itemID)
			left = type(have) == "table" and tonumber(have.mine) or 0
			if alts then
				local list = {}
				for _, a in ipairs(type(have) == "table" and type(have.alts) == "table" and have.alts or {}) do
					if type(a) == "table" and (tonumber(a.count) or 0) > 0 then
						list[#list + 1] = { name = a.name, left = tonumber(a.count), at = a.at }
					end
				end
				altLeft[itemID] = list
			end
		end
		local take = min(left, n)
		heldLeft[itemID] = left - take
		if take > 0 then
			local g = Note(by, itemID)
			if g then g.held = g.held + take end
		end
		local got = take
		for _, a in ipairs(alts and altLeft[itemID] or {}) do
			if got >= n then break end
			local t = min(a.left, n - got)
			if t > 0 then
				a.left, got = a.left - t, got + t
				mail[itemID] = mail[itemID] or {}
				Mail(mail[itemID], a.name, t, a.at)
				local g = Note(by, itemID)
				if g then Mail(g.mail, a.name, t, a.at) end
			end
		end
		if got > 0 then need[itemID] = (need[itemID] or 0) + got end
		return got
	end
	-- (by: the step taking them. What a step makes for later ones is noted on it, for the guide to say
	-- "4 of 26 for Step 2": step.feeds = { { step = by, n = taken, of = all by needs of the item } }.)
	local function Take(itemID, n, by, of)
		local list = stock[itemID]
		local got = 0
		while list and list[1] and got < n do
			local lot = list[1]
			local take = min(lot.left, n - got)
			lot.left = lot.left - take
			got = got + take
			if lot.step.kind ~= "prep" then used[lot.step] = (used[lot.step] or 0) + take end
			if by and take > 0 then
				local feeds = lot.step.feeds or {}
				lot.step.feeds = feeds
				local f = feeds[#feeds]
				if f and f.step == by and f.item == itemID then
					f.n = f.n + take
				else
					feeds[#feeds + 1] = { step = by, item = itemID, n = take, of = of or n }
				end
			end
			if lot.left <= 0 then table.remove(list, 1) end
		end
		return got
	end
	local function Put(step, itemID, n)
		if not itemID or n <= 0 then return end
		stock[itemID] = stock[itemID] or {}
		local list = stock[itemID]
		list[#list + 1] = { step = step, left = n }
	end
	-- (From outside the route: what you hold first; the rest gathered, when it's one you can gather
	-- yourself with Gather It Yourself on (gather[item]: never bought, never on the buy list), else
	-- bought.)
	local function Outside(itemID, n, by)
		if n <= 0 then return end
		local rest = n - UseHeld(itemID, n, by)
		if rest > 0 then
			need[itemID] = (need[itemID] or 0) + rest
			local g = Note(by, itemID)
			if own and own(itemID) then
				gather[itemID] = (gather[itemID] or 0) + rest
				if g then g.gather = g.gather + rest end
			else
				buy[itemID] = (buy[itemID] or 0) + rest
				if g then g.buy = g.buy + rest end
			end
		end
	end
	-- (The recipe a material is made with right before the step needing it, and how many one craft
	-- makes; nil: it's bought. With Gather It Yourself, as the route was picked: a bar smelted from
	-- ore you mine.)
	local function Via(itemID)
		local unit, _, via = MatUnit(itemID, has, PREP_DEPTH, own, nil, avg)
		if not (via and unit) then return nil end
		local item, each = Calc.Output(via)
		if item ~= itemID then return nil end
		return via, max(1, floor(each or 1))
	end
	-- A step's materials: from stock, else what you hold, else made right before it (levels: how
	-- many levels down that may go: a step's materials, then a prep step's own, with the recipes
	-- you have by then), else bought.
	local function Supply(s, levels)
		local preps = {}
		for _, m in ipairs(Calc.Materials(s.spell)) do
			local itemID, n = m[1], m[2] * (s.count or 1)
			local short = n - Take(itemID, n, s, n)
			local via, each
			if short > 0 and levels > 0 then via, each = Via(itemID) end
			if via then
				short = short - UseHeld(itemID, short, s)
				if short > 0 then
					local count = ceil(short / each)
					local mats, complete = 0, true
					for _, pm in ipairs(Calc.Materials(via)) do
						local u = Unit(pm[1], avg)
						if u then mats = mats + u * pm[2] else complete = false end
					end
					local data = ns.Recipes[via]
					-- (One made for a prep step is for the step that one is for.)
					local prep = { kind = "prep", spell = via, item = itemID, count = count, each = each,
						forStep = s.kind == "prep" and s.forStep or s, unit = mats, complete = complete, cost = 0,
						line = data and data[1] ~= S.line and data[1] or nil }
					-- (Its own materials: from stock, else what you hold, else made a level further
					-- down while levels last (a Silver Contact for a fuse made for the dynamite), else
					-- bought.)
					for _, inner in ipairs(Supply(prep, levels - 1)) do preps[#preps + 1] = inner end
					preps[#preps + 1] = prep
					prep.of = n                -- (all the step it's for needs of the item)
					Put(prep, itemID, count * each)
					Take(itemID, short, s, n)
				end
			else
				Outside(itemID, short, s)
			end
		end
		return preps
	end
	-- (What one more craft of a step takes from outside: its materials, or, for one made right
	-- before it, what making it takes, as far down as Supply goes. Each step's spread of crafts
	-- (Route's var) spreads those.)
	local function Expand(itemID, n, levels, per)
		local via, each
		if levels > 0 then via, each = Via(itemID) end
		if not via then
			per[itemID] = (per[itemID] or 0) + n
			return
		end
		for _, pm in ipairs(Calc.Materials(via)) do Expand(pm[1], n * pm[2] / each, levels - 1, per) end
	end
	local function Spread(s)
		local var = s.var or 0
		if var <= 0 then return end
		local per = {}
		for _, m in ipairs(Calc.Materials(s.spell)) do Expand(m[1], m[2], PREP_LEVELS, per) end
		for itemID, a in pairs(per) do spread[itemID] = (spread[itemID] or 0) + a * a * var end
	end
	for _, s in ipairs(steps) do
		if s.kind == "craft" or s.kind == "tool" then
			Spread(s)
			for _, prep in ipairs(Supply(s, PREP_LEVELS)) do out[#out + 1] = prep end
			out[#out + 1] = s
			local made, each = Calc.Output(s.spell)
			if made then Put(s, made, floor((each or 1) * s.count)) end
			-- (Learned by now: the steps after it may make their materials with it.)
			has[s.spell] = true
		else
			out[#out + 1] = s
		end
	end
	for i = 1, max(#steps, #out) do steps[i] = out[i] end
	return used, need, buy, spread, gather, mail
end

-- What the route makes and uses itself is valued once: of a step's crafts, the share later steps
-- use (Ledger) is worth what those steps are charged for it (MatUnit over `makes`, the recipes the
-- route was worked out with, its own included: the cheaper of buying one and what making it costs,
-- so a step making Coarse Grinding Stones for later steps never shows a profit for them in
-- "cheapest materials"), and only the rest the goal's value (sold, vendored, disenchanted; nothing for "cheapest
-- materials"). Of that rest, as Route has it, only as many as the Auction House takes (a step's
-- takes, used up step by step over the route) get the sale value; the others the low one (vendored,
-- disenchanted). Each step's cost is set to that, and what it sells and vendors noted on it
-- (s.sell, s.rest: how many of what it makes); the change to the route's total is returned.
local function Settle(steps, usedOf, makes, avg)
	local delta = 0
	local sold = {}       -- itemID -> how many the steps so far sell on the Auction House
	for _, s in ipairs(steps) do
		if s.kind == "craft" and s.complete and s.made and s.mats and s.sale then
			local each = max(s.each or 1, 1e-9)
			local made = each * s.count
			local used = min(made, usedOf[s] or 0)
			local share = made > 0 and used / made or 0
			local inUnit = 0
			if share > 0 then inUnit = MatUnit(s.made, makes, 1, nil, nil, avg) or 0 end
			local rest = made - used
			-- (No takes: none goes to the Auction House, every one the goal's own way.)
			local sell, value = 0, rest * s.sale / each
			if s.takes then
				sell = min(rest, max(0, s.takes - (sold[s.made] or 0)))
				sold[s.made] = (sold[s.made] or 0) + sell
				value = (sell * s.sale + (rest - sell) * (s.fallback or 0)) / each
			end
			s.sell, s.rest = sell, rest - sell
			local unit = s.mats - (used * inUnit + value) / max(1, s.count)
			local cost = s.count * unit
			delta = delta + cost - s.cost
			s.unit, s.cost = unit, cost
		end
	end
	return delta
end

-- The route from `skill` on: the steps already behind you dropped, the one you're in cut to the
-- points left (its crafts are the sum of those points' own), then counted and priced (Settle). A
-- tool you've made since is dropped too.
-- Bad luck: a step's crafts are what you can expect; with bad luck they run over. Each point's
-- spread (Route's var) adds up over a step (the points are rolled apart), and a step's `most` is
-- the crafts it comes to at most 19 times in 20 (the expected crafts and 1.645 times the spread's
-- root: the 95th percentile of a sum of many rolls, which is near enough normal). The buy list's
-- `most` is worked out the same way from the materials (Ledger's spread).
local Z95 = 1.645
local function Trim(whole, skill)
	local steps, total, complete, crafts = {}, 0, true, 0
	for _, s in ipairs(whole.steps) do
		if s.kind == "craft" then
			if s.to > skill then
				local from = max(s.from, skill)
				local expect, var = 0, 0
				for k = from, s.to - 1 do
					expect = expect + (s.exp[k] or 0)
					var = var + (s.var and s.var[k] or 0)
				end
				local count = ceil(expect - 0.05)
				local most = max(count, ceil(expect + Z95 * math.sqrt(var) - 0.05))
				-- (start: where the step began, for its heading and bar; from: where what's left of it does.)
				local step = { kind = "craft", spell = s.spell, start = s.from, from = from, to = s.to, crafts = expect,
					count = count,
					var = var, most = most, perPoint = s.pp and s.pp[from], score = s.sc and s.sc[from], why = s.why,
					unit = s.unit, cost = count * s.unit, complete = s.complete, learn = s.learn, source = s.source,
					low = s.low, alts = s.alts[from] or {}, mats = s.mats, sale = s.sale, made = s.made, each = s.each,
					fallback = s.fallback, takes = s.takes, odd = s.odd, lowWay = s.lowWay }
				steps[#steps + 1] = step
				total = total + step.cost + (step.learn or 0)
				crafts = crafts + count
				if not s.complete then complete = false end
			end
		elseif s.kind == "tool" then
			local tool = isTool[s.spell]
			if s.at >= skill and not (tool and Owns(tool)) then
				local step = { kind = "tool", spell = s.spell, item = s.item, at = s.at, from = s.at, to = s.at, count = 1,
					unit = s.unit, cost = s.unit, complete = s.complete, learn = s.learn, source = s.source }
				steps[#steps + 1] = step
				total = total + step.cost + (step.learn or 0)
				crafts = crafts + 1
				if not s.complete then complete = false end
			end
		elseif s.at >= skill then
			steps[#steps + 1] = s
		elseif s.kind == "gap" and s.to > skill then
			-- (A gap you're inside of is still one: said from your skill on.)
			steps[#steps + 1] = { kind = "gap", at = skill, to = s.to, rare = s.rare }
		end
	end
	local usedOf, need, buy, spread, gather, mail = Ledger(steps, whole.avg)
	total = total + Settle(steps, usedOf, whole.makes or Makes(), whole.avg)
	for _, s in ipairs(steps) do
		if s.kind == "prep" then
			crafts = crafts + s.count
			if not s.complete then complete = false end
		end
	end
	return { steps = steps, total = total, complete = complete, crafts = crafts, need = need, buy = buy, spread = spread,
		gather = gather, mail = mail }
end

-- ---------------------------------------------------------------------------------------------
-- Shopping
-- ---------------------------------------------------------------------------------------------

-- Who can make an item: { names }, or nil: you and the alts you can mail (Store.Alts: your faction,
-- your rules), whoever knows a recipe making it. (Only mentioned: what an alt can make is never
-- counted.) Characters of the other faction or another server can't send it, so they're left out.
function Plan.MadeBy(itemID)
	local list = Makers(itemID)
	local St = ns.Store
	if not list or not St then return nil end
	local chars = {}
	local me = St.Char and St.Char()
	if type(me) == "table" then chars[#chars + 1] = me end
	for _, alt in pairs(St.Alts and St.Alts() or {}) do
		if type(alt) == "table" and alt ~= me then chars[#chars + 1] = alt end
	end
	local seen, out = {}, {}
	for _, spell in ipairs(list) do
		local data = ns.Recipes and ns.Recipes[spell]
		local line = data and data[1]
		for _, c in ipairs(chars) do
			local set = line and type(c.known) == "table" and c.known[line]
			if type(set) == "table" and set[spell] and type(c.name) == "string" and not seen[c.name] then
				seen[c.name] = true
				out[#out + 1] = c.name
			end
		end
	end
	if #out == 0 then return nil end
	table.sort(out, ns.NameLess or function(x, y) return x < y end)
	return out
end

-- rows: { itemID, need (what the route takes of it from outside: Ledger), have (Store.Count), short
-- and buy (what's left to buy after what you hold, what your alts mail you and what you gather:
-- Ledger's buy, where what you hold is spent once), gather (how many you gather yourself, Gather It
-- Yourself: never bought), mail ({ { name, n, at }, ... }: what your alts mail you, Use Your Alts'
-- Materials), most (with bad luck: what it may come to buy, nil when no more than buy), unit, kind,
-- cost (what `buy` of them cost: only what is bought is priced) } most expensive first; plus
-- buyTotal, complete. What to get is what the route's steps don't make for themselves by then,
-- with the materials of its prep steps in place of what those make.
-- (Store.Count's `mine` is all you hold of it, bags, bank and mail; with Use Your Alts' Materials
-- off, an alt holding some is only mentioned.)
local function Shopping(route)
	local rows, buyTotal, complete = {}, 0, true
	local alts = Plan.AltMats()
	for itemID, net in pairs(route.need or {}) do
		if net > 0 then
			local have = ns.Store.Count(itemID)
			local buy = route.buy and route.buy[itemID] or 0
			local unit, kind, who = Calc.Unit(itemID)
			local gather = route.gather and route.gather[itemID] or nil
			local row = { itemID = itemID, need = net, have = have, short = buy, buy = buy, unit = unit, kind = kind,
				vendor = kind == "vendor" and who or nil, makers = Plan.MadeBy(itemID), gather = gather,
				mail = route.mail and route.mail[itemID] or nil }
			-- (The margin for bad luck: 1.645 times the root of how far its need spreads, Trim. Not
			-- for what you gather: nothing to buy.)
			local spread = route.spread and route.spread[itemID] or 0
			if spread > 0 and not gather then
				local held = (tonumber(have.mine) or 0) + (alts and tonumber(have.altTotal) or 0)
				local most = max(0, ceil(net + Z95 * math.sqrt(spread) - 0.05) - held)
				if most > buy then row.most = most end
			end
			if buy > 0 then
				if unit then
					-- (With the item's Auction House steps read: what `buy` of them really cost,
					-- step by step and a vendor's for the rest. Else the count times one's price.)
					row.cost, row.exact = Calc.BuyCost(itemID, buy)
					row.cost = row.cost or floor(unit * buy + 0.5)
					buyTotal = buyTotal + row.cost
				else
					complete = false
				end
			end
			rows[#rows + 1] = row
		end
	end
	table.sort(rows, function(a, b)
		local ac, bc = a.cost or 0, b.cost or 0
		if ac ~= bc then return ac > bc end
		return a.itemID < b.itemID
	end)
	return { rows = rows, buyTotal = buyTotal, complete = complete }
end

-- (For the tests: a worked-out route, { from, steps, makes }, cut to a skill, counted and priced as
-- Plan.Get has it, and its shopping.)
function Plan.Counted(whole, skill)
	local route = Trim(whole, skill)
	return route, Shopping(route)
end

-- ---------------------------------------------------------------------------------------------
-- The whole plan, kept until it's out of date
-- ---------------------------------------------------------------------------------------------

local kept, keptKey       -- the plan as shown (route trimmed to your skill, shopping)

function Plan.Forget()
	full, fullKey, kept, keptKey = nil, nil, nil, nil
	heldAt, makesKey = nil, nil
	nextKept, nowKept = {}, nil
end

-- The recipe the Leveling Guide's current step makes: nil when there's no plan, the goal is
-- reached, or the step is training the next rank.
function Plan.CurrentSpell()
	-- The guide is Professionally Lost's for this profession (ProfLost.lua): its step is the one
	-- lit, when the player asked for that and the recipe is one of ours; else nothing is.
	local P = ns.ProfLost
	if P and P.Handed and P.Handed("guide", S.line) then
		local theirs = P.Handed("step", S.line) and P.NextStepSpell and P.NextStepSpell(S.line) or nil
		return theirs and ns.Recipes and ns.Recipes[theirs] and theirs or nil
	end
	-- (Peek, never Get: a route not worked out yet is worked out over frames (Warm), not in this
	-- paint; the mark comes with the redraw when it's done.)
	local ok, plan = pcall(Plan.Peek)
	if not ok or type(plan) ~= "table" or (S.skill or 0) >= plan.target then return nil end
	for _, s in ipairs(plan.route.steps) do
		if s.kind == "rank" then return nil end
		-- (A prep step made in another profession's window: not in this one's list.)
		if s.kind == "craft" or s.kind == "tool" or (s.kind == "prep" and not s.line) then return s.spell end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Stale prices under the route (Calc.Stale: an Auction House price seen over a day ago)
-- ---------------------------------------------------------------------------------------------

-- How old the oldest stale price is that what one craft is worth for the goal rests on: the
-- Auction House's price of what it makes (goal "auction"), or of the disenchant materials (goal
-- "disenchant", when its value is the one Value takes); nil for "vendor" and "cost".
local function ValueAge(spell, goal)
	if goal ~= "auction" and goal ~= "disenchant" then return nil end
	local w = Calc.Worth(spell)
	if not w then return nil end
	if goal == "auction" then
		return w.ah and StaleAH(w.itemID) or nil
	end
	if not (w.de and w.de.value > 0) then return nil end
	local old
	for _, m in ipairs(w.de.mats) do
		if m.price then old = Older(StaleAH(m.itemID), old) end
	end
	return old
end

-- The oldest stale price (seconds) one recipe's figure in the guide rests on, or nil: its
-- materials, each at the price the route charges for it (MatUnit: bought, or made from what is
-- bought), what it is worth for the goal unless sale is 0 (a step whose value the route doesn't
-- count, a tool), and, used: what it makes is used by the route's later crafts, at its MatUnit
-- price.
function Plan.StaleAge(spell, sale, used)
	if not ns.Get("useAH") or not spell then return nil end
	local known = Makes()
	local own = Plan.OwnGather()
	local old
	for _, m in ipairs(Calc.Materials(spell)) do
		old = Older(select(2, MatUnit(m[1], known, 1, nil, true)), old)
		if own then old = Older(select(2, MatUnit(m[1], known, 1, own, true)), old) end
	end
	if sale == nil or sale > 0 then old = Older(ValueAge(spell, Plan.Goal()), old) end
	if used then
		local made = Calc.Output(spell)
		if made then old = Older(select(2, MatUnit(made, known, 1, nil, true)), old) end
	end
	return old
end

-- The oldest stale price a recipe's cost as Craft Next ranks it rests on (Calc.Cost: each material
-- at Calc.Unit), or nil.
function Plan.CostStale(spell)
	if not ns.Get("useAH") or not spell then return nil end
	local old
	for _, row in ipairs(Calc.Cost(spell).rows) do
		if row.unit and row.kind == "ah" then old = Older(StaleAH(row.itemID), old) end
	end
	return old
end

-- The route's stale prices: the oldest (seconds, nil when none is stale) and step -> its own
-- oldest, for each step resting on one (its materials, its value, what the route uses of what it
-- makes, a recipe bought on the Auction House to learn it). Worked out when the page is drawn: a
-- price goes stale with time, with nothing to say so.
function Plan.RouteStale(route)
	local by, oldest = {}, nil
	if not (route and route.steps) or not ns.Get("useAH") then return nil, by end
	local use = {}
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" or s.kind == "tool" or s.kind == "prep" then
			for _, m in ipairs(Calc.Materials(s.spell)) do use[m[1]] = true end
		end
	end
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" or s.kind == "tool" or s.kind == "prep" then
			local made = Calc.Output(s.spell)
			local age = Plan.StaleAge(s.spell, s.kind ~= "craft" and 0 or s.sale, s.kind ~= "prep" and made and use[made] or false)
			if s.learn and s.source == "auction" then
				local data = ns.Recipes and ns.Recipes[s.spell]
				if data and data[5] then age = Older(StaleAH(data[5]), age) end
			end
			if age then
				by[s] = age
				oldest = Older(age, oldest)
			end
		end
	end
	return oldest, by
end

-- The route's choice of recipes is made on what its materials really cost for the amount it takes:
-- where an item's Auction House price steps are known (Calc.Steps: "Check Prices", or any search),
-- the cheapest step alone is no price for 150 of it (40 at 1s, then 100 at 2s60c, ...). So a route
-- worked out on Calc.Unit's one price an item says how many of each it buys there (its materials
-- and, for one made right before its step, what making it takes: as Ledger has it), and the route
-- is worked out again with each of those priced at the average of buying that many, walking the
-- steps cheapest first (Calc.BuyCost: a vendor's price for what the Auction House has dearer). Its
-- recipes, their alternatives, the steps' costs and Craft Next then all rest on the same prices.
-- Only items bought on the Auction House with steps known: not one the route makes itself, nor a
-- vendor's. itemID -> one's average price, or nil when there are none.
local function Averages(route)
	local n, made = {}, {}
	for _, st in ipairs(route.steps) do
		if st.kind == "craft" or st.kind == "tool" then
			local out = Calc.Output(st.spell)
			if out then made[out] = true end
		end
	end
	local function Add(itemID, count, levels)
		if levels > 0 then
			local unit, _, via = MatUnit(itemID, route.makes, PREP_DEPTH)
			local item, each = nil, 1
			if via and unit then item, each = Calc.Output(via) end
			if item == itemID then
				each = max(1, floor(each or 1))
				for _, pm in ipairs(Calc.Materials(via)) do Add(pm[1], count * pm[2] / each, levels - 1) end
				return
			end
		end
		n[itemID] = (n[itemID] or 0) + count
	end
	for _, st in ipairs(route.steps) do
		local crafts = 0
		if st.kind == "tool" then
			crafts = 1
		elseif st.kind == "craft" then
			for _, e in pairs(st.exp) do crafts = crafts + e end
		end
		if crafts > 0 then
			for _, m in ipairs(Calc.Materials(st.spell)) do Add(m[1], m[2] * crafts, PREP_LEVELS) end
		end
	end
	local avg
	for itemID, count in pairs(n) do
		if not made[itemID] and Calc.Steps(itemID) then
			local _, kind = Calc.Unit(itemID)
			local k = ceil(count - 1e-6)
			local cost = kind == "ah" and k > 0 and Calc.BuyCost(itemID, k) or nil
			if cost then
				avg = avg or {}
				avg[itemID] = cost / k
			end
		end
	end
	return avg
end

-- The whole route from `skill`. Twice: the first route says what it uses of things a recipe makes
-- (bolts, bars, vials) and which recipes it learns; the second makes materials with those recipes
-- too (a Bolt of Silk Cloth learned at 100 makes the bolts for the steps after it, rather than
-- buying them), and counts a recipe making one of those as worth what the crafts using it are
-- charged for one (MatUnit: the cheaper of buying and making it, as their materials' cost has it),
-- so the two cancel and the item is paid for once. Where the second route learns a recipe making
-- what it uses that the first didn't, once more with that one. The route keeps the set it was
-- priced with (route.makes) for Settle, and what it credits (route.credit) for Craft Next.
-- Then, where price steps are known for what it buys, all of it again at their averages
-- (Averages: route.avg).
local function Learned(route, into)
	local out = into or {}
	for _, st in ipairs(route.steps) do
		if (st.kind == "craft" or st.kind == "tool") and st.learn then out[st.spell] = true end
	end
	return out
end
local function CreditFor(route, makes, avg)
	local credit
	for _, st in ipairs(route.steps) do
		if st.kind == "craft" or st.kind == "tool" then
			for _, m in ipairs(Calc.Materials(st.spell)) do
				if Makers(m[1]) then
					local unit = MatUnit(m[1], makes, 1, nil, nil, avg)
					if unit then
						credit = credit or {}
						credit[m[1]] = unit
					end
				end
			end
		end
	end
	return credit
end
-- What each recipe was used for in a route: spell -> { points, runs } (Rater's spans), on top of
-- what earlier working-outs saw (a recipe left out since keeps what it was seen to run).
local function Spans(route, into)
	local out = {}
	for spell, v in pairs(into or {}) do out[spell] = v end
	local seen = {}
	for _, st in ipairs(route.steps) do
		if st.kind == "craft" then
			local v = seen[st.spell]
			if not v then
				v = { points = 0, runs = 0 }
				seen[st.spell] = v
				out[st.spell] = v
			end
			v.points, v.runs = v.points + (st.to - st.from), v.runs + 1
		end
	end
	return out
end
-- The recipes a route's steps take, in order: what tells two working-outs apart.
local function Shape(route)
	local out = {}
	for _, st in ipairs(route.steps) do
		if st.kind == "craft" then out[#out + 1] = st.spell .. "@" .. st.from end
	end
	return table.concat(out, ",")
end
-- Learning and switching charged over the points the route really uses each recipe for: the first
-- working-out guesses how far each will run (Rater's Run); worked out again with what it used
-- (Spans) until its steps stay the same, at most STEADY_PASSES more times. A recipe bought for two
-- crafts then costs its whole price over those two points, not over the 25 it could have given.
local STEADY_PASSES = 2
local function Steady(route, skill, target, goal, credit, makes, avg)
	local spans
	for _ = 1, STEADY_PASSES do
		spans = Spans(route, spans)
		local again = Route(skill, target, S.max or 0, goal, credit, makes, avg, spans)
		local same = Shape(again) == Shape(route)
		route = again
		if same then break end
	end
	return route
end

local function BuildWith(skill, target, goal, avg)
	local base = Makes()
	local first = Route(skill, target, S.max or 0, goal, nil, base, avg)
	local learned = Learned(first)
	local makes = With(base, learned)
	local credit = CreditFor(first, makes, avg)
	if not credit and next(learned) == nil then
		first.makes = base
		return first
	end
	local route = Route(skill, target, S.max or 0, goal, credit, makes, avg)
	-- (A recipe it learns now that makes what its steps use, and the first route didn't learn.)
	local uses = {}
	for _, st in ipairs(route.steps) do
		if st.kind == "craft" or st.kind == "tool" then
			for _, m in ipairs(Calc.Materials(st.spell)) do uses[m[1]] = true end
		end
	end
	local more = false
	for spell in pairs(Learned(route)) do
		local made = Calc.Output(spell)
		if not learned[spell] and made and uses[made] then
			learned[spell] = true
			more = true
		end
	end
	if more then
		makes = With(base, learned)
		credit = CreditFor(route, makes, avg)
		route = Route(skill, target, S.max or 0, goal, credit, makes, avg)
	end
	route = Steady(route, skill, target, goal, credit, makes, avg)
	route.makes, route.credit = makes, credit
	return route
end
local function Build(skill, target, goal)
	local route = BuildWith(skill, target, goal, nil)
	local avg = Averages(route)
	if avg then
		route = BuildWith(skill, target, goal, avg)
		route.avg = avg
	end
	return route
end

-- Whether the game shows the recipe of the step `skill` is in gray, or green in a step not marked
-- low; or, in a step marked low, shows one of your recipes orange or yellow after all.
local function GameDisagrees(route, skill)
	if Capped() then return false end
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" and s.from <= skill and skill < s.to then
			local step = Calc.Step(s.spell)
			if step ~= nil and (step > GREEN or (step == GREEN and not s.low)) then return true end
			if s.low then
				for spell in pairs(ns.Where.KnownSet()) do
					local data = ns.Recipes[spell]
					if data and data[1] == S.line and not isTool[spell] and not Excluded(spell) then
						local color = Calc.Step(spell)
						if color and color <= YELLOW then return true end
					end
				end
			end
			return false
		end
	end
	return false
end

-- The recipes offered instead of the step you're in: without the ones the game now shows gray (or,
-- in a step not marked low, green).
local function Offered(route, skill)
	if Capped() then return end
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" then
			if s.from == skill and #s.alts > 0 then
				local list = {}
				for _, a in ipairs(s.alts) do
					local step = Calc.Step(a.spell)
					if step == nil or step < GREEN or (step == GREEN and s.low) then list[#list + 1] = a end
				end
				s.alts = list
			end
			return
		end
		if s.kind == "rank" then return end
	end
end

-- What the whole route rests on (a skill-up only trims it): the profession, its cap, the target,
-- the recipes known, prices, talents, the goal, and the tools you hold (they change which recipes
-- need a tool made first).
local function RouteKey(target, count, goal)
	local tools = {}
	for _, tool in ipairs(TOOLS[S.line] or {}) do tools[#tools + 1] = Owns(tool) and 1 or 0 end
	-- (Gather It Yourself: on or off, and your gathering skills while it's on.)
	local own = Plan.OwnGather() and ns.Gathering.SkillKey() or "-"
	-- (And the recipe items you hold of recipes you don't know: free to learn. A standing a recipe
	-- asks for reached forgets the prices, Calc.RepMoved, so Calc.version has that.)
	-- (And what your other professions make: Makes' signature.)
	Makes()
	return table.concat({ S.line, S.max or 0, target, count, Calc.version, tostring(ns.Get("talents")),
		goal, table.concat(tools), own, HeldRecipes(), makesSig }, ":")
end

-- { target, route, shopping } for the open profession, or nil (none open, someone else's).
function Plan.Get()
	if not S.line or S.linked or not ns.Recipes then return nil end
	holding = {}
	local target = Plan.Target()
	local known = ns.Where.KnownSet()
	local count = 0
	for _ in pairs(known) do count = count + 1 end
	local skill = S.skill or 0
	-- The route's choice at each point doesn't hang on where you started, so a skill-up only trims
	-- it; anything else it rests on (cap, target, a recipe learned, prices, talents) works it out anew.
	local goal = Plan.Goal()
	local routeKey = RouteKey(target, count, goal)
	if not full or fullKey ~= routeKey or skill < full.from then
		full, fullKey = Build(skill, target, goal), routeKey
	end
	-- (Enchanting: the Leveling Guide's Disenchant step comes first and gives its points, so the
	-- route goes on from where that leaves you: Disenchant.lua's DE.RouteFrom.)
	local from = skill
	if ns.Disenchant and ns.Disenchant.RouteFrom then from = math.max(skill, ns.Disenchant.RouteFrom()) end
	local key = routeKey .. ":" .. skill .. ":" .. from .. ":" .. ns.Store.version
	if kept and keptKey == key then
		-- (Worked out for exactly this: the one saved with the character is current, so it rests
		-- no longer. ProfLost.RestPlan marks one that was not kept up; a new one, below, has no mark.)
		local c = ns.Store.Char()
		local saved = c and type(c.plans) == "table" and c.plans[S.line]
		if type(saved) == "table" then saved.rested = nil end
		return kept
	end
	-- A route worked out some points ago rests on the data from there on. Where the game now shows
	-- the recipe of the step you're in gray, or green in a step not marked low, the data is off for
	-- it: the route is worked out again from here, with the game's word for every recipe you know.
	if skill > full.from and GameDisagrees(full, skill) then
		full = Build(skill, target, goal)
	end
	local route = Trim(full, from)
	Offered(route, skill)
	local shopping = Shopping(route)
	-- Gold You Still Need: what is still to be spent, before anything is sold, vendored or
	-- disenchanted: the materials still to buy (the Materials tab's To Buy: after what you hold, what
	-- your alts mail you and what you gather) and the recipes to learn. (The route's total is the
	-- other figure: every material at market, what you hold too.)
	local still = shopping.buyTotal
	for _, s in ipairs(route.steps) do
		if (s.kind == "craft" or s.kind == "tool") and s.learn then still = still + s.learn end
	end
	kept, keptKey = { target = target, route = route, shopping = shopping, still = still }, key
	-- What it needs, kept for the item tooltips (yours and, on an alt, theirs).
	local c = ns.Store.Char()
	if c then
		c.plans = c.plans or {}
		local need, gather = {}, nil
		for _, row in ipairs(shopping.rows) do
			need[row.itemID] = row.need
			-- (What you gather yourself is never on the buy lists: Shop.List leaves it out.)
			if row.gather then
				gather = gather or {}
				gather[row.itemID] = true
			end
		end
		-- The recipes the route learns, with the skill range it uses each for: spell -> { from, to }.
		local learn = {}
		for _, s in ipairs(route.steps) do
			if s.kind == "craft" or s.kind == "tool" then
				local use = learn[s.spell]
				if use then
					use[2] = math.max(use[2], s.to)
				elseif s.learn then
					learn[s.spell] = { s.from, s.to }
				end
			end
		end
		-- The first rank the route trains (the trainer's list offers it once you're at its cap).
		local rank
		for _, s in ipairs(route.steps) do
			if s.kind == "rank" then
				rank = { at = s.at, name = RANK_NAMES[s.cap] }
				break
			end
		end
		-- The recipes the route has you buy (a vendor's, or the Auction House's): their items, one
		-- each, with the materials, so the Buy List's Guide List offers them where they are sold.
		-- (One you hold but haven't read yet is in your bags: the list counts it as had.)
		for _, s in ipairs(route.steps) do
			if (s.kind == "craft" or s.kind == "tool") and s.learn and (s.source == "vendor" or s.source == "auction") then
				local item = ns.Where.Teach(s.spell)
				if item then need[item] = math.max(need[item] or 0, 1) end
			end
		end
		c.plans[S.line] = { target = target, need = need, gather = gather, learn = learn, rank = rank, at = time() }
	end
	return kept
end

-- Whether Plan.Get would answer without working the whole route out (it's worked out already).
local function RouteReady()
	if not S.line or S.linked or not ns.Recipes then return true end
	if not full then return false end
	holding = {}
	local known = ns.Where.KnownSet()
	local count = 0
	for _ in pairs(known) do count = count + 1 end
	return fullKey == RouteKey(Plan.Target(), count, Plan.Goal()) and (S.skill or 0) >= full.from
end

-- The route worked out a slice at a time, SLICE_MS a frame (a profession opening, ProfLost handing
-- a guide back): the whole working-out at once held a frame up a tenth of a second or more (Perfy,
-- 2026-11-25). When it's done, Plan.Get answers at once and the pages are drawn again. Nothing runs
-- once it's done: the driver hides itself.
local driver
local function Done()
	sliceCo = nil
	if driver then driver:Hide() end
	pcall(Plan.Get)
	if ns.Changed then ns.Changed() end
end
function Plan.Warm()
	if sliceCo then return end
	if RouteReady() then
		pcall(Plan.Get)
		return
	end
	holding = {}
	local skill, target, goal = S.skill or 0, Plan.Target(), Plan.Goal()
	local known = ns.Where.KnownSet()
	local count = 0
	for _ in pairs(known) do count = count + 1 end
	local key = RouteKey(target, count, goal)
	local co
	co = coroutine.create(function()
		local built = Build(skill, target, goal)
		-- (Kept only if nothing worked one out meanwhile, at once.)
		if sliceCo == co and not (full and fullKey == key and full.from <= skill) then full, fullKey = built, key end
	end)
	sliceCo = co
	if not driver then
		driver = CreateFrame("Frame")
		driver:Hide()
		driver:SetScript("OnUpdate", function(self)
			local c = sliceCo
			if not c then return self:Hide() end
			sliceFrom = Clock()
			local ok, err = coroutine.resume(c)
			if not ok then
				sliceCo = nil
				self:Hide()
				geterrorhandler()(err)
				return
			end
			if coroutine.status(c) == "dead" then Done() end
		end)
	end
	driver:Show()
end

-- The plan when it's ready, else nil with the working-out started (Plan.Warm): for the pages, so
-- opening one never works the whole route out in a single frame.
function Plan.Peek()
	if sliceCo then return nil end
	if RouteReady() then return Plan.Get() end
	Plan.Warm()
	return nil
end
function Plan.Working() return sliceCo ~= nil end

-- Rank names for a cap (for text).
function Plan.RankName(cap) return RANK_SHOWN[cap] end
-- The character level a rank asks (nil for Apprentice).
-- (Ranks.lua's word for the open profession where it has one: Cooking, First Aid and Mining ask
-- for no level.)
function Plan.RankLevel(cap)
	local ranks = ns.Ranks and S.line and ns.Ranks[S.line]
	local rec = ranks and ranks[cap]
	if type(rec) == "table" then return rec.level end
	return RANK_LEVEL[cap]
end
