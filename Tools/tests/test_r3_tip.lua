-- Fix round 2 (ADV-TIP-1), from the round 2 tester's adv_tip.lua.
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

-- ===== tester round 2: the thin row's tooltip =====
T.case("ADV-TIP-1: a thin row's tooltip names the basis its sale was really priced at", function()
	local w, pns = World({ [2002] = true, [2003] = true })
	local R = w.API
	R.Showing = function(key) return key == "profit" end
	local d
	R.Redraw = function() d = Recorder() pns.Page.Draw(d, { pick = function() end }) end
	if pns.Profit.SetScope then pcall(pns.Profit.SetScope, "all") end
	R.Redraw() Play(w, 3000) R.Redraw()
	local row = RowFor(d, "Item " .. NEWBIE)
	T.ok(row and row.tip, "the thin row has a tooltip")
	local lines = {}
	local tip = { SetItemByID = function() end, SetSpellByID = function() end,
		AddLine = function(_, s) lines[#lines + 1] = tostring(s) end,
		AddDoubleLine = function(_, a, b) lines[#lines + 1] = tostring(a) .. " = " .. tostring(b) end }
	row.tip(tip)
	local all = table.concat(lines, " | ")
	local saysLowestLine = all:find("Lowest Posting = ", 1, true) ~= nil
	local footerMedian = all:find("Sale priced at the Median (14 Days).", 1, true) ~= nil
	T.ok(saysLowestLine, "the basis line shows the Lowest Posting stand-in: " .. all)
	T.ok(not footerMedian, "the footer does not claim the sale was priced at the Median: " .. all)
	T.ok(all:find("Sale priced at the Lowest Posting, in place of the Median (14 Days).", 1, true) ~= nil,
		"the footer names the stand-in and what it stands in for: " .. all)
end)

return T.done()
