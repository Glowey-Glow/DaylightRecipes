-- 06l: the off Switch says why it is off, and a fight that starts while a route is worked out is said on the page.
-- The real Doc, RoutePage, plan; prices the test's own (as test_route_switchpage.lua).
-- luacheck: read globals T NS ADDON_ROOT UIParent CreateFrame SAY
-- luacheck: globals InCombatLockdown GameTooltip
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING = 165, 393
local UPDATING, AFTER = "Updating the route...", "The route is worked out after the fight."

local tips, owner = {}, nil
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
	function p.Button(text)
		for _, pool in pairs(p.d.pools) do
			for _, b in ipairs(pool.list) do
				if rawget(b, "SetOff") and b:IsShown() and b.text:GetText() == text then return b end
			end
		end
	end
	function p.Says(text)
		for _, pool in pairs(p.d.pools) do
			for _, o in ipairs(pool.list) do
				if o:IsShown() then
					for _, fs in pairs({ o, rawget(o, "left"), rawget(o, "right"), rawget(o, "text") }) do
						if type(fs) == "table" and fs.kind == "FontString" and PG.Plain(fs:GetText()) == text then return true end
					end
				end
			end
		end
		return false
	end
	function p.Tip(b)
		tips, owner = {}, nil
		if (b:IsEnabled() or b:GetMotionScriptsWhileDisabled()) and b.scripts.OnEnter then b.scripts.OnEnter(b) end
		return owner == b and table.concat(tips, " | ") or nil
	end
	p.Draw()
	return p
end
local function Offered(line)
	local save
	for _, price in ipairs({ Spread, Moved(1) }) do
		local w = RW.World{ line = line, skill = 1, max = 75, professions = { { line, 1, 75 }, { SKINNING, 300, 300 } } }
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, line, price)
		local plan = w.Route.Solve(line)
		save = w.char
		if price ~= Spread then
			T.ok(plan.better and plan.better.saves > 0, "(a saving offered)")
			return w, Page(w, line), plan
		end
	end
end
local function Fight(fn)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local good, err = pcall(fn)
	InCombatLockdown = real
	if not good then error(err, 0) end
end

-- THE OFF SWITCH SAYS WHY (DDS-15 / follow-up: "the off Switch has no tooltip").
for _, fight in ipairs({ false, true }) do
	local said = fight and AFTER or UPDATING
	for _, how in ipairs({ "pressed", "a skill-up" }) do
		T.case("Switch off (" .. how .. (fight and ", in a fight" or "") .. "): its tooltip says the page's line", function()
			local w, p = Offered(LEATHER)
			T.eq(p.Tip(p.Button("Switch")), nil, "(control: on, no tooltip)")
			local function Off()
				if how == "pressed" then
					local b = p.Button("Switch")
					b.scripts.OnClick(b)
				else
					w.SetSkill(2, 75)
					p.Draw()
				end
				local b = p.Button("Switch")
				T.ok(b, "(there)")
				T.eq(b:IsEnabled(), false, "(off)")
				T.eq(p.Says(said), true, "(the page's line)")
				T.eq(p.Tip(b), "Switch | " .. said, "its tooltip: the button, then why")
			end
			if fight then Fight(Off) else Off() end
			if fight then w.Fire("PLAYER_REGEN_ENABLED") p.Draw() end
			w.Updates(100000)
			p.Draw()
			local b = p.Button("Switch")
			T.ok(not b or (b:IsEnabled() and p.Tip(b) == nil), "the new route: no off Switch, no tooltip left")
		end)
	end
end

-- A FIGHT STARTS WHILE THE ROUTE IS WORKED OUT (follow-up: "the line stays Updating the route...").
T.case("a fight starts mid-solve: the page is drawn again and says after the fight; the fight over: on its way, then the route", function()
	local w, p = Offered(LEATHER)
	local draws = 0
	w.ns.ChangedSoon = function() draws = draws + 1 p.Draw() end
	w.SetSkill(2, 75)
	p.Draw()
	T.eq(p.Says(UPDATING), true, "(working it out)")
	T.eq(w.Updating(), true, "(a solve runs)")
	Fight(function()
		w.Updates(5)
		T.eq(w.Updating(), false, "(the solve paused)")
		T.eq(draws, 1, "drawn again once")
		T.eq(p.Says(AFTER), true, "says after the fight")
		T.eq(p.Says(UPDATING), false, "not on its way")
		w.Updates(5)
		T.eq(draws, 1, "(no more draws in the fight)")
	end)
	w.Fire("PLAYER_REGEN_ENABLED")
	T.eq(draws, 2, "drawn again when it ends")
	T.eq(p.Says(UPDATING), true, "on its way again")
	w.Updates(100000)
	T.eq(p.Says(UPDATING) or p.Says(AFTER), false, "the route: neither")
end)
T.case("control: no fight, no extra draw while the route is worked out", function()
	local w, p = Offered(LEATHER)
	local draws = 0
	w.ns.ChangedSoon = function() draws = draws + 1 p.Draw() end
	w.SetSkill(2, 75)
	p.Draw()
	w.Updates(100000)
	T.eq(draws, 1, "one draw: the route's end")
	T.eq(p.Says(UPDATING), false, "(done)")
end)
return T.done()
