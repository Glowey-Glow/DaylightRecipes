-- The secure stand-in (SecureOver.lua) never acts on a button that has gone from under the mouse:
-- the review's stale-overlay probe (2026-11-27), where after a scroll, a hide or a redraw the
-- invisible secure button stayed where it was and a click there disenchanted the item armed before.
-- Here a real Doc.lua page draws the button; the secure button is put away when the page scrolls
-- (mouse wheel or a controller), is drawn again, hides, or the button itself hides; it takes the
-- left button only, its PreClick reads the action again from the covered button and refuses when
-- the mouse isn't on it, and it only covers what the page's scroll frame shows of the button.
-- luacheck: globals ADDON_ROOT InCombatLockdown CreateFrame wipe GameTooltip
-- luacheck: read globals T NS UIParent ALL
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local fight = false
GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end, IsOwned = function() return false end }
-- (The game's own helper Doc.lua uses.)
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
function InCombatLockdown() return fight end
-- (The game's secure button keeps its attributes and the buttons it takes: the mock's frames don't.)
local made = CreateFrame
function CreateFrame(kind, name, parent, template)
	local o = made(kind, name, parent, template)
	if template == "SecureActionButtonTemplate" then
		rawset(o, "attrs", {})
		rawset(o, "SetAttribute", function(self, k, v) self.attrs[k] = v end)
		rawset(o, "GetAttribute", function(self, k) return self.attrs[k] end)
		rawset(o, "RegisterForClicks", function(self, ...) self.clicks = { ... } end)
	end
	return o
end
-- Where the mouse is: on one frame or none (IsMouseOver is the game's rect test).
local mouseOn
local function Mouse(f) mouseOn = f end
local function Hoverable(f) rawset(f, "IsMouseOver", function(self) return mouseOn == self end) end

local ns = NS
load("SecureOver.lua", ns)
load("Doc.lua", ns)
local SO, Doc = ns.SecureOver, ns.Doc

-- A page in a window: its scroll frame shows 400..600 up the screen, 100..400 across.
local win = CreateFrame("Frame", nil, UIParent)
local d = Doc.New(win, { pad = 14, width = 300 })
d.scroll.left, d.scroll.bottom, d.scroll.w, d.scroll.h = 100, 400, 300, 200
local slot = 3
local function Draw()
	d:Begin()
	d:Buttons({ { text = "Disenchant", onClick = function() end,
		secure = function() return slot and { type = "spell", spell = 13262, ["target-bag"] = 0, ["target-slot"] = slot } or nil end } })
	d:Finish()
	local b = d.pools.button.list[1]
	Hoverable(b)
	b.left, b.bottom, b.w, b.h = 120, 500, 120, 24
	return b
end
local function Over() return SO.Frame() end

T.case("the probe: a scroll under the resting mouse puts the secure button away", function()
	local b = Draw()
	Mouse(b)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed over the Disenchant button")
	d.scroll.scripts.OnMouseWheel(d.scroll, -1)
	T.eq(SO.Over(b), false, "the wheel: away (it never follows the button)")
	T.eq(Over():IsShown(), false, "hidden")
	T.eq(Over().attrs.type1, nil, "and carries no action")
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "back on it: placed again")
	d.scroll.scripts.OnVerticalScroll(d.scroll, 48)
	T.eq(SO.Over(b), false, "a controller's scroll: away")
end)

T.case("a redraw, a hidden page or a hidden button puts it away", function()
	local b = Draw()
	Mouse(nil)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed")
	d:Begin()
	T.eq(SO.Over(b), false, "the page drawn again: away")
	b = Draw()
	Mouse(b)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed")
	-- (Drawn again with the mouse resting on the button: placed again, with what it does now.)
	slot = 5
	b = Draw()
	T.eq(SO.Over(b), true, "drawn again under the resting mouse: placed again")
	T.eq(Over().attrs["target-slot1"], 5, "with the slot it disenchants now")
	slot = 3
	d.scroll:Hide()
	T.eq(SO.Over(b), false, "the page's window or pane hid: away")
	d.scroll:Show()
	b = Draw()
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed")
	b:Hide()
	T.eq(SO.Over(b), false, "the button hid: away")
	b:Show()
	-- (Another page's redraw leaves it be.)
	local other = Doc.New(win, { pad = 14, width = 300 })
	b.scripts.OnEnter(b)
	other:Begin()
	T.eq(SO.Over(b), true, "another page drawn: still over this one")
	SO.Hide()
end)

T.case("left button only", function()
	local b = Draw()
	Mouse(b)
	b.scripts.OnEnter(b)
	local s = Over()
	T.eq(s.clicks and s.clicks[1], "LeftButtonUp", "it takes the left button's release only")
	T.eq(s.attrs.type, nil, "no action for any button")
	T.eq(s.attrs.type1, "spell", "the left button's: a spell")
	T.eq(s.attrs.spell1, 13262, "Disenchant")
	T.eq(s.attrs["target-bag1"], 0, "on its bag")
	T.eq(s.attrs["target-slot1"], 3, "and slot")
	T.eq(s.attrs.useOnKeyDown, false, "on the release")
	s.scripts.PreClick(s, "RightButton")
	local left = {}
	for k in pairs(s.attrs) do if k ~= "useOnKeyDown" then left[#left + 1] = k end end
	T.eq(#left, 0, "a right click: no action at all")
	SO.Hide()
end)

T.case("PreClick: only while the mouse is on the shown button, with its action now", function()
	local b = Draw()
	Mouse(b)
	b.scripts.OnEnter(b)
	local s = Over()
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, "spell", "on it: the cast stands")
	slot = nil
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, nil, "the slot holds something else now: nothing")
	s.scripts.PostClick(s, "LeftButton")
	T.eq(SO.Over(b), false, "and away once the click is done")
	slot = 3
	b.scripts.OnEnter(b)
	Mouse(nil)
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, nil, "the mouse isn't on the covered button: nothing cast")
	T.eq(SO.Over(b), false, "and away")
	Mouse(b)
	b.scripts.OnEnter(b)
	win:Hide()   -- (the mock fires no OnHide on the button inside: only its visibility goes)
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, nil, "the button not shown: nothing cast")
	win:Show()
end)

-- W7 (audit 2026-12-09): the swap button's secure action (Swap.lua's FlipAttrs) can answer nil
-- between the mouse coming on and the click. The secure button took the click, so the button's own
-- OnClick must run in the same click; with an action, only the secure one and its follow-up run.
T.case("no secure action at the click: the covered button's own click runs, once", function()
	local clicks, afters = 0, 0
	local give = true
	d:Begin()
	d:Buttons({ { text = "Swap", onClick = function() clicks = clicks + 1 end,
		secure = function() return give and { type = "spell", spell = 2259 } or nil end,
		after = function() afters = afters + 1 end } })
	d:Finish()
	local b = d.pools.button.list[1]
	Hoverable(b)
	b.left, b.bottom, b.w, b.h = 120, 500, 120, 24
	Mouse(b)
	b.scripts.OnEnter(b)
	local s = Over()
	T.eq(SO.Over(b), true, "placed over the button")
	give = false
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, nil, "no secure action carried")
	s.scripts.PostClick(s, "LeftButton")
	T.eq(clicks, 1, "the button's own click ran once")
	T.eq(afters, 0, "no secure follow-up")
	T.eq(SO.Over(b), false, "and the secure button is away")
	-- (With an action: the secure one, its follow-up, never the plain click too.)
	give = true
	b.scripts.OnEnter(b)
	s.scripts.PreClick(s, "LeftButton")
	T.eq(s.attrs.type1, "spell", "with an action: the cast")
	s.scripts.PostClick(s, "LeftButton")
	T.eq(clicks, 1, "the plain click did not run")
	T.eq(afters, 1, "the follow-up ran")
	SO.Hide()
