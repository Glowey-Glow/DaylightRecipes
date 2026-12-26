-- The picker's cards and its own window, UI/StyleCards.lua: from CLAUDE_TEAM/STYLE_PICKER_PLAN.md with its Amendments 1 and 2; states, places
-- and sizes from Development/Design/style-picker/SPEC.md. C0 to C19 were written before the code, C20 and C21 with Amendment 2 after it.
--   C0       this test's own client (a failure there is the test's)
--   C1       what the file reads and leaves running
--   C2-C6    the twelve samples: drawn, out of the mouse's way, their colors, the items' names, an unknown one
--   C7-C9    picked, Current, dimmed, off; the mouse over a card and a fade still on its way; a click
--   C10-C14  filled again, long texts, rows and headings, the real pages' heights, nothing to fill
--   C15-C19  our own window: how it is made, its pages, its presses, a controller, a library without a part
--   C20-C21  an item's name on two lines, whole or not at all; page 1 filled again with its other first card
--   C22-C26  names the client doesn't have yet: asked for through ns.Items, once each, and one redraw; a hidden page; a failed load
-- Real: UI/StyleCards.lua alone. The test's own: the client, ns.L, ns.API, ns.Host and ns.Pad; any other key of ns raises. What the picker
-- tells the cards: test_styles.lua.
-- Not here: how it looks, the fonts' real widths (a letter is half as wide here as its font is high), Daylight UI's own code, frame levels,
-- a controller in the game.
-- "FAULT": a one-line break the case catches.
-- luacheck: no global
local ADDON = "DaylightRecipes"
local CHUNK = assert(loadfile(ADDON_ROOT .. "/UI/StyleCards.lua"))
local max, min, abs = math.max, math.min, math.abs
local function Nothing() end
local function Names(text)
	local out = {}
	for name in text:gmatch("%S+") do out[name] = true end
	return out
end

