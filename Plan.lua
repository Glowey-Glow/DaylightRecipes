-- Craft Next for the open profession: your recipes that still give points now, best first by what
-- a skill point costs (Calc's prices: each material the cheaper of buying it and making it with a
-- recipe you know, one level down), at the game's own chance of a point for each. The recipe list's
-- mark on the best one (Tips.Best) reads it. Also the rank names the pages say.
-- Worked out when asked for and kept until something it depends on changes (the skill, the cap,
-- a recipe learned, prices, what you hold).
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local Plan = {}
ns.Plan = Plan

local Calc = ns.Calc
local S = ns.state
local min, max = math.min, math.max

local RANK_SHOWN = { [75] = L["Apprentice"], [150] = L["Journeyman"], [225] = L["Expert"], [300] = L["Artisan"] }
-- A recipe with a material that has no price ranks after every recipe whose materials all have one
-- (this much is added to its figure a point), and among those like it by a stand-in for what the
-- missing ones cost (STAND_IN times what a vendor pays for one, or, when the game hasn't said that
-- yet, a copper for each skill point the recipe is learned at: a rough price level).
local UNPRICED = 1e9
local STAND_IN = 3
local YELLOW, GREEN = 2, 3    -- Calc.Step's colors: 1 orange, 2 yellow, 3 green, 4 gray

-- Recipes left out: ones on a cooldown (they can't be made a few dozen at a time) and the holiday
-- ones (their materials and vendors are only there for a few weeks a year).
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

-- ---------------------------------------------------------------------------------------------
-- Tools the recipes need (Enchanting's rods, Engineering's tools)
-- ---------------------------------------------------------------------------------------------
-- The recipe data doesn't say which recipe needs which tool: the game's own list of a recipe's
-- requirements does (GetRecipeRequirements), and where it says nothing, an enchant needs the best
-- rod there is at the skill it's learned at (Copper from the start, Silver from 100, Golden from 150,
-- Truesilver from 200). A recipe needing a tool you haven't got costs the tool's materials too,
-- or isn't offered when you can't make the tool.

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

-- (Store.Count goes through your bags, bank, mail and every alt: each tool is counted once a
-- working-out.)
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
-- What a craft's materials cost
-- ---------------------------------------------------------------------------------------------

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
-- profession teaches by itself (AutomaticRecipes) once its skill reaches them. Never an alt's.
-- Kept until the profession, skill, known recipes or what's saved changes.
local makesSet, makesKey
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
	makesSet, makesKey = out, key
	return out
end

-- One material's price: the cheaper of buying it (Calc.Unit) and making it with a recipe in
-- `known` (Makes: a bolt from cloth, a bar from ore), `depth` levels down. A recipe on a cooldown
-- or left out (Excluded: Mooncloth, transmutes) is never one.
local function MatUnit(itemID, known, depth)
	local best = Calc.Unit(itemID)
	if depth > 0 then
		for _, spell in ipairs(Makers(itemID) or {}) do
			local data = ns.Recipes[spell]
			if known[spell] and data and not Excluded(spell) then
				local total, ok = 0, true
				for _, m in ipairs(Calc.Materials(spell)) do
					local u = MatUnit(m[1], known, depth - 1)
					if not u then ok = false break end
					total = total + u * m[2]
				end
				local _, each = Calc.Output(spell)
				local unit = total / max(1, each or 1)
				if ok and (not best or unit < best) then best = unit end
			end
		end
	end
	return best
end

-- A material with no price, for ranking only (UNPRICED): STAND_IN times what a vendor pays for one,
-- else a copper for each skill point of the recipe using it (learnAt).
local function StandIn(itemID, learnAt)
	local sell = select(5, Calc.ItemInfo(itemID))
	if type(sell) == "number" and sell > 0 then return sell * STAND_IN end
	return max(1, learnAt or 1)
end

-- The skill a recipe turns green at by its thresholds (gray, for one that goes straight to gray).
local function GoodTo(t)
	return min(t[3] or t[4], t[4])
end

-- What a craft costs a skill point at chance p of a point and ups points a point-giving craft: the
-- misses are paid for too, shared among the points.
local function PerPoint(c, p, ups)
	return c / (p * (ups or 1))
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

