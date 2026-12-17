-- The title bar's profession chips (3.0.2): the rule for which of them show (WindowState.ChipFit,
-- pure arithmetic), and that they are icons, not abbreviations.
-- luacheck: globals ADDON_ROOT NS
-- luacheck: read globals T
local ROOT
for _, root in ipairs({ rawget(_G, "ADDON_ROOT") or ".", ".", "../.." }) do
	local f = io.open(root .. "/WindowState.lua", "r")
	if f then
		f:close()
		ROOT = root
		break
	end
end
assert(ROOT, "WindowState.lua not found")
local ns = {}
assert(loadfile(ROOT .. "/WindowState.lua"))("DaylightRecipes", ns)
local State = ns.WinState

local GAP = 4
local function plus(n) return 14 + 6 * #("+" .. n) end
local function total(widths, list, left)
	local w = 0
	for i, index in ipairs(list) do w = w + widths[index] + (i > 1 and GAP or 0) end
	if left > 0 then w = w + (#list > 0 and GAP or 0) + plus(left) end
	return w
end
local function same(list, want) return table.concat(list, ",") == table.concat(want, ",") end

T.case("they all fit: all of them, in order, no +N", function()
	local widths = { 100, 26, 26, 38, 38, 38 }
	local list, left = State.ChipFit(widths, 1, 300, GAP, plus)
	T.ok(same(list, { 1, 2, 3, 4, 5, 6 }) and left == 0, "six chips in 300")
	list, left = State.ChipFit(widths, nil, 300, GAP, plus)
	T.ok(same(list, { 1, 2, 3, 4, 5, 6 }) and left == 0, "none open: the same")
	list, left = State.ChipFit({}, nil, 300, GAP, plus)
	T.ok(#list == 0 and left == 0, "no profession: no chip, no +N")
end)

T.case("too many: the last ones go behind +N, whole chips only, never wider than the room", function()
	-- Ten professions (a client with more of them), the first open.
	local widths = { 104, 38, 44, 38, 44, 32, 44, 38, 38, 44 }
	for room = 140, 520, 7 do
		local list, left = State.ChipFit(widths, 1, room, GAP, plus)
		T.eq(#list + left, 10, "every profession is shown or counted at " .. room)
		T.ok(total(widths, list, left) <= room, "what shows fits in " .. room)
		for i = 2, #list do T.ok(list[i] > list[i - 1], "in the bar's order at " .. room) end
		-- (One more would not have fitted.)
		if left > 0 then
			local more = {}
			for i = 1, #list + 1 do more[i] = i end
			T.ok(total(widths, more, left - 1) > room, "as many as fit at " .. room)
		end
	end
	local _, left = State.ChipFit(widths, 1, 330, GAP, plus)
	T.ok(left > 0 and left < 10, "at the window's real room some are behind +N: " .. left)
end)

T.case("the open one is never behind +N: it comes forward", function()
	local widths = { 38, 38, 44, 38, 44, 32, 44, 38, 38, 110 }
	for open = 1, 10 do
		for room = 60, 520, 11 do
			local list, left = State.ChipFit(widths, open, room, GAP, plus)
			local found = false
			for _, index in ipairs(list) do if index == open then found = true end end
			T.ok(found, ("chip %d open in %d: on show"):format(open, room))
			T.eq(#list + left, 10, "and all are accounted for")
			-- (Brought forward, it takes the last place on show; the others keep their order.)
			for i = 2, #list - 1 do T.ok(list[i] > list[i - 1], "the others in order") end
			if #list > 1 or left == 0 then T.ok(total(widths, list, left) <= room or #list == 1, "what shows fits") end
		end
	end
	-- German, "Lederverarbeitung" open with its skill, as the tenth of ten.
	local list, left = State.ChipFit(widths, 10, 330, GAP, plus)
	T.eq(list[#list], 10, "the open one last on show")
	T.ok(left > 0, "with the rest behind +N")
	-- A bar narrower than the open chip alone: it still shows, whole.
	list, left = State.ChipFit(widths, 10, 40, GAP, plus)
	T.ok(same(list, { 10 }) and left == 9, "the open one alone is the least there can be")
end)

-- ---- no abbreviations: icons -------------------------------------------------------------------
-- (Up to 4.2.0 each chip was a made-up abbreviation, "BS", "LW", "Pois"; now each is its
-- profession's icon, the open one with its skill, its name the tooltip's first line.)
local KEYS = { "Alch", "BS", "Ench", "Eng", "Herb", "LW", "Mine", "Skin", "Tail", "Cook", "FA", "Fish", "Pois", "Camp", "Gather" }
T.case("no made-up abbreviations: a chip is its profession's icon", function()
	local f = assert(io.open(ROOT .. "/WindowChips.lua", "rb"))
	local src = f:read("*a")
	f:close()
	for _, key in ipairs(KEYS) do
		T.ok(not src:find('L["' .. key .. '"]', 1, true), key .. " is no longer a chip's word")
	end
	T.ok(not src:find("ABBR", 1, true), "no abbreviation table")
	T.ok(src:find("c.icon:SetTexture(e.icon)", 1, true), "a chip shows its entry's icon")
	T.ok(src:find('c.skill:SetPoint("LEFT", c.icon, "RIGHT"', 1, true), "the open one its skill beside the icon")
end)
for _, loc in ipairs({ "deDE", "frFR", "esES", "ruRU", "koKR", "zhCN" }) do
	T.case(loc .. ": no abbreviation lines left", function()
		local f = assert(io.open(ROOT .. "/Locales/" .. loc .. ".lua", "rb"))
		local src = f:read("*a")
		f:close()
		for _, key in ipairs(KEYS) do
			-- ("Fish" is a word again since 2026-12-10: the gathering pages' Fish category, GatherPage.lua.
			-- "Gather" since 2026-12-16: a material's source word, Pages.SourceWord, routes redesign phase 7.)
			if key ~= "Fish" and key ~= "Gather" then T.ok(not src:find('\nL%["' .. key .. '"%] ='), key .. " is gone") end

		end
	end)
end

return T.done()
