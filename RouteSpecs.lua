-- Profession specializations for the route: which ones a profession offers (from what skill and
-- level), which the character holds, the pick saved per character (chars[guid].route[line].specPicks,
-- group -> spell) and the rows a pick adds. A pick changes no step: the route stays the regular one
-- until the specialization is learned (then the held set changes, and so does the route's cache key).
-- Pure logic apart from reading the spellbook.
-- Ported from Professionally Lost's Engine/Specs.lua by PinnoWasHere (used with its author's
-- permission). SEED below is that file's own list (spells, groups, quests, skills, levels), kept here
-- in Recipes' code under the same permission: it carries no license of its own, so it is not in the
-- GPL data addon. The trainers that teach only a specialization's recipes are data (Glowey's
-- Recipes: Data's Data/Specs.lua, ns.SpecTrainers, GPL-3.0, from ForeverRecipes' Trainers). A
-- specialization's own recipes: ns.SpecRecipes when the data has it, else the recipes whose every
-- trainer teaches only that specialization (Specs.NeedOf); without the data addon, none.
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

-- What `e`'s quest asks to turn in: { { item, n } } (ns.SpecTurnIns, when the data has it).
function Specs.TurnIns(e)
	local t = ns.SpecTurnIns and ns.SpecTurnIns[e.spell]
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
-- from ns.SpecRecipes when the data has it, else from the trainers (ns.SpecTrainers): a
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
	for spec, list in pairs(type(ns.SpecRecipes) == "table" and ns.SpecRecipes or {}) do
		for _, id in ipairs(type(list) == "table" and list or {}) do Put(id, spec) end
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
					unlocks = #recipes, used = uses, turnIns = Specs.TurnIns(e) }
			end
			local opens = Specs.Point(line, group)
			out[#out + 1] = { group = group, state = picked and "picked" or "available", entry = picked,
				at = math.max(opens or skill or 0, skill or 0), opens = opens, level = Specs.Level(line, group), list = list }
		end
	end
	return out
end
