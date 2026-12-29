-- The recipe list's shelves (WindowList.lua builds the list from them): Favorites first, then the
-- profession's categories in the game's order, some of them gathered under a group header:
--   armor by type, then slot (Mail > Feet: Blacksmithing, Leatherworking, Tailoring);
--   weapons under Weapons (Blacksmithing; Enchanting's staves and wands);
--   First Aid's curatives by what they cure (Anti-Venoms, Poultices, Tourniquets).
-- A recipe whose item is another category's kind (Radiant Boots are mail) or food giving another
-- category's Well Fed stat is listed there. Which is which comes from the game client's own tables,
-- worked out ahead (Glowey's Recipes: Data, Data/Shelves.lua: ShelfOrder, ShelfCats, ShelfSpells);
-- without that addon the list keeps the game's own categories, in the game's order.
-- Inside a category: the game's keys without difficulty (Blizzard_Professions.lua:824-836, forever),
-- so a row doesn't move as skill rises: the highest skill first, then item level, then name.
-- Favorites are the game's own, per character (C_TradeSkillUI.SetRecipeFavorite / the recipe's
-- favorite flag; Blizzard_ProfessionsRecipeList.lua:62-77, forever), so the star agrees with the
-- game's window and Daylight UI's. Kept in a list of ours per character only where the game has no
-- such call. Like the game's list (Blizzard_Professions.lua:853), Favorites holds copies (each
-- recipe stays in its category too) and is left out while searching.
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local Sh = {}
ns.Shelves = Sh

local function TS(name, ...)
	-- (While a tour's sample is in: its answer. Modules/TourSample.lua)
	local fn = ns.Sim and ns.Sim.Game(name) or type(C_TradeSkillUI) == "table" and C_TradeSkillUI[name]
	if type(fn) ~= "function" then return nil end
	local ok, a = pcall(fn, ...)
	if ok then return a end
	return nil
end

Sh.FAV = "fav"
Sh.INDENT = 10
-- Armor slots (InventoryType) in the paper doll's order, as the game's own categories run in all
-- three armor professions (uiOrder: Blacksmithing 30-100, Leatherworking 400-1100, Tailoring
-- 600-1300); their names are the game's (INVTYPE_*, Locales.lua's GAME map).
local SLOT_RANK = { [1] = 1, [3] = 2, [5] = 3, [9] = 4, [10] = 5, [6] = 6, [7] = 7, [8] = 8 }
-- A curative's leaf, by what it cures (Data/Shelves.lua's "d:<category>:<kind>").
local CURE_RANK = { poison = 1, disease = 2, bleed = 3 }
-- (The words, in the language on show: made again for each list.)
local function Words()
	return {
		slot = { [1] = L["Head"], [3] = L["Shoulder"], [5] = L["Chest"], [9] = L["Wrist"], [10] = L["Hands"],
			[6] = L["Waist"], [7] = L["Legs"], [8] = L["Feet"] },
		cure = { poison = L["Anti-Venoms"], disease = L["Poultices"], bleed = L["Tourniquets"] },
	}
end
local words
local LAST = 1e9          -- a recipe with no category (Cooking's Basic Campfire): Other, last

-- ---------------------------------------------------------------------------------------------
-- Favorites
-- ---------------------------------------------------------------------------------------------

-- The game's own call is there (it is on Forever: Blizzard_ProfessionsRecipeList.lua:71, not in
-- the API documentation, so asked for by name).
local function GameFavorites()
	return type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.SetRecipeFavorite) == "function"
end
Sh.GameFavorites = GameFavorites

-- Ours, per character (by GUID: Store.Slot), only where the game has no such call.
local function OwnSet()
	local Store = ns.Store
	return Store and Store.Slot and Store.Slot("favorites") or nil
end

-- Whether a recipe is a favorite. info: its GetRecipeInfo, when the caller has it.
function Sh.IsFavorite(spell, info)
	if not spell then return false end
	if not GameFavorites() then
		local set = OwnSet()
		return set ~= nil and set[spell] == true
	end
	if type(info) ~= "table" then info = TS("GetRecipeInfo", spell) end
	if type(info) == "table" and info.favorite ~= nil then return info.favorite == true end
	return TS("IsRecipeFavorite", spell) == true
end

