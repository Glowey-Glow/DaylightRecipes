-- The recipe list's shelves (Shelves.lua) over every profession's real recipes: the data addon's
-- tables (Data/Recipes.lua and Data/Client.lua: each recipe's game category, its 6th field) and its
-- Data/Shelves.lua (made by Tools/shelves.py from the game client's own tables). What the player
-- sees in the list, top to bottom: Favorites first (and not while searching), then the categories
-- in the game's order; armor by type, then slot in the paper doll's order; weapons together; the
-- re-filed recipes where their item says (Radiant Boots under Mail > Feet); food by Well Fed stat;
-- First Aid's curatives by what they cure; a fold saved under an old category key still folding it.
-- The client's GetCategoryInfo is stood in for by its own TradeSkillCategory order (uiOrder =
-- OrderIndex, as Data/Shelves.lua's ShelfOrder has it) and names "Cat <id>".
-- luacheck: globals C_TradeSkillUI C_Item wipe
-- luacheck: read globals T ERRORS LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/DaylightRecipes_Data/Data/Shelves.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "DaylightRecipes_Data/Data/Shelves.lua not found")

function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local ns = { ok = true, state = {} }
local FAV = {}             -- the game's favorites (C_TradeSkillUI.SetRecipeFavorite below)
local favCalls = 0
C_TradeSkillUI = {
	GetCategoryInfo = function(id)
		local order = ns.ShelfOrder and ns.ShelfOrder[id]
		if not order then return nil end
		return { categoryID = id, name = "Cat " .. id, uiOrder = order }
	end,
	GetRecipeInfo = function(id) return { recipeID = id, favorite = FAV[id] == true } end,
	IsRecipeFavorite = function(id) return FAV[id] == true end,
	SetRecipeFavorite = function(id, on)
		favCalls = favCalls + 1
		FAV[id] = on and true or nil
	end,
}
local SUB = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate" }
C_Item = C_Item or {}
C_Item.GetItemSubClassInfo = function(class, sub) if class == 4 then return SUB[sub] end end

local function load(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
load("DataLink.lua")
local toc = assert(io.open(ROOT .. "/DaylightRecipes_Data/DaylightRecipes_Data.toc", "r"))
for line in toc:lines() do
	local name = line:gsub("\r", ""):match("^Data[\\/](.+%.lua)$")
	if name then load("DaylightRecipes_Data/Data/" .. name) end
end
toc:close()
load("Shelves.lua")
local Sh = assert(ns.Shelves, "Shelves.lua makes ns.Shelves")
local L = ns.L

-- Every recipe's skill line and game category, as GetRecipeInfo().categoryID gives it in game
-- (shelves_fixture.lua: SkillLineAbility, written by the same script).
local FIXTURE = dofile(ROOT .. "/Tools/tests/shelves_fixture.lua")

-- A profession's learned list: every recipe of skill line `line` in the data.
local function Rows(line)
	local rows = {}
	for spell, f in pairs(FIXTURE) do
		if f[1] == line then
			local r = ns.Recipes[spell]
			local names = ns.RecipeNames
			rows[#rows + 1] = { spell = spell, name = names and names[spell] or ("Spell " .. spell), catID = f[2],
				trivial = type(r) == "table" and type(r[2]) == "table" and r[2][4] or 0, ilvl = 0 }
		end
	end
	return rows
end

-- The list as shown: { headers in order (depth 0 and 1), where = spell -> { leaf key, group key } }.
local function Shown(line, opts)
	local out = Sh.Arrange(Rows(line), opts or {})
	local tops, heads, where = {}, {}, {}
	local group, leaf
	for i, e in ipairs(out) do
		if e.cat then
			heads[#heads + 1] = e
			if e.depth == 0 then
				tops[#tops + 1] = e.cat
				group = e.group and e.cat or nil
				leaf = (not e.group) and e.cat or nil
			else
				leaf = e.cat
			end
		elseif not e.copy then
			where[e.spell] = { leaf = leaf, group = group, at = i }
		end
	end
	return { out = out, tops = tops, heads = heads, where = where }
end

local function Index(list, value)
	for i, v in ipairs(list) do if v == value then return i end end
end

local function Children(shown, groupKey)
	local kids, inside = {}, false
	for _, e in ipairs(shown.heads) do
		if e.depth == 0 then inside = e.cat == groupKey
		elseif inside then kids[#kids + 1] = e.cat end
	end
	return kids
end

local function Join(list) return table.concat(list, ",") end
local SLOTS = function(sub)
	local t = {}
	for _, slot in ipairs({ 1, 3, 5, 9, 10, 6, 7, 8 }) do t[#t + 1] = "a:" .. sub .. ":" .. slot end
	return Join(t)
end

T.case("every recipe in the data has a game category (but Basic Campfire)", function()
	local none = {}
	for spell, f in pairs(FIXTURE) do
		if f[2] <= 0 then none[#none + 1] = spell end
		T.ok(ns.Recipes[spell] ~= nil, "a recipe of the data: " .. spell)
	end
	T.eq(Join(none), "818", "only Cooking's Basic Campfire has none")
end)

T.case("Blacksmithing: game order, Mail and Plate by slot, Weapons together", function()
	Sh.Forget()
	local s = Shown(164)
	T.eq(Join(s.tops), "2489,2459,2460,g:armor:3,g:armor:4,g:weapons,2486,2487,2488",
		"Camping, Reagents, Weapon Stones, Mail, Plate, Weapons, Shields, Miscellaneous, Inert Enchanting Rods")
	T.eq(Join(Children(s, "g:armor:3")), SLOTS(3), "Mail: Head to Feet in the paper doll's order")
	T.eq(Join(Children(s, "g:armor:4")), SLOTS(4), "Plate: the same")
	T.eq(Join(Children(s, "g:weapons")), "2477,2478,2479,2480,2481,2482,2483,2484,2485,2770",
		"Weapons: the game's weapon categories, in its order (uiOrder 190-270, Thrown 285)")
	T.eq(s.where[16656].leaf, "a:3:8", "Radiant Boots (mail) under Mail > Feet, not Plate Boots")
	T.eq(s.where[16656].group, "g:armor:3", "in the Mail group")
	local names = {}
	for _, e in ipairs(s.heads) do names[e.cat] = e.name end
	T.eq(names["g:armor:3"], "Mail", "the group named by the game's item subclass")
	T.eq(names["a:3:8"], L["Feet"], "a slot named by the game's INVTYPE string")
	T.eq(names["g:weapons"], L["Weapons"], "Weapons")
	T.eq(names["2459"], "Cat 2459", "a plain category keeps the game's own name")
end)

T.case("Leatherworking: Leather then Mail, Cloaks on their own, Might of the Timbermaw a belt", function()
	Sh.Forget()
	local s = Shown(165)
	local l, m, c = Index(s.tops, "g:armor:2"), Index(s.tops, "g:armor:3"), Index(s.tops, "2552")
	T.ok(l and m and l + 1 == m, "Leather, then Mail, together")
	T.ok(c and c < l, "Cloaks a category of their own, before the armor")
	T.eq(Join(Children(s, "g:armor:2")), SLOTS(2), "Leather by slot")
	T.eq(s.where[23703].leaf, "a:2:6", "Might of the Timbermaw under Leather > Waist")
	T.eq(s.where[10520].leaf, "a:2:5", "Big Voodoo Robe (a robe) under Chest")
	T.eq(s.where[44953].leaf, "a:2:8", "Winter Boots (cosmetic) stay in their game category: Leather > Feet")
end)

T.case("Tailoring: one Cloth group, by slot", function()
	Sh.Forget()
	local s = Shown(197)
	T.ok(Index(s.tops, "g:armor:1"), "the Cloth group")
	T.ok(not Index(s.tops, "g:armor:2"), "no other armor type")
	T.eq(Join(Children(s, "g:armor:1")), SLOTS(1), "Cloth by slot")
end)

T.case("Engineering: no groups, the two helmets in their own type's category", function()
	Sh.Forget()
	local s = Shown(202)
	for _, k in ipairs(s.tops) do T.ok(not k:find("^g:"), "no group header: " .. k) end
	T.eq(s.where[12717].leaf, "2524", "Goblin Mining Helmet (mail) under Mail Headgear")
	T.eq(s.where[24357].leaf, "2523", "Bloodvine Lens (leather) under Leather Headgear")
end)

T.case("Enchanting: Staves and Wands under Weapons", function()
	Sh.Forget()
	local s = Shown(333)
	T.eq(Join(Children(s, "g:weapons")), "2511,2512", "Staves, Wands")
end)

T.case("Cooking: food by its Well Fed stat; Basic Campfire last", function()
	Sh.Forget()
	local s = Shown(185)
	for _, k in ipairs(s.tops) do T.ok(not k:find("^g:"), "no group header: " .. k) end
	for _, spell in ipairs({ 3400, 6412, 15863, 15865, 21175, 25659 }) do
		T.eq(s.where[spell].leaf, "2640", "Well Fed Stamina under Stamina Food: " .. spell)
	end
	T.eq(s.where[1270635] and s.where[1270635].leaf, "2635", "Pincer Bites (Intellect) under Intellect Food")
	T.eq(s.tops[#s.tops], "0", "Other (Basic Campfire, no category) last")
	T.eq(s.heads[#s.heads].name, L["Other"], "named Other")
end)

T.case("First Aid: Curatives split by what they cure", function()
	Sh.Forget()
	local s = Shown(129)
	T.ok(Index(s.tops, "g:2533"), "Curatives a group")
	T.eq(Join(Children(s, "g:2533")), "d:2533:poison,d:2533:disease,d:2533:bleed", "Anti-Venoms, Poultices, Tourniquets")
	local names = {}
	for _, e in ipairs(s.heads) do names[e.cat] = e.name end
	T.eq(names["d:2533:poison"], L["Anti-Venoms"], "Anti-Venoms")
	T.eq(names["d:2533:bleed"], L["Tourniquets"], "Tourniquets")
	T.eq(s.where[7934].leaf, "d:2533:poison", "Anti-Venom")
	T.eq(s.where[1259347].leaf, "d:2533:bleed", "Woolen Tourniquet")
end)

T.case("Alchemy, Mining, Poisons: the game's categories in its order", function()
	for _, line in ipairs({ 171, 186, 40 }) do
		Sh.Forget()
		local s = Shown(line)
		local last = -1
		for _, k in ipairs(s.tops) do
			T.ok(not k:find("^g:"), line .. ": no group header")
			local o = ns.ShelfOrder[tonumber(k)]
			T.ok(o and o >= last, line .. ": in uiOrder: " .. k)
			last = o or last
		end
	end
end)

T.case("inside a category: highest skill first, then name", function()
	Sh.Forget()
	local out = Sh.Arrange({
		{ spell = 1, name = "B", catID = 2459, trivial = 50 },
		{ spell = 2, name = "A", catID = 2459, trivial = 50 },
		{ spell = 3, name = "C", catID = 2459, trivial = 200 },
	}, {})
	T.eq(out[1].cat, "2459", "the category")
	T.eq(out[2].spell .. "," .. out[3].spell .. "," .. out[4].spell, "3,2,1", "200 first, then A before B")
end)

T.case("Favorites first, as copies; none while searching; folding", function()
	Sh.Forget()
	local rows = Rows(164)
	for _, r in ipairs(rows) do r.fav = r.spell == 16656 end
	local out = Sh.Arrange(rows, { favorites = true })
	T.eq(out[1].cat, Sh.FAV, "the Favorites header at the very top")
	T.eq(out[1].name, L["Favorites"], "named by the game's PROFESSIONS_CATEGORY_FAVORITE")
	T.eq(out[2].spell, 16656, "the favorite under it")
	T.ok(out[2].copy, "a copy")
	local again = 0
	for i = 3, #out do if out[i].spell == 16656 then again = again + 1 end end
	T.eq(again, 1, "still in its own category too")
	out = Sh.Arrange(rows, { favorites = true, searching = true })
	T.ok(out[1].cat ~= Sh.FAV, "searching: no Favorites")
	out = Sh.Arrange(rows, { favorites = true, folded = { fav = true } })
	T.ok(out[1].cat == Sh.FAV and out[1].fold and out[2].cat, "folded: the header, its count, no rows")
	T.eq(out[1].n, 1, "its count")
	out = Sh.Arrange(rows, { favorites = false })
	T.ok(out[1].cat ~= Sh.FAV, "not your own profession: no Favorites")
	for _, r in ipairs(rows) do r.fav = false end
	out = Sh.Arrange(rows, { favorites = true })
	T.ok(out[1].cat ~= Sh.FAV, "no favorite: no Favorites header")
end)

T.case("an old fold key still folds its category; a group folds its leaves", function()
	Sh.Forget()
	local out = Sh.Arrange(Rows(164), { folded = { ["2459"] = true, ["g:armor:4"] = true } })
	local reagents, plateLeaves, mailLeaves = nil, 0, 0
	for i, e in ipairs(out) do
		if e.cat == "2459" then reagents = i end
		if e.cat and e.cat:find("^a:4:") then plateLeaves = plateLeaves + 1 end
		if e.cat and e.cat:find("^a:3:") then mailLeaves = mailLeaves + 1 end
	end
	T.ok(reagents and out[reagents].fold and out[reagents + 1].cat, "Reagents ('2459', saved before 5.3.0) folded")
	T.eq(plateLeaves, 0, "Plate folded: its slots hidden")
	T.eq(mailLeaves, 8, "Mail open: its eight slots")
	out = Sh.Arrange(Rows(164), { folded = { ["2459"] = true }, searching = true })
	local shownIn = false
	for i, e in ipairs(out) do if e.cat == "2459" and out[i + 1] and out[i + 1].spell then shownIn = true end end
	T.ok(shownIn, "a search shows every match, folded or not")
end)

T.case("without the data addon: the game's categories, in its order", function()
	Sh.Forget()
	local cats, spells = ns.ShelfCats, ns.ShelfSpells
	ns.ShelfCats, ns.ShelfSpells = nil, nil
	local ok, err = pcall(function()
		local s = Shown(164)
		for _, k in ipairs(s.tops) do T.ok(not k:find("^[ga]:"), "no groups: " .. k) end
		T.eq(s.where[16656].leaf, "2476", "Radiant Boots in the game's Plate Boots")
		T.eq(s.tops[1], "2489", "Camping first (uiOrder 1)")
	end)
	ns.ShelfCats, ns.ShelfSpells = cats, spells
	assert(ok, err)
end)

T.case("favorites: the game's own call, or ours per character where it has none", function()
	FAV, favCalls = {}, 0
	T.ok(not Sh.IsFavorite(2660), "not yet")
	Sh.Toggle(2660)
	T.eq(favCalls, 1, "set through C_TradeSkillUI.SetRecipeFavorite")
	T.ok(Sh.IsFavorite(2660), "now a favorite (the game's flag)")
	Sh.SetFavorite(2660, false)
	T.ok(not Sh.IsFavorite(2660), "and not again")
	local set = C_TradeSkillUI.SetRecipeFavorite
	C_TradeSkillUI.SetRecipeFavorite = nil
	local mine = {}
	ns.Store = { Slot = function(key) if key == "favorites" then return mine end end }
	Sh.Toggle(2660)
	T.ok(mine[2660] == true and Sh.IsFavorite(2660), "no such call: kept in the character's own list")
	C_TradeSkillUI.SetRecipeFavorite = set
	ns.Store = nil
end)

T.case("an alt's recipes: every recipe's game category known without asking the game", function()
	local wrong = {}
	for spell, f in pairs(FIXTURE) do
		local want = f[2] > 0 and f[2] or nil
		if Sh.CategoryOf(spell) ~= want then wrong[#wrong + 1] = spell end
	end
	T.eq(#wrong, 0, "Data/Shelves.lua's ShelfSpellCats and the recipe rows agree with SkillLineAbility: " .. Join(wrong))
	T.eq(Sh.CategoryOf(16656), 2476, "Radiant Boots: Plate Boots (Data/Client.lua's row says 0)")
	Sh.Forget()
	local out = Sh.Arrange(Rows(164), {})
	T.ok(not Sh.Unnamed(out), "the game names every category (GetCategoryInfo answers)")
	local real = C_TradeSkillUI.GetCategoryInfo
	C_TradeSkillUI.GetCategoryInfo = function() return nil end
	Sh.Forget()
	out = Sh.Arrange(Rows(164), {})
	local unnamed = Sh.Unnamed(out)
	C_TradeSkillUI.GetCategoryInfo = real
	Sh.Forget()
	T.ok(unnamed, "it names none (another profession open): said, so the alt page keeps its list by name")
end)

T.case("an alt's page asked first: the open profession's headers still named (no nameless answer kept)", function()
	-- (R4-CAT-1: the game names no category of a profession that isn't open; an alt's page asked
	-- first must not leave the player's own list reading "Other" until a reload.)
	Sh.Forget()
	local real = C_TradeSkillUI.GetCategoryInfo
	C_TradeSkillUI.GetCategoryInfo = function() return nil end
	local alt = Sh.Arrange(Rows(164), {})
	local unnamed = Sh.Unnamed(alt)
	C_TradeSkillUI.GetCategoryInfo = real
	T.ok(unnamed, "the alt page: no names (kept as its list by name)")
	local s = Shown(164)
	local names = {}
	for _, e in ipairs(s.heads) do names[e.cat] = e.name end
	T.eq(names["2459"], "Cat 2459", "Blacksmithing opened after it: Reagents reads the game's name")
	T.eq(names["2486"], "Cat 2486", "and Shields")
	for _, e in ipairs(s.heads) do T.ok(e.name ~= L["Other"], "no header reads Other: " .. e.cat) end
	T.ok(not Sh.Unnamed(s.out), "every category named")
end)

T.case("a fold saved before 5.3.0 under a split category's number carries to its new shelf", function()
	Sh.Forget()
	local kind = ns.ShelfCats[2557]
	local sub, slot = kind:match("^a:(%d+):(%d+)$")
	local key = "a:" .. sub .. ":" .. slot
	local folded = { ["2557"] = true }
	local s = Shown(165, { folded = folded })
	local at
	for i, e in ipairs(s.out) do if e.cat == key then at = i end end
	T.ok(at and s.out[at].fold, "Leatherworking's Gloves ('2557', saved in 5.2.0) folded as " .. key)
	T.ok(at and not s.out[at + 1].spell, "its recipes hidden")
	T.ok(folded[key] == true and folded["2557"] == nil, "the saved fold moved to the new key, once")
	folded[key] = nil                 -- (a click on the header opens it)
	s = Shown(165, { folded = folded })
	for i, e in ipairs(s.out) do if e.cat == key then at = i end end
	T.ok(not s.out[at].fold and s.out[at + 1].spell, "opened with a click, it stays open")
	-- First Aid's Curatives ('2533'): the group folds, its leaves keep their own folds.
	folded = { ["2533"] = true }
	s = Shown(129, { folded = folded })
	local g
	for i, e in ipairs(s.out) do if e.cat == "g:2533" then g = i end end
	T.ok(g and s.out[g].fold, "Curatives ('2533') folded as its group")
	T.ok(folded["g:2533"] and folded["2533"] == nil and not folded["d:2533:poison"], "moved to the group only")
	-- A category that kept its key keeps its fold where it is.
	folded = { ["2459"] = true }
	Shown(164, { folded = folded })
	T.ok(folded["2459"] == true, "Reagents ('2459') unchanged")
end)

T.case("folds are each profession's own (one saved table for the whole account)", function()
	-- (R4-FOLD-cross-profession, T-FAV-FOLD-SHARED: DaylightRecipesDB.win.folded is one table;
	-- Blacksmithing's and Leatherworking's Mail > Feet, Blacksmithing's and Enchanting's Weapons,
	-- and every profession's Favorites are the same shelf words.)
	Sh.Forget()
	local function Head(s, key)
		for _, e in ipairs(s.out) do if e.cat == key then return e end end
	end
	local function Click(e, folded)          -- (WindowList.lua's header OnClick)
		local key = e.fk or e.cat
		folded[key] = not folded[key] or nil
	end
	local folded = {}
	local feet = "a:3:8"
	-- A 5.2.0 fold on Leatherworking's Mail Boots (2568) carried: Blacksmithing's Mail > Feet stays open.
	folded["2568"] = true
	local lw = Shown(165, { folded = folded, line = 165 })
	T.ok(Head(lw, feet) and Head(lw, feet).fold, "Leatherworking's Mail > Feet folded (carried from '2568')")
	local bs = Shown(164, { folded = folded, line = 164 })
	T.ok(Head(bs, feet) and not Head(bs, feet).fold, "Blacksmithing's Mail > Feet still open")
	-- A click on Blacksmithing's Weapons folds Blacksmithing's only, not Enchanting's.
	Click(Head(bs, "g:weapons"), folded)
	bs = Shown(164, { folded = folded, line = 164 })
	T.ok(Head(bs, "g:weapons").fold, "Blacksmithing's Weapons folded by its click")
	local en = Shown(333, { folded = folded, line = 333 })
	T.ok(Head(en, "g:weapons") and not Head(en, "g:weapons").fold, "Enchanting's Weapons still open")
	-- Favorites folded in Blacksmithing: Cooking's stay open.
	local rows = Rows(164)
	rows[1].fav = true
	local out = Sh.Arrange(rows, { favorites = true, folded = folded, line = 164 })
	Click(out[1], folded)
	out = Sh.Arrange(rows, { favorites = true, folded = folded, line = 164 })
	T.ok(out[1].cat == Sh.FAV and out[1].fold, "Blacksmithing's Favorites folded by its click")
	local cook = Rows(185)
	cook[1].fav = true
	out = Sh.Arrange(cook, { favorites = true, folded = folded, line = 185 })
	T.ok(out[1].cat == Sh.FAV and not out[1].fold, "Cooking's Favorites still open")
	-- A category's own number stays the key it was in 5.2.0 (one profession's).
	T.eq(Head(bs, "2459").fk, "2459", "Reagents keeps '2459'")
	T.eq(Sh.FoldKey("g:2533", 129), "g:2533", "a split category's group keeps its key")
end)

return T.done()
