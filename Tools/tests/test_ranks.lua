-- Ranks.lua on the plugin's real Where.lua and data files: every rank of every profession names
-- someone each faction can reach (a trainer, a book's vendor, a quest's giver), every NPC id it
-- lists is one the NPC tables place, and the answers the research was checked against hold.
-- luacheck: globals ADDON_ROOT UnitFactionGroup wipe C_Map Enum
-- luacheck: read globals T LoadGloweyLib
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/Where.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "Where.lua not found")

local faction = "Horde"
function UnitFactionGroup() return faction end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
-- The player stands in Orgrimmar (map 1454); every other map is "elsewhere".
C_Map = {
	GetBestMapForUnit = function() return 1454 end,
	GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end,
	GetMapInfo = function(id) return { name = "map" .. id, mapType = 3, parentMapID = nil } end,
}
Enum = { UIMapType = { Continent = 2 } }

local ns = { ok = true, state = {} }
local function load(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
LoadGloweyLib(ns)
load("Locales/Locales.lua")
for _, f in ipairs({ "Recipes", "Sources", "Client", "Npcs", "Polestar", "Corrections", "ForeverDB", "NpcFactions", "EGLink" }) do load("DaylightRecipes_Data/Data/" .. f .. ".lua") end
ns.Faction = function() return faction == "Horde" and "H" or "A" end
ns.Get = function() return false end
ns.Ask = function() return nil end
ns.Print = function() end
ns.Fold = string.lower
ns.SpellName = function() return nil end
load("Ranks.lua")
load("Zone.lua")
load("Where.lua")
local Where = ns.Where

local LINES = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting", [202] = "Engineering",
	[129] = "First Aid", [165] = "Leatherworking", [186] = "Mining", [197] = "Tailoring" }
local CAPS = { 150, 225, 300 }
-- (Ranks learned at their old cap, not 100 under: Cooking's Clamlette Surprise and First Aid's Triage
-- quests ask skill 225, as both the wow-professions.com and warcrafttavern.com Forever guides say.)
local AT = { [185] = { [300] = 225 }, [129] = { [300] = 225 } }

T.case("every profession has all three ranks, each learnable before its cap", function()
	for line, name in pairs(LINES) do
		local ranks = ns.Ranks[line]
		T.ok(type(ranks) == "table", name .. " is in Ranks.lua")
		for _, cap in ipairs(CAPS) do
			local rec = ranks and ranks[cap]
			T.ok(type(rec) == "table", name .. " " .. cap)
			local want = AT[line] and AT[line][cap] or cap - 100
			if rec then T.eq(rec.at, want, name .. " " .. cap .. " is learned from " .. want) end
		end
	end
end)

T.case("every NPC a rank names is one the tables place, for some faction", function()
	local function seen(id)
		for _, f in ipairs({ "Horde", "Alliance" }) do
			faction = f
			local who, place = Where.Npc(id)
			if who and place then return true end
		end
		return false
	end
	for line, name in pairs(LINES) do
		for _, cap in ipairs(CAPS) do
			local rec = ns.Ranks[line][cap]
			for _, id in ipairs(rec.who or {}) do T.ok(seen(id), name .. " " .. cap .. ": NPC " .. id) end
			for _, q in ipairs(rec.quests or {}) do
				for _, id in ipairs(q.who or {}) do T.ok(seen(id), name .. " " .. cap .. " quest: NPC " .. id) end
			end
		end
	end
	faction = "Horde"
end)

T.case("each faction is sent somewhere for every rank", function()
	for _, f in ipairs({ "Horde", "Alliance" }) do
		faction = f
		for line, name in pairs(LINES) do
			for _, cap in ipairs(CAPS) do
				local info = Where.RankInfo(line, cap)
				T.ok(info ~= nil, f .. " " .. name .. " " .. cap .. ": a record")
				-- (Journeyman Cooking and First Aid: any trainer of the profession, none named.)
				local any = info and info.how == "trainer" and not ns.Ranks[line][cap].who
				local who = info and info.who
				T.ok(any or (who ~= nil and who.name ~= nil), f .. " " .. name .. " " .. cap .. ": someone to go to")
			end
		end
	end
	faction = "Horde"
end)

