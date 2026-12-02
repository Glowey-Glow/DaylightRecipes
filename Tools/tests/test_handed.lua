-- What ns.ProfLost.Handed answers for each switch and profession, the first-load window's
-- suggestions, Apply and Put Everything Back. Professionally Lost's own tables are never written to.
-- (The jobs that handed parts of the Leveling Guide over, plGuide, plShop, plTrainer and plTips,
-- went with it: an old profile that still holds them hands nothing over.)
-- luacheck: globals GAME PRINTS ERRORS DaylightUI ProfLost ProfLostCharDB ProfLostDB ProfLost_Open ProfLost_Panel DaylightRecipesDB NS
-- luacheck: read globals T Fire NewObj InstallProfLost
local ns = NS
local PL = ns.ProfLost

-- Absent: nothing is handed off, whatever the switches say.
GAME.settings.plStep = true
T.eq(PL.Loaded(), false, "not loaded")
T.eq(PL.Handed("step", 197), false, "its step is not lit without Professionally Lost")
T.eq(PL.Handed("step"), false, "any profession: not without it")

-- Loaded, with its eight crafting guides (no smelting 186, no Poisons 40).
InstallProfLost({ step = { [197] = 3852 } })
T.snapshot()
T.eq(PL.Loaded(), true, "loaded")
T.eq(PL.Covers(197), true, "it covers Tailoring")
T.eq(PL.Covers(186), false, "it has no guide for smelting")
T.eq(PL.Covers(40), false, "nor for Poisons")
T.eq(PL.Covers(nil), false, "no profession: not covered")

-- Light Up Its Step: on its own now (it followed the Leveling Guide's hand-off before).
GAME.settings.plStep = false
T.eq(PL.Handed("step", 197), false, "off by default")
GAME.settings.plStep = true
T.eq(PL.Handed("step", 197), true, "on: lit for a profession it covers")
T.eq(PL.Handed("step"), true, "and for some profession")
T.eq(PL.Handed("step", 186), false, "not for smelting, which it has no guide for")
-- The old switches of the Leveling Guide's parts, still in an old profile: nothing.
for _, old in ipairs({ "plGuide", "plShop", "plTrainer", "plTips", "plPrices" }) do GAME.settings[old] = true end
for _, key in ipairs({ "guide", "buy", "trainer", "tooltip", "prices", "nonsense" }) do
	T.eq(PL.Handed(key, 197), false, key .. " is no job any more")
end
T.eq(PL.PlanQuiet, nil, "no plan to quiet")
T.eq(PL.RestPlan, nil, "nor to rest")

-- Its step.
T.eq(PL.NextStepSpell(197), 3852, "the recipe its guide is on")
T.eq(PL.NextStepSpell(171), nil, "no saved step: nil")

-- The first-load window's suggestions: both on, with or without a controller.
local s = PL.Suggested()
T.eq(s.gather, true, "gathering is suggested on")
T.eq(s.step, true, "and its step")
T.eq(s.guide, nil, "no Leveling Guide row")

-- Gathering loot and Farm In: ours step aside only while its own creature (unitTooltip) or item
-- (itemTooltip) tooltip is on, read from its saved ProfLostDB, else its Daylight UI module.
GAME.settings.plGather = true
local savedDB = rawget(_G, "ProfLostDB")
ProfLostDB = nil
T.eq(PL.Handed("gather", "unit"), true, "its switches unknown: on, its default")
ProfLostDB = { unitTooltip = false, itemTooltip = true }
T.eq(PL.Handed("gather", "unit"), false, "its creature tooltip off: our loot lines")
T.eq(PL.Handed("gather", "item"), true, "its item tooltip on: its Farm in line")
T.eq(PL.Handed("gather", "node"), true, "its 1.9 node lines follow its item tooltip: on")
local worldTips = ProfLost.WorldTips
ProfLost.WorldTips = nil
T.eq(PL.Handed("gather", "node"), false, "before its 1.9 (no WorldTips): herbs, veins and pools are ours")
ProfLost.WorldTips = worldTips
ProfLostDB = { unitTooltip = true, itemTooltip = false }
T.eq(PL.Handed("gather", "node"), false, "its item tooltip off: no node lines of its, ours")
ProfLostDB = { unitTooltip = false, itemTooltip = true }
T.eq(PL.Handed("gather", "shrub"), false, "anything else is ours")
GAME.settings.plGather = false
T.eq(PL.Handed("gather", "item"), false, "our switch off: ours, doubled or not")
ProfLostDB = savedDB
T.untouched("the gathering hand-off")
-- The window itself: Apply sets our two settings through Daylight UI and nothing else.
local writes = {}
DaylightUI = { Set = function(_, scope, key, value)
	writes[#writes + 1] = scope .. "." .. key
	GAME.settings[key] = value
end }
local changes = {}
PL.OnChange(function(what) changes[#changes + 1] = what end)
GAME.settings.plStep, GAME.settings.plGather = false, false
T.eq(PL.Asked(), false, "not answered yet")
GAME.pad = true
T.ok(PL.ShowDialog(), "the window opens")
local dialog = _G.DaylightRecipesProfLost
T.ok(dialog:IsShown(), "and shows")
-- (3.0.2: a box that asks a question is solid, whatever the window opacity.)
T.ok(type(rawget(dialog, "skinExtra")) == "table" and dialog.skinExtra.solid == true, "as a solid box")
T.eq(dialog.rows.gather.switch.on, true, "controller too: gathering starts on")
T.eq(dialog.rows.step.switch.on, true, "and its step")
T.eq(dialog.rows.step.switch:IsEnabled(), true, "nothing is dimmed")
for _, key in ipairs({ "guide", "buy", "trainer", "tooltip", "prices" }) do T.eq(dialog.rows[key], nil, "no " .. key .. " row") end
local rowKeys = {}
for key in pairs(dialog.rows) do rowKeys[#rowKeys + 1] = key end
table.sort(rowKeys)
T.eq(table.concat(rowKeys, ","), "gather,step", "two rows: Gathering Loot and Farm In, and Light Up Its Step")
for _, key in ipairs(rowKeys) do T.ok(dialog.rows[key]:IsShown(), key .. "'s row shows") end
T.eq(GAME.settings.plStep, false, "nothing is switched before Apply")
dialog.later:Click()
T.eq(PL.Asked(), false, "Ask Me Later leaves it unanswered")
T.eq(#writes, 0, "and sets nothing")
GAME.pad = false
PL.ShowDialog()
dialog.rows.step.switch:Click()
T.eq(dialog.rows.step.switch.on, false, "a switch flips")
dialog.apply:Click()
T.eq(PL.Asked(), true, "Apply answers it")
T.eq(#writes, 2, "two settings are set")
for _, w in ipairs(writes) do T.ok(w:match("^DaylightRecipes%.pl"), "only our own settings are written (" .. w .. ")") end
T.eq(GAME.settings.plStep, false, "its step as picked")
T.eq(GAME.settings.plGather, true, "gathering as picked")
T.eq(#changes, 1, "everyone is told once, not twice")
T.eq(changes[1], "settings", "that the switches changed")

-- Put Everything Back.
GAME.settings.plStep, GAME.settings.plGather = true, true
PL.PutBack()
T.eq(GAME.settings.plStep, false, "its step is off after Put Everything Back")
T.eq(GAME.settings.plGather, false, "and gathering")
T.eq(PL.Handed("step", 197), false, "ours again")
T.untouched("the whole test")

return T.done()
