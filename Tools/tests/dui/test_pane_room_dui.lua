-- mods: AuctionHouse
-- geometry: real
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The Docked Pane and Daylight UI's REAL Auction House window (owner, 2026-12-15, screenshot: the
-- profession window at the left, the pane unfolded on its right edge, the Auction House laid flush
-- beside the profession window by Daylight UI's window room, under the pane: "windows don't adjust
-- when the docker is popped out"). Daylight UI's room measures the profession window without its
-- panes (Windows/Room.lua:28-38), so the pane must make room itself: out, it covers no window; with
-- no room it stays folded to its tab (GloweyLib Dock.Covered / Dock.Watch, MINOR 4; Pane.Room), as
-- Glowey's Gear's window folds beside the Auction House. The owner's saved state: the pane folded
-- (DaylightRecipesDB.folded), 300 wide. Fails on the old code (nothing made room: they overlap).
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
local function rect(f)
	local l, b, r, t = ScreenRect(f)
	return l and { l = l, b = b, r = r, t = t } or nil
end
local function str(x) return x and ("%.0f,%.0f,%.0f,%.0f"):format(x.l, x.b, x.r, x.t) or "nil" end
local function hits(a, b) return a and b and math.min(a.r, b.r) - math.max(a.l, b.l) > 0.5 and math.min(a.t, b.t) - math.max(a.b, b.b) > 0.5 end
-- What of the pane the player sees: nothing while it is folded out of sight (1 wide, faded out).
local function seen(pane)
	if not pane:IsVisible() or (pane:GetAlpha() or 1) < 0.05 or pane:GetWidth() <= 2 then return nil end
	return rect(pane)
end

DaylightRecipesDB.folded = true
-- Daylight UI's profession window, open at the screen's left.
local Craft = D.Craft.Window
local win = Craft.frame or Craft.Build(D:GetModule("Professions"))
pcall(D.Win.Open, win)
Advance(1)
-- (At the screen's left, as in the screenshot.)
win:ClearAllPoints()
win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -100)
local Pane, S = ns.Pane, ns.state
S.mode = "dui"
Pane.Render()
Advance(1)
local pane = Pane.Root() and Pane.Root():GetParent()
local tab = Pane.Tab()
check("the pane hangs on Daylight UI's profession window, folded (the owner's state)", pane and pane:GetParent() == win and seen(pane) == nil)

-- The Auction House opens: Daylight UI's room lays it beside the profession window.
local mod = D:GetModule("AuctionHouse")
local Main = mod.ns.Window
local ah = Main.frame or Main.Build(mod)
C_AuctionHouse = C_AuctionHouse or {}
pcall(Main.Open)
-- (Its spot in the screenshot: flush beside the profession window, the room's gap away, which is
-- where Daylight UI's room leaves it: it measures the profession window without the pane.)
local function AtOwnersSpot()
	Advance(2)
	win:ClearAllPoints()
	win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -100)
	local w = rect(win)
	ah:ClearAllPoints()
	ah:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", w.r + 8, w.t)
end
AtOwnersSpot()
Fire("AUCTION_HOUSE_SHOW")
Advance(2)
local wr, ar = rect(win), rect(ah)
out[#out + 1] = "profession window " .. str(wr) .. ", Auction House " .. str(ar)
-- (Where the pane would stand out: 6 right of the window, 300 wide.)
local k = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
local would = wr and { l = wr.r + 6 * k, r = wr.r + 6 * k + 300 * k, t = wr.t, b = wr.b }
check("the owner's layout: the Auction House where the pane comes out", ah:IsVisible() and hits(would, ar), str(would))

-- The player unfolds the pane with its tab (the nub's real click).
tab:Click()
Advance(1.5)
local pr = seen(pane)
check("unfolded beside the Auction House: the pane covers no part of it", not hits(pr, ar), str(pr) .. " vs " .. str(ar))
check("it stays folded to its tab for want of room", pr == nil and Pane.Blocked() == true)
check("the player's own choice is kept: open", DaylightRecipesDB.folded ~= true)
check("its tab is still there, on the profession window's edge", tab:IsVisible())
-- (Its tooltip says why a press doesn't open it, release triage 2026-12-15.)
do
	local lines, keep = {}, GameTooltip.AddLine
	local setText = GameTooltip.SetText
	GameTooltip.AddLine = function(t, x, ...) lines[#lines + 1] = x return keep(t, x, ...) end
	GameTooltip.SetText = function(t, x, ...) lines[#lines + 1] = x return setText(t, x, ...) end
	tab:GetScript("OnEnter")(tab)
	tab:GetScript("OnLeave")(tab)
	GameTooltip.AddLine, GameTooltip.SetText = keep, setText
	local all = table.concat(lines, " | ")
	check("blocked: the tab's tooltip says it opens when there is room",
		all:find("Opens when there is room beside the window.", 1, true) ~= nil, all)
end

-- The Auction House closes: there is room again, the pane comes out.
pcall(Main.Close)
Fire("AUCTION_HOUSE_CLOSED")
Advance(2)
pr = seen(pane)
check("the Auction House gone: the pane comes out", pr ~= nil and Pane.Blocked() == false, str(pr))
check("at its full width", pr and math.abs((pr.r - pr.l) - 300 * k) < 1, pr and (pr.r - pr.l))

-- Open first, then the Auction House: the pane folds as it comes.
pcall(Main.Open)
AtOwnersSpot()
Fire("AUCTION_HOUSE_SHOW")
Advance(2)
ar = rect(ah)
pr = seen(pane)
check("the Auction House opening beside the open pane: the pane folds, no overlap", ah:IsVisible() and not hits(pr, ar), str(pr) .. " vs " .. str(ar))

return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #ERRORS, table.concat(ERRORS, "\n--\n"))
