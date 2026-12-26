-- Glowey's Recipes: Card Look's Recipes, Queue and Specialization tabs, both styles (the one open: ns.Win.tab; the
-- contract is Modules/Look.lua's). Recipes: the window's own list and the recipe's page beside it, as today. Queue: a card
-- an entry with its count, and what the queue takes beside them. Specialization: the page's own rows across the frame.
--   LookBook.Draw(left, right, ctx, bold)    left is nil on Recipes: the window's own list is there
local _, ns = ...
if not ns.ok then return end

local L = ns.L
local LookBook = { Tabs = { recipes = true, queue = true, spec = true } }
ns.LookBook = LookBook

function LookBook.Columns(tab) return tab == "spec" and ns.Look.WIDE or ns.Look.LEFT end

local function Money(copper) return ns.Calc.Money(copper) end

-- ---------------------------------------------------------------------------------------------
-- The queue (Pages.Queue's words, presses and rules)
-- ---------------------------------------------------------------------------------------------

local function LineName(line) return ns.Tips and ns.Tips.LineName(line) or L["Profession"] end

-- (The entry, not its place: a craft that ends while the menu is open moves the places.)
local function MoveMenu(card, e, view)
	local Q = ns.Queue
	ns.API.Menu(card, { "up", "down", "remove" }, { up = L["Move Up"], down = L["Move Down"], remove = L["Remove"] }, nil, function(key)
		if not Q.Place(e) then return end
		if key == "up" then Q.Move(e, -1, view) elseif key == "down" then Q.Move(e, 1, view) else Q.Remove(e) end
	end, 140, { atCursor = true })
end

-- Whose entries show, and what is queued and not on show.
local function Picker(d, ctx, view)
	local Q, S = ns.Queue, ns.state
	local lines, count = Q.Lines()
	local keys, values = {}, {}
	local function Put(line)
		local key = line and tostring(line)
		if not key or values[key] then return end
		keys[#keys + 1] = key
		values[key] = ("%s (%d)"):format(LineName(line), count[line] or 0)
	end
	Put(not S.linked and S.line or nil)
	Put(view)
	for _, line in ipairs(lines) do Put(line) end
	keys[#keys + 1] = "all"
	values.all = ("%s (%d)"):format(L["All Professions"], #Q.Of(nil))
	d:Pickers({ { label = L["Profession"], keys = keys, values = values, current = view and tostring(view) or "all",
		onPick = function(key)
			Q.SetView(tonumber(key) or "all")
			ctx.redraw()
		end } })
	local hidden = {}
	for _, line in ipairs(view and lines or {}) do
		if line ~= view then hidden[#hidden + 1] = ("%s (%d)"):format(LineName(line), count[line]) end
	end
	if hidden[1] then
		d:Line(L["Also Queued: %s"]:format(table.concat(hidden, " · ")), "small", "LABEL")
		d:Line(L["Vendor and Auction House lists cover every profession."], "small", "OFF")
	end
end

-- Craft Next, the way to another profession, Clear; then why Craft Next is off.
local function Buttons(d, ctx, view, list, here)
	local Q, Craft, S, Win = ns.Queue, ns.Craft, ns.state, ns.Window
	local buttons = {}
	local can = here and ctx.make and Craft.Count(here.spell) or 0
	if here and ctx.make then
		buttons[1] = { text = can > 0 and L["Craft Next: %s x %d"]:format(ns.Doc.RecipeName(here.spell), Craft.Will(here.spell, here.count, nil, here))
			or L["Craft Next"], off = can < 1 or Craft.Making() ~= nil, onClick = function()
				-- (Its count now, not the one drawn.)
				if Q.Place(here) then Craft.Make(here.spell, here.count, nil, here) end
			end }
	end
	if view and list[1] and (S.linked or view ~= S.line) and ctx.make and Win and Win.OpenProfession then
		buttons[#buttons + 1] = { text = L["Open %s"]:format(LineName(view)),
			secure = Win.OpenAttrs and function() return Win.OpenAttrs(view) end or nil,
			onClick = function() Win.OpenProfession(view) end }
	end
	if list[1] then
		buttons[#buttons + 1] = { text = view and L["Clear %s"]:format(LineName(view)) or L["Clear All"], onClick = function() Q.Clear(view) end }
	end
	if buttons[1] then d:Buttons(buttons) end
	if here and ctx.make and can < 1 then
		local learn = ns.Pages.LearnWord(here.spell)
		-- (The materials are beside the entries here, not below.)
		d:Line(("%s · %s"):format(ns.Doc.RecipeName(here.spell), learn or L["Materials Needed"]), "small", "WARN")
	end
end

local function EntryCard(d, ctx, e, view, next_)
	local Q, S = ns.Queue, ns.state
	local line = Q.LineOf(e)
	local mine = line == S.line and not S.linked
	local can = mine and ns.Craft.Count(e.spell) or nil
	local route = type(e.route) == "table" and e.route or nil
	local name, icon = ns.LookViews.Recipe(e.spell, d)
	local sub = not view and LineName(line) or nil
	if can then sub = (sub and sub .. " · " or "") .. (can < 1 and ns.Pages.LearnWord(e.spell) or L["Can Make %d"]:format(can)) end
	local buttons = {}
	-- (A route's entry: the route owns its count.)
	if not route then
		buttons[1] = { text = "-", key = e, off = e.count <= 1, onClick = function() Q.SetCount(e, e.count - 1) end }
		buttons[2] = { text = tostring(e.count), key = e, off = true }
		buttons[3] = { text = "+", key = e, onClick = function() Q.SetCount(e, e.count + 1) end }
	end
	buttons[#buttons + 1] = { text = L["Remove"], key = e, onClick = function() if Q.Place(e) then Q.Remove(e) end end }
	-- (key: the entry itself, as its buttons have: two entries may be for one recipe.)
	ns.Cards.Card(d, { key = e, icon = icon, title = name, titleInk = mine and "VALUE" or "TEXT",
		right = route and route.more and L["Make %d More"]:format(e.count) or "x " .. e.count,
		sub = sub, subInk = "LABEL", picked = e == next_, buttons = buttons, rightClick = true,
		tip = function(tip)
			tip:SetSpellByID(e.spell)
			tip:AddLine(" ")
			tip:AddLine(L["Click: See It · Right-click: Move or Remove"], ns.Doc.Color("LABEL"))
		end,
		onClick = function(button, card)
			if button == "RightButton" then
				MoveMenu(card, e, view)
			elseif mine and ctx.pick then
				ctx.pick(e.spell, e)
			end
		end })
end

-- What the queue takes and costs, on the right.
local function Costs(d, view, list)
	d:Row({ left = L["Total Crafts"], leftInk = "LABEL", right = tostring(ns.LookViews.Crafts(list)) })
	local heading = view and L["Materials for %s"]:format(LineName(view)) or L["Materials for the Queue"]
	-- (The Materials tab has the open profession's part.)
	if view and view == ns.state.line and not ns.state.linked then
		d:Gap(6)
		ns.Cards.Strip(d, { title = heading, px = 12, ink = "LABEL", link = { text = L["Check Materials"], key = "link:check", onClick = function()
			ns.Look.Memory().from = "queue"
			ns.Window.SetTab("materials")
		end } })
	else
		d:Heading(heading)
	end
	local mats = ns.LookViews.Materials(view, nil, "queue")
	if mats then
		for _, m in ipairs(mats.list) do
			local name, icon = ns.Doc.ItemName(m.itemID, d)
			-- (A ground each, 3 apart: Development/Design/queue-rows.md.)
			ns.Cards.Material(d, { icon = icon, title = m.place and name .. " · " .. m.place or name,
				right = ("%d / %d"):format(m.held, m.need), rightInk = m.done and "GOOD" or "WARN", parts = m.parts,
				partsInk = m.done and "TEXT" or "WARN", tip = ns.Doc.ItemTip(m.itemID), wash = true, gap = 3 })
		end
		local t = mats.total
		if t.any then
			d:Gap(3)
			d:Rule()
			d:Row({ left = t.label, leftInk = "LABEL", right = t.copper and Money(t.copper) or L["No Price Yet"], rightInk = not t.copper and "WARN" or nil })
		end
	else
		-- (Before the holdings are known: what it takes, without prices.)
		local needs, ids = view and (ns.Queue.NeedsByLine()[view] or {}) or ns.Queue.Needs(), {}
		for id in pairs(needs) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, id in ipairs(ids) do ns.Pages.MaterialRow(d, id, needs[id], 0, true) end
	end
	d:Gap(6)
	ns.Pages.Prices(d)
end

local function Queue(left, right, ctx)
	local Q = ns.Queue
	local gone = Q.Unlearned()
	if Q.Count() - #gone <= 0 then
		left:Line(L["Nothing queued."], "body", "OFF")
		if not gone[1] then left:Line(L["Queue a recipe from the Recipes tab."], "small", "OFF") end
		ns.Pages.UnlearnedRows(left, gone)
		left:Gap(6)
		ns.Pages.Prices(left)
		return
	end
	local view = Q.View()
	local list = Q.Of(view)
	local here = Q.NextHere()
	if view and view ~= ns.state.line then here = nil end
	Picker(left, ctx, view)
	Buttons(left, ctx, view, list, here)
	if list[1] then
		-- (Pop Out List at the right end of the heading's line: PinnedList.lua. It adds no height.)
		if ns.PinnedList then ns.PinnedList.Button(left, left.y + 6) end
		left:Heading(L["Queued"])
		for _, it in ipairs(list) do EntryCard(left, ctx, it[1], view, here) end
		if right then Costs(right, view, list) end
	else
		left:Line(L["Nothing queued for %s."]:format(LineName(view)), "body", "OFF")
		if right then ns.Pages.Prices(right) end
	end
	ns.Pages.UnlearnedRows(left, gone)
end

function LookBook.Draw(left, right, ctx)
	local tab = ns.Win.tab
	if tab == "recipes" then
		if right then ns.WinList.DetailPage(right) end
	elseif tab == "queue" then
		Queue(left, right, ctx)
	else
		ns.RoutePage.Parts.Spec(left, ns.state.line, ctx)
	end
end
