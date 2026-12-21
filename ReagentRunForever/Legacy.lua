local ADDON, R = ...

-- Reagent Economy: a Forever legacy talent (Resourcefulness, tier 3) that makes class abilities need
-- no reagents bought from vendors, which is every reagent this addon tracks. While it's active
-- nothing is tracked, bought or warned about (R.UpdateTracked leaves R.tracked empty).
--
-- It counts as active when the game says the character knows its spell, or when its node in one of
-- the legacy talent trees has a rank. The node is found once by its spell, then read by its ID.

local SPELL = 1225503 -- Reagent Economy (warcraft.wiki.gg links Wowhead spell 1225503)

-- The legacy trees: Professions, Adventure and Progression (LegacyConstantsDocumentation.lua).
local function Trees()
  local L = Constants and Constants.LegacyConsts
  if L and L.LEGACY_TREE_PROFESSIONS_ID then
    return { L.LEGACY_TREE_PROFESSIONS_ID, L.LEGACY_TREE_ADVENTURE_ID, L.LEGACY_TREE_PROGRESSION_ID }
  end
  return { 1187, 1188, 1189 }
end

local found -- { tree, node } once Reagent Economy's node is found

local function EntrySpell(configID, entryID)
  local entry = entryID and C_Traits.GetEntryInfo(configID, entryID)
  local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
  return def and (def.spellID or def.overriddenSpellID)
end

local function FindNode()
  for _, tree in ipairs(Trees()) do
    local configID = C_Traits.GetConfigIDByTreeID(tree)
    if configID then
      for _, nodeID in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
        local info = C_Traits.GetNodeInfo(configID, nodeID)
        for _, entryID in ipairs(info and info.entryIDs or {}) do
          if EntrySpell(configID, entryID) == SPELL then return { tree = tree, node = nodeID } end
        end
      end
    end
  end
end

local function NodeActive()
  if not (C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo) then return false end
  found = found or FindNode()
  if not found then return false end
  local configID = C_Traits.GetConfigIDByTreeID(found.tree)
  local info = configID and C_Traits.GetNodeInfo(configID, found.node)
  return info ~= nil and (info.activeRank or 0) > 0
end

local function SpellKnown()
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(SPELL) end
  return IsPlayerSpell and IsPlayerSpell(SPELL) or false
end

-- Errors (a client without these calls, or a value it won't let an addon read) count as "not active",
-- so the addon keeps working as it would without the talent.
local function Active()
  local ok, known = pcall(SpellKnown)
  if ok and known then return true end
  local ok2, node = pcall(NodeActive)
  return ok2 and node or false
end

R.reagentEconomy = false

-- /rrf talent: what each check sees, to confirm the detection in game.
function R.EconomyReport()
  local function show(v) return v == nil and "nil" or tostring(v) end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(SPELL)
  R.Print(("Reagent Economy, spell %d (%s):"):format(SPELL, name or "the game doesn't know this spell"))
  local ok, known = pcall(SpellKnown)
  print("  spell known: " .. (ok and show(known) or "error: " .. show(known)))
  local ok2, node = pcall(function()
    found = found or FindNode()
    if not found then return "not found in the legacy trees" end
    local configID = C_Traits.GetConfigIDByTreeID(found.tree)
    local info = configID and C_Traits.GetNodeInfo(configID, found.node)
    return ("tree %d, node %d, rank %s / %s"):format(found.tree, found.node,
      show(info and info.activeRank), show(info and info.maxRanks))
  end)
  print("  talent node: " .. (ok2 and node or "error: " .. show(node)))
  print("  so the addon treats it as " .. (Active() and "|cff66dd66active|r" or "|cffff6060not active|r")
    .. (R.reagentEconomy ~= Active() and " (not applied yet: it updates within a second)" or ""))
end

function R.CheckReagentEconomy()
  local now = Active()
  if now == R.reagentEconomy then return end
  local changed = R.economyChecked -- not the first check of the session
  R.reagentEconomy = now
  R.economyChecked = true
  if R.db then
    R.UpdateTracked()
    R.CheckLow()
  end
  if changed then
    R.Print(now and R.ECONOMY_TEXT or "Reagent Economy is no longer active: buying and tracking reagents again.")
  end
end

-- Talent changes come in bursts of events: check once, a moment after the last.
local pending = false
local function Soon()
  if pending then return end
  pending = true
  C_Timer.After(0.5, function()
    pending = false
    R.CheckReagentEconomy()
  end)
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "TRAIT_CONFIG_LIST_UPDATED",
  "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CHANGED" }) do
  pcall(events.RegisterEvent, events, e) -- an event this client doesn't have is skipped
end
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    R.economyChecked = false
    R.CheckReagentEconomy() -- before the first warning check, so a talent never warns at login
    R.economyChecked = true
  else
    Soon()
  end
end)
