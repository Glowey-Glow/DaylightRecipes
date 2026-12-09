-- Profession specializations for the route: which ones a profession offers (from what skill and
-- level), which the character holds, the pick saved per character (chars[guid].route[line].specPicks,
-- group -> spell) and the rows a pick adds. A pick changes no step: the route stays the regular one
-- until the specialization is learned (then the held set changes, and so does the route's cache key).
-- Pure logic apart from reading the spellbook.
-- Ported from Professionally Lost's Engine/Specs.lua by PinnoWasHere (used with its author's
-- permission). SEED below is that file's own list (spells, groups, quests, skills, levels), kept here
-- in Recipes' code under the same permission: it carries no license of its own, so it is not in the
-- GPL data addon. SPEC_RECIPES and SPEC_TURNINS below are the same: Professionally Lost's
-- Data/Specializations.lua lists (kept in this ARR file, the owner's rule for data with no license of
-- its own), each checked against the game's own tables by design/spec_extract.py (see the tables).
-- The trainers that teach only a specialization's recipes are data (Glowey's Recipes: Data's
-- Data/Specs.lua, ns.SpecTrainers, GPL-3.0, from ForeverRecipes' Trainers): a recipe every one of
-- whose trainers teaches only one specialization needs it too (Specs.NeedOf), for a recipe the
-- lists below don't name.
local _, ns = ...
if not ns.ok then return end

local Specs = {}
ns.RouteSpecs = Specs

-- line -> { { spell, group, skill, level, quests = { A, H }, after } } (Professionally Lost's
-- Engine/Specs.lua SEED).
local SEED = {
	[164] = {   -- Blacksmithing
		{ spell = 9788, group = "main", skill = 200, level = 40, quests = { A = 5283, H = 5301 } },   -- Armorsmith
		{ spell = 9787, group = "main", skill = 200, level = 40, quests = { A = 5284, H = 5302 } },   -- Weaponsmith
		{ spell = 17041, group = "master", after = 9787 },   -- Master Axesmith
		{ spell = 17040, group = "master", after = 9787 },   -- Master Hammersmith
		{ spell = 17039, group = "master", after = 9787 },   -- Master Swordsmith
	},
	[165] = {   -- Leatherworking
		{ spell = 10656, group = "main", skill = 225, level = 40, quests = { A = 5141, H = 5145 } },   -- Dragonscale
		{ spell = 10658, group = "main", skill = 225, level = 40, quests = { A = 5144, H = 5146 } },   -- Elemental
		{ spell = 10660, group = "main", skill = 225, level = 40, quests = { A = 5143, H = 5148 } },   -- Tribal
	},
	[202] = {   -- Engineering
		{ spell = 20219, group = "main", skill = 200, level = 30, quests = { A = 3641, H = 3643 } },   -- Gnomish
		{ spell = 20222, group = "main", skill = 200, level = 30, quests = { A = 3639, H = 3639 } },   -- Goblin
	},
}

-- spec -> { recipe spell... } the specialization teaches or lets a character learn. From Professionally
-- Lost's Data/Specializations.lua, keeping only recipes the client lists for that line
-- (SkillLineAbility, build 1.60.1.71309). Checked by design/spec_extract.py against the client: most
-- rows' pattern or made item carries the spec in ItemSparse.RequiredAbility, or every trainer of the
-- recipe is a spec trainer (ns.SpecTrainers). PL's alone: 16965, 16986, 16987 (Weaponsmith), 19106,
-- 24654, 24703 (Dragonscale). Added from the client, not in PL's list: 23486 Dimensional Ripper -
-- Everlook (item 18984 RequiredAbility 20222) and 23489 Ultrasafe Transporter: Gadgetzan (item 18986
-- RequiredAbility 20219).
local SPEC_RECIPES = {
	[9787] = { 10003, 10007, 10011, 10015, 15292, 15294, 16965, 16986, 16987, 16995, 23638, 23639 },   -- Weaponsmith
	[9788] = { 9954, 9974, 15296, 16655, 16660, 16667, 16724, 16729, 16741, 16742, 16744, 16745, 20872, 20873,
		20874, 20876, 23636, 23637, 24399, 27829, 461651, 461667, 461671, 461735, 461737, 461739 },   -- Armorsmith
	[10656] = { 10619, 10650, 19050, 19054, 19060, 19077, 19085, 19089, 19094, 19106, 19107, 20855, 22926, 23708,
		24654, 24655, 24703, 461645, 461649, 461653, 461655, 461657, 461659, 461673, 461677, 461720 },   -- Dragonscale
	[10658] = { 10630, 10632, 16661, 16746, 19059, 19061, 19067, 19076, 19078, 19079, 19090, 19095, 19101, 20854,
		22928, 23710, 26279, 461661, 461663, 461665, 461690 },   -- Elemental
	[10660] = { 10621, 16650, 16728, 19053, 19062, 19063, 19066, 19068, 19073, 19074, 19080, 19081, 19084, 19086,
		19087, 19097, 19104, 20853, 22927, 23709, 461722, 461724 },   -- Tribal
	[17039] = { 16978, 16985, 16990, 16992, 20890, 23652, 27832, 461669, 461730, 461743 },   -- Master Swordsmith
	[17040] = { 16973, 16983, 16988, 16993, 23650, 27830, 461647, 461733 },   -- Master Hammersmith
	[17041] = { 16970, 16991, 16994, 20897, 23653, 461675 },   -- Master Axesmith
	[20219] = { 12759, 12897, 12899, 12902, 12903, 12905, 12906, 12907, 23096, 23129, 23489 },   -- Gnomish Engineer
	[20222] = { 8895, 12715, 12716, 12717, 12718, 12754, 12755, 12758, 12760, 12908, 23078, 23486 },   -- Goblin Engineer
}

