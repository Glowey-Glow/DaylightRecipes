-- Gathering lines on tooltips:
--   * a creature you can skin, and a herb, an ore vein or a fishing pool in the world: what it gives
--     your own gathering professions, with each item's chance, in the color of your skill (red
--     before you can, then the game's orange, yellow, green and gray). Only professions you have;
--     setting "gatherTips". Daylight UI's own card already shows the "Skinnable" tag and a node's
--     skill bar (DaylightUI_Tooltip\Rich\World.lua), never its loot, so nothing is said twice.
--     A fishing pool adds its Catch Chance (how many bites land at your Fishing in the zone you're in:
--     none at the zone's fishing level - 5, all at + 95), and a node or creature "Route Needs" when a
--     crafting route already worked out still needs some of what it gives.
--   * an item you can farm: "Farm In" the best zone for it (setting "farmTips"; Tips.lua adds it
--     with its own item lines).
-- With Daylight UI drawing the tooltips the lines go through it (me.AddTooltipLines "unit" and
-- "world", DaylightUI\API.md "Tooltips"); otherwise (its tooltips off, another addon styling them,
-- or no Daylight UI) they are written into the game's own tooltip from the game's own post-calls
-- (TooltipDataProcessor.AddTooltipPostCall for Unit and Object data, as GloweyLib's TipFallback
-- does for items), and never both: Daylight UI is asked for each tooltip (API.TooltipStyle).
-- Item and zone names are the game's (C_Item, C_Map); nothing English from the data is shown.
-- luacheck: read globals TooltipDataProcessor
local _, ns = ...
if not ns.ok then return end
local L = ns.L
local API, me = ns.API, ns.me
local G = ns.Gathering

local GT = {}
ns.GatherTips = GT

local secret = rawget(_G, "issecretvalue")
local function plain(v)
	if secret and secret(v) then return nil end
	return v
end

-- The game's gathering colors: red (not yet), then its own orange, yellow, green and gray: the
-- client's DIFFICULT_, FAIR_, EASY_ and TRIVIAL_DIFFICULTY_COLOR (as Doc.DiffColor reads them),
-- else their values in the client's GlobalColor table (rows 103, 102, 101, 100, build 1.60.1.71309).
local DIFF = { "DIFFICULT_DIFFICULTY_COLOR", "FAIR_DIFFICULTY_COLOR", "EASY_DIFFICULTY_COLOR", "TRIVIAL_DIFFICULTY_COLOR" }
local FALLBACK = { { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.5, 0.5, 0.5 } }
function GT.Color(difficulty)
	if difficulty == nil then return { 1, 1, 1 } end
	if difficulty == 0 then
		local c = API and API.Colors and API.Colors()
		local bad = type(c) == "table" and c.BAD
		if type(bad) == "table" then return { bad[1], bad[2], bad[3] } end
		return { 1, 0.25, 0.25 }
	end
	local t = DIFF[difficulty] and rawget(_G, DIFF[difficulty])
	if type(t) == "table" and type(t.r) == "number" then return { t.r, t.g, t.b } end
	return FALLBACK[difficulty]
end

local function Chance(pct)
	if pct >= 9.5 then return L["%d%%"]:format(pct + 0.5) end
	return L["%.1f%%"]:format(pct)
end

local function ItemName(item)
	local name = ns.ItemNameOf and ns.ItemNameOf(item)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
	return name
end

-- The words of one profession's line: "Skinning 75" and "Light Leather 61%, Ruined Leather Scraps
-- 39%" (up to three items, then how many more), and its color. nil while no item name is known yet
-- (the next refill of the tooltip has them).
function GT.Line(e)
	local label = ns.Tips and ns.Tips.LineName(e.line) or tostring(e.line)
	if e.need then label = L["%s %d"]:format(label, e.need) end
	local parts, more = {}, 0
	local loot = e.loot
	for i = 1, #loot, 3 do
		if #parts < 3 then
			local name = ItemName(loot[i])
			if name then parts[#parts + 1] = name .. " " .. Chance(loot[i + 1]) end
		else
			more = more + 1
		end
	end
	if #parts == 0 then return nil end
	local value = table.concat(parts, ", ")
	if more > 0 then value = value .. " " .. L["+%d More"]:format(more) end
	return label, value, GT.Color(e.difficulty)
end

-- The rows under a profession's line: { { label, value } }: a pool's Catch Chance, and how many of
-- what it gives the routes still need (Route.Needs(true): the routes already worked out, never a
-- solve).
-- 5.2.0 (Professionally Lost's node and pool tooltips, WorldTips.lua): the skill where the node's
-- color changes next ("Orange Until 125"), what its main item sells for on the Auction House (the
-- one price pipeline, Calc.PlanCost), and on a pool the casts a route's still-needed fish take.
local UNTIL = { [1] = { 25, L["Orange Until"] }, [2] = { 50, L["Yellow Until"] }, [3] = { 100, L["Green Until"] } }
function GT.Extra(e)
	local out = {}
	if e.bite then out[#out + 1] = { L["Catch Chance"], L["%d%%"]:format(e.bite + 0.5) } end
	-- (Chances from the player's own skins: Gathering.RecordedSkin.)
	if e.recorded then out[#out + 1] = { L["Recorded Chances"], ns.Plural(e.recorded, "%d Skin", "%d Skins"):format(e.recorded) } end
	local band = e.need and UNTIL[e.difficulty]
	if band then out[#out + 1] = { band[2], tostring(e.need + band[1]) } end
	-- (The Auction House's price at Price Basis, Calc.PriceInfo's basis: never a vendor's price,
	-- which Calc.PlanCost would give for an item a vendor sells cheaper. Too few Price Days behind
	-- it: Calc.DataNote's words after it, owner decision D2. Over three days old: no line.)
	local main = e.loot and e.loot[1]
	local Calc = ns.Calc
	if main and Calc and Calc.PriceInfo then
		local ok, info = pcall(Calc.PriceInfo, main)
		local copper = ok and type(info) == "table" and Calc.Usable and Calc.Usable(info.grade) and info.basis or nil
		local name = type(copper) == "number" and copper > 0 and ItemName(main)
		if name then
			local value = L["%s: %s Each"]:format(name, Calc.Money(copper))
			local note = Calc.DataNote and Calc.DataNote(info.days or 0, info.need, info.window)
			if note then value = value .. " · " .. note end
			out[#out + 1] = { L["AH Estimate"], value }
		end
	end
	local R = ns.Route
	local needs = R and R.Needs and R.Needs(true)
	if type(needs) == "table" then
		local seen = {}
		for i = 1, #e.loot, 3 do
			local item = e.loot[i]
			local n = needs[item]
			if not seen[item] and type(n) == "table" and (tonumber(n.need) or 0) > (tonumber(n.have) or 0) then
				seen[item] = true
				local name = ItemName(item)
				local short = n.need - (tonumber(n.have) or 0)
				if name then out[#out + 1] = { L["Route Needs"], L["%s %d"]:format(name, short) } end
				-- (A pool: the casts those take, at this item's share and the bites that land here.)
				local pct = e.loot[i + 1]
				if name and e.bite and e.bite > 0 and type(pct) == "number" and pct > 0 then
					out[#out + 1] = { L["Casts for %d"]:format(short), tostring(math.ceil(short / (pct / 100) / (e.bite / 100))) }
				end
			end
		end
	end
	return out
end

-- (Through Tips.Put: the loot list is longer than a creature's or a node's card is wide, so it
-- goes as a wrapped sentence under its profession's row when the two don't fit side by side.)
local function Write(lines, list, kind)
	if not list then return end
	for _, e in ipairs(list) do
		local label, value, color = GT.Line(e)
		if label then
			if ns.Tips and ns.Tips.Put then
				ns.Tips.Put(lines, kind, label, value, color)
			else
				lines.Row(label, value, color)
			end
			for _, x in ipairs(GT.Extra(e)) do
				if ns.Tips and ns.Tips.Put then ns.Tips.Put(lines, kind, x[1], x[2]) else lines.Row(x[1], x[2]) end
			end
		end
	end
end

-- (Only with a gathering profession of yours: without one, no line to write, and the gathering
-- tables, which G.Has loads the first time, aren't loaded for nothing.)
local function Gatherer() return next(G.Skills()) ~= nil end

-- What a unit gives (its GUID read only when the game lets us: never a secret one).
function GT.ForUnit(unit)
	if not (ns.Get("gatherTips") and Gatherer() and G.Has()) then return nil end
	unit = plain(unit)
	if type(unit) ~= "string" or type(UnitGUID) ~= "function" then return nil end
	local ok, guid = pcall(UnitGUID, unit)
	local npc = ok and G.NpcOf(guid) or nil
	if not npc then return nil end
	local level = type(UnitLevel) == "function" and plain(UnitLevel(unit)) or nil
	return G.UnitLoot(npc, nil, type(level) == "number" and level > 0 and level or nil)
end

-- What a node gives, by its entry (from the game's GUID) or else, without one the data has, by the
-- name its tooltip shows (G.NodeByName: none when that name isn't one node's alone). A fishing pool's line carries its catch chance (bite) in the zone you're in.
function GT.ForNode(entry, name)
	if not (ns.Get("gatherTips") and Gatherer() and G.Has()) then return nil end
	if not (entry and ns.GatherNodes and ns.GatherNodes[entry]) then entry = G.NodeByName(name) end
	local list = entry and G.NodeLoot(entry) or nil
	for _, e in ipairs(list or {}) do
		if e.line == 356 and not e.need then
			local here = G.Here()
			local z = here and ns.GatherZones and ns.GatherZones[here]
			local rank = G.Skills()[356]
			if z and z.fish and rank then e.bite = G.CatchRate(rank, z.fish[1]) * 100 end
		end
	end
	return list
end

local function UnitLines(lines, data)
	Write(lines, GT.ForUnit(type(data) == "table" and data.unit), "unit")
end
-- (Daylight UI's world lines are told the name only: the node's entry from its GUID comes from our
-- pre-call on the same tooltip data (Hook, below), which runs before every post-call.)
local seenEntry
local function WorldLines(lines, data)
	local entry = seenEntry
	seenEntry = nil
	Write(lines, GT.ForNode(entry, type(data) == "table" and data.name), "world")
end
local function NoteObject(_, data)
	seenEntry = type(data) == "table" and G.ObjectOf(data.guid) or nil
end

-- ---------------------------------------------------------------------------------------------
-- The game's own tooltip, when Daylight UI doesn't draw it
-- ---------------------------------------------------------------------------------------------

local function DuiDraws()
	if type(API) ~= "table" or type(API.TooltipStyle) ~= "function" then return true end
	local ok, style = pcall(API.TooltipStyle)
	return not ok or style ~= nil
end

local function HasLine(tip, left)
	local name = type(tip.GetName) == "function" and tip:GetName() or nil
	local n = type(tip.NumLines) == "function" and plain(tip:NumLines()) or nil
	if type(name) ~= "string" or type(n) ~= "number" then return false end
	for i = 1, n do
		local fs = _G[name .. "TextLeft" .. i]
		if fs and fs.GetText and plain(fs:GetText()) == left then return true end
	end
	return false
end

local LABEL = { 1, 0.82, 0 }
local function Plain(tip, list)
	if not list then return end
	local added = false
	for _, e in ipairs(list) do
		local label, value, color = GT.Line(e)
		-- (The profession on its line, the loot wrapped under it: as one double line it widened the
		-- game's tooltip to the whole list.)
		if label and not HasLine(tip, label) then
			tip:AddLine(label, LABEL[1], LABEL[2], LABEL[3])
			tip:AddLine(value, color[1], color[2], color[3], true)
			for _, x in ipairs(GT.Extra(e)) do tip:AddDoubleLine(x[1], x[2], LABEL[1], LABEL[2], LABEL[3], 1, 1, 1) end
			added = true
		end
	end
	if added and type(tip.IsShown) == "function" and tip:IsShown() then tip:Show() end
end

local function Usable(tip)
	return type(tip) == "table" and type(tip.AddDoubleLine) == "function"
		and not (type(tip.IsForbidden) == "function" and tip:IsForbidden())
end

local function OnUnit(tip)
	if DuiDraws() or not Usable(tip) or type(tip.GetUnit) ~= "function" then return end
	local _, unit = tip:GetUnit()
	Plain(tip, GT.ForUnit(unit))
end

-- (A node's entry from its tooltip data's GUID, when the game gives one; else its name.)
local function OnObject(tip, data)
	if DuiDraws() or not Usable(tip) then return end
	local entry = type(data) == "table" and G.ObjectOf(data.guid) or nil
	local name
	local tipName = type(tip.GetName) == "function" and tip:GetName() or nil
	local first = tipName and _G[tipName .. "TextLeft1"]
	if first and first.GetText then name = plain(first:GetText()) end
	Plain(tip, GT.ForNode(entry, name))
end

local function Hook()
	local TDP = rawget(_G, "TooltipDataProcessor")
	local E = rawget(_G, "Enum")
	local kinds = type(E) == "table" and E.TooltipDataType
	if type(TDP) ~= "table" or type(TDP.AddTooltipPostCall) ~= "function" or type(kinds) ~= "table" then return end
	local function Safe(fn)
		return function(tip, data)
			local ok, err = pcall(fn, tip, data)
			if not ok and geterrorhandler then geterrorhandler()(err) end
		end
	end
	if kinds.Unit then TDP.AddTooltipPostCall(kinds.Unit, Safe(OnUnit)) end
	if kinds.Object then TDP.AddTooltipPostCall(kinds.Object, Safe(OnObject)) end
	-- (Before anyone's post-call, Daylight UI's world lines among them: the node's GUID, when the
	-- tooltip data has one. A corpse's tooltip is a world one too: no node.
	-- TooltipDataProcessor.AddTooltipPreCall: Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua.)
	if type(TDP.AddTooltipPreCall) == "function" then
		for _, kind in ipairs({ "Object", "Corpse" }) do
			if kinds[kind] then TDP.AddTooltipPreCall(kinds[kind], Safe(NoteObject)) end
		end
	end
end

me.On("Login", function()
	if type(me.AddTooltipLines) == "function" then
		pcall(me.AddTooltipLines, "unit", UnitLines)
		pcall(me.AddTooltipLines, "world", WorldLines)
	end
	Hook()
end)

-- ---------------------------------------------------------------------------------------------
-- The item line: Farm In
-- ---------------------------------------------------------------------------------------------

-- The best zone to farm an item (its name from the game), and whether you can take it there now;
-- nil when it isn't a raw material we know a place for.
function GT.FarmText(itemID)
	local list = G.Farm(itemID)
	local top = list and list[1]
	if not top then return nil end
	local zone = G.ZoneName(top.zone)
	if not zone then return nil end
	if top.can or not top.need or not top.need[2] then return zone, top.can end
	local what = ns.Tips and ns.Tips.LineName(top.need[1]) or ""
	return L["%s, Needs %s"]:format(zone, L["%s %d"]:format(what, top.need[2])), false
end

function GT.FarmLine(lines, data)
	if not ns.Get("farmTips") then return end
	local itemID = type(data) == "table" and data.itemID
	if type(itemID) ~= "number" then return end
	local text, can = GT.FarmText(itemID)
	if text then
		local color = not can and { 0.6, 0.6, 0.6 } or nil
		if ns.Tips and ns.Tips.Put then
			ns.Tips.Put(lines, "item", L["Farm In"], text, color)
		else
			lines.Line(L["Farm In"], text, color)
		end
	end
end
