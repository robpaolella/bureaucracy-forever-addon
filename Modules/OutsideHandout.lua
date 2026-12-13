-- OutsideHandout: the question after a hand-out made from the game's own loot menu (#21; design/9-loot-ui,
-- the outside-handout state). Tracking reports such a hand-out ("outside", at or above the loot
-- threshold); the officer is asked how it was won, pre-filled from the reserves, and the answer is
-- recorded as an award (confirmed: the game already handed it out), sent to the other officers
-- (Hub.SendOwn) and posted in raid or party chat. Nothing is recorded until the officer answers.
-- Later puts it off: it joins the list of unanswered hand-outs (Unanswered).
-- A hand-out with a raid is saved in BureaucracyForeverDB.outside[raidId] from the moment it is
-- reported until it is recorded (#137), so /reload and logging out lose none; it is never sent or
-- exported. After a reload it is not asked again by itself: it is in Unanswered. One made with no raid
-- selected is kept in memory only, and only once put off with Later.
-- A raid's saved hand-outs go when the raid is no longer loaded (Raids.DropHandouts, #143).
-- In the open world (instance type "none") a menu hand-out is skipped and logged (#167); it is checked when
-- the hand-out happens, so one made in an instance and still waiting is asked after leaving.
-- Only the loot master's hand-out is asked: under any other loot method, or with another loot master,
-- a cleared slot is the player picking the item up, which is skipped and logged (#173), checked at the
-- same moment.
-- Several hand-outs are asked one at a time, in order; in a boss fight the question waits until the
-- fight ends, as notices do. On a run that is not a guild run nothing is asked or kept.
-- Practice mode (#135): a Test drop's made-up menu hand-out is asked too ({ practice = true, kind, user,
-- boss = the Test drop's }): "[Practice] " leads the question, it has no raid, is kept in memory only,
-- is not stopped by "not a guild run", and goes when Practice mode goes off (DropPractice).
-- It is drawn as design B's handout-question (design/213-loot): the wider notice (Kit.Notice, 640) with
-- the five choices under HOW (the segmented control), the reserves' line, BOSS (a picker and its menu)
-- and ROLL (a field, live only for an open roll), the chat line's note, Later and Record and announce.
-- What the question shows is data, for any screen to draw: OutsideHandout.Question() returns nil when none
-- is on screen (none asked, or held through a boss fight), else { title, lead (the text, "[Practice] "
-- first for a practice one), choices ({ method, label, marked } in order), reserve (the line under them:
-- the winner's reserve of the item, or none), roll (its text), rollLive (true for an open roll),
-- rollHint (under the roll box when it isn't live), askBoss (the boss must be picked), boss ({ id,
-- name, label (the name, or "Choose") }, nil with no raid and no boss), menu (the boss list, { title,
-- menu = { { id, name, selected, killed, words, sub } } }, with a raid), hint (naming party or raid
-- chat), record ({ label, enabled, reason when not enabled: no roll for an open roll, or no boss }),
-- later ({ label, enabled }) }. Nothing here calls the old window: the Awards list redraws through
-- Window.Refresh.
local _, ns = ...

local OutsideHandout = {}
ns.OutsideHandout = OutsideHandout

local Kit = ns.Kit
local HINT = "Recording it posts the award line in %s."
local CHOICES = {
  { method = "HR", label = "Hard reserve" },
  { method = "SR", label = "Soft reserve" },
  { method = "OPEN_ROLL", label = "Open roll" },
  { method = "LOOT_COUNCIL", label = "Loot council" },
  { method = "DISENCHANT_BANK", label = "Disenchant/bank" },
}
local RESERVED = { HR = "Hard reserve: %s reserved it.", SR = "Soft reserve: %s reserved it." }
local NO_RESERVE = "No reserve: %s didn't reserve it."
local ROLL_HINT = "For an open roll"
local TEST_DROP = "Test drop"

local bare = ns.Rules.Bare
local layer, notice -- the named frame the question sits in (so Esc closes it), and its notice
-- The question on screen: { handout, held (the winner's reserve kind), user, method, roll, boss, askBoss }.
local shown
local queue = {} -- hand-outs waiting to be asked, oldest first
local memory = {} -- this session's no-raid hand-outs put off with Later, oldest first
local fighting = false
local closing = false -- the add-on itself is hiding the question

-- The saved hand-outs of a raid (BureaucracyForeverDB.outside[raidId]), or nil.
local function savedOf(raidId)
  return type(ns.db.outside) == "table" and ns.db.outside[raidId] or nil
end

local function isSaved(h)
  for _, other in ipairs(savedOf(h.raid) or {}) do
    if other == h then return true end
  end
  return false
end

local function save(h)
  if not h.raid or isSaved(h) then return end
  if type(ns.db.outside) ~= "table" then ns.db.outside = {} end
  ns.db.outside[h.raid] = ns.db.outside[h.raid] or {}
  table.insert(ns.db.outside[h.raid], h)
end

-- Takes the hand-out out of the saved data and the session's list.
local function forget(h)
  local list = h.raid and savedOf(h.raid) or {}
  for i, other in ipairs(list) do
    if other == h then table.remove(list, i) break end
  end
  if h.raid and list[1] == nil and ns.db.outside then ns.db.outside[h.raid] = nil end
  for i, other in ipairs(memory) do
    if other == h then table.remove(memory, i) break end
  end
end

local function isActive(h)
  if shown and shown.handout == h then return true end
  for _, w in ipairs(queue) do
    if w == h then return true end
  end
  return false
end

-- Whether the run's "not a guild run" stops this hand-out: not a practice one.
local function quiet(h) return not h.practice and ns.Selection.IsQuiet() end

local function plain(text) return (tostring(text):gsub("|", "||")) end

-- The winner's reserve of the item in the hand-out's raid: its kind ("HR" or "SR") and user, or nil.
local function reserveOf(handout)
  if handout.practice then return handout.kind, handout.user end
  local snapshot = ns.Raids.Get(handout.raid)
  local holders = snapshot and (snapshot.reserves[handout.item] or snapshot.reserves[tostring(handout.item)])
  local found
  for _, h in ipairs(holders or {}) do
    if bare(h.char) == bare(handout.winner) and (not found or h.kind == "HR") then found = h end
  end
  if found then return found.kind, found.user end
end

-- The roll typed in the box, as a whole number from 1 to 100, or nil.
local function rollOf(text)
  text = strtrim(text or "")
  local roll = text:match("^%d+$") and tonumber(text)
  return roll and roll >= 1 and roll <= 100 and roll or nil
end

-- Why Record and announce can't be clicked, or nil when it can: a choice made, an open roll's roll
-- typed, a boss picked.
local function notReady()
  if shown.method == nil then return "Choose how it was won" end
  if shown.method == "OPEN_ROLL" and rollOf(shown.roll) == nil then return "Type the roll, 1 to 100" end
  if shown.askBoss and shown.boss == nil then return "Choose the boss" end
end

local function bossName(id)
  if id == ns.Popup.TEST_BOSS then return TEST_DROP end
  for _, row in ipairs((ns.Raids.Get(shown.handout.raid) or { bosses = {} }).bosses) do
    if row.id == id then return row.name end
  end
end

-- The question on screen as data (see the header), or nil with none.
function OutsideHandout.Question()
  if not shown then return nil end
  local h = shown.handout
  local choices = {}
  for i, c in ipairs(CHOICES) do
    choices[i] = { method = c.method, label = c.label, marked = shown.method == c.method }
  end
  local reason = notReady()
  local winner = plain(h.winner)
  local live = shown.method == "OPEN_ROLL"
  local question = {
    title = "How was it won?",
    lead = (h.practice and "[Practice] " or "") .. "You gave " .. h.link .. " to "
      .. ns.Window.ClassColour(h.winner) .. winner .. "|r from the game's loot menu.",
    choices = choices, reserve = (RESERVED[shown.held] or NO_RESERVE):format(winner),
    roll = shown.roll, rollLive = live, rollHint = not live and ROLL_HINT or nil, askBoss = shown.askBoss,
    hint = HINT:format(ns.Popup.ChatName()),
    record = { label = "Record and announce", enabled = reason == nil, reason = reason },
    later = { label = "Later", enabled = true },
  }
  if h.raid or shown.boss then
    local name = bossName(shown.boss)
    question.boss = { id = shown.boss, name = name, label = name or "Choose" }
  end
  local list = h.raid and ns.Popup.BossMenu(shown.boss, h.raid)
  if list then
    for _, item in ipairs(list.menu) do
      item.words = item.name
      item.sub = item.killed and ("killed " .. item.killed) or nil
    end
    question.menu = list
  end
  return question
end

-- The labels of the choices, and each one's method by its label.
local LABELS, METHOD = {}, {}
for i, c in ipairs(CHOICES) do LABELS[i], METHOD[c.label] = c.label, c.method end

local BOSS_WIDTH, ROLL_WIDTH, COLUMN_GAP, LABEL_ROOM, MENU_MOST = 180, 80, 16, 16, 300

-- The boss's menu, made again when the boss picked changes.
local function bossMenu(q)
  local boss = notice.boss
  if boss.menu then
    boss.menu:Hide()
    boss.menu = nil
  end
  if not q.menu then return end
  boss.menu = Kit.Menu(notice.body, q.menu.menu, function(item) OutsideHandout.PickBoss(item.id) end,
    220, MENU_MOST)
  boss.menuFor = q.boss and q.boss.id
end

local open

-- Draws the question in shown on its notice: the choice marked, the reserves' line, the boss, the roll
-- box live or not, the chat line's note and Record's state.
local function draw()
  local q = OutsideHandout.Question()
  for _, c in ipairs(q.choices) do
    if c.marked then ns.KitControls.SelectSegment(notice.choices, c.label) end
  end
  Kit.SetText(notice.reserve, q.reserve)
  local boss = notice.boss
  boss:SetShown(q.boss ~= nil)
  notice.bossLabel:SetShown(q.boss ~= nil)
  if q.boss then
    Kit.SetText(boss.text, q.boss.label)
    if not boss.menu or boss.menuFor ~= q.boss.id then bossMenu(q) end
  end
  local roll = notice.roll
  roll.live = q.rollLive
  roll:EnableMouse(q.rollLive)
  roll:SetAlpha(q.rollLive and 1 or ns.KitControls.DISABLED_ALPHA)
  if not q.rollLive then roll:ClearFocus() end
  roll.hint = q.rollHint
  roll:kitPaint()
  Kit.SetText(notice.small, q.hint)
  Kit.NoticeActionState(notice.record, not q.record.enabled and q.record.reason or nil)
end

-- HOW, the reserves' line, BOSS and ROLL: the notice's body, width wide.
local function body(frame, width)
  local content = CreateFrame("Frame", nil, frame)
  frame.body = content
  local function label(words, x, y)
    local text = Kit.Text(content, "fieldLabel")
    text:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    Kit.SetText(text, words)
    return text
  end
  frame.howLabel = label("How", 0, 0)
  frame.choices = ns.KitControls.Segmented(content, LABELS, nil, function(value)
    OutsideHandout.Choose(METHOD[value])
    if METHOD[value] == "OPEN_ROLL" then frame.roll:SetFocus() end
  end)
  frame.choices:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -LABEL_ROOM)
  local y = LABEL_ROOM + Kit.size.segment.height + 4
  frame.reserve = Kit.Text(content, "help")
  frame.reserve:SetWidth(width)
  frame.reserve:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
  y = y + 16 + 12
  frame.bossLabel = label("Boss", 0, y)
  frame.boss = Kit.Picker(content, BOSS_WIDTH, "")
  frame.boss:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + LABEL_ROOM))
  frame.rollLabel = label("Roll", BOSS_WIDTH + COLUMN_GAP, y)
  frame.roll = ns.KitControls.Field(content, ROLL_WIDTH, { placeholder = "1 to 100" })
  frame.roll:SetPoint("TOPLEFT", content, "TOPLEFT", BOSS_WIDTH + COLUMN_GAP, -(y + LABEL_ROOM))
  frame.roll:SetMaxLetters(3)
  local typed = frame.roll:GetScript("OnTextChanged")
  frame.roll:SetScript("OnTextChanged", function(self, byUser)
    typed(self, byUser)
    if not (byUser and shown and frame == notice) then return end
    shown.roll = self:GetText()
    draw()
  end)
  content:SetSize(width, y + LABEL_ROOM + Kit.size.field.height + 4 + 16)
  return content
end

local function getHolder()
  if layer then return layer end
  layer = CreateFrame("Frame", "BureaucracyForeverOutsideHandout", UIParent)
  layer:SetAllPoints(UIParent)
  layer:SetFrameStrata("DIALOG")
  OutsideHandout.frame = layer
  layer:Hide()
  -- Esc closes it, as Later does.
  layer:SetScript("OnHide", function()
    if notice then notice:Hide() end
    if shown and not closing then OutsideHandout.Later() end
  end)
  table.insert(UISpecialFrames, "BureaucracyForeverOutsideHandout")
  return layer
end

-- Makes the notice for the question in shown, and draws it.
open = function()
  local parent = getHolder()
  local function later() if shown and not closing then OutsideHandout.Later() end end
  notice = Kit.Notice({ title = "How was it won?", text = OutsideHandout.Question().lead,
    width = Kit.NOTICE_WIDE, body = body, small = HINT:format(ns.Popup.ChatName()), onClose = later,
    actions = {
      { words = "Later", keep = true, onClick = later },
      { words = "Record and announce", primary = true, keep = true,
        onClick = function() OutsideHandout.Record() end },
    } }, parent)
  notice.later, notice.record = notice.actions[1], notice.actions[2]
  notice.lead, notice.hint = notice.text, notice.small
  OutsideHandout.notice = notice
  -- The question's frame carries the open notice's parts.
  for _, key in ipairs({ "lead", "hint", "later", "record", "choices", "reserve", "boss", "roll" }) do
    parent[key] = notice[key]
  end
  notice.roll:SetText(shown.roll)
  parent:Show()
  draw()
end

local function hide()
  shown = nil
  closing = true
  if notice then
    if notice.boss.menu then notice.boss.menu:Hide() end
    notice:Hide()
  end
  if layer then layer:Hide() end
  closing = false
end

-- The boss the officer picked, kept on the hand-out when it differs from the loot window's.
local function keepPicked()
  local h = shown.handout
  h.picked = shown.boss ~= h.boss and shown.boss or nil
end

local showNext

-- Asks about the next waiting hand-out, unless one is on screen or a boss fight is on. On a run
-- that is not a guild run the waiting ones are dropped: nothing is asked or kept.
showNext = function()
  if shown or fighting then return end
  if ns.Selection.IsQuiet() then
    local kept = {}
    for _, w in ipairs(queue) do
      if w.practice then kept[#kept + 1] = w end
    end
    queue = kept
  end
  local h = table.remove(queue, 1)
  if not h then return end
  local held, user = reserveOf(h)
  shown = { handout = h, held = held, user = user, method = held or "OPEN_ROLL", roll = "",
    boss = h.picked or h.boss, askBoss = h.boss == nil and h.raid ~= nil }
  -- A roll-off read for this item: the winner's roll is filled in (#179).
  local read = ns.Rolls.RollOf(h.item, h.winner)
  if read then shown.roll = tostring(read) end
  open()
end

-- Opens the question for a hand-out ({ winner, link, item, quantity, at, raid (the raid awards went to
-- when it was handed out: its award goes there; nil for none, held as no raid), boss (the loot
-- window's boss row id, or nil to ask), picked (the boss the officer picked when asked before) }), or
-- queues it behind the one on screen; in a boss fight it waits until the fight ends.
-- One with a raid is saved first (once) and stays saved until recorded; one from the unanswered
-- list leaves it while it is asked. Used for each outside hand-out, and for answering one put off
-- with Later or left from an earlier session (#137).
function OutsideHandout.Ask(handout)
  if quiet(handout) or handout.practice and not ns.Practice() then return end
  save(handout)
  for i, h in ipairs(memory) do
    if h == handout then table.remove(memory, i) break end
  end
  queue[#queue + 1] = handout
  showNext()
  ns.Window.Refresh()
end

-- The hand-outs not being asked, oldest first: { winner, link, item, quantity, at, raid, boss, picked },
-- as Ask takes them. The saved ones (set aside with Later, or left from an earlier session) and this
-- session's no-raid ones set aside with Later. One whose question is open or waiting is left out.
-- Empty when the run is not a guild run (the saved ones stay saved), but for practice ones.
-- A new list each call; nothing in it is posted or sent.
function OutsideHandout.Unanswered()
  local isQuiet = ns.Selection.IsQuiet()
  local all = {}
  if not isQuiet then
    for _, list in pairs(type(ns.db.outside) == "table" and ns.db.outside or {}) do
      for _, h in ipairs(list) do all[#all + 1] = h end
    end
  end
  for _, h in ipairs(memory) do
    if h.practice or not isQuiet then all[#all + 1] = h end
  end
  local order = {}
  for i, h in ipairs(all) do order[h] = i end
  table.sort(all, function(x, y)
    if (x.at or 0) ~= (y.at or 0) then return (x.at or 0) < (y.at or 0) end
    return order[x] < order[y]
  end)
  local list = {}
  for _, h in ipairs(all) do
    if not isActive(h) then list[#list + 1] = h end
  end
  return list
end

-- For the tests: the question on screen and the hand-outs waiting.
function OutsideHandout.Shown() return shown end
function OutsideHandout.Waiting() return queue end

-- The officer's choice: "HR", "SR", "OPEN_ROLL", "DISENCHANT_BANK" or "LOOT_COUNCIL".
function OutsideHandout.Choose(method)
  if not shown then return end
  shown.method = method
  draw()
end

-- The officer picked a boss in the list (a boss row id of the selected raid).
function OutsideHandout.PickBoss(bossId)
  if not (shown and bossName(bossId)) then return end
  shown.boss = bossId
  draw()
end

-- Later: closes the question, puts the hand-out back in the unanswered list (a no-raid one in memory
-- only), and asks the next.
function OutsideHandout.Later()
  if not shown then return end
  local h = shown.handout
  keepPicked()
  hide()
  if not h.raid and not quiet(h) then memory[#memory + 1] = h end
  showNext()
  ns.Window.Refresh()
end

-- Record and announce (a click: it posts a chat line): records the award with the answer in the
-- hand-out's raid, confirmed, sends both operations to the other officers and posts the award line,
-- then asks the next. Returns the award operation, or nil and why: "not ready" (Record is disabled),
-- "fight" (chat is locked) or Records.Award's reasons ("not loaded": the hand-out's raid was taken
-- off the list), when the question stays open and the officer is told nothing was recorded.
function OutsideHandout.Record()
  if not (shown and not notReady()) then return nil, "not ready" end
  if ns.Popup.ChatLocked() then return nil, "fight" end
  if quiet(shown.handout) then
    hide()
    queue = {}
    return nil, "quiet"
  end
  local h, method, boss = shown.handout, shown.method, shown.boss
  local db = method == "DISENCHANT_BANK"
  local roll = method == "OPEN_ROLL" and rollOf(shown.roll) or nil
  local winner = not db and h.winner or nil
  local user = not db and shown.user or nil
  local op, why = ns.Records.Award({ raid = h.raid, noRaid = h.raid == nil, boss = boss, item = h.item,
    char = winner, user = user, method = method, roll = roll, practice = ns.Practice() })
  if not op then
    ns.Log("Award for " .. h.link .. " not recorded: " .. tostring(why))
    ns.Print("The award of " .. h.link .. " to " .. plain(h.winner) .. " couldn't be recorded. Type /bf log"
      .. " for why.")
    return nil, why
  end
  hide()
  forget(h)
  ns.Hub.SendOwn(op, why)
  ns.Hub.SendOwn(ns.Records.Confirm(op.id))
  local data = { raid = ns.Popup.LineRaid(op.raid, op.practice), key = op.id, item = h.item, link = h.link,
    boss = boss, method = method, roll = roll, winner = winner, practice = op.practice }
  ns.Popup.Post("award", data, why, "Award line for " .. h.link, "The award of " .. h.link .. " to "
    .. plain(h.winner) .. " is recorded, but its {chat} line couldn't be posted.")
  ns.Window.Refresh()
  showNext()
  return op, why
end

-- Practice mode went off: the open, waiting and kept practice questions go.
function OutsideHandout.DropPractice()
  local function other(h) return not h.practice end
  local function keep(list)
    local kept = {}
    for _, h in ipairs(list) do
      if other(h) then kept[#kept + 1] = h end
    end
    return kept
  end
  queue, memory = keep(queue), keep(memory)
  if shown and shown.handout.practice then hide() end
  showNext()
  ns.Window.Refresh()
end

ns.On("ADDON_LOADED", function(name)
  if name == ns.name then getHolder() end
end)

-- A hand-out from the game's menu: asked about, under the boss of the loot window it came from.
ns.Tracking.On("outside", function(info)
  local item = info.link and tonumber(info.link:match("item:(%d+)"))
  if not item then return end
  -- A Test drop's made-up menu hand-out: it carries the holder's made-up reserve itself, as the
  -- made-up reserves go when the Test drop closes.
  if ns.Practice() and ns.LootWindow.fake then
    local made = ns.Popup.MadeUp(item)
    for _, holder in ipairs(made.holders) do
      if ns.Rules.Bare(holder.char) == ns.Rules.Bare(info.winner) then
        OutsideHandout.Ask({ winner = info.winner, link = info.link, item = item, quantity = info.quantity,
          at = time(), boss = ns.Popup.TEST_BOSS, practice = true, kind = holder.kind, user = holder.user })
        return
      end
    end
  end
  -- Only the loot master's own hand-out from the menu is one: picking up an item yourself (group loot,
  -- a full bag, another loot master) is not.
  if not ns.Popup.IsLootMaster() then
    ns.Log("Skipped a loot pick-up of " .. info.link .. " by " .. tostring(info.winner)
      .. ": not handed out by you as loot master.")
    return
  end
  if ns.Selection.IsQuiet() then return end
  -- In the open world there is no guild run to record it in; checked now, not when the question shows.
  -- The raid question's test (StartQuestion): a raid, or another type that is set, not "none", with a number.
  local _, kind, _, _, _, _, _, id = GetInstanceInfo()
  if kind ~= "raid" and (kind == nil or kind == "" or kind == "none" or not id or id == 0) then
    ns.Log("Skipped a loot-menu hand-out of " .. info.link .. " to " .. tostring(info.winner)
      .. ": not in an instance.")
    return
  end
  local raidId = ns.Selection.Status().activeRaid
  OutsideHandout.Ask({ winner = info.winner, link = info.link, item = item, quantity = info.quantity,
    at = time(), raid = ns.Raids.Get(raidId) and raidId or nil, boss = ns.Popup.WindowBoss() })
end)

-- Chat is locked in a boss fight: the question on screen goes back to the front of the line, with
-- the boss picked so far, and is asked again when the fight ends.
ns.On("ENCOUNTER_START", function()
  fighting = true
  if shown then
    local h = shown.handout
    keepPicked()
    table.insert(queue, 1, h)
    hide()
  end
end)

-- The hint names the chat the line would go to now: it follows a change between party and raid.
ns.On("GROUP_ROSTER_UPDATE", function()
  if shown then draw() end
end)

ns.On("ENCOUNTER_END", function()
  fighting = false
  showNext()
end)
