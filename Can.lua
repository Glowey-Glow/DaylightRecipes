-- Whether this character can get a material, and how (routes research 2026-12-16, REPORT B2/B4/B9,
-- DESIGN 3.3; owner answer 6): the one place that says yes or no to gathering, fishing and making,
-- from the setting AND the profession known now AND its skill. Every no says why, in the page's words
-- (Can.Reason: "Needs Herbalism 70").
--
--   Can.Gather(item, skills)            a herb, ore or skin: Gather It Yourself on, its line known, the
--                                       skill at least the lowest a node or creature of it asks
--   Can.Fish(item, skills, fishing)     a fish: the plan fishes (ctx.fishing), Fishing known, a water
--                                       whose catch it is asks no more than the skill
--   Can.Make(item, skills, line)        another profession of the character's makes it: the recipe
--                                       known, or its learn skill reached (the route's own line: known)
--   Can.Get(guide, item, skills, fishing, gather, alts)
--                                       Gather It Yourself's whole answer (below); Buy mode: yes. alts (or nil):
--                                       what another character gets, how "alt" with its guid, name, kind, spell
--   Can.Need(item, line)                the lowest skill gathering it asks of that line; nil: unknown. For Fishing also
--                                       the skill that is enough for sure (for the alts)
--   Can.BuyInstead(item)                the character's answer for a material it can't gather: true
--                                       (Buy Instead), false (Keep) or nil (not asked yet)
--   Can.PartBuy(item)                   the character's answer for a Still to Make part: true (Buy
--                                       Instead), false (Make) or nil (not asked yet); SetPartBuy,
--                                       PartBuyCount, ResetPartBuy beside it
--
-- An answer: { ok, how = "gather"|"fish"|"make"|"vendor"|"buy"|"loot"|"alt", why = "setting"|"noskill"|
-- "rank"|"blocked"|"camp"|"none", line, need }. `skills`: line -> rank (the solve's ctx.skills, the game's
-- list now: Character.lua); nil reads Character.lua.
--
--   Can.Stock(item)                     how many one visit to its vendor sells (Calc.VendorStock: EG Link's
--                                       limited stock), and whether that is a guess ("(Max Qty Unknown)");
--                                       nil: no limit (DESIGN 5.2, owner answers 2, 2b, 7)
local _, ns = ...
local L = ns.L

local Can = {}
ns.Can = Can

local LINE_NAME = { [182] = "Herbalism", [186] = "Mining", [393] = "Skinning", [356] = "Fishing" }

local needs = {}      -- [item] = { [line] = lowest skill asked } (the gathering data's; it never changes)
local answers = {}    -- [line][item] = Can.Gather's / Can.Fish's answer, while the character's list is the same
local answersFor      -- the Character.version they were made for
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return answers, answersFor end, function(a, b) answers, answersFor = a, b end,
		function() return {} end)
end

function Can.Forget()
	for k in pairs(answers) do answers[k] = nil end
	answersFor = nil
end

local function Ch() return rawget(ns, "Character") end

