-- Drops: one record per physical drop, from the corpse to its delivery, kept through /reload and
-- logout (#221; plan #206, Q4). The loot master takes every drop at the kill and awards it later,
-- so taking an item is not awarding it. Saved as BureaucracyForeverDB.drops = { next, items }:
-- items[id] = { id, n (its number), raid, boss, item, link, corpse, index, seen, taken, delivered,
-- state, marked (before was noted before the take), copy (the bag copy's id), bag, slot, before (the
-- copies' ids in the bags when taken, nil if the bags couldn't be read), key
-- and char (its award: who it is owed to), reminded (the reminder points done for that award, #223),
-- practice, tradeUntil (when its trade time runs out), noTrade (no trade line: not tradeable), why
-- (unresolved) }. #267 adds kills[raidId][bossRowId] = { at, names, complete, size (the group's size,
-- #229) }: the group at each boss kill, the first capture of each kill only.
-- The key is made on the first record, so saved data from before loads as it was (a drop with no
-- trade time or no kills table is as it was too).
-- A drop moves only through this module's functions, and repeating a move changes nothing:
--   corpse --Take--> taken --(found in the bags)--> held --Award--> owed --Deliver--> delivered
-- (Adopt makes a held drop straight from a bag copy no drop holds, #386: its corpse is "bags:" and the
-- copy's id, its boss the loot master's pick, and its group at the kill unknown.)
-- (Untake puts a taken drop back on the corpse, when its give failed), with unresolved where the bags
-- can't tell (Pick leaves it). Nothing here is ever sent: a practice
-- drop (practice mode or a Test drop) is marked practice and, like every drop, stays in the add-on.
--
-- Assumptions (Robert, 2026-12-11, #221: BF Probe v7 part two's loot tests pass; not yet checked
-- for WoW Forever). Each is named "ASSUMPTION" where the code relies on it:
-- 1. Each bag copy has its own id from C_Item.GetItemGUID, kept after a bag move, /reload and logout
--    (probe step 19). Fallback: copies with the same or a missing id are unresolved.
-- 2. (#267, Robert 2026-12-11: "assume BFA30 works fine and we can fix it later") The trade time is a
--    line in the item's tooltip, such as "You may trade this item with players ... for the next 1 hour
--    59 min" (step 16); an item with no such line (worn or soulbound) is not tradeable (step 18).
--    Fallback: no tooltip, or a trade line whose time can't be read, is "missing": no countdown, and
--    no length assumed.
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

-- Drops.OnChange: the hooks run after any drop moves or the bags are checked (the loot list, #229).
local hooks = {}
function Drops.OnChange(hook) hooks[#hooks + 1] = hook end
local function changed()
  for _, hook in ipairs(hooks) do hook() end
end

local function unresolve(drop, why)
  drop.state, drop.why = UNRESOLVED, why
  ns.Log("Drops: " .. tostring(drop.link or drop.item) .. " is unresolved (" .. why .. ").")
end

-- The bags --------------------------------------------------------------------------------------

-- Every bag item as { bag, slot, item, guid, locked, link, quality }, or nil when the bags can't be
-- read (no bag calls, or an empty backpack size: at login the bags may not have loaded yet). locked:
-- the game marks the slot locked (Trade's ASSUMPTION 3: an item in the trade window is). quality: the
-- slot's, else the item's (nil until the game has its data; the slot's field is not checked for
-- WoW Forever).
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
        local quality = info.quality
        if quality == nil then quality = select(3, ns.GetItemInfo(info.itemID)) end
        found[#found + 1] = { bag = bag, slot = slot, item = info.itemID, guid = guid,
          locked = info.isLocked == true, link = info.hyperlink, quality = quality }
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

-- Trade time -------------------------------------------------------------------------------------

local UNITS = {
  day = 86400, days = 86400, hour = 3600, hours = 3600, hr = 3600, hrs = 3600,
  min = 60, mins = 60, minute = 60, minutes = 60, sec = 1, secs = 1, second = 1, seconds = 1,
}

-- "1 hour 59 min" as seconds, or nil when no time is in it. The game can leave a plural code in the
-- line ("3 |4hour:hrs; 58 min"): it is resolved by the number before it (singular after 1, else
-- plural), and a code that can't be resolved leaves the line unread.
local function seconds(text)
  text = text:gsub("(%d+)(%s*)|4([^:;|]+):([^;|]+);", function(n, space, one, many)
    return n .. space .. (tonumber(n) == 1 and one or many)
  end)
  if text:find("|", 1, true) then return nil end
  local total, found = 0, false
  for n, unit in text:gmatch("(%d+)%s*(%a+)") do
    local per = UNITS[unit:lower()]
    if not per then return nil end
    total, found = total + tonumber(n) * per, true
  end
  return found and total or nil
end

-- The game's text for the line with its "%s" as a capture, or the English one.
local function tradePattern()
  if type(BIND_TRADE_TIME_REMAINING) == "string" then
    return (BIND_TRADE_TIME_REMAINING:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)"))
  end
  return "You may trade this item.- for the next (.+)"
end

-- The one place that reads the trade time (ASSUMPTION 2: the text and the call change here only).
-- Returns the state and, while tradeable, the seconds left: "tradeable", n; "untradeable" (no trade
-- line); or "missing" (the tooltip or the line's time can't be read).
function Drops.ReadTradeTime(bag, slot)
  if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return "missing" end
  local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return "missing" end
  if #data.lines == 0 then return "missing" end -- nothing read, not even the item's name
  local lineType = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.TradeTimeRemaining
  local pattern = tradePattern()
  for _, line in ipairs(data.lines) do
    local text = line.leftText
    if lineType ~= nil and line.type == lineType then -- the trade line, whatever its text
      if type(text) ~= "string" or secret(text) then return "missing" end
      local n = seconds(text:match(pattern) or text)
      if n then return "tradeable", n end
      return "missing"
    end
    if secret(text) then return "missing" end
    if type(text) == "string" then
      local left = text:match(pattern)
      if left then
        local n = seconds(left)
        if n then return "tradeable", n end
        return "missing"
      end
    end
  end
  return "untradeable"
end

-- Notes a held copy's trade time from its tooltip: when it runs out, or that it has none.
local function noteTrade(drop)
  if not drop.bag then return end
  local state, left = Drops.ReadTradeTime(drop.bag, drop.slot)
  if state == "tradeable" then
    drop.tradeUntil, drop.noTrade = time() + left, nil
  elseif state == "untradeable" and not drop.tradeUntil then
    drop.noTrade = true
  end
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
        noteTrade(drop)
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
  changed()
  return true
end

local function checkNow()
  local full = fullPending
  if Drops.Check(full) and full then fullPending = false end
end

local waiting = false
-- A check after the next quiet moment; one is enough for a burst of calls.
local function schedule()
  if waiting then return end
  waiting = true
  C_Timer.After(Drops.checkWait, function()
    waiting = false
    checkNow()
  end)
end
ns.On("BAG_UPDATE", schedule)

-- The first PLAYER_ENTERING_WORLD of a session is the login or the /reload.
local entered = false
ns.On("PLAYER_ENTERING_WORLD", function()
  if entered then return end
  entered, fullPending = true, true
  checkNow()
end)

-- The group at each kill ------------------------------------------------------------------------

-- The names in the group now, and whether every one was read: a hidden, missing or "Unknown" name
-- (one the game hasn't loaded), or a first name alone, makes the capture incomplete.
local function groupNames()
  local names, complete = {}, true
  -- A unit's full name, or nil when the game hides or withholds any part of it.
  local function read(unit)
    local first, last = UnitName(unit)
    if secret(first) or secret(last) then return nil end
    local ok, name = pcall(ns.UnitName, unit)
    return ok and name or nil
  end
  local function add(name)
    if secret(name) or type(name) ~= "string" or name == "" or name == "Unknown" then
      complete = false
      return
    end
    if not name:find(" ", 1, true) then complete = false end
    names[#names + 1] = name
  end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do add((GetRaidRosterInfo(i))) end
  else
    add(read("player"))
    for i = 1, math.max(0, GetNumGroupMembers() - 1) do add(read("party" .. i)) end
  end
  return names, complete
end

-- A boss kill in a guild run notes the group with the time, once per kill. It is evidence of who
-- could be traded the boss's drops, never a promise that a trade will work.
ns.On("ENCOUNTER_END", function(id, name, _, _, success)
  if success ~= 1 then return end
  local raidId, bossId = ns.Attribution.Boss(id, name)
  if not raidId or not bossId then return end
  local data = store(true)
  data.kills = data.kills or {}
  data.kills[raidId] = data.kills[raidId] or {}
  if data.kills[raidId][bossId] then return end
  local names, complete = groupNames()
  data.kills[raidId][bossId] = { at = time(), names = names, complete = complete,
    size = math.max(GetNumGroupMembers(), 1) }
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
  changed()
  return id
end

local function get(id) return ns.db.drops and ns.db.drops.items[id] end

-- Adding a copy the add-on didn't see (#386) -----------------------------------------------------

local ADOPTED = "bags:" -- an added drop's corpse: its copy's id after it, so no two are one drop

-- Whether a pending take (taken, or unresolved with no copy picked) may own this bag copy: a copy of
-- its item new to it (not among the copies noted before it), which the bag check may yet give it.
local function pendingOwns(c)
  for _, drop in pairs(store(false).items) do
    if drop.item == c.item and (drop.state == TAKEN or (drop.state == UNRESOLVED and not drop.copy
      and drop.taken)) then
      local before = false
      for _, guid in ipairs(drop.before or {}) do before = before or guid == c.guid end
      if not before then return true end
    end
  end
  return false
end

-- The bag copies that can be added, from bags as readBags gives them: at or above the loot threshold,
-- tradeable with time left (ASSUMPTION 2), with an id no other bag copy shares (ASSUMPTION 1), held by
-- no drop in any state and owned by no pending take. Each { guid, item, link, bag, slot, left }.
local function addable(bags)
  local count = countIds(bags)
  local held = {}
  for _, drop in pairs(store(false).items) do
    if drop.copy then held[drop.copy] = true end
  end
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  local list = {}
  for _, c in ipairs(bags) do
    if c.guid and count[c.guid] == 1 and not held[c.guid] and type(c.quality) == "number"
      and c.quality >= threshold and not pendingOwns(c) then
      local state, left = Drops.ReadTradeTime(c.bag, c.slot)
      if state == "tradeable" and left > 0 then
        list[#list + 1] = { guid = c.guid, item = c.item, link = c.link, bag = c.bag, slot = c.slot,
          left = left }
      end
    end
  end
  return list
end

-- The bag copies the loot master can add as drops (addable), in bag order, or nil when the bags
-- can't be read.
function Drops.Unseen()
  local bags = readBags()
  return bags and addable(bags) or nil
end

-- Adds a bag copy no drop holds (its id, from Drops.Unseen) as a held drop of the selected raid, from
-- boss (a boss row id, or nil when the raid lists none to ask from), as if it had been taken from a
-- corpse: it is found again by its id wherever it has moved. Returns the drop's id, or nil and why:
-- "already" (a drop holds that copy), "practice", "quiet" (not a guild run), "no raid" (none
-- selected), "unread" (the bags can't be read), or "gone" (not in the bags now, or no longer
-- addable: its id shared, its trade time run out).
function Drops.Adopt(guid, boss)
  for _, drop in pairs(store(false).items) do
    if guid ~= nil and drop.copy == guid then return nil, "already" end
  end
  if ns.Practice() then return nil, "practice" end
  if ns.Selection.IsQuiet() then return nil, "quiet" end
  local raid = ns.Attribution.Raid()
  if not raid then return nil, "no raid" end
  local bags = readBags()
  if not bags then return nil, "unread" end
  local copy
  for _, c in ipairs(addable(bags)) do
    if c.guid == guid then copy = c end
  end
  if not copy then return nil, "gone" end
  local data = store(true)
  local n = data.next
  data.next = n + 1
  local id = "dr-" .. n
  local drop = { id = id, n = n, raid = raid, boss = boss, item = copy.item, link = copy.link,
    corpse = ADOPTED .. guid, index = 1, seen = time(), state = HELD }
  place(drop, copy)
  data.items[id] = drop
  noteTrade(drop)
  ns.Log("Drops: added " .. tostring(copy.link or copy.item) .. " from the bags as " .. id .. ".")
  changed()
  return id
end

-- The copies of the drop's item in the bags now, as ids, or nil when a copy has no id or the bags
-- can't be read.
local function copiesNow(drop)
  local bags = readBags()
  if not bags then return nil end
  local before = {}
  for _, c in ipairs(bags) do
    if c.item == drop.item then
      -- A copy already here with no id can't be told from a new one later: the take is unknown.
      if not c.guid then return nil end
      before[#before + 1] = c.guid
    end
  end
  table.sort(before)
  return before
end

-- Notes the bags before a corpse drop's item may reach them, so a copy that arrives before the take
-- is recorded (a hand-out's copy can come before the slot clears) is still told apart as new. Take
-- keeps it. Marking the drops of one item together gives them one batch. Only for a drop on the corpse.
function Drops.Mark(id)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state ~= CORPSE then return nil, "refused" end
  drop.before, drop.marked = copiesNow(drop), true
  return true
end

-- The item left the corpse for the loot master's bags. The copies of it already in the bags are
-- noted (unless Mark did, earlier), so the check tells the new one apart; with the bags unread, or a
-- copy there with no id, none are (before stays nil).
function Drops.Take(id)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state ~= CORPSE then return true, "already" end
  -- Earlier takes first claim the copies that have arrived since, so this take's own is told apart.
  Drops.Check(false)
  drop.state, drop.taken = TAKEN, time()
  if drop.marked then
    drop.marked = nil
  else
    drop.before = copiesNow(drop)
  end
  schedule() -- the copy may be in the bags already (it can come before the take is recorded)
  changed()
  return true
end

-- A take that didn't happen (the game refused the give, or never answered): the drop is on the corpse
-- again. Refused once a copy has been found for it.
function Drops.Untake(id)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if drop.state == CORPSE then return true, "already" end
  if drop.state ~= TAKEN then return nil, "refused" end
  -- The bags noted at the take stay, as a Mark: a copy that arrives anyway is still told apart.
  drop.state, drop.taken, drop.marked = CORPSE, nil, true
  changed()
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
  noteTrade(drop)
  changed()
  return true
end

-- A held drop is awarded: key is its award's key (Records), char who it is owed to. An unresolved
-- drop awarded to no one can be awarded too, and stays unresolved until the loot master picks its
-- copy. Refused for a drop not held, or already awarded under another key.
function Drops.Award(id, key, char)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if (drop.state == OWED or drop.state == UNRESOLVED) and drop.key == key then return true, "already" end
  if type(key) ~= "string" or drop.key ~= nil then return nil, "refused" end
  if drop.state ~= HELD and drop.state ~= UNRESOLVED then return nil, "refused" end
  if drop.state == HELD then drop.state = OWED end
  drop.key, drop.char, drop.reminded = key, char, nil
  changed()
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
  drop.key, drop.char, drop.reminded = nil, nil, nil
  changed()
  return true
end

-- Notes that the reminder at point (seconds left) is done for this award of the drop, saved as
-- reminded[point], so a /reload doesn't repeat it. Refused for a drop awarded to no one.
function Drops.Remind(id, point)
  local drop = get(id)
  if not drop then return nil, "unknown" end
  if not drop.key or (drop.state ~= OWED and drop.state ~= UNRESOLVED) then return nil, "refused" end
  drop.reminded = drop.reminded or {}
  if drop.reminded[point] then return true, "already" end
  drop.reminded[point] = true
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
  changed()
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

-- The bag copies of an item now, as { bag, slot, guid, locked }, or nil when the bags can't be read.
function Drops.Copies(item)
  local bags = readBags()
  if not bags then return nil end
  local list = {}
  for _, c in ipairs(bags) do
    if c.item == item then
      list[#list + 1] = { bag = c.bag, slot = c.slot, guid = c.guid, locked = c.locked }
    end
  end
  return list
end

-- The id of the held or owed drop whose copy has this id, or nil.
function Drops.Find(guid)
  for id, drop in pairs(store(false).items) do
    if drop.copy == guid and (drop.state == HELD or drop.state == OWED) then return id end
  end
end

-- The trade time of a held or owed drop: "tradeable" and the seconds left, "expired" (it ran out,
-- or its line is gone), "untradeable" (it never had a line) or "missing" (unknown: no countdown).
function Drops.TimeLeft(id)
  local drop = get(id)
  if not drop then return "missing" end
  if drop.tradeUntil and time() >= drop.tradeUntil then return "expired" end
  local bags = (drop.state == HELD or drop.state == OWED) and readBags()
  if bags then
    for _, c in ipairs(bags) do
      if c.guid == drop.copy then
        local state, left = Drops.ReadTradeTime(c.bag, c.slot)
        if state == "tradeable" then
          drop.tradeUntil, drop.noTrade = time() + left, nil
          return state, left
        end
        if state == "untradeable" then
          if drop.tradeUntil then -- the line went: the time has run out, and stays so
            drop.tradeUntil = math.min(drop.tradeUntil, time())
            return "expired"
          end
          drop.noTrade = true
          return state
        end
        break
      end
    end
  end
  if drop.tradeUntil then return "tradeable", drop.tradeUntil - time() end
  if drop.noTrade then return "untradeable" end
  return "missing"
end

-- The group noted at the kill this drop came from: { at, names, complete, size }, or nil when unknown (no
-- boss, no kill of it noted, a kill noted only after the drop was seen, or a drop added from the bags,
-- whose kill is the loot master's guess).
function Drops.Group(id)
  local drop = get(id)
  if not drop or not drop.boss then return nil end
  if type(drop.corpse) == "string" and drop.corpse:sub(1, #ADOPTED) == ADOPTED then return nil end
  local kill = ((ns.db.drops.kills or {})[drop.raid] or {})[drop.boss]
  if kill and kill.at <= drop.seen then
    return { at = kill.at, names = copyOf(kill.names), complete = kill.complete, size = kill.size }
  end
end

-- Whether this name was in the group at the drop's kill: true, false, or nil when unknown (no
-- capture, or an incomplete one without the name).
function Drops.AtKill(id, name)
  local group = Drops.Group(id)
  if not group then return nil end
  for _, n in ipairs(group.names) do
    if n == name then return true end
  end
  if group.complete then return false end
end
