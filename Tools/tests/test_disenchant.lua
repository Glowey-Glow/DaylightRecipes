-- Disenchanting (Disenchant.lua): Enchanting's skill from disenchanting by the Disenchant spell's own
-- range (a sure point under 20, none from 60), which bag items count and what they give (the data's
-- item rows, else its rules by class, quality and item level), the best to disenchant first, the
-- Leveling Guide's Disenchant step and the Disenchant page drawn on a doc that keeps what was drawn,
-- and the secure stand-in (SecureOver.lua): the cast goes on the item's bag slot, never in a fight.
-- luacheck: globals ADDON_ROOT IsPlayerSpell C_Container GetItemInfo C_Item InCombatLockdown GameTooltip NUM_BAG_SLOTS C_SpellBook
-- luacheck: globals GetProfessions GetProfessionInfo
-- luacheck: read globals T UIParent ALL LoadGloweyLib
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

-- ---- the game ----------------------------------------------------------------------------------------
local G = { known = { [13262] = true }, bags = {}, info = {}, fight = false }
function IsPlayerSpell(id) return G.known[id] == true end
function InCombatLockdown() return G.fight end
NUM_BAG_SLOTS = 4
C_Container = {
	GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
	GetContainerItemInfo = function(bag, slot)
		local id = bag == 0 and G.bags[slot]
		if not id then return nil end
		return { itemID = id, hyperlink = "|Hitem:" .. id .. "|h", iconFileID = 1, isBound = G.bound and G.bound[slot] or false }
	end,
	GetContainerItemID = function(bag, slot) return bag == 0 and G.bags[slot] or nil end,
	GetContainerItemEquipmentSetInfo = function(bag, slot)
		local inSet = bag == 0 and G.sets and G.sets[slot] == true or false
		return inSet, inSet and "PvP" or ""
	end,
}
-- name, link, quality, item level, req, type, subtype, stack, equip slot, icon, sell, class
function GetItemInfo(id)
	local i = G.info[id]
	if not i then return nil end
	return "Item" .. id, nil, i.q, i.lvl, 1, "", "", 1, i.equip or "INVTYPE_CHEST", 1, i.sell, i.class or 4
end
C_Item = nil
GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end, IsOwned = function() return false end,
	SetText = function() end, AddLine = function() end }

local ns = { ok = true, state = {} }
local S = ns.state
LoadGloweyLib(ns)
load("Locales/Locales.lua", ns)
load("DaylightRecipes_Data/Data/Disenchant.lua", ns)
local SETTINGS = {}
ns.Get = function(key)
	if SETTINGS[key] ~= nil then return SETTINGS[key] end
	return key == "useAH" or nil
end
ns.Faction = function() return "A" end
ns.Changed, ns.ChangedSoon, ns.Print = function() end, function() end, function() end
local CHAR = {}
ns.Store = { version = 0, Char = function() return CHAR end, Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end }
local AH = {}
ns.Prices = { Mogul = function() return false end, Has = function() return true end, Get = function(id) return AH[id] end }
load("Floors.lua", ns)
load("Calc.lua", ns)
local Calc = ns.Calc
Calc.Talents = function() return 0, 0, {} end
Calc.Money = function(c) return math.floor(c) .. "c" end
ns.Doc = { Color = function() return 1, 1, 1 end, Hex = function() return "" end, Pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
	ItemName = function(id) return "Item" .. id, 1 end, ItemTip = function() return function() end end }
load("SecureOver.lua", ns)
load("Disenchant.lua", ns)
local DE, SO = ns.Disenchant, ns.SecureOver

