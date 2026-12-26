-- The asks and Switch of the Route page under repeated presses, each case tied to one change (06h, j-1 corrections):
--   H2: a mouse double click on a Can't Be Gathered answer answered the NEXT material too (its row moved up under the
--     pointer once the first was answered). Fixed by keeping the answered ask's place, its buttons' line saying the answer.
--     Real data: Blacksmithing under Gather It Yourself, Mining 1/50/100 (the materials are the solve's own st.needs).
--   step 19: each ask's own frames. Reverted, a controller's second press lands on the next material's Buy Instead.
--   step 22: Route Switches above Totals. Reverted, a real Switch (Blacksmithing 60, Tailoring 1) puts a Route Switches
--     setting under Switch's old spot, and mouse presses there write it.
--   the same for Still to Make's Buy Instead and "Gather all with Fishing?" Yes, by mouse.
-- Presses as test_route_reuse: controller = the selected frame's click when enabled (the game's rule), mouse = whatever
-- shown frame covers the spot. FAILS on j-1 (H2), on 06h-m-19 (step 19 reverted), on 06h-m-22 (step 22 reverted).
-- luacheck: read globals T NS ADDON_ROOT UIParent CreateFrame SAY
-- luacheck: globals InCombatLockdown GameTooltip IsModifiedClick
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SMITH, SKINNING, MINING, COOKING, FISHING = 165, 164, 393, 186, 185, 356

