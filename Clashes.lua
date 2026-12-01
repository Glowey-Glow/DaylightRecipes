-- Glowey's Recipes: what other addons may do the same, for GloweyLib's Clash.lua (the "Overlaps With
-- Other Addons" window and its login note).
--   Professionally Lost  the jobs its first-load window hands over (ProfLost.lua's ROWS; "Light Up
--                        Its Step" is not one: it joins the two). Each is one of our switches
--                        (ProfLost.SETTING: on = Professionally Lost does it, ours steps aside);
--                        "Use Theirs" / "Use Ours" set it as that window and the Recipes page do,
--                        and nothing of Professionally Lost's is written (ProfLost.lua's rule).
--                        Its settings open through ProfLost.OpenSettings (its Panel:OpenSettings).
--   DaylightMogul        the profession window: ours ("recipes") or its window with our pane
--                        ("pane"), the Profession Window choice (RecipesGuide.lua's GiveBack sets
--                        the same).
-- Our frames other addons must not move: the window and the docked pane.

local ADDON, ns = ...
if not ns.ok or type(ns.Clash) ~= "table" then return end

local L = ns.L
local Clash = ns.Clash
local Settings = ns.Settings.New(ADDON)

local PL = ns.ProfLost
local SETTING = type(PL) == "table" and type(PL.SETTING) == "table" and PL.SETTING
	or { guide = "plGuide", buy = "plShop", trainer = "plTrainer", tooltip = "plTips", gather = "plGather" }
local function PLOptions()
	if PL and PL.CanOpenSettings and PL.CanOpenSettings() then PL.OpenSettings() end
end

local JOBS = {
	{ "guide", L["Leveling Guide"] },
	{ "buy", L["Buy Lists"] },
	{ "trainer", L["Trainer Panel"] },
	{ "tooltip", L["Guide Line in Item Tooltips"] },
	{ "gather", L["Gathering Loot and Farm In"] },
}
for _, job in ipairs(JOBS) do
	local key, setting = job[1], SETTING[job[1]]
	if setting then
		Clash.Declare(ADDON, {
			id = "pl." .. key, label = job[2], page = "recipes",
			rivals = { { addon = "ProfessionallyLost", name = "Professionally Lost", options = PLOptions } },
			status = function() return ns.Get(setting) == true and "theirs" or "ours" end,
			use = function(side) Settings.Set(setting, side == "theirs") end,
		})
	end
end

Clash.Declare(ADDON, {
	id = "window", label = L["Profession Window"], page = "recipes",
	rivals = { { addon = "DaylightMogul", name = "DaylightMogul" } },
	status = function() return ns.Get("window") == "recipes" and "ours" or "theirs" end,
	use = function(side) Settings.Set("window", side == "ours" and "recipes" or "pane") end,
	frames = { "DaylightRecipesWindow", "DaylightRecipesPane" },
	slash = { "DAYLIGHTRECIPES" },
	bindings = { "CLICK DaylightRecipesEnchantNext:LeftButton" },
})
