-- The item an enchant goes on, as a row: a slot the item goes in (dragged there, or picked from a
-- menu of what you carry or wear that it can go on, Craft.Targets; right-click, or a controller's
-- Y, empties it), its name,
-- and the Auto-replace switch (the game's "replace the enchant?" answered yes during a run on this
-- item). Used by Glowey's Recipes' window (its craft bar, Window.lua) and by the docked pane
-- (Pane.lua); what it keeps and makes is Craft.lua's.
--   EnchantRow.New(parent, opts)   a new row, hidden, not placed. opts: pad (the side margin),
--                                  stacked (Auto-replace on a line of its own under the item, for
--                                  a narrow pane), onChange() (the item or Auto-replace changed:
--                                  draw again)
--   row:Update(spell, width)       filled for this enchant; returns its item (or nil). width: how
--                                  wide the row is (the window's column, the pane): the item's name
--                                  and the hint wrap inside it rather than being cut, and the row
--                                  is as tall as they need (row:GetHeight(); 46 for a line each)
--   row.target                     the item shown, row.spell the enchant
local _, ns = ...
if not ns.ok then return end

local API, Craft = ns.API, ns.Craft
local L = ns.L
local Color, Text = ns.Doc.Color, ns.Doc.Text

local EnchantRow = {}
ns.EnchantRow = EnchantRow

EnchantRow.HEIGHT = 46          -- the item line
EnchantRow.AUTO = 28            -- Auto-replace's own line, stacked
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"

local function PickTarget(row, owner)
	local spell = row.spell
	if not spell then return end
	local list = Craft.Targets(spell)
	if #list == 0 then
		ns.Print(L["Nothing you carry or wear can take this enchant."])
		return
	end
	local keys, values, byKey = {}, {}, {}
	for i, t in ipairs(list) do
		local key = tostring(i)
		keys[#keys + 1] = key
		values[key] = t.equipped and L["%s (Equipped)"]:format(t.name) or t.name
		byKey[key] = t
	end
	API.Menu(owner, keys, values, nil, function(key)
		local t = byKey[key]
		if t then Craft.KeepTarget(t.guid) end
		row.onChange()
	end, 240)
end

-- The name and the hint as wide as the row leaves them (beside the Auto-replace label, or to the
-- row's edge when that is stacked under them), and the row as tall as they wrap to.
local function Fit(row, width)
	if not width or width <= 0 then width = row:GetWidth() end
	if not width or width <= 0 then return end
	local room = width - row.pad - 34 - 10 - row.pad
	if not row.stacked then
		room = room - 12 - math.ceil(row.autoLabel:GetStringWidth()) - 8 - row.auto:GetWidth()
	end
	room = math.max(60, room)
	row.name:SetWidth(room)
	row.hint:SetWidth(room)
	local h = math.max(EnchantRow.HEIGHT, 6 + math.ceil(row.name:GetStringHeight()) + 3 + math.ceil(row.hint:GetStringHeight()) + 6)
	row:SetHeight(h + (row.stacked and EnchantRow.AUTO or 0))
end

-- The row drawn for an item (nil: an empty slot) and Auto-replace on or off.
local function Fill(row, t, auto, width)
	row.icon:SetTexture(t and t.icon or EMPTY_SLOT)
	row.icon:SetDesaturated(t == nil)
	row.name:SetText(t and (t.equipped and L["%s (Equipped)"]:format(t.name) or t.name) or L["Drag an Item Here"])
	row.name:SetTextColor(Color(t and "VALUE" or "LABEL"))
	-- (Gear you wear: its own enchant is asked about by the game before the first one replaces it.)
	local hint = t and (t.equipped and L["Worn: the game asks before the first enchant replaces yours"] or L["Every Enchant Here Goes on It"])
		or L["Or Click to Pick One From Bags or Worn Gear"]
	row.hint:SetText(hint)
	row.hint:SetTextColor(Color("OFF"))
	row.auto.SetOn(auto)
	row.target = t
	Fit(row, width)
	return t
end

local function Update(row, spell, width)
	row.spell = spell
	return Fill(row, spell and Craft.EnchantTarget(spell) or nil, Craft.AutoReplace(), width)
end

function EnchantRow.New(parent, opts)
	opts = opts or {}
	local pad = opts.pad or 14
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(EnchantRow.HEIGHT + (opts.stacked and EnchantRow.AUTO or 0))
	row:Hide()
	row.onChange = opts.onChange or function() end
	row.Update = Update
	row.pad, row.stacked = pad, opts.stacked == true

	local slot = CreateFrame("Button", nil, row)
	slot:SetSize(34, 34)
	slot:SetPoint("LEFT", row, "TOPLEFT", pad, -EnchantRow.HEIGHT / 2 - 2)
	-- (Host.Skin: dressed again after a look change.)
	ns.Host.Skin(slot, { noBevel = true })
	slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.icon = slot:CreateTexture(nil, "ARTWORK")
	row.icon:SetPoint("TOPLEFT", 3, -3)
	row.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local function Take()
		local spell = row.spell
		if not spell then return end
		if not Craft.TakeFromCursor(spell) then ns.Print(L["That item can't take this enchant."]) end
		row.onChange()
	end
	slot:SetScript("OnReceiveDrag", Take)
	slot:SetScript("OnClick", function(self, button)
		if CursorHasItem() then
			Take()
		elseif button == "RightButton" then
			if row.spell then Craft.DropTarget(row.spell) end
			row.onChange()
		else
			PickTarget(row, self)
		end
	end)
	-- A controller's Y: the right-click (empties the slot).
	slot.padMore = function()
		if not (row.target and row.spell) then return nil end
		return function()
			Craft.DropTarget(row.spell)
			row.onChange()
		end
	end
	slot:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		local t = row.target
		if t and t.link then
			GameTooltip:SetHyperlink(t.link)
			GameTooltip:AddLine(" ")
		else
			GameTooltip:SetText(L["The Item to Enchant"])
		end
		GameTooltip:AddLine(L["Drag an item here, or click to pick one. Right-click empties it."], Color("LABEL"))
		GameTooltip:Show()
		-- (Beside the window, never over it: Tips.Place.)
		if ns.Tips and ns.Tips.Place then ns.Tips.Place(GameTooltip, self) end
	end)
	slot:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	row.slot = slot
	-- (The name and hint run up to the Auto-replace label, or to the row's edge when it's stacked:
	-- Fit gives them that width, and they wrap inside it.)
	row.name = Text(row, "body")
	row.name:SetPoint("TOPLEFT", slot, "TOPRIGHT", 10, -2)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(true)
	row.name:SetWidth(150)
	row.hint = Text(row, "small")
	row.hint:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
	row.hint:SetJustifyH("LEFT")
	row.hint:SetWordWrap(true)
	row.hint:SetWidth(150)

	row.auto = API.Switch(row)
	if opts.stacked then
		row.auto:SetPoint("RIGHT", row, "BOTTOMRIGHT", -pad, EnchantRow.AUTO / 2)
	else
		row.auto:SetPoint("RIGHT", row, "TOPRIGHT", -pad, -EnchantRow.HEIGHT / 2 - 2)
	end
	row.auto:SetScript("OnClick", function()
		Craft.SetAutoReplace(not Craft.AutoReplace())
		row.onChange()
	end)
	row.auto:HookScript("OnEnter", function(self)
		ns.Host.TipLines(self, function(t)
			t.Line(L["Auto-Replace"], "TITLE")
			t.Line(L["Answers yes to the game's \"replace the enchant?\" during a run on this item, so it doesn't stop every cast."], "TEXT", true)
			t.Line(L["Off: the game asks each time."], "LABEL", true)
		end, "ANCHOR_TOP")
	end)
	row.auto:HookScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	row.autoLabel = Text(row, "small", "RIGHT")
	row.autoLabel:SetPoint("RIGHT", row.auto, "LEFT", -8, 0)
	row.autoLabel:SetText(L["Auto-Replace"])
	row.autoLabel:SetTextColor(Color("LABEL"))
	return row
end

-- ---------------------------------------------------------------------------------------------
-- The tour's sample
-- ---------------------------------------------------------------------------------------------
-- The Enchanting Runs Tour (RecipesGuide.lua) with a run to show for everyone: a small window marked
-- "Sample" with the same row, the run's count, Done and Next, as the Docked Pane draws a run between
-- two enchants. It can do nothing: no clicks, no mouse, no controller; it reads and keeps no setting
-- and no item of the player's.
local SAMPLE_SPELL, SAMPLE_ITEM = 7457, 1183    -- Enchant Bracer - Minor Stamina; Elastic Wristguards
local SAMPLE_COUNT, SAMPLE_DONE = 5, 2
local SAMPLE_W, SAMPLE_BAR, SAMPLE_TOP = 380, 44, 82
local sample

local function Dead(f)
	for _, child in ipairs({ f:GetChildren() }) do Dead(child) end
	if f:IsObjectType("Button") then f:SetScript("OnClick", nil) end
	f.padMore = nil
	f:EnableMouse(false)
end

local function FillSample()
	local name, icon = ns.Doc.ItemName(SAMPLE_ITEM)
	Fill(sample.row, { name = name, icon = icon }, false, SAMPLE_W)
	sample:SetHeight(SAMPLE_TOP + sample.row:GetHeight() + SAMPLE_BAR)
end

local function BuildSample()
	local f = CreateFrame("Frame", nil, UIParent)
	f:Hide()
	f:SetWidth(SAMPLE_W)
	f:SetPoint("TOP", UIParent, "TOP", 0, -140)
	f:SetFrameStrata("DIALOG")
	ns.SkinWindow(f)
	f.title = Text(f, "head")
	f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
	f.title:SetText(L["Sample Enchanting Run"])
	f.title:SetTextColor(Color("VALUE"))
	f.sub = Text(f, "small")
	f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
	f.sub:SetText(L["For the tour only: nothing here is real."])
	f.sub:SetTextColor(Color("LABEL"))
	f.what = Text(f, "body")
	f.what:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -8)
	f.what:SetText(ns.SpellName(SAMPLE_SPELL) or L["Enchant"])
	f.what:SetTextColor(Color("VALUE"))
	f.row = EnchantRow.New(f, { pad = 14, stacked = true })
	f.row:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -SAMPLE_TOP)
	f.row:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -SAMPLE_TOP)
	f.row:Show()
	f.make = API.Button(f, L["Next (%d Left)"]:format(SAMPLE_COUNT - SAMPLE_DONE), 26)
	f.make:SetPoint("RIGHT", f, "BOTTOMRIGHT", -14, SAMPLE_BAR / 2)
	f.done = API.Button(f, L["Done"], 26)
	f.done:SetPoint("RIGHT", f.make, "LEFT", -8, 0)
	if f.make.FitWidth then f.make.FitWidth(96) end
	if f.done.FitWidth then f.done.FitWidth(80) end
	f.status = Text(f, "body", "LEFT")
	f.status:SetPoint("LEFT", f, "BOTTOMLEFT", 14, SAMPLE_BAR / 2)
	f.status:SetText(L["%d of %d Done"]:format(SAMPLE_DONE, SAMPLE_COUNT))
	f.status:SetTextColor(Color("LABEL"))
	Dead(f)
	-- (The window itself takes the mouse, so a press on it goes nowhere.)
	f:EnableMouse(true)
	return f
end

function EnchantRow.SampleShow()
	sample = sample or BuildSample()
	FillSample()
	sample:Show()
	-- (The item's name, once the game has it.)
	if ns.Items then
		ns.Items.Want(SAMPLE_ITEM, "enchant-sample", function() if sample:IsShown() then FillSample() end end)
	end
end

function EnchantRow.SampleHide()
	if sample then sample:Hide() end
	if ns.Items then ns.Items.Drop("enchant-sample") end
end

-- The sample on show, or nil.
function EnchantRow.SamplePart()
	return sample and sample:IsShown() and sample or nil
end
