-- 06h, track 1 of batch 20261220-144123-588860 (DDS-04's ruling): the Route page's held Switch slot (H1), Pick's
-- place under Russian words (H3) and stale answered rows. Presses as test_route_reuse: controller = the selected
-- frame's click while enabled (the game's rule); mouse = whatever shown frame covers the point. The scroll is modeled
-- (Page's view): the page's offset kept within the child's height less the view, as the game's ScrollFrame keeps it.
-- Expected: FAILS on core (a2b1599c), PASSES on t1-h.
-- luacheck: read globals T NS ADDON_ROOT CreateFrame SAY
-- luacheck: globals InCombatLockdown GameTooltip IsModifiedClick ALL EVENTS C_Timer
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SMITH, SKINNING, MINING = 165, 164, 393, 186

local tips, owner = {}, nil
IsModifiedClick = function() return false end     -- (FrameXML's; a plain click here)
GameTooltip = { SetOwner = function(_, o) owner, tips = o, {} end, Show = function() end, Hide = function() owner = nil end,
	IsOwned = function(_, o) return owner == o end, SetText = function(_, x) tips[#tips + 1] = x end,
	AddLine = function(_, x) tips[#tips + 1] = x end }

-- Each case's world, plan and page can be collected once it ends: all of them together went over the tool's 1 GB. What
-- kept them: mocks.lua's lists of every frame (ALL, EVENTS), UIParent's children (each page), its waiting timers (never
-- played here: left out), and CreateFrame, which each world wraps around the last one's; the last world stayed in the
-- game functions it sets. So the lists hold weakly, and after a case the globals and UIParent's children are as before it.
ALL = setmetatable({}, { __mode = "v" })
EVENTS = setmetatable({}, { __index = function(t, event)
	t[event] = setmetatable({}, { __mode = "k" })
	return t[event]
end })
C_Timer.After = function() end
-- (Not restored: T.case takes the errors a case collected after it ends.)
local THEIRS = { ERRORS = true, PRINTS = true }
local globals, children = {}, #UIParent.kids
for k, v in pairs(_G) do globals[k] = v end
local function Free()
	-- luacheck: globals UIParent (its children taken off it)
	for k in pairs(_G) do if globals[k] == nil and not THEIRS[k] then _G[k] = nil end end
	for k, v in pairs(globals) do if not THEIRS[k] then _G[k] = v end end
	for i = #UIParent.kids, children + 1, -1 do UIParent.kids[i] = nil end
	tips, owner = {}, nil
	collectgarbage()
end
local function Case(name, fn)
	T.case(name, function()
		local ok, err = pcall(fn)
		Free()
		if not ok then error(err, 0) end
	end)
end

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
local function Price(w, line, price)
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == line then for i = 1, #data[3], 2 do w.price[data[3][i]] = price(data[3][i]) end end
	end
	w.Route.Forget("prices")
end

-- The page on a real Doc, `width` wide (300: the docked pane's size; 420, 640: the window's), every write counted.
-- view: the scroll frame's height, with a scroll that does what the game's does (offset kept within the child's
-- height less the view; the child as tall as Finish made it), so a held slot can be read on screen.
local function Page(w, line, width, docked, view)
	local ns = w.ns
	ns.API, ns.Items, ns.me = ns.API or NS.API, ns.Items or NS.Items, ns.me or NS.me
	PG.Load(ns, "SecureOver.lua")
	PG.Load(ns, "Doc.lua")
	ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(ns, "RoutePage.lua")
	local p = { d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { pad = 14, width = width }), log = {}, n = {} }
	view = view or 2000
	local s, at = p.d.scroll, 0
	local function Range() return math.max(0, (p.d.child:GetHeight() or 0) - view) end
	rawset(s, "GetHeight", function() return view end)
	rawset(s, "GetVerticalScroll", function() return at end)
	rawset(s, "GetVerticalScrollRange", function() return Range() end)
	rawset(s, "SetVerticalScroll", function(_, v) at = math.max(0, math.min(v, Range())) end)
	-- The scroll offset now, and where a frame's top is on screen (its page y less the scroll).
	function p.Scroll() return at end
	function p.ScreenTop(f) return -f.points[1][5] - at end
	local function Count(what, ...)
		p.n[what] = (p.n[what] or 0) + 1
		local t = { what }
		for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
		p.log[#p.log + 1] = table.concat(t, " ")
	end
	local R, Can = w.Route, ns.Can
	local set, switch, fish = R.SetSpec, R.Switch, R.SetFishingRoute
	R.SetSpec = function(...) Count("spec", ...) return set(...) end
	R.Switch = function(...) local ok = switch(...) if ok then Count("switch", ...) end return ok end
	R.SetFishingRoute = function(...) Count("fishing", ...) return fish(...) end
	local buy, part = Can.SetBuyInstead, Can.SetPartBuy
	Can.SetBuyInstead = function(...) Count("buyInstead", ...) return buy(...) end
	Can.SetPartBuy = function(...) Count("partBuy", ...) return part(...) end
	ns.Set = function(key, v) Count("setting", key, v) w.settings[key] = v R.Forget("setting") end
	local ctx = { pick = docked and function() end or nil }
	function p.Draw()
		p.d:Begin()
		ns.RoutePage.Draw(p.d, ctx, line)
		p.d:Finish()
	end
	ctx.redraw = p.Draw
	-- The shown buttons with this text, in draw order (by place on the page).
	function p.All(text)
		local out = {}
		for _, pool in pairs(p.d.pools) do
			for _, b in ipairs(pool.list) do
				if rawget(b, "SetOff") and b:IsShown() and b.text:GetText() == text then out[#out + 1] = b end
			end
		end
		table.sort(out, function(a, b) return a.points[1][5] > b.points[1][5] end)
		return out
	end
	function p.Button(text) return p.All(text)[1] end
	-- The game's controller press: the selected frame's click when enabled, shown or not.
	function p.Pad(b)
		if b:IsEnabled() and b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") return true end
		return false
	end
	-- The middle of a frame, in the page's own coordinates.
	function p.Spot(f)
		local pt = f.points[1]
		return pt[4] + f:GetWidth() / 2, -pt[5] + f:GetHeight() / 2
	end
	-- What a mouse press at (x, y) lands on: a shown button (an off one takes the press and does nothing), or a shown
	-- row that does something.
	function p.At(x, y)
		for _, pool in pairs(p.d.pools) do
			for _, f in ipairs(pool.list) do
				local pt = f.points and f.points[1]
				if pt and f:IsShown() and f.scripts.OnClick then
					local l, t = pt[4], -pt[5]
					if x >= l and x <= l + f:GetWidth() and y >= t and y <= t + f:GetHeight() then
						local button = rawget(f, "SetOff") ~= nil
						if button or rawget(f, "onClick") then return f end
					end
				end
			end
		end
	end
	-- A mouse press: a button only when enabled (the game sends no click to a disabled one), a row always.
	function p.Mouse(f)
		if not f then return false end
		if rawget(f, "SetOff") and not f:IsEnabled() then return false end
		f.scripts.OnClick(f, "LeftButton")
		return true
	end
	function p.Name(f)
		if not f then return "nothing" end
		local t = rawget(f, "SetOff") and f.text:GetText() or (rawget(f, "left") and f.left:GetText())
		return PG.Plain(t) .. ((rawget(f, "SetOff") and not f:IsEnabled()) and " (off)" or "") .. (f:IsShown() and "" or " (hidden)")
	end
	-- Below the page's total: where the saving (or switched) row starts and where Route Switches starts.
	function p.Offsets()
		local top, slot, after
		for _, f in ipairs(p.d.pools.row and p.d.pools.row.list or {}) do
			if f:IsShown() then
				local t, y = PG.Plain(f.left:GetText()), -f.points[1][5]
				if t:find("^Total Purchase Estimate to ") then top = y end
				if t == "Cheaper Route Saves (Estimate)" or t == "Switched to Cheaper Route" then slot = y end
				if t == "Route Switches" then after = y end
			end
		end
		return top and slot and after and ((slot - top) .. " / " .. (after - top)) or "none"
	end
	function p.Settle(n)
		w.Updates(n or 100000)
		p.Draw()
	end
	p.Draw()
	return p
end

local TAILOR = 197
local PARTNER = { [LEATHER] = SKINNING, [SMITH] = MINING }
-- A saving offered: solved at one set of prices, then the prices moved by `by` (06h's and DDS-15's fixtures). The shown
-- route is solved once per setup and kept as the character's saved table, plain values; each case has a copy of it in a
-- new world.
local saves = {}
local function Offer(line, skill, gather, by, width, docked, view)
	local profs = { { line, skill, 300 } }
	if PARTNER[line] then profs[2] = { PARTNER[line], 300, 300 } end
	local function Solved(price, save)
		local w = RW.World{ line = line, skill = skill, max = 300, side = "A", level = 60, gatherData = gather, professions = profs }
		w.settings.routeGather = gather
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, line, price)
		return w, w.Route.Solve(line)
	end
	local key = line .. ":" .. skill .. ":" .. tostring(gather)
	if not saves[key] then saves[key] = Copy(Solved(Spread).char) end
	local w, plan = Solved(Moved(by), saves[key])
	if not (plan and plan.better and plan.better.saves > 0) then return nil end
	return w, Page(w, line, width, docked, view)
end
local function RowNamed(p, text)
	for _, f in ipairs(p.d.pools.row and p.d.pools.row.list or {}) do
		if f:IsShown() and PG.Plain(f.left:GetText()) == text then return f end
	end
end
-- The row naming `item` whose sub line is `sub` (plain), or starts with it when `prefix`.
local function ItemRow(p, w, item, sub, prefix)
	local name = PG.Plain((w.ns.Doc.ItemName(item)))
	for _, f in ipairs(p.d.pools.row and p.d.pools.row.list or {}) do
		if f:IsShown() and PG.Plain(f.left:GetText()) == name then
			local s = PG.Plain(f.sub:GetText() or "")
			if (prefix and s:sub(1, #sub) == sub) or s == sub then return f end
		end
	end
end
-- test_route_reuse's page with a specialization's Pick on it (a saving offered at 75).
local function Offered(line, width, docked)
	local save
	for _, price in ipairs({ Spread, Moved(1) }) do
		local w = RW.World{ line = line, skill = 1, max = 75, professions = { { line, 1, 75 }, { line == SMITH and MINING or SKINNING, 300, 300 } } }
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, line, price)
		local plan = w.Route.Solve(line)
		save = w.char
		if price ~= Spread then
			if not (plan.better and plan.better.saves > 0) then return nil end
			return w, Page(w, line, width, docked)
		end
	end
end
local function Steps(plan) local n = 0 for _, st in ipairs(plan.steps or {}) do if st.spell then n = n + 1 end end return n end
local LAYOUTS = { { 300, true }, { 420, false }, { 640, false } }

-- 1. H1 and the slot held on screen (DDS-04 ruling, track 1). A real Switch whose route comes back LONGER (DDS-15's
-- closest case: Leatherworking 1, buying, prices moved 2: 15 to 19 steps) or SHORTER (Blacksmithing 60 moved 4, Tailoring
-- 1 moved 2: 06h's cases where the old order put a setting under the spot). Two views: the whole page in sight from
-- its top (2000), and a 400 view scrolled so Switch sits 300 down. Switch pressed by mouse; the route lands; then three
-- more mouse presses at the same point on screen, and the controller's press on the slot's frame.
-- FAILS on core: the slot's screen place moves (no anchor), and after landing the slot has no frame (Gap(30)).
local CASES = {
	{ LEATHER, 1, false, 2, "Leatherworking 1, buying, prices moved 2 (longer)" },
	{ SMITH, 60, false, 4, "Blacksmithing 60, buying, prices moved 4 (shorter)" },
	{ TAILOR, 1, false, 2, "Tailoring 1, buying, prices moved 2 (shorter)" },
}
for _, c in ipairs(CASES) do
	for _, lay in ipairs(LAYOUTS) do
		for _, sight in ipairs({ { 2000, false }, { 400, true } }) do
			local what = ("%s, %d %s, view %d%s"):format(c[5], lay[1], lay[2] and "docked" or "window", sight[1],
				sight[2] and " scrolled" or "")
			Case(what .. ": the slot stays where it was on screen, and presses there write nothing", function()
				local w, p = Offer(c[1], c[2], c[3], c[4], lay[1], lay[2], sight[1])
				T.ok(w, "(a saving offered)")
				if not w then return end
				local b = p.Button("Switch")
				T.ok(b and b:IsEnabled(), "(Switch on)")
				if sight[2] then
					p.d.scroll:SetVerticalScroll(math.max(0, -b.points[1][5] - 300))
				end
				local row = RowNamed(p, "Cheaper Route Saves (Estimate)")
				local rowAt, at = p.ScreenTop(row), p.ScreenTop(b)
				local x, y = p.Spot(b)
				local sy = y - p.Scroll()                      -- (the pointer's place on screen)
				local plan0 = w.Route.Get(c[1])
				local steps0 = Steps(plan0)
				p.Mouse(p.At(x, sy + p.Scroll()))
				p.Settle()
				local plan = w.Route.Get(c[1])
				T.eq(plan.stale or plan.held or plan.switched, nil, "(the new route in)")
				local said = RowNamed(p, "Switched to Cheaper Route")
				SAY("HELD", what, "steps", steps0 .. ">" .. Steps(plan), "scroll", p.Scroll(), "row", rowAt, "->",
					said and p.ScreenTop(said) or "none", "offer again", plan.better ~= nil)
				if plan.better then return end            -- (an offer straight back: another case, F8)
				T.eq(said and p.ScreenTop(said), rowAt, "the slot's row where the saving row was on screen")
				local slot = p.d.pools.switch and p.d.pools.switch.list[1]
				T.ok(slot and slot:IsShown(), "the slot's frame still shown (a controller's cursor on it sees it)")
				T.eq(slot and p.ScreenTop(slot), at, "and where Switch was on screen")
				T.eq(slot and slot:IsEnabled(), false, "off")
				local under = {}
				for _ = 1, 3 do
					local f = p.At(x, sy + p.Scroll())
					under[#under + 1] = p.Name(f)
					p.Mouse(f)
					p.Settle()
				end
				SAY("UNDER", what, table.concat(under, " > "), "|", table.concat(p.log, "; "))
				T.eq(under[1], "Switched (off)", "under the pointer: the slot's own frame, off")
				-- (The game's controller press: the selected frame's click only while enabled, SmartNavigation.lua:1646-1652.)
				T.eq(slot and p.Pad(slot), false, "the controller's press on it: nothing (off)")
				T.eq(p.n.switch, 1, "one Switch")
				T.eq(p.n.setting, nil, "no setting written")
				T.eq(p.n.spec, nil, "no specialization saved")
				T.eq(p.Button("Confirm Pick"), nil, "no pick asked")
				-- (A fresh draw: the page shown again. Nothing held: no room, no pad.)
				p.d.scroll.scripts.OnHide(p.d.scroll)
				p.Draw()
				T.eq(p.d.pin, nil, "after a fresh draw nothing is held")
				T.eq(p.d.child:GetHeight(), math.max(1, p.d.y), "and the page is as tall as what it draws")
			end)
		end
	end
end

-- 2. H3 (DDS-15, DDS-10/12): Russian, where Pick (Выбрать) is wider than Cancel (Отмена). Pick pressed; a second press
-- near Pick's right edge must land on Cancel, never on Confirm Pick. FAILS on core (Confirm Pick at Cancel's width + 6,
-- inside Pick's old rectangle: a specialization saved).
for _, lay in ipairs(LAYOUTS) do
	local what = ("H3, Russian words, Leatherworking, %d %s"):format(lay[1], lay[2] and "docked" or "window")
	Case(what .. ": Pick, then a press at its right edge cancels", function()
		local w, p = Offered(LEATHER, lay[1], lay[2])
		T.ok(w, "(a page with a Pick)")
		if not w then return end
		local L = w.ns.L
		L["Pick"], L["Cancel"], L["Confirm Pick"] = "Выбрать", "Отмена", "Подтвердить выбор"
		p.Draw()
		local pick = p.Button("Выбрать")
		T.ok(pick, "(Pick, in Russian)")
		if not pick then return end
		local l, top, wide = pick.points[1][4], -pick.points[1][5], pick:GetWidth()
		p.Mouse(p.At(l + wide / 2, top + 12))
		local cancel, confirm = p.Button("Отмена"), p.Button("Подтвердить выбор")
		T.ok(cancel and confirm, "(waiting: Cancel and Confirm Pick)")
		if not (cancel and confirm) then return end
		SAY("H3", what, "Pick", l, wide, "Cancel", cancel.points[1][4], cancel:GetWidth(), "Confirm", confirm.points[1][4],
			-confirm.points[1][5])
		T.eq(cancel.points[1][4], l, "Cancel where Pick was")
		T.ok(cancel:GetWidth() >= wide, "Cancel at least as wide as Pick was")
		local clear = -confirm.points[1][5] ~= top or confirm.points[1][4] >= l + wide
		T.ok(clear, "Confirm Pick clear of Pick's old place")
		for _, x in ipairs({ l + 2, l + wide / 2, l + wide - 2 }) do
			T.eq(p.Name(p.At(x, top + 12)), "Отмена", "under Pick's old place at +" .. (x - l) .. ": Cancel")
		end
		p.Mouse(p.At(l + wide - 2, top + 12))
		T.eq(p.n.spec, nil, "no specialization saved")
		T.eq(p.Button("Подтвердить выбор"), nil, "the pick taken back")
	end)
end

-- 3. Stale answered rows (DDS-04 ruling): Still to Make's answered part shows no count once the route stops making it,
-- and every answered row goes at the next fresh draw. Leatherworking 1, Gather It Yourself, Skinning 300 (part 15407
-- dearer to make: test_route_asks' fixture). FAILS on core: the old count stays, and the row stays after a fresh draw.
Case("Still to Make: Buy Instead answered, then a fresh draw", function()
	local w = RW.World{ line = LEATHER, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { LEATHER, 1, 300 }, { SKINNING, 300, 300 } } }
	w.settings.routeGather = true
	Price(w, LEATHER, Spread)
	w.Route.Solve(LEATHER)
	local p = Page(w, LEATHER, 420)
	local list = p.All("Buy Instead")
	local b = list[#list]
	T.ok(b, "(Still to Make's Buy Instead)")
	if not b then return end
	local x, y = p.Spot(b)
	-- (As the game does it: drawn at once (its solve started by that draw), then the solve played out and drawn again.)
	p.Mouse(p.At(x, y))
	p.Draw()
	p.Settle()
	T.eq(p.n.partBuy, 1, "(answered)")
	local item = tonumber(tostring(p.log[1] or ""):match("partBuy (%d+)"))
	T.ok(item, "(the part answered)")
	local plan = w.Route.Get(LEATHER)
	local made = false
	for _, e in ipairs(plan.toMake or {}) do if e.item == item then made = true end end
	local row = ItemRow(p, w, item, "Make with", true)
	SAY("PART", "item", item, "still made", made, "row right", row and PG.Plain(row.right:GetText()) or "none")
	T.ok(row, "the answered part's row kept in its place")
	if row and not made then
		T.eq(PG.Plain(row.right:GetText() or ""), "", "no count: the route no longer makes it")
	end
	T.eq(p.Name(p.At(x, y)), "nothing", "nothing to press where its buttons were")
	-- (A plan no press brought: prices moved, its solve started by a draw and played out.)
	Price(w, LEATHER, Moved(5))
	p.Draw()
	p.Settle()
	T.eq(w.Route.Get(LEATHER).stale, nil, "(the new plan in)")
	local again = w.Route.Get(LEATHER)
	local still = false
	for _, e in ipairs(again.toMake or {}) do if e.item == item then still = true end end
	SAY("PART", "after prices moved: still made", still)
	if not still then T.eq(ItemRow(p, w, item, "Make with", true), nil, "after a fresh draw the answered row is gone") end
end)
Case("Can't Be Gathered: an answered row goes when the page is shown again", function()
	local w = RW.World{ line = SMITH, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { SMITH, 1, 300 }, { MINING, 1, 300 } } }
	w.settings.routeGather = true
	Price(w, SMITH, Spread)
	w.Route.Solve(SMITH)
	local p = Page(w, SMITH, 420)
	local list = w.ns.RoutePage.CantGather(SMITH)
	T.ok(#list >= 2, "(two asks)")
	if #list < 2 then return end
	local first, why = list[1].item, PG.Plain(list[1].text)
	local b = p.Button("Buy Instead")
	local x, y = p.Spot(b)
	p.Mouse(p.At(x, y))
	p.Draw()
	p.Settle()
	T.ok(ItemRow(p, w, first, why), "answered: its row kept in its place")
	T.eq(p.Name(p.At(x, y)), "nothing", "nothing to press where its buttons were")
	p.d.scroll.scripts.OnHide(p.d.scroll)
	p.Draw()
	T.eq(ItemRow(p, w, first, why), nil, "shown again: the answered row is gone")
	T.eq(#p.All("Keep"), #w.ns.RoutePage.CantGather(SMITH), "the rest still asked (their Keep)")
end)

-- 4. The empty area over the page (owner's checklist, 2026-12-21, seller-undo-4): a step row pressed held its slot
-- (D:Pin); Chance by Skill Point above it opened or closed after that moved the slot, and the held slot scrolled the page
-- or put room above it. A fold's press lets go of any slot and keeps its own row (D:Keep), adding no space; a step's
-- press does the same.
local FOLD = "Chance by Skill Point"
-- (mode: the window's, "expanded" unless said. "compact": a picked step's ledger is under its row.)
local function FoldPage(view, mode)
	for _, skill in ipairs({ 150, 100, 200, 60, 250 }) do
		local w = RW.World{ line = LEATHER, skill = skill, max = 300, side = "H", level = 60,
			professions = { { LEATHER, skill, 300 }, { SKINNING, 300, 300 } } }
		w.settings.newLayout, w.settings.window = true, "recipes"
		w.ns.Host = w.ns.Host or NS.Host
		w.ns.Window = { Showing = function(key) return key == "route" end, Mode = function() return mode or "expanded" end, DetailTop = function() end }
		PG.Load(w.ns, "WindowPreview.lua")
		Price(w, LEATHER, Spread)
		w.Route.Solve(LEATHER)
		local p = Page(w, LEATHER, 420, false, view)
		p.d.redraw = p.Draw
		p.Draw()
		if RowNamed(p, FOLD) then return p end
	end
	error("no page with " .. FOLD)
end
local function FirstRow(p)
	local y
	for _, f in ipairs(p.d.pools.row.list) do
		if f:IsShown() then y = math.min(y or math.huge, -f.points[1][5]) end
	end
	return y
end
-- (The current step's row in the list: picking it changes nothing the page draws.)
local function PickStep(p)
	local best
	for _, f in ipairs(p.d.pools.row.list) do
		if f:IsShown() and PG.Plain(f.left:GetText()):find("^%d+%-%d+  ") and (not best or f.points[1][5] > best.points[1][5]) then best = f end
	end
	T.ok(best, "(a step row)")
	p.Mouse(best)
end
local function Press(p, name, want)
	p.Mouse(RowNamed(p, name))
	T.eq(PG.Plain(RowNamed(p, name).right:GetText()), want, name .. " reads " .. want)
end
local function NoRoom(p, first, what)
	T.eq(FirstRow(p), first, what .. ": the first row where the page begins")
	T.eq(p.d.child:GetHeight(), math.max(1, p.d.y), what .. ": the page as tall as what it draws")
end

Case("fold at the top: opened, a step picked, closed: no empty area", function()
	local p = FoldPage(400)
	local first, tall = FirstRow(p), p.d.child:GetHeight()
	local at = p.ScreenTop(RowNamed(p, FOLD))
	Press(p, FOLD, "Hide")
	T.ok(p.d.child:GetHeight() > tall, "(its rows are there)")
	PickStep(p)
	Press(p, FOLD, "Show")
	NoRoom(p, first, "closed")
	T.eq(p.Scroll(), 0, "at the top")
	T.eq(p.ScreenTop(RowNamed(p, FOLD)), at, "the fold's row where it was")
end)
Case("fold filling upwards: a step picked, opened, scrolled up, closed: no empty area", function()
	local p = FoldPage(400)
	local first, at = FirstRow(p), p.ScreenTop(RowNamed(p, FOLD))
	PickStep(p)
	Press(p, FOLD, "Hide")
	T.eq(p.ScreenTop(RowNamed(p, FOLD)), at, "opened: its row stays, the rows open under it")
	p.d.scroll.scripts.OnMouseWheel(p.d.scroll, 100)
	Press(p, FOLD, "Show")
	NoRoom(p, first, "closed")
	T.eq(p.ScreenTop(RowNamed(p, FOLD)), at, "closed: its row where it was")
end)
Case("fold in the middle of the scroll: its row stays through every press", function()
	local p = FoldPage(400)
	local first = FirstRow(p)
	PickStep(p)
	p.d.scroll:SetVerticalScroll(40)
	local at = p.ScreenTop(RowNamed(p, FOLD))
	for i = 1, 4 do
		Press(p, FOLD, i % 2 == 1 and "Hide" or "Show")
		T.eq(p.ScreenTop(RowNamed(p, FOLD)), at, "press " .. i .. ": the row in place")
		T.eq(p.Scroll(), 40, "press " .. i .. ": the scroll kept")
		NoRoom(p, first, "press " .. i)
	end
end)
Case("fold at the end of the scroll: closed, the page ends at its last row", function()
	local tall = FoldPage(400).d.child:GetHeight()
	local p = FoldPage(tall - 30)         -- (30 to scroll while it is closed)
	local first = FirstRow(p)
	Press(p, FOLD, "Hide")
	local y = -RowNamed(p, FOLD).points[1][5]
	p.d.scroll:SetVerticalScroll(y)       -- (its row at the top of the view)
	T.ok(p.Scroll() > 30, "(past where the closed page ends)")
	PickStep(p)
	Press(p, FOLD, "Show")
	NoRoom(p, first, "closed")
	T.eq(p.Scroll(), 30, "at the page's own end, nothing blank under it")
end)
Case("a page shorter than the view: nothing scrolls, nothing is added", function()
	local p = FoldPage(5000)
	local first, at = FirstRow(p), p.ScreenTop(RowNamed(p, FOLD))
	PickStep(p)
	for i = 1, 4 do
		Press(p, FOLD, i % 2 == 1 and "Hide" or "Show")
		T.eq(p.Scroll(), 0, "press " .. i .. ": not scrolled")
		T.eq(p.ScreenTop(RowNamed(p, FOLD)), at, "press " .. i .. ": the row in place")
		NoRoom(p, first, "press " .. i)
	end
end)
Case("a specialization's Recipe List near the end: closed, no blank left under the page", function()
	local p = FoldPage(400)
	local first = FirstRow(p)
	T.ok(RowNamed(p, "Recipe List"), "(a Recipe List)")
	PickStep(p)
	p.d.scroll.scripts.OnMouseWheel(p.d.scroll, -1000)
	Press(p, "Recipe List", "Hide")
	p.d.scroll.scripts.OnMouseWheel(p.d.scroll, -2)
	Press(p, "Recipe List", "Show")
	NoRoom(p, first, "closed")
end)

-- 5. The compact window (the ruling of 2026-12-21): a picked step's ledger opens under its row and the last one's goes
-- from above it. No room is added above the page for that, in any layout: the row stays as far as the page scrolls.
-- FAILS on ed351bd4 (the step's held slot put room above the page).
-- The step rows' names, from the top.
local function StepNames(p)
	local rows, names = {}, {}
	for _, f in ipairs(p.d.pools.row.list) do
		if f:IsShown() and PG.Plain(f.left:GetText()):find("^%d+%-%d+  ") then rows[#rows + 1] = f end
	end
	table.sort(rows, function(a, b) return a.points[1][5] > b.points[1][5] end)
	for i, f in ipairs(rows) do names[i] = PG.Plain(f.left:GetText()) end
	return names
end
Case("compact, at the page's top: any steps picked, in any order: no empty area above", function()
	local p = FoldPage(400, "compact")
	local first, names = FirstRow(p), StepNames(p)
	T.ok(#names >= 4, "(four steps: " .. #names .. ")")
	local plain = p.d.child:GetHeight()
	p.Mouse(RowNamed(p, names[2]))
	T.ok(p.d.child:GetHeight() > plain, "(its ledger under it)")
	for i, k in ipairs({ 3, 4, 2, 4, 3 }) do
		p.d.scroll:SetVerticalScroll(0)
		p.Mouse(RowNamed(p, names[k]))
		local what = "press " .. i .. ", step " .. k
		NoRoom(p, first, what)
		T.eq(p.d.pin, nil, what .. ": no slot held")
		T.eq(RowNamed(p, names[k]).mark:IsShown(), true, what .. ": the pick")
	end
end)
Case("compact, scrolled: the pressed step stays in place, and pressing it again changes nothing", function()
	local p = FoldPage(400, "compact")
	local first, names = FirstRow(p), StepNames(p)
	p.Mouse(RowNamed(p, names[2]))
	-- (Its row near the top of the view: the page above it is longer than the ledger that goes.)
	p.d.scroll:SetVerticalScroll(-RowNamed(p, names[3]).points[1][5] - 10)
	local at = p.ScreenTop(RowNamed(p, names[3]))
	for i = 1, 4 do
		p.Mouse(RowNamed(p, names[3]))
		T.eq(p.ScreenTop(RowNamed(p, names[3])), at, "press " .. i .. ": the row where it was on screen")
		T.eq(RowNamed(p, names[3]).mark:IsShown(), true, "press " .. i .. ": still the pick")
		NoRoom(p, first, "press " .. i)
	end
end)

-- 6. A row pressed while Switch is on its way (2026-12-21): a fold let go of Switch's held slot (D:Keep), so the route
-- landing after it moved the slot. The slot stays held until the new route is in, whatever fold or step is pressed; the
-- fold still opens and closes. FAILS on the source before D:Pin's holds (the folds); the step alone passed there, by the
-- page's own guard, and FAILS on ed351bd4.
-- A page with an offer and the fold, New Layout on, Switch 300 down a view of 400.
local fixture
local function SwitchPage(mode)
	for _, c in ipairs(fixture and { fixture } or { { LEATHER, 1, 2 }, { SMITH, 60, 4 }, { TAILOR, 1, 2 }, { LEATHER, 60, 1 }, { LEATHER, 100, 1 },
		{ LEATHER, 100, 2 }, { LEATHER, 150, 1 }, { LEATHER, 150, 2 }, { SMITH, 100, 1 }, { SMITH, 150, 2 }, { TAILOR, 100, 1 }, { TAILOR, 150, 2 } }) do
		local w, p = Offer(c[1], c[2], false, c[3], 420, false, 400)
		if w then
			w.settings.newLayout, w.settings.window = true, "recipes"
			w.ns.Host = w.ns.Host or NS.Host
			w.ns.Window = { Showing = function(key) return key == "route" end, Mode = function() return mode end, DetailTop = function() end }
			PG.Load(w.ns, "WindowPreview.lua")
			p.d.redraw = p.Draw
			p.Settle()
			local b = p.Button("Switch")
			if b and b:IsEnabled() and RowNamed(p, FOLD) and #StepNames(p) >= 3 then
				fixture = c
				p.d.scroll:SetVerticalScroll(math.max(0, -b.points[1][5] - 300))
				return w, p, b
			end
		end
	end
	error("no page with an offer and " .. FOLD)
end
-- The new route in: the shown plan's copy with `more` steps more (its last one again) or fewer, nothing offered.
local function Land(w, more)
	local plan = {}
	for k, v in pairs(w.Route.Get(w.line)) do plan[k] = v end
	plan.better, plan.least, plan.offer, plan.held, plan.stale, plan.switched = nil, nil, nil, nil, nil, nil
	local steps = {}
	for i, st in ipairs(plan.steps) do steps[i] = st end
	for _ = 1, more do steps[#steps + 1] = steps[#steps] end
	for _ = 1, math.min(-more, #steps - 1) do steps[#steps] = nil end
	plan.steps = steps
	w.Route.Get = function() return plan end
end
local function StepPress(p)
	local name = StepNames(p)[3]
	p.Mouse(RowNamed(p, name))
	T.eq(RowNamed(p, name).mark:IsShown(), true, "the step is the pick")
end
local MEANWHILE = {
	{ "the fold opened", function(p) Press(p, FOLD, "Hide") end },
	{ "the fold opened and closed", function(p) Press(p, FOLD, "Hide") Press(p, FOLD, "Show") end },
	{ "a step pressed", StepPress },
	{ "the fold and a step pressed", function(p) Press(p, FOLD, "Hide") StepPress(p) end },
}
for _, mode in ipairs({ "expanded", "compact" }) do
	for _, m in ipairs(MEANWHILE) do
		for _, to in ipairs({ { "a longer", 6 }, { "an equal", 0 }, { "a shorter", -6 } }) do
			Case(("Switch on its way, %s (%s), then %s route: the slot stays on screen"):format(m[1], mode, to[1]), function()
				local w, p, b = SwitchPage(mode)
				local at = p.ScreenTop(b)
				p.Mouse(b)
				T.eq(b:IsEnabled(), false, "(pressed: off, its route on its way)")
				T.eq(p.ScreenTop(b), at, "pressed: in place")
				m[2](p)
				T.eq(p.d.pin and p.d.pin.key, "switch", m[1] .. ": the slot still held")
				T.eq(p.ScreenTop(b), at, m[1] .. ": in place")
				Land(w, to[2])
				p.Draw()
				T.eq(b:IsShown() and b.text:GetText(), "Switched", "(the new route in)")
				T.eq(p.ScreenTop(b), at, "the route in: in place")
				p.Draw()
				T.eq(p.ScreenTop(b), at, "drawn again: in place")
				T.ok(p.n.switch == 1 and p.n.setting == nil and p.n.spec == nil, "one Switch, nothing else written")
				-- (Its route in, the next fold pressed lets go of the slot.)
				p.Mouse(RowNamed(p, FOLD))
				T.eq(p.d.pin, nil, "a fold pressed after: the slot let go")
			end)
		end
	end
end
-- Doc alone, with a page of its own: the rule is any slot's and any fold's.
Case("Doc: a slot pinned with holds outlasts a fold's press while holds says so, one without goes", function()
	local p = FoldPage(400)
	local d = p.d
	local function Draw()
		d:Begin()
		if d:Fold({ key = "mine", title = "A Section" }) then for i = 1, 5 do d:Line("inside " .. i) end end
		d:Room("slot")
		d:Spot("slot")
		for i = 1, 60 do d:Line("line " .. i) end
		d:Finish()
	end
	d.redraw = Draw
	Draw()
	local function At() return d.at.slot - p.Scroll() end
	local at, holding = At(), true
	d:Pin("slot", function() return holding end)
	Press(p, "A Section", "Hide")
	T.eq(d.pin and d.pin.key, "slot", "held: the slot stays")
	T.eq(At(), at, "and in place, the section open above it")
	Press(p, "A Section", "Show")
	T.eq(At(), at, "closed: in place")
	holding = false
	Press(p, "A Section", "Hide")
	T.eq(d.pin, nil, "no longer needed: the press lets go")
	d:Pin("slot")
	Press(p, "A Section", "Show")
	T.eq(d.pin, nil, "pinned without holds: the press lets go")
end)
return T.done()
