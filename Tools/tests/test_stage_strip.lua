-- Stage Materials: the strip (UI/StageStrip.lua) against a stand-in ns.Stage and stand-in banks. What it must do is from
-- CLAUDE_TEAM/STAGE_MATERIALS.md (decisions 9 and 10, the contract of ns.Stage); the English words are the strip's own.
--   T1 every state's words and button, both banks     T2 the press                   T3 the way of a run, its result
--   T4 the small line under it                        T5 the tooltip                 T6 the setting off
--   T7 the bank closes, or fades in late              T8 nothing on the bank's frame T9 a fight
--   T10 where it stands                               T11 long words: nothing cut    T12 without its parts
--   T13 the real words of all seven languages, at the banks' usual widths: no wider than the bank
--   T14 the same at the narrowest bank there is: wider than it if need be, but wholly on the screen
-- The banks are strict: they answer what they are asked, and any call that would change them, or a value put on them, is kept as
-- a fault (Clean). In a fight the same goes for placing, showing or raising the strip.
-- WHAT THIS CAN'T SHOW: how it looks, a font's real widths (six units a letter here), the real banks' own moves, the client's
-- order of events, Shop.lua's Seam and Stack (stood in for). T14 takes it that the client pushes a frame with SetClampedToScreen
-- back onto the screen.
-- "FAULT": a break the case catches.
-- luacheck: no global
local FIGHT = false
local W

