-- The route's data: Professionally Lost's guide shape { recipes, items, prep, craftOnly, ranks, npcs },
-- built from Recipes' own tables only (ns.Recipes, ns.Trainers through Where.TrainerRows (with
-- TrainerFacts.lua's in-game facts over them; ns.Trainers is already set right by Data/Fixes.lua),
-- ns.Sellers, ns.Drops, ns.QuestRewards, ns.AutomaticRecipes, ns.VendorSellers, ns.PolestarRep,
-- ns.PolestarSources, ns.CorrectionSources and ns.RecipeVendorCosts (a token pattern's other sellers:
-- PatternSource), ns.VendorLimited, ns.Ranks through Ranks.ForRoute, and the gathering tables
-- through Gathering.lua). No row of Professionally Lost's Data/Guides is read or copied (ItemTree's
-- data is in them, with no license): the curated "steps" those had are replaced by the allowed-recipe
-- rule (RouteData.Allowed).
-- Data from ForeverDB.net (https://foreverdb.net), through Glowey's Recipes: Data.
-- The shape follows Professionally Lost's guides (by PinnoWasHere, used with its author's permission).
--
--   guide.recipes[spell] = { learn, yellow, green, grey, ups, reagents = { { item, n } }, makes, yield,
--     src ("auto" | "trainer" | "vendor" | "reputation" | "pattern" | "quest"), step (a static
--     candidate), npcs (trainers or the pattern's vendors of your side), fee, fees ({ [npc] = copper }
--     where trainers differ), pattern (the recipe item), limited, level, faction, standing, cooldown }
--   guide.items[item] = { unlimited (a vendor of your side always has it), vendor (copper), stock (sold
--     only in limited stock: the most one visit holds),
--     craftedBy ({ line }), stockOnly, cooldown, campOnly (made only by ignored camping crafts) }
--   guide.prep[item] = spell (a material the line makes and the route makes itself: bolts, hides)
--   guide.craftOnly[item] = true (gear the line makes that a later recipe takes: made by the route)
--   guide.ranks = Ranks.ForRoute(line); guide.npcs[npc] = { side = "A" | "H" | "N" }; guide.side
-- Built once per profession, side and data version; RouteData.Refresh sets the thresholds each solve.
local _, ns = ...
if not ns.ok then return end

local RD = {}
ns.RouteData = RD

local floor, min = math.floor, math.min

