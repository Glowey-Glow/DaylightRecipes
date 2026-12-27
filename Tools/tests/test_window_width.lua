-- The profession window's width and Daylight UI's window room (CLAUDE_TEAM/AUDIT_FIXES_BRIEF.md, ruling 25), over the real
-- Window.lua, WindowState.lua, WindowLayout.lua, WindowPreview.lua and Modules/Look.lua.
--   A1 to A3  as wide as its look the moment it is first shown, before anything is drawn (the room measures it there)
--   B1 to B4  a new width while it is open is told to Host.Moved once, with that width already on the window
--   C1        the same width drawn again tells nothing
--   D1 to D3  closed, in a drag, in a fight: nothing told
--   E1        a Host without Moved: no error
-- Not here: where the room then puts the windows (GloweyGear's test_dock_all_dui.lua), and the bar beside the Auction House.
-- The window's world is test_look_shell.lua's, shortened (a test file can't load another), made anew for every case, as the
-- width at the first opening is what is looked at.
-- "FAULT": a break the case catches.
-- luacheck: no global
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/WindowState.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "run from the plugin's folder")

local function ok(cond, what) return T.ok(cond, what) end
local function eq(got, want, what) return T.eq(got, want, what) end

-- (test_look_shell.lua's list, checked against the client's API documentation; any other method raises.)
local VERIFIED = {}
for name in ([[
ClearAllPoints Click CreateTexture EnableMouse EnableMouseWheel GetBottom GetEffectiveScale
GetFrameLevel GetFrameStrata GetHeight GetLeft GetParent GetRect GetScale GetScript
GetStringHeight GetStringWidth GetText GetTop GetUnboundedStringWidth GetVerticalScroll
GetVerticalScrollRange GetWidth Hide HookScript IsMouseOver IsShown IsTruncated IsVisible
RegisterEvent RegisterForClicks RegisterForDrag RegisterUnitEvent SetAllPoints SetAlpha
SetAtlas SetAttribute SetBlendMode SetClampedToScreen SetClipsChildren SetColorTexture SetDesaturated SetFrameLevel
SetFrameStrata SetHeight SetHorizTile SetIgnoreParentAlpha SetJustifyH SetMinMaxValues SetStatusBarColor SetMovable SetParent
SetPoint SetScale SetScript SetScrollChild SetShown SetSize SetTexCoord SetText SetTextColor
SetTexture SetToplevel SetUserPlaced SetValue SetVertexColor SetVerticalScroll SetWidth SetWordWrap Show
StartMoving StopMovingOrSizing UnregisterEvent
CreateMaskTexture AddMaskTexture SetClampRectInsets
GetObjectType GetName SetMouseClickEnabled IsMouseClickEnabled
ClearFocus SetFocus
SetMotionScriptsWhileDisabled UpdateScrollChildRect GetClampRectInsets
]]):gmatch("%S+") do VERIFIED[name] = true end
local PROTECTED = { SetPoint = true, ClearAllPoints = true, SetSize = true, SetWidth = true, SetHeight = true,
	SetParent = true, SetFrameStrata = true, SetFrameLevel = true, Show = true, Hide = true, SetShown = true,
	SetAllPoints = true, StartMoving = true, Raise = true }

-- A game with the plugin loaded and its window not made yet. Returns what the cases use:
--   settings, ns, errors, told (the window's width at each Host.Moved), first (its width as it was first shown)
local function World()
	local X = { told = {}, errors = {}, fight = false, mouse = false, cursor = { 300, 900 } }
	local ERRORS = X.errors
	local NOW, timers = 100, {}

	-- ---- the game --------------------------------------------------------------------------------
	geterrorhandler = function() return function(e) ERRORS[#ERRORS + 1] = tostring(e) end end
	function InCombatLockdown() return X.fight end
	function GetTime() return NOW end
	function time() return 1700000000 end
	function wipe(t) for k in pairs(t) do t[k] = nil end return t end
	function IsModifiedClick() return false end
	function IsShiftKeyDown() return false end
	function CursorHasItem() return false end
	function ClearCursor() end
	function GetCursorPosition() return X.cursor[1], X.cursor[2] end
	function IsMouseButtonDown() return X.mouse end
	function issecretvalue() return false end
	function SetUIPanelAttribute() error("the game's panel layout was written to", 2) end
	function StaticPopup_Show() end
	function StaticPopup_Hide() end
	StaticPopupDialogs, UISpecialFrames = {}, {}
	DEFAULT_CHAT_FRAME = { AddMessage = function() end }
	C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end,
		NewTicker = function() return { Cancel = function() end } end }
	function X.Flush()
		for _ = 1, 20 do
			if #timers == 0 then break end
			local list = timers
			timers = {}
			for _, fn in ipairs(list) do fn() end
		end
	end

	-- ---- frames ----------------------------------------------------------------------------------
	local IMPL, MT, ALL, EVENTS = {}, {}, {}, {}
	MT.__index = function(t, k)
		if type(k) ~= "string" or not k:match("^%u") then return nil end
		if not VERIFIED[k] and rawget(t, "kind") ~= "GameTooltip" then
			error("widget method not verified against the client's API documentation: " .. k, 2)
		end
		local impl, guard = IMPL[k], PROTECTED[k]
		local fn = function(self, ...)
			if guard and rawget(self, "secure") and X.fight then
				error("protected call " .. k .. " on the secure Stop in a fight", 2)
			end
			if impl then return impl(self, ...) end
		end
		rawset(t, k, fn)
		return fn
	end
	local function NewObj(kind, name, parent, template)
		local o = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, w = 0, h = 0,
			level = parent and (parent.level + 1) or 1, enabled = true, attrs = {} }, MT)
		if template == "SecureActionButtonTemplate" then
			o.secure = true
			if parent ~= rawget(_G, "UIParent") then error("the secure Stop must be UIParent's child") end
		end
		if name then _G[name] = o end
		ALL[#ALL + 1] = o
		return o
	end
	local function strip(text)
		return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
	end
	function IMPL.GetObjectType(self) return self.kind end
	function IMPL.GetParent(self) return self.parent end
	function IMPL.SetParent(self, p) rawset(self, "parent", p) end
	function IMPL.Show(self)
		local was = self.shown
		rawset(self, "shown", true)
		if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
	end
	function IMPL.Hide(self)
		local was = self.shown
		rawset(self, "shown", false)
		if was and self.scripts.OnHide then self.scripts.OnHide(self) end
	end
	function IMPL.SetShown(self, on) if on then self:Show() else self:Hide() end end
	function IMPL.IsShown(self) return self.shown end
	function IMPL.IsVisible(self)
		local o = self
		while o do
			if not o.shown then return false end
			o = o.parent
		end
		return true
	end
	function IMPL.IsMouseOver() return false end
	function IMPL.SetScale(self, s) rawset(self, "scale", s) end
	function IMPL.GetScale(self) return rawget(self, "scale") or 1 end
	function IMPL.GetEffectiveScale() return 1 end
	-- (Where its window is: a case sets the window's left and bottom.)
	local function Up(self, key)
		local o = self
		while o do
			if type(rawget(o, key)) == "number" then return rawget(o, key) end
			o = o.parent
		end
		return 0
	end
	function IMPL.GetLeft(self)
		if rawget(self, "secure") then return self.px end
		return Up(self, "left")
	end
	function IMPL.GetBottom(self)
		if rawget(self, "secure") then return self.py end
		return Up(self, "bottom")
	end
	function IMPL.GetTop(self) return IMPL.GetBottom(self) + self.h end
	function IMPL.GetRect(self) return IMPL.GetLeft(self), IMPL.GetBottom(self), self.w, self.h end
	function IMPL.ClearAllPoints(self) rawset(self, "points", {}) end
	function IMPL.SetPoint(self, point, rel, relPoint, x, y)
		local points = rawget(self, "points") or {}
		rawset(self, "points", points)
		local at = #points + 1
		for i, p in ipairs(points) do if p[1] == point then at = i end end
		points[at] = { point, rel, relPoint, x, y }
		if rawget(self, "secure") then
			if rel == UIParent then
				rawset(self, "px", x)
				rawset(self, "py", y)
			elseif type(rel) == "table" then
				rawset(self, "px", (rel:GetLeft() or 0) + (x or 0))
				rawset(self, "py", (rel:GetBottom() or 0) + (y or 0))
			end
		end
	end
	function IMPL.SetAllPoints(self, rel)
		if rel then
			rawset(self, "w", rel.w)
			rawset(self, "h", rel.h)
		end
	end
	function IMPL.SetSize(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end
	function IMPL.SetWidth(self, w) rawset(self, "w", w) end
	function IMPL.SetHeight(self, h) rawset(self, "h", h) end
	function IMPL.GetWidth(self)
		if self.w == 0 and self.parent and self.parent ~= UIParent and (self.kind == "Frame" or self.kind == "ScrollFrame") then
			return self.parent:GetWidth()
		end
		return self.w
	end
	function IMPL.GetHeight(self) return self.h end
	function IMPL.GetFrameLevel(self) return self.level end
	function IMPL.SetFrameLevel(self, l)
		local by = l - self.level
		rawset(self, "level", l)
		if by == 0 then return end
		for _, o in ipairs(ALL) do
			local up = o.parent
			while up do
				if up == self then
					rawset(o, "level", o.level + by)
					break
				end
				up = up.parent
			end
		end
	end
	function IMPL.GetFrameStrata(self)
		local o = self
		while o do
			if rawget(o, "strata") then return o.strata end
			o = o.parent
		end
		return "MEDIUM"
	end
	function IMPL.SetFrameStrata(self, s) rawset(self, "strata", s) end
	function IMPL.SetScript(self, name, fn) self.scripts[name] = fn end
	function IMPL.GetScript(self, name) return self.scripts[name] end
	function IMPL.HookScript(self, name, fn)
		local old = self.scripts[name]
		self.scripts[name] = old and function(...) old(...) fn(...) end or fn
	end
	function IMPL.SetAttribute(self, k, v) self.attrs[k] = v end
	function IMPL.SetMouseClickEnabled(self, on) rawset(self, "clickOff", on == false or nil) end
	function IMPL.IsMouseClickEnabled(self) return not rawget(self, "clickOff") end
	function IMPL.Click(self)
		if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
	end
	function IMPL.SetText(self, text) rawset(self, "textValue", text) end
	function IMPL.GetText(self) return self.textValue end
	-- (Six units a letter; a string with a width wraps to as many lines as it needs.)
	function IMPL.GetUnboundedStringWidth(self) return 6 * #strip(self.textValue) end
	function IMPL.GetStringWidth(self)
		local w = 6 * #strip(self.textValue)
		if self.w and self.w > 0 then return math.min(w, self.w) end
		return w
	end
	function IMPL.GetStringHeight(self)
		local w = 6 * #strip(self.textValue)
		if self.w and self.w > 0 and w > self.w then return 14 * math.ceil(w / self.w) end
		return 14
	end
	function IMPL.IsTruncated() return false end
	function IMPL.CreateTexture(self) return NewObj("Texture", nil, self) end
	function IMPL.CreateFontString(self) return NewObj("FontString", nil, self) end
	function IMPL.CreateMaskTexture(self) return NewObj("MaskTexture", nil, self) end
	function IMPL.SetClampRectInsets(self, l, r, t, b) rawset(self, "clampInsets", { l, r, t, b }) end
	function IMPL.GetClampRectInsets(self)
		local i = rawget(self, "clampInsets") or { 0, 0, 0, 0 }
		return i[1], i[2], i[3], i[4]
	end
	function IMPL.GetVerticalScrollRange() return 0 end
	function IMPL.GetVerticalScroll() return 0 end
	function IMPL.NumLines() return 0 end
	function IMPL.IsOwned() return false end
	function IMPL.RegisterEvent(self, e) EVENTS[e] = EVENTS[e] or {} EVENTS[e][self] = true end
	IMPL.RegisterUnitEvent = IMPL.RegisterEvent
	function IMPL.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end

	UIParent = NewObj("Frame", "UIParent")
	UIParent.w, UIParent.h = 1920, 1080
	GameTooltip = NewObj("GameTooltip", "GameTooltip")
	function CreateFrame(kind, name, parent, template)
		local o = NewObj(kind, name, parent, template)
		if name == "DaylightRecipesWindow" then
			-- (Its width as Show is called on it for the first time: its OnShow, which draws it, comes after.)
			local show = o.Show
			rawset(o, "Show", function(self, ...)
				if X.first == nil and not self.shown then X.first = self.w end
				return show(self, ...)
			end)
		end
		return o
	end
	-- One frame of the game, dt long, for everything on the screen.
	function X.Tick(dt)
		NOW = NOW + dt
		for i = 1, #ALL do
			local o = ALL[i]
			local fn = o.scripts.OnUpdate
			if fn and o:IsVisible() then fn(o, dt) end
		end
	end

	-- ---- the trade skill -------------------------------------------------------------------------
	local RECIPES = {
		{ id = 3839, name = "Bolt of Silk Cloth", cat = 1, rd = 3, can = 12 },
		{ id = 8762, name = "Silk Headband", cat = 2, rd = 0, can = 4 },
		{ id = 8772, name = "Crimson Silk Belt", cat = 3, rd = 1, can = 0 },
	}
	local byID = {}
	for _, r in ipairs(RECIPES) do byID[r.id] = r end
	C_TradeSkillUI = {
		GetAllRecipeIDs = function()
			local out = {}
			for _, r in ipairs(RECIPES) do out[#out + 1] = r.id end
			return out
		end,
		GetRecipeInfo = function(id)
			local r = byID[id]
			if not r then return nil end
			return { name = r.name, learned = true, categoryID = r.cat, relativeDifficulty = r.rd, icon = 1, numSkillUps = 1,
				isEnchantingRecipe = false }
		end,
		GetCategoryInfo = function(id) return { name = "Category " .. id } end,
		GetCraftableCount = function(id) return byID[id] and byID[id].can or 0 end,
		GetRecipeOutputItemData = function(id) return { itemID = id + 1, icon = 2 } end,
		GetRecipeSchematic = function() return { quantityMin = 1, quantityMax = 1 } end,
		GetRecipeRequirements = function() return {} end,
		GetRecipeCooldown = function() return nil end,
		GetRecipeLink = function(id) return "link:" .. id end,
		GetTradeSkillTexture = function() return 3 end,
		GetTradeSkillListLink = function() return "tradeskill" end,
		IsTradeSkillLinked = function() return false end,
		OpenTradeSkill = function() return true end,
		GetEnchantItems = function() return {} end,
		CraftRecipe = function() end,
		CraftEnchant = function() end,
	}
	C_Item = { GetItemIconByID = function() return 4 end }
	C_SkillInfo = { AbandonSkill = function() end }
	C_Minimap = {
		GetNumTrackingTypes = function() return 1 end,
		GetTrackingInfo = function() return { name = "Find Minerals", texture = 5, active = true, spellID = 2580 } end,
		SetTracking = function() end,
	}
	C_SpellBook, Enum = nil, nil
	function GetProfessions() return 1, 2, nil, 3 end
	function GetProfessionInfo(i)
		if i == 1 then return "Tailoring", 6, 187, 225, 0, 0, 197 end
		if i == 2 then return "Herbalism", 7, 96, 150, 0, 0, 182 end
		return "Fishing", 8, 120, 150, 0, 0, 356
	end
	function UnitName() return "Glowey" end
	function UnitClass() return "Class", "MAGE" end
	function UnitCastingInfo() return "x", "x", 1, NOW * 1000, (NOW + 3) * 1000 end

	-- ---- the plugin's other parts, stood in for --------------------------------------------------
	local ns = { ok = true }
	local SETTINGS = { useAH = true, marks = true, paneWidth = 300, window = "recipes" }
	X.ns, X.settings = ns, SETTINGS
	ns.L = setmetatable({}, { __index = function(_, key) return key end })
	ns.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	ns.state = { mode = nil, line = 197, name = "Tailoring", skill = 187, max = 225, linked = false, recipe = nil }
	ns.LINES = { [197] = true, [171] = true }
	ns.Get = function(key) return SETTINGS[key] end
	ns.Print = function() end
	ns.SkinWindow = function() end
	ns.ShellOf = function(frame) return rawget(frame, "shell") end
	ns.ReskinWindows = function() end
	ns.Fold = function(text) return type(text) == "string" and text:lower() or "" end
	ns.NameLess = function(a, b) return a < b end
	ns.SpellName = function(spell) return byID[spell] and byID[spell].name or ("Spell " .. spell) end
	ns.ItemNameOf = function(itemID) return "Item " .. itemID end
	ns.DataLine = function(line) return ns.LINES[line] and line or nil end
	ns.DATA_TITLE = "Glowey's Recipes: Data"
	ns.HasData = function() return true end
	ns.ReadProfession = function() return true end
	ns.Ask = function(name, ...) return C_TradeSkillUI[name] and C_TradeSkillUI[name](...) end
	local HEARD = {}
	ns.me = { On = function(event, fn) HEARD[event] = HEARD[event] or {} table.insert(HEARD[event], fn) end,
		AttachCraftPane = function() return NewObj("Frame", nil, UIParent) end }
	ns.Changed = function()
		if ns.Window then ns.Window.Render() end
	end
	ns.API = {
		Accent = function() return 1, 0.8, 0.2 end,
		Colors = function() return setmetatable({}, { __index = function() return { 0.8, 0.81, 0.82 } end }) end,
		Font = function() return "font" end,
		Text = function(parent) return NewObj("FontString", nil, parent) end,
		Button = function(parent, text)
			local b = NewObj("Button", nil, parent)
			b.text = NewObj("FontString", nil, b)
			b.text:SetText(text or "")
			b.h = 24
			function b.FitWidth(min) b.w = math.max(min or 64, 6 * #strip(b.text.textValue) + 24) end
			function b.SetOff(on) b.off = on and true or nil end
			function b.SetActive(on) b.active = on end
			function b.Hover() end
			b.FitWidth(64)
			return b
		end,
		MainButton = function() end,
		Close = function(parent, onClick)
			local b = NewObj("Button", nil, parent)
			b.scripts.OnClick = onClick
			b.w, b.h = 20, 20
			return b
		end,
		Switch = function(parent)
			local s = NewObj("Button", nil, parent)
			s.w = 36
			function s.SetOn(on) s.on = on end
			return s
		end,
		Input = function(parent, opts)
			local e = NewObj("EditBox", nil, parent)
			e.h = 24
			e.isSearch = opts and opts.search or nil
			return e
		end,
		Bar = function(parent) return NewObj("StatusBar", nil, parent) end,
		Menu = function() end,
		Skin = function(frame, opts)
			rawset(frame, "skin", opts or {})
			if not rawget(frame, "shell") then
				local s = NewObj("Frame", nil, frame)
				s.level = math.max(0, frame.level - 1)
				rawset(frame, "shell", s)
			end
		end,
		Fade = function() end,
		Speed = { FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 },
		GlowAround = function() return true end,
		GetSetting = function() return "circle" end,
		ClassColor = function() return 1, 1, 1 end,
	}
	local function HostColor(role)
		if role == "pop" then return ns.API.Accent() end
		local c = ns.API.Colors()[role or "TEXT"]
		return c[1], c[2], c[3]
	end
	ns.Host = {
		Ink = function(fs, role, a) local r, g, b = HostColor(role) fs:SetTextColor(r, g, b, a or 1) end,
		Tint = function(tex, role, a, vertex)
			local r, g, b = HostColor(role)
			if vertex then tex:SetVertexColor(r, g, b, a or 1) else tex:SetColorTexture(r, g, b, a or 1) end
		end,
		Untrack = function() end,
		Skin = function(frame, opts) return ns.API.Skin(frame, opts) end,
		FoldTab = function(parent, name)
			local t = CreateFrame("Button", name, parent)
			t:SetSize(14, 34)
			t.__fold = { seam = 0 }
			return t
		end,
		FoldFit = function(t, edge, side, open)
			t.__fold = { seam = 0, edge = edge, side = side, open = open, lit = t.__fold and t.__fold.lit }
			t:SetSize(14, 34)
			return 0
		end,
		FoldLit = function(t, on) t.__fold.lit = on and true or nil end,
		OnStyle = function() end,
		Color = HostColor,
		TipLines = function() end,
		Tip = function() end,
		-- (Daylight UI's window room, told of a new size or spot: how wide the window is as it is told.)
		Moved = function(f) X.told[#X.told + 1] = f and f.w or "no window" end,
		-- (Host.AfterFight: at once out of a fight, else at its end, which no case here comes to: not kept.)
		Fighting = function() return X.fight end,
		AfterFight = function(fn)
			if not X.fight then fn() return true end
			return false
		end,
	}
	ns.Dock = {
		Neighbor = function(_, spec) return spec end,
		Run = function() end, Look = function() end,
		NeighborSnapped = function() return false end,
		NeighborDragged = function() end,
	}
	ns.Pad = {
		On = function() return true end,
		Follow = function(frame, close) frame.padClose = close end,
		Popup = function(frame, close) frame.padClose = close end,
		Settle = function() end, Front = function() end, KeepOff = function() end, Remember = function() end,
		Skip = function() end, Edge = function() end,
		Scroller = function() return { Sync = function() end } end,
		Stick = function() end, Into = function() end, Hints = function() end,
	}
	ns.Calc = {
		version = 1,
		Cut = function() return 0.05 end, CutPercent = function() return 5 end,
		Chance = function() return 0.62, 0.62, "ok" end,
		Thresholds = function() return { 160, 170, 175, 180 } end,
		Step = function() return 1 end,
		SkillUps = function() return 1 end,
		Talents = function() return 0, 0, {} end,
		Materials = function() return { { 4306, 3 }, { 2321, 2 } } end,
		Cost = function() return { rows = { { itemID = 4306, count = 3, kind = "ah", unit = 1400, total = 4200 },
			{ itemID = 2321, count = 2, kind = "vendor", unit = 90, total = 180, who = "Vendor" } }, total = 4380, complete = true } end,
		Worth = function(spell) return { itemID = spell + 1, count = 1, routes = { { label = "Auction House", text = "Auction House", value = 6100, profit = 1720 } } } end,
		Verdict = function() return { word = "Profit per Craft", amount = 1720, ink = "GOOD" } end,
		DataNote = function() return nil end,
		Money = function(copper) return math.floor(copper) .. "c" end,
		ItemInfo = function(itemID) return "Item " .. itemID, nil, 1, 9 end,
		HasAH = function() return true end,
		Vendor = function() return nil end,
		AH = function() return 100 end,
		SaleUnit = function() return 100 end,
		Stale = function() return false end,
		Unit = function() return 100, "ah" end,
	}
	ns.Where = {
		Required = function() return nil end,
		Missing = function() return {} end,
		MissingOne = function() return nil end,
		Rep = function() return nil end,
		StandingName = function() return "Honored" end,
		Npc = function() return nil end,
		Go = function() end,
		ForgetKnown = function() end,
		KnownSet = function() return {} end,
		RankInfo = function() return nil end,
	}
	local CHAR = { queue = {}, prof = {}, known = {} }
	ns.Store = {
		version = 1,
		Char = function() return CHAR end,
		Count = function() return { bags = 5, bank = 2, mail = 0, mine = 7, alts = {}, altTotal = 0 } end,
		Alts = function() return {} end,
		WhoKnows = function() return {} end,
		ForgetProfession = function() end,
	}
	ns.Plan = { CraftNext = function() return {} end, RankName = function() return "Expert" end, Forget = function() end }
	ns.Tips = { Best = function() return 8762 end, LineName = function() return "Tailoring" end, LineIcon = function() return nil end }
	ns.Cooldowns = { List = function() return {} end, Left = function() return "1h 6m" end, Short = function() return "2h" end,
		Sane = function(s) return type(s) == "number" and s > 0 and s or nil end }
	ns.Camping = { 1 }
	ns.Camp = { Has = function() return true end, Section = function() end, Page = function() end }
	ns.Take = { OursNow = function() return true end, Close = function() end }
	ns.Swap = { OnWindow = function(win)
		local b = NewObj("Button", nil, win)
		b.w, b.h = 20, 20
		return b
	end }
	ns.Guide = { Offer = function() end }
	ns.Shop = { Refresh = function() end, Confirm = function() end }
	ns.Prices = { Mogul = function() return true end }
	C_AddOns = { IsAddOnLoaded = function() return false end,
		GetAddOnMetadata = function(name, field) if name == "DaylightRecipes" and field == "Version" then return "@project-version@" end end }
	DaylightUI = { Set = function(_, _, path, value) SETTINGS[path] = value end }

	-- ---- the plugin's own files, in the .toc's order ---------------------------------------------
	local function Load(file) assert(loadfile(ROOT .. "/" .. file))("DaylightRecipes", ns) end
	for _, file in ipairs({ "Ranks.lua", "Queue.lua", "SecureOver.lua", "Doc.lua", "Pages.lua" }) do Load(file) end
	local PG = dofile(ROOT .. "/Tools/tests/mocks_page.lua")
	PG.Route(ns, { [197] = PG.Plan() })
	for _, file in ipairs({ "RoutePage.lua", "GatherPage.lua", "Disenchant.lua", "Craft.lua", "EnchantRow.lua", "Pane.lua",
		"WindowState.lua", "Shelves.lua", "WindowList.lua", "WindowMenu.lua", "WindowChips.lua", "Window.lua", "WindowBlizzard.lua",
		"WindowLayout.lua", "WindowPreview.lua", "Modules/Look.lua", "API.lua" }) do Load(file) end

	-- A setting as the options write it. (An error on the way is kept: Preview.SetCards writes in a pcall.)
	ns.Set = function(key, value)
		SETTINGS[key] = value
		for _, fn in ipairs(HEARD.SettingChanged or {}) do
			local good, err = pcall(fn, "DaylightRecipes", key)
			if not good then ERRORS[#ERRORS + 1] = tostring(err) end
		end
		return true
	end
	-- What the game has for the Blizzard Layout's side tabs.
	function X.BlizzardGame()
		Enum = { SpellBookSpellBank = { Player = 0 } }
		C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = 5000 + slot } end }
		C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
	end
	function X.Blizzard(on)
		if on then X.BlizzardGame() end
		ns.Set("blizzardLayout", on and true or nil)
		X.Flush()
	end
	function X.Cards(on)
		ns.Preview.SetCards(on)
		X.Flush()
	end
	-- The first opening of a profession, with these settings saved.
	function X.Open(saved)
		for k, v in pairs(saved or {}) do SETTINGS[k] = v end
		DaylightRecipesDB = { win = { v = ns.WinState.VERSION, folded = {}, details = {} } }
		ns.Window.SessionStarted()
		X.Flush()
		X.win = ns.Win.win
		X.win.left, X.win.bottom = 16, 404
		ok(X.win:IsShown(), "(the window is open)")
	end
	function X.Forget() for i = #X.told, 1, -1 do X.told[i] = nil end end
	return X
end

local CARDS = { newLayout = true, cardLook = true }

local function Case(name, fn)
	T.case(name, function()
		local X = World()
		local good, err = pcall(fn, X)
		C_SpellBook, Enum = nil, nil
		if not good then error(err, 0) end
		if #X.errors > 0 then error("an error was reported: " .. table.concat(X.errors, " | "), 0) end
	end)
end
-- Told once since the last look at it, with the width the window has now.
local function Once(X, width, what)
	eq(X.win.w, width, what .. ": the window's width")
	eq(table.concat(X.told, " "), tostring(width), what .. ": told once, that width already on the window")
	X.Forget()
end
local function Nothing(X, what)
	eq(table.concat(X.told, " "), "", what .. ": nothing told")
end

-- ---- as it is first shown ------------------------------------------------------------------------
-- FAULT: the window built with W.col (420) whatever the look: the room places the others for that.
Case("A1 Card Look: 760 wide as it is first shown", function(X)
	X.Open(CARDS)
	eq(X.ns.Window.Mode(), "cards", "(Card Look)")
	eq(X.first, 760, "as it is shown, before the first draw")
	eq(X.win.w, 760, "and drawn")
	Nothing(X, "the first draw")
end)

-- FAULT: State.LOOK_W for every look.
Case("A2 the old window: 420 wide as it is first shown", function(X)
	X.Open()
	eq(X.ns.Window.Mode(), "compact", "(the old window)")
	eq(X.first, 420, "as it is shown, before the first draw")
	eq(X.win.w, 420, "and drawn")
	Nothing(X, "the first draw")
end)

-- (673: the game's own window, WindowLayout.lua's Lay.W. Its details may take more in the first draw, for longer craft
-- buttons, as this mock's letters do: that is a change of width like any other.)
-- FAULT: the "layout" branch out of Build.
Case("A3 the Blizzard Layout: its own 673 as it is first shown", function(X)
	X.BlizzardGame()
	X.Open({ blizzardLayout = true })
	eq(X.ns.Window.Mode(), "layout", "(the Blizzard Layout)")
	eq(X.first, 673, "as it is shown, before the first draw")
	if X.win.w == X.first then Nothing(X, "the first draw") else Once(X, X.win.w, "wider in the first draw") end
end)

-- ---- another width while it is open --------------------------------------------------------------
-- FAULT: the draw tells the new width and PreviewSwitched tells it again; or neither does.
Case("B1 Card Look picked, then the old window again: told once each", function(X)
	X.Open()
	X.Forget()
	X.Cards(true)
	Once(X, 760, "Card Look")
	X.Cards(false)
	Once(X, 420, "the old window")
end)

-- FAULT: Hw.Resized out of Size (nothing told).
Case("B2 the Blizzard Layout picked, then the old window again: told once each", function(X)
	X.Open()
	X.Forget()
	X.Blizzard(true)
	eq(X.ns.Window.Mode(), "layout", "(the Blizzard Layout)")
	ok(X.win.w >= 673, "its own width: " .. tostring(X.win.w))
	Once(X, X.win.w, "the Blizzard Layout")
	X.Blizzard(false)
	Once(X, 420, "the old window")
end)

-- FAULT: the same.
Case("B3 Card Look rolled up and unrolled by hand: told once each", function(X)
	X.Open(CARDS)
	X.Forget()
	X.ns.Win.rollButton:Click()
	X.Flush()
	eq(X.ns.Window.Mode(), "rolled", "(rolled up)")
	ok(X.win.w < 760, "narrower: " .. tostring(X.win.w))
	Once(X, X.win.w, "rolled up")
	X.ns.Win.rollButton:Click()
	X.Flush()
	Once(X, 760, "unrolled")
end)

-- FAULT: `if not slideW` out of Size (told while it slides); or the draw at the slide's end not telling.
Case("B4 the old window's details slid open and shut: told once, at the end", function(X)
	X.Open()
	X.Forget()
	for _, e in ipairs({ { true, 780, "open" }, { false, 420, "shut" } }) do
		local from = X.win.w
		X.ns.Window.SetDetails(e[1])
		X.Tick(0.05)
		X.Tick(0.05)
		ok(X.win.w ~= from and X.win.w ~= e[2], e[3] .. ": (on its way, " .. tostring(X.win.w) .. ")")
		Nothing(X, e[3] .. ", on its way")
		for _ = 1, 6 do X.Tick(0.05) end
		X.Flush()
		Once(X, e[2], e[3])
	end
end)

-- ---- the same width ------------------------------------------------------------------------------
-- FAULT: `if width == Hw.width` out of Hw.Resized.
Case("C1 the same width drawn again: nothing told", function(X)
	X.Open()
	X.Forget()
	local Window = X.ns.Window
	local function Draws(what)
		local width = X.win.w
		Window.Render()
		Window.Relayout()
		Window.Select(8762)
		Window.SetTab("queue")
		Window.SetTab("recipes")
		Window.Select(3839)
		X.Flush()
		eq(X.win.w, width, what .. ": (as wide as before)")
		Nothing(X, what)
	end
	Draws("the old window")
	X.ns.Set("newLayout", true)
	X.Flush()
	eq(X.win.w, 420, "New Layout: as wide as the old window")
	Nothing(X, "New Layout picked")
	X.Cards(true)
	X.Forget()
	Draws("Card Look")
end)

-- ---- not then ------------------------------------------------------------------------------------
-- FAULT: Window.Shown() out of Hw.Resized's or PreviewSwitched's conditions; or Hw.width taken as told while closed, so the
-- opened window's new width is never said.
Case("D1 a look picked while the window is closed: nothing told until it opens", function(X)
	X.Open()
	X.win:Hide()
	X.Flush()
	X.Forget()
	X.Cards(true)
	ok(not X.win:IsShown(), "(still closed)")
	Nothing(X, "closed")
	X.win:Show()
	X.Flush()
	Once(X, 760, "opened")
end)

-- (The details open by their setting, so the width changes at once.)
-- FAULT: win.dragging out of the condition.
Case("D2 wider in the middle of a drag: nothing told until it is let go", function(X)
	X.Open()
	X.Forget()
	X.mouse, X.cursor = true, { 300, X.win.bottom + X.win.h - 10 }
	X.win:GetScript("OnDragStart")(X.win, "LeftButton")
	ok(X.win.dragging, "(in hand)")
	X.ns.Set("detailsDefault", true)
	eq(X.win.w, 780, "(the details open)")
	Nothing(X, "in hand")
	X.mouse = false
	X.win:GetScript("OnDragStop")(X.win, "LeftButton")
	X.Flush()
	ok(not X.win.dragging, "(let go)")
	Once(X, 780, "let go")
end)

-- FAULT: InCombatLockdown() out of the condition.
Case("D3 in a fight: nothing told", function(X)
	X.Open()
	X.Forget()
	X.fight = true
	X.ns.Set("detailsDefault", true)
	eq(X.win.w, 780, "(the details open)")
	Nothing(X, "the details")
	X.Cards(true)
	eq(X.win.w, 780, "(Card Look waits for its end)")
	Nothing(X, "Card Look picked")
	X.fight = false
end)

-- ---- an older Host -------------------------------------------------------------------------------
-- FAULT: `H.Moved` out of Hw.Moved's condition.
Case("E1 a Host without Moved: every change of width goes on, no error", function(X)
	X.ns.Host.Moved = nil
	X.Open()
	X.ns.Set("detailsDefault", true)
	eq(X.win.w, 780, "the details")
	X.Cards(true)
	eq(X.win.w, 760, "Card Look")
	X.Cards(false)
	X.ns.Set("detailsDefault", nil)
	eq(X.win.w, 420, "the old window")
	X.Blizzard(true)
	ok(X.win.w >= 673, "the Blizzard Layout")
	Nothing(X, "no one to tell")
end)

return T.done()
