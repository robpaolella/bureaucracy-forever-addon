-- luacheck: ignore
-- BF Probe v7, the loot tests 4 to 8 (/bfprobe loot 4 ...): 4 the trade window, 5 who can receive,
-- 6 hidden messages in a boss fight, 7 a member's Roll button, 8 invites (v6, unchanged). Each logs
-- what was tried, what happened (ran, error text, or blocked by ADDON_ACTION_BLOCKED) and the
-- related events with the time. A step that errors is logged, never raised; a call the game lacks
-- is logged as missing. Acting only when asked: placing an item on TRADE_SHOW with no click
-- (/bfprobe loot 4 auto) fires on the next trade window only, once, then switches itself off.
local ADDON_NAME, ns = ...
ns = ns or {}
local Loot = ns.Loot
if not Loot then return end

local callPath, clock = Loot.callPath, Loot.clock
local WATCH_SECONDS = 30
local BURST = 20
local TRADE_SLOTS = 6

local owed, armedMode
local seq = 0
local tradeOpen, closedAt
local partner = "no trade yet"
local lastError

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

local function now()
  local ok, t = pcall(GetTime)
  return ok and t or 0
end

local function packArgs(...)
  local args = {}
  for i = 1, select("#", ...) do args[#args + 1] = show((select(i, ...))) end
  return table.concat(args, ", ")
end

-- The trade partner's names, or why there are none.
local function partnerText()
  if not tradeOpen then return "no trade open" end
  local ok, first = callPath("UnitName", "NPC")
  local okFull, full = callPath("GetUnitName", "NPC", true)
  if not ok and not okFull then return "no partner name (UnitName and GetUnitName unavailable)" end
  return ("UnitName %s; GetUnitName %s"):format(ok and show(first) or "error", okFull and show(full) or "error")
end

-- What each side has in the trade slots, as the game tells it now.
local function offerText()
  local mine, theirs = {}, {}
  for i = 1, TRADE_SLOTS do
    local ok, link = callPath("GetTradePlayerItemLink", i)
    if ok and link then
      local okInfo, name, _, count = callPath("GetTradePlayerItemInfo", i)
      mine[#mine + 1] = ("%d=%s%s"):format(i, show(link), okInfo and (" (%s x%s)"):format(show(name), show(count)) or "")
    elseif not ok then
      mine[#mine + 1] = i .. "=" .. (link == "missing" and "GetTradePlayerItemLink is missing" or "error " .. show(link))
      break
    end
  end
  for i = 1, TRADE_SLOTS do
    local ok, link = callPath("GetTradeTargetItemLink", i)
    if ok and link then
      theirs[#theirs + 1] = ("%d=%s"):format(i, show(link))
    elseif not ok then
      theirs[#theirs + 1] = i .. "=" .. (link == "missing" and "GetTradeTargetItemLink is missing" or "error " .. show(link))
      break
    end
  end
  return ("mine [%s]; theirs [%s]"):format(table.concat(mine, ", "), table.concat(theirs, ", "))
end

local function combatText()
  local ok, on = callPath("InCombatLockdown")
  return ("combat %s"):format(ok and show(on) or "?")
end

-- Question 4: the trade window -----------------------------------------------------------------

local function logTrade(event, ...)
  seq = seq + 1
  log("TRADE_" .. event, ("#%d %s; %s; %s; args %s; %s"):format(seq, clock(), partnerText(), combatText(),
    packArgs(...), tradeOpen and offerText() or "no trade open"))
end

local function firstFreeSlot()
  for i = 1, TRADE_SLOTS do
    local ok, link = callPath("GetTradePlayerItemLink", i)
    if ok and not link then return i end
  end
end

-- Runs one call and logs its result: ran (with what it returned), raised an error, or blocked.
local function step(label, path, ...)
  local before = ns.blockedCount or 0
  local ok, result = callPath(path, ...)
  local text
  if not ok then
    text = result == "missing" and (path .. " is missing on this client") or ("raised an error: " .. show(result))
  elseif (ns.blockedCount or 0) > before then
    text = "blocked (ADDON_ACTION_BLOCKED)"
  else
    text = "ran, returned: " .. show(result)
  end
  return ok, ("%s %s(%s): %s"):format(label, path, packArgs(...), text)
end

-- Puts the owed item in the first free trade slot. how: what triggered it; mode: "pickup" (pick it up and
-- click the slot) or "use" (use it with the trade window open).
function Loot.PlaceOwed(how, mode)
  if not tradeOpen then
    log("TRADE_PLACE", ("%s; %s; no trade open"):format(how, mode))
    say("no trade window is open.")
    return
  end
  if not owed then
    log("TRADE_PLACE", ("%s; %s; no owed item set (loot 4 set <bag> <slot>)"):format(how, mode))
    say("no owed item set: /bfprobe loot 4 set <bag> <slot>.")
    return
  end
  local slot = firstFreeSlot()
  if not slot then
    log("TRADE_PLACE", ("%s; %s; no free trade slot; %s"):format(how, mode, offerText()))
    return
  end
  local parts = {}
  if mode == "use" then
    local _, text = step("use", "C_Container.UseContainerItem", owed.bag, owed.slot)
    parts[#parts + 1] = text
  else
    local okPick, pick = step("pick up", "C_Container.PickupContainerItem", owed.bag, owed.slot)
    parts[#parts + 1] = pick
    if okPick then
      local _, click = step("click", "ClickTradeButton", slot)
      parts[#parts + 1] = click
    end
    local okCursor, cursor = callPath("CursorHasItem")
    if okCursor and cursor then
      local _, cleared = step("clear", "ClearCursor")
      parts[#parts + 1] = "cursor still held; " .. cleared
    end
  end
  log("TRADE_PLACE", ("%s; %s; %s; slot %d; bag %d slot %d; %s; %s"):format(how, mode, clock(), slot,
    owed.bag, owed.slot, table.concat(parts, " / "), offerText()))
  say(("%s: tried to place bag %d slot %d in trade slot %d. Does it show in the trade?"):format(how, owed.bag,
    owed.slot, slot))
end

local function ownedPlace(how, mode)
  local ok, err = pcall(Loot.PlaceOwed, how, mode)
  if not ok then log("ERROR", "loot 4 " .. how .. ": " .. show(err)) end
end

local window
local function tradeWindow()
  if window then
    window:Show()
    return
  end
  window = CreateFrame("Frame", "BFProbeTradeWindow", UIParent)
  window:SetSize(180, 40)
  window:SetPoint("CENTER", 0, 150)
  local b = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  b:SetSize(160, 24)
  b:SetPoint("CENTER")
  b:SetText("Place owed item")
  b:SetScript("OnClick", function() ownedPlace("click", "pickup") end)
  window.button = b
end

local function itemAt(bag, slot)
  local ok, info = callPath("C_Container.GetContainerItemInfo", bag, slot)
  if ok and type(info) == "table" then return info.hyperlink end
end

local function tradeTest(rest)
  local sub, arg = rest:lower():match("^(%S*)%s*(.-)$")
  if sub == "set" then
    local bag, slot = arg:match("^(%d+)%s+(%d+)$")
    if not bag then
      say("loot 4 set <bag> <slot>: the item you owe.")
      return
    end
    owed = { bag = tonumber(bag), slot = tonumber(slot) }
    local link = itemAt(owed.bag, owed.slot)
    log("TRADE_OWED", ("bag %d slot %d: %s"):format(owed.bag, owed.slot, show(link)))
    say(("owed item: bag %s slot %s %s."):format(bag, slot, show(link)))
  elseif sub == "place" then
    Loot.PlaceOwed("typed command", arg == "use" and "use" or "pickup")
  elseif sub == "auto" then
    armedMode = arg == "use" and "use" or "pickup"
    log("TRADE_AUTO", "armed (" .. armedMode .. "): the next trade window places the owed item by itself, once")
    say("armed: the next trade window places the owed item by itself, once, then this switches off.")
  elseif sub == "off" then
    armedMode = nil
    say("switched off.")
  elseif sub == "state" then
    log("TRADE_STATE", ("%s; %s; %s; owed %s; armed %s"):format(clock(), partnerText(), combatText(),
      owed and ("bag %d slot %d"):format(owed.bag, owed.slot) or "none", armedMode or "no"))
    say("state logged.")
  else
    tradeWindow()
    say("a Place owed item button is on screen. First: loot 4 set <bag> <slot>, then open a trade. "
      .. "Also: loot 4 place [use] (typed), loot 4 auto [use] (on the next trade window, by itself, once), "
      .. "loot 4 off, loot 4 state.")
  end
end

-- Question 5: who can receive --------------------------------------------------------------------

local function receiveTest(rest)
  local strings = {}
  for name, value in pairs(_G) do
    if type(name) == "string" and name:find("^ERR_TRADE") and type(value) == "string" then
      strings[#strings + 1] = ("%s = %s"):format(name, value)
    end
  end
  table.sort(strings)
  local named = type(ERR_TRADE_NOT_ON_TAPLIST) == "string" and ERR_TRADE_NOT_ON_TAPLIST or "MISSING"
  log("TRADE_WHO", ("%s; %s; %s; %s; last error: %s; ERR_TRADE_NOT_ON_TAPLIST = %s; note: %s"):format(clock(),
    partnerText(), combatText(), tradeOpen and offerText() or "no trade open", lastError or "none", named,
    rest ~= "" and rest or "none"))
  log("TRADE_WHO_STRINGS", #strings > 0 and table.concat(strings, " / ") or "no ERR_TRADE strings on this client")
  say(("logged: partner %s, last error %s. Add a note: loot 5 at the kill: yes."):format(partnerText(),
    lastError or "none"))
end

-- Question 6: hidden messages ---------------------------------------------------------------------

local sent = 0

local function groupChannel()
  if IsInRaid and IsInRaid() then return "RAID" end
  if IsInGroup and IsInGroup() then return "PARTY" end
end

-- Sends one hidden message and returns its result name.
local function sendHidden(channel, target)
  sent = sent + 1
  local text = ("fight %d %s"):format(sent, date("%H:%M:%S"))
  local ok, result = callPath("C_ChatInfo.SendAddonMessage", ns.PREFIX or "BFProbe", text, channel, target)
  local name
  if not ok then
    name = result == "missing" and "C_ChatInfo.SendAddonMessage is missing" or "raised an error: " .. show(result)
  else
    name = ns.enumName and ns.enumName(Enum and Enum.SendAddonMessageResult, result) or show(result)
  end
  return name, text
end

local function messageTest(rest)
  local sub, arg = rest:match("^(%S*)%s*(.-)$")
  sub = sub:lower()
  -- A name alone ("loot 6 Ana Vale") sends to the group and whispers that name.
  if sub ~= "" and sub ~= "group" and sub ~= "whisper" and sub ~= "burst" then
    sub, arg = "", rest
  end
  local channel = groupChannel()
  local where = ("%s; %s"):format(clock(), combatText())
  if sub == "burst" then
    local _, locked = callPath("C_ChatInfo.InChatMessagingLockdown")
    local _, inCombat = callPath("InCombatLockdown")
    if inCombat or locked == true then
      log("MSG_BURST", ("%s; not sent: in combat or chat lockdown (burst is for out of combat)"):format(where))
      say("not sent: the burst test is for out of combat.")
      return
    end
    if not channel then
      log("MSG_BURST", where .. "; not sent: no group")
      say("join a group first.")
      return
    end
    local counts, order = {}, {}
    for _ = 1, BURST do
      local name = sendHidden(channel)
      if not counts[name] then order[#order + 1] = name end
      counts[name] = (counts[name] or 0) + 1
    end
    local parts = {}
    for _, name in ipairs(order) do parts[#parts + 1] = ("%s x%d"):format(name, counts[name]) end
    log("MSG_BURST", ("%s; %d to %s: %s"):format(where, BURST, channel, table.concat(parts, ", ")))
    say(("sent %d to your %s: %s."):format(BURST, channel:lower(), table.concat(parts, ", ")))
    return
  end
  local results = {}
  if sub ~= "whisper" then
    if channel then
      local name, text = sendHidden(channel)
      results[#results + 1] = ("%s '%s': %s"):format(channel, text, name)
    else
      results[#results + 1] = "group: not sent, no group"
    end
  end
  if sub ~= "group" then
    local target = arg ~= "" and arg or (tradeOpen and partner ~= "no trade yet" and partner) or nil
    if not target or target == "" then
      results[#results + 1] = "whisper: not sent, no name (loot 6 whisper <name>, or have a trade open)"
    else
      local name, text = sendHidden("WHISPER", target)
      results[#results + 1] = ("WHISPER to %s '%s': %s"):format(target, text, name)
    end
  end
  log("MSG_SEND", ("%s; %s"):format(where, table.concat(results, " / ")))
  say(table.concat(results, "; ") .. ".")
end

-- Question 7: a member's Roll button -----------------------------------------------------------------

local rollWindow
local function doRoll(how)
  local before = ns.blockedCount or 0
  local ok, result = callPath("RandomRoll", 1, 100)
  local text
  if not ok then
    text = result == "missing" and "RandomRoll is missing on this client" or "raised an error: " .. show(result)
  elseif (ns.blockedCount or 0) > before then
    text = "blocked (ADDON_ACTION_BLOCKED)"
  else
    text = "ran, returned: " .. show(result)
  end
  log("ROLL", ("%s; %s; %s; RandomRoll(1, 100): %s"):format(how, clock(), combatText(), text))
  say(("%s: RandomRoll(1, 100) %s. The roll line arrives as a system message (logged as CHAT_MSG_SYSTEM roll)."):format(
    how, text))
end

local function rollTest(rest)
  if rest:lower() == "now" then
    doRoll("typed command")
    return
  end
  if not rollWindow then
    rollWindow = CreateFrame("Frame", "BFProbeRollWindow", UIParent)
    rollWindow:SetSize(180, 40)
    rollWindow:SetPoint("CENTER", 0, 100)
    local b = CreateFrame("Button", nil, rollWindow, "UIPanelButtonTemplate")
    b:SetSize(160, 24)
    b:SetPoint("CENTER")
    b:SetText("Roll 1-100")
    b:SetScript("OnClick", function()
      local ok, err = pcall(doRoll, "click")
      if not ok then log("ERROR", "loot 7 click: " .. show(err)) end
    end)
  else
    rollWindow:Show()
  end
  say("a Roll 1-100 button is on screen: the guildmate clicks it; the leader reads the roll line in the log. "
    .. "Also: loot 7 now (typed).")
end

-- Question 8: invites --------------------------------------------------------------------------------

local function inviteTest()
  log("INVITES", "question 8 is v6's invite tests, unchanged: /bfprobe calls, strings, invite, where, many, convert")
  say("question 8 is v6's invite tests, unchanged: /bfprobe calls, /bfprobe strings, /bfprobe invite ..., "
    .. "/bfprobe where ..., /bfprobe many ..., /bfprobe convert ... (steps in the issue).")
end

Loot.AddTest(4, tradeTest, "/bfprobe loot 4 - the trade window: a button; set <bag> <slot>, place [use], auto [use], off, state")
Loot.AddTest(5, receiveTest, "/bfprobe loot 5 [note] - who can receive: logs the partner, offer and last error after a trade")
Loot.AddTest(6, messageTest, "/bfprobe loot 6 [<name>|group|whisper <name>|burst] - hidden messages in a boss fight; burst sends 20 out of combat")
Loot.AddTest(7, rollTest, "/bfprobe loot 7 [now] - a Roll 1-100 button for a member")
Loot.AddTest(8, inviteTest, "/bfprobe loot 8 - invites: v6's tests, unchanged")

-- Events ----------------------------------------------------------------------------------------------

local EVENTS = { "TRADE_REQUEST", "TRADE_REQUEST_CANCEL", "TRADE_SHOW", "TRADE_CLOSED", "TRADE_UPDATE",
  "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED",
  "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE", "CHAT_MSG_SYSTEM" }

local watcher = CreateFrame("Frame")
local missing = {}
for _, event in ipairs(EVENTS) do
  if not pcall(watcher.RegisterEvent, watcher, event) then missing[#missing + 1] = event end
end
if #missing > 0 then log("MISSING_EVENTS", "trade: " .. table.concat(missing, ", ")) end

local function watching()
  return tradeOpen or (closedAt and now() - closedAt <= WATCH_SECONDS)
end

local handlers = {}

function handlers.TRADE_SHOW(...)
  tradeOpen = true
  closedAt = nil
  lastError = nil
  -- Remember the partner for whispers; the name is as the game gives it.
  local ok, full = callPath("GetUnitName", "NPC", true)
  partner = ok and type(full) == "string" and full or "unknown"
  logTrade("SHOW", ...)
  if armedMode then
    local mode = armedMode
    armedMode = nil
    log("TRADE_AUTO", "TRADE_SHOW; armed placing runs once, now switched off")
    ownedPlace("TRADE_SHOW", mode)
  end
end

function handlers.TRADE_CLOSED(...)
  logTrade("CLOSED", ...)
  tradeOpen = false
  closedAt = now()
end

for _, event in ipairs({ "TRADE_REQUEST", "TRADE_REQUEST_CANCEL", "TRADE_UPDATE", "TRADE_PLAYER_ITEM_CHANGED",
  "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED" }) do
  handlers[event] = function(...) logTrade((event:gsub("^TRADE_", "")), ...) end
end

-- "Trade complete." and any error text, within the trade and 30 seconds after it.
function handlers.UI_INFO_MESSAGE(code, text)
  if not watching() then return end
  seq = seq + 1
  local complete = type(ERR_TRADE_COMPLETE) == "string" and text == ERR_TRADE_COMPLETE
  log("UI_INFO_MESSAGE", ("#%d %s; trade open %s; %s; %s"):format(seq, clock(), show(tradeOpen),
    packArgs(code, text), complete and "this is ERR_TRADE_COMPLETE" or "other text"))
end

function handlers.UI_ERROR_MESSAGE(code, text)
  if not watching() then return end
  seq = seq + 1
  lastError = ("%s %s"):format(show(code), show(text))
  log("UI_ERROR_MESSAGE", ("#%d %s; trade open %s; %s"):format(seq, clock(), show(tradeOpen), packArgs(code, text)))
end

function handlers.CHAT_MSG_SYSTEM(text)
  if not watching() then return end
  seq = seq + 1
  log("CHAT_MSG_SYSTEM trade", ("#%d %s; trade open %s; %s"):format(seq, clock(), show(tradeOpen), show(text)))
end

watcher:SetScript("OnEvent", function(_, event, ...)
  local handler = handlers[event]
  if not handler then return end
  local ok, err = pcall(handler, ...)
  if not ok then log("ERROR", event .. ": " .. show(err)) end
end)
