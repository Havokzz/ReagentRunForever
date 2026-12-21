local ADDON, R = ...

-- The options page (Esc > Options > AddOns > Reagent Run Forever), also opened by /rrf
-- and the addon compartment menu. Every change applies at once.
--
-- The page has the general settings at the top and a table of the character's reagents below:
-- every reagent for a spell the character knows, tracked or not, with its bag count, target,
-- warning level and whether it warns. The table is rebuilt each time the page opens, since
-- spells are learned between visits.

local TITLE = "Reagent Run Forever"

local canvas = CreateFrame("Frame")
canvas:Hide()
local scroll = CreateFrame("ScrollFrame", "ReagentRunForeverOptionsScroll", canvas, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 0, -4)
scroll:SetPoint("BOTTOMRIGHT", -28, 4)
local panel = CreateFrame("Frame", nil, scroll)
panel:SetSize(600, 1)
scroll:SetScrollChild(panel)
scroll:SetScript("OnSizeChanged", function(_, width) panel:SetWidth(width) end)

local refreshers = {}
local y = -16

local function Gap(height) y = y - height end

local function Text(parent, font)
  local text = parent:CreateFontString(nil, "ARTWORK", font)
  text:SetJustifyH("LEFT")
  return text
end

local function Header(label)
  Gap(8)
  local header = Text(panel, "GameFontNormal")
  header:SetPoint("TOPLEFT", 16, y)
  header:SetText(label)
  local line = panel:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 0.82, 0, 0.25)
  line:SetHeight(1)
  line:SetPoint("LEFT", header, "RIGHT", 8, 0)
  line:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
  Gap(24)
end

local function Tooltip(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", GameTooltip_Hide)
end

-- After any change: work out the tracked reagents again and re-check what's low.
local function Changed()
  R.UpdateTracked()
  R.CheckLow()
end

local function Checkbox(parent, x, yy, label, description, Get, Set)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(26, 26)
  check:SetPoint("TOPLEFT", x, yy)
  if label then
    local text = Text(parent, "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 1)
    text:SetText(label)
    if description then
      local note = Text(parent, "GameFontDisableSmall")
      note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -3)
      note:SetText(description)
    end
  end
  check:SetScript("OnClick", function(self) Set(self:GetChecked() and true or false) end)
  check.Refresh = function() check:SetChecked(Get() and true or false) end
  return check
end

-- A whole-number box. Empty means "use the default" (OnSave gets nil). Saved on Enter, Tab or
-- clicking away; Escape puts back what was there.
local function NumberBox(parent, width, OnSave)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width, 20)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(5)
  box:SetJustifyH("CENTER")
  local function Save(self)
    local text = self:GetText()
    OnSave(text ~= "" and tonumber(text) or nil)
    if self.Refresh then self.Refresh() end
  end
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEscapePressed", function(self)
    self.cancelled = true
    self:ClearFocus()
  end)
  box:SetScript("OnEditFocusLost", function(self)
    if self.cancelled then
      self.cancelled = nil
      if self.Refresh then self.Refresh() end
    else
      Save(self)
    end
  end)
  return box
end

local function Button(label, width)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  return b
end

-- General settings ----------------------------------------------------------------------------------

local intro = Text(panel, "GameFontHighlightSmall")
intro:SetPoint("TOPLEFT", 16, y)
intro:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
intro:SetText("Tops up your class reagents at vendors, warns you when one runs low, and with Polestar routes you to the nearest vendor that sells it.")
Gap(28)

Header("Buying")

refreshers[#refreshers + 1] = Checkbox(panel, 20, y, "Buy at vendors without asking",
  "Off: a popup asks Buy or Skip each time.",
  function() return R.db.autoBuy end,
  function(v) R.db.autoBuy = v end).Refresh
Gap(40)

