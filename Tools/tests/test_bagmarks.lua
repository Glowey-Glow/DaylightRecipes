-- Bag marks (BagMarks.lua): a profession icon on a bag or bank slot whose item a kept route or the
-- queue needs. What the player sees, on the real file: the mark on Daylight UI's bag slot (its Paint
-- "bagslot" and API.Attach holder), on the game's own bag and bank slots (their EventRegistry
-- callbacks, one frame later), the icon of the profession that needs the most, gone when the need
-- goes or the switch is off, and nothing of Daylight UI's without it.
-- luacheck: globals ADDON_ROOT C_Container EventRegistry ContainerFrameUtil_EnumerateContainerFrames
-- luacheck: globals ContainerFrameCombinedBags BankPanel
-- luacheck: globals EVENTS
-- luacheck: read globals T Fire NewObj UIParent
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local LINEN, WOOL, OTHER = 2589, 2592, 4306
local settings
local function Fresh(o)
	o = o or {}
	settings = { bagMarks = true }
	local ns = { ok = true, standalone = o.standalone }
	ns.Get = function(k) return settings[k] end
	ns.route = o.route or { [LINEN] = { need = 10, have = 2, lines = { [197] = 10 } } }
	ns.queue = o.queue or { [129] = { [LINEN] = 3, [WOOL] = 5 } }
	ns.Route = { Needs = function(cached) ns.cachedAsked = cached return ns.route end }
	ns.Queue = { NeedsByLine = function() return ns.queue end }
	ns.Tips = { LineIcon = function(line) return "icon-" .. line end }
	local holders = {}
	ns.API = { Attach = function(slot)
		holders[slot] = holders[slot] or NewObj("Frame", nil, slot)
		return holders[slot]
	end }
	ns.painted = {}
	ns.me = { Paint = function(kind, fn) ns.painted[kind] = fn return {} end }
	ns.holders = holders
	-- The game's bag and bank: one bag frame with two slots, a closed one, the bank panel with one.
	local function Button(bag, slot, bank)
		local b = NewObj("Button", nil, UIParent)
		if bank then
			b.GetBankTabID = function() return bag end
			b.GetContainerSlotID = function() return slot end
		else
			b.GetBagID = function() return bag end
			b.GetID = function() return slot end
		end
		return b
	end
	local function Frame(buttons, shown)
		local f = NewObj("Frame", nil, UIParent)
		f.shown = shown
		f.EnumerateValidItems = function()
			local i = 0
			return function() i = i + 1 if buttons[i] then return i, buttons[i] end end
		end
		return f
	end
	ns.bagButtons = { Button(0, 1), Button(0, 2) }
	ns.closedButtons = { Button(1, 1) }
	local open, closed = Frame(ns.bagButtons, true), Frame(ns.closedButtons, false)
	ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({ open, closed }) end
	ContainerFrameCombinedBags = nil
	ns.bankButton = Button(6, 3, true)
	BankPanel = NewObj("Frame", nil, UIParent)
	BankPanel.shown = false
	BankPanel.EnumerateValidItems = function()
		local done = false
		return function() if not done then done = true return ns.bankButton end end
	end
	ns.held = { ["0:1"] = LINEN, ["0:2"] = OTHER, ["1:1"] = LINEN, ["6:3"] = WOOL }
	C_Container = C_Container or {}
	C_Container.GetContainerItemID = function(bag, slot) return ns.held[bag .. ":" .. slot] end
	ns.callbacks = {}
	EventRegistry = { RegisterCallback = function(_, event, fn) ns.callbacks[event] = fn end }
	-- (Each case loads the file afresh: the earlier copies stop hearing the game.)
	for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
		EVENTS[e] = nil
	end
	load("BagMarks.lua", ns)
	Fire("PLAYER_LOGIN")
	return ns, ns.BagMarks
end

T.case("the needs: the route's and the queue's, the profession that needs the most", function()
	local _, BM = Fresh()
	T.eq(BM.Needed(LINEN), 197, "Linen Cloth: Tailoring's route needs 10, First Aid's queue 3: Tailoring")
	T.eq(BM.Needed(WOOL), 129, "Wool Cloth: First Aid's queue")
	T.eq(BM.Needed(OTHER), nil, "Copper Ore: nobody")
end)

T.case("the route is read from what is kept: nothing is worked out for a mark", function()
	local ns, BM = Fresh()
	BM.Needed(LINEN)
	T.eq(ns.cachedAsked, true, "Route.Needs(true): cached plans only")
end)

