local ADDON, R = ...

-- Reagent Run Forever: tops up class reagents at vendors, warns when one runs low, and (with
-- Polestar) routes to the nearest vendor that sells it. This file works out which reagents the
-- character can use, holds the settings and the slash command. Restock.lua buys at vendors,
-- Warning.lua shows the low reagent popup and Route.lua builds the Polestar guide.

R.defaults = {
  autoBuy = true,     -- buy straight away at a vendor (false: ask first)
  goldFloor = 0,      -- in copper: never buy below this much gold (0 = off)
  warn = true,        -- the low reagent popup
  reagents = {},      -- [itemID] = { on, target, warnAt, noWarn }: only what the player changed
  warned = {},        -- [itemID] = true: warned already, until it's back at its warning level
  -- popupPoint = { point, relPoint, x, y }: where the popup was dragged to
  -- route = 17031: the reagent of the Polestar route last opened, until it's topped up
}

local PREFIX = "|cff66bbffReagent Run|r: "
function R.Print(msg) print(PREFIX .. msg) end

-- Settings ------------------------------------------------------------------------------------------

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      CopyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

function R.Target(reagent)
  local s = R.db.reagents[reagent.item]
  return (s and s.target) or reagent.target
end

function R.WarnAt(reagent)
  local s = R.db.reagents[reagent.item]
  if s and s.warnAt then return s.warnAt end
  local target = R.Target(reagent)
  return target > 0 and math.max(1, math.floor(target / 4)) or 0
end

-- Which reagents this character uses ----------------------------------------------------------------

local function Knows(spellID)
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(spellID) end
  return IsPlayerSpell and IsPlayerSpell(spellID) or false
end

local function KnowsAnyOf(spells)
  for _, id in ipairs(spells or {}) do
    if Knows(id) then return true end
  end
  return false
end

local function KnowsAny(reagent) return KnowsAnyOf(reagent.spells) end

-- Whether the character knows a spell that uses this reagent (tracked or not).
R.Usable = KnowsAny