T.case("the answers the research was checked against", function()
	faction = "Horde"
	-- Tailoring in Orgrimmar: Magar trains Journeyman; Expert is Josef Gregorian's (Undercity), not hers.
	T.eq(Where.RankInfo(197, 150).who.name, "Magar", "Journeyman Tailoring, in Orgrimmar")
	-- (Both far from Orgrimmar: either is right; never Magar.)
	local expert = Where.RankInfo(197, 225).who.name
	T.ok(expert == "Josef Gregorian" or expert == "Daryl Stack", "Expert Tailoring for the Horde: " .. tostring(expert))
	T.eq(Where.RankInfo(197, 300).who.name, "Daryl Stack", "Artisan Tailoring for the Horde")
	T.eq(Where.RankInfo(333, 225).who.name, "Hgarth", "Expert Enchanting for the Horde")
	T.eq(Where.RankInfo(333, 300).who.name, "Annora", "Artisan Enchanting")
	T.eq(Where.RankInfo(164, 300).who.name, "Brikk Keencraft", "Artisan Blacksmithing")
	T.eq(Where.RankInfo(186, 300).who.name, "Makaru", "Mining, any rank, in Orgrimmar")
	-- Cooking and First Aid: a trainer, then a book, then a quest.
	local cook = Where.RankInfo(185, 150)
	T.eq(cook.how, "trainer", "Journeyman Cooking is a trainer's"); T.eq(cook.who, nil, "any trainer: none named")
	local book = Where.RankInfo(185, 225)
	T.eq(book.how, "book", "Expert Cooking is a book"); T.eq(book.item, 16072, "the Expert Cookbook")
	T.eq(book.who.name, "Wulan", "the Horde's vendor"); T.eq(book.cost, 10000, "one gold")
	local quest = Where.RankInfo(185, 300)
	T.eq(quest.how, "quest", "Artisan Cooking is a quest"); T.eq(quest.quest, 6610, "Clamlette Surprise")
	T.eq(quest.who.name, "Dirge Quikcleave", "its giver"); T.eq(#quest.bring, 3, "three things to bring")
	T.eq(Where.RankInfo(129, 300).who.name, "Doctor Gregory Victor", "the Horde's Triage")
	faction = "Alliance"
	T.eq(Where.RankInfo(129, 300).quest, 6624, "the Alliance's Triage"); T.eq(Where.RankInfo(129, 300).who.name, "Doctor Gustaf VanHowzen", "its doctor")
	T.eq(Where.RankInfo(185, 225).who.name, "Shandrina", "the Alliance's cookbook vendor")
	expert = Where.RankInfo(197, 225).who.name
	T.ok(expert == "Georgio Bolero" or expert == "Timothy Worthington", "Expert Tailoring for the Alliance: " .. tostring(expert))
	-- A profession Ranks.lua doesn't hold: no record. (Fishing's ranks moved in from the gathering page;
	-- Herbalism and Skinning came in from EG Link's recorded windows, 2026-12-14.)
	T.eq(Where.RankInfo(999, 150), nil, "a line Ranks.lua lacks has none")
	T.ok(Where.RankInfo(182, 150) ~= nil, "Herbalism has its trainers")
	T.eq(Where.RankInfo(356, 225).how, "book", "Fishing's Expert: the book")
	T.eq(Where.RankInfo(356, 225).who.name, "Old Man Heming", "its vendor")
	faction = "Horde"
end)

T.case("the route's ranks: each lifts the cap it is learned under (75 -> 150, 150 -> 225)", function()
	local L = ns.L
	for line, name in pairs(LINES) do
		local list = ns.Ranks.ForRoute(line)
		T.eq(#list, 3, name .. ": three ranks")
		T.eq(list[1] and list[1].cap, 75, name .. ": the first lifts 75")
		T.eq(list[1] and list[1].newCap, 150, name .. ": to 150")
		T.eq(list[1] and list[1].name, L["Journeyman"], name .. ": Journeyman")
		T.eq(list[2] and list[2].cap, 150, name .. ": the second lifts 150")
		T.eq(list[2] and list[2].name, L["Expert"], name .. ": Expert")
		T.eq(list[3] and list[3].name, L["Artisan"], name .. ": Artisan")
		for _, r in ipairs(list) do
			T.ok(r.skill <= r.cap, name .. " " .. r.name .. ": learnable at or before the cap (" .. r.skill .. ")")
		end
	end
	T.eq(ns.Ranks.RankName(129, 150), L["Journeyman"], "RankName(line, cap)")
	T.eq(ns.Ranks.RankName(225), L["Expert"], "RankName(cap)")
	T.eq(ns.Ranks.RankName(129, 999), nil, "no such rank")
end)

T.case("Fishing's ranks, moved from the gathering page: book at 125, Nat Pagle's quest at 225", function()
	local f = ns.Ranks[356]
	T.ok(f, "Fishing is in Ranks.lua")
	T.eq(f[225].how, "book", "Expert from a book")
	T.eq(f[225].item, 16083, "Expert Fishing - The Bass and You")
	T.eq(f[225].at, 125, "at 125")
	T.eq(f[225].who[1], 2626, "sold by Old Man Heming")
	T.eq(f[300].quests[1].id, 6607, "Nat Pagle, Angler Extreme")
	T.eq(f[300].quests[1].who[1], 12919, "from Nat Pagle")
	T.eq(f[300].at, 225, "at 225")
	T.eq(f[300].level, 35, "level 35")
	for _, id in ipairs({ 2626, 12919 }) do
		local who = Where.Npc(id)
		T.ok(who, "NPC " .. id .. " is in the tables")
	end
	faction = "Alliance"
	local list = ns.Ranks.ForRoute(356)
	T.eq(list[3].quest, 6607, "the route's Artisan: the quest, for either side")
	faction = "Horde"
end)

-- The 2026-12-08 facts check: fees two sources agree on, and the trainer the second source placed.
T.case("rank fees and costs the route and the profession pages show", function()
	local function Fee(line, cap) local info = Where.RankInfo(line, cap) return info and info.cost end
	T.eq(Fee(165, 225), 5000, "Expert Leatherworking: 50s")
	T.eq(Fee(165, 300), 50000, "Artisan Leatherworking: 5g")
	T.eq(Fee(197, 300), 50000, "Artisan Tailoring: 5g")
	T.eq(Fee(164, 300), 50000, "Artisan Blacksmithing: 5g")
	T.eq(Fee(356, 225), 10000, "the Expert Fishing book: 1g")
	local fishing = ns.Ranks.ForRoute(356)
	T.eq(fishing[2] and fishing[2].fee, 10000, "the route's Expert Fishing row carries the book's 1g")
	-- (Settled 2026-12-08: the sources that disagreed did so by the Honored 10%; the full fees are
	-- 5s / 50s / 5g in every crafting profession.)
	for _, line in ipairs({ 171, 164, 333, 197, 202, 165 }) do
		T.eq(Fee(line, 150), 500, "Journeyman " .. line .. ": 5s")
		T.eq(Fee(line, 225), 5000, "Expert " .. line .. ": 50s")
		T.eq(Fee(line, 300), 50000, "Artisan " .. line .. ": 5g")
	end
	local route = ns.Ranks.ForRoute(171)
	T.eq(route[3] and route[3].fee, 50000, "the route's Artisan Alchemy row: 5g at Neutral")
end)

T.case("Bena Winterhoof teaches Journeyman Alchemy in Thunder Bluff", function()
	faction = "Horde"
	local listed = false
	for _, id in ipairs(ns.Ranks[171][150].who) do if id == 3009 then listed = true end end
	T.ok(listed, "in Journeyman Alchemy's trainers")
	local who, place = Where.Npc(3009)
	T.eq(who, "Bena Winterhoof", "placed for the Horde")
	T.eq(place and place.mapID, 1456, "in Thunder Bluff")
end)

-- Katoom the Angler (14740): Artisan Fishing for the Horde from 200 (Professionally Lost's Data/Gather.lua,
-- the owner's word, 2026-12-08); the Alliance keeps Nat Pagle's quest at 225.
T.case("Katoom the Angler: the Horde's Artisan Fishing trainer from 200; the Alliance keeps the quest", function()
	faction = "Horde"
	local rank = ns.Ranks.ForRoute(356)[3]
	T.eq(rank.kind, "trainer", "Horde: a trainer")
	T.eq(rank.npcs and rank.npcs[1], 14740, "Katoom the Angler")
	T.eq(rank.skill, 200, "from skill 200")
	T.eq(rank.cap, 225, "lifts the cap from 225")
	T.eq(rank.level, 35, "level 35")
	T.eq(rank.quest, nil, "no quest for the Horde")
	local who, place = Where.Npc(14740)
	T.eq(who, "Katoom the Angler", "placed for the Horde")
	T.eq(place and place.mapID, 1425, "in The Hinterlands (map 1425)")
	faction = "Alliance"
	rank = ns.Ranks.ForRoute(356)[3]
	T.eq(rank.kind, "quest", "Alliance: Nat Pagle's quest")
	T.eq(rank.quest, 6607, "quest 6607")
	T.eq(rank.skill, 225, "at 225")
	faction = "Horde"
end)

return T.done()
