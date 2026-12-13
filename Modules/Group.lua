-- Group: the window's Group section (#201, #340), as design D draws it (design/215-group, version A):
-- the shown raid's roster and stand-by, and the invites. A picker chooses which loaded raid's lists
-- show (it pre-picks one, and never changes the group's raid choice or sends anything), an "as of"
-- line says where the copy came from, and the rows follow the raid page's order: Tanks, Healers, DPS,
-- then stand-by in line. Each row has the character in its class colour, the invite engine's state
-- (Invites.State) with its dot, the add-on column from Presence and a button to invite that person.
-- The toolbar has Invite roster with its Skip people who declined box, and under it the engine's
-- notes (Invites.Notes) and the Boss fight note. The shown raid is passed to the invite engine
-- (Invites.SetRaid). Window builds it into its Group section (Group.Page, Group.Build) and redraws it
-- with the window (Group.Refresh), which the engine's changes also ask for (Invites.OnChange).
-- Assumed, not seen in the game: the page's scroll frame clips the lists; a menu opened from the page,
-- parented to the window, isn't clipped by it.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local Group = {}
ns.Group = Group

-- Design D's words.
Group.ROSTER_OF = "Roster of"
Group.CHOOSE = "Choose a raid"
Group.CHOOSE_TIE = "%s %s at %s, and %s. Choose whose lists to show."
Group.CHOOSE_UNDER = "%s %s under way, and %s. Choose whose lists to show."
Group.CHOOSE_NONE = "None of the loaded raids is on now or coming up. Choose whose lists to show."
Group.PICK_NOTE = { "Only changes the lists shown here.", "The group's raid stays as it is." }
Group.AS_OF_HELPER = "As of %s, from the helper. Type /reload for the latest."
Group.AS_OF_PASTED = "As of %s, pasted at %s. Paste it again from the site for the latest."
Group.NO_LISTS_PASTE = { "This copy of %s has no roster",
  "It was pasted before rosters were added. On the raid page, choose Copy reserves and paste it again"
  .. " in Settings." }
Group.NO_LISTS_HELPER = { "The helper's copy of %s has no roster",
  "Type /reload to load it again. If it still has none, update the desktop helper." }
Group.GO_SETTINGS = "Go to Settings"
Group.NOT_GROUPS = "Not the group's raid."
Group.NOT_GROUPS_TEXT = "These are %s's lists; the group's raid is %s. Invites go to the people shown."
Group.SHOW = "Show %s"
Group.NO_ROSTER, Group.NO_STANDBY = "No one is on the roster yet.", "No one is on stand-by."
Group.ROLES = { { "tank", "Tanks" }, { "healer", "Healers" }, { "dps", "DPS" } }
Group.ROLE_WORD = { tank = "Tank", healer = "Healer", dps = "DPS" }
Group.NOT_IN_GROUP = "You're not in a group"
Group.INVITE_ROSTER, Group.INVITE, Group.INVITE_AGAIN = "Invite roster", "Invite", "Invite again"
Group.SKIP = "Skip people who declined"
Group.DISMISS = "Dismiss"
Group.NO_RAID, Group.NO_LISTS = "Choose a raid first.", "This copy of the raid has no roster."
Group.FIGHT = { "Boss fight.",
  "The game hides answers to invites until it ends. People who join still show at once." }
Group.NOT_SEEN = { "Not seen", "They're offline, or don't have the add-on." }
-- Each state's tooltip (design D's row-tips): its word, and what it means.
Group.STATE_TIPS = {
  out = "Not in the group, and no invite waiting.",
  invited = "Waiting for an answer. The invite runs out after about a minute.",
  already = "Waiting for an answer. The invite runs out after about a minute.",
  declined = "They declined the invite.",
  noanswer = "The invite ran out with no answer.",
  notfound = "The game couldn't find them: they're offline, or the name has changed.",
  other = "They're in another group, and have to leave it first.",
  full = "No place left: the raid is full and invites are waiting.",
}
Group.DECLINED_TIP = "Invite again sends a new invite."
-- The state's word and dot colour.
local STATE_TONE = { out = "fg-3", invited = "teal", already = "teal", ["in"] = "ok", declined = "stop",
  noanswer = "warn", notfound = "stop", other = "warn", full = "stop", you = "fg-3" }
