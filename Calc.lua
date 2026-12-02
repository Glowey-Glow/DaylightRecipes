-- The numbers: what a material costs (Auction House through DaylightMogul, or a vendor with your
-- reputation and Bartering), the chance a craft gives a skill point (with Overtime), what the
-- made item sells, vendors and disenchants for. Every answer is kept until something it hangs
-- on changes (prices, talents, reputation, a setting): Calc.Forget().
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local Calc = {}
ns.Calc = Calc

local floor, max, min = math.floor, math.max, math.min

local cache = {}   -- "kind:id" -> answer
local NONE = {}

-- The game's word on recipes you know (Live), and a recipe's schematic (Materials, Output): asked
-- for every recipe several times a draw, so kept. The game's word changes with every skill-up and
-- profession switch: thrown away when its list updates (below) as well as by Calc.Forget.
local live = {}    -- spell -> { color, canSkillUp, numSkillUps }, or NONE (not one you know)
local matsOf = {}  -- spell -> Calc.Materials' list
local outs = {}    -- spell -> { itemID, count }

-- Bumped whenever the answers are thrown away (prices, talents, reputation, a setting): Craft Next
-- (Plan.lua) keys its own cache on it.
Calc.version = 0
-- Bumped whenever the game's word on your recipes is thrown away (Plan.CraftNext keys on it).
Calc.liveVersion = 0

local liveLine, liveSkill, liveLinked   -- the profession and skill the kept word was read at
local function ForgetLive()
	live = {}
	liveLine, liveSkill, liveLinked = nil, nil, nil
	Calc.liveVersion = Calc.liveVersion + 1
end

function Calc.Forget()
	cache = {}
	matsOf, outs = {}, {}
	ForgetLive()
	Calc.version = Calc.version + 1
end

-- (The list updates on a skill-up, a recipe learned, another profession opened, and on every bag
-- change and craft: each time the colors may have moved.)
local liveEvents = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
	"TRADE_SKILL_DATA_SOURCE_CHANGED", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED" }) do
	pcall(liveEvents.RegisterEvent, liveEvents, e)
end
liveEvents:SetScript("OnEvent", ForgetLive)

local function Kept(key, fn)
	local v = cache[key]
	if v == nil then
		v = fn()
		cache[key] = v == nil and NONE or v
	end
	if v == NONE then return nil end
	return v
end

