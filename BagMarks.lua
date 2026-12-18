-- Bag marks: a small round profession icon in the corner of a bag or bank slot holding a material
-- the worked-out routes (RoutePlan.lua's Route.Needs) or the crafting queue (Queue.lua) still use,
-- so it isn't sold or vendored by mistake. The icon is the profession that needs the most of it.
-- Professionally Lost's bag marks (its UI/NeededMarks.lua, by PinnoWasHere, used and changed with its
-- author's permission, 2026-12-04), on Glowey's Recipes' needs.
--
-- Where the marks go, all by events, never a hook on Daylight UI's or the game's frames:
--   * Daylight UI's bags, bank and alts' windows: me.Paint("bagslot") (API 1.3), our own texture on
--     the slot's API.Attach holder. Daylight UI paints after each fill of a slot.
--   * The game's own bags (Blizzard_UIPanels_Game ContainerFrame.lua): the game's callback
--     "ContainerFrame.OpenBag" (EventRegistry, run through securecallfunction, so nothing of ours
--     runs inside the game's opening of a bag) and BAG_UPDATE_DELAYED, then one frame later each
--     shown bag frame's EnumerateValidItems (bag and slot from GetBagID / GetID).
--   * The game's bank (BankFrameTemplates.lua BankPanelMixin): BANKFRAME_OPENED,
--     PLAYERBANKSLOTS_CHANGED, BAG_UPDATE_DELAYED and its "BankPanelMixin.PageInfoChanged" callback
--     (each tab or page it lays out), then one frame later BankPanel:EnumerateValidItems (bank tab
--     and slot from GetBankTabID / GetContainerSlotID).
-- Each slot's item is read from the game by bag and slot (C_Container.GetContainerItemID), not from
-- the game's own fill of the button, so it never matters which of the two runs first. Our textures
-- are kept in a table of ours by frame: nothing is written into the game's frames' tables.
-- The needs change on a route worked out, a queue change, a skill-up (ns.Changed draws): every slot
-- seen is painted again then, only while one is on screen. Setting "bagMarks" (on by default).
-- Combat: only textures of ours are shown, hidden and colored, which the game allows in a fight.
local _, ns = ...
if not ns.ok then return end
local API, me = ns.API, ns.me

local BM = {}
ns.BagMarks = BM

BM.SIZE = 14
-- (The game's round portrait mask: interface/characterframe/tempportraitalphamask.blp, file 130924 in
-- the client's listfile.)
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- A profession's icon when the game gives none for its line (Tips.LineIcon asks the game first):
-- the client's own icons (listfile 136241, 136247, 136249, 136243, 136240, 136244, 133971, 135966).
BM.ICONS = {
	[164] = "Interface\\Icons\\Trade_BlackSmithing", [165] = "Interface\\Icons\\Trade_LeatherWorking",
	[197] = "Interface\\Icons\\Trade_Tailoring", [202] = "Interface\\Icons\\Trade_Engineering",
	[171] = "Interface\\Icons\\Trade_Alchemy", [333] = "Interface\\Icons\\Trade_Engraving",
	[185] = "Interface\\Icons\\INV_Misc_Food_15", [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
}

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

function BM.On() return ns.Get("bagMarks") ~= false end

-- ---------------------------------------------------------------------------------------------
-- What is needed: itemID -> the skill line that needs the most of it
-- ---------------------------------------------------------------------------------------------

local needs = {}
local dirty = true

-- The materials the kept routes (cached only: nothing is solved here) and the queue still use:
-- { [itemID] = line }. A route's count is what is left of its steps above the live skill.
function BM.Compute()
	local out, most = {}, {}
	local function Put(item, line, n)
		if type(item) ~= "number" or type(line) ~= "number" or type(n) ~= "number" or n <= 0 then return end
		if not most[item] or n > most[item] then out[item], most[item] = line, n end
	end
	local Route = ns.Route
	if Route and type(Route.Needs) == "function" then
		local ok, t = pcall(Route.Needs, true)
		for item, e in pairs(ok and type(t) == "table" and t or {}) do
			for line, n in pairs(type(e) == "table" and type(e.lines) == "table" and e.lines or {}) do Put(item, line, n) end
		end
	end
	local Queue = ns.Queue
	if Queue and type(Queue.NeedsByLine) == "function" then
		local ok, t = pcall(Queue.NeedsByLine)
		for line, items in pairs(ok and type(t) == "table" and t or {}) do
			for item, n in pairs(type(items) == "table" and items or {}) do Put(item, line, n) end
		end
	end
	return out
end

-- The needs as last worked out (again first when something changed since).
function BM.Needs()
	if dirty then
		dirty = false
		needs = BM.Compute()
	end
	return needs
end

-- The skill line whose route or queue needs `item`, or nil.
function BM.Needed(item)
	if type(item) ~= "number" then return nil end
	return BM.Needs()[item]
end

local function LineIcon(line)
	local icon = ns.Tips and ns.Tips.LineIcon and ns.Tips.LineIcon(line) or nil
	return icon or BM.ICONS[line] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- ---------------------------------------------------------------------------------------------
-- Painting a slot
-- ---------------------------------------------------------------------------------------------

local marks = setmetatable({}, { __mode = "k" })   -- host frame -> our texture
local seen = setmetatable({}, { __mode = "k" })    -- host frame -> its item (false: empty)

-- Shows or hides the mark on `host` for `item`; true when it shows.
function BM.Paint(host, item)
	if type(host) ~= "table" then return false end
	seen[host] = item or false
	local line = BM.On() and BM.Needed(item) or nil
	local mark = marks[host]
	if not line then
		if mark then mark:Hide() end
		return false
	end
	if not mark then
		if type(host.CreateTexture) ~= "function" then return false end
		mark = host:CreateTexture(nil, "OVERLAY", nil, 7)
		mark:SetSize(BM.SIZE, BM.SIZE)
		mark:SetPoint("TOPLEFT", host, "TOPLEFT", 1, -1)
		mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		if type(host.CreateMaskTexture) == "function" then
			local mask = host:CreateMaskTexture()
			if mask then
				mask:SetAllPoints(mark)
				mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				mark:AddMaskTexture(mask)
			end
		end
		marks[host] = mark
	end
	mark:SetTexture(LineIcon(line))
	mark.line = line
	mark:Show()
	return true
end

-- The mark a host shows now (tests, the trace): its line, or nil.
function BM.MarkOf(host)
	local mark = marks[host]
	return mark and mark:IsShown() and mark.line or nil
end

-- Every slot seen so far painted again (the needs or the setting changed). Only while one of them is
-- on screen: a closed bag is painted when it opens.
function BM.Refresh()
	dirty = true
	local any = false
	for host in pairs(seen) do
		if host.IsVisible and host:IsVisible() then
			any = true
			break
		end
	end
	if not any then return 0 end
	local n = 0
	for host, item in pairs(seen) do
		BM.Paint(host, item or nil)
		n = n + 1
	end
	return n
end

-- ---------------------------------------------------------------------------------------------
-- Daylight UI's bags (Paint "bagslot": { bag, slot, itemID, link, quality, count })
-- ---------------------------------------------------------------------------------------------

function BM.UseDaylight()
	if ns.standalone or type(me) ~= "table" or type(API) ~= "table" or type(API.Attach) ~= "function" then return false end
	local ok, handle = pcall(me.Paint, "bagslot", function(slot, _, info)
		local host = API.Attach(slot)
		if not host then return end
		local item = type(info) == "table" and plain(info.itemID) or nil
		BM.Paint(host, type(item) == "number" and item or nil)
	end)
	return ok and handle ~= nil and handle ~= false
end

-- ---------------------------------------------------------------------------------------------
-- The game's bags and bank
-- ---------------------------------------------------------------------------------------------

local function ItemAt(bag, slot)
	local C = rawget(_G, "C_Container")
	if type(C) ~= "table" or type(C.GetContainerItemID) ~= "function" then return nil end
	if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	local ok, item = pcall(C.GetContainerItemID, bag, slot)
	item = ok and plain(item) or nil
	return type(item) == "number" and item or nil
end

local function Call(obj, method)
	local fn = type(obj) == "table" and obj[method]
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, obj)
	if ok then return plain(v) end
	return nil
end

-- Each shown game bag frame's slots: { button, bag, slot }.
local function GameBags(out)
	local frames, done = {}, {}
	local each = rawget(_G, "ContainerFrameUtil_EnumerateContainerFrames")
	if type(each) == "function" then
		local ok, iter, state, start = pcall(each)
		if ok and type(iter) == "function" then
			for _, frame in iter, state, start do frames[#frames + 1] = frame end
		end
	end
	frames[#frames + 1] = rawget(_G, "ContainerFrameCombinedBags")
	for _, frame in ipairs(frames) do
		if type(frame) == "table" and not done[frame] and frame.IsShown and frame:IsShown()
			and type(frame.EnumerateValidItems) == "function" then
			done[frame] = true
			local ok, iter, state, start = pcall(frame.EnumerateValidItems, frame)
			if ok and type(iter) == "function" then
				for _, button in iter, state, start do
					if type(button) == "table" then
						out[#out + 1] = { button, Call(button, "GetBagID"), Call(button, "GetID") }
					end
				end
			end
		end
	end
	return out
end

-- The game's bank's slots on show: { button, bank tab, slot }.
local function GameBank(out)
	local panel = rawget(_G, "BankPanel")
	if type(panel) ~= "table" or not (panel.IsShown and panel:IsShown()) or type(panel.EnumerateValidItems) ~= "function" then
		return out
	end
	local ok, iter, state, start = pcall(panel.EnumerateValidItems, panel)
	if ok and type(iter) == "function" then
		for button in iter, state, start do
			if type(button) == "table" then
				out[#out + 1] = { button, Call(button, "GetBankTabID"), Call(button, "GetContainerSlotID") }
			end
		end
	end
	return out
end

-- Every game bag and bank slot on show painted for what it holds now.
function BM.PaintGame()
	local n = 0
	for _, s in ipairs(GameBank(GameBags({}))) do
		BM.Paint(s[1], ItemAt(s[2], s[3]))
		n = n + 1
	end
	return n
end

-- One paint a frame later, however many asked meanwhile (the game lays a bag's or a bank page's
-- slots out right after its callback).
local soon = false
-- Whether any of our marks is on show (to clear once, after the switch went off).
local function AnyMark()
	for _, mark in pairs(marks) do
		if mark.IsShown and mark:IsShown() then return true end
	end
	return false
end
function BM.PaintGameSoon()
	-- (Mark Materials in Bags off, nothing of ours on show: no slot is walked. Audit OPT-A-5.)
	if not BM.On() and not AnyMark() then return end
	if soon then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		BM.PaintGame()
	end)
end

function BM.UseGame()
	local reg = rawget(_G, "EventRegistry")
	if type(reg) == "table" and type(reg.RegisterCallback) == "function" then
		pcall(reg.RegisterCallback, reg, "ContainerFrame.OpenBag", BM.PaintGameSoon, BM)
		pcall(reg.RegisterCallback, reg, "BankPanelMixin.PageInfoChanged", BM.PaintGameSoon, BM)
	end
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_LOGIN" then
			BM.UseDaylight()
			BM.UseGame()
			return
		end
		BM.PaintGameSoon()
	end)
end