end)

-- W11 (fix round 3): frame levels stop at 10000, and a Toplevel window raised there has every
-- button at 10000, the secure button level with it. The covered button takes no clicks while
-- covered (SetMouseClickEnabled(false), the game's PlayerFrame.xml:196 way), so the press is the
-- secure button's whichever is on top; never a stratum up (that covered windows opened later there).
T.case("the covered button keeps its clicks; at level 10000 the secure button stays in its stratum", function()
	local b = Draw()
	Mouse(b)
	b.scripts.OnEnter(b)
	local s = Over()
	T.eq(s:GetFrameStrata(), b:GetFrameStrata(), "an ordinary level: the button's own stratum")
	T.eq(s:GetFrameLevel(), b:GetFrameLevel() + 5, "five over it")
	-- (2026-12-10: the covered button keeps its clicks. In game the press never reached the secure
	-- button over it, and a button with its clicks off did nothing: the owner's press notes.)
	T.eq(b:IsMouseClickEnabled(), true, "the button under it keeps its own clicks while covered")
	SO.Hide()
	T.eq(b:IsMouseClickEnabled(), true, "away: its clicks still on")
	local was = b:GetFrameLevel()
	b:SetFrameLevel(9998)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed")
	T.eq(s:GetFrameStrata(), b:GetFrameStrata(), "at 9998: still its own stratum (no lift over other windows)")
	T.eq(s:GetFrameLevel(), 10000, "level 10000, never past it")
	T.eq(b:IsMouseClickEnabled(), true, "and the button keeps its clicks (its own click opens what it can)")
	-- A fight starts: away, and the button's own click is what's left.
	fight = true
	s.scripts.OnEvent(s, "PLAYER_REGEN_DISABLED")
	T.eq(b:IsMouseClickEnabled(), true, "a fight starts: the button still takes its clicks")
	fight = false
	s.scripts.OnEvent(s, "PLAYER_REGEN_ENABLED")
	SO.Hide()
	-- The mouse leaves the button and is not on the secure button either (one level under it never
	-- had the mouse): away, never left behind over the spot.
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "placed again")
	Mouse(nil)
	rawset(s, "IsMouseOver", function() return false end)
	b.scripts.OnLeave(b)
	T.eq(SO.Over(b), false, "the mouse left both: away")
	T.eq(b:IsMouseClickEnabled(), true, "and the button's clicks are back")
	rawset(s, "IsMouseOver", nil)
	b:SetFrameLevel(was)
end)
T.case("only over what the page shows of the button", function()
	local b = Draw()
	Mouse(b)
	b.bottom = 586   -- 10 of its 24 up past the page's top
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "most of it shows: placed")
	local s = Over()
	T.eq(s.h, 14, "only as tall as the part that shows")
	SO.Hide()
	b.bottom = 595   -- 19 of 24 out of sight
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "most of it scrolled out of sight: not placed")
	b.bottom = 380   -- 20 of 24 under the page's bottom
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "out at the bottom: not placed")
end)

T.case("never in a fight", function()
	local b = Draw()
	Mouse(b)
	fight = true
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "in a fight: never placed")
	fight = false
end)

return T.done()
