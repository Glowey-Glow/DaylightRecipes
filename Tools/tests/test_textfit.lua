-- Text fit in every language (text-pass rule 9; fix round 1 R5-DESC-FIT-L10N / T-LOC-DESC-LEN): the
-- options rows added or changed in 5.3.0 show their description on ONE line of Daylight UI's page
-- (about 70 characters; the full text only in its tooltip), in English and in all six translations.
-- Width: one per character, two for Hangul and CJK (about twice as wide in the game's fonts).
-- luacheck: read globals T ADDON_ROOT

local LANGS = { "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }
local KEYS = { "winPlace", "winReset", "priceBasis", "zoneVendors", "mapDraw", "mapLoop", "mapFinds",
	"mapGrind", "mapVendors", "mapButton", "followLoop", "profitDays", "loopColor", "routeOwned", "routeDisenchant",
	"stageMaterials" }
local MAX = 70
-- A row's name: no wider than the widest switch name already shipped (esES, Gathering Loot in Tooltips).
local NAME_MAX = 41

local function Read(path)
	local fh = assert(io.open(ADDON_ROOT .. "/" .. path, "rb"))
	local s = fh:read("*a")
	fh:close()
	return (s:gsub("\r\n", "\n"))
end

-- Width of a UTF-8 string: 1 per code point, 2 from U+1100 on (Hangul, CJK).
local function Width(s)
	local n, i = 0, 1
	while i <= #s do
		local c = s:byte(i)
		local len, cp
		if c < 0x80 then len, cp = 1, c
		elseif c < 0xE0 then len, cp = 2, (c % 0x20) * 64 + (s:byte(i + 1) % 64)
		elseif c < 0xF0 then len, cp = 3, (c % 0x10) * 4096 + (s:byte(i + 1) % 64) * 64 + (s:byte(i + 2) % 64)
		else len, cp = 4, 0x10000 end
		n = n + (cp >= 0x1100 and 2 or 1)
		i = i + len
	end
	return n
end

local function Unescape(s) return (s:gsub('\\"', '"'):gsub("\\\\", "\\")) end

T.case("5.3.0 option descriptions fit one line in all six languages", function()
	local core = Read("Core.lua")
	local descs = {}
	for _, key in ipairs(KEYS) do
		-- (Its row: key = "...", or a merged row naming it in alsoKeys (9c: Recorded Spots, Loop Color).)
		local at = core:find('key = "' .. key .. '"', 1, true) or core:find('alsoKeys = {[^}]*"' .. key .. '"')

		T.ok(at ~= nil, key .. ": its row in Core.lua")
		local d = at and core:match('desc = L%["(.-[^\\])"%]', at)
		T.ok(d ~= nil, key .. ": its description")
		if d then descs[#descs + 1] = { key = key, en = Unescape(d) } end
	end
	T.eq(#descs, #KEYS, "every row's description found")
	local long = {}
	for _, d in ipairs(descs) do
		if Width(d.en) > MAX then long[#long + 1] = "enUS " .. d.key .. " (" .. Width(d.en) .. ")" end
	end
	for _, lang in ipairs(LANGS) do
		local src = "\n" .. Read("Locales/" .. lang .. ".lua")
		local vals = {}
		for k, v in src:gmatch('\nL%["(.-[^\\])"%] = "(.-[^\\])"') do vals[Unescape(k)] = Unescape(v) end
		for _, d in ipairs(descs) do
			local v = vals[d.en]
			T.ok(v ~= nil, lang .. " translates " .. d.key)
			if v and Width(v) > MAX then long[#long + 1] = lang .. " " .. d.key .. " (" .. Width(v) .. "): " .. v end
		end
	end
	T.eq(table.concat(long, "; "), "", "none over " .. MAX)
end)

T.case("the same rows' names are translated and fit in all six languages", function()
	local core = Read("Core.lua")
	local names = {}
	for _, key in ipairs(KEYS) do
		local at = core:find('key = "' .. key .. '"', 1, true) or core:find('alsoKeys = {[^}]*"' .. key .. '"')
		T.ok(at ~= nil, key .. ": its row in Core.lua")
		-- (The name is on the row's first line, before or after the key.)
		local start = at and core:sub(1, at):match(".*\n()")
		local line = start and core:match("[^\n]*", start)
		local name = line and line:match('label = L%["(.-[^\\])"%]')
		T.ok(name ~= nil, key .. ": its name")
		if name then names[#names + 1] = { key = key, en = Unescape(name) } end
	end
	T.eq(#names, #KEYS, "every row's name found")
	local long = {}
	for _, n in ipairs(names) do
		if Width(n.en) > NAME_MAX then long[#long + 1] = "enUS " .. n.key .. " (" .. Width(n.en) .. ")" end
	end
	for _, lang in ipairs(LANGS) do
		local src = "\n" .. Read("Locales/" .. lang .. ".lua")
		local vals = {}
		for k, v in src:gmatch('\nL%["(.-[^\\])"%] = "(.-[^\\])"') do vals[Unescape(k)] = Unescape(v) end
		for _, n in ipairs(names) do
			local v = vals[n.en]
			T.ok(v ~= nil, lang .. " translates the name of " .. n.key)
			if v and Width(v) > NAME_MAX then long[#long + 1] = lang .. " " .. n.key .. " (" .. Width(v) .. "): " .. v end
		end
	end
	T.eq(table.concat(long, "; "), "", "no name over " .. NAME_MAX)
end)

return T.done()
