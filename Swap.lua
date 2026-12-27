-- The swap button (two arrows) beside the X of every profession window Glowey's Recipes stands in
-- for: on ours it hands the profession to the game's own window ("game"); on that one (or
-- DaylightUI's or DaylightMogul's, in "pane") it brings Glowey's Recipes' window back. It flips the
-- "Profession window" choice, so the window picked stays picked, and reopens the profession that
-- was open so it shows in the other window at once.
-- The first time Glowey's Recipes loads it asks once: "Use Glowey's Recipes' profession window?"
-- Yes makes ours the one, and holds DaylightUI's own profession window off (its Professions
-- module's "enabled", through me.Override: never saved, and it swaps at once), so a swap shows the
-- game's window. Picking "Docked pane" (theirs with our pane) in our options lets it go. No keeps
-- the window in use now, with our pane beside it.
-- The icon is ours (Media\ui-swap.png), drawn in the line style of DaylightUI's icons; the button
-- behaves like DaylightUI's small icon buttons: label ink at rest, the accent under the mouse, its
-- name after the mouse rests a moment.
local ADDON, ns = ...
if not ns.ok then return end

local API, L = ns.API, ns.L
local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)

local Swap = {}
ns.Swap = Swap

local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\ui-swap.png"
local SIZE, ICON_SIZE, GAP, TIP_WAIT = 20, 14, 6, 0.6

local function Ink(name)
	local ok, colors = pcall(API.Colors)
	local c = ok and type(colors) == "table" and colors[name]
	if type(c) == "table" then return c[1], c[2], c[3] end
	return 0.7, 0.7, 0.7
end

local function Paint(b, over)
	local r, g, bl
	if over then r, g, bl = API.Accent() else r, g, bl = Ink("LABEL") end
	b.icon:SetVertexColor(r, g, bl, b:IsEnabled() and 1 or 0.4)
end

-- What a click does: the other window, and the words for the tooltip.
local function Target()
	if ns.Get("window") == "recipes" then return "game", L["Swap to the Game's Window"] end
	return "recipes", L["Swap to Glowey's Recipes' Window"]
end

-- DaylightUI 1.8.4 and later put a swap control of their own beside the X of the windows ours
-- also sits on: an icon in its profession window's header, a "Daylight UI window" link on the
-- game's. Place notes which one is beside our button (b.dui: "icon" or "link"), and the tooltip then
-- says plainly which window ours opens and what DaylightUI's does.
local function DaylightAtLeast184()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata
	local ok, version = pcall(get, "DaylightUI", "Version")
	if not ok or type(version) ~= "string" then return false end
	local a, b, c = version:match("^v?(%d+)%.(%d+)%.?(%d*)")
	a, b, c = tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
	if a ~= 1 then return a > 1 end
	if b ~= 8 then return b > 8 end
	return c >= 4
end

local function TipWords(b)
	-- (One title in both cases: the button has one name. With Daylight UI's own control beside it,
	-- a line under the title says what that one does.)
	local _, words = Target()
	if not b.dui then return words, nil end
	if b.dui == "icon" then
		return words, L["The swap icon beside it is Daylight UI's own: it switches to the game's window."]
	end
	return words, L["The \"Daylight UI window\" link beside it is Daylight UI's own: it opens Daylight UI's profession window."]
end

