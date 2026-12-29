local ADDON, R = ...

-- The low reagent warning. When a tracked reagent drops below its warning level, a popup lists it
-- with Route (with Polestar), Mute and Close. A reagent warns once, then not again until it has
-- been back at or above its warning level. In combat the popup waits for combat to end. While
-- the popup is up it keeps its counts live and drops reagents that are no longer low.

-- The popup's look in one place, so a skin can replace it later.
R.style = {
  width = 280,
  rowHeight = 20,
  background = { 0.05, 0.05, 0.07, 0.92 },
  border = { 0.4, 0.4, 0.45, 1 },
  title = { 0.4, 0.73, 1 },
  low = { 1, 0.45, 0.35 },
  font = "GameFontHighlight",
  titleFont = "GameFontNormal",
}

-- R.db.warned[itemID] = true: already warned, not yet back above the warning level. Saved, so a
-- /reload or a new login doesn't warn again about a reagent that was already low.
local listed = {}   -- the reagents in the popup, in the order they went low
local pending = false
local ready = false  -- set a few seconds after login, once the bags and spellbook have loaded

local popup, rows = nil, {}

local function IsLow(r)
  local s = R.db.reagents[r.item]
  return not (s and s.noWarn) and R.Count(r) < R.WarnAt(r)
end

-- The popup ---------------------------------------------------------------------------------------------

local function SavePosition(f)
  local point, _, relPoint, x, y = f:GetPoint()
  R.db.popupPoint = { point, relPoint, x, y }
end

local function MakeButton(parent, label, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  return b
end

local function Build()
  local st = R.style
  local f = CreateFrame("Frame", "ReagentRunForeverPopup", UIParent, "BackdropTemplate")
  f:SetWidth(st.width)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePosition(self)
  end)
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  f:SetBackdropColor(unpack(st.background))
  f:SetBackdropBorderColor(unpack(st.border))

  local p = R.db.popupPoint
  if p then
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -160)
  end

  f.title = f:CreateFontString(nil, "OVERLAY", st.titleFont)
  f.title:SetPoint("TOPLEFT", 10, -8)
  f.title:SetTextColor(unpack(st.title))

  f.route = MakeButton(f, "Route", 80)
  f.route:SetScript("OnClick", function()
    local ok = R.Route(listed[1])
    if ok then R.Dismiss() end
  end)
  f.route:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Route")
    GameTooltip:AddLine("Opens a Polestar guide to the fastest vendor to reach that sells it.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f.route:SetScript("OnLeave", GameTooltip_Hide)

  f.mute = MakeButton(f, "Mute", 70)
  f.mute:SetScript("OnClick", function()
    for _, r in ipairs(listed) do
      R.db.reagents[r.item] = R.db.reagents[r.item] or {}
      R.db.reagents[r.item].noWarn = true
    end
    R.Print("won't warn about these reagents again. /rrf unmute turns the warnings back on.")
    R.Dismiss()
  end)
  f.mute:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Mute")
    GameTooltip:AddLine("Stop warning about these reagents. They are still restocked at vendors.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f.mute:SetScript("OnLeave", GameTooltip_Hide)

  f.close = MakeButton(f, "Close", 70)
  f.close:SetScript("OnClick", function() R.Dismiss() end)

  f:Hide()
  return f
end

local function Row(i)
  if rows[i] then return rows[i] end
  local st = R.style
  local row = CreateFrame("Frame", nil, popup)
  row:SetSize(st.width - 20, st.rowHeight)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(st.rowHeight - 2, st.rowHeight - 2)
  row.icon:SetPoint("LEFT")
  row.name = row:CreateFontString(nil, "OVERLAY", st.font)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.count = row:CreateFontString(nil, "OVERLAY", st.font)
  row.count:SetPoint("RIGHT")
  rows[i] = row
  return row
end

local function Layout()
  local st = R.style
  local n = #listed
  popup.title:SetText(n == 1 and "Reagent Run: running low" or ("Reagent Run: %d reagents running low"):format(n))
  local y = -28
  for i, r in ipairs(listed) do
    local row = Row(i)
    row:SetPoint("TOPLEFT", 10, y)
    row.icon:SetTexture(C_Item.GetItemIconByID(r.item))
    row.name:SetText(C_Item.GetItemNameByID(r.item) or r.name)
    row.count:SetText(("%d / %d"):format(R.Count(r), R.Target(r)))
    row.count:SetTextColor(unpack(st.low))
    row:Show()
    y = y - st.rowHeight
  end
  for i = n + 1, #rows do rows[i]:Hide() end

  local canRoute = R.RouteAvailable()
  popup.route:SetShown(canRoute)
  popup.close:ClearAllPoints()
  popup.close:SetPoint("BOTTOMRIGHT", -10, 10)
  popup.mute:ClearAllPoints()
  popup.mute:SetPoint("RIGHT", popup.close, "LEFT", -6, 0)
  popup.route:ClearAllPoints()
  popup.route:SetPoint("BOTTOMLEFT", 10, 10)
  popup:SetHeight(-y + 42)
end

local function Show()
  pending = false
  if #listed == 0 then return end
  popup = popup or Build()
  Layout()
  popup:Show()
  if PlaySound and SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 then PlaySound(SOUNDKIT.ALARM_CLOCK_WARNING_3) end
end

-- The check ---------------------------------------------------------------------------------------------

-- Close the popup and forget its list (the reagents stay warned until they're back up).
function R.Dismiss()
  wipe(listed)
  pending = false
  if popup then popup:Hide() end
end

function R.CheckLow()
  if not (R.db and ready) then return end
  if not R.db.warn then R.Dismiss() end
  local fresh = false
  for _, r in ipairs(R.tracked) do
    if IsLow(r) then
      -- At a vendor the restock is about to top it up: wait until the vendor closes.
      if not R.db.warned[r.item] and R.db.warn and not R.atMerchant then
        R.db.warned[r.item] = true
        listed[#listed + 1] = r
        fresh = true
      end
    else
      R.db.warned[r.item] = nil
    end
  end

  -- Keep only what's still low (bought, muted or no longer tracked ones go).
  local trackedNow = {}
  for _, r in ipairs(R.tracked) do trackedNow[r.item] = true end
  for i = #listed, 1, -1 do
    local r = listed[i]
    if not (trackedNow[r.item] and IsLow(r)) then table.remove(listed, i) end
  end

  if #listed == 0 then
    pending = false
    if popup then popup:Hide() end
  elseif fresh and InCombatLockdown() then
    -- Not popped up in combat; if it's already up, it still shows the new reagent.
    pending = true
    if popup and popup:IsShown() then Layout() end
  elseif fresh then
    Show()
  elseif popup and popup:IsShown() then
    Layout()
  end

  if R.ForgetRoute then R.ForgetRoute() end
end

function R.Unmute()
  for _, s in pairs(R.db.reagents) do s.noWarn = nil end
  wipe(R.db.warned)
  R.CheckLow()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    -- Give the bags and spellbook a moment after logging in.
    C_Timer.After(5, function()
      ready = true
      R.CheckLow()
    end)
  elseif event == "PLAYER_REGEN_ENABLED" then
    if pending then Show() end
  elseif event == "PLAYER_LOGOUT" then
    -- a /reload or logout in combat, with the popup still waiting: nobody has seen it, so warn next time
    if pending then
      for _, r in ipairs(listed) do R.db.warned[r.item] = nil end
    end
  else
    R.CheckLow()
  end
end)
