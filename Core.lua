-- Glowey's Recipes: a DaylightUI plugin.
-- A profession window of its own in place of the game's and DaylightUI's (Window.lua, Take.lua):
-- your professions and alts in the menu on the profession's name; Recipes, Queue and Missing
-- tabs. Or, by choice
-- (and always while DaylightMogul runs the professions), a pane on the right of the profession
-- window: DaylightUI's own (docked through me.AttachCraftPane), or DaylightMogul's. Its pages:
--   Recipe:  the picked recipe's skill-up chance, what its materials cost (each one priced from
--            the Auction House through DaylightMogul, or a vendor), what it sells and vendors for,
--            what it disenchants into, and the profit each way.
--   Missing: every recipe of the open profession you don't know yet, with where it's taught,
--            sold, dropped or given, and a waypoint to it.
-- All Rights Reserved (LICENSE.md; up to 3.4.0 it was GPL-3.0). The recipe, source, NPC and
-- disenchant tables are not in this addon: they are Glowey's Recipes: Data's (DaylightRecipes_Data,
-- GPL-3.0-only, its own LICENSE.md: ForeverRecipes', Polestar's and QuestieDB's), read through
-- DataLink.lua. Built on DaylightUI.API, or without Daylight UI on Host.lua's stand-in for it.

local ADDON, ns = ...
local L = ns.L

local DUI = ns.DUI or _G.DaylightUI   -- (ns.DUI: Host.lua; the global only in the offline tests)
local API = ns.API or (DUI and DUI.API)   -- Daylight UI's, or without it Host.lua's stand-in
if not API or API.major ~= 1 then return end

ns.API = API
local me = API.For(ADDON)
ns.me = me

-- ---------------------------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------------------------

local DEFAULTS = {
	window = "recipes",
	winScale = 1,
	winHeight = 560,
	-- Window Placement: "snap" beside the Auction House while it is open, or "float" where dragged
	-- (Window.lua's Floating; the owner's item 4, 2026-12-09).
	winPlace = "snap",
	detailsDefault = false,
	-- The window laid out like the game's own profession window (WindowLayout.lua).
	blizzardLayout = false,
	-- The new recipe book and Route ledger, drawn in place of either layout while on (WindowPreview.lua).
	newLayout = false,
	-- Card Look: New Layout's pages drawn as cards, "standard" or "bold" (WindowPreview.lua). The look a profile
	-- starts with, though false here: ns.Get, below.
	cardLook = false,
	cardStyle = "standard",
	-- (Bold's own two: its materials as "lanes" or a "wall", its skill-up chances as a "graph" or "blocks".)
	cardMaterials = "lanes",
	cardChance = "graph",
	-- How New Layout was before Card Look turned it on (WindowPreview.lua's SetCards; no row of its own).
	cardLookBefore = false,
	altProfs = true,
	-- Parts another addon may already give (off hides only ours): the professions as icons across
	-- the title bar (WindowChips.lua; off: the name, which opens the Professions page: Window.lua's
	-- PaintHead), the Missing tab (WindowState.Tabs, Pane.lua), the skill-up chance (Pages.Skill, the
	-- summary line) and the vendor strip (Shop.Vendor).
	profChips = true,
	showMissing = true,
	skillChance = true,
	vendorStrip = true,
	-- The Stage Materials button at the character bank (Modules/Stage.lua, UI/StageStrip.lua).
	stageMaterials = true,
	paneWidth = 300,
	useAH = true,
	priceSource = "market",
	-- Whose Auction House prices (PriceSources.lua): "auto" = DaylightMogul's when it's loaded,
	-- else our own; "own", "mogul", or one of the price addons (its kind in ahKind_<id>).
	ahSource = "auto",
	-- The Auction House's cut on a sale (Calc.Cut): "faction" 5%, "neutral" 15% (the game can't
	-- tell an addon which house is open, so the player says which they sell at).
	ahCut = "faction",
	-- Price Basis (Calc.Basis): what every Auction House cost and sale is worked out at, "median"
	-- (of 14 days' daily lows), "lowest" (posting now) or "average" (of 7 days' lows) (the owner's
	-- item 3, decisions D1-D3, 2026-12-09).
	priceBasis = "median",
	talents = true,
	-- (gatherSelf, altMats, deskillStep and guideGlow, the Leveling Guide's settings before it was
	-- removed, may still be in a saved profile: nothing reads them.)
	learnableOnly = false,
	-- The Missing tab lists only recipes sold by a vendor in the zone you're in (Where.lua).
	soldHere = false,
	-- Camping crafts left out of every suggestion (Ignore.lua).
	ignoreCamping = false,
	tomtom = true,
	tooltips = true,
	reminders = true,
	marks = true,
	vendorMarks = true,
	-- Gathering (Gathering.lua, GatherTips.lua): loot lines on creatures and nodes, Farm In on
	-- item tooltips.
	gatherTips = true,
	farmTips = true,
	duiProfit = true,
	duiOpacity = true,
	opacity = 0.85,
	-- Buy All Needed at a vendor asks first (Shop.lua).
	askBuyAll = true,
	-- Pinned List Look (Modules/PinnedList.lua): "full", "slim" or "grid". Whether the list is open is
	-- each character's own saved state there, not a setting here.
	pinnedLook = "slim",
	-- (plStep, plGather, plGuide, plShop, plTrainer, plTips and plPrices, the hand-offs to
	-- Professionally Lost before it became part of Glowey's Recipes (5.1.0), may still be in a saved
	-- profile: nothing reads them.)
	-- The route (RouteData.lua, RoutePlan.lua; PL's "collect", "fishCook" and "deEnchant"):
	-- routeGather plans with what the player gathers (counts to gather, gold only for buys; off by
	-- default, the owner's decision 2026-12-07); routeFish (5.6.1's "Fish for Cooking") is no longer
	-- read: the Fishing Route is each character's answer to "Gather all with Fishing?" (chars[guid].
	-- fishRoute, RoutePlan.lua, 2026-12-16), so an old saved value never becomes a Yes; the key stays
	-- so saved profiles still validate; routeEnchant favors crafts that disenchant into what
	-- Enchanting needs. routeOwned (Plan From Bags, BETA, off by default: owner decision 2026-12-16):
	-- owned materials steer the route's pick (RouteSolver's opts.owned). routeDisenchant (Use Disenchants,
	-- off by default, 2026-12-19): Enchanting's route counts what planned crafts and bag gear disenchant
	-- into (RouteExtras.DustSupply), off Still to Buy only, never the pick. routeAlts (Plan With Alts, off
	-- by default, 2026-12-25): with routeGather on, the plan also counts what alts can gather or make.
	routeGather = false,
	routeAlts = false,
	routeFish = true,
	routeEnchant = true,
	routeOwned = false,
	routeDisenchant = false,
	-- specNotes: a note when a specialization is learned or unlearned (RouteSpecs.lua, 5.2.0).
	specNotes = true,
	-- Professionally Lost's gathering extras (5.1.0): a profession icon on bag and bank slots holding
	-- what a route or the queue needs (BagMarks.lua); a gathering loop on the world map
	-- (GatherLoop.lua, GatherMap.lua); the player's own herb and ore spots saved, with GatherMate2's
	-- brought in once (GatherFinds.lua). All on by default, as Professionally Lost had them.
	bagMarks = true,
	mapLoop = true,
	-- (The loop's line: Daylight UI's accent, or the player's own color: GatherMap.lua LineColor.)
	loopAccent = true,
	loopColor = { 1, 0.82, 0 },
	recordFinds = true,
	-- (A pin on the world map for each recorded spot: GatherMap.lua.)
	mapFinds = true,
	-- 5.2.0 (Professionally Lost's vendor alerts and minimap loop): a chat line and world map pins for
	-- vendors in the zone selling the routes' patterns (RouteExtras.lua); the loop's next stop as the
	-- game's map pin, moved on by each herb or ore gathered (GatherFollow.lua).
	zoneVendors = true,
	followLoop = false,
	-- 5.3.0 Map group (GatherMap.lua): a master switch over everything drawn on maps, and a switch
	-- each for the grind pins, the vendor pins and the world map's loop button.
	mapDraw = true,
	mapGrind = true,
	mapVendors = true,
	mapButton = true,
	-- The one-time Map switch migration done in this profile (GatherMap.Migrate; no row of its own).
	mapSwitches = 0,
	-- The account record (DaylightRecipesDB.lookPicks, Modules/Styles.lua) this profile last took; no row.
	lookTaken = 0,
	-- A look was picked in this profile, so the start look no longer stands in (ns.Set, below); no row.
	lookPicked = false,
	-- Saved window spots (Host.Spot: Window.lua's "window"), in the player's Daylight UI profile.
	spots = {},
}
-- Profit floors (Floors.lua, one list; Calc.WorthIt, Calc.Floors; Profit through DaylightRecipes.API):
-- a profit line is drawn only above all of them. Margin as a share of the cost, copper per craft and
-- per plan, and the days of prices (in the last 14 days, Calc.MEDIAN_DAYS) a sale price needs.
for _, f in ipairs(ns.FLOORS or {}) do DEFAULTS[f.key] = f.default end
ns.DEFAULTS = DEFAULTS
for _, k in ipairs(ns.Sources and ns.Sources.KINDS or {}) do DEFAULTS[k.key] = k.default end

-- Read through GloweyLib's Settings.lua: a value Daylight UI (or Host.lua's stand-in) answered is
-- kept once logged in, until a setting of ours changes (its SettingChanged, made here before any
-- handler of ours, so it runs first); a default standing in for a nil answer is never kept.
-- ns.Set: a setting of ours set from one of our own pages (the Missing tab's Sold in This Zone),
-- saved as the options window saves it (DaylightUI:Set, or the stand-in), so its switch there
-- shows it, and SettingChanged follows. Every write of a setting of ours goes through
-- DaylightUI:Set (or the stand-in's Set), each followed by SettingChanged, which drops what was kept.
local Settings = ns.Settings.New(ADDON, DEFAULTS)

-- THE START LOOK is Card Look: Standard, for a profile where no look was ever picked. The defaults of newLayout and
-- cardLook stay false: a value equal to its default isn't saved, so a changed default would turn an older profile's
-- New Layout alone into Card Look. Nothing is written for it at login either; ns.Get answers for the two instead.
-- A look counts as picked by any of these; a saved cardLook alone draws nothing without New Layout, so it doesn't.
-- (Bold's own two can only be changed in Bold, so either one changed means Bold was picked once.)
local function Picked()
	local G = Settings.Get
	return G("lookPicked") == true or G("newLayout") == true or G("blizzardLayout") == true
		or G("cardStyle") == "bold" or G("lookTaken") ~= 0
		or G("cardMaterials") ~= DEFAULTS.cardMaterials or G("cardChance") ~= DEFAULTS.cardChance
end

function ns.Get(key)
	if (key == "newLayout" or key == "cardLook") and not Picked() then return true end
	return Settings.Get(key)
end

-- The look in use, saved as picked, before the first change to one of LOOK_KEYS: what that change leaves alone stays
-- as it was. From the start look its two switches first, in this order (ns.Get answers the same after each write),
-- quietly, as nothing on screen changes. A look picked before lookPicked was there needs only the mark: with its last
-- sign switched off (New Layout alone, off) it would read as never picked.
-- (Bold's own two: Styles.lua's Finish writes them before the switch to Bold.)
local LOOK_KEYS = { newLayout = true, cardLook = true, cardStyle = true, blizzardLayout = true, lookTaken = true,
	cardMaterials = true, cardChance = true }
local function KeepLook()
	if not Picked() then
		local Preview = ns.Preview
		local quiet = Preview and Preview.quiet
		if Preview then Preview.quiet = true end
		Settings.Set("cardLook", true)
		Settings.Set("newLayout", true)
		if Preview then Preview.quiet = quiet end
	end
	Settings.Set("lookPicked", true)
end

function ns.Set(key, value)
	if LOOK_KEYS[key] and Settings.Get("lookPicked") ~= true then KeepLook() end
	return Settings.Set(key, value)
end

-- ---------------------------------------------------------------------------------------------
-- Window opacity
-- ---------------------------------------------------------------------------------------------
-- Every window and panel of ours is dressed through here: DaylightUI's window shell, its
-- background at DaylightUI's window opacity (opts.window), or at the player's own (opts.bgAlpha)
-- with "Use DaylightUI's opacity" off. Each one is kept with the look it asked for, so a change
-- of either dresses them all again.
-- Only what stays on screen follows the opacity: the window, the docked pane, a strip's bar.
-- What opens OVER something and goes away again (a strip's list, a box that asks a question) is
-- dressed with extra.solid: the same shell and color, its background fully solid whatever either
-- opacity setting says, so what it covers never shows through its rows. (The professions menu
-- and the "Are you sure?" box dress themselves the same way: WindowMenu.lua, Shop.lua.)

local skinned = setmetatable({}, { __mode = "k" })

function ns.SkinWindow(frame, extra)
	if not frame then return end
	skinned[frame] = extra or false
	local opts = { window = true }
	if extra then for k, v in pairs(extra) do opts[k] = v end end
	local solid = opts.solid == true
	opts.solid = nil
	if solid then
		opts.bgAlpha = 1
	elseif ns.Get("duiOpacity") == false and not opts.noBackground then
		opts.bgAlpha = ns.Get("opacity")
	end
	API.Skin(frame, opts)
end

-- DaylightUI's shell of a frame (the child frame that draws its background and border), or nil.
-- Style.GetShell is not part of its API (DaylightUI/Style.lua:988): read guarded, as Shop.lua and
-- Pane.lua read it.
function ns.ShellOf(frame)
	local D = _G.DaylightUI
	local style = type(D) == "table" and D.Style
	local get = type(style) == "table" and style.GetShell
	if type(get) ~= "function" then return nil end
	local ok, shell = pcall(get, frame)
	return ok and type(shell) == "table" and shell or nil
end

function ns.ReskinWindows()
	for frame, extra in pairs(skinned) do ns.SkinWindow(frame, extra or nil) end
end

-- The game's Key Bindings, at Glowey's Recipes' own keys (Enchant Next: Bindings.xml, Craft.lua).
-- (Settings.OpenToCategory with the keybindings category and a header to scroll to, as the game's
-- own code opens it: Blizzard_SettingsDefinitions_Frame/PingSystem.lua:83.)
function ns.OpenKeyBindings()
	local Set = rawget(_G, "Settings")
	if InCombatLockdown() or type(Set) ~= "table" or type(Set.OpenToCategory) ~= "function" or not Set.KEYBINDINGS_CATEGORY_ID then
		ns.Print(L["Set it in the game's Key Bindings: AddOns > Glowey's Recipes > %s."]:format(ns.Gold(L["Enchant Next"])))
		return false
	end
	-- Our binding sits under the game's AddOns section (Bindings.xml: category "ADDONS", a section
	-- named by the game's ADDONS text), which starts folded: it is unfolded first and opened there,
	-- the way the game's own Ping System page opens its section (Blizzard_SettingsDefinitions_Frame/
	-- PingSystem.lua:76-87: initializer.data.expanded, then Settings.OpenToCategory to its name).
	local section = rawget(_G, "ADDONS")
	local panel = rawget(_G, "SettingsPanel")
	if type(section) == "string" and type(panel) == "table" then
		pcall(function()
			local layout = panel:GetLayout(panel:GetCategory(Set.KEYBINDINGS_CATEGORY_ID))
			for _, initializer in layout:EnumerateInitializers() do
				local data = initializer.data
				local name = type(data) == "table" and data.name or (initializer.GetName and initializer:GetName())
				if name == section and type(data) == "table" then
					data.expanded = true
					break
				end
			end
		end)
	end
	pcall(Set.OpenToCategory, Set.KEYBINDINGS_CATEGORY_ID, type(section) == "string" and section
		or rawget(_G, "BINDING_HEADER_DAYLIGHTRECIPES"))
	return true
end

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffGlowey's Recipes|r: " .. msg)
end

-- ---------------------------------------------------------------------------------------------
-- Names in the client's language
-- ---------------------------------------------------------------------------------------------
-- The data's names (ns.RecipeNames, ns.ItemNames) are English. Whatever is shown or searched takes
-- the game's own name instead, which is in the client's language, and the English one only when
-- the game doesn't have it (a spell it doesn't know, an item not cached yet). Matching data to data
-- keeps the English names.

-- A recipe's (or any spell's) name in the client's language.
function ns.SpellName(spell)
	if not spell then return nil end
	local name
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, spell)
		if ok then name = n end
	elseif GetSpellInfo then
		name = GetSpellInfo(spell)
	end
	if type(name) == "string" and name ~= "" then return name end
	return ns.RecipeNames and ns.RecipeNames[spell] or nil
end

-- An item's name in the client's language (the English one while it isn't cached yet).
function ns.ItemNameOf(itemID)
	if not itemID then return nil end
	local name
	if C_Item and C_Item.GetItemNameByID then
		local ok, n = pcall(C_Item.GetItemNameByID, itemID)
		if ok then name = n end
	end
	if not name and GetItemInfo then name = GetItemInfo(itemID) end
	if type(name) == "string" and name ~= "" then return name end
	return ns.ItemNames and ns.ItemNames[itemID] or nil
end

-- Lower case for searches (GloweyLib's Text.Fold: A to Z, and the capitals of German, French,
-- Spanish and Russian, two bytes in UTF-8, so "Ä" finds "ä" and "Б" finds "б"; Korean and
-- Chinese have no case). Anything that isn't text folds to "".
function ns.Fold(text)
	if type(text) ~= "string" then return "" end
	return ns.Text.Fold(text)
end

-- Names in alphabetical order the client's way (accents next to their letter, not after Z), where
-- the game offers it; byte order otherwise.
local cmp = type(strcmputf8i) == "function" and strcmputf8i or nil
function ns.NameLess(a, b)
	if cmp then
		local c = cmp(a, b)
		if c ~= 0 then return c < 0 end
	end
	return a < b
end

-- ---------------------------------------------------------------------------------------------
-- The open profession and the picked recipe
-- ---------------------------------------------------------------------------------------------

-- The professions the data covers, by their classic skill line.
ns.LINES = { [164] = true, [165] = true, [171] = true, [185] = true, [186] = true, [197] = true,
	[202] = true, [333] = true, [129] = true, [40] = true }

-- The data's skill line for a profession the game gives by its line and name: the line itself when
-- the data covers it, else the data's profession of that name (a client numbering a line its own
-- way). Mining's trade skill may go by Smelting, its crafting spell. Nil for a profession the data
-- has no recipes for (Herbalism, Skinning, Fishing).
local SMELTING = 2656
function ns.DataLine(line, name)
	if type(line) == "number" and ns.LINES[line] then return line end
	if type(name) ~= "string" or name == "" or not ns.Tips then return nil end
	local folded = ns.Fold(name)
	for l in pairs(ns.LINES) do
		if ns.Fold(ns.Tips.LineName(l)) == folded then return l end
	end
	if ns.Fold(ns.SpellName(SMELTING) or "") == folded then return 186 end
	return nil
end

-- mode: "win" (our own window), "dui" (DaylightUI's window) or "mogul" (DaylightMogul's), nil while
-- none is open.
local S = { mode = nil, line = nil, name = nil, skill = 0, max = 0, linked = false, recipe = nil }
ns.state = S

function ns.Faction()
	return UnitFactionGroup("player") == "Horde" and "H" or "A"
end

local function TS() return type(C_TradeSkillUI) == "table" and C_TradeSkillUI or nil end

local function Ask(name, ...)
	local ts = TS()
	-- (While a tour's sample is in: its answer. Modules/TourSample.lua)
	local fn = ns.Sim and ns.Sim.Game(name) or ts and ts[name]
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
end
ns.Ask = Ask

local LINE_KEYS = { "professionID", "parentProfessionID", "skillLineID" }

-- Reads the open profession. True when anything the pane shows changed (another profession, the
-- skill, its cap, someone else's recipes): the game's list updates on every bag change while the
-- window is open, and most of those change none of it.
function ns.ReadProfession()
	local info = Ask("GetBaseProfessionInfo")
	local line
	if type(info) == "table" then
		for _, key in ipairs(LINE_KEYS) do
			local v = info[key]
			if type(v) == "number" and ns.LINES[v] then line = v break end
		end
	end
	local name = type(info) == "table" and info.professionName or nil
	-- (No line the data knows: matched by the profession's name instead.)
	if not line and type(info) == "table" and type(name) == "string" then line = ns.DataLine(nil, name) end
	local skill = type(info) == "table" and tonumber(info.skillLevel) or 0
	local max = type(info) == "table" and tonumber(info.maxSkillLevel) or 0
	local linked = Ask("IsTradeSkillLinked") == true or Ask("IsTradeSkillGuild") == true
	local changed = line ~= S.line or name ~= S.name or skill ~= S.skill or max ~= S.max or linked ~= S.linked
	-- Another profession, or someone else's recipes: the known recipes are read again.
	if line ~= S.line or linked ~= S.linked then
		-- (Another profession's recipe isn't this one's: forgotten until one is picked.)
		if line ~= S.line then S.recipe = nil end
		if ns.Where then ns.Where.ForgetKnown() end
	end
	local was = S.skill or 0
	local rose = line and line == S.line and not linked and skill > was
	S.line, S.name, S.skill, S.max, S.linked = line, name, skill, max, linked
	-- (The game's own line too: a profession the data has no recipes for, as Fishing, has no line
	-- of ours, and is told by this one: its portrait, its side tab lit. Professions.lua's ids.)
	S.game = nil
	if type(info) == "table" then
		for _, key in ipairs(LINE_KEYS) do
			if type(info[key]) == "number" and info[key] > 0 then S.game = info[key] break end
		end
	end
	if rose and ns.Tips then pcall(ns.Tips.SkillUp, line, was, skill, max) end
	-- Your own profession (not someone's linked recipes): kept for your alts' view and the trainer's
	-- strip (the next rank at your cap).
	if line and not linked and changed and ns.Store then ns.Store.SaveProfession(line, skill, max) end
	if line and not linked and changed and ns.Shop then ns.Shop.Refresh() end
	return changed
end

-- What changed is drawn once, on the next frame.
local queued = false
local soonWanted, soonTimer = false, false
function ns.Changed()
	if queued then return end
	queued = true
	C_Timer.After(0, function()
		queued = false
		soonWanted = false
		if ns.Pane then ns.Pane.Render() end
		if ns.Window then ns.Window.Render() end
		if ns.Shop then ns.Shop.Refresh() end
		-- (What the routes and the queue need may have changed: bag marks on screen follow.)
		if ns.BagMarks then ns.BagMarks.Refresh() end
		if ns.GatherMap then ns.GatherMap.Refresh() end
		-- (A controller: the window with its cursor finds the buttons just drawn. Guide.lua's Pad)
		if ns.Pad then ns.Pad.Settle() end
	end)
end

-- The same for what the game says in bursts (its trade skill list on every bag change and craft,
-- the bags read again, item names coming in): drawn once, SOON after the first of them, however
-- many follow. A draw for anything else meanwhile (a click is drawn on the next frame, as ever)
-- takes this one along.
local SOON = 0.12
function ns.ChangedSoon()
	soonWanted = true
	if soonTimer then return end
	soonTimer = true
	C_Timer.After(SOON, function()
		soonTimer = false
		if soonWanted then ns.Changed() end
	end)
end

-- Whichever is in use: the pane or our window.
function ns.Shown()
	return (ns.Pane and ns.Pane.Shown()) or (ns.Window and ns.Window.Shown()) or false
end

-- A page showing your materials or prices is up (bags, bank, mail and prices redraw it): the window's,
-- or the pane's Route tab while it has lists on it.
function ns.ShowingPlan()
	return (ns.Window and ns.Window.ShowingPlan()) or (ns.Pane and ns.Pane.ShowingPlan and ns.Pane.ShowingPlan()) or false
end

function ns.ShowingMissing()
	return (ns.Pane and ns.Pane.ShowingMissing()) or (ns.Window and ns.Window.ShowingMissing()) or false
end

-- The page drawn is waiting on this item's data.
function ns.Waiting(itemID)
	return (ns.Pane and ns.Pane.Waiting(itemID)) or (ns.Window and ns.Window.Waiting(itemID)) or false
end

-- An item a page of ours waited on came (Doc.lua's D:Wait, through GloweyLib's Items.lua: heard
-- only while something waits): only a page still waiting on it is drawn again, the pane's or the
-- window's, or a strip's list (Shop.lua).
function ns.ItemArrived(itemID)
	if ns.Waiting(itemID) then ns.ChangedSoon() end
	if ns.Shop and ns.Shop.ItemArrived then ns.Shop.ItemArrived(itemID) end
	if ns.PinnedList then ns.PinnedList.ItemArrived(itemID) end
end

-- Prices were forgotten: the pinned list (Modules/PinnedList.lua, loaded after this file) follows even
-- with no window of ours open. (It does nothing while hidden.)
local function RefreshPinned()
	if ns.PinnedList then ns.PinnedList.Refresh() end
end

function ns.MogulOwns()
	local M = _G.DaylightMogul
	local craft = type(M) == "table" and type(M.API) == "table" and M.API.Craft
	if type(craft) ~= "table" or type(craft.Owns) ~= "function" then return false end
	local ok, owns = pcall(craft.Owns)
	return ok and owns == true
end

-- DaylightUI's window.
-- Each opening starts from what you know now (a trainer may have taught you something since).
me.On("CraftShown", function()
	S.mode = "dui"
	if ns.Where then ns.Where.ForgetKnown() end
	ns.ReadProfession()
	ns.Changed()
end)
me.On("CraftProfessionChanged", function()
	S.mode = "dui"
	ns.ReadProfession()
	ns.Changed()
end)
-- Closed: nothing is read for the pane until a profession window opens again (a weapon skill-up
-- with the window shut would otherwise read "no profession" and forget the known recipes).
me.On("CraftHidden", function()
	if S.mode == "dui" then S.mode = nil end
end)
me.On("CraftRecipeSelected", function(recipeID)
	if type(recipeID) ~= "number" then return end
	S.mode = "dui"
	S.recipe = recipeID
	ns.Changed()
end)

-- DaylightMogul's window. It never says which recipe is picked, but its recipe page is the
-- only thing that asks the game for a recipe's description, and it asks for the picked one
-- each time it fills: that call, heard after it runs, is the pick. Nothing of Mogul's or the
-- game's is changed by listening.
local function MogulShown()
	local win = _G.DaylightMogulCraft
	return type(win) == "table" and win.IsShown and win:IsShown()
end

-- Mogul fills its recipe page as it opens, a frame before we know it's Mogul's window that
-- opened: the last one asked for is kept for then.
local lastAsked
if TS() and type(C_TradeSkillUI.GetRecipeDescription) == "function" then
	hooksecurefunc(C_TradeSkillUI, "GetRecipeDescription", function(recipeID)
		if type(recipeID) ~= "number" then return end
		lastAsked = recipeID
		if S.mode ~= "mogul" or recipeID == S.recipe then return end
		S.recipe = recipeID
		ns.Changed()
	end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_SHOW")
events:RegisterEvent("TRADE_SKILL_CLOSE")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("NEW_RECIPE_LEARNED")
events:RegisterEvent("TRAIT_CONFIG_UPDATED")
events:RegisterEvent("UPDATE_FACTION")
events:RegisterEvent("PLAYER_LOGIN")

local PaneShown = ns.Shown

events:SetScript("OnEvent", function(_, event)
	-- (This character's gathering skills, kept for its alts' view: Store.SaveGathering.)
	if (event == "PLAYER_LOGIN" or event == "SKILL_LINES_CHANGED") and ns.Store and ns.Store.SaveGathering then
		ns.Store.SaveGathering()
	end
	if event == "PLAYER_LOGIN" then
		-- Glowey's Recipes: Data missing or turned off (DataLink.lua): one line a session, here.
		if not ns.HasData() then
			DEFAULT_CHAT_FRAME:AddMessage(L["%s is missing or off: To Learn and recipe sources need it. Turn it on in the AddOns list, or reinstall Glowey's Recipes."]
				:format("|cff66ccff" .. ns.DATA_TITLE .. "|r"))
		end
		local M = _G.DaylightMogul
		if type(M) == "table" and type(M.API) == "table" and type(M.API.On) == "function" then
			pcall(M.API.On, "PricesChanged", function()
				if ns.Calc then ns.Calc.Forget() end
				RefreshPinned()
				if PaneShown() then ns.Changed() end
			end)
		end
		return
	end
	if event == "TRADE_SKILL_SHOW" then
		-- (Our own window is Take.lua's and Window.lua's.)
		if not ns.MogulOwns() or (ns.Take and ns.Take.Wanted()) then return end
		-- Mogul shows its window as the game opens the trade skill: look for it a frame later.
		C_Timer.After(0, function()
			if not MogulShown() then return end
			S.mode = "mogul"
			if ns.Where then ns.Where.ForgetKnown() end
			ns.ReadProfession()
			if not S.recipe then S.recipe = lastAsked end
			if ns.Pane then ns.Pane.AttachMogul(_G.DaylightMogulCraft) end
			ns.Changed()
		end)
	elseif event == "TRADE_SKILL_CLOSE" then
		if S.mode == "mogul" then S.mode = nil end
	elseif event == "TRADE_SKILL_LIST_UPDATE" or event == "SKILL_LINES_CHANGED" or event == "NEW_RECIPE_LEARNED" then
		-- (A skill-up while you gather: the window's list of professions and a gathering page show it,
		-- with no trade skill open. Only drawn when the window is up.)
		if event == "SKILL_LINES_CHANGED" and ns.Window and ns.Window.Shown() and not S.mode then
			ns.Changed()
		end
		if not S.mode then return end
		-- (The list updates on every bag change and craft; the known recipes are only read again
		-- when the game says one was learned. A new profession reads them anew by itself.)
		if event == "NEW_RECIPE_LEARNED" and ns.Where then ns.Where.MarkStale() end
		local changed = ns.ReadProfession()
		-- Drawn again only when something shown changed: the skill or profession, or (with the
		-- missing list up) a recipe learned.
		if ns.Where and ns.ShowingMissing() and ns.Where.Refresh() then changed = true end
		-- A recipe learned changes the known set (the Missing list, the route), on any tab.
		if event == "NEW_RECIPE_LEARNED" and ns.Where and ns.Where.Refresh() then changed = true end
		if changed and PaneShown() then ns.ChangedSoon() end
	elseif event == "TRAIT_CONFIG_UPDATED" then
		if ns.Calc then ns.Calc.Forget() end
		RefreshPinned()
		if PaneShown() then ns.Changed() end
	elseif event == "UPDATE_FACTION" then
		-- (Vendor prices are worked out again only when a vendor's discount moved, Calc.RepMoved;
		-- the standings the pages show are drawn again either way.)
		if ns.Calc and ns.Calc.RepMoved() then
			ns.Calc.Forget()
			-- (Fees and pattern prices the pages show are this character's: worked out again.)
			if ns.Where and ns.Where.ForgetPrices then ns.Where.ForgetPrices() end
			RefreshPinned()
			if PaneShown() then ns.Changed() end
		elseif PaneShown() then
			ns.ChangedSoon()
		end
	end
end)

-- ---------------------------------------------------------------------------------------------
-- DaylightUI: plugin, options page
-- ---------------------------------------------------------------------------------------------

local SOURCES = {
	market = L["Market Value"],
	minbuyout = L["Lowest Buyout"],
	daily = L["Today's Average"],
}

local function NoAH(get) return get("useAH") == false end
-- The Auction House Cut's choices (Calc.CUTS).
local CUTS = { faction = L["5% (Faction)"], neutral = L["15% (Neutral)"] }
-- (PriceSources.lua, loaded just before this file; an empty stand-in should it be missing.)
local PRICE_ADDONS = ns.Sources or { CHOICES = {}, ORDER = {}, INSTALLED = {}, KINDS = {} }
local function PaneOff(get) return get("window") == "recipes" end
-- A window to dock the pane to: Daylight UI's (with it loaded) or DaylightMogul's. Without
-- either (Host.lua runs the plugin on its own) the Docked Pane choice and its rows are left out.
function ns.CanDock()
	return not ns.standalone or (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("DaylightMogul")) or false
end
local function NoDock() return not ns.CanDock() end
local function NoDaylight() return ns.standalone == true end
local function WindowOff(get) return get("window") ~= "recipes" end
local function FollowOpacity(get) return get("duiOpacity") ~= false end

-- (The Map group's layers: grayed while Draw on Maps is off.)
local function MapOff(get) return get("mapDraw") == false end
local function LoopOff(get) return get("mapDraw") == false or get("mapLoop") == false end

-- Two merged rows (routes redesign 9c, 2026-12-16). Both keep their two saved keys, read as before
-- (GatherMap.lua LineColor, GatherFinds.On, GatherMap.PinsOn); nothing saved is deleted.
-- Loop Color: one color row, the accent until a color is picked. Its value is the color drawn now;
-- a pick saves loopColor and turns loopAccent off; Daylight UI's reset on the row (reset + isSet:
-- Options/Registry.lua IsDefault / ResetItem, a nil set) or Use Accent Color without Daylight UI
-- turns loopAccent back on.
local function LoopOwn() return ns.Get("loopAccent") == false end
local function RGB(c)
	if type(c) ~= "table" then return nil end
	local r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
	if type(r) == "number" and type(g) == "number" and type(b) == "number" then return { r, g, b } end
end
local function LoopColorGet()
	local Map = ns.GatherMap
	if Map and Map.LineColor then
		local r, g, b = Map.LineColor()
		return { r, g, b }
	end
	return (LoopOwn() and RGB(ns.Get("loopColor"))) or { 1, 0.82, 0 }
end
local function LoopColorSet(v)
	local c = RGB(v)
	if not c then
		ns.Set("loopAccent", true)
		return
	end
	ns.Set("loopColor", c)
	ns.Set("loopAccent", false)
end
-- Recorded Spots: one switch, record and show (recordFinds and mapFinds). On while both are; a press
-- sets both.
local function FindsGet() return ns.Get("recordFinds") ~= false and ns.Get("mapFinds") ~= false end
local function FindsSet(v)
	v = v and true or false
	ns.Set("recordFinds", v)
	ns.Set("mapFinds", v)
end

-- The look's rows read and write through ns.Get and ns.Set: the options' own get gives the saved value, which for the
-- start look is false.
local function LayoutGet() return ns.Get("newLayout") == true end
local function LayoutSet(v) return ns.Set("newLayout", v and true or false) end
local function StyleGet() return ns.Get("cardStyle") end
local function StyleSet(v) return ns.Set("cardStyle", v) end
-- Card Look: on turns New Layout on too, off puts New Layout back as it was before
-- (WindowPreview.lua's SetCards, loaded after this file: looked up at the press).
local function CardsGet() return ns.Get("cardLook") == true end
local function CardsSet(v)
	v = v and true or false
	local Preview = ns.Preview
	if Preview and Preview.SetCards then Preview.SetCards(v) else ns.Set("cardLook", v) end
end
-- Blizzard Layout: on turns Card Look and New Layout off, which are drawn in its place. Off: the compact window. (It is
-- written first, so the window goes straight to it; cardLookBefore cleared, so SetCards takes New Layout off too.)
local function BlizzardGet() return ns.Get("blizzardLayout") == true end
local function BlizzardSet(v)
	v = v and true or false
	local ok = ns.Set("blizzardLayout", v)
	if ok == false or not v then return ok end
	if ns.Get("cardLookBefore") == true then ns.Set("cardLookBefore", false) end
	if CardsGet() then CardsSet(false) end
	if LayoutGet() then LayoutSet(false) end
	return ok
end
local CARD_STYLES = { standard = L["Standard"], bold = L["Bold"] }
local CARD_MATERIALS = { lanes = L["Lanes"], wall = L["Wall"] }
local CARD_CHANCES = { graph = L["Graph"], blocks = L["Blocks"] }
local function CardsOff(get) return WindowOff(get) or not CardsGet() end
-- (The Blizzard Layout is what is drawn: New Layout isn't on over it.)
local function BlizzardDrawn(get) return get("blizzardLayout") == true and not LayoutGet() end
local function BoldOff(get) return CardsOff(get) or get("cardStyle") ~= "bold" end

-- Show the Pinned List: the switch reads and sets the list itself, so it is right whichever way the list
-- was opened or closed. (Modules/PinnedList.lua, loaded after this file: looked up at the press.)
local function NoPinned() return ns.PinnedList == nil end
local function PinnedGet()
	if ns.PinnedList then return ns.PinnedList.Shown() == true end
	return false
end
local function PinnedSet(v)
	if not ns.PinnedList then return end
	if v then ns.PinnedList.Show() else ns.PinnedList.Hide() end
end
local PINNED_LOOKS = { full = L["Full List"], slim = L["Slim Tracker"], grid = L["Icon Grid"] }

-- Money in the floors' choices, in the game's coin icons (no word to translate).
local function Coins(copper)
	local g, s = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
	local out = ""
	if g > 0 then out = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
	if s > 0 then out = out .. (out ~= "" and " " or "") .. s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
	return out
end
local function Choices(list, word)
	local values, order = {}, {}
	for _, v in ipairs(list) do
		values[v] = word(v)
		order[#order + 1] = v
	end
	return values, order
end
-- (The choices: Floors.lua's, the one list Calc.FloorValue and API.SetFloor check against.)
local floorChoices = {}
for _, f in ipairs(ns.FLOORS or {}) do floorChoices[f.key] = f.choices end
local MARGINS, MARGIN_ORDER = Choices(floorChoices.profitMargin or {}, function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end)
local CRAFTS, CRAFT_ORDER = Choices(floorChoices.profitCraft or {}, Coins)
local PLANS, PLAN_ORDER = Choices(floorChoices.profitPlan or {}, Coins)
local DAYS, DAY_ORDER = Choices(floorChoices.profitDays or {}, tostring)

-- Price Basis' choices (Calc.BasisLabel: each fits the closed dropdown).
local BASES = {
	median = L["Median"],
	lowest = L["Lowest Posting"],
	average = L["7-Day Average"],
}

local PLACES = {
	snap = L["Snap"],
	float = L["Floating"],
}

local WINDOWS = {
	recipes = L["Recipes Window"],
	game = L["Default Window"],
	pane = L["Docked Pane"],
}

local pages = {
	{ id = "recipes", label = L["Recipes"],
	  desc = L["Profession window, crafting queue and missing recipes."],
	  groups = {
		{ label = L["Profession Window"], items = {
			{ type = "dropdown", key = "window", label = L["Profession Window"], values = WINDOWS,
			  order = ns.CanDock() and { "recipes", "game", "pane" } or { "recipes", "game" },
			  desc = ns.CanDock() and L["Recipes Window: Glowey's Recipes' own (turns off Daylight UI's). Default Window: Blizzard's, via the swap button by the X. Docked Pane: Daylight UI's or DaylightMogul's window with a pane beside it."]
				or L["Recipes Window: Glowey's Recipes' own. Default Window: Blizzard's, via the swap button by the X."] },
			-- (Modules/Styles.lua, loaded after this file: looked up at the press.)
			{ type = "button", label = L["Pick a Look"], text = L["Open"], alsoKeys = { "styles" },
			  desc = L["Samples of each look. Nothing changes until Finish."], disabled = WindowOff,
			  func = function() if ns.Styles then ns.Guide.CloseOptions() ns.Styles.Open() end end },
			{ type = "slider", key = "winScale", label = L["Window Size"], min = 0.7, max = 1.2, step = 0.05,
			  desc = L["Scales Glowey's Recipes' window."], disabled = WindowOff },
			{ type = "slider", key = "winHeight", label = L["Window Height"], min = 400, max = 720, step = 20,
			  desc = L["Dragging the window's bottom edge sets it too."], disabled = WindowOff },
			{ type = "dropdown", key = "winPlace", label = L["Window Placement"], values = PLACES, order = { "snap", "float" },
			  desc = L["Snap: docks beside the Auction House. Floating: stays where dragged."], disabled = WindowOff },
			{ type = "button", label = L["Window Position"], text = L["Reset"], alsoKeys = { "winReset" },
			  desc = L["Back to its default spot and height."], disabled = WindowOff,
			  func = function() if ns.Window then ns.Window.ResetPlace() end end },
			{ type = "toggle", key = "blizzardLayout", label = L["Blizzard Layout"], saves = { ADDON, "blizzardLayout" },
			  get = BlizzardGet, set = BlizzardSet, default = function() return DEFAULTS.blizzardLayout end,
			  desc = L["Laid out like the game's window, profession tabs on the left."], disabled = WindowOff },
			-- (No default: Reset Page goes by Card Look's row, which turns this on itself.)
			{ type = "toggle", key = "newLayout", label = L["New Layout"], saves = { ADDON, "newLayout" },
			  get = LayoutGet, set = LayoutSet,
			  desc = L["New recipe book and Route ledger. Off: back to the layout above."], disabled = WindowOff },
			{ type = "toggle", key = "detailsDefault", label = L["Open Details by Default"],
			  desc = L["Recipe details start open on every tab until closed there."],
			  -- (The Blizzard Layout's details are always open, and Card Look has its own; New Layout alone honors this.)
			  disabled = function(get) return WindowOff(get) or BlizzardDrawn(get) or (LayoutGet() and CardsGet()) end },
			{ type = "toggle", key = "altProfs", label = L["Show Alts' Professions"],
			  desc = L["Other characters' professions, in the Professions page's %s picker."]:format(ns.Gold(L["Character"])), disabled = WindowOff },
			{ type = "toggle", key = "profChips", label = L["Show Profession Icons"],
			  desc = L["Title bar icons that switch professions. Off: the name opens a list."],
			  -- (The Blizzard Layout keeps its professions as side tabs: no icons in its title bar.
			  -- New Layout, drawn in its place while on, honors this.)
			  disabled = function(get) return WindowOff(get) or BlizzardDrawn(get) end },
			{ type = "toggle", key = "showMissing", label = L["Show Missing Tab"],
			  desc = L["Recipes not known yet and where to get them, on a tab of their own."] },
			{ type = "toggle", key = "skillChance", label = L["Show Skill-Up Chance"],
			  desc = L["A recipe's chance of a skill point, in its details and summary line."] },
			{ type = "slider", key = "paneWidth", label = L["Pane Width"], min = 260, max = 400, step = 10,
			  desc = L["How wide the pane beside Daylight UI's or DaylightMogul's profession window is."], disabled = PaneOff, hidden = NoDock },
			{ type = "toggle", key = "duiProfit", label = L["Leave Cost and Profit to Daylight UI"],
			  hidden = function() return not (ns.Pane and ns.Pane.ProfitCould and ns.Pane.ProfitCould()) end, disabled = PaneOff,
			  desc = L["Beside Daylight UI's window, the pane leaves materials total and Auction House profit to it."] },
		} },
		-- (Every choice of how Card Look looks is here and nowhere else: the window has no buttons for them.)
		{ label = L["Card Look"], items = {
			-- (default: the start look, so Reset Page comes back to it.)
			{ type = "toggle", key = "cardLook", label = L["Card Look"], saves = { ADDON, "cardLook" },
			  get = CardsGet, set = CardsSet, default = function() return true end,
			  desc = L["Pages as cards, on New Layout. Off: Compact or the look before."], disabled = WindowOff },
			{ type = "dropdown", key = "cardStyle", label = L["Card Style"], values = CARD_STYLES, order = { "standard", "bold" },
			  saves = { ADDON, "cardStyle" }, get = StyleGet, set = StyleSet, default = function() return DEFAULTS.cardStyle end,
			  desc = L["Standard: lists and details. Bold: more color, pictures and bars."], disabled = CardsOff },
			{ type = "dropdown", key = "cardMaterials", label = L["Materials View"], values = CARD_MATERIALS, order = { "lanes", "wall" },
			  desc = L["Bold only. Lanes: grouped by source. Wall: one grid of large icons."], disabled = BoldOff },
			{ type = "dropdown", key = "cardChance", label = L["Chance View"], values = CARD_CHANCES, order = { "graph", "blocks" },
			  desc = L["Bold only. Skill-up chance as a graph to drag or a block per point."], disabled = BoldOff },
		} },
		{ label = L["Look"], items = {
			{ type = "toggle", key = "duiOpacity", label = L["Use Daylight UI's Opacity"], hidden = NoDaylight,
			  desc = L["Glowey's Recipes' windows and strips follow Daylight UI's window opacity."] },
			{ type = "slider", key = "opacity", label = L["Window Opacity"], min = 0.1, max = 1, step = 0.05, unit = "%",
			  desc = L["How solid Glowey's Recipes' windows are, with Daylight UI's opacity off."], disabled = FollowOpacity, hidden = NoDaylight },
		} },
		{ label = L["Prices"], items = {
			{ type = "toggle", key = "useAH", label = L["Use Auction House Prices"],
			  desc = L["Prices materials, sales and disenchants from the Auction House: DaylightMogul's if loaded, else what you browsed or scanned. Off: vendor prices only."] },
			{ type = "dropdown", key = "ahSource", label = L["Price Addon"], values = PRICE_ADDONS.CHOICES,
			  order = PRICE_ADDONS.ORDER, disabled = NoAH, hidden = function() return #PRICE_ADDONS.INSTALLED == 0 end,
			  desc = L["Whose Auction House prices to use. Automatic: DaylightMogul's if loaded, else Glowey's Recipes' own. Items the picked addon lacks keep the old price."] },
			{ type = "dropdown", key = "priceSource", label = L["DaylightMogul's Price"], values = SOURCES,
			  hidden = function(get) return PRICE_ADDONS.Choice and PRICE_ADDONS.Choice(get) ~= "mogul" end,
			  desc = L["Which DaylightMogul price to use."], disabled = NoAH },
			{ type = "dropdown", key = "ahCut", label = L["Auction House Cut"], values = CUTS, order = { "faction", "neutral" },
			  desc = L["Faction houses take 5%, neutral 15%; the game can't tell which."], disabled = NoAH },
			{ type = "dropdown", key = "priceBasis", label = L["Price Basis"], values = BASES, order = { "median", "lowest", "average" },
			  desc = L["Costs and sales: median or average daily low, or lowest now."], disabled = NoAH },
			{ type = "toggle", key = "talents", label = L["Count Profession Talents"],
			  desc = L["Overtime raises skill-up chance and Bartering lowers vendor prices, by the ranks bought."] },
		} },
		{ label = L["Enchanting"], items = {
			-- (alsoKeys: a name for Daylight UI's JumpTo to find this row by, Options/Widgets.lua's
			-- page Find; the What's New tour's Enchant Next step, RecipesGuide.lua.)
			{ type = "button", label = L["Enchant Next Key"], text = L["Key Bindings"], alsoKeys = { "enchantNextKey" },
			  desc = L["Each press casts the picked enchant on the enchant slot's item, like Next in a run. Set in Key Bindings > AddOns > Glowey's Recipes."],
			  func = function() ns.OpenKeyBindings() end },
		} },
		{ label = L["Help Around the Game"], items = {
			{ type = "toggle", key = "tooltips", label = L["Item Tooltips"],
			  desc = L["What uses a material, and who knows or can learn a recipe item."] },
			{ type = "toggle", key = "vendorMarks", label = L["Mark Recipes at Vendors"],
			  desc = L["A small square on vendor recipes you or an alt can learn: bright if learnable now."] },
			{ type = "toggle", key = "stageMaterials", label = L["Stage Materials Button"],
			  desc = L["Character bank: withdraws needed materials, deposits unneeded ones."] },
			{ type = "toggle", key = "vendorStrip", label = L["Show Vendor Strip"],
			  desc = L["At vendors: what the queue needs there, and %s."]:format(ns.Gold(L["Buy All Needed"])) },
			{ type = "toggle", key = "askBuyAll", label = L["Ask Before Buying All"],
			  desc = L["%s at a vendor shows the total and asks first. A single item never asks."]:format(ns.Gold(L["Buy All Needed"])),
			  disabled = function(get) return get("vendorStrip") == false end },
			{ type = "toggle", label = L["Show the Pinned List"], alsoKeys = { "pinnedList" },
			  get = PinnedGet, set = PinnedSet, default = function() return false end, hidden = NoPinned,
			  desc = L["The queue's materials in a small window: Farm, Vendor and AH."] },
			{ type = "dropdown", key = "pinnedLook", label = L["Pinned List Look"], values = PINNED_LOOKS,
			  order = { "full", "slim", "grid" }, hidden = NoPinned,
			  desc = L["Full List: all details. Slim Tracker: one line each. Icon Grid: icons."] },
			{ type = "toggle", key = "gatherTips", label = L["Gathering Loot in Tooltips"],
			  desc = L["On creatures, herbs, ore veins and fishing pools: what your gathering professions get, in skill color."] },
			{ type = "toggle", key = "farmTips", label = L["Farm in Zone"],
			  desc = L["Best zone to farm a raw material, in its tooltip."] },
			{ type = "toggle", key = "reminders", label = L["Trainer Reminders"],
			  desc = L["A chat line when a skill-up opens new trainer recipes or a profession hits its cap."] },
			{ type = "toggle", key = "marks", label = L["Mark the Route Step"],
			  desc = L["Marks the route's recipe to craft now in the recipe list."] },
		} },
		-- (The Recipes tab's To Learn view: the Missing tab until 2026-12-16, routes redesign 9a.)
		{ label = L["To Learn"], items = {

			{ type = "toggle", key = "learnableOnly", label = L["Only Learnable Now"],
			  desc = L["Hides recipes your skill is too low to learn."] },
			{ type = "toggle", key = "soldHere", label = L["Sold in This Zone"],
			  desc = L["Only recipes a vendor in this zone sells (also a switch on To Learn). Follows you zone to zone."] },
			{ type = "toggle", key = "tomtom", label = L["Waypoints with TomTom"],
			  desc = L["Clicking a place sets a TomTom waypoint if TomTom is installed. Off or without it: the game's map pin."] },
		} },
		-- The Route tab's plan (RoutePlan.lua): Professionally Lost's three guide switches, absorbed
		-- (Retire.lua brings a changed one over once).
		{ label = L["Route"], items = {
			{ type = "toggle", key = "routeGather", label = L["Gather It Yourself"],
			  desc = L["Routes plan with gathered materials; gold only for what's bought."] },
			{ type = "toggle", key = "routeAlts", label = L["Plan With Alts"],
			  disabled = function(get) return get("routeGather") ~= true end,
			  desc = L["Gather It Yourself also plans with what alts can gather or make."] },
			{ type = "toggle", key = "routeEnchant", label = L["Plan for Enchanting"],
			  desc = L["Other routes favor crafts that disenchant into what Enchanting needs."] },
			{ type = "toggle", key = "routeOwned", label = L["Plan From Bags"],
			  desc = L["Owned materials steer the route. May Change Routes Erratically - BETA"] },
			{ type = "toggle", key = "routeDisenchant", label = L["Use Disenchants"],
			  desc = L["Enchanting's route counts dust from planned crafts and bag gear."] },
			{ type = "toggle", key = "specNotes", label = L["Specialization Notes"],
			  desc = L["A note when a specialization is learned or unlearned."] },
		} },
		-- What is never suggested (Ignore.lua). The zones and materials are picked on the Gathering page.
		{ label = L["Blacklist"], items = {
			{ type = "toggle", key = "ignoreCamping", label = L["Ignore Camping Crafts"],
			  desc = L["Leaves camping items and camp station recipes out of suggestions."] },
			{ type = "button", label = L["Farming Blacklist"], text = L["Open"], alsoKeys = { "farmBlacklist" },
			  desc = L["Zones and materials never suggested for farming."], disabled = WindowOff,
			  func = function() if ns.GatherPage then ns.GatherPage.OpenBlacklist() end end },
		} },
		-- Professionally Lost's gathering extras (BagMarks.lua, GatherLoop.lua, GatherMap.lua,
		-- GatherFinds.lua). The import row shows only with GatherMate2 loaded.
		{ label = L["Gathering"], items = {
			{ type = "toggle", key = "bagMarks", label = L["Mark Materials in Bags"],
			  desc = L["A profession icon on bag and bank items a route or the queue needs."] },
			{ type = "toggle", label = L["Recorded Spots"], alsoKeys = { "recordFinds", "mapFinds" },
			  get = FindsGet, set = FindsSet, default = function() return true end,
			  desc = L["Saves herb and ore spots; the loop and map pins use them."] },
			{ type = "toggle", key = "zoneVendors", label = L["Pattern Vendor Alerts"],
			  desc = L["Chat line and merchant prompt for route patterns sold here."] },
			{ type = "button", label = L["GatherMate2 Spots"], text = L["Import"], alsoKeys = { "gm2Import" },
			  hidden = function() return not (ns.GatherFinds and ns.GatherFinds.GatherMate()) end,
			  disabled = function(get) return get("recordFinds") == false end,
			  desc = L["Adds GatherMate2's herb and ore spots to the recorded ones."],
			  func = function() if ns.GatherFinds then ns.GatherFinds.ImportGatherMate(true) end end },
		} },
		-- Everything Glowey's Recipes draws on the world map and the minimap (GatherMap.lua,
		-- GatherFollow.lua): one master switch, then one per layer. The world map's loop button is
		-- mouse-only; these rows are its controller path.
		{ label = L["Map"], items = {
			{ type = "toggle", key = "mapDraw", label = L["Draw on Maps"],
			  desc = L["Off: hides every loop, pin and button on the world map and minimap."] },
			{ type = "toggle", key = "mapLoop", label = L["Gathering Loop"], disabled = MapOff,
			  desc = L["World map: a herb and ore loop for route needs, else skill-ups."] },
			{ type = "color", label = L["Loop Color"], alsoKeys = { "loopAccent", "loopColor" },
			  get = LoopColorGet, set = LoopColorSet, reset = true, isSet = LoopOwn, disabled = LoopOff,
			  desc = L["The loop's line on the world map; the accent until one is picked."] },
			{ type = "button", label = L["Use Accent Color"], disabled = LoopOff,
			  hidden = function(get) return not (ns.standalone == true and get("loopAccent") == false) end,
			  func = function() LoopColorSet(nil) end },

			{ type = "toggle", key = "mapGrind", label = L["Skinning Grind Spots"], disabled = MapOff,
			  desc = L["World map: the best Skinning patches in the zone shown."] },
			{ type = "toggle", key = "mapVendors", label = L["Pattern Vendor Pins"], disabled = MapOff,
			  desc = L["World map: vendors here selling route patterns."] },
			{ type = "toggle", key = "mapButton", label = L["Loop Button"], disabled = MapOff,
			  desc = L["World map: the herb button that turns the loop on or off."] },
			{ type = "toggle", key = "followLoop", label = L["Loop on Minimap"],
			  disabled = function(get) return get("mapDraw") == false or get("mapLoop") == false end,
			  desc = L["Minimap pin on the loop's next stop; moves on each gather."] },
		} },
		-- The floors every profit line passes (Calc.WorthIt): the recipe page, the list's sale line,
		-- the pane and Glowey's Recipes: Profit. Under them, no profit amount is drawn anywhere.
		{ label = L["Profit Floors"], items = {
			{ type = "dropdown", key = "profitMargin", label = L["Least Return"], values = MARGINS, order = MARGIN_ORDER,
			  desc = L["Least profit as a share of the cost."] },
			{ type = "dropdown", key = "profitCraft", label = L["Least per Craft"], values = CRAFTS, order = CRAFT_ORDER,
			  desc = L["Least profit per craft."] },
			{ type = "dropdown", key = "profitPlan", label = L["Least per Plan"], values = PLANS, order = PLAN_ORDER,
			  desc = L["Least profit for a whole Profit plan."] },
			{ type = "dropdown", key = "profitDays", label = L["Price Days"], values = DAYS, order = DAY_ORDER,
			  desc = L["Days with a price, in the last 2 weeks, before a sale price counts."] },
		} },
	  } },
}

-- The "Tell me when a newer version is out" switch (Update.lua), on the first page.
-- Each installed price addon with more than one kind of price: which one, shown while that addon
-- is the Price Addon (PriceSources.lua's KINDS), under DaylightMogul's row.
for _, group in ipairs(pages[1] and pages[1].groups or {}) do
	if group.label == L["Prices"] then
		local at = #group.items + 1
		for i, row in ipairs(group.items) do
			if row.key == "priceSource" then at = i + 1 end
		end
		for _, k in ipairs(PRICE_ADDONS.KINDS) do
			table.insert(group.items, at, { type = "dropdown", key = k.key, label = L["%s Price"]:format(k.name),
				values = k.values, order = k.order, disabled = NoAH,
				hidden = function(get) return PRICE_ADDONS.Choice(get) ~= k.id end,
				desc = L["Which of %s's prices to use."]:format(k.name) })
			at = at + 1
		end
	end
end
if ns.UpdateGroup and pages[1] then table.insert(pages[1].groups, ns.UpdateGroup()) end
-- "Overlaps With Other Addons" (GloweyLib Clash.lua: the window of other addons doing the same jobs), there too.
if ns.ClashGroup and pages[1] then table.insert(pages[1].groups, ns.ClashGroup()) end
-- Help: Retake Tour, What's new, Revert to the profession window you had (Guide.lua, RecipesGuide.lua).
if ns.Guide and ns.Guide.HelpGroup and pages[1] then table.insert(pages[1].groups, ns.Guide.HelpGroup()) end
-- Credits and Licenses, last in Help: this addon's license, and whose the data is (Glowey's Recipes:
-- Data, read through DataLink.lua), with a word when that addon is missing or turned off.
if pages[1] then
	local help
	for _, group in ipairs(pages[1].groups) do
		if group.label == L["Help"] then help = group end
	end
	if not help then
		help = { label = L["Help"], items = {} }
		table.insert(pages[1].groups, help)
	end
	help.items[#help.items + 1] = { type = "text", label = function()
		local text = L["Credits and Licenses"] .. ": "
			.. L["Glowey's Recipes is by Glowey, all rights reserved (versions up to 3.4.0 were GPL-3.0). Its recipe, source, NPC, camping and disenchant data is a separate addon in the same download, %s (GPL-3.0), made from ForeverRecipes by Ismail (GPL-3.0), Polestar by the Polestar authors (GPL-3.0) and QuestieDB by the Questie team (GPLv3 terms the Questie team offers, with its caveat: see the data addon's LICENSE.md)."]:format(ns.DATA_TITLE)
			-- (ForeverDB.net's attribution, its license's section 7(b) term: word for word, in English,
			-- whatever the language.)
			.. " Data from ForeverDB.net (https://foreverdb.net)."
			-- (CC BY 4.0's attribution, in the words its owner asks for.)
			.. " Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0."
		text = text .. " " .. L["Its gathering, fishing and cloth data comes from Professionally Lost's GPL-3.0 data files by PinnoWasHere, made from CMaNGOS classic-db (GPL-3.0), ForeverDB.net and ItemTree's players' skinning and fishing records (ItemTree states no license), with herb and ore spots in Forever's new zones from GatherLite by Wuild (MIT, positions from Wowhead)."]
		-- (Professionally Lost's own code and art, with its author's permission: LICENSE.md "Portions".)
		text = text .. " " .. L["Routes, specializations and gathering build on Professionally Lost by PinnoWasHere: its code and art, used and changed with its author's permission (2026-12-04)."]
		if not ns.HasData() then text = text .. " " .. L["%s is missing or turned off."]:format(ns.DATA_TITLE) end
		return text
	end }
end

pcall(function()
	-- (With Daylight UI and another of Glowey's plugins on, its pages go under one "Glowey's" entry
	-- on the options rail: Hub.lua.)
	local spec = { addon = ADDON, dui = DUI,
		plugin = {
			title = "Glowey's Recipes",
			icon = "Interface\\AddOns\\" .. ADDON .. "\\Media\\icon-glyph.png",
			needs = { 1, 2 },
			short = L["Recipes"],
			color = { 0.95, 0.75, 0.35 },
			blurb = L["A profession window with costs, skill-up chances, a crafting queue and missing recipes."],
		},
		-- (marks: settings that are only our own notes of something done, never a player's choice. GloweyLib's
		-- Host.lua doesn't make Daylight UI's start profile a saved one for these alone.)
		module = { plugin = ADDON, label = L["Recipes"], defaults = DEFAULTS,
			marks = { lookTaken = true, mapSwitches = true }, options = { pages = pages } },
		words = { open = L["Open"], pages = L["Its settings, a page each."] },
		hubIcon = "Interface\\AddOns\\" .. ADDON .. "\\Media\\glowey-hub.png",
		hubBlurb = L["Glowey's plugins, in one place."],
		hubDesc = L["Glowey's plugins, in one place."],
	}
	if ns.Hub then ns.Hub.Join(spec) else
		DUI:RegisterPlugin(ADDON, spec.plugin)
		DUI:RegisterModule(ADDON, spec.module)
	end
end)

-- The route's own switches: the next route asked for is planned again (RoutePlan.lua's Forget only
-- flags; nothing is solved here).
local ROUTE_KEYS = { routeGather = true, routeAlts = true, routeEnchant = true, routeOwned = true, ignoreCamping = true }

me.On("SettingChanged", function(scope, path)
	-- DaylightUI's main button glow style is the list's lit step's too.
	if scope == "general" and path == "buttonGlow" then
		ns.Changed()
		return
	end
	-- Daylight UI's own Profit switch for its profession window: the pane beside it shows its cost
	-- and profit again, or leaves them to it (Pane.lua's ProfitHanded). Its "profitPrices" (2.5.4:
	-- its Auction House's or Auctionator's prices) decides whether it has any to show.
	if scope == "Professions" and (path == "profit" or path == "profitPrices") then
		ns.Changed()
		return
	end
	if scope ~= ADDON then return end
	if path == "vendorMarks" then
		if ns.Learn then ns.Learn.Refresh() end
		return
	end
	-- (Tooltips read these as they fill.)
	if path == "gatherTips" or path == "tooltips" or path == "farmTips" then return end
	-- (Use Disenchants moves Enchanting's Still to Buy, never its steps: drawn again, no new solve.)
	if path == "soldHere" or path == "routeDisenchant" then
		ns.Changed()
		return
	end
	-- The window's optional parts: drawn again without (or with) them; the vendor strip at once,
	-- while a vendor is open.
	if path == "profChips" or path == "showMissing" or path == "skillChance" then
		ns.Changed()
		return
	end
	if path == "vendorStrip" then
		if ns.Shop then ns.Shop.Refresh() end
		return
	end
	-- (The bank's Stage Materials strip comes or goes at once, while the bank is open.)
	if path == "stageMaterials" then
		if ns.Stage and ns.Stage.Changed then ns.Stage.Changed() end
		return
	end
	-- Professionally Lost's gathering extras: each follows its own switch at once.
	if path == "bagMarks" then
		if ns.BagMarks then ns.BagMarks.Refresh() ns.BagMarks.PaintGame() end
		return
	end
	if path == "mapLoop" or path == "mapFinds" or path == "zoneVendors" or path == "mapDraw" or path == "mapGrind"
		or path == "mapVendors" or path == "mapButton" or path == "loopAccent" or path == "loopColor" then
		if ns.GatherMap then ns.GatherMap.Refresh() end
		-- (Loop on Minimap follows the map loop and the master switch: off takes our pin away, on
		-- puts it back.)
		if (path == "mapLoop" or path == "mapDraw") and ns.GatherFollow then ns.GatherFollow.Changed() end
		return
	end
	if path == "followLoop" then
		if ns.GatherFollow then ns.GatherFollow.Changed() end
		return
	end
	if path == "recordFinds" or path == "mapSwitches" or path == "lookTaken" then return end
	if path == "paneWidth" then
		if ns.Pane then ns.Pane.Resize() end
		return
	end
	if path == "duiProfit" then
		ns.Changed()
		return
	end
	if path == "window" then
		if ns.Take then ns.Take.Recheck() end
		if ns.Swap then ns.Swap.Picked(ns.Get("window")) end
		return
	end
	if path == "winScale" then
		if ns.Window then ns.Window.Rescale() end
		return
	end
	if path == "winPlace" then
		if ns.Window then ns.Window.PlacementChanged() end
		return
	end
	if path == "duiOpacity" or path == "opacity" then
		ns.ReskinWindows()
		return
	end
	if ROUTE_KEYS[path] and ns.Route and ns.Route.Forget then ns.Route.Forget("settings") end
	-- (The vendors' marks leave camping blueprints out too.)
	if path == "ignoreCamping" and ns.Learn then ns.Learn.Refresh() end
	-- (Read where they're used: no price or plan rests on these. The window's own are drawn by Window.lua.)
	if path == "askBuyAll" or path == "winHeight" or path == "detailsDefault" or path == "blizzardLayout"
		or path == "newLayout" or path == "cardLook" or path == "cardStyle" or path == "cardLookBefore"
		or path == "cardMaterials" or path == "cardChance" or path == "lookPicked"
		or path == "duiCraftChecked" or path == "pinnedLook" then return end
	if ns.Calc then ns.Calc.Forget() end
	RefreshPinned()
	if PaneShown() then ns.Changed() end
	-- Price Basis picked (here or on Profit's tab, both write it through Set): how many items it
	-- covers is counted a slice a frame, and when some are short one chat line says which stands in.
	if path == "priceBasis" and ns.Calc and ns.Calc.BasisCoverage then
		ns.Calc.BasisCoverage(function(result)
			for _, line in ipairs(ns.Calc.CoverageLines(result)) do ns.Print(line) end
		end)
	end
end)

me.On("StyleChanged", function()
	ns.ReskinWindows()
	if ns.Doc then ns.Doc.Restyle() end
	if ns.Cards and ns.Cards.Restyle then ns.Cards.Restyle() end
	if ns.Pane then ns.Pane.Restyle() end
	if ns.Window then ns.Window.Restyle() end
end)

-- /recipes (or /dr): the window, on the open profession or the last one you had open.
SLASH_DAYLIGHTRECIPES1 = "/recipes"
SLASH_DAYLIGHTRECIPES2 = "/dr"
-- /recipes list: the pinned list, opened or closed, whichever profession window is in use.
SlashCmdList.DAYLIGHTRECIPES = function(msg)
	if type(msg) == "string" and msg:lower():match("^%s*(.-)%s*$") == "list" then
		if ns.PinnedList then ns.PinnedList.Toggle() end
		return
	end
	if ns.Get("window") ~= "recipes" then
		ns.Print(L["The Docked Pane is in use: set %s to %s in the options."]:format(ns.Gold(L["Profession Window"]), ns.Gold(L["Recipes Window"])))
		return
	end
	if ns.Window then ns.Window.Toggle() end
end

ns.ok = true
