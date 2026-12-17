-- A page's plain buttons show their tooltip, an off one's too (why it is off): Doc.lua D:Buttons.
-- Owner report 2026-12-17: the Route tab's grayed Take Pattern said nothing, so the pattern in the
-- bank went unseen. Its tip was handed only to SecureOver, which shows secure buttons' tips alone.
-- luacheck: globals ADDON_ROOT GameTooltip wipe
-- luacheck: read globals T NS UIParent CreateFrame
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local lines, owner = {}, nil
GameTooltip = { SetOwner = function(_, o) owner = o end, Show = function() end, Hide = function() owner = nil end,
	IsOwned = function(_, o) return owner == o end, SetText = function(_, x) lines[#lines + 1] = x end,
	AddLine = function(_, x) lines[#lines + 1] = x end }
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end

local ns = NS
load("SecureOver.lua", ns)
load("Doc.lua", ns)
local d = ns.Doc.New(CreateFrame("Frame", nil, UIParent), { pad = 14, width = 300 })

T.case("an off button: its tooltip says why, with motion scripts on while disabled", function()
	d:Begin()
	d:Buttons({ { text = "Take Pattern", off = true, onClick = function() end,
		tip = function(tip) tip:SetText("Take Pattern") tip:AddLine("Open the bank first.") end } })
	d:Finish()
	local b = d.pools.button.list[1]
	T.eq(b:IsEnabled(), false, "grayed")
	T.eq(b:GetMotionScriptsWhileDisabled(), true, "the game runs its OnEnter while disabled")
	wipe(lines)
	b.scripts.OnEnter(b)
	T.eq(owner, b, "the tooltip is the button's")
	T.eq(table.concat(lines, " | "), "Take Pattern | Open the bank first.", "and says why")
	b.scripts.OnLeave(b)
	T.eq(owner, nil, "gone with the mouse")
end)

T.case("a pooled button drawn again without a tip shows none", function()
	d:Begin()
	d:Buttons({ { text = "Go", onClick = function() end } })
	d:Finish()
	local b = d.pools.button.list[1]
	wipe(lines)
	owner = nil
	b.scripts.OnEnter(b)
	T.eq(owner, nil, "no tooltip")
	T.eq(b:GetMotionScriptsWhileDisabled(), false, "motion scripts off again")
end)

return T.done()