-- Recipes never planned: a cooldown (they can't be made a few dozen at a time) and the holiday ones
-- (their materials and vendors are there a few weeks a year).
local EXCLUDE = { "^Transmute", "Mooncloth$", "Campfire", "Firework", "Winter Veil", "Gingerbread", "Egg Nog",
	"Smokywood", "Snowball", "Holiday", "Hallow" }

-- (Tools come from the client's own SpellTotems rows through Data/Client.lua's ns.RecipeTools and
-- ns.ToolItems (Tools/client.py): RD.ToolGates, RD.ToolNeeds below.)

-- Kinds of gathering a material comes from (Gathering.lua's sources): node line -> kind.
local NODE_KIND = { [182] = "herb", [186] = "ore" }
local SKIN, FISH = 393, 356

local built = {}       -- key -> guide
local version = 0
RD.version = 0

-- Everything built is made again (new data, trainer facts learned, the side changed).
function RD.Forget()
	built = {}
	version = version + 1
	RD.version = version
end

-- ---------------------------------------------------------------------------------------------
-- Small readers
-- ---------------------------------------------------------------------------------------------

-- An NPC's side in the data: "A", "H", or "N" (both, or not known: a recipe with no NPC data is
-- taken to be learnable, as Professionally Lost did).
local function Side(npc)
	local rec = (ns.CorrectionNpcs and ns.CorrectionNpcs[npc]) or (ns.Npcs and ns.Npcs[npc])
		or (ns.PolestarNpcs and ns.PolestarNpcs[npc])
	local side = rec and rec[2]
	if side == "A" or side == "H" then return side end
	return "N"
end
RD.Side = Side

local function Mine(npc, side)
	local s = Side(npc)
	return s == "N" or s == side
end

-- Whether one of `quests` is for your side (Data/EGLink.lua: its races, the NPC that gives it).
local function QuestMine(quests, side)
	for _, id in ipairs(quests or {}) do
		local s, giver = ns.QuestSides and ns.QuestSides[id], ns.QuestGivers and ns.QuestGivers[id]
		if (not s or s == side) and (not giver or Mine(giver, side)) then return true end
	end
	return false
end

local excluded = {}
local function Excluded(spell)
	local v = excluded[spell]
	if v ~= nil then return v end
	v = false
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
RD.Excluded = Excluded

-- A camping craft while the player ignores those (Ignore.lua): never planned, never a maker.
local function CampOff() return ns.Ignore ~= nil and ns.Ignore.CampOff() end
local function Ignored(spell) return ns.Ignore ~= nil and ns.Ignore.Craft(spell) end

-- The item that teaches a recipe (ForeverRecipes', else Polestar's).
local function Teach(spell)
	if ns.Where and ns.Where.Teach then return ns.Where.Teach(spell) end
	local data = ns.Recipes and ns.Recipes[spell]
	return data and data[5] or nil
end

-- A pattern's ways in, from the data: "vendor" (npcs of your side), "reputation", "pattern" (a
-- drop, a container, the world), "quest". The first that applies, vendors first.
local function PatternSource(pattern, side)
	local sellers = {}
	for _, npc in ipairs(ns.Sellers and ns.Sellers[pattern] or {}) do
		local id = type(npc) == "table" and npc[1] or npc
		if type(id) == "number" and Mine(id, side) then sellers[#sellers + 1] = id end
	end
	local how
	for _, s in ipairs(ns.PolestarSources and ns.PolestarSources[pattern] or {}) do
		local kind, id = s[1], s[2]
		if kind == "v" and type(id) == "number" and Mine(id, side) then
			sellers[#sellers + 1] = id
		elseif kind == "r" then
			how = how or "reputation"
			if type(s[4]) == "number" and Mine(s[4], side) then sellers[#sellers + 1] = s[4] end
		elseif kind == "q" then
			if QuestMine({ id }, side) then how = how or "quest" end
		elseif kind == "d" or kind == "o" or kind == "n" or kind == "w" then
			how = how or "pattern"
		end
	end
	-- (Corrections.lua's sellers too, last, only beside a seller already found and only where the data has that vendor's
	-- own token price: EGLink.lua's ns.Sellers rows leave out a seller the corrections list. DDS-15 P2-1.)
	local fix = ns.CorrectionSources and ns.CorrectionSources[pattern]
	local costs = ns.RecipeVendorCosts and ns.RecipeVendorCosts[pattern]
	if #sellers > 0 and type(costs) == "table" and fix and fix.add then
		local have = {}
		for _, id in ipairs(sellers) do have[id] = true end
		for _, s in ipairs(fix.add) do
			local id = s[2]
			local text = s[1] == "v" and costs[id]
			if type(text) == "string" and not text:match("^%d+ copper$") and not have[id] and Mine(id, side) then
				have[id] = true
				sellers[#sellers + 1] = id
			end
		end
	end
	local rep = ns.PolestarRep and ns.PolestarRep[pattern]
	if #sellers > 0 then return rep and "reputation" or "vendor", sellers, rep end
	if rep then return "reputation", sellers, rep end
	if how then return how, sellers, nil end
	if ns.QuestRewards and QuestMine(ns.QuestRewards[pattern], side) then return "quest", sellers end
	if ns.Drops and ns.Drops[pattern] and #ns.Drops[pattern] > 0 then return "pattern", sellers end
	if ns.OtherDrops and ns.OtherDrops[pattern] and #ns.OtherDrops[pattern] > 0 then return "pattern", sellers end
	return nil, sellers
end

-- What a pattern costs at the cheapest of `sellers` (this character's price: Calc.Paid, its discount
-- with the vendor's faction taken off): copper, the vendor; or, where the data prices it in a
-- currency (a Merchant's Favor vendor's), nil, nil and the words for it (Calc.CostText): the lowest
-- amount the sellers ask in the first currency met (Gorhak's 60 or Molkar's 15 Totems: 15). The page
-- names the seller (RoutePage's OtherCost); no vendor is returned here, so LearnOf's order stays.
local function PatternPrice(pattern, sellers)
	local Calc = ns.Calc
	local costs = ns.RecipeVendorCosts and ns.RecipeVendorCosts[pattern]
	local polestar = {}
	for _, s in ipairs(ns.PolestarSources and ns.PolestarSources[pattern] or {}) do
		if s[1] == "v" and type(s[3]) == "number" and s[3] > 0 then polestar[s[2]] = s[3] end
	end
	local best, who, words
	local low, lowKey   -- (the words: the lowest amount among the sellers in the first currency met. DDS-15 P3-2)
	for _, npc in ipairs(sellers or {}) do
		local text = costs and costs[npc]
		-- (The data's own price text at this vendor wins over Polestar's copper there: "10 Deadwood Tribal Beads" is
		-- never 40000 copper. Polestar's copper only where the vendor has no text. Director decision 2, 2026-12-20.)
		local copper
		if type(text) == "string" then copper = tonumber(text:match("^(%d+) copper$")) else copper = polestar[npc] end
		if copper and Calc and Calc.Paid then
			local paid = Calc.Paid(copper, npc)
			if not best or paid < best then best, who = paid, npc end
		elseif type(text) == "string" and Calc and Calc.CostText then
			local n, what = text:match("^(%d+) (.+)$")
			n = tonumber(n)
			if not words then
				words, low, lowKey = Calc.CostText(text, npc), n, what
			elseif n and low and what == lowKey and n < low then
				words, low = Calc.CostText(text, npc), n
			end
		end
	end
	if best then return best, who end
	return nil, nil, words
end
RD.PatternPrice = PatternPrice

-- Limited stock: { [npc] = the most it holds } (ns.VendorLimited, Glowey's Recipes: Data), or nil.
local function LimitedOf(pattern)
	local t = pattern and ns.VendorLimited and ns.VendorLimited[pattern]
	if type(t) == "table" and next(t) then return t end
	return nil
end

-- Whether a recipe's pattern is sold in limited stock, and by whom: bool, { [npc] = max } (the
-- data's), with what a vendor seen this session had left laid over it (RouteSourcing.Stock).
function RD.Limited(spell)
	local t = LimitedOf(Teach(spell))
	if not t then return false, {} end
	local out = {}
	for npc, n in pairs(t) do
		local seen = ns.RouteSourcing and ns.RouteSourcing.Stock(Teach(spell), npc)
		out[npc] = seen or n
	end
	return true, out
end

-- A material's vendor: whether a vendor of your side always has it, the lowest price the data gives
-- (your discounts are Calc's), and, sold only in limited stock, the most one visit to one of them holds.
-- (Always: some seller has no limit (Calc.SellerStock false), or none recorded of an item not limited
-- everywhere. Before 2026-12-16 every seller was "always", and raw fish sold 5 a visit steered routes that
-- need hundreds: routes research B1.)
local function VendorOf(item, side)
	local best, always, most
	local Calc = ns.Calc
	for _, v in ipairs(ns.VendorSellers and ns.VendorSellers[item] or {}) do
		local f = type(v) == "table" and v.faction
		if type(v) == "table" and (not f or f == side or f == "N") and type(v.price) == "number" then
			local each = v.price / math.max(1, v.stack or 1)
			if not best or each < best then best = each end
			local n = Calc and Calc.SellerStock and Calc.SellerStock(item, v.npc)
			if type(n) == "number" then
				if not most or n > most then most = n end
			else
				always = true
			end
		end
	end
	if best == nil then return false, nil end
	return always == true, best, not always and most or nil
end

-- The recipes that make an item: item -> { spell... } (made once).
local makers
local function Makers()
	if makers then return makers end
	makers = {}
	for spell, data in pairs(ns.Recipes or {}) do
		local out = data[4]
		if type(out) == "table" and out[1] then
			local list = makers[out[1]] or {}
			makers[out[1]] = list
			list[#list + 1] = spell
		end
	end
	-- (Lowest spell first: pairs has no order of its own, and the first of equals is named or used.)
	for _, list in pairs(makers) do table.sort(list) end
	return makers
end
RD.Makers = function(item) return Makers()[item] end

-- Whether an item is worn gear (a weapon or armor): what a recipe made from it is "craft-only".
local function Gear(item)
	if not (C_Item and C_Item.GetItemInfoInstant) then return false end
	local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, item)
	return ok and (classID == 2 or classID == 4)
end

-- ---------------------------------------------------------------------------------------------
-- The guide
-- ---------------------------------------------------------------------------------------------

local function Build(line, side)
	local g = { line = line, side = side, recipes = {}, items = {}, prep = {}, craftOnly = {}, npcs = {} }
	local function Npc(id) g.npcs[id] = g.npcs[id] or { side = Side(id) } end
	for spell, data in pairs(ns.Recipes or {}) do
		local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
		local variant = meta and meta.variantFaction
		local t = type(data[2]) == "table" and data[2]
		if data[1] == line and t and (not variant or variant == side) and not Excluded(spell) and not Ignored(spell) then
			local reagents = {}
			local mats = data[3] or {}
			for i = 1, #mats, 2 do
				if type(mats[i]) == "number" then reagents[#reagents + 1] = { mats[i], mats[i + 1] or 1 } end
			end
			local out = type(data[4]) == "table" and data[4] or nil
			local r = { reagents = reagents, makes = out and out[1] or nil, yield = out and out[2] or 1,
				pattern = Teach(spell), level = meta and (meta.levelRequired or meta.minCharacterLevel) or nil,
				knownOnly = meta and meta.knownOnly or nil, ups = 1 }
			if r.level == 1 then r.level = nil end
			if ns.RouteSpecs then r.spec, r.specs = ns.RouteSpecs.NeedOf(spell) end
			-- How it is learned.
			local trainers = ns.Where and ns.Where.TrainerRows(spell) or (ns.Trainers and ns.Trainers[spell])
			local npcs, fees, low, lowLearn = {}, {}, nil, nil
			local Calc = ns.Calc
			for _, rec in ipairs(type(trainers) == "table" and trainers or {}) do
				local npc, fee, req = rec[1], rec[2], rec[3]
				if type(npc) == "number" and Mine(npc, side) then
					npcs[#npcs + 1] = npc
					Npc(npc)
					if type(fee) == "number" then
						-- (What this character pays there: the full fee less its discount with the
						-- trainer's faction.)
						if Calc and Calc.Paid then fee = Calc.Paid(fee, npc) end
						fees[npc] = fee
						if not low or fee < low then low = fee end
					end
					if type(req) == "number" and (not lowLearn or req < lowLearn) then lowLearn = req end
				end
			end
			-- (Cheapest first, so the trainer a page names is the one the fee is for.)
			if next(fees) then
				local at = {}
				for i, npc in ipairs(npcs) do at[npc] = i end
				table.sort(npcs, function(a, b)
					local fa, fb = fees[a] or math.huge, fees[b] or math.huge
					if fa ~= fb then return fa < fb end
					return at[a] < at[b]
				end)
			end
			if ns.AutomaticRecipes and ns.AutomaticRecipes[spell] then
				r.src, r.step = "auto", true
			elseif #npcs > 0 then
				r.src, r.step, r.npcs, r.fee = "trainer", true, npcs, low or 0
				local differ = false
				for _, f in pairs(fees) do
					if f ~= low then differ = true end
				end
				if differ then r.fees = fees end
			elseif ns.AutomaticQuests and QuestMine(ns.AutomaticQuests[spell], side) then
				r.src = "quest"
			elseif r.pattern then
				local how, sellers, rep = PatternSource(r.pattern, side)
				r.src = how
				if #sellers > 0 then
					r.npcs = sellers
					for _, id in ipairs(sellers) do Npc(id) end
				end
				if rep then r.faction, r.standing = rep[1], rep[2] end
				if how == "vendor" or how == "reputation" then
					r.price, r.priceAt, r.priceWords = PatternPrice(r.pattern, sellers)
				end
				local limited = LimitedOf(r.pattern)
				r.limited = limited and true or nil
				-- Sold to your side without a reputation: a candidate (limited or not). One a
				-- reputation gates is one once the standing is reached (RD.Allowed).
				r.step = how == "vendor" or nil
			end
			-- (No way in the data for your side: only once known.)
			-- (A recipe row's 6th field is its TradeSkillCategoryID, not a skill: Data/Client.lua rows
			-- hold 0 there. The learn skill is the row's orange, which Data/Client.lua's ClientLearn
			-- sets from the client where an item teaches it.)
			r.learn = lowLearn or t[1] or 1
			r.yellow, r.green, r.grey = t[2], t[3], t[4]
			r.tools = ns.RecipeTools and ns.RecipeTools[spell] or nil
			-- (The station it is made at: an anvil, a forge, a loom. Data/Client.lua's RecipeFocus.)
			r.focus = ns.RecipeFocus and ns.RecipeFocus[spell] or nil
			g.recipes[spell] = r
		end
	end
	-- Materials, and what the line makes of them itself.
	local by = Makers()
	for _, r in pairs(g.recipes) do
		for _, pair in ipairs(r.reagents) do
			local item = pair[1]
			if not g.items[item] then
				local unlimited, vendor, stock = VendorOf(item, side)
				local lines, cooldownOnly, any, camped = {}, true, false, false
				for _, spell in ipairs(by[item] or {}) do
					if Ignored(spell) then
						camped = true
					else
						any = true
						lines[#lines + 1] = ns.Recipes[spell][1]
						if not Excluded(spell) then cooldownOnly = false end
					end
				end
				local info = { unlimited = unlimited or nil, vendor = vendor, stock = stock, craftedBy = #lines > 0 and lines or nil,
					campOnly = camped and not any or nil }
				if any and cooldownOnly and not unlimited then info.cooldown, info.stockOnly = true, true end
				g.items[item] = info
			end
		end
	end
	-- (A material something gives (ns.GatherItems: a node, a creature's skin or loot, open water, cloth)
	-- is bought or gathered, never only made: Light to Rugged Leather. As prep the solver could use it
	-- only from its maker's learn skill on (Rugged Leather's 22331 at 250 kept every Rugged Leather
	-- recipe out of 225-250: design/route_parity.py, 2026-12-08). Professionally Lost's guides list no
	-- leather as prep either.)
	local gathered = type(ns.GatherItems) == "table" and ns.GatherItems or {}
	for item, info in pairs(g.items) do
		if not info.unlimited and not gathered[item] then
			local best
			for _, spell in ipairs(by[item] or {}) do
				local r = g.recipes[spell]
				if r and (r.step or r.src == "auto") and (not best or (r.learn or 0) < (g.recipes[best].learn or 0)) then best = spell end
			end
			if best then
				if Gear(item) then g.craftOnly[item] = true else g.prep[item] = best end
			end
		end
	end
	-- The tools its recipes ask for: the items that count, this line's recipes that make one (lowest
	-- learn skill first), and the cheapest a vendor of your side always has.
	g.tools = {}
	for _, r in pairs(g.recipes) do
		for _, key in ipairs(r.tools or {}) do
			if not g.tools[key] then
				local items = ns.ToolItems and ns.ToolItems[key] or (key < 0 and { -key }) or {}
				local t = { items = items, makers = {} }
				for _, item in ipairs(items) do
					for _, spell in ipairs(by[item] or {}) do
						local m = g.recipes[spell]
						if m and (m.step or m.src == "auto") then t.makers[#t.makers + 1] = spell end
					end
					local unlimited, price = VendorOf(item, side)
					if unlimited and price and (not t.price or price < t.price) then t.buy, t.price = item, price end
				end
				-- (Where to buy it: the vendors of your side that sell the cheapest.)
				for _, v in ipairs(t.buy and ns.VendorSellers and ns.VendorSellers[t.buy] or {}) do
					local f = type(v) == "table" and v.faction
					if type(v) == "table" and type(v.npc) == "number" and (not f or f == side or f == "N") then
						t.npcs = t.npcs or {}
						t.npcs[#t.npcs + 1] = v.npc
						Npc(v.npc)
					end
				end
				table.sort(t.makers, function(a, b)
					local la, lb = g.recipes[a].learn or 0, g.recipes[b].learn or 0
					if la ~= lb then return la < lb end
					return a < b
				end)
				g.tools[key] = t
			end
		end
	end
	g.ranks = ns.Ranks and ns.Ranks.ForRoute and ns.Ranks.ForRoute(line) or {}
	for _, rank in ipairs(g.ranks) do
		for _, npc in ipairs(rank.npcs or {}) do Npc(npc) end
	end
	return g
end

-- The guide for a profession (nil without the data).
function RD.Build(line)
	if not (line and ns.HasData and ns.HasData()) then return nil end
	local side = ns.Faction and ns.Faction() or "A"
	local TF = ns.TrainerFacts
	-- (Fees and pattern prices are this character's: made again when a standing moves.)
	local key = table.concat({ line, side, version, TF and TF.version or 0, ns.Calc and ns.Calc.repVersion or 0,
		CampOff() and "nocamp" or "" }, ":")
	local g = built[key]
	if not g then
		g = Build(line, side)
		built[key] = g
	end
	return g
end

-- Sets each recipe's thresholds and points a craft for this solve: Calc.RouteThresholds (the data's,
-- corrected once at the current skill by the game's color, Team B's Calc), else the data's own.
function RD.Refresh(guide)
	local Calc = ns.Calc
	local RT = Calc and Calc.RouteThresholds
	for spell, r in pairs(guide.recipes) do
		local learn, yellow, green, grey, ups
		if RT then
			learn, yellow, green, grey, ups = RT(spell)
		end
		if not yellow then
			local t = Calc and Calc.Thresholds and Calc.Thresholds(spell)
			if t then yellow, green, grey = t[2], t[3], t[4] end
		end
		if yellow and grey then
			r.yellow, r.green, r.grey = yellow, green or floor((yellow + grey) / 2), grey
		end
		-- (The learn skill stays the trainers' own where they say: it differs from the orange threshold.)
		if learn and not (r.npcs and r.src == "trainer") then r.learn = learn end
		r.ups = (ups and ups > 0) and ups or 1
	end
	return guide
end

-- ---------------------------------------------------------------------------------------------
-- The allowed-recipe rule (PLAN-FINAL §3.1 (a))
-- ---------------------------------------------------------------------------------------------
-- ctx = { learned = set, held = set of items in the bags/bank/mail, skill, soldOut = set of spells,
--   specHeld = function(spec) -> bool, state = function(item) -> "known" | "asked" | "undiscovered",
--   standing = function(factionID) -> 1..8 (0: not met) }.
-- Returns allowed, why: "learned", "trainer", "vendor", "limited", "reputation" (a pattern a
-- reputation gates, the standing reached: bought from its vendor, or in the bags) (allowed); "drop"
-- (a world drop, quest or AH-only pattern not learned and not in the bags), "gated" (a reputation
-- pattern, the standing not reached: the game won't sell it or let it be learned), "spec", "grey",
-- "undiscovered", "soldout", "none" (not allowed).
-- (Also as RouteData.Allowed(spell, ctx): the guide of the spell's profession is built for it.)
function RD.Allowed(guide, spell, ctx)
	if type(guide) == "number" then
		local data = ns.Recipes and ns.Recipes[guide]
		guide, spell, ctx = data and RD.Build(data[1]), guide, spell
	end
	local r = guide and guide.recipes[spell]
	if not r then return false, "none" end
	ctx = ctx or {}
	local learned = ctx.learned and ctx.learned[spell]
	if ctx.skill and r.grey and ctx.skill >= r.grey then return false, "grey" end
	if learned then return true, "learned" end
	if r.spec then
		local held = false
		for _, spec in ipairs(r.specs or { r.spec }) do
			if ctx.specHeld and ctx.specHeld(spec) then held = true end
		end
		if not held then return false, "spec" end
	end
	if ctx.state then
		if (r.makes and ctx.state(r.makes) == "undiscovered") or (r.pattern and ctx.state(r.pattern) == "undiscovered") then
			return false, "undiscovered"
		end
	end
	if r.knownOnly then return false, "none" end
	if r.src == "auto" or r.src == "trainer" then return true, "trainer" end
	-- A reputation pattern (the client's ItemSparse MinFactionID / MinReputation, as ns.PolestarRep
	-- has it: the vendor sells it, and the pattern teaches, only from that standing on).
	if r.faction and r.standing then
		local mine = ctx.standing and ctx.standing(r.faction) or 0
		if mine < r.standing then return false, "gated" end
		if r.npcs and #r.npcs > 0 then return true, "reputation" end
		if r.pattern and ctx.held and ctx.held[r.pattern] then return true, "reputation" end
		return false, "drop"
	end
	if r.src == "vendor" and not r.faction then
		if r.limited then
			if ctx.soldOut and ctx.soldOut[spell] then return false, "soldout" end
			return true, "limited"
		end
		return true, "vendor"
	end
	if r.pattern and ctx.held and ctx.held[r.pattern] then return true, "learned" end
	return false, "drop"
end

-- ---------------------------------------------------------------------------------------------
-- Gathering (Gather It Yourself)
-- ---------------------------------------------------------------------------------------------
-- What gathers an item and, for the solver only, how many loots one takes (the best source's
-- chance and count from the gathering tables). Never read by a page: pages show counts.

local gather = {}   -- item -> { kind, weight, src } or false
function RD.ForgetGather() gather = {} end

local function GatherInfo(item)
	local v = gather[item]
	if v ~= nil then return v or nil end
	v = false
	local G = ns.Gathering
	-- (Blacklisted by the player, itself or every zone with it: not gathered. Ignore.lua forgets this.)
	if G and G.Blocked and G.Blocked(item) then return nil end
	local list = G and G.Has and G.Has() and G.Sources and G.Sources(item)
	for _, s in ipairs(list or {}) do
		local kind
		if s.kind == "node" then kind = NODE_KIND[s.line]
		elseif s.kind == "mob" then kind = s.line == SKIN and "skin" or "drop"
		elseif s.kind == "fish" then kind = "fish"
		elseif s.kind == "cloth" then kind = "cloth"
		end
		local per
		if s.kind == "cloth" then
			per = (type(s.perKill) == "number" and s.perKill > 0) and 1 / s.perKill or nil
		elseif type(s.chance) == "number" and s.chance > 0 then
			per = 1 / ((s.chance / 100) * math.max(1, s.count or 1))
		end
		if kind and per and (not v or per < v.weight) then
			v = { kind = kind, weight = per, src = kind .. ":" .. tostring(s.entry or s.zone or "") }
		end
	end
	gather[item] = v
	return v or nil
end

-- "herb" | "ore" | "skin" | "fish" | "cloth" | "drop", or nil (not gathered).
function RD.Gather(item)
	local v = GatherInfo(item)
	return v and v.kind or nil
end

-- (Steer only, for RoutePlan's price function under Gather It Yourself: loots a unit, and the
-- source whose loots materials share.)
function RD.SteerWeight(item)
	local v = GatherInfo(item)
	if not v then return nil end
	return v.weight, v.src
end

-- What gathering kind needs which skill line (a kind with none: anyone can).
RD.KIND_LINE = { herb = 182, ore = 186, skin = SKIN, fish = FISH }

-- ---------------------------------------------------------------------------------------------
-- Tools (owner rule 2026-12-09: no step asks for a tool the route never gives)
-- ---------------------------------------------------------------------------------------------

-- An item `held` (item -> count) has that counts for tool `key`, or nil.
local function HeldTool(guide, key, held)
	local t = guide.tools and guide.tools[key]
	for _, item in ipairs(t and t.items or {}) do
		if held and (held[item] or 0) > 0 then return item end
	end
	return nil
end
RD.HeldTool = HeldTool

-- Sets r.gate on every recipe: the lowest skill its tools can be had from (nil: from the start).
-- A tool held or sold by a vendor of your side: from the start; made by this line: from its
-- cheapest-to-reach maker's learn skill (with that maker's own tools); no way: math.huge.
function RD.ToolGates(guide, learned, held)
	learned = learned or {}
	local at = {}   -- tool key -> skill it can be had from
	local function ToolAt(key, depth)
		if at[key] ~= nil then return at[key] end
		local t = guide.tools[key]
		local v = math.huge
		if HeldTool(guide, key, held) or (t and t.buy) then
			v = 0
		elseif t and depth < 4 then
			at[key] = math.huge   -- (a loop of makers is no way)
			for _, spell in ipairs(t.makers) do
				local m = guide.recipes[spell]
				local from = learned[spell] and 0 or (m.learn or 0)
				for _, k in ipairs(m.tools or {}) do from = math.max(from, ToolAt(k, depth + 1)) end
				if from < v then v = from end
			end
		end
		at[key] = v
		return v
	end
	for _, r in pairs(guide.recipes) do
		local gate = 0
		for _, key in ipairs(r.tools or {}) do gate = math.max(gate, ToolAt(key, 0)) end
		r.gate = gate > 0 and gate or nil
	end
	return at
end

-- What the route gives before each step: per step index, the tools its recipe asks for that no
-- earlier step gave, each once: { kind = "held" (bags, bank or mail have one) | "made" (an earlier
-- step makes it) | "make" (spell: its maker, usable at the step) | "buy" (item at a vendor, price) |
-- "none" (no way), key, item, spell, price, npcs (its vendors) }. A "make" carries what one craft of
-- its maker takes (mats = { { item, n } }) and whether the maker still has to be learned (learn =
-- true; RoutePlan says how); the maker's own tools come first, in the same list (owner route rule,
-- round 2: Engineering's Arclight Spanner asks for the Blacksmith Hammer).
function RD.ToolNeeds(guide, steps, held, learned)
	learned = learned or {}
	local given, out = {}, {}
	local function Give(i, st, key, depth)
		if given[key] then return end
		given[key] = true
		local t = guide.tools[key] or { items = {}, makers = {} }
		local need
		local item = HeldTool(guide, key, held)
		if item then need = { kind = "held", key = key, item = item } end
		for j = 1, i - 1 do
			local o = not need and steps[j].spell and guide.recipes[steps[j].spell]
			for _, it in ipairs(o and t.items or {}) do
				if o.makes == it then need = { kind = "made", key = key, item = it, spell = steps[j].spell } end
			end
		end
		for _, spell in ipairs(not need and t.makers or {}) do
			local m = guide.recipes[spell]
			if not need and (learned[spell] or (m.learn or 0) <= st.from) and (m.gate or 0) <= st.from then
				-- (Its own tools first: they are needed to make it.)
				if depth < 4 then
					for _, k in ipairs(m.tools or {}) do Give(i, st, k, depth + 1) end
				end
				-- (Each with its vendors of your side when one always has it: where to buy it.)
				local mats = {}
				for _, pair in ipairs(m.reagents or {}) do
					local npcs
					for _, v in ipairs(ns.VendorSellers and ns.VendorSellers[pair[1]] or {}) do
						local f = type(v) == "table" and v.faction
						if type(v) == "table" and type(v.npc) == "number" and type(v.price) == "number"
							and (not f or f == guide.side or f == "N") then
							npcs = npcs or {}
							npcs[#npcs + 1] = v.npc
						end
					end
					mats[#mats + 1] = { pair[1], pair[2], nil, npcs = npcs }
				end
				need = { kind = "make", key = key, item = m.makes, spell = spell, mats = mats,
					learn = not learned[spell] and m.src ~= "auto" or nil }
			end
		end
		if not need and t.buy then need = { kind = "buy", key = key, item = t.buy, price = t.price, npcs = t.npcs } end
		need = need or { kind = "none", key = key, item = t.items[1] }
		out[i] = out[i] or {}
		out[i][#out[i] + 1] = need
	end
	for i, st in ipairs(steps) do
		local r = st.spell and guide.recipes[st.spell]
		for _, key in ipairs(r and r.tools or {}) do Give(i, st, key, 0) end
	end
	return out
end

-- Recipes' thresholds sanity for a test: the lowest learn skill of a recipe in the guide.
function RD.LowestLearn(guide)
	local low
	for _, r in pairs(guide and guide.recipes or {}) do
		if r.step and (not low or (r.learn or 0) < low) then low = r.learn or 0 end
	end
	return low and min(low, 300) or nil
end
