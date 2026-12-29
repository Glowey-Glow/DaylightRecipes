-- The pane: three tabs (Recipe, Missing, Route) over one scrolling page (a doc, Doc.lua; what the
-- pages say is Pages.lua). It sits in the frame DaylightUI docks to its profession window, or in one
-- of ours hung on DaylightMogul's window while Mogul runs the professions; the same page moves to
-- whichever is in use. With Glowey's Recipes' own profession window in use (Window.lua) the pane
-- isn't used at all.
-- With an enchant picked in the window beside, an enchant section sits flush along the pane's
-- bottom edge: the item it goes on (EnchantRow.lua, as in our own window's craft bar), Auto-replace,
-- and our own Enchant (the window's own Create can't use the kept item; Craft.Make can), with Next /
-- Done during a run. It stays while a run of ours is under way, on any tab.
-- Beside Daylight UI's own profession window, which from 2.1.2 shows a recipe's materials cost,
-- what it sells for and the profit itself, the Recipe tab leaves those to it (Pane.ProfitHanded;
-- asked once, the setting "duiProfit") and keeps what Daylight UI doesn't show.
local ADDON, ns = ...
if not ns.ok then return end
local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)

local API, me = ns.API, ns.me
local L = ns.L
local Doc, Pages, Craft = ns.Doc, ns.Pages, ns.Craft
local S = ns.state
local Color, Hex, Text = Doc.Color, Doc.Hex, Doc.Text

local Pane = {}
ns.Pane = Pane

local PAD = 14

local root, doc

