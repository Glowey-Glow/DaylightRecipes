-- What this character knows now: the one live reader of its professions (routes research
-- 2026-12-16, REPORT B6/B7/B8/B10, DESIGN 3.2).
--
-- The game's list, read as Forever's own professions book and window read it: GetProfessions()
-- answers 7 slots (prof1, prof2, archaeology, fishing, cooking, ... in Camelot; nil where none:
-- Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4, Blizzard_ProfessionsBook/Camelot/
-- Blizzard_ProfessionsBook.lua:21), each `if index` (:51) given to GetProfessionInfo(index): name,
-- texture, rank, maxRank, numSpells, spellOffset, skillLine (:55). Never ipairs: it stops at the
-- first empty slot (a character with no first primary profession).
--
--   Character.Lines()          { [line] = { rank, max, slot } } now (an empty read is never kept)
--   Character.Rank(line)       rank, max, or nil when the line isn't known now
--   Character.Has(line)        whether the line is known now
--   Character.Ready()          whether the game has given its list (a non-empty read): before that no
--                              line is called unlearned (the Queue's Unlearned Professions, Queue.lua)
--   Character.version          +1 whenever the list read differs from the last one
--   Character.Reconcile(event) the saved tables (chars[guid].prof/known/route: the alts' snapshot,
--                              Store.lua) brought to the list read now (below)
--   Character.Prune(line)      a line's saved skill, known recipes, route and craft cooldowns forgotten
--
-- The saved tables are the alts' view only: nothing that plans or draws for this character reads
-- them for "has / had" any more (Route.SkillOf, Skills, Route.All, Plan for Enchanting: RoutePlan.lua).
--
-- One dispatcher: this file listens for the profession events and tells the readers in a fixed order
-- (Dispatch, below), so no reader can run on an old answer of another's: the order the client gives
-- one event to several frames is not stated anywhere (REPORT section 8). Learn.lua, Tips.lua,
-- Craft.lua, WindowMenu.lua and Queue.lua keep their own listeners: they read the game's list
-- themselves and keep nothing of another reader's.
local _, ns = ...

local C = { version = 0 }
ns.Character = C

local SLOTS = 7
local lines       -- the last non-empty read; nil = read again at the next ask
local readKey     -- the last read in a few characters (C.version moves when it differs)

-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return lines, readKey end, function(a, b) lines, readKey = a, b end)
end

local function Plain(v)
	local secret = rawget(_G, "issecretvalue")
	if secret and secret(v) then return nil end
	return v
end