-- spec -> { A = { { item, n } }, H = ... }: what the specialization's quest chain asks to turn in, per side,
-- summed over the chain. From Professionally Lost's Data/Specializations.lua; every quest's items match
-- Polestar_QuestDB's objectives (quests 5283/5301, 5284/5302, 5141/5145, 5144/5146, 5143/5148,
-- 3640-3643, 3638/3639). Left out: the signed pledges (11270, 11282, 11283), which the quest giver's
-- pledge makes when used (client: items 10792/10794/10793 cast 14209/14210/14227, SpellEffect 24).
-- The master schools have no quest on Forever that PL or the client names.
local SPEC_TURNINS = {
	[9787] = { A = { { 3853, 4 }, { 3855, 4 }, { 7941, 2 }, { 7945, 2 } }, H = { { 3853, 4 }, { 3855, 4 }, { 7941, 2 }, { 7945, 2 } } },
	[9788] = { A = { { 7937, 4 }, { 7936, 2 }, { 7935, 1 } }, H = { { 7937, 4 }, { 7936, 2 }, { 7935, 1 } } },
	[10656] = { A = { { 8203, 2 }, { 8204, 2 }, { 8165, 10 } }, H = { { 8203, 2 }, { 8204, 2 }, { 8165, 10 } } },
	[10658] = { A = { { 7077, 2 }, { 7079, 2 }, { 7075, 2 }, { 7081, 2 } }, H = { { 7077, 2 }, { 7079, 2 }, { 7075, 2 }, { 7081, 2 } } },
	[10660] = { A = { { 8211, 1 }, { 8214, 1 } }, H = { { 8211, 1 }, { 8214, 1 } } },
	[20219] = { A = { { 10559, 6 }, { 4407, 1 }, { 4392, 2 } }, H = { { 10559, 6 }, { 4407, 1 }, { 4392, 2 } } },
	[20222] = { A = { { 4394, 20 }, { 10507, 20 }, { 4384, 5 } }, H = { { 4394, 20 }, { 10507, 20 }, { 4384, 5 } } },
}
Specs.SPEC_RECIPES, Specs.SPEC_TURNINS = SPEC_RECIPES, SPEC_TURNINS

local function Seed()
	return SEED
end

Specs.GROUPS = { "main", "master" }

-- Profession `line`'s specializations.
function Specs.List(line)
	local list = Seed()[line]
	return type(list) == "table" and list or {}
end

-- The specialization of spell `spell` and its line, or nil.
function Specs.Info(spell)
	for line, list in pairs(Seed()) do
		for _, e in ipairs(list) do
			if e.spell == spell then return e, line end
		end
	end
	return nil
end