-- The fold tab: DaylightUI's look for its damage meter's fold (a small bordered tab on the panel's
-- outer edge with a grip on it, tucked under the edge). Folded, the pane slides away and fades
-- out, and the tab stays against the profession window's edge to bring it back. Always shown.
-- Remembered between sessions in DaylightRecipesDB.
-- It sits at the host's top corner on the side the pane hangs from (never mid-edge), 14 down from
-- the corner, the same spot open (on the pane's edge) and folded (on the window's edge): the place
-- the shop panels' tabs have had since 2.5 (Shop.lua's PlaceTab was the reference).
-- Docked means flush: the pane we hang ourselves (on DaylightMogul's window) sits against its
-- host's visible edge with no gap, and shares the host's border line when the host wears
-- DaylightUI's shell (Seam, below). On DaylightUI's own window the pane is DaylightUI's frame,
-- placed by DaylightUI with its own gap (Craft.PANE_GAP = 6: DaylightUI/Craft/Window.lua:726,
-- 759-760), and its frames are not ours to move (API.md, "The game's rules still apply"): that
-- gap stays.
-- luacheck: read globals GetPhysicalScreenSize
local FOLDED_WIDTH = 1          -- AttachCraftPane takes no 0; at 1 the pane is out of sight
local TAB_DROP = 14             -- how far below the host's top corner it sits
local DUI_GAP = 6               -- DaylightUI's own gap between its window and a docked pane
local mogulSeam = 0             -- how far our pane on DaylightMogul's window tucks into it now
local shownWidth                -- the width the pane has now, while it slides
local foldTab
local slider                    -- drives the fold's slide
local function DB()
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	return DaylightRecipesDB
end
-- Folded for want of room (never saved, the player's own fold is DB().folded): out at its width it
-- would cover a window (Pane.Room). Daylight UI's window room lays its windows out without the panes
-- hung on its profession window (DaylightUI/Windows/Room.lua:28-38 home(); Craft.PanesWidth,
-- Craft/Window.lua:876, is read nowhere), so it put the Auction House flush beside that window,
-- under the pane (owner, 2026-12-15). As Glowey's Gear's window beside the Auction House, the pane
-- folds to its tab instead (GloweyLib Dock.lua: a pane that would cover an obstacle folds).
local blocked = false
local Slide                     -- (below) the pane to its fold or width now
local function Folded() return DB().folded == true or blocked end
local function TargetWidth() return Folded() and FOLDED_WIDTH or ns.Get("paneWidth") end
local duiPane, mogulPane
local tab = "recipe"
local filter = ""
local searchSerial = 0

-- What the pages are handed: a pick in DaylightUI's window, a redraw, the search.
local ctx = {
	make = true,
	redraw = function() Pane.Render() end,
	pick = function(spell)
		if S.mode == "dui" and API.SelectCraftRecipe then API.SelectCraftRecipe(spell) end
	end,
}

-- ---------------------------------------------------------------------------------------------
-- Frame
-- ---------------------------------------------------------------------------------------------

local function PaintTabs()
	-- (Show Missing Tab off: the Missing tab hidden, the tabs after it closing up; on it, Recipe.)
	local noMissing = ns.MissingOn and not ns.MissingOn()
	if noMissing and tab == "missing" then tab = "recipe" end
	local last
	for _, b in ipairs(root.tabs) do
		local gone = noMissing and b.key == "missing"
		b:SetShown(not gone)
		if not gone then
			b:ClearAllPoints()
			if last then
				b:SetPoint("LEFT", last, "RIGHT", 2, 0)
			else
				b:SetPoint("TOPLEFT", root, "TOPLEFT", PAD - 8, -10)
			end
			last = b
			local on = b.key == tab
			if on then
				b.text:SetTextColor(Color("VALUE"))
				b.line:SetColorTexture(API.Accent())
				b.line:Show()
			else
				b.text:SetTextColor(Color(b:IsMouseOver() and "VALUE" or "LABEL"))
				b.line:Hide()
			end
			b:SetWidth(math.ceil(b.text:GetStringWidth()) + 16)
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The enchant section (along the bottom edge)
-- ---------------------------------------------------------------------------------------------

local ENCH_BAR = 44       -- its buttons' line, under the item
local ench                -- the section, built with the pane
local PaintEnchant

-- The enchant the section is for: a run of ours under way (on any tab), else the enchant picked in
-- the window beside while the Recipe tab is up. Never for someone else's linked recipes.
local function EnchantSpell()
	local run = Craft.Making()
	if run then return run.spell end
	local spell = S.recipe
	if S.linked or tab ~= "recipe" or type(spell) ~= "number" then return nil end
	if Craft.IsEnchant(spell) then return spell end
	return nil
end

local function EnchantCount()
	return ench.amount.Read(S.recipe)
end

local function BuildEnchant()
	local f = CreateFrame("Frame", nil, root)
	f:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
	f:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
	f:Hide()
	local line = f:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, 0)
	line:SetPoint("TOPRIGHT", 0, 0)
	line:SetColorTexture(1, 1, 1, 0.06)
	f.row = ns.EnchantRow.New(f, { pad = PAD, stacked = true, onChange = function() PaintEnchant() end })
	f.row:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	f.row:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
	f.row:Show()
	f:SetHeight(f.row:GetHeight() + ENCH_BAR)

	-- Enchant (Next during a run). A plain button: the window beside has its own main one.
	f.make = API.Button(f, L["Enchant"], 26)
	f.make:SetPoint("RIGHT", f, "BOTTOMRIGHT", -PAD, ENCH_BAR / 2)
	f.make:SetScript("OnClick", function()
		local run = Craft.Making()
		if run then
			if run.paused then Craft.Continue() end
			return
		end
		local spell = EnchantSpell()
		-- (It goes on the kept item, as many times as asked: Craft.Make finds it.)
		if not spell then return end
		local n = EnchantCount()
		Craft.Make(spell, n, nil, ench.amount.Entry())
	end)
	f.done = API.Button(f, L["Done"], 26)
	f.done:SetPoint("RIGHT", f.make, "LEFT", -8, 0)
	f.done:SetScript("OnClick", function() Craft.Cancel() end)
	f.done:Hide()

	f.plus = API.Button(f, "+", 26)
	f.plus:SetWidth(26)
	f.plus:SetPoint("RIGHT", f.make, "LEFT", -12, 0)
	f.count = API.Input(f, { numeric = true })
	f.count:SetSize(46, 26)
	f.count:SetPoint("RIGHT", f.plus, "LEFT", -4, 0)
	f.count:SetText("1")
	f.count:SetJustifyH("CENTER")
	-- (The amount is the picked enchant's own: Craft.AmountBox.)
	f.amount = Craft.AmountBox(f.count)
	f.count:HookScript("OnTextChanged", function()
		if ns.Sim and ns.Sim.On() then return end
		if f.verb and f.count:IsShown() and f.make.text:GetText() ~= Craft.Words(f.verb, S.recipe, EnchantCount(), f.amount.Entry()) then PaintEnchant() end
	end)
	f.minus = API.Button(f, "-", 26)
	f.minus:SetWidth(26)
	f.minus:SetPoint("RIGHT", f.count, "LEFT", -4, 0)
	local function Step(by) f.count:SetText(tostring(math.max(1, EnchantCount() + by))) end
	f.plus:SetScript("OnClick", function() Step(IsShiftKeyDown() and 10 or 1) end)
	f.minus:SetScript("OnClick", function() Step(IsShiftKeyDown() and -10 or -1) end)

	f.status = Text(f, "body", "LEFT")
	f.status:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, ENCH_BAR / 2)
	f.status:SetWordWrap(false)
	f.status:Hide()
	return f
end

-- The section shown (or not) for what's picked and what's being made; the page above ends at it.
PaintEnchant = function()
	if not ench then return end
	local scroll = doc.scroll
	local spell = EnchantSpell()
	if not spell then
		ench:Hide()
		scroll:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 10)
		return
	end
	ench:Show()
	scroll:SetPoint("BOTTOMRIGHT", ench, "TOPRIGHT", 0, 0)
	-- (The item's name and hint wrap inside the pane's width; the section is as tall as they need.)
	local target = ench.row:Update(spell, shownWidth or TargetWidth())
	ench:SetHeight(ench.row:GetHeight() + ENCH_BAR)
	local run = Craft.Making()
	local f = ench
	local counting = not run and target ~= nil
	f.minus:SetShown(counting)
	f.count:SetShown(counting)
	f.plus:SetShown(counting)
	f.done:SetShown(run ~= nil and run.paused == true)
	f.status:Hide()
	if run then
		if run.paused then
			-- Between two enchants of a run: Next (one enchant a click) and Done.
			f.make.text:SetText(L["Next (%d Left)"]:format(run.count - run.done))
			f.make.SetOff(false)
			f.make:Show()
			f.status:SetText(L["%d of %d Done"]:format(run.done, run.count))
			f.status:SetTextColor(Color("LABEL"))
			if ns.Guide then ns.Guide.Offer("enchant") end
		else
			f.make:Hide()
			f.status:SetText(L["Making %d of %d"]:format(math.min(run.done + 1, run.count), run.count))
			f.status:SetTextColor(API.Accent())
		end
	else
		local info = Craft.TS("GetRecipeInfo", spell)
		local verb = type(info) == "table" and info.alternateVerb
		if type(verb) ~= "string" or verb == "" then verb = L["Enchant"] end
		f.verb = nil
		f.amount.Fill(spell)
		-- (With no item in the slot there is no count to see: one, and the word alone says it.)
		f.verb = counting and verb or nil
		f.make.text:SetText(counting and Craft.Words(verb, spell, EnchantCount(), f.amount.Entry()) or verb)
		f.make.SetOff((type(info) == "table" and info.disabled == true) or Craft.Count(spell) < 1)
		f.make:Show()
	end
	if f.make.FitWidth then f.make.FitWidth(96) end
	if f.done.FitWidth then f.done.FitWidth(80) end
	-- (The run's count on the left, only where it fits whole: Next says what's left as well.)
	if run then
		local room = (shownWidth or TargetWidth()) - 2 * PAD - 12
		if f.make:IsShown() then room = room - f.make:GetWidth() end
		if f.done:IsShown() then room = room - f.done:GetWidth() - 8 end
		f.status:SetShown(f.status:GetStringWidth() <= room)
	end
