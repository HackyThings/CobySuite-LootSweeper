-- Sorting policy: useful unlocks, proven run loot and game sale limits.
-- "post" remains the internal key for Sellables. No saved tab migration.
local Rules = {}
CobysLootSweeper.Rules = Rules

local VENDOR, POST, KEEP, CANTSELL = "vendor", "post", "keep", "cantsell"
Rules.VENDOR, Rules.POST, Rules.KEEP, Rules.CANTSELL = VENDOR, POST, KEEP, CANTSELL

local QUALITY_POOR = 0
local QUALITY_EPIC = 4
local CLASS_WEAPON = 2
local CLASS_ARMOR = 4
local CLASS_MISC = 15

local function Out(bucket, reason, hard, values)
  return {
    bucket = bucket, reason = reason, hard = hard == true,
    value = values.value, vendorValue = values.vendor, ahValue = values.ah,
  }
end

-- The lot's vendor value and its AH value after the cut
local function Values(entry, facts, quote, settings)
  local count = facts.count or entry.count or 1
  local vendor = (facts.sellPrice or 0) * count
  local ah = quote and quote.best and math.floor(quote.best * count * (1 - (settings.cut or CobySuite_CobysLootSweeper.Utilities.AH_CUT))) or nil
  -- No AH estimate for what the AH won't take: bound or warbound
  if facts.bound or facts.accountBound then ah = nil end
  return { vendor = vendor, ah = ah, value = vendor }
end

local BIND_ON_EQUIP = 2   -- Enum.ItemBind.OnEquip

-- A Bind-on-Equip item not bound yet (it could still be auctioned)
function Rules.IsBoE(facts)
  return facts.bindType == BIND_ON_EQUIP and not facts.bound and not facts.accountBound
end

Rules.UNREAD_REASONS = {
  quest = "Cannot check whether this is a quest item",
  set = "Cannot check your saved equipment sets",
  warbound = "Cannot check this item's binding",
  collectible = "Cannot check your collection yet",
  decor = "Cannot check whether this is housing decor",
  anima = "Cannot check whether this adds anima",
  ["mount purchase"] = "Cannot check whether you own its Ottuk mount",
  recipe = "Cannot check whether you can learn this recipe",
  ["appearance token"] = "Cannot check this token's appearances",
}

-- Safety holds are separate from the useful purpose shown in Why.
local function HardKeep(entry, facts)
  if entry.hold == "mixed" then return "Includes items you already had; none of this stack will be sold" end
  if entry.hold then return "Cannot prove this came from your run; it will not be sold" end
  if not facts.loaded then return "Waiting for item details" end
  if facts.unread then return Rules.UNREAD_REASONS[facts.unread] or "Cannot check this item's use yet" end
  if facts.quest then return "Needed for a quest" end
  if facts.openable then return "Contains loot; open it first" end
  if facts.inSet then return "Saved in your equipment set" end
  if facts.collectible and facts.collectible.collected == nil then return "Waiting for your collection to load" end
  if facts.appearance == "unknown" then return "Waiting for your appearances to load" end
end

local function SoftKeep(facts)
  if facts.purpose then return facts.purpose end
  local c = facts.collectible
  if c and c.collected == false then return "You have not collected this " .. (c.kind or "item") end
  if facts.decor then return "Housing decor: you can place it more than once, so every copy is kept" end
  if facts.appearance == "missing" then return "You have not collected this appearance" end
end

-- Sellables (internal key "post", kept for saved sorts and bulk picks):
-- trade goods, gems, reagents and unbound Bind-on-Equip items. Prices are
-- estimates only and never move an item between the lists.
function Rules.IsSellable(facts)
  if facts.quality == QUALITY_POOR or facts.bound or facts.accountBound then return false end
  return Rules.IsBoE(facts) or facts.classID == 5 or facts.classID == 7
    or facts.classID == 3 or facts.reagent == true
end

-- An epic Miscellaneous item: a token, whose piece the game doesn't name
local function IsToken(facts)
  return facts.classID == CLASS_MISC and (facts.quality or 0) >= QUALITY_EPIC
end

-- Another class's token: its Classes line leaves this class out, or the game
-- says this character can't use it (Facts.otherClass)
local function OtherClassToken(facts)
  return IsToken(facts) and facts.otherClass == true
end

-- Why a vendor beats the AH, in gold where there is an AH value
local function MarketReason(values)
  if not values.ah then return Rules.NO_PRICE_REASON end
  if values.ah <= values.vendor then return "Vendor pays at least the AH estimate" end
  return string.format("Only %s more at the AH", CobysLootSweeper.Utilities.GoldShort(values.ah - values.vendor))