local function NewDoc()
	local d = { rows = {}, lines = {}, buttons = {}, state = {}, waiting = {} }
	function d:Heading(t) self.lines[#self.lines + 1] = t end
	function d:Line(t) self.lines[#self.lines + 1] = t end
	function d:Row(o) self.rows[#self.rows + 1] = o end
	function d:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	function d.Gap() end
	return d
end
local function Has(list, text)
	for _, l in ipairs(list) do if type(l) == "string" and l:find(text, 1, true) then return true end end
	return false
end
local function Reset()
	DE.Forget()
	Calc.Forget()
	G.fight = false
end

T.case("Enchanting's points from disenchanting: the spell's own range, 20 to 60", function()
	T.eq(DE.Chance(1), 1, "a sure point under 20")
	T.eq(DE.Chance(19), 1, "19: sure")
	T.eq(DE.Chance(20), 1, "20: yellow, still sure")
	T.eq(DE.Chance(40), 0.5, "40: half")
	T.eq(DE.Chance(60), 0, "60: none")
end)

T.case("Disenchant known: the client's C_SpellBook.IsSpellKnown, IsPlayerSpell only a fallback", function()
	-- (IsPlayerSpell is Blizzard_DeprecatedSpellBook's, there only with loadDeprecationFallbacks on.)
	local keep = IsPlayerSpell
	IsPlayerSpell = nil
	local asked
	C_SpellBook = { IsSpellKnown = function(id, bank) asked = { id, bank } return id == 13262 end }
	T.eq(DE.Known(), true, "known through C_SpellBook with the deprecated wrapper absent")
	T.eq(asked and asked[1], 13262, "asked for Disenchant (SpellName 13262)")
	T.eq(asked and asked[2], 0, "in the player's spell bank (Enum.SpellBookSpellBank.Player = 0)")
	C_SpellBook = { IsSpellKnown = function() return false end }
	T.eq(DE.Known(), false, "not known")
	C_SpellBook = nil
	IsPlayerSpell = keep
	T.eq(DE.Known(), true, "no C_SpellBook: the wrapper")
end)

T.case("item level bands: the client's ItemDisenchantLoot (5-99; purple from 40-45)", function()
	Reset()
	local R = Calc.DisenchantRule
	T.ok(R(2, 10, "INVTYPE_CHEST", 4) ~= nil, "green armor of item level 10: its band 5-15 has rules")
	T.eq(R(3, 1, "INVTYPE_TRINKET", 4), nil, "item level 1 (an Insignia, ItemSparse 18834): no loot row under 5")
	T.eq(R(3, 4, "INVTYPE_CHEST", 4), nil, "item level 4: still none")
	T.eq(R(4, 100, "INVTYPE_CHEST", 4), nil, "item level 100: no loot row over 99")
	T.ok(R(4, 99, "INVTYPE_CHEST", 4) ~= nil, "item level 99, purple: the 61-99 band")
end)

T.case("which bag items count, and what they give", function()
	Reset()
	-- 2300: in the data's own rows (profile 1); 900001: a green armor piece of item level 10 the data
	-- names no row for (its rules: profile 4); 900002: white; 900003: a green shirt; 900004: a blue
	-- weapon of item level 28 (the data's rules have one at 30, in the same band, 26-30); 900005:
	-- green, info not come yet; 900006: a blue weapon of item level 23 (no rule in its band).
	G.bags = { 2300, 900001, 900002, 900003, 900004, 900005, 900006 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 },
		[900002] = { q = 1, lvl = 10, sell = 5 }, [900003] = { q = 2, lvl = 10, equip = "INVTYPE_BODY" },
		[900004] = { q = 3, lvl = 28, class = 2, sell = 300 }, [900006] = { q = 3, lvl = 23, class = 2 } }
	local list = DE.Bag()
	local ids = {}
	for _, e in ipairs(list) do ids[e.itemID] = e end
	T.ok(ids[2300] ~= nil, "an item the data names")
	T.ok(ids[900001] ~= nil, "a green the data has no row for: its rules")
	T.ok(ids[900004] ~= nil, "a blue weapon: the rule in its band")
	T.ok(ids[900006] == nil, "one whose band the rules have nothing for: not guessed")
	T.ok(ids[900002] == nil, "white: never")
	T.ok(ids[900003] == nil, "a shirt: never")
	T.ok(ids[900005] == nil, "no item info yet: not until it comes")
	T.eq(#list, 3, "three items")
	local de = Calc.Disenchant(900001)
	local rule
	for _, r in pairs(ns.DisenchantRules) do if r[1] == 4 and r[3] == 2 and r[4] <= 10 and r[5] >= 10 then rule = r end end
	T.ok(rule ~= nil, "(the data has a rule for green armor of item level 10)")
	T.eq(#de.mats, #ns.DisenchantProfiles[rule[6]], "its rule's profile")
end)

T.case("gear in one of your equipment sets is never offered", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	G.sets = { [1] = true }
	local list = DE.Bag()
	T.eq(#list, 1, "one left")
	T.eq(list[1].itemID, 900001, "the one in no set")
	G.sets = nil
	DE.Forget()
	T.eq(#DE.Bag(), 2, "out of the set: offered again")
end)

T.case("best first: what disenchanting gets over selling it", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	-- Its materials' prices: every one at 100c, so both disenchant into something worth more than 20c.
	for _, p in pairs(ns.DisenchantProfiles) do for _, m in ipairs(p) do AH[m[1]] = 100 end end
	AH[2300] = 100000   -- 2300 itself sells for 1000s on the Auction House
	local list = DE.Bag()
	T.eq(list[1].itemID, 900001, "the one that's worth more disenchanted comes first")
	T.eq(list[2].best, "Auction House", "the other is worth more sold")
	T.eq(list[1].best, "Disenchant", "and the first disenchanted")
	T.eq(list[2].ah, 95000, "the Auction House's value is after its 5% cut")
	G.bound = { [1] = true }
	DE.Forget()
	list = DE.Bag()
	local e
	for _, x in ipairs(list) do if x.itemID == 2300 then e = x end end
	T.ok(e.bound and e.ah == nil, "bound: no Auction House")
	G.bound = nil
	AH = {}
	ns.Prices.Get = function(id) return AH[id] end
end)

T.case("the Disenchant button: a secure cast on the item's own bag slot, never in a fight", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	S.line, S.skill, S.max, S.linked = 333, 10, 75, false
	local button = DE.Button(DE.Bag()[1])
	local attrs = button.secure()
	T.eq(attrs.type, "spell", "a secure spell")
	T.eq(attrs.spell, 13262, "Disenchant")
	T.eq(attrs["target-bag"], 0, "on its bag")
	T.ok(attrs["target-slot"] == 1 or attrs["target-slot"] == 2, "and its slot")
	-- In a fight: the button is off and carries nothing.
	G.bags = { 2300 }
	DE.Forget()
	G.fight = true
	button = DE.Button(DE.Bag()[1])
	T.eq(button.off, true, "off in a fight")
	T.eq(button.secure(), nil, "and no secure action")
	G.fight = false
	-- The slot holds something else by the time it's pressed: nothing is cast on it.
	button = DE.Button(DE.Bag()[1])
	G.bags = { 900001 }
	T.eq(button.secure(), nil, "another item in the slot now: no cast")
end)

T.case("the Disenchant page: a row an item, a pick, what it gives", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	S.line, S.skill = 197, 0
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Enchanting", 1, 30, 75, 0, 0, 333 end
	local d = NewDoc()
	local drawn = 0
	DE.Page(d, { redraw = function() drawn = drawn + 1 end })
	T.ok(Has(d.lines, "until skill |cffffd10060|r (75% now)"), "Enchanting 30: a point three times in four")
	T.eq(#d.buttons, 2, "Disenchant and Ignore")
	T.eq(d.buttons[2].text, "Ignore", "Ignore beside it")
	local items = {}
	for _, r in ipairs(d.rows) do if r.onClick then items[#items + 1] = r end end
	T.eq(#items, 2, "a row each")
	T.eq(items[1].marked, true, "the first picked")
	items[2].onClick()
	T.eq(drawn, 1, "a click draws it again")
	local d2 = NewDoc()
	d2.state = d.state
	DE.Page(d2, {})
	local marked
	for _, r in ipairs(d2.rows) do if r.marked then marked = r end end
	T.eq(marked.left, items[2].left, "the one clicked is the one picked")
	local slot = d2.buttons[1].secure()["target-slot"]
	T.eq(G.bags[slot], items[2].left == "Item2300" and 2300 or 900001, "its button disenchants that one")
	T.ok(Has(d2.lines, "Disenchants Into"), "what it gives")
	G.known[13262] = nil
	local d3 = NewDoc()
	DE.Page(d3, {})
	T.ok(Has(d3.lines, "Disenchant not known"), "without the spell: said")
	G.known[13262] = true
	G.bags = {}
	DE.Forget()
	local d4 = NewDoc()
	DE.Page(d4, {})
	T.ok(Has(d4.lines, "Nothing in bags"), "nothing to disenchant: said")
end)

T.case("Sell Instead, Disenchant Anyway, and the ignore list", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	for _, p in pairs(ns.DisenchantProfiles) do for _, m in ipairs(p) do AH[m[1]] = 100 end end
	AH[2300] = 100000   -- 2300 sells for far more than it disenchants into
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Enchanting", 1, 100, 150, 0, 0, 333 end
	S.line = 197
	-- 2300 picked: worth more sold.
	local d = NewDoc()
	local state = d.state
	local redraws = 0
	local ctx = { redraw = function() redraws = redraws + 1 end }
	DE.Page(d, ctx)
	local row2300
	for _, r in ipairs(d.rows) do if r.left == "Item2300" then row2300 = r end end
	row2300.onClick()
	d = NewDoc()
	d.state = state
	DE.Page(d, ctx)
	T.eq(d.buttons[1].text, "Disenchant Anyway", "worth more sold: the button says Disenchant Anyway")
	T.ok(Has(d.lines, "Sell Instead: worth more on the Auction House."), "and the page says Sell Instead")
	-- The other one picked: worth more disenchanted, the plain button and no warning.
	for _, r in ipairs(d.rows) do if r.left == "Item900001" then r.onClick() end end
	d = NewDoc()
	d.state = state
	DE.Page(d, ctx)
	T.eq(d.buttons[1].text, "Disenchant Item900001", "worth more disenchanted: Disenchant")
	T.ok(not Has(d.lines, "Sell Instead"), "no Sell Instead")
	-- Ignore it: off the list, saved for this character, counted at the end.
	d.buttons[2].onClick()
	T.eq(CHAR.deIgnore and CHAR.deIgnore[900001], true, "saved for this character, by item")
	d = NewDoc()
	d.state = state
	DE.Page(d, ctx)
	local names, count = {}, nil
	for _, r in ipairs(d.rows) do
		names[r.left] = r
		if r.left == "1 Ignored" then count = r end
	end
	T.eq(names.Item900001, nil, "ignored: not on the list")
	T.ok(count ~= nil and count.right == "Show", "'1 Ignored' with Show at the list's end")
	count.onClick()
	d = NewDoc()
	d.state = state
	DE.Page(d, ctx)
	local back
	for _, r in ipairs(d.rows) do if r.left == "Item900001" then back = r end end
	T.ok(back and back.dim and back.sub == "Click to put it back.", "shown dimmed, with how to put it back")
	back.onClick()
	T.eq(CHAR.deIgnore[900001], nil, "put back")
	T.eq(#DE.Bag(), 2, "and on the list again")
	AH = {}
	ns.Prices.Get = function(id) return AH[id] end
	GetProfessions, GetProfessionInfo = nil, nil
end)

-- R3-D2-4 / D2-DE: each row's verdict (Disenchant / Auction House / Vendor) weighs Auction House
-- numbers: the item's own sale and what it disenchants into. Too few Price Days behind them: the row
-- says so plainly (owner decision D2), as the picked item's Sell Instead does.
T.case("D2: a row's verdict with too few Price Days behind it says so", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	for _, p in pairs(ns.DisenchantProfiles) do for _, m in ipairs(p) do AH[m[1]] = 100 end end
	AH[2300] = 100000
	S.line = 197
	local function Draw()
		DE.Forget()
		Calc.Forget()
		local d = NewDoc()
		d.state = { dePick = "0:1", deItem = 2300 }
		DE.Page(d, { redraw = function() end })
		local rows = {}
		for _, r in ipairs(d.rows) do rows[r.left] = r end
		return rows, d
	end
	-- No history at all.
	local rows, d = Draw()
	T.ok(rows.Item900001 and rows.Item900001.sub:find("No Price History", 1, true) ~= nil,
		"Disenchant verdict, materials with no history: said on its line (" .. tostring(rows.Item900001 and rows.Item900001.sub) .. ")")
	T.ok(rows.Item2300 and rows.Item2300.sub:find("No Price History", 1, true) ~= nil, "Auction House verdict: said too")
	T.ok(Has(d.lines, "No Price History"), "the picked item's Sell Instead says it")
	-- Three days for everything (Price Days 3): no note.
	local today = math.floor((_G.GetServerTime and _G.GetServerTime() or time()) / 86400)
	ns.Prices.History = function(id)
		if not AH[id] then return nil end
		return { { day = today - 2, low = AH[id] }, { day = today - 1, low = AH[id] }, { day = today, low = AH[id] } }
	end
	rows, d = Draw()
	T.ok(rows.Item900001 and not rows.Item900001.sub:find("Price", 1, true), "3 of 3 days: no note (" .. tostring(rows.Item900001 and rows.Item900001.sub) .. ")")
	T.ok(not Has(d.lines, "No Price History") and not Has(d.lines, "Price Days"), "nor under Sell Instead")
	-- Only the item's own sale short (1 day): the Auction House verdict says 1 of 14.
	local full = ns.Prices.History
	ns.Prices.History = function(id)
		if id == 2300 then return { { day = today, low = AH[id] } } end
		return full(id)
	end
	rows = Draw()
	T.ok(rows.Item2300.sub:find("Price Days: 1 of 14", 1, true) ~= nil, "its own days: " .. rows.Item2300.sub)
	T.ok(not rows.Item900001.sub:find("Price", 1, true), "the other row: no note")
	ns.Prices.History = nil
	AH = {}
	ns.Prices.Get = function(id) return AH[id] end
end)

T.case("5.2.0: gear made for Enchanting's dust leads, never Sell Instead", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	for _, p in pairs(ns.DisenchantProfiles) do for _, m in ipairs(p) do AH[m[1]] = 100 end end
	AH[2300] = 100000   -- worth far more sold
	ns.RouteExtras = { MadeForDust = function() return { [2300] = true } end }
	local list = DE.Bag()
	T.eq(list[1].itemID, 2300, "made for Enchanting: first")
	T.eq(list[1].dust, true, "marked")
	T.eq(list[1].sell, nil, "never Sell Instead")
	local d = NewDoc()
	DE.Page(d, {})
	T.eq(d.buttons[1].text, "Disenchant Item2300", "the plain Disenchant button")
	T.ok(not Has(d.lines, "Sell Instead"), "no Sell Instead")
	local row
	for _, r in ipairs(d.rows) do if r.left == "Item2300" then row = r end end
	T.ok(row and row.sub:find("Made for Enchanting", 1, true) and row.right == "Disenchant", "its row says why")
	ns.RouteExtras = nil
	AH = {}
	ns.Prices.Get = function(id) return AH[id] end
end)

T.case("the secure stand-in: placed over its button out of a fight, with its action", function()
	local b = CreateFrame("Button", nil, UIParent)
	b.w, b.h = 120, 24
	b.shown = true
	SO.Arm(b, function() return { type = "spell", spell = 13262, ["target-bag"] = 0, ["target-slot"] = 3 } end)
	T.ok(type(b.padSecure) == "function", "the controller's A reads it")
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), true, "the mouse on it: the secure button is over it")
	local s = rawget(_G, "DaylightRecipesSecureAction") or (function()
		for _, o in ipairs(ALL) do if o.name == "DaylightRecipesSecureAction" then return o end end
	end)()
	T.ok(s ~= nil, "(the secure button)")
	-- (A child of the button it covers while over it, as Blizzard's windows hold theirs: 2026-12-10.)
	T.eq(s.parent, b, "the covered button's child while over it")
	SO.Hide()
	-- (2026-12-10 freeze: never re-parented inside a hide; a frame later, SecureOver.lua Park.)
	T.eq(s.shown, false, "put away: hidden at once")
	T.eq(s.parent, b, "still the button's child in the same moment (never moved inside a hide)")
	T.run(0.01)
	T.eq(s.parent, UIParent, "a frame later: UIParent's child again")
	T.eq(SO.Over(b), false, "the mouse gone: away")
	G.fight = true
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "in a fight: never placed")
	G.fight = false
	SO.Arm(b, nil)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "a button drawn for something else: no secure action")
end)

-- Owner decision 2026-12-15: "use the most up to date price comparison unless its vendor price is
-- the best". The Disenchant page prices what an item gives, and the item's own sale, at the latest
-- price seen (an age known, at most 3 days old), not the 14-day median; the row's word is the best
-- of Disenchant, Vendor and Auction House. Everything else stays at Price Basis.
do
	local today = math.floor((_G.GetServerTime and _G.GetServerTime() or time()) / 86400)
	local MEDIAN, LATEST, AGE = {}, {}, {}
	local keepPrices = ns.Prices
	local function Setup(median, latest, age, sell)
		Reset()
		G.bags = { 900001 }
		G.info = { [900001] = { q = 2, lvl = 10, sell = sell } }
		MEDIAN, LATEST, AGE = {}, {}, {}
		for _, p in pairs(ns.DisenchantProfiles) do
			for _, m in ipairs(p) do MEDIAN[m[1]], LATEST[m[1]], AGE[m[1]] = median, latest, age end
		end
		-- (Prices.Get / Age: the later of Daylight UI's and Recipes' own sighting, and how old it is;
		-- History: 14 days of daily lows at the median.)
		ns.Prices = { Mogul = function() return false end, Has = function() return true end,
			Get = function(id) return LATEST[id] end, Age = function(id) return LATEST[id] and AGE[id] or nil end,
			Source = function() return "dui" end,
			History = function(id)
				if not MEDIAN[id] then return nil end
				local h = {}
				for d = today - 13, today do h[#h + 1] = { day = d, low = MEDIAN[id] } end
				return h
			end }
		return DE.Bag()[1]
	end
	local function Expected(unit)
		local total = 0
		for _, m in ipairs(Calc.Disenchant(900001).mats) do total = total + m.each * unit * (1 - Calc.Cut()) end
		return math.floor(total + 0.5)
	end
	local function Row()
		local d = NewDoc()
		DE.Page(d, {})
		for _, r in ipairs(d.rows) do if r.left == "Item900001" then return r, d end end
	end

	T.case("2026-12-15: a fresh price beats a stale median on the Disenchant page", function()
		local e = Setup(100, 300, 3600, 1)
		T.ok(e ~= nil, "(listed)")
		T.eq(e.deValue, Expected(300), "the value is at the latest price (300), not the 14-day median (100)")
		T.eq(e.de.mats[1].latest, true, "each material says its latest price is the one used")
		T.eq(e.note, nil, "a latest price rests on no history: no Price Days note")
		T.ok(math.floor(Calc.Disenchant(900001).value + 0.5) == Expected(100), "every other page still at Price Basis (the median)")
	end)

	T.case("2026-12-15: vendor pays more than disenchanting at the latest prices: Vendor is the best", function()
		-- Median 1000 each (old: Disenchant far ahead), latest 1 each: the vendor's 200 wins.
		local e = Setup(1000, 1, 600, 200)
		T.eq(e.best, "Vendor", "best: Vendor")
		T.eq(e.sell, true, "Sell Instead")
		local row, d = Row()
		T.eq(row.right, "Vendor", "the row's word: Vendor")
		T.ok(row.sub:find("Vendor: 200c", 1, true) ~= nil, "its vendor price on the row: " .. row.sub)
		T.ok(Has(d.lines, "Sell Instead: worth more at a vendor."), "the page says Sell Instead at a vendor")
		T.eq(d.buttons[1].text, "Disenchant Anyway", "the button: Disenchant Anyway")
	end)

	T.case("2026-12-15: disenchanting pays more than the vendor at the latest prices: Disenchant is the best", function()
		-- Median 1 each (old: Vendor), latest 1000 each.
		local e = Setup(1, 1000, 600, 200)
		T.eq(e.best, "Disenchant", "best: Disenchant")
		T.eq(e.sell, nil, "no Sell Instead")
		local row = Row()
		T.eq(row.right, "Disenchant", "the row's word: Disenchant")
		T.ok(row.sub:find("Disenchant Estimate: " .. Expected(1000) .. "c", 1, true) ~= nil, "Disenchant Estimate: X at the latest prices: " .. row.sub)
	end)

	T.case("2026-12-15: no latest price: as before (Price Basis, or no price)", function()
		-- Seen 4 days ago: past usable, so not the latest; Price Basis decides as before (Calc.SaleUnit
		-- needs a usable price now, Calc.AH, so here: none).
		local e = Setup(100, 300, 4 * 86400, 1)
		T.eq(e.deValue, math.floor(Calc.Disenchant(900001).value + 0.5), "older than 3 days: as before (Calc.Disenchant)")
		T.eq(e.de.mats[1].latest, nil, "not marked latest")
		-- A price with no age (TSM, DaylightMogul): never the latest; Price Basis as before.
		e = Setup(100, 300, nil, 1)
		T.eq(e.deValue, Expected(100), "no age known: the median, as before")
		-- No price at all: no disenchant value, the vendor as before, never Sell Instead on a guess.
		e = Setup(nil, nil, nil, 50)
		T.eq(e.de.complete, false, "no price for what it gives")
		T.eq(e.best, "Vendor", "the vendor's price the only one")
		T.eq(e.sell, nil, "no Sell Instead on a part value")
		local row = Row()
		T.ok(row.sub:find("Disenchant: No Price Yet for Some of What It Gives", 1, true) ~= nil, "says No Price Yet: " .. row.sub)
	end)

	T.case("2026-12-15: the latest price is the most recent across sources (picked addon vs Daylight UI)", function()
		Setup(100, 300, 2 * 3600, 1)
		-- The picked addon's lowest buyout, seen 1 hour ago: newer than Daylight UI's 2 hours.
		ns.Sources = { External = function() return { id = "auctionator" } end,
			Get = function(id, low) if low and LATEST[id] then return 250, 3600 end end }
		Calc.Forget()
		local copper, age, src = Calc.Latest(10940)
		T.eq(copper, 250, "the picked addon's newer price")
		T.eq(src, "auctionator", "from it")
		T.ok(age and age >= 3600 and age < 3700, "its age")
		ns.Sources.Get = function(id, low) if low and LATEST[id] then return 250, 5 * 3600 end end
		Calc.Forget()
		copper, age, src = Calc.Latest(10940)
		T.eq(copper, 300, "Daylight UI's when it is the newer")
		T.ok(age and age >= 2 * 3600 and age < 2 * 3600 + 100, "its age")
		T.eq(src, "dui", "from it")
		ns.Sources = nil
	end)

	ns.Prices = keepPrices
	Reset()
end


-- Routes research B16 (2026-12-16): GetProfessions answers its 7 slots with nil holes (Forever's
-- Camelot professions frame, Blizzard_ProfessionsFrame.lua:4); ipairs stopped at the first, so a
-- character without a first primary had no Enchanting skill here.
T.case("DE.Skill reads Enchanting from the second primary slot behind an empty first", function()
	GetProfessions = function() return nil, 42, nil, nil, 45, nil, nil end
	GetProfessionInfo = function(i)
		if i == 42 then return "Enchanting", "icon", 120, 150, 2, 0, 333 end
		if i == 45 then return "Cooking", "icon", 10, 75, 2, 0, 185 end
	end
	S.line = nil
	local skill, cap = DE.Skill()
	GetProfessions, GetProfessionInfo = nil, nil
	T.eq(skill, 120, "Enchanting's skill")
	T.eq(cap, 150, "its cap")
end)

return T.done()
