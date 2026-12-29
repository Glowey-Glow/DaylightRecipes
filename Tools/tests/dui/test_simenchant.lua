-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- geometry: real
-- The Enchanting Runs Tour with no Enchanting: a sample run is lit, with its item slot, count, Done and
-- Next; it can do nothing and leaves nothing behind; a real run on screen is lit instead.
-- (test_simenchant_alone.lua runs this same file without Daylight UI.)
local D = rawget(_G, "DaylightUI")
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local ns = NSOF.DaylightRecipes
local Guide = ns.Guide
local out, fails, checks = {}, {}, 0
local function check(tag, ok, detail)
	checks = checks + 1
	if not ok then
		out[#out + 1] = "FAIL " .. tag .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")
		fails[#fails + 1] = tag
	end
end
if D then D.Motion.On = function() return false end end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local arrived = false
C_Item.GetItemNameByID = function(id) return arrived and id == 1183 and "Elastic Wristguards" or nil end
C_Item.IsItemDataCachedByID = function(id) return id ~= 1183 or arrived end
C_Spell.GetSpellName = function(id) return id == 7457 and "Enchant Bracer - Minor Stamina" or "Spell" .. id end
local Craft = ns.Craft
local reached = {}
for _, n in ipairs({ "Make", "Continue", "Cancel", "SetAutoReplace", "KeepTarget", "DropTarget", "TakeFromCursor" }) do
	Craft[n] = function() reached[#reached + 1] = n end
end
ns.Print = function() reached[#reached + 1] = "Print" end
local function Copy(v, seen)
	if type(v) ~= "table" then return v end
	seen = seen or {}
	if seen[v] then return "(again)" end
	seen[v] = true
	local c = {}
	for k, x in pairs(v) do c[k] = Copy(x, seen) end
	return c
end
local function Diff(a, b, path)
	if type(a) ~= "table" or type(b) ~= "table" then return a ~= b and path or nil end
	for k, v in pairs(a) do local d = Diff(v, b[k], path .. "." .. tostring(k)) if d then return d end end
	for k in pairs(b) do if a[k] == nil then return path .. "." .. tostring(k) end end
end
local function Rect(f)
	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local l, b = f:GetLeft(), f:GetBottom()
	if not l or not b then return nil end
	return { l = l * k, b = b * k, r = (l + f:GetWidth()) * k, t = (b + f:GetHeight()) * k }
end

local function Meets(a, b) return a.l < b.r - 0.5 and a.r > b.l + 0.5 and a.b < b.t - 0.5 and a.t > b.b + 0.5 end
local function Lit() return Guide.Tour("enchant").steps[1].part() end
local function Texts(f, got)
	got = got or {}
	if not f:IsVisible() then return got end
	if f:IsObjectType("Button") and f.GetText and plain(f:GetText()) ~= "" then got[#got + 1] = plain(f:GetText()) end
	for _, g in ipairs({ f:GetRegions() }) do
		if g.GetText and g:IsShown() and plain(g:GetText()) ~= "" then got[#got + 1] = plain(g:GetText()) end
	end
	for _, c in ipairs({ f:GetChildren() }) do Texts(c, got) end
	return got
end
local function Press(f, n)
	if f:IsObjectType("Button") then
		for _, b in ipairs({ "LeftButton", "RightButton" }) do f:Click(b) end
		n = n + 1
	end
	local drop = f:GetScript("OnReceiveDrag")
	if drop then drop(f) end
	if f.padMore and f.padMore(f) then reached[#reached + 1] = "padMore" end
	for _, c in ipairs({ f:GetChildren() }) do n = Press(c, n) end
	return n
end
Advance(30)   -- (login's own greeting first)
local function Picture()
	local p = { Copy(DaylightRecipesDB), Copy(rawget(_G, "DaylightUIDB")), Copy(rawget(_G, "DaylightRecipesSettings")) }
	if p[1].guide then p[1].guide.tours = nil end
	return p
end
local before = Picture()
check("it starts", Guide.Run("enchant", false) == true)
Advance(1.5)
local s = Lit()
check("something is lit", s ~= nil and s:IsVisible() == true)
if s then
	local function Has(want)
		local got = Texts(s)
		for _, t in ipairs(want) do
			local yes = false
			for _, g in ipairs(got) do if g == t then yes = true end end
			check("it shows " .. t, yes, table.concat(got, " | "))
		end
	end
	Has({ "Sample Enchanting Run", "For the tour only: nothing here is real.", "Enchant Bracer - Minor Stamina", "2 of 5 Done",
		"Next (3 Left)", "Done", "Auto-Replace" })
	arrived = true
	Fire("GET_ITEM_INFO_RECEIVED", 1183, true)
	Advance(0.5)
	Has({ "Elastic Wristguards" })
	local r = Rect(s)
	check("on the screen", r and r.l >= 0 and r.b >= 0 and r.r <= UIParent:GetWidth() and r.t <= UIParent:GetHeight())
	check("the card is clear of it", r and not Meets(r, Rect(Guide._Card())))
	check("it has buttons", Press(s, 0) >= 4)
	check("presses do nothing", #reached == 0, table.concat(reached, ","))
end
Guide.Next()
Advance(1)
check("Done: the sample is gone", not Guide.Running() and s ~= nil and not s:IsVisible())
check("nothing is saved", Diff(before, Picture(), "saved") == nil, Diff(before, Picture(), "saved"))
for _, how in ipairs({ "close", "fight" }) do
	Guide.Run("enchant", false)
	Advance(1.5)
	check(how .. ": up again", s ~= nil and s:IsVisible())
	if how == "close" then Guide.Close() else COMBAT = true Fire("PLAYER_REGEN_DISABLED") end
	check(how .. ": gone at once", not Guide.Running() and s ~= nil and not s:IsVisible())
	COMBAT = false
	Fire("PLAYER_REGEN_ENABLED")
	Advance(2)
end
-- A run of the player's own, on screen in the docked pane: that is lit, and no sample.
local mine = CreateFrame("Frame", nil, UIParent)
mine:SetSize(300, 100)
mine:SetPoint("CENTER")
ns.Pane.EnchantPart = function() return mine end
Craft.Making = function() return { paused = true, done = 1, count = 4, spell = 7457 } end
Guide.Run("enchant", false)
Advance(1.5)
check("a real run: it is lit, no sample", Lit() == mine and s ~= nil and not s:IsVisible())
Guide.Close()

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 600) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #errs, table.concat(errs, "\n--\n"))
