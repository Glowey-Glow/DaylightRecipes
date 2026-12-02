-- Disenchanting (Disenchant.lua): Enchanting's skill from disenchanting by the Disenchant spell's own
-- range (a sure point under 20, none from 60), which bag items count and what they give (the data's
-- item rows, else its rules by class, quality and item level), the best to disenchant first, the
-- Leveling Guide's Disenchant step and the Disenchant page drawn on a doc that keeps what was drawn,
-- and the secure stand-in (SecureOver.lua): the cast goes on the item's bag slot, never in a fight.
-- luacheck: globals ADDON_ROOT IsPlayerSpell C_Container GetItemInfo C_Item InCombatLockdown GameTooltip NUM_BAG_SLOTS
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
ns.Store = { version = 0, Count = function() return { mine = 0, bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0 } end }
local AH = {}
ns.Prices = { Mogul = function() return false end, Has = function() return true end, Get = function(id) return AH[id] end }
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
	local p, used = DE.Points(1, 5)
	T.eq(used, 5, "five items at 1: all give points")
	T.eq(p, 5, "five points")
	p, used = DE.Points(51, 30)
	T.ok(used >= 1 and p < 1.5, "at 51 a few still count")
	T.eq(select(2, DE.Points(53, 30)), 0, "from 52 a point comes under one time in five: none counted")
	local _, capped = DE.Points(1, 200, 75)
	T.ok(capped < 200, "toward 60 nothing more is counted")
	local _, rank = DE.Points(48, 30, 50)
	T.ok(rank > 0, "under a cap of 50")
	T.eq(select(2, DE.Points(50, 30, 50)), 0, "at the cap: none")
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

T.case("the Leveling Guide's Disenchant step: Enchanting under 60 with gear in the bags", function()
	Reset()
	G.bags = { 2300, 900001 }
	G.info = { [2300] = { q = 2, lvl = 12, sell = 50 }, [900001] = { q = 2, lvl = 10, sell = 20 } }
	S.line, S.skill, S.max, S.linked = 333, 10, 75, false
	local d = NewDoc()
	local opened = 0
	T.eq(DE.StepCard(d, { page = function() opened = opened + 1 end }), true, "drawn")
	T.ok(Has(d.lines, "Skill 10 to 12"), "its heading: from your skill, the points it gives")
	T.eq(d.rows[1].left, "Disenchant 2 Items", "how many")
	T.eq(d.rows[1].right, "about 2 points", "and about how many points")
	T.eq(DE.RouteFrom(), 12, "the Leveling Guide's route goes on from 12, after the step's two points")
	T.eq(#d.buttons, 2, "Disenchant and the page")
	local attrs = d.buttons[1].secure()
	T.eq(attrs.type, "spell", "a secure spell")
	T.eq(attrs.spell, 13262, "Disenchant")
	T.eq(attrs["target-bag"], 0, "on its bag")
	T.ok(attrs["target-slot"] == 1 or attrs["target-slot"] == 2, "and its slot")
	d.buttons[2].onClick()
	T.eq(opened, 1, "the page opens")
	-- Not drawn: at 60, another profession, Disenchant unknown, nothing to disenchant, the option off.
	S.skill = 60
	T.eq(DE.StepCard(NewDoc(), {}), false, "60: no more points")
	T.eq(DE.RouteFrom(), 60, "no step: the route from your skill")
	S.skill, S.line = 10, 197
	T.eq(DE.StepCard(NewDoc(), {}), false, "Tailoring: no")
	S.line = 333
	SETTINGS.deskillStep = false
	T.eq(DE.StepCard(NewDoc(), {}), false, "the option off")
	SETTINGS.deskillStep = nil
	G.known[13262] = nil
	T.eq(DE.StepCard(NewDoc(), {}), false, "Disenchant unknown")
	G.known[13262] = true
	G.bags = {}
	DE.Forget()
	T.eq(DE.StepCard(NewDoc(), {}), false, "empty bags")
	-- In a fight: the button is off and carries nothing.
	G.bags = { 2300 }
	DE.Forget()
	G.fight = true
	d = NewDoc()
	DE.StepCard(d, {})
	T.eq(d.buttons[1].off, true, "off in a fight")
	T.eq(d.buttons[1].secure(), nil, "and no secure action")
	G.fight = false
	-- The slot holds something else by the time it's pressed: nothing is cast on it.
	d = NewDoc()
	DE.StepCard(d, {})
	G.bags = { 900001 }
	T.eq(d.buttons[1].secure(), nil, "another item in the slot now: no cast")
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
	T.eq(#d.buttons, 1, "one Disenchant button")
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
	T.eq(s.parent, UIParent, "UIParent's child")
	SO.Hide()
	T.eq(SO.Over(b), false, "the mouse gone: away")
	G.fight = true
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "in a fight: never placed")
	G.fight = false
	SO.Arm(b, nil)
	b.scripts.OnEnter(b)
	T.eq(SO.Over(b), false, "a button drawn for something else: no secure action")
end)

return T.done()
