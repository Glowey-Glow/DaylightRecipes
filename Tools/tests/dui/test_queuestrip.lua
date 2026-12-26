-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The crafting queue under Daylight UI's REAL profession window in dock mode (owner, 2026-12-15: "when
-- using the dock mode for Recipes there is no crafting queue system like we have for using the Recipes
-- window"). With the Docked Pane picked and something queued: a strip under the window's bottom right
-- corner (its right edge the window's, its top on the window's foot, never wider than it), "Queue (n)",
-- its list in the queue's order, Craft Next asking the game to craft the open profession's first
-- entry; a row removed by its Shift action; gone when the queue empties and when the window closes;
-- none with the Recipes window in use (its Queue tab is there).
local crafted = {}
C_TradeSkillUI.GetBaseProfessionInfo = function()
	return { professionID = 164, professionName = "Blacksmithing", skillLevel = 120, maxSkillLevel = 150 }
end
C_TradeSkillUI.GetCraftableCount = function(spell) return spell == 2660 and 5 or 1 end
-- (The game's Create makes only a learned recipe: Craft.Count asks GetRecipeInfo's learned.)
C_TradeSkillUI.GetRecipeInfo = function(spell) return { recipeID = spell, learned = true } end
C_TradeSkillUI.CraftRecipe = function(spell, n) crafted[#crafted + 1] = { spell, n } return true end
C_TradeSkillUI.IsTradeSkillLinked = function() return false end
C_TradeSkillUI.IsTradeSkillGuild = function() return false end
C_TradeSkillUI.IsNPCCrafting = function() return false end

Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	out[#out + 1] = (ok and "ok   " or "FAIL ") .. tag .. (detail and ("  [" .. tostring(detail) .. "]") or "")
	if not ok then fails[#fails + 1] = tag end
end
local Craft = D.Craft and D.Craft.Window
check("Daylight UI's profession window is built", Craft ~= nil and Craft.frame ~= nil)
D:Set("DaylightRecipes", "window", "pane")
Advance(0.5)
local Q = ns.Queue
Q.Clear()

REAL_GEOMETRY = true   -- (the stand-in lays frames out by their anchors: wow.lua Rect)
local function openWindow()
	D.Win.Open(Craft.frame)
	-- (Opened by hand here, with no recipe list read by Daylight UI: an empty one, as a list still loading.)
	D.Craft.List.data = D.Craft.List.data or {}
	-- (Where Daylight UI would put it: on the screen, so the stand-in can lay the strip out against it.)
	Craft.frame:ClearAllPoints()
	Craft.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
	Fire("TRADE_SKILL_SHOW")
	Craft.TellState()
	ns.ReadProfession()
	Advance(1)
end
local function strip() return _G.DaylightRecipesQueueStrip end
local function shown() local s = strip() return s ~= nil and s:IsVisible() == true end
local function rowsOf(doc)
	local p = doc.pools and doc.pools.row
	local list = {}
	for i = 1, p and p.used or 0 do list[#list + 1] = p.list[i] end
	return list
end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

openWindow()
local host = ns.Pane.HostWindow()
check("dock mode: our pane hangs on Daylight UI's window", host == Craft.frame)
check("nothing queued: no strip", not shown())

-- Two of the open profession's recipes and one of another, in that order.
ns.state.line = ns.state.line or 164
Q.Add(2660, 3)                                   -- (Rough Sharpening Stone)
Q.Add(2663, 2)                                   -- (Copper Bracers)
Q.Add(3275, 4, { route = { line = 129, from = 1, to = 40 } })   -- (Linen Bandage: First Aid)
Advance(1)
check("queued: the strip shows under the window", shown())
local s = strip()
if s then
	local hr, hb, hl = host:GetRight(), host:GetBottom(), host:GetLeft()
	local sr, st, sl = s:GetRight(), s:GetTop(), s:GetLeft()
	local k = s:GetEffectiveScale() / host:GetEffectiveScale()
	check("its right edge is the window's", sr and hr and math.abs(sr * k - hr) < 1.5, tostring(sr) .. " / " .. tostring(hr))
	check("its top on the window's foot (sharing its border at most)", st and hb and st * k <= hb + 8 and st * k >= hb - 0.5,
		tostring(st) .. " / " .. tostring(hb))
	check("never wider than the window", sl and hl and sl * k >= hl - 0.5, tostring(sl) .. " / " .. tostring(hl))
	check("it says how many are queued", plain(s.lead:GetText()) == "Queue (3)", plain(s.lead:GetText()))
	check("its main button is Craft Next", plain(s.main.text:GetText()):find("^Craft Next") ~= nil, plain(s.main.text:GetText()))
	-- The list, opened from List: the queue's order.
	s.listButton:Click()
	Advance(0.3)
	check("List opens its list", s.list:IsVisible())
	local rows = {}
	for _, r in ipairs(rowsOf(s.doc)) do
		if r:IsShown() and r.left then rows[#rows + 1] = plain(r.left:GetText()) end
	end
	check("rows in the queue's order", rows[1] and rows[1]:find(" x 3$") and rows[2] and rows[2]:find(" x 2$")
		and rows[3] and rows[3]:find(" x 4$"), table.concat(rows, " | "))
	check("and Clear All at its end", rows[4] == "Clear All", rows[4])
	-- Craft Next: the open profession's first entry, through the game's craft call.
	crafted = {}
	s.main:Click()
	check("Craft Next asks the game to craft the first entry", crafted[1] and crafted[1][1] == 2660 and crafted[1][2] == 3,
		crafted[1] and (crafted[1][1] .. " x " .. crafted[1][2]))
	Advance(3)
	-- A row's Shift action removes it.
	local before = Q.Count()
	local e = Q.List()[2]
	for _, r in ipairs(rowsOf(s.doc)) do
		if r:IsShown() and r.shift and r.left and plain(r.left:GetText()):find(" x 2$") then r.shift.run() break end
	end
	Advance(0.5)
	check("Shift-click removes the row's entry", Q.Count() == before - 1 and Q.Place(e) == nil)
end
-- The Recipes window in use: no strip (its Queue tab is there).
-- (Shut first: this stand-in's Daylight UI window has no recipe list to redraw as it steps aside.)
D.Win.Close(Craft.frame) Craft.TellShut()
D:Set("DaylightRecipes", "window", "recipes")
Advance(1)
Fire("TRADE_SKILL_SHOW")
D.Win.Open(Craft.frame)   -- (even with that window on screen)
if ns.Shop.Queue then ns.Shop.Queue() end
Advance(1)
check("with the Recipes window: no strip", Craft.frame:IsVisible() and not shown())
D.Win.Close(Craft.frame)
Advance(1)
D:Set("DaylightRecipes", "window", "pane")
Advance(1)
openWindow()
check("dock mode again: the strip is back", shown())
-- Closed with the window.
D.Win.Close(Craft.frame) Craft.TellShut()
Fire("TRADE_SKILL_CLOSE")
Advance(1)
check("gone with the window", not shown())
openWindow()
check("open again: back", shown())
Q.Clear()
Advance(1)
check("queue emptied: gone", not shown())

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 400) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #errs, table.concat(errs, "\n--\n"))
