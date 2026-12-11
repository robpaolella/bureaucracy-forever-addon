-- luacheck: ignore
-- BF Probe v7, the loot tests (/bfprobe loot): 1 Take all, 2 one copy among several (item ids),
-- 3 trade time. Each logs what was tried, what happened (ran, error text, or blocked by
-- ADDON_ACTION_BLOCKED) and the related events with the time. A step that errors is logged with
-- its error, never raised; a call the game lacks is logged as missing. Acting only when asked:
-- Take all with no click (/bfprobe loot 1 auto) fires on the next loot window only, then
-- switches itself off.
local ADDON_NAME, ns = ...
ns = ns or {}
local Loot = {}
ns.Loot = Loot

-- Events logged for this long after a loot test.
local WATCH_SECONDS = 60
local BAG_EVENTS = { "BAG_UPDATE_DELAYED", "UI_ERROR_MESSAGE", "LOOT_READY" }

local armed = false
local lastAct
local frame

local function log(event, detail)
  if ns.log then ns.log(event, detail) end
end

local function say(text)
  if ns.say then ns.say(text) end
end

local function show(value)
  if ns.show then return ns.show(value) end
  return tostring(value)
end

local function isSecret(value)
  return ns.isSecret ~= nil and ns.isSecret(value) == true
end

