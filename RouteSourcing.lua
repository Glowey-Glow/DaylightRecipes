-- What the route may use: items Forever hasn't shown yet (a recipe whose product or pattern is
-- undiscovered is out), limited patterns a vendor showed sold out (out for the game day), the
-- specializations the character holds, and the filter one solve uses (RouteData.Allowed, plus the
-- reach of the player's gathering under Gather It Yourself).
-- Ported from Professionally Lost's Engine/Sourcing.lua and Core/Init.lua (ItemState) by PinnoWasHere,
-- used with its author's permission. Changes: sold-out memory lasts the game day (saved per
-- character, chars[guid].route[line].soldOut), not the session; no polling: item answers come through
-- GloweyLib's Items (its events only while something waits), one bounded timer settles answers that
-- never come, and a merchant is read once when its window opens.
local _, ns = ...
if not ns.ok then return end

local RS = {}
ns.RouteSourcing = RS

-- ---------------------------------------------------------------------------------------------
-- Items Forever hasn't shown yet
-- ---------------------------------------------------------------------------------------------
-- WoW Forever hides an item until a player discovers it: until then C_Item.GetItemInfo stays nil.
-- A discovered item the client hasn't loaded looks the same, so such an item is asked for, and reads
-- "undiscovered" only once the answer comes back empty or none comes within ANSWER_WAIT seconds.
-- Verdicts last the session; a change tells the route (Route.Forget).

RS.ANSWER_WAIT = 10
local SLACK = 0.05

local state = {}       -- item -> "known" | "asked" | "undiscovered"
local deadline = {}    -- asked item -> when its wait runs out
local sweep            -- the one timer that settles them
local WAITER = "DaylightRecipes.route"   -- (GloweyLib Items' owner key for the route's waits)

local function Changed()
	if ns.Route and ns.Route.Forget then ns.Route.Forget("items") end
end

local function Describes(id)
	if ns.ItemNames and ns.ItemNames[id] then return true end
	if C_Item and C_Item.GetItemInfo then
		local ok, name = pcall(C_Item.GetItemInfo, id)
		return ok and name ~= nil
	end
	return GetItemInfo ~= nil and GetItemInfo(id) ~= nil
end

local function Set(id, s)
	deadline[id] = nil
	if state[id] == s then return end
	state[id] = s
	Changed()
end

