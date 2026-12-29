-- data: real
-- geometry: real
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- After a tour the player's own costs are their own: the sample (Modules/TourSample.lua) knows recipes a leatherworker at
-- skill 50 doesn't, and what can be made is not bought (Calc.MakeOrBuy). Found before 5.10.0 went out: Medium Leather stayed
-- "made", at the sample's price. And a price change in the middle of a tour reaches the player's costs after it.
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local Guide, Calc = ns.Guide, ns.Calc
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	if not ok then
		out[#out + 1] = "FAIL " .. tag .. (detail ~= nil and ("  [" .. tostring(detail):sub(1, 700) .. "]") or "")
		fails[#fails + 1] = tag
	end
end
D.Motion.On = function() return false end
local function Set(key, v) D:Set("DaylightRecipes", key, v) Advance(0.3) end

local LW, OPEN = { "Leatherworking", 165, 50, 75 }, nil
C_Spell.GetSpellName = function(id) return ns.RecipeNames[id] end
function GetProfessions() return 1 end
function GetProfessionInfo(i) if i == 1 then return LW[1], 134071, LW[3], LW[4], 1, 10, LW[2] end end
ProfessionsFrame = NewObj("Frame", "ProfessionsFrame", UIParent)
ProfessionsFrame:Hide()
Fire("ADDON_LOADED", "Blizzard_Professions")
local function Knows(id)
	local r = ns.Recipes[id]
	return OPEN ~= nil and r ~= nil and r[1] == LW[2] and r[2][1] <= LW[3] and not r[5]
end
C_TradeSkillUI.GetBaseProfessionInfo = function()
	if not OPEN then return { professionID = 0, professionName = "", skillLevel = 0, maxSkillLevel = 0 } end
	return { professionID = LW[2], professionName = LW[1], skillLevel = LW[3], maxSkillLevel = LW[4] }
end
C_TradeSkillUI.GetAllRecipeIDs = function()
	local t = {}
	for id in pairs(ns.Recipes) do if Knows(id) then t[#t + 1] = id end end
	table.sort(t)
	return t
end
C_TradeSkillUI.GetRecipeInfo = function(id)
	if not Knows(id) then return nil end
	return { recipeID = id, name = ns.RecipeNames[id], learned = true, relativeDifficulty = 1, canSkillUp = true, numSkillUps = 1,
		categoryID = ns.Recipes[id][6] or 0, disabled = false, favorite = false }
end
C_TradeSkillUI.GetCraftableCount = function() return 0 end
C_TradeSkillUI.IsTradeSkillLinked = function() return false end

-- (Medium Leather dear, Light Leather cheap: made is far cheaper than bought, for who can make it.)
local P = { [2319] = 5000, [2318] = 10, [4231] = 9000, [783] = 100, [4289] = 5, [4232] = 4000, [4233] = 9000 }
local PriceInfo = Calc.PriceInfo
Calc.PriceInfo = function(id, ...)
	if P[id] then return { price = P[id], basis = P[id], grade = "fresh", days = 9 } end
	return PriceInfo(id, ...)
end
local function Flat(v)
	if type(v) ~= "table" then return tostring(v) end
	local t = {}
	for k, x in pairs(v) do t[#t + 1] = tostring(k) .. "=" .. Flat(x) end
	table.sort(t)
	return "{" .. table.concat(t, ",") .. "}"
end
local function Costs()
	local t = {}
	for _, spell in ipairs({ 2166, 3761, 2167, 3763 }) do
		local c = Calc.Cost(spell)
		local rows = {}
		for _, row in ipairs(c.rows) do rows[#rows + 1] = row.itemID .. ":" .. tostring(row.kind) .. "=" .. tostring(row.total) end
		t[#t + 1] = spell .. " " .. tostring(c.total) .. " (" .. table.concat(rows, " ") .. ") worth " .. Flat(Calc.Worth(spell))
	end
	return table.concat(t, "; ")
end
local function Marks()
	local t = {}
	for item, line in pairs(ns.BagMarks and ns.BagMarks.Needs() or {}) do t[#t + 1] = item .. "=" .. line end
	table.sort(t)
	return table.concat(t, " ")
end
local function Tour(id, mid)
	check(id .. ": it starts", Guide.Run(id, false) == true)
	Advance(1.5)
	local n = 0
	for _ = 1, 30 do
		if not Guide.Running() then break end
		n = n + 1
		if mid and n == 2 then mid() end
		Guide.Next()
		Advance(1.2)
	end
	check(id .. ": it ran and ended", n > 2 and not Guide.Running(), n)
end

Set("window", "recipes")
Fire("SKILL_LINES_CHANGED")
OPEN = true
Fire("TRADE_SKILL_SHOW")
Advance(0.5)
for _, id in ipairs({ "window", "route" }) do
	Calc.Forget()
	local fresh, marks = Costs(), Marks()
	check(id .. ": Medium Leather is bought at first", fresh:find("2319:", 1, true) and not fresh:find("2319:make", 1, true), fresh)
	-- (Nothing kept as the tour starts: whatever is worked out in it must not stay either.)
	Calc.Forget()
	Tour(id)
	check(id .. ": the player's own costs after it", Costs() == fresh, Costs() .. "  WANT  " .. fresh)
	check(id .. ": the player's own bag marks after it", Marks() == marks, Marks() .. "  WANT  " .. marks)
	-- A price that changes with the tour up.
	local was = P[2319]
	Tour(id, function() P[2319] = 7000 Calc.Forget() end)
	local after = Costs()
	Calc.Forget()
	check(id .. ": a price changed during it is in the costs after it", after == Costs() and after ~= fresh, after .. "  WANT  " .. Costs())
	P[2319] = was
end

return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #ERRORS, tostring(ERRORS[1] or ""))
