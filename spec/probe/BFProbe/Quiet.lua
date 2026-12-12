-- luacheck: ignore
-- BF Probe v8, the quiet-sync tests (/bfprobe quiet <n>): where the award code can go once it
-- leaves raid chat, and whether the add-on can reload the game from a click. 1 a printed line,
-- 2 a whisper to yourself, 3 a private channel, 4 a hidden add-on message to yourself, 5 two chat
-- sends from one click, 6 ReloadUI from a click and from a timer. Each logs what was tried, what
-- happened (ran, error text, result, or blocked by ADDON_ACTION_BLOCKED) and the related events
-- with the time. A step that errors is logged, never raised; a call the game lacks is logged as
-- missing. Every sent or printed line carries a unique marker (BFQ, the question's number, the
-- time of day, a count) that Robert searches for in Logs/WoWChatLog.txt. What the probe says in
-- chat never repeats a marker, so only the tested lines hold one.
local ADDON_NAME, ns = ...
ns = ns or {}
local Quiet = {}
ns.Quiet = Quiet

local WATCH_SECONDS = 15
local LEAVE_HOLD = 5

local seq = 0
local window, windowButton
local filtered, filters = 0, {}
local chan
local leaving -- the channel just left: its notices stay hidden a little longer
local seen = {}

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

local function now()
  local ok, t = pcall(GetTime)
  return ok and t or 0
end

local function clock()
  return ("t=%.2f"):format(now())
end

-- Runs a game function by its global path; a missing one is ok = false with the word "missing".
local function callPath(path, ...)
  local fn = _G
  for part in path:gmatch("[^.]+") do
    fn = type(fn) == "table" and fn[part] or nil
  end
  if type(fn) ~= "function" then return false, "missing" end
  return pcall(fn, ...)
end

-- The first of these paths the game has, and what it returned.
local function firstPath(paths, ...)
  for _, path in ipairs(paths) do
    local ok, a, b = callPath(path, ...)
    if not (ok == false and a == "missing") then return path, ok, a, b end
  end
  return paths[1], false, "missing"
end

local function after(seconds, fn)
  local ok, err = callPath("C_Timer.After", seconds, function()
    local ran, problem = pcall(fn)
    if not ran then log("ERROR", "quiet timer: " .. show(problem)) end
  end)
  if not ok then
    log("QUIET_TIMER", ("%s; C_Timer.After %s; the step after %s s did not run"):format(clock(),
      err == "missing" and "is missing" or "raised: " .. show(err), show(seconds)))
  end
end

-- A marker no other line carries: the question, the time of day and a count.
local function marker(question)
  seq = seq + 1
  return ("BFQ%s-%s-%d"):format(question, date("%H%M%S"), seq)
end

local function fullName()
  local ok, name = callPath("GetUnitName", "player", true)
  if ok and type(name) == "string" and not isSecret(name) then return name end
  local okFull, first, realm = callPath("UnitFullName", "player")
  if okFull and type(first) == "string" and not isSecret(first) then
    return (realm and realm ~= "") and (first .. " " .. realm) or first
  end
end

local function firstName()
  local ok, name = callPath("UnitName", "player")
  if ok and type(name) == "string" and not isSecret(name) then return name end
end

