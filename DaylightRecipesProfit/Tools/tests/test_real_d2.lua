-- Profit's page on Glowey's Recipes' REAL Calc/Prices/API (as test_real.lua), from the R3 fix round 1
-- review: the Price Basis count and the redraws it asks for come to rest (ADV-9), and a thin row
-- (too few Price Days) says its days on its own line even when a learn note is there too (ADV-10,
-- owner decision D2).
-- luacheck: globals DaylightRecipesProfitDB CreateFrame GAME
-- luacheck: read globals T ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local PROFIT = ADDON_ROOT .. "/DaylightRecipesProfit"

local SCALE, BELT = 6522, 6468
local NEWBIE, NEWBIE_MAT = 7001, 7002
local RECIPES = {
	[2002] = { 165, { 1, 10, 20, 30 }, { SCALE, 10 }, { BELT, 1 } },
	[2003] = { 165, { 1, 10, 20, 30 }, { NEWBIE_MAT, 1 }, { NEWBIE, 1 }, 9999 },
}

local function World(known, newbieSale)
	DaylightRecipesProfitDB = {}
	local w = PW.World({ recipes = RECIPES, known = known, vendors = { [9999] = 500 }, state = { line = 165, name = "Leatherworking", skill = 150, max = 225 } })
	local ns = w.ns
	ns.Plural = ns.Plural or function(n, one, many) return n == 1 and one or many end
	ns.Doc.ItemName = function(id) return "Item " .. id, nil end
	ns.Doc.RecipeName = function(spell) return "Recipe " .. spell end
	ns.Doc.Color = function() return 1, 1, 1 end
	ns.Where.Required = function(spell) if spell == 2003 then return 1 end return nil end
	ns.Where.TrainerRows = function() return nil end
	GAME.money = 1000 * 10000
	w.Days(SCALE, { 1019, 1019, 1019 }, 323)
	w.Own(SCALE, 990, 60, 323)
	w.Days(BELT, { 14000, 14000, 14000 }, 100)
	w.Own(BELT, 14000, 60, 100)
	-- A thin product: two days, a sale well over its material but under 6x (not suspect).
	w.Days(NEWBIE_MAT, { 1000, 1000, 1000 }, 50)
	w.Own(NEWBIE_MAT, 1000, 60, 50)
	w.Days(NEWBIE, { newbieSale or 4000, newbieSale or 4000 }, 50)
	w.Own(NEWBIE, newbieSale or 4000, 60, 50)
	local pns = {}
	local profitFrames = {}
	local real = CreateFrame
	CreateFrame = function(...)
		local f = real(...)
		profitFrames[#profitFrames + 1] = f
		return f
	end
	for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do
		assert(loadfile(PROFIT .. "/" .. file))("DaylightRecipesProfit", pns)
	end
	-- (kept wrapped: Profit makes its search driver later)
	T.ok(pns.ok, "Profit runs on this API")
	w.profitFrames = profitFrames
	return w, pns
end

local function Recorder()
	local d = { state = {}, items = {} }
	local function put(kind)
		return function(self, a, b, c) self.items[#self.items + 1] = { kind = kind, a = a, b = b, c = c } end
	end
	d.Line, d.Heading, d.Row, d.Buttons, d.Pickers, d.Gap = put("line"), put("heading"), put("row"), put("buttons"), put("pickers"), put("gap")
	return d
end

local function RowFor(d, name)
	for _, it in ipairs(d.items) do
		if it.kind == "row" and type(it.a) == "table" and type(it.a.left) == "string" and it.a.left:find(name, 1, true) then return it.a end
	end
end

-- Plays every OnUpdate (Recipes' and Profit's) until all stop; nil when they never do.
local function Play(w, max)
	for n = 1, max do
		local any = false
		for _, list in ipairs({ w.frames, w.profitFrames }) do
			for _, f in ipairs(list) do
				local up = f:GetScript("OnUpdate")
				if up and f:IsShown() then
					any = true
					up(f, 0.016)
				end
			end
		end
		if not any then return n end
	end
	return nil
end

-- ADV-9 the Profit tab draws, its basis count runs, and the redraws it asks for come to rest
-- (no endless coverage job -> redraw -> new job loop).
T.case("ADV-9 Profit tab: coverage and redraws come to rest", function()
	local w, pns = World({ [2002] = true, [2003] = true })
	local R = w.API
	local redraws = 0
	local d
	R.Showing = function(key) return key == "profit" end
	R.Redraw = function()
		redraws = redraws + 1
		d = Recorder()
		pns.Page.Draw(d, { pick = function() end })
	end
	R.Redraw()
	local frames = Play(w, 3000)
	T.ok(frames ~= nil, "every OnUpdate stops")
	T.ok(redraws <= 6, "a few redraws, not a loop (got " .. redraws .. ")")
	T.ok(w.Calc.Coverage() ~= nil, "the count is kept")
	-- A price batch (Calc.Forget) while the page shows: bounded again.
	w.Calc.Forget()
	redraws = 0
	R.Redraw()
	T.ok(Play(w, 3000) ~= nil, "stops after a price change too")
	T.ok(redraws <= 6, "bounded after a price change (got " .. redraws .. ")")
end)

-- ADV-10 D2 on the list the player reads: a thin row (2 of 14 days) for a recipe not yet known.
-- Its row's line shows only the FIRST warning (Page.lua Warnings()[1]); the learn note comes first,
-- so the row shows a profit with no word that only 2 days back it.
T.case("ADV-10 a thin row for a recipe not known still says its Price Days on the row", function()
	local w, pns = World({ [2002] = true })
	local R = w.API
	R.Showing = function(key) return key == "profit" end
	w.settings.profitScope = "all"
	pns.Profit.SetScope = pns.Profit.SetScope
	local found = pns.Profit._Search(165, "all")
	local thin
	for _, r in ipairs(found.rows) do if r.spell == 2003 then thin = r end end
	local prof = R.Profession()
	T.ok(thin ~= nil, "the not-known recipe is a row in All; LearnAt=" .. tostring(R.LearnAt(2003)) .. " skill=" .. tostring(prof and prof.skill) .. " line=" .. tostring(prof and prof.line) .. " vendor=" .. tostring(R.Vendor(9999)) .. " out=" .. tostring(R.Output(2003)) .. " rows=" .. #found.rows .. " checked=" .. found.stats.checked)
	T.ok(thin and thin.thin, "a thin row")
	T.ok(thin and not thin.known, "not known")
	-- What the row says: the page's own words (Page.Draw).
	local d
	R.Redraw = function()
		d = Recorder()
		pns.Page.Draw(d, { pick = function() end, pickMissing = function() end })
	end
	-- (Scope "all" for the page.)
	if pns.Profit.SetScope then pcall(pns.Profit.SetScope, "all") end
	R.Redraw()
	Play(w, 3000)
	R.Redraw()
	local row = RowFor(d, "Item " .. NEWBIE)
	local dump = {}
	for _, it in ipairs(d.items) do dump[#dump + 1] = it.kind .. ":" .. tostring(type(it.a) == "table" and (it.a.left or "?") or it.a) .. (type(it.a) == "table" and it.a.sub and (" [" .. it.a.sub .. "]") or "") end
	T.ok(row ~= nil, "drawn; scope=" .. pns.Profit.Scope() .. " :: " .. table.concat(dump, " ;; "))
	T.ok(row and type(row.sub) == "string" and row.sub:find("Price Days", 1, true) ~= nil,
		"the row's line says its Price Days (got: " .. tostring(row and row.sub) .. ")")
end)

return T.done()
