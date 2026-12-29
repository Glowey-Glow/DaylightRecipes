-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- geometry: real
-- The Shop Strip Tour with no vendor, trainer or Auction House open and no profession: every card lights
-- a sample made by the real strip code, showing what the card says; the sample can do nothing and leaves
-- nothing behind; a real strip is lit instead where it shows the same, and never covered.
-- (test_simshop_alone.lua runs this same file without Daylight UI.)
local D = rawget(_G, "DaylightUI")
Login()
Advance(3)
for _ = 1, 2 do
	if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
	Advance(0.5)
end
local ns = NSOF.DaylightRecipes
local Guide, Shop, L = ns.Guide, ns.Shop, ns.L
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
local NAMES = { [2320] = "Coarse Thread", [2604] = "Red Dye", [2880] = "Weak Flux", [2589] = "Linen Cloth",
	[2840] = "Copper Bar", [2592] = "Wool Cloth" }
C_Item.GetItemNameByID = function(id) return NAMES[id] end

-- What the sample must never reach: every call that buys, learns, searches or crafts, chat and addon messages.
local reached = {}
local function Spy(where, name)
	where[name] = function() reached[#reached + 1] = name end
end
for _, n in ipairs({ "BuyMerchantItem", "BuyTrainerService" }) do Spy(_G, n) end
C_AuctionHouse = C_AuctionHouse or {}
for _, n in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SearchForItemKeys", "PlaceBid", "StartCommoditiesPurchase",
	"ConfirmCommoditiesPurchase" }) do Spy(C_AuctionHouse, n) end
