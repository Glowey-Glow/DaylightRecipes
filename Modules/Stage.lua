-- Stage Materials (CLAUDE_TEAM/STAGE_MATERIALS.md): at the character's bank, what the routes and the queue need comes to the
-- bags, and the crafting materials nothing needs go to the bank. This file reads the slots, the needs and what may go;
-- StagePlan.lua plans the moves, StageMover.lua makes them, UI/StageStrip.lua shows the button.
--
--   Stage.Open()              the character's bank is open and its tabs are read
--   Stage.State()             "off" (the setting), "closed", "moving", "combat", "notReady", "routes" (a route is being worked
--                             out), "ready", "noSpace" (something to move, nothing fits), "nothing"; the first that is so
--   Stage.Plan()              the plan as things are now (StagePlan.lua; the running one while it moves), or nil
--   Stage.Press()             starts it, from a fresh plan: true when it began. Stops a running one
--   Stage.Progress()          moves done, moves in all, while it moves; else nil
--   Stage.Last()              the last run's result at this visit (StageMover's onDone), or nil
--   Stage.OnChange(fn)        fn() when any of it may have changed, at most once a frame
--   Stage.Changed()           something it reads changed (the setting, the queue, a route, the counts). A run whose routes, queue
--                             or alts' lists aren't as planned any more ends after the present move ("changed")
--
-- Needed: Route.Needs(true) of every kept route and what the queue's other entries take (a route entry too when no kept
-- route has its step), less all that is in the bags. To
-- deposit: MayDeposit below. With a route that couldn't be worked out, or no professions list yet, it only withdraws. A
-- character with no professions needs nothing: it deposits.
-- Away from the character's bank, or with the setting off, it hears two events and does nothing on them. No polling: tabs
-- that don't tell their slots yet are asked again TRIES times (as Store.lua's ReadBank does), and by the bags' events.
local _, ns = ...
if not ns.ok then return end

local Stage = {}
ns.Stage = Stage

Stage.RETRY, Stage.TRIES = 0.5, 5   -- seconds between two looks at tabs not ready yet, and how many

local REAGENT_BAG = 5       -- (Enum.BagIndex.ReagentBag)
local TRADE_GOODS = 7       -- (Enum.ItemClass.Tradegoods)
-- Explosives and devices are Consumables in Forever, class 0 (0:0 "Explosives", 0:14 "Device": itemsubclass.csv,
-- 1.60.1.71542), so the class test alone keeps them out. The obsolete Trade Goods ones, 7:2 "Explosives (OBSOLETE)" and
-- 7:3 "Devices (OBSOLETE)", are kept out too: item.csv still has five items in 7:2 (215127, 215168, 221325, 233985,
-- 233986), none in 7:3.
local USED = { [2] = true, [3] = true }
local EMPTY = {}

local listeners = {}
local live = false          -- at the bank with the setting on: LIVE's events are heard
local queued, retrying, tries = false, false, 0
local kept                  -- { state, plan, store, route (the versions it was made at) } until something changes
local running, done, all    -- the plan being moved, and how far it is
local last
local failed = false        -- a route's solve failed at this visit
local account               -- { bags, items = { [item] = count } }: the Account Bank's tabs as last read (InAccount), or nil
local basis                 -- what the running plan was made from (Basis)

-----------------------------------------------------------------------------------------------
-- Where it is
-- ---------------------------------------------------------------------------------------------

local function On() return ns.Get("stageMaterials") ~= false end

local function Moving() return ns.StageMover ~= nil and ns.StageMover.Running() end

local function BankType(name) return Enum and Enum.BankType and Enum.BankType[name] end

local function CanView(kind)
	local view = C_Bank and C_Bank.CanViewBank
	return kind ~= nil and (not view or view(kind) == true)
end

local function IsOpen()
	local S = ns.Store
	return S ~= nil and S.BankOpen ~= nil and S.BankOpen() == true and CanView(BankType("Character"))
end