local function Bad(what) W.bad[#W.bad + 1] = what end
local function Plain(text) return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- (As test_textfit.lua counts: one a letter, two from U+1100 on, Korean and Chinese.)
local function Letters(text)
	local n = 0
	for c in Plain(text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local a, b = c:byte(1, 2)
		n = n + ((a > 0xE1 or a == 0xE1 and b >= 0x84) and 2 or 1)
	end
	return n
end

InCombatLockdown = function() return FIGHT end
hooksecurefunc = function() Bad("hooksecurefunc") end

-- (As test_stage.lua: a frame can leave its events. The strip is watched in a fight.)
local PLACING = { SetPoint = true, ClearAllPoints = true, SetScale = true, SetFrameStrata = true, SetFrameLevel = true, Show = true }
local function Frame(kind, name, parent)
	local o = NewObj(kind, name, parent)
	function o.UnregisterEvent(self, e) if EVENTS[e] then EVENTS[e][self] = nil end end
	function o.UnregisterAllEvents(self) for _, list in pairs(EVENTS) do list[self] = nil end end
	if name == "DaylightRecipesStageStrip" then
		W.made = W.made + 1
		for method in pairs(PLACING) do
			local real = o[method]
			o[method] = function(self, ...)
				if method == "SetScale" then rawset(self, "drawn", (...)) end
				if FIGHT then Bad(method .. " on the strip in a fight") end
				return real(self, ...)
			end
		end
		function o.SetClampedToScreen(self, on) rawset(self, "clamped", on == true) end
	end
	return o
end

-- A text that measures itself: six units a letter, a line fourteen high, broken at spaces in the width it was given.
local function Text(parent)
	local fs = NewObj("FontString", nil, parent)
	local function Lines(self)
		local out = {}
		for line in (Plain(self:GetText()) .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
		return out
	end
	function fs.GetStringWidth(self)
		local most = 0
		for _, line in ipairs(Lines(self)) do most = math.max(most, 6 * Letters(line)) end
		return most
	end
	function fs.GetStringHeight(self)
		local n = 0
		for _, line in ipairs(Lines(self)) do
			local at = 0
			n = n + 1
			for word in line:gmatch("%S+") do
				local w = 6 * Letters(word)
				if at > 0 and self.w > 0 and at + 6 + w > self.w then n, at = n + 1, 0 end
				at = at + (at > 0 and 6 or 0) + w
			end
		end
		return 14 * n
	end
	return fs
end

-- A bank (or the bag window) at a place, in its own units. Only looked at.
local function Host(name, l, r, b, t, o)
	local at = { l = l, r = r, b = b, t = t, scale = 1, alpha = 1, shown = true, strata = "MEDIUM", level = 5 }
	for k, v in pairs(o or {}) do at[k] = v end
	local READ = {
		IsVisible = function() return at.shown end, IsShown = function() return at.shown end,
		GetEffectiveAlpha = function() return at.alpha end, GetAlpha = function() return at.alpha end,
		GetLeft = function() return at.l end, GetRight = function() return at.r end,
		GetBottom = function() return at.b end, GetTop = function() return at.t end,
		GetWidth = function() return at.r - at.l end, GetHeight = function() return at.t - at.b end,
		GetEffectiveScale = function() return at.scale end, GetScale = function() return at.scale end,
		GetFrameStrata = function() return at.strata end, GetFrameLevel = function() return at.level end,
		GetName = function() return name end, GetParent = function() return UIParent end, GetObjectType = function() return "Frame" end,
		IsForbidden = function() return false end, IsProtected = function() return false, false end,
	}
	local f = setmetatable({}, {
		__index = function(_, key)
			if READ[key] then return READ[key] end
			if type(key) == "string" and key:match("^%u") then return function() Bad(name .. ":" .. key) end end
		end,
		__newindex = function(_, key) Bad(name .. "." .. tostring(key) .. " written") end,
	})
	return f, at
end

local NAMES = { [11] = "Bolt of Linen", [12] = "Coarse Thread", [13] = "Ash", [14] = "Zinc", [15] = "Mint" }
local LONG = "Donaudampfschifffahrtsgesellschaft"

-- o: long (every text a long word more), bank ("daylight", else "game"), host (its place: { l, r, b, t, more }), L (its words), name
-- (every item's, its ID after it).
local function World(o)
	o = o or {}
	if W then
		FIGHT = false
		W.S.state = "closed"
		W.Tell()
		T.run(10)
	end
	local w = { bad = {}, made = 0, presses = 0, listeners = {}, on = {}, placed = {}, settings = { stageMaterials = true }, bank = o.bank or "game" }
	W = w
	DaylightRecipesStageStrip = nil
	CreateFrame = Frame
	local ns = {}
	Bootstrap(ns)
	ns.L = o.L or setmetatable({}, { __index = function(_, key) return o.long and key .. " " .. LONG or key end })
	ns.Get = function(key) return w.settings[key] end
	ns.Doc.Text = Text
	if o.L then
		-- (mocks.lua's button text counts bytes: a Russian letter would be two.)
		local real = ns.API.Button
		ns.API.Button = function(...)
			local b = real(...)
			b.text.GetStringWidth = function(self) return 6 * Letters(self:GetText()) end
			return b
		end
	end
	ns.ItemNameOf = function(item)
		if o.name then return o.name .. item end
		return (NAMES[item] or "Item " .. item) .. (o.long and " " .. LONG or "")
	end
	ns.Doc.ItemName = function(item) return ns.ItemNameOf(item), "icon" end
	ns.me.On = function(event, fn) w.on[event] = fn end
	ns.Tips.Place = function(_, owner) w.placed[#w.placed + 1] = owner end
	ns.Shop = { Seam = function(_, kind) return kind == "daylight" and 1 or 0 end,
		Stack = function(s, level, strata) s:SetFrameStrata(strata) s:SetFrameLevel(level) end }
	ns.API.GetFrame = function(name) return name == "bank" and w.dui or name == "bags" and w.bags or nil end

	local S = { state = "closed" }
	w.S = S
	ns.Stage = {
		State = function() return S.state end,
		Open = function() return S.state ~= "closed" and S.state ~= "notReady" and S.state ~= "off" end,
		Plan = function() return S.plan end,
		Last = function() return S.last end,
		Progress = function() if S.state == "moving" then return S.done, S.all end end,
		Press = function() w.presses = w.presses + 1 return true end,
		OnChange = function(fn) w.listeners[#w.listeners + 1] = fn end,
		Changed = function() end,
	}
	w.Tell = function() for _, fn in ipairs(w.listeners) do fn() end end

	local tip = { lines = {} }
	w.tip = tip
	function tip.SetOwner(self, owner) self.owner, self.lines, self.shown = owner, {}, false end
	function tip.SetText(self, text) self.lines = { Plain(text) } end
	function tip.AddLine(self, text) self.lines[#self.lines + 1] = Plain(text) end
	function tip.AddDoubleLine(self, left, right) self.lines[#self.lines + 1] = Plain(left) .. " = " .. Plain(right) end
	function tip.Show(self) self.shown = true end
	function tip.Hide(self) self.owner, self.shown = nil, false end
	function tip.IsOwned(self, f) return self.owner == f end
	GameTooltip = tip

	local p = o.host or { 800, 1200, 300, 900 }
	local f, at = Host(w.bank == "daylight" and "the Daylight UI bank" or "BankFrame", p[1], p[2], p[3], p[4], p[5])
	w.host, w.at = f, at
	BankFrame = nil
	if w.bank == "daylight" then
		w.dui = f
		-- (The game's own is there too, off the screen, as Daylight UI keeps it.)
		BankFrame, w.other = Host("BankFrame", -5000, -4600, 300, 900)
	else
		BankFrame = f
	end
	if not o.unloaded then
		assert(loadfile(ADDON_ROOT .. "/UI/StageStrip.lua"))("DaylightRecipes", ns)
	end
	w.ns = ns
	return w
end

local function Strip() return rawget(_G, "DaylightRecipesStageStrip") end
local function Shown() local s = Strip() return s ~= nil and s:IsShown() end
local function Line() return Plain(Strip().line:GetText()) end
local function Under() local d = Strip().detail return d:IsShown() and Plain(d:GetText()) or "" end
local function Button() return Strip().main.text:GetText() end
local function Say(state, more)
	local S = W.S
	S.state, S.plan, S.done, S.all = state, nil, nil, nil
	for k, v in pairs(more or {}) do S[k] = v end
	W.Tell()
end
-- A plan of so many stacks each way. more: put over it.
local function Plan(out, back, more)
	local p = { moves = {}, withdraw = {}, deposit = {}, extra = {}, left = {}, freeBags = { before = 5, after = 5 }, freeBank = { before = 5, after = 5 } }
	for i = 1, out + back do
		local kind, item = i <= out and "withdraw" or "deposit", i <= out and 11 or 12
		p.moves[i] = { kind = kind, item = item, count = 20, fromBag = 6, fromSlot = i, toBag = 0, toSlot = i, merge = false, toCount = 0 }
		p[kind][item] = (p[kind][item] or 0) + 20
	end
	for k, v in pairs(more or {}) do p[k] = v end
	return p
end
local function Clean(at)
	at = at and at .. ": " or ""
	T.eq(#W.bad, 0, at .. "nothing forbidden was done: " .. table.concat(W.bad, ", "))
	for _, o in ipairs(ALL) do T.ok(rawget(o, "parent") ~= W.host, at .. "no frame of ours is a child of the bank") end
end
local BOTH = { "game", "daylight" }

-- FAULT: a state without words of its own, or one that leaves the button of the last.
T.case("T1 every state at both banks: its words, its button, on or off", function()
	local ready = { plan = Plan(2, 3) }
	local STATES = {
		{ "notReady", nil, "Reading the Bank", false },
		{ "routes", nil, "Working Out Routes", false },
		{ "ready", ready, "Withdraw 2 · Deposit 3", true },
		{ "combat", nil, "In Combat", false },
		{ "ready", { plan = Plan(0, 1) }, "Deposit 1", true },
		{ "nothing", { plan = Plan(0, 0) }, "Nothing to Move", false },
		{ "ready", { plan = Plan(4, 0) }, "Withdraw 4", true },
		{ "noSpace", { plan = Plan(0, 0, { left = { { item = 11, count = 5, kind = "withdraw", why = "noSpace" } } }) }, "No Space", false },
		{ "moving", { done = 1, all = 5 }, "Moving 1 of 5", true, "Stop" },
		{ "nothing", { plan = Plan(0, 0) }, "Nothing to Move", false },
	}
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		T.ok(not Shown(), bank .. ": nothing before the bank opens")
		for i, s in ipairs(STATES) do
			local at = bank .. ", " .. i .. " " .. s[1]
			Say(s[1], s[2])
			T.run(4)
			T.ok(Shown(), at .. ": on show")
			T.eq(Line(), s[3], at .. ": the line")
			T.eq(Button(), s[5] or "Stage Materials", at .. ": the button's word")
			T.eq(Strip().main:IsEnabled(), s[4], at .. ": the button can be pressed")
			T.eq(Strip().main:IsShown(), true, at .. ": the button is there")
		end
		for _, state in ipairs({ "off", "closed" }) do
			Say("ready", ready)
			T.ok(Shown(), bank .. ": (on show)")
			Say(state)
			T.ok(not Shown(), bank .. ", " .. state .. ": gone")
			T.run(5)
			T.ok(not Shown(), bank .. ", " .. state .. ": and stays gone")
		end
		T.eq(w.made, 1, bank .. ": one strip in all")
		Clean(bank)
	end
end)

-- FAULT: Stop greyed out while it moves; or a press past the setting.
T.case("T2 the press: ready starts, moving stops, any other state does nothing", function()
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		Say("ready", { plan = Plan(1, 1) })
		Strip().main:Click()
		T.eq(w.presses, 1, bank .. ": ready: Stage.Press once")
		Say("moving", { done = 0, all = 2 })
		Strip().main:Click()
		T.eq(w.presses, 2, bank .. ": moving: Stage.Press, which stops it")
		for _, state in ipairs({ "notReady", "routes", "combat", "nothing", "noSpace" }) do
			Say(state, { plan = Plan(0, 0) })
			Strip().main:Click()
			T.eq(w.presses, 2, bank .. ", " .. state .. ": no press")
		end
		-- (Switched off, and not told yet.)
		Say("ready", { plan = Plan(1, 1) })
		w.settings.stageMaterials = false
		Strip().main:Click()
		T.eq(w.presses, 2, bank .. ": the setting off: no press")
		Clean(bank)
	end
end)

-- FAULT: the first result kept; or one of an earlier visit shown again.
T.case("T3 a run on its way, how it ended, and only at this visit", function()
	local w = World()
	Say("ready", { plan = Plan(2, 1) })
	for done = 0, 2 do
		Say("moving", { done = done, all = 3 })
		T.eq(Line(), "Moving " .. done .. " of 3", "after " .. done)
		T.eq(Under(), "", "no result yet")
	end
	local empty = { plan = Plan(0, 0) }
	Say("nothing", { plan = empty.plan, last = { ok = true, done = 3, all = 3, moved = {} } })
	T.eq(Under(), "Moved 3 of 3", "all moved")
	for why, words in pairs({ combat = "In Combat", cursor = "Cursor in Use", changed = "Plan Changed", timeout = "Move Failed", stopped = "Stopped" }) do
		Say("moving", { done = 1, all = 3 })
		T.eq(Under(), "", why .. ": the last result goes as the next run starts")
		Say("ready", { plan = Plan(1, 1), last = { ok = false, why = why, done = 1, all = 3, moved = {} } })
		T.eq(Under(), "Moved 1 of 3 · " .. words, why .. ": why it ended")
		T.eq(Line(), "Withdraw 1 · Deposit 1", why .. ": and the plan again")
	end
	PRINTS = {}
	Say("closed")
	T.eq(#PRINTS, 0, "closed with a result already shown, and no run cut short: no chat line")
	T.run(1)
	Say("nothing", empty)
	T.run(4)
	T.eq(Under(), "", "the next visit: not the last one's result")
	-- (The bank closes in the middle: nobody is left to say it but the chat.)
	Say("moving", { done = 2, all = 5 })
	Say("closed", { last = { ok = false, why = "bankClosed", done = 2, all = 5, moved = {} } })
	T.run(5)
	W.Tell()
	T.eq(#PRINTS, 1, "one chat line")
	T.eq(Plain(PRINTS[1]), "Stage Materials: Moved 2 of 5 · Bank Closed", "its words")
	T.ok(not Shown(), "and no strip")
	Say("nothing", empty)
	T.eq(Under(), "", "not again at the next bank")
	T.eq(#PRINTS, 1, "nor in chat")
	PRINTS = {}
	T.eq(w.made, 1, "one strip in all")
	Clean()
end)

-- FAULT: `left` read as No Space whatever its why; an item named twice.
T.case("T4 the small line: what doesn't fit, what is left out, deposits off", function()
	World()
	local function Left(rows, more)
		local left = {}
		for i, r in ipairs(rows) do left[i] = { item = r[1], count = r[2], kind = r[4] or "withdraw", why = r[3] } end
		local p = Plan(1, 0, more)
		p.left = left
		return { plan = p }
	end
	Say("ready", Left({}))
	T.eq(Under(), "", "nothing left out: no line")
	Say("ready", Left({ { 11, 5, "noSpace" }, { 12, 3, "noSpace", "deposit" } }))
	T.eq(Under(), "Doesn't Fit: Bolt of Linen, Coarse Thread", "no room for two")
	Say("ready", Left({ { 11, 5, "noSpace" }, { 12, 3, "noSpace" }, { 13, 3, "noSpace" }, { 14, 3, "noSpace" }, { 15, 3, "noSpace" }, { 11, 1, "noSpace" } }))
	T.eq(Under(), "Doesn't Fit: Bolt of Linen, Coarse Thread, Ash, +2 More", "five: three named, once each")
	Say("ready", Left({ { 13, 4, "accountBank" }, { 14, 2, "locked" } }))
	T.eq(Under(), "Left Out: Ash, Zinc", "another reason isn't room")
	local both = Left({ { 11, 5, "noSpace" }, { 13, 4, "accountBank" } }, { depositsOff = "routes" })
	both.last = { ok = false, why = "timeout", done = 0, all = 1, moved = {} }
	Say("ready", both)
	T.eq(Under(), "Moved 0 of 1 · Move Failed\nDoesn't Fit: Bolt of Linen\nLeft Out: Ash\nDeposits Off: Route Not Worked Out", "all four, a line each")
	W.S.last = nil
	-- (Only the account bank has it: the state is "nothing", and it is named.)
	local alone = Left({ { 13, 4, "accountBank" } })
	alone.plan.moves = {}
	Say("nothing", alone)
	T.eq(Line() .. " / " .. Under(), "Nothing to Move / Left Out: Ash", "only the account bank has it")
	T.eq(Strip().main:IsEnabled(), false, "and nothing to press for")
	Say("routes")
	T.eq(Under(), "", "while a route is worked out: nothing of the plan before")
	Clean()
end)

-- FAULT: rows in pairs() order; the list without an end; a tooltip that says what was true before.
T.case("T5 the tooltip: what goes each way, the extra, what is left out and why", function()
	local w = World()
	local tip = w.tip
	local function Has(line)
		for i, l in ipairs(tip.lines) do if l == line then return i end end
		return nil
	end
	local plan = Plan(2, 1, { withdraw = { [14] = 40, [13] = 20 }, deposit = { [12] = 7 }, extra = { [14] = 9 },
		left = { { item = 11, count = 5, kind = "withdraw", why = "noSpace" }, { item = 13, count = 4, kind = "withdraw", why = "accountBank" },
			{ item = 15, count = 2, kind = "deposit", why = "locked" } } })
	Say("ready", { plan = plan })
	for what, f in pairs({ ["the strip"] = Strip(), ["the button"] = Strip().main }) do
		f.scripts.OnEnter(f)
		T.ok(tip.shown and tip:IsOwned(f), what .. ": the tooltip is up")
		T.eq(tip.lines[1], "Stage Materials", what .. ": its title")
		T.eq(w.placed[#w.placed], f, what .. ": placed by Tips.Place")
		local order = { "Withdraw 2", "Ash = 20", "Zinc = 40", "Deposit 1", "Coarse Thread = 7", "Withdrawn Beyond Need", "Zinc = 9", "Left Out", "Ash x 4 = In the Account Bank",
			"Bolt of Linen x 5 = No Space", "Mint x 2 = Locked" }
		local last = 1
		for _, line in ipairs(order) do
			local at = Has(line)
			T.ok(at, what .. ": it says '" .. line .. "', in: " .. table.concat(tip.lines, " / "))
			T.ok(at > last, what .. ": '" .. line .. "' in its place")
			last = at
		end
		T.eq(last, #tip.lines, what .. ": and nothing after it")
		T.eq(Has("Deposits Off: Route Not Worked Out"), nil, what .. ": deposits are on")
		f.scripts.OnLeave(f)
		T.ok(not tip.shown, what .. ": gone with the mouse")
	end
	T.ok(Strip().main:GetMotionScriptsWhileDisabled(), "a button that is off still has its tooltip")
	-- (Thirteen items: ten, then the rest as a number.)
	local many = {}
	for i = 101, 113 do many[i] = i end
	local s = Strip()
	s.scripts.OnEnter(s)
	Say("ready", { plan = Plan(3, 0, { withdraw = many, depositsOff = "routes" }) })
	T.ok(Has("Item 101 = 101"), "open while the plan changed: it says the new one")
	T.eq(Has("Zinc = 40"), nil, "and not the old one")
	T.ok(Has("Item 110 = 110") and not Has("Item 111 = 111"), "ten named")
	T.ok(Has("+3 More"), "and three more counted")
	T.ok(Has("Deposits Off: Route Not Worked Out"), "deposits off is said")
	Say("moving", { done = 0, all = 3 })
	T.eq(Has("Item 101 = 101"), nil, "while it moves: no list of what was planned")
	Say("closed")
	T.ok(not tip.shown, "the bank closed: the tooltip goes with the strip")
	-- (Somebody else's tooltip isn't taken away.)
	Say("ready", { plan = plan })
	tip:SetOwner(UIParent)
	tip:Show()
	Say("closed")
	T.ok(tip.shown, "another frame's tooltip stays")
	Clean()
end)

-- FAULT: the setting asked once, at login.
T.case("T6 the setting switched off: gone at once; on: back", function()
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		w.settings.stageMaterials = false
		Say("ready", { plan = Plan(1, 1) })
		T.run(5)
		T.ok(not Shown(), bank .. ": off: no strip, whatever Stage says")
		T.eq(w.made, 0, bank .. ": and none made")
		w.settings.stageMaterials = true
		W.Tell()
		T.ok(Shown(), bank .. ": on: there")
		w.settings.stageMaterials = false
		W.Tell()
		T.ok(not Shown(), bank .. ": off again: gone")
		Fire("GLOBAL_MOUSE_UP", "LeftButton")
		Fire("PLAYER_REGEN_ENABLED")
		T.run(5)
		T.ok(not Shown(), bank .. ": a click and a fight's end don't bring it back")
		Clean(bank)
	end
end)

-- FAULT: a look put off until after the closing brings it back; events heard for good.
T.case("T7 the bank closes: hidden, and nothing listened to; a bank that fades in late gets it", function()
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		-- (Counted against what the runner's own files hear.)
		local function Heard()
			local n = 0
			for _, list in pairs(EVENTS) do for _ in pairs(list) do n = n + 1 end end
			return n
		end
		local before = Heard()
		Say("ready", { plan = Plan(1, 1) })
		T.ok(Shown(), bank .. ": on show")
		T.ok(Heard() > before, bank .. ": (events are heard at the bank)")
		Say("closed")
		w.at.shown = false
		T.ok(not Shown(), bank .. ": gone with the bank, at once")
		T.run(5)
		T.ok(not Shown(), bank .. ": the looks still waiting don't bring it back")
		T.eq(Heard(), before, bank .. ": no event more is heard away from a bank")

		-- (Open, but not to be seen yet; and one that fades out while Stage still says open.)
		w.at.shown, w.at.alpha = true, 0
		Say("ready", { plan = Plan(1, 1) })
		T.run(0.3)
		T.ok(not Shown(), bank .. ": a bank at alpha 0 has no strip")
		w.at.alpha = 1
		T.run(1)
		T.ok(Shown(), bank .. ": a second after it faded in: there")
		w.at.shown = false
		W.Tell()
		T.ok(not Shown(), bank .. ": the window hidden: not left floating")
		Clean(bank)
	end
end)

-- FAULT: HookScript on the bank, SetParent to it, a mark put on it. (Every other case ends in the same look.)
T.case("T8 a whole visit writes nothing to either bank, nor to the bag window", function()
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		w.bags = Host("the bag window", 1300, 1700, 100, 500)
		for _, state in ipairs({ "notReady", "routes", "ready", "moving", "nothing", "noSpace", "combat", "ready" }) do
			Say(state, { plan = Plan(2, 2, { left = { { item = 11, count = 5, kind = "withdraw", why = "noSpace" } } }), done = 1, all = 4 })
			T.run(1)
		end
		w.at.l, w.at.r = 300, 700
		Fire("GLOBAL_MOUSE_UP", "LeftButton")
		Fire("UI_SCALE_CHANGED")
		Fire("DISPLAY_SIZE_CHANGED")
		if w.on.StyleChanged then w.on.StyleChanged() end
		if w.on.SettingChanged then w.on.SettingChanged("general", "scale", 1) end
		T.run(1)
		Strip().scripts.OnEnter(Strip())
		Strip().scripts.OnLeave(Strip())
		T.eq(Strip():GetParent(), UIParent, bank .. ": the strip is UIParent's")
		Say("closed")
		T.run(5)
		Clean(bank)
	end
end)

-- FAULT: Show or SetPoint in a fight, which the client can refuse next to a protected frame.
T.case("T9 a fight: neither placed nor brought up, its words follow; after it, it is there", function()
	for _, bank in ipairs(BOTH) do
		local w = World{ bank = bank }
		FIGHT = true
		Say("combat")
		T.run(5)
		T.ok(not Shown(), bank .. ": opened in a fight: not brought up")
		Clean(bank .. ", opened in a fight")
		FIGHT = false
		w.S.state, w.S.plan = "ready", Plan(1, 1)
		Fire("PLAYER_REGEN_ENABLED")
		T.run(1)
		T.ok(Shown(), bank .. ": the fight over: there")
		T.eq(Line(), "Withdraw 1 · Deposit 1", bank .. ": with what is so now")
		local at = Strip().points[1]
		-- (A fight begins with it on show, and the bank is dragged in it.)
		FIGHT = true
		Say("combat", { last = { ok = false, why = "combat", done = 1, all = 2, moved = {} } })
		T.eq(Line(), "In Combat", bank .. ": in it: the words follow")
		T.eq(Strip().main:IsEnabled(), false, bank .. ": the button is off")
		T.eq(Under(), "Moved 1 of 2 · In Combat", bank .. ": why the run ended")
		local d = Strip().detail
		T.ok(Strip().h >= -d.points[1][5] + d:GetStringHeight(), bank .. ": and the strip is high enough for it")
		w.at.b, w.at.t = 20, 620
		Fire("GLOBAL_MOUSE_UP", "LeftButton")
		T.run(5)
		T.eq(Strip().points[1], at, bank .. ": not placed anew")
		Clean(bank .. ", in a fight")
		FIGHT = false
		w.S.state, w.S.plan = "ready", Plan(1, 1)
		Fire("PLAYER_REGEN_ENABLED")
		T.run(1)
		T.ok(Strip().points[1] ~= at, bank .. ": after it: where the bank is now")
		-- (Closed in a fight: it goes. Hiding a frame that isn't protected is no placing.)
		FIGHT = true
		Say("closed")
		T.ok(not Shown(), bank .. ": closed in a fight: gone")
		Clean(bank .. ", closed in a fight")
	end
end)

-- The strip's edges in the bank's units: left, right, bottom, top.
local function Rect()
	local s = Strip()
	T.eq(#s.points, 1, "(one anchor)")
	local p = s.points[1]
	local h = p[2]
	local x = (p[3]:find("RIGHT") and h:GetRight() or h:GetLeft()) + (p[4] or 0)
	local y = (p[3]:find("TOP") and h:GetTop() or h:GetBottom()) + (p[5] or 0)
	local l = p[1]:find("RIGHT") and x - s.w or x
	local b = p[1]:find("TOP") and y - s.h or y
	return l, l + s.w, b, b + s.h
end
local function Side(seam)
	local l, r, b, t = Rect()
	local h = W.at
	seam = seam + 0.01   -- (sums of fractions)
	if t <= h.b + seam then return "below" end
	if b >= h.t - seam then return "above" end
	if l >= h.r - seam then return "right" end
	if r <= h.l + seam then return "left" end
	return "on it"
end

-- FAULT: the page tabs at the right of the game's bank covered; a strip half off the screen.
T.case("T10 under the bank's bottom right corner, else beside or over it: never on it, never off the screen", function()
	local SCREEN = { 1920, 1080 }
	local PLACES = {
		-- where the bank is, then the side at the game's bank and at Daylight UI's
		{ "in the middle", { 800, 1200, 300, 900 }, "below", "below" },
		{ "at the bottom", { 800, 1200, 5, 605 }, "left", "right" },
		{ "at the bottom, on the right", { 1500, 1910, 5, 605 }, "left", "left" },
		{ "at the bottom, on the left", { 5, 405, 5, 605 }, "above", "right" },
		{ "as wide as the screen, at the bottom", { 5, 1915, 5, 605 }, "above", "above" },
	}
	for i, bank in ipairs(BOTH) do
		local seam = bank == "daylight" and 1 or 0
		for _, scale in ipairs({ 1, 0.8 }) do
			for _, p in ipairs(PLACES) do
				local at = bank .. ", " .. p[1] .. ", scale " .. scale
				-- (The same place on the screen, in the bank's own units.)
				local h = {}
				for k = 1, 4 do h[k] = p[2][k] / scale end
				h[5] = { scale = scale }
				World{ bank = bank, host = h }
				Say("ready", { plan = Plan(1, 1) })
				T.run(4)
				T.ok(Shown(), at .. ": on show")
				T.eq(Strip().points[1][2], W.host, at .. ": hangs from this bank")
				T.eq(Side(seam), p[2 + i], at .. ": the side")
				local l, r, b, t = Rect()
				T.ok(l * scale >= -1 and b * scale >= -1 and r * scale <= SCREEN[1] + 1 and t * scale <= SCREEN[2] + 1, at .. ": on the screen")
				if p[2 + i] == "below" then T.ok(math.abs(r - W.at.r) < 0.01 and math.abs(t - W.at.b - seam) < 0.01, at .. ": at the bottom right corner") end
				T.ok(math.abs(Strip().drawn - scale) < 0.001, at .. ": as large as the bank")
				Clean(at)
			end
		end
	end

	-- (No room anywhere: out of sight, until the bank is moved.)
	local w = World{ bank = "daylight", host = { 0, 1920, 0, 1080 } }
	Say("ready", { plan = Plan(1, 1) })
	T.run(4)
	T.ok(not Shown(), "a bank over the whole screen: no strip on it")
	w.at.l, w.at.r, w.at.b, w.at.t = 800, 1200, 300, 900
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	T.run(1)
	T.ok(Shown() and Side(1) == "below", "moved away: there")

	-- (Clear of Daylight UI's bag window while one side is free.)
	w.bags = Host("the bag window", 700, 1300, 100, 299)
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	T.run(1)
	T.eq(Side(1), "right", "the bag window is under the bank")
	w.bags = Host("the bag window", 0, 1920, 0, 1080)
	Fire("GLOBAL_MOUSE_UP", "LeftButton")
	T.run(1)
	T.eq(Side(1), "below", "the bag window is everywhere: under the bank all the same")
	T.ok(Strip().strata ~= "MEDIUM" or Strip().level > w.at.level, "over the bank's own layer")
	Clean()

	-- (Daylight UI's goes before the game's; with it closed, the game's gets the strip.)
	w = World{ bank = "daylight" }
	w.other.l, w.other.r = 100, 500
	Say("ready", { plan = Plan(1, 1) })
	T.eq(Strip().points[1][2], w.dui, "both on the screen: Daylight UI's")
	w.at.shown = false
	T.run(4)
	W.Tell()
	T.ok(Shown() and Strip().points[1][2] == BankFrame, "only the game's: that one")
	Clean()
end)

-- FAULT: a width fixed for the English words; the small line's second row under the strip's edge.
T.case("T11 every text a long word longer: nothing cut, nothing over another, nothing outside", function()
	local left = {}
	for i = 11, 15 do left[#left + 1] = { item = i, count = 5, kind = "withdraw", why = "noSpace" } end
	left[#left + 1] = { item = 13, count = 1, kind = "withdraw", why = "accountBank" }
	local STATES = {
		{ "notReady" }, { "routes" }, { "combat" },
		{ "nothing", { plan = Plan(0, 0) } },
		{ "noSpace", { plan = Plan(0, 0, { left = left }) } },
		{ "ready", { plan = Plan(12, 34) } },
		{ "ready", { plan = Plan(12, 34, { left = left, depositsOff = "routes" }), last = { ok = false, why = "timeout", done = 10, all = 46, moved = {} } } },
		{ "moving", { done = 10, all = 46 } },
	}
	-- (A box: left, right, bottom, top from the strip's top left corner.)
	local function Inside(box, s, what)
		T.ok(box[1] >= 0 and box[2] <= s.w and box[3] >= -s.h and box[4] <= 0,
			("%s is inside the strip (%d to %d of %d wide, down to %d of %d)"):format(what, box[1], box[2], s.w, -box[3], s.h))
	end
	local function Apart(a, b) return a[2] <= b[1] or b[2] <= a[1] or a[4] <= b[3] or b[4] <= a[3] end
	for _, long in ipairs({ false, true }) do
		for _, bank in ipairs(BOTH) do
			for _, wide in ipairs({ 300, 420, 700 }) do
				World{ bank = bank, long = long, host = { 900, 900 + wide, 400, 900 } }
				for i, state in ipairs(STATES) do
					W.S.last = nil
					Say(state[1], state[2])
					T.run(4)
					local at = ("%s, %d wide, %s%d %s: "):format(bank, wide, long and "long, " or "", i, state[1])
					T.ok(Shown(), at .. "on show")
					local s = Strip()
					local line, main, d = s.line, s.main, s.detail
					local lp, mp = line.points[1], main.points[1]
					T.eq(lp[1] .. " " .. lp[3] .. " " .. mp[1] .. " " .. mp[3], "LEFT TOPLEFT RIGHT TOPRIGHT", at .. "(the anchors this case can read)")
					local lb = { lp[4], lp[4] + line:GetStringWidth(), lp[5] - 7, lp[5] + 7 }
					local mb = { s.w + mp[4] - main.w, s.w + mp[4], mp[5] - 12, mp[5] + 12 }
					T.eq(line.w, 0, at .. "the line has no width of its own to be cut at")
					Inside(lb, s, at .. "the line")
					Inside(mb, s, at .. "the button")
					T.ok(Apart(lb, mb), at .. "the line and the button don't lie over each other")
					T.ok(main.text:GetStringWidth() + 16 <= main.w, at .. "the button's word fits it")
					if long then T.ok(line:GetText():find(LONG, 1, true) and Button():find(LONG, 1, true), at .. "(the long words are in it)") end
					if d:IsShown() then
						local dp = d.points[1]
						T.eq(dp[1] .. " " .. dp[3], "TOPLEFT TOPLEFT", at .. "(the small line's anchor)")
						local db = { dp[4], dp[4] + d.w, dp[5] - d:GetStringHeight(), dp[5] }
						Inside(db, s, at .. "the small line, all its rows")
						T.ok(Apart(db, lb) and Apart(db, mb), at .. "the small line is clear of both")
						for word in Plain(d:GetText()):gmatch("%S+") do
							T.ok(6 * Letters(word) <= d.w, at .. "'" .. word .. "' fits a row of the small line")
						end
					end
				end
				Clean(bank .. ", " .. wide)
			end
		end
	end
	-- (The button keeps its width as a run starts and ends, so it doesn't jump from under the mouse.)
	World()
	Say("ready", { plan = Plan(1, 1) })
	local was = Strip().main.w
	Say("moving", { done = 0, all = 2 })
	T.eq(Strip().main.w, was, "Stop is as wide as Stage Materials")
end)

-- FAULT: an error at login when a part of it isn't there.
T.case("T12 without ns.Stage, ns.Shop, Daylight UI's bank call or any bank: no error, no strip or a plain one", function()
	local w = World{ unloaded = true }
	local load = assert(loadfile(ADDON_ROOT .. "/UI/StageStrip.lua"))
	local stage, shop = w.ns.Stage, w.ns.Shop
	w.ns.Stage = nil
	load("DaylightRecipes", w.ns)
	T.eq(#w.listeners + w.made, 0, "no Stage: nothing is made")
	w.ns.Stage, w.ns.Shop, w.ns.API.GetFrame = stage, nil, nil
	assert(loadfile(ADDON_ROOT .. "/UI/StageStrip.lua"))("DaylightRecipes", w.ns)
	BankFrame = nil
	Say("ready", { plan = Plan(1, 1) })
	T.run(5)
	T.ok(not Shown(), "no bank window at all: no strip")
	BankFrame = w.host
	W.Tell()
	T.ok(Shown() and Side(0) == "below", "no Shop.lua and no GetFrame: the strip under the game's bank")
	w.ns.Shop = shop
	Clean()
end)

-- ---- the real words, in every language ------------------------------------------------------------------------------------------------

-- HOW WIDE A BANK IS, in its own units (the strip is drawn at its scale). GD: the client's export 1.60.1.71542, interface/addons/
-- blizzard_uipanels_game; DUI: the installed Daylight UI's DaylightUI_Bags.
--   the game's: 480. Its panel's own width (GD camelot/bankframe.xml:92), given to the window as its slots are laid out
--     (GD mainline/bankframetemplates.lua:1115). Until then the template's 738 (GD mainline/bankframetemplates.xml:668).
--   Daylight UI's, as it comes: 540. 14 columns of 35 with 2 between (DUI Defaults.lua:55, Layout.lua:849) = 516, 10 at each side
--     (Window.lua:16, 1501), 4 more in its Shelf view (Layout.lua:240, Window.lua:1030).
--   Daylight UI's, the player's own: not to be known here. The least its sliders give is 164: 6 columns of 24 with none between
--     (DUI Options.lua:377-381), in its Grid view (Layout.lua:1695).
local GAME_WIDE, DUI_WIDE, DUI_LEAST = 480, 540, 164

local LANGS = { "enUS", "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }
local MANY = 188                          -- stacks each way: three digits
local HASH = "########## ########## #"    -- an item's name in no language, no letter in it

-- The words of one language, as the game loads them (Locales.lua, then its file): L, and every key asked for.
local function Words(lang)
	local wasLocale, wasDUI = rawget(_G, "GetLocale"), rawget(_G, "DaylightUI")
	GetLocale = function() return lang end
	DaylightUI = nil
	local ns = { Locale = GloweyLocale.api }
	assert(loadfile(ADDON_ROOT .. "/Locales/Locales.lua"))("DaylightRecipes", ns)
	if lang ~= "enUS" then assert(loadfile(ADDON_ROOT .. "/Locales/" .. lang .. ".lua"))("DaylightRecipes", ns) end
	GetLocale, DaylightUI = wasLocale, wasDUI
	T.eq(ns.LOCALE, lang, "(" .. lang .. ": loaded in that language)")
	local asked = {}
	return setmetatable({}, { __index = function(_, key)
		asked[key] = true
		return ns.L[key]
	end }), asked
end

-- Every state with every result and reason: { name, state, more }.
local function Everything()
	local items, left = {}, {}
	for i = 101, 113 do items[i] = 20000 end
	for i, why in ipairs({ "noSpace", "noSpace", "noSpace", "noSpace", "noSpace", "locked", "locked", "locked", "accountBank", "accountBank", "accountBank" }) do
		left[i] = { item = 200 + i, count = 20000, kind = i % 2 == 0 and "deposit" or "withdraw", why = why }
	end
	local function Full(out, back) return Plan(out, back, { withdraw = items, deposit = items, extra = items, left = left, depositsOff = "routes" }) end
	local list = { { "notReady", "notReady" }, { "routes", "routes" }, { "combat", "combat" }, { "moving", "moving", { done = MANY, all = 2 * MANY } } }
	local PLANS = {
		{ "ready", "ready", Plan(MANY, MANY) }, { "ready, withdraw only", "ready", Plan(MANY, 0) }, { "ready, deposit only", "ready", Plan(0, MANY) },
		{ "ready, all left out", "ready", Full(MANY, MANY) },
		{ "nothing", "nothing", Plan(0, 0) }, { "nothing, all left out", "nothing", Full(0, 0) }, { "noSpace", "noSpace", Full(0, 0) },
	}
	for _, p in ipairs(PLANS) do list[#list + 1] = { p[1], p[2], { plan = p[3] } } end
	for _, p in ipairs({ { "routes", "routes" }, { "combat", "combat" }, PLANS[4], PLANS[6], PLANS[7] }) do
		for _, why in ipairs({ "ok", "bankClosed", "combat", "cursor", "changed", "timeout", "stopped" }) do
			list[#list + 1] = { p[1] .. ", result " .. why, p[2], { plan = p[3],
				last = { ok = why == "ok", why = why ~= "ok" and why or nil, done = why == "ok" and 2 * MANY or MANY, all = 2 * MANY, moved = {} } } }
		end
	end
	return list
end

-- Where the strip ends up at scale 1: Rect, pushed back onto the screen when it is clamped to it.
local function Landed()
	local l, r, b, t = Rect()
	if Strip().clamped then
		local x = l < 0 and -l or r > UIParent.w and UIParent.w - r or 0
		local y = b < 0 and -b or t > UIParent.h and UIParent.h - t or 0
		l, r, b, t = l + x, r + x, b + y, t + y
	end
	return l, r, b, t
end

-- Draws all of it in all languages at these banks ({ kind, width, left edge (else 900), wider = the strip may be wider than the
-- bank }). What fails: "language, state: what", each once.
local function Failures(banks)
	local out, had = {}, {}
	local function Fail(lang, state, what)
		local line = lang .. ", " .. state .. ": " .. what
		if not had[line] then had[line] = true out[#out + 1] = line end
	end
	local english = {}                    -- bank and state -> place -> its English text
	for _, lang in ipairs(LANGS) do
		for _, bank in ipairs(banks) do
			local L, asked = Words(lang)
			local wide, from = bank[2], bank[3] or 900
			local w = World{ bank = bank[1], host = { from, from + wide, 500, 1000 }, L = L, name = HASH }
			local at = wide .. " wide (" .. bank[1] .. ")"
			local loose                     -- the widest tooltip row that doesn't wrap
			local add, double = w.tip.AddLine, w.tip.AddDoubleLine
			function w.tip.AddLine(self, text, _r, _g, _b, wrap)
				add(self, text)
				if not wrap then loose = math.max(loose, 6 * Letters(text)) end
			end
			function w.tip.AddDoubleLine(self, a, b)
				double(self, a, b)
				loose = math.max(loose, 6 * Letters(a) + 6 * Letters(b))
			end
			-- One of its texts with its numbers in it; nil (and said) when the language's line doesn't take them.
			local function Said(state, key, ...)
				local ok, text = pcall(string.format, L[key], ...)
				for i = 1, select("#", ...) do ok = ok and text:find(tostring((select(i, ...))), 1, true) ~= nil end
				if ok then return text end
				Fail(lang, state, "its line for '" .. key .. "' doesn't take the numbers")
			end
			for _, s in ipairs(Everything()) do
				local name, shown = s[1], {}
				w.S.last = nil
				local ok, err = pcall(Say, s[2], s[3])
				if not ok then
					Fail(lang, name, "an error: " .. tostring(err))
				elseif not Shown() then
					Fail(lang, name, "no strip at " .. at)
				else
					local strip = Strip()
					shown.line, shown.button = Line(), Button()
					local row = 0
					for text in (Under() .. "\n"):gmatch("(.-)\n") do
						row = row + 1
						shown["small line " .. row] = text
					end
					if not bank.wider and strip.w > wide then Fail(lang, name, ("the strip is %d wide at a bank %s"):format(strip.w, at)) end
					local l, r, b, t = Landed()
					local h = w.at
					if l < -0.01 or b < -0.01 or r > UIParent.w + 0.01 or t > UIParent.h + 0.01 then
						Fail(lang, name, ("off the screen (%d to %d, %d to %d) at a bank %s from %d"):format(l, r, b, t, at, from))
					end
					if math.min(r, h.r) - math.max(l, h.l) > 1.01 and math.min(t, h.t) - math.max(b, h.b) > 1.01 then
						Fail(lang, name, ("on the bank, %s from %d"):format(at, from))
					end
					if strip.main.text:GetStringWidth() + 16 > strip.main.w then Fail(lang, name, "'" .. shown.button .. "' doesn't fit the button") end
					if strip.line.w > 0 and strip.line:GetStringWidth() > strip.line.w then Fail(lang, name, "the line is cut: " .. shown.line) end
					-- (The line, the button and the small line inside the strip and clear of each other: T11's anchors.)
					local lp, mp, small = strip.line.points[1], strip.main.points[1], strip.detail
					local lineEnd, buttonAt = lp[4] + strip.line:GetStringWidth(), strip.w + mp[4] - strip.main.w
					if lineEnd > strip.w then Fail(lang, name, "the line runs out of the strip: " .. shown.line) end
					if buttonAt < 0 then Fail(lang, name, "the button runs out of the strip") end
					if math.abs(lp[5] - mp[5]) < 19 and lineEnd > buttonAt then Fail(lang, name, "the line runs under the button: " .. shown.line) end
					if small:IsShown() then
						local dp = small.points[1]
						if dp[4] + small.w > strip.w or small:GetStringHeight() - dp[5] > strip.h then Fail(lang, name, "the small line runs out of the strip") end
						for word in Under():gmatch("%S+") do
							if 6 * Letters(word) > small.w then Fail(lang, name, "a word is wider than the small line: " .. word) end
						end
					end

					-- The tooltip. The strip fills it in a pcall: an error there cuts off all that follows, and says nothing. No file has
					-- a width at which the game's tooltip cuts a row: the screen's is the only one known.
					loose = 0
					strip.scripts.OnEnter(strip)
					local lines = w.tip.lines
					local want = { Said(name, "Stage Materials"), (Said(name, "Withdraws what the routes and the queue need. Deposits crafting materials with no planned use. Moves and counts whole stacks.")) }
					local plan = s[3] and s[3].plan
					if plan and (s[2] == "ready" or s[2] == "nothing" or s[2] == "noSpace") then
						local stacks = { withdraw = 0, deposit = 0 }
						for _, m in ipairs(plan.moves) do stacks[m.kind] = stacks[m.kind] + 1 end
						if plan.depositsOff then want[#want + 1] = Said(name, "Deposits Off: Route Not Worked Out") end
						if next(plan.withdraw) then want[#want + 1] = Said(name, "Withdraw %s", stacks.withdraw) end
						if next(plan.deposit) then want[#want + 1] = Said(name, "Deposit %s", stacks.deposit) end
						if next(plan.extra) then
							want[#want + 1] = Said(name, "Withdrawn Beyond Need")
							want[#want + 1] = Said(name, "+%d More", 3)
						end
						if plan.left[1] then
							want[#want + 1] = Said(name, "Left Out")
							for _, key in ipairs({ "No Space", "Locked", "In the Account Bank" }) do want[#want + 1] = Said(name, key) end
						end
					end
					for _, text in ipairs(want) do
						local found = false
						for _, line in ipairs(lines) do found = found or line:find(text, 1, true) ~= nil end
						if not found then Fail(lang, name, "the tooltip is cut, without '" .. text .. "'") end
					end
					if loose > UIParent.w then Fail(lang, name, "a tooltip row is wider than the screen: " .. loose) end
					for i, text in ipairs(lines) do shown["tooltip row " .. i] = text end
					strip.scripts.OnLeave(strip)

					-- English in another language: the same text at the same place, or a key without a line of its own.
					local key = bank[1] .. wide .. name
					if lang == "enUS" then
						english[key] = shown
					else
						for place, text in pairs(shown) do
							if text == (english[key] or {})[place] and text:find("%a") then Fail(lang, name, "English, the " .. place .. ": " .. text) end
							for k in pairs(asked) do
								local piece = ""
								for part in (k:gsub("%%[sd]", "\n") .. "\n"):gmatch("(.-)\n") do if #part > #piece then piece = part end end
								if L[k] == k and piece:find("%a") and text:find(piece, 1, true) then Fail(lang, name, "English, the " .. place .. ": " .. k) end
							end
						end
					end
				end
			end
			-- (The closing bank's result has the chat alone.)
			PRINTS = {}
			Say("moving", { done = MANY, all = 2 * MANY })
			Say("closed", { last = { ok = false, why = "bankClosed", done = MANY, all = 2 * MANY, moved = {} } })
			local chat = Plain(PRINTS[1])
			if #PRINTS ~= 1 then Fail(lang, "closed", #PRINTS .. " chat lines, not one") end
			if lang == "enUS" then english.chat = chat elseif chat == english.chat then Fail(lang, "closed", "English, the chat line: " .. chat) end
			PRINTS = {}
			Clean(lang .. ", " .. at)
		end
	end
	return out
end
local function None(banks)
	local out = Failures(banks)
	table.sort(out)
	T.eq(#out .. " fail\n" .. table.concat(out, "\n"), "0 fail\n", "every language, every state")
end

-- FAULT: a language's file without one of the lines; "Withdraw %s" translated without its %s; words that push the strip past the bank.
T.case("T13 the six languages and English, every state, result and reason: no wider than the bank, nothing cut, nothing in English", function()
	None{ { "game", GAME_WIDE }, { "daylight", DUI_WIDE } }
end)

-- (Apart from T13: only a player who set Daylight UI's bank as narrow as it goes has this one. DDS-01's ruling, 2026-12-26: narrower
-- than its words need, the strip may be wider than the bank.)
-- FAULT: the strip hung from the right corner of a narrow bank at the screen's left edge, and not clamped to the screen.
T.case("T14 the narrowest bank Daylight UI's sliders give, at the left edge, the right edge and in the middle: wholly on the screen, nothing cut, nothing in English", function()
	local right = UIParent.w - DUI_LEAST
	None{ { "daylight", DUI_LEAST, 0, wider = true }, { "daylight", DUI_LEAST, right, wider = true }, { "daylight", DUI_LEAST, right / 2, wider = true } }
end)

return T.done()
