-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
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

check("the owner's setup: Daylight UI's own profession window on", D:Get("Professions", "enabled") == true)
check("the Recipes window picked", ns.Get("window") == "recipes")
check("its key is Recipes'", keyGoesTo() == "DaylightRecipesProfessionKey", keyGoesTo())
-- (Daylight UI's window on: the game's waits under its holder, closed.)
check("Daylight UI parks the closed game window", PF:GetParent() ~= UIParent)

-- The owner's first step: a profession open in the Recipes window, swapped to the game's. The game's
-- window opened under Daylight UI's holder and laid out there: its fit-to-text Create button came out
-- hundreds of times too wide (Follow.lua:114). Swapped, it must come back at its label's width.
local create = CreateFrame("Button", nil, PF)
create.FitToText = function() end
create.GetTextWidth = function() return 80 end
create.fitTextWidthPadding = 40
PF:Show()
create:SetWidth(120000)   -- (as measured under the 0.001 holder)
Fire("TRADE_SKILL_SHOW")
Advance(0.5)
check("a profession open: held out of sight for the Recipes window", PF:GetParent() ~= UIParent)
ns.Swap.Flip()
Advance(0.5)
check("swapped with it open: the game's window on the screen", PF:GetParent() == UIParent and PF:IsVisible())
check("its Create button at its label's width, not stretched", create:GetWidth() == 120, create:GetWidth())
check("Daylight UI's window not opened over it", not duiOpen())
PF:Hide()
Fire("TRADE_SKILL_CLOSE")
Advance(0.5)
ns.Swap.Flip()
Advance(0.5)
check("back to the Recipes window", ns.Get("window") == "recipes")

for round = 1, 3 do
	local tag = " (round " .. round .. ")"
	ns.Swap.Flip()
	Advance(0.5)
	check("swapped to the game's window" .. tag, ns.Get("window") == "game")
	check("the Professions key is the game's alone" .. tag, keyGoesTo() == "game", keyGoesTo())
	check("the game's window back on the screen itself" .. tag, PF:GetParent() == UIParent)
	shownUnder = {}
	pressKey()
	Fire("TRADE_SKILL_SHOW")
	Advance(0.5)
	check("the key opens the game's window" .. tag, PF:IsShown())
	local first = shownUnder[1]
	check("laid out on the screen at its real scale as it shows" .. tag,
		first ~= nil and first.parent == UIParent and math.abs(first.scale - UIParent:GetEffectiveScale()) < 1e-6,
		first and first.scale)
	check("and nothing else: Daylight UI's window shut" .. tag, not duiOpen())
	check("nor the Recipes window" .. tag, not (ns.Window and ns.Window.Shown and ns.Window.Shown()))
	check("still on the screen a moment later" .. tag, PF:GetParent() == UIParent and PF:IsVisible())
	pressKey()
	Fire("TRADE_SKILL_CLOSE")
	Advance(0.5)
	check("pressed again, it closes" .. tag, not PF:IsShown())
	check("closed, left on the screen (not parked again)" .. tag, PF:GetParent() == UIParent)
	ns.Swap.Flip()
	Advance(0.5)
	check("swapped back to the Recipes window" .. tag, ns.Get("window") == "recipes")
	check("the key is Recipes' again" .. tag, keyGoesTo() == "DaylightRecipesProfessionKey", keyGoesTo())
	if ns.Window and ns.Window.Shown and ns.Window.Shown() then ns.Window.Toggle() Advance(0.5) end
end

out[#out + 1] = ("%s: %d checks, %d failed"):format(#fails == 0 and "PASS" or "FAIL", checks, #fails)
out[#out + 1] = "other errors: " .. #ERRORS
for _, e in ipairs(ERRORS) do out[#out + 1] = "  " .. tostring(e) end
return table.concat(out, "\n")
