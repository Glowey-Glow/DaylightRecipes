-- Glowey's Recipes: Profit's words, which live in our Locales (its page reads them through
-- DaylightRecipes.API.L and API.Plural): each language as the game reads it, through GloweyLib's
-- real Locale.lua ("key" plurals, Russian's "|few").
--   * The count line under the list (rows hidden by the profit floors, 5.1.0; was the empty list's
--     line of 4.1.1) has a singular and a plural, and Plural picks the right one in every language
--     (Russian one / few / many).
--   * The recipe tooltip's labels are Title Case keys (4.1.1), each translated; the old keys are
--     gone from every language, and from every file of Recipes' and Profit's own.
-- luacheck: globals ADDON_ROOT GetLocale DaylightUI
-- luacheck: read globals T GloweyLocale
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
local LOCALES = { "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }
local ONE = "%d recipe under the floors."
local MANY = "%d recipes under the floors."
local LABELS = { "(Makes %s)", "Materials per Craft", "Profit per Craft",
	-- (2026-12-21: the page's Estimate words.)
	"Sale Estimate After the %d%% Cut", "Profit per Craft (Estimate)",
	"Profit If All Sell (Estimate)", "Materials per Craft (Estimate)",
	"Total Crafting Estimate", "Total Crafting Estimate %s", "Total Crafting Cost %s",
	"Usual Price (14-Day Median)", "Listed at Last Scan", "Price Basis", "Median (14 Days)", "Lowest Posting",
	"7-Day Average", "Median", "Deposit If Unsold (%s)", "Price Days: %d of %d", "No Price History",
	"Nothing these recipes make can be sold on the Auction House.", "Show Recipes", "Known and Learnable", "Spend",
	"%d%% of Gold", "Up to %s of %s.", "Market: %s", "%s return on gold.", "On cooldown: %s left.",
	"First, %s.", "Also: %s", "%s short on %d of %d items: %s used.",
	"Sales aren't known: a plan makes a tenth of what's listed, else 1.", "Not in the plan: %s.",
	"sales not known", "Change Floors", "Estimate", "Exact Costs", "over the budget", "Click: Recipe", "Plan Queued",
	"Plan already queued: see the %s tab.", "Another player's recipes: Profit covers only this character's.",
	"%d more needs a material price.", "%d more need a material price." }
local OLD = { "%d recipes are priced: none sells for more than its materials cost right now.", "(makes %s)",
 "%d recipe has a price: it doesn't sell for more than its materials cost right now.", "%d recipes have a price: none sells for more than its materials cost right now.", "Usual Price (the Week's Median)", "Listed at Your Last Scan", "%d%% of My Gold", "Up to %s of your %s.", "Returns %s on the gold.", "It's on a cooldown.", "Sales are guessed from your scans: the more days, the better.",
	"Sale After the 5% Cut", "Sells for, after the 5% cut", "Usual price (the week's median)", "Listed at your last scan",
	"Sells for, After the 5% Cut", "+%s a craft", "costs %s", "Put in %s, about %s profit after the 5%% cut.", "Learnable Too",
	"Budget", "Up to %s: %d%% of your %s.", "%s margin", "on a cooldown", "price history: %d day of 3", "price history: %d days of 3",
	"On cooldown.", "Sales are estimated from scans: more days, better estimates.", "selling well", "selling slowly",
	"about %d sells a day", "about %d sell a day", "Another player's recipes: Profit covers only your own.",
	-- (5.1.0: the profit floors replaced these.)
	"%d recipe priced: it doesn't sell for more than its materials.",
	"%d recipes priced: none sells for more than its materials.", "no usual price yet", "under 10% return",
	"Profit in All", "Profit in all", "stale price", "No known recipe profits right now.",
	-- (Review: Price Days is 3, 5 or 7, and nothing under the floors shows an amount.)
	"Price history: %d day of 3", "Price history: %d days of 3", "Best Plan",
	"Best recipe under the floors, profit per craft",
	-- (5.3.0: Price Basis and 14 days replaced these.)
	"Usual Price (Week's Median)", "%d of 7", "Price history: %d day of %d", "Price history: %d days of %d",
	"Sale priced at the lower of now and usual.", "Estimate: costs at the higher of now and usual. Check Prices for exact.",
	"Sure: exact costs, a price under a day old, 5 of 7 days.",
	"Sales aren't known: the plan makes up to a tenth of what's listed.",
	-- (Title Case now, as LABELS has them.)
	"Profit per craft (Estimate)", "Profit if all sell (Estimate)", "Total crafting estimate %s" }

-- Our words in one language, as the game loads them (Locales.lua, then that language's file).
local function Words(loc)
	local wasLocale, wasDUI = rawget(_G, "GetLocale"), rawget(_G, "DaylightUI")
	GetLocale = function() return loc end
	DaylightUI = nil
	local ns = { Locale = GloweyLocale.api }
	assert(loadstring(read("Locales/Locales.lua"), "@Locales.lua"))("DaylightRecipes", ns)
	assert(loadstring(read("Locales/" .. loc .. ".lua"), "@" .. loc))("DaylightRecipes", ns)
	GetLocale, DaylightUI = wasLocale, wasDUI
	return ns
end

T.case("the floors' count line: a singular and a plural, in every language", function()
	for _, loc in ipairs(LOCALES) do
		local ns = Words(loc)
		T.eq(ns.LOCALE, loc, loc .. ": loaded in that language")
		local one, many = rawget(ns.L, ONE), rawget(ns.L, MANY)
		T.ok(one, loc .. ": the singular is translated")
		T.ok(many, loc .. ": the plural is translated")
		for _, text in ipairs({ one or "", many or "" }) do
			local _, holes = text:gsub("%%d", "")
			T.eq(holes, 1, loc .. ": one %d in '" .. text .. "'")
			T.eq(select(2, text:gsub("%%", "")), 1, loc .. ": and no other % in it")
		end
		T.eq(ns.Plural(5, ONE, MANY), many, loc .. ": 5 reads the plural")
		if loc == "koKR" or loc == "zhCN" then
			T.eq(ns.Plural(1, ONE, MANY), many, loc .. ": one form for every number")
		else
			T.eq(ns.Plural(1, ONE, MANY), one, loc .. ": 1 reads the singular")
		end
		if loc == "ruRU" then
			local few = rawget(ns.L, MANY .. "|few")
			T.ok(few and few ~= many, "ruRU: a 2-4 form of its own")
			T.eq(ns.Plural(3, ONE, MANY), few, "ruRU: 3 reads the 2-4 form")
			T.eq(ns.Plural(21, ONE, MANY), one, "ruRU: 21 reads the 'one' form")
			T.eq(ns.Plural(12, ONE, MANY), many, "ruRU: 12 reads the plural")
			T.ok(not one:find("он ", 1, true), "ruRU: the 'one' form reads right for 21 too (no 'it')")
		end
	end
end)

T.case("the tooltip's Title Case labels are translated, the old keys gone", function()
	for _, loc in ipairs(LOCALES) do
		local ns = Words(loc)
		for _, key in ipairs(LABELS) do T.ok(rawget(ns.L, key), loc .. ": '" .. key .. "' is translated") end
		for _, key in ipairs(OLD) do T.eq(rawget(ns.L, key), nil, loc .. ": the old '" .. key .. "' is gone") end
	end
end)

-- Recipes' own files and Profit's, as their .toc files list them (GloweyLib's are left out): { file, text }.
local function Sources()
	local out = {}
	for _, toc in ipairs({ "DaylightRecipes.toc", "DaylightRecipesProfit/DaylightRecipesProfit.toc" }) do
		local dir = toc:match("^(.*/)") or ""
		for line in read(toc):gmatch("[^\r\n]+") do
			local file = line:gsub("\\", "/"):match("^([%w_/]+%.lua)%s*$")
			if file and not file:find("^Libs/") then out[#out + 1] = { file = dir .. file, text = read(dir .. file) } end
		end
	end
	return out
end

T.case("the old keys are gone from the source too", function()
	local sources, page = Sources(), nil
	for _, s in ipairs(sources) do
		if s.file == "DaylightRecipesProfit/Page.lua" then page = s.text end
	end
	-- (The search sees Profit's page, and today's word in it: it isn't blind.)
	T.ok(#sources > 50 and page and page:find('"Profit per Craft (Estimate)"', 1, true),
		"both .toc files' sources are read, Profit's page with today's words (" .. #sources .. ")")
	for _, key in ipairs(OLD) do
		local left = {}
		for _, s in ipairs(sources) do
			if s.text:find('"' .. key .. '"', 1, true) then left[#left + 1] = s.file end
		end
		T.eq(table.concat(left, ", "), "", "the old '" .. key .. "' is gone from the source")
	end
end)

return T.done()
