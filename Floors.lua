-- The profit floors, in one place: every profit line passes them (Calc.WorthIt, Calc.Floors), the
-- options offer their choices (Core.lua's Profit Floors group) and Core.lua's DEFAULTS take their
-- defaults from here, and Glowey's Recipes: Profit's pickers write them (API.SetFloor). A saved value
-- that isn't one of the choices reads as the default. Loaded before Core.lua and Calc.lua.
local _, ns = ...

ns.FLOORS = {
	{ key = "profitMargin", field = "margin", default = 0.20, choices = { 0.10, 0.20, 0.30, 0.50 } },
	{ key = "profitCraft", field = "craft", default = 2500, choices = { 500, 2500, 10000, 50000 } },
	{ key = "profitPlan", field = "plan", default = 20000, choices = { 10000, 20000, 50000, 100000 } },
	{ key = "profitDays", field = "days", default = 3, choices = { 2, 3, 5, 7 } },
}
