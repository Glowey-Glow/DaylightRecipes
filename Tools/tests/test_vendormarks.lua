-- The recipe badge on the game's own vendor window (Learn.lua): painted on what the window's own
-- scripts and events say (its OnShow, OnEvent, the page buttons' and tabs' PostClick, the mouse
-- wheel), never by hooking the game's functions (MerchantFrame_UpdateMerchantInfo was hooked by
-- name before 2026-12-08; the guard flags a hooksecurefunc on the game's globals). The badge shows
-- on the first page's recipe, follows the page turn, hides on the Buyback tab.
-- luacheck: globals GAME NS MerchantFrame MerchantPrevPageButton MerchantNextPageButton MerchantFrameTab1
-- luacheck: globals MerchantFrameTab2 MerchantPageTurnIndicatorLeft MerchantPageTurnIndicatorRight
-- luacheck: globals MERCHANT_ITEMS_PER_PAGE InCombatLockdown
-- luacheck: read globals T Fire NewObj ADDON_ROOT
-- luacheck: globals GAME CreateFrame
local ns = NS

-- Learn.lua loaded over the mocks' plugin: one recipe (Tailoring 197, learned at 50), taught by
-- items 7001 (slot 1) and 7012 (slot 12, page 2); this character has Tailoring at 300.
local SPELL = 99001
ns.Recipes = { [SPELL] = { 197, { 50, 60, 70, 80 }, {}, nil, 99002 } }
ns.Tips.Teaches = function(id) return (id == 7001 or id == 7012) and SPELL or nil end
ns.Store.Char = function() return { name = "Aria", prof = { [197] = { skill = 300 } }, known = {} } end
ns.Store.Alts = function() return {} end
ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
GAME.settings.vendorMarks = true
assert(loadfile(ADDON_ROOT .. "/Learn.lua"))("DaylightRecipes", ns)
local Learn = ns.Learn

-- The game's window: ten item buttons, page buttons, tabs, the controller's page turns.
MERCHANT_ITEMS_PER_PAGE = 10
MerchantFrame = NewObj("Frame", "MerchantFrame")
MerchantFrame.page, MerchantFrame.selectedTab = 1, 1
MerchantFrame.shown = false
local buttons = {}
for i = 1, 10 do
	local b = NewObj("Button", "MerchantItem" .. i .. "ItemButton", MerchantFrame)
	_G["MerchantItem" .. i .. "ItemButton"] = b
	buttons[i] = b
end
MerchantPrevPageButton = NewObj("Button", "MerchantPrevPageButton", MerchantFrame)
MerchantNextPageButton = NewObj("Button", "MerchantNextPageButton", MerchantFrame)
MerchantPageTurnIndicatorLeft = NewObj("Button", "MerchantPageTurnIndicatorLeft", MerchantFrame)
MerchantPageTurnIndicatorRight = NewObj("Button", "MerchantPageTurnIndicatorRight", MerchantFrame)
MerchantFrameTab1 = NewObj("Button", "MerchantFrameTab1", MerchantFrame)
MerchantFrameTab2 = NewObj("Button", "MerchantFrameTab2", MerchantFrame)

local function shelf()
	local s = {}
	for i = 1, 14 do s[i] = { id = 7000 + i, price = 100 } end
	return s
end
-- The badge on button i: shown, and on that button.
local function badgeOn(i)
	for _, child in ipairs(MerchantFrame.children or {}) do
		if child.shown and child.points and child.points[1] and child.points[1][2] == buttons[i] then return true end
	end
	return false
end
local function anyBadge()
	for _, child in ipairs(MerchantFrame.children or {}) do
		if child.shown and child.fill then return true end
	end
	return false
