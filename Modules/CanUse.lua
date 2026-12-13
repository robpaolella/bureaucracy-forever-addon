-- CanUse: whether a class can use an item (#325, design C's council-cant-use; brief 4b): a loot
-- council item is put to a player only when they can use it. One rule, CanUse.Check(item, class):
-- false when the item lists classes ("Classes: Shaman, Warlock") and the class isn't one, when its
-- armour type isn't one the class wears, or its weapon type one the class can learn; true when the
-- item's data says the class can; nil when it can't tell (the item isn't known to the game yet, or the
-- class is unknown). A request is hidden only on false (conductor's decision, #43): an unknown item asks.
-- Source of the class tables: wago.tools' DB2 data for WoW Forever build 1.60.1.71346 (product wowf,
-- https://wago.tools/db2/ChrClasses?build=1.60.1.71346 for ArmorTypeMask, and
-- https://wago.tools/db2/SkillRaceClassInfo?build=1.60.1.71346 for each weapon skill's ClassMask, a
-- class counting when any row for any race lets it learn the skill, talents included (a shaman's two-
-- handed axes and maces); armour and weapon subclasses from ItemSubClass of the same build). Not seen
-- in the game: what the server lets each class equip, which may differ from the client's data.
-- The item's type is C_Item.GetItemInfoInstant's class and subclass (6th and 7th values); its class
-- list is the tooltip's "Classes: ..." line (ITEM_CLASSES_ALLOWED), read with C_TooltipInfo.GetItemByID
-- once the game has the item's data; the class is UnitClass's file name ("SHAMAN"). None of these
-- calls is checked on WoW Forever.
local _, ns = ...

local CanUse = {}
ns.CanUse = CanUse

local WEAPON, ARMOUR = 2, 4

-- Each class's armour subclasses, as ChrClasses.ArmorTypeMask's bits (0 miscellaneous, 1 cloth,
-- 2 leather, 3 mail, 4 plate, 5 cosmetic, 6 shields, 7 librams, 8 idols, 9 totems).
CanUse.ARMOUR = {
  WARRIOR = 127, PALADIN = 2303, HUNTER = 47, ROGUE = 39, PRIEST = 35, SHAMAN = 2671, MAGE = 35,
  WARLOCK = 35, DRUID = 2343,
}

-- Each class's weapon subclasses (0 one-handed axes, 1 two-handed axes, 2 bows, 3 guns, 4 one-handed
-- maces, 5 two-handed maces, 6 polearms, 7 one-handed swords, 8 two-handed swords, 10 staves, 13 fist
-- weapons, 15 daggers, 16 thrown, 18 crossbows, 19 wands), from SkillRaceClassInfo.
CanUse.WEAPONS = {
  WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
  PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
  HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
  ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
  PRIEST = { 4, 10, 15, 19 },
  SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
  MAGE = { 7, 10, 15, 19 },
  WARLOCK = { 7, 10, 15, 19 },
  DRUID = { 4, 5, 6, 10, 13, 15 },
}

-- The words for a type a class can't use: the tag ("Plate") and the row's ("plate"), ItemSubClass's
-- verbose names. A subclass not named here (miscellaneous, cosmetic, fishing poles, exotics) isn't
-- judged.
CanUse.TYPES = {
  [ARMOUR] = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shields",
    [7] = "Librams", [8] = "Idols", [9] = "Totems" },
  [WEAPON] = { [0] = "One-Handed Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns",
    [4] = "One-Handed Maces", [5] = "Two-Handed Maces", [6] = "Polearms", [7] = "One-Handed Swords",
    [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers", [16] = "Thrown",
    [18] = "Crossbows", [19] = "Wands" },
}

-- The class's plural, for "Not for shamans (plate).".
CanUse.PLURALS = {
  WARRIOR = "warriors", PALADIN = "paladins", HUNTER = "hunters", ROGUE = "rogues", PRIEST = "priests",
  SHAMAN = "shamans", MAGE = "mages", WARLOCK = "warlocks", DRUID = "druids",
}

-- The player's class: its file name ("SHAMAN") and the name the game shows ("Shaman"), or nil.
function CanUse.PlayerClass()
  if not UnitClass then return nil end
  local shown, file = UnitClass("player")
  if type(file) ~= "string" or not CanUse.ARMOUR[file] then return nil end
  return file, shown
end

local function classesPattern()
  local words = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
  return "^" .. words:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
end

-- The classes the item's tooltip lists, as the game writes them, or false for none; nil while the
-- game doesn't have the item's data (its tooltip may not hold the line yet).
function CanUse.Classes(item)
  if not ns.GetItemInfo(item) then return nil end
  local get = C_TooltipInfo and C_TooltipInfo.GetItemByID
  local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
  if not (get and id) then return nil end
  local ok, data = pcall(get, id)
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines == 0 then return nil end
  local pattern = classesPattern()
  for _, line in ipairs(data.lines) do
    local text = line.leftText
    if issecretvalue and issecretvalue(text) then return nil end
    local list = type(text) == "string" and text:match(pattern)
    if list then
      local names = {}
      for name in list:gmatch("[^,]+") do names[#names + 1] = strtrim(name) end
      return names
    end
  end
  return false
end

-- Whether class (a file name, "SHAMAN", and the name the game shows, "Shaman"; the player's by
-- default) can use item (an id or item text):
-- true, false and why, or nil when it can't tell. why is { tag, words }: the item's type ("Plate",
-- "plate"), or for a class list no tag and the classes it names ("Warrior, Paladin only").
function CanUse.Check(item, class, shown)
  if not class then class, shown = CanUse.PlayerClass() end
  if not (class and CanUse.ARMOUR[class]) then return nil end
  shown = shown or class:sub(1, 1) .. class:sub(2):lower()
  local info = C_Item and C_Item.GetItemInfoInstant
  local kind, sub
  if info then kind, sub = select(6, info(item)) end
  local typeName = CanUse.TYPES[kind] and CanUse.TYPES[kind][sub]
  if typeName then
    local usable
    if kind == ARMOUR then
      usable = math.floor(CanUse.ARMOUR[class] / 2 ^ sub) % 2 == 1
    else
      usable = false
      for _, each in ipairs(CanUse.WEAPONS[class]) do usable = usable or each == sub end
    end
    if not usable then return false, { tag = typeName, words = typeName:lower() } end
  end
  local classes = CanUse.Classes(item)
  if classes then
    for _, name in ipairs(classes) do
      if name == shown then return true end
    end
    return false, { words = table.concat(classes, ", ") .. " only" }
  end
  if classes == nil then return nil end
  return true
end

-- "Not for shamans (plate).": why the player isn't asked, or nil.
function CanUse.Words(why, class)
  class = class or CanUse.PlayerClass()
  if not (why and CanUse.PLURALS[class]) then return nil end
  return "Not for " .. CanUse.PLURALS[class] .. " (" .. why.words .. ")."
end
