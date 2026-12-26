-- The Route page's buttons pressed again and again while the page is drawn anew under them, on the frames Doc.lua
-- really hands out (the real Doc, RoutePage, plan, queue and Can; prices are the test's own). Two kinds of press:
--   controller: the game's cursor keeps the frame OBJECT it selected, and its A press runs that frame's click when the frame
--     is enabled, shown or not (Blizzard_GamepadSmartNavigation smartnavigation.lua:1646-1652 Click, utility.lua:216-226
--     SmartNavigation_IsCurrentButtonClickable: IsEnabled and blockSmartNavClick only). DaylightUI.Pad's own rule is not
--     on this machine: this is the game's rule, the worst case for a hidden frame;
--   mouse: the press lands on whatever shown, enabled button or clickable row covers the same spot of the page.
-- After each press the world plays its solves and the page is drawn again. Asserted: no specialization saved, no setting
-- written, no answer saved for anything but what was pressed, nothing saved twice, and the selected frame only ever means
-- what it meant (Switch; Buy Instead; Pick/Cancel). FAILS on i-1 (Switch to Pick) and on i-held (Buy Instead to Pick,
-- Pick twice confirms, presses at Switch's spot write "Plan From Bags"); passes on 06h-fix.
-- luacheck: read globals T NS ADDON_ROOT UIParent CreateFrame SAY
-- luacheck: globals InCombatLockdown GameTooltip IsModifiedClick
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SMITH, SKINNING, MINING, COOKING, FISHING = 165, 164, 393, 186, 185, 356
local NAMES = { [LEATHER] = "Leatherworking", [SMITH] = "Blacksmithing", [COOKING] = "Cooking" }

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
-- Every saved path that differs between two copies of the character, as "a.b.c".
local function Changed(a, b, path, out)
	out = out or {}
	if type(a) ~= "table" or type(b) ~= "table" then
		if a ~= b then out[#out + 1] = path or "" end
		return out
	end
	local seen = {}
	for k, v in pairs(a) do seen[k] = true Changed(v, b[k], (path and path .. "." or "") .. tostring(k), out) end
	for k, v in pairs(b) do if not seen[k] then Changed(nil, v, (path and path .. "." or "") .. tostring(k), out) end end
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
	p.char = Copy(w.char)
	return p
end
-- Only these saved paths changed since the page was opened (prefixes).
local function OnlyChanged(w, p, allowed, what)
	local bad = {}
	for _, path in ipairs(Changed(p.char, w.char)) do
		local ok = false
		for _, a in ipairs(allowed) do if path:sub(1, #a) == a then ok = true end end
		if not ok then bad[#bad + 1] = path end
	end
	T.eq(table.concat(bad, ", "), "", what .. ": nothing else saved")
end

-- A route from 1, buying, saved at one set of prices and kept at another, with a cheaper one offered.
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
			return w, Page(w, line, width, docked), plan
		end
	end
end
local function Fight(on)
	InCombatLockdown = function() return on end
end

-- 1. SWITCH, pressed six times, the new route arriving after the first press (in a fight: after the fight ends).
for _, line in ipairs({ LEATHER, SMITH }) do
	for _, how in ipairs({ "controller", "mouse" }) do
		for _, setup in ipairs({ { 300, true, false }, { 420, false, false }, { 640, false, false }, { 420, false, true } }) do
			local width, docked, fight = setup[1], setup[2], setup[3]
			local name = ("%s, %s, %s %d%s: six presses on Switch"):format(NAMES[line], how, docked and "docked" or "window", width,
				fight and ", in a fight" or "")
			T.case(name, function()
				local w, p = Offered(line, width, docked)
				T.ok(w, "(a saving offered)")
				local b = p.Button("Switch")
				T.ok(b and b:IsEnabled(), "Switch on")
				T.ok(p.Button("Pick"), "(a specialization's Pick on the page)")
				local x, y = p.Spot(b)
				local was = p.Offsets()
				local seen = { "spot " .. x .. "," .. y }
				Fight(fight)
				for n = 1, 6 do
					local target = how == "controller" and b or p.At(x, y)
					local now = p.Button("Switch")
					seen[#seen + 1] = p.Name(target)
						.. (how == "mouse" and now and (" [Switch at " .. now.points[1][4] .. "," .. now.points[1][5] .. " " .. (now:IsEnabled() and "on" or "off") .. "]") or "")
					if target then
						if how == "controller" then p.Pad(target) else p.Mouse(target) end
					end
					if n == 2 and fight then Fight(false) w.Fire("PLAYER_REGEN_ENABLED") end
					p.Settle()
				end
				Fight(false)
				SAY("PRESSES", name, table.concat(seen, " > "))
				T.eq(p.n.switch, 1, "one Switch")
				T.eq(p.n.spec, nil, "no specialization saved")
				T.eq(p.n.setting, nil, "no setting written")
				T.eq(p.Button("Confirm Pick"), nil, "no pick asked")
				OnlyChanged(w, p, { "route." .. line .. ".committed" }, "Switch")
				-- (Controller: the selected frame only ever Switch. Mouse: the route above can be shorter or longer, so the
				-- spot can fall on something else; never on a setting's row, a Pick or a Confirm Pick.)
				for i = 2, #seen do
					local s = seen[i]:gsub(" %[.*$", "")
					if how == "controller" then
						if s:sub(1, 6) ~= "Switch" then T.eq(s, "Switch", "the selected frame only ever Switch") break end
					else
						local bad = s:find("^Pick") or s:find("^Confirm Pick") or s:find("^Gather It Yourself") or s:find("^Plan ")
							or s:find("^Use Disenchants") or s:find("^Fishing Route")
						if bad then T.eq(s, "Switch, its slot or nothing", "the spot never on a setting or a pick") break end
					end
				end
				local plan = w.Route.Get(line)
				T.eq(plan.stale or plan.switched or plan.held, nil, "(the new route in)")
				if not plan.better then
					T.eq(p.Button("Switch"), nil, "no Switch without an offer (test_route_switchpage:143)")
					local said
					for _, f in ipairs(p.d.pools.row and p.d.pools.row.list or {}) do
						if f:IsShown() and PG.Plain(f.left:GetText()) == "Switched to Cheaper Route" then said = f end
					end
					T.ok(said, "the slot: an inert row says Switched to Cheaper Route")
					T.eq(said and rawget(said, "onClick"), nil, "the row does nothing")
					tips, owner = {}, nil
					if said and said.scripts.OnEnter then said.scripts.OnEnter(said) end
					T.eq(owner == said and table.concat(tips, " | ") or nil, "Already switched.", "the row's tooltip")
					-- (Under the page's total: the slot where the saving row began, and what follows where it followed.)
					local now = p.Offsets()
					T.eq(now, was, "the slot as tall and in the same place as the saving row and Switch")
				end
			end)
		end
	end
end

-- 2. CAN'T BE GATHERED, a real ask: Leatherworking under Gather It Yourself without Skinning. The LAST material's Buy
-- Instead pressed six times.
local function Ungathered(width)
	local w = RW.World{ line = LEATHER, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { LEATHER, 1, 300 } } }
	w.settings.routeGather = true
	Price(w, LEATHER, Spread)
	w.Route.Solve(LEATHER)
	return w, Page(w, LEATHER, width)
end
for _, how in ipairs({ "controller", "mouse" }) do
	T.case("Can't Be Gathered (real: Leatherworking, no Skinning), " .. how .. ": six presses on the last Buy Instead", function()
		local w, p = Ungathered(420)
		local asks = w.ns.RoutePage.CantGather(LEATHER)
		SAY("ASKS", #asks, asks[1] and asks[1].text or "")
		T.ok(#asks > 0, "(materials the route can't gather, from the solve's own st.needs)")
		local list = p.All("Buy Instead")
		local b = list[#list]
		T.ok(b, "(the last Buy Instead)")
		T.ok(p.Button("Pick"), "(a specialization's Pick below)")
		local item = asks[#asks].item
		local x, y = p.Spot(b)
		local seen = {}
		for _ = 1, 6 do
			local target = how == "controller" and b or p.At(x, y)
			seen[#seen + 1] = p.Name(target)
			if target then
				if how == "controller" then p.Pad(target) else p.Mouse(target) end
			end
			p.Settle()
		end
		SAY("PRESSES", how, table.concat(seen, " > "), "|", table.concat(p.log, "; "))
		T.eq(p.n.spec, nil, "no specialization saved")
		T.eq(p.n.setting, nil, "no setting written")
		T.eq(p.Button("Confirm Pick"), nil, "no pick asked")
		T.eq(w.char.buyInstead and w.char.buyInstead[item], true, "the material pressed: Buy Instead")
		local others = 0
		for k in pairs(w.char.buyInstead or {}) do if k ~= item then others = others + 1 end end
		T.eq(others, 0, "no other material answered")
		if how == "controller" then
			T.eq(p.n.buyInstead, 1, "answered once")
			for _, s in ipairs(seen) do
				if s:sub(1, 11) ~= "Buy Instead" then T.eq(s, "Buy Instead", "the selected frame only ever Buy Instead") break end
			end
		end
	end)
end

-- 3. STILL TO MAKE's Buy Instead / Make: searched for in real setups (a part no step makes, dearer to make than to buy).
T.case("Still to Make's ask: a real setup, or why none", function()
	local found
	for _, line in ipairs({ LEATHER, 197, SMITH, 202 }) do
		for _, skill in ipairs({ 1, 60, 120, 180 }) do
			if not found then
				local w = RW.World{ line = line, skill = skill, max = 300, side = "A", level = 60, gatherData = true,
					professions = { { line, skill, 300 }, { line == LEATHER and SKINNING or MINING, 300, 300 } } }
				w.settings.routeGather = true
				Price(w, line, Spread)
				local plan = w.Route.Solve(line)
				for _, e in ipairs(plan and plan.toMake or {}) do
					if e.dearer and not found then found = { w = w, line = line, skill = skill, item = e.item } end
				end
			end
		end
	end
	SAY("STILL TO MAKE ASK", found and (found.line .. " at " .. found.skill .. ", item " .. found.item) or "none in 16 setups")
	if not found then T.ok(true, "none found (reported)") return end
	local w, line = found.w, found.line
	local p = Page(w, line, 420)
	local list = p.All("Buy Instead")
	local b = list[#list]
	T.ok(b, "(its Buy Instead)")
	for _ = 1, 6 do p.Pad(b) p.Settle() end
	T.eq(p.n.spec, nil, "no specialization saved")
	T.eq(p.n.setting, nil, "no setting written")
	T.eq(p.n.partBuy, 1, "answered once")
end)

-- 4. GATHER ALL WITH FISHING?: Cooking with Fishing known, Yes pressed six times.
T.case("Gather all with Fishing?, controller: six presses on Yes", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { COOKING, 1, 300 }, { FISHING, 300, 300 } } }
	Price(w, COOKING, Spread)
	w.Route.Solve(COOKING)
	local p = Page(w, COOKING, 420)
	local b = p.Button("Yes")
	T.ok(b, "(asked)")
	for _ = 1, 6 do p.Pad(b) p.Settle() end
	SAY("FISHING", table.concat(p.log, "; "))
	T.eq(p.n.fishing, 1, "answered once")
	T.eq(p.n.setting, nil, "no setting written")
	T.eq(p.n.spec, nil, "no specialization saved")
end)

-- 5. PICK: two presses on a specialization's Pick take it back; Confirm Pick only by a press made for it, once.
for _, how in ipairs({ "controller", "mouse" }) do
	T.case("Pick, " .. how .. ": a second press cancels; Confirm Pick pressed on saves one, once", function()
		local w = RW.World{ line = LEATHER, skill = 1, max = 75, professions = { { LEATHER, 1, 75 }, { SKINNING, 300, 300 } } }
		Price(w, LEATHER, Spread)
		w.Route.Solve(LEATHER)
		local p = Page(w, LEATHER, 420)
		local b = p.Button("Pick")
		T.ok(b, "(a Pick)")
		local x, y = p.Spot(b)
		local function Press()
			local target = how == "controller" and b or p.At(x, y)
			local name = p.Name(target)
			if target then
				if how == "controller" then p.Pad(target) else p.Mouse(target) end
			end
			p.Settle()
			return name
		end
		local seq = { Press(), Press() }
		SAY("DOUBLE", how, table.concat(seq, " > "))
		T.eq(seq[2], "Cancel", "the second press lands on Cancel")
		T.eq(p.n.spec, nil, "nothing picked")
		T.eq(p.Button("Confirm Pick"), nil, "and nothing asked")
		-- Now on purpose: Pick, then Confirm Pick, then more presses where Confirm Pick was.
		Press()
		local c = p.Button("Confirm Pick")
		T.ok(c, "(Confirm Pick)")
		local cx, cy = p.Spot(c)
		local more = {}
		for _ = 1, 5 do
			local target = how == "controller" and c or p.At(cx, cy)
			more[#more + 1] = p.Name(target)
			if target then
				if how == "controller" then p.Pad(target) else p.Mouse(target) end
			end
			p.Settle()
		end
		SAY("CONFIRM", how, table.concat(more, " > "), "|", table.concat(p.log, "; "))
		T.eq(p.n.spec, 1, "one specialization saved")
		T.eq(p.n.setting, nil, "no setting written")
	end)
end

-- 6. DOC ITSELF (every consumer's buttons: Camp, Disenchant, GatherPage, Pages, Shop, WindowMenu, Profit's Page): a
-- button without `pool` takes the same frames as before, whatever pooled ones are drawn; a press on a frame not drawn
-- this time does nothing; an off one is not enabled (so the game's press skips it).
T.case("Doc: buttons without a pool keep their frames; a frame not drawn does nothing", function()
	local w = RW.World{ line = LEATHER, skill = 1, max = 75 }
	local p = Page(w, LEATHER, 420)
	local d, hits = p.d, {}
	local function Spec(t) return { text = t, onClick = function() hits[#hits + 1] = t end } end
	d:Begin() d:Buttons({ Spec("A"), Spec("B"), Spec("C") }) d:Finish()
	local plain = { p.Button("A"), p.Button("B"), p.Button("C") }
	d:Begin() d:Buttons({ { text = "P", pool = "own", onClick = function() hits[#hits + 1] = "P" end }, Spec("A"), Spec("B"), Spec("C") })
	d:Finish()
	T.ok(p.Button("A") == plain[1] and p.Button("B") == plain[2] and p.Button("C") == plain[3], "the same frames, a pooled one before them")
	T.ok(p.Button("P") ~= plain[1], "the pooled one on a frame of its own")
	local own = p.Button("P")
	d:Begin() d:Buttons({ Spec("B") }) d:Finish()
	T.eq(p.Button("B"), plain[1], "(no pool: the first frame, as before)")
	hits = {}
	p.Pad(plain[2])                       -- (drawn before, not now: hidden, still enabled)
	p.Pad(own)
	T.eq(#hits, 0, "frames not drawn this time: nothing")
	p.Pad(p.Button("B"))
	T.eq(hits[1], "B", "the drawn one works")
	d:Begin() d:Buttons({ { text = "Off", off = true, onClick = function() hits[#hits + 1] = "Off" end } }) d:Finish()
	T.eq(p.Pad(p.Button("Off")), false, "an off button: not enabled, no press")
end)
return T.done()
