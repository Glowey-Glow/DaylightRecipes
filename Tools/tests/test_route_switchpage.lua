-- The Route page's Switch button, pressed on the frames Doc.lua really hands out: a pressed or withheld Switch keeps
-- its frame, off, so presses in a row never reach a specialization's Pick; and what the page and its off buttons say
-- while a route is on its way. The real Doc, RoutePage, plan and queue; prices are the test's own.
-- luacheck: read globals T NS ADDON_ROOT UIParent CreateFrame SAY
-- luacheck: globals InCombatLockdown GameTooltip geterrorhandler
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SMITH, SKINNING, MINING = 165, 164, 393, 186
local UPDATING, AFTER = "Updating the route...", "The route is worked out after the fight."
local say = rawget(_G, "SAY") or function() end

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
-- The page, drawn and pressed as in the game: a press on a frame that is hidden or off does nothing.
local function Page(w, line)
	local ns = w.ns
	ns.API, ns.Items, ns.me = ns.API or NS.API, ns.Items or NS.Items, ns.me or NS.me
	PG.Load(ns, "SecureOver.lua")
	PG.Load(ns, "Doc.lua")
	ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(ns, "RoutePage.lua")
	local p = { d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { pad = 14, width = 420 }), picks = 0, switches = 0 }
	local set, switch = w.Route.SetSpec, w.Route.Switch
	w.Route.SetSpec = function(...) p.picks = p.picks + 1 return set(...) end
	w.Route.Switch = function(...) p.switches = p.switches + 1 return switch(...) end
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
	function p.Press(b)
		if b:IsShown() and b:IsEnabled() then b.scripts.OnClick(b) return true end
		return false
	end
	function p.Says(text)
		for _, pool in pairs(p.d.pools) do
			for _, o in ipairs(pool.list) do
				if o:IsShown() then
					for _, fs in pairs({ o, rawget(o, "left") , rawget(o, "right"), rawget(o, "text") }) do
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
-- A route from 1, buying, saved at one set of prices and kept at another, with a cheaper one offered.
local function Offered(line)
	local save
	for _, price in ipairs({ Spread, Moved(1) }) do
		local w = RW.World{ line = line, skill = 1, max = 75, professions = { { line, 1, 75 }, { line == SMITH and MINING or SKINNING, 300, 300 } } }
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
-- Switch there, off, with nothing it would do or say of a saving.
local function Withheld(p, what)
	local b = p.Button("Switch")
	T.ok(b, what .. ": Switch keeps its place")
	T.eq(b and b:IsEnabled(), false, what .. ": off")
	T.eq(p.Says("Cheaper Route Saves (Estimate)"), false, what .. ": no saving said")
	local was = p.switches
	if b then b.scripts.OnClick(b) end       -- (its click, were it ever to come)
	T.eq(p.switches, was, what .. ": a press does nothing")
	return b
end
local NAMES = { [LEATHER] = "Leatherworking", [SMITH] = "Blacksmithing" }

