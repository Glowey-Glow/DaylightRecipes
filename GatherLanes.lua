-- GatherLanes.lua: written by Tools/lanes.py; do not edit by hand (run the script again).
--
-- Facts from Professionally Lost by PinnoWasHere: its Data/Lanes.lua (where each faction quests at
-- each level) and Data/SiteZones.lua (gathering zones by skill band, which it notes it made after
-- wow-professions.com's Classic gathering guides). Those files are Professionally Lost's own, All
-- Rights Reserved under its LICENSE.txt; their facts (zone ids, level and skill bands, faction) are
-- used here with its author's permission (2026-11-27: "totally cool" to integrate). This file is
-- not GPL and not part of Glowey's Recipes: Data: it is not covered by that folder's GPL-3.0, and it
-- holds only the numbers, no code or text of Professionally Lost's. Gathering.lua reads it.
-- Owner decision 2026-12-14: where wow-professions.com's Forever gathering guides name other zones
-- (Zephras Isle, Riverglades, Wetlands and Silverpine for Mining; Zephras Isle for Herbalism;
-- Hillsbrad, Duskwood, Feralas and Un'Goro Crater's bands for Skinning), those bands follow the
-- Forever guides (Tools/lanes.py's SITE_FOREVER, made on top of Professionally Lost's).
--
--   ns.GatherLanes[side] = { { from level, to level, { uiMapID, ... } }, ... }
--   ns.GatherBands[skill line][side] = { { from skill, to skill, { uiMapID, ... } }, ... }
--   side: "A" Alliance, "H" Horde. Skill lines: 182 Herbalism, 186 Mining, 393 Skinning.

local _, ns = ...
if not ns.ok then return end

ns.GatherLanes = {
	A = {
		{ 1, 13, { 1429, 1426, 1438 } },   -- Elwynn Forest, Dun Morogh, Teldrassil
		{ 13, 20, { 1436 } },   -- Westfall
		{ 15, 21, { 1439 } },   -- Darkshore
		{ 18, 19, { 1432 } },   -- Loch Modan
		{ 19, 27, { 1433 } },   -- Redridge Mountains
		{ 21, 30, { 1440 } },   -- Ashenvale
		{ 21, 24, { 1442 } },   -- Stonetalon Mountains
		{ 24, 29, { 1437 } },   -- Wetlands
		{ 25, 32, { 1431 } },   -- Duskwood
		{ 30, 50, { 1434 } },   -- Stranglethorn Vale
		{ 32, 33, { 1424 } },   -- Hillsbrad Foothills
		{ 32, 40, { 1417 } },   -- Arathi Highlands
		{ 33, 41, { 1445 } },   -- Dustwallow Marsh
		{ 33, 34, { 1441 } },   -- Thousand Needles
		{ 35, 37, { 1443 } },   -- Desolace
		{ 38, 40, { 2548 } },   -- Riverglades
		{ 40, 40, { 1416 } },   -- Alterac Mountains
		{ 41, 42, { 1418 } },   -- Badlands
		{ 43, 43, { 1435 } },   -- Swamp of Sorrows
		{ 43, 49, { 1446 } },   -- Tanaris
		{ 44, 53, { 1444 } },   -- Feralas
		{ 48, 49, { 1425 } },   -- The Hinterlands
		{ 49, 54, { 1449 } },   -- Un'Goro Crater
		{ 50, 51, { 1427 } },   -- Searing Gorge
		{ 51, 51, { 1419 } },   -- Blasted Lands
		{ 51, 57, { 1428 } },   -- Burning Steppes
		{ 51, 58, { 1422 } },   -- Western Plaguelands
		{ 52, 53, { 1447 } },   -- Azshara
		{ 52, 56, { 1448 } },   -- Felwood
		{ 54, 59, { 1452 } },   -- Winterspring
		{ 57, 58, { 1423 } },   -- Eastern Plaguelands
		{ 59, 60, { 1451 } },   -- Silithus
	},
	H = {
		{ 1, 13, { 1411, 1412, 1420 } },   -- Durotar, Mulgore, Tirisfal Glades
		{ 13, 15, { 1421 } },   -- Silverpine Forest
		{ 15, 26, { 1413, 1442 } },   -- The Barrens, Stonetalon Mountains
		{ 21, 28, { 1440 } },   -- Ashenvale
		{ 22, 32, { 1424 } },   -- Hillsbrad Foothills
		{ 28, 34, { 1441 } },   -- Thousand Needles
		{ 32, 39, { 1417 } },   -- Arathi Highlands
		{ 34, 41, { 1443 } },   -- Desolace
		{ 36, 51, { 1434 } },   -- Stranglethorn Vale
		{ 37, 48, { 1445 } },   -- Dustwallow Marsh
		{ 38, 39, { 1416 } },   -- Alterac Mountains
		{ 39, 40, { 1418 } },   -- Badlands
		{ 40, 51, { 1435 } },   -- Swamp of Sorrows
		{ 41, 48, { 1446 } },   -- Tanaris
		{ 43, 50, { 1444 } },   -- Feralas
		{ 48, 49, { 1425 } },   -- The Hinterlands
		{ 49, 54, { 1449 } },   -- Un'Goro Crater
		{ 50, 51, { 1419 } },   -- Blasted Lands
		{ 51, 52, { 1427, 1428 } },   -- Searing Gorge, Burning Steppes
		{ 51, 54, { 1447 } },   -- Azshara
		{ 52, 59, { 1448, 1452 } },   -- Felwood, Winterspring
		{ 56, 58, { 1422, 1423 } },   -- Western Plaguelands, Eastern Plaguelands
		{ 59, 60, { 1451 } },   -- Silithus
	},
}

ns.GatherBands = {
	[182] = {
		A = {
			{ 1, 70, { 1429, 1438, 1426, 2521 } },   -- Elwynn Forest, Teldrassil, Dun Morogh, Zephras Isle
			{ 70, 115, { 1432, 1439 } },   -- Loch Modan, Darkshore
			{ 115, 170, { 1424, 1437, 1442 } },   -- Hillsbrad Foothills, Wetlands, Stonetalon Mountains
			{ 170, 205, { 1434, 1417 } },   -- Stranglethorn Vale, Arathi Highlands
			{ 205, 230, { 1446, 1427 } },   -- Tanaris, Searing Gorge
			{ 230, 270, { 1425 } },   -- The Hinterlands
			{ 270, 300, { 1448 } },   -- Felwood
		},
		H = {
			{ 1, 70, { 1411, 1412, 1420, 2521 } },   -- Durotar, Mulgore, Tirisfal Glades, Zephras Isle
			{ 70, 115, { 1413, 1421 } },   -- The Barrens, Silverpine Forest
			{ 115, 170, { 1424, 1437, 1442 } },   -- Hillsbrad Foothills, Wetlands, Stonetalon Mountains
			{ 170, 205, { 1434, 1417 } },   -- Stranglethorn Vale, Arathi Highlands
			{ 205, 230, { 1446, 1427 } },   -- Tanaris, Searing Gorge
			{ 230, 270, { 1425 } },   -- The Hinterlands
			{ 270, 300, { 1448 } },   -- Felwood
		},
	},
	[186] = {
		A = {
			{ 1, 65, { 1429, 1439, 1426, 2521 } },   -- Elwynn Forest, Darkshore, Dun Morogh, Zephras Isle
			{ 65, 125, { 1424, 1433, 1440, 1437 } },   -- Hillsbrad Foothills, Redridge Mountains, Ashenvale, Wetlands
			{ 125, 175, { 1417, 1443, 1441, 2548 } },   -- Arathi Highlands, Desolace, Thousand Needles, Riverglades
			{ 175, 245, { 1425, 1446 } },   -- The Hinterlands, Tanaris
			{ 245, 275, { 1449, 1419, 1448 } },   -- Un'Goro Crater, Blasted Lands, Felwood
			{ 275, 300, { 1449, 1423, 1452, 1428 } },   -- Un'Goro Crater, Eastern Plaguelands, Winterspring, Burning Steppes
		},
		H = {
			{ 1, 65, { 1411, 1412, 1420, 2521 } },   -- Durotar, Mulgore, Tirisfal Glades, Zephras Isle
			{ 65, 125, { 1424, 1440, 1413, 1421 } },   -- Hillsbrad Foothills, Ashenvale, The Barrens, Silverpine Forest
			{ 125, 175, { 1417, 1443, 1441, 2548 } },   -- Arathi Highlands, Desolace, Thousand Needles, Riverglades
			{ 175, 245, { 1425, 1446 } },   -- The Hinterlands, Tanaris
			{ 245, 275, { 1449, 1419, 1448 } },   -- Un'Goro Crater, Blasted Lands, Felwood
			{ 275, 300, { 1449, 1423, 1452, 1428 } },   -- Un'Goro Crater, Eastern Plaguelands, Winterspring, Burning Steppes
		},
	},
	[393] = {
		A = {
			{ 1, 75, { 1426 } },   -- Dun Morogh
			{ 75, 115, { 1432 } },   -- Loch Modan
			{ 115, 155, { 1437 } },   -- Wetlands
			{ 150, 225, { 1424, 1431 } },   -- Hillsbrad Foothills, Duskwood
			{ 225, 250, { 1444 } },   -- Feralas
			{ 250, 300, { 1449 } },   -- Un'Goro Crater
		},
		H = {
			{ 1, 75, { 1411 } },   -- Durotar
			{ 75, 125, { 1413 } },   -- The Barrens
			{ 125, 205, { 1441 } },   -- Thousand Needles
			{ 150, 225, { 1424 } },   -- Hillsbrad Foothills
			{ 225, 250, { 1444 } },   -- Feralas
			{ 250, 300, { 1449 } },   -- Un'Goro Crater
		},
	},
}
