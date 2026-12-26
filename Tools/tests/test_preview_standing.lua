-- P3-4 (DDS-15, batch 20261220-222224-812760): the Reputation fold's "Now <standing>" in New Layout (Preview), read
-- through the real Where.lua (Where.Faction: C_Reputation.GetFactionDataByID in a pcall, FactionData.reaction kept only
-- when it is a number above 0) and the real RoutePage.lua (VendorRepRows). Shipped data: 254134 at Dala Fairmaw 256629,
-- VendorFaction Barkskin Burrow 2747 recorded at Unfriendly, FactionStart -3400 (EGLink.lua).
-- Cases: the reputation API absent; an answer of nil, an empty record, a record with a name only, reaction 0, an API
-- that throws (each: no standing claimed, the start and its shortfall said); a genuine recorded Neutral; every recorded
-- standing Hated..Exalted (each said as itself). What the real client answers for a faction the player has never met
-- is NOT settled here: no file in the workspace holds it (pending client evidence, DDS-15 P3-4); these cases pin what
-- the page does with each possible answer, and that nothing turns a missing answer into a standing.
-- The standing words are stand-ins for the game's FACTION_STANDING_LABEL1..8 (GlobalStrings), set below.
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
-- luacheck: globals C_Reputation FACTION_STANDING_LABEL1 FACTION_STANDING_LABEL2 FACTION_STANDING_LABEL3
-- luacheck: globals FACTION_STANDING_LABEL4 FACTION_STANDING_LABEL5 FACTION_STANDING_LABEL6 FACTION_STANDING_LABEL7
-- luacheck: globals FACTION_STANDING_LABEL8
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local PATTERN, DALA, FACTION, SPELL = 254134, 256629, 2747, 1257492
local WORDS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
for i, word in ipairs(WORDS) do _G["FACTION_STANDING_LABEL" .. i] = word end

local w = RW.World{ line = 197, skill = 290, max = 300 }
local ns = w.ns
local REP = C_Reputation

local function Plan()
	local learn = { how = "vendor", item = PATTERN, npcs = { DALA }, words = "10 Deadwood Tribal Beads" }
	local st = { spell = SPELL, from = 290, to = 300, crafts = 10, sure = true, perPoint = 0, learn = learn,
		perCraft = { mats = {}, cost = 0, exact = true, unpriced = {}, old = {} },
		all = { cost = 0, exact = true, toBuy = 0, need = {}, have = {}, gather = {} } }
	return { line = 197, skill = 290, cap = 300, target = 300, mode = "buy", solvedAt = 1, steps = { st }, visits = {},
		ranks = {}, total = { cost = 0, training = 0, patterns = 0, unpriced = 0, old = 0, exact = true, toSkill = 300,
		toBuy = 0, unpricedItems = {}, oldItems = {} } }
end

local function Page()
	local p = { ok = true, state = { mode = "win", line = 197, skill = 290, max = 300, linked = false } }
	LoadGloweyLib(p)
	PG.Load(p, "Locales/Locales.lua")
	PG.Doc(p)
	p.Doc.ItemName = function(id) return "Item " .. id, 1 end
	p.Get = function(k) return ({ newLayout = true, window = "recipes" })[k] end
	p.SpellName = function(id) return "Spell " .. id end
	p.Changed = function() end
	p.Tips = { LineName = function() return "Tailoring" end }
	p.Calc = { CostText = w.Calc.CostText, Money = function(c) return tostring(c) end, Vendor = function() return nil end,
		PriceInfo = function() return nil end, PlanCost = function() return nil, false, "none" end }
	p.Where = ns.Where
	p.Store = { Count = function() return { bags = 0, bank = 0, mail = 0 } end }
	p.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	for _, name in ipairs({ "RecipeVendorCosts", "CostItems", "CostCurrencies", "CostItemDrops", "CostItemSpenders",
		"VendorFaction", "FactionStart", "RepQuests", "PolestarRep" }) do p[name] = ns[name] end
	PG.Load(p, "RouteGuide.lua")
	PG.Route(p, { [197] = Plan() })
	PG.Load(p, "WindowPreview.lua")
	PG.Load(p, "RoutePage.lua")
	return p
