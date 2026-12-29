-- Which of the account's other characters can get a material, and how far one can assist with a route
-- (CLAUDE_TEAM/ALTS_BUILD_PLAN.md section 3; ALTS_DESIGN.md 0a, 0b). Reads what Store.lua saved of them: no events, no
-- writes, no route solved. The tables handed out are shared: not to be written to.
--
--   AltSources.For(item)      {} or, best first, one entry an alt and profession: { guid, name, line, kind = "gather"|"make",
--                             skill, max (nil: never read), need (nil: unknown), can = true|false|nil, why = nil|"rank"|
--                             "recipe"|"unread"|"unknown", spell (made: the recipe), at (when the skill was read),
--                             cooldown = true|nil (made: the recipe has one of days; one without goes first), readyAt (when
--                             it ends, time(), past or to come; nil: not known) }
--                             can nil: not known, never yes or no. An alt known not to have the profession has no entry.
--   AltSources.Route(guide, stamp)       { [item] = For's entry }, key: what a route may leave to alts (Plan With Alts), or
--                             nil, nil. Kept a line while the stamp, the data and the alts are the same.
--   AltSources.Assist(plan)   {} or, best first, one entry an alt and profession the route's remaining steps ask something
--                             of: { guid, name, line, skill, max, at, state = "all"|"part"|"none"|"unread"|"unknown",
--                             through (the last step before `stop`; 0 unless "all" or "part"), count (steps in all),
--                             stop (the first step it can't or isn't known to do), need (skill `stop` asks; nil: unknown,
--                             or a recipe), why (For's, of `stop`), item, spell (what `stop` asks), also (later steps it
--                             can do) }
--   AltSources.Zone(guid, item)          G.ZoneFor's answer for that character; fish only where its Fishing is enough for sure
--   AltSources.Able(guid, item)          can, need, line, why (For's) of gathering it, for any character of Store.Alts() or this
--                             one. Without the profession: false, need, line, "rank", as Check. Nothing known: nil, nil, nil, "unknown".
--   AltSources.Check(guid, items, kind)  ok = { { item, want } }, refused = { { item, want, why, need, line, skill } }.
--                             Any character of Store.Alts() or this one. kind "gather": by gathering only; another word: by
--                             making only; nil: either. An item's `spell`: made by that recipe only.
local _, ns = ...
if not ns.ok then return end

local AltSources = {}
ns.AltSources = AltSources

local MINING = 186          -- gathers ore and smelts it: saved as both
local FISHING = 356
local SKINNING, SKIN_SURE = 393, 100   -- NeedOf
local EMPTY = {}            -- (the one answer for none)

-- ---------------------------------------------------------------------------------------------
-- The index: the alts, and each item's answers, until Store.version or the data changes
-- ---------------------------------------------------------------------------------------------

local index

local function Table(v) return type(v) == "table" and v or nil end

local function Index()
	local S = ns.Store
	local version = S and S.version
	local camp = ns.Ignore and ns.Ignore.CampOff and ns.Ignore.CampOff() or false
	if index and index.version == version and index.loot == ns.GatherLoot and index.nodes == ns.GatherNodes
		and index.recipes == ns.Recipes and index.camp == camp then return index end
	index = { version = version, loot = ns.GatherLoot, nodes = ns.GatherNodes, recipes = ns.Recipes, camp = camp,
		list = {}, by = {}, makers = {}, answers = {} }
	for guid, c in pairs(S and S.Alts and S.Alts() or EMPTY) do
		local alt = { guid = guid, c = c }
		index.list[#index.list + 1], index.by[guid] = alt, alt
		-- (Something to gather with, or never read: only then is the gathering data asked for, and loaded.)
		if not Table(c.gather) or next(c.gather) then index.gathers = true end
	end
	table.sort(index.list, function(a, b) return a.guid < b.guid end)
	return index
end

-- Another character, or this one (its record as it is now: never kept here, as its skills don't raise Store.version).
local function Who(guid)
	local alt = guid and Index().by[guid]
	if alt then return alt end
	local S = ns.Store
	if guid and type(UnitGUID) == "function" and guid == UnitGUID("player") and S and S.Char then
		local c = S.Char()
		return c and { guid = guid, c = c } or nil
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- What an item asks
-- ---------------------------------------------------------------------------------------------

-- Binds when picked up (GetItemInfo's bindType 1): never sent, so nobody else's to get. (Not known yet: false.)
local function Bound(item)
	local info = C_Item and C_Item.GetItemInfo
	if not info then return false end
	local ok, bind = pcall(function() return (select(14, info(item))) end)
	return ok and bind == 1
end

-- The gathering profession an item takes, as the route has it, or nil. (Blacklisted: none. RouteData asks every time.)
local function GatherLine(item)
	local G, RD = ns.Gathering, ns.RouteData
	if not (G and G.Farmable and RD and RD.Gather and RD.KIND_LINE) or not G.Farmable(item) then return nil end
	local kind = RD.Gather(item)
	return kind and RD.KIND_LINE[kind] or nil
end

local function LearnAt(spell)
	local data = ns.Recipes and ns.Recipes[spell]
	return data and Table(data[2]) and tonumber(data[2][1]) or nil
end

-- The recipes that make an item, by profession: { [line] = { spell, ... } } (the lowest spell first).
local function MakersOf(item)
	local kept = Index().makers
	if kept[item] then return kept[item] end
	local out, RD, I = {}, ns.RouteData, ns.Ignore
	for _, spell in ipairs(RD and RD.Makers and RD.Makers(item) or EMPTY) do
		local data = ns.Recipes and ns.Recipes[spell]
		local line = data and data[1]
		if line and not (I and I.Craft and I.Craft(spell)) then
			out[line] = out[line] or {}
			table.insert(out[line], spell)
		end
	end
	kept[item] = out
	return out
end

-- The same with one recipe only (none when it doesn't make the item, or is blacklisted).
local function MakerOf(item, spell)
	for line, spells in pairs(MakersOf(item)) do
		for _, s in ipairs(spells) do
			if s == spell then return { [line] = { spell } } end
		end
	end
	return EMPTY
end

-- ---------------------------------------------------------------------------------------------
-- What a character can do of it
-- ---------------------------------------------------------------------------------------------

-- Its saved gathering skill of a line: the record, or nil; true second: never read, so not known.
local function GatherSkill(c, line)
	local g = Table(c.gather)
	local p = g and Table(g[line])
	-- (Mining has recipes too: saved with those since before gathering skills were.)
	if not g and line == MINING then p = Table(c.prof) and Table(c.prof[line]) end
	if p and type(p.skill) == "number" then return p end
	return nil, not g or p ~= nil
end

local function Entry(alt, line, kind, p)
	return { guid = alt.guid, name = alt.c.name or "?", line = line, kind = kind, skill = p and p.skill, max = p and p.max, at = p and p.at }
end

-- The skill an item's gathering asks of a line, or nil: not known. Second: nil, or the skill that is enough whatever it asks.
-- (Skinning creatures up to level 20: no source proves what the game asks below that, so only Skinning 100, the most any of
-- the rules gives, is a yes. From level 21 it is five times the level. DDS-01's ruling, CLAUDE_TEAM/ALTS_WAVE1.md.)
-- (Fishing: only a zone's level + 95 is a yes. What a pool asks isn't known, and in open water fish get away below that:
-- Can.Need, and DDS-01's ruling, CLAUDE_TEAM/ALTS_FIXES_20261226.md.)
local function NeedOf(item, line)
	local need, enough
	if ns.Can and ns.Can.Need then need, enough = ns.Can.Need(item, line) end
	if line == SKINNING and need and need <= SKIN_SURE then return nil, SKIN_SURE end
	return need, enough
end

local function ByGathering(alt, item, line)
	local p, unread = GatherSkill(alt.c, line)
	if not p and not unread then return nil end
	local e, need, enough = Entry(alt, line, "gather", p), NeedOf(item, line)
	e.need = need
	if unread then
		e.why = "unread"
	elseif enough and p.skill >= enough then
		e.can = true
	elseif not e.need or (line == FISHING and p.skill >= e.need) then
		-- (Fishing between the lowest and enough: the lowest isn't what it needs, so it isn't said.)
		e.need, e.why = nil, "unknown"
	elseif p.skill >= e.need then
		e.can = true
	else
		e.can, e.why = false, "rank"
	end
	return e
end

-- Whether a recipe has a cooldown of days (Cooldowns.lua).
local function Cools(spell)
	local C = ns.Cooldowns
	return C and C.IsCooldownRecipe and C.IsCooldownRecipe(spell) and true or false
end

-- When a character's cooldown of a recipe ends, as saved when it was last on (time()), or nil: none saved, or no
-- cooldown is that long.
local function ReadyAt(c, spell)
	local v = Table(c.cooldowns) and c.cooldowns[spell]
	local at = tonumber(type(v) == "table" and v.at or v)
	local most = ns.Cooldowns and ns.Cooldowns.MAX
	if not at or at <= 0 or (most and at - time() > most) then return nil end
	return at
end

-- (Skill alone isn't enough: the recipe has to be on its read list.)
local function ByMaking(alt, line, spells)
	local c = alt.c
	local p = Table(c.prof) and Table(c.prof[line]) or line == MINING and GatherSkill(c, line) or nil
	if not p then return nil end
	local e = Entry(alt, line, "make", p)
	local known = Table(c.known) and Table(c.known[line])
	-- (Of those it knows: the lowest spell without a cooldown, else the lowest.)
	local knows, cools
	for _, spell in ipairs(spells) do
		if known and known[spell] then
			local waits = Cools(spell)
			if not knows or not waits then knows, cools = spell, waits end
			if not waits then break end
		end
	end
	if knows then
		e.can, e.need, e.spell = true, LearnAt(knows), knows
		if cools then e.cooldown, e.readyAt = true, ReadyAt(c, knows) end
		return e
	end
	for _, spell in ipairs(spells) do
		local need = LearnAt(spell)
		if not e.spell or (need and (not e.need or need < e.need)) then e.spell, e.need = spell, need end
	end
	if known then e.can, e.why = false, "recipe" else e.why = "unread" end
	return e
end

-- Yes, then not known, then no.
local function Rank(can)
	if can then return 1 end
	return can == nil and 2 or 3
end

-- One character's entries for an item: one a profession, the better of gathering and making it (spell: by that recipe only).
local function Entries(alt, item, kind, spell)
	local out, at = {}, {}
	local function Put(e)
		if not e then return end
		local i = at[e.line]
		if not i then
			out[#out + 1] = e
			at[e.line] = #out
		elseif Rank(e.can) < Rank(out[i].can) then
			out[i] = e
		end
	end
	if kind == nil or kind == "gather" then
		local line = GatherLine(item)
		if line then Put(ByGathering(alt, item, line)) end
	end
	if kind ~= "gather" then
		for line, spells in pairs(spell and MakerOf(item, spell) or MakersOf(item)) do Put(ByMaking(alt, line, spells)) end
	end
	return out
end

-- Best first: what it can do, the highest skill, the latest read, the GUID.
local function Better(a, b)
	local ra, rb = Rank(a.can), Rank(b.can)
	if ra ~= rb then return ra < rb end
	if (a.skill or -1) ~= (b.skill or -1) then return (a.skill or -1) > (b.skill or -1) end
	if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
	if a.guid ~= b.guid then return a.guid < b.guid end
	return a.line < b.line
end

function AltSources.For(item)
	local now = Index()
	if type(item) ~= "number" or not now.list[1] or Bound(item) then return EMPTY end
	-- (The blacklist can change what is gathered without Store.version: asked every time.)
	local line = now.gathers and GatherLine(item) or false
	local kept = now.answers[item]
	if kept and kept.line == line then return kept.list end
	local list = {}
	for _, alt in ipairs(now.list) do
		for _, e in ipairs(Entries(alt, item, not now.gathers and "make" or nil)) do list[#list + 1] = e end
	end
	table.sort(list, Better)
	-- (Loading the gathering data just now makes a new index: kept in the one it belongs to.)
	Index().answers[item] = { line = line, list = list }
	return list
end

-- ---------------------------------------------------------------------------------------------
-- A route's steps
-- ---------------------------------------------------------------------------------------------

-- The items a step still has to get: not held, not made on the way, not from disenchanting or a vendor. By item id.
local function Wanted(st)
	local all, out = Table(st.all) or EMPTY, {}
	for item, need in pairs(all.need or EMPTY) do
		local src = all.src and all.src[item] or EMPTY
		local n = need - (all.have and all.have[item] or 0) - (all.make and all.make[item] or 0) - (src.dust or 0) - (src.vendor or 0)
		if n > 0 then out[#out + 1] = item end
	end
	table.sort(out)
	return out
end

-- What each alt and profession makes of one step: { [key] = the entry that decides it, with the highest skill asked }.
local function Verdicts(st)
	local out = {}
	for _, item in ipairs(Wanted(st)) do
		for _, e in ipairs(AltSources.For(item)) do
			local key = e.guid .. ":" .. e.line
			local v = out[key]
			if not v or Rank(e.can) > Rank(v.e.can) then
				out[key] = { e = e, item = item, need = e.need }
			elseif e.why == "rank" and v.e.why == "rank" and e.need > v.need then
				v.e, v.item, v.need = e, item, e.need
			end
		end
	end
	return out
end

local STATES = { all = 1, part = 2, none = 3, unknown = 4, unread = 5 }

function AltSources.Assist(plan)
	if type(plan) ~= "table" or type(plan.steps) ~= "table" or not Index().list[1] then return EMPTY end
	local by, out, count = {}, {}, 0
	for _, st in ipairs(plan.steps) do
		-- (Numbered as RoutePage.StepPlaces does: every step with a recipe, the passed ones too.)
		if st.spell then
			count = count + 1
			for key, v in pairs((st.to or 0) > (plan.skill or 0) and Verdicts(st) or EMPTY) do
				local a, e = by[key], v.e
				if not a then
					a = { guid = e.guid, name = e.name, line = e.line, skill = e.skill, max = e.max, at = e.at, through = 0, also = {} }
					by[key] = a
					out[#out + 1] = a
				end
				if e.can and a.stop then
					a.also[#a.also + 1] = count
				elseif e.can then
					a.state = "part"
				elseif not a.stop then
					a.stop, a.why, a.item, a.spell = count, e.why, v.item, e.spell
					if e.why ~= "recipe" then a.need = v.need end
				end
			end
		end
	end
	for _, a in ipairs(out) do
		a.count = count
		if not a.stop then
			a.state, a.through = "all", count
		elseif a.state == "part" then
			a.through = a.stop - 1
		else
			a.state = (a.why == "unread" or a.why == "unknown") and a.why or "none"
		end
	end
	table.sort(out, function(a, b)
		if a.state ~= b.state then return STATES[a.state] < STATES[b.state] end
		if a.through ~= b.through then return a.through > b.through end
		return Better(a, b)
	end)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- A list for one character
-- ---------------------------------------------------------------------------------------------

function AltSources.Zone(guid, item)
	local G, alt = ns.Gathering, Who(guid)
	if not (alt and G and G.ZoneFor) then return nil end
	local skills = {}
	for _, line in ipairs(G.LINES or EMPTY) do
		local p = GatherSkill(alt.c, line)
		skills[line] = p and p.skill or nil
	end
	return G.ZoneFor(item, { level = alt.c.level, faction = alt.c.faction, skills = skills, sure = true })
end

-- ---------------------------------------------------------------------------------------------
-- Plan With Alts: what a route may leave to them
-- ---------------------------------------------------------------------------------------------

local WAIT_KEY, WAIT = "DaylightRecipes.alts", 10     -- (GloweyLib Items' owner; the seconds an item's data is waited for)
local asked, waits = {}, {}      -- items whose data was asked for this session (once each); those still to come
local came, last = false, nil    -- whether any brought data; when the last one was asked for (GetTime())

-- The last answer is in: the routes are worked out again, once, when any brought data.
local function Settled()
	if next(waits) or not came then return end
	came = false
	if ns.Route and ns.Route.Forget then ns.Route.Forget("items") end
	if ns.ChangedSoon and ns.ShowingPlan and ns.ShowingPlan() then ns.ChangedSoon() end
end

local function Arrived(item, ok)
	waits[item] = nil
	if ok then came = true end
	Settled()
end

-- (What never answers is let go, so the others' answers count.)
local function LetGo()
	if not next(waits) then return end
	ns.Items.Drop(WAIT_KEY)
	for item in pairs(waits) do waits[item] = nil end
	Settled()
end

local function Ask(item)
	local I = ns.Items
	if asked[item] or not (I and I.Want and I.Waiting) then return end
	asked[item] = true
	if I.Want(item, WAIT_KEY, Arrived) or not I.Waiting(item, WAIT_KEY) then return end
	waits[item] = true
	if C_Timer and C_Timer.After and GetTime then
		-- (One timer for all asked in a frame; only the last frame's does anything.)
		local now = GetTime()
		if last == now then return end
		last = now
		C_Timer.After(WAIT, function() if last == now then LetGo() end end)
	end
end

-- Whether an item can be mailed, by its bind type; nil: its data isn't loaded.
local function Mailable(item)
	local info = C_Item and C_Item.GetItemInfo
	if not info then return nil end
	local ok, bind = pcall(function() return (select(14, info(item))) end)
	local secret = rawget(_G, "issecretvalue")
	if not ok or (secret and secret(bind)) or type(bind) ~= "number" then return nil end
	return bind ~= 1
end

-- The first alt sure to get it: by gathering, in a zone its level suits; by a recipe it knows, without a cooldown.
-- (No fish: what is caught isn't planned for another character.)
local function Sure(item)
	for _, e in ipairs(AltSources.For(item)) do
		if e.can ~= true then return nil end      -- (For has those that can first)
		if e.kind == "make" then
			if e.spell and not e.cooldown then return e end
		elseif e.line ~= FISHING then
			local z = AltSources.Zone(e.guid, item)
			if z and z.state == "fine" then return e end
		end
	end
	return nil
end

local routes = {}     -- [line] = { guide, stamp, loot, nodes, recipes, alts, sources, key }
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return routes end, function(a) routes = a end, function(was) return was and was[1] or {} end)
end

function AltSources.Route(guide, stamp)
	if type(guide) ~= "table" or not Table(guide.items) then return nil, nil end
	local alts = #Index().list
	if alts == 0 then return nil, nil end
	local r = routes[guide.line or 0]
	if r and r.guide == guide and r.stamp == stamp and r.loot == ns.GatherLoot and r.nodes == ns.GatherNodes
		and r.recipes == ns.Recipes and r.alts == alts then return r.sources, r.key end
	local G, items, sources, parts = ns.Gathering, {}, nil, {}
	for item in pairs(guide.items) do items[#items + 1] = item end
	table.sort(items)
	for _, item in ipairs(items) do
		local e = not (G and G.Blocked and G.Blocked(item)) and Sure(item) or nil
		local sent = e and Mailable(item)
		if sent then
			sources = sources or {}
			sources[item] = e
			parts[#parts + 1] = table.concat({ item, e.guid, e.kind, e.spell }, ":")
		elseif e and sent == nil then
			Ask(item)
		end
	end
	local key = sources and "a" .. table.concat(parts, ",") or nil
	-- (The gathering data may have been loaded by the questions above: kept with what is there now.)
	routes[guide.line or 0] = { guide = guide, stamp = stamp, loot = ns.GatherLoot, nodes = ns.GatherNodes, recipes = ns.Recipes,
		alts = alts, sources = sources, key = key }
	return sources, key
end

function AltSources.Able(guid, item)
	local alt = Who(guid)
	local line = alt and GatherLine(item) or nil
	if not line then return nil, nil, nil, "unknown" end
	local e = ByGathering(alt, item, line)
	if e then return e.can, e.need, line, e.why end
	return false, (NeedOf(item, line)), line, "rank"
end

function AltSources.Check(guid, items, kind)
	local ok, refused, alt = {}, {}, Who(guid)
	for _, it in ipairs(items or EMPTY) do
		local best
		local bound = Bound(it.item)
		for _, e in ipairs(alt and not bound and Entries(alt, it.item, kind, it.spell) or EMPTY) do
			if not best or Better(e, best) then best = e end
		end
		if best and best.can then
			ok[#ok + 1] = { item = it.item, want = it.want }
		elseif best then
			refused[#refused + 1] = { item = it.item, want = it.want, why = best.why, need = best.need, line = best.line, skill = best.skill }
		else
			-- (It hasn't the profession: what gathering it asks. Bound, or nothing known gets it: unknown.)
			local line = alt and not bound and (kind == nil or kind == "gather") and GatherLine(it.item) or nil
			refused[#refused + 1] = { item = it.item, want = it.want, why = line and "rank" or "unknown", line = line,
				need = line and (NeedOf(it.item, line)) or nil }
		end
	end
	return ok, refused
end
