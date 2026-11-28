-- The Professions key (Key.lua) with our window picked: ours holds it, ahead of Daylight UI's own
-- override, also while Daylight UI's own profession window is on. Daylight UI's key closes only its
-- own window: with ours open it cast the first profession, so pressing the key on another
-- profession jumped back to the top one instead of closing (2026-11-28).
-- luacheck: globals GetBindingKey SetOverrideBindingClick ClearOverrideBindings DaylightUI
-- luacheck: read globals T C_Timer CreateFrame
-- Key.lua itself, loaded over this test's own ns.
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local ns = { ok = true, me = { On = function() end }, Window = { Toggle = function() end } }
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

T.case("the key's press closes our window when it's open", function()
	local toggled = 0
	local realToggle = ns.Window.Toggle
	ns.Window.Toggle = function() toggled = toggled + 1 end
	local b = _G.DaylightRecipesProfessionKey
	T.ok(b ~= nil, "the key's button exists")
	local click = b and b.scripts and b.scripts.OnClick or (b and b.GetScript and b:GetScript("OnClick"))
	T.ok(click ~= nil, "it has a click")
	if click then click(b) end
	T.eq(toggled, 1, "a press toggles our window (open: closes it)")
	ns.Window.Toggle = realToggle
end)

ns.Get = realGet
DaylightUI = nil
return T.done()
