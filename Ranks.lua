-- How each profession's ranks are learned on this game version, looked up (2026-11-20), not
-- inferred: the profession pages' next train stop (GatherPage.lua's TrainStop) reads it through
-- Where.RankInfo. The recipe data has no such list.
--
--   ns.Ranks[skill line][the rank's cap: 150 Journeyman, 225 Expert, 300 Artisan] = {
--     how    "trainer" (left out) | "book" | "quest"
--     at     the skill it can be learned from (50, 125, 200: before your cap, not at it)
--     level  the character level it asks for (none for Cooking, First Aid, Mining, Herbalism, Skinning)
--     cost   copper, where the source says (a trainer's price, a book's)
--     who    who teaches it or sells the book: NPC ids of the data's tables (their places and
--            factions come from there). Left out: any trainer of the profession (Journeyman
--            Cooking and First Aid), found from the recipe data.
--     item   the book
--     quests { { id, name (English; the game's own is shown when it has it), side "A" | "H" | nil,
--              who = { NPC id }, bring = { { itemID, count }, ... } } }
--     trainer { side, at, level, who }: a trainer of one side that teaches a book or quest rank
--              sooner (Fishing's Katoom); the route takes it for that side
--   }
--
-- Sources, and what each is good for:
--   * ForeverDB.app's profession pages (the ladder: skill, level, price, trainer / book / quest),
--     its spell pages' Trainers tables (who teaches a rank spell: marked "db" below), and its
--     item, NPC and quest pages (the books, their vendors, the quests).
--   * Where ForeverDB lists no trainer for a rank spell (every Artisan rank, most Expert ones,
--     most Alliance trainers), the lists are those the Forever trainer guides at
--     wow-professions.com and warcrafttavern.com agree on (marked "guides"): each NPC checked by
--     id and name against ForeverDB's NPC page and this plugin's NPC tables, but its rank is the
--     guides' word, not a database's. A trainer of a higher rank also teaches the lower ones
--     (ForeverDB shows it for Josef Gregorian, Bengus Deepforge, Hgarth, Doctor Herbert Halsey).
--   * Left out: trainers named by one guide only or whose NPC id could not be found, and the
--     Apprentice-only trainers.
--   * EG Link's recorded trainer windows (Data from Efficient Games, https://efficient.games, CC BY
--     4.0; checked 2026-12-14, builds to 1.60.1.71346): marked "eg" below. They added Master
--     Mycologist Shurome (Alchemy to Artisan), Kaylaena Springwhisper (Engineering to Artisan),
--     Vanessa Sellers (Dalaran, Enchanting to Expert), Brom Killian (Mining) and the Herbalism and
--     Skinning trainers. Re-checked 2026-12-17 (builds to 1.60.1.71427) for the "db" rows: "db, eg"
--     names the ones a recorded trainer window confirms teaching that rank; the rest are in no
--     recorded window (nobody opened it there: not a "no"), and no window contradicts one.
--     Gathering ranks ask no character level there (level 0 at every trainer and
--     build), the crafting ranks 10 / 20 / 35. (Expert Leatherworking: Una and Telonis ask 125,
--     Hahrana Ironhide and Drakk Stonehand 100; one skill per rank here, so 125.)
--   * Rank fees (settled 2026-12-08): the full fee, what a trainer asks at Neutral or Friendly, is
--     5s / 50s / 5g for Journeyman / Expert / Artisan in every crafting profession. The sources that
--     disagreed did so by exactly the Honored discount (the game takes 10% off from Honored on:
--     Calc.lua's DISCOUNT, worked out from the prices the account's characters paid): ForeverDB.net's
--     "Classic data" ladder has 4s 50c / 45s / 4g 50s for some professions, and CMaNGOS classic-db's
--     sniffed trainer lists (npc_trainer, GPL-3.0) have the same mix (Alchemy Journeyman 450 at 12
--     trainers, Expert 5000, Artisan 45000; Enchanting 500 / 5000 / 50000; Blacksmithing Artisan
--     50000, Expert 4500): each one either the full fee or 0.9 of it, never anything else. The
--     wow-professions.com Forever guides give 5s / 50s / 5g (Leatherworking, Tailoring). The fee a
--     page shows is this character's (Ranks.Priced: less its discount with the trainer's faction).
--     The book and quest ranks (Cooking, First Aid, Fishing): skill and price as both the
--     wow-professions.com and warcrafttavern.com Forever guides give them (ForeverDB's item page
--     agrees on the Expert Fishing book's 1g).
--   * Bena Winterhoof (3009, Thunder Bluff): a Journeyman Alchemy trainer in both guides; ForeverDB.net
--     has her as "Expert Alchemist", seen in Forever (a trainer's title is one tier above what it
--     teaches). Her place is in Glowey's Recipes: Data (Data/ForeverDB.lua).
--   * Annora (11073): the Artisan Enchanting trainer, both factions, inside the Uldaman dungeon
--     (confirmed in game by the owner, 2026-12-08; Polestar's Codex has her in the "uldaman"
--     instance, "Master Enchanter", trainer:333; both guides). Her record in the data names the
--     place, Uldaman, with no spot on a map: pages name the place and offer no waypoint.
-- Facts only; no text or code from those sites or from any addon.
local _, ns = ...
if not ns.ok then return end

local function join(...)
	local out, seen = {}, {}
	for _, list in ipairs({ ... }) do
		for _, id in ipairs(list) do
			if not seen[id] then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end
	return out
end

-- (Each rank's own trainers; a rank's `who` is its own and every higher rank's.)
local ALCH = {
	j = { 3347, 4611, 2837,                               -- db: Yelmak, Doctor Herbert Halsey, Jaxin Chong (db, eg: Yelmak, Halsey)
		4609, 2391, 5499, 5177, 11042, 3964, 4900,          -- guides
		3009 },                                             -- guides + ForeverDB.net: Bena Winterhoof
	e = { 4611, 4160 },                                   -- db, eg: Halsey; guides, eg: Ainethil
	a = { 1386, 7948,                                     -- guides: Rogvar, Kylanna Windwhisper
		259585 },                                           -- eg: Master Mycologist Shurome (Felwood, both sides)
}
local SMITH = {
	j = { 1383, 4596, 3478, 276067, 10276, 4258, 3136, 252479,   -- db (db, eg: 1383, 4596, 4258)
		2998, 5511 },                                              -- guides
	e = { 4258, 3355 },                                   -- db, eg: Bengus Deepforge; guides, eg: Saru Steelfury
	a = { 2836 },                                         -- guides: Brikk Keencraft
}
local ENCH = {
	j = { 3345, 11074,                                    -- db, eg: Godan, Hgarth
		3011, 4616, 1317, 5157, 4213, 7949 },               -- guides
	e = { 11074, 11072,                                   -- db, eg: Hgarth; guides: Kitta Firewind
		251978 },                                           -- eg: Vanessa Sellers (Dalaran)
	a = { 11073 },                                        -- guides, Polestar, the owner (2026-12-08): Annora, inside Uldaman
}
local TAILOR = {
	j = { 3363, 3004, 11049, 5153, 252380, 251991,        -- db (db, eg: 3363, 11049, 252380)
		3704, 4159, 5567, 2627 },                           -- guides
	e = { 4576, 1346 },                                   -- db, eg: Josef Gregorian; guides, eg: Georgio Bolero
	a = { 2399, 11052 },                                  -- guides: Daryl Stack, Timothy Worthington
}
local ENGI = {
	j = { 3412,                                           -- db, eg: Nogg
		11031, 11029, 5518, 1676 },                         -- guides
	e = { 11017, 5174 },                                  -- guides: Roxxik, Springspindle Fizzlegear
	a = { 8736,                                           -- guides: Buzzek Bracketswing
		249235 },                                           -- eg: Kaylaena Springwhisper
}
local LEATHER = {
	j = { 252376,                                         -- db, eg: Emerii Tallgust
		3365, 11084, 4588, 1385, 3703, 11081, 5127, 5564, 3967 },   -- guides
	e = { 3007, 4212 },                                   -- guides: Una, Telonis
	a = { 11098, 11097 },                                 -- guides: Hahrana Ironhide, Drakk Stonehand
}
-- (Every mining trainer but the starting zones' Junior ones teaches all three ranks: db for the
-- first ten, the guides for the last three; eg, re-checked 2026-12-17: 3175, 3357, 3001, 8128, 252388, 257022.)
local MINERS = { 3175, 3357, 3001, 3555, 1681, 1701, 3137, 8128, 252388, 257022, 4254, 5513, 6297,
	4598 }                                                -- eg: Brom Killian (Undercity)
-- (Herbalism and Skinning: every trainer EG Link recorded teaching the ranks teaches all three.)
local HERBALISTS = { 3404, 4614, 3013, 4204, 3185, 257021, 12025 }
-- (Journeyman Fishing: every trainer EG Link recorded teaching it, Krix in the Riverglades too.)
local FISHERS = { 1651, 1683, 2834, 3028, 3179, 3332, 4573, 5941, 12032, 251992, 257008, 260558 }
local SKINNERS = { 7088, 7087, 7089, 1292, 6291, 6306, 6289, 6387, 8144, 6288, 6295, 257003, 257024 }
-- A gathering profession's trained ranks: no character level (eg), the full fees.
local function gathered(who)
	return {
		[150] = { at = 50, cost = 500, who = who },
		[225] = { at = 125, cost = 5000, who = who },
		[300] = { at = 200, cost = 50000, who = who },
	}
end

-- The full fees (at Neutral) of the trained ranks: Journeyman 5s, Expert 50s, Artisan 5g, the same in
-- every crafting profession (see the header: "Rank fees").
local FEES = { 500, 5000, 50000 }

local function trained(t, costs)
	return {
		[150] = { at = 50, level = 10, cost = costs[1], who = join(t.j, t.e, t.a) },
		[225] = { at = 125, level = 20, cost = costs[2], who = join(t.e, t.a) },
		[300] = { at = 200, level = 35, cost = costs[3], who = t.a },
	}
end

ns.Ranks = {
	[171] = trained(ALCH, FEES),
	[164] = trained(SMITH, FEES),
	[333] = trained(ENCH, FEES),
	[197] = trained(TAILOR, FEES),
	[202] = trained(ENGI, FEES),
	[165] = trained(LEATHER, FEES),
	[186] = gathered(MINERS),
	[182] = gathered(HERBALISTS),
	[393] = gathered(SKINNERS),
	-- Cooking: Expert from the Expert Cookbook (two vendors, one a faction), Artisan from Dirge
	-- Quikcleave's quest in Gadgetzan.
	[185] = {
		[150] = { at = 50, cost = 500 },
		[225] = { how = "book", at = 125, cost = 10000, item = 16072, who = { 3955, 12033 } },
		[300] = { how = "quest", at = 225, level = 35, quests = {
			{ id = 6610, name = "Clamlette Surprise", who = { 8125 }, bring = { { 12207, 12 }, { 7974, 10 }, { 8932, 20 } } },
		} },
	},
	-- First Aid: Expert from "Expert First Aid - Under Wraps" (two vendors, one a faction), Artisan
	-- from the Triage quest of your faction's doctor.
	[129] = {
		[150] = { at = 50, cost = 500 },
		[225] = { how = "book", at = 125, cost = 10000, item = 16084, who = { 2805, 13476 } },
		[300] = { how = "quest", at = 225, level = 35, quests = {
			{ id = 6624, name = "Triage", side = "A", who = { 12939 } },
			{ id = 6622, name = "Triage", side = "H", who = { 12920 } },
		} },
	},
	-- Fishing (moved here from GatherPage.lua's FISHING_RANKS, its facts unchanged): Journeyman from
	-- any fishing trainer, Expert from the Expert Fishing book Old Man Heming sells in Booty Bay,
	-- Artisan from Nat Pagle's quest in Dustwallow Marsh (the capitals' fishing trainers send you).
	-- Katoom the Angler (14740, Horde, The Hinterlands) also trains Artisan Fishing to the Horde from
	-- skill 200, level 35: SOURCE Professionally Lost (Data/Gather.lua fishing.ranks, generated from
	-- CMaNGOS classic-db; PinnoWasHere's permission, 2026-12-04). No second source: the client's tables
	-- name no trainer list, gossip or quest for him (Artisan Fishing 18248 is taught by spells 18249 and
	-- 19890, neither tied to an NPC; CollectableSourceVendorSparse has him only as a vendor at The
	-- Hinterlands 47), ForeverDB.net and Polestar's Codex list him as a fishing trainer with no rank,
	-- and the wow-professions.com / warcrafttavern.com Forever guides name him for Journeyman only (pl-merge
	-- verify/facts-B.md, 2026-12-07). Added on the owner's word (2026-12-08: PL is a valid source).
	-- Ranks.ForRoute gives him to the Horde (learnable at 200, before the quest's 225, as PL picks).
	[356] = {
		[150] = { at = 50, level = 10, cost = 500, who = FISHERS },   -- (eg: Journeyman Fishing 7731, level 10, 5s)
		[225] = { how = "book", at = 125, level = 20, cost = 10000, item = 16083, who = { 2626 } },
		[300] = { how = "quest", at = 225, level = 35, quests = {
			{ id = 6607, name = "Nat Pagle, Angler Extreme", who = { 12919 } },
		}, trainer = { side = "H", at = 200, level = 35, who = { 14740 } } },
	},
}

-- ---------------------------------------------------------------------------------------------
-- For the route (RouteGuide.lua) and the pages: rank names, and each rank in the route's shape
-- ---------------------------------------------------------------------------------------------
local L = ns.L
local Ranks = ns.Ranks

local RANK_SHOWN = { [75] = L["Apprentice"], [150] = L["Journeyman"], [225] = L["Expert"], [300] = L["Artisan"] }

-- A rank's name by the cap it lifts the skill to (150: Journeyman). `line` is the profession's, for
-- callers that have it (every profession's ranks are named alike).
function Ranks.RankName(line, cap)
	if cap == nil and type(line) == "number" and RANK_SHOWN[line] then cap = line end
	return RANK_SHOWN[cap]
end

-- The ranks of profession `line` as the route reads them, lowest first:
-- { { skill (learned from), cap (the cap it lifts: 75, 150, 225), newCap, kind = "trainer" | "book" |
--   "quest", name, fee, npcs = { npc } (nil: any trainer of the profession), level, item, quest,
--   questName, bring = { { itemID, count } }: what the quest asks, Clamlette Surprise's } }. Ranks.lua keys each rank by the cap it lifts the skill to; the route by the cap it
-- lifts the skill from (Professionally Lost's guides did so).
function Ranks.ForRoute(line)
	local by = Ranks[line]
	local out = {}
	if type(by) ~= "table" then return out end
	local side = ns.Faction and ns.Faction() or nil
	for _, newCap in ipairs({ 150, 225, 300 }) do
		local rec = by[newCap]
		if type(rec) == "table" and type(rec.at) == "number" then
			local rank = { skill = rec.at, cap = newCap - 75, newCap = newCap, kind = rec.how or "trainer",
				name = Ranks.RankName(line, newCap), fee = rec.cost, npcs = rec.who, level = rec.level, item = rec.item }
			-- (A trainer of this side's that teaches the rank sooner than the book or quest: Katoom.)
			local t = type(rec.trainer) == "table" and rec.trainer or nil
			if t and (not t.side or t.side == side) and type(t.at) == "number" and t.at < rec.at then
				rank.skill, rank.kind, rank.npcs, rank.level, rank.fee, rank.item = t.at, "trainer", t.who, t.level or rec.level, t.cost, nil
			elseif rec.how == "quest" and type(rec.quests) == "table" then
				for _, q in ipairs(rec.quests) do
					if not q.side or q.side == side then
						rank.quest, rank.questName, rank.npcs = q.id, q.name, q.who
						rank.level = q.level or rec.level
						rank.bring = q.bring
						break
					end
				end
			end
			Ranks.Priced(rank)
			out[#out + 1] = rank
		end
	end
	return out
end

-- A rank's fee as this character pays it: the full fee (Ranks.lua's) less the game's discount for
-- its standing with each NPC's faction (Calc.Paid), the cheapest of the NPCs it can reach; those
-- NPCs put cheapest first (stable); paid holds each one's fee, for the page that names the nearest.
function Ranks.Priced(rank)
	local Calc, W = ns.Calc, ns.Where
	if type(rank.fee) ~= "number" or rank.fee <= 0 or type(rank.npcs) ~= "table" or not (Calc and Calc.Paid) then return rank end
	local list, paid, best = {}, {}, nil
	for i, npc in ipairs(rank.npcs) do
		list[i] = npc
		local id = type(npc) == "table" and npc[1] or npc
		paid[npc] = (Calc.Paid(rank.fee, id))
		if (not W or not W.Npc or W.Npc(id)) and (not best or paid[npc] < best) then best = paid[npc] end
	end
	local order = {}
	for i, npc in ipairs(list) do order[npc] = i end
	table.sort(list, function(a, b)
		if paid[a] ~= paid[b] then return paid[a] < paid[b] end
		return order[a] < order[b]
	end)
	-- (paid: each NPC's fee for this character, so a page naming the nearest one shows its own fee.)
	rank.npcs, rank.fee, rank.paid = list, best or rank.fee, paid
	return rank
end
