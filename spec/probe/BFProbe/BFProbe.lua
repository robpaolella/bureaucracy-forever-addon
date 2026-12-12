-- luacheck: ignore
-- BF Probe v8: a throwaway test add-on, posted on issues #3, #33, #196 and #206, not part of the add-on.
-- It is kept here as a folder (BFProbe.toc, this file, Look.lua and Media) so its tests can run it and
-- Robert can copy it into Interface\AddOns. It is not in the add-on's .toc and not in the release zip.
-- v7 adds the look test (Look.lua): /bfprobe look, and the loot tests (Loot.lua): /bfprobe loot.
-- v8 adds the quiet-sync tests (Quiet.lua): /bfprobe quiet, where the award code can go and ReloadUI from a click.
-- BF Probe: a one-off test of what WoW Forever lets a loot add-on see and do.
-- It writes what it sees to BFProbeDB, which the game saves on logout or /reload.
-- It acts only when asked: a test line in chat, a hidden ping, a master loot hand-out, or the
-- timer test (which also switches the chat log off and straight back on), or the lines test
-- (party, raid and raid warning lines from a timer), or the invite tests (v6: group invites and
-- converting to a raid, with the game's replies logged).
-- At each login or /reload it also reports what BFProbeInbox.lua says.
-- Delete the BFProbe folder when the tests are done.

local ADDON_NAME, ns = ...
ns = ns or {}
local PREFIX = "BFProbe"
local MAX_LOG = 500
-- The paste test text in issue #3 of bureaucracy-forever-addon.
local PASTE_EXPECTED = { length = 7445, lines = 164, checksum = 812064 }

local probe = CreateFrame("Frame")
local handlers = {}
local window
local lastGroupSize
local missingEvents = {}

local function isSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) == true
end

-- A value as plain text for the log, or "<secret>" when the game hides it from add-ons.
local function show(value)
  if isSecret(value) then return "<secret>" end
  if value == nil then return "nil" end
  local ok, text = pcall(tostring, value)
  return ok and text or "<error>"
end