-- Sets it (the list is drawn again on the game's TRADE_SKILL_FAVORITES_CHANGED, and at once here).
-- False when it couldn't be set (the game's call refused, or no set to keep it in): a list row's
-- hold for it lets go (WindowList.lua's List.Release), as no change is coming.
function Sh.SetFavorite(spell, on)
	if not spell then return false end
	local ok = true
	if GameFavorites() then
		ok = pcall(C_TradeSkillUI.SetRecipeFavorite, spell, on and true or false)
	else
		local set = OwnSet()
		if set then set[spell] = on and true or nil else ok = false end
	end
	if not ok and ns.WinList and ns.WinList.Release then ns.WinList.Release(spell) end
	Sh.Changed()
	return ok
end

function Sh.Toggle(spell)
	Sh.SetFavorite(spell, not Sh.IsFavorite(spell))
end

-- The one-line menu a right-click (or a controller's Y on the recipe's page) opens: Set Favorite /
-- Remove Favorite, the game's own words (BATTLE_PET_FAVORITE / BATTLE_PET_UNFAVORITE, as its
-- recipe list's menu).
function Sh.Menu(owner, spell)
	local API = ns.API
	if not (owner and spell and API and API.Menu) then return end
	local on = Sh.IsFavorite(spell)
	API.Menu(owner, { "fav" }, { fav = on and L["Remove Favorite"] or L["Set Favorite"] }, nil, function()
		-- (A list row: it keeps showing this recipe as the Favorites shelf comes or goes above it.)
		local List = ns.WinList
		-- (Held for the change the menu offered, `not on` as it read when the menu opened: nothing is
		-- held when the favorite already reads so, set meanwhile from another window.)
		if rawget(owner, "listRow") and List and List.Hold then List.Hold(owner, spell, not on) end
		Sh.SetFavorite(spell, not on)
	end, 160, { atCursor = true })
end

function Sh.Changed()
	if ns.WinList then ns.WinList.Dirty() end
	-- (Drawn once a burst, as the list's other updates: Core.lua's ChangedSoon.)
	local draw = ns.ChangedSoon or ns.Changed
	if ns.state and ns.state.mode == "win" and draw then draw() end
	-- (A controller's menu-right on the row now says the other word: Window.lua's padKeys.)
	-- (Asked once the list is drawn again, so it is worked out for the recipe the row shows then:
	-- WindowList.lua's List.HintsAfter. Nothing to draw: at once.)
	local win = ns.Win and ns.Win.win
	if not (win and ns.Pad and ns.Pad.Hints) then return end
	local List = ns.WinList
	if ns.state and ns.state.mode == "win" and draw and List and List.HintsAfter then
		List.HintsAfter(win)
	else
		ns.Pad.Hints(win)
	end
end

-- The game says a favorite changed (from its window, Daylight UI's, or ours): the list again, and a
-- list row's hold for that recipe is answered (WindowList.lua's List.Heard).
-- (TradeSkillUIDocumentation.lua:1359, forever: payload isFavorite, recipeSpellID. pcall: an event
-- the client doesn't know raises.)
-- (Drawn from the next frame: the game's flag may read the new value only then. Blizzard does the
-- same after this event: Blizzard_ProfessionsCrafterOrderPage.lua:373-375, forever, RunNextFrame.
-- A draw already due this frame would show the old list: R4-HOLD-heard-nextframe-regression.)
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "TRADE_SKILL_FAVORITES_CHANGED")
events:SetScript("OnEvent", function(_, _, _, spell)
	if ns.WinList and ns.WinList.Heard then ns.WinList.Heard(spell) end
	C_Timer.After(0, Sh.Changed)
end)

-- ---------------------------------------------------------------------------------------------
-- Where a recipe goes
-- ---------------------------------------------------------------------------------------------

local catInfo = {}        -- category -> { name, order } (the game's GetCategoryInfo, kept once named)

-- (Kept only once the game names it: asked for a profession that isn't open (an alt's page) it may
-- give nothing, and a nameless answer kept would read "Other" on every header once that
-- profession is opened, until a reload. Unnamed, it is asked again next time.)
local function CategoryInfo(id)
	local c = catInfo[id]
	if c then return c end
	local info = TS("GetCategoryInfo", id)
	c = {}
	if type(info) == "table" then
		c.name = type(info.name) == "string" and info.name ~= "" and info.name or nil
		c.order = type(info.uiOrder) == "number" and info.uiOrder or nil
	end
	if not c.order and type(ns.ShelfOrder) == "table" then c.order = ns.ShelfOrder[id] end
	if c.name then catInfo[id] = c end
	return c
end

-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return catInfo end, function(a) catInfo = a end, function() return {} end)
end

local function CategoryName(id)
	return CategoryInfo(id).name or L["Other"]
end

-- An armor type's name (the game's item subclass: Cloth, Leather, Mail, Plate).
local function ArmorName(sub)
	local I = rawget(_G, "C_Item")
	if type(I) == "table" and type(I.GetItemSubClassInfo) == "function" then
		local ok, name = pcall(I.GetItemSubClassInfo, 4, sub)
		if ok and type(name) == "string" and name ~= "" then return name end
	end
	return rawget(_G, "ARMOR") or "Armor"
