-- Tracking: master loot hand-outs, followed until the game confirms them (#8).
-- A failed hand-out reports no error. Success shows only as LOOT_SLOT_CLEARED (fires twice)
-- and the chat line "X receives loot: [item]" (with "x2" for stacks), so each attempt waits for
-- both, and reports "unconfirmed" if they don't both come in time (beta results: #3).
local _, ns = ...

local Tracking = {}
ns.Tracking = Tracking

-- Seconds to wait for the game's confirmation. One setting, easy to tune after live tests.
Tracking.confirmWait = 5

-- The loot window as the add-on reads it: the game's, or a Test drop's made-up one (#108) in
-- LootWindow.fake = { slots = { { link, quality, guid } }, candidates = function(slot) -> names, give }.
-- Every read of the window and every hand-out goes through here, so a Test drop hands out nothing
-- for real.
local LootWindow = {}
ns.LootWindow = LootWindow

function LootWindow.NumItems()
  return LootWindow.fake and #LootWindow.fake.slots or GetNumLootItems()
end

function LootWindow.SlotLink(slot)
  if LootWindow.fake then return (LootWindow.fake.slots[slot] or {}).link end
  return GetLootSlotLink(slot)
end

-- The game's GetLootSlotInfo values this add-on reads: quantity (3rd) and quality (4th here).
function LootWindow.SlotInfo(slot)
  if LootWindow.fake then
    local s = LootWindow.fake.slots[slot] or {}
    return nil, nil, 1, nil, s.quality
  end
  return GetLootSlotInfo(slot)
end

function LootWindow.SourceInfo(slot)
  if LootWindow.fake then return (LootWindow.fake.slots[slot] or {}).guid, 1 end
  return GetLootSourceInfo(slot)
end

function LootWindow.Threshold()
  return LootWindow.fake and 0 or GetLootThreshold()
end

function LootWindow.Candidate(slot, index)
  if LootWindow.fake then return (LootWindow.fake.candidates(slot) or {})[index] end
  return GetMasterLootCandidate(slot, index)
end

function LootWindow.Give(slot, index)
  if LootWindow.fake then return LootWindow.fake.give(slot, index) end
  GiveMasterLoot(slot, index)
end

local listeners = {}
local attempts = {}   -- every attempt, oldest first
local snapshot = {}   -- the open loot window's slots: { key, link, quality, quantity, cleared }
local orphanClears = {} -- cleared slots nobody started an attempt for
local orphanChats = {}  -- "receives loot" lines no attempt claimed

-- Tracking.On(name, fn) hears: "confirmed", "unconfirmed", "late" (a confirmation that came
-- after "unconfirmed", with both signs; attempt.superseded is true if the item was handed out
-- again meanwhile)
-- and "outside" (a hand-out nobody started here, at or above the loot threshold). Each gets
-- one table: an attempt, or { winner, link, quantity, quality } for "outside".
function Tracking.On(name, fn)
  listeners[name] = listeners[name] or {}
  table.insert(listeners[name], fn)
end

local function report(name, info)
  for _, fn in ipairs(listeners[name] or {}) do fn(info) end
end

-- The game opening or closing a loot window ends a Test drop's: only the Test drop's own open
-- (LootWindow.opening) keeps its window. This handler is the first, so Tracking reads the right one.
ns.On("LOOT_OPENED", function()
  if not LootWindow.opening then LootWindow.fake = nil end
end)
ns.On("LOOT_CLOSED", function() LootWindow.fake = nil end)

-- Items compare by id; plain "[Name]" links (and the stand-in's) compare by their text.
local function itemKey(link)
  return link and (link:match("item:(%d+)") or link:match("%[(.-)%]") or link)
end

local function shortName(name)
  return name and name:match("^[^-]+")
end

-- Whether the name is the player's own character. The game may name them in another form than the
-- loot window's list does (a two-part name), so the game is asked too.
local function isSelf(name)
  if not name then return false end
  if name == UnitName("player") then return true end
  local ok, same = pcall(UnitIsUnit, name, "player")
  return ok and same == true
end

-- "Name receives loot: [item]x2." -> "Name", link, 2. The player's own line ("You receive loot:")
-- gives UnitName("player"), and a fourth value, true.
local function parseLootLine(text)
  local who, rest = text:match("^(.-) receives? loot: (.+)$")
  if not who then return end
  local link = rest:match("(|c.-|r)") or rest:match("(%[.-%])")
  if not link then return end
  local mine = who == "You"
  if mine then who = UnitName("player") end
  return shortName(who), link, tonumber(rest:match("[%]r]x(%d+)%.?$")) or 1, mine
end

local function prune()
  local limit = GetTime() - Tracking.confirmWait
  for _, list in ipairs({ orphanClears, orphanChats }) do
    for i = #list, 1, -1 do
      if list[i].at < limit then table.remove(list, i) end
    end
  end
end

local function checkConfirmed(attempt)
  -- With the loot window gone there is no slot clear to see, so the chat line alone counts. A hand-out
  -- to the player's own character counts on the clear alone: the loot line for it was not seen
  -- to match in the Forever client (#178), and the game clears the slot only when the item moves.
  local seen = attempt.chat and (attempt.cleared or attempt.windowClosed)
  if not (seen or (attempt.self and attempt.cleared)) then return end
  if attempt.status == "pending" then
    attempt.status = "confirmed"
    report("confirmed", attempt)
  elseif attempt.status == "unconfirmed" then
    attempt.status = "late"
    report("late", attempt)
  end
end

-- Starts following the hand-out of the item in `slot` to `winner`. Returns the attempt, or
-- nil and why it can't be handed out: "unknown" (a new member the game can't name yet; try
-- again shortly), "grey" (grey items can't go to others) or "empty" (nothing in that slot).
function Tracking.Track(slot, winner)
  local item = snapshot[slot]
  if not item or item.cleared then return nil, "empty" end
  winner = shortName(winner)
  if not winner or winner == "Unknown" then return nil, "unknown" end
  if item.quality == 0 and winner ~= UnitName("player") then return nil, "grey" end
  for _, old in ipairs(attempts) do
    if old.slot == slot and old.status == "unconfirmed" then old.superseded = true end
  end
  local attempt = {
    slot = slot, winner = winner, link = item.link, key = item.key,
    quantity = item.quantity, status = "pending", startedAt = GetTime(), self = isSelf(winner),
  }
  table.insert(attempts, attempt)
  C_Timer.After(Tracking.confirmWait, function()
    if attempt.status == "pending" then
      attempt.status = "unconfirmed"
      report("unconfirmed", attempt)
    end
  end)
  return attempt
end

-- Hands the slot's item to the candidate at `index` and follows it. Same results as Track.
function Tracking.Give(slot, index)
  local attempt, reason = Tracking.Track(slot, LootWindow.Candidate(slot, index))
  if attempt then LootWindow.Give(slot, index) end
  return attempt, reason
end

-- Attempts still waiting, and those given up on but still open to a late confirmation. One a
-- newer hand-out from the same slot replaced is left out: the newer one counts on its own.
function Tracking.Pending()
  local list = {}
  for _, a in ipairs(attempts) do
    if a.status == "pending" or (a.status == "unconfirmed" and not a.superseded) then
      list[#list + 1] = a
    end
  end
  return list
end

local function takeOrphan(list, matches)
  for i, entry in ipairs(list) do
    if matches(entry) then return table.remove(list, i) end
  end
end

-- Only a loot window opened for a creature's corpse or a chest holds raid drops; one an item opened
-- (disenchanting, prospecting, opening a container) holds none, so it never asks how the loot was won
-- (#180). A GUID reads "Type-0-...": Creature (a corpse; a Vehicle is one too) or GameObject (a chest)
-- ask; any other type ("Item-", "Player-") doesn't. A source the game gave no GUID for, or one that
-- isn't in that form (a Test drop's), still asks, so a real hand-out isn't lost.
local DROP_SOURCES = { Creature = true, Vehicle = true, GameObject = true }

local function dropSource(guid)
  if not guid then
    ns.Log("A hand-out from the loot menu had no source to read: asking how it was won.")
    return true
  end
  local kind = tostring(guid):match("^(%a+)%-%d")
  return kind == nil or DROP_SOURCES[kind] == true
end

local function reportOutside(clear, winner)
  if clear.quality >= LootWindow.Threshold() and dropSource(clear.guid) then
    report("outside", {
      winner = winner, link = clear.link, quantity = clear.quantity, quality = clear.quality,
    })
  end
end

ns.On("LOOT_OPENED", function()
  snapshot = {}
  for slot = 1, LootWindow.NumItems() do
    local _, _, quantity, _, quality = LootWindow.SlotInfo(slot)
    local link = LootWindow.SlotLink(slot)
    snapshot[slot] = {
      link = link, key = itemKey(link), quality = quality or 0, quantity = quantity or 1,
      guid = (LootWindow.SourceInfo(slot)),
    }
  end
  -- The same corpse can list its items in another order: follow each waiting attempt by item.
  local claimed = {}
  for _, a in ipairs(attempts) do
    if a.status == "pending" and not a.windowClosed then
      local slot = a.slot
      if not (snapshot[slot] and snapshot[slot].key == a.key and not claimed[slot]) then
        slot = nil
        for i, item in ipairs(snapshot) do
          if item.key == a.key and not claimed[i] then slot = i break end
        end
      end
      if slot then
        claimed[slot] = true
        a.slot = slot
      else
        a.windowClosed = true
        checkConfirmed(a)
      end
    end
  end
end)

ns.On("LOOT_CLOSED", function()
  for _, a in ipairs(attempts) do
    if a.status == "pending" then
      a.windowClosed = true
      checkConfirmed(a)
    end
  end
  snapshot = {}
end)

ns.On("LOOT_SLOT_CLEARED", function(slot)
  local item = snapshot[slot]
  if not item or item.cleared then return end -- the game fires it twice: count it once
  item.cleared = true
  -- A clear belongs to the newest waiting attempt for the slot, else to one given up on.
  for _, status in ipairs({ "pending", "unconfirmed" }) do
    for i = #attempts, 1, -1 do
      local a = attempts[i]
      if a.status == status and a.slot == slot and not a.windowClosed and not a.cleared then
        a.cleared = true
        checkConfirmed(a)
        return
      end
    end
  end
  prune()
  local chat = takeOrphan(orphanChats, function(c)
    return c.key == item.key and c.quantity == item.quantity
  end)
  if chat then
    reportOutside(item, chat.winner)
  else
    table.insert(orphanClears, {
      key = item.key, link = item.link, quality = item.quality, quantity = item.quantity,
      guid = item.guid, at = GetTime(),
    })
  end
end)

ns.On("CHAT_MSG_LOOT", function(text)
  local winner, link, quantity, mine = parseLootLine(text)
  if not winner then return end
  local key = itemKey(link)
  prune()
  -- Waiting attempts first, then ones given up on (a late confirmation), then own hand-outs already
  -- confirmed by their clear. Among identical copies the one whose slot has cleared goes first.
  for _, status in ipairs({ "pending", "unconfirmed", "confirmed" }) do
    local match
    for _, a in ipairs(attempts) do
      if a.status == status and not a.chat and (a.winner == winner or (mine and a.self)) and a.key == key
        and (status ~= "confirmed" or a.self)
        and a.quantity == quantity and (not match or (a.cleared and not match.cleared)) then
        match = a
      end
    end
    if match then
      match.chat = true
      checkConfirmed(match)
      return
    end
  end
  local clear = takeOrphan(orphanClears, function(c)
    return c.key == key and c.quantity == quantity
  end)
  if clear then
    reportOutside(clear, winner)
  else
    if mine then ns.Log("Your own loot line matched no hand-out: " .. text) end
    table.insert(orphanChats, { winner = winner, key = key, quantity = quantity, at = GetTime() })
  end
end)
