-- Guarded reads: Retire.lua survives Professionally Lost's saved variables in any shape (missing, of
-- the wrong type, odd values, tables that raise on a read), the game's AddOns calls missing or
-- raising, and no character GUID yet: it imports nothing it can't read, writes nothing of
-- Professionally Lost's, and never errors.
-- luacheck: globals GAME PRINTS ERRORS DaylightRecipesDB ProfLost ProfLostDB ProfLostCharDB UnitGUID C_AddOns ReloadUI
-- luacheck: globals NS
-- luacheck: read globals T ADDON_ROOT InstallRetiredPL
local ns = NS
ns.DEFAULTS = { routeFish = true, routeEnchant = true, farmTips = true, gatherTips = true, ahSource = "auto" }
for k, v in pairs(ns.DEFAULTS) do GAME.settings[k] = v end
ns.LINES = { [164] = true, [165] = true, [171] = true, [185] = true, [186] = true, [197] = true, [202] = true,
	[333] = true, [129] = true, [40] = true }
local sets = {}
ns.Set = function(key, value)
	sets[#sets + 1] = key
	GAME.settings[key] = value
	return true
end
ns.Gold = function(text) return text end
ns.Sources = { CHOICES = { auto = "Automatic", own = "Glowey's Recipes" } }
local guid = "Player-1-0000AAAA"
UnitGUID = function() return guid end

InstallRetiredPL()
assert(loadfile(ADDON_ROOT .. "/Retire.lua"))("DaylightRecipes", ns)
local R = ns.Retire
T.ok(R ~= nil, "Retire.lua loaded")

local raising = setmetatable({}, { __index = function(_, k) error("no " .. tostring(k)) end,
	__newindex = function() error("written to") end })

local function Try(db, char, what)
	DaylightRecipesDB = {}
	sets = {}
	ProfLostDB, ProfLostCharDB = db, char
	T.snapshot()
	local ok, err = pcall(R.Import)
	T.ok(ok, what .. ": no error (" .. tostring(err) .. ")")
	T.untouched(what)
	T.noErrors(what)
end

T.case("saved variables of every odd shape", function()
	Try(nil, nil, "neither saved")
	T.eq(#sets, 0, "nothing written")
	T.eq(R.Imported(), false, "nothing to import: not marked done")
	for _, v in ipairs({ false, 5, "x" }) do
		Try(v, v, "a " .. type(v) .. " for a table")
		T.eq(#sets, 0, "nothing written")
	end
	Try({}, {}, "empty tables")
	T.eq(#sets, 0, "nothing written")
	T.eq(R.Imported(), true, "an empty table: done, once")
	Try({ fishCook = "no", deEnchant = 0, itemTooltip = {}, unitTooltip = "false", priceSource = 5 }, {}, "values of the wrong type")
	T.eq(#sets, 0, "none of them written")
	Try({ priceSource = "nobody" }, {}, "a price pick no one knows")
	T.eq(#sets, 0, "not written")
	Try({ priceSource = "tsm" }, {}, "a price addon not installed")
	T.eq(#sets, 0, "not written")
	Try(raising, raising, "tables that raise on every read and write")
	Try({}, { specPicks = "x", deIgnore = 7 }, "inner tables of the wrong type")
	Try({}, { specPicks = { [164] = raising, [197] = { [1] = 2, main = "9788", master = -1 } },
		deIgnore = { [2589] = "yes", [2.5] = true } }, "odd picks and ids")
	local c = DaylightRecipesDB.chars and DaylightRecipesDB.chars[guid]
	T.eq(c and c.route and c.route[197] and c.route[197].specPicks and next(c.route[197].specPicks), nil, "no odd pick kept")
end)

T.case("no character GUID yet (or a secret one): the character part waits", function()
	guid = nil
	Try({}, { deIgnore = { [2589] = true } }, "no GUID")
	T.eq(DaylightRecipesDB.chars, nil, "nothing filed under no one")
	T.eq(R.Enabled(), false, "and Professionally Lost isn't called on for no one")
	T.eq(R.TurnOff(), false, "nor turned off")
	T.eq(GAME.disabled, nil, "(nothing disabled)")
	guid = "Player-1-0000AAAA"
end)

T.case("the game's AddOns calls missing or raising", function()
	local was = C_AddOns
	C_AddOns = nil
	T.eq(R.Enabled(), false, "no C_AddOns: not on")
	T.eq(R.Ask(), false, "nothing asked")
	C_AddOns = { GetAddOnEnableState = function() error("changed") end, DisableAddOn = function() error("changed") end }
	T.eq(R.Enabled(), false, "a raising call: not on")
	-- (Addon code can't reload on this client: the reload is the click's own, GloweyLib's secure
	-- /reload key; TurnOff never calls ReloadUI.)
	local blocked = false
	ReloadUI = function() blocked = true end
	local ok, done = pcall(R.TurnOff)
	T.ok(ok, "a raising DisableAddOn: no error")
	T.eq(done, true, "(the click's reload still follows: TurnOff says go)")
	T.eq(blocked, false, "never ReloadUI from addon code")
	C_AddOns = was
	T.noErrors("the AddOns calls")
end)

return T.done()