end

-- What the tour of enchanting runs lights while the pane is in use (RecipesGuide.lua).
function Pane.EnchantPart()
	if ench and ench:IsVisible() then return ench end
	return nil
end

-- A craft of ours started, moved on or ended, or the kept item or Auto-replace changed (Craft.lua).
function Pane.CraftChanged()
	if not (ench and root:IsVisible()) or Folded() then return end
	local was = ench:IsShown()
	PaintEnchant()
	-- (The section came or went: the page above takes the room. Else only buttons changed: the
	-- controller's cursor finds them again.)
	if ench:IsShown() ~= was then
		ns.Changed()
	elseif ns.Pad and ns.Pad.On() then
		ns.Pad.Settle()
	end
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:Hide()
	-- Drawn while its window was shut: draw again once it shows.
	root:SetScript("OnShow", function() ns.Changed() end)
	-- (A page's secure stand-in over one of its buttons goes with it: SecureOver.lua.)
	root:SetScript("OnHide", function() if ns.SecureOver then ns.SecureOver.Hide() end end)
	root.tabs = {}
	-- (missing: the recipes not known, named To Learn as in the window since 2026-12-16; the key stays,
	-- for API.Showing("missing").)
	for i, spec in ipairs({ { "recipe", L["Recipe"] }, { "missing", L["To Learn"] }, { "route", L["Route"] } }) do

		local b = CreateFrame("Button", nil, root)
		b.key = spec[1]
		b:SetHeight(26)
		b.text = Text(b, "body")
		b.text:SetPoint("CENTER", 0, 1)
		b.text:SetText(spec[2])
		b.line = b:CreateTexture(nil, "ARTWORK")
		b.line:SetHeight(2)
		b.line:SetPoint("BOTTOMLEFT", 6, 0)
		b.line:SetPoint("BOTTOMRIGHT", -6, 0)
		b:SetScript("OnClick", function()
			if tab == b.key then return end
			tab = b.key
			if doc then doc:Top() end
			Pane.Render()
		end)
		b:SetScript("OnEnter", PaintTabs)
		b:SetScript("OnLeave", PaintTabs)
		if i == 1 then
			b:SetPoint("TOPLEFT", root, "TOPLEFT", PAD - 8, -10)
		else
			b:SetPoint("LEFT", root.tabs[i - 1], "RIGHT", 2, 0)
		end
		root.tabs[i] = b
	end
	root.skill = Text(root, "small", "RIGHT")
	root.skill:SetPoint("TOPRIGHT", root, "TOPRIGHT", -PAD, -18)
	root:SetClipsChildren(true)

	root.search = API.Input(root, { search = true, hint = L["Search"],
		onChange = function(text)
			if ns.Sim and ns.Sim.On() then return end
			text = ns.Fold(text)
			if text == filter then return end
			filter = text
			-- One search a moment after the last key, not one per key (each goes over every recipe).
			searchSerial = searchSerial + 1
			local serial = searchSerial
			C_Timer.After(0.15, function()
				if serial ~= searchSerial then return end
				if doc then doc:Top() end
				Pane.Render()
			end)
		end })
	root.search:SetPoint("TOPLEFT", root, "TOPLEFT", PAD, -44)
	root.search:SetPoint("TOPRIGHT", root, "TOPRIGHT", -PAD, -44)

	doc = Doc.New(root, { pad = PAD, redraw = function() Pane.Render() end, idle = Folded })
	doc.scroll:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 10)
	ench = BuildEnchant()
	-- A controller in the pane (W4, the owner's decision D8: route 1). The pane sits inside Daylight
	-- UI's profession window, whose keys are its own (DaylightUI/Pad.lua entriesOf reads the focused
	-- window's padKeys), so a page button that stands in for a secure action (Learn Pattern, the
	-- route's Cooking and First Aid rows: SecureOver.lua's padSecure) did nothing on A. The pane takes
	-- the D-pad as Daylight UI's own popups do (Host.PadPopup, GloweyLib Host MINOR 18: Daylight UI
	-- 2.8.1's Pad.Popup, version-gated and pcall'd), with one key of its own: A on such a stop carries
	-- its secure action. Every other stop keeps Daylight UI's own A. Out of a fight only (attributes
	-- can't change in one: the entry is left out). Standalone, on an older Daylight UI or when
	-- Pad.Popup fails, the pane stays mouse-only as before (failed: nothing more to undo).
	-- (Listed for the controller without taking the focus from the profession window it sits
	-- beside: FrameControlsManager skips auto-focus for a frame with skipGamepadAutoFocus,
	-- blizzard_gamepadsharedutility/framecontrolsmanager.lua:419, 433, 565; Blizzard's ready
	-- check and role poll set it the same way, readycheck.lua:134, rolepoll.lua:80.)
	root.skipGamepadAutoFocus = true
	local H = ns.Host
	if H and type(H.PadPopup) == "function" then
		local function Stand(at)
			return type(at) == "table" and type(at.padSecure) == "function" and not InCombatLockdown()
		end
		local keys = {
			{ key = "A",
				label = function(at) return Stand(at) and at.text and at.text.GetText and at.text:GetText() or nil end,
				when = Stand,
				secure = function(at)
					if not Stand(at) then return nil end
					local ok, attrs = pcall(at.padSecure)
					return ok and type(attrs) == "table" and attrs or nil
				end,
				after = function(at)
					if type(at) == "table" and type(at.secureAfter) == "function" then pcall(at.secureAfter) end
				end },
		}
		local ok, err = pcall(H.PadPopup, root, nil, { keys = keys, failed = function() end })
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

