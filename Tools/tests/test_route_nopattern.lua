-- 06l: a pattern with no price (no vendor price, no currency) is said as having none on the page, never a
-- silent 0. The ranking keeps its steering stand-in (RouteSolver feeOf: UNKNOWN_PRICE, coordinator ruling
-- 2026-12-20); the page's Patterns to N names the unpriced ones (L["No Price: %s"]), the bottom line reads
-- Known Purchase Estimate, and the pattern's own learn row says No Price Yet. Setup: DDS-14's t_costs case C
-- (Tailoring from 200, buying, its seeded prices: Pattern: Mooncloth Reagent Bag 254134, Polestar.lua's vendor
-- price 0). Controls: Engineering from 200 (every pattern priced in gold), Blacksmithing from 200 (two patterns
-- priced in a currency, "90 Merchant's Favor" on their own row: a price, not "no price").
-- luacheck: read globals T NS ADDON_ROOT UIParent CreateFrame SAY
-- luacheck: globals GameTooltip
GameTooltip = GameTooltip or { SetOwner = function() end, Show = function() end, Hide = function() end,
	IsOwned = function() return false end, SetText = function() end, AddLine = function() end }
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

local function Seeded(w, seed)
	w.PriceAll(1000)
	local ids, x = {}, seed * 7919 + 17
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
end
local function Page(w, line)
	local ns = w.ns
	ns.API, ns.Items, ns.me = ns.API or NS.API, ns.Items or NS.Items, ns.me or NS.me
	PG.Load(ns, "SecureOver.lua")
	PG.Load(ns, "Doc.lua")
	ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(ns, "RoutePage.lua")
	local p = { d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { pad = 14, width = 420 }) }
	local ctx = {}
	function p.Draw()
		p.d:Begin()
		ns.RoutePage.Draw(p.d, ctx, line)
		p.d:Finish()
	end
	ctx.redraw = p.Draw
	p.ctx = ctx
	-- (Every shown row: its left, right and sub texts, plain.)
	function p.Rows()
		local out = {}
		for _, pool in pairs(p.d.pools) do
			for _, o in ipairs(pool.list) do
				local l, r, s = rawget(o, "left"), rawget(o, "right"), rawget(o, "sub")
				if o:IsShown() and type(l) == "table" and l.kind == "FontString" then
					local function txt(fs) return type(fs) == "table" and fs.kind == "FontString" and PG.Plain(fs:GetText() or "") or "" end
					out[#out + 1] = { left = txt(l), right = txt(r), sub = txt(s) }
				end
			end
		end
		return out
	end
	function p.Row(pattern)
		for _, row in ipairs(p.Rows()) do if row.left:find(pattern) then return row end end
	end
	p.Draw()
	return p
end
local function World(line, skill, seed)
	local w = RW.World{ line = line, skill = skill, max = 300, side = "A", level = 60, professions = { { line, skill, 300 } } }
	-- (DDS-07's repaired data prices 254134 at Dala Fairmaw in beads, batch 20261220-222224-812760: this case's pattern
	-- with no price is rebuilt in this world only by taking that one row out (no text, and Polestar's {"v",256629} has
	-- no price), as the 128 vendor rows with no price recorded still are. Nothing is priced by it.)
	if w.ns.RecipeVendorCosts then w.ns.RecipeVendorCosts[254134] = nil end
	w.settings.routeGather = false
	Seeded(w, seed or line + skill)
	w.Route.Forget("test")
	return w, w.Route.Solve(line)
end
-- (The steps whose pattern has no price at all: how ~= trainer, an item, no fee, no currency.)
local function NoPrice(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do
		local l = st.learn
		if l and l.how ~= "trainer" and l.item and not l.fee and not l.words then out[#out + 1] = st end
		if l and l.how ~= "trainer" and l.words then out.words = (out.words or 0) + 1 end
	end
	return out
end

T.case("unpriced patterns: Patterns to N names them, the bottom line is Known", function()
	local w, plan = World(197, 200)
	local none = NoPrice(plan)
	T.ok(#none >= 1, "the route buys a pattern with no price: " .. #none)
	if #none == 0 then return end
	local p = Page(w, 197)
	local pat = p.Row("^Patterns to %d+")
	T.ok(pat ~= nil, "Patterns to N shown")
	SAY("PATTERNS ROW", pat and pat.left, pat and pat.right, pat and pat.sub)
	T.ok(pat and pat.sub:find("^No Price: ") ~= nil, "Patterns to N says which have no price: " .. tostring(pat and pat.sub))
	T.ok(p.Row("^Known Purchase Estimate to %d+") ~= nil, "bottom line: Known Purchase Estimate")
	T.ok(p.Row("^Total Purchase %a+ to %d+") == nil, "no Total Purchase line while a pattern has no price")
end)

T.case("unpriced pattern: its learn row on the step card says No Price Yet", function()
	local _, plan0 = World(197, 200)
	local none = NoPrice(plan0)
	T.ok(#none >= 1, "the route buys a pattern with no price: " .. #none)
	if #none == 0 then return end
	-- (The unpriced pattern's own step as the current one, on the card: its learn row.)
	local from = none[1].from
	local w, plan, p
	w, plan = World(197, from, 397)
	local st
	for _, s in ipairs(plan.steps) do if s.spell and s.to > plan.skill then st = s break end end
	T.ok(st and st.spell == none[1].spell and st.learn ~= nil, "from " .. from .. " the current step is " .. tostring(none[1].spell) .. ": " .. tostring(st and st.spell))
	p = Page(w, 197)
	local said
	for _, row in ipairs(p.Rows()) do
		if (row.left == "Buy Pattern" or row.left == "Learn Pattern" or row.left == "Quest") then
			SAY("LEARN ROW", row.left, row.right, row.sub)
			if row.right == "No Price Yet" then said = true end
		end
	end
	T.ok(said, "the pattern's learn row says No Price Yet")
end)

T.case("controls: every pattern priced (in gold, or in a currency), the totals as before", function()
	for _, line in ipairs({ 202, 164 }) do
	local w, plan = World(line, 200)
	local none = NoPrice(plan)
	T.eq(#none, 0, line .. ": no unpriced pattern")
	if line == 164 then T.ok((none.words or 0) >= 1, "164: a pattern priced in a currency") end
	local p = Page(w, line)
	T.ok(p.Row("^Total Purchase Estimate to %d+") ~= nil, "bottom line: Total Purchase Estimate")
	T.ok(p.Row("^Known Purchase %a+ to %d+") == nil, "no Known Purchase line")
	local pat = p.Row("^Patterns to %d+")
	T.ok(pat == nil or pat.sub == "", "Patterns to N with no No Price line")
	T.eq(pat and tonumber((pat.right:gsub("%D", ""))) ~= nil, pat ~= nil, "a money amount when shown")
	end
end)
return T.done()
