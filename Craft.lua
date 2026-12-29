-- Making things from Glowey's Recipes' window: Create (as many as the count says), enchanting onto an item, and
-- following the casts until they're done or stopped. The docked pane's enchant section (Pane.lua)
-- enchants through the same calls.
-- The game's own Create buttons are plain buttons calling C_TradeSkillUI.CraftRecipe (and
-- CraftEnchant with the item picked beforehand), so ours do the same. Stopping a cast is the one
-- protected thing (SpellStopCasting): Stop is a secure /stopcasting button of the game's own
-- template, laid over the window's Stop button while something is being made. It's a child of
-- UIParent placed at the same spot on screen, never anchored to the window, so the window stays an
-- ordinary frame you can move, resize, roll up and close in a fight (the rules, with their source,
-- are at "Stop" below).
-- Enchanting for skill: the item an enchant goes on is kept (the last few, per character), so one
-- cheap item can take enchant after enchant; a run of several casts on it is one call, as the game's
-- own Create does for a stack; and, with "Auto-replace" on, the game's "replace the enchant?" question
-- is answered yes during a run of ours on that item (the question comes on every cast after the
-- first, and would stop the run).
-- A run of the crafting route's current step (Route.Step of the recipe's profession, the routes
-- already worked out: never a solve) is marked once the skill reaches the step's end (run.stepDone).
-- The game's repeat can't be ended from here: Classic's StopTradeSkillRepeat isn't in this client
-- (not in its Interface code, its API documentation, nor Wow.exe, build 1.60.1.71309), and stopping
-- a cast (SpellStopCasting) is protected. So the run is followed to its count, with Stop up, as long
-- as the game goes on casting.
local _, ns = ...
if not ns.ok then return end

local Craft = {}
ns.Craft = Craft

local making      -- { spell, count, done, castStart, castEnd } while casts are under way
-- Items (by GUID) whose enchant one of our runs put there, this session: a worn item's enchant is
-- only answered "yes, replace" for by Auto-replace once it's one of ours.
local ours = {}