-- Each asked item whose wait ran out is undiscovered; then the timer waits for the next one, or
-- stops when none is left (a bounded run: it ends once every item has its answer).
local function Settle()
	sweep = nil
	local now, due, nextDue = GetTime(), {}, nil
	for id, at in pairs(deadline) do
		if at <= now + SLACK then
			due[#due + 1] = id
		elseif not nextDue or at < nextDue then
			nextDue = at
		end
	end
	for _, id in ipairs(due) do
		if state[id] == "asked" then Set(id, "undiscovered") end
		deadline[id] = nil
		if ns.Items and ns.Items.Drop then pcall(ns.Items.Drop, WAITER, id) end
	end
	if nextDue then sweep = C_Timer.NewTimer(nextDue - now, Settle) end
end

-- An item's answer came (GloweyLib Items: its events are heard only while something waits).
local function Answered(id, success)
	local s = id and state[id]
	if not s or s == "known" then return end
	if Describes(id) then
		Set(id, "known")
	elseif success == false and s == "asked" then
		Set(id, "undiscovered")
	end
end

-- "known", "asked" (waiting on the server) or "undiscovered". The first call for an item the client
-- can't describe asks the server for it, through GloweyLib's ns.Items.Want (no listener of our own).
function RS.ItemState(id)
	if not id then return "known" end
	local s = state[id]
	if s then return s end
	if Describes(id) then
		state[id] = "known"
		return "known"
	end
	state[id] = "asked"
	deadline[id] = GetTime() + RS.ANSWER_WAIT
	local Items = ns.Items
	if Items and Items.Want then
		local ok, there = pcall(Items.Want, id, WAITER, Answered)
		if ok and there then
			state[id], deadline[id] = "known", nil
			return "known"
		end
	elseif C_Item and C_Item.RequestLoadItemDataByID then
		pcall(C_Item.RequestLoadItemDataByID, id)
	end
	-- (An item the server never answers for: settled by the one bounded timer.)
	if not sweep and C_Timer and C_Timer.NewTimer then sweep = C_Timer.NewTimer(RS.ANSWER_WAIT, Settle) end
	return "asked"
end

-- Every verdict forgotten (tests).
function RS.ForgetItems()
	wipe(state)
	wipe(deadline)
	if sweep then sweep:Cancel() end
	sweep = nil
	if ns.Items and ns.Items.Drop then pcall(ns.Items.Drop, WAITER) end
end

-- ---------------------------------------------------------------------------------------------
-- Sold out (limited patterns), for the game day
-- ---------------------------------------------------------------------------------------------

-- The game day, by the server's clock (UTC date).
function RS.Day()
	local clock = rawget(_G, "GetServerTime")
	local t = clock and clock() or time()
	local fmt = rawget(_G, "date") or os.date
	return fmt("!%Y-%m-%d", t)
end

-- What a vendor seen this session had left of a pattern: [pattern][npc] = count.
local stock = {}
function RS.Stock(pattern, npc)
	local t = pattern and stock[pattern]
	return t and t[npc] or nil
end

-- The route's saved table for a profession: chars[guid].route[line] (made on a write).
function RS.Saved(line, make)
	local St = ns.Store
	local all
	if St and St.Slot then
		local ok, t = pcall(St.Slot, "route")
		all = ok and t or nil
	elseif St and St.Char then
		local c = St.Char()
		if c then
			if make and type(c.route) ~= "table" then c.route = {} end
			all = c.route
		end
	end
	if type(all) ~= "table" then return nil end
	if make and type(all[line]) ~= "table" then all[line] = {} end
	return type(all[line]) == "table" and all[line] or nil
end

-- Spells of `line` whose limited pattern a vendor showed sold out today: a set.
function RS.SoldOut(line)
	local t = RS.Saved(line)
	local out = {}
	if not (t and type(t.soldOut) == "table") then return out end
	local today = RS.Day()
	for spell, day in pairs(t.soldOut) do
		if day == today then out[spell] = true end
	end
	return out
end

-- A vendor lists the pattern again (in stock, or with no limit): its mark goes.
function RS.ClearSoldOut(line, spell)
	local t = RS.Saved(line)
	if t and type(t.soldOut) == "table" and t.soldOut[spell] then
		t.soldOut[spell] = nil
		return true
	end
	return false
end

function RS.MarkSoldOut(line, spell)
	local t = RS.Saved(line, true)
	if not t then return end
	t.soldOut = type(t.soldOut) == "table" and t.soldOut or {}
	local today = RS.Day()
	-- (Yesterday's marks go: the vendor has restocked.)
	for s, day in pairs(t.soldOut) do
		if day ~= today then t.soldOut[s] = nil end
	end
	t.soldOut[spell] = today
end

-- The NPC id of the merchant open now, from its GUID ("Creature-0-...-<npc>-...").
local function MerchantNpc()
	local guid = UnitGUID and UnitGUID("npc")
	local secret = rawget(_G, "issecretvalue")
	if type(guid) ~= "string" or (secret and secret(guid)) then return nil end
	local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(npc)
end

-- The merchant's shelf: item -> what it has left (a number, or false: no limit), the slot count,
-- and whether a slot's item id hadn't loaded yet (PL's VendorWatch: then nothing is marked sold
-- out, as a pattern not seen might be in that slot). A slot whose id hasn't loaded is read from its
-- link (GetMerchantItemLink), as PL did.
local function Shelf()
	local out, unsure = {}, false
	local n = GetMerchantNumItems and GetMerchantNumItems() or 0
	for i = 1, n do
		local id = GetMerchantItemID and GetMerchantItemID(i)
		if not id and GetMerchantItemLink then
			local link = GetMerchantItemLink(i)
			id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
		end
		if id then
			local left
			if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
				local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
				if ok and type(info) == "table" then left = info.numAvailable end
			elseif GetMerchantItemInfo then
				left = select(5, GetMerchantItemInfo(i))
			end
			-- (numAvailable -1: no limit. In stock either way.)
			out[id] = (type(left) == "number" and left >= 0) and left or false
		else
			unsure = true
		end
	end
	return out, n, unsure
end

-- A merchant opened: every limited pattern of a route's line this vendor sells by the data. One it
-- lists with none left, or doesn't list at all (every slot read), is sold out today; one it lists in
-- stock or with no limit is not, and an earlier mark for it goes. One read, no watching.
function RS.ReadMerchant()
	local npc = MerchantNpc()
	if not npc or not ns.RouteData or not ns.VendorLimited then return false end
	local shelf, n, unsure = Shelf()
	if n == 0 then return false end
	local changed = false
	local function Each(pattern, fn)
		for spell, data in pairs(ns.Recipes or {}) do
			if data[5] == pattern then
				if fn(data[1], spell) ~= false then changed = true end
			end
		end
	end
	for pattern, by in pairs(ns.VendorLimited) do
		if type(by) == "table" and by[npc] then
			local left = shelf[pattern]
			if left == 0 or (left == nil and not unsure) then
				stock[pattern] = stock[pattern] or {}
				stock[pattern][npc] = 0
				Each(pattern, function(line, spell) RS.MarkSoldOut(line, spell) end)
			elseif left ~= nil then
				stock[pattern] = stock[pattern] or {}
				stock[pattern][npc] = left == false and by[npc] or left
				Each(pattern, function(line, spell) return RS.ClearSoldOut(line, spell) end)
			end
		end
	end
	if changed then Changed() end
	return changed
end

-- ---------------------------------------------------------------------------------------------
-- Specializations held
-- ---------------------------------------------------------------------------------------------

function RS.Holds(spell)
	if not spell then return false end
	if IsPlayerSpell then
		local ok, yes = pcall(IsPlayerSpell, spell)
		if ok and yes then return true end
	end
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local ok, yes = pcall(C_SpellBook.IsSpellKnown, spell)
		if ok and yes then return true end
	end
	return false
end

-- ---------------------------------------------------------------------------------------------
-- The filter one solve uses
-- ---------------------------------------------------------------------------------------------

-- Whether the player can get a material without the Auction House under Gather It Yourself: a
-- vendor always has it, a gathering skill of theirs gathers it (`skills`: line -> rank), another
-- profession of theirs makes it, or no one gathers it (a drop or cloth: anyone can). Never by
-- gathering what the player blacklisted (Gathering.lua's G.Blocked), nor a material only a camp
-- station makes while camping crafts are ignored (info.campOnly).
-- (Since 2026-12-16 Can.lua's answer, when loaded: the skill and its rank count, and no vendor
-- shortcut comes before them for a herb, ore, skin or fish (routes research B2/B9). The body below
-- is the old rule, for a load without Can.lua.)
-- alts: what other characters get (Plan With Alts, Can.Get's), or nil.
function RS.CanGet(guide, item, skills, fishing, alts)
	local Can = rawget(ns, "Can")
	if Can and Can.Get then return Can.Get(guide, item, skills, fishing, true, alts).ok end
	local info = guide.items and guide.items[item]
	if info and info.unlimited then return true end
	local RD = ns.RouteData
	local kind = RD and RD.Gather(item)
	if kind then
		local line = RD.KIND_LINE[kind]
		if not line then return true end
		if line == 356 and not fishing then return false end
		if skills[line] then return true end
	end
	for _, line in ipairs(info and info.craftedBy or {}) do
		if skills[line] then return true end
	end
	local G = ns.Gathering
	if (info and info.campOnly) or (G and G.Blocked and G.Blocked(item)) then return false end
	return kind == nil and not (info and info.craftedBy)
end

-- The functions a solve takes (RouteSolver's allow, opts.candidate, opts.locked, opts.maker), for a
-- context: { learned, held (item -> n), skill, soldOut, gather (Gather It Yourself), skills (the
-- player's profession lines -> rank), fishing, alts (Plan With Alts: what other characters get, or nil) }.
function RS.Filter(guide, ctx)
	local RD = ns.RouteData
	local actx = { learned = ctx.learned, held = ctx.held, skill = ctx.skill, soldOut = ctx.soldOut,
		specHeld = RS.Holds, state = RS.ItemState, standing = ns.Calc and ns.Calc.Standing or nil }
	local got = {}
	local function Gettable(r)
		if not ctx.gather then return true end
		for _, pair in ipairs(r.reagents) do
			local item = pair[1]
			local can = got[item]
			if can == nil then
				can = RS.CanGet(guide, item, ctx.skills or {}, ctx.fishing, ctx.alts)
				got[item] = can
			end
			if not can then return false end
		end
		return true
	end
	local verdict = {}
	local function Verdict(id)
		local v = verdict[id]
		if v == nil then
			local ok, why = RD.Allowed(guide, id, actx)
			v = { ok, why }
			verdict[id] = v
		end
		return v[1], v[2]
	end
	local function Allow(id, r)
		local ok = Verdict(id)
		return ok and Gettable(r)
	end
	-- A recipe no static candidate is one for this solve: a pattern in the bags, or one a reputation
	-- gates once the standing is reached.
	local function Candidate(id)
		local ok, why = Verdict(id)
		return ok and (why == "learned" or why == "limited" or why == "reputation")
	end
	-- Never planned, not even to fill a gap: a recipe the player can't get at all.
	local function Locked(id)
		local ok, why = Verdict(id)
		if ok then return false end
		return why == "spec" or why == "undiscovered" or why == "soldout" or why == "drop" or why == "none" or why == "gated"
	end
	-- A maker the player can craft, whatever its own materials take. Under Gather It Yourself a gray one
	-- too, asked again with no skill so every other rule stands: gray gives no point but still makes the
	-- part, as the point-by-point pass (RouteSolver's prepCost) and Solver.CraftCost count it. The settle
	-- pass never plans it as a step (no chance of a point there). Buy mode keeps the gray rule.
	local anySkill
	local function Maker(id)
		local ok, why = Verdict(id)
		if not ok and why == "grey" and ctx.gather then
			if not anySkill then
				anySkill = {}
				for k, v in pairs(actx) do anySkill[k] = v end
				anySkill.skill = nil
			end
			ok = RD.Allowed(guide, id, anySkill)
		end
		return ok
	end
	return Allow, Candidate, Locked, Maker
end

-- ---------------------------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------------------------

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	-- (Item answers come through GloweyLib's Items, heard only while an item is waited for: no
	-- always-on GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT here.)
	pcall(f.RegisterEvent, f, "MERCHANT_SHOW")
	f:SetScript("OnEvent", function()
		-- (Forever can fill the merchant's window a moment after the event: read once, then.)
		C_Timer.After(0.3, function() pcall(RS.ReadMerchant) end)
	end)
end
