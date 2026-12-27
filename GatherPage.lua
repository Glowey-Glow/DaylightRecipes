-- The gathering pages: what a gathering profession's page shows (Herbalism, Mining, Skinning,
-- Fishing: WindowMenu.lua's Menu.GatherPage draws them through here), from Gathering.lua's answers:
--   Leveling           the next train stop, and the zones to gather in now to raise the skill (your
--                      faction's leveling path and a gathering guide's bands, GatherLanes.lua, with
--                      the zone's spawns that still give points), a click for a waypoint;
--   In This Zone       what you can gather where you are, a row a material in the game's gathering
--                      color for your skill, with its spawns; "Materials for the Queue": what your
--                      crafting queue still needs that this zone gives;
--   Plan Another Zone  a picker of every zone: the same list for the one picked;
--   Leveling Guide     the stretches from your skill to 300 (Gathering.lua's G.Stretches: Professionally
--                      Lost's gathering guide), each with its zones, how many finds (or catches) it
--                      takes, the level it asks first, a waypoint, and the train stops where they fall;
--   Blacklist          the zones and materials never suggested (Ignore.lua): pickers to add, a press
--                      to take off (a Shift-click on a zone's or a material's row adds it too);
--   Route Needs        what the crafting routes still need to the next rank, a row an item that can
--                      be gathered (Route.Needs, cached only: display, never a buy list).
-- And the Gathering page (GP.PartPage, an entry beside Camping): one zone picker (Plan Another Zone),
-- then a section that folds for each gathering profession of yours in the game's order (its heading
-- is its row: icon, skill, where to level it), each with its Leveling and Leveling Guide (folded), its
-- camping items, and only what it gathers In This Zone, in the zone planned and from Route Needs; then
-- Other Materials (what none of

-- them gathers: cloth, a kill's meat, the rest). GP.PartSections sorts them, GP.DrawSection draws one.
-- Nothing here runs by itself: the page is drawn when it is shown, and again when the game says
-- you went into another zone (Gathering.lua's G.OnZone) or your skills changed (Core.lua).
local _, ns = ...
if not ns.ok then return end
local Doc = ns.Doc
local L, Plural = ns.L, ns.Plural
local Color = Doc.Color

local GP = {}
ns.GatherPage = GP

local HERB, MINE, SKIN, FISH = 182, 186, 393, 356
GP.LINES = { HERB, MINE, SKIN, FISH }
local GATHER = { [HERB] = true, [MINE] = true, [SKIN] = true, [FISH] = true }
GP.GATHER = GATHER
local PART_INDENT = 8    -- (the Gathering page's lists under a profession's section)


local function Win() return ns.Win end
local function Redraw()
	if ns.Window and ns.Window.Render then ns.Window.Render() end
end

-- A page of ours on show that names the zone you're in: drawn again when you go into another.
local function OnGatherPage()
	local W = Win()
	local g = W and W.gather
	if g == nil or not (ns.Window and ns.Window.Shown and ns.Window.Shown()) or W.alt then return false end
	return GATHER[g] == true or g == W.GATHERING
end
GP.OnGatherPage = OnGatherPage
if ns.Gathering then
	ns.Gathering.OnZone = function()
		if OnGatherPage() then ns.Changed() end
	end
end

-- An item's name with no quality color (the row takes the gathering color), noted on the doc
-- while the game is still sending it.
local function PlainName(item, d)
	local name = ns.Calc and ns.Calc.ItemInfo and ns.Calc.ItemInfo(item)
	if not name then
		if d and d.Wait then d:Wait(item) end
		name = ns.ItemNameOf and ns.ItemNameOf(item)
	end
	return name or L["Item %d"]:format(item)
end
local function Icon(item)
	return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or nil
end

local function LineName(line) return ns.Tips and ns.Tips.LineName(line) or tostring(line) end

-- ---------------------------------------------------------------------------------------------
-- Train stops
-- ---------------------------------------------------------------------------------------------

-- Fishing's Expert rank is a book, sold in Booty Bay, and its Artisan rank a quest from Nat Pagle in
-- Dustwallow Marsh (the fishing trainers of the capitals send you), by the cap they lift.
-- Read from Ranks.lua's Fishing ranks (ns.Ranks[356], keyed by the cap a rank lifts the skill to),
-- here keyed by the cap the skill sits at: { item | quest, npc, skill (learned from), level, rank }.
GP.FISHING_RANKS = {}
do
	local fish = ns.Ranks and ns.Ranks[356]
	for _, newCap in ipairs({ 225, 300 }) do
		local rec = type(fish) == "table" and fish[newCap]
		if type(rec) == "table" then
			local q = rec.how == "quest" and type(rec.quests) == "table" and rec.quests[1] or nil
			local who = q and q.who or rec.who
			GP.FISHING_RANKS[newCap - 75] = { item = rec.how == "book" and rec.item or nil, quest = q and q.id or nil,
				npc = type(who) == "table" and who[1] or nil, skill = rec.at, level = q and q.level or rec.level,
				rank = newCap }
		end
	end
end
-- The character level a gathering profession's rank asks: Ranks.lua's word, or nil. (Before
-- 2026-12-14 a profession Ranks.lua lacked got 10 / 20 / 35, the crafting ranks' levels; EG Link's
-- recorded windows show Herbalism, Skinning and Mining ask none.)
function GP.RankLevel(line, cap)
	local rec = ns.Ranks and ns.Ranks[line] and ns.Ranks[line][cap]
	if type(rec) == "table" then return rec.level end
	return nil
end
-- (label: the name opens a label, not a sentence.)
local function RankName(cap, label)
	return ns.Ranks and ns.Ranks.RankName and ns.Ranks.RankName(FISH, cap) or (label and L["Next Rank"] or L["the next rank"])
end

-- Someone to go to (a trainer, a book's vendor, a quest giver) as a row: a click for a waypoint.
-- note: a line for its tooltip (what to buy from them, the quest they give).
local function WhoRow(d, who, place, indent, note)
	local located = place and place.mapID
	d:Row({ left = who, leftInk = "TEXT", indent = indent,
		sub = place and (located and ("%s (%d, %d)"):format(place.zone, place.x + 0.5, place.y + 0.5) or place.zone) or nil,
		subInk = located and "ACCENT" or "OFF",
		tip = (located or note) and function(tip)
			tip:SetText(who)
			if note then tip:AddLine(note, 1, 1, 1, true) end
			if located then tip:AddLine(L["Click for a waypoint."], Color("LABEL")) end
		end or nil,
		onClick = located and function() ns.Where.Go(who, place) end or nil })
end

-- Where Fishing's next rank comes from, with a click to set a waypoint to who has it. short (the
-- profession's own page, not yet at it): one line ending in "Book" or "Quest", the book or the
-- quest in the tooltip of who has it.
local function FishingRank(d, r, now, short)
	local name = RankName(r.rank, short and not now)
	local text
	if short and not now then
		local note
		if r.item then
			text = L["%s · %s · Book"]:format(name, Doc.SkillAt(r.skill, r.level))
			note = Doc.ItemName(r.item, d)
		else
			text = L["%s · %s · Quest"]:format(name, Doc.SkillAt(r.skill, r.level))
			local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(r.quest)
			if type(title) ~= "string" or title == "" then
				title = ns.PolestarNames and ns.PolestarNames.quest[r.quest] or L["Quest %d"]:format(r.quest)
			end
			note = title
		end
		d:Line(text, "small", "TEXT")
		local who, place
		if ns.Where then who, place = ns.Where.Npc(r.npc) end
		if who then WhoRow(d, who, place, nil, note) end
		return
	end
	if r.item then
		text = L["%s is a book, not a trainer rank: buy %s and read it at %s."]:format(name,
			Doc.ItemName(r.item, d), Doc.SkillAt(r.skill, r.level))
	else
		local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(r.quest)
		if type(title) ~= "string" or title == "" then
			title = ns.PolestarNames and ns.PolestarNames.quest[r.quest] or L["Quest %d"]:format(r.quest)
		end
		text = L["%s comes from a quest, not a trainer: \"%s\" at %s; your capital's fishing trainer sends you."]:format(
			name, title, Doc.SkillAt(r.skill, r.level))
	end
	d:Line(text, now and "body" or "small", now and "WARN" or "TEXT")
	local who, place
	if ns.Where then who, place = ns.Where.Npc(r.npc) end
	if who then WhoRow(d, who, place) end
end

-- A rank learned from a book or a quest (Ranks.lua through Where.RankInfo: Cooking's and First
-- Aid's Expert books, their Artisan quests), said as it is learned: from the skill it opens at, who
-- sells the book or gives the quest. Now (WARN) once the skill reaches it.
local function BookOrQuest(d, info, name, skill, cap)
	local text
	if info.how == "book" then
		local book = Doc.ItemName(info.item, d)
		text = L["%s: buy and read %s for %s."]:format(Doc.SkillAt(info.at, info.level), book, name)
	else
		local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(info.quest)
		if type(title) ~= "string" or title == "" then title = info.questName or L["Quest %d"]:format(info.quest or 0) end
		text = L["%s: %s comes from a quest, \"%s\"."]:format(Doc.SkillAt(info.at, info.level), name, title)
	end
	local now = skill >= (info.at or cap)
	d:Line(text, now and "body" or "small", now and "WARN" or "TEXT")
	if skill >= cap then d:Line(L["You're capped at %d until you do."]:format(cap), "small", "TEXT") end
	if info.who then WhoRow(d, info.who.name, info.who.place) end
end

-- The next rank of a profession of yours (p: WindowMenu's MyProfessions entry) as Ranks.lua says it
-- is learned: trained at the cap from a trainer of it (its nearest one where it names them: Mining),
-- or a book or a quest (Cooking, First Aid: BookOrQuest); Fishing's Expert is a book and its Artisan
-- a quest (FISHING_RANKS). short (a gathering profession's page): the rank not yet due in one line,
-- ending in "Trainer".
function GP.TrainStop(d, p, short)
	local skill, cap = p.skill or 0, p.max or 0
	local book = p.game == FISH and GP.FISHING_RANKS[cap]
	if book and cap < 300 then
		FishingRank(d, book, skill >= cap, short)
		if skill >= cap then d:Line(L["You're capped at %d until you do."]:format(cap), "small", "TEXT") end
		return
	end
	if cap > 0 and cap < 300 then
		local nextCap = cap + 75
		local name = RankName(nextCap)
		local rank = ns.Where and ns.Where.RankInfo and ns.Where.RankInfo(p.game, nextCap)
		if rank and (rank.how == "book" or rank.how == "quest") and type(rank.at) == "number" then
			return BookOrQuest(d, rank, name, skill, cap)
		end
		local level = GP.RankLevel(p.game, nextCap)
		if skill >= cap then
			d:Line(L["Train %s at a %s trainer: %s."]:format(name, p.name, Doc.SkillAt(cap, level)), "body", "WARN")
			d:Line(L["You're capped at %d until you do."]:format(cap), "small", "TEXT")
		elseif short then
			d:Line(L["%s · %s · Trainer"]:format(RankName(nextCap, true), Doc.SkillAt(cap, level)), "small", "TEXT")
		else
			d:Line(L["%s: train %s."]:format(Doc.SkillAt(cap, level), name), "small", "TEXT")
		end
		-- (Ranks.lua names who trains it: the nearest of them.)
		if rank and rank.who then WhoRow(d, rank.who.name, rank.who.place) end
	elseif cap >= 300 and skill >= cap then
		d:Line(L["%s is at its top skill."]:format(p.name), "small", "GOOD")
	end
end

-- ---------------------------------------------------------------------------------------------
-- Zones
-- ---------------------------------------------------------------------------------------------

-- A waypoint on the busiest spot of an item's sources in a zone (Pages.FarmWaypoint: the game's own
-- map pin, or TomTom's with Waypoints with TomTom on); with pin, Pin to Minimap there (Pages.FarmPin:
-- the game's own pin, whatever TomTom says). Said in chat when no spot there is known.
function GP.Waypoint(zone, item, pin)
	local G = ns.Gathering
	local P = ns.Pages
	if item and P and (pin and P.FarmPin or P.FarmWaypoint)(zone, item) then return true end
	local name = G and G.ZoneName(zone)
	if name and ns.Print then ns.Print(L["No spot in %s is known for it."]:format(name)) end
	return false
end
-- A row's press: a left click a waypoint, a right click (a controller's Y) Pin to Minimap.
local function Press(zone, item)
	return function(button) GP.Waypoint(zone, item, button == "RightButton") end
end
-- (Only while a left click goes to TomTom: otherwise both set the game's own pin. Where.TomTomOn)
local function PinHint(tip)
	if ns.Where and ns.Where.TomTomOn and ns.Where.TomTomOn() then tip:AddLine(L["Right-click: Pin to Minimap"], Color("LABEL")) end
end
GP.Press, GP.PinHint = Press, PinHint

-- A row's Shift-click (Doc's shift action): its material or zone goes on the player's farming
-- blacklist (Ignore.lua); a controller has the Blacklist section's pickers.
local function ShiftOff(put, id)
	local I = ns.Ignore
	if type(I) ~= "table" or type(I[put]) ~= "function" then return nil end
	return { text = L["Blacklist"], run = function() I[put](id, true) end }
end
local function OffHint(tip)
	tip:AddLine(L["Shift-click: Blacklist"], Color("LABEL"))
end

-- Why a zone is picked to level in, in a few words. Two answers: the row's short line (what gives
-- the points there; Fishing: how sure a catch is; a warning: the other faction's ground, a level to
-- reach first), and the tooltip's whole one (also the skill it asks, and what put it high: a guide's
-- pick, your leveling path), so what every row would repeat is said only on hover.
function GP.ZoneWhy(z, line, d)
	local short, full = {}, {}
	local best = z.best
	if best and best.item then
		local name = PlainName(best.item, d)
		short[#short + 1], full[#full + 1] = name, name
	end
	if line == FISH then
		if z.rate then
			local rate = L["Catches %d%% of Casts"]:format(z.rate * 100 + 0.5)
			short[#short + 1], full[#full + 1] = rate, rate
		end
	elseif best and best.need then
		full[#full + 1] = L["%s %d"]:format(LineName(line), best.need)
	end
	if z.lane then full[#full + 1] = L["On the Leveling Path"]
	elseif z.band then full[#full + 1] = L["A Gathering Guide's Pick"] end
	if z.foe then
		short[#short + 1], full[#full + 1] = L["The Other Faction's"], L["The Other Faction's"]
	end
	if z.level then
		local first = L["Reach Level %d First"]:format(z.level)
		short[#short + 1], full[#full + 1] = first, first
	end
	return table.concat(short, " · "), table.concat(full, " · ")
end

-- A zone to gather in as a row: its name, its levels, the short why (sub), the whole why in its
-- tooltip (full, else sub); a click sets a waypoint on the busiest spot of `item` there.
function GP.ZoneRow(d, zone, item, sub, indent, full)
	local G = ns.Gathering
	local name = G.ZoneName(zone)
	if not name then return nil end
	local info = ns.GatherZones and ns.GatherZones[zone]
	local why = full ~= nil and full ~= "" and full or sub
	return d:Row({ left = name, leftInk = "VALUE",
		right = info and info.lo and L["Levels %d to %d"]:format(info.lo, info.hi) or "", rightInk = "TEXT",
		sub = sub ~= "" and sub or nil, subInk = "ACCENT", indent = indent,
		tip = function(tip)
			tip:SetText(name)
			if why and why ~= "" then tip:AddLine(why, 1, 1, 1, true) end
			tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
			PinHint(tip)
			OffHint(tip)
		end,
		shift = ShiftOff("SetZone", zone),
		rightClick = true, onClick = Press(zone, item) })
end

-- Leveling: the next train stop (in one line while it isn't due yet), then the zones where your skill
-- gives points now, a row each.
-- (noHead: under a heading of its own already, the Gathering page's section.)
function GP.Leveling(d, p, noHead)
	local G = ns.Gathering
	if not noHead then d:Heading(L["Leveling"]) end
	GP.TrainStop(d, p, true)
	if not (G and G.Has()) then return end
	local skill, cap = p.skill or 0, p.max or 0
	if cap >= 300 and skill >= cap then return end
	local zones = G.LevelZones(p.game, math.max(1, skill))
	if #zones == 0 then
		d:Line(L["No known zone gives points at your skill now."], "small", "OFF")
		return
	end
	d:Gap(2)
	for _, z in ipairs(zones) do
		local sub, full = GP.ZoneWhy(z, p.game, d)
		GP.ZoneRow(d, z.zone, z.best and z.best.item, sub, nil, full)
	end
	if ns.Pages and ns.Pages.PinButtons then ns.Pages.PinButtons(d) end
end

-- ---------------------------------------------------------------------------------------------
-- What a zone gives
-- ---------------------------------------------------------------------------------------------

-- A chance in percent, as a tooltip says it: "12%", "<1%" under 1; lo to hi when they differ.
function GP.Pct(pct)
	if type(pct) ~= "number" then return nil end
	if pct < 1 then return L["<1%"] end
	return L["%d%%"]:format(math.floor(pct + 0.5))
end
function GP.PctRange(lo, hi)
	local a, b = GP.Pct(lo), GP.Pct(hi or lo)
	if a == b then return a end
	return L["%s to %s"]:format(a, b)
end

-- A row's chances in its tooltip (G.Drops, G.AlsoFrom: every loot table, G.LootSource says whose;
-- chances from players' records end with a short note):
-- open water, every catch with its chance, the row's own first; a skinning row, its creatures' skins
-- the same way (Skinning Drops, from the creatures' skinning tables: the classic database's, or
-- ItemTree's players' records for 34 creatures it has none for); a node or pool, what else it gives
-- (Other Drops), then the other nodes and pools that give the row's item (Also From, each named by
-- what it gives most of; a chance from players' loot windows, G.AlsoFrom's players, adds the note).
local POOL_LINE = FISH
local ALSO_MAX = 5
function GP.ChanceLines(tip, r)
	local G = ns.Gathering
	if not (G and G.Drops and type(r.keys) == "table" and next(r.keys)) then return end
	local others, own, players = G.Drops(r.item, r.keys)
	local tr, tg, tb = Color("TEXT")
	local function Note()
		if players then tip:AddLine(L["Chances Recorded by Players"], Color("OFF")) end
	end
	local function Pair(left, right, white)
		if white then tip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1) else tip:AddDoubleLine(left, right, tr, tg, tb, tr, tg, tb) end
	end
	if r.kind == "water" or (r.kind == "mob" and r.line == SKIN) then
		if not own then return end
		tip:AddLine(r.kind == "water" and L["Open Water Catches"] or L["Skinning Drops"], Color("LABEL"))
		Pair(PlainName(r.item), GP.PctRange(own.lo, own.hi), true)
		for _, e in ipairs(others) do Pair(PlainName(e.item), GP.PctRange(e.lo, e.hi)) end
		Note()
		return
	end
	if r.kind ~= "node" and r.kind ~= "mob" then return end
	if #others > 0 then
		tip:AddLine(L["Other Drops"], Color("LABEL"))
		for _, e in ipairs(others) do Pair(PlainName(e.item), GP.PctRange(e.lo, e.hi)) end
		Note()
	end
	if r.kind ~= "node" then return end
	local also = G.AlsoFrom(r.item, r.keys)
	if #also > 0 then
		tip:AddLine(L["Also From"], Color("LABEL"))
		local shownPlayers = false
		for i, e in ipairs(also) do
			if i > ALSO_MAX then
				tip:AddLine(L["+%d More"]:format(#also - ALSO_MAX), tr, tg, tb)
				break
			end
			local main = PlainName(e.main)
			Pair((e.line == POOL_LINE and L["%s Pool"] or L["%s Node"]):format(main), GP.Pct(e.chance))
			shownPlayers = shownPlayers or e.players
		end
		if shownPlayers then tip:AddLine(L["Chances Recorded by Players"], Color("OFF")) end
	end
end

-- The nodes and pools that give an item, wherever they are (Route Needs' rows), with its chance at
-- each: Gathered From (a chance from players' loot windows adds the note, as GP.ChanceLines does).
function GP.FromLines(tip, item)
	local G = ns.Gathering
	local list = G and G.AlsoFrom and G.AlsoFrom(item) or {}
	if #list == 0 then return end
	local tr, tg, tb = Color("TEXT")
	tip:AddLine(L["Gathered From"], Color("LABEL"))
	local shownPlayers = false
	for i, e in ipairs(list) do
		if i > ALSO_MAX then
			tip:AddLine(L["+%d More"]:format(#list - ALSO_MAX), tr, tg, tb)
			break
		end
		tip:AddDoubleLine((e.line == POOL_LINE and L["%s Pool"] or L["%s Node"]):format(PlainName(e.main)), GP.Pct(e.chance),
			tr, tg, tb, tr, tg, tb)
		shownPlayers = shownPlayers or e.players
	end
	if shownPlayers then tip:AddLine(L["Chances Recorded by Players"], Color("OFF")) end
end

-- A material your gathering professions take in a zone (G.ZoneList's row), in the game's gathering
-- color for your skill; a click sets a waypoint on its busiest spot there. Open water says the
-- item's chance there (the zone's open-water table: G.Drops).
local function MaterialRow(d, zone, r, indent)
	local GT = ns.GatherTips
	local name = PlainName(r.item, d)
	local what = LineName(r.line)
	local skill
	if r.need and r.needHi and r.needHi > r.need then
		skill = L["%s %d to %d"]:format(what, r.need, r.needHi)
	elseif r.need then
		skill = L["%s %d"]:format(what, r.need)
	else
		skill = what
	end
	local parts = {}
	if r.difficulty == 0 then parts[#parts + 1] = L["Needs %s"]:format(skill) else parts[#parts + 1] = skill end
	if r.kind == "water" then
		local _, own = ns.Gathering.Drops(r.item, r.keys)
		parts[#parts + 1] = own and L["Open Water %s"]:format(GP.PctRange(own.lo, own.hi)) or L["Open Water"]
	elseif r.kind == "mob" then
		parts[#parts + 1] = Plural(r.spawns, "%d Creature", "%d Creatures"):format(r.spawns)
	elseif r.line == FISH then
		parts[#parts + 1] = Plural(r.spawns, "%d Pool", "%d Pools"):format(r.spawns)
	else
		parts[#parts + 1] = Plural(r.spawns, "%d Spawn", "%d Spawns"):format(r.spawns)
	end
	if r.difficulty == 4 then parts[#parts + 1] = L["No More Points"] end
	local sub = table.concat(parts, " · ")
	local row = d:Row({ icon = Icon(r.item), left = name, sub = sub, subInk = "TEXT", indent = indent,
		tip = function(tip)
			if not pcall(tip.SetItemByID, tip, r.item) then tip:SetText(name) end
			tip:AddLine(sub, 1, 1, 1, true)
			GP.ChanceLines(tip, r)
			tip:AddLine(L["Click for a waypoint on its busiest spot."], Color("LABEL"))
			PinHint(tip)
			OffHint(tip)
		end,
		shift = ShiftOff("SetItem", r.item),
		rightClick = true, onClick = Press(zone, r.item) })
	-- (The game's gathering colors: red before you can, then orange, yellow, green and gray.)
	if row and row.left and GT and r.difficulty then
		local c = GT.Color(r.difficulty)
		row.left:SetTextColor(c[1], c[2], c[3])
	end
	return row
end

-- What your crafting queue still needs, less what you hold and what an alt has a list to gather: { [item] = count }.
function GP.Needs()
	local need = {}
	local function Add(item, n)
		if type(item) == "number" and type(n) == "number" and n > 0 then need[item] = (need[item] or 0) + n end
	end
	if ns.Queue and ns.Queue.Needs then
		for item, n in pairs(ns.Queue.Needs()) do Add(item, n) end
	end
	for item, n in pairs(need) do
		local have = ns.Store and ns.Store.Count and ns.Store.Count(item)
		local left = n - (type(have) == "table" and have.mine or 0)
		local promised = left > 0 and ns.Shop and ns.Shop.Promised and ns.Shop.Promised(item)
		if type(promised) == "number" then left = left - promised end
		need[item] = left > 0 and left or nil
	end
	return need
end

-- "Materials for the Queue": what your queue needs that a zone gives, a row each (how many, and
-- who gives it there); a click sets a waypoint on its busiest spot. skip: items the page's Route
-- Needs section shows already (a queued route step needs what the route does: said there once).
-- keep(item, e) (the Gathering page's sections): only the rows it keeps. GP.QueueRows: the rows
-- only; ForQueue draws them (indent: under a section's heading; rows: QueueRows' answer, when read).
function GP.QueueRows(zone, skip, keep)
	local G = ns.Gathering
	local gives = G.ZoneItems(zone)
	local _, offItems = G.Off()
	local rows = {}
	for item, n in pairs(GP.Needs()) do
		local e = gives[item]
		if e and not (offItems and offItems[item]) and not (skip and skip[item]) and (not keep or keep(item, e)) then rows[#rows + 1] = { item = item, n = n, e = e } end
	end
	table.sort(rows, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.item < b.item
	end)
	return rows
end
function GP.ForQueue(d, zone, skip, keep, indent, rows)
	rows = rows or GP.QueueRows(zone, skip, keep)
	if #rows == 0 then return end
	d:Gap(4)
	d:Line(L["Materials for the Queue"], "small", "LABEL", indent)
	for _, r in ipairs(rows) do
		local name, icon = Doc.ItemName(r.item, d)
		local sub
		if r.e.kind == "cloth" or not r.e.line then
			sub = L["Dropped by Creatures"]
		elseif r.e.need then
			sub = L["%s %d"]:format(LineName(r.e.line), r.e.need)
		else
			sub = LineName(r.e.line)
		end
		d:Row({ icon = icon, left = name, right = L["Need %d More"]:format(r.n), rightInk = "WARN",
			sub = sub, subInk = "TEXT", indent = indent,
			tip = function(tip)
				if not pcall(tip.SetItemByID, tip, r.item) then tip:SetText(name) end
				tip:AddLine(L["Click for a waypoint on its busiest spot."], Color("LABEL"))
				PinHint(tip)
				OffHint(tip)
			end,
			shift = ShiftOff("SetItem", r.item),
			rightClick = true, onClick = Press(zone, r.item) })
	end
end

-- A list of materials by category (Gathering.lua's G.Category: the item's own class, else what gives
-- it), each category a heading that folds (D:Fold, key "<section>/<category>", its count while
-- folded), in G.CATEGORIES' order. Open to start: the categories of your own gathering professions,
-- and Cloth (anyone takes it). A list of one category is drawn as it is, with no heading.
-- rows: { { item, ... } }; draw(d, row, indent) draws one. o (the Gathering page's sections): indent
-- (the rows' own; the headings 8 more), own (the section's profession's category: its rows first,
-- with no heading, as the section's own heading names it already).
local CATEGORY_TITLE = { herb = L["Herbs"], ore = L["Ore & Stone"], leather = L["Leather & Hides"], fish = L["Fish"],
	cloth = L["Cloth"], cook = L["Cooking"], other = L["Other"] }
GP.CATEGORY_TITLE = CATEGORY_TITLE
function GP.Grouped(d, section, rows, draw, o)
	local G = ns.Gathering
	local base = o and o.indent or nil
	local own = o and o.own or nil
	local by, kinds = {}, 0
	for _, r in ipairs(rows) do
		local c = G.Category(r.item)
		if not by[c] then
			by[c] = {}
			kinds = kinds + 1
		end
		table.insert(by[c], r)
	end
	if kinds <= 1 then
		for _, r in ipairs(rows) do draw(d, r, base) end
		return
	end
	if own and by[own] then
		for _, r in ipairs(by[own]) do draw(d, r, base) end
	end
	local have = G.Skills()
	for _, c in ipairs(G.CATEGORIES) do
		local list = by[c]
		if list and c ~= own then
			local line = G.CATEGORY_LINE[c]
			local open = c == "cloth" or (line ~= nil and have[line] ~= nil)
			if d:Fold({ key = section .. "/" .. c, title = CATEGORY_TITLE[c], open = open, redraw = Redraw,
				indent = (base or 0) + 8, gap = 2, count = Plural(#list, "%d Item", "%d Items"):format(#list) }) then
				for _, r in ipairs(list) do draw(d, r, (base or 0) + 16) end
			end
		end
	end
end

-- A zone's list for some of your gathering professions (lines: { [line] = true }, all of yours when
-- left out), by category (GP.Grouped; section: the fold keys' first part), then what your queue
-- needs from it (skip: GP.ForQueue's).
function GP.ZoneRows(d, zone, lines, skip, section)
	local G = ns.Gathering
	local rows = {}
	for _, r in ipairs(G.ZoneList(zone)) do
		if not lines or lines[r.line] then rows[#rows + 1] = r end
	end
	local shown = #rows
	GP.Grouped(d, section or "zone", rows, function(doc, r, indent) MaterialRow(doc, zone, r, indent) end)
	if shown == 0 then
		d:Line(L["Nothing here for your gathering professions."], "small", "OFF")
	end
	GP.ForQueue(d, zone, skip)
end

-- Farm Loop (Professionally Lost's "Farm: pick what to gather"): the zone's herbs and ore, a press
-- picks or drops one; with any picked, the map's loop walks only the nodes giving them
-- (GatherLoop.Farm). Picks are kept per character, whatever the zone. o (the Gathering page's
-- sections): indent, sole (the section's profession: a pick from another zone listed only in the
-- section of its category's profession, G.Category, so it is listed once).
local function SoleOf(item) return ns.Gathering.CATEGORY_LINE[ns.Gathering.Category(item)] end
function GP.Farm(d, zone, lines, o)
	local G, Loop = ns.Gathering, ns.GatherLoop
	if not (Loop and Loop.SetFarm) then return end
	if lines and not (lines[HERB] or lines[MINE]) then return end
	local base = o and o.indent or 0
	local sole = o and o.sole or nil
	local picks = Loop.Farm()
	local rows, seen = {}, {}
	for _, r in ipairs(zone and G.ZoneList(zone) or {}) do
		if (r.line == HERB or r.line == MINE) and (not lines or lines[r.line]) and not seen[r.item] then
			seen[r.item] = true
			rows[#rows + 1] = r
		end
	end
	-- (A pick from another zone still counts: listed so it can be dropped.)
	for item in pairs(picks) do
		if not seen[item] and (not sole or SoleOf(item) == sole) then rows[#rows + 1] = { item = item } end
	end
	if #rows == 0 then return end
	d:Gap(4)
	d:Line(L["Farm Loop"], "small", "LABEL", base)
	d:Line(L["Picked items set the map loop."], "tiny", "TEXT", base)
	for _, r in ipairs(rows) do
		local on = picks[r.item] == true
		d:Row({ icon = Icon(r.item), left = PlainName(r.item, d), right = on and L["Picked"] or L["Pick"],
			rightInk = on and "GOOD" or "ACCENT", indent = base + 8,
			onClick = function() Loop.SetFarm(r.item, not on) end })
	end
	if Loop.FarmOn() then
		d:Buttons({ { text = L["Clear Picks"], onClick = function() Loop.SetFarm(nil) end } }, base + 8)
	end
end

-- Route Patterns Here: the kept routes' patterns a vendor in this zone sells (RouteExtras.PatternsIn),
-- a row a vendor; a press sets a waypoint on it.
function GP.Patterns(d)
	local X, W = ns.RouteExtras, ns.Where
	local zone = W and W.HereZone and W.HereZone()
	local list = X and X.PatternsIn and zone and X.PatternsIn(zone) or {}
	if #list == 0 then return end
	d:Heading(L["Route Patterns Here"])
	for _, e in ipairs(list) do
		local names = {}
		for _, spell in ipairs(e.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = e.name, leftInk = "VALUE", right = tostring(#e.spells), rightInk = "ACCENT",
			sub = table.concat(names, ", "), subInk = "TEXT",
			tip = function(tip)
				tip:SetText(e.name)
				for _, n in ipairs(names) do tip:AddLine(n, 1, 1, 1) end
				tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
			end,
			onClick = function() if W.Go then W.Go(e.name, e.place) end end })
	end
end

-- How many of a zone's materials a page lists (GP.ZoneRows' rows): a folded heading's count.
local function ItemCount(zone, lines)
	local n = 0
	for _, r in ipairs(ns.Gathering.ZoneList(zone)) do
		if not lines or lines[r.line] then n = n + 1 end
	end
	return n > 0 and Plural(n, "%d Item", "%d Items"):format(n) or nil
end

-- In This Zone: what you can gather where you are. A heading that folds (open to start).
function GP.Here(d, lines, skip)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	local zone = G.Here()
	local name = zone and G.ZoneName(zone)
	if not d:Fold({ key = "here", title = L["In This Zone"], open = true, redraw = Redraw,
		count = function() return name and ItemCount(zone, lines) or nil end }) then return end
	if not name then
		d:Line(L["Nothing to gather in this zone, or it isn't known."], "small", "OFF")
		return
	end
	d:Line(name, "body", "VALUE")
	GP.ZoneRows(d, zone, lines, skip, "here")
	GP.Farm(d, zone, lines)
end

-- Plan Another Zone: a picker of every zone, and the same list for the one picked (kept while you
-- play, until you pick another).
local planned
-- (A planned zone since blacklisted is planned no more: Ignore.lua.)
local function DropPlanned()
	local offZones = ns.Gathering.Off()
	if planned and offZones and offZones[planned] then planned = nil end
end
function GP.Planned() return planned end
function GP.Plan(zone)
	planned = zone
	Redraw()
end
function GP.Planner(d, lines, skip)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	DropPlanned()
	-- (Folded to start: a heading that opens.)
	if not d:Fold({ key = "plan", title = L["Plan Another Zone"], redraw = Redraw,
		count = function() return planned and ItemCount(planned, lines) or nil end }) then return end
	if GP.ZonePicker(d, L["Zone"]) == "" then
		d:Line(L["Pick a zone to see what your gathering professions find there."], "small", "TEXT")
		return
	end
	GP.ZoneRows(d, planned, lines, skip, "plan")
end

-- The zone picker (label: its word), every zone to pick; returns the key picked ("" for none).
function GP.ZonePicker(d, label)
	local G = ns.Gathering
	local keys, values = { "" }, { [""] = L["Pick a Zone"] }
	for _, zone in ipairs(G.Zones()) do
		local name = G.ZoneName(zone)
		local info = ns.GatherZones[zone]
		if name then
			local key = tostring(zone)
			keys[#keys + 1] = key
			values[key] = info and info.lo and L["%s (%d to %d)"]:format(name, info.lo, info.hi) or name
		end
	end
	local current = planned and values[tostring(planned)] and tostring(planned) or ""
	d:Pickers({ { label = label, keys = keys, values = values, current = current,
		onPick = function(key) GP.Plan(tonumber(key)) end } })
	return current
end

-- ---------------------------------------------------------------------------------------------
-- The gathering Leveling Guides: Herbalism, Mining, Skinning and Fishing
-- ---------------------------------------------------------------------------------------------

-- A gathering profession's train stops, by the skill they're learned from: { { at, text }, ... }.
-- Journeyman, Expert and Artisan from its trainers (at 50, 125 and 200, the level Ranks.lua says
-- or the game's 10, 20 and 35); Fishing's Expert a book and its Artisan a quest (FISHING_RANKS).
function GP.Stops(line, d)
	local out = {}
	for _, cap in ipairs({ 150, 225, 300 }) do
		local book = line == FISH and GP.FISHING_RANKS[cap - 75]
		local name = RankName(cap)
		if book and book.item then
			out[#out + 1] = { at = book.skill, text = L["%s: buy and read %s for %s."]:format(Doc.SkillAt(book.skill, book.level),
				Doc.ItemName(book.item, d), name) }
		elseif book and book.quest then
			local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(book.quest)
			if type(title) ~= "string" or title == "" then
				local names = ns.PolestarNames and ns.PolestarNames.quest
				title = type(names) == "table" and type(names[book.quest]) == "string" and names[book.quest] or L["Quest %d"]:format(book.quest)
			end
			out[#out + 1] = { at = book.skill, text = L["%s: %s comes from a quest, \"%s\"."]:format(Doc.SkillAt(book.skill, book.level),
				name, title) }
		else
			local rec = ns.Ranks and ns.Ranks[line] and ns.Ranks[line][cap]
			local at = type(rec) == "table" and rec.at or cap - 100
			local level = GP.RankLevel(line, cap)
			out[#out + 1] = { at = at, text = L["%s: train %s."]:format(Doc.SkillAt(at, level), name) }
		end
	end
	return out
end

-- The Leveling Guide of a gathering profession of yours (p: WindowMenu's MyProfessions entry): the
-- stretches from your skill to 300 (G.Ladder), each with its zones for your level now (a press: a
-- waypoint on the busiest spot of what gives the points), how many finds or catches it takes (a
-- count, never effort), and the train stops where they fall. The stretch you're in is marked.
-- key: its fold's key (one per profession on the Gathering page), else "guide"; indent: under a section.
function GP.Guide(d, p, key, indent)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	local line, skill = p.game, p.skill or 0
	if (p.max or 0) >= 300 and skill >= 300 then return end
	local bands = G.Stretches(line, math.max(1, skill))
	if #bands == 0 then return end
	-- (Folded to start: a heading that opens, with how it is made in its tooltip.)
	if not d:Fold({ key = key or "guide", title = L["Leveling Guide"], redraw = Redraw, indent = indent,
		count = Plural(#bands, "%d Band", "%d Bands"):format(#bands),
		tip = function(tip)
			tip:SetText(L["Leveling Guide"])
			tip:AddLine(L["Each skill band with the zones giving the most points at your level: from gathering guides, your faction's leveling path and what spawns there. Click a zone for a waypoint."], 1, 1, 1, true)
			tip:AddLine(L["Right-click a zone (Y on a controller) to pin it: the game's map pin, on the minimap, world map and navigation marker."], Color("LABEL"))
		end }) then return end
	local stops = GP.Stops(line, d)
	local said = {}
	for i, b in ipairs(bands) do
		local here = i == 1
		d:Gap(4)
		local head = L["Skill %d to %d"]:format(b.from, b.to)
		if here then head = head .. " · " .. L["Now"] end
		if b.gathers then
			head = head .. " · " .. (line == FISH and L["About %d Catches"] or L["About %d Finds"]):format(b.gathers)
		end
		d:Line(head, "body", here and "GOOD" or "VALUE")
		if b.level then d:Line(L["Reach Level %d First"]:format(b.level), "small", "WARN", 12) end
		for _, z in ipairs(b.zones) do
			local sub, full = GP.ZoneWhy(z, line, d)
			GP.ZoneRow(d, z.zone, z.best and z.best.item, sub, 12, full)
		end
		if #b.zones == 0 then d:Line(L["No zone is known for this band."], "small", "OFF", 12) end
		-- (A train stop in this stretch, under its zones.)
		for j, st in ipairs(stops) do
			if not said[j] and st.at >= b.from and st.at < b.to then
				said[j] = true
				d:Line(st.text, "small", skill >= st.at and (p.max or 0) <= st.at + 25 and "WARN" or "LABEL", 12)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Route Needs: what the crafting routes still need that can be gathered
-- ---------------------------------------------------------------------------------------------

-- Every item the routes need to their targets that a gathering source gives: { { item, need, have,
-- lines = { [line] = n } } }, most still to get first. Only the routes already worked out are read
-- (Route.Needs(true)): this page never starts a solve.
function GP.RouteRows()
	local R, G = ns.Route, ns.Gathering
	local needs = R and R.Needs and R.Needs(true)
	local out = {}
	if type(needs) ~= "table" or not G then return out end
	local _, offItems = G.Off()
	for item, e in pairs(needs) do
		local need, have = tonumber(e.need) or 0, tonumber(e.have) or 0
		if need > have and not (offItems and offItems[item]) and G.Farmable(item) then
			out[#out + 1] = { item = item, need = need, have = have, lines = e.lines or {} }
		end
	end
	table.sort(out, function(a, b)
		local la, lb = a.need - a.have, b.need - b.have
		if la ~= lb then return la > lb end
		return a.item < b.item
	end)
	return out
end

-- A Route Needs row: the item, have / need on the right, which routes need how many under it; a
-- click sets a waypoint on the busiest spot of the best zone to farm it.
local function RouteRow(doc, r, indent)
	local G = ns.Gathering
	local name, icon = Doc.ItemName(r.item, doc)
	local parts, order = {}, {}
	for line in pairs(r.lines) do order[#order + 1] = line end
	table.sort(order)
	for _, line in ipairs(order) do parts[#parts + 1] = L["%s %d"]:format(LineName(line), r.lines[line]) end
	-- (An alt has a list with it: said, the count stays the route's.)
	parts[#parts + 1] = ns.Pages and ns.Pages.WaitWord and ns.Pages.WaitWord(r.item) or nil
	local sub = table.concat(parts, " · ")
	local best = (G.Farm(r.item) or {})[1]
	doc:Row({ icon = icon, left = name, right = ("%d / %d"):format(r.have, r.need), rightInk = "WARN",
		sub = sub ~= "" and sub or nil, subInk = "TEXT", indent = indent,
		tip = function(tip)
			if not pcall(tip.SetItemByID, tip, r.item) then tip:SetText(name) end
			if best and G.ZoneName(best.zone) then tip:AddLine(G.ZoneName(best.zone), 1, 1, 1) end
			GP.FromLines(tip, r.item)
			tip:AddLine(L["Click for a waypoint on its busiest spot."], Color("LABEL"))
			PinHint(tip)
			OffHint(tip)
		end,
		shift = ShiftOff("SetItem", r.item),
		rightClick = best ~= nil or nil, onClick = best and Press(best.zone, r.item) or nil })
end

-- The Route Needs rows one gathering profession gathers (line): those of its category (G.Category,
-- G.CATEGORY_LINE), as the Gathering page's sections sort them (GP.PartSections).
function GP.RouteRowsFor(line)
	local G = ns.Gathering
	local out = {}
	if not G then return out end
	for _, r in ipairs(GP.RouteRows()) do
		if G.CATEGORY_LINE[G.Category(r.item)] == line then out[#out + 1] = r end
	end
	return out
end

-- The section: a row an item (RouteRow); rows: those to show (all of GP.RouteRows when left out).
-- Returns the set of items it drew ({ [item] = true }), so the page's queue rows don't list them again.
function GP.RouteNeeds(d, rows)
	local shown = {}
	local G = ns.Gathering
	if not (G and G.Has()) then return shown end
	rows = rows or GP.RouteRows()
	if #rows == 0 then return shown end
	-- (Folded to start. Its items are still left out of Materials for the Queue: said here, once.)
	for _, r in ipairs(rows) do shown[r.item] = true end
	if not d:Fold({ key = "routes", title = L["Route Needs"], redraw = Redraw,
		count = Plural(#rows, "%d Item", "%d Items"):format(#rows) }) then return shown end
	GP.Grouped(d, "routes", rows, RouteRow)
	return shown
end

-- ---------------------------------------------------------------------------------------------
-- Blacklist: the zones and materials the player never wants suggested (Ignore.lua)
-- ---------------------------------------------------------------------------------------------

local showList = false   -- (the options' Farming Blacklist: the section opens unfolded, once)
function GP.OpenBlacklist()
	showList = true
	if ns.Window and ns.Window.ShowGather then ns.Window.ShowGather(Win().GATHERING) end
end

-- The materials to pick from, by category: { [category] = { item, ... } } (Data's GatherItems, every
-- material a source gives, less the ones on the list).
local function Pickable(off)
	local G = ns.Gathering
	local by = {}
	for item in pairs(type(ns.GatherItems) == "table" and ns.GatherItems or {}) do
		if not (off and off[item]) and G.Farmable(item) then
			local c = G.Category(item)
			by[c] = by[c] or {}
			table.insert(by[c], item)
		end
	end
	return by
end

-- A section that folds: a zone picker and a material picker (its type first) that add, then what is
-- on the list, a press taking it off.
function GP.Blacklist(d)
	local G, I = ns.Gathering, ns.Ignore
	if type(I) ~= "table" or type(I.SetZone) ~= "function" or not (G and G.Has()) then return end
	if showList then
		showList = false
		d.state.fold = d.state.fold or {}
		d.state.fold.blacklist = true
	end
	local offZones, offItems = G.Off()
	local zones, items = {}, {}
	for zone in pairs(offZones or {}) do zones[#zones + 1] = { id = zone, name = G.ZoneName(zone) or tostring(zone) } end
	for item in pairs(offItems or {}) do items[#items + 1] = { id = item, name = PlainName(item), icon = Icon(item) } end
	local n = #zones + #items
	if not d:Fold({ key = "blacklist", title = L["Blacklist"], redraw = Redraw,
		count = n > 0 and Plural(n, "%d Item", "%d Items"):format(n) or nil }) then return end
	d:Line(L["Never suggested for farming, leveling, map loops or gathered routes."], "small", "TEXT")
	d:Gap(2)
	local function ByName(a, b) return ns.NameLess(a.name, b.name) end
	-- (Zones: G.Zones leaves the blacklisted ones out.)
	local open = {}
	for _, zone in ipairs(G.Zones()) do
		local name = G.ZoneName(zone)
		if name then open[#open + 1] = { id = zone, name = name } end
	end
	table.sort(open, ByName)
	local function Picker(label, prompt, list, pick)
		local keys, values = { "" }, { [""] = prompt }
		for _, e in ipairs(list) do
			local key = tostring(e.id)
			keys[#keys + 1], values[key] = key, e.name
		end
		return { label = label, keys = keys, values = values, current = "",
			onPick = function(key) if key ~= "" then pick(tonumber(key), true) end end }
	end
	d:Pickers({ Picker(L["Zone"], L["Pick a Zone"], open, I.SetZone) })
	local by = Pickable(offItems)
	local kinds, words = {}, {}
	for _, c in ipairs(G.CATEGORIES) do
		if by[c] then kinds[#kinds + 1], words[c] = c, CATEGORY_TITLE[c] end
	end
	if #kinds > 0 then
		local kind = by[d.state.offKind] and d.state.offKind or kinds[1]
		local list = {}
		for _, item in ipairs(by[kind]) do list[#list + 1] = { id = item, name = PlainName(item, d) } end
		table.sort(list, ByName)
		d:Pickers({ { label = L["Material Type"], keys = kinds, values = words, current = kind, onPick = function(key)
			d.state.offKind = key
			Redraw()
		end }, Picker(L["Material"], L["Pick a Material"], list, I.SetItem) })
	end
	local function Rows(title, list, put)
		if #list == 0 then return end
		table.sort(list, ByName)
		d:Line(title, "small", "LABEL", 8)
		for _, e in ipairs(list) do
			d:Row({ icon = e.icon, left = e.name, leftInk = "VALUE", right = L["Remove"], rightInk = "ACCENT", indent = 8,
				onClick = function() put(e.id, false) end })
		end
	end
	Rows(L["Zones"], zones, I.SetZone)
	Rows(L["Materials"], items, I.SetItem)
end

-- ---------------------------------------------------------------------------------------------
-- The Gathering page: every gathering profession of yours together
-- ---------------------------------------------------------------------------------------------

-- Your gathering professions (WindowMenu's MyProfessions entries), in the game's order as the
-- professions page lists them (MyProfessions: GetProfessions' slots; owner 2026-12-10). Was
-- Herbalism, Mining, Skinning, Fishing.
function GP.Mine()
	local out = {}
	local W = Win()
	for _, p in ipairs(W and W.MyProfessions and W.MyProfessions() or {}) do
		if GATHER[p.game] then out[#out + 1] = p end
	end
	return out
end

-- Whether the Gathering page has something to show: a gathering profession of yours, and the
-- gathering data (there, or installed and on: it loads when the page first draws, G.Has, so building
-- the professions menu never loads it); or a list another character sent this one, whatever it can gather.
-- (The lists UI/WorkListPage.lua draws there: not closed, and of a finished one, some not marked as sent yet.)
local function Listed()
	local W = ns.WorkLists
	if not (W and W.For and W.Status) then return false end
	for _, l in ipairs(W.For()) do
		if l.kind == "gather" and not l.closed then
			if W.Status(l.id) ~= "done" then return true end
			for _, i in ipairs(l.items) do
				if i.done > math.max(i.sent, i.got) then return true end
			end
		end
	end
	return false
end
function GP.Has()
	local G = ns.Gathering
	if (G ~= nil and #GP.Mine() > 0 and G.Available()) or Listed() then return true end
	-- (All of it marked as sent, and that press can still be taken back: its Undo is on this page.)
	local P = ns.WorkListPage
	return P ~= nil and P.CanUndo ~= nil and P.CanUndo() == true
end
-- Its icon: your first gathering profession's.
function GP.Icon()
	local p = GP.Mine()[1]
	return p and p.icon or nil
end

-- One of your gathering professions in a line: where to level it now, or its train stop when it
-- waits on one.
local function Short(p)
	local G = ns.Gathering
	local skill, cap = p.skill or 0, p.max or 0
	if cap >= 300 and skill >= cap then return L["%s is at its top skill."]:format(p.name), "GOOD" end
	if cap > 0 and skill >= cap then
		local book = p.game == FISH and GP.FISHING_RANKS[cap]
		return L["Capped: Learn %s Next"]:format(RankName(book and book.rank or cap + 75)), "WARN"
	end
	local z = G.LevelZones(p.game, math.max(1, skill))[1]
	local name = z and G.ZoneName(z.zone)
	if name then return L["Level It in %s"]:format(name), "ACCENT" end
	return L["No known zone gives points at your skill now."], "OFF"
end

-- The page: one zone picker, then a section that folds for each of your gathering professions (its
-- heading its row: a press folds it), the first still gaining points open; then Other Materials.
-- Since 2026-12-16 (routes redesign 9b, owner answer 9) it is the ONE Gathering page: a gathering
-- profession's own page (its chip, its row on the Professions page: Menu.GatherPage) is this page with
-- that profession's section open (focus: its line), and each section holds what that page had:
-- Leveling (the train stop and the zones giving points now) and the Leveling Guide (both folded), its
-- camping items, then its zones and Route Needs.
local focused       -- the profession the page last opened on (its section opened once for it)
function GP.PartPage(d, focus)
	-- (First what other characters sent this one to gather: UI/WorkListPage.lua, which draws nothing with no list.)
	local listed = ns.WorkListPage and ns.WorkListPage.Gathering and ns.WorkListPage.Gathering(d) == true
	local G = ns.Gathering
	local mine = GP.Mine()
	-- (No gathering profession: the lists are the whole page.)
	if listed and #mine == 0 then return end
	if not (G and G.Has()) then
		-- (The gathering tables are their own addon, loaded on the first need, never in a fight:
		-- DataLink.lua. Asked in one, they load as it ends and this page is drawn again.)
		local title = ns.GATHER_TITLE or "Glowey's Recipes: Gathering Data"
		if ns.GatherState and ns.GatherState() == "wait" then
			d:Line(L["%s loads when the fight ends."]:format(title), "body", "OFF")
		else
			d:Line(L["%s is missing or turned off."]:format(title), "body", "WARN")
		end
		return
	end
	if #mine == 0 then
		d:Line(L["No gathering profession: learn Herbalism, Mining, Skinning or Fishing from their trainers."], "small", "OFF")
		GP.Blacklist(d)
		return
	end
	if ns.Pages and ns.Pages.PinButtons then ns.Pages.PinButtons(d) end
	-- (One zone picker for every section: a zone is picked once, and each section lists what its
	-- profession finds there.)
	GP.ZonePicker(d, L["Plan Another Zone"])
	GP.Blacklist(d)
	local here = G.Here()
	if not (here and G.ZoneName(here)) then
		here = nil
		d:Line(L["Nothing to gather in this zone, or it isn't known."], "small", "OFF")
	end
	DropPlanned()
	local secs, skip = GP.PartSections(mine, here, planned)
	local first = GP.LevelingFirst(mine)
	-- (Opened on a profession: its section open, once each time it is asked for; folded by a press after.)
	if focus ~= focused then
		focused = focus
		if focus and type(d.state) == "table" then
			d.state.fold = d.state.fold or {}
			d.state.fold["gather/" .. focus] = true
		end
	end
	for _, s in ipairs(secs) do
		local p = s.prof
		local key = "gather/" .. (p and p.game or "other")
		local count = s.items > 0 and Plural(s.items, "%d Item", "%d Items"):format(s.items) or nil
		local open
		if p then
			local sub, ink = Short(p)
			open = d:Fold({ key = key, title = p.name, icon = p.icon, leftInk = "VALUE",
				open = (focus and p.game == focus) or (not focus and p == first),
				right = (p.max or 0) > 0 and ("%d / %d"):format(p.skill or 0, p.max) or tostring(p.skill or 0),
				sub = sub, subInk = ink, count = count, redraw = Redraw,
				tip = function(tip)
					tip:SetText(p.name)
					tip:AddLine(sub, 1, 1, 1, true)
				end })
		else
			open = d:Fold({ key = key, title = L["Other Materials"], count = count, redraw = Redraw })
		end
		if open then
			if p then GP.SectionTop(d, p, key) end
			GP.DrawSection(d, s, key, skip)
			if p then GP.Guide(d, p, key .. "/guide", PART_INDENT) end
		end
	end
	GP.Patterns(d)
end

-- A profession's section, before its zones: Leveling (folded: the train stop and the zones giving
-- points now, as its own page had them) and its camping items (Camp.lua's, open).
function GP.SectionTop(d, p, key)
	if d:Fold({ key = key .. "/level", title = L["Leveling"], redraw = Redraw, indent = PART_INDENT, gap = 4 }) then
		GP.Leveling(d, p, true)
	end
	if ns.Camp and ns.Camp.Has and ns.Camp.Has(p.game) then ns.Camp.Section(d, p.game, Redraw) end
end

-- The profession the Gathering page opens to start: the first of yours (game order) still gaining
-- points (under its cap), else the first.
function GP.LevelingFirst(mine)
	for _, p in ipairs(mine) do
		if (p.max or 0) > 0 and (p.skill or 0) < p.max then return p end
	end
	return mine[1]
end

-- The Gathering page's sections (owner 2026-12-10: one a gathering profession of yours, then the
-- rest): { { prof (nil: Other Materials), own (its category), here, plan = { zone, rows, queue },
-- routes = { RouteRows' rows }, items (how many items in all) } }, only Other Materials left out
-- when it has nothing. here, plan: the zones (nil for none). Also returns the Route Needs items
-- ({ [item] = true }): whatever section shows them, folded or not, Materials for the Queue leaves
-- them out (said once).
-- A material is a section's when:
--   In This Zone, Plan Another Zone: the zone's own row is that profession's (G.ZoneList's line);
--     a queue material, the source the zone gives it by (G.ZoneItems' line); none (cloth, what
--     creatures drop) or a profession not yours: Other Materials;
--   Route Needs: its category's profession (G.Category, G.CATEGORY_LINE), when yours; else Other.
local OWN = { [HERB] = "herb", [MINE] = "ore", [SKIN] = "leather", [FISH] = "fish" }
GP.OWN = OWN
function GP.PartSections(mine, here, plan)
	local G = ns.Gathering
	local have = {}
	for _, p in ipairs(mine) do have[p.game] = true end
	local routes = GP.RouteRows()
	local skip = {}
	for _, r in ipairs(routes) do skip[r.item] = true end
	local function LineOf(item)
		local line = G.CATEGORY_LINE[G.Category(item)]
		return line and have[line] and line or nil
	end
	local secs = {}
	local function Section(p)
		local line = p and p.game or nil
		local s = { prof = p, own = line and OWN[line] or nil, routes = {} }
		local seen, items = {}, 0
		local function Count(item)
			if not seen[item] then
				seen[item] = true
				items = items + 1
			end
		end
		local function keep(_, e)
			if line then return e.line == line end
			return not (e.line and have[e.line])
		end
		local function Zone(zone)
			if not zone then return nil end
			local rows = {}
			if line then
				for _, r in ipairs(G.ZoneList(zone)) do if r.line == line then rows[#rows + 1] = r end end
			end
			local queue = GP.QueueRows(zone, skip, keep)
			if #rows + #queue == 0 then return nil end
			for _, r in ipairs(rows) do Count(r.item) end
			for _, r in ipairs(queue) do Count(r.item) end
			return { zone = zone, rows = rows, queue = queue }
		end
		s.here, s.plan = Zone(here), Zone(plan)
		for _, r in ipairs(routes) do
			if LineOf(r.item) == line then
				s.routes[#s.routes + 1] = r
				Count(r.item)
			end
		end
		s.items = items
		return s
	end
	for _, p in ipairs(mine) do secs[#secs + 1] = Section(p) end
	local rest = Section(nil)
	if rest.here or rest.plan or #rest.routes > 0 then secs[#secs + 1] = rest end
	return secs, skip
end

-- A section's lists under its heading (s: PartSections' entry; key: its fold key): In This Zone,
-- Plan Another Zone and Route Needs, each a heading that folds only when the section has more than
-- one of them (else just its rows); its rows by category, its own category's first with no heading.
function GP.DrawSection(d, s, key, skip)

	local G = ns.Gathering
	local line = s.prof and s.prof.game or nil
	local o = { indent = PART_INDENT, own = s.own }
	local blocks = {}
	if s.here then blocks[#blocks + 1] = { key = "here", title = L["In This Zone"], open = true, z = s.here } end
	if s.plan then blocks[#blocks + 1] = { key = "plan", title = L["Plan Another Zone"], open = true, z = s.plan } end
	if #s.routes > 0 then blocks[#blocks + 1] = { key = "routes", title = L["Route Needs"], routes = s.routes } end
	if #blocks == 0 then
		local name = s.prof and s.prof.name or L["Other Materials"]
		d:Line(L["Nothing here for %s."]:format(name), "small", "OFF", PART_INDENT)
		return
	end
	local headed = #blocks > 1
	for _, b in ipairs(blocks) do
		local bkey = key .. "/" .. b.key
		local n = b.z and (#b.z.rows + #b.z.queue) or #(b.routes or {})
		if not headed or d:Fold({ key = bkey, title = b.title, open = b.open == true, redraw = Redraw, indent = PART_INDENT,
			gap = 4, count = Plural(n, "%d Item", "%d Items"):format(n) }) then
			if b.z then
				local zone = b.z.zone
				d:Line(G.ZoneName(zone) or "", "body", "VALUE", PART_INDENT)
				GP.Grouped(d, bkey, b.z.rows, function(doc, r, indent) MaterialRow(doc, zone, r, indent) end, o)
				GP.ForQueue(d, zone, skip, nil, PART_INDENT, b.z.queue)
				if b.key == "here" and (line == HERB or line == MINE) then
					GP.Farm(d, zone, { [line] = true }, { indent = PART_INDENT, sole = line })
				end
			else
				GP.Grouped(d, bkey, b.routes, RouteRow, o)
			end
		end
	end
end

-- A gathering profession's sections under its card (p: WindowMenu's MyProfessions entry; Menu.GatherPage):
-- Leveling, then middle(d) when given (its camping items, or how to open its recipes), then In This
-- Zone (open), Plan Another Zone, Route Needs (only this profession's materials, as its section on
-- the Gathering page) and the Leveling Guide (folded). Route Needs' items are left out of the zones'
-- queue materials, as on the Gathering page.
function GP.Sections(d, p, middle)
	GP.Leveling(d, p)
	if middle then middle(d) end
	local lines = { [p.game] = true }
	local routes = GP.RouteRowsFor(p.game)
	local skip = {}
	for _, r in ipairs(routes) do skip[r.item] = true end
	GP.Here(d, lines, skip)
	GP.Planner(d, lines, skip)
	GP.RouteNeeds(d, routes)
	GP.Guide(d, p)
	GP.Blacklist(d)
end
