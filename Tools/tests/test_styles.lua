-- The style picker, Modules/Styles.lua: from CLAUDE_TEAM/STYLE_PICKER_PLAN.md with its Amendments 1 and 2, and CLAUDE_TEAM/STYLE_PICKER_FIXES.md,
-- which wins over it. S1 to S31 were written before the code, S32 to S34 with Amendment 2 after it, S35 to S46 from the fixes, before their code.
--   S1-S3    what the file gives; the three pages' words, cards and columns
--   S4-S5    what is picked and Current as it opens, and after a click
--   S6-S11   nothing written before Finish; then the whole settings table, worked out by hand
--   S12-S13  the Recipes window not in use; the "Look saved" line
--   S14-S17  Daylight UI's setup guide: its number, the welcome, a call that fails, no Daylight UI
--   S18-S21  a new run, Refresh, Next and Back, Bold's page
--   S22-S25  asked for in a fight, a fight while it is open, Finish in one
--   S26-S28  `after` once, one window, made once
--   S29-S30  the options' button and the hidden mark (the real Core.lua), the .toc
--   S32-S34  the line after Finish by what is on the screen; Daylight UI's setup window in use; page 1 filled again
--   S35-S37  what Finish keeps for the account, and its number
--   S38-S45  what a login takes of it: every profile against a table made by hand, once each; what it leaves alone
--   S46      no line in chat when a tour is asked for while the picker is up
--   S47-S50  a player who never picked a look (5.9.0's start look, Card Look: Standard): the picker, Finish and a login
--   S31      only the seven settings and the mark: the last one, as it looks back on all the others
-- "Look already picked" is the rule of every case but S47 to S50: a setting never saved is off, so nothing saved is the old window. Who gets the
-- start look, by the real Core.lua, and that it lasts over logouts: test_lookdefault.lua.
-- Real: Modules/Styles.lua, WindowPreview.lua (SetCards, LayoutOff), Core.lua in S29. The test's own: the settings, a fight, Daylight UI's
-- setup guides and its start profile, whether the Recipes window and the pinned list are on the screen, and ns.StyleCards, which only notes what it
-- is told (the real cards and window: test_stylecards.lua).
-- Not here: how it looks, Daylight UI's own code and its profiles, the order of the handlers at a login, a controller, a real reload (the lab:
-- Development/Tests/lab, the cases style-).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local ADDON = "DaylightRecipes"
local function Nothing() end

