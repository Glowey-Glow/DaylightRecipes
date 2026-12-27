-- Card Look as the start look (5.9.0), from CLAUDE_TEAM/CARD_DEFAULT_PLAN.md: its rulings, table 1, 4a and 6. The owner's rule: everyone is on Card
-- Look unless they picked a look themselves; a look once picked, or switched off, never turns into Card Look by itself.
--   D1  what each 5.8.x file becomes            D2  nothing written at a login, a start profile included
--   D3  the old window picked, for good         D4  a second character, a second profile
--   D5  the first press on each row             D6  Reset Page, then Card Look off
--   D7  switched in a fight                     D8  a 5.8.1 file, with and without Daylight UI, and from one to the other
--   D9  Finish with nothing clicked
--   H1 to H3  the hole of 4a: New Layout, Blizzard Layout and Bold of 5.8.x, each switched off
-- Real: Core.lua, WindowPreview.lua, Modules/Styles.lua, GloweyLib's Settings.lua. The test's own: the options' reset (Daylight UI's Options/
-- Registry.lua:547-672), what Window.lua does with a changed setting (its SettingChanged), a fight, and what a logout keeps, written anew from
-- Daylight UI's DB.lua:132-155 and 1194-1207 and from GloweyLib's Host.lua: 315-356, 776-792, 5342-5408. Both drop a value equal to its default.
-- Not here: the picker's cards (test_styles, test_stylecards), how a look is drawn (test_look_*), a real login (the lab).
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local ADDON = "DaylightRecipes"
local AT = 1797800000       -- the account's Finish on 5.8.x
local FIGHT = false
local function Nothing() end
function InCombatLockdown() return FIGHT end
function IsLoggedIn() return false end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end
local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end
local function Safe(fn, ...)
	local good, err = pcall(fn, ...)
	if not good then geterrorhandler()(err) end
