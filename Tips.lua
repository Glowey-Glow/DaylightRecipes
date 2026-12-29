-- Help outside the pane:
--   * Item tooltips (DaylightUI 1.7 and later): which professions use a material and in how many
--     recipes, and for a recipe item who on your account already knows it. Read from tables made once, so a tooltip filling
--     several times a second costs a few lookups.
--   * Trainer reminders: a chat line when a skill-up lets you learn new recipes at a trainer, and
--     when a profession reaches its cap and needs the next rank.
--   * Item tooltips: how many of an item the crafting routes still need (have / need, from the routes
--     already worked out: Route.Needs(true), never a solve), and for an ore, the bars those routes
--     need smelted from it (Mining's recipes in ns.Recipes); for a bar, the ore still to mine for it.
--   * The recipe of the current route step gets a small mark in DaylightUI's profession list.
local _, ns = ...
if not ns.ok then return end
local L, Plural = ns.L, ns.Plural

local API, me = ns.API, ns.me
local Tips = {}
ns.Tips = Tips

local NAMES = { [164] = L["Blacksmithing"], [165] = L["Leatherworking"], [171] = L["Alchemy"], [185] = L["Cooking"],
	[186] = L["Mining"], [197] = L["Tailoring"], [202] = L["Engineering"], [333] = L["Enchanting"], [129] = L["First Aid"],
	[40] = L["Poisons"], [182] = L["Herbalism"], [393] = L["Skinning"], [356] = L["Fishing"] }

-- A profession's name in the client's language: the name of its own spell (the one learning it
-- gives you; every rank shares the name), else the game's name for the skill line, else the English
-- one above. Kept once found: it never changes in a session.
local LINE_SPELL = { [164] = 2018, [165] = 2108, [171] = 2259, [185] = 2550, [186] = 2575, [197] = 3908,
	[202] = 4036, [333] = 7411, [129] = 3273, [40] = 2842, [182] = 2366, [393] = 8613, [356] = 7620 }
local lineNames = {}
local function Usable(name) return type(name) == "string" and name ~= "" and name or nil end
local function LineName(line)
	if not line then return nil end
	local name = lineNames[line]
	if name then return name end
	local spell = LINE_SPELL[line]
	if spell and C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, spell)
		name = ok and Usable(n) or nil
	end
	name = name or Usable(ns.Ask("GetTradeSkillDisplayName", line))
	if not name then
		local info = ns.Ask("GetProfessionInfoBySkillLineID", line)
		name = type(info) == "table" and Usable(info.professionName) or nil
	end
	if name then
		lineNames[line] = name
		return name
	end
	return NAMES[line]
end
function Tips.LineName(line) return LineName(line) or L["Profession"] end

-- A profession's icon by its skill line, known or not (an alt's): its spell's, else the game's
-- for the line. Nil when neither answers.
function Tips.LineIcon(line)
	if not line then return nil end
	local spell = LINE_SPELL[line]
	if spell and C_Spell and C_Spell.GetSpellTexture then
		local ok, icon = pcall(C_Spell.GetSpellTexture, spell)
		if ok and icon then return icon end
	end
	return ns.Ask("GetTradeSkillTexture", line)
end

-- ---------------------------------------------------------------------------------------------
-- Indexes, made once
-- ---------------------------------------------------------------------------------------------

local usedBy      -- itemID -> { [line] = recipe count }
local teaches     -- recipe item -> spell
local function Index()
	if usedBy then return end
	usedBy, teaches = {}, {}
	for spell, data in pairs(ns.Recipes or {}) do
		local mats, line = data[3], data[1]
		local seen = {}
		for i = 1, #(mats or {}), 2 do
			local item = mats[i]
			if not seen[item] then
				seen[item] = true
				local t = usedBy[item] or {}
				usedBy[item] = t
				t[line] = (t[line] or 0) + 1
			end
		end
		if data[5] then teaches[data[5]] = spell end
	end
end

-- The recipe (spell) a recipe item teaches, or nil.
function Tips.Teaches(itemID)
	Index()
	return teaches[itemID]
end

