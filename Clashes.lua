-- Glowey's Recipes: what other addons may do the same, for GloweyLib's Clash.lua (the "Overlaps With
-- Other Addons" window and its login note).
--   DaylightMogul        the profession window: ours ("recipes") or its window with our pane
--                        ("pane"), the Profession Window choice (RecipesGuide.lua's GiveBack sets
--                        the same).
-- Our frames other addons must not move: the window and the docked pane.

local ADDON, ns = ...
if not ns.ok or type(ns.Clash) ~= "table" then return end

local L = ns.L
local Clash = ns.Clash
local Settings = ns.Settings.New(ADDON)

-- (Professionally Lost is part of Glowey's Recipes since 5.1.0: Retire.lua offers to turn it off;
-- nothing of it overlaps.)
Clash.Declare(ADDON, {
	id = "window", label = L["Profession Window"], page = "recipes",
	rivals = { { addon = "DaylightMogul", name = "DaylightMogul" } },
	status = function() return ns.Get("window") == "recipes" and "ours" or "theirs" end,
	use = function(side) Settings.Set("window", side == "ours" and "recipes" or "pane") end,
	frames = { "DaylightRecipesWindow", "DaylightRecipesPane" },
	slash = { "DAYLIGHTRECIPES" },
	bindings = { "CLICK DaylightRecipesEnchantNext:LeftButton" },
})
