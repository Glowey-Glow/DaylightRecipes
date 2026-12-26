-- Enchant Next and the gear you wear (Craft.lua): the enchant picker lists worn gear the enchant fits
-- as well as what you carry (the game's GetEnchantItems first, then the slots the enchant's own name
-- says), the Enchant Next key puts the guide's current enchant on the item in the slot (or goes on
-- with a run waiting on Next), and Auto-replace answers the game's "replace the enchant?" only for a
-- run of ours with it on, and on worn gear only once the enchant there is one of ours.
-- luacheck: globals ADDON_ROOT C_TradeSkillUI C_Item ItemLocation GetBindingKey GetBindingText StaticPopup_Hide
-- luacheck: globals CreateFrame DaylightRecipesDB
-- luacheck: read globals T Fire GAME _G LoadGloweyLib
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

-- ---- the game ----------------------------------------------------------------------------------------
local BRACER, WEAPON, TWO_HAND = 7418, 7786, 7793      -- Enchant Bracer - Inferior Stamina (SpellName 7418 on Forever), Weapon - Minor Beastslayer, 2H Weapon - Lesser Intellect
local OFF_HAND, INQUISITOR = 1219577, 1232172          -- Enchant Off-Hand - Superior Intellect, 2H Weapon - Grand Inquisitor
local G = { bagItems = { "bag-guid-1" }, worn = {}, casts = {}, can = 5, replaced = 0 }
local function Loc(kind, where)
	return { kind = kind, where = where, IsEquipmentSlot = function() return kind == "equip" end }
