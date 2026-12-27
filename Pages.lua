-- What the pages say, drawn on a doc (Doc.lua): the recipe's skill-up chance, costs and value; the
-- recipes you don't know yet and where to get them; the crafting queue and Auction House prices. Used by the docked pane and by the window alike: each
-- page is one column on the docs' grid (Doc.lua), so it reads the same at the pane's 300 and the
-- window's 420.
-- ctx (from whoever draws): pick(spell) picks a recipe (nil: nowhere to pick it), redraw() draws
-- the page again, filter (the missing list's search, lower case), detail(entry) (the window with
-- its detail column open: a missing recipe's sources show there, not under its row) with
-- detailSpell (the one shown there now).
local _, ns = ...
if not ns.ok then return end

local Calc, Where, Doc = ns.Calc, ns.Where, ns.Doc
local L, Plural = ns.L, ns.Plural
local S = ns.state
local Color, Hex, DiffColor, Pct = Doc.Color, Doc.Hex, Doc.DiffColor, Doc.Pct
local ItemTip, SpellTip, ItemName, RecipeName = Doc.ItemTip, Doc.SpellTip, Doc.ItemName, Doc.RecipeName

local Pages = {}
ns.Pages = Pages

-- Without Glowey's Recipes: Data (the DaylightRecipes_Data addon: DataLink.lua), the pages that need
-- its tables say so in place of an empty page: true when it said so. (Crafting still works: the
-- recipe list and the recipe's page read the game's own profession API.)
function Pages.NoData(d)
	if ns.HasData() then return false end
	d:Line(L["%s is missing or turned off."]:format(ns.DATA_TITLE), "body", "WARN")
	d:Line(L["Known recipes still craft. To Learn and recipe sources need it: turn it on in the AddOns list, or reinstall Glowey's Recipes."], "small", "TEXT")
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Recipe
-- ---------------------------------------------------------------------------------------------

-- A recipe's colors as they can happen, from the skill it is learned at: { { color (1 orange, 2 yellow,
-- 3 green, 4 gray), from }, ... }. One already past a color when it is learned never has it (Shadoweave
-- Pants: yellow at 190, taught at 200: yellow 200, green 205, gray 220).
function Pages.SkillMarks(spell)
	local t = Calc.Thresholds(spell)
	if not t then return nil end
	local start, out = math.max(1, Where.Required(spell) or t[1]), {}
	for i = 1, 4 do
		local from = i == 1 and start or math.max(t[i], start)
		if i == 4 or t[i + 1] > from then out[#out + 1] = { i, from } end
	end
	return out
end

function Pages.Skill(d, spell)
	local chance, base, state = Calc.Chance(spell, S.skill or 0, S.max)
	-- (Show Skill-Up Chance off: nothing drawn; the chance still goes back to the cost lines.)
	if ns.Get("skillChance") == false then return chance end
	d:Heading(L["Skill-Up"])
	if state == "unknown" then
		d:Line(L["Its skill-up range isn't known."], "small", "OFF")
		return chance
	end
	local bands = Pages.SkillMarks(spell)
	-- (The percent and its bar in the chance's own color: red when it's unlikely, green when sure.)
	local r, g, b = Doc.ChanceColor(chance)
	local row = d:Row({ left = L["Chance of Skill Up"], right = Pct(chance) })
	row.right:SetTextColor(r, g, b)
	d:Bar(chance, r, g, b)
	if bands then
		local marks = {}
		local words = { L["Orange %d"], L["Yellow %d"], L["Green %d"], L["Gray %d"] }
		for _, band in ipairs(bands) do
			local cr, cg, cb = DiffColor(band[1])
			marks[#marks + 1] = Hex(cr, cg, cb) .. words[band[1]]:format(band[2]) .. "|r"
		end
		d:Line(table.concat(marks, "  "), "small", "TEXT")
	end
	local ups = Calc.SkillUps(spell)
	if state == "cap" then
		d:Line(L["Capped at %s: train the next rank for more points."]:format(ns.Gold(S.max)), "small", "WARN")
	elseif chance <= 0 then
		d:Line(L["Gray: it gives no more points."], "small", "OFF")
	else
		if ups > 1 then d:Line(L["Each skill-up craft gives %d points."]:format(ups), "small", "TEXT") end
		local perPoint = 1 / (chance * ups)
		if perPoint > 1.05 then d:Line(L["About %.1f Crafts per Point"]:format(perPoint), "small", "TEXT") end
	end
	local overtime, _, talents = Calc.Talents()
	if overtime > 0 and base and base > 0 and base < 1 then
		d:Line(L["Overtime rank %d: +%d%% included."]:format(talents.overtimeRank, overtime * 100 + 0.5), "small", "OFF")
	end
	return chance
end

-- What you hold of an item, in a few words ("In Bags 12, In Bank 40"), or nil.
local function HaveText(itemID)
	if not ns.Store then return nil end
	local have = ns.Store.Count(itemID)
	local where = {}
	if have.bags > 0 then where[#where + 1] = L["In Bags %d"]:format(have.bags) end
	if have.bank > 0 then where[#where + 1] = L["In Bank %d"]:format(have.bank) end
	if have.mail > 0 then where[#where + 1] = L["In Mail %d"]:format(have.mail) end

	return #where > 0 and table.concat(where, ", ") or nil, have
end
Pages.HaveText = HaveText

-- What your alts hold of an item: "Mira Has 12 (Mail Them)", and "+3 on Alts" for what the rest hold;
-- nil when no alt has any. (The shop strips show it too, after a dot.)
function Pages.AltAlert(have)
	if not have or (have.altTotal or 0) <= 0 or not have.alts[1] then return nil end
	local first = have.alts[1]
	local text = L["%s Has %d (Mail Them)"]:format(first.name, first.count)
	if #have.alts > 1 then
		text = text .. " · " .. L["+%d on Alts"]:format(have.altTotal - first.count)
	end
	return text
end

-- How many of an item this character's lists still have an alt to gather, not arrived yet: Shop.Promised, 0 without it.
function Pages.Promised(itemID)
	local Shop = ns.Shop
	return Shop and Shop.Promised and Shop.Promised(itemID) or 0
end

-- "Waiting on Thrall": the alts whose open lists still owe this character an item, by the lists' order, each once; nil when
-- none does. items: an item, or a set of them ({ [itemID] = true }). n: how many, after it ("Waiting on Thrall 20", as
-- "In Bank 40"). Who and how much: Shop.PromisedBy, so an alt whose whole share lies in the mailbox isn't named.
function Pages.WaitWord(items, n)
	local W, Store, Shop = ns.WorkLists, ns.Store, ns.Shop
	if not (W and W.From and Shop and Shop.PromisedBy) then return nil end
	local alts, names, seen, by = nil, {}, {}, {}
	for _, l in ipairs(W.From()) do
		if not l.closed and not l.newer and not seen[l.to] then
			for _, i in ipairs(l.items or {}) do
				if i.item == items or (type(items) == "table" and items[i.item]) then
					by[i.item] = by[i.item] or Shop.PromisedBy(i.item)
					if by[i.item][l.to] then
						alts = alts or (Store and Store.Alts and Store.Alts()) or {}
						seen[l.to] = true
						names[#names + 1] = alts[l.to] and alts[l.to].name or l.toName
						break
					end
				end
			end
		end
	end
	if not names[1] then return nil end
	local word = L["Waiting on %s"]:format(table.concat(names, ", "))
	return n and L["%s %d"]:format(word, n) or word
end

-- "Stale (3 Days Old)": an Auction House price older than Calc.STALE, a day (age in seconds; whole days
-- passed, never under 1).
function Pages.StaleText(age)
	local days = math.max(1, math.floor((age or 0) / 86400))
	return Plural(days, "Stale (%d Day Old)", "Stale (%d Days Old)"):format(days)
end

-- The material row grammar (routes redesign, DESIGN 2.1: one form on the Route, Queue and Recipe
-- detail): the name and ONE source word on the left, only an amount on the right. The word, first that
-- holds: In Bags (the bags hold enough), Gather (Gather It Yourself on and the character gathers it now:
-- Can.Gather), Vendor Has %d (a vendor's, one visit's stock known: Can.Stock) or Vendor, Auction House,
-- Made by %s (a recipe of a profession had makes it: Calc.Cost's "make"), Needs %s %d (a herb, ore, skin
-- or fish the character can't gather: Can.Reason), else No Price Yet.
-- kind: where its price comes from ("vendor" | "ah" | "make" | nil: Calc.Unit, Calc.Cost); spell: the
-- maker recipe of "make"; old: its only price is over three days old (an Auction House one); bags, need:
-- held in the bags and needed (nil: not said).
-- The Gather rule is Pages.Gatherable's, one for the word and for what the Queue tab prices (Shop.QueueCosts):
-- true | false, then Can.Gather's answer. Never what the character answered Buy Instead for on the route (Can.BuyInstead,
-- Can.PartBuy: saved per character and item, so whichever recipe needs it): he buys it. (DDS-01 ruling, 2026-12-21.)
function Pages.Gatherable(itemID)
	local Can = rawget(ns, "Can")
	local g = Can and Can.Gather and Can.Gather(itemID)
	local yes = g and g.ok and (g.how == "gather" or g.how == "fish") and ns.Get and ns.Get("routeGather") == true
	if yes and ((Can.BuyInstead and Can.BuyInstead(itemID) == true) or (Can.PartBuy and Can.PartBuy(itemID) == true)) then yes = false end
	return yes == true, g
end
function Pages.SourceWord(itemID, kind, spell, old, bags, need)
	if bags and need and need > 0 and bags >= need then return L["In Bags"] end
	local Can = rawget(ns, "Can")
	local gather, g = Pages.Gatherable(itemID)
	if gather then return L["Gather"] end
	if kind == "vendor" then
		local stock, guess
		if Can and Can.Stock then stock, guess = Can.Stock(itemID) end
		-- ("(Max Qty Unknown)": nobody recorded this vendor's stock; the smallest seen elsewhere.)
		if type(stock) == "number" and stock > 0 and guess then return L["Vendor Has %d (Max Qty Unknown)"]:format(stock) end
		if type(stock) == "number" and stock > 0 then return L["Vendor Has %d"]:format(stock) end
		return L["Vendor"]
	end
	if kind == "ah" or old then return L["Auction House"] end
	if kind == "make" then
		local data = spell and ns.Recipes and ns.Recipes[spell]
		local name = data and ns.Tips and ns.Tips.LineName and ns.Tips.LineName(data[1])
		if name then return L["Made by %s"]:format(name) end
	end
	local why = g and Can.Reason and Can.Reason(g)
	return why or L["No Price Yet"]
end

-- What is still to buy, in the owner's words: "Buy From Vendor 46", "Buy On AH 102"; "Buy 15" where neither has a
-- price. kind: "vendor" | "ah" | nil; units: how many (nil: the number stands beside it already).
function Pages.BuyWord(kind, units)
	if not units then
		return kind == "vendor" and L["Buy From Vendor"] or kind == "ah" and L["Buy On AH"] or L["Buy"]
	end
	return (kind == "vendor" and L["Buy From Vendor %d"] or kind == "ah" and L["Buy On AH %d"] or L["Buy %d"]):format(units)
end
-- The same for one material, a list: a phrase for each place with units priced there. With none priced, one for the
-- units missing a price; sold: the Auction House was read and has none for sale (still its place).
function Pages.BuyWords(vendor, ah, missing, sold)
	local out = {}
	if (vendor or 0) > 0 then out[#out + 1] = Pages.BuyWord("vendor", vendor) end
	if (ah or 0) > 0 then out[#out + 1] = Pages.BuyWord("ah", ah) end
	if #out == 0 and (missing or 0) > 0 then out[1] = Pages.BuyWord(sold and "ah" or nil, missing) end
	return out
end
-- The source word beside a buy phrase: nil where the phrase says the place already, so it is said once; what
-- says more ("Vendor Has 5", "Gather", "Needs Herbalism 70") stays.
function Pages.PlaceWord(word)
	if word == L["Vendor"] or word == L["Auction House"] or word == L["No Price Yet"] then return nil end
	return word
end

-- opts.have: each material says what you hold of it (the window's recipe page).
-- opts.handed: the total is Daylight UI's window's to show (the pane docked to it, Pane.lua's
-- ProfitHanded): the materials with their prices and the cost per skill point stay, the Total row
-- and the note on a short total go.
-- A material's second line: where its price comes from, and with `have` what you hold of it and an
-- alt's alert ("In Bank 86 · Vendor, 1s Each · Mira Has 4 (Mail Them)"). sub, its ink. Also the Blizzard
-- Layout's reagent slots' line (WindowLayout.lua).
-- worded: the row's left says the source already (Pages.SourceWord): the line under it says only the
-- price each (never "Auction House" twice), and nothing for no price.
function Pages.MaterialSub(m, have, worded)
	local sub
	local stale
	if m.kind == "ah" then
		sub = (worded and L["Estimate: %s Each"] or L["AH Estimate: %s Each"]):format(Calc.Money(m.unit))
		-- (Seen over a day ago: said, with how long ago, in the warning ink. Calc.Stale.)
		local old, age = Calc.Stale(m.itemID)
		if old == true then
			sub = sub .. " · " .. Pages.StaleText(age)
			stale = true
		end
	elseif m.kind == "vendor" then
		-- (A name saved before the secret guard may not be a plain string: then just "Vendor".)
		local who = m.who
		local isSecret = rawget(_G, "issecretvalue")
		if type(who) ~= "string" or (isSecret and isSecret(who)) or who == "" then who = L["Vendor"] end
		sub = L["%s, %s Each"]:format(who, Calc.Money(m.unit))
	elseif m.kind == "make" and m.unit then
		-- (Made with a recipe this character knows, its own materials costed the same way: Calc.MakeOrBuy. An
		-- Auction House price among them: an estimate.)
		sub = (m.ah and L["%s, Estimate: %s Each"] or L["%s, %s Each"]):format(m.spell and RecipeName(m.spell) or L["Made"], Calc.Money(m.unit))
	elseif m.old then
		-- (Its only price is over three days old: never in an amount, Calc.Grade.)
		sub = L["Price Over 3 Days Old"]
		stale = true
	elseif not worded then
		sub = L["No Price Yet"]
	end
	local subInk = stale and "WARN" or m.unit and "TEXT" or "OFF"
	if have then
		local text, held = HaveText(m.itemID)
		local bags = held and held.bags or 0
		if text then sub = sub and (text .. " · " .. sub) or text end
		local alert = bags < m.count and Pages.AltAlert(held)
		if alert then sub = sub and (sub .. " · " .. alert) or alert end
		-- (Short in your bags, where crafting takes them from: said in the warning ink.)
		if bags < m.count then subInk = "WARN" end
	end
	return sub, subInk
end

function Pages.Cost(d, spell, chance, opts)
	d:Heading(L["Materials per Craft"])
	local cost = Calc.Cost(spell)
	if #cost.rows == 0 then
		d:Line(L["It takes no materials."], "small", "OFF")
		return cost
	end
	local shareMemo = {}   -- (this paint's one Shop.List for every row's EntryShare. DDS-15 P4-3)
	for _, m in ipairs(cost.rows) do
		local name, icon = ItemName(m.itemID, d)
		local sub, subInk = Pages.MaterialSub(m, opts and opts.have, true)
		-- (The source word after the name, DESIGN 2.1; In Bags only where the page says what is held.)
		local held = opts and opts.have and ns.Store and ns.Store.Count(m.itemID) or nil
		local word = Pages.SourceWord(m.itemID, m.kind, m.spell, m.old, held and held.bags, held and m.count)
		-- (New Layout (Preview), opts.want: the bags against what the count in the box takes, on the right,
		-- and Missing n or Enough first under it, with a bar. DDS-09 2c)
		local want = opts and opts.want
		if want and ns.Preview and ns.Preview.On() then
			local need = m.count * want
			local bags = held and held.bags or 0
			local short = need - bags
			local first = short > 0 and L["Missing %d"]:format(short) or L["Enough"]
			-- (Gather for one recipe, director decision 4: on the recipe's queued entry, the one its crafts count
			-- on (Queue.Entry). Marked: "To Gather n" said, and the button to undo it is Buy Instead.)
			-- (The button and its number go by the entry's own share of the buy list (Shop.EntryShare: the queue's
			-- allocation, not the count box), so "To Gather n" is what Gather takes off; none when that share is 0.
			-- DDS-09/10 D7.)
			local Q = ns.Queue
			local entry = Q and Q.SetGather and Q.Entry(spell) or nil
			local share = entry and ns.Shop and ns.Shop.EntryShare and ns.Shop.EntryShare(entry, m.itemID, shareMemo) or 0
			local gathered = entry ~= nil and Q.Gathers(entry, m.itemID)
			if gathered and share > 0 then first = first .. " · " .. L["To Gather %d"]:format(share) end
			d:Row({ icon = icon, left = name .. (m.count > 1 and ("  x" .. m.count) or "") .. " · " .. word,
				right = ("%d/%d"):format(math.min(bags, need), need), rightInk = "VALUE",
				sub = sub and (first .. " · " .. sub) or first, subInk = short > 0 and "WARN" or "GOOD", tip = ItemTip(m.itemID) })
			if d.Bar then d:Bar(math.min(1, bags / math.max(1, need)), Color(short > 0 and "WARN" or "GOOD")) end
			-- (A short material of a queued recipe, or one marked already: Gather / Buy Instead. Each button sets the
			-- answer it shows, so a second press of a stale one changes nothing. Nothing is bought or crafted.)
			if entry and share > 0 then
				local itemID = m.itemID
				local text = gathered and L["Buy Instead"] or L["Gather"]
				local say = gathered and L["Puts what this recipe still needs back on the buy list."]
					or L["Takes what this recipe still needs off the buy list."]
				d:Buttons({ { text = text, pool = "gather:" .. itemID, tip = function(tip)
					tip:SetText(text)
					tip:AddLine(say, 1, 1, 1, true)
				end, onClick = function() Q.SetGather(entry, itemID, not gathered) end } }, 22)
			end
		else
			d:Row({ icon = icon, left = name .. (m.count > 1 and ("  x" .. m.count) or "") .. " · " .. word,
				right = m.total and Calc.Money(m.total) or nil, rightInk = "VALUE",
				sub = sub, subInk = subInk, tip = ItemTip(m.itemID) })
		end
	end
	Pages.CostFoot(d, spell, cost, chance, opts)
	return cost
end

-- What a made material's price rests on: the items of its recipe an Auction House price is used for, added
-- to `out` (the prices' age and Check Prices read them), its own made ones' too, as deep as Calc.Cost
-- looks (MakeOrBuy's 2 levels). count: how many of it are made.
local function MadeItems(spell, count, out, depth)
	if type(spell) ~= "number" or not (Calc.Materials and Calc.MakeOrBuy and Calc.Output) then return end
	local data = ns.Recipes and ns.Recipes[spell]
	local _, each = Calc.Output(spell)
	local crafts = (count or 1) / ((each and each > 0) and each or 1)
	for _, m in ipairs(Calc.Materials(spell)) do
		local n = m[2] * crafts
		local c, _, _, _, how, ah = Calc.MakeOrBuy(m[1], n, depth, data and data[1] or S.line)
		if c and ah then
			if type(how) == "number" then
				if depth > 0 then MadeItems(how, n, out, depth - 1) end
			else
				out[#out + 1] = m[1]
			end
		end
	end
end

-- Under the materials: the total, the note on a short one, the cost per skill point, and the note
-- on vendor prices only. Also under the Blizzard Layout's reagent slots (WindowLayout.lua).
function Pages.CostFoot(d, spell, cost, chance, opts)
	local handed = opts and opts.handed
	-- (One craft's cost; with a material unpriced, no partial sum. An Auction House price in it: Estimate.)
	if not handed then
		if cost.complete == false then
			d:Row({ left = L["Cost per Craft"], leftInk = "LABEL", right = L["No Price Yet"], rightInk = "WARN" })
		else
			d:Row({ left = cost.ah and L["Cost per Craft (Estimate)"] or L["Cost per Craft"], leftInk = "LABEL", right = Calc.Money(cost.total) })
		end
	end
	-- What to do about it, right under the cost, in the warning ink: a material with no price (it
	-- names the first and how many more); a price over three days old (named, never in the cost);
	-- else, with Auction House prices in it, "Estimate" and how old they are (RoutePage.PriceState, the
	-- route's own line: also right after Check Prices), a made material's own materials among them.
	local missing, more = nil, 0
	local old, items = {}, {}
	for _, m in ipairs(cost.rows or {}) do
		if m.kind == "ah" or not m.total then items[#items + 1] = m.itemID end
		if m.kind == "make" and m.ah then MadeItems(m.spell, m.count, items, 1) end
		if m.old then
			old[#old + 1] = m.itemID
		elseif not m.total then
			if missing then more = more + 1 else missing = ItemName(m.itemID, d) end
		end
	end
	if not handed then
		if missing and more > 0 then
			d:Line(L["%s and %d more have no price. Scan the Auction House to price them."]:format(missing, more), "body", "WARN")
		elseif missing then
			d:Line(L["%s has no price. Scan the Auction House to price it."]:format(missing), "body", "WARN")
		end
		if ns.RoutePage and (#old > 0 or (cost.complete and (cost.exact == false or cost.ah) and #items > 0)) then
			-- (Each old price is said on its material's row, "Price Over 3 Days Old": not named
			-- again under them, and left out of the prices' age.)
			ns.RoutePage.PriceState(d, { exact = cost.complete and cost.exact == true, ah = cost.ah, old = old, oldShown = true, items = items,
				redraw = function() if ns.Changed then ns.Changed() end end })
		end
	end
	if cost.complete and chance and chance > 0 then
		-- (Expected points per craft: the chance times the points one gives.)
		local points = chance * Calc.SkillUps(spell)
		if points ~= 1 then d:Row({ left = cost.ah and L["Cost per Skill Point (Estimate)"] or L["Cost per Skill Point"], leftInk = "LABEL", right = Calc.Money(cost.total / points) }) end
	end
	if not Calc.HasAH() then
		d:Line(L["Vendor prices only: scan the Auction House from the Queue tab."], "small", "OFF")
	end
	return cost
end

-- handed: what it sells for on the Auction House and that profit are Daylight UI's window's to
-- show (Pane.lua's ProfitHanded). The vendor's and disenchanting's value stay, and what it
-- disenchants into; with neither, the section isn't drawn at all.
function Pages.Worth(d, spell, handed)
	local worth = Calc.Worth(spell)
	local routes = worth and worth.routes or {}
	if handed and worth then
		routes = {}
		for _, route in ipairs(worth.routes) do
			if route.label ~= "Auction House" then routes[#routes + 1] = route end
		end
		if #routes == 0 and not worth.de then return end
	end
	d:Heading(L["Value per Craft"])
	if not worth then
		d:Line(L["It makes no item to sell."], "small", "OFF")
		return
	end
	local name, icon = ItemName(worth.itemID, d)
	local made = worth.count ~= 1 and ("  x" .. (worth.count % 1 == 0 and worth.count or ("%.1f"):format(worth.count))) or ""
	d:Row({ icon = icon, left = name .. made, tip = ItemTip(worth.itemID) })
	if worth.bound and not handed then d:Line(L["Binds when made: no Auction House."], "small", "OFF") end
	if #worth.routes == 0 then
		-- (A price known, but no number at Price Basis: only an addon with no lowest posting prices it,
		-- Auctioneer's market value, and no history (D3). Said so, never "no price". Known whatever
		-- the basis: under Lowest Posting Calc.AH reads only lowest buyouts, which Auctioneer has none of.)
		local known = not worth.bound and Calc.Known and Calc.Known(worth.itemID)
		if known then
			d:Line(L["No price at the %s."]:format(Calc.BasisWord(Calc.BasisKey())), "small", "OFF")
		else
			d:Line(L["No price is known for it."], "small", "OFF")
		end
	end
	for _, route in ipairs(routes) do
		local sub, ink
		-- (Too few Price Days behind a sale amount at Price Basis: said on the amount's own row, with
		-- or without a verdict under it (owner decision D2: sell-at lines are marked; a verdict
		-- needs every material priced, the amount doesn't). The Auction House's: the product's days;
		-- disenchanting's: the fewest of what it gives, Calc.Disenchant's.)
		local days
		if route.label == "Auction House" then
			days = route.info and (route.info.days or 0) or 0
		elseif route.label == "Disenchant" then
			days = worth.de and worth.de.days or 0
		end
		local note = Calc.DataNote(days)
		if note then sub, ink = note, "WARN" end
		-- (The Auction House's value from a price seen over a day ago: said. Calc.Stale.)
		if route.label == "Auction House" then
			local old, age = Calc.Stale(worth.itemID)
			if old == true then
				sub, ink = sub and (sub .. " · " .. Pages.StaleText(age)) or Pages.StaleText(age), "WARN"
			end
		end
		-- (The label is Calc's English word, text its name in your language. The Auction House's value
		-- is what you get after its cut (5%, or 15% at a neutral house: Calc.Cut): said on its own
		-- line, so it never reads as the price.)
		-- (Disenchanting's value is an average over many disenchants, at the Auction House's prices: said.)
		local left = route.label == "Auction House" and L["AH Estimate, After the %d%% Cut"]:format(Calc.CutPercent())
			or route.label == "Disenchant" and L["Disenchant Estimate, on Average"] or route.text or route.label
		d:Row({ left = left, leftInk = "TEXT", right = Calc.Money(route.value), sub = sub, subInk = ink })
		-- Per craft, this way: only a profit that clears the profit floors is called one (Calc.Verdict:
		-- "Profit per Craft"); under them "Under Profit Floors" with no amount; a loss as a loss, its
		-- amount positive. (No tiny profit drawn anywhere: PLAN-FINAL decision 8.)
		-- (A verdict with too few Price Days behind it says so plainly instead: "Price Days: 1 of 14"
		-- or "No Price History", so Under Profit Floors never reads as a bad market: owner decision D2.)
		-- (Its Price Days note is on the amount's row just above: not said twice.)
		local v = Calc.Verdict and Calc.Verdict(spell, route.label)
		if v then
			local vnote = v.note ~= note and v.note or nil
			-- (An amount with an Auction House price in it, the sale's or a material's: Estimate, in its name.)
			local word = v.word
			if v.amount and v.ah then
				word = v.ink == "GOOD" and L["Profit per Craft (Estimate)"] or L["Loss per Craft (Estimate)"]
			end
			d:Row({ left = word, leftInk = v.ink, right = v.amount and Calc.Money(v.amount) or nil, rightInk = v.ink,
				indent = 8, sub = vnote, subInk = "WARN" })
		end
	end
	local de = worth.de
	if de then
		d:Heading(L["Disenchants Into"])
		for _, m in ipairs(de.mats) do
			local mname, micon = ItemName(m.itemID, d)
			local range = m.lo == m.hi and tostring(m.lo) or (m.lo .. "-" .. m.hi)
			-- (One disenchant on average: the chance times the average count times the price. Too few
			-- Price Days behind that price: said first on its line, D2.)
			local sub = (m.value and L["Estimate per Disenchant · %s at a Time, %s of the Time"]
				or L["Per Disenchant · %s at a Time, %s of the Time"]):format(range, Pct(m.chance))
			local mnote = m.value and Calc.DataNote(m.days or 0) or nil
			d:Row({ icon = micon, left = mname, right = m.value and Calc.Money(m.value) or L["No Price Yet"],
				rightInk = m.value and "VALUE" or "OFF", sub = mnote and (mnote .. " · " .. sub) or sub,
				subInk = mnote and "WARN" or nil, tip = ItemTip(m.itemID) })
		end
		d:Line(L["Classic yields: not yet checked on Forever."], "tiny", "OFF")
	end
end

-- The pane's recipe page: name, then the three parts.
-- handed: Daylight UI's window beside the pane shows the materials total and the Auction House's
-- profit itself (Pane.lua's ProfitHanded): those are left out here.
function Pages.Recipe(d, handed)
	local spell = S.recipe
	if not spell then
		d:Line(L["Pick a recipe."], "body", "OFF")
		return
	end
	d:Line(RecipeName(spell), "head", "VALUE")
	local chance = Pages.Skill(d, spell)
	Pages.Cost(d, spell, chance, handed and { handed = true } or nil)
	Pages.Worth(d, spell, handed)
end

-- ---------------------------------------------------------------------------------------------
-- Missing
-- ---------------------------------------------------------------------------------------------

local PAGE = 60

local function PlaceText(place)
	if not place then return nil end
	if place.mapID then return ("%s (%d, %d)"):format(place.zone, place.x + 0.5, place.y + 0.5) end
	return place.zone
end

-- A standing's word in the game's own reputation colors (FACTION_BAR_COLORS, as on the reputation
-- bars: Hated and Hostile red, Unfriendly orange, Neutral yellow, Friendly to Exalted green), Blizzard's values if the table isn't there.
local REP_COLORS = {
	{ r = 0.8, g = 0.3, b = 0.22 }, { r = 0.8, g = 0.3, b = 0.22 }, { r = 0.75, g = 0.27, b = 0 },
	{ r = 0.9, g = 0.7, b = 0 }, { r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
	{ r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
}
local function Standing(id)
	local word = Where.StandingName(id)
	local set = type(_G.FACTION_BAR_COLORS) == "table" and _G.FACTION_BAR_COLORS or REP_COLORS
	local c = set[id] or REP_COLORS[id]
	if type(c) ~= "table" or type(c.r) ~= "number" then return word end
	return ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), word)
end
Pages.Standing = Standing

-- "Nightclaw Druids: Friendly (Current Rep: Neutral)", for a list's line, the standings in their
-- reputation colors.
function Pages.RepText(rep)
	local need = Standing(rep.standing)
	if rep.mine then
		return L["%s: %s (Current Rep: %s)"]:format(rep.name, need, Standing(rep.mine))
	end
	return L["%s: %s"]:format(rep.name, need)
end

-- The reputation a recipe asks for, on a line of its own: met (good ink), not yet (warning ink),
-- or a faction you haven't met; the standings in their reputation colors.
function Pages.RepLine(d, rep, indent)
	local need = Standing(rep.standing)
	local text, ink
	if not rep.mine then
		text, ink = L["Needs %s %s; not met yet."]:format(rep.name, need), "WARN"
	else
		text = L["Needs %s %s (Current Rep: %s)."]:format(rep.name, need, Standing(rep.mine))
		ink = rep.mine >= rep.standing and "GOOD" or "WARN"
	end
	d:Line(text, "small", ink, indent)
end

-- A recipe's (or blueprint's) source groups: each titled, its places listed (a click on one with a
-- spot on the map sets a waypoint), the reputation it asks for with your standing.
function Pages.SourceGroups(d, groups, indent)
	indent = indent or 0
	for _, g in ipairs(groups) do
		d:Line(g.title, "small", "LABEL", indent)
		if g.kind == "rep" then
			local rep, waiting = Where.Rep(g.item)
			if waiting then d:Wait(g.item) end
			if rep then Pages.RepLine(d, rep, indent + 4) end
		end
		for _, l in ipairs(g.lines) do
			local located = l.place and l.place.mapID
			d:Row({ indent = indent, left = l.name, leftInk = "TEXT", right = l.note or "", rightInk = "VALUE",
				sub = PlaceText(l.place), subInk = located and "ACCENT" or "OFF",
				tip = (located and function(tip)
					tip:SetText(l.name)
					tip:AddLine(PlaceText(l.place), 1, 1, 1)
					tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
				end) or (l.item and ItemTip(l.item)) or nil,
				onClick = located and function() Where.Go(l.name, l.place) end or nil })
		end
		if g.more > 0 then d:Line(L["+%d More"]:format(g.more), "tiny", "OFF", indent + 4) end
	end
end

function Pages.Missing(d, ctx)
	local st = d.state
	st.open = st.open or {}
	if S.linked then
		d:Line(L["Someone else's recipes: To Learn lists only your own."], "small", "OFF")
		return
	end
	if Pages.NoData(d) then return end
	if not S.line then
		d:Line(L["There's no recipe data for this profession."], "small", "OFF")
		return
	end
	local filter = ctx.filter or ""
	local list, ignored = Where.Missing(filter)
	local count = #list
	-- A new profession or search starts at the first page again.
	local now = tostring(S.line) .. ":" .. filter
	if now ~= st.limitFor then st.limit, st.limitFor = PAGE, now end
	-- Sold in This Zone (the "soldHere" option, Where.SoldHere): a switch here, the zone named.
	local here = ns.Get("soldHere") == true
	local zone = here and Where.HereZoneName and Where.HereZoneName() or nil
	local none
	if count == 0 then
		if here then
			none = zone and L["No missing recipe is sold in %s."]:format(zone) or L["No missing recipe is sold in this zone."]
		else
			none = filter ~= "" and L["No missing recipe matches."] or (ignored or 0) == 0 and L["You know every recipe there is."] or nil
		end
	end
	d:Line(none or Plural(count, "%d Recipe Not Known", "%d Recipes Not Known"):format(count), "small", "LABEL")
	-- (Ignore Camping Crafts, Ignore.lua: said, so a recipe not listed is no surprise.)
	if (ignored or 0) > 0 then
		d:Line(Plural(ignored, "%d Camping Craft Ignored", "%d Camping Crafts Ignored"):format(ignored), "small", "OFF")
	end
	d:Gap(2)
	d:Buttons({ { text = L["Sold in This Zone"], active = here, min = 64,
		onClick = function()
			if ns.Set then ns.Set("soldHere", not here) end
			if ctx.redraw then ctx.redraw() end
		end } })
	if here then d:Line(zone and L["Sold by vendors in %s."]:format(zone) or L["Sold by vendors in this zone."], "small", "ACCENT") end
	d:Gap(2)
	-- A recipe picked from elsewhere (Profit's tab) with no detail column: pinned, open, first, whatever
	-- the list's filters hide.
	local pin = not ctx.detail and ctx.pinSpell or nil
	local top = pin and Where.MissingOne(pin)
	if top then
		local rep, waiting
		if top.item and (top.unknown or top.hasRep) then rep, waiting = Where.Rep(top.item) end
		if waiting then d:Wait(top.item) end
		d:Row({ left = top.name, leftInk = top.reachable and "VALUE" or "OFF",
			right = top.required and Doc.SkillAt(top.required, top.level) or "", rightInk = top.reachable and "GOOD" or "OFF",
			marked = true, tip = top.item and ItemTip(top.item) or SpellTip(top.spell),
			onClick = function()
				ctx.pinSpell = nil
				ctx.redraw()
			end })
		Pages.MissingSources(d, top, rep, 12)
		d:Gap(8)
	end
	for i, e in ipairs(list) do
		if i > st.limit then
			local left = count - st.limit
			d:Row({ left = L["Show %d More"]:format(math.min(left, PAGE)), leftInk = "ACCENT",
				right = L["%d Left"]:format(left), rightInk = "OFF",
				onClick = function()
					st.limit = st.limit + PAGE
					ctx.redraw()
				end })
			break
		end
		-- (The pinned recipe is drawn once, at the top: not again in the list.)
		if e.spell ~= pin then
			-- The reputation it asks for (Polestar's data; for a recipe no data knows, its tooltip's).
			local rep, waiting
			if e.item and (e.unknown or e.hasRep) then rep, waiting = Where.Rep(e.item) end
			if waiting then d:Wait(e.item) end
			local sub = e.summary or ""
			if rep and e.unknown then sub = L["Reputation"] end
			if rep then sub = sub .. (sub ~= "" and " · " or "") .. Pages.RepText(rep) end
			-- (A level with no skill: said alone; with one, beside it on the right: Doc.SkillAt.)
			if e.level and not e.required then sub = sub .. (sub ~= "" and " · " or "") .. L["Minimum Level %d"]:format(e.level) end
			d:Row({ left = e.name, leftInk = e.reachable and "VALUE" or "OFF",
				right = e.required and Doc.SkillAt(e.required, e.level) or "", rightInk = e.reachable and "GOOD" or "OFF",
				sub = sub, subInk = "TEXT", marked = ctx.detail ~= nil and ctx.detailSpell == e.spell,
				tip = e.item and ItemTip(e.item) or SpellTip(e.spell),
				onClick = function()
					-- (The window with its detail column open: the sources show there, the list stays whole.)
					if ctx.detail then
						ctx.detail(e)
						return
					end
					st.open[e.spell] = not st.open[e.spell] or nil
					ctx.redraw()
				end })
			if st.open[e.spell] and not ctx.detail then
				Pages.MissingSources(d, e, rep, 12)
				d:Gap(6)
			end
		end
	end
end

-- Where a missing recipe comes from: under its row in the list, or in the window's detail column.
function Pages.MissingSources(d, e, rep, indent)
	if e.unknown and rep then
		Pages.RepLine(d, rep, indent)
		d:Line(L["The data doesn't say where yet: look for that faction's vendor."], "small", "OFF", indent)
	elseif e.unknown then
		d:Line(L["Not in the recipe data yet."], "small", "OFF", indent)
	end
	Pages.SourceGroups(d, e.groups, indent)
end

-- The window's detail column on the Missing tab: the picked missing recipe (by its spell), its
-- skill and where to get it; a route step's too (RoutePage.lua). The entry is looked up again each time, so
-- it follows the data, and past the list's filters: a step's recipe they hide said "Pick a recipe.".
function Pages.MissingDetail(d, spell)
	local e = Where.MissingOne(spell)
	if not e then
		d:Line(L["Pick a recipe."], "body", "OFF")
		return
	end
	local rep, waiting
	if e.item and (e.unknown or e.hasRep) then rep, waiting = Where.Rep(e.item) end
	if waiting then d:Wait(e.item) end
	d:Row({ left = e.name, leftInk = e.reachable and "VALUE" or "OFF",
		right = e.required and Doc.SkillAt(e.required, e.level) or "", rightInk = e.reachable and "GOOD" or "OFF",
		tip = e.item and ItemTip(e.item) or SpellTip(e.spell) })
	if e.level and not e.required then d:Line(L["Minimum Level %d"]:format(e.level), "small", "TEXT") end
	if rep and not e.unknown then Pages.RepLine(d, rep, 0) end
	d:Gap(4)
	Pages.MissingSources(d, e, rep, 0)
end

-- ---------------------------------------------------------------------------------------------
-- Prices
-- ---------------------------------------------------------------------------------------------

function Pages.Prices(d)
	local P = ns.Prices
	if not ns.Get("useAH") then return end
	-- Another addon's prices, picked by the player (PriceSources.lua). When it scans the Auction
	-- House itself, its scan is the one to use: ours isn't offered.
	local X = ns.Sources and ns.Sources.External()
	if X then
		d:Line(L["Auction House prices from %s."]:format(X.name), "tiny", "OFF")
		if X.scans then
			d:Line(L["Scan the Auction House with %s for fresh prices."]:format(ns.Gold(X.name)), "tiny", "OFF")
			return
		end
	end
	if not P or P.Mogul() then return end
	local state, text = "off", nil
	if P.ScanState then state, text = P.ScanState() end
	if P.Daylight and P.Daylight() and state ~= "scanning" then
		local at = P.DaylightAt()
		-- (Over a day old, Calc.STALE: in the warning ink, as our own scan's line below.)
		local old = at and time() - at > Calc.STALE
		if at then d:Line(L["Auction House prices from Daylight UI, read %s."]:format(Doc.Ago(at)), old and "small" or "tiny", old and "WARN" or "OFF") end
		if at and state ~= "ready" then return end
	end
	-- (What the scan row says is Prices.ScanState's: ready, scanning, another addon on the Auction
	-- House (named), the last scan, or nothing of ours here.)
	if state == "scanning" then
		d:Line(text or L["Reading Auction House prices..."], "small", "ACCENT")
	elseif state == "ready" then
		d:Row({ left = text or L["Scan Auction House Prices"], leftInk = "ACCENT",
			sub = P.LastScan() and L["Last Scan %s"]:format(Doc.AgoLabel(P.LastScan())) or L["Prices for Materials, From One Full Scan"],
			subInk = "TEXT", onClick = function() P.Scan() end })
	elseif state == "busy" then
		d:Line(text, "small", "WARN")
	elseif state == "done" and P.LastScan() then
		-- (Prices move: a scan over a day old, Calc.STALE, is said to be, in the warning ink.)
		local old = time() - P.LastScan() > Calc.STALE
		d:Line((old and L["Auction House prices from your scan %s: scan again for today's."]
			or L["Auction House prices from your scan %s."]):format(Doc.Ago(P.LastScan())), old and "small" or "tiny", old and "WARN" or "OFF")
	elseif text then
		d:Line(text, "small", "OFF")
	end
end

-- ---------------------------------------------------------------------------------------------
-- Farming spots (GatherPage.lua's waypoints and map pins)
-- ---------------------------------------------------------------------------------------------

-- The busiest spot of an item's sources in a zone, as a place to pin: the item's name, the place.
local function FarmPlace(zone, itemID)
	local G = ns.Gathering
	local x, y = G.Spot(zone, itemID)
	local name = G.ZoneName(zone)
	if not (x and name) then return nil end
	return ns.ItemNameOf(itemID) or L["Item %d"]:format(itemID), { mapID = zone, x = x * 100, y = y * 100, zone = name }
end

function Pages.FarmWaypoint(zone, itemID)
	local item, place = FarmPlace(zone, itemID)
	if not item then return false end
	return Where.Go(item, place)
end

-- Pin to Minimap on that spot: the game's own pin (Where.Pin), and the page drawn again for its
-- Clear Pin button.
function Pages.FarmPin(zone, itemID)
	local item, place = FarmPlace(zone, itemID)
	if not item then return false end
	local ok = Where.Pin(item, place)
	if ok and ns.Changed then ns.Changed() end
	return ok
end

-- Clear Pin, under a list of places to pin, while the game holds a map pin.
function Pages.PinButtons(d)
	if not (Where.HasPin and Where.HasPin()) then return end
	d:Gap(2)
	d:Buttons({ { text = L["Clear Pin"], onClick = function()
		Where.ClearPin()
		if ns.Changed then ns.Changed() end
	end } })
end

-- ---------------------------------------------------------------------------------------------
-- Materials
-- ---------------------------------------------------------------------------------------------

-- What's in your hands for one material: "12 / 24", whether you have them all, and a line saying
-- where the rest is (the bank, the mail, an alt) or how many to buy.
local NONE_HELD = { bags = 0, bank = 0, mail = 0, mine = 0, alts = {}, altTotal = 0 }
local function Held(itemID) return ns.Store and ns.Store.Count(itemID) or NONE_HELD end
-- What of the units to buy has no price; read: the item's listings are known, so those units aren't for sale. nil: none.
local function MissingWord(missing, buy, read)
	if missing <= 0 then return nil end
	if missing >= buy then return read and L["Sold Out"] or L["No Price Yet"] end
	return (read and L["%d Short, No More for Sale"] or L["%d with No Price Yet"]):format(missing)
end

-- The words under a material: where yours are, how many to buy at each place (Shop.BuyPrice's split, as the Queue tab's;
-- not known: the number alone) and at what age of price; madeBefore:
-- a prep step right before makes the rest (said in place of buying them); gathered: the row's word is
-- Gather, so the rest is needed, not bought, whatever sells it. Returns the words, whether all are held, and
-- whether they say where to buy it (the row's name then doesn't: Pages.PlaceWord); "alt": an alt gathers all that is short.
local function MaterialParts(itemID, need, have, madeBefore, gathered)
	local done = have.mine >= need
	local parts, placed = {}, false
	if have.bags < need and have.bank > 0 then parts[#parts + 1] = L["In Bank %d"]:format(have.bank) end
	if have.bags < need and have.mail > 0 then parts[#parts + 1] = L["In Mail %d"]:format(have.mail) end
	if not done then
		-- (Bought only where a vendor or the Auction House has it: a fish, an ore, a dust is "more".)
		local short = need - have.mine
		-- (An alt gathers some: not to buy or gather here.)
		local waiting = not madeBefore and math.min(short, Pages.Promised(itemID)) or 0
		if waiting > 0 then
			parts[#parts + 1] = Pages.WaitWord(itemID, waiting)
			short = short - waiting
		end
		if madeBefore then
			parts[#parts + 1] = L["Made in the Step Before"]
		elseif short <= 0 then
			placed = "alt"
		else
			-- (The price now on purpose, not Price Basis: whether it can be bought at all now.)
			-- (Its listings read a moment ago count too, none left among them: Buy On AH, Sold Out, as the Queue tab says.
			-- Never read, or too long ago: Calc.Steps is nil.)
			local sold = Calc.Vendor(itemID) or Calc.AH(itemID) or (Calc.Steps and Calc.Steps(itemID))
			local _, kind = Calc.Unit(itemID)
			local atAH, lacking = kind == "ah", nil
			if sold and not gathered then
				local p = ns.Shop and ns.Shop.BuyPrice and ns.Shop.BuyPrice(itemID, short)
				if p then
					local read = p.missing > 0 and Calc.Steps(itemID) ~= nil
					for _, words in ipairs(Pages.BuyWords(p.vendorUnits, p.ahUnits, p.missing, read)) do parts[#parts + 1] = words end
					placed = p.vendorUnits > 0 or p.ahUnits > 0 or read
					atAH, lacking = p.ahUnits > 0, MissingWord(p.missing, short, read)
				else
					parts[#parts + 1] = Pages.BuyWord(nil, short)
				end
			else
				parts[#parts + 1] = L["Need %d More"]:format(short)
			end
			-- (Bought at an Auction House price seen over a day ago: said, with how long ago. Calc.Stale.)
			if atAH then
				local old, age = Calc.Stale(itemID)
				if old == true then parts[#parts + 1] = Pages.StaleText(age) end
			end
			parts[#parts + 1] = lacking
		end
		local alert = Pages.AltAlert(have)
		if alert then parts[#parts + 1] = alert end
	end
	return parts, done, placed
end

-- The Queue tab's words under a material, by its row of Shop.QueueCosts (cost): what is gathered ("Need 96 More"),
-- what is bought, where, and its price ("Buy From Vendor 118 · Total Vendor Price: 59s"; an Auction House price is an
-- estimate, with its age when old), and what has no price. Then whether nothing is left to get, and how many of the
-- need the player holds (more where some bought are on their way to the bags). one: one profession is shown. What its
-- queue can't use of the held ones, the other professions' entries take: said in words, since the held number counts
-- them ("20 / 20" with "20 Kept for Other Professions · Buy From Vendor 20").
-- Last, when all that is left to get is bought at one place: which of the words says so, and that phrase without its
-- number (for a card whose large number is the same one).
local function QueueParts(itemID, need, have, cost, one)
	local parts = {}
	local waiting = cost.waiting or 0
	local left = cost.gather + cost.buy + cost.removed + waiting
	local mine = math.min(have.mine, need)
	local kept = mine - (need - left)
	local buyAt, buyWord
	if have.bags < need and have.bank > 0 then parts[#parts + 1] = L["In Bank %d"]:format(have.bank) end
	if have.bags < need and have.mail > 0 then parts[#parts + 1] = L["In Mail %d"]:format(have.mail) end
	if one and left > 0 and kept > 0 then parts[#parts + 1] = L["%d Kept for Other Professions"]:format(kept) end
	if cost.gather > 0 then parts[#parts + 1] = L["Need %d More"]:format(cost.gather) end
	if cost.buy > 0 then
		-- (Its listings known, Check Prices: the missing ones aren't for sale, said as the Auction House strip does.)
		local read = cost.missing > 0 and Calc.Steps and Calc.Steps(itemID)
		local vendorUnits, ahUnits = cost.vendorUnits or 0, cost.ahUnits or 0
		for _, words in ipairs(Pages.BuyWords(vendorUnits, ahUnits, cost.missing, read)) do parts[#parts + 1] = words end
		if cost.gather == 0 and cost.removed == 0 and waiting == 0 then
			local kind
			if vendorUnits == cost.buy then kind = "vendor"
			elseif ahUnits == cost.buy or (read and cost.missing >= cost.buy) then kind = "ah" end
			if kind or cost.missing >= cost.buy then buyAt, buyWord = #parts, Pages.BuyWord(kind) end
		end
		if cost.vendor then parts[#parts + 1] = L["Total Vendor Price: %s"]:format(Calc.Money(cost.vendor)) end
		if cost.ah then
			parts[#parts + 1] = L["Total AH Estimate: %s"]:format(Calc.Money(cost.ah))
			local old, age = Calc.Stale(itemID)
			if old == true then parts[#parts + 1] = Pages.StaleText(age) end
		end
		parts[#parts + 1] = MissingWord(cost.missing, cost.buy, read)
	end
	if waiting > 0 then parts[#parts + 1] = Pages.WaitWord(itemID, waiting) end
	if cost.removed > 0 then parts[#parts + 1] = L["%d Removed From the List"]:format(cost.removed) end
	local alert = left > 0 and Pages.AltAlert(have)
	if alert then parts[#parts + 1] = alert end
	return parts, left <= 0, math.max(mine, need - left), buyAt, buyWord
end

-- (A material Shop.QueueCosts has no row for: nothing left to get.)
local HELD_COST = { buy = 0, gather = 0, removed = 0, waiting = 0, missing = 0 }

-- What the queue's entries (tag: one profession's; nil: all) take, most first: { { itemID, n }, ... }, and
-- Shop.QueueCosts' answer for them (nil: holdings not known yet).
local function QueueNeeds(tag)
	local Q = ns.Queue
	-- (One profession's: its part of the whole, less what the rest of the queue makes for it.)
	local needs = tag and (Q.NeedsByLine()[tag] or {}) or Q.Needs()
	-- (What is still to buy or gather of each, and its price: Shop.QueueCosts, read once a draw. A
	-- tool the route has you get is on that list and not among the needs: a row too.)
	local costs = ns.Shop and ns.Shop.QueueCosts and ns.Shop.QueueCosts(tag) or nil
	local items, byItem = {}, {}
	for itemID, n in pairs(needs) do
		byItem[itemID] = { itemID = itemID, n = n }
		items[#items + 1] = byItem[itemID]
	end
	for itemID, row in pairs(costs and costs.rows or {}) do
		if byItem[itemID] then
			byItem[itemID].n = math.max(byItem[itemID].n, row.need)
		else
			items[#items + 1] = { itemID = itemID, n = row.need }
		end
	end
	table.sort(items, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.itemID < b.itemID
	end)
	return items, costs
end

-- The Queue tab's materials, read only (the tab draws from it): nil before this character's holdings are known, else
--   { rows = { { itemID, need, held (what the tab's count says), bank (how many are in the bank), gather, buy (units
--     still to gather, to buy), vendor (copper), ah (copper: always an estimate; both nil: no such part), vendorUnits,
--     ahUnits, missing (units of `buy` with no price, or not for sale), removed (units taken off the list), waiting (units
--     an alt's list has promised), word (the source word), place (the word said beside the name; nil: the parts say where to buy it), parts (the words under
--     it, a list), buyAt, buyWord (the part that is the one buy phrase, and it without its number; nil: none, or more
--     than that to get), done (nothing left to get) }, ... } most needed first,
--     costs = Shop.QueueCosts' answer (its cost is an estimate when costs.ah) }
-- tag: one profession's part (its line); nil: the whole queue.
function Pages.QueueMaterials(tag)
	if not ns.Queue then return nil end
	local items, costs = QueueNeeds(tag)
	if not costs then return nil end
	local rows = {}
	for i, it in ipairs(items) do
		local itemID, need, cost = it.itemID, it.n, costs.rows[it.itemID] or HELD_COST
		local have = Held(itemID)
		local parts, done, held, buyAt, buyWord = QueueParts(itemID, need, have, cost, tag ~= nil)
		local _, kind = Calc.Unit(itemID)
		-- (Sold out at the Auction House, no other price: still the place, never "No Price Yet".)
		if not kind and cost.buy > 0 and Calc.Steps and Calc.Steps(itemID) then kind = "ah" end
		local word
		if cost.gather > 0 and cost.buy == 0 then
			word = L["Gather"]
		else
			word = Pages.SourceWord(itemID, kind, nil, kind == "ah" and Calc.Stale(itemID) == true, done and have.bags or nil, need)
		end
		rows[i] = { itemID = itemID, need = need, held = held, bank = have.bank or 0, gather = cost.gather, buy = cost.buy,
			vendor = cost.vendor, ah = cost.ah, vendorUnits = cost.vendorUnits or 0, ahUnits = cost.ahUnits or 0,
			missing = cost.missing, removed = cost.removed, waiting = cost.waiting or 0, word = word, parts = parts, done = done,
			buyAt = buyAt, buyWord = buyWord }
		-- (All an alt's to gather: no place of its own, its words say who.)
		if cost.buy > 0 then
			rows[i].place = Pages.PlaceWord(word)
		elseif rows[i].waiting == 0 or cost.gather + cost.removed > 0 then
			rows[i].place = word
		end
	end
	return { rows = rows, costs = costs }
end

-- One of its rows, drawn.
local function QueueMaterialRow(d, r)
	local name, icon = ItemName(r.itemID, d)
	d:Row({ icon = icon, indent = 0, left = r.place and (name .. " · " .. r.place) or name, right = ("%d / %d"):format(r.held, r.need),
		rightInk = r.done and "GOOD" or "WARN", sub = #r.parts > 0 and table.concat(r.parts, " · ") or nil,
		subInk = r.done and "TEXT" or "WARN", tip = ItemTip(r.itemID) })
end

-- (word: the source word after the name, DESIGN 2.1's grammar (Pages.SourceWord); Camp.lua's rows
-- pass none. No price is said: the Queue tab's rows, with theirs, are Pages.QueueMaterials'.)
local function MaterialRow(d, itemID, need, indent, word)
	local name, icon = ItemName(itemID, d)
	local have = Held(itemID)
	if word == true then
		local _, kind = Calc.Unit(itemID)
		local old = kind == "ah" and Calc.Stale(itemID) == true
		word = Pages.SourceWord(itemID, kind, nil, old, have.bags, need)
	end
	local parts, done, placed = MaterialParts(itemID, need, have, nil, word == L["Gather"])
	if word and placed then word = placed ~= "alt" and Pages.PlaceWord(word) or nil end
	if word then name = name .. " · " .. word end
	d:Row({ icon = icon, indent = indent, left = name, right = ("%d / %d"):format(math.min(have.mine, need), need),
		rightInk = done and "GOOD" or "WARN", sub = #parts > 0 and table.concat(parts, " · ") or nil,
		subInk = done and "TEXT" or "WARN", tip = ItemTip(itemID) })
end
Pages.MaterialRow = MaterialRow

-- ---------------------------------------------------------------------------------------------
-- Queue
-- ---------------------------------------------------------------------------------------------

-- (e: the entry, not its place: a craft that ends while the menu is open moves the places.)
local function QueueMenu(row, e, line)
	local Q = ns.Queue
	local keys = { "up", "down", "remove" }
	local words = { up = L["Move Up"], down = L["Move Down"], remove = L["Remove"] }
	ns.API.Menu(row, keys, words, nil, function(key)
		if not Q.Place(e) then return end
		if key == "up" then Q.Move(e, -1, line) elseif key == "down" then Q.Move(e, 1, line) else Q.Remove(e) end
	end, 140, { atCursor = true })
end

local function QueueLine(line) return ns.Tips and ns.Tips.LineName(line) or L["Profession"] end

-- Whose entries the Queue tab shows: the open profession's to start with, another one's, or all of
-- them, each with how many it has (what isn't on show is never out of sight).
local function QueuePicker(d, ctx, view)
	local Q = ns.Queue
	local lines, count = Q.Lines()
	local keys, values = {}, {}
	local function Put(line)
		local key = line and tostring(line)
		if not key or values[key] then return end
		keys[#keys + 1] = key
		values[key] = ("%s (%d)"):format(QueueLine(line), count[line] or 0)
	end
	Put(not S.linked and S.line or nil)
	Put(view)
	for _, line in ipairs(lines) do Put(line) end
	keys[#keys + 1] = "all"
	values.all = ("%s (%d)"):format(L["All Professions"], #Q.Of(nil))
	d:Pickers({ { label = L["Profession"], keys = keys, values = values, current = view and tostring(view) or "all",
		onPick = function(key)
			Q.SetView(tonumber(key) or "all")
			if ctx.redraw then ctx.redraw() end
		end } })
	-- What is queued and not on show, by profession; the shopping lists go by the whole queue.
	local hidden = {}
	for _, line in ipairs(view and lines or {}) do
		if line ~= view then hidden[#hidden + 1] = ("%s (%d)"):format(QueueLine(line), count[line]) end
	end
	if #hidden > 0 then
		d:Line(L["Also Queued: %s"]:format(table.concat(hidden, " · ")), "small", "LABEL")
		d:Line(L["Vendor and Auction House lists cover every profession."], "small", "OFF")
	end
end

-- Entries of professions the character no longer has (Queue.Unlearned; owner answer 3, 2026-12-16):
-- apart, grayed, with their own Clear. No buy list asks for their materials; relearning the profession
-- brings them back to its queue.
local function UnlearnedRows(d, gone)
	if not gone[1] then return end
	local Q = ns.Queue
	d:Gap(6)
	d:Heading(L["Unlearned Professions"])
	d:Buttons({ { text = L["Clear"], onClick = function() Q.ClearUnlearned() end } })
	for _, it in ipairs(gone) do
		local e = it[1]
		d:Row({ left = ("%s (%s)"):format(RecipeName(e.spell), QueueLine(Q.LineOf(e))), leftInk = "OFF",
			right = tostring(e.count), rightInk = "OFF", tip = function(tip) tip:SetSpellByID(e.spell) end })
	end
end
Pages.UnlearnedRows = UnlearnedRows

-- What an unlearned recipe asks first, in the Route tab's words (RoutePage's LEARN_WORDS, by RouteData's source as
-- RoutePlan's LearnOf reads it; a pattern held already is learned from, not bought): the reason Craft Next is off, here,
-- on the rolled-up bar (WindowList.lua) and the queue's strip (Shop.lua). nil: learned, the game doesn't say (as
-- Craft.Count asks it), or the data has no way to learn it: short of materials, as for any recipe.
local LEARN_WORDS = { trainer = L["Learn at Trainer"], vendor = L["Buy Pattern"], reputation = L["Buy Pattern"],
	quest = L["Quest"], pattern = L["Learn Pattern"] }
function Pages.LearnWord(spell)
	local Craft, RD = ns.Craft, ns.RouteData
	local info = Craft and Craft.TS and Craft.TS("GetRecipeInfo", spell)
	if type(info) ~= "table" then return nil end
	local secret = rawget(_G, "issecretvalue")
	if (secret and secret(info.learned)) or info.learned ~= false then return nil end
	local data = ns.Recipes and ns.Recipes[spell]
	local guide = data and RD and RD.Build and RD.Build(data[1])
	local r = guide and guide.recipes[spell]
	local word = r and LEARN_WORDS[r.src]
	if word and r.pattern and (Held(r.pattern).mine or 0) > 0 then return L["Learn Pattern"] end
	return word
end

function Pages.Queue(d, ctx)
	local Q, Craft = ns.Queue, ns.Craft
	local gone = Q.Unlearned and Q.Unlearned() or {}
	if Q.Count() - #gone <= 0 then
		d:Line(L["Nothing queued."], "body", "OFF")
		if not gone[1] then d:Line(L["Queue a recipe from the Recipes tab."], "small", "OFF") end
		UnlearnedRows(d, gone)
		d:Gap(6)
		Pages.Prices(d)
		return
	end
	local view = Q.View()             -- (nil: every profession's)
	local list = Q.Of(view)
	QueuePicker(d, ctx, view)
	local here, at = Q.NextHere()
	if view and view ~= S.line then here, at = nil, nil end
	local buttons = {}
	if here and ctx.make then
		local can = Craft.Count(here.spell)
		buttons[#buttons + 1] = { text = can > 0 and L["Craft Next: %s x %d"]:format(RecipeName(here.spell), Craft.Will(here.spell, here.count, nil, here)) or L["Craft Next"],
			off = can < 1 or Craft.Making() ~= nil, onClick = function()
				-- (Its count now, not the one drawn: one may have been made or trimmed since.)
				if Q.Place(here) then Craft.Make(here.spell, here.count, nil, here) end
			end }
	end
	-- (Another profession's: it's opened from here, its spell under the click as on the Route tab's
	-- All Professions rows: Window.OpenAttrs.)
	local Win = ns.Window
	if view and #list > 0 and (S.linked or view ~= S.line) and ctx.make and Win and Win.OpenProfession then
		buttons[#buttons + 1] = { text = L["Open %s"]:format(QueueLine(view)),
			secure = Win.OpenAttrs and function() return Win.OpenAttrs(view) end or nil,
			onClick = function() Win.OpenProfession(view) end }
	end
	-- (What Clear takes is what is listed, and its words say whose.)
	if #list > 0 then
		buttons[#buttons + 1] = { text = view and L["Clear %s"]:format(QueueLine(view)) or L["Clear All"],
			onClick = function() Q.Clear(view) end }
	end
	if #buttons > 0 then d:Buttons(buttons) end
	if here and ctx.make and Craft.Count(here.spell) < 1 then
		-- (Still to learn: said so, whatever the bags hold.)
		local learn = Pages.LearnWord(here.spell)
		d:Line(learn and ("%s · %s"):format(RecipeName(here.spell), learn) or L["Short of materials for the next one: see below."], "small", "WARN")
	end
	if #list == 0 then
		d:Line(L["Nothing queued for %s."]:format(QueueLine(view)), "body", "OFF")
		UnlearnedRows(d, gone)
		d:Gap(6)
		Pages.Prices(d)
		return
	end
	-- (Pop Out List at the right end of the heading's line: Modules/PinnedList.lua. It adds no height.)
	if ns.PinnedList then ns.PinnedList.Button(d, d.y + 6) end
	d:Heading(L["Queued"])
	for _, it in ipairs(list) do
		local e, i = it[1], it[2]
		local line = Q.LineOf(e)
		local mine = line == S.line and not S.linked
		local can = mine and Craft.Count(e.spell) or nil
		-- (Each row's profession only where several are listed.)
		local sub = not view and QueueLine(line) or nil
		if can then sub = (sub and sub .. " · " or "") .. (can < 1 and Pages.LearnWord(e.spell) or L["Can Make %d"]:format(can)) end
		-- (A step's Make n More crafts say so: "Bronze Tube · Make 10 More".)
		local more = type(e.route) == "table" and e.route.more
		local left = more and ("%s · %s"):format(RecipeName(e.spell), L["Make %d More"]:format(e.count))
			or ("%s x %d"):format(RecipeName(e.spell), e.count)
		d:Row({ left = left, leftInk = mine and "VALUE" or "TEXT",
			marked = i == at, sub = sub, subInk = "OFF", rightClick = true,
			tip = function(tip)
				tip:SetSpellByID(e.spell)
				tip:AddLine(" ")
				tip:AddLine(L["Click: See It · Right-click: Move or Remove"], Color("LABEL"))
			end,
			onClick = function(button, row)
				if button == "RightButton" then
					QueueMenu(row, e, view)
				elseif mine and ctx.pick then
					ctx.pick(e.spell, e)
				end
			end })
	end
	-- (Read once a draw. Before the holdings are known: what the queue takes, without prices.)
	local mats = Pages.QueueMaterials(view)
	local costs = mats and mats.costs
	local rows = mats and mats.rows or (QueueNeeds(view))
	if #rows > 0 then
		d:Heading(view and L["Materials for %s"]:format(QueueLine(view)) or L["Materials for the Queue"])
		for _, r in ipairs(rows) do
			if mats then QueueMaterialRow(d, r) else MaterialRow(d, r.itemID, r.n, 0, true) end
		end
		-- (The sum of the prices above: nothing left to buy, no row. An Auction House price in it: an estimate.)
		if costs and costs.buying then
			local whole = costs.ah and L["Total Purchase Estimate"] or L["Total Purchase Cost"]
			local known = costs.ah and L["Known Purchase Estimate"] or L["Known Purchase Cost"]
			if costs.cost <= 0 and costs.missing then
				d:Row({ left = whole, leftInk = "LABEL", right = L["No Price Yet"], rightInk = "WARN" })
			else
				d:Row({ left = costs.missing and known or whole, leftInk = "LABEL", right = Calc.Money(costs.cost), rightInk = "VALUE" })
			end
		end
	end
	UnlearnedRows(d, gone)
	-- (Where the queue's prices come from, and Glowey's Recipes' own Auction House scan.)
	d:Gap(6)
	Pages.Prices(d)
end