local function showArgs(...)
  local parts = {}
  for i = 1, select("#", ...) do
    parts[#parts + 1] = show((select(i, ...)))
  end
  return table.concat(parts, ", ")
end

local function say(text)
  print("|cff33ff99BF Probe:|r " .. text)
end

local function enumName(enumTable, value)
  if enumTable == nil or isSecret(value) then return show(value) end
  for name, v in pairs(enumTable) do
    if v == value then return name end
  end
  return show(value)
end

local function restrictions()
  if not (C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
      and Enum and Enum.AddOnRestrictionType) then
    return "n/a"
  end
  local active = {}
  for name, value in pairs(Enum.AddOnRestrictionType) do
    local ok, on = pcall(C_RestrictedActions.IsAddOnRestrictionActive, value)
    if not ok then
      active[#active + 1] = name .. "?"
    elseif not isSecret(on) and on then
      active[#active + 1] = name
    end
  end
  table.sort(active)
  return #active > 0 and table.concat(active, "+") or "none"
end

local function chatLockdown()
  if not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then return "n/a" end
  local ok, on = pcall(C_ChatInfo.InChatMessagingLockdown)
  return ok and show(on) or "error"
end

-- Where the player is and which add-on limits are on, added to every log entry.
-- The game reports no limits at all while a limit is changing, so say so instead.
local function context(limitChanging)
  local inInstance, instanceType = IsInInstance()
  local zone = GetInstanceInfo()
  return ("%s; instance %s %s; combat %s; chat lockdown %s; limits %s"):format(
    show(zone), show(inInstance), show(instanceType), show(InCombatLockdown()),
    chatLockdown(), limitChanging and "(changing, see entry)" or restrictions())
end

local function log(event, detail, limitChanging)
  if not BFProbeDB then return end
  local entries = BFProbeDB.log
  entries[#entries + 1] = ("%s ; %s ; %s @ %s"):format(date("%Y-%m-%d %H:%M:%S"), event, detail,
    context(limitChanging))
  while #entries > MAX_LOG do table.remove(entries, 1) end
end

local function buildText()
  local version, build, _, interface = GetBuildInfo()
  return ("%s.%s, interface %s, project %s (Camelot %s)"):format(show(version), show(build),
    show(interface), show(WOW_PROJECT_ID), show(WOW_PROJECT_CAMELOT))
end

local function unitName(unit)
  local ok, name, realm = pcall(UnitName, unit)
  if not ok then return "error" end
  if isSecret(name) then return "<secret>" end
  if name == nil then return "nil" end
  if isSecret(realm) then return name .. " / <secret>" end
  if realm and realm ~= "" then return name .. " / " .. realm end
  return name
end

local function playerText()
  local ok, name, realm = pcall(UnitFullName, "player")
  return ("UnitName %s; UnitFullName %s / %s"):format(unitName("player"),
    ok and show(name) or "error", ok and show(realm) or "error")
end

local function roster()
  local count = GetNumGroupMembers()
  if isSecret(count) then return "<secret count>" end
  if count == 0 then return "not in a group" end
  local names = {}
  if IsInRaid() then
    for i = 1, count do
      local ok, name = pcall(GetRaidRosterInfo, i)
      names[#names + 1] = ok and show(name) or "error"
    end
  else
    names[#names + 1] = unitName("player")
    for i = 1, count - 1 do
      names[#names + 1] = unitName("party" .. i)
    end
  end
  return count .. " in group: " .. table.concat(names, ", ")
end

local function lootMethod()
  if not (C_PartyInfo and C_PartyInfo.GetLootMethod) then return "n/a" end
  local ok, method, partyIndex, raidIndex = pcall(C_PartyInfo.GetLootMethod)
  if not ok then return "error" end
  return ("%s (master looter party %s, raid %s)"):format(enumName(Enum and Enum.LootMethod, method),
    show(partyIndex), show(raidIndex))
end

local function availableLootMethods()
  if not (C_PartyInfo and C_PartyInfo.GetAvailableLootMethods) then return "n/a" end
  local ok, methods = pcall(C_PartyInfo.GetAvailableLootMethods)
  if not ok or type(methods) ~= "table" then return "error" end
  local names = {}
  for _, method in ipairs(methods) do
    names[#names + 1] = enumName(Enum and Enum.LootMethod, method)
  end
  return table.concat(names, ", ")
end

local QUALITY_NAMES = { [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }

local function lootThreshold()
  local ok, threshold = pcall(GetLootThreshold)
  if not ok then return "error" end
  if isSecret(threshold) then return "<secret>" end
  return ("%s (%s)"):format(show(threshold), QUALITY_NAMES[threshold] or "?")
end

local function legacyLoot()
  if not (C_Loot and C_Loot.IsLegacyLootModeEnabled) then return "n/a" end
  local ok, on = pcall(C_Loot.IsLegacyLootModeEnabled)
  return ok and show(on) or "error"
end

local function masterLootCandidates(slot)
  local names = {}
  for i = 1, 40 do
    local ok, name = pcall(GetMasterLootCandidate, slot, i)
    if ok and isSecret(name) then
      names[#names + 1] = i .. "=<secret>"
    elseif ok and name then
      names[#names + 1] = i .. "=" .. name
    end
  end
  return names
end

local function describeLoot()
  local count = GetNumLootItems()
  if isSecret(count) then return "<secret>", { "the item count is hidden" } end
  local lines = {}
  for slot = 1, count do
    local _, _, name, quantity, _, quality, locked = pcall(GetLootSlotInfo, slot)
    local okLink, link = pcall(GetLootSlotLink, slot)
    local label
    if not okLink then
      label = "error"
    elseif isSecret(link) then
      label = "<secret link>"
    elseif link then
      label = link
    else
      label = show(name)
    end
    local candidates = masterLootCandidates(slot)
    lines[#lines + 1] = ("slot %d: %s x%s, quality %s, locked %s%s"):format(slot, label,
      show(quantity), show(quality), show(locked),
      #candidates > 0 and ("; master loot to " .. table.concat(candidates, ", ")) or "")
  end
  return count, lines
end

-- Commands ------------------------------------------------------------------

local function check()
  local lines = {
    "client " .. buildText(),
    "you: " .. playerText(),
    "group: " .. roster(),
    "loot method " .. lootMethod() .. "; available: " .. availableLootMethods(),
    "loot threshold " .. lootThreshold(),
    "legacy loot mode " .. legacyLoot(),
    "where: " .. context(),
  }
  for _, line in ipairs(lines) do say(line) end
  log("CHECK", table.concat(lines, " / "))
end

local function postTestLine()
  local channel = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or "SAY"
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  local ok, err = pcall(send, "BF Probe test line, please ignore", channel)
  log("POST_TEST_LINE", ("channel %s; call ok %s %s"):format(channel, show(ok), show(err)))
  say(("asked the game to post a test line in %s (call ok: %s). Did it appear in chat?"):format(
    channel:lower(), show(ok)))
end

local function checkPaste()
  local text = window.box:GetText()
  text = text:gsub("\r", "")
  text = text:gsub("%s+$", "")
  local checksum, lines = 0, 1
  for i = 1, #text do
    local byte = text:byte(i)
    checksum = (checksum * 31 + byte) % 1000003
    if byte == 10 then lines = lines + 1 end
  end
  local match = #text == PASTE_EXPECTED.length and lines == PASTE_EXPECTED.lines
    and checksum == PASTE_EXPECTED.checksum
  BFProbeDB.paste = { length = #text, lines = lines, checksum = checksum, match = match,
    first = text:sub(1, 40), last = text:sub(-40) }
  log("PASTE_CHECK", ("%d characters, %d lines, checksum %d, match %s"):format(
    #text, lines, checksum, show(match)))
  if match then
    say("paste test PASSED: all 164 lines arrived exactly.")
  else
    say(("paste test DIFFERENT: got %d characters, %d lines, checksum %d; expected %d, %d, %d."):format(
      #text, lines, checksum, PASTE_EXPECTED.length, PASTE_EXPECTED.lines, PASTE_EXPECTED.checksum))
  end
end

local function button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 24)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function buildWindow()
  local frame = CreateFrame("Frame", "BFProbeWindow", UIParent)
  frame:SetSize(560, 380)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  tinsert(UISpecialFrames, "BFProbeWindow")

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.85)

  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", 12, -10)
  frame.title:SetPoint("TOPRIGHT", -12, -10)
  frame.title:SetJustifyH("LEFT")

  -- A scrolling box when the client has the standard template, a clipped one if not.
  local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  if not ok then
    scroll = CreateFrame("ScrollFrame", nil, frame)
  end
  scroll:SetPoint("TOPLEFT", 12, -34)
  scroll:SetPoint("BOTTOMRIGHT", -34, 44)

  local box = CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetMaxLetters(0)
  box:SetAutoFocus(false)
  box:EnableMouse(true)
  box:SetFontObject(ChatFontNormal)
  box:SetSize(510, 300)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  scroll:SetScrollChild(box)
  scroll:EnableMouse(true)
  scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
  frame.box = box

  local close = button(frame, "Close", 80, function() frame:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -12, 12)
  local post = button(frame, "Post test line in chat", 180, postTestLine)
  post:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local verify = button(frame, "Check pasted text", 150, checkPaste)
  verify:SetPoint("RIGHT", post, "LEFT", -8, 0)
  return frame
end

local function openWindow(title, text)
  window = window or buildWindow()
  window.title:SetText(title)
  window.box:SetText(text)
  window:Show()
  window.box:SetFocus()
  if text ~= "" then window.box:HighlightText() end
end

local function exportText()
  local out = { "BF Probe export " .. date("%Y-%m-%d %H:%M:%S"), "client " .. buildText(),
    "loads " .. BFProbeDB.loads }
  local entries = BFProbeDB.log
  for i = math.max(1, #entries - 199), #entries do
    -- Item links carry | codes, which the box would draw instead of copying.
    out[#out + 1] = (entries[i]:gsub("|", "!"))
  end
  return table.concat(out, "\n")
end

-- Send one hidden message on a channel and return the result's name; the call's errors are caught.
local function sendHidden(text, channel)
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel)
  return ok, ok and enumName(Enum and Enum.SendAddonMessageResult, result) or show(result)
end

local function ping()
  local channel = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
  if not channel then
    say("join a group first: the ping goes to BF Probe on your group members' screens.")
    return
  end
  local ok, resultName = sendHidden("ping " .. date("%H:%M:%S"), channel)
  log("PING", ("channel %s; call ok %s; result %s"):format(channel, show(ok), resultName))
  say(("sent a hidden ping to your %s: %s."):format(channel:lower(), resultName))
end

-- One hidden message to the whole guild, for two members who aren't grouped: the log shows
-- whether it arrives (CHAT_MSG_ADDON in GUILD) and whether the sender hears itself.
local function guildTest()
  local grouped = ("in group %s, in raid %s"):format(show(IsInGroup()), show(IsInRaid()))
  if not IsInGuild() then
    log("GUILD_SEND", "not sent: not in a guild; " .. grouped)
    say("you aren't in a guild, so nothing was sent.")
    return
  end
  local text = "guild " .. date("%H:%M:%S")
  local ok, resultName = sendHidden(text, "GUILD")
  log("GUILD_SEND", ("GUILD '%s'; call ok %s; result %s; %s"):format(text, show(ok), resultName, grouped))
  say(("sent a hidden message to your guild (%s): %s."):format(grouped, resultName))
end

-- Every exact form your name could take in the master loot list: "First", "First Last" or
-- "First-Last". Only an exact match counts, so an item can't go to someone else.
local function ownNames()
  local myNames = {}
  for _, fetch in ipairs({ UnitName, UnitFullName }) do
    local ok, name, second = pcall(fetch, "player")
    if ok and name and not isSecret(name) then
      myNames[name] = true
      if second and not isSecret(second) and second ~= "" then
        myNames[name .. " " .. second] = true
        myNames[name .. "-" .. second] = true
      end
    end
  end
  return myNames
end

-- Give the first master loot item to yourself, or with toOther to the first person on the
-- list who isn't you.
local function give(toOther)
  local count = GetNumLootItems()
  if isSecret(count) or count == 0 then
    say("open a loot window first, as master looter, with an item at or above the loot threshold.")
    return
  end
  local myNames = ownNames()
  if next(myNames) == nil then
    say("your own name is hidden from add-ons right now.")
    return
  end
  local seen = {}
  for slot = 1, count do
    for i = 1, 40 do
      local ok, candidate = pcall(GetMasterLootCandidate, slot, i)
      if ok and isSecret(candidate) then
        seen[#seen + 1] = "<secret>"
      elseif ok and candidate then
        seen[#seen + 1] = candidate
        if (myNames[candidate] == true) ~= (toOther == true) then
          local okLink, link = pcall(GetLootSlotLink, slot)
          local gave, err = pcall(GiveMasterLoot, slot, i)
          log("GIVE", ("slot %d (%s) to candidate %d (%s)%s: call ok %s %s"):format(slot,
            okLink and show(link) or "error", i, candidate, toOther and ", not you" or "",
            show(gave), show(err)))
          say(("asked the game to give slot %d to %s (call ok: %s). Did it land in %s bags?"):format(
            slot, toOther and candidate or "you", show(gave), toOther and "their" or "your"))
          return
        end
      end
    end
  end
  log("GIVE", ("no %s; candidates seen: %s"):format(toOther and "one else on the list" or "exact match",
    table.concat(seen, ", ")))
  say(("found no master loot item in this window that %s can receive. Candidates seen: %s"):format(
    toOther and "anyone but you" or "you", #seen > 0 and table.concat(seen, ", ") or "none"))
end

local TIMER_LINE = "BF Probe timer line, please ignore"

local function chatLogging()
  local ok, on = pcall(LoggingChat)
  return ok and show(on) or "error"
end

-- What the add-on can still do with no click behind it: a hidden message, a chat line and
-- the chat log switch, each from a timer.
local function timerBody()
  local channel = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
  local sends = {}
  if channel then
    sends[1] = { channel }
  else
    -- Alone, whisper yourself, in each form your name could take.
    local first, last = UnitFullName("player")
    if first and not isSecret(first) then
      sends[#sends + 1] = { "WHISPER", first }
      if last and not isSecret(last) and last ~= "" then
        sends[#sends + 1] = { "WHISPER", first .. " " .. last }
        sends[#sends + 1] = { "WHISPER", first .. "-" .. last }
      end
    end
  end
  for _, s in ipairs(sends) do
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, "timer " .. date("%H:%M:%S"), s[1], s[2])
    log("TIMER_PING", ("channel %s%s; call ok %s; result %s"):format(s[1], s[2] and (" to " .. s[2]) or "",
      show(ok), ok and enumName(Enum and Enum.SendAddonMessageResult, result) or show(result)))
  end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  local okLine, errLine = pcall(send, TIMER_LINE, "SAY")
  log("TIMER_LINE", ("channel SAY; call ok %s %s"):format(show(okLine), show(errLine)))
  local before = chatLogging()
  local okOff = pcall(LoggingChat, false)
  local afterOff = chatLogging()
  local okOn = pcall(LoggingChat, true)
  local afterOn = chatLogging()
  log("TIMER_CHATLOG", ("chat log on: before %s; after switching off %s (call ok %s); after switching on %s (call ok %s)"):format(
    before, afterOff, show(okOff), afterOn, show(okOn)))
  say(("timer test done. Chat log on: before %s, after off %s, after on %s. Did a /say line appear, "
    .. "and a 'got a hidden ping' line?"):format(before, afterOff, afterOn))
end

local function timerTest()
  say("timer test: in 3 seconds, with no click behind it, BF Probe sends a hidden message, "
    .. "posts a /say line and switches the chat log off and on again.")
  C_Timer.After(3, function()
    local ok, err = pcall(timerBody)
    if not ok then
      log("ERROR", "timer test: " .. show(err))
      say("the timer test hit an error: " .. show(err))
    end
  end)
end

-- Chat lines to the group, each sent from a timer with no click behind it: a party line in a
-- party; a raid line and a raid warning in a raid.
local lineAttempt

local function hasWarningRights()
  local ok, allowed = pcall(function()
    return UnitIsGroupLeader("player") == true or UnitIsGroupAssistant("player") == true
  end)
  return ok and allowed
end

-- What to send now, and what to tell the player about what won't be sent.
local function linesPlan()
  local plan, notes = {}, {}
  if IsInRaid() then
    plan[1] = { label = "raid line", text = "BF Probe raid line from a timer, please ignore", channel = "RAID" }
    if hasWarningRights() then
      plan[2] = { label = "raid warning", text = "BF Probe raid warning from a timer, please ignore",
        channel = "RAID_WARNING" }
    else
      notes[#notes + 1] = "you aren't the raid leader or an assistant, so no raid warning is tried."
    end
  elseif IsInGroup() then
    plan[1] = { label = "party line", text = "BF Probe party line from a timer, please ignore", channel = "PARTY" }
  else
    notes[#notes + 1] = "you aren't in a party or raid, so nothing would be sent. Form a party first."
  end
  return plan, notes
end

local function sendLine(item)
  lineAttempt = item
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  local ok, err = pcall(send, item.text, item.channel)
  lineAttempt = nil
  local result = "sent (the game took it, no block reported)"
  if not ok then
    result = "error: " .. show(err)
  elseif item.blocked then
    result = "blocked (ADDON_ACTION_BLOCKED)"
  end
  log("LINES_" .. item.channel, ("%s; call ok %s; %s"):format(item.label, show(ok), result))
  say(("%s: %s. Did it appear in chat?"):format(item.label, result))
end

local function linesBody()
  local plan, notes = linesPlan()
  for _, note in ipairs(notes) do
    log("LINES", note)
    say(note)
  end
  for _, item in ipairs(plan) do sendLine(item) end
end

local function linesTest()
  local plan, notes = linesPlan()
  for _, note in ipairs(notes) do say(note) end
  if #plan == 0 then
    log("LINES", "nothing to send: " .. notes[1])
    return
  end
  local names = {}
  for _, item in ipairs(plan) do names[#names + 1] = item.label end
  say(("lines test: in 3 seconds, with no click behind it, BF Probe sends: %s."):format(
    table.concat(names, " and ")))
  C_Timer.After(3, function()
    local ok, err = pcall(linesBody)
    if not ok then
      log("ERROR", "lines test: " .. show(err))
      say("the lines test hit an error: " .. show(err))
    end
  end)
end

-- Invites (v6) ----------------------------------------------------------------
-- What WoW Forever does with group invites and converting to a raid. Every call is wrapped,
-- so a missing call, no group, no rights or an error is logged, never raised.
local WATCH_SECONDS = 180
local lastAttempt, lastTarget, currentCall, pendingOnEvent

local function pack(...)
  return { n = select("#", ...), ... }
end

-- Seconds since the last invite or convert call, while the game's replies still count.
local function sinceAttempt()
  if not lastAttempt then return nil end
  local elapsed = GetTime() - lastAttempt
  if elapsed > WATCH_SECONDS then return nil end
  return ("%.1f"):format(elapsed)
end

local function raidState()
  local ok, raid, group, count = pcall(function() return IsInRaid(), IsInGroup(), GetNumGroupMembers() end)
  if not ok then return "group state: error" end
  return ("IsInRaid %s; IsInGroup %s; %s member(s)"):format(show(raid), show(group), show(count))
end

local function rightsText()
  local ok, leader, assistant = pcall(function()
    return UnitIsGroupLeader("player"), UnitIsGroupAssistant("player")
  end)
  if not ok then return "rights: error" end
  return ("%s; leader %s; assistant %s"):format(raidState(), show(leader), show(assistant))
end

local INVITE_CALLS = {
  party = { name = "C_PartyInfo.InviteUnit", get = function() return C_PartyInfo and C_PartyInfo.InviteUnit end },
  unit = { name = "InviteUnit", get = function() return InviteUnit end },
  byname = { name = "InviteByName", get = function() return InviteByName end },
}
local INVITE_ORDER = { "party", "unit", "byname" }
local CONVERT_CALLS = {
  party = { name = "C_PartyInfo.ConvertToRaid", get = function() return C_PartyInfo and C_PartyInfo.ConvertToRaid end },
  global = { name = "ConvertToRaid", get = function() return ConvertToRaid end },
}
local CONVERT_ORDER = { "party", "global" }

-- The wanted call, or the first that exists. Returns its record and the function (nil if missing).
local function pickCall(calls, order, wanted)
  if wanted then
    local call = calls[wanted]
    return call, call and call.get()
  end
  for _, key in ipairs(order) do
    local fn = calls[key].get()
    if type(fn) == "function" then return calls[key], fn end
  end
  return nil
end

-- Runs one call and logs what happened: ran (with what it returned), raised an error, or was
-- blocked. Returns the result text.
local function callAndLog(tag, how, calls, order, wanted, ...)
  local call, fn = pickCall(calls, order, wanted)
  local detail
  if not call then
    detail = "no call of this kind exists on this client"
  elseif type(fn) ~= "function" then
    detail = call.name .. " is missing on this client"
  end
  if detail then
    log(tag, ("%s; %s"):format(how, detail))
    say(detail .. ".")
    return detail
  end
  lastAttempt = GetTime()
  local record = { blocked = false }
  currentCall = record
  local results = pack(pcall(fn, ...))
  currentCall = nil
  local result
  if not results[1] then
    result = "raised an error: " .. show(results[2])
  elseif record.blocked then
    result = "blocked (ADDON_ACTION_BLOCKED)"
  else
    result = "ran, returned: " .. (results.n > 1 and showArgs(unpack(results, 2, results.n)) or "nothing")
  end
  log(tag, ("%s; %s(%s): %s; %s"):format(how, call.name, showArgs(...), result, rightsText()))
  say(("%s(%s) from %s: %s."):format(call.name, showArgs(...), how, result))
  return result
end

local function doInvite(how, wanted, form, name)
  local target = name
  if form == "dash" then target = name:gsub("%s+", "-") end
  lastTarget = name
  return callAndLog("INVITE", how, INVITE_CALLS, INVITE_ORDER, wanted, target)
end

local function doConvert(how, wanted, inviteName)
  local before = raidState()
  local result = callAndLog("CONVERT", how, CONVERT_CALLS, CONVERT_ORDER, wanted)
  local after = raidState()
  log("CONVERT_STATE", ("before: %s; right after the call: %s"):format(before, after))
  say(("right after converting: %s (before: %s)."):format(after, before))
  C_Timer.After(1, function()
    log("CONVERT_STATE", "one second later: " .. raidState())
    say("one second after converting: " .. raidState() .. ".")
  end)
  if inviteName and inviteName ~= "" then
    doInvite(how .. ", right after converting", nil, "space", inviteName)
  end
  return result
end

-- Runs action at once (click), in 3 seconds (timer) or on the next GROUP_ROSTER_UPDATE (event).
local function runWhere(trigger, action)
  local function guarded()
    local ok, err = pcall(action)
    if not ok then
      log("ERROR", "invite test from " .. trigger .. ": " .. show(err))
      say("the invite test hit an error: " .. show(err))
    end
  end
  if trigger == "click" then
    guarded()
  elseif trigger == "timer" then
    say("in 3 seconds, with no click behind it, BF Probe makes the call.")
    C_Timer.After(3, guarded)
  else
    pendingOnEvent = guarded
    say("waiting: the call goes out on the next group change (someone joins, leaves or is invited).")
  end
end

local TRIGGERS = { click = true, timer = true, event = true }

local function whereTest(kind, trigger, name)
  if not TRIGGERS[trigger] or (kind ~= "invite" and kind ~= "convert") then
    say("use: /bfprobe where invite|convert click|timer|event <name for invite>")
    return
  end
  if kind == "invite" and name == "" then
    say("add the name to invite, for example /bfprobe where invite timer Ana Vale")
    return
  end
  local how = trigger == "event" and "event (GROUP_ROSTER_UPDATE)" or trigger
  if kind == "invite" then
    runWhere(trigger, function() doInvite(how, nil, "space", name) end)
  else
    runWhere(trigger, function() doConvert(how, nil) end)
  end
end

-- /bfprobe invite [party|unit|byname] [space|dash] <name>
local function inviteTest(rest)
  local wanted, form
  while true do
    local word, remainder = rest:match("^(%S+)%s*(.*)$")
    word = word and word:lower()
    if word and INVITE_CALLS[word] and not wanted then
      wanted, rest = word, remainder
    elseif (word == "space" or word == "dash") and not form then
      form, rest = word, remainder
    else
      break
    end
  end
  if rest == "" then
    say("add the name to invite, for example /bfprobe invite dash Ana Vale")
    return
  end
  doInvite("click", wanted, form or "space", rest)
end

-- /bfprobe convert [party|global] [name to invite right after]
local function convertTest(rest)
  local word, remainder = rest:match("^(%S+)%s*(.*)$")
  local wanted
  if word and CONVERT_CALLS[word:lower()] then
    wanted, rest = word:lower(), remainder
  end
  doConvert("click", wanted, rest)
end

-- /bfprobe many click|timer <name>, <name>, <name>
local function manyTest(rest)
  local mode, list = rest:match("^(%S+)%s*(.*)$")
  mode = mode and mode:lower()
  local names = {}
  for name in (list or ""):gmatch("[^,]+") do
    name = strtrim(name)
    if name ~= "" then names[#names + 1] = name end
  end
  if (mode ~= "click" and mode ~= "timer") or #names == 0 then
    say("use: /bfprobe many click|timer Ana Vale, Bo Chen, Cy Dunn")
    return
  end
  if mode == "click" then
    for _, name in ipairs(names) do doInvite("click, one of " .. #names .. " in a row", nil, "space", name) end
  else
    say(("sending %d invites, one every second, each from a timer."):format(#names))
    for i, name in ipairs(names) do
      C_Timer.After(i, function()
        local ok, err = pcall(doInvite, "timer, one a second", nil, "space", name)
        if not ok then log("ERROR", "many timer: " .. show(err)) end
      end)
    end
  end
end

-- Which invite and convert calls exist.
local function callsTest()
  local lines = {}
  for _, set in ipairs({ { INVITE_CALLS, INVITE_ORDER }, { CONVERT_CALLS, CONVERT_ORDER } }) do
    for _, key in ipairs(set[2]) do
      local call = set[1][key]
      local fn = call.get()
      lines[#lines + 1] = ("%s: %s"):format(call.name, type(fn) == "function" and "exists" or "MISSING")
    end
  end
  for _, line in ipairs(lines) do say(line) end
  log("CALLS", table.concat(lines, "; "))
end

local NAMED_STRINGS = { "ERR_INVITE_PLAYER_S", "ERR_ALREADY_IN_GROUP_S", "ERR_BAD_PLAYER_NAME_S",
  "ERR_DECLINE_GROUP_S", "ERR_GROUP_FULL" }
local STRING_WORDS = { "INVITE", "GROUP", "PARTY", "RAID", "DECLINE", "ALREADY", "BAD_PLAYER", "LEADER",
  "OFFLINE", "IGNORE" }

-- The game's own message texts for invites: five named ones, and any other ERR_ string whose
-- name looks related.
local function stringsTest()
  local named, isNamed = {}, {}
  for _, name in ipairs(NAMED_STRINGS) do
    isNamed[name] = true
    local value = _G[name]
    named[#named + 1] = ("%s = %s"):format(name, type(value) == "string" and value or "MISSING")
    say(named[#named])
  end
  local others = {}
  for name, value in pairs(_G) do
    if type(name) == "string" and type(value) == "string" and name:find("^ERR_") and not isNamed[name] then
      for _, word in ipairs(STRING_WORDS) do
        if name:find(word, 1, true) then
          others[#others + 1] = ("%s = %s"):format(name, value)
          break
        end
      end
    end
  end
  table.sort(others)
  log("STRINGS", table.concat(named, " / "))
  log("STRINGS_OTHER", ("%d found: %s"):format(#others, table.concat(others, " / ")))
  say(("%d other related ERR_ strings found; all are in the log (use /bfprobe copy)."):format(#others))
end

local function help()
  say(("loaded %d time(s), %d entries logged. Commands:"):format(BFProbeDB.loads, #BFProbeDB.log))
  say("/bfprobe check - what the add-on can see right now")
  say("/bfprobe paste - the paste-in test")
  say("/bfprobe copy - the copy-out test")
  say("/bfprobe ping - send a hidden add-on message to your group")
  say("/bfprobe guild - send a hidden add-on message to your guild (not grouped: both players type it)")
  say("/bfprobe give - as master looter, give the first item you can receive to yourself")
  say("/bfprobe give other - as master looter, give the first item to the first person on the list who isn't you")
  say("/bfprobe timers - what the add-on can do with no click behind it")
  say("/bfprobe lines - in 3 seconds, send party, raid and raid warning lines from a timer")
  say("/bfprobe calls - which invite and convert calls exist")
  say("/bfprobe strings - the game's own invite message texts")
  say("/bfprobe invite [party|unit|byname] [space|dash] <name> - invite one player")
  say("/bfprobe where invite|convert click|timer|event [name] - invite or convert from a click, a timer or an event")
  say("/bfprobe many click|timer <name>, <name>, <name> - several invites")
  say("/bfprobe convert [party|global] [name] - convert to a raid, then invite the name right after")
  say("/bfprobe loot 1|2|3 - the loot tests (v7): take all, copies, trade time; /bfprobe loot lists them")
  say("/bfprobe quiet 1|2|3|4|5|6 - the quiet-sync tests (v8): where the award code can go, and ReloadUI; /bfprobe quiet lists them")
  say("/bfprobe look [panel number] - the look test: fonts, images and the window (v7)")
end

local function runCommand(command, raw)
  -- The invite tests take names, so they read the command as typed, not lowercased.
  local word, rest = raw:match("^(%S+)%s*(.*)$")
  word = word and word:lower()
  if word == "invite" then
    inviteTest(rest)
  elseif word == "where" then
    local kind, trigger, name = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    whereTest(kind and kind:lower() or "", trigger and trigger:lower() or "", name or "")
  elseif word == "many" then
    manyTest(rest)
  elseif word == "convert" then
    convertTest(rest)
  elseif word == "loot" then
    if ns.Loot then ns.Loot.Run(rest) else say("Loot.lua didn't load. Is it in the BFProbe folder?") end
  elseif word == "quiet" then
    if ns.Quiet then ns.Quiet.Run(rest) else say("Quiet.lua didn't load. Is it in the BFProbe folder?") end
  elseif word == "look" then
    if ns.Look then ns.Look.Open(rest) else say("Look.lua didn't load. Is it in the BFProbe folder?") end
  elseif command == "check" then
    check()
  elseif command == "paste" then
    openWindow("Paste test: click in the box, paste (Ctrl+V or Cmd+V), then click Check pasted text.", "")
  elseif command == "copy" then
    openWindow("Copy test: the text is selected. Copy it (Ctrl+C or Cmd+C) and paste it into Pi.",
      exportText())
  elseif command == "ping" then
    ping()
  elseif command == "guild" then
    guildTest()
  elseif command == "give" then
    give(false)
  elseif command == "give other" then
    give(true)
  elseif command == "timers" then
    timerTest()
  elseif command == "lines" then
    linesTest()
  elseif command == "calls" then
    callsTest()
  elseif command == "strings" then
    stringsTest()
  else
    help()
  end
end

-- What Look.lua uses.
ns.log, ns.say, ns.show, ns.ownNames, ns.isSecret = log, say, show, ownNames, isSecret
ns.enumName, ns.PREFIX = enumName, PREFIX

SLASH_BFPROBE1 = "/bfprobe"
SlashCmdList.BFPROBE = function(input)
  local raw = strtrim(input or "")
  local command = raw:lower()
  local ok, err = pcall(runCommand, command, raw)
  if not ok then
    log("ERROR", "/bfprobe " .. command .. ": " .. show(err))
    say("that command hit an error: " .. show(err))
  end
end

-- Events --------------------------------------------------------------------

function handlers.ADDON_LOADED(name)
  if name ~= ADDON_NAME then return end
  BFProbeDB = BFProbeDB or {}
  BFProbeDB.log = BFProbeDB.log or {}
  BFProbeDB.loads = (BFProbeDB.loads or 0) + 1
  BFProbeDB.client = buildText()
  local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
  log("LOADED", ("load %d; client %s; message prefix %s"):format(BFProbeDB.loads, BFProbeDB.client,
    ok and enumName(Enum and Enum.RegisterAddonMessagePrefixResult, result) or show(result)))
  if #missingEvents > 0 then
    log("MISSING_EVENTS", table.concat(missingEvents, ", "))
  end
  say(("loaded, load number %d. Client %s. Type /bfprobe for the commands."):format(
    BFProbeDB.loads, BFProbeDB.client))
  -- BFProbeInbox.lua stands in for the file the desktop helper will write. The test changes
  -- it outside the game, then checks that /reload reads the new text.
  local inbox = BFProbeInbox
  log("INBOX", "inbox file says " .. show(inbox))
  if inbox == nil then
    say("the inbox file didn't load. Is BFProbeInbox.lua in the BFProbe folder? Restart the game after adding it.")
  else
    say("inbox file says: " .. show(inbox))
  end
end

function handlers.LOOT_OPENED(autoLoot)
  local count, lines = describeLoot()
  log("LOOT_OPENED", ("%s item(s), auto loot %s, method %s: %s"):format(show(count), show(autoLoot),
    lootMethod(), table.concat(lines, " / ")))
  say(("loot window: %s item(s), loot method %s."):format(show(count), lootMethod()))
  for _, line in ipairs(lines) do say(line) end
  if ns.Loot then ns.Loot.OnLootWindow("LOOT_OPENED") end
end

function handlers.CHAT_MSG_LOOT(text, playerName, _, _, playerName2)
  log("CHAT_MSG_LOOT", ("text %s; player %s; player2 %s"):format(show(text), show(playerName),
    show(playerName2)))
end

function handlers.CHAT_MSG_SYSTEM(text)
  -- Within 3 minutes of an invite or convert call, every system message is logged with its
  -- delay, and whether it names the player as typed.
  local since = sinceAttempt()
  if isSecret(text) then
    log("CHAT_MSG_SYSTEM", "<secret>" .. (since and (" " .. since .. "s after the last call") or ""))
    say("a system message (a /roll?) arrived hidden from add-ons.")
  elseif type(text) == "string" and text:find("%(%d+%-%d+%)") then
    log("CHAT_MSG_SYSTEM roll", text)
    say("read a roll: " .. text)
  elseif type(text) == "string" and since then
    local mentions = "no"
    if lastTarget and (text:find(lastTarget, 1, true) or text:find((lastTarget:gsub("%s+", "-")), 1, true)) then
      mentions = "yes"
    end
    log("CHAT_MSG_SYSTEM invite", ("%ss after the last call; names %s: %s; text: %s"):format(since,
      show(lastTarget), mentions, text))
    say(("system message %ss after the last call: %s"):format(since, text))
  end
end

function handlers.PLAYER_ENTERING_WORLD(isLogin, isReload)
  log("PLAYER_ENTERING_WORLD", showArgs(isLogin, isReload) .. "; chat log on " .. chatLogging())
end

function handlers.CHAT_MSG_SAY(text, sender)
  if isSecret(text) or type(text) ~= "string" or not text:find("BF Probe", 1, true) then return end
  log("CHAT_MSG_SAY", ("from %s: %s"):format(show(sender), text))
end

function handlers.CHAT_MSG_ADDON(prefix, text, channel, sender)
  if isSecret(prefix) then
    log("CHAT_MSG_ADDON", "<secret prefix>")
  elseif prefix == PREFIX then
    log("CHAT_MSG_ADDON", ("from %s in %s: %s"):format(show(sender), show(channel), show(text)))
    say(("got a hidden ping from %s: %s"):format(show(sender), show(text)))
  end
end

function handlers.ENCOUNTER_END(encounterID, encounterName, difficultyID, groupSize, success)
  log("ENCOUNTER_END", showArgs(encounterID, encounterName, difficultyID, groupSize, success))
  say(("boss fight ended: %s (id %s), success %s."):format(show(encounterName), show(encounterID),
    show(success)))
end

function handlers.START_LOOT_ROLL(rollID, rollTime, lootHandle)
  local ok, link = pcall(GetLootRollItemLink, rollID)
  log("START_LOOT_ROLL", ("roll %s, time %s, handle %s, item %s"):format(show(rollID), show(rollTime),
    show(lootHandle), ok and show(link) or "error"))
end

function handlers.GROUP_ROSTER_UPDATE()
  local since = sinceAttempt()
  if since then
    log("GROUP_ROSTER_UPDATE invite", ("%ss after the last call; %s"):format(since, raidState()))
  end
  if pendingOnEvent then
    local action = pendingOnEvent
    pendingOnEvent = nil
    action()
  end
  local size = GetNumGroupMembers()
  if isSecret(size) or size == lastGroupSize then return end
  lastGroupSize = size
  log("GROUP_ROSTER_UPDATE", roster() .. "; loot method " .. lootMethod())
end

function handlers.PARTY_LOOT_METHOD_CHANGED()
  log("PARTY_LOOT_METHOD_CHANGED", lootMethod() .. "; threshold " .. lootThreshold()
    .. "; available: " .. availableLootMethods())
end

function handlers.ADDON_ACTION_BLOCKED(addonName, functionName)
  if lineAttempt then lineAttempt.blocked = true end
  if currentCall then currentCall.blocked = true end
  ns.blockedCount = (ns.blockedCount or 0) + 1
  log("ADDON_ACTION_BLOCKED", showArgs(addonName, functionName))
  say(("the game blocked %s from calling %s."):format(show(addonName), show(functionName)))
end
handlers.ADDON_ACTION_FORBIDDEN = handlers.ADDON_ACTION_BLOCKED

function handlers.ADDON_RESTRICTION_STATE_CHANGED(restrictionType, state)
  local typeName = enumName(Enum and Enum.AddOnRestrictionType, restrictionType)
  local stateName = enumName(Enum and Enum.AddOnRestrictionState, state)
  log("ADDON_RESTRICTION_STATE_CHANGED", typeName .. " " .. stateName, true)
  if typeName ~= "Combat" then
    say(("add-on limit %s is now %s."):format(typeName, stateName))
  end
end

local EVENTS = {
  "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "OPEN_MASTER_LOOT_LIST",
  "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM", "CHAT_MSG_ADDON", "CHAT_MSG_SAY",
  "ENCOUNTER_START", "ENCOUNTER_END", "ENCOUNTER_LOOT_RECEIVED",
  "START_LOOT_ROLL", "LOOT_ITEM_ROLL_WON", "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED",
  "LEGACY_LOOT_RULES_CHANGED", "ADDON_RESTRICTION_STATE_CHANGED",
  "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN",
}

for _, event in ipairs(EVENTS) do
  if not pcall(probe.RegisterEvent, probe, event) then missingEvents[#missingEvents + 1] = event end
end

local reportedError = false
probe:SetScript("OnEvent", function(_, event, ...)
  local handler = handlers[event]
  local ok, err
  if handler then
    ok, err = pcall(handler, ...)
  else
    ok, err = pcall(log, event, showArgs(...))
  end
  if not ok then
    pcall(log, "ERROR", event .. ": " .. show(err))
    if not reportedError then
      reportedError = true
      say("hit an error (logged). The tests still count; carry on.")
    end
  end
end)
