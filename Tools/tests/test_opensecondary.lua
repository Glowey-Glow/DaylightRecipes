-- Secondary professions (Cooking 185, First Aid 129, Fishing 356) opened from a page's button or
-- row. Asked by skill line (C_TradeSkillUI.OpenTradeSkill) the game opens only the two primary
-- ones: Cooking's or First Aid's opened Fishing (2026-12-08, the same cause as the Professions
-- key's). Each button and row that opens one now carries the profession's spell as a secure
-- action (Window.OpenAttrs, cast through SecureOver.lua's button), and its own click never asks a
-- secondary one by line. Here: Camping's "Open Cooking" (Camp.lua) and the route's All Professions
-- rows (RoutePage.lua). The window's own paths (OpenProfession, LinkProfession, the gathering
-- page's Open button) run on the real Window.lua in test_window_smoke.lua.
-- luacheck: globals C_TradeSkillUI C_SpellBook Enum
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local asked = {}
local function World()
	local ns = { ok = true, state = { mode = "win", line = 197 } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Faction = function() return "Horde" end
	ns.Tips = { LineName = function(line) return ({ [185] = "Cooking", [197] = "Tailoring", [356] = "Fishing" })[line] end }
	ns.Where = { SpellKnown = function() return true end, Sources = function() return {} end,
		ItemSources = function() return {} end }
	ns.Pages = { MaterialRow = function() end, SourceGroups = function() end }
	ns.Store = { Char = function() return {} end }
	ns.Window = {
		MyProfessions = function()
			return { { name = "Tailoring", line = 197, game = 197, skill = 150, primary = true, spell = 3908, crafts = true, offset = 0 },
				{ name = "Cooking", line = 185, game = 185, skill = 90, primary = false, spell = 2550, crafts = true, offset = 10 },
				{ name = "Fishing", line = 356, game = 356, skill = 90, primary = false, spell = 7620, crafts = false, offset = 20 } }
		end,
		OpenAttrs = function(line)
			local spells = { [185] = 2550, [197] = 3908, [356] = 7620, [164] = 2018 }
			return spells[line] and { type = "spell", spell = spells[line] } or nil
		end,
		OpenProfession = function(line) asked[#asked + 1] = { "open", line } end,
	}
	C_TradeSkillUI = { OpenTradeSkill = function(line) asked[#asked + 1] = { "byline", line } return true end,
		CanTradeSkillShowCraftingUI = function() return true end }
	C_SpellBook = { GetSpellBookItemInfo = function() return { spellID = 7620 } end }
	Enum = Enum or {}
	Enum.SpellBookSpellBank = { Player = 0 }
	return ns
end

T.case("Camping: Open Cooking carries Cooking's spell; its click never asks by line", function()
	local ns = World()
	-- (Cooking's camping item, known: its How to Make It shows the Open button.)
	ns.Camping = { { 900001, 185, 1, 50001 } }
	PG.Load(ns, "Camp.lua")
	local d = PG.NewDoc()
	d.state.camp = { [900001] = true }
	ns.Camp.Section(d, 185, function() end)
	local b = d:Button("Open Cooking")
	T.ok(b ~= nil, "Open Cooking is on the page")
	local a = b and type(b.secure) == "function" and b.secure()
	T.ok(a and a.type == "spell" and a.spell == 2550, "it casts Cooking's spell through the secure button")
	asked = {}
	if b then b.onClick() end
	T.eq(asked[1] and asked[1][1], "open", "its own click goes to Window.OpenProfession")
	for _, x in ipairs(asked) do T.ok(x[1] ~= "byline", "never OpenTradeSkill by line from the button") end
end)

T.case("Camping on Fishing's page: Open Fishing carries Fishing's spell, never asks by line", function()
	local ns = World()
	ns.Camping = { { 900002, 356, 1, 50002 } }
	PG.Load(ns, "Camp.lua")
	local d = PG.NewDoc()
	d.state.camp = { [900002] = true }
	ns.Camp.Section(d, 356, function() end)
	local b = d:Button("Open Fishing")
	T.ok(b ~= nil, "Open Fishing is on the page")
	local a = b and type(b.secure) == "function" and b.secure()
	T.ok(a and a.spell == 7620, "Fishing's spell")
	asked = {}
	if b then b.onClick() end
	for _, x in ipairs(asked) do T.ok(x[1] ~= "byline", "never OpenTradeSkill(356) from the button") end
end)

T.case("Route, All Professions: another profession's row carries its spell", function()
	local ns = World()
	ns.Get = function() return nil end
	ns.Changed = function() end
	ns.Tips.LineName = function(line) return line == 185 and "Cooking" or "Tailoring" end
	ns.Calc = { Money = function(c) return ns.Text.Money(c) end, Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 60, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end }
	ns.Where.Npc = function() end
	ns.Where.KnownSet = function() return {} end
	ns.Store.Count = function() return { bags = 0 } end
	ns.Prices = { CanCheck = function() return false end, Checking = function() return nil end }
	PG.Route(ns, { [197] = PG.Plan(), [185] = PG.Plan() })
	PG.Load(ns, "RoutePage.lua")
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 197)
	local row = d:Find("Cooking", true)
	T.ok(row ~= nil, "Cooking's row in All Professions")
	local a = row and type(row.secure) == "function" and row.secure()
	T.ok(a and a.type == "spell" and a.spell == 2550, "a click casts Cooking's spell (secure), not OpenTradeSkill(185)")
	local own = d:Find("Tailoring", true)
	T.ok(own and own.secure == nil and own.onClick == nil, "the one shown: no action")
end)

C_TradeSkillUI, C_SpellBook = nil, nil
return T.done()
