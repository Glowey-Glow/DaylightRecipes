-- The skill-up chance at any skill point (Calc.ChanceAt / Calc.RouteThresholds, PLAN-FINAL §3.2,
-- C#1): sure below yellow, none from gray on, falling evenly between; the thresholds set right
-- once, at the skill you have, by the game's own color for a recipe you know, and never by the
-- color at any other point; points per craft from the game for a known recipe.
-- On the real Calc.lua (mocks_prices.lua).
-- luacheck: read globals T GAME ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local SPELL = 700
local RECIPES = { [SPELL] = { 197, { 50, 60, 70, 80 }, { 2589, 1 }, { 2575, 1 } }, [701] = { 197, { 50, 60, 60, 60 } } }

T.case("C#1: orange now, gray at +40: every point uses its own odds", function()
	local info = { [SPELL] = { learned = true, relativeDifficulty = 0, canSkillUp = true, numSkillUps = 1 } }
	local w = PW.World({ recipes = RECIPES, recipeInfo = info, state = { line = 197, skill = 40 } })
	local C = w.Calc
	T.eq((C.ChanceAt(SPELL, 40)), 1, "orange now: sure")
	T.eq((C.ChanceAt(SPELL, 59)), 1, "the last point before yellow: sure")
	T.eq((C.ChanceAt(SPELL, 60)), 1, "yellow's first point: sure")
	T.eq((C.ChanceAt(SPELL, 70)), 0.5, "green's first point: half")
	T.eq((C.ChanceAt(SPELL, 79)), 0.05, "the last point before gray")
	T.eq((C.ChanceAt(SPELL, 80)), 0, "gray: none")
	-- (The current color is orange, but a later point is never read as orange.)
	T.eq((C.Chance(SPELL, 40)), 1, "Calc.Chance, the recipe page's, agrees at the skill you have")
	-- Crafts from 60 to 80: the sum of 1/p over each point.
	local crafts = 0
	for s = 60, 79 do crafts = crafts + 1 / C.ChanceAt(SPELL, s) end
	T.ok(crafts > 20 and crafts < 80, "about " .. math.floor(crafts + 0.5) .. " crafts for 20 points")
end)

T.case("the data disagrees with the game's color: all four thresholds move once", function()
	local info = { [SPELL] = { learned = true, relativeDifficulty = 2, canSkillUp = true, numSkillUps = 2 } }
	local w = PW.World({ recipes = RECIPES, recipeInfo = info, state = { line = 197, skill = 65 } })
	local C = w.Calc
	-- The data says yellow at 65; the game says green: shifted down 5 (green from 65).
	local learn, yellow, green, grey, ups = C.RouteThresholds(SPELL)
	T.eq(table.concat({ learn, yellow, green, grey }, ","), "45,55,65,75", "moved by the smallest shift")
	T.eq(ups, 2, "two points a craft (the game's)")
	local p, points = C.ChanceAt(SPELL, 65)
	T.eq(p, 0.5, "half at 65")
	T.eq(points, 1, "a point on average")
	-- The game's color changes later at the same skill: what was set stays (once per skill).
	info[SPELL].relativeDifficulty = 1
	T.eq((C.ChanceAt(SPELL, 65)), 0.5, "the same skill: the same correction")
end)

T.case("a recipe not known: the data alone, one point a craft", function()
	local w = PW.World({ recipes = RECIPES, state = { line = 197, skill = 65 } })
	local _, yellow, _, _, ups = w.Calc.RouteThresholds(SPELL)
	T.eq(yellow, 60, "unmoved")
	T.eq(ups, 1, "one point")
	T.eq((w.Calc.ChanceAt(701, 59)), 1, "yellow and gray at one skill: sure before it")
	T.eq((w.Calc.ChanceAt(701, 60)), 0, "none from it")
	T.eq(w.Calc.ChanceAt(999, 10), nil, "no thresholds: nil")
end)

return T.done()