local function showArgs(packed)
  local args = {}
  for i = 1, packed.n do args[#args + 1] = show(packed[i]) end
  return table.concat(args, ", ")
end

local function now()
  local ok, t = pcall(GetTime)
  return ok and t or 0
end

local function clock()
  return ("t=%.2f"):format(now())
end

-- Runs a game function by its global path; returns ok, then its results (a missing one is ok = false
-- with the word "missing").
local function callPath(path, ...)
  local fn = _G
  for part in path:gmatch("[^.]+") do
    fn = type(fn) == "table" and fn[part] or nil
  end
  if type(fn) ~= "function" then return false, "missing" end
  return pcall(fn, ...)
end

-- Which loot method the group uses, as text, and whether it is master loot.
local function lootState()
  if not (IsInGroup and IsInGroup()) then return "no group", false end
  local ok, method = callPath("C_PartyInfo.GetLootMethod")
  if not ok then return "loot method unknown: " .. show(method), false end
  local name = show(method)
  if Enum and Enum.LootMethod and not isSecret(method) then
    for key, value in pairs(Enum.LootMethod) do
      if value == method then name = key end
    end
  end
  return name, name == "Masterlooter" or method == "master"
end

-- Question 1: Take all ---------------------------------------------------------------------------

local function ownIndex(slot)
  local mine = ns.ownNames and ns.ownNames() or {}
  for i = 1, 40 do
    local ok, candidate = pcall(GetMasterLootCandidate, slot, i)
    if ok and not isSecret(candidate) and candidate and mine[candidate] then return i, candidate end
  end
end

-- Gives (or loots) every slot of the open window. how: what triggered it ("click", "typed command",
-- "LOOT_READY", "LOOT_OPENED"); mode: "give" (GiveMasterLoot to oneself) or "slot" (LootSlot).
function Loot.TakeAll(how, mode)
  lastAct = now()
  local okCount, count = pcall(GetNumLootItems)
  if not okCount then
    log("LOOT_TAKE", ("%s; %s; GetNumLootItems raised: %s"):format(how, mode, show(count)))
    return
  end
  if isSecret(count) or type(count) ~= "number" or count == 0 then
    log("LOOT_TAKE", ("%s; %s; no loot window open (count %s)"):format(how, mode, show(count)))
    say("open a loot window first.")
    return
  end
  local method, isMaster = lootState()
  if mode == "give" and not isMaster then
    log("LOOT_TAKE", ("%s; give; not tried: %s, so no master loot (%d slot(s) open)"):format(how, method, count))
    say("not tried: " .. method .. ", so no master loot.")
    return
  end
  local results = {}
  for slot = 1, count do
    local okLink, link = pcall(GetLootSlotLink, slot)
    local before = ns.blockedCount or 0
    local label = ("slot %d (%s)"):format(slot, okLink and show(link) or "link error")
    local ok, err
    if mode == "give" then
      local index, name = ownIndex(slot)
      if not index then
        results[#results + 1] = label .. ": not tried, you are not on its master loot list"
      else
        ok, err = pcall(GiveMasterLoot, slot, index)
        label = label .. (" to %s (candidate %d)"):format(name, index)
      end
    else
      ok, err = callPath("LootSlot", slot)
      if not ok and err == "missing" then err = "LootSlot is missing on this client" end
    end
    if ok ~= nil then
      local result
      if not ok then
        result = "raised an error: " .. show(err)
      elseif (ns.blockedCount or 0) > before then
        result = "blocked (ADDON_ACTION_BLOCKED)"
      else
        result = "ran, returned: " .. show(err)
      end
      results[#results + 1] = label .. ": " .. result
    end
  end
  log("LOOT_TAKE", ("%s; %s; %s; %d slot(s), %s; %s"):format(how, mode, clock(), count, method,
    table.concat(results, " / ")))
  say(("%s: tried %d slot(s) by %s. Check your bags; the events follow in the log."):format(how, count, mode))
end

local function takeAllWindow()
  if frame then
    frame:Show()
    return
  end
  frame = CreateFrame("Frame", "BFProbeLootWindow", UIParent)
  frame:SetSize(180, 40)
  frame:SetPoint("CENTER", 0, 200)
  local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  b:SetSize(160, 24)
  b:SetPoint("CENTER")
  b:SetText("Take all")
  b:SetScript("OnClick", function()
    local ok, err = pcall(Loot.TakeAll, "click", "give")
    if not ok then log("ERROR", "loot 1 click: " .. show(err)) end
  end)
  frame.button = b
end

-- Called at LOOT_OPENED (from BFProbe.lua) and LOOT_READY: when armed, take all once, then switch off.
function Loot.OnLootWindow(event)
  if not armed then return end
  armed = false
  log("LOOT_AUTO", ("%s; armed take all runs once, now switched off"):format(event))
  Loot.TakeAll(event, "give")
end

local function takeTest(rest)
  local sub = rest:lower()
  if sub == "now" then
    Loot.TakeAll("typed command", "give")
  elseif sub == "slots" then
    Loot.TakeAll("typed command", "slot")
  elseif sub == "auto" then
    armed = true
    log("LOOT_AUTO", "armed: the next loot window takes all by itself, once")
    say("armed: the next loot window you open is taken by itself, once, then this switches off.")
  elseif sub == "off" then
    armed = false
    say("switched off.")
  else
    takeAllWindow()
    say("a Take all button is on screen: open a loot window, click it. Also: loot 1 now (typed, "
      .. "no click), loot 1 slots (LootSlot per slot), loot 1 auto (the next window, by itself).")
  end
end

-- Question 2: copies -----------------------------------------------------------------------------

-- Every bag item as { bag, slot, link, id, guid (text), quality }.
local function bagItems()
  local items = {}
  local last = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4
  for bag = 0, last do
    local okSlots, slots = callPath("C_Container.GetContainerNumSlots", bag)
    if not okSlots then
      log("LOOT_MISSING", "bags: C_Container.GetContainerNumSlots " .. (slots == "missing" and "is missing on this client"
        or "raised: " .. show(slots)))
      return items, false
    end
    for slot = 1, slots or 0 do
      local okInfo, info = callPath("C_Container.GetContainerItemInfo", bag, slot)
      if not okInfo and info == "missing" then
        log("LOOT_MISSING", "bags: C_Container.GetContainerItemInfo is missing on this client")
        return items, false
      end
      if okInfo and type(info) == "table" then
        local entry = { bag = bag, slot = slot, link = info.hyperlink, id = info.itemID, count = info.stackCount,
          quality = info.quality }
        local okLoc, location
        if type(ItemLocation) ~= "table" or type(ItemLocation.CreateFromBagAndSlot) ~= "function" then
          location = "ItemLocation is missing"
        else
          okLoc, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        end
        if okLoc and location then
          local okGuid, guid = callPath("C_Item.GetItemGUID", location)
          if okGuid then
            entry.guid = show(guid)
          elseif guid == "missing" then
            entry.guid = "C_Item.GetItemGUID is missing"
          else
            entry.guid = "error: " .. show(guid)
          end
        else
          entry.guid = "no item location (" .. show(location) .. ")"
        end
        items[#items + 1] = entry
      elseif not okInfo and info ~= "missing" then
        log("LOOT_ERROR", ("bags: GetContainerItemInfo(%d, %d): %s"):format(bag, slot, show(info)))
      end
    end
  end
  return items, true
end

local function itemText(e)
  return ("bag %d slot %d %s x%s id %s guid %s"):format(e.bag, e.slot, show(e.link), show(e.count), show(e.id),
    show(e.guid))
end

local function copiesTest(rest)
  lastAct = now()
  local items, ok = bagItems()
  if not ok then
    say("the bags can't be read on this client; see the log.")
    return
  end
  -- Copies of one item: the same item id in more than one place.
  local byId, copyLines = {}, {}
  for _, e in ipairs(items) do
    byId[e.id] = byId[e.id] or {}
    table.insert(byId[e.id], e)
  end
  for id, list in pairs(byId) do
    if #list > 1 then
      local guids, same = {}, false
      for _, e in ipairs(list) do
        if guids[e.guid] then same = true end
        guids[e.guid] = true
      end
      local parts = {}
      for _, e in ipairs(list) do parts[#parts + 1] = ("%d:%d=%s"):format(e.bag, e.slot, e.guid) end
      copyLines[#copyLines + 1] = ("item %s x%d places: %s -> %s"):format(show(id), #list, table.concat(parts, ", "),
        same and "SAME id for different copies (unresolved)" or "each copy has its own id")
    end
  end
  table.sort(copyLines)
  local texts = {}
  for _, e in ipairs(items) do texts[#texts + 1] = itemText(e) end
  table.sort(texts)
  log("LOOT_COPIES", ("%s; %d item(s); copies: %s"):format(clock(), #items,
    #copyLines > 0 and table.concat(copyLines, " / ") or "none (no item in two places)"))
  log("LOOT_COPIES_ALL", table.concat(texts, " / "))
  -- Against the saved list: has each id survived a move, a /reload or a logout?
  local saved = BFProbeDB.lootGuids
  if rest:lower() == "save" then
    BFProbeDB.lootGuids = {}
    for _, e in ipairs(items) do
      BFProbeDB.lootGuids[#BFProbeDB.lootGuids + 1] = { id = e.id, guid = e.guid, bag = e.bag, slot = e.slot,
        link = show(e.link) }
    end
    log("LOOT_COPIES_SAVED", ("%d item(s) saved as the baseline"):format(#items))
    say(("saved %d item(s). Now move one between bags, /reload or log out, then /bfprobe loot 2."):format(#items))
    return
  end
  if type(saved) ~= "table" then
    say("scanned; type /bfprobe loot 2 save to keep this list, then change something and run it again.")
    return
  end
  local nowGuids = {}
  for _, e in ipairs(items) do nowGuids[e.guid] = e end
  local lines = {}
  for _, old in ipairs(saved) do
    local found = nowGuids[old.guid]
    if found then
      lines[#lines + 1] = ("%s: same id, was %d:%d now %d:%d"):format(old.link, old.bag, old.slot, found.bag,
        found.slot)
    else
      lines[#lines + 1] = ("%s: id %s is gone (was %d:%d)"):format(old.link, old.guid, old.bag, old.slot)
    end
  end
  log("LOOT_COPIES_COMPARE", ("%s; against the saved list of %d: %s"):format(clock(), #saved,
    table.concat(lines, " / ")))
  say(("compared %d item(s) with the saved list; it is in the log."):format(#saved))
end

-- Question 3: trade time -------------------------------------------------------------------------

local function lineTypeName(kind)
  local names = Enum and Enum.TooltipDataLineType
  if names then
    for key, value in pairs(names) do
      if value == kind then return key end
    end
  end
  return show(kind)
end

-- The lines of a bag item's tooltip as { type, text } and whether one is the trade time.
local function tooltipLines(bag, slot)
  local ok, data = callPath("C_TooltipInfo.GetBagItem", bag, slot)
  if not ok then
    return nil, data == "missing" and "C_TooltipInfo.GetBagItem is missing on this client"
      or "C_TooltipInfo.GetBagItem raised: " .. show(data)
  end
  if type(data) ~= "table" or type(data.lines) ~= "table" then
    return nil, "no tooltip data (" .. show(data) .. ")"
  end
  local lines, trade = {}, nil
  local tradeType = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.TradeTimeRemaining
  local pattern = type(BIND_TRADE_TIME_REMAINING) == "string"
    and BIND_TRADE_TIME_REMAINING:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", ".*") or nil
  for _, line in ipairs(data.lines) do
    local text = show(line.leftText)
    local kind = line.type
    lines[#lines + 1] = ("%s:%s"):format(lineTypeName(kind), text)
    local byType = tradeType ~= nil and kind == tradeType
    local byText = pattern and not isSecret(line.leftText) and type(line.leftText) == "string"
      and line.leftText:find(pattern) ~= nil
    if byType or byText then
      trade = ("%s (%s)"):format(text, byType and "TradeTimeRemaining line" or "text matches BIND_TRADE_TIME_REMAINING")
    end
  end
  return lines, nil, trade
end

local function tradeTest(rest)
  lastAct = now()
  log("LOOT_TRADE_INFO", ("%s; BIND_TRADE_TIME_REMAINING = %s; Enum TradeTimeRemaining = %s"):format(clock(),
    show(BIND_TRADE_TIME_REMAINING),
    show(Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.TradeTimeRemaining)))
  local bag, slot = rest:match("^(%d+)%s+(%d+)$")
  if bag then
    -- One item, every tooltip line: for an item with no trade line, or an expired one.
    local lines, err, trade = tooltipLines(tonumber(bag), tonumber(slot))
    if not lines then
      log("LOOT_TRADE", ("bag %s slot %s; %s"):format(bag, slot, err))
      say(err .. ".")
      return
    end
    log("LOOT_TRADE", ("%s; bag %s slot %s; trade line: %s; lines: %s"):format(clock(), bag, slot,
      trade or "none", table.concat(lines, " | ")))
    say(("bag %s slot %s: trade line %s."):format(bag, slot, trade or "none"))
    return
  end
  local items, ok = bagItems()
  if not ok then
    say("the bags can't be read on this client; see the log.")
    return
  end
  local withTrade, without = 0, 0
  for _, e in ipairs(items) do
    local lines, err, trade = tooltipLines(e.bag, e.slot)
    if not lines then
      log("LOOT_TRADE", ("bag %d slot %d %s; %s"):format(e.bag, e.slot, show(e.link), err))
      say(err .. ".")
      return
    end
    if trade then
      withTrade = withTrade + 1
      log("LOOT_TRADE", ("%s; bag %d slot %d %s; trade line: %s; lines: %s"):format(clock(), e.bag, e.slot,
        show(e.link), trade, table.concat(lines, " | ")))
      say(("bag %d slot %d %s: %s"):format(e.bag, e.slot, show(e.link), trade))
    else
      without = without + 1
      -- Epic or better items with no trade line: what a non-tradeable or expired item shows.
      if type(e.quality) == "number" and e.quality >= 4 then
        log("LOOT_TRADE", ("%s; bag %d slot %d %s; no trade line; lines: %s"):format(clock(), e.bag, e.slot,
          show(e.link), table.concat(lines, " | ")))
      end
    end
  end
  log("LOOT_TRADE_SUMMARY", ("%s; %d item(s) with a trade line, %d without"):format(clock(), withTrade, without))
  say(("%d item(s) with a trade line, %d without. Run again later to see how it changes; "
    .. "loot 3 <bag> <slot> shows every line of one item."):format(withTrade, without))
end

-- The command --------------------------------------------------------------------------------------

local TESTS = {
  ["1"] = takeTest, ["2"] = copiesTest, ["3"] = tradeTest,
}
local HELP = {
  "/bfprobe loot 1 - Take all: a button; also 1 now, 1 slots, 1 auto, 1 off",
  "/bfprobe loot 2 [save] - copies: each copy's own id; save keeps the list to compare after a move or /reload",
  "/bfprobe loot 3 [bag slot] - trade time lines of the items in your bags",
}

-- Trade.lua adds tests 4 to 8.
function Loot.AddTest(number, fn, help)
  TESTS[tostring(number)] = fn
  HELP[#HELP + 1] = help
end

-- What Trade.lua uses.
Loot.callPath, Loot.bagItems, Loot.lootState, Loot.clock, Loot.itemText =
  callPath, bagItems, lootState, clock, itemText

function Loot.Run(rest)
  local number, more = rest:match("^(%S+)%s*(.*)$")
  local test = number and TESTS[number]
  if not test then
    say("the loot tests (v7):")
    for _, line in ipairs(HELP) do say(line) end
    return
  end
  local ok, err = pcall(test, more)
  if not ok then
    log("ERROR", "loot " .. number .. ": " .. show(err))
    say("that test hit an error (logged): " .. show(err))
  end
end

-- Related events, with the time: logged within a minute of any loot test; LOOT_READY always.
local watcher = CreateFrame("Frame")
for _, event in ipairs(BAG_EVENTS) do
  pcall(watcher.RegisterEvent, watcher, event)
end
watcher:SetScript("OnEvent", function(_, event, ...)
  local packed = { n = select("#", ...), ... }
  local ok, err = pcall(function()
    if event == "LOOT_READY" then
      log("LOOT_READY", ("%s; %s"):format(clock(), packed.n > 0 and showArgs(packed) or "no args"))
      Loot.OnLootWindow("LOOT_READY")
      return
    end
    -- CHAT_MSG_LOOT, CHAT_MSG_SYSTEM and LOOT_SLOT_CLEARED are logged by BFProbe.lua itself.
    if lastAct and now() - lastAct <= WATCH_SECONDS then
      log(event, ("%.1fs after the last loot test; %s; %s"):format(now() - lastAct, clock(), showArgs(packed)))
    end
  end)
  if not ok then log("ERROR", event .. ": " .. show(err)) end
end)
