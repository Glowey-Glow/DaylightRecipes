-- Disenchanting: what the gear in your bags disenchants into, what that is worth beside selling it,
-- and Enchanting's skill from disenchanting.
--   The Leveling Guide's Disenchant step (Enchanting only, DE.StepCard, drawn by Pages.Guide): while
--   disenchanting still gives Enchanting points, how many of the items in your bags to disenchant
--   and about how many points that gives, with a Disenchant button for the first of them.
--   The Disenchant page (the window's part page "disenchant": WindowMenu.lua), DE.Page: every bag
--   item you can disenchant, what each gives (the data's yields), its value against the vendor and
--   the Auction House, and a Disenchant button, one item a press.
-- The Disenchant buttons are secure stand-ins (SecureOver.lua): the spell is cast by the game's own
-- secure button on the item's bag slot, out of a fight only, one item each press (the game asks a
-- hardware event for every cast).
--
-- The facts and where they come from:
--   * No Enchanting skill is needed to disenchant an item on Forever: the client's own disenchant
--     table (ItemDisenchantLoot, build 1.60.1.71037, read through wago.tools) has SkillRequired 0 on
--     every row, and wow-professions.com's Forever disenchanting guide says the same ("you can
--     disenchant everything from Enchanting skill 1"). Only a quality of green, blue or purple and a
--     weapon or armor (not a shirt or a tabard) count.
--   * Disenchanting gives Enchanting points by the Disenchant spell's own skill-up range: the
--     client's SkillLineAbility row for Disenchant (spell 13262, row 7316, the same build) has
--     TrivialSkillLineRankLow 20 and TrivialSkillLineRankHigh 60. So, as for any recipe (Plan.lua's
--     ChanceAt): a sure point under 20, then a chance that runs down to none at 60, whatever the item.
--   * What an item gives: ForeverRecipes' disenchant tables in Glowey's Recipes: Data (GPL-3.0), read
--     through Calc.Disenchant: the item's own row, else the rule for its class, quality and item level.
--     Classic yields, not yet checked on Forever (the page says so).
--   * Its value: the Auction House prices Recipes uses (Calc.AH: the player's price addon, or
--     Recipes' own scan), the item's vendor price from the game.
local _, ns = ...
if not ns.ok then return end

local L, Plural = ns.L, ns.Plural
local Calc = ns.Calc
local S = ns.state

local DE = {}
ns.Disenchant = DE

DE.SPELL = 13262        -- Disenchant
DE.LINE = 333           -- Enchanting
DE.YELLOW, DE.GRAY = 20, 60   -- its skill-up range (the client's SkillLineAbility, above)
-- A disenchant is only counted for the step while it gives a point one time in five at least, as
-- the route only plans a recipe that often (Plan.lua's RARE): from 52 on, the step says no more.
DE.RARE = 0.2
DE.ICON = "Interface\\Icons\\INV_Enchant_Disenchant"

local floor, max, min = math.floor, math.max, math.min

function DE.Known()
	return type(IsPlayerSpell) == "function" and IsPlayerSpell(DE.SPELL) == true
end

-- The chance a disenchant gives a point at skill k.
function DE.Chance(k)
	k = k or 0
	if k >= DE.GRAY then return 0 end
	if k < DE.YELLOW then return 1 end
	return (DE.GRAY - k) / (DE.GRAY - DE.YELLOW)
end

-- Disenchanting up to n items from skill `skill` (capped at `cap`, your rank's, when it's set):
-- the points you can expect, and how many of the items it takes to get them (the ones past where
-- it stops giving points are left out).
function DE.Points(skill, n, cap)
	local k, points, used = skill or 0, 0, 0
	local top = DE.GRAY
	if type(cap) == "number" and cap > 0 then top = min(top, cap) end
	for _ = 1, n or 0 do
		if k >= top then break end
		local c = DE.Chance(k)
		if c < DE.RARE then break end
		used = used + 1
		points = points + c
		k = k + c
	end
	return points, used
end

-- ---------------------------------------------------------------------------------------------
-- Your bags
-- ---------------------------------------------------------------------------------------------

local version, keptAt, kept = 0, -1, nil
local waiting = {}      -- itemID -> true: its info hadn't come when the bags were read
-- (Its arrival, below: GloweyLib's Items.lua asks the game for it and hears the item event only
-- while something waits.)
local Arrived
local WAIT = "DaylightRecipes.disenchant"

-- Whether the item in this bag slot is in one of your equipment sets (false when the client can't say).
local function InSet(bag, slot)
	local C = C_Container
	local fn = C and C.GetContainerItemEquipmentSetInfo
	if type(fn) ~= "function" then return false end
	local ok, inSet = pcall(fn, bag, slot)
	return ok and inSet == true
end

-- Every item in your bags you can disenchant, the best to disenchant first: { { bag, slot, itemID,
-- link, name, icon, quality, de (Calc.Disenchant's), deValue, vendor, ah (after the cut; nil when
-- bound or unpriced), best ("Disenchant", "Vendor" or "Auction House"), gain (what disenchanting
-- gets over the better of the other two) }, ... }. Read again after the bags or prices change.
function DE.Bag()
	local key = version * 100000 + (Calc.version or 0)
	if kept and keptAt == key then return kept end
	local out = {}
	local C = C_Container
	if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
		for bag = 0, (NUM_BAG_SLOTS or 4) do
			local slots = C.GetContainerNumSlots(bag) or 0
			for slot = 1, slots do
				local info = C.GetContainerItemInfo(bag, slot)
				local id = type(info) == "table" and info.itemID or nil
				-- (Never gear in one of your equipment sets: C_Container.GetContainerItemEquipmentSetInfo,
				-- ContainerDocumentation.lua, where the client has it.)
				if id and InSet(bag, slot) then id = nil end
				if id then
					local name, _, q, icon, sell = Calc.ItemInfo(id)
					if not name then
						waiting[id] = true
						ns.Items.Want(id, WAIT, Arrived)
					end
					-- (The bag's word on its quality first: it's there before the item's info is.)
					local quality = type(info.quality) == "number" and info.quality or q
					local de = name and quality and quality >= 2 and quality <= 4 and Calc.Disenchant(id) or nil
					if de then
						local e = { bag = bag, slot = slot, itemID = id, link = info.hyperlink, name = name,
							icon = info.iconFileID or icon, quality = quality, de = de, deValue = floor(de.value + 0.5),
							vendor = type(sell) == "number" and sell > 0 and sell or nil, bound = info.isBound == true }
						if not e.bound then
							local ah = Calc.AH(id)
							if ah then e.ah = floor(ah * (1 - (Calc.AH_CUT or 0.05)) + 0.5) end
						end
						local other = max(e.vendor or 0, e.ah or 0)
						e.gain = e.deValue - other
						if e.deValue > 0 and e.deValue >= other then e.best = "Disenchant"
						elseif e.ah and e.ah >= (e.vendor or 0) then e.best = "Auction House"
						elseif e.vendor then e.best = "Vendor" end
						out[#out + 1] = e
					end
				end
			end
		end
	end
	-- Best to disenchant first: what it gains over selling, then the cheaper item.
	table.sort(out, function(a, b)
		if a.gain ~= b.gain then return a.gain > b.gain end
		if a.itemID ~= b.itemID then return a.itemID < b.itemID end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	kept, keptAt = out, key
	return out
end

-- The secure action that disenchants this item now: nil when the slot holds something else now,
-- you don't know Disenchant, or you're in a fight.
function DE.Attrs(e)
	if not e or InCombatLockdown() or not DE.Known() then return nil end
	local C = C_Container
	local id = C and C.GetContainerItemID and C.GetContainerItemID(e.bag, e.slot)
	if id ~= e.itemID then return nil end
	return { type = "spell", spell = DE.SPELL, ["target-bag"] = e.bag, ["target-slot"] = e.slot }
end

-- Its Enchanting skill and cap, whatever profession is open: { skill, max } or nil.
function DE.Skill()
	if S.line == DE.LINE and not S.linked and S.skill then return S.skill, S.max or 0 end
	if not (GetProfessions and GetProfessionInfo) then return nil end
	for _, index in ipairs({ GetProfessions() }) do
		if index then
			local ok, _, _, skill, cap, _, _, line = pcall(GetProfessionInfo, index)
			if ok and line == DE.LINE then return skill, cap end
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------------------------

local BEST_WORD = { Disenchant = L["Disenchant"], Vendor = L["Vendor"], ["Auction House"] = L["Auction House"] }

-- "Disenchant: 1g · Vendor: 30s · Auction House: 2g", the best in your accent.
local function ValueText(e)
	local parts = {}
	local function part(label, copper, word)
		if not copper then return end
		-- (Disenchanting's figure is an average: "about".)
		local text = (label == "Disenchant" and L["%s: about %s"] or L["%s: %s"]):format(word, Calc.Money(copper))
		if e.best == label then text = ns.Doc.Hex(ns.Doc.Color("GOOD")) .. text .. "|r" end
		parts[#parts + 1] = text
	end
	part("Disenchant", e.de.complete and e.deValue or nil, L["Disenchant"])
	part("Vendor", e.vendor, L["Vendor"])
	part("Auction House", e.ah, L["Auction House"])
	if not e.de.complete then parts[#parts + 1] = L["Disenchant: no price yet for some of what it gives"] end
	return table.concat(parts, " · ")
end

local function Tip(e)
	return function(tip)
		if not pcall(tip.SetBagItem, tip, e.bag, e.slot) then tip:SetText(e.name or "") end
	end
end

-- The Disenchant button for an item: the secure action's stand-in. After a press nothing is drawn
-- at once: the bag changes when the cast lands, and that draws the page again.
local function Button(e, text)
	local fight = InCombatLockdown()
	return { text = text or L["Disenchant %s"]:format(e.name or ""), off = fight or not DE.Known(),
		secure = function() return DE.Attrs(e) end,
		tip = function(tip)
			tip:SetText(L["Disenchant"])
			tip:AddLine(e.name or "", 1, 1, 1)
			tip:AddLine(L["One item each press: the game asks a click or key press for every cast."], nil, nil, nil, true)
		end,
		onClick = function()
			if InCombatLockdown() then ns.Print(L["You can't disenchant in a fight."]) end
		end }
end
DE.Button = Button

-- The Leveling Guide's Disenchant step, above the route's first step on Enchanting's guide: while
-- disenchanting still gives points and your bags hold something to disenchant. ctx.page() opens
-- the Disenchant page (nil: no window to open it in). True when it was drawn.
-- What the step offers now: points, used, top, list; nil when it isn't drawn.
local function Step()
	if S.line ~= DE.LINE or S.linked or not DE.Known() or ns.Get("deskillStep") == false then return nil end
	local skill, cap = S.skill or 0, S.max or 0
	if DE.Chance(skill) < DE.RARE or (cap > 0 and skill >= cap) then return nil end
	local list = DE.Bag()
	if #list == 0 then return nil end
	local points, used = DE.Points(skill, #list, cap)
	if used == 0 then return nil end
	return points, used, min(DE.GRAY, cap > 0 and cap or DE.GRAY), list
end

-- The skill the Leveling Guide's route starts from after the Disenchant step: your skill and the
-- whole points the step expects (Plan.Get trims the route there), so the two never plan the same
-- points. Your skill when there is no step.
function DE.RouteFrom()
	local skill = S.skill or 0
	local points, _, top = Step()
	if not points then return skill end
	return min(top, skill + floor(points + 0.5))
end

function DE.StepCard(d, ctx)
	local points, used, top, list = Step()
	if not points then return false end
	local skill = S.skill or 0
	local whole = floor(points + 0.5)
	d:Heading(L["Disenchant · Skill %d to %d"]:format(skill, min(top, skill + max(1, whole))))
	local first = list[1]
	-- (Under half a point to expect: said as the chance of one.)
	local right = whole >= 1 and Plural(whole, "about %d point", "about %d points"):format(whole)
		or L["%s chance"]:format(ns.Doc.Pct(points))
	d:Row({ icon = DE.ICON, left = Plural(used, "Disenchant %d Item", "Disenchant %d Items"):format(used),
		leftInk = "VALUE", right = right, rightInk = "GOOD" })
	d:Line(L["Disenchanting gives Enchanting points up to skill %d: a sure point under %d, then fewer. Any green, blue or purple weapon or armor counts."]
		:format(DE.GRAY, DE.YELLOW), "small", "TEXT")
	d:Row({ icon = first.icon, left = first.name, leftInk = "TEXT", right = first.de.complete and Calc.Money(first.deValue) or "",
		rightInk = "VALUE", sub = ValueText(first), subInk = "OFF", tip = Tip(first) })
	local buttons = { Button(first) }
	if ctx and ctx.page then buttons[#buttons + 1] = { text = L["Disenchant Page"], onClick = ctx.page } end
	d:Gap(2)
	d:Buttons(buttons)
	return true
end

-- The Disenchant page: what your bags hold to disenchant, best first; a click picks one (marked),
-- and the button disenchants it. What the picked one gives, under the list.
function DE.Page(d, ctx)
	if ns.Pages and ns.Pages.NoData(d) then return end
	if not DE.Known() then
		d:Line(L["You don't know Disenchant: it comes with Enchanting."], "small", "OFF")
		return
	end
	local st = d.state
	local list = DE.Bag()
	-- (An item whose info hasn't come yet isn't listed: its arrival draws the page again.)
	for id in pairs(waiting) do d.waiting[id] = true end
	d:Line(L["The gear in your bags you can disenchant, the best to disenchant first. Click one to pick it."], "small", "TEXT")
	local skill, cap = DE.Skill()
	if skill and skill < DE.GRAY and not (cap and cap > 0 and skill >= cap) then
		d:Line(L["Each disenchant can give an Enchanting point until skill %d (%s now)."]:format(DE.GRAY, ns.Doc.Pct(DE.Chance(skill))),
			"small", "GOOD")
	end
	-- (Said once, at the top: every Auction House figure below is after its cut.)
	d:Line(L["Auction House amounts are after its 5% cut."], "small", "LABEL")
	if #list == 0 then
		d:Gap(4)
		d:Line(L["Nothing in your bags can be disenchanted."], "body", "OFF")
		return
	end
	local picked
	for _, e in ipairs(list) do
		if st.dePick == e.bag .. ":" .. e.slot and e.itemID == st.deItem then picked = e end
	end
	picked = picked or list[1]
	d:Gap(4)
	d:Buttons({ Button(picked) })
	if InCombatLockdown() then d:Line(L["You can't disenchant in a fight."], "small", "WARN") end
	d:Heading(Plural(#list, "%d Item", "%d Items"):format(#list))
	for _, e in ipairs(list) do
		d:Row({ icon = e.icon, left = e.name, leftInk = "VALUE",
			right = e.best and BEST_WORD[e.best] or "", rightInk = e.best == "Disenchant" and "GOOD" or "TEXT",
			sub = ValueText(e), subInk = "TEXT", marked = e == picked, tip = Tip(e), link = e.link,
			onClick = function()
				st.dePick, st.deItem = e.bag .. ":" .. e.slot, e.itemID
				if ctx and ctx.redraw then ctx.redraw() end
			end })
	end
	d:Heading(L["%s Disenchants Into"]:format(picked.name or ""))
	for _, m in ipairs(picked.de.mats) do
		local mname, micon = ns.Doc.ItemName(m.itemID, d)
		local range = m.lo == m.hi and tostring(m.lo) or (m.lo .. "-" .. m.hi)
		d:Row({ icon = micon, left = mname, right = m.value and L["about %s"]:format(Calc.Money(m.value)) or L["No price yet"],
			rightInk = m.value and "VALUE" or "OFF",
			sub = L["Per disenchant · %s at a time, %s of the time"]:format(range, ns.Doc.Pct(m.chance)), tip = ns.Doc.ItemTip(m.itemID) })
	end
	d:Line(L["Classic yields: not yet checked on Forever."], "tiny", "OFF")
	d:Gap(4)
	if ns.Pages then ns.Pages.Prices(d) end
end

-- ---------------------------------------------------------------------------------------------
-- Events: the bags read again when they change (only drawn when a page showing them is up)
-- ---------------------------------------------------------------------------------------------

-- Whether a page that shows your bags' disenchants is up: the Disenchant page, or Enchanting's
-- Leveling Guide (its Disenchant step).
local function Showing()
	local W = ns.Win
	if ns.Window and ns.Window.Shown() and W and W.gather == "disenchant" then return true end
	return S.line == DE.LINE and ns.ShowingPlan and ns.ShowingPlan() or false
end
DE.Showing = Showing

function DE.Forget()
	version = version + 1
	kept = nil
end

-- An item's info that hadn't come when the bags were read came: the bags are read again.
function Arrived(itemID)
	if not (itemID and waiting[itemID]) then return end
	waiting[itemID] = nil
	DE.Forget()
	if Showing() and ns.ChangedSoon then ns.ChangedSoon() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("BAG_UPDATE_DELAYED")
-- (An item put in or taken out of an equipment set: EquipmentManagerDocumentation.lua.)
pcall(f.RegisterEvent, f, "EQUIPMENT_SETS_CHANGED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
	if event ~= "PLAYER_REGEN_DISABLED" and event ~= "PLAYER_REGEN_ENABLED" then DE.Forget() end
	-- (A fight's start or end: the buttons turn off or on again.)
	if Showing() and ns.ChangedSoon then ns.ChangedSoon() end
end)
