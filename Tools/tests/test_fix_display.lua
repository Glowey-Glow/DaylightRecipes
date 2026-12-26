-- Regressions for CLAUDE_TEAM/NEXT_FIXES.md, display 3 and 4, on the real Doc.lua: no amount is broken over two lines, in a page's
-- line (D:Line), in a row's left text and in its sub line, with the coins as letters and as pictures.
-- The game may end a line at any space, also inside an amount. Measured as test_layers.lua does: six units a letter, wrapped word by
-- word, a coin's picture none; and a coin may draw up to 2 past that (Modules/Cards.lua, COIN). It is no font's measure.
-- The Blizzard Layout's slots are test_window_smoke.lua's, the pinned list test_pinned.lua's (P2.8).
-- "FAULT": a one-line break the case catches; "(guard)": passes on 5.8.0 too.
-- luacheck: no global
function IsShiftKeyDown() return false end
function IsModifiedClick() return false end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
GameTooltip = NewObj("GameTooltip", "GameTooltip")
DaylightUI = { Style = { GetShell = function() return nil end }, GetModule = function() return nil end }

-- (coin: how much each coin's picture counts, none when left out.)
local function Width(text, coin)
	local coins
	text, coins = tostring(text or ""):gsub("|T.-|t", "")
	text = text:gsub("[\195-\244][\128-\191]*", function(c) return #c > 2 and "##" or "?" end)
	return 6 * #text + coins * (coin or 0)
end
local function Lines(text, room, coin)
	local out = {}
	for part in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
		local line
		for word in part:gmatch("[^ ]+") do
			local more = line and line .. " " .. word or word
			if line and room > 0 and Width(more, coin) > room then
				out[#out + 1] = line
				line = word
			else
				line = more
			end
		end
		out[#out + 1] = line or ""
	end
	return out
end
local function OnOneLine(text, room, amount, coin)
	for _, line in ipairs(Lines(text, room, coin)) do if line:find(amount, 1, true) then return true end end
	return false
end

local API = setmetatable({ Text = function(...)
	local fs = NS.API.Text(...)
	rawset(fs, "GetUnboundedStringWidth", function(self) return Width(self.textValue) end)
	rawset(fs, "GetStringHeight", function(self) return 14 * #Lines(self.textValue, self.w) end)
	return fs
end }, { __index = NS.API })
local ns = { ok = true, L = NS.L, Plural = NS.Plural, API = API, Calc = NS.Calc, Pad = { Into = function() end }, InsertLink = function() end }
assert(loadfile(ADDON_ROOT .. "/Doc.lua"))("DaylightRecipes", ns)

-- draw(width, fn): a page that wide with what fn(d) puts on it, and what fn answers.
local function Page()
	local d = ns.Doc.New(NewObj("Frame"))
	return function(width, fn)
		d.scroll:SetWidth(width)
		d:Begin()
		local got = fn(d)
		d:Finish()
		return got
	end
end
-- Where a text can stand: a function that draws it on a page and answers its font string.
local PLACES = {
	{ "a page's line", function(d, text) return d:Line(text, "small") end },
	{ "an indented line", function(d, text) return d:Line(text, "body", nil, 24) end },
	{ "a row's left text", function(d, text) return d:Row({ left = text }).left end },
	{ "a row's left text beside a right one", function(d, text) return d:Row({ icon = "icon", left = text, right = "Show More" }).left end },
	{ "a row's sub line", function(d, text) return d:Row({ icon = "icon", left = "A Row", right = "1c", sub = text }).sub end },
	-- (Each text with an amount here is wider than half the row, at every width.)
	{ "a row's right text", function(d, text) return d:Row({ icon = "icon", left = "A Row", right = text }).right end },
}

local AMOUNT, OTHER = "12g 34s 56c", "65g 43s 21c"
local GAME_COINS = ("12%s 34%s 56%s"):gsub("%%s", "|TInterface\\MoneyFrame\\UI-Coin:0:0:2:0|t")
local EN = "Profit If All Sell (Estimate) · Total Crafting Estimate"
local ES = "Beneficio si todo se vende (estimado) · Coste total de creación (estimado)"
local FR = "Bénéfice si tout se vend (estimation) · Coût total de fabrication (estimation)"

-- FAULT: `fs:SetText(text)` in D:Line, or `r.left:SetText(o.left or "")` in D:Row.
for _, place in ipairs(PLACES) do
	T.case("3 " .. place[1] .. " at every width from 260 to 760: every amount whole, nothing but line breaks changed", function()
		local draw = Page()
		for _, c in ipairs({ { "English", EN .. " " .. AMOUNT, { AMOUNT } }, { "Spanish", ES .. " " .. AMOUNT, { AMOUNT } },
			{ "French", FR .. " " .. AMOUNT, { AMOUNT } }, { "coins", EN .. " " .. GAME_COINS, { GAME_COINS } },
			{ "two amounts", "Total Vendor Price: " .. AMOUNT .. " · Total AH Estimate: " .. OTHER, { AMOUNT, OTHER } } }) do
			local what, text, amounts = c[1], c[2], c[3]
			local split, broken, changed = 0, {}, {}
			for width = 260, 760, 3 do
				local fs = draw(width, function(d) return place[2](d, text) end)
				local said = fs:GetText()
				T.ok(fs.w >= 72, "(its room is known: " .. tostring(fs.w) .. ")")
				local given, whole = true, true
				for _, amount in ipairs(amounts) do
					given = given and OnOneLine(text, fs.w, amount)
					whole = whole and OnOneLine(said, fs.w, amount)
				end
				if not given then split = split + 1 end
				if not whole then broken[#broken + 1] = width end
				if said:gsub("\n", " ") ~= text then changed[#changed + 1] = width end
			end
			T.ok(split > 0, what .. ": (as given it would break at some widths)")
			T.eq(table.concat(broken, " "), "", what .. ": page widths with an amount broken")
			T.eq(table.concat(changed, " "), "", what .. ": page widths with another text")
		end
	end)
end

-- FAULT: `r.rightText = o.right`: whole as drawn, and broken again once the mouse has left the row (RowFace).
T.case("3 a row's right text, its hover word shown and gone, at every width from 260 to 760: the amount whole, in a row as tall", function()
	local draw = Page()
	local text = EN .. " " .. AMOUNT
	local split, broken, low = 0, {}, {}
	for width = 260, 760, 3 do
		local r = draw(width, function(d) return d:Row({ icon = "icon", left = "A Row", right = text, hover = { text = "Left Click" } }) end)
		local fs = r.right
		local room = fs.w
		T.ok(room >= 72, "(its room is known: " .. tostring(room) .. ")")
		r:GetScript("OnEnter")(r)
		T.eq(fs:GetText(), "Left Click", "(the hover word)")
		r:GetScript("OnLeave")(r)
		local said = fs:GetText()
		T.eq(fs.w, room, "its room is back")
		T.eq((said:gsub("\n", " ")), text, "and its words")
		if not OnOneLine(text, room, AMOUNT) then split = split + 1 end
		if not OnOneLine(said, room, AMOUNT) then broken[#broken + 1] = width end
		if r.h < 14 * #Lines(said, room) then low[#low + 1] = width end
	end
	T.ok(split > 0, "(as given it would break at some widths)")
	T.eq(table.concat(broken, " "), "", "page widths with the amount broken")
	T.eq(table.concat(low, " "), "", "page widths with the row lower than its text")
end)

T.case("3 (guard) a text without an amount is on the screen as given, and no text is no error", function()
	local draw = Page()
	for _, place in ipairs(PLACES) do
		for _, text in ipairs({ EN, ES, "In Bank 3 · In Mail 40 · Buy From Vendor 12 · Buy On AH 25", "One line.\nAnother.", "" }) do
			for width = 260, 760, 50 do
				T.eq(draw(width, function(d) return place[2](d, text) end):GetText(), text, place[1] .. ", " .. width .. " wide")
			end
		end
	end
	T.eq(draw(400, function(d) return d:Line(nil) end):GetText(), nil, "a line without a text")
	T.eq(draw(400, function(d) return d:Row({}).left end):GetText(), "", "a row without a left text")
	T.noErrors("no text")
end)

-- ---- 4: the coins' pictures ------------------------------------------------------------------------------------
-- (The sub line has the page's width less 50. Text and amount are 65 letters: 390 without the coins, 396 with 2 for each.)
-- FAULT: Fits without the coins: a line that only just fits is left to the game, which may end it inside the amount.
T.case("4 a sub line with coins, only just as wide as its room: the break before the amount until the coins fit too", function()
	local draw = Page()
	local text = EN .. " " .. GAME_COINS
	for _, c in ipairs({ { 440, true }, { 445, true }, { 446, false }, { 500, false } }) do
		local fs = draw(c[1], function(d) return PLACES[5][2](d, text) end)
		T.eq(fs.w, c[1] - 50, "(its room)")
		T.eq(fs:GetText(), c[2] and EN .. "\n" .. GAME_COINS or text, c[1] .. " wide")
	end
	-- (In letters nothing is added: 68 of them, 408.)
	T.eq(draw(458, function(d) return PLACES[5][2](d, EN .. " " .. AMOUNT) end):GetText(), EN .. " " .. AMOUNT, "letters, an exact fit: as given")
end)

-- FAULT: `every` for Chinese and Korean alone: the lines before the amount are left to the game, and where it ends one a word early
-- the amount moves, and breaks.
T.case("4 with coins the amount is whole whether their pictures count or not, in every room", function()
	local draw = Page()
	for _, place in ipairs(PLACES) do
		for what, words in pairs({ English = EN, Spanish = ES, French = FR }) do
			local text, bad = words .. " " .. GAME_COINS, {}
			for width = 260, 760 do
				local fs = draw(width, function(d) return place[2](d, text) end)
				local said = fs:GetText()
				if not (OnOneLine(said, fs.w, GAME_COINS) and OnOneLine(said, fs.w, GAME_COINS, 2)) then bad[#bad + 1] = width end
			end
			T.eq(table.concat(bad, " "), "", place[1] .. ", " .. what .. ": page widths with the amount broken")
		end
	end
end)

return T.done()
