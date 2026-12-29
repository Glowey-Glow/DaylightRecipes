-- geometry: real
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The window's and the Route tour's sample profession without Glowey's Recipes: Data (Modules/TourSample.lua): the names,
-- the queue and the craft bar are there all the same, nothing errors and nothing is saved.
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local D = DaylightUI
local ns = NSOF.DaylightRecipes
local Guide, L = ns.Guide, ns.L
local out, fails, checks = {}, 0, 0
local function check(tag, ok, detail)
	checks = checks + 1
	if not ok then
		fails = fails + 1
		out[#out + 1] = "FAIL " .. tag .. (detail ~= nil and ("  [" .. tostring(detail):sub(1, 400) .. "]") or "")
	end
end
D.Motion.On = function() return false end
C_Spell.GetSpellName = function(id) return "Recipe" .. id end
check("no data here", not ns.HasData())
local function Seen(f, t)
	t = t or {}
	if not f:IsVisible() then return "" end
	for _, r in ipairs(f.__regions) do if r.__kind == "FontString" and r:IsShown() then t[#t + 1] = tostring(r:GetText() or "") end end
	for _, k in ipairs(f.__kids) do Seen(k, t) end
	return table.concat(t, "\n")
end
local function Dump(t)
	local keys, got = {}, {}
	for k in pairs(t) do if k ~= "guide" and k ~= "at" and k ~= "bagsAt" then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for _, k in ipairs(keys) do got[#got + 1] = tostring(k) .. "=" .. (type(t[k]) == "table" and "{" .. Dump(t[k]) .. "}" or tostring(t[k])) end
	return table.concat(got, ";")
end
for _, blizzard in ipairs({ false, true }) do
	D:Set("DaylightRecipes", "window", "recipes")
	D:Set("DaylightRecipes", "blizzardLayout", blizzard)
	ns.Win.DB()
	ns.Store.Char()
	ns.Window.Toggle(true)
	Advance(1)
	ns.Window.Toggle(true)
	Advance(1)
	for _, id in ipairs({ "window", "route" }) do
		local saved = Dump(DaylightRecipesDB)
		check(id .. ": it starts", Guide.Run(id, false) == true)
		Advance(1.5)
		for _ = 1, 30 do
			if not Guide.Running() then break end
			local title = tostring(Guide._Card().title:GetText())
			local text = Seen(ns.Win.win)
			check(id .. " / " .. title .. ": no empty window", ns.Window.Shown() and not text:find("Open a profession from the title bar", 1, true), text)
			if id == "window" and title:find(L["Recipes"], 1, true) then check("recipes by name", text:find("Recipe2166", 1, true), text) end
			if id == "window" and title:find(L["Queue"], 1, true) then check("queue entries", text:find("Recipe2165", 1, true), text) end
			check(id .. " / " .. title .. ": nothing is saved", Dump(DaylightRecipesDB) == saved, Dump(DaylightRecipesDB))
			Guide.Next()
			Advance(1.2)
		end
		check(id .. ": it ends", not Guide.Running())
		check(id .. ": nothing is saved", Dump(DaylightRecipesDB) == saved, Dump(DaylightRecipesDB))
	end
end
local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 600) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	fails == 0 and "PASS" or "FAIL", checks, fails, #errs, table.concat(errs, "\n--\n"))