local function TS(name, ...)
	-- (While a tour's sample is in: its answer. Modules/TourSample.lua)
	local fn = ns.Sim and ns.Sim.Game(name) or C_TradeSkillUI and C_TradeSkillUI[name]
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d = pcall(fn, ...)
	if ok then return a, b, c, d end
end
Craft.TS = TS

local function Changed()
	if ns.Window then ns.Window.CraftChanged() end
	-- (The docked pane's enchant section makes things here too: Pane.lua.)
	if ns.Pane then ns.Pane.CraftChanged() end
	-- (The queue's strip under a docked window: its Craft Next. Shop.Queue.)
	if ns.Shop and ns.Shop.CraftChanged then ns.Shop.CraftChanged() end
end

function Craft.Making() return making end

local function Plain(v)
	local secret = rawget(_G, "issecretvalue")
	if secret and secret(v) then return nil end
	return v
end

-- Whether the open profession has learned the recipe: GetRecipeInfo's learned, as the game's own Create
-- button asks (Blizzard_Professions/Blizzard_ProfessionsCrafting.lua:713). Anything else: not learned.
local function Learned(spell)
	local info = TS("GetRecipeInfo", spell)
	return type(info) == "table" and Plain(info.learned) == true
end

-- How many you can make now from your bags: 0 unless the recipe is learned and the game answers a number
-- (an unknown answer never makes anything; DDS-04 ruling, 2026-12-20).
function Craft.Count(spell)
	if not Learned(spell) then return 0 end
	local n = Plain((TS("GetCraftableCount", spell)))
	return type(n) == "number" and n >= 1 and n or 0
end

-- The gear you wear an enchant can go on, by the enchant's own name in the data (English, as
-- ns.RecipeNames has it: "Enchant Bracer - Inferior Stamina"): the equipment slots it fits, and the
-- item's equip location there where the slot alone doesn't say (a shield, a weapon). The game's
-- GetEnchantItems is asked first; these are added for the worn gear it leaves out.
-- (Equipment slots: INVSLOT_NECK 2, CHEST 5, FEET 8, WRIST 9, HAND 10, BACK 15, MAINHAND 16,
-- OFFHAND 17.)
local WEAPON = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_2HWEAPON = true }
-- (Checked against the client's SpellEquippedItems for every Enchanting "Enchant ..." spell, build
-- 1.60.1.71309: each name prefix's item class and inventory types match its row here. "Enchant
-- Off-Hand" (1219577-1219579) asks inventory type 23, INVTYPE_HOLDABLE. One 2H enchant takes any
-- melee weapon: below, by its spell.)
local WORN = {
	{ "^Enchant 2H Weapon", { 16 }, { INVTYPE_2HWEAPON = true } },
	{ "^Enchant Weapon", { 16, 17 }, WEAPON },
	{ "^Enchant Shield", { 17 }, { INVTYPE_SHIELD = true } },
	{ "^Enchant Off%-Hand", { 17 }, { INVTYPE_HOLDABLE = true } },
	{ "^Enchant Bracer", { 9 } }, { "^Enchant Boots", { 8 } }, { "^Enchant Chest", { 5 } },
	{ "^Enchant Cloak", { 15 } }, { "^Enchant Gloves", { 10 } }, { "^Enchant Necklace", { 2 } },
}
-- Enchant 2H Weapon - Grand Inquisitor (1232172): SpellEquippedItems subclass mask 189939, every
-- melee weapon, one-handed too.
local WORN_SPELL = { [1232172] = { { 16, 17 }, WEAPON } }
local function WornSlots(spell)
	local own = WORN_SPELL[spell]
	if own then return own[1], own[2] end
	local name = ns.RecipeNames and ns.RecipeNames[spell]
	if type(name) ~= "string" then return nil end
	for _, w in ipairs(WORN) do
		if name:find(w[1]) then return w[2], w[3] end
	end
	return nil
end

local function Entry(guid, loc, equipped)
	local name = C_Item.GetItemName and C_Item.GetItemName(loc)
	return { guid = guid, location = loc, name = name or "?", equipped = equipped or nil,
		icon = C_Item.GetItemIcon and C_Item.GetItemIcon(loc),
		link = C_Item.GetItemLink and C_Item.GetItemLink(loc) }
end

-- Items an enchant can go on: { { guid, location, name, icon, link, equipped }, ... }: what you
-- carry (the game's GetEnchantItems), and the gear you wear that it fits, whether the game listed it
-- or not (WornSlots). A worn one is marked equipped.
function Craft.Targets(spell)
	local out, seen = {}, {}
	if not C_Item or not C_Item.GetItemLocation then return out end
	local guids = TS("GetEnchantItems", spell)
	for _, guid in ipairs(type(guids) == "table" and guids or {}) do
		local ok, loc = pcall(C_Item.GetItemLocation, guid)
		if ok and loc then
			local worn = loc.IsEquipmentSlot and loc:IsEquipmentSlot() or false
			out[#out + 1] = Entry(guid, loc, worn)
			seen[guid] = true
		end
	end
	local slots, kinds = WornSlots(spell)
	local make = ItemLocation and ItemLocation.CreateFromEquipmentSlot
	if slots and make and C_Item.GetItemGUID and C_Item.DoesItemExist then
		for _, slot in ipairs(slots) do
			local okLoc, loc = pcall(make, ItemLocation, slot)
			if okLoc and loc and C_Item.DoesItemExist(loc) then
				local okGuid, guid = pcall(C_Item.GetItemGUID, loc)
				local fits = true
				if kinds then
					local id = C_Item.GetItemID and C_Item.GetItemID(loc)
					local equip = id and select(9, (C_Item.GetItemInfo or GetItemInfo)(id))
					fits = kinds[equip or ""] == true
				end
				if okGuid and type(guid) == "string" and fits and not seen[guid] then
					out[#out + 1] = Entry(guid, loc, true)
					seen[guid] = true
				end
			end
		end
	end
	table.sort(out, function(a, b)
		-- (What you carry first: an item kept for leveling is a bag item; then the worn gear.)
		if (a.equipped or false) ~= (b.equipped or false) then return not a.equipped end
		return ns.NameLess(a.name, b.name)
	end)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- The items enchants go on
-- ---------------------------------------------------------------------------------------------

local KEEP = 6      -- items remembered (an enchant takes the first of them it can go on)

local function Recent()
	local c = ns.Store and ns.Store.Char()
	if not c then return {} end
	c.enchantTargets = type(c.enchantTargets) == "table" and c.enchantTargets or {}
	return c.enchantTargets
end

-- Whether a recipe is an enchant cast on an item.
function Craft.IsEnchant(spell)
	local info = TS("GetRecipeInfo", spell)
	return type(info) == "table" and info.isEnchantingRecipe == true
end

-- The item this enchant goes on: the most recent kept one it can go on, or nil.
function Craft.EnchantTarget(spell)
	local list = Craft.Targets(spell)
	local byGuid = {}
	for _, t in ipairs(list) do byGuid[t.guid] = t end
	for _, guid in ipairs(Recent()) do
		if byGuid[guid] then return byGuid[guid] end
	end
end

-- Keeps an item as the one enchants go on (first of the kept ones).
function Craft.KeepTarget(guid)
	if type(guid) ~= "string" then return end
	local kept = Recent()
	for i = #kept, 1, -1 do
		if kept[i] == guid then table.remove(kept, i) end
	end
	table.insert(kept, 1, guid)
	for i = #kept, KEEP + 1, -1 do kept[i] = nil end
	Changed()
end

-- No item for this enchant any more (the slot emptied): it goes back to asking.
function Craft.DropTarget(spell)
	local kept = Recent()
	for _, t in ipairs(Craft.Targets(spell)) do
		for i = #kept, 1, -1 do
			if kept[i] == t.guid then table.remove(kept, i) end
		end
	end
	Changed()
end

-- The item on the cursor, kept for this enchant when it can take it: true when it was. The item
-- goes back where it came from either way.
function Craft.TakeFromCursor(spell)
	local cursor = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
	if not cursor or not (cursor.IsValid and cursor:IsValid()) then return false end
	local ok, guid = pcall(C_Item.GetItemGUID, cursor)
	ClearCursor()
	if not ok or type(guid) ~= "string" then return false end
	for _, t in ipairs(Craft.Targets(spell)) do
		if t.guid == guid then
			Craft.KeepTarget(guid)
			return true
		end
	end
	return false
end

function Craft.AutoReplace()
	local db = DaylightRecipesDB
	return not (type(db) == "table" and db.autoReplace == false)
end

function Craft.SetAutoReplace(on)
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	DaylightRecipesDB.autoReplace = on and true or false
	Changed()
end

-- Makes `count` of a recipe, or puts an enchant on an item `count` times (`target`, a
-- { location, guid } from Craft.Targets; for an enchant without one, the kept item it fits).
-- The game's call first, before anything of ours changes (a craft started after the pressed
-- button changed can be refused).
-- A run of enchants on a kept item goes one enchant a click. Every enchant after the first replaces
-- the last, and the game takes the answer to its "replace the enchant?" question only inside a
-- click (from anywhere else: ADDON_ACTION_BLOCKED, seen in game): so after each enchant lands the run
-- waits on "Next", and each click casts one, the question answered right there.
local WAIT = 1.5     -- s for a cast to begin after it's asked for

-- Asks for the next enchant of a run on its item: one at a time (the game's own repeat of an
-- enchant breaks at its replace question and fails the next cast, which would end the run).
local function Step(run)
	if making ~= run then return end
	run.started, run.paused = false, nil
	run.stepAt = GetTime()
	-- (The run is ours before the call: the replace question can come up inside it.)
	local ok = pcall(C_TradeSkillUI.CraftEnchant, run.spell, 1, nil, run.location)
	if not ok then
		making = nil
		Changed()
		return
	end
	Changed()
	C_Timer.After(WAIT, function()
		if making == run and not run.started then
			run.paused = true
			Changed()
		end
	end)
end

-- The route step a run of `spell` makes: { line, to } when the recipe is its profession's current
-- route step, else nil.
local function RouteStep(spell)
	local R = ns.Route
	local data = ns.Recipes and ns.Recipes[spell]
	if not (data and R and type(R.Step) == "function") then return nil end
	local ok, st = pcall(R.Step, data[1])
	if ok and type(st) == "table" and st.spell == spell and type(st.to) == "number" then
		return { line = data[1], to = st.to }
	end
	return nil
end
Craft.RouteStep = RouteStep

-- The live skill of profession `line`: the open window's, else the game's professions list.
local function LiveSkill(line)
	local S = ns.state or {}
	local skill
	if S.line == line and not S.linked and type(S.skill) == "number" then skill = S.skill end
	if ns.Sim and ns.Sim.In() then return skill end   -- (a tour's sample)
	if GetProfessions and GetProfessionInfo then
		-- (Its 7 slots, nil where none (Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4):
		-- ipairs stopped at the first hole, routes research B16.)
		local list = { GetProfessions() }
		for i = 1, 7 do
			local index = list[i]
			if index then
				local ok, _, _, rank, _, _, _, id = pcall(GetProfessionInfo, index)
				if ok and id == line and type(rank) == "number" then skill = math.max(skill or 0, rank) end
			end
		end
	end
	return skill
end
Craft.LiveSkill = LiveSkill   -- (the tests')

-- Whether the run under way has made its route step: the skill at the step's end. The run is
-- marked (run.stepDone), never dropped: the game keeps casting the rest of its count, and the
-- window keeps its Stop button for it (see the file's header).
function Craft.StepDone()
	local run = making
	if not (run and run.route) then return false end
	local skill = LiveSkill(run.route.line)
	if not (skill and skill >= run.route.to) then return false end
	if not run.stepDone then
		run.stepDone = true
		Changed()
	end
	return true
end

-- The crafts the crafting route's current step still needs, for `spell` when it is that step
-- (Route.Step, the kept route only: never a solve), or nil. The route's own count from the skill
-- now: RouteGuide.Crafts, the expected crafts point by point at Calc.ChanceFor's chance (the recipe
-- page's "About N crafts a point" is the same chance), rounded up once for the step. Never more than
-- the materials in the bags make (Craft.Count), while they make at least one.
-- Returns the count to make, and the step's own need. The step's Make n More crafts (st.makeMore:
-- made here for later steps, no skill points) count in its need.
-- (The game's repeat can't be stopped from an addon: see the file's header. So a run of a route
-- step asks for no more than the step takes, rather than casting on past its end.)
function Craft.StepCount(spell)
	local R = ns.Route
	local data = ns.Recipes and ns.Recipes[spell]
	if not (data and R and type(R.Step) == "function") then return nil end
	local ok, st = pcall(R.Step, data[1])
	if not (ok and type(st) == "table" and st.spell == spell) then return nil end
	local need = tonumber(st.crafts)
	if not need or need < 1 or need == math.huge then return nil end
	local more = type(st.makeMore) == "table" and tonumber(st.makeMore.crafts) or 0
	if more > 0 and more < math.huge then need = need + more end
	need = math.ceil(need)
	local can = Craft.Count(spell)
	if can > 0 and can < need then return can, need end
	return need, need
end

-- How many a press really makes when `count` are asked for: no more than a route step still needs
-- (Craft.StepCount; not for crafts the player queued by hand: `entry`, a queue entry without a route
-- tag, is made to its own count), no more than the materials make (while they make any), and one at a time for an
-- enchant with no item kept (the game asks for a click on one). Craft.Make asks the game for exactly
-- this, and every button that names a number names this one.
function Craft.Will(spell, count, target, entry)
	count = math.max(1, math.floor(tonumber(count) or 1))
	if count == 1 then return 1 end
	local queued = entry and not entry.route and count <= entry.count
	local step = not queued and Craft.StepCount(spell) or nil
	if step and count > step then count = step end
	local can = Craft.Count(spell)
	if can > 0 and count > can then count = can end
	if count > 1 and not target and Craft.IsEnchant(spell) and not Craft.EnchantTarget(spell) then count = 1 end
	return count
end

-- A main button's words: its verb, with the number when that isn't the one in the box beside it.
function Craft.Words(verb, spell, asked, entry)
	if not spell or Craft.Count(spell) < 1 then return verb end
	local will = Craft.Will(spell, asked, nil, entry)
	return will ~= asked and ("%s x %d"):format(verb, will) or verb
end

-- entry: the queue entry the run is for (Queue.Made takes each craft off it), when there is one.
function Craft.Make(spell, count, target, entry)
	if making or type(spell) ~= "number" then return false end
	if not target and Craft.IsEnchant(spell) then target = Craft.EnchantTarget(spell) end
	-- (At the press, whatever was drawn: a recipe not learned, or none to make, is never asked for. An enchant
	-- on a kept item asks only that it is learned.)
	if target and target.location then
		if not Learned(spell) then return false end
	elseif Craft.Count(spell) < 1 then
		return false
	end
	count = Craft.Will(spell, count, target, entry)
	local fn = C_TradeSkillUI
	if not fn then return false end
	if target and target.location then
		making = { spell = spell, count = count, done = 0, target = target.guid, location = target.location,
			equipped = target.equipped, route = RouteStep(spell), entry = entry }
		Step(making)
		return making ~= nil
	end
	local ok
	if Craft.IsEnchant(spell) then
		-- (No item kept: the game asks for a click on one, once: Craft.Will.)
		ok = pcall(fn.CraftRecipe, spell, 1)
	else
		ok = pcall(fn.CraftRecipe, spell, count)
	end
	if not ok then return false end
	local run = { spell = spell, count = count, done = 0, route = RouteStep(spell), entry = entry }
	making = run
	Changed()
	-- The game may take the call and cast nothing (and say nothing): no cast begun shortly means
	-- nothing is being made.
	C_Timer.After(WAIT, function()
		if making == run and not run.started then
			making = nil
			Changed()
		end
	end)
	return true
end

-- ---------------------------------------------------------------------------------------------
-- The amount in a count box
-- ---------------------------------------------------------------------------------------------
-- An amount belongs to the recipe, or the queue entry, it was set for. The window's craft bar and the
-- docked pane's enchant section each keep their box through one of these:
--   Fill(spell)  the box for this recipe, at each draw. Another recipe than the last: its own start
--                (Start, below), whatever the box held. The same one: an amount the player set (typed,
--                +, -, Max) stands; one filled in here follows what it came from as that counts down.
--   Take(entry)  a queue entry picked: the next Fill takes its remaining count.
--   Read(spell)  the amount for a press (a recipe picked since the last draw is filled in first).
--   Entry()      the queue entry its crafts count on: the one picked while it's still queued, else the
--                recipe's first, or nil.
--   Hold()       the amount there stays as it is (it was just queued: the box doesn't follow its own
--                entry, or each press on Queue would double it).
-- A craft landing takes one off an amount the player set, as it takes one off its queue entry; at
-- none, or with the recipe queued, the box follows again. (The game's own box goes by the casts left
-- too: GetRemainingRecasts() + 1, Blizzard_ProfessionsCrafting.lua:748.)

-- Where a recipe's amount starts: its queue entry's remaining count, else what the crafting route's
-- current step still needs, else 1; never more than a press would make.
local function Start(spell, entry)
	local e = ns.Queue and ns.Queue.Entry and ns.Queue.Entry(spell, entry)
	if e then return Craft.Will(spell, e.count, nil, e) end
	local step = Craft.StepCount(spell)
	return step and Craft.Will(spell, step) or 1
end

local boxes = {}
function Craft.AmountBox(box)
	local o = {}
	local spell, entry
	local filled          -- what Fill last put in the box (nil: what's there is the player's)
	local function Text() return box:GetText() or "" end
	function o.Fill(id)
		if id ~= spell then
			spell, entry = id, nil
		elseif Text() ~= filled then
			return
		end
		filled = tostring(id and Start(id, entry) or 1)
		if Text() ~= filled then box:SetText(filled) end
	end
	function o.Take(e)
		spell, entry, filled = e.spell, e, Text()
	end
	function o.Read(id)
		if id ~= spell then o.Fill(id) end
		return math.max(1, math.floor(tonumber(Text()) or 1))
	end
	function o.Entry()
		return spell and ns.Queue and ns.Queue.Entry and ns.Queue.Entry(spell, entry) or nil
	end
	function o.Hold() filled = nil end
	-- (A tour with the sample: the box as it is, put aside, and back at its end. Craft.TourBoxes)
	function o.Aside()
		local was = { spell, entry, filled, Text() }
		spell, entry, filled = nil, nil, nil
		return was
	end
	function o.Back(was)
		spell, entry, filled = was[1], was[2], was[3]
		if Text() ~= was[4] then box:SetText(was[4]) end
	end
	function o.Landed(id)
		if id ~= spell or Text() == filled then return end
		local left = (tonumber(Text()) or 1) - 1
		if left < 1 or (ns.Queue and ns.Queue.Entry and ns.Queue.Entry(id, entry)) then
			filled = Text()
		else
			box:SetText(tostring(left))
			filled = nil
		end
	end
	boxes[#boxes + 1] = o
	return o
end

-- Every count box put aside for a tour with the sample: a function that puts them back.
function Craft.TourBoxes()
	local was = {}
	for i, o in ipairs(boxes) do was[i] = o.Aside() end
	return function()
		for i, o in ipairs(boxes) do if was[i] then o.Back(was[i]) end end
	end
end

-- A paused enchant run, on with the next cast (a click).
function Craft.Continue()
	if making and making.paused then Step(making) end
end

-- A paused run given up.
function Craft.Cancel()
	if making then
		making = nil
		Changed()
	end
end

-- ---------------------------------------------------------------------------------------------
-- Enchant Next (a key binding: Bindings.xml)
-- ---------------------------------------------------------------------------------------------
-- One press: the enchant picked in the window on the item in the enchant slot (Craft.EnchantTarget: one you carry or wear), or the next
-- cast of a run that waits on Next. The game's own Create calls C_TradeSkillUI.CraftEnchant from a
-- plain button (Blizzard_ProfessionsTransaction.lua:358-359; the call is not protected: its
-- documentation, TradeSkillUIDocumentation.lua, marks only its secret arguments), so the key clicks
-- a plain button of ours (a CLICK binding, as Glowey's Essentials binds its buttons), and the press
-- is the hardware event the game wants for each cast and for answering its "replace the enchant?".
-- Returns what it did: "next", "make", or nil and why it did nothing (said in chat).

-- The enchant to put on: the picked recipe, one at a time.
local function NextEnchant()
	local spell = ns.state.recipe
	if spell and Craft.IsEnchant(spell) then return spell, 1 end
	return nil
end

function Craft.EnchantNext()
	local L = ns.L
	if making then
		if making.paused and making.location then
			Craft.Continue()
			return "next"
		end
		return nil, "busy"
	end
	local S = ns.state
	if S.line ~= 333 or S.linked then
		ns.Print(L["%s: open Enchanting first."]:format(ns.Gold(L["Enchant Next"])))
		return nil, "closed"
	end
	local spell, count = NextEnchant()
	if not spell then
		ns.Print(L["%s: pick an enchant first."]:format(ns.Gold(L["Enchant Next"])))
		return nil, "none"
	end
	local target = Craft.EnchantTarget(spell)
	if not target then
		ns.Print(L["%s: put the item in the enchant slot first (drag it, or click the slot to pick)."]:format(ns.Gold(L["Enchant Next"])))
		return nil, "target"
	end
	local can = Craft.Count(spell)
	if can < 1 then
		ns.Print(L["%s: short of materials for %s."]:format(ns.Gold(L["Enchant Next"]), ns.SpellName and ns.SpellName(spell) or tostring(spell)))
		return nil, "short"
	end
	if not Craft.Make(spell, math.min(count, can), target) then return nil, "refused" end
	return "make"
end

-- The key binding's button and its words in the game's Key Bindings (AddOns > Glowey's Recipes).
local nextButton = CreateFrame("Button", "DaylightRecipesEnchantNext", UIParent)
nextButton:Hide()
nextButton:RegisterForClicks("AnyDown")
nextButton:SetScript("OnClick", function() Craft.EnchantNext() end)
_G.BINDING_HEADER_DAYLIGHTRECIPES = "Glowey's Recipes"
_G["BINDING_NAME_CLICK DaylightRecipesEnchantNext:LeftButton"] = ns.L["Enchant Next"]

-- The key it's bound to, as the game writes it (nil: none).
function Craft.EnchantNextKey()
	if type(GetBindingKey) ~= "function" then return nil end
	local key = GetBindingKey("CLICK DaylightRecipesEnchantNext:LeftButton")
	if type(key) ~= "string" or key == "" then return nil end
	local text = type(GetBindingText) == "function" and GetBindingText(key) or key
	return text
end

local function Stopped()
	if not making then return end
	making = nil
	Changed()
end

-- How soon after our own CraftEnchant the game's "replace the enchant?" is ours to answer: it comes
-- up inside the call or the frame after it.
local REPLY = 1

-- Whether the run's item is still the one in its place (its GUID there unchanged).
local function OnTarget(run)
	if not (run.location and run.target) then return false end
	if not (C_Item and C_Item.GetItemGUID) then return true end
	if C_Item.DoesItemExist then
		local okE, there = pcall(C_Item.DoesItemExist, run.location)
		if not okE or not there then return false end
	end
	local ok, guid = pcall(C_Item.GetItemGUID, run.location)
	return ok and guid == run.target
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
events:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
events:RegisterEvent("TRADE_SKILL_CLOSE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("REPLACE_TRADESKILL_ENCHANT")
events:RegisterEvent("REPLACE_ENCHANT")
events:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:SetScript("OnEvent", function(_, event, _, _, spellID)
	if event == "SKILL_LINES_CHANGED" then
		-- (A skill-up: a route step's run is marked at the step's end; an enchant run of ours waiting
		-- on Next is over then.)
		if Craft.StepDone() and making and making.location and making.paused then Stopped() end
		return
	end
	if event == "REPLACE_TRADESKILL_ENCHANT" or event == "REPLACE_ENCHANT" then
		-- Only for a run of ours on a kept item, with the toggle on: anything else is the player's call.
		if not making then return end
		-- (The question waits for the player: the run isn't given up while it's up.)
		making.started = true
		if not (making.target and Craft.AutoReplace()) then return end
		-- Only the question our own cast raised: within a second of our CraftEnchant (Step), while
		-- the run isn't waiting on Next, and for the item the run enchants (still in its place).
		-- Anything else (a cast of the player's own, a question left up) is the player's to answer.
		if making.paused or not (making.stepAt and GetTime() - making.stepAt <= REPLY) then return end
		if not OnTarget(making) then return end
		-- (Gear you wear: the enchant it has is yours, so the first time it's the game's question to
		-- answer. Once one of our enchants is on it, Auto-replace answers as for a bag item.)
		if making.equipped and not ours[making.target] then return end
		local yes = event == "REPLACE_TRADESKILL_ENCHANT" and "ReplaceTradeskillEnchant" or "ReplaceEnchant"
		if not (C_Item and type(C_Item[yes]) == "function") then return end
		-- The game's question is closed only once the game moved the cast on, the way Blizzard's own
		-- code closes it (GameEvent.HandleCurrentSpellCastChanged hides REPLACE_TRADESKILL_ENCHANT on
		-- CURRENT_SPELL_CAST_CHANGED: Blizzard_Game/Mainline/EventImplementation.lua:56-67), never
		-- right after asking: a reply the game didn't take (an error, a blocked call) leaves the cast
		-- waiting and the question up for the player's own answer. (Both events are synchronous,
		-- ItemDocumentation.lua / SpellBookDocumentation.lua SynchronousEvent: the cast can move on
		-- inside the call, so the mark is set first.)
		making.replied = event
		local ok, err = pcall(C_Item[yes])
		if not ok then
			making.replied = nil
			if geterrorhandler then geterrorhandler()(err) end
		end
		return
	end
	if event == "CURRENT_SPELL_CAST_CHANGED" then
		-- (Our reply taken: the cast moved on. The game's popup goes now, and once more a frame on:
		-- the game's own handler may show it after ours.)
		local run = making
		local asked = run and run.replied
		if not asked then return end
		run.replied = nil
		local function hide() if StaticPopup_Hide then StaticPopup_Hide(asked) end end
		hide()
		C_Timer.After(0, hide)
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		-- (A Stop left where it was through a fight: put where it belongs now, or away.)
		if ns.Window then ns.Window.CraftChanged(true) end
		return
	end
	-- (A cast's spell ID can be secret under the client's restrictions: type() still says "number",
	-- but comparing it errors. Asked first, as Cooldowns.lua does; a secret one is no cast of ours.)
	local isSecret = rawget(_G, "issecretvalue")
	if spellID ~= nil and isSecret and isSecret(spellID) then return end
	-- (Any cast of a queued recipe takes one off the queue, however it was started.)
	if event == "UNIT_SPELLCAST_SUCCEEDED" and ns.Queue and type(spellID) == "number" then
		ns.Queue.Made(spellID, making and making.spell == spellID and making.entry or nil)
	end
	if not making then return end
	if event == "UNIT_SPELLCAST_START" then
		if spellID == making.spell then
			making.started = true
			Craft.NoteCast(making)
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if spellID ~= making.spell then return end
		local run = making
		run.started = true
		run.done = run.done + 1
		for _, b in ipairs(boxes) do b.Landed(spellID) end
		if run.target then ours[run.target] = true end
		run.castStart, run.castEnd = nil, nil
		if run.done >= run.count then
			Stopped()
			return
		end
		-- (An enchant run on a kept item casts one a click, ours: one that has made its step is over.
		-- Any other run is the game's repeat, which goes on: marked only.)
		if Craft.StepDone() and run.location then
			Stopped()
			return
		end
		Changed()
		-- An enchant run: the next one, unless the game is casting it already.
		if run.location then
			-- (The next one is a click on Next: see above.)
			run.paused = true
			Changed()
		end
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
		if spellID ~= making.spell then return end
		-- An enchant run's next cast refused at once (the game still busy with the last): asked
		-- again shortly, twice at most. Anything later (moving, Stop) ends the run.
		local run = making
		-- (Refused at once, the game still busy with the last cast: the run waits on Next.)
		if run.location and run.stepAt and GetTime() - run.stepAt < 0.4 then
			run.paused = true
			Changed()
			return
		end
		Stopped()
	elseif event == "UPDATE_TRADESKILL_CAST_STOPPED" and making.location then
		-- (The game's repeat ended: an enchant run of ours goes on by itself, above.)
		return
	else
		Stopped()
	end
end)

-- ---------------------------------------------------------------------------------------------
-- Progress
-- ---------------------------------------------------------------------------------------------
-- How far a run is, for the window's own 2 px progress line (no cast-bar art): the casts done plus
-- how far the one under way is. The cast's start and end come from UnitCastingInfo("player") as it
-- starts (returns name, displayName, textureID, startTimeMs, endTimeMs: Blizzard_APIDocumentation
-- Generated/UnitDocumentation.lua:828-851). That call is SecretWhenUnitSpellCastRestricted (:830):
-- under the client's restrictions its numbers are secret and can't be compared or used in sums, so
-- they are kept only when issecretvalue says they are plain; else the line moves a cast at a time.
-- issecretvalue is asked BEFORE anything else looks at them, a comparison with nil included: the
-- game's own code tests a value that may be secret before it compares it (Blizzard_DamageMeter/
-- DamageMeterEntry.lua:54: issecretvalue(texture) or ... or texture ~= self.iconTexture; Blizzard_
-- SharedXMLBase/Pools.lua:274).

local secret = type(issecretvalue) == "function" and issecretvalue or nil

function Craft.NoteCast(run)
	run.castStart, run.castEnd = nil, nil
	if type(UnitCastingInfo) ~= "function" then return end
	local ok, _, _, _, from, to = pcall(UnitCastingInfo, "player")
	if not ok then return end
	if secret and (secret(from) or secret(to)) then return end
	if type(from) ~= "number" or type(to) ~= "number" or to <= from then return end
	run.castStart, run.castEnd = from / 1000, to / 1000
end

-- 0 to 1 for the run under way, nil when nothing is being made.
function Craft.Progress()
	local run = making
	if not run or (run.count or 0) < 1 then return nil end
	local part = 0
	if run.castStart and run.castEnd and not run.paused then
		part = math.max(0, math.min(1, (GetTime() - run.castStart) / (run.castEnd - run.castStart)))
	end
	return math.max(0, math.min(1, (run.done + part) / run.count))
end

-- ---------------------------------------------------------------------------------------------
-- Stop
-- ---------------------------------------------------------------------------------------------
-- What the game's source settles about this button (the client's own UI source, wow-ui-source
-- branch "forever", version 1.60.1):
--   - SecureActionButtonTemplate inherits SecureFrameTemplate and runs SecureActionButton_OnClick
--     (Blizzard_FrameXML/SecureTemplates.xml:4-10); its "macro" action with a "macrotext" attribute
--     runs C_Macro.RunMacroText(text, button) (Blizzard_FrameXML/SecureTemplates.lua:449-463).
--   - On a protected frame SetPoint, ClearAllPoints, SetSize, SetParent, SetFrameStrata,
--     SetFrameLevel, Raise and StartMoving are protected functions (IsProtectedFunction = true:
--     Blizzard_APIDocumentationGenerated/SimpleScriptRegionResizingAPIDocumentation.lua:22-24,
--     135-139, 163-165, SimpleScriptRegionAPIDocumentation.lua:653-657, SimpleFrameAPIDocumentation
--     .lua:1000-1002, 1281-1297, 1548-1551): in a fight they are refused. Show and Hide carry no
--     such flag in that documentation (:357, :751); they are treated as protected here all the same
--     (the careful reading). So the secure Stop is moved, sized, shown and hidden out of a fight
--     only: PlaceStop returns at once in one.
--   - A region can be protected without being so explicitly (IsProtected returns isProtected,
--     isProtectedExplicitly: SimpleScriptRegionAPIDocumentation.lua:540-553), and a region can have
--     its anchoring restricted (IsAnchoringRestricted, :400-412; the restricted environment refuses
--     GetRect and GetPoint of such a frame: Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua:
--     136-143, 375-380). The Lua source names those two states but not what causes them: that a
--     protected frame's parent and anchor targets are the ones that get them is the engine's rule,
--     not in the Lua source. So nothing of ours is ever the secure Stop's parent or anchor target:
--     it is a child of UIParent, anchored to UIParent only, at coordinates read from the window's
--     own Stop. The window is never touched by it and stays free in every state.
--   - Its face (below) is a plain child of it: a child depends on its parent, not the other way,
--     and showing or hiding a plain frame is not protected. DaylightUI gives plugins the same thing
--     on its secure unit frames (API.Attach: "a plain child, so drawing on it is fine",
--     DaylightUI/API.md, "The game's rules still apply").
-- What only the game can show is listed in design/in-game-check.md under "Window".


local stop
local function StopButton()
	if stop or InCombatLockdown() then return stop end
	stop = CreateFrame("Button", "DaylightRecipesStop", UIParent, "SecureActionButtonTemplate")
	stop:SetAttribute("type", "macro")
	stop:SetAttribute("macrotext", "/stopcasting")
	stop:RegisterForClicks("AnyUp", "AnyDown")
	stop:Hide()
	-- Its own face: Daylight UI's button look, a plain child filling it, shown only while the window's
	-- Stop is not under it (Craft.StopFace). It takes no clicks (the secure button under it does) and
	-- a controller's cursor never stops on it.
	local face = ns.API.Button(stop, ns.L["Stop"], 24)
	face:SetAllPoints(stop)
	face:EnableMouse(false)
	face:Hide()
	if ns.Pad then ns.Pad.Skip(face) end
	stop.face = face
	return stop
end

-- Whether the secure Stop is out (it can't be put away in a fight).
function Craft.StopShown() return stop ~= nil and stop:IsShown() end

-- Where the secure Stop is: { left, bottom, width, height } in the screen's units, or nil while
-- it's away. (Reading a frame's rectangle is not protected.)
-- (GetRect may return nothing, and secret numbers for a region whose anchoring is secret:
-- SimpleScriptRegionAPIDocumentation.lua:193-196. Ours is anchored to the screen alone; checked
-- all the same, since a secret number can't be compared.)
function Craft.StopRect()
	if not (stop and stop:IsShown()) then return nil end
	local left, bottom, w, h = stop:GetRect()
	-- (Secret first, then plain numbers: NoteCast, above.)
	if secret and (secret(left) or secret(bottom) or secret(w) or secret(h)) then return nil end
	if type(left) ~= "number" or type(bottom) ~= "number" or type(w) ~= "number" or type(h) ~= "number" then return nil end
	return { left, bottom, w, h }
end

-- Where `visual` is, in the same units (what PlaceStop would give the secure Stop).
function Craft.RectOf(visual)
	if not visual or not visual:IsVisible() then return nil end
	local scale = visual:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, bottom = visual:GetLeft(), visual:GetBottom()
	if not left or not bottom then return nil end
	return { left * scale, bottom * scale, visual:GetWidth() * scale, visual:GetHeight() * scale }
end

-- The secure Stop's own face on or off: on while it is out and the window draws no Stop under it
-- (a fight kept it where it was while the window moved, changed state or closed), so a Stop that
-- takes a click is always one you can see.
function Craft.StopFace(on)
	if not (stop and stop.face) then return end
	local face = stop.face
	if on and stop:IsShown() then
		face.text:SetText(ns.L["Stop"])
		face:Show()
	else
		face:Hide()
	end
end

-- The secure Stop over `visual` (the window's own Stop button, which shows the look and hover),
-- or put away (visual nil). Out of combat only; in a fight it stays as it is.
function Craft.PlaceStop(visual)
	if InCombatLockdown() then return end
	local b = StopButton()
	if not b then return end
	if b.face then b.face:Hide() end
	if not visual or not visual:IsVisible() then
		b:Hide()
		return
	end
	local scale = visual:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, bottom = visual:GetLeft(), visual:GetBottom()
	if not left or not bottom then b:Hide() return end
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
	b:SetSize(visual:GetWidth() * scale, visual:GetHeight() * scale)
	-- (Above the window whatever its level: clicking the window raises it.)
	b:SetFrameStrata("DIALOG")
	if not b.hovered then
		b.hovered = true
		b:HookScript("OnEnter", function() if b.visual and b.visual.Hover then b.visual.Hover(true) end end)
		b:HookScript("OnLeave", function() if b.visual and b.visual.Hover then b.visual.Hover(false) end end)
	end
	b.visual = visual
	b:Show()
end