end

Rules.JUNK_REASON = "Gray item: players rarely buy these"
Rules.NO_PRICE_REASON = "No AH price"

local function VendorReason(facts, values)
  if facts.quality == QUALITY_POOR then return Rules.JUNK_REASON end
  if OtherClassToken(facts) then
    return facts.accountBound and "Not for this class; another character might use it" or "Not for your class"
  end
  if facts.accountBound then return "Warbound: another character might use it" end
  if facts.bound then
    if facts.appearance == "collected" then return "Appearance collected" end
    if facts.appearance == "none" then
      return IsToken(facts) and "Bound token: Loot Sweeper can't tell which look it gives" or "Bound, no look to collect"
    end
    return "Bound"
  end
  return MarketReason(values)
end

function Rules.Classify(entry, facts, quote, pref, settings, remembered)
  local values = Values(entry, facts, quote or {}, settings or {})
  local hard, use = HardKeep(entry, facts), SoftKeep(facts)
  -- Lead with the use, even for a mixed stack. The safety detail remains
  -- available to the menu and tooltip and is checked again before a sale.
  if hard then
    local r = Out(KEEP, use or hard, true, values)
    r.safety = hard
    return r
  end
  if use and not (pref == "sell" and not remembered) then return Out(KEEP, use, false, values) end
  if Rules.IsSellable(facts) then
    values.value = values.ah or 0
    return Out(POST, (facts.hasNoValue or (facts.sellPrice or 0) <= 0) and "Can be auctioned; vendors will not buy it"
      or (values.ah and "Compare the AH estimate with the vendor price"
      or "No AH price yet; you can still choose to vendor it"), false, values)
  end
  if facts.hasNoValue or (facts.sellPrice or 0) <= 0 then
    return Out(CANTSELL, "This item cannot be sold to a vendor", true, values)
  end
  return Out(VENDOR, pref == "sell" and not remembered and "You chose Not Protected"
    or VendorReason(facts, values), false, values)
end

-- Release only the displayed copies, never an item ID or a safety hold.
function Rules.CanUnprotect(row)
  for _, copy in ipairs(row.copies or { row }) do
    if HardKeep(copy.entry, copy.facts) then return false end
  end
  return true
end

Rules.CLASS_CONSUMABLE = 0
-- Eligible(..., accept, classified): may a reviewed sale take this item?
-- classified: the item's Classify result when the caller already has it (a
-- Pile row); without it the item is classified again (the seller's re-check)
function Rules.Eligible(entry, facts, quote, pref, settings, remembered, accept, classified)
  local row = classified or Rules.Classify(entry, facts, quote, pref, settings, remembered)
  local flags = { reagent = facts.reagent == true, usable = facts.usable == true,
    consumable = facts.classID == Rules.CLASS_CONSUMABLE,
    warbound = facts.accountBound == true,
    auction = row.ahValue ~= nil and row.ahValue > (row.vendorValue or 0) }
  if row.bucket == KEEP then
    return false, row.hard and "protected" or "held", row.reason, flags
  end
  if facts.hasNoValue or (facts.sellPrice or 0) <= 0 then
    return false, "novendor", "This item cannot be sold to a vendor", flags
  end
  if accept and accept.bucket and row.bucket ~= accept.bucket then
    return false, "tab", "On another tab", flags
  end
  return true, nil, nil, flags
end

-- The quick-sell group of a Vendor row
function Rules.Group(facts)
  if facts.quality == QUALITY_POOR then return "junk" end
  if facts.accountBound then return "warbound" end
  if not facts.bound then return "tradeable" end
  if facts.classID == CLASS_WEAPON or facts.classID == CLASS_ARMOR then return "bound" end
  return "other"
end

-- No vendor buys it and nothing else protects it (a hard protection, or a
-- use the player hasn't overruled with Not Protected)
function Rules.Deletable(entry, facts, pref, remembered)
  if not facts.loaded then return false end
  if not (facts.hasNoValue or (facts.sellPrice or 0) <= 0) then return false end
  if HardKeep(entry, facts) then return false end
  if SoftKeep(facts) and not (pref == "sell" and not remembered) then return false end
  return true
end

-- The settings the rules read: the auction house's cut
function Rules.Settings()
  return { cut = CobySuite_CobysLootSweeper.Utilities.AH_CUT }
end
