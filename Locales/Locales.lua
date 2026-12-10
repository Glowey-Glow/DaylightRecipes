-- Glowey's Recipes' own text in the player's language.
-- The English text is the key and the fallback: L["Recipes"] gives "Recipes" when the
-- language has no line for it, so a missing line never breaks anything.
-- Each language has a file next to this one that returns at once unless the game runs in that
-- language, then fills L["English"] = "Translation". Keys are whole sentences with
-- string.format holes, never sentences glued from pieces, since word order differs.
-- Saved data, setting keys, dropdown value keys, slash words and macro names stay English.

local ADDON, ns = ...

-- The engine is GloweyLib's Locale.lua (Libs\GloweyLib, loaded just before this file): ns.L,
-- ns.LOCALE (Daylight UI's own pick while it runs, else the Language picked on the General page of
-- Glowey's Plugins window, else the game's; enGB reads enUS, esMX esES) and ns.Plural ("key": the
-- English key of the right form for n, translated; Russian's 2-4 form under "<many>|few"). The
-- game's own words (GAME below) stay in the game's language.

-- Keys whose English is word for word one of the game's global strings (same case, punctuation
-- and holes), in the same sense: on a non-English client the game's own translation stands in
-- for ours, which stays as the fallback when the client lacks the global. English clients keep
-- ours. Left out on purpose: same words in another sense (Missing, Recommended, Remove, Queued,
-- Recipe, Poisons, Clear, Guide), "Recipes" (also the plugin's short name on DaylightUI's rail),
-- and "Skill-ups" and "Auction House", whose game words are too long for where they sit.
-- (The game's words don't stand in for ours on an English game, nor for ours picked in another
-- language than the game's.)
local GAME = {
	["%d%%"] = "PERCENTAGE_STRING",
	["Apprentice"] = "APPRENTICE",
	["Artisan"] = "ARTISAN",
	["Chest"] = "INVTYPE_CHEST",
	["Cooking"] = "PROFESSIONS_COOKING",
	["Create"] = "CREATE_PROFESSION",
	["Disenchant"] = "ROLL_DISENCHANT",
	["Done"] = "DONE",
	["Drop"] = "BATTLE_PET_SOURCE_1",
	["Enchant"] = "ENSCRIBE",
	["Expert"] = "EXPERT",
	["Favorites"] = "PROFESSIONS_CATEGORY_FAVORITE",
	["Feet"] = "INVTYPE_FEET",
	["First Aid"] = "PROFESSIONS_FIRST_AID",
	["Hands"] = "INVTYPE_HAND",
	["Head"] = "INVTYPE_HEAD",
	["Journeyman"] = "JOURNEYMAN",
	["Later"] = "CHARACTER_UPGRADE_POPUP_LATER",
	["Legs"] = "INVTYPE_LEGS",
	["Level %d"] = "UNIT_LEVEL_TEMPLATE",
	["No"] = "NO",
	["Other"] = "OTHER",
	["Profession"] = "GUILD_ROSTER_DROPDOWN_PROFESSION",
	["Professions"] = "TRADE_SKILLS",
	["Quest"] = "BATTLE_PET_SOURCE_2",
	["Remove Favorite"] = "BATTLE_PET_UNFAVORITE",
	["Search"] = "SEARCH",
	["Set Favorite"] = "BATTLE_PET_FAVORITE",
	["Shoulder"] = "INVTYPE_SHOULDER",
	["Total"] = "TOTAL",
	["Vendor"] = "BATTLE_PET_SOURCE_3",
	["Waist"] = "INVTYPE_WAIST",
	["Weapons"] = "AUCTION_CATEGORY_WEAPONS",
	["Wrist"] = "INVTYPE_WRIST",
	["Yes"] = "YES",
}

-- ns.Plural(n, one, many[, few]): one and many are whole English sentences ("%d recipe you don't
-- know" / "%d recipes you don't know"); few is Russian's 2-4 form, which defaults to many and is
-- found in ruRU.lua under the key "<many>|few" when a language needs it.
ns.Locale.New(ADDON, ns, GAME, { plural = "key" })

-- A keyword in a sentence (a setting or button name, an amount) in the game's gold, the same gold
-- as the tour's key-point band. Passed as a %s argument: color codes never go in the locale strings.
-- (Tours use Guide.Pop, the accent.)
function ns.Gold(text)
	return "|cffffd100" .. tostring(text) .. "|r"
end
