-- Some of the audit's findings (2026-12-26), by their ruling's number:
--   8   a profession unlearned: its craft cooldowns go with it, and their tiles
--   18  Check Prices stopped and started again: the first run's wait skips nothing of the second
--   18a the same: a search the first run was waiting to send isn't sent in the second
--   24a a request Daylight UI answers at once: the check skips no item
--   19  the cooldown lists' once-only clean-ups run once
--   22  the tooltip's widths: thrown away past 500 texts
-- Real: Character.lua, Cooldowns.lua, Store.lua, Calc.lua, Prices.lua, Tips.lua.
-- luacheck: no global
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
local DAY = 86400
local TAILORING, ALCHEMY = 197, 171
local MOONCLOTH, TRANSMUTE, BOLT, SHIRT, OWN = 18560, 11479, 2963, 2386, 99001
local NAMES = { [MOONCLOTH] = "Mooncloth", [TRANSMUTE] = "Transmute: Iron to Gold", [BOLT] = "Bolt of Linen Cloth", [SHIRT] = "Brown Linen Shirt" }

-- ---- 8 ---------------------------------------------------------------------------------------------------------------------
-- A tailor and alchemist with both professions' cooldowns running, and one saved without its profession.
local function Crafter()
	local w = PW.World({ recipes = { [MOONCLOTH] = { TAILORING, {}, {}, nil }, [BOLT] = { TAILORING, {}, {}, nil }, [TRANSMUTE] = { ALCHEMY, {}, {}, nil } } })
	w.ns.RecipeNames = NAMES
	w.ns.SpellName = function(spell) return NAMES[spell] end
	w.ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
	w.lines = { TAILORING, ALCHEMY }
	-- (Forever's list: a slot without a profession is nil.)
	GetProfessions = function() return w.lines[1] and 1, w.lines[2] and 2 end
	GetProfessionInfo = function(i) return "Profession " .. w.lines[i], nil, 250, 300, 0, 0, w.lines[i] end
	local real = CreateFrame
	CreateFrame = function(...)
		local f = real(...)
		w.frames[#w.frames + 1] = f
		return f
	end
	for _, file in ipairs({ "Cooldowns.lua", "Character.lua" }) do
		assert(loadfile(ADDON_ROOT .. "/" .. file))("DaylightRecipes", w.ns)
	end
	CreateFrame = real
	DaylightRecipesDB.account.cooldownRecipesV = 2
	local c = w.Store.Char()
	c.known = { [TAILORING] = { [MOONCLOTH] = true, [BOLT] = true }, [ALCHEMY] = { [TRANSMUTE] = true } }
	c.cooldownsV = 3
	c.cooldowns = { [MOONCLOTH] = { at = GAME.clock + 3 * DAY, line = TAILORING }, [TRANSMUTE] = { at = GAME.clock + DAY, line = ALCHEMY },
		[OWN] = { at = GAME.clock + DAY } }
	w.Fire("SKILL_LINES_CHANGED")
	T.ok(c.prof[TAILORING] and c.prof[ALCHEMY], "(both professions are saved)")
	return w, c
end
local function Tiles(w)
	local out = {}
	for _, t in ipairs(w.ns.Cooldowns.List()) do for _, name in ipairs(t.names) do out[#out + 1] = name end end
	table.sort(out)
	return table.concat(out, ", ")
end
-- (Believed when a second read, on another event, lacks it too.)
local function Unlearn(w)
	w.lines[1] = false
	w.Fire("SKILL_LINES_CHANGED")
	w.Fire("TRADE_SKILL_SHOW")
end

T.case("8 Tailoring unlearned: its Mooncloth cooldown goes", function()
	local w, c = Crafter()
	Unlearn(w)
	T.eq(c.prof[TAILORING], nil, "(the profession is gone)")
	T.eq(c.cooldowns[MOONCLOTH], nil, "Tailoring unlearned: the saved Mooncloth cooldown is gone")
end)

T.case("8 Tailoring unlearned: no Mooncloth tile", function()
	local w = Crafter()
	T.eq(Tiles(w), "Mooncloth, Transmute: Iron to Gold", "(both tiles before)")
	Unlearn(w)
	T.eq(Tiles(w), "Transmute: Iron to Gold", "Tailoring unlearned: the Mooncloth tile is gone, Alchemy's stays")
end)

T.case("8 what stays: the other profession's, one without a profession, and all of it after one read alone", function()
	local w, c = Crafter()
	w.lines[1] = false
	w.Fire("SKILL_LINES_CHANGED")
	T.ok(c.cooldowns[MOONCLOTH], "one read without Tailoring: nothing goes yet")
	w.Fire("TRADE_SKILL_SHOW")
	T.eq(c.cooldowns[TRANSMUTE] and c.cooldowns[TRANSMUTE].at, GAME.clock + DAY, "Alchemy's cooldown stays")
	T.eq(c.cooldowns[OWN] and c.cooldowns[OWN].at, GAME.clock + DAY, "one saved without its profession stays")
end)

-- ---- 18 --------------------------------------------------------------------------------------------------------------------
local A, B, C, D = 2589, 2592, 4306, 4338
local sent
local function House()
	local w = PW.World({ recipes = { [BOLT] = { TAILORING, {}, { A, 1, B, 1, C, 1, D, 1 }, nil } } })
	sent = {}
	C_AuctionHouse.MakeItemKey = function(item) return { itemID = item } end
	C_AuctionHouse.GetItemKeyInfo = function() return {} end
	C_AuctionHouse.SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end
	C_AuctionHouse.HasFullCommoditySearchResults = function() return true end
	C_AuctionHouse.GetNumCommoditySearchResults = function() return 1 end
	C_AuctionHouse.GetCommoditySearchResultInfo = function() return { quantity = 5, unitPrice = 100 } end
	w.Fire("AUCTION_HOUSE_SHOW")
	T.run(1)
	return w
end
local function Progress(w)
	local done, all = w.Prices.Checking()
	return done and done .. " of " .. all or "over"
end
local function Asked() return table.concat(sent, ", ") end

T.case("18 Check Prices stopped, then another started: the first one's wait is not the second one's", function()
	local w = House()
	T.ok(w.Prices.Check({ A, B }), "(the first check)")
	T.run(1)
	w.Prices.StopCheck()
	T.ok(w.Prices.Check({ C, D }), "(the second)")
	T.eq(Asked(), A .. ", " .. C, "(one item asked for in each)")
	T.run(7.5)
	T.eq(Progress(w), "0 of 2", "7.5 seconds into the second check: its first item is still waited for")
	T.eq(Asked(), A .. ", " .. C, "and its second not asked for yet")
	T.run(1)
	T.eq(Asked(), A .. ", " .. C .. ", " .. D, "given up on after its own 8 seconds")
	w.Prices.StopCheck()
	T.run(20)
end)

T.case("18 one check: on at an answer, on after 8 seconds without one", function()
	local w = House()
	local told = 0
	T.ok(w.Prices.Check({ A, B, C }, function() told = told + 1 end), "started")
	T.eq(w.Prices.Check({ D }), false, "a second one while it runs: refused")
	w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", A)
	T.eq(Progress(w), "1 of 3", "answered")
	T.eq(Asked(), tostring(A), "a moment's gap first")
	T.run(1)
	T.eq(Asked(), A .. ", " .. B, "the second item")
	T.run(7.5)
	T.eq(Progress(w), "1 of 3", "waited for: the first one's time does nothing")
	T.run(1)
	T.eq(Asked(), A .. ", " .. B .. ", " .. C, "8 seconds without an answer: the third")
	w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", C)
	T.run(1)
	T.eq(Progress(w), "over", "and the end")
	T.ok(told >= 4, "told of each step and of the end: " .. told)
	T.run(20)
end)

T.case("18a stopped in the gap after an answer, another started at once: no search twice", function()
	local w = House()
	T.ok(w.Prices.Check({ A, B }), "(the first check)")
	w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", A)
	T.run(0.2)
	w.Prices.StopCheck()
	T.ok(w.Prices.Check({ C, D }), "(the second, within 0.7 seconds of the answer)")
	T.run(2)
	T.eq(Asked(), A .. ", " .. C, "the first check's waiting search doesn't run in the second: its item is asked for once")
	w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", C)
	T.run(1)
	T.eq(Asked(), A .. ", " .. C .. ", " .. D, "answered: on to its next item")
	w.Prices.StopCheck()
	T.run(20)
end)

T.case("18a stopped while the game was busy, another started at once: no search twice", function()
	local w = House()
	local ready = C_AuctionHouse.IsThrottledMessageSystemReady
	C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
	T.ok(w.Prices.Check({ A, B }), "(the first check)")
	C_AuctionHouse.IsThrottledMessageSystemReady = ready
	T.eq(Asked(), "", "(it waits for the game)")
	w.Prices.StopCheck()
	T.ok(w.Prices.Check({ C, D }), "(the second)")
	T.run(2)
	T.eq(Asked(), tostring(C), "the first check's waiting search doesn't run in the second: its item is asked for once")
	w.Prices.StopCheck()
	T.run(20)
end)

-- ---- 24a -------------------------------------------------------------------------------------------------------------------
-- (Daylight UI's public Request, API.md 1.18, answering inside the call; the game's own result event follows it.)
T.case("24a Daylight UI answers a request at once: no item is skipped", function()
	local w = House()
	local asked = {}
	DaylightUI = { AuctionPrices = { Shown = function() return nil end, Request = function(item, done)
		asked[#asked + 1] = item
		done(item, 100, 5)
		return true
	end } }
	T.ok(w.Prices.Check({ A, B, C }), "started")
	T.eq(Progress(w), "1 of 3", "the first item is answered")
	T.run(0.1)
	w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", A)
	T.eq(Progress(w), "1 of 3", "the game's event for the item answered already moves nothing on")
	T.run(5)
	local all = table.concat(asked, ", ")
	DaylightUI = nil
	T.eq(all, A .. ", " .. B .. ", " .. C, "every item is asked for, once")
	T.eq(Asked(), "", "all of them through Daylight UI")
	T.eq(Progress(w), "over", "and the end")
	T.run(20)
end)

-- ---- 19 --------------------------------------------------------------------------------------------------------------------
local function Marked(char, account)
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), state = {}, RecipeNames = NAMES }
	ns.Recipes = { [BOLT] = { TAILORING }, [MOONCLOTH] = { TAILORING }, [SHIRT] = { TAILORING } }
	local db = { account = account or { cooldownRecipesV = 2 } }
	char.known = { [TAILORING] = { [BOLT] = true, [MOONCLOTH] = true, [SHIRT] = true, [OWN] = true } }
	ns.Store = { DB = function() return db end, Char = function() return char end, version = 1 }
	assert(loadfile(ADDON_ROOT .. "/Cooldowns.lua"))("DaylightRecipes", ns)
	return ns, db, char
end
local function Ask(ns) return ns.Cooldowns.ReadyAt(MOONCLOTH, TAILORING) end    -- (as the window and Profit do: both lists are read)

T.case("19 cleaned up already: a saved cooldown that ran out isn't deleted", function()
	local ns, _, c = Marked({ cooldownsV = 3, cooldowns = { [SHIRT] = { at = GAME.clock - 60, line = TAILORING } } })
	Ask(ns)
	T.ok(c.cooldowns[SHIRT], "mark 3: the clean-up of mark 2 doesn't run again")
	T.eq(c.cooldownsV, 3, "the mark stays")
end)

T.case("19 cleaned up already: the account's list isn't written", function()
	local ns, db = Marked({ cooldownsV = 3, cooldowns = { [OWN] = { at = GAME.clock + 2 * DAY, line = TAILORING } } })
	Ask(ns)
	-- (No list at all is right too: nothing was there and nothing is written.)
	local list = db.account.cooldownRecipes
	T.eq(list and list[OWN], nil, "mark 3: nothing is added to the account's list by asking")
end)

T.case("19 never cleaned up, or a mark that is no number: both steps, once", function()
	for name, mark in pairs({ missing = false, ["a word"] = "x", ["a table"] = { 3 } }) do
		local ns, db, c = Marked({ cooldownsV = mark or nil, cooldowns = {
			[SHIRT] = { at = 0, line = TAILORING }, [BOLT] = { at = GAME.clock + 52 * DAY, line = TAILORING },
			[OWN] = { at = GAME.clock + 2 * DAY, line = TAILORING }, [MOONCLOTH] = { at = 0, line = TAILORING } } },
			{ cooldownRecipesV = mark or nil, cooldownRecipes = { [SHIRT] = true } })
		Ask(ns)
		T.eq(c.cooldowns[SHIRT], nil, name .. ": the first step, a recipe without a cooldown goes")
		T.eq(c.cooldowns[BOLT], nil, name .. ": the second step, 52 days go")
		T.ok(c.cooldowns[OWN] and db.account.cooldownRecipes[OWN], name .. ": a running one stays, and is on the account's list")
		T.ok(c.cooldowns[MOONCLOTH], name .. ": Mooncloth stays")
		T.eq(db.account.cooldownRecipes[SHIRT], nil, name .. ": the account's old list is emptied")
		T.eq(c.cooldownsV .. " " .. db.account.cooldownRecipesV, "3 2", name .. ": the marks")
	end
end)

T.case("19 the first step done before: the second alone", function()
	local ns, _, c = Marked({ cooldownsV = 2, cooldowns = {
		[SHIRT] = { at = 0, line = TAILORING }, [BOLT] = { at = GAME.clock + 52 * DAY, line = TAILORING } } })
	Ask(ns)
	T.ok(c.cooldowns[SHIRT], "mark 2: the first step doesn't run")
	T.eq(c.cooldowns[BOLT], nil, "the second does")
	T.eq(c.cooldownsV, 3, "marked")
end)

-- ---- 22 --------------------------------------------------------------------------------------------------------------------
-- (Daylight UI's body text, as the tooltips measure with it: every text it was given is counted.)
local function Measured()
	local w = PW.World({})
	local ns, seen = w.ns, {}
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
	ns.me = { On = function() end, AddTooltipLines = function() end }
	ns.API = { Colors = function() return nil end, Text = function()
		local fs = { text = "" }
		function fs.SetText(_, text)
			fs.text = text
			seen[text] = (seen[text] or 0) + 1
		end
		function fs.GetStringWidth() return 7 * #fs.text end
		return fs
	end }
	assert(loadfile(ADDON_ROOT .. "/Tips.lua"))("DaylightRecipes", ns)
	return ns.Tips, seen
end

T.case("22 the widths kept don't grow all session", function()
	local Tips, seen = Measured()
	T.eq(Tips.Width("Copper Ore 100%"), 105, "(its width)")
	for i = 1, 600 do Tips.Width("Text " .. i) end
	T.eq(Tips.Width("Copper Ore 100%"), 105, "the same width after 600 others")
	T.eq(seen["Copper Ore 100%"], 2, "after 600 others: measured anew, so the first was thrown away")
end)

T.case("22 up to 400 texts: each measured once", function()
	local Tips, seen = Measured()
	for _ = 1, 3 do for i = 1, 400 do T.eq(Tips.Width("Text " .. i), 7 * #("Text " .. i), "a width") end end
	local most = 0
	for _, n in pairs(seen) do most = math.max(most, n) end
	T.eq(most, 1, "the most one text was measured")
end)

DaylightRecipesDB = nil
return T.done()
