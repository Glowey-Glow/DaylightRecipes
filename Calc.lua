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
local cacheAt = 0  -- Calc.version they were made at
local NONE = {}

-- The game's word on recipes you know (Live), and a recipe's schematic (Materials, Output): asked
-- for every recipe several times a draw, so kept. The game's word changes with every skill-up and
-- profession switch: thrown away when its list updates (below) as well as by Calc.Forget.
local live = {}    -- spell -> { color, canSkillUp, numSkillUps }, or NONE (not one you know)
local matsOf = {}  -- spell -> Calc.Materials' list
local outs = {}    -- spell -> { itemID, count, the game's least (nil: not said) }
local shifts = {}  -- spell -> { line, skill, shift }: Calc.RouteThresholds' correction

-- Bumped whenever the answers are thrown away (prices, talents, reputation, a setting): the route
-- (RoutePlan.lua) keys its own cache on it.
Calc.version = 0
-- Bumped whenever the game's word on your recipes is thrown away (the route keys on it).
Calc.liveVersion = 0

local liveLine, liveSkill, liveLinked   -- the profession and skill the kept word was read at
local function ForgetLive()
	live = {}
	shifts = {}
	liveLine, liveSkill, liveLinked = nil, nil, nil
	Calc.liveVersion = Calc.liveVersion + 1
end

-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return live, shifts, liveLine, liveSkill, liveLinked end,
		function(a, b, c, d, e) live, shifts, liveLine, liveSkill, liveLinked = a, b, c, d, e end,
		function() return {}, {} end)
end

