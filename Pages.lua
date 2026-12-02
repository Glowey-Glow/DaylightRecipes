-- What the pages say, drawn on a doc (Doc.lua): the recipe's skill-up chance, costs and value; the
-- Leveling Guide (its route, step by step, and Auction House prices); the materials the route needs; the recipes
-- you don't know yet and where to get them. Used by the docked pane and by the window alike: each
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

-- A prep step's title: "Craft 22 of 26 Bolt of Woolen Cloth for Step 2" (what it makes of all the
-- step it's for needs); number nil: "for the Next Step" (a list with no step numbers). One made in
-- another of your professions (s.line: Mining's Smelt Copper for a blacksmith) names what it makes
-- and where: "Make 36 of 36 Copper Bar in Mining for Step 2".
local function PrepTitle(s, number)
	local made, of = math.min(s.count * (s.each or 1), s.of or s.count), s.of or s.count
	if s.line then
		local item = ItemName(s.item)
		local where = ns.Tips and ns.Tips.LineName and ns.Tips.LineName(s.line) or L["Profession"]
		if not number then return L["Make %d of %d %s in %s for the Next Step"]:format(made, of, item, where) end
		return L["Make %d of %d %s in %s for Step %d"]:format(made, of, item, where, number)
	end
	if not number then return L["Craft %d of %d %s for the Next Step"]:format(made, of, RecipeName(s.spell)) end
	return L["Craft %d of %d %s for Step %d"]:format(made, of, RecipeName(s.spell), number)
end

-- What a step's crafts come to with bad luck (Plan's Trim: s.most, 19 times in 20), when that is
-- more than it asks: "up to about 56 if unlucky", else nil.
function Pages.LuckText(s)
	if type(s.most) ~= "number" or not s.count or s.most <= s.count then return nil end
	return L["up to about %d if unlucky"]:format(s.most)
end

-- Without Glowey's Recipes: Data (the DaylightRecipes_Data addon: DataLink.lua), the pages that need
-- its tables say so in place of an empty page: true when it said so. (Crafting still works: the
-- recipe list and the recipe's page read the game's own profession API.)
function Pages.NoData(d)
	if ns.HasData() then return false end
	d:Line(L["%s is missing or turned off."]:format(ns.DATA_TITLE), "body", "WARN")
	d:Line(L["The recipes you know still craft. The Missing tab, the Leveling Guide and where recipes come from need it: turn it on in the AddOns list, or install Glowey's Recipes again."], "small", "TEXT")
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Recipe
-- ---------------------------------------------------------------------------------------------