-- The character's tabs, or nil while one doesn't tell its slots yet. (None at all: believed after the last try.)
local function Tabs()
	local list = ns.Store.BankBags(BankType("Character"))
	if not list[1] and tries < Stage.TRIES then return nil end
	for _, bag in ipairs(list) do
		if (C_Container.GetContainerNumSlots(bag) or 0) == 0 then return nil end
	end
	return list
end

function Stage.Open() return IsOpen() and Tabs() ~= nil end

-- ---------------------------------------------------------------------------------------------
-- What the plan is made from
-- ---------------------------------------------------------------------------------------------

local function IsQuest(bag, slot)
	local get = C_Container.GetContainerItemQuestInfo
	local info = get and get(bag, slot)
	return type(info) == "table" and (info.isQuestItem or info.questID ~= nil) or false
end

-- A container's stacks and free slots into `side`. Only a bag for any item (family 0) has free slots to plan with.
-- quests: gets the materials seen there as quest items.
local function Scan(side, bag, quests)
	local C = C_Container
	local family
	if C.GetContainerNumFreeSlots then family = select(2, C.GetContainerNumFreeSlots(bag)) end
	local plain = bag ~= REAGENT_BAG and (family or 0) == 0
	local materials = quests and ns.Store.Reagents() or EMPTY
	for slot = 1, C.GetContainerNumSlots(bag) or 0 do
		local info = C.GetContainerItemInfo(bag, slot)
		local item = info and info.itemID
		if item then
			side.slots[#side.slots + 1] = { bag = bag, slot = slot, item = item, count = info.stackCount or 1,
				locked = info.isLocked and true or false, special = not plain or nil }
			if materials[item] and IsQuest(bag, slot) then quests[item] = true end
		elseif plain and not (C.GetContainerItemID and C.GetContainerItemID(bag, slot)) then
			-- (An item whose info isn't there yet is no free slot.)
			side.free[#side.free + 1] = { bag = bag, slot = slot }
		end
	end
end

local function Target()
	local out, R, Q = {}, ns.Route, ns.Queue
	for item, e in pairs(R and R.Needs and R.Needs(true) or EMPTY) do out[item] = e.need end
	for item, n in pairs(Q and Q.Needs and Q.Needs(true) or EMPTY) do out[item] = (out[item] or 0) + n end
	return out
end

-- Every item something still uses, in any amount: { [item] = true }, and in line for the bags: the queue's, then the
-- routes' nearest steps. (An unlearned profession's queue entries too: they may come back.)
local function InUse()
	local out, order = {}, {}
	local function Put(item)
		if out[item] then return end
		out[item] = true
		order[#order + 1] = item
	end
	local function Materials(spell)
		for _, m in ipairs(ns.Calc.Materials(spell)) do Put(m[1]) end
	end
	for _, e in ipairs(ns.Queue and ns.Queue.List and ns.Queue.List() or EMPTY) do Materials(e.spell) end
	if ns.Route and ns.Route.Uses then
		local uses, line = ns.Route.Uses()
		for _, item in ipairs(line or EMPTY) do Put(item) end
		for item in pairs(uses) do out[item] = true end
	end
	-- (What another character asked this one for and hasn't been mailed; to craft: what it is made of too.)
	local W = ns.WorkLists
	for _, l in ipairs(W and W.For and W.For() or EMPTY) do
		for _, i in ipairs(l.closed and EMPTY or l.items) do
			if i.want > math.max(i.sent or 0, i.got or 0) then
				Put(i.item)
				if l.kind == "craft" and i.spell then Materials(i.spell) end
			end
		end
	end
	return out, order
end

-- The test for what may go to the bank, beside what is in use: a material of some recipe, by the client's own class Trade
-- Goods (7; explosives and devices are class 0) and none of its obsolete explosives or devices, no tool, no quest item.
local function MayDeposit(quests)
	local materials, tools = ns.Store.Reagents(), {}
	for _, items in pairs(ns.ToolItems or EMPTY) do
		for _, item in ipairs(items) do tools[item] = true end
	end
	return function(item)
		if not materials[item] or tools[item] or quests[item] then return false end
		local get = C_Item and C_Item.GetItemInfoInstant
		if not get then return false end
		local class, sub = select(6, get(item))
		return class == TRADE_GOODS and not USED[sub]
	end
end

local function StackOf(item)
	local get = C_Item and C_Item.GetItemMaxStackSizeByID
	return get and get(item) or nil
end

-- What of `target` the Account Bank holds. Its tabs are read once, and again only after they changed (OnEvent) or while one
-- doesn't tell its slots yet.
local function InAccount(target)
	local out, kind = {}, BankType("Account")
	if not CanView(kind) then return out end
	local seen = account
	if not seen then
		seen = { bags = {}, items = {} }
		local whole = true
		for _, bag in ipairs(ns.Store.BankBags(kind)) do
			local slots = C_Container.GetContainerNumSlots(bag) or 0
			seen.bags[bag] = true
			if slots == 0 then whole = false end
			for slot = 1, slots do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				local item = info and info.itemID
				if item then seen.items[item] = (seen.items[item] or 0) + (info.stackCount or 1) end
			end
		end
		-- (No tab at all: asked again too, it costs nothing.)
		account = whole and next(seen.bags) and seen or nil
	end
	for item, n in pairs(seen.items) do
		if target[item] then out[item] = n end
	end
	return out
end

local function Work(tabs)
	local R = ns.Route
	local ready, why = true, nil
	if R and R.Ready then ready, why = R.Ready() end
	local bags, bank, quests = { slots = {}, free = {} }, { slots = {}, free = {} }, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do Scan(bags, bag, quests) end
	Scan(bags, REAGENT_BAG, quests)
	for _, bag in ipairs(tabs) do Scan(bank, bag) end
	local target = Target()
	local protected, order = InUse()
	for item in pairs(target) do protected[item] = true end
	-- (A failed solve keeps deposits off until the bank opens again, also when a later try works. A professions list the
	-- game hasn't given is no failed solve: once it is there, deposits are on.)
	local Ch = ns.Character
	if why == "failed" and not (Ch and Ch.Ready and not Ch.Ready()) then failed = true end
	local plan = ns.StagePlan.Plan({ bags = bags, bank = bank, target = target, order = order, protected = protected,
		mayDeposit = MayDeposit(quests), stackOf = StackOf, depositsOff = (failed or not ready) and "routes" or nil,
		account = InAccount(target) })
	local state = plan.moves[1] and "ready" or "nothing"
	if not ready and why ~= "failed" then
		state = "routes"
	elseif state == "nothing" then
		for _, l in ipairs(plan.left) do
			if l.why == "noSpace" then state = "noSpace" end
		end
	end
	return state, plan
end

-- The state and its plan, as things are now.
local function Look()
	if not On() then return "off" end
	if not IsOpen() then return "closed" end
	if Moving() then return "moving", running end
	if InCombatLockdown() then return "combat" end
	local S, R = ns.Store, ns.Route
	if not (kept and kept.store == S.version and kept.route == (R and R.version)) then
		kept = nil
		local tabs = Tabs()
		if not tabs then return "notReady" end
		local state, plan = Work(tabs)
		-- (The versions after it: reading the routes can move theirs.)
		kept = { state = state, plan = plan, store = S.version, route = R and R.version }
	end
	return kept.state, kept.plan
end

-- ---------------------------------------------------------------------------------------------
-- What moves it
-- ---------------------------------------------------------------------------------------------

local OPENING = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }
-- (BAG_UPDATE names its bag, account tabs too: BankFrameTemplates.lua:624-629. Heard for those alone.)
local LIVE = { "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
	"PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local frame = CreateFrame("Frame")

local function Listen(on)
	if live == on then return end
	live = on
	for _, e in ipairs(LIVE) do pcall(on and frame.RegisterEvent or frame.UnregisterEvent, frame, e) end
	-- (No further route is worked out for it.)
	if not on and ns.Route and ns.Route.WarmAll then ns.Route.WarmAll(false) end
end

local function Tick()
	queued = false
	Listen(On() and IsOpen())
	if live then
		local state = Look()
		if state == "routes" and ns.Route.WarmAll then
			ns.Route.WarmAll()
			kept = nil
		elseif state == "notReady" and not retrying and tries < Stage.TRIES then
			tries, retrying = tries + 1, true
			C_Timer.After(Stage.RETRY, function()
				retrying = false
				Stage.Changed()
			end)
		end
	end
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

local function Soon()
	if queued then return end
	queued = true
	C_Timer.After(0, Tick)
end

-- A word that differs once the routes, the queue or an alt's list ask for something else. Not the counts: the moves change those.
local function Basis()
	local R, Q, W = ns.Route, ns.Queue, ns.WorkLists
	local out = { R and R.Changes and R.Changes() or "", Q and Q.version or 0 }
	for _, l in ipairs(W and W.For and W.For() or EMPTY) do
		for _, i in ipairs(l.closed and EMPTY or l.items) do
			out[#out + 1] = table.concat({ tostring(l.id), tostring(l.kind), tostring(i.item), tostring(i.spell),
				i.want - math.max(i.sent or 0, i.got or 0) }, ":")
		end
	end
	return table.concat(out, ";")
end

function Stage.Changed()
	kept = nil
	-- (Switched off, or planned from what is no longer so, while it moves: the move under way lands first.)
	if Moving() then
		if not On() then
			ns.StageMover.Stop("stopped", true)
		elseif Basis() ~= basis then
			ns.StageMover.Stop("changed", true)
		end
	end
	if live or (On() and IsOpen()) then Soon() end
end

function Stage.OnChange(fn)
	if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

function Stage.State() return (Look()) end

function Stage.Plan() return (select(2, Look())) end

function Stage.Last() return last end

function Stage.Progress()
	if running then return done, all end
	return nil
end

local function Stepped(n)
	done = n
	-- (Before the next move: a list or a price changes without a call of Stage.Changed.)
	if n < all and On() and Basis() ~= basis then ns.StageMover.Stop("changed", true) end
	Soon()
end

local function Ended(result)
	running, kept, last = nil, nil, result
	Soon()
end

function Stage.Press()
	if Moving() then
		ns.StageMover.Stop("stopped")
		return false
	end
	kept = nil
	local state, plan = Look()
	if state ~= "ready" then
		Soon()
		return false
	end
	running, done, all, basis = plan, 0, #plan.moves, Basis()
	local began = ns.StageMover.Start(plan, Ended, Stepped)
	if not began then running = nil end
	Soon()
	return began
end

for _, e in ipairs(OPENING) do pcall(frame.RegisterEvent, frame, e) end
frame:SetScript("OnEvent", function(_, event, bag)
	if event == "BANKFRAME_OPENED" then
		kept, last, tries, failed, account = nil, nil, 0, false, nil
		-- (Opened again with no word of a close: a new visit for the routes too, Route.WarmAll.)
		Listen(false)
		if On() then
			-- (Also when nothing was live: a solve still under way at the close may have failed since.)
			if ns.Route and ns.Route.WarmAll then ns.Route.WarmAll(false) end
			Soon()
		end
	elseif event == "BANKFRAME_CLOSED" then
		kept, account = nil, nil
		if live then Soon() end
		Listen(false)
	elseif event == "BAG_UPDATE" then
		-- (An account tab's: read again at the BAG_UPDATE_DELAYED that follows.)
		if account and account.bags[bag] then kept, account = nil, nil end
	elseif live then
		if event == "BANK_TABS_CHANGED" or event == "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED" then account = nil end
		-- (While it moves, the moves themselves tell.)
		kept = nil
		if not Moving() then Soon() end
	end
end)
