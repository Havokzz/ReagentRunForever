local ADDON, R = ...

-- The route to a vendor, through Polestar's API for other addons (docs/API.md in Polestar's
-- repository), after checking Polestar.API.version.
--
-- Polestar's Lookup ranks every vendor that sells an item by travel time from the player and builds
-- a guide to the best one: a goto step and a buy step (Lookup.BuildGuide("item", itemID)). Our own
-- guide kind, "reagentrun", takes that guide, sets the buy to the reagent's target (a buy goal
-- counts what is in the bags, so it ticks once they hold that many) and adds every other tracked
-- reagent below its target as an optional buy at the same vendor.
--
-- The guide's id is lookup/reagentrun/<itemID> for the reagent the route was asked for, so asking
-- again for the same reagent refreshes the same tab instead of opening another.
--
-- One call is not on the API page: Engine.OpenTab, which opens the guide in a new tab, the way
-- Polestar's own Lookup does. The documented Engine.SetGuide would put it in the active tab, in
-- place of the leveling guide. OpenTab is checked before use and SetGuide is the fallback.

local KIND = "reagentrun"
local API_VERSION = 1

function R.RouteAvailable()
  local P = Polestar
  return type(P) == "table" and type(P.API) == "table" and P.API.version == API_VERSION
    and type(P.API.ReplaceSteps) == "function" and type(P.On) == "function"
    and type(P.Lookup) == "table" and type(P.Lookup.BuildGuide) == "function"
    and type(P.Lookup.RegisterPlanner) == "function" and type(P.RegisterGuide) == "function"
    and type(P.Engine) == "table" and type(P.Engine.SetGuide) == "function"
end

local function ByItem(item)
  for _, r in ipairs(R.reagents) do
    if r.item == item then return r end
  end
end

local function BuyGoal(steps, item)
  for _, step in ipairs(steps) do
    for i, goal in ipairs(step.goals or {}) do
      if goal.t == "buy" and goal.item == item then return goal, step, i end
    end
  end
end

-- Polestar's ranked sources of an item (Lookup.Sources: not on the API page, so checked and guarded).
-- Rows come best first: the ones this character can use, then by travel time plus effort.
local function Sources(item)
  local Lookup = Polestar.Lookup
  if type(Lookup.Sources) ~= "function" then return nil end
  local ok, list = pcall(Lookup.Sources, "item", item)
  return ok and type(list) == "table" and list or nil
end

-- The best vendor row for an item. Polestar's own pick (BestSource) weighs drops, quests and
-- vendors together, so a nearby mob that drops the reagent could win over a vendor that sells it.
local function BestVendor(list)
  local fallback
  for _, row in ipairs(list or {}) do
    if row.type == "vendor" and row.guideable then
      if row.available then return row end
      fallback = fallback or row
    end
  end
  return fallback
end

-- Whether the vendor `npc` is among an item's sellers. nil when Polestar can't say.
local function Sells(npc, item)
  local list = Sources(item)
  if not (list and npc) then return nil end
  for _, row in ipairs(list) do
    if row.type == "vendor" and row.src and row.src.npc == npc then return true end
  end
  return false
end

-- Polestar calls this to build the guide (and again for a saved tab after a /reload). `id` is the
-- item ID, as a number or a string.
local function BuildGuide(id)
  local first = ByItem(tonumber(id))
  if not first then return nil, "unknown" end

  -- BuildGuide's third argument (a ranked source row) isn't on the API page either: without a
  -- vendor row it builds from Polestar's own best source, and BuyGoal below catches a non-vendor one.
  local vendor = BestVendor(Sources(first.item))
  local def, err = Polestar.Lookup.BuildGuide("item", first.item, vendor)
  if not def then return nil, err end
  local buy, step, at = BuyGoal(def.steps, first.item)
  if not buy then return nil, "novendor" end -- not bought from a vendor: nothing to route to
  buy.count = R.Target(first)

  -- Polestar's vendor goals come without the spawn's height, and without it the router can't tell
  -- a vendor in Undercity from the ground above it: it sent a player standing next to Thomas
  -- Mordan up the lift and out to the Ruins. Lookup.SpawnZ (internal, so checked) reads the
  -- height from the NPC's spawn; it goes on every goal of the step at the vendor's spot.
  local SpawnZ = Polestar.Lookup.SpawnZ
  if buy.npc and buy.z == nil and type(SpawnZ) == "function" then
    local ok, z = pcall(SpawnZ, "npc", buy.npc, buy)
    if ok and type(z) == "number" then
      for _, goal in ipairs(step.goals) do
        if goal.z == nil and goal.map == buy.map and goal.x == buy.x and goal.y == buy.y then goal.z = z end
      end
    end
  end

  -- The other reagents below their target, at the same vendor if it sells them. When Polestar
  -- can't say, they're added as optional, so an unsold one doesn't hold the step open.
  for _, r in ipairs(R.tracked) do
    if r ~= first and R.Count(r) < R.Target(r) then
      local sells = Sells(buy.npc, r.item)
      if sells ~= false then
        at = at + 1
        table.insert(step.goals, at, {
          t = "buy", item = r.item, itemName = C_Item.GetItemNameByID(r.item) or r.name,
          count = R.Target(r), optional = (sells == nil) or nil,
          npc = buy.npc, npcName = buy.npcName,
          map = buy.map, x = buy.x, y = buy.y, f = buy.f, z = buy.z,
        })
      end
    end
  end

  return {
    title = "Reagent Run: " .. (buy.npcName or (C_Item.GetItemNameByID(first.item) or first.name)),
    category = "Reagent Run",
    steps = def.steps,
  }