local tips, owner = {}, nil
IsModifiedClick = function() return false end     -- (FrameXML's; a plain click here)
GameTooltip = { SetOwner = function(_, o) owner, tips = o, {} end, Show = function() end, Hide = function() owner = nil end,
	IsOwned = function(_, o) return owner == o end, SetText = function(_, x) tips[#tips + 1] = x end,
	AddLine = function(_, x) tips[#tips + 1] = x end }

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
local function Page(w, line, width, docked)
	local ns = w.ns
	ns.API, ns.Items, ns.me = ns.API or NS.API, ns.Items or NS.Items, ns.me or NS.me
	PG.Load(ns, "SecureOver.lua")
	PG.Load(ns, "Doc.lua")
	ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(ns, "RoutePage.lua")
	local p = { d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { pad = 14, width = width }), log = {}, n = {} }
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
local LAYOUTS = { { 300, true }, { 420, false }, { 640, false } }
-- A press of the kind named on `target` (controller: the frame; mouse: whatever covers the spot now).
local function Press(p, how, frame, x, y)
	if how == "controller" then return p.Pad(frame) end
	return p.Mouse(p.At(x, y))
end
-- Blacksmithing under Gather It Yourself with Mining at `rank`: the page, and the materials it can't gather.
local function Smith(skill, rank, width, docked)
	local w = RW.World{ line = SMITH, skill = skill, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { SMITH, skill, 300 }, { MINING, rank, 300 } } }
	w.settings.routeGather = true
	Price(w, SMITH, Spread)
	w.Route.Solve(SMITH)
	return w, Page(w, SMITH, width, docked), w.ns.RoutePage.CantGather(SMITH)
end
local function Others(w, item)
	local n = 0
	for k in pairs(w.char.buyInstead or {}) do if k ~= item then n = n + 1 end end
	return n
end

-- H2 and step 19: a double press on the FIRST Buy Instead of two or more, as the game does it: the page drawn at once
-- (stale: its solve started by the answer), the solve played out and the page drawn again, then the second press.
for _, how in ipairs({ "mouse", "controller" }) do
	T.case("Can't Be Gathered, " .. how .. ": a double press on the first Buy Instead answers that material only", function()
		local seen, multi = 0, 0
		for _, skill in ipairs({ 1, 120 }) do
			for _, rank in ipairs({ 1, 50, 100 }) do
				for _, lay in ipairs(LAYOUTS) do
					local w, p, list = Smith(skill, rank, lay[1], lay[2])
					seen = seen + 1
					if #list >= 2 then
						multi = multi + 1
						local b = p.Button("Buy Instead")
						local x, y = p.Spot(b)
						local first = list[1].item
						Press(p, how, b, x, y)
						p.Draw()
						p.Settle()
						local landed = p.Name(how == "controller" and b or p.At(x, y))
						Press(p, how, b, x, y)
						p.Settle()
						local what = ("Blacksmithing %d, Mining %d, %d %s"):format(skill, rank, lay[1], lay[2] and "docked" or "window")
						SAY("ASK", how, what, "asks", #list, "second press on", landed, "|", table.concat(p.log, "; "))
						T.eq(w.char.buyInstead and w.char.buyInstead[first], true, what .. ": the first material, Buy Instead")
						T.eq(Others(w, first), 0, what .. ": no other material answered")
						T.eq(p.n.spec, nil, what .. ": no specialization saved")
						T.eq(p.n.setting, nil, what .. ": no setting written")
					end
				end
			end
		end
		SAY("SETUPS", how, seen, "with two asks or more", multi)
		T.ok(multi >= 6, "(setups with two asks or more: " .. multi .. ")")
	end)
end
T.case("Can't Be Gathered: the answered ask keeps its place and says the answer; reset, it is asked again", function()
	local w, p, list = Smith(1, 1, 420, false)
	T.ok(#list >= 2, "(two asks)")
	local b = p.Button("Buy Instead")
	local x, y = p.Spot(b)
	-- (Where the first material's row is: the page above the asks can change with the new route, so places are
	-- measured from it.)
	local function RowY(text)
		for _, f in ipairs(p.d.pools.row.list) do
			if f:IsShown() and PG.Plain(f.left:GetText()) == text then return -f.points[1][5] end
		end
	end
	local name = PG.Plain((w.ns.Doc.ItemName(list[1].item)))
	local first = RowY(name)
	local _, sy = p.Spot(p.All("Buy Instead")[2])
	local _, by = p.Spot(b)
	p.Mouse(p.At(x, y))
	p.Settle()
	local after = RowY(name)
	T.ok(after, "the answered material's row stays")
	if not after then return end
	local moved = after - first
	T.eq(p.Name(p.At(x, by + moved)), "nothing", "where its buttons were: nothing to press")
	local said = false
	for _, f in ipairs(p.d.pools["text:small"] and p.d.pools["text:small"].list or {}) do
		if f:IsShown() and PG.Plain(f:GetText()) == "Buy Instead" then said = true end
	end
	T.ok(said, "the answer said there")
	local now = p.Button("Buy Instead")
	T.ok(now, "(the second material still asked)")
	local _, ny = p.Spot(now)
	T.eq(ny - moved, sy, "the second material's Buy Instead where it was, beside the first's row")
	w.ns.Can.ResetBuyInstead()
	p.Settle()
	T.eq(#p.All("Keep"), #w.ns.RoutePage.CantGather(SMITH), "reset: each material asked again (its Keep)")
end)

-- Step 22: real Switches that, under the old order, put a Route Switches setting under Switch's old spot (06h's spot
-- sweep, logs/06h-spotw-fix-164 and -197). Three mouse presses there after the new route is drawn.
local function Kept(line, skill, gather, by, width, docked)
	local profs = { { line, skill, 300 } }
	if line == SMITH then profs[2] = { MINING, 300, 300 } end
	local save
	for _, price in ipairs({ Spread, Moved(by) }) do
		local w = RW.World{ line = line, skill = skill, max = 300, side = "A", level = 60, gatherData = gather, professions = profs }
		w.settings.routeGather = gather
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, line, price)
		local plan = w.Route.Solve(line)
		save = w.char
		if price ~= Spread then
			if not (plan and plan.better and plan.better.saves > 0) then return nil end
			return w, Page(w, line, width, docked)
		end
	end
end
for _, c in ipairs({ { SMITH, 60, false, 4 }, { TAILOR, 1, false, 2 } }) do
	for _, lay in ipairs(LAYOUTS) do
		local what = ("%s %d, buying, prices moved %d, %d %s"):format(c[1] == SMITH and "Blacksmithing" or "Tailoring", c[2], c[4], lay[1],
			lay[2] and "docked" or "window")
		T.case(what .. ": presses at Switch's old spot write no setting", function()
			local w, p = Kept(c[1], c[2], c[3], c[4], lay[1], lay[2])
			T.ok(w, "(a saving offered)")
			local b = p.Button("Switch")
			local x, y = p.Spot(b)
			p.Pad(b)
			p.Settle()
			local under = {}
			for _ = 1, 3 do
				under[#under + 1] = p.Name(p.At(x, y))
				p.Mouse(p.At(x, y))
				p.Settle()
			end
			SAY("SPOT", what, table.concat(under, " > "), "|", table.concat(p.log, "; "))
			T.eq(p.n.switch, 1, "one Switch")
			T.eq(p.n.setting, nil, "no setting written")
			T.eq(p.n.spec, nil, "no specialization saved")
		end)
	end
end

-- Still to Make's Buy Instead (Leatherworking 1, Gather It Yourself, Skinning 300: part 15407 dearer to make) and the
-- Fishing question's Yes (Cooking with Fishing), each double-clicked by mouse.
T.case("Still to Make, mouse: a double click on Buy Instead answers once", function()
	local w = RW.World{ line = LEATHER, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { LEATHER, 1, 300 }, { SKINNING, 300, 300 } } }
	w.settings.routeGather = true
	Price(w, LEATHER, Spread)
	w.Route.Solve(LEATHER)
	local p = Page(w, LEATHER, 420)
	local list = p.All("Buy Instead")
	local b = list[#list]
	T.ok(b, "(Still to Make's Buy Instead)")
	local x, y = p.Spot(b)
	p.Mouse(p.At(x, y))
	p.Draw()
	p.Settle()
	local landed = p.Name(p.At(x, y))
	p.Mouse(p.At(x, y))
	p.Settle()
	SAY("PART", "second click on", landed, "|", table.concat(p.log, "; "))
	T.eq(p.n.partBuy, 1, "answered once")
	T.eq(p.n.buyInstead, nil, "no material's answer")
	T.eq(p.n.setting, nil, "no setting written")
	T.eq(p.n.spec, nil, "no specialization saved")
end)
T.case("Gather all with Fishing?, mouse: a double click on Yes answers once", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { COOKING, 1, 300 }, { FISHING, 300, 300 } } }
	Price(w, COOKING, Spread)
	w.Route.Solve(COOKING)
	local p = Page(w, COOKING, 420)
	local b = p.Button("Yes")
	T.ok(b, "(asked)")
	local x, y = p.Spot(b)
	p.Mouse(p.At(x, y))
	p.Draw()
	p.Settle()
	local landed = p.Name(p.At(x, y))
	p.Mouse(p.At(x, y))
	p.Settle()
	SAY("FISHING", "second click on", landed, "|", table.concat(p.log, "; "))
	T.eq(p.n.fishing, 1, "answered once")
	T.eq(p.n.setting, nil, "no setting written")
	T.eq(p.n.buyInstead, nil, "no material's answer")
end)
return T.done()
