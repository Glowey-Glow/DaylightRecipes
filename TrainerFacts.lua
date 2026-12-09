-- What trainers really ask: learned in game, at the trainer's window.
-- The recipe data (ns.Trainers: spell -> { { npc, fee, skill }, ... }, set right in part by the data
-- addon's Data/Fixes.lua) can be wrong about the skill a trainer asks for a recipe, and some
-- recipes have trainers that disagree (80 at one, 105 at another): a wrong one says a recipe is
-- learned later (the Missing tab's Learnable Now, Glowey's Recipes: Profit's plan) or dearer than
-- it is. Each time a profession trainer's window opens or changes (TRAINER_SHOW, TRAINER_UPDATE),
-- the skill each of its recipes asks is read from the game, and its fee when it is the full price,
-- and kept for the whole account (DaylightRecipesDB.trainers, below). Every reader of a trainer row
-- goes through TF.Rows: a value learned at an NPC wins over the data for that NPC.
--
-- The game's side (Gethe/wow-ui-source, branch forever):
--   * TRAINER_SHOW, TRAINER_UPDATE: Blizzard_APIDocumentationGenerated/TrainerDocumentation.lua:63,69.
--   * GetNumTrainerServices, GetTrainerServiceInfo(i) -> name, type ("header" | "available" |
--     "unavailable" | "used"), ...: Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:460,469,618.
--   * GetTrainerServiceSkillReq(i) -> skill name, rank (the skill asked), met:
--     Blizzard_TrainerUI.lua:637-640 (TRAINER_REQ_SKILL_RANK "%s (%d)").
--   * GetTrainerServiceCost(i) -> copper, isProfession: Blizzard_TrainerUI.lua:692 (the price the
--     game asks you, reputation discount in).
--   * IsTradeskillTrainer(): Blizzard_TrainerUI.lua:871.
--   * The service's spell: Shop.lua's ServiceSpell (C_TooltipInfo.GetTrainerService,
--     TooltipInfoDocumentation.lua:1148, else the recipe's name), the same match as the trainer strip.
--   * The trainer: its NPC id from UnitGUID("npc") (UnitDocumentation.lua:1241: secret when the
--     unit's identity is restricted; then nothing is read, issecretvalue,
--     FrameScriptDocumentation.lua:287).
--   * Whether the price is the full one: UnitReaction("npc", "player") (UnitDocumentation.lua:2983)
--     is 4 or 5, Neutral or Friendly: no reputation discount (Calc.lua's DISCOUNT starts at 6,
--     Honored: the prices the account's characters paid show none at Friendly), and no Bartering
--     talent (Calc.Talents: it lowers vendor prices, and nothing says it leaves trainers alone).
--     Otherwise the skill alone is kept. The data's fees are full prices too (Data/Fixes.lua: "what a
--     trainer asks at Neutral"), so a kept fee is the data's kind of number; the pages take this
--     character's discount off both alike (Calc.Paid). Fees of "used" services (known already) are not kept: the game's
--     window doesn't show them (Blizzard_TrainerUI.lua:676-678).
--   * Nothing is read in a fight (InCombatLockdown, RestrictedActionsDocumentation.lua:45): none of
--     it is protected, but nothing here needs to run then; the next TRAINER_UPDATE reads it again.
--
-- What is kept, so it stays small: a recipe's row at an NPC only when it tells something the data
-- doesn't, namely
--   * its skill or full fee differs from the data's row for that NPC,
--   * the NPC isn't one of the data's trainers of the recipe at all, or
--   * the recipe is a split (the data's trainers of it ask different skills): there an agreeing
--     value counts too, as the fact that settles the split (below).
-- So at most one entry per data row that is wrong or split, plus the real trainers the data misses:
-- a few hundred entries at the very most, each { skill, fee, at }. A kept row seen again agreeing with
-- the data (a newer data addon set it right) and not a split is dropped.
--
-- Splits: trainers of one recipe ask the same skill as a rule (53 of the data's splits were the
-- "-25" error, Data/Fixes.lua, checked in game), so a split is most likely a wrong row, not a real
-- difference. Once a split recipe's skill has been read at any trainer, the lowest value read stands
-- in for the trainers not read yet whose data asks more: Where.Required and Where.TrainerRows then
-- count on it. It only ever lowers: a single trainer asking more never
-- raises another trainer's row (that one may well teach it lower, as its data says), only its own.
-- A recipe whose data trainers all agree is never guessed at from another trainer's reading.
local _, ns = ...
if not ns.ok then return end

local TF = {}
ns.TrainerFacts = TF

-- Bumped when what is kept changes: TF.Rows' answers and Where's are worked out again.
TF.version = 0

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

-- The account's book: npc id -> spell -> { skill = n, fee = copper or nil, at = time }.
-- (A table of its own in DaylightRecipesDB: no Store version step, an older Recipes never reads it.)
local function Book()
	local db = ns.Store and ns.Store.DB and ns.Store.DB()
	if type(db) ~= "table" then return nil end
	if type(db.trainers) ~= "table" then db.trainers = {} end
	return db.trainers
end

-- ---------------------------------------------------------------------------------------------
-- Reading the open trainer
-- ---------------------------------------------------------------------------------------------

-- The trainer's NPC id, or nil (a secret or missing GUID, or no creature).
local function TrainerNpc()
	if type(UnitGUID) ~= "function" then return nil end
	local ok, guid = pcall(UnitGUID, "npc")
	guid = ok and plain(guid) or nil
	if type(guid) ~= "string" then return nil end
	local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" then return nil end
	return tonumber(npc)
end

-- Whether GetTrainerServiceCost is the full price here (see the header).
local function FullPrice()
	if type(UnitReaction) ~= "function" then return false end
	local ok, reaction = pcall(UnitReaction, "npc", "player")
	reaction = ok and plain(reaction) or nil
	-- (Neutral or Friendly: no discount. Calc.lua's DISCOUNT starts at Honored, 6.)
	if reaction ~= 4 and reaction ~= 5 then return false end
	local Calc = ns.Calc
	if Calc and Calc.Talents then
		local okT, _, _, t = pcall(Calc.Talents)
		if not okT or type(t) ~= "table" or (t.barteringRank or 0) ~= 0 then return false end
	end
	return true
end

-- The data's row for `npc` of a recipe, and whether the data's trainers of it disagree.
local function DataRow(spell, npc)
	local list = ns.Trainers and ns.Trainers[spell]
	local row, first, split
	for _, rec in ipairs(type(list) == "table" and list or {}) do
		if type(rec) == "table" then
			if rec[1] == npc then row = rec end
			local req = rec[3]
			if type(req) == "number" then
				if first == nil then first = req elseif req ~= first then split = true end
			end
		end
	end
	return row, split == true
end

-- One service seen: true when what is kept changed.
local function Note(book, npc, spell, skill, fee)
	local row, split = DataRow(spell, npc)
	local mine = book[npc] and book[npc][spell]
	-- (A fee read at a discount says nothing: the full one read earlier stays.)
	if fee == nil and type(mine) == "table" then fee = mine.fee end
	if skill == nil and type(mine) == "table" then skill = mine.skill end
	if skill == nil and fee == nil then return false end
	local keep = split or not row
		or (skill ~= nil and skill ~= row[3])
		or (fee ~= nil and fee ~= row[2])
	if not keep then
		if mine == nil then return false end
		book[npc][spell] = nil
		if next(book[npc]) == nil then book[npc] = nil end
		return true
	end
	local changed = type(mine) ~= "table" or mine.skill ~= skill or mine.fee ~= fee
	book[npc] = book[npc] or {}
	book[npc][spell] = { skill = skill, fee = fee, at = time() }
	return changed
end

local function Changed()
	TF.version = TF.version + 1
	if ns.Where and ns.Where.ForgetTrainers then ns.Where.ForgetTrainers() end
	-- (The route keys on the store's version: worked out again.)
	if ns.Store and type(ns.Store.version) == "number" then ns.Store.version = ns.Store.version + 1 end
	if ns.ChangedSoon and ns.ShowingPlan and ns.ShowingPlan() then ns.ChangedSoon() end
end

-- Reads every service of the open trainer. True when what is kept changed.
function TF.Read()
	if InCombatLockdown and InCombatLockdown() then return false end
	if type(GetNumTrainerServices) ~= "function" or type(GetTrainerServiceInfo) ~= "function" then return false end
	if IsTradeskillTrainer and not IsTradeskillTrainer() then return false end
	local spellOf = ns.Shop and ns.Shop.ServiceSpell
	if not spellOf or not ns.Recipes then return false end
	local npc = TrainerNpc()
	if not npc then return false end
	local book = Book()
	if not book then return false end
	local full = FullPrice()
	local changed = false
	for i = 1, plain(GetNumTrainerServices()) or 0 do
		local name, kind = GetTrainerServiceInfo(i)
		name, kind = plain(name), plain(kind)
		if type(name) == "string" and kind ~= "header" then
			local spell = spellOf(i, name)
			if spell and ns.Recipes[spell] then
				local skill, fee
				if type(GetTrainerServiceSkillReq) == "function" then
					local what, rank = GetTrainerServiceSkillReq(i)
					what, rank = plain(what), plain(rank)
					if what ~= nil and type(rank) == "number" and rank > 0 then skill = rank end
				end
				if full and kind ~= "used" and type(GetTrainerServiceCost) == "function" then
					local copper = plain((GetTrainerServiceCost(i)))
					if type(copper) == "number" and copper >= 0 then fee = copper end
				end
				if Note(book, npc, spell, skill, fee) then changed = true end
			end
		end
	end
	if changed then Changed() end
	return changed
end

-- ---------------------------------------------------------------------------------------------
-- Using it
-- ---------------------------------------------------------------------------------------------

-- spell -> { [npc] = entry }, made from the book once per version.
local bySpell, bySpellAt
local rows, rowsAt = {}, nil

local function Index()
	if bySpell and bySpellAt == TF.version then return bySpell end
	bySpell, bySpellAt = {}, TF.version
	local book = Book()
	for npc, spells in pairs(book or {}) do
		if type(spells) == "table" then
			for spell, e in pairs(spells) do
				if type(e) == "table" and (type(e.skill) == "number" or type(e.fee) == "number") then
					bySpell[spell] = bySpell[spell] or {}
					bySpell[spell][npc] = e
				end
			end
		end
	end
	return bySpell
end

-- The learned entry of a recipe at an NPC, or nil.
function TF.Get(npc, spell)
	local seen = Index()[spell]
	return seen and seen[npc] or nil
end

-- A recipe's trainer rows with what was learned laid over the data's: { npc, fee, skill } as the
-- data's (copies; `learned` = true on a row read in game, `guessed` = true on one a split's reading
-- lowered), plus the trainers read in game the data doesn't name. The data's own list when nothing
-- was learned of the recipe; nil when there is neither.
function TF.Rows(spell)
	local list = ns.Trainers and ns.Trainers[spell]
	local seen = Index()[spell]
	if not seen then return list end
	if rowsAt ~= TF.version then rows, rowsAt = {}, TF.version end
	local out = rows[spell]
	if out then return out end
	out = {}
	local lowest, first, split, cheapest
	for _, e in pairs(seen) do
		if type(e.skill) == "number" and (not lowest or e.skill < lowest) then lowest = e.skill end
	end
	local named = {}
	for _, rec in ipairs(type(list) == "table" and list or {}) do
		if type(rec) == "table" then
			local req = rec[3]
			if type(req) == "number" then
				if first == nil then first = req elseif req ~= first then split = true end
			end
			if type(rec[2]) == "number" and (not cheapest or rec[2] < cheapest) then cheapest = rec[2] end
		end
	end
	for _, rec in ipairs(type(list) == "table" and list or {}) do
		if type(rec) == "table" then
			named[rec[1]] = true
			local e = seen[rec[1]]
			local copy = { rec[1], rec[2], rec[3] }
			if e then
				if type(e.skill) == "number" then copy[3] = e.skill end
				if type(e.fee) == "number" then copy[2] = e.fee end
				copy.learned = true
			end
			if (not e or type(e.skill) ~= "number") and split and lowest
				and type(copy[3]) == "number" and lowest < copy[3] then
				copy[3], copy.guessed = lowest, true
			end
			out[#out + 1] = copy
		end
	end
	-- (A trainer the data misses: its fee as read, else the data's cheapest as the best guess.)
	local extra = {}
	for npc in pairs(seen) do
		if not named[npc] then extra[#extra + 1] = npc end
	end
	table.sort(extra)
	for _, npc in ipairs(extra) do
		local e = seen[npc]
		out[#out + 1] = { npc, type(e.fee) == "number" and e.fee or cheapest, e.skill, learned = true }
	end
	rows[spell] = out
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Events: read once per burst of them, a moment later (TRAINER_UPDATE comes on every learn and
-- filter change)
-- ---------------------------------------------------------------------------------------------

local pending = false
local open = false
local f = CreateFrame("Frame")
for _, e in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED" }) do
	pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, event)
	if event == "TRAINER_CLOSED" then
		open = false
		return
	end
	if event == "TRAINER_SHOW" then open = true end
	if not open or pending then return end
	pending = true
	C_Timer.After(0, function()
		pending = false
		if not open then return end
		local ok, err = pcall(TF.Read)
		if not ok then geterrorhandler()(err) end
	end)
end)
