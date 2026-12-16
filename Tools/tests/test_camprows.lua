-- Camping items as single rows (owner, 2026-12-10: "the whole pane is just too long"): on a gathering
-- profession's page (Camp.Section) and the Camping page (Camp.Page) each item is one row (icon,
-- name, Known or Skill N on the right) with what it does in its tooltip, never inline; the camping
-- rules sit in the Camping heading's tooltip; a press still opens what it takes and how to learn it.
-- luacheck: globals C_Item C_Spell
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local DESC = "Place an incense candle by a campfire. Everyone at the camp gains 2% more experience for 1 hour."
local NOTE = "Placed by a campfire, a camping item gives everyone at the camp its buff for an hour. All camping features share a one-hour cooldown."

local function World()
	local ns = { ok = true, state = { mode = "win", line = 182 } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Faction = function() return "Horde" end
	ns.NameLess = function(a, b) return a < b end
	ns.Tips = { LineName = function(line) return ({ [182] = "Herbalism", [185] = "Cooking", [197] = "Tailoring" })[line] end }
	ns.Where = { SpellKnown = function(spell) return spell == 900001 end, Sources = function() return {} end,
		ItemSources = function() return {} end, TrainerRows = function() return nil end, NpcGroup = function() return nil end }
	ns.Pages = { MaterialRow = function() end, SourceGroups = function() end }
	ns.Store = { Char = function() return {} end }
	ns.Window = { MyProfessions = function()
		return { { name = "Herbalism", line = 182, game = 182, skill = 102, max = 150, primary = true, crafts = false, offset = 0 } }
	end }
	-- Herbalism's three: the first known, the second from a blueprint at 140 (Polestar's shape:
	-- spell, line, skill, item, blueprint).
	ns.Camping = { { 900001, 182, 20, 50001 }, { 900002, 182, 140, 50002, 60002 }, { 900003, 182, 300, 50003, 60003 } }
	C_Item = { GetItemSpell = function(item) return "Use", item + 1000 end }
	C_Spell = { GetSpellDescription = function() return DESC end }
	PG.Load(ns, "Camp.lua")
	return ns
end

local function TipLines(row)
	local lines = {}
	local tip = { SetText = function(_, t) lines[#lines + 1] = t end, AddLine = function(_, t) lines[#lines + 1] = t end,
		SetItemByID = function() end }
	if type(row.tip) == "function" then row.tip(tip) end
	return lines
end

local function Check(d, what)
	for _, t in ipairs(d:Texts()) do
		T.ok(not t:find("experience for 1 hour", 1, true), what .. ": no item's description drawn on the page")
	end
	local n = 0
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.left:find("^Item 5000%d$") then
			n = n + 1
			T.eq(e.sub, nil, what .. ": " .. e.left .. " is one row (no line under it)")
			local tip = table.concat(TipLines(e), " | ")
			T.ok(tip:find(DESC, 1, true) ~= nil, what .. ": what it does is in its tooltip: " .. tip)
		end
	end
	T.eq(n, 3, what .. ": the three camping items")
end

T.case("a gathering profession's Camping: one row an item, its description in its tooltip, the rules in the heading's", function()
	local ns = World()
	local d = PG.NewDoc()
	ns.Camp.Section(d, 182, function() end)
	Check(d, "Camp.Section")
	local head
	for _, e in ipairs(d.items) do if e.kind == "fold" and e.left == "Camping" then head = e end end
	T.ok(head ~= nil and head.open == true, "a Camping heading that folds, open to start")
	T.eq(head and head.tip, NOTE, "the camping rules in its tooltip")
	T.eq(d:Line1(NOTE), nil, "not as a paragraph on the page")
	T.eq(d:Find("Item 50001").right, "Known", "known: Known on the right")
	T.eq(d:Find("Item 50002").right, "Skill 140", "not known: the skill it needs")
	-- A press still opens what it takes and how to learn it (Camp.lua ItemRow), drawn again.
	d:Find("Item 50002").onClick()
	local d2 = PG.NewDoc()
	d2.state = d.state
	ns.Camp.Section(d2, 182, function() end)
	T.ok(d2:Line1("Materials") ~= nil, "pressed: its materials")
	T.ok(d2:Line1("How to Learn It") ~= nil, "and how to learn it")
	-- Folded: no rows, the count on the heading.
	head.onClick()
	local d3 = PG.NewDoc()
	d3.state = d.state
	ns.Camp.Section(d3, 182, function() end)
	T.eq(d3:Find("Item 50001"), nil, "folded: no item rows")
	local folded
	for _, e in ipairs(d3.items) do if e.kind == "fold" then folded = e end end
	T.eq(folded and folded.right, "3 items", "its count instead")
end)

T.case("the Camping page: the same single rows", function()
	local ns = World()
	local d = PG.NewDoc()
	ns.Camp.Page(d, function() end)
	Check(d, "Camp.Page")
	C_Item, C_Spell = nil, nil
end)

-- Cooking's "Camping 101" quests teach nothing (EG Link, 2026-12-14): its first item names only the
-- trainer; every other profession's names the quest. A kit used at more than it is learned says so.
T.case("Camping 101 only where it teaches; Use at skill N where the item asks more", function()
	local ns = World()
	ns.Camping = { { 900004, 182, 20, 50004 }, { 900020, 185, 20, 50020 }, { 900021, 185, 200, 50021, 60021, 220 } }
	local function Open(line, item)
		local d = PG.NewDoc()
		ns.Camp.Section(d, line, function() end)
		d:Find(item).onClick()
		local d2 = PG.NewDoc()
		d2.state = d.state
		ns.Camp.Section(d2, line, function() end)
		return d, d2
	end
	local _, cook = Open(185, "Item 50020")
	T.ok(cook:Line1("Taught by a Cooking trainer from skill 20.") ~= nil, "Cooking: the trainer alone")
	for _, t in ipairs(cook:Texts()) do T.ok(not t:find("Camping 101", 1, true), "Cooking: no Camping 101 quest: " .. t) end
	local d, kit = Open(185, "Item 50021")
	T.ok(kit:Line1("Use at skill 220.") ~= nil, "the kit: Use at skill 220")
	T.eq(d:Find("Item 50021").right, "Skill 200", "its row: the skill it is learned at")
	T.ok(table.concat(TipLines(d:Find("Item 50021")), " | "):find("Use at skill 220.", 1, true) ~= nil, "and the use skill in its tooltip")
	T.eq(kit:Line1("Use at skill 20."), nil, "none on the first")
	local _, herb = Open(182, "Item 50004")
	T.ok(herb:Line1("Taught by a Herbalism trainer from skill 20, or free from the quest \"Camping 101: Herbalism\".") ~= nil,
		"Herbalism's: the quest too")
	T.eq(herb:Line1("Use at skill 220."), nil, "and no use line")
end)

return T.done()
