-- What this plugin counts on in Glowey's Recipes (the repo this folder sits in since 5.1.0, ..):
--   * its words: every L["..."] and Plural key of ours is a line in each of Glowey's Recipes' six
--     language files (our words live there, read through DaylightRecipes.API.L);
--   * its API: every R.Name we call is in its API.lua, and test_profit.lua's stand-in for that API
--     has only names API.lua has, taking no more arguments than they do.
-- luacheck: globals ADDON_ROOT
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function read(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local src = f:read("*a")
	f:close()
	return src
end
local RECIPES = ROOT .. "/.."
if not read(RECIPES .. "/API.lua") then RECIPES = ROOT .. "/../DaylightRecipes" end   -- (beside it before 5.1.0)
assert(read(RECIPES .. "/API.lua"), "Glowey's Recipes not found around this folder (" .. RECIPES .. ")")

-- Our files, as the game loads them (the .toc).
local FILES = {}
for line in read(ROOT .. "/DaylightRecipesProfit.toc"):gmatch("[^\r\n]+") do
	if line:match("^[%w_/\\]+%.lua$") then FILES[#FILES + 1] = line end
end

T.case("our files are the .toc's", function()
	T.ok(#FILES >= 4, "the .toc lists our files (" .. table.concat(FILES, ", ") .. ")")
end)

-- Every key of ours: L["..."] and Plural's two English forms.
local KEYS, seen = {}, {}
local function Key(k)
	if not seen[k] then
		seen[k] = true
		KEYS[#KEYS + 1] = k
	end
end
for _, file in ipairs(FILES) do
	local src = read(ROOT .. "/" .. file)
	for k in src:gmatch('%f[%w]L%["(.-)"%]') do Key(k) end
	for one, many in src:gmatch('Plural%([^,]+,%s*"(.-)",%s*"(.-)"') do
		Key(one)
		Key(many)
	end
end

T.case("every word of ours is in each of Glowey's Recipes' six languages", function()
	T.ok(#KEYS > 50, "our keys were found (" .. #KEYS .. ")")
	for _, loc in ipairs({ "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
		local text = assert(read(RECIPES .. "/Locales/" .. loc .. ".lua"), loc)
		local missing = {}
		for _, k in ipairs(KEYS) do
			if not text:find('\nL["' .. k .. '"] =', 1, true) then missing[#missing + 1] = k end
		end
		T.eq(#missing, 0, loc .. " lacks: " .. table.concat(missing, " | "))
	end
end)

-- Glowey's Recipes' API: name -> how many arguments (nil: not a function of its own, API.x = ...).
local API = {}
local apiSrc = read(RECIPES .. "/API.lua")
for name, args in apiSrc:gmatch("\nfunction API%.([%w_]+)%(([^)]*)%)") do
	local n = 0
	for _ in args:gmatch("[%w_]+") do n = n + 1 end
	API[name] = n
end
for name in apiSrc:gmatch("\nAPI%.([%w_]+)%s*=") do API[name] = API[name] or false end
API.major, API.minor = false, false   -- (local API = { major = 1, minor = 1 })

T.case("every call we make is in Glowey's Recipes' API", function()
	local missing = {}
	for _, file in ipairs(FILES) do
		local src = read(ROOT .. "/" .. file)
		for name in src:gmatch("%f[%w_]R%.([%w_]+)") do
			if API[name] == nil then missing[#missing + 1] = file .. ": R." .. name end
		end
	end
	T.eq(#missing, 0, "calls API.lua hasn't: " .. table.concat(missing, ", "))
end)

T.case("the tests' stand-in for the API is the API's", function()
	local src = read(ROOT .. "/Tools/tests/test_profit.lua")
	local block = src:match("\nlocal R = (%b{})")
	T.ok(block, "test_profit.lua's stand-in found")
	local names, wrong = 0, {}
	for line in block:gmatch("[^\r\n]+") do
		local name, rest = line:match("^\t([%w_]+) = (.*)")
		if name then
			names = names + 1
			local real = API[name]
			if real == nil then
				wrong[#wrong + 1] = name .. " (not in API.lua)"
			else
				local args = rest:match("^function%(([^)]*)%)")
				if args and real then
					local n = 0
					for _ in args:gmatch("[%w_]+") do n = n + 1 end
					if n > real then wrong[#wrong + 1] = ("%s (%d arguments, API.lua's %d)"):format(name, n, real) end
				end
			end
		end
	end
	T.ok(names > 30, "its names were read (" .. names .. ")")
	T.eq(#wrong, 0, "stand-in names that don't match API.lua: " .. table.concat(wrong, ", "))
end)

return T.done()
