-- The professions menu and the Professions page.
-- Since 3.0.2 your professions are chips across the title bar (WindowChips.lua). Since 5.4.0 (owner,
-- 2026-12-10) the bar's "more" chip, the header's name and the Blizzard Layout's portrait open the
-- Professions page (Menu.ProfessionsPage, below: the game's own professions book as a page of the
-- window), which holds what the "more" menu held (alts, cooldowns, tracking, Camping, Gathering,
-- Disenchant). The dropdown here is left only for the "+N" chip: the professions the title bar had
-- no room for (Menu.Open's `which`, a set). Link to Chat and Unlearn are behind a right-click on a
-- profession's chip (or on its row here; a controller's Y), and Unlearn also on the page's X.
-- The chips and the rows are the same entries (Menu.Entries) and open a profession the same way
-- (PlaceCaster). It opens over the window, under the header and inside the window's bounds.
--   A profession opens by its own spell, cast through a secure button laid over its row, as the
--   game's own profession tabs do it ("Opening a profession", below).
--   Each of your professions has a "more" button (and a right-click, and a controller's Y) with
--   Link to Chat and Unlearn, so neither is said only in a tooltip.
-- It is built the way DaylightUI builds its own dropdown (DaylightUI/Options/Widgets.lua:2652-2666:
-- a catcher over the screen with the menu its child, told to the controller as a popup with
-- Pad.Popup), so a press anywhere else, B or picking a row closes it. Unlike that one, the catcher
-- takes no clicks: a press elsewhere closes the menu and still reaches what was pressed. Its catcher is one strata
-- under that dropdown's (Build), so the "more" menu, which is that dropdown, opens wholly over it.
-- Also here: the pages the menu opens that aren't a tab (an alt's recipes, a gathering profession,
-- the camping page), and unlearning a profession.
local _, ns = ...
if not ns.ok then return end

local API = ns.API
local Doc, Calc = ns.Doc, ns.Calc
local State = ns.WinState
local S = ns.state
local L, Plural = ns.L, ns.Plural
local Color, Text, DiffColor = Doc.Color, Doc.Text, Doc.DiffColor
local Pad = ns.Pad
local W = ns.Win
local Wash = W.Wash

local Menu = {}
ns.WinMenu = Menu

