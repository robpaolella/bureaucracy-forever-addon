-- Trade: the trade window, for the loot master's owed copies (#241; plan #206, Q4, points 3 to 7; the
-- Conductor's decision on #241). When a trade opens with someone owed items, the add-on places their
-- copies in it by itself; when it completes, it confirms the awards of the owed copies that went to
-- the person they are owed to, and nothing else; an owed copy offered to anyone else gives a warning,
-- which blocks nothing. Trade.State() and Trade.OnChange(fn) give design B's trade pop-up its data
-- (#230: states trade-placed, trade-by-hand and trade-wrong).
-- Copies are matched by their own id (Drops), never by item alone. Where the copies of an item in the
-- offer can't be told apart, nothing for that item is confirmed (logged), and its award waits for
-- Handed over. A trade's confirm comes from a game event, with no click behind it, so it posts no
-- chat line and the lines waiting from a boss fight stay waiting (Owed.Confirm's fromTrade).
--
-- Assumptions (Robert, 2026-12-11: BF Probe v7 part two's tests pass, #197; not yet checked for
-- WoW Forever). Each is named "ASSUMPTION" where the code relies on it:
-- 1. Placing with no click works (probe step 24): C_Container.PickupContainerItem then
--    ClickTradeButton(slot) on TRADE_SHOW, the slot reads the item at once (GetTradePlayerItemLink),
--    and the placement fires one TRADE_PLAYER_ITEM_CHANGED for its slot. Fallback: a copy not read
--    there is listed to place by hand, with its bag and slot.
-- 2. "Trade complete." (ERR_TRADE_COMPLETE) arrives readable, as UI_INFO_MESSAGE or CHAT_MSG_SYSTEM,
--    within a few seconds of TRADE_CLOSED, before or after it, and no item change comes between the
--    last accept and it (probe step 26). Fallback: no message, or a hidden one, confirms nothing
--    (logged), and the award waits for Handed over.
-- 3. Not in the probe: an item in the trade window shows as locked in its bag slot
--    (C_Container.GetContainerItemInfo's isLocked). Fallback: with no copy of the item locked, a copy
--    is in the offer when the add-on placed it, or when it is the only copy of its item in the bags;
--    otherwise that item is not confirmed.
local _, ns = ...

local Trade = {}
ns.Trade = Trade

-- The trade slots that are traded; slot 7 is the game's "will not be traded" slot.
local SLOTS = 6
-- Seconds after TRADE_CLOSED that "Trade complete." may still come (ASSUMPTION 2).
Trade.closeWait = 5

local open = false
local partner, read  -- the partner's full name (nil: unknown) and the name as read
local plan           -- the copies owed to the partner at TRADE_SHOW: { copies, blocked }
local placed = {}    -- [trade slot] = { item, copy, expect }: the copies the add-on placed
local capture        -- the offer at the last accept: { partner, ids, unclear }
local closing        -- a token while a closed trade may still complete
local done, err, hidden

local function secret(value) return issecretvalue ~= nil and issecretvalue(value) end
local function itemOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local function slotItem(slot) return itemOf(GetTradePlayerItemLink(slot)) end

local listeners = {}

-- fn() is called each time the open trade's state changes (the pop-up redraws, #230).
function Trade.OnChange(fn) listeners[#listeners + 1] = fn end

local function changed()
  for _, fn in ipairs(listeners) do fn() end
end

-- The partner ------------------------------------------------------------------------------------

-- The partner's full name, or nil, then the name as read. WoW Forever's UnitName gives the first name
-- alone (ns.UnitName); a first name alone matches only when exactly one person owed items has it.
local function readPartner()
  local ok, name = pcall(ns.UnitName, "NPC")
  if not ok or secret(name) or type(name) ~= "string" or name == "" then return nil end
  if name:find(" ", 1, true) then return name, name end
  local match
  for _, entry in ipairs(ns.Owed.List()) do
    if entry.char and entry.char:match("^(%S+)") == name then
      if match and match ~= entry.char then return nil, name end
      match = entry.char
    end
  end
  return match, name
end

-- The offer ----------------------------------------------------------------------------------------

-- The ids of the copies of item in the trade, n of them, or nil when they can't be told apart.
-- slots: each trade slot's item now.
local function copiesInTrade(item, n, slots)
  local copies = ns.Drops.Copies(item)
  if not copies then return nil end
  local guids = {}
  -- ASSUMPTION 3: the copies in the trade are the locked ones.
  for _, c in ipairs(copies) do
    if c.locked then guids[#guids + 1] = c.guid end
  end
  if #guids == 0 then
    for slot, p in pairs(placed) do
      if slots[slot] == item and p.item == item then guids[#guids + 1] = p.copy end
    end
    if #guids == 0 and n == 1 and #copies == 1 then guids[1] = copies[1].guid end
  end
  -- A copy with no id is left out above, so the count falls short.
  if #guids ~= n then return nil end
  return guids
end

-- The owed copies in the player's side of the trade now, as drop ids in Owed.List's order and as a
-- set, and the items with an owed copy in the trade that can't be told apart: { [item] = link }.
local function offer()
  local slots, count = {}, {}
  for i = 1, SLOTS do
    local item = slotItem(i)
    if item then slots[i], count[item] = item, (count[item] or 0) + 1 end
  end
  local list = ns.Owed.List()
  local links, whichCopy = {}, {}
  for _, entry in ipairs(list) do
    links[entry.item] = links[entry.item] or entry.link
    if entry.unresolved then whichCopy[entry.item] = true end
  end
  local set, unclear = {}, {}
  for item, n in pairs(count) do
    if links[item] then
      -- A Which copy? drop of the item could be any copy of it.
      local guids = not whichCopy[item] and copiesInTrade(item, n, slots) or nil
      if guids then
        for _, guid in ipairs(guids) do
          local id = ns.Drops.Find(guid)
          if id then set[id] = true end
        end
      else
        unclear[item] = links[item]
      end
    end
  end
  local ids = {}
  for _, entry in ipairs(list) do
    if set[entry.id] then ids[#ids + 1] = entry.id end
  end
  return ids, set, unclear
end

-- Placing ----------------------------------------------------------------------------------------

-- Where the drop's copy is in the bags now: bag, slot; or nil.
local function where(id)
  local drop = ns.Drops.Get(id)
  if not drop or not drop.copy then return nil end
  for _, c in ipairs(ns.Drops.Copies(drop.item) or {}) do
    if c.guid == drop.copy then return c.bag, c.slot end
  end
end

-- Puts the owed copy in the trade slot; true when the slot then shows it.
local function put(entry, slot)
  local bag, bagSlot = where(entry.id)
  if not bag then return false end
  -- ASSUMPTION 1: a pick-up and a click on the trade slot place it, with no click behind them. The
  -- placement's own item change is expected (itemChanged); any other change to the slot forgets it.
  placed[slot] = { item = entry.item, copy = ns.Drops.Get(entry.id).copy, expect = true }
  local ok, why = pcall(function()
    C_Container.PickupContainerItem(bag, bagSlot)
    ClickTradeButton(slot)
  end)
  if CursorHasItem() then ClearCursor() end
  if ok and slotItem(slot) == entry.item then return true end
  placed[slot] = nil
  ns.Log("Trade: " .. entry.link .. " wasn't placed" .. (ok and "" or " (" .. tostring(why) .. ")")
    .. "; it is to place by hand.")
  return false
end

-- Places the copies owed to the partner, most urgent first, in the free slots: once per trade. Ran
-- out, Can't trade and Which copy? copies are not placed; those beyond the free slots wait.
local function placeOwed()
  plan = { copies = {}, blocked = {} }
  if not partner then return end
  local free = {}
  for i = 1, SLOTS do
    if not GetTradePlayerItemLink(i) then free[#free + 1] = i end
  end
  for _, entry in ipairs(ns.Owed.List()) do
    if entry.char == partner then
      local why = entry.unresolved and "which" or (entry.state == "expired" or entry.state == "untradeable")
        and entry.state or nil
      if why then
        plan.blocked[#plan.blocked + 1] = { id = entry.id, why = why }
      else
        local copy = { id = entry.id }
        plan.copies[#plan.copies + 1] = copy
        if #free == 0 then
          copy.waiting = true
        elseif CursorHasItem() then
          ns.Log("Trade: the cursor holds something, so " .. entry.link .. " is to place by hand.")
        elseif put(entry, free[1]) then
          table.remove(free, 1)
        end
      end
    end
  end
end

-- The open trade's state -----------------------------------------------------------------------

-- nil with no trade open; else { partner (full name, or nil when it couldn't be read), read (the name
-- as read), copies, notPlaceable, warnings }. copies: each copy owed to the partner that can be
-- traded, most urgent first, as { id (the drop's), link, state, left (Owed.List's), placed (in the
-- offer now), waiting (beyond the free slots: for the next trade), bag and slot (to place by hand:
-- neither placed nor waiting), atKill (Drops.AtKill: true, false or nil for unknown) }. notPlaceable:
-- { id, link, state, why ("expired", "untradeable" or "which") }. warnings: each owed copy in the
-- offer owed to someone else, as { id, link, winner, partner, partnerOwed (the partner is owed
-- anything) }.
function Trade.State()
  if not open then return nil end
  local list = ns.Owed.List()
  local byId, partnerOwed = {}, false
  for _, entry in ipairs(list) do
    byId[entry.id] = entry
    if partner and entry.char == partner then partnerOwed = true end
  end
  local _, inOffer = offer()
  local state = { partner = partner, read = read, copies = {}, notPlaceable = {}, warnings = {} }
  for _, copy in ipairs(plan.copies) do
    local entry = byId[copy.id]
    if entry then
      local c = { id = entry.id, link = entry.link, state = entry.state, left = entry.left,
        placed = inOffer[entry.id] == true, atKill = ns.Drops.AtKill(entry.id, partner) }
      if not c.placed then
        if copy.waiting then c.waiting = true else c.bag, c.slot = where(entry.id) end
      end
      state.copies[#state.copies + 1] = c
    end
  end
  for _, blocked in ipairs(plan.blocked) do
    local entry = byId[blocked.id]
    if entry then
      state.notPlaceable[#state.notPlaceable + 1] = { id = entry.id, link = entry.link, state = entry.state,
        why = blocked.why }
    end
  end
  if partner then
    for _, entry in ipairs(list) do
      if inOffer[entry.id] and entry.char ~= partner then
        state.warnings[#state.warnings + 1] = { id = entry.id, link = entry.link, winner = entry.char,
          partner = partner, partnerOwed = partnerOwed }
      end
    end
  end
  return state
end

-- Completing ---------------------------------------------------------------------------------------

-- A closed trade that never completed: nothing is recorded, and the log says why.
local function settle()
  if closing then
    local why = err and ("the game refused it: " .. err)
      or hidden and "its message was hidden"
      or capture and "cancelled, or no \"Trade complete.\""
      or "cancelled before an accept"
    ns.Log("Trade with " .. tostring(partner or read) .. " not completed (" .. why .. "): nothing recorded.")
  end
  capture, closing = nil, nil
end

-- "Trade complete.": the owed copies in the accepted offer that are owed to the partner are confirmed
-- and delivered; anything else traded is left as it was.
local function complete()
  done = true
  local c = capture
  capture, closing = nil, nil
  if not c then
    ns.Log("Trade complete, but no accepted offer was read: nothing recorded.")
    return
  end
  for _, id in ipairs(c.ids) do
    local drop = ns.Drops.Get(id)
    local link = drop and (drop.link or ("item " .. drop.item)) or id
    if not c.partner then
      ns.Log("Trade: " .. link .. " traded, but the partner's name couldn't be read: its award stays open.")
    elseif drop and drop.char == c.partner then
      local op, why = ns.Owed.Confirm(id, true)
      if op then
        ns.Log("Trade: " .. link .. " confirmed, traded to " .. c.partner .. ".")
      else
        ns.Log("Trade: " .. link .. " traded to " .. c.partner .. " but not confirmed (" .. tostring(why)
          .. ").")
      end
    elseif drop then
      ns.Log("Trade: " .. link .. " went to " .. c.partner .. ", but it is owed to " .. tostring(drop.char)
        .. ": its award stays open.")
    end
  end
  for _, link in pairs(c.unclear) do
    ns.Log("Trade: couldn't tell which copy of " .. link .. " was traded: nothing confirmed for it.")
  end
  changed()
end

-- Events -------------------------------------------------------------------------------------------

-- A trade call the game lacks, or one that errors, is logged and never raised.
local function on(event, fn)
  ns.On(event, function(...)
    local ok, why = pcall(fn, ...)
    if not ok then ns.Log("Trade: " .. event .. " failed: " .. tostring(why)) end
  end)
end

on("TRADE_SHOW", function()
  settle() -- a trade still waiting for its message ends unconfirmed
  open, placed, done, err, hidden = true, {}, nil, nil, nil
  partner, read = readPartner()
  if not partner then
    ns.Log("Trade: the partner's name couldn't be read" .. (read and (" (" .. read .. ")") or "")
      .. ": nothing placed or confirmed.")
  end
  placeOwed()
  changed()
end)

-- A change to a slot the add-on placed forgets that copy, unless it is the placement's own change
-- (ASSUMPTION 1): another copy of the same item may have taken its place.
local function itemChanged(slot)
  if not open then return end
  local p = slot and placed[slot]
  if p and p.expect and slotItem(slot) == p.item then
    p.expect = nil
  elseif p then
    placed[slot] = nil
  end
  capture = nil -- the offer changed: only the next accept counts
  changed()
end
on("TRADE_PLAYER_ITEM_CHANGED", itemChanged)
on("TRADE_TARGET_ITEM_CHANGED", function() itemChanged() end)

local function accepted(value) return value == 1 or value == true end
on("TRADE_ACCEPT_UPDATE", function(mine, theirs)
  if not open or not (accepted(mine) or accepted(theirs)) then return end
  local ids, _, unclear = offer()
  capture = { partner = partner, ids = ids, unclear = unclear }
  changed()
end)

on("TRADE_CLOSED", function()
  if not open then return end
  open, plan, placed = false, nil, {}
  if not done then
    local token = {}
    closing = token
    C_Timer.After(Trade.closeWait, function()
      if closing == token then settle() end
    end)
  end
  changed()
end)

-- ASSUMPTION 2: the completion message comes readable, while the trade is open or soon after.
local function message(text)
  if done or not (open or closing) then return end
  if secret(text) then
    hidden = true
  elseif type(ERR_TRADE_COMPLETE) == "string" and text == ERR_TRADE_COMPLETE then
    complete()
  end
end
on("UI_INFO_MESSAGE", function(_, text) message(text) end)
on("CHAT_MSG_SYSTEM", message)

-- A refusal, such as ERR_TRADE_NOT_ON_TAPLIST, is logged with the trade.
on("UI_ERROR_MESSAGE", function(_, text)
  if done or not (open or closing) or secret(text) or type(text) ~= "string" then return end
  err = text
end)