for _, line in ipairs({ LEATHER, SMITH }) do
	for _, fight in ipairs({ false, true }) do
		T.case(NAMES[line] .. (fight and ", in a fight" or "") .. ": three quick presses on Switch never pick", function()
			local w, p = Offered(line)
			local b = p.Button("Switch")
			T.ok(p.Button("Pick"), "(a specialization to pick below it)")
			local at, words = b.points[1][5], {}
			local function Presses()
				for n = 1, 3 do
					words[n] = b.text:GetText() .. (b:IsEnabled() and "" or " off")
					p.Press(b)
				end
				T.eq(Withheld(p, "pressed"), b, "the same frame")
				say("PRESSES", NAMES[line], fight and "fight" or "quiet", table.concat(words, " > "), "y", at, "then", b.points[1][5])
			end
			if fight then Fight(Presses) else Presses() end
			T.eq(p.switches, 1, "one Switch")
			T.eq(p.picks, 0, "no specialization picked")
			T.eq(p.Button("Confirm Pick"), nil, "nor asked")
			if fight then w.Fire("PLAYER_REGEN_ENABLED") p.Draw() end
			w.Updates(100000)
			p.Draw()
			local plan = w.Route.Get(line)
			T.eq(plan.stale or plan.held or plan.switched, nil, "(the new route)")
			local now = p.Button("Switch")
			T.eq(now ~= nil, plan.better ~= nil, "Switch only with an offer of the new route")
			T.ok(not now or now:IsEnabled(), "and on")
		end)
	end
	T.case(NAMES[line] .. ": an offer withheld by a skill-up, presses on its frame, and the offer back", function()
		local w, p = Offered(line)
		local b = p.Button("Switch")
		w.SetSkill(2, 75)
		p.Draw()
		for _ = 1, 3 do p.Press(b) end
		T.eq(Withheld(p, "stale"), b, "the same frame")
		T.eq(p.switches + p.picks, 0, "nothing switched or picked")
		w.Updates(100000)
		p.Draw()
		local plan = w.Route.Get(line)
		T.eq(plan.held, nil, "nothing withheld on a new route")
		T.ok(plan.better, "(an offer again)")
		T.eq(p.Says("Cheaper Route Saves (Estimate)"), true, "said")
		T.eq(p.Button("Switch"):IsEnabled(), true, "Switch on")
		p.Press(p.Button("Switch"))
		T.eq(p.switches, 1, "and it works")
	end)
end

T.case("no offer before: no Switch while stale", function()
	local w = RW.World{ line = LEATHER, skill = 1, max = 75, professions = { { LEATHER, 1, 75 }, { SKINNING, 300, 300 } } }
	Price(w, LEATHER, Spread)
	T.eq(w.Route.Solve(LEATHER).better, nil, "(none)")
	local p = Page(w, LEATHER)
	w.SetSkill(2, 75)
	p.Draw()
	T.eq(w.Route.Get(LEATHER, true).stale, true, "(stale)")
	T.eq(p.Button("Switch"), nil, "none")
end)
T.case("a skill-up and a bag read at once, the saving gone with the bags: Switch keeps its place", function()
	local w, p, plan = Offered(LEATHER)
	plan.others.alt = nil                       -- (as the bags would leave it: nothing cheaper)
	w.ns.Store.version = w.ns.Store.version + 1
	w.SetSkill(2, 75)
	p.Draw()
	Withheld(p, "both")
	w.ns.Store.version = w.ns.Store.version + 1
	p.Draw()
	Withheld(p, "the bags read again")
end)
T.case("the plan fits again without a solve: the saving back, then gone with the bags like any other", function()
	local w, p, plan = Offered(LEATHER)
	local item = next(w.RD.Build(LEATHER).prep)
	local saves = plan.better.saves
	w.held[item] = 1
	w.ns.Store.version = w.ns.Store.version + 1
	Fight(function() p.Draw() Withheld(p, "a part in the bags") end)
	w.held[item] = nil
	w.ns.Store.version = w.ns.Store.version + 1
	Fight(function() p.Draw() end)
	T.eq(plan.better.saves, saves, "the same amount")
	T.eq(p.Button("Switch"):IsEnabled(), true, "Switch on")
	T.eq(plan.held, nil, "nothing withheld")
	plan.others.alt = nil                       -- (nothing cheaper any more, read with the bags on a plan that fits)
	w.ns.Store.version = w.ns.Store.version + 1
	p.Draw()
	T.eq(plan.stale, nil, "(it fits)")
	T.eq(p.Button("Switch"), nil, "no Switch left over")
end)
for _, how in ipairs({ "Switch pressed", "a skill-up" }) do
	T.case(how .. ", and the solves fail: no Switch left off for good", function()
		local w, p = Offered(LEATHER)
		if how == "a skill-up" then w.SetSkill(2, 75) p.Draw() else p.Press(p.Button("Switch")) end
		Withheld(p, "waiting")
		local real, handler = w.Solver.Plan, geterrorhandler
		w.Solver.Plan = function() error("no solve", 0) end
		geterrorhandler = function() return function() end end
		for _ = 1, 4 do
			w.Updates(100000)
			p.Draw()
		end
		geterrorhandler, w.Solver.Plan = handler, real
		local plan, why = w.Route.Get(LEATHER)
		T.eq(why, "failed", "(left alone)")
		T.eq(plan.held or plan.switched or plan.stale, nil, "nothing on its way")
		T.eq(p.Button("Switch"), nil, "no Switch")
		T.eq(p.Button("Queue This Step"):IsEnabled(), true, "the queue buttons on")
		w.Route.Get(LEATHER, true)                  -- (a tooltip reads it)
		w.SetSkill(3, 75)                           -- (tried again)
		p.Draw()
		T.eq(p.Button("Switch"), nil, "none for an offer long gone")
		w.Updates(100000)
		p.Draw()
		T.eq(p.Button("Switch") ~= nil, w.Route.Get(LEATHER).better ~= nil, "as the new route has it")
	end)
