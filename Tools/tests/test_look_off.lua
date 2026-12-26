-- The lasting guard that today's look stays as it is while the Card Look (Preview) is built beside it: with the
-- look off, every page draws the same rows, lines, buttons and headings as it did at slice 0.
-- Each situation below draws a page on a doc that writes down every call: its kind, order, texts, icon, inks, what
-- can be pressed, what is off. A situation's record is its number of calls and two sums over their text.
-- THE REFERENCE is Tools/tests/look_off_base.lua: { source = "<a digest>", [situation] = { calls, sum, sum } }. It is made
-- from the source DDS-15 has compared with the base (9d5f1cd7) by reading and found today's look unchanged in, 3b01bc94,
-- and names that digest, never the base's: our test tool runs the current source only, so this test was never run on the
-- base and can't say anything of it. What changed from the base to there is DDS-15's comparison and the lab's case `looks`
-- (Development/Tests/lab), which does run the base's package.
-- It is only ever this test's own print (the log's LOOKBASE lines, printed by every run). One thing is filled in by
-- hand: the digest of the source that run was on, from the run's own record, as a test can't read it. A situation that is
-- missing, not recorded yet (a text in place of its figures) or drawn another way fails. A difference:
-- compare the LOOK lines of the two logs, they hold every call in full. A page changed on purpose in today's look needs
-- a new reference, with the owner's decision named beside it.
-- THE WORDS changed on purpose on 2026-12-23 (the owner's display text standard, CLAUDE_TEAM/TEXT_STANDARD.md), and nothing
-- else did. So the reference's figures stay the ones made before, and each situation is drawn with both:
--   * the OLD WORDS put back (OLD below, written out by hand from the standard's numbers): held against the reference as
--     before, byte for byte. A row, count, order, ink, icon, gap, press or number that differs still fails, and so does a
--     word that changed without being in OLD;
--   * the words of today: they say what `must` lists (written from the standard), none of the old phrases, and call by call
--     they are the same rows as with the old words: the same keys, inks, icons and presses, and the same numbers in the
--     same places. Only one number may differ: what was "buy 20" is said for each place, and has to add up to it.
-- Covered: the Queue tab, the recipe page, To Learn and its detail, the Auction House price lines, the Route tab
-- (New Layout off and on), its card and its detail, Profit. Not here: pages in files the look leaves alone (Craft.lua,
-- GatherPage.lua, Camp.lua), and how the window lays the pages out (test_window_smoke.lua, test_layout.lua).
-- FAULT, one line each, any of them caught: swap two d:Row calls; drop `icon = icon`; `off = nil` on a button; a
-- changed ink or word; an extra d:Gap; a view that draws or writes to what the page reads next.
-- luacheck: globals GAME CreateFrame DaylightRecipesProfitDB NS
-- luacheck: read globals T SAY ADDON_ROOT LoadGloweyLib time
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
-- (The base's digest: a reference that names it is refused, as this test never ran there.)
local NOT_THIS = "9d5f1cd7f118c57b7805cb03b6fb282821f1d6384e812fc935171f422540c89d"
local TO_FILL = "<the digest of the source this run was on>"
local made, why = loadfile(ADDON_ROOT .. "/Tools/tests/look_off_base.lua")
local BASE = made and made() or nil

-- ---- the recording doc --------------------------------------------------------------------------------------
-- A value as text: a function is only "fn", a table its keys in order.
local function Text(v, depth)
	if type(v) == "function" then return "fn" end
	if type(v) ~= "table" then return (tostring(v):gsub("\n", "\\n")) end
	if (depth or 0) > 4 then return "{...}" end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if type(a) == type(b) and type(a) ~= "boolean" then return a < b end
		return type(a) .. tostring(a) < type(b) .. tostring(b)
	end)
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Text(v[k], (depth or 0) + 1) end
	return "{" .. table.concat(out, "; ") .. "}"
end
-- The same call with every text the player reads cut down to its numbers, in order: what has to be alike whatever the
-- words are. (What is to buy is said for each place since the standard: its numbers are added up again.)
local SAID = { left = true, right = true, sub = true, text = true, title = true, label = true, values = true }
local function Numbers(text)
	text = text:gsub("Buy From Vendor (%d+) · Buy On AH (%d+)", function(a, b) return tostring(a + b) end)
	local out = {}
	for n in text:gmatch("%d+") do out[#out + 1] = n end
	return "<" .. table.concat(out, ",") .. ">"
end
local function Bare(v, said)
	if type(v) == "string" and said then return Numbers(v) end
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Bare(x, said or SAID[k] == true) end
	return out
end
-- Which of a call's plain arguments are texts.
local TEXT_AT = { line = { true }, heading = { true }, fold = { false, true, true } }
local Doc = {}
Doc.__index = Doc
local function NewDoc(state)
	return setmetatable({ calls = {}, shape = {}, state = state or {}, y = 0, width = 420, pad = 14 }, Doc)
end
local function Add(d, kind, ...)
	local out, bare = { kind }, { kind }
	for i = 1, select("#", ...) do
		local v = (select(i, ...))
		out[#out + 1] = Text(v)
		bare[#bare + 1] = Text(Bare(v, TEXT_AT[kind] and TEXT_AT[kind][i] == true))
	end
	d.calls[#d.calls + 1] = table.concat(out, " | ")
	d.shape[#d.shape + 1] = table.concat(bare, " | ")
end
local function Inked(d) return { SetTextColor = function(_, ...) Add(d, "ink", ...) end } end
function Doc:Begin() self.calls, self.shape = {}, {} end
function Doc.Finish() end
function Doc.Top() end
function Doc:Wait(id) Add(self, "wait", id) end
function Doc.Waiting() return false end
function Doc:Gap(n) Add(self, "gap", n) end
function Doc:Rule(indent) Add(self, "rule", indent) end
function Doc:Bar(...) Add(self, "bar", ...) end
function Doc:Heading(text) Add(self, "heading", text) end
function Doc:Line(text, size, ink, indent) Add(self, "line", text, size, ink, indent) return Inked(self) end
function Doc:Row(o) Add(self, "row", o) return { right = Inked(self), left = Inked(self) } end
function Doc:Buttons(list, indent, opts)
	for _, b in ipairs(list) do Add(self, "button", b) end
	Add(self, "buttons end", indent, opts)
end
function Doc:Pickers(list, indent)
	for _, p in ipairs(list) do Add(self, "picker", p) end
	Add(self, "pickers end", indent)
end
function Doc:Fold(o)
	local open = self.state.fold and self.state.fold[o.key]
	if open == nil then open = o.open == true end
	local count = o.count
	if type(count) == "function" then count = count() end
	Add(self, "fold", o.key, o.title, count, open)
	return open
end

local function Sums(calls)
	local a, b = 7, 11
	for _, line in ipairs(calls) do
		for i = 1, #line do
			local c = line:byte(i)
			a, b = (a * 31 + c) % 4294967291, (b * 131 + c) % 4294967279
		end
		a, b = (a * 31 + 10) % 4294967291, (b * 131 + 10) % 4294967279
	end
	return a, b
end

-- ---- the words before the text standard ----------------------------------------------------------------------
-- Today's word -> the one the reference was made with, by file (one word can have had two forms). Two words that stay
-- are not here: the source word "No Price Yet" (OldPages) and Profit's "Profit If All Sell (Estimate)" row (AFTER).
local OLD = {
	["Pages.lua"] = {
		["Skill-Up"] = "Skill-up", ["Orange %d"] = "orange %d", ["Yellow %d"] = "yellow %d", ["Green %d"] = "green %d",
		["Gray %d"] = "gray %d", ["About %.1f Crafts per Point"] = "About %.1f crafts a point.",
		["In Bags %d"] = "%d in bags", ["In Bank %d"] = "%d in the bank", ["In Mail %d"] = "%d in the mail",
		["%s Has %d (Mail Them)"] = "%s has %d (mail them)", ["+%d on Alts"] = "+%d on alts",
		["Estimate: %s Each"] = "Estimate: %s each", ["AH Estimate: %s Each"] = "AH Estimate: %s each",
		["%s, %s Each"] = "%s, %s each", ["%s, Estimate: %s Each"] = "%s, Estimate: %s each",
		["Price Over 3 Days Old"] = "Price over 3 days old", ["No Price Yet"] = "No price yet",
		["Estimate per Disenchant · %s at a Time, %s of the Time"] = "Estimate per disenchant · %s at a time, %s of the time",
		["Per Disenchant · %s at a Time, %s of the Time"] = "Per disenchant · %s at a time, %s of the time",
		["+%d More"] = "and %d more", ["%d Recipe Not Known"] = "%d recipe you don't know",
		["%d Recipes Not Known"] = "%d recipes you don't know", ["%d Camping Craft Ignored"] = "%d camping craft ignored",
		["%d Camping Crafts Ignored"] = "%d camping crafts ignored", ["%d Left"] = "%d left", ["Last Scan %s"] = "Last scan %s",
		["Prices for Materials, From One Full Scan"] = "Prices for materials, from one full scan",
		["Made in the Step Before"] = "made in the step before", ["Need %d More"] = "need %d more",
		["%d Kept for Other Professions"] = "%d kept for other professions", ["%d Short, No More for Sale"] = "%d short, no more for sale",
		["%d with No Price Yet"] = "%d with no price yet", ["%d Removed From the List"] = "%d removed from the list",
		["Can Make %d"] = "you can make %d",
	},
	["RoutePage.lua"] = {
		["%s and %d More"] = "%s and %d more", ["Estimate · Prices Checked %d Min Ago"] = "Estimate · Prices checked %d min ago",
		["No Price: %s"] = "No price: %s", ["Checking Prices: %d of %d"] = "Checking prices: %d of %d", ["No Price Yet"] = "No price yet",
		["%d per Craft"] = "%d per craft", ["Made on the Route"] = "Made on the route", ["To Gather"] = "To gather", ["To Make"] = "To make",
		["In Bank %d"] = "%d in Bank", ["%d Bought with No Price Recorded"] = "%d bought with no price recorded",
		["Sure Recipe: %s, %s per Point (Estimate)"] = "Sure recipe: %s, %s per point (Estimate)",
		["Sure Recipe: %s, %s per Point"] = "Sure recipe: %s, %s per point", ["%d Min"] = "%d min", ["%d Days"] = "%d days",
		["%s Hour"] = "%s h", ["%s Hours"] = "%s h", ["%s Gathers %s"] = "%s gathers %s", ["%s Makes %s"] = "%s makes %s",
		["Its Gear Disenchants for Enchanting"] = "Its gear disenchants for Enchanting", ["Uses %s in Bags"] = "Uses %s on Hand",
		["Extra Points From Loot in Bags"] = "Extra Points from Loot on Hand", ["Plus the Patterns"] = "Plus the patterns",
		["Across the Route · No Switch Applied"] = "Across the route · No switch applied",
		["%s Takes %d (+%d %s)"] = "%s takes %d (+%d %s)", ["%s Takes %d"] = "%s takes %d", ["%d %s Recorded"] = "%d %s recorded",
		["Recorded Trading at %s"] = "Recorded trading at %s", ["Starts %s (%d): %d Short of %s"] = "Starts %s (%d): %d short of %s",
		["%d for Skill-Ups"] = "%d for skill-ups", ["The Route Uses Its Recipes"] = "The route uses its recipes",
		["Unlocks %d Recipe"] = "Unlocks %d recipe", ["Unlocks %d Recipes"] = "Unlocks %d recipes",
	},
	["DaylightRecipesProfit/Page.lua"] = {
		["%s Over Usual Price"] = "%s over usual price", ["%s Under Usual Price"] = "%s under usual price", ["At Usual Price"] = "at usual price",
		["Buy the Recipe First"] = "buy the recipe first", ["Learn It First"] = "learn it first",
		["%s, Pays Back in %d Craft"] = "%s, pays back in %d craft", ["%s, Pays Back in %d Crafts"] = "%s, pays back in %d crafts",
		["Over 6x Materials: Check Price"] = "over 6x materials: check price",
		["Estimate · Prices Checked %d Min Ago"] = "Estimate · Prices checked %d min ago",
		["Profit If All Sell, Under %s"] = "Profit if all sell, under %s", ["Total Crafting Estimate %s"] = "Total crafting estimate %s",
		["Total Crafting Cost %s"] = "Total crafting cost %s", ["First Make %s"] = "first make %s",
		["Profit per Craft (Estimate)"] = "Profit per craft (Estimate)",
	},
}
-- (Profit's plan rows began "Profit if all sell (Estimate) · ", while the plan's own row said it with capitals already: one
-- word today, told apart by what follows.)
local AFTER = { "Profit If All Sell %(Estimate%) · ", "Profit if all sell (Estimate) · " }
-- No line of today's pages has one of these left.
local GONE = { "in the bank", "in the mail", "in bags", "in Bank", "buy %d", "need %d", "you can make", "mail them", "on alts",
	"removed from", "kept for other", "No price yet", "no price yet", "No price: ", "Stale, seen", "^line | and %d", "crafts a point",
	"per craft", "To gather", "To make", "Made on the route", "for skill%-ups", "Skill%-up", "orange %d", "yellow %d", "green %d",
	"gray %d", "%dc each", "checked %d+ min", "Last scan", "%d left", "recipes? you don't know", "Total crafting", "if all sell",
	"No switch applied", "Across the route", "Plus the patterns", "%d recorded", "The route uses" }

local old, keep = false, false
-- A page's file, loaded so that its words can be the old ones while `old` is on.
local function LoadPage(r, file)
	local words, L, Plural = OLD[file] or {}, r.L, r.Plural
	r.L = setmetatable({}, { __index = function(_, key)
		if old and words[key] and not (keep and key == "No Price Yet") then return words[key] end
		return L[key]
	end })
	r.Plural = Plural and function(n, one, many, ...)
		if old then one, many = words[one] or one, words[many] or many end
		return Plural(n, one, many, ...)
	end
	PG.Load(r, file)
	r.L, r.Plural = L, Plural
end
-- What the standard changed in Pages.lua by more than a word, as it was: one "buy 20" whatever the place, the place always
-- beside the name, an old price by when it was seen, the scan's age as in a sentence.
local function OldPages(r)
	local P, D = r.Pages, r.Doc
	local Words, Word, Place, Stale, Source, Label = P.BuyWords, P.BuyWord, P.PlaceWord, P.StaleText, P.SourceWord, D.AgoLabel
	assert(Words and Word and Place and Stale and Source and Label, "Pages.lua's and Doc.lua's functions of the text standard")
	P.BuyWords = function(vendor, ah, missing, ...)
		if old then return { ("buy %d"):format((vendor or 0) + (ah or 0) + (missing or 0)) } end
		return Words(vendor, ah, missing, ...)
	end
	P.BuyWord = function(kind, units)
		if old and units then return ("buy %d"):format(units) end
		return Word(kind, units)
	end
	P.PlaceWord = function(word) if old then return word end return Place(word) end
	P.StaleText = function(age)
		if old then return ("Stale, seen %s"):format(D.Ago(time() - (age or 0))) end
		return Stale(age)
	end
	-- (The source word said "No Price Yet" already.)
	P.SourceWord = function(...)
		keep = true
		local word = Source(...)
		keep = false
		return word
	end
	D.AgoLabel = function(...) if old then return D.Ago(...) end return Label(...) end
end

-- A situation: drawn twice, the second time after Card Look was switched on and off (OnAndOff): the same both times. With
-- `must` said on it, one text or several (so it is what its name says, in the standard's words), and none of the old
-- phrases. Then with the old words: the same rows, and held against the reference's figures, once there are some (that
-- there are none fails in the last case, and only there).
local order, record, taken = {}, {}, {}
local switching = false
local function Situation(name, must, draw, state)
	T.case(name, function()
		local function Once(switch, words)
			switching, old, keep = switch, words == "old", false
			local d = NewDoc(state and state() or nil)
			draw(d)
			old = false
			return d.calls, d.shape
		end
		local today, shape = Once(false)
		T.ok(#today > 0, name .. ": something drawn")
		T.eq(table.concat(Once(true), "\n"), table.concat(today, "\n"), name .. ": drawn again after Card Look on and off, the same")
		for i, line in ipairs(today) do
			SAY(("TODAY  %s  %d  %s"):format(name, i, line))
			for _, phrase in ipairs(GONE) do
				T.ok(not line:find(phrase), name .. ": an old phrase, '" .. phrase .. "', in " .. line)
			end
		end
		for _, text in ipairs(type(must) == "table" and must or { must }) do
			T.ok(table.concat(today, "\n"):find(text, 1, true), name .. ": says " .. text)
		end
		local calls, before = Once(false, "old")
		for i, line in ipairs(calls) do
			calls[i] = line:gsub(AFTER[1], AFTER[2])
			SAY(("LOOK  %s  %d  %s"):format(name, i, calls[i]))
		end
		T.eq(#today, #calls, name .. ": as many calls as with the old words")
		for i = 1, math.max(#shape, #before) do
			T.eq(shape[i], before[i], name .. ": call " .. i .. " is the same row with other words")
		end
		T.eq(taken[name], nil, name .. ": one of that name")
		local a, b = Sums(calls)
		taken[name], order[#order + 1], record[name] = true, name, { #calls, a, b }
		if type(BASE) ~= "table" then return end
		local want = BASE[name]
		T.ok(type(want) == "table", name .. ": no figures in the reference, it says '" .. tostring(want) .. "'")
		T.eq(("%d calls, %.0f, %.0f"):format(#calls, a, b), ("%d calls, %.0f, %.0f"):format(want[1], want[2], want[3]), name .. ": as the reference draws it")
	end)
end

-- Doc.lua's helpers, with an icon of each item's own (a wrong or lost icon shows).
local function Helpers(ns)
	PG.Doc(ns)
	ns.Doc.ItemName = function(id) return "Item " .. id, "icon" .. id end
	ns.Doc.Hex = function(r) return "|cff" .. ("%06d"):format(r or 0) end
	ns.Doc.DiffColor = function(i) return i, i, i end
	ns.Gold = function(text) return "|cffffd100" .. tostring(text) .. "|r" end
end
local function Nothing() end

-- Card Look switched on and off once, in the world a situation is about to draw for the second time: what it leaves behind
-- is a difference from the first. set: the table that world's settings are read from. The Recipes window stays the one in
-- use, as with another a New Layout left on would draw nothing.
-- FAULT: SetCards(false) leaves newLayout on; or Before(false) before cardLookBefore is read; or a hold never released; or an older
-- page that reads cardMaterials or cardChance.
local switched = 0
local function OnAndOff(r, set)
	if not r.Preview then PG.Load(r, "WindowPreview.lua") end
	set.window = "recipes"
	local P, Set, layout = r.Preview, r.Set, set.newLayout == true
	if not (switching and P.SetCards) then return end
	r.Set = function(key, value)
		set[key] = value
		return true
	end
	P.SetCards(true)
	local on = P.Cards()
	P.SetCards(false)
	-- (Its two choices set as well, neither at its default: with Card Look off no page looks at them.)
	set.cardMaterials, set.cardChance = "wall", "blocks"
	r.Set = Set
	T.eq(on, "standard", "(Card Look was on)")
	T.eq(P.Cards(), nil, "Card Look off again")
	T.eq(P.On(), layout, "New Layout as it was before")
	switched = switched + 1
end

-- ---- the Queue tab------------------------------------------------------------------------------------------
local ns = NS
local THREAD, CLOTH, VIAL, GEM, TOOL = 2320, 2589, 3371, 7777, 5956
local SHIRT, FLASK = 990001, 990002
local MATS = { [SHIRT] = { { THREAD, 2 }, { CLOTH, 3 }, { VIAL, 1 } }, [FLASK] = { { VIAL, 2 }, { GEM, 1 } } }
local char, bank, can, tools, craftable
local book = { items = {} }
GAME.db.prices["Realm-A"] = book
Helpers(ns)
ns.Recipes = { [SHIRT] = { 197 }, [FLASK] = { 171 } }
ns.Calc.Materials = function(spell) return MATS[spell] or {} end
ns.Calc.Output = function() return nil end
ns.Calc.VendorStock = function(id) return id == VIAL and 5 or nil end
ns.Store.Char = function() return char end
ns.Store.Count = function(id)
	local bags, inBank = GAME.bags[id] or 0, bank[id] or 0
	return { bags = bags, bank = inBank, mail = 0, mine = bags + inBank, alts = id == GEM and { { name = "Mira", count = 3 } } or {},
		altTotal = id == GEM and 3 or 0 }
end
ns.Tips = { LineName = function(line) return line == 197 and "Tailoring" or "Alchemy" end }
ns.Craft = { Count = function() return craftable end, Making = Nothing, Will = function(_, n) return math.min(n, craftable) end, Make = Nothing }
ns.Can = { Gather = function(id) if can[id] then return { ok = true, how = "gather" } end end }
ns.Route = { ToolsToGet = function() return tools, { [TOOL] = 197 } end }
LoadPage(ns, "Pages.lua")
OldPages(ns)
PG.Load(ns, "Queue.lua")
local Prices = ns.Pages.Prices
ns.Pages.Prices = function(d) d:Line("(the price lines)") end

-- setup(Queue): laid over 10 shirts and 5 flasks. ctx.make: the window's (Craft Next's button).
local function QueueTab(name, must, setup, make)
	Situation("queue: " .. name, must, function(d)
		char = { prof = {}, known = {}, removed = {}, queue = {} }
		bank, can, tools, craftable = { [CLOTH] = 6 }, {}, {}, 0
		GAME.bags = { [CLOTH] = 4 }
		GAME.vendorPrice = { [THREAD] = 10, [VIAL] = 4, [TOOL] = 18 }
		GAME.settings.routeGather = false
		book.items = { [CLOTH] = { p = 30, t = GAME.clock, q = 50 }, [VIAL] = { p = 9, t = GAME.clock, q = 50 } }
		ns.Calc.Forget()
		ns.Character = nil
		ns.state.line, ns.state.linked, ns.state.skill = 197, false, 100
		ns.Queue.Add(SHIRT, 10)
		ns.Queue.Add(FLASK, 5)
		ns.Queue.SetView("all")
		if setup then setup(ns.Queue) end
		OnAndOff(ns, GAME.settings)
		ns.Pages.Queue(d, { redraw = Nothing, pick = Nothing, make = make })
	end)
end
-- (Each material's row by hand from the standard: the count, then what the owner reads. The bank's 6 and the bags' 4 are
-- 10 of the cloth's 30; the vendor has 5 vials, the rest of them is the Auction House's.)
local THREAD_ROW = "left=Item 2320; right=0 / 20; rightInk=WARN; sub=Buy From Vendor 20 · Total Vendor Price: 200c; "
local VIAL_ROW = "left=Item 3371; right=0 / 20; rightInk=WARN; sub=Buy From Vendor 5 · Buy On AH 15 · Total Vendor Price: 20c · Total AH Estimate: 135c; "
local GEM_ROW = "left=Item 7777; right=0 / 5; rightInk=WARN; sub=Buy 5 · No Price Yet · Mira Has 3 (Mail Them); "
QueueTab("all professions, vendor, Auction House, both, none", { "Known Purchase Estimate", "sub=Tailoring · Can Make 0; ", THREAD_ROW, VIAL_ROW,
	GEM_ROW, "left=Item 2589; right=10 / 30; rightInk=WARN; sub=In Bank 6 · Buy On AH 20 · Total AH Estimate: 600c; " })
QueueTab("one profession, held for others", { "left=Item 3371; right=10 / 10; rightInk=WARN; sub=10 Kept for Other Professions · "
	.. "Buy From Vendor 5 · Buy On AH 5 · Total Vendor Price: 20c · Total AH Estimate: 45c; " }, function(Q) GAME.bags[VIAL] = 10 Q.SetView(197) end)
QueueTab("another profession than the open one", "Also Queued", function(Q) Q.SetView(171) end)
QueueTab("someone else's profession open", "All Professions", function(Q) ns.state.linked = true Q.SetView("all") end)
QueueTab("Gather It Yourself", { "left=Item 2589 · Gather; right=10 / 30; rightInk=WARN; sub=In Bank 6 · Need 20 More; ", THREAD_ROW }, function() can[CLOTH] = true GAME.settings.routeGather = true end)
QueueTab("a material taken off the list", "left=Item 2589 · Auction House; right=10 / 30; rightInk=WARN; sub=In Bank 6 · 20 Removed From the List; ", function() ns.Shop.Remove("queue", CLOTH) end)
QueueTab("everything held", "In Bags", function() GAME.bags = { [THREAD] = 99, [CLOTH] = 99, [VIAL] = 99, [GEM] = 99 } end)
QueueTab("nothing priced", { "right=No Price Yet; ", "left=Item 2320; right=0 / 20; rightInk=WARN; sub=Buy 20 · No Price Yet; " }, function() GAME.vendorPrice = {} book.items = {} ns.Calc.Forget() end)
QueueTab("a tool to get", "Item 5956", function() tools = { [TOOL] = 1 } end)
QueueTab("an old price", "sub=In Bank 6 · Buy On AH 20 · Total AH Estimate: 600c · Stale (2 Days Old); ", function() book.items[CLOTH].t = GAME.clock - 2 * 86400 ns.Calc.Forget() end)
QueueTab("a route's entries", "Make 4 More", function(Q)
	Q.Add(SHIRT, 6, { route = { line = 197, from = 100, to = 110 } })
	Q.Add(SHIRT, 4, { route = { line = 197, from = 100, to = 110, more = true, till = 130 } })
end)
QueueTab("Craft Next, some to make", "Craft Next: ", function() craftable = 3 end, true)
QueueTab("Craft Next, short of materials", "Short of materials", nil, true)
QueueTab("an unlearned profession's entries", "Unlearned Professions", function()
	ns.Character = { Ready = function() return true end, Has = function(line) return line ~= 171 end }
end)
QueueTab("empty", "Nothing queued.", function() char.queue = {} end)
QueueTab("nothing for the profession on show", "Nothing queued for", function(Q) table.remove(char.queue, 1) Q.SetView(197) end)

-- The price lines under it.
local Real = ns.Prices
for _, o in ipairs({ { "ready", "sub=Last Scan 2 Days Ago; " }, { "scanning", "Reading" }, { "busy", "Busy" }, { "done", "from your scan" } }) do
	Situation("price lines: " .. o[1], o[2], function(d)
		OnAndOff(ns, GAME.settings)
		ns.Prices = { Mogul = function() return false end, ScanState = function() return o[1], o[1] == "busy" and "Busy" or nil end,
			LastScan = function() return GAME.clock - 7200 end, Scan = Nothing }
		Prices(d)
		ns.Prices = Real
	end)
end

-- ---- the Route tab on fixture plans --------------------------------------------------------------------------
local CHANCE = { [3839] = { yellow = 155, grey = 185, ups = 1 }, [8762] = { yellow = 170, grey = 200, ups = 1 } }
local function RouteWorld(plan, o)
	o = o or {}
	local r = { ok = true, state = { mode = "win", line = 197, skill = plan and plan.skill or 150, max = 300, linked = o.linked or false } }
	LoadGloweyLib(r)
	PG.Load(r, "Locales/Locales.lua")
	Helpers(r)
	local SET = { newLayout = o.preview == true, window = "recipes" }
	r.Get = function(key) return SET[key] end
	r.Set, r.Changed = Nothing, Nothing
	r.SpellName = function(id) return "Spell " .. id end
	r.Tips = { LineName = function(line) return line == 164 and "Blacksmithing" or "Tailoring" end }
	r.Calc = {
		Money = function(c) return r.Text.Money(c) end, Vendor = Nothing, ChanceFor = NS.Calc.ChanceFor,
		PriceInfo = function() return { price = 100, age = o.age or 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end,
	}
	r.Where = {
		Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = Nothing, KnownSet = function() return {} end, Faction = function(id) return "Faction " .. id end,
		StandingName = function(s) return "Standing " .. tostring(s) end,
	}
	r.Store = { Count = function() return { bags = 0 } end }
	r.Prices = { CanCheck = function() return o.ahOpen == true end, Checking = Nothing, Check = Nothing }
	r.CostItems, r.FocusNames = {}, { [7] = "Loom" }
	PG.Load(r, "RouteGuide.lua")
	local other = PG.Plan()
	other.line = 164
	local R = PG.Route(r, { [197] = plan, [164] = o.two and other or nil })
	R.Kept = function() return plan and { plan = plan, ctx = { guide = { recipes = CHANCE } } } or nil end
	PG.Load(r, "WindowPreview.lua")
	LoadPage(r, "RoutePage.lua")
	OnAndOff(r, SET)
	return r
end
-- Every flag of a plan bought on the Auction House.
local function AHPlan(o)
	local plan = PG.Plan(o)
	for i = 1, 2 do
		local st = plan.steps[i]
		st.perCraft.ah, st.all.ah, st.all.toBuyAH = true, true, true
	end
	plan.total.ah, plan.total.toBuyAH = true, true
	return plan
end
local function Passed()
	local plan = PG.Plan()
	plan.skill = 170
	return plan
end
local function Later()
	local plan = PG.Plan({ sure = true })
	local a, b = plan.steps[1], plan.steps[2]
	a.station, a.ups, a.keep, a.makeMore = 7, 9, { count = 6, spells = { 8762 } }, { crafts = 4, spells = { 8762 } }
	b.learn = { how = "vendor", item = 99001, fee = 700, npcs = { 3004 } }
	return plan
end
for _, o in ipairs({
	{ "plain", "Step 1 of 2", PG.Plan }, { "Auction House prices", "Total Purchase Estimate", AHPlan },
	{ "every point sure, kept, more, a loom, a pattern", { "Make 4 More", "sub=9 for Skill-Ups; " }, Later }, { "a step passed", "Step 2 of 2", Passed },
	{ "Gather It Yourself", "sub=3 per Craft · To Gather; ", function() return AHPlan({ gather = true }) end },
	{ "an unpriced material", "No Price: ", function() return PG.Plan({ unpriced = 999 }) end },
	{ "an old price", "Known", function() return PG.Plan({ old = 998 }) end },
	{ "limited stock", "Limited Stock", function() return PG.Plan({ limited = true }) end },
	{ "a cheaper route", "Cheaper Route Saves", function() return PG.Plan({ better = 1200 }) end },
	{ "the cap past the step", "Queue to Skill 225", function() return PG.Plan({ cap = 225 }) end },
}) do
	for _, preview in ipairs({ false, true }) do
		local on = preview and " (New Layout)" or ""
		Situation("route: " .. o[1] .. on, o[2], function(d)
			RouteWorld(o[3](), { preview = preview, ahOpen = true, two = true }).RoutePage.Draw(d, { redraw = Nothing }, 197)
		end)
	end
end
Situation("route: the Auction House shut, prices two days old", "2 Days Old", function(d)
	RouteWorld(AHPlan(), { age = 2 * 86400 + 5 }).RoutePage.Draw(d, { redraw = Nothing }, 197)
end)
-- (Step 2 alone goes past 165. Of its uncertain points, 171 to 189, the page lists the last eight one by one: 182 is the
-- first, (200 - 182) of 30. Those before it are one row, "Skill 171-181".)
Situation("route: a later step picked, its chances open (New Layout)", "Skill 182 · 60%", function(d)
	local r = RouteWorld(PG.Plan(), { preview = true })
	r.RoutePage.Pick(197, 8762, { redraw = Nothing }, 165)
	r.RoutePage.Draw(d, { redraw = Nothing }, 197)
end, function() return { fold = { ["ledger-chance"] = true } } end)
Situation("route: the card alone", "Total Training Cost", function(d)
	RouteWorld(PG.Plan()).RoutePage.Card(d, 197, { redraw = Nothing })
end)
Situation("route: no route", "No route for this profession.", function(d)
	RouteWorld(nil).RoutePage.Draw(d, { redraw = Nothing }, 197)
end)
Situation("route: linked recipes", "Linked recipes have no route.", function(d)
	RouteWorld(PG.Plan(), { linked = true }).RoutePage.Draw(d, { redraw = Nothing }, 197)
end)

-- ---- Profit and the recipe page, on the real prices (mocks_prices.lua) ---------------------------------------
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local SCALE, BELT, BOLT, NEW, NEWMAT = 6522, 6468, 2996, 7001, 7002
local MADE = {
	[2001] = { 165, { 1, 100, 120, 140 }, { CLOTH, 2 }, { BOLT, 1 } },
	[2002] = { 165, { 1, 130, 170, 200 }, { SCALE, 10 }, { BELT, 1 } },
	[2003] = { 165, { 1, 160, 170, 180 }, { NEWMAT, 1 }, { NEW, 1 } },
	[2004] = { 165, { 1, 160, 170, 180 }, { GEM, 1 }, { TOOL, 1 } },
}
-- o: prices (false: none), linked, noProfession, settings, work (false: the search not done yet)
local function Market(o)
	o = o or {}
	DaylightRecipesProfitDB = {}
	GAME.money = 10000000
	local w = PW.World({ recipes = MADE, known = { [2001] = true, [2002] = true, [2003] = true, [2004] = true }, settings = o.settings,
		state = { line = not o.noProfession and 165 or nil, name = "Leatherworking", skill = 150, max = 225, linked = o.linked or false },
		vendors = { [NEWMAT] = 100 } })
	local r = w.ns
	r.Plural = r.Plural or function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	r.SpellName = function(id) return "Spell " .. id end
	r.HasData = function() return true end
	r.Where.Required, r.Where.TrainerRows = Nothing, Nothing
	Helpers(r)
	LoadPage(r, "Pages.lua")
	OldPages(r)
	LoadPage(r, "RoutePage.lua")
	if o.prices ~= false then
		for _, p in ipairs({ { SCALE, 1019, 323 }, { BELT, 14000, 100 }, { CLOTH, 72, 500 }, { BOLT, 154, 200 }, { NEW, 500, 50 } }) do
			w.Days(p[1], p[1] == NEW and { p[2] } or { p[2], p[2], p[2], p[2] }, p[3])
			w.Own(p[1], p[2], 3600, p[3])
		end
	end
	local frames, plain = {}, CreateFrame
	CreateFrame = function(...)
		local f = plain(...)
		frames[#frames + 1] = f
		return f
	end
	local p = {}
	for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua" }) do PG.Load(p, "DaylightRecipesProfit/" .. file) end
	LoadPage(p, "DaylightRecipesProfit/Page.lua")
	local page = r.ExtraTabs.profit
	local ctx = { pick = Nothing, pickMissing = Nothing, redraw = Nothing }
	if o.work ~= false then
		page.draw(NewDoc(), ctx)
		for _ = 1, 2000 do
			local any = false
			for _, f in ipairs(frames) do
				local up = f:GetScript("OnUpdate")
				if up and f:IsShown() then any = true up(f, 0.016) end
			end
			if not any then break end
		end
		w.Updates()
	end
	CreateFrame = plain
	OnAndOff(r, w.settings)
	return r, function(d) page.draw(d, ctx) end
end
local function ProfitTab(name, must, o)
	Situation("profit: " .. name, must, function(d)
		local _, draw = Market(o)
		draw(d)
	end)
end
ProfitTab("best, plan and list", { "left=Total Crafting Estimate; ", "left=Profit If All Sell (Estimate); ", "sub=Profit per Craft (Estimate); ",
	"sub=Profit If All Sell (Estimate) · Total Crafting Estimate 10g 19s 0c; " })
ProfitTab("the search under way", "Working out what sells", { work = false })
ProfitTab("no plan clears the floors", { "No plan clears the floors.", "Profit If All Sell, Under " }, { settings = { useAH = true, profitPlan = 100000 } })
ProfitTab("linked", "Another player's recipes", { linked = true })
ProfitTab("no profession", "No recipe data for this profession.", { noProfession = true })
ProfitTab("no prices", "Needs Auction House prices", { prices = false, settings = { useAH = false } })

for _, o in ipairs({ { 2002, { "AH Estimate", "heading | Skill-Up", "Orange 1|r", "line | About 1.4 Crafts per Point | ", "sub=Estimate: 10s 19c Each; " },
	"from the Auction House" }, { 2001, "Item 2996", "under the floors" }, { 2003, { "Item 7002", "sub=Vendor Bob, 1s 0c Each; " }, "a vendor's material" },
	{ 2004, "right=No Price Yet; ", "a material with no price" } }) do
	Situation("recipe: " .. o[3], o[2], function(d)
		local r = Market({ work = false })
		r.state.recipe = o[1]
		r.Pages.Recipe(d)
	end)
end
Situation("recipe: beside Daylight UI's window", "Chance of Skill Up", function(d)
	local r = Market({ work = false })
	r.state.recipe = 2002
	r.Pages.Recipe(d, true)
end)
Situation("recipe: none picked", "Pick a recipe.", function(d) Market({ work = false }).Pages.Recipe(d) end)

-- ---- real routes and To Learn, on the real data (mocks_route.lua) --------------------------------------------
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local function RealWorld(o)
	local w = RW.World(o)
	local r = w.ns
	w.settings.routeGather = o.gatherData == true
	w.PriceAll(10)
	w.held[CLOTH] = 7
	r.Set, r.ItemNameOf = Nothing, Nothing
	r.NameLess = function(a, b) return tostring(a) < tostring(b) end
	r.Tips = { LineName = function(line) return RW.NAME[line] or "Profession" end }
	r.Calc.PriceInfo = Nothing
	Helpers(r)
	LoadPage(r, "Pages.lua")
	OldPages(r)
	LoadPage(r, "RoutePage.lua")
	w.plan = w.Route.Solve(o.line)
	assert(w.plan and w.plan.steps[1], "a route for " .. o.line)
	return r, w
end
do
	local r, w = RealWorld({ line = 197, skill = 40, max = 75, level = 60 })
	local step = w.plan.steps[1]
	-- (One world for all of these: switched before each draw.)
	local function RealRoute(name, must, draw)
		Situation(name, must, function(d)
			OnAndOff(r, w.settings)
			draw(d)
		end)
	end
	RealRoute("real route: Tailoring at 40", "Step 1 of ", function(d) r.RoutePage.Draw(d, { redraw = Nothing }, 197) end)
	RealRoute("real route: its detail column", { "Materials per Craft", "line | +7 More | " }, function(d) r.RoutePage.Detail(d) end)
	RealRoute("to learn: the first page", " Recipes Not Known | ", function(d) r.Pages.Missing(d, { filter = "", redraw = Nothing }) end)
	RealRoute("to learn: beside a detail column", " Recipes Not Known | ", function(d)
		r.Pages.Missing(d, { filter = "", redraw = Nothing, detail = Nothing, detailSpell = step.spell })
	end)
	RealRoute("to learn: a search that finds none", "No missing recipe matches.", function(d)
		r.Pages.Missing(d, { filter = "zzzz-nothing", redraw = Nothing })
	end)
	RealRoute("to learn: one recipe's sources", "row", function(d) r.Pages.MissingDetail(d, r.Where.Missing("")[1].spell) end)
	RealRoute("to learn: no such recipe", "Pick a recipe.", function(d) r.Pages.MissingDetail(d, -1) end)
end
do
	local r, w = RealWorld({ line = 171, skill = 1, max = 75, level = 60, gatherData = true, professions = { { 171, 1, 75 }, { 182, 300, 300 } } })
	Situation("real route: Alchemy at 1, Gather It Yourself", "1 per Craft · To Gather · Farm in ", function(d)
		OnAndOff(r, w.settings)
		r.RoutePage.Draw(d, { redraw = Nothing }, 171)
	end)
end

-- The old words are only swapped where today's are really used: a word here that its file no longer has would leave a change
-- of wording unread. FAULT: a text renamed in Pages.lua, RoutePage.lua or Profit's page without the standard.
T.case("the old words: each stands for one its file has today", function()
	for file, words in pairs(OLD) do
		local f = assert(io.open(ADDON_ROOT .. "/" .. file, "rb"))
		local src = f:read("*a")
		f:close()
		for today, before in pairs(words) do
			T.ok(src:find('"' .. today .. '"', 1, true) ~= nil, file .. " has the text '" .. today .. "'")
			T.ok(today ~= before, file .. ": '" .. today .. "' differs from the one before")
		end
	end
end)

-- ---- the reference -------------------------------------------------------------------------------------------
-- The file as it is to be, from this run (with the old words), whatever source it is on. It becomes the reference only from one DDS-15 has compared.
SAY("LOOKBASE  -- Printed by test_look_off.lua. Only `source` is filled in by hand: the digest of the source that run was on.")
SAY("LOOKBASE  return {")
SAY(('LOOKBASE  \tsource = "%s",'):format(TO_FILL))
for _, name in ipairs(order) do SAY(("LOOKBASE  \t[%q] = { %d, %.0f, %.0f },"):format(name, unpack(record[name]))) end
SAY("LOOKBASE  }")

T.case("the reference: there, naming its source, and for these situations, no more and no fewer", function()
	T.ok(made ~= nil, "Tools/tests/look_off_base.lua reads: " .. tostring(why))
	T.ok(type(BASE) == "table", "NO REFERENCE (look_off_base.lua says '" .. tostring(BASE) .. "'): make it from a source "
		.. "DDS-15 has compared with the base, out of this log's LOOKBASE lines")
	local source = tostring(BASE.source)
	T.ok(#source == 64 and source:find("^[0-9a-f]+$") ~= nil, "it names the digest of the source it was made on, not '" .. source .. "'")
	T.ok(source ~= NOT_THIS, "it doesn't name the base's digest: this test never ran on the base")
	local n = 0
	for name in pairs(BASE) do
		if name ~= "source" then
			n = n + 1
			T.ok(taken[name], "a situation of the base's not drawn here: " .. tostring(name))
		end
	end
	T.eq(n, #order, "every situation in it")
	T.ok(switched >= #order, "Card Look switched on and off in every situation (" .. switched .. " of " .. #order .. ")")
end)

return T.done()