-- The player's name in each form the probe tries: { label, name }.
local function nameForms()
  local forms = {}
  local full, first = fullName(), firstName()
  if full then forms[#forms + 1] = { "full name", full } end
  if first and first ~= full then forms[#forms + 1] = { "first name alone", first } end
  return forms
end

local function blockedNow() return ns.blockedCount or 0 end

local function enumText(enumTable, value)
  if ns.enumName then return ns.enumName(enumTable, value) end
  return show(value)
end

-- Sends one chat line through C_ChatInfo.SendChatMessage (the plain call when the game lacks it).
-- Logs the call, its result and whether the game blocked it; returns "sent", "blocked", "error" or "missing".
local function send(question, label, text, chatType, target, how)
  local before = blockedNow()
  local path, ok, result = firstPath({ "C_ChatInfo.SendChatMessage", "SendChatMessage" }, text, chatType, nil, target)
  local blocked = blockedNow() > before
  local outcome
  if not ok and result == "missing" then
    outcome = "missing"
  elseif not ok then
    outcome = "error"
  elseif blocked then
    outcome = "blocked"
  else
    outcome = "sent"
  end
  log("QUIET_SEND", ("q%s; %s; %s; %s; %s(%s, %s) %s%s; blocked by ADDON_ACTION_BLOCKED: %s"):format(question,
    how, clock(), label, path, chatType, show(target),
    ok and ("ran, result " .. show(result)) or (result == "missing" and "is missing" or "raised: " .. show(result)),
    "", blocked and "yes" or "no"))
  return outcome
end

local function logEvent(event, question, detail)
  log("QUIET_EVENT", ("%s; %s; %s"):format(event, clock(), detail))
end

-- Filters --------------------------------------------------------------------------------------------

local function hasMarker(text)
  return type(text) == "string" and not isSecret(text) and text:find("BFQ", 1, true) ~= nil
end

-- Hides the marker lines in the chat windows; counts what it hid and logs the sender form it saw.
local function whisperFilter(_, event, text, sender)
  if hasMarker(text) then
    filtered = filtered + 1
    logEvent("FILTER " .. tostring(event), nil, ("hid a line from %s"):format(show(sender)))
    return true
  end
  return false
end

local function channelNoticeFilter(_, event, ...)
  if not (chan or leaving) then return false end
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if type(value) == "string" and not isSecret(value)
        and ((chan and value:find(chan.name, 1, true)) or (leaving and value:find(leaving.name, 1, true))) then
      filtered = filtered + 1
      logEvent("FILTER " .. tostring(event), nil, "hid a channel notice: " .. show((...)))
      return true
    end
  end
  return false
end

local function addFilter(event, fn)
  if filters[event] then return end
  local path, ok, err = firstPath({ "ChatFrameUtil.AddMessageEventFilter", "ChatFrame_AddMessageEventFilter" }, event, fn)
  if ok then
    filters[event] = fn
  end
  log("QUIET_FILTER", ("add filter for %s: %s %s"):format(event, path,
    ok and "ran" or (err == "missing" and "is missing" or "raised: " .. show(err))))
end

local function removeFilters()
  for event, fn in pairs(filters) do
    -- The channel notice filters stay while a channel is joined or was just left.
    if not ((chan or leaving) and event:find("CHANNEL_NOTICE", 1, true)) then
      local path, ok, err = firstPath({ "ChatFrameUtil.RemoveMessageEventFilter",
        "ChatFrame_RemoveMessageEventFilter" }, event, fn)
      log("QUIET_FILTER", ("remove filter for %s: %s %s"):format(event, path,
        ok and "ran" or (err == "missing" and "is missing" or "raised: " .. show(err))))
      filters[event] = nil
    end
  end
end

local function lastTellTarget()
  local ok, target = callPath("ChatEdit_GetLastTellTarget")
  if not ok then return target == "missing" and "ChatEdit_GetLastTellTarget is missing" or "error " .. show(target) end
  return show(target)
end

local function chatLogState(turnOn)
  local ok, result = callPath("LoggingChat", turnOn)
  local okRead, state = callPath("LoggingChat")
  log("QUIET_CHATLOG", ("%s; LoggingChat(%s) %s; now on: %s"):format(clock(), show(turnOn),
    ok and ("ran, returned " .. show(result)) or (result == "missing" and "is missing" or "raised: " .. show(result)),
    okRead and show(state) or "unknown"))
  return okRead and state
end

-- Question 1: a printed line ------------------------------------------------------------------------

local function printTest()
  local mark = marker(1)
  local okPrint, errPrint = callPath("print", "BF Probe quiet test, question 1, print: " .. mark .. "p")
  log("QUIET_PRINT", ("%s; print %s"):format(clock(), okPrint and "ran"
    or (errPrint == "missing" and "is missing" or "raised: " .. show(errPrint))))
  local frame = _G.DEFAULT_CHAT_FRAME
  if not frame or type(frame.AddMessage) ~= "function" then
    log("QUIET_PRINT", "DEFAULT_CHAT_FRAME:AddMessage is missing")
  else
    local ok, err = pcall(frame.AddMessage, frame, "BF Probe quiet test, question 1, AddMessage: " .. mark .. "m")
    log("QUIET_PRINT", ("%s; DEFAULT_CHAT_FRAME:AddMessage %s"):format(clock(), ok and "ran" or "raised: " .. show(err)))
  end
  log("QUIET_PRINT", "marker " .. mark .. " (p after it: print, m: AddMessage)")
  say("question 1 done: two lines with a BFQ1 marker were printed. Search the chat log file for BFQ1.")
end

-- Question 2: a whisper to yourself ------------------------------------------------------------------

local function whisperRun(how, noFilter)
  chatLogState(true)
  if not noFilter then
    addFilter("CHAT_MSG_WHISPER", whisperFilter)
    addFilter("CHAT_MSG_WHISPER_INFORM", whisperFilter)
  end
  local forms = nameForms()
  if #forms == 0 then
    log("QUIET_WHISPER", "no name for the player; nothing sent")
    say("question 2: the game gave no name for you; nothing sent.")
    return
  end
  local before, filteredBefore = lastTellTarget(), filtered
  log("QUIET_WHISPER", ("%s; %s; filter %s; /r answers (before): %s"):format(clock(), how,
    noFilter and "off" or "on", before))
  for _, form in ipairs(forms) do
    send(2, "whisper to " .. form[1], "BF Probe quiet test, question 2: " .. marker(2), "WHISPER", form[2], how)
  end
  after(4, function()
    log("QUIET_WHISPER", ("%s; 4 s later: /r answers (after): %s; lines hidden by the filter so far: %d"):format(
      clock(), lastTellTarget(), filtered - filteredBefore))
    say("question 2 done. Look at the chat windows: did a whisper line, tab or window show, or a sound play? Then /bfprobe copy.")
  end)
  after(WATCH_SECONDS, removeFilters)
end

-- Question 3: a private channel ------------------------------------------------------------------------

local function removeFromWindows(name)
  local removed, tried, last = 0, 0, "no chat window"
  for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
    local frame = _G["ChatFrame" .. i]
    if frame then
      tried = tried + 1
      local path, ok, err = firstPath({ "ChatFrameUtil.RemoveChannel", "ChatFrame_RemoveChannel" }, frame, name)
      last = ("%s %s"):format(path, ok and "ran" or (err == "missing" and "is missing" or "raised: " .. show(err)))
      if ok then removed = removed + 1 end
    end
  end
  log("QUIET_CHANNEL", ("%s; removed %s from %d of %d chat window(s); last: %s"):format(clock(), name, removed, tried, last))
end

local function channelId(name)
  local ok, id = callPath("GetChannelName", name)
  if ok and type(id) == "number" and id > 0 then return id end
end

local function leaveChannel(why)
  if not chan then
    say("no probe channel is joined.")
    return
  end
  local ok, err = callPath("LeaveChannelByName", chan.name)
  log("QUIET_CHANNEL", ("%s; %s; LeaveChannelByName(%s) %s; still in it: %s"):format(clock(), why, chan.name,
    ok and "ran" or (err == "missing" and "is missing" or "raised: " .. show(err)), show(channelId(chan.name) ~= nil)))
  -- The game may deliver the leave notice after the call returns: keep hiding it for 5 seconds.
  local left = chan
  leaving, chan = left, nil
  after(LEAVE_HOLD, function()
    if leaving == left then leaving = nil end
    log("QUIET_CHANNEL", ("%s; %s s after leaving %s: its notice filters are released"):format(clock(), LEAVE_HOLD,
      left.name))
    removeFilters()
  end)
end

local function channelJoin(how)
  chatLogState(true)
  if chan then
    say("the probe channel is already joined.")
    return
  end
  local name = "bfprobeq" .. date("%H%M%S")
  chan = { name = name, password = "bfq" .. seq }
  addFilter("CHAT_MSG_CHANNEL_NOTICE", channelNoticeFilter)
  addFilter("CHAT_MSG_CHANNEL_NOTICE_USER", channelNoticeFilter)
  local ok, err, extra = callPath("JoinTemporaryChannel", name, chan.password)
  log("QUIET_CHANNEL", ("%s; %s; JoinTemporaryChannel(%s, password) %s"):format(clock(), how, name,
    ok and ("ran, returned " .. show(err) .. ", " .. show(extra)) or (err == "missing" and "is missing" or "raised: " .. show(err))))
  if not ok then
    chan = nil
    removeFilters()
    say("question 3: the channel couldn't be joined (logged).")
    return
  end
  removeFromWindows(name)
  after(2, function()
    if not chan then return end
    chan.id = channelId(name)
    log("QUIET_CHANNEL", ("%s; 2 s later: GetChannelName(%s) gives %s"):format(clock(), name, show(chan.id)))
    removeFromWindows(name)
  end)
  say("question 3: the channel is joined. Now click the button to send its lines.")
end

-- From the click: one marker line into the channel now; one from a timer 3 seconds on.
local function channelSend(question, how)
  if not chan then
    log("QUIET_CHANNEL", "q" .. question .. "; no channel joined, so not tried")
    return "not tried"
  end
  chan.id = channelId(chan.name) or chan.id
  if not chan.id then
    log("QUIET_CHANNEL", ("q%s; %s; GetChannelName(%s) gives no number, so not tried"):format(question, how, chan.name))
    return "not tried"
  end
  return send(question, "channel line", "BF Probe quiet test, question " .. question .. ": " .. marker(question),
    "CHANNEL", chan.id, how)
end

local function channelClick(how)
  channelSend(3, how)
  after(3, function()
    channelSend(3, "timer, 3 s after " .. how)
  end)
  say("question 3: a line was sent now and one follows in 3 seconds. Look at the chat windows, then /bfprobe copy. "
    .. "Leave with /bfprobe quiet leave when done (question 5 also needs it joined).")
end

-- Question 4: a hidden add-on message to yourself ------------------------------------------------------

local function addonMessageTest()
  chatLogState(true)
  local forms = nameForms()
  if #forms == 0 then
    log("QUIET_ADDON", "no name for the player; nothing sent")
    return
  end
  for _, form in ipairs(forms) do
    local text = marker(4)
    local ok, result = callPath("C_ChatInfo.SendAddonMessage", ns.PREFIX or "BFProbe", text, "WHISPER", form[2])
    log("QUIET_ADDON", ("%s; %s; SendAddonMessage(WHISPER, %s) %s"):format(clock(), form[1], form[2],
      ok and ("ran, result " .. enumText(Enum and Enum.SendAddonMessageResult, result))
        or (result == "missing" and "is missing" or "raised: " .. show(result))))
  end
  say("question 4: hidden messages to yourself were sent; whether they arrived is in /bfprobe copy. Search the chat log file for BFQ4.")
end

-- Question 5: two chat sends from one click ------------------------------------------------------------

local function twoSends(how)
  chatLogState(true)
  addFilter("CHAT_MSG_WHISPER", whisperFilter)
  addFilter("CHAT_MSG_WHISPER_INFORM", whisperFilter)
  local results = {}
  results[#results + 1] = "visible SAY line: " .. send(5, "visible line", "BF Probe quiet test, question 5 visible: " .. marker(5),
    "SAY", nil, how)
  local forms = nameForms()
  if forms[1] then
    results[#results + 1] = "whisper code: " .. send(5, "whisper code", "BF Probe quiet test, question 5 code: " .. marker(5),
      "WHISPER", forms[1][2], how)
  else
    results[#results + 1] = "whisper code: not tried (no name)"
  end
  results[#results + 1] = "channel code: " .. channelSend(5, how)
  log("QUIET_TWO", ("%s; %s; %s"):format(clock(), how, table.concat(results, "; ")))
  after(4, function()
    log("QUIET_TWO", ("%s; 4 s later, lines hidden by filters: %d; events seen for question 5: %s"):format(clock(), filtered,
      show(seen[5] or 0)))
    if chan then leaveChannel("end of question 5") end
    removeFilters()
    say("question 5 done (channel left). Both lines going out is in /bfprobe copy.")
  end)
end

-- Question 6: ReloadUI -----------------------------------------------------------------------------------

local function reloadTest(how)
  if not BFProbeDB then return end
  BFProbeDB.quietReload = { how = how, at = date("%Y-%m-%d %H:%M:%S"), time = now() }
  log("QUIET_RELOAD", ("%s; %s; saved the note, now calling ReloadUI"):format(clock(), how))
  local ok, err = callPath("ReloadUI")
  log("QUIET_RELOAD", ("%s; %s; ReloadUI %s"):format(clock(), how,
    ok and "returned (the game may still be going down)" or (err == "missing" and "is missing" or "raised: " .. show(err))))
  after(3, function()
    -- Still running 3 seconds on: the reload did not happen.
    if BFProbeDB and BFProbeDB.quietReload and BFProbeDB.quietReload.how == how then
      log("QUIET_RELOAD", ("%s; %s; the game was still running 3 s after ReloadUI: no reload"):format(clock(), how))
      BFProbeDB.quietReload = nil
    end
  end)
end

local function reloadTimer()
  say("question 6: ReloadUI will be called from a timer in 3 seconds. The game should NOT reload by itself; if it does, say so.")
  after(3, function() reloadTest("timer") end)
end

-- The page's button -------------------------------------------------------------------------------------------

local ACTIONS = {
  ["2"] = { label = "Whisper myself (2)", run = function() whisperRun("click") end },
  ["3"] = { label = "Send channel lines (3)", run = function() channelClick("click") end },
  ["5"] = { label = "Visible line + code (5)", run = function() twoSends("click") end },
  ["6"] = { label = "Reload the game (6)", run = function() reloadTest("click") end },
}

local function showButton(key, text)
  if not window then
    window = CreateFrame("Frame", "BFProbeQuietWindow", UIParent)
    window:SetSize(220, 40)
    window:SetPoint("CENTER", 0, 150)
    windowButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    windowButton:SetSize(200, 26)
    windowButton:SetPoint("CENTER")
  end
  local action = ACTIONS[key]
  say(text)
  windowButton:SetText(action.label)
  windowButton:SetScript("OnClick", function()
    local ok, err = pcall(action.run)
    if not ok then log("ERROR", "quiet " .. key .. " click: " .. show(err)) end
  end)
  window:Show()
end

-- The button on screen, for the tests.
function Quiet.Button() return windowButton end

-- Dispatch -------------------------------------------------------------------------------------------------------

local function help()
  say("the quiet-sync tests (v8): each also logs to /bfprobe copy")
  say("/bfprobe quiet 1 - a printed line (print and AddMessage)")
  say("/bfprobe quiet 2 [now|nofilter] - a whisper to yourself: a button; now sends from the typed command")
  say("/bfprobe quiet 3 - a private channel: joins it, then a button sends a line (and one 3 s later); /bfprobe quiet leave")
  say("/bfprobe quiet 4 - a hidden add-on message to yourself")
  say("/bfprobe quiet 5 [now] - a visible SAY line and the code by whisper and channel, from one click (join 3 first)")
  say("/bfprobe quiet 6 [now|timer] - ReloadUI from a click (button), a typed command or a timer")
end

function Quiet.Run(rest)
  local key, more = rest:match("^(%S+)%s*(.*)$")
  more = more and more:lower() or ""
  if key == "1" then
    chatLogState(true)
    printTest()
  elseif key == "2" then
    if more == "now" then whisperRun("typed command")
    elseif more == "nofilter" then whisperRun("typed command", true)
    else showButton("2", "a button is on screen: click it to whisper yourself.") end
  elseif key == "3" then
    if more == "now" and chan then channelClick("typed command")
    else
      channelJoin("typed command")
      showButton("3", "a button is on screen: wait 3 s after joining, then click it.")
    end
  elseif key == "leave" then
    leaveChannel("typed command")
  elseif key == "4" then
    addonMessageTest()
  elseif key == "5" then
    if more == "now" then twoSends("typed command") else showButton("5", "a button is on screen: click it for one visible line and the code.") end
  elseif key == "6" then
    if more == "now" then reloadTest("typed command")
    elseif more == "timer" then reloadTimer()
    else showButton("6", "a button is on screen: clicking it reloads the game.") end
  else
    help()
  end
end

-- Events ---------------------------------------------------------------------------------------------------------

local EVENTS = { "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE",
  "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD" }

local watcher = CreateFrame("Frame")
local missing = {}
for _, event in ipairs(EVENTS) do
  if not pcall(watcher.RegisterEvent, watcher, event) then missing[#missing + 1] = event end
end
if #missing > 0 then log("MISSING_EVENTS", "quiet: " .. table.concat(missing, ", ")) end

local handlers = {}

local function markerQuestion(text)
  return type(text) == "string" and not isSecret(text) and text:match("BFQ(%d)%-")
end

local function chatHandler(event)
  return function(text, sender, _, channelName)
    local question = markerQuestion(text)
    if event:find("CHANNEL_NOTICE", 1, true) then
      local current = chan or leaving
      if current and (show(channelName)):find(current.name, 1, true) then
        logEvent(event, nil, ("notice %s; sender %s; channel %s"):format(show(text), show(sender), show(channelName)))
      end
      return
    end
    if isSecret(text) then
      logEvent(event, nil, "<secret> text; sender " .. show(sender))
    elseif question then
      seen[tonumber(question)] = (seen[tonumber(question)] or 0) + 1
      logEvent(event, question, ("sender %s; channel %s; %s"):format(show(sender), show(channelName), text))
    end
  end
end

for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE",
  "CHAT_MSG_CHANNEL_NOTICE_USER" }) do
  handlers[event] = chatHandler(event)
end

function handlers.CHAT_MSG_ADDON(prefix, text, channel, sender)
  local question = markerQuestion(text)
  if question then
    logEvent("CHAT_MSG_ADDON", question, ("prefix %s; channel %s; sender %s; %s"):format(show(prefix), show(channel),
      show(sender), text))
  end
end

-- At the next load: did the reload happen, and how was it asked for?
function handlers.PLAYER_ENTERING_WORLD(isLogin, isReload)
  local note = BFProbeDB and BFProbeDB.quietReload
  if not note then return end
  BFProbeDB.quietReload = nil
  log("QUIET_RELOAD", ("load after a note saved at %s: asked by %s; isLogin %s, isReload %s; so the reload %s"):format(
    show(note.at), show(note.how), show(isLogin), show(isReload), isReload and "happened" or "did not look like one"))
  say(("a reload asked for by %s happened (logged)."):format(show(note.how)))
end

watcher:SetScript("OnEvent", function(_, event, ...)
  local handler = handlers[event]
  if not handler then return end
  local ok, err = pcall(handler, ...)
  if not ok then log("ERROR", event .. ": " .. show(err)) end
end)
