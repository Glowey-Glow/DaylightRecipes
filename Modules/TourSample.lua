-- The sample profession the tours show (RecipesGuide.lua): Leatherworking at skill 125, with known recipes, materials, a
-- queue and a route, for every player, whatever professions they have or have open.
--
-- What is simulated is never in place outside a call that draws the window or asks it something: Sim.Do(fn, ...) puts the
-- sample in, runs fn, and puts back what was there, an error in fn or not. In between (every event, timer, tooltip, strip,
-- bag mark, chat line, and logging out) the addon has only the player's own. So nothing has to be undone after a tour, and
-- a /reload in the middle of one saves nothing of it. What is put in:
--   * the saved table (_G.DaylightRecipesDB, ours): a stand-in in memory (Stand). The window's own settings start as the
--     player's, so it looks as theirs does; what a tour does to them (a tab, a page) goes into the stand-in alone.
--   * ns.state, the open profession.
--   * what the files keep between two asks (Sim.Keep: the known recipes, the kept routes, the professions list ...).
--   * the game's trade skill calls, where our files ask them (Sim.Game, from each file's TS or Ask): what is known and
--     makeable from the sample; names, icons, materials and categories from the game itself. The game's own table is
--     never written to.
-- Sim.On(): a tour with the sample is running. Sim.In(): this code runs inside a Sim.Do. What acts on the character (craft,
-- queue, favorites, opening a profession: GATES) does nothing while a tour with the sample runs, whoever calls it.
local _, ns = ...

local Sim = {}
ns.Sim = Sim

-- Leatherworking: no recipe of it is an enchant, its armor is listed by the game's own armor and slot names, and trainers
-- of both sides teach what is shown. 125 of 150: the current step, colors from orange to gray, and the next rank ahead.
local LINE, SKILL, CAP = 165, 125, 150
local LEVEL = 35               -- the least character level the route is planned for (a new character's would only say what it can't learn yet)
Sim.LINE, Sim.SKILL, Sim.CAP = LINE, SKILL, CAP
-- The professions in the title bar: { line, skill, cap, primary, crafts }.
local MINE = { { LINE, SKILL, CAP, true }, { 393, 140, 150, true }, { 185, 90, 150, false } }

