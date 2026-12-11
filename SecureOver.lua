-- A secure action under the mouse: one SecureActionButtonTemplate button of ours, laid over a page's
-- plain button while the mouse is on it, that carries what addon code may not do from a click of its
-- own (casting Disenchant on a bag item). The page's button is a
-- plain one (Doc.lua's D:Buttons, spec.secure); its own click only says why nothing happened (in a
-- fight). Used by the Disenchant page (Disenchant.lua).
-- The rules are the ones Craft.lua's Stop and WindowMenu.lua's PlaceCaster keep (their source is
-- quoted there): out of a fight the secure button is the child of the plain button it covers
-- (2026-12-10: parented to UIParent it never got the mouse over the raised Recipes Window; Place),
-- placed, sized, given its action, shown and hidden out of a fight only, and back on UIParent when
-- put away and as a fight starts. So nothing of ours is its parent or anchor in a fight, and our
-- windows stay free to move there. It is
-- placed when the mouse comes onto the plain button, put away when the mouse leaves it, and put away
-- as a fight starts (PLAYER_REGEN_DISABLED, the last moment that is allowed). It never follows the
-- button it covers, so it is also put away whenever that button could move or go from under it: the
-- page scrolling or being drawn again (Doc.lua), its window or pane hiding, the button hiding. It is
-- only ever over the part of the button its page shows (its scroll frame's rect), and not at all
-- when most of the button is scrolled out of sight.
-- It takes the left button only ("LeftButtonUp", and its action as the left button's: "type1",
-- "spell1"...), and a press does nothing unless the mouse is on the covered button, shown, right
-- then: its PreClick reads the action again from the button (an item that moved: nothing) and
-- clears it otherwise (always out of a fight: it is never shown in one).
-- The game's source (wow-ui-source, branch "forever"): SECURE_ACTIONS.spell casts by ID
-- (CastSpellByID) and, for a spell that wants an item, the button's "target-bag" and "target-slot"
-- then pick the bag item (C_Container.UseContainerItem: Blizzard_FrameXML/SecureTemplates.lua:396-
-- 405, 760-783); SECURE_ACTIONS.item uses an item ("item:ID", SecureCmdUseItem: :418-439). Each
-- press is one cast: the game asks a hardware event for every one.
-- A controller: the window's A key carries the same action through Daylight UI's secure key
-- (Window.lua's padKeys ask a stop's padSecure()).
local _, ns = ...
if not ns.ok then return end

local SecureOver = {}
ns.SecureOver = SecureOver

local over

-- While the secure button is over a plain button `b`, b takes no clicks (its OnEnter, OnLeave and tooltip stay): a press there is
-- the secure button's whichever of the two the game puts on top, level with it at the top level
-- 10000 too (WindowMenu.lua's Shield, the game's own way: PlayerFrame.xml:196). W11
local shielded, shieldWas
local function Shield(b)
	if shielded == b then return end
	if shielded then pcall(shielded.SetMouseClickEnabled, shielded, shieldWas ~= false) end
	shielded, shieldWas = nil, nil
	-- (Off since 2026-12-10: in game the press over a covered control never reached the secure
	-- button: the owner's press notes, every press on a title bar chip with the chip's clicks off
	-- and the secure button shown over it, at a level above it, not the mouse's frame. With
	-- clicks off the press did nothing at all. The control takes its own press again, as before
	-- 2026-12-09 (eb7096a): its plain click opens what it can. Only a control turned off by an
	-- earlier build is given its clicks back, above.)
	local _ = b
end
SecureOver.Shielded = function() return shielded end

-- A secure action's attributes as the left button's own: { type = "spell", spell = 13262 } ->
-- { type1 = "spell", spell1 = 13262 } (SecureButton_GetModifiedAttribute reads "name" .. button
-- number before "name": SecureTemplates.lua). So a right click finds no action at all.
local KEEP = { useOnKeyDown = true }
local function Left(attrs)
	local out = {}
	for k, v in pairs(attrs) do
		if KEEP[k] or type(k) ~= "string" or k:find("%d$") then out[k] = v else out[k .. "1"] = v end
	end
	return out
end

local function Clear(s)
	for k in pairs(s.action or {}) do s:SetAttribute(k, nil) end
	s.action = nil
end

-- The part of `b` its page shows: its rect cut to every scroll frame it sits in (left, bottom,
-- right, top), or nil when none of it shows.
local function Shown(b)
	local l, bt, w, h = b:GetLeft(), b:GetBottom(), b:GetWidth(), b:GetHeight()
	if not (l and bt and w and h) then return nil end
	local r, t = l + w, bt + h
	local scale = b:GetEffectiveScale()
	local p = b.GetParent and b:GetParent()
	while p do
		if p.GetObjectType and p:GetObjectType() == "ScrollFrame" then
			local pl, pb, pw, ph = p:GetLeft(), p:GetBottom(), p:GetWidth(), p:GetHeight()
			if pl and pb and pw and ph then
				-- (Its rect in b's own units: the two may be scaled apart.)
				local k = p:GetEffectiveScale() / scale
				l, bt = math.max(l, pl * k), math.max(bt, pb * k)
				r, t = math.min(r, (pl + pw) * k), math.min(t, (pb + ph) * k)
			end
		end
		p = p.GetParent and p:GetParent() or nil
	end
	if r <= l or t <= bt then return nil end
	return l, bt, r, t
end

-- The covered button's own look follows the mouse being on the secure button (which took the mouse
-- from it): its hover paint, and its tooltip.
local function Covered(b, on)
	if not (b and b.IsShown) then return end
	local fn = b:GetScript(on and "OnEnter" or "OnLeave")
	if fn then pcall(fn, b) end
	if on and b.secureTip then
		GameTooltip:SetOwner(over, "ANCHOR_NONE")
		pcall(b.secureTip, GameTooltip)
		GameTooltip:Show()
		-- (Beside the covered button's window, never over it: Tips.Place, lined up with that button.)
		if ns.Tips and ns.Tips.Place then ns.Tips.Place(GameTooltip, over, { row = b }) end
	elseif not on and GameTooltip:IsOwned(over) then
		GameTooltip:Hide()
	end
end

-- Away, out of a fight only (in one it stays as it is, and goes as the fight's end puts it away).
-- (Back on UIParent a frame later, never at once: Hide runs from the OnHide of the button it
-- covers, its window or the title bar, while the game is still hiding that frame's children, and
-- changing a frame's children then is not something the files say the client allows. The owner's
-- game froze on 2026-12-10 (Errors/2026-12-10_19.45.55: ERROR #109, a client function walking itself
-- for 60 s, no Lua error) on a press that redrew the page under this button. A fight starting moves
-- it at once from its own event (not a hide), so it is never the window's child in combat.)
local parkDue = false
local function Park()
	parkDue = false
	if not over or InCombatLockdown() or over:IsShown() or over:GetParent() == UIParent then return end
	over:ClearAllPoints()
	over:SetParent(UIParent)
end
function SecureOver.Hide()
	if not over or InCombatLockdown() then return end
	local b = over.button
	over.button = nil
	Clear(over)
	if over:IsShown() then over:Hide() end
	if over:GetParent() ~= UIParent and not parkDue then
		parkDue = true
		C_Timer.After(0, Park)
	end
	Shield(nil)
	if b then Covered(b, false) end
end

-- Away when it's over a button inside `frame` (a page's scroll frame: one that scrolls, hides or
-- is drawn again).
function SecureOver.HideIn(frame)
	if not (over and over.button) or InCombatLockdown() then return end
	local p = over.button
	while p do
		if p == frame then
			SecureOver.Hide()
			return
		end
		p = p.GetParent and p:GetParent() or nil
	end
end

local function Make()
	if over or InCombatLockdown() then return over end
	over = CreateFrame("Button", "DaylightRecipesSecureAction", UIParent, "SecureActionButtonTemplate")
	-- (On the release, whatever the player's "cast on key down" setting: SecureActionButton_OnClick
	-- reads useOnKeyDown first, SecureTemplates.lua:802-811.)
	over:RegisterForClicks("LeftButtonUp")
	over:EnableMouse(true)
	over:SetAttribute("useOnKeyDown", false)
	over:Hide()
	over:SetScript("OnEnter", function(self) Covered(self.button, true) end)
	over:SetScript("OnLeave", function() SecureOver.Hide() end)
	-- (However it goes away, the button under it takes its own clicks again.)
	over:SetScript("OnHide", function() Shield(nil) end)
	-- (Before the game's own click handler: the action again, from the button it covers, while the
	-- mouse is on that button and it shows; else none, and away. Never in a fight: it isn't shown in
	-- one, and attributes can't change there.)
	over:SetScript("PreClick", function(self, button)
		if InCombatLockdown() then return end
		local b = self.button
		local a, under
		self.fallThrough = nil
		if button == "LeftButton" and b and b.IsVisible and b:IsVisible() and b.IsMouseOver and b:IsMouseOver()
			and type(b.padSecure) == "function" then
			under = true
			local ok, v = pcall(b.padSecure)
			a = ok and type(v) == "table" and Left(v) or nil
		end
		Clear(self)
		if not a then
			-- (The button under it has no secure action now (the swap button's FlipAttrs answering
			-- nil since the mouse came on): the click was taken here, so the button's own click runs
			-- after it, in the same click (PostClick). W7)
			if under then
				self.fallThrough = b
				return
			end
			SecureOver.Hide()
			return
		end
		for k, v in pairs(a) do self:SetAttribute(k, v) end
		self.action = a
	end)
	-- (After the game's own click handler, which cast the spell or used the item: the page's own
	-- follow-up, such as drawing it again once the bag changes.)
	over:HookScript("PostClick", function(self, button)
		local fall = self.fallThrough
		if fall then
			self.fallThrough = nil
			local fn = fall.GetScript and fall:GetScript("OnClick")
			if type(fn) == "function" then
				local ok, err = pcall(fn, fall, button)
				if not ok then geterrorhandler()(err) end
			end
			SecureOver.Hide()
			return
		end
		local b = self.button
		if b and b.secureAfter and button == "LeftButton" then pcall(b.secureAfter) end
	end)
	over:RegisterEvent("PLAYER_REGEN_DISABLED")
	-- (The fight over: back over the button the mouse still rests on, which gets no OnEnter of its
	-- own, so its next press does the secure action again: a page's Open button. W11)
	over:RegisterEvent("PLAYER_REGEN_ENABLED")
	over:SetScript("OnEvent", function(self, event)
		if event == "PLAYER_REGEN_ENABLED" then
			local b = self.afterFight
			self.afterFight = nil
			-- (Or the one the mouse came onto in the fight, when it could not be placed.)
			if not b then
				local foci = type(GetMouseFoci) == "function" and GetMouseFoci() or nil
				local f = type(foci) == "table" and foci[1] or nil
				if type(f) == "table" and type(f.padSecure) == "function" then b = f end
			end
			if b and type(b.padSecure) == "function" and b:IsVisible() and b:IsMouseOver() then
				local ok, a = pcall(b.padSecure)
				if ok and a then SecureOver.Place(b, a) end
			end
			return
		end
		local b = self.button
		self.button = nil
		self.afterFight = b
		Clear(self)
		self:Hide()
		-- (Off the window before the fight locks it: no protected child in combat.)
		self:ClearAllPoints()
		self:SetParent(UIParent)
		Shield(nil)
		if b then Covered(b, false) end
	end)
	return over
end

-- The secure button over the plain button `b` with `attrs` (a secure action's attributes: { type =
-- "spell", spell = 13262, ["target-bag"] = 0, ["target-slot"] = 3 }), or put away when attrs is nil.
-- Out of a fight only; true when it is placed.
function SecureOver.Place(b, attrs)
	if InCombatLockdown() then return false end
	if type(attrs) ~= "table" or not (b and b:IsVisible()) then
		SecureOver.Hide()
		return false
	end
	local s = Make()
	if not s then return false end
	local w, h = b:GetWidth(), b:GetHeight()
	if not (w and h) or w < 4 or h < 4 then
		SecureOver.Hide()
		return false
	end
	-- (Only over what its page shows of it; none when most of it is scrolled out of sight.)
	local left, bottom, right, top = Shown(b)
	if not left or (right - left) < w * 0.5 or (top - bottom) < h * 0.5 then
		SecureOver.Hide()
		return false
	end
	if s.button and s.button ~= b then Covered(s.button, false) end
	Clear(s)
	-- (A child of the button it covers, five levels over it, as Blizzard's own Forever windows hold
	-- their secure spell buttons: parented to UIParent the menu's secure button never got the mouse
	-- over a control of the raised Recipes Window (the owner's press notes, 2026-12-10; WindowMenu.lua
	-- PlaceCaster). Back on UIParent when put away and before a fight. Out of a fight only.)
	if s:GetParent() ~= b then s:SetParent(b) end
	s:ClearAllPoints()
	s:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", left - b:GetLeft(), bottom - b:GetBottom())
	s:SetSize(right - left, top - bottom)
	s:SetFrameStrata(b:GetFrameStrata())
	s:SetFrameLevel(math.min(b:GetFrameLevel() + 5, 10000))
	local a = Left(attrs)
	for k, v in pairs(a) do s:SetAttribute(k, v) end
	s.action, s.button = a, b
	s:Show()
	Shield(b)
	return true
end
-- Whether the secure button is out over `b` now (for the tests, and a page drawn again under it).
function SecureOver.Over(b) return over ~= nil and over:IsShown() and over.button == b end

-- The secure button itself (for the tests): nil until first placed.
function SecureOver.Frame() return over end

-- A plain button made a secure one's stand-in (D:Buttons' spec.secure): attrs() gives the action
-- now (nil: none, the button's own click stands), after() runs once the game has done it, tip(t)
-- fills its tooltip. The mouse coming onto it places the secure button; a controller's A asks
-- b.padSecure() (Window.lua's padKeys). Hooked once per button; a button drawn again for something
-- else (a pooled one) drops it: Arm(b, nil). The button hiding puts the secure button away.
function SecureOver.Arm(b, attrs, after, tip)
	if not b then return end
	b.padSecure = attrs
	b.secureAfter, b.secureTip = after, tip
	if attrs and not b.secureHooked then
		b.secureHooked = true
		b:HookScript("OnEnter", function(self)
			if type(self.padSecure) ~= "function" or InCombatLockdown() then return end
			local ok, a = pcall(self.padSecure)
			if ok and a then SecureOver.Place(self, a) end
		end)
		b:HookScript("OnHide", function(self)
			if over and over.button == self then SecureOver.Hide() end
		end)
		-- (The mouse left it and is not on the secure button either: one the game put under it,
		-- level with it, never had the mouse, and would stay behind over that spot.)
		b:HookScript("OnLeave", function(self)
			if over and over.button == self and over:IsShown() and not over:IsMouseOver() then SecureOver.Hide() end
		end)
	end
	-- (Drawn again: a draw puts the secure button away (Doc.lua's D:Begin), so with the mouse resting
	-- on the button drawn there now, placed again with what it does now; put away when it does
	-- nothing secure any more.)
	if InCombatLockdown() then return end
	if over and over.button == b and type(attrs) ~= "function" then
		SecureOver.Hide()
	elseif type(attrs) == "function" and b.IsMouseOver and b:IsVisible() and b:IsMouseOver() then
		local ok, v = pcall(attrs)
		SecureOver.Place(b, ok and v or nil)
	end
end
