-- StartQuestion: the raid question at the start of a run (ADDON-SPEC.md 2.1; design B's start-question
-- and start-not-guild, design/213-loot; #53, #248). When the player enters a raid instance in a raid
-- group, or a dungeon (any other instance type but "none", with an instance number) in any group when
-- a loaded raid is a candidate for it, the chooser (Hub.Chooser) is asked after 5 seconds, so the other
-- add-ons' P messages have arrived: "Is this a guild run?", in the wider notice, the loaded raids as
-- radio rows with the suggestion pre-selected and "Not a guild run" last, and, for the loot master,
-- the council picker under them (Start saves it through Council.Set). A raid already selected is asked
-- about again only in a different instance (ask-again). The answer goes through Sync.Choose and
-- Selection, which shares it with the group (an S message); the old window is never called. Its
-- decisions are functions that return data and draw nothing, for any screen to call: Q.Due(id) (the
-- kind due, "entry" or "again", and why; nil when none), Q.Question(kind, id, name, raid) (that
-- kind's view and the raid to pre-select; "gone" needs no instance), Q.Choices(view, pick) (the rows
-- to pick from, "Not a guild run" last, each with `picked`), Q.Buttons(view, pick) (each button with
-- `enabled`, and `reason` when it isn't: Start waits for a pick), Q.CouncilView(ticks) (the picker's
-- members and how many are chosen), Q.Picked() and Q.Showing() (the question on screen: its pick, its
-- kind). The council can be changed later from Loot (Q.ChangeCouncil: design B's council-change).
-- Saved beside the selection: questionKept, the instance where the officer answered Keep to ask-again.
local _, ns = ...

local Q = {}
ns.StartQuestion = Q

local WAIT = 5              -- seconds after entering, for the P messages
local AHEAD = 12 * 60 * 60  -- a candidate starts within 12 hours (spec 7.5)
local WHITE = "|cffffffff%s|r"
local OFF_FACTS = "The add-on stays off until you leave the group"
local OFF_NAME = "Not a guild run"
local PICK_LEAD = "Which raid is this?"

local Kit, KitControls = ns.Kit, ns.KitControls
local plain, raidName = ns.Sync.Plain, ns.Sync.RaidName
local holder                -- the named frame the question sits in, so Esc closes it
local shown                 -- the question on screen: { kind, held (the selection it was asked on), ... }
local asker                 -- who was asked on the last entry, by the chooser rule
local token = 0             -- the latest wait, so an older one does nothing

local function me() return ns.Rules.Bare(ns.PlayerName()) end

-- The instance that can ask, as its number, name and whether it is a raid instance: a raid, or a
-- dungeon (spec 2.1: any other type that is set and not "none", with an instance number). Else nil.
local function instance()
  local name, kind, _, _, _, _, _, id = GetInstanceInfo()
  if kind == "raid" then return id, name, true end
  if kind and kind ~= "" and kind ~= "none" and id and id ~= 0 then return id, name, false end
end

-- Whether the player is in the group that asks: a raid group in a raid instance, any group in a dungeon.
local function grouped(raid)
  if raid then return IsInRaid() end
  return IsInGroup()
end

-- Whether the player is in that group for the instance they are in (any group outside one).
local function inGroup()
  local id, _, raid = instance()
  if id then return grouped(raid) end
  return IsInGroup()
end

-- The raid instance where the officer kept the selected raid (ask-again's Keep), saved so a /reload
-- keeps it, and only while that selection holds: { instance, at } (the selection's at).
local function kept()
  local k = ns.db.questionKept
  return k and k.at == ns.Selection.Status().at and k.instance or nil
end

-- The raid question to ask on entering instance id, or nil (spec 2.1, Asked again): every entry
-- while no raid is chosen; with one chosen, only a different instance from its own.
local function due(id)
  local status = ns.Selection.Status()
  if status.activeBy == "none" then return "entry", "no raid is chosen" end
  if status.activeBy == "off" then return nil end
  local snapshot = ns.Raids.Get(status.activeRaid)
  if snapshot and snapshot.instance and snapshot.instance ~= id and kept() ~= id then
    return "again", "the instance differs from the selected raid's"
  end
end

function Q.Due(id) return due(id) end

-- The rows to pick from: the view's raids, then "No, not a guild run", each with `picked` (whether
-- it is the pick). Nil for a view without rows.
function Q.Choices(view, pick)
  if not view.rows then return nil end
  local choices = {}
  for _, raid in ipairs(view.rows) do choices[#choices + 1] = raid end
  choices[#choices + 1] = { choice = "off", name = OFF_NAME, facts = OFF_FACTS }
  for _, c in ipairs(choices) do c.picked = c.choice == pick end
  return choices
end

-- When the picked raid's reserves came, for the line under the raids (#291, design B's start-question
-- and start-question-pasted): nil with no list of raids or no raid picked (Not a guild run included).
-- `text` is "<raid>'s reserves were loaded at 18:12." (the helper's copy) or "... were pasted at ..."; with
-- the helper present `reload` is true (a Reload button), and with Reload.button off `text` asks to type
-- /reload instead of naming the time and there is no button.
function Q.Loaded(view, pick)
  if not view.rows or not pick or pick == "off" then return nil end
  for _, raid in ipairs((ns.Raids.Status())) do
    if raid.id == pick then
      local at = raid.loadedAt and ns.Sync.Clock(raid.loadedAt) or "?"
      local helper = ns.Inbox.HelperPresent()
      local text = ("%s's reserves were %s at %s."):format(plain(raid.name),
        raid.origin == "pasted" and "pasted" or "loaded", at)
      if helper and not ns.Reload.button then text = "Type /reload for the newest." end
      return { text = text, reload = helper and ns.Reload.button or false }
    end
  end
end

-- The view's buttons with whether each is enabled given the pick; Start (needsPick) waits for one.
function Q.Buttons(view, pick)
  local list = {}
  for i, b in ipairs(view.buttons) do
    local enabled = not b.needsPick or pick ~= nil
    list[i] = { label = b.label, onClick = b.onClick, enabled = enabled, primary = b.primary,
      reason = not enabled and "Pick a raid, or Not a guild run, first" or nil }
  end
  return list
end

-- For the screen: the pick and the kind of the question on screen, or nil with none.
function Q.Picked() return shown and shown.pick or nil end
function Q.Showing() return shown and shown.kind or nil end

-- The loaded raids for instance id: the candidates (spec 2.1) and how many are under way.
local function candidates(raids, id)
  local now, set, underWay = time(), {}, 0
  for _, raid in ipairs(raids) do
    local ends = raid.startsAt + raid.durationMin * 60
    if id and raid.instance == id and raid.startsAt <= now + AHEAD and now < ends then
      set[raid.id] = true
      if raid.startsAt <= now then underWay = underWay + 1 end
    end
  end
  return set, underWay
end

local function hide()
  local old = shown
  shown = nil
  if old and old.notice then
    old.closing = true
    old.notice:Hide()
  end
  if holder then holder:Hide() end
end

local function refresh()
  if ns.Window then ns.Window.Refresh() end
end

local draw

-- The loot council picker -----------------------------------------------------------------------

local COLUMNS, CELL, PAD, SEE_ROWS = 3, 24, 8, 7
local YOU_TIP = "The loot master is always on the council."
local NO_ADDON_TIP = "Doesn't have the add-on, so can't vote."

local function tickSet(names)
  local ticks = {}
  for _, name in ipairs(names) do ticks[name] = true end
  return ticks
end

-- The picker as data: the group's members, the player first (ticked and fixed), each { name, colour (the
-- class colour's code), you, noAddon (the add-on not heard from them: they can be ticked but can't
-- vote), ticked }, and how many are chosen. ticks is a set of names.
function Q.CouncilView(ticks)
  local heard = {}
  for _, entry in ipairs(ns.Presence.Group()) do heard[entry.name] = true end
  local members, chosen = {}, 0
  for _, name in ipairs(ns.Council.Group()) do
    local you = ns.IsPlayer(name)
    local on = you or ticks[name] == true
    members[#members + 1] = { name = name, you = you or nil, noAddon = (not you and not heard[name]) or nil,
      ticked = on, colour = ns.Window.ClassColour(name) }
    if on then chosen = chosen + 1 end
  end
  return { members = members, chosen = chosen }
end

-- The picker: the group in three columns of checkboxes in their class colours, in the toolkit's
-- scrolling list (seven rows show; more scroll). ticks (a set) is changed as boxes are ticked, and
-- onChange(chosen) runs after each. Returns the list, with .cells ({ name, check, tag }).
local function newPicker(parent, width, ticks, onChange)
  local view = Q.CouncilView(ticks)
  local rows = math.ceil(#view.members / COLUMNS)
  local pick = Kit.ScrollList(parent, width, math.min(rows, SEE_ROWS) * CELL + 2 * PAD)
  local inner = pick.content:GetWidth()
  pick.content:SetHeight(rows * CELL + 2 * PAD)
  local column = (inner - 2 * PAD) / COLUMNS
  pick.column, pick.cells = column, {}
  for i, member in ipairs(view.members) do
    local x, y = PAD + ((i - 1) % COLUMNS) * column, PAD + math.floor((i - 1) / COLUMNS) * CELL
    local check
    check = KitControls.Checkbox(pick.content, "", member.ticked, function(on)
      if member.you then return KitControls.SetChecked(check, true) end
      ticks[member.name] = on or nil
      onChange(Q.CouncilView(ticks).chosen)
    end)
    check:SetPoint("TOPLEFT", pick.content, "TOPLEFT", x, -(y + (CELL - Kit.size.checkbox) / 2))
    local r, g, b = member.colour:match("|cff(%x%x)(%x%x)(%x%x)")
    check.label:SetTextColor(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255)
    local cell = { name = member.name, check = check }
    local tip = member.you and YOU_TIP or member.noAddon and NO_ADDON_TIP
    if member.you or member.noAddon then
      cell.tag = Kit.Text(pick.content, "help")
      cell.tag:SetPoint("LEFT", check.label, "RIGHT", 8, 0)
      Kit.SetText(cell.tag, member.you and "You" or "No add-on")
    end
    -- The name is cut with an ellipsis to leave its tag room inside the column.
    Kit.AfterFonts(function()
      local tag = cell.tag and Kit.Width(cell.tag)
      if cell.tag and not tag then return false end
      local room = column - Kit.size.checkbox - Kit.space.controls - (tag and tag + 8 or 0) - 4
      Kit.SetCutText(check.label, member.name, room)
      Kit.AfterFonts(function()
        local name = Kit.Width(check.label)
        if not name then return false end
        check:SetWidth(Kit.size.checkbox + Kit.space.controls + name + (tag and tag + 8 or 0))
      end)
    end)
    -- Its tooltip: the whole name when it was cut, and why a box can't be changed or can't vote.
    check:HookScript("OnEnter", function(self)
      local lines = {}
      if self.label.cut then lines[#lines + 1] = self.label.whole end
      if tip then lines[#lines + 1] = tip end
      if #lines > 0 then Kit.ShowTooltip(self, lines) end
    end)
    check:HookScript("OnLeave", function() Kit.HideTooltip() end)
    if member.you then KitControls.SetDisabled(check, true) end
    pick.cells[i] = cell
  end
  return pick
end

-- The names ticked, the player first.
local function ticked(ticks)
  local names = {}
  for _, member in ipairs(Q.CouncilView(ticks).members) do
    if member.ticked then names[#names + 1] = member.name end
  end
  return names
end

-- The picker with its label and count above it, as one block width wide. Returns the block (with
-- .label, .count, .picker) and its height; count(chosen) gives the right-hand words.
local function newCouncilBlock(parent, width, ticks, label, count)
  local block = CreateFrame("Frame", nil, parent)
  block.label = Kit.Text(block, "fieldLabel")
  block.label:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
  Kit.SetText(block.label, label)
  block.count = Kit.Text(block, "help")
  block.count:SetPoint("TOPRIGHT", block, "TOPRIGHT", 0, 0)
  Kit.SetText(block.count, count(Q.CouncilView(ticks).chosen))
  block.picker = newPicker(block, width, ticks, function(chosen) Kit.SetText(block.count, count(chosen)) end)
  block.picker:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -20)
  local height = 20 + block.picker:GetHeight()
  block:SetSize(width, height)
  return block, height
end

-- The wider notice's holder: a named frame, so Esc closes what is in it.
local function newHolder(name, onHide)
  local frame = CreateFrame("Frame", name, UIParent)
  frame:SetAllPoints(UIParent)
  frame:SetFrameStrata("DIALOG")
  frame:Hide()
  frame:SetScript("OnHide", onHide)
  table.insert(UISpecialFrames, name)
  return frame
end

-- Made at load, so Esc is listed with the add-on's other layers.
ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  holder = newHolder("BureaucracyForeverQuestion", function()
    if shown and not shown.closing then hide() end
  end)
  Q.frame = holder
end)

-- The start question's notice ---------------------------------------------------------------------

local OFF_NOTE = "Nothing is recorded or sent to the site for this group. No council is needed."
local PICK_HELP = "Anyone in the raid can sit on the council. You're always on it. People without the "
  .. "add-on can't vote. Change it any time under Loot."
local COUNCIL_COUNT = "%d chosen · last raid's council is ticked"

-- Whether the picker shows: the player is the loot master (else the council is chosen later from Loot),
-- a list of raids shows, and not a guild run isn't picked.
local function councilShows()
  return shown.view.rows ~= nil and shown.pick ~= "off" and ns.IsPlayer(ns.Roles.LootMaster())
    and not ns.Practice()
end

-- The notice's body, width wide: the hint and note, the raids as option rows, then the council picker
-- or the line that none is needed. Its height is set once the fonts have loaded.
local function body(notice, width)
  local view, content = shown.view, CreateFrame("Frame", nil, notice)
  local stack = {} -- { piece, gap, tall() }
  local function add(piece, gap, tall, text) stack[#stack + 1] = { piece, gap, tall, text } end
  local function words(text)
    local line = Kit.Text(content, "help")
    line:SetWidth(width)
    Kit.SetText(line, text)
    return line
  end
  if view.hint then
    notice.hint = words(view.hint)
    add(notice.hint, 0, function() return notice.hint:GetStringHeight() end, true)
  end
  if view.note then
    notice.warn = Kit.NoteBar(content, "warn", width, view.note)
    add(notice.warn, #stack > 0 and 8 or 0, function() return notice.warn:GetHeight() end)
  end
  notice.optionRows = {}
  for i, c in ipairs(Q.Choices(view, shown.pick) or {}) do
    local row = Kit.OptionRow(content, width, c.name, c.facts, c.picked, function()
      shown.pick = c.choice
      draw()
    end)
    row.choice = c.choice
    if c.matches then
      row.matches = Kit.Pill(row, "ok", "Matches", true)
      row.matches:SetPoint("LEFT", row.text, "RIGHT", 8, 0)
    end
    notice.optionRows[i] = row
    add(row, #stack > 0 and (i == 1 and 12 or Kit.OPTION_GAP) or 0, function() return Kit.OPTION_HEIGHT end)
  end
  local loaded = Q.Loaded(view, shown.pick)
  if loaded then
    notice.loaded = words(loaded.text)
    add(notice.loaded, 12, function() return notice.loaded:GetStringHeight() end, true)
    if loaded.reload then
      notice.reload = KitControls.Button(content, "quiet", "Reload", { small = true, ground = "ink-850",
        onClick = function()
          local refused = ns.Reload.Click()
          shown.reloadWhy = refused ~= ns.Reload.TYPE and refused or nil
          draw()
        end })
      add(notice.reload, 6, function() return notice.reload:GetHeight() end)
    end
    -- A refusal shows only while its reason still holds.
    if shown.reloadWhy and ns.Reload.Check() ~= shown.reloadWhy then shown.reloadWhy = nil end
    if loaded.reload and shown.reloadWhy then
      notice.reloadNote = words(ns.Reload.Note(shown.reloadWhy))
      notice.reloadNote:SetTextColor(Kit.Color("stop"))
      add(notice.reloadNote, 6, function() return notice.reloadNote:GetStringHeight() end, true)
    end
  end
  if shown.pick == "off" then
    notice.offNote = words(OFF_NOTE)
    add(notice.offNote, 12, function() return notice.offNote:GetStringHeight() end, true)
  elseif councilShows() then
    local block, height = newCouncilBlock(content, width, shown.ticks, "Loot council",
      function(chosen) return COUNCIL_COUNT:format(chosen) end)
    notice.council = block
    add(block, 16, function() return height end)
    notice.councilHelp = words(PICK_HELP)
    add(notice.councilHelp, 6, function() return notice.councilHelp:GetStringHeight() end, true)
  end
  Kit.AfterFonts(function()
    local y = 0
    for _, entry in ipairs(stack) do
      local piece, gap, tall, text = entry[1], entry[2], entry[3], entry[4]
      if text and not Kit.Width(piece) then return false end
      piece:ClearAllPoints()
      piece:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + gap))
      y = y + gap + math.ceil(tall())
    end
    content:SetSize(width, y)
  end)
  return content
end

-- Draws the question in shown: a fresh notice each time, as the pick or the council changes it.
draw = function()
  local old = shown.notice
  if old then
    shown.closing = true
    old:Hide()
    shown.closing = nil
  end
  -- Secondary buttons at the left, the primary at the right.
  local view, actions, main = shown.view, {}, {}
  for _, b in ipairs(Q.Buttons(view, shown.pick)) do
    local list = b.primary and main or actions
    list[#list + 1] = { words = b.label, primary = b.primary, keep = true, disabled = b.reason,
      onClick = b.onClick }
  end
  for _, action in ipairs(main) do actions[#actions + 1] = action end
  local notice = Kit.Notice({ title = view.title, text = view.lead, width = Kit.NOTICE_WIDE, body = body,
    actions = actions, onClose = function() hide() end }, holder)
  shown.notice = notice
  notice.lead = notice.text
  notice.buttons = notice.actions
  holder:Show()
end

local function ask(question, onYes)
  ns.Notice.Raise("start-switch", { title = question.title, text = question.text, actions = {
    { words = question.no },
    { words = question.yes, primary = true, onClick = function()
      question.apply()
      onYes()
    end } } })
end

-- Saves the council ticked in the picker, once the raid is chosen (the session runs on it).
local function saveCouncil(raidId, names)
  if not names or ns.Selection.Status().activeRaid ~= raidId then return end
  local ok, why = ns.Council.Set(names)
  if not ok then ns.Log("Start question: council not set: " .. tostring(why) .. ".") end
end

-- The answer from a row: a raid (confirmed: the question's own text said the awards stay), or "off".
-- Choosing a raid saves the picker's council (when it showed); the switch question comes first when
-- leaving the selected raid's awards needs confirming.
local function answer(confirmed)
  local choice, names = shown.pick, councilShows() and ticked(shown.ticks) or nil
  hide()
  if choice == "off" then
    ns.Sync.Choose("off")
    refresh()
  elseif confirmed then
    ns.Selection.ChooseRaid(choice, true)
    ns.Notice.CheckMasterLoot()
    saveCouncil(choice, names)
    refresh()
  else
    local question = ns.Sync.Choose(choice)
    local function done()
      saveCouncil(choice, names)
      refresh()
    end
    if question then ask(question, done) else done() end
  end
end

local function decideLater() hide() end

-- The loaded raids as rows, the candidates for instance id marked as matching: the raid's name, and
-- at the right its day and start with how many signed up (the roster; none counted when the site's
-- copy has none).
local function rows(raids, id)
  local set = candidates(raids, id)
  local list = {}
  for _, raid in ipairs(raids) do
    local roster = ns.Raids.Get(raid.id).roster
    list[#list + 1] = { choice = raid.id, name = plain(raid.name), matches = set[raid.id] or nil,
      facts = date("%a %H:%M", raid.startsAt)
        .. (roster and " · " .. #roster .. " signed up" or "") }
  end
  return list
end

local function count(n) return n == 2 and "Two" or tostring(n) end

-- What a list question says about instance id (name for people): its lead after where, its hint, and
-- the raid to pre-select (spec 2.1: the suggestion; none for an overlap, a tie or no match).
local function listing(raids, id, name)
  local suggested = ns.Selection.Suggest(id)
  local set, underWay = candidates(raids, id)
  if suggested then return PICK_LEAD, nil, suggested end
  if underWay > 1 then
    return count(underWay) .. " raid events for " .. plain(name) .. " are under way. Which one is this?"
  end
  if next(set) then return PICK_LEAD end
  return nil, "No raid event is set for " .. plain(name) .. " (instance " .. tostring(id) .. "). If this "
    .. "is a custom raid, an officer or Raid Lead can enter "
    .. tostring(id) .. " as its In-game instance number on the guild site."
end

-- "Your 12 Molten Core awards stay with that raid and are still sent to the site.", or nil with none.
local function staying(raidId)
  local n = #ns.Raids.Awards(raidId)
  if n == 0 then return nil end
  return string.format("Your %d %s %s with that raid and %s still sent to the site.", n,
    plain(ns.Raids.Get(raidId).name), n == 1 and "award stays" or "awards stay", n == 1 and "is" or "are")
end

-- The fallback note when master loot is off (ask-fallback).
local function fallback(raid)
  if ns.Sync.LootMaster() then return nil end
  local lead = ""
  if UnitIsGroupLeader("player") then
    lead = raid and " and you lead the raid" or " and you lead the group"
  end
  return "You're asked because master loot is off" .. lead
    .. ". Turn master loot on to hand out items with the pop-up."
end

-- ask-guild, ask-raid, ask-overlap, ask-nomatch and ask-fallback. A copy with no raid loaded is in
-- members' mode and never the chooser (#220), so there is always a raid to list.
local function entryView(id, name, raid)
  local raids = ns.Raids.Status()
  local where = "You've entered " .. WHITE:format(plain(name))
    .. (raid and " with a raid group." or " with your group.")
  local view = { title = "Is this a guild run?", note = fallback(raid),
    buttons = { { label = "Start", needsPick = true, primary = true, onClick = function() answer(false) end },
      { label = "Decide later", onClick = decideLater } } }
  local lead, hint, suggested = listing(raids, id, name)
  view.lead, view.hint, view.rows = lead and where .. " " .. lead or where, hint, rows(raids, id)
  return view, suggested
end

-- ask-again: a different raid instance from the selected raid's, with its suggestion to switch to.
-- Without one (an overlap, a tie or no match) the loaded raids are listed, nothing picked.
local function againView(id, name, raid)
  local current = ns.Selection.Status().activeRaid
  local keepName = plain(ns.Raids.Get(current).name)
  local keep = { label = "Keep " .. keepName, onClick = function()
    ns.db.questionKept = { instance = id, at = ns.Selection.Status().at }
    hide()
  end }
  local suggested = ns.Selection.Suggest(id)
  local where = "You've entered " .. WHITE:format(plain(name)) .. "."
  if suggested then
    return { title = "Bureaucracy Forever", note = fallback(raid),
      lead = where .. " Switch the raid to " .. WHITE:format(raidName(ns.Raids.Get(suggested))) .. "?",
      hint = staying(current),
      buttons = { { label = "Switch", primary = true, onClick = function()
        shown.pick = suggested
        answer(true)
      end }, keep, { label = "Not a guild run", onClick = function()
        shown.pick = "off"
        answer(true)
      end } } }
  end
  local raids = ns.Raids.Status()
  local lead, hint = listing(raids, id, name)
  local hints = {}
  for _, line in ipairs({ hint or false, staying(current) or false }) do
    if line then hints[#hints + 1] = line end
  end
  return { title = "Bureaucracy Forever", note = fallback(raid),
    lead = where .. " " .. (lead or "Which raid event is this?"),
    hint = #hints > 0 and table.concat(hints, " ") or nil, rows = rows(raids, id),
    buttons = { { label = "Start", needsPick = true, primary = true, onClick = function() answer(true) end },
      keep } }
end

-- ask-gone: lists only the raids still loaded, nothing picked.
local function goneView()
  local gone = ns.Selection.Gone()
  local lead = gone and WHITE:format(ns.Sync.GoneName(gone)) .. " has left the helper's list. " or ""
  return { title = "Is this a guild run?",
    lead = lead .. "If this is still a guild run, pick its raid event. If not, choose the last option.",
    rows = rows(ns.Raids.Status()),
    buttons = { { label = "Start", needsPick = true, primary = true, onClick = function() answer(false) end },
      { label = "Decide later", onClick = decideLater } } }
end

-- The view of a question kind ("entry", "again" or "gone") and the raid to pre-select.
function Q.Question(kind, id, name, raid)
  if kind == "entry" then return entryView(id, name, raid) end
  if kind == "again" then return againView(id, name, raid), nil end
  if kind == "gone" then return goneView(), nil end
end

local function show(kind, view, suggested, raid)
  local status = ns.Selection.Status()
  shown = { kind = kind, view = view, pick = suggested, raid = raid, ticks = tickSet(ns.Council.Remembered()),
    held = { activeBy = status.activeBy, activeRaid = status.activeRaid, at = status.at } }
  draw()
end

-- After the wait: asks if the player is still in instance id, in its group (a dungeon needs a
-- candidate too), and is the chooser.
local function check(id)
  local now, name, raid = instance()
  if now ~= id or not grouped(raid) then return end
  if not raid and not next((candidates(ns.Raids.Status(), id))) then return end
  asker = ns.Hub.Chooser()
  if asker ~= me() then return end
  local kind = due(id)
  if kind then
    local view, suggested = Q.Question(kind, id, name, raid)
    show(kind, view, suggested, raid)
  end
end

-- Waits 5 seconds (a timer: no click is behind it, and it sends nothing), then checks.
local function wait()
  local id, _, raid = instance()
  if not id or not grouped(raid) then return end
  token = token + 1
  local mine = token
  C_Timer.After(WAIT, function()
    if mine == token then
      check(id)
      ns.Notice.CheckMasterLoot()
    end
  end)
end

-- ask-gone: from Choose a raid now on the notice that the selected raid has left the helper's list.
-- Lists only the raids still loaded, nothing picked.
function Q.AskGone()
  show("gone", (Q.Question("gone")))
end

-- The selection changed (another officer's choice, leaving the group): a question asked about the
-- old one no longer applies and closes. Selection runs it after every change.
function Q.Recheck()
  if not shown then return end
  local held, status = shown.held, ns.Selection.Status()
  local outOfGroup = shown.kind ~= "gone" and not grouped(shown.raid)
  if outOfGroup or held.activeBy ~= status.activeBy or held.activeRaid ~= status.activeRaid
    or held.at ~= status.at then
    hide()
  end
end

ns.Selection.OnChange(Q.Recheck)

-- For the tests: the frame and what is on screen.
function Q.Shown() return shown end


-- Changing the council later (design B's council-change) -----------------------------------------

local CHANGE_LEAD = "Tick who sits on tonight's council. Items already with the council keep their votes; "
  .. "someone you take off stops counting from now."
local changing, changeHolder -- the open window: { notice, ticks, closing }

-- Why the council can't be saved now, or nil (Council.Set's own refusals, in words).
function Q.ChangeRefusal()
  if not ns.IsPlayer(ns.Roles.LootMaster()) then return "Only the loot master can change the council." end
  if ns.Practice() then return "Not in practice mode: nothing is sent to the council." end
  if not ns.Session.Running() then return "Needs a guild run with reserves loaded." end
end

local function closeChange()
  local old = changing
  changing = nil
  if old then
    old.closing = true
    old.notice:Hide()
  end
  if changeHolder then changeHolder:Hide() end
end

-- Opens the "Loot council" window for the loot master: the group with the council held (else last
-- raid's) ticked. Save council sends it through Council.Set. Returns true, or nil and why.
function Q.ChangeCouncil()
  if not ns.IsPlayer(ns.Roles.LootMaster()) then
    return nil, "Only the loot master can change the council."
  end
  if changing then closeChange() end
  changeHolder = changeHolder or newHolder("BureaucracyForeverCouncil", function()
    if changing and not changing.closing then closeChange() end
  end)
  local held = ns.Council.Members()
  local ticks = tickSet(#held > 0 and held or ns.Council.Remembered())
  local raid = ns.Raids.Get(ns.Selection.Status().activeRaid)
  local label = (raid and plain(raid.name) or "The group") .. " · " .. GetNumGroupMembers() .. " in the "
    .. (IsInRaid() and "raid" or "group")
  local notice = Kit.Notice({ title = "Loot council", text = CHANGE_LEAD, width = Kit.NOTICE_WIDE,
    onClose = closeChange,
    body = function(frame, width)
      local block, height = newCouncilBlock(frame, width, ticks, label,
        function(chosen) return chosen .. " chosen" end)
      frame.council = block
      block:SetHeight(height)
      return block
    end,
    actions = { { words = "Cancel", keep = true, onClick = closeChange },
      { words = "Save council", primary = true, keep = true, disabled = Q.ChangeRefusal(),
        onClick = function()
          local ok, reason = ns.Council.Set(ticked(ticks))
          if not ok then ns.Log("Start question: council not set: " .. tostring(reason) .. ".") end
          closeChange()
          refresh()
        end } } }, changeHolder)
  changing = { notice = notice, ticks = ticks }
  Q.changeFrame = changeHolder
  changeHolder:Show()
  return true
end

-- For the tests: the open council window.
function Q.Changing() return changing and changing.notice or nil end

-- Whether the player was in the asking group at the last look.
local wasGrouped = false

-- Entering the world: a loading screen, such as into or out of an instance. Never after /reload.
-- Entering another instance forgets a Keep given in the one before.
ns.On("PLAYER_ENTERING_WORLD", function(_, isReloadingUi)
  wasGrouped = inGroup()
  if isReloadingUi then return end
  local id = instance()
  if id and id ~= kept() then ns.db.questionKept = nil end
  wait()
end)

-- Joining a raid group (or the party becoming one) in a raid instance, or any group in a dungeon, asks
-- after the wait; a party becoming a raid group inside a dungeon does not. So
-- does the chooser who takes over when the one asked leaves the group or goes offline (the roster
-- has no one offline). Leaving the group closes the question.
local function update()
  local now = inGroup()
  if not now then
    if shown and shown.kind ~= "gone" then hide() end
    asker = nil
  elseif not wasGrouped then
    wait()
  elseif asker and asker ~= me() then
    local left = true
    for _, name in ipairs(ns.Hub.Roster()) do
      if name == asker then left = false end
    end
    if left then
      asker = nil
      wait()
    end
  end
  wasGrouped = now
end

ns.On("GROUP_ROSTER_UPDATE", update)
-- A member going offline or coming back may not change the roster event.
ns.On("PARTY_MEMBER_DISABLE", update)
ns.On("PARTY_MEMBER_ENABLE", update)