-- ---------------------------------------------------------------------------------------------
-- DaylightUI's own profession window, held off while ours is the one (given back)
-- ---------------------------------------------------------------------------------------------
-- While Glowey's Recipes' window is picked (and the game's, after the swap button left ours), Daylight
-- UI's own profession window is held off with me.Override("Professions", "enabled", false)
-- (DaylightUI/API.md "Fitting in around Daylight UI", 1.7): never saved, so the player's own value
-- comes back on API.Off, at logout, or the moment they switch it themself (they win). Daylight UI
-- trades its window and the game's at once when that setting changes (Craft/Module.lua's
-- OnSettingChanged runs Win.Swap's Apply, Windows/Swap.lua), so there is no reload. db.duiCraftHeld
-- notes that we hold it, so it's held again at each login; picking "Docked pane" lets it go.
-- Up to 4.0.1 the setting itself was written off (and db.duiCraftWas kept): given back once (Migrate).

local function DB()
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	return DaylightRecipesDB
end

local held              -- Daylight UI's handle for our hold, while we have it
local writing = false   -- our own hold, let-go or give-back is writing the setting now

local function DuiCraftOn()
	if ns.standalone then return false end   -- no Daylight UI: no window of its own to switch (Host.lua)
	local ok, on = pcall(API.GetSetting, "Professions", "enabled")
	return ok and on == true
end

local function Hold()
	if held or ns.standalone or not DuiCraftOn() then return end
	local me = ns.me
	if type(me) ~= "table" or type(me.Override) ~= "function" then return end
	writing = true
	local ok, handle = pcall(me.Override, "Professions", "enabled", false)
	writing = false
	if ok and handle then held = handle end
end

local function LetGo()
	if not held then return end
	local handle = held
	held = nil
	writing = true
	if type(API.Off) == "function" then pcall(API.Off, handle) end
	writing = false
end

-- Whether Daylight UI's profession window is ours to give back: held off by us now.
function Swap.Holding() return held ~= nil end

-- Ours is the one: DaylightUI's profession window goes off (at once).
local function TakeFromDaylightUI()
	if not DuiCraftOn() then return end
	DB().duiCraftHeld = true
	Hold()
end

-- Theirs again ("Docked pane" picked): DaylightUI's profession window back as it was, a frame later.
-- (Let go inside the option's own action, Daylight UI 3.2 lists it as the player's change, and its
-- Undo then saves its window as off: Options/Registry.lua:1031, 1207-1211.)
local releasing = false
local function GiveToDaylightUI()
	DB().duiCraftHeld = nil
	if releasing or not held then return end
	releasing = true
	C_Timer.After(0, function()
		releasing = false
		if not held then return end
		-- (Another window picked before the frame: the hold stays, and its note comes back.)
		if ns.Get("window") == "pane" then LetGo() else DB().duiCraftHeld = true end
	end)
end

-- 4.0.1 and before switched Daylight UI's window off in its saved settings, in whichever Daylight UI
-- profile was active, and kept an account-wide note (db.duiCraftWas). Each profile is looked at once:
-- off there is put back (written as it was) and held from then on; on there is left as it is (never
-- written there, or the player switched it back). Either way the profile is marked done in Recipes'
-- own settings, which Daylight UI keeps inside the active profile (DB.lua: profileData[active]
-- .modules.DaylightRecipes), so a profile is never touched again: a player who switches it off later
-- keeps it off. (The owner's saved data, 2026-11-30: eight of eleven characters on a profile 4.0.1
-- never wrote.) Not done while it can't be read or written (its Professions module off: GetSetting
-- nil, DUI:Set false): tried at the next login.
local MIGRATED = "duiCraftChecked"
local function Migrate()
	local db = DB()
	if not db.duiCraftWas or ns.standalone then return end
	if ns.Get(MIGRATED) == true then return end
	local ok, on = pcall(API.GetSetting, "Professions", "enabled")
	if not ok or on == nil then return end
	if on == false then
		writing = true
		local set, done = pcall(DUI.Set, DUI, "Professions", "enabled", true)
		writing = false
		if not (set and done == true) then return end
		if ns.Get("window") ~= "pane" then db.duiCraftHeld = true end
	end
	ns.Set(MIGRATED, true)
end

-- The game's window picked: held at every login too, not only when it is picked. A pick saved
-- before 2026-12-15 (or by a swap of the old code) had no note, so Daylight UI's window stayed on
-- after a /reload and opened over the game's (owner's SavedVariables, 14:07: "Daylight Special"
-- window = "game", no duiCraftHeld).
ns.me.On("Login", function()
	Migrate()
	local window = ns.Get("window")
	if window == "game" then TakeFromDaylightUI()
	elseif DB().duiCraftHeld and window ~= "pane" then Hold() end
end)

