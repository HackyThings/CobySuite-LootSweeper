-------------------------------------------------------------------------------
-- Facts: what the game says about one item in the bags, for the rules
--
-- Read(bag, slot, info) returns a facts table, or nil when the slot is gone:
--   loaded       item info was ready (false: the rules keep it and wait)
--   itemID, link, name, icon, quality, count, sellPrice, classID,
--   bindType, equipLoc
--   bound        C_Item.IsBound (false means it can be traded or posted)
--   warbound     warbound until equipped (this copy, IsBoundToAccountUntilEquip)
--   accountBound bound to the warband or account in any way: bind type 7, 8
--                or 9, C_Item.IsItemBindToAccount, or warbound; another of
--                the player's characters could use it, and the AH can't
--   quest        a quest item or quest starter
--   inSet        in an equipment set
--   openable, hasNoValue (from the slot)
--   appearance   "collected", "missing", "unknown" (not readable yet) or
--                "none" (no look to collect: jewelry, trinkets, non-gear)
--   collectible  nil, or { kind = "mount" | "pet" | "toy", collected }
--   decor        housing decor (an item of the Housing class the catalog files as
--                decor): true, or nil. Decor can be placed any number of times,
--                so it is protected whether or not one is owned
--   level        gear only (a slot with a look, neck, finger, trinket): its
--                real item level in this bag slot (GetCurrentItemLevel), nil
--                for anything else
--   unread       nil, or the first protection the game wouldn't answer
--                ("quest", "set", "warbound", "collectible", "decor", "anima",
--                "mount purchase", "recipe", "appearance token": the call
--                errored or answered in secret); a hard Keep (FACT-01,
--                Task #311). A real "no" (not a mount, not in a set) is no
--                failure
--   purpose      what it can unlock (anima, a recipe to learn, an Ottuk mount
--                to buy, appearances to learn), the Why of a soft Keep, or nil
--   hasUse       it has a Use spell
--   usable       it has a Use spell and this character can use it now
--   forMyClass   for an epic Miscellaneous item with a Use (a token) only: true when
--                its "Classes:" line names this character's class, false
--                when it names others only, nil without such a line
--   classToken   a Use, and meant for this character's class: its Classes
--                line says so, or (no line) it is usable and
--                C_Item.IsItemSpecificToPlayerClass agrees
--   otherClass   a Use meant for other classes: the Classes line leaves
--                this class out, or (no line) the game says it can't be used
-- Every client call goes through Facts._test.seams and fails soft: a call
-- that errors leaves its fact unknown, which the rules treat as Keep.
-------------------------------------------------------------------------------
local Facts = {}
CobysLootSweeper.Facts = Facts

local Utilities = CobysLootSweeper.Utilities
local Try, IsSecret = Utilities.Try, Utilities.IsSecret

-- Equip slots that carry a look the wardrobe can collect
local APPEARANCE_SLOTS = {
  INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_BODY = true, INVTYPE_CHEST = true,
  INVTYPE_ROBE = true, INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true,
  INVTYPE_WRIST = true, INVTYPE_HAND = true, INVTYPE_CLOAK = true, INVTYPE_WEAPON = true,
  INVTYPE_SHIELD = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true,
  INVTYPE_WEAPONOFFHAND = true, INVTYPE_HOLDABLE = true, INVTYPE_RANGED = true,
  INVTYPE_RANGEDRIGHT = true, INVTYPE_TABARD = true,
}
Facts.APPEARANCE_SLOTS = APPEARANCE_SLOTS

local seams = {
  ItemInfo = function(link) return C_Item.GetItemInfo(link) end,
  IsBound = function(loc) return C_Item.IsBound(loc) end,
  IsWarbound = function(loc) return C_Item.IsBoundToAccountUntilEquip(loc) end,
  QuestInfo = function(bag, slot) return C_Container.GetContainerItemQuestInfo(bag, slot) end,
  InSet = function(bag, slot) return C_Container.GetContainerItemEquipmentSetInfo(bag, slot) end,
  ItemLevel = function(loc) return C_Item.GetCurrentItemLevel(loc) end,
  TransmogItem = function(link) return C_TransmogCollection.GetItemInfo(link) end,
  CanCollect = function(sourceID) return C_TransmogCollection.PlayerCanCollectSource(sourceID) end,
  SourceInfo = function(sourceID) return C_TransmogCollection.GetAppearanceInfoBySource(sourceID) end,
  MountFromItem = function(itemID) return C_MountJournal.GetMountFromItem(itemID) end,
  MountCollected = function(mountID) return select(11, C_MountJournal.GetMountInfoByID(mountID)) end,
  PetSpecies = function(itemID) return select(13, C_PetJournal.GetPetInfoByItemID(itemID)) end,
  PetOwned = function(speciesID) return C_PetJournal.GetNumCollectedInfo(speciesID) end,
  ToyInfo = function(itemID) return C_ToyBox.GetToyInfo(itemID) end,
  HasToy = function(itemID) return PlayerHasToy(itemID) end,
  DecorEntry = function(itemID) return C_HousingCatalog.GetCatalogEntryInfoByItem(itemID) end,
  Anima = function(itemID) return C_Item.IsAnimaItemByID(itemID) end,
  LearnSet = function(itemID) return C_Item.GetItemLearnTransmogSet(itemID) end,
  SetInfo = function(setID) return C_TransmogSets.GetSetInfo(setID) end,
  Professions = function()
    local out = {}
    for _, index in pairs({ GetProfessions() }) do
      local _, _, _, _, _, _, skillLine = GetProfessionInfo(index)
      if skillLine then out[skillLine] = true end
    end
    return out
  end,
  KnownText = function() return ITEM_SPELL_KNOWN end,
  SpellCached = function(id) return C_Spell.IsSpellDataCached(id) end,
  RequestSpell = function(id) C_Spell.RequestLoadSpellData(id) end,
  ItemSpell = function(link) return C_Item.GetItemSpell(link) end,
  IsUsable = function(link) return C_Item.IsUsableItem(link) end,
  ForMyClass = function(link) return C_Item.IsItemSpecificToPlayerClass(link) end,
  BindToAccount = function(link) return C_Item.IsItemBindToAccount(link) end,
  TooltipLines = function(bag, slot)
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    return data and data.lines
  end,
  PlayerClass = function() return (UnitClass("player")) end,
  ClassesFormat = function() return ITEM_CLASSES_ALLOWED end,
}
Facts._test = { seams = seams }

local ClassFacts   -- forward (defined below Read)

local function Bool(ok, value)
  if not ok or IsSecret(value) or type(value) ~= "boolean" then return nil end
  return value
end

-- A protection read that failed: the first one is kept in facts.unread
local function Unread(facts, what)
  facts.unread = facts.unread or what
end

-- The look: "collected" only for a permanently collected source, or a look
-- collected with no conditional hold on this source
function Facts.Appearance(link, equipLoc)
  if not APPEARANCE_SLOTS[equipLoc or ""] then return "none" end
  local ok, _, sourceID = Try(seams.TransmogItem, link)
  if not ok or type(sourceID) ~= "number" or IsSecret(sourceID) then return "unknown" end
  local okS, info = Try(seams.SourceInfo, sourceID)
  if not okS or type(info) ~= "table" or Utilities.IsSecretTable(info) then return "unknown" end
  if info.sourceIsCollectedPermanent == true then return "collected" end
  if info.appearanceIsCollected == true and info.sourceIsCollectedConditional ~= true then
    return "collected"
  end
  local okC, ready, canCollect = Try(seams.CanCollect, sourceID)
  if Bool(okC, ready) ~= true or Bool(okC, canCollect) == nil then return "unknown" end
  return canCollect and "missing" or "none"
end

-- Mount, Pet, Toy: the collectible, or nil and true when the lookup itself
-- failed (nil from the game is "not one")
local function Failed(ok, value)
  return not ok or IsSecret(value) or (value ~= nil and type(value) ~= "number")
end

local function Mount(itemID)
  local ok, mountID = Try(seams.MountFromItem, itemID)
  if Failed(ok, mountID) then return nil, true end
  if mountID == nil then return nil end
  local okC, collected = Try(seams.MountCollected, mountID)
  return { kind = "mount", collected = Bool(okC, collected) }
end

local function Pet(itemID)
  local ok, speciesID = Try(seams.PetSpecies, itemID)
  if Failed(ok, speciesID) then return nil, true end
  if speciesID == nil or speciesID <= 0 then return nil end
  local okN, owned = Try(seams.PetOwned, speciesID)
  if not okN or type(owned) ~= "number" then return { kind = "pet", collected = nil } end
  return { kind = "pet", collected = owned > 0 }
end

local function Toy(itemID)
  local ok, toyItemID = Try(seams.ToyInfo, itemID)
  if Failed(ok, toyItemID) then return nil, true end
  if toyItemID ~= itemID then return nil end
  local okH, has = Try(seams.HasToy, itemID)
  return { kind = "toy", collected = Bool(okH, has) }
end

-- Collectible(itemID, classID) -> collectible, failed: failed when no kind
-- was found and a lookup couldn't be read
function Facts.Collectible(itemID, classID)
  if classID ~= 15 and classID ~= 17 then
    return Toy(itemID)
  end
  local mount, mountFailed = Mount(itemID)
  if mount then return mount end
  local pet, petFailed = Pet(itemID)
  if pet then return pet end
  local toy, toyFailed = Toy(itemID)
  if toy then return toy end
  return nil, mountFailed or petFailed or toyFailed
end

-- Housing decor (documented: C_HousingCatalog.GetCatalogEntryInfoByItem(item)
-- answers a catalog entry whose entryType is Enum.HousingCatalogEntryType.Decor,
-- 1, or nil for an item that is no catalog object). Only items of the Housing
-- class (20) are asked. A Decor-subclass item (0) always has an entry, so a nil
-- answer for it means the catalog is not loaded yet: failed, never "not decor"
local CLASS_HOUSING, SUBCLASS_DECOR, ENTRY_DECOR = 20, 0, 1

-- Decor(itemID, classID, subClassID) -> decor, failed
function Facts.Decor(itemID, classID, subClassID)
  if classID ~= CLASS_HOUSING then return nil end
  local ok, entry = Try(seams.DecorEntry, itemID)
  if not ok or IsSecret(entry) then return nil, true end
  if entry == nil then return nil, subClassID == SUBCLASS_DECOR end
  if type(entry) ~= "table" or Utilities.IsSecretTable(entry) then return nil, true end
  local okT, entryType = pcall(function() return entry.entryType end)
  if not okT or IsSecret(entryType) or type(entryType) ~= "number" then return nil, true end
  return entryType == ENTRY_DECOR or nil
end

-- Quest(bag, slot) -> quest, failed: the game always answers with a table
local function Quest(bag, slot)
  local ok, q = Try(seams.QuestInfo, bag, slot)
  if not ok or type(q) ~= "table" or Utilities.IsSecretTable(q) then return nil, true end
  return q.isQuestItem == true or type(q.questID) == "number"
end

-- Gear: an equip slot that has a look, or neck, finger, trinket
function Facts.IsGearSlot(equipLoc)
  return APPEARANCE_SLOTS[equipLoc or ""] == true or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_FINGER"
    or equipLoc == "INVTYPE_TRINKET"
end

-- The real item level of gear in a bag slot, or nil
local function GearLevel(loc, equipLoc)
  if not Facts.IsGearSlot(equipLoc) then return nil end
  local ok, level = Try(seams.ItemLevel, loc)
  if not ok or type(level) ~= "number" or IsSecret(level) or level <= 0 then return nil end
  return level
end

local function ItemInfoFacts(facts, link)
  local ok, name, _, quality, _, _, _, _, _, equipLoc, icon, sellPrice, classID, subClassID, bindType,
    _, _, isCraftingReagent = Try(seams.ItemInfo, link)
  if not ok or name == nil or IsSecret(name) then return false end
  facts.name, facts.quality, facts.equipLoc, facts.icon = name, quality, equipLoc, icon
  facts.sellPrice = type(sellPrice) == "number" and sellPrice or 0
  facts.classID, facts.subClassID, facts.bindType = classID, subClassID, bindType
  facts.reagent = isCraftingReagent == true   -- a crafting reagent (counted in a bulk sale's review)
  return true
end

-- info: the slot's C_Container.GetContainerItemInfo table
function Facts.Read(bag, slot, info)
  if type(info) ~= "table" then return nil end
  local link, itemID = info.hyperlink, info.itemID
  local facts = {
    itemID = itemID, link = link, count = info.stackCount, icon = info.iconFileID,
    quality = info.quality, openable = info.hasLoot == true, hasNoValue = info.hasNoValue == true,
    name = info.itemName,
  }
  facts.loaded = ItemInfoFacts(facts, link)
  local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
  local okB, bound = Try(seams.IsBound, loc)
  facts.bound = Bool(okB, bound)
  if facts.bound == nil then facts.bound = info.isBound == true end
  local okW, warbound = Try(seams.IsWarbound, loc)
  facts.warbound = Bool(okW, warbound)
  if facts.warbound == nil then Unread(facts, "warbound") end
  facts.warbound = facts.warbound == true
  local questFailed
  facts.quest, questFailed = Quest(bag, slot)
  if questFailed then Unread(facts, "quest") end
  local okS, inSet = Try(seams.InSet, bag, slot)
  facts.inSet = Bool(okS, inSet)
  if facts.inSet == nil then Unread(facts, "set") end
  facts.inSet = facts.inSet == true
  if facts.loaded then
    facts.appearance = Facts.Appearance(link, facts.equipLoc)
    local collectibleFailed
    facts.collectible, collectibleFailed = Facts.Collectible(itemID, facts.classID)
    if collectibleFailed then Unread(facts, "collectible") end
    local decorFailed
    facts.decor, decorFailed = Facts.Decor(itemID, facts.classID, facts.subClassID)
    if decorFailed then Unread(facts, "decor") end
    facts.level = GearLevel(loc, facts.equipLoc)
    facts.usable, facts.hasUse = Facts.Usable(link)
    facts.accountBound = facts.warbound or Facts.AccountBound(link, facts.bindType)
    ClassFacts(facts, bag, slot, link)
    Facts.Purpose(facts, bag, slot)
  end
  return facts
end

-- usable, hasUse: whether this character can use the Use spell (the game's
-- own answer; nil when it can't be read, never taken as "no": FACT-01), and
-- whether the item has one
function Facts.Usable(link)
  local okS, spellName = Try(seams.ItemSpell, link)
  if not okS or spellName == nil or IsSecret(spellName) then return false, false end
  local okU, usable = Try(seams.IsUsable, link)
  return Bool(okU, usable), true
end

-- The classes an item's tooltip allows ("Classes: Hunter, Mage, Druid"),
-- matched against the game's own format string, so any language works:
-- true when this character's class is named, false when only others are,
-- nil when there is no such line or it can't be read
function Facts.ClassesAllow(bag, slot)
  local okF, format = Try(seams.ClassesFormat)
  local okP, mine = Try(seams.PlayerClass)
  if not okF or type(format) ~= "string" or not okP or type(mine) ~= "string" or IsSecret(mine) then return nil end
  local prefix = format:match("^(.-)%%s")
  if not prefix or prefix == "" then return nil end
  local ok, lines = Try(seams.TooltipLines, bag, slot)
  if not ok or type(lines) ~= "table" or Utilities.IsSecretTable(lines) then return nil end
  for _, line in ipairs(lines) do
    local text = type(line) == "table" and line.leftText
    if type(text) == "string" and not IsSecret(text) then
      text = CobySuite_CobysLootSweeper.Utilities.StripColors(text)
      if text:sub(1, #prefix) == prefix then
        for name in text:sub(#prefix + 1):gmatch("[^,]+") do
          if strtrim(name) == mine then return true end
        end
        return false
      end
    end
  end
  return nil
end

-- forMyClass, classToken and otherClass: only epic Miscellaneous items
-- with a Use (tokens) are looked at, so ordinary rows cost no tooltip read
ClassFacts = function(facts, bag, slot, link)
  if facts.classID ~= 15 or (facts.quality or 0) < 4 or not facts.hasUse then return end
  facts.forMyClass = Facts.ClassesAllow(bag, slot)
  if facts.forMyClass ~= nil then
    facts.classToken = facts.forMyClass
    facts.otherClass = not facts.forMyClass
    return
  end
  if facts.usable then
    local okC, mine = Try(seams.ForMyClass, link)
    facts.classToken = Bool(okC, mine) == true
  end
  facts.otherClass = facts.usable == false
end

-- Bound to the warband or account (bind types ToWoWAccount 7, ToBnetAccount
-- 8, ToBnetAccountUntilEquipped 9)
local ACCOUNT_BINDS = { [7] = true, [8] = true, [9] = true }
function Facts.AccountBound(link, bindType)
  if ACCOUNT_BINDS[bindType or -1] then return true end
  local ok, bound = Try(seams.BindToAccount, link)
  return Bool(ok, bound) == true
end

-- Small exceptions whose uses have no general item-to-reward API.
local SYSTEM_USES = {
  [188957] = "Used to make mounts and pets in Zereth Mortis",
  [189178] = "Used to make mounts in Zereth Mortis",
}
local MOUNT_COSTS = {
  [193633] = 1658, [193696] = 1658, [193708] = 1658,
  [195496] = 1546, [195502] = 1546,
}
local RECIPE_PROFESSION = {
  [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185,
  [6] = 171, [8] = 333, [9] = 356, [10] = 755, [11] = 773,
}

-- The recipe spells Recipe asked the game to load: only their load result
-- is worth a fresh look at the pile (Pile's listener takes each one once)
local requestedSpells = {}
function Facts.TakeRequestedSpell(spellID)
  if spellID == nil or not requestedSpells[spellID] then return false end
  requestedSpells[spellID] = nil
  return true
end

function Facts.Recipe(facts, bag, slot)
  local ok, lines = Try(seams.TooltipLines, bag, slot)
  local okK, known = Try(seams.KnownText)
  if not ok or type(lines) ~= "table" or Utilities.IsSecretTable(lines)
      or not okK or IsSecret(known) or type(known) ~= "string" then return nil end
  local okS, _, spell = Try(seams.ItemSpell, facts.link)
  if not okS or IsSecret(spell) or type(spell) ~= "number" then return nil end
  if Bool(Try(seams.SpellCached, spell)) ~= true then
    requestedSpells[spell] = true
    pcall(seams.RequestSpell, spell)
    return nil
  end
  for _, line in ipairs(lines) do
    if type(line) ~= "table" or Utilities.IsSecretTable(line) then return nil end
    local text = line.leftText
    if IsSecret(text) then return nil end
    if type(text) == "string" and CobySuite_CobysLootSweeper.Utilities.StripColors(text) == known then
      return false
    end
  end
  local profession = RECIPE_PROFESSION[facts.subClassID]
  if not profession then return false end
  local okP, mine = Try(seams.Professions)
  if not okP or type(mine) ~= "table" or Utilities.IsSecretTable(mine) then return nil end
  return mine[profession] == true
end

function Facts.Purpose(facts, bag, slot)
  local anima = Bool(Try(seams.Anima, facts.itemID))
  if anima == nil then Unread(facts, "anima")
  elseif anima then facts.purpose = "Adds anima for covenant rewards and upgrades"; return end
  if SYSTEM_USES[facts.itemID] then facts.purpose = SYSTEM_USES[facts.itemID]; return end
  local mount = MOUNT_COSTS[facts.itemID]
  if mount then
    local collected = Bool(Try(seams.MountCollected, mount))
    if collected == nil then Unread(facts, "mount purchase")
    elseif not collected then facts.purpose = "Trades for an Ottuk mount you have not collected" end
    return
  end
  if facts.classID == 9 then
    local needed = Facts.Recipe(facts, bag, slot)
    if needed == nil then Unread(facts, "recipe")
    elseif needed then facts.purpose = "You can learn this recipe for your profession" end
    return
  end
  local ok, setID = Try(seams.LearnSet, facts.itemID)
  if Failed(ok, setID) then Unread(facts, "appearance token"); return end
  if not setID or setID <= 0 then return end
  local okS, set = Try(seams.SetInfo, setID)
  if not okS or type(set) ~= "table" or Utilities.IsSecretTable(set)
      or type(set.collected) ~= "boolean" or type(set.validForCharacter) ~= "boolean" then
    Unread(facts, "appearance token")
  elseif not set.collected and set.validForCharacter then
    facts.purpose = "Teaches appearances you have not collected"
  end
end