end

-- A recipe's place: its leaf (key, name, rank inside its group), and its group (key, name, kind) or
-- nil. cat: its game category (GetRecipeInfo().categoryID).
function Sh.Place(spell, cat)
	words = words or Words()
	local moved = type(ns.ShelfSpells) == "table" and ns.ShelfSpells[spell] or nil
	if type(moved) == "number" then cat = moved end
	if type(moved) == "string" then
		local home, kind = moved:match("^d:(%d+):(%a+)$")
		home = tonumber(home)
		if home and CURE_RANK[kind] then
			return { key = moved, name = words.cure[kind], rank = CURE_RANK[kind], cat = home },
				{ key = "g:" .. home, name = CategoryName(home), cat = home }
		end
	end
	if not cat or cat == 0 then return { key = "0", name = L["Other"], cat = nil } end
	local kind = type(ns.ShelfCats) == "table" and ns.ShelfCats[cat] or nil
	if kind == "w" then
		return { key = tostring(cat), name = CategoryName(cat), cat = cat }, { key = "g:weapons", name = L["Weapons"] }
	end
	local sub, slot
	if type(kind) == "string" then sub, slot = kind:match("^a:(%d+):(%d+)$") end
	sub, slot = tonumber(sub), tonumber(slot)
	if sub and slot and SLOT_RANK[slot] then
		return { key = "a:" .. sub .. ":" .. slot, name = words.slot[slot], rank = SLOT_RANK[slot], cat = cat },
			{ key = "g:armor:" .. sub, name = ArmorName(sub), armor = sub }
	end
	return { key = tostring(cat), name = CategoryName(cat), cat = cat }
end

-- A recipe's game category without asking the game (an alt's recipes): the data's, nil without it.
function Sh.CategoryOf(spell)
	local fix = type(ns.ShelfSpellCats) == "table" and ns.ShelfSpellCats[spell] or nil
	if fix then return fix end
	local r = type(ns.Recipes) == "table" and ns.Recipes[spell] or nil
	local cat = type(r) == "table" and tonumber(r[6]) or nil
	return cat and cat > 0 and cat or nil
end

-- ---------------------------------------------------------------------------------------------
-- The list
-- ---------------------------------------------------------------------------------------------

local function NameLess(a, b)
	if ns.NameLess then return ns.NameLess(a, b) end
	return a < b
end

-- The game's order inside a category, difficulty left out: highest skill, item level, name.
local function RecipeLess(a, b)
	local ta, tb = a.trivial or 0, b.trivial or 0
	if ta ~= tb then return ta > tb end
	local ia, ib = a.ilvl or 0, b.ilvl or 0
	if ia ~= ib then return ia > ib end
	if a.name ~= b.name then return NameLess(a.name or "", b.name or "") end
	return (a.spell or 0) < (b.spell or 0)
end

local function ShelfLess(a, b)
	if a.order ~= b.order then return a.order < b.order end
	if a.name ~= b.name then return NameLess(a.name or "", b.name or "") end
	return a.key < b.key
end