-- The pane in use: DaylightUI's docked one, or ours on Mogul's window.
local function Host()
	if S.mode == "mogul" then return mogulPane end
	if not duiPane then
		shownWidth = TargetWidth()
		duiPane = me.AttachCraftPane(shownWidth)
	end
	return duiPane
end

-- The window DaylightUI's docked pane hangs on (DaylightUI's profession window), once it exists.
function Pane.HostWindow()
	local parent = duiPane and duiPane:GetParent()
	if parent and parent ~= UIParent then return parent end
	return nil
end

-- How far a pane of ours tucks into its host so the two share one border line, the way
-- DaylightUI's threat meter hangs on its damage meter (DaylightUI_InfoPanel/ThreatMeter.lua:458-466:
-- moved in by the host's border, Pixel.Px(h, Style.BorderPx(h))). 0 for a host without DaylightUI's
-- bordered shell: flush at its edge, no overlap.
--   - Whether the host wears that shell: Style.GetShell(frame) (DaylightUI/Style.lua:988), which the
--     threat meter asks of its host the same way. It is not part of DaylightUI's API, so it is read
--     guarded and nothing is ever changed through it; without it there is no overlap.
--   - The border's thickness: the player's setting "general" > borderPx (default 8: DaylightUI/
--     DB.lua:52), read the sanctioned way (API.GetSetting: API.md, "Read settings"), in screen
--     pixels; one screen pixel is 768 / the screen's physical height, over the frame's effective
--     scale (DaylightUI/Pixel.lua:11-28; GetPhysicalScreenSize: Blizzard_APIDocumentationGenerated/
--     ScreenDocumentation.lua:19).
--   - A shell can have a thickness of its own (its opts.borderPx: DaylightUI/Style.lua:994-1003), and
--     DaylightUI's own docking asks the host's shell for it (Style.BorderPx(h): ThreatMeter.lua:420,
--     459). Asked first, guarded the same way; the general setting is the fallback.
local function Seam(host)
	local D = _G.DaylightUI
	local style = type(D) == "table" and D.Style
	local get = type(style) == "table" and style.GetShell
	if type(get) ~= "function" then return 0 end
	local ok, shell = pcall(get, host)
	if not ok or type(shell) ~= "table" then return 0 end
	if type(shell.opts) == "table" and shell.opts.noBorder == true then return 0 end
	local px
	local own = style.BorderPx
	if type(own) == "function" then
		local got, value = pcall(own, host)
		if got and type(value) == "number" then px = value end
	end
	if px == nil then
		local okPx, value = pcall(API.GetSetting, "general", "borderPx")
		if okPx then px = value end
	end
	if type(px) ~= "number" or px <= 0 then return 0 end
	local height
	if type(GetPhysicalScreenSize) == "function" then
		local _, h = GetPhysicalScreenSize()
		height = h
	end
	if type(height) ~= "number" or height <= 0 then return 0 end
	local scale = host:GetEffectiveScale()
	if type(scale) ~= "number" or scale <= 0 then return 0 end
	return px * 768 / height / scale
end

-- Our pane on DaylightMogul's window: flush against its visible right edge (no gap), one border
-- line between them. Placed again whenever it's drawn (the border's thickness is a setting).
local function PlaceMogul()
	local win = mogulPane and mogulPane:GetParent()
	if not win then return end
	mogulSeam = Seam(win)
	mogulPane:ClearAllPoints()
	mogulPane:SetPoint("TOPLEFT", win, "TOPRIGHT", -mogulSeam, 0)
	mogulPane:SetPoint("BOTTOMLEFT", win, "BOTTOMRIGHT", -mogulSeam, 0)
end

function Pane.AttachMogul(win)
	if type(win) ~= "table" or not win.CreateTexture then return end
	if not mogulPane then
		mogulPane = CreateFrame("Frame", "DaylightRecipesPane", win)
		mogulPane:SetWidth(shownWidth or TargetWidth())
		mogulPane:EnableMouse(true)
		ns.SkinWindow(mogulPane)
	end
	PlaceMogul()
end

function Pane.Root() return root end   -- (tests)
function Pane.Tab() return foldTab end  -- (tests)

function Pane.Shown()
	return root ~= nil and root:IsVisible()
end

-- Whether the pane is the one in use (not Glowey's Recipes' own window).
local function InUse() return S.mode == "dui" or S.mode == "mogul" end