local function Version()
	local C = Ch()
	if not C then return 0 end
	C.Lines()   -- (read again when forgotten: the version follows the game's list)
	return C.version
end

local function Rank(line, skills)
	if skills then return skills[line] end
	local C = Ch()
	return C and (C.Rank(line)) or nil
end

local function Setting(key)
	return ns.Get and ns.Get(key) == true
end

-- The lowest skill a source of `item` asks, by line (nil: the gathering data isn't loaded or has no
-- source of it; then the line alone answers, as before 2026-12-16).
local function Needs(item)
	local n = needs[item]
	if n then return n end
	local G = ns.Gathering
	local list = G and G.Sources and G.Sources(item)
	if not list then return nil end
	n = {}
	for _, src in ipairs(list) do
		local line, need = G.Need(src)
		if line then
			need = tonumber(need) or 1
			if not n[line] or need < n[line] then n[line] = need end
		end
	end
	needs[item] = n
	return n
end

-- The lowest skill gathering `item` asks of `line` (Herbalism, Mining, Skinning, Fishing), or nil: not known (no
-- gathering data, no source of it by that line, or none whose skill the data says). For the alts (AltSources.lua),
-- where an unknown skill is neither yes nor no. (Needs, above, takes one without a number as 1.)
-- Second, for Fishing: the skill that is enough whatever the game asks (G.FishSure), or nil. A fish a pool gives has no
-- first answer: what Forever asks of a pool isn't known.
local FISHING = 356
local lowest = {}     -- [item] = { [line] = skill, sure = the second answer } (the gathering data's; it never changes)
function Can.Need(item, line)
	local n = lowest[item]
	if not n then
		local G = ns.Gathering
		local list = G and G.Sources and G.Sources(item)
		if not list then return nil end
		n = {}
		for _, src in ipairs(list) do
			local l, need = G.Need(src)
			need = tonumber(need)
			if l and need and (not n[l] or need < n[l]) then n[l] = need end
		end
		local pool
		if G.FishSure then n.sure, pool = G.FishSure(item) end
		if pool then n[FISHING] = nil end
		lowest[item] = n
	end
	return n[line], line == FISHING and n.sure or nil
end

-- Gathering or fishing `item` by skill, without the setting. The player's blacklist (G.Blocked, its own cache, forgotten
-- when the blacklist or the gathering data change) is asked every time; Can is never told of those changes. The
-- character's own answer (`skills` nil) is kept per line and item while the list is the same (Character.version);
-- one for an explicit `skills` table (a solve's snapshot, PlainCtx's limited one) is worked out each time, and never
-- read from nor kept in the character's answers.
local function BySkill(item, line, skills)
	local need = Needs(item)
	need = need and need[line] or nil
	local G = ns.Gathering
	if G and G.Blocked and G.Blocked(item) then return { ok = false, why = "blocked", line = line, need = need } end
	local kept
	if skills == nil then
		local v = Version()
		if answersFor ~= v then Can.Forget() answersFor = v end
		kept = answers[line]
		if not kept then kept = {} answers[line] = kept end
		if kept[item] then return kept[item] end
	end
	local rank = Rank(line, skills)
	local a
	if not rank then
		a = { ok = false, why = "noskill", line = line, need = need }
	elseif need and rank < need then
		a = { ok = false, why = "rank", line = line, need = need }
	else
		a = { ok = true, how = line == 356 and "fish" or "gather", line = line, need = need }
	end
	if kept then kept[item] = a end
	return a
end

local function Kind(item)
	local RD = ns.RouteData
	local kind = RD and RD.Gather and RD.Gather(item)
	return kind, kind and RD.KIND_LINE and RD.KIND_LINE[kind] or nil
end

function Can.Gather(item, skills)
	local kind, line = Kind(item)
	if not kind then return { ok = false, why = "none" } end
	if not line then return { ok = true, how = "loot" } end
	if line == 356 then return Can.Fish(item, skills, true) end
	if not Setting("routeGather") then
		local a = BySkill(item, line, skills)
		return { ok = false, why = "setting", line = line, need = a.need }
	end
	return BySkill(item, line, skills)
end

-- `fishing`: whether the plan fishes (RoutePlan's ctx.fishing: Fishing known, and on Cooking the
-- Fishing Route answered Yes).
function Can.Fish(item, skills, fishing)
	local a = BySkill(item, 356, skills)
	if a.ok and not fishing then return { ok = false, why = "setting", line = 356, need = a.need } end
	return a
end

-- A maker recipe of `item` in a line the character has: known, or its learn skill reached. A maker of
-- the route's own line (`own`) counts while the line is had: the solve plans when it is made.
-- `lines`: the guide's craftedBy, read (the line had) when the data names no maker recipe.
function Can.Make(item, skills, own, lines)
	local RD, R = ns.RouteData, ns.Recipes
	local makers = RD and RD.Makers and RD.Makers(item)
	if not (makers and makers[1]) then
		for _, line in ipairs(lines or {}) do
			if Rank(line, skills) then return { ok = true, how = "make", line = line } end
		end
		return { ok = false, why = "noskill", line = lines and lines[1] or nil }
	end
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	local best
	for _, spell in ipairs(makers or {}) do
		local data = R and R[spell]
		local line = data and data[1]
		local rank = line and Rank(line, skills)
		if rank then
			if line == own then return { ok = true, how = "make", line = line } end
			local learn = type(data[2]) == "table" and tonumber(data[2][1]) or 1
			local known = c and type(c.known) == "table" and type(c.known[line]) == "table" and c.known[line][spell]
			if known or rank >= learn then return { ok = true, how = "make", line = line } end
			-- (`best` can be a maker of a line not had, "noskill", with no need to compare.)
			if not best or not best.need or learn < best.need then best = { ok = false, why = "rank", line = line, need = learn } end
		elseif line and not best then
			best = { ok = false, why = "noskill", line = line }
		end
	end
	return best or { ok = false, why = "none" }
end

function Can.BuyInstead(item)
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	local t = c and c.buyInstead
	if type(t) ~= "table" then return nil end
	local v = t[item]
	if v == true or v == false then return v end
	return nil
end

-- Saved on the character (chars[guid].buyInstead[item]): true Buy Instead, false Keep.
function Can.SetBuyInstead(item, on)
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if not (c and item) then return end
	if type(c.buyInstead) ~= "table" then c.buyInstead = {} end
	c.buyInstead[item] = on == true
	if ns.Route and ns.Route.Forget then ns.Route.Forget("buyInstead") end
	if ns.Changed then ns.Changed() end
end

-- How many Buy Instead / Keep answers the character has saved.
function Can.BuyInsteadCount()
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	local n = 0
	for _, v in pairs(c and type(c.buyInstead) == "table" and c.buyInstead or {}) do
		if v == true or v == false then n = n + 1 end
	end
	return n
end

-- Every answer forgotten (the route switches' Reset Buy Instead Answers, phase 7): the route asks again.
function Can.ResetBuyInstead()
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if not (c and type(c.buyInstead) == "table" and next(c.buyInstead)) then return false end
	c.buyInstead = nil
	if ns.Route and ns.Route.Forget then ns.Route.Forget("buyInstead") end
	if ns.Changed then ns.Changed() end
	return true
end

-- MAKE OR BUY (owner, 2026-12-18: "let the player choose"): under Gather It Yourself a Still to Make part
-- (RoutePlan's plan.toMake) that costs less bought than what making it still buys gets Buy Instead /
-- Make on the route page. Saved on the character (chars[guid].partBuy[item]): true Buy Instead (the route
-- buys it: RoutePlan's GatherPrice, how "bought"), false Make (made, no note), nil not asked yet (made,
-- with the note). Apart from buyInstead (a raw material the character can't gather): another question.
local function PartTable()
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	return c, c and type(c.partBuy) == "table" and c.partBuy or nil
end

function Can.PartBuy(item)
	local _, t = PartTable()
	local v = t and t[item]
	if v == true or v == false then return v end
	return nil
end

function Can.SetPartBuy(item, on)
	local c = PartTable()
	if not (c and item) then return end
	if type(c.partBuy) ~= "table" then c.partBuy = {} end
	c.partBuy[item] = on == true
	if ns.Route and ns.Route.Forget then ns.Route.Forget("partBuy") end
	if ns.Changed then ns.Changed() end
end

function Can.PartBuyCount()
	local _, t = PartTable()
	local n = 0
	for _, v in pairs(t or {}) do
		if v == true or v == false then n = n + 1 end
	end
	return n
end

function Can.ResetPartBuy()
	local c, t = PartTable()
	if not (t and next(t)) then return false end
	c.partBuy = nil
	if ns.Route and ns.Route.Forget then ns.Route.Forget("partBuy") end
	if ns.Changed then ns.Changed() end
	return true
end

-- How many one visit to the vendor Calc.Vendor names sells: n, and true when n is a guess (a seller
-- nobody recorded, of an item every recorded seller limits: the smallest stock seen elsewhere). nil: no
-- limit (a seller of this character's side has none, or none is known).
function Can.Stock(item)
	local Calc = ns.Calc
	if not (Calc and Calc.VendorStock) then return nil end
	return Calc.VendorStock(item)
end

-- Gather It Yourself's answer for a material (RouteSourcing.CanGet's, which wraps it):
-- 1. a herb, ore, skin or fish: gathered (Can.Gather / Can.Fish), else made by a profession had, else
--    bought when the character answered Buy Instead; else no, with the gathering's reason. A vendor
--    selling it is no way round the skill (B2: a vendor's raw fish under Gather It Yourself without
--    Fishing);
-- 2. anything else: a vendor's (with Can.Stock's limit when every seller has one: one visit's worth, the
--    rest bought), else made by a profession had (Can.Make),
--    else loot anyone gets (cloth, meat, drops); never what only a camp station makes while camping
--    crafts are ignored, nor what the player blacklisted.
-- Buy mode (`gather` false): yes, the Auction House's.
local function Own(guide, item, skills, fishing, gather)
	if gather == false then return { ok = true, how = "ah" } end
	local info = guide and guide.items and guide.items[item]
	local kind, line = Kind(item)
	local own = guide and guide.line
	if kind and line then
		local a
		if line == 356 then a = Can.Fish(item, skills, fishing) else a = BySkill(item, line, skills) end
		-- (Gatherable and a vendor's with no limit too: bought, as before. A vendor's in limited stock
		-- (Earthroot, raw fish: EG Link, REPORT B1) is gathered; the Fishing Route catches a fish.)
		if a.ok and line ~= 356 and info and info.unlimited then return { ok = true, how = "vendor", line = line } end
		if a.ok then return a end
		if info and info.craftedBy then
			local m = Can.Make(item, skills, own, info.craftedBy)
			if m.ok then return m end
		end
		if Can.BuyInstead(item) == true then return { ok = true, how = "buy", line = line, need = a.need } end
		return a
	end
	if info and info.unlimited then return { ok = true, how = "vendor" } end
	if info and info.stock then return { ok = true, how = "vendor", limit = Can.Stock(item) or info.stock } end
	if kind then return { ok = true, how = "loot" } end
	local m = info and info.craftedBy and Can.Make(item, skills, own, info.craftedBy)
	if m and m.ok then return m end
	local G = ns.Gathering
	if info and info.campOnly then return { ok = false, why = "camp" } end
	if G and G.Blocked and G.Blocked(item) then return { ok = false, why = "blocked" } end
	return m or { ok = true, how = "loot" }
end

-- `alts` (Plan With Alts: AltSources.Route's { [item] = entry }, or nil): asked only after this character's own no,
-- so what it gets itself, or answered Buy Instead for, stays its own. Never for what the player blacklisted, nor
-- what only a camp station makes.
function Can.Get(guide, item, skills, fishing, gather, alts)
	local a = Own(guide, item, skills, fishing, gather)
	local e = not a.ok and alts and alts[item]
	if not e or a.why == "blocked" or a.why == "camp" then return a end
	return { ok = true, how = "alt", guid = e.guid, name = e.name, kind = e.kind, line = e.line, spell = e.spell }
end

-- The page's words for a no: "Needs Herbalism 70" (nil for a no the page doesn't explain).
function Can.Reason(a)
	if not a or a.ok or not a.line then return nil end
	if a.why ~= "noskill" and a.why ~= "rank" then return nil end
	local Tips = rawget(ns, "Tips")
	local name = Tips and Tips.LineName and Tips.LineName(a.line) or L[LINE_NAME[a.line] or ""] or tostring(a.line)
	if a.need then return L["Needs %s %d"]:format(name, a.need) end
	return L["Needs %s"]:format(name)
end