local floorLabel = Text(panel, "GameFontHighlight")
floorLabel:SetPoint("TOPLEFT", 24, y - 3)
floorLabel:SetText("Never buy below")
local floorBox = NumberBox(panel, 60, function(gold)
  R.db.goldFloor = (gold or 0) * 10000
end)
floorBox:SetPoint("LEFT", floorLabel, "RIGHT", 12, 0)
local floorUnit = Text(panel, "GameFontHighlight")
floorUnit:SetPoint("LEFT", floorBox, "RIGHT", 6, 0)
floorUnit:SetText("gold  (0 = no limit)")
floorBox.Refresh = function() floorBox:SetText(tostring(math.floor((R.db.goldFloor or 0) / 10000))) end
refreshers[#refreshers + 1] = floorBox.Refresh
Gap(32)

Header("Warnings")

refreshers[#refreshers + 1] = Checkbox(panel, 20, y, "Warn when a reagent runs low",
  "A popup lists it, with a Route button when Polestar is installed.",
  function() return R.db.warn end,
  function(v)
    R.db.warn = v
    Changed()
  end).Refresh
Gap(40)

local unmute = Button("Warn again about muted reagents", 240)
unmute:SetPoint("TOPLEFT", 24, y)
unmute:SetScript("OnClick", function()
  R.Unmute()
  canvas.Refresh()
end)
Tooltip(unmute, "Warn again about muted reagents", "Turns the warning back on for every reagent, including ones muted from the popup.")
Gap(32)

local polestar = Text(panel, "GameFontHighlightSmall")
polestar:SetPoint("TOPLEFT", 24, y)
polestar:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
refreshers[#refreshers + 1] = function()
  if R.RouteAvailable() then
    polestar:SetText("|cff66dd66Polestar found:|r the popup's Route button opens a guide to the nearest vendor.")
  elseif Polestar then
    polestar:SetText("|cffffaa33Polestar found, but not a version this addon knows:|r routes are off.")
  else
    polestar:SetText("|cff999999Polestar isn't installed:|r restocking and warnings still work, without routes.")
  end
end
Gap(26)

-- Reagent table -------------------------------------------------------------------------------------

Header("Your reagents")

-- Column x positions.
local COL = { on = 20, icon = 50, name = 74, have = 236, target = 300, warnAt = 372, warn = 440 }

local function ColumnTitle(label, x, width, tip)
  local t = Text(panel, "GameFontNormalSmall")
  t:SetPoint("TOPLEFT", x, y)
  if width then
    t:SetWidth(width)
    t:SetJustifyH("CENTER")
  end
  t:SetText(label)
  if tip then
    local hit = CreateFrame("Frame", nil, panel)
    hit:SetAllPoints(t)
    Tooltip(hit, label, tip)
  end
end
ColumnTitle("Track", COL.on - 2, nil, "Top this reagent up at vendors and watch it for warnings.")
ColumnTitle("Reagent", COL.name)
ColumnTitle("Have", COL.have, 40)
ColumnTitle("Target", COL.target, 50, "How many to top up to at a vendor. Empty: the default.")
ColumnTitle("Warn below", COL.warnAt - 10, 70, "Warn when you have fewer than this. Empty: a quarter of the target.")
ColumnTitle("Warn", COL.warn, nil, "Untick to never warn about this reagent. It's still restocked.")
Gap(18)

local listTop = y
local ROW = 28
local rows = {}
local shown = {} -- the reagents in the table now

local empty = Text(panel, "GameFontDisable")
empty:SetPoint("TOPLEFT", 24, listTop - 6)
empty:SetPoint("RIGHT", panel, "RIGHT", -16, 0)

local function Setting(r)
  R.db.reagents[r.item] = R.db.reagents[r.item] or {}
  return R.db.reagents[r.item]
end

local function IsTracked(r)
  for _, t in ipairs(R.tracked) do
    if t == r then return true end
  end
  return false
end

local function MakeRow(i)
  local row = CreateFrame("Frame", nil, panel)
  row:SetSize(500, ROW)

  row.on = Checkbox(row, COL.on, 0, nil, nil,
    function() return IsTracked(row.reagent) end,
    function(v)
      Setting(row.reagent).on = v
      Changed()
      canvas.Refresh()
    end)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("TOPLEFT", COL.icon, -3)

  row.name = Text(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.name:SetWidth(COL.have - COL.name - 6)
  row.name:SetWordWrap(false)

  row.have = Text(row, "GameFontHighlight")
  row.have:SetPoint("TOPLEFT", COL.have, -6)
  row.have:SetWidth(40)
  row.have:SetJustifyH("CENTER")

  row.target = NumberBox(row, 46, function(n)
    Setting(row.reagent).target = n
    Changed()
    row.warnAt.Refresh() -- its default follows the target
  end)
  row.target:SetPoint("TOPLEFT", COL.target + 4, -3)
  row.target.Refresh = function()
    row.target:SetText(tostring(R.Target(row.reagent)))
  end

  row.warnAt = NumberBox(row, 46, function(n)
    Setting(row.reagent).warnAt = n
    Changed()
  end)
  row.warnAt:SetPoint("TOPLEFT", COL.warnAt + 2, -3)
  row.warnAt.Refresh = function()
    row.warnAt:SetText(tostring(R.WarnAt(row.reagent)))
  end

  row.warn = Checkbox(row, COL.warn + 2, 0, nil, nil,
    function()
      local s = R.db.reagents[row.reagent.item]
      return not (s and s.noWarn)
    end,
    function(v)
      Setting(row.reagent).noWarn = (not v) or nil
      Changed()
    end)

  -- The item's tooltip over its icon and name.
  local hit = CreateFrame("Frame", nil, row)
  hit:SetPoint("TOPLEFT", row.icon)
  hit:SetPoint("BOTTOMRIGHT", row.name)
  hit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.reagent.item)
    GameTooltip:Show()
  end)
  hit:SetScript("OnLeave", GameTooltip_Hide)

  rows[i] = row
  return row
end

local function RefreshCounts()
  for i, r in ipairs(shown) do
    local row = rows[i]
    local count, target = R.Count(r), R.Target(r)
    row.have:SetText(tostring(count))
    if not IsTracked(r) then
      row.have:SetTextColor(0.6, 0.6, 0.6)
    elseif count < R.WarnAt(r) then
      row.have:SetTextColor(1, 0.45, 0.35)
    elseif count < target then
      row.have:SetTextColor(1, 0.82, 0)
    else
      row.have:SetTextColor(0.4, 0.87, 0.4)
    end
  end
end

local function RefreshRows()
  wipe(shown)
  for _, r in ipairs(R.reagents) do
    if R.Usable(r) and not R.reagentEconomy then shown[#shown + 1] = r end
  end
  for i, r in ipairs(shown) do
    local row = rows[i] or MakeRow(i)
    row.reagent = r
    row:SetPoint("TOPLEFT", 0, listTop - (i - 1) * ROW)
    row.icon:SetTexture(C_Item.GetItemIconByID(r.item))
    row.name:SetText(C_Item.GetItemNameByID(r.item) or r.name)
    local tracked = IsTracked(r)
    row.name:SetTextColor(tracked and 1 or 0.6, tracked and 1 or 0.6, tracked and 1 or 0.6)
    row.on.Refresh()
    row.warn.Refresh()
    if not row.target:HasFocus() then row.target.Refresh() end
    if not row.warnAt:HasFocus() then row.warnAt.Refresh() end
    row:Show()
  end
  for i = #shown + 1, #rows do rows[i]:Hide() end
  empty:SetText(R.reagentEconomy and "|cff66dd66Reagent Economy is active:|r your class spells need no vendor reagents, so nothing is bought, tracked or warned about. Your settings come back if the talent is removed."
    or "This character knows no spell that uses a vendor reagent yet.")
  empty:SetShown(#shown == 0)
  RefreshCounts()
end

-- Bottom buttons, placed under the table each time it's rebuilt.
local reset = Button("Reset reagents to defaults", 200)
reset:SetScript("OnClick", function()
  wipe(R.db.reagents)
  Changed()
  canvas.Refresh()
end)
Tooltip(reset, "Reset reagents to defaults", "Every reagent's tracking, target, warning level and Warn tick go back to the defaults.")

local hint = Text(panel, "GameFontDisableSmall")
hint:SetPoint("LEFT", reset, "RIGHT", 12, 0)
hint:SetText("Type /rrf help for the slash commands.")

function canvas.Refresh()
  if not R.db then return end
  R.UpdateTracked()
  for _, refresh in ipairs(refreshers) do refresh() end
  RefreshRows()
  local bottom = listTop - math.max(#shown, R.reagentEconomy and 2 or 1) * ROW - 12 -- the notice wraps to two lines
  reset:ClearAllPoints()
  reset:SetPoint("TOPLEFT", 24, bottom)
  panel:SetHeight(-bottom + 40)
end
canvas:SetScript("OnShow", canvas.Refresh)

-- Counts follow the bags while the page is open (the boxes are left alone, so typing isn't lost).
canvas:RegisterEvent("BAG_UPDATE_DELAYED")
canvas:SetScript("OnEvent", function()
  if canvas:IsVisible() then RefreshCounts() end
end)

-- Opening the page ----------------------------------------------------------------------------------

local category
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  category = Settings.RegisterCanvasLayoutCategory(canvas, TITLE)
  Settings.RegisterAddOnCategory(category)
end

function R.OpenOptions()
  if not category then
    R.Print("the game's options window isn't available. Type /rrf help for the commands.")
    return
  end
  if InCombatLockdown() then
    R.Print("the options can't open during combat.")
    return
  end
  Settings.OpenToCategory(category:GetID())
end

-- The addon compartment menu (the TOC names these).
function ReagentRunForever_OnAddonCompartmentClick()
  R.OpenOptions()
end

function ReagentRunForever_OnAddonCompartmentEnter(_, button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip:SetText(TITLE)
  GameTooltip:AddLine("Click for the options.", 1, 1, 1)
  GameTooltip:Show()
end

function ReagentRunForever_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end