-- Your recipes of the open profession rated now, at your skill: spell -> { rank, chance, complete }.
-- rank: what a skill point costs (PerPoint), with the tool it needs when you haven't got one (its
-- materials spread over the points the recipe gives before it turns green); a recipe missing a
-- price ranks after every priced one (UNPRICED), by its stand-in. nil: a tool it needs you can't
-- make now.
local function RateNow()
	local out = {}
	local known = ns.Where.KnownSet()
	local makes = Makes()
	local mine = ns.Faction()
	local skill = S.skill or 0
	holding = {}
	local mats = {}       -- spell -> what one craft's materials cost (the tools' too)
	local function Mats(spell, learnAt)
		local v = mats[spell]
		if v then return v[1], v[2], v[3] end
		local total, complete, guess = 0, true, 0
		for _, m in ipairs(Calc.Materials(spell)) do
			local u = MatUnit(m[1], makes, 1)
			if u then
				total = total + u * m[2]
			else
				complete = false
				guess = guess + StandIn(m[1], learnAt) * m[2]
			end
		end
		mats[spell] = { total, complete, guess }
		return total, complete, guess
	end
	for spell in pairs(known) do
		local data = ns.Recipes and ns.Recipes[spell]
		if data and data[1] == S.line and not Excluded(spell) then
			local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
			local variant = meta and meta.variantFaction
			local t = Calc.Thresholds(spell)
			if t and t[4] and t[4] > 0 and (not variant or variant == mine) then
				local p = Calc.Chance(spell, skill, S.max)
				if p and p > 0 then
					local learnAt = ns.Where.Required(spell) or t[1] or 0
					local total, complete, guess = Mats(spell, learnAt)
					local extra = 0
					local tool = ToolFor(spell, data, learnAt)
					local ok = true
					if tool and not Owns(tool) then
						if known[tool.spell] then
							local tm = Mats(tool.spell, tool.at)
							extra = tm / max(1, GoodTo(t) - skill)
						else
							ok = false
						end
					end
					if ok then
						local rank = PerPoint(total + guess, p, Calc.SkillUps(spell)) + extra + (complete and 0 or UNPRICED)
						out[spell] = { rank = rank, chance = p, complete = complete }
					end
				end
			end
		end
	end
	return out
end

-- { { spell, chance, step, perPoint (copper a point; nil when unpriced), rank, can (how many you
-- can make now), low } }, best first, at most `count`. Only recipes that are orange or yellow now;
-- when none of yours is, the green ones that come nearest the best chance there is (each with
-- low = true).
-- (Asked for the recipe list's mark: the list is kept until the profession, skill, cap, known
-- recipes, prices, the game's colors or what you hold (Store.version) change; how many you can make
-- is asked again each time. Read-only to the callers.)
local nextKept = {}   -- count -> { key, list }
local function NextKey()
	local known = ns.Where.KnownSet()
	return table.concat({ S.line, S.skill or 0, S.max or 0, Calc.version, Calc.liveVersion,
		ns.Store and ns.Store.version or 0, tostring(known) }, ":")
end
function Plan.CraftNext(count)
	local out = {}
	if not S.line or S.linked then return out end
	local key = NextKey()
	local kept = nextKept[count or 5]
	if kept and kept[1] == key then
		for _, e in ipairs(kept[2]) do e.can = Craftable(e.spell) end
		return kept[2]
	end
	for spell, e in pairs(RateNow()) do
		-- (Its color: the game's own, else the data's.)
		local step = Calc.Step(spell)
		if not step then
			local t = Calc.Thresholds(spell)
			step = t and (S.skill or 0) >= GoodTo(t) and GREEN or YELLOW
		end
		out[#out + 1] = { spell = spell, chance = e.chance, step = step, complete = e.complete, rank = e.rank,
			perPoint = e.complete and e.rank or nil }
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

-- Everything worked out is thrown away (prices changed).
function Plan.Forget()
	makesKey = nil
	nextKept = {}
end

-- Rank names for a cap (for text).
function Plan.RankName(cap) return RANK_SHOWN[cap] end