-- The game's list now: { [line] = { rank, max, slot } }, empty when it gives none.
local function Read()
	if ns.Sim and ns.Sim.In() then return ns.Sim.Lines() end   -- (a tour's sample)
	local out = {}
	if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return out end
	local list = { GetProfessions() }
	for slot = 1, SLOTS do
		local index = Plain(list[slot])
		if index then
			local ok, _, _, rank, max, _, _, line = pcall(GetProfessionInfo, index)
			rank, max, line = Plain(rank), Plain(max), Plain(line)
			if ok and type(line) == "number" then
				out[line] = { rank = tonumber(rank) or 0, max = tonumber(max) or 0, slot = slot }
			end
		end
	end
	return out
end

local function Key(t)
	local list = {}
	for line, p in pairs(t) do list[#list + 1] = line .. ":" .. p.rank .. "/" .. p.max end
	table.sort(list)
	return table.concat(list, ",")
end

-- (An empty read is answered but never kept: the next ask reads again, so a list the game hadn't
-- yet at login never sticks. DESIGN 3.2: an empty read plans nothing and prunes nothing.)
function C.Lines()
	if lines then return lines end
	local now = Read()
	if not next(now) then return now end
	lines = now
	local key = Key(now)
	if key ~= readKey then
		readKey = key
		C.version = C.version + 1
	end
	return lines
end

-- Poisons (40) is a rogue's class skill, never in GetProfessions' list: WindowMenu.lua reads it
-- (Menu.HasPoisons: the class and its spell; Menu.PoisonsRank: the open window's, the book's call,
-- else the saved one), as before this file.
local POISONS = 40
local function Menu() local m = rawget(ns, "WinMenu") return type(m) == "table" and m or nil end

function C.Rank(line)
	if line == POISONS then
		local m = Menu()
		if not (m and m.HasPoisons and m.HasPoisons() and m.PoisonsRank) then return nil end
		return m.PoisonsRank()
	end
	local p = C.Lines()[line]
	if not p then return nil end
	return p.rank, p.max
end

function C.Has(line)
	if line == POISONS then
		local m = Menu()
		return m ~= nil and m.HasPoisons ~= nil and m.HasPoisons() == true
	end
	return C.Lines()[line] ~= nil
end

-- (Before the game gives its list, at loading, nothing is unlearned: DESIGN 3.2, "not ready" plans
-- nothing and hides nothing.)
function C.Ready()
	return next(C.Lines()) ~= nil
end

-- The next ask reads the game's list again.
function C.Forget()
	lines = nil
end

local function Char()
	return ns.Store and ns.Store.Char and ns.Store.Char() or nil
end

-- A profession this character no longer has: its saved skill, known recipes and route go (the
-- alts' view, the trainer's strip, the kept routes). Store.ForgetProfession comes here.
function C.Prune(line)
	local c = Char()
	if not c or not line then return end
	if type(c.prof) == "table" then c.prof[line] = nil end
	if type(c.known) == "table" then c.known[line] = nil end
	if type(c.route) == "table" then c.route[line] = nil end
	-- (Its only one: the game's list is empty then, and Store.SaveGathering drops nothing for an empty list.)
	if type(c.gather) == "table" then c.gather[line] = nil end
	-- (Its craft cooldowns, Cooldowns.lua's. One saved without its profession stays: nothing says whose it is.)
	for spell, e in pairs(type(c.cooldowns) == "table" and c.cooldowns or {}) do
		if type(e) == "table" and e.line == line then c.cooldowns[spell] = nil end
	end
	local St = ns.Store
	if St and type(St.version) == "number" then St.version = St.version + 1 end
end

-- The saved tables brought to the game's list (DESIGN 3.2):
-- - every profession with recipes in the list is saved with its rank and cap now (one never opened
--   gets a record; a skill or cap moved with its window shut is brought up to date);
-- - a saved line the list lacks is pruned only when a second, later read on a DIFFERENT event lacks
--   it too (a list read mid-change, a loading screen's, can lack a line for one read); a line seen
--   again in between is no longer pending. The pending marks are kept in memory only;
-- - an empty read changes nothing.
local missing = {}   -- [line] = the event of the read that first lacked it
function C.Reconcile(event)
	C.Forget()
	local now = C.Lines()
	if not next(now) then return end
	local c = Char()
	if not c then return end
	if type(c.prof) ~= "table" then c.prof = {} end
	local recipeLines = ns.LINES
	for line, p in pairs(now) do
		missing[line] = nil
		if not recipeLines or recipeLines[line] then
			local saved = c.prof[line]
			if type(saved) ~= "table" then
				saved = {}
				c.prof[line] = saved
			end
			saved.skill, saved.max = p.rank, p.max
			-- (When this snapshot was read: the alts' view says how old it is. DESIGN 7, step 2.)
			saved.at = time()
		end
	end
	local gone = {}
	for line in pairs(c.prof) do
		if not now[line] and line ~= POISONS then
			local first = missing[line]
			if first and first ~= event then
				gone[#gone + 1] = line
			elseif not first then
				missing[line] = event or "?"
			end
		end
	end
	for _, line in ipairs(gone) do
		missing[line] = nil
		C.Prune(line)
	end
end

-- ---------------------------------------------------------------------------------------------
-- The dispatcher: one listener, the readers told in a fixed order (DESIGN 3.1)
-- ---------------------------------------------------------------------------------------------

local EVENTS = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW" }
C.EVENTS = EVENTS

-- (Each reader's error is caught, so the rest still hear the change, and handed to the game's error
-- handler, so BugSack shows it: as DataLink.lua's TellGather does.)
local function Call(t, name, ...)
	local fn = t and t[name]
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if not ok and geterrorhandler then geterrorhandler()(err) end
end

function C.Dispatch(event)
	local before = C.version
	-- 1. this file's read and the saved snapshot
	C.Reconcile(event)
	local changed = C.version ~= before
	-- 2. the capability answers (Can.lua), 3. the gathering skills and their kept answers
	Call(ns.Can, "Forget")
	Call(ns.Gathering, "LinesChanged")
	-- 4. the kept routes (a solve waits for the next page that asks), 5. the map's pins
	if event == "SKILL_LINES_CHANGED" or changed then Call(ns.Route, "Forget", event) end
	if event == "SKILL_LINES_CHANGED" then Call(ns.GatherMap, "LinesChanged") end
end

if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end
	f:SetScript("OnEvent", function(_, event) C.Dispatch(event) end)
end