end

local reasons = {
  nosource = "Polestar knows nowhere to get it",
  noguide = "Polestar can't build a route to its vendor",
  novendor = "Polestar knows no vendor that sells it",
  nolocation = "Polestar doesn't know where its vendor stands",
  unknown = "Polestar doesn't know this item",
}

-- The guides open in Polestar's tabs, from its TABS_CHANGED message.
local open = {}
local function OnTabsChanged(tabs)
  wipe(open)
  for _, t in ipairs(type(tabs) == "table" and tabs or {}) do
    if t.guideId then open[t.guideId] = true end
  end
end

-- Builds the guide, guarding against errors inside Polestar: a Lua error there shouldn't break ours.
local function Build(item)
  local ok, guide, err = pcall(Polestar.Lookup.BuildGuide, KIND, item)
  if not ok then return nil, "error: " .. tostring(guide) end
  return guide, err
end

local function Open(guideId)
  local E = Polestar.Engine
  if type(E.OpenTab) == "function" then
    local ok, index = pcall(E.OpenTab, guideId, true)
    if ok and index then return true end
    if ok then
      R.Print("Polestar has no free tab: close one and try again.")
      return false
    end
  end
  return E.SetGuide(guideId)
end

-- Opens a Polestar guide to the vendor for `reagent`, with every other tracked reagent below its
-- target added to the same stop. Returns true when the guide opened.
function R.Route(reagent)
  if not (reagent and R.RouteAvailable()) then return false end
  local name = C_Item.GetItemNameByID(reagent.item) or reagent.name

  local guide, err = Build(reagent.item)
  if not guide then
    R.Print(("no route for %s: %s."):format(name, reasons[err] or tostring(err)))
    return false
  end

  local ok, regErr, replaced
  if open[guide.id] then
    -- Already in a tab: that tab keeps the guide table it opened with, so give it the new steps
    -- (the nearest vendor may have changed), then select it.
    replaced = Polestar.API.ReplaceSteps(guide.id, guide.steps)
    if replaced then ok = Polestar.Engine.SetGuide(guide.id) end
  end
  if not replaced then
    -- Not open, or the open tab's guide isn't registered (its restore after a /reload failed).
    ok, regErr = Polestar.RegisterGuide(guide)
    if ok then ok = Open(guide.id) end
  end
  if not ok then
    R.Print(("Polestar couldn't open the route for %s%s."):format(name, regErr and (": " .. tostring(regErr)) or ""))
    return false
  end
  R.db.route = reagent.item
  return true
end

-- Forget the route once its reagent is back at its target (called after each bag check).
function R.ForgetRoute()
  local r = R.db.route and ByItem(R.db.route)
  if r and R.Count(r) < R.Target(r) then return end
  R.db.route = nil
end

-- Polestar rebuilds its saved guide tabs when it loads, before this addon has registered its guide
-- kind. So the route we last opened is registered again here, before Polestar reopens its tabs at
-- login, and its tab comes back after a /reload.
function R.RestoreRoute()
  if not (R.db.route and R.RouteAvailable()) then return end
  local guide = Build(R.db.route)
  if guide then pcall(Polestar.RegisterGuide, guide) end
end

-- That rebuild ran before login: no spells known yet (so no other reagents on it) and maybe no
-- player position (so maybe not the nearest vendor). A few seconds into the session, rebuild it
-- properly and give the reopened tab the new steps.
function R.RefreshRoute()
  local id = R.db.route
  if not (id and R.RouteAvailable()) then return end
  local guide = Build(id)
  if guide and open[guide.id] then pcall(Polestar.API.ReplaceSteps, guide.id, guide.steps) end
end

if R.RouteAvailable() then
  Polestar.Lookup.RegisterPlanner(KIND, BuildGuide)
  Polestar.On("TABS_CHANGED", OnTabsChanged)
end
