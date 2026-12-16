-- geometry: real
-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- The Docked Pane's fold tab beside Daylight UI's REAL profession window (Craft/Window.lua: Build,
-- Craft.Pane / DockPanes through me.AttachCraftPane), as the player sees it. Owner, 2026-12-15, with a
-- screenshot of the pane docked right of that window: "the anchor nub looks bad again": a dark box all
-- rim, fat blocky bars, apart from the edge. It is drawn as Daylight UI draws its own fold tab
-- (DaylightUI_InfoPanel/Panel.lua:157-170, 905-920, 1000-1016; GloweyLib Host.FoldTab, MINOR 19):
--   * a thin border (half the look's, at least 3 px, never more), not the look's full 8 px;
--   * Daylight UI's chevron, 12 x 12, in its gray, the accent under the mouse; no bars;
--   * tucked under the border of the edge it hangs from (open: the pane's outer edge; folded: the
--     window's) by that border's whole width, the part that shows 14 wide and flush with the edge's
--     outer side, 14 below the top corner, under the edge; the chevron toward the window while open,
--     away while folded.
-- Fails on the old code (Pane.lua BuildTab: { noBevel = true } shell, three bars, a fixed 3 tuck).
local rotOf = {}
do
	-- (The stand-in has no texture rotation: kept here, as the client keeps it.)
	local probe = CreateFrame("Frame"):CreateTexture()
	local mt = getmetatable(probe)
	local index = mt.__index
	mt.__index = function(s, k)
		if k == "SetRotation" then return function(o, r) rotOf[o] = r end end
		if k == "GetRotation" then return function(o) return rotOf[o] or 0 end end
		return index(s, k)
	end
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
local function near(a, b, e) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (e or 0.01) end

-- Daylight UI's profession window, open, and the pane docked to it.
local Craft = D.Craft and D.Craft.Window
local win = Craft and (Craft.frame or Craft.Build(D:GetModule("Professions")))
check("Daylight UI's profession window is built", win ~= nil)
pcall(D.Win.Open, win)
Advance(0.5)
local Pane, S = ns.Pane, ns.state
S.mode = "dui"
Pane.Render()
Advance(0.5)
local pane = Pane.Root() and Pane.Root():GetParent()
local tab = Pane.Tab and Pane.Tab()
check("the pane hangs on Daylight UI's window", pane ~= nil and pane:GetParent() == win and Pane.HostWindow() == win)
check("its fold tab is shown", tab ~= nil and tab:IsShown())

local Style = D.Style
local general = Style.BorderPx(pane)
local mine = Style.BorderPx(tab)
local want = math.min(general, math.max(3, math.floor(general * 0.5 + 0.5)))
check("the tab wears Daylight UI's shell", Style.GetShell(tab) ~= nil)
check("its border is the thin one, as Daylight UI's own fold tab's", mine == want, ("%s px (the pane's %s)"):format(tostring(mine), tostring(general)))
check("not the look's full border (all rim on a 14 wide tab)", general <= 3 or mine < general, mine)
local icon = rawget(tab, "icon")
check("Daylight UI's chevron is on it", icon ~= nil and icon:GetTexture() == D.API.Media("ui-chevron.png"), icon and icon:GetTexture())
check("12 x 12, as Daylight UI's", icon and near(icon:GetWidth(), 12) and near(icon:GetHeight(), 12))
check("no bars", rawget(tab, "bars") == nil)
local function Color() if icon then return icon:GetVertexColor() end return 0, 0, 0 end
local r, g, b = Color()
check("in Daylight UI's tab gray", near(r, 0.55) and near(g, 0.55) and near(b, 0.58), ("%.2f %.2f %.2f"):format(r, g, b))

local function Px(frame, n) return n * 768 / select(2, GetPhysicalScreenSize()) / frame:GetEffectiveScale() end
local function check_flush(what, edge, open)
	local _, _, er, et = ScreenRect(edge)
	local tl, tb, tr, tt = ScreenRect(tab)
	local k = edge:GetEffectiveScale()
	local seam = Px(edge, Style.BorderPx(edge)) * k
	check(what .. ": the tab's outer side 14 past the edge (the part that shows)", near(tr - er, 14 * k), er and ("%.3f"):format(tr - er))
	check(what .. ": its inner side tucked under the edge's whole border, no gap, no more", near(er - tl, seam), er and ("%.3f vs %.3f"):format(er - tl, seam))
	check(what .. ": its top 14 below the edge's top corner", near(et - tt, 14 * k), et and ("%.3f"):format(et - tt))
	check(what .. ": 34 tall", near(tt - tb, 34 * k))
	check(what .. ": under the edge", tab:GetFrameLevel() < edge:GetFrameLevel() and tab:GetFrameStrata() == edge:GetFrameStrata(),
		("%s < %s"):format(tostring(tab:GetFrameLevel()), tostring(edge:GetFrameLevel())))
	local il, _, ir
	if icon then il, _, ir = ScreenRect(icon) end
	check(what .. ": the chevron in the middle of the part that shows", il ~= nil and near((il + ir) / 2, er + 7 * k), il and ("%.3f"):format((il + ir) / 2 - er))
	local rot = icon and rotOf[icon]
	if open then
		check(what .. ": the chevron points at the window (it folds in)", near(rot, -math.pi / 2), rot)
	else
		check(what .. ": the chevron points away (it comes out)", near(rot, math.pi / 2), rot)
	end
end
check_flush("open, on the pane's outer edge", pane, true)

tab:GetScript("OnEnter")(tab)
local ar, ag, ab = D.API.Accent()
r, g, b = Color()
check("under the mouse: the accent", near(r, ar) and near(g, ag) and near(b, ab))
tab:GetScript("OnLeave")(tab)
r = Color()
check("the mouse gone: the gray again", near(r, 0.55))

tab:Click()
Advance(1)
check("folded", Pane.Tab and Pane.Tab() == tab and DaylightRecipesDB.folded == true)
check_flush("folded, on the window's edge", win, false)
tab:Click()
Advance(1)
check_flush("open again", pane, true)

return table.concat(out, "\n") .. string.format("\n%s: %d checks, %d failed%s\nother errors: %d\n%s",
	#fails == 0 and "PASS" or "FAIL", checks, #fails, #fails > 0 and (" (" .. table.concat(fails, "; ") .. ")") or "", #ERRORS, table.concat(ERRORS, "\n--\n"))
