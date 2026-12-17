-- Routes research R1 (2026-12-16, REPORT B3/B5/B16/B17; owner answer 5 as refined that day): the route
-- plans nothing fish-related for a character without Fishing (no "Fish N in <zone>" rows, no fish to
-- catch, no "Buy or Fish", no "With Fishing: Or Craft"). A character WITH Fishing on the Cooking route
-- is asked on the route page "Gather all with Fishing?" (Yes / No): the answer is the Fishing Route,
-- saved per character; unanswered, no fish are planned to catch; it works in Buy and in Gather It
-- Yourself; the Route Switches' "Fishing Route" row (Cooking with Fishing only) changes it later.
-- A material is listed "To gather" only when the character can gather it. GetProfessions' nil holes
-- never hide a profession (Craft.lua, Disenchant.lua). Fish recipes fill a gap only after the rest.
-- Research tests moved in: test_rc_r1_cookgather "no Fishing skill", test_rc_r1_gapfill "all.gather".
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals C_TradeSkillUI GetTime
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, FISHING, ALCHEMY = 185, 356, 171
local LINE_OF = { herb = 182, ore = 186, skin = 393, fish = 356 }

-- A Cooking character: `fishing` the Fishing rank (nil: no Fishing), Gather It Yourself on or off.
local function Cook(o)
	local profs = { { COOKING, o.skill or 1, o.max or 300 } }
	if o.fishing then profs[#profs + 1] = { FISHING, o.fishing, 300 } end
	local w = RW.World{ line = COOKING, skill = o.skill or 1, max = o.max or 300, professions = profs, gatherData = true,
		side = o.side or "A", level = 30 }
	w.settings.routeGather = o.gather == true
	w.ns.Set = function(key, v) w.settings[key] = v w.Route.Forget("set") return true end
	w.PriceAll(10)
	w.Route.Forget("test")
	return w
end

-- The route page drawn on a recording doc.
local function Page(w, line)
	local ns = w.ns
	if not ns.RoutePage then
		PG.Doc(ns)
		ns.Calc.PriceInfo = function() return nil end
		ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
		PG.Load(ns, "RoutePage.lua")
	end
	w.Route.Solve(line or COOKING)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, line or COOKING)
	return d
end