-- A fold's saved key. Folds are kept for the whole account (DaylightRecipesDB.win.folded): a key
-- made of a category's number (its leaf, "g:<category>", "d:<category>:<cure>") belongs to one
-- profession, as every key did in 5.2.0; the shelves 5.3.0 made that are no category's (Favorites,
-- an armor type, a slot, Weapons) are the same words in several professions (Blacksmithing's and
-- Leatherworking's Mail > Feet), so they are saved under the profession too: "<line>/<key>".
-- ("0", Other, stays as it was in 5.2.0.) line nil: the key as it is.
local function FoldKey(key, line)
	if not line or key:match("^%d+$") or key:match("^g:%d+$") or key:match("^d:%d+:") then return key end
	return tostring(line) .. "/" .. key
end
Sh.FoldKey = FoldKey

-- rows: the recipes the list keeps (after search and filters), each { spell, name, catID, trivial,
-- ilvl, fav, ... }: the row WindowList draws. opts: folded (saved key -> true), searching, favorites
-- (show the Favorites shelf), line (the profession: its folds kept apart, FoldKey). Returns the
-- entries in order: a header is { cat = key, fk = its saved fold key, name, fold, n, depth, group }, a recipe its row (depth set), a favorite's copy { ..., depth = 0, copy = true }.
function Sh.Arrange(rows, opts)
	opts = opts or {}
	words = Words()
	local folded = type(opts.folded) == "table" and opts.folded or {}
	local searching = opts.searching == true
	local line = opts.line
	local leaves, groups, tops = {}, {}, {}
	local seen = 0
	local favs = {}
	for _, row in ipairs(rows) do
		local leaf, group = Sh.Place(row.spell, row.catID)
		local l = leaves[leaf.key]
		if not l then
			seen = seen + 1
			local order
			if leaf.cat then order = CategoryInfo(leaf.cat).order end
			if leaf.key == "0" then order = LAST end
			l = { key = leaf.key, name = leaf.name, rank = leaf.rank, order = order or (1e6 + seen),
				list = {}, group = group and group.key or nil, old = {} }
			leaves[leaf.key] = l
			if group then
				local g = groups[group.key]
				if not g then
					g = { key = group.key, name = group.name, armor = group.armor, leaves = {}, order = l.order, isGroup = true,
						old = group.cat and { [tostring(group.cat)] = true } or {} }
					groups[group.key] = g
					tops[#tops + 1] = g
				end
				g.leaves[#g.leaves + 1] = l
				if l.order < g.order then g.order = l.order end
				if group.cat then
					-- (A category split into leaves stands where the category stood.)
					local own = CategoryInfo(group.cat).order
					if own then g.order = own end
				end
			else
				tops[#tops + 1] = l
			end
		end
		-- (The key this recipe's category folded under before 5.3.0, where its leaf's key is new.)
		-- (A split category's group carries it instead: the curatives.)
		if leaf.cat and leaf.key ~= tostring(leaf.cat) and not (group and group.cat) then l.old[tostring(leaf.cat)] = true end
		l.list[#l.list + 1] = row
		if opts.favorites and not searching and row.fav then favs[#favs + 1] = row end
	end
	-- (The armor types together, where the first of them stands, in type order: Cloth, Leather, Mail, Plate.)
	local armorAt
	for _, g in pairs(groups) do
		if g.armor and (not armorAt or g.order < armorAt) then armorAt = g.order end
	end
	for _, g in pairs(groups) do
		if g.armor then g.order = armorAt + g.armor / 100 end
	end
	-- A fold saved before 5.3.0 under a category's number, where that category now stands under a
	-- new key (armor by type and slot, the curatives' group): moved to the new key once, in the
	-- saved folds, so it folds the same shelf and opens again with a click on it.
	local moved = {}
	local function Carry(t)
		for old in pairs(t.old) do
			if folded[old] and not leaves[old] then
				folded[FoldKey(t.key, line)] = true
				moved[old] = true
			end
		end
	end
	for _, l in pairs(leaves) do Carry(l) end
	for _, g in pairs(groups) do Carry(g) end
	for old in pairs(moved) do folded[old] = nil end
	table.sort(tops, ShelfLess)
	local out = {}
	local function Recipes(list, depth)
		table.sort(list, RecipeLess)
		for _, row in ipairs(list) do
			row.depth = depth
			out[#out + 1] = row
		end
	end
	local function Leaf(l, depth)
		local fk = FoldKey(l.key, line)
		local fold = folded[fk] and not searching
		out[#out + 1] = { cat = l.key, fk = fk, name = l.name, fold = fold and true or false, n = #l.list, depth = depth }
		if not fold then Recipes(l.list, depth) end
	end
	if #favs > 0 then
		local fk = FoldKey(Sh.FAV, line)
		local fold = folded[fk] and true or false
		out[#out + 1] = { cat = Sh.FAV, fk = fk, name = L["Favorites"], fold = fold, n = #favs, depth = 0 }
		if not fold then
			local copies = {}
			for i, row in ipairs(favs) do
				local c = {}
				for k, v in pairs(row) do c[k] = v end
				c.copy = true
				copies[i] = c
			end
			Recipes(copies, 0)
		end
	end
	for _, t in ipairs(tops) do
		if t.isGroup then
			local n = 0
			for _, l in ipairs(t.leaves) do n = n + #l.list end
			local fk = FoldKey(t.key, line)
			local fold = folded[fk] and not searching
			out[#out + 1] = { cat = t.key, fk = fk, name = t.name, fold = fold and true or false, n = n, depth = 0, group = true }
			if not fold then
				table.sort(t.leaves, function(a, b)
					if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) < (b.rank or 0) end
					return ShelfLess(a, b)
				end)
				for _, l in ipairs(t.leaves) do Leaf(l, 1) end
			end
		else
			Leaf(t, 0)
		end
	end
	return out
end

-- Whether a header of Arrange's list has no name from the game (GetCategoryInfo gave none: asked
-- for a profession that isn't open, it may not answer).
function Sh.Unnamed(out)
	for _, e in ipairs(out) do
		local id = e.cat and tonumber(e.cat:match("^(%d+)$") or e.cat:match("^g:(%d+)$"))
		if id and id > 0 and not CategoryInfo(id).name then return true end
	end
	return false
end

-- (Tests: the category cache, emptied between cases.)
function Sh.Forget() wipe(catInfo) end
