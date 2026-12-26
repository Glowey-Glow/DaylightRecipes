-- The shipped candidate data (Glowey's Recipes: Data's EGLink.lua and Polestar.lua as DDS-07's tasks/07/transform.py
-- made them, batch 20261220-222224-812760) read by the real code, nothing injected: DDS-07's R2-a..R2-h and R3 (07.md
-- section 4), RouteData.PatternPrice's rule (director decision 2: the vendor's own price text wins over Polestar's
-- copper at the same vendor), Calc.CostText's currencies, and the Mooncloth Reagent Bag's Route page end to end in
-- New Layout (Preview): the beads on the step, the learn row and Patterns to 300, once, apart from gold; About 69
-- crafts; 1 in 30 at 299; the three creatures with their recorded counts (never a total or a rate); Beads for
-- Brerufa as a quest that takes beads (never a source); Barkskin Burrow recorded at Unfriendly, the start 400 short
-- of it, or the standing now when the game gives one; 19 quests, 5600 once each. 20253 asks Timbermaw Hold Friendly.
-- Phase 3 (DDS-09/10 D1-D8): drops, Also Spent On and Reputation in one closed fold "ledger-get"; each creature's and
-- the quest giver's zone from the data's map id (C_Map.GetMapInfo), the giver's spot; How to Get once at 780.
-- On copy v3p (old data, old code) these fail: tasks/06's copy of this file is run there and its log kept.
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib NS
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local BAG, PATTERN, DALA, BEADS = 1257492, 254134, 256629, 263439

local w = RW.World{ line = 197, skill = 295, max = 300 }
local ns, RD = w.ns, w.RD

T.case("R2-a, R2-b: 254134 at Dala Fairmaw is 10 Deadwood Tribal Beads, never gold", function()
	T.eq(ns.RecipeVendorCosts[PATTERN] and ns.RecipeVendorCosts[PATTERN][DALA], "10 Deadwood Tribal Beads", "R2-a: the data's text")
	local copper, who, words = RD.PatternPrice(PATTERN, { DALA })
	T.eq(copper, nil, "R2-b: no copper")
	T.eq(who, nil, "no vendor priced in gold")
	T.eq(words, "10 Deadwood Tribal Beads", "R2-b: the words")
end)

T.case("R2-c, R2-d: the text wins over Polestar's copper at the same vendor (director decision 2)", function()
	local ps = {}
	for _, s in ipairs(ns.PolestarSources[13517] or {}) do if s[1] == "v" then ps[s[2]] = s[3] end end
	T.eq(ps[DALA], 40000, "Polestar still holds 40000 copper for 13517 at Dala (left in place)")
	local copper, _, words = RD.PatternPrice(13517, { DALA })
	T.eq(copper, nil, "R2-c: 13517 no copper (was 40000)")
	T.eq(words, "10 Deadwood Tribal Beads", "R2-c: 10 Deadwood Tribal Beads")
	T.eq(ns.RecipeVendorCosts[274424][DALA], "10 Deadwood Tribal Beads", "R2-d: 274424's text")
	T.eq(ns.RecipeVendorCosts[274415][DALA], "5 Deadwood Tribal Beads", "R2-d: 274415's text")
	copper, _, words = RD.PatternPrice(274424, { DALA })
	T.ok(copper == nil and words == "10 Deadwood Tribal Beads", "R2-d: 274424 no copper (was 5000)")
	copper, _, words = RD.PatternPrice(274415, { DALA })
	T.ok(copper == nil and words == "5 Deadwood Tribal Beads", "R2-d: 274415 no copper (was 5000)")
end)

T.case("R2-e: independent sellers keep their own amounts (Gorhak 60, Molkar 15)", function()
	T.eq(ns.RecipeVendorCosts[274491][253139], "60 Carved Centaur Totem", "Gorhak 253139: 60")
	T.eq(ns.RecipeVendorCosts[274491][253140], "15 Carved Centaur Totem", "Molkar 253140: 15")
	local copper, _, words = RD.PatternPrice(274491, { 253139 })
	T.ok(copper == nil and words == "60 Carved Centaur Totem", "at Gorhak: 60 Totems, no copper: " .. tostring(words))
	copper, _, words = RD.PatternPrice(274491, { 253140 })
	T.ok(copper == nil and words == "15 Carved Centaur Totem", "at Molkar: 15 Totems, no copper: " .. tostring(words))
end)

