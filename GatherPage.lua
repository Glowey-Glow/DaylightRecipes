-- The gathering pages: what a gathering profession's page shows (Herbalism, Mining, Skinning,
-- Fishing: WindowMenu.lua's Menu.GatherPage draws them through here), from Gathering.lua's answers:
--   Leveling           the next train stop, and the zones to gather in now to raise the skill (your
--                      faction's leveling path and a gathering guide's bands, GatherLanes.lua, with
--                      the zone's spawns that still give points), a click for a waypoint;
--   In This Zone       what you can gather where you are, a row a material in the game's gathering
--                      color for your skill, with its spawns; "For Your Guides": what your crafting
--                      queue and your Leveling Guides still need that this zone gives;
--   Plan Another Zone  a picker of every zone: the same list for the one picked;
--   Leveling Guide     the profession's skill bands first to last, each with its zones and a
--                      waypoint, and the train stops where they fall.
-- And the Gathering page (GP.PartPage, an entry beside Camping): every gathering profession of
-- yours, a row each (a press opens its page), with In This Zone and Plan Another Zone for them all.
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
GP.FISHING_RANKS = {
	[150] = { item = 16083, npc = 2626, skill = 125, level = 20, rank = 225 },
	[225] = { quest = 6607, npc = 12919, skill = 225, level = 35, rank = 300 },
}
local RANK_LEVEL = { [150] = 10, [225] = 20, [300] = 35 }

-- The character level a gathering profession's rank asks (Ranks.lua's word where it has the
-- profession: Mining asks none), or nil.
function GP.RankLevel(line, cap)
	local rec = ns.Ranks and ns.Ranks[line] and ns.Ranks[line][cap]
	if type(rec) == "table" then return rec.level end
	return RANK_LEVEL[cap]
end
local function RankName(cap) return ns.Plan and ns.Plan.RankName(cap) or L["the next rank"] end

