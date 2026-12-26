-- Specializations on the real route engine and page (RouteSpecs.lua's SPEC_RECIPES / SPEC_TURNINS,
-- from Professionally Lost's Data/Specializations.lua, each row checked against the client by
-- design/spec_extract.py): what each specialization unlocks, what its quest asks to turn in and what
-- that costs, and which recipes need it.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

T.case("5.2.0 a specialization learned or unlearned: a note in the game's box; the first reading only noted", function()
	local w = RW.World{ line = 164, skill = 200, max = 300 }
	local S = w.Specs
	w.ns.SpellName = function(id) return ({ [9788] = "Armorsmith", [9787] = "Weaponsmith" })[id] or tostring(id) end
	local shown = {}
	local dialogsWas, showWas = rawget(_G, "StaticPopupDialogs"), rawget(_G, "StaticPopup_Show")
	rawset(_G, "StaticPopupDialogs", {})
	rawset(_G, "StaticPopup_Show", function(which, text) shown[#shown + 1] = which .. ":" .. tostring(text) end)
	S.Scan()
	T.eq(#shown, 0, "the first reading: nothing said")
	w.spells[9788] = true
	local texts = S.Scan()
	T.eq(#texts, 1, "Armorsmith learned: one note")
	T.eq(texts[1], "Armorsmith learned. Routes plan with its recipes where cheaper.", "its words")
	T.eq(shown[1], "DAYLIGHTRECIPES_SPEC:" .. texts[1], "in the game's box")
	T.ok(StaticPopupDialogs.DAYLIGHTRECIPES_SPEC.button1 ~= nil and StaticPopupDialogs.DAYLIGHTRECIPES_SPEC.button2 == nil, "one button")
	w.spells[9788] = nil
	T.eq(S.Scan()[1], "Armorsmith unlearned. Routes are back to regular recipes.", "unlearned")
	w.settings.specNotes = false
	w.spells[9787] = true
	T.eq(#S.Scan(), 0, "Specialization Notes off: nothing")
	rawset(_G, "StaticPopupDialogs", dialogsWas)
	rawset(_G, "StaticPopup_Show", showWas)
end)

local function Entry(rows, spell)
	for _, row in ipairs(rows) do
		for _, e in ipairs(row.list or {}) do
			if e.spell == spell then return e, row end
		end
	end
end

T.case("Blacksmithing at 200: each specialization's unlocks and turn-ins", function()
	local w = RW.World{ line = 164, skill = 200, max = 300 }
	w.SetSkill(200, 300)
	local rows = w.Specs.Rows(164, 200)
	local armor = Entry(rows, 9788)
	local weapon = Entry(rows, 9787)
	T.ok(armor and weapon, "Armorsmith and Weaponsmith offered at 200")
	T.ok(armor.unlocks >= 26, "Armorsmith unlocks its 26 listed recipes (" .. tostring(armor.unlocks) .. ")")
	T.ok(weapon.unlocks >= 12, "Weaponsmith unlocks its 12 listed recipes (" .. tostring(weapon.unlocks) .. ")")
	-- (5.2.0: the page names them, a fold-out under each: the list itself rides on the row.)
	T.eq(type(armor.recipes), "table", "Armorsmith's recipes listed on its row")
	T.eq(armor.recipes and #armor.recipes, armor.unlocks, "as many as it unlocks")
	-- The Art of the Armorsmith (5283): 4 Ornate Mithril Helm, 2 Boots, 1 Breastplate (Polestar_QuestDB agrees).
	T.eq(#armor.turnIns, 3, "Armorsmith: three turn-in items")
	T.eq(armor.turnIns[1][1], 7937, "first: item 7937")
	T.eq(armor.turnIns[1][2], 4, "four of them")
	T.eq(#weapon.turnIns, 4, "Weaponsmith: four turn-in items")
end)

T.case("the page shows Unlocks N recipes and the turn-in cost in all", function()
	local w = RW.World{ line = 164, skill = 200, max = 300 }
	w.SetSkill(200, 300)
	w.PriceAll(10)
	for _, pair in ipairs({ { 7937, 100 }, { 7936, 200 }, { 7935, 300 } }) do w.price[pair[1]] = pair[2] end
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Blacksmithing" end }
	PG.Load(ns, "RoutePage.lua")
	w.Route.Solve(164)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 164)
	local armorName = ns.SpellName(9788)
	local row = d:Find(armorName)
	T.ok(row, "an Armorsmith row")
	local n = row and row.sub and tonumber(row.sub:match("Unlocks (%d+) Recipes"))
	T.ok(n and n >= 26, "its line: Unlocks N Recipes (" .. tostring(row and row.sub) .. ")")
	-- 4 x 100 + 2 x 200 + 1 x 300 = 1100 copper, every turn-in priced.
	local found
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.left == "Total Turn-In Estimate" and e.right == ns.Text.Money(1100) then found = true end
	end
	T.ok(found, "Armorsmith's turn-in cost in all: 4x7937 + 2x7936 + 1x7935")
end)

T.case("Engineering: the signed pledge is no turn-in cost; each school's quest items", function()
	local w = RW.World{ line = 202, skill = 200, max = 300 }
	local rows = w.Specs.Rows(202, 200)
	local gnome, goblin = Entry(rows, 20219), Entry(rows, 20222)
	T.ok(gnome and goblin, "both schools offered")
	for _, e in ipairs({ gnome, goblin }) do
		for _, pair in ipairs(e.turnIns) do
			T.ok(pair[1] ~= 11270 and pair[1] ~= 11282 and pair[1] ~= 11283, "no signed pledge (made by the pledge)")
		end
	end
	T.eq(#goblin.turnIns, 3, "Goblin: Show Your Work's three items")
	T.eq(goblin.turnIns[2][1], 10507, "Solid Dynamite (10507)")
	T.eq(goblin.turnIns[2][2], 20, "twenty")
	w.side = "H"
	T.eq(Entry(w.Specs.Rows(202, 200), 20219).turnIns[1][1], 10559, "Horde Gnomish: the same items from quest 3643")
end)

T.case("recipes needing a specialization: PL's list and the client's RequiredAbility", function()
	local w = RW.World{ line = 164, skill = 300, max = 300 }
	-- Blood Talon: a drop pattern no specialization trainer teaches (PL's list).
	T.eq((w.Specs.NeedOf(16986)), 9787, "Blood Talon needs Weaponsmith")
	-- Arcanite Reaper: pattern 12838 RequiredAbility 17041.
	T.eq((w.Specs.NeedOf(16994)), 17041, "Arcanite Reaper needs Master Axesmith")
	-- Dimensional Ripper - Everlook: item 18984 RequiredAbility 20222 (the client; not in PL's list).
	T.eq((w.Specs.NeedOf(23486)), 20222, "Dimensional Ripper - Everlook needs Goblin Engineer")
	T.eq((w.Specs.NeedOf(23489)), 20219, "Ultrasafe Transporter: Gadgetzan needs Gnomish Engineer")
	-- Fiery Plate Gauntlets (quest pattern 12699, RequiredAbility 9788) is gated in the route.
	local guide = w.RD.Refresh(w.RD.Build(164))
	local r = guide.recipes[16655]
	T.ok(r and r.spec == 9788, "Fiery Plate Gauntlets marked: needs Armorsmith")
	T.eq(w.Specs.NeedOf(2660), nil, "Rough Sharpening Stone needs none")
end)

return T.done()
