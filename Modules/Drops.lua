-- Drops: one record per physical drop, from the corpse to its delivery, kept through /reload and
-- logout (#221; plan #206, Q4). The loot master takes every drop at the kill and awards it later,
-- so taking an item is not awarding it. Saved as BureaucracyForeverDB.drops = { next, items }:
-- items[id] = { id, n (its number), raid, boss, item, link, corpse, index, seen, taken, delivered,
-- state, copy (the bag copy's id), bag, slot, before (the copies' ids in the bags when taken, nil
-- if the bags couldn't be read), key
-- and char (its award), practice, why (unresolved) }.
-- The key is made on the first record, so saved data from before loads as it was.
-- A drop moves only through this module's functions, and repeating a move changes nothing:
--   corpse --Take--> taken --(found in the bags)--> held --Award--> owed --Deliver--> delivered
-- with unresolved where the bags can't tell (Pick leaves it). Nothing here is ever sent: a practice
-- drop (practice mode or a Test drop) is marked practice and, like every drop, stays in the add-on.
--
-- Assumptions (Robert, 2026-12-11, #221: BF Probe v7 part two's loot tests pass; not yet checked
-- for WoW Forever). Each is named "ASSUMPTION" where the code relies on it:
-- 1. Each bag copy has its own id from C_Item.GetItemGUID, kept after a bag move, /reload and logout
--    (probe step 19). Fallback: copies with the same or a missing id are unresolved.
local _, ns = ...

local Drops = {}
ns.Drops = Drops

local CORPSE, TAKEN, HELD, OWED, DELIVERED, UNRESOLVED =
  "corpse", "taken", "held", "owed", "delivered", "unresolved"

-- Seconds after the last bag change before the bags are checked, so a burst of changes is one check.
Drops.checkWait = 0.5

-- The saved data; with create false, an empty stand-in that is never saved.
local function store(create)
  if ns.db.drops then return ns.db.drops end
  if not create then return { items = {} } end
  ns.db.drops = { next = 1, items = {} }
  return ns.db.drops
end

local function copyOf(t)
  local c = {}
  for k, v in pairs(t) do c[k] = type(v) == "table" and copyOf(v) or v end
  return c
end

local function secret(value) return issecretvalue ~= nil and issecretvalue(value) end

-- Drops in the order they were recorded.
local function sorted(filter)
  local list = {}
  for _, drop in pairs(store(false).items) do
    if not filter or filter(drop) then list[#list + 1] = drop end
  end
  table.sort(list, function(a, b) return a.n < b.n end)
  return list
end

local function unresolve(drop, why)
  drop.state, drop.why = UNRESOLVED, why
  ns.Log("Drops: " .. tostring(drop.link or drop.item) .. " is unresolved (" .. why .. ").")
end

-- The bags --------------------------------------------------------------------------------------

-- Every bag item as { bag, slot, item, guid }, or nil when the bags can't be read (no bag calls, or
-- an empty backpack size: at login the bags may not have loaded yet).
-- ASSUMPTION 1: C_Item.GetItemGUID gives each copy its own id; nil or an error reads as no id.
local function readBags()
  if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
    return nil
  end
  if (C_Container.GetContainerNumSlots(0) or 0) == 0 then return nil end
  local found = {}
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if type(info) == "table" and info.itemID then
        local guid
        if C_Item and C_Item.GetItemGUID and ItemLocation then
          local ok, value = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromBagAndSlot(bag, slot))
          if ok and type(value) == "string" and value ~= "" and not secret(value) then guid = value end
        end
        found[#found + 1] = { bag = bag, slot = slot, item = info.itemID, guid = guid }
      end
    end
  end
  return found
end

-- How many bag copies carry each id.
local function countIds(bags)
  local count = {}
  for _, c in ipairs(bags) do
    if c.guid then count[c.guid] = (count[c.guid] or 0) + 1 end
  end
  return count
end

-- Checking against the bags ---------------------------------------------------------------------

local function place(drop, copy)
  drop.copy, drop.bag, drop.slot = copy.guid, copy.bag, copy.slot
end

-- A held or owed copy: found again it stays (its place updated); gone, or sharing its id with
-- another copy, it is unresolved.
local function recheck(drop, bags, count)
  if count[drop.copy] == nil then return unresolve(drop, "not in the bags") end
  if count[drop.copy] > 1 then return unresolve(drop, "copies share an id") end
  for _, c in ipairs(bags) do
    if c.guid == drop.copy then return place(drop, c) end
  end
end

-- Taken drops find their copies. A batch is the drops of one item taken from one corpse with the
-- same bags before (one Take all): interchangeable, so they take the copies new to them in order.
-- The add-on can't tell which copy is the drop's (ASSUMPTION 1's fallback), so the batch is
-- unresolved, when a new copy has no id or a shared id, when another batch could own a new copy
-- too, when there are more new copies than drops, or when the bags couldn't be read at the take and
-- a copy of the item turns up. Fewer: the rest wait, or on the check at login are unresolved.
-- An unresolved take with no copy picked still guards the copies new to it, which may be its own:
-- it makes a later take that sees them unresolved too, until the loot master picks.
local function match(bags, count, full)
  local claimed = {}
  for _, drop in pairs(store(false).items) do
    if drop.copy and drop.state ~= TAKEN then claimed[drop.copy] = true end
  end
  local batches, order = {}, {}
  local function pending(d) return d.state == TAKEN or (d.state == UNRESOLVED and not d.copy and d.taken) end
  for _, drop in ipairs(sorted(pending)) do
    local guard = drop.state == UNRESOLVED
    local seen = drop.before and table.concat(drop.before, ",") or "unread"
    local sig = table.concat({ guard and "guard" or "take", drop.item, tostring(drop.corpse), seen }, ";")
    if not batches[sig] then
      batches[sig] = { item = drop.item, unread = drop.before == nil, guard = guard, before = {}, drops = {} }
      for _, guid in ipairs(drop.before or {}) do batches[sig].before[guid] = true end
      order[#order + 1] = batches[sig]
    end
    table.insert(batches[sig].drops, drop)
  end
  local owners = {} -- how many batches each new copy is new to
  for _, batch in ipairs(order) do
    batch.new = {}
    for _, c in ipairs(bags) do
      if c.item == batch.item and not (c.guid and (batch.before[c.guid] or claimed[c.guid])) then
        batch.new[#batch.new + 1] = c
        if not c.guid or count[c.guid] > 1 then batch.why = "copies share an id or have none" end
        if c.guid then owners[c.guid] = (owners[c.guid] or 0) + 1 end
      end
    end
  end
  for _, batch in ipairs(order) do
    if batch.guard then batch.drops = {} end -- already unresolved: it only guards
    local new = batch.new
    for _, c in ipairs(new) do
      if c.guid and owners[c.guid] > 1 then batch.why = batch.why or "a copy another take could own" end
    end
    if #new > 0 and batch.unread then batch.why = batch.why or "bags not fully read when taken" end
    if #new > #batch.drops then batch.why = batch.why or "more copies than drops" end
    for i, drop in ipairs(batch.drops) do
      if batch.why then
        unresolve(drop, batch.why)
      elseif new[i] then
        place(drop, new[i])
        drop.state, drop.before = HELD, nil
      elseif full then
        unresolve(drop, "not in the bags")
      end
    end
  end
end

local fullPending = false

-- Checks every drop against the bags; full (at login or /reload) also gives up on taken drops not
-- found. Returns false when the bags can't be read yet, so the check waits for the next bag change.
function Drops.Check(full)
  if not ns.db.drops then return true end
  local bags = readBags()
  if not bags then return false end
  local count = countIds(bags)
  for _, drop in ipairs(sorted(function(d) return d.state == HELD or d.state == OWED end)) do
    recheck(drop, bags, count)
  end
  match(bags, count, full)
  return true
end

local function checkNow()
  local full = fullPending
  if Drops.Check(full) and full then fullPending = false end
end

local waiting = false
ns.On("BAG_UPDATE", function()
  if waiting then return end
  waiting = true
  C_Timer.After(Drops.checkWait, function()
    waiting = false
    checkNow()
  end)
end)

-- The first PLAYER_ENTERING_WORLD of a session is the login or the /reload.
local entered = false
ns.On("PLAYER_ENTERING_WORLD", function()
  if entered then return end
  entered, fullPending = true, true
  checkNow()
end)

-- The moves ---------------------------------------------------------------------------------------

-- Each move returns true when made, true and "already" when it had been, or nil and why: "unknown"
-- (no such drop) or "refused" (not from the drop's state).

-- Records a drop seen on a corpse: fields = { item (id), link, corpse (its source GUID), index (which
-- copy of the item on that corpse, 1 for the first), raid, boss }. The raid defaults to the selected
-- one and the boss to Attribution's suggestion; a Test drop's has neither. Returns the drop's id
-- (the same one again for the same corpse, item and copy, with "already"), or nil and why: "item"
-- (no item id) or "quiet" (a run that is not a guild run records nothing; spec 2.1).
function Drops.Record(fields)
  if type(fields.item) ~= "number" then return nil, "item" end
  local testDrop = ns.LootWindow.fake ~= nil
  if ns.Selection.IsQuiet() and not testDrop then return nil, "quiet" end
  local index = fields.index or 1
  for id, drop in pairs(store(false).items) do
    if drop.corpse == fields.corpse and drop.item == fields.item and drop.index == index then
      return id, "already"
    end
  end
  local raid = fields.raid
  if not raid and not testDrop then raid = ns.Attribution.Raid() end
  local boss = fields.boss
  if not boss and raid then boss = ns.Attribution.Suggest(fields.item, fields.corpse) end
  local data = store(true)
  local n = data.next
  data.next = n + 1
  local id = "dr-" .. n
  data.items[id] = { id = id, n = n, raid = raid, boss = boss, item = fields.item, link = fields.link,
    corpse = fields.corpse, index = index, seen = time(), state = CORPSE,
    practice = (ns.Practice() or testDrop) or nil }
  return id
end

local function get(id) return ns.db.drops and ns.db.drops.items[id] end

-- The item left the corpse for the loot master's bags. The copies of it already in the bags are
-- noted, so the check tells the new one apart; with the bags unread, or a copy there with no id,
-- none are (before stays nil).
function Drops.Take(id)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state ~= CORPSE then return true, "already" end
  -- Earlier takes first claim the copies that have arrived since, so this take's own is told apart.
  Drops.Check(false)
  drop.state, drop.taken = TAKEN, time()
  local bags = readBags()
  if bags then
    drop.before = {}
    for _, c in ipairs(bags) do
      if c.item == drop.item then
        -- A copy already here with no id can't be told from a new one later: the take is unknown.
        if not c.guid then
          drop.before = nil
          break
        end
        drop.before[#drop.before + 1] = c.guid
      end
    end
    if drop.before then table.sort(drop.before) end
  end
  return true
end

-- The loot master picks which bag copy (its id) is this drop's: a taken or unresolved drop becomes
-- held, or owed if it was awarded. Refused for a copy not in the bags once, of another item, or
-- another drop's.
function Drops.Pick(id, guid)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.copy == guid and (drop.state == HELD or drop.state == OWED) then return true, "already" end
  if drop.state ~= TAKEN and drop.state ~= UNRESOLVED then return nil, "refused" end
  local bags = readBags()
  if not bags or countIds(bags)[guid] ~= 1 then return nil, "refused" end
  for other, d in pairs(store(false).items) do
    if other ~= id and d.copy == guid and d.state ~= TAKEN then return nil, "refused" end
  end
  for _, c in ipairs(bags) do
    if c.guid == guid then
      if c.item ~= drop.item then return nil, "refused" end
      place(drop, c)
    end
  end
  drop.state, drop.why, drop.before = drop.key and OWED or HELD, nil, nil
  return true
end

-- A held drop is awarded: key is its award's key (Records), char the winner. Refused for a drop not
-- held, or already owed under another key.
function Drops.Award(id, key, char)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state == OWED and drop.key == key then return true, "already" end
  if drop.state ~= HELD or type(key) ~= "string" then return nil, "refused" end
  drop.state, drop.key, drop.char = OWED, key, char
  return true
end

-- The award with this key was undone: the drop is held again, owed to no one (an unresolved one
-- stays unresolved, awarded to no one).
function Drops.Unaward(id, key)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if (drop.state == HELD or drop.state == UNRESOLVED) and drop.key == nil then return true, "already" end
  if (drop.state ~= OWED and drop.state ~= UNRESOLVED) or drop.key ~= key then return nil, "refused" end
  if drop.state == OWED then drop.state = HELD end
  drop.key, drop.char = nil, nil
  return true
end

-- An owed drop reached its winner. An awarded drop the bags lost (unresolved) can be delivered too:
-- a finished trade may empty the bag before it is reported. Refused for a drop never awarded.
function Drops.Deliver(id)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state == DELIVERED then return true, "already" end
  if not drop.key or (drop.state ~= OWED and drop.state ~= UNRESOLVED) then return nil, "refused" end
  drop.state, drop.why, drop.delivered = DELIVERED, nil, time()
  return true
end

-- Reading -----------------------------------------------------------------------------------------

-- A copy of the drop, or nil.
function Drops.Get(id)
  local drop = get(id)
  return drop and copyOf(drop)
end

-- Copies of every drop in the order recorded, or only those in one state.
function Drops.List(state)
  local list = {}
  for _, drop in ipairs(sorted(function(d) return state == nil or d.state == state end)) do
    list[#list + 1] = copyOf(drop)
  end
  return list
end

-- The drops awarded and not yet delivered.
function Drops.Owed() return Drops.List(OWED) end

-- The id of the held or owed drop whose copy has this id, or nil.
function Drops.Find(guid)
  for id, drop in pairs(store(false).items) do
    if drop.copy == guid and (drop.state == HELD or drop.state == OWED) then return id end
  end
end