-- { spell, category, difficulty at 125 (0 orange, 1 yellow, 2 green, 3 gray) }: what is known without Glowey's Recipes:
-- Data, which has them all (skills and categories from the client's SkillLineAbility, build 1.60.1.71542).
local FEW = { { 2166, 2555, 1 }, { 2165, 2569, 3 }, { 3763, 2558, 3 }, { 2167, 2560, 3 }, { 9145, 2557, 1 }, { 20649, 2550, 1 }, { 2168, 2552, 2 },
	{ 7135, 2559, 1 }, { 9074, 2557, 1 }, { 3766, 2558, 1 }, { 3761, 2555, 3 }, { 2159, 2552, 3 }, { 3759, 2559, 3 } }
local PICK = 2166                              -- Toughened Leather Armor: yellow at 125, makeable from BAGS
local FAVORITES = { [2166] = true, [2165] = true }
local QUEUE = { { 2165, 5 }, { 3763, 2 }, { 2167, 1 } }
-- Medium Leather, Light Leather, Coarse Thread, Fine Thread, Gray Dye, Cured Light Hide, Cured Medium Hide.
local BAGS = { [2319] = 34, [2318] = 20, [2320] = 10, [2321] = 12, [4340] = 3, [4231] = 5, [4233] = 2 }

local GLOBAL = "DaylightRecipesDB"
local function Pack(...) return { n = select("#", ...), ... } end

-- ---------------------------------------------------------------------------------------------
-- In and out
-- ---------------------------------------------------------------------------------------------

local on = false
local depth = 0
local mode = "win"             -- where the sample is drawn: our window ("win"), or the pane beside another ("dui", "mogul")
local db, state                -- the stand-ins
local keeps = {}               -- { get, set, fresh, box }

function Sim.On() return on end
function Sim.In() return depth > 0 end
function Sim.Mode() return on and mode or nil end

-- A file's own kept values, apart while the sample is in: get() gives them all, set(...) puts others in their place.
-- fresh(...): what the sample starts from (given what it had last time); none: nothing at all.
function Sim.Keep(get, set, fresh)
	keeps[#keeps + 1] = { get = get, set = set, fresh = fresh }
end

-- The numbers other files' kept answers go by: far from the player's own, so an answer kept with the sample in is never
-- taken for one of theirs, nor the reverse.
local FAR = 100000
for _, at in ipairs({ { "Store", "version" }, { "Route", "version" }, { "Character", "version" }, { "Queue", "version" },
	{ "Calc", "liveVersion" } }) do
	Sim.Keep(function() return ns[at[1]] and ns[at[1]][at[2]] end, function(v) if ns[at[1]] then ns[at[1]][at[2]] = v end end,
		function(was) return ns[at[1]] and ns[at[1]][at[2]] and (was and was[1] or FAR) or nil end)
end

local real = {}
local function Turn(k)
	local mine = Pack(k.get())
	k.set(unpack(k.box, 1, k.box.n))
	k.box = mine
end
local function TurnState()
	local S, was = ns.state, {}
	for key, v in pairs(S) do was[key] = v end
	for key in pairs(was) do S[key] = nil end
	for key, v in pairs(state) do S[key] = v end
	state = was
end
local function Swap()
	real.db, _G[GLOBAL] = _G[GLOBAL], real.db
	TurnState()
	for i = 1, #keeps do Turn(keeps[i]) end
end

local function Leave(ok, ...)
	depth = 0
	Swap()
	db, real.db = real.db, nil
	if not on then db, state = nil, nil end   -- (the tour ended inside: Sim.Stop)
	if not ok then error((...), 0) end
	return ...
end

function Sim.Do(fn, ...)
	if not on or depth > 0 then return fn(...) end
	real.db = db
	Swap()
	depth = 1
	return Leave(pcall(fn, ...))
end

-- fn, run with the sample in whenever a tour with it runs.
function Sim.Scoped(fn)
	return function(...) return Sim.Do(fn, ...) end
end

-- An OnUpdate set while the sample is in runs with it in, and ends with the tour.
function Sim.Bind(fn)
	if depth == 0 then return fn end
	return function(self, ...)
		if not on then return self:SetScript("OnUpdate", nil) end
		return Sim.Do(fn, self, ...)
	end
end

-- ---------------------------------------------------------------------------------------------
-- The character with the sample
-- ---------------------------------------------------------------------------------------------

local known, order, hard, cats = {}, {}, {}, {}      -- spell -> true; in order; its difficulty; its category without the data

-- What is known: every recipe that comes with the profession or a trainer teaches by the sample's skill (the data's), else FEW.
local function Learn()
	known, order, hard, cats = {}, {}, {}, {}
	local Wh = ns.Where
	local camping = {}      -- (they have a page of their own)
	for _, c in ipairs(ns.Camping or {}) do if type(c) == "table" and c[1] then camping[c[1]] = true end end
	local auto = type(ns.AutomaticRecipes) == "table" and ns.AutomaticRecipes or {}
	for spell, data in pairs(ns.HasData and ns.HasData() and ns.Recipes or {}) do
		if data[1] == LINE and auto[spell] then
			known[spell] = true
		elseif data[1] == LINE and not data[5] and not camping[spell] and type(data[2]) == "table" and (data[2][4] or 0) > 0
			and type(ns.Trainers) == "table" and ns.Trainers[spell] then
			local need = Wh and Wh.Required and Wh.Required(spell) or data[2][1]
			if type(need) == "number" and need <= SKILL then known[spell] = true end
		end
	end
	for _, r in ipairs(FEW) do
		known[r[1]] = true
		hard[r[1]], cats[r[1]] = r[3], r[2]
	end
	for spell in pairs(known) do order[#order + 1] = spell end
	table.sort(order)
end

-- The recipe picked on To Learn: the first one listed with a place to pin, else the first (nil without the data). Asked
-- with the sample in.
function Sim.ToLearn()
	local Wh = ns.Where
	local list = Wh and Wh.Missing and Wh.Missing("") or {}
	for _, e in ipairs(list) do
		for _, g in ipairs(e.groups or {}) do
			for _, l in ipairs(g.lines or {}) do
				if type(l.place) == "table" and l.place.mapID then return e.spell end
			end
		end
	end
	return list[1] and list[1].spell
end

-- A copy of t, `levels` tables deep (what is deeper is t's own, only read).
local function Copy(t, levels)
	if type(t) ~= "table" or levels < 1 then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v, levels - 1) end
	return out
end
local ALL = 20
-- The big shelves (price books and their history, vendors, trainers, finds): copied as deep as a reader may add to them.
local LEVELS = { books = 3, prices = 2, vendors = 1, trainers = 1, finds = 1, skinLoot = 1, chars = 3 }

local function Stand()
	local was = ns.Store and ns.Store.DB and ns.Store.DB() or _G[GLOBAL]
	local out = {}
	for key, v in pairs(type(was) == "table" and was or {}) do out[key] = Copy(v, LEVELS[key] or ALL) end
	-- (The lists between this account's characters are not the sample's.)
	out.workLists = nil
	out.account = type(out.account) == "table" and out.account or {}
	out.account.bank = {}
	local win = type(out.win) == "table" and out.win or {}
	out.win = win
	win.tab, win.rolled, win.folded, win.canMake, win.skillUps = "recipes", nil, {}, nil, nil
	local guid = UnitGUID and UnitGUID("player")
	if not guid then return out end
	local now = time()
	local chars = type(out.chars) == "table" and out.chars or {}
	out.chars = chars
	local mine = type(chars[guid]) == "table" and chars[guid] or {}
	local c = { name = mine.name, realm = mine.realm, faction = mine.faction, class = mine.class, rules = mine.rules,
		level = mine.level, named = mine.named, prof = {}, gather = {}, known = { [LINE] = {} }, bags = {}, bank = {}, mail = {},
		bagsAt = now, bankAt = now, mailAt = now, queue = {}, lastRecipe = { [LINE] = PICK }, last = { line = LINE },
		favorites = Copy(FAVORITES, 1) }
	for spell in pairs(known) do c.known[LINE][spell] = true end
	for item, n in pairs(BAGS) do c.bags[item] = n end
	for _, p in ipairs(MINE) do
		local at = ns.LINES and ns.LINES[p[1]] and c.prof or c.gather
		at[p[1]] = { skill = p[2], max = p[3], at = now }
	end
	for i, q in ipairs(QUEUE) do c.queue[i] = { spell = q[1], count = q[2], line = LINE } end
	chars[guid] = c
	return out
end

-- The professions as WindowMenu.lua's MyProfessions gives them. (No spell to open one with: a press casts nothing.)
function Sim.Professions()
	local out, T = {}, ns.Tips
	for i, p in ipairs(MINE) do
		out[i] = { name = T and T.LineName(p[1]) or "", icon = T and T.LineIcon(p[1]) or nil, skill = p[2], max = p[3], line = p[1],
			game = p[1], crafts = ns.LINES ~= nil and ns.LINES[p[1]] ~= nil, index = i, primary = p[4], slot = i, spells = 0 }
	end
	return out
end

-- The game's professions list as Character.lua reads it.
function Sim.Lines()
	local out = {}
	for i, p in ipairs(MINE) do out[p[1]] = { rank = p[2], max = p[3], slot = i } end
	return out
end

-- The character's level for the route: the player's, LEVEL at least.
function Sim.Level(level)
	return math.max(tonumber(level) or 1, LEVEL)
end

-- ---------------------------------------------------------------------------------------------
-- The game's trade skill calls
-- ---------------------------------------------------------------------------------------------

local function Game(name, ...)
	local fn = type(C_TradeSkillUI) == "table" and C_TradeSkillUI[name]
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
end

-- 0 orange, 1 yellow, 2 green, 3 gray at the sample's skill, and the skill it is gray at.
local function Difficulty(spell)
	local C = ns.Calc
	local t = C and C.Thresholds and C.Thresholds(spell)
	if type(t) ~= "table" or not t[4] then return hard[spell] or 3, 0 end
	return SKILL >= t[4] and 3 or SKILL >= t[3] and 2 or SKILL >= t[2] and 1 or 0, t[4]
end

local function Makes(spell)
	return ns.Calc and ns.Calc.Output and (ns.Calc.Output(spell)) or nil
end

local function Category(spell)
	local data = ns.HasData and ns.HasData() and ns.Recipes and ns.Recipes[spell]
	return type(data) == "table" and tonumber(data[6]) or cats[spell] or 0
end

local calls = {}
function calls.GetBaseProfessionInfo()
	return { professionID = LINE, professionName = ns.Tips and ns.Tips.LineName(LINE) or "", skillLevel = SKILL, maxSkillLevel = CAP,
		isPrimaryProfession = true }
end
function calls.GetAllRecipeIDs() return order end
calls.GetFilteredRecipeIDs = calls.GetAllRecipeIDs
function calls.IsTradeSkillLinked() return false end
function calls.IsTradeSkillGuild() return false end
function calls.IsNPCCrafting() return false end
function calls.GetRecipeInfo(spell)
	local info = Game("GetRecipeInfo", spell)
	local out = {}
	for k, v in pairs(type(info) == "table" and info or {}) do out[k] = v end
	local color, gray = Difficulty(spell)
	local cat = tonumber(out.categoryID) or 0
	if cat == 0 then cat = Category(spell) end
	out.recipeID, out.categoryID = spell, cat
	out.name = out.name or ns.SpellName(spell)
	out.learned, out.disabled, out.disabledReason, out.isDummyRecipe = known[spell] == true, false, nil, false
	out.relativeDifficulty, out.canSkillUp, out.numSkillUps = color, color < 3, 1
	out.maxTrivialLevel, out.itemLevel = gray, tonumber(out.itemLevel) or 0
	out.favorite = FAVORITES[spell] == true
	out.isEnchantingRecipe = out.isEnchantingRecipe == true
	if not out.icon then
		local item = Makes(spell)
		out.icon = item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or nil
	end
	return out
end
function calls.IsRecipeFavorite(spell) return FAVORITES[spell] == true end
function calls.GetCraftableCount(spell)
	local mats = known[spell] and ns.Calc and ns.Calc.Materials(spell) or {}
	local n
	for _, m in ipairs(mats) do
		local can = math.floor((BAGS[m[1]] or 0) / m[2])
		n = math.min(n or can, can)
	end
	return n or 0
end
function calls.GetRecipeOutputItemData(spell)
	local out = Game("GetRecipeOutputItemData", spell)
	if type(out) == "table" and out.itemID then return out end
	local item = Makes(spell)
	if not item then return out end
	return { itemID = item, icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or nil }
end
-- A category's name: the game's; for one it doesn't name with its profession closed, the kind of item its recipes make.
function calls.GetCategoryInfo(id)
	local info = Game("GetCategoryInfo", id)
	if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info end
	local get = C_Item and C_Item.GetItemInfoInstant
	for _, spell in ipairs(order) do
		if get and Category(spell) == id then
			local item = Makes(spell)
			local ok, _, _, kind = pcall(get, item or 0)
			if ok and type(kind) == "string" and kind ~= "" then return { name = kind } end
		end
	end
	return info
end
-- Answered by the game as ever: facts of a recipe or a profession, the same for everyone.
for _, name in ipairs({ "GetRecipeSchematic", "GetRecipeRequirements", "GetTradeSkillTexture", "GetProfessionInfoBySkillLineID",
	"GetTradeSkillDisplayName", "CanTradeSkillShowCraftingUI" }) do
	calls[name] = function(...) return Game(name, ...) end
end
-- (Every other one, all that act among them: nothing.)
local function Nothing() end

-- The function our files call for C_TradeSkillUI[name] while the sample is in; nil: the game's own.
function Sim.Game(name)
	if depth == 0 then return nil end
	return calls[name] or Nothing
end

-- ---------------------------------------------------------------------------------------------
-- What does nothing while a tour with the sample runs
-- ---------------------------------------------------------------------------------------------

-- The tour's layer and the shield below keep the mouse and the controller off the window; this is for a press that comes
-- another way (a key binding, a macro, another addon). TOLD: only from inside a Sim.Do (told later, by the player's own).
local GATES = {
	Craft = { "Make", "Continue", "KeepTarget", "DropTarget", "TakeFromCursor", "SetAutoReplace" },
	Queue = { "Add", "SetParts", "Remove", "SetCount", "SetGather", "Move", "Clear", "ClearUnlearned", "Merge" },
	Shelves = { "SetFavorite", "Toggle", "Menu" },
	Window = { "LinkOpen", "LinkProfession", "LinkOnceOpen", "OpenProfession", "OpenRecipe", "Unlearn", "SetRolled", "SetDetails",
		"ToggleDetails", "ResetPlace", "Toggle" },
	WinMenu = { "TogglePage", "Unlearn", "CastUnder", "PadCast", "PressNote", "CastNote" },
	Route = { "SetFishingRoute", "SetSellerPick", "QueueStep", "Queue", "Switch", "SetSpec" },
	Can = { "SetBuyInstead", "ResetBuyInstead", "SetPartBuy", "ResetPartBuy" },
	Where = { "Pin" },
	WorkLists = { "Send", "SetWant", "MarkReceived", "MarkSent" },
}
local TOLD = { Shop = { "Refresh", "CraftChanged" }, Stage = { "Changed" }, BagMarks = { "Refresh" }, GatherMap = { "Refresh" },
	PinnedList = { "Refresh" } }

local gated = false
local function Gate()
	if gated then return end
	gated = true
	for part, names in pairs(GATES) do
		for _, name in ipairs(names) do
			local t = rawget(ns, part)
			local fn = type(t) == "table" and t[name]
			if type(fn) == "function" then
				t[name] = function(...)
					if on then return end
					return fn(...)
				end
			end
		end
	end
	for part, names in pairs(TOLD) do
		for _, name in ipairs(names) do
			local t = rawget(ns, part)
			local fn = type(t) == "table" and t[name]
			if type(fn) == "function" then
				t[name] = function(...)
					if depth > 0 then return end
					return fn(...)
				end
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The shield and its tag
-- ---------------------------------------------------------------------------------------------

-- Over the window (or the pane) while the sample shows: it takes the mouse, and says what is shown, in a tag on its top edge.
local shields, shield = {}, nil      -- one for the window and one for the pane, made once; the one on show
function Sim.Shield(frame)
	if not frame then
		if shield then shield:Hide() end
		shield = nil
		return
	end
	shield = shields[frame]
	if not shield then
		shield = CreateFrame("Frame", nil, frame)
		shields[frame] = shield
		shield:SetAllPoints(frame)
		shield:EnableMouse(true)
		shield:EnableMouseWheel(true)
		shield:SetScript("OnMouseWheel", Nothing)
		local tag = CreateFrame("Frame", nil, shield)
		tag:SetClampedToScreen(true)
		tag:SetHeight(22)
		tag.text = ns.Doc.Text(tag, "small")
		tag.text:SetPoint("CENTER", 0, 0)
		ns.Host.Skin(tag, { bgAlpha = 1 })
		shield.tag = tag
	end
	shield:SetFrameLevel(math.min(9990, frame:GetFrameLevel() + 150))
	local tag = shield.tag
	tag:SetFrameLevel(shield:GetFrameLevel() + 2)
	tag.text:SetText(ns.L["Sample Profession"])
	tag.text:SetTextColor(ns.Doc.Color("WARN"))
	tag:SetWidth(math.ceil(tag.text:GetStringWidth()) + 20)
	tag:ClearAllPoints()
	tag:SetPoint("BOTTOM", frame, "TOP", 0, 2)
	shield:Show()
end
-- ---------------------------------------------------------------------------------------------
-- A tour's start and end
-- ---------------------------------------------------------------------------------------------

-- as: where it is drawn ("win"; "dui" or "mogul": the pane beside that window).
function Sim.Start(as)
	if on or not ns.ok then return false end
	mode = as or "win"
	Gate()
	Learn()
	db = Stand()
	state = { mode = mode, line = LINE, name = ns.Tips and ns.Tips.LineName(LINE) or nil, skill = SKILL, max = CAP, linked = false,
		game = LINE, recipe = PICK }
	for i = 1, #keeps do
		local k = keeps[i]
		k.box = k.fresh and Pack(k.fresh(k.box)) or { n = 0 }
	end
	on = true
	-- (The route is worked out ahead of its card, a slice a frame.)
	if ns.Route and ns.Route.Warm then Sim.Do(ns.Route.Warm, LINE) end
	return true
end

function Sim.Stop()
	if not on then return end
	on = false
	Sim.Shield(nil)
	if depth == 0 then db, state = nil, nil end
end
