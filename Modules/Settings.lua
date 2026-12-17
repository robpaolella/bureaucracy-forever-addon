-- Settings: the window's Settings section (#244, #318, #322), as design A draws it (design/212-addon-look:
-- the settings-connection, settings-sync, settings-addon, settings-paste, settings-member,
-- settings-paste-error, settings-crowded and settings-not-guild states), built from the toolkit alone.
-- One page that scrolls, its heading included, of cards: Site connection (the helper, or the paste
-- box and Load), Raid sync (officer mode only: the run and who chose it, Change raid, Not a guild run,
-- the loaded raids with Remove on a pasted one, the awards made with no raid with Attach and Discard,
-- and Awards out) and This add-on (practice mode for officers, the minimap button, window size and
-- the version). Every decision is Sync's (#218, #219): this file draws them and asks their questions
-- in a notice. Window builds it into its Settings section (Settings.Page, Settings.Build) and redraws
-- it with the window (Settings.Refresh).
-- Assumed, not seen in the game: the page's ScrollFrame clips the cards; a menu opened from the page,
-- parented to the window, isn't clipped by it.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local Settings = {}
ns.Settings = Settings

-- Design A's words.
Settings.CONNECTION, Settings.SYNC, Settings.ADDON = "Site connection", "Raid sync", "This add-on"
Settings.CONNECTED, Settings.NOT_CONNECTED = "Connected as an officer or Raid Lead", "Not connected"
Settings.FOR_OFFICERS = "For officers and Raid Leads: run the helper, or paste Copy reserves from the raid"
  .. " page."
Settings.PASTE_LABEL, Settings.PASTE_RESERVES = "Reserves from the site", "Paste reserves"
Settings.PASTE_HINT = "A newer Copy reserves replaces that raid's reserves. Another raid is added."
Settings.PLACEHOLDER, Settings.LOAD = "Paste Copy reserves here", "Load"
Settings.LOAD_HINT = "Loading reserves turns on the officer view for officers and Raid Leads."
Settings.NOT_RESERVES = "This isn't reserves from the site. On the raid page, choose Copy reserves and"
  .. " paste all of it here."
Settings.HELPER = "Through the desktop helper. It read %s when you logged in at %s."
Settings.RELOAD = "Reload for the newest reserves and raids from the site."
Settings.TYPE_RELOAD = "Type /reload for the newest reserves and raids from the site."
Settings.RELOAD_BUTTON = "Reload"
Settings.PASTED = "Reserves pasted at %s. "
Settings.NO_HELPER = "The helper isn't running, so copy awards out under Raid sync when the raid ends."
-- A pasted text that needs a newer add-on: where to get it.
Settings.DOWNLOAD = "Download page"
Settings.RELEASES = "https://github.com/robpaolella/bureaucracy-forever-addon/releases/latest"

Settings.IN_SYNC, Settings.NO_OFFICERS = "In sync with %s", "No other officers or Raid Leads"
Settings.WAITING, Settings.NOT_GUILD, Settings.NO_RAID = "Waiting for the fight to end", "Not a guild run",
  "No raid chosen"
Settings.KEYS = { "This run", "Chosen by", "You're in", "Officers and Raid Leads" }
Settings.CHOSEN = "%s at %s. Awards from this group go to this raid."
Settings.NOT_IN = "Not in an instance"
Settings.SAME = "%s %s the same awards as you."
Settings.ALONE = "No other officers or Raid Leads in the group."
Settings.CHANGE, Settings.GUILD_AFTER_ALL = "Change raid", "It's a guild run after all"
Settings.OFF = "The add-on is off for this group until you leave it: nothing is recorded or sent to the site."
Settings.LOADED = "Loaded raids"
Settings.RAID_COLUMNS = { "Raid", "Starts", "Signed up", "Awards", "From" }
Settings.THIS_RUN, Settings.HELPER_FROM, Settings.PASTED_FROM, Settings.REMOVE = "This run", "Helper",
  "Pasted %s", "Remove"
Settings.NO_RAID_LEAD = "%s %s linked to a raid."
Settings.NO_RAID_TEXT = "They were made before a raid was chosen, so they haven't gone to the site."
Settings.NO_RAID_COLUMNS = { "Item", "Winner", "How", "Time" }
Settings.ATTACH_TO, Settings.ATTACH, Settings.DISCARD = "Attach to", "Attach", "Discard"
Settings.CHOOSE = "Choose a raid"
Settings.OUT = "Awards out"
Settings.HELPER_OUT = "The helper sends awards to the site when you log out or type /reload."
Settings.COPY_HELP = "Copy a raid's awards and paste them into Import awards on its raid page."
Settings.COPY = "Copy awards"
Settings.COPIED = "%s and %s, selected. Press Ctrl+C, then paste into Import awards on the raid page."
  .. " Practice awards are never included."

Settings.ROWS = {
  practice = { "Practice mode", "Made-up reserves from your group, to try the add-on out. Nothing is"
    .. " recorded or sent to the site. /bf practice does the same." },
  takeAuto = { "Take all when I open a corpse", "As loot master, every drop at or above the loot threshold"
    .. " goes into your bags at once. Off: a Take all button shows beside the loot window." },
  takeOpen = { "Open this window after Take all",
    "Shows the drops to award as soon as they're in your bags." },
  minimap = { "Minimap button", "The guild logo by the minimap. Click it to open or close this window." },
  size = { "Window size", "Shrink the window while you raid, or grow it to read." },
  version = { "Version", "Type /bf to open or close this window. Esc closes it." },
}