end
-- Worn gear: slot -> { guid, itemID, equip }
ItemLocation = { CreateFromEquipmentSlot = function(_, slot) return Loc("equip", slot) end }
C_Item = {
	GetItemLocation = function(guid)
		for slot, w in pairs(G.worn) do if w.guid == guid then return Loc("equip", slot) end end
		return Loc("bag", guid)
	end,
	DoesItemExist = function(loc) return loc.kind ~= "equip" or G.worn[loc.where] ~= nil end,
	GetItemGUID = function(loc) return loc.kind == "equip" and G.worn[loc.where].guid or loc.where end,
	GetItemID = function(loc) return loc.kind == "equip" and G.worn[loc.where].id or 1 end,
	GetItemInfo = function(id)
		for _, w in pairs(G.worn) do
			if w.id == id then return "Worn" .. id, nil, 2, 20, 1, "", "", 1, w.equip end
		end
	end,
	GetItemName = function(loc) return loc.kind == "equip" and ("Worn " .. loc.where) or ("Bag " .. loc.where) end,
	GetItemIcon = function() return 1 end,
	GetItemLink = function() return nil end,
	ReplaceTradeskillEnchant = function() G.replaced = G.replaced + 1 end,
}
C_TradeSkillUI = {
	GetEnchantItems = function() return G.bagItems end,
	-- (The five enchants are recipes the character knows: learned, as the game's Create asks and Craft.Count does since
	-- DDS-04's ruling of 2026-12-20.)
	GetRecipeInfo = function(id)
		local known = id == BRACER or id == WEAPON or id == TWO_HAND or id == OFF_HAND or id == INQUISITOR
		return { isEnchantingRecipe = known, learned = known }
	end,
	GetCraftableCount = function() return G.can end,
	CraftEnchant = function(spell, n, _, loc) G.casts[#G.casts + 1] = { spell = spell, n = n, loc = loc } end,
	CraftRecipe = function() end,
}
function StaticPopup_Hide() end
function GetBindingKey(name) return G.key and name == "CLICK DaylightRecipesEnchantNext:LeftButton" and G.key or nil end
function GetBindingText(key) return "Key " .. key end

local ns = { ok = true, state = {} }
local S = ns.state
LoadGloweyLib(ns)
load("Locales/Locales.lua", ns)
ns.RecipeNames = { [BRACER] = "Enchant Bracer - Inferior Stamina", [WEAPON] = "Enchant Weapon - Minor Beastslayer",
	[TWO_HAND] = "Enchant 2H Weapon - Lesser Intellect", [OFF_HAND] = "Enchant Off-Hand - Superior Intellect",
	[INQUISITOR] = "Enchant 2H Weapon - Grand Inquisitor" }
ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
ns.SpellName = function(id) return ns.RecipeNames[id] end
local said = {}
ns.Print = function(msg) said[#said + 1] = msg end
local CHAR = {}
ns.Store = { Char = function() return CHAR end }
ns.API = { Button = function(parent) local b = CreateFrame("Button", nil, parent) b.text = CreateFrame("Frame") return b end }
S.recipe = BRACER          -- the enchant picked in the window
DaylightRecipesDB = {}
-- (The stand-in game hears unit events as plain ones.)
local makeFrame = CreateFrame
CreateFrame = function(...)
	local f = makeFrame(...)
	rawset(f, "RegisterUnitEvent", function(self, e) self:RegisterEvent(e) end)
	return f
end
load("Craft.lua", ns)
CreateFrame = makeFrame
local Craft = ns.Craft
local function Names(list)
	local out = {}
	for _, t in ipairs(list) do out[#out + 1] = t.name .. (t.equipped and "*" or "") end
	return table.concat(out, ", ")
end

T.case("the picker: what you carry, then the worn gear the enchant fits", function()
	G.worn = { [9] = { guid = "wrist-guid", id = 101, equip = "INVTYPE_WRIST" },
		[16] = { guid = "staff-guid", id = 102, equip = "INVTYPE_2HWEAPON" },
		[17] = { guid = "shield-guid", id = 103, equip = "INVTYPE_SHIELD" } }
	T.eq(Names(Craft.Targets(BRACER)), "Bag bag-guid-1, Worn 9*", "a bracer enchant: your bag item, and the bracers you wear")
	T.eq(Names(Craft.Targets(TWO_HAND)), "Bag bag-guid-1, Worn 16*", "a two-hand enchant: the staff")
	T.eq(Names(Craft.Targets(WEAPON)), "Bag bag-guid-1, Worn 16*", "a weapon enchant: the staff, never the shield")
	-- (The game listing a worn item itself: once only.)
	G.bagItems = { "bag-guid-1", "wrist-guid" }
	T.eq(Names(Craft.Targets(BRACER)), "Bag bag-guid-1, Worn 9*", "listed by the game too: once")
	G.bagItems = { "bag-guid-1" }
	G.worn = {}
	T.eq(Names(Craft.Targets(BRACER)), "Bag bag-guid-1", "nothing worn: your bags only")
	-- (The client's SpellEquippedItems: Enchant Off-Hand asks a held-in-off-hand item, inventory type
	-- 23; Grand Inquisitor, a "2H" enchant, takes any melee weapon, subclass mask 189939.)
	G.worn = { [16] = { guid = "sword-guid", id = 104, equip = "INVTYPE_WEAPONMAINHAND" },
		[17] = { guid = "orb-guid", id = 105, equip = "INVTYPE_HOLDABLE" } }
	T.eq(Names(Craft.Targets(OFF_HAND)), "Bag bag-guid-1, Worn 17*", "an off-hand enchant: the orb you hold")
	T.eq(Names(Craft.Targets(INQUISITOR)), "Bag bag-guid-1, Worn 16*", "Grand Inquisitor: the one-handed sword too")
	T.eq(Names(Craft.Targets(TWO_HAND)), "Bag bag-guid-1", "any other 2H enchant: two-handers only")
	G.worn = {}
end)

T.case("Enchant Next: the picked enchant on the item in the slot, a run going on with each press", function()
	S.line, S.linked = 333, false
	G.casts = {}
	G.worn = {}
	Craft.KeepTarget("bag-guid-1")
	T.eq(Craft.EnchantNext(), "make", "a press casts the picked enchant")
	T.eq(#G.casts, 1, "one cast asked for")
	T.eq(G.casts[1].spell, BRACER, "the picked enchant")
	T.eq(G.casts[1].loc.where, "bag-guid-1", "on the item in the slot")
	T.eq(Craft.Making().count, 1, "one at a time")
	Craft.Cancel()
	-- A run of three started from the craft bar: the cast lands, the run waits on Next; the next
	-- press is the next cast.
	T.ok(Craft.Make(BRACER, 3, Craft.EnchantTarget(BRACER)), "(a run of three)")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	T.eq(Craft.Making().paused, true, "waiting on Next")
	T.eq(Craft.EnchantNext(), "next", "a press goes on")
	T.eq(#G.casts, 3, "the run's second cast (after the single press above)")
	Craft.Cancel()
	-- Nothing to do: said, never guessed.
	said = {}
	S.line = 197
	T.eq(Craft.EnchantNext(), nil, "Tailoring open: nothing")
	T.ok(said[1] and said[1]:find("open Enchanting", 1, true), "said")
	T.ok(said[1]:find("|cffffd100Enchant Next|r", 1, true), "its name in gold, as the other Enchant Next lines")
	S.line = 333
	Craft.DropTarget(BRACER)
	T.eq(Craft.EnchantNext(), nil, "no item in the slot: nothing")
	Craft.KeepTarget("bag-guid-1")
	G.can = 0
	T.eq(Craft.EnchantNext(), nil, "short of materials: nothing")
	G.can = 5
	S.recipe = WEAPON
	T.eq(Craft.EnchantNext(), "make", "another enchant picked")
	T.eq(G.casts[#G.casts].spell, WEAPON, "that one")
	Craft.Cancel()
	S.recipe = nil
	said = {}
	T.eq(Craft.EnchantNext(), nil, "nothing picked: nothing")
	T.ok(said[1] and said[1]:find("pick an enchant first", 1, true), "said")
	T.ok(said[1]:find("|cffffd100Enchant Next|r", 1, true), "its name in gold")
	S.recipe = BRACER
	T.eq(_G["BINDING_NAME_CLICK DaylightRecipesEnchantNext:LeftButton"], "Enchant Next", "its name in the game's Key Bindings")
	T.eq(_G.BINDING_HEADER_DAYLIGHTRECIPES, "Glowey's Recipes", "under Glowey's Recipes")
	T.eq(Craft.EnchantNextKey(), nil, "not bound")
	G.key = "F"
	T.eq(Craft.EnchantNextKey(), "Key F", "bound: the game's words for the key")
	G.key = nil
	_G.DaylightRecipesEnchantNext.scripts.OnClick(_G.DaylightRecipesEnchantNext, "LeftButton")
	T.eq(Craft.Making() ~= nil, true, "the key's button presses Enchant Next")
	Craft.Cancel()
end)

T.case("Auto-replace: yes only for a run of ours with it on; worn gear only once its enchant is ours", function()
	S.line = 333
	G.replaced = 0
	Craft.KeepTarget("bag-guid-1")
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "a bag item, Auto-replace on: answered yes")
	Craft.Cancel()
	Craft.SetAutoReplace(false)
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "Auto-replace off: the game asks")
	Craft.Cancel()
	Craft.SetAutoReplace(true)
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "no run of ours: the player's call")
	-- Worn bracers: the first replace is the game's question; once our enchant is on them, yes.
	G.worn = { [9] = { guid = "wrist-guid", id = 101, equip = "INVTYPE_WRIST" } }
	Craft.KeepTarget("wrist-guid")
	T.eq(Craft.EnchantTarget(BRACER).equipped, true, "the worn bracers are the item in the slot")
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "worn, its own enchant: the game asks")
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 2, "worn, our enchant on it now: Auto-replace answers")
	Craft.Cancel()
end)

T.case("Auto-replace: only the question our own cast raised, for our item, while the run goes on", function()
	S.line = 333
	G.worn = {}
	G.replaced = 0
	Craft.SetAutoReplace(true)
	Craft.KeepTarget("bag-guid-1")
	Craft.EnchantNext()
	T.run(3)
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 0, "seconds after our cast: not ours to answer")
	Craft.Cancel()
	Craft.Make(BRACER, 2, Craft.EnchantTarget(BRACER))
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	T.ok(Craft.Making() and Craft.Making().paused, "(a run of two: waiting on Next after the first)")
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 0, "the run waiting on Next: the player's own cast, the player's call")
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "pressed on: our cast's question, answered")
	Craft.Cancel()
	-- The item moved out of its place (another one there now): not our target.
	Craft.EnchantNext()
	local was = C_Item.GetItemGUID
	C_Item.GetItemGUID = function() return "other-guid" end
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "another item in its place: the game asks")
	C_Item.GetItemGUID = was
	Craft.Cancel()
