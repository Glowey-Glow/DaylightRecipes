-- Disenchanting: what the gear in your bags disenchants into, what that is worth beside selling it,
-- and Enchanting's skill from disenchanting.
--   The Disenchant page (the window's part page "disenchant": WindowMenu.lua), DE.Page: every bag
--   item you can disenchant, what each gives (the data's yields), its value against the vendor and
--   the Auction House, and a Disenchant button, one item a press. An item worth more sold than
--   disenchanted says Sell Instead, and its button reads Disenchant Anyway. Ignore takes an item off
--   the list for this character (saved: chars[guid].deIgnore, by item); the line at the list's end
--   shows the ignored ones again; a click on one puts it back.
-- The Disenchant buttons are secure stand-ins (SecureOver.lua): the spell is cast by the game's own
-- secure button on the item's bag slot, out of a fight only, one item each press (the game asks a
-- hardware event for every cast).
--
-- The facts and where they come from:
--   * No Enchanting skill is needed to disenchant an item on Forever: the client's own disenchant
--     table (ItemDisenchantLoot, build 1.60.1.71309, the local client export) has SkillRequired 0 on
--     every row, and wow-professions.com's Forever disenchanting guide says the same ("you can
--     disenchant everything from Enchanting skill 1"). Only a quality of green, blue or purple and a
--     weapon or armor (not a shirt or a tabard) count.
--   * Disenchanting gives Enchanting points by the Disenchant spell's own skill-up range: the
--     client's SkillLineAbility row for Disenchant (spell 13262, row 7316, the same build) has
--     TrivialSkillLineRankLow 20 and TrivialSkillLineRankHigh 60. So, as for any recipe: a sure
--     point under 20, then a chance that runs down to none at 60, whatever the item.
--   * What an item gives: ForeverRecipes' disenchant tables in Glowey's Recipes: Data (GPL-3.0), read
--     through Calc.Disenchant: the item's own row, else the rule for its class, quality and item level.
--     Classic yields, not yet checked on Forever (the page says so).
--   * Its value: each material's and the item's latest Auction House price (Calc.Latest: the most
--     recently seen lowest posting across price steps, the picked addon, Daylight UI and Recipes'
--     own scan, at most 3 days old; owner decision 2026-12-15), else at Price Basis (Calc.SaleUnit:
--     Median / Lowest Posting / 7-Day Average), against the item's vendor price from the game
--     (GetItemInfo's sellPrice); the best of the three is the row's word. A verdict with too few
--     Price Days behind its Price Basis numbers says so (Calc.DataNote).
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
DE.ICON = "Interface\\Icons\\INV_Enchant_Disenchant"

local floor, max, min = math.floor, math.max, math.min

-- (C_SpellBook.IsSpellKnown, SpellBookDocumentation.lua: the client's own call. IsPlayerSpell is
-- only a Lua wrapper of it in Blizzard_DeprecatedSpellBook, loaded with the CVar
-- loadDeprecationFallbacks on: not in the client itself.)
function DE.Known()
	local SB = rawget(_G, "C_SpellBook")
	if type(SB) == "table" and type(SB.IsSpellKnown) == "function" then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
		local ok, yes = pcall(SB.IsSpellKnown, DE.SPELL, bank)
		if ok then return yes == true end
	end
	return type(IsPlayerSpell) == "function" and IsPlayerSpell(DE.SPELL) == true
end

-- The chance a disenchant gives a point at skill k.
function DE.Chance(k)
	k = k or 0
	if k >= DE.GRAY then return 0 end
	if k < DE.YELLOW then return 1 end
	return (DE.GRAY - k) / (DE.GRAY - DE.YELLOW)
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

-- This character's ignored items: { [itemID] = true } (make: a table is made when there is none).
function DE.Ignored(make)
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if type(c) ~= "table" then return make and {} or nil end
	if type(c.deIgnore) ~= "table" then
		if not make then return nil end
		c.deIgnore = {}
	end
	return c.deIgnore
end

-- Ignores an item (on true) or stops ignoring it; the bags are read again.
function DE.Ignore(itemID, on)
	if type(itemID) ~= "number" then return end
	local t = DE.Ignored(on)
	if not t then return end
	t[itemID] = on and true or nil
	DE.Forget()
end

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
-- gets over the better of the other two), sell (worth more sold: Sell Instead) }, ... }. Read
-- again after the bags or prices change. Second answer: the ignored ones (DE.Ignored), same shape.
local keptIgnored
function DE.Bag()
	local key = version * 100000 + (Calc.version or 0) + (ns.Route and ns.Route.version or 0) * 1e10
	if kept and keptAt == key then return kept, keptIgnored end
	local out, ignored = {}, {}
	local skip = DE.Ignored() or {}
	-- (Gear another route makes now for Enchanting's dust: first, and never Sell Instead. Professionally
	-- Lost's Made for Enchanting: RouteExtras.MadeForDust.)
	local X = ns.RouteExtras
	local forDust = X and X.MadeForDust and X.MadeForDust() or {}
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
					-- (Each material at its latest price, else at Price Basis: Calc.DisenchantLatest,
					-- owner decision 2026-12-15.)
					local de = name and quality and quality >= 2 and quality <= 4 and Calc.DisenchantLatest(id) or nil
					if de then
						local e = { bag = bag, slot = slot, itemID = id, link = info.hyperlink, name = name,
							icon = info.iconFileID or icon, quality = quality, de = de, deValue = floor(de.value + 0.5),
							vendor = type(sell) == "number" and sell > 0 and sell or nil, bound = info.isBound == true }
						-- (Sold at its latest price, else at Price Basis, as the disenchant value's
						-- materials are (Calc.Latest, Calc.SaleUnit), so "best" weighs like with like.)
						local ahLatest
						if not e.bound then
							ahLatest = Calc.Latest(id)
							local ah = ahLatest or Calc.SaleUnit(id)
							if ah then e.ah = floor(ah * (1 - Calc.Cut()) + 0.5) end
						end
						local other = max(e.vendor or 0, e.ah or 0)
						e.gain = e.deValue - other
						if e.deValue > 0 and e.deValue >= other then e.best = "Disenchant"
						elseif e.ah and e.ah >= (e.vendor or 0) then e.best = "Auction House"
						elseif e.vendor then e.best = "Vendor" end
						-- (Too few Price Days behind an Auction House number this verdict weighs, the
						-- item's own sale or the materials it gives: said plainly, owner decision D2. A
						-- latest price rests on no history: only those at Price Basis count.)
						local days
						if e.ah and not ahLatest then
							local pi = Calc.PriceInfo and Calc.PriceInfo(id)
							days = pi and pi.days or 0
						end
						if e.deValue > 0 and type(de.days) == "number" then days = days and min(days, de.days) or de.days end
						e.note = days and Calc.DataNote and Calc.DataNote(days) or nil
						-- (Sell Instead only on a full disenchant value: a guess with no price for some
						-- of what it gives says nothing either way.)
						e.sell = e.de.complete and e.best ~= nil and e.best ~= "Disenchant" or nil
						if forDust[id] then e.dust, e.sell = true, nil end
						if skip[id] then ignored[#ignored + 1] = e else out[#out + 1] = e end
					end
				end
			end
		end
	end
	-- Best to disenchant first: gear made for Enchanting's dust, then what it gains over selling, then
	-- the cheaper item.
	local function Order(a, b)
		if (a.dust or false) ~= (b.dust or false) then return a.dust == true end
		if a.gain ~= b.gain then return a.gain > b.gain end
		if a.itemID ~= b.itemID then return a.itemID < b.itemID end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end
	table.sort(out, Order)
	table.sort(ignored, Order)
	kept, keptIgnored, keptAt = out, ignored, key
	return out, ignored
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
	if ns.Sim and ns.Sim.In() then return nil end   -- (a tour's sample has no Enchanting)
	if not (GetProfessions and GetProfessionInfo) then return nil end
	-- (Its 7 slots, nil where none: ipairs stopped at the first hole, routes research B16.)
	local list = { GetProfessions() }
	for i = 1, 7 do
		local index = list[i]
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

-- "Disenchant Estimate: 1g · Vendor: 30s · AH Estimate: 2g", the best in your accent. (Disenchanting's figure
-- is an average, at the Auction House's prices; a vendor's is the price itself.)
local function ValueText(e)
	local parts = {}
	local function part(label, copper, word)
		if not copper then return end
		local text = L["%s: %s"]:format(word, Calc.Money(copper))
		if e.best == label then text = ns.Doc.Hex(ns.Doc.Color("GOOD")) .. text .. "|r" end
		parts[#parts + 1] = text
	end
	part("Disenchant", e.de.complete and e.deValue or nil, L["Disenchant Estimate"])
	part("Vendor", e.vendor, L["Vendor"])
	part("Auction House", e.ah, L["AH Estimate"])
	if not e.de.complete then parts[#parts + 1] = L["Disenchant: No Price Yet for Some of What It Gives"] end
	return table.concat(parts, " · ")
end

local function Tip(e)
	return function(tip)
		if not pcall(tip.SetBagItem, tip, e.bag, e.slot) then tip:SetText(e.name or "") end
	end
end

-- The Disenchant button for an item: the secure action's stand-in. After a press nothing is drawn
-- at once: the bag changes when the cast lands, and that draws the page again. An item worth more
-- sold (e.sell): Disenchant Anyway.
local function Button(e, text)
	local fight = InCombatLockdown()
	text = text or (e.sell and L["Disenchant Anyway"] or L["Disenchant %s"]:format(e.name or ""))
	return { text = text, off = fight or not DE.Known(),
		secure = function() return DE.Attrs(e) end,
		tip = function(tip)
			tip:SetText(L["Disenchant"])
			tip:AddLine(e.name or "", 1, 1, 1)
			tip:AddLine(L["One item per press: the game needs a click or key press per cast."], nil, nil, nil, true)
		end,
		onClick = function()
			if InCombatLockdown() then ns.Print(L["You can't disenchant in a fight."]) end
		end }
end
DE.Button = Button

-- The Disenchant page: what your bags hold to disenchant, best first; a click picks one (marked),
-- and the button disenchants it. What the picked one gives, under the list.
function DE.Page(d, ctx)
	if ns.Pages and ns.Pages.NoData(d) then return end
	if not DE.Known() then
		d:Line(L["Disenchant not known: it comes with Enchanting."], "small", "OFF")
		return
	end
	local st = d.state
	local list, ignored = DE.Bag()
	ignored = ignored or {}
	-- (An item whose info hasn't come yet isn't listed: its arrival draws the page again.)
	for id in pairs(waiting) do d.waiting[id] = true end
	d:Line(L["Bag gear you can disenchant, best first. Click one to pick it."], "small", "TEXT")
	local skill, cap = DE.Skill()
	if skill and skill < DE.GRAY and not (cap and cap > 0 and skill >= cap) then
		d:Line(L["Each disenchant can give an Enchanting point until skill %s (%s now)."]:format(ns.Gold(DE.GRAY), ns.Doc.Pct(DE.Chance(skill))),
			"small", "GOOD")
	end
	-- (Said once, at the top: every Auction House figure below is after its cut.)
	d:Line(L["Auction House amounts are after its %d%% cut."]:format(Calc.CutPercent()), "small", "LABEL")
	local function Redraw()
		if ctx and ctx.redraw then ctx.redraw() elseif ns.ChangedSoon then ns.ChangedSoon() end
	end
	-- The ignored ones, shown on a press of the line at the list's end; a click puts one back.
	local function IgnoredRows()
		if #ignored == 0 then return end
		d:Gap(4)
		d:Row({ left = Plural(#ignored, "%d Ignored", "%d Ignored"):format(#ignored), leftInk = "LABEL",
			right = st.deShowIgnored and L["Hide"] or L["Show"], rightInk = "ACCENT",
			onClick = function()
				st.deShowIgnored = not st.deShowIgnored or nil
				Redraw()
			end })
		if not st.deShowIgnored then return end
		for _, e in ipairs(ignored) do
			d:Row({ icon = e.icon, dim = true, left = e.name, leftInk = "OFF", sub = L["Click to put it back."], subInk = "OFF",
				tip = Tip(e), link = e.link,
				onClick = function()
					DE.Ignore(e.itemID, false)
					Redraw()
				end })
		end
	end
	if #list == 0 then
		d:Gap(4)
		d:Line(L["Nothing in bags to disenchant."], "body", "OFF")
		IgnoredRows()
		return
	end
	local picked
	for _, e in ipairs(list) do
		if st.dePick == e.bag .. ":" .. e.slot and e.itemID == st.deItem then picked = e end
	end
	picked = picked or list[1]
	d:Gap(4)
	d:Buttons({ Button(picked), { text = L["Ignore"], tip = function(tip)
			tip:SetText(L["Ignore"])
			tip:AddLine(L["Off this list for this character."], nil, nil, nil, true)
		end,
		onClick = function()
			DE.Ignore(picked.itemID, true)
			Redraw()
		end } })
	if picked.sell then
		d:Line(picked.best == "Vendor" and L["Sell Instead: worth more at a vendor."]
			or L["Sell Instead: worth more on the Auction House."], "small", "WARN")
		-- (Too few Price Days behind it, said plainly (owner decision D2).)
		if picked.note then d:Line(picked.note, "small", "WARN") end
	end
	if InCombatLockdown() then d:Line(L["You can't disenchant in a fight."], "small", "WARN") end
	d:Heading(Plural(#list, "%d Item", "%d Items"):format(#list))
	for _, e in ipairs(list) do
		local sub = ValueText(e)
		if e.note then sub = ns.Doc.Hex(ns.Doc.Color("WARN")) .. e.note .. "|r · " .. sub end
		if e.dust then sub = ns.Doc.Hex(ns.Doc.Color("ACCENT")) .. L["Made for Enchanting"] .. "|r · " .. sub end
		d:Row({ icon = e.icon, left = e.name, leftInk = "VALUE",
			right = e.dust and L["Disenchant"] or (e.best and BEST_WORD[e.best] or ""),
			rightInk = (e.dust or e.best == "Disenchant") and "GOOD" or "TEXT",
			sub = sub, subInk = "TEXT", marked = e == picked, tip = Tip(e), link = e.link,
			onClick = function()
				st.dePick, st.deItem = e.bag .. ":" .. e.slot, e.itemID
				Redraw()
			end })
	end
	IgnoredRows()
	d:Heading(L["%s Disenchants Into"]:format(picked.name or ""))
	for _, m in ipairs(picked.de.mats) do
		local mname, micon = ns.Doc.ItemName(m.itemID, d)
		local range = m.lo == m.hi and tostring(m.lo) or (m.lo .. "-" .. m.hi)
		d:Row({ icon = micon, left = mname, right = m.value and Calc.Money(m.value) or L["No Price Yet"],
			rightInk = m.value and "VALUE" or "OFF",
			sub = (m.value and L["Estimate per Disenchant · %s at a Time, %s of the Time"]
				or L["Per Disenchant · %s at a Time, %s of the Time"]):format(range, ns.Doc.Pct(m.chance)), tip = ns.Doc.ItemTip(m.itemID) })
	end
	d:Line(L["Classic yields: not yet checked on Forever."], "tiny", "OFF")
	d:Gap(4)
	if ns.Pages then ns.Pages.Prices(d) end
end

-- ---------------------------------------------------------------------------------------------
-- Events: the bags read again when they change (only drawn when a page showing them is up)
-- ---------------------------------------------------------------------------------------------

-- Whether a page that shows your bags' disenchants is up: the Disenchant page.
local function Showing()
	local W = ns.Win
	return ns.Window ~= nil and ns.Window.Shown() and W ~= nil and W.gather == "disenchant" or false
end
DE.Showing = Showing

function DE.Forget()
	version = version + 1
	kept = nil
end

-- Moves whenever DE.Bag's list may have: what is kept from it asks again.
function DE.Version() return version end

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
