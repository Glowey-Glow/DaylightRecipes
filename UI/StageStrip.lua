-- Glowey's Recipes: the Stage Materials strip under the open bank's bottom right corner.
-- One button and one line ("Withdraw 6 · Deposit 9", counted in stacks), with a quiet line under it for what
-- doesn't fit, why deposits are off, or how the last run ended. What moves and whether it fits is ns.Stage's
-- (Modules/Stage.lua): this file only draws it, on Stage.OnChange, and passes the press on.
--   * At Daylight UI's bank (API.GetFrame("bank"), DaylightUI/API.lua:1291), else the game's BankFrame. The strip
--     is a child of UIParent, only anchored to either: no parent, script, hook or value of theirs is touched.
--   * Under the bank while there is room, else beside it, else over its top edge: never on the bank itself. (At
--     the game's bank never on the right: its page tabs hang there, Camelot/BankFrame.lua:124.) With no room
--     anywhere it is out of sight until the bank is moved.
--   * No polling. Where it stands is looked at when Stage says something changed, when a mouse button is let go
--     (a drag's end), on a change of scale or look, and a few one-shot times after the bank opens.
--   * In a fight it is neither placed nor brought up; what it says still follows.
local _, ns = ...
if not ns.ok then return end
local Stage, Shop, Doc = ns.Stage, ns.Shop, ns.Doc
if not (Stage and Stage.OnChange and Doc) then return end

local L, API = ns.L, ns.API
local Color = Doc.Color

local ROW, EDGE, GAP = 32, 14, 8   -- as the vendor strip's (Shop.lua)
local NAMES = 3                    -- items named on the strip
local TIP_ROWS = 10                -- items named in each part of the tooltip
local BURST = { 0, 0.5, 1, 2, 3 }  -- seconds after the bank opens (Daylight UI fades and slides its window in)
local SETTLE = 0.2                 -- seconds after a change, once the bank has laid itself out again
local ABOVE = { BACKGROUND = "HIGH", LOW = "HIGH", MEDIUM = "HIGH", HIGH = "DIALOG" }

local strip
local wanted = false               -- the bank is open and the strip belongs on it
local seen                         -- the last result already shown, or older than this visit
local Draw, Look

local function Hex(ink) return Doc.Hex(Color(ink)) end
local function Accent(n) return Hex("ACCENT") .. n .. "|r" end

-- ---------------------------------------------------------------------------------------------
-- What it says
-- ---------------------------------------------------------------------------------------------

local WHY_LEFT = {
	noSpace = L["No Space"],
	locked = L["Locked"],
	accountBank = L["In the Account Bank"],
}
local WHY_STOPPED = {
	bankClosed = L["Bank Closed"],
	combat = L["In Combat"],
	cursor = L["Cursor in Use"],
	changed = L["Plan Changed"],
	timeout = L["Move Failed"],
	stopped = L["Stopped"],
}
-- The line of a state in which the button is off.
local OFF = {
	notReady = L["Reading the Bank"],
	routes = L["Working Out Routes"],
	combat = L["In Combat"],
	nothing = L["Nothing to Move"],
	noSpace = L["No Space"],
}
local ABOUT = L["Withdraws what the routes and the queue need. Deposits crafting materials with no planned use. Moves and counts whole stacks."]
-- (plan.depositsOff: a route's solve failed at this visit, or the professions aren't read. One that is still being
-- worked out is the state "routes" instead.)
local NO_DEPOSITS = L["Deposits Off: Route Not Worked Out"]

-- The state to draw, or nil for no strip.
local function State()
	if ns.Get("stageMaterials") == false then return nil end
	local state = Stage.State()
	if state == nil or state == "off" or state == "closed" then return nil end
	-- (Not ready: the bank is open, its tabs are not read, so Open() is still false.)
	if state ~= "notReady" and not Stage.Open() then return nil end
	return state
end

-- How many stacks a plan moves each way.
local function Stacks(plan)
	local out, back = 0, 0
	for _, m in ipairs(plan and plan.moves or {}) do
		if m.kind == "withdraw" then out = out + 1 else back = back + 1 end
	end
	return out, back
end

-- The last run's result while it is news, or nil.
local function Result()
	local last = Stage.Last()
	if last ~= seen then return last end
end

-- "Moved 9 of 9", or "Moved 3 of 9 · Move Failed".
local function ResultText(r)
	local text = L["Moved %d of %d"]:format(r.done, r.all)
	if r.ok then return text end
	return text .. " · " .. (WHY_STOPPED[r.why] or L["Stopped"])
end

-- The names of what was left out for no room (noRoom), or else for another reason, "A, B, C, +2 More".
local function LeftNames(plan, noRoom)
	local names, had, more = {}, {}, 0
	for _, l in ipairs(plan and plan.left or {}) do
		if l.item and not had[l.item] and (l.why == "noSpace") == noRoom then
			had[l.item] = true
			if #names < NAMES then
				names[#names + 1] = ns.ItemNameOf(l.item) or L["Item %d"]:format(l.item)
			else
				more = more + 1
			end
		end
	end
	if #names == 0 then return nil end
	if more > 0 then names[#names + 1] = L["+%d More"]:format(more) end
	return table.concat(names, ", ")
end

-- ---------------------------------------------------------------------------------------------
-- The tooltip
-- ---------------------------------------------------------------------------------------------

-- One part: its heading and its rows ({ name, right }), by name, the first TIP_ROWS of them.
local function Part(tip, title, rows)
	if #rows == 0 then return end
	table.sort(rows, function(a, b)
		if a.sort ~= b.sort then return a.sort < b.sort end
		return a.right < b.right
	end)
	tip:AddLine(" ")
	tip:AddLine(title, Color("ACCENT"))
	local r, g, b = Color("VALUE")
	for i = 1, math.min(#rows, TIP_ROWS) do tip:AddDoubleLine(rows[i].name, rows[i].right, r, g, b, r, g, b) end
	if #rows > TIP_ROWS then tip:AddLine(L["+%d More"]:format(#rows - TIP_ROWS), Color("OFF")) end
end

local function Row(item, right)
	return { name = (Doc.ItemName(item)), sort = ns.ItemNameOf(item) or "", right = tostring(right) }
end

local function Counted(counts)
	local rows = {}
	for item, n in pairs(counts or {}) do
		if type(n) == "number" and n > 0 then rows[#rows + 1] = Row(item, n) end
	end
	return rows
end

local function FillTip(tip)
	local plan = strip.plan
	tip:SetText(L["Stage Materials"], Color("VALUE"))
	local r, g, b = Color("TEXT")
	tip:AddLine(ABOUT, r, g, b, true)
	if plan then
		if plan.depositsOff then
			local wr, wg, wb = Color("WARN")
			tip:AddLine(NO_DEPOSITS, wr, wg, wb, true)
		end
		-- (The headings count stacks, as the strip's line does; the rows count items.)
		local out, back = Stacks(plan)
		Part(tip, L["Withdraw %s"]:format(out), Counted(plan.withdraw))
		Part(tip, L["Deposit %s"]:format(back), Counted(plan.deposit))
		Part(tip, L["Withdrawn Beyond Need"], Counted(plan.extra))
		local left = {}
		for _, l in ipairs(plan.left or {}) do
			if l.item then
				local row = Row(l.item, WHY_LEFT[l.why] or "")
				if (tonumber(l.count) or 0) > 0 then row.name = row.name .. " x " .. l.count end
				left[#left + 1] = row
			end
		end
		Part(tip, L["Left Out"], left)
	end
end

local function ShowTip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	pcall(FillTip, GameTooltip)
	GameTooltip:Show()
	-- (Beside the bank and the strip, never over the strip: Tips.Place. The strip is its own window.)
	if ns.Tips and ns.Tips.Place then ns.Tips.Place(GameTooltip, owner) end
end

local function HideTip(owner)
	if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

-- ---------------------------------------------------------------------------------------------
-- The strip
-- ---------------------------------------------------------------------------------------------

local function New()
	local s = CreateFrame("Frame", "DaylightRecipesStageStrip", UIParent)
	s:SetSize(200, ROW)
	s:SetClampedToScreen(true)
	s:EnableMouse(true)
	s:Hide()
	ns.SkinWindow(s)
	s.line = Doc.Text(s, "body")
	s.line:SetJustifyH("LEFT")
	s.line:SetWordWrap(false)
	s.detail = Doc.Text(s, "small")
	s.detail:SetJustifyH("LEFT")
	s.detail:SetWordWrap(true)
	s.main = API.Button(s, L["Stage Materials"], 24)
	if type(API.MainButton) == "function" then pcall(API.MainButton, s.main, true) end
	-- (Asked again at the press: Stage works out a fresh plan, or stops the run under way.)
	s.main:SetScript("OnClick", function() if State() then Stage.Press() end end)
	-- (Its tooltip, with what is left out and why, shows on an off button too: Doc.lua:883 does the same.)
	if s.main.SetMotionScriptsWhileDisabled then s.main:SetMotionScriptsWhileDisabled(true) end
	for _, f in ipairs({ s, s.main }) do
		f:HookScript("OnEnter", ShowTip)
		f:HookScript("OnLeave", HideTip)
	end
	s:HookScript("OnHide", function(self)
		HideTip(self)
		HideTip(self.main)
	end)
	-- A controller (Guide.lua's Pad), as at the vendor strip: LT / RT reach it from the bank, which keeps the
	-- cursor as the strip shows; A or X presses, B goes back.
	s.padSecond = true
	s.padKeys = {
		{ key = "X", label = function() return s.main.text:GetText() or "" end,
		  when = function() return s.main:IsShown() and not s.main.off end,
		  run = function() s.main:Click() end },
	}
	ns.Pad.Follow(s, function() ns.Pad.Back(s) end)
	return s
end

-- The words for the state it is in now. Everything is set each time, so nothing stays from the last one.
local function Say(s, state)
	local moving = state == "moving"
	local plan
	if state == "ready" or state == "nothing" or state == "noSpace" then plan = Stage.Plan() end
	local result = not moving and Result() or nil
	s.plan = plan

	local text, ink, ready = nil, "VALUE", false
	if moving then
		local done, all = Stage.Progress()
		text = L["Moving %d of %d"]:format(done or 0, all or 0)
	elseif state == "ready" and plan then
		local out, back = Stacks(plan)
		local said = {}
		if out > 0 then said[#said + 1] = L["Withdraw %s"]:format(Accent(out)) end
		if back > 0 then said[#said + 1] = L["Deposit %s"]:format(Accent(back)) end
		ready = #said > 0
		text = ready and table.concat(said, " · ") or nil
	end
	if not text then
		text = OFF[state] or OFF.nothing
		ink = state == "noSpace" and "WARN" or "OFF"
	end
	s.line:SetText(text)
	s.line:SetTextColor(Color(ink))

	local under = {}
	local function Under(words, c) if words then under[#under + 1] = Hex(c) .. words .. "|r" end end
	if result then Under(ResultText(result), result.ok and "GOOD" or "WARN") end
	if plan then
		local tight, other = LeftNames(plan, true), LeftNames(plan, false)
		Under(tight and L["Doesn't Fit: %s"]:format(tight), "WARN")
		Under(other and L["Left Out: %s"]:format(other), "OFF")
		if plan.depositsOff then Under(NO_DEPOSITS, "WARN") end
	end
	s.said = #under > 0
	s.detail:SetText(table.concat(under, "\n"))
	s.detail:SetShown(s.said)

	-- (One width for both of its words, so it stays put as a run starts and ends.)
	local b = s.main
	b.text:SetText(moving and L["Stage Materials"] or L["Stop"])
	b.FitWidth(96)
	local other = b:GetWidth()
	b.text:SetText(moving and L["Stop"] or L["Stage Materials"])
	b.FitWidth(96)
	b:SetWidth(math.max(other, b:GetWidth()))
	local off = not (moving or ready)
	local was = b.off == true
	b.SetOff(off)
	-- (A controller's cursor off a button that just went off.)
	if was ~= off and s:IsShown() then ns.Pad.Settle() end
	s.laid, s.fresh = nil, true
end

local function Num(v) return type(v) == "number" and v or 0 end

-- Sizes the strip to its words, no wider than the bank unless the line alone is: words that don't fit in
-- the width go on another row, nothing is cut.
local function Lay(s, most)
	if s.laid and math.abs(s.laid - most) < 0.5 then return end
	s.laid = most
	local lw, bw = math.ceil(Num(s.line:GetStringWidth())), s.main:GetWidth()
	s.detail:SetWidth(0)
	local dw = s.said and math.ceil(Num(s.detail:GetStringWidth())) + 2 or 0
	local one = EDGE + lw + 16 + bw + GAP
	local w = math.max(math.min(most, math.max(one, dw + 2 * EDGE)), lw + 2 * EDGE, bw + 2 * GAP)
	local two = one > w
	local h = two and 60 or ROW
	s.line:ClearAllPoints()
	s.main:ClearAllPoints()
	s.detail:ClearAllPoints()
	s.line:SetPoint("LEFT", s, "TOPLEFT", EDGE, -16)
	s.main:SetPoint("RIGHT", s, "TOPRIGHT", -GAP, two and -44 or -16)
	if s.said then
		s.detail:SetPoint("TOPLEFT", s, "TOPLEFT", EDGE, -h)
		s.detail:SetWidth(w - 2 * EDGE)
		h = h + math.ceil(Num(s.detail:GetStringHeight())) + 8
	end
	s:SetSize(w, h)
end

-- ---------------------------------------------------------------------------------------------
-- Where it stands
-- ---------------------------------------------------------------------------------------------

-- On screen, not just shown: Daylight UI keeps the game's bank under a hidden frame, or off the screen's edge
-- until the character has its first tab (DaylightUI_Bags/Bank.lua:431).
local function Visible(f)
	if type(f) ~= "table" or not f.IsVisible or not f:IsVisible() then return false end
	if f.GetEffectiveAlpha and f:GetEffectiveAlpha() < 0.05 then return false end
	local left = f:GetLeft()
	return type(left) == "number" and left > -200
end

local function Host()
	local ok, f = pcall(function() return API.GetFrame and API.GetFrame("bank") end)
	if ok and Visible(f) then return f, "daylight" end
	f = rawget(_G, "BankFrame")
	if Visible(f) then return f, "game" end
end

-- A frame's edges in the units of a scale: left, right, bottom, top; nil when it isn't laid out.
local function Edges(f, scale)
	local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
	if not (l and r and b and t) then return nil end
	local k = f:GetEffectiveScale() / scale
	return l * k, r * k, b * k, t * k
end

local POINTS = {   -- the strip's corner, the bank's, and which way the strip tucks into the bank's border
	below = { "TOPRIGHT", "BOTTOMRIGHT", 0, 1 },
	right = { "BOTTOMLEFT", "BOTTOMRIGHT", -1, 0 },
	left = { "BOTTOMRIGHT", "BOTTOMLEFT", 1, 0 },
	above = { "BOTTOMRIGHT", "TOPRIGHT", 0, -1 },
}
local SIDES = { daylight = { "below", "right", "left", "above" }, game = { "below", "left", "above" } }

-- The first side with room for w x h, clear of Daylight UI's bag window where one side is; nil for none.
local function Side(host, kind, w, h, seam)
	local scale = host:GetEffectiveScale()
	local l, r, b, t = Edges(host, scale)
	if not l then return nil end
	local k = UIParent:GetEffectiveScale() / scale
	local sw, sh = UIParent:GetWidth() * k, UIParent:GetHeight() * k
	local at = {
		below = { r - w, r, b - h + seam, b, b - h + seam >= 0 },
		right = { r, r + w, b, b + h, r + w - seam <= sw },
		left = { l - w, l, b, b + h, l - w + seam >= 0 },
		above = { r - w, r, t, t + h, t + h - seam <= sh },
	}
	local bags = API.GetFrame and API.GetFrame("bags")
	local bl, br, bb, bt
	if Visible(bags) then bl, br, bb, bt = Edges(bags, scale) end
	local first
	for _, side in ipairs(SIDES[kind]) do
		local p = at[side]
		if p[5] then
			first = first or side
			if not (bl and p[1] < br and p[2] > bl and p[3] < bt and p[4] > bb) then return side end
		end
	end
	return first
end

-- One layer up from the bank's, as the vendor strip is over its window (Shop.lua, "The layers of a strip").
local function Layer(s, host)
	local under = host:GetFrameStrata()
	local strata = ABOVE[under] or under
	local level = strata == under and host:GetFrameLevel() + 40 or 10
	if s.strata == strata and s.level == level then return end
	s.strata, s.level = strata, level
	if Shop and Shop.Stack then
		Shop.Stack(s, level, strata)
	else
		s:SetFrameStrata(strata)
		s:SetFrameLevel(level)
	end
end

-- The strip where the bank stands now, or out of sight with it.
function Look()
	local s = strip
	if not s then return end
	local host, kind
	if wanted then host, kind = Host() end
	if not host then
		s.fresh = false
		s:Hide()
		return
	end
	-- (Back on screen: never with the words of an earlier time.)
	if not s.fresh then return Draw() end
	if InCombatLockdown() then
		-- (Stays where it is; its height still follows its words.)
		if s:IsShown() then Lay(s, s.laidFor or host:GetWidth()) end
		return
	end
	local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
	s:SetScale(scale)
	s.laidFor = host:GetWidth()
	Lay(s, s.laidFor)
	-- (How far it tucks under the bank's border, so the two share one line: Shop.lua's Seam.)
	local seam = 0
	if Shop and Shop.Seam then
		local ok, v = pcall(Shop.Seam, host, kind)
		if ok then seam = Num(v) end
	end
	local side = Side(host, kind, s:GetWidth(), s:GetHeight(), seam)
	if not side then
		s:Hide()
		return
	end
	if s.host ~= host or s.side ~= side or s.seam ~= seam or s.scale ~= scale then
		s.host, s.side, s.seam, s.scale = host, side, seam, scale
		local p = POINTS[side]
		s:ClearAllPoints()
		s:SetPoint(p[1], host, p[2], p[3] * seam, p[4] * seam)
	end
	Layer(s, host)
	s:Show()
end

-- ---------------------------------------------------------------------------------------------
-- When it is drawn
-- ---------------------------------------------------------------------------------------------

local looking = false
local function LookSoon(after)
	if looking then return end
	looking = true
	C_Timer.After(after or 0, function()
		looking = false
		Look()
	end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then Draw() else LookSoon() end
end)
local EVENTS = { "GLOBAL_MOUSE_UP", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_ENABLED" }

local opening = 0
local function Opened()
	wanted = true
	for _, e in ipairs(EVENTS) do events:RegisterEvent(e) end
	opening = opening + 1
	local mine = opening
	for _, t in ipairs(BURST) do
		C_Timer.After(t, function()
			if wanted and opening == mine then
				if strip and strip:IsShown() then Look() else Draw() end
			end
		end)
	end
end

local function Closed()
	if wanted then
		wanted = false
		events:UnregisterAllEvents()
	end
	if strip then
		strip.fresh = false
		strip:Hide()
	end
	-- (A run the closing bank cut short has no strip left to say so: one chat line.)
	local r = Result()
	if r then
		seen = r
		if r.why == "bankClosed" then
			ns.Print(L["Stage Materials"] .. ": " .. ResultText(r))
		end
	end
end

function Draw()
	local state = State()
	if not state then return Closed() end
	if not wanted then Opened() end
	if not Host() then return Look() end
	strip = strip or New()
	Say(strip, state)
	Look()
	-- (A tooltip open on it says what is true now.)
	for _, f in ipairs({ strip, strip.main }) do
		if strip:IsShown() and GameTooltip:IsOwned(f) then ShowTip(f) end
	end
	-- (The bank may lay itself out after this: Daylight UI's grows and shrinks with what it holds.)
	LookSoon(SETTLE)
end

Stage.OnChange(function() Draw() end)
if ns.me and ns.me.On then
	ns.me.On("StyleChanged", function() if wanted then Draw() end end)
	ns.me.On("SettingChanged", function(_, path)
		if wanted and type(path) == "string" and path:find("scale", 1, true) then LookSoon() end
	end)
end