-- ---------------------------------------------------------------------------------------------
-- Profession talents (Forever's legacy profession tree)
-- ---------------------------------------------------------------------------------------------

local OVERTIME, BARTERING = 1225451, 1225459
local RANKS = {
	[OVERTIME] = { 0.04, 0.08, 0.12, 0.16, 0.20 },   -- skill-up chance, x (1 + this)
	[BARTERING] = { 0.05, 0.10 },                     -- vendor prices, x (1 - this)
}

local function ReadRanks()
	if not C_Traits or not C_Traits.GetConfigIDByTreeID then return nil end
	local tree = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID or 1187
	local config = C_Traits.GetConfigIDByTreeID(tree)
	if not config then return nil end
	local nodes = C_Traits.GetTreeNodes(tree)
	if type(nodes) ~= "table" then return nil end
	local ranks = {}
	for _, nodeID in ipairs(nodes) do
		local node = C_Traits.GetNodeInfo(config, nodeID)
		for _, entryID in ipairs(node and node.entryIDs or {}) do
			local entry = C_Traits.GetEntryInfo(config, entryID)
			local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
			local spell = def and (def.spellID or def.overriddenSpellID)
			if RANKS[spell] then
				-- Only ranks already learned count, not ones picked but not yet applied.
				local committed = false
				for _, id in ipairs(node.entryIDsWithCommittedRanks or {}) do
					if id == entryID then committed = true break end
				end
				ranks[spell] = committed and (node.ranksPurchased or 0) or 0
			end
		end
	end
	return ranks
end

-- overtime, bartering: the bonus each gives now (0 with none, or with the setting off).
function Calc.Talents()
	local t = Kept("talents", function()
		local ok, ranks = pcall(ReadRanks)
		ranks = ok and ranks or {}
		return { overtime = RANKS[OVERTIME][ranks[OVERTIME] or 0] or 0, overtimeRank = ranks[OVERTIME] or 0,
			bartering = RANKS[BARTERING][ranks[BARTERING] or 0] or 0, barteringRank = ranks[BARTERING] or 0 }
	end)
	if not ns.Get("talents") then return 0, 0, t end
	return t.overtime, t.bartering, t
end

-- ---------------------------------------------------------------------------------------------
-- Skill-up chance
-- ---------------------------------------------------------------------------------------------

-- Recipes whose yellow and gray skill ForeverRecipes' table has otherwise than the game are set right
-- from ns.ClientRanges (Data/Client.lua, made by Tools/client.py from the client's own table):
-- { yellow, gray }. Most are Forever's own additions (First Aid Kit, Anvil, ...), which the table
-- gives five points of range (20 to 25, 140 to 145) where the game gives none: yellow and gray at
-- one skill is gray from there on.
local fixed = {}   -- spell -> its thresholds set right (made once)

-- The recipe's four skill thresholds (orange from, yellow, green, gray), or nil when unknown.
function Calc.Thresholds(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	if not data or type(data[2]) ~= "table" then return nil end
	if meta and meta.thresholdsKnown == false then return nil end
	local range = ns.ClientRanges and ns.ClientRanges[spell]
	if range then
		local t = fixed[spell]
		if not t then
			-- (Green is halfway, as the game has it and as every recipe of the data does.)
			t = { data[2][1], range[1], floor((range[1] + range[2]) / 2), range[2] }
			fixed[spell] = t
		end
		return t
	end
	return data[2]
end

-- The game's own word on a recipe you know: its difficulty (0 orange, 1 yellow, 2 green, 3 gray),
-- whether it can still give points, and how many one craft gives. nil for one you don't know (the
-- game only rates those) or a client without it.
-- (No answer at all, the game not ready yet, is asked again next time. Another profession or
-- skill read since throws the kept word away even before the game's list says so.)
local function Live(spell)
	local S = ns.state
	if S and (S.line ~= liveLine or S.skill ~= liveSkill or S.linked ~= liveLinked) then
		ForgetLive()
		liveLine, liveSkill, liveLinked = S.line, S.skill, S.linked
	end
	local v = live[spell]
	if v == nil then
		local info = ns.Ask("GetRecipeInfo", spell)
		if type(info) ~= "table" then return nil end
		v = info.learned and { info.relativeDifficulty, info.canSkillUp, tonumber(info.numSkillUps) } or NONE
		live[spell] = v
	end
	if v == NONE then return nil end
	return v[1], v[2], v[3]
end

-- The game's color step for a recipe you know: 1 orange, 2 yellow, 3 green, 4 gray (nil otherwise).
function Calc.Step(spell)
	local color, canSkillUp = Live(spell)
	if canSkillUp == false then return 4 end
	if type(color) == "number" and color >= 0 and color <= 3 then return color + 1 end
	return nil
end

-- Skill points one craft gives (some give two or more), 1 when the game doesn't say.
function Calc.SkillUps(spell)
	local _, _, n = Live(spell)
	return (n and n > 0) and n or 1
end

-- The chance on yellow and green when the data's thresholds disagree with the game's color (the
-- data is Classic's; Forever retuned some): a typical value for that color.
local COLOR_GUESS = { [1] = 0.75, [2] = 0.25 }

-- chance (0-1, talents in), base (without talents), state: "ok", "cap" (no points left at this
-- skill), "unknown" (no thresholds for it). For a recipe you know, the game's own color decides:
-- orange is a sure point, gray none; on yellow and green the thresholds give the odds.
function Calc.Chance(spell, skill, cap)
	if cap and cap > 0 and skill >= cap then return 0, 0, "cap" end
	local color, canSkillUp = Live(spell)
	if canSkillUp == false or color == 3 then return 0, 0, "ok" end
	local base
	if color == 0 then
		base = 1
	else
		local t = Calc.Thresholds(spell)
		if t then
			local yellow, grey = t[2], t[4]
			if grey <= yellow then
				base = skill < grey and 1 or 0
			else
				base = max(0, min(1, (grey - skill) / (grey - yellow)))
			end
			-- The game says yellow or green where the data has another color: the data is off here.
			-- (By color, not by the odds: the first yellow point is still a sure one, and a recipe
			-- the game shows green is never taken for a yellow one on the data's word.)
			if color and COLOR_GUESS[color] then
				local mine = skill >= grey and 3 or skill < yellow and 0 or skill < t[3] and 1 or 2
				if mine ~= color then base = COLOR_GUESS[color] end
			end
		elseif color and COLOR_GUESS[color] then
			base = COLOR_GUESS[color]
		else
			return nil, nil, "unknown"
		end
	end
	local overtime = Calc.Talents()
	return min(1, base * (1 + overtime)), base, "ok"
end

-- ---------------------------------------------------------------------------------------------
-- Prices
-- ---------------------------------------------------------------------------------------------

local function Mogul(itemID, source)
	if not ns.Get("useAH") and source ~= "vendorbuy" then return nil end
	local M = _G.DaylightMogul
	local price = type(M) == "table" and type(M.API) == "table" and M.API.Price
	if type(price) ~= "function" then return nil end
	local ok, copper = pcall(price, itemID, source)
	if ok and type(copper) == "number" and copper > 0 then return copper end
end

-- Whether Auction House prices are in use: another addon's when the player picked one
-- (PriceSources.lua), DaylightMogul's when it's loaded, else our own (read while you browse, or by
-- a scan from the Queue tab or the Disenchant page).
function Calc.HasAH()
	if not ns.Get("useAH") then return false end
	if ns.Sources and ns.Sources.External() then return true end
	if ns.Prices and ns.Prices.Mogul() then return true end
	return ns.Prices ~= nil and ns.Prices.Has()
end

-- One item on the Auction House, or nil. The picked addon's price first; an item it has none for
-- is priced as it would be without it.
function Calc.AH(itemID)
	return Kept("ah:" .. itemID, function()
		if not ns.Get("useAH") then return nil end
		if ns.Sources then
			local copper = ns.Sources.Get(itemID)
			if copper then return copper end
		end
		if ns.Prices and not ns.Prices.Mogul() then return ns.Prices.Get(itemID) end
		return Mogul(itemID, ns.Get("priceSource") or "market")
	end)
end

-- A price is "Stale" a day after it was seen. Auctions run 12, 24 or 48 hours and the middle one
-- is what most are posted for, so by then most of what that price was read from has sold or run
-- out, and its sellers have been undercut or have posted again. Older prices are still used (up to
-- Prices.lua's two weeks: better than none) but every place that shows one says it is stale and
-- how old, so the player knows to scan or browse again. A price read from the item's steps (Check
-- Prices, a search: Calc.Steps, trusted 15 minutes) is never stale.
Calc.STALE = 24 * 3600

-- How long ago an item's Auction House price was seen, in seconds, or nil (no price, Auction House
-- prices off, or DaylightMogul's prices, which keep their own age).
function Calc.AHAge(itemID)
	if not ns.Get("useAH") then return nil end
	-- (The picked addon's age when its price is the one in use; nil when it keeps none: TSM,
	-- Auctioneer.)
	if ns.Sources and ns.Sources.External() then
		local copper, age = ns.Sources.Get(itemID)
		if copper then return age end
	end
	local P = ns.Prices
	if not P or P.Mogul() or type(P.Age) ~= "function" then return nil end
	return P.Age(itemID)
end

-- Whether an item's Auction House price is stale (Calc.STALE), and its age.
function Calc.Stale(itemID)
	if Calc.Steps(itemID) then return false end
	local age = Calc.AHAge(itemID)
	return age ~= nil and age > Calc.STALE, age
end

local DISCOUNT = { [5] = 0.05, [6] = 0.10, [7] = 0.15, [8] = 0.20 }   -- friendly .. exalted

local function Reputation(factionID)
	if not factionID or factionID <= 0 or not C_Reputation or not C_Reputation.GetFactionDataByID then return 0 end
	local ok, data = pcall(C_Reputation.GetFactionDataByID, factionID)
	return ok and data and DISCOUNT[data.reaction] or 0
end

-- Your standing with a faction (1 Hated .. 8 Exalted), 0 when not known.
local function Standing(factionID)
	if not factionID or factionID <= 0 or not C_Reputation or not C_Reputation.GetFactionDataByID then return 0 end
	local ok, data = pcall(C_Reputation.GetFactionDataByID, factionID)
	return ok and data and tonumber(data.reaction) or 0
end

-- The game says your reputation changed on every point of it (each kill, each turn-in). Vendor
-- prices only move when the discount from a faction a vendor in the data goes by changes, and what
-- a recipe item asks only when a standing it asks for is reached (ns.PolestarRep), so those are
-- what is compared: true when one moved (or on the first ask), and
-- the answers must go.
local repFactions     -- { factionID, ... }: the vendors' factions (made once)
local gateFactions    -- { factionID, ... }: the factions recipe items ask a standing of
local repSeen         -- their discounts and standings as last compared
function Calc.RepMoved()
	if not repFactions then
		repFactions, gateFactions = {}, {}
		local seen = {}
		for _, sellers in pairs(ns.VendorSellers or {}) do
			for _, seller in ipairs(sellers) do
				local id = seller.repFactionID
				if type(id) == "number" and id > 0 and not seen[id] then
					seen[id] = true
					repFactions[#repFactions + 1] = id
				end
			end
		end
		local gated = {}
		for _, rep in pairs(ns.PolestarRep or {}) do
			local id = type(rep) == "table" and rep[1]
			if type(id) == "number" and id > 0 and not gated[id] then
				gated[id] = true
				gateFactions[#gateFactions + 1] = id
			end
		end
	end
	local now = {}
	for i, id in ipairs(repFactions) do now[i] = Reputation(id) end
	for _, id in ipairs(gateFactions) do now[#now + 1] = Standing(id) end
	local sig = table.concat(now, ",")
	if sig == repSeen then return false end
	repSeen = sig
	return true
end

local function SellerAllowed(seller, mine)
	local npc = ns.Npcs and ns.Npcs[seller.npc]
	local side = seller.faction or (npc and npc[2])
	if side and side ~= mine then return false end
	local group = mine == "H" and 4 or 2
	if seller.factionGroup and seller.factionGroup ~= group then return false end
	if seller.enemyGroup and seller.enemyGroup > 0 and bit and bit.band(seller.enemyGroup, group) ~= 0 then return false end
	return true
end

-- One item from the cheapest vendor you can buy from: unit price, the vendor's name.
function Calc.Vendor(itemID)
	local v = Kept("vendor:" .. itemID, function()
		local _, bartering = Calc.Talents()
		local mine = ns.Faction()
		local best, who, npcID
		for _, seller in ipairs(ns.VendorSellers and ns.VendorSellers[itemID] or {}) do
			if seller.price and seller.price > 0 and SellerAllowed(seller, mine) then
				local stack = max(1, seller.stack or 1)
				local unit
				if seller.reported then
					unit = seller.price / stack   -- a price someone saw: discounts unknown, already in
				else
					unit = seller.price * (1 - Reputation(seller.repFactionID)) * (1 - bartering) / stack
				end
				if not best or unit < best then
					local npc = ns.Npcs and ns.Npcs[seller.npc]
					best, who, npcID = unit, seller.name or (npc and npc[1]) or L["Vendor"], seller.npc
				end
			end
		end
		local seen = Mogul(itemID, "vendorbuy")
		if seen and (not best or seen < best) then best, who, npcID = seen, L["Vendor"], nil end
		-- A vendor you've been to yourself (your discounts already in its price).
		local visited, name
		if ns.Store then visited, name = ns.Store.SeenVendor(itemID) end
		if visited and (not best or visited < best) then best, who, npcID = visited, name or L["Vendor"], nil end
		if best then return { unit = best, who = who, npc = npcID } end
	end)
	-- (npc: the data's NPC for the vendor picked, for a map marker: Where.Npc. nil for one you've
	-- been to or DaylightMogul's price, which name no NPC.)
	if v then return v.unit, v.who, v.npc end
end

-- An item's price steps on the Auction House as last read, while they're fresh (Prices.Steps):
-- { at, list = { { q, p }, ... } cheapest first, full }, an empty list when none were for sale.
-- nil when not read lately, with Auction House prices off, or with DaylightMogul's prices in use
-- (it gives one price an item, no steps).
function Calc.Steps(itemID)
	if not ns.Get("useAH") or not ns.Prices or not ns.Prices.Steps then return nil end
	if ns.Prices.Mogul() then return nil end
	return ns.Prices.Steps(itemID)
end

-- What buying n of an item on the Auction House costs, walking its steps cheapest first:
--   cost     copper for the ones the steps cover
--   covered  how many of n that is (less than n: not that many for sale, or not below `below`)
--   known    whether steps were known (false: cost and covered are nil)
--   used     the steps the purchase takes, { { q, p }, ... }
-- below: only steps cheaper than this (a vendor's price for one: dearer steps aren't worth buying).
-- skip: this many of the cheapest are taken already (a plugin's earlier purchases: API.BuyCost).
function Calc.AHCost(itemID, n, below, skip)
	local steps = Calc.Steps(itemID)
	if not steps then return nil, nil, false end
	local cost, covered, used = 0, 0, {}
	local left, over = max(0, n or 0), max(0, skip or 0)
	for _, s in ipairs(steps.list) do
		if left <= 0 or (below and s.p >= below) then break end
		local q = s.q
		if over > 0 then
			local gone = min(over, q)
			over, q = over - gone, q - gone
		end
		if q > 0 then
			local take = min(left, q)
			cost = cost + take * s.p
			covered, left = covered + take, left - take
			used[#used + 1] = { q = take, p = s.p }
		end
	end
	return floor(cost + 0.5), covered, true, used
end

-- Where n of an item are best bought, with its steps known: how many on the Auction House (the
-- ones cheaper than the cheapest vendor, as far as they go), how many from a vendor (the rest,
-- when one sells it), and true. With no vendor all n are the Auction House's, for sale or not.
-- Steps not known: nil, nil, false (Calc.Unit's one answer for the item stands).
function Calc.Split(itemID, n)
	local steps = Calc.Steps(itemID)
	if not steps then return nil, nil, false end
	local vendor = Calc.Vendor(itemID)
	if not vendor then return n, 0, true end
	local _, covered = Calc.AHCost(itemID, n, vendor)
	return covered, n - covered, true
end

-- What n of an item cost bought the cheapest way, and whether that is exact (worked out from
-- fresh steps) or the old estimate, n times Calc.Unit's price. With steps: the Auction House's
-- ones cheaper than a vendor, the rest at the vendor's price; with no vendor, what isn't for sale
-- is counted at the dearest step read (then not exact). nil when the item has no price.
-- skip: as Calc.AHCost's.
function Calc.BuyCost(itemID, n, skip)
	local vendor = Calc.Vendor(itemID)
	local cost, covered, known, used = Calc.AHCost(itemID, n, vendor, skip)
	if not known then
		local unit = Calc.Unit(itemID)
		if not unit then return nil, false end
		return floor(unit * n + 0.5), false
	end
	local rest = n - covered
	if rest <= 0 then return cost, true end
	if vendor then return floor(cost + rest * vendor + 0.5), true end
	local last = used[#used] and used[#used].p
	if not last then
		local steps = Calc.Steps(itemID)
		local top = steps.list[#steps.list]
		last = top and top.p or Calc.AH(itemID)
	end
	if not last then return nil, false end
	return floor(cost + rest * last + 0.5), false
end

-- The cheaper of the two: unit, "ah" | "vendor", the vendor's name.
-- With the item's steps known they decide: the Auction House when its cheapest step is under the
-- vendor's price (how many that holds for is Calc.Split's to say), else the vendor.
-- Without them: a vendor wins over an Auction House a little cheaper but nearly sold out (a craft
-- run needs more than a handful, and the vendor always has them).
local THIN = 10
function Calc.Unit(itemID)
	local vendor, who = Calc.Vendor(itemID)
	local ah = Calc.AH(itemID)
	local steps = Calc.Steps(itemID)
	if steps then
		local first = steps.list[1]
		if first and (not vendor or first.p < vendor) then return first.p, "ah" end
		if vendor then return vendor, "vendor", who end
		-- (None for sale and no vendor: the last price seen, as before.)
		if ah then return ah, "ah" end
		return nil
	end
	if ah and vendor and ah < vendor and ns.Prices and ns.Prices.Quantity then
		local q = ns.Prices.Quantity(itemID)
		if q and q < THIN then ah = nil end
	end
	if ah and (not vendor or ah < vendor) then return ah, "ah" end
	if vendor then return vendor, "vendor", who end
end

-- ---------------------------------------------------------------------------------------------
-- A recipe: materials, what it makes
-- ---------------------------------------------------------------------------------------------

-- { { itemID, count }, ... } from the game's schematic, else the data. (Kept when the game gave
-- it: the data's is the stand-in until it does. Read-only to the callers.)
function Calc.Materials(spell)
	local kept = matsOf[spell]
	if kept then return kept end
	local list = {}
	local s = ns.Ask("GetRecipeSchematic", spell, false)
	if type(s) == "table" and type(s.reagentSlotSchematics) == "table" then
		for _, slot in ipairs(s.reagentSlotSchematics) do
			local r = slot.reagents and slot.reagents[1]
			local basic = slot.reagentType == nil or slot.reagentType == 1
			if basic and r and r.itemID and (slot.quantityRequired or 0) > 0 then
				list[#list + 1] = { r.itemID, slot.quantityRequired }
			end
		end
		if #list > 0 then
			matsOf[spell] = list
			return list
		end
	end
	local data = ns.Recipes and ns.Recipes[spell]
	local mats = data and data[3]
	for i = 1, #(mats or {}), 2 do list[#list + 1] = { mats[i], mats[i + 1] } end
	return list
end

-- itemID, count made (nil for an enchant or a recipe that makes nothing).
-- (Kept when the game gave it, as Materials.)
function Calc.Output(spell)
	local kept = outs[spell]
	if kept then return kept[1], kept[2] end
	local s = ns.Ask("GetRecipeSchematic", spell, false)
	if type(s) == "table" and type(s.outputItemID) == "number" and s.outputItemID > 0 then
		local lo = s.quantityMin or 1
		local hi = max(lo, s.quantityMax or lo)
		outs[spell] = { s.outputItemID, (lo + hi) / 2 }
		return s.outputItemID, (lo + hi) / 2
	end
	local data = ns.Recipes and ns.Recipes[spell]
	local out = data and data[4]
	if type(out) == "table" and out[1] then return out[1], out[2] or 1 end
end

-- { rows = { { itemID, count, unit, total, kind, who } }, total, complete }
function Calc.Cost(spell)
	return Kept("cost:" .. spell, function()
		local out = { rows = {}, total = 0, complete = true }
		for _, m in ipairs(Calc.Materials(spell)) do
			local unit, kind, who = Calc.Unit(m[1])
			local row = { itemID = m[1], count = m[2], unit = unit, kind = kind, who = who }
			if unit then
				row.total = floor(unit * m[2] + 0.5)
				out.total = out.total + row.total
			else
				out.complete = false
			end
			out.rows[#out.rows + 1] = row
		end
		return out
	end)
end

local function ItemInfo(itemID)
	local get = C_Item and C_Item.GetItemInfo or GetItemInfo
	if not get then return nil end
	local name, link, quality, _, _, _, _, _, _, icon, sell, _, _, bind = get(itemID)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
	return name, link, quality, icon, sell, bind
end
Calc.ItemInfo = ItemInfo

-- ---------------------------------------------------------------------------------------------
-- Disenchanting
-- ---------------------------------------------------------------------------------------------

-- Gear the data names no item for: ForeverRecipes' rules (ns.DisenchantRules, rows of { item class
-- (2 weapon, 4 armor), subclass (-1: any), quality, from item level, to item level, profile }) by
-- the item's own class, quality and item level, as the game has them (GetItemInfo). Its rules are
-- for the item levels it has seen; the game gives the same loot over a band of item levels (the
-- client's ItemDisenchantLoot table, build 1.60.1.71037: 5-15, 16-20, then every five to 60, then
-- 61 and up, each band one loot table for its class and quality), so an item level it has no rule
-- for takes the nearest rule in its band. A shirt or a tabard is never disenchanted.
-- Indexed once: class -> quality -> { { item level, profile }, ... }.
local DE_BANDS = { { 1, 15 }, { 16, 20 }, { 21, 25 }, { 26, 30 }, { 31, 35 }, { 36, 40 }, { 41, 45 }, { 46, 50 },
	{ 51, 55 }, { 56, 60 }, { 61, 999 } }
local ruleIndex
local ruleOf = {}         -- itemID -> its rule's profile, or false: an item's facts never change
local NO_DISENCHANT = { INVTYPE_BODY = true, INVTYPE_TABARD = true, [""] = true }
local RuleLookup
local function RuleProfile(itemID)
	local v = ruleOf[itemID]
	if v ~= nil then return v or nil end
	local get = C_Item and C_Item.GetItemInfo or GetItemInfo
	if not (get and ns.DisenchantRules) then return nil end
	local name, _, quality, level, _, _, _, _, equip, _, _, class = get(itemID)
	-- (Not cached by the game yet: asked again next time.)
	if not name then return nil end
	v = RuleLookup(quality, level, equip, class) or false
	ruleOf[itemID] = v
	return v or nil
end
RuleLookup = function(quality, level, equip, class)
	if type(quality) ~= "number" or quality < 2 or quality > 4 or type(level) ~= "number" then return nil end
	if (class ~= 2 and class ~= 4) or NO_DISENCHANT[equip or ""] then return nil end
	if not ruleIndex then
		ruleIndex = {}
		for _, r in pairs(ns.DisenchantRules) do
			if type(r) == "table" and r[6] and (r[2] == -1 or r[2] == nil) and type(r[4]) == "number" then
				local byQ = ruleIndex[r[1]] or {}
				ruleIndex[r[1]] = byQ
				local list = byQ[r[3]] or {}
				byQ[r[3]] = list
				for l = r[4], math.min(r[5] or r[4], r[4] + 200) do list[#list + 1] = { l, r[6] } end
			end
		end
	end
	local byQ = ruleIndex[class]
	local list = byQ and byQ[quality]
	if not list then return nil end
	local lo, hi
	for _, b in ipairs(DE_BANDS) do
		if level >= b[1] and level <= b[2] then lo, hi = b[1], b[2] break end
	end
	if not lo then return nil end
	local best, bestGap
	for _, rule in ipairs(list) do
		local l = rule[1]
		if l >= lo and l <= hi then
			local gap = math.abs(l - level)
			if not bestGap or gap < bestGap or (gap == bestGap and rule[2] < best) then best, bestGap = rule[2], gap end
		end
	end
	return best
end

-- { mats = { { itemID, chance, lo, hi, each (expected count), price, value } }, value, complete }
-- or nil and why: "excluded", "none" (not gear the data knows), "unsupported".
-- The yields are the data's Classic baseline, not yet checked on Forever.
function Calc.Disenchant(itemID)
	if ns.DisenchantExcluded and ns.DisenchantExcluded[itemID] then return nil, "excluded" end
	local known = ns.DisenchantItems and ns.DisenchantItems[itemID]
	local id = known and known[1] or RuleProfile(itemID)
	if not id then return nil, "none" end
	local profile = ns.DisenchantProfiles and ns.DisenchantProfiles[id]
	if not profile then return nil, "unsupported" end
	return Kept("de:" .. itemID, function()
		local out = { mats = {}, value = 0, complete = true }
		for _, row in ipairs(profile) do
			local each = row[2] * (row[3] + row[4]) / 2
			local price = Calc.AH(row[1])
			local m = { itemID = row[1], chance = row[2], lo = row[3], hi = row[4], each = each, price = price }
			if price then
				m.value = each * price
				out.value = out.value + m.value
			else
				out.complete = false
			end
			out.mats[#out.mats + 1] = m
		end
		return out
	end)
end

-- ---------------------------------------------------------------------------------------------
-- What one craft is worth, each way
-- ---------------------------------------------------------------------------------------------

Calc.AH_CUT = 0.05

-- { itemID, count, bound, ah, vendor, de (Calc.Disenchant's), routes = { { label, text, value, profit } } }
-- label is the English name the code compares ("Auction House"), text the one to show.
function Calc.Worth(spell)
	local itemID, count = Calc.Output(spell)
	if not itemID then return nil end
	local name, _, _, _, sell, bind = ItemInfo(itemID)
	local out = { itemID = itemID, count = count, bound = bind == 1, routes = {} }
	local cost = Calc.Cost(spell)
	local function route(label, text, value)
		if not value then return end
		out.routes[#out.routes + 1] = { label = label, text = text, value = value,
			profit = cost.complete and (value - cost.total) or nil }
	end
	if not out.bound then
		local ah = Calc.AH(itemID)
		if ah then
			out.ah = ah * count
			route("Auction House", L["Auction House"], floor(out.ah * (1 - Calc.AH_CUT) + 0.5))
		end
	end
	if name and type(sell) == "number" and sell > 0 then
		out.vendor = sell * count
		route("Vendor", L["Vendor"], out.vendor)
	end
	local de = Calc.Disenchant(itemID)
	if de then
		out.de = de
		if de.value > 0 then route("Disenchant", L["Disenchant"], floor(de.value * count + 0.5)) end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Money text
-- ---------------------------------------------------------------------------------------------

-- (GloweyLib's Text.Money: Daylight UI's coins, else the game's. A loss shows as 0, as always here.)
function Calc.Money(copper)
	return ns.Text.Money(copper)
end