-- ---------------------------------------------------------------------------------------------
-- Cost and profit: Daylight UI's window shows them too
-- ---------------------------------------------------------------------------------------------
-- Daylight UI 2.1.2's profession window has a Profit section on its recipe side (Materials, Sells
-- for, Auction House cut, Profit: DaylightUI\Craft\Recipe.lua:411-437) and a Profit chip over its
-- list (Craft\List.lua:92-124). Both show while its Profit.On() holds (Craft\Profit.lua:27-30):
-- its Auction House's prices are published (DaylightUI.AuctionPrices, set at login by
-- DaylightUI_AuctionHouse\Bridge.lua:36-40 unless DaylightMogul owns the house) and its setting
-- "profit" isn't off (the Professions module's, on by default: Craft\Defaults.lua:13,
-- Craft\Options.lua:25-27, Craft\Module.lua:25). With our pane docked to that window the Recipe
-- tab then said the same twice, with slightly different numbers (its prices are the usual ones,
-- its materials the cheapest of buying and making; ours the lowest seen).
-- So by default the pane leaves the materials total and the Auction House's "sells for" and
-- profit to Daylight UI's window, and keeps what that doesn't show: each material's price and
-- where from, the cost per skill point, the vendor's and disenchanting's value. Asked once, the
-- first time both would show (the answer kept per account: DaylightRecipesDB.duiProfitAsked, the
-- setting "duiProfit"), and changed any time in the options.
-- Only beside Daylight UI's own window (S.mode "dui"): never in our own window, nor beside
-- DaylightMogul's (Daylight UI shows no profit there: Craft\Options.lua:27).

local function DaylightAtLeast(a, b, c)
	local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
	if type(meta) ~= "function" then return false end
	local ok, version = pcall(meta, "DaylightUI", "Version")
	if not ok or type(version) ~= "string" then return false end
	local x, y, z = version:match("^(%d+)%.(%d+)%.?(%d*)")
	if not x then return false end
	x, y, z = tonumber(x), tonumber(y), tonumber(z) or 0
	if x ~= a then return x > a end
	if y ~= b then return y > b end
	return z >= c
end