-- ---- what mocks.lua hasn't -------------------------------------------------------------------------------------
local FIGHT, SAID = false, {}
function InCombatLockdown() return FIGHT end
function IsLoggedIn() return false end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
-- (Every way to the chat ends in SAID.)
function print(...)
	local t = {}
	for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
	SAID[#SAID + 1] = table.concat(t, " ")
end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) SAID[#SAID + 1] = tostring(text) end }

-- A widget has the client's own methods and no others (Blizzard_APIDocumentationGenerated, Simple*APIDocumentation.lua, 1.60.1.71542): any
-- other name is nil here, as in the game, where mocks.lua alone would answer it.
local CLIENT = {}
for name in ([[
AddMaskTexture AdjustPointsOffset ClearAllPoints ClearPoint ClearScripts Click CreateAnimationGroup CreateFontString CreateLine CreateMaskTexture
CreateTexture Disable DisableDrawLayer DoesClipChildren Enable EnableDrawLayer EnableKeyboard EnableMouse EnableMouseMotion EnableMouseWheel
GetAlpha GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetDebugName GetEffectiveAlpha GetEffectiveScale GetFont GetFontString
GetFrameLevel GetFrameStrata GetHeight GetID GetJustifyH GetLeft GetName GetNumChildren GetNumPoints GetNumRegions GetObjectType GetParent
GetPoint GetRect GetRegions GetRight GetScale GetScript GetSize GetStringHeight GetStringWidth GetText GetTextColor GetTexture GetTop
GetUnboundedStringWidth GetWidth HasScript Hide HookScript IsEnabled IsEventRegistered IsForbidden IsIgnoringParentAlpha IsMouseEnabled
IsMouseOver IsObjectType IsProtected IsShown IsTruncated IsVisible Lower Raise RegisterAllEvents RegisterEvent RegisterForClicks RegisterForDrag
RegisterUnitEvent SetAllPoints SetAlpha SetAtlas SetAttribute SetBlendMode SetClampedToScreen SetClipsChildren SetColorTexture SetDesaturated
SetDrawLayer SetEnabled SetFont SetFontObject SetFontString SetFormattedText SetFrameLevel SetFrameStrata SetHeight SetHitRectInsets
SetIgnoreParentAlpha SetIgnoreParentScale SetJustifyH SetJustifyV SetMaxLines SetMotionScriptsWhileDisabled SetMovable SetParent SetPoint
SetPropagateKeyboardInput SetScale SetScript SetShadowColor SetShadowOffset SetShown SetSize SetTexCoord SetText SetTextColor SetTexture
SetToplevel SetUserPlaced SetVertexColor SetWidth SetWordWrap Show StartMoving StopMovingOrSizing UnregisterAllEvents UnregisterEvent
]]):gmatch("%S+") do CLIENT[name] = true end
local OWN = {}
-- (mocks.lua leaves an event heard once it is taken off.)
function OWN.UnregisterEvent(self, event) if EVENTS[event] then EVENTS[event][self] = nil end end
function OWN.UnregisterAllEvents(self) for _, list in pairs(EVENTS) do list[self] = nil end end
function OWN.IsEventRegistered(self, event) return EVENTS[event] ~= nil and EVENTS[event][self] == true end
do
	local MT = getmetatable(UIParent)
	local base = MT.__index
	MT.__index = function(t, k)
		local own = OWN[k]
		if own then
			rawset(t, k, own)
			return own
		end
		if type(k) == "string" and k:find("^%u") and not CLIENT[k] then return nil end
		return base(t, k)
	end
end
local function Heard(event)
	local list = {}
	for frame in pairs(EVENTS[event] or {}) do list[#list + 1] = frame end
	for _, frame in ipairs(list) do
		if EVENTS[event][frame] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event) end
	end
end
-- (How many frames wait for a fight's start or end. The world below has none of its own.)
local function Listening()
	local n = 0
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
		for _ in pairs(EVENTS[event] or {}) do n = n + 1 end
	end
	return n
end

local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end
local function Plus(t, more)
	local out = Copy(t)
	for k, v in pairs(more or {}) do out[k] = v end
	return out
end
-- (Two other settings of the player's in every table: they come through untouched.)
local function With(t) return Plus({ winScale = 1.1, askBuyAll = false }, t) end
-- A whole table as one line, in order.
local function Flat(t)
	local out = {}
	for k, v in pairs(t) do out[#out + 1] = tostring(k) .. "=" .. (type(v) == "string" and ("%q"):format(v) or tostring(v)) end
	table.sort(out)
	return "{" .. table.concat(out, " ") .. "}"
end
-- A set { [key] = true } as its keys in order.
local function Keys(set)
	if set == nil then return "" end
	if type(set) ~= "table" then error("a set of keys or nil, not a " .. type(set), 3) end
	local out = {}
	for k, on in pairs(set) do if on then out[#out + 1] = tostring(k) end end
	table.sort(out)
	return table.concat(out, " ")
end
-- As Daylight UI and Host.lua call a plugin's code: an error is reported, never raised.
local function Safe(fn, ...)
	local good, err = pcall(fn, ...)
	if not good then geterrorhandler()(err) end
end
-- Every text from ns.L comes marked: one written past it, or put together from two, is seen.
local function M(text) return "\1" .. text .. "\2" end
local function Plain(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\1\2]", ""))
end
-- The functions a file of the plugin has, by its own text: one that isn't there is nil in the stand-in too.
local function Names(file, pattern)
	local out = {}
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "r"))
	for name in f:read("*a"):gmatch(pattern) do out[name] = true end
	f:close()
	return out
end
local HOST = Names("Libs/GloweyLib/Host.lua", "function H%.(%w+)")
local GUIDE = Names("Guide.lua", "function Guide%.(%w+)")
local WINDOW = Names("Window.lua", "function Window%.(%w+)")
local LIST = Names("Modules/PinnedList.lua", "function Pinned%.(%w+)")
local chunks = {}
local function Load(ns, file)
	chunks[file] = chunks[file] or assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunks[file](ADDON, ns)
end

-- ---- Daylight UI's setup guides ---------------------------------------------------------------------------------
-- What InstallerPlugins.lua:24-72, 89-139, 147-230 and InstallerUI.lua:557-562, 753-767 do, written anew: one guide a plugin, changed in
-- place, its pages copied; the number it was seen at, kept for the account or the character; a page built once a run, at its first showing;
-- its Refresh at every showing and at every setting changed while its own frame counts as shown; hidden by a fight, then back.
local function Guides()
	local D = { seen = {}, made = {}, adds = 0, runs = 0, wasDue = false }
	D.window = CreateFrame("Frame", "DaylightUIInstaller", UIParent)
	D.window:Hide()
	local run, current, away, waits
	local function Kept(e) return e.account and "account" or "character" end
	-- (Due: it opens by itself 1 s after the next login.)
	function D.Due()
		local e = D.entry
		return e ~= nil and (D.seen[Kept(e)] or 0) < e.version
	end
	local function Go(i)
		local def, page = run.defs[i], run.pages[i]
		run.at = i
		if not page then
			page = { frame = CreateFrame("Frame", nil, D.window) }
			page.holder = CreateFrame("Frame", nil, page.frame)
			page.holder:SetSize(558, 1)
			Safe(function() page.height = def.build(page.holder, 558) end)
			if type(rawget(page.holder, "Refresh")) == "function" then
				page.Refresh = function() Safe(rawget(page.holder, "Refresh")) end
			end
			run.pages[i] = page
			D.made[#D.made + 1] = page
		end
		if current and current ~= page then current.frame:Hide() end
		current = page
		page.frame:Show()
		-- (Read from its own copy of the page.)
		D.title, D.desc = def.title, def.desc
		if page.Refresh then page.Refresh() end
	end
	local function Start()
		if FIGHT then
			waits = Start
			return true
		end
		if D.window:IsShown() then return false end
		run = { entry = D.entry, defs = D.entry.pages, pages = {}, at = 1 }
		D.runs = D.runs + 1
		D.window:Show()
		Go(1)
		return true
	end
	-- The plugin's three calls: with a dot, no self.
	local me = {}
	D.me = me
	function me.AddInstaller(g)
		if g == me then error("AddInstaller is called with a dot", 2) end
		D.adds = D.adds + 1
		if type(g) ~= "table" or type(g.pages) ~= "table" or #g.pages == 0 then return false end
		local pages = {}
		for i, def in ipairs(g.pages) do
			if type(def) ~= "table" or type(def.title) ~= "string" or type(def.build) ~= "function" then return false end
			pages[i] = Copy(def)
		end
		local e = D.entry or {}
		D.entry = e
		e.title, e.account, e.pages, e.onFinish, e.reload = g.title, g.account == true, pages, g.onFinish, g.reload == true
		e.version = type(g.version) == "number" and g.version or 1
		if D.Due() then D.wasDue = true end
		return true
	end
	function me.InstallerSeen()
		if D.entry then return D.seen[Kept(D.entry)] or 0 end
		return D.seen.character or D.seen.account or 0
	end
	function me.ShowInstaller() return D.entry ~= nil and Start() end
	-- "Setup guide" on General > Plugins: a run none of our code asked for.
	function D.Button() return D.entry ~= nil and Start() end
	function D.Next()
		if run.at < #run.defs then return Go(run.at + 1) end
		if FIGHT then
			waits = D.Next
			return
		end
		local e = run.entry
		D.gave = nil
		if type(e.onFinish) == "function" then Safe(function() D.gave = e.onFinish() end) end
		D.seen[Kept(e)] = e.version
		run = nil
		D.window:Hide()
	end
	function D.Back() if run.at > 1 then Go(run.at - 1) end end
	function D.Close()
		local e = run.entry
		run = nil
		D.window:Hide()
		D.seen[Kept(e)] = e.version
	end
	function D.Event(event)
		if event == "PLAYER_REGEN_DISABLED" then
			if D.window:IsShown() then
				away = true
				D.window:Hide()
			end
			return
		end
		if away then
			away = nil
			D.window:Show()
			Go(run.at)
		end
		local fn = waits
		waits = nil
		if fn then fn() end
	end
	function D.Changed()
		for _, page in ipairs(D.made) do if page.frame:IsShown() and page.Refresh then page.Refresh() end end
	end
	-- The welcome's page in the guide's place (Guide.lua:1764-1778), answered or still waiting for it.
	function D.Welcome(version, answered)
		me.AddInstaller({ version = version, account = true, title = "Glowey's Recipes", onFinish = Nothing,
			pages = { { title = "Welcome to Glowey's Recipes", build = function() return 1 end } } })
		if answered then D.seen.account = version end
		D.adds, D.wasDue = 0, false
	end
	return D
end

-- ---- a world ---------------------------------------------------------------------------------------------------
local DEFAULTS = { window = "recipes", blizzardLayout = false, newLayout = false, cardLook = false, cardStyle = "standard",
	cardMaterials = "lanes", cardChance = "graph", cardLookBefore = false, pinnedLook = "slim", lookTaken = 0, lookPicked = false }
-- (With o.startLook: what a first write to one of these keeps, as Core.lua's ns.Set.)
local KEEPS = { newLayout = true, cardLook = true, cardStyle = true, blizzardLayout = true, lookTaken = true, cardMaterials = true, cardChance = true }
local OURS = { newLayout = true, cardLook = true, cardStyle = true, cardLookBefore = true, cardMaterials = true, cardChance = true, pinnedLook = true }
local WRONG = {}     -- any other setting written, in any case (S31)
local PAGE = { old = 1, new = 1, standard = 1, bold = 1, lanes = 2, wall = 2, graph = 2, blocks = 2, full = 3, slim = 3, grid = 3 }

-- o: saved (the settings), db (our own saved file, DaylightRecipesDB), mark (lookTaken in the profile; nil: none saved), start (Daylight UI runs on
-- its unsaved start profile), refuse(key, value) (true: that setting isn't written), alone (no Daylight UI), welcoming (the welcome not answered),
-- startLook (ns.Get and ns.Set by the start look's rule, CARD_DEFAULT_PLAN.md 1 and 4a, not by "look already picked"),
-- noShown (no API.IsSetupShown), noWindow (our window can't be made), bare (neither ns.Window nor ns.PinnedList), wrap(me, w) (Daylight UI's calls
-- changed), setup(w). w.Next, Back, X, Escape, Click act as the player does, in whichever window is up. w.up: what is on the screen ({ window =
-- true, list = true }: the Recipes window, the pinned list); w.texts: the keys asked of ns.L.
--   The hidden mark is kept apart from the settings a player sees: w.mark is what is saved, w.marks what was written there. w.order: the key of
-- everything written, the mark's too, in order.
local function World(o)
	o = o or {}
	T.run(5)            -- (what an earlier world still waits for)
	EVENTS, ALL, FIGHT, SAID = {}, { UIParent }, false, {}
	DaylightRecipesDB = Copy(o.db)
	local w = { saved = Copy(o.saved or With()), writes = {}, switches = {}, grids = {}, fills = {}, log = {}, windows = {}, holds = {}, up = {},
		texts = {}, mark = o.mark, marks = {}, order = {}, start = o.start == true, refuse = o.refuse, o = o }
	local ns, heard = { ok = true, state = {}, standalone = o.alone and true or nil }, {}
	local D = Guides()
	w.ns, w.guides = ns, D
	ns.L = setmetatable({}, { __index = function(_, key)
		w.texts[key] = true
		return M(key)
	end })
	ns.Gold = function(text) return "|cffffd100" .. tostring(text) .. "|r" end
	ns.Print = function(text) SAID[#SAID + 1] = tostring(text) end

	-- The settings. (While the files load the saved ones aren't there yet: the defaults.)
	local loading = true
	local function Raw(key)
		local v
		if not loading and key == "lookTaken" then v = w.mark elseif not loading then v = w.saved[key] end
		if v == nil then v = DEFAULTS[key] end
		return v
	end
	local function Never()
		return o.startLook == true and not (Raw("lookPicked") == true or Raw("newLayout") == true or Raw("blizzardLayout") == true
			or Raw("cardStyle") == "bold" or Raw("lookTaken") ~= 0
			or Raw("cardMaterials") ~= DEFAULTS.cardMaterials or Raw("cardChance") ~= DEFAULTS.cardChance)
	end
	ns.Get = function(key)
		if (key == "newLayout" or key == "cardLook") and Never() then return true end
		return Raw(key)
	end
	-- What follows one written: Window.lua:1663-1688 (New Layout off by hand takes Card Look with it), who listens, Daylight UI's pages.
	local function Changed(key, value)
		if key == "newLayout" and not ns.Preview.quiet then ns.Preview.LayoutOff() end
		for _, fn in ipairs(heard.SettingChanged or {}) do fn(ADDON, key, value) end
		D.Changed()
	end
	local inside = false     -- (in Preview.SetCards)
	-- (False where nothing was written, as GloweyLib's Settings.lua:136-142 says it. Any write makes a start profile of Daylight UI's a saved one, the
	-- same value too: its Core.lua:1146-1150, DB.lua:1152-1160.)
	local function Save(key, value)
		if w.refuse and w.refuse(key, value) then return false end
		w.order[#w.order + 1] = key
		w.start = false
		if key == "lookTaken" then
			w.marks[#w.marks + 1] = value
			w.mark = value
		else
			w.writes[#w.writes + 1] = { key = key, value = value, inside = inside }
			if not (OURS[key] or o.startLook and key == "lookPicked") then WRONG[#WRONG + 1] = tostring(key) end
			w.saved[key] = value
		end
		Changed(key, value)
		return true
	end
	ns.Set = function(key, value)
		if o.startLook and KEEPS[key] and Raw("lookPicked") ~= true then
			if Never() then
				local quiet = ns.Preview.quiet
				ns.Preview.quiet = true
				Save("cardLook", true)
				Save("newLayout", true)
				ns.Preview.quiet = quiet
			end
			Save("lookPicked", true)
		end
		return Save(key, value)
	end
	-- (By the player, in the options.)
	function w.Put(key, value)
		w.start = false
		w.saved[key] = value
		Changed(key, value)
	end

	-- A fight, as GloweyLib's Host keeps what waits for its end (Host.lua:210-254): the latest asked for under a key, in the order first asked.
	local queue, order = {}, {}
	ns.Host = setmetatable({
		Fighting = function() return FIGHT end,
		AfterFight = function(fn, key)
			if not FIGHT then
				Safe(fn)
				return true
			end
			key = key or fn
			if queue[key] == nil then order[#order + 1] = key end
			queue[key] = fn
			return false
		end,
		Open = function(f) f:Show() end,
		Close = function(f) f:Hide() end,
		Shown = function(f) return type(f) == "table" and f:IsShown() end,
	}, { __index = function(_, name) return HOST[name] and Nothing or nil end })
	local function Queue()
		local list, fns = order, queue
		order, queue = {}, {}
		for _, key in ipairs(list) do Safe(fns[key]) end
	end
	-- first: "event" (the game's own order: the event, then the lockdown) or "lock".
	function w.Fight(first)
		if first == "lock" then FIGHT = true end
		D.Event("PLAYER_REGEN_DISABLED")
		Heard("PLAYER_REGEN_DISABLED")
		FIGHT = true
		T.run(1)
	end
	-- first: "queue" (what waited runs before any frame of ours hears the event) or "event".
	function w.Peace(first)
		FIGHT = false
		if first ~= "event" then Queue() end
		D.Event("PLAYER_REGEN_ENABLED")
		Heard("PLAYER_REGEN_ENABLED")
		if first == "event" then Queue() end
		T.run(1)
	end

	-- (StartProfile only where Guide.lua has it, as every other name: a call of one that isn't there raises, here as in the game.)
	ns.Guide = setmetatable({
		Welcoming = function() return o.welcoming == true end,
		StartProfile = GUIDE.StartProfile and function() return w.start end or nil,
		Hold = function(key, on) w.holds[key] = on and true or nil end,
		Pop = ns.Gold,
	}, { __index = function(_, name) return GUIDE[name] and Nothing or nil end })
	ns.Pad = setmetatable({}, { __index = function() return Nothing end })
	ns.API = { major = 1, Accent = function() return 1, 0.8, 0.2 end, Speed = { FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 },
		Colors = function() return setmetatable({}, { __index = function() return { 1, 1, 1 } end }) end,
		MotionOn = function() return true end, Fade = function(region, alpha) region:SetAlpha(alpha) end,
		Text = function(parent) return NewObj("FontString", nil, parent) end }
	if not (o.alone or o.noShown) then ns.API.IsSetupShown = function() return D.window:IsShown() end end
	ns.me = {}
	if not o.alone then for name, fn in pairs(D.me) do ns.me[name] = fn end end
	ns.me.On = function(event, fn)
		heard[event] = heard[event] or {}
		table.insert(heard[event], fn)
	end
	-- (An error in one is reported and the others still run: DaylightUI/API.lua:229-242, and Host.lua's own Fire.)
	function w.Tell(event) for _, fn in ipairs(heard[event] or {}) do Safe(fn) end end

	-- The Recipes window and the pinned list: whether they are on the screen, as each file says it (Window.lua:186, PinnedList.lua:1073).
	local function Screen(names, what)
		return setmetatable({ Shown = names.Shown and function() return w.up[what] == true end or nil },
			{ __index = function(_, name) return names[name] and Nothing or nil end })
	end
	if not o.bare then ns.Window, ns.PinnedList = Screen(WINDOW, "window"), Screen(LIST, "list") end

	-- The cards and our own window: what they are told, and no more than the contract says of them.
	ns.StyleCards = {}
	function ns.StyleCards.Grid(onPick)
		if onPick ~= nil and type(onPick) ~= "function" then error("Grid(onPick): a function or nil", 2) end
		local g, grid = { onPick = onPick, buttons = {} }, {}
		w.grids[#w.grids + 1] = g
		function grid.Fill(parent, list, width, columns)
			if parent == grid then error("Fill is called with a dot", 2) end
			w.log[#w.log + 1] = "Fill"
			if parent == nil then
				g.nilled = true
				return 0
			end
			local f = { parent = parent, width = width, columns = columns, list = {}, keys = {}, height = 200 + #w.fills }
			for i, c in ipairs(list) do
				f.list[i] = Copy(c)
				if c.key then f.keys[c.key] = f.list[i] end
			end
			w.fills[#w.fills + 1] = f
			-- (What was set before isn't said to hold for the new cards: it is set again.)
			g.fill, g.set = f, nil
			return f.height
		end
		function grid.Set(picked, now, state)
			if picked == grid then error("Set is called with a dot", 2) end
			if state ~= nil and state ~= "picked" and state ~= "off" then error("Set: no such state: " .. tostring(state), 2) end
			w.log[#w.log + 1] = "Set"
			g.set = { picked = Keys(picked), current = Keys(now), state = state }
		end
		function grid.Button(key)
			if not (g.fill and g.fill.keys[key]) then return nil end
			g.buttons[key] = g.buttons[key] or CreateFrame("Button", nil, g.fill.parent)
			return g.buttons[key]
		end
		return grid
	end
	function ns.StyleCards.Window(on)
		if o.noWindow then return nil end
		for _, name in ipairs({ "back", "next", "close" }) do
			if type(on[name]) ~= "function" then error("Window: no function " .. name, 2) end
		end
		local win = CreateFrame("Frame", nil, UIParent)
		win:Hide()
		win.page = CreateFrame("Frame", nil, win)
		win.page:SetSize(558, 1)
		local v = { win = win, on = on }
		function win.SetPage(p)
			if p == win then error("SetPage is called with a dot", 2) end
			v.page = { title = p.title, desc = p.desc, height = p.height, back = p.back, last = p.last, aim = p.aim }
		end
		w.windows[#w.windows + 1] = v
		return win
	end

	-- Which window is up: "dui", "own" or nil, and ours. Never two.
	function w.Where()
		local own
		for _, v in ipairs(w.windows) do
			if v.win:IsVisible() then
				T.ok(own == nil, "one window of ours at most")
				own = v
			end
		end
		local theirs = D.window:IsShown()
		T.ok(not (own and theirs), "one window at most, ours or Daylight UI's")
		return theirs and "dui" or own and "own" or nil, own
	end
	function w.Own()
		local _, v = w.Where()
		T.ok(v ~= nil, "(our window is up)")
		return v
	end
	-- The one grid whose cards can be seen.
	function w.Cards()
		local found
		for _, g in ipairs(w.grids) do
			if g.fill and #g.fill.list > 0 and g.fill.parent:IsVisible() then
				T.ok(found == nil, "one page's cards on show, not two pages' in one place"
					.. (found and (found.nilled or g.nilled) and " (put away with Fill(nil): the contract doesn't say that hides them)" or ""))
				found = g
			end
		end
		return found
	end
	function w.Page()
		local g = w.Cards()
		if not g then return nil end
		for key in pairs(g.fill.keys) do if PAGE[key] then return PAGE[key] end end
	end
	-- What the page's cards were last given.
	function w.State()
		local g = w.Cards()
		T.ok(g ~= nil, "(cards are on show)")
		T.ok(g.set ~= nil, "the cards on show were given their picks after they were filled")
		return g.set
	end
	function w.Picture()
		local s = w.State()
		return ("page %s, picked %s, current %s, %s"):format(tostring(w.Page()), s.picked, s.current, tostring(s.state))
	end
	-- What the cards were told while fn ran: "Fill Set".
	function w.During(fn)
		local from = #w.log
		fn()
		return table.concat(w.log, " ", from + 1)
	end
	function w.Titles()
		local where, v = w.Where()
		if where == "dui" then return D.title, D.desc end
		return v.page.title, v.page.desc
	end

	-- (A click hands its button and the mouse's over; Escape nothing.)
	local PRESSED = CreateFrame("Button")
	function w.Next()
		if w.Where() == "dui" then D.Next() else w.Own().on.next(PRESSED, "LeftButton", false) end
		T.run(1)
	end
	function w.Back()
		if w.Where() == "dui" then
			D.Back()
		else
			local v = w.Own()
			T.ok(v.page.back ~= false, "(there is a Back to press)")
			v.on.back(PRESSED, "LeftButton", false)
		end
		T.run(1)
	end
	function w.X()
		if w.Where() == "dui" then D.Close() else w.Own().on.close(PRESSED, "LeftButton", false) end
		T.run(1)
	end
	function w.Escape()
		if w.Where() == "dui" then D.Close() else w.Own().on.close() end
		T.run(1)
	end
	function w.To(page)
		for _ = 1, 6 do
			local at = w.Page()
			T.ok(at ~= nil, "(a page is on show)")
			if at == page then return end
			if at < page then w.Next() else w.Back() end
		end
		error("page " .. page .. " can't be reached", 2)
	end
	-- False when the card is off: such a card doesn't pick (test_stylecards.lua).
	function w.Click(key)
		local g = w.Cards()
		T.ok(g ~= nil and g.fill.keys[key] ~= nil, "(the card " .. key .. " is on show)")
		if g.set and g.set.state == "off" then return false end
		if g.onPick then g.onPick(key) end
		T.run(1)
		return true
	end
	function w.Pick(...)
		for i = 1, select("#", ...) do
			local key = select(i, ...)
			w.To(PAGE[key])
			w.Click(key)
		end
	end
	-- To the last page, and its button.
	function w.Finish()
		w.To(3)
		w.Next()
	end
	-- (No timer is played: what Open does, it does at once.)
	function w.Open(after) ns.Styles.Open(after) end
	-- An `after` that counts its calls and notes what was up and saved at the last one.
	function w.After()
		local a = { n = 0 }
		function a.fn()
			a.n = a.n + 1
			a.up = w.Where()
			a.saved = Flat(w.saved)
		end
		return a
	end

	if o.wrap then o.wrap(ns.me, w) end
	if o.setup then o.setup(w) end
	Load(ns, "WindowPreview.lua")
	local SetCards = ns.Preview.SetCards
	ns.Preview.SetCards = function(on)
		w.switches[#w.switches + 1] = on
		inside = true
		SetCards(on)
		inside = false
	end
	Load(ns, "Modules/Styles.lua")
	T.eq(type(ns.Styles), "table", "(Modules/Styles.lua gives ns.Styles)")
	loading = false
	return w
end
local function Both(fn)
	fn({}, "Daylight UI's window")
	fn({ alone = true }, "our window")
end
-- The next login: our own saved file as the session before (w) left it, and its profile. more: what is another by then ({ saved = ..., mark = 0 }:
-- a character on another profile).
local function Login(w, more)
	local now = World(Plus({ saved = w.saved, mark = w.mark, start = w.start, db = DaylightRecipesDB, alone = w.o.alone,
		startLook = w.o.startLook }, more))
	now.Tell("Login")
	return now
end

-- ---- the looks -------------------------------------------------------------------------------------------------
-- What a player can have saved (a default isn't), the card that is Current then, and what is saved for each card picked, after Finish (S7) as after
-- the login of a profile that takes the account's picks (S38): by hand, from the contract's "Commit" and WindowPreview.lua:82-128.
local LOOKS = { "old", "new", "standard", "bold" }
local BOLD = { newLayout = true, cardLook = true, cardStyle = "bold" }
local STARTS = {
	{ "Original", {}, "old", {
		old = {},
		new = { newLayout = true },
		standard = { newLayout = true, cardLook = true },
		bold = { newLayout = true, cardLook = true, cardStyle = "bold" } } },
	{ "Blizzard Layout", { blizzardLayout = true }, "old", {
		old = { blizzardLayout = true },
		new = { blizzardLayout = true, newLayout = true },
		standard = { blizzardLayout = true, newLayout = true, cardLook = true },
		bold = { blizzardLayout = true, newLayout = true, cardLook = true, cardStyle = "bold" } } },
	{ "New Layout", { newLayout = true }, "new", {
		old = { newLayout = false },
		new = { newLayout = true },
		standard = { newLayout = true, cardLook = true, cardLookBefore = true },
		bold = { newLayout = true, cardLook = true, cardLookBefore = true, cardStyle = "bold" } } },
	{ "Card Look: Standard", { newLayout = true, cardLook = true }, "standard", {
		old = { newLayout = false, cardLook = false },
		new = { newLayout = true, cardLook = false },
		standard = { newLayout = true, cardLook = true },
		bold = { newLayout = true, cardLook = true, cardStyle = "bold" } } },
	{ "Card Look: Bold", BOLD, "bold", {
		old = { newLayout = false, cardLook = false, cardStyle = "bold" },
		new = { newLayout = true, cardLook = false, cardStyle = "bold" },
		standard = { newLayout = true, cardLook = true, cardStyle = "standard" },
		bold = BOLD } },
	{ "Card Look over New Layout", { newLayout = true, cardLook = true, cardLookBefore = true }, "standard", {
		old = { newLayout = false, cardLook = false, cardLookBefore = false },
		new = { newLayout = true, cardLook = false, cardLookBefore = false },
		standard = { newLayout = true, cardLook = true, cardLookBefore = true },
		bold = { newLayout = true, cardLook = true, cardLookBefore = true, cardStyle = "bold" } } },
	-- (A saved profile can hold it: New Layout off is the old window, whatever cardLook says.)
	{ "Card Look saved on, New Layout off", { cardLook = true }, "old", {
		old = { cardLook = true },
		new = { newLayout = true, cardLook = false },
		standard = { newLayout = true, cardLook = true },
		bold = { newLayout = true, cardLook = true, cardStyle = "bold" } } },
	-- (The owner's second profile: Bold saved under Card Look switched off, so what is in use is New Layout.)
	{ "New Layout, Bold saved with Card Look off, Blizzard Layout on", { blizzardLayout = true, newLayout = true, cardStyle = "bold" }, "new", {
		old = { blizzardLayout = true, newLayout = false, cardStyle = "bold" },
		new = { blizzardLayout = true, newLayout = true, cardStyle = "bold" },
		standard = { blizzardLayout = true, newLayout = true, cardLook = true, cardLookBefore = true, cardStyle = "standard" },
		bold = { blizzardLayout = true, newLayout = true, cardLook = true, cardLookBefore = true, cardStyle = "bold" } } },
}

-- The pages, word for word: the fixes' two descriptions over Amendment 2 over Amendment 1's table over the contract's.
local WORDS = {
	{ title = "Recipes Window", desc = "Click a look. Finish, on the last page, saves the picks for all characters.", columns = 2, cards = {
		{ "old", "compact", "Compact Layout", "Narrow window, one line per recipe." },
		{ "new", "new", "New Layout", "Skill and source under each recipe, costs on route steps." },
		{ "standard", "standard", "Card Look: Standard", "Wide window with cards: lists and details." },
		{ "bold", "bold", "Card Look: Bold", "Wide window with cards: more color, pictures and bars." } } },
	{ title = "Card Look: Bold", desc = "Choices for Card Look: Bold. A click here picks that look too.", columns = 2, cards = {
		"Materials View",
		{ "lanes", "lanes", "Lanes", "Grouped by source." },
		{ "wall", "wall", "Wall", "One grid of large icons." },
		"Chance View",
		{ "graph", "graph", "Graph", "Drag along it to see the chance at each skill." },
		{ "blocks", "blocks", "Blocks", "One block per skill point, with its chance." } } },
	{ title = "Pinned List Look", desc = "The queue's materials in a small window. Pop Out List or /recipes list opens it.", columns = 3, cards = {
		{ "full", "full", "Full List", "Icons, amounts, costs and bars." },
		{ "slim", "slim", "Slim Tracker", "One line per material." },
		{ "grid", "grid", "Icon Grid", "Icons with the amount still needed." } } },
}
local BLIZZARD = { "old", "blizzard", "Blizzard Layout", "Laid out like the game's window, profession tabs on the left." }
local function Listed(list)
	local out = {}
	for i, c in ipairs(list) do
		if c.head ~= nil then
			out[i] = "# " .. tostring(c.head)
		else
			out[i] = table.concat({ tostring(c.key), tostring(c.sample), tostring(c.name), tostring(c.line) }, " | ")
		end
	end
	return table.concat(out, " / ")
end
-- first: the first card, where it isn't the one above.
local function Wanted(page, first)
	local out = {}
	for i, c in ipairs(WORDS[page].cards) do
		if i == 1 and first then c = first end
		out[i] = type(c) == "string" and "# " .. M(c) or table.concat({ c[1], c[2], M(c[3]), M(c[4]) }, " | ")
	end
	return table.concat(out, " / ")
end
local WAITS = "Pick a Look opens once the fight ends."
local CLOSE = "Close Daylight UI's setup window, then open Pick a Look again."
local NEEDS = "Needs the Recipes Window, picked under Profession Window in the settings."
-- (Everything in chat so far, in order, against these texts from ns.L.)
local function Said(what, ...)
	local want = {}
	for i = 1, select("#", ...) do want[i] = M((select(i, ...))) end
	T.eq(table.concat(SAID, " / "), table.concat(want, " / "), what)
end
local function SaidCount(text)
	local n = 0
	for _, line in ipairs(SAID) do if Plain(line) == text then n = n + 1 end end
	return n
end

-- ---- what it gives, and its pages --------------------------------------------------------------------------------
-- FAULT: the guide added as the file loads or at login (it takes the welcome's place in Daylight UI); a second way in, such as Finish, left
-- on ns.Styles; Open handing on what a call in it gave; a mark or a record made at the login of a player who never pressed Finish.
T.case("S1 the file gives Open and nothing else, and does nothing by itself", function()
	Both(function(o, where)
		local w = World(o)
		local names = {}
		for name, v in pairs(w.ns.Styles) do
			if type(v) == "function" and not tostring(name):find("^_") then names[#names + 1] = tostring(name) end
		end
		T.eq(table.concat(names, " "), "Open", where .. ": the public functions")
		w.Tell("Login")
		for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do Heard(event) end
		T.run(60)
		T.eq(w.Where(), nil, where .. ": nothing opens by itself")
		T.eq(w.guides.adds, 0, where .. ": no guide added by itself")
		T.eq(#w.order + #SAID, 0, where .. ": nothing written or said, the mark neither")
		T.eq(DaylightRecipesDB, nil, where .. ": our saved file isn't touched")
		T.ok((w.ns.Styles.Open()) == nil, where .. ": Open gives nothing back")
		T.eq(w.Where(), o.alone and "own" or "dui", where .. ": and it opens")
	end)
end)

-- FAULT: an old text of the contract; a text written past ns.L, or a whole key put together from two ("Card Look: " .. Bold); a command inside
-- a key, where a translation could change it; a sample left out or another card's; build giving back no height; page 2 without its headings.
T.case("S2 the three pages in both windows: titles, descriptions, cards, samples, headings, columns", function()
	Both(function(o, where)
		o.saved = With(BOLD)
		local w = World(o)
		w.Open()
		for n, page in ipairs(WORDS) do
			w.To(n)
			local at, fill = where .. ", page " .. n, w.Cards().fill
			local title, desc = w.Titles()
			T.eq(title, M(page.title), at .. ": title")
			T.eq(desc, M(page.desc), at .. ": description")
			T.eq(Listed(fill.list), Wanted(n), at .. ": cards")
			T.eq(fill.columns, page.columns, at .. ": columns")
			T.eq(fill.width, 558, at .. ": width")
			if not o.alone then
				T.eq(w.guides.made[n].height, fill.height, at .. ": build gives back the height the cards take")
				T.eq(w.guides.entry.pages[n].groups, nil, at .. ": no settings rows")
			end
		end
		T.ok(w.texts["The queue's materials in a small window. Pop Out List or %s opens it."], where .. ", page 3: its key has %s for the command")
		if not o.alone then
			T.eq(#w.guides.entry.pages, 3, "three pages")
			T.eq(Plain(w.guides.entry.title), "Glowey's Recipes", "the guide's title")
		end
	end)
end)

-- FAULT: the list of page 1 made once, as the file loads or at the first opening.
T.case("S3 the look under New Layout is Compact Layout, or Blizzard Layout while that setting is on, asked at each opening", function()
	Both(function(o, where)
		local w = World(o)
		for i, on in ipairs({ false, true, false, true }) do
			w.Put("blizzardLayout", on)
			w.Put("newLayout", i == 4)
			w.Open()
			T.eq(Listed(w.Cards().fill.list), Wanted(1, on and BLIZZARD or nil), ("%s, opening %d: Blizzard Layout %s"):format(where, i, tostring(on)))
			w.X()
		end
		if not o.alone then
			w.Put("blizzardLayout", false)
			w.guides.Button()
			T.eq(Listed(w.Cards().fill.list), Wanted(1), "from Daylight UI's own button too")
		end
	end)
end)

-- ---- picked and Current -----------------------------------------------------------------------------------------
-- FAULT: cardLook read without newLayout under it (Current on Standard while the old window is up); all dimmed before any click; two of
-- Bold's cards tagged Current while another look is in use (Amendment 1, behavior 6); page 2's saved choices ticked, or its cards off, then.
T.case("S4 as it opens, the look in use is picked and Current on each page, page 2 has neither without Bold, and nothing is dimmed", function()
	Both(function(o, where)
		local function Is(w, keys, what)
			local s = w.State()
			T.eq(s.picked, keys, what .. ": picked")
			T.eq(s.current, keys, what .. ": Current")
			T.eq(s.state, nil, what .. ": nothing dimmed")
		end
		for _, start in ipairs(STARTS) do
			local at = where .. ", " .. start[1]
			o.saved = Plus(With(start[2]), { pinnedLook = "grid" })
			local w = World(o)
			w.Open()
			Is(w, start[3], at .. ", page 1")
			w.To(3)
			Is(w, "grid", at .. ", page 3")
		end
		o.saved = With()
		local w = World(o)
		w.Open()
		w.To(3)
		Is(w, "slim", where .. ", page 3, no look of the list saved")
		for keys, more in pairs({ ["graph lanes"] = {}, ["blocks wall"] = { cardMaterials = "wall", cardChance = "blocks" } }) do
			o.saved = With(Plus(BOLD, more))
			w = World(o)
			w.Open()
			w.To(2)
			Is(w, keys, where .. ", page 2 with Bold in use")
		end
		for _, start in ipairs(STARTS) do
			if start[3] ~= "bold" then
				local at = where .. ", " .. start[1] .. ", page 2"
				for _, more in ipairs({ {}, { cardMaterials = "wall", cardChance = "blocks" } }) do
					o.saved = With(Plus(start[2], more))
					w = World(o)
					w.Open()
					w.To(2)
					T.eq(w.Picture(), "page 2, picked , current , nil", at .. (more.cardChance and ", Wall and Blocks saved" or "") .. ": none of the four is picked or Current, and none is off")
				end
				o.saved = With(start[2])
				w = World(o)
				w.Open()
				w.Pick("bold")
				w.To(2)
				T.eq(w.State().picked, "graph lanes", at .. " with Bold picked: what it would have is picked")
				T.eq(w.State().current, "", at .. " with Bold picked, not in use yet: none is Current")
				w.Click("wall")
				T.eq(w.State().current, "", at .. ": nor after a click there")
			end
		end
	end)
end)

-- FAULT: Current moved with the pick; a second click on a card taking its pick off; a page's picks lost by going on and back; one heading's
-- pick taking the other's away on page 2.
T.case("S5 a click moves the pick, dims the others and leaves Current where it was; Back and Next keep the picks", function()
	Both(function(o, where)
		o.saved = With()
		local w = World(o)
		w.Open()
		for _, key in ipairs({ "new", "standard", "bold", "bold" }) do
			w.Click(key)
			local s = w.State()
			T.eq(s.picked, key, where .. ": picked")
			T.eq(s.current, "old", where .. ": Current")
			T.eq(s.state, "picked", where .. ": the others dimmed")
		end
		w.To(2)
		w.Click("wall")
		T.eq(w.State().picked, "graph wall", where .. ": Wall, and the chance as it was")
		T.eq(w.State().state, "picked", where .. ": the others dimmed on page 2")
		w.Click("blocks")
		T.eq(w.State().picked, "blocks wall", where .. ": one under each heading")
		w.To(3)
		w.Click("full")
		T.eq(w.State().picked, "full", where .. ": page 3, picked")
		T.eq(w.State().current, "slim", where .. ": page 3, Current")
		T.eq(w.State().state, "picked", where .. ": page 3, the others dimmed")
		w.To(1)
		T.eq(w.State().picked, "bold", where .. ": page 1 again")
		T.eq(w.State().state, "picked", where .. ": page 1 again, dimmed as it was left")
		w.To(2)
		T.eq(w.State().picked, "blocks wall", where .. ": page 2 again")
		w.To(3)
		T.eq(w.State().picked, "full", where .. ": page 3 again")
		w.X()
	end)
end)

-- ---- what is written --------------------------------------------------------------------------------------------
-- FAULT: a write at the click; one on the way out (the picks kept, or a look "put back", at the X or Escape); the account's record made there, so that
-- the other characters get what was never saved.
T.case("S6 from each look, every card clicked and then the X or Escape: the whole settings table as it was, and no record", function()
	Both(function(o, where)
		for _, start in ipairs(STARTS) do
			for _, way in ipairs({ "X", "Escape" }) do
				local at = ("%s, %s, %s"):format(where, start[1], way)
				o.saved = With(start[2])
				local w = World(o)
				w.Open()
				for _, key in ipairs({ "old", "new", "standard", "bold", "lanes", "wall", "graph", "blocks", "full", "slim", "grid" }) do
					w.Pick(key)
					T.eq(#w.writes, 0, at .. ": nothing written by a click on " .. key)
				end
				w[way]()
				T.eq(w.Where(), nil, at .. ": closed")
				T.run(10)
				T.eq(#w.order + #w.switches, 0, at .. ": nothing written on the way out, the mark neither")
				T.eq(Flat(w.saved), Flat(With(start[2])), at .. ": the whole table")
				T.eq(DaylightRecipesDB, nil, at .. ": no record for the account")
			end
		end
	end)
end)

-- FAULT: Finish leaving a key of the look before it (cardLook on under the old window), New Layout not put back, a value written that was
-- there already, blizzardLayout switched off for New Layout.
T.case("S7 from each look, each card picked and Finish: the whole settings table is the one worked out by hand", function()
	Both(function(o, where)
		for _, start in ipairs(STARTS) do
			for _, want in ipairs(LOOKS) do
				local at = ("%s, from %s, %s picked"):format(where, start[1], want)
				o.saved = With(start[2])
				local w = World(o)
				w.Open()
				w.Pick(want)
				w.To(3)
				T.eq(#w.writes, 0, at .. ": nothing before Finish")
				w.Next()
				T.eq(Flat(w.saved), Flat(With(start[4][want])), at)
				T.eq(w.Where(), nil, at .. ": closed")
			end
		end
	end)
end)

-- FAULT: cardLook or cardLookBefore written past Preview.SetCards; the style written after the switch (the window drawn twice, first in the
-- wrong style).
T.case("S8 Card Look goes on and off through Preview.SetCards alone, its style written before", function()
	for _, start in ipairs(STARTS) do
		for _, want in ipairs(LOOKS) do
			local at = ("from %s, %s picked"):format(start[1], want)
			local w = World({ saved = With(start[2]) })
			w.Open()
			w.Pick(want)
			w.Finish()
			local style, switched
			for i, e in ipairs(w.writes) do
				if e.key == "cardLook" or e.key == "cardLookBefore" then T.ok(e.inside, at .. ": " .. e.key .. " written by SetCards") end
				if e.key == "cardStyle" then style = i end
				if e.inside and not switched then switched = i end
			end
			if style and switched then T.ok(style < switched, at .. ": the style first") end
		end
	end
end)

-- FAULT: Finish writing what is in use (a click on it, or none); the look read as the picker opened written back over one the player turned on
-- meanwhile.
T.case("S9 Finish with nothing clicked, or with the look in use clicked, writes and says nothing", function()
	Both(function(o, where)
		for _, start in ipairs(STARTS) do
			for i, clicks in ipairs({ {}, { start[3], "slim" }, { "new", "full", start[3], "slim" } }) do
				local at = ("%s, %s, clicks %d"):format(where, start[1], i)
				o.saved = With(start[2])
				local w = World(o)
				w.Open()
				w.Pick(unpack(clicks))
				w.Finish()
				T.eq(w.Where(), nil, at .. ": closed")
				T.eq(#w.writes + #w.switches, 0, at .. ": nothing written")
				T.eq(Flat(w.saved), Flat(With(start[2])), at .. ": the whole table")
				T.eq(#SAID, 0, at .. ": nothing said")
			end
		end
		for _, clicks in ipairs({ {}, { "new" } }) do
			o.saved = With()
			local w = World(o)
			w.Open()
			w.Pick(unpack(clicks))
			w.Put("newLayout", true)
			w.Finish()
			T.eq(#w.writes, 0, where .. ": New Layout turned on in the options meanwhile, " .. #clicks .. " clicks")
			T.eq(Flat(w.saved), Flat(With({ newLayout = true })), where .. ": and it stays")
		end
	end)
end)

-- FAULT: Bold's two written with another look picked last, or unclicked, or as they were.
T.case("S10 Bold's own choices are written only with Bold as the outcome, and only where clicked and different", function()
	local plays = {
		{ "Bold in use, page 1 not clicked", BOLD, { "wall", "blocks" }, { cardMaterials = "wall", cardChance = "blocks" } },
		{ "Bold in use, one of the two", BOLD, { "blocks" }, { cardChance = "blocks" } },
		{ "Bold picked too", {}, { "bold", "wall", "blocks" }, Plus(BOLD, { cardMaterials = "wall", cardChance = "blocks" }) },
		{ "Bold picked, nothing on its page", {}, { "bold" }, BOLD },
		{ "Bold picked, then Standard", {}, { "bold", "wall", "blocks", "standard" }, { newLayout = true, cardLook = true } },
		{ "Bold in use, then New Layout", BOLD, { "wall", "blocks", "new" }, { cardLook = false } },
		{ "back to the defaults", Plus(BOLD, { cardMaterials = "wall", cardChance = "blocks" }), { "lanes", "graph" }, { cardMaterials = "lanes", cardChance = "graph" } },
	}
	local kept = {
		{ "the ones in use clicked", BOLD, { "lanes", "graph" } },
		{ "clicked away and back", Plus(BOLD, { cardMaterials = "wall" }), { "lanes", "blocks", "wall", "graph" } },
	}
	Both(function(o, where)
		for _, p in ipairs(plays) do
			o.saved = With(p[2])
			local w = World(o)
			w.Open()
			w.Pick(unpack(p[3]))
			w.Finish()
			T.eq(Flat(w.saved), Flat(With(Plus(p[2], p[4]))), where .. ": " .. p[1])
		end
		for _, p in ipairs(kept) do
			o.saved = With(p[2])
			local w = World(o)
			w.Open()
			w.Pick(unpack(p[3]))
			w.Finish()
			T.eq(#w.writes, 0, where .. ": " .. p[1] .. ": nothing written")
		end
	end)
end)

-- FAULT: the list's look written with every Finish; lost when nothing on page 1 was clicked.
T.case("S11 the pinned list's look is written only when clicked and different", function()
	local plays = {
		{ "none saved, Full List", {}, { "full" }, { pinnedLook = "full" } },
		{ "Icon Grid saved, Slim Tracker", { pinnedLook = "grid" }, { "slim" }, { pinnedLook = "slim" } },
		{ "none saved, Slim Tracker", {}, { "slim" }, {} },
		{ "clicked away and back", {}, { "full", "grid", "slim" }, {} },
		{ "with a look", {}, { "new", "grid" }, { newLayout = true, pinnedLook = "grid" } },
		{ "Icon Grid saved, a look alone", { pinnedLook = "grid" }, { "new" }, { newLayout = true, pinnedLook = "grid" } },
	}
	Both(function(o, where)
		for _, p in ipairs(plays) do
			o.saved = With(p[2])
			local w = World(o)
			w.Open()
			w.Pick(unpack(p[3]))
			w.Finish()
			T.eq(Flat(w.saved), Flat(With(Plus(p[2], p[4]))), where .. ": " .. p[1])
		end
	end)
end)

-- ---- the Recipes window not in use; the line after Finish ----------------------------------------------------------
-- FAULT: the setting asked only in Open, which Daylight UI's "Setup guide" button goes past; page 1 or 2 off without a word why, or still saying so
-- once the Recipes window is in use again (Daylight UI has a copy of the words); the picks made before the setting changed written all the
-- same; pinnedLook held back with them.
T.case("S12 the Recipes window not in use: pages 1 and 2 are off, say why and write nothing, the pinned list's look still works", function()
	for _, other in ipairs({ "game", "pane" }) do
		for _, saved in ipairs({ {}, BOLD }) do
			local w = World({ saved = With(saved) })
			w.Open()
			w.X()
			w.Put("window", other)
			T.eq(w.guides.Button(), true, other .. ": started by Daylight UI's own button")
			for page = 1, 2 do
				w.To(page)
				T.eq(w.State().state, "off", ("%s: page %d is off"):format(other, page))
				T.eq(select(2, w.Titles()), M(NEEDS), ("%s: page %d says why"):format(other, page))
			end
			w.To(3)
			T.eq(w.State().state, nil, other .. ": page 3 is not")
			T.eq(w.Click("grid"), true, other .. ": Icon Grid takes a click")
			w.Finish()
			T.eq(Flat(w.saved), Flat(With(Plus(saved, { window = other, pinnedLook = "grid" }))), other .. ": the list's look alone is written")
			w.Put("window", "recipes")
			w.guides.Button()
			for page = 1, 2 do
				w.To(page)
				T.eq(select(2, w.Titles()), M(WORDS[page].desc), ("%s: the Recipes window in use again: page %d's own words"):format(other, page))
				T.eq(w.State().state, nil, ("%s: and page %d's cards on"):format(other, page))
			end
		end
	end
	Both(function(o, where)
		o.saved = With()
		local w = World(o)
		w.Open()
		w.Pick("bold", "wall", "blocks", "grid")
		w.Put("window", "game")
		for page = 2, 1, -1 do
			w.To(page)
			T.eq(w.State().state, "off", ("%s: page %d is off from then on"):format(where, page))
			if o.alone then T.eq(select(2, w.Titles()), M(NEEDS), ("%s: page %d says why"):format(where, page)) end
		end
		w.Finish()
		T.eq(Flat(w.saved), Flat(With({ window = "game", pinnedLook = "grid" })), where .. ": changed after the clicks")
		T.eq(#w.switches, 0, where .. ": SetCards not called")
	end)
end)

-- FAULT: the line said on every Finish, or with a tour to follow, or on the X; said twice; written in plain English.
T.case("S13 one line after a Finish that wrote something with no `after`, and none otherwise", function()
	Both(function(o, where)
		local function Run(way, after, ...)
			o.saved = With()
			local w = World(o)
			w.Open(after)
			w.Pick(...)
			w[way]()
			T.run(5)
			return #SAID
		end
		T.eq(Run("Finish", nil, "bold"), 1, where .. ": a look picked: one line")
		T.eq(Plain(SAID[1]), "Look saved. Type /recipes to see it.", where .. ": what it says")
		T.ok(SAID[1]:find("\1Look saved. Type ", 1, true) ~= nil, where .. ": through ns.L")
		T.eq(Run("Finish", nil, "grid"), 1, where .. ": the pinned list's look alone was written: one line")
		T.eq(Run("Finish", nil), 0, where .. ": nothing clicked: none")
		T.eq(Run("Finish", nil, "old", "slim"), 0, where .. ": nothing written: none")
		T.eq(Run("Finish", Nothing, "bold", "grid"), 0, where .. ": a tour to follow: none")
		T.eq(Run("X", nil, "bold", "grid"), 0, where .. ": the X: none")
		T.eq(Run("Escape", nil, "bold", "grid"), 0, where .. ": Escape: none")
	end)
end)

-- ---- Daylight UI's guide ------------------------------------------------------------------------------------------
-- FAULT: the version raised, or left out (Daylight UI takes 1): the guide opens by itself at every login. The number asked for before the guide
-- is added (the character's is given then), or one kept by character: the welcome's record written over, and the welcome is back.
T.case("S14 the guide's version is the number the account last saw: never due, and that record stays as it was", function()
	for _, seen in ipairs({ { account = 20261201, character = 4 }, { account = 20261201, character = 20270101 }, { character = 7 }, { account = 3 }, {} }) do
		for _, welcomed in ipairs(seen.account and { false, true } or { false }) do
			for _, way in ipairs({ "Finish", "X" }) do
				local at = ("account %s, character %s%s, %s"):format(tostring(seen.account), tostring(seen.character), welcomed and ", over the welcome's page" or "", way)
				local w = World({ setup = function(w)
					w.guides.seen = Copy(seen)
					if welcomed then w.guides.Welcome(seen.account, true) end
				end })
				local D = w.guides
				for i = 1, 2 do
					w.Open()
					T.eq(w.Where(), "dui", at .. ": in Daylight UI's window")
					T.eq(D.entry.version, seen.account or 0, at .. ": its version, opening " .. i)
					T.eq(D.entry.account, true, at .. ": one for the account")
					w.Pick("new", "grid", "old")
					w[way]()
					T.eq(D.seen.account or 0, seen.account or 0, at .. ": the account's record")
					T.eq(D.seen.character, seen.character, at .. ": the character's")
					T.eq(D.Due() or D.wasDue, false, at .. ": never due")
					T.ok(D.gave ~= true and not D.entry.reload, at .. ": no reload asked for")
				end
			end
		end
	end
end)

-- FAULT: the welcome's page replaced while it waits for its answer (its buttons gone, and the welcome with them); a window put over Daylight
-- UI's setup window, or a running guide's pages changed under it.
T.case("S15 the welcome's page is left alone while unanswered; nothing opens over Daylight UI's setup window", function()
	local w = World({ saved = With(), welcoming = true, setup = function(w) w.guides.Welcome(5, false) end })
	local D, a = w.guides, w.After()
	w.Open(a.fn)
	T.eq(w.Where(), "own", "the welcome unanswered: our own window")
	T.eq(D.adds, 0, "no guide added")
	T.ok(D.entry.version == 5 and #D.entry.pages == 1 and D.Due(), "the welcome's page is there and still due")
	T.eq(Listed(w.Cards().fill.list), Wanted(1), "with the same cards")
	w.Pick("new")
	w.Finish()
	T.eq(Flat(w.saved), Flat(With({ newLayout = true })), "and it works")
	T.eq(a.n, 1, "`after` once")

	w = World({ saved = With() })
	D, a = w.guides, w.After()
	D.window:Show()     -- (Daylight UI's own setup, or another plugin's guide)
	w.Open(a.fn)
	T.eq(a.n, 1, "the setup window up: `after` at once")
	Said("and one line", CLOSE)
	T.eq(D.adds + D.runs, 0, "no guide added or shown")
	T.eq(select(2, w.Where()), nil, "and no window of ours over it")

	w = World({ saved = With() })
	D = w.guides
	w.Open()
	w.Pick("bold", "wall")
	local adds, was, again = D.adds, w.Picture(), w.After()
	w.Open(again.fn)
	T.eq(again.n, 1, "the picker itself up there, asked for again: `after` at once")
	T.eq(D.adds, adds, "the running guide isn't changed")
	T.eq(w.Picture(), was, "its page and picks stay")
	w.Finish()
	T.eq(Flat(w.saved), Flat(With(Plus(BOLD, { cardMaterials = "wall" }))), "and are written")
end)

-- FAULT: a call not guarded; a no taken for a yes, and nothing opens; InstallerSeen's nil handed on as the version (1, then: due at every
-- login); the three calls looked for one by one, so the guide in place is replaced before the missing one is found.
T.case("S16 one of Daylight UI's calls missing, raising or saying no: our own window with the same cards, and no error", function()
	local function Raise() error("trouble of Daylight UI's own") end
	local function Say(v) return function() return v end end
	-- (true: one of the three isn't there, so none of them is called.)
	local faults = {
		{ "no calls at all", function(_, w) w.ns.me = nil end, true },
		{ "no AddInstaller", function(me) me.AddInstaller = nil end, true },
		{ "no ShowInstaller", function(me) me.ShowInstaller = nil end, true },
		{ "no InstallerSeen", function(me) me.InstallerSeen = nil end, true },
		{ "AddInstaller raises", function(me) me.AddInstaller = Raise end },
		{ "AddInstaller says no", function(me) me.AddInstaller = Say(false) end },
		{ "AddInstaller says no the second time", function(me)
			local Add, n = me.AddInstaller, 0
			me.AddInstaller = function(g)
				n = n + 1
				if n == 2 then return false end
				return Add(g)
			end
		end },
		{ "InstallerSeen raises", function(me) me.InstallerSeen = Raise end },
		{ "InstallerSeen gives nothing", function(me) me.InstallerSeen = Say(nil) end },
		{ "InstallerSeen gives a word", function(me) me.InstallerSeen = Say("3") end },
		{ "ShowInstaller raises", function(me) me.ShowInstaller = Raise end },
		{ "ShowInstaller says no", function(me) me.ShowInstaller = Say(false) end },
		{ "ShowInstaller gives nothing", function(me) me.ShowInstaller = Say(nil) end },
	}
	for _, fault in ipairs(faults) do
		local w = World({ saved = With(), wrap = fault[2] })
		local a = w.After()
		w.Open(a.fn)
		T.eq(w.Where(), "own", fault[1] .. ": our own window")
		T.eq(Listed(w.Cards().fill.list), Wanted(1), fault[1] .. ": the same cards")
		T.eq(w.guides.Due() or w.guides.wasDue, false, fault[1] .. ": no guide left due")
		if fault[3] then T.eq(w.guides.adds, 0, fault[1] .. ": the guide in place left alone") end
		T.eq(a.n, 0, fault[1] .. ": `after` waits for it to close")
		w.Pick("bold", "wall", "grid")
		w.Finish()
		T.eq(Flat(w.saved), Flat(With(Plus(BOLD, { cardMaterials = "wall", pinnedLook = "grid" }))), fault[1] .. ": Finish writes")
		T.eq(a.n, 1, fault[1] .. ": `after` once")
		T.noErrors(fault[1])
	end
end)

-- FAULT: ns.standalone not asked (the stand-in Host.lua gives for ns.me tried instead); API.IsSetupShown called where it isn't there.
T.case("S17 without Daylight UI: our own window, nothing asked of a guide; without IsSetupShown: no error", function()
	local asked = 0
	local function Trap()
		asked = asked + 1
		return true
	end
	local w = World({ alone = true, wrap = function(me) me.AddInstaller, me.ShowInstaller, me.InstallerSeen = Trap, Trap, function() return Trap() and 0 end end })
	w.Open()
	T.eq(w.Where(), "own", "our own window")
	T.eq(asked, 0, "none of the guide's calls made")
	w = World({ noShown = true })
	w.Open()
	T.eq(w.Where(), "dui", "a Daylight UI without IsSetupShown: its window all the same")
end)

-- ---- a new run, Refresh, Next and Back -----------------------------------------------------------------------------
-- FAULT: the picks emptied only in Open: a run from Daylight UI's "Setup guide" button would still have the last run's, and Finish write them.
T.case("S18 a new run starts with nothing picked, whoever starts it", function()
	local function Fresh(w, live, pinned, what)
		T.eq(w.Picture(), ("page 1, picked %s, current %s, nil"):format(live, live), what .. ": page 1")
		w.To(3)
		T.eq(w.Picture(), ("page 3, picked %s, current %s, nil"):format(pinned, pinned), what .. ": page 3")
		local n = #w.writes
		w.Finish()
		T.eq(#w.writes, n, what .. ": Finish writes nothing")
	end
	Both(function(o, where)
		o.saved = With()
		local w = World(o)
		w.Open()
		w.Pick("bold", "wall", "grid")
		w.X()
		w.Open()
		Fresh(w, "old", "slim", where .. ": opened again after the X")
		w.Open()
		w.Pick("bold", "wall", "grid")
		w.Finish()
		w.Open()
		Fresh(w, "bold", "grid", where .. ": opened again after a Finish")
	end)
	local w = World({ saved = With() })
	w.Open()
	w.Pick("bold", "wall", "grid")
	w.X()
	T.eq(w.guides.Button(), true, "(the button starts it)")
	Fresh(w, "old", "slim", "Daylight UI's button after the X")
	w.Open()
	w.Pick("new", "full")
	w.Finish()
	T.eq(w.guides.Button(), true, "(the button starts it)")
	Fresh(w, "new", "full", "Daylight UI's button after a Finish")
end)

-- FAULT: Refresh filling the cards again (new places at every setting changed, not only at the two that change page 1: S34), or working for a
-- page nobody sees: Daylight UI calls it at every setting changed for good.
T.case("S19 a page's Refresh sets its cards while it can be seen, and does nothing otherwise", function()
	local w = World({ saved = With() })
	local During = w.During
	w.Open()
	local first = rawget(w.guides.made[1].holder, "Refresh")
	T.eq(type(first), "function", "page 1 has a Refresh")
	local did = During(first)
	T.ok(did:find("Set", 1, true) ~= nil and not did:find("Fill", 1, true), "on show: Set, no Fill (" .. did .. ")")
	did = During(function() w.Put("winScale", 0.9) end)
	T.ok(not did:find("Fill", 1, true), "a setting changed while it shows: no Fill (" .. did .. ")")
	w.Next()
	T.eq(During(first), "", "page 1 behind another page: nothing")
	w.To(3)
	w.X()
	for i, page in ipairs(w.guides.made) do T.eq(During(rawget(page.holder, "Refresh")), "", "the window shut, page " .. i .. ": nothing") end
	T.eq(During(function() w.Put("winScale", 1) end), "", "a setting changed with the window shut: nothing")
	T.noErrors("Refresh")
end)

-- FAULT: page 2 passed by for a look that isn't Bold, on the way there or back; Finish on page 2; two pages' cards in one place; a controller put on
-- a card of page 2 without Bold, where one press too many would pick it.
T.case("S20 our own window: pages 1, 2 and 3 with every look, Back the same way, Finish on the last page", function()
	local w
	-- (bold: Bold is the outcome by then.)
	local function At(page, bold, what)
		T.eq(w.Page(), page, what .. ": the page")
		local p, g = w.Own().page, w.Cards()
		T.eq(p.height, g.fill.height, what .. ": its height is what the cards take")
		if page == 1 then T.eq(p.back, false, what .. ": no Back") else T.ok(p.back, what .. ": a Back") end
		T.eq(not not p.last, page == 3, what .. ": Finish on the last page only")
		if page == 2 and not bold then
			T.eq(p.aim, nil, what .. ": a controller doesn't start on a card")
		elseif p.aim ~= nil then
			local mine = false
			for _, b in pairs(g.buttons) do if b == p.aim then mine = true end end
			T.ok(mine, what .. ": a controller starts on a card of this page")
		end
	end
	for _, start in ipairs(STARTS) do
		for _, click in ipairs({ "nothing", "old", "new", "standard", "bold" }) do
			local at, look = ("%s, %s clicked"):format(start[1], click), click == "nothing" and start[3] or click
			w = World({ alone = true, saved = With(start[2]) })
			w.Open()
			At(1, start[3] == "bold", at .. ": opened")
			if click ~= "nothing" then w.Click(click) end
			for _, step in ipairs({ { "Next", 2 }, { "Next", 3 }, { "Back", 2 }, { "Back", 1 } }) do
				w[step[1]]()
				At(step[2], look == "bold", ("%s: %s, to page %d"):format(at, step[1], step[2]))
			end
			T.eq(w.State().picked, look, at .. ": the pick kept")
			w.To(3)
			w.Next()
			T.eq(w.Where(), nil, at .. ": Finish closes it")
		end
	end
end)

-- FAULT: page 2 off with another look (the owner's dead end); left out of the list (Daylight UI fixes it as the guide starts); a click there that
-- doesn't pick Bold, so Finish drops it without a word; Bold picked but page 1 not saying so; the two still ticked, or written, once another look is
-- picked after it.
T.case("S21 page 2 with another look: a click there picks Card Look: Bold with it, and another look on page 1 takes that back", function()
	-- What is clicked, what is picked then, and what Finish writes beside Bold itself.
	local clicks = { { "lanes", "graph lanes", {} }, { "wall", "graph wall", { cardMaterials = "wall" } }, { "graph", "graph lanes", {} },
		{ "blocks", "blocks lanes", { cardChance = "blocks" } } }
	Both(function(o, where)
		for _, start in ipairs(STARTS) do
			if start[3] ~= "bold" then
				o.saved = With(start[2])
				for _, c in ipairs(clicks) do
					local at = ("%s, %s, %s clicked"):format(where, start[1], c[1])
					local w = World(o)
					w.Open()
					w.Next()
					T.eq(w.Page(), 2, at .. ": always the second page")
					T.eq(w.Click(c[1]), true, at .. ": it takes the click")
					T.eq(w.Picture(), ("page 2, picked %s, current , picked"):format(c[2]), at .. ": page 2")
					w.Back()
					T.eq(w.Picture(), ("page 1, picked bold, current %s, picked"):format(start[3]), at .. ": Back, to page 1")
					T.eq(#w.order, 0, at .. ": nothing written before Finish")
					w.Finish()
					T.eq(Flat(w.saved), Flat(With(Plus(start[4].bold, c[3]))), at .. ": Finish")
				end
				for _, other in ipairs({ "old", "new", "standard" }) do
					local at = ("%s, %s, Wall and Blocks clicked, then %s"):format(where, start[1], other)
					local w = World(o)
					w.Open()
					w.Pick("wall", "blocks", other)
					w.To(2)
					T.eq(w.Picture(), "page 2, picked , current , nil", at .. ": page 2 is clear again")
					w.Pick("bold")
					w.To(2)
					T.eq(w.State().picked, "blocks wall", at .. ", then Bold: its picks are still there")
					w.Pick(other)
					w.Finish()
					T.eq(Flat(w.saved), Flat(With(start[4][other])), at .. ": Finish writes none of Bold's two")
				end
			end
		end
		o.saved = With(BOLD)
		local w = World(o)
		w.Open()
		w.To(2)
		T.eq(w.Picture(), "page 2, picked graph lanes, current graph lanes, nil", where .. ", Bold in use: page 2")
		w.Pick("new")
		w.To(2)
		T.eq(w.Picture(), "page 2, picked , current graph lanes, nil", where .. ", Bold in use, New Layout picked over it: page 2")
		w.Click("blocks")
		T.eq(w.Picture(), "page 2, picked blocks lanes, current graph lanes, picked", where .. ", then Blocks: Bold is back")
		w.Finish()
		T.eq(Flat(w.saved), Flat(With(Plus(BOLD, { cardChance = "blocks" }))), where .. ", then Finish")
		T.eq(#w.switches, 0, where .. ", then Finish: Card Look isn't switched")
	end)
end)

-- ---- a fight ------------------------------------------------------------------------------------------------------
-- FAULT: opened in the fight, or never; `after` run while it waits (the tour under the picker), or twice; the first of two asked in one fight
-- forgotten, and its tour never comes.
T.case("S22 asked for in a fight: one line, then it opens as the fight ends", function()
	Both(function(o, where)
		for _, first in ipairs({ "queue", "event" }) do
			local w = World(o)
			local a = w.After()
			w.Fight("event")
			w.Open(a.fn)
			T.eq(#SAID, 1, where .. ": one line")
			T.eq(SAID[1], M(WAITS), where .. ": what it says")
			T.run(30)
			T.eq(w.Where(), nil, where .. ": nothing opens in the fight")
			T.eq(w.guides.adds, 0, where .. ": no guide added in it")
			T.eq(a.n, 0, where .. ": `after` waits")
			w.Peace(first)
			T.eq(w.Where(), o.alone and "own" or "dui", where .. ": open once it ends")
			T.eq(w.Page(), 1, where .. ": on page 1")
			T.eq(#SAID, 1, where .. ": nothing more said")
			w.X()
			T.eq(a.n, 1, where .. ": `after` once in all")
		end
	end)
	-- (Two asks in one fight wait under one key, of which GloweyLib keeps the last alone: each has its own `after`, and each is called once.)
	Both(function(o, where)
		local w = World(o)
		local a, b = w.After(), w.After()
		w.Fight("event")
		w.Open(a.fn)
		w.Open(b.fn)
		w.Peace("queue")
		T.eq(w.Where(), o.alone and "own" or "dui", where .. ", asked twice: one window")
		w.X()
		T.eq(a.n, 1, where .. ", asked twice: the first `after` once")
		T.eq(b.n, 1, where .. ", asked twice: the second once")
	end)
end)

-- FAULT: the fight not heard (the window stays up); taken for the X (`after` run, the picks gone); back on page 1; its events still heard, or
-- Guide.Hold still on, once it is shut; the line said at the end too.
T.case("S23 a fight while it is open: hidden with one line, then back on the same page with the same picks", function()
	local more = { {}, { cardMaterials = "wall" }, { cardMaterials = "wall", pinnedLook = "grid" } }
	local saved = { newLayout = true, cardLook = true }
	for _, order in ipairs({ { "event", "queue" }, { "lock", "event" } }) do
		for page = 1, 3 do
			local at = ("the %s first, page %d"):format(order[1], page)
			local w = World({ alone = true, saved = With(saved) })
			local a = w.After()
			T.eq(Listening(), 0, at .. ": no fight listened for before it opens")
			w.Open(a.fn)
			T.ok(Listening() > 0, at .. ": listened for while it is open")
			T.eq(w.holds.styles, true, at .. ": the tours held back while it is open")
			w.Pick("bold")
			if page > 1 then w.Pick("wall") end
			if page > 2 then w.Pick("grid") end
			local was = w.Picture()
			w.Fight(order[1])
			T.eq(w.Where(), nil, at .. ": hidden")
			T.eq(#SAID, 1, at .. ": one line")
			T.eq(SAID[1], M(WAITS), at .. ": what it says")
			T.run(30)
			T.eq(w.Where(), nil, at .. ": hidden for the whole fight")
			T.eq(a.n, 0, at .. ": not taken for closed")
			w.Peace(order[2])
			T.eq(w.Where(), "own", at .. ": back")
			T.eq(w.Picture(), was, at .. ": the same page and picks")
			T.eq(#SAID, 1, at .. ": nothing more said")
			T.eq(#w.writes, 0, at .. ": nothing written")
			w.Finish()
			T.eq(Flat(w.saved), Flat(With(Plus(BOLD, more[page]))), at .. ": Finish writes the picks")
			T.eq(a.n, 1, at .. ": `after` once")
			T.eq(Listening(), 0, at .. ": no fight listened for once it is shut")
			T.eq(w.holds.styles, nil, at .. ": the tours free again")
		end
	end
	-- (Daylight UI hides and shows its own window. The cards are the same after it.)
	local w = World({ saved = With(saved) })
	w.Open()
	w.Pick("bold", "wall")
	local was = w.Picture()
	w.Fight("event")
	T.eq(w.Where(), nil, "Daylight UI's window: hidden")
	w.Peace("queue")
	T.eq(w.Picture(), was, "Daylight UI's window: the same page and picks")
	T.eq(#w.writes, 0, "Daylight UI's window: nothing written")
	w.X()
	T.eq(Listening(), 0, "Daylight UI's window: no fight listened for by us")
end)

-- FAULT: "already up" asked of the window on the screen, which a fight has hidden: the picks and the first `after` are gone, or two windows up.
T.case("S24 asked for again in the fight that hid it: the same window comes back, page and picks as they were", function()
	for _, first in ipairs({ "queue", "event" }) do
		local w = World({ alone = true, saved = With() })
		local a, b = w.After(), w.After()
		w.Open(a.fn)
		w.Pick("bold", "wall")
		local was = w.Picture()
		w.Fight("event")
		w.Open(b.fn)
		T.eq(w.Where(), nil, first .. " first: not in the fight")
		w.Peace(first)
		T.eq(w.Where(), "own", first .. " first: one window")
		T.eq(w.Picture(), was, first .. " first: page and picks")
		T.eq(a.n, 0, first .. " first: the first `after` still waits")
		w.Finish()
		T.eq(Flat(w.saved), Flat(With(Plus(BOLD, { cardMaterials = "wall" }))), first .. " first: Finish writes them")
		T.eq(a.n, 1, first .. " first: the first `after` once")
		T.eq(b.n, 1, first .. " first: the second once")
	end
end)

-- FAULT: written in the fight, the account's record too; the picks themselves kept for its end instead of a copy: a run started before then has
-- emptied them.
T.case("S25 Finish in a fight: written once it ends, with the picks as they were", function()
	-- (The lockdown is on, its event not heard yet. The picker asked for once more waits ahead of what Finish left.)
	local want = Flat(With(Plus(BOLD, { cardMaterials = "wall", pinnedLook = "grid" })))
	for _, first in ipairs({ "queue", "event" }) do
		local w = World({ alone = true, saved = With() })
		w.Open()
		w.Pick("bold", "wall", "grid")
		FIGHT = true
		w.Open()
		w.Next()
		T.eq(#w.order + #w.switches, 0, "our window: nothing written in the fight")
		w.Fight("lock")
		T.eq(#w.order + #w.switches, 0, "our window: nor later in it")
		T.eq(DaylightRecipesDB, nil, "our window: and no record for the account in it")
		w.Peace(first)
		T.eq(Flat(w.saved), want, "our window: written as the fight ends")
		T.eq(DaylightRecipesDB and DaylightRecipesDB.lookPicks and DaylightRecipesDB.lookPicks.cardMaterials, "wall", "our window: the record too")
		T.eq(SaidCount("Look saved. Type /recipes to see it."), 1, "our window: said once")
		T.eq(w.Page(), 1, "our window: the run asked for is up, on page 1")
		local n = #w.writes
		w.Finish()
		T.eq(#w.writes, n, "our window: and has no picks of its own")
	end
	local w = World({ saved = With() })
	w.Open()
	w.Pick("bold", "wall", "grid")
	FIGHT = true
	T.eq(w.guides.entry.onFinish(), nil, "Daylight UI's: onFinish gives nothing back")
	T.eq(#w.order + #w.switches, 0, "Daylight UI's: nothing written in the fight")
	T.eq(DaylightRecipesDB, nil, "Daylight UI's: and no record for the account in it")
	w.guides.entry.pages[1].build(CreateFrame("Frame", nil, UIParent), 558)
	w.Peace("queue")
	T.eq(Flat(w.saved), want, "Daylight UI's: written as the fight ends")
	T.eq(DaylightRecipesDB and DaylightRecipesDB.lookPicks and DaylightRecipesDB.lookPicks.cardMaterials, "wall", "Daylight UI's: the record too")
end)

-- ---- `after`, one window -------------------------------------------------------------------------------------------
-- FAULT: `after` lost where nothing opens, on the X, or without a window: the tour never starts. Run again by a later run. Run at Finish before
-- the look is written: the tour starts in the old one.
T.case("S26 `after` is called exactly once on every path", function()
	Both(function(o, where)
		for _, way in ipairs({ "Finish", "X", "Escape" }) do
			local at = where .. ", " .. way
			o.saved = With()
			local w = World(o)
			local a = w.After()
			w.Open(a.fn)
			T.eq(a.n, o.alone and 0 or 1, at .. ": as it opened")
			if not o.alone then T.eq(a.up, "dui", at .. ": with the window up already, so what it starts waits for it to go") end
			w.Pick("standard")
			w[way]()
			T.eq(a.n, 1, at .. ": once it is shut")
			if o.alone and way == "Finish" then T.eq(a.saved, Flat(With({ newLayout = true, cardLook = true })), at .. ": the look was in place by then") end
			w.Open()
			w.Finish()
			T.eq(a.n, 1, at .. ": not again by a later run")
			if not o.alone then
				w.guides.Button()
				w.X()
				T.eq(a.n, 1, at .. ": nor by one from Daylight UI's button")
			end
		end
		for _, other in ipairs({ "game", "pane" }) do
			o.saved = With({ window = other })
			local w = World(o)
			local a = w.After()
			w.Open(a.fn)
			T.eq(a.n, 1, where .. ", " .. other .. " in use: at once")
			T.eq(w.Where(), nil, where .. ", " .. other .. " in use: nothing opens")
			T.eq(w.guides.adds + #SAID, 0, where .. ", " .. other .. " in use: no guide added, nothing said")
		end
	end)
	local w = World({ alone = true, noWindow = true })
	local a = w.After()
	w.Open(a.fn)
	T.eq(a.n, 1, "no window can be made: at once")
	T.eq(w.Where(), nil, "and nothing opens")
end)

-- FAULT: a second opening over the first: page 1 again, the picks gone, the first `after` dropped.
T.case("S27 our window up already and asked for again: the same window, page and picks", function()
	local w = World({ alone = true, saved = With() })
	local a, b = w.After(), w.After()
	w.Open(a.fn)
	w.Pick("bold", "wall")
	local was = w.Picture()
	w.Open(b.fn)
	T.eq(w.Where(), "own", "one window")
	T.eq(w.Picture(), was, "page and picks as they were")
	T.eq(a.n, 0, "the first `after` still waits")
	w.Finish()
	T.eq(Flat(w.saved), Flat(With(Plus(BOLD, { cardMaterials = "wall" }))), "Finish writes them")
	T.eq(a.n, 1, "the first `after` once")
	T.eq(b.n, 1, "the second once")
end)

-- FAULT: a window or a grid made at every opening: the game never frees a frame.
T.case("S28 opened again and again: no new window, no new cards", function()
	Both(function(o, where)
		o.saved = With(BOLD)
		local w = World(o)
		local function Round()
			w.Open()
			for page = 1, 3 do w.To(page) end
			w.X()
			return ("%d grids, %d windows"):format(#w.grids, #w.windows)
		end
		local once = Round()
		for i = 2, 5 do T.eq(Round(), once, where .. ": opening " .. i) end
	end)
end)

-- ---- the options, the .toc -------------------------------------------------------------------------------------------
-- Core.lua itself, over a stand-in for Daylight UI (as test_pinned.lua has it).
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local function Core()
	T.run(5)
	EVENTS, FIGHT, SAID = {}, false, {}
	GloweySettings = nil
	SlashCmdList = {}
	local saved, module, heard = {}, nil, {}
	local me = { On = function(event, fn)
		heard[event] = heard[event] or {}
		table.insert(heard[event], fn)
	end }
	local API = setmetatable({ major = 1, For = function() return me end,
		GetSetting = function(scope, path) return saved[scope .. "." .. path] end }, { __index = function() return Any end })
	local DUI = setmetatable({ API = API }, { __index = function() return Any end })
	function DUI.Set(_, scope, path, value)
		saved[scope .. "." .. path] = value
		for _, fn in ipairs(heard.SettingChanged or {}) do fn(scope, path, value) end
		return true
	end
	function DUI.RegisterModule(_, _, spec) module = spec end
	function DUI.RegisterPlugin() end
	local ns = { DUI = DUI, API = API, state = {}, HasData = function() return true end, DATA_TITLE = "Data" }
	LoadGloweyLib(ns)
	for _, file in ipairs({ "Locales/Locales.lua", "Floors.lua", "Core.lua" }) do Load(ns, file) end
	T.ok(ns.ok, "(Core.lua ran to its end)")
	return ns, saved, module
end

-- FAULT: the row on while another window is in use; the picker opened under the options window; an error without the file; the mark without a default
-- (an old profile's is nil then), or shown as an option; every kept price thrown away as a login writes it.
T.case("S29 the options: Pick a Look right after Profession Window, grayed while the Recipes window isn't in use; the mark has no row", function()
	local ns, saved, module = Core()
	local row, before, group
	for _, page in ipairs(module.options.pages) do
		for _, g in ipairs(page.groups) do
			for i, item in ipairs(g.items) do
				T.ok(item.key ~= "lookTaken" and item.key ~= "lookPicked", "neither hidden mark is an option")
				if item.label == "Pick a Look" then
					T.ok(row == nil, "one row")
					row, before, group = item, g.items[i - 1], g
				end
			end
		end
	end
	T.ok(row ~= nil, "it is there")
	T.eq(group.label, "Profession Window", "in its group")
	T.eq(before and before.key, "window", "right after the window's own choice")
	T.eq(row.type, "button", "a button")
	T.eq(row.text, "Open", "its word")
	T.ok(not row.disabled(ns.Get), "no choice saved: the Recipes window is in use, on")
	for window, off in pairs({ recipes = false, game = true, pane = true }) do
		saved["DaylightRecipes.window"] = window
		T.eq(not not row.disabled(ns.Get), off, window .. ": off " .. tostring(off))
	end
	saved["DaylightRecipes.window"] = "recipes"
	local did = {}
	ns.Guide = { CloseOptions = function() did[#did + 1] = "options shut" end }
	ns.Styles = { Open = function(...) did[#did + 1] = "opened with " .. select("#", ...) .. " words" end }
	row.func()
	T.eq(table.concat(did, ", "), "options shut, opened with 0 words", "a press")
	ns.Styles = nil
	T.ok(pcall(row.func), "without the file: no error")

	T.eq(ns.DEFAULTS.lookTaken, 0, "the hidden mark's default")
	T.eq(ns.Get("lookTaken"), 0, "none in the profile: 0")
	local forgot = 0
	ns.Calc = { Forget = function() forgot = forgot + 1 end }
	ns.Set("ahCut", "neutral")
	T.eq(forgot, 1, "(a setting that prices rest on makes them be worked out again)")
	ns.Set("lookTaken", 1797800000)
	T.eq(ns.Get("lookTaken"), 1797800000, "the hidden mark written")
	T.eq(forgot, 1, "and no price worked out again for it")
	-- (The other one, "a look was picked": the first mark above has set it.)
	T.eq(ns.DEFAULTS.lookPicked, false, "lookPicked's default")
	T.eq(ns.Get("lookPicked"), true, "set with the first mark, and no price worked out again for that either")
end)

-- FAULT: a file left out of the .toc (the button does nothing in the game while every test passes), or loaded before what it uses.
T.case("S30 the .toc loads UI\\StyleCards.lua and then Modules\\Styles.lua, once each, after Modules\\PinnedList.lua", function()
	local f = assert(io.open(ADDON_ROOT .. "/DaylightRecipes.toc", "r"))
	local at, times, n = {}, {}, 0
	for line in f:lines() do
		n = n + 1
		local file = line:gsub("\r", ""):match("^%s*(.-)%s*$")
		at[file], times[file] = n, (times[file] or 0) + 1
	end
	f:close()
	local list, cards, styles = "Modules\\PinnedList.lua", "UI\\StyleCards.lua", "Modules\\Styles.lua"
	T.eq(times[cards], 1, cards .. " once")
	T.eq(times[styles], 1, styles .. " once")
	T.ok(at[list] < at[cards] and at[cards] < at[styles], "in that order")
end)

-- ---- Amendment 2 -------------------------------------------------------------------------------------------------------
-- FAULT: `not OnScreen(...)` dropped: a line for what has changed on the screen already, and its command would shut that; /recipes where the
-- pinned list's look alone is new, or no line for Bold's two alone; the screen asked at the press of Finish in a fight, not as the fight ends;
-- an error where the window's file or the list's isn't loaded.
T.case("S32 the line after Finish has the command that shows what was written, and isn't said for what is on the screen", function()
	local RECIPES, PINNED = "Look saved. Type /recipes to see it.", "Look saved. Type /recipes list to see it."
	local function Line() return Plain(table.concat(SAID, " / ")) end
	local SCREENS = { { "nothing" }, { "the window", window = true }, { "the list", list = true }, { "both", window = true, list = true } }
	-- What is saved, what is clicked, and the line with each of those four on the screen.
	local plays = {
		{ {}, { "new" }, RECIPES, "", RECIPES, "" },
		{ { newLayout = true, cardLook = true }, { "bold" }, RECIPES, "", RECIPES, "" },
		{ BOLD, { "wall" }, RECIPES, "", RECIPES, "" },
		{ BOLD, { "blocks" }, RECIPES, "", RECIPES, "" },
		{ {}, { "grid" }, PINNED, PINNED, "", "" },
		{ {}, { "new", "grid" }, RECIPES, PINNED, RECIPES, "" },
		{ BOLD, { "wall", "full" }, RECIPES, PINNED, RECIPES, "" },
		{ {}, {}, "", "", "", "" },
		{ BOLD, { "bold", "lanes", "graph", "slim" }, "", "", "", "" },
	}
	Both(function(o, where)
		for i, screen in ipairs(SCREENS) do
			for _, play in ipairs(plays) do
				o.saved = With(play[1])
				local w = World(o)
				w.up = screen
				w.Open()
				w.Pick(unpack(play[2]))
				w.Finish()
				T.run(5)
				T.eq(Line(), play[2 + i], ("%s, clicked: %s, on the screen: %s"):format(where, table.concat(play[2], " "), screen[1]))
			end
			o.saved = With()
			local w = World(o)
			w.up = screen
			w.Open(Nothing)
			w.Pick("new", "grid")
			w.Finish()
			T.eq(Line(), "", ("%s, a tour to follow, on the screen: %s"):format(where, screen[1]))
		end
		for click, want in pairs({ new = RECIPES, grid = PINNED }) do
			local w = World(Plus(o, { bare = true }))
			w.Open()
			w.Pick(click)
			w.Finish()
			T.eq(Line(), want, ("%s, neither file loaded, clicked: %s"):format(where, click))
		end
		-- (Pressed as the lockdown is on and its event not heard yet. The fight shuts the Recipes window; the list opens and shuts in one.)
		for _, play in ipairs({ { "new", SCREENS[2], SCREENS[1], RECIPES }, { "grid", SCREENS[3], SCREENS[1], PINNED },
			{ "grid", SCREENS[1], SCREENS[3], "" } }) do
			local at = ("%s, %s clicked, Finish in a fight, on the screen %s and then %s"):format(where, play[1], play[2][1], play[3][1])
			local w = World(o)
			w.up = play[2]
			w.Open()
			w.Pick(play[1])
			w.To(3)
			FIGHT = true
			w.Next()
			w.Fight("lock")
			T.eq(#w.writes + #SAID, 0, at .. ": nothing written or said in it")
			w.up = play[3]
			w.Peace("queue")
			T.ok(#w.writes > 0, at .. ": written as it ends")
			T.eq(Line(), play[4], at)
		end
	end)
end)

-- FAULT: nothing said, so the press does nothing one can see; our guide handed over while another runs, which is then gone; a window of ours
-- over it; the window asked for as the fight ends and not a frame later, before Daylight UI has shown its own again; the line for the picker
-- itself, or none any more once the picker has been shown (`page:IsVisible()` dropped).
T.case("S33 Daylight UI's setup window in use: one line, and nothing opens or changes; no line when it is the picker itself", function()
	-- Another guide up in that window. before: the picker was shown there and closed first.
	local function Busy(before, saved)
		local w = World({ saved = With(saved) })
		if before then
			w.Open()
			w.Pick("bold")
			w.X()
		end
		w.guides.Welcome(5, true)
		T.eq(w.guides.Button(), true, "(the other guide runs)")
		return w, w.After(), w.guides.runs
	end
	local function Left(at, w, runs)
		local D = w.guides
		T.eq(D.adds, 0, at .. ": no guide added")
		T.eq(D.runs, runs, at .. ": none started")
		T.eq(D.title, "Welcome to Glowey's Recipes", at .. ": the other one is up as it was")
		local where, own = w.Where()
		T.ok(where == "dui" and own == nil, at .. ": in its window, and none of ours")
		T.eq(#w.writes, 0, at .. ": nothing written")
	end
	for _, before in ipairs({ false, true }) do
		local at = before and "the picker shown there before" or "the picker not shown yet"
		local w, a, runs = Busy(before)
		w.Open(a.fn)
		T.eq(a.n, 1, at .. ": `after` at once")
		T.run(30)
		Said(at .. ": the one line", CLOSE)
		T.eq(a.n, 1, at .. ": `after` once")
		Left(at, w, runs)
		for _, first in ipairs({ "queue", "event" }) do
			local now = ("%s, asked for in a fight, the %s first"):format(at, first)
			w, a, runs = Busy(before)
			w.Fight("event")
			w.Open(a.fn)
			Said(now .. ": the fight's line", WAITS)
			T.eq(a.n, 0, now .. ": `after` waits")
			w.Peace(first)
			Said(now .. ": then this one", WAITS, CLOSE)
			T.eq(a.n, 1, now .. ": `after` once")
			Left(now, w, runs)
		end
	end
	for _, first in ipairs({ "queue", "event" }) do
		local w = World({ saved = With() })
		local a, b = w.After(), w.After()
		w.Open()
		w.Pick("bold", "wall")
		local adds, was = w.guides.adds, w.Picture()
		w.Open(a.fn)
		Said("the picker itself up there: no line")
		T.eq(a.n, 1, "the picker itself up there: `after` at once")
		w.Fight("event")
		w.Open(b.fn)
		w.Peace(first)
		Said("the picker back after a fight, the " .. first .. " first: the fight's line alone", WAITS)
		T.eq(b.n, 1, "the picker back after a fight: `after` once")
		T.eq(w.guides.adds, adds, "the picker back after a fight: its guide isn't changed")
		T.eq(w.guides.runs, 1, "the picker back after a fight: the same run")
		T.eq(w.Picture(), was, "the picker back after a fight: page and picks as they were")
	end
	for _, other in ipairs({ "game", "pane" }) do
		local w, a, runs = Busy(false, { window = other })
		w.Open(a.fn)
		Said(other .. " in use: no line, as the picker isn't offered there")
		T.eq(a.n, 1, other .. " in use: `after` at once")
		Left(other .. " in use", w, runs)
	end
end)

-- FAULT: the `Basis` check dropped, so page 1 keeps a card for the look the setting has gone from, or stays on without the Recipes window; page 1
-- built once more in its place (the picks emptied, a grid more each time); filled at every setting, or while another page shows.
T.case("S34 page 1 is filled again when Blizzard Layout or the window setting changed since: the picks kept, no new cards", function()
	local KEPT = "page 1, picked new, current old, picked"
	Both(function(o, where)
		o.saved = With()
		local w = World(o)
		w.Open()
		w.Click("new")
		local parent = w.Cards().fill.parent
		-- What a change does to page 1. first: its first card, where it isn't Compact Layout.
		local function Again(what, change, first, picture)
			local at, grids = where .. ", " .. what, #w.grids
			T.eq(w.During(change), "Fill Set", at .. ": filled, then given its picks")
			local fill = w.Cards().fill
			T.eq(Listed(fill.list), Wanted(1, first), at .. ": its cards")
			T.ok(fill.parent == parent and fill.width == 558 and fill.columns == 2, at .. ": in its place")
			T.eq(w.Picture(), picture, at)
			T.eq(#w.grids, grids, at .. ": no new cards")
		end
		local function Put(key, value) return function() w.Put(key, value) end end
		Again("Blizzard Layout on", Put("blizzardLayout", true), BLIZZARD, KEPT)
		if o.alone then
			Again("Blizzard Layout off", Put("blizzardLayout", false), nil, KEPT)
		else
			T.eq(w.During(w.guides.Changed), "Set", where .. ": nothing changed since: its picks alone")
			T.eq(w.During(Put("winScale", 0.9)), "Set", where .. ": another setting: its picks alone")
			w.To(2)
			T.eq(w.During(Put("blizzardLayout", false)), "Set", where .. ", Blizzard Layout off while page 2 shows: page 2's picks alone")
			Again("Back to page 1 after it", w.Back, nil, KEPT)
		end
		Again("Default Window picked", Put("window", "game"), nil, "page 1, picked new, current old, off")
		Again("the Recipes window again", Put("window", "recipes"), nil, KEPT)
		w.Finish()
		T.eq(#w.writes, 1, where .. ": Finish writes the pick, and nothing else")
		T.eq(w.saved.newLayout, true, where .. ": New Layout")
	end)
	local w = World({ saved = With() })
	w.Open()
	w.X()
	T.eq(w.During(function()
		w.Put("blizzardLayout", true)
		w.Put("window", "game")
	end), "", "the window shut: nothing filled or set")
end)

-- ---- the account's picks --------------------------------------------------------------------------------------------------
-- What Finish keeps for every character, DaylightRecipesDB.lookPicks (the record), and what a login takes of it. lookTaken (the mark) is the number of
-- the record a profile took last.
local NOW = 1797800000
local function Picks(look, materials, chance, list, at)
	return { at = at or NOW, look = look, cardMaterials = materials, cardChance = chance, pinnedLook = list }
end
local function IsRecord(want, what)
	local r = type(DaylightRecipesDB) == "table" and DaylightRecipesDB.lookPicks
	T.eq(type(r), "table", what .. ": there is one")
	T.eq(Flat(r), Flat(want), what)
end
-- All four, on a character that had none of them: Bold with Wall and Blocks, the list as Icon Grid.
local ALL4 = Plus(BOLD, { cardMaterials = "wall", cardChance = "blocks", pinnedLook = "grid" })

-- FAULT: only the cards clicked recorded, so the rest of the picks stays as each character had it; the record made of what was saved before the
-- clicks; our saved file put anew, its other parts gone; the mark not written, so this character's own next login puts the picks back over what the
-- player changed since; the mark written first, so an error after it counts as done.
T.case("S35 Finish keeps for the account what every page has, clicked or not, and marks this profile with its number", function()
	-- What is saved, what is clicked, and the record's four.
	local plays = {
		{ "nothing saved, nothing clicked", {}, {}, Picks("old", "lanes", "graph", "slim") },
		{ "New Layout and Icon Grid saved, nothing clicked", { newLayout = true, pinnedLook = "grid" }, {}, Picks("new", "lanes", "graph", "grid") },
		{ "Bold, Wall and Blocks saved, nothing clicked", Plus(BOLD, { cardMaterials = "wall", cardChance = "blocks" }), {}, Picks("bold", "wall", "blocks", "slim") },
		{ "one card clicked", { newLayout = true, pinnedLook = "full" }, { "standard" }, Picks("standard", "lanes", "graph", "full") },
		{ "one under every heading", {}, { "bold", "wall", "blocks", "grid" }, Picks("bold", "wall", "blocks", "grid") },
		{ "Blocks alone, which picks Bold too", {}, { "blocks" }, Picks("bold", "lanes", "blocks", "slim") },
		{ "Card Look saved on with New Layout off, the old window", { cardLook = true, cardStyle = "bold" }, {}, Picks("old", "lanes", "graph", "slim") },
		{ "saved values no card stands for", { newLayout = true, cardLook = true, cardStyle = "huge", cardMaterials = "graph", cardChance = 7, pinnedLook = "tiny" }, {},
			Picks("standard", "lanes", "graph", "slim") },
	}
	Both(function(o, where)
		for i, p in ipairs(plays) do
			local at, stamp = where .. ", " .. p[1], NOW + i
			GAME.clock = stamp
			o.saved = With(p[2])
			o.db = { chars = { ["Player-1"] = { queue = { 7, 8 } } }, spot = "kept" }
			local w = World(o)
			local file = DaylightRecipesDB
			w.Open()
			w.Pick(unpack(p[3]))
			w.To(3)
			T.eq(file.lookPicks, nil, at .. ": no record before Finish")
			w.Next()
			IsRecord(Plus(p[4], { at = stamp }), at .. ": the record")
			T.ok(DaylightRecipesDB == file and file.spot == "kept" and file.chars["Player-1"].queue[2] == 8, at .. ": the rest of our saved file as it was")
			T.eq(#w.marks, 1, at .. ": one mark")
			T.eq(w.mark, stamp, at .. ": the record's number")
			T.eq(w.order[#w.order], "lookTaken", at .. ": written last")
			local n = Login(w)
			T.eq(#n.order, 0, at .. ": nothing at this character's next login")
		end
	end)
end)

-- FAULT: the clock alone: a second Finish in the same second, or after the clock was set back, has a number the other characters took already; a
-- damaged record read as one, an error at Finish.
T.case("S36 the record's number is the clock's, and always higher than the one before", function()
	Both(function(o, where)
		local w
		local function Finish(card, now, want, what)
			GAME.clock = now
			w.Open()
			w.Pick(card)
			w.Finish()
			T.eq(DaylightRecipesDB.lookPicks.at, want, where .. ", " .. what)
			T.eq(w.mark, want, where .. ", " .. what .. ": this profile's mark")
		end
		o.saved = With()
		w = World(o)
		Finish("new", NOW, NOW, "the first")
		Finish("standard", NOW, NOW + 1, "a second one in the same second")
		Finish("standard", NOW, NOW + 2, "a third there, nothing new in it")
		Finish("bold", NOW + 60, NOW + 60, "a minute later")
		Finish("old", NOW - 86400, NOW + 61, "the clock set back a day")
		local damaged = {
			{ "no saved file", nil },
			{ "a saved file that is no table", "text" },
			{ "no record", { spot = "kept" } },
			{ "a record that is no table", { spot = "kept", lookPicks = "bold" } },
			{ "a record without a number", { spot = "kept", lookPicks = { look = "bold" } } },
			{ "a text for its number", { spot = "kept", lookPicks = { at = "1999999999", look = "bold" } } },
			{ "0 for its number", { spot = "kept", lookPicks = { at = 0, look = "bold" } } },
		}
		for _, d in ipairs(damaged) do
			o.db = d[2]
			w = World(o)
			Finish("grid", NOW, NOW, d[1])
			IsRecord(Picks("old", "lanes", "graph", "grid"), where .. ", " .. d[1] .. ": the record")
			if type(d[2]) == "table" then T.eq(DaylightRecipesDB.spot, "kept", where .. ", " .. d[1] .. ": the rest of our saved file") end
		end
	end)
end)

-- FAULT: a Finish with pages 1 and 2 off recording what is saved under them, so a character with Default Window takes the look off the others; the
-- earlier look gone from the record; Daylight UI's start profile made a saved one by the mark alone, which ends its own setup guide.
T.case("S37 Finish without the Recipes window in use: the list's look alone is new in the record; on Daylight UI's start profile: the record, no mark", function()
	Both(function(o, where)
		for _, other in ipairs({ "game", "pane" }) do
			for _, before in ipairs({ true, false }) do
				local at = ("%s, %s in use, %s"):format(where, other, before and "a record from before" or "no record yet")
				GAME.clock = NOW
				o.saved = With({ newLayout = true })
				o.db = before and { lookPicks = Picks("bold", "wall", "graph", "full", NOW - 500) } or nil
				o.mark = before and NOW - 500 or nil
				local w = World(o)
				w.Open()
				w.Pick("standard", "grid")
				w.Put("window", other)
				w.Finish()
				IsRecord(before and Picks("bold", "wall", "graph", "grid") or Picks(nil, nil, nil, "grid"), at .. ": the record")
				T.eq(Flat(w.saved), Flat(With({ newLayout = true, window = other, pinnedLook = "grid" })), at .. ": this profile")
				T.eq(w.mark, NOW, at .. ": its mark")
				local b = Login(w, { saved = With(), mark = 0 })
				T.eq(Flat(b.saved), Flat(With(before and Plus(BOLD, { cardMaterials = "wall", pinnedLook = "grid" }) or { pinnedLook = "grid" })), at .. ": another profile's next login")
			end
		end
	end)
	GAME.clock = NOW
	local w = World({ start = true, saved = With() })
	w.Open()
	w.Finish()
	IsRecord(Picks("old", "lanes", "graph", "slim"), "the start profile, nothing clicked: the record")
	T.eq(#w.order, 0, "the start profile, nothing clicked: nothing written, the mark neither")
	T.eq(w.start, true, "the start profile, nothing clicked: it stays Daylight UI's start profile")
	w = World({ start = true, saved = With() })
	w.Open()
	w.Pick("bold")
	w.Finish()
	T.eq(Flat(w.saved), Flat(With(BOLD)), "the start profile, Bold clicked: written, as every setting the player changes is")
	T.eq(w.mark, NOW, "the start profile, Bold clicked: a saved profile by then, so the mark too")
end)

-- FAULT: a look told by cardStyle or by cardLook alone; Bold's two written for another look, or what was there already; Card Look switched past
-- Preview.SetCards; applied by a timer, so the window or the list is drawn in the old look first; the mark not written (applied at each login, a Finish
-- for ever); a line in chat, the picker opened.
T.case("S38 every profile with every look at its next login: the settings worked out by hand, at once, a single time, without a word", function()
	Both(function(o, where)
		for _, start in ipairs(STARTS) do
			for _, want in ipairs(LOOKS) do
				local at = ("%s, on %s, %s picked elsewhere"):format(where, start[1], want)
				GAME.clock = NOW + 3600
				o.saved = With(start[2])
				o.db = { lookPicks = Picks(want, "wall", "blocks", "grid"), spot = "kept" }
				local w = World(o)
				Heard("ADDON_LOADED")
				T.eq(#w.order, 0, at .. ": nothing before the login")
				w.Tell("Login")
				-- (No timer is played: all is there as the event is over.)
				local left = Plus(start[4][want], want == "bold" and { cardMaterials = "wall", cardChance = "blocks", pinnedLook = "grid" } or { pinnedLook = "grid" })
				T.eq(Flat(w.saved), Flat(With(left)), at)
				T.eq(w.mark, NOW, at .. ": the mark is the record's number")
				T.eq(w.order[#w.order], "lookTaken", at .. ": written last")
				local was = With(start[2])
				for _, e in ipairs(w.writes) do
					local before = was[e.key]
					if before == nil then before = DEFAULTS[e.key] end
					T.ok(before ~= e.value, at .. ": " .. e.key .. " isn't written as it was")
					if e.key == "cardLook" or e.key == "cardLookBefore" then T.ok(e.inside, at .. ": " .. e.key .. " written by SetCards") end
					was[e.key] = e.value
				end
				IsRecord(Picks(want, "wall", "blocks", "grid"), at .. ": the record as it was")
				local n = #w.order
				Heard("PLAYER_LOGIN")
				Heard("PLAYER_ENTERING_WORLD")
				T.run(60)
				T.eq(#w.order, n, at .. ": nothing more written later")
				T.eq(w.Where(), nil, at .. ": nothing opens")
				T.eq(#SAID + w.guides.adds, 0, at .. ": nothing said, no guide added")
				w = Login(w)
				T.eq(#w.order, 0, at .. ": nothing at the login after it")
			end
		end
	end)
end)

-- FAULT: cardStyle written, which is Bold there already, or Blizzard Layout put off with it; Bold's two written after the switch, so the window is
-- laid out twice.
T.case("S39 New Layout with Bold saved under Card Look off, as the owner has it, and Bold picked elsewhere: just what differs, Blizzard Layout left on", function()
	local HIS = STARTS[8][2]
	T.ok(HIS.blizzardLayout and HIS.newLayout and HIS.cardStyle == "bold" and HIS.cardLook == nil, "(his second profile)")
	for _, p in ipairs({ { "his choices the defaults", {}, "cardChance cardLook cardLookBefore cardMaterials pinnedLook" },
		{ "his choices the same already", { cardMaterials = "wall", cardChance = "blocks", pinnedLook = "grid" }, "cardLook cardLookBefore" } }) do
		local w = World({ saved = With(Plus(HIS, p[2])), db = { lookPicks = Picks("bold", "wall", "blocks", "grid") } })
		w.Tell("Login")
		local place, did = {}, {}
		for i, e in ipairs(w.writes) do did[i], place[e.key] = e.key, i end
		table.sort(did)
		T.eq(table.concat(did, " "), p[3], p[1] .. ": what is written")
		for _, key in ipairs({ "cardMaterials", "cardChance" }) do
			if place[key] then T.ok(place[key] < place.cardLook, p[1] .. ": " .. key .. " before Card Look goes on") end
		end
		T.eq(Flat(w.saved), Flat(With(Plus(ALL4, { blizzardLayout = true, cardLookBefore = true }))), p[1] .. ": the whole table")
	end
end)

-- FAULT: the mark ignored, so every login puts the picks back over what the player set on that character; the next Finish kept from a profile that was
-- changed by hand; any other setting of the one character given to the other.
T.case("S40 what the player changes on one character stays its own until the next Finish, and nothing but the picks goes from one to the other", function()
	Both(function(o, where)
		GAME.clock = NOW
		o.saved = With({ altProfs = false, ahCut = "neutral" })
		local a = World(o)
		a.Open()
		a.Pick("bold", "wall", "grid")
		a.Finish()
		a.Put("cardMaterials", "lanes")
		a.Put("pinnedLook", "full")
		a = Login(a)
		T.eq(#a.order, 0, where .. ": the character Finish was pressed on, changed by hand since: nothing")
		local mine = Flat(With(Plus(BOLD, { cardMaterials = "lanes", pinnedLook = "full", altProfs = false, ahCut = "neutral" })))
		T.eq(Flat(a.saved), mine, where .. ": it stays as the player left it")

		local other = { winScale = 0.8, askBuyAll = true, profChips = false, blizzardLayout = true, newLayout = true }
		local b = Login(a, { saved = other, mark = 0 })
		T.eq(Flat(b.saved), Flat(Plus(other, { cardLook = true, cardLookBefore = true, cardStyle = "bold", cardMaterials = "wall", pinnedLook = "grid" })),
			where .. ": another profile: the picks, and its own other settings")
		b.Put("newLayout", false)
		b.Put("pinnedLook", "slim")
		local left = Flat(b.saved)
		for i = 1, 3 do
			b = Login(b)
			T.eq(#b.order, 0, where .. ": changed by hand there, login " .. i .. ": nothing")
			T.eq(Flat(b.saved), left, where .. ": changed by hand there, login " .. i .. ": as the player left it")
		end
		-- (Daylight UI's Reset on an options page: its settings are the defaults again, and the mark isn't one of them.)
		b = Login(b, { saved = { winScale = 0.8, askBuyAll = true, profChips = false } })
		T.eq(#b.order, 0, where .. ": an options page reset: nothing")

		GAME.clock = NOW + 60
		a = Login(b, { saved = a.saved, mark = a.mark })
		T.eq(#a.order, 0, where .. ": the first character again: nothing")
		a.Open()
		a.Pick("standard")
		a.Finish()
		IsRecord(Picks("standard", "lanes", "graph", "full", NOW + 60), where .. ": the second Finish's record")
		b = Login(a, { saved = b.saved, mark = b.mark })
		T.eq(Flat(b.saved), Flat({ winScale = 0.8, askBuyAll = true, profChips = false, newLayout = true, cardLook = true, pinnedLook = "full" }),
			where .. ": the other profile takes the second Finish's picks")
		b = Login(b)
		T.eq(#b.order, 0, where .. ": once")
	end)
end)

-- FAULT: a record that isn't there or is damaged read all the same (an error at every login, or a mark for nothing); an unknown value written into the
-- settings, or keeping the known ones back.
T.case("S41 no record or a damaged one: nothing happens; a value this version doesn't know is passed over by itself", function()
	local none = {
		{ "no saved file", nil },
		{ "a saved file that is no table", "text" },
		{ "no record, as after a Finish in the build before", { spot = "kept" } },
		{ "the record true", { lookPicks = true } },
		{ "a text", { lookPicks = "bold" } },
		{ "empty", { lookPicks = {} } },
		{ "without its number", { lookPicks = { look = "bold", pinnedLook = "grid" } } },
		{ "a text for its number", { lookPicks = { at = "1797800000", look = "bold", pinnedLook = "grid" } } },
		{ "0 for its number", { lookPicks = Picks("bold", "wall", "blocks", "grid", 0) } },
		{ "a number below 0", { lookPicks = Picks("bold", "wall", "blocks", "grid", -5) } },
	}
	local odd = {
		{ "a look of a later version", Picks("huge", "wall", "blocks", "grid"), { pinnedLook = "grid" } },
		{ "another setting's card as the look", Picks("wall", "wall", "blocks", "grid"), { pinnedLook = "grid" } },
		{ "no look", Picks(nil, "wall", "blocks", "full"), { pinnedLook = "full" } },
		{ "Bold, and not one of the others", Picks("bold", "blocks", 7, {}), BOLD },
		{ "Bold and Blocks, the other two of a later version", Picks("bold", "huge", "blocks", "huge"), Plus(BOLD, { cardChance = "blocks" }) },
	}
	Both(function(o, where)
		for _, d in ipairs(none) do
			o.saved, o.db = With({ newLayout = true }), d[2]
			local w = World(o)
			w.Tell("Login")
			T.run(10)
			T.eq(#w.order + #SAID, 0, where .. ", " .. d[1] .. ": nothing written or said, the mark neither")
			T.noErrors(where .. ", " .. d[1])
		end
		for _, d in ipairs(odd) do
			o.saved, o.db = With(), { lookPicks = d[2] }
			local w = World(o)
			w.Tell("Login")
			T.eq(Flat(w.saved), Flat(With(d[3])), where .. ", " .. d[1])
			T.eq(w.mark, NOW, where .. ", " .. d[1] .. ": the mark")
			T.noErrors(where .. ", " .. d[1])
		end
	end)
end)

-- FAULT: `<` for `==`: a profile imported from another computer, whose mark is the higher one, never takes the picks.
T.case("S42 the mark goes along with a profile renamed or copied, and nothing is done; reset, built anew or imported: the picks, a single time", function()
	for _, p in ipairs({
		{ "the record's own (renamed, or copied)", NOW, false },
		{ "none (reset, or built anew)", nil, true },
		{ "0", 0, true },
		{ "an earlier one", NOW - 100, true },
		{ "a higher one (imported)", NOW + 100, true },
		{ "something else", "text", true },
	}) do
		local w = World({ saved = With({ newLayout = true }), mark = p[2], db = { lookPicks = Picks("bold", "wall", "blocks", "grid") } })
		w.Tell("Login")
		T.eq(Flat(w.saved), Flat(With(p[3] and Plus(ALL4, { cardLookBefore = true }) or { newLayout = true })), "the mark " .. p[1])
		T.eq(#w.marks, p[3] and 1 or 0, "the mark " .. p[1] .. ": written")
		T.eq(w.mark, NOW, "the mark " .. p[1] .. ": the record's by then")
		w = Login(w)
		T.eq(#w.order, 0, "the mark " .. p[1] .. ": nothing at the next login")
	end
end)

-- FAULT: anything written on Daylight UI's unsaved start profile, the mark alone too: the first write makes it a saved one and ends Daylight UI's own
-- setup guide for a new player (DB.lua:1152-1160).
T.case("S43 on Daylight UI's unsaved start profile a login writes nothing; the first one on a saved profile takes the picks", function()
	GAME.clock = NOW + 60
	local w = World({ start = true, saved = With(), db = { lookPicks = Picks("bold", "wall", "blocks", "grid") } })
	for i = 1, 2 do
		w.Tell("Login")
		T.run(60)
		T.eq(#w.order, 0, "the start profile, login " .. i .. ": nothing written")
		T.eq(w.start, true, "the start profile, login " .. i .. ": still Daylight UI's own")
		T.eq(#SAID, 0, "the start profile, login " .. i .. ": nothing said")
		w = Login(w)
	end
	w = Login(w, { start = false, saved = With({ newLayout = true }) })
	T.eq(Flat(w.saved), Flat(With(Plus(ALL4, { cardLookBefore = true }))), "a saved profile in use: the picks")
	T.eq(w.mark, NOW, "a saved profile in use: the mark")
	w = Login(w)
	T.eq(#w.order, 0, "a saved profile in use: once")
end)

-- FAULT: written in the fight, where a change to the window has to wait; forgotten once it ends; written at its end though there is nothing to take by
-- then (the conditions asked before the fight only).
T.case("S44 a login in a fight: nothing in it, the picks as it ends, and whether there is anything to take is asked then", function()
	Both(function(o, where)
		o.saved = With({ newLayout = true })
		o.db = { lookPicks = Picks("bold", "wall", "blocks", "grid") }
		for _, first in ipairs({ "queue", "event" }) do
			local w = World(o)
			w.Fight("event")
			w.Tell("Login")
			T.run(30)
			T.eq(#w.order, 0, where .. ": nothing written in the fight")
			w.Peace(first)
			T.eq(Flat(w.saved), Flat(With(Plus(ALL4, { cardLookBefore = true }))), where .. ": the picks as it ends")
			T.eq(w.mark, NOW, where .. ": the mark")
			T.eq(#SAID, 0, where .. ": nothing said")
			local n = #w.order
			w.Fight("event")
			w.Peace(first)
			T.eq(#w.order, n, where .. ": nothing at the end of the next fight")
		end
		for what, change in pairs({ ["the mark is the record's by then"] = function(w) w.mark = NOW end,
			["the record is gone by then"] = function() DaylightRecipesDB.lookPicks = nil end }) do
			local w = World(o)
			w.Fight("event")
			w.Tell("Login")
			change(w)
			w.Peace("queue")
			T.eq(#w.order, 0, where .. ", " .. what .. ": nothing written")
		end
	end)
end)

-- FAULT: the picks held back for a player of another profession window, so they are missing once Recipes is picked there; that choice written too; the
-- mark written although nothing could be, or an error came before it: that profile never gets the picks.
T.case("S45 with another profession window picked the four are written and that choice isn't; where a write fails there is no mark, and the next login tries again", function()
	Both(function(o, where)
		o.db = { lookPicks = Picks("bold", "wall", "blocks", "grid") }
		for _, other in ipairs({ "game", "pane" }) do
			o.saved = With({ window = other })
			local w = World(o)
			w.Tell("Login")
			T.eq(Flat(w.saved), Flat(With(Plus(ALL4, { window = other }))), where .. ", " .. other .. " in use")
			T.eq(w.mark, NOW, where .. ", " .. other .. " in use: the mark")
		end
		o.saved = With()
		local w = World(Plus(o, { refuse = function() return true end }))
		w.Tell("Login")
		T.eq(#w.order, 0, where .. ", every write refused: nothing written, the mark neither")
		T.noErrors(where .. ", every write refused")
		w = Login(w)
		T.eq(Flat(w.saved), Flat(With(ALL4)), where .. ", every write refused: the next login takes the picks")
		T.eq(w.mark, NOW, where .. ", every write refused: and the mark")
		w = World(Plus(o, { refuse = function(key) if key == "pinnedLook" then error("no write") end end }))
		w.Tell("Login")
		T.eq(#ERRORS, 1, where .. ", an error at one of the four: reported once")
		ERRORS = {}
		T.eq(w.mark, nil, where .. ", an error at one of the four: no mark")
		w = Login(w)
		T.eq(Flat(w.saved), Flat(With(ALL4)), where .. ", an error at one of the four: the next login takes the picks")
		T.eq(w.mark, NOW, where .. ", an error at one of the four: and the mark")
	end)
end)

-- ---- the line, once more ---------------------------------------------------------------------------------------------------
-- FAULT: a tour asked for while the picker is up forgotten in Daylight UI's window: "Look saved" comes as the tour starts; the note of it kept, so a
-- run of Daylight UI's own button says nothing any more.
T.case("S46 a tour asked for while the picker is up: no line at Finish; no tour, or a later run: the line", function()
	local LINE = "Look saved. Type /recipes to see it."
	Both(function(o, where)
		o.saved = With()
		for _, play in ipairs({ { "a tour the second time", nil, Nothing, 0 }, { "a tour the first time", Nothing, nil, 0 }, { "a tour both times", Nothing, Nothing, 0 },
			{ "no tour", nil, nil, 1 } }) do
			local at, w = where .. ", asked for twice, " .. play[1], World(o)
			w.Open(play[2])
			w.Pick("bold")
			w.Open(play[3])
			T.eq(w.Picture(), "page 1, picked bold, current old, picked", at .. ": the page and the picks as they were")
			w.Finish()
			T.run(5)
			T.eq(Flat(w.saved), Flat(With(BOLD)), at .. ": saved")
			T.eq(#SAID, play[4], at .. ": lines in chat")
			if o.alone then w.Open() else w.guides.Button() end
			w.Pick("new")
			w.Finish()
			T.run(5)
			T.eq(SaidCount(LINE), play[4] + 1, at .. ": a later run says it")
		end
		for _, first in ipairs({ "queue", "event" }) do
			local at, w = where .. ", asked for with a tour in a fight that hid it, the " .. first .. " first", World(o)
			w.Open()
			w.Pick("bold")
			w.Fight("event")
			w.Open(Nothing)
			w.Peace(first)
			w.Finish()
			T.run(5)
			T.eq(Flat(w.saved), Flat(With(BOLD)), at .. ": saved")
			T.eq(SaidCount(LINE), 0, at .. ": no such line")
		end
	end)
end)

-- ---- a player who never picked a look -----------------------------------------------------------------------------------------
-- What is saved for each pick by a player with nothing saved, whose window is Card Look: Standard all the same.
local FROM_START = {
	old = { newLayout = false, cardLook = false, lookPicked = true },
	new = { newLayout = true, cardLook = false, lookPicked = true },
	standard = { newLayout = true, cardLook = true, lookPicked = true },
	bold = { newLayout = true, cardLook = true, cardStyle = "bold", lookPicked = true },
}
-- FAULT: the picker reads the saved values past ns.Get (Compact is ticked and Current over a window in Card Look); something written to show it.
T.case("S47 never picked: Standard is picked and Current as it opens, and shutting it again writes nothing", function()
	Both(function(o, where)
		o.startLook = true
		local w = World(o)
		w.Open()
		T.eq(w.Picture(), "page 1, picked standard, current standard, nil", where .. ": page 1")
		w.Pick("old")
		T.eq(w.Picture(), "page 1, picked old, current standard, picked", where .. ": Compact clicked")
		w.X()
		T.eq(#w.order, 0, where .. ": shut, nothing written")
		T.eq(DaylightRecipesDB, nil, where .. ": nothing kept for the account")
	end)
end)

-- FAULT: Finish keeps "old" for a player who clicked nothing (their other characters lose Card Look); Compact clicked and nothing written, as what is
-- saved says it already; the outcome lost at the next login.
T.case("S48 never picked: Finish keeps what was clicked, and Standard when nothing was, for this profile and the account", function()
	Both(function(o, where)
		o.startLook = true
		for _, look in ipairs({ "nothing", "old", "new", "standard", "bold" }) do
			local at, w = where .. ", clicked: " .. look, World(o)
			local is = look == "nothing" and "standard" or look
			w.Open()
			if look ~= "nothing" then w.Pick(look) end
			w.Finish()
			T.run(5)
			T.eq(Flat(w.saved), Flat(With(FROM_START[is])), at .. ": saved")
			T.eq(DaylightRecipesDB.lookPicks.look, is, at .. ": the account's look")
			T.eq(w.mark, DaylightRecipesDB.lookPicks.at, at .. ": the mark")
			T.eq(#SAID, is == "standard" and 0 or 1, at .. ": a line only for a look that changed")
			for i = 1, 2 do
				w = Login(w)
				T.eq(#w.order, 0, at .. ", login " .. i .. " after it: nothing written")
				w.Open()
				T.eq(w.Picture(), ("page 1, picked %s, current %s, nil"):format(is, is), at .. ", login " .. i .. " after it")
				w.X()
			end
		end
	end)
end)

-- FAULT: Take passed over where nothing is saved, or its "old" taken for what is there already: the player's other character keeps Card Look after
-- picking the old window; a start profile of Daylight UI's written to.
T.case("S49 never picked on this profile: a login takes the account's look, the old window too; not on a start profile", function()
	Both(function(o, where)
		o.startLook = true
		for _, look in ipairs(LOOKS) do
			local at = where .. ", the account's look: " .. look
			o.db = { lookPicks = Picks(look, "lanes", "graph", "slim") }
			local w = World(o)
			w.Tell("Login")
			T.eq(Flat(w.saved), Flat(With(FROM_START[look])), at .. ": saved")
			T.eq(w.mark, NOW, at .. ": the mark")
			w = Login(w)
			T.eq(#w.order, 0, at .. ": once")
			w.Open()
			T.eq(w.Picture(), ("page 1, picked %s, current %s, nil"):format(look, look), at .. ": in use")
		end
	end)
	local w = World({ startLook = true, start = true, db = { lookPicks = Picks("old", "lanes", "graph", "slim") } })
	w.Tell("Login")
	T.run(60)
	T.eq(#w.order, 0, "a start profile: nothing written")
	T.ok(w.start, "a start profile: still Daylight UI's own")
end)

-- FAULT: Bold's two choices left out of the start look's rule (Core.lua's Picked and LOOK_KEYS): Finish writes them before the switch to Bold, and
-- the look's own two switches and the mark have to be saved by then; or a profile where Bold was tried, then turned off, gets Card Look.
T.case("S50 never picked: Bold with Wall and Blocks at Finish is saved whole; a profile with one of the two changed counts as picked", function()
	Both(function(o, where)
		o.startLook = true
		local w = World(o)
		w.Open()
		w.Pick("bold", "wall", "blocks")
		w.Finish()
		T.run(5)
		T.eq(Flat(w.saved), Flat(With(Plus(FROM_START.bold, { cardMaterials = "wall", cardChance = "blocks" }))), where .. ": saved")
		T.eq(w.mark, DaylightRecipesDB.lookPicks.at, where .. ": the mark")
		w = Login(w)
		T.eq(#w.order, 0, where .. ", the login after it: nothing written")
		w.Open()
		T.eq(w.Picture(), "page 1, picked bold, current bold, nil", where .. ", the login after it")
		w.X()
		for key, value in pairs({ cardMaterials = "wall", cardChance = "blocks" }) do
			o.saved = With({ [key] = value })
			w = World(o)
			w.Open()
			T.eq(w.Picture(), "page 1, picked old, current old, nil", where .. ", only " .. key .. " saved: the old window")
			w.X()
		end
		o.saved = nil
	end)
end)

-- FAULT: blizzardLayout or window written, or a new key of the picker's own beside the mark.
T.case("S31 in all of the cases above only the seven settings and the hidden mark were written", function()
	T.eq(table.concat(WRONG, " "), "", "other settings written")
end)

return T.done()
