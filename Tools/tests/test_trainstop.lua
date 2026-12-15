-- A crafting profession's page (WindowMenu.lua's Menu page for a profession with no route of its
-- own there: Cooking, First Aid) says its next rank as Ranks.lua says it is learned, on the real
-- data (mocks_route.lua: Ranks.lua, Where.lua, the NPC tables). Before (USER-SCREENSHOT-RANK-TEXT,
-- 2026-12-09, w11-cooking.png / w11-firstaid.png): GatherPage.lua's TrainStop said every rank was
-- trained at a trainer at the cap: "Train Artisan at a Cooking trainer: Skill 225 (Minimum Level 35)." for
-- Dirge Quikcleave's quest Clamlette Surprise (6610), "Skill 150: train Expert." for the book Expert
-- First Aid - Under Wraps (16084), learnable at 125 and sold by 2805/13476.
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals C_QuestLog
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local function Page(line, name, skill, max, side)
	local w = RW.World{ line = line, side = side or "A", skill = skill, max = max, level = 60 }
	local ns = w.ns
	PG.Doc(ns)
	PG.Load(ns, "GatherPage.lua")
	local d = { lines = {}, rows = {} }
	function d:Line(text, size, ink) self.lines[#self.lines + 1] = { text = text, size = size, ink = ink } end
	function d:Row(r) self.rows[#self.rows + 1] = r end
	function d.Wait() end
	ns.GatherPage.TrainStop(d, { game = line, name = name, skill = skill, max = max })
	d.text = {}
	for _, l in ipairs(d.lines) do d.text[#d.text + 1] = l.text end
	d.all = table.concat(d.text, "\n")
	return d, w
end

local function NoTrainer(d, what)
	T.ok(not d.all:find("trainer", 1, true), what .. ": no trainer named for a book or quest rank (got: " .. d.all .. ")")
end

T.case("Cooking at 225/225: Artisan is Dirge Quikcleave's quest Clamlette Surprise, not a trainer", function()
	C_QuestLog = { GetTitleForQuestID = function() return nil end }
	local d = Page(185, "Cooking", 225, 225)
	NoTrainer(d, "Cooking")
	T.ok(d.lines[1] and d.lines[1].text == "Skill 225 (Minimum Level 35): Artisan comes from a quest, \"Clamlette Surprise\".",
		"the quest named, its skill and level (got " .. tostring(d.lines[1] and d.lines[1].text) .. ")")
	T.eq(d.lines[1] and d.lines[1].ink, "WARN", "capped: said as the thing to do now")
	T.ok(d.all:find("capped at 225", 1, true), "capped at 225 until then")
	T.ok(d.rows[1] and d.rows[1].left == "Dirge Quikcleave", "who gives it: Dirge Quikcleave (8125)")
	C_QuestLog = nil
end)

T.case("Cooking at 140/150: Expert is the Expert Cookbook, from 125, bought", function()
	local d = Page(185, "Cooking", 140, 150)
	NoTrainer(d, "Cooking")
	T.ok(d.lines[1] and d.lines[1].text:find("^Skill 125: buy and read .+ for Expert%.$"), "the book at 125 (got " .. tostring(d.lines[1] and d.lines[1].text) .. ")")
	T.eq(d.lines[1] and d.lines[1].ink, "WARN", "skill 140 is past 125: now")
	T.ok(d.rows[1] and d.rows[1].left, "who sells it")
end)

T.case("First Aid at 100/150: Expert is a book from 125, sold by 2805/13476; Triage at 225", function()
	local d, w = Page(129, "First Aid", 100, 150)
	NoTrainer(d, "First Aid")
	T.ok(d.lines[1] and d.lines[1].text:find("^Skill 125: buy and read .+ for Expert%.$"), "the book at 125 (got " .. tostring(d.lines[1] and d.lines[1].text) .. ")")
	T.ok(d.lines[1] and d.lines[1].ink ~= "WARN", "skill 100: not yet")
	local sellers = {}
	for _, id in ipairs({ 2805, 13476 }) do
		local name = w.ns.Where.Npc(id)
		if name then sellers[name] = true end
	end
	T.ok(d.rows[1] and sellers[d.rows[1].left], "who sells it: one of 2805/13476 (got " .. tostring(d.rows[1] and d.rows[1].left) .. ")")
	for _, side in ipairs({ "A", "H" }) do
		local top = Page(129, "First Aid", 225, 225, side)
		NoTrainer(top, "First Aid " .. side)
		T.ok(top.lines[1] and top.lines[1].text:find("comes from a quest, \"Triage\"", 1, true), side .. ": Artisan from Triage")
	end
end)

T.case("Journeyman Cooking still trains at a trainer", function()
	local d = Page(185, "Cooking", 60, 75)
	T.ok(d.lines[1] and d.lines[1].text:find("train Journeyman", 1, true), "Journeyman: trained (got " .. d.all .. ")")
end)

return T.done()