-- Whether Daylight UI's window has prices to work profit out from: the same test as its own
-- (DaylightUI/Craft/Profit.lua's source(), 2.5.4): with its Professions setting "profitPrices" on
-- "auctionator" (2.5.4 and later) and Auctionator's API.v1.GetAuctionPriceByItemID there,
-- Auctionator's prices; else its Auction House's (DaylightUI.AuctionPrices, absent while that
-- module is off or DaylightMogul owns the house).
local function DaylightPrices()
	local ok, from = pcall(API.GetSetting, "Professions", "profitPrices")
	if ok and from == "auctionator" then
		local a = rawget(_G, "Auctionator")
		local v1 = type(a) == "table" and type(a.API) == "table" and a.API.v1
		if type(v1) == "table" and type(v1.GetAuctionPriceByItemID) == "function" then return true end
	end
	local prices = DUI.AuctionPrices
	return type(prices) == "table" and type(prices.Item) == "function"
end

-- Whether Daylight UI's profession window can show a recipe's cost and profit at all: 2.1.2 or
-- later, its Professions module on, not handed to DaylightMogul, and prices to read (above).
-- (For the option: there's nothing to choose without it.)
function Pane.ProfitCould()
	if type(DUI) ~= "table" or DUI.craftMogul == true then return false end
	if not DaylightAtLeast(2, 1, 2) then return false end
	if not DaylightPrices() then return false end
	local ok, on = pcall(API.IsModuleEnabled, "Professions")
	return ok and on == true
end

-- Whether it is showing them right now beside our pane: all of the above, the pane docked to
-- its window, and its own "Profit" setting not switched off.
function Pane.ProfitApplies()
	if S.mode ~= "dui" or not Pane.ProfitCould() then return false end
	local ok, profit = pcall(API.GetSetting, "Professions", "profit")
	return ok and profit ~= false
end

-- Whether the pane's Recipe tab leaves cost and profit to Daylight UI's window: it shows them,
-- and the player hasn't asked to keep both.
function Pane.ProfitHanded()
	return Pane.ProfitApplies() and ns.Get("duiProfit") ~= false
end

-- Something else of Daylight UI's or of a Daylight plugin is up (its setup guide, tour or a
-- question; a plugin's welcome, What's New or tour, ours included: _G.DaylightGuides, Guide.lua),
-- or a fight is on: our question waits.
-- The order at login is the welcome or What's New first, then Professionally Lost's retirement
-- question (Retire.lua), each only once the one before is closed (Guide.Busy). This question takes
-- its turn after both: it waits while Guide.Busy holds (the welcome or the note not yet decided or
-- still up, a tour, Daylight UI's own guides), while that question is still to come at this login
-- (Retire.Due, when it has one) and while it is up (it holds our mark in _G.DaylightGuides, looked
-- at below). And while this question is up it holds that mark itself (Guide.Hold), which Guide.Busy
-- counts, so the other waits for it in turn: the two are never up together.
local DAYLIGHT_DIALOGS = { "DaylightUIInstaller", "DaylightUITour", "DaylightUITourAsk", "DaylightUIAsk",
	"DaylightUIQuestieChoice" }
local function Busy()
	if InCombatLockdown() then return true end
	if ns.Guide and ns.Guide.Busy and ns.Guide.Busy() then return true end
	if ns.Guide and ns.Guide.Welcoming and ns.Guide.Welcoming() then return true end
	if ns.Retire and ns.Retire.Due and ns.Retire.Due() then return true end
	if ns.Sources and ns.Sources.Due and ns.Sources.Due() then return true end
	-- (Up is shown, whatever its alpha: Guide.lua, Up. The last two close through Daylight UI's
	-- Windows/Feel.lua, Close, which hides them.)
	for _, name in ipairs(DAYLIGHT_DIALOGS) do
		local f = _G[name]
		if type(f) == "table" and f.IsShown and f:IsShown() then return true end
	end
	local guides = _G.DaylightGuides
	if type(guides) == "table" then
		for _, on in pairs(guides) do
			if on then return true end
		end
	end
	return false
end

-- Asked once, the first time the pane's Recipe tab and Daylight UI's Profit section would show
-- side by side. (The game's own question box, as our other one-time questions: Swap.lua's,
-- Tips.lua's; a controller answers it as it does the game's.)
local asking = false
local function AskProfit()
	local db = DB()
	if db.duiProfitAsked or asking or not Pane.ProfitApplies() then return end
	asking = true
	local tries = 0
	local function try()
		tries = tries + 1
		if db.duiProfitAsked or not Pane.ProfitApplies() then
			asking = false
			return
		end
		if Busy() then
			-- (A while longer; given up for now after a few minutes, asked again another time.)
			if tries < 60 then C_Timer.After(3, try) else asking = false end
			return
		end
		asking = false
		StaticPopupDialogs.DAYLIGHTRECIPES_DUI_PROFIT = {
			text = L["Daylight UI's profession window now shows materials cost and profit. Leave those to it in the Docked Pane?\n\nThe pane keeps the rest: each material's price, cost per skill point, vendor and disenchant value. Change it later in Glowey's Recipes' options."],
			button1 = L["Use Daylight UI's"],
			button2 = L["Keep Both"],
			OnAccept = function() pcall(DUI.Set, DUI, ADDON, "duiProfit", true) end,
			OnCancel = function(_, _, reason)
				if reason == "clicked" then pcall(DUI.Set, DUI, ADDON, "duiProfit", false) end
			end,
			-- (Answered or put away: the retirement question, if it was waiting, may come.)
			OnHide = function() if ns.Guide and ns.Guide.Hold then ns.Guide.Hold("profit", false) end end,
			timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
		}
		if ns.Guide and ns.Guide.Hold then ns.Guide.Hold("profit", true) end
		-- (Marked asked once its box shows; the game may show none: asked again another time.)
		if StaticPopup_Show("DAYLIGHTRECIPES_DUI_PROFIT") then
			db.duiProfitAsked = true
		elseif ns.Guide and ns.Guide.Hold then
			ns.Guide.Hold("profit", false)
		end
	end
	C_Timer.After(1, try)
end
Pane.AskProfit = AskProfit

-- Whether the page now drawn is waiting on this item's data.
function Pane.Waiting(itemID)
	return doc ~= nil and doc:Waiting(itemID)
end

-- The Route tour while the pane is in use and out (RecipesGuide.lua): one of its tabs shown for the tour, and the tab the
-- player had back at its end. False while the pane isn't on screen. (It shows the tours' sample profession meanwhile:
-- Modules/TourSample.lua.)
local tourTab
local tourBoxes, tourScroll      -- the count box and how far the page was scrolled, for the tour's end
function Pane.TourShow(key)
	if not Pane.Shown() or Folded() then return false end
	if not tourTab then
		tourTab, tourScroll = tab, doc.scroll:GetVerticalScroll() or 0
		if ns.Sim and ns.Sim.Start(S.mode) then
			tourBoxes = ns.Craft.TourBoxes()
			ns.Sim.Shield(root)
		end
	end
	tab = key
	doc:Top()
	Pane.Render()
	return true
end
function Pane.TourDone()
	if not tourTab then return end
	tab, tourTab = tourTab, nil
	if tourBoxes then tourBoxes() end
	tourBoxes = nil
	if ns.Sim then ns.Sim.Stop() end
	if Pane.Shown() then
		doc:Top()
		Pane.Render()
		doc.scroll:SetVerticalScroll(tourScroll)
	end
end

-- Whether the missing list is what's on show.
function Pane.ShowingMissing()
	return Pane.Shown() and tab == "missing" and not Folded()
end

-- Whether this one of the pane's tabs ("recipe", "missing", "route") is on show (API.Showing).
function Pane.Showing(key)
	return Pane.Shown() and tab == key and not Folded()
end

-- The lists between this account's characters, over the route: the pane has no Gathering or Professions page
-- (UI/WorkListPage.lua's Pane). In a pcall of their own: a fault here never takes the route along.
local listed, listHigh = false, 0   -- whether the last draw of the Route tab had any, and how tall they were
local listPresses, holdLists = 0, nil   -- the doc's presses at that draw, and what keeps the lists' end where it was (D:Keep)
local function Lists(d)
	listed = false
	local P = ns.WorkListPage
	-- (The Default Window too: the pane hangs on DaylightMogul's window then, Core.lua's TRADE_SKILL_SHOW.)
	if ns.Get("window") == "recipes" or not (P and P.Pane) then return end
	local top = d.y
	local ok, drew = pcall(P.Pane, d)
	if not ok then
		geterrorhandler()(drew)
		d:Line(L["Something went wrong drawing this page."], "small", "BAD")
	end
	listed = ok and drew == true
	-- (Taller or shorter than last time: Switch's held slot is let go (Doc's D:Pin), or the page would scroll by the
	-- difference under a press on a list's button.)
	local high = d.y - top
	if high ~= listHigh then
		d:Unpin()
		-- (By the player's own press, with the lists scrolled out of sight above: the route stays where it is on screen.
		-- A row that keeps its own place (d.keep) does that already.)
		if holdLists and not d.keep and d:Presses() ~= listPresses and (d.scroll:GetVerticalScroll() or 0) >= top + listHigh then holdLists() end
	end
	listHigh, listPresses = high, d:Presses()
	holdLists = d:Keep("lists")
end

-- Whether the Route tab is on show with lists on it: what is on hand changes them (Core.lua's ns.ShowingPlan).
function Pane.ShowingPlan()
	return listed and Pane.Showing("route")
end

function Pane.Render()
	if not InUse() then return end
	local host = Host()
	if not host then return end
	if not root then Build() end
	if root:GetParent() ~= host then
		root:SetParent(host)
		root:ClearAllPoints()
		root:SetAllPoints(host)
	end
	root:Show()
	if host == mogulPane then PlaceMogul() end
	if not host:IsVisible() then return end
	-- (No room beside the window now, or room again: it slides there, and draws at its end.)
	if Pane.Room(true) then return Slide() end

	-- Folded (after a reload, or the window reopened): out of sight at once. A slide fades it itself.
	if not (slider and slider:GetScript("OnUpdate")) then host:SetAlpha(Folded() and 0 or 1) end
	Pane.PlaceTab(host)
	if Folded() then return end

	PaintTabs()
	local width = shownWidth or TargetWidth()
	-- The tabs' width.
	local tabsW = PAD - 8
	for _, b in ipairs(root.tabs) do
		if b:IsShown() then tabsW = tabsW + b:GetWidth() + 2 end
	end
	local missing = tab == "missing"
	root.search:SetShown(missing)
	root.search:ClearAllPoints()
	root.search:SetPoint("TOPLEFT", root, "TOPLEFT", PAD, -44)
	root.search:SetPoint("TOPRIGHT", root, "TOPRIGHT", -PAD, -44)
	local scroll = doc.scroll
	scroll:ClearAllPoints()
	scroll:SetPoint("TOPLEFT", root, "TOPLEFT", 0, missing and -(44 + root.search:GetHeight() + 8) or -40)
	scroll:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 10)
	-- (An enchant picked, or a run of ours under way: the enchant section, the page ending above it.)
	PaintEnchant()

	if S.name and (S.max or 0) > 0 then
		root.skill:SetText(Hex(Color("LABEL")) .. S.name .. "|r  " .. S.skill .. " / " .. S.max)
		root.skill:SetTextColor(Color("VALUE"))
		-- (Too long for the room right of the tabs, in a narrow pane: the skill alone, or nothing when
		-- even that would run into them; the profession window beside shows it too.)
		local room = width - PAD - tabsW - 8
		if root.skill:GetStringWidth() > room then root.skill:SetText(S.skill .. " / " .. S.max) end
		if root.skill:GetStringWidth() > room then root.skill:SetText("") end
	else
		root.skill:SetText("")
	end

	doc:Begin()
	ctx.filter = filter
	local ok, err
	if missing then
		ok, err = pcall(Pages.Missing, doc, ctx)
	elseif tab == "route" and ns.RoutePage then
		-- (The route of the profession open beside: RoutePage.lua, the window's Route tab's page.)
		-- (again: RoutePage.Draw can start the page over, and the lists are drawn again with it.)
		Lists(doc)
		ctx.again = Lists
		ok, err = pcall(ns.RoutePage.Draw, doc, ctx)
	else
		-- (Beside Daylight UI's window, which shows cost and profit itself: without ours, by
		-- default; the first time, asked.)
		ok, err = pcall(Pages.Recipe, doc, Pane.ProfitHanded())
		AskProfit()
	end
	if not ok then
		geterrorhandler()(err)
		doc:Line(L["Something went wrong drawing this page."], "small", "BAD")
	end
	doc:Finish()
end
-- (A tour's sample in the pane: drawn with it. While our own window shows it, the pane stays the player's.)
if ns.Sim then
	local draw = Pane.Render
	local scoped = ns.Sim.Scoped(draw)
	function Pane.Render()
		if ns.Sim.Mode() == S.mode then return scoped() end
		return draw()
	end
end

-- The pane's width now, on whichever host there is (DaylightUI's through AttachCraftPane, so its
-- window and the ones beside it make room).
local function ApplyWidth(w)
	shownWidth = w
	if duiPane then me.AttachCraftPane(w) end
	if mogulPane then
		mogulPane:SetWidth(w)
		ns.SkinWindow(mogulPane)
	end
end

function Pane.Resize()
	ApplyWidth(TargetWidth())
	if Pane.Shown() then ns.Changed() end
end

-- The tab is Daylight UI's own fold tab's look (GloweyLib Host.FoldTab, MINOR 19: a thin border,
-- not the look's full one, which left a 14-wide tab all rim; its chevron, gray, in the accent under
-- the mouse).
local function PaintGrip(hover)
	if foldTab then ns.Host.FoldLit(foldTab, hover) end
end

local function BuildTab()
	foldTab = ns.Host.FoldTab(UIParent)
	foldTab:SetIgnoreParentAlpha(true)   -- it stays while the folded pane fades out
	PaintGrip(false)
	foldTab:SetScript("OnClick", function() Pane.SetFolded(not Folded()) end)
	foldTab:SetScript("OnEnter", function(self)
		PaintGrip(true)
		-- (Folded for lack of room, Pane.Room: a press can't open it yet, so the tip says when it will.)
		ns.Host.Tip(self, Folded() and L["Open Glowey's Recipes"] or L["Fold Glowey's Recipes Away"],
			blocked and L["Opens when there is room beside the window."] or nil, nil, "ANCHOR_RIGHT")
	end)
	foldTab:SetScript("OnLeave", function()
		PaintGrip(false)
		GameTooltip:Hide()
	end)
end

-- The tab at the host's top corner, on the side the pane hangs from: on the pane's outer edge
-- while it's open, on the window's edge (where the pane folds into) while folded, 14 down from the
-- corner either way, and under that edge's border by the border's whole width (Host.FoldFit, as
-- Daylight UI's own tab: DaylightUI_InfoPanel/Panel.lua:1000-1016), so what shows is 14 wide
-- whatever the border.
function Pane.PlaceTab(host)
	if not host then return end
	if not foldTab then BuildTab() end
	if foldTab:GetParent() ~= host then
		foldTab:SetParent(host)
		foldTab:SetIgnoreParentAlpha(true)
	end
	local folded = Folded()
	-- (Folded, it hangs from the window the pane is docked to: the pane's parent on both hosts.)
	local edge = folded and host:GetParent() or host
	local tuck = ns.Host.FoldFit(foldTab, edge, "right", not folded) or 0
	-- (Under the pane too, which it is the child of.)
	foldTab:SetFrameLevel(math.max(0, math.min(foldTab:GetFrameLevel(), host:GetFrameLevel() - 1)))
	foldTab:ClearAllPoints()
	if folded then
		-- (The window's own right edge: the host's left, less the gap its dock has.)
		local gap = host == mogulPane and -mogulSeam or DUI_GAP
		foldTab:SetPoint("TOPLEFT", host, "TOPLEFT", -gap - tuck, -TAB_DROP)
	else
		foldTab:SetPoint("TOPLEFT", host, "TOPRIGHT", -tuck, -TAB_DROP)
	end
	foldTab:Show()
end

-- The pane slides to what it should be now (Folded(): the player's fold or no room), at DaylightUI's
-- NORMAL speed: folding narrows the pane as it fades out, opening widens it as it fades in and draws
-- the page at the end.
Slide = function()
	local folded = Folded()
	local host = Host()
	local from, to = shownWidth or TargetWidth(), TargetWidth()
	local duration = (API.Speed and API.Speed.NORMAL) or 0.2
	if host then API.Fade(host, folded and 0 or 1, duration) end
	if root and not folded then Pane.Render() end
	if from == to then
		ApplyWidth(to)
		if host then Pane.PlaceTab(host) end
		return
	end
	slider = slider or CreateFrame("Frame")
	local elapsed = 0
	slider:SetScript("OnUpdate", function(self, dt)
		elapsed = elapsed + dt
		local t = math.min(1, elapsed / duration)
		t = 1 - (1 - t) * (1 - t)   -- ease out
		ApplyWidth(math.floor(from + (to - from) * t + 0.5))
		if t >= 1 then
			self:SetScript("OnUpdate", nil)
			if host then Pane.PlaceTab(host) end
			if not Folded() then ns.Changed() end
		end
	end)
end

-- The pane's spot out at its full width, beside the window it hangs on (UIParent units), and that
-- window: Daylight UI's profession window holds its pane Craft.PANE_GAP (6) off its right edge
-- (Craft/Window.lua:891), ours on DaylightMogul's tucks in by the window's border (PlaceMogul).
local function OutRect(host)
	local win = host and host:GetParent()
	local Dk = ns.Dock
	if not (win and win ~= UIParent and win:IsVisible() and Dk and Dk.RectOf) then return nil end
	local r = Dk.RectOf(win)
	local wk, uk = win:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if not (r and type(wk) == "number" and type(uk) == "number" and uk > 0) then return nil end
	local k = wk / uk
	local gap = host == mogulPane and -mogulSeam or DUI_GAP
	local l = r.r + gap * k
	return { l = l, r = l + (tonumber(ns.Get("paneWidth")) or 300) * k, t = r.t, b = r.b }, win
end

-- Room for the pane beside its window? Out, it must cover no window (GloweyLib Dock.Covered: Daylight
-- UI's windows and fixed frames, the game's panels, the Auction House with what is docked to it).
-- Without room it folds to its tab (not saved) and comes back once there is room; a press on its tab
-- meanwhile keeps it folded (it never covers a window). Asked after every look of the dock (the
-- Auction House opening or closing, Daylight UI's window room laying out: Dock.Watch), as the window
-- draws, and as the player unfolds it. quiet: only worked out, the caller slides. -> true if it changed.
function Pane.Room(quiet)
	local host = InUse() and (S.mode == "mogul" and mogulPane or duiPane) or nil
	local now = false
	local rect, win = OutRect(host)
	local Dk = ns.Dock
	if rect and Dk and Dk.Covered then
		local ok, hit = pcall(Dk.Covered, rect, { [win] = true, [host] = true, [foldTab or host] = true })
		now = ok and hit == true
	end
	if now == blocked then return false end
	blocked = now
	if not quiet and host then Slide() end
	return true
end
function Pane.Blocked() return blocked end   -- (tests)

-- The player folds the pane away or brings it back (the tab).
function Pane.SetFolded(folded)
	DB().folded = folded and true or nil
	GameTooltip:Hide()
	Pane.Room(true)
	Slide()
end

me.On("Login", function()
	if ns.Dock and ns.Dock.Watch then ns.Dock.Watch(function() Pane.Room() end, me) end
end)

-- The player's font changed: every string we made takes it, at its size.
function Pane.Restyle()
	if Pane.Shown() then ns.Changed() end
end

-- DaylightUI's pane is asked for at login, so it's docked before the window first opens.
me.On("Login", function() Host() end)
