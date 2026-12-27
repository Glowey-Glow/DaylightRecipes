-- Glowey's Recipes' public API, for plugins of its own (Glowey's Recipes: Profit): the global
-- DaylightRecipes.API. Read-only on everything of ours but the crafting queue, and a plugin's own
-- tab in the profession window. Nothing here runs until a plugin calls it.
-- Glowey's Recipes is All Rights Reserved, but addons of your own may call this API (LICENSE.md).
-- Recipes() and the other data calls hand out Glowey's Recipes: Data's tables (GPL-3.0-only).
--   major                     1 (a change that breaks a call raises it)
--   minor                     4 (OnDress; 3: Ignored; 2 since 5.3.0: the calls marked "minor 2" below; 1 since
--                             5.1.0, nil before: check it)
--   Price(itemID)             the Auction House price in use (the picked addon's, DaylightMogul's,
--                             Daylight UI's or our own), copper or nil
--   PriceAge(itemID)          how long ago that price was seen, seconds, or nil (not known)
--   Listed(itemID)            how many were listed when it was seen, or nil (not known)
--   DaylightLows(itemID)      Daylight UI's Auction House's daily lows of an item, a flat list
--                             day (days since 1970), low, ... oldest first (its last 14 days), or nil
--   Stale(itemID)             whether that price is over a day old
--   FromAddon(itemID)         whether the price in use is from another addon the player picked
--                             (PriceSources.lua); with PriceAge nil, that addon keeps no age (TSM,
--                             Auctioneer). (Newer than 4.2.0: check it's there first.)
--   HasPrices()               whether Auction House prices are in use at all
--   Unit(itemID)              the cheaper of the Auction House and a vendor: copper, "ah" | "vendor"
--   Vendor(itemID)            the cheapest vendor's price for one, or nil
--   BuyCost(itemID, n, skip)  n bought the cheapest way (the Auction House's listings when fresh,
--                             after the `skip` cheapest), copper or nil, and whether that's exact
--   Materials(spell)          { { itemID, count }, ... } (a copy)
--   Output(spell)             itemID, count made (nil for an enchant)
--   ItemInfo(itemID)          name, link, quality, icon, vendor sell price, bind type
--   Recipes()                 the recipe data, spell -> { line, thresholds, materials, output,
--                             recipe item } (ours: read it, never write to it)
--   Ignored(spell)            whether the player leaves this recipe out of suggestions (Ignore Camping
--                             Crafts). (minor 3)
--   Cooldown(spell)           whether a recipe has a cooldown (Transmutes, Mooncloth, any the game
--                             has reported one for), cooling down now or not
--   ReadyIn(spell)            a recipe with a cooldown: seconds until it's ready (0: ready now) and
--                             that wait as text ("5h 12m", nil when ready); nil for a recipe without
--                             one. (Newer than 4.2.0: check it's there first.)
--   Known()                   spell -> true: the recipes this character knows (read only), and the
--                             ones every character has (Automatic)
--   LearnAt(spell)            the skill it's learned at, or nil
--   TrainerCost(spell)        the cheapest of its trainers you can reach, copper (what this character
--                             pays: its reputation discount there taken off), or nil
--   Faction()                 "A" or "H"
--   VariantFaction(spell)     the faction a recipe is for, when it has a variant per faction
--   Automatic(spell)          whether every character has it
--   Profession()              the open profession: { line, name, skill, max, linked }, or nil
--   HouseKey()                this character's Auction House, as a text key (one per set of rules)
--   Version()                 a number that changes whenever prices or a setting changed (what's
--                             worked out from them is out of date)
--   Queue(spell, count)       adds crafts to the crafting queue
--   Queued(spell)             how many crafts of a recipe are in it that Queue or the player added (0: none; a
--                             route's and an alt's list's are not counted). (Newer than 5.9.0: check it's there first.)
--   Crafted(spell)            how many crafts of a recipe left those same entries by being made, this session (it
--                             only goes up; removed ones are not in it). (Newer than 5.9.0: check it's there first.)
--   RegisterTab(key, label, draw, view)   a tab of the plugin's own after ours (false: the key is taken, as ours
--                             are, "materials" and "spec" too: Card Look's own tabs);
--                             view (optional): view(d) hands out what that page shows, read only, for a page
--                             of ours drawn another way (a Recipes without it ignores it); draw(d, ctx) draws its page
--                             on our doc (Doc.lua's d:Line, d:Heading, d:Row, d:Buttons,
--                             d:Pickers, d:Gap, d.state); ctx.pick(spell) shows a recipe,
--                             ctx.pickMissing(spell) one you don't know (on the Recipes tab's
--                             To Learn view, the Missing tab before 2026-12-16; newer than 4.2.0:
--                             check it's there), ctx.redraw() draws the page again
--   SetTab(key)               shows a tab
--   Showing(key)              whether that tab is on show right now: ours or a plugin's in our
--                             window (open, not rolled up, not an alt's page), or one of the docked
--                             pane's ("recipe", "missing"; not folded away). true or false.
--                             "missing" is the Recipes tab's To Learn view (also asked as "learn").

--                             (4.1.1: check it's there before calling it on an older Recipes)
--   Redraw()                  draws what's open again (on the next frame)
--   OnPrices(fn)              fn() after prices change (once things are quiet), never in a burst
--   Money(copper), ItemName(itemID, d), RecipeName(spell), Color(ink), PricesNote(d), Print(msg),
--   L, Plural(n, one, many)   our look's and words' helpers, so a plugin's page reads as ours
-- Minor 1 (5.1.0): one price pipeline, one cost, one profit and its floors (Calc.lua):
--   Grade(age, hasSteps)      "exact" | "fresh" | "stale" | "old" | "none" (Calc.Grade's one table)
--   PriceInfo(itemID)         { price, age, grade, days, usual, listed, source } or nil (a copy);
--                             also as Confidence(itemID). Minor 2 adds basis, basisHow,
--                             basisShort, need, window, days14; days counts the basis' window
--                             (window: 14, or 7 under the 7-Day Average), days14 the last 14
--   Usual(itemID, days)       the median of the last 14 days' daily lows (7 before minor 2), nil
--                             with fewer than `days` days (3 when not said), and how many days
--   History(itemID)           { { day, low, qty, src }, ... } oldest first, the last 14 days
--   PlanCost(itemID, n)       n bought for a plan: copper or nil (no price, or one over three days
--                             old), exact, grade, "vendor" | "auction"
--   MakeOrBuy(itemID, n, depth, line)  the cheaper of buying and making (this profession's
--                             recipes you know, `depth` levels down, 2 when not said): copper or
--                             nil, exact, worst grade, unpriced { itemID, ... }, how ("vendor" |
--                             "auction" | the spell made with), ah (true: an Auction House price is
--                             anywhere in it, so it is called an estimate; added 2026-12-21)
--   Worth(spell)              what one craft is worth each way (Calc.Worth: a copy of its numbers, costAH
--                             true when an Auction House price is in its cost,
--                             routes = { { label, text, value, cost, profit, margin, exact, grade } })
--   WorthIt(spell, label)     ok, fails { "price" | "age" | "days" | "listed" | "margin" | "craft" },
--                             { profit, margin, confidence = "sure" | "likely", exact, days, need }
--   Verdict(spell, label)     the words a page shows for it: { word, amount, ink, estimate, note }
--                             or nil (note: minor 2, DataNote's words)
--   Floors()                  { margin, craft, plan, days } (Recipes' Profit Floors settings)
--   SetFloor(key, value)      sets one, from a player's click only ("margin" or "profitMargin",
--                             one of its choices: FloorChoices()); true when saved
--   FloorChoices()            { { key, field, default, choices = { ... } }, ... } (a copy)
--   CheckPrices(ids, onDone)  reads the price steps of the items at the Auction House (Check
--                             Prices); onDone() once it ends. false when it can't start
--   CanCheckPrices()          whether that can start now (the Auction House open, ours in use)
--   Deposit(itemID, qty)      the deposit of one listing for the duration the game's sell frame
--                             opens on (its CVar, the game's default until changed: Duration()),
--                             copper, or nil
--   AHCut()                   the Auction House's cut: 0.05, or 0.15 with the Auction House Cut
--                             setting on Neutral (newer than 5.1.0: the setting)
--   RouteMarks()              whether Mark the Route Step is on (Glowey's Gear reads it once, to
--                             carry the old shared switch over to its own arrow setting). Newer
--                             than 5.1.0: check it's there first.
-- Minor 2 (5.3.0): Price Basis (Calc.lua), one for all of Glowey's Recipes and its plugins:
--   Basis(itemID)             with an item: copper at the basis, how ("median" | "lowest" |
--                             "average"), short (the other one stood in); without: the basis key
--   SetBasis(key)             sets it, from a player's click only; true when saved
--   BasisChoices()            { { key, label, word }, ... } (label fits a picker; word, a tooltip's)
--   BasisWord(key)            the tooltip's word for a basis ("Median (14 Days)")
--   BasisCoverage(fn)         counts the open profession's items the basis covers, a slice a frame;
--                             fn(result) when done: { basis, total, short, none, noLow, need }
--   Coverage()                that result while it still holds, or nil
--   CoverageLines(result)     its words, { line, ... } (empty when all is covered)
--   DataNote(days, need, window) "No Price History" | "Price Days: 2 of 14" | nil: what a verdict
--                             says when too few days back it (window: PriceInfo's, the basis' when nil)
--   Duration()                the auction duration the deposit is for: index (1-3), its words
-- Minor 4: another addon's look on the profession window's parts:
--   OnDress(fn)               fn(part, kind) for each part of the profession window as it is made,
--                             and at once for each made before; true when registered. kind: "tab",
--                             "chip", "toggle", "row", "scrollbar", "button", "input", "dropdown",
--                             "close", "iconButton", "mapButton" (what each part is: WindowList.lua's
--                             W.Dress; "close" and "mapButton" are also outside the window).
--                             Rows are made as the list grows; a part may be made during a fight,
--                             so fn changes looks only. Each call is pcall'd.
local _, ns = ...
if not ns.ok then return end

local API = { major = 1, minor = 4 }

local function Calc() return ns.Calc end

function API.Price(itemID) return Calc().AH(itemID) end
function API.PriceAge(itemID) return Calc().AHAge(itemID) end
function API.DaylightLows(itemID)
	return ns.Prices and ns.Prices.DaylightLows and ns.Prices.DaylightLows(itemID) or nil
end
function API.Listed(itemID) return Calc().Listed(itemID) end
function API.Stale(itemID) return (Calc().Stale(itemID)) end
function API.FromAddon(itemID)
	local S = ns.Sources
	if not (S and S.External and S.External()) or not Calc().AH(itemID) then return false end
	return S.Get(itemID) ~= nil
end
function API.HasPrices() return Calc().HasAH() end
function API.Unit(itemID)
	local u, kind = Calc().Unit(itemID)
	return u, kind
end
function API.Vendor(itemID) return (Calc().Vendor(itemID)) end
function API.BuyCost(itemID, n, skip) return Calc().BuyCost(itemID, n, skip) end
function API.Materials(spell)
	local out = {}
	for i, m in ipairs(Calc().Materials(spell)) do out[i] = { m[1], m[2] } end
	return out
end
function API.Output(spell) return Calc().Output(spell) end
function API.ItemInfo(itemID) return Calc().ItemInfo(itemID) end
function API.Recipes() return ns.Recipes or {} end
function API.Ignored(spell) return ns.Ignore ~= nil and ns.Ignore.Craft(spell) end

-- (Cooldowns.lua's list: the named ones and any the game has reported a cooldown for.)
function API.Cooldown(spell)
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	if meta and meta.cooldown then return true end
	local C = ns.Cooldowns
	return C and C.IsCooldownRecipe and C.IsCooldownRecipe(spell) or false
end
-- (Cooldowns.ReadyAt: the game's word when it answers, else the time saved for this character.)
function API.ReadyIn(spell)
	local C = ns.Cooldowns
	if not (C and C.ReadyAt and API.Cooldown(spell)) then return nil end
	local at = tonumber(C.ReadyAt(spell, ns.state and ns.state.line)) or 0
	local left = at - time()
	if left <= 0 then return 0, nil end
	return left, C.Left(at)
end

function API.Known() return ns.Where.KnownSet() end
function API.Automatic(spell) return ns.AutomaticRecipes and ns.AutomaticRecipes[spell] and true or false end
function API.LearnAt(spell) return ns.Where.Required(spell) end
function API.TrainerCost(spell)
	local list = ns.Where.TrainerRows(spell)
	if type(list) ~= "table" then return nil end
	local best
	for _, rec in ipairs(list) do
		if type(rec) == "table" and ns.Where.Npc(rec[1]) then
			-- (What this character pays there: the full fee less its discount with the trainer's faction.)
			local copper = type(rec[2]) == "number" and (ns.Calc.Paid(rec[2], rec[1])) or 0
			if not best or copper < best then best = copper end
		end
	end
	return best
end
function API.Faction() return ns.Faction() end
-- (Meta for a recipe the faction picks between: its variantFaction.)
function API.VariantFaction(spell)
	local meta = ns.RecipeMeta and ns.RecipeMeta[spell]
	return meta and meta.variantFaction or nil
end
function API.Profession()
	local S = ns.state
	if not S or not S.line then return nil end
	return { line = S.line, name = S.name, skill = S.skill, max = S.max, linked = S.linked and true or false }
end
function API.Version()
	-- (A fresh price step gone stale moves it too: Calc.Expire.)
	local C = Calc()
	if C.Expire then C.Expire() end
	return C.version
end
-- The key of this character's Auction House (its price book's: Store.RealmKey).
function API.HouseKey() return ns.Store.RealmKey() end

function API.Queue(spell, count) if ns.Queue then ns.Queue.Add(spell, count) end end
function API.Queued(spell)
	local n = 0
	for _, e in ipairs(ns.Queue and ns.Queue.List() or {}) do
		if e.spell == spell and not e.route and not e.list then n = n + (tonumber(e.count) or 0) end
	end
	return n
end
function API.Crafted(spell) return ns.Queue and ns.Queue.Crafted(spell) or 0 end

-- A plugin's tab: kept in ns.ExtraTabs, its key after ours (WindowState.lua's AddTab).
-- (view: ns.ExtraTabs[key].view, nil when the plugin gives none: its own page is drawn then.)
function API.RegisterTab(key, label, draw, view)
	if type(key) ~= "string" or type(draw) ~= "function" then return false end
	ns.ExtraTabs = ns.ExtraTabs or {}
	-- (A key taken, ours or another plugin's, is refused: one page a tab.)
	if ns.ExtraTabs[key] or (ns.Window and ns.Window.TabWord and ns.Window.TabWord(key))
		or (ns.WinState and ns.WinState.ALIASES and ns.WinState.ALIASES[key]) then return false end
	ns.ExtraTabs[key] = { label = tostring(label or key), draw = draw,
		view = type(view) == "function" and view or nil }
	if ns.WinState then ns.WinState.AddTab(key) end
	if ns.Window and ns.Window.Shown() then ns.Changed() end
	return true
end
function API.SetTab(key) if ns.Window and ns.Window.SetTab then ns.Window.SetTab(key) end end
function API.Showing(key)
	if type(key) ~= "string" then return false end
	-- ("learn": the To Learn view's other name; "missing" stays its key. WindowState.ALIASES)
	local alias = ns.WinState and ns.WinState.ALIASES and ns.WinState.ALIASES[key]
	if alias then key = alias end
	if ns.Window and ns.Window.Showing and ns.Window.Showing(key) then return true end
	return (ns.Pane and ns.Pane.Showing and ns.Pane.Showing(key)) and true or false
end
function API.Redraw() if ns.Changed then ns.Changed() end end

local heard = {}
function API.OnPrices(fn) if type(fn) == "function" then heard[#heard + 1] = fn end end
-- (Prices.lua's Touched, once prices changed.)
function ns.PricesHeard()
	for _, fn in ipairs(heard) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
end

-- (Minor 1.)
local function Copy(t, seen)
	if type(t) ~= "table" then return t end
	seen = seen or {}
	if seen[t] then return seen[t] end
	local out = {}
	seen[t] = out
	for k, v in pairs(t) do out[k] = Copy(v, seen) end
	return out
end
function API.Grade(age, hasSteps) return Calc().Grade(age, hasSteps) end
function API.PriceInfo(itemID) return Copy(Calc().PriceInfo(itemID)) end
API.Confidence = API.PriceInfo
function API.Usual(itemID, days) return Calc().Usual(itemID, days) end
function API.History(itemID)
	local P = ns.Prices
	return Copy(P and P.History and P.History(itemID) or {})
end
function API.PlanCost(itemID, n) return Calc().PlanCost(itemID, n) end
function API.MakeOrBuy(itemID, n, depth, line) return Calc().MakeOrBuy(itemID, n, depth, line) end
function API.Worth(spell) return Copy(Calc().Worth(spell)) end
function API.WorthIt(spell, label) return Calc().WorthIt(spell, label) end
function API.Verdict(spell, label) return Calc().Verdict(spell, label) end
function API.Floors() return Calc().Floors() end
function API.SetFloor(key, value) return Calc().SetFloor(key, value) end
function API.FloorChoices() return Copy(Calc().FLOORS) end
function API.CanCheckPrices()
	local P = ns.Prices
	return P and P.CanCheck and P.CanCheck() and not P.Checking() or false
end
function API.CheckPrices(ids, onDone)
	local P = ns.Prices
	if not (P and P.Check) then return false end
	local done = false
	return P.Check(ids, function()
		if done or P.Checking() then return end
		done = true
		if type(onDone) == "function" then
			local ok, err = pcall(onDone)
			if not ok then geterrorhandler()(err) end
		end
	end)
end
function API.Deposit(itemID, qty) return Calc().Deposit(itemID, qty) end
function API.AHCut() return Calc().Cut() end

-- (Minor 2.)
function API.Basis(itemID)
	if itemID == nil then return Calc().BasisKey() end
	return Calc().Basis(itemID)
end
function API.SetBasis(key) return Calc().SetBasis(key) end
function API.BasisChoices()
	local out = {}
	for _, key in ipairs(Calc().BASES) do
		out[#out + 1] = { key = key, label = Calc().BasisLabel(key), word = Calc().BasisWord(key) }
	end
	return out
end
function API.BasisWord(key) return Calc().BasisWord(key) end
function API.BasisCoverage(fn) return Calc().BasisCoverage(fn) end
function API.Coverage() return Copy(Calc().Coverage()) end
function API.CoverageLines(result) return Calc().CoverageLines(result) end
function API.DataNote(days, need, window) return Calc().DataNote(days, need, window) end
function API.Duration() return Calc().Duration() end
function API.RouteMarks() return ns.Get("marks") ~= false end

function API.Money(copper) return Calc().Money(copper) end
function API.ItemName(itemID, d) return ns.Doc.ItemName(itemID, d) end
function API.RecipeName(spell) return ns.Doc.RecipeName(spell) end
function API.Color(ink) return ns.Doc.Color(ink) end
function API.PricesNote(d) if ns.Pages and ns.Pages.Prices then ns.Pages.Prices(d) end end
function API.Print(msg) ns.Print(msg) end
API.L = ns.L
function API.Plural(n, one, many) return ns.Plural(n, one, many) end
function API.OnDress(fn)
	local W = ns.Win
	if not (W and W.OnDress) then return false end
	return W.OnDress(fn)
end

_G.DaylightRecipes = _G.DaylightRecipes or {}
_G.DaylightRecipes.API = API