function Specs.InGroup(line, group)
	local out = {}
	for _, e in ipairs(Specs.List(line)) do
		if (e.group or "main") == group then out[#out + 1] = e end
	end
	return out
end

local function Lowest(list, field)
	local low
	for _, e in ipairs(list) do
		local v = e[field]
		if type(v) == "number" and (not low or v < low) then low = v end
	end
	return low
end

-- The skill where group `group` opens (the master schools: the main group's).
function Specs.Point(line, group)
	local list = Specs.InGroup(line, group or "main")
	return Lowest(list, "skill") or (group ~= "main" and Lowest(Specs.InGroup(line, "main"), "skill")) or nil
end

function Specs.Level(line, group)
	return Lowest(Specs.InGroup(line, group), "level") or (group ~= "main" and Lowest(Specs.InGroup(line, "main"), "level")) or nil
end

local function Holds(spell)
	return ns.RouteSourcing and ns.RouteSourcing.Holds(spell) or false
end

-- The specialization of `group` the character holds, or nil.
function Specs.Held(line, group)
	for _, e in ipairs(Specs.InGroup(line, group)) do
		if Holds(e.spell) then return e end
	end
	return nil
end

-- The held specializations of `line`, as a key for the route's cache ("9787,17041").
function Specs.HeldKey(line)
	local out = {}
	for _, group in ipairs(Specs.GROUPS) do
		local e = Specs.Held(line, group)
		if e then out[#out + 1] = e.spell end
	end
	return table.concat(out, ",")
end

-- True when group `group` has specializations to offer: the master schools once the one they
-- follow is held.
function Specs.Offered(line, group)
	local list = Specs.InGroup(line, group)
	if #list == 0 then return false end
	for _, e in ipairs(list) do
		if e.after and not Holds(e.after) then return false end
	end
	return true
end

function Specs.Open(line, group, skill)
	if not Specs.Offered(line, group) then return false end
	local point = Specs.Point(line, group)
	return point == nil or (skill or 0) >= point
end

-- The pick of `group` (a spell the data still has), or nil.
function Specs.Picked(line, group)
	local t = ns.RouteSourcing and ns.RouteSourcing.Saved(line)
	local spell = t and type(t.specPicks) == "table" and t.specPicks[group]
	if not spell then return nil end
	for _, e in ipairs(Specs.InGroup(line, group)) do
		if e.spell == spell then return e end
	end
	return nil
end

-- Saves (nil clears) the pick of `group`. Only from the player's confirm (RoutePage).
function Specs.SetPick(line, group, spell)
	local RS = ns.RouteSourcing
	local t = RS and RS.Saved(line, spell ~= nil)
	if not t then return end
	t.specPicks = type(t.specPicks) == "table" and t.specPicks or {}
	t.specPicks[group] = spell
end

-- The quest of `e` for the character's side, or nil.
function Specs.Quest(e)
	local side = ns.Faction and ns.Faction() or "A"
	return e.quests and e.quests[side] or nil
end

-- What `e`'s quest chain asks to turn in for the character's side: { { item, n } }.
function Specs.TurnIns(e)
	local t = SPEC_TURNINS[e.spell]
	local side = ns.Faction and ns.Faction() or "A"
	local list = type(t) == "table" and (t[side] or t) or nil
	local out = {}
	for _, pair in ipairs(type(list) == "table" and list or {}) do
		if type(pair) == "table" and type(pair[1]) == "number" then out[#out + 1] = { pair[1], pair[2] or 1 } end
	end
	return out
end

-- Which specialization each recipe needs: spell -> { spec... } (one, or more when the trainers that
-- teach it teach only those specializations' recipes), and spec -> { recipe spell... }. Made once,
-- from SPEC_RECIPES, then from the trainers (ns.SpecTrainers) for a recipe it doesn't name: a
-- recipe every one of whose trainers (ns.Trainers) is a specialization trainer of this line needs
-- one of those specializations.
local needs, own
local function Build()
	needs, own = {}, {}
	local function Put(spell, spec)
		local t = needs[spell] or {}
		needs[spell] = t
		for _, s in ipairs(t) do if s == spec then return end end
		t[#t + 1] = spec
		own[spec] = own[spec] or {}
		own[spec][#own[spec] + 1] = spell
	end
	for spec, list in pairs(SPEC_RECIPES) do
		for _, id in ipairs(list) do Put(id, spec) end
	end
	local trainerOf = {}   -- npc -> { line, spec }
	for line, list in pairs(Seed()) do
		for _, e in ipairs(type(list) == "table" and list or {}) do
			local set = type(ns.SpecTrainers) == "table" and ns.SpecTrainers[e.spell]
			for _, npc in ipairs(type(set) == "table" and set or {}) do
				trainerOf[npc] = { line = line, spec = e.spell }
			end
		end
	end
	if next(trainerOf) and type(ns.Trainers) == "table" then
		for spell, rows in pairs(ns.Trainers) do
			if not needs[spell] and type(rows) == "table" and rows[1] then
				local specs, all = {}, true
				for _, rec in ipairs(rows) do
					local at = type(rec) == "table" and trainerOf[rec[1]]
					if not at then
						all = false
						break
					end
					specs[at.spec] = true
				end
				if all then
					local sorted = {}
					for spec in pairs(specs) do sorted[#sorted + 1] = spec end
					table.sort(sorted)
					for _, spec in ipairs(sorted) do Put(spell, spec) end
				end
			end
		end
	end
	for _, list in pairs(own) do table.sort(list) end
end

-- `e`'s own recipes: { recipe spell... }.
function Specs.Recipes(e)
	if not own then Build() end
	return own[e.spell] or {}
end

-- The specialization a recipe needs held, or nil, and every one that would do ({ spec... }: a
-- recipe taught by more than one specialization's trainers needs any one of them).
function Specs.NeedOf(spell)
	if not needs then Build() end
	local t = needs[spell]
	if not t then return nil end
	return t[1], t
end

-- Whether the character holds one of the specializations a recipe needs (true when it needs none).
function Specs.HoldsFor(r)
	local list = r and (r.specs or (r.spec and { r.spec }))
	if not list then return true end
	for _, spec in ipairs(list) do
		if ns.RouteSourcing and ns.RouteSourcing.Holds(spec) then return true end
	end
	return false
end

-- (Data loaded again, a test's new tables: made again on the next ask.)
function Specs.Forget() needs, own = nil, nil end

-- The specialization rows for `line` at `skill`, one per offered group not held:
-- { group, state = "available" | "picked", entry (the pick), at (the group's skill, or `skill` once past
-- it), opens (the group's own skill: what the page says it opens at), level,
-- list = { { spell, quest, skill, level, unlocks (recipe count), used } } }.
-- `used(spell)`: whether the route uses one of its recipes.
function Specs.Rows(line, skill, used)
	local out = {}
	for _, group in ipairs(Specs.GROUPS) do
		if Specs.Offered(line, group) and not Specs.Held(line, group) then
			local picked = Specs.Picked(line, group)
			local list = {}
			for _, e in ipairs(Specs.InGroup(line, group)) do
				local recipes = Specs.Recipes(e)
				local uses = false
				for _, id in ipairs(recipes) do
					if used and used(id) then uses = true end
				end
				list[#list + 1] = { spell = e.spell, quest = Specs.Quest(e), skill = e.skill, level = e.level,
					unlocks = #recipes, recipes = recipes, used = uses, turnIns = Specs.TurnIns(e) }
			end
			local opens = Specs.Point(line, group)
			out[#out + 1] = { group = group, state = picked and "picked" or "available", entry = picked,
				at = math.max(opens or skill or 0, skill or 0), opens = opens, level = Specs.Level(line, group), list = list }
		end
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- 5.2.0 A specialization learned or unlearned (Professionally Lost's UI/SpecChoice.lua Scan): a note
-- in the game's own box (StaticPopup, one OK) saying what the route does now. The client has no
-- unlearn event (its API documentation lists none): SPELLS_CHANGED covers a spell removed. The held
-- set is read once the events settle (one timer per burst, Specs.SETTLE seconds), the first reading
-- after login only noted. Setting "specNotes".
-- ---------------------------------------------------------------------------------------------

Specs.SETTLE = 0.5
local heldNow          -- spell -> true: the specializations held at the last reading
local settling = false

local function HeldAll()
	local out = {}
	for _, list in pairs(Seed()) do
		for _, e in ipairs(list) do
			if Holds(e.spell) then out[e.spell] = true end
		end
	end
	return out
end

local function Note(text)
	local dialogs, show = rawget(_G, "StaticPopupDialogs"), rawget(_G, "StaticPopup_Show")
	if type(dialogs) == "table" and type(show) == "function" then
		dialogs.DAYLIGHTRECIPES_SPEC = dialogs.DAYLIGHTRECIPES_SPEC or {
			text = "%s", button1 = rawget(_G, "OKAY") or ns.L["OK"],
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		if pcall(show, "DAYLIGHTRECIPES_SPEC", text) then return end
	end
	if ns.Print then ns.Print(text) end
end

-- The held set read again: the notes for what changed since (their texts, for tests).
function Specs.Scan()
	settling = false
	local now = HeldAll()
	local was = heldNow
	heldNow = now
	if not was or ns.Get("specNotes") == false then return {} end
	local L = ns.L
	local texts = {}
	for spell in pairs(now) do
		if not was[spell] then
			texts[#texts + 1] = L["%s learned. Routes plan with its recipes where cheaper."]:format(ns.SpellName and ns.SpellName(spell) or tostring(spell))
		end
	end
	for spell in pairs(was) do
		if not now[spell] then
			texts[#texts + 1] = L["%s unlearned. Routes are back to regular recipes."]:format(ns.SpellName and ns.SpellName(spell) or tostring(spell))
		end
	end
	table.sort(texts)
	for _, t in ipairs(texts) do Note(t) end
	return texts
end

function Specs.Settle()
	if settling or not (C_Timer and C_Timer.After) then return end
	settling = true
	C_Timer.After(Specs.SETTLE, Specs.Scan)
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "LEARNED_SPELL_IN_SKILL_LINE", "SPELLS_CHANGED" }) do pcall(f.RegisterEvent, f, e) end
	f:SetScript("OnEvent", function() Specs.Settle() end)
end