-- The player switched Daylight UI's window themself (its options, its swap icon or link): Daylight UI
-- has dropped our hold, and it stays as they set it. (A frame later: at logout Daylight UI puts the
-- held setting back the same way, and no timer runs after logout, so the note survives that.)
-- With the game's window picked, the player switching Daylight UI's on (its "Daylight UI window"
-- link on the game's window) picks Daylight UI's window: Recipes' choice becomes the Docked Pane,
-- so the next login doesn't hold it off again.
ns.me.On("SettingChanged", function(scope, path, value)
	if writing or scope ~= "Professions" or path ~= "enabled" or not held then return end
	held = nil
	C_Timer.After(0, function()
		if held then return end
		DB().duiCraftHeld = nil
		if value == true and ns.Get("window") == "game" then pcall(DUI.Set, DUI, ADDON, "window", "pane") end
	end)
end)

local swapping = false   -- the swap button is changing the choice (Daylight UI's window left as it is)

-- The "Profession window" choice changed (Core.lua's settings handler). The game's window picked
-- holds Daylight UI's off too: left on, it parked the game's window under its holder (scale 0.001,
-- DaylightUI/Windows/Follow.lua:43, homeOf :59) as it closed, so the game's laid itself out there
-- the next time it opened (its Create buttons measured hundreds of times too wide, Follow.lua:114),
-- and its key (Craft/Key.lua:31, Spell while craftOwnWindow) opened Daylight UI's window on top
-- of the game's (owner, 2026-12-15). Held, Daylight UI gives the game's window back for good
-- (Craft/Window.lua:661 GiveAway, Follow.lua:156 giveBack refits it) and drops its key.
function Swap.Picked(value)
	if swapping then return end
	if value == "recipes" or value == "game" then TakeFromDaylightUI()
	elseif value == "pane" then GiveToDaylightUI() end
end

local function Ask()
	local db = DB()
	if db.windowAsked then return end
	db.windowAsked = true
	-- (A first launch: the welcome asks this instead, Start Tour or Keep My Window. Guide.lua)
	if ns.Guide and not (type(db.guide) == "table" and db.guide.welcomed) then return end
	StaticPopupDialogs.DAYLIGHTRECIPES_WINDOW = {
		text = ns.standalone and L["Use Glowey's Recipes' profession window?\n\nIt replaces the game's profession window. The swap button beside its X switches back and forth any time. Change it later in Glowey's Recipes' options."]
			or L["Use Glowey's Recipes' profession window?\n\nIt replaces the game's and Daylight UI's profession windows. The swap button beside its X switches back and forth any time. Change it later in Glowey's Recipes' options."],
		button1 = L["Use Glowey's Recipes"],
		button2 = L["Keep Current Window"],
		OnAccept = function()
			if ns.Get("window") == "recipes" then TakeFromDaylightUI() else pcall(DUI.Set, DUI, ADDON, "window", "recipes") end
		end,
		OnCancel = function(_, _, reason)
			-- (Without Daylight UI or DaylightMogul there is no window for a pane: the game's.)
			if reason == "clicked" then pcall(DUI.Set, DUI, ADDON, "window", ns.CanDock() and "pane" or "game") end
		end,
		timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
	}
	StaticPopup_Show("DAYLIGHTRECIPES_WINDOW")
end
ns.me.On("Login", function() C_Timer.After(2, Ask) end)

-- The open profession's line as the game knows it (Mining's may not be the one our data uses).
local function OpenLine()
	local fn = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo
	if type(fn) == "function" then
		local ok, info = pcall(fn)
		-- (0 with none open, as the game's own code reads it: Camelot\Blizzard_ProfessionsFrame.lua:91-96.)
		if ok and type(info) == "table" and type(info.professionID) == "number" and info.professionID > 0 then
			return info.professionID
		end
	end
	return ns.state and ns.state.line or nil
end

-- cast: the profession was opened by its spell, through the secure button over the swap button
-- (FlipAttrs): nothing more to open here.
local function Flip(cast)
	if InCombatLockdown() then
		ns.Print(L["Profession windows can be switched once the fight ends."])
		return
	end
	local to = Target()
	local open = ns.Take and ns.Take.Open()
	local line = OpenLine()
	-- The open profession stays open and moves across: the choice changing makes Take let the
	-- game's window go to the screen (to the game's) or hold it again for ours (Take.Recheck).
	swapping = true
	DUI:Set(ADDON, "window", to)
	swapping = false
	-- (To the game's: Daylight UI's own window held off now, after Take let the game's go, so Daylight
	-- UI hands it back refitted and the Professions key is the game's alone. Swap.Picked.)
	if to == "game" then TakeFromDaylightUI() end
	local own = _G.DaylightRecipesWindow
	if to == "recipes" then
		-- (No profession open: ours opens on the last one, as /recipes does.)
		if not open and ns.Window and not ns.Window.Shown() then ns.Window.Toggle() end
		return
	end
	if open then
		if ns.Take then ns.Take.ToScreen() end
		-- (No new profession opens, so the button goes on the game's window here, once it shows.)
		C_Timer.After(0.05, function() if Swap.PlaceOther then Swap.PlaceOther() end end)
		C_Timer.After(0.3, function() if Swap.PlaceOther then Swap.PlaceOther() end end)
		return
	end
	-- Ours was up with no profession open (a gathering profession's page, an alt's recipes): the
	-- game's window opens on the profession it showed. Within the click, which the game asks for.
	if own and own:IsShown() then own:Hide() end
	if cast or not line then return end
	-- (By line the game opens only a primary profession; a secondary one (Cooking, First Aid) opened
	-- Fishing that way. Its spell is cast instead, by the secure button over this one: FlipAttrs.)
	local W = ns.Window
	-- (Nor a primary one with the game's window on its professions book: Take.BookOn.)
	if W and W.OpensByLine and not W.OpensByLine(line) then return end
	if ns.Take and ns.Take.BookOn and ns.Take.BookOn() then return end
	pcall(C_TradeSkillUI.OpenTradeSkill, line)
end

-- The secure action a click on the swap button carries (SecureOver.lua): the spell of the
-- profession ours shows, when the click hands it to the game's window with no trade skill open (a
-- secondary profession opens only that way, and any with the game's window on its professions book:
-- Window.OpensByLine). Nil otherwise: Flip alone.
function Swap.FlipAttrs()
	if InCombatLockdown() or Target() ~= "game" then return nil end
	if ns.Take and ns.Take.Open() then return nil end
	local W = ns.Window
	local line = OpenLine()
	if not (line and W and W.OpenAttrs) or W.OpensByLine(line) then return nil end
	local p = W.Prof(line)
	return p and type(p.spell) == "number" and { type = "spell", spell = p.spell } or nil
end
Swap.Flip = Flip

local buttons = {}

local function Make(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(SIZE, SIZE)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(ICON_SIZE, ICON_SIZE)
	b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.icon:SetTexture(ICON)
	local token = 0
	b:SetScript("OnEnter", function(self)
		Paint(self, true)
		token = token + 1
		local mine = token
		C_Timer.After(TIP_WAIT, function()
			if mine ~= token or not self:IsMouseOver() or not GameTooltip then return end
			local words, theirs = TipWords(self)
			ns.Host.TipLines(self, function(t)
				t.Line(words, "TITLE")
				if theirs then t.Line(theirs, "OFF", true) end
				if InCombatLockdown() then t.Line(L["Profession windows can be switched once the fight ends."], "OFF", true) end
			end, "ANCHOR_TOP")
		end)
	end)
	b:SetScript("OnLeave", function(self)
		Paint(self, false)
		token = token + 1
		if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	b:SetScript("OnClick", function() Flip() end)
	-- (A secondary profession's spell, when the click opens one: the secure button over this one
	-- casts it, then Flip does the rest.)
	if ns.SecureOver then ns.SecureOver.Arm(b, Swap.FlipAttrs, function() Flip(true) end) end
	Paint(b, false)
	buttons[#buttons + 1] = b
	return b
end

-- Another addon's piece already sitting just left of `close` on `host`, shown (DaylightUI 1.8.4
-- puts a "Daylight UI window" link there on the game's profession window), so ours goes left of
-- it instead of on top of it. Nil when that place is free.
local function BesideClose(host, close, mine)
	if not host.GetChildren then return nil end
	for i = 1, select("#", host:GetChildren()) do
		local c = select(i, host:GetChildren())
		if c ~= mine and c ~= close and c.IsShown and c:IsShown() and c.GetNumPoints and c:GetNumPoints() > 0 then
			local point, rel = c:GetPoint(1)
			if point == "RIGHT" and rel == close then return c end
		end
	end
	return nil
end

-- Whether `host` keeps the header row Daylight UI's windows keep (DaylightUI/Windows/Frame.lua's
-- Win.HeaderIcon and Win.Tabs, 1.8.4 and later: headerRight, the leftmost icon beside the X;
-- headerRoom, the room those icons take; tabs, hung leftward from headerRight; title and sub, kept
-- clear of them). Glowey's Recipes' own window (Window.lua) and DaylightMogul's keep the same fields
-- and need no Daylight UI version.
local function HeaderKit(host)
	local own = host == _G.DaylightRecipesWindow or host == _G.DaylightMogulCraft
	if not own and not DaylightAtLeast184() then return false end
	if host.headerRight ~= nil and (type(host.headerRight) ~= "table" or type(host.headerRight.GetPoint) ~= "function") then
		return false
	end
	if host.headerRoom ~= nil and type(host.headerRoom) ~= "number" then return false end
	if host.tabs ~= nil and type(host.tabs) ~= "table" then return false end
	return type(host.title) == "table" and type(host.title.SetPoint) == "function"
end

-- Ours takes the leftmost place in that row: tabs made later start left of it, and the ones there
-- now (and the title's right end) move over.
local function JoinHeader(host, b)
	local tabs = type(host.tabs) == "table" and host.tabs or nil
	local gap = 14
	local room = 40 + (tonumber(host.headerRoom) or 0)
	host.headerRight = b
	if tabs and tabs[#tabs] and tabs[#tabs].SetPoint then
		tabs[#tabs]:SetPoint("RIGHT", b, "LEFT", -gap, 0)
		for _, t in ipairs(tabs) do room = room + (t:GetWidth() or 0) + gap end
	end
	host.title:SetPoint("RIGHT", host, "RIGHT", -room, 0)
	if host.sub and host.sub.SetPoint then host.sub:SetPoint("RIGHT", host, "RIGHT", -room, 0) end
end

-- The button left of `close` on `host` (made once per host).
local onHost = setmetatable({}, { __mode = "k" })
local headerAnchor = setmetatable({}, { __mode = "k" })   -- [DaylightUI window] = what ours sits beside
local function Place(host, close)
	if type(host) ~= "table" or not host.CreateTexture or type(close) ~= "table" or not close.GetPoint then return nil end
	local b = onHost[host]
	if not b then
		b = Make(host)
		onHost[host] = b
	end
	-- A DaylightUI window's header keeps the icons beside its X in a row (headerRight: the
	-- leftmost, 1.8.4's own swap icon among them): ours joins the row on its left, once, and
	-- keeps that place. Any other window: left of whatever shows beside its X right now.
	-- (A window of Daylight UI's own: its header fields are not part of its API, so only from 1.8.4,
	-- which made them, and only while they read as such. Anything else: beside its X like any other
	-- window, never written to.)
	local header = host.title ~= nil and host.close == close and HeaderKit(host)
	local anchor
	if header then
		anchor = headerAnchor[host]
		if not anchor then
			local right = host.headerRight
			anchor = (right ~= nil and right ~= b) and right or close
			headerAnchor[host] = anchor
			host.headerRoom = (anchor == close and 0 or (tonumber(host.headerRoom) or 0)) + SIZE + GAP
		end
	else
		anchor = BesideClose(host, close, b) or close
	end
	-- Whose control ours sits beside: DaylightUI's swap icon on its own profession window (the
	-- one our docked pane hangs on, not DaylightMogul's), its link on the game's window.
	b.dui = nil
	if anchor ~= close and DaylightAtLeast184() then
		local game = _G.ProfessionsFrame
		if not header and host == game then
			b.dui = "link"
		elseif header and host ~= _G.DaylightMogulCraft and host ~= _G.DaylightRecipesWindow then
			b.dui = "icon"
		end
	end
	b:ClearAllPoints()
	b:SetPoint("RIGHT", anchor, "LEFT", -GAP, 0)
	b:SetFrameLevel(close:GetFrameLevel())
	b:Show()
	-- A DaylightUI window's header tabs run leftward from its X (or from the icons its header
	-- keeps beside the X: headerRight, headerRoom). Ours takes the leftmost place, so tabs made
	-- later start left of it, and the ones there now (and the title's right end) move over.
	-- (Guarded as a whole: a later Daylight UI may lay its header out another way. A failure leaves
	-- ours where it was placed above, and the header as Daylight UI made it.)
	if header and (host.headerRight == nil or host.headerRight == b or host.headerRight == anchor) then
		pcall(JoinHeader, host, b)
	end
	return b
end

-- On Glowey's Recipes' own window (Window.lua calls this once it has its X).
function Swap.OnWindow(win, close)
	return Place(win, close)
end

-- The window that shows the profession while ours isn't in use: DaylightMogul's, DaylightUI's (the
-- one our docked pane hangs on), else the game's own.
local function OtherHost()
	local mogul = _G.DaylightMogulCraft
	if type(mogul) == "table" and mogul.IsShown and mogul:IsShown() and mogul.close then return mogul, mogul.close end
	local pane = ns.Pane and ns.Pane.HostWindow and ns.Pane.HostWindow()
	if type(pane) == "table" and pane.IsShown and pane:IsShown() and pane.close then return pane, pane.close end
	local game = _G.ProfessionsFrame
	if type(game) == "table" and game.IsShown and game:IsShown() then
		local close = game.CloseButton or (game.NineSlice and _G.ProfessionsFrameCloseButton)
		if close then return game, close end
	end
	return nil
end

-- A profession opened in the other window: the button goes on it (a frame later, once that window
-- has shown). Only for your own professions: someone's linked list and an NPC's stay as they are.
local function OnOther()
	-- (Not in a fight: the game's window is a protected panel, nothing of ours is added to it then.)
	if ns.Get("window") == "recipes" or InCombatLockdown() then return end
	local host, close = OtherHost()
	if host then Place(host, close) end
end

Swap.PlaceOther = OnOther

function Swap.Repaint()
	for _, b in ipairs(buttons) do Paint(b, b:IsMouseOver()) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_SHOW")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "TRADE_SKILL_SHOW" then
		C_Timer.After(0, OnOther)
		C_Timer.After(0.3, OnOther)
	else
		-- (Grayed in a fight: switching moves the game's window, which a fight forbids.)
		local fight = event == "PLAYER_REGEN_DISABLED"
		for _, b in ipairs(buttons) do
			b:SetEnabled(not fight)
			Paint(b, false)
		end
	end
end)

ns.me.On("StyleChanged", Swap.Repaint)