end

-- The faction row, with the Reputation fold opened.
local function FactionRow()
	local p = Page()
	local d = PG.NewDoc()
	local ctx = {}
	ctx.redraw = function() d:Begin() p.RoutePage.Draw(d, ctx, 197) end
	ctx.redraw()
	local fold
	for _, e in ipairs(d.items) do if e.kind == "fold" and e.key == "ledger-get" then fold = e end end
	assert(fold, "no How to Get fold")
	fold.onClick()
	ctx.redraw()
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.sub and e.sub:find("Recorded Trading at", 1, true) then return e end
	end
end

local START = "Recorded Trading at Unfriendly · Starts Hostile (-3400): 400 Short of Unfriendly"

T.case("the data: Barkskin Burrow 2747, recorded Unfriendly, starts -3400", function()
	T.eq(ns.VendorFaction[DALA] and ns.VendorFaction[DALA][1], FACTION, "Dala's faction")
	T.eq(ns.VendorFaction[DALA][2], 3, "recorded at 3 (Unfriendly)")
	T.eq(ns.FactionStart[FACTION], -3400, "its start")
end)

for _, case in ipairs({
	{ "no C_Reputation", nil },
	{ "GetFactionDataByID absent", {} },
	{ "answers nil", { GetFactionDataByID = function() return nil end } },
	{ "answers an empty record", { GetFactionDataByID = function() return {} end } },
	{ "answers a name, no reaction", { GetFactionDataByID = function() return { name = "Barkskin Burrow" } end } },
	{ "answers reaction 0", { GetFactionDataByID = function() return { name = "Barkskin Burrow", reaction = 0 } end } },
	{ "answers a reaction that isn't a number", { GetFactionDataByID = function() return { name = "Barkskin Burrow", reaction = "4" } end } },
	{ "throws", { GetFactionDataByID = function() error("no faction") end } },
}) do
	T.case("no standing from the game (" .. case[1] .. "): none claimed, the start said", function()
		C_Reputation = case[2]
		local name, now = ns.Where.Faction(FACTION)
		T.eq(now, nil, "Where.Faction: no standing")
		T.ok(type(name) == "string" and name ~= "", "a name still: " .. tostring(name))
		local row = FactionRow()
		C_Reputation = REP
		T.ok(row ~= nil, "the faction row")
		T.eq(row and row.right, nil, "no Now <standing>")
		T.eq(row and row.sub, START, "the recorded standing and the start's shortfall")
	end)
end

T.case("a genuine recorded Neutral: Now Neutral, no start claimed", function()
	C_Reputation = { GetFactionDataByID = function(id) return id == FACTION and { name = "Barkskin Burrow", reaction = 4 } or nil end }
	local name, now = ns.Where.Faction(FACTION)
	local row = FactionRow()
	C_Reputation = REP
	T.eq(name, "Barkskin Burrow", "the game's name")
	T.eq(now, 4, "the game's standing")
	T.eq(row and row.left, "Barkskin Burrow", "the row names it")
	T.eq(row and row.right, "Now Neutral", "Now Neutral")
	T.eq(row and row.sub, "Recorded Trading at Unfriendly", "nothing said of the start")
end)

T.case("each recorded standing Hated..Exalted is said as itself", function()
	for r = 1, 8 do
		C_Reputation = { GetFactionDataByID = function() return { name = "Barkskin Burrow", reaction = r } end }
		local row = FactionRow()
		C_Reputation = REP
		T.eq(row and row.right, "Now " .. WORDS[r], "reaction " .. r)
		T.eq(row and row.sub, "Recorded Trading at Unfriendly", "reaction " .. r .. ": no start claimed")
	end
end)

C_Reputation = REP
return T.done()