-- ---- a client that knows where things are --------------------------------------------------------------------------
-- (mocks.lua's widgets answer every name and are nowhere.) A widget here has the client's own methods and no others, any other name is nil
-- as in the game: Blizzard_APIDocumentationGenerated, Simple*APIDocumentation.lua, 1.60.1.71542.
local EVERY = [[
AdjustPointsOffset ClearAllPoints ClearParentKey ClearPoint ClearPointsOffset ClearScripts CreateAnimationGroup EnableMouse EnableMouseMotion
EnableMouseWheel GetAnimationGroups GetBottom GetCenter GetDebugName GetHeight GetLeft GetName GetNumPoints GetObjectType GetParent
GetParentKey GetPoint GetPointByName GetRect GetRight GetScaledRect GetScript GetSize GetTop GetWidth HasScript Hide HookScript Intersects
IsCollapsed IsDragging IsForbidden IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled
IsObjectType IsProtected IsRectValid IsShown IsVisible SetAllPoints SetCollapsesLayout SetHeight SetMouseClickEnabled SetMouseMotionEnabled
SetParent SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateMouseClicks SetPropagateMouseMotion
SetRoundLayoutToNearestPixel SetScript SetShown SetSize SetWidth Show StopAnimating
]]
local FRAME = [[
CreateFontString CreateLine CreateMaskTexture CreateTexture DisableDrawLayer DoesClipChildren EnableDrawLayer EnableKeyboard GetAlpha
GetAttribute GetBoundsRect GetChildren GetClampRectInsets GetEffectiveAlpha GetEffectiveScale GetFrameLevel GetFrameStrata
GetHighestFrameLevel GetHitRectInsets GetID GetNumChildren GetNumRegions GetRaisedFrameLevel GetRegions GetScale IsClampedToScreen
IsEventRegistered IsIgnoringParentAlpha IsIgnoringParentScale IsKeyboardEnabled IsMovable IsResizable IsToplevel IsUserPlaced
IsUsingParentLevel LockHighlight Lower Raise RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent SetAlpha
SetAlphaFromBoolean SetAttribute SetClampRectInsets SetClampedToScreen SetClipsChildren SetDontSavePosition SetDrawLayerEnabled
SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetFrameLevel SetFrameStrata SetHighlightLocked SetHitRectInsets
SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale SetMovable SetPropagateKeyboardInput SetResizable SetResizeBounds SetScale
SetToplevel SetUserPlaced SetUsingParentLevel StartMoving StartSizing StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent
]]
local BUTTON = [[
ClearDisabledTexture ClearHighlightTexture ClearNormalTexture ClearPushedTexture Click Disable Enable GetButtonState GetDisabledTexture
GetFontString GetHighlightTexture GetMotionScriptsWhileDisabled GetNormalTexture GetPushedTexture GetText GetTextHeight GetTextWidth IsEnabled
RegisterForClicks RegisterForMouse SetButtonState SetDisabledAtlas SetDisabledFontObject SetDisabledTexture SetEnabled SetFontString
SetFormattedText SetHighlightAtlas SetHighlightFontObject SetHighlightTexture SetMotionScriptsWhileDisabled SetNormalAtlas SetNormalFontObject
SetNormalTexture SetPushedAtlas SetPushedTextOffset SetPushedTexture SetText
]]
local BAR = [[
GetMinMaxValues GetOrientation GetStatusBarTexture GetValue SetColorFill SetFillStyle SetMinMaxValues SetOrientation SetReverseFill
SetStatusBarColor SetStatusBarTexture SetValue
]]
local DRAWN = [[
GetAlpha GetDrawLayer GetEffectiveScale GetScale GetVertexColor IsIgnoringParentAlpha IsIgnoringParentScale IsObjectLoaded SetAlpha
SetAlphaFromBoolean SetDrawLayer SetIgnoreParentAlpha SetIgnoreParentScale SetScale SetVertexColor SetVertexColorFromBoolean
]]
local PICTURE = [[
AddMaskTexture ClearTextureSlice ClearVertexOffsets GetAtlas GetBlendMode GetDesaturation GetHorizTile GetMaskTexture GetNumMaskTextures
GetRotation GetTexCoord GetTexelSnappingBias GetTexture GetTextureFileID GetTextureFilePath GetVertTile GetVertexOffset IsDesaturated
IsSnappingToPixelGrid RemoveMaskTexture ResetTexCoord SetAtlas SetBlendMode SetBlockingLoadsRequested SetColorTexture SetDesaturated
SetDesaturation SetGradient SetHorizTile SetMask SetRotation SetSnapToPixelGrid SetSpriteSheetCell SetTexCoord SetTexelSnappingBias SetTexture
SetTextureSliceMargins SetTextureSliceMode SetVertTile SetVertexOffset
]]
local LINE = [[
GetEndPoint GetStartPoint GetThickness SetEndPoint SetHitRectThickness SetStartPoint SetThickness
]]
local WRITING = [[
CanNonSpaceWrap CanWordWrap ClearText GetFont GetFontHeight GetFontObject GetJustifyH GetJustifyV GetLineHeight GetMaxLines GetNumLines
GetShadowColor GetShadowOffset GetSpacing GetStringHeight GetStringWidth GetText GetTextColor GetTextScale GetUnboundedStringWidth
GetUnboundedStringWidthForText GetWrappedWidth IsTruncated SetAlphaGradient SetFixedColor SetFont SetFontHeight SetFontObject SetFormattedText
SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxLines SetNonSpaceWrap SetRotation SetShadowColor SetShadowOffset SetSmoothScaling SetSpacing
SetText SetTextColor SetTextHeight SetTextScale SetTextToFit SetWordWrap
]]
local KNOWN = {
	Frame = Names(EVERY .. FRAME),
	Button = Names(EVERY .. FRAME .. BUTTON),
	StatusBar = Names(EVERY .. FRAME .. BAR),
	Texture = Names(EVERY .. DRAWN .. PICTURE),
	MaskTexture = Names(EVERY .. DRAWN .. PICTURE),
	Line = Names(EVERY .. DRAWN .. PICTURE .. LINE),
	FontString = Names(EVERY .. DRAWN .. WRITING),
}
local FRAMES = Names("Frame Button StatusBar")
-- (A press isn't a script of a plain frame: the client raises.)
local SCRIPTS = Names([[OnLoad OnShow OnHide OnEnter OnLeave OnMouseDown OnMouseUp OnMouseWheel OnEvent OnUpdate OnSizeChanged OnDragStart
	OnDragStop OnReceiveDrag OnKeyDown OnKeyUp OnChar OnEnable OnDisable OnAttributeChanged OnGamePadButtonDown OnGamePadButtonUp
	OnGamePadStick]])
local PRESSES = Names("OnClick OnDoubleClick PreClick PostClick")

local S = {}                                     -- a widget -> what is known of it: apart, so no field the file sets on one is in the way
local MADE, BAD, PLACES, BUSY = {}, {}, {}, {}   -- every widget; what the contract rules out, as it happens; where each is; asked for now
local DO = {}                                    -- what a method does here. Any other of the client's does nothing.
local MT = { __index = function(o, name)
	local e = S[o]
	return e and KNOWN[e.kind][name] and (DO[name] or Nothing) or nil
end }
local function Bad(what) BAD[#BAD + 1] = what end
local function Moved() if next(PLACES) then PLACES = {} end end

local function Join(o, parent)
	S[o].parent = parent
	if parent then table.insert(FRAMES[S[o].kind] and S[parent].kids or S[parent].regs, o) end
end
local function New(kind, parent, layer)
	local o = setmetatable({}, MT)
	S[o] = { kind = kind, layer = layer or "ARTWORK", shown = true, enabled = true, mouse = kind == "Button", alpha = 1, scale = 1, w = 0, h = 0,
		justify = "CENTER", justifyV = "MIDDLE", points = {}, kids = {}, regs = {}, scripts = {}, clicks = { LeftButtonUp = true },
		low = 0, high = 1, value = 0 }
	Join(o, parent)
	MADE[#MADE + 1] = o
	return o
end
local function Client()     -- (a new one: the widgets of the last are gone)
	S, MADE, BAD, PLACES, BUSY = {}, {}, {}, {}, {}
	UIParent = New("Frame")
	S[UIParent].fixed = { 0, 0, 1920, 1080 }     -- (left, bottom, right, top)
end

-- ---- how large a text is: a letter Px / 2 wide, a row 2 over its font (SPEC.md part 2 counts 14 for a row of `small`) ----
local function M(text) return "\1" .. text .. "\2" end     -- (a text from ns.L comes marked: one written past it is seen)
local function Words(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "oo"):gsub("|A.-|a", "oo"):gsub("[\1\2]", ""))
end
local function Letters(text) return #(text:gsub("[\128-\191]", "")) end
local function Px(e) return (e.px or 12) * (e.textScale or 1) end
local function Natural(e)
	local n = 0
	for line in (Words(e.text) .. "\n"):gmatch("(.-)\n") do n = max(n, Letters(line)) end
	return n * Px(e) / 2
end
-- Its rows at a width (nil: no end to them). all: past the most it may have too.
local function Rows(e, width, all)
	local text = Words(e.text)
	if text == "" then return 0 end
	local rows, room = 0, width and width > 0 and e.wrap ~= false and width / (Px(e) / 2) + 0.01 or nil
	for line in (text .. "\n"):gmatch("(.-)\n") do
		rows = rows + 1
		local at = 0
		for word in line:gmatch("%S+") do
			local n = Letters(word)
			if room and at > 0 and at + 1 + n > room then rows, at = rows + 1, 0 end
			at = at > 0 and at + 1 + n or n
			while room and room >= 1 and at > room do rows, at = rows + 1, at - math.floor(room) end
		end
	end
	if not all and (e.most or 0) > 0 then rows = min(rows, e.most) end
	return rows
end
local function Deep(e, rows) return rows * (Px(e) + 2) + max(0, rows - 1) * (e.spacing or 0) end

-- ---- where everything is: left, bottom, right, top on the screen, nil for what has no place ----
local X = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local Y = { BOTTOMLEFT = 0, BOTTOM = 0, BOTTOMRIGHT = 0, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, TOPLEFT = 1, TOP = 1, TOPRIGHT = 1 }
local Rect
local function Scale(o)
	local s = 1
	while o do
		local e = S[o]
		s = s * e.scale
		o = not e.noScale and e.parent or nil
	end
	return s
end
local function Ends(at, size)
	local lo, hi = at[0], at[1]
	if lo and hi then return lo, hi end
	if lo then return lo, lo + size end
	if hi then return hi - size, hi end
	return at[0.5] - size / 2, at[0.5] + size / 2
end
local function BarFill(d)
	local l, b, r, t = Rect(d.bar)
	if not l then return nil end
	local e = S[d.bar]
	local share = e.high > e.low and max(0, min(1, (e.value - e.low) / (e.high - e.low))) or 0
	if e.upright then
		if e.reverse then return l, t - (t - b) * share, r, t end
		return l, b, r, b + (t - b) * share
	end
	if e.reverse then return r - (r - l) * share, b, r, t end
	return l, b, l + (r - l) * share, t
end
local function LineBox(o, e)
	if not (e.from and e.to) then return nil end
	local x, y, k = {}, {}, Scale(o)
	for i, p in ipairs({ e.from, e.to }) do
		local l, b, r, t = Rect(p[2])
		if not l then return nil end
		x[i], y[i] = l + (r - l) * X[p[1]] + p[3] * k, b + (t - b) * Y[p[1]] + p[4] * k
	end
	local l, r, b, t, half = min(x[1], x[2]), max(x[1], x[2]), min(y[1], y[2]), max(y[1], y[2]), (e.thick or 1) * k / 2
	if r - l < half * 2 then l, r = l - half, r + half end
	if t - b < half * 2 then b, t = b - half, t + half end
	return l, b, r, t
end
local function Place(o)
	local e = S[o]
	if e.fixed then return unpack(e.fixed) end
	if e.bar then return BarFill(e) end
	if e.kind == "Line" then return LineBox(o, e) end
	if #e.points == 0 then return nil end
	local k, ax, ay = Scale(o), {}, {}
	for _, p in ipairs(e.points) do
		local l, b, r, t = Rect(p[2])
		if not l then return nil end
		local fx, fy = X[p[1]], Y[p[1]]
		ax[fx] = ax[fx] or l + (r - l) * X[p[3]] + p[4] * k
		ay[fy] = ay[fy] or b + (t - b) * Y[p[3]] + p[5] * k
	end
	local words = e.kind == "FontString"
	local l, r = Ends(ax, (e.w > 0 and e.w or words and Natural(e) or 0) * k)
	local b, t = Ends(ay, (e.h > 0 and e.h or words and Deep(e, Rows(e, (r - l) / k)) or 0) * k)
	return l, b, r, t
end
function Rect(o)
	local kept = PLACES[o]
	if kept == nil then
		if BUSY[o] then error("anchored in a circle", 0) end
		BUSY[o] = true
		local l, b, r, t = Place(o)
		BUSY[o] = nil
		kept = l and { l, b, r, t } or false
		PLACES[o] = kept
	end
	if kept then return kept[1], kept[2], kept[3], kept[4] end
	return nil
end
-- The width a text has to keep to, in its own units; nil while nothing says one. (Two sides of a frame that has no place yet say none: no
-- file has how the client answers there, so the cards must not lean on it.)
local function Room(o)
	local e, left, right = S[o], false, false
	for _, p in ipairs(e.points) do
		if X[p[1]] == 0 then left = true elseif X[p[1]] == 1 then right = true end
	end
	if left and right then
		local l, _, r = Rect(o)
		if l then return (r - l) / Scale(o) end
	end
	return e.w > 0 and e.w or nil
end
local function Size(o)
	local l, b, r, t = Rect(o)
	if l then return (r - l) / Scale(o), (t - b) / Scale(o) end
	local e = S[o]
	local words = e.kind == "FontString"
	local wide = e.w > 0 and e.w or words and Natural(e) or 0
	return wide, e.h > 0 and e.h or words and Deep(e, Rows(e, wide)) or 0
end
-- Whether a text ends in "..." or loses rows.
local function Cut(o)
	local e = S[o]
	local l, b, r, t = Rect(o)
	if not l then return false end
	local k = Scale(o)
	if e.wrap == false then return Natural(e) > (r - l) / k + 0.5 end
	local rows = Rows(e, (r - l) / k, true)
	return (e.most or 0) > 0 and rows > e.most or Deep(e, rows) > (t - b) / k + 2
end
-- Where a text's words are, inside its own place.
local function Ink(o)
	local e = S[o]
	local l, b, r, t = Rect(o)
	if not l then return nil end
	local k = Scale(o)
	local wide, tall = min(Natural(e) * k, r - l), min(Deep(e, Rows(e, (r - l) / k)) * k, t - b)
	if e.justify == "RIGHT" then l = r - wide elseif e.justify == "CENTER" then l = (l + r - wide) / 2 end
	local top = e.justifyV == "TOP" and t or e.justifyV == "BOTTOM" and b + tall or (b + t + tall) / 2
	return l, top - tall, l + wide, top
end

-- ---- what can be seen ----
local function Visible(o)
	while o do
		if not S[o].shown then return false end
		o = S[o].parent
	end
	return true
end
local function Alpha(o)
	local e = S[o]
	local a = e.alpha
	for _, c in ipairs({ e.color or false, e.vertex or false, e.kind == "FontString" and e.ink or false }) do
		if c then a = a * (c[4] or 1) end
	end
	while e.parent and not e.noAlpha do
		e = S[e.parent]
		a = a * e.alpha
	end
	return a
end
-- The part of a region that is drawn (clipped as its frames clip), or nil.
local function Seen(o)
	local e = S[o]
	if FRAMES[e.kind] or e.kind == "MaskTexture" or not Visible(o) or Alpha(o) <= 0.01 then return nil end
	if e.layer == "HIGHLIGHT" and not S[e.parent].over then return nil end
	if e.kind == "FontString" then
		if Words(e.text) == "" then return nil end
	elseif not (e.color or e.file or e.atlas) then
		return nil
	end
	local l, b, r, t = Rect(o)
	local p = e.parent
	while l and p do
		if S[p].clips then
			local cl, cb, cr, ct = Rect(p)
			if not cl then return nil end
			l, b, r, t = max(l, cl), max(b, cb), min(r, cr), min(t, ct)
		end
		p = S[p].parent
	end
	if not l or r - l <= 0 or t - b <= 0 then return nil end
	return l, b, r, t
end
-- Everything under a frame, whether it can be seen or not.
local function Under(top, out)
	out = out or {}
	for _, r in ipairs(S[top].regs) do out[#out + 1] = r end
	for _, f in ipairs(S[top].kids) do
		out[#out + 1] = f
		Under(f, out)
	end
	return out
end
local function N(v) return ("%.1f"):format(abs(v) < 0.05 and 0 or v) end
-- A place as text, from another's top left corner (the screen's): across, down, wide, high.
local function Where(o, top)
	local l, b, r, t = Rect(o)
	local tl, _, _, tt = Rect(top or UIParent)
	if not (l and tl) then return "nowhere" end
	return table.concat({ N(l - tl), N(tt - t), N(r - l), N(t - b) }, " ")
end
-- Whether two places share more than x across and y down.
local function Over(a, b, x, y)
	return min(a[3], b[3]) - max(a[1], b[1]) > (x or 0.5) and min(a[4], b[4]) - max(a[2], b[2]) > (y or 0.5)
end

-- ---- the methods ----
local function Number(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if type(v) ~= "number" or v ~= v then error("a number, not " .. tostring(v), 3) end
	end
end
local function Shade(r, g, b, a)
	Number(r, g, b)
	return { r, g, b, a or 1 }
end
local function Run(o, name, ...)
	local fn = S[o].scripts[name]
	if fn then fn(o, ...) end
end
local function Told(o, name)
	Run(o, name)
	for _, kid in ipairs(S[o].kids) do if S[kid].shown then Told(kid, name) end end
end

function DO.GetObjectType(o) return S[o].kind end
function DO.IsObjectType(o, kind) return S[o].kind == kind or (kind == "Frame" and FRAMES[S[o].kind] == true) end
function DO.GetParent(o) return S[o].parent end
function DO.SetParent(o, parent)
	if parent ~= nil and not S[parent] then error("SetParent: no frame", 2) end
	local old = S[o].parent
	for _, list in ipairs(old and { S[old].kids, S[old].regs } or {}) do
		for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
	end
	Join(o, parent)
	Moved()
end
function DO.GetChildren(o) return unpack(S[o].kids) end
function DO.GetRegions(o) return unpack(S[o].regs) end
function DO.GetNumChildren(o) return #S[o].kids end
function DO.GetNumRegions(o) return #S[o].regs end

function DO.Show(o)
	local e = S[o]
	if e.shown then return end
	e.shown = true
	if FRAMES[e.kind] and Visible(o) then Told(o, "OnShow") end
end
function DO.Hide(o)
	local e = S[o]
	if not e.shown then return end
	local was = Visible(o)
	e.shown = false
	if FRAMES[e.kind] and was then Told(o, "OnHide") end
end
function DO.SetShown(o, on) if on then DO.Show(o) else DO.Hide(o) end end
function DO.IsShown(o) return S[o].shown end
DO.IsVisible = Visible

-- SetPoint(point), (point, x, y), (point, frame), (point, frame, x, y), (point, frame, its point), (point, frame, its point, x, y). A frame
-- given as nil is the screen; none given, the parent. The same point again takes the first one's place, another is added to it.
function DO.SetPoint(o, point, ...)
	local a, b, c, d = ...
	local e, rel, at, x, y = S[o], a, b, c, d
	if select("#", ...) == 0 or type(a) == "number" then
		rel, at, x, y = e.parent, point, a, b
	elseif type(b) == "number" then
		at, x, y = point, b, c
	end
	if rel == nil then rel = UIParent end
	at = at or point
	if not X[point] or not X[at] then error(("SetPoint: %s, %s"):format(tostring(point), tostring(at)), 2) end
	if not S[rel] or rel == o then error("SetPoint: on no other frame or region", 2) end
	Number(x or 0, y or 0)
	local new = { point, rel, at, x or 0, y or 0 }
	Moved()
	for i, p in ipairs(e.points) do
		if p[1] == point then
			e.points[i] = new
			return
		end
	end
	e.points[#e.points + 1] = new
end
function DO.SetAllPoints(o, rel)
	if not S[rel] then rel = S[o].parent end
	S[o].points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } }
	Moved()
end
function DO.ClearAllPoints(o)
	S[o].points = {}
	Moved()
end
function DO.ClearPoint(o, point)
	for i, p in ipairs(S[o].points) do
		if p[1] == point then
			table.remove(S[o].points, i)
			break
		end
	end
	Moved()
end
function DO.AdjustPointsOffset(o, x, y)
	Number(x, y)
	for _, p in ipairs(S[o].points) do p[4], p[5] = p[4] + x, p[5] + y end
	Moved()
end
function DO.GetNumPoints(o) return #S[o].points end
function DO.GetPoint(o, i)
	local p = S[o].points[i or 1]
	if p then return p[1], p[2], p[3], p[4], p[5] end
end
function DO.SetWidth(o, w)
	Number(w)
	S[o].w = max(0, w)
	Moved()
end
function DO.SetHeight(o, h)
	Number(h)
	S[o].h = max(0, h)
	Moved()
end
function DO.SetSize(o, w, h)
	Number(w, h)
	S[o].w, S[o].h = max(0, w), max(0, h)
	Moved()
end
DO.GetSize = Size
function DO.GetWidth(o) return (Size(o)) end
function DO.GetHeight(o) return (select(2, Size(o))) end
for i, name in ipairs({ "GetLeft", "GetBottom", "GetRight", "GetTop" }) do
	DO[name] = function(o)
		local at = { Rect(o) }
		return at[1] and at[i] / Scale(o) or nil
	end
end
function DO.GetRect(o)
	local l, b, r, t = Rect(o)
	local k = Scale(o)
	if l then return l / k, b / k, (r - l) / k, (t - b) / k end
end
function DO.GetCenter(o)
	local l, b, r, t = Rect(o)
	if l then return (l + r) / 2 / Scale(o), (b + t) / 2 / Scale(o) end
end
function DO.IsRectValid(o) return (Rect(o)) ~= nil end

function DO.SetAlpha(o, a)
	Number(a)
	S[o].alpha = max(0, min(1, a))
end
function DO.GetAlpha(o) return S[o].alpha end
DO.GetEffectiveAlpha = Alpha
function DO.SetIgnoreParentAlpha(o, on) S[o].noAlpha = on and true or nil end
function DO.SetScale(o, k)
	Number(k)
	if k <= 0 then error("SetScale: over 0", 2) end
	S[o].scale = k
	Moved()
end
function DO.GetScale(o) return S[o].scale end
DO.GetEffectiveScale = Scale
function DO.SetIgnoreParentScale(o, on)
	S[o].noScale = on and true or nil
	Moved()
end
function DO.SetClipsChildren(o, on) S[o].clips = on and true or nil end
function DO.DoesClipChildren(o) return S[o].clips == true end
function DO.GetFrameLevel(o) return S[o].level or S[o].parent and DO.GetFrameLevel(S[o].parent) + 1 or 1 end
function DO.SetFrameLevel(o, n)
	Number(n)
	if n < 0 then error("SetFrameLevel: 0 or more", 2) end
	S[o].level = n
end
function DO.GetFrameStrata(o) return S[o].strata or S[o].parent and DO.GetFrameStrata(S[o].parent) or "MEDIUM" end
function DO.SetFrameStrata(o, strata) S[o].strata = strata end
function DO.SetClampedToScreen(o, on) S[o].clamped = on and true or nil end
function DO.IsClampedToScreen(o) return S[o].clamped == true end
function DO.SetMovable(o, on) S[o].movable = on and true or nil end
function DO.IsMovable(o) return S[o].movable == true end
function DO.RegisterForDrag(o, ...) S[o].drags = select("#", ...) > 0 or nil end

local LAYERS = Names("BACKGROUND BORDER ARTWORK OVERLAY HIGHLIGHT")
for method, kind in pairs({ CreateTexture = "Texture", CreateFontString = "FontString", CreateLine = "Line", CreateMaskTexture = "MaskTexture" }) do
	DO[method] = function(o, _, layer, template, sub)
		if layer ~= nil and not LAYERS[layer] then error(method .. ": no layer " .. tostring(layer), 2) end
		if sub ~= nil and (type(sub) ~= "number" or sub < -8 or sub > 7) then error(method .. ": a sublevel from -8 to 7", 2) end
		if template ~= nil and kind ~= "FontString" then error("this test has no templates: " .. tostring(template), 2) end
		local r = New(kind, o, layer)
		if template ~= nil then S[r].px = 12 end
		return r
	end
end
function DO.SetDrawLayer(o, layer)
	if not LAYERS[layer] then error("SetDrawLayer: no layer " .. tostring(layer), 2) end
	S[o].layer = layer
end
function DO.GetDrawLayer(o) return S[o].layer, 0 end

-- (A color and a file each take the other's place.)
function DO.SetColorTexture(o, ...)
	local e = S[o]
	e.color, e.file, e.atlas, e.role = Shade(...), nil, nil, nil
end
function DO.SetTexture(o, file)
	if file ~= nil and type(file) ~= "string" and type(file) ~= "number" then error("SetTexture: " .. type(file), 2) end
	local e = S[o]
	e.color, e.file, e.atlas = nil, file ~= "" and file or nil, nil
	return e.file ~= nil
end
function DO.GetTexture(o) return S[o].file end
function DO.SetAtlas(o, atlas, own)
	if type(atlas) ~= "string" then error("SetAtlas: " .. type(atlas), 2) end
	local e = S[o]
	e.color, e.file, e.atlas = nil, nil, atlas
	if own then DO.SetSize(o, 16, 16) end
	return true
end
function DO.GetAtlas(o) return S[o].atlas end
function DO.SetVertexColor(o, ...)
	local e = S[o]
	e[e.kind == "FontString" and "ink" or "vertex"], e.role = Shade(...), nil
end
function DO.GetVertexColor(o) return unpack(S[o].vertex or { 1, 1, 1, 1 }) end
function DO.SetTexCoord(o, ...) S[o].crop = table.concat({ ... }, "/") end
function DO.SetDesaturated(o, on) S[o].gray = on and 1 or nil end
function DO.SetDesaturation(o, v) S[o].gray = v > 0 and v or nil end
function DO.SetRotation(o, turn) S[o].turn = turn end
function DO.SetStartPoint(o, point, rel, x, y)
	S[o].from = { point, rel or S[o].parent, x or 0, y or 0 }
	Moved()
end
function DO.SetEndPoint(o, point, rel, x, y)
	S[o].to = { point, rel or S[o].parent, x or 0, y or 0 }
	Moved()
end
function DO.SetThickness(o, thick)
	S[o].thick = thick
	Moved()
end

-- (A button's words are its font string's: none, and they go nowhere.)
local function Text(o)
	local e = S[o]
	if e.kind == "FontString" then return e end
	return e.label and S[e.label] or nil
end
function DO.SetText(o, text)
	if text ~= nil and type(text) ~= "string" and type(text) ~= "number" then error("SetText: " .. type(text), 2) end
	local e = Text(o)
	if not e then return end
	if not e.px then error("SetText: no font set", 2) end
	e.text = tostring(text or "")
	Moved()
end
function DO.GetText(o)
	local e = Text(o)
	return e and e.text
end
function DO.SetFormattedText(o, text, ...) DO.SetText(o, text:format(...)) end
function DO.ClearText(o) DO.SetText(o, "") end
DO.SetTextToFit = DO.SetText
function DO.SetFontString(o, fs) S[o].label = fs end
function DO.GetFontString(o) return S[o].label end
function DO.SetFont(o, file, px, flags)
	if type(file) ~= "string" then error("SetFont: " .. type(file), 2) end
	Number(px)
	local e = S[o]
	e.font, e.px, e.flags = file, px, flags
	Moved()
	return true
end
function DO.GetFont(o) return S[o].font, S[o].px, S[o].flags or "" end
function DO.SetFontHeight(o, px)
	Number(px)
	S[o].px = px
	Moved()
end
DO.SetTextHeight = DO.SetFontHeight
function DO.GetFontHeight(o) return S[o].px end
function DO.SetFontObject(o)
	S[o].px = S[o].px or 12
	Moved()
end
function DO.SetTextScale(o, k)
	Number(k)
	S[o].textScale = k
	Moved()
end
function DO.SetSpacing(o, n)
	Number(n)
	S[o].spacing = n
	Moved()
end
function DO.SetWordWrap(o, on)
	S[o].wrap = on and true or false
	Moved()
end
function DO.CanWordWrap(o) return S[o].wrap ~= false end
function DO.SetMaxLines(o, n)
	Number(n)
	S[o].most = n
	Moved()
end
function DO.GetMaxLines(o) return S[o].most or 0 end
function DO.SetJustifyH(o, how)
	if not Names("LEFT CENTER RIGHT")[how] then error("SetJustifyH: " .. tostring(how), 2) end
	S[o].justify = how
end
function DO.GetJustifyH(o) return S[o].justify end
function DO.SetJustifyV(o, how)
	if not Names("TOP MIDDLE BOTTOM")[how] then error("SetJustifyV: " .. tostring(how), 2) end
	S[o].justifyV = how
end
function DO.GetJustifyV(o) return S[o].justifyV end
function DO.SetTextColor(o, ...) S[o].ink, S[o].role = Shade(...), nil end
function DO.GetTextColor(o) return unpack(S[o].ink or { 1, 1, 1, 1 }) end
function DO.GetStringWidth(o)
	local room = Room(o)
	return room and min(room, Natural(S[o])) or Natural(S[o])
end
DO.GetWrappedWidth = DO.GetStringWidth
function DO.GetUnboundedStringWidth(o) return Natural(S[o]) end
function DO.GetUnboundedStringWidthForText(o, text) return Natural({ text = text, px = S[o].px, textScale = S[o].textScale }) end
function DO.GetStringHeight(o) return Deep(S[o], Rows(S[o], Room(o))) end
function DO.GetNumLines(o) return Rows(S[o], Room(o)) end
function DO.GetLineHeight(o) return Px(S[o]) + 2 end
DO.IsTruncated = Cut
function DO.GetTextWidth(o) return S[o].label and DO.GetStringWidth(S[o].label) or 0 end
function DO.GetTextHeight(o) return S[o].label and DO.GetStringHeight(S[o].label) or 0 end

function DO.HasScript(o, name) return SCRIPTS[name] == true or (S[o].kind == "Button" and PRESSES[name] == true) end
function DO.SetScript(o, name, fn)
	if not DO.HasScript(o, name) then error(("a %s has no script %s"):format(S[o].kind, tostring(name)), 2) end
	if fn ~= nil and type(fn) ~= "function" then error(name .. ": a function or nil", 2) end
	S[o].scripts[name] = fn
	-- (Hearing the mouse turns it on, mocks.lua's SetScript has the source.)
	if fn and (name == "OnEnter" or name == "OnLeave") then S[o].mouse = true end
end
function DO.HookScript(o, name, fn)
	local was = S[o].scripts[name]
	DO.SetScript(o, name, was and function(...)
		was(...)
		fn(...)
	end or fn)
end
function DO.GetScript(o, name) return S[o].scripts[name] end
function DO.ClearScripts(o) S[o].scripts = {} end
for _, name in ipairs({ "RegisterEvent", "RegisterUnitEvent", "RegisterAllEvents", "RegisterEventCallback" }) do
	DO[name] = function(_, event) Bad("an event heard: " .. tostring(event)) end
end
function DO.CreateAnimationGroup()
	Bad("an animation")
	error("no animation of our own", 2)
end
function DO.EnableMouse(o, on) S[o].mouse = on and true or false end
function DO.IsMouseEnabled(o) return S[o].mouse end
function DO.EnableMouseWheel(o, on) S[o].wheel = on and true or nil end
function DO.EnableKeyboard(o, on) S[o].keys = on and true or nil end
function DO.SetMouseClickEnabled(o, on) S[o].noClicks = not on or nil end
function DO.IsMouseClickEnabled(o) return S[o].mouse and not S[o].noClicks end
function DO.SetMouseMotionEnabled(o, on) if on then S[o].mouse = true end end
function DO.IsMouseOver(o) return S[o].over == true end
function DO.SetEnabled(o, on)
	on = on and true or false
	if S[o].enabled == on then return end
	S[o].enabled = on
	Run(o, on and "OnEnable" or "OnDisable")
end
function DO.Enable(o) DO.SetEnabled(o, true) end
function DO.Disable(o) DO.SetEnabled(o, false) end
function DO.IsEnabled(o) return S[o].enabled end
function DO.SetMotionScriptsWhileDisabled(o, on) S[o].motionOff = on and true or nil end
function DO.RegisterForClicks(o, ...)
	S[o].clicks = {}
	for i = 1, select("#", ...) do S[o].clicks[(select(i, ...))] = true end
end
local function Clicked(o, button, down)
	Run(o, "PreClick", button, down)
	Run(o, "OnClick", button, down)
	Run(o, "PostClick", button, down)
end
function DO.Click(o, button) if S[o].enabled then Clicked(o, button or "LeftButton", false) end end

local function Fill(o)
	local e = S[o]
	if not e.fill then
		e.fill = New("Texture", o)
		S[e.fill].bar = o
	end
	return e.fill
end
function DO.SetStatusBarTexture(o, file) DO.SetTexture(Fill(o), type(file) == "table" and "a texture" or file) end
function DO.GetStatusBarTexture(o) return Fill(o) end
function DO.SetStatusBarColor(o, ...) DO.SetVertexColor(Fill(o), ...) end
function DO.SetMinMaxValues(o, low, high)
	Number(low, high)
	S[o].low, S[o].high = low, high
	Moved()
end
function DO.GetMinMaxValues(o) return S[o].low, S[o].high end
function DO.SetValue(o, v)
	Number(v)
	S[o].value = v
	Moved()
end
function DO.GetValue(o) return S[o].value end
function DO.SetOrientation(o, how)
	S[o].upright = how == "VERTICAL" or nil
	Moved()
end
function DO.SetReverseFill(o, on)
	S[o].reverse = on and true or nil
	Moved()
end

-- The mouse: a press (its button up over a card), and over one and away.
local function Press(o, button)
	button = button or "LeftButton"
	local e = S[o]
	if not Visible(o) or not e.mouse or e.noClicks then return end
	Run(o, "OnMouseDown", button)
	if e.enabled and (e.clicks[button .. "Down"] or e.clicks.AnyDown) then Clicked(o, button, true) end
	Run(o, "OnMouseUp", button, true)
	if e.enabled and (e.clicks[button .. "Up"] or e.clicks.AnyUp) then Clicked(o, button, false) end
end
local function Enter(o)
	local e = S[o]
	e.over = true
	if e.mouse and (e.enabled or e.motionOff) then Run(o, "OnEnter", true) end
end
local function Leave(o)
	local e = S[o]
	e.over = nil
	if e.mouse and (e.enabled or e.motionOff) then Run(o, "OnLeave", false) end
end

function CreateFrame(kind, name, parent, template)
	if not FRAMES[kind] then error("this test has no " .. tostring(kind), 2) end
	if template ~= nil then error("this test has no templates: " .. tostring(template), 2) end
	if parent ~= nil and not (S[parent] and FRAMES[S[parent].kind]) then error("CreateFrame: its parent is no frame", 2) end
	local o = New(kind, parent)
	if name then _G[name] = o end
	return o
end

-- ---- the client's other names a file of cards could ask for ----
local ITEMS, ASKED = nil, 0     -- what the client answers for an item's name (nil: nothing yet); how often it was asked
C_Item = {
	GetItemIconByID = function(id)
		Number(id)
		return 130000 + id
	end,
	GetItemNameByID = function(id)
		Number(id)
		ASKED = ASKED + 1
		return ITEMS and ITEMS(id) or nil
	end,
	GetItemQualityByID = function() return ITEMS and 1 or nil end,
	GetItemQualityColor = function() return 1, 1, 1, "ffffffff" end,
	GetItemInfoInstant = function(id) return id, "", "", "", 130000 + id, 0, 0 end,
	DoesItemExistByID = function() return true end,
	IsItemDataCachedByID = function() return ITEMS ~= nil end,
	GetItemInfo = function() Bad("C_Item.GetItemInfo") end,
	RequestLoadItemDataByID = function() Bad("an item's data asked for past ns.Items") end,
}
C_Timer = { After = function() Bad("a timer") end, NewTimer = function() Bad("a timer") end, NewTicker = function() Bad("a timer") end }
C_Texture = { GetAtlasInfo = function() return { width = 16, height = 16 } end }
GameTooltip = setmetatable({}, { __index = function() return Nothing end })
PixelUtil = { SetWidth = DO.SetWidth, SetHeight = DO.SetHeight, SetSize = DO.SetSize, GetPixelToUIUnitFactor = function() return 1 end,
	GetNearestPixelSize = function(size) return size end,
	SetPoint = function(o, point, rel, at, x, y) DO.SetPoint(o, point, rel, at or point, x or 0, y or 0) end }
ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, hex = "|cffffffff" } end })
function CreateColor(r, g, b, a)
	return { r = r, g = g, b = b, a = a or 1, GetRGB = function() return r, g, b end, GetRGBA = function() return r, g, b, a or 1 end }
end
PlaySound = Nothing
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
-- (The saved tables and Daylight UI's own: never the cards'.)
if getmetatable(_G) == nil then
	local saved = Names("DaylightUI DaylightRecipesDB DaylightRecipesSettings GloweySettings")
	setmetatable(_G, { __index = function(_, name) if saved[name] then Bad(name .. " read") end end })
end

-- ---- colors --------------------------------------------------------------------------------------------------------
-- A role's color is like no constant of a file, and another one in the next look. In Blizzard Style they are the game's (Host.lua:831-835).
local ROLES = { "TITLE", "VALUE", "TEXT", "LABEL", "OFF", "GOOD", "WARN", "BAD", "DAMAGE", "MONEY", "pop" }
local GOLD, WHITE = { 1, 0.82, 0 }, { 1, 1, 1 }
local STYLE = { TITLE = GOLD, VALUE = WHITE, TEXT = { 0.9, 0.9, 0.9 }, LABEL = GOLD, OFF = { 0.5, 0.5, 0.5 }, GOOD = { 0.1, 1, 0.1 },
	WARN = { 1, 0.5, 0.25 }, BAD = { 1, 0.13, 0.13 }, DAMAGE = { 1, 0.5, 0.25 }, MONEY = GOLD, pop = GOLD }
local LOOK = 1     -- the look on: 1, 2 or "game"
local function Color(role)
	role = role or "TEXT"
	if LOOK == "game" and STYLE[role] then return unpack(STYLE[role]) end
	for i, name in ipairs(ROLES) do
		if name == role then return 0.303 + i * 0.041 + LOOK * 0.0137, 0.277 + i * 0.053, 0.431 + i * 0.037 end
	end
	error("no such color: " .. tostring(role), 3)
end
local function Hex(r, g, b)
	local function Byte(v) return math.floor(v * 255 + 0.5) end
	return ("|cff%02x%02x%02x"):format(Byte(r), Byte(g), Byte(b))
end
local function Same(c, d) return abs(c[1] - d[1]) < 0.004 and abs(c[2] - d[2]) < 0.004 and abs(c[3] - d[3]) < 0.004 end
local function Among(c, list)
	for _, d in ipairs(list) do if Same(c, d) then return true end end
	return false
end
-- The pinned list's own without Daylight UI (PinnedList.lua:194-195; OFF also as Blizzard Style has it), and the recipes' four (Doc.lua:42).
local INKS = { GOLD, WHITE, { 0.9, 0.9, 0.9 }, { 0.6, 0.6, 0.6 }, { 0.5, 0.5, 0.5 }, { 0.1, 1, 0.1 }, { 1, 0.5, 0.25 } }
local SKILLS = { { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } }

-- ---- the world: what the file is given --------------------------------------------------------------------------------
-- The functions the library and Guide.lua have, by their own text: one that isn't there is nil here too.
local function Listed(file, pattern)
	local out = {}
	local f = assert(io.open(ADDON_ROOT .. "/" .. file, "r"))
	for name in f:read("*a"):gmatch(pattern) do out[name] = true end
	f:close()
	return out
end
local HOST = Listed("Libs/GloweyLib/Host.lua", "function H%.(%w+)")
local PAD = Listed("Guide.lua", "function Pad%.(%w+)")
local KEYS = Names("L API Host Pad Items standalone ok StyleCards")
local SIZES = { tiny = 10, small = 12, body = 13, head = 15, title = 18 }
local WORDS = setmetatable({}, { __index = function(_, key)
	if type(key) ~= "string" then error("ns.L takes a text, not " .. tostring(key), 2) end
	return M(key)
end })

-- o: alone (no Daylight UI), game (its Blizzard Style), without ("Host.Window", "Pad", "API": what isn't there).
local function World(o)
	o = o or {}
	Client()
	LOOK, ITEMS, ASKED = o.game and "game" or 1, nil, 0
	local w = { picks = {}, inks = {}, styles = {}, fading = {}, fades = 0, closers = {}, wired = {}, scaled = {}, followed = {}, settled = {},
		chrome = {}, made = 0 }
	w.screen = New("Frame", UIParent)
	S[w.screen].fixed = { 0, 0, 1920, 1080 }

	-- GloweyLib's Host (Host.lua:4317-4472, 4629-4642, 4893-4898, 5216): with a dot; a color given follows the look from then on.
	local host, api, pad = {}, {}, {}
	for name in pairs(HOST) do host[name] = Nothing end
	local function Paint(region, t)
		local e, r, g, b = S[region], Color(t.role)
		local c = { r, g, b, t.alpha or 1 }
		if t.how == "ink" then e.ink = c elseif t.how == "vertex" then e.vertex = c else e.color, e.file, e.atlas = c, nil, nil end
		e.role = t.role or "TEXT"
	end
	function host.Ink(fs, role, alpha)
		if not (S[fs] and S[fs].kind == "FontString") then return Bad("Host.Ink without a font string") end
		w.inks[fs] = { role = role, alpha = alpha, how = "ink" }
		Paint(fs, w.inks[fs])
	end
	function host.Tint(tex, role, alpha, vertex)
		if not (S[tex] and KNOWN[S[tex].kind].SetColorTexture) then return Bad("Host.Tint without a texture") end
		w.inks[tex] = { role = role, alpha = alpha, how = vertex and "vertex" or "color" }
		Paint(tex, w.inks[tex])
	end
	function host.Untrack(region)
		if not S[region] then return Bad("Host.Untrack without a region") end
		w.inks[region], S[region].role = nil, nil
	end
	function host.Color(role) return Color(role) end
	function host.Hex(role) return Hex(Color(role)) end
	function host.OnStyle(fn) w.styles[#w.styles + 1] = fn end
	function host.Looked(_, fn) if o.alone then w.styles[#w.styles + 1] = fn end end
	-- (With Daylight UI a shell is a frame of its own over the whole of the other; without it, drawn on the frame.)
	local function Shell(frame, opts)
		local e = S[frame]
		if not (e and FRAMES[e.kind]) then return Bad("a skin without a frame") end
		e.skin = opts or {}
		if e.shell then return e.shell end
		local on = frame
		if not o.alone then
			on = New("Frame", frame)
			DO.SetAllPoints(on, frame)
		end
		local ground = New("Texture", on, "BACKGROUND")
		DO.SetAllPoints(ground, on)
		DO.SetColorTexture(ground, 0.07, 0.07, 0.085, 0.92)
		for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
			local edge = New("Texture", on, "BORDER")
			DO.SetPoint(edge, p[1], on, p[1])
			DO.SetPoint(edge, p[2], on, p[2])
			if i <= 2 then DO.SetHeight(edge, 1) else DO.SetWidth(edge, 1) end
			DO.SetColorTexture(edge, 0.24, 0.24, 0.27)
		end
		e.shell = o.alone and { Show = Nothing, Hide = Nothing, SetShown = Nothing, IsShown = function() return true end } or on
		return e.shell
	end
	host.Skin = Shell
	-- (Without Daylight UI only: each answers nil or false with it, and draws nothing.)
	function host.Blizzard() return o.alone == true and LOOK == "game" end
	function host.Look() return o.alone and (LOOK == "game" and "game" or "glowey") or nil end
	function host.Inset(parent)
		if not o.alone then return nil end
		local f = New("Frame", parent)
		local ground = New("Texture", f, "BACKGROUND")
		DO.SetAllPoints(ground, f)
		DO.SetTexture(ground, "Interface\\FrameGeneral\\UI-Background-Marble")
		S[f].shown = LOOK == "game"
		return f
	end
	function host.Atlas(tex, atlas, own)
		if not o.alone or not S[tex] then return false end
		return DO.SetAtlas(tex, atlas, own)
	end
	function host.Chrome(frame, opts)
		if not o.alone then return false end
		w.chrome[frame] = opts
		return true
	end
	for _, name in ipairs({ "Dress", "Tab", "ScrollArt", "Fighting" }) do host[name] = function() return false end end
	function host.Outset() return 0, 0, 0, 0 end
	function host.Window(frame, opts)
		w.wired[frame] = opts
		return true
	end
	function host.Scaled(frame, opts) w.scaled[frame] = opts end
	function host.Shown(frame) return S[frame] ~= nil and S[frame].shown end

	-- Daylight UI's API, or the library's in its place (Host.lua:1006-1162, 2235-2303, 2405-2531; Daylight UI 3.1's API.lua:1668-1701,
	-- 1779-1840, Options/Widgets.lua:429-433, 556-596, 1716-1737).
	setmetatable(api, { __index = function(_, name)
		if tostring(name):find("Setting") or name == "IsModuleEnabled" then Bad("API." .. name .. " read") end
	end })
	api.major, api.Speed = 1, { FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 }
	function api.Font() return "Fonts\\FRIZQT__.TTF" end
	function api.Accent() return Color("pop") end
	function api.Colors()
		local out = {}
		for _, role in ipairs(ROLES) do if role ~= "pop" then out[role] = { Color(role) } end end
		return out
	end
	function api.MotionOn() return true end
	-- (On its way for a moment, and it writes over any SetAlpha meanwhile. A hidden region has it at once, and at a speed of 0 so has any:
	-- what was on its way there ends. Daylight UI: API.lua:1831-1840, Motion.lua:596-602, 763-802; without it: Host.lua:2506-2513.
	-- w.Faded(): 0.2 s later.)
	function api.Fade(region, alpha, speed)
		if not (S[region] and type(alpha) == "number") then return Bad("API.Fade without a region or an alpha") end
		w.fades = w.fades + 1
		local now = not S[region].shown or (type(speed) == "number" and speed <= 0)
		w.fading[region] = not now and alpha or nil
		if now then DO.SetAlpha(region, alpha) end
	end
	function w.Faded()
		for region, alpha in pairs(w.fading) do DO.SetAlpha(region, alpha) end
		w.fading = {}
	end
	function api.Text(parent, size, justify)
		local fs = New("FontString", parent, "OVERLAY")
		DO.SetFont(fs, "Fonts\\FRIZQT__.TTF", SIZES[size] or SIZES.body, "")
		DO.SetJustifyH(fs, justify or "LEFT")
		DO.SetTextColor(fs, Color("TEXT"))
		return fs
	end
	function api.Skin(frame, opts) return Shell(frame, opts) end
	function api.Button(parent, text, height)
		local b = New("Button", parent)
		DO.SetHeight(b, height or 24)
		b.text = api.Text(b, "body", "CENTER")
		DO.SetWordWrap(b.text, false)
		if o.alone then
			DO.SetWidth(b, 120)
			DO.SetPoint(b.text, "LEFT", 6, 0)
			DO.SetPoint(b.text, "RIGHT", -6, 0)
			DO.SetFontString(b, b.text)
		else
			DO.SetPoint(b.text, "CENTER", b, "CENTER", 0, 0)
		end
		DO.SetText(b.text, text)
		Shell(b, { kind = "button" })
		function b.FitWidth(least) DO.SetWidth(b, max(least or 90, math.ceil(DO.GetStringWidth(b.text)) + 32)) end
		function b.SetOff(on)
			b.off = on and true or nil
			DO.SetEnabled(b, not on)
		end
		function b.SetActive(on) b.active = on and true or nil end
		return b
	end
	function api.MainButton(b, on)
		if not (S[b] and type(b.text) == "table") then return false end
		S[b].main = on ~= false
		return true
	end
	function api.Close(parent, onClick, size)
		local b = New("Button", parent)
		DO.SetSize(b, size or 16, size or 16)
		local x = New("Texture", b)
		DO.SetAllPoints(x, b)
		DO.SetTexture(x, "an X")
		DO.SetScript(b, "OnClick", function(self, ...)
			if not onClick then return end
			if o.alone then onClick(self, ...) else onClick(self) end
		end)
		w.closers[#w.closers + 1] = b
		return b
	end
	function api.Bar(parent)
		local bar = New("StatusBar", parent)
		bar.bg = New("Texture", bar, "BACKGROUND")
		DO.SetAllPoints(bar.bg, bar)
		DO.SetColorTexture(bar.bg, 0.14, 0.14, 0.16, 0.85)
		DO.SetStatusBarTexture(bar, "Interface\\Buttons\\WHITE8X8")
		host.Tint(DO.GetStatusBarTexture(bar), "pop", 1, true)
		return bar
	end
	function api.GlowAround() return true end
	function api.Media(file) return not o.alone and "Interface\\AddOns\\DaylightUI\\Media\\" .. file or nil end
	if not o.alone then
		function api.IsSetupShown() return false end
		function api.CardColors()
			return { window = { 0.078, 0.078, 0.09 }, stage = { 0.055, 0.055, 0.063 }, card = { 0.106, 0.106, 0.122 }, cardEdge = { 0.165, 0.165, 0.188 },
				cardLit = { 0.216, 0.216, 0.243 }, list = { 0.067, 0.067, 0.075 }, sidebar = { 0.067, 0.067, 0.075 }, line = { 1, 1, 1, 0.06 },
				control = { 0.133, 0.133, 0.153 }, controlHover = { 0.173, 0.173, 0.196 }, track = { 0.173, 0.173, 0.196 },
				text = { Color("TEXT") }, value = { Color("VALUE") }, dim = { Color("LABEL") }, faint = { Color("OFF") }, warn = { Color("BAD") } }
		end
	end

	for name in pairs(PAD) do pad[name] = Nothing end
	function pad.On() return false end
	function pad.Follow(frame, close) w.followed[frame] = close end
	function pad.Settle(aim) w.settled[#w.settled + 1] = { aim } end

	-- GloweyLib's Items (Items.lua: Want, Wait, Drop, Waiting, OnEvent): true and no wait for a name that is there, else one wait an owner
	-- and item, which either answer ends. w.wants: each item asked for, in order; w.Answer: the client's; w.Waits(): how many are open.
	local waits = {}
	w.wants = {}
	local function Wait(id, owner, fn)
		waits[id] = waits[id] or {}
		waits[id][owner] = fn
		return true
	end
	local items = setmetatable({ Wait = Wait }, { __index = function(_, name) error("this test has no ns.Items." .. tostring(name), 2) end })
	function items.Want(id, owner, fn)
		Number(id)
		if owner == nil then return Bad("ns.Items.Want without an owner") end
		if ITEMS and ITEMS(id) then return true end
		w.wants[#w.wants + 1] = id
		if fn then Wait(id, owner, fn) end
		return false
	end
	function items.Drop(owner, id)
		for item, by in pairs(waits) do
			if id == nil or id == item then by[owner] = nil end
			if next(by) == nil then waits[item] = nil end
		end
	end
	function items.Waiting(id, owner)
		local by = waits[id]
		if owner ~= nil then return by ~= nil and by[owner] ~= nil end
		return by ~= nil
	end
	function w.Waits()
		local n = 0
		for _ in pairs(waits) do n = n + 1 end
		return n
	end
	function w.Answer(id, success)
		local by = waits[id] or {}
		waits[id] = nil
		for _, fn in pairs(by) do fn(id, success) end
	end

	local have = { L = WORDS, API = api, Host = host, Pad = pad, Items = items, standalone = o.alone and true or nil, ok = true }
	for name in (o.without or ""):gmatch("%S+") do
		local where, what = name:match("^(%w+)%.(%w+)$")
		if where then have[where][what] = nil else have[name] = nil end
	end
	CHUNK(ADDON, setmetatable({}, {
		__index = function(_, key)
			if not KEYS[key] then
				Bad("ns." .. tostring(key) .. " read")
				error("ns." .. tostring(key) .. " is not the contract's", 2)
			end
			return have[key]
		end,
		__newindex = function(_, key, v)
			if key ~= "StyleCards" then
				Bad("ns." .. tostring(key) .. " written")
				error("ns." .. tostring(key) .. " is not the file's", 2)
			end
			have[key] = v
		end,
	}))
	w.cards = have.StyleCards

	-- A page of cards on a new frame, as Daylight UI hands it over: as wide as the page, 1 high and in no place yet, that comes after
	-- (InstallerSteps.lua:1007-1018). Gives back the grid, the page and its height; w.made: the widgets it took.
	function w.Fill(list, columns, grid)
		grid = grid or w.cards.Grid(function(key) w.picks[#w.picks + 1] = tostring(key) end)
		local page = New("Frame", w.screen)
		DO.SetSize(page, 558, 1)
		local before = #MADE
		local height = grid.Fill(page, list, 558, columns)
		w.made = #MADE - before
		T.eq(type(height), "number", "Fill gives back the height it used")
		DO.SetPoint(page, "TOPLEFT", w.screen, "TOPLEFT", 300, -100)
		DO.SetHeight(page, max(1, height))
		return grid, page, height
	end
	-- Our own window, with each of its three functions called noted in order.
	function w.Window()
		local did = {}
		local function Note(what) return function() did[#did + 1] = what end end
		return w.cards.Window({ back = Note("back"), next = Note("next"), close = Note("close") }), did
	end
	-- The player picks another look: what was given a role is painted again, then who asked to be told.
	function w.Restyle()
		LOOK = 2
		for region, t in pairs(w.inks) do Paint(region, t) end
		for _, fn in ipairs(w.styles) do fn() end
		w.Faded()
	end
	function w.Clean(at)
		for _, one in ipairs(MADE) do if S[one].scripts.OnUpdate then Bad("an OnUpdate") end end
		T.eq(BAD[1], nil, ("%s: nothing read, asked for or left running past the contract (%d)"):format(at, #BAD))
	end
	return w
end
local WORLDS = { { {}, "with Daylight UI" }, { { alone = true }, "without it" }, { { alone = true, game = true }, "without it, Blizzard Style" } }
local function Each(fn) for _, one in ipairs(WORLDS) do fn(one[1], one[2]) end end

-- ---- the pages, as Amendment 1 has them ------------------------------------------------------------------------------
local function Card(key, sample, name, line) return { key = key, sample = sample, name = M(name), line = M(line) } end
local NEW = Card("new", "new", "New Layout", "Skill and source under each recipe, costs on route steps.")
local STANDARD = Card("standard", "standard", "Card Look: Standard", "Wide window with cards: lists and details.")
local BOLD = Card("bold", "bold", "Card Look: Bold", "Wide window with cards: more color, pictures and bars.")
local PAGES = {
	{ "page 1", 2, { Card("old", "compact", "Compact Layout", "Narrow window, one line per recipe."), NEW, STANDARD, BOLD } },
	{ "page 1, Blizzard Layout", 2, { Card("old", "blizzard", "Blizzard Layout", "Laid out like the game's window, profession tabs on the left."),
		NEW, STANDARD, BOLD } },
	{ "page 2", 2, { { head = M("Materials View") }, Card("lanes", "lanes", "Lanes", "Grouped by source."),
		Card("wall", "wall", "Wall", "One grid of large icons."), { head = M("Chance View") },
		Card("graph", "graph", "Graph", "Drag along it to see the chance at each skill."),
		Card("blocks", "blocks", "Blocks", "One block per skill point, with its chance.") } },
	{ "page 3", 3, { Card("full", "full", "Full List", "Icons, amounts, costs and bars."), Card("slim", "slim", "Slim Tracker", "One line per material."),
		Card("grid", "grid", "Icon Grid", "Icons with the amount still needed.") } },
}
local LISTS = Names("full slim grid")     -- (the pinned list's three)
-- Each card of a page with its button.
local function Cards(grid, list, fn)
	for _, c in ipairs(list) do
		if c.key then
			local card = grid.Button(c.key)
			T.ok(S[card] ~= nil and S[card].kind == "Button", tostring(c.key) .. ": grid.Button gives its card's Button")
			fn(c, card)
		end
	end
end

-- ---- looking at a card -----------------------------------------------------------------------------------------------
-- The text under a frame that can be seen and has these words, whole and from ns.L.
local function Find(top, text)
	for _, o in ipairs(Under(top)) do
		local e = S[o]
		if e.kind == "FontString" and e.text and e.text:find(text, 1, true) and Seen(o) then return o end
	end
end
-- Whether a place is on a card, at least `by` in from each side.
local function Inside(card, l, b, r, t, by)
	local cl, cb, cr, ct = Rect(card)
	return l >= cl + by and r <= cr - by and b >= cb + by and t <= ct - by
end
-- Whether it is all but the whole of the card: its ground (Host.Inset's too), no piece of a picture.
local function Ground(card, l, b, r, t)
	local cl, cb, cr, ct = Rect(card)
	return r - l >= 0.85 * (cr - cl) and t - b >= 0.85 * (ct - cb)
end
-- Where a text's words are, as far as the frames they are on show them.
local function Read(o)
	local l, b, r, t = Ink(o)
	local sl, sb, sr, st = Seen(o)
	if not (l and sl) then return nil end
	return max(l, sl), max(b, sb), min(r, sr), min(t, st)
end
local function Shown(c) return c and ("%.3f/%.3f/%.3f"):format(c[1], c[2], c[3]) or "-" end
-- One piece of a card as it is drawn, but for how strong it is.
local function Form(o, card, l, b, r, t)
	local e = S[o]
	local cl, _, _, ct = Rect(card)
	return table.concat({ e.kind, N(l - cl), N(ct - t), N(r - l), N(t - b), tostring(e.file or e.atlas or "-"), Shown(e.color), Shown(e.vertex),
		e.kind == "FontString" and Shown(e.ink) .. " " .. tostring(e.px) .. " " .. Words(e.text) or "-", tostring(e.crop), tostring(e.gray),
		tostring(e.turn) }, " ")
end
-- A card as it looks now. all: the whole of it as text; form, at: each piece, and where it is; light: how strong each of the pieces inside
-- is (the picture and the words; OFF counts half).
local function Look(card)
	local out, list = { form = {}, at = {}, light = {} }, {}
	for _, o in ipairs(Under(card)) do
		local l, b, r, t = Seen(o)
		if l then
			local a = Alpha(o)
			out.form[o], out.at[o] = Form(o, card, l, b, r, t), { l, b, r, t }
			list[#list + 1] = out.form[o] .. (" %.2f"):format(a)
			if Inside(card, l, b, r, t, 4) then out.light[o] = S[o].role == "OFF" and a / 2 or a end
		end
	end
	table.sort(list)
	out.all = table.concat(list, "\n")
	return out
end
-- What marks a card as picked, by how it looks plain and picked. sides: "LRTB" with a line (or a frame of art, or a rim round what lies over
-- it) along all four; line: the pieces of it; tick: a small picture.
local function Marks(card, plain, picked)
	local cl, cb, cr, ct = Rect(card)
	local w, h, sides, out = cr - cl, ct - cb, {}, { line = {} }
	local function Rim(o, a)
		for other, at in pairs(picked.at) do
			local least = min(at[1] - a[1], at[2] - a[2], a[3] - at[3], a[4] - at[4])
			local most = max(at[1] - a[1], at[2] - a[2], a[3] - at[3], a[4] - at[4])
			if other ~= o and least >= 0.9 and most <= 5 then return true end
		end
		return false
	end
	for o, form in pairs(picked.form) do
		if plain.form[o] ~= form then
			local e, a, hit = S[o], picked.at[o], false
			local wide, tall = a[3] - a[1], a[4] - a[2]
			local art = e.atlas or e.file and not tostring(e.file):lower():find("white8x8", 1, true)
			if tall <= 5 and wide >= 0.8 * w then
				if abs(ct - a[4]) <= 5 then sides.T, hit = true, true end
				if abs(a[2] - cb) <= 5 then sides.B, hit = true, true end
			elseif wide <= 5 and tall >= 0.8 * h then
				if abs(a[1] - cl) <= 5 then sides.L, hit = true, true end
				if abs(cr - a[3]) <= 5 then sides.R, hit = true, true end
			elseif wide >= 0.9 * w and tall >= 0.9 * h then
				if art or Rim(o, a) then sides.L, sides.R, sides.T, sides.B, hit = true, true, true, true, true end
			elseif (art or e.kind == "Line") and wide >= 8 and wide <= 26 and tall >= 8 and tall <= 26 then
				out.tick = o
			end
			if hit then out.line[o] = form end
		end
	end
	out.sides = (sides.L and "L" or "") .. (sides.R and "R" or "") .. (sides.T and "T" or "") .. (sides.B and "B" or "")
	return out
end
-- How much of a card's picture and words is left, 1 to 0; 0 under a dark sheet.
local function Left(card, now, plain)
	local n, sum = 0, 0
	for o, light in pairs(plain.light) do n, sum = n + 1, sum + min(1, (now.light[o] or 0) / light) end
	local cl, cb, cr, ct = Rect(card)
	for o, a in pairs(now.at) do
		local c = S[o].color
		if not plain.form[o] and c and c[1] + c[2] + c[3] < 0.3 and (a[3] - a[1]) * (a[4] - a[2]) >= 0.5 * (cr - cl) * (ct - cb) then return 0 end
	end
	return n > 0 and sum / n or 1
end

-- ---- C0, C1 ------------------------------------------------------------------------------------------------------------
T.case("C0 this test's own client (a failure here is the test's, not the file's)", function()
	Client()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetSize(200, 100)
	T.eq(Where(f), "nowhere", "no point: nowhere")
	T.eq(f:GetWidth(), 200, "its width is known all the same")
	f:SetPoint("TOPLEFT", 10, -20)
	T.eq(Where(f), "10.0 20.0 200.0 100.0", "a frame from the screen's corner")
	local t = f:CreateTexture(nil, "BACKGROUND")
	t:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8)
	t:SetPoint("BOTTOMRIGHT", -8, 8)
	T.eq(Where(t, f), "8.0 8.0 184.0 84.0", "a texture between two corners")
	T.eq((Seen(t)), nil, "without a color it isn't seen")
	t:SetColorTexture(1, 1, 1)
	T.ok(Seen(t) ~= nil, "with one it is")
	local clip = CreateFrame("Frame", nil, f)
	clip:SetPoint("TOPLEFT", t, "TOPLEFT")
	clip:SetSize(50, 20)
	clip:SetClipsChildren(true)
	local far = clip:CreateTexture()
	far:SetPoint("TOPLEFT", 40, 0)
	far:SetSize(30, 30)
	far:SetColorTexture(1, 0, 0)
	T.eq(table.concat({ Seen(far) }, " "), "58 1032 68 1052", "clipped by its frame")
	local fs = f:CreateFontString()
	fs:SetFont("a font", 10, "")
	fs:SetText(M("aaaa bbbb cccc"))
	T.eq(fs:GetStringWidth(), 70, "fourteen letters")
	T.eq(fs:GetStringHeight(), 12, "on one row")
	fs:SetWidth(50)
	T.eq(fs:GetStringHeight(), 24, "on two rows of ten")
	fs:SetPoint("TOPLEFT")
	T.eq(Where(fs, f), "0.0 0.0 50.0 24.0", "as high as its rows")
	T.eq(Cut(fs), false, "whole")
	fs:SetHeight(12)
	T.eq(Cut(fs), true, "one row high: cut")
	fs:SetHeight(0)
	fs:SetWordWrap(false)
	T.eq(Cut(fs), true, "not wrapped: cut")
	fs:SetWidth(0)
	T.eq(Cut(fs), false, "as wide as its words: whole")
	f:SetAlpha(0)
	T.eq((Seen(t)), nil, "a frame without alpha")
	f:SetAlpha(1)
	f:Hide()
	T.eq((Seen(t)), nil, "a hidden frame")
	f:Show()
	T.eq(f.SetBackdrop, nil, "a name the client hasn't")
	T.ok(not pcall(f.SetScript, f, "OnClick", Nothing), "a press on a plain frame raises")
	local b, n = CreateFrame("Button", nil, f), 0
	b:SetAllPoints()
	b:SetScript("OnClick", function() n = n + 1 end)
	Press(b)
	T.eq(n, 1, "a left click")
	Press(b, "RightButton")
	T.eq(n, 1, "a right click isn't heard without RegisterForClicks")
	b:Disable()
	Press(b)
	b:Click()
	T.eq(n, 1, "nor any while it is disabled")
end)

-- FAULT: a setting read by the cards (they would then draw the look in use, not what they are told); ns.Doc, ns.Get or ns.Cards used as the
-- other modules do; a timer, an event or an OnUpdate for item names or a fade.
T.case("C1 the file gives Grid and Window, and nothing is read or left running past the contract", function()
	Each(function(o, where)
		local w = World(o)
		T.eq(type(w.cards), "table", where .. ": ns.StyleCards")
		T.eq(type(w.cards.Grid), "function", where .. ": Grid")
		T.eq(type(w.cards.Window), "function", where .. ": Window")
		w.Clean(where .. ", loaded")
		local grid
		for _, p in ipairs(PAGES) do
			grid = w.Fill(p[3], p[2], grid)
			for _, state in ipairs({ "none", "picked", "off", "none" }) do
				Cards(grid, p[3], function(c, card)
					grid.Set({ [c.key] = true }, { [c.key] = true }, state ~= "none" and state or nil)
					Enter(card)
					Press(card)
					Leave(card)
				end)
			end
		end
		local win = w.Window()
		local height = grid.Fill(win.page, PAGES[1][3], 558, 2)
		win.SetPage({ title = M("One"), desc = M("Two"), height = height, back = false, last = false, aim = grid.Button("old") })
		win:Show()
		w.Restyle()
		w.Clean(where)
	end)
end)

-- ---- the samples ---------------------------------------------------------------------------------------------------------
-- FAULT: a sample's key misspelled (its card has no picture); two keys on one drawing; one drawn past its card's edge or over its name; a
-- name the client hasn't yet drawn as "nil".
T.case("C2 each of the twelve samples is drawn, no two alike, on its card and clear of its words", function()
	Each(function(o, where)
		for _, known in ipairs({ false, true }) do
			local w, drawn, count = World(o), {}, 0
			ITEMS = known and function(id) return "Ware" .. id end or nil
			for _, p in ipairs(PAGES) do
				local grid = w.Fill(p[3], p[2])
				grid.Set(nil, nil, nil)
				Cards(grid, p[3], function(c, card)
					local at = ("%s, %s, item names %s"):format(where, c.sample, known and "known" or "not known")
					local cl, cb, cr, ct = Rect(card)
					T.ok(cl ~= nil, at .. ": the card has a place")
					local name, line = Find(card, c.name), Find(card, c.line)
					T.ok(name ~= nil and line ~= nil, at .. ": its name and line")
					local words, forms, out, over, odd = { { Ink(name) }, { Ink(line) } }, {}, {}, {}, {}
					for _, part in ipairs(Under(card)) do
						local l, b, r, t = Seen(part)
						if l and part ~= name and part ~= line then
							local form = Form(part, card, l, b, r, t)
							if l < cl - 0.5 or r > cr + 0.5 or b < cb - 0.5 or t > ct + 0.5 then out[#out + 1] = form end
							if Inside(card, l, b, r, t, 4) and not Ground(card, l, b, r, t) then
								forms[#forms + 1] = form
								for _, word in ipairs(words) do if Over(word, { l, b, r, t }, 1, 1) then over[#over + 1] = form end end
							end
							local text = S[part].kind == "FontString" and Words(S[part].text) or ""
							if text:find("%f[%a]nil%f[%A]") or text:find("%%[ds]") or text:find("table: ", 1, true) then odd[#odd + 1] = text end
						end
					end
					T.ok(#forms > 3, at .. ": a picture (" .. #forms .. " pieces)")
					T.eq(out[1], nil, at .. ": nothing past the card's edge")
					T.eq(over[1], nil, at .. ": nothing over its words")
					T.eq(odd[1], nil, at .. ": no unfinished text")
					table.sort(forms)
					local all = table.concat(forms, "\n")
					T.ok(drawn[all] == nil or drawn[all] == c.sample, at .. ": not the same picture as " .. tostring(drawn[all]))
					if not drawn[c.sample] then count = count + 1 end
					drawn[all], drawn[c.sample] = c.sample, true
				end)
			end
			T.eq(count, 12, where .. ": twelve samples looked at")
		end
	end)
end)

-- FAULT: a frame of a sample taking the mouse (the card under it hears no click there, and its light goes out), a real button or a scroll
-- bar in one, a script or a timer kept running for a picture.
T.case("C3 nothing on a card takes the mouse, has a script or moves, but the card itself", function()
	Each(function(o, where)
		local w = World(o)
		for _, p in ipairs(PAGES) do
			local grid = w.Fill(p[3], p[2])
			Cards(grid, p[3], function(c, card)
				local found = {}
				for _, part in ipairs(Under(card)) do
					local e = S[part]
					local script = next(e.scripts)
					if e.mouse or e.wheel or e.keys then found[#found + 1] = e.kind .. " takes the mouse, its wheel or a key" end
					if script then found[#found + 1] = e.kind .. " has " .. script end
				end
				T.eq(table.concat(found, "; "), "", where .. ", " .. c.sample)
				T.eq(S[card].mouse, true, where .. ", " .. c.sample .. ": the card takes it")
			end)
		end
		w.Clean(where)
	end)
end)

-- FAULT: a color read once (API.Accent(), API.Colors(), Host.Hex in a text) and painted by hand: it stays when the player picks another look;
-- a text left in API.Text's own color, which doesn't follow either (Host.lua:1103-1117). The pinned list's three in the addon's look without
-- Daylight UI, where the list itself is always the game's (or given to Host.Ink, and gone at the next look).
T.case("C4 colors through Host.Ink and Host.Tint follow the look; the pinned list's samples without Daylight UI keep the game's", function()
	Each(function(o, where)
		for _, p in ipairs(PAGES) do
			local w = World(o)
			local grid = w.Fill(p[3], p[2])
			grid.Set({ [p[3][#p[3]].key] = true }, nil, "picked")
			w.Faded()
			local before, hexes = {}, {}
			for i, role in ipairs(ROLES) do before[i], hexes[i] = { Color(role) }, Hex(Color(role)) end
			local function Right(when)
				Cards(grid, p[3], function(c, card)
					local wrong, stale = {}, {}
					for _, part in ipairs(Under(card)) do
						local e = S[part]
						if Seen(part) then
							local own = e.kind == "FontString" and not e.text:find(c.name, 1, true) and not e.text:find(c.line, 1, true)
							if own then
								local good
								if o.alone and LISTS[c.sample] then
									good = e.ink ~= nil and Among(e.ink, INKS)
								else
									good = e.role ~= nil or (e.ink ~= nil and Among(e.ink, SKILLS))
								end
								if not good then wrong[#wrong + 1] = Words(e.text) .. " in " .. Shown(e.ink) end
							end
							-- (Blizzard Style's are constants too: nothing to tell them by.)
							if when == "after" and not o.game then
								local old = false
								for _, color in ipairs({ e.color or false, e.vertex or false, e.kind == "FontString" and e.ink or false }) do
									old = old or color and Among(color, before)
								end
								for _, hex in ipairs(e.kind == "FontString" and hexes or {}) do old = old or e.text:lower():find(hex, 1, true) ~= nil end
								if old then stale[#stale + 1] = e.kind .. " " .. Words(e.text) .. " at " .. Where(part, card) end
							end
						end
					end
					T.eq(wrong[1], nil, ("%s, %s, %s another look: a text's color"):format(where, c.sample, when))
					T.eq(stale[1], nil, ("%s, %s: still in the look before"):format(where, c.sample))
				end)
			end
			Right("before")
			w.Restyle()
			Right("after")
		end
	end)
end)

-- What the samples may name (SPEC.md part 6, "Data"), the longest first: one name is part of another.
local NAMES = { { 4455, "Raptor Hide Harness" }, { 4265, "Heavy Armor Kit" }, { 3719, "Hillman's Cloak" }, { 4251, "Hillman's Shoulders" },
	{ 2319, "Medium Leather" }, { 5966, "Guardian Gloves" }, { 8173, "Thick Armor Kit" }, { 4461, "Raptor Hide" }, { 11137, "Vision Dust" },
	{ 3827, "Mana Potion" }, { 3182, "Spider's Silk" }, { 5637, "Large Fang" }, { 1206, "Moss Agate" }, { 5500, "Iridescent Pearl" },
	{ 4236, "Cured Heavy Hide" }, { 4304, "Thick Leather" }, { 4234, "Heavy Leather" }, { 4291, "Silken Thread" }, { 2321, "Fine Thread" } }
table.sort(NAMES, function(a, b)
	if #a[2] ~= #b[2] then return #a[2] > #b[2] end
	return a[1] < b[1]
end)
-- The texts on a card but its own two.
local function Texts(c, card)
	local out = {}
	for _, o in ipairs(Under(card)) do
		local e = S[o]
		if e.kind == "FontString" and Seen(o) and not e.text:find(c.name, 1, true) and not e.text:find(c.line, 1, true) then out[#out + 1] = o end
	end
	return out
end
-- The items named there, by their English names and by the client's (here Ware and the item's number). A name can be on two lines, and the
-- first of 4455's is all of 4461's: a text that is "Raptor Hide" and no more, on a card with one that is "Harness", is 4455's.
local function Named(c, card)
	local english, own, texts, whole = {}, {}, Texts(c, card), {}
	for _, o in ipairs(texts) do whole[Words(S[o].text)] = true end
	for _, o in ipairs(texts) do
		local text = Words(S[o].text)
		if text == "Raptor Hide" and whole.Harness then text = "Raptor Hide Harness" end
		for id in text:gmatch("Ware(%d+)") do own[tonumber(id)] = true end
		for _, item in ipairs(NAMES) do
			local at = text:find(item[2], 1, true)
			if at then
				english[item[1]] = item[2]
				text = text:sub(1, at - 1) .. "\3" .. text:sub(at + #item[2])
			end
		end
	end
	return english, own
end

-- FAULT: English item names in every language; asked once as the file loads or a sample is first drawn, before the client has them; an item's
-- data asked for past ns.Items (C22: through it); a longer name of another language running over the figures beside it or off its card.
T.case("C5 an item's name is the client's own, the English one while it has none, asked for as a page is filled", function()
	local w = World({})
	T.eq(ASKED, 0, "nothing asked for while the file loads")
	for _, p in ipairs(PAGES) do
		ITEMS = nil
		local grid, was = w.Fill(p[3], p[2]), {}
		Cards(grid, p[3], function(c, card)
			was[c.key] = Named(c, card)
			if c.sample == "compact" or c.sample == "slim" then T.ok(next(was[c.key]) ~= nil, c.sample .. ": lists items by name") end
		end)
		ITEMS = function(id) return "Ware" .. id end
		w.Fill(p[3], p[2], grid)     -- (as the page is opened the next time)
		Cards(grid, p[3], function(c, card)
			local english, own = Named(c, card)
			T.eq((select(2, next(english))), nil, c.sample .. ": no English name once the client has its own")
			for id, name in pairs(was[c.key]) do T.ok(own[id], ("%s: the client's own name for %s (%d)"):format(c.sample, name, id)) end
		end)
		ITEMS = function(id) return "Ungewoehnlichlangername" .. id .. " vonganzweither" end
		w.Fill(p[3], p[2], grid)
		Cards(grid, p[3], function(c, card)
			local texts = Texts(c, card)
			for i, one in ipairs(texts) do
				if S[one].text:find("Ungewoehnlich", 1, true) then
					local at = { Read(one) }
					T.ok(Inside(card, at[1], at[2], at[3], at[4], 0), c.sample .. ": a long item name stays on the card")
					for j, other in ipairs(texts) do
						T.ok(i == j or not Over(at, { Read(other) }, 6, 4), c.sample .. ": a long item name isn't over " .. Words(S[other].text))
					end
				end
			end
		end)
	end
	w.Clean("item names")
end)

-- FAULT: an unknown sample raising (one look added later, and the page is empty); the picture of the card that was in its place before.
T.case("C6 an unknown sample, or none, is a card without a picture", function()
	Each(function(o, where)
		local w = World(o)
		local list = { Card("a", "no such sample", "First", "One line."), Card("b", nil, "Second", "Another line."), Card("c", "", "Third", "A third line.") }
		local grid
		for _, before in ipairs({ false, true }) do
			if before then grid = w.Fill(PAGES[4][3], 3) end
			grid = w.Fill(list, 3, grid)
			grid.Set({ a = true }, { b = true }, "picked")
			grid.Set(nil, nil, nil)
			w.Faded()
			Cards(grid, list, function(c, card)
				local at = ("%s, %s%s"):format(where, tostring(c.sample), before and ", on a card that had one" or "")
				T.ok(Find(card, c.name) ~= nil and Find(card, c.line) ~= nil, at .. ": its name and line")
				T.eq(#Texts(c, card), 0, at .. ": no other text")
				local look, n = Look(card), 0
				for part in pairs(look.light) do
					if S[part].kind ~= "FontString" and not Ground(card, unpack(look.at[part])) then n = n + 1 end
				end
				T.ok(n <= 1, at .. ": no picture (" .. n .. " pieces)")     -- (one: the empty place for it may show)
			end)
		end
	end)
end)

-- ---- the states -------------------------------------------------------------------------------------------------------------
-- FAULT: a set's keys taken for a list; the tick by Host.Atlas alone (it draws nothing with Daylight UI); Current left on a card, or on the
-- picked one instead; the picked card dimmed with the others; "off" that only looks it; something of a state left when it goes; a card that
-- grows by its outline; a second Set starting its fade again (Daylight UI asks at every setting changed).
T.case("C7 picked has an outline and a tick, Current its tag, the others are dimmed, off is off, and nothing moves", function()
	Each(function(o, where)
		local w = World(o)
		for _, p in ipairs(PAGES) do
			local grid, page = w.Fill(p[3], p[2])
			local keys, plain, place, marks = {}, {}, {}, {}
			local function Set(...)
				grid.Set(...)
				w.Faded()
			end
			Set(nil, nil, nil)
			Cards(grid, p[3], function(c, card)
				keys[#keys + 1] = c.key
				plain[c.key], place[c.key] = Look(card), Where(card, page)
			end)
			for _, key in ipairs(keys) do
				Set({ [key] = true }, nil, nil)
				marks[key] = Marks(grid.Button(key), plain[key], Look(grid.Button(key)))
				T.eq(marks[key].sides, "LRTB", ("%s, %s, %s picked: an outline on all four sides"):format(where, p[1], key))
				T.ok(marks[key].tick ~= nil, ("%s, %s, %s picked: a tick"):format(where, p[1], key))
			end
			local function Are(what, picked, current, state)
				Set(picked, current, state)
				for _, key in ipairs(keys) do
					local card, at = grid.Button(key), ("%s, %s, %s: %s"):format(where, p[1], what, key)
					local now, on, line = Look(card), state ~= "off" and picked ~= nil and picked[key] == true, false
					for part, form in pairs(marks[key].line) do if now.form[part] == form then line = true end end
					T.eq(line, on, at .. ", its outline")
					T.eq((Seen(marks[key].tick)) ~= nil, on, at .. ", its tick")
					T.eq(Find(card, M("Current")) ~= nil, current ~= nil and current[key] == true, at .. ", Current")
					local left = Left(card, now, plain[key])
					if state == "off" or (state == "picked" and not on) then
						T.ok(left <= 0.9, ("%s, dimmed (%.2f of it left)"):format(at, left))
					else
						T.ok(left >= 0.99, ("%s, not dimmed (%.2f of it left)"):format(at, left))
					end
					T.eq(card:IsEnabled(), state ~= "off", at .. ", takes a click")
					T.eq(Where(card, page), place[key], at .. ", its place and size")
				end
			end
			local a, b, last = keys[1], keys[2], keys[#keys]
			Are("as it opens", { [a] = true }, { [a] = true }, nil)
			Are("another picked, nothing dimmed", { [b] = true }, { [a] = true }, nil)
			Are("another picked", { [b] = true }, { [a] = true }, "picked")
			Are("two picked", { [a] = true, [last] = true }, { [b] = true }, "picked")
			Are("off", { [b] = true }, { [a] = true }, "off")
			Are("a key of another page", { [a] = true, elsewhere = true }, { elsewhere = true }, "picked")
			Are("on again", { [last] = true }, nil, "picked")
			local fades = w.fades
			Set({ [last] = true }, nil, "picked")
			T.eq(w.fades, fades, ("%s, %s: the same once more starts no fade"):format(where, p[1]))
			Are("none", nil, nil, nil)
			for _, key in ipairs(keys) do T.ok(Look(grid.Button(key)).all == plain[key].all, ("%s, %s, %s: as it was at first"):format(where, p[1], key)) end
		end
	end)
end)

-- FAULT: OnLeave putting the plain edge back on a card picked under the mouse; a light left on one switched off under it (a disabled button
-- hears no OnLeave); a card that grows under the mouse; SetAlpha against a fade still on its way, which writes over it (Host.lua:2522-2531,
-- Daylight UI's Motion.lua:596-608): the page picked through quickly stays half dark. (Such a fade is ended by one of no time.)
T.case("C8 the mouse over a card, and a fade still on its way, leave nothing behind", function()
	Each(function(o, where)
		local w = World(o)
		local grid, page = w.Fill(PAGES[1][3], 2)
		local card = grid.Button("new")
		local function All(list, from)
			w.Faded()
			local out = {}
			Cards(from or grid, list or PAGES[1][3], function(_, one) out[#out + 1] = Look(one).all end)
			return table.concat(out, "\n\n")
		end
		local STATES = {
			{ "nothing picked" },
			{ "picked", { new = true }, { old = true }, "picked" },
			{ "another picked", { bold = true }, { old = true }, "picked" },
			{ "off", { new = true }, { old = true }, "off" },
		}
		local looks, place = {}, Where(card, page)
		for i, s in ipairs(STATES) do
			grid.Set(s[2], s[3], s[4])
			looks[i] = All()
		end
		for i, s in ipairs(STATES) do
			for j, next_ in ipairs(STATES) do
				local at = ("%s, from %s to %s"):format(where, s[1], next_[1])
				grid.Set(s[2], s[3], s[4])
				w.Faded()
				Enter(card)
				T.eq(Where(card, page), place, at .. ", under the mouse: its place and size")
				grid.Set(next_[2], next_[3], next_[4])
				w.Faded()
				Leave(card)
				T.ok(All() == looks[j], at .. " under the mouse")
				grid.Set(s[2], s[3], s[4])
				T.ok(All() == looks[i], at .. ", and back")
				grid.Set(next_[2], next_[3], next_[4])     -- (its fade starts, and the next one comes at once)
				grid.Set(s[2], s[3], s[4])
				T.ok(All() == looks[i], at .. " and back before the fade is done")
			end
		end
		-- (A card that begins to dim, and the mouse comes over it, or all of them go off: each at once, over what is still on its way.)
		local function Dims()
			grid.Set(nil, nil, nil)
			w.Faded()
			grid.Set({ bold = true }, { old = true }, "picked")
			T.ok(next(w.fading) ~= nil, where .. ": the others begin to dim")
		end
		Dims()
		w.Faded()
		Enter(card)
		local under = All()
		Leave(card)
		Dims()
		Enter(card)
		T.ok(All() == under, where .. ": the mouse over a card that begins to dim: as over one that is dimmed")
		Leave(card)
		T.ok(All() == looks[3], where .. ": and away again: dimmed")
		Dims()
		grid.Set({ new = true }, { old = true }, "off")
		T.ok(All() == looks[4], where .. ": off as the others begin to dim")
		-- (On to page 3 while page 1's cards still fade.)
		local fresh = w.Fill(PAGES[4][3], 3)
		fresh.Set(nil, nil, nil)
		local want = All(PAGES[4][3], fresh)
		grid.Set(nil, nil, nil)
		w.Faded()
		grid.Set({ new = true }, { old = true }, "picked")
		w.Fill(PAGES[4][3], 3, grid)
		grid.Set(nil, nil, nil)
		T.ok(All(PAGES[4][3]) == want, where .. ": the next page's cards are none the darker for it")
	end)
end)

-- FAULT: a right click picking; a pick at the button's way down and again up; a card that is off still picking (dimmed, not disabled), or one
-- that stays deaf once it is on again; a card used again for another look still picking its first.
T.case("C9 a left click on a card picks it, once; a right click, or a card that is off, doesn't", function()
	Each(function(o, where)
		local w = World(o)
		local grid = w.Fill(PAGES[1][3], 2)
		local function Picks(want, what)
			T.eq(table.concat(w.picks, " "), want, where .. ": " .. what)
			w.picks = {}
		end
		grid.Set({ old = true }, { old = true }, nil)
		Press(grid.Button("new"))
		Picks("new", "a left click")
		Press(grid.Button("old"))
		Picks("old", "one on the picked card is told too")
		Press(grid.Button("bold"), "RightButton")
		Picks("", "a right click")
		grid.Button("bold"):Click()
		Picks("bold", "a controller's press")
		grid.Set({ bold = true }, { old = true }, "picked")
		Press(grid.Button("standard"))
		Picks("standard", "a dimmed card")
		grid.Set({ bold = true }, { old = true }, "off")
		for _, key in ipairs({ "old", "new", "standard", "bold" }) do
			Press(grid.Button(key))
			grid.Button(key):Click()
		end
		Picks("", "the cards off")
		grid.Set(nil, nil, nil)
		Press(grid.Button("standard"))
		Picks("standard", "on again")
		w.Fill(PAGES[4][3], 3, grid)
		for _, key in ipairs({ "full", "slim", "grid" }) do Press(grid.Button(key)) end
		Picks("full slim grid", "the same cards on another page")
		local quiet = w.cards.Grid()
		w.Fill(PAGES[1][3], 2, quiet)
		quiet.Set({ old = true }, { old = true }, nil)
		Press(quiet.Button("new"))
		Picks("", "without a function: nothing, and no error")
	end)
end)

-- ---- filling ------------------------------------------------------------------------------------------------------------------
-- FAULT: new frames at every page turned (the game never frees one); cards left on the page before, or hung from it still; a card used again
-- that keeps something of the last look, line or state it had; grid.Button answering for a card that is gone.
T.case("C10 filled again, and from page to page and back: no new frames, and each card as on a new grid", function()
	Each(function(o, where)
		local w = World(o)
		local grid, before
		for round = 1, 3 do
			for i, p in ipairs(PAGES) do
				local at = ("%s, round %d, %s"):format(where, round, p[1])
				local page
				grid, page = w.Fill(p[3], p[2], grid)
				if round > 1 then T.eq(w.made, 0, at .. ": new widgets") end
				local left
				for _, one in ipairs(before and Under(before) or {}) do
					if Seen(one) then left = left or S[one].kind .. " " .. Words(S[one].text) .. " at " .. Where(one, before) end
				end
				T.eq(left, nil, at .. ": nothing left on the page before")
				grid.Set(nil, nil, nil)
				w.Faded()
				local fresh = w.Fill(p[3], p[2])
				fresh.Set(nil, nil, nil)
				w.Faded()
				Cards(grid, p[3], function(c, card)
					T.ok(Look(card).all == Look(fresh.Button(c.key)).all, at .. ": " .. c.key .. " as on a new grid")
				end)
				w.Fill(p[3], p[2], grid)
				T.eq(w.made, 0, at .. ": the same page again, new widgets")
				for _, c in ipairs(PAGES[i % #PAGES + 1][3]) do
					local here = false
					for _, mine in ipairs(p[3]) do if mine.key == c.key then here = true end end
					if c.key and not here then T.eq(grid.Button(c.key), nil, at .. ": no button for " .. c.key .. ", which isn't on it") end
				end
				-- (Left picked, dimmed or off for the next page.)
				grid.Set({ [p[3][#p[3]].key] = true }, { [p[3][#p[3]].key] = true }, ({ "picked", "off", nil })[round])
				w.Faded()
				before = S[grid.Button(p[3][#p[3]].key)].parent
				while before and S[before].parent ~= w.screen do before = S[before].parent end
				T.ok(before ~= nil and before ~= page, at .. ": on the frame it was last filled into")
			end
		end
	end)
end)

-- A card's words: both there, whole, on the card, the line under the name; nothing of `others` over them.
local function Fits(c, card, others, at)
	local name, line = Find(card, c.name), Find(card, c.line)
	T.ok(name ~= nil and line ~= nil, at .. ": its name and line")
	local a, b = { Ink(name) }, { Ink(line) }
	for what, fs in pairs({ name = name, line = line }) do
		local l, bottom, r, top = Ink(fs)
		T.eq(Cut(fs), false, ("%s: its %s isn't cut"):format(at, what))
		T.ok(Inside(card, l, bottom, r, top, 0), ("%s: its %s is on the card"):format(at, what))
	end
	T.ok(b[4] <= a[2] + 0.5, at .. ": the line is under the name")
	for what, other in pairs(others) do
		T.ok(not Over(a, other) and not Over(b, other), ("%s: %s isn't over its words"):format(at, what))
		T.ok(Inside(card, other[1], other[2], other[3], other[4], 0), ("%s: %s is on the card"):format(at, what))
	end
end

-- FAULT: a card of a fixed height (another language's longer words run out under it or end in "..."); the words measured by anchors before
-- the page has a place; the Current tag over a long name, or squeezing it; the tag's second row not counted in the height given back.
T.case("C11 a long name or line makes its card taller: nothing is cut, covered or off the card", function()
	local NAME, LONG = "Ein ganz besonders langer Name fuer eine Karte", "Eine lange Zeile, wie sie in einer anderen Sprache leicht vorkommt, auf mehreren Reihen."
	local plays = {
		{ "short words", "Name", "One line." },
		{ "a long name", NAME, "One line." },
		{ "a long line", "Name", LONG },
		{ "both long", NAME, LONG },
	}
	Each(function(o, where)
		for columns = 2, 3 do
			local w, high = World(o), {}
			for i, play in ipairs(plays) do
				local sample = columns == 2 and "compact" or "full"
				local list = { Card("a", sample, play[2], play[3]), Card("b", sample, "Short", "One line.") }
				local at = ("%s, %d columns, %s"):format(where, columns, play[1])
				local grid, page, height = w.Fill(list, columns)
				grid.Set(nil, nil, nil)
				local card = grid.Button("a")
				local plain, place = Look(card), Where(card, page)
				high[i] = select(2, Size(card))
				Fits(list[1], card, {}, at)
				grid.Set({ a = true }, nil, nil)
				w.Faded()
				local tick = Marks(card, plain, Look(card)).tick
				T.ok(tick ~= nil, at .. ": a tick")
				grid.Set({ a = true }, { a = true }, nil)
				w.Faded()
				local tag = Find(card, M("Current"))
				T.ok(tag ~= nil, at .. ": Current")
				local others = { ["the tick"] = { Seen(tick) }, ["Current"] = { Ink(tag) } }
				T.ok(not Over(others["the tick"], others["Current"]), at .. ": the tick and Current side by side")
				T.eq(Cut(tag), false, at .. ": Current isn't cut")
				Fits(list[1], card, others, at .. ", picked and Current")
				T.eq(Where(card, page), place, at .. ": no taller for the tag")
				local _, _, _, top = Rect(page)
				for _, key in ipairs({ "a", "b" }) do
					local _, bottom = Rect(grid.Button(key))
					T.ok(top - bottom <= height + 0.5, at .. ": the height given back covers it")
				end
			end
			for i = 2, 4 do T.ok(high[i] >= high[1] + 10, ("%s, %d columns, %s: %d high, %d with short words"):format(where, columns, plays[i][1], high[i], high[1])) end
			T.ok(high[4] >= high[2] and high[4] >= high[3], where .. ": both long, the tallest")
		end
	end)
end)

-- FAULT: `columns` not heeded; a heading beside a card or on top of one; the row after a tall card begun too high; a last heading or an odd
-- card left out of the height, so Daylight UI cuts the page off there.
T.case("C12 cards in rows from the top left, a heading on a row of its own, and a height that covers them all", function()
	local function Few(n)
		local list = {}
		for i = 1, n do list[i] = Card("k" .. i, "slim", "Card " .. i, i == 2 and "A line that takes more than the one row the others beside it have." or "Line.") end
		return list
	end
	local f = Few(4)
	local plays = { { "three cards", 2, Few(3) }, { "five cards", 3, Few(5) }, { "one column", 1, Few(2) },
		{ "a heading after an odd card", 2, { { head = M("Above") }, f[1], f[2], f[3], { head = M("Below") }, f[4] } } }
	for _, p in ipairs(PAGES) do plays[#plays + 1] = p end
	Each(function(o, where)
		local w = World(o)
		for _, p in ipairs(plays) do
			local grid, page, height = w.Fill(p[3], p[2])
			grid.Set(nil, nil, nil)
			local left, _, _, top = Rect(page)
			local foot, high, tall, right, column = 0, 0, 0, 0, 0     -- how far down it goes; the row's top, height, right end and cards so far
			for i, c in ipairs(p[3]) do
				local at = ("%s, %s, entry %d"):format(where, p[1], i)
				if c.head then
					local fs = Find(page, c.head)
					T.ok(fs ~= nil, at .. ": the heading")
					local l, b, r, t = Ink(fs)
					T.ok(top - t >= foot - 0.5, at .. ": the heading under what comes before it")
					T.ok(l >= left - 0.5 and r <= left + 558.5, at .. ": the heading on the page")
					T.eq(Cut(fs), false, at .. ": the heading isn't cut")
					if i == 1 then T.ok(top - t <= 8, at .. ": the first thing at the page's top") end
					foot, column = top - b, 0
				else
					local card = grid.Button(c.key)
					local l, b, r, t = Rect(card)
					T.ok(l ~= nil and Visible(card), at .. ": the card is there")
					if column > 0 and column < p[2] then
						T.ok(abs(top - t - high) <= 0.5, at .. ": beside the one before it")
						T.ok(l >= right, at .. ": to its right")
						T.ok(abs(t - b - tall) <= 0.5, at .. ": as high as it")
					else
						T.ok(top - t >= foot - 0.5, at .. ": under what comes before it")
						T.ok(abs(l - left) <= 1, at .. ": from the left")
						if i == 1 then T.ok(top - t <= 1, at .. ": the first thing at the page's top") end
						high, tall, column = top - t, t - b, 0
					end
					T.ok(r <= left + 558.5, at .. ": not past the page's right side")
					column, right, foot = column + 1, r, max(foot, top - b)
				end
			end
			T.ok(height >= foot - 0.5 and height <= foot + 12, ("%s, %s: %.1f high given back, %.1f used"):format(where, p[1], height, foot))
		end
	end)
end)

-- FAULT: a picture a little too high, or room between the rows: Daylight UI's window scrolls and the last row's words are under its edge.
T.case("C13 each of the picker's pages fits Daylight UI's window without scrolling: 354 high at most", function()
	Each(function(o, where)
		local w = World(o)
		for _, p in ipairs(PAGES) do
			local grid, _, height = w.Fill(p[3], p[2])
			T.ok(height <= 354, ("%s, %s: %.1f high"):format(where, p[1], height))
			grid.Set(nil, nil, nil)
			Cards(grid, p[3], function(c, card) Fits(c, card, {}, ("%s, %s, %s"):format(where, p[1], c.key)) end)
		end
	end)
end)

-- FAULT: Fill or Button raising where there is nothing to fill: the picker's window can't be made without an API.
T.case("C14 no frame to fill: 0; a key that isn't there: no button", function()
	Each(function(o, where)
		local w = World(o)
		local grid = w.cards.Grid(Nothing)
		T.eq(grid.Button("old"), nil, where .. ": nothing filled yet")
		T.eq(grid.Fill(nil, PAGES[1][3], 558, 2), 0, where .. ": no frame")
		w.Fill(PAGES[1][3], 2, grid)
		T.ok(grid.Button("old") ~= nil, where .. ": filled after it")
		T.eq(grid.Button("no such key"), nil, where .. ": a key that isn't there")
		T.eq(grid.Fill(nil, PAGES[1][3], 558, 2), 0, where .. ": no frame, after a page")
	end)
end)

-- ---- our own window ------------------------------------------------------------------------------------------------------------
-- The button with a word on it.
local function ButtonOf(win, word)
	local fs = Find(win, M(word))
	return fs and S[fs].kind == "FontString" and S[S[fs].parent].kind == "Button" and S[fs].parent or nil
end
local PAGE = { title = M("Recipes Window"), desc = M("Click a look. Finish, on the last page, saves the picks for all characters."), height = 354 }
local function Page(more)
	local out = {}
	for k, v in pairs(PAGE) do out[k] = v end
	for k, v in pairs(more) do out[k] = v end
	return out
end

-- FAULT: shown as it is made; behind the game's windows, or off the screen; clicks beside a card reaching the world; dragged (its place is
-- kept nowhere); no title in Blizzard Style; an error, or no ns.StyleCards at all, without an API.
T.case("C15 our own window: hidden at first, over the others, kept on the screen, in its place, the library's parts asked for", function()
	Each(function(o, where)
		local w = World(o)
		local win = w.Window()
		local e = S[win]
		T.ok(e ~= nil and FRAMES[e.kind], where .. ": a frame")
		T.eq(win:IsShown(), false, where .. ": hidden")
		T.eq(win:GetFrameStrata(), "DIALOG", where .. ": its layer")
		T.eq(e.clamped, true, where .. ": kept on the screen")
		T.eq(e.mouse, true, where .. ": takes the mouse")
		T.ok(not e.movable and not e.drags and not e.scripts.OnDragStart, where .. ": doesn't move")
		T.ok(e.skin ~= nil and e.skin.window == true, where .. ": API.Skin with window")
		T.eq(#w.closers, 1, where .. ": one X, API.Close's")
		T.ok(w.wired[win] ~= nil, where .. ": Host.Window")
		T.eq(w.wired[win].rise, 6, where .. ": its rise")
		T.eq(type(w.wired[win].close), "function", where .. ": its close")
		T.eq(w.scaled[win] and w.scaled[win].own, 1, where .. ": Host.Scaled")
		T.eq(type(w.followed[win]), "function", where .. ": Pad.Follow with its close")
		if o.alone then
			local title = w.chrome[win] and w.chrome[win].title
			if type(title) == "function" then title = title() end
			T.eq(title, M("Pick a Look"), where .. ": Host.Chrome's title")
		end
		T.eq(math.floor(win.page:GetWidth() + 0.5), 558, where .. ": its page")
		w.Clean(where)
	end)
	for _, alone in ipairs({ true, false }) do
		local w = World({ alone = alone, without = "API" })
		T.eq(type(w.cards), "table", "without an API: ns.StyleCards all the same")
		T.eq(w.Window(), nil, "without an API: no window")
	end
end)

-- FAULT: Back on page 1; Finish that stays when Back is pressed on the last page; the last page's words left; a page higher than the last one
-- under the buttons; a description of two lines over the cards; Next jumping from page to page.
T.case("C16 a page's words, Back, Next or Finish: nothing covers anything, all of it on the window, the window on a small screen", function()
	local plays = { { 1, false, false }, { 3, true, false }, { 4, true, true }, { 3, true, nil }, { 2, false, nil }, { 3, true, false, 100 }, { 4, true, true, 480 } }
	Each(function(o, where)
		local w = World(o)
		local win = w.Window()
		local grid, last, button = w.cards.Grid(Nothing), nil, nil
		for i, play in ipairs(plays) do
			local p, at = PAGES[play[1]], ("%s, page shown %d"):format(where, i)
			local title = M("Title " .. i)
			local desc = M(("Description %d, long enough for the second of its two rows, "):format(i) .. "as another language has it: a few words more than in English.")
			local height = grid.Fill(win.page, p[3], 558, p[2])
			height = play[4] or height
			win.SetPage({ title = title, desc = desc, height = height, back = play[2], last = play[3] })
			if i == 1 then win:Show() end
			w.Faded()
			local name, words = Find(win, title), Find(win, desc)
			T.ok(name ~= nil and words ~= nil, at .. ": its title and description")
			T.ok(not Cut(name) and not Cut(words), at .. ": neither is cut")
			if last then T.eq(Find(win, last), nil, at .. ": the title before it is gone") end
			last = title
			local word = play[3] and "Finish" or "Next"
			local main, back = ButtonOf(win, word), ButtonOf(win, "Back")
			T.ok(main ~= nil, at .. ": " .. word)
			T.eq(ButtonOf(win, play[3] and "Next" or "Finish"), nil, at .. ": the other word is gone")
			T.eq(back ~= nil, play[2], at .. ": Back")
			local pl, _, _, pt = Rect(win.page)
			local parts = { { "the title", { Ink(name) } }, { "the description", { Ink(words) } }, { "the page", { pl, pt - height, pl + 558, pt } },
				{ word, { Rect(main) } }, { "the X", { Rect(w.closers[1]) } } }
			if back then parts[6] = { "Back", { Rect(back) } } end
			local wl, wb, wr, wt = Rect(win)
			T.ok(wl ~= nil, at .. ": the window has a place")
			for n, a in ipairs(parts) do
				T.ok(#a[2] == 4 and a[2][3] > a[2][1], ("%s: %s has a place"):format(at, a[1]))
				T.ok(a[2][1] >= wl and a[2][2] >= wb and a[2][3] <= wr and a[2][4] <= wt, ("%s: %s is on the window"):format(at, a[1]))
				for m = n + 1, #parts do T.ok(not Over(a[2], parts[m][2]), ("%s: %s and %s apart"):format(at, a[1], parts[m][1])) end
			end
			for _, b in ipairs({ main, back }) do T.eq(Cut(Find(b, M(b == back and "Back" or word))), false, at .. ": a button's word isn't cut") end
			T.ok(wr - wl <= 1024 and wt - wb <= 768, ("%s: %d x %d, on a screen of 1024 x 768"):format(at, wr - wl, wt - wb))
			if height <= 354 then     -- (SPEC.md part 1: a lower page counts as 354 high)
				button = button or Where(main)
				T.eq(Where(main), button, at .. ": its button where it was")
			end
		end
	end)
end)

-- FAULT: Finish on a function of its own that nobody gave; the X calling twice (its press and the window's hiding); a window hidden by a fight
-- taken for closed, and the picks are gone.
T.case("C17 Back, Next, Finish, the X, Escape and a controller's B each call their one function once; hiding calls none", function()
	Each(function(o, where)
		local w = World(o)
		local win, did = w.Window()
		w.cards.Grid(Nothing).Fill(win.page, PAGES[1][3], 558, 2)
		local function Does(what, want, fn)
			win:Show()
			local n = #did
			fn()
			T.eq(table.concat(did, " ", n + 1), want, where .. ": " .. what)
		end
		win.SetPage(Page({ back = true, last = false }))
		Does("Back", "back", function() Press(ButtonOf(win, "Back")) end)
		Does("Next", "next", function() Press(ButtonOf(win, "Next")) end)
		Does("a right click on Next", "", function() Press(ButtonOf(win, "Next"), "RightButton") end)
		win.SetPage(Page({ back = true, last = true }))
		Does("Finish", "next", function() Press(ButtonOf(win, "Finish")) end)
		Does("the X", "close", function() Press(w.closers[1]) end)
		Does("Escape", "close", function() w.wired[win].close() end)
		Does("a controller's B", "close", function() w.followed[win]() end)
		Does("hidden and back, as in a fight", "", function()
			win:Hide()
			win:Show()
		end)
	end)
end)

-- FAULT: `aim` kept from the page before; padFirst a button and not a function (Daylight UI calls it, once an opening: Pad.lua:1310-1312), so on
-- pages 2 and 3 a controller stays on a card that is gone.
T.case("C18 a controller starts on the page's aim, else on the main button, and is sent there when the page changes", function()
	local w = World({})
	local win = w.Window()
	local grid = w.cards.Grid(Nothing)
	local function Turn(page, more)
		grid.Fill(win.page, PAGES[page][3], 558, PAGES[page][2])
		if more.aim then more.aim = grid.Button(more.aim) end
		win.SetPage(Page(more))
		return more.aim
	end
	local aim = Turn(1, { back = false, aim = "new" })
	T.eq(type(win.padFirst), "function", "win.padFirst")
	-- (Daylight UI asks it of a window that is on the screen, never before: Pad.lua:1310-1312, 1382-1399, 1426-1441.)
	win:Show()
	T.ok(win.padFirst() == aim, "opened: on its aim")
	win:Hide()
	win:Show()
	T.ok(win.padFirst() == aim, "hidden by a fight and back: on it once more")
	local function Sent(where, what)
		local to = w.settled[#w.settled]
		T.ok(win.padFirst() == where, what .. ": where it starts")
		T.ok(to ~= nil and (to[1] == nil or to[1] == where), what .. ": sent there")
		w.settled = {}
	end
	w.settled = {}
	aim = Turn(4, { back = true, last = true, aim = "grid" })
	Sent(aim, "page 3")
	Turn(3, { back = true })
	Sent(ButtonOf(win, "Next"), "page 2 without an aim")
	Turn(4, { back = true, last = true })
	Sent(ButtonOf(win, "Finish"), "the last page without one")
end)

-- FAULT: one of the library's parts called without asking for it (an older GloweyLib or Guide.lua hasn't all of them): no window at all.
T.case("C19 without one of the library's parts: the window all the same, and no error", function()
	for _, without in ipairs({ "Host.Window", "Host.Scaled", "Host.Chrome", "Pad", "Pad.Follow", "Pad.Settle", "Items" }) do
		for _, o in ipairs({ { without = without }, { without = without, alone = true } }) do
			local at = without .. (o.alone and " missing, without Daylight UI" or " missing")
			local w = World(o)
			local win, did = w.Window()
			T.ok(S[win] ~= nil, at .. ": the window")
			local grid = w.cards.Grid(Nothing)
			for _, p in ipairs({ PAGES[1], PAGES[4] }) do
				grid.Fill(win.page, p[3], 558, p[2])
				win.SetPage(Page({ back = p == PAGES[4], last = p == PAGES[4] }))
				win:Show()
			end
			Press(ButtonOf(win, "Finish"))
			Press(w.closers[1])
			T.eq(table.concat(did, " "), "next close", at .. ": its presses")
		end
	end
end)

-- ---- Amendment 2 -------------------------------------------------------------------------------------------------------------
-- FAULT: a line of a name drawn while the other has no room (half a name, and that half can be another item's whole one); a line that stays
-- from the name drawn before it; the wall's names in English while the client has its own (C5 can't tell: there each word has its own line).
T.case("C20 a name on two lines is drawn whole or not at all, and what is beside it stays", function()
	local LONG, SHORT, TWO = "Ungewoehnlichlangername", "Kurz", { "Kurzname", "Harnisch" }
	-- The page, the card, the item its name is of, that name's two lines in English, and what else stands there.
	local plays = {
		{ PAGES[2], "old", 4455, { "Raptor Hide", "Harness" }, { "90/6 Raptor Hide", "81/4 Heavy Leather", "8/2 Fine Thread" } },
		{ PAGES[1], "standard", 4455, { "Raptor Hide", "Harness" }, { "81 / 96", "8 / 48" } },
		{ PAGES[3], "wall", 4461, { "Raptor", "Hide" }, { "54" } },
	}
	-- What the client calls the item (nil: it has no name yet) and the lines that have to be there: none where one of them has no room.
	local names = { { nil, "English" }, { SHORT .. " " .. LONG, {} }, { nil, "English" }, { LONG .. " " .. SHORT, {} }, { nil, "English" },
		{ TWO[1] .. " " .. TWO[2], TWO }, { nil, "English" } }
	Each(function(o, where)
		for _, play in ipairs(plays) do
			local p, key, item, english, beside = unpack(play)
			local w, name, grid = World(o), nil, nil
			ITEMS = function(id) return id == item and name or nil end     -- (the client names this one alone)
			for i = 1, #names do
				name = names[i][1]
				grid = w.Fill(p[3], p[2], grid)
				grid.Set(nil, nil, nil)
				local at, there = ("%s, %s, %s, name %d (%s)"):format(where, p[1], key, i, name or "none"), {}
				for _, c in ipairs(p[3]) do
					if c.key == key then for _, fs in ipairs(Texts(c, grid.Button(key))) do there[Words(S[fs].text)] = true end end
				end
				local want = {}
				for _, text in ipairs(name and names[i][2] or english) do want[text] = true end
				-- (Whole texts: a list that has the full name on a line of its own is another matter.)
				for _, text in ipairs({ english[1], english[2], SHORT, LONG, TWO[1], TWO[2] }) do
					T.eq(there[text] == true, want[text] == true, ("%s: a line that is \"%s\""):format(at, text))
				end
				for _, text in ipairs(beside) do T.eq(there[text], true, ("%s: \"%s\" beside it"):format(at, text)) end
			end
		end
	end)
end)

-- FAULT: a first card with a row more than the one whose place it takes: Daylight UI asks a page's height once, as it builds it
-- (InstallerSteps.lua:1011-1013), so what is filled again later is cut off at the window's edge.
T.case("C21 page 1 filled again on its own frame with the other first card: as high, each card where it was, nothing new made", function()
	Each(function(o, where)
		local w = World(o)
		local grid, page, height = w.Fill(PAGES[1][3], 2)
		local place = {}
		Cards(grid, PAGES[1][3], function(c, card) place[c.key] = Where(card, page) end)
		for i = 1, 4 do
			local p, before = PAGES[i % 2 + 1], #MADE
			local at = ("%s, filled again %d, %s"):format(where, i, p[1])
			T.eq(N(grid.Fill(page, p[3], 558, p[2])), N(height), at .. ": the page's height")
			grid.Set(nil, nil, nil)
			T.ok(Find(grid.Button("old"), p[3][1].name) ~= nil, at .. ": its first card")
			Cards(grid, p[3], function(c, card) T.eq(Where(card, page), place[c.key], at .. ": " .. c.key .. ", its place and size") end)
			local frames = 0
			for n = before + 1, #MADE do if FRAMES[S[MADE[n]].kind] then frames = frames + 1 end end
			T.eq(frames, 0, at .. ": new frames")
			if i > 1 then T.eq(#MADE - before, 0, at .. ": new widgets, both drawn before") end
		end
	end)
end)

-- ---- names the client doesn't have yet ---------------------------------------------------------------------------------------
-- (Page 1's pictures have items by name. A card's line is written once each time the card is drawn.)
local function Ware(id) return "Ware" .. id end
local function Drawing(fs)
	local n, was = 0, DO.SetText
	DO.SetText = function(o, ...)
		if o == fs then n = n + 1 end
		return was(o, ...)
	end
	return function()
		local got = n
		n = 0
		return got
	end, function() DO.SetText = was end
end
-- Page 1 filled with no name known: play(w, grid, page, Draws) with how often it was drawn since last asked.
local function Unnamed(o, play)
	local w = World(o)
	local grid, page = w.Fill(PAGES[1][3], 2)
	local Draws, Stop = Drawing(Find(grid.Button("old"), PAGES[1][3][1].line))
	local ok, err = pcall(play, w, grid, page, Draws)
	Stop()
	if not ok then error(err, 0) end
end
-- The items named on page 1 in English and in the client's own: { [item] = true } each, and how many.
local function OnPage(grid)
	local english, own, n, m = {}, {}, 0, 0
	Cards(grid, PAGES[1][3], function(c, card)
		local e, k = Named(c, card)
		for id in pairs(e) do if not english[id] then english[id], n = true, n + 1 end end
		for id in pairs(k) do if not own[id] then own[id], m = true, m + 1 end end
	end)
	return n, m, english
end

-- FAULT: RequestLoadItemDataByID by hand; a request for each card that names the item; every item of the samples asked for, named or not;
-- asked for again at each Set or each Fill of the page.
T.case("C22 a name the client hasn't is asked for once, through ns.Items; none when it has them all", function()
	Each(function(o, where)
		Unnamed(o, function(w, grid, page)
			local n, _, english = OnPage(grid)
			local asked = {}
			T.ok(n > 0, where .. ": (English names on the page)")
			for _, id in ipairs(w.wants) do
				T.ok(not asked[id], where .. ": item " .. id .. " asked for once")
				asked[id] = true
			end
			for id in pairs(english) do T.ok(asked[id], where .. ": item " .. id .. ", drawn in English, is asked for") end
			local before = #w.wants
			grid.Set({ old = true }, nil, "picked")
			grid.Fill(page, PAGES[1][3], 558, 2)
			T.eq(#w.wants, before, where .. ": drawn again while it waits: nothing asked for anew")
			w.Clean(where)
		end)
		local w = World(o)
		ITEMS = Ware
		for _, p in ipairs(PAGES) do w.Fill(p[3], p[2]) end
		w.Restyle()
		T.eq(#w.wants, 0, where .. ": every name there: nothing asked for")
		T.eq(w.Waits(), 0, where .. ": nor waited for")
	end)
end)

-- FAULT: a redraw at each answer; none at the last; the picks forgotten by it; the answers after it drawing the page once more.
T.case("C23 one redraw, as the last name comes, with what was picked", function()
	Each(function(o, where)
		Unnamed(o, function(w, grid, _, Draws)
			grid.Set(nil, nil, "off")
			local list = { unpack(w.wants) }
			T.ok(#list > 1, where .. ": (several names missing)")
			Draws()
			ITEMS = Ware
			for i = 1, #list - 1 do w.Answer(list[i], true) end
			T.eq(Draws(), 0, where .. ": not before the last")
			w.Answer(list[#list], true)
			T.eq(Draws(), 1, where .. ": once with the last")
			local english, own = OnPage(grid)
			T.ok(english == 0 and own > 0, where .. ": the client's names on the cards")
			T.eq(S[grid.Button("old")].enabled, false, where .. ": still off")
			T.eq(#w.wants, #list, where .. ": nothing asked for after that")
			T.eq(w.Waits(), 0, where .. ": nothing waits")
			w.Clean(where)
		end)
	end)
end)

-- FAULT: no Drop on hide (a page closed is drawn at each answer); asked for never again after it.
T.case("C24 hidden: its waits let go; shown again, what is still missing is asked for, what came is drawn", function()
	Each(function(o, where)
		Unnamed(o, function(w, grid, page, Draws)
			local n = #w.wants
			T.ok(w.Waits() > 0, where .. ": (it waits)")
			Draws()
			page:Hide()
			T.eq(w.Waits(), 0, where .. ": hidden: no wait")
			T.eq(Draws(), 0, where .. ": nor drawn")
			page:Show()
			T.eq(w.Waits(), n, where .. ": shown, no name yet: they are waited for again")
			page:Hide()
			ITEMS = Ware
			local before = #w.wants
			Draws()
			page:Show()
			T.eq(Draws(), 1, where .. ": shown, the names there meanwhile: drawn once")
			local english, own = OnPage(grid)
			T.ok(english == 0 and own > 0, where .. ": with them")
			T.eq(#w.wants, before, where .. ": and nothing asked for")
		end)
	end)
end)

-- FAULT: `if not success then return end` (the last answer a failed one, and the names that came are never drawn); a failed one asked for
-- at once again, without end.
T.case("C25 a failed load ends its wait: its English name stays, the others are drawn, and it isn't asked for again", function()
	Each(function(o, where)
		Unnamed(o, function(w, grid, _, Draws)
			local list = { unpack(w.wants) }
			Draws()
			for _, id in ipairs(list) do w.Answer(id, false) end
			T.eq(#w.wants, #list, where .. ": all failed: none asked for again")
			T.eq(w.Waits(), 0, where .. ": nothing waits")
			T.ok(Draws() <= 1, where .. ": at most one redraw")
			local english, own = OnPage(grid)
			T.ok(english > 0 and own == 0, where .. ": the English names stay")
		end)
		Unnamed(o, function(w, grid, _, Draws)
			local list = { unpack(w.wants) }
			local failed = list[#list]
			ITEMS = function(id) return id ~= failed and Ware(id) or nil end
			Draws()
			for _, id in ipairs(list) do w.Answer(id, id ~= failed) end
			T.eq(Draws(), 1, where .. ": the last one failed: drawn once")
			local _, own = OnPage(grid)
			T.ok(own > 0, where .. ": with the names that came")
			T.eq(#w.wants, #list, where .. ": the failed one isn't asked for again")
			T.eq(w.Waits(), 0, where .. ": nor waited for")
		end)
	end)
end)

-- FAULT: `stale = false` after root:Show(): its OnShow draws the page a second time inside the first.
T.case("C26 another look while there is no page: the next page is drawn once", function()
	local w = World({})
	ITEMS = Ware
	local grid, page = w.Fill(PAGES[1][3], 2)
	local Draws, Stop = Drawing(Find(grid.Button("old"), PAGES[1][3][1].line))
	local ok, err = pcall(function()
		grid.Fill(nil, PAGES[1][3], 558, 2)
		w.Restyle()
		Draws()
		grid.Fill(page, PAGES[1][3], 558, 2)
		T.eq(Draws(), 1, "filled: drawn once")
	end)
	Stop()
	if not ok then error(err, 0) end
end)

return T.done()