local WIDTH, HEIGHT, HEAD = Kit.size.window.width, Kit.size.window.height, Kit.size.header
local CONTENT = WIDTH - 2 - 2 * Kit.space.padSides
-- The page fills the window under the header's line; its scroll frame sits 1 in, so the heading is
-- placed 1 short of the window's padding.
local LEFT, TOP, FOOT = Kit.space.padSides - 1, Kit.space.padTop - 1, 24
local PAD = 1 + Kit.space.card           -- a card's line and padding
local INNER = CONTENT - 2 * PAD          -- a card's content width
local TITLE, TITLE_GAP, HELP_GAP, BLOCK = 20, 10, 4, 16
local LABEL, ROW_PAD, ROW_GAP, NOTE_GAP = 16, 10, 2, 14
local KEY, KEY_GAP, KV_LINE, KV_GAP = 190, 12, 18, 6
local PICKER, NOTE_SIDES, NOTE_TOP, MENU = 200, 12, 8, 320
local RAID_WIDTHS = { 310, 150, 90, 80, 164 }
local NO_RAID_WIDTHS = { 290, 250, 150, 104 }
local QUALITY = { [2] = "uncommon", [3] = "rare", [4] = "epic" }
local HOW = { OPEN_ROLL = "Open roll", LOOT_COUNCIL = "Loot council" }

local plain, clock, plural = ns.Sync.Plain, ns.Sync.Clock, ns.Sync.Plural

local function colourCode(name) return "|cff" .. Kit.color[name].hex:sub(2) end
local function when(at) return date("%a %d %b %H:%M", at) end
local function named(name) return ns.Window.ClassColour(name) .. plain(name) .. "|r" end

-- What the page holds this session: the paste's error and whether it needs a newer add-on, the raid
-- picked under Awards out and the one copied, and the raid picked to attach to.
local view = {}
local page -- the drawn page: { list, body, connection, sync, addon }

-- Questions ----------------------------------------------------------------------------------

-- Asks question (Sync's: { title, text, yes, no, apply }) in a notice in the middle of the screen;
-- Yes runs apply, then after(apply's result) when given, and redraws. In a boss fight it is held
-- until the fight ends (DESIGN.md, Notice), a later one replacing it. Esc closes it before the
-- window: it sits in a named frame listed in UISpecialFrames.
local holder
local function ask(question, after)
  if ns.Window.InBossFight() then
    Settings.held, Settings.heldAfter = question, after
    return
  end
  if not holder then
    holder = CreateFrame("Frame", "BureaucracyForeverSettingsQuestion", UIParent)
    holder:SetAllPoints(UIParent)
    holder:SetFrameStrata("DIALOG")
    holder:SetScript("OnHide", function()
      if Settings.question then Settings.question:Hide() end
    end)
    table.insert(UISpecialFrames, "BureaucracyForeverSettingsQuestion")
  end
  if Settings.question then Settings.question:Hide() end
  local notice = Kit.Notice({ title = question.title, text = question.text, actions = {
    { words = question.no },
    { words = question.yes, primary = true, onClick = function()
      local done = question.apply()
      if after then after(done) end
      ns.Window.Refresh()
    end },
  } }, holder)
  notice:SetScript("OnHide", function(self)
    if Settings.question == self then
      Settings.question = nil
      holder:Hide()
    end
  end)
  Settings.question = notice
  holder:Show()
end

for _, event in ipairs({ "ENCOUNTER_END", "ADDON_RESTRICTION_STATE_CHANGED" }) do
  ns.On(event, function()
    local question = Settings.held
    if not question or ns.Window.InBossFight() then return end
    local after = Settings.heldAfter
    Settings.held, Settings.heldAfter = nil, nil
    ask(question, after)
  end)
end

-- Other officers' sync messages change the run and the officers in sync: the open page redraws after
-- Hub (loaded first, so handled first) has read each one.
ns.On("CHAT_MSG_ADDON", function(prefix)
  if prefix == ns.Sync.PREFIX and ns.Window.Section() == "settings" then ns.Window.Refresh() end
end)

-- An item's name arriving (the no-raid awards' table) and a new zone (You're in) redraw it too; item
-- names come in bursts, so they wait 0.2 seconds for the rest.
local redrawWaiting = false
local function redrawSoon()
  if redrawWaiting then return end
  redrawWaiting = true
  C_Timer.After(0.2, function()
    redrawWaiting = false
    if ns.Window.Section() == "settings" then ns.Window.Refresh() end
  end)
end
ns.On("GET_ITEM_INFO_RECEIVED", redrawSoon)
ns.On("ZONE_CHANGED_NEW_AREA", redrawSoon)

-- Pieces ---------------------------------------------------------------------------------------

-- A card: ink-850 inside a line, radius 8, with its title.
local function newCard(parent, title)
  local card = CreateFrame("Frame", nil, parent)
  card:SetWidth(CONTENT)
  card.box = Kit.BorderedBox(card, Kit.radius.card, "line", "ink-850")
  card.title = Kit.Text(card, "cardTitle")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -PAD)
  Kit.SetText(card.title, title)
  card.pills = {}
  return card
end

-- Shows the card's status pill in tone with words, at its title's right; made once per words.
local function statusPill(card, tone, words)
  local key = tone .. ":" .. words
  for k, pill in pairs(card.pills) do pill:SetShown(k == key) end
  if not card.pills[key] then
    local pill = Kit.StatusPill(card, tone, words)
    pill:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -(PAD + (TITLE - Kit.size.pill.height) / 2))
    card.pills[key] = pill
  end
  card.pill = card.pills[key]
end

local function newText(card, step, colour)
  local text = Kit.Text(card, step, colour)
  text:SetWordWrap(true)
  return text
end

-- Puts a piece x, y from the card's top left (its content's left by default).
local function put(piece, card, y, x)
  piece:ClearAllPoints()
  piece:SetPoint("TOPLEFT", card, "TOPLEFT", x or PAD, -y)
end