end

-- WHAT IT SAYS
for _, fight in ipairs({ false, true }) do
	local line, other = fight and AFTER or UPDATING, fight and UPDATING or AFTER
	T.case("Switch pressed" .. (fight and " in a fight" or "") .. ": the off queue buttons say the page's line", function()
		local w, p = Offered(LEATHER)
		for _, text in ipairs({ "Queue This Step", "Queue to Skill 75" }) do T.eq(p.Tip(p.Button(text)), nil, "(no tooltip while on)") end
		local function Pending()
			p.Press(p.Button("Switch"))
			T.eq(p.Says(line), true, "the page's line")
			T.eq(p.Says(other), false, "not the other")
			for _, text in ipairs({ "Queue This Step", "Queue to Skill 75" }) do
				local b = p.Button(text)
				T.eq(b:IsEnabled(), false, text .. " off")
				T.eq(p.Tip(b), text .. " | " .. line, text .. " says why")
				T.eq(p.Press(b), false, "a press does nothing")
			end
			T.eq(#w.Queue.List(), 0, "nothing queued")
		end
		if fight then
			Fight(Pending)
			w.Fire("PLAYER_REGEN_ENABLED")
			p.Draw()
			T.eq(p.Says(UPDATING), true, "the fight over: on its way")
			T.eq(p.Tip(p.Button("Queue This Step")), "Queue This Step | " .. UPDATING, "its tooltip too")
		else
			Pending()
		end
		w.Updates(100000)
		p.Draw()
		T.eq(p.Says(UPDATING) or p.Says(AFTER), false, "the new route: neither")
		for _, text in ipairs({ "Queue This Step", "Queue to Skill 75" }) do
			T.eq(p.Button(text):IsEnabled(), true, text .. " on")
			T.eq(p.Tip(p.Button(text)), nil, "no tooltip")
		end
		p.Press(p.Button("Queue This Step"))
		T.ok(#w.Queue.List() > 0, "and it queues")
	end)
	T.case("a skill-up" .. (fight and " in a fight" or "") .. ": the page's line; the queue buttons stay on, with no tooltip", function()
		local w, p = Offered(LEATHER)
		w.SetSkill(2, 75)
		local function Stale()
			p.Draw()
			T.eq(p.Says(line), true, "the page's line")
			T.eq(p.Says(other), false, "not the other")
			local b = p.Button("Queue This Step")
			T.eq(b:IsEnabled(), true, "on")
			T.eq(p.Tip(b), nil, "no tooltip")
		end
		if fight then Fight(Stale) else Stale() end
	end)
end
T.case("the step card alone: the same line and tooltip", function()
	local w, p = Offered(LEATHER)
	p.Press(p.Button("Switch"))
	Fight(function()
		p.d:Begin()
		T.ok(w.ns.RoutePage.Card(p.d, LEATHER, {}), "(drawn)")
		p.d:Finish()
		T.eq(p.Says(AFTER), true, "the line")
		T.eq(p.Tip(p.Button("Queue This Step")), "Queue This Step | " .. AFTER, "the tooltip")
	end)
end)
return T.done()
