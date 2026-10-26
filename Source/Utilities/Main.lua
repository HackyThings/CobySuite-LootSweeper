local Utilities = CobysLootSweeper.Utilities

---------------------------------------------------------------------------
-- Addon-specific: chat output (branded prefix)
---------------------------------------------------------------------------
Utilities.Message = CobySuite_CobysLootSweeper.Chat.NewMessenger({
  prefix = "[Coby's Loot Sweeper]",
  color = CobysLootSweeper.BRAND_COLOR,
})

---------------------------------------------------------------------------
-- Guards for client reads (12.x can hand addons secret values)
---------------------------------------------------------------------------
-- True when the value is secret (unreadable to addon code); the shared
-- check, kept as a field here so suites can script it
function Utilities.IsSecret(value) return CobySuite_CobysLootSweeper.Utilities.IsSecret(value) end

-- True when the table itself is secret
function Utilities.IsSecretTable(value) return CobySuite_CobysLootSweeper.Utilities.IsSecretTable(value) end

-- Guarded(what): true (and logged) while a development scene shows sample
-- panels (CobysLootSweeper.SceneGuard, set only by Source/Tests/Verify):
-- every operation that sells, deletes, uses, forgets or changes the
-- player's lists refuses then, whatever button or menu reached it
function Utilities.Guarded(what)
  if not CobysLootSweeper.SceneGuard then return false end
  CobysLootSweeper.Debug.Log("UI", "Refused while a scene shows: %s", tostring(what))
  return true
end

-- pcall that keeps every return value: ok, ...
function Utilities.Try(fn, ...)
  if type(fn) ~= "function" then return false, "not a function" end
  return pcall(fn, ...)
end

-- A whole positive number (an item ID, a count)
function Utilities.IsPositiveInteger(value)
  return CobySuite_CobysLootSweeper.Utilities.IsWholeNumber(value, 1)
end

-- "12g", "3s 40c": the plain money text used in lists and messages
function Utilities.Money(copper)
  if type(copper) ~= "number" or copper <= 0 then return "0c" end
  return CobySuite_CobysLootSweeper.Utilities.FormatMoneyText(copper)
end

-- When something happened, short: "today 4:32 PM", "yesterday 9:05 AM",
-- "Sep 28"; nil for no time
function Utilities.When(stamp, now)
  if type(stamp) ~= "number" then return nil end
  now = now or time()
  local day = date("%Y%m%d", stamp)
  local clock = (date("%I:%M %p", stamp):gsub("^0", ""))
  if day == date("%Y%m%d", now) then return "today " .. clock end
  if day == date("%Y%m%d", now - 86400) then return "yesterday " .. clock end
  return date("%b ", stamp) .. tonumber(date("%d", stamp))
end

-- A saved record's item name, from its link ("item 1234" without one): the
-- History and Ignored tables
function Utilities.LinkName(link, itemID)
  return type(link) == "string" and link:match("%[(.-)%]") or ("item " .. tostring(itemID))
end

-- Gear's item level from its link (the looted copy's own level), cached per
-- link; nil for anything that isn't gear
local levels = {}
function Utilities.LinkLevel(link)
  if type(link) ~= "string" then return nil end
  if levels[link] == nil then
    local level = false
    local ok, _, _, _, equipLoc = pcall(C_Item.GetItemInfoInstant, link)
    if ok and CobysLootSweeper.Facts.IsGearSlot(equipLoc) then
      local okL, actual = pcall(C_Item.GetDetailedItemLevelInfo, link)
      if okL and type(actual) == "number" and actual > 0 then level = actual end
    end
    levels[link] = level
  end
  return levels[link] or nil
end

-- Compact money for list columns: whole gold at or above 1g, silver and copper below
function Utilities.GoldShort(copper)
  if type(copper) ~= "number" or copper <= 0 then return "-" end
  local gold = copper / 10000
  if gold >= 100 then return BreakUpLargeNumbers(math.floor(gold)) .. "g" end
  if gold >= 1 then return string.format("%.0fg", gold) end
  return CobySuite_CobysLootSweeper.Utilities.FormatMoneyText(copper)
end