-- Puts a wrapped text width wide; returns its height.
local function putText(text, card, y, width, x)
  text:SetWidth(width or INNER)
  put(text, card, y, x)
  return math.ceil(text:GetStringHeight())
end

-- A secondary button with the caret after its words (Change raid), its words 14 from its left.
local function menuButton(parent, words, onClick)
  local button = KitControls.Button(parent, "secondary", words, { ground = "ink-850", onClick = onClick })
  local sides = Kit.size.button.sides
  button.caret = Kit.Image(button, "Icons\\Caret.tga", 8, 8, "fg", "ARTWORK")
  button.caret:SetPoint("LEFT", button.label, "RIGHT", 6, 0)
  local paint = button.kitPaint
  button.kitPaint = function(self, state)
    paint(self, state)
    self.label:ClearAllPoints()
    self.label:SetPoint("LEFT", self, "LEFT", sides, state == "pressed" and -1 or 0)
  end
  button:kitPaint("normal")
  Kit.AfterFonts(function()
    local width = Kit.Width(button.label)
    if not width then return false end
    button:SetWidth(sides + width + 6 + 8 + sides)
  end)
  return button
end

-- Opens a menu of items ({ words, sub, selected, choice } or Kit.SEPARATOR) under anchor, kept by key
-- and made again only when its items change. It is the window's child, so the page doesn't clip it.
local menus = {}
Settings.menus = menus
local function openMenu(key, anchor, items, onPick)
  local sig = {}
  for _, item in ipairs(items) do
    sig[#sig + 1] = item == Kit.SEPARATOR and "-"
      or table.concat({ item.words, item.sub or "", tostring(item.selected), tostring(item.choice) }, "=")
  end
  sig = table.concat(sig, ";")
  local held = menus[key]
  if not held or held.sig ~= sig then
    if held then Kit.CloseMenu(held.menu) end
    local menu = Kit.Menu(ns.Window.frame, items, onPick, MENU)
    for _, row in ipairs(menu.rows) do
      Kit.SetCutText(row.text, row.item.words, MENU - 2 - 2 * 4 - 28 - (row.sub and 64 or 8))
    end
    held = { menu = menu, sig = sig }
    menus[key] = held
  end
  Kit.OpenMenu(held.menu, anchor)
  return held.menu
end

-- Sets a picker's words, cut to fit before its caret.
local function pickerWords(picker, words)
  Kit.SetCutText(picker.text, words, PICKER - 2 * Kit.size.field.sides - 8 - 6)
end

-- A raid as a menu item: its name and start.
local function raidItem(raid, selected)
  return { words = plain(raid.name), sub = date("%a %H:%M", raid.startsAt), choice = raid.id,
    selected = selected }
end

-- Site connection ------------------------------------------------------------------------------

-- The error under the paste box for a refused text: design A's words for text that isn't the
-- site's reserves, Sync's for the rest (parts missing, a newer add-on needed, too long).
function Settings.PasteError(result)
  local text = result.text
  if text:find("^This isn't the reserves text")
    or text:find("^The reserves text isn't a raid snapshot") then
    return Settings.NOT_RESERVES
  end
  return text
end

-- Load: loads the pasted text (Sync.Load), asking first when the selected raid has awards. A refused
-- text stays in the box with its error.
function Settings.Load(text)
  local loaded = ns.Sync.Load(text)
  if loaded.raid then
    view.error, view.link = nil, false
    for _, field in ipairs({ page.connection.paste, page.connection.another }) do
      field:SetText("")
      field:ClearFocus()
    end
    if loaded.question then ask(loaded.question) end
  else
    view.error, view.link = Settings.PasteError(loaded.result), loaded.result.link == true
  end
  ns.Window.Refresh()
  return loaded
end

local function buildConnection(body)
  local card = newCard(body, Settings.CONNECTION)
  card.text = newText(card, "body")
  card.small = newText(card, "help")
  local function load(field) return function() Settings.Load(field:GetText()) end end
  card.paste = KitControls.Field(card, INNER, { paste = true, label = Settings.PASTE_LABEL,
    placeholder = Settings.PLACEHOLDER })
  card.another = KitControls.Field(card, INNER, { label = Settings.PASTE_RESERVES,
    placeholder = Settings.PLACEHOLDER })
  -- The site's reserves text runs far past the game's default limit; Enter loads it.
  for _, field in ipairs({ card.paste, card.another }) do
    field:SetMaxLetters(0)
    field.onLoad = load(field)
    field:SetScript("OnEnterPressed", field.onLoad)
  end
  -- Reload (the helper present): the red note under it says why a click reloaded nothing (#291).
  card.reload = KitControls.Button(card, "secondary", Settings.RELOAD_BUTTON, { ground = "ink-850",
    onClick = function()
      local refused = ns.Reload.Click()
      card.refused = refused ~= ns.Reload.TYPE and refused or nil
      ns.Window.Refresh()
    end })
  card.reloadNote = newText(card, "help", "stop")
  card.load = KitControls.Button(card, "secondary", Settings.LOAD, { ground = "ink-850",
    onClick = function() card.field.onLoad() end })
  card.link = KitControls.Field(card, INNER, { label = Settings.DOWNLOAD, copy = Settings.RELEASES })
  return card
end

-- The raids the helper read, and the latest paste's time.
local function sources(raids)
  local inbox, pastedAt = 0, nil
  for _, raid in ipairs(raids) do
    if raid.inbox then inbox = inbox + 1 end
    if raid.origin == "pasted" and raid.loadedAt and (not pastedAt or raid.loadedAt > pastedAt) then
      pastedAt = raid.loadedAt
    end
  end
  return inbox, pastedAt
end

local function fillConnection(card, officer)
  local raids = ns.Raids.Status()
  local helper = ns.Inbox.HelperPresent()
  card.mode = not officer and "member" or helper and "helper" or "pasted"
  if officer then
    statusPill(card, "ok", Settings.CONNECTED)
  else
    statusPill(card, "neutral", Settings.NOT_CONNECTED)
  end
  if card.mode == "member" then
    Kit.SetText(card.text, Settings.FOR_OFFICERS)
  elseif card.mode == "helper" then
    local inbox = sources(raids)
    local readAt = ns.Inbox.Status().readAt
    Kit.SetText(card.text, Settings.HELPER:format(plural(inbox, "raid", "raids"),
      readAt and clock(readAt) or "?"))
    local typeIt = not ns.Reload.button
    Kit.SetText(card.small, typeIt and Settings.TYPE_RELOAD or Settings.RELOAD)
    -- A refusal shows only while its reason still holds.
    if card.refused and ns.Reload.Check() ~= card.refused then card.refused = nil end
    card.reload:SetShown(not typeIt)
    card.reloadNote:SetShown(not typeIt and card.refused ~= nil)
    if card.refused then Kit.SetText(card.reloadNote, ns.Reload.Note(card.refused)) end
  else
    local _, pastedAt = sources(raids)
    Kit.SetText(card.text, (pastedAt and Settings.PASTED:format(clock(pastedAt)) or "") .. Settings.NO_HELPER)
  end
  card.small:SetShown(card.mode == "helper")
  if card.mode ~= "helper" then
    card.reload:Hide()
    card.reloadNote:Hide()
  end
  card.another.hint = Settings.PASTE_HINT
  card.field = card.mode == "member" and card.paste or card.another
  for _, field in ipairs({ card.paste, card.another }) do
    local shown = field == card.field and card.mode ~= "helper"
    field:SetShown(shown)
    field.label:SetShown(shown)
    field.note:SetShown(shown)
  end
  card.paste.hint = Settings.LOAD_HINT
  KitControls.SetFieldError(card.field, view.error)
  card.load:SetShown(card.mode ~= "helper")
  local link = view.link and card.mode ~= "helper"
  card.link:SetShown(link)
  card.link.label:SetShown(link)
  card.link.note:SetShown(link)
end

local function layConnection(card)
  local y = PAD + TITLE + TITLE_GAP
  y = y + putText(card.text, card, y)
  if card.mode == "helper" then
    y = y + HELP_GAP
    y = y + putText(card.small, card, y)
    if card.reload:IsShown() then
      if card.reload:GetWidth() <= 2 * Kit.size.button.sides then return false end
      y = y + 12
      put(card.reload, card, y)
      y = y + card.reload:GetHeight()
      if card.reloadNote:IsShown() then
        y = y + 8 + putText(card.reloadNote, card, y + 8)
      end
    end
    return y + PAD
  end
  local load = card.load:GetWidth()
  if load <= 2 * Kit.size.button.sides then return false end
  y = y + 12 + LABEL + 4
  local field = card.field
  field:SetWidth(INNER - Kit.space.controls - load)
  put(field, card, y)
  card.load:ClearAllPoints()
  card.load:SetPoint("TOPLEFT", field, "TOPRIGHT", Kit.space.controls, 0)
  y = y + field:GetHeight()
  if field.note:IsShown() and (field.note:GetText() or "") ~= "" then
    field.note:SetWidth(INNER)
    y = y + 4 + math.ceil(field.note:GetStringHeight())
  end
  if card.link:IsShown() then
    y = y + 12 + LABEL + 4
    put(card.link, card, y)
    card.link.note:SetWidth(INNER)
    y = y + card.link:GetHeight() + 4 + math.ceil(card.link.note:GetStringHeight())
  end
  return y + PAD
end

-- Raid sync -------------------------------------------------------------------------------------

-- The other officers in the group seen running the add-on (Hub's roster, officers only). Whether
-- their awards match is the sync protocol's to keep: Hub holds no per-officer match.
function Settings.Officers() return ns.Hub.Roster() end

-- Names joined as "A", "A and B", "A, B and C".
local function joined(names)
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- The run's lines, as the card lists them for the selected raid: the raid and its start, who chose
-- it and when, the instance the player is in, and the other officers.
local function runLines(status, raid, officers)
  local by = status.chosenBy
  local who = not by and "An officer or Raid Lead" or ns.IsPlayer(by) and "You" or named(by)
  local name, kind, _, _, _, _, _, id = GetInstanceInfo()
  local where = (kind == nil or kind == "none") and Settings.NOT_IN
    or plain(name) .. " (instance " .. tostring(id) .. ")"
  local others = {}
  for i, officer in ipairs(officers) do others[i] = named(officer) end
  return {
    colourCode("fg") .. plain(raid.name) .. "|r, " .. when(raid.startsAt),
    Settings.CHOSEN:format(who, clock(status.at)),
    where,
    #others == 0 and Settings.ALONE or Settings.SAME:format(joined(others), #others == 1 and "has" or "have"),
  }
end

-- The Change raid menu, under anchor: the loaded raids, then Not a guild run. A choice that would
-- leave the selected raid's awards asks first.
function Settings.RaidMenu(anchor)
  local raids, status = ns.Raids.Status()
  local items = {}
  for _, raid in ipairs(raids) do
    items[#items + 1] = raidItem(raid, status.activeBy == "chosen" and status.activeRaid == raid.id)
  end
  items[#items + 1] = Kit.SEPARATOR
  items[#items + 1] = { words = Settings.NOT_GUILD, choice = "off", selected = status.activeBy == "off" }
  return openMenu("raid", anchor, items, function(item)
    local question = ns.Sync.Choose(item.choice)
    if question then ask(question) end
    ns.Window.Refresh()
  end)
end

-- Remove on a pasted raid: asks first when it has awards.
function Settings.Remove(raidId)
  local question = ns.Sync.Remove(raidId)
  if question then ask(question) end
  ns.Window.Refresh()
end

-- The loaded raids table's rows: { id, cells, selected, removable }.
function Settings.RaidRows()
  local raids, status = ns.Raids.Status()
  local rows = {}
  for _, raid in ipairs(raids) do
    local snapshot = ns.Raids.Get(raid.id)
    rows[#rows + 1] = {
      id = raid.id, removable = raid.pasted,
      selected = status.activeBy == "chosen" and status.activeRaid == raid.id,
      cells = { plain(raid.name), when(raid.startsAt),
        tostring(#(snapshot.roster or {}) + #(snapshot.standby or {})), tostring(#ns.Raids.Awards(raid.id)),
        raid.origin == "pasted" and Settings.PASTED_FROM:format(clock(raid.loadedAt))
          or Settings.HELPER_FROM },
    }
  end
  return rows
end

local function columns(labels, widths, right)
  local list = {}
  for i, label in ipairs(labels) do list[i] = { label, width = widths[i], right = right and right[i] } end
  return list
end

-- Draws the loaded raids table, made again when its rows change: the selected raid's row selected
-- with the This run pill after its name, and Remove on a raid with a pasted copy.
local function raidTable(card)
  local rows = Settings.RaidRows()
  local parts = {}
  for i, row in ipairs(rows) do
    parts[i] = table.concat(row.cells, "=") .. "=" .. tostring(row.selected) .. tostring(row.removable)
  end
  local sig = table.concat(parts, ";")
  if card.raids and card.raidsSig == sig then return end
  if card.raids then card.raids:Hide() end
  local cells = {}
  for i, row in ipairs(rows) do cells[i] = row.cells end
  local tbl = Kit.Table(card, INNER, columns(Settings.RAID_COLUMNS, RAID_WIDTHS, { [3] = true, [4] = true }),
    cells)
  for i, row in ipairs(rows) do
    local drawn = tbl.rows[i]
    drawn.id = row.id
    if row.selected then
      Kit.RowState(drawn, "selected")
      drawn.pill = Kit.StatusPill(drawn, "ok", Settings.THIS_RUN)
      drawn.pill:SetPoint("LEFT", drawn.cells[1], "RIGHT", 6, 0)
    end
    if row.removable then
      drawn.remove = KitControls.Button(drawn, "quiet", Settings.REMOVE, { small = true,
        ground = row.selected and "teal-wash" or "ink-900",
        onClick = function() Settings.Remove(row.id) end })
      drawn.remove:SetPoint("RIGHT", drawn, "RIGHT", -Kit.size.table.sides, 0)
    end
  end
  card.raids, card.raidsSig = tbl, sig
end

-- One no-raid award's How: its HR or SR pill and roll, or the method in words.
local function howCell(award)
  return function(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetSize(NO_RAID_WIDTHS[3] - 2 * Kit.size.table.sides, Kit.size.pill.height)
    local text = Kit.Text(frame, "body")
    local roll = award.roll and ("Roll " .. award.roll) or ""
    if award.method == "HR" or award.method == "SR" then
      frame.pill = Kit.Pill(frame, award.method:lower(), award.method)
      frame.pill:SetPoint("LEFT", frame, "LEFT", 0, 0)
      text:SetPoint("LEFT", frame.pill, "RIGHT", 6, 0)
      Kit.SetText(text, roll)
    else
      text:SetPoint("LEFT", frame, "LEFT", 0, 0)
      local words = HOW[award.method]
      Kit.SetText(text, words and words .. (roll ~= "" and " · " .. roll or "") or "–")
    end
    frame.text = text
    return frame
  end
end

-- The no-raid awards table's rows: the item (in its quality's colour), the winner (Disenchant/bank in
-- fg-3), how it was won and when.
function Settings.NoRaidRows(awards)
  local rows = {}
  for _, award in ipairs(awards) do
    local name, _, quality = ns.GetItemInfo(award.item)
    local rgb = ns.KitData.QUALITY[QUALITY[quality]]
    local item = { name or ("Item " .. tostring(award.item)), colour = rgb or "fg",
      icon = { 18, rgb or { Kit.Color("fg-3") } } }
    local winner = award.method == "DISENCHANT_BANK" and { "Disenchant/bank", colour = "fg-3" }
      or { award.char and named(award.char) or "", colour = "fg" }
    rows[#rows + 1] = { award = award, cells = { item, winner, howCell(award), clock(award.at) },
      sig = table.concat({ tostring(award.key), item[1], winner[1], tostring(award.method),
        tostring(award.roll), tostring(award.at) }, "=") }
  end
  return rows
end

local function noRaidTable(card, awards)
  local rows = Settings.NoRaidRows(awards)
  local parts, cells = {}, {}
  for i, row in ipairs(rows) do parts[i], cells[i] = row.sig, row.cells end
  local sig = table.concat(parts, ";")
  if card.noRaid and card.noRaidSig == sig then return end
  if card.noRaid then card.noRaid:Hide() end
  card.noRaid = Kit.Table(card, INNER, columns(Settings.NO_RAID_COLUMNS, NO_RAID_WIDTHS), cells)
  card.noRaidSig = sig
end

-- Attach: moves the no-raid awards to the picked raid and sends them on.
function Settings.Attach()
  ns.Sync.Attach(view.attachChoice)
  ns.Window.Refresh()
end

-- Discard: asks first; an award made while it asked asks again.
function Settings.Discard()
  local question = ns.Sync.DiscardQuestion()
  if not question then return ns.Window.Refresh() end
  return ask(question, function(done)
    if not done then Settings.Discard() end
  end)
end

-- Copy awards: shows the picked raid's text (the selected raid's until another is picked), selected,
-- for Ctrl+C.
function Settings.Copy()
  local picked = ns.Sync.AwardsOut(view.copyPick).picked
  if not picked then return ns.Window.Refresh() end
  -- The copied raid stays picked when the selection changes.
  view.copyPick, view.copied = picked.id, picked.id
  ns.Window.Refresh()
  local field = page.sync.copyField
  field:SetFocus()
  field:HighlightText()
end

local function buildSync(body)
  local card = newCard(body, Settings.SYNC)
  card.keys, card.values = {}, {}
  for i, key in ipairs(Settings.KEYS) do
    card.keys[i] = Kit.Text(card, "label")
    Kit.SetText(card.keys[i], key)
    card.values[i] = newText(card, "body")
  end
  card.text = newText(card, "body")
  card.change = menuButton(card, Settings.CHANGE, function(self) Settings.RaidMenu(self) end)
  card.off = KitControls.Button(card, "quiet", Settings.NOT_GUILD, { ground = "ink-850", onClick = function()
    ns.Sync.Choose("off")
    ns.Window.Refresh()
  end })
  -- Undoing Not a guild run is choosing a raid again.
  card.guild = KitControls.Button(card, "secondary", Settings.GUILD_AFTER_ALL, { ground = "ink-850",
    onClick = function(self) Settings.RaidMenu(self) end })
  card.raidsLabel = Kit.Text(card, "fieldLabel")
  Kit.SetText(card.raidsLabel, Settings.LOADED)

  card.noRaidNote = Kit.NoteBar(card, "warn", INNER, Settings.NO_RAID_TEXT, " ")
  card.attachLabel = Kit.Text(card, "help")
  Kit.SetText(card.attachLabel, Settings.ATTACH_TO)
  card.attachPicker = Kit.Picker(card, PICKER, Settings.CHOOSE)
  card.attachPicker:SetScript("OnClick", function(self)
    local picked = ns.Sync.NoRaid(view.attachChoice).picked
    local items = {}
    for i, raid in ipairs(ns.Raids.Status()) do
      items[i] = raidItem(raid, picked ~= nil and picked.id == raid.id)
    end
    openMenu("attach", self, items, function(item)
      view.attachChoice = item.choice
      ns.Window.Refresh()
    end)
  end)
  card.attach = KitControls.Button(card, "secondary", Settings.ATTACH, { ground = "ink-850",
    onClick = Settings.Attach })
  card.discard = KitControls.Button(card, "danger", Settings.DISCARD, { ground = "ink-850",
    onClick = Settings.Discard })

  card.outLabel = Kit.Text(card, "fieldLabel")
  Kit.SetText(card.outLabel, Settings.OUT)
  card.outText = newText(card, "body")
  card.copyPicker = Kit.Picker(card, PICKER, Settings.CHOOSE)
  card.copyPicker:SetScript("OnClick", function(self)
    local out = ns.Sync.AwardsOut(view.copyPick)
    local items = {}
    for i, entry in ipairs(out.offered) do
      items[i] = raidItem(entry.raid, out.picked ~= nil and out.picked.id == entry.id)
    end
    openMenu("copy", self, items, function(item)
      view.copyPick = item.choice
      ns.Window.Refresh()
    end)
  end)
  card.copy = KitControls.Button(card, "primary", Settings.COPY, { onClick = Settings.Copy })
  card.copyField = KitControls.Field(card, INNER, { paste = true, copy = "" })
  return card
end

-- The card's pill: Not a guild run, No raid chosen, Waiting for the fight to end (design A's boss
-- fight), or how many other officers it is in sync with.
local function syncPill(card, officers)
  if card.state == "off" then
    statusPill(card, "neutral", Settings.NOT_GUILD)
  elseif card.state == "none" then
    statusPill(card, "warn", Settings.NO_RAID)
  elseif ns.Window.InBossFight() then
    statusPill(card, "warn", Settings.WAITING)
  elseif #officers == 0 then
    statusPill(card, "neutral", Settings.NO_OFFICERS)
  else
    statusPill(card, "ok",
      Settings.IN_SYNC:format(plural(#officers, "officer or Raid Lead", "officers or Raid Leads")))
  end
end

local function fillNoRaid(card)
  local noRaid = ns.Sync.NoRaid(view.attachChoice)
  local held = #noRaid.awards > 0
  local pieces = { card.noRaidNote, card.attachLabel, card.attachPicker, card.attach, card.discard }
  for _, piece in ipairs(pieces) do
    piece:SetShown(held)
  end
  if held then
    local n = #noRaid.awards
    local lead = Settings.NO_RAID_LEAD:format(plural(n, "award", "awards"), n == 1 and "isn't" or "aren't")
    card.noRaidNote.text:SetText(colourCode("warn") .. lead .. "|r " .. Settings.NO_RAID_TEXT)
    noRaidTable(card, noRaid.awards)
    pickerWords(card.attachPicker, noRaid.picked and plain(noRaid.picked.name) or Settings.CHOOSE)
    if noRaid.attach then
      KitControls.EnableButton(card.attach)
    else
      KitControls.DisableButton(card.attach, noRaid.attachWhy, "tooltip")
    end
  end
  if card.noRaid then card.noRaid:SetShown(held) end
end

local function fillOut(card)
  local helper = ns.Inbox.HelperPresent()
  local out = ns.Sync.AwardsOut(view.copyPick)
  if view.copied and not (out.picked and out.picked.id == view.copied) then view.copied = nil end
  card.helperOut = helper
  Kit.SetText(card.outText, helper and Settings.HELPER_OUT or Settings.COPY_HELP)
  card.copyPicker:SetShown(not helper)
  card.copy:SetShown(not helper)
  if not helper then
    pickerWords(card.copyPicker, out.picked and plain(out.picked.raid.name) or Settings.CHOOSE)
    if out.picked then
      KitControls.EnableButton(card.copy)
    else
      KitControls.DisableButton(card.copy, out.countText, "tooltip")
    end
  end
  local field = card.copyField
  if helper or not view.copied then
    -- Its note is the card's: losing the keyboard would show it again, so the focus goes first.
    field:ClearFocus()
    field:Hide()
    field.note:Hide()
    return
  end
  field.copyText = out.picked.text
  field.copyHint = Settings.COPIED:format(plural(out.picked.awards, "award", "awards"),
    plural(out.picked.undos, "undo", "undos"))
  field:SetText(field.copyText)
  field:HighlightText()
  field:Show()
  field:kitPaint()
end

local function fillSync(card)
  local status = ns.Selection.Status()
  local raid = status.activeBy == "chosen" and ns.Raids.Get(status.activeRaid)
  card.state = raid and "chosen" or status.activeBy == "off" and "off" or "none"
  local officers = raid and Settings.Officers() or {}
  syncPill(card, officers)
  local lines = raid and runLines(status, raid, officers)
  for i = 1, #Settings.KEYS do
    card.keys[i]:SetShown(lines and true or false)
    card.values[i]:SetShown(lines and true or false)
    if lines then card.values[i]:SetText(lines[i]) end
  end
  if card.state == "off" then
    Kit.SetText(card.text, Settings.OFF)
  elseif card.state == "none" then
    local _, text = ns.Sync.Status()
    card.text:SetText(text)
  end
  card.text:SetShown(card.state ~= "chosen")
  card.change:SetShown(card.state ~= "off")
  card.off:SetShown(card.state ~= "off")
  card.guild:SetShown(card.state == "off")
  raidTable(card)
  fillNoRaid(card)
  fillOut(card)
end

-- Lays a button row from the card's left at y; false while a button's width waits for the fonts.
local function putButtons(card, y, buttons)
  local x = PAD
  for _, button in ipairs(buttons) do
    if button:GetWidth() <= 2 * Kit.size.button.sides then return false end
    put(button, card, y, x)
    x = x + button:GetWidth() + Kit.space.controls
  end
  return true
end

local function layNoRaid(card, y)
  y = y + BLOCK
  local note = card.noRaidNote
  if not Kit.Width(note.text) then return false end
  note.text:SetWidth(INNER - 2 * NOTE_SIDES)
  note:SetHeight(math.ceil(note.text:GetStringHeight()) + 2 * NOTE_TOP)
  put(note, card, y)
  y = y + note:GetHeight() + NOTE_GAP
  put(card.noRaid, card, y)
  y = y + card.noRaid:GetHeight() + 10
  local label = Kit.Width(card.attachLabel)
  if not label or card.attach:GetWidth() <= 2 * Kit.size.button.sides
    or card.discard:GetWidth() <= 2 * Kit.size.button.sides then
    return false
  end
  card.attachLabel:ClearAllPoints()
  card.attachLabel:SetPoint("LEFT", card, "TOPLEFT", PAD, -(y + Kit.size.field.height / 2))
  put(card.attachPicker, card, y, PAD + label + Kit.space.controls)
  put(card.attach, card, y, PAD + label + Kit.space.controls + PICKER + Kit.space.controls)
  put(card.discard, card, y, PAD + INNER - card.discard:GetWidth())
  return y + Kit.size.button.height
end

local function laySync(card)
  local y = PAD + TITLE + TITLE_GAP
  if card.state == "chosen" then
    for i = 1, #Settings.KEYS do
      put(card.keys[i], card, y + 2)
      local tall = putText(card.values[i], card, y, INNER - KEY - KEY_GAP, PAD + KEY + KEY_GAP)
      y = y + math.max(tall, KV_LINE) + KV_GAP
    end
    y = y - KV_GAP + 14
  else
    y = y + putText(card.text, card, y) + 12
  end
  if not putButtons(card, y, card.state == "off" and { card.guild } or { card.change, card.off }) then
    return false
  end
  y = y + Kit.size.button.height + BLOCK

  put(card.raidsLabel, card, y)
  y = y + LABEL + 4
  put(card.raids, card, y)
  y = y + card.raids:GetHeight()

  if card.noRaidNote:IsShown() then
    y = layNoRaid(card, y)
    if not y then return false end
  end

  y = y + BLOCK
  put(card.outLabel, card, y)
  y = y + LABEL + 4
  y = y + putText(card.outText, card, y)
  if not card.helperOut then
    if card.copy:GetWidth() <= 2 * Kit.size.button.sides then return false end
    y = y + 10
    put(card.copyPicker, card, y)
    put(card.copy, card, y, PAD + PICKER + Kit.space.controls)
    y = y + Kit.size.button.height
    if card.copyField:IsShown() then
      y = y + 10
      put(card.copyField, card, y)
      card.copyField.note:SetWidth(INNER)
      y = y + card.copyField:GetHeight() + 4 + math.ceil(card.copyField.note:GetStringHeight())
    end
  end
  return y + PAD
end

-- This add-on ------------------------------------------------------------------------------------


-- The rows only officers see: practice mode and the two Take all toggles.
local OFFICER_ROWS = { "practice", "takeAuto", "takeOpen" }
local OFFICER_ROWS_SET = { practice = true, takeAuto = true, takeOpen = true }

local function newRow(card, key, control)
  local row = { key = key, control = control }
  row.line = Kit.Line(card, "line-faint", INNER, 1)
  row.label = Kit.Text(card, "strong")
  Kit.SetText(row.label, Settings.ROWS[key][1])
  row.help = newText(card, "help")
  Kit.SetText(row.help, Settings.ROWS[key][2])
  card.rows[key] = row
  return row
end

local function buildAddon(body)
  local card = newCard(body, Settings.ADDON)
  card.rows = {}
  newRow(card, "practice", KitControls.Toggle(card, false, function(on) ns.SetPractice(on) end))
  newRow(card, "takeAuto", KitControls.Toggle(card, true, function(on) ns.TakeAll.SetAuto(on) end))
  newRow(card, "takeOpen", KitControls.Toggle(card, true, function(on) ns.TakeAll.SetOpenAfter(on) end))
  newRow(card, "minimap", KitControls.Toggle(card, true, function(on)
    ns.Minimap.Show(on)
    ns.Window.Refresh()
  end))
  local sizes = {}
  for i, size in ipairs(ns.Window.SIZES) do sizes[i] = size .. "%" end
  newRow(card, "size", KitControls.Segmented(card, sizes, ns.Window.WindowSize() .. "%", function(value)
    ns.Window.SetWindowSize(tonumber(value:match("^(%d+)")))
    ns.Window.Refresh()
  end))
  local version = Kit.Text(card, "strong")
  version.isText = true
  newRow(card, "version", version)
  return card
end

local function fillAddon(card, officer)
  local rows = card.rows
  for _, key in ipairs(OFFICER_ROWS) do
    local row = rows[key]
    for _, piece in ipairs({ row.line, row.label, row.help, row.control }) do piece:SetShown(officer) end
  end
  KitControls.SetToggle(rows.practice.control, ns.Practice())
  KitControls.SetToggle(rows.takeAuto.control, ns.TakeAll.Auto())
  KitControls.SetToggle(rows.takeOpen.control, ns.TakeAll.OpenAfter())
  KitControls.SetToggle(rows.minimap.control, ns.Minimap.IsShown())
  KitControls.SelectSegment(rows.size.control, ns.Window.WindowSize() .. "%")
  Kit.SetText(rows.version.control, tostring(ns.version))
  card.officer = officer
end

local function layAddon(card)
  local y = PAD + TITLE + 4
  local first = true
  for _, key in ipairs({ "practice", "takeAuto", "takeOpen", "minimap", "size", "version" }) do
    local row = card.rows[key]
    if not OFFICER_ROWS_SET[key] or card.officer then
      row.line:SetShown(not first)
      if not first then put(row.line, card, y) end
      first = false
      local ctl = row.control.isText and Kit.Width(row.control) or row.control:GetWidth()
      if not ctl or ctl <= 0 then return false end
      local top = y + ROW_PAD
      put(row.label, card, top)
      local tall = Kit.type.strong.size + 4 + ROW_GAP
      tall = tall + putText(row.help, card, top + tall, INNER - ctl - BLOCK)
      row.control:ClearAllPoints()
      row.control:SetPoint("RIGHT", card, "TOPRIGHT", -PAD, -(top + tall / 2))
      y = top + tall + ROW_PAD
    end
  end
  return y + PAD - ROW_PAD
end

-- Building and drawing ---------------------------------------------------------------------------

-- The page: a list that scrolls, filling the window under the header's line, without the list's own
-- frame; the section's heading, notes and cards go in its content. Returns the content, and where
-- the heading goes in it.
function Settings.Page(section)
  local list = Kit.ScrollList(section.frame, WIDTH - 2, HEIGHT - HEAD - 2)
  list:SetPoint("TOPLEFT", section.frame, "TOPLEFT", -Kit.space.padSides, Kit.space.padTop)
  Kit.Tint(list.box.line, "ink-950", 0)
  Kit.Tint(list.box.fill, "ink-950", 0)
  -- The list's own scroll frame clips the page; the section's frame would cut it at the padding.
  section.frame:SetClipsChildren(false)
  page = { list = list }
  Settings.page = page
  return list.content, LEFT, TOP
end

-- Builds the cards into section.body, under the heading and notes.
function Settings.Build(section)
  local body = CreateFrame("Frame", nil, page.list.content)
  body:SetSize(CONTENT, 0)
  section.body = body
  page.body = body
  page.connection = buildConnection(body)
  page.sync = buildSync(body)
  page.addon = buildAddon(body)
end

-- Fills the cards for the role and the moment; lays them out once the fonts have loaded.
function Settings.Refresh(section)
  if not page or not page.body then return end
  local officer = ns.Roles.IsOfficerMode()
  fillConnection(page.connection, officer)
  page.sync:SetShown(officer)
  if officer then fillSync(page.sync) end
  fillAddon(page.addon, officer)
  local request = {}
  page.request = request
  Kit.AfterFonts(function()
    if page.request ~= request then return end
    return Settings.Lay(section)
  end)
end

local LAYS = { connection = layConnection, sync = laySync, addon = layAddon }

-- Lays the cards out top down, 12 apart, and sizes the page: its padding, the heading and notes as
-- Window lays them, the cards and 24 under them.
function Settings.Lay(section)
  local y = 0
  for _, key in ipairs({ "connection", "sync", "addon" }) do
    local card = page[key]
    if card:IsShown() then
      local tall = LAYS[key](card)
      if not tall then return false end
      card:SetHeight(tall)
      put(card, page.body, y, 0)
      y = y + tall + Kit.space.cards
    end
  end
  page.body:SetHeight(y - Kit.space.cards)
  local top = TOP + section.head:GetHeight() + Kit.space.section
  for _, note in ipairs({ section.fight, section.practice }) do
    if note:IsShown() then top = top + note:GetHeight() + NOTE_GAP end
  end
  page.list.content:SetHeight(top + page.body:GetHeight() + FOOT)
  Kit.ScrollTo(page.list, page.list.scroll:GetVerticalScroll())
end

-- The session's page state, for the tests: the paste error, whether it links, and the raids picked
-- under Raid sync (copyPick, copied, attachChoice).
function Settings.View() return view end
