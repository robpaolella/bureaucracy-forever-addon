-- Owed: the owed ledger (#223; plan #206, Q4; design B, design/213-loot/: brief.md Confirmed decisions
-- 5, 9 and 10, states to-trade, reminder and boss-fight). The loot master holds the drops in their
-- bags (Drops) and awards them later; an awarded copy is owed to its winner until it is traded or
-- marked Handed over. This file decides when each award operation is made for a held copy:
--   Award      award: recorded, sent to officers and announced; the copy becomes owed. The loot
--              master's own award (and a disenchant/bank award whose pick is the loot master) needs
--              no trade: it is confirmed at once and the copy delivered.
--   Confirm    confirm (Handed over, or a matched trade, #241): the copy is delivered.
--   Undo       void, with an undo line: the copy is held again ("Undo award" once its time ran out
--              or it can't be traded).
--   GiveElse   replace, with one correction line: the copy is owed to the new winner.
-- Each operation is recorded and sent (Hub.SendOwn) at once. In a boss fight its chat line waits,
-- saved in BureaucracyForeverDB.waitingLines, and is posted by the loot master's next click after the
-- fight (PostWaiting; every action here posts them first): a line sent with no click behind it may be
-- blocked, and the add-on can't tell (AGENTS.md, Watch out for; #223, conductor's decision).
-- List says what's owed, most urgent first; Reminder says when a reminder point is due.
--
-- ASSUMPTION (Robert, 2026-12-11, #223: BF Probe v7 part two's tests pass, #197): the time left is
-- Drops.TimeLeft's, read from the trade line in the item's tooltip (Drops' ASSUMPTION 2).
local _, ns = ...

local Owed = {}
ns.Owed = Owed

-- The reminder points, in seconds left (design B's brief, Confirmed decisions 9), largest first.
Owed.POINTS = { 30 * 60, 10 * 60 }
-- Seconds between reminder checks.
Owed.checkEvery = 15

local DB = "DISENCHANT_BANK"
-- To trade's order (design B, owed(all)): Ran out, then by time left, then Unknown, then Can't trade.
local RANK = { expired = 1, tradeable = 2, missing = 3, untradeable = 4 }

local fighting = false
-- Whether a chat line must wait: a boss fight, or the game's chat lock.
local function locked() return fighting or ns.Popup.ChatLocked() end

-- Chat lines ----------------------------------------------------------------------------------------

local function waiting()
  ns.db.waitingLines = ns.db.waitingLines or {}
  return ns.db.waitingLines
end

-- Sends a line; false and why when the game refuses it, or blocks it (a send with no click behind
-- it: the game says so with ADDON_ACTION_BLOCKED, when it does at once).
local blocked = false
ns.On("ADDON_ACTION_BLOCKED", function(_, call)
  if call == "SendChatMessage" then blocked = true end
end)
local function send(line)
  blocked = false
  local ok, err = pcall(C_ChatInfo.SendChatMessage, line, IsInRaid() and "RAID" or "PARTY")
  if ok and blocked then return false, "blocked: no click behind it" end
  return ok, err
end
-- Loot's Announce loot (#382) sends its lines the same way.
Owed.Send = send

-- The lines waiting for the end of a boss fight, oldest first: { line, what, at } each.
function Owed.Waiting()
  local list = {}
  for i, entry in ipairs(ns.db.waitingLines or {}) do
    list[i] = { line = entry.line, what = entry.what, at = entry.at }
  end
  return list
end

-- Posts the waiting lines in order, from a click (the loot list's and To trade's buttons call it
-- first, #245, #230). One the game refuses stays waiting, with the ones after it. Returns how many
-- were posted, or 0 and "fight" while a fight still locks chat.
function Owed.PostWaiting()
  local list = ns.db.waitingLines
  if not list or #list == 0 then return 0 end
  if locked() then return 0, "fight" end
  local posted = 0
  while #list > 0 do
    local ok, err = send(list[1].line)
    if not ok then
      ns.Log(list[1].what .. " still waiting: the game refused it (" .. tostring(err) .. ").")
      break
    end
    table.remove(list, 1)
    posted = posted + 1
  end
  if #list == 0 then ns.db.waitingLines = nil end
  return posted
end

-- Builds the operation's line and posts it now, or keeps it waiting in a fight (or behind lines still
-- waiting). Returns "posted", "waiting" or "not posted" (it couldn't be built or sent: logged, and the
-- officer told `told`, where "{chat}" is the chat tried).
local function announce(operation, data, what, told)
  local line, problem = ns.OpText.BuildLine(operation, data)
  if line then
    if locked() or #(ns.db.waitingLines or {}) > 0 then
      table.insert(waiting(), { line = line, what = what, at = time() })
      return "waiting"
    end
    local ok, err = send(line)
    if ok then return "posted" end
    problem = "the game refused it (" .. tostring(err) .. ")"
  end
  ns.Log(what .. " not posted: " .. problem)
  ns.Print(told:gsub("{chat}", ns.Popup.ChatName()) .. " Type /bf log for why.")
  return "not posted"
end

-- The ledger ----------------------------------------------------------------------------------------

local function linkOf(drop)
  return drop.link or select(2, ns.GetItemInfo(drop.item)) or ("item " .. drop.item)
end

-- An awarded drop not yet delivered, with its award, or nil and why: "unknown" or "not owed".
local function owedDrop(id)
  local drop = ns.Drops.Get(id)
  if not drop then return nil, "unknown" end
  if not drop.key or (drop.state ~= "owed" and drop.state ~= "unresolved") then return nil, "not owed" end
  return drop, ns.Records.Get(drop.key)
end

-- Marks the reminder points the copy's time left has already passed, so a copy awarded with less than
-- a point left counts only the lower points.
local function skipPassed(id)
  local state, left = ns.Drops.TimeLeft(id)
  if state ~= "tradeable" then return end
  for _, point in ipairs(Owed.POINTS) do
    if left < point then ns.Drops.Remind(id, point) end
  end
end

-- Confirms the drop's award and delivers the copy.
local function confirm(id, key)
  local op, why = ns.Records.Confirm(key)
  if not op then return nil, why end
  ns.Hub.SendOwn(op, why)
  ns.Drops.Deliver(id)
  return op
end

-- Moves the copy to its award (key) and, when it is owed to the loot master, confirms it at once.
local function owe(id, key, to)
  ns.Drops.Award(id, key, to)
  if not ns.IsPlayer(to) then return skipPassed(id) end
  local op, why = confirm(id, key)
  if not op then
    ns.Log("Owed: the loot master's own award " .. key .. " wasn't confirmed: " .. tostring(why))
  end
end

-- Who a new award of the drop is owed to: the winner, or for disenchant/bank the raid's pick; or nil
-- and "no pick".
local function ownerOf(drop, fields)
  if fields.method ~= DB then return fields.char end
  local pick = ns.Popup.DBPick(drop.raid)
  if not pick then return nil, "no pick" end
  return pick
end

-- The loot master awards a held copy (an unresolved one too, awarded to no one). fields: char (none
-- for disenchant/bank), user, method ("HR", "SR", "OPEN_ROLL", "LOOT_COUNCIL" or "DISENCHANT_BANK"),
-- roll, note, and boss when the drop has none. The award goes to the drop's raid and takes its
-- practice mark. Returns the award operation and how its line went ("posted", "waiting" or "not
-- posted"), or nil and why: "unknown", "not held", "winner" (no char, or one for disenchant/bank),
-- "no boss", "no pick" (disenchant/bank with no pick for the raid) or Records.Award's reasons. A
-- refusal changes nothing.
function Owed.Award(id, fields)
  local drop = ns.Drops.Get(id)
  if not drop then return nil, "unknown" end
  if drop.key or (drop.state ~= "held" and drop.state ~= "unresolved") then return nil, "not held" end
  if (fields.method == DB) == (fields.char ~= nil) then return nil, "winner" end
  local boss = fields.boss or drop.boss or (drop.practice and not drop.raid and ns.Popup.TEST_BOSS) or nil
  if not boss then return nil, "no boss" end
  local to, why = ownerOf(drop, fields)
  if not to then return nil, why end
  Owed.PostWaiting()
  local op
  op, why = ns.Records.Award({ boss = boss, item = drop.item, char = fields.char, user = fields.user,
    method = fields.method, roll = fields.roll, note = fields.note, raid = drop.raid,
    noRaid = drop.raid == nil, practice = drop.practice })
  if not op then return nil, why end
  ns.Hub.SendOwn(op, why)
  owe(id, op.id, to)
  local link = linkOf(drop)
  return op, announce("award", { raid = ns.Popup.LineRaid(op.raid, op.practice), key = op.id,
    item = drop.item, link = link, boss = boss, method = op.method, roll = op.roll, winner = op.char,
    practice = op.practice }, "Award line for " .. link,
    link .. " is awarded to " .. (op.char or "disenchant/bank")
      .. ", but its {chat} line couldn't be posted.")
end

-- Handed over, or a trade that delivered it (#241): confirms an owed copy's award, Ran out and Can't
-- trade included, and the copy is delivered. fromTrade: a completed trade made it, with no click
-- behind it, so the lines waiting from a boss fight are not posted. Returns the confirm operation, or
-- nil and why: "unknown", "not owed", "voided" or Records.Confirm's reasons.
function Owed.Confirm(id, fromTrade)
  local drop, award = owedDrop(id)
  if not drop then return nil, award end
  if not award or award.voided then return nil, "voided" end
  if not fromTrade then Owed.PostWaiting() end
  return confirm(id, drop.key)
end
Owed.HandedOver = Owed.Confirm

-- Undo (Undo award once its time ran out or it can't be traded): voids an owed copy's award, posts
-- its undo line, and the copy is held again, with the loot master. An award already voided elsewhere
-- (another officer, the site) only frees the copy: no operation, no line. Returns the void operation
-- and how its line went, true and "already", or nil and why: "unknown", "not owed" or Records.Void's
-- reasons.
function Owed.Undo(id)
  local drop, award = owedDrop(id)
  if not drop then return nil, award end
  if award and award.voided then
    ns.Drops.Unaward(id, drop.key)
    return true, "already"
  end
  Owed.PostWaiting()
  local op, why = ns.Records.Void(drop.key)
  if not op then return nil, why end
  ns.Hub.SendOwn(op, why)
  ns.Drops.Unaward(id, drop.key)
  local link, winner = linkOf(drop), award and award.char
  return op, announce("undo", { raid = ns.Popup.LineRaid(op.raid, op.practice), id = op.id, key = drop.key,
    link = link, winner = winner, practice = op.practice }, "Undo line for " .. link,
    link .. (winner and (" is no longer awarded to " .. winner) or " is no longer going to disenchant/bank")
      .. ", but its {chat} line couldn't be posted.")
end

-- Give to someone else: the owed copy's award is replaced by a new one (fields as Award's), with one
-- correction line, and the copy is owed to the new winner (confirmed at once when that is the loot
-- master). Returns the replace operation and how its line went, or nil and why: "unknown", "not
-- owed", "voided", "winner", "no pick" or Records.Replace's reasons.
function Owed.GiveElse(id, fields)
  local drop, award = owedDrop(id)
  if not drop then return nil, award end
  if not award or award.voided then return nil, "voided" end
  if (fields.method == DB) == (fields.char ~= nil) then return nil, "winner" end
  local to, why = ownerOf(drop, fields)
  if not to then return nil, why end
  Owed.PostWaiting()
  local op
  op, why = ns.Records.Replace(drop.key, { boss = award.boss, item = award.item, char = fields.char,
    user = fields.user, method = fields.method, roll = fields.roll, note = fields.note })
  if not op then return nil, why end
  ns.Hub.SendOwn(op, why)
  ns.Drops.Unaward(id, drop.key)
  local new = op.award
  owe(id, new.id, to)
  local link = linkOf(drop)
  return op, announce("correction", { raid = ns.Popup.LineRaid(op.raid, op.practice), id = op.id,
    key = drop.key, newKey = new.id, item = award.item, link = link, boss = award.boss, method = new.method,
    roll = new.roll, winner = new.char, oldWinner = award.char, practice = op.practice },
    "Correction line for " .. link, link .. " is now awarded to " .. (new.char or "disenchant/bank")
      .. ", but its {chat} line couldn't be posted.")
end

-- What's owed, most urgent first (design B's To trade): each owed copy as { id (the drop's), key,
-- char (who it is owed to), item, link, raid, boss, award (its award record), state ("tradeable",
-- "expired", "missing" or "untradeable", from Drops.TimeLeft), left (seconds, while tradeable),
-- unresolved (true for a Which copy? copy: it sits by its time), reminded }. Ran out first, then by
-- time left, least first, then Unknown, then Can't trade; ties in the order recorded.
function Owed.List()
  local list = {}
  for _, drop in ipairs(ns.Drops.List()) do
    if drop.key and (drop.state == "owed" or drop.state == "unresolved") then
      local state, left = ns.Drops.TimeLeft(drop.id)
      list[#list + 1] = { id = drop.id, key = drop.key, char = drop.char, item = drop.item,
        link = linkOf(drop), raid = drop.raid, boss = drop.boss, award = ns.Records.Get(drop.key),
        state = state, left = left, unresolved = drop.state == "unresolved" or nil,
        reminded = drop.reminded or {}, n = drop.n }
    end
  end
  table.sort(list, function(a, b)
    if RANK[a.state] ~= RANK[b.state] then return RANK[a.state] < RANK[b.state] end
    if a.left and b.left and a.left ~= b.left then return a.left < b.left end
    return a.n < b.n
  end)
  for _, entry in ipairs(list) do entry.n = nil end
  return list
end

-- Reminders -----------------------------------------------------------------------------------------

-- Whether a reminder point is due, never in a boss fight. A point is due for an owed copy the first
-- time its time left is at or below it (one passed while logged out, once after login); each due
-- point is then marked done for the copy. Ran out, Unknown and Can't trade copies have none. Returns
-- the reminder's list, or nil: every owed copy with at most the largest point left, most urgent first.
function Owed.Reminder()
  if locked() then return nil end
  local due = false
  local list = Owed.List()
  for _, entry in ipairs(list) do
    if entry.state == "tradeable" then
      for _, point in ipairs(Owed.POINTS) do
        if entry.left <= point and not entry.reminded[point] then
          ns.Drops.Remind(entry.id, point)
          due = true
        end
      end
    end
  end
  if not due then return nil end
  local reminder = {}
  for _, entry in ipairs(list) do
    if entry.state == "tradeable" and entry.left <= Owed.POINTS[1] then reminder[#reminder + 1] = entry end
  end
  return reminder
end

-- A time left as design B writes it: "6 min", "1 h 05 min".
function Owed.TimeWords(left)
  local minutes = math.floor(left / 60)
  if minutes < 1 then return "under 1 min" end
  if minutes < 60 then return minutes .. " min" end
  return string.format("%d h %02d min", math.floor(minutes / 60), minutes % 60)
end

-- The reminder notice (#247, design B's reminder): "Trades running out", every copy due as a row (item,
-- winner, the time left in red under 10 minutes and amber over), and design B's last line. Later closes
-- it; Open To trade opens the window on To trade, whether or not the window was open.
Owed.REMINDER_TITLE = "Trades running out"
Owed.REMINDER_LEAD = "These items must be traded soon, or their winners can't receive them."
Owed.REMINDER_SMALL = "Open a trade with each winner: the add-on puts their items in. This comes at 30 and 10"
  .. " minutes left, never during a boss fight."
-- A row's height, and its columns' widths (the time's is kept clear of the winner).
local ROW, ITEM, TIME, TO, ICON = 28, 150, 76, 22, 16

-- The reminder's rows as data: { item (its name in its quality colour), winner, colour (the winner's
-- class colour), left (the words), tone ("stop" under 10 minutes, else "warn") }.
function Owed.ReminderRows(list)
  local plain, rows = ns.Sync.Plain, {}
  for _, entry in ipairs(list) do
    local name = plain(entry.link and entry.link:match("%[(.-)%]") or ("Item " .. entry.item))
    local quality = entry.link and entry.link:match("^|c(%x%x%x%x%x%x%x%x)")
    local icon = select(10, ns.GetItemInfo(entry.item))
    rows[#rows + 1] = { item = (icon and ("|T" .. icon .. ":" .. ICON .. "|t ") or "")
      .. (quality and ("|c" .. quality .. name .. "|r") or name), plainItem = name,
      winner = plain(entry.char or ""), colour = ns.Window.ClassColour(entry.char or ""),
      left = Owed.TimeWords(entry.left), tone = entry.left < Owed.POINTS[2] and "stop" or "warn" }
  end
  return rows
end

-- The notice's body: a frame with a row for each copy, its own height.
local function reminderBody(rows)
  return function(notice, width)
    local Kit = ns.Kit
    local body = CreateFrame("Frame", nil, notice)
    body:SetSize(width, ROW * #rows)
    body.box = Kit.BorderedBox(body, Kit.radius.control, "line", "ink-900")
    body.rows = {}
    -- The winner takes what the item and the time leave.
    local winnerWidth = width - ITEM - TO - TIME - 12
    for i, row in ipairs(rows) do
      local line = CreateFrame("Frame", nil, body)
      line:SetSize(width, ROW)
      line:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(i - 1) * ROW)
      line.rule = Kit.Line(line, "line-faint", width, 1)
      line.rule:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, 0)
      line.item = Kit.Text(line, "body")
      line.item:SetPoint("LEFT", line, "LEFT", 10, 0)
      Kit.SetCutText(line.item, row.item, ITEM - 10)
      line.to = Kit.Text(line, "help")
      line.to:SetPoint("LEFT", line, "LEFT", ITEM + 14, 0)
      Kit.SetText(line.to, "to")
      line.winner = Kit.Text(line, "strong")
      line.winner:SetPoint("LEFT", line, "LEFT", ITEM + TO + 8, 0)
      Kit.SetCutText(line.winner, row.winner, winnerWidth)
      local r, g, b = tonumber(row.colour:sub(5, 6), 16), tonumber(row.colour:sub(7, 8), 16),
        tonumber(row.colour:sub(9, 10), 16)
      line.winner:SetTextColor(r / 255, g / 255, b / 255)
      line.time = Kit.Text(line, "strong", row.tone)
      line.time:SetJustifyH("RIGHT")
      line.time:SetPoint("RIGHT", line, "RIGHT", -10, 0)
      Kit.SetText(line.time, row.left)
      body.rows[i] = line
    end
    return body
  end
end

function Owed.RaiseReminder(list)
  local rows = Owed.ReminderRows(list)
  ns.Notice.Raise("reminder", { title = Owed.REMINDER_TITLE, text = Owed.REMINDER_LEAD, rows = rows,
    body = reminderBody(rows), small = Owed.REMINDER_SMALL,
    actions = { { words = "Later" }, { words = "Open To trade", primary = true, onClick = function()
      ns.Window.Open("loot")
      ns.Loot.SelectTab("trade")
    end } } })
end

local listeners = {}

-- fn(list) is called with Reminder's list each time one is due; the notice is the first listener.
function Owed.OnReminder(fn) listeners[#listeners + 1] = fn end
Owed.OnReminder(Owed.RaiseReminder)

local function check()
  local list = Owed.Reminder()
  if not list then return end
  ns.Log("Reminder: " .. #list .. " owed item" .. (#list == 1 and "" or "s") .. " to trade soon.")
  for _, fn in ipairs(listeners) do fn(list) end
end

local function tick()
  check()
  C_Timer.After(Owed.checkEvery, tick)
end

-- The first PLAYER_ENTERING_WORLD of a session is the login or the /reload: a point passed while
-- logged out is due now, then the checks run on.
local started = false
ns.On("PLAYER_ENTERING_WORLD", function()
  if started then return end
  started = true
  tick()
end)

ns.On("ENCOUNTER_START", function() fighting = true end)
-- A point reached in the fight is due once it ends.
ns.On("ENCOUNTER_END", function()
  fighting = false
  check()
end)
