-- A recipe item's Known By and Can Learn lines (Tips.lua) and the names in them (Store.lua): every
-- character in full, first and last name (on this client characters can share a first name), a
-- record saved with the first name alone takes the full one, a hidden (secret) name is never
-- written, and Known By says "No Character Knows It" when no one on the account knows the recipe.
-- Store.lua and Tips.lua themselves, loaded over this test's own saved table and game facts.
-- luacheck: globals UnitGUID UnitName UnitClass GetRealmName issecretvalue GetProfessions GetProfessionInfo C_Spell
-- luacheck: read globals T LoadGloweyLib
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local L = setmetatable({}, { __index = function(_, k) return k end })

local W = { guid = "Player-1-0001", first = "Aria", last = "Brightwater", secret = false }
UnitGUID = function() return W.guid end
UnitName = function() return W.first, W.last end
UnitClass = function() return "Mage", "MAGE" end
GetRealmName = function() return "" end
issecretvalue = function(v) return W.secret and v ~= nil end
GetProfessions = function() return 1 end
GetProfessionInfo = function() return "Tailoring", nil, 100, 300, nil, nil, 197 end

local SPELL, ITEM = 5000, 6000
local function Ns()
	local ns = { ok = true, L = L, Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end, state = {} }
	ns.Recipes = { [SPELL] = { 197, { 50, 60, 70, 80 }, {}, nil, ITEM } }
	ns.Faction = function() return "H" end
	ns.Get = function() return true end
	ns.Print = function() end
	ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
	return ns
end
local function LoadStore(ns)
	LoadGloweyLib(ns)
	assert(loadfile(ROOT .. "/Store.lua"))("DaylightRecipes", ns)
	return ns.Store
end
local function Profile(chars)
	return { version = 2, account = {}, chars = chars or {}, prices = {}, vendors = {} }
end

T.case("this character's record keeps its first and last name", function()
	DaylightRecipesDB = Profile()
	W.first, W.last, W.secret = "Aria", "Brightwater", false
	local Store = LoadStore(Ns())
	T.eq(Store.Char().name, "Aria Brightwater", "a new record: the full name")
	-- No last name (another client, or none set): the first name alone.
	DaylightRecipesDB = Profile()
	W.first, W.last = "Glowey", nil
	Store = LoadStore(Ns())
	T.eq(Store.Char().name, "Glowey", "no last name: the one name")
end)

T.case("a record saved with the first name alone takes the full name", function()
	DaylightRecipesDB = Profile({ [W.guid] = { name = "Aria", named = true, faction = "H", class = "MAGE",
		prof = {}, known = {}, bags = {}, bank = {}, mail = {} } })
	W.first, W.last, W.secret = "Aria", "Brightwater", false
	local Store = LoadStore(Ns())
	local before = Store.version
	T.eq(Store.Char().name, "Aria Brightwater", "the full name now")
	T.ok(Store.version > before, "and what is kept from the names is made again")
	-- Hidden by the game: nothing written, the saved name stays.
	DaylightRecipesDB = Profile({ [W.guid] = { name = "Aria", named = true, faction = "H", class = "MAGE",
		prof = {}, known = {}, bags = {}, bank = {}, mail = {} } })
	W.secret = true
	Store = LoadStore(Ns())
	T.eq(Store.Char().name, "Aria", "a secret name: the saved one stays")
	W.secret = false
end)

-- Tips.lua's item lines, as DaylightUI's tooltip asks for them.
local function Lines(ns, learn)
	local login, itemLines
	ns.API = { Colors = function() return nil end }
	ns.me = { On = function(_, fn) login = fn end, AddTooltipLines = function(_, fn) itemLines = fn end }
	ns.Learn = learn
	assert(loadfile(ROOT .. "/Tips.lua"))("DaylightRecipes", ns)
	login()
	local got = {}
	itemLines({ Line = function(left, right) got[left] = right end }, { itemID = ITEM })
	return got
end
local function Known(name, class)
	return { name = name, named = true, faction = "H", class = class, prof = { [197] = { skill = 100 } },
		known = { [197] = { [SPELL] = true } }, bags = {}, bank = {}, mail = {} }
end
local plainLearn = function(list)
	return { For = function() return { list = list, need = 50 } end, ClassName = function(e) return e.name end }
end

T.case("Known By: every name in full; None of your characters know it when no one knows it", function()
	W.first, W.last, W.secret = "Aria", "Brightwater", false
	DaylightRecipesDB = Profile({
		[W.guid] = Known("Aria Brightwater", "MAGE"),
		["Player-1-0002"] = Known("Aria Stonefield", "PRIEST"),
	})
	local ns = Ns()
	LoadStore(ns)
	local got = Lines(ns, plainLearn({}))
	T.eq(got["Known By"], "Aria Brightwater, Aria Stonefield", "two Arias, told apart by their last names")
	DaylightRecipesDB = Profile({ [W.guid] = { name = "Aria Brightwater", named = true, faction = "H",
		prof = { [197] = { skill = 100 } }, known = { [197] = {} }, bags = {}, bank = {}, mail = {} } })
	ns = Ns()
	LoadStore(ns)
	got = Lines(ns, plainLearn({}))
	T.eq(got["Known By"], "No Character Knows It", "no one knows it")
end)