T.case("Daylight UI's bag slot: the needing profession's icon on its holder, an empty or unneeded slot none", function()
	local ns, BM = Fresh()
	local paint = ns.painted.bagslot
	T.ok(type(paint) == "function", "Paint bagslot registered at login")
	local slot, empty, other = NewObj("Button", nil, UIParent), NewObj("Button", nil, UIParent), NewObj("Button", nil, UIParent)
	paint(slot, {}, { bag = 0, slot = 1, itemID = LINEN })
	paint(empty, {}, { bag = 0, slot = 2 })
	paint(other, {}, { bag = 0, slot = 3, itemID = OTHER })
	local holder = ns.holders[slot]
	T.eq(BM.MarkOf(holder), 197, "Linen marked for Tailoring")
	local mark
	for _, r in ipairs(rawget(holder, "regs") or {}) do if r.kind == "Texture" then mark = r end end
	T.ok(mark and mark:IsShown(), "a texture shows on the holder")
	T.eq(mark:GetTexture(), "icon-197", "Tailoring's icon")
	T.eq(BM.MarkOf(ns.holders[empty]), nil, "an empty slot: no mark")
	T.eq(BM.MarkOf(ns.holders[other]), nil, "an item nothing needs: no mark")
	T.eq(rawget(slot, "regs"), nil, "nothing drawn on Daylight UI's own slot, only on its holder")
end)

T.case("the need goes: the mark on screen goes with the next draw; the switch off hides it, on shows it", function()
	local ns, BM = Fresh()
	local slot = NewObj("Button", nil, UIParent)
	ns.painted.bagslot(slot, {}, { itemID = WOOL })
	local holder = ns.holders[slot]
	T.eq(BM.MarkOf(holder), 129, "Wool marked")
	ns.queue = {}
	BM.Refresh()
	T.eq(BM.MarkOf(holder), nil, "queue emptied: the mark goes")
	ns.queue = { [129] = { [WOOL] = 2 } }
	BM.Refresh()
	T.eq(BM.MarkOf(holder), 129, "queued again: back")
	settings.bagMarks = false
	BM.Refresh()
	T.eq(BM.MarkOf(holder), nil, "Mark Materials in Bags off: hidden")
	settings.bagMarks = true
	BM.Refresh()
	T.eq(BM.MarkOf(holder), 129, "on again: shown")
end)

T.case("the game's bags: marked a frame after a bag opens, only the open bag, from the bag's own item", function()
	local ns, BM = Fresh()
	T.ok(type(ns.callbacks["ContainerFrame.OpenBag"]) == "function", "the game's OpenBag callback heard")
	ns.callbacks["ContainerFrame.OpenBag"](BM)
	T.eq(BM.MarkOf(ns.bagButtons[1]), nil, "not inside the game's opening")
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), 197, "bag 0 slot 1 (Linen): Tailoring")
	T.eq(BM.MarkOf(ns.bagButtons[2]), nil, "bag 0 slot 2 (Copper Ore): none")
	T.eq(BM.MarkOf(ns.closedButtons[1]), nil, "a closed bag: not painted")
	-- An item moved: BAG_UPDATE_DELAYED paints again.
	ns.held["0:1"], ns.held["0:2"] = OTHER, LINEN
	Fire("BAG_UPDATE_DELAYED")
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), nil, "moved away: gone")
	T.eq(BM.MarkOf(ns.bagButtons[2]), 197, "moved here: marked")
end)

-- (Audit OPT-A-5, 2026-12-17: every bag change walked every shown slot with the switch off.)
T.case("the switch off: bag changes walk no slot once no mark of ours shows", function()
	local ns, BM = Fresh()
	local walked = 0
	local was = C_Container.GetContainerItemID
	C_Container.GetContainerItemID = function(...) walked = walked + 1 return was(...) end
	ns.callbacks["ContainerFrame.OpenBag"](BM)
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), 197, "on: marked")
	T.ok(walked > 0, "on: the open bag's slots read")
	settings.bagMarks = false
	walked = 0
	Fire("BAG_UPDATE_DELAYED")
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), nil, "off: the mark on show cleared once")
	walked = 0
	Fire("BAG_UPDATE_DELAYED")
	ns.callbacks["ContainerFrame.OpenBag"](BM)
	T.run(0)
	T.eq(walked, 0, "off, nothing shown: no slot read")
	settings.bagMarks = true
	Fire("BAG_UPDATE_DELAYED")
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), 197, "on again: marked")
	C_Container.GetContainerItemID = was
end)

T.case("the game's bank: its page laid out, its slots marked", function()
	local ns, BM = Fresh()
	BankPanel.shown = true
	ns.callbacks["BankPanelMixin.PageInfoChanged"](BM, 1)
	T.run(0)
	T.eq(BM.MarkOf(ns.bankButton), 129, "bank tab 6 slot 3 (Wool): First Aid")
	BankPanel.shown = false
end)

T.case("without Daylight UI: no Paint asked, the game's bags still marked", function()
	local ns, BM = Fresh({ standalone = true })
	T.eq(ns.painted.bagslot, nil, "standalone: nothing of Daylight UI's")
	ns.callbacks["ContainerFrame.OpenBag"](BM)
	T.run(0)
	T.eq(BM.MarkOf(ns.bagButtons[1]), 197, "game bag marked")
end)

ContainerFrameUtil_EnumerateContainerFrames, BankPanel, EventRegistry = nil, nil, nil
return T.done()
