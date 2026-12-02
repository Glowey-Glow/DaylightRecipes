-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The stand-in for the game under Daylight UI's real files (Tools/tests/run.py loads it after the
-- standalone harness's wow.lua, before any addon): what those files need beyond wow.lua at load and
-- login, plus the switches the tests play (COMBAT, MOUSE, HAS_TARGET, Advance). Each stand-in is
-- named in STUBBED.
STUBBED = {}
local function S(name) STUBBED[#STUBBED + 1] = name end
C_RestrictedActions = C_RestrictedActions or {} S("C_RestrictedActions = {}")
EventRegistry = EventRegistry or { RegisterCallback = function() end, TriggerEvent = function() end } S("EventRegistry no-op")
LOADED = {}
C_AddOns.IsAddOnLoaded = function(n) return LOADED[n] == true end
function FireAddonLoaded(name) LOADED[name] = true Fire("ADDON_LOADED", name) end
local function bitop(a, b, f)
	local r, p = 0, 1
	a, b = a % 2^32, b % 2^32
	for _ = 1, 32 do
		local x, y = a % 2, b % 2
		if f(x, y) then r = r + p end
		a, b, p = (a - x) / 2, (b - y) / 2, p * 2
	end
	return r
end
bit = { band = function(a, b) return bitop(a, b, function(x, y) return x == 1 and y == 1 end) end,
	bor = function(a, b) return bitop(a, b, function(x, y) return x == 1 or y == 1 end) end,
	bxor = function(a, b) return bitop(a, b, function(x, y) return x ~= y end) end,
	lshift = function(a, n) return (a * 2^n) % 2^32 end, rshift = function(a, n) return math.floor((a % 2^32) / 2^n) end }
S("bit (pure Lua)")
function Login()
	LOGGED_IN = true
	Fire("PLAYER_LOGIN")
	Fire("PLAYER_ENTERING_WORLD", true, false)
	Fire("LOADING_SCREEN_DISABLED")
	RunTimers(0)
end
-- The client's xpcall passes extra arguments on (Lua 5.1's doesn't).
local rawx = xpcall
xpcall = function(f, h, ...)
	local n = select("#", ...)
	if n == 0 then return rawx(f, h) end
	local a = { ... }
	return rawx(function() return f(unpack(a, 1, n)) end, h)
end
S("xpcall passing arguments, as the client's")
C_UIFileAsset = { IsKnownFile = function() return true end } S("C_UIFileAsset.IsKnownFile -> true")
-- wow.lua keeps a frame's alpha in o.__alpha; Daylight UI's Motion.Fade keeps its Alpha animation in
-- group.__alpha: an animation group starts without the mock's field.
local origCAG = UIParent.CreateAnimationGroup
local function cleanCAG(s, ...) local g = origCAG(s, ...) rawset(g, "__alpha", nil) return g end
do
	local mt = getmetatable(UIParent)
	local idx = mt.__index
	mt.__index = function(self, key) if key == "CreateAnimationGroup" then return cleanCAG end return idx(self, key) end
end
S("animation groups made without the mock's __alpha field")
local enumT = function() return setmetatable({}, { __index = function(_, k) return k end }) end
AuraContainerSortMethod = enumT() AuraContainerSortDirection = enumT() AuraContainerItemEnchantmentSlot = enumT()
CustomAuraContainerItemEnchantmentPlacement = enumT() AuraContainerItemEnchantmentSortMethod = enumT()
S("AuraContainer* enums (names)")
do
	local meta = C_AddOns.GetAddOnMetadata
	C_AddOns.GetAddOnMetadata = function(name, field)
		if name == "DaylightUI" and field == "Version" then return "2.5.4" end
		if name == "DaylightRecipes" and field == "Version" then return "dev" end
		return meta(name, field)
	end
end
S("GetAddOnMetadata(DaylightUI, Version) = 2.5.4")
-- A clock that plays frames: each step moves the time by dt, runs the timers due, then every
-- OnUpdate script of a visible frame (as the client does each frame). Combat, the mouse and a
-- target are switches the tests set.
COMBAT = false
function InCombatLockdown() return COMBAT == true end
function UnitAffectingCombat() return COMBAT == true end
S("InCombatLockdown/UnitAffectingCombat read COMBAT")
MOUSE = {}   -- frame -> true: the mouse is over it (geometric in game: set its parents too)
HAS_TARGET = false
function UnitExists(u) if u == "target" then return HAS_TARGET end return u == "player" end
function UnitCanAttack() return HAS_TARGET end
S("UnitExists(target)/UnitCanAttack read HAS_TARGET")
local updaters = setmetatable({}, { __mode = "k" })
do
	local mt = getmetatable(UIParent)
	local idx = mt.__index
	local function setScript(s, name, fn)
		if name == "OnUpdate" then updaters[s] = fn end
		return idx(s, "SetScript")(s, name, fn)
	end
	local function hookScript(s, name, fn)
		local r = idx(s, "HookScript")(s, name, fn)
		if name == "OnUpdate" then updaters[s] = s.__scripts.OnUpdate end
		return r
	end
	local function isMouseOver(s) return MOUSE[s] == true end
	mt.__index = function(self, key)
		if key == "SetScript" then return setScript end
		if key == "HookScript" then return hookScript end
		if key == "IsMouseOver" then return isMouseOver end
		return idx(self, key)
	end
end
S("IsMouseOver reads MOUSE[frame]")
function Advance(seconds, dt)
	dt = dt or (1 / 30)
	local stop = NOW + seconds
	while NOW < stop - 1e-9 do
		local step = math.min(dt, stop - NOW)
		RunTimers(step, 100000)
		local list = {}
		for f in pairs(updaters) do if f.__scripts.OnUpdate and f:IsVisible() then list[#list + 1] = f end end
		for _, f in ipairs(list) do
			local fn = f.__scripts.OnUpdate
			if fn then
				local ok, err = pcall(fn, f, step)
				if not ok then ERRORS[#ERRORS + 1] = "[OnUpdate] " .. tostring(err) end
			end
		end
	end
end
-- What the player sees of a frame: its alpha times every parent's (the client's GetEffectiveAlpha;
-- wow.lua returns the frame's own).
do
	local mt = getmetatable(UIParent)
	local idx = mt.__index
	local function eff(s)
		local a, f = 1, s
		while type(f) == "table" do a = a * (rawget(f, "__alpha") or 1) f = rawget(f, "__parent") end
		return a
	end
	mt.__index = function(self, key)
		if key == "GetEffectiveAlpha" then return eff end
		return idx(self, key)
	end
end
S("GetEffectiveAlpha = own alpha x parents' (as the client)")
-- A size change runs OnSizeChanged (the client does, on its next layout pass; here at once).
do
	local mt = getmetatable(UIParent)
	local idx = mt.__index
	local function fire(s, w0, h0)
		if s.__w ~= w0 or s.__h ~= h0 then
			local fn = s.__scripts.OnSizeChanged
			if fn then local ok, err = pcall(fn, s, s.__w, s.__h) if not ok then ERRORS[#ERRORS + 1] = "[OnSizeChanged] " .. tostring(err) end end
		end
	end
	local function setW(s, w) local w0, h0 = s.__w, s.__h idx(s, "SetWidth")(s, w) fire(s, w0, h0) end
	local function setH(s, h) local w0, h0 = s.__w, s.__h idx(s, "SetHeight")(s, h) fire(s, w0, h0) end
	local function setS(s, w, h) local w0, h0 = s.__w, s.__h idx(s, "SetSize")(s, w, h) fire(s, w0, h0) end
	mt.__index = function(self, key)
		if key == "SetWidth" then return setW end
		if key == "SetHeight" then return setH end
		if key == "SetSize" then return setS end
		return idx(self, key)
	end
end
S("SetWidth/SetHeight/SetSize run OnSizeChanged when the size changes")
-- Every Lua file of the installed Daylight UI addons searched for a local copy of TM.Layout,
-- BL.PlaceAnchor or ThreatMeter.Layout (a call through a copy would miss a hook on the table).
-- Needs the list of files from Python (ALL_DUI_FILES).
function SCAN_ALIASES()
	local hits = {}
	for _, path in ipairs(ALL_DUI_FILES or {}) do
		local n = 0
		for line in io.lines(path) do
			n = n + 1
			if line:find("=%s*[%w_%.]*PlaceAnchor%s*$") or line:find("=%s*[%w_%.]*PlaceAnchor[%s,]") or line:find("=%s*[%w_%.]*ThreatMeter%.Layout") or line:find("=%s*TM%.Layout") then
				hits[#hits + 1] = path:match("AddOns/(.*)$") .. ":" .. n
			end
		end
	end
	return table.concat(hits, " ")
end
-- Each hooksecurefunc on a frame's method logged with whether a fight was on (HOOKLOG).
HOOKLOG = {}
do
	local hsf = hooksecurefunc
	hooksecurefunc = function(a, b, c)
		if type(a) == "table" then HOOKLOG[#HOOKLOG + 1] = { target = a, method = b, combat = COMBAT == true } end
		return hsf(a, b, c)
	end
end
S("hooksecurefunc logged in HOOKLOG")
UnitIsConnected = UnitIsConnected or function() return true end
RegisterUnitWatch = RegisterUnitWatch or function() end
UnregisterUnitWatch = UnregisterUnitWatch or function() end
SecureHandlerExecute = SecureHandlerExecute or function() end
S("UnitIsConnected/RegisterUnitWatch/UnregisterUnitWatch/SecureHandlerExecute no-ops")
UnitIsVisible = UnitIsVisible or function() return true end
AbbreviateNumbers = AbbreviateNumbers or function(n) return tostring(n) end S("UnitIsVisible/AbbreviateNumbers simple")