end
-- (The mocks keep a frame's children only when asked: their CreateFrame passes the parent.)
local realCreate = CreateFrame
CreateFrame = function(kind, name, parent)
	local f = realCreate(kind, name, parent)
	if parent == MerchantFrame then
		MerchantFrame.children = MerchantFrame.children or {}
		MerchantFrame.children[#MerchantFrame.children + 1] = f
	end
	return f
end

T.case("the window's own scripts are hooked, no game function is", function()
	T.eq(Learn.Badge(7001), "now", "item 7001 teaches a recipe learnable now")
	T.vendor(shelf())
	T.ok(MerchantFrame.scripts.OnShow ~= nil and MerchantFrame.scripts.OnEvent ~= nil
		and MerchantFrame.scripts.OnMouseWheel ~= nil, "the window's OnShow, OnEvent and OnMouseWheel heard")
	for _, name in ipairs({ "MerchantPrevPageButton", "MerchantNextPageButton", "MerchantPageTurnIndicatorLeft",
		"MerchantPageTurnIndicatorRight", "MerchantFrameTab1", "MerchantFrameTab2" }) do
		T.ok(_G[name].scripts.PostClick ~= nil, name .. ": PostClick heard")
	end
	-- (Read as text too: no hooksecurefunc on a game function, nor one kept under another name.)
	local f = assert(io.open(ADDON_ROOT .. "/Learn.lua", "rb"))
	local src = f:read("*a")
	f:close()
	T.ok(not src:find('hooksecurefunc%(%s*"Merchant'), "Learn.lua hooks no MerchantFrame_ function")
	f = assert(io.open(ADDON_ROOT .. "/Shop.lua", "rb"))
	src = f:read("*a")
	f:close()
	T.ok(not src:find('=%s*rawget%(%s*_G%s*,%s*"hooksecurefunc"%s*%)'), "Shop.lua keeps no alias of hooksecurefunc")
end)

T.case("shown: the badge on the recipe; page 2: on its recipe there; Buyback: none", function()
	MerchantFrame:Show()
	T.ok(badgeOn(1), "page 1: the badge on slot 1 (item 7001)")
	T.ok(not badgeOn(2), "and not on slot 2")
	MerchantFrame.page = 2
	MerchantNextPageButton.scripts.PostClick(MerchantNextPageButton, "LeftButton")
	T.ok(badgeOn(2), "page 2: the badge on its slot 2 (item 7012)")
	T.ok(not badgeOn(1), "slot 1 (item 7011) has none")
	MerchantFrame.page = 1
	MerchantFrame.scripts.OnMouseWheel(MerchantFrame, 1)
	T.ok(badgeOn(1), "the wheel back to page 1: slot 1 again")
	MerchantFrame.selectedTab = 2
	MerchantFrameTab2.scripts.PostClick(MerchantFrameTab2, "LeftButton")
	T.ok(not anyBadge(), "the Buyback tab: no badge")
	MerchantFrame.selectedTab = 1
	MerchantFrameTab1.scripts.PostClick(MerchantFrameTab1, "LeftButton")
	T.ok(badgeOn(1), "the Merchant tab again: slot 1")
end)

T.case("MERCHANT_UPDATE: painted a moment later, after the window's own next-frame update", function()
	MerchantFrame.page = 2
	MerchantFrame.scripts.OnEvent(MerchantFrame, "MERCHANT_UPDATE")
	T.ok(badgeOn(1) and not badgeOn(2), "not at once")
	T.run(1)
	T.ok(badgeOn(2), "then on page 2's recipe")
	MerchantFrame.page = 1
	MerchantFrame.scripts.OnEvent(MerchantFrame, "BAG_UPDATE", 0)
	T.ok(badgeOn(1), "BAG_UPDATE: at once")
	T.leave()
	MerchantFrame:Hide()
	T.ok(not anyBadge(), "closed: no badge")
end)

T.case("an ignored camping craft's recipe: no mark", function()
	T.eq(Learn.Badge(7001), "now", "marked")
	rawset(ns, "Ignore", { Craft = function() return true end })
	T.eq(Learn.Badge(7001), nil, "ignored: no mark")
	rawset(ns, "Ignore", nil)
end)

CreateFrame = realCreate
return T.done()
