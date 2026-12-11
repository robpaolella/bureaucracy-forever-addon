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
-- What the question shows is data, for any screen to draw: OutsideHandout.Question() returns nil when none
-- is on screen (none asked, or held through a boss fight), else { lead (the text, "[Practice] " first for a
-- practice one), choices ({ method, label (with the grey reserve note when the winner holds it), marked }
-- in order), rollBox (the roll box shows, beside Open roll), roll (its text), askBoss (the boss is asked),
-- boss ({ id, name, label (the name, or "Choose") } when asked, else nil), menu (the boss list,
-- { title, menu = { { id, name, selected, killed, text (the row's text) } } }, when asked),
-- hint (naming party or raid chat), record ({ label, enabled, reason when not enabled: no roll for an
-- open roll, or no boss }), later ({ label, enabled }) }.
local _, ns = ...

local OutsideHandout = {}
ns.OutsideHandout = OutsideHandout

local WIDTH = 460
local GREY = "|cff808080%s|r"
local HINT = "Recording it posts the award line in %s."
local CHOICES = {
  { method = "HR", label = "Hard reserve", held = "(they hard-reserved it)" },
  { method = "SR", label = "Soft reserve", held = "(they soft-reserved it)" },
  { method = "OPEN_ROLL", label = "Open roll, roll:" },
  { method = "DISENCHANT_BANK", label = "Disenchant/bank" },
  { method = "LOOT_COUNCIL", label = "Loot council" },
}

local bare = ns.Rules.Bare
local p, frame   -- UI's drawing parts, and the question's frame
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

local function setButton(b, label, enabled)
  b.label:SetText(label)
  b:SetWidth(math.max(90, b.label:GetStringWidth() + 24))
  if enabled then
    b:Enable()
    b.background:SetColorTexture(0.35, 0.08, 0.08, 1)
    b.label:SetTextColor(1, 0.82, 0)
  else
    b:Disable()
    b.background:SetColorTexture(0.15, 0.15, 0.15, 1)
    b.label:SetTextColor(0.5, 0.5, 0.5)
  end
end

local function place(piece, y, x)
  piece:ClearAllPoints()
  if x then piece:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
  else piece:SetPoint("TOP", frame, "TOP", 0, -y) end
  piece:Show()
end

local function bossName(id)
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
    local note = shown.held == c.method and c.held and (" " .. GREY:format(c.held)) or ""
    choices[i] = { method = c.method, label = c.label .. note, marked = shown.method == c.method }
  end
  local reason = notReady()
  local question = {
    lead = (h.practice and "[Practice] " or "") .. "You gave " .. h.link .. " to "
      .. p.WHITE:format(plain(h.winner)) .. " from the game's loot menu. How was it won?",
    choices = choices, rollBox = true, roll = shown.roll, askBoss = shown.askBoss,
    hint = HINT:format(ns.Popup.ChatName()),
    record = { label = "Record and announce", enabled = reason == nil, reason = reason },
    later = { label = "Later", enabled = true },
  }
  if shown.askBoss then
    local name = bossName(shown.boss)
    question.boss = { id = shown.boss, name = name, label = name or "Choose" }
    local list = ns.Popup.BossMenu(shown.boss, h.raid)
    for _, item in ipairs(list.menu) do
      item.text = (item.selected and "> " or "   ") .. item.name
        .. (item.killed and ("  · killed " .. item.killed) or "")
    end
    question.menu = list
  end
  return question
end

-- The boss list under the boss button: the pop-up's, with the picked boss marked.
local function drawMenu(list)
  local menu = frame.menu
  menu.title:SetText(list.title)
  local y = 26
  for i, item in ipairs(list.menu) do
    local entry = menu.entries[i]
    if not entry then
      entry = p.newButton(menu, "", 208, 18)
      entry.label:ClearAllPoints()
      entry.label:SetPoint("LEFT", entry, "LEFT", 4, 0)
      entry:SetScript("OnClick", function(self) OutsideHandout.PickBoss(self.bossId) end)
      menu.entries[i] = entry
    end
    entry.bossId = item.id
    entry.label:SetText(item.text)
    entry.background:SetColorTexture(0.08, 0.08, 0.08, 1)
    entry:ClearAllPoints()
    entry:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -y)
    entry:Show()
    y = y + 20
  end
  for i = #list.menu + 1, #menu.entries do menu.entries[i]:Hide() end
  menu:SetHeight(y + 6)
end

-- Draws the question in shown: the lead, the four choices (the roll box on Open roll), the boss when
-- it is asked, the hint and the two buttons, top to bottom.
local function draw()
  local q = OutsideHandout.Question()
  local y = 18
  frame.lead:SetText(q.lead)
  place(frame.lead, y)
  y = y + frame.lead:GetStringHeight() + 12
  for i, c in ipairs(q.choices) do
    local r = frame.rows[i]
    r.radio:SetText(p.RADIO[c.marked])
    r.label:SetText(c.label)
    place(r, y, 40)
    if q.rollBox and c.method == "OPEN_ROLL" then
      frame.roll:ClearAllPoints()
      frame.roll:SetPoint("LEFT", r, "LEFT", 28 + r.label:GetStringWidth() + 8, 0)
      frame.roll:Show()
    end
    y = y + 24
  end
  frame.bossLabel:Hide()
  frame.boss:Hide()
  frame.menu:Hide()
  if q.boss then
    y = y + 6
    place(frame.bossLabel, y + 4, 40)
    place(frame.boss, y, 84)
    frame.boss.label:SetText(q.boss.label .. " " .. ns.ARROW_DOWN)
    drawMenu(q.menu)
    y = y + 30
  end
  y = y + 6
  frame.hint:SetText(q.hint)
  place(frame.hint, y)
  y = y + frame.hint:GetStringHeight() + 12
  setButton(frame.record, q.record.label, q.record.enabled)
  setButton(frame.later, q.later.label, q.later.enabled)
  local left = (WIDTH - frame.record:GetWidth() - frame.later:GetWidth() - 10) / 2
  place(frame.record, y, left)
  place(frame.later, y, left + frame.record:GetWidth() + 10)
  frame:SetHeight(y + 24 + 20)
  frame:Show()
end

local function hide()
  shown = nil
  closing = true
  frame:Hide()
  closing = false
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
    boss = h.boss or h.picked, askBoss = h.boss == nil and h.raid ~= nil }
  -- A roll-off read for this item: the winner's roll is filled in (#179).
  local read = ns.Rolls.RollOf(h.item, h.winner)
  if read then shown.roll = tostring(read) end
  frame.roll:SetText(shown.roll)
  draw()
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
  ns.UI.RefreshAwards()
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
  frame.menu:Hide()
end

-- Later: closes the question, puts the hand-out back in the unanswered list (a no-raid one in memory
-- only), and asks the next.
function OutsideHandout.Later()
  if not shown then return end
  local h = shown.handout
  h.picked = shown.askBoss and shown.boss or nil
  hide()
  if not h.raid and not quiet(h) then memory[#memory + 1] = h end
  showNext()
  ns.UI.RefreshAwards()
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
  ns.UI.RefreshAwards()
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
  ns.UI.RefreshAwards()
end

local function build()
  p = ns.UI.parts
  frame = CreateFrame("Frame", "BureaucracyForeverOutsideHandout", UIParent)
  OutsideHandout.frame = frame
  frame:SetSize(WIDTH, 260)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.92)
  -- The notice window's thin grey edge (textures only: no backdrop API).
  for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
    { "TOPLEFT", "BOTTOMLEFT", 2 }, { "TOPRIGHT", "BOTTOMRIGHT", 2 } }) do
    local line = frame:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.6, 0.6, 0.6, 1)
    line:SetPoint(edge[1], frame, edge[1], 0, 0)
    line:SetPoint(edge[2], frame, edge[2], 0, 0)
    if edge[3] then line:SetWidth(edge[3]) else line:SetHeight(edge[4]) end
  end
  frame.lead = p.newText(frame, "GameFontHighlight")
  frame.lead:SetWidth(WIDTH - 40)
  frame.hint = p.newText(frame, "GameFontHighlightSmall")
  frame.hint:SetWidth(WIDTH - 40)
  frame.rows = {}
  for i, c in ipairs(CHOICES) do
    local r = CreateFrame("Button", nil, frame)
    r:SetSize(WIDTH - 80, 20)
    r.radio = p.newText(r, "GameFontHighlightSmall")
    r.radio:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.label = p.newText(r, "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", r, "LEFT", 22, 0)
    r.label:SetJustifyH("LEFT")
    r:SetScript("OnClick", function()
      OutsideHandout.Choose(c.method)
      if c.method == "OPEN_ROLL" then frame.roll:SetFocus() end
    end)
    frame.rows[i] = r
  end
  -- The open roll's roll: typing in it chooses Open roll.
  frame.roll = CreateFrame("EditBox", nil, frame)
  frame.roll:SetSize(50, 20)
  frame.roll:SetAutoFocus(false)
  frame.roll:SetMaxLetters(3)
  frame.roll:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
  frame.roll:SetTextInsets(4, 4, 0, 0)
  frame.roll:SetScript("OnEscapePressed", frame.roll.ClearFocus)
  frame.roll:SetScript("OnTextChanged", function(self, typed)
    if not (typed and shown) then return end
    shown.roll, shown.method = self:GetText(), "OPEN_ROLL"
    draw()
  end)
  frame.roll:SetTextColor(1, 1, 1)
  -- Above the choice rows (which would take its clicks), on a lighter ground with a thin grey edge, so
  -- it is seen and clicked on the dark window (#179).
  frame.roll:SetFrameLevel(frame.rows[1]:GetFrameLevel() + 2)
  local box = frame.roll:CreateTexture(nil, "BACKGROUND")
  box:SetAllPoints()
  box:SetColorTexture(0.25, 0.25, 0.25, 1)
  for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
    { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
    local line = frame.roll:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.7, 0.7, 0.7, 1)
    line:SetPoint(edge[1], frame.roll, edge[1], 0, 0)
    line:SetPoint(edge[2], frame.roll, edge[2], 0, 0)
    if edge[3] then line:SetWidth(edge[3]) else line:SetHeight(edge[4]) end
  end
  -- The boss, asked when the hand-out's boss isn't known: the pop-up's boss button and list.
  frame.bossLabel = p.newText(frame, "GameFontNormal")
  frame.bossLabel:SetText("Boss:")
  frame.boss = p.newButton(frame, "", 160, 22)
  frame.boss.background:SetColorTexture(0.08, 0.08, 0.08, 1)
  frame.menu = CreateFrame("Frame", nil, frame)
  frame.menu:SetFrameStrata("TOOLTIP")
  frame.menu:SetSize(220, 100)
  frame.menu:SetPoint("TOPLEFT", frame.boss, "BOTTOMLEFT", 0, -2)
  local menuBackground = frame.menu:CreateTexture(nil, "BACKGROUND")
  menuBackground:SetAllPoints()
  menuBackground:SetColorTexture(0.08, 0.08, 0.08, 1)
  frame.menu.title = p.newText(frame.menu, "GameFontNormal")
  frame.menu.title:SetPoint("TOPLEFT", frame.menu, "TOPLEFT", 8, -6)
  frame.menu.entries = {}
  frame.menu:Hide()
  frame.boss:SetScript("OnClick", function()
    if frame.menu:IsShown() then frame.menu:Hide() else frame.menu:Show() end
  end)
  frame.record = p.newButton(frame, "", 160)
  frame.record:SetScript("OnClick", function() OutsideHandout.Record() end)
  frame.later = p.newButton(frame, "", 90)
  frame.later:SetScript("OnClick", function() OutsideHandout.Later() end)
  -- Escape closes it, as Later does.
  frame:SetScript("OnHide", function()
    if shown and not closing then OutsideHandout.Later() end
  end)
  frame:Hide()
  table.insert(UISpecialFrames, "BureaucracyForeverOutsideHandout")
end

ns.On("ADDON_LOADED", function(name)
  if name == ns.name then build() end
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
    h.picked = shown.askBoss and shown.boss or nil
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