C_ChatInfo = C_ChatInfo or {}
Spy(C_ChatInfo, "SendAddonMessage")
Spy(ns, "Print")
local globals = {}
for _, n in ipairs({ "BuyMerchantItem", "GetMerchantNumItems", "GetNumTrainerServices", "GetTrainerServiceInfo",
	"StaticPopup_Show", "GetItemInfo", "GetMoney" }) do globals[n] = _G[n] end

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
-- (All that is saved, but the guide's own "this tour was taken".)
local SAVED = { "DaylightRecipesDB", "DaylightRecipesCharDB", "DaylightUIDB", "DaylightRecipesSettings" }
local function Picture()
	local p = {}
	for _, n in ipairs(SAVED) do p[n] = Copy(rawget(_G, n)) end
	if type(p.DaylightRecipesDB) == "table" and p.DaylightRecipesDB.guide then p.DaylightRecipesDB.guide.tours = nil end
	return p
end

local function Regions()
	local steps, c = Guide.Tour("shop").steps, Guide._Card()
	for _, s in ipairs(steps) do
		if plain(s.title) == plain(c.title:GetText()) then
			local got = s.part()
			if got and got.GetObjectType then got = { got } end
			return got or {}, s
		end
	end
	return {}
end
local function Rect(f)
	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local l, b = f:GetLeft(), f:GetBottom()
	if not l or not b then return nil end
	return { l = l * k, b = b * k, r = (l + f:GetWidth()) * k, t = (b + f:GetHeight()) * k }
end
local function Union(list)
	local u
	for _, f in ipairs(list) do
		local r = f:IsVisible() and Rect(f)
		if r then
			u = u and { l = math.min(u.l, r.l), b = math.min(u.b, r.b), r = math.max(u.r, r.r), t = math.max(u.t, r.t) } or r
		end
	end
	return u
end
local function Meets(a, b) return a.l < b.r - 0.5 and a.r > b.l + 0.5 and a.b < b.t - 0.5 and a.t > b.b + 0.5 end
-- Every text visible in the lit box (a row's or button's by its frame).
local function Texts(box)
	local got = {}
	local function walk(f)
		if not f:IsVisible() then return end
		local r = Rect(f)
		if r and r.l >= box.l - 1 and r.r <= box.r + 1 and r.b >= box.b - 1 and r.t <= box.t + 1 then
			-- (A button's own SetText: the stand-in keeps it on the button, not on its font string.)
			if f:IsObjectType("Button") and f.GetText and plain(f:GetText()) ~= "" then got[#got + 1] = plain(f:GetText()) end
			for _, g in ipairs({ f:GetRegions() }) do
				if g.GetText and g:IsShown() and plain(g:GetText()) ~= "" then got[#got + 1] = plain(g:GetText()) end
			end
		end
		for _, c in ipairs({ f:GetChildren() }) do walk(c) end
	end
	for _, f in ipairs({ UIParent:GetChildren() }) do
		if f:GetFrameStrata() ~= "FULLSCREEN_DIALOG" then walk(f) end
	end
	return "\n" .. table.concat(got, "\n") .. "\n"
end
local function Run()
	local ok = Guide.Run("shop", false)
	Advance(1.5)
	return ok
end
local function Next() Guide.Next() Advance(1.5) end
local function To(title)
	for _ = 1, 10 do
		if not Guide.Running() or plain(Guide._Card().title:GetText()) == L[title] then return end
		Next()
	end
end
local function SampleUp()
	for _, f in ipairs({ UIParent:GetChildren() }) do
		if f:IsVisible() and f.title and f.title.GetText and plain(f.title:GetText()):find("^Sample ") then return true end
	end
	return false
end

-- What each card must have in its light. (lacks: what must not be there.)
local WANT = {
	{ "The Strip", { "Sample Vendor", "For the tour only: nothing here is real.", "Sample · 3 Needed Here", "List", "Buy All Needed" } },
	{ "Buying and Learning", { "Sample · 3 Needed Here", "Buy All Needed", "Sample · 1 Recommended", "Learn All Recommended" } },
	{ "The List", { "Coarse Thread x 8", "Red Dye x 2", "Weak Flux x 4", "Linen Cloth x 40", "Search", "List", "Buys All 8" } },
	{ "Profession Tags", { "All", ns.Tips.LineName(197), ns.Tips.LineName(164) }, { "Coarse Thread x 8" } },
	{ "The Cheapest Place", { "2 More Are Cheaper on the Auction House", "2 More Are Cheaper at a Vendor", "Show" } },
	{ "Remove", { "Remove", "Coarse Thread x 8", "1 Removed From This List: Put It Back" }, { "Red Dye x 2" } },
	{ "Check Prices", { "Sample · 3 To Buy", "Check Prices", "AH Estimate, for All 20 · From the Lowest Price",
		"AH Estimate, for 7 of the 12 · No More for Sale" } },
	{ "Purchases", { "Sample · 2 Needed Here", "Red Dye x 2", "Copper Bar x 20" }, { "Coarse Thread x 8", "Linen Cloth x 40" } },
}

local function Press(f, n)
	if f:IsObjectType("Button") then
		for _, b in ipairs({ "LeftButton", "RightButton" }) do pcall(f.Click, f, b) end
		n = n + 1
	end
	for _, script in ipairs({ "OnEnter", "OnReceiveDrag", "OnDoubleClick", "OnMouseDown", "OnMouseUp", "OnLeave" }) do
		local fn = f:GetScript(script)
		if fn then pcall(fn, f, "LeftButton") end
	end
	if f.padMore and f.padMore(f) then reached[#reached + 1] = "padMore" end
	if f.padKeys then reached[#reached + 1] = "padKeys" end
	for _, c in ipairs({ f:GetChildren() }) do n = Press(c, n) end
	return n
end

local function Walk(name)
	local before = Picture()
	reached = {}
	check(name .. ": it starts", Run() == true)
	for _, w in ipairs(WANT) do
		local tag = name .. " / " .. w[1]
		check(tag .. ": is the card up", Guide.Running() and plain(Guide._Card().title:GetText()) == L[w[1]], plain(Guide._Card().title:GetText()))
		local regions = Regions()
		local box = Union(regions)
		check(tag .. ": something is lit", box ~= nil)
		if box then
			local said = Texts(box)
			for _, t in ipairs(w[2]) do check(tag .. ": shows " .. t, said:find("\n" .. t .. "\n", 1, true) ~= nil, said) end
			for _, t in ipairs(w[3] or {}) do check(tag .. ": not " .. t, said:find("\n" .. t .. "\n", 1, true) == nil) end
			check(tag .. ": on the screen", box.l >= 0 and box.b >= 0 and box.r <= UIParent:GetWidth() and box.t <= UIParent:GetHeight())
			check(tag .. ": the card is clear of it", not Meets(box, Rect(Guide._Card())))
			-- Every button and row of it pressed: nothing happens.
			local n = 0
			for _, f in ipairs(regions) do n = Press(f, n) end
			Advance(0.5)
			check(tag .. ": presses do nothing", #reached == 0, table.concat(reached, ","))
			check(tag .. ": it had buttons to press", n > 0 or w[1] == "x", n)
		end
		Next()
	end
	check(name .. ": it ends", not Guide.Running())
	check(name .. ": nothing of it is left", not SampleUp() and Shop.TourPart() == nil)
	check(name .. ": nothing is saved", Diff(before, Picture(), "saved") == nil, Diff(before, Picture(), "saved"))
	for n, f in pairs(globals) do check(name .. ": the game's own " .. n, _G[n] == f) end
end

local function Set(key, v)
	ns.Set(key, v)
	Advance(0.3)
end
DaylightRecipesDB.guide = DaylightRecipesDB.guide or {}
DaylightRecipesDB.guide.welcomed = true
-- (Login's own greeting first: it writes what news was seen.)
Advance(30)
local offered = Copy(DaylightRecipesDB.guide.offered)
Walk("away from everything")
check("the sample gives no tour toast", Diff(offered, DaylightRecipesDB.guide.offered, "offered") == nil)
Set("vendorStrip", false)
check("(Show Vendor Strip is off)", ns.Get("vendorStrip") == false)
Walk("Show Vendor Strip off")
Set("vendorStrip", true)

-- Skip, Escape and a fight.
for _, how in ipairs({ "skip", "escape", "fight" }) do
	Run()
	To("The List")
	check(how .. ": the sample is up", SampleUp())
	if how == "skip" then Guide.Skip()
	elseif how == "escape" then
		local c = Guide._Card()
		c:GetScript("OnKeyDown")(c, "ESCAPE")
	else
		COMBAT = true
		Fire("PLAYER_REGEN_DISABLED")
	end
	check(how .. ": the tour and its sample are gone at once", not Guide.Running() and not SampleUp())
	COMBAT = false
	Fire("PLAYER_REGEN_ENABLED")
	Advance(5)
	check(how .. ": and stay gone", not SampleUp())
end

-- A real vendor opens with the sample up: its strip is lit where it shows the same, and nothing covers it.
local shelf = { { 2320, 10 } }
C_MerchantFrame.GetItemInfo = function(i) local s = shelf[i] return s and { price = s[2], stackCount = 1, numAvailable = -1, isPurchasable = true } end
GetMerchantItemID = function(i) return shelf[i] and shelf[i][1] end
GetMerchantItemMaxStack = function() return 20 end
GetMoney = function() return 100000 end
local win = CreateFrame("Frame", "MerchantFrame", UIParent)
win:SetSize(336, 444)
win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
win:Hide()
local realList = Shop.List
Shop.List = function() return { { itemID = 2320, buy = 5, need = 5, by = { [197] = 5 }, src = "vendor", lines = {} } }, {}, {}, {}, {} end
local function Open() GetMerchantNumItems = function() return #shelf end win:Show() Fire("MERCHANT_SHOW") Advance(2) end
local function Shut() win:Hide() GetMerchantNumItems = function() return 0 end Fire("MERCHANT_CLOSED") Advance(2) end
Run()
check("before the vendor: the sample", SampleUp())
Open()
local real = Shop.TourPart()
check("the vendor's strip is up", real ~= nil and real:IsVisible())
if real then
	check("The Strip: the real one is lit, no sample", not SampleUp() and Regions()[1] == real)
	for _, w in ipairs(WANT) do
		if not Guide.Running() then break end
		local tag = "at a vendor / " .. w[1]
		local box = Union(Regions())
		check(tag .. ": something is lit", box ~= nil)
		if SampleUp() and box then
			check(tag .. ": clear of the strip", not Meets(box, Rect(real)))
			check(tag .. ": clear of the window", not Meets(box, Rect(real.host)))
			check(tag .. ": the strip's own list too", not (real.list:IsVisible() and Meets(box, Rect(real.list))))
		end
		if w[1] == "Check Prices" then check(tag .. ": the Auction House's sample, not the vendor's strip", SampleUp() and Regions()[1] ~= real) end
		check(tag .. ": the strip is still there", real:IsVisible())
		if w[1] == "Remove" then
			Shut()
			check("the vendor closed mid-tour: the sample stays, nothing raised", SampleUp() and Union(Regions()) ~= nil)
			Open()
		end
		Next()
	end
	check("at a vendor: it ends clean", not Guide.Running() and not SampleUp() and real:IsVisible())
end
Shut()
Shop.List = realList
check("nothing was bought all along", #reached == 0, table.concat(reached, ","))

local errs = {} for i = 1, #ERRORS do errs[#errs + 1] = ERRORS[i]:sub(1, 600) end
return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #errs, table.concat(errs, "\n--\n"))
