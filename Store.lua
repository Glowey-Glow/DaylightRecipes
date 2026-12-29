-- What Glowey's Recipes keeps between sessions, for every character on the account: professions and
-- their skill, the recipes each knows, and what each holds (bags, bank, mail, and what was bought
-- at the Auction House since the mailbox was last read), plus the bank tabs
-- the whole account shares and what vendors you've visited sell. Everything is read when the game
-- says it changed (a bag change settled, the bank or mailbox open, a merchant open), a moment
-- later and once, never on a timer. Nothing needs another addon.
local _, ns = ...
if not ns.ok then return end

local Store = {}
ns.Store = Store

-- Bumped after every read of bags, bank, mail or a merchant: the route keys what it holds on it.
Store.version = 0

-- 2: prices and vendors kept by rules key (db.books), the old "Realm-Faction" tables (db.prices,
-- db.vendors) left as they were. An older version of the plugin reading this file sets the number
-- back to 1 and goes on with the old tables, which are all still there for it. (A number above this
-- one is a later version's: left as it is, with no step run.)
local DB_VERSION = 2
-- (db.trainers, what trainers were seen asking in game, is TrainerFacts.lua's: a table of its own
-- that an older version never reads, so it needs no step of the version.)

-- ---------------------------------------------------------------------------------------------
-- Which server: the rules key
-- ---------------------------------------------------------------------------------------------
-- Forever has no realms to trade on: each set of rules (PvE, PvP, RP, RPvP, Hardcore) is one
-- server in a region, its many numbered realms ("CAMWOW US1 Realm 5 PvE", "CAMWOW US2 Realm 2
-- PvP") sharing one Auction House that both factions use (Daylight UI's own Auction House keys its
-- prices the same way, DaylightUI_AuctionHouse\Ruleset.lua:1-7, and its alt lists take every realm
-- of a ruleset as one, DaylightUI\Alts.lua:26-41). And since 2026-11-20 the game gives no realm
-- name at all here (GetRealmName() is ""), so a realm can't be the key any more.
-- The rules key is "<Region>-<Rules>", "US-PvP": the region from GetCurrentRegion()
-- (LocaleDocumentation.lua:40), the rules from the game's own rules for this character
-- (C_GameRules.IsGameRuleActive, GameRulesDocumentation.lua:225-238, of Enum.GameRule's
-- HardcoreRuleset, PvPRuleset and RPRuleset), asked only where the game runs without trading
-- realms (RegionalUniqueNamesEnabled(), UnitDocumentation.lua:536-543). The same facts, read the
-- same way, as Daylight UI's ns.Ruleset.Key(), so the two agree wherever both answer; nothing of
-- Daylight UI is needed for it. Where the game can't say (rules not known yet early in a login),
-- the key this character was last saved with stands in, then the rules word in its saved realm
-- name. A client that still has trading realms gets "<Region>-<Realm Name>", as Daylight UI's.
--
-- Prices are kept per rules key (one Auction House for both factions); the vendors you've seen
-- per rules key and faction (who sells to you, and for how much, hangs on your side); alts are
-- the account's other characters of the same rules key and faction.

-- The game's facts are read by GloweyLib's AH.lua (AH.Region, AH.Rules, AH.HouseKey), the same way
-- this file read them before.

-- The region's two letters, nil when the game doesn't say.
function Store.Region() return ns.AH.Region() end

-- The rules word in a realm's name: "CAMWOW US1 Realm 5 PvE" gives "PvE". nil with none.
local function RulesWord(realm)
	if type(realm) ~= "string" or realm == "" then return nil end
	local s = " " .. realm:lower():gsub("[^%a]+", " ") .. " "
	if s:find(" hardcore ", 1, true) then return "Hardcore" end
	if s:find(" rppvp ", 1, true) or s:find(" rpvp ", 1, true) or s:find(" rp pvp ", 1, true) then return "RPvP" end
	if s:find(" pvp ", 1, true) then return "PvP" end
	if s:find(" pve ", 1, true) then return "PvE" end
	if s:find(" rp ", 1, true) then return "RP" end
	return nil
end
Store.RulesWord = RulesWord

-- The rules key of a saved character, from what's saved alone: the key it was last seen with,
-- else the rules word of its realm name (in this region: an account's characters are one
-- region's), else, on a client with trading realms, its realm. nil when nothing says.
local function RulesOf(c, region)
	if type(c) ~= "table" then return nil end
	if type(c.rules) == "string" and c.rules ~= "" then return c.rules end
	region = region or Store.Region()
	if not region then return nil end
	local word = RulesWord(c.realm)
	if word then return region .. "-" .. word end
	return nil
end
Store.RulesOf = RulesOf


-- On 2026-11-20 the game stopped giving realm names on this client (GetRealmName() is "";
-- Daylight UI 2.1.2 DB.lua:226-238), so the prices and vendors kept under "Realm-Faction"
-- (Store.RealmKey) went on under "-H" and "-A" and the ones seen before looked gone. RealmKey now
-- falls back on the realm a character was first saved under (Store.Realm), which brings the old
-- ones back; this brings what was seen meanwhile along. A "-Faction" book is copied into a realm's
-- when the characters of that faction seen since its oldest entry (their bags, bank or mail read
-- no earlier) are all of one realm, so it is known whose it is: an entry the realm's book lacks,
-- or has an older price or a dearer vendor of, is taken. Once per book, at the first load after the update, before this
-- session reads anything. With more than one realm to choose from, or a character that has no
-- realm saved (its own book is "-Faction"), nothing is copied. Nothing is deleted: the "-Faction"
-- book stays as it is.
local function AdoptBare(db)
	if type(db.prices) ~= "table" or type(db.vendors) ~= "table" or type(db.chars) ~= "table" then return end
	local done = type(db.bareAdopted) == "table" and db.bareAdopted or {}
	for _, faction in ipairs({ "H", "A" }) do
		local bare = "-" .. faction
		local book, shop = db.prices[bare], db.vendors[bare]
		local items = type(book) == "table" and type(book.items) == "table" and book.items or nil
		if type(shop) ~= "table" then shop = nil end
		local oldest
		for _, row in pairs(items or {}) do
			local t = type(row) == "table" and tonumber(row.t)
			if t and (not oldest or t < oldest) then oldest = t end
		end
		for _, row in pairs(shop or {}) do
			local t = type(row) == "table" and tonumber(row.at)
			if t and (not oldest or t < oldest) then oldest = t end
		end
		if oldest and not done[bare] then
			local realm, several = nil, false
			for _, c in pairs(db.chars) do
				if type(c) == "table" and c.faction == faction then
					local seen = math.max(tonumber(c.bagsAt) or 0, tonumber(c.bankAt) or 0, tonumber(c.mailAt) or 0)
					local r = type(c.realm) == "string" and c.realm or ""
					if r == "" then
						several = true
					elseif seen >= oldest then
						if realm and realm ~= r then several = true end
						realm = r
					end
				end
			end
			if realm and not several then
				local key = realm .. bare
				if items then
					local into = type(db.prices[key]) == "table" and db.prices[key] or { items = {} }
					db.prices[key] = into
					if type(into.items) ~= "table" then into.items = {} end
					for itemID, row in pairs(items) do
						local have = into.items[itemID]
						if type(row) == "table" and (type(have) ~= "table" or (tonumber(have.t) or 0) < (tonumber(row.t) or 0)) then
							local copy = {}
							for k, v in pairs(row) do copy[k] = v end
							into.items[itemID] = copy
						end
					end
					if tonumber(book.scanned) and (tonumber(into.scanned) or 0) < book.scanned then into.scanned = book.scanned end
				end
				if shop then
					local into = type(db.vendors[key]) == "table" and db.vendors[key] or {}
					db.vendors[key] = into
					for itemID, row in pairs(shop) do
						local have = into[itemID]
						-- (The cheaper vendor stays, as when one is read.)
						if type(row) == "table" and (type(have) ~= "table" or (tonumber(row.unit) or math.huge) <= (tonumber(have.unit) or math.huge)) then
							local copy = {}
							for k, v in pairs(row) do copy[k] = v end
							into[itemID] = copy
						end
					end
				end
			end
			done[bare] = time()
			db.bareAdopted = done
		end
	end
end

local adoptedIn       -- the saved table AdoptBare has gone through this session

-- The books move from "Realm-Faction" (db.prices, db.vendors) to the rules key (db.books.prices
-- [rules], db.books.vendors[rules-Faction]). Each old book goes to the rules key its characters
-- belong to, decided by what's saved: for "Realm-F", the rules word in the realm's name and the
-- rules keys of the characters saved on that realm; for a bare "-F" (written since the game
-- stopped naming realms), the rules keys of that faction's characters seen since its oldest
-- entry (bags, bank or mail read no earlier). One answer, and all of it agreeing: the book is
-- merged in, a newer price winning and a cheaper vendor staying. No answer, or two: it stays
-- where it is and is still read by the characters it was written by (OldKey). Nothing is deleted
-- or changed in the old tables: db.migrated[old key] = { to, at } says where a book went.
-- Run while db.version isn't up to this one (the first load, and again after an older version of the
-- plugin, which sets it back and goes on writing the old tables: what it wrote is merged then).
-- Merging twice changes nothing.
local function MergePrices(into, from)
	if type(into.items) ~= "table" then into.items = {} end
	for itemID, row in pairs(type(from.items) == "table" and from.items or {}) do
		local have = into.items[itemID]
		if type(row) == "table" and (type(have) ~= "table" or (tonumber(have.t) or 0) < (tonumber(row.t) or 0)) then
			local copy = {}
			for k, v in pairs(row) do copy[k] = v end
			into.items[itemID] = copy
		end
	end
	if tonumber(from.scanned) and (tonumber(into.scanned) or 0) < from.scanned then into.scanned = from.scanned end
end

local function MergeVendors(into, from)
	for itemID, row in pairs(from) do
		local have = into[itemID]
		-- (The cheaper vendor stays, as when one is read; of two as cheap, the later sighting.)
		if type(row) == "table" then
			local mine, theirs = type(have) == "table" and tonumber(have.unit) or math.huge, tonumber(row.unit) or math.huge
			if theirs < mine or (theirs == mine and (tonumber(row.at) or 0) > (type(have) == "table" and tonumber(have.at) or 0)) then
				local copy = {}
				for k, v in pairs(row) do copy[k] = v end
				into[itemID] = copy
			end
		end
	end
end

-- Where an old book belongs: its rules key, or nil when what's saved doesn't say, or says two.
local function Belongs(db, realm, faction, region)
	local found, several = nil, false
	local function say(key)
		if not key then return end
		if found and found ~= key then several = true end
		found = key
	end
	if realm ~= "" then
		local word = RulesWord(realm)
		say(word and (region .. "-" .. word) or nil)
		for _, c in pairs(db.chars) do
			if type(c) == "table" and c.realm == realm then say(RulesOf(c, region)) end
		end
	else
		local oldest
		local book, shop = db.prices[realm .. "-" .. faction], db.vendors[realm .. "-" .. faction]
		for _, row in pairs(type(book) == "table" and type(book.items) == "table" and book.items or {}) do
			local t = type(row) == "table" and tonumber(row.t)
			if t and (not oldest or t < oldest) then oldest = t end
		end
		for _, row in pairs(type(shop) == "table" and shop or {}) do
			local t = type(row) == "table" and tonumber(row.at)
			if t and (not oldest or t < oldest) then oldest = t end
		end
		if not oldest then return nil end
		for _, c in pairs(db.chars) do
			if type(c) == "table" and c.faction == faction then
				local seen = math.max(tonumber(c.bagsAt) or 0, tonumber(c.bankAt) or 0, tonumber(c.mailAt) or 0)
				if seen >= oldest then
					local key = RulesOf(c, region)
					-- (Someone seen since whose rules nothing says: it may be theirs.)
					if not key then several = true end
					say(key)
				end
			end
		end
	end
	if several then return nil end
	return found
end

-- True when it ran (the region known), so the version can be set.
local function Migrate(db)
	local region = Store.Region()
	if not region then return false end
	db.books = type(db.books) == "table" and db.books or {}
	local books = db.books
	books.prices = type(books.prices) == "table" and books.prices or {}
	books.vendors = type(books.vendors) == "table" and books.vendors or {}
	db.migrated = type(db.migrated) == "table" and db.migrated or {}
	local olds = {}
	for key in pairs(db.prices) do olds[key] = true end
	for key in pairs(db.vendors) do olds[key] = true end
	for old in pairs(olds) do
		local realm, faction = tostring(old):match("^(.*)%-([HA])$")
		local to = realm and Belongs(db, realm, faction, region) or nil
		-- (A book that went somewhere once goes there again: what was decided stands.)
		local was = type(db.migrated[old]) == "table" and db.migrated[old].to or nil
		if was then to = was end
		if to then
			local book, shop = db.prices[old], db.vendors[old]
			if type(book) == "table" then
				local into = type(books.prices[to]) == "table" and books.prices[to] or { items = {} }
				books.prices[to] = into
				MergePrices(into, book)
			end
			if type(shop) == "table" then
				local key = to .. "-" .. faction
				local into = type(books.vendors[key]) == "table" and books.vendors[key] or {}
				books.vendors[key] = into
				MergeVendors(into, shop)
			end
			db.migrated[old] = { to = to, at = was and db.migrated[old].at or time() }
		end
	end
	return true
end

-- t[key], an empty table put there when it's missing or something else.
local function Part(t, key)
	if type(t[key]) ~= "table" then t[key] = {} end
	return t[key]
end

-- The tables all of this file reads, whatever the version says: a damaged or missing one starts
-- empty, all the others stay as they are (nothing at all is written into a good file).
local CHAR_PARTS = { "prof", "known", "bags", "bank", "mail" }
local checkedIn       -- the saved table Repair has gone through this session
local function Repair(db)
	Part(db, "vendors")
	Part(db, "prices")
	Part(db, "migrated")
	local books = Part(db, "books")
	Part(books, "prices")
	Part(books, "vendors")
	local account = Part(db, "account")
	if account.bank ~= nil then Part(account, "bank") end
	local chars = Part(db, "chars")
	for guid, c in pairs(chars) do
		if type(c) == "table" then
			for _, key in ipairs(CHAR_PARTS) do Part(c, key) end
		else
			chars[guid] = nil     -- (made anew when that character is next on: Store.Char)
		end
	end
end

local function DB()
	local db = _G.DaylightRecipesDB
	if type(db) ~= "table" then
		db = {}
		_G.DaylightRecipesDB = db
	end
	if checkedIn ~= db then
		checkedIn = db
		Repair(db)
	end
	if db.version ~= DB_VERSION and not (type(db.version) == "number" and db.version > DB_VERSION) then
		if adoptedIn ~= db then
			adoptedIn = db
			AdoptBare(db)
		end
		-- (With the region not known yet, the old books are gone through at the next ask.)
		if Migrate(db) then db.version = DB_VERSION end
	end
	return db
end
Store.DB = DB

local me              -- this character's GUID
local function Me()
	if not me then me = UnitGUID("player") end
	return me
end

-- This character's name in full: on this client UnitName's second value is a last name, and
-- characters can share a first name ("Aria Brightwater", "Aria Stonefield"). Nil while the game hides
-- it (a secret value).
local function FullName()
	local first, last = UnitName("player")
	local secret = rawget(_G, "issecretvalue")
	if type(first) ~= "string" or (secret and secret(first)) or first == "" then return nil end
	if type(last) == "string" and not (secret and secret(last)) and last ~= "" then return first .. " " .. last end
	return first
end

-- This character's record (made the first time it's asked for).
-- (Asked many times a draw: its name, realm and rules are filled in once a session, and again
-- when the game's rules come in or change (the events below clear `filled`).)
local filled          -- the record filled in this session
local keptRules
function Store.Char()
	local guid = Me()
	if not guid then return nil end
	local chars = DB().chars
	local c = chars[guid]
	if not c then
		c = { prof = {}, known = {}, bags = {}, bank = {}, mail = {} }
		chars[guid] = c
	end
	if filled == c then return c end
	-- (The realm it was first seen on. The game may give none, "": then the one saved stays.)
	local realm = GetRealmName and GetRealmName()
	if type(realm) ~= "string" or realm == "" then realm = nil end
	if realm and (c.realm == nil or c.realm == "") then c.realm = realm end
	local full = FullName()
	if not c.named then
		c.name = full or c.name
		c.realm = realm or c.realm
		c.faction = ns.Faction()
		c.class = select(2, UnitClass("player"))
		c.named = true
	elseif full and c.name ~= full then
		-- (A record saved with the first name alone, before 4.0.0: its full name from now on.)
		c.name = full
		Store.version = Store.version + 1
	end
	-- (The rules key it plays under, whenever the game says: what its alts and books go by. Once
	-- the game has said, the record is filled for the session.)
	local rules = keptRules or Store.LiveRules()
	if rules then
		c.rules = rules
		filled = c
	end
	return c
end

-- The rules key as the game gives it right now ("US-PvP"; "US-Realm Name" on a client with
-- trading realms), nil while it can't say.
function Store.LiveRules() return ns.AH.Rules() end

-- This character's rules key: the game's (kept), else Daylight UI's Auction House's own key or the
-- game's now (AH.HouseKey: the two read the same facts the same way, so they agree), else the one
-- it was last saved with, else the rules word of its saved realm. nil when none of those says (a
-- character never seen, the game's rules not in yet): then the old "Realm-Faction" books are used
-- meanwhile (Store.RealmKey).
-- (keptRules, above: the game's answer, kept from login on, asked again when the rules change.)
function Store.RulesKey()
	if keptRules then return keptRules end
	local guid = Me()
	local c = guid and DB().chars[guid]
	return ns.AH.HouseKey(RulesOf(c))
end

-- This character's realm: the game's name for it, else (since 2026-11-20 the game gives none on
-- this client: GetRealmName() is "") the one the character was first saved under, else "".
function Store.Realm()
	local realm = GetRealmName and GetRealmName()
	if type(realm) == "string" and realm ~= "" then return realm end
	local guid = Me()
	local c = guid and DB().chars[guid]
	realm = type(c) == "table" and c.realm
	return type(realm) == "string" and realm or ""
end

-- The old key of this character's books, "Realm-Faction" ("-H" with no realm known). (Read for
-- every price: kept once a realm is known, until the next login, rules or faction event below.)
local oldKey
local function OldKey()
	if oldKey then return oldKey end
	local realm = Store.Realm()
	local key = realm .. "-" .. ns.Faction()
	if realm ~= "" then oldKey = key end
	return key
end

-- The key of this character's Auction House: its rules key (one house for both factions), or,
-- while that isn't known, the old "Realm-Faction". What's kept for a session by Auction House
-- (Prices' price steps) goes by it. (The name is from when a realm and faction shared one.)
function Store.RealmKey()
	return Store.RulesKey() or OldKey()
end

-- This character's price book ({ items = { [itemID] = { p, t, q } }, scanned }), made when there
-- is none: the rules key's, or the old "Realm-Faction" one while the rules aren't known.
function Store.PriceBook()
	local db = DB()
	local rules = Store.RulesKey()
	local shelf, key = db.prices, OldKey()
	if rules and type(db.books) == "table" then shelf, key = db.books.prices, rules end
	local book = shelf[key]
	if type(book) ~= "table" then
		book = { items = {} }
		shelf[key] = book
	end
	if type(book.items) ~= "table" then book.items = {} end
	return book
end

-- The old "Realm-Faction" price book this character wrote and nobody could place (it wasn't
-- merged into a rules key's): read beside the rules key's own. nil when there is none, or when
-- the old book is the one in use anyway.
function Store.OldPriceBook()
	local db = DB()
	if not Store.RulesKey() then return nil end
	local key = OldKey()
	if type(db.migrated) == "table" and db.migrated[key] then return nil end
	local book = db.prices[key]
	return type(book) == "table" and type(book.items) == "table" and book or nil
end

-- The price history of an Auction House (Prices.lua's): DaylightRecipesDB.books.<shelf>[house]
-- (shelf "history" when not said; Prices' "sighted" beside it), house this character's rules key
-- when not said (else the old "Realm-Faction" key while that isn't known). Made when there is none.
function Store.HistoryBook(house, shelf)
	local db = DB()
	db.books = type(db.books) == "table" and db.books or {}
	local name = shelf or "history"
	local books = type(db.books[name]) == "table" and db.books[name] or {}
	db.books[name] = books
	local key = house or Store.RealmKey()
	local book = books[key]
	if type(book) ~= "table" then
		book = {}
		books[key] = book
	end
	return book
end

-- A table of this character's (chars[guid][key]), or the account's (DaylightRecipesDB[key]) when
-- `account`: made when there is none (or it isn't a table). nil while the character isn't known.
-- For a module's own saved data (the route's: Store.Slot("route")).
function Store.Slot(key, account)
	if type(key) ~= "string" or key == "" then return nil end
	local owner
	if account then
		owner = DB()
	else
		owner = Store.Char()
		if not owner then return nil end
	end
	local t = owner[key]
	if type(t) ~= "table" then
		t = {}
		owner[key] = t
	end
	return t
end

-- The same two for the vendors seen ({ [itemID] = { unit, who, map, x, y, at } }): kept by rules
-- key and faction.
local function VendorBook(make)
	local db = DB()
	local rules = Store.RulesKey()
	local shelf, key = db.vendors, OldKey()
	if rules and type(db.books) == "table" then shelf, key = db.books.vendors, rules .. "-" .. ns.Faction() end
	local book = shelf[key]
	if type(book) ~= "table" and make then
		book = {}
		shelf[key] = book
	end
	return type(book) == "table" and book or nil
end

local function OldVendorBook()
	local db = DB()
	if not Store.RulesKey() then return nil end
	local key = OldKey()
	if type(db.migrated) == "table" and db.migrated[key] then return nil end
	local book = db.vendors[key]
	return type(book) == "table" and book or nil
end

-- ---------------------------------------------------------------------------------------------
-- Professions and known recipes (from Core and Where as they read them)
-- ---------------------------------------------------------------------------------------------

function Store.SaveProfession(line, skill, max)
	if not line then return end
	local c = Store.Char()
	if not c then return end
	c.prof[line] = { skill = skill or 0, max = max or 0, at = time() }
end

-- This character's gathering professions (Herbalism, Mining, Skinning, Fishing), for its alts'
-- view of it (the Professions page's Character picker): c.gather = { [line] = { skill, max } },
-- read from the game's own list as its professions book reads it (GetProfessions, then
-- GetProfessionInfo's rank, max rank and skill line: Blizzard_ProfessionsBook/Camelot/
-- Blizzard_ProfessionsBook.lua:21, 55). SaveProfession keeps only the professions with recipes,
-- and only once their window opens: gathering ones never had a record. Called at login and on
-- SKILL_LINES_CHANGED (Core.lua).
local GATHER_LINES = { [182] = true, [186] = true, [393] = true, [356] = true }
Store.GATHER_LINES = GATHER_LINES
function Store.SaveGathering()
	local c = Store.Char()
	if not c or type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return end
	local list = { GetProfessions() }
	local now, any = {}, false
	for i = 1, 7 do
		local index = list[i]
		if index then
			local ok, _, _, rank, max, _, _, line = pcall(GetProfessionInfo, index)
			if ok and type(line) == "number" then
				any = true
				if GATHER_LINES[line] then
					-- (at: when it was read, for the alts' view: "As of 3 days ago".)
					now[line] = { skill = tonumber(rank) or 0, max = tonumber(max) or 0, at = time() }
				end
			end
		end
	end
	-- (An empty list may be one the game hasn't filled yet: what was saved stays. The only one unlearned:
	-- Store.ForgetProfession.)
	-- (Nothing saved and an empty list: no gathering skill until the game says one, so the alts' view doesn't ask
	-- for a login that has been. SKILL_LINES_CHANGED reads a list that came late.)
	if any or type(c.gather) ~= "table" then c.gather = now end
end

-- This character's level, for its alts' view (a zone's levels against it: Gathering's G.ZoneFor): c.level. At login,
-- and PLAYER_LEVEL_UP's own payload (below). Anything but a level (secret, 0) changes nothing; nor does the same one.
function Store.SaveLevel(level)
	local secret = rawget(_G, "issecretvalue")
	if secret and secret(level) then return end
	if type(level) ~= "number" or level < 1 then return end
	local c = Store.Char()
	if not c or c.level == level then return end
	c.level = level
	Store.version = Store.version + 1
end

-- A profession this character unlearned: its skill and known recipes are forgotten (its alts' view
-- and the trainer's strip read them).
-- (Character.Prune since 2026-12-16: its route goes with it.)
function Store.ForgetProfession(line)
	local Ch = ns.Character
	if Ch and Ch.Prune then return Ch.Prune(line) end
	local c = Store.Char()
	if not c or not line then return end
	if type(c.prof) == "table" then c.prof[line] = nil end
	if type(c.known) == "table" then c.known[line] = nil end
	if type(c.gather) == "table" then c.gather[line] = nil end
	Store.version = Store.version + 1
end

-- The saved professions brought to the game's list now (Character.Reconcile: lines added, skills
-- and caps updated, a line pruned only on a second read on another event).
function Store.ReconcileProfessions(event)
	local Ch = ns.Character
	if Ch and Ch.Reconcile then Ch.Reconcile(event) end
end

-- set: spell -> true, every recipe of `line` this character knows.
function Store.SaveKnown(line, set)
	if not line or type(set) ~= "table" then return end
	local c = Store.Char()
	if not c then return end
	-- (Only this profession's: a list read just as the window switched profession can hold the
	-- other one's.)
	local copy = {}
	for spell in pairs(set) do
		local data = ns.Recipes and ns.Recipes[spell]
		if data and data[1] == line then copy[spell] = true end
	end
	c.known[line] = copy
	Store.version = Store.version + 1
end

-- The account's other characters you can mail: the same rules key (every numbered realm of a
-- set of rules is one server) and faction. guid -> record. While this character's rules key
-- isn't known: the ones saved on its realm, as before; a character whose rules nothing says is
-- nobody's alt.
local alts, altsAt, altsKey
-- (A tour's sample has its own: Modules/TourSample.lua.)
if ns.Sim then
	ns.Sim.Keep(function() return checkedIn, adoptedIn, filled, alts, altsAt, altsKey end,
		function(a, b, c, d, e, f) checkedIn, adoptedIn, filled, alts, altsAt, altsKey = a, b, c, d, e, f end)
end
function Store.Alts()
	local rules = Store.RulesKey()
	if alts and altsAt == Store.version and altsKey == rules then return alts end
	local out = {}
	local guid = Me()
	local realm, faction = Store.Realm(), ns.Faction()
	local region = Store.Region()
	for g, c in pairs(DB().chars) do
		if g ~= guid and type(c) == "table" and c.faction == faction then
			if rules then
				if RulesOf(c, region) == rules then out[g] = c end
			elseif realm ~= "" and c.realm == realm then
				out[g] = c
			end
		end
	end
	alts, altsAt, altsKey = out, Store.version, rules
	return out
end

-- The characters on the account who know a recipe: { name, ... } (this one included, unless
-- `others`: then only your other characters), each in its class color when `colored`.
function Store.WhoKnows(spell, colored, others)
	local data = ns.Recipes and ns.Recipes[spell]
	local line = data and data[1]
	if not line then return {} end
	local out = {}
	local self = others and Me() or nil
	for guid, c in pairs(DB().chars) do
		local set = type(c) == "table" and c.known and c.known[line]
		if set and set[spell] and c.name and not (self and guid == self) then out[#out + 1] = c end
	end
	table.sort(out, function(a, b) return ns.NameLess(a.name, b.name) end)
	for i, c in ipairs(out) do
		out[i] = colored and ns.Learn and ns.Learn.ClassName(c) or c.name
	end
	return out
end

-- ---------------------------------------------------------------------------------------------
-- What's held: bags, bank, mail
-- ---------------------------------------------------------------------------------------------

local function ReadBag(bag, into)
	local get = C_Container and C_Container.GetContainerNumSlots
	local info = C_Container and C_Container.GetContainerItemInfo
	if not get or not info then return end
	local slots = get(bag) or 0
	for slot = 1, slots do
		local item = info(bag, slot)
		-- (Bound items count too: a soulbound reagent is still yours to use.)
		if item and item.itemID then
			into[item.itemID] = (into[item.itemID] or 0) + (item.stackCount or 1)
		end
	end
end

-- Whether two counts tables hold the same (a craft that used nothing counted changes none).
local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local bankOpen = false

-- TAKEN FROM THE MAIL (for the lists between characters: Origins.lua tells them). From MAIL_SHOW until MAIL_AFTER seconds
-- after MAIL_CLOSED, each reading of the inbox and of the bags is compared with the one before it. What letters lost and
-- the bags gained was taken: the smaller of the two, whichever was read first (no file says which event comes first).
-- Only letters of a character an open list of this one was sent to count (Senders). All the others are summed apart, and
-- the bags' gain is theirs first: rather too few than too many. The bank or a vendor opening ends it at once. With no open
-- list nothing of this runs.
Store.MAIL_AFTER = 2
local visit              -- { who (Senders, as the mailbox opened), letters (GUID -> item -> units), others, unread (item ->
                         -- units; all three the last reading), fell, gone (what each lost), rose (the bags' gain) }
local visitClose = 0     -- the last close: an earlier one's timer does nothing
local taken = {}         -- GUID -> item -> units, until Origins asks

-- Who this character's open lists were sent to: { [name as a letter gives it] = GUID, or false when two characters have that
-- name }. nil with no open list.
-- (A letter's sender is the full name, "First Last", no realm: Daylight UI's ledger saved GetInboxHeaderInfo's third value
-- so, and Blizzard's Reply writes to that text as it is, MailFrame.lua:778, 1093. FullName saves the same form. Compared
-- whole: a first name alone, or with a realm, may be somebody else's and is no match.)
local function Senders()
	local W = ns.WorkLists
	if not (W and W.From) then return nil end
	local who
	for _, l in ipairs(W.From()) do
		if not l.closed and not l.newer then
			who = who or {}
			local c = DB().chars[l.to]
			local name = type(c) == "table" and c.name or l.toName
			if type(name) == "string" and name ~= "" then
				if who[name] == nil then who[name] = l.to elseif who[name] ~= l.to then who[name] = false end
			end
		end
	end
	if who then
		for guid, c in pairs(Store.Alts()) do
			if c.name and who[c.name] and who[c.name] ~= guid then who[c.name] = false end
		end
	end
	return who
end

-- Adds to `sum` what `now` has over `was`.
local function AddOver(sum, now, was)
	for item, n in pairs(now) do
		local more = n - (was[item] or 0)
		if more > 0 then sum[item] = (sum[item] or 0) + more end
	end
end

local function VisitEnd()
	local v = visit
	visit = nil
	if not v then return end
	-- (Too few in the bags for all of them: by GUID, so it comes out the same each time.)
	local guids = {}
	for guid in pairs(v.fell) do guids[#guids + 1] = guid end
	table.sort(guids)
	for _, guid in ipairs(guids) do
		for item, n in pairs(v.fell[guid]) do
			local k = math.min(n, (v.rose[item] or 0) - (v.gone[item] or 0))
			if k > 0 then
				v.rose[item] = v.rose[item] - k
				taken[guid] = taken[guid] or {}
				taken[guid][item] = (taken[guid][item] or 0) + k
			end
		end
	end
	if next(taken) and ns.Origins then ns.Origins.SettleSoon() end
end

local function VisitClosed()
	if not visit then return end
	visitClose = visitClose + 1
	local mine = visitClose
	C_Timer.After(Store.MAIL_AFTER, function() if visitClose == mine then VisitEnd() end end)
end

local function VisitOpen()
	visitClose = visitClose + 1
	if visit then return end
	local who = Senders()
	if who then visit = { who = who, fell = {}, gone = {}, rose = {} } end
end

-- unread: the units in letters whose sender can't be read yet. Named later, they show up in letters or others: no loss.
-- Only what left them and shows up in neither was taken unnamed: it counts for nobody, and the bags' gain is its first.
local function VisitLetters(letters, others, unread)
	local v = visit
	if not v then return end
	if v.letters then
		for guid, was in pairs(v.letters) do
			v.fell[guid] = v.fell[guid] or {}
			AddOver(v.fell[guid], was, letters[guid] or {})
		end
		AddOver(v.gone, v.others, others)
		local left, named = {}, {}
		AddOver(left, v.unread, unread)
		for guid, now in pairs(letters) do AddOver(named, now, v.letters[guid] or {}) end
		AddOver(named, others, v.others)
		AddOver(v.gone, left, named)
	end
	v.letters, v.others, v.unread = letters, others, unread
end

-- The units taken from letters since the last ask: { [GUID of who sent them] = { [item] = units } }. Asked by Origins'
-- settle, once each.
function Store.TakenMail()
	local out = taken
	taken = {}
	return out
end

-- Each read says whether anything changed: only then are the pages counting it drawn again.
local function ReadBags()
	local c = Store.Char()
	if not c then return false end
	local bags = {}
	local last = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or NUM_BAG_SLOTS or 4
	for bag = 0, math.max(NUM_BAG_SLOTS or 4, last) do ReadBag(bag, bags) end
	c.bagsAt = time()
	if Same(c.bags, bags) then return false end
	if visit and not bankOpen then AddOver(visit.rose, bags, c.bags) end
	c.bags = bags
	return true
end

-- The bank: Forever's tabs (this character's, and the account's shared ones), or the old bank and
-- its bag slots on a client without tabs.
-- A bank tab that does not report its slots yet (just after the bank opens): not read yet.
local function TabsReady(tabs)
	local get = C_Container and C_Container.GetContainerNumSlots
	for _, bag in ipairs(tabs) do
		if not get or (get(bag) or 0) == 0 then return false end
	end
	return true
end

local bankTries = 0      -- this visit's retries since its last read
local bankVisit = 0      -- the last opening: an earlier one's retry does nothing
local bankWaits          -- the opening whose retry is pending: a bag event meanwhile starts no second one and uses up no try
local ReadBank
function ReadBank()
	if not bankOpen then return false end
	local c = Store.Char()
	if not c then return false end
	local mine, shared = {}, nil
	local fetch = C_Bank and C_Bank.FetchPurchasedBankTabIDs
	local types = Enum and Enum.BankType
	if fetch and types then
		local canView = C_Bank.CanViewBank
		local tabs, acct
		if not canView or canView(types.Character) then
			local ok, list = pcall(fetch, types.Character)
			if ok and type(list) == "table" then tabs = list end
		end
		if not canView or canView(types.Account) then
			local ok, list = pcall(fetch, types.Account)
			if ok and type(list) == "table" then acct = list end
		end
		-- Its tabs not filled in yet: asked again shortly (a few times), never saved empty.
		if (tabs and not TabsReady(tabs)) or (acct and not TabsReady(acct)) then
			if bankTries < 5 and bankWaits ~= bankVisit then
				bankTries = bankTries + 1
				local opening = bankVisit
				bankWaits = opening
				C_Timer.After(0.5, function()
					if bankWaits == opening then bankWaits = nil end
					if not bankOpen or bankVisit ~= opening then return end
					if ReadBank() then
						Store.version = Store.version + 1
						if ns.ShowingPlan() then ns.ChangedSoon() end
					end
					-- (Read now, bankTries is 0 again: Stage Materials plans anew, also with the counts as last saved. A run under
					-- way goes on: Stage.Changed ends one only for its setting, the routes, the queue or the alts' lists.)
					if bankTries == 0 and ns.Stage and ns.Stage.Changed then ns.Stage.Changed() end
				end)
			end
			return false
		end
		bankTries = 0
		for _, bag in ipairs(tabs or {}) do ReadBag(bag, mine) end
		if acct and #acct > 0 then
			shared = {}
			for _, bag in ipairs(acct) do ReadBag(bag, shared) end
		end
	else
		-- (Forever's bank is tabs only: C_Bank and Enum.BankType are in its API documentation, and
		-- its Enum.BagIndex has no bank container: -1 is the Keyring, 5 the Reagent Bag,
		-- 6-14 the character's bank tabs. Classic's BANK_CONTAINER / NUM_BANKBAGSLOTS aren't defined.)
		return false
	end
	c.bankAt = time()
	local changed = not Same(c.bank, mine)
	c.bank = mine
	-- The account's tabs are shared by every character, whatever the realm.
	if shared then
		local db = DB()
		if not Same(db.account.bank, shared) then changed = true end
		db.account.bank = shared
	end
	return changed
end

-- The bags and, while it is open, the bank, in one go: an item moved between them is in one count, not in both or neither.
-- (An error in one is reported, and doesn't keep the other from being read, saved and announced.)
local function ReadHeld()
	local any = false
	for _, read in ipairs({ ReadBags, ReadBank }) do
		local ok, changed = pcall(read)
		if not ok then geterrorhandler()(changed) elseif changed then any = true end
	end
	return any
end

-- BOUGHT AT THE AUCTION HOUSE, NOT SEEN IN THE MAILBOX YET. What is bought there comes by mail
-- (the buyer's letter is an invoice of its own in the game's mail window: Blizzard_MailFrame/
-- MailFrame.lua:789-803, GetInboxInvoiceInfo's "buyer"; Daylight UI's mail ledger books such
-- letters as won auctions, DaylightUI/Mail/Ledger.lua:371-377; Professionally Lost and Polestar
-- count purchases apart for the same reason), and the mailbox is only read while it is open. So
-- every purchase is counted here the moment the game reports it: c.won[itemID] = { n, at }, kept
-- with the character (it is still in the mail after a relog), and Store.Count adds it to the
-- mail's number. It ends when the mailbox is next read with its whole inbox listed: that reading
-- holds those letters, so from then on they are counted there and nowhere else (never twice).
-- One the mailbox never shows (taken on another machine, say) is dropped after WON_DAYS, the life
-- of an auction's letter.
local WON_DAYS = 30

local function Won(c)
	if type(c.won) ~= "table" then return nil end
	local now = time()
	for itemID, w in pairs(c.won) do
		if type(w) ~= "table" or (w.n or 0) <= 0 or now - (w.at or 0) > WON_DAYS * 86400 then c.won[itemID] = nil end
	end
	return c.won
end

-- How many of an item were bought at the Auction House since the mailbox was last read.
function Store.Won(itemID)
	local c = Store.Char()
	local won = c and Won(c)
	local w = won and won[itemID]
	return w and w.n or 0
end

-- `count` of an item bought at the Auction House just now.
-- 5.2.0 (Professionally Lost's ShopTab "bought N X (have / need)"): one chat line per item a route
-- or the queue needs, its purchases summed once a burst of them goes quiet (one timer for the burst,
-- BOUGHT_QUIET seconds after its first purchase; nothing runs between bursts).
Store.BOUGHT_QUIET = 0.6
local boughtSum, boughtOrder, boughtTimer = {}, {}, false

-- What a route (as worked out already) and the queue need of `item`, or nil.
local function NeedOf(item)
	local n = 0
	local R = ns.Route
	local needs = R and R.Needs and R.Needs(true)
	local e = type(needs) == "table" and needs[item]
	if type(e) == "table" then n = n + (tonumber(e.need) or 0) end
	local Q = ns.Queue
	local ok, q = false, nil
	if Q and Q.Needs then ok, q = pcall(Q.Needs) end
	if ok and type(q) == "table" then n = n + (q[item] or 0) end
	return n > 0 and n or nil
end

function Store.SayBought()
	boughtTimer = false
	local sum, order = boughtSum, boughtOrder
	boughtSum, boughtOrder = {}, {}
	for _, item in ipairs(order) do
		local need = NeedOf(item)
		if need and ns.Print then
			local name = ns.ItemNameOf and ns.ItemNameOf(item) or ("item " .. item)
			local have = Store.Count(item).mine or 0
			ns.Print(ns.L["Bought %d %s (%d/%d)"]:format(sum[item], name, math.min(have, need), need))
		end
	end
end

local function NoteBoughtLine(itemID, count)
	if not boughtSum[itemID] then boughtOrder[#boughtOrder + 1] = itemID end
	boughtSum[itemID] = (boughtSum[itemID] or 0) + count
	if not boughtTimer and C_Timer and C_Timer.After then
		boughtTimer = true
		C_Timer.After(Store.BOUGHT_QUIET, Store.SayBought)
	end
end
Store.NoteBoughtLine = NoteBoughtLine

-- single: ITEM_PURCHASED (one item, no price said) rather than a commodity.
function Store.NoteWon(itemID, count, single)
	if type(itemID) ~= "number" or type(count) ~= "number" or count <= 0 then return end
	local c = Store.Char()
	if not c then return end
	-- (Bought: what Origins.lua books it as, at the confirmed quote.)
	if ns.Origins then ns.Origins.Won(itemID, count, single) end
	NoteBoughtLine(itemID, count)
	c.won = type(c.won) == "table" and c.won or {}
	local w = c.won[itemID]
	c.won[itemID] = { n = (type(w) == "table" and w.n or 0) + count, at = time() }
	-- (And gone from the item's price steps: what's left for sale starts at the next price.
	-- Prices.lua; as 2.7.0's Shop.NoteAuction.)
	if ns.Prices and ns.Prices.Took then ns.Prices.Took(itemID, count) end
	Store.version = Store.version + 1
	if ns.Changed and ns.ShowingPlan and ns.ShowingPlan() then ns.Changed() end
	if ns.Shop then ns.Shop.Refresh() end
end

-- The purchases, as the game reports them (Blizzard_APIDocumentationGenerated/
-- AuctionHouseDocumentation.lua): COMMODITY_PURCHASED(itemID, quantity) :1386-1394 for stackable
-- goods, ITEM_PURCHASED(itemID) :1443-1450 for single items. Daylight UI's own Auction House
-- found that COMMODITY_PURCHASED "didn't always come" (DaylightUI_AuctionHouse/Buy.lua:194) and
-- counts what it confirmed when COMMODITY_PURCHASE_SUCCEEDED (:1380, no payload) answers. The same
-- here, for any window: what was last confirmed (C_AuctionHouse.ConfirmCommoditiesPurchase(itemID,
-- quantity) :83-91, heard through hooksecurefunc, which leaves the game's own call as it was) is
-- counted when SUCCEEDED comes, unless COMMODITY_PURCHASED already counted that item; and a
-- COMMODITY_PURCHASED that comes after such a count is that same purchase and is not counted again.
local confirmed            -- { itemID, qty, at, seen (PURCHASED came), counted (SUCCEEDED counted it) }
local function CommodityConfirmed(itemID, quantity)
	if type(itemID) == "number" and type(quantity) == "number" and quantity > 0 then
		confirmed = { itemID = itemID, qty = quantity, at = GetTime() }
	end
end
-- Whether a purchase on the Auction House is being confirmed right now (asked of the game and not
-- answered yet): Prices' check of prices sends nothing meanwhile.
function Store.Confirming()
	local p = confirmed
	return p ~= nil and not p.counted and not p.seen and GetTime() - p.at < 60
end

local function CommodityPurchased(itemID, quantity)
	local p = confirmed
	if p and p.itemID == itemID and GetTime() - p.at < 30 then
		if p.counted then
			confirmed = nil
			return
		end
		p.seen = true
	end
	Store.NoteWon(itemID, quantity)
end
local function CommoditySucceeded()
	local p = confirmed
	if not p or GetTime() - p.at >= 30 then
		confirmed = nil
		return
	end
	if p.seen then
		confirmed = nil
	elseif not p.counted then
		p.counted = true
		Store.NoteWon(p.itemID, p.qty)
	end
end

-- Whether a subject is one of the Auction House's letters with goods in it: won, expired, canceled (the client's own
-- strings, so every language).
local HOUSE_SUBJECTS = { "AUCTION_WON_MAIL_SUBJECT", "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT" }
local function HouseSubject(subject)
	for _, name in ipairs(HOUSE_SUBJECTS) do
		local text = _G[name]
		local from, to
		if type(text) == "string" then from, to = text:find("%%[%d%$]*s") end
		if from then
			local head, tail = text:sub(1, from - 1), text:sub(to + 1)
			if #subject >= #head + #tail and subject:sub(1, #head) == head
				and (tail == "" or subject:sub(-#tail) == tail) then return true end
		end
	end
	return false
end

-- The GUID of who sent letter i, when that is one of `who` (Senders); else nil. Never for the Auction House's (its invoice,
-- or its subject: whether the invoice is there before the letter is opened, no file says), a returned one, cash on delivery
-- or a game master's. Second answer: true while that can't be told, with no sender to read, or one of `who` and no subject.
-- (GetInboxHeaderInfo's values: Blizzard_MailFrame/MailFrame.lua:340, 766; no sender is nil there, :351.)
local function SentBy(i, who)
	if not GetInboxHeaderInfo then return nil, true end
	local _, _, sender, subject, _, cod, _, _, _, returned, _, _, gm = GetInboxHeaderInfo(i)
	local secret = rawget(_G, "issecretvalue")
	if secret and (secret(sender) or secret(subject) or secret(cod) or secret(returned) or secret(gm)) then return nil, true end
	if type(sender) ~= "string" or sender == "" then return nil, true end
	if not who[sender] or (cod and cod ~= 0) or returned or gm then return nil end
	if type(subject) ~= "string" then return nil, true end
	if GetInboxInvoiceInfo and GetInboxInvoiceInfo(i) then return nil end
	if HouseSubject(subject) then return nil end
	return who[sender]
end

-- The inbox now: every item waiting except cash on delivery; then, for what is taken from it (above), the items in the
-- letters of `who` (Senders), by GUID, those in letters whose sender can't be read yet (unread), and those in all the others
-- (the three empty without `who`); then GetInboxNumItems' two numbers.
local function Inbox(who)
	local mail, letters, others, unread = {}, {}, {}, {}
	local n, total = GetInboxNumItems()
	n = n or 0
	for i = 1, n do
		local cod = GetInboxHeaderInfo and select(6, GetInboxHeaderInfo(i))
		local mine = not cod or cod == 0
		local kind
		if who then
			local from, unnamed = SentBy(i, who)
			if from then letters[from] = letters[from] or {} end
			kind = from and letters[from] or (unnamed and unread or others)
		end
		if mine or kind then
			for j = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
				local _, itemID, _, count = GetInboxItem(i, j)
				if itemID then
					if mine then mail[itemID] = (mail[itemID] or 0) + (count or 1) end
					if kind then kind[itemID] = (kind[itemID] or 0) + (count or 1) end
				end
			end
		end
	end
	return mail, letters, others, unread, n, total
end

-- The visit's first list, read as it comes: a letter emptied before ReadMail's first reading would be missed.
local function FirstLetters()
	if not visit or visit.letters or not GetInboxNumItems or not GetInboxItem then return end
	local _, letters, others, unread = Inbox(visit.who)
	VisitLetters(letters, others, unread)
end

-- Same for two tables of counts by GUID. (One saved by item alone, with no sender, is never the same as one read now.)
local function SameLetters(a, b)
	for guid, items in pairs(a) do if not Same(items, b[guid]) then return false end end
	for guid in pairs(b) do if a[guid] == nil then return false end end
	return true
end

-- The mailbox: every item waiting, except cash-on-delivery ones (not yours until you pay).
local inboxListed = false     -- MAIL_INBOX_UPDATE came since the mailbox opened: its list is in
local function ReadMail()
	local c = Store.Char()
	if not c or not GetInboxNumItems or not GetInboxItem then return false end
	local mail, letters, others, unread, n, total = Inbox(visit and visit.who or Senders())
	VisitLetters(letters, others, unread)
	c.mailAt = time()
	-- (What was bought at the Auction House is in this reading now: counted here from now on. Not
	-- while the inbox is not all listed: GetInboxNumItems' second number, the letters there are
	-- in all, MailFrame.lua:317.)
	local settled = false
	if inboxListed and (type(total) ~= "number" or total <= n) and type(c.won) == "table" and next(c.won) then
		c.won = nil
		settled = true
	end
	-- (The part of c.mail that lies in letters of the characters its open lists were sent to, { [GUID] = { [item] = units } }:
	-- Store.InLetters. Saved with it, as c.mail counts after a relog too; not there while there is none.)
	if not SameLetters(type(c.letters) == "table" and c.letters or {}, letters) then settled = true end
	c.letters = next(letters) and letters or nil
	if Same(c.mail, mail) then return settled end
	c.mail = mail
	return true
end

-- How many of the units Store.Count has as this character's mail lie in letters from the character `from` (its GUID), as
-- last read (Shop.Promised's). Only of one an open list was sent to by then. A reading saved by item alone, with no sender:
-- 0 until the mailbox is read again.
function Store.InLetters(itemID, from)
	local c = Store.Char()
	local letters = c and type(c.letters) == "table" and c.letters[from]
	local n = type(letters) == "table" and tonumber(letters[itemID]) or 0
	return n > 0 and math.min(n, c.mail and c.mail[itemID] or 0) or 0
end

-- Everything this character owns by the counts Store.Count calls its own (bags, bank with the
-- account's tabs, mail, Auction House purchases not in the mail yet): item -> count. Origins.lua's.
function Store.Mine()
	local c = Store.Char()
	if not c then return nil end
	local out = {}
	local function Add(t)
		if type(t) ~= "table" then return end
		for item, n in pairs(t) do
			if type(n) == "number" then out[item] = (out[item] or 0) + n end
		end
	end
	Add(c.bags)
	Add(c.bank)
	Add(DB().account.bank)
	Add(c.mail)
	for item, w in pairs(Won(c) or {}) do out[item] = (out[item] or 0) + (w.n or 0) end
	return out
end

-- When a character's bags, bank and mail were last read (the latest of the three), or nil.
local function Seen(c)
	local t = math.max(tonumber(c.bagsAt) or 0, tonumber(c.bankAt) or 0, tonumber(c.mailAt) or 0)
	return t > 0 and t or nil
end

-- How many of an item you have: here (bags), bank (this character's and the account's), mail, and
-- each alt on this realm and faction ({ { name, count, at (when what they hold was last read:
-- Seen) } }, most first). Totals. own: true leaves the alts unread (alts {}, altTotal and altHeld 0).
function Store.Count(itemID, own)
	local c = Store.Char()
	-- (altHeld: the alts' bags and bank only, without their mail: what DaylightUI's bag tooltip counts.)
	local out = { bags = 0, bank = 0, mail = 0, alts = {}, altTotal = 0, altHeld = 0 }
	if not c then return out end
	out.bags = (c.bags and c.bags[itemID]) or 0
	out.bank = (c.bank and c.bank[itemID]) or 0
	local shared = DB().account.bank
	out.bank = out.bank + ((shared and shared[itemID]) or 0)
	-- (won: bought at the Auction House and not seen in the mailbox yet. It is in the mail.)
	local won = Won(c)
	out.won = won and won[itemID] and won[itemID].n or 0
	out.mail = ((c.mail and c.mail[itemID]) or 0) + out.won
	if not own then
		for _, alt in pairs(Store.Alts()) do
			local held = ((alt.bags and alt.bags[itemID]) or 0) + ((alt.bank and alt.bank[itemID]) or 0)
			local n = held + ((alt.mail and alt.mail[itemID]) or 0)
			if n > 0 then
				out.alts[#out.alts + 1] = { name = alt.name or "?", count = n, at = Seen(alt) }
				out.altTotal = out.altTotal + n
				out.altHeld = out.altHeld + held
			end
		end
		table.sort(out.alts, function(a, b) return a.count > b.count end)
	end
	out.mine = out.bags + out.bank + out.mail
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Vendors you've visited: what they sell that recipes use, and for how much (your discounts in).
-- ---------------------------------------------------------------------------------------------

local reagents        -- itemID -> true: every item a recipe in the data uses
local function Reagents()
	if reagents then return reagents end
	reagents = {}
	for _, data in pairs(ns.Recipes or {}) do
		local mats = data[3]
		for i = 1, #(mats or {}), 2 do reagents[mats[i]] = true end
	end
	return reagents
end
Store.Reagents = Reagents

local function ReadMerchant()
	if not GetMerchantNumItems or not GetMerchantItemID then return false end
	local n = GetMerchantNumItems() or 0
	if n == 0 then return false end
	local changed = false
	local want = Reagents()
	local byRealm = VendorBook(true)
	-- (The vendor's name may be secret: never compared, never saved. A plain string or nothing.)
	local who = UnitName("npc")
	local isSecret = rawget(_G, "issecretvalue")
	if (isSecret and isSecret(who)) or type(who) ~= "string" then who = nil end
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	local x, y
	if map and C_Map.GetPlayerMapPosition then
		local pos = C_Map.GetPlayerMapPosition(map, "player")
		if pos then x, y = pos:GetXY() end
	end
	for i = 1, n do
		local itemID = GetMerchantItemID(i)
		if itemID and want[itemID] then
			local price, stack, extended
			if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
				local info = C_MerchantFrame.GetItemInfo(i)
				if info then price, stack, extended = info.price, info.stackCount, info.hasExtendedCost end
			elseif GetMerchantItemInfo then
				local _, _, p, s, _, _, _, ext = GetMerchantItemInfo(i)
				price, stack, extended = p, s, ext
			end
			if price and price > 0 and not extended then
				local unit = price / math.max(1, stack or 1)
				local old = byRealm[itemID]
				if not old or unit <= old.unit or (who ~= nil and old.who == who) then
					if not old or old.unit ~= unit then changed = true end
					byRealm[itemID] = { unit = unit, who = who, map = map, x = x and x * 100, y = y and y * 100, at = time() }
				end
			end
		end
	end
	-- (Vendor prices are kept by the price math: thrown away so the new ones count.)
	if changed and ns.Calc then ns.Calc.Forget() end
	return changed
end

-- The cheapest vendor you've seen selling an item: unit price, who, place ({ mapID, x, y }).
function Store.SeenVendor(itemID)
	local book, old = VendorBook(), OldVendorBook()
	local v = book and book[itemID]
	-- (An old book nobody could place: its vendor when it's the cheaper one.)
	local w = old and old[itemID]
	if type(w) == "table" and (type(v) ~= "table" or (tonumber(w.unit) or math.huge) < (tonumber(v.unit) or math.huge)) then v = w end
	if type(v) ~= "table" then return nil end
	return v.unit, v.who, v.map and { mapID = v.map, x = v.x, y = v.y } or nil
end

-- ---------------------------------------------------------------------------------------------
-- Events: each read once, a moment after the last change
-- ---------------------------------------------------------------------------------------------

local pending = {}
local function Soon(what, fn, delay)
	if pending[what] then return end
	pending[what] = true
	C_Timer.After(delay or 0.5, function()
		pending[what] = nil
		local ok, changed = pcall(fn)
		if not ok then
			geterrorhandler()(changed)
			return
		end
		-- Only what changed, and only the page that shows it (the Queue tab's materials).
		if not changed then return end
		Store.version = Store.version + 1
		-- (What is owned changed: Origins.lua books where it came from, unless the bank or mailbox is open.)
		if ns.Origins then ns.Origins.SettleSoon() end
		if ns.ChangedSoon and ns.ShowingPlan() then ns.ChangedSoon() end
		-- (The buy lists at a vendor or the Auction House count from this read, window or not.)
		if ns.Shop then ns.Shop.Refresh() end
		if ns.Stage then ns.Stage.Changed() end
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Taking an item out of the bank or the mailbox (Professionally Lost's "Fetch pattern": the route's
-- Take Pattern button). Only from a player's press, with the bank or the mailbox open:
-- C_Container.UseContainerItem on a bank tab's slot moves the item to the bags while the bank is open
-- (ContainerDocumentation.lua: SecretArguments AllowedWhenUntainted), TakeInboxItem takes a letter's
-- attachment (Blizzard_MailFrame/MailFrame.lua's own call). Nothing happens otherwise.
-- ---------------------------------------------------------------------------------------------

local mailOpen = false
-- Whether the bank or the mailbox is open (an item moved there is in two counts for a moment).
function Store.Busy() return bankOpen or mailOpen end
function Store.BankOpen() return bankOpen end
function Store.MailOpen() return mailOpen end

-- The bank tabs (bag indexes): the character's, then the account's (Store.Count counts both). only: an Enum.BankType,
-- that bank's alone.
local function BankBags(only)
	local fetch = C_Bank and C_Bank.FetchPurchasedBankTabIDs
	local types = Enum and Enum.BankType
	if not (fetch and types) then return {} end
	local out = {}
	for _, kind in ipairs(only ~= nil and { only } or { types.Character, types.Account }) do
		local ok, list = pcall(fetch, kind)
		if ok and type(list) == "table" then
			for _, bag in ipairs(list) do out[#out + 1] = bag end
		end
	end
	return out
end
Store.BankBags = BankBags

-- Takes one stack of `item` from the bank (open) or the mailbox (open): "bank", "mail" or nil.
function Store.Fetch(item)
	local C = C_Container
	if bankOpen and C and C.GetContainerNumSlots and C.GetContainerItemID and C.UseContainerItem then
		for _, bag in ipairs(BankBags()) do
			for slot = 1, C.GetContainerNumSlots(bag) or 0 do
				if C.GetContainerItemID(bag, slot) == item then
					if pcall(C.UseContainerItem, bag, slot) then return "bank" end
				end
			end
		end
	end
	if mailOpen and GetInboxNumItems and GetInboxItem and TakeInboxItem then
		for i = 1, (GetInboxNumItems()) or 0 do
			local cod = GetInboxHeaderInfo and select(6, GetInboxHeaderInfo(i))
			if not cod or cod == 0 then
				for j = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
					local _, itemID = GetInboxItem(i, j)
					if itemID == item and pcall(TakeInboxItem, i, j) then return "mail" end
				end
			end
		end
	end
	return nil
end

-- Something moved. With the bank open, bags and bank are read on the next frame (several events in one: once), so that a close
-- a moment later finds both counts right. Nothing of the bank is read at its close: no file proves its slots can still be read
-- then, and an empty reading must not be saved. So one gap stays: a move whose event comes only with the close or after it is
-- seen in the bags alone, until the next visit.
local function HeldSoon()
	if bankOpen then Soon("held", ReadHeld, 0) else Soon("bags", ReadHeld) end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "GAME_RULES_CHANGED", "NEUTRAL_FACTION_SELECT_RESULT", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
	"PLAYERBANKSLOTS_CHANGED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MERCHANT_SHOW",
	"COMMODITY_PURCHASED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "ITEM_PURCHASED" }) do
	pcall(f.RegisterEvent, f, e)
end
if type(hooksecurefunc) == "function" and type(C_AuctionHouse) == "table"
	and type(C_AuctionHouse.ConfirmCommoditiesPurchase) == "function" then
	pcall(hooksecurefunc, C_AuctionHouse, "ConfirmCommoditiesPurchase", CommodityConfirmed)
end
f:SetScript("OnEvent", function(_, event, a, b)
	if event == "COMMODITY_PURCHASED" then
		CommodityPurchased(a, b)
		return
	elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
		CommoditySucceeded()
		return
	elseif event == "COMMODITY_PURCHASE_FAILED" then
		confirmed = nil
		return
	elseif event == "ITEM_PURCHASED" then
		Store.NoteWon(a, 1, true)
		return
	end
	if event == "PLAYER_LEVEL_UP" then
		-- (Its payload is the new level: UnitDocumentation.lua's PlayerLevelUp.)
		Store.SaveLevel(a)
		return
	end
	if event == "NEUTRAL_FACTION_SELECT_RESULT" then
		-- (A side picked: the old books' key has it.)
		filled, oldKey = nil, nil
		return
	end
	if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "GAME_RULES_CHANGED" then
		-- (The game's rules for this character can come in after login: its key is saved when
		-- they do, and what hangs on it worked out again.)
		local was = keptRules
		keptRules = Store.LiveRules()
		filled, oldKey = nil, nil
		Store.Char()
		if keptRules ~= was then
			Store.version = Store.version + 1
			if ns.Calc then ns.Calc.Forget() end
		end
		if event == "PLAYER_LOGIN" then
			if type(UnitLevel) == "function" then Store.SaveLevel(UnitLevel("player")) end
			Soon("bags", ReadHeld, 2)
			-- (Origins.lua's first record of what this character holds, before any new loot.)
			if ns.Origins then ns.Origins.SettleSoon() end
		end
	elseif event == "BAG_UPDATE_DELAYED" then
		HeldSoon()
	elseif event == "BANKFRAME_OPENED" then
		VisitEnd()
		bankOpen = true
		bankVisit, bankTries = bankVisit + 1, 0
		Soon("bank", ReadHeld, 0.2)
	elseif event == "BANKFRAME_CLOSED" then
		bankOpen = false
		if ns.Origins then ns.Origins.SettleSoon() end
		if ns.ShowingPlan and ns.ShowingPlan() then ns.ChangedSoon() end
	elseif event == "PLAYERBANKSLOTS_CHANGED" then
		if bankOpen then HeldSoon() end
	elseif event == "MAIL_CLOSED" then
		mailOpen = false
		VisitClosed()
		if ns.Origins then ns.Origins.SettleSoon() end
		if ns.ShowingPlan and ns.ShowingPlan() then ns.ChangedSoon() end
	elseif event == "MAIL_SHOW" or event == "MAIL_INBOX_UPDATE" then
		-- (Only MAIL_SHOW opens it: an update can come after MAIL_CLOSED.)
		if event == "MAIL_SHOW" then mailOpen = true end
		inboxListed = event == "MAIL_INBOX_UPDATE"
		Soon("mail", ReadMail)
		if inboxListed then FirstLetters() else VisitOpen() end
	elseif event == "MERCHANT_SHOW" then
		VisitEnd()
		-- (Forever can show the merchant's window a moment after the event.)
		Soon("merchant", ReadMerchant, 0.3)
	end
end)