T.case("Can Learn: two-word names in full, long lists folded into +N more", function()
	DaylightRecipesDB = Profile({ [W.guid] = { name = "Aria Brightwater", named = true, faction = "H",
		prof = { [197] = { skill = 100 } }, known = { [197] = {} }, bags = {}, bank = {}, mail = {} } })
	local ns = Ns()
	LoadStore(ns)
	local got = Lines(ns, plainLearn({
		{ name = "Aria Brightwater", knows = false, short = 0 },
		{ name = "Aria Stonefield", knows = false, short = 0 },
	}))
	T.eq(got["Can Learn"], "Aria Brightwater, Aria Stonefield", "both in full")
	-- Four long names: three would make a very wide line, so the rest are counted instead.
	ns = Ns()
	LoadStore(ns)
	got = Lines(ns, plainLearn({
		{ name = "Bartholomew Longfellow", knows = false, short = 0 },
		{ name = "Constantine Whitmore", knows = false, short = 0 },
		{ name = "Aria Brightwater", knows = false, short = 0 },
		{ name = "Aria Stonefield", knows = false, short = 0 },
	}))
	T.eq(got["Can Learn"], "Bartholomew Longfellow, Constantine Whitmore " .. L["+%d More"]:format(2), "two shown, two counted")
	-- Class colors don't count toward the width.
	ns = Ns()
	LoadStore(ns)
	got = Lines(ns, { For = function() return { list = {
		{ name = "Aria Brightwater", knows = false, short = 0 },
		{ name = "Aria Stonefield", knows = false, short = 0 },
		{ name = "Ann Lee", knows = false, short = 0 },
	}, need = 50 } end, ClassName = function(e) return "|cff3fc7eb" .. e.name .. "|r" end })
	T.eq(got["Can Learn"], "|cff3fc7ebAria Brightwater|r, |cff3fc7ebAria Stonefield|r, |cff3fc7ebAnn Lee|r", "three colored names fit")
end)

-- ROW OR SENTENCE (Tips.Put). Daylight UI's Rich card keeps a row's value whole at its right edge
-- and cuts the label: a loot list wider than a node's 210-wide card ran out past its left edge (a
-- Tin Vein, in play). Too long for the row: the label alone, the value as a wrapped sentence.
T.case("a value too wide for the card's row goes under its label as a sentence", function()
	DaylightRecipesDB = Profile()
	local ns = Ns()
	LoadStore(ns)
	local setting
	Lines(ns, plainLearn({}))
	ns.API.GetSetting = function(scope, key) if scope == "Tooltip" and key == "cardWidth" then return setting end end
	local Tips = ns.Tips
	local rows, texts
	local lines = {
		Row = function(l, v, c) rows[#rows + 1] = { l, v, c } end,
		Text = function(t, c) texts[#texts + 1] = { t, c } end,
	}
	local function put(kind, label, value)
		rows, texts = {}, {}
		Tips.Put(lines, kind, label, value, { 1, 0, 0 })
	end
	put("world", "Mining 1", "Tin Ore 100%")
	T.eq(#rows, 1, "short: one row"); T.eq(rows[1][2], "Tin Ore 100%", "the value beside its label"); T.eq(#texts, 0, "no sentence")
	put("world", "Mining 75", "Tin Ore 100%, Coarse Stone 44%, Moss Agate 1.0% +3 More")
	T.eq(#rows, 1, "the Tin Vein: the label's row"); T.eq(rows[1][2], "", "with no value beside it")
	T.eq(texts[1][1], "Tin Ore 100%, Coarse Stone 44%, Moss Agate 1.0% +3 More", "the list as a sentence")
	T.eq(texts[1][2][1], 1, "in the value's color")
	-- The card's own width: an item card is wider than a node's.
	local mid = "Blacksmithing 12, Engineering 8"
	T.ok(Tips.Fits("item", "Used In", mid), "fits an item card")
	T.ok(not Tips.Fits("world", "Used In", mid), "not a node's")
	-- The player's Card Width: turned down, less fits; up, more.
	local edge = "Bartholomew Longfellow, Aria"
	setting = 1
	T.ok(Tips.Fits("item", "Can Learn", edge), "fits at 1.0")
	setting = 0.8
	T.ok(not Tips.Fits("item", "Can Learn", edge), "not at 0.8")
	setting = 0.5
	T.ok(not Tips.Fits("item", "Can Learn", edge), "below 0.8 is read as 0.8")
	setting = nil
	-- An older Daylight UI with no lines.Text: the row, as before.
	rows = {}
	Tips.Put({ Row = function(l, v) rows[#rows + 1] = { l, v } end }, "world", "Mining 75", "Tin Ore 100%, Coarse Stone 44%, Moss Agate 1.0%")
	T.eq(rows[1][2], "Tin Ore 100%, Coarse Stone 44%, Moss Agate 1.0%", "no Text: kept in the row")
end)

T.case("a profession's icon by its skill line, an alt's too", function()
	DaylightRecipesDB = Profile()
	local ns = Ns()
	LoadStore(ns)
	Lines(ns, plainLearn({}))
	local Tips = ns.Tips
	local was = rawget(_G, "C_Spell")
	C_Spell = { GetSpellTexture = function(id) return id == 3908 and 136249 or nil end }
	T.eq(Tips.LineIcon(197), 136249, "Tailoring: its spell's icon")
	ns.Ask = function(fn, line) if fn == "GetTradeSkillTexture" and line == 999 then return 4620 end end
	T.eq(Tips.LineIcon(999), 4620, "a line with no spell: the game's icon for it")
	T.eq(Tips.LineIcon(nil), nil, "no line: none")
	C_Spell = was
end)

DaylightRecipesDB = nil
return T.done()
