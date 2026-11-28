-- A secure action under the mouse: one SecureActionButtonTemplate button of ours, laid over a page's
-- plain button while the mouse is on it, that carries what addon code may not do from a click of its
-- own (casting Disenchant on a bag item, using a recipe item to learn it). The page's button is a
-- plain one (Doc.lua's D:Buttons, spec.secure); its own click only says why nothing happened (in a
-- fight). Used by the Leveling Guide's Disenchant step and Learn Pattern (Pages.lua) and the
-- Disenchant page (Disenchant.lua).
-- The rules are the ones Craft.lua's Stop and WindowMenu.lua's PlaceCaster keep (their source is
-- quoted there): the secure button is UIParent's child, anchored to the screen alone at the plain
-- button's place, and placed, sized, given its action, shown and hidden out of a fight only. So
-- nothing of ours is ever its parent or anchor, and our windows stay free to move in a fight. It is
-- placed when the mouse comes onto the plain button (a page that scrolls or a window that moves
-- needs nothing to follow it), put away when the mouse leaves it, and put away as a fight starts
-- (PLAYER_REGEN_DISABLED, the last moment that is allowed).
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

-- The covered button's own look follows the mouse being on the secure button (which took the mouse
-- from it): its hover paint, and its tooltip.
local function Covered(b, on)
	if not (b and b.IsShown) then return end
	local fn = b:GetScript(on and "OnEnter" or "OnLeave")
	if fn then pcall(fn, b) end
	if on and b.secureTip then
		GameTooltip:SetOwner(over, "ANCHOR_TOP")
		pcall(b.secureTip, GameTooltip)
		GameTooltip:Show()
	elseif not on and GameTooltip:IsOwned(over) then
		GameTooltip:Hide()
	end
end

-- Away, out of a fight only (in one it stays as it is, and goes as the fight's end puts it away).
function SecureOver.Hide()
	if not over or InCombatLockdown() then return end
	local b = over.button
	over.button = nil
	for k in pairs(over.action or {}) do over:SetAttribute(k, nil) end
	over.action = nil
	if over:IsShown() then over:Hide() end
	if b then Covered(b, false) end
end

local function Make()
	if over or InCombatLockdown() then return over end
	over = CreateFrame("Button", "DaylightRecipesSecureAction", UIParent, "SecureActionButtonTemplate")
	-- (On the release, whatever the player's "cast on key down" setting: SecureActionButton_OnClick
	-- reads useOnKeyDown first, SecureTemplates.lua:802-811.)
	over:RegisterForClicks("AnyUp")
	over:SetAttribute("useOnKeyDown", false)
	over:Hide()
	over:SetScript("OnEnter", function(self) Covered(self.button, true) end)
	over:SetScript("OnLeave", function() SecureOver.Hide() end)
	-- (After the game's own click handler, which cast the spell or used the item: the page's own
	-- follow-up, such as drawing it again once the bag changes.)
	over:HookScript("PostClick", function(self, button)
		local b = self.button
		if b and b.secureAfter and button == "LeftButton" then pcall(b.secureAfter) end
	end)
	over:RegisterEvent("PLAYER_REGEN_DISABLED")
	over:SetScript("OnEvent", function(self)
		local b = self.button
		self.button = nil
		for k in pairs(self.action or {}) do self:SetAttribute(k, nil) end
		self.action = nil
		self:Hide()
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
	local left, bottom, w, h = b:GetLeft(), b:GetBottom(), b:GetWidth(), b:GetHeight()
	if not (left and bottom and w and h) or w < 4 or h < 4 then
		SecureOver.Hide()
		return false
	end
	if s.button and s.button ~= b then Covered(s.button, false) end
	for k in pairs(s.action or {}) do s:SetAttribute(k, nil) end
	local scale = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
	s:ClearAllPoints()
	s:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
	s:SetSize(w * scale, h * scale)
	-- (Over the button in its own layer, as the menu's caster is over its row.)
	s:SetFrameStrata(b:GetFrameStrata())
	s:SetFrameLevel(b:GetFrameLevel() + 5)
	for k, v in pairs(attrs) do s:SetAttribute(k, v) end
	s.action, s.button = attrs, b
	s:Show()
	return true
end

-- Whether the secure button is out over `b` now (for the tests, and a page drawn again under it).
function SecureOver.Over(b) return over ~= nil and over:IsShown() and over.button == b end

-- A plain button made a secure one's stand-in (D:Buttons' spec.secure): attrs() gives the action
-- now (nil: none, the button's own click stands), after() runs once the game has done it, tip(t)
-- fills its tooltip. The mouse coming onto it places the secure button; a controller's A asks
-- b.padSecure() (Window.lua's padKeys). Hooked once per button; a button drawn again for something
-- else (a pooled one) drops it: Arm(b, nil).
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
	end
	-- (Drawn again with the secure button over it: placed again with what the button does now, or
	-- put away when it does nothing secure any more.)
	if over and over.button == b and not InCombatLockdown() then
		local a
		if type(attrs) == "function" then
			local ok, v = pcall(attrs)
			a = ok and v or nil
		end
		SecureOver.Place(b, a)
	end
end
