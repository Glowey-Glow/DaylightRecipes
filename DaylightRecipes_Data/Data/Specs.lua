-- Glowey's Recipes: Data (GPL-3.0-only, LICENSE.md). Written by hand; each value is a fact from the
-- source below, nothing else.
-- The trainers that teach only one profession specialization's recipes, read from ForeverRecipes'
-- Data/Sources.lua (`Trainers`, by Ismail, GPL-3.0, from ForeverDB.app and CMaNGOS Classic DB): a
-- recipe every one of whose trainers is in one specialization's set is that specialization's.
-- Data: ForeverDB.net (https://foreverdb.net). Reuse requires this credit (GPL-3.0 section 7(b)).
-- specialization spell -> { npc... }
local _, ns = ...

ns.SpecTrainers = {
	[9788] = { 5164, 7230, 11177 },   -- Armorsmith
	[9787] = { 7231, 7232, 11146, 11178 },   -- Weaponsmith
	[10656] = { 7866, 7867 },   -- Dragonscale
	[10658] = { 7868, 7869 },   -- Elemental
	[10660] = { 7870, 7871 },   -- Tribal
	[20219] = { 7406, 7944 },   -- Gnomish
	[20222] = { 8126, 8738 },   -- Goblin
}
