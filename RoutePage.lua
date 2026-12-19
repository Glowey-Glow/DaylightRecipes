-- Glowey's Recipes: RoutePage.lua. The Route tab: the step to craft now (a card), the steps to the
-- top with what each costs in all, the ranks and specializations on the way, the totals and the
-- price state, and every profession's next step. Drawn on a doc (Doc.lua) in the window's page
-- (Window.lua, WindowLayout.lua) and the docked pane's Route tab (Pane.lua). The route itself is
-- RoutePlan.lua's (ns.Route): this file only draws its plan (the contract in RoutePlan.lua's header).
-- Route steps and the specialization pick come from Professionally Lost's guide window by
-- PinnoWasHere (its code and art used and changed with its author's permission, 2026-12-04); the
-- page itself is Recipes' own, on its Doc grid.
-- The text rules (PLAN-FINAL section 5): every amount says its scale (per Craft, in All, per Skill
-- Point, to N) in its label or the heading over it; amounts alone on the right; an unpriced or old
-- material adds nothing and is named; "Estimate" unless every cost is exact; no sale or profit here.
local _, ns = ...
if not ns.ok then return end

local Doc = ns.Doc
local L, Plural = ns.L, ns.Plural
local S = ns.state

local RoutePage = {}
ns.RoutePage = RoutePage

local picked = {}      -- line -> the step recipe the detail column shows (the player's click)
local confirm          -- { line, group, spell }: a specialization pick waiting on its Confirm Pick

local function Money(copper) return ns.Calc.Money(copper) end
local function Route() return ns.Route end

-- ---------------------------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------------------------

-- Up to four item names, then "and n more".
local function Names(ids, d)
	local out = {}
	for i, id in ipairs(ids or {}) do
		if i > 4 then
			return L["%s and %d more"]:format(table.concat(out, ", "), #ids - 4)
		end
		out[#out + 1] = (Doc.ItemName(id, d))
	end
	return table.concat(out, ", ")
end
RoutePage.Names = Names

local function LineName(line)
	local T = ns.Tips
	if T and T.LineName then return T.LineName(line) end
	return tostring(line)
end

-- The NPC of `npcs` nearest the player (Where.Nearest: your zone, then your continent by distance,
-- then elsewhere), as a name, place, its text ("Tepa, Thunder Bluff") and its id. The lists come in
-- fee or data order: the first of them can stand across the world (owner report, 2026-12-10).
local function Npc(npcs)
	local W = ns.Where
	if not W or type(npcs) ~= "table" then return nil end
	local name, place, rec
	if W.Nearest then
		name, place, rec = W.Nearest(npcs)
	elseif W.Npc then
		-- (A Where without Nearest: the first the data places.)
		for _, id in ipairs(npcs) do
			name, place = W.Npc(id)
			if name then rec = id break end
		end
	end
	if not name then return nil end
	local id = type(rec) == "table" and (rec.id or rec[1]) or rec
	return name, place, place and place.zone and (name .. ", " .. place.zone) or name, id
end
RoutePage.Npc = Npc

-- The fee at the NPC a row names: its own where the fees differ (`fees`, by id), else `fee`.
local function FeeAt(fee, fees, id)
	if type(fees) == "table" and id ~= nil and type(fees[id]) == "number" then return fees[id] end
	return fee
end

local function GoButton(name, place)
	if not (place and place.mapID and ns.Where and ns.Where.Go) then return nil end
	return { text = L["Go"], onClick = function() ns.Where.Go(name, place) end }
end

local function Known(spell)
	local W = ns.Where
	if S.line and not S.linked and W and W.KnownSet then
		local set = W.KnownSet()
		if type(set) == "table" and set[spell] then return true end
	end
	return false
end

local function Holds(item)
	local St = ns.Store
	if not (St and St.Count) then return 0 end
	local c = St.Count(item)
	return type(c) == "table" and (c.bags or 0) or 0
end

-- What the bank and the mailbox hold of an item: bank, mail.
local function Stored(item)
	local St = ns.Store
	if not (St and St.Count) then return 0, 0 end
	local c = St.Count(item)
	if type(c) ~= "table" then return 0, 0 end
	return c.bank or 0, c.mail or 0
end

-- The steps that hold a recipe (gap rows left out), and where `st` is among them.
local function Counted(plan, st)
	local n, at = 0, nil
	for _, s in ipairs(plan.steps) do
		if s.spell then
			n = n + 1
			if s == st then at = n end
		end
	end
	return at, n
end

local function CurrentStep(plan)
	for _, st in ipairs(plan.steps) do
		if st.spell and st.to > plan.skill then return st end
	end
	return nil
end

local function Range(st) return ("%d-%d"):format(st.from, st.to) end

-- ---------------------------------------------------------------------------------------------
-- The price state (shared with the recipe page: Pages.PriceState)
-- ---------------------------------------------------------------------------------------------

-- The age of the oldest Auction House price among `ids`, seconds (nil: none has an age), leaving
-- out the ids in `skip` (named already: no price, or over three days old, never in an amount).
-- With every id left out, false: no price in the amounts comes from the Auction House.
-- (The age of the price now on purpose: whatever the basis, how fresh the market reading is.)
local function OldestAge(ids, skip)
	local Calc, oldest, any = ns.Calc, nil, false
	for _, id in ipairs(ids or {}) do
		if not skip[id] then
			any = true
			local info = Calc.PriceInfo and Calc.PriceInfo(id)
			if info and info.price and type(info.age) == "number" and not (Calc.Vendor and Calc.Vendor(id)) then
				oldest = math.max(oldest or 0, info.age)
			end
		end
	end
	if not any then return false end
	return oldest
end

-- "Estimate · Prices 2 Days Old" from an age in seconds.
function RoutePage.AgeWords(age)
	if not age or age < 86400 then return L["Estimate · Prices Under a Day Old"] end
	local days = math.floor(age / 86400)
	return Plural(days, "Estimate · Prices %d Day Old", "Estimate · Prices %d Days Old"):format(days)
end

-- What the costs above rest on: st = { exact, unpriced = { item... }, old = { item... }, items =
-- { item... } (their prices' age), check = { item... } (what Check Prices reads; items when left
-- out), oldShown (the old ones are named on their own rows already), showExact (say "Exact" when
-- they are), said (a set shared by the price states of one page: a line or the Check Prices row
-- one of them drew is not drawn again by the next), redraw }.
--   No price: A, B                    (WARN)
--   Prices Over 3 Days Old: A, B      (WARN)
--   Estimate · Check Prices           (WARN, a press reads the prices: Auction House open)
--   Estimate · Prices 2 Days Old      (WARN, Auction House shut; the age of the prices in the
--                                      amounts: the unpriced and old ones named above are not)
--   Exact                             (only with showExact)
function RoutePage.PriceState(d, st)
	local said = st.said or {}
	local function Say(text, ink)
		if said[text] then return end
		said[text] = true
		d:Line(text, "small", ink)
	end
	local skip = {}
	if st.unpriced and #st.unpriced > 0 then
		for _, id in ipairs(st.unpriced) do skip[id] = true end
		Say(L["No price: %s"]:format(Names(st.unpriced, d)), "WARN")
	end
	if st.old and #st.old > 0 then
		for _, id in ipairs(st.old) do skip[id] = true end
		if not st.oldShown then Say(L["Prices Over 3 Days Old: %s"]:format(Names(st.old, d)), "WARN") end
	end
	if st.exact then
		if st.showExact then Say(L["Exact"], "GOOD") end
		return
	end
	local P = ns.Prices
	local done, total
	if P and P.Checking then done, total = P.Checking() end
	local check = st.check or st.items
	if done then
		Say(L["Checking prices: %d of %d"]:format(done, total), "ACCENT")
	elseif P and P.CanCheck and P.CanCheck() and check and #check > 0 then
		-- (One Check Prices a page: the first price state's, reading what the page's amounts use.)
		if said.check then return end
		said.check = true
		d:Row({ left = L["Estimate"], leftInk = "WARN", right = L["Check Prices"], rightInk = "ACCENT",
			onClick = function()
				P.Check(check, function() if st.redraw then st.redraw() elseif ns.Changed then ns.Changed() end end)
				if st.redraw then st.redraw() end
			end })
	else
		local age = OldestAge(st.items, skip)
		if age ~= false then Say(RoutePage.AgeWords(age), "WARN") end
	end
end

-- ---------------------------------------------------------------------------------------------
-- The card: the step to craft now
-- ---------------------------------------------------------------------------------------------

-- (Literal L[] keys, so Tools/locales.py sees every one.)
local LEARN_WORDS = { trainer = L["Learn at Trainer"], vendor = L["Buy Pattern"], rep = L["Buy Pattern"], quest = L["Quest"],
	pattern = L["Learn Pattern"] }
-- How a rank is learned, the same words on the step card and the step list: trained, or read from
-- a book or learned by a quest (Cooking, First Aid, Fishing ranks: Ranks.lua's kind).
local RANK_WORDS = { trainer = L["Train %s"], book = L["Learn %s"], quest = L["Learn %s"] }

-- "Needs Timbermaw Hold Honored": the standing a reputation pattern asks (the faction's name and
-- the standing's word the game's own), or nil.
local function RepNeed(rep)
	local W = ns.Where
	if type(rep) ~= "table" or not (W and W.Faction and W.StandingName) then return nil end
	local name = W.Faction(rep.faction)
	return L["Needs %s %s"]:format(name, W.StandingName(rep.standing))
end
RoutePage.RepNeed = RepNeed

-- The bank (or mailbox) stop before a step: what of it is there and not in the bags, the step's
-- pattern (one not known yet) and its materials short in the bags, as "Go to Bank" with the nearest
-- banker of the character's side (Data/Banks.lua) and a Go button; "Go to Mailbox" for what only the
-- mail holds. (Owner report 2026-12-17: a pattern "In Bank" under Learn Pattern, with a grayed Take
-- Pattern, never said to go to the bank.) Counts only: Craft From Bags plans nothing here.
local function BankRows(d, st)
	local bankList, mailList = {}, {}
	local function add(item, short)
		if short <= 0 then return end
		local bank, mail = Stored(item)
		local name = Doc.ItemName(item, d) or "?"
		local fromBank = math.min(bank, short)
		if fromBank > 0 then bankList[#bankList + 1] = fromBank > 1 and ("%s x%d"):format(name, fromBank) or name end
		local fromMail = math.min(mail, short - fromBank)
		if fromMail > 0 then mailList[#mailList + 1] = fromMail > 1 and ("%s x%d"):format(name, fromMail) or name end
	end
	local learn = st.learn
	if learn and learn.item and not Known(st.spell) and Holds(learn.item) == 0 then add(learn.item, 1) end
	-- (Each item once, from the step's combined need: its own materials, those of a tool made first, then
	-- what its Still to Make parts take, by item id.)
	local all = st.all or {}
	local seen, rest = {}, {}
	local function material(item)
		local need = all.need and all.need[item]
		if not need or seen[item] then return end
		seen[item] = true
		add(item, need - Holds(item))
	end
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do material(m[1]) end
	for _, tool in ipairs(st.tools or {}) do
		for _, mat in ipairs(tool.kind == "make" and tool.mats or {}) do material(mat[1]) end
	end
	for item in pairs(all.need or {}) do
		if not seen[item] then rest[#rest + 1] = item end
	end
	table.sort(rest)
	for _, item in ipairs(rest) do material(item) end
	if #bankList > 0 then
		local side = ns.Faction and ns.Faction() or nil
		local banks = {}
		for _, id in ipairs(ns.Banks or {}) do
			local rec = ns.Npcs and ns.Npcs[id]
			local s = type(rec) == "table" and rec[2]
			if not side or not s or s == side then banks[#banks + 1] = id end
		end
		local name, place, where = Npc(banks)
		local sub = table.concat(bankList, ", ")
		if where then sub = sub .. " · " .. where end
		d:Row({ left = L["Go to Bank"], leftInk = "WARN", sub = sub, subInk = "TEXT" })
		local go = GoButton(name, place)
		if go then d:Buttons({ go }, 4) end
	end
	if #mailList > 0 then
		d:Row({ left = L["Go to Mailbox"], leftInk = "WARN", sub = table.concat(mailList, ", "), subInk = "TEXT" })
	end
end

-- The learn row of a step the character doesn't know yet: how, the fee (a trainer's or the
-- pattern's, what this character pays; a currency's count where the vendor asks one), who and a Go
-- button; a reputation pattern says the standing it needs; a pattern in the bags gets Learn Pattern
-- (the item used through a secure button, SecureOver.lua).
local function LearnRows(d, st)
	local learn = st.learn
	local name, place, where, npcID = Npc(learn.npcs)
	local fee = FeeAt(learn.fee, learn.fees, npcID)
	if not fee and not learn.words and learn.item and ns.Calc.Vendor then fee = ns.Calc.Vendor(learn.item) end
	local inBags = learn.item and Holds(learn.item) > 0
	local word = inBags and L["Learn Pattern"] or LEARN_WORDS[learn.how] or L["Buy Pattern"]
	-- (A currency price is words, too long for the right side: under the row, before the place.)
	local right, parts = nil, {}
	-- (Bought already, in the bank or the mailbox: Professionally Lost's "In your bank/mail".)
	local bank, mail = 0, 0
	if not inBags and learn.item then bank, mail = Stored(learn.item) end
	if bank > 0 then parts[#parts + 1] = L["In Bank"] elseif mail > 0 then parts[#parts + 1] = L["In Mail"] end
	if not inBags and bank == 0 and mail == 0 then
		if fee and fee > 0 then right = Money(fee) elseif learn.words then parts[#parts + 1] = learn.words end
	end
	parts[#parts + 1] = RepNeed(learn.rep)
	if bank > 0 or mail > 0 then word = L["Learn Pattern"] else parts[#parts + 1] = where end
	local sub = #parts > 0 and table.concat(parts, " · ") or nil
	-- (A pattern's own tooltip: the game's "Requires <profession> (n)" for learning it, beside the
	-- recipe's spell tooltip on the step row.)
	d:Row({ left = word, leftInk = "LABEL", right = right, sub = sub, subInk = "TEXT",
		tip = learn.item and Doc.ItemTip(learn.item) or nil })
	local buttons = {}
	if inBags then
		local item = learn.item
		buttons[#buttons + 1] = { text = L["Learn Pattern"],
			secure = function() return { type = "item", item = "item:" .. item } end,
			after = function() if ns.Changed then ns.Changed() end end }
	end
	if bank > 0 or mail > 0 then
		local St = ns.Store
		local open = St and ((bank > 0 and St.BankOpen and St.BankOpen()) or (mail > 0 and St.MailOpen and St.MailOpen()))
		buttons[#buttons + 1] = { text = L["Take Pattern"], off = not open,
			tip = function(tip)
				tip:SetText(L["Take Pattern"])
				tip:AddLine(bank > 0 and L["Open the bank first."] or L["Open the mailbox first."], nil, nil, nil, true)
			end,
			onClick = function() if St and St.Fetch then St.Fetch(learn.item) end end }
	end
	local go = GoButton(name, place)
	if go and bank == 0 and mail == 0 then buttons[#buttons + 1] = go end
	if #buttons > 0 then d:Buttons(buttons, 4) end
end

-- The tools this step is the first to need (RouteData.ToolNeeds): made first, bought, or taken from
-- the bank or the mailbox. One in the bags needs no row. A tool made first: how its recipe is
-- learned when it isn't yet (the same rows as a step's: trainer and fee, or the formula's vendor,
-- price and Go), then what one craft of it takes, have/need on the right (owner route rule).
local function ToolRows(d, st)
	for _, need in ipairs(st.tools or {}) do
		local item = need.item
		local name = item and (Doc.ItemName(item, d)) or "?"
		if need.kind == "held" and item and Holds(item) == 0 then
			local bank = Stored(item)
			d:Row({ left = (bank > 0 and L["Take %s From Bank"] or L["Take %s From Mail"]):format(name), leftInk = "WARN" })
		elseif need.kind == "make" then
			d:Row({ left = L["Make %s First"]:format(name), leftInk = "WARN", sub = Doc.RecipeName(need.spell), subInk = "TEXT",
				tip = Doc.SpellTip(need.spell) })
			if need.learn and not Known(need.spell) then LearnRows(d, { learn = need.learn }) end
			for _, mat in ipairs(need.mats or {}) do
				local m, n = mat[1], mat[2]
				local mname, icon = Doc.ItemName(m, d)
				-- (Where to buy it: the vendor that sells it, else the Auction House.)
				local _, _, where = Npc(mat.npcs)
				where = where or L["Auction House"]
				-- (Owned already and not all in the bags: where it is, as Go to Bank above says.)
				if (mat[3] or Holds(m)) >= n and Holds(m) < (st.all and st.all.need and st.all.need[m] or n) then
					local bank, mail = Stored(m)
					if bank > 0 then where = L["In Bank"] elseif mail > 0 then where = L["In Mail"] end
				end
				local sub = L["For %s"]:format(name) .. " · " .. where
				d:Row({ icon = icon, left = mname, right = ("%d/%d"):format(math.min(mat[3] or Holds(m), n), n), rightInk = "VALUE",
					sub = sub, subInk = "OFF", indent = 8, tip = Doc.ItemTip(m) })
			end
		elseif need.kind == "buy" then
			local npc, place, where = Npc(need.npcs)
			d:Row({ left = L["Buy %s"]:format(name), leftInk = "WARN", right = need.price and need.price > 0 and Money(need.price) or nil,
				sub = where, subInk = "TEXT" })
			local go = GoButton(npc, place)
			if go then d:Buttons({ go }, 4) end
		elseif need.kind == "none" then
			d:Row({ left = L["Needs %s"]:format(name), leftInk = "WARN" })
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Quest gates (Professionally Lost's quest steps, made plain): a rank learned by a quest (Cooking's
-- Clamlette Surprise, First Aid's Triage, Fishing's Nat Pagle) and a specialization's quest say
-- "Quest First: <name>" in WARN until it is turned in, with "In Quest Log" once taken and "Done"
-- once turned in (C_QuestLog.IsQuestFlaggedCompleted / IsOnQuest, QuestLogDocumentation.lua on
-- Forever). QUEST_ACCEPTED and QUEST_TURNED_IN draw the page again (below), nothing else.
-- ---------------------------------------------------------------------------------------------

-- A quest's state for this character: "done" (turned in), "active" (in the quest log) or nil.
local function QuestState(id)
	local Q = rawget(_G, "C_QuestLog")
	if type(id) ~= "number" or type(Q) ~= "table" then return nil end
	local secret = rawget(_G, "issecretvalue")
	if type(Q.IsQuestFlaggedCompleted) == "function" then
		local ok, done = pcall(Q.IsQuestFlaggedCompleted, id)
		if ok and not (secret and secret(done)) and done == true then return "done" end
	end
	if type(Q.IsOnQuest) == "function" then
		local ok, on = pcall(Q.IsOnQuest, id)
		if ok and not (secret and secret(on)) and on == true then return "active" end
	end
	return nil
end
RoutePage.QuestState = QuestState

-- A quest's name: the game's (or the data's), else `fallback` (Ranks.lua's English name).
local function QuestTitle(id, fallback)
	local W = ns.Where
	local name = W and W.QuestName and type(id) == "number" and W.QuestName(id) or nil
	if (not name or name == L["Quest %d"]:format(id or 0)) and fallback then name = fallback end
	return name or (id and L["Quest %d"]:format(id)) or "?"
end

local QUEST_STATE_WORDS = { done = L["Done"], active = L["In Quest Log"] }
local QUEST_STATE_INK = { done = "GOOD", active = "VALUE" }

-- The words and ink of a quest gate: "Quest First: <name>" (WARN until turned in), its state.
local function QuestGate(id, fallback)
	local state = QuestState(id)
	return L["Quest First: %s"]:format(QuestTitle(id, fallback)), state ~= "done" and "WARN" or "TEXT",
		QUEST_STATE_WORDS[state], QUEST_STATE_INK[state]
end
RoutePage.QuestGate = QuestGate

-- The quest of a specialization spell for this side, or nil.
local function SpecQuest(spec)
	local Sp = ns.RouteSpecs
	local e = Sp and Sp.Info and Sp.Info(spec)
	return e and Sp.Quest and Sp.Quest(e) or nil
end

-- The station a step's recipe is made at (Data/Client.lua's RecipeFocus: an anvil, a forge, a loom):
-- the game's own name where it says one unmistakably (C_TradeSkillUI.GetRecipeRequirements of a
-- recipe that asks for nothing else: its one entry), kept for the session; else the client data's
-- English name (FocusNames).
local stationNames = {}
local function StationName(focus, spell)
	if stationNames[focus] then return stationNames[focus] end
	local TS = rawget(_G, "C_TradeSkillUI")
	if type(TS) == "table" and type(TS.GetRecipeRequirements) == "function" and type(spell) == "number" then
		local tools = ns.RecipeTools and ns.RecipeTools[spell]
		local ok, list = pcall(TS.GetRecipeRequirements, spell)
		local e = ok and type(list) == "table" and #list == 1 and not tools and list[1]
		local name = type(e) == "table" and e.name
		local secret = rawget(_G, "issecretvalue")
		if type(name) == "string" and name ~= "" and not (secret and secret(name)) then
			stationNames[focus] = name
			return name
		end
	end
	return ns.FocusNames and ns.FocusNames[focus] or nil
end
RoutePage.StationName = StationName

-- What holds the step back: the rank cap, the level, a specialization (WARN). A rank or
-- specialization learned by a quest says the quest first.
local BringRows
local function GateRows(d, st, plan)
	local gate = st.gate
	if gate.rank then
		local rank = gate.rank
		local name, place, where, npcID = Npc(rank.npcs)
		local how = (RANK_WORDS[rank.kind] or L["Train %s"]):format(rank.name or "")
		local fee = FeeAt(rank.fee, rank.paid, npcID)
		local right, rightInk = fee and fee > 0 and Money(fee) or nil, nil
		-- (A quest rank: the quest named, its state on the right: In Quest Log, Done.)
		if rank.kind == "quest" and rank.quest then
			local words, _, state, ink = QuestGate(rank.quest, rank.questName)
			how = words
			if state then right, rightInk = state, ink end
		end
		d:Row({ left = L["Capped at %d"]:format(rank.cap or st.from), leftInk = "WARN",
			right = right, rightInk = rightInk,
			sub = how .. (rank.skill and (" · " .. Doc.SkillAt(rank.skill, rank.level)) or "") .. (where and (" · " .. where) or ""),
			subInk = "WARN" })
		local go = GoButton(name, place)
		if go then d:Buttons({ go }, 4) end
		-- (What its quest asks to bring: the rank row's own list, plan.bring.)
		for _, row in ipairs(plan and plan.ranks or {}) do
			if row.rank and row.rank.name == rank.name and plan.bring and plan.bring[row] then BringRows(d, plan.bring[row]) end
		end
	end
	if gate.level then d:Row({ left = L["Minimum Level %d"]:format(gate.level), leftInk = "WARN" }) end
	if gate.spec then
		local q = SpecQuest(gate.spec)
		local left, ink, right, rightInk
		if q then left, ink, right, rightInk = QuestGate(q) end
		d:Row({ left = L["Needs %s"]:format(ns.SpellName(gate.spec) or tostring(gate.spec)), leftInk = "WARN",
			sub = left, subInk = ink, right = right, rightInk = rightInk })
	end
end

-- A material a vendor sells only a few of a visit (Can.Stock: EG Link's limited stock): where the step's
-- bought units come from, under its row. "Vendor Has 5" (the units planned from it: one visit's stock in
-- all, no restock assumed), then the Auction House's, or No Price Yet, for the rest (DESIGN 2.1, 5.2).
-- "(Max Qty Unknown)": nobody recorded that vendor's stock; the smallest seen elsewhere (owner, 2026-12-16).
local function StockRows(d, item, src)
	local Can = ns.Can
	local stock, guess
	if Can and Can.Stock then stock, guess = Can.Stock(item) end
	if type(stock) ~= "number" or type(src) ~= "table" then return end
	if not ((src.vendor or 0) > 0 or (src.ah or 0) > 0 or (src.none or 0) > 0) then return end
	if (src.vendor or 0) > 0 then
		local word = guess and L["Vendor Has %d (Max Qty Unknown)"] or L["Vendor Has %d"]
		d:Row({ left = word:format(stock), leftInk = "TEXT", indent = 8, right = tostring(src.vendor), rightInk = "VALUE" })
	end
	if (src.ah or 0) > 0 then
		d:Row({ left = L["Auction House"], leftInk = "TEXT", indent = 8, right = tostring(src.ah), rightInk = "VALUE" })
	end
	if (src.none or 0) > 0 then
		d:Row({ left = L["No Price Yet"], leftInk = "WARN", indent = 8, right = tostring(src.none), rightInk = "WARN" })
	end
end

-- WHERE TO FARM (owner, 2026-12-18): the best zones to farm a material Gather It Yourself has the
-- character gather, by Gathering.lua's G.Farm (best first: the blacklist, faction, level and continent
-- kept; kept per item and zone there). Up to `most` of them, or nil: not a farmable material (G.Farm
-- asks the small GatherItems list first, so the gathering data is loaded only for one: DataLink, after
-- a fight), or no zone known. A fish never: its row says where it bites (Fish %d in %s).
local function FarmZones(item, most)
	local G, X = ns.Gathering, ns.RouteExtras
	if not (G and G.Farm and G.ZoneName) or (X and X.IsFish and X.IsFish(item)) then return nil end
	local out = {}
	for _, z in ipairs(G.Farm(item) or {}) do
		local name = G.ZoneName(z.zone)
		if name then out[#out + 1] = { zone = z.zone, name = name } end
		if #out >= most then break end
	end
	return out[1] and out or nil
end

-- The materials of a step in all: have/need on the right, the count a craft takes under it.
-- (gather: Gather It Yourself; a material it gathers, short in the bags, says its best zone: Farm in.)
local function MaterialRows(d, st, fishing, fishKnown, gather)
	local all = st.all or {}
	local X = ns.RouteExtras
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
		local item, n, made = m[1], m[2], m[3]
		local need = all.need and all.need[item]
		local name, icon = Doc.ItemName(item, d)
		local sub = L["%d per craft"]:format(n)
		if made then sub = sub .. " · " .. L["Made on the route"] end
		if all.gather and all.gather[item] then
			sub = sub .. " · " .. L["To gather"]
			local zones = gather and all.gather[item] > 0 and FarmZones(item, 1)
			if zones then sub = sub .. " · " .. L["Farm in %s"]:format(zones[1].name) end
		end
		if all.make and all.make[item] then sub = sub .. " · " .. L["To make"] end
		-- (A material the character can't get under Gather It Yourself: its reason, Can.lua.)
		for _, e in ipairs(st.needs and st.needs.items or {}) do
			if e.item == item and e.text then sub = sub .. " · " .. e.text break end
		end
		-- (Cooking's fish, with Fishing known (plan.fishKnown; nothing of fishing without it, 2026-12-16):
		-- where it bites, or bought when fish aren't planned.)
		if fishKnown and X and X.IsFish and X.IsFish(item) then
			local short = (need or 0) - (all.have and all.have[item] or 0)
			local _, zone = X.FishWater(item)
			if fishing and short > 0 and zone then
				sub = sub .. " · " .. L["Fish %d in %s"]:format(short, zone)
			elseif not fishing then
				sub = sub .. " · " .. L["Buy or Fish"]
			end
		end
		local right
		if need then right = ("%d/%d"):format(math.min(all.have and all.have[item] or 0, need), need) end
		-- (Short in the bags with more in the bank: Professionally Lost's "Bank: X xN".)
		local inBags = Holds(item)
		local bank = need and inBags < need and select(1, Stored(item)) or 0
		if bank > 0 then sub = sub .. " · " .. L["%d in Bank"]:format(bank) end
		local dust = all.src and all.src[item] and all.src[item].dust
		if dust then sub = sub .. " · " .. L["%d From Disenchanting"]:format(dust) end
		d:Row({ icon = icon, left = name, right = right, rightInk = "VALUE", sub = sub, subInk = "OFF",
			tip = Doc.ItemTip(item) })
		StockRows(d, item, all.src and all.src[item])
	end
end

-- A cost row: the amount, or "No price yet" when nothing in it has a usable price (a known part of
-- 0 is no cost, as the recipe page says it: Pages.lua Cost per Craft).
-- The owned materials a route uses, by where they came from (RoutePlan's total.owned: Origins.lua), each
-- taken off Total Purchase Cost: gathered (what it saves), bought earlier (worth now, what was paid in
-- its name and tooltip: already paid for, not savings), unknown (owned before this was kept).
local function OwnedRows(d, owned)
	if type(owned) ~= "table" then return end
	if (owned.gathered or 0) > 0 then
		d:Row({ left = L["Gathered (Saves)"], leftInk = "GOOD", indent = 8, right = Money(owned.gathered), rightInk = "GOOD" })
	end
	if (owned.bought or 0) > 0 then
		local paidKnown = (owned.unpaid or 0) == 0 and (owned.paid or 0) > 0
		d:Row({ left = paidKnown and L["Bought Earlier (Paid %s)"]:format(Money(owned.paid)) or L["Bought Earlier"],
			leftInk = "TEXT", indent = 8, right = Money(owned.bought), rightInk = "TEXT",
			tip = function(tip)
				tip:SetText(L["Bought Earlier"])
				tip:AddDoubleLine(L["Worth Now"], Money(owned.bought), 1, 1, 1, 1, 1, 1)
				if (owned.paid or 0) > 0 then tip:AddDoubleLine(L["Paid"], Money(owned.paid), 1, 1, 1, 1, 1, 1) end
				if (owned.unpaid or 0) > 0 then
					tip:AddLine(L["%d bought with no price recorded"]:format(owned.unpaid), nil, nil, nil, true)
				end
				tip:AddLine(L["Already paid for: not savings. Part of Total Purchase Cost."], nil, nil, nil, true)
			end })
	end
	if (owned.unknown or 0) > 0 then
		d:Row({ left = L["Owned, Origin Unknown"], leftInk = "OFF", indent = 8, right = Money(owned.unknown), rightInk = "OFF",
			tip = function(tip)
				tip:SetText(L["Owned, Origin Unknown"])
				tip:AddLine(L["Owned before Glowey's Recipes kept where materials came from, or got by mail, trade or the account bank."], nil, nil, nil, true)
			end })
	end
end

local function CostRow(d, known, whole, cost, missing)
	if missing and (cost or 0) <= 0 then
		d:Row({ left = whole, leftInk = "LABEL", right = L["No price yet"], rightInk = "WARN" })
	else
		d:Row({ left = missing and known or whole, leftInk = "LABEL", right = Money(cost) })
	end
end

-- What the step pays trainers: its recipe when a trainer teaches it, the rank its cap waits on (a
-- trainer's or a book's, as the route's totals count it), and a tool's recipe a trainer teaches;
-- each at the fee of the trainer the card names.
local function TrainingCost(st)
	local sum = 0
	local learn = st.learn
	if learn and learn.how == "trainer" then
		local _, _, _, npcID = Npc(learn.npcs)
		sum = sum + (FeeAt(learn.fee, learn.fees, npcID) or 0)
	end
	local rank = st.gate and st.gate.rank
	if rank and (rank.kind == "trainer" or rank.kind == "book") then
		local _, _, _, npcID = Npc(rank.npcs)
		sum = sum + (FeeAt(rank.fee, rank.paid, npcID) or 0)
	end
	for _, need in ipairs(st.tools or {}) do
		local l = need.kind == "make" and need.learn
		if l and l.how == "trainer" then sum = sum + (l.fee or 0) end
	end
	return sum
end

-- The step's money rows (never a stand-in: a step with an unpriced or old material says "Known").
local function MoneyRows(d, st, gather)
	local per, all = st.perCraft or {}, st.all or {}
	local missing = #(per.unpriced or {}) + #(per.old or {}) > 0
	if gather then
		if (all.toBuy or 0) > 0 then d:Row({ left = L["Still to Buy"], leftInk = "LABEL", right = Money(all.toBuy) }) end
		return
	end
	if per.cost then
		CostRow(d, L["Known Cost per Craft"], L["Cost per Craft"], per.cost, missing)
	end
	-- (Total Purchase Cost: every material the step uses, bought; Still to Buy under it when owned
	-- materials take some off: owner, 2026-12-15. The step's owned rows by origin are the route's totals'.)
	if all.cost then
		CostRow(d, L["Known Purchase Cost"], L["Total Purchase Cost"], all.cost, missing)
		if all.toBuy and all.toBuy ~= all.cost then
			CostRow(d, L["Still to Buy (Known Prices)"], L["Still to Buy"], all.toBuy, missing)
		end
	end
	if st.perPoint and not missing then
		d:Row({ left = L["Cost per Skill Point"], leftInk = "LABEL", right = Money(st.perPoint) })
		-- (Why not all guaranteed points: what the cheapest recipe sure to give one costs there.)
		local o = st.other
		if o then
			d:Row({ left = L["Some Crafts Give No Point"], leftInk = "LABEL", subInk = "TEXT",
				sub = o.none and L["No sure recipe at this skill."] or L["Sure recipe: %s, %s per point"]:format(Doc.RecipeName(o.spell), Money(o.each)),
				tip = o.spell and Doc.SpellTip(o.spell) or nil })
		end
	end
end

-- What Check Prices reads for a step: its bought materials and the ones with no price.
local function StepItems(st)
	local out, seen = {}, {}
	local function add(id)
		if not seen[id] then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
		if not m[3] then add(m[1]) end
	end
	return out
end

-- Every item Check Prices reads for the route: each step's (StepItems), the current step's first.
local function RouteItems(plan, first)
	local out, seen = {}, {}
	local function add(st)
		for _, id in ipairs(StepItems(st)) do
			if not seen[id] then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end
	if first then add(first) end
	for _, st in ipairs(plan.steps) do add(st) end
	return out
end

-- No step applies (the route's end, or no allowed recipe gives the next point): the learned
-- recipes that still give points (plan.fallbacks: RoutePlan's Fallbacks, Professionally Lost's
-- Fallback list), each with its skill-up chance; "Can Make n" when the bags hold the materials.
-- A click shows the recipe, as a step's does.
local function FallbackRows(d, plan, ctx, line)
	local list = plan.fallbacks
	if type(list) ~= "table" or #list == 0 then return end
	d:Gap(4)
	d:Row({ left = L["Known Recipes Still Giving Skill"], leftInk = "LABEL", right = L["Chance"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local spell = e.spell
		d:Row({ left = Doc.RecipeName(spell), leftInk = "TEXT", right = Doc.Pct(math.min(1, e.chance or 0)),
			rightInk = (e.chance or 0) >= 1 and "GOOD" or "VALUE",
			sub = (e.can or 0) > 0 and L["Can Make %d"]:format(e.can) or nil, subInk = "OFF", tip = Doc.SpellTip(spell),
			onClick = function() RoutePage.Pick(line, spell, ctx) end })
	end
end

-- Craft From Bags (plan.bags: RoutePlan's BagCrafts, owner decision 2026-12-16): above the steps, in
-- both modes, the learned recipes that still give points and that the owned materials make now, each
-- with its skill-up chance and how many. A click shows the recipe, as a fallback row's does.
local function BagRows(d, plan, ctx, line)
	local list = plan.bags
	if type(list) ~= "table" or #list == 0 then return end
	d:Gap(6)
	d:Row({ left = L["Craft From Bags"], leftInk = "LABEL", right = L["Chance"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local spell = e.spell
		d:Row({ left = Doc.RecipeName(spell), leftInk = "TEXT", right = Doc.Pct(math.min(1, e.chance or 0)),
			rightInk = (e.chance or 0) >= 1 and "GOOD" or "VALUE",
			sub = L["Can Make %d"]:format(e.can or 0), subInk = "OFF", tip = Doc.SpellTip(spell),
			onClick = function() RoutePage.Pick(line, spell, ctx) end })
	end
end

-- A step on a pattern not learned yet (not limited stock): what to craft if the pattern can't be
-- had (st.fallback: a known or trainer recipe over the step's points; Professionally Lost's
-- "If you can't get the pattern above").
local function PatternFallbackRows(d, st, ctx, line)
	local f = st.fallback
	if type(f) ~= "table" or not f.spell then return end
	d:Row({ left = L["No Pattern? Or Craft"], leftInk = "LABEL" })
	local parts = {}
	if f.upto and f.upto < st.to then parts[#parts + 1] = L["Until Skill %d"]:format(f.upto) end
	if not f.learned then parts[#parts + 1] = L["Learn at Trainer"] end
	d:Row({ left = Doc.RecipeName(f.spell), leftInk = "TEXT", indent = 8, right = L["About %d"]:format(f.crafts or 0),
		rightInk = "VALUE", sub = #parts > 0 and table.concat(parts, " · ") or nil, subInk = "OFF", tip = Doc.SpellTip(f.spell),
		onClick = function() RoutePage.Pick(line, f.spell, ctx) end })
end

-- How often a limited pattern's vendors restock (Data/VendorLimited.lua's VendorRestock, CMaNGOS
-- classic-db incrtime: Professionally Lost's "Restocks every ~2 h"): "Restocks Every ~2 h",
-- "~20 min-2 h" across vendors that differ, or "Restocks Over Time" without a known interval.
local function Span(secs)
	if secs < 3600 then return L["%d min"]:format(math.max(1, math.floor(secs / 60 + 0.5))) end
	if secs >= 2 * 86400 then return L["%d days"]:format(math.floor(secs / 86400 + 0.5)) end
	local h = math.floor(secs / 1800 + 0.5) / 2
	return L["%s h"]:format(h == math.floor(h) and tostring(h) or ("%.1f"):format(h))
end
function RoutePage.RestockText(item)
	local r = item and ns.VendorRestock and ns.VendorRestock[item]
	if type(r) ~= "table" then return L["Restocks Over Time"] end
	local lo, hi = Span(r[1]), Span(r[2])
	return L["Restocks Every ~%s"]:format(lo == hi and lo or (lo .. "-" .. hi))
end

-- ---------------------------------------------------------------------------------------------
-- The route's extras (RouteExtras.lua: Professionally Lost's side crafts, supplements, "While
-- you're there" and the dust its gear gives Enchanting), on the step card
-- ---------------------------------------------------------------------------------------------

local function CraftsWord(n) return Plural(n, "%d Craft", "%d Crafts"):format(n) end

-- Why the step differs from the plan without the character's other professions (st.cause:
-- RoutePlan's Plain, Professionally Lost's "Changed because..."): which, and what each gives it.
local function CauseWords(cause)
	local names = {}
	for _, l in ipairs(cause.lines or {}) do names[#names + 1] = LineName(l) end
	return table.concat(names, ", ")
end
local function CauseRows(d, st)
	local cause = st.cause
	if type(cause) ~= "table" or #(cause.lines or {}) == 0 then return end
	local parts, seen = {}, {}
	for _, it in ipairs(cause.items or {}) do
		if not seen[it.item] then
			seen[it.item] = true
			local word = it.kind == "gather" and L["%s gathers %s"] or L["%s makes %s"]
			parts[#parts + 1] = word:format(LineName(it.line), (Doc.ItemName(it.item, d)))
		end
	end
	for _, l in ipairs(cause.lines) do
		if l == 333 and not seen.dust then
			seen.dust = true
			parts[#parts + 1] = L["Its gear disenchants for Enchanting"]
		end
	end
	d:Row({ left = L["Changed by %s"]:format(CauseWords(cause)), leftInk = "LABEL", sub = table.concat(parts, " · "), subInk = "TEXT" })
end

-- Cooking: a recipe without fish beside a fish step (st.noFish), or, fish left out of the plan,
-- the fish recipe for the step's points (st.withFish).
local function FishRows(d, st, ctx, line)
	local f, label = st.noFish, L["No Fish? Or Craft"]
	if not f then f, label = st.withFish, L["With Fishing: Or Craft"] end
	if type(f) ~= "table" or not f.spell then return end
	d:Row({ left = label, leftInk = "LABEL" })
	local parts = {}
	if f.upto then parts[#parts + 1] = L["Until Skill %d"]:format(f.upto) end
	if not f.learned then parts[#parts + 1] = L["Learn at Trainer"] end
	d:Row({ left = Doc.RecipeName(f.spell), leftInk = "TEXT", indent = 8, right = L["About %d"]:format(f.crafts or 0),
		rightInk = "VALUE", sub = #parts > 0 and table.concat(parts, " · ") or nil, subInk = "OFF", tip = Doc.SpellTip(f.spell),
		onClick = function() RoutePage.Pick(line, f.spell, ctx) end })
end

-- A stock-only material the bags hold, used by a known recipe instead of the step (st.side).
local function SideRows(d, st, ctx, line)
	local s = st.side
	if type(s) ~= "table" or not s.spell then return end
	d:Row({ left = L["Or Craft Instead"], leftInk = "LABEL" })
	local parts = { L["Uses %s on Hand"]:format((Doc.ItemName(s.rare, d))) }
	if s.upto then parts[#parts + 1] = L["Until Skill %d"]:format(s.upto) end
	d:Row({ left = Doc.RecipeName(s.spell), leftInk = "TEXT", indent = 8, right = CraftsWord(s.crafts or 0), rightInk = "VALUE",
		sub = table.concat(parts, " · "), subInk = "OFF", tip = Doc.SpellTip(s.spell),
		onClick = function() RoutePage.Pick(line, s.spell, ctx) end })
end

-- Known (or trainer) recipes giving points now from loot already in the bags (st.supplements).
local function SupplementRows(d, st, ctx, line, skill)
	local list = st.supplements
	if type(list) ~= "table" or #list == 0 then return end
	d:Row({ left = L["Extra Points from Loot on Hand"], leftInk = "LABEL" })
	local from = math.max(skill or 0, st.from)
	for _, s in ipairs(list) do
		local parts = { L["Skill %s"]:format(("%d-%d"):format(from, math.floor(from + (s.points or 0)))) }
		if s.covers then parts[#parts + 1] = L["Covers the Step"] end
		if not s.learned then parts[#parts + 1] = L["Learn at Trainer"] end
		d:Row({ left = Doc.RecipeName(s.spell), leftInk = "TEXT", indent = 8, right = CraftsWord(s.crafts or 0), rightInk = "VALUE",
			sub = table.concat(parts, " · "), subInk = "OFF", tip = Doc.SpellTip(s.spell),
			onClick = function() RoutePage.Pick(line, s.spell, ctx) end })
	end
end

-- A step sending the player to a far trainer or vendor: what else that town has for the routes.
local function TripRows(d, plan, st, line)
	local R, X = Route(), ns.RouteExtras
	if not (X and X.Trip and R and R.Kept) then return end
	local k = R.Kept(line)
	if not k then return end
	local others = {}
	for _, other in ipairs(R.KeptLines and R.KeptLines() or {}) do
		local ok = other ~= line and R.Kept(other)
		if ok then others[#others + 1] = { line = other, plan = ok.plan, guide = ok.ctx.guide } end
	end
	local level = UnitLevel and UnitLevel("player")
	local trip = X.Trip(plan, st, k.ctx.guide, others, type(level) == "number" and level or nil)
	if not trip then return end
	local function names(list) return X.Names(list, function(spell) return Doc.RecipeName(spell) end) end
	d:Row({ left = L["While There"], leftInk = "LABEL" })
	if #trip.train > 0 then d:Row({ left = L["Train"], leftInk = "TEXT", indent = 8, sub = names(trip.train), subInk = "OFF" }) end
	if #trip.buy > 0 then d:Row({ left = L["Buy Pattern"], leftInk = "TEXT", indent = 8, sub = names(trip.buy), subInk = "OFF" }) end
	for _, o in ipairs(trip.others) do
		d:Row({ left = L["%s Trainer"]:format(LineName(o.line)), leftInk = "TEXT", indent = 8, sub = names(o.items), subInk = "OFF" })
	end
	if trip.gold > 0 then
		d:Row({ left = L["Trip Cost in All"], leftInk = "LABEL", indent = 8, right = Money(trip.gold),
			sub = trip.unpriced and L["Plus the patterns"] or nil, subInk = "WARN" })
	end
end

-- What the step's gear disenchants into that Enchanting's route still needs (Plan for Enchanting).
local function DustRows(d, st, line)
	local R, X = Route(), ns.RouteExtras
	if not (X and X.DustFor and R and R.EnchantWants and R.Kept) then return end
	local k = R.Kept(line)
	local dust = k and X.DustFor(k.ctx.guide, st.spell, R.EnchantWants(line))
	if not dust then return end
	local parts = {}
	for _, pair in ipairs(dust) do parts[#parts + 1] = ("%s x%d"):format((Doc.ItemName(pair[1], d)), pair[2]) end
	d:Row({ left = L["Disenchant for Enchanting"], leftInk = "GOOD", sub = table.concat(parts, ", "), subInk = "TEXT" })
end

-- The step card for `plan` (Route.Get's), ctx: the page's (redraw). page (the whole Route page
-- under it, RoutePage.Draw): { said (the page's price-state set), check (the route's items) }.
local function DrawCard(d, plan, ctx, line, page)
	local st = CurrentStep(plan)
	if not st then
		local gap = plan.steps[1]
		if gap and gap.gap then
			d:Row({ left = L["No Recipe Gives Skill Here"], leftInk = "WARN", sub = L["Skill %s"]:format(Range(gap)), subInk = "TEXT" })
		else
			d:Line(L["No steps left."], "body", "OFF")
		end
		FallbackRows(d, plan, ctx, line)
		return
	end
	local at, n = Counted(plan, st)
	local icon
	local out = ns.Ask and ns.Ask("GetRecipeOutputItemData", st.spell)
	if type(out) == "table" then icon = out.icon end
	d:Row({ icon = icon, left = Doc.RecipeName(st.spell), leftInk = "VALUE", right = L["Step %d of %d"]:format(at, n),
		rightInk = "LABEL", sub = L["Skill %s"]:format(Range(st)), subInk = "TEXT", tip = Doc.SpellTip(st.spell),
		onClick = function() RoutePage.Pick(line, st.spell, ctx) end })
	local crafts = st.crafts or 0
	-- (More crafts than the skill range takes: the rest are made for later steps. 5.2.0)
	d:Row({ left = L["Crafts"], leftInk = "LABEL", right = st.sure and tostring(crafts) or L["About %d"]:format(crafts),
		sub = st.ups and L["%d for skill-ups"]:format(st.ups) or nil, subInk = "TEXT" })
	if st.keep then
		local names = {}
		for _, spell in ipairs(st.keep.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = L["Keep %d for Later"]:format(st.keep.count), leftInk = "WARN", sub = table.concat(names, ", "), subInk = "TEXT" })
	end
	-- (Make n More: extra crafts for the later steps that use more than the step's crafts make. No
	-- skill points; their materials are in the step's Materials in All. RoutePlan's MakeMore.)
	if st.makeMore then
		local names = {}
		for _, spell in ipairs(st.makeMore.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = L["Make %d More"]:format(st.makeMore.crafts), leftInk = "WARN", sub = table.concat(names, ", "), subInk = "TEXT" })
	end
	-- (A gap-fill step: the solve's filter refused its recipe, but nothing else gives these points.)
	if st.gapfill then d:Row({ left = L["Not Available Now"], leftInk = "WARN" }) end
	BankRows(d, st)
	if st.learn then LearnRows(d, st) end
	if st.tools then ToolRows(d, st) end
	-- (Where it is made: an anvil, a forge, a loom; PL's crafting stations.)
	local station = st.station and StationName(st.station, st.spell)
	if station then d:Row({ left = L["Needs %s"]:format(station), leftInk = "LABEL" }) end
	if st.gate then GateRows(d, st, plan) end
	local gather = plan.mode == "gather"
	d:Heading(L["Materials in All"])
	MaterialRows(d, st, plan.fishing, plan.fishKnown, gather)
	MoneyRows(d, st, gather)
	local per = st.perCraft or {}
	RoutePage.PriceState(d, { exact = st.all and st.all.exact, unpriced = per.unpriced, old = per.old, items = StepItems(st),
		check = page and page.check or nil, said = page and page.said or nil, showExact = not gather,
		redraw = ctx and ctx.redraw })
	local training = TrainingCost(st)
	if training > 0 then
		d:Gap(6)
		d:Row({ left = L["Total Training Cost"], leftInk = "LABEL", right = Money(training) })
	end
	if st.limited then
		local item = st.learn and st.learn.item
		d:Row({ left = L["Limited Stock"], leftInk = "WARN", sub = RoutePage.RestockText(item), subInk = "TEXT" })
		for _, spell in ipairs(st.ors or {}) do
			d:Row({ left = L["Or Craft: %s"]:format(Doc.RecipeName(spell)), leftInk = "TEXT", indent = 8, tip = Doc.SpellTip(spell) })
		end
		-- (A pattern that trades: its Auction House price, from the one price pipeline.)
		local info = item and rawget(_G, "GetItemInfo")
		local bound = info and select(14, info(item)) == 1   -- (bindType 1: binds when picked up)
		local ah = item and not bound and ns.Calc.PlanCost and ns.Calc.PlanCost(item, 1)
		if ah and ah > 0 then
			d:Row({ left = L["Buy Pattern on Auction House"], leftInk = "TEXT", indent = 8, right = Money(ah) })
		end
	end
	CauseRows(d, st)
	PatternFallbackRows(d, st, ctx, line)
	FishRows(d, st, ctx, line)
	SideRows(d, st, ctx, line)
	SupplementRows(d, st, ctx, line, plan.skill)
	DustRows(d, st, line)
	if st.learn or (st.gate and st.gate.rank) then TripRows(d, plan, st, line) end
	local R = Route()
	local buttons = { { text = L["Queue This Step"], off = crafts <= 0, onClick = function()
		R.QueueStep(line)
		if ns.Changed then ns.Changed() end
	end } }
	local cap = plan.cap or 0
	if cap > st.to and cap > plan.skill then
		buttons[#buttons + 1] = { text = L["Queue to Skill %d"]:format(cap), onClick = function()
			R.Queue(line, cap)
			if ns.Changed then ns.Changed() end
		end }
	end
	d:Buttons(buttons)
end

-- ---------------------------------------------------------------------------------------------
-- The step list, ranks and totals
-- ---------------------------------------------------------------------------------------------

-- What a quest rank asks the player to bring (RoutePlan's plan.bring): one row each, have/need on the
-- right, what the rest costs under it (in Total Training Cost).
function BringRows(d, list)
	for _, b in ipairs(list or {}) do
		local name, icon = Doc.ItemName(b.item, d)
		local sub
		if b.cost == nil then sub = L["No price yet"] elseif b.cost > 0 then sub = Money(b.cost) end
		d:Row({ icon = icon, left = name, indent = 8, right = ("%d/%d"):format(b.have, b.need), rightInk = "VALUE",
			sub = sub, subInk = b.cost == nil and "WARN" or "OFF", tip = Doc.ItemTip(b.item) })
	end
end

local function RankRow(d, row, plan)
	local rank = row.rank or {}
	local word = RANK_WORDS[rank.kind] or L["Train %s"]
	local sub
	-- (A rank a quest teaches: the quest is the row, "Learn Artisan" under it.)
	if rank.kind == "quest" and rank.quest then
		local left, ink, right, rightInk = QuestGate(rank.quest, rank.questName)
		local _, _, where = Npc(rank.npcs)
		local need = rank.skill or row.at or 0
		local parts = { word:format(rank.name or ""), Doc.SkillAt(need, rank.level) }
		if row.at and row.at > need then parts[#parts + 1] = L["Visit at Skill %d"]:format(row.at) end
		if where then parts[#parts + 1] = where end
		-- (Below the rank's level: the same words, in the warning ink.)
		local subInk = row.levelShort and "WARN" or "TEXT"
		d:Row({ left = left, leftInk = ink, right = right, rightInk = rightInk, sub = table.concat(parts, " · "), subInk = subInk })
		BringRows(d, plan and plan.bring and plan.bring[row])
		return
	end
	if rank.kind == "book" and rank.item then
		sub = (Doc.ItemName(rank.item, d))
	elseif rank.kind == "quest" and rank.questName then
		sub = L["Quest: %s"]:format(rank.questName)
	end
	local _, _, where, npcID = Npc(rank.npcs)
	local fee = FeeAt(rank.fee, rank.paid, npcID)
	if where then sub = sub and (sub .. " · " .. where) or where end
	-- (What the rank asks, then where the route plans the visit when that is later: the row stands at
	-- the visit, among the steps.)
	local need = rank.skill or row.at or 0
	local at = Doc.SkillAt(need, rank.level)
	if row.at and row.at > need then at = at .. " · " .. L["Visit at Skill %d"]:format(row.at) end
	sub = sub and (at .. " · " .. sub) or at
	local ink = row.levelShort and "WARN" or "TEXT"
	d:Row({ left = word:format(rank.name or ""), leftInk = "LABEL",
		right = fee and fee > 0 and Money(fee) or nil, sub = sub, subInk = ink })
end

local function StepList(d, plan, ctx, line, card)
	local current = CurrentStep(plan)
	local show = picked[line]
	d:Gap(6)
	d:Row({ left = L["Steps"], leftInk = "LABEL", right = L["Cost in All"], rightInk = "LABEL" })
	local ranksAt = {}
	for _, row in ipairs(plan.ranks or {}) do
		local i = row.before or 1
		ranksAt[i] = ranksAt[i] or {}
		table.insert(ranksAt[i], row)
	end
	local gather = plan.mode == "gather"
	local learned = {}   -- (a recipe is learned once: only its first step says how)
	-- (What the card above says of the current step is not said again here: the rank its cap gate
	-- names, and how its recipe is learned. Only with the card drawn: the whole page.)
	local gateRank = card and current and current.gate and current.gate.rank and current.gate.rank.name
	local marked = false  -- (one row marked: the picked recipe's first step, else the current step)
	local lastStation
	for i, st in ipairs(plan.steps) do
		for _, row in ipairs(ranksAt[i] or {}) do
			if not (gateRank and row.rank and row.rank.name == gateRank) then RankRow(d, row, plan) end
		end
		if st.gap or not st.spell then
			d:Row({ left = Range(st) .. "  " .. L["No Recipe Gives Skill Here"], leftInk = "WARN" })
		else
			local all = st.all or {}
			local per = st.perCraft or {}
			local missing = #(per.unpriced or {}) + #(per.old or {}) > 0
			local amount = gather and all.toBuy or all.cost
			local sub
			if st.learn and st.spell and not learned[st.spell] and not (card and st == current) then
				sub = LEARN_WORDS[st.learn.how] or L["Buy Pattern"]
				local need = RepNeed(st.learn.rep)
				if need then sub = sub .. " · " .. need end
			end
			if st.spell then learned[st.spell] = true end
			-- (A station other than the step before's, and a tool to make or buy before this step: said
			-- on the card for the current step.)
			local station = st.station and st.station ~= lastStation and StationName(st.station, st.spell)
			lastStation = st.station
			if station and not (card and st == current) then
				sub = (sub and (sub .. " · ") or "") .. L["Needs %s"]:format(station)
			end
			if not (card and st == current) then
				for _, need in ipairs(st.tools or {}) do
					local word = (need.kind == "make" and L["Make %s First"]) or (need.kind == "buy" and L["Buy %s"]) or nil
					if word and need.item then sub = (sub and (sub .. " · ") or "") .. word:format((Doc.ItemName(need.item, d))) end
				end
			end
			if missing then sub = (sub and (sub .. " · ") or "") .. L["Known Cost"] end
			if st.keep and not (card and st == current) then
				sub = (sub and (sub .. " · ") or "") .. L["Keep %d for Later"]:format(st.keep.count)
			end
			if st.makeMore and not (card and st == current) then
				sub = (sub and (sub .. " · ") or "") .. L["Make %d More"]:format(st.makeMore.crafts)
			end
			if st.gapfill and not (card and st == current) then sub = (sub and (sub .. " · ") or "") .. L["Not Available Now"] end
			if st.cause and not (card and st == current) then
				sub = (sub and (sub .. " · ") or "") .. L["Changed by %s"]:format(CauseWords(st.cause))
			end
			if st.needs and st.needs.text then sub = (sub and (sub .. " · ") or "") .. st.needs.text end
			-- (A side craft from stock on hand, said on the card for the current step.)
			if st.side and st.side.spell and not (card and st == current) then
				sub = (sub and (sub .. " · ") or "") .. L["Or Craft: %s"]:format(Doc.RecipeName(st.side.spell))
			end
			local spell = st.spell
			local mark = not marked and ((show and spell == show) or (not show and st == current))
			if mark then marked = true end
			d:Row({ left = Range(st) .. "  " .. Doc.RecipeName(spell),
				leftInk = st == current and "VALUE" or "TEXT",
				right = amount and amount > 0 and Money(amount) or nil, sub = sub, subInk = missing and "WARN" or "OFF",
				marked = mark, tip = Doc.SpellTip(spell),
				onClick = function() RoutePage.Pick(line, spell, ctx) end })
		end
	end
	for _, row in ipairs(ranksAt[#plan.steps + 1] or {}) do RankRow(d, row, plan) end
end

local function Totals(d, plan, ctx, line, said)
	local total = plan.total or {}
	local target = total.toSkill or plan.target or plan.skill
	local gather = plan.mode == "gather"
	d:Gap(6)
	local missing = (total.unpriced or 0) + (total.old or 0) > 0
	-- A receipt (owner, 2026-12-15): every row that costs money above the line (Still to Buy, the
	-- owned materials by where they came from, training, patterns), a rule, and Total Purchase Cost as
	-- the bottom line, the sum of the rows above it. What saves money (a cheaper route, Auction House
	-- patterns) comes after, apart. Gather It Yourself: what is still bought (gathered materials are
	-- not bought), training and patterns.
	local training, patterns = total.training or 0, total.patterns or 0
	local owned = not gather and total.toBuy and total.cost and total.toBuy ~= total.cost
	local materials = gather and (total.toBuy or 0) or (total.cost or 0)
	local above = 0
	if gather or owned then
		CostRow(d, L["Still to Buy to %d (Known Prices)"]:format(target), L["Still to Buy to %d"]:format(target),
			total.toBuy or 0, missing)
		above = above + 1
		if owned then
			OwnedRows(d, total.owned)
			if (total.dust or 0) > 0 then
				d:Row({ left = L["From Disenchanting (Estimate)"], leftInk = "GOOD", indent = 8, right = Money(total.dust), rightInk = "GOOD" })
			end
		end
	elseif training > 0 or patterns > 0 then
		-- (Nothing owned: every material is still bought, the one materials row.)
		CostRow(d, L["Still to Buy to %d (Known Prices)"]:format(target), L["Still to Buy to %d"]:format(target),
			total.cost or 0, missing)
		above = above + 1
	end
	if training > 0 then
		d:Row({ left = L["Total Training Cost to %d"]:format(target), leftInk = "LABEL", right = Money(training) })
		above = above + 1
	end
	if patterns > 0 then
		d:Row({ left = L["Patterns to %d"]:format(target), leftInk = "LABEL", right = Money(patterns) })
		above = above + 1
	end
	if above > 0 then d:Rule() end
	-- (No material priced at all: No price yet, never training alone read as the whole.)
	CostRow(d, L["Known Purchase Cost to %d"]:format(target), L["Total Purchase Cost to %d"]:format(target),
		(missing and materials <= 0) and 0 or (materials + training + patterns), missing)
	if plan.better or plan.offer then d:Gap(6) end
	local items = {}
	for _, st in ipairs(plan.steps) do
		for _, id in ipairs(StepItems(st)) do items[#items + 1] = id end
	end
	RoutePage.PriceState(d, { exact = total.exact, unpriced = total.unpricedItems, old = total.oldItems, items = items, said = said,
		redraw = ctx and ctx.redraw })
	if plan.better and (plan.better.saves or 0) > 0 then
		d:Row({ left = L["Cheaper Route Saves"], leftInk = "GOOD", right = Money(plan.better.saves) })
		d:Buttons({ { text = L["Switch"], onClick = function()
			Route().Switch(line)
			if ctx and ctx.redraw then ctx.redraw() end
		end } })
	end
	-- (Patterns only the Auction House has: never in the route, so what they would save is said.)
	local offer = plan.offer
	if offer then
		local names = {}
		for _, spell in ipairs(offer.spells) do names[#names + 1] = Doc.RecipeName(spell) end
		d:Row({ left = L["Auction House Patterns Save"], leftInk = "GOOD", right = Money(offer.saves), subInk = "TEXT",
			sub = L["Patterns for %s: %s"]:format(Money(offer.price), table.concat(names, ", ")) })
	end
end

-- ---------------------------------------------------------------------------------------------
-- Specializations: a pick in two presses (Pick, then Confirm Pick or Cancel), on the page
-- ---------------------------------------------------------------------------------------------

local GROUP_WORDS = { main = L["Specialization"], master = L["Master Specialization"] }

local function TurnInCost(e)
	local Calc = ns.Calc
	local sum, unpriced = 0, {}
	for _, pair in ipairs(e.turnIns or {}) do
		local c = Calc.PlanCost and Calc.PlanCost(pair[1], pair[2])
		if c then sum = sum + c else unpriced[#unpriced + 1] = pair[1] end
	end
	return sum, unpriced
end

-- The recipes a specialization unlocks, folded under it (a click shows them, another folds them
-- again; kept while the window is open): each by name, its tooltip on the mouse.
local function SpecRecipes(d, e, ctx)
	local list = e.recipes
	if type(list) ~= "table" or #list == 0 then return end
	local st = d.state
	st.specOpen = st.specOpen or {}
	local open = st.specOpen[e.spell] == true
	d:Row({ left = L["Recipe List"], leftInk = "LABEL", right = open and L["Hide"] or L["Show"], rightInk = "ACCENT", indent = 8,
		onClick = function()
			st.specOpen[e.spell] = not open or nil
			if ctx and ctx.redraw then ctx.redraw() end
		end })
	if not open then return end
	local names = {}
	for _, id in ipairs(list) do names[#names + 1] = { id = id, name = Doc.RecipeName(id) or tostring(id) } end
	table.sort(names, function(a, b) return a.name < b.name end)
	for _, n in ipairs(names) do
		d:Row({ left = n.name, leftInk = "TEXT", indent = 16, tip = Doc.SpellTip(n.id) })
	end
end

local function SpecRows(d, line, ctx)
	local R = Route()
	local rows = R.Specs and R.Specs(line) or {}
	for _, row in ipairs(rows) do
		d:Heading(GROUP_WORDS[row.group] or L["Specialization"])
		-- (The group's own opening skill, not the character's: row.at is past it once the skill is.)
		local opens = row.opens or row.at
		if opens and row.level then
			d:Line(L["Opens at %s."]:format(Doc.SkillAt(opens, row.level)), "small", "TEXT")
		end
		for _, e in ipairs(row.list or {}) do
			local isPick = row.entry and row.entry.spell == e.spell
			local sub
			if (e.unlocks or 0) > 0 then sub = Plural(e.unlocks, "Unlocks %d recipe", "Unlocks %d recipes"):format(e.unlocks) end
			if e.used then sub = (sub and (sub .. " · ") or "") .. L["The route uses its recipes"] end
			d:Row({ left = ns.SpellName(e.spell) or tostring(e.spell), leftInk = isPick and "VALUE" or "TEXT",
				right = isPick and L["Picked"] or nil, rightInk = "GOOD", sub = sub, subInk = "OFF", tip = Doc.SpellTip(e.spell) })
			-- (Its quest, the gate to it: Quest First until turned in.)
			if e.quest then
				local left, ink, right, rightInk = QuestGate(e.quest)
				d:Row({ left = left, leftInk = ink, right = right, rightInk = rightInk, indent = 8 })
			end
			if e.turnIns and #e.turnIns > 0 then
				local sum, unpriced = TurnInCost(e)
				-- (Nothing priced: no amount, only the line naming what has no price.)
				if sum > 0 then
					d:Row({ left = #unpriced > 0 and L["Known Turn-In Cost in All"] or L["Turn-In Cost in All"], leftInk = "LABEL",
						right = Money(sum), indent = 8 })
				end
				if #unpriced > 0 then d:Line(L["No price: %s"]:format(Names(unpriced, d)), "small", "WARN", 8) end
			end
			SpecRecipes(d, e, ctx)
			local waiting = confirm and confirm.line == line and confirm.group == row.group and confirm.spell == e.spell
			if waiting then
				d:Buttons({
					{ text = L["Confirm Pick"], onClick = function()
						confirm = nil
						R.SetSpec(line, row.group, e.spell)
						if ctx and ctx.redraw then ctx.redraw() end
					end },
					{ text = L["Cancel"], onClick = function()
						confirm = nil
						if ctx and ctx.redraw then ctx.redraw() end
					end },
				}, 8)
			elseif not isPick then
				d:Buttons({ { text = L["Pick"], onClick = function()
					confirm = { line = line, group = row.group, spell = e.spell }
					if ctx and ctx.redraw then ctx.redraw() end
				end } }, 8)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Every profession's next step
-- ---------------------------------------------------------------------------------------------

local function AllProfessions(d, line)
	local list = Route().All and Route().All() or {}
	if #list < 2 then return end
	d:Gap(6)
	d:Row({ left = L["All Professions"], leftInk = "LABEL", right = L["Cost in All"], rightInk = "LABEL" })
	for _, e in ipairs(list) do
		local st = e.step
		local all = st and st.all or {}
		local W = ns.Window
		local other = W and W.OpenProfession and e.line ~= line
		-- (Its spell under the click, through the secure button over the row: Window.OpenAttrs. Asked
		-- by line, Cooking's and First Aid's opened Fishing.)
		d:Row({ left = LineName(e.line) .. "  " .. (e.skill or 0), leftInk = e.line == line and "VALUE" or "TEXT",
			right = all.cost and all.cost > 0 and Money(all.cost) or nil,
			sub = st and st.spell and Doc.RecipeName(st.spell) or nil, subInk = "OFF",
			secure = other and W.OpenAttrs and function() return W.OpenAttrs(e.line) end or nil,
			onClick = other and function() W.OpenProfession(e.line) end or nil })
	end
end

-- ---------------------------------------------------------------------------------------------
-- The route's switches, one press each (Professionally Lost's guide-window checkboxes): the same
-- settings as Options > Route; a press writes it (ns.Set) and Core.lua's SettingChanged plans again.
-- ---------------------------------------------------------------------------------------------

local COOKING, ENCHANTING = 185, 333
-- (The Fishing Route: this character's answer to "Gather all with Fishing?", saved on the character, not
-- a setting: RoutePlan.lua. Its row only on Cooking with Fishing known.)
local function FishingOn() return Route() ~= nil and Route().FishingRoute ~= nil and Route().FishingRoute() == true end
local function SetFishing(on) if Route() and Route().SetFishingRoute then Route().SetFishingRoute(on) end end
local function FishingKnown() return Route() ~= nil and Route().FishingRank ~= nil and Route().FishingRank() ~= nil end
local SWITCHES = {
	{ key = "routeGather", label = "Gather It Yourself" },
	{ text = L["Fishing Route"], get = FishingOn, set = SetFishing,
	  show = function(line) return line == COOKING and FishingKnown() end },
	{ key = "routeEnchant", label = "Plan for Enchanting" },
	-- (Plan From Bags: the owner's own words under it, 2026-12-16.)
	{ key = "routeOwned", label = "Plan From Bags", beta = true },
	-- (Use Disenchants: Enchanting's route only, 2026-12-19.)
	{ key = "routeDisenchant", label = "Use Disenchants", show = function(line) return line == ENCHANTING end },
}

function RoutePage.Switches(d, line)
	if not ns.Set then return end
	d:Gap(6)
	d:Row({ left = L["Route Switches"], leftInk = "LABEL" })
	for _, s in ipairs(SWITCHES) do
		if not s.show or s.show(line) then
			local on
			if s.get then on = s.get() else on = ns.Get(s.key) == true end
			d:Row({ left = s.text or L[s.label], leftInk = "TEXT", right = on and L["On"] or L["Off"], rightInk = on and "GOOD" or "OFF",
				sub = s.beta and L["May Change Routes Erratically - BETA"] or nil, subInk = s.beta and "WARN" or nil,
				onClick = function() if s.set then s.set(not on) else ns.Set(s.key, not on) end end })
		end
	end
	-- (The Buy Instead / Keep answers of "Can't Be Gathered", saved per character (Can.lua): forgotten in
	-- one press, so the route asks again. Only while some are saved; the right side says how many.)
	-- (Still to Make's Buy Instead / Make answers (Can.PartBuy) too: the same Buy Instead button gave
	-- them, so one row forgets both.)
	local Can = ns.Can
	local n = (Can and Can.BuyInsteadCount and Can.BuyInsteadCount() or 0)
		+ (Can and Can.PartBuyCount and Can.PartBuyCount() or 0)
	if n > 0 then
		d:Row({ left = L["Reset Buy Instead Answers"], leftInk = "TEXT", right = tostring(n), rightInk = "VALUE",
			onClick = function()
				Can.ResetBuyInstead()
				if Can.ResetPartBuy then Can.ResetPartBuy() end
			end })
	end
end

-- ---------------------------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------------------------

local WHY = {
	solving = L["Working out the route..."],
	combat = L["The route is worked out after the fight."],
	noline = L["No route for this profession."],
	nodata = L["No route for this profession."],
	stale = L["Working out the route..."],
}

-- The plan to draw for `line`, or nil after a line saying why.
local function PlanOr(d, line)
	local R = Route()
	if not R then
		d:Line(WHY.nodata, "body", "OFF")
		return nil
	end
	if S.linked then
		d:Line(L["Linked recipes have no route."], "body", "OFF")
		return nil
	end
	local plan, why = R.Get(line)
	if not plan then
		d:Line((WHY[why] or WHY.nodata), "body", "OFF")
		return nil
	end
	if plan.stale then d:Line(L["Updating the route..."], "tiny", "OFF") end
	return plan
end

-- "Gather all with Fishing?" (owner's words, 2026-12-16): asked on the Cooking route of a character
-- with Fishing until answered; Yes / No are the page's own buttons (the controller's cursor reaches
-- them like every Doc button; no popup). The answer: the Fishing Route, RoutePlan.lua.
local function FishingAsk(d, line)
	local R = Route()
	if not (R and R.AskFishing and R.AskFishing(line)) then return end
	d:Row({ left = L["Gather all with Fishing?"], leftInk = "WARN" })
	d:Buttons({ { text = L["Yes"], onClick = function() R.SetFishingRoute(true) end },
		{ text = L["No"], onClick = function() R.SetFishingRoute(false) end } }, 4)
end

-- Owner answer 6 (2026-12-16): under Gather It Yourself, the materials the route's steps need that the
-- character can't gather (their steps marked "Needs ...": RoutePlan's Mark), not answered yet, in the
-- order the steps need them: { { item, text } }.
function RoutePage.CantGather(line)
	local R, Can = Route(), ns.Can
	local k = R and R.Kept and R.Kept(line)
	local plan = k and k.plan
	local out, seen = {}, {}
	if not (plan and plan.mode == "gather" and Can) then return out end
	for _, st in ipairs(plan.steps or {}) do
		for _, e in ipairs(st.needs and st.needs.items or {}) do
			if not seen[e.item] and Can.BuyInstead(e.item) == nil then
				seen[e.item] = true
				out[#out + 1] = { item = e.item, text = e.text }
			end
		end
	end
	return out
end

-- The alert: "Can't Be Gathered", each material with its reason and Buy Instead / Keep, the page's
-- own buttons (the controller's cursor reaches them like every Doc button; no popup). The answer is
-- saved on the character per item (Can.SetBuyInstead): Buy Instead plans and prices it as bought;
-- Keep leaves its steps marked.
local function CantGatherAsk(d, line)
	local list = RoutePage.CantGather(line)
	if not list[1] then return end
	local Can = ns.Can
	d:Heading(L["Can't Be Gathered"])
	for _, e in ipairs(list) do
		local name, icon = Doc.ItemName(e.item, d)
		d:Row({ left = name, icon = icon, leftInk = "TEXT", sub = e.text, subInk = "WARN" })
		d:Buttons({ { text = L["Buy Instead"], onClick = function() Can.SetBuyInstead(e.item, true) end },
			{ text = L["Keep"], onClick = function() Can.SetBuyInstead(e.item, false) end } }, 4)
	end
end

-- Gather It Yourself's "Still to Make" (owner, 2026-12-18): the parts the route uses that no step makes
-- (their maker gone gray), made from the maker's materials, never bought (RoutePlan's plan.toMake): how
-- many, the recipe, and how to learn it when it isn't known.
local function StillToMake(d, plan)
	if plan.mode ~= "gather" or not (plan.toMake and plan.toMake[1]) then return end
	d:Heading(L["Still to Make"])
	for _, e in ipairs(plan.toMake) do
		local name, icon = Doc.ItemName(e.item, d)
		local sub = L["Make with %s"]:format(Doc.RecipeName(e.spell))
		if e.learn then sub = sub .. " · " .. (LEARN_WORDS[e.learn.how] or L["Buy Pattern"]) end
		d:Row({ icon = icon, left = name, right = tostring(e.count), rightInk = "VALUE", sub = sub, subInk = "OFF",
			tip = Doc.ItemTip(e.item) })
		-- MAKE OR BUY (owner, 2026-12-18): bought it costs less than what making it still buys (RoutePlan's
		-- e.dearer, both at Calc.PlanCost's prices): said, with Buy Instead / Make, the page's own buttons as
		-- CantGatherAsk's (the controller's cursor reaches them like every Doc button), until answered
		-- (Can.PartBuy, per character). Buy Instead: the route buys it (it leaves this list); Make: kept, unsaid.
		local Can = ns.Can
		if e.dearer and Can and Can.PartBuy and Can.PartBuy(e.item) == nil then
			d:Line(L["Buying Costs Less: %s vs %s"]:format(Money(e.buy), Money(e.make)), "small", "WARN", 8)
			d:Buttons({ { text = L["Buy Instead"], onClick = function() Can.SetPartBuy(e.item, true) end },
				{ text = L["Make"], onClick = function() Can.SetPartBuy(e.item, false) end } }, 4)
		end
	end
end

-- USE DISENCHANTS (RoutePlan's plan.dust, Enchanting only): each material disenchanting is expected to
-- cover, how many of it the route counts on, and where from. A profession still being worked out says so.
local function FromDisenchanting(d, plan)
	local dust = plan.dust
	if not dust then return end
	d:Heading(L["From Disenchanting"])
	for _, e in ipairs(dust.items) do
		local name, icon = Doc.ItemName(e.item, d)
		local from, lines = {}, {}
		for line in pairs(e.lines) do lines[#lines + 1] = line end
		table.sort(lines)
		-- (An average under half of one isn't worth naming.)
		for _, line in ipairs(lines) do
			if e.lines[line] >= 0.5 then from[#from + 1] = LineName(line) .. " " .. math.floor(e.lines[line] + 0.5) end
		end
		if e.bags >= 0.5 then from[#from + 1] = L["Bags"] .. " " .. math.floor(e.bags + 0.5) end
		d:Row({ icon = icon, left = name, right = tostring(e.used), rightInk = "VALUE",
			sub = from[1] and L["Expected: %s"]:format(table.concat(from, " · ")) or nil, subInk = "OFF", tip = Doc.ItemTip(e.item) })
	end
	for _, line in ipairs(dust.waiting or {}) do
		d:Row({ left = LineName(line), leftInk = "TEXT", sub = L["Working out the route..."], subInk = "OFF" })
	end
	if dust.items[1] then
		d:Line(L["An estimate, at average yields. Disenchant before buying."], "small", "TEXT")
		d:Line(L["Classic yields: not yet checked on Forever."], "tiny", "OFF")
	elseif not dust.waiting then
		d:Line(L["No planned craft or bag gear gives what this route needs."], "small", "OFF")
	end
end

-- WHERE TO FARM (owner, 2026-12-18: "recommended places to farm the materials in Gather It Yourself mode
-- if the user doesn't have enough"): every material the route has the character gather (RoutePlan's
-- st.all.gather, the bags already taken off; a Still to Make part's materials too), summed over the
-- steps, in the order the steps need them: { { item, count } }. Fish left out (their rows say where).
function RoutePage.FarmList(plan)
	local out, at = {}, {}
	if not (plan and plan.mode == "gather") then return out end
	local X = ns.RouteExtras
	for i, st in ipairs(plan.steps or {}) do
		for item, n in pairs(st.all and st.all.gather or {}) do
			if n > 0 and not (X and X.IsFish and X.IsFish(item)) then
				local e = at[item]
				if not e then
					e = { item = item, count = 0, step = i }
					at[item] = e
					out[#out + 1] = e
				end
				e.count = e.count + n
			end
		end
	end
	-- (pairs gives no order: within a step, by item id, so the list is the same every draw.)
	table.sort(out, function(a, b)
		if a.step ~= b.step then return a.step < b.step end
		return a.item < b.item
	end)
	return out
end

-- The section, after Still to Make, before the totals: a row a material with a zone known (FarmZones):
-- the item, how many still to gather on the right, the best zone (and the next) under it. A click sets
-- a waypoint on the busiest spot of the best zone, a right-click pins it (GatherPage's GP.Press, the
-- Route Needs rows' own). Nothing short, or no zone known for any: no section.
local function WhereToFarm(d, plan)
	local list = RoutePage.FarmList(plan)
	if not list[1] then return end
	local GP = ns.GatherPage
	local headed = false
	for _, e in ipairs(list) do
		local zones = FarmZones(e.item, 2)
		if zones then
			if not headed then
				d:Heading(L["Where to Farm"])
				headed = true
			end
			local name, icon = Doc.ItemName(e.item, d)
			local sub = zones[2] and L["Farm in %s or %s"]:format(zones[1].name, zones[2].name)
				or L["Farm in %s"]:format(zones[1].name)
			local press = GP and GP.Press and GP.Press(zones[1].zone, e.item) or nil
			d:Row({ icon = icon, left = name, right = tostring(e.count), rightInk = "VALUE", sub = sub, subInk = "TEXT",
				tip = function(tip)
					if not pcall(tip.SetItemByID, tip, e.item) then tip:SetText(name) end
					if press then tip:AddLine(L["Click for a waypoint on its busiest spot."], nil, nil, nil, true) end
					if press and GP.PinHint then GP.PinHint(tip) end
				end,
				rightClick = press ~= nil or nil, onClick = press })
		end
	end
end

-- The step a click picked for the detail column: shown there (the details opened), or, without a
-- detail column (the pane), picked in the profession window beside when it's known.
function RoutePage.Pick(line, spell, ctx)
	picked[line] = spell
	local Win = ns.Window
	if Win and Win.Showing and Win.Showing("route") then
		if Win.SetDetails then Win.SetDetails(true) end
		if ctx and ctx.redraw then ctx.redraw() end
	elseif ctx and ctx.pick and Known(spell) then
		ctx.pick(spell)
	end
end

-- The recipe the detail column shows on the Route tab: the one picked, else the current step's.
function RoutePage.DetailSpell(line)
	line = line or S.line
	if picked[line] then return picked[line] end
	local st = Route() and Route().Step(line)
	return st and st.spell or nil
end

-- The detail column on the Route tab (Window.lua's and WindowLayout.lua's DetailPage): the step's
-- recipe, known (its chance, costs and value) or not (where to get it, then its costs).
function RoutePage.Detail(d)
	local spell = RoutePage.DetailSpell(S.line)
	if not spell then
		d:Line(L["Pick a step."], "body", "OFF")
		return
	end
	local Pages = ns.Pages
	if Known(spell) then
		d:Row({ left = Doc.RecipeName(spell), leftInk = "VALUE", tip = Doc.SpellTip(spell) })
		local chance = Pages.Skill(d, spell)
		Pages.Cost(d, spell, chance)
		Pages.Worth(d, spell)
	else
		Pages.MissingDetail(d, spell)
		Pages.Cost(d, spell)
	end
end

-- The step card alone (the pane's top, tours).
function RoutePage.Card(d, line, ctx)
	line = line or S.line
	local plan = PlanOr(d, line)
	if plan then DrawCard(d, plan, ctx, line) end
	return plan
end

-- The Route tab's page.
function RoutePage.Draw(d, ctx, line)
	line = line or S.line
	if ns.Pages and ns.Pages.NoData and ns.Pages.NoData(d) then return end
	local plan = PlanOr(d, line)
	if not plan then return end
	-- (The card's price state and the totals' share one set: a line the card said, the totals don't
	-- say again, and the one Check Prices reads the whole route.)
	local page = { said = {}, check = RouteItems(plan, CurrentStep(plan)) }
	DrawCard(d, plan, ctx, line, page)
	FishingAsk(d, line)
	CantGatherAsk(d, line)
	-- (Above the steps, only with a step to do: without one, the card lists the same recipes.)
	if CurrentStep(plan) then BagRows(d, plan, ctx, line) end
	StepList(d, plan, ctx, line, true)
	StillToMake(d, plan)
	WhereToFarm(d, plan)
	FromDisenchanting(d, plan)
	Totals(d, plan, ctx, line, page.said)
	RoutePage.Switches(d, line)
	SpecRows(d, line, ctx)
	AllProfessions(d, line)
end

-- A quest taken or turned in: the quest gates drawn again (their state), only while one of our
-- windows shows (QuestLogDocumentation.lua on Forever: QUEST_ACCEPTED, QUEST_TURNED_IN).
function RoutePage.QuestEvent()
	if ns.Shown and ns.Shown() and ns.Changed then ns.Changed() return true end
	return false
end
if type(CreateFrame) == "function" then
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "QUEST_ACCEPTED")
	pcall(f.RegisterEvent, f, "QUEST_TURNED_IN")
	f:SetScript("OnEvent", function() RoutePage.QuestEvent() end)
end

-- The tab, after Missing (WindowState.TAB_KEYS has "route"; its words and page come from here).
ns.ExtraTabs = ns.ExtraTabs or {}
ns.ExtraTabs.route = { label = L["Route"], draw = function(d, ctx) RoutePage.Draw(d, ctx) end }