end
local LOOK_KEYS = { "blizzardLayout", "cardChance", "cardLook", "cardLookBefore", "cardMaterials", "cardStyle", "lookPicked", "lookTaken", "newLayout" }
-- The look's settings in a table as one line; without: a key left out.
local function Flat(t, without)
	local out = {}
	for _, k in ipairs(LOOK_KEYS) do
		if t[k] ~= nil and k ~= without then out[#out + 1] = k .. "=" .. tostring(t[k]) end
	end
	return table.concat(out, " ")
end
local chunks = {}
local function Load(ns, file)
	chunks[file] = chunks[file] or assert(loadfile(ADDON_ROOT .. "/" .. file))
	chunks[file](ADDON, ns)
end

-- ---- the saved files ---------------------------------------------------------------------------------------
local function Fill(t, defaults)
	for k, v in pairs(defaults) do
		if t[k] == nil then t[k] = Copy(v) elseif type(v) == "table" and type(t[k]) == "table" then Fill(t[k], v) end
	end
	return t
end
-- Daylight UI's logout.
local function StripDaylight(t, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(t[k]) == "table" then
				StripDaylight(t[k], v)
				if next(t[k]) == nil then t[k] = nil end
			end
		elseif t[k] == v then
			t[k] = nil
		end
	end
end
-- The stand-in's: with a copy of before (base), only what is the default in both.
local function StripAlone(t, base, defaults)
	for k, v in pairs(defaults) do
		if Same(t[k], v) and (base == nil or Same(base[k], v)) then
			t[k] = nil
			if base then base[k] = nil end
		end
	end
end

-- A player's files. dui: with Daylight UI, its settings profiles by name; without it "Main" is the one set of settings every character has.
-- db: our own file, DaylightRecipesDB.
local function Player(dui, profiles, db)
	local p = { dui = dui, profiles = Copy(profiles or {}), db = Copy(db) }
	if not dui then p.copy = { values = Copy(p.profiles.Main or {}), from = "standalone" } end
	return p
end
local function Kept(p, name) return p.dui and p.profiles[name or "Main"] or p.copy.values end
local function Record(look)
	return { lookPicks = { at = AT, look = look, cardMaterials = "lanes", cardChance = "graph", pinnedLook = "slim" } }
end

-- ---- a session ---------------------------------------------------------------------------------------------
-- From the login on, with the window opened after it. o: profile (Daylight UI's, by name), start (its unsaved start profile), fight (the login is in
-- a fight), unseen (the window isn't opened).
--   s.screen the look on the screen now: "standard", "bold", "new", "blizzard", "old", or the other window in use; s.seen each one since the login;
--   s.writes every setting written, in order; s.values the settings; s.ns
local function Login(p, o)
	o = o or {}
	T.run(5)
	EVENTS, ALL, FIGHT = {}, { UIParent }, o.fight == true
	GloweySettings = nil
	SlashCmdList = {}
	DaylightRecipesDB = Copy(p.db)
	GAME.clock = math.max(GAME.clock, AT) + 3600
	local s = { p = p, name = o.profile or "Main", writes = {}, seen = {}, unsaved = p.dui and o.start == true }
	local heard, values, defaults = {}, nil, nil
	local function Tell(event, ...) for _, fn in ipairs(heard[event] or {}) do Safe(fn, ...) end end
	local me = { On = function(event, fn)
		heard[event] = heard[event] or {}
		table.insert(heard[event], fn)
	end }
	local function Raw(key) return values and values[key] end
	local API = setmetatable({ major = 1, For = function() return me end,
		GetSetting = function(scope, path) if scope == ADDON then return Raw(path) end end }, { __index = function() return Any end })
	local DUI = setmetatable({ API = API }, { __index = function() return Any end })
	function DUI.Get(_, scope, path) return API.GetSetting(scope, path) end
	-- (Any write makes a start profile a saved one, the same value too: Daylight UI's Core.lua, DUI:Set, and DB.Keep.)
	function DUI.Set(_, scope, path, value)
		if scope ~= ADDON then return false end
		s.writes[#s.writes + 1] = path
		s.unsaved = false
		values[path] = value
		Tell("SettingChanged", scope, path, value)
		return true
	end
	function DUI.RegisterPlugin() end
	function DUI.RegisterModule(_, _, spec)
		s.module, defaults = spec, spec.defaults
		local from = p.copy and p.copy.values or {}
		if p.dui then from = not s.unsaved and p.profiles[s.name] or {} end
		values = Fill(Copy(from), defaults)
		s.values = values
	end
	local ns = { DUI = DUI, API = API, state = {}, HasData = function() return true end, DATA_TITLE = "Data", standalone = not p.dui or nil }
	s.ns = ns
	-- (As LoadGloweyLib has them, each file read once: there are hundreds of logins here.)
	for _, name in ipairs(GLOWEY_SERVICES) do Load(ns, "Libs/GloweyLib/" .. name .. ".lua") end
	for _, file in ipairs({ "Locales/Locales.lua", "Floors.lua", "Core.lua" }) do Load(ns, file) end
	T.ok(ns.ok and values ~= nil, "(Core.lua ran to its end and gave its settings)")

	-- A fight's end runs what waited for it, the latest asked for under a key.
	local queue, order = {}, {}
	ns.Host = setmetatable({ Fighting = function() return FIGHT end, AfterFight = function(fn, key)
		if not FIGHT then
			Safe(fn)
			return true
		end
		key = key or fn
		if queue[key] == nil then order[#order + 1] = key end
		queue[key] = fn
		return false
	end }, { __index = function() return Nothing end })
	function s.Fight()
		FIGHT = true
		Fire("PLAYER_REGEN_DISABLED")
	end
	function s.Peace()
		FIGHT = false
		local list, fns = order, queue
		order, queue = {}, {}
		for _, key in ipairs(list) do Safe(fns[key]) end
		Fire("PLAYER_REGEN_ENABLED")
		T.run(1)
	end
	ns.Guide = { Hold = Nothing, Welcoming = function() return false end, StartProfile = function() return s.unsaved end }
	ns.StyleCards = {
		Grid = function(onPick)
			s.pick = onPick
			return { Fill = function() return 100 end, Set = Nothing, Button = Nothing }
		end,
		Window = function(on)
			s.on, s.win = on, CreateFrame("Frame", nil, UIParent)
			s.win:Hide()
			s.win.page = CreateFrame("Frame", nil, s.win)
			s.win.SetPage = Nothing
			return s.win
		end,
	}
	Load(ns, "WindowPreview.lua")
	local P = ns.Preview

	-- What the window draws, by the same questions its files ask.
	function s.Draw()
		local look = ns.Get("window")
		if look == "recipes" then
			look = P.Cards() or P.On() and "new" or ns.Get("blizzardLayout") == true and "blizzard" or "old"
		end
		s.screen = look
		if s.seen[#s.seen] ~= look then s.seen[#s.seen + 1] = look end
		return look
	end
	me.On("SettingChanged", function(scope, path)
		if scope ~= ADDON then return end
		if path == "blizzardLayout" then s.Draw() end
		if path ~= "newLayout" and path ~= "cardLook" and path ~= "cardStyle" then return end
		if path ~= "cardStyle" and P.quiet then return end
		if path == "cardStyle" and ns.Get("cardLook") ~= true then return end
		if FIGHT then
			P.Hold(path)
			if path == "newLayout" then P.LayoutOff() end
			ns.Host.AfterFight(function()
				P.Release()
				s.Draw()
			end, "newLayout")
			return
		end
		if path == "newLayout" then P.LayoutOff() end
		s.Draw()
	end)
	Load(ns, "Modules/Styles.lua")

	-- The options, as Daylight UI's page and the stand-in's work them.
	local function Row(key)
		for _, page in ipairs(s.module.options.pages) do
			for _, group in ipairs(page.groups) do
				for _, item in ipairs(group.items) do if item.key == key then return item, page end end
			end
		end
		error("no row for " .. key, 2)
	end
	local function Value(item) if item.get then return item.get() end return Raw(item.key) end
	local function Put(item, value) if item.set then item.set(value) else DUI:Set(ADDON, item.key, value) end end
	function s.Shows(key) return Value((Row(key))) end
	function s.Off(key)
		local item = Row(key)
		return item.disabled ~= nil and item.disabled(Raw) and true or false
	end
	function s.Press(key, value)
		T.ok(not s.Off(key), "(the row " .. key .. " can be pressed)")
		Put((Row(key)), value)
		T.run(1)
	end
	local VALUE = { toggle = true, slider = true, dropdown = true, color = true, gradient = true }
	function s.ResetPage()
		local _, page = Row("cardLook")
		for _, group in ipairs(page.groups) do
			for _, item in ipairs(group.items) do
				local default
				if not VALUE[item.type] then default = true
				elseif item.get and item.reset and item.isSet then default = not item.isSet()
				elseif item.get and not item.default then default = true end
				if not default then
					local want
					if item.get then want = item.default and item.default() else want = defaults[item.key] end
					if not Same(Value(item), want) then Put(item, Copy(want)) end
				end
			end
		end
		T.run(1)
	end
	-- Pick a Look, from its opening to Finish, with these cards clicked.
	function s.Finish(...)
		ns.Styles.Open()
		T.ok(s.win ~= nil and s.win:IsShown(), "(Pick a Look is open)")
		for i = 1, select("#", ...) do s.pick((select(i, ...))) end
		for _ = 1, 3 do s.on.next() end
		T.ok(not s.win:IsShown(), "(and shut by Finish)")
		T.run(1)
	end

	-- A logout or a reload: what each file keeps.
	function s.Logout()
		T.run(1)
		p.db = Copy(DaylightRecipesDB)
		if p.dui then
			p.copy = { values = Copy(values), from = "dui" }
			if s.unsaved then return end
			local t = Copy(values)
			StripDaylight(t, defaults)
			p.profiles[s.name] = t
		else
			if p.copy.base then Fill(p.copy.base, defaults) end
			p.copy.values = Copy(values)
			StripAlone(p.copy.values, p.copy.base, defaults)
		end
	end
	-- The next login, in the same profile.
	function s.Again()
		s.Logout()
		return Login(p, { profile = s.name, start = s.unsaved })
	end

	-- The login itself. (Changed while Daylight UI was off: into its profile first.)
	if p.dui and p.copy and p.copy.from == "standalone" and not s.unsaved then
		local now, was = Fill(Copy(p.copy.values), defaults), Fill(Copy(p.copy.base or {}), defaults)
		for k in pairs(defaults) do if not Same(now[k], was[k]) then DUI:Set(ADDON, k, Copy(now[k])) end end
	elseif not p.dui then
		if p.copy.from == "dui" then p.copy.base = Copy(values) end
		p.copy.from = "standalone"
	end
	Tell("Login")
	for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }) do Fire(event) end
	if not o.unseen then
		s.seen = {}
		s.Draw()
	end
	T.run(60)
	if not o.unseen then s.Draw() end
	return s
end

local function Written(s) return table.concat(s.writes, " ") end
-- This look now, and after each of two reloads, where nothing is written by itself.
local function Stays(s, look, what)
	T.eq(s.Draw(), look, what .. ": now")
	for i = 1, 2 do
		s = s.Again()
		T.eq(table.concat(s.seen, " "), look, what .. ": reload " .. i)
		T.eq(Written(s), "", what .. ": reload " .. i .. " writes nothing")
	end
	return s
end
local function Both(fn)
	fn(true, "with Daylight UI")
	fn(false, "without it")
end
local STANDARD = { newLayout = true, cardLook = true }
local BOLD = { newLayout = true, cardLook = true, cardStyle = "bold" }

-- ---- D1, D2 ------------------------------------------------------------------------------------------------
-- FAULT: the defaults of newLayout and cardLook set to true ("New Layout alone" is Card Look then, as its cardLook=false was never saved); any
-- one of the seven signs of a pick left out of Picked; cardLook alone taken for a pick.
T.case("D1 what each settings file of 5.8.x becomes, over three logins, the file as it was", function()
	local files = {
		-- what, the look's settings saved, the look it is drawn in, the account's look at its last Finish
		{ "nothing saved, or Standard on and off again without Finish (the same file)", {}, "standard" },
		{ "Finish on the old window", { lookTaken = AT }, "old", "old" },
		{ "Finish on New Layout", { lookTaken = AT, newLayout = true }, "new", "new" },
		{ "Finish on Standard", { lookTaken = AT, newLayout = true, cardLook = true }, "standard", "standard" },
		{ "Finish on Bold", { lookTaken = AT, newLayout = true, cardLook = true, cardStyle = "bold" }, "bold", "bold" },
		{ "Finish on Standard, switched off by hand later", { lookTaken = AT }, "old", "standard" },
		{ "Finish on the old window, New Layout on by hand later", { lookTaken = AT, newLayout = true }, "new", "old" },
		{ "Finish on New Layout, Blizzard Layout on by hand later", { lookTaken = AT, blizzardLayout = true }, "blizzard", "new" },
		{ "New Layout alone", { newLayout = true }, "new" },
		{ "Standard on", STANDARD, "standard" },
		{ "Standard on over New Layout", { newLayout = true, cardLook = true, cardLookBefore = true }, "standard" },
		{ "Bold on", BOLD, "bold" },
		{ "Bold on, then Card Look off over New Layout", { newLayout = true, cardStyle = "bold" }, "new" },
		{ "Bold tried, then off", { cardStyle = "bold" }, "old" },
		{ "Bold tried with Wall, back to Standard, then off", { cardMaterials = "wall" }, "old" },
		{ "Bold tried with Blocks, back to Standard, then off", { cardChance = "blocks" }, "old" },
		{ "Blizzard Layout on", { blizzardLayout = true }, "blizzard" },
		{ "Blizzard Layout and New Layout on", { blizzardLayout = true, newLayout = true }, "new" },
		{ "Blizzard Layout and Card Look on", { blizzardLayout = true, newLayout = true, cardLook = true }, "standard" },
		{ "cardLook saved without New Layout", { cardLook = true }, "standard" },
	}
	Both(function(dui, where)
		for _, f in ipairs(files) do
			local at = where .. ", " .. f[1]
			local p = Player(dui, { Main = f[2] }, f[4] and Record(f[4]))
			local s = Login(p)
			T.eq(Written(s), "", at .. ": the login writes nothing")
			T.eq(table.concat(s.seen, " "), f[3], at .. ": drawn, and never another look first")
			Stays(s, f[3], at)
			T.eq(Flat(Kept(p)), Flat(f[2]), at .. ": the file as it was")
		end
	end)
	local d = Login(Player(true)).ns.DEFAULTS
	T.ok(d.newLayout == false and d.cardLook == false and d.lookPicked == false and d.cardStyle == "standard", "the defaults themselves")
end)

-- FAULT: Preview.On without its question for the window in use (Card Look over the game's window); the start look lost as the window's choice is saved.
T.case("D1b another profession window in use: left alone, and the look by the same rule once the Recipes Window is chosen", function()
	Both(function(dui, where)
		for _, window in ipairs({ "game", "pane" }) do
			for _, f in ipairs({ { {}, "standard" }, { { newLayout = true }, "new" }, { { cardStyle = "bold" }, "old" }, { { blizzardLayout = true }, "blizzard" } }) do
				local saved = Copy(f[1])
				saved.window = window
				local at = where .. ", " .. window .. " in use, saved: " .. Flat(f[1])
				local s = Stays(Login(Player(dui, { Main = saved })), window, at)
				s.Press("window", "recipes")
				Stays(s, f[2], at .. ", Recipes Window chosen")
			end
		end
	end)
end)

-- FAULT: a one-time write of the start look at login (Daylight UI's start profile becomes a saved one, and its setup guide never comes);
-- Take without its question for a start profile; the options' rows writing as they are read; lookPicked among the module's marks, so GloweyLib's
-- Host.lua holds it back from a profile that has the rest of the pick.
T.case("D2 nothing is written at a login: a new player, a start profile, a start profile with the account on the old window", function()
	Both(function(dui, where)
		local s = Login(Player(dui))
		s.Draw()
		T.ok(s.Shows("cardLook") == true and s.Shows("newLayout") == true and s.Shows("cardStyle") == "standard"
			and s.Shows("blizzardLayout") == false, where .. ", a new player: what the options show")
		T.eq(Written(s), "", where .. ", a new player: nothing written, by the login or the options")
		Stays(s, "standard", where .. ", a new player")
		T.eq(Flat(Kept(s.p)), "", where .. ", a new player: nothing in the file")
	end)
	for _, db in ipairs({ false, Record("old") }) do
		local at = "a start profile, " .. (db and "the account on the old window" or "nothing for the account")
		local p = Player(true, {}, db or nil)
		local s = Login(p, { start = true })
		for i = 1, 3 do
			T.eq(Written(s), "", at .. ", login " .. i .. ": nothing written")
			T.eq(s.screen, "standard", at .. ", login " .. i .. ": Card Look")
			T.ok(s.unsaved, at .. ", login " .. i .. ": still the start profile")
			s = s.Again()
			T.eq(next(p.profiles), nil, at .. ", logout " .. i .. ": no profile made of it")
		end
		s.Logout()
		s = Login(p, { profile = "Real" })
		Stays(s, db and "old" or "standard", at .. ", then a real profile")
	end
	local marks = Login(Player(true)).module.marks
	T.ok(marks.lookTaken == true and marks.lookPicked == nil, "lookPicked is the player's choice, not a mark")
end)

-- ---- D3, D4 ------------------------------------------------------------------------------------------------
-- FAULT: `lookPicked` not written by ns.Set (both switches are back at their defaults, the logout drops them, and Card Look is back at the next login).
T.case("D3 from the start look to the old window, by Finish and by each row that does it: for good", function()
	local ways = {
		{ "Finish on Compact", function(s) s.Finish("old") end },
		{ "Card Look off", function(s) s.Press("cardLook", false) end },
		{ "New Layout off", function(s) s.Press("newLayout", false) end },
		{ "Blizzard Layout on and off", function(s) s.Press("blizzardLayout", true) s.Press("blizzardLayout", false) end },
	}
	Both(function(dui, where)
		for _, way in ipairs(ways) do
			local at = where .. ", " .. way[1]
			local s = Login(Player(dui))
			T.eq(s.screen, "standard", at .. ": (Card Look first)")
			way[2](s)
			T.ok(not s.ns.Preview.quiet, at .. ": the window hears the next switch")
			s = Stays(s, "old", at)
			T.ok(s.Shows("cardLook") == false and s.Shows("newLayout") == false, at .. ": its rows off")
			T.eq(Flat(Kept(s.p), "lookTaken"), "lookPicked=true", at .. ": the one thing kept")
			s.Press("cardLook", true)
			Stays(s, "standard", at .. ", Card Look on again")
		end
	end)
end)

-- FAULT: Take passed over on a profile with nothing saved; or it reads the raw values, finds "old" there already and marks nothing.
T.case("D4 the old window by Finish: a second character on this profile and one on each other profile have it too", function()
	Both(function(dui, where)
		local p = Player(dui)
		local s = Login(p)
		s.Finish("old")
		s.Logout()
		Stays(Login(p), "old", where .. ", another character on the same settings")
	end)
	local others = { Never = {}, New = { newLayout = true }, Standard = STANDARD, Bold = BOLD, Tried = { cardStyle = "bold" } }
	local p = Player(true, others)
	local s = Login(p)
	s.Finish("old")
	s.Logout()
	for name in pairs(others) do
		s = Login(p, { profile = name })
		T.eq(s.screen, "old", name .. ": as the account's Finish says")
		Stays(s, "old", name)
	end
	-- (The Blizzard Layout is the old window's own setting: it stays.)
	p = Player(true, { Main = {}, Blizzard = { blizzardLayout = true } })
	s = Login(p)
	s.Finish("old")
	s.Logout()
	Stays(Login(p, { profile = "Blizzard" }), "blizzard", "Blizzard Layout on")
end)

-- FAULT: a row that writes the account's record, so a switch on one profile changes the others.
T.case("D4b the options' row: this profile alone, in both directions", function()
	local p = Player(true, { Other = {}, New = { newLayout = true } })
	local s = Login(p)
	s.Press("cardLook", false)
	s.Logout()
	Stays(Login(p, { profile = "Other" }), "standard", "another profile, never picked")
	Stays(Login(p, { profile = "New" }), "new", "another profile, on New Layout")
	Stays(Login(p), "old", "the one it was pressed on")
end)

-- ---- the hole of 4a ----------------------------------------------------------------------------------------
-- saved: a look of 5.8.x, picked without Finish; look: how it is drawn; off(s): the player switches it off, which takes the last sign of the pick.
local function Hole(saved, look, off)
	Both(function(dui, where)
		local p = Player(dui, { Main = saved, Second = saved, Third = saved })
		local s = Login(p)
		T.eq(s.screen, look, where .. ": (as it was)")
		off(s)
		s = Stays(s, "old", where .. ", switched off")
		s.Logout()
		Stays(Login(p), "old", where .. ", a second character on the same settings")
		if not dui then return end
		s = Stays(Login(p, { profile = "Second" }), look, "a second profile, not touched")
		off(s)
		Stays(s, "old", "a second profile, switched off there too")
		-- (By the account: Finish on the old window elsewhere, taken at the login.)
		s = Login(p)
		s.Finish("old")
		s.Logout()
		s = Login(p, { profile = "Third" })
		T.eq(s.values.lookPicked, true, "a third profile, the account's look taken: kept as picked")
		Stays(s, look == "blizzard" and "blizzard" or "old", "a third profile, the account's look taken")
	end)
end
-- FAULT, H1 to H3: `if LOOK_KEYS[key] and not Picked() then KeepLook() end` in ns.Set, as the plan first had it (lookPicked is written from the start
-- look alone, never for a look picked before there was such a key).
T.case("H1 New Layout alone of 5.8.x, switched off: the old window, never Card Look", function()
	Hole({ newLayout = true }, "new", function(s) s.Press("newLayout", false) end)
end)
T.case("H2 Blizzard Layout of 5.8.x, switched off: the compact window, never Card Look", function()
	Hole({ blizzardLayout = true }, "blizzard", function(s) s.Press("blizzardLayout", false) end)
end)
T.case("H3 Bold of 5.8.x, switched off with its style put back or not: the old window, never Card Look", function()
	Hole(BOLD, "bold", function(s)
		s.Press("cardStyle", "standard")
		T.eq(s.Draw(), "standard", "(Standard in between)")
		s.Press("cardLook", false)
	end)
	Hole(BOLD, "bold", function(s) s.Press("cardLook", false) end)
end)

-- ---- D5, D6 ------------------------------------------------------------------------------------------------
-- FAULT: the raw `get` in CardsOff (Card Style is grayed out under the start look); KeepLook without its two switches (Bold picked: cardStyle is
-- saved, the two are not, and the old window comes up).
T.case("D5 the first press on each row under the start look", function()
	local presses = {
		-- what, the presses, the look after them, what is kept
		{ "Card Look off", { { "cardLook", false } }, "old", { lookPicked = true } },
		{ "Card Look pressed on, as it is", { { "cardLook", true } }, "standard", {} },
		{ "New Layout off", { { "newLayout", false } }, "old", { lookPicked = true } },
		{ "Bold", { { "cardStyle", "bold" } }, "bold", { lookPicked = true, newLayout = true, cardLook = true, cardStyle = "bold" } },
		{ "Bold and back", { { "cardStyle", "bold" }, { "cardStyle", "standard" } }, "standard", { lookPicked = true, newLayout = true, cardLook = true } },
		{ "Bold, then Card Look off", { { "cardStyle", "bold" }, { "cardLook", false } }, "old", { lookPicked = true, cardStyle = "bold" } },
		{ "Blizzard Layout on", { { "blizzardLayout", true } }, "blizzard", { lookPicked = true, blizzardLayout = true } },
		{ "Blizzard Layout on and off", { { "blizzardLayout", true }, { "blizzardLayout", false } }, "old", { lookPicked = true } },
		-- (None of the look's: still never picked.)
		{ "the Default Window and back", { { "window", "game" }, { "window", "recipes" } }, "standard", {} },
		{ "Window Size", { { "winScale", 1.1 } }, "standard", {} },
	}
	Both(function(dui, where)
		for _, e in ipairs(presses) do
			local at = where .. ", " .. e[1]
			local s = Login(Player(dui))
			T.ok(not s.Off("cardStyle") and not s.Off("cardLook") and not s.Off("profChips"), at .. ": the rows that count in Card Look can be used")
			T.ok(s.Off("cardMaterials") and s.Off("cardChance") and s.Off("detailsDefault"), at .. ": Bold's two and the details' are grayed")
			for _, press in ipairs(e[2]) do s.Press(press[1], press[2]) end
			s = Stays(s, e[3], at)
			T.eq(Flat(Kept(s.p)), Flat(e[4]), at .. ": what is kept")
		end
	end)
end)

-- FAULT: ruling C: Blizzard Layout on leaves New Layout or Card Look on (nothing changes on the screen), or on with one of them comes back with it.
T.case("D5b Blizzard Layout turned on takes any look off, and off again it is the compact window", function()
	Both(function(dui, where)
		for what, saved in pairs({ never = {}, new = { newLayout = true }, standard = STANDARD, bold = BOLD,
			["over New Layout"] = { newLayout = true, cardLook = true, cardLookBefore = true } }) do
			local at = where .. ", from " .. what
			local s = Login(Player(dui, { Main = saved }))
			s.Press("blizzardLayout", true)
			T.ok(s.Shows("cardLook") == false and s.Shows("newLayout") == false, at .. ": both rows off")
			s = Stays(s, "blizzard", at .. ", on")
			s.Press("blizzardLayout", false)
			Stays(s, "old", at .. ", off again")
		end
	end)
end)

-- FAULT: Card Look's row without its `default` (Reset Page passes over it: the old window stays); a `default` on New Layout's row (it goes on first,
-- cardLookBefore is true, and Card Look off then leads to New Layout).
T.case("D6 Reset Page: Card Look from every look, and off again to the old window", function()
	local from = {
		{ "the old window", { lookPicked = true }, "old", "old" },
		{ "Finish on the old window", { lookTaken = AT }, "old", "old" },
		{ "Blizzard Layout", { blizzardLayout = true }, "blizzard", "old" },
		{ "Bold", BOLD, "bold", "old" },
		{ "Standard", STANDARD, "standard", "old" },
		{ "never picked", {}, "standard", "old" },
		-- (Accepted, the plan's 4a: New Layout was the look before.)
		{ "New Layout alone", { newLayout = true }, "new", "new" },
	}
	Both(function(dui, where)
		for _, e in ipairs(from) do
			local at = where .. ", from " .. e[1]
			local s = Login(Player(dui, { Main = e[2] }, e[2].lookTaken and Record("old")))
			T.eq(s.screen, e[3], at .. ": (before)")
			s.ResetPage()
			s = Stays(s, "standard", at .. ", reset")
			s.Press("cardLook", false)
			Stays(s, e[4], at .. ", reset, then Card Look off")
		end
	end)
	local s = Login(Player(true))
	s.ResetPage()
	T.eq(Flat(s.values), Flat(Login(Player(true)).values), "never picked: a reset changes none of the look's settings")
end)

-- ---- D7 ----------------------------------------------------------------------------------------------------
-- FAULT: KeepLook leaves Preview.quiet on or clears what SetCards had set (the window hears nothing, or lays out in the fight); its writes held as a
-- switch of their own; the look saved only as the fight ends, so a reload in it loses the pick.
T.case("D7 switched in a fight from the start look: the screen as it was until its end, then the pick, for good", function()
	local switches = {
		{ "Card Look off", { { "cardLook", false } }, "old" },
		{ "New Layout off", { { "newLayout", false } }, "old" },
		{ "Bold", { { "cardStyle", "bold" } }, "bold" },
		{ "Blizzard Layout on", { { "blizzardLayout", true } }, "blizzard" },
		{ "Blizzard Layout on and off", { { "blizzardLayout", true }, { "blizzardLayout", false } }, "old" },
	}
	Both(function(dui, where)
		for _, e in ipairs(switches) do
			for _, unseen in ipairs({ false, true }) do
				for _, reload in ipairs({ false, true }) do
					local at = ("%s, %s%s%s"):format(where, e[1], unseen and ", the window not opened before" or "", reload and ", a reload in the fight" or "")
					local s = Login(Player(dui), { unseen = unseen })
					s.Fight()
					for _, press in ipairs(e[2]) do
						s.Press(press[1], press[2])
						T.eq(s.Draw(), "standard", at .. ": in the fight, after " .. press[1])
					end
					if reload then
						s = s.Again()
						T.eq(Written(s), "", at .. ": the login writes nothing")
					else
						s.Peace()
						T.eq(s.screen, e[3], at .. ": laid out as it ends")
						T.ok(not s.ns.Preview.Holding() and not s.ns.Preview.quiet, at .. ": nothing held")
					end
					Stays(s, e[3], at)
				end
			end
		end
	end)
end)

-- FAULT: Take in the fight, or not after it.
T.case("D7b a login in a fight on a profile never picked, the account on the old window: Card Look until the fight ends, then the old window", function()
	Both(function(dui, where)
		local s = Login(Player(dui, {}, Record("old")), { fight = true })
		T.eq(Written(s), "", where .. ": nothing written in the fight")
		T.eq(s.screen, "standard", where .. ": in the fight")
		s.Peace()
		Stays(s, "old", where .. ": after it")
	end)
end)

-- ---- D8 ----------------------------------------------------------------------------------------------------
-- (A file as 5.8.1 leaves it: other settings too, and one profile that hasn't logged in since the last Finish.)
local function File581(look, more)
	local main = { winScale = 1.1, ahCut = "neutral", mapSwitches = 1, spots = { window = { 40, 900 } }, lookTaken = AT }
	for k, v in pairs(more or {}) do main[k] = v end
	return { Main = main, Late = { winScale = 0.9 }, LateNew = { newLayout = true } }, Record(look)
end
-- FAULT: the account's record read by other names than 5.8.1 wrote; or a player's own settings changed with the look.
T.case("D8 a 5.8.1 file: the look it was in, the profiles not logged in since take the account's, the rest of the file as it was", function()
	Both(function(dui, where)
		for look, more in pairs({ old = {}, new = { newLayout = true }, standard = STANDARD, bold = BOLD }) do
			local at = where .. ", " .. look
			local profiles, db = File581(look, more)
			local p = Player(dui, profiles, db)
			local s = Login(p)
			T.eq(Written(s), "", at .. ": the update writes nothing")
			Stays(s, look, at)
			local kept = Kept(p)
			T.ok(kept.winScale == 1.1 and kept.ahCut == "neutral" and kept.mapSwitches == 1, at .. ": the other settings")
			T.ok(Same(kept.spots, { window = { 40, 900 } }), at .. ": the window's spot")
			T.ok(Same(p.db, db), at .. ": the account's record")
			for _, name in ipairs(dui and { "Late", "LateNew" } or {}) do
				Stays(Login(p, { profile = name }), look, at .. ", the profile " .. name)
				T.eq(p.profiles[name].winScale, profiles[name].winScale, at .. ", the profile " .. name .. ": its other settings")
			end
		end
	end)
end)

-- FAULT: Picked asks whether a value is there and not what it is (Daylight UI's copy for a session without it holds every default); lookPicked lost
-- on the way back.
T.case("D8b Daylight UI turned off for a while: the same look without it, and what was picked meanwhile is there when it is back", function()
	for _, e in ipairs({ { "never picked", {}, "standard" }, { "New Layout alone", { newLayout = true }, "new" }, { "Bold", BOLD, "bold" },
		{ "Blizzard Layout", { blizzardLayout = true }, "blizzard" }, { "the old window", { lookPicked = true }, "old" } }) do
		for _, pick in ipairs({ "nothing", "old", "new", "standard", "bold" }) do
			local at = e[1] .. ", picked without Daylight UI: " .. pick
			local p = Player(true, { Main = e[2] })
			local s = Stays(Login(p), e[3], at .. ", with it")
			s.Logout()
			p.dui = false
			s = Stays(Login(p), e[3], at .. ", without it")
			local want = e[3]
			if pick ~= "nothing" then
				s.Finish(pick)
				-- (The Blizzard Layout is the "old" card's own layout there.)
				want = pick == "old" and s.values.blizzardLayout and "blizzard" or pick
				s = Stays(s, want, at .. ", after it")
			end
			s.Logout()
			p.dui = true
			s = Login(p)
			T.eq(s.screen, want, at .. ", Daylight UI back")
			Stays(s, want, at .. ", Daylight UI back")
		end
	end
end)

-- ---- D9 ----------------------------------------------------------------------------------------------------
-- FAULT: Finish keeps what is saved and not what is in use: "old", for the account.
T.case("D9 Finish with nothing clicked under the start look: Standard, here and for the account, and it can still be switched off", function()
	Both(function(dui, where)
		local p = Player(dui, { Never = {}, New = { newLayout = true } })
		local s = Login(p)
		s.Finish()
		T.eq(p.db, nil, where .. ": (the file is written at the logout)")
		T.eq(DaylightRecipesDB.lookPicks.look, "standard", where .. ": the account's look")
		s = Stays(s, "standard", where)
		T.eq(Flat(Kept(p), "lookTaken"), Flat({ lookPicked = true, newLayout = true, cardLook = true }), where .. ": kept")
		if dui then
			s.Logout()
			for _, name in ipairs({ "Never", "New" }) do Stays(Login(p, { profile = name }), "standard", "the profile " .. name) end
			s = Login(p)
		end
		s.Press("cardLook", false)
		Stays(s, "old", where .. ", Card Look off later")
	end)
end)

return T.done()
