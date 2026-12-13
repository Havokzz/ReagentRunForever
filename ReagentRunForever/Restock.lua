local ADDON, R = ...

-- Restock: at a vendor that sells a tracked reagent, buy up to its target. Buys are spread a little
-- over time (one BuyMerchantItem call every BUY_GAP seconds) and stop if the vendor closes.
-- With autoBuy off, a popup asks first.

local BUY_GAP = 0.2
local CONFIRM = "REAGENTRUNFOREVER_CONFIRM"

R.atMerchant = false

local function ItemInfo(index)
  -- The Vanilla vendor window uses the global; C_MerchantFrame is the newer form of the same call.
  if GetMerchantItemInfo then
    local _, _, price, stackCount, numAvailable, isPurchasable, _, extendedCost = GetMerchantItemInfo(index)
    return price or 0, stackCount or 1, numAvailable or -1, isPurchasable ~= false, extendedCost
  end
  local info = C_MerchantFrame.GetItemInfo(index)
  return info.price, info.stackCount, info.numAvailable, info.isPurchasable, info.hasExtendedCost
end

local function Money(copper)
  if GetCoinTextureString then return GetCoinTextureString(copper) end
  return ("%dg %ds %dc"):format(copper / 10000, (copper / 100) % 100, copper % 100)
end

-- What to buy here: { { index, reagent, quantity, cost }, ... } and the total cost. Quantities are
-- cut to what is in stock and to what the gold above the floor pays for.
local function Plan()
  local byItem = {}
  for _, r in ipairs(R.tracked) do byItem[r.item] = r end

  local plan, total = {}, 0
  local planned = {} -- [itemID] = quantity: a vendor may list the same item twice
  local budget = GetMoney() - (R.db.goldFloor or 0)
  for index = 1, GetMerchantNumItems() do
    local r = byItem[GetMerchantItemID(index)]
    local need = r and R.Target(r) - R.Count(r) - (planned[r.item] or 0) or 0
    if need > 0 then
      local price, stackCount, numAvailable, purchasable, extendedCost = ItemInfo(index)
      stackCount = math.max(1, stackCount)
      if purchasable and not extendedCost and numAvailable ~= 0 then
        -- Bought in whole bundles of stackCount (nearly every reagent is sold one at a time).
        local quantity = math.ceil(need / stackCount) * stackCount
        if numAvailable > 0 then quantity = math.min(quantity, numAvailable * stackCount) end
        local each = price / stackCount
        if each > 0 then
          local affordable = math.floor(math.max(0, budget) / each / stackCount) * stackCount
          quantity = math.min(quantity, affordable)
        end
        if quantity > 0 then
          local cost = math.floor(each * quantity + 0.5)
          plan[#plan + 1] = { index = index, reagent = r, quantity = quantity, cost = cost }
          total, budget = total + cost, budget - cost
          planned[r.item] = (planned[r.item] or 0) + quantity
        end
      end
    end
  end
  return plan, total
end

local function Describe(plan)
  local parts = {}
  for _, p in ipairs(plan) do
    parts[#parts + 1] = ("%d %s"):format(p.quantity, C_Item.GetItemNameByID(p.reagent.item) or p.reagent.name)
  end
  return table.concat(parts, ", ")
end

-- Each purchase is split into calls of at most GetMerchantItemMaxStack.
local function Buy(plan, total)
  local calls = {}
  for _, p in ipairs(plan) do
    local left = p.quantity
    local max = math.max(1, GetMerchantItemMaxStack(p.index) or left)
    while left > 0 do
      local n = math.min(left, max)
      calls[#calls + 1] = { index = p.index, item = p.reagent.item, quantity = n }
      left = left - n
    end
  end

  local i = 0
  local function Next()
    i = i + 1
    local c = calls[i]
    -- The vendor's list may have changed under us: only buy if the slot still holds the item.
    if not (c and R.atMerchant and GetMerchantItemID(c.index) == c.item) then return end
    BuyMerchantItem(c.index, c.quantity)
    if calls[i + 1] then C_Timer.After(BUY_GAP, Next) end
  end
  Next()
  R.Print(("buying %s (%s)"):format(Describe(plan), Money(total)))
end

StaticPopupDialogs[CONFIRM] = {
  text = "Reagent Run: buy %s for %s?",
  button1 = "Buy",
  button2 = "Skip",
  OnAccept = function(_, data)
    if R.atMerchant then Buy(data.plan, data.total) end
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

function R.Restock()
  if not R.atMerchant or #R.tracked == 0 then return end
  local plan, total = Plan()
  if #plan == 0 then return end
  if R.db.autoBuy then
    Buy(plan, total)
  else
    StaticPopup_Show(CONFIRM, Describe(plan), Money(total), { plan = plan, total = total })
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_CLOSED")
events:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" then
    R.atMerchant = true
    R.UpdateTracked()
    -- The vendor's list can take a moment to fill in.
    C_Timer.After(0.1, R.Restock)
  else
    R.atMerchant = false
    StaticPopup_Hide(CONFIRM)
    if R.CheckLow then R.CheckLow() end
  end
end)