-- Someone to go to (a trainer, a book's vendor, a quest giver) as a row: a click for a waypoint.
local function WhoRow(d, who, place, indent)
	local located = place and place.mapID
	d:Row({ left = who, leftInk = "TEXT", indent = indent,
		sub = place and (located and ("%s (%d, %d)"):format(place.zone, place.x + 0.5, place.y + 0.5) or place.zone) or nil,
		subInk = located and "ACCENT" or "OFF",
		tip = located and function(tip)
			tip:SetText(who)
			tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
		end or nil,
		onClick = located and function() ns.Where.Go(who, place) end or nil })
end

-- Where Fishing's next rank comes from, with a click to set a waypoint to who has it.
local function FishingRank(d, r, now)
	local name = RankName(r.rank)
	local text
	if r.item then
		text = L["%s is a book, not a trainer rank: buy %s and read it (skill %d, level %d)."]:format(name,
			Doc.ItemName(r.item, d), r.skill, r.level)
	else
		local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(r.quest)
		if type(title) ~= "string" or title == "" then
			title = ns.PolestarNames and ns.PolestarNames.quest[r.quest] or L["Quest %d"]:format(r.quest)
		end
		text = L["%s comes from a quest, not a trainer: \"%s\" (skill %d, level %d); the fishing trainer in your capital sends you."]:format(
			name, title, r.skill, r.level)
	end
	d:Line(text, now and "body" or "small", now and "WARN" or "TEXT")
	local who, place
	if ns.Where then who, place = ns.Where.Npc(r.npc) end
	if who then WhoRow(d, who, place) end
end

-- The next train stop of a gathering profession of yours (p: WindowMenu's MyProfessions entry):
-- trained at the cap from a trainer of it (Ranks.lua's nearest one where it names them: Mining);
-- Fishing's Expert is a book and its Artisan a quest (FISHING_RANKS).
function GP.TrainStop(d, p)
	local skill, cap = p.skill or 0, p.max or 0
	local book = p.game == FISH and GP.FISHING_RANKS[cap]
	if book and cap < 300 then
		FishingRank(d, book, skill >= cap)
		if skill >= cap then d:Line(L["You're capped at %d until you do."]:format(cap), "small", "TEXT") end
		return
	end
	if cap > 0 and cap < 300 then
		local nextCap = cap + 75
		local name = RankName(nextCap)
		local level = GP.RankLevel(p.game, nextCap)
		if skill >= cap then
			d:Line(level and L["Train %s at a %s trainer (it asks level %d)."]:format(name, p.name, level)
				or L["Train %s at a %s trainer."]:format(name, p.name), "body", "WARN")
			d:Line(L["You're capped at %d until you do."]:format(cap), "small", "TEXT")
		else
			d:Line(level and L["At %d: train %s (level %d)."]:format(cap, name, level)
				or L["At %d: train %s."]:format(cap, name), "small", "TEXT")
		end
		-- (Ranks.lua names who trains it: the nearest of them.)
		local info = ns.Where and ns.Where.RankInfo and ns.Where.RankInfo(p.game, nextCap)
		if info and info.who then WhoRow(d, info.who.name, info.who.place) end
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

-- Why a zone is picked to level in, in a few words: what gives the points there and the skill it
-- asks (Fishing: how sure a catch is), and what put it high (a guide's pick, your leveling path).
function GP.ZoneWhy(z, line, d)
	local parts = {}
	local best = z.best
	if best and best.item then parts[#parts + 1] = PlainName(best.item, d) end
	if line == FISH then
		if z.rate then parts[#parts + 1] = L["catches %d%% of casts"]:format(z.rate * 100 + 0.5) end
	elseif best and best.need then
		parts[#parts + 1] = L["%s %d"]:format(LineName(line), best.need)
	end
	if z.lane then parts[#parts + 1] = L["on your leveling path"]
	elseif z.band then parts[#parts + 1] = L["a gathering guide's pick"] end
	if z.foe then parts[#parts + 1] = L["the other faction's"] end
	return table.concat(parts, " · ")
end

-- A zone to gather in as a row: its name, its levels, why (sub); a click sets a waypoint on the
-- busiest spot of `item` there.
function GP.ZoneRow(d, zone, item, sub, indent)
	local G = ns.Gathering
	local name = G.ZoneName(zone)
	if not name then return nil end
	local info = ns.GatherZones and ns.GatherZones[zone]
	return d:Row({ left = name, leftInk = "VALUE",
		right = info and info.lo and L["Levels %d to %d"]:format(info.lo, info.hi) or "", rightInk = "TEXT",
		sub = sub ~= "" and sub or nil, subInk = "ACCENT", indent = indent,
		tip = function(tip)
			tip:SetText(name)
			if sub and sub ~= "" then tip:AddLine(sub, 1, 1, 1, true) end
			tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
			PinHint(tip)
		end,
		rightClick = true, onClick = Press(zone, item) })
end

-- Leveling: the next train stop, then the zones where your skill gives points now.
function GP.Leveling(d, p)
	local G = ns.Gathering
	d:Heading(L["Leveling"])
	GP.TrainStop(d, p)
	if not (G and G.Has()) then return end
	local skill, cap = p.skill or 0, p.max or 0
	if cap >= 300 and skill >= cap then return end
	local zones = G.LevelZones(p.game, math.max(1, skill))
	if #zones == 0 then
		d:Line(L["No zone is known where your skill gives points now."], "small", "OFF")
		return
	end
	d:Gap(2)
	d:Line(L["Where to gather now, at skill %d:"]:format(skill), "small", "LABEL")
	for _, z in ipairs(zones) do
		GP.ZoneRow(d, z.zone, z.best and z.best.item, GP.ZoneWhy(z, p.game, d))
	end
	if ns.Pages and ns.Pages.PinButtons then ns.Pages.PinButtons(d) end
end

-- ---------------------------------------------------------------------------------------------
-- What a zone gives
-- ---------------------------------------------------------------------------------------------

-- A material your gathering professions take in a zone (G.ZoneList's row), in the game's gathering
-- color for your skill; a click sets a waypoint on its busiest spot there.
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
	if r.difficulty == 0 then parts[#parts + 1] = L["needs %s"]:format(skill) else parts[#parts + 1] = skill end
	if r.kind == "water" then
		parts[#parts + 1] = L["open water"]
	elseif r.kind == "mob" then
		parts[#parts + 1] = Plural(r.spawns, "%d creature", "%d creatures"):format(r.spawns)
	elseif r.line == FISH then
		parts[#parts + 1] = Plural(r.spawns, "%d pool", "%d pools"):format(r.spawns)
	else
		parts[#parts + 1] = Plural(r.spawns, "%d spawn", "%d spawns"):format(r.spawns)
	end
	if r.difficulty == 4 then parts[#parts + 1] = L["no more points"] end
	local sub = table.concat(parts, " · ")
	local row = d:Row({ icon = Icon(r.item), left = name, sub = sub, subInk = "TEXT", indent = indent,
		tip = function(tip)
			if not pcall(tip.SetItemByID, tip, r.item) then tip:SetText(name) end
			tip:AddLine(sub, 1, 1, 1, true)
			tip:AddLine(L["Click for a waypoint on its busiest spot."], Color("LABEL"))
			PinHint(tip)
		end,
		rightClick = true, onClick = Press(zone, r.item) })
	-- (The game's gathering colors: red before you can, then orange, yellow, green and gray.)
	if row and row.left and GT and r.difficulty then
		local c = GT.Color(r.difficulty)
		row.left:SetTextColor(c[1], c[2], c[3])
	end
	return row
end

-- What your crafting queue and your Leveling Guides still need, less what you hold: { [item] = count }.
function GP.Needs()
	local need = {}
	local function Add(item, n)
		if type(item) == "number" and type(n) == "number" and n > 0 then need[item] = (need[item] or 0) + n end
	end
	if ns.Queue and ns.Queue.Needs then
		for item, n in pairs(ns.Queue.Needs()) do Add(item, n) end
	end
	-- (The plans that still count, as Shared With reads them: Pages.LivePlans.)
	for _, plan in pairs(ns.Pages.LivePlans()) do
		for item, n in pairs(plan) do Add(item, n) end
	end
	for item, n in pairs(need) do
		local have = ns.Store and ns.Store.Count and ns.Store.Count(item)
		local left = n - (type(have) == "table" and have.mine or 0)
		need[item] = left > 0 and left or nil
	end
	return need
end

-- "For Your Guides": what your queue and guides need that a zone gives, a row each (how many, and
-- who gives it there); a click sets a waypoint on its busiest spot.
function GP.ForGuides(d, zone)
	local G = ns.Gathering
	local gives = G.ZoneItems(zone)
	local rows = {}
	for item, n in pairs(GP.Needs()) do
		local e = gives[item]
		if e then rows[#rows + 1] = { item = item, n = n, e = e } end
	end
	if #rows == 0 then return end
	table.sort(rows, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.item < b.item
	end)
	d:Gap(4)
	d:Line(L["For Your Guides"], "small", "LABEL")
	for _, r in ipairs(rows) do
		local name, icon = Doc.ItemName(r.item, d)
		local sub
		if r.e.kind == "cloth" or not r.e.line then
			sub = L["Dropped by creatures"]
		elseif r.e.need then
			sub = L["%s %d"]:format(LineName(r.e.line), r.e.need)
		else
			sub = LineName(r.e.line)
		end
		d:Row({ icon = icon, left = name, right = L["need %d more"]:format(r.n), rightInk = "WARN",
			sub = sub, subInk = "TEXT",
			tip = function(tip)
				if not pcall(tip.SetItemByID, tip, r.item) then tip:SetText(name) end
				tip:AddLine(L["Click for a waypoint on its busiest spot."], Color("LABEL"))
				PinHint(tip)
			end,
			rightClick = true, onClick = Press(zone, r.item) })
	end
end

-- A zone's list for some of your gathering professions (lines: { [line] = true }, all of yours when
-- left out), then what your guides need from it.
function GP.ZoneRows(d, zone, lines)
	local G = ns.Gathering
	local shown = 0
	for _, r in ipairs(G.ZoneList(zone)) do
		if not lines or lines[r.line] then
			MaterialRow(d, zone, r)
			shown = shown + 1
		end
	end
	if shown == 0 then
		d:Line(L["Nothing here for your gathering professions."], "small", "OFF")
	end
	GP.ForGuides(d, zone)
end

-- In This Zone: what you can gather where you are.
function GP.Here(d, lines)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	d:Heading(L["In This Zone"])
	local zone = G.Here()
	local name = zone and G.ZoneName(zone)
	if not name then
		d:Line(L["There's nothing to gather in the zone you're in, or it isn't known."], "small", "OFF")
		return
	end
	d:Line(name, "body", "VALUE")
	GP.ZoneRows(d, zone, lines)
end

-- Plan Another Zone: a picker of every zone, and the same list for the one picked (kept while you
-- play, until you pick another).
local planned
function GP.Planned() return planned end
function GP.Plan(zone)
	planned = zone
	Redraw()
end
function GP.Planner(d, lines)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	d:Heading(L["Plan Another Zone"])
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
	d:Pickers({ { label = L["Zone"], keys = keys, values = values, current = current,
		onPick = function(key) GP.Plan(tonumber(key)) end } })
	if current == "" then
		d:Line(L["Pick any zone to see what your gathering professions find there."], "small", "TEXT")
		return
	end
	GP.ZoneRows(d, planned, lines)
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
			out[#out + 1] = { at = book.skill, text = L["At %d: buy and read %s for %s (level %d)."]:format(book.skill,
				Doc.ItemName(book.item, d), name, book.level) }
		elseif book and book.quest then
			local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(book.quest)
			if type(title) ~= "string" or title == "" then
				local names = ns.PolestarNames and ns.PolestarNames.quest
				title = type(names) == "table" and type(names[book.quest]) == "string" and names[book.quest] or L["Quest %d"]:format(book.quest)
			end
			out[#out + 1] = { at = book.skill, text = L["At %d: %s comes from a quest, \"%s\" (level %d)."]:format(book.skill,
				name, title, book.level) }
		else
			local rec = ns.Ranks and ns.Ranks[line] and ns.Ranks[line][cap]
			local at = type(rec) == "table" and rec.at or cap - 100
			local level = GP.RankLevel(line, cap)
			out[#out + 1] = { at = at, text = level and L["At %d: train %s (level %d)."]:format(at, name, level)
				or L["At %d: train %s."]:format(at, name) }
		end
	end
	return out
end

-- The Leveling Guide of a gathering profession of yours (p: WindowMenu's MyProfessions entry): its
-- skill bands first to last (G.Ladder: the gathering guides' bands, your faction's), each with the
-- zones where that skill gives points for your level now (a press: a waypoint on the busiest spot
-- of what gives them), and the train stops where they fall. The band you're in is marked.
function GP.Guide(d, p)
	local G = ns.Gathering
	if not (G and G.Has()) then return end
	local line, skill = p.game, p.skill or 0
	local bands = G.Ladder(line)
	if #bands == 0 then return end
	d:Heading(L["Leveling Guide"])
	d:Line(L["Each skill band with the zones where it gives the most points for your level now: from the gathering guides' zones, your faction's leveling path and what spawns there. Click a zone for a waypoint."], "small", "TEXT")
	d:Line(L["Right-click a zone (Y on a controller) to pin it to the minimap: the game's own map pin, on the minimap, the world map and the navigation marker."], "small", "OFF")
	local stops = GP.Stops(line, d)
	local said = {}
	for _, b in ipairs(bands) do
		local here = skill >= b.from and (skill < b.to or (b.to >= 300 and skill >= 300))
		d:Gap(4)
		local head = L["Skill %d to %d"]:format(b.from, b.to)
		if here then head = head .. " · " .. L["you're here"] end
		d:Line(head, "body", here and "GOOD" or "VALUE")
		for _, z in ipairs(b.zones) do
			GP.ZoneRow(d, z.zone, z.best and z.best.item, GP.ZoneWhy(z, line, d), 12)
		end
		if #b.zones == 0 then d:Line(L["No zone is known for this band."], "small", "OFF", 12) end
		-- (A train stop in this band, under its zones.)
		for i, s in ipairs(stops) do
			if not said[i] and s.at >= b.from and s.at < b.to then
				said[i] = true
				d:Line(s.text, "small", skill >= s.at and (p.max or 0) <= s.at + 25 and "WARN" or "LABEL", 12)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The Gathering page: every gathering profession of yours together
-- ---------------------------------------------------------------------------------------------

-- Your gathering professions (WindowMenu's MyProfessions entries), Herbalism, Mining, Skinning,
-- Fishing in that order.
local ORDER = { [HERB] = 1, [MINE] = 2, [SKIN] = 3, [FISH] = 4 }
function GP.Mine()
	local out = {}
	local W = Win()
	for _, p in ipairs(W and W.MyProfessions and W.MyProfessions() or {}) do
		if GATHER[p.game] then out[#out + 1] = p end
	end
	table.sort(out, function(a, b) return ORDER[a.game] < ORDER[b.game] end)
	return out
end

-- Whether the Gathering page has something to show: a gathering profession of yours, and the
-- gathering data (there, or installed and on: it loads when the page first draws, G.Has, so building
-- the professions menu never loads it).
function GP.Has()
	local G = ns.Gathering
	return G ~= nil and #GP.Mine() > 0 and G.Available()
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
		return L["Capped: learn %s next"]:format(RankName(book and book.rank or cap + 75)), "WARN"
	end
	local z = G.LevelZones(p.game, math.max(1, skill))[1]
	local name = z and G.ZoneName(z.zone)
	if name then return L["Level it in %s"]:format(name), "ACCENT" end
	return L["No zone is known where your skill gives points now."], "OFF"
end

-- The page: a row for each of your gathering professions (a press opens its own page, with its
-- Leveling Guide), then what you find in this zone and the zone planner, for all of them.
function GP.PartPage(d)
	local G = ns.Gathering
	local mine = GP.Mine()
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
		d:Line(L["You have no gathering profession: Herbalism, Mining, Skinning and Fishing are learned from their trainers."], "small", "OFF")
		return
	end
	d:Heading(L["Your Gathering Professions"])
	for _, p in ipairs(mine) do
		local sub, ink = Short(p)
		d:Row({ icon = p.icon, left = p.name, leftInk = "VALUE",
			right = (p.max or 0) > 0 and ("%d / %d"):format(p.skill or 0, p.max) or tostring(p.skill or 0), rightInk = "TEXT",
			sub = sub, subInk = ink,
			tip = function(tip)
				tip:SetText(p.name)
				tip:AddLine(sub, 1, 1, 1, true)
				tip:AddLine(L["Click: show its page"], Color("LABEL"))
			end,
			onClick = function() if ns.Window then ns.Window.ShowGather(p.game) end end })
	end
	if ns.Pages and ns.Pages.PinButtons then ns.Pages.PinButtons(d) end
	GP.Here(d)
	GP.Planner(d)
end

-- A gathering profession's sections (p: WindowMenu's MyProfessions entry).
function GP.Sections(d, p)
	GP.Leveling(d, p)
	local lines = { [p.game] = true }
	GP.Here(d, lines)
	GP.Planner(d, lines)
	GP.Guide(d, p)
end