function Pages.Skill(d, spell)
	d:Heading(L["Skill-up"])
	local chance, base, state = Calc.Chance(spell, S.skill or 0, S.max)
	if state == "unknown" then
		d:Line(L["Its skill-up range isn't known."], "small", "OFF")
		return chance
	end
	local t = Calc.Thresholds(spell)
	-- (The percent and its bar in the chance's own color: red when it's unlikely, green when sure.)
	local r, g, b = Doc.ChanceColor(chance)
	local row = d:Row({ left = L["Chance of Skill Up"], right = Pct(chance) })
	row.right:SetTextColor(r, g, b)
	d:Bar(chance, r, g, b)
	if t then
		local marks = {}
		local words = { L["orange %d"], L["yellow %d"], L["green %d"], L["gray %d"] }
		for i = 1, 4 do
			local cr, cg, cb = DiffColor(i)
			marks[#marks + 1] = Hex(cr, cg, cb) .. words[i]:format(t[i]) .. "|r"
		end
		d:Line(table.concat(marks, "  "), "small", "TEXT")
	end
	local ups = Calc.SkillUps(spell)
	if state == "cap" then
		d:Line(L["You're at your cap (%d): train the next rank for more points."]:format(S.max), "small", "WARN")
	elseif chance <= 0 then
		d:Line(L["Gray: it gives no more points."], "small", "OFF")
	else
		if ups > 1 then d:Line(L["Each craft that skills up gives %d points."]:format(ups), "small", "TEXT") end
		local perPoint = 1 / (chance * ups)
		if perPoint > 1.05 then d:Line(L["About %.1f crafts a point."]:format(perPoint), "small", "TEXT") end
	end
	local overtime, _, talents = Calc.Talents()
	if overtime > 0 and base and base > 0 and base < 1 then
		d:Line(L["Overtime rank %d: +%d%% included."]:format(talents.overtimeRank, overtime * 100 + 0.5), "small", "OFF")
	end
	return chance
end

-- What you hold of an item, in a few words ("12 in bags, 40 in the bank"), or nil.
local function HaveText(itemID)
	if not ns.Store then return nil end
	local have = ns.Store.Count(itemID)
	local where = {}
	if have.bags > 0 then where[#where + 1] = L["%d in bags"]:format(have.bags) end
	if have.bank > 0 then where[#where + 1] = L["%d in the bank"]:format(have.bank) end
	if have.mail > 0 then where[#where + 1] = L["%d in the mail"]:format(have.mail) end

	return #where > 0 and table.concat(where, ", ") or nil, have
end
Pages.HaveText = HaveText

-- What your alts hold of an item, when Use Your Alts' Materials isn't counting it: "Mira has 12
-- (mail them)", and "+3 on your other characters" for what the rest hold; nil when no alt has any.
-- Words in a line, so sentence case (the shop strips show it too, after a dot).
function Pages.AltAlert(have)
	if not have or (have.altTotal or 0) <= 0 or not have.alts[1] then return nil end
	local first = have.alts[1]
	local text = L["%s has %d (mail them)"]:format(first.name, first.count)
	if #have.alts > 1 then
		text = text .. " · " .. L["+%d on your other characters"]:format(have.altTotal - first.count)
	end
	return text
end

-- What an alt mails you for the route (Use Your Alts' Materials: Plan's mail rows, { name, n, at }):
-- "mail 4 from Barnacle", and how old what is known of their bags is when that is over a day
-- (Calc.STALE): "mail 4 from Barnacle (as of 3 days ago)".
function Pages.MailText(e)
	if type(e.at) == "number" and time() - e.at > Calc.STALE then
		return L["mail %d from %s (as of %s)"]:format(e.n, e.name, Doc.Ago(e.at))
	end
	return L["mail %d from %s"]:format(e.n, e.name)
end

-- "Stale, seen 3 days ago": an Auction House price older than Calc.STALE (age in seconds).
function Pages.StaleText(age)
	return L["Stale, seen %s"]:format(Doc.Ago(time() - (age or 0)))
end

-- opts.have: each material says what you hold of it (the window's recipe page).
-- opts.handed: the total is Daylight UI's window's to show (the pane docked to it, Pane.lua's
-- ProfitHanded): the materials with their prices and the cost per skill point stay, the Total row
-- and the note on a short total go.
-- A material's second line: where its price comes from, and with `have` what you hold of it and an
-- alt's alert ("86 in the bank · Vendor, 1s each · [Mira Has 4]"). sub, its ink. Also the Blizzard
-- Layout's reagent slots' line (WindowLayout.lua).
function Pages.MaterialSub(m, have)
	local sub
	local stale
	if m.kind == "ah" then
		sub = L["Auction House, %s each"]:format(Calc.Money(m.unit))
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
		sub = L["%s, %s each"]:format(who, Calc.Money(m.unit))
	else
		sub = L["No price yet"]
	end
	local subInk = stale and "WARN" or m.unit and "TEXT" or "OFF"
	if have then
		local text, held = HaveText(m.itemID)
		local bags = held and held.bags or 0
		if text then sub = text .. " · " .. sub end
		local alert = bags < m.count and Pages.AltAlert(held)
		if alert then sub = sub .. " · " .. alert end
		-- (Short in your bags, where crafting takes them from: said in the warning ink.)
		if bags < m.count then subInk = "WARN" end
	end
	return sub, subInk
end

function Pages.Cost(d, spell, chance, opts)
	d:Heading(L["Materials"])
	local cost = Calc.Cost(spell)
	if #cost.rows == 0 then
		d:Line(L["It takes no materials."], "small", "OFF")
		return cost
	end
	for _, m in ipairs(cost.rows) do
		local name, icon = ItemName(m.itemID, d)
		local sub, subInk = Pages.MaterialSub(m, opts and opts.have)
		d:Row({ icon = icon, left = name .. (m.count > 1 and ("  x" .. m.count) or ""),
			right = m.total and Calc.Money(m.total) or nil, rightInk = "VALUE",
			sub = sub, subInk = subInk, tip = ItemTip(m.itemID) })
	end
	Pages.CostFoot(d, spell, cost, chance, opts)
	return cost
end

-- Under the materials: the total, the note on a short one, the cost per skill point, and the note
-- on vendor prices only. Also under the Blizzard Layout's reagent slots (WindowLayout.lua).
function Pages.CostFoot(d, spell, cost, chance, opts)
	local handed = opts and opts.handed
	-- (One craft's cost, the Leveling Guide's label; with a material unpriced, no partial sum.)
	if not handed then
		if cost.complete == false then
			d:Row({ left = L["Cost per Craft"], leftInk = "LABEL", right = L["No price yet"], rightInk = "WARN" })
		else
			d:Row({ left = L["Cost per Craft"], leftInk = "LABEL", right = Calc.Money(cost.total) })
		end
	end
	-- What to do about it, right under the cost, in the warning ink: a material with no price (it
	-- names the first and how many more), else a price seen over a day ago (Calc.Stale).
	local stale, missing, more = false, nil, 0
	for _, m in ipairs(cost.rows or {}) do
		if m.kind == "ah" and Calc.Stale(m.itemID) == true then stale = true end
		if not m.total then
			if missing then more = more + 1 else missing = ItemName(m.itemID, d) end
		end
	end
	if not handed then
		if missing and more > 0 then
			d:Line(L["%s and %d more have no price yet. Scan the Auction House to price them."]:format(missing, more), "body", "WARN")
		elseif missing then
			d:Line(L["%s has no price yet. Scan the Auction House to price it."]:format(missing), "body", "WARN")
		elseif stale then
			d:Line(L["Some prices here were seen over a day ago. Scan the Auction House to update them."], "body", "WARN")
		end
	end
	if cost.complete and chance and chance > 0 then
		-- (Expected points per craft: the chance times the points one gives.)
		local points = chance * Calc.SkillUps(spell)
		if points ~= 1 then d:Row({ left = L["Cost per Skill Point"], leftInk = "LABEL", right = Calc.Money(cost.total / points) }) end
	end
	if not Calc.HasAH() then
		d:Line(L["Vendor prices only: scan the Auction House from the Leveling Guide for its prices."], "small", "OFF")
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
	if worth.bound and not handed then d:Line(L["It binds when made: no Auction House."], "small", "OFF") end
	if #worth.routes == 0 then
		d:Line(L["No price is known for it."], "small", "OFF")
	end
	for _, route in ipairs(routes) do
		local sub, ink
		if route.profit then
			-- (Per craft: what one craft's materials cost against what it sells for.)
			if route.profit >= 0 then
				sub, ink = L["%s profit per craft"]:format(Calc.Money(route.profit)), "GOOD"
			else
				sub, ink = L["%s loss per craft"]:format(Calc.Money(-route.profit)), "BAD"
			end
		end
		-- (The Auction House's value from a price seen over a day ago: said. Calc.Stale.)
		if route.label == "Auction House" then
			local old, age = Calc.Stale(worth.itemID)
			if old == true then
				sub = (sub and (sub .. " · ") or "") .. Pages.StaleText(age)
				ink = "WARN"
			end
		end
		-- (The label is Calc's English word, text its name in your language. The Auction House's value
		-- is what you get after its 5% cut: said on its own line, so it never reads as the price.)
		-- (Disenchanting's value is an average over many disenchants: said.)
		local left = route.label == "Auction House" and L["Auction House, After the 5% Cut"]
			or route.label == "Disenchant" and L["Disenchant, on Average"] or route.text or route.label
		d:Row({ left = left, leftInk = "TEXT", right = Calc.Money(route.value), sub = sub, subInk = ink })
	end
	local de = worth.de
	if de then
		d:Heading(L["Disenchants Into"])
		for _, m in ipairs(de.mats) do
			local mname, micon = ItemName(m.itemID, d)
			local range = m.lo == m.hi and tostring(m.lo) or (m.lo .. "-" .. m.hi)
			-- (One disenchant on average: the chance times the average count times the price.)
			d:Row({ icon = micon, left = mname, right = m.value and L["about %s"]:format(Calc.Money(m.value)) or L["No price yet"],
				rightInk = m.value and "VALUE" or "OFF",
				sub = L["Per disenchant · %s at a time, %s of the time"]:format(range, Pct(m.chance)), tip = ItemTip(m.itemID) })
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
		text, ink = L["Needs %s with %s; you haven't met them yet."]:format(need, rep.name), "WARN"
	else
		text = L["Needs %s with %s (Current Rep: %s)."]:format(need, rep.name, Standing(rep.mine))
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
		if g.more > 0 then d:Line(L["and %d more"]:format(g.more), "tiny", "OFF", indent + 4) end
	end
end

function Pages.Missing(d, ctx)
	local st = d.state
	st.open = st.open or {}
	if S.linked then
		d:Line(L["These are someone else's recipes. Missing recipes are listed for your own."], "small", "OFF")
		return
	end
	if Pages.NoData(d) then return end
	if not S.line then
		d:Line(L["There's no recipe data for this profession."], "small", "OFF")
		return
	end
	local filter = ctx.filter or ""
	local list = Where.Missing(filter)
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
			none = filter ~= "" and L["No missing recipe matches."] or L["You know every recipe there is."]
		end
	end
	d:Line(none or Plural(count, "%d recipe you don't know", "%d recipes you don't know"):format(count), "small", "LABEL")
	d:Gap(2)
	d:Buttons({ { text = L["Sold in This Zone"], active = here, min = 64,
		onClick = function()
			if ns.Set then ns.Set("soldHere", not here) end
			if ctx.redraw then ctx.redraw() end
		end } })
	if here then d:Line(zone and L["Sold by vendors in %s."]:format(zone) or L["Sold by vendors in the zone you're in."], "small", "ACCENT") end
	d:Gap(2)
	for i, e in ipairs(list) do
		if i > st.limit then
			local left = count - st.limit
			d:Row({ left = L["Show %d More"]:format(math.min(left, PAGE)), leftInk = "ACCENT",
				right = L["%d left"]:format(left), rightInk = "OFF",
				onClick = function()
					st.limit = st.limit + PAGE
					ctx.redraw()
				end })
			break
		end
		-- The reputation it asks for (Polestar's data; for a recipe no data knows, its tooltip's).
		local rep, waiting
		if e.item and (e.unknown or e.hasRep) then rep, waiting = Where.Rep(e.item) end
		if waiting then d:Wait(e.item) end
		local sub = e.summary or ""
		if rep and e.unknown then sub = L["Reputation"] end
		if rep then sub = sub .. (sub ~= "" and " · " or "") .. Pages.RepText(rep) end
		if e.level then sub = sub .. (sub ~= "" and " · " or "") .. L["Level %d"]:format(e.level) end
		d:Row({ left = e.name, leftInk = e.reachable and "VALUE" or "OFF",
			right = e.required and L["Skill %d"]:format(e.required) or "", rightInk = e.reachable and "GOOD" or "OFF",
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

-- Where a missing recipe comes from: under its row in the list, or in the window's detail column.
function Pages.MissingSources(d, e, rep, indent)
	if e.unknown and rep then
		Pages.RepLine(d, rep, indent)
		d:Line(L["The recipe data doesn't say where yet: look for that faction's vendor."], "small", "OFF", indent)
	elseif e.unknown then
		d:Line(L["Where to get this isn't in the recipe data yet."], "small", "OFF", indent)
	end
	Pages.SourceGroups(d, e.groups, indent)
end

-- The window's detail column on the Missing tab: the picked missing recipe (by its spell), its
-- skill and where to get it. The entry is looked up again each time, so it follows the data.
function Pages.MissingDetail(d, spell)
	local e
	if spell and S.line and not S.linked then
		for _, m in ipairs(Where.Missing("")) do
			if m.spell == spell then e = m break end
		end
	end
	if not e then
		d:Line(L["Pick a recipe."], "body", "OFF")
		return
	end
	local rep, waiting
	if e.item and (e.unknown or e.hasRep) then rep, waiting = Where.Rep(e.item) end
	if waiting then d:Wait(e.item) end
	d:Row({ left = e.name, leftInk = e.reachable and "VALUE" or "OFF",
		right = e.required and L["Skill %d"]:format(e.required) or "", rightInk = e.reachable and "GOOD" or "OFF",
		tip = e.item and ItemTip(e.item) or SpellTip(e.spell) })
	if e.level then d:Line(L["Level %d"]:format(e.level), "small", "TEXT") end
	if rep and not e.unknown then Pages.RepLine(d, rep, 0) end
	d:Gap(4)
	Pages.MissingSources(d, e, rep, 0)
end

-- ---------------------------------------------------------------------------------------------
-- Plan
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
			d:Line(L["Scan the Auction House with %s for fresh prices."]:format(X.name), "tiny", "OFF")
			return
		end
	end
	if not P or P.Mogul() then return end
	if P.Daylight and P.Daylight() and not P.Scanning() then
		local at = P.DaylightAt()
		-- (Over a day old, Calc.STALE: in the warning ink, as our own scan's line below.)
		local old = at and time() - at > Calc.STALE
		if at then d:Line(L["Auction House prices from Daylight UI, read %s."]:format(Doc.Ago(at)), old and "small" or "tiny", old and "WARN" or "OFF") end
		if at and not P.CanScan() then return end
	end
	if P.Scanning() then
		d:Line(L["Reading Auction House prices..."], "small", "ACCENT")
	elseif P.CanScan() then
		d:Row({ left = L["Scan Auction House Prices"], leftInk = "ACCENT",
			sub = P.LastScan() and L["Last scan %s"]:format(Doc.Ago(P.LastScan())) or L["Prices for materials, from one full scan"],
			subInk = "TEXT", onClick = function() P.Scan() end })
	elseif not P.Has() then
		d:Line(L["No Auction House prices yet: open the Auction House and scan from here, or browse it."], "small", "OFF")
	elseif P.LastScan() then
		-- (Prices move: a scan over a day old, Calc.STALE, is said to be, in the warning ink.)
		local old = time() - P.LastScan() > Calc.STALE
		d:Line((old and L["Auction House prices from your scan %s: scan again at the Auction House for today's."]
			or L["Auction House prices from your scan %s."]):format(Doc.Ago(P.LastScan())), old and "small" or "tiny", old and "WARN" or "OFF")
	end
end

-- "At 75: train Journeyman (level 10)." for a rank step of the route.
local function TrainAt(s)
	local name = s.name or L["the next rank"]
	if s.level then return L["At %d: train %s (level %d)."]:format(s.at, name, s.level) end
	return L["At %d: train %s."]:format(s.at, name)
end

-- Your Leveling Guides' needs that still count: { [line] = { [item] = count } } from the plans saved
-- with the character as each was last worked out (Plan.Get's c.plans), leaving out one that rests
-- (plan.rested: no longer kept up, ProfLost.lua's RestPlan), one Professionally Lost has taken
-- over (ProfLost.PlanQuiet), and a profession you no longer have. Shared With and For Your Guides
-- (GatherPage.lua's GP.Needs) both read them here, so they always agree.
function Pages.LivePlans()
	local out = {}
	local c = ns.Store and ns.Store.Char and ns.Store.Char()
	if type(c) ~= "table" or type(c.plans) ~= "table" then return out end
	local P = ns.ProfLost
	for line, plan in pairs(c.plans) do
		local quiet = type(P) == "table" and type(P.PlanQuiet) == "function" and P.PlanQuiet(line) == true
		local have = type(c.prof) ~= "table" or c.prof[line] ~= nil
		if type(plan) == "table" and type(plan.need) == "table" and not plan.rested and not quiet and have then
			out[line] = plan.need
		end
	end
	return out
end

-- "Shared With: Tailoring (12), Leatherworking (4)": a material the Leveling Guides of your other
-- professions need too (Pages.LivePlans), with how many each, or nil.
function Pages.SharedWith(itemID)
	local parts, lines = {}, {}
	for line, need in pairs(Pages.LivePlans()) do
		local n = line ~= S.line and need[itemID]
		if type(n) == "number" and n > 0 then lines[#lines + 1] = { line = line, n = n } end
	end
	if #lines == 0 then return nil end
	table.sort(lines, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.line < b.line
	end)
	for _, e in ipairs(lines) do
		local name = ns.Tips and ns.Tips.LineName and ns.Tips.LineName(e.line) or tostring(e.line)
		parts[#parts + 1] = L["%s (%d)"]:format(name, e.n)
	end
	return L["Shared With: %s"]:format(table.concat(parts, ", "))
end

function Pages.Shopping(d, plan, ctx)
	local shop = plan.shopping
	if #shop.rows == 0 then
		d:Line(L["The route needs no materials."], "small", "OFF")
		return
	end
	d:Line(shop.buyTotal > 0 and (shop.complete and L["To buy: %s"] or L["To buy: %s and up"]):format(Calc.Money(shop.buyTotal))
		or L["You have everything the route needs."], "small", shop.buyTotal > 0 and "TEXT" or "GOOD")
	local altMats = ns.Plan.AltMats and ns.Plan.AltMats()
	for _, r in ipairs(shop.rows) do
		local name, icon = ItemName(r.itemID, d)
		local have = r.have
		local parts = { L["need %d"]:format(r.need) }
		local more = {}       -- where the rest comes from: on a wrapped line of its own
		if have.mine > 0 then
			local where = {}
			if have.bags > 0 then where[#where + 1] = L["%d in bags"]:format(have.bags) end
			if have.bank > 0 then where[#where + 1] = L["%d in the bank"]:format(have.bank) end
			if have.mail > 0 then where[#where + 1] = L["%d in the mail"]:format(have.mail) end
			parts[#parts + 1] = table.concat(where, ", ")
		end
		-- (With bad luck the crafts run over: what it may come to buy, Plan's Shopping.)
		if r.most then parts[#parts + 1] = L["buy up to about %d if unlucky"]:format(r.most) end
		-- Where the rest comes from: your alts (Use Your Alts' Materials: "mail 4 from Barnacle"),
		-- else an alt that holds some, mentioned; someone who can make it, the vendor.
		if r.mail and #r.mail > 0 then
			for _, e in ipairs(r.mail) do more[#more + 1] = Pages.MailText(e) end
		elseif r.short > 0 and have.altTotal > 0 and not altMats then
			more[#more + 1] = Pages.AltAlert(have)
		end
		if r.buy > 0 and r.makers then
			more[#more + 1] = L["%s can make it"]:format(r.makers[1])
		elseif r.buy > 0 and r.vendor then
			more[#more + 1] = L["sold by %s"]:format(r.vendor)
		end
		-- (Your other professions' guides need it too: said, with how many.)
		local shared = Pages.SharedWith(r.itemID)
		if shared then more[#more + 1] = shared end
		-- (On the right what is still to do: buy, else gather yourself (Gather It Yourself: never
		-- bought), else have mailed; else you have it.)
		local right, rightInk
		local mailed = 0
		for _, e in ipairs(r.mail or {}) do mailed = mailed + e.n end
		if r.buy > 0 then
			right = L["buy %d"]:format(r.buy) .. (r.cost and ("  " .. Calc.Money(r.cost)) or "  ?")
			rightInk = r.cost and "VALUE" or "OFF"
		elseif (r.gather or 0) > 0 then
			right, rightInk = L["gather %d"]:format(r.gather), "VALUE"
		elseif mailed > 0 then
			right, rightInk = L["mail %d"]:format(mailed), "VALUE"
		else
			right, rightInk = L["have"], "GOOD"
		end
		d:Row({ icon = icon, left = name, right = right, rightInk = rightInk,
			sub = table.concat(parts, " · "), subInk = "TEXT", tip = ItemTip(r.itemID),
			marked = ctx ~= nil and ctx.farmItem == r.itemID })
		if #more > 0 then d:Line(table.concat(more, " · "), "small", "OFF", 26) end
		if r.short > 0 or (r.gather or 0) > 0 then Pages.FarmLine(d, ctx, r.itemID) end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Farm in Zone (Gathering.lua's scorer, GatherTips.lua's words)
-- ---------------------------------------------------------------------------------------------

-- A raw material's "Farm in <zone>" under its row: a press shows the best zones in the detail
-- column (ctx.farm), or under the row when there is no detail column (ctx.redraw).
function Pages.FarmLine(d, ctx, itemID)
	local GT = ns.GatherTips
	if not (GT and ns.Get("farmTips")) then return end
	local text, can = GT.FarmText(itemID)
	if not text then return end
	local st = d.state
	st.farmOpen = st.farmOpen or {}
	local inline = not (ctx and ctx.farm)
	d:Row({ left = L["Farm in %s"]:format(text), leftInk = can and "ACCENT" or "OFF", indent = 26,
		marked = ctx ~= nil and ctx.farmItem == itemID,
		tip = function(tip)
			tip:SetText(L["Farm in Zone"])
			tip:AddLine(L["The zones with the most of it for their size, for your level and skills."], 1, 1, 1, true)
			tip:AddLine(L["Click for the best zones and a waypoint."], Color("LABEL"))
		end,
		onClick = function()
			if not inline then
				ctx.farm(itemID)
				return
			end
			st.farmOpen[itemID] = not st.farmOpen[itemID] or nil
			if ctx and ctx.redraw then ctx.redraw() end
		end })
	if inline and st.farmOpen[itemID] then Pages.FarmZones(d, itemID, 38) end
end

-- The zones to farm an item, best first: each a row, a press puts a waypoint on its busiest spot
-- (Where.Go: the game's own map pin, or TomTom's with Waypoints with TomTom on).
function Pages.FarmZones(d, itemID, indent)
	local G = ns.Gathering
	local list = G and G.Farm(itemID)
	if not list then
		d:Line(L["No zone to farm it is known."], "small", "OFF", indent)
		return
	end
	for _, z in ipairs(list) do
		local name = G.ZoneName(z.zone)
		if name then
			local info = ns.GatherZones and ns.GatherZones[z.zone]
			-- (What it asks for: a profession and its skill, a fishing pool's profession alone, or
			-- nothing for what creatures drop.)
			local sub = L["Dropped by creatures"]
			if z.need and z.need[1] then
				local what = ns.Tips.LineName(z.need[1])
				sub = z.need[2] and L["%s %d"]:format(what, z.need[2]) or what
			end
			d:Row({ left = name, leftInk = z.can and "VALUE" or "OFF",
				right = info and L["Levels %d to %d"]:format(info.lo, info.hi) or "", rightInk = "TEXT",
				sub = sub, subInk = z.can and "ACCENT" or "OFF", indent = indent,
				tip = function(tip)
					tip:SetText(name)
					tip:AddLine(sub, 1, 1, 1)
					tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
					-- (Only while a left click goes to TomTom: otherwise both set the game's own pin.)
					if Where.TomTomOn() then tip:AddLine(L["Right-click: Pin to Minimap"], Color("LABEL")) end
				end,
				-- (A right-click, or a controller's Y: the game's own pin, shown on the minimap.)
				rightClick = true,
				onClick = function(button)
					if button == "RightButton" then Pages.FarmPin(z.zone, itemID) else Pages.FarmWaypoint(z.zone, itemID) end
				end })
		end
	end
end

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

-- The window's detail column on the Materials tab after a press on a Farm in line.
function Pages.FarmDetail(d, itemID)
	local name, icon = ItemName(itemID, d)
	d:Row({ icon = icon, left = name, tip = ItemTip(itemID) })
	d:Heading(L["Best Zones to Farm"])
	Pages.FarmZones(d, itemID, 0)
	Pages.PinButtons(d)
	d:Gap(4)
	d:Line(L["Ranked by how much of it a zone holds for its size, for your level and skills. Click a zone for a waypoint on its busiest spot."], "small", "OFF")
	d:Line(L["Right-click a zone (Y on a controller) to pin it to the minimap: the game's own map pin, on the minimap, the world map and the navigation marker."], "small", "OFF")
end

-- Why a plan can't be drawn now, or nil.
local function NoPlan()
	if S.linked then return L["These are someone else's recipes. The plan is for your own."] end
	if not S.line then return L["There's no recipe data for this profession."] end
end

-- ---------------------------------------------------------------------------------------------
-- Leveling Guide
-- ---------------------------------------------------------------------------------------------

-- Money, laid out so nothing wraps: the amount alone on a row's right (one line, always), and what
-- it's for in words on the left or in the line under it, which runs the row's whole width.
--   Net(copper, per, word) -> amount, ink, label (Title Case, a row's left: "Profit in All"), words
--   (sentence case, the start of a line under a row: "Profit in all").
--   per: "all" (a whole step), "craft" (one craft), "point" (one skill point: what a point costs),
--   "rated" (one skill point as the route compares recipes, Plan's Rater: on a goal that sells, a
--   profit counts for less the lower the chance of a point, and a sale on the Auction House a
--   tenth of the materials less, so it is no profit a point, and is said to be rated).
--   word: "profit" or "cost", the one word of the page (Pages.Word): an amount the other way has a
--   minus ("Profit in All -26s" is a loss); nil: by the amount's own sign.
-- A profit (after what you make is sold, vendored or disenchanted) in the done ink.
local LABEL = {
	profit = { all = L["Profit in All"], craft = L["Profit per Craft"], rated = L["Rated Profit per Point"] },
	cost = { all = L["Cost in All"], craft = L["Cost per Craft"], point = L["Cost per Skill Point"], rated = L["Rated Cost per Point"] },
}
local WORDS = {
	profit = { all = L["Profit in all"], rated = L["Rated profit per point"] },
	cost = { all = L["Cost in all"], point = L["Cost per skill point"], rated = L["Rated cost per point"] },
}
local function Net(copper, per, word)
	per = per or "all"
	local profit = copper < 0
	word = word or (profit and "profit" or "cost")
	if word == "profit" and per == "point" then per = "rated" end
	local against = (word == "profit") ~= profit and copper ~= 0
	local amount = Calc.Money(math.abs(copper))
	if against then amount = "-" .. amount end
	return amount, profit and "GOOD" or "VALUE", LABEL[word][per], WORDS[word][per]
end
Pages.Net = Net

-- The page's one word for money, Profit or Cost: Profit when the route's goal sells what you make
-- and the whole route comes out ahead, else Cost. Every amount on the Leveling Guide says it, so a
-- card never reads "Cost in All" over "Profit per Craft".
function Pages.Word(plan)
	local goal = ns.Plan.Goal()
	if goal ~= "cost" and plan and plan.route and (plan.route.total or 0) < 0 then return "profit" end
	return "cost"
end
-- The figure a skill point the route ranks by: "rated" on a goal that sells (it isn't the profit a
-- point: see Net), "point" (what a point costs) on cheapest materials.
local function PointPer()
	return ns.Plan.Goal() ~= "cost" and "rated" or "point"
end

-- How a recipe the route uses is learned, in a few words. (Its price is on the Learn line above it:
-- said once.)
local function LearnText(s)
	if s.source == "vendor" then return L["Buy it from a vendor: see the Missing tab."] end
	if s.source == "auction" then return L["Buy it on the Auction House."] end
	-- (Its recipe item is yours already, away from your bags: in the bags it has its own line.)
	if s.source == "held" then
		local teach = Where.Teach(s.spell)
		local have = teach and ns.Store and ns.Store.Count(teach)
		if type(have) == "table" and (have.bags or 0) == 0 then
			if (have.bank or 0) > 0 then return L["Its recipe is in your bank: take it out to learn it."] end
			if (have.mail or 0) > 0 then return L["Its recipe is in your mail: take it out to learn it."] end
		end
		return L["Its recipe is in your bags: learn it from there."]
	end
	-- (Taught by a trainer, but which one and for how much isn't in the data: said, not guessed.)
	if s.source == "unknown" then
		if S.name then return L["First learn it from a %s trainer: the data doesn't say which one teaches it yet."]:format(S.name) end
		return L["First learn it from a profession trainer: the data doesn't say which one teaches it yet."]
	end
	if S.name then return L["A %s trainer teaches it: it's marked Recommended there."]:format(S.name) end
	return L["A profession trainer teaches it: it's marked Recommended there."]
end

-- What's in your hands for one material: "12 / 24", whether you have them all, and a line saying
-- where the rest is (the bank, the mail, an alt) or how many to buy.
local NONE_HELD = { bags = 0, bank = 0, mail = 0, mine = 0, alts = {}, altTotal = 0 }
local function Held(itemID) return ns.Store and ns.Store.Count(itemID) or NONE_HELD end
-- The words under a material: where yours are, how many to buy and at what age of price; madeBefore:
-- a prep step right before makes the rest (said in place of buying them).
local function MaterialParts(itemID, need, have, madeBefore)
	local done = have.mine >= need
	local parts = {}
	if have.bags < need and have.bank > 0 then parts[#parts + 1] = L["%d in the bank"]:format(have.bank) end
	if have.bags < need and have.mail > 0 then parts[#parts + 1] = L["%d in the mail"]:format(have.mail) end
	if not done then
		-- (Bought only where a vendor or the Auction House has it: a fish, an ore, a dust is "more".)
		local short = need - have.mine
		if madeBefore then
			parts[#parts + 1] = L["made in the step before"]
		else
			local sold = Calc.Vendor(itemID) or Calc.AH(itemID)
			parts[#parts + 1] = sold and L["buy %d"]:format(short) or L["need %d more"]:format(short)
			-- (Bought at an Auction House price seen over a day ago: said, with how long ago. Calc.Stale.)
			local _, kind = Calc.Unit(itemID)
			if kind == "ah" then
				local old, age = Calc.Stale(itemID)
				if old == true then parts[#parts + 1] = Pages.StaleText(age) end
			end
		end
		local alert = Pages.AltAlert(have)
		if alert then parts[#parts + 1] = alert end
	end
	return parts, done
end

local function MaterialRow(d, itemID, need, indent)
	local name, icon = ItemName(itemID, d)
	local have = Held(itemID)
	local parts, done = MaterialParts(itemID, need, have)
	d:Row({ icon = icon, indent = indent, left = name, right = ("%d / %d"):format(math.min(have.mine, need), need),
		rightInk = done and "GOOD" or "WARN", sub = #parts > 0 and table.concat(parts, " · ") or nil,
		subInk = done and "TEXT" or "WARN", tip = ItemTip(itemID) })
end
Pages.MaterialRow = MaterialRow

-- ---- Checklist cards ---------------------------------------------------------------------------
-- The step you're on is a checklist of what it needs (its recipe, then each material), each line
-- with a mark: once done, the game's ready-check mark (Interface\RaidFrame\ReadyCheck-Ready, as the
-- calendar's own template has it); not done yet, an empty box, the game's own checkbox
-- (Interface\Buttons\UI-CheckBox-Up, as the Achievement and Chat Config windows have it), never a
-- grayed check, which reads as done at a glance. Its title says how many are ready; the steps after
-- it are short cards saying what each needs.
Pages.CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
Pages.BOX = "Interface\\Buttons\\UI-CheckBox-Up"
-- Yours, but not in your bags yet (the bank, the mail): the game's own waiting mark, as its ready
-- check shows one still to answer (ReadyCheck.lua: READY_CHECK_WAITING_TEXTURE, an atlas).
Pages.WAIT = "UI-LFG-PendingMark"

-- One material of the step as a checklist line: what is in your bags / what it needs on its right
-- (crafting takes them from your bags), and under it only what that doesn't say: where yours are
-- (bank, mail, an alt), where the rest comes from and how many ("buy 9 · Auction House", the step
-- before, gathering it yourself, an alt's mail, a vendor), a stale price. Three marks: in your bags
-- (checked), yours but not all in your bags (in the bank or the mail: the game's waiting mark, never
-- a check), still to get (an empty box).
-- madeBefore: a prep step right before makes it. got: where the route takes the step's need of it
-- from (Plan's Ledger: step.got[itemID] = { held, gather, buy, mail }), when it has said.
local function CheckMaterial(d, itemID, need, madeBefore, got)
	local name = ItemName(itemID, d)
	local have = Held(itemID)
	local inBags = have.bags >= need
	local owned = have.mine >= need
	local parts = {}
	local marker     -- (a click on the line: a waypoint to the vendor)
	if not inBags and have.bank > 0 then parts[#parts + 1] = L["%d in the bank"]:format(have.bank) end
	if not inBags and have.mail > 0 then parts[#parts + 1] = L["%d in the mail"]:format(have.mail) end
	local mailed = got and got.mail and #got.mail > 0
	if not owned then
		if madeBefore then
			parts[#parts + 1] = L["made in the step before"]
		end
		-- (Gathered yourself, Gather It Yourself: said in place of buying it.)
		if not madeBefore and got and (got.gather or 0) > 0 then parts[#parts + 1] = L["gather %d"]:format(got.gather) end
		-- (Mailed by an alt, Use Your Alts' Materials.)
		if not madeBefore and mailed then
			for _, e in ipairs(got.mail) do parts[#parts + 1] = Pages.MailText(e) end
		end
		if not madeBefore and (not got or (got.buy or 0) > 0) then
			-- (How many to buy: the route's own count for the step, else what you lack.)
			local n = got and got.buy or (need - have.mine)
			local _, kind = Calc.Unit(itemID)
			if kind == "ah" then
				parts[#parts + 1] = L["buy %d"]:format(n)
				parts[#parts + 1] = L["Auction House"]
				local old, age = Calc.Stale(itemID)
				if old == true then parts[#parts + 1] = Pages.StaleText(age) end
			elseif kind == "vendor" then
				parts[#parts + 1] = L["buy %d"]:format(n)
				-- The vendor by name (as the recipe page has it) and, where the data has where they
				-- stand, "Map Marker" in the accent: a click on the line sets a waypoint there
				-- (Where.Go: the game's own map pin, or TomTom's).
				local _, who, npc = Calc.Vendor(itemID)
				local isSecret = rawget(_G, "issecretvalue")
				if type(who) ~= "string" or who == "" or (isSecret and isSecret(who)) then who = L["Vendor"] end
				parts[#parts + 1] = who
				local npcName, place = nil, nil
				if npc then npcName, place = Where.Npc(npc) end
				if place and place.mapID and type(place.x) == "number" then
					parts[#parts + 1] = Hex(Color("ACCENT")) .. L["Map Marker"] .. "|r"
					marker = function() Where.Go(npcName or who, place) end
				end
			end
		end
		local alert = not mailed and not (ns.Plan.AltMats and ns.Plan.AltMats()) and Pages.AltAlert(have)
		if alert then parts[#parts + 1] = alert end
	end
	d:Row({ icon = (inBags and Pages.CHECK) or (not owned and Pages.BOX) or nil,
		atlas = (owned and not inBags) and Pages.WAIT or nil, left = name, leftInk = inBags and "TEXT" or "VALUE",
		right = ("%d / %d"):format(math.min(have.bags, need), need), rightInk = inBags and "GOOD" or "WARN",
		sub = #parts > 0 and table.concat(parts, " · ") or nil,
		subInk = inBags and "TEXT" or (madeBefore and "LABEL" or "WARN"), tip = ItemTip(itemID), onClick = marker })
end

-- What a step makes for the steps after it, from the route's ledger (Plan: step.feeds): "4 of 26
-- for Step 2", one for each step it feeds. numberOf: step -> its number (a prep step: the one it's for).
function Pages.FeedText(s, numberOf)
	local out = {}
	for _, f in ipairs(s.feeds or {}) do
		local by = f.step
		local number = by and (numberOf[by] or (by.forStep and numberOf[by.forStep]))
		if number then out[#out + 1] = L["%d of %d for Step %d"]:format(f.n, f.of, number) end
	end
	return #out > 0 and table.concat(out, " · ") or nil
end

-- What a step needs and how much of it is in your bags: { ready, total }; its recipe counts as one
-- when
-- it is to be learned or known (a prep step's always is), each material as one.
function Pages.Readiness(s)
	local total, ready = 0, 0
	if s.kind ~= "prep" then
		total = 1
		if not s.learn then ready = 1 end
	end
	for _, m in ipairs(Calc.Materials(s.spell)) do
		total = total + 1
		-- (Only what is in your bags: crafting takes nothing from the bank or the mail.)
		if Held(m[1]).bags >= m[2] * (s.count or 1) then ready = ready + 1 end
	end
	return ready, total
end

-- Where to go for a step: the nearest trainer or vendor as a row (a click pins it on the map), its
-- price on the right. who: Where.NearestTrainer / NearestSeller / NearestRankTrainer's answer.
local function NearestRow(d, label, who, price)
	d:Line(label, "small", "LABEL")
	local located = who.place and who.place.mapID
	d:Row({ left = who.name, leftInk = "TEXT", right = price or "", rightInk = "VALUE",
		sub = PlaceText(who.place), subInk = located and "ACCENT" or "OFF",
		tip = located and function(tip)
			tip:SetText(who.name)
			tip:AddLine(PlaceText(who.place), 1, 1, 1)
			tip:AddLine(L["Click for a waypoint."], Color("LABEL"))
		end or nil,
		onClick = located and function() Where.Go(who.name, who.place) end or nil })
end

-- Who teaches (or sells) the recipe of a step you haven't learned, nearest to you: who, its label.
local function LearnFrom(s)
	-- (A trainer who teaches it at the skill you'll have by then: yours now, or the step's start.)
	if s.source == "trainer" then
		return Where.NearestTrainer(s.spell, math.max(S.skill or 0, s.from or s.at or 0)), L["Nearest Trainer"]
	end
	if s.source == "vendor" then return Where.NearestSeller(s.spell), L["Nearest Vendor"] end
	return nil
end

-- The recipe item that teaches a recipe, when one is in your bags now (bought, looted or mailed
-- and not read yet): its item ID, else nil. The item is the data's (ForeverRecipes', else
-- Polestar's: Where.Teach); the count the game's own (C_Item.GetItemCount: bags only).
local function InBags(itemID)
	local get = C_Item and C_Item.GetItemCount
	local count = get and get(itemID) or 0
	return type(count) == "number" and count > 0
end
function Pages.TeachInBags(spell)
	local teach = Where.Teach(spell)
	if type(teach) ~= "number" then return nil end
	return InBags(teach) and teach or nil
end

-- Learn Pattern: a secure stand-in (SecureOver.lua) that uses the recipe item from your bags, as a
-- right-click on it in your bags would (SECURE_ACTIONS.item, "item:ID": SecureTemplates.lua:418-
-- 439). Out of a fight only; the page is drawn again once it's learned (the game's learned event).
function Pages.LearnButton(itemID)
	local fight = InCombatLockdown()
	return { text = L["Learn Pattern"], off = fight,
		secure = function()
			if InCombatLockdown() or not InBags(itemID) then return nil end
			return { type = "item", item = "item:" .. itemID }
		end,
		tip = function(tip)
			if not pcall(tip.SetItemByID, tip, itemID) then tip:SetText(L["Learn Pattern"]) end
			tip:AddLine(" ")
			tip:AddLine(L["Uses it from your bags to learn the recipe."], Color("LABEL"))
		end,
		onClick = function()
			if InCombatLockdown() then ns.Print(L["You can't learn a recipe in a fight."]) end
		end }
end

-- The step you're on, as a checklist card: what to make and how many, how much of what it needs is
-- ready, then each thing it needs with a check mark (its recipe, each material), its progress, and
-- buttons to make it, queue it or look at it. glowTop: where the guide's light round it starts (it
-- ends above the other recipes offered instead).
-- n: its number (a prep step: the number of the step it's for). old: the oldest stale price the step
-- rests on (Plan.RouteStale), or nil: its cost grayed. madeBefore: itemID -> true for what a prep
-- step right before it makes. gathered: the names of what you gather for it (Pages.Gathered).
-- word: the page's word for money (Pages.Word).
local function StepCard(d, ctx, s, n, glowTop, old, madeBefore, numberOf, gathered, word)
	local skill = S.skill or 0
	local prep = s.kind == "prep"
	-- (A prep step's title says which step it's for: its heading doesn't again. A step you're part
	-- way through says where it began (Plan's Trim: s.start), and its bar fills from there.)
	local start = s.start or s.from
	d:Heading(prep and L["Now"] or L["Now: Step %d · Skill %d to %d"]:format(n, start, s.to))
	local out = ns.Ask("GetRecipeOutputItemData", s.spell)
	local icon = type(out) == "table" and out.icon or nil
	if not icon and ns.Recipes and ns.Recipes[s.spell] then
		local made = ns.Recipes[s.spell][4]
		if type(made) == "table" and made[1] then icon = select(2, ItemName(made[1], d)) end
	end
	local ready, total = Pages.Readiness(s)
	local status, statusInk
	if ready >= total then
		status, statusInk = L["Ready"], "GOOD"
	else
		status, statusInk = L["%d of %d Ready"]:format(ready, total), "WARN"
	end
	-- (A prep step gives no skill points to count on: said once, beside how ready it is. A step whose
	-- crafts later steps use says how many of theirs: "4 of 26 for Step 2".)
	if prep then status = L["No skill points"] .. " · " .. status end
	local luck = not prep and Pages.LuckText(s) or nil
	if luck then status = status .. " · " .. luck end
	local feeds = not prep and Pages.FeedText(s, numberOf or {}) or nil
	if feeds then status = status .. " · " .. feeds end
	local sells = not prep and Pages.SellText(s) or nil
	if sells then status = status .. " · " .. sells end
	-- (The card's title, above its checklist, alone on its row: a recipe to learn first is the
	-- checklist's first line, under it, so the title never says "Then".)
	d:Row({ icon = icon, left = prep and PrepTitle(s, n) or L["Make %d x %s"]:format(s.count, RecipeName(s.spell)),
		leftInk = "VALUE", sub = status, subInk = statusInk, tip = SpellTip(s.spell) })
	-- Its money as label rows, as the recipe page's Value: the whole step, then one craft (a prep
	-- step's is in the step it's for). Grayed when it rests on a stale price.
	if not prep then
		local money, ink, label = Net(s.cost, "all", word)
		d:Row({ left = label, leftInk = "LABEL", right = s.complete and money or "?", rightInk = s.complete and not old and ink or "OFF" })
		if s.complete and (s.count or 0) > 1 then
			local each, eachInk, eachLabel = Net(s.cost / s.count, "craft", word)
			d:Row({ left = eachLabel, leftInk = "LABEL", right = each, rightInk = not old and eachInk or "OFF" })
		end
		-- A skill point, as the route ranks it and its Other Choices below show it (Plan's Rater:
		-- learning spread in, a profit counted for the crafts that give the point). On a goal that
		-- sells it is a rating, not the profit a point (that is Profit in All over the points), and
		-- is labeled so, with what it counts said once under it.
		if s.complete and type(s.perPoint) == "number" then
			local per = PointPer()
			local point, pointInk, pointLabel = Net(s.perPoint, per, word)
			d:Row({ left = pointLabel, leftInk = "LABEL", right = point, rightInk = not old and pointInk or "OFF",
				sub = per == "rated" and L["How the route compares recipes: a profit counts for less when a point is less likely."] or nil,
				subInk = "OFF" })
		end
		-- Why this one, when what you gather made it the pick (Gather It Yourself).
		if s.why == "gather" and gathered and #gathered > 0 then
			d:Line(L["Picked because you can gather its %s yourself."]:format(table.concat(gathered, ", ")), "small", "TEXT")
		end
	end
	-- Its recipe: to learn first (said first and plainly, with where), or known.
	if not prep then
		if s.learn then
			-- Its recipe item already in your bags (bought, looted, mailed): learned from there, with a
			-- Learn Pattern button (a secure stand-in, SecureOver.lua: the game's own use of the item).
			-- How to learn it is the row's own line under it, lined up with the other lines.
			local teach = Pages.TeachInBags(s.spell)
			d:Row({ icon = Pages.BOX, left = L["Learn %s First"]:format(RecipeName(s.spell)), leftInk = "WARN",
				right = s.learn > 0 and Calc.Money(s.learn) or "", rightInk = "VALUE", tip = SpellTip(s.spell),
				sub = teach and L["Its recipe is in your bags: learn it from there."] or LearnText(s), subInk = teach and "GOOD" or "WARN" })
			if teach then
				d:Gap(2)
				d:Buttons({ Pages.LearnButton(teach) }, 26)
			else
				local who, label = LearnFrom(s)
				if who then
					-- (No price: it's on the Learn line.)
					NearestRow(d, label, who, nil)
					-- (No trainer of yours teaches it at your skill yet: this one's own requirement.)
					if who.needs then d:Line(L["This trainer teaches it from skill %d."]:format(who.needs), "small", "WARN") end
				end
			end
		else
			d:Row({ icon = Pages.CHECK, left = L["Recipe Known"], leftInk = "TEXT", tip = SpellTip(s.spell) })
		end
	end
	for _, m in ipairs(Calc.Materials(s.spell)) do
		CheckMaterial(d, m[1], m[2] * s.count, madeBefore and madeBefore[m[1]] or nil, s.got and s.got[m[1]] or nil)
	end
	if s.kind == "tool" then
		d:Line(L["The recipes from here on need it: made once, kept in your bags."], "small", "TEXT")
	elseif prep and s.line then
		-- (Made in another of your professions: its own window makes it, not this one.)
		local where = ns.Tips and ns.Tips.LineName and ns.Tips.LineName(s.line) or L["Profession"]
		d:Line(L["Open %s to make them."]:format(where), "small", "WARN")
	elseif not prep then
		local span = math.max(1, s.to - s.from)
		d:Gap(2)
		d:Bar(math.max(0, math.min(1, (skill - start) / math.max(1, s.to - start))))
		-- (No recipe is orange or yellow over these points: the step is the nearest there is, and
		-- says so rather than pass for a normal one.)
		if s.low then
			d:Line(L["This recipe is green at this skill (a point only now and then): nothing you know or can learn does better here."],
				"small", "WARN")
			d:Line(L["About %.1f crafts a point."]:format(s.crafts / span), "small", "TEXT")
		end
	end
	local buttons = {}
	local Craft = ns.Craft
	local here = not (prep and s.line)
	if not s.learn and here and Craft and ctx.make then
		local can = Craft.Count(s.spell)
		local n2 = math.min(s.count, can)
		buttons[#buttons + 1] = { text = can > 0 and L["Make %d"]:format(n2) or L["Make"], off = can < 1 or Craft.Making() ~= nil,
			onClick = function() Craft.Make(s.spell, n2) end }
	end
	if ns.Queue then
		buttons[#buttons + 1] = { text = L["Queue"], onClick = function() ns.Queue.Add(s.spell, s.count) end }
	end
	if not s.learn and here and ctx.pick then
		buttons[#buttons + 1] = { text = L["Show Recipe"], onClick = function() ctx.pick(s.spell) end }
	end
	if #buttons > 0 then
		d:Gap(4)
		d:Buttons(buttons)
	end
	-- (Its box in the recipe's skill-up color now, as its arrow in the list.)
	if glowTop then d:GlowFrom(glowTop, DiffColor(Calc.Step(s.spell) or 2)) end
	-- The next best recipes when the step began, for when you'd rather (or lack its materials).
	if s.alts and #s.alts > 0 then
		d:Line(L["Other Choices"], "small", "LABEL")
		for _, a in ipairs(s.alts) do
			local m, k, _, words = Net(a.perPoint, PointPer(), word)
			-- (A material with no price: its cost a point is not known. The route's own figure
			-- for it carries the weight that ranks it last, which is no price to show.)
			if a.complete == false then m, k, words = L["no price"], "OFF", nil end
			-- (A recipe whose item only drops: the route can't count on it, so it is only offered.)
			if a.find then words = words and (words .. " · " .. L["if you find its recipe"]) or L["if you find its recipe"] end
			-- (Resting on a stale price: grayed, as the route's own steps.)
			if type(ns.Plan.StaleAge(a.spell)) == "number" then k = "OFF" end
			d:Row({ left = RecipeName(a.spell), leftInk = "TEXT", right = m, rightInk = k, sub = words, subInk = "OFF",
				tip = SpellTip(a.spell), onClick = ctx.pick and function() ctx.pick(a.spell) end or nil })
		end
	end
end

-- The names of what you gather yourself for a step (Gather It Yourself: its own materials, and
-- those of the prep steps for it, as the route's Ledger noted them on each: step.got), or nil.
function Pages.Gathered(route, s)
	local names, seen = {}, {}
	local function Add(step)
		for itemID, g in pairs(step.got or {}) do
			if (g.gather or 0) > 0 and not seen[itemID] then
				seen[itemID] = true
				names[#names + 1] = (ItemName(itemID))
			end
		end
	end
	Add(s)
	for _, st in ipairs(route and route.steps or {}) do
		if st.kind == "prep" and st.forStep == s then Add(st) end
	end
	if #names == 0 then return nil end
	table.sort(names)
	return names
end

-- What a step does with what it makes, for a goal that sells it (Plan's Settle: s.sell on the
-- Auction House, s.rest the goal's other way, of what the steps after it don't use): "sell 5 ·
-- vendor 46", and a price that looked too high to believe (counted lower). nil when there's none.
function Pages.SellText(s)
	if ns.Plan.Goal() == "cost" or s.kind ~= "craft" then return nil end
	local parts = {}
	local sell, rest = math.floor((s.sell or 0) + 0.5), math.floor((s.rest or 0) + 0.5)
	if sell > 0 then parts[#parts + 1] = L["sell %d"]:format(sell) end
	if rest > 0 then parts[#parts + 1] = (s.lowWay == "disenchant" and L["disenchant %d"] or L["vendor %d"]):format(rest) end
	if s.odd then parts[#parts + 1] = L["price looks too high: counted lower"] end
	return #parts > 0 and table.concat(parts, " · ") or nil
end

-- A later step as a short card: its number and what it makes, its cost, and under it only its skill
-- range, a recipe to learn first and what later steps use of it (the rest is on its own card when
-- it's the one you're on).
local function NextCard(d, ctx, s, n, old, numberOf, word)
	local parts = {}
	if s.kind == "tool" then
		parts[#parts + 1] = L["at %d"]:format(s.at) .. " · " .. L["make 1: the next recipes need it"]
	else
		parts[#parts + 1] = L["%d to %d"]:format(s.from, s.to)
	end
	local luck = Pages.LuckText(s)
	if luck then parts[#parts + 1] = luck end
	if s.low then parts[#parts + 1] = L["green: a point only now and then"] end
	if s.learn then
		-- (Where to buy it is on its own card when it's the one you're on: short here, one line, with
		-- what it costs.)
		local buy = s.source == "vendor" or s.source == "auction"
		if s.learn > 0 then
			parts[#parts + 1] = (buy and L["buy the recipe first for %s"] or L["learn it first for %s"]):format(Calc.Money(s.learn))
		else
			parts[#parts + 1] = buy and L["buy the recipe first"] or L["learn it first"]
		end
	end
	local feeds = Pages.FeedText(s, numberOf or {})
	if feeds then parts[#parts + 1] = feeds end
	local sells = Pages.SellText(s)
	if sells then parts[#parts + 1] = sells end
	local money, ink, _, words = Net(s.cost, "all", word)
	if s.complete then table.insert(parts, 1, words) end
	-- (A recipe to learn first: a click pins its nearest trainer or vendor.)
	local who = s.learn and LearnFrom(s) or nil
	local pin = who and who.place and who.place.mapID and function() Where.Go(who.name, who.place) end or nil
	d:Row({ left = ("%d.  "):format(n) .. L["Make %d x %s"]:format(s.count, RecipeName(s.spell)), leftInk = "TEXT",
		right = s.complete and money or "?", rightInk = s.complete and not old and ink or "OFF",
		sub = table.concat(parts, " · "), subInk = s.learn and "WARN" or "OFF", tip = SpellTip(s.spell),
		onClick = pin or (not s.learn and ctx.pick and function() ctx.pick(s.spell) end) or nil })
end

-- A prep step among the later ones: indented above the step it's for, no number of its own; its
-- title says which step.
local function PrepCard(d, ctx, s, n)
	d:Row({ indent = 18, left = PrepTitle(s, n), leftInk = "LABEL", sub = L["No skill points"], subInk = "OFF",
		tip = SpellTip(s.spell), onClick = not s.line and ctx.pick and function() ctx.pick(s.spell) end or nil })
end

-- A quest's name in the player's language when the game has it, else the data's (English).
local function QuestTitle(id, english)
	local f = C_QuestLog and C_QuestLog.GetTitleForQuestID
	if f and id then
		local ok, name = pcall(f, id)
		if ok and type(name) == "string" and name ~= "" then return name end
	end
	return english
end

-- Where the rank whose cap is `cap` is learned, under a rank's card or notice: Ranks.lua's record
-- (a trainer, a book's vendor, a quest's giver: looked up for this client) with the nearest one;
-- where it has none, the nearest trainer by what the trainers teach (Where.NearestRankTrainer),
-- which says when it is only likely. at: the cap you're at.
local function RankWhere(d, at, cap)
	local info = Where.RankInfo(S.line, cap)
	if info and info.how == "book" then
		local name = info.item and ItemName(info.item, d) or nil
		d:Line(name and L["It is learned from a book: %s."]:format(name) or L["It is learned from a book."], "small", "TEXT")
		if info.who then
			NearestRow(d, L["Nearest Vendor"], info.who, info.cost and info.cost > 0 and Calc.Money(info.cost) or nil)
		else
			d:Line(L["The data doesn't say where."], "small", "OFF")
		end
		return
	elseif info and info.how == "quest" then
		local name = QuestTitle(info.quest, info.questName)
		d:Line(name and L["It is learned from a quest: %s."]:format(name) or L["It is learned from a quest."], "small", "TEXT")
		if info.who then
			NearestRow(d, L["Quest Giver"], info.who)
		else
			d:Line(L["The data doesn't say where."], "small", "OFF")
		end
		-- (What the quest has you bring, with what you hold of each.)
		if type(info.bring) == "table" and #info.bring > 0 then
			d:Line(L["You Need"], "small", "LABEL")
			for _, m in ipairs(info.bring) do MaterialRow(d, m[1], m[2], 0) end
		end
		return
	elseif info and info.who then
		NearestRow(d, L["Nearest Trainer"], info.who, info.cost and info.cost > 0 and Calc.Money(info.cost) or nil)
		return
	end
	local who = Where.NearestRankTrainer(S.line, at)
	if who then
		NearestRow(d, L["Nearest Trainer"], who, info and info.cost and info.cost > 0 and Calc.Money(info.cost) or nil)
	else
		d:Line(L["The data doesn't say which trainers train this rank."], "small", "OFF")
	end
end

local function RankCard(d, s, n)
	d:Heading(L["Step %d · Skill %d"]:format(n, s.at))
	local name, text = s.name or L["the next rank"]
	local info = Where.RankInfo(S.line, s.cap)
	if info and info.how ~= "trainer" then
		-- (A book or a quest: no trainer to send you to.)
		text = s.level and L["Learn %s (it asks level %d)."]:format(name, s.level) or L["Learn %s."]:format(name)
	elseif S.name and s.level then
		text = L["Train %s at a %s trainer (it asks level %d)."]:format(name, S.name, s.level)
	elseif S.name then
		text = L["Train %s at a %s trainer."]:format(name, S.name)
	elseif s.level then
		text = L["Train %s at a profession trainer (it asks level %d)."]:format(name, s.level)
	else
		text = L["Train %s at a profession trainer."]:format(name)
	end
	d:Line(text, "body", "WARN")
	d:Line(L["You're capped at %d until you do."]:format(s.at), "small", "TEXT")
	RankWhere(d, s.at, s.cap)
end

-- Before your cap: the next rank can be learned some points early (Ranks.lua's `at`: Journeyman
-- from 50, Expert from 125, Artisan from 200). Said once you're there, with where, so the trip
-- can be made before the cap stops you. Not when the first step is the rank itself.
local RANK_AFTER = { [75] = 150, [150] = 225, [225] = 300 }
local function RankEarly(d, route)
	local cap, skill = S.max or 0, S.skill or 0
	local nextCap = RANK_AFTER[cap]
	if not nextCap or skill >= cap then return end
	local first = route.steps[1]
	if first and first.kind == "rank" then return end
	local info = Where.RankInfo(S.line, nextCap)
	if not info or not info.at or skill < info.at then return end
	local level = UnitLevel and UnitLevel("player") or 0
	if info.level and level < info.level then return end
	d:Line(L["You can already learn %s (from skill %d)."]:format(ns.Plan.RankName(nextCap) or L["the next rank"], info.at), "small", "GOOD")
	RankWhere(d, cap, nextCap)
	d:Gap(4)
end

-- Your goal: the skills worth aiming for, and what the route aims for (cheapest materials, or the
-- least it costs after vendoring, disenchanting or selling what you make), as two pickers on one
-- line (they were two rows of buttons; the design's feature map: "Two pickers on one line").
local function GoalPart(d, plan)
	local pickers = {}
	local targets = ns.Plan.Targets()
	if #targets >= 2 then
		local keys, values = {}, {}
		for _, v in ipairs(targets) do
			local key = tostring(v)
			keys[#keys + 1] = key
			values[key] = key
		end
		pickers[#pickers + 1] = { label = L["Goal"], keys = keys, values = values, current = tostring(plan.target),
			onPick = function(key) ns.Plan.SetTarget(tonumber(key)) end }
	end
	pickers[#pickers + 1] = { label = L["Route Goal"], keys = ns.Plan.GOALS, values = ns.Plan.GOAL_WORDS,
		current = ns.Plan.Goal(), onPick = function(g) ns.Plan.SetGoal(g) end }
	d:Gap(2)
	d:Pickers(pickers)
end

-- ctx.make: the step's Make button is offered (the trade skill is open here).
function Pages.Guide(d, ctx)
	if not S.linked and Pages.NoData(d) then return end
	local why = NoPlan()
	if why then
		d:Line(why, "small", "OFF")
		return
	end
	-- (Worked out a slice a frame when it isn't yet: drawn again when it's done. Plan.Warm)
	local plan = ns.Plan.Peek()
	if not plan then
		if ns.Plan.Working() then d:Line(L["Working out your route..."], "small", "OFF") end
		return
	end
	local skill = S.skill or 0
	d:Line(L["%s %d to %d"]:format(S.name or L["Your profession"], skill, plan.target), "head", "VALUE")
	GoalPart(d, plan)
	if skill >= plan.target then
		d:Line(L["You've reached your goal."], "body", "GOOD")
		Pages.Prices(d)
		return
	end
	local route = plan.route
	local word = Pages.Word(plan)
	local stale, staleBy = ns.Plan.RouteStale(route)
	if type(stale) ~= "number" then stale = nil end
	staleBy = type(staleBy) == "table" and staleBy or {}
	d:Bar(math.max(0, math.min(1, skill / math.max(1, plan.target))))
	if route.crafts > 0 then
		-- Two label rows, as the recipe page's Value: "Crafts Left  about 69", "Whole Route Profit
		-- 4g 65s 75c" with what it counts under it ("After selling what you make").
		local goal = ns.Plan.Goal()
		d:Row({ left = L["Crafts Left"], leftInk = "LABEL", right = L["about %d"]:format(route.crafts), rightInk = "VALUE" })
		local after = { vendor = L["After vendoring what you make"], disenchant = L["After disenchanting what you make"],
			auction = L["After selling what you make"] }
		-- Two totals, said apart: the whole route with every material at market (what you hold
		-- too), and the gold you still need (Plan: what the Materials tab still has you buy, after
		-- what you hold, what your alts mail you and what you gather, and the recipes to learn:
		-- spent before anything sells).
		-- (One short line: what the goal counts, else that it is all at market.)
		local whole, wholeInk = Net(route.total, "all", word)
		d:Row({ left = word == "profit" and L["Whole Route Profit"] or L["Whole Route Cost"], leftInk = "LABEL",
			right = whole, rightInk = stale and "OFF" or wholeInk,
			sub = after[goal] or L["Every material at market price, what you hold too."], subInk = "OFF" })
		if type(plan.still) == "number" and plan.still > 0 then
			d:Row({ left = L["Gold You Still Need"], leftInk = "LABEL", right = Calc.Money(plan.still), rightInk = stale and "OFF" or "VALUE",
				sub = goal ~= "cost" and L["Materials still to buy (the Materials tab) and recipes to learn, before anything sells."]
					or L["Materials still to buy (the Materials tab) and recipes to learn."], subInk = "OFF" })
		end
	end
	-- Prices Missing: some material the route uses has no price (none at all, with no Auction House
	-- scan): its recipes are picked on a stand-in (Plan: what a vendor pays for them), said in the
	-- warning ink, with what to do.
	if route.crafts > 0 and not route.complete then
		d:Gap(4)
		d:Line(L["Prices Missing"], "head", "WARN")
		d:Line(L["Some materials this route uses have no price yet, so its recipes are picked on a guess and it may cost more. Scan the Auction House to price them."],
			"small", "TEXT")
	end
	-- Prices Outdated (as Glowey's Gear's list): the route rests on an Auction House price seen over
	-- a day ago (Plan.RouteStale, Calc.STALE). Said under the total in the warning ink, with how old
	-- the oldest is; the total and each step resting on one are grayed, and the stale materials say
	-- so in You Need.
	if stale then
		d:Gap(4)
		d:Line(L["Prices Outdated"], "head", "WARN")
		d:Line(L["Some Auction House prices this route uses were seen %s, so its recipes and cost may change. Scan the Auction House again to update them."]
			:format(Doc.Ago(time() - stale)), "small", "TEXT")
	end

	RankEarly(d, route)

	-- Enchanting: while disenchanting still gives points and your bags hold gear to disenchant, that
	-- first (Disenchant.lua's step: how many, about how many points, a Disenchant button).
	local DE = ns.Disenchant
	local dePage = DE and S.line == DE.LINE and not S.linked and DE.Known() and ns.Window and ns.Get("window") == "recipes"
		and function() ns.Window.ShowGather("disenchant") end or nil
	local deskilled = DE and DE.StepCard(d, { page = dePage }) or false

	-- Now: the first step, as a checklist card. Then Up Next: the rest, numbered, each a short card;
	-- a prep step goes under the step it's for, with that step's number.
	local numberOf, n = {}, 0
	for _, s in ipairs(route.steps) do
		if s.kind == "craft" or s.kind == "tool" or s.kind == "rank" then
			n = n + 1
			numberOf[s] = n
		end
	end
	local madeFor = {}     -- step -> { itemID = true } what prep steps right before it make
	for _, s in ipairs(route.steps) do
		if s.kind == "prep" and s.forStep then
			madeFor[s.forStep] = madeFor[s.forStep] or {}
			madeFor[s.forStep][s.item] = true
		end
	end
	local current, headed = nil, false
	for _, s in ipairs(route.steps) do
		local number = s.kind == "prep" and numberOf[s.forStep] or numberOf[s]
		if s.kind == "craft" or s.kind == "tool" or s.kind == "rank" or s.kind == "prep" then
			if not current then
				current = s
				-- (Its light starts under the heading's gap, round the card itself.)
				local top = d.y + 6
				if s.kind == "rank" then
					RankCard(d, s, number)
					d:GlowFrom(top)
				else
					StepCard(d, ctx, s, number, top, staleBy[s], madeFor[s], numberOf, Pages.Gathered(route, s), word)
				end
			else
				if not headed then
					d:Heading(L["Up Next"])
					headed = true
				end
				if s.kind == "prep" then
					PrepCard(d, ctx, s, number)
				elseif s.kind == "craft" or s.kind == "tool" then
					NextCard(d, ctx, s, number, staleBy[s], numberOf, word)
				else
					d:Line(("%d.  "):format(number) .. TrainAt(s), "small", "WARN", 4)
				end
			end
		elseif s.kind == "gap" then
			-- (Nothing in the data gives points there: the route goes on where something does.)
			-- (rare: some do, but under one craft in five: not a step to send anyone on.)
			if s.to and s.to > s.at then
				d:Line((s.rare and L["From %d to %d the recipes in the data give a point less than one craft in five: you'll need one it doesn't know of."]
					or L["From %d to %d no recipe in the data gives points: you'll need one it doesn't know of."]):format(s.at, s.to),
					"small", "WARN", 4)
			else
				d:Line((s.rare and L["Past %d the recipes in the data give a point less than one craft in five."]
					or L["Past %d no recipe in the data gives points yet."]):format(s.at), "small", "OFF", 4)
			end
		end
	end

	-- Your recipes at least as good as the step right now (prices move), rated the route's way
	-- (Plan.AlsoGood): offered, not in the way; none, nothing said. (A prep step: the step it's for.)
	local nowStep = current and (current.kind == "prep" and current.forStep or current) or nil
	local picks = nowStep and nowStep.kind == "craft" and ns.Plan.AlsoGood(nowStep, 3) or {}
	if #picks > 0 then
		d:Heading(L["Also Good Right Now"])
		for _, e in ipairs(picks) do
			local money, ink, _, words = Net(e.perPoint, PointPer(), word)
			d:Row({ left = RecipeName(e.spell), leftInk = "TEXT", right = money,
				rightInk = type(ns.Plan.CostStale(e.spell)) ~= "number" and ink or "OFF",
				sub = words .. " · " .. L["%s chance"]:format(Pct(e.chance)), subInk = "OFF",
				tip = SpellTip(e.spell), onClick = ctx.pick and function() ctx.pick(e.spell) end or nil })
		end
	end
	-- (Enchanting, with no Disenchant step drawn: the way to the Disenchant page.)
	if dePage and not deskilled then
		d:Gap(4)
		d:Row({ icon = DE.ICON, left = L["Disenchant Page"], leftInk = "ACCENT",
			sub = L["What the gear in your bags disenchants into, and what it's worth."], subInk = "TEXT", onClick = dePage })
	end
	d:Gap(6)
	Pages.Prices(d)
end

-- ---------------------------------------------------------------------------------------------
-- Queue
-- ---------------------------------------------------------------------------------------------

local function QueueMenu(row, i)
	local Q = ns.Queue
	local keys = { "up", "down", "remove" }
	local words = { up = L["Move Up"], down = L["Move Down"], remove = L["Remove"] }
	ns.API.Menu(row, keys, words, nil, function(key)
		if key == "up" then Q.Move(i, -1) elseif key == "down" then Q.Move(i, 1) else Q.Remove(i) end
	end, 140, { atCursor = true })
end

function Pages.Queue(d, ctx)
	local Q, Craft = ns.Queue, ns.Craft
	local list = Q.List()
	if #list == 0 then
		d:Line(L["Nothing queued."], "body", "OFF")
		d:Line(L["Queue a recipe from the Recipes tab, or a step of the Leveling Guide."], "small", "OFF")
		return
	end
	local here, at = Q.NextHere()
	local buttons = {}
	if here and ctx.make then
		local can = Craft.Count(here.spell)
		local n = math.min(here.count, can)
		buttons[#buttons + 1] = { text = can > 0 and L["Craft Next: %s x %d"]:format(RecipeName(here.spell), n) or L["Craft Next"],
			off = can < 1 or Craft.Making() ~= nil, onClick = function() Craft.Make(here.spell, n) end }
	end
	buttons[#buttons + 1] = { text = L["Clear"], onClick = function() Q.Clear() end }
	d:Buttons(buttons)
	if here and ctx.make and Craft.Count(here.spell) < 1 then
		d:Line(L["You're short of materials for the next one: see below."], "small", "WARN")
	end
	d:Heading(L["Queued"])
	for i, e in ipairs(list) do
		local mine = e.line == S.line and not S.linked
		local can = mine and Craft.Count(e.spell) or nil
		local sub = ns.Tips and ns.Tips.LineName(e.line) or ""
		if can then sub = sub .. " · " .. L["you can make %d"]:format(can) end
		d:Row({ left = ("%s x %d"):format(RecipeName(e.spell), e.count), leftInk = mine and "VALUE" or "TEXT",
			marked = i == at, sub = sub, subInk = "OFF", rightClick = true,
			tip = function(tip)
				tip:SetSpellByID(e.spell)
				tip:AddLine(" ")
				tip:AddLine(L["Click to see it · right-click to move or remove"], Color("LABEL"))
			end,
			onClick = function(button, row)
				if button == "RightButton" then
					QueueMenu(row, i)
				elseif mine and ctx.pick then
					ctx.pick(e.spell)
				end
			end })
	end
	local needs = Q.Needs()
	local items = {}
	for itemID, n in pairs(needs) do items[#items + 1] = { itemID = itemID, n = n } end
	if #items == 0 then return end
	table.sort(items, function(a, b) return a.n > b.n end)
	d:Heading(L["Materials for the Queue"])
	for _, it in ipairs(items) do MaterialRow(d, it.itemID, it.n, 0) end
end

-- The window's Materials tab: what the route needs, and where it comes from. ctx (the window's):
-- farm(itemID) shows a material's best zones in the detail column, farmItem the one shown there.
function Pages.Materials(d, ctx)
	if not S.linked and Pages.NoData(d) then return end
	local why = NoPlan()
	if why then
		d:Line(why, "small", "OFF")
		return
	end
	Pages.Prices(d)
	local plan = ns.Plan.Peek()
	if not plan then
		if ns.Plan.Working() then d:Line(L["Working out your route..."], "small", "OFF") end
		return
	end
	d:Heading(L["For the Route to %d"]:format(plan.target))
	if (S.skill or 0) >= plan.target then
		d:Line(L["You've reached your target."], "small", "GOOD")
		return
	end
	Pages.Shopping(d, plan, ctx)
end
