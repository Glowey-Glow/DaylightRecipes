-- Every text the code shows has its line in all six tables of Locales/, in the whole addon: Tools/locales.py reads the files in the
-- root only, so a key used in UI/, Modules/ or Data/ alone was missed there.
--   A1 the reader below, on a text of its own      A2 the files, from both .toc files
--   A3 no line missing, language by language       A4 the same placeholders in the same order
--   A5 Russian's "<many>|few" for every Plural pair
-- Lines nothing uses are said in the log and counted in the ok line; they fail nothing, as in locales.py. GloweyLib's own texts
-- count as used (it takes its words from the addon's table) and are never asked for here.
-- Not here: a key the code puts together or takes from a variable (Can.lua's LINE_NAME, RoutePage.lua's s.label), and whether a
-- translation is a good one.
-- "FAULT": a one-line break the case catches.
-- luacheck: read globals ADDON_ROOT T print
local LANGS = { "deDE", "frFR", "esES", "ruRU", "koKR", "zhCN" }

local function Text(path)
	local f = io.open(ADDON_ROOT .. "/" .. path, "rb")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return (s:gsub("\r", ""))
end

-- ---- the reader ------------------------------------------------------------------------------------------------------------
local ESCAPES = { n = "\n", t = "\t", r = "\r", a = "\a", b = "\b", f = "\f", v = "\v" }
local function Decode(s)
	-- (One pass, so that "\\n" stays a backslash and an n.)
	local out, pos = {}, 1
	while true do
		local at = s:find("\\", pos, true)
		if not at then
			out[#out + 1] = s:sub(pos)
			return table.concat(out)
		end
		out[#out + 1] = s:sub(pos, at - 1)
		local digits = s:match("^%d%d?%d?", at + 1)
		if digits then
			out[#out + 1] = string.char(tonumber(digits))
			pos = at + 1 + #digits
		else
			local c = s:sub(at + 1, at + 1)
			out[#out + 1] = ESCAPES[c] or c
			pos = at + 2
		end
	end
end

-- Lua source as { code, lits }: the comments out, each string a mark (its number between two \1), "a" .. "b" one string.
local function Read(src, name)
	local out, lits, pos = {}, {}, 1
	local function Mark(text)
		lits[#lits + 1] = text
		out[#out + 1] = "\1" .. #lits .. "\1"
	end
	while true do
		local at = src:find("[\"'%[%-]", pos)
		if not at then
			out[#out + 1] = src:sub(pos)
			break
		end
		out[#out + 1] = src:sub(pos, at - 1)
		local c = src:sub(at, at)
		local comment = src:sub(at, at + 1) == "--"
		local open = comment and at + 2 or at
		local level = src:match("^%[(=*)%[", open)
		if level then
			local from = open + #level + 2
			local shut, last = src:find("]" .. level .. "]", from, true)
			if not shut then error((name or "?") .. ": a long string or comment without an end", 0) end
			if comment then out[#out + 1] = " " else Mark((src:sub(from, shut - 1):gsub("^\n", ""))) end
			pos = last + 1
		elseif comment then
			pos = src:find("\n", at, true) or #src + 1
		elseif c == '"' or c == "'" then
			local p = at + 1
			while true do
				local q = src:find("[\\\n" .. c .. "]", p)
				if not q or src:sub(q, q) == "\n" then error((name or "?") .. ": a string without an end", 0) end
				if src:sub(q, q) == c then
					Mark(Decode(src:sub(at + 1, q - 1)))
					pos = q + 1
					break
				end
				p = q + 2
			end
		else
			out[#out + 1] = c
			pos = at + 1
		end
	end
	local code = table.concat(out)
	local n
	repeat
		code, n = code:gsub("\1(%d+)\1%s*%.%.%s*\1(%d+)\1", function(a, b)
			lits[#lits + 1] = lits[tonumber(a)] .. lits[tonumber(b)]
			return "\1" .. #lits .. "\1"
		end)
	until n == 0
	return { code = code, lits = lits }
end

-- What a file asks for: keys (a list), pairs ({ one, many }), and calls whose texts aren't written there.
local function Uses(file)
	local code, lits = file.code, file.lits
	local keys, pairsOf, unread = {}, {}, 0
	for n in code:gmatch("%f[%w_]L%s*%[%s*\1(%d+)\1%s*%]") do keys[#keys + 1] = lits[tonumber(n)] end
	local pos = 1
	while true do
		local from, to = code:find("%f[%w_]Plural%s*%(", pos)
		if not from then break end
		pos = to + 1
		-- (Its definition: function ns.Plural(n, one, many).)
		if not code:sub(math.max(1, from - 80), from - 1):match("function%s+[%w_%.:]*$") then
			-- The end of the first argument: the first comma outside any bracket.
			local depth, at = 0, to + 1
			while at <= #code do
				local c = code:sub(at, at)
				if c == "(" or c == "{" or c == "[" then depth = depth + 1
				elseif c == ")" or c == "}" or c == "]" then depth = depth - 1 end
				if depth < 0 or (depth == 0 and c == ",") then break end
				at = at + 1
			end
			local one, many = code:match("^,%s*\1(%d+)\1%s*,%s*\1(%d+)\1", at)
			if one then
				one, many = lits[tonumber(one)], lits[tonumber(many)]
				pairsOf[#pairsOf + 1] = { one, many }
				keys[#keys + 1] = one
				keys[#keys + 1] = many
			else
				unread = unread + 1
			end
		end
	end
	return keys, pairsOf, unread
end

-- A text's placeholders in the order of the arguments, as one string, and whether a % is left that belongs to none ("%1$s"
-- counts at its own place).
local function Places(s)
	local list, n = {}, 0
	local rest = s:gsub("%%%%", ""):gsub("%%([%d%$%.%-%+#]*)([A-Za-z])", function(flags, kind)
		n = n + 1
		local at, own = flags:match("^(%d+)%$(.*)$")
		list[at and tonumber(at) or n] = "%" .. (own or flags) .. kind
		return ""
	end)
	local out = {}
	for i = 1, n do out[i] = list[i] or "(none)" end
	return table.concat(out, " "), rest:find("%", 1, true) ~= nil
end

-- What is wrong with a translation's placeholders, or nil. (A key with a lone % of its own is never formatted.)
local function Wrong(key, value)
	local want, plain = Places(key)
	if plain then return nil end
	local got, stray = Places(value)
	if got ~= want then return ("\"%s\" has %s, wanted %s"):format(key, got == "" and "none" or got, want == "" and "none" or want) end
	if stray and (want ~= "" or key:find("%%", 1, true)) then return ("\"%s\" has a lone %%"):format(key) end
end

-- FAULT: a key in a comment read as one, a \" that ends its string, a Plural over two lines or with a comma in its first
-- argument passed over, a swapped pair of placeholders taken for the same.
T.case("A1 the reader: strings, comments, joined strings, Plural, placeholders", function()
	local file = Read(table.concat({
		'-- L["In a Comment"]', '--[[ L["In a Long', 'One"] ]] local a = L["First"]', "local b = L['Second'] .. ns.L[ \"Say \\\"Hi\\\"\" ]",
		'local c = L["Two " .. ', '\t"Halves"]', 'local d = Plural(h == 1 and 1 or math.max(2, h), "%d Hour",', '\t"%d Hours") -- "',
		"local e = ns.Plural(n, one, many)", "function ns.Plural(n, one, many) end", "local f = URL[\"No Key\"] - t[t[1]]",
		"local g = L[ [[Long]] ]" }, "\n"))
	local keys, both, unread = Uses(file)
	table.sort(keys)
	T.eq(table.concat(keys, " | "), '%d Hour | %d Hours | First | Long | Say "Hi" | Second | Two Halves', "its keys")
	T.eq(#both, 1, "one pair")
	T.eq(unread, 1, "one call without its texts")
	T.eq(Decode("a\\\\n\\10b"), "a\\n\nb", "escapes")
	T.eq(Wrong("%s of %d", "%d von %s") ~= nil, true, "swapped")
	T.eq(Wrong("%s of %d", "%2$d von %1$s"), nil, "swapped, with their numbers")
	T.eq(Wrong("%s of %d", "%s") ~= nil, true, "one lost")
	T.eq(Wrong("%.1f%%", "%.1f %%"), nil, "a percent sign")
	T.eq(Wrong("%d%%", "%d%") ~= nil, true, "a percent sign cut in half")
	T.eq(Wrong("Up to 50%", "Bis 50 %"), nil, "never formatted")
end)

-- ---- the files -------------------------------------------------------------------------------------------------------------
local function Listed(toc, folder)
	local out = {}
	local text = Text(toc)
	if not text then error("no " .. toc, 0) end
	for line in text:gmatch("[^\n]+") do
		line = line:match("^%s*(.-)%s*$")
		if line:sub(1, 1) ~= "#" and line:match("%.lua$") then out[#out + 1] = folder .. line:gsub("\\", "/") end
	end
	return out
end

local USED, ORDER, PAIRS = {}, {}, {}      -- key -> the first file with it; the keys in order; { one, many, file }
local NAMED = {}                           -- every string of the code and of GloweyLib
local COUNT = { root = 0, UI = 0, Modules = 0, Data = 0, Profit = 0 }     -- files
local KEYS = { root = 0, UI = 0, Modules = 0, Data = 0, Profit = 0 }      -- keys in them
local UNREAD = {}
local GAME_KEYS, GAME_COUNT = {}, 0

-- FAULT: a folder's files left out (Tools/locales.py's own gap), a Plural whose texts can't be read passed over in silence.
T.case("A2 the files of both .toc files, each folder's among them", function()
	local files = Listed("DaylightRecipes.toc", "")
	for _, path in ipairs(Listed("DaylightRecipesProfit/DaylightRecipesProfit.toc", "DaylightRecipesProfit/")) do files[#files + 1] = path end
	local gone, guide = {}, false
	for _, path in ipairs(files) do
		guide = guide or path == "Libs/GloweyLib/Guide.lua"
		local lib = path:match("^Libs/") ~= nil
		if not path:match("^Locales/%l%l%u%u%.lua$") then
			local text = Text(path)
			if not text then
				gone[#gone + 1] = path
			else
				local file = Read(text, path)
				-- (A bare ("..."):format in the library is English on purpose: no word of the table's.)
				local code = lib and file.code:gsub("%(%s*\1%d+\1%s*%)%s*:%s*format", " ") or file.code
				for n in code:gmatch("\1(%d+)\1") do NAMED[file.lits[tonumber(n)]] = true end
				if path == "Locales/Locales.lua" then
					local rows = file.code:match("local%s+GAME%s*=%s*(%b{})")
					for n in (rows or ""):gmatch("%[%s*\1(%d+)\1%s*%]%s*=") do
						GAME_KEYS[file.lits[tonumber(n)]], GAME_COUNT = true, GAME_COUNT + 1
					end
				end
				if not lib then
					local place = path:match("^DaylightRecipesProfit/") and "Profit" or path:match("^(%u%w*)/") or "root"
					local keys, both, unread = Uses(file)
					COUNT[place], KEYS[place] = (COUNT[place] or 0) + 1, (KEYS[place] or 0) + #keys
					for _, key in ipairs(keys) do
						if not USED[key] then USED[key], ORDER[#ORDER + 1] = path, key end
					end
					for _, p in ipairs(both) do PAIRS[#PAIRS + 1] = { p[1], p[2], path } end
					-- (API.lua hands its caller's own texts on.)
					if unread > 0 and path ~= "API.lua" then UNREAD[#UNREAD + 1] = path .. " (" .. unread .. ")" end
				end
			end
		end
	end
	local text = not guide and Text("Libs/GloweyLib/Guide.lua")
	if text then for _, s in ipairs(Read(text, "Guide.lua").lits) do NAMED[s] = true end end
	T.eq(table.concat(gone, ", "), "", "every file a .toc names is there")
	for _, place in ipairs({ "root", "UI", "Modules", "Data", "Profit" }) do T.ok(COUNT[place] > 0, place .. ": its files were read") end
	for _, place in ipairs({ "root", "UI", "Modules", "Profit" }) do T.ok(KEYS[place] > 0, place .. ": keys were found in them") end
	T.ok(#PAIRS > 0, "Plural pairs were found")
	T.ok(GAME_COUNT > 0, "the GAME table of Locales.lua was found")
	T.eq(table.concat(UNREAD, ", "), "", "a Plural whose two texts aren't written in the call can't be checked here")
end)

-- ---- the tables ------------------------------------------------------------------------------------------------------------
local TABLES = {}
for _, lang in ipairs(LANGS) do
	-- FAULT: a table's line written another way (L.key), which the checks below would call missing.
	T.case("A2 " .. lang .. ": its lines are read", function()
		local path = "Locales/" .. lang .. ".lua"
		local text = Text(path)
		T.ok(text ~= nil, path .. " is there")
		local file = Read(text, path)
		local lines, n = {}, 0
		for a, b in file.code:gmatch("%f[%w_]L%s*%[%s*\1(%d+)\1%s*%]%s*=%s*\1(%d+)\1") do
			lines[file.lits[tonumber(a)]], n = file.lits[tonumber(b)], n + 1
		end
		T.ok(n > 0, path .. " has lines")
		TABLES[lang] = lines
	end)
end
local function Say(list, what)
	if #list == 0 then return end
	table.sort(list)
	for _, s in ipairs(list) do print(what .. ": " .. s) end
end
local function None(list, what)
	Say(list, what)
	T.ok(#list == 0, ("%s: %d: %s"):format(what, #list, table.concat(list, "; ")))
end

for _, lang in ipairs(LANGS) do
	-- FAULT: a key added in UI/, Modules/, Data/ or the Profit addon without its line in this language.
	T.case("A3 " .. lang .. ": a line for every key", function()
		local lines, missing = TABLES[lang], {}
		T.ok(lines ~= nil and #ORDER > 0, "(there is something to compare)")
		for _, key in ipairs(ORDER) do
			if not GAME_KEYS[key] and (lines[key] == nil or lines[key] == "") then missing[#missing + 1] = ("\"%s\" (%s)"):format(key, USED[key]) end
		end
		None(missing, lang .. " has no line for")
	end)
	-- FAULT: a %d lost or two swapped in a translation: an error, or a wrong number, in that language alone.
	T.case("A4 " .. lang .. ": the same placeholders in the same order", function()
		local lines, wrong = TABLES[lang], {}
		T.ok(lines ~= nil, "(there is something to compare)")
		for key, value in pairs(lines) do
			local why = Wrong(key:match("^(.*)|few$") or key, value)
			if why then wrong[#wrong + 1] = (key:match("|few$") and "(few) " or "") .. why end
		end
		None(wrong, lang .. ", placeholders")
	end)
end

-- FAULT: a new Plural pair with its two lines only: Russian says "2 предметов" for "2 предмета".
T.case("A5 ruRU: a |few line for every Plural pair", function()
	local lines, missing, seen = TABLES.ruRU, {}, {}
	T.ok(lines ~= nil and #PAIRS > 0, "(there is something to compare)")
	for _, p in ipairs(PAIRS) do
		local key = p[2] .. "|few"
		if not seen[key] and not GAME_KEYS[p[2]] and (lines[key] == nil or lines[key] == "") then missing[#missing + 1] = ("\"%s\" (%s)"):format(key, p[3]) end
		seen[key] = true
	end
	None(missing, "ruRU has no line for")
end)

-- Lines nothing uses: said, not failed. A text that stands somewhere in the code counts as used (it may be looked up by a variable).
local unused = {}
do
	local at = {}
	for _, lang in ipairs(LANGS) do
		for key in pairs(TABLES[lang] or {}) do
			local base = key:match("^(.*)|few$") or key
			if not (USED[base] or NAMED[base] or GAME_KEYS[base]) then
				at[key] = (at[key] and at[key] .. " " or "") .. lang
			end
		end
	end
	for key, langs in pairs(at) do unused[#unused + 1] = ("\"%s\" (%s)"):format(key, langs) end
	Say(unused, "nothing uses the line")
end
return T.done() .. (", %d keys, %d Plural pairs, %d lines nothing uses"):format(#ORDER, #PAIRS, #unused)