-- (Final repairs, DDS-15 P3-2: with both sellers, the words are the lowest amount, whichever is listed first; a row
-- that names a vendor says that vendor's own amount. Ranking untouched: no vendor returned for words.)
local GORHAK, MOLKAR = 253139, 253140
T.case("P3-2: two sellers, two amounts: the lowest Totems without a vendor, each seller's own where one is named", function()
	T.eq(ns.RecipeVendorCosts[250979][GORHAK], "15 Carved Centaur Totem", "250979 at Gorhak: 15 (the data's)")
	T.eq(ns.RecipeVendorCosts[250979][MOLKAR], "60 Carved Centaur Totem", "250979 at Molkar: 60 (the data's)")
	for _, case in ipairs({ { 274491, { GORHAK, MOLKAR } }, { 274491, { MOLKAR, GORHAK } },
		{ 250979, { MOLKAR, GORHAK } }, { 250979, { GORHAK, MOLKAR } } }) do
		local copper, who, words = RD.PatternPrice(case[1], case[2])
		local tag = case[1] .. " sellers " .. table.concat(case[2], ",")
		T.eq(copper, nil, tag .. ": no copper")
		T.eq(who, nil, tag .. ": no vendor returned for words (LearnOf's order unchanged)")
		T.eq(words, "15 Carved Centaur Totem", tag .. ": the lowest, 15")
	end
	-- (The page: a learn row naming a seller says its own amount; with none named, the lowest and its seller.)
	local page = { ok = true, state = { mode = "win", line = 171, skill = 185, max = 300, linked = false } }
	LoadGloweyLib(page)
	PG.Load(page, "Locales/Locales.lua")
	PG.Doc(page)
	page.Calc = { CostText = w.Calc.CostText, Money = function(c) return tostring(c) end }
	page.RecipeVendorCosts, page.CostItems, page.CostCurrencies = ns.RecipeVendorCosts, ns.CostItems, ns.CostCurrencies
	page.Get = function() return nil end
	PG.Load(page, "WindowPreview.lua")
	PG.Load(page, "RoutePage.lua")
	local OC = page.RoutePage.OtherCost
	for _, pat in ipairs({ { 274491, MOLKAR, GORHAK }, { 250979, GORHAK, MOLKAR } }) do
		local item, cheap, dear = pat[1], pat[2], pat[3]
		local learn = { how = "vendor", item = item, npcs = { dear, cheap } }
		local at = OC(learn, dear)
		T.eq(at and at.text, "60 Carved Centaur Totem", item .. ": the named seller " .. dear .. "'s own 60")
		T.eq(at and at.npc, dear, item .. ": at that seller")
		at = OC(learn, cheap)
		T.eq(at and at.text, "15 Carved Centaur Totem", item .. ": the named seller " .. cheap .. "'s own 15")
		local low = OC(learn)
		T.eq(low and low.text, "15 Carved Centaur Totem", item .. ": none named: the lowest, 15")
		T.eq(low and low.npc, cheap, item .. ": and its seller " .. cheap)
		T.eq(low and low.amount, 15, item .. ": amount 15")
	end
	-- (One seller: its own, as before.)
	local one = OC({ how = "vendor", item = PATTERN, npcs = { DALA } })
	T.eq(one and one.text, "10 Deadwood Tribal Beads", "254134 at Dala: 10 beads, unchanged")
end)

T.case("R2-f: 40 Darkmoon Prize Ticket is a currency (515), never money", function()
	T.eq(ns.RecipeVendorCosts[22729][14828], "40 Darkmoon Prize Ticket", "the data's text")
	T.eq(ns.CostCurrencies["Darkmoon Prize Ticket"], 515, "currency 515")
	local text = w.Calc.CostText("40 Darkmoon Prize Ticket", 14828)
	T.eq(text, "40 Darkmoon Prize Ticket", "no game name: the data's English, the amount kept")
	T.ok(not text:find("|T", 1, true) and not text:find("[gsc]%s*$"), "no money text: " .. text)
	-- luacheck: globals C_CurrencyInfo (stood in for, then put back)
	local was = rawget(_G, "C_CurrencyInfo")
	local asked
	C_CurrencyInfo ={ GetCurrencyInfo = function(id) asked = id return { name = "Darkmoon-Preisticket" } end }
	T.eq(w.Calc.CostText("40 Darkmoon Prize Ticket", 14828), "40 Darkmoon-Preisticket", "the game's own name for it")
	T.eq(asked, 515, "asked by its currency id")
	T.eq(w.Calc.CostText("180 Merchant's Favor", 256732), "180 Darkmoon-Preisticket", "(the stand-in names every currency alike)")
	C_CurrencyInfo = was
	local copper, _, words = RD.PatternPrice(22729, { 14828 })
	T.ok(copper == nil and words == "40 Darkmoon Prize Ticket", "PatternPrice: no copper (was Polestar's 8000)")
end)

T.case("R2-g: gold rows stay gold; copper alternatives still win", function()
	T.eq(ns.RecipeVendorCosts[253665][4168], "150 copper", "253665 at 4168: 150 copper")
	T.eq(ns.RecipeVendorCosts[253665][2672], "150 copper", "the old 2672 row kept")
	for _, npc in ipairs({ 257006, 259962, 270780 }) do
		T.eq(ns.RecipeVendorCosts[21099][npc], "500 copper", "21099 at " .. npc .. ": 500 copper")
	end
	local copper, who = RD.PatternPrice(21099, { 259962 })
	T.ok(type(copper) == "number" and copper > 0, "a copper text is priced in gold")
	T.eq(who, 259962, "at that vendor")
	-- (Mixed sellers, the rule itself: a token text at one vendor, Polestar copper at another with no text. The
	-- copper one still wins: a real gold alternative. 274491's two Totem sellers with Dala's 13517 row borrowed as a
	-- seller with copper only: this case's own pattern, restored after.)
	local saved = ns.PolestarSources[274491]
	ns.PolestarSources[274491] = { { "v", 253139, 5000 }, { "v", 999001, 7000 } }
	copper, who = RD.PatternPrice(274491, { 253139, 999001 })
	T.eq(copper, 7000, "the copper seller without text: 7000")
	T.eq(who, 999001, "it is the one priced")
	ns.PolestarSources[274491] = saved
end)

T.case("R2-h: no literal Polestar 0 price; 254134's source carries none; every runtime 0 has a text there", function()
	local f = assert(io.open(ADDON_ROOT .. "/DaylightRecipes_Data/Data/Polestar.lua", "rb"))
	local src = f:read("*a")
	f:close()
	T.eq(src:find('{"v",%d+,0}'), nil, 'no {"v",npc,0} written in Polestar.lua')
	local s = ns.PolestarSources[PATTERN][1]
	T.ok(s[1] == "v" and s[2] == DALA and s[3] == nil, "254134: {\"v\",256629}, no price")
	local zeros, texts = 0, 0
	for pattern, list in pairs(ns.PolestarSources) do
		for _, e in ipairs(list) do
			if e[1] == "v" and e[3] == 0 then
				zeros = zeros + 1
				local t = ns.RecipeVendorCosts[pattern]
				if t and type(t[e[2]]) == "string" then texts = texts + 1 end
			end
		end
	end
	T.eq(zeros, 50, "50 runtime zeros (ForeverDB's, where a Favor text exists)")
	T.eq(texts, zeros, "every one has its text at that vendor")
end)

T.case("R3 and How to Get: the data rows read back", function()
	T.ok(ns.PolestarRep[20253][1] == 576 and ns.PolestarRep[20253][2] == 5, "20253: Timbermaw Hold, Friendly (1-based 5)")
	T.ok(ns.PolestarRep[19328][1] == 529 and ns.PolestarRep[19328][2] == 6, "19328 unchanged: Argent Dawn Honored")
	T.ok(ns.VendorFaction[DALA][1] == 2747 and ns.VendorFaction[DALA][2] == 3, "Dala: Barkskin Burrow, recorded at Unfriendly")
	T.eq(ns.FactionStart[2747], -3400, "Barkskin Burrow starts at -3400")
	local sum = 0
	for _, q in ipairs(ns.RepQuests[2747]) do sum = sum + q[2] end
	T.eq(#ns.RepQuests[2747], 19, "19 quests")
	T.eq(sum, 5600, "5600 once each")
	local npcs, seen = {}, 0
	for _, c in ipairs(ns.CostItemDrops[BEADS]) do npcs[c[1]] = true seen = seen + c.seen end
	T.ok(npcs[252063] and npcs[252096] and npcs[252116], "the three creatures")
	T.eq(seen, 8, "8 beads recorded")
	local sp = ns.CostItemSpenders[BEADS][1]
	T.ok(sp.quest == 93925 and sp.amount == 8 and sp.rep == 150, "93925 takes 8, gives +150")
	T.eq(ns.NpcFactions and ns.NpcFactions[DALA], nil, "Dala not in NpcFactions (the optional discount row not applied)")
end)

T.case("20253 (Pattern: Warbear Harness, Timbermaw's): the item asks Timbermaw Hold Friendly", function()
	-- (Its recipe, 19068, is taught by 15742 first (Recipes.lua [19068][5]); 20253 is the Timbermaw vendor's copy,
	-- read by item: Where.Rep, the Learn page's Reputation group (Where.lua:434-445, 816-818).)
	local rep = ns.Where.Rep(20253)
	T.ok(type(rep) == "table", "Where.Rep(20253) reads PolestarRep")
	T.eq(rep and rep.faction, 576, "Timbermaw Hold")
	T.eq(rep and rep.standing, 5, "Friendly")
	local page = { ok = true, state = { line = 165 } }
	LoadGloweyLib(page)
	PG.Load(page, "Locales/Locales.lua")
	PG.Doc(page)
	page.Get = function() return nil end
	page.Where = { Faction = function(id) return id == 576 and "Timbermaw Hold" or ("Faction " .. id) end,
		StandingName = function(st) return ({ [3] = "Unfriendly", [4] = "Neutral", [5] = "Friendly" })[st] end }
	PG.Load(page, "WindowPreview.lua")
	PG.Load(page, "RoutePage.lua")
	T.eq(page.RoutePage.RepNeed({ faction = rep.faction, standing = rep.standing }), "Needs Timbermaw Hold Friendly", "said as the route says it")
end)

-- ---- the Mooncloth Reagent Bag's page, the real route over the shipped data ------------------------------
local function Seed(world)
	for _, data in pairs(world.ns.Recipes) do
		if data[1] == world.line then
			for i = 1, #data[3], 2 do world.price[data[3][i]] = 50 + (data[3][i] * 7919 % 997) * 3 end
		end
	end
end
Seed(w)
local plan = w.Route.Solve(197)
local kept = ns.Route.Kept and ns.Route.Kept(197)

local function Page(o)
	o = o or {}
	local p = { ok = true, state = { mode = "win", line = 197, skill = 295, max = 300, linked = false } }
	LoadGloweyLib(p)
	PG.Load(p, "Locales/Locales.lua")
	PG.Doc(p)
	-- (No item names in this world (the mock's GetItemInfo makes "Item<id>"): an item not in the game's cache, as the
	-- page meets it first. The other cost's name then comes from the data's own words, OtherName.)
	p.Doc.ItemName = function(id) return "Item " .. id, 1 end
	local SET = { newLayout = true, window = "recipes" }
	p.Get = function(key) return SET[key] end
	p.SpellName = function(id) return "Spell " .. id end
	p.Changed = function() end
	p.Tips = { LineName = function() return "Tailoring" end }
	p.Calc = { Money = function(c) return p.Text.Money(c) end, Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end, ChanceFor = NS.Calc.ChanceFor, CostText = w.Calc.CostText }
	p.Where = {
		Npc = function(id) if id == DALA then return "Dala Fairmaw", { zone = "Mount Hyjal" } end end,
		Go = function() return true end, KnownSet = function() return {} end,
		-- (The game's C_Reputation answer: the name, and a standing only once the faction is met.)
		Faction = function(id) return id == 2747 and "Barkskin Burrow" or ("Faction " .. id), o.met end,
		StandingName = function(s) return ({ [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral", [5] = "Friendly" })[s] or ("Standing " .. tostring(s)) end,
	}
	p.Store = { Count = function() return { bags = 0 } end }
	p.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	-- (The shipped tables, the same ones the route world loaded from the data files: handed over, not made up.)
	for _, name in ipairs({ "RecipeVendorCosts", "CostItems", "CostCurrencies", "CostItemDrops", "CostItemSpenders",
		"VendorFaction", "FactionStart", "RepQuests", "PolestarRep" }) do p[name] = ns[name] end
	PG.Load(p, "RouteGuide.lua")
	local R = PG.Route(p, { [197] = plan })
	R.Kept = function(line) if line == 197 then return kept or { plan = plan, ctx = { guide = RD.Refresh(RD.Build(197)) } } end end
	-- (The expanded window (780): its detail column shows the route step's ledger, RoutePage.Detail. Its own pages
	-- under the ledger are not this file's: stand-ins.)
	if o.expanded then
		p.Window = { Showing = function(name) return name == "route" end, Mode = function() return "expanded" end }
		p.Pages = { Skill = function() end, Cost = function() end, Worth = function() end, MissingDetail = function() end }
	end
	PG.Load(p, "WindowPreview.lua")
	PG.Load(p, "RoutePage.lua")
	local pg = { ns = p, RP = p.RoutePage }
	function pg.Draw()
		local d = PG.NewDoc()
		local ctx = {}
		ctx.redraw = function() d:Begin() pg.RP.Draw(d, ctx, 197) end
		ctx.redraw()
		pg.d, pg.ctx = d, ctx
		return d
	end
	return pg
end

local function BagStep()
	for i, st in ipairs(plan and plan.steps or {}) do
		if st.spell == BAG then return st, i end
	end
end
local function Row(d, left, prefix)
	for _, e in ipairs(d.items) do
		if (e.kind == "row" or e.kind == "fold") and e.left and (e.left == left or (prefix and e.left:sub(1, #left) == left)) then return e end
	end
end

T.case("Mooncloth Reagent Bag page: beads on the step, the learn row and Patterns to 300, once, apart from gold", function()
	local st, i = BagStep()
	T.ok(st ~= nil, "the real Tailoring route at 295 has the Bag's step")
	T.eq(st.learn and st.learn.item, PATTERN, "learned from 254134")
	T.eq(st.learn.fee, nil, "no gold fee")
	T.eq(st.learn.words, "10 Deadwood Tribal Beads", "the words: 10 Deadwood Tribal Beads")
	T.eq(st.crafts, 69, "About 69 crafts (the real solve's st.crafts)")
	local pg = Page()
	local d = pg.Draw()
	local row = Row(d, ("%d-%d  "):format(st.from, st.to), true)
	T.ok(row and row.sub:find("About 69 Crafts", 1, true), "the step says About 69 Crafts: " .. tostring(row and row.sub))
	T.ok(row.sub:find("10 Deadwood Tribal Beads", 1, true), "and 10 Deadwood Tribal Beads")
	T.ok(not row.sub:lower():find("no price", 1, true), "never No Price")
	local pat = d:Find("Patterns to 300")
	T.ok(pat ~= nil, "Patterns to 300")
	T.eq(pat.sub, "10 Deadwood Tribal Beads", "the beads once")
	T.eq(pat.right, nil, "no gold made of them")
	local head
	for k, e in ipairs(d.items) do if e.kind == "heading" and e.text == "Other Costs to 300" then head = k end end
	T.ok(head ~= nil, "Other Costs to 300: a total of its own")
	T.eq(d.items[head + 1].left, "10 Deadwood Tribal Beads", "10 Deadwood Tribal Beads, counted once")
	-- (Its ledger: the chance at 299, the learn row.)
	row.onClick()
	d = pg.d
	T.ok(d:Has("Turns gray at 300. At 299, about 1 craft in 30 gives a point."), "1 in 30 at 299")
	local learn = Row(d, "Buy Pattern")
	T.ok(learn and learn.sub and learn.sub:find("10 Deadwood Tribal Beads", 1, true), "the learn row: " .. tostring(learn and learn.sub))
	T.eq(learn.right, nil, "and no gold")
	T.eq(i ~= nil, true, "step " .. tostring(i))
end)

-- (The game's map names: C_Map.GetMapInfo, as GatherFinds.lua and RoutePage's MapName read it. A stand-in that names
-- the id it was asked for, so the zone said is shown to come from the data's map id; never a made-up zone name.)
local function WithMaps(fn)
	local was = rawget(_G, "C_Map")
	local asked = {}
	_G.C_Map = { GetMapInfo = function(id) asked[#asked + 1] = id return { mapID = id, name = "Map " .. id, mapType = 3 } end }
	local ok, err = pcall(fn, asked)
	_G.C_Map = was
	if not ok then error(err, 0) end
end

local function Bag(pg)
	local d = pg.Draw()
	Row(d, ("%d-%d  "):format(BagStep().from, BagStep().to), true).onClick()
	return pg.d
end

T.case("Mooncloth page, How to Get folded: the beads and Spent At on show; drops, Also Spent On and Reputation in one closed fold", function()
	local pg = Page()
	local d = Bag(pg)
	local get = Row(d, "Deadwood Tribal Beads")
	T.ok(get ~= nil, "How to Get: the beads")
	T.eq(get.right, "10", "10 of them")
	T.ok(Row(d, "Spent At") ~= nil, "Spent At on show")
	T.ok(Row(d, "Pattern Needs No Reputation") ~= nil, "the pattern's own gate: none, its own line")
	local fold = Row(d, "Where to Farm · Reputation")
	T.ok(fold ~= nil and fold.kind == "fold", "one fold: Where to Farm · Reputation")
	T.eq(fold.key, "ledger-get", "its own key")
	T.eq(fold.open, false, "closed until pressed")
	T.ok(not Row(d, "Recorded Drops") and not Row(d, "Also Spent On") and not Row(d, "Barkskin Burrow"),
		"folded: no drops, no Also Spent On, no faction row")
	T.ok(not Row(d, "Deadwood Den Guardian"), "folded: no creatures")
	-- (What GetRows adds while closed: the heading, the beads, Spent At, the pattern's gate line and the fold.)
	local from, to
	for k, e in ipairs(d.items) do
		if e.kind == "heading" and e.text == "How to Get" then from = k end
		if e == fold then to = k end
	end
	T.ok(from and to and to - from == 4, "five lines while closed: " .. tostring(from) .. ".." .. tostring(to))
	-- (Its key apart from the chance fold's and the quests'.)
	for _, e in ipairs(d.items) do
		if e.kind == "fold" and e ~= fold then T.ok(e.key ~= "ledger-get", "no other fold keyed ledger-get: " .. tostring(e.key)) end
	end
end)

T.case("Mooncloth page, the fold open: each creature's own count and zone, Beads for Brerufa takes 8 where its giver stands", function()
	WithMaps(function(asked)
		local pg = Page()
		local d = Bag(pg)
		Row(d, "Where to Farm · Reputation").onClick()
		pg.ctx.redraw()
		d = pg.d
		local get = Row(d, "Deadwood Tribal Beads")
		T.eq(Row(d, "Recorded Drops").sub, "Few records: counts seen, not drop rates.", "counts, not a rate")
		local want = { { "Deadwood Den Guardian", 5, 12 }, { "Deadwood Fel-Tender", 1, 5 }, { "Deadwood Totemic", 2, 4 } }
		for _, c in ipairs(want) do
			local r = Row(d, c[1])
			T.ok(r ~= nil, c[1])
			-- (Final repairs, DDS-15 P2-1: the beads seen only; the loot-window count (c[3]) is kept in the data, never shown.)
			T.eq(r and r.sub, ("%d %s Recorded · Map 2482"):format(c[2], get.left), c[1] .. ": its own count and zone")
			T.ok(r and not r.sub:find(" " .. c[3] .. " ", 1, true) and not r.sub:find("loot", 1, true), c[1] .. ": no loot-window number")
		end
		T.ok(not d:Has("8 in 17") and not d:Has("17 kills"), "no total of loots, no rate")
		local spent = Row(d, "Also Spent On")
		T.eq(spent and spent.sub, "Beads for Brerufa Takes 8 (+150 Barkskin Burrow) · Map 2482 (20.7, 71.8)",
			"a quest that takes beads, its zone and spot")
		local seen = {}
		for _, id in ipairs(asked) do seen[id] = true end
		T.ok(seen[2482], "the zone asked of the game by the data's map id 2482")
		T.ok(not d:Has("Open"), "no Open")
	end)
	-- (No C_Map: no zone, the rest unchanged.)
	local was = rawget(_G, "C_Map")
	_G.C_Map = nil
	local pg = Page()
	local d = Bag(pg)
	Row(d, "Where to Farm · Reputation").onClick()
	pg.ctx.redraw()
	d = pg.d
	local get = Row(d, "Deadwood Tribal Beads")
	T.eq(Row(d, "Deadwood Den Guardian").sub, ("5 %s Recorded"):format(get.left), "no map API: no zone")
	T.eq(Row(d, "Also Spent On").sub, "Beads for Brerufa Takes 8 (+150 Barkskin Burrow)", "no map API: no spot")
	_G.C_Map = was
end)

T.case("Mooncloth page, Reputation: Starts Hostile (-3400): 400 short of Unfriendly; met: the standing now; 19 Quests · +5600", function()
	local pg = Page()
	local d = Bag(pg)
	Row(d, "Where to Farm · Reputation").onClick()
	pg.ctx.redraw()
	d = pg.d
	local rep = Row(d, "Barkskin Burrow")
	T.ok(rep ~= nil, "Barkskin Burrow")
	T.eq(rep.sub, "Recorded Trading at Unfriendly · Starts Hostile (-3400): 400 Short of Unfriendly",
		"recorded, never a proven minimum: " .. tostring(rep.sub))
	T.eq(rep.right, nil, "not met: no standing now claimed")
	local fold = Row(d, "19 Quests · +5600 Reputation")
	T.ok(fold ~= nil, "19 Quests · +5600 Reputation")
	T.eq(fold and fold.key, "ledger-rep", "the quests' own key")
	T.ok(not d:Has("Open Season"), "folded: the quests not listed")
	fold.onClick()
	pg.ctx.redraw()
	d = pg.d
	local open = Row(d, "Open Season")
	T.eq(open and open.right, "+500", "Open Season +500")
	local brerufa = Row(d, "Beads for Brerufa")
	T.eq(brerufa and brerufa.right, "+150", "Beads for Brerufa +150 (in the quests)")
	T.eq(brerufa and brerufa.sub, "Takes 8 " .. Row(d, "Deadwood Tribal Beads").left, "and it says it takes 8 beads")
	T.ok(not d:Has("repeat"), "repeatability not stated")
	-- (Met: the game's standing now, and nothing said of the start.)
	pg = Page({ met = 4 })
	d = Bag(pg)
	Row(d, "Where to Farm · Reputation").onClick()
	pg.ctx.redraw()
	d = pg.d
	rep = Row(d, "Barkskin Burrow")
	T.eq(rep.right, "Now Neutral", "the standing now")
	T.eq(rep.sub, "Recorded Trading at Unfriendly", "no start or deficit claimed beside it")
end)

T.case("780, no pick: How to Get drawn once, in the detail column, not again in the Now card", function()
	local function Headings(d)
		local n = 0
		for _, e in ipairs(d.items) do if e.kind == "heading" and e.text == "How to Get" then n = n + 1 end end
		return n
	end
	local cur
	for _, st in ipairs(plan.steps) do if st.spell and st.to > plan.skill then cur = st break end end
	T.ok(cur ~= nil and cur == BagStep(), "the Bag's step is the route's current step at 295 (RoutePage's CurrentStep)")
	-- (Compact (no detail column): the Now card draws it.)
	local pg = Page()
	T.eq(Headings(pg.Draw()), 1, "compact: the Now card has How to Get")
	-- (Expanded: the detail column has the current step's ledger with How to Get; the Now card leaves it out.)
	pg = Page({ expanded = true })
	local d = pg.Draw()
	T.eq(Headings(d), 0, "expanded, no pick: not in the Now card")
	local side = PG.NewDoc()
	pg.RP.Detail(side)
	T.eq(Headings(side), 1, "expanded, no pick: once, in the detail column")
	T.ok(Row(side, "Deadwood Tribal Beads") ~= nil, "with the beads")
end)

return T.done()
