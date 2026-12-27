-- Stage Materials: the client, the routes and the queue put together (ns.Stage). Written from the contract and the decisions in
-- CLAUDE_TEAM/STAGE_MATERIALS.md, not from the code.
--   S1 every state on the way        S2 the setting off              S3 No Space, and what isn't room
--   S4 both professions' needs       S5 a routed queue entry         S6 a finished part of a later step
--   S7 routes not worked out, no professions list, a failed solve    S8 a list for an alt
--   S9 what never goes to the bank   S10 a queued recipe's material  S11 the account bank
--   S12 pressed: to the end, and stopped                             S13 OnChange      S14 the bags as they are now
--   S15 what a special bag's slot is worth   S16 off and away from a bank: no work     S17 which state wins
--   S18 a part fits: ready                   S19 no professions, no queue: with the game's skill list, and without it
--   S20 the setting switched off in a run
-- After the review of 2026-12-26 (the note's "Rulings after DDS-15's review"):
--   S21 a kept route whose new solve fails twice              S22 a route stale by each cause, and a plain skill gain
--   S23 the queue, a route or an alt's list changes in a run  S24 a queued route entry the kept routes don't cover
--   S25 when the account bank is read                         S26 a slot whose item has an ID and no info yet
--   S27 the bank's tabs read late, after a run the closing bank stopped
--   S28 Store.lua's retries at tabs not ready: a visit's own, five at most, one chain
-- Real: the recipe data, the route (solved here), Queue, Character, Store, WorkLists and the three Stage modules. The test's own: the
-- bags, the bank, the cursor, the prices, the skill list, the items' classes (Trade Goods unless a case says otherwise).
-- WHAT THIS CAN'T SHOW: the live client's bank, its events' order, what it lets a timer move, what its skill list says at login; the strip.
-- "FAULT": a break the case catches.
-- luacheck: no global
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local ME, ALT = "Player-1-0000000A", "Player-1-0000000B"
local TAILORING, COOKING, HERBALISM = 197, 185, 182
local BOLT, BOLTS = 2996, 2963            -- Bolt of Linen Cloth and its recipe
local ROD, STONE = 6218, 6948             -- Runed Copper Rod (a tool; no recipe uses it up), Hearthstone (nothing takes it)
local TOOLKEY = 9999                      -- (no kind of tool in ns.ToolItems: S9's supplied one)

local W                                   -- the world now
local FIGHT = false
local function Bad(what) W.bad[#W.bad + 1] = what end

-- (As test_route_buycount.lua: a finished world can be collected. And a frame here can leave an event.)
ALL = setmetatable({}, { __mode = "v" })
EVENTS = setmetatable({}, { __index = function(t, event)
	t[event] = setmetatable({}, { __mode = "k" })
	return t[event]
end })
local function Plain(kind, name, parent)
	local o = NewObj(kind, name, parent)
	function o.UnregisterEvent(self, e) EVENTS[e][self] = nil end
	function o.UnregisterAllEvents(self) for _, list in pairs(EVENTS) do list[self] = nil end end
	function o.IsEventRegistered(self, e) return EVENTS[e][self] == true end
	return o
end
C_Timer.NewTimer = function(delay, fn)
	local t = {}
	function t.Cancel() t.gone = true end
	function t.IsCancelled() return t.gone == true end
	C_Timer.After(delay, function() if not t.gone then t.gone = true fn(t) end end)
	return t
end
C_Timer.NewTicker = function() Bad("a ticker") return { Cancel = function() end } end
InCombatLockdown = function() return FIGHT end
UnitAffectingCombat = function() return FIGHT end

-- ---- the bags, the bank and the cursor ------------------------------------------------------------------------------------------
local function Key(bag, slot) return bag .. ":" .. slot end
local function Size(bag)
	if bag >= 6 and not W.open then return 0 end
	return W.size[bag] or 0
end
local function At(bag, slot) return slot <= Size(bag) and W.slots[Key(bag, slot)] or nil end
local function FreeSlots(bag)
	local out = {}
	for slot = 1, Size(bag) do if not At(bag, slot) then out[#out + 1] = slot end end
	return out
end
local function Never(name) return function() Bad(name .. " called") end end
-- (Every look into a bag is counted, and by its bag in W.looks.)
local function Read(fn)
	return function(bag, ...)
		W.reads = W.reads + 1
		W.looks[bag] = (W.looks[bag] or 0) + 1
		return fn(bag, ...)
	end
end
C_Container = {
	GetContainerNumSlots = Read(Size),
	-- (unread: the client knows the item's ID there and has no info of it yet.)
	GetContainerItemInfo = Read(function(bag, slot)
		local s = At(bag, slot)
		return s and not s.unread and { itemID = s.item, stackCount = s.count, isLocked = s.locked == true, hyperlink = "|Hitem:" .. s.item .. "|h", itemName = "Item " .. s.item,
			iconFileID = 1, quality = 1, isBound = false, hasNoValue = false } or nil
	end),
	GetContainerItemID = Read(function(bag, slot) local s = At(bag, slot) return s and s.item end),
	GetContainerItemLink = Read(function(bag, slot) local s = At(bag, slot) return s and "|Hitem:" .. s.item .. "|h" end),
	GetContainerItemQuestInfo = Read(function(bag, slot)
		local s = At(bag, slot)
		return { isQuestItem = s ~= nil and s.quest == true, questID = s and s.quest and 1 or nil, isActive = false }
	end),
	GetContainerNumFreeSlots = Read(function(bag) return #FreeSlots(bag), W.family[bag] or 0 end),
	GetContainerFreeSlots = Read(FreeSlots),
	UseContainerItem = Never("UseContainerItem"), SplitContainerItem = Never("SplitContainerItem"),
}
DeleteCursorItem = Never("DeleteCursorItem")
C_Container.PickupContainerItem = function(bag, slot)
	W.pickups = W.pickups + 1
	if FIGHT or not W.open then Bad("a pickup in a fight or at a closed bank") end
	if bag >= 15 then Bad("a pickup in the account bank") end
	local s, c = At(bag, slot), W.cursor
	if not c then
		if not s or s.locked then Bad("an empty or locked slot picked up") return end
		s.locked = true
		W.cursor = { s = s, bag = bag, slot = slot }
		return
	end
	W.cursor = nil
	if s == c.s then s.locked = nil return end
	if s and s.item ~= c.s.item then Bad("a swap") return end
	local w = W
	C_Timer.After(0.2, function()
		w.slots[Key(c.bag, c.slot)] = nil
		if s then s.count = s.count + c.s.count else w.slots[Key(bag, slot)] = { item = c.s.item, count = c.s.count } end
		w.Fire("ITEM_LOCK_CHANGED", c.bag, c.slot)
		w.Fire("BAG_UPDATE", c.bag)
		w.Fire("BAG_UPDATE", bag)
		w.Fire("BAG_UPDATE_DELAYED")
	end)
end
ClearCursor = function()
	local c = W.cursor
	W.cursor = nil
	if c then c.s.locked = nil end
end
CursorHasItem = function() return W.cursor ~= nil end
GetCursorInfo = function() if W.cursor then return "item", W.cursor.s.item, "|Hitem:" .. W.cursor.s.item .. "|h" end end

-- ---- the character and the world ----------------------------------------------------------------------------------------------------
local function Facts()
	GetCurrentRegion = function() return 1 end
	RegionalUniqueNamesEnabled = function() return true end
	Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
	Enum.BankType = { Character = 0, Guild = 1, Account = 2 }
	Enum.BagIndex = { Keyring = -1, Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, CharacterBankTab_1 = 6, AccountBankTab_1 = 15 }
	Enum.ItemClass = { Consumable = 0, Gem = 3, Tradegoods = 7, Questitem = 12 }
	Enum.PlayerInteractionType = { Banker = 8, CharacterBanker = 67, AccountBanker = 68 }
	C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return W.open and kind == 8 end }
	C_GameRules = { IsGameRuleActive = function(rule) return rule == 2 end }
	GetRealmName = function() return "" end
	UnitGUID = function() return ME end
	UnitName = function() return "Moo" end
	UnitClass = function() return "Mage", "MAGE" end
	C_Bank = { CanViewBank = function() return W.open end, CanUseBank = function() return W.open end, FetchBankLockedReason = function() return nil end,
		FetchPurchasedBankTabIDs = function(kind)
			if not W.open then return {} end
			return kind == 0 and { 6, 7 } or kind == 2 and W.size[15] and { 15 } or {}
		end }
	local function Class(item)
		local c = W.class[item] or { 7, 0 }
		return c[1], c[2]
	end
	C_Item.GetItemInfoInstant = function(item)
		local class, sub = Class(item)
		return item, "", "", "", 1, class, sub
	end
	C_Item.GetItemInfo = function(item)
		local class, sub = Class(item)
		return "Item " .. item, nil, 1, 1, 1, "", "", 1000, "", 1, 0, class, sub, 0
	end
	GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
	C_Item.GetItemMaxStackSizeByID = function() return 1000 end
	C_Item.IsItemDataCachedByID = function() return true end
end

-- The game's skill list (SkillInfoDocumentation.lua): { { id, rank, header } }. nil: the client has no answer.
local function SkillList(list)
	if not list then return nil end
	local function Info(s)
		return s and { skillLineID = s[1], name = "Skill " .. s[1], isHeader = s[3] == true, isCollapsed = false, rank = s[2], tempPoints = 0, modifier = 0,
			maxRank = 300, isAbandonable = false, stepCost = 0, rankCost = 0, minLevel = 0, costType = 0, parentSkillLineID = 0, skillLineCategoryID = 0, description = "" } or nil
	end
	return {
		GetNumSkillLines = function() return #list end,
		GetSkillLineInfo = function(index) return Info(list[index]) end,
		GetSkillLineInfoByID = function(id) for _, s in ipairs(list) do if s[1] == id then return Info(s) end end end,
	}
end

-- Log-uniform prices, the same each time (test_route_buycount.lua's, prices 3: bolts are a step of their own there).
-- seed: other prices.
local function Prices(w, seed)
	w.PriceAll(1000)
	local ids = {}
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	local x = (seed or 3) * 7919 + 17
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
	for _, data in pairs(w.ns.Recipes) do
		for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 100 end
	end
end
local function Load(ns, file)
	local f, why = loadfile(ADDON_ROOT .. "/" .. file)
	if not f then error("not there yet: " .. file .. " (" .. tostring(why) .. ")", 0) end
	f("DaylightRecipes", ns)
end
-- The professions with recipes (ns.LINES), from Core.lua's own statement: Core.lua itself isn't loaded here.
local function CoreLines()
	local f = assert(io.open(ADDON_ROOT .. "/Core.lua", "rb"))
	local src = f:read("*a")
	f:close()
	local found, list = 0, nil
	for t in src:gmatch("\nns%.LINES%s*=%s*(%b{})") do found, list = found + 1, t end
	if found ~= 1 then error("(Core.lua sets ns.LINES " .. found .. " times, not once: read it anew here)", 0) end
	return assert(loadstring("return " .. list, "@Core.lua's ns.LINES"))()
end
-- The world's calls of t's functions counted in w.work, by name. (WarmAll(false) is no work.)
local function Count(w, name, t, fns)
	for _, fn in ipairs(fns) do
		local real, key = t[fn], name .. "." .. fn
		T.ok(type(real) == "function", "(" .. key .. " is there)")
		t[fn] = function(...)
			if fn ~= "WarmAll" or (...) then w.work[key] = (w.work[key] or 0) + 1 end
			return real(...)
		end
	end
end

-- Everything that waits: timers, the solves' frames, and a look at the state as a drawn strip has it.
local function Settle()
	for _ = 1, 5 do
		T.run(1)
		W.Updates(200000)
		if W.Stage then W.Stage.State() end
	end
end
local function End()
	if not W then return end
	FIGHT = false
	W.open = false
	W.Fire("BANKFRAME_CLOSED")
	T.run(10)
end

-- The same in small steps, with the frames drawn in between.
local function Frames(seconds)
	for _ = 1, math.ceil(seconds / 0.1) do
		T.run(0.1)
		W.Updates(200000)
	end
end

-- o: lines (Tailoring), professions (the game's list, else those lines at 40), cold (no route worked out), solver, off (the
-- setting), none (nothing saved of any profession either), skills (the game's skill list, SkillList; else it has none), noStage (the
-- three Stage files aren't there: how it was before them).
local function World(o)
	o = o or {}
	End()
	CreateFrame = Plain
	local lines = o.lines or { TAILORING }
	local profs = o.professions
	if not profs then
		profs = {}
		for i, line in ipairs(lines) do profs[i] = { line, 40, 75 } end
	end
	local w = RW.World{ side = "A", line = TAILORING, skill = 40, max = 75, level = 60, professions = profs }
	W = w
	w.bad, w.pickups, w.slots, w.class, w.family, w.open = {}, 0, {}, {}, {}, false
	w.reads, w.looks, w.work = 0, {}, {}
	w.size = { [0] = 16, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0, [6] = 10, [7] = 10 }
	Facts()
	C_SkillInfo = SkillList(o.skills)
	local ns = w.ns
	ns.LINES = CoreLines()
	ns.ToolItems[TOOLKEY] = nil
	w.settings.stageMaterials = not o.off
	ns.ShowingPlan, ns.Shown = function() return false end, function() return false end
	ns.ChangedSoon = function() end
	ns.Host = { Fighting = function() return FIGHT end, AfterFight = function(fn) fn() end }
	ns.me = { On = function(event, fn)
		local f = CreateFrame("Frame")
		f:RegisterEvent(event)
		f:SetScript("OnEvent", function(_, ...) fn(...) end)
	end }
	for spell in pairs(ns.AutomaticRecipes) do
		local line = ns.Recipes[spell] and ns.Recipes[spell][1]
		if line == TAILORING then w.Know(spell) end
		if line == COOKING then
			w.char.known[COOKING] = w.char.known[COOKING] or {}
			w.char.known[COOKING][spell] = true
		end
	end
	Prices(w)
	if o.none then
		wipe(w.char.prof)
		wipe(w.char.known)
		ns.state.line, ns.state.skill, ns.state.max = nil, nil, nil
	end
	-- The real Store over the same character record; Origins isn't part of this.
	DaylightRecipesDB = { version = 2, chars = { [ME] = w.char, [ALT] = { name = "Alt", faction = "A", rules = "US-PvP", prof = {}, known = {}, bags = {}, bank = {}, mail = {} } } }
	ns.Origins, ns.Store = nil, nil
	Load(ns, "Store.lua")
	Load(ns, "Data/WorkLists.lua")
	if o.solver then w.Solver.Plan = o.solver end
	Count(w, "Route", w.Route, { "Solve", "Warm", "Later", "WarmAll", "Needs", "Uses" })
	Count(w, "Queue", w.Queue, { "Needs" })
	Count(w, "Solver", w.Solver, { "Plan" })
	if not o.noStage then
		Load(ns, "Modules/StagePlan.lua")
		Count(w, "StagePlan", ns.StagePlan, { "Plan" })
		Load(ns, "Modules/StageMover.lua")
		Load(ns, "Modules/Stage.lua")
	end
	w.Route.Forget("test")
	if not o.cold then
		for _, line in ipairs(lines) do T.ok(w.Route.Solve(line), "(a route for " .. line .. ")") end
	end
	w.Stage = ns.Stage

	-- What no recipe of the character's professions takes: nothing of it is needed.
	local ours, tools = {}, {}
	for _, line in ipairs(lines) do ours[line] = true end
	for key, items in pairs(ns.ToolItems) do
		if key < 0 then tools[-key] = true end
		for _, item in ipairs(items) do tools[item] = true end
	end
	w.tools, w.made, w.junk = tools, {}, {}
	local taken = {}
	for _, data in pairs(ns.Recipes) do
		if data[4] and data[4][1] then w.made[data[4][1]] = true end
		for i = 1, ours[data[1]] and #data[3] or 0, 2 do taken[data[3][i]] = true end
	end
	for item in pairs(ns.Store.Reagents()) do if not taken[item] and not tools[item] then w.junk[#w.junk + 1] = item end end
	table.sort(w.junk)
	return w
end

local function Put(bag, item, count, more)
	for slot = 1, W.size[bag] do
		if not W.slots[Key(bag, slot)] then
			local s = { item = item, count = count }
			for k, v in pairs(more or {}) do s[k] = v end
			W.slots[Key(bag, slot)] = s
			return s
		end
	end
	error("(no slot left in bag " .. bag .. ")", 0)
end
local function Fill(bag) for _ = 1, W.size[bag] do if not pcall(Put, bag, STONE, 1) then return end end end
local function OpenBank()
	W.open = true
	W.Fire("BANKFRAME_OPENED")
	W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
end
local function Told()
	W.Fire("BAG_UPDATE", 0)
	W.Fire("BAG_UPDATE_DELAYED")
	Settle()
end
-- The bags read, the bank opened and read, the routes brought up to date.
local function Visit()
	Told()
	OpenBank()
	Settle()
end
local function N(t, key) return t and t[key] or 0 end
local function Held(bags, item)
	local n = 0
	for key, s in pairs(W.slots) do
		if s.item == item and (tonumber(key:match("^(%d+)")) < 6) == bags then n = n + s.count end
	end
	return n
end

-- What the kept routes still need, from the plans themselves. line: of that one only.
local function Need(item, line)
	local n = 0
	for _, l in ipairs(W.Route.KeptLines()) do
		if line == nil or l == line then
			for _, st in ipairs(W.Route.Kept(l).plan.steps) do
				if st.to > 40 and st.all then n = n + (st.all.need[item] or 0) end
			end
		end
	end
	return n
end
-- A bought material only `line`'s route takes, at least `least` of it. (Made ones are left out: holding them may change the route.)
local function Pick(line, least, test)
	local items = {}
	for _, st in ipairs(W.Route.Kept(line).plan.steps) do for item in pairs(st.all and st.all.need or {}) do items[#items + 1] = item end end
	table.sort(items)
	for _, item in ipairs(items) do
		local n = Need(item, line)
		if n >= least and n == Need(item) and not W.made[item] and not W.tools[item] and (not test or test(item)) then return item, n end
	end
	error("(no such material in the route of " .. line .. ")", 0)
end
local function NoDeposit(what)
	local plan = W.Stage.Plan()
	if not plan then T.ok(true, what) return end
	T.eq(next(plan.deposit), nil, what .. ": no deposit")
	for _, m in ipairs(plan.moves) do T.eq(m.kind, "withdraw", what .. ": no deposit among the moves") end
end
-- A Tailoring recipe with a material nothing of the kept route takes: the recipe, that material, how many a craft.
local function Unused()
	local w, used = W, {}
	local function Uses(spell) for _, m in ipairs(spell and w.Calc.Materials(spell) or {}) do used[m[1]] = true end end
	for _, st in ipairs(w.Route.Kept(TAILORING).plan.steps) do
		Uses(st.spell)
		for _, other in ipairs(st.ors or {}) do Uses(other) end
		if st.fallback then Uses(st.fallback.spell) end
		for item in pairs(st.all and st.all.need or {}) do used[item] = true end
		for _, tool in ipairs(st.tools or {}) do
			if tool.item then used[tool.item] = true end
			for _, m in ipairs(tool.mats or {}) do used[m[1]] = true end
		end
	end
	local spells = {}
	for id, data in pairs(w.ns.Recipes) do if data[1] == TAILORING then spells[#spells + 1] = id end end
	table.sort(spells)
	for _, id in ipairs(spells) do
		for _, m in ipairs(w.Calc.Materials(id)) do
			if not used[m[1]] and not w.made[m[1]] and not w.tools[m[1]] and m[2] < 30 then return id, m[1], m[2] end
		end
	end
	error("(no recipe with a material the route doesn't take)", 0)
end
-- An open list from the alt, asking for 10 of `item`, none sent.
local function AltList(item)
	DaylightRecipesDB.workLists = { v = 1, next = 2, lists = { [1] = { id = 1, v = 1, kind = "gather", from = ALT, to = ME, fromName = "Alt", toName = "Moo",
		made = GAME.clock, seen = GAME.clock, items = { { item = item, want = 10, asked = 10, done = 0, sent = 0, got = 0 } } } } }
end
local function CloseBank()
	W.open = false
	W.Fire("BANKFRAME_CLOSED")
	Settle()
end
local function Clean() T.eq(#W.bad, 0, "nothing forbidden was done: " .. table.concat(W.bad, ", ")) end

-- ---- the cases ------------------------------------------------------------------------------------------------------------------------

-- FAULT: a tab with 0 slots taken for a full bank; or a state worked out once and kept.
T.case("S1 closed, not ready, ready, in a fight, moving, nothing", function()
	local w = World()
	local S = w.Stage
	Put(0, w.junk[1], 5)
	Told()
	T.eq(S.State(), "closed", "away from a bank")
	T.eq(S.Open() and true or false, false, "not open")
	T.eq(S.Plan(), nil, "and no plan")
	w.size[7] = 0
	OpenBank()
	T.eq(S.State(), "notReady", "just opened, a tab without its slots")
	T.run(1)
	T.eq(S.State(), "notReady", "a second later, still without")
	T.eq(S.Open() and true or false, false, "not open while its tabs aren't read")
	T.eq(S.Plan(), nil, "and no plan")
	w.size[7] = 10
	w.Fire("PLAYERBANKSLOTS_CHANGED", 1)
	Told()
	T.eq(S.Open() and true or false, true, "open")
	T.eq(S.State(), "ready", "something to deposit, and room")
	FIGHT = true
	w.Fire("PLAYER_REGEN_DISABLED")
	T.eq(S.State(), "combat", "in a fight")
	S.Press()
	T.run(5)
	T.eq(w.pickups, 0, "a press in a fight moves nothing")
	FIGHT = false
	w.Fire("PLAYER_REGEN_ENABLED")
	Settle()
	T.eq(S.State(), "ready", "after it")
	S.Press()
	T.eq(S.State(), "moving", "pressed")
	T.run(20)
	Settle()
	T.eq(S.State(), "nothing", "done: nothing left to move")
	T.eq(#S.Plan().moves, 0, "and no moves")
	w.open = false
	w.Fire("BANKFRAME_CLOSED")
	T.eq(S.State(), "closed", "closed again")
	T.eq(S.Plan(), nil, "and no plan")
	Clean()
end)

-- FAULT: the setting asked only by the strip.
T.case("S2 the setting off: nothing is worked out, a press moves nothing", function()
	local w = World{ cold = true }
	w.settings.stageMaterials = false
	Put(0, w.junk[1], 5)
	Visit()
	T.eq(w.Stage.State(), "off", "the state")
	T.eq(#w.Route.KeptLines(), 0, "no route was worked out for it")
	w.Stage.Press()
	T.run(10)
	T.eq(w.pickups, 0, "no move")
	T.eq(Held(true, w.junk[1]), 5, "still in the bags")
	-- (Switched at the open bank, as Core.lua does it.)
	local n = 0
	w.Stage.OnChange(function() n = n + 1 end)
	w.settings.stageMaterials = true
	w.Stage.Changed()
	Settle()
	T.ok(n >= 1, "switched on: told")
	T.eq(w.Stage.State(), "ready", "the routes worked out, and ready")
	n = 0
	w.settings.stageMaterials = false
	w.Stage.Changed()
	Settle()
	T.ok(n >= 1, "switched off: told")
	T.eq(w.Stage.State(), "off", "off again")
	Clean()
end)

-- FAULT: the reagent bag's or a profession bag's free slots counted.
T.case("S3 both sides full: No Space, also with room in the reagent bag and in a profession bag", function()
	local w = World()
	T.eq(w.ns.Store.Reagents()[STONE], nil, "(no recipe takes the filler)")
	local item, n = Pick(TAILORING, 2)
	w.size[4], w.family[4], w.size[5] = 8, 8, 8
	Put(0, w.junk[1], 5)
	Fill(0)
	Put(6, item, n)
	Fill(6)
	Fill(7)
	Visit()
	T.eq(w.Stage.State(), "noSpace", "something both ways, and nothing fits")
	local plan = w.Stage.Plan()
	T.eq(#plan.moves, 0, "no moves")
	T.eq(plan.freeBags.before, 0, "no ordinary slot is free")
	local why = {}
	for _, l in ipairs(plan.left) do why[l.item] = l.why end
	T.eq(tostring(why[item]) .. " " .. tostring(why[w.junk[1]]), "noSpace noSpace", "both named")
	w.Stage.Press()
	T.run(5)
	T.eq(w.pickups, 0, "a press moves nothing")
	Clean()
end)

-- FAULT: only the open profession's route; or the bags not taken off.
T.case("S4 what both professions' routes need, less the bags", function()
	local w = World{ lines = { TAILORING, COOKING } }
	local cloth, a = Pick(TAILORING, 2)
	local food, b = Pick(COOKING, 2)
	Put(0, cloth, a - 1)
	Put(6, cloth, 1)
	Put(6, cloth, 1)
	Put(7, food, b)
	Put(7, w.junk[1], 9)
	Visit()
	T.eq(Need(cloth) .. " " .. Need(food), a .. " " .. b, "(the routes need the same as before)")
	T.eq(w.Stage.State(), "ready", "the state")
	local plan = w.Stage.Plan()
	T.eq(N(plan.withdraw, cloth), 1, "Tailoring's, one short: one")
	T.eq(N(plan.withdraw, food), b, "Cooking's, with Tailoring open: all of it")
	T.eq(N(plan.withdraw, w.junk[1]), 0, "what nothing needs stays in the bank")
	T.eq(next(plan.deposit), nil, "and what is needed stays in the bags")
end)

-- FAULT: Queue.Needs() with the route's own entries added to Route.Needs.
T.case("S5 a route's own queue entries aren't counted again; the player's own are added", function()
	local w = World()
	w.Route.Queue(TAILORING, 300)
	T.ok(#w.Queue.List() > 0, "(the route is queued)")
	for _, e in ipairs(w.Queue.List()) do T.ok(type(e.route) == "table", "(every entry is the route's)") end
	local spell, each
	local item, n = Pick(TAILORING, 2, function(id)
		if (w.Queue.Needs()[id] or 0) == 0 then return false end
		for _, st in ipairs(w.Route.Kept(TAILORING).plan.steps) do
			for _, m in ipairs(st.spell and w.Calc.Materials(st.spell) or {}) do
				if m[1] == id and m[2] <= Need(id) then spell, each = st.spell, m[2] return true end
			end
		end
		return false
	end)
	Put(6, item, n)
	Put(6, item, n)
	Visit()
	T.eq(Need(item), n, "(the route needs the same as before)")
	T.eq(N(w.Stage.Plan().withdraw, item), n, "queued by the route: once")
	w.Queue.Add(spell, 1)
	Settle()
	T.eq(N(w.Stage.Plan().withdraw, item), 2 * n, "one craft of the player's own on top, " .. tostring(each) .. " more: the second stack too")
end)

-- FAULT: Route.Needs taken for "used": what an earlier step makes isn't in it.
T.case("S6 a finished part a later step takes stays in the bags", function()
	local w = World()
	local makes, takes
	for i, st in ipairs(w.Route.Kept(TAILORING).plan.steps) do
		if st.spell == BOLTS then makes = makes or i end
		for _, m in ipairs(st.spell and w.Calc.Materials(st.spell) or {}) do if m[1] == BOLT and makes and i > makes then takes = i end end
	end
	T.ok(makes and takes, "(a step makes the bolts, a later one takes them)")
	Put(0, BOLT, 4)
	Put(0, w.junk[1], 5)
	Told()
	OpenBank()
	T.eq(N((w.Stage.Plan() or {}).deposit, BOLT), 0, "not as the bank opens")
	Settle()
	SAY("S6 bolts needed", Need(BOLT))
	local plan = w.Stage.Plan()
	T.eq(N(plan.deposit, w.junk[1]), 5, "what nothing needs goes")
	T.eq(N(plan.deposit, BOLT), 0, "the bolts stay")
end)

-- FAULT: "no needs" of a route that isn't there yet read as "needs nothing".
T.case("S7 a route not worked out, no professions list, a solve that fails: never a deposit", function()
	-- (A craft of the player's own, its material in the bank: something to withdraw whatever the routes say.)
	local function Queued()
		local m = W.Calc.Materials(BOLTS)[1]
		W.Queue.Add(BOLTS, 1)
		Put(6, m[1], m[2])
		return m[1], m[2]
	end
	local w = World{ cold = true }
	local JUNK = w.junk[1]
	Put(0, JUNK, 5)
	Put(0, BOLT, 5)
	w.Fire("BAG_UPDATE_DELAYED")
	T.run(1)
	OpenBank()
	T.run(1)
	T.eq(w.Stage.State(), "routes", "a login, the bank at once: a route is being worked out")
	local ready, why = w.Route.Ready()
	T.eq(tostring(ready) .. " " .. tostring(why), "false solving", "Route.Ready says so")
	NoDeposit("before the solve")
	w.Stage.Press()
	T.run(5)
	T.eq(Held(false, JUNK) + Held(false, BOLT), 0, "a press now deposits nothing")
	T.eq(w.pickups, 0, "and moves nothing")
	Settle()
	T.ok(#w.Route.KeptLines() > 0, "the route is worked out without its page")
	T.eq(w.Stage.State(), "ready", "then ready")
	T.eq(N(w.Stage.Plan().deposit, JUNK), 5, "and what nothing needs goes")
	T.eq(N(w.Stage.Plan().deposit, BOLT), 0, "a material of it doesn't")
	Clean()

	w = World{ cold = true, professions = {} }
	Put(0, JUNK, 5)
	local cloth, n = Queued()
	Visit()
	NoDeposit("the game hasn't given its professions list")
	T.eq(w.Stage.State(), "ready", "professions not read, though one is saved: it withdraws only")
	T.eq(w.Stage.Plan().depositsOff, "routes", "and the plan says so")
	T.eq(N(w.Stage.Plan().withdraw, cloth), n, "the queue's material")
	w.Learn(TAILORING, 40, 75)
	w.Fire("SKILL_LINES_CHANGED")
	Settle()
	T.eq(N((w.Stage.Plan() or {}).deposit, JUNK), 5, "the list came: worked out, and then it goes")

	w = World{ cold = true, solver = function() error("(no route: the test's)") end }
	Put(0, JUNK, 5)
	cloth, n = Queued()
	Visit()
	T.ok(#ERRORS > 0, "(the solve failed)")
	ERRORS = {}
	ready, why = w.Route.Ready()
	T.eq(tostring(ready) .. " " .. tostring(why), "false failed", "Route.Ready says so")
	NoDeposit("the solve failed")
	T.eq(w.Stage.State(), "ready", "it withdraws only")
	T.eq(w.Stage.Plan().depositsOff, "routes", "and the plan says so")
	w.Stage.Press()
	T.run(20)
	Settle()
	T.eq(Held(false, JUNK), 0, "a press deposits nothing")
	T.eq(Held(true, cloth), n, "and withdraws the queue's material")
	Told()
	NoDeposit("later in the same visit")
	T.eq(w.Stage.Plan().depositsOff, "routes", "still said")
	ERRORS = {}
	Clean()
end)

-- FAULT: WorkLists not asked; or a closed list still holding its items.
T.case("S8 an open list from an alt keeps its materials until all is sent", function()
	local w = World()
	local JUNK, WL = w.junk[1], w.ns.WorkLists
	DaylightRecipesDB.workLists = { v = 1, next = 2, lists = { [1] = { id = 1, v = 1, kind = "gather", from = ALT, to = ME, fromName = "Alt", toName = "Moo",
		made = GAME.clock, seen = GAME.clock, items = { { item = JUNK, want = 10, asked = 10, done = 10, sent = 0, got = 0 } } } } }
	Put(0, JUNK, 10)
	Put(0, w.junk[2], 3)
	Visit()
	T.eq(#WL.For(), 1, "(the list is this character's)")
	local function Goes(change, want, what)
		change(WL.Get(1))
		w.ns.Store.version = w.ns.Store.version + 1
		Settle()
		local plan = w.Stage.Plan()
		T.eq(N(plan.deposit, JUNK), want, what)
		T.eq(N(plan.deposit, w.junk[2]), 3, what .. " (another material goes)")
	end
	Goes(function() end, 0, "nothing sent: stays")
	Goes(function(l) l.items[1].sent = 4 end, 0, "4 of 10 sent: stays")
	Goes(function(l) l.items[1].sent = 10 end, 10, "all sent: goes")
	Goes(function(l) l.items[1].sent, l.closed, l.why = 0, GAME.clock, "cancelled" end, 10, "called off: goes")
end)

-- FAULT: any one of the tests left out. A gathering profession has no route: it must not hold the deposits back.
T.case("S9 tools, explosives, devices, quest items, locked ones, other classes and what no recipe takes stay", function()
	local w = World{ professions = { { TAILORING, 40, 75 }, { HERBALISM, 40, 75 } } }
	local j = w.junk
	-- (Of the shipped tools no recipe of our data uses one up, the rods included: "no recipe's" keeps them here already. So the
	-- test for tools is shown on a material that is made one in this world; the same stack goes once it is none.)
	local both = {}
	for item in pairs(w.tools) do if w.ns.Store.Reagents()[item] then both[#both + 1] = item end end
	T.eq(table.concat(both, " "), "", "(a shipped tool that is a material too: take it here in place of the supplied one)")
	T.ok(w.tools[ROD], "(the rod is a tool)")
	local tool = j[7]
	T.ok(tool and w.ns.Store.Reagents()[tool], "(the supplied tool is a material)")
	w.ns.ToolItems[TOOLKEY] = { tool }
	-- (Forever's explosives are 0/0 and its devices 0/14; Trade Goods' own two, 7/2 and 7/3, are obsolete: itemsubclass.csv,
	-- 1.60.1.71542.)
	w.class[j[2]], w.class[j[3]], w.class[j[4]] = { 0, 0 }, { 0, 14 }, { 3, 0 }
	Put(0, j[1], 5)
	for i = 2, 4 do Put(0, j[i], 5) end
	Put(0, j[5], 5, { quest = true })
	Put(0, j[6], 5, { locked = true })
	Put(0, tool, 5)
	Put(0, ROD, 1)
	Put(0, STONE, 1)
	Visit()
	local plan = w.Stage.Plan()
	T.eq(plan.depositsOff, nil, "Herbalism has no route: deposits are on")
	T.eq(N(plan.deposit, j[1]), 5, "a plain material goes")
	for what, item in pairs({ explosive = j[2], device = j[3], ["another class"] = j[4], ["quest item"] = j[5], locked = j[6], ["a tool that is a material"] = tool, ["a shipped tool"] = ROD,
			["no recipe's"] = STONE }) do
		T.eq(N(plan.deposit, item), 0, what .. " stays")
	end
	T.eq(#plan.moves, 1, "one move")
	w.ns.ToolItems[TOOLKEY] = nil
	Told()
	T.eq(N(w.Stage.Plan().deposit, tool), 5, "the same stack, no tool any more: it goes")
end)

-- FAULT: only what is over the need kept.
T.case("S10 a queued recipe's material stays in any amount", function()
	local w = World()
	local spell, item = Unused()
	Put(0, item, 30)
	Visit()
	T.eq(N(w.Stage.Plan().deposit, item), 30, "nothing takes it: it goes")
	w.Queue.Add(spell, 1)
	Settle()
	T.eq(N(w.Stage.Plan().deposit, item), 0, "one craft queued: all 30 stay")
end)

-- FAULT: Store's bank count, which holds both banks, taken for the character's.
T.case("S11 the account bank: named, never taken from, never room", function()
	local w = World()
	local item, n = Pick(TAILORING, 2)
	w.size[15] = 10
	Put(15, item, n)
	Put(0, w.junk[1], 5)
	Fill(6)
	Fill(7)
	Visit()
	local plan = w.Stage.Plan()
	T.eq(#plan.moves, 0, "a full character bank, an empty account tab: no moves")
	T.eq(plan.freeBank.before, 0, "its slots aren't room")
	local said
	for _, l in ipairs(plan.left) do if l.item == item and l.why == "accountBank" then said = l.count end end
	T.eq(said, n, "what lies there is named")

	-- (Only the account bank has it, room everywhere. FAULT: the row under `left` read as No Space, or as something to do.)
	w = World()
	w.size[15] = 10
	Put(15, item, n)
	Visit()
	T.eq(Need(item), n, "(the route needs the same as before)")
	T.eq(w.Stage.State(), "nothing", "only the account bank has what is needed: the state")
	plan = w.Stage.Plan()
	T.eq(#plan.moves .. " " .. #plan.left, "0 1", "no move, one row under left")
	local row = plan.left[1]
	T.eq(row.item .. " " .. tostring(row.count) .. " " .. row.kind .. " " .. row.why, item .. " " .. n .. " withdraw accountBank", "the row")
	w.Stage.Press()
	T.run(5)
	T.eq(w.pickups .. " " .. Held(false, item), "0 " .. n, "a press takes nothing from it")
	Clean()
end)

-- FAULT: the second press starts another run; or the result isn't kept.
T.case("S12 pressed: the plan is carried out; pressed again on the way: stopped", function()
	local w = World()
	local S = w.Stage
	local item, n = Pick(TAILORING, 2)
	Put(0, w.junk[1], 5)
	Put(6, item, n)
	Visit()
	T.eq(S.Last(), nil, "no result yet")
	T.eq(S.Progress(), nil, "no progress yet")
	local told, over = {}, false
	S.OnChange(function()
		local done, all = S.Progress()
		if done then told[done .. " of " .. tostring(all)] = true elseif S.Last() then over = true end
	end)
	S.Press()
	local done, all = S.Progress()
	T.eq(tostring(done) .. " of " .. tostring(all), "0 of 2", "the progress as it starts")
	Frames(30)
	T.ok(told["1 of 2"], "OnChange after a step, with its progress")
	T.ok(over, "OnChange after the result")
	T.eq(S.Progress(), nil, "no progress once it is over")
	Settle()
	T.eq(Held(true, item) .. " " .. Held(false, w.junk[1]), n .. " 5", "in the bags, and in the bank")
	local last = S.Last()
	T.eq(last and last.ok, true, "the result")
	T.eq(N(last.moved.withdraw, item) .. " " .. N(last.moved.deposit, w.junk[1]), n .. " 5", "what moved")
	T.eq(S.State(), "nothing", "nothing left")
	for i = 2, 5 do Put(0, w.junk[i], 5) end
	Told()
	T.eq(S.State(), "ready", "four more")
	S.Press()
	T.run(0.1)
	S.Press()
	T.run(30)
	T.eq(S.Last().ok and true or false, false, "stopped")
	T.eq(S.Last().why, "stopped", "why")
	T.ok(S.Last() ~= last and last.ok == true, "a new result, the first left as it was")
	T.ok(S.State() ~= "moving", "not moving")
	local there = 0
	for i = 2, 5 do there = there + Held(false, w.junk[i]) end
	T.ok(there <= 5, "at most the one on its way arrived: " .. there)
	T.eq(w.cursor, nil, "nothing on the cursor")
	Clean()
end)

-- FAULT: the listener called from every event.
T.case("S13 OnChange: at most once a frame, and told of the bags and the bank", function()
	local w = World()
	Visit()
	local n = 0
	w.Stage.OnChange(function() n = n + 1 end)
	Settle()
	n = 0
	for _ = 1, 5 do
		w.Fire("BAG_UPDATE", 0)
		w.Fire("BAG_UPDATE_DELAYED")
	end
	T.run(0)
	T.eq(n, 1, "five bag events in one frame: calls")
	Put(0, w.junk[1], 5)
	Told()
	T.ok(n >= 1, "told of the bags")
	n = 0
	w.open = false
	w.Fire("BANKFRAME_CLOSED")
	Settle()
	T.ok(n >= 1, "told of the bank closing")
end)

-- FAULT: the saved counts (Store.Count), read half a second later, taken for the bags.
T.case("S14 the plan is made from the bags as they are now", function()
	local w = World()
	local item, n = Pick(TAILORING, 2)
	Put(6, item, n)
	Visit()
	T.eq(N(w.Stage.Plan().withdraw, item), n, "needed")
	Put(0, item, n)
	w.Fire("BAG_UPDATE", 0)
	w.Fire("BAG_UPDATE_DELAYED")
	T.eq(N(w.Stage.Plan().withdraw, item), 0, "just looted, before anything was saved: not needed any more")
	Put(0, item, 3 * n)
	w.Fire("BAG_UPDATE", 0)
	w.Fire("BAG_UPDATE_DELAYED")
	T.eq(N(w.Stage.Plan().deposit, item), 0, "four times the need: the surplus stays in the bags")
end)

-- FAULT: `special` not set for a bag with a family, or for the reagent bag.
T.case("S15 a slot emptied in the reagent bag or a profession bag isn't room", function()
	for _, bag in ipairs({ 5, 4 }) do
		local w = World()
		local at = "bag " .. bag
		local item, n = Pick(TAILORING, 2)
		w.size[bag] = 8
		if bag == 4 then w.family[4] = 8 end
		Put(bag, w.junk[1], 5)
		Fill(0)
		Put(6, item, n)
		Visit()
		T.eq(w.Stage.State(), "ready", at .. ": the deposit fits")
		local plan = w.Stage.Plan()
		T.eq(N(plan.deposit, w.junk[1]), 5, at .. ": its material goes")
		T.eq(N(plan.withdraw, item), 0, at .. ": nothing is planned into it")
		T.eq(plan.freeBags.after, 0, at .. ": no room afterward either")
		T.eq(plan.left[1] and plan.left[1].item == item and plan.left[1].why, "noSpace", at .. ": the need is named")
	end
end)

-- FAULT: the bag events read the bags, or keep the routes warm, before the setting and the bank are asked.
T.case("S16 the setting off and no bank open: bag events cause no scan and no route work", function()
	-- (Counted against the same minutes without the Stage files: Store.lua reads the bags for itself.)
	local function Minutes(o)
		local w = World(o)
		if w.Stage then w.Stage.OnChange(function() w.Stage.State() end) end
		Put(0, w.junk[1], 5)
		w.Fire("BAG_UPDATE_DELAYED")
		T.run(10)
		w.Updates(200000)
		w.reads, w.work = 0, {}
		for i = 1, 20 do
			w.slots["0:2"] = { item = w.junk[2], count = i }
			w.Fire("ITEM_LOCK_CHANGED", 0, 2)
			w.Fire("BAG_UPDATE", 0)
			w.Fire("BAG_UPDATE_DELAYED")
			T.run(1)
			w.Updates(200000)
		end
		T.run(10)
		w.Updates(200000)
		return w.reads, w.work, w
	end
	local reads, work = Minutes{ cold = true, noStage = true }
	local mine, does, w = Minutes{ cold = true, off = true }
	SAY("S16 reads without Stage", reads, "with it, off", mine)
	T.eq(mine, reads, "no look into a bag more than without it")
	for _, key in ipairs({ "Route.Solve", "Route.Warm", "Route.Later", "Route.WarmAll", "Route.Needs", "Route.Uses", "Queue.Needs" }) do
		T.eq(does[key] or 0, work[key] or 0, key .. ": no call more than without it")
	end
	T.eq(does["Solver.Plan"] or 0, 0, "no route solved")
	T.eq(does["StagePlan.Plan"] or 0, 0, "no plan made")
	T.eq(#w.Route.KeptLines(), 0, "no route kept")
	T.eq(w.Stage.State(), "off", "(off)")
	-- (The counters do count: switched on, at the bank.)
	w = World{ cold = true }
	Put(0, w.junk[1], 5)
	Visit()
	w.Stage.Plan()
	T.ok(w.reads > 0 and (w.work["Solver.Plan"] or 0) > 0 and (w.work["StagePlan.Plan"] or 0) > 0, "(on, at the bank: all three are counted)")
end)

-- FAULT: the states asked in another order.
T.case("S17 off, closed, moving, combat, not ready, routes: the first that holds wins", function()
	local w = World{ cold = true, off = true }
	local S = w.Stage
	Put(0, w.junk[1], 5)
	w.Fire("BAG_UPDATE_DELAYED")
	T.run(1)
	FIGHT = true
	w.Fire("PLAYER_REGEN_DISABLED")
	T.eq(S.State(), "off", "off, closed, in a fight")
	w.settings.stageMaterials = true
	S.Changed()
	T.eq(S.State(), "closed", "closed, in a fight")
	w.size[7] = 0
	OpenBank()
	T.eq(S.State(), "combat", "in a fight, not ready, no route")
	w.settings.stageMaterials = false
	S.Changed()
	T.eq(S.State(), "off", "off, in a fight at a bank")
	w.settings.stageMaterials = true
	S.Changed()
	FIGHT = false
	w.Fire("PLAYER_REGEN_ENABLED")
	T.eq(S.State(), "notReady", "not ready, no route")
	S.Press()
	T.run(1)
	T.eq(w.pickups, 0, "a press while not ready moves nothing")
	w.size[7] = 10
	w.Fire("PLAYERBANKSLOTS_CHANGED", 1)
	w.Fire("BAG_UPDATE_DELAYED")
	T.run(1)
	T.eq(S.State(), "routes", "no route yet, something to deposit")
	Settle()
	T.eq(S.State(), "ready", "then ready")
	S.Press()
	FIGHT = true
	T.eq(S.State(), "moving", "moving, the fight not told yet")
	w.Fire("PLAYER_REGEN_DISABLED")
	T.eq(S.State(), "combat", "told: stopped, in a fight")
	T.run(5)
	T.eq(S.Last().why, "combat", "why it stopped")
	FIGHT = false
	w.Fire("PLAYER_REGEN_ENABLED")
	Put(0, w.junk[2], 5)
	Told()
	T.eq(S.State(), "ready", "ready again")
	S.Press()
	w.open = false
	w.Fire("BANKFRAME_CLOSED")
	T.eq(S.State(), "closed", "the bank closed on the way")
	T.run(5)
	T.eq(S.Last().why, "bankClosed", "why it stopped")
	Clean()
end)

-- FAULT: anything under `left` read as No Space.
T.case("S18 a part fits: ready, and the rest is named", function()
	local w = World()
	local first, a = Pick(TAILORING, 2)
	local second, b = Pick(TAILORING, 2, function(id) return id ~= first end)
	Fill(0)
	w.slots["0:16"] = nil
	Put(6, first, a)
	Put(6, second, b)
	Visit()
	T.eq(w.Stage.State(), "ready", "room for one of two")
	local plan = w.Stage.Plan()
	T.eq(#plan.moves .. " " .. #plan.left, "1 1", "one moves, one is named")
	T.eq(plan.left[1].why, "noSpace", "why")
end)

-- FAULT: no professions taken for a list that hasn't come.
T.case("S19 a character without professions or queue: deposits are allowed, once the game's skill list says so", function()
	local function Bare(skills)
		local w = World{ lines = {}, professions = {}, none = true, skills = skills }
		Put(0, w.junk[1], 5)
		Put(6, w.junk[2], 5)
		w.Fire("SKILL_LINES_CHANGED")
		Visit()
		return w
	end
	-- (A header, then three learned skills. Supplied: all that counts is that none of them is a profession.)
	local LEARNED = { { 6, 0, true }, { 43, 120 }, { 95, 300 }, { 98, 300 } }
	local w = Bare(LEARNED)
	T.eq(w.Stage.State(), "ready", "skills and no profession among them: the state")
	local plan = w.Stage.Plan()
	T.eq(plan.depositsOff, nil, "deposits are on")
	T.eq(N(plan.deposit, w.junk[1]), 5, "the material goes")
	T.eq(next(plan.withdraw), nil, "nothing is withdrawn")
	w.Stage.Press()
	Frames(5)
	T.eq(Held(false, w.junk[1]), 5, "pressed: in the bank")
	Clean()

	-- Without that word nobody knows whether it has none or the list hasn't come: never a deposit.
	local PROF = { { 43, 120 }, { TAILORING, 40 } }
	for what, skills in pairs({ ["no skill list"] = false, ["an empty one"] = {}, ["one with a header alone"] = { { 6, 0, true } }, ["one that names Tailoring"] = PROF,
			["one that names Herbalism"] = { { 43, 120 }, { HERBALISM, 1 } } }) do
		w = Bare(skills or nil)
		T.eq(w.Stage.State(), "nothing", what .. ": the state")
		T.eq(w.Stage.Plan().depositsOff, "routes", what .. ": the plan says why")
		NoDeposit(what)
		w.Stage.Press()
		Frames(5)
		T.eq(w.pickups .. " " .. Held(true, w.junk[1]), "0 5", what .. ": a press moves nothing")
		Clean()
	end
end)

-- FAULT: the run carried on to its end under the closed setting, or its stack left on the cursor.
T.case("S20 the setting switched off in a run: the move on its way lands, then it stops", function()
	local w = World()
	local S = w.Stage
	for i = 1, 4 do Put(0, w.junk[i], 5) end
	Visit()
	T.eq(#S.Plan().moves, 4, "(four moves)")
	S.Press()
	T.run(0.1)
	T.eq(w.pickups, 2, "(the first is on its way)")
	w.settings.stageMaterials = false
	S.Changed()
	T.eq(S.State(), "off", "the state at once")
	Frames(30)
	T.eq(w.pickups, 2, "no further move")
	local there = 0
	for i = 1, 4 do there = there + Held(false, w.junk[i]) end
	T.eq(there, 5, "the one on its way landed")
	T.eq(w.cursor, nil, "nothing on the cursor")
	local last = S.Last()
	T.eq(tostring(last and last.ok) .. " " .. tostring(last and last.why), "false stopped", "the result")
	T.eq(last.done .. " of " .. last.all, "1 of 4", "how far it was")
	w.settings.stageMaterials = true
	S.Changed()
	Settle()
	T.eq(S.State(), "ready", "switched on again: ready")
	T.eq(#S.Plan().moves, 3, "the other three")
	Clean()
end)

-- FAULT: an older kept plan taken for the answer once its new solve failed; or the failures counted anew after every new price.
T.case("S21 a kept route, a setting changed, the solve fails twice: failed, no deposits, no third try at this visit", function()
	local w = World()
	local JUNK = w.junk[1]
	local item, n = Pick(TAILORING, 2)
	Put(0, JUNK, 5)
	Put(6, item, n)
	Told()
	local real, tries = w.Solver.Plan, 0
	w.Solver.Plan = function()
		tries = tries + 1
		-- (New prices between the two tries.)
		if tries == 1 then w.Calc.Forget() end
		error("(no route: the test's)")
	end
	w.settings.routeEnchant = false
	w.Route.Forget("settings")
	OpenBank()
	Settle()
	T.eq(tries, 2, "tried twice")
	T.eq(#ERRORS, 2, "(both reached the error handler)")
	ERRORS = {}
	T.eq(#w.Route.KeptLines(), 1, "(the older route is still kept)")
	local function Failed(at)
		local ready, why = w.Route.Ready()
		T.eq(tostring(ready) .. " " .. tostring(why), "false failed", at .. ": Route.Ready")
		T.eq(w.Stage.Plan().depositsOff, "routes", at .. ": the plan says so")
		NoDeposit(at)
		T.eq(tries, 2, at .. ": no third try")
	end
	Failed("after two failed solves")
	T.eq(w.Stage.State(), "ready", "it withdraws only")
	T.eq(N(w.Stage.Plan().withdraw, item), n, "what the older route needs")
	w.Calc.Forget()
	w.Route.Forget("prices")
	Settle()
	Failed("new prices at the same visit")
	w.Stage.Press()
	Frames(20)
	Settle()
	T.eq(Held(true, item) .. " " .. Held(true, JUNK), n .. " 5", "pressed: withdrawn, nothing deposited")
	Failed("after the run")
	T.eq(#ERRORS, 0, "no further error")
	-- (The next visit tries again: twice too while it fails.)
	CloseBank()
	Visit()
	T.eq(tries, 4, "the next visit, the solve still fails: tried twice again")
	T.eq(w.Stage.Plan().depositsOff, "routes", "and no deposits")
	ERRORS = {}
	CloseBank()
	w.Solver.Plan = real
	Visit()
	T.eq(w.Route.Ready(), true, "the next visit, the solve works: ready")
	T.eq(N(w.Stage.Plan().deposit, JUNK), 5, "and the deposit is on")
	Clean()
end)

-- FAULT: any staleness but a missing plan taken for ready; or a skill gained taken for a reason to solve.
T.case("S22 a route stale by each cause: routes, then the plan the Route page shows; a plain skill gain solves nothing", function()
	local function Queued()
		local out = {}
		for i, e in ipairs(W.Queue.List()) do
			local r = e.route or {}
			out[i] = table.concat({ e.spell, e.count, tostring(r.line), tostring(r.from), tostring(r.to), tostring(r.more), tostring(r.part) }, ":")
		end
		return table.concat(out, " ")
	end
	local function Needs()
		local out = {}
		for item in pairs(W.ns.Store.Reagents()) do if Need(item) > 0 then out[#out + 1] = item .. "x" .. Need(item) end end
		table.sort(out)
		return table.concat(out, " ")
	end
	local CAUSES = {
		{ "new prices", function(w)
			Prices(w, 5)
			w.Calc.Forget()
			w.Route.Forget("prices")
		end, true },
		-- (Core.lua: the setting, then both are told.)
		{ "ignored recipes", function(w)
			w.settings.ignoreCamping = true
			w.Route.Forget("settings")
			w.Calc.Forget()
		end },
		{ "an ignored material", function(w, item) w.ns.Ignore.SetItem(item, true) end },
		{ "Buy Instead", function(w, item) w.ns.Can.SetBuyInstead(item, true) end },
		{ "Plan for Enchanting", function(w)
			w.settings.routeEnchant = false
			w.Route.Forget("settings")
			w.Calc.Forget()
		end },
		{ "a learned recipe", function(w)
			local new
			for id, data in pairs(w.ns.Recipes) do if data[1] == TAILORING and not w.known[id] and (not new or id < new) then new = id end end
			w.known[new], w.char.known[TAILORING][new] = true, true
			w.Fire("NEW_RECIPE_LEARNED", new)
		end },
	}
	for _, cause in ipairs(CAUSES) do
		local at = cause[1]
		local w = World()
		Put(0, w.junk[1], 5)
		w.Queue.Add(BOLTS, 2)
		w.Route.Queue(TAILORING, 60)
		T.ok(#w.Queue.List() > 1, at .. ": (an entry of the player's and the route's)")
		Told()
		local old, queue, needs = w.Route.Kept(TAILORING).plan, Queued(), Needs()
		cause[2](w, (Pick(TAILORING, 2)))
		T.eq(w.Route.Kept(TAILORING).plan, old, at .. ": (nothing solved away from the bank)")
		OpenBank()
		T.run(1)
		T.eq(w.Stage.State(), "routes", at .. ": the bank opens")
		local ready, why = w.Route.Ready()
		T.eq(tostring(ready) .. " " .. tostring(why), "false solving", at .. ": Route.Ready")
		w.Stage.Press()
		T.eq(w.pickups, 0, at .. ": a press moves nothing yet")
		Settle()
		local new = w.Route.Kept(TAILORING).plan
		T.ok(new ~= old, at .. ": worked out anew")
		if cause[3] then T.ok(Needs() ~= needs, at .. ": (and it needs something else)") end
		-- (What the page asks for: the same plan, and nothing more to solve.)
		local solves = w.work["Solver.Plan"]
		local page, whyNot = w.Route.Get(TAILORING)
		T.eq(page, new, at .. ": the Route page shows this plan")
		T.eq(tostring(whyNot) .. " " .. tostring(page.stale), "nil nil", at .. ": as the present one")
		Settle()
		T.eq(w.work["Solver.Plan"], solves, at .. ": no further solve")
		-- (An item the queue doesn't take: all that is needed of it is the route's.)
		local item, n = Pick(TAILORING, 1, function(id) return (w.Queue.Needs()[id] or 0) == 0 end)
		Put(6, item, n)
		Told()
		T.eq(w.Stage.State(), "ready", at .. ": then ready")
		local plan = w.Stage.Plan()
		T.eq(plan.depositsOff, nil, at .. ": deposits are on")
		T.eq(N(plan.withdraw, item) .. " " .. N(plan.deposit, w.junk[1]), n .. " 5", at .. ": what the new route needs, and what nothing needs")
		T.eq(Queued(), queue, at .. ": the queue is as it was")
		T.eq(w.pickups .. " " .. Held(true, w.junk[1]), "0 5", at .. ": and what is held")
		Clean()
	end

	-- (The skill as the client moves it: the list, the open profession, the event. w.SetSkill would forget the routes too.)
	local w = World()
	Put(0, w.junk[1], 5)
	Told()
	local old, solves = w.Route.Kept(TAILORING).plan, w.work["Solver.Plan"]
	w.Learn(TAILORING, 41, 75)
	w.ns.state.skill = 41
	w.Fire("SKILL_LINES_CHANGED")
	T.eq((w.Route.SkillOf(TAILORING)), 41, "(the skill rose)")
	OpenBank()
	T.run(1)
	T.eq(w.Stage.State(), "ready", "a plain skill gain: ready at once")
	Settle()
	T.eq(w.work["Solver.Plan"], solves, "nothing solved")
	T.eq(w.Route.Kept(TAILORING).plan, old, "the same route")
	T.eq(w.Stage.Plan().depositsOff, nil, "deposits are on")
	T.eq(N(w.Stage.Plan().deposit, w.junk[1]), 5, "and the material goes")
end)

-- FAULT: the run carried on by the plan of before; or stopped by a page that only reads.
T.case("S23 the queue, a route or an alt's list changes in a run: the move on its way lands, then changed; reads don't stop it", function()
	-- (Four stacks to deposit, in slot order; the last is a material some recipe could use. The first is on its way.)
	local function Begin()
		local w = World()
		local spell, item = Unused()
		for i = 1, 3 do Put(0, w.junk[i], 5) end
		Put(0, item, 5)
		Visit()
		T.eq(#w.Stage.Plan().moves, 4, "(four moves)")
		T.eq(w.Stage.Plan().moves[4].item, item, "(that one last)")
		w.Stage.Press()
		T.run(0.1)
		T.eq(w.pickups, 2, "(the first is on its way)")
		return w, item, spell
	end
	-- (keeps: the change asks for the last one.)
	local CHANGES = {
		{ "a recipe queued", function(w, _, spell) w.Queue.Add(spell, 1) end, keeps = true },
		{ "an alt's list", function(_, item) AltList(item) end, keeps = true },
		{ "a route forgotten", function(w)
			w.Calc.Forget()
			w.Route.Forget("prices")
		end },
		{ "new prices, no word to Stage", function(w) w.Calc.Forget() end },
		{ "a route worked out anew", function(w) T.ok(w.Route.Solve(TAILORING), "(solved)") end },
	}
	for _, c in ipairs(CHANGES) do
		local at = c[1]
		local w, item, spell = Begin()
		local S = w.Stage
		c[2](w, item, spell)
		Frames(30)
		T.eq(w.pickups, 2, at .. ": no further move")
		T.eq(Held(false, w.junk[1]), 5, at .. ": the one on its way landed")
		T.eq(w.cursor, nil, at .. ": nothing on the cursor")
		local last = S.Last()
		T.eq(tostring(last and last.ok) .. " " .. tostring(last and last.why), "false changed", at .. ": the result")
		T.eq(last.done .. " of " .. last.all, "1 of 4", at .. ": how far it was")
		Settle()
		T.eq(S.State(), "ready", at .. ": ready for the next press")
		T.eq(N(S.Plan().deposit, item), c.keeps and 0 or 5, at .. ": the last one, in a fresh plan")
		S.Press()
		Frames(30)
		T.eq(S.Last().ok, true, at .. ": the next run, to its end")
		T.eq(Held(true, item), c.keeps and 5 or 0, at .. ": the last one, after it")
		T.eq(Held(false, w.junk[2]) + Held(false, w.junk[3]), 10, at .. ": the others are in the bank")
		Clean()
	end

	local w = Begin()
	local S = w.Stage
	for _ = 1, 20 do
		S.State()
		S.Plan()
		S.Progress()
		w.Route.Ready()
		w.Route.Get(TAILORING, true)
		w.Route.Needs(true)
		w.Route.Uses()
		w.Route.Later(TAILORING)
		w.Queue.List()
		w.Queue.Needs()
		w.ns.WorkLists.For()
		-- (The counts, and the game's skill list told with nothing changed.)
		w.ns.Store.version = w.ns.Store.version + 1
		S.Changed()
		w.Fire("SKILL_LINES_CHANGED")
		Frames(0.1)
	end
	Frames(30)
	local last = S.Last()
	T.eq(tostring(last and last.ok) .. " " .. tostring(last and last.why), "true nil", "only read: the result")
	T.eq(last.done .. " of " .. last.all, "4 of 4", "only read: all of it")
	Clean()
end)

-- FAULT: every route entry left to Route.Needs, whether a kept route has its step or not; or counted there and here.
T.case("S24 a queued route entry with no kept route, and one whose step the route no longer has: withdrawn, once", function()
	-- (Two stacks, each the whole need: one comes.)
	local function Comes(item, need, at)
		T.eq(N(W.Stage.Plan().withdraw, item), need, at .. ": what it takes, once")
		W.Stage.Press()
		Frames(20)
		Settle()
		T.eq(Held(true, item) .. " " .. Held(false, item), need .. " " .. need, at .. ": pressed: one stack in the bags, one in the bank")
		T.eq(N(W.Stage.Plan().withdraw, item), 0, at .. ": and no more after it")
		Clean()
	end
	local w = World{ cold = true, solver = function() error("(no route: the test's)") end }
	local m = w.Calc.Materials(BOLTS)[1]
	w.Queue.Add(BOLTS, 2, { route = { line = TAILORING, from = 40, to = 60 } })
	Put(6, m[1], 2 * m[2])
	Put(6, m[1], 2 * m[2])
	Visit()
	ERRORS = {}
	T.eq(#w.Route.KeptLines(), 0, "(no route is kept)")
	Comes(m[1], 2 * m[2], "no kept route")
	ERRORS = {}

	w = World()
	local spell, item, each = Unused()
	for _, st in ipairs(w.Route.Kept(TAILORING).plan.steps) do T.ok(st.spell ~= spell, "(no step of the route)") end
	w.Queue.Add(spell, 2, { route = { line = TAILORING, from = 100, to = 120 } })
	Put(6, item, 2 * each)
	Put(6, item, 2 * each)
	Visit()
	T.eq(#w.Route.KeptLines(), 1, "(a route is kept)")
	Comes(item, 2 * each, "a step the route no longer has")
end)

-- FAULT: the account's tabs read again for every plan.
T.case("S25 the account bank: not read on other bags' events or a lock's, read again on its own", function()
	local w = World()
	local item, n = Pick(TAILORING, 3)
	w.size[15] = 10
	Put(15, item, n - 1)
	Visit()
	local function There()
		for _, l in ipairs(w.Stage.Plan().left) do if l.item == item and l.why == "accountBank" then return l.count end end
		return 0
	end
	T.eq(There(), n - 1, "what lies there")
	T.ok((w.looks[15] or 0) > 0, "(it was read)")
	-- (Store.lua reads the bags and every bank for its own counts on the next frame after these two, ruling 1 of 2026-12-26: its one
	-- look at each slot, and two at the tab's size. The plan's own look is none, as before.)
	local STORES = { BAG_UPDATE_DELAYED = 2 + w.size[15], PLAYERBANKSLOTS_CHANGED = 2 + w.size[15] }
	for _, e in ipairs({ { "ITEM_LOCK_CHANGED", 0, 1 }, { "ITEM_LOCK_CHANGED", 6, 1 }, { "BAG_UPDATE", 0 }, { "BAG_UPDATE", 6 }, { "BAG_UPDATE_DELAYED" }, { "PLAYERBANKSLOTS_CHANGED", 1 } }) do
		local plans = w.work["StagePlan.Plan"]
		w.looks = {}
		w.Fire(e[1], e[2], e[3])
		T.run(0)
		T.eq(There(), n - 1, e[1] .. " " .. tostring(e[2]) .. ": still named")
		T.eq(w.looks[15] or 0, STORES[e[1]] or 0, e[1] .. " " .. tostring(e[2]) .. ": not read for the plan")
		if e[1] ~= "BAG_UPDATE" then T.ok(w.work["StagePlan.Plan"] > plans, "(" .. e[1] .. ": a fresh plan all the same)") end
	end
	Put(15, item, 1)
	w.looks = {}
	w.Fire("BAG_UPDATE", 15)
	w.Fire("BAG_UPDATE_DELAYED")
	T.eq(There(), n, "its own event: read again")
	T.ok((w.looks[15] or 0) > 0, "(read)")
	-- (Changed while the bank was closed, by another character, no event told: read as it opens.)
	CloseBank()
	w.slots["15:2"] = nil
	Visit()
	T.eq(There(), n - 1, "the bank opened again: read again")
	Clean()
end)

-- FAULT: a slot without info taken for a free one (Scan asking GetContainerItemInfo alone).
T.case("S26 an item with an ID and no info yet: its slot isn't free, and once the info is there the button works", function()
	-- (In the bags: the first slot is such a one, the last is free, two materials are needed. What lies in the first may go.)
	local w = World()
	local S, JUNK = w.Stage, w.junk[1]
	local first, a = Pick(TAILORING, 2)
	local second, b = Pick(TAILORING, 2, function(id) return id ~= first end)
	local hidden = Put(0, JUNK, 5, { unread = true })
	Fill(0)
	w.slots["0:16"] = nil
	Put(6, first, a)
	Put(6, second, b)
	Visit()
	T.eq(tostring(C_Container.GetContainerItemInfo(0, 1)) .. " " .. tostring(C_Container.GetContainerItemID(0, 1)), "nil " .. JUNK, "(an ID and no info)")
	T.eq(S.State(), "ready", "in the bags: room for one of two")
	local plan = S.Plan()
	T.eq(plan.freeBags.before, 1, "in the bags: free slots")
	T.eq(#plan.moves .. " " .. #plan.left, "1 1", "in the bags: one moves, one is named")
	T.eq(plan.moves[1].toBag .. ":" .. plan.moves[1].toSlot, "0:16", "in the bags: it goes to the free slot")
	T.eq(plan.left[1].why, "noSpace", "in the bags: why the other stays")
	S.Press()
	Frames(20)
	Settle()
	T.eq(w.pickups .. " " .. tostring(S.Last() and S.Last().ok), "2 true", "in the bags, pressed: the one move, to its end")
	T.eq(S.State(), "noSpace", "in the bags: no room for the other")
	hidden.unread = nil
	Told()
	T.eq(S.State(), "ready", "in the bags, the info there, a bag event: ready")
	S.Press()
	Frames(20)
	Settle()
	T.eq(Held(true, first) .. " " .. Held(true, second) .. " " .. Held(false, JUNK), a .. " " .. b .. " 5", "in the bags, pressed again: both came, and that item went")
	T.eq(S.State(), "nothing", "in the bags: nothing left")
	Clean()

	-- (In the bank: full but for such a slot. Once it is read, its stack has room for the deposit.)
	w = World()
	S = w.Stage
	Put(0, JUNK, 5)
	hidden = Put(6, JUNK, 3, { unread = true })
	Fill(6)
	Fill(7)
	Visit()
	T.eq(S.State(), "noSpace", "in the bank: no room")
	plan = S.Plan()
	T.eq(plan.freeBank.before .. " " .. #plan.moves, "0 0", "in the bank: no free slot, no move")
	S.Press()
	Frames(5)
	T.eq(w.pickups, 0, "in the bank: a press moves nothing")
	CloseBank()
	hidden.unread = nil
	Visit()
	T.eq(S.State(), "ready", "in the bank, the info there, opened again: ready")
	S.Press()
	Frames(20)
	Settle()
	T.eq(Held(true, JUNK) .. " " .. Held(false, JUNK), "0 8", "in the bank, pressed: on the stack that was there")
	Clean()
end)

-- The state and its whole plan as one word.
local function Word()
	local plan = W.Stage.Plan()
	local out = { W.Stage.State(), tostring(plan and plan.depositsOff) }
	for _, m in ipairs(plan and plan.moves or {}) do
		out[#out + 1] = ("%s %d x %d %d:%d > %d:%d"):format(m.kind, m.item, m.count, m.fromBag, m.fromSlot, m.toBag, m.toSlot)
	end
	for _, l in ipairs(plan and plan.left or {}) do out[#out + 1] = "left " .. l.item .. " " .. l.why end
	return table.concat(out, ", ")
end

-- FAULT: Store.lua's second look at the bank (its tabs weren't ready at the first) raises its version and tells nobody: the
-- strip keeps what was so by the counts of the visit before.
T.case("S27 stopped by the closing bank, opened again, the tabs ready after 0.5 s: the strip has the fresh plan, and a run isn't ended by it", function()
	local BY_HAND = 3755   -- (a Tailoring recipe that takes bolts)
	local w, S, bolts, drawn
	local function Counted() return w.ns.Store.Count(BOLT, true).mine end
	-- The bolts come to the bags, and the bank closes before Store.lua has read it again: they are in both of its counts. (It reads
	-- on the next frame, ruling 1 of 2026-12-26, so the close is in the frame of the bolts' own events, no longer up to 0.05 s
	-- after.) Then it opens, with no slots told for 0.5 s and no event when they are.
	local function Again()
		w = World()
		S, bolts, drawn = w.Stage, nil, nil
		for _, m in ipairs(w.Calc.Materials(BY_HAND)) do if m[1] == BOLT then bolts = m[2] end end
		T.ok(bolts, "(the recipe takes bolts)")
		w.Queue.Add(BY_HAND, 1)
		Put(6, BOLT, bolts)
		for i = 1, 5 do Put(0, w.junk[i], 5) end
		Visit()
		T.eq(S.Plan().moves[1].item .. " of " .. #S.Plan().moves, BOLT .. " of 6", "(the bolts first, then five deposits)")
		local world, fire = w, w.Fire
		world.Fire = function(event, ...)
			fire(event, ...)
			if event == "BAG_UPDATE_DELAYED" and world.open and Held(true, BOLT) > 0 then
				world.open = false
				fire("BANKFRAME_CLOSED")
			end
		end
		S.Press()
		for _ = 1, 40 do
			if not world.open then break end
			T.run(0.05)
		end
		world.Fire = fire
		T.eq(world.open, false, "(closed as the bolts came)")
		Settle()
		T.eq(S.Last() and S.Last().why, "bankClosed", "(the closing bank stopped it)")
		T.eq(Held(true, BOLT) .. " " .. Counted(), bolts .. " " .. 2 * bolts, "(the bolts are in the bags, and counted twice)")
		-- (What the strip does: it asks when it is told, and never else.)
		S.OnChange(function() drawn = Word() end)
		w.size[6], w.size[7] = 0, 0
		local mine = w
		C_Timer.After(0.5, function() mine.size[6], mine.size[7] = 10, 10 end)
		w.pickups = 0
		OpenBank()
	end

	Again()
	Frames(0.3)
	T.eq(drawn, "notReady, nil", "no slots told yet: drawn")
	Frames(5)
	T.eq(Counted(), bolts, "(the late read put the count right)")
	local was = drawn
	w.ns.Store.version = w.ns.Store.version + 1   -- (nothing kept, nobody told)
	T.eq(was, Word(), "what the strip shows, against a fresh plan")
	T.eq(S.State(), "ready", "and that is ready")
	T.eq(w.pickups, 0, "all without a press")
	Clean()

	-- (Pressed between the tabs' slots and the late read.)
	Again()
	Frames(0.6)
	T.eq(S.State() .. " " .. Counted(), "ready " .. 2 * bolts, "(ready, and not read yet)")
	local all = #S.Plan().moves
	T.ok(all >= 3, "(moves enough to be under way at the read: " .. all .. ")")
	S.Press()
	Frames(0.2)
	T.eq(S.State() .. " " .. Counted(), "moving " .. bolts, "the late read comes while it moves, and it goes on")
	Frames(30)
	local last = S.Last()
	T.eq(tostring(last.ok) .. " " .. tostring(last.why), "true nil", "the result")
	T.eq(last.done .. " of " .. last.all, all .. " of " .. all, "to its end")
	Clean()
end)

-- FAULT: the tries counted on from the visit before (after five failures no visit asks again until a read works); a retry of the
-- visit before that still runs, beside the new visit's own.
T.case("S28 the bank's tabs not ready: each visit asks again by itself, five times at most, and an earlier visit's retry does nothing", function()
	-- Store.lua's own looks at a bank tab without slots, by the seconds since `from` (one each time it asks), and its calls of
	-- Stage.Changed. (Stage.lua looks and calls too: told apart by the file.)
	local function Watch(w)
		local saw = { looks = {}, told = 0, from = GAME.now }
		local function ByStore()
			local info = debug.getinfo(3, "S")   -- (who called the function that asks this)
			return info ~= nil and info.source:find("Store.lua", 1, true) ~= nil
		end
		local slots, changed = C_Container.GetContainerNumSlots, w.Stage.Changed
		C_Container.GetContainerNumSlots = function(bag)
			if bag >= 6 and ByStore() and Size(bag) == 0 then saw.looks[#saw.looks + 1] = ("%.1f"):format(GAME.now - saw.from) end
			local n = slots(bag)
			return n
		end
		w.Stage.Changed = function()
			if ByStore() then saw.told = saw.told + 1 end
			changed()
		end
		function saw.Again() saw.looks, saw.told, saw.from = {}, 0, GAME.now end
		function saw.Looks() return table.concat(saw.looks, " ") end
		function saw.Done() C_Container.GetContainerNumSlots, w.Stage.Changed = slots, changed end
		return saw
	end
	local SIX = "0.2 0.7 1.2 1.7 2.2 2.7"   -- the first read and five retries
	local w, saw, item, n
	local function Counted(id) return w.ns.Store.Count(id, true).bank end
	-- Needed: all but one of `item` in the account's tab.
	local function New()
		w = World()
		item, n = Pick(TAILORING, 3)
		w.size[15] = 10
		Put(15, item, n - 1)
		Told()
		saw = Watch(w)
	end

	-- (a) A visit whose tabs never get ready; at the next one only the account's is late.
	New()
	local other, b = Pick(TAILORING, 2, function(id) return id ~= item end)
	Put(6, other, b)
	w.size[6], w.size[7], w.size[15] = 0, 0, 0
	saw.Again()
	OpenBank()
	Frames(6)
	T.eq(saw.Looks(), SIX, "a visit without ready tabs: the read, then five retries")
	T.eq(w.Stage.State(), "notReady", "(and the button says so)")
	CloseBank()
	T.eq(Counted(item) .. " " .. Counted(other), "0 0", "(nothing counted yet)")
	local drawn
	w.Stage.OnChange(function() drawn = Word() end)
	w.size[6], w.size[7] = 10, 10
	local mine = w
	C_Timer.After(0.4, function() mine.size[15] = 10 end)
	saw.Again()
	OpenBank()
	Frames(0.3)
	T.eq(saw.Looks(), "0.2", "the next visit: the first read is too early")
	T.ok(drawn and not drawn:find("accountBank", 1, true), "(drawn without the account's: " .. tostring(drawn) .. ")")
	Frames(5)
	T.eq(Counted(item) .. " " .. Counted(other), (n - 1) .. " " .. b, "a retry came: the counts are new")
	T.eq(saw.Looks() .. ", told " .. saw.told, "0.2, told 1", "one retry was enough, and Stage heard of it")
	T.ok(drawn:find("left " .. item .. " accountBank", 1, true), "the plan is new, the account's is named: " .. drawn)
	local was = drawn
	w.ns.Store.version = w.ns.Store.version + 1   -- (nothing kept, nobody told)
	T.eq(was, Word(), "what the strip shows, against a fresh plan")
	T.eq(w.pickups, 0, "all without a press")
	saw.Done()
	Clean()

	-- (b) Five failures, then opened again: five new tries, not more.
	New()
	w.size[6], w.size[7], w.size[15] = 0, 0, 0
	for visit = 1, 3 do
		saw.Again()
		OpenBank()
		T.run(10)
		T.eq(saw.Looks(), SIX, "visit " .. visit .. ": the read and five retries, not more")
		T.eq(saw.told, 0, "visit " .. visit .. ": nothing read, nothing told")
		CloseBank()
		T.eq(saw.Looks(), SIX, "visit " .. visit .. ": none once it is closed")
	end
	saw.Done()
	Clean()

	-- (c) Closed and opened again within the half second: the retry due at 0.7 is the earlier visit's.
	local function Twice()
		New()
		w.size[15] = 0
		saw.Again()
		OpenBank()
		T.run(0.3)
		T.eq(saw.Looks(), "0.2", "(read once, a retry pending)")
		w.open = false
		w.Fire("BANKFRAME_CLOSED")
		T.run(0.1)
		OpenBank()
	end
	Twice()
	T.run(10)
	T.eq(saw.Looks(), "0.2 0.6 1.1 1.6 2.1 2.6 3.1", "opened again at 0.4, never ready: the new visit's read and five retries alone")
	T.eq(saw.told, 0, "never ready: nothing told")
	saw.Done()
	Clean()
	-- (Ready between the new visit's first read and the old retry: that one could read it now.)
	Twice()
	T.run(0.25)
	w.size[15] = 10
	T.run(0.3)
	T.eq(saw.Looks(), "0.2 0.6", "ready at 0.65: the looks before")
	T.eq(Counted(item) .. ", told " .. saw.told, "0, told 0", "at 0.95: the old retry neither read nor told Stage")
	T.run(0.3)
	T.eq(Counted(item) .. ", told " .. saw.told, (n - 1) .. ", told 1", "at 1.25: the new visit's retry did both")
	T.run(10)
	T.eq(saw.told, 1, "and only once")
	saw.Done()
	Clean()
end)

End()
return T.done()