-- The earliest time a fresh price step read into the kept answers stops being fresh (Prices.Steps
-- answers only FRESH seconds after a read): past it, every kept answer goes (Calc.Expire), so an
-- "Exact" cost or a "Sure" never outlives the 15 minutes after Check Prices. Checked on read, no
-- timer here (Prices.lua's one-shot after a read redraws the pages).
local stepsUntil
local function Clock() return _G.GetServerTime and _G.GetServerTime() or time() end

-- (A tour's sample has its own: what is made rather than bought goes by the recipes known, so its
-- costs are never the player's. Either's go once Calc.version moved while the other was in: Kept.)
if ns.Sim then
	ns.Sim.Keep(function() return cache, stepsUntil, cacheAt end,
		function(a, b, c) cache, stepsUntil, cacheAt = a, b, c end,
		function() return {}, nil, Calc.version end)
end

function Calc.Forget()
	cache = {}
	stepsUntil = nil
	matsOf, outs = {}, {}
	ForgetLive()
	Calc.version = Calc.version + 1
	cacheAt = Calc.version
end

-- (The list updates on a skill-up, a recipe learned, another profession opened, and on every bag
-- change and craft: each time the colors may have moved.)
local liveEvents = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
	"TRADE_SKILL_DATA_SOURCE_CHANGED", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED" }) do
	pcall(liveEvents.RegisterEvent, liveEvents, e)
end
-- (A recipe learned also changes what can be made rather than bought: Calc.MakeOrBuy's answers go.)
liveEvents:SetScript("OnEvent", function(_, event)
	if event == "NEW_RECIPE_LEARNED" then return Calc.Forget() end
	ForgetLive()
end)

-- Throws the kept answers away once a fresh step they read has gone stale. true when it did.
function Calc.Expire()
	if stepsUntil and Clock() > stepsUntil then
		Calc.Forget()
		return true
	end
	return false
end

local function Kept(key, fn)
	if cacheAt ~= Calc.version then cache, stepsUntil, cacheAt = {}, nil, Calc.version end
	if stepsUntil and Clock() > stepsUntil then Calc.Forget() end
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
			base = Calc.ChanceFor(yellow, grey, skill)   -- (the one formula, below)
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
-- Skill-up chance at any skill (the route: every point from here to the target)
-- ---------------------------------------------------------------------------------------------
-- Calc.Chance answers for the skill you have now, from the game's color. A route asks about skill
-- points still to come, where the game's color says nothing: there the thresholds alone decide.
-- They are set right once, at the skill you have, by the game's own color for a recipe you know:
-- when the data's band there disagrees, all four move by the smallest shift that makes it agree
-- (kept per profession and skill). No other point reads the game.

-- The data's color at a skill: 0 orange, 1 yellow, 2 green, 3 gray.
local function Band(t, skill, d)
	if skill >= t[4] + d then return 3 end
	if skill < t[2] + d then return 0 end
	if skill < t[3] + d then return 1 end
	return 2
end

local function Shift(spell, t)
	local S = ns.state
	local data = ns.Recipes and ns.Recipes[spell]
	if not (S and S.line and data and data[1] == S.line and type(S.skill) == "number") then return 0 end
	local kept = shifts[spell]
	if kept and kept[1] == S.line and kept[2] == S.skill then return kept[3] end
	local d = 0
	local color, canSkillUp = Live(spell)
	if canSkillUp == false then color = 3 end
	if type(color) == "number" and color >= 0 and color <= 3 and Band(t, S.skill, 0) ~= color then
		for step = 1, 300 do
			if Band(t, S.skill, -step) == color then d = -step break end
			if Band(t, S.skill, step) == color then d = step break end
		end
	end
	shifts[spell] = { S.line, S.skill, d }
	return d
end

-- learn (orange from), yellow, green, gray, ups (points one craft gives: the game's for a recipe
-- you know, else 1), or nil when the recipe's thresholds aren't known.
function Calc.RouteThresholds(spell)
	local t = Calc.Thresholds(spell)
	if not t then return nil end
	local d = Shift(spell, t)
	return t[1] + d, t[2] + d, t[3] + d, t[4] + d, Calc.SkillUps(spell)
end

-- The chance (0-1) one craft gives a point at `skill`, and the points it gives on average (the
-- chance times ups): sure below yellow, none from gray on, falling evenly between; Overtime in.
-- nil when the thresholds aren't known.
-- The one chance formula (the route's RouteGuide.Chance reads it too): 1 below yellow, 0 at gray,
-- linear between, times `boost` (1 + Overtime), capped at 1. (A recipe whose yellow and gray are one
-- skill is orange up to it and gray from it.)
function Calc.ChanceFor(yellow, grey, skill, boost)
	if skill >= grey then return 0 end
	if skill < yellow or grey <= yellow then return 1 end
	local p = (grey - skill) / (grey - yellow)
	if boost and boost ~= 1 then p = min(1, p * boost) end
	return p
end

function Calc.ChanceAt(spell, skill)
	local _, yellow, _, grey, ups = Calc.RouteThresholds(spell)
	if not yellow or type(skill) ~= "number" then return nil end
	local overtime = Calc.Talents()
	local p = Calc.ChanceFor(yellow, grey, skill, 1 + (overtime or 0))
	return p, p * (ups or 1)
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

-- DaylightMogul's price of a kind ("minbuyout": its lowest buyout, what the history files), or nil.
function Calc.MogulPrice(itemID, kind) return Mogul(itemID, kind) end

-- Whether Auction House prices are in use: another addon's when the player picked one
-- (PriceSources.lua), DaylightMogul's when it's loaded, else our own (read while you browse, or by
-- a scan from the Queue tab or the Disenchant page).
function Calc.HasAH()
	if not ns.Get("useAH") then return false end
	if ns.Sources and ns.Sources.External() then return true end
	if ns.Prices and ns.Prices.Mogul() then return true end
	return ns.Prices ~= nil and ns.Prices.Has()
end

-- ---------------------------------------------------------------------------------------------
-- How old a price may be: the one freshness table (PLAN-FINAL §4.2). Every age is on the
-- server's clock (GetServerTime), and every place that judges a price's age asks Calc.Grade:
--   exact   read from the item's price steps (Check Prices or a search) at most 15 minutes ago
--   fresh   seen in the last day
--   stale   seen 1 to 3 days ago: still used, every amount built on it says "Estimate"
--   old     seen 3 to 14 days ago: never in an amount shown or planned (the route's solver may
--           steer by it, Calc.RoutePrice); listed by name instead
--   none    no sighting at all, or older than two weeks (Prices.lua keeps no older one)
-- Auctions run 2, 8 or 24 hours on this client (the sell frame's AUCTION_DURATION_ONE/TWO/THREE,
-- Blizzard_AuctionHouseSellFrame.lua:166; global strings 20510-20512), so after a day what a price
-- was read from has sold, run out or been undercut: "Stale".
-- ---------------------------------------------------------------------------------------------

local DAY = 86400
Calc.GRADES = { exact = 15 * 60, fresh = DAY, stale = 3 * DAY, keep = 14 * DAY }
-- (The "Stale" mark the pages draw: past fresh.)
Calc.STALE = Calc.GRADES.fresh
local GRADE_RANK = { exact = 1, fresh = 2, stale = 3, old = 4, none = 5 }

local function Now() return _G.GetServerTime and _G.GetServerTime() or time() end
Calc.Now = Now

-- The grade of a price seen `age` seconds ago; hasSteps: read from fresh price steps.
function Calc.Grade(age, hasSteps)
	if type(age) ~= "number" then return "none" end
	if age < 0 then age = 0 end
	local G = Calc.GRADES
	if hasSteps and age <= G.exact then return "exact" end
	if age <= G.fresh then return "fresh" end
	if age <= G.stale then return "stale" end
	if age <= G.keep then return "old" end
	return "none"
end

-- The worse of two grades.
function Calc.Worse(a, b)
	return (GRADE_RANK[a] or 5) >= (GRADE_RANK[b] or 5) and (a or "none") or b
end

-- Whether a grade may go into an amount shown or planned.
function Calc.Usable(grade) return grade == "exact" or grade == "fresh" or grade == "stale" end

-- The Auction House price in use for one item, whatever its age: copper, when it was seen (server
-- time; nil when the source keeps no age: TSM, Auctioneer, DaylightMogul), and its source
-- ("<reader id>" | "dui" | "own" | "mogul"). The picked addon's price first; an item it has none
-- for is priced as it would be without it.
-- With Price Basis on Lowest Posting the picked addon is read for its lowest buyout (its lowKind);
-- one that has none (Auctioneer, Oribos Exchange) is passed over for Daylight UI's and our own,
-- and DaylightMogul is asked for its lowest buyout. wantLow: that lowest buyout whatever the basis
-- (Calc.Basis' stand-in for a short Median or 7-Day Average is called Lowest Posting, so it is one:
-- never the picked addon's market value or median); false: the price in use whatever the basis
-- (Calc.Known).
local function Raw(itemID, wantLow)
	local low = wantLow
	if low == nil then low = (Calc.BasisKey and Calc.BasisKey() == "lowest") or false end
	local v = Kept((low and "rawlow:" or "raw:") .. itemID, function()
		if not ns.Get("useAH") then return nil end
		if ns.Sources then
			local copper, age = ns.Sources.Get(itemID, low)
			if copper then
				local X = ns.Sources.External()
				return { copper, age and (Now() - age) or nil, X and X.id or "addon" }
			end
		end
		local P = ns.Prices
		if P and not P.Mogul() then
			local copper = P.Get(itemID)
			if not copper then return nil end
			local age = type(P.Age) == "function" and P.Age(itemID) or nil
			local src = type(P.Source) == "function" and P.Source(itemID) or "own"
			return { copper, age and (Now() - age) or nil, src }
		end
		local copper = Mogul(itemID, low and "minbuyout" or ns.Get("priceSource") or "market")
		if copper then return { copper, nil, "mogul" } end
	end)
	if not v then return nil end
	return v[1], v[2] and math.max(0, Now() - v[2]) or nil, v[3]
end

-- The same for plugins and the history (Prices.lua's sightings): copper, age (seconds or nil),
-- source.
function Calc.AHSource(itemID) return Raw(itemID) end

-- The grade of the Auction House price in use: a source that keeps no age is an Estimate at best
-- ("stale"): never fresh, never exact.
local function RawGrade(age, copper)
	if not copper then return "none" end
	if age == nil then return "stale" end
	return Calc.Grade(age)
end

-- One item on the Auction House, or nil: the price in use while it may be shown (exact, fresh or
-- stale); older than three days it is no price here (Calc.PriceInfo still says it, as "old").
function Calc.AH(itemID)
	local copper, age = Raw(itemID)
	if not copper or not Calc.Usable(RawGrade(age, copper)) then return nil end
	return copper
end

-- Whether any Auction House price that may be shown is known for an item, whatever the basis: the
-- picked addon's own kind (Auctioneer's market value under Lowest Posting too), else ours, Daylight
-- UI's or DaylightMogul's. For "a price, but none at the basis" (Pages.Worth), never a cost or sale.
function Calc.Known(itemID)
	local copper, age = Raw(itemID, false)
	return copper ~= nil and Calc.Usable(RawGrade(age, copper))
end

-- One of an item sold on the Auction House, at Price Basis (Calc.Basis, below), or nil while it has
-- no price that may be shown (Calc.AH) or none at the basis: the number Worth and Disenchant sell
-- at, so a page that weighs selling against disenchanting compares like with like. Pure (owner
-- decision D3): with no number at the basis (no history and no lowest posting: Auctioneer's or
-- TSM's market value alone) there is no sale, never the price now under the basis' name.
function Calc.SaleUnit(itemID)
	if not Calc.AH(itemID) then return nil end
	return (Calc.Basis(itemID))
end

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

-- ---------------------------------------------------------------------------------------------
-- The usual price: the median of an item's daily lows in the last 14 days (Prices.History: our
-- own sightings, Daylight UI's lows and the picked addon's lowest postings, one low a day, the
-- lower kept). 14 days, as much as the history keeps: scans days apart never put 3 days into one
-- week (the owner's decision D2, 2026-12-09, over the week of 2026-12-02).
-- ---------------------------------------------------------------------------------------------

Calc.MEDIAN_DAYS = 14     -- the median's window, and Price Days' ("2 of 14")
Calc.AVERAGE_DAYS = 7     -- the 7-Day Average's window, as its name says

-- The lows of the last `window` days (today included), as a sorted list.
local function Lows(itemID, window)
	return Kept("lows:" .. window .. ":" .. itemID, function()
		local P = ns.Prices
		local h = P and type(P.History) == "function" and P.History(itemID) or nil
		if type(h) ~= "table" then return nil end
		local today = floor(Now() / DAY)
		local out = {}
		for _, e in ipairs(h) do
			if type(e) == "table" and type(e.day) == "number" and e.day > today - window and e.day <= today
				and type(e.low) == "number" and e.low > 0 then
				out[#out + 1] = e.low
			end
		end
		table.sort(out)
		return out
	end)
end

-- copper, days: the median of the last 14 days' daily lows, nil with fewer than `days` days (3
-- when not said); days is how many days there are either way.
function Calc.Usual(itemID, days)
	local list = type(itemID) == "number" and Lows(itemID, Calc.MEDIAN_DAYS) or nil
	local n = list and #list or 0
	if n == 0 or n < (tonumber(days) or 3) then return nil, n end
	if n % 2 == 1 then return list[(n + 1) / 2], n end
	return (list[n / 2] + list[n / 2 + 1]) / 2, n
end

-- copper, days: the mean of the last 7 days' daily lows, nil with fewer than `days` days (3 when
-- not said, never more than 7); days is how many there are either way.
function Calc.Average(itemID, days)
	local list = type(itemID) == "number" and Lows(itemID, Calc.AVERAGE_DAYS) or nil
	local n = list and #list or 0
	local need = min(tonumber(days) or 3, Calc.AVERAGE_DAYS)
	if n == 0 or n < need then return nil, n end
	local sum = 0
	for _, v in ipairs(list) do sum = sum + v end
	return sum / n, n
end

-- ---------------------------------------------------------------------------------------------
-- Price Basis (Options > Recipes > Prices, and Profit's pickers): which number every Auction House
-- cost and sale is worked out at, the same everywhere (owner decisions D1, D3: no blend around it).
--   median   the median of the last 14 days' lows (Calc.Usual)
--   lowest   the lowest posting now (the price in use, at most 3 days old; with a price addon,
--            its lowest-buyout kind: PriceSources.lua's lowKind)
--   average  the mean of the last 7 days' lows (Calc.Average)
-- Each needs Price Days' days (the floor, 3 by default). Short: Median and 7-Day Average use the
-- lowest posting, the lowest posting the median; the answer says it fell back ("short").
-- Fresh price steps (Check Prices) still make costs Exact whatever the basis: they are real
-- listings (Calc.BuyCost).
-- ---------------------------------------------------------------------------------------------

Calc.BASES = { "median", "lowest", "average" }
local BASIS_OK = { median = true, lowest = true, average = true }

function Calc.BasisKey()
	local v = ns.Get and ns.Get("priceBasis")
	return BASIS_OK[v] and v or "median"
end

-- Sets it from a player's pick (Profit's pickers row; the options row writes it itself). true when
-- saved.
function Calc.SetBasis(key)
	if not BASIS_OK[key] or type(ns.Set) ~= "function" then return false end
	local saved = ns.Set("priceBasis", key)
	Calc.Forget()
	return saved ~= false
end

-- The days Price Days asks for (its floor; Calc.Floors below reads the same setting).
local function NeedDays()
	local v = tonumber(ns.Get and ns.Get("profitDays"))
	for _, f in ipairs(ns.FLOORS or {}) do
		if f.key == "profitDays" then
			for _, c in ipairs(f.choices) do
				if c == v then return v end
			end
			return f.default
		end
	end
	return 3
end

-- An item's price at the basis: copper, how ("median" | "lowest" | "average": the one used),
-- and short (true: the basis picked lacked its days or a price, the other one stood in). nil
-- with neither.
function Calc.Basis(itemID)
	-- (Auction House prices off: no Auction House number at any basis, the history included.)
	if type(itemID) ~= "number" or not ns.Get("useAH") then return nil end
	local v = Kept("basis:" .. itemID, function()
		local key, need = Calc.BasisKey(), NeedDays()
		local function lowest()
			local copper, age = Raw(itemID, true)
			if copper and age and age > Calc.GRADES.stale then copper = nil end
			return copper
		end
		local copper
		if key == "lowest" then
			copper = lowest()
			if copper then return { copper, "lowest", false } end
			copper = Calc.Usual(itemID, need)
			if copper then return { copper, "median", true } end
			return nil
		end
		if key == "average" then copper = Calc.Average(itemID, need) else copper = Calc.Usual(itemID, need) end
		if copper then return { copper, key, false } end
		copper = lowest()
		if copper then return { copper, "lowest", true } end
		return nil
	end)
	if not v then return nil end
	return v[1], v[2], v[3]
end

-- The days Price Days counts over for a basis (the current one when not said): 7 for the 7-Day
-- Average, whose number rests on the last 7 days only; 14 for the Median and Lowest Posting (whose
-- stand-in is the median). So a note and a floor judge the days the number really rests on.
function Calc.BasisWindow(key)
	if (key or Calc.BasisKey()) == "average" then return Calc.AVERAGE_DAYS end
	return Calc.MEDIAN_DAYS
end

-- How many of an item were up when its price was read, or nil (not known): ours or Daylight UI's
-- (Prices.Quantity), else the picked addon's when its reader gives one (AHDB: PriceSources.lua).
function Calc.Listed(itemID)
	local q = ns.Prices and type(ns.Prices.Quantity) == "function" and ns.Prices.Quantity(itemID) or nil
	if q == nil and ns.Sources and type(ns.Sources.Quantity) == "function" then q = ns.Sources.Quantity(itemID) end
	return type(q) == "number" and q or nil
end

-- What is known of an item's Auction House price, or nil when nothing is:
--   price   the price in use now (the cheapest step's while the steps are fresh)
--   age     seconds since it was seen (nil: its source keeps no age)
--   grade   Calc.Grade's word for it ("exact" only with fresh steps)
--   days    days with a low in the basis' window (Calc.BasisWindow: the last 14, the last 7 under
--           the 7-Day Average): what Price Days' floor and every note judge
--   window  that window (14 or 7); days14: days with a low in the last 14 (the "sure" rule)
--   usual   Calc.Usual (the 14-day median, Price Days' days needed), or nil
--   basis   the price at Price Basis (Calc.Basis), or nil; basisHow the one used ("median" |
--           "lowest" | "average"), basisShort true when the one picked stood aside for it
--   need    the days Price Days asks for
--   listed  how many were up when it was seen (nil: not known)
--   source  "steps" | "<reader id>" | "mogul" | "dui" | "own"
function Calc.PriceInfo(itemID)
	if type(itemID) ~= "number" or not ns.Get("useAH") then return nil end
	local need = NeedDays()
	local usual, days14 = Calc.Usual(itemID, need)
	local window, days = Calc.BasisWindow(), days14
	if window ~= Calc.MEDIAN_DAYS then
		local _, n = Calc.Average(itemID, need)
		days = n
	end
	local basis, basisHow, basisShort = Calc.Basis(itemID)
	local function info(t)
		t.days, t.usual, t.basis, t.basisHow, t.basisShort, t.need = days, usual, basis, basisHow, basisShort, need
		t.window, t.days14 = window, days14
		return t
	end
	local steps = Calc.Steps(itemID)
	if steps then
		local listed = 0
		for _, s in ipairs(steps.list) do listed = listed + (s.q or 0) end
		local first = steps.list[1]
		if first then
			return info({ price = first.p, age = math.max(0, Now() - (steps.at or Now())), grade = "exact",
				listed = listed, source = "steps" })
		end
		-- (A fresh search found none for sale: nothing to buy at any price now. The last price seen
		-- keeps its own age and grade, so one over three days old is in no shown amount, and
		-- listed 0 fails WorthIt's "listed".)
		local copper, age, source = Raw(itemID)
		return info({ price = copper, age = age, grade = RawGrade(age, copper), listed = 0, source = source })
	end
	local copper, age, source = Raw(itemID)
	if not copper and not usual then return nil end
	local listed = Calc.Listed(itemID)
	return info({ price = copper, age = age, grade = RawGrade(age, copper), listed = copper and listed or nil,
		source = source })
end
-- (The name the AH research gave the same answer.)
Calc.Confidence = Calc.PriceInfo

-- Whether an item's Auction House price is stale (Calc.STALE), and its age.
function Calc.Stale(itemID)
	if Calc.Steps(itemID) then return false end
	local age = Calc.AHAge(itemID)
	return age ~= nil and age > Calc.STALE, age
end

-- What the game takes off a faction's vendors and trainers, by your standing with that faction
-- (FactionData.reaction, 1 Hated .. 8 Exalted: C_Reputation.GetFactionDataByID,
-- ReputationInfoDocumentation.lua in Forever's generated API docs). 10% from Honored on, nothing at
-- Friendly. Worked out from the game's own record (2026-12-08): 329 vendor prices the account's
-- characters paid (DaylightRecipesDB.vendors and books.vendors) against the client's BuyPrice
-- (ItemSparse, build 71309) are all the full price or 0.9 of it, never 0.95: Alliance characters,
-- who start Friendly with every Alliance capital (the client's Faction table: ReputationBase 3100
-- and up), pay the full price at Stormwind, Ironforge and Darnassus vendors; an Undercity character
-- paid the full price at Undercity vendors on 2026-11-15 and 0.9 of it on 2026-11-24. A part copper
-- rounds up (38 -> 35, 124 -> 112, 25 -> 23). Revered and Exalted are taken as 10% too: no price
-- paid at either is on record, and a Forever guide (games.gg, 2026-12-03) names 10% at Honored as
-- the only one known; a deeper cut would only make a price shown here higher than the one asked.
local DISCOUNT = { [6] = 0.10, [7] = 0.10, [8] = 0.10 }   -- Honored .. Exalted
Calc.DISCOUNT = DISCOUNT

local function Reaction(factionID)
	if type(factionID) ~= "number" or factionID <= 0 or not C_Reputation or not C_Reputation.GetFactionDataByID then return nil end
	local ok, data = pcall(C_Reputation.GetFactionDataByID, factionID)
	local r = ok and type(data) == "table" and data.reaction or nil
	local secret = rawget(_G, "issecretvalue")
	if secret and secret(r) then return nil end
	return type(r) == "number" and r or nil
end

local function Reputation(factionID)
	return DISCOUNT[Reaction(factionID) or 0] or 0
end

-- What `copper` (a full price: the data's) costs at that discount, as the game rounds it (a part
-- copper up).
local function Cut(copper, discount)
	if type(copper) ~= "number" or copper <= 0 or not discount or discount <= 0 then return copper end
	return math.ceil(copper * (1 - discount) - 1e-6)
end

-- The reputation faction of one of the data's NPCs (Data/NpcFactions.lua), or nil.
function Calc.NpcFaction(npc)
	local t = ns.NpcFactions
	return t and type(npc) == "number" and t[npc] or nil
end

-- What this character pays for a full price `copper` at NPC `npc` (a trainer's fee, a vendor's
-- pattern): the game's discount for its standing with the NPC's faction taken off. Second value:
-- true when a discount is in it.
function Calc.Paid(copper, npc)
	if type(copper) ~= "number" or copper <= 0 then return copper, false end
	local d = Reputation(Calc.NpcFaction(npc))
	if d <= 0 then return copper, false end
	return Cut(copper, d), true
end

-- The words for one of the data's price texts at NPC `npc`: "180 copper" as money, this character's
-- discount taken off; "180 Merchant's Favor" as the currency (the game's own name for it, once it
-- has one), never as money. Anything else as it is. nil for none.
local FAVOR = 3402      -- Merchant's Favor (the client's CurrencyTypes)
local CURRENCY_WORDS = { ["Merchant's Favor"] = FAVOR }
function Calc.CostText(text, npc)
	if type(text) ~= "string" then return nil end
	local copper = tonumber(text:match("^(%d+) copper$"))
	if copper then return Calc.Money((Calc.Paid(copper, npc))) end
	local n, what = text:match("^(%d+) (.+)$")
	-- (Another currency the data names, ns.CostCurrencies: Darkmoon Prize Ticket 515. Never money; its name the
	-- game's, through the same C_CurrencyInfo.GetCurrencyInfo read as the Favor's, else the data's English.)
	local id = what and (CURRENCY_WORDS[what] or (type(ns.CostCurrencies) == "table" and ns.CostCurrencies[what]) or nil)
	if type(id) == "number" then
		local name
		if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
			local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
			if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then name = info.name end
		end
		return L["%d %s"]:format(tonumber(n), name or (id == FAVOR and L["Merchant's Favor"] or what))
	end
	-- (A price in an item, the Desolace centaurs' Carved Centaur Totem: the game's name for it, from
	-- the item id Glowey's Recipes: Data keeps with the English name, ns.CostItems.)
	local item = what and ns.CostItems and ns.CostItems[what]
	if item then return L["%d %s"]:format(tonumber(n), ns.ItemNameOf and ns.ItemNameOf(item) or what) end
	return text
end

-- Your standing with a faction (1 Hated .. 8 Exalted), 0 when not known.
local function Standing(factionID)
	return Reaction(factionID) or 0
end
Calc.Standing = Standing

-- The game says your reputation changed on every point of it (each kill, each turn-in). Vendor
-- prices only move when the discount from a faction a vendor in the data goes by changes, and what
-- a recipe item asks only when a standing it asks for is reached (ns.PolestarRep), so those are
-- what is compared: true when one moved (or on the first ask), and
-- the answers must go.
local repFactions     -- { factionID, ... }: the vendors' factions (made once)
local gateFactions    -- { factionID, ... }: the factions recipe items ask a standing of
local repSeen         -- their discounts and standings as last compared
Calc.repVersion = 0   -- bumped when one moved: the route's guide (its fees) is made again
function Calc.RepMoved()
	if not repFactions then
		repFactions, gateFactions = {}, {}
		local seen = {}
		local function add(id)
			if type(id) == "number" and id > 0 and not seen[id] then
				seen[id] = true
				repFactions[#repFactions + 1] = id
			end
		end
		for _, sellers in pairs(ns.VendorSellers or {}) do
			for _, seller in ipairs(sellers) do add(Calc.SellerFaction(seller)) end
		end
		-- (Trainers' and pattern vendors' factions: their fees and prices move the same way.)
		for _, id in pairs(ns.NpcFactions or {}) do add(id) end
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
	if repSeen ~= nil then Calc.repVersion = Calc.repVersion + 1 end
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

-- The faction whose standing prices a vendor's goods: the NPC's own (Data/NpcFactions.lua, read
-- from the client's faction tables) first; ForeverRecipes' repFactionID only without it, and never
-- one the client gives no reputation (348 of its rows name such factions: Faction.ReputationIndex -1
-- for 31, 61, 108 and 893, build 1.60.1.71309): no standing, no discount.
Calc.NO_REPUTATION = { [31] = true, [61] = true, [108] = true, [893] = true }
function Calc.SellerFaction(seller)
	if type(seller) ~= "table" then return nil end
	local own = Calc.NpcFaction(seller.npc)
	if own then return own end
	local data = seller.repFactionID
	if Calc.NO_REPUTATION[data] then return nil end
	return data
end

-- One item from the cheapest vendor you can buy from: { unit, who, npc, lot }, or nil.
-- (lot: how many of it one purchase holds, the data's cheapest seller's. A vendor you've been to and
-- DaylightMogul keep a unit price alone, so the data's lot stands for them; 1 with none in the data.)
local function VendorOf(itemID)
	return Kept("vendor:" .. itemID, function()
		local _, bartering = Calc.Talents()
		local mine = ns.Faction()
		local best, who, npcID
		local lot = 1
		for _, seller in ipairs(ns.VendorSellers and ns.VendorSellers[itemID] or {}) do
			if seller.price and seller.price > 0 and SellerAllowed(seller, mine) then
				local stack = max(1, seller.stack or 1)
				local unit
				if seller.reported then
					unit = seller.price / stack   -- a price someone saw: discounts unknown, already in
				else
					unit = Cut(seller.price, Reputation(Calc.SellerFaction(seller))) * (1 - bartering) / stack
				end
				if not best or unit < best then
					local npc = ns.Npcs and ns.Npcs[seller.npc]
					best, who, npcID = unit, seller.name or (npc and npc[1]) or L["Vendor"], seller.npc
					lot = stack
				end
			end
		end
		local seen = Mogul(itemID, "vendorbuy")
		if seen and (not best or seen < best) then best, who, npcID = seen, L["Vendor"], nil end
		-- A vendor you've been to yourself (your discounts already in its price).
		local visited, name
		if ns.Store then visited, name = ns.Store.SeenVendor(itemID) end
		if visited and (not best or visited < best) then best, who, npcID = visited, name or L["Vendor"], nil end
		if best then return { unit = best, who = who, npc = npcID, lot = lot } end
	end)
end
-- Its unit price, the vendor's name and the data's NPC for it (for a map marker: Where.Npc; nil for one
-- you've been to or DaylightMogul's price, which name no NPC).
function Calc.Vendor(itemID)
	local v = VendorOf(itemID)
	if v then return v.unit, v.who, v.npc end
end
-- How many of it that vendor sells at a time: only whole lots can be bought (Shop.Offer).
function Calc.VendorLot(itemID)
	if not (ns.VendorSellers and ns.VendorSellers[itemID]) then return 1 end
	local v = VendorOf(itemID)
	return v and v.lot or 1
end

-- ---------------------------------------------------------------------------------------------
-- Vendor stock (routes research 2026-12-16, REPORT B1; owner answers 2, 2b and 7)
-- ---------------------------------------------------------------------------------------------
-- What players' own merchant windows showed (Data/EGLink.lua: Data from Efficient Games,
-- https://efficient.games, licensed under CC BY 4.0): ns.VendorStock[item][npc] = the most one visit
-- holds, ns.VendorUnlimited[item] = { npc... } seen without a limit, ns.VendorStockFloor[item] = the
-- smallest stock seen of an item every recorded seller limits. No restock time is known (none recorded),
-- so a plan counts ONE visit's stock; units past it are the Auction House's (or have no price).

local unlimitedAt = {}   -- [item] = { [npc] = true }, from ns.VendorUnlimited (the data never changes)
local function UnlimitedAt(itemID)
	local set = unlimitedAt[itemID]
	if set then return set end
	set = {}
	local list = ns.VendorUnlimited and ns.VendorUnlimited[itemID]
	for _, npc in ipairs(type(list) == "table" and list or {}) do set[npc] = true end
	unlimitedAt[itemID] = set
	return set
end

-- One seller's stock of an item: n (the most one visit holds), false (seen for sale without a limit) or
-- nil (nobody recorded it). Second answer true: n is a guess, the smallest stock seen of an item every
-- recorded seller limits, for a seller nobody recorded ("(Max Qty Unknown)", owner 2026-12-16).
function Calc.SellerStock(itemID, npc)
	local at = ns.VendorStock and ns.VendorStock[itemID]
	local n = type(at) == "table" and npc and at[npc]
	if type(n) == "number" and n > 0 then return n, false end
	if npc and UnlimitedAt(itemID)[npc] then return false, false end
	local least = ns.VendorStockFloor and ns.VendorStockFloor[itemID]
	if type(least) == "number" and least > 0 then return least, true end
	return nil, false
end

-- What one visit to the vendor Calc.Vendor names sells: n and whether n is a guess (above). nil while a
-- vendor this character can buy from has no limit, or has none recorded of an item not limited
-- everywhere (thread, flux, vials: unlimited, as before).
function Calc.VendorStock(itemID)
	if type(itemID) ~= "number" then return nil end
	if type(ns.VendorStock) ~= "table" and type(ns.VendorStockFloor) ~= "table" then return nil end
	local v = Kept("vstock:" .. itemID, function()
		local mine = ns.Faction and ns.Faction()
		local least, any
		for _, seller in ipairs(ns.VendorSellers and ns.VendorSellers[itemID] or {}) do
			if seller.price and seller.price > 0 and SellerAllowed(seller, mine) then
				local n = Calc.SellerStock(itemID, seller.npc)
				if type(n) ~= "number" then return nil end
				any = true
				if not least or n < least then least = n end
			end
		end
		if not any then return nil end
		local _, _, npc = Calc.Vendor(itemID)
		if npc then
			local n, guess = Calc.SellerStock(itemID, npc)
			if type(n) == "number" then return { n = n, guess = guess } end
		end
		-- (A price from a vendor visited, or DaylightMogul's: no NPC named. The least any of them holds.)
		return { n = least, guess = true }
	end)
	if v then return v.n, v.guess end
end

-- An item's price steps on the Auction House as last read, while they're fresh (Prices.Steps):
-- { at, list = { { q, p }, ... } cheapest first, full }, an empty list when none were for sale.
-- nil when not read lately, with Auction House prices off, or with DaylightMogul's prices in use
-- (it gives one price an item, no steps).
function Calc.Steps(itemID)
	if not ns.Get("useAH") or not ns.Prices or not ns.Prices.Steps then return nil end
	if ns.Prices.Mogul() then return nil end
	local e = ns.Prices.Steps(itemID)
	if e and type(e.at) == "number" then
		local untilAt = e.at + (tonumber(ns.Prices.FRESH) or 900)
		if not stepsUntil or untilAt < stepsUntil then stepsUntil = untilAt end
	end
	return e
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
-- is counted at the dearest step read (then not exact). A vendor with limited stock (Calc.VendorStock)
-- sells one visit's worth; the rest go up the Auction House's dearer steps (then the dearest read: not
-- exact). nil when the item has no price.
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
	local stock = vendor and Calc.VendorStock(itemID)
	if vendor and not (stock and rest > stock) then return floor(cost + rest * vendor + 0.5), true end
	if stock then
		-- (One visit's stock at the vendor's price, the rest past the cheap steps already taken.)
		local more, moreCovered, _, moreUsed = Calc.AHCost(itemID, rest - stock, nil, (skip or 0) + covered)
		cost = cost + stock * vendor + (more or 0)
		rest = rest - stock - (moreCovered or 0)
		if rest <= 0 then return floor(cost + 0.5), true end
		if moreUsed and moreUsed[#moreUsed] then used = moreUsed end
	end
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
	if ah and vendor and ah < vendor then
		local q = Calc.Listed(itemID)
		if q and q < THIN then ah = nil end
	end
	if ah and (not vendor or ah < vendor) then return ah, "ah" end
	if vendor then return vendor, "vendor", who end
end

-- ---------------------------------------------------------------------------------------------
-- Buying for a plan: what n cost, how sure that is, and how old its price
-- ---------------------------------------------------------------------------------------------
-- With fresh price steps the steps decide (Calc.BuyCost: exact; steps that don't cover n, the rest
-- priced at the dearest step read, are an Estimate: "stale"). Without them a vendor's price is
-- exact, and an Auction House price is an Estimate at Price Basis (Calc.Basis: the median, the
-- lowest posting or the 7-day average, no blend around it: owner decision D3, 2026-12-09).
-- A price over three days old ("old") or none at all costs nothing here: nil, and its grade says
-- which. A vendor wins over an Auction House price a little cheaper but nearly sold out (THIN).
-- copper|nil, exact, grade, how ("vendor" | "auction"), units (how many of the n are the Auction House's:
-- the ones under the vendor's price, and those past a vendor's limited stock; not for steer)
local function BuyEstimate(itemID, n, steer)
	n = max(0, n or 0)
	local vendor = Calc.Vendor(itemID)
	-- (A vendor with limited stock sells one visit's worth, Calc.VendorStock; past it the Auction House's
	-- price, or none. The solver steers by the unit past that stock: a few units can't carry a route.)
	local stock = vendor and Calc.VendorStock(itemID)
	if Calc.Steps(itemID) then
		if steer and stock then
			local past, exact = Calc.BuyCost(itemID, stock + 1)
			local upTo = Calc.BuyCost(itemID, stock)
			if not (past and upTo) then return nil, false, "none" end
			return past - upTo, exact, exact and "exact" or "stale", "auction"
		end
		local copper, exact = Calc.BuyCost(itemID, n)
		if not copper then return nil, false, "none" end
		local units = Calc.Split(itemID, n) or 0
		if stock then units = units + max(0, n - units - stock) end
		return copper, exact, exact and "exact" or "stale", units > 0 and "auction" or "vendor", units
	end
	local info = Calc.PriceInfo(itemID)
	local grade = info and info.price and info.grade or "none"
	local unit
	if info and info.price and (Calc.Usable(grade) or steer) then
		-- (At the basis only, D3: no number at it, no Auction House cost. The route's solver, which
		-- never shows an amount, may still steer by the price now.)
		unit = info.basis or (steer and info.price) or nil
		if unit and vendor and unit < vendor and info.listed and info.listed < THIN then unit = nil end
	end
	if unit and (not vendor or unit < vendor) then
		return floor(unit * n + 0.5), false, grade, "auction", n
	end
	if vendor and stock and (steer or n > stock) then
		-- (Past one visit's stock: the Auction House at the basis (the solver: the price now), else no
		-- price for the whole: never a part sum read as the whole.)
		local past = info and info.price and (Calc.Usable(grade) or steer) and (info.basis or (steer and info.price)) or nil
		if not past then return nil, false, grade end
		if steer then return floor(past * n + 0.5), false, grade, "auction" end
		return floor(stock * vendor + (n - stock) * past + 0.5), false, grade, "auction", n - stock
	end
	if vendor then return floor(vendor * n + 0.5), true, "exact", "vendor", 0 end
	return nil, false, grade
end

-- What n of an item cost bought for a plan (above): copper or nil (its price over three days old,
-- or none), whether that is exact, the grade, "vendor" | "auction" (any of them the Auction House's), and
-- how many of the n are (a caller buying in turns tells from it whether the added ones are).
function Calc.PlanCost(itemID, n)
	if type(itemID) ~= "number" then return nil, false, "none" end
	return BuyEstimate(itemID, n or 1)
end

-- One of an item bought, for the route's solver to steer by (never a shown amount): the price,
-- "vendor" | "auction", and its grade. Unlike Calc.PlanCost an "old" price still answers, with its
-- grade, so the solver can weigh it; nil only with no price at all.
function Calc.RoutePrice(itemID)
	if type(itemID) ~= "number" then return nil, nil, "none" end
	local copper, _, grade, how = BuyEstimate(itemID, 1, true)
	if not copper then return nil, nil, grade end
	return copper, how, grade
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
		outs[spell] = { s.outputItemID, (lo + hi) / 2, s.quantityMin }
		return s.outputItemID, (lo + hi) / 2
	end
	local data = ns.Recipes and ns.Recipes[spell]
	local out = data and data[4]
	if type(out) == "table" and out[1] then return out[1], out[2] or 1 end
end

-- itemID, the fewest one craft makes: for how many crafts a number of units takes, and what queued crafts are sure to
-- cover. (Calc.Output's count is the average, for costs and sales.) The game's least, else the data's count floored;
-- never under 1. nil as Output.
function Calc.Least(spell)
	local itemID = Calc.Output(spell)
	if not itemID then return nil end
	local least = outs[spell] and outs[spell][3]
	if not least then
		local data = ns.Recipes and ns.Recipes[spell]
		least = data and type(data[4]) == "table" and data[4][2]
	end
	return itemID, max(1, floor(tonumber(least) or 1))
end

-- One craft's materials, each costed as Calc.MakeOrBuy has it (the one cost: Calc.Worth's too):
-- { rows = { { itemID, count, unit, total, kind ("ah" | "vendor" | "make"), who (the vendor's
--   name), spell (what it's made with), grade, old (its price is over three days old), ah } },
--   total, complete, exact, grade, ah }
-- ah: an Auction House price is in the amount, of the item itself or of what it is made from: it is
-- called an estimate then, also right after Check Prices (exact says only how it was worked out).
-- A row with no price (or one over three days old) has no unit and no total, and the craft's
-- total is then incomplete: never a partial sum read as the whole.
function Calc.Cost(spell)
	return Kept("cost:" .. spell, function()
		local data = ns.Recipes and ns.Recipes[spell]
		local line = data and data[1] or (ns.state and ns.state.line)
		local out = { rows = {}, total = 0, complete = true, exact = true, grade = "exact", ah = false }
		for _, m in ipairs(Calc.Materials(spell)) do
			local c, exact, grade, _, how, ah = Calc.MakeOrBuy(m[1], m[2], 2, line)
			local row = { itemID = m[1], count = m[2], grade = grade }
			out.grade = Calc.Worse(out.grade, grade)
			if c then
				row.ah = ah == true
				out.ah = out.ah or row.ah
				row.total = floor(c + 0.5)
				row.unit = m[2] > 0 and c / m[2] or c
				if type(how) == "number" then
					row.kind, row.spell = "make", how
				elseif how == "vendor" then
					row.kind = "vendor"
					local _, who = Calc.Vendor(m[1])
					row.who = who
				else
					row.kind = "ah"
				end
				out.total = out.total + row.total
				out.exact = out.exact and exact
			else
				row.old = grade == "old"
				out.complete, out.exact = false, false
			end
			out.rows[#out.rows + 1] = row
		end
		return out
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Make or buy: the one cost of a material (Profit's and the recipe page's)
-- ---------------------------------------------------------------------------------------------
-- n of an item: the cheaper of buying them for a plan (Calc.PlanCost) and making them with a
-- recipe of the same profession this character knows, its materials costed the same way, `depth`
-- levels down (2 when not said). A recipe with a cooldown makes at most one craft (and none while
-- it cools): the rest is bought. Owned stock isn't free here: it could be sold instead.
-- (Moved from Profit's Profit.lua Unit/MakersOf, 2026-12-07: one decision for pricing and plan.)

local makersOf = {}     -- line -> itemID -> { spell, ... }: who makes it (the data never changes)
local function Makers(line)
	local m = makersOf[line]
	if m then return m end
	m = {}
	for spell, data in pairs(ns.Recipes or {}) do
		local o = data[1] == line and data[4]
		if type(o) == "table" and o[1] then
			local list = m[o[1]] or {}
			m[o[1]] = list
			list[#list + 1] = spell
		end
	end
	for _, list in pairs(m) do table.sort(list) end
	makersOf[line] = m
	return m
end

local function Knows(spell)
	if ns.AutomaticRecipes and ns.AutomaticRecipes[spell] then return true end
	local W = ns.Where
	local set = W and type(W.KnownSet) == "function" and W.KnownSet() or nil
	return type(set) == "table" and set[spell] and true or false
end

-- Whether a recipe has a cooldown, and whether it's ready now (API.lua's Cooldown / ReadyIn).
local function Cooling(spell, line)
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	local C = ns.Cooldowns
	local has = (meta and meta.cooldown) or (C and type(C.IsCooldownRecipe) == "function" and C.IsCooldownRecipe(spell))
	if not has then return false, true end
	local at = C and type(C.ReadyAt) == "function" and tonumber(C.ReadyAt(spell, line)) or 0
	return true, at <= time()
end

local function MakeOrBuy(itemID, n, depth, line, busy)
	local bc, bexact, bgrade, bhow = BuyEstimate(itemID, n)
	local best
	if bc then best = { bc, bexact, bgrade, {}, bhow or "vendor", bhow == "auction" } end
	if depth > 0 and line and not busy[itemID] then
		busy[itemID] = true
		for _, spell in ipairs(Makers(line)[itemID] or {}) do
			local cooldown, ready = Cooling(spell, line)
			-- (Never by a camping craft while the player ignores those: Ignore.lua.)
			if Knows(spell) and ready and not (ns.Ignore and ns.Ignore.Craft(spell)) then
				local _, each = Calc.Output(spell)
				each = (each and each > 0) and each or 1
				local crafts, rest = n / each, 0
				if cooldown and crafts > 1 then crafts, rest = 1, n - each end
				local total, exact, grade, ok, ah = 0, true, "exact", true, false
				for _, m in ipairs(Calc.Materials(spell)) do
					local r = MakeOrBuy(m[1], m[2] * crafts, depth - 1, line, busy)
					if not r[1] then
						ok = false
						break
					end
					total, exact, grade, ah = total + r[1], exact and r[2], Calc.Worse(grade, r[3]), ah or r[6]
				end
				if ok and rest > 0 then
					local rc, rexact, rgrade, rhow = BuyEstimate(itemID, rest)
					if rc then
						total, exact, grade, ah = total + rc, exact and rexact, Calc.Worse(grade, rgrade), ah or rhow == "auction"
					else
						ok = false
					end
				end
				if ok and (not best or total < best[1]) then best = { total, exact, grade, {}, spell, ah } end
			end
		end
		busy[itemID] = nil
	end
	if best then return best end
	return { nil, false, bgrade or "none", { itemID } }
end

-- copper|nil, exact, worst grade over the whole chain, unpriced ({ itemID, ... }: what has no
-- price, or one over three days old: the grade says which), how ("vendor" | "auction" | the
-- spell it's made with), ah (an Auction House price is anywhere in that chain).
-- line: the profession whose recipes may make it (the recipe's own).
function Calc.MakeOrBuy(itemID, n, depth, line)
	if type(itemID) ~= "number" then return nil, false, "none", {}, nil, false end
	n, depth = tonumber(n) or 1, tonumber(depth) or 2
	local v = Kept(("mob:%d:%s:%d:%s"):format(itemID, tostring(n), depth, tostring(line)), function()
		return MakeOrBuy(itemID, n, depth, line, {})
	end)
	local unpriced = {}
	for i, id in ipairs(v[4] or {}) do unpriced[i] = id end
	return v[1], v[2], v[3], unpriced, v[5], v[6] == true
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
-- client's ItemDisenchantLoot table, build 1.60.1.71309, the local export: green and blue 5-15,
-- 16-20, then every five to 60, then 61-99; purple 40-45, then every five to 60, then 61-99; each
-- band one loot table for its class and quality), so an item level it has no rule for takes the
-- nearest rule in its band. Outside every band (under 5, over 99) the client has no loot: never
-- disenchanted. A shirt or a tabard is never disenchanted.
-- Indexed once: class -> quality -> { { item level, profile }, ... }.
local DE_BANDS = { { 5, 15 }, { 16, 20 }, { 21, 25 }, { 26, 30 }, { 31, 35 }, { 36, 40 }, { 41, 45 }, { 46, 50 },
	{ 51, 55 }, { 56, 60 }, { 61, 99 } }
local DE_BANDS_EPIC = { { 40, 45 }, { 46, 50 }, { 51, 55 }, { 56, 60 }, { 61, 99 } }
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
Calc.DisenchantRule = function(...) return RuleLookup(...) end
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
	for _, b in ipairs(quality == 4 and DE_BANDS_EPIC or DE_BANDS) do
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
		-- (days: the fewest Price Days behind any material priced, nil with none priced: what
		-- Calc.DataNote says of the value, owner decision D2.)
		local out = { mats = {}, value = 0, complete = true }
		for _, row in ipairs(profile) do
			local each = row[2] * (row[3] + row[4]) / 2
			-- (Each one sold as an Auction House product is: at Price Basis, less the house's cut,
			-- Calc.Cut. No number at the basis: no price here, D3.)
			local unit = Calc.SaleUnit(row[1])
			local price = unit and Calc.AH(row[1]) or nil
			local m = { itemID = row[1], chance = row[2], lo = row[3], hi = row[4], each = each, price = price }
			if price then
				m.sale = unit * (1 - Calc.Cut())
				m.value = each * m.sale
				out.value = out.value + m.value
				local info = Calc.PriceInfo(row[1])
				m.days = info and info.days or 0
				out.days = out.days and min(out.days, m.days) or m.days
			else
				out.complete = false
			end
			out.mats[#out.mats + 1] = m
		end
		return out
	end)
end

-- The most recently seen lowest posting of an item across every price source Recipes reads:
-- copper, age (seconds), source ("steps" | "<reader id>" | "dui" | "own"), or nil. Only a price
-- whose age is known can be the latest: fresh price steps (Check Prices), the picked addon's
-- lowest buyout (its reader's lowKind) when it gives an age, and Daylight UI's or our own sighting
-- (Prices.Get, already the later of those two). TSM, Auctioneer and DaylightMogul keep no age, so
-- they never are. Never older than a usable price (Calc.Usable: 3 days).
-- For the Disenchant page only (owner decision 2026-12-15: "use the most up to date price
-- comparison unless its vendor price is the best"); every other cost and sale stays at Price Basis.
function Calc.Latest(itemID)
	if type(itemID) ~= "number" or not ns.Get("useAH") then return nil end
	local v = Kept("latest:" .. itemID, function()
		local best
		local function offer(copper, age, src)
			if type(copper) ~= "number" or copper <= 0 or type(age) ~= "number" then return end
			if age < 0 then age = 0 end
			if age > Calc.GRADES.stale then return end
			if not best or age < best[2] then best = { copper, age, src } end
		end
		local steps = Calc.Steps(itemID)
		local first = steps and steps.list and steps.list[1]
		if first and type(steps.at) == "number" then offer(first.p, Now() - steps.at, "steps") end
		if ns.Sources and ns.Sources.External() then
			local copper, age = ns.Sources.Get(itemID, true)
			local X = ns.Sources.External()
			offer(copper, age, X and X.id or "addon")
		end
		local P = ns.Prices
		if P and not P.Mogul() and type(P.Age) == "function" then
			local src = type(P.Source) == "function" and P.Source(itemID) or "own"
			offer(P.Get(itemID), P.Age(itemID), src)
		end
		-- (Kept as when it was seen, so its age keeps counting while the answer is cached.)
		if best then best[2] = Now() - best[2] end
		return best
	end)
	if not v then return nil end
	return v[1], math.max(0, Now() - v[2]), v[3]
end

-- Calc.Disenchant's answer with each material at its latest price (Calc.Latest), else at Price
-- Basis as there: the Disenchant page's value (owner decision 2026-12-15). Each material says
-- latest = true when its latest price is the one used; days (the D2 note) counts only the materials
-- still at the basis, nil when none are.
function Calc.DisenchantLatest(itemID)
	local base, why = Calc.Disenchant(itemID)
	if not base then return nil, why end
	return Kept("delatest:" .. itemID, function()
		local out = { mats = {}, value = 0, complete = true }
		for _, b in ipairs(base.mats) do
			local m = { itemID = b.itemID, chance = b.chance, lo = b.lo, hi = b.hi, each = b.each }
			local latest = Calc.Latest(b.itemID)
			if latest then
				m.price, m.latest = latest, true
				m.sale = latest * (1 - Calc.Cut())
				m.value = b.each * m.sale
			elseif b.value then
				m.price, m.sale, m.value, m.days = b.price, b.sale, b.value, b.days
				if type(m.days) == "number" then out.days = out.days and min(out.days, m.days) or m.days end
			end
			if m.value then out.value = out.value + m.value else out.complete = false end
			out.mats[#out.mats + 1] = m
		end
		return out
	end)
end

-- ---------------------------------------------------------------------------------------------
-- What one craft is worth, each way
-- ---------------------------------------------------------------------------------------------

-- (The client's AuctionHouse table, build 1.60.1.71309: ConsignmentRate 5 at the Alliance and Horde
-- houses. The neutral Blackwater houses, rows 7 and 116-125, take 15; the game names no house to
-- an addon, so the player says which they sell at: the Auction House Cut setting, "ahCut",
-- faction by default. Every sale value here, Glowey's Recipes: Profit's (API.AHCut, API.Worth)
-- and every "After the 5% Cut" label follow it.)
Calc.AH_CUT = 0.05
Calc.CUTS = { faction = 0.05, neutral = 0.15 }
function Calc.Cut()
	local key = ns.Get and ns.Get("ahCut")
	return Calc.CUTS[key] or Calc.AH_CUT
end
-- The cut as a whole percent (5 or 15), for the labels that say it.
function Calc.CutPercent() return floor(Calc.Cut() * 100 + 0.5) end

-- What one craft is worth each way, its materials costed by Calc.MakeOrBuy (two levels down, this
-- profession's recipes):
-- { itemID, count, bound, ah, vendor, de (Calc.Disenchant's), cost (one craft's materials, nil
--   while one has no price), costExact, costGrade, costAH (an Auction House price is in the cost),
--   unpriced = { itemID, ... },
--   routes = { { label, text, value, cost, profit, margin, exact, grade, info } } }
-- label is the English name the code compares ("Auction House"), text the one to show. The
-- Auction House's value: one at Price Basis (Calc.SaleUnit), times what a craft makes,
-- less the house's cut (Calc.Cut; no deposit: it's paid back on a sale); only from a price that may be shown
-- (Calc.Usable). profit and margin only with every material priced; a sale is never "exact".
function Calc.Worth(spell)
	local itemID, count = Calc.Output(spell)
	if not itemID then return nil end
	return Kept("worth:" .. spell, function()
		local name, _, _, _, sell, bind = ItemInfo(itemID)
		local data = ns.Recipes and ns.Recipes[spell]
		local line = data and data[1] or (ns.state and ns.state.line)
		local out = { itemID = itemID, count = count, bound = bind == 1, routes = {}, unpriced = {} }
		local total, exact, grade, complete = 0, true, "exact", true
		for _, m in ipairs(Calc.Materials(spell)) do
			local c, ex, g, missing, _, ah = Calc.MakeOrBuy(m[1], m[2], 2, line)
			grade = Calc.Worse(grade, g)
			if c then
				total, exact = total + c, exact and ex
				if ah then out.costAH = true end
			else
				complete, exact = false, false
				for _, id in ipairs(missing) do out.unpriced[#out.unpriced + 1] = id end
			end
		end
		if complete then out.cost = total end
		out.costExact, out.costGrade = complete and exact, grade
		local function route(label, text, value, rgrade, info)
			if not value then return end
			local r = { label = label, text = text, value = value, cost = out.cost, exact = false,
				grade = rgrade, info = info }
			if out.cost then
				r.profit = value - out.cost
				r.margin = out.cost > 0 and r.profit / out.cost or nil
			end
			out.routes[#out.routes + 1] = r
		end
		if not out.bound then
			local info = Calc.PriceInfo(itemID)
			-- (At the basis only, D3: no number at it, no Auction House way.)
			if info and info.price and info.basis and Calc.Usable(info.grade) then
				local each = info.basis
				out.ah = info.price * count
				route("Auction House", L["Auction House"], floor(each * count * (1 - Calc.Cut()) + 0.5), info.grade, info)
			end
		end
		if name and type(sell) == "number" and sell > 0 then
			out.vendor = sell * count
			route("Vendor", L["Vendor"], out.vendor, "exact")
		end
		local de = Calc.Disenchant(itemID)
		if de then
			out.de = de
			-- (Only with every thing it gives priced: a part sum is no value, Disenchant.lua's
			-- ValueText refuses one too.)
			if de.complete and de.value > 0 then
				local g = "exact"
				for _, m in ipairs(de.mats) do
					local info = m.price and Calc.PriceInfo(m.itemID)
					if info then g = Calc.Worse(g, info.grade) end
				end
				route("Disenchant", L["Disenchant"], floor(de.value * count + 0.5), g)
			end
		end
		return out
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Profit floors: what a craft must clear before Recipes or Profit calls it profit
-- ---------------------------------------------------------------------------------------------
-- Recipes settings (Options > Glowey's Recipes > Profit Floors, and Profit's pickers row). The list,
-- its defaults and choices are Floors.lua's (one list: Core.lua's options and DEFAULTS read it too);
-- a saved value that isn't one of the choices reads as the default.
Calc.FLOORS = ns.FLOORS or {}
local floorBy = {}
for _, f in ipairs(Calc.FLOORS) do floorBy[f.key], floorBy[f.field] = f, f end

local function FloorValue(f)
	local v = tonumber(ns.Get(f.key))
	for _, c in ipairs(f.choices) do
		if v == c then return v end
	end
	return f.default
end

-- { margin (0.20 = 20%), craft (copper per craft), plan (copper per plan), days (of the last 14) }
function Calc.Floors()
	local out = {}
	for _, f in ipairs(Calc.FLOORS) do out[f.field] = FloorValue(f) end
	return out
end

-- Sets one floor from a player's click (Profit's pickers row): key is the setting's key or its
-- field ("margin"), value one of its choices. true when saved.
function Calc.SetFloor(key, value)
	local f = floorBy[key]
	value = tonumber(value)
	if not f or not value then return false end
	local ok = false
	for _, c in ipairs(f.choices) do
		if c == value then ok = true end
	end
	if not ok or type(ns.Set) ~= "function" then return false end
	local saved = ns.Set(f.key, value)
	Calc.Forget()
	return saved ~= false
end

-- Whether a craft is worth it one way (label: "Auction House" when not said, "Vendor",
-- "Disenchant"): ok, fails ({ "price" | "age" | "days" | "listed" | "margin" | "craft", ... }),
-- and { profit, margin, confidence = "sure" | "likely", exact (costs), days, need }.
--   every way: every material priced and none older than three days; margin and per craft at
--     least the floors
--   Auction House: what it makes priced now (exact, fresh or stale), seen on at least the floor's
--     days of the last 14, and not none listed
--   Disenchant: each thing it gives, the same as the Auction House's product
-- days: the fewest Price Days behind the sale (the product's, or the fewest of what disenchanting
-- gives; nil for a vendor), need: Price Days' floor. A page says so when days < need (Calc.DataNote).
-- "sure": costs exact (fresh price steps or vendors) and, sold at the Auction House, 5 of 14 days
-- and a price at most a day old; "likely" otherwise.
local function DaysOK(info, need)
	return info and (info.days or 0) >= need
end
function Calc.WorthIt(spell, label)
	label = label or "Auction House"
	local w = type(spell) == "number" and Calc.Worth(spell) or nil
	local route
	for _, r in ipairs(w and w.routes or {}) do
		if r.label == label then route = r end
	end
	if not route then
		-- (No Auction House way because its price is over three days old: said as such.)
		local info = w and label == "Auction House" and not w.bound and Calc.PriceInfo(w.itemID)
		return false, { info and info.grade == "old" and "age" or "price" }, {}
	end
	local floors = Calc.Floors()
	local fails = {}
	local function fail(why)
		for _, f in ipairs(fails) do if f == why then return end end
		fails[#fails + 1] = why
	end
	if not route.profit then
		fail(Calc.Usable(w.costGrade) and "price" or (w.costGrade == "old" and "age" or "price"))
	elseif not Calc.Usable(w.costGrade) then
		fail("age")
	end
	local sure = w.costExact == true
	local days
	if label == "Auction House" then
		local info = route.info
		days = info and info.days or 0
		if not DaysOK(info, floors.days) then fail("days") end
		if not (info and Calc.Usable(info.grade)) then fail("age") end
		if info and type(info.listed) == "number" and info.listed < 1 then fail("listed") end
		sure = sure and info ~= nil and (info.days14 or info.days or 0) >= 5 and info.age ~= nil and info.age <= DAY
	elseif label == "Disenchant" then
		for _, m in ipairs(w.de and w.de.mats or {}) do
			local info = Calc.PriceInfo(m.itemID)
			if not (info and info.price) then
				fail("price")
				days = 0
			else
				days = min(days or info.days or 0, info.days or 0)
				if not DaysOK(info, floors.days) then fail("days") end
				if not Calc.Usable(info.grade) then fail("age") end
				if type(info.listed) == "number" and info.listed < 1 then fail("listed") end
			end
		end
		sure = false
	end
	if route.profit then
		if not route.margin or route.margin < floors.margin then fail("margin") end
		if route.profit < floors.craft then fail("craft") end
	end
	return #fails == 0, fails, { profit = route.profit, margin = route.margin,
		confidence = sure and "sure" or "likely", exact = w.costExact == true, days = days, need = floors.days,
		ah = label ~= "Vendor" or w.costAH == true }
end

-- The plain note a price verdict, floor or sale line carries when too few days back it (owner
-- decision D2): "No Price History" with none, "Price Days: 2 of 14" under Price Days' floor; nil
-- when enough do (or days isn't known: a vendor's price). window: the days counted over (Calc.
-- BasisWindow's, the current basis' when not said: PriceInfo's days count the same window).
function Calc.DataNote(days, need, window)
	if type(days) ~= "number" then return nil end
	need = tonumber(need) or NeedDays()
	if days >= need then return nil end
	window = tonumber(window) or Calc.BasisWindow()
	-- ("No Price History" only over the whole history kept: under the 7-Day Average, none in the
	-- last 7 days may sit beside a 14-day median, so it says "Price Days: 0 of 7".)
	if days <= 0 and window >= Calc.MEDIAN_DAYS then return L["No Price History"] end
	return L["Price Days: %d of %d"]:format(math.max(0, days), window)
end

-- What a page says of one way a craft sells (the recipe page, the list's summary, the pane): nil
-- when it can't be said (no such way, a material unpriced), else
-- { word, amount (copper, never negative; nil under the floors), ink, estimate, fails, note, ah (an
-- Auction House price is in the sale or in the costs: every way but a vendor's sale of vendor goods) }:
--   passes the floors   "Profit per Craft"     the profit     GOOD
--   loses               "Loss per Craft"       the loss       BAD
--   between             "Under Profit Floors"  no amount      OFF
-- (So no tiny profit is ever drawn, and a loss is never a "0" or a "-".)
-- note: Calc.DataNote's words when too few Price Days back the sale (a loss or "Under Profit
-- Floors" may only say that history is short, not that the market is bad).
function Calc.Verdict(spell, label)
	local ok, fails, v = Calc.WorthIt(spell, label)
	if not v.profit then return nil end
	local note = Calc.DataNote(v.days, v.need)
	if v.profit < 0 then
		return { word = L["Loss per Craft"], amount = -v.profit, ink = "BAD", fails = fails, note = note, ah = v.ah }
	end
	if ok then
		return { word = L["Profit per Craft"], amount = v.profit, ink = "GOOD", estimate = v.confidence ~= "sure",
			fails = fails, ah = v.ah }
	end
	return { word = L["Under Profit Floors"], ink = "OFF", fails = fails, note = note, ah = v.ah }
end

-- ---------------------------------------------------------------------------------------------
-- Price Basis: its words, and how many items it covers (the warning when one is picked)
-- ---------------------------------------------------------------------------------------------

-- The choice's words (options row, Profit's picker; each fits a dropdown), and the longer word a
-- tooltip says it with.
function Calc.BasisLabel(key)
	if key == "lowest" then return L["Lowest Posting"] end
	if key == "average" then return L["7-Day Average"] end
	return L["Median"]
end
function Calc.BasisWord(key)
	if key == "lowest" then return L["Lowest Posting"] end
	if key == "average" then return L["7-Day Average"] end
	return L["Median (14 Days)"]
end

-- The items a coverage count is over: the open profession's products and materials (an item with
-- no price at all only until the house has been read, CoverStep), else every item recipes use or
-- make that has any price. CoverStep leaves out what never needs an Auction
-- House price (AuctionHouseOnly below).
local function CoverageIDs()
	local line = ns.state and ns.state.line
	local seen, ids = {}, {}
	local function add(id)
		if type(id) == "number" and not seen[id] then
			seen[id] = true
			ids[#ids + 1] = id
		end
	end
	if line then
		for _, data in pairs(ns.Recipes or {}) do
			if type(data) == "table" and data[1] == line then
				local mats, out = data[3], data[4]
				if type(mats) == "table" then
					for i = 1, #mats - 1, 2 do add(mats[i]) end
				end
				if type(out) == "table" then add(out[1]) end
			end
		end
		return ids, line, false
	end
	local wanted = ns.Prices and type(ns.Prices.Wanted) == "function" and ns.Prices.Wanted() or {}
	for id in pairs(wanted) do add(id) end
	return ids, nil, true
end

-- A bounded sliced job, COVER_PER_FRAME items a frame, that ends when its list is done (no ticker):
-- its OnUpdate is set only while it runs.
local COVER_PER_FRAME = 200
local cover = { list = nil, head = 1, out = nil, fns = {} }
local lastCover
local coverWorker = CreateFrame("Frame")
coverWorker:Hide()

local function CoverKey(line)
	return Calc.BasisKey() .. ":" .. NeedDays() .. ":" .. tostring(line) .. ":" .. Calc.version
end

-- Whether an item's price is the Auction House's to give: not one a vendor sells (its cost is the
-- vendor's, Calc.Vendor: thread, flux, vials, spices) and not one that binds when picked up or made
-- (bind type 1: it never reaches the Auction House). A scan can never price either, so neither is
-- counted as short or as having no price.
-- nil: not known yet (the game hasn't loaded the item: its bind type isn't there), so not counted
-- either way rather than told to scan for an item no scan may ever price (ItemInfo asks the game
-- to load it).
local function AuctionHouseOnly(itemID)
	if Calc.Vendor(itemID) then return false end
	local name, _, _, _, _, bind = ItemInfo(itemID)
	if not name then return nil end
	return bind ~= 1
end
Calc._AuctionHouseOnly = AuctionHouseOnly

local function CoverStep(self)
	local list, out = cover.list, cover.out
	if not list then
		self:SetScript("OnUpdate", nil)
		return self:Hide()
	end
	local stop = min(#list, cover.head + COVER_PER_FRAME - 1)
	for i = cover.head, stop do
		local id = list[i]
		-- (Never priced at all: counted only until the house has been read (Prices.HouseRead). After
		-- a full read an item with no price isn't posted: no scan clears it, so it isn't said.)
		local priced = AuctionHouseOnly(id) == true
			and ((not cover.pricedOnly and not cover.read) or Calc.PriceInfo(id) ~= nil)
		if priced then
			out.total = out.total + 1
			local copper, _, short = Calc.Basis(id)
			if not copper then
				out.none = out.none + 1
			elseif short then
				out.short = out.short + 1
			end
		end
	end
	cover.head = stop + 1
	if cover.head <= #list then return end
	cover.list = nil
	self:SetScript("OnUpdate", nil)
	self:Hide()
	lastCover = out
	local fns = cover.fns
	cover.fns = {}
	for _, fn in ipairs(fns) do
		local ok, err = pcall(fn, out)
		if not ok then geterrorhandler()(err) end
	end
end

-- Counts how many items Price Basis covers, over the open profession (else every priced item
-- recipes use or make): done(result) once counted, result = { basis, total, short (the other one
-- stood in), none (no price at all), noLow (the picked addon's name when Lowest Posting found it
-- has no lowest buyout), key }. A count already under way for the same basis and prices is joined,
-- not started again. false when Auction House prices are off.
function Calc.BasisCoverage(done)
	if not ns.Get("useAH") then return false end
	local ids, line, pricedOnly = CoverageIDs()
	local key = CoverKey(line)
	if type(done) == "function" then cover.fns[#cover.fns + 1] = done end
	if cover.list and cover.out and cover.out.key == key then return true end
	local basis = Calc.BasisKey()
	local noLow
	if basis == "lowest" and ns.Sources and type(ns.Sources.HasLow) == "function" then
		local X = ns.Sources.External()
		if X and not ns.Sources.HasLow() then noLow = X.name end
	end
	local P = ns.Prices
	cover.list, cover.head, cover.pricedOnly = ids, 1, pricedOnly
	cover.read = P and type(P.HouseRead) == "function" and P.HouseRead() or false
	cover.out = { basis = basis, total = 0, short = 0, none = 0, noLow = noLow, key = key, need = NeedDays() }
	coverWorker:SetScript("OnUpdate", CoverStep)
	coverWorker:Show()
	return true
end

-- The last count, while it still holds (the same basis, Price Days, profession and prices), else nil.
function Calc.Coverage()
	if not lastCover then return nil end
	local line = ns.state and ns.state.line
	if lastCover.key ~= CoverKey(line) then return nil end
	return lastCover
end

-- A count's words: the chat lines said when Price Basis is picked (nothing when all is covered).
function Calc.CoverageLines(r)
	local out = {}
	if type(r) ~= "table" then return out end
	local word = ns.Gold and ns.Gold(Calc.BasisLabel(r.basis)) or Calc.BasisLabel(r.basis)
	if r.short > 0 then
		if r.basis == "lowest" then
			out[#out + 1] = L["%s: %d of %d items have no price from the last 3 days; they use %s."]
				:format(word, r.short, r.total, Calc.BasisLabel("median"))
		else
			out[#out + 1] = L["%s: %d of %d items lack %d days of prices; they use %s."]
				:format(word, r.short, r.total, r.need or NeedDays(), Calc.BasisLabel("lowest"))
		end
	end
	if r.none > 0 then
		out[#out + 1] = ns.Plural(r.none, "%d item has no price. Scan the Auction House.", "%d items have no price. Scan the Auction House.")
			:format(r.none)
	end
	if r.noLow then
		-- (Daylight UI named only while its prices are read: never when it isn't installed or its
		-- Auction House part is off, ns.standalone included.)
		local P = ns.Prices
		local dui = P and type(P.Daylight) == "function" and P.Daylight() == true
		out[#out + 1] = (dui and L["%s has no lowest posting: Glowey's Recipes and Daylight UI prices used."]
			or L["%s has no lowest posting: Glowey's Recipes prices used."]):format(r.noLow)
	end
	return out
end

-- The auction duration the player posts for: the game's sell frame keeps its pick in the CVar
-- auctionHouseDurationDropdown, 1-3 = AUCTION_DURATION_ONE/TWO/THREE (2, 8, 24 hours on this client:
-- Blizzard_AuctionHouseSellFrame.lua:166-189, forever source). A player who never changed it gets
-- the CVar's default, whatever the game registered (Wow.exe holds it; the Lua source shows none),
-- the same index the sell frame opens on: read, never assumed. Only when the game gives no usable
-- index (no CVar call, nothing set and no default) is it 3, the 24 hours. index, and the game's own
-- words for it ("24 Hours"), or nil.
function Calc.Duration()
	local get = type(_G.C_CVar) == "table" and _G.C_CVar.GetCVar or _G.GetCVar
	local index
	if type(get) == "function" then
		local ok, v = pcall(get, "auctionHouseDurationDropdown")
		index = ok and tonumber(v) or nil
	end
	if index ~= 1 and index ~= 2 and index ~= 3 then index = 3 end
	local words = _G[({ "AUCTION_DURATION_ONE", "AUCTION_DURATION_TWO", "AUCTION_DURATION_THREE" })[index]]
	return index, type(words) == "string" and words or nil
end

-- The deposit of one listing of an item at the Auction House for the player's own duration
-- (Calc.Duration), copper, or nil when the game doesn't say (C_AuctionHouse.CalculateCommodityDeposit,
-- AuctionHouseDocumentation; it may answer only at the Auction House). Never part of a sale or the
-- floors: paid back on a sale.
function Calc.Deposit(itemID, quantity)
	local AH = _G.C_AuctionHouse
	local fn = type(AH) == "table" and AH.CalculateCommodityDeposit
	if type(fn) ~= "function" or type(itemID) ~= "number" then return nil end
	local ok, copper = pcall(fn, itemID, (Calc.Duration()), tonumber(quantity) or 1)
	if ok and type(copper) == "number" and copper >= 0 then return copper end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Money text
-- ---------------------------------------------------------------------------------------------

-- (GloweyLib's Text.Money: Daylight UI's coins, else the game's. A loss shows as 0, as always here.)
function Calc.Money(copper)
	return ns.Text.Money(copper)
end