-- The states whose row has an Invite button.
local REINVITE = { out = true, declined = true, noanswer = true, notfound = true, other = true }
local WIDTH, HEIGHT, HEAD = Kit.size.window.width, Kit.size.window.height, Kit.size.header
local CONTENT = WIDTH - 2 - 2 * Kit.space.padSides
local LEFT, TOP, FOOT = Kit.space.padSides - 1, Kit.space.padTop - 1, 24
local NOTE_GAP = 14
local PICKER, MENU, PICKER_X, AS_OF_GAP = 220, 440, 75, 14
local ROW_HEIGHT, ROW_GAP, LIST_GAP, HEADING, HEADING_GAP, SECTION_GAP = 28, 10, 16, 16, 6, 16
local EMPTY_HEIGHT, EMPTY_LIST = 220, 40
local ROSTER_COLUMNS = { 450, 140, 142, 96 }
local STANDBY_COLUMNS = { 386, 64, 140, 142, 96 }
local COUNT_GAP = 14
local SKIP_GAP, REASON_HEIGHT = 16, 21

local plain, clock = ns.Sync.Plain, ns.Sync.Clock
local function colourCode(name) return "|cff" .. Kit.color[name].hex:sub(2) end
local function when(at) return date("%a %H:%M", at) end
local function bare(name) return ns.Rules.Bare(name) end

local view = {} -- the section's own state: pick (a raid id chosen in the picker, this session only)
local page      -- the drawn page: { list, body, ... }

-- Which raid ----------------------------------------------------------------------------------

-- Where the player is in a raid's lists: "roster", "standby" or nil.
function Group.Place(raidId)
  local snapshot = ns.Raids.Get(raidId)
  if not snapshot then return end
  for _, key in ipairs({ "roster", "standby" }) do
    for _, member in ipairs(snapshot[key] or {}) do
      if ns.IsPlayer(member.char) then return key end
    end
  end
end

local function underWay(raid, now)
  return raid.startsAt <= now and now < raid.startsAt + raid.durationMin * 60
end