local ENTRY = 34          -- a two-line row (the grid's)
local CAMP_ICON = 279981  -- the Basic Campfire Kit's icon, for the camping page
Menu.CAMP_ICON = CAMP_ICON

local catcher, menu, body, list, thumb
local listed                    -- which of your professions the open menu lists: true (all), a set
                                -- by the game's skill line (and W.CAMP), or nil (none)
-- The menu's look: DaylightUI's shell, its background fully solid. It lies over the window's page,
-- and none of that may show through it, whatever the window opacity is set to.
local LOOK = { bgAlpha = 1, noBevel = true }
local rows = {}
local used, y = 0, 0
local scroll, tall = 0, 0       -- how far the list is scrolled, how tall it is in all
local widest = 0                -- the longest line drawn, for the menu's width
local menuPad                   -- its stand-in scroll frame for a controller's right stick
local stickMoving = false
local Paint

-- The list as the thumb's grip sees it (Host.Grip): dragged or its track clicked, it scrolls the
-- rows as the wheel does.
local gripCtl = {
	range = function() return math.max(0, tall - (list and list:GetHeight() or 0) + 8) end,
	at = function() return scroll end,
	set = function(v)
		v = math.max(0, math.floor(v + 0.5))
		if v == scroll then return end
		scroll = v
		Paint()
	end,
}

-- (Your professions as entries, the menu's parts and the tracking list are each asked several
-- times a draw (the chips, the side tabs, the window's size, the menu), and each asks the game
-- again. Kept for one frame, and thrown away as a draw of the window or the menu starts
-- (Menu.Fresh), so what a click changed is always read anew. key: the state an answer goes by.)
local drawn, drawnAt = {}, nil
local function Drawn(what, key, fn)
	local now = GetTime()
	if drawnAt ~= now then drawn, drawnAt = {}, now end
	local e = drawn[what]
	if e and e[1] == key then return e[2] end
	local v = fn()
	drawn[what] = { key, v }
	return v
end
function Menu.Fresh() drawn = {} end

-- ---------------------------------------------------------------------------------------------
-- Your professions
-- ---------------------------------------------------------------------------------------------

-- Your professions now: { name, icon, skill, max, line, game, crafts, spell }, those with recipes
-- first. line: the data's skill line (the game's own when the data doesn't cover it); game: the
-- game's line, the one OpenTradeSkill takes; crafts: the data has recipes for it; spell: the spell
-- that opens its recipe window (OpenSpell). The rest (Herbalism, Skinning, Fishing) have no trade
-- skill window: a press on one shows its own page (GatherPage).

-- The spell that opens a profession's recipe window: the first of its spells in the spellbook,
-- when the game says that one shows a crafting window. It is what the game's own profession tabs
-- read and cast (Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:42-65: GetProfessionInfo's
-- spellOffset, C_SpellBook.GetSpellBookItemInfo(spellOffset + 1, Enum.SpellBookSpellBank.Player)
-- .spellID, C_TradeSkillUI.CanTradeSkillShowCraftingUI(spellID); Blizzard_ProfessionsTemplates/
-- Blizzard_ProfessionsTemplates.lua:965-971 casts it). Nil when the game has none to offer.
local function OpenSpell(offset)
	if type(offset) ~= "number" then return nil end
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	if not (C_SpellBook and C_SpellBook.GetSpellBookItemInfo and bank ~= nil) then return nil end
	if not (C_TradeSkillUI and C_TradeSkillUI.CanTradeSkillShowCraftingUI) then return nil end
	local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, offset + 1, bank)
	local spell = ok and type(info) == "table" and info.spellID or nil
	if type(spell) ~= "number" then return nil end
	local got, can = pcall(C_TradeSkillUI.CanTradeSkillShowCraftingUI, spell)
	return got and can == true and spell or nil
end

function W.MyProfessions()
	local out = {}
	if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return out end
	local all = { GetProfessions() }
	for i = 1, 7 do
		local index = all[i]
		if index then
			local ok, name, icon, skill, max, numSpells, spellOffset, line = pcall(GetProfessionInfo, index)
			if ok and name then
				local data = ns.DataLine(line, name)
				-- (slot: its place in GetProfessions' answer, 1 and 2 the primary ones; spells: how many
				-- spellbook items it has after spellOffset, the Professions page's castables.)
				out[#out + 1] = { name = name, icon = icon, skill = skill or 0, max = max or 0, line = data or line,
					game = line, crafts = data ~= nil, offset = spellOffset, index = index, primary = i <= 2,
					slot = i, spells = tonumber(numSpells) or 0, spell = OpenSpell(spellOffset) }
			end
		end
	end
	-- (In the game's own order, owner 2026-12-10: GetProfessions' answer, the two primary ones and
	-- then the secondary ones as this client lists them, as Blizzard's profession tabs are set up:
	-- Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:3-21 RefreshRightTabs, prim1, prim2,
	-- sec1..sec5. Was: crafting ones first, by name, since 3.0.0.)
	table.sort(out, function(a, b) return a.slot < b.slot end)
	return out
end
local MyProfessions = W.MyProfessions

-- ---------------------------------------------------------------------------------------------
-- Unlearning a primary profession
-- ---------------------------------------------------------------------------------------------
-- As the game's professions book does it: its Unlearn button (the red X on a primary profession's
-- card, Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:63-68) shows StaticPopup
-- "UNLEARN_SKILL", whose Unlearn calls AbandonSkill(skillLine) and stays off until the player types
-- the word UNLEARN_SKILL_CONFIRMATION ("UNLEARN", compared upper-cased: Blizzard_StaticPopup_Game/
-- Mainline/GameDialogDefs.lua:1106-1142, StaticPopup.lua:140-144, Blizzard_SharedXML/StringUtil.lua:
-- 1-7). We ask in a box of our own (owner, 2026-12-10: an addon showing a game popup spreads taint to
-- it), with the same safety: Unlearn is off until the word is typed. With the game's controller
-- interface on, where the game asks for a button sequence instead (UNLEARN_SKILL_GAMEPAD, :1144-1163,
-- picked by InputUtil.IsGamepadUIEnabled() at Blizzard_ProfessionsBook.lua:66), Unlearn is pressed
-- twice. The call: C_SkillInfo.AbandonSkill(skillLineID) (SkillInfoDocumentation.lua:11-19: no
-- restriction but AllowedWhenUntainted arguments, not protected; the game's own popup calls it with
-- no fight check, so neither do we). Only the two primary professions: the book offers none for
-- Cooking, First Aid and Fishing. Once the game drops it (SKILL_LINES_CHANGED, below; never the
-- game's "Professions.SkillAbandoned" event), what we kept of it goes too (Forgotten).

local unlearning        -- the profession just unlearned, until the game says it's gone

local function Abandon() return (C_SkillInfo and C_SkillInfo.AbandonSkill) or _G.AbandonSkill end

-- The profession is gone from your list: its saved skill, recipes, queue entries
-- and reminders are forgotten, and the window shows another page.
local function Forgotten(p)
	if ns.Store then ns.Store.ForgetProfession(p.line) end
	if ns.Queue then ns.Queue.ForgetLine(p.line) end
	if ns.Tips and ns.Tips.ForgetLine then ns.Tips.ForgetLine(p.line) end
	if W.gather == p.game then W.gather = nil end
	if S.line == p.line then
		S.recipe = nil
		if ns.Where then ns.Where.ForgetKnown() end
	end
	local last = ns.Window and ns.Window.Last and ns.Window.Last()
	if last and last.line == p.line then last.line = nil end
	if last and last.gather == p.game then last.gather = nil end
	if ns.Shop then ns.Shop.Refresh() end
	ns.Changed()
end

-- The game's word to type (its own string, so it is the word of the client's language), else the
-- English one.
local function UnlearnWord()
	local w = rawget(_G, "UNLEARN_SKILL_CONFIRMATION")
	return type(w) == "string" and w ~= "" and w or "UNLEARN"
end
Menu.UnlearnWord = UnlearnWord

-- Whether the box's text is the word, as the game compares it (strupper on both: StringUtil.lua:1-3).
function Menu.WordMatches(text, word)
	return type(text) == "string" and text:upper() == (word or UnlearnWord()):upper()
end

local box
local function UnlearnBox()
	if box then return box end
	local f = CreateFrame("Frame", "DaylightRecipesUnlearn", UIParent)
	f:SetSize(300, 200)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:Hide()
	-- (Solid whatever the window opacity, dressed again after a look change: Host.Skin.)
	ns.Host.Skin(f, { bgAlpha = 1 })
	f.title = Text(f, "head")
	f.title:SetPoint("TOP", f, "TOP", 0, -18)
	f.title:SetWidth(268)
	f.title:SetWordWrap(true)
	f.what = Text(f, "body")
	f.what:SetPoint("TOP", f.title, "BOTTOM", 0, -12)
	f.what:SetWidth(268)
	f.what:SetWordWrap(true)
	f.what:SetJustifyH("CENTER")
	f.ask = Text(f, "small")
	f.ask:SetPoint("TOP", f.what, "BOTTOM", 0, -10)
	f.ask:SetWidth(268)
	f.ask:SetWordWrap(true)
	f.ask:SetJustifyH("CENTER")
	f.word = API.Input(f, { maxLetters = 32, onChange = function() if f.Check then f.Check() end end })
	f.word:SetSize(160, 24)
	f.word:SetPoint("TOP", f.ask, "BOTTOM", 0, -8)
	f.yes = API.Button(f, L["Unlearn"], 26)
	f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 18)
	f.no = API.Button(f, L["Cancel"], 26)
	f.no:SetWidth(110)
	f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 18)
	f.no:SetScript("OnClick", function() f:Hide() end)
	-- (Enter in the box presses Unlearn when it is on, Escape closes the box: the game's popup's
	-- EditBoxOnEnterPressed / EditBoxOnEscapePressed, GameDialogDefs.lua:1121-1134.)
	f.word:SetScript("OnEnterPressed", function() if f.matched then f.yes:Click() end end)
	f.word:SetScript("OnEscapePressed", function() f:Hide() end)
	f:SetScript("OnHide", function()
		f.word:SetText("")
		f.word:ClearFocus()
		f.go, f.armed, f.matched = nil, nil, nil
	end)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "DaylightRecipesUnlearn") end
	-- A controller: the cursor starts on Cancel (the safe answer), B is Cancel (Guide.lua's Pad).
	f.padFirst = function() return f.no end
	Pad.Follow(f, function() f:Hide() end)
	box = f
	return f
end

-- The Unlearn button's state: on once the word is typed; with the controller interface on, also
-- before it, its first press asking for a second.
local function CheckBox(f)
	f.matched = Menu.WordMatches(f.word:GetText(), UnlearnWord())
	local pad = Pad.On()
	f.yes.text:SetText(f.armed and not f.matched and L["Press Again to Unlearn"] or L["Unlearn"])
	f.yes:SetWidth(math.max(110, math.ceil(f.yes.text:GetStringWidth() or 0) + 24))
	-- (Unlearn ends 6 left of the middle and keeps 16 clear of the edge: longer words for it widen
	-- the box rather than run out of it.)
	f:SetWidth(math.max(300, 2 * (f.yes:GetWidth() + 6) + 32))
	f.yes.SetOff(not (f.matched or pad))
end

-- Unlearn profession p (W.MyProfessions' entry): our box, and AbandonSkill on its Unlearn. Opens
-- nothing for a profession that isn't a primary one or a client without the call.
function Menu.Unlearn(p)
	local abandon = Abandon()
	if not (p and p.primary) or type(abandon) ~= "function" then return end
	local f = UnlearnBox()
	local function Go()
		f:Hide()
		-- (Its trade skill open: closed first, as the game's book is when it unlearns.)
		if S.mode == "win" and S.line == p.line and ns.Take then ns.Take.Close() end
		unlearning = p
		local ok = pcall(abandon, p.game)
		if not ok then unlearning = nil end
	end
	f.Check = function() CheckBox(f) end
	f.go, f.armed = Go, nil
	-- (The title names the profession and the skill that would be lost: "Unlearn Skinning (225 /
	-- 225)". Nothing is unlearned until Unlearn is pressed with the word typed; Cancel, Escape and B
	-- leave everything as it is.)
	local named = (p.max or 0) > 0 and ("%s (%d / %d)"):format(p.name, p.skill or 0, p.max) or p.name
	f.title:SetText(L["Unlearn %s"]:format(named))
	ns.Host.Ink(f.title, "VALUE")
	f.what:SetText(L["Unlearn %s? Its skill and every %s recipe you know are lost. Relearning starts at skill 1."]:format(p.name, p.name))
	ns.Host.Ink(f.what, "WARN")
	local word = UnlearnWord()
	f.ask:SetText(L["Type %s to confirm."]:format(Doc.Hex(API.Accent()) .. word .. "|r"))
	ns.Host.Ink(f.ask, "TEXT")
	f.yes:SetScript("OnClick", function()
		-- (The word read again as the press comes: nothing unlearns on a state left from before.)
		CheckBox(f)
		if f.matched then return Go() end
		-- (Controller: the first press asks for the second.)
		if Pad.On() then
			if f.armed then return Go() end
			f.armed = true
			CheckBox(f)
		end
	end)
	f.word:SetText("")
	CheckBox(f)
	local h = 18 + math.ceil(f.title:GetStringHeight()) + 12 + math.ceil(f.what:GetStringHeight()) + 10
		+ math.ceil(f.ask:GetStringHeight()) + 8 + 24 + 20 + 26 + 18
	f:SetHeight(h)
	local owner = W.win and W.win:IsVisible() and W.win or nil
	f:ClearAllPoints()
	if owner then
		f:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
		f:SetPoint("CENTER", owner, "CENTER", 0, 0)
	else
		f:SetScale(1)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
	f:Show()
	-- (The keyboard goes to the box, as the game's popup focuses its own: GameDialogDefs.lua:1116.)
	if not Pad.On() then f.word:SetFocus() end
end
Menu.UnlearnBox = function() return box end

-- A profession's "more" menu: Link to Chat (one with recipes), Unlearn (a primary one).
local function MoreMenu(owner, p)
	local keys, words = {}, { link = L["Link to Chat"], unlearn = L["Unlearn"] }
	if p.crafts then keys[#keys + 1] = "link" end
	if p.primary then keys[#keys + 1] = "unlearn" end
	if #keys == 0 then return end
	Menu.HideCaster()
	API.Menu(owner, keys, words, nil, function(key)
		if key == "link" then
			Menu.Close()
			ns.Window.LinkProfession(p.line, p.game)
		elseif key == "unlearn" then
			Menu.Close()
			Menu.Unlearn(p)
		end
	end, nil, { atCursor = true })
end

-- The game took it off your professions: forgotten here too, and the window stays up on what's
-- left (it closes with a trade skill otherwise).
local unlearnEvents = CreateFrame("Frame")
unlearnEvents:RegisterEvent("SKILL_LINES_CHANGED")
unlearnEvents:SetScript("OnEvent", function()
	local p = unlearning
	if not p then return end
	for _, q in ipairs(MyProfessions()) do
		if q.game == p.game then return end
	end
	unlearning = nil
	Forgotten(p)
	C_Timer.After(0.1, function()
		if W.win and not W.win:IsShown() then W.win:Show() end
		ns.Window.Render()
	end)
end)

-- ---------------------------------------------------------------------------------------------
-- The menu's rows
-- ---------------------------------------------------------------------------------------------

-- ---------------------------------------------------------------------------------------------
-- Opening a profession
-- ---------------------------------------------------------------------------------------------
-- The game's own profession tabs never ask for a profession by its skill line: each casts the
-- profession's spell (ProfessionsLargeRightTabMixin:CastProfessionSpell, Blizzard_ProfessionsTemplates/
-- Blizzard_ProfessionsTemplates.lua:965-971, C_SpellBook.CastSpellBookItem). This menu asked by line
-- (C_TradeSkillUI.OpenTradeSkill, TradeSkillUIDocumentation.lua:1113-1126), and Cooking and First
-- Aid did not open from it. So a row opens its profession the game's way. Casting a spell is
-- protected, so addon code can't do it from a click of its own: a secure button
-- (SecureActionButtonTemplate, type1 "spell": SECURE_ACTIONS.spell casts it by ID,
-- Blizzard_FrameXML/SecureTemplates.lua:396-405) lies over the row under the mouse and takes the
-- click. Out of a fight it is the row's (or chip's, tab's) child, one level over it, as Blizzard's
-- windows hold their secure spell buttons (PlaceCaster, 2026-12-10); back on UIParent when put
-- away and as a fight starts, and placed, sized, shown, hidden and given its spell out of a fight only. In a
-- fight it is away (put away as the fight starts) and the row's own click asks by line, as
-- before. A row whose profession is the one open has no spell to cast (casting it again would
-- close it): its own click shows its recipes.
-- A right-click on it opens the row's More menu and a Shift-click links the profession, as on the
-- row; it leaves the row's More button free.

local caster
local PlaceCaster

-- A plain press that reached a control a spell opens (W11, 2026-12-09: the owner's Cooking and First
-- Aid screenshots, cause not found offline): what the secure button was doing then, kept in the saved
-- variables (DaylightRecipesDB.castNotes, the last 8), so the next look at them names the cause:
-- shown = false (it was not over the control), or age near 0 (it came during the press: the mouse
-- arrived and pressed in one frame). Only in a build run from the source folder (its .toc version is
-- the packager's "@project-version@", replaced in every release): a release writes nothing.
local DEV
-- (A build run from the source folder: its .toc's version is still the packager's token.)
function Menu.DevBuild(v) return type(v) == "string" and v:sub(1, 1) == "@" end
do
	local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or rawget(_G, "GetAddOnMetadata")
	local ok, v = false, nil
	if type(meta) == "function" then ok, v = pcall(meta, "DaylightRecipes", "Version") end
	DEV = ok and Menu.DevBuild(v)
end
Menu.DEV = DEV

local function Box(f)
	if type(f) ~= "table" or type(f.GetRect) ~= "function" then return nil end
	local ok, l, b, w, h = pcall(f.GetRect, f)
	local okS, s = pcall(f.GetEffectiveScale, f)
	if not (ok and okS and type(l) == "number" and type(s) == "number") then return nil end
	return ("%d,%d %dx%d @%.2f"):format(l * s, b * s, w * s, h * s, s)
end

-- A press on the Recipes Window in a source-folder build (owner report 2026-12-10, the title bar's
-- chips "still don't work" after the level-cap fix, cause not found offline): what the mouse was over
-- as the button went down (GetMouseFoci, each with its level, stratum and whether it takes clicks),
-- the window's level, and where the secure button was; then which handler took the press (kind
-- "took": the chip's own OnClick, or the secure button's PostClick). DaylightRecipesDB.pressNotes,
-- the last 12. A release writes nothing.
local function Path(f)
	if type(f) ~= "table" then return tostring(f) end
	local okN, n = pcall(f.GetName, f)
	if okN and n then return n end
	local tag = (f.chip and "chip:" .. tostring(f.entry and f.entry.name)) or (f.tabKind and "tab") or nil
	local okP, parent = pcall(f.GetParent, f)
	local okT, t = pcall(f.GetObjectType, f)
	return (okP and parent and Path(parent) or "?") .. ">" .. (tag or (okT and t or "?"))
end
function Menu.PressNote(kind, what)
	if not DEV then return end
	local db = rawget(_G, "DaylightRecipesDB")
	if type(db) ~= "table" then return end
	local notes = type(db.pressNotes) == "table" and db.pressNotes or {}
	db.pressNotes = notes
	local okT, at = pcall(time)
	local n = { kind = kind, at = okT and at or nil, what = what }
	if kind == "down" then
		local foci = type(GetMouseFoci) == "function" and GetMouseFoci() or {}
		n.foci = {}
		for i, f in ipairs(type(foci) == "table" and foci or {}) do
			if i > 6 then break end
			local okL, lv = pcall(f.GetFrameLevel, f)
			local okS, st = pcall(f.GetFrameStrata, f)
			local okC, cl = pcall(f.IsMouseClickEnabled, f)
			n.foci[#n.foci + 1] = ("%s %s/%s click=%s"):format(Path(f), okS and tostring(st) or "?", okL and tostring(lv) or "?", okC and tostring(cl) or "?")
		end
		local win = rawget(_G, "DaylightRecipesWindow")
		n.win = win and (tostring(win:GetFrameStrata()) .. "/" .. tostring(win:GetFrameLevel())) or nil
		local c = caster
		n.caster = c and ("%s row=%s %s/%s over=%s spell=%s %s mouse=%s click=%s motion=%s"):format(tostring(c:IsShown()), Path(c.row), tostring(c:GetFrameStrata()),
			tostring(c:GetFrameLevel()), tostring(c:IsShown() and c:IsMouseOver()), tostring(c:GetAttribute("spell")), tostring(Box(c)),
			tostring(c:IsMouseEnabled()), tostring(c:IsMouseClickEnabled()), tostring(c:IsMouseMotionEnabled())) or "none"
		-- (When it was last shown, when it last got the mouse, when the chip under it did, and when the
		-- times it was shown again since: shown again later than the chip got the mouse, under a mouse
		-- at rest, the game may never give it the mouse. Seconds before the press.)
		local now = GetTime()
		local function ago(t) return t and ("%.2f"):format(now - t) or "never" end
		if c then
			local okF, focus = pcall(c.IsMouseMotionFocus, c)
			n.timing = ("shown %s ago (%s shows since the chip got the mouse), entered %s ago, chip entered %s ago, focus=%s, alpha=%s, visible=%s, protected=%s"):format(
				ago(c.shownAt), tostring(c.shows or 0), ago(c.enteredAt), ago(c.row and c.row.enteredAt), okF and tostring(focus) or "?",
				tostring(c:GetEffectiveAlpha()), tostring(c:IsVisible()), tostring(c:IsProtected()))
		end
	end
	notes[#notes + 1] = n
	while #notes > 12 do table.remove(notes, 1) end
end

function Menu.CastNote(kind, r)
	if not DEV then return end
	local db = rawget(_G, "DaylightRecipesDB")
	if type(db) ~= "table" or type(r) ~= "table" then return end
	local notes = type(db.castNotes) == "table" and db.castNotes or {}
	db.castNotes = notes
	local c = caster
	local okT, at = pcall(time)
	notes[#notes + 1] = { kind = kind, at = okT and at or nil, cast = r.cast,
		shown = c ~= nil and c:IsShown() or false, overIt = c ~= nil and c.row == r or false,
		mouseOnIt = c ~= nil and c:IsShown() and c:IsMouseOver() or false,
		strata = c and c:GetFrameStrata(), level = c and c:GetFrameLevel(),
		age = c and c.placedAt and math.floor((GetTime() - c.placedAt) * 1000) or nil,
		itsStrata = r:GetFrameStrata(), itsLevel = r:GetFrameLevel(),
		box = c and Box(c), itsBox = Box(r) }
	while #notes > 8 do table.remove(notes, 1) end
end

-- The control the secure button covers takes no clicks while it is covered (its OnEnter, OnLeave
-- and tooltip stay): a press there reaches the secure button whichever of the two the game puts on
-- top. (Two frames at one level, as at the top level 10000 a raised window can reach, are in no
-- order the game documents; a stratum up put the secure button over windows opened later there.)
-- The game's own way for a frame lying over a secure one: the player frame's health bar, mouse
-- motion on and clicks off over PlayerFrame's secure unit button (Blizzard_UnitFrame/Mainline/
-- PlayerFrame.xml:196); CooldownViewer.lua:326-328, tooltips with clicks off. SetMouseClickEnabled
-- is restricted on protected frames only: the controls are ours and plain.
local shielded, shieldWas
local function Shield(r)
	if shielded == r then return end
	if shielded then pcall(shielded.SetMouseClickEnabled, shielded, shieldWas ~= false) end
	shielded, shieldWas = nil, nil
	-- (Off since 2026-12-10: in game the press over a covered control never reached the secure
	-- button: the owner's press notes, every press on a title bar chip with the chip's clicks off
	-- and the secure button shown over it, at a level above it, not the mouse's frame. With
	-- clicks off the press did nothing at all. The control takes its own press again, as before
	-- 2026-12-09 (eb7096a): its plain click opens what it can. Only a control turned off by an
	-- earlier build is given its clicks back, above.)
	local _ = r
end
Menu.Shielded = function() return shielded end

-- The look of what it covers, with the mouse on the secure button (which has taken the mouse from
-- it): a row's wash; a chip's own hover (r.hover: its light and its tooltip).
local function Hover(r, on)
	if not r then return end
	if r.hover then r.hover(r, on) else r.wash:SetShown(on) end
end

local parkDue = false
local function HideCaster()
	if not caster or InCombatLockdown() then return end
	local r = caster.row
	caster.row = nil
	if caster:IsShown() then caster:Hide() end
	-- (Off the control it covered: back on UIParent, PlaceCaster; a frame later, SecureOver.lua's
	-- Park says why. Placed again meanwhile: it stays where it was put.)
	if caster:GetParent() ~= UIParent and not parkDue then
		parkDue = true
		C_Timer.After(0, function()
			parkDue = false
			if not caster or InCombatLockdown() or caster:IsShown() or caster:GetParent() == UIParent then return end
			caster:ClearAllPoints()
			caster:SetParent(UIParent)
		end)
	end
	Shield(nil)
	Hover(r, false)
end
Menu.HideCaster = HideCaster
-- The mouse left control `r` (its OnLeave): the secure button over it goes when the mouse is not on
-- it either. (Its own OnLeave does that when it had the mouse; one the game put under the control,
-- level with it, never had it, and would stay behind over that spot.)
function Menu.LeftControl(r)
	if caster and caster.row == r and caster:IsShown() and not caster:IsMouseOver() then HideCaster() end
end
-- Away only when it is over one of these (is(row) true): the title bar's chips or the side tabs
-- going away leave it over the other's (the Blizzard Layout hides the chip bar at every drawing,
-- which put it away from over the side tab under a resting mouse: W11).
function Menu.HideCasterIf(is)
	local r = caster and caster.row
	if r and is(r) then HideCaster() end
end

local function Caster()
	if caster or InCombatLockdown() then return caster end
	caster = CreateFrame("Button", "DaylightRecipesMenuCast", UIParent, "SecureActionButtonTemplate")
	-- (On the release, whatever the player's "cast on key down" setting: SecureActionButton_OnClick,
	-- SecureTemplates.lua:802-811, reads useOnKeyDown first.)
	caster:RegisterForClicks("AnyUp")
	caster:EnableMouse(true)
	caster:SetAttribute("useOnKeyDown", false)
	caster:Hide()
	caster:HookScript("OnShow", function(self) self.shownAt = GetTime() self.shows = (self.shows or 0) + 1 end)
	caster:SetScript("OnEnter", function(self)
		self.enteredAt = GetTime()
		local r = self.row
		if r and r:IsShown() then Hover(r, true) end
	end)
	caster:SetScript("OnLeave", function() HideCaster() end)
	-- (However it goes away, its control takes its own clicks again.)
	caster:SetScript("OnHide", function() Shield(nil) end)
	-- (Before and after the game's own click handler, which casts the spell: the row is kept from
	-- before it, since the profession opening closes the menu and may do so before PostClick.)
	caster:SetScript("PreClick", function(self) self.clicked = self.row end)
	caster:SetScript("PostClick", function(self, button)
		local r = self.clicked
		self.clicked = nil
		Menu.PressNote("took", "secure " .. tostring(button) .. " " .. Path(r))
		if not r then return end
		if button == "RightButton" then
			if r.onRight then r.onRight(r) end
			return
		end
		if button ~= "LeftButton" then return end
		local p = r.prof
		local link = p and p.crafts and IsModifiedClick("CHATLINK")
		Menu.Close()
		-- (Linked once the game has it open: it opens a moment after the press.)
		if link then ns.Window.LinkOnceOpen(p.line) end
	end)
	-- (A fight starts: put away while that is still allowed, so the row's own click is what's left.
	-- It ends: back over the row the mouse still rests on, which gets no OnEnter of its own, so its
	-- next press casts again. W11)
	caster:RegisterEvent("PLAYER_REGEN_DISABLED")
	caster:RegisterEvent("PLAYER_REGEN_ENABLED")
	caster:SetScript("OnEvent", function(self, event)
		if event == "PLAYER_REGEN_ENABLED" then
			local r = self.afterFight
			self.afterFight = nil
			-- (Or the one the mouse came onto in the fight, when it could not be placed.)
			if not r then
				local foci = type(GetMouseFoci) == "function" and GetMouseFoci() or nil
				local f = type(foci) == "table" and foci[1] or nil
				if type(f) == "table" and f.cast and f.prof then r = f end
			end
			if r and r.cast and r:IsVisible() and r:IsMouseOver() then PlaceCaster(r) end
			return
		end
		local r = self.row
		self.row = nil
		self.afterFight = r
		self:Hide()
		-- (Off the window before the fight locks it: no protected child in combat. PlaceCaster.)
		self:ClearAllPoints()
		self:SetParent(UIParent)
		-- (Its control takes its own clicks again: in the fight its plain click is what's left.)
		Shield(nil)
		Hover(r, false)
	end)
	return caster
end

-- The secure button over row `r` (the part of it the list shows, left of its More button), set to
-- the row's spell; put away for a row with none.
-- r is a row of the menu or a chip of the title bar: anything with r.cast (the spell), r.prof,
-- r.wash, r.onRight, and optionally r.more (a button of its own to leave free) and r.castClip (a
-- frame it may be scrolled half out of: the menu's list).
Menu.PlaceCaster = function(r) PlaceCaster(r) end
PlaceCaster = function(r)
	-- (The mouse came onto a chip or side tab of a window raised to the level cap since it last
	-- looked (a raise by code): the window goes back under the cap first, so the control takes the
	-- press over its window, and the secure button can be one over it. Window.lua's Headroom; also in
	-- a fight, the window being no secure frame.)
	if type(r) == "table" and r.GetFrameLevel and W.Headroom and (r:GetFrameLevel() or 0) >= 10000 then W.Headroom() end
	if InCombatLockdown() then return end
	if not (r and r.cast and r:IsVisible()) then
		HideCaster()
		return
	end
	local b = Caster()
	if not b then return end
	local left, bottom, top = r:GetLeft(), r:GetBottom(), r:GetTop()
	if not (left and bottom and top) then
		HideCaster()
		return
	end
	local right = left + r:GetWidth()
	if r.more and r.more:IsShown() then
		local moreLeft = r.more:GetLeft()
		if moreLeft then right = math.min(right, moreLeft - 2) end
	end
	local clip = r.castClip
	if clip then
		local clipTop, clipBottom = clip:GetTop(), clip:GetBottom()
		if not (clipTop and clipBottom) then
			HideCaster()
			return
		end
		top, bottom = math.min(top, clipTop), math.max(bottom, clipBottom)
	end
	if top - bottom < 4 or right - left < 4 then
		HideCaster()
		return
	end
	if b.row and b.row ~= r then Hover(b.row, false) end
	-- (A child of the control it covers, one level over it: the way Blizzard's own Forever windows
	-- hold their secure spell buttons (the professions book's, inside its frame). Parented to
	-- UIParent it never got the mouse over a chip of the raised Recipes Window: the owner's press
	-- notes, 2026-12-10 (shown, mouse/click/motion on, level 5 over the chip's 4, never entered).
	-- Inside the window a frame one level up does take it: the owner's /fstack the same day, Daylight
	-- UI's corner frame (a child of the window, level 11) over the chips (4). Back on UIParent when
	-- put away and before a fight (PLAYER_REGEN_DISABLED, below), so the window is never a protected
	-- frame's parent in combat. Out of a fight only, like every change here.)
	if b:GetParent() ~= r then b:SetParent(r) end
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", left - r:GetLeft(), bottom - r:GetBottom())
	b:SetSize(right - left, top - bottom)
	b:SetFrameStrata(r:GetFrameStrata())
	b:SetFrameLevel(math.min(r:GetFrameLevel() + 1, 10000))
	b:SetAttribute("type1", "spell")
	b:SetAttribute("spell", r.cast)
	-- (Since when it has been over this one, for a plain press's note: Menu.CastNote's age.)
	if not (b:IsShown() and b.row == r) then b.placedAt = GetTime() end
	b.row = r
	b:Show()
	Shield(r)
end

-- The window drawn again (its side tabs, chips or menu rows filled anew, maybe elsewhere) under a
-- resting mouse: the secure button goes back over the row it covered, at its place now and with
-- what it casts now, in the same frame; put away when that row is gone, no longer under the mouse,
-- or casts nothing now. (Put away until the mouse moved again, a press there landed on the row's
-- own click: for Cooking or First Aid that showed their "Cast it from your spellbook" page in
-- place of their recipes. W11, 2026-12-09)
function Menu.Recast()
	if InCombatLockdown() or not caster then return end
	local r = caster.row
	if r and r.cast and r:IsVisible() and r:IsMouseOver() then
		PlaceCaster(r)
	else
		HideCaster()
	end
end

-- A plain click reached a row, chip or side tab that a spell opens (the secure button was not over
-- it as the press began: the mouse arrived and pressed in one frame, or it was put away): noted in
-- a build from the source folder (Menu.CastNote), and it goes over it now, so the next press casts.
-- True when it did. Out of a fight only.
function Menu.CastUnder(r)
	if InCombatLockdown() or type(r) ~= "table" or not r.cast or not r.IsVisible then return false end
	if not (r:IsVisible() and r:IsMouseOver()) then return false end
	Menu.CastNote("plain", r)
	PlaceCaster(r)
	return caster ~= nil and caster:IsShown() and caster.row == r
end

-- A controller's A on a profession's row: the same spell, through Daylight UI's secure key (the
-- window's padKeys, Window.lua). Nil for any other stop, and in a fight.
function Menu.PadCast(at)
	if InCombatLockdown() then return nil end
	if type(at) ~= "table" or type(at.cast) ~= "number" or not at.prof then return nil end
	if not (at.chip or Menu.Shown()) then return nil end
	return { type = "spell", spell = at.cast }
end

-- The game opened a profession (a row's spell, a controller's A, the spellbook): the menu has done
-- its work and closes.
local opened = CreateFrame("Frame")
opened:RegisterEvent("TRADE_SKILL_SHOW")
opened:SetScript("OnEvent", function()
	if Menu.Shown() then Menu.Close() end
end)

-- A controller's cursor on a row scrolled out of the list's sight: the list scrolls to it.
local function IntoView(r)
	if not Pad.On() then return end
	local top, bottom = r:GetTop(), r:GetBottom()
	local listTop, listBottom = list:GetTop(), list:GetBottom()
	if not (top and bottom and listTop and listBottom) then return end
	local by = 0
	if bottom < listBottom then by = listBottom - bottom + 4 elseif top > listTop then by = listTop - top - 4 end
	if by == 0 then return end
	local most = math.max(0, tall - list:GetHeight() + 8)
	local to = math.max(0, math.min(most, scroll + by))
	if to ~= scroll then
		scroll = to
		Paint()
	end
end

local function Row()
	used = used + 1
	local r = rows[used]
	if not r then
		r = CreateFrame("Button", nil, list)
		r.ground = r:CreateTexture(nil, "BACKGROUND")
		r.ground:SetAllPoints()
		r.edge = r:CreateTexture(nil, "ARTWORK")
		r.edge:SetWidth(2)
		r.edge:SetPoint("TOPLEFT")
		r.edge:SetPoint("BOTTOMLEFT")
		r.wash = Wash(r, "BORDER", 0.05)
		r.wash:SetAllPoints()
		r.wash:Hide()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(20, 20)
		r.icon:SetPoint("LEFT", r, "LEFT", 12, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = Text(r, "body")
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.sub = Text(r, "small")
		r.sub:SetJustifyH("LEFT")
		r.sub:SetWordWrap(false)
		r.bar = r:CreateTexture(nil, "ARTWORK")
		r.bar:SetHeight(2)
		r.barBack = r:CreateTexture(nil, "BORDER")
		r.barBack:SetHeight(2)
		-- "More": three dots, for the mouse what Y is for a controller and a right-click is for both.
		r.more = CreateFrame("Button", nil, r)
		r.more:SetSize(22, 22)
		r.more:SetPoint("RIGHT", r, "RIGHT", -6, 0)
		r.more.dots = {}
		for i = 1, 3 do
			local dot = r.more:CreateTexture(nil, "ARTWORK")
			dot:SetSize(2, 2)
			dot:SetPoint("CENTER", r.more, "CENTER", (i - 2) * 5, 0)
			r.more.dots[i] = dot
		end
		function r.more.Paint(over)
			local cr, cg, cb
			if over then cr, cg, cb = API.Accent() else cr, cg, cb = Color("LABEL") end
			for _, dot in ipairs(r.more.dots) do dot:SetColorTexture(cr, cg, cb, 1) end
		end
		r.more.Paint(false)
		r.more:SetScript("OnEnter", function(self) self.Paint(true) end)
		r.more:SetScript("OnLeave", function(self) self.Paint(false) end)
		r.more:SetScript("OnClick", function(self)
			if r.onRight then r.onRight(self) end
		end)
		-- (A controller reaches the same menu with Y on the row: no stop of its own.)
		Pad.Skip(r.more)
		r:SetScript("OnEnter", function(self)
			if self.onClick then self.wash:Show() end
			Pad.Into(self, menuPad)
			IntoView(self)
			PlaceCaster(self)
			if self.tip then
				GameTooltip:SetOwner(self, "ANCHOR_NONE")
				pcall(self.tip, GameTooltip)
				GameTooltip:Show()
				-- (Beside the menu, never over it: Tips.Place.)
				if ns.Tips and ns.Tips.Place then ns.Tips.Place(GameTooltip, self) end
			end
		end)
		r:SetScript("OnLeave", function(self)
			Menu.LeftControl(self)
			self.wash:Hide()
			if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
		end)
		r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		r:SetScript("OnClick", function(self, button)
			if button == "RightButton" then
				if self.onRight then self.onRight(self) end
				return
			end
			if self.onClick then self.onClick(self) end
		end)
		r.castClip = list
		-- A controller's Y: what a right-click does (Link to Chat, Unlearn).
		r.padMore = function(self) return self.onRight end
		rows[used] = r
	end
	r:ClearAllPoints()
	r:Show()
	return r
end

local function Note(fs)
	local w = fs:GetUnboundedStringWidth()
	if type(w) == "number" and w > widest then widest = w end
end

local function Heading(text)
	y = y + 8
	local r = Row()
	r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
	r:SetPoint("RIGHT", list, "RIGHT", 0, 0)
	r.icon:Hide()
	r.bar:Hide()
	r.barBack:Hide()
	r.sub:Hide()
	r.ground:Hide()
	r.edge:Hide()
	r.more:Hide()
	r.onClick, r.tip, r.onRight = nil, nil, nil
	r.cast, r.prof = nil, nil
	-- (A heading wraps onto more lines rather than being cut off, its row as tall as it.)
	r.name:ClearAllPoints()
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 14, -2)
	r.name:SetWidth(math.max(60, list:GetWidth() - 24))
	r.name:SetWordWrap(true)
	r.name:SetText(text)
	r.name:SetTextColor(Color("LABEL"))
	local h = math.max(18, math.ceil(r.name:GetStringHeight()) + 4)
	r:SetHeight(h)
	y = y + h + 2
end

-- o: icon, name, nameColor {r,g,b}, sub, value (0-1 for the bar), picked, onClick, onRight, tip,
-- cast (the spell that opens it: PlaceCaster) and prof (your profession it is)
local function Entry(o)
	local r = Row()
	r:SetHeight(ENTRY)
	r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
	r:SetPoint("RIGHT", list, "RIGHT", 0, 0)
	r.onClick, r.tip, r.onRight = o.onClick, o.tip, o.onRight
	r.cast, r.prof = o.cast, o.prof
	r.more:SetShown(o.onRight ~= nil)
	local x = 12
	if o.icon then
		r.icon:SetTexture(o.icon)
		r.icon:Show()
		x = 40
	else
		r.icon:Hide()
	end
	local right = o.onRight and -30 or -10
	r.name:ClearAllPoints()
	r.name:SetWidth(0)
	r.name:SetWordWrap(false)
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", x, -3)
	r.name:SetPoint("RIGHT", r, "RIGHT", right, 0)
	r.name:SetText(o.name)
	if o.nameColor then r.name:SetTextColor(o.nameColor[1], o.nameColor[2], o.nameColor[3])
	else r.name:SetTextColor(Color(o.off and "OFF" or "VALUE")) end
	r.sub:ClearAllPoints()
	r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
	r.sub:SetPoint("RIGHT", r, "RIGHT", right, 0)
	r.sub:SetText(o.sub or "")
	r.sub:SetTextColor(Color("LABEL"))
	r.sub:Show()
	-- (The menu is made as wide as its longest line: WindowState.MenuWidth.)
	Note(r.name)
	Note(r.sub)
	local ar, ag, ab = API.Accent()
	if o.value then
		r.barBack:ClearAllPoints()
		r.barBack:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, 1)
		r.barBack:SetPoint("RIGHT", r, "RIGHT", -12, 0)
		r.barBack:SetColorTexture(1, 1, 1, 0.08)
		r.barBack:Show()
		local full = (list:GetWidth() > 0 and list:GetWidth() or 210) - x - 12
		r.bar:ClearAllPoints()
		r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, 1)
		r.bar:SetWidth(math.max(1, full * math.min(1, o.value)))
		r.bar:SetColorTexture(ar, ag, ab, 0.8)
		r.bar:Show()
	else
		r.bar:Hide()
		r.barBack:Hide()
	end
	if o.picked then
		r.ground:SetColorTexture(ar, ag, ab, 0.12)
		r.ground:Show()
		r.edge:SetColorTexture(ar, ag, ab, 1)
		r.edge:Show()
	else
		r.ground:Hide()
		r.edge:Hide()
	end
	y = y + ENTRY + 2
end

-- ---------------------------------------------------------------------------------------------
-- Tracking: the professions' minimap tracking, at the foot of the menu
-- ---------------------------------------------------------------------------------------------
-- The tracking spells of your professions (Find Minerals, Find Herbs, Find Fish), as the game's
-- minimap tracking menu lists them (C_Minimap.GetTrackingInfo: only the ones you know). Click one
-- to turn it on or off (C_Minimap.SetTracking, as that menu does), or drag it to an action bar
-- (C_Spell.PickupSpell, as the spellbook's buttons do). The one on has an accent ring
-- and DaylightUI's glow, in the style the player picked for its main buttons.

local TRACK_SPELLS = { [2580] = true, [2383] = true, [43308] = true }

-- Their names in the game's language, so one Forever lists under another spell ID still counts.
local trackNames
local function TrackName(name)
	if not trackNames then
		trackNames = {}
		for spell in pairs(TRACK_SPELLS) do
			local n = ns.SpellName(spell)
			if type(n) == "string" and n ~= "" then trackNames[n] = true end
		end
		if not next(trackNames) then
			trackNames = nil     -- (the spell names weren't in yet: asked again next time)
			return false
		end
	end
	return type(name) == "string" and trackNames[name] == true
end

local function ReadTracking()
	local out = {}
	local M = C_Minimap
	if not (M and M.GetNumTrackingTypes and M.GetTrackingInfo and M.SetTracking) then return out end
	local ok, n = pcall(M.GetNumTrackingTypes)
	if not ok or type(n) ~= "number" then return out end
	for i = 1, n do
		local got, info = pcall(M.GetTrackingInfo, i)
		if got and type(info) == "table" and ((info.spellID and TRACK_SPELLS[info.spellID]) or TrackName(info.name)) then
			out[#out + 1] = { index = i, name = info.name, icon = info.texture, on = info.active == true,
				spell = info.spellID }
		end
	end
	return out
end

local function TrackingList() return Drawn("tracking", "", ReadTracking) end

-- A tracking spell onto the cursor, to drop on an action bar: by its spell ID, else its name (one
-- matched by name only). C_Spell.PickupSpell (SpellDocumentation.lua), as Blizzard's spell buttons
-- call it (SpellFlyout.lua:77); not in combat, where the bars can't take it anyway.
local function PickupTracking(spell, name)
	local CS = C_Spell
	if InCombatLockdown() or not (CS and CS.PickupSpell) then return end
	if spell then pcall(CS.PickupSpell, spell) elseif type(name) == "string" then pcall(CS.PickupSpell, name) end
end

-- Craft cooldowns (Cooldowns.lua): their page is drawn again every COOL_TICK seconds while one is
-- cooling down and the page shows (CooldownsPage).
local COOL_TICK = 30

-- Whether one of your cooldown recipes is ready to make now (the dot on the header's icon).
function Menu.CooldownReady()
	local all = ns.Cooldowns and ns.Cooldowns.List() or {}
	for _, t in ipairs(all) do
		if t.readyAt == 0 then return true end
	end
	return false
end

-- ---------------------------------------------------------------------------------------------
-- The menu
-- ---------------------------------------------------------------------------------------------

-- Your professions, Camping and Gathering as the title bar's chips and the menu's rows show them,
-- in one order (those with recipes first, by name, then Camping, then Gathering): { key (the
-- game's skill line, W.CAMP for Camping, W.GATHERING for Gathering), prof (nil for those two),
-- icon, name, sub, value, picked (it is the page on show), cast (the spell that opens it:
-- PlaceCaster), onClick, onRight (its More menu) }.
local function ReadEntries()
	local out = {}
	local alt, gather = W.alt, W.gather
	for _, p in ipairs(MyProfessions()) do
		local picked
		-- (The open one: by our line, or for one we have no recipes for, as Fishing, by its name.)
		local isOpen = S.line ~= nil and p.line == S.line or (S.line == nil and S.name ~= nil and p.name == S.name)
		if gather then
			picked = not alt and gather == p.game
		else
			picked = not alt and S.mode == "win" and not W.Linked() and isOpen
		end
		-- (One with recipes opens its trade skill; a gathering one shows its own page.)
		-- Its spell opens it (PlaceCaster), unless it is the one open now: casting that again would
		-- close it, and its own click shows its recipes (OpenProfession).
		local openNow = S.mode == "win" and isOpen and not W.Linked()
		local more = p.crafts or p.primary
		-- (One the data has no recipes for, whose recipe window the game still opens, as Fishing's
		-- with its camping recipes: opened as the others are, not shown as a gathering page.)
		local window = p.crafts or p.spell ~= nil
		out[#out + 1] = { key = p.game, prof = p, icon = p.icon, name = p.name,
			sub = p.max > 0 and ("%d / %d"):format(p.skill, p.max) or "",
			value = p.max > 0 and p.skill / p.max or nil, picked = picked,
			cast = window and not openNow and p.spell or nil,
			-- (owner: the row, chip or side tab pressed, for OpenProfession's secure button. W11)
			onClick = function(owner)
				Menu.Close()
				if p.crafts and IsModifiedClick("CHATLINK") then
					ns.Window.LinkProfession(p.line, p.game)
				elseif window then
					ns.Window.OpenProfession(p.line, p.game, owner)
				else
					ns.Window.ShowGather(p.game)
				end
			end,
			-- (Link to Chat for one with recipes, Unlearn for a primary one, as in the game's
			-- professions book: a right-click, a controller's Y, a row's "more" button.)
			onRight = more and function(owner) MoreMenu(owner, p) end or nil }
	end
	-- Every profession's camping items (Camp.lua).
	if ns.Camp and ns.Camping and #ns.Camping > 0 then
		out[#out + 1] = { key = W.CAMP, camp = true,
			icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(CAMP_ICON) or nil,
			name = L["Camping"], sub = L["All professions"],
			picked = not alt and gather == W.CAMP, onClick = function()
				Menu.Close()
				ns.Window.ShowGather(W.CAMP)
			end }
	end
	-- Every gathering profession of yours together (GatherPage.lua), placed as Camping is.
	local GP = ns.GatherPage
	local icon = GP and GP.Has() and GP.Icon()
	if icon then
		out[#out + 1] = { key = W.GATHERING, gathering = true, icon = icon,
			name = L["Gathering"], sub = L["All gathering professions"],
			picked = not alt and gather == W.GATHERING, onClick = function()
				Menu.Close()
				ns.Window.ShowGather(W.GATHERING)
			end }
	end
	return out
end

function Menu.Entries()
	local key = table.concat({ tostring(W.alt), tostring(W.gather), tostring(S.line), tostring(S.name),
		tostring(S.mode), tostring(W.Linked()) }, ":")
	return Drawn("entries", key, ReadEntries)
end

-- Your alts' professions on this server (the "Show Alts' Professions" option; off: none).
local function AltRows()
	local alts = {}
	for guid, c in pairs(ns.Get("altProfs") ~= false and ns.Store and ns.Store.Alts() or {}) do
		if type(c.prof) == "table" then
			for line, p in pairs(c.prof) do
				if type(p) == "table" and ns.LINES[line] then
					alts[#alts + 1] = { guid = guid, c = c, line = line, skill = p.skill or 0, max = p.max or 0 }
				end
			end
		end
	end
	return alts
end

-- The menu's parts one at a time, for the Blizzard Layout's side tabs (one tab each): the ones
-- with something in them, in the menu's order, each { kind, icon, count }. Its icon is the first
-- entry's own (a tracking spell's, a cooldown recipe's), the alts' a group's.
local function ReadParts()
	local out = {}
	local alts = AltRows()
	if #alts > 0 then
		out[#out + 1] = { kind = "alts", icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", count = #alts }
	end
	local cds = ns.Cooldowns and ns.Cooldowns.List() or {}
	if #cds > 0 then
		out[#out + 1] = { kind = "cooldowns", icon = cds[1].icon or "Interface\\Icons\\INV_Misc_PocketWatch_01", count = #cds }
	end
	local tracks = TrackingList()
	if #tracks > 0 then
		local icon = tracks[1].icon
		for _, t in ipairs(tracks) do if t.on and t.icon then icon = t.icon break end end
		out[#out + 1] = { kind = "tracking", icon = icon or "Interface\\Icons\\INV_Misc_Spyglass_03", count = #tracks }
	end
	-- Disenchant (Disenchant.lua), for a character who knows it.
	local DE = ns.Disenchant
	if DE and DE.Known() then out[#out + 1] = { kind = "disenchant", icon = DE.ICON, count = 1 } end
	return out
end
function Menu.Parts() return Drawn("parts", "", ReadParts) end

local function PaintRows()
	for i = 1, #rows do rows[i]:Hide() end
	used, y = 0, 6 - scroll
	local entries = Menu.Entries()
	-- Your professions as rows: all of them, or the ones the title bar had no room for. (What the
	-- "more" menu held is on the Professions page since 5.4.0.)
	if listed then
		Heading(L["Professions"])
		local n = 0
		for _, e in ipairs(entries) do
			if listed == true or listed[e.key] then
				n = n + 1
				Entry({ icon = e.icon, name = e.name, sub = e.sub, value = e.value, picked = e.picked,
					cast = e.cast, prof = e.prof, onClick = e.onClick, onRight = e.onRight })
			end
		end
		if n == 0 then Heading(L["No profession yet."]) end
	end
	tall = y + scroll
end

-- The menu drawn: its rows and strips measured first, then the menu sized to its longest line
-- (never cut: WindowState.MenuWidth) and to the window's height, then drawn at that size.
Paint = function()
	if not (menu and menu:IsShown() and W.win) then return end
	Menu.Fresh()
	local win = W.win
	-- (The rows are drawn anew, maybe elsewhere: the secure button goes back over the one under the
	-- mouse at the end, Menu.Recast.)
	menu:SetScale(win:GetScale())
	-- (Under the header; in the Blizzard Layout under its rank bar, over the recipe list: its Top.)
	local top = W.Lay and W.Lay.Active() and W.Lay.Top() or State.HEADER
	local room = math.max(120, win:GetHeight() - top - 4)
	for _ = 1, 2 do
		widest = 0
		PaintRows()
		-- (22 more than the longest words: a row's "more" button takes that off its name's room.)
		local w = State.MenuWidth(widest + 22, W.col)
		local h = math.min(room, tall + 8)
		local same = math.abs(menu:GetWidth() - w) < 1 and math.abs(menu:GetHeight() - h) < 1
		menu:SetSize(w, h)
		-- (Drawn at another size than it now has: once more at this one.)
		if same then break end
	end
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", win, "TOPLEFT", 2, -(top + 2))
	-- (Fewer rows than before, scrolled past the end: back to the end.)
	local most = math.max(0, tall - list:GetHeight() + 8)
	if scroll > most then
		scroll = most
		PaintRows()
	end
	-- More rows than fit (many alts): a thumb on the list's right edge says so and where you are,
	-- as the recipe list's does (WindowState.Thumb has the sums).
	local view = list:GetHeight()
	local size, down = State.Thumb(view, view + most, scroll)
	if size then
		thumb.bar:SetColorTexture(API.Accent())
		thumb.bar:SetAlpha(0.5)
		thumb:SetSize(3, size)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -down)
		thumb:Show()
	else
		thumb:Hide()
	end
	-- (Dragged with the mouse, or its track clicked.)
	local H = ns.Host
	if H and H.Grip then H.Grip(thumb, list, gripCtl, -2) end
	if menuPad and not stickMoving then menuPad.Sync() end
	Menu.Recast()
end
Menu.Paint = function() Paint() end

-- A press that isn't the menu's: not on the menu, not on what opened it (its own click toggles it),
-- and not on a menu or tooltip over it (Daylight UI's dropdown, a profession's "more").
local function PressOutside()
	if not (menu and menu:IsVisible()) or menu:IsMouseOver() then return false end
	local from = W.menuFrom
	if from and from.IsVisible and from:IsVisible() and from:IsMouseOver() then return false end
	local getFoci, getFocus = rawget(_G, "GetMouseFoci"), rawget(_G, "GetMouseFocus")
	local foci = type(getFoci) == "function" and getFoci() or nil
	local f = type(foci) == "table" and foci[1] or (type(getFocus) == "function" and getFocus() or nil)
	if type(f) == "table" and f.GetFrameStrata then
		local ok, strata = pcall(f.GetFrameStrata, f)
		local over = catcher:GetFrameStrata() == "DIALOG" and { FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true }
			or { TOOLTIP = true }
		if ok and over[strata] then return false end
	end
	return true
end

local function Build()
	-- (DaylightUI's own dropdown: a catcher over the screen, the menu its child, a press anywhere
	-- else closes it. DaylightUI/Options/Widgets.lua:2652-2666.)
	-- That dropdown is also what opens over this menu: a profession's "more" (API.Menu). Its
	-- catcher is UIParent's child in FULLSCREEN_DIALOG with its list 5 levels up (:2657-2665). In
	-- the same strata our catcher would have the same level as its catcher, our rows (two frames
	-- deeper than our menu) would lie between its catcher and its list: drawn over its background,
	-- and taking the clicks beside it, so a press beside the "more" box would open a profession
	-- and leave the box up. So ours lives one strata lower, DIALOG: over the window (MEDIUM), and
	-- all of it under everything of that dropdown, whatever the levels (strata come before levels;
	-- their order is Blizzard_SharedXML/UI.xsd:18-29, and Craft.lua's Stop relies on DIALOG over
	-- MEDIUM the same way). Menu.Open sets it, since a tour raises the window to FULLSCREEN.
	-- The catcher only holds the menu's layer: it takes no mouse. A press outside the menu closes
	-- it (the game's own menus close the same way, Blizzard_Menu's GLOBAL_MOUSE_DOWN) and still
	-- goes on to what was pressed, so a data text, a drawer or a button outside works first time.
	-- Heard only while the menu is open.
	catcher = CreateFrame("Frame", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("DIALOG")
	catcher:EnableMouse(false)
	catcher:Hide()
	catcher:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	catcher:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
	catcher:SetScript("OnEvent", function() if PressOutside() then Menu.Close() end end)
	menu = CreateFrame("Frame", "DaylightRecipesMenu", catcher)
	menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
	menu:SetSize(210, 300)
	menu:EnableMouse(true)
	menu:EnableMouseWheel(true)
	menu:SetScript("OnMouseWheel", function(_, delta)
		local most = math.max(0, tall - list:GetHeight() + 8)
		local to = math.max(0, math.min(most, scroll - delta * (ENTRY + 2)))
		if to ~= scroll then
			scroll = to
			Paint()
		end
	end)
	-- A SOLID BOX. 3.0.1's menu was see-through in the game: the window's tabs and page could be
	-- read through it, though it asked for a background of 0.97. Its background is DaylightUI's
	-- shell, a child frame DaylightUI makes one level UNDER the frame it dresses (DaylightUI/
	-- Style.lua:1019-1021), and this menu was the one frame of ours that both wore a shell and
	-- clipped its own children (SetClipsChildren, to keep rows and tiles inside it): a child that
	-- lies under its clipping parent. DaylightUI's own dropdown, which this one is modeled on, does
	-- not clip the frame it dresses (Options/Widgets.lua:2663-2672). So now:
	--   * the menu itself clips nothing and wears the shell, at a background of 1;
	--   * everything in it lives on `body`, a plain frame filling it, and body does the clipping;
	--   * the shell is put under the menu, in the menu's layer, by name each time the menu opens
	--     (SettleShell), as Shop.lua's Stack does for the strips: nothing is left to how the game
	--     carries a layer or a level on to a frame's children.
	API.Skin(menu, LOOK)
	body = CreateFrame("Frame", nil, menu)
	body:SetAllPoints(menu)
	body:SetClipsChildren(true)
	list = CreateFrame("Frame", nil, body)
	list:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, 0)
	list:SetPoint("RIGHT", menu, "RIGHT", 0, 0)
	list:SetPoint("BOTTOM", menu, "BOTTOM", 0, 0)
	list:SetClipsChildren(true)
	-- The list's thumb: a frame of its own above the rows (they are frames, and would cover a
	-- texture of the list's), taking no clicks itself (Host.Grip's strip over it does).
	thumb = CreateFrame("Frame", nil, body)
	thumb:SetFrameLevel(list:GetFrameLevel() + 10)
	thumb:EnableMouse(false)
	thumb:SetWidth(3)
	thumb.bar = thumb:CreateTexture(nil, "OVERLAY")
	thumb.bar:SetAllPoints(thumb)
	thumb:Hide()
	-- (For the tests: the list whose height decides whether the thumb shows, and the thumb.)
	W.menuList, W.menuThumb = list, thumb
	-- A controller: the menu takes the cursor as DaylightUI's dropdown does, B closes it, the right
	-- stick scrolls its rows through a stand-in (they are drawn from an offset).
	Pad.Popup(menu, function() Menu.Close() end)
	menuPad = Pad.Scroller({
		range = function() return math.max(0, tall - list:GetHeight() + 8) end,
		at = function() return scroll end,
		set = function(v)
			v = math.floor(v + 0.5)
			if v == scroll then return end
			scroll = v
			stickMoving = true
			Paint()
			stickMoving = false
		end })
	W.menu = menu
end

function Menu.Shown() return menu ~= nil and catcher:IsShown() end

-- The menu's background (DaylightUI's shell) one level under the menu, in the menu's own layer.
local function SettleShell()
	local shell = ns.ShellOf and ns.ShellOf(menu)
	if not (shell and shell.SetFrameLevel and shell.SetFrameStrata) then return end
	shell:SetFrameStrata(catcher:GetFrameStrata())
	shell:SetFrameLevel(math.max(0, menu:GetFrameLevel() - 1))
end

-- which: the professions of yours it lists as rows (see `listed`, above); from: what opened it,
-- where a controller's cursor goes back to when it closes. With none to list: the Professions page
-- (what the "more" menu was, 5.4.0).
function Menu.Open(which, from)
	if not W.win or not W.win:IsShown() then return end
	if not which then
		Menu.Close()
		ns.Window.ShowGather(W.PROFS)
		return
	end
	listed = which
	W.menuFrom = from
	-- (Rolled up there is no room under the header for it: the window unrolls first.)
	if W.Rolled() then ns.Window.SetRolled(false) end
	if not menu then Build() end
	scroll = 0
	-- (Over the window, under Daylight UI's dropdown: Build. A tour holds the window in FULLSCREEN,
	-- where the menu has to go one higher to be seen at all.)
	catcher:SetFrameStrata(W.win:GetFrameStrata() == "FULLSCREEN" and "FULLSCREEN_DIALOG" or "DIALOG")
	catcher:Show()
	menu:Show()
	SettleShell()
	Paint()
	if W.Lay and W.Lay.Relight then W.Lay.Relight() end
	-- (A controller starts on the open profession's row, else the first.)
	if Pad.On() then
		local first
		for i = 1, used do
			local r = rows[i]
			if r:IsShown() and r.onClick then
				first = first or r
				if r.ground:IsShown() then first = r break end
			end
		end
		Pad.Settle(first)
	end
end

function Menu.Close()
	if not Menu.Shown() then return end
	-- (The catcher first: nothing below can leave it up.)
	catcher:Hide()
	GameTooltip:Hide()
	-- (The secure button goes only when it is over one of the menu's own rows, which close with it.
	-- Over a side tab or a title bar chip it stays: a press there is what closed the menu
	-- (GLOBAL_MOUSE_DOWN, above), and hiding the button under that press lost it, and the next press
	-- reached the tab's own click: Cooking's or First Aid's "Cast it from your spellbook" page. W11)
	Menu.HideCasterIf(function(r) return r.castClip == list end)
	if W.Lay and W.Lay.Relight then W.Lay.Relight() end
	local from = W.menuFrom
	if not (from and from:IsVisible()) then from = W.nameButton end
	if W.win and W.win:IsShown() and Pad.On() then Pad.Settle(from) end
end

function Menu.Toggle(which, from)
	if Menu.Shown() then Menu.Close() else Menu.Open(which, from) end
end

function Menu.Restyle()
	if menu then
		API.Skin(menu, LOOK)
		if Menu.Shown() then SettleShell() end
	end
	if Menu.Shown() then Paint() end
end

-- Tracking turned on or off (here or from the minimap), a spell learned, a profession learned or
-- unlearned: the Tracking and Professions pages while they show, drawn again (as the game's own book
-- does on SKILL_LINES_CHANGED and SPELLS_CHANGED: Blizzard_ProfessionsBook.lua:21-30). Events only:
-- MINIMAP_UPDATE_TRACKING (MinimapDocumentation.lua:274), SPELLS_CHANGED (SpellBookDocumentation.lua:
-- 968), SKILL_LINES_CHANGED (SkillInfoDocumentation.lua:105).
local trackEvents = CreateFrame("Frame")
trackEvents:RegisterEvent("MINIMAP_UPDATE_TRACKING")
trackEvents:RegisterEvent("SPELLS_CHANGED")
trackEvents:RegisterEvent("SKILL_LINES_CHANGED")
trackEvents:SetScript("OnEvent", function()
	if (W.gather == W.TRACK or W.gather == W.PROFS) and W.win and W.win:IsVisible() then ns.Window.Render() end
end)

-- ---------------------------------------------------------------------------------------------
-- An alt's profession
-- ---------------------------------------------------------------------------------------------

Menu.altFilter = ""

function Menu.AltPage(d)
	local alt = W.alt
	local c = ns.Store and ns.Store.Alts()[alt.guid]
	if type(c) ~= "table" then
		d:Line(L["That character isn't on this realm and faction."], "small", "OFF")
		return
	end
	local p = type(c.prof) == "table" and c.prof[alt.line] or {}
	local known = type(c.known) == "table" and c.known[alt.line] or nil
	if type(known) ~= "table" then
		d:Line(L["Open this profession on %s once to see what they know."]:format(c.name or L["that character"]), "small", "OFF")
		return
	end
	local skill = p.skill or 0
	local all = {}
	local filter = Menu.altFilter
	local Sh = ns.Shelves
	for spell in pairs(known) do
		local name = ns.SpellName(spell) or Doc.RecipeName(spell)
		if filter == "" or ns.Fold(name):find(filter, 1, true) then
			local t = Calc.Thresholds(spell)
			all[#all + 1] = { spell = spell, name = name, catID = Sh and Sh.CategoryOf(spell) or nil,
				trivial = t and t[4] or 0 }
		end
	end
	table.sort(all, function(a, b) return ns.NameLess(a.name, b.name) end)
	d:Line(Plural(#all, "%d recipe known", "%d recipes known"):format(#all), "small", "LABEL")
	d:Line(L["As of their last visit"], "tiny", "OFF")
	d:Gap(2)
	-- On the recipe list's shelves (Shelves.lua: the game's category order, armor by type and slot),
	-- headers that don't fold; as one list by name when the data addon has no categories, or the
	-- game names none of them (its profession isn't the one open).
	local shown = all
	if Sh then
		local out = Sh.Arrange(all, {})
		local headed = false
		for _, e in ipairs(out) do if e.cat and e.cat ~= "0" then headed = true break end end
		if headed and not Sh.Unnamed(out) then shown = out end
	end
	for _, e in ipairs(shown) do
		if e.cat then
			if e.depth == 0 then
				d:Heading(e.name)
			else
				d:Line(e.name, "small", "LABEL", Sh.INDENT)
			end
		else
			local t = Calc.Thresholds(e.spell)
			local step = 4
			if t then for i = 1, 3 do if skill < t[i + 1] then step = i break end end end
			local row = d:Row({ left = e.name, tip = Doc.SpellTip(e.spell), indent = (e.depth or 0) * (Sh and Sh.INDENT or 0) })
			row.left:SetTextColor(DiffColor(step))
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- A gathering profession of yours
-- ---------------------------------------------------------------------------------------------
-- Herbalism, Skinning and Fishing have no trade skill window, and the recipe data has nothing for
-- them: their page shows the skill, the rank and when the next one is trained, and (GatherPage.lua)
-- where to level it, what the zone you're in gives and a zone planner; Mining's too, shown from the
-- Gathering page. A profession the data covers whose trade skill the game wouldn't open
-- (OpenProfession) shows here too, with how to open it.

local SMELTING = 2656

function Menu.GatherEntry()
	for _, p in ipairs(MyProfessions()) do
		if p.game == W.gather then return p end
	end
end

function Menu.GatherPage(d)
	local p = Menu.GatherEntry()
	if not p then
		d:Line(L["That profession is no longer known."], "body", "OFF")
		return
	end
	local skill, cap = p.skill or 0, p.max or 0
	d:Heading(L["Skill"])
	local rank = cap > 0 and ns.Ranks and ns.Ranks.RankName and ns.Ranks.RankName(p.game, cap)
	if rank then
		d:Line(L["%s: skill %d of %d."]:format(rank, skill, cap), "body", "VALUE")
	elseif cap > 0 then
		d:Line(L["Skill %d of %d."]:format(skill, cap), "body", "VALUE")
	else
		d:Line(L["Skill %d."]:format(skill), "body", "VALUE")
	end
	d:Bar(cap > 0 and skill / cap or 0)
	-- The next rank (GatherPage.lua: trained at the cap; Fishing's Expert is a book and its Artisan
	-- a quest), and for a gathering profession where to level it, what this zone gives and a planner.
	local GP = ns.GatherPage
	local gathering = GP ~= nil and GP.GATHER[p.game] == true
	if gathering then
		GP.Leveling(d, p)
	elseif GP then
		GP.TrainStop(d, p)
	end
	if p.crafts then
		d:Heading(L["Recipes"])
		-- (The game wouldn't open it from here: its own spell does.)
		local spell = p.line == 186 and ns.SpellName(SMELTING) or p.name
		d:Line(L["Cast %s from your spellbook to open its recipes here."]:format(spell or p.name), "small", "TEXT")
		-- (Its spell, cast through the secure button over this one: a secondary profession opens no
		-- other way. Window.OpenAttrs; none in a fight, when the click says it opens after it.)
		if p.spell then
			d:Buttons({ { text = L["Open %s"]:format(p.name),
				secure = function() return ns.Window.OpenAttrs(p.line, p.game) end,
				onClick = function() ns.Window.OpenProfession(p.line, p.game) end } })
		end
	elseif ns.Camp and ns.Camp.Has(p.game) then
		-- (Its only recipes are its camping items: no recipe list or Missing tab.)
		d:Line(L["%s's skill rises as you gather; its only recipes are its camping items, below."]:format(p.name), "small", "TEXT")
		ns.Camp.Section(d, p.game, ns.Window.Render)
	elseif not gathering then
		d:Heading(L["Recipes"])
		d:Line(L["%s has no recipes: its skill rises as you gather, so no recipe list or missing recipes."]:format(p.name),
			"small", "TEXT")
	end
	if gathering then
		local lines = { [p.game] = true }
		GP.Here(d, lines)
		GP.Planner(d, lines)
		GP.Guide(d, p)
	end
end

-- Every profession's camping items, in place of a profession's page.
-- ---------------------------------------------------------------------------------------------
-- Alts, Cooldowns and Tracking as pages of the window (the Blizzard Layout's side tabs for them),
-- shown where Camping's page is (W.gather set to their key)
-- ---------------------------------------------------------------------------------------------

W.ALTS, W.COOLS, W.TRACK, W.GATHERING, W.DISENCHANT = "alts", "cooldowns", "tracking", "gathering", "disenchant"
-- (Professions: the Professions page, Menu.ProfessionsPage; the title bar's "more" chip, the
-- header's name and the Blizzard Layout's portrait open it.)
W.PROFS = "professions"
-- (Gathering: every gathering profession of yours together, GatherPage.lua; opened from its entry
-- beside Camping, not from a side tab.)
-- (Disenchant: Disenchant.lua's page, for a character who knows Disenchant: from the professions
-- menu and a Blizzard Layout side tab.)
local PART_PAGE = { alts = true, cooldowns = true, tracking = true, gathering = true, disenchant = true, professions = true }
function Menu.IsPartPage(gather) return gather ~= nil and PART_PAGE[gather] == true end

-- The page's name and icon (the title bar and the portrait).
function Menu.PartTitle(kind)
	local words = { alts = L["Alts"], cooldowns = L["Cooldowns"], tracking = L["Tracking"], gathering = L["Gathering"],
		disenchant = L["Disenchant"], professions = L["Professions"] }
	local icon
	for _, part in ipairs(Menu.Parts()) do if part.kind == kind then icon = part.icon end end
	if kind == W.GATHERING and ns.GatherPage then icon = ns.GatherPage.Icon() end
	if kind == W.PROFS then icon = Menu.BOOK_ICON end
	return words[kind] or "", icon
end

-- Your alts' professions on this server, a heading per character, a row per profession: a click
-- shows its recipes (as the menu's rows did).
local function AltsPage(d)
	local alts = AltRows()
	if #alts == 0 then
		d:Line(L["No alt professions known yet: log in on an alt and open its professions once."], "small", "OFF")
		return
	end
	table.sort(alts, function(a, b)
		if (a.c.name or "") ~= (b.c.name or "") then return (a.c.name or "") < (b.c.name or "") end
		return a.line < b.line
	end)
	d:Line(L["Alts' professions on this server, as last seen. Click one for its recipes."], "small", "TEXT")
	local last
	for _, a in ipairs(alts) do
		if a.c.name ~= last then
			last = a.c.name
			local name = a.c.name or "?"
			if ns.Learn and ns.Learn.ClassName then
				local ok, colored = pcall(ns.Learn.ClassName, a.c)
				if ok and type(colored) == "string" then name = colored end
			end
			d:Heading(name)
		end
		d:Row({ left = ns.Tips and ns.Tips.LineName(a.line) or tostring(a.line), leftInk = "VALUE",
			right = a.max > 0 and ("%d / %d"):format(a.skill, a.max) or tostring(a.skill), rightInk = "TEXT",
			onClick = function() ns.Window.ShowAlt(a.guid, a.line) end })
	end
end

-- Your craft cooldowns: a row each, ready or how long until it is; a click opens the recipe. While
-- one is cooling down the page is drawn again each half minute, only while it shows. (One timer:
-- a draw meanwhile puts the next one off again rather than adding another.)
local coolDue, coolPending
local function CoolDue()
	local left = (coolDue or 0) - GetTime()
	if left > 0.01 then
		C_Timer.After(left, CoolDue)
		return
	end
	coolPending = false
	if W.gather == W.COOLS and W.win and W.win:IsVisible() then ns.Window.Render() end
end
local function CooldownsPage(d)
	local all = ns.Cooldowns and ns.Cooldowns.List() or {}
	if #all == 0 then
		d:Line(L["No known recipe has a cooldown."], "small", "OFF")
		return
	end
	d:Line(L["Recipes with a cooldown. Click one to open it."], "small", "TEXT")
	local cooling = false
	for _, t in ipairs(all) do
		local ready = t.readyAt == 0
		if not ready then cooling = true end
		local more = {}
		for i = 2, #(t.names or {}) do more[#more + 1] = t.names[i] end
		d:Row({ icon = t.icon or 134400, left = (t.names and t.names[1]) or "?", leftInk = "VALUE",
			right = ready and L["Ready to craft"] or L["Ready in %s"]:format(ns.Cooldowns.Left(t.readyAt)),
			rightInk = ready and "GOOD" or "WARN",
			sub = #more > 0 and table.concat(more, ", ") or (ns.Tips and t.line and ns.Tips.LineName(t.line)) or nil,
			subInk = "TEXT",
			onClick = function()
				if t.line and t.spells and t.spells[1] then ns.Window.OpenRecipe(t.line, t.spells[1]) end
			end })
	end
	if cooling then
		coolDue = GetTime() + COOL_TICK
		if not coolPending then
			coolPending = true
			C_Timer.After(COOL_TICK, CoolDue)
		end
	end
end

-- Your professions' minimap tracking: a row each, on or off; a click turns it the other way.
local function TrackingPage(d)
	local all = TrackingList()
	if #all == 0 then
		d:Line(L["No profession tracks anything on the minimap."], "small", "OFF")
		return
	end
	d:Line(L["Minimap tracking for your professions. Click one to toggle it, or drag it to an action bar."], "small", "TEXT")
	for _, t in ipairs(all) do
		d:Row({ icon = t.icon, left = t.name or "?", leftInk = "VALUE",
			right = t.on and L["On"] or L["Off"], rightInk = t.on and "GOOD" or "OFF",
			tip = function(tip)
				if not (t.spell and pcall(tip.SetSpellByID, tip, t.spell)) then tip:SetText(t.name or "") end
				tip:AddLine(L["Drag: to an action bar"], Color("LABEL"))
			end,
			drag = function() PickupTracking(t.spell, t.name) end,
			onClick = function()
				pcall(C_Minimap.SetTracking, t.index, not t.on)
				ns.Window.Render()
			end })
	end
end

-- ---------------------------------------------------------------------------------------------
-- The Professions page (5.4.0, owner 2026-12-10)
-- ---------------------------------------------------------------------------------------------
-- The game's professions book (ProfessionsFrame.BookPage) as a page of the window: a card for each
-- profession, as its Update / FormatProfession draw them (Blizzard_ProfessionsBook/Camelot/
-- Blizzard_ProfessionsBook.lua:20-137): the two primary ones first (GetProfessions' first two),
-- then Cooking, Fishing and First Aid; one not learned shows the game's own words for it
-- (PROFESSIONS_FIRST_PROFESSION / _SECOND_PROFESSION with PROFESSIONS_MISSING_PROFESSION, and
-- PROFESSIONS_COOKING / _FISHING / _FIRST_AID with their _MISSING text: Blizzard_ProfessionsBook
-- Templates.xml:26-32, 240-276). A card: the profession's icon and name, its rank's name and skill,
-- its rank bar, its spells (the castables: spellbook items spellOffset + 1 .. spellOffset + numSpells,
-- C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player), SpellBookDocumentation.lua:
-- 290-306, as the book's buttons read them, Blizzard_ProfessionsBook.lua:317-351), and for a primary
-- one an X that unlearns it (Menu.Unlearn). A rogue's Poisons (not in GetProfessions: a class skill,
-- Tips.lua's Learned) gets a card of its own after them (owner, 2026-12-10).
-- A press on a card opens the profession (its spell, through the secure button over it:
-- SecureOver.lua, Doc's spec.secure; the same entry and click as its title bar chip, Menu.Entries);
-- a press on a spell casts it (a tracking spell turns its tracking on or off, Find Herbs / Find
-- Minerals, its On / Off read from C_Minimap.GetTrackingInfo as the Tracking page does). Casting is
-- protected: out of a fight only, through the secure button; in one, a card's press is its plain
-- click (OpenProfession) and a spell's does nothing but a tracking one (C_Minimap.SetTracking, which
-- the Tracking page and the game's minimap menu call from a plain click).
-- Above the cards, a Character picker (with alts on this server, Store.Alts): an alt's cards as last
-- seen, read-only (no spells, no X); a press on one shows that alt's recipes (Window.ShowAlt). Under
-- them, buttons to what the title bar's "more" menu held: Alts, Cooldowns, Tracking, Disenchant
-- (Menu.Parts), Camping and Gathering.
-- Drawn again on SKILL_LINES_CHANGED, SPELLS_CHANGED and MINIMAP_UPDATE_TRACKING (trackEvents, above).

-- The page's icon (title bar, portrait): the game's own for its professions book
-- (Blizzard_ProfessionsBook.lua:222, SetPortraitToAsset).
-- (The game's own for its professions overview: Blizzard_Professions/Camelot/
-- Blizzard_ProfessionsFrame.lua:114 SelectBookPage's portrait, and its ProfessionsOverviewTab's icon,
-- Blizzard_ProfessionsFrame.xml:13-17.)
Menu.BOOK_ICON = "Interface/ICONS/INV_SideTab_Professions_c60"
-- The secondary cards in the book's order (Camelot's Update: cook, fish, faid), by skill line, with
-- the game's words for one not learned.
local SECONDARIES = {
	{ line = 185, head = "PROFESSIONS_COOKING", text = "PROFESSIONS_COOKING_MISSING" },
	{ line = 356, head = "PROFESSIONS_FISHING", text = "PROFESSIONS_FISHING_MISSING" },
	{ line = 129, head = "PROFESSIONS_FIRST_AID", text = "PROFESSIONS_FIRST_AID_MISSING" },
}
-- Poisons: skill line 40 (SkillLine 40 "Poisons"), its spell 2842 "Poisons" (Spell 2842: effect 47,
-- the trade skill effect Cooking's 2550 and First Aid's 3273 carry too, and effect 118 on line 40).
local POISONS, POISONS_SPELL = 40, 2842
Menu.POISONS, Menu.POISONS_SPELL = POISONS, POISONS_SPELL
local ORDER = { [185] = 1, [356] = 2, [129] = 3, [POISONS] = 4 }

Menu.profsWho = nil       -- the alt the page shows (a GUID), nil for this character

-- A game string, or nil where this client has none.
local function G(name)
	local v = rawget(_G, name)
	return type(v) == "string" and v ~= "" and v or nil
end

-- A profession's rank as the book reads it: C_TradeSkillUI.GetProfessionInfoBySkillLineID
-- (TradeSkillUIDocumentation.lua:488-500), with GetProfessionInfo's rank and maxRank when it answers
-- 0 / 0 (Blizzard_ProfessionsBook.lua:29-41, UpdateRankBar).
local function Rank(line, rank, max)
	local info = ns.Ask and ns.Ask("GetProfessionInfoBySkillLineID", line)
	if type(info) == "table" and (tonumber(info.skillLevel) or 0) + (tonumber(info.maxSkillLevel) or 0) > 0 then
		return tonumber(info.skillLevel) or 0, tonumber(info.maxSkillLevel) or 0
	end
	return rank or 0, max or 0
end

-- Poisons' rank: the open trade skill's own when Poisons is open (Core.lua ReadProfession,
-- GetBaseProfessionInfo), else the book's call for line 40 when it answers, else what was saved the
-- last time it was open (Store.SaveProfession, Core.lua:354). Nil when none says: no bar then.
function Menu.PoisonsRank()
	if S.line == POISONS and not S.linked and (S.max or 0) > 0 then return S.skill or 0, S.max end
	local info = ns.Ask and ns.Ask("GetProfessionInfoBySkillLineID", POISONS)
	if type(info) == "table" and (tonumber(info.maxSkillLevel) or 0) > 0 then
		return tonumber(info.skillLevel) or 0, tonumber(info.maxSkillLevel)
	end
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	local p = c and type(c.prof) == "table" and c.prof[POISONS]
	if type(p) == "table" and (tonumber(p.max) or 0) > 0 then return tonumber(p.skill) or 0, tonumber(p.max) end
	return nil
end

-- Whether this character has Poisons: a rogue (UnitClass, UnitDocumentation.lua:911) who knows its
-- spell (C_SpellBook.IsSpellKnown, SpellBookDocumentation.lua:738-752).
function Menu.HasPoisons()
	local _, class = UnitClass("player")
	if class ~= "ROGUE" then return false end
	local SB = C_SpellBook
	if not (SB and SB.IsSpellKnown) then return true end
	local ok, known = pcall(SB.IsSpellKnown, POISONS_SPELL)
	return ok and known == true
end

-- Profession p's spells to cast from its card: { spell, name, icon }, the book's buttons less the
-- passive ones and the one that opens its recipes (the card's own press does that).
local function Castables(p)
	local out = {}
	local SB = C_SpellBook
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	if not (SB and SB.GetSpellBookItemInfo and bank ~= nil and type(p.offset) == "number") then return out end
	local SPELL = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
	for i = 1, p.spells or 0 do
		local ok, info = pcall(SB.GetSpellBookItemInfo, p.offset + i, bank)
		local id = ok and type(info) == "table" and info.spellID or nil
		if type(id) == "number" and info.isPassive ~= true and (SPELL == nil or info.itemType == nil or info.itemType == SPELL)
			and id ~= p.spell then
			local icon = info.iconID
			if not icon and C_Spell and C_Spell.GetSpellTexture then
				local got, tex = pcall(C_Spell.GetSpellTexture, id)
				icon = got and tex or nil
			end
			out[#out + 1] = { spell = id, name = type(info.name) == "string" and info.name ~= "" and info.name or ns.SpellName(id), icon = icon }
		end
	end
	return out
end
Menu.Castables = Castables

-- The tracking entry a spell turns on or off (TrackingList: by its spell, else its name), or nil.
local function TrackingOf(spell, name)
	for _, t in ipairs(TrackingList()) do
		if (t.spell and t.spell == spell) or (name and t.name == name) then return t end
	end
end

-- The X beside a primary card's title row: Unlearn (Menu.Unlearn). API.Close's X (the game's red X
-- in Blizzard Style, Host's PaintClose), its words in its tooltip and the box it opens.
local function UnlearnX(d, row, p)
	local x = d:Take("unlearn", function()
		local b = API.Close(d.child, function(self) if self.prof then Menu.Unlearn(self.prof) end end, 14)
		b:HookScript("OnEnter", function(self) ns.Host.Tip(self, L["Unlearn this profession."], nil, nil, "ANCHOR_RIGHT") end)
		b:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
		return b
	end)
	x.prof = p
	x:SetPoint("TOPLEFT", row, "TOPRIGHT", 6, -4)
	return x
end

-- One card. o: key (the game's skill line), icon, name, skill, max, onClick(button, row), secure,
-- tip, rightClick, unlearn (W.MyProfessions' entry: an X), spells (Castables), nobar.
local function Card(d, o)
	local rank = (o.max or 0) > 0 and ns.Ranks and ns.Ranks.RankName and ns.Ranks.RankName(o.key, o.max) or nil
	local row = d:Row({ icon = o.icon, left = o.name, leftInk = "VALUE",
		right = (o.max or 0) > 0 and ("%d / %d"):format(o.skill or 0, o.max) or nil, rightInk = "TEXT",
		sub = rank, subInk = "LABEL", onClick = o.onClick, rightClick = o.rightClick, secure = o.secure, tip = o.tip,
		trail = o.unlearn and 22 or nil })
	row.profKey = o.key
	if o.unlearn then row.unlearnX = UnlearnX(d, row, o.unlearn) else row.unlearnX = nil end
	if (o.max or 0) > 0 and not o.nobar then d:Bar(math.min(1, (o.skill or 0) / o.max)) end
	for _, c in ipairs(o.spells or {}) do
		local t = TrackingOf(c.spell, c.name)
		local spell = c.spell
		local r = d:Row({ icon = c.icon, left = c.name, leftInk = "TEXT", indent = 22,
			right = t and (t.on and L["On"] or L["Off"]) or nil, rightInk = t and (t.on and "GOOD" or "OFF") or nil,
			tip = function(tip)
				if not pcall(tip.SetSpellByID, tip, spell) then tip:SetText(c.name or "") end
				tip:AddLine(L["Drag: to an action bar"], Color("LABEL"))
			end,
			drag = function() PickupTracking(spell, c.name) end,
			-- (The spell, cast through the secure button over the row; none in a fight.)
			secure = function()
				if InCombatLockdown() then return nil end
				return { type = "spell", spell = spell }
			end,
			-- (Its own click: what is left in a fight. A tracking one is turned as the Tracking page
			-- turns it; any other casts nothing from a plain click.)
			onClick = function()
				if t and C_Minimap and C_Minimap.SetTracking then
					pcall(C_Minimap.SetTracking, t.index, not t.on)
					ns.Window.Render()
				end
			end })
		-- (A pooled row: none of a card's marks left from another drawing.)
		r.castSpell, r.profKey, r.unlearnX = spell, nil, nil
	end
	d:Gap(6)
	return row
end

-- The game's words for a profession not learned: its title, and what to do.
local function Missing(d, head, text)
	if not head then return end
	d:Line(head, "body", "OFF")
	if text then d:Line(text, "small", "LABEL") end
	d:Gap(6)
end

-- This character's cards.
local function MyCards(d)
	local mine = MyProfessions()
	local entries = Menu.Entries()
	local function EntryOf(p)
		for _, e in ipairs(entries) do if e.prof and e.prof.game == p.game then return e end end
	end
	local function Draw(p)
		local e = EntryOf(p)
		local skill, max = Rank(p.game, p.skill, p.max)
		Card(d, { key = p.game, icon = p.icon, name = p.name, skill = skill, max = max,
			unlearn = p.primary and p or nil, spells = Castables(p),
			tip = function(tip)
				tip:SetText(p.name)
				tip:AddLine(L["Click: open"], API.Accent())
			end,
			-- (Its spell, unless it is the one open now: Menu.Entries' cast. None in a fight.)
			secure = function()
				local now = EntryOf(p)
				if InCombatLockdown() or not (now and now.cast) then return nil end
				return { type = "spell", spell = now.cast }
			end,
			rightClick = e and e.onRight ~= nil or nil,
			onClick = function(button, row)
				if button == "RightButton" then
					if e and e.onRight then e.onRight(row) end
					return
				end
				if e then e.onClick(row) end
			end })
	end
	local primary, other = {}, {}
	for _, p in ipairs(mine) do
		if p.primary then primary[p.slot] = p else other[#other + 1] = p end
	end
	local missingSaid = false
	for slot = 1, 2 do
		if primary[slot] then
			Draw(primary[slot])
		else
			-- (The game's help text once, under the first one missing.)
			Missing(d, G(slot == 1 and "PROFESSIONS_FIRST_PROFESSION" or "PROFESSIONS_SECOND_PROFESSION"),
				not missingSaid and G("PROFESSIONS_MISSING_PROFESSION") or nil)
			missingSaid = true
		end
	end
	table.sort(other, function(a, b)
		local oa, ob = ORDER[a.game] or 9, ORDER[b.game] or 9
		if oa ~= ob then return oa < ob end
		return a.name < b.name
	end)
	local have = {}
	for _, p in ipairs(other) do have[p.game] = p end
	for _, s in ipairs(SECONDARIES) do
		if have[s.line] then Draw(have[s.line]) else Missing(d, G(s.head), G(s.text)) end
	end
	-- (Any other one this client lists after them.)
	for _, p in ipairs(other) do
		if not ORDER[p.game] then Draw(p) end
	end
	-- Poisons, for a rogue: its spell opens its recipes (the window's own Poisons page while open).
	if Menu.HasPoisons() then
		local name = ns.Tips and ns.Tips.LineName(POISONS) or ns.SpellName(POISONS_SPELL)
		local skill, max = Menu.PoisonsRank()
		local function OpenNow() return S.mode == "win" and S.line == POISONS and not W.Linked() end
		Card(d, { key = POISONS, icon = ns.Tips and ns.Tips.LineIcon and ns.Tips.LineIcon(POISONS) or nil, name = name,
			skill = skill, max = max,
			tip = function(tip)
				tip:SetText(name)
				tip:AddLine(L["Click: open"], API.Accent())
			end,
			secure = function()
				if InCombatLockdown() or OpenNow() then return nil end
				return { type = "spell", spell = POISONS_SPELL }
			end,
			onClick = function()
				if OpenNow() then
					W.alt, W.gather = nil, nil
					ns.Window.Render()
				elseif InCombatLockdown() then
					ns.Print(L["%s opens with a click once the fight ends."]:format(name))
				end
			end })
	end
end

-- Alts on this server with a profession seen (the "Show Alts' Professions" option on): guid -> record.
local function AltsWithProfs()
	local out = {}
	if ns.Get("altProfs") == false or not ns.Store then return out end
	for guid, c in pairs(ns.Store.Alts()) do
		if type(c) == "table" and type(c.prof) == "table" then
			for line in pairs(c.prof) do
				if ns.LINES[line] then out[guid] = c break end
			end
		end
	end
	return out
end

-- An alt's cards, as last seen: no spells, no X; a press shows that profession's recipes they know.
local function AltCards(d, guid, c)
	d:Line(L["As of their last visit"], "tiny", "OFF")
	d:Gap(4)
	local lines = {}
	for line, p in pairs(c.prof) do
		if ns.LINES[line] and type(p) == "table" then lines[#lines + 1] = line end
	end
	table.sort(lines, function(a, b)
		local oa, ob = ORDER[a] or 0, ORDER[b] or 0
		if oa ~= ob then return oa < ob end
		return a < b
	end)
	for _, line in ipairs(lines) do
		local p = c.prof[line]
		local name = ns.Tips and ns.Tips.LineName(line) or tostring(line)
		Card(d, { key = line, icon = ns.Tips and ns.Tips.LineIcon and ns.Tips.LineIcon(line) or nil, name = name,
			skill = tonumber(p.skill) or 0, max = tonumber(p.max) or 0,
			tip = function(tip)
				tip:SetText(name)
				tip:AddLine(L["Click: show known recipes"], API.Accent())
			end,
			onClick = function() ns.Window.ShowAlt(guid, line) end })
	end
end

function Menu.ProfessionsPage(d)
	local alts = AltsWithProfs()
	if Menu.profsWho and not alts[Menu.profsWho] then Menu.profsWho = nil end
	-- The Character picker: this character, then the alts by name (Doc's D:Pickers, Daylight UI's
	-- own dropdown: a controller reaches it as any button).
	if next(alts) then
		-- (First and last name, owner 2026-12-10: on this client UnitName's second value is the last
		-- name; Store.Char's record keeps both, "Aria Brightwater", as the alts' records do.)
		local mine = ns.Store and ns.Store.Char and ns.Store.Char()
		local first, last = UnitName("player")
		local full = type(mine) == "table" and mine.name
			or (type(last) == "string" and last ~= "" and first and (first .. " " .. last)) or first
		local keys, values = { "me" }, { me = full or L["Character"] }
		local guids = {}
		for guid in pairs(alts) do guids[#guids + 1] = guid end
		table.sort(guids, function(a, b) return ns.NameLess(alts[a].name or "", alts[b].name or "") end)
		for _, guid in ipairs(guids) do
			keys[#keys + 1] = guid
			values[guid] = alts[guid].name or "?"
		end
		d:Pickers({ { label = L["Character"], keys = keys, values = values, current = Menu.profsWho or "me",
			onPick = function(key)
				Menu.profsWho = key ~= "me" and key or nil
				if d.Top then d:Top() end
				ns.Window.Render()
			end } })
		d:Gap(4)
	end
	if Menu.profsWho then
		AltCards(d, Menu.profsWho, alts[Menu.profsWho])
		return
	end
	MyCards(d)
	-- (Owner, 2026-12-10: no Alts, Tracking, Camping or Gathering buttons here: the alts are in the
	-- Character picker, tracking spells on their cards, Camping and Gathering chips on the title bar.
	-- Cooldowns and Disenchant have no other way in, so they stay.)
	local more = {}
	for _, part in ipairs(Menu.Parts()) do
		local kind = part.kind
		if kind == W.COOLS or kind == W.DISENCHANT then
			more[#more + 1] = { text = (Menu.PartTitle(kind)), onClick = function() ns.Window.ShowGather(kind) end }
		end
	end
	if #more > 0 then
		d:Gap(4)
		d:Buttons(more)
	end
end

-- The title bar's "more" chip: the Professions page, or off it again (back to the profession open).
function Menu.TogglePage()
	if W.gather == W.PROFS and W.win and W.win:IsVisible() then
		W.gather = nil
		local last = ns.Window.Last and ns.Window.Last()
		if last and last.gather == W.PROFS then last.gather = nil end
		ns.Window.Render()
		return
	end
	Menu.Close()
	ns.Window.ShowGather(W.PROFS)
end

-- The page for W.gather when it is one of these, else nil.
function Menu.PartPage(gather)
	if gather == W.PROFS then return Menu.ProfessionsPage end
	if gather == W.ALTS then return AltsPage end
	if gather == W.COOLS then return CooldownsPage end
	if gather == W.TRACK then return TrackingPage end
	if gather == W.GATHERING and ns.GatherPage then return ns.GatherPage.PartPage end
	if gather == W.DISENCHANT and ns.Disenchant then
		return function(d) ns.Disenchant.Page(d, { redraw = ns.Window.Render }) end
	end
	return nil
end

function Menu.CampPage(d)
	if ns.Camp then ns.Camp.Page(d, ns.Window.Render) end
end