end)

-- (Audit COUNTER-REVIEW-1 / REVIEW-A-2, 2026-12-17: the popup was hidden right after asking,
-- whether or not the game took the reply; a reply not taken lost the cast with no question left.)
T.case("Auto-replace: the game's question closes only once the cast moves on", function()
	S.line = 333
	G.worn = {}
	G.replaced = 0
	local hidden = {}
	local wasHide = StaticPopup_Hide
	StaticPopup_Hide = function(which) hidden[#hidden + 1] = which end
	Craft.SetAutoReplace(true)
	Craft.KeepTarget("bag-guid-1")
	-- Taken: the game moves the cast on (CURRENT_SPELL_CAST_CHANGED), and only then is the popup closed.
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.eq(G.replaced, 1, "answered yes")
	T.eq(#hidden, 0, "the question stays until the game moves the cast on")
	Fire("CURRENT_SPELL_CAST_CHANGED", false)
	T.eq(hidden[1], "REPLACE_TRADESKILL_ENCHANT", "closed as the cast moved on")
	T.run(0.1)
	T.eq(#hidden, 2, "and once more a frame on")
	Fire("CURRENT_SPELL_CAST_CHANGED", false)
	T.eq(#hidden, 2, "a later cast change: nothing of ours to close")
	Craft.Cancel()
	-- Not taken (a blocked call does nothing): the cast never moves on, the question stays for the player.
	hidden = {}
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	T.run(1)
	T.eq(#hidden, 0, "a reply not taken: the game's question is left up")
	Craft.Cancel()
	-- An error from the call: reported (BugSack), the question left up.
	local wasReplace, wasHandler = C_Item.ReplaceTradeskillEnchant, rawget(_G, "geterrorhandler")
	local reported = {}
	rawset(_G, "geterrorhandler", function() return function(e) reported[#reported + 1] = tostring(e) end end)
	C_Item.ReplaceTradeskillEnchant = function() error("refused") end
	Craft.EnchantNext()
	Fire("REPLACE_TRADESKILL_ENCHANT")
	Fire("CURRENT_SPELL_CAST_CHANGED", true)
	T.run(0.1)
	T.eq(#reported, 1, "the error reported")
	T.eq(#hidden, 0, "the question left for the player")
	C_Item.ReplaceTradeskillEnchant = wasReplace
	rawset(_G, "geterrorhandler", wasHandler)
	Craft.Cancel()
	StaticPopup_Hide = wasHide
end)

T.case("a secret spell ID from a cast event: asked first, never compared, never taken off the queue", function()
	-- (Under the client's restrictions UNIT_SPELLCAST_* can hand a secret spell ID: type() says
	-- "number", but comparing it errors. Here BRACER is the secret one while the flag is up.)
	local secretOn = false
	local wasSecret = rawget(_G, "issecretvalue")
	rawset(_G, "issecretvalue", function(v) return secretOn and v == BRACER end)
	local made = 0
	local wasQueue = ns.Queue
	ns.Queue = { Made = function() made = made + 1 end }
	S.line = 333
	G.worn = {}
	Craft.KeepTarget("bag-guid-1")
	T.ok(Craft.Make(BRACER, 3, Craft.EnchantTarget(BRACER)), "(a run of the bracer enchant)")
	secretOn = true
	Fire("UNIT_SPELLCAST_START", "player", nil, BRACER)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	T.eq(Craft.Making().done, 0, "a secret cast: not counted as one of ours")
	T.eq(made, 0, "a secret cast: nothing taken off the queue")
	Fire("UNIT_SPELLCAST_FAILED", "player", nil, BRACER)
	T.ok(Craft.Making() ~= nil, "a secret failure: the run isn't ended by it")
	secretOn = false
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	T.eq(made, 1, "plain again: the queue hears it")
	T.eq(Craft.Making().done, 1, "and the run counts it")
	Craft.Cancel()
	-- (No issecretvalue at all, an older client: the plain path, no error.)
	rawset(_G, "issecretvalue", nil)
	Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, BRACER)
	T.eq(made, 2, "no issecretvalue: the plain path")
	rawset(_G, "issecretvalue", wasSecret)
	ns.Queue = wasQueue
end)

return T.done()