-- The raid shown before anyone picks (Robert, 2026-12-11): the group's chosen raid if it is loaded;
-- else the loaded raid whose lists have the player; with several or none, the one under way, else the
-- one starting soonest. Two under way, or two starting together, pick none. Returns the raid's id and
-- why ("group", "you" or "time"), or nil and the raids tied (with onLists: the player is on all of
-- them) or "none" when no raid is on now or coming up.
function Group.Prepick(raids, groupRaid, now)
  if groupRaid then return groupRaid.id, "group" end
  local mine = {}
  for _, raid in ipairs(raids) do
    if Group.Place(raid.id) then mine[#mine + 1] = raid end
  end
  if #mine == 1 then return mine[1].id, "you" end
  local pool = #mine > 1 and mine or raids
  local under, ahead = {}, {}
  for _, raid in ipairs(pool) do
    if underWay(raid, now) then
      under[#under + 1] = raid
    elseif raid.startsAt > now then
      ahead[#ahead + 1] = raid
    end
  end
  local onLists = #mine > 1
  if #under == 1 then return under[1].id, "time" end
  if #under > 1 then return nil, under, onLists, true end
  if #ahead == 0 then return nil, "none" end
  local tied = {}
  for _, raid in ipairs(ahead) do
    if raid.startsAt == ahead[1].startsAt then tied[#tied + 1] = raid end
  end
  if #tied == 1 then return tied[1].id, "time" end
  return nil, tied, onLists
end

-- The sentence under "Choose a raid" for raids that tie.
local function tieSentence(tied, onLists, isUnder)
  local names = {}
  for i, raid in ipairs(tied) do names[i] = plain(raid.name) end
  local last = table.remove(names)
  local list = #names > 0 and table.concat(names, ", ") .. " and " .. last or last
  local both = #tied == 2
  local on = onLists and (both and "you're on both rosters" or "you're on all of their rosters")
    or (both and "you're on neither roster" or "you're on none of their rosters")
  if isUnder then
    return Group.CHOOSE_UNDER:format(list, both and "are both" or "are all", on)
  end
  return Group.CHOOSE_TIE:format(list, both and "both start" or "all start", clock(tied[1].startsAt), on)
end

-- What the section shows now, as data. Fields: raids (the loaded ones, soonest first), groupRaid
-- (the group's chosen raid if loaded), raid (the one shown, or nil), why ("picked", "group", "you" or
-- "time"), other (the raid shown isn't the group's, and the group has one), choose = { title,
-- sentence } when none is shown, snapshot, missing ("paste" or "helper" when the copy has no lists),
-- roster and standby (the lists), asOf.
function Group.View()
  local raids, status = ns.Raids.Status()
  local byId = {}
  for _, raid in ipairs(raids) do byId[raid.id] = raid end
  local out = { raids = raids }
  out.groupRaid = status.activeBy == "chosen" and byId[status.activeRaid] or nil
  local picked = view.pick and byId[view.pick]
  if picked then
    out.raid, out.why = picked, "picked"
  else
    local id, why, onLists, isUnder = Group.Prepick(raids, out.groupRaid, time())
    out.raid, out.why = byId[id], id and why or nil
    if not id then
      out.choose = { Group.CHOOSE, why == "none" and Group.CHOOSE_NONE or tieSentence(why, onLists, isUnder) }
    end
  end
  if not out.raid then return out end
  out.other = out.groupRaid ~= nil and out.groupRaid.id ~= out.raid.id
  local snapshot = ns.Raids.Get(out.raid.id)
  out.snapshot = snapshot
  if snapshot.roster == nil and snapshot.standby == nil then
    out.missing = out.raid.origin == "pasted" and "paste" or "helper"
    return out
  end
  out.asOf = out.raid.origin == "pasted"
    and Group.AS_OF_PASTED:format(clock(out.raid.generated), clock(out.raid.loadedAt))
    or Group.AS_OF_HELPER:format(clock(out.raid.generated))
  out.roster, out.standby = Group.Rows(snapshot.roster or {}), Group.Rows(snapshot.standby or {})
  return out
end

-- The raid shown, as its id (nil when none).
function Group.Shown()
  local shown = Group.View().raid
  return shown and shown.id
end

-- The picker's choice: show that raid's lists. Changes nothing else.
function Group.Pick(raidId)
  view.pick = raidId
  ns.Window.Refresh()
end

-- Rows ---------------------------------------------------------------------------------------------

-- Each person of a list as a row: name (bare), class, role, version (nil when not seen), outOfDate,
-- state (the engine's, a key of Invites.LABELS) and mark ("in" in the group, "you" the player). The
-- roster's order is kept within each role.
function Group.Rows(members)
  local rows = {}
  for _, member in ipairs(members) do
    local name = bare(member.char)
    local state = ns.Invites.State(name)
    rows[#rows + 1] = { name = name, class = member.class, role = member.role,
      version = ns.Presence.Version(name), outOfDate = ns.Presence.OutOfDate(name) == true,
      state = state, mark = (state == "in" or state == "you") and state or nil }
  end
  return rows
end

-- The roster's rows as { role, title, rows } per role with someone in it, in the raid page's order.
function Group.Roles(rows)
  local out = {}
  for _, role in ipairs(Group.ROLES) do
    local list = {}
    for _, row in ipairs(rows) do
      if row.role == role[1] then list[#list + 1] = row end
    end
    if #list > 0 then out[#out + 1] = { role = role[1], title = role[2], rows = list } end
  end
  return out
end

-- How many of a list are in the group; the player counts only while grouped.
function Group.InGroup(rows)
  local count = 0
  for _, row in ipairs(rows) do
    if row.mark == "in" or (row.mark == "you" and IsInGroup()) then count = count + 1 end
  end
  return count
end

-- The toolbar's counts: the group's size, and how many others on the lists have the add-on (and how many
-- of those are out of date, which only the loot master's copy knows).
function Group.Counts(state)
  local group
  if IsInRaid() then
    group = ("Raid group: %d of %d"):format(GetNumGroupMembers(), ns.Invites.RAID_SIZE)
  elseif IsInGroup() then
    group = ("Party: %d of %d"):format(GetNumGroupMembers(), ns.Invites.PARTY_SIZE)
  else
    group = Group.NOT_IN_GROUP
  end
  local total, have, old = 0, 0, 0
  for _, rows in ipairs({ state.roster or {}, state.standby or {} }) do
    for _, row in ipairs(rows) do
      -- The player's own copy isn't counted, as in the design.
      if row.mark ~= "you" then
        total = total + 1
        if row.version then have = have + 1 end
        if row.outOfDate then old = old + 1 end
      end
    end
  end
  return group, ("%d of %d have the add-on"):format(have, total), old
end

-- The raid picker's items, one per loaded raid: its name, and its start with "the group's raid" and
-- where the player is on it. Then the note that picking changes only what shows here.
function Group.Items(state)
  local items = {}
  for _, raid in ipairs(state.raids) do
    local parts = { when(raid.startsAt) }
    if state.groupRaid and state.groupRaid.id == raid.id then parts[#parts + 1] = "the group's raid" end
    local place = Group.Place(raid.id)
    if place then parts[#parts + 1] = place == "roster" and "you're on it" or "you're on stand-by" end
    items[#items + 1] = { words = plain(raid.name), sub = table.concat(parts, " · "), choice = raid.id,
      selected = state.raid ~= nil and state.raid.id == raid.id }
  end
  items[#items + 1] = Kit.SEPARATOR
  for _, line in ipairs(Group.PICK_NOTE) do items[#items + 1] = { words = line, disabled = true } end
  return items
end

-- The words in the picker's field: the shown raid and its start, or Choose a raid.
function Group.PickerWords(state)
  if not state.raid then return Group.CHOOSE end
  return plain(state.raid.name) .. "  " .. colourCode("fg-3") .. when(state.raid.startsAt) .. "|r"
end

-- Drawing ------------------------------------------------------------------------------------------

-- A menu of items under anchor, made again only when its items change; the window's child, so the
-- page doesn't clip it.
local menuHeld
local function openMenu(anchor, items, onPick)
  local sig = {}
  for _, item in ipairs(items) do
    sig[#sig + 1] = item == Kit.SEPARATOR and "-"
      or table.concat({ item.words, item.sub or "", tostring(item.selected), tostring(item.disabled),
        tostring(item.choice) }, "=")
  end
  sig = table.concat(sig, ";")
  if not menuHeld or menuHeld.sig ~= sig then
    if menuHeld then Kit.CloseMenu(menuHeld.menu) end
    local menu = Kit.Menu(ns.Window.frame, items, onPick, MENU)
    for _, row in ipairs(menu.rows) do
      Kit.SetCutText(row.text, row.item.words, MENU - 2 - 2 * 4 - 28 - (row.sub and 280 or 8))
    end
    menuHeld = { menu = menu, sig = sig }
    Group.menu = menu
  end
  Kit.OpenMenu(menuHeld.menu, anchor)
  return menuHeld.menu
end

-- Opens the raid picker's menu.
function Group.OpenPicker()
  local state = Group.View()
  return openMenu(page.picker, Group.Items(state), function(item) Group.Pick(item.choice) end)
end

-- Hovering a cell's frame shows its tooltip (lines), and keeps the row's own hover.
local function tipped(frame, row, lines)
  frame:EnableMouse(true)
  frame:SetScript("OnEnter", function()
    local enter = row:GetScript("OnEnter")
    if enter then enter(row) end
    if lines then Kit.ShowTooltip(frame, lines) end
  end)
  frame:SetScript("OnLeave", function()
    if lines then Kit.HideTooltip() end
    local leave = row:GetScript("OnLeave")
    if leave then leave(row) end
  end)
end

-- A cell for a state: its dot and word in the state's tone, with the state's tooltip.
local function stateCell(person)
  local state = person.state
  local tone = STATE_TONE[state]
  return function(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetSize(120, 16)
    frame.dot = Kit.Image(frame, "Circle.tga", Kit.size.pill.dot, Kit.size.pill.dot, tone, "ARTWORK")
    frame.dot:SetPoint("LEFT", frame, "LEFT", 0, 0)
    frame.text = Kit.Text(frame, "pill", tone)
    frame.text:SetPoint("LEFT", frame.dot, "RIGHT", 6, 0)
    Kit.SetText(frame.text, ns.Invites.LABELS[state])
    local tip = Group.STATE_TIPS[state]
    if tip then
      local lines = { ns.Invites.LABELS[state], tip }
      if state == "declined" then lines[3] = Group.DECLINED_TIP end
      tipped(frame, row, lines)
    end
    return frame
  end
end

local function nameCell(row)
  return { plain(row.name), step = "strong", colour = row.class and ns.KitData.CLASS[row.class] or nil }
end

-- The add-on column; the dash says why in a tooltip.
local function addonCell(person)
  if person.version then
    if person.outOfDate then return { plain(person.version) .. ", out of date", colour = "warn" } end
    return plain(person.version)
  end
  return function(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetSize(40, 16)
    frame.text = Kit.Text(frame, "body", "fg-3")
    frame.text:SetPoint("LEFT", frame, "LEFT", 0, 0)
    Kit.SetText(frame.text, "–")
    tipped(frame, row, { Group.NOT_SEEN[1], Group.NOT_SEEN[2] })
    return frame
  end
end

-- A row's own Invite (or Invite again), greyed with its reason in its tooltip when the engine says so.
local function buttonCell(person, why)
  if not REINVITE[person.state] then return "" end
  return function(row)
    local words = person.state == "out" and Group.INVITE or Group.INVITE_AGAIN
    local button = KitControls.Button(row, "secondary", words, { small = true, ground = "ink-900",
      onClick = function() ns.Invites.InviteOne(person.name) end })
    if why then KitControls.DisableButton(button, why, "tooltip") end
    button.person = person.name
    return button
  end
end

local function columns(labels, widths)
  local list = {}
  for i, label in ipairs(labels) do list[i] = { label, width = widths[i] } end
  return list
end

-- A list's table; rows is the people, standby adds the Role column; why is the engine's reason a row's
-- Invite is greyed (nil when it isn't).
local function listTable(parent, rows, standby, why)
  local cells = {}
  for i, row in ipairs(rows) do
    local state, addon, action = stateCell(row), addonCell(row), buttonCell(row, why)
    if standby then
      cells[i] = { nameCell(row), { Group.ROLE_WORD[row.role], colour = "fg-3" }, state, addon, action }
    else
      cells[i] = { nameCell(row), state, addon, action }
    end
  end
  local tbl
  if standby then
    tbl = Kit.Table(parent, CONTENT, columns({ "Character", "Role", "State", "Add-on", "" },
      STANDBY_COLUMNS), cells)
  else
    tbl = Kit.Table(parent, CONTENT, columns({ "Character", "State", "Add-on", "" }, ROSTER_COLUMNS), cells)
  end
  for i, row in ipairs(rows) do
    if row.mark == "you" then Kit.RowState(tbl.rows[i], "selected") end
  end
  return tbl
end

-- A list's heading: its title, and its count and how many are in the group after it.
local function heading(parent, title, rows)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(CONTENT, HEADING)
  frame.title = Kit.Text(frame, "strong")
  frame.title:SetPoint("LEFT", frame, "LEFT", 0, 0)
  Kit.SetText(frame.title, title)
  frame.count = Kit.Text(frame, "help")
  frame.count:SetPoint("LEFT", frame.title, "RIGHT", 8, 0)
  Kit.SetText(frame.count, #rows .. " · " .. Group.InGroup(rows) .. " in group")
  return frame
end

-- A bordered box with a line of words, for a list with no one in it.
local function emptyList(parent, words)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(CONTENT, EMPTY_LIST)
  frame.box = Kit.BorderedBox(frame, Kit.radius.control, "line", "ink-900")
  frame.text = Kit.Text(frame, "body")
  frame.text:SetPoint("LEFT", frame, "LEFT", 12, 0)
  Kit.SetText(frame.text, words)
  return frame
end

-- The dynamic part of the body, as a signature of what is drawn: a made-again frame only when it
-- changes.
local function rowSig(rows)
  local parts = {}
  for i, row in ipairs(rows) do
    parts[i] = table.concat({ row.name, tostring(row.class), row.role, tostring(row.version),
      tostring(row.outOfDate), tostring(row.state) }, "=")
  end
  return table.concat(parts, ";")
end

-- What goes under the toolbar besides the lists: the engine's notes, the boss fight, and why a row's
-- Invite is greyed. They change the lists' look, so they are part of the signature.
local function around()
  local notes = {}
  for i, note in ipairs(ns.Invites.Notes()) do
    notes[i] = table.concat({ note.kind, note.lead or "", note.text }, "=")
  end
  local fight, why = ns.Window.InBossFight(), ns.Invites.RowRefusal()
  return { notes = ns.Invites.Notes(), fight = fight, why = why,
    sig = table.concat(notes, ";") .. "|" .. tostring(fight) .. "|" .. tostring(why) }
end

local function signature(state, extra)
  if not state.raid then return "choose:" .. state.choose[2] .. extra.sig end
  local note = state.other and (state.groupRaid.id .. state.groupRaid.name .. state.raid.name) or ""
  if state.missing then
    return "missing:" .. state.missing .. ":" .. state.raid.id .. state.raid.name .. note .. extra.sig
  end
  -- The player's own row counts as in the group only while grouped.
  return table.concat({ "lists", state.raid.id, note, tostring(IsInGroup()), rowSig(state.roster),
    rowSig(state.standby), extra.sig }, "|")
end

-- Draws the part under the toolbar into a new frame: the choose, missing or lists state.
local function drawBody(state, extra)
  local dyn = CreateFrame("Frame", nil, page.body)
  dyn:SetSize(CONTENT, 1)
  local pieces = {}
  local function add(piece, gap) pieces[#pieces + 1] = { piece = piece, gap = gap or LIST_GAP } end
  if state.other then
    local mine, theirs = plain(state.raid.name), plain(state.groupRaid.name)
    add(Kit.NoteBar(dyn, "warn", CONTENT, Group.NOT_GROUPS_TEXT:format(mine, theirs), Group.NOT_GROUPS,
      { Group.SHOW:format(theirs), function() Group.Pick(state.groupRaid.id) end }), 0)
  end
  -- The engine's notes, each with a quiet Dismiss, then the boss fight's.
  for _, note in ipairs(extra.notes) do
    add(Kit.NoteBar(dyn, note.kind, CONTENT, note.text, note.lead,
      { Group.DISMISS, function() ns.Invites.Dismiss(note) end }), #pieces > 0 and NOTE_GAP or 0)
  end
  if extra.fight then
    add(Kit.NoteBar(dyn, "warn", CONTENT, Group.FIGHT[2], Group.FIGHT[1]), #pieces > 0 and NOTE_GAP or 0)
  end
  local noted = #pieces > 0
  if not state.raid then
    local empty = Kit.EmptyState(dyn, CONTENT, EMPTY_HEIGHT, state.choose[1], state.choose[2])
    add(empty, noted and NOTE_GAP or 0)
  elseif state.missing then
    local words = state.missing == "paste" and Group.NO_LISTS_PASTE or Group.NO_LISTS_HELPER
    local name = plain(state.raid.name)
    local empty = Kit.EmptyState(dyn, CONTENT, EMPTY_HEIGHT, words[1]:format(name), words[2])
    if state.missing == "paste" then
      empty.go = KitControls.Button(empty, "secondary", Group.GO_SETTINGS, { ground = "ink-850",
        onClick = function() ns.Window.Select("settings") end })
      empty.go:SetPoint("TOP", empty.sentence, "BOTTOM", 0, -14)
    end
    add(empty, noted and NOTE_GAP or 0)
  else
    local first = true
    local function list(title, rows, standby, none)
      add(heading(dyn, title, rows), first and (noted and NOTE_GAP or 0) or SECTION_GAP)
      first = false
      if #rows == 0 then
        add(emptyList(dyn, none), HEADING_GAP)
      else
        local tbl = listTable(dyn, rows, standby, extra.why)
        add(tbl, HEADING_GAP)
      end
    end
    local roles = Group.Roles(state.roster)
    if #state.roster == 0 then
      list("Roster", state.roster, false, Group.NO_ROSTER)
    else
      for _, role in ipairs(roles) do list(role.title, role.rows, false) end
    end
    list("Stand-by", state.standby, true, Group.NO_STANDBY)
  end
  local previous
  for _, entry in ipairs(pieces) do
    if previous then
      entry.piece:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -entry.gap)
    else
      entry.piece:SetPoint("TOPLEFT", dyn, "TOPLEFT", 0, 0)
    end
    previous = entry.piece
  end
  dyn.pieces = pieces
  return dyn
end

-- The height of the drawn lists: their pieces and the gaps between, once the fonts have loaded.
local function dynHeight(dyn)
  local total = 0
  for i, entry in ipairs(dyn.pieces) do
    total = total + (i > 1 and entry.gap or 0) + entry.piece:GetHeight()
  end
  return total
end

-- The page: a list that scrolls, filling the window under the header's line, without the list's own
-- frame, as Settings' is; the section's heading, notes and body go in its content. Returns the
-- content, and where the heading goes in it.
function Group.Page(section)
  local list = Kit.ScrollList(section.frame, WIDTH - 2, HEIGHT - HEAD - 2)
  list:SetPoint("TOPLEFT", section.frame, "TOPLEFT", -Kit.space.padSides, Kit.space.padTop)
  Kit.Tint(list.box.line, "ink-950", 0)
  Kit.Tint(list.box.fill, "ink-950", 0)
  -- The list's own scroll frame clips the page; the section's frame would cut it at the padding.
  section.frame:SetClipsChildren(false)
  page = { list = list }
  Group.page = page
  return list.content, LEFT, TOP
end

-- Builds the toolbar into section.body, under the heading and notes: Roster of, the picker, the "as
-- of" line, and the counts at the right. The lists go under it, made when they change.
function Group.Build(section)
  local body = CreateFrame("Frame", nil, page.list.content)
  body:SetSize(CONTENT, ROW_HEIGHT)
  section.body, page.body = body, body
  page.label = Kit.Text(body, "fieldLabel")
  page.label:SetPoint("LEFT", body, "TOPLEFT", 0, -ROW_HEIGHT / 2)
  Kit.SetText(page.label, Group.ROSTER_OF)
  page.picker = Kit.Picker(body, PICKER, Group.CHOOSE)
  page.picker:SetPoint("TOPLEFT", body, "TOPLEFT", PICKER_X, 0)
  page.picker:SetScript("OnClick", function() Group.OpenPicker() end)
  page.asOf = Kit.Text(body, "help")
  page.asOf:SetPoint("LEFT", page.picker, "RIGHT", AS_OF_GAP, 0)
  page.addons = Kit.Text(body, "help")
  page.addons:SetJustifyH("RIGHT")
  page.addons:SetPoint("RIGHT", body, "TOPRIGHT", 0, -(ROW_HEIGHT + ROW_GAP + ROW_HEIGHT / 2))
  page.group = Kit.Text(body, "help")
  page.group:SetJustifyH("RIGHT")
  page.group:SetPoint("RIGHT", page.addons, "LEFT", -COUNT_GAP, 0)
  -- The second row's left: Invite roster, and the Skip box beside it.
  page.invite = KitControls.Button(body, "primary", Group.INVITE_ROSTER, { onClick = function()
    ns.Invites.InviteRoster()
  end })
  page.invite:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(ROW_HEIGHT + ROW_GAP))
  page.inviteWords = Group.INVITE_ROSTER
  -- Greyed, it says why under it and in its tooltip, as the row buttons do.
  page.invite:HookScript("OnEnter", function(self)
    if not page.reason then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(Group.INVITE_ROSTER)
    GameTooltip:AddLine(page.reason)
    GameTooltip:Show()
  end)
  page.invite:HookScript("OnLeave", function() GameTooltip:Hide() end)
  page.skip = KitControls.Checkbox(body, Group.SKIP, ns.Invites.SkipDeclined(), function(ticked)
    ns.Invites.SetSkipDeclined(ticked)
  end)
  page.skip:SetPoint("LEFT", page.invite, "RIGHT", SKIP_GAP, 0)
end

-- Invite roster, its count and its reason when greyed, and the Skip box, for the moment.
local function drawToolbar(state)
  local why
  if not state.raid then
    why = Group.NO_RAID
  elseif state.missing then
    why = Group.NO_LISTS
  else
    why = ns.Invites.RosterRefusal()
  end
  local words = Group.INVITE_ROSTER
  if not why then words = ("%s (%d)"):format(words, ns.Invites.RosterCount()) end
  if page.inviteWords ~= words then
    page.inviteWords = words
    Kit.SetText(page.invite.label, words)
    Kit.AfterFonts(function()
      local width = Kit.Width(page.invite.label)
      if not width then return false end
      page.invite:SetWidth(width + 2 * Kit.size.button.sides)
    end)
  end
  if why then
    KitControls.DisableButton(page.invite, why, "under")
  else
    KitControls.EnableButton(page.invite)
  end
  page.reason = why
  KitControls.SetChecked(page.skip, ns.Invites.SkipDeclined())
  KitControls.SetDisabled(page.skip, not state.raid or state.missing ~= nil)
end

-- Where the lists start under the toolbar's top: both rows, the reason line while one shows, a gap.
local function bodyTop()
  return ROW_HEIGHT + ROW_GAP + ROW_HEIGHT + (page.reason and REASON_HEIGHT or 0) + LIST_GAP
end

-- Fills the toolbar and the lists for the moment; lays the page out once the fonts have loaded.
function Group.Refresh(section)
  if not page or not page.body or not ns.Roles.IsOfficerMode() then return end
  local state = Group.View()
  page.state = state
  ns.Invites.SetRaid(state.raid and state.raid.id)
  Kit.SetCutText(page.picker.text, Group.PickerWords(state), PICKER - 2 * Kit.size.field.sides - 8 - 6)
  page.asOf:SetShown(state.asOf ~= nil)
  Kit.SetText(page.asOf, state.asOf or "")
  -- The group's size always shows, the add-on count only over lists.
  local group, have, old = Group.Counts(state)
  Kit.SetText(page.group, group)
  page.group:Show()
  page.addons:SetShown(state.roster ~= nil)
  if state.roster then
    page.addons:SetText(have .. (old > 0 and " · " .. colourCode("warn") .. old .. " out of date|r" or ""))
  end
  drawToolbar(state)
  local extra = around()
  local sig = signature(state, extra)
  if page.sig ~= sig then
    if page.dyn then page.dyn:Hide() end
    page.dyn = drawBody(state, extra)
    page.sig = sig
  end
  page.dyn:ClearAllPoints()
  page.dyn:SetPoint("TOPLEFT", page.body, "TOPLEFT", 0, -bodyTop())
  local request = {}
  page.request = request
  Kit.AfterFonts(function()
    if page.request ~= request then return end
    return Group.Lay(section)
  end)
end

-- Sizes the page: its padding, the heading and practice note as Window lays them (the Boss fight note
-- is Group's own, in the lists' notes), the body (the toolbar and the lists) and 24 under it.
function Group.Lay(section)
  local tall = dynHeight(page.dyn)
  page.body:SetHeight(bodyTop() + tall)
  local head = TOP + section.head:GetHeight() + Kit.space.section
  if section.practice:IsShown() then head = head + section.practice:GetHeight() + NOTE_GAP end
  page.list.content:SetHeight(head + page.body:GetHeight() + FOOT)
  Kit.ScrollTo(page.list, page.list.scroll:GetVerticalScroll())
end

-- The section's page state, for the tests.
function Group.Drawn() return page end

-- The window redraws when what the section reads changes: who has the add-on and the group's raid.
ns.Presence.OnChange(function() ns.Window.Refresh() end)
ns.Selection.OnChange(function() ns.Window.Refresh() end)
ns.Invites.OnChange(function() ns.Window.Refresh() end)
