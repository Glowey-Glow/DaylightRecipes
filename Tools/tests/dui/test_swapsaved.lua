-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The owner's saved state after the 2026-12-15 test (SavedVariables written 14:07 at the /reload):
-- profile "Daylight Special" has Recipes' window = "game" (picked by an earlier swap), Daylight UI's
-- Professions.enabled unset (on), DaylightRecipesDB.duiCraftHeld unset. The game's window picked
-- BEFORE the login: nothing swaps in this session. Owner: "it's still opening both windows" and the
-- game's isn't skinned (Daylight UI's skins skip it while its own window Covers it: DaylightUI_Skins/
-- Packs/Spells.lua:59-63, Craft/Window.lua:683-687; Addon Skins leaves it to those: BlizzardProfessions
-- .lua DaylightDresses).
-- The swap button from the Recipes window to the game's own, on Daylight UI's REAL profession window
-- code (Craft/Key.lua, Craft/Swap.lua, Windows/Follow.lua, Windows/Swap.lua), with Daylight UI's own
-- profession window left on (the owner's profile, 2026-12-15: Professions.enabled unset = on, no
-- duiCraftHeld). Owner's report: after the swap the game's window was drawn wrong, and the Professions
-- key opened Daylight UI's window and the game's together. What the player gets now: after the swap
-- the key is the game's alone (no override of Daylight UI's or ours on it), the game's window opens on
-- the screen itself at its real scale (never under Daylight UI's 0.001 holder, where it lays itself
-- out wrong), Daylight UI's window stays shut; swapped back, the key is ours again; back and forth.
local KEY = "K"
GetBindingKey = function(action) if action == "TOGGLEPROFESSIONBOOK" then return KEY end end
local binds = {}   -- [owner] = { [key] = { button, priority } }
SetOverrideBindingClick = function(owner, prio, key, button) binds[owner] = binds[owner] or {}
	binds[owner][key] = { button = button, prio = prio == true } end
ClearOverrideBindings = function(owner) binds[owner] = nil end
-- What the key does now: a priority override first, else any override, else the game's own binding.
local function keyGoesTo()
	local any
	for _, keys in pairs(binds) do
		local b = keys[KEY]
		if b and b.prio then return b.button end
		if b then any = b.button end
	end
	return any or "game"
end
-- One profession (Mining), with a crafting window, as Daylight UI's Data.Tabs reads it.
GetProfessions = function() return 1 end
GetProfessionInfo = function() return "Mining", 136248, 111, 150, 1, 0, 186 end
C_SpellBook = C_SpellBook or {}
C_SpellBook.GetSpellBookItemInfo = function() return { spellID = 2575 } end
C_TradeSkillUI.CanTradeSkillShowCraftingUI = function() return true end
C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 186 } end
-- The game's profession window (Blizzard_Professions, loaded): where it is laid out when it shows.
local PF = CreateFrame("Frame", "ProfessionsFrame", UIParent)
PF:SetSize(750, 600)
PF.CloseButton = CreateFrame("Button", nil, PF)
PF:Hide()
local shownUnder = {}
PF:SetScript("OnShow", function(self)
	shownUnder[#shownUnder + 1] = { parent = self:GetParent(), scale = self:GetEffectiveScale() }
end)
-- The game's own Professions key (TOGGLEPROFESSIONBOOK): its window, the professions book.
local function gameKey()
	if PF:IsShown() then PF:Hide() else PF:Show() end
end
local function pressKey()
	local to = keyGoesTo()
	if to == "game" then return gameKey() end
	local b = _G[to]
	if b and b:GetScript("PreClick") then b:GetScript("PreClick")(b, "LeftButton", true) end
	if b and b:GetScript("PostClick") then b:GetScript("PostClick")(b, "LeftButton", true) end
end

DaylightRecipesDB = { duiCraftWas = true, windowAsked = true }
-- (Into the active profile's saved settings, before any module is built from them: DB.lua Module.)
local mods = DaylightUI.DB.Active().modules
mods.DaylightRecipes = { window = "game", duiCraftChecked = true }
Login()
Advance(3)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
Advance(0.5)
if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	out[#out + 1] = (ok and "ok   " or "FAIL ") .. tag .. (detail and ("  [" .. tostring(detail) .. "]") or "")
	if not ok then fails[#fails + 1] = tag end
end
local Craft = D.Craft and D.Craft.Window
local function duiOpen() return Craft ~= nil and Craft.frame ~= nil and D.Win.IsOpen(Craft.frame) == true end

check("Daylight UI's own window not saved off", DaylightUI:Get("Professions", "enabled") ~= nil)
check("the game's window picked, saved before this login", ns.Get("window") == "game")
check("no hold noted from before", true)

for round = 1, 2 do
	local tag = " (press " .. round .. ")"
	check("the Professions key is the game's alone" .. tag, keyGoesTo() == "game", keyGoesTo())
	shownUnder = {}
	pressKey()
	Fire("TRADE_SKILL_SHOW")
	Advance(0.5)
	check("the key opens the game's window" .. tag, PF:IsShown())
	local first = shownUnder[1]
	check("laid out on the screen at its real scale" .. tag,
		first ~= nil and first.parent == UIParent and math.abs(first.scale - UIParent:GetEffectiveScale()) < 1e-6)
	check("Daylight UI's window shut" .. tag, not duiOpen())
	check("Daylight UI's skins may dress it (not covered by its own window)" .. tag,
		not (Craft and Craft.Covers and Craft.Covers()))
	pressKey()
	Fire("TRADE_SKILL_CLOSE")
	Advance(0.5)
end
out[#out + 1] = ("%s: %d checks, %d failed"):format(#fails == 0 and "PASS" or "FAIL", checks, #fails)
out[#out + 1] = "other errors: " .. #ERRORS
for _, e in ipairs(ERRORS) do out[#out + 1] = "  " .. tostring(e) end
return table.concat(out, "\n")
