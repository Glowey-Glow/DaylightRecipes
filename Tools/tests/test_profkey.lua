-- The Professions key (Key.lua) with our window picked: ours holds it, ahead of Daylight UI's own
-- override, also while Daylight UI's own profession window is on. Daylight UI's key closes only its
-- own window: with ours open it cast the first profession, so pressing the key on another
-- profession jumped back to the top one instead of closing (2026-11-28).
-- luacheck: globals GetBindingKey SetOverrideBindingClick ClearOverrideBindings DaylightUI
-- luacheck: globals CreateFrame InCombatLockdown
-- luacheck: read globals T C_Timer
-- Key.lua itself, loaded over this test's own ns.
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local ns = { ok = true, me = { On = function() end }, Window = { Toggle = function() end } }
-- (The key's button as the game makes it: its template, and the attributes set on it.)
local realCreate = CreateFrame
local FIGHT = false
InCombatLockdown = function() return FIGHT end
CreateFrame = function(kind, name, parent, template)
	local f = realCreate(kind, name, parent)
	if name == "DaylightRecipesProfessionKey" then
		f.template, f.attrs = template, {}
		f.SetAttribute = function(self, k, v)
			if FIGHT then error("SetAttribute on a secure button in a fight") end
			self.attrs[k] = v
		end
		f.GetAttribute = function(self, k) return self.attrs[k] end
		-- (What it listens to: the game's secure click runs on the press only for "AnyDown".)
		f.RegisterForClicks = function(self, ...) self.clicks = { ... } end
	end
	return f
end
assert(loadfile(ROOT .. "/Key.lua"))("DaylightRecipes", ns)
local bound = {}
GetBindingKey = function(name) if name == "TOGGLEPROFESSIONBOOK" then return "K" end end
SetOverrideBindingClick = function(_, priority, key, button)
	bound[#bound + 1] = { priority = priority, key = key, button = button }
end
ClearOverrideBindings = function() bound = {} end
local realGet = ns.Get

T.case("our window picked, Daylight UI's own window on: the key is ours, first", function()
	DaylightUI = { craftOwnWindow = true }
	ns.Get = function(k) if k == "window" then return "recipes" end return realGet and realGet(k) end
	ns.Key.Apply()
	T.eq(#bound, 1, "one key bound")
	T.eq(bound[1] and bound[1].key, "K", "the Professions key")
	T.eq(bound[1] and bound[1].priority, true, "ahead of Daylight UI's own override")
	T.eq(bound[1] and bound[1].button, "DaylightRecipesProfessionKey", "our button, which toggles our window")
end)

T.case("another window picked: the key goes back", function()
	ns.Get = function(k) if k == "window" then return "default" end return realGet and realGet(k) end
	ns.Key.Apply()
	T.eq(#bound, 0, "nothing of ours bound")
end)

-- A press, as the game runs a secure button's click: PreClick, the button's own action (a spell
-- cast when "type" is "spell"), PostClick.
-- The action runs on the half the game picks (SecureActionButton_OnClick, Blizzard_FrameXML/
-- SecureTemplates.lua:808-811: clickAction = (down and useOnKeyDown) or (not down and not
-- useOnKeyDown)); a key's click comes as a down (isSecureMousePress false). down: which half.
local function Press(down)
	if down == nil then down = true end
	local b = _G.DaylightRecipesProfessionKey
	b.scripts.PreClick(b, "LeftButton", down)
	local onDown = b.attrs.useOnKeyDown == true
	local runs = (down and onDown) or (not down and not onDown)
	local cast = runs and b.attrs.type == "spell" and b.attrs.spell or nil
	b.scripts.PostClick(b, "LeftButton", down)
	return cast
end

T.case("the key's button is a secure one, acting on key down", function()
	local b = _G.DaylightRecipesProfessionKey
	T.ok(b ~= nil, "the key's button exists")
	T.eq(b and b.template, "SecureActionButtonTemplate", "a secure action button: it can cast a profession's spell")
	T.eq(b and b.attrs.useOnKeyDown, true, "on key down, as Daylight UI's own key")
	-- (SecureActionButton_OnClick, SecureTemplates.lua: with useOnKeyDown the action runs on the down
	-- half only. Registered for the up half as well, the release would cast again and close it.)
	T.eq(b and b.clicks and #b.clicks, 1, "registered for one kind of click")
	T.eq(b and b.clicks and b.clicks[1], "AnyDown", "the press only (AnyDown), never the release")
end)

T.case("the key's press closes our window when it's open", function()
	local toggled = 0
	local realToggle, realSpell = ns.Window.Toggle, ns.Window.KeySpell
	ns.Window.Toggle = function() toggled = toggled + 1 end
	ns.Window.KeySpell = function() return nil end   -- (open: nothing to cast)
	local cast = Press()
	T.eq(cast, nil, "nothing cast")
	T.eq(toggled, 1, "a press toggles our window (open: closes it)")
	ns.Window.Toggle, ns.Window.KeySpell = realToggle, realSpell
end)

-- 2026-12-08: the key always opened Fishing on a character whose last page was First Aid. It asked
-- the game by skill line (Window.Toggle: OpenTradeSkill(129)), which opens only the primary
-- professions; the game opened another trade skill. Now the press casts the profession's spell.
T.case("First Aid last: the press casts First Aid's spell, nothing is asked by line", function()
	local toggled = 0
	local realToggle, realSpell = ns.Window.Toggle, ns.Window.KeySpell
	ns.Window.Toggle = function() toggled = toggled + 1 end
	ns.Window.KeySpell = function() return 3273 end
	local cast = Press()
	T.eq(cast, 3273, "First Aid's spell is cast")
	T.eq(toggled, 0, "and /recipes' toggle (OpenTradeSkill by line) isn't run")
	local b = _G.DaylightRecipesProfessionKey
	T.eq(b.attrs.type, nil, "the button rests with no action after the press")
	T.eq(b.attrs.spell, nil, "and no spell")
	ns.Window.Toggle, ns.Window.KeySpell = realToggle, realSpell
end)

T.case("the game's rule: the spell is cast on the key's down half, not its release", function()
	local realToggle, realSpell = ns.Window.Toggle, ns.Window.KeySpell
	ns.Window.Toggle = function() end
	ns.Window.KeySpell = function() return 3273 end
	T.eq(Press(true), 3273, "the down half casts (useOnKeyDown)")
	T.eq(Press(false), nil, "a release would cast nothing (and is never registered: AnyDown)")
	ns.Window.Toggle, ns.Window.KeySpell = realToggle, realSpell
end)

T.case("in a fight: no attribute is touched, the press toggles", function()
	local toggled = 0
	local realToggle, realSpell = ns.Window.Toggle, ns.Window.KeySpell
	ns.Window.Toggle = function() toggled = toggled + 1 end
	ns.Window.KeySpell = function() return 3273 end
	FIGHT = true
	local cast = Press()
	FIGHT = false
	T.eq(cast, nil, "nothing cast in a fight")
	T.eq(toggled, 1, "the window toggles instead")
	ns.Window.Toggle, ns.Window.KeySpell = realToggle, realSpell
end)

ns.Get = realGet
DaylightUI = nil
CreateFrame = realCreate
return T.done()