-- R.tracked: the reagents this character can use, in R.reagents order. A reagent whose spells
-- have all been replaced by a higher rank (its `replacedBy`) is left out by default. A reagent the
-- player switched off is left out; one they switched on is kept even when a higher rank replaced it.
function R.UpdateTracked()
  local tracked = {}
  -- Reagent Economy (Legacy.lua): no class spell needs a vendor reagent, so there's nothing to track.
  if R.reagentEconomy then
    R.tracked = tracked
    return
  end
  for _, r in ipairs(R.reagents) do
    local s = R.db.reagents[r.item]
    local usable = KnowsAny(r)
    local on = usable and not KnowsAnyOf(r.replacedBy)
    if s and s.on ~= nil then on = usable and s.on end
    if on then tracked[#tracked + 1] = r end
  end
  R.tracked = tracked
end

function R.Count(reagent)
  return C_Item.GetItemCount(reagent.item)
end

local function ItemName(reagent)
  local name = C_Item.GetItemNameByID(reagent.item)
  if not name then C_Item.RequestLoadItemDataByID(reagent.item) end
  return name or reagent.name
end

-- Slash command -------------------------------------------------------------------------------------

R.ECONOMY_TEXT = "Reagent Economy is active: your class spells need no vendor reagents, so nothing is bought or tracked."

local function ListTracked()
  if R.reagentEconomy then
    R.Print(R.ECONOMY_TEXT)
    return
  end
  if #R.tracked == 0 then
    R.Print("no reagents to track: this character knows no spell that uses a vendor reagent.")
    return
  end
  R.Print("tracking:")
  for _, r in ipairs(R.tracked) do
    print(("  %s  %d / %d  (warn below %d)"):format(ItemName(r), R.Count(r), R.Target(r), R.WarnAt(r)))
  end
end

-- Prints every reagent and spell in the table as the game names it, to confirm the IDs.
local function Check()
  R.Print("every reagent and spell ID, as the game names it (* = known):")
  for _, r in ipairs(R.reagents) do
    local itemName = C_Item.GetItemNameByID(r.item)
    if not itemName then C_Item.RequestLoadItemDataByID(r.item) end
    local spells = {}
    for _, id in ipairs(r.spells) do
      local name = C_Spell.GetSpellName(id) or "?"
      spells[#spells + 1] = ("%d %s%s"):format(id, name, Knows(id) and "*" or "")
    end
    local mismatch = itemName and itemName ~= r.name and ("  |cffff6060expected %s|r"):format(r.name) or ""
    print(("  %d %s%s: %s"):format(r.item, itemName or "(not cached, run again)", mismatch, table.concat(spells, ", ")))
  end
end

-- A reagent by item ID or (part of) its name.
local function FindReagent(text)
  local id = tonumber(text)
  for _, r in ipairs(R.reagents) do
    if r.item == id then return r end
  end
  text = text:lower()
  for _, r in ipairs(R.reagents) do
    local name = (C_Item.GetItemNameByID(r.item) or r.name):lower()
    if text ~= "" and name:find(text, 1, true) then return r end
  end
end

local function Setting(r)
  R.db.reagents[r.item] = R.db.reagents[r.item] or {}
  return R.db.reagents[r.item]
end

local function OnOff(v) return v and "on" or "off" end

local HELP = {
  "/rrf  open the options page",
  "/rrf list  list the reagents tracked, with counts",
  "/rrf set <reagent> <target> [warn level]  e.g. /rrf set teleportation 20 5",
  "/rrf on <reagent>  /rrf off <reagent>  track a reagent or stop tracking it",
  "/rrf auto  buy at vendors straight away, or ask first",
  "/rrf warn  the low reagent popup on or off",
  "/rrf unmute  warn again about reagents you muted",
  "/rrf floor <gold>  never buy below this much gold (0 = off)",
  "/rrf route  Polestar route to a vendor for the lowest reagent",
  "/rrf check  print every reagent and spell ID as the game names it",
  "/rrf talent  whether the Reagent Economy legacy talent is seen as active",
}

local function PrintHelp()
  R.Print("commands:")
  for _, line in ipairs(HELP) do print("  " .. line) end
end

SLASH_REAGENTRUNFOREVER1 = "/rrf"
SLASH_REAGENTRUNFOREVER2 = "/reagentrun"
SlashCmdList.REAGENTRUNFOREVER = function(msg)
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  R.UpdateTracked()

  if cmd == "" then
    -- The options page for targets and warning levels, and a pointer to the other commands.
    R.OpenOptions()
    R.Print("type /rrf help for more commands.")
  elseif cmd == "options" or cmd == "config" or cmd == "opt" then
    R.OpenOptions()
  elseif cmd == "talent" then
    R.EconomyReport()
  elseif cmd == "list" then
    ListTracked()
  elseif cmd == "check" then
    Check()
  elseif cmd == "set" then
    -- The numbers are at the end, so a name with spaces works: /rrf set rune of portals 20 5
    local name, target, warnAt = rest:match("^(.-)%s+(%d+)%s*(%d*)$")
    local r = name and FindReagent(name)
    if not r then return R.Print("usage: /rrf set <reagent> <target> [warn level]") end
    local s = Setting(r)
    s.target = tonumber(target)
    s.warnAt = tonumber(warnAt) -- nil: a quarter of the target
    R.Print(("%s: top up to %d, warn below %d."):format(r.name, R.Target(r), R.WarnAt(r)))
    R.CheckLow()
  elseif cmd == "on" or cmd == "off" then
    local r = FindReagent(rest)
    if not r then return R.Print("no reagent called " .. rest) end
    Setting(r).on = (cmd == "on")
    R.UpdateTracked()
    local tracked = false
    for _, t in ipairs(R.tracked) do tracked = tracked or t == r end
    if cmd == "on" and not tracked then
      R.Print(("%s turned on, but this character knows no spell that uses it yet."):format(r.name))
    else
      R.Print(("%s tracking %s."):format(r.name, cmd))
    end
    R.CheckLow()
  elseif cmd == "auto" then
    R.db.autoBuy = not R.db.autoBuy
    R.Print(R.db.autoBuy and "buying at vendors straight away." or "asking before buying at vendors.")
  elseif cmd == "warn" then
    R.db.warn = not R.db.warn
    R.Print("low reagent popup " .. OnOff(R.db.warn) .. ".")
    R.CheckLow()
  elseif cmd == "unmute" then
    R.Unmute()
    R.Print("warning about every tracked reagent again.")
  elseif cmd == "floor" then
    local gold = tonumber(rest)
    if not gold then return R.Print("usage: /rrf floor <gold>") end
    gold = math.max(0, gold)
    R.db.goldFloor = math.floor(gold * 10000)
    R.Print(gold > 0 and ("won't buy below %dg."):format(gold) or "gold floor off.")
  elseif cmd == "route" then
    if not R.RouteAvailable() then return R.Print("routes need Polestar.") end
    local lowest, ratio
    for _, r in ipairs(R.tracked) do
      local target = R.Target(r)
      local x = target > 0 and R.Count(r) / target or 1
      if x < 1 and (not ratio or x < ratio) then lowest, ratio = r, x end
    end
    if R.reagentEconomy then return R.Print(R.ECONOMY_TEXT) end
    if not lowest then return R.Print("every reagent is topped up.") end
    R.Route(lowest)
  else
    PrintHelp()
  end
end

-- Events --------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("SPELLS_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    ReagentRunForeverCharDB = ReagentRunForeverCharDB or {}
    CopyDefaults(R.defaults, ReagentRunForeverCharDB)
    R.db = ReagentRunForeverCharDB
    R.tracked = {}
    R.RestoreRoute()
  elseif event == "PLAYER_LOGIN" then
    R.UpdateTracked()
    C_Timer.After(5, R.RefreshRoute)
  elseif event == "SPELLS_CHANGED" and R.db then
    -- Learning a spell that uses a reagent you have none of warns straight away.
    R.UpdateTracked()
    if IsLoggedIn() then R.CheckLow() end
  end
end)