-- Every step material the plan lists to gather, as "item(kind)".
local function ToGather(w, plan)
	local out = {}
	for _, st in ipairs(plan and plan.steps or {}) do
		for item, n in pairs(st.all and st.all.gather or {}) do
			if n > 0 then out[#out + 1] = item .. "(" .. tostring(w.RD.Gather(item)) .. ")" end
		end
	end
	table.sort(out)
	return out
end
local function Fishy(w, plan)
	local n = 0
	for _, s in ipairs(ToGather(w, plan)) do if s:find("(fish)", 1, true) then n = n + 1 end end
	return n
end

-- ---- no Fishing: nothing fish-related (B3) ----------------------------------------------------------

T.todo("[phase 2] no Fishing, Gather It Yourself: plan.fishing is false, no fish to catch", function()
	local w = Cook{ gather = true }
	local plan = w.Route.Solve(COOKING)
	T.ok(plan and plan.mode == "gather" and #plan.steps > 0, "a gather-mode Cooking route")
	T.eq(plan.fishing, false, "plan.fishing (it drives the 'Fish N in <zone>' rows)")
	T.eq(Fishy(w, plan), 0, "fish listed to catch: " .. table.concat(ToGather(w, plan), ","))
end)

T.todo("[phase 2] no Fishing: the page says nothing of fishing in either mode", function()
	for _, gather in ipairs({ false, true }) do
		local w = Cook{ gather = gather }
		local d = Page(w)
		for _, t in ipairs(d:Texts()) do
			local low = t:lower()
			T.ok(not (low:find("fish ", 1, true) or low:find("or fish", 1, true) or low:find("with fishing", 1, true)
				or low:find("fishing route", 1, true) or low:find("gather all with fishing", 1, true)),
				(gather and "gather" or "buy") .. " mode: '" .. t .. "'")
		end
	end
end)

-- ---- Fishing known: the question, its answer per character (owner answer 5) -------------------------

T.todo("[phase 2] Fishing known, Cooking: the page asks 'Gather all with Fishing?' (Yes / No); unanswered plans no catch", function()
	local w = Cook{ fishing = 75 }
	local d = Page(w)
	T.ok(d:Has("Gather all with Fishing?"), "the question on the route page")
	T.ok(d:Button("Yes") and d:Button("No"), "Yes and No buttons")
	local plan = w.Route.Get(COOKING)
	T.eq(plan.fishing, false, "unanswered: no fish planned to catch")
	T.eq(Fishy(w, plan), 0, "unanswered: nothing fished")
end)

T.todo("[phase 2] Yes: fish planned to catch, in Buy mode and in Gather It Yourself; the question goes", function()
	for _, gather in ipairs({ false, true }) do
		local w = Cook{ fishing = 300, gather = gather, skill = 1 }
		local d = Page(w)
		d:Click("Yes")
		local plan = w.Route.Solve(COOKING)
		T.eq(plan.fishing, true, (gather and "gather" or "buy") .. " mode: plan.fishing after Yes")
		T.ok(Fishy(w, plan) > 0, (gather and "gather" or "buy") .. " mode: fish to catch: " .. table.concat(ToGather(w, plan), ","))
		local d2 = Page(w)
		T.ok(not d2:Has("Gather all with Fishing?"), "answered: not asked again")
		local row = d2:Find("Fishing Route")
		T.ok(row and row.right == "On", "the Route Switches row says On")
		T.eq(w.char.fishRoute, true, "saved on the character")
	end
end)

T.todo("[phase 2] No: no fish to catch, the switch row Off; a press of the row turns it On", function()
	local w = Cook{ fishing = 300 }
	local d = Page(w)
	d:Click("No")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.fishing, false, "after No")
	local d2 = Page(w)
	T.ok(not d2:Has("Gather all with Fishing?"), "answered: not asked again")
	local row = d2:Find("Fishing Route")
	T.ok(row and row.right == "Off", "the switch row says Off")
	row.onClick()
	T.eq(w.char.fishRoute, true, "the row's press answers Yes")
	T.eq(w.Route.Solve(COOKING).fishing, true, "and fish are planned")
end)

T.todo("[phase 2] the Fishing Route row: only on Cooking, only with Fishing", function()
	local w = Cook{}
	T.ok(not Page(w):Find("Fishing Route"), "no Fishing: no row")
	local f = Cook{ fishing = 50 }
	T.ok(Page(f):Find("Fishing Route"), "Cooking with Fishing: the row")
	local a = RW.World{ line = ALCHEMY, skill = 1, max = 75, professions = { { ALCHEMY, 1, 75 }, { FISHING, 50, 150 } }, gatherData = true }
	a.ns.Set = function(key, v) a.settings[key] = v return true end
	a.PriceAll(10)
	local d = Page(a, ALCHEMY)
	T.ok(not d:Find("Fishing Route"), "Alchemy: no row")
	T.ok(not d:Has("Gather all with Fishing?"), "Alchemy: never asked")
end)

T.todo("[phase 2] migration: a saved routeFish from before is no answer (asked, nothing fished)", function()
	local w = Cook{ fishing = 100, gather = true }
	w.settings.routeFish = true   -- (5.6.1's profile setting, default on)
	local d = Page(w)
	T.ok(d:Has("Gather all with Fishing?"), "asked")
	T.eq(w.Route.Get(COOKING).fishing, false, "no fish planned until Yes")
end)

T.todo("[phase 2] answers are per character (keyed on the character's record)", function()
	local w = Cook{ fishing = 100 }
	Page(w):Click("Yes")
	T.eq(w.char.fishRoute, true, "this character: Yes")
	local alt = Cook{ fishing = 100 }
	T.ok(Page(alt):Has("Gather all with Fishing?"), "another character is still asked")
end)

-- ---- B5: "To gather" only what the character can gather -----------------------------------------------

T.todo("[phase 2] Alchemy without Herbalism, Gather It Yourself: no herb listed to gather", function()
	local w = RW.World{ line = ALCHEMY, skill = 1, max = 300, gatherData = true }
	w.settings.routeGather = true
	w.PriceAll(10)
	w.Route.Forget("test")
	local plan = w.Route.Solve(ALCHEMY)
	local bad = {}
	for _, s in ipairs(ToGather(w, plan)) do
		local kind = s:match("%((%a+)%)")
		if LINE_OF[kind] then bad[#bad + 1] = s end
	end
	T.eq(#bad, 0, "gather rows needing a skill the character lacks: " .. table.concat(bad, ","))
end)

-- ---- B17: fish recipes fill a gap only after the rest -------------------------------------------------

T.todo("[phase 2] the solve gets opts.lastResort: a recipe on fish is a last resort", function()
	local w = Cook{ gather = true }
	local seen
	local real = w.Solver.Plan
	w.Solver.Plan = function(guide, skill, learned, price, allow, prefer, held, opts)
		seen = opts
		return real(guide, skill, learned, price, allow, prefer, held, opts)
	end
	w.Route.Solve(COOKING)
	T.ok(seen and type(seen.lastResort) == "function", "opts.lastResort passed")
	local guide = w.RD.Build(COOKING)
	local fishR, plainR
	for id, r in pairs(guide.recipes) do
		local fish = false
		for _, pair in ipairs(r.reagents) do if w.RD.Gather(pair[1]) == "fish" then fish = true end end
		if fish then fishR = fishR or id elseif not plainR then plainR = id end
	end
	T.ok(seen.lastResort(fishR, guide.recipes[fishR]), "Slitherskin-style fish recipe: last resort")
	T.ok(not seen.lastResort(plainR, guide.recipes[plainR]), "a recipe without fish: not")
end)

-- ---- B16: GetProfessions' nil holes never hide a profession --------------------------------------------

T.todo("[phase 2] no ipairs over GetProfessions in any file (it stops at the first empty slot)", function()
	local files = {}
	local p = io.popen('dir /b "' .. ADDON_ROOT:gsub("/", "\\") .. '\\*.lua" 2>nul')
	if p then
		for name in p:lines() do files[#files + 1] = name end
		p:close()
	end
	T.ok(#files > 20, "the plugin's files listed (" .. #files .. ")")
	local bad = {}
	for _, name in ipairs(files) do
		local f = io.open(ADDON_ROOT .. "/" .. name, "rb")
		local src = f and f:read("*a") or ""
		if f then f:close() end
		if src:find("ipairs%s*%(%s*{%s*GetProfessions%s*%(%s*%)%s*}%s*%)") then bad[#bad + 1] = name end
	end
	T.eq(#bad, 0, "files walking GetProfessions with ipairs: " .. table.concat(bad, ", "))
end)

T.todo("[phase 2] Craft's live skill reads First Aid behind two empty primary slots", function()
	local w = RW.World{ line = 129, skill = 40, max = 75, professions = { { 129, 40, 75 } } }
	GetTime = GetTime or function() return 0 end
	w.ns.Changed = function() end
	assert(loadfile(ADDON_ROOT .. "/Craft.lua"))("DaylightRecipes", w.ns)
	T.eq((GetProfessions()), nil, "slot 1 empty")
	w.ns.state.line = nil
	T.ok(type(w.ns.Craft.LiveSkill) == "function", "Craft.LiveSkill exported")
	T.eq(w.ns.Craft.LiveSkill(129), 40, "First Aid 40 from slot 3")
end)

return T.done()