-- The professions this character has learned (skill line -> true), from the game, kept until its
-- skills change. The tooltip only speaks of these: a profession you don't have is no news to you.
-- (Poisons are a rogue's class skill, not in the professions list.)
local learned
local function Learned()
	if ns.Sim and ns.Sim.In() then return ns.Sim.Lines() end   -- (a tour's sample)
	if learned then return learned end
	learned = {}
	if GetProfessions and GetProfessionInfo then
		local list = { GetProfessions() }
		for i = 1, 7 do
			local index = list[i]
			if index then
				local ok, _, _, _, _, _, _, line = pcall(GetProfessionInfo, index)
				if ok and type(line) == "number" then learned[line] = true end
			end
		end
	end
	local _, class = UnitClass("player")
	if class == "ROGUE" then learned[40] = true end
	return learned
end

local usedText = {}      -- itemID -> its "Used in" text (false: none), made once per set of professions
local function UsedText(itemID)
	local cached = usedText[itemID]
	if cached ~= nil then return cached or nil end
	local t = usedBy[itemID]
	if not t then
		usedText[itemID] = false
		return nil
	end
	local parts = {}
	local have = Learned()
	for line, n in pairs(t) do
		if have[line] then parts[#parts + 1] = { LineName(line) or "?", n } end
	end
	if #parts == 0 then
		usedText[itemID] = false
		return nil
	end
	table.sort(parts, function(a, b) return a[2] > b[2] end)
	local out = {}
	for i = 1, math.min(3, #parts) do
		out[i] = Plural(parts[i][2], "%s (%d Recipe)", "%s (%d Recipes)"):format(parts[i][1], parts[i][2])
	end
	if #parts > 3 then out[#out + 1] = "..." end
	local text = table.concat(out, ", ")
	usedText[itemID] = text
	return text
end

-- ---------------------------------------------------------------------------------------------
-- Tooltips
-- ---------------------------------------------------------------------------------------------

-- Up to three names, then how many more: a tooltip line stays one short line. Names are in full
-- (first and last), so past about 44 letters shown (color codes don't count) the rest go into
-- "+N More" too; the first name always shows.
local SHORT_NAMES, SHORT_LETTERS = 3, 44
local function Letters(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local _, n = text:gsub("[^\128-\191]", "")
	return n
end
local function Short(names)
	local shown, used = 0, 0
	for i = 1, math.min(SHORT_NAMES, #names) do
		local add = Letters(names[i]) + (i > 1 and 2 or 0)
		if i > 1 and used + add > SHORT_LETTERS then break end
		shown, used = i, used + add
	end
	if shown == #names then return table.concat(names, ", ") end
	return table.concat(names, ", ", 1, shown) .. " " .. L["+%d More"]:format(#names - shown)
end

-- ROW OR SENTENCE. Daylight UI's Rich card keeps a row's value whole at its right edge and cuts
-- only the label to what is left (DaylightUI_Tooltip\Rich\Panel.lua place.row): a value wider than
-- the card ran out past its left edge, over the label (seen on a Tin Vein's loot line). A sentence
-- (lines.Text, API.md "Tooltips") wraps to the card instead, in both looks and in a fight (where
-- the card may be only a frame around the game's own lines, Panel.Chrome). So a label and value
-- that don't fit side by side go as the label alone on its row and the value as a sentence under
-- it, in the value's color. Room: the card's width (Panel.WIDTH: node 210, mob 260, item 290)
-- times the player's Card Width (Tooltip "cardWidth", 0.8 to 1.3, Panel.WidthScale; read through
-- the public API.GetSetting), less its padding (2 x 16, PAD_X), the row's gap (16, ROW_GAP_X) and
-- a little for rounding.
local CARD = { item = 290, unit = 260, world = 210 }
local function Room(kind)
	local k = API and type(API.GetSetting) == "function" and tonumber((API.GetSetting("Tooltip", "cardWidth"))) or 1
	k = math.max(0.8, math.min(1.3, k))
	return (CARD[kind] or CARD.world) * k - 54
end

-- A text's width in Daylight UI's body text (API.Text), else estimated per character (5.8 px
-- Latin, 7 other alphabets, 12 Chinese and Korean). Kept per text, emptied past MOST of them.
local MOST = 500
local measurer, measured, kept = nil, {}, 0
local function Estimate(text)
	local w = 0
	for i = 1, #text do
		local b = text:byte(i)
		if b < 128 then w = w + 5.8
		elseif b >= 0xE3 and b < 0xF0 then w = w + 12
		elseif b >= 0xC0 then w = w + 7 end
	end
	return w
end
function Tips.Width(text)
	text = tostring(text or "")
	local known = measured[text]
	if known then return known end
	if measurer == nil then
		measurer = false
		if API and type(API.Text) == "function" then
			local ok, fs = pcall(API.Text, CreateFrame("Frame"), "body", "LEFT")
			if ok and type(fs) == "table" and type(fs.GetStringWidth) == "function" then measurer = fs end
		end
	end
	local w
	if measurer then
		local ok, got = pcall(function()
			measurer:SetText(text)
			return measurer:GetStringWidth()
		end)
		if ok and type(got) == "number" and got > 0 then w = got end
	end
	w = w or Estimate(text)
	if kept >= MOST then measured, kept = {}, 0 end
	measured[text], kept = w, kept + 1
	return w
end

-- Whether a label and its value fit side by side on a `kind` card ("item", "unit", "world").
function Tips.Fits(kind, label, value)
	return Tips.Width(label) + Tips.Width(value) <= Room(kind)
end

-- A label and its value on a tooltip of `kind`: one row when they fit, else the label's row and
-- the value as a wrapped sentence under it.
function Tips.Put(lines, kind, label, value, color)
	local row = lines.Row or lines.Line
	if type(row) ~= "function" then return end
	if type(lines.Text) ~= "function" or Tips.Fits(kind, label, value) then
		row(label, value, color)
		return
	end
	row(label, "")
	lines.Text(value, color)
end

-- Text in DaylightUI's dim ink.
local function Dim(text)
	local c = API.Colors and API.Colors()
	local off = type(c) == "table" and c.OFF
	if type(off) ~= "table" then return text end
	return ("|cff%02x%02x%02x%s|r"):format(off[1] * 255, off[2] * 255, off[3] * 255, text)
end

-- A recipe item's two lines (Known By, Can Learn), kept for the item last asked about: the game
-- fills a hovered item's tooltip again several times a second, and working them out walks every
-- character on the account. Made again when the item, what is saved (Store.version) or the
-- professions learned change, and at most every few seconds besides (a skill-up has no version).
local RECIPE_KEEP = 3
local recipeFor, recipeVersion, recipeLearned, recipeAt, recipeKnown, recipeCan
local function RecipeLines(itemID, spell, recipe)
	local version, have, now = ns.Store.version, Learned(), GetTime()
	if recipeFor == itemID and recipeVersion == version and recipeLearned == have and now - recipeAt < RECIPE_KEEP then
		return recipeKnown, recipeCan
	end
	local known, canText
	-- A recipe item: who on the account knows it, and who of this realm and faction (the ones it can
	-- be mailed to) has its profession and could learn it, with the skill each still needs. Shown
	-- when this character or one of those has the profession.
	local learn = ns.Learn and ns.Learn.For(itemID)
	if learn or have[recipe[1]] then
		local who = ns.Store.WhoKnows(spell, true)
		known = #who > 0 and Short(who) or L["No Character Knows It"]
		local can = {}
		for _, e in ipairs(learn and learn.list or {}) do
			if not e.knows then
				local name = ns.Learn.ClassName(e)
				if e.short > 0 then name = name .. " " .. Dim(L["(Needs Skill %d)"]:format(learn.need)) end
				can[#can + 1] = name
			end
		end
		if #can > 0 then canText = Short(can) end
	end
	recipeFor, recipeVersion, recipeLearned, recipeAt, recipeKnown, recipeCan = itemID, version, have, now, known, canText
	return known, canText
end

-- ---------------------------------------------------------------------------------------------
-- The route's needs on an item, and ore to bars
-- ---------------------------------------------------------------------------------------------

-- (Mining's smelting recipes, made once: bar -> { { ore, per (ore a smelt takes), yield } }, and
-- ore -> the bars smelted from it.)
local MINING = 186
local smeltsOf, barsOf
local function Smelts()
	if smeltsOf then return end
	smeltsOf, barsOf = {}, {}
	for _, data in pairs(ns.Recipes or {}) do
		local mats, made = data[3], data[4]
		local bar = type(made) == "table" and made[1]
		-- (A smelt takes one kind of ore and nothing a vendor sells beside it: Steel's flux is
		-- left out of "ore", the iron counted.)
		if data[1] == MINING and type(bar) == "number" and type(mats) == "table" and #mats >= 2 then
			for i = 1, #mats, 2 do
				local ore = mats[i]
				if ns.GatherItems == nil or ns.GatherItems[ore] then
					smeltsOf[bar] = smeltsOf[bar] or {}
					table.insert(smeltsOf[bar], { ore = ore, per = mats[i + 1] or 1, yield = math.max(1, tonumber(made[2]) or 1) })
					barsOf[ore] = barsOf[ore] or {}
					table.insert(barsOf[ore], bar)
				end
			end
		end
	end
end

local function Have(item)
	local c = ns.Store and ns.Store.Count and ns.Store.Count(item)
	return type(c) == "table" and tonumber(c.mine) or 0
end

-- What the routes still need of an item: need, have (nil when nothing, or no route worked out yet).
function Tips.RouteNeed(itemID)
	local R = ns.Route
	local needs = R and type(R.Needs) == "function" and R.Needs(true)
	local e = type(needs) == "table" and needs[itemID]
	if type(e) ~= "table" then return nil end
	local need = tonumber(e.need) or 0
	if need <= 0 then return nil end
	return need, tonumber(e.have) or Have(itemID)
end

-- Ore to bars: for an ore, how many of it the bars the routes still need take (smelted), less the
-- ore held; for a bar, which ore and how many are still to mine for it. { { item (the other one),
-- n } }, nothing when the routes need none.
function Tips.OreMath(itemID)
	Smelts()
	local out = {}
	local function OreFor(bar, left)
		local s = smeltsOf[bar] and smeltsOf[bar][1]
		if not s or left <= 0 then return nil end
		return s.ore, math.ceil(left / s.yield) * s.per
	end
	if barsOf[itemID] then
		local total = 0
		for _, bar in ipairs(barsOf[itemID]) do
			local need, have = Tips.RouteNeed(bar)
			if need then
				local ore, n = OreFor(bar, need - have)
				if ore == itemID and n then total = total + n end
			end
		end
		if total > 0 then out[#out + 1] = { item = itemID, n = total, smelt = true } end
	elseif smeltsOf[itemID] then
		local need, have = Tips.RouteNeed(itemID)
		if need then
			local ore, n = OreFor(itemID, need - have)
			if ore and n then
				local left = n - Have(ore)
				if left > 0 then out[#out + 1] = { item = ore, n = left } end
			end
		end
	end
	return out
end

-- The route lines on an item's tooltip: "Route Needs" have / need; for an ore the bars' share
-- ("Smelt for Route", how many of it in all); for a bar the ore still to mine ("Ore to Mine").
function Tips.RouteLines(lines, itemID)
	local need, have = Tips.RouteNeed(itemID)
	if need and need > have then Tips.Put(lines, "item", L["Route Needs"], ("%d / %d"):format(have, need)) end
	for _, e in ipairs(Tips.OreMath(itemID)) do
		if e.smelt then
			Tips.Put(lines, "item", L["Smelt for Route"], ("%d / %d"):format(math.min(Have(itemID), e.n), e.n))
		else
			local name = ns.ItemNameOf and ns.ItemNameOf(e.item)
			if name then Tips.Put(lines, "item", L["Ore to Mine"], L["%s %d"]:format(name, e.n)) end
		end
	end
end

local function ItemLines(lines, data)
	-- (Farm In has its own switch: GatherTips.lua.)
	if ns.GatherTips then ns.GatherTips.FarmLine(lines, data) end
	if not ns.Get("tooltips") then return end
	local itemID = type(data) == "table" and data.itemID
	if type(itemID) ~= "number" then return end
	-- (An ID read from a tooltip may be secret: never used as a key.)
	local isSecret = rawget(_G, "issecretvalue")
	if isSecret and isSecret(itemID) then return end
	Index()
	local spell = teaches[itemID]
	local recipe = spell and ns.Recipes and ns.Recipes[spell]
	if spell and recipe then
		local known, can = RecipeLines(itemID, spell, recipe)
		if known then Tips.Put(lines, "item", L["Known By"], known) end
		if can then Tips.Put(lines, "item", L["Can Learn"], can) end
	end
	local used = UsedText(itemID)
	if used then Tips.Put(lines, "item", L["Used In"], used) end
	Tips.RouteLines(lines, itemID)
end

-- ---------------------------------------------------------------------------------------------
-- Trainer reminders
-- ---------------------------------------------------------------------------------------------

-- The recipes the route worked out for `line` still has to learn ({ [spell] = true }), or nil
-- when no route is worked out for it (cached only: never a solve).
local function RouteLearns(line)
	local R = ns.Route
	local plan = R and type(R.Get) == "function" and R.Get(line, true)
	if type(plan) ~= "table" or type(plan.steps) ~= "table" then return nil end
	local out = {}
	for _, st in ipairs(plan.steps) do
		if st.spell and st.learn then out[st.spell] = true end
	end
	return out
end

-- The trainer recipes you don't know that opened up between `from` (not counted) and `to`
-- (counted): a craft can give two points, and skill gained with the window shut comes as one jump.
-- With a route worked out for the profession, only the ones it learns: the trainer strip
-- recommends those same ones (Shop.lua's Recommended, Route.LearnHere), never others beside them.
local function NewAt(line, from, to)
	local out = {}
	local known = ns.Where.KnownSet()
	local route = RouteLearns(line)
	for spell, data in pairs(ns.Recipes or {}) do
		if data[1] == line and not known[spell] and ns.Trainers and ns.Trainers[spell] and (not route or route[spell])
			and not (ns.Ignore and ns.Ignore.Craft(spell)) then
			local req = ns.Where.Required(spell)
			if req and req > from and req <= to then
				out[#out + 1] = ns.SpellName(spell) or L["Recipe %d"]:format(spell)
			end
		end
	end
	table.sort(out, ns.NameLess)
	return out
end

local told = {}       -- "line:skill" -> true, said this session
-- Called by Core when your skill in the open profession went up.
function Tips.SkillUp(line, from, skill, max)
	if not ns.Get("reminders") or not line then return end
	local key = line .. ":" .. skill
	if told[key] then return end
	told[key] = true
	local name = LineName(line) or L["Profession"]
	if max and max > 0 and skill >= max and max < 300 then
		local nextCap = max + 75
		local rank = ns.Ranks and ns.Ranks.RankName and ns.Ranks.RankName(line, nextCap) or L["the next rank"]
		-- (How the rank is learned, as Ranks.lua and the route's card say it: a book or a quest is no
		-- trainer's, Cooking and First Aid's Expert and Artisan.)
		local how = ns.Ranks and type(ns.Ranks[line]) == "table" and type(ns.Ranks[line][nextCap]) == "table"
			and ns.Ranks[line][nextCap].how or nil
		if how == "book" then
			ns.Print(L["%s capped at %d: learn %s from its book."]:format(name, max, ns.Gold(rank)))
		elseif how == "quest" then
			ns.Print(L["%s capped at %d: learn %s from its quest."]:format(name, max, ns.Gold(rank)))
		else
			ns.Print(L["%s capped at %d: train %s at a %s trainer."]:format(name, max, ns.Gold(rank), name))
		end
		return
	end
	local new = NewAt(line, from, skill)
	if #new > 0 then
		local list = table.concat(new, ", ", 1, math.min(3, #new))
		if #new > 3 then list = list .. L["... (%d in all)"]:format(#new) end
		ns.Print(Plural(#new, "New %s recipe at a trainer: %s.", "New %s recipes at a trainer: %s."):format(name, list))
	end
end

-- A profession unlearned: learned again, its reminders are said again from skill 1.
function Tips.ForgetLine(line)
	local prefix = tostring(line) .. ":"
	for key in pairs(told) do
		if key:sub(1, #prefix) == prefix then told[key] = nil end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The mark on the route step's recipe in DaylightUI's recipe list
-- ---------------------------------------------------------------------------------------------

-- (Asked on every line the list fills: the route's step as already worked out (Route.Step, cached
-- only: a list row never starts a solve), read again only when the profession, skill or route
-- changed, compared field by field so nothing is made per line.)
local best, bestLine, bestSkill, bestVersion
local function Best()
	local S = ns.state
	local R = ns.Route
	if not (S and S.line and R and type(R.Step) == "function") then return nil end
	local skill, version = S.skill or 0, R.version
	if bestLine ~= S.line or bestSkill ~= skill or bestVersion ~= version or best == nil then
		local step = R.Step(S.line)
		if not step and type(R.Warm) == "function" then R.Warm(S.line) end
		best, bestLine, bestSkill, bestVersion = type(step) == "table" and step.spell or nil, S.line, skill, version
	end
	return best
end
Tips.Best = Best

-- The route's later steps' recipes (Route.Later), kept like Best's answer.
Tips.LATER_ALPHA = 0.35
local later, laterLine, laterSkill, laterVersion
function Tips.Later()
	local S = ns.state
	local R = ns.Route
	if not (S and S.line and R and type(R.Later) == "function") then return {} end
	local skill, version = S.skill or 0, R.version
	if laterLine ~= S.line or laterSkill ~= skill or laterVersion ~= version or later == nil then
		later, laterLine, laterSkill, laterVersion = R.Later(S.line), S.line, skill, version
	end
	return later
end

-- Whether what a recipe makes would be a gear upgrade for this character, by Glowey's Gear when
-- it is installed (its GloweyGearAPI.Upgrade: a global of its own, nothing of it is read or
-- copied): true and its words ("+12% over your Chest"), or false. The recipe list's arrow.
-- Gear keeps its answer for an item, so asking for every row each repaint costs a lookup.
-- The arrow is Gear's own setting (its GloweyGearAPI.ShowArrow, version 3: "Arrow in Glowey's
-- Recipes" on its page); a Gear without it follows Mark the Route Step, as both did before.
function Tips.GearUp(spell)
	local api = rawget(_G, "GloweyGearAPI")
	if type(api) ~= "table" or type(api.Upgrade) ~= "function" then return false end
	if type(api.ShowArrow) == "function" then
		local ok, on = pcall(api.ShowArrow)
		if not ok or on ~= true then return false end
	elseif not ns.Get("marks") then
		return false
	end
	local data = ns.Recipes and ns.Recipes[spell]
	local made = data and data[4]
	local id = type(made) == "table" and made[1]
	if type(id) ~= "number" then return false end
	local ok, up, text = pcall(api.Upgrade, "item:" .. id)
	if not ok or up ~= true then return false end
	return true, type(text) == "string" and text or nil
end

-- Glowey's Gear's comparison beside an item tooltip of ours (GloweyGearAPI.Compare, its API
-- version 2): the piece the item would replace, Equipped or In Your Bags, with the stat changes,
-- as in Gear's Upgrades for Sale list. Read from the item the tooltip shows (tip:GetItem()); a
-- tooltip with no item, or not gear, takes Gear's away. Nothing without Gear 1.2.1 or later.
function Tips.GearCompare(tip)
	local api = rawget(_G, "GloweyGearAPI")
	if type(api) ~= "table" or type(api.Compare) ~= "function" then return end
	local link
	if type(tip) == "table" and type(tip.GetItem) == "function" then
		local ok, _, l = pcall(tip.GetItem, tip)
		local secret = rawget(_G, "issecretvalue")
		if ok and type(l) == "string" and not (secret and secret(l)) then link = l end
	end
	if not link then
		if type(api.HideCompare) == "function" then pcall(api.HideCompare) end
		return
	end
	pcall(api.Compare, tip, link)
end

-- A row's tooltip, owned with ANCHOR_NONE, filled and shown: placed beside the window the row is
-- in, never over it (Host.PlaceTip: right of it, else left, below, above; lined up with the row),
-- else beside the row. opts as Host.PlaceTip's (prefer, extra, row, frame).
function Tips.Place(tip, owner, opts)
	local H = ns.Host
	local place = type(H) == "table" and H.PlaceTip or nil
	if type(place) == "function" and place(tip, owner, opts) then return end
	if type(place) ~= "function" then
		tip:ClearAllPoints()
		tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 0, 0)
	end
end

-- The width kept free beside an item's tooltip for Glowey's Gear's comparison (Daylight UI's Rich
-- card is about this wide).
Tips.COMPARE_ROOM = 290

-- An item row's tooltip, shown: placed with room kept for Gear's comparison (when Gear is there),
-- then that comparison, on the side away from the window (Tips.GearCompare).
function Tips.PlaceItem(tip, owner, opts)
	opts = opts or {}
	local api = rawget(_G, "GloweyGearAPI")
	if type(api) == "table" and type(api.Compare) == "function" and type(tip.GetItem) == "function" then
		local ok, _, link = pcall(tip.GetItem, tip)
		if ok and type(link) == "string" then opts.extra = Tips.COMPARE_ROOM end
	end
	Tips.Place(tip, owner, opts)
	Tips.GearCompare(tip)
end

-- Gear's answers changed (gear put on, a level, item data arriving): fn runs. False without Gear.
function Tips.GearWatch(fn)
	local api = rawget(_G, "GloweyGearAPI")
	if type(api) ~= "table" or type(api.Watch) ~= "function" then return false end
	return (pcall(api.Watch, fn))
end

local marks = setmetatable({}, { __mode = "k" })
local function Mark(frame, _, info)
	local holder = API.Attach and API.Attach(frame)
	if not holder then return end
	local m = marks[holder]
	if not m then
		m = holder:CreateTexture(nil, "OVERLAY")
		m:SetSize(4, 12)
		m:SetPoint("LEFT", holder, "LEFT", 1, 0)
		marks[holder] = m
	end
	local id = type(info) == "table" and info.recipeID or nil
	local on = ns.Get("marks") and id and id == Best()
	-- (5.2.0: a later step's recipe, the same mark, faint.)
	local faint = not on and ns.Get("marks") and id and Tips.Later()[id]
	if on or faint then
		local r, g, b = API.Accent()
		m:SetColorTexture(r, g, b, on and 1 or Tips.LATER_ALPHA)
	end
	m:SetShown((on or faint) and true or false)
end

-- ---------------------------------------------------------------------------------------------
-- Start
-- ---------------------------------------------------------------------------------------------

-- A profession learned or dropped: the set and the texts made from it are read again.
local skills = CreateFrame("Frame")
skills:RegisterEvent("SKILL_LINES_CHANGED")
skills:SetScript("OnEvent", function()
	learned = nil
	wipe(usedText)
end)

me.On("Login", function()
	if type(me.AddTooltipLines) == "function" then pcall(me.AddTooltipLines, "item", ItemLines) end
	-- (With DaylightUI's tooltips off, or another addon drawing them: the same lines, written
	-- into the game's own tooltip. TipFallback.lua)
	if ns.TipFallback then ns.TipFallback(ItemLines) end
	if type(me.Paint) == "function" then pcall(me.Paint, "craftrow", Mark) end
	-- TEMPORARY CLEANUP (4.0.0), remove in a later version: Mastercraft is no longer supported (it
	-- was deemed predatory; the notice is GloweyLib's Notices.lua). The records of its hand-over
	-- go, and nothing of Mastercraft's own is touched.
	do
		local db = ns.Store.DB()
		db.mastercraftTeachesWas, db.mastercraftTipsAsked = nil, nil
	end
end)
