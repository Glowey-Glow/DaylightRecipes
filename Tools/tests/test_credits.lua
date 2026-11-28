-- Credits and Licenses (Core.lua, Help): ForeverDB.net's attribution, the term its license adds under
-- GPL-3.0 section 7(b), is shown word for word in English in every language: "Data from ForeverDB.net
-- (https://foreverdb.net)." It is never a translated text (no locale carries it or a translation of
-- it); the rest of the credits stay translated.
-- luacheck: globals ADDON_ROOT
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
local ATTRIBUTION = "Data from ForeverDB.net (https://foreverdb.net)."
local LOCALES = { "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }

T.case("shown in English after the translated credits", function()
	local core = read("Core.lua")
	local at = core:find('.. " ' .. ATTRIBUTION .. '"', 1, true)
	T.ok(at ~= nil, "Core.lua adds the attribution as it is, outside L[]")
	local credits = core:find('L["Credits and Licenses"]', 1, true)
	T.ok(credits ~= nil and at > credits and at - credits < 1200, "right after the credits' first text")
end)

T.case("no language translates it", function()
	for _, loc in ipairs(LOCALES) do
		-- Each locale's credits, as the game reads them in that language.
		local ns = { LOCALE = loc, L = {} }
		assert(loadstring(read("Locales/" .. loc .. ".lua"), "@" .. loc))("DaylightRecipes", ns)
		local found = 0
		for key, value in pairs(ns.L) do
			if type(value) == "string" and key:find("Glowey's Recipes is by Glowey", 1, true) then
				found = found + 1
				T.ok(not key:find("foreverdb", 1, true), loc .. ": the attribution isn't in the text to translate")
				T.ok(not value:lower():find("foreverdb", 1, true), loc .. ": nor in its translation")
			end
		end
		T.eq(found, 1, loc .. ": its credits are translated")
	end
end)

return T.done()
